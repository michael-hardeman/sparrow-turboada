; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare void @exit (i32)
declare ptr @malloc (i64)
declare i32 @printf (ptr, ...)
declare i32 @snprintf (ptr noalias nocapture writeonly, i64, ptr nocapture readonly, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare ptr @dlopen (ptr, i32)
declare ptr @dlsym (ptr, ptr)
declare i64 @readlink (ptr, ptr, i64)
declare i32 @getrlimit (i32, ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__stk_anchor = linkonce_odr thread_local(initialexec) global i64 0
@__stk_limit  = linkonce_odr thread_local(initialexec) global i64 0
; stack probe, slow path: establishes @__stack_floor
define linkonce_odr void @__ada_stack_check(i64 %size) uwtable noinline cold {
entry:
  %here_p = alloca i8
  %here = ptrtoint ptr %here_p to i64
  %a0 = load i64, ptr @__stk_anchor
  %fresh = icmp eq i64 %a0, 0
  br i1 %fresh, label %anchor, label %limit
anchor:
  store i64 %here, ptr @__stk_anchor
  br label %limit
limit:
  %a = phi i64 [%here, %anchor], [%a0, %entry]
  %l0 = load i64, ptr @__stk_limit
  %nolim = icmp eq i64 %l0, 0
  br i1 %nolim, label %query, label %check
query:
  %rl = alloca [2 x i64]
  %rc = call i32 @getrlimit(i32 3, ptr %rl)  ; RLIMIT_STACK
  %rc_ok = icmp eq i32 %rc, 0
  %cur = load i64, ptr %rl
  %inf = icmp eq i64 %cur, -1  ; RLIM_INFINITY
  %l1 = select i1 %inf, i64 1099511627776, i64 %cur  ; unlimited: 1 TiB
  %l2 = select i1 %rc_ok, i64 %l1, i64 8388608  ; unqueryable: 8 MiB
  store i64 %l2, ptr @__stk_limit
  br label %check
check:
  %l = phi i64 [%l2, %query], [%l0, %limit]
  %usable = sub i64 %l, 262144  ; limit less the safety margin
  %floor = sub i64 %a, %usable
  store i64 %floor, ptr @__stack_floor  ; publish for the fast half
  %reach = sub i64 %here, %size
  %room = icmp ugt i64 %reach, %floor
  br i1 %room, label %done, label %raise
done:
  ret void
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; The secondary stack: one per task, four thread-local words
@__ss_first = linkonce_odr thread_local(initialexec) global ptr null
@__ss_chunk = linkonce_odr thread_local(initialexec) global ptr null
@__ss_top   = linkonce_odr thread_local(initialexec) global i64 0
@__ss_limit = linkonce_odr thread_local(initialexec) global i64 0

; chunk header: { ptr next; i64 capacity }; capacity doubles, capped
define linkonce_odr ptr @__ada_ss_chunk_new(ptr %previous, i64 %need) uwtable {
entry:
  %have_previous = icmp ne ptr %previous, null
  br i1 %have_previous, label %inherit, label %initial
inherit:
  %previous_next = load ptr, ptr %previous
  %previous_capacity_slot = getelementptr inbounds i8, ptr %previous, i64 8
  %previous_capacity = load i64, ptr %previous_capacity_slot
  %doubled = shl i64 %previous_capacity, 1
  %over_cap = icmp ugt i64 %doubled, 8388608
  %bounded = select i1 %over_cap, i64 8388608, i64 %doubled
  br label %size
initial:
  br label %size
size:
  %next = phi ptr [ null, %initial ], [ %previous_next, %inherit ]
  %wanted = phi i64 [ 16384, %initial ], [ %bounded, %inherit ]
  %tight = icmp ult i64 %wanted, %need
  %capacity = select i1 %tight, i64 %need, i64 %wanted
  %bytes = add i64 %capacity, 16
  %chunk = call ptr @malloc (i64 %bytes)
  %failed = icmp eq ptr %chunk, null
  br i1 %failed, label %raise, label %fill
fill:
  store ptr %next, ptr %chunk
  %capacity_slot = getelementptr inbounds i8, ptr %chunk, i64 8
  store i64 %capacity, ptr %capacity_slot
  br i1 %have_previous, label %link, label %head
link:
  store ptr %chunk, ptr %previous
  br label %done
head:
  store ptr %chunk, ptr @__ss_first
  br label %done
done:
  ret ptr %chunk
raise:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

; cold path: scan chunks for one large enough, else allocate
define linkonce_odr ptr @__ada_ss_extend(i64 %need) noinline uwtable {
entry:
  %current = load ptr, ptr @__ss_chunk
  %stack_is_empty = icmp eq ptr %current, null
  br i1 %stack_is_empty, label %from_head, label %from_current
from_head:
  %head = load ptr, ptr @__ss_first
  br label %scan
from_current:
  %after_current = load ptr, ptr %current
  br label %scan
scan:
  %cursor = phi ptr [ %head, %from_head ], [ %after_current, %from_current ], [ %after_cursor, %too_small ]
  %tail = phi ptr [ null, %from_head ], [ %current, %from_current ], [ %cursor, %too_small ]
  %exhausted = icmp eq ptr %cursor, null
  br i1 %exhausted, label %create, label %measure
measure:
  %cursor_capacity_slot = getelementptr inbounds i8, ptr %cursor, i64 8
  %cursor_capacity = load i64, ptr %cursor_capacity_slot
  %roomy = icmp uge i64 %cursor_capacity, %need
  br i1 %roomy, label %adopt, label %too_small
too_small:
  %after_cursor = load ptr, ptr %cursor
  br label %scan
create:
  %made = call ptr @__ada_ss_chunk_new(ptr %tail, i64 %need)
  br label %adopt
adopt:
  %target = phi ptr [ %cursor, %measure ], [ %made, %create ]
  store ptr %target, ptr @__ss_chunk
  %target_capacity_slot = getelementptr inbounds i8, ptr %target, i64 8
  %target_capacity = load i64, ptr %target_capacity_slot
  %target_payload = getelementptr inbounds i8, ptr %target, i64 16
  %target_base = ptrtoint ptr %target_payload to i64
  %target_limit = add i64 %target_base, %target_capacity
  store i64 %target_limit, ptr @__ss_limit
  %end = add i64 %target_base, %need
  store i64 %end, ptr @__ss_top
  ret ptr %target_payload
}

; fast path allocation; a zero-byte request still gets one cell
define linkonce_odr ptr @__ada_sec_stack_alloc(i64 %size) uwtable {
entry:
  %padded = add i64 %size, 7
  %rounded = and i64 %padded, -8
  %is_empty_request = icmp eq i64 %rounded, 0
  %need = select i1 %is_empty_request, i64 8, i64 %rounded
  %top = load i64, ptr @__ss_top
  %end = add i64 %top, %need
  %limit = load i64, ptr @__ss_limit
  %fits = icmp ule i64 %end, %limit
  br i1 %fits, label %take, label %grow
take:
  store i64 %end, ptr @__ss_top
  %at = inttoptr i64 %top to ptr
  ret ptr %at
grow:
  %grown = call ptr @__ada_ss_extend(i64 %need)
  ret ptr %grown
}

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
  ret void
}

; Exception handling runtime
; ---- Raising an exception: a single-phase forced unwind, which runs
;      each protected frame's landing pad and stops at the first that
;      keeps the exception; the stop function reports and terminates
;      when the walk runs out of stack ----
@__ada_unwind_exception = linkonce_odr thread_local(initialexec) global { i64, ptr, [6 x i64] } { i64 4702955620516648019, ptr null, [6 x i64] zeroinitializer }, align 16

define linkonce_odr i32 @__ada_unwind_stop(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context, ptr %argument) nounwind uwtable {
  %at_end_bit = and i32 %actions, 16  ; _UA_END_OF_STACK
  %at_end = icmp ne i32 %at_end_bit, 0
  br i1 %at_end, label %unhandled, label %keep_going
unhandled:
  call void @__ada_report_unhandled()
  unreachable
keep_going:
  ret i32 0  ; _URC_NO_REASON
}

define linkonce_odr void @__ada_report_unhandled() noreturn nounwind cold {
entry:
  %exc_name = load ptr, ptr @__current_exception
  %detail = load ptr, ptr @__reported_detail
  %silent = icmp eq ptr %detail, null
  br i1 %silent, label %report, label %measure
measure:
  %measured = call i64 @strlen(ptr %detail)
  br label %report
report:
  %length = phi i64 [ 0, %entry ], [ %measured, %measure ]
  %format = call ptr @__ada_occurrence_format(ptr %detail, i64 %length)
  %precision = trunc i64 %length to i32
  call i32 (ptr, ...) @printf (ptr %format, ptr @.occurrence.unhandled, ptr %exc_name, i32 %precision, ptr %detail)
  call void @exit (i32 1)
  unreachable
}

define linkonce_odr void @__ada_raise(i64 %exc_id) uwtable noinline cold {
entry:
  %idp = inttoptr i64 %exc_id to ptr
  store ptr %idp, ptr @__current_exception
  %pending = load ptr, ptr @__pending_detail
  store ptr %pending, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  %site_p = call ptr @llvm.returnaddress(i32 0)
  %site = ptrtoint ptr %site_p to i64
  %slot_p = call ptr @llvm.addressofreturnaddress.p0()
  %slot = ptrtoint ptr %slot_p to i64
  %sp0 = add i64 %slot, 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %known, label %unknown
known:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %state = load i64, ptr %state_p
  %is_leap = icmp eq i64 %state, 1
  br i1 %is_leap, label %try_leap, label %settled
settled:
  %is_never = icmp eq i64 %state, 2
  br i1 %is_never, label %go_slow, label %unknown
try_leap:
  %ok = call i64 @__ada_unwind_prepare(ptr %row, i64 %sp0)
  %valid = icmp ne i64 %ok, 0
  br i1 %valid, label %leap, label %unknown
unknown:
  call void @__ada_unwind_record(i64 %site, i64 %sp0)
  br label %go_slow
leap:
  %blk = ptrtoint ptr @__ada_unwind_block to i64
  musttail call void @__ada_unwind_leap(i64 %blk)
  ret void
go_slow:
  %reason = tail call i32 @_Unwind_ForcedUnwind(ptr @__ada_unwind_exception,
      ptr @__ada_unwind_stop, ptr null)
  ret void
}

; ---- Choosing a frame's landing pad: a per-task direct-mapped cache
;      over the frame tables, so a site is decoded once and not once
;      per raise ----
@__ada_unwind_cache = linkonce_odr thread_local(initialexec) global [128 x { i64, i64 }] zeroinitializer, align 16

define linkonce_odr i32 @__ada_personality(i32 %version, i32 %actions, i64 %class,
    ptr %exception, ptr %context) nounwind uwtable {
entry:
  %at_insn = alloca i32, align 4
  %searching = and i32 %actions, 1
  %in_search = icmp ne i32 %searching, 0
  br i1 %in_search, label %onward, label %resolve
resolve:
  store i32 0, ptr %at_insn
  %ip = call i64 @_Unwind_GetIPInfo(ptr %context, ptr %at_insn)
  %before = load i32, ptr %at_insn
  %is_before = icmp ne i32 %before, 0
  %step = select i1 %is_before, i64 0, i64 1
  %site = sub i64 %ip, %step
  %row = lshr i64 %site, 4
  %slot = and i64 %row, 127
  %tagp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 0
  %padp = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %slot, i32 1
  %tag = load i64, ptr %tagp
  %hit = icmp eq i64 %tag, %site
  br i1 %hit, label %remembered, label %decode
remembered:
  %pad = load i64, ptr %padp
  %passes_through = icmp eq i64 %pad, 0
  br i1 %passes_through, label %onward, label %install
install:
  %object = ptrtoint ptr %exception to i64
  call void @_Unwind_SetGR(ptr %context, i32 0, i64 %object)
  call void @_Unwind_SetGR(ptr %context, i32 1, i64 0)
  call void @_Unwind_SetIP(ptr %context, i64 %pad)
  ret i32 7
onward:
  ret i32 8
decode:
  %verdict = call i32 @__gcc_personality_v0(i32 %version, i32 %actions,
      i64 %class, ptr %exception, ptr %context)
  %took_it = icmp eq i32 %verdict, 7
  %passed = icmp eq i32 %verdict, 8
  %answered = or i1 %took_it, %passed
  br i1 %answered, label %remember, label %verbatim
remember:
  %found = call i64 @_Unwind_GetIP(ptr %context)
  %learned = select i1 %took_it, i64 %found, i64 0
  store i64 %learned, ptr %padp
  store i64 %site, ptr %tagp
  ret i32 %verdict
verbatim:
  ret i32 %verdict
}

@__ada_unwind_path = linkonce_odr thread_local(initialexec) global [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }] zeroinitializer, align 16
@__ada_unwind_block = linkonce_odr thread_local(initialexec) global [10 x i64] zeroinitializer, align 16
define linkonce_odr void @__ada_unwind_leap(i64 %blk) naked noinline nounwind {
  call void asm sideeffect "movq (%rdi), %rax\0A\09testb $$1, %al\0A\09je 1f\0A\09movq 8(%rdi), %rbx\0A1:\0A\09testb $$2, %al\0A\09je 2f\0A\09movq 16(%rdi), %rbp\0A2:\0A\09testb $$4, %al\0A\09je 3f\0A\09movq 24(%rdi), %r12\0A3:\0A\09testb $$8, %al\0A\09je 4f\0A\09movq 32(%rdi), %r13\0A4:\0A\09testb $$16, %al\0A\09je 5f\0A\09movq 40(%rdi), %r14\0A5:\0A\09testb $$32, %al\0A\09je 6f\0A\09movq 48(%rdi), %r15\0A6:\0A\09movq 72(%rdi), %rax\0A\09movq 64(%rdi), %rcx\0A\09movq 56(%rdi), %rsp\0A\09xorl %edx, %edx\0A\09jmpq *%rcx", ""()
  unreachable
}
define linkonce_odr i64 @__ada_unwind_prepare(ptr %row, i64 %sp0) nounwind {
entry:
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  %nf = load i64, ptr %nf_p
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  %pad = load i64, ptr %pad_p
  br label %frame
frame:
  %i = phi i64 [ 0, %entry ], [ %i_next, %frame_done ]
  %cfa = phi i64 [ %sp0, %entry ], [ %cfa_next, %frame_done ]
  %mask = phi i64 [ 0, %entry ], [ %mask_next, %frame_done ]
  %done = icmp uge i64 %i, %nf
  br i1 %done, label %commit, label %check
check:
  %ra_want_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  %ra_want = load i64, ptr %ra_want_p
  %k_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 1
  %k = load i64, ptr %k_p
  %cfa_next = add i64 %cfa, %k
  %rao_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa_next, %rao
  %ra_ptr = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr
  %same = icmp eq i64 %ra, %ra_want
  br i1 %same, label %saves, label %fail
saves:
  %m_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 3
  %m = load i64, ptr %m_p
  %mask_next = or i64 %mask, %m
  br label %reg
reg:
  %j = phi i64 [ 0, %saves ], [ %j_next, %reg_next ]
  %j_done = icmp uge i64 %j, 6
  br i1 %j_done, label %frame_done, label %reg_test
reg_test:
  %bit = shl i64 1, %j
  %has = and i64 %m, %bit
  %saved = icmp ne i64 %has, 0
  br i1 %saved, label %reg_load, label %reg_next
reg_load:
  %j4 = add i64 %j, 4
  %o_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %j4
  %o = load i64, ptr %o_p
  %addr = add i64 %cfa_next, %o
  %v_ptr = inttoptr i64 %addr to ptr
  %v = load i64, ptr %v_ptr
  %b_ix = add i64 %j, 1
  %b_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 %b_ix
  store i64 %v, ptr %b_p
  br label %reg_next
reg_next:
  %j_next = add i64 %j, 1
  br label %reg
frame_done:
  %i_next = add i64 %i, 1
  br label %frame
commit:
  store i64 %mask, ptr @__ada_unwind_block
  %sp_p = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 7
  store i64 %cfa, ptr %sp_p
  %padslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 8
  store i64 %pad, ptr %padslot
  %exc = ptrtoint ptr @__ada_unwind_exception to i64
  %excslot = getelementptr [10 x i64], ptr @__ada_unwind_block, i64 0, i64 9
  store i64 %exc, ptr %excslot
  ret i64 1
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_read_uleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  ret i64 %val2
}
define linkonce_odr i64 @__ada_eh_read_sleb(ptr %cur) nounwind {
entry:
  %p0 = load ptr, ptr %cur
  br label %byte
byte:
  %p = phi ptr [ %p0, %entry ], [ %pn, %again ]
  %val = phi i64 [ 0, %entry ], [ %val2, %again ]
  %shift = phi i64 [ 0, %entry ], [ %shift2, %again ]
  %b = load i8, ptr %p, align 1
  %pn = getelementptr i8, ptr %p, i64 1
  %b64 = zext i8 %b to i64
  %low = and i64 %b64, 127
  %cap = icmp ult i64 %shift, 64
  %sh_amt = select i1 %cap, i64 %shift, i64 0
  %piece = shl i64 %low, %sh_amt
  %masked = select i1 %cap, i64 %piece, i64 0
  %val2 = or i64 %val, %masked
  %shift2 = add i64 %shift, 7
  %more = icmp ugt i64 %b64, 127
  br i1 %more, label %again, label %done
again:
  br label %byte
done:
  store ptr %pn, ptr %cur
  %has_room = icmp ult i64 %shift2, 64
  %sign = and i64 %b64, 64
  %negative = icmp ne i64 %sign, 0
  %do_ext = and i1 %negative, %has_room
  %sh_ext = select i1 %has_room, i64 %shift2, i64 0
  %ones = shl i64 -1, %sh_ext
  %extended = or i64 %val2, %ones
  %res = select i1 %do_ext, i64 %extended, i64 %val2
  ret i64 %res
}
define linkonce_odr i64 @__ada_eh_read_pointer(ptr %cur, i64 %enc) nounwind {
entry:
  %p = load ptr, ptr %cur
  %p_i = ptrtoint ptr %p to i64
  %low = and i64 %enc, 15
  %app = and i64 %enc, 112
  %abs = icmp eq i64 %app, 0
  %pcrel = icmp eq i64 %app, 16
  %app_ok = or i1 %abs, %pcrel
  br i1 %app_ok, label %size, label %fail
size:
  switch i64 %low, label %fail [
    i64 0, label %d8
    i64 4, label %d8
    i64 12, label %d8
    i64 3, label %d4u
    i64 11, label %d4s
  ]
d4u:
  %vu32 = load i32, ptr %p, align 1
  %vu = zext i32 %vu32 to i64
  br label %join
d4s:
  %vs32 = load i32, ptr %p, align 1
  %vs = sext i32 %vs32 to i64
  br label %join
d8:
  %v64 = load i64, ptr %p, align 1
  br label %join
join:
  %val = phi i64 [ %vu, %d4u ], [ %vs, %d4s ], [ %v64, %d8 ]
  %adv = phi i64 [ 4, %d4u ], [ 4, %d4s ], [ 8, %d8 ]
  %pn = getelementptr i8, ptr %p, i64 %adv
  store ptr %pn, ptr %cur
  %base = select i1 %pcrel, i64 %p_i, i64 0
  %raw = add i64 %base, %val
  %null_raw = icmp eq i64 %raw, 0
  br i1 %null_raw, label %fail, label %maybe_ind
maybe_ind:
  %indbit = and i64 %enc, 128
  %ind = icmp ne i64 %indbit, 0
  br i1 %ind, label %deref, label %direct
deref:
  %slot_ptr = inttoptr i64 %raw to ptr
  %final = load i64, ptr %slot_ptr, align 8
  ret i64 %final
direct:
  ret i64 %raw
fail:
  ret i64 0
}
define linkonce_odr i64 @__ada_eh_reg_slot(i64 %reg) nounwind {
entry:
  switch i64 %reg, label %none [
    i64 3, label %s0
    i64 6, label %s1
    i64 12, label %s2
    i64 13, label %s3
    i64 14, label %s4
    i64 15, label %s5
    i64 16, label %s6
  ]
s0:
  ret i64 0
s1:
  ret i64 1
s2:
  ret i64 2
s3:
  ret i64 3
s4:
  ret i64 4
s5:
  ret i64 5
s6:
  ret i64 6
none:
  ret i64 -1
}
define linkonce_odr i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta) nounwind {
entry:
  %cur = alloca ptr, align 8
  %len32 = load i32, ptr %cie, align 1
  %huge = icmp eq i32 %len32, -1
  br i1 %huge, label %fail, label %len_ok
len_ok:
  %len = zext i32 %len32 to i64
  %cie_i = ptrtoint ptr %cie to i64
  %body_i = add i64 %cie_i, 4
  %end_i = add i64 %body_i, %len
  %id_p = getelementptr i8, ptr %cie, i64 4
  %id = load i32, ptr %id_p, align 1
  %is_cie = icmp eq i32 %id, 0
  br i1 %is_cie, label %id_ok, label %fail
id_ok:
  %v_p = getelementptr i8, ptr %cie, i64 8
  %v = load i8, ptr %v_p, align 1
  %v1 = icmp eq i8 %v, 1
  %v3 = icmp eq i8 %v, 3
  %v_ok = or i1 %v1, %v3
  br i1 %v_ok, label %find_nul, label %fail
find_nul:
  %aug0 = getelementptr i8, ptr %cie, i64 9
  br label %nul
nul:
  %np = phi ptr [ %aug0, %find_nul ], [ %npn, %nul_more ]
  %c = load i8, ptr %np, align 1
  %endstr = icmp eq i8 %c, 0
  br i1 %endstr, label %fields, label %nul_more
nul_more:
  %npn = getelementptr i8, ptr %np, i64 1
  br label %nul
fields:
  %after_nul = getelementptr i8, ptr %np, i64 1
  store ptr %after_nul, ptr %cur
  %code = call i64 @__ada_eh_read_uleb(ptr %cur)
  %data = call i64 @__ada_eh_read_sleb(ptr %cur)
  %ra = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ra_ok = icmp eq i64 %ra, 16
  br i1 %ra_ok, label %defaults, label %fail
defaults:
  %m0 = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  store i64 %code, ptr %m0
  %m1 = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  store i64 %data, ptr %m1
  %m2 = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  store i64 0, ptr %m2
  %m3 = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  store i64 0, ptr %m3
  %m5 = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  store i64 %end_i, ptr %m5
  %m6 = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  store i64 0, ptr %m6
  %a0 = load i8, ptr %aug0, align 1
  %noaug = icmp eq i8 %a0, 0
  br i1 %noaug, label %plain, label %need_z
plain:
  %ip = load ptr, ptr %cur
  %ip_i = ptrtoint ptr %ip to i64
  %m4a = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %ip_i, ptr %m4a
  ret i64 0
need_z:
  %isz = icmp eq i8 %a0, 122
  br i1 %isz, label %zed, label %fail
zed:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %adp = load ptr, ptr %cur
  %adp_i = ptrtoint ptr %adp to i64
  %instr_i = add i64 %adp_i, %alen
  %m4b = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  store i64 %instr_i, ptr %m4b
  store i64 1, ptr %m6
  %aug1 = getelementptr i8, ptr %aug0, i64 1
  br label %ach
ach:
  %ap = phi ptr [ %aug1, %zed ], [ %apn, %ach_next ]
  %ac = load i8, ptr %ap, align 1
  switch i8 %ac, label %fail [
    i8 0, label %done
    i8 80, label %pers
    i8 76, label %lsda
    i8 82, label %renc
  ]
pers:
  %pe_p = load ptr, ptr %cur
  %pe = load i8, ptr %pe_p, align 1
  %pe_n = getelementptr i8, ptr %pe_p, i64 1
  store ptr %pe_n, ptr %cur
  %pe64 = zext i8 %pe to i64
  %pv = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %pe64)
  %pv0 = icmp eq i64 %pv, 0
  br i1 %pv0, label %fail, label %pers_ok
pers_ok:
  store i64 %pv, ptr %m2
  br label %ach_next
lsda:
  %lp = load ptr, ptr %cur
  %lp_n = getelementptr i8, ptr %lp, i64 1
  store ptr %lp_n, ptr %cur
  br label %ach_next
renc:
  %rp = load ptr, ptr %cur
  %re = load i8, ptr %rp, align 1
  %rp_n = getelementptr i8, ptr %rp, i64 1
  store ptr %rp_n, ptr %cur
  %re64 = zext i8 %re to i64
  store i64 %re64, ptr %m3
  br label %ach_next
ach_next:
  %apn = getelementptr i8, ptr %ap, i64 1
  br label %ach
done:
  ret i64 0
fail:
  ret i64 1
}
define linkonce_odr i64 @__ada_eh_frame_rules(i64 %pc_begin, i64 %target, ptr %ci_start, ptr %ci_end, ptr %fi_start, ptr %fi_end, i64 %code_align, i64 %data_align, i64 %lax, ptr %out) nounwind {
entry:
  %cur = alloca ptr, align 8
  %loc = alloca i64, align 8
  %cfa_reg = alloca i64, align 8
  %cfa_off = alloca i64, align 8
  %mask = alloca i64, align 8
  %offs = alloca [7 x i64], align 8
  %cie_mask = alloca i64, align 8
  %cie_offs = alloca [7 x i64], align 8
  %rs_creg = alloca [4 x i64], align 8
  %rs_coff = alloca [4 x i64], align 8
  %rs_mask = alloca [4 x i64], align 8
  %rs_offs = alloca [28 x i64], align 8
  %rs_top = alloca i64, align 8
  %phase = alloca i64, align 8
  %strict = icmp eq i64 %lax, 0
  store ptr %ci_start, ptr %cur
  store i64 %pc_begin, ptr %loc
  store i64 0, ptr %cfa_reg
  store i64 0, ptr %cfa_off
  store i64 0, ptr %mask
  store i64 0, ptr %cie_mask
  store i64 0, ptr %rs_top
  store i64 0, ptr %phase
  br label %step
step:
  %p = load ptr, ptr %cur
  %ph = load i64, ptr %phase
  %in_cie = icmp eq i64 %ph, 0
  %pend = select i1 %in_cie, ptr %ci_end, ptr %fi_end
  %p_i = ptrtoint ptr %p to i64
  %e_i = ptrtoint ptr %pend to i64
  %more = icmp ult i64 %p_i, %e_i
  br i1 %more, label %fetch, label %phase_end
phase_end:
  br i1 %in_cie, label %to_fde, label %finish
to_fde:
  %m0 = load i64, ptr %mask
  store i64 %m0, ptr %cie_mask
  br label %snap
snap:
  %si = phi i64 [ 0, %to_fde ], [ %si_n, %snap ]
  %s_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %si
  %s_v = load i64, ptr %s_src
  %s_dst = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %si
  store i64 %s_v, ptr %s_dst
  %si_n = add i64 %si, 1
  %s_done = icmp uge i64 %si_n, 7
  br i1 %s_done, label %snapped, label %snap
snapped:
  store ptr %fi_start, ptr %cur
  store i64 1, ptr %phase
  br label %step
fetch:
  %op8 = load i8, ptr %p, align 1
  %p1 = getelementptr i8, ptr %p, i64 1
  store ptr %p1, ptr %cur
  %op = zext i8 %op8 to i64
  %hi = lshr i64 %op, 6
  switch i64 %hi, label %ext [
    i64 1, label %adv_small
    i64 2, label %off_small
    i64 3, label %restore_op
  ]
adv_small:
  %d_s = and i64 %op, 63
  br label %advance
adv1:
  %pa1 = load ptr, ptr %cur
  %b1 = load i8, ptr %pa1, align 1
  %pa1n = getelementptr i8, ptr %pa1, i64 1
  store ptr %pa1n, ptr %cur
  %d1 = zext i8 %b1 to i64
  br label %advance
adv2:
  %pa2 = load ptr, ptr %cur
  %b2 = load i16, ptr %pa2, align 1
  %pa2n = getelementptr i8, ptr %pa2, i64 2
  store ptr %pa2n, ptr %cur
  %d2 = zext i16 %b2 to i64
  br label %advance
adv4:
  %pa4 = load ptr, ptr %cur
  %b4 = load i32, ptr %pa4, align 1
  %pa4n = getelementptr i8, ptr %pa4, i64 4
  store ptr %pa4n, ptr %cur
  %d4 = zext i32 %b4 to i64
  br label %advance
advance:
  %adelta = phi i64 [ %d_s, %adv_small ], [ %d1, %adv1 ], [ %d2, %adv2 ], [ %d4, %adv4 ]
  %scaled = mul i64 %adelta, %code_align
  %l0 = load i64, ptr %loc
  %l1 = add i64 %l0, %scaled
  store i64 %l1, ptr %loc
  %past = icmp ugt i64 %l1, %target
  %stop = and i1 %past, %strict
  br i1 %stop, label %finish, label %step
off_small:
  %r_s = and i64 %op, 63
  %n_s = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_s = mul i64 %n_s, %data_align
  br label %setrule
off_ext:
  %r_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_e = call i64 @__ada_eh_read_uleb(ptr %cur)
  %o_e = mul i64 %n_e, %data_align
  br label %setrule
off_sf:
  %r_f = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n_f = call i64 @__ada_eh_read_sleb(ptr %cur)
  %o_f = mul i64 %n_f, %data_align
  br label %setrule
setrule:
  %sreg = phi i64 [ %r_s, %off_small ], [ %r_e, %off_ext ], [ %r_f, %off_sf ]
  %soff = phi i64 [ %o_s, %off_small ], [ %o_e, %off_ext ], [ %o_f, %off_sf ]
  %slot = call i64 @__ada_eh_reg_slot(i64 %sreg)
  %untracked = icmp slt i64 %slot, 0
  br i1 %untracked, label %step, label %set2
set2:
  %m1 = load i64, ptr %mask
  %bit = shl i64 1, %slot
  %m2 = or i64 %m1, %bit
  store i64 %m2, ptr %mask
  %o_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot
  store i64 %soff, ptr %o_p
  br label %step
restore_op:
  %r_r = and i64 %op, 63
  br label %dorestore
restore_ext:
  %r_x = call i64 @__ada_eh_read_uleb(ptr %cur)
  br label %dorestore
dorestore:
  %rreg = phi i64 [ %r_r, %restore_op ], [ %r_x, %restore_ext ]
  %ph_r = load i64, ptr %phase
  %in_cie_r = icmp eq i64 %ph_r, 0
  br i1 %in_cie_r, label %refuse, label %dorestore2
dorestore2:
  %slot_r = call i64 @__ada_eh_reg_slot(i64 %rreg)
  %untracked_r = icmp slt i64 %slot_r, 0
  br i1 %untracked_r, label %step, label %dorestore3
dorestore3:
  %cm = load i64, ptr %cie_mask
  %cbit = shl i64 1, %slot_r
  %chas = and i64 %cm, %cbit
  %m3 = load i64, ptr %mask
  %cinv = xor i64 %cbit, -1
  %m3c = and i64 %m3, %cinv
  %m4 = or i64 %m3c, %chas
  store i64 %m4, ptr %mask
  %co_p = getelementptr [7 x i64], ptr %cie_offs, i64 0, i64 %slot_r
  %cov = load i64, ptr %co_p
  %o_p2 = getelementptr [7 x i64], ptr %offs, i64 0, i64 %slot_r
  store i64 %cov, ptr %o_p2
  br label %step
ext:
  switch i64 %op, label %refuse [
    i64 0, label %step
    i64 2, label %adv1
    i64 3, label %adv2
    i64 4, label %adv4
    i64 5, label %off_ext
    i64 6, label %restore_ext
    i64 7, label %undef_op
    i64 8, label %sameval
    i64 9, label %reg_op
    i64 10, label %remember
    i64 11, label %recall
    i64 12, label %def_cfa
    i64 13, label %def_cfa_reg
    i64 14, label %def_cfa_off
    i64 15, label %cfa_expr
    i64 16, label %expr_op
    i64 17, label %off_sf
    i64 18, label %def_cfa_sf
    i64 19, label %def_cfa_off_sf
    i64 20, label %val_off
    i64 21, label %val_off_sf
    i64 22, label %val_expr
    i64 46, label %args_size
  ]
undef_op:
  %r_u = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_u = call i64 @__ada_eh_reg_slot(i64 %r_u)
  %tracked_u = icmp sge i64 %slot_u, 0
  br i1 %tracked_u, label %refuse, label %step
sameval:
  %r_v = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_v = call i64 @__ada_eh_reg_slot(i64 %r_v)
  %untracked_v = icmp slt i64 %slot_v, 0
  br i1 %untracked_v, label %step, label %sameval2
sameval2:
  %is_ra = icmp eq i64 %slot_v, 6
  br i1 %is_ra, label %refuse, label %sameval3
sameval3:
  %vbit = shl i64 1, %slot_v
  %vinv = xor i64 %vbit, -1
  %m5 = load i64, ptr %mask
  %m6 = and i64 %m5, %vinv
  store i64 %m6, ptr %mask
  br label %step
reg_op:
  %r_a = call i64 @__ada_eh_read_uleb(ptr %cur)
  %r_b = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_a = call i64 @__ada_eh_reg_slot(i64 %r_a)
  %tracked_a = icmp sge i64 %slot_a, 0
  br i1 %tracked_a, label %refuse, label %step
remember:
  %t = load i64, ptr %rs_top
  %full = icmp uge i64 %t, 4
  br i1 %full, label %refuse, label %push
push:
  %cr_now = load i64, ptr %cfa_reg
  %rc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t
  store i64 %cr_now, ptr %rc_p
  %co_now = load i64, ptr %cfa_off
  %ro_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t
  store i64 %co_now, ptr %ro_p
  %m_now = load i64, ptr %mask
  %rm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t
  store i64 %m_now, ptr %rm_p
  %t7 = mul i64 %t, 7
  br label %push_reg
push_reg:
  %pi = phi i64 [ 0, %push ], [ %pi_n, %push_reg ]
  %ps = getelementptr [7 x i64], ptr %offs, i64 0, i64 %pi
  %pv2 = load i64, ptr %ps
  %pdx = add i64 %t7, %pi
  %pd = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %pdx
  store i64 %pv2, ptr %pd
  %pi_n = add i64 %pi, 1
  %p_done = icmp uge i64 %pi_n, 7
  br i1 %p_done, label %pushed, label %push_reg
pushed:
  %t1 = add i64 %t, 1
  store i64 %t1, ptr %rs_top
  br label %step
recall:
  %t2 = load i64, ptr %rs_top
  %none = icmp eq i64 %t2, 0
  br i1 %none, label %refuse, label %pop
pop:
  %t3 = sub i64 %t2, 1
  store i64 %t3, ptr %rs_top
  %qc_p = getelementptr [4 x i64], ptr %rs_creg, i64 0, i64 %t3
  %qc = load i64, ptr %qc_p
  store i64 %qc, ptr %cfa_reg
  %qo_p = getelementptr [4 x i64], ptr %rs_coff, i64 0, i64 %t3
  %qo = load i64, ptr %qo_p
  store i64 %qo, ptr %cfa_off
  %qm_p = getelementptr [4 x i64], ptr %rs_mask, i64 0, i64 %t3
  %qm = load i64, ptr %qm_p
  store i64 %qm, ptr %mask
  %t37 = mul i64 %t3, 7
  br label %pop_reg
pop_reg:
  %qi = phi i64 [ 0, %pop ], [ %qi_n, %pop_reg ]
  %qdx = add i64 %t37, %qi
  %qs = getelementptr [28 x i64], ptr %rs_offs, i64 0, i64 %qdx
  %qv = load i64, ptr %qs
  %qd = getelementptr [7 x i64], ptr %offs, i64 0, i64 %qi
  store i64 %qv, ptr %qd
  %qi_n = add i64 %qi, 1
  %q_done = icmp uge i64 %qi_n, 7
  br i1 %q_done, label %step, label %pop_reg
def_cfa:
  %cr = call i64 @__ada_eh_read_uleb(ptr %cur)
  %co = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr, ptr %cfa_reg
  store i64 %co, ptr %cfa_off
  br label %step
def_cfa_reg:
  %cr2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %cr2, ptr %cfa_reg
  br label %step
def_cfa_off:
  %co2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  store i64 %co2, ptr %cfa_off
  br label %step
cfa_expr:
  %el = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep = load ptr, ptr %cur
  %ep_n = getelementptr i8, ptr %ep, i64 %el
  store ptr %ep_n, ptr %cur
  br i1 %strict, label %refuse, label %step
expr_op:
  %er = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep2 = load ptr, ptr %cur
  %ep2_n = getelementptr i8, ptr %ep2, i64 %el2
  store ptr %ep2_n, ptr %cur
  %slot_e = call i64 @__ada_eh_reg_slot(i64 %er)
  %tracked_e = icmp sge i64 %slot_e, 0
  %bad_e = and i1 %tracked_e, %strict
  br i1 %bad_e, label %refuse, label %step
def_cfa_sf:
  %cr3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %n3 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co3 = mul i64 %n3, %data_align
  store i64 %cr3, ptr %cfa_reg
  store i64 %co3, ptr %cfa_off
  br label %step
def_cfa_off_sf:
  %n4 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %co4 = mul i64 %n4, %data_align
  store i64 %co4, ptr %cfa_off
  br label %step
val_off:
  %rv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv = call i64 @__ada_eh_read_uleb(ptr %cur)
  %slot_w = call i64 @__ada_eh_reg_slot(i64 %rv)
  %tracked_w = icmp sge i64 %slot_w, 0
  %bad_w = and i1 %tracked_w, %strict
  br i1 %bad_w, label %refuse, label %step
val_off_sf:
  %rv2 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %nv2 = call i64 @__ada_eh_read_sleb(ptr %cur)
  %slot_x = call i64 @__ada_eh_reg_slot(i64 %rv2)
  %tracked_x = icmp sge i64 %slot_x, 0
  %bad_x = and i1 %tracked_x, %strict
  br i1 %bad_x, label %refuse, label %step
val_expr:
  %rv3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %el3 = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ep3 = load ptr, ptr %cur
  %ep3_n = getelementptr i8, ptr %ep3, i64 %el3
  store ptr %ep3_n, ptr %cur
  %slot_y = call i64 @__ada_eh_reg_slot(i64 %rv3)
  %tracked_y = icmp sge i64 %slot_y, 0
  %bad_y = and i1 %tracked_y, %strict
  br i1 %bad_y, label %refuse, label %step
args_size:
  %asz = call i64 @__ada_eh_read_uleb(ptr %cur)
  %asz_bad = icmp ne i64 %asz, 0
  br i1 %asz_bad, label %refuse, label %step
finish:
  br i1 %strict, label %strict_out, label %lax_out
lax_out:
  ret i64 0
strict_out:
  %fcr = load i64, ptr %cfa_reg
  %on_rsp = icmp eq i64 %fcr, 7
  br i1 %on_rsp, label %chk_off, label %refuse
chk_off:
  %fco = load i64, ptr %cfa_off
  %zero_off = icmp eq i64 %fco, 0
  br i1 %zero_off, label %refuse, label %chk_align
chk_align:
  %misal = and i64 %fco, 7
  %misaligned = icmp ne i64 %misal, 0
  br i1 %misaligned, label %refuse, label %chk_size
chk_size:
  %toobig = icmp ugt i64 %fco, 1048576
  br i1 %toobig, label %refuse, label %chk_ra
chk_ra:
  %fm = load i64, ptr %mask
  %ra_rule = and i64 %fm, 64
  %no_ra = icmp eq i64 %ra_rule, 0
  br i1 %no_ra, label %refuse, label %emit_out
emit_out:
  %o1 = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  store i64 %fco, ptr %o1
  %ra_off_p = getelementptr [7 x i64], ptr %offs, i64 0, i64 6
  %ra_off = load i64, ptr %ra_off_p
  %o2 = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  store i64 %ra_off, ptr %o2
  %saves_only = and i64 %fm, 63
  %o3 = getelementptr [10 x i64], ptr %out, i64 0, i64 3
  store i64 %saves_only, ptr %o3
  br label %emit_offs
emit_offs:
  %ei = phi i64 [ 0, %emit_out ], [ %ei_n, %emit_offs ]
  %e_src = getelementptr [7 x i64], ptr %offs, i64 0, i64 %ei
  %e_v = load i64, ptr %e_src
  %ei4 = add i64 %ei, 4
  %e_dst = getelementptr [10 x i64], ptr %out, i64 0, i64 %ei4
  store i64 %e_v, ptr %e_dst
  %ei_n = add i64 %ei, 1
  %e_done = icmp uge i64 %ei_n, 6
  br i1 %e_done, label %emitted, label %emit_offs
emitted:
  ret i64 0
refuse:
  ret i64 1
}
define linkonce_odr void @__ada_unwind_record(i64 %site, i64 %sp0) nounwind {
entry:
  %bases = alloca [3 x i64], align 8
  %meta = alloca [8 x i64], align 8
  %out = alloca [10 x i64], align 8
  %cur = alloca ptr, align 8
  %h = lshr i64 %site, 4
  %idx = and i64 %h, 15
  %row = getelementptr [16 x { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }], ptr @__ada_unwind_path, i64 0, i64 %idx
  %tag = load i64, ptr %row
  %vacant = icmp eq i64 %tag, 0
  %ours = icmp eq i64 %tag, %site
  %claimable = or i1 %vacant, %ours
  br i1 %claimable, label %check_settled, label %out_ret
check_settled:
  %state_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 1
  %st0 = load i64, ptr %state_p
  %is_never = icmp eq i64 %st0, 2
  %settled = and i1 %ours, %is_never
  br i1 %settled, label %out_ret, label %check_tired
check_tired:
  %recs_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 3
  %recs = load i64, ptr %recs_p
  %tired = icmp uge i64 %recs, 16
  br i1 %tired, label %mark_never, label %claim
claim:
  store i64 %site, ptr %row
  store i64 0, ptr %state_p
  %recs1 = add i64 %recs, 1
  store i64 %recs1, ptr %recs_p
  br label %walk
walk:
  %pc = phi i64 [ %site, %claim ], [ %ra, %stepped ]
  %sp = phi i64 [ %sp0, %claim ], [ %cfa, %stepped ]
  %i = phi i64 [ 0, %claim ], [ %i1, %stepped ]
  %deep = icmp uge i64 %i, 8
  br i1 %deep, label %mark_never, label %find
find:
  %pcm1 = sub i64 %pc, 1
  %pc_ptr = inttoptr i64 %pcm1 to ptr
  %fde = call ptr @_Unwind_Find_FDE(ptr %pc_ptr, ptr %bases)
  %nofde = icmp eq ptr %fde, null
  br i1 %nofde, label %mark_never, label %fde_head
fde_head:
  %flen32 = load i32, ptr %fde, align 1
  %fhuge = icmp eq i32 %flen32, -1
  br i1 %fhuge, label %mark_never, label %fde_head2
fde_head2:
  %flen = zext i32 %flen32 to i64
  %fde_i = ptrtoint ptr %fde to i64
  %fbody = add i64 %fde_i, 4
  %fend_i = add i64 %fbody, %flen
  %dp = getelementptr i8, ptr %fde, i64 4
  %delta32 = load i32, ptr %dp, align 1
  %isc = icmp eq i32 %delta32, 0
  br i1 %isc, label %mark_never, label %fde_head3
fde_head3:
  %delta = zext i32 %delta32 to i64
  %cie_i = sub i64 %fbody, %delta
  %cie = inttoptr i64 %cie_i to ptr
  %cst = call i64 @__ada_eh_cie_parse(ptr %cie, ptr %meta)
  %cbad = icmp ne i64 %cst, 0
  br i1 %cbad, label %mark_never, label %fde_fields
fde_fields:
  %pcb_p = getelementptr i8, ptr %fde, i64 8
  store ptr %pcb_p, ptr %cur
  %enc_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 3
  %fenc = load i64, ptr %enc_p
  %pcb = call i64 @__ada_eh_read_pointer(ptr %cur, i64 %fenc)
  %pcb0 = icmp eq i64 %pcb, 0
  br i1 %pcb0, label %mark_never, label %fde_range
fde_range:
  %low = and i64 %fenc, 15
  switch i64 %low, label %mark_never [
    i64 0, label %r8
    i64 4, label %r8
    i64 12, label %r8
    i64 3, label %r4
    i64 11, label %r4
  ]
r4:
  %rp4 = load ptr, ptr %cur
  %rv4 = load i32, ptr %rp4, align 1
  %range4 = zext i32 %rv4 to i64
  %rp4n = getelementptr i8, ptr %rp4, i64 4
  store ptr %rp4n, ptr %cur
  br label %ranged
r8:
  %rp8 = load ptr, ptr %cur
  %range8 = load i64, ptr %rp8, align 1
  %rp8n = getelementptr i8, ptr %rp8, i64 8
  store ptr %rp8n, ptr %cur
  br label %ranged
ranged:
  %range = phi i64 [ %range4, %r4 ], [ %range8, %r8 ]
  %hz_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 6
  %hz = load i64, ptr %hz_p
  %skipaug = icmp ne i64 %hz, 0
  br i1 %skipaug, label %fde_aug, label %fde_instr
fde_aug:
  %alen = call i64 @__ada_eh_read_uleb(ptr %cur)
  %ap0 = load ptr, ptr %cur
  %ap1 = getelementptr i8, ptr %ap0, i64 %alen
  store ptr %ap1, ptr %cur
  br label %fde_instr
fde_instr:
  %fi = load ptr, ptr %cur
  %fe = inttoptr i64 %fend_i to ptr
  %ci_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 4
  %ci_i = load i64, ptr %ci_p
  %ci = inttoptr i64 %ci_i to ptr
  %ce_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 5
  %ce_i = load i64, ptr %ce_p
  %ce = inttoptr i64 %ce_i to ptr
  %ca_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 0
  %ca = load i64, ptr %ca_p
  %da_p = getelementptr [8 x i64], ptr %meta, i64 0, i64 1
  %da = load i64, ptr %da_p
  %rel = sub i64 %pcm1, %pcb
  %inside = icmp ult i64 %rel, %range
  br i1 %inside, label %pers_gate, label %mark_never
pers_gate:
  %pp = getelementptr [8 x i64], ptr %meta, i64 0, i64 2
  %pers = load i64, ptr %pp
  %plain = icmp eq i64 %pers, 0
  br i1 %plain, label %step_frame, label %pers_check
pers_check:
  %ours_pers = ptrtoint ptr @__ada_personality to i64
  %match = icmp eq i64 %pers, %ours_pers
  br i1 %match, label %pad_probe, label %mark_never
pad_probe:
  %key = sub i64 %pc, 1
  %kh = lshr i64 %key, 4
  %kidx = and i64 %kh, 127
  %lrow = getelementptr [128 x { i64, i64 }], ptr @__ada_unwind_cache, i64 0, i64 %kidx
  %ltag = load i64, ptr %lrow
  %lknown = icmp eq i64 %ltag, %key
  br i1 %lknown, label %pad_read, label %out_ret
pad_read:
  %lpad_p = getelementptr { i64, i64 }, ptr %lrow, i64 0, i32 1
  %lpad = load i64, ptr %lpad_p
  %passes = icmp eq i64 %lpad, 0
  br i1 %passes, label %step_frame, label %handler
handler:
  %hs = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 0, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 1, ptr %out)
  %hbad = icmp ne i64 %hs, 0
  br i1 %hbad, label %mark_never, label %learned
learned:
  %pad_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 4
  store i64 %lpad, ptr %pad_p
  %nf_p = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 2
  store i64 %i, ptr %nf_p
  store i64 1, ptr %state_p
  br label %out_ret
step_frame:
  %ss = call i64 @__ada_eh_frame_rules(i64 %pcb, i64 %pcm1, ptr %ci, ptr %ce, ptr %fi, ptr %fe, i64 %ca, i64 %da, i64 0, ptr %out)
  %sbad = icmp ne i64 %ss, 0
  br i1 %sbad, label %mark_never, label %geom
geom:
  %k_p = getelementptr [10 x i64], ptr %out, i64 0, i64 1
  %k = load i64, ptr %k_p
  %kz = icmp eq i64 %k, 0
  br i1 %kz, label %mark_never, label %geom2
geom2:
  %kmis = and i64 %k, 7
  %kbad = icmp ne i64 %kmis, 0
  br i1 %kbad, label %mark_never, label %geom3
geom3:
  %ktoobig = icmp ugt i64 %k, 1048576
  br i1 %ktoobig, label %mark_never, label %geom4
geom4:
  %cfa = add i64 %sp, %k
  %rao_p = getelementptr [10 x i64], ptr %out, i64 0, i64 2
  %rao = load i64, ptr %rao_p
  %ra_at = add i64 %cfa, %rao
  %ra_ptr2 = inttoptr i64 %ra_at to ptr
  %ra = load i64, ptr %ra_ptr2
  %ra0 = icmp eq i64 %ra, 0
  br i1 %ra0, label %mark_never, label %save_rec
save_rec:
  %rec0 = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 0
  store i64 %ra, ptr %rec0
  br label %copy
copy:
  %cx = phi i64 [ 1, %save_rec ], [ %cx_n, %copy_body ]
  %cdone = icmp ugt i64 %cx, 9
  br i1 %cdone, label %stepped, label %copy_body
copy_body:
  %src = getelementptr [10 x i64], ptr %out, i64 0, i64 %cx
  %sv = load i64, ptr %src
  %dst = getelementptr { i64, i64, i64, i64, i64, i64, [8 x [10 x i64]] }, ptr %row, i64 0, i32 6, i64 %i, i64 %cx
  store i64 %sv, ptr %dst
  %cx_n = add i64 %cx, 1
  br label %copy
stepped:
  %i1 = add i64 %i, 1
  br label %walk
mark_never:
  store i64 %site, ptr %row
  store i64 2, ptr %state_p
  br label %out_ret
out_ret:
  ret void
}
; ---- Exception occurrences: the message of the current one, the
;      unhandled report's layout, and Ada.Exceptions over the copies
;      an Exception_Occurrence holds ----
@__exception_message = linkonce_odr thread_local(initialexec) global [201 x i8] zeroinitializer
@.occurrence.bare = linkonce_odr constant [6 x i8] c"%s%s\0A\00", align 2
@.occurrence.inline = linkonce_odr constant [13 x i8] c"%s%s : %.*s\0A\00", align 2
@.occurrence.block = linkonce_odr constant [10 x i8] c"%s%s\0A%.*s\00", align 2
@.occurrence.unhandled = linkonce_odr constant [22 x i8] c"Unhandled exception: \00", align 2
define linkonce_odr ptr @__ada_occurrence_format(ptr %text, i64 %length) nounwind {
entry:
  %bare = icmp slt i64 %length, 1
  br i1 %bare, label %named, label %shaped
named:
  ret ptr @.occurrence.bare
shaped:
  %last_at = sub i64 %length, 1
  %last_p = getelementptr i8, ptr %text, i64 %last_at
  %last = load i8, ptr %last_p
  %block = icmp eq i8 %last, 10
  %format = select i1 %block, ptr @.occurrence.block, ptr @.occurrence.inline
  ret ptr %format
}

define linkonce_odr void @__ada_pend_text(ptr %text, i64 %length) nounwind {
entry:
  %empty = icmp slt i64 %length, 1
  br i1 %empty, label %none, label %some
none:
  store ptr null, ptr @__pending_detail
  ret void
some:
  %long = icmp sgt i64 %length, 200
  %kept = select i1 %long, i64 200, i64 %length
  call void @llvm.memmove.p0.p0.i64(ptr @__exception_message, ptr %text, i64 %kept, i1 false)
  %end = getelementptr i8, ptr @__exception_message, i64 %kept
  store i8 0, ptr %end
  store ptr @__exception_message, ptr @__pending_detail
  ret void
}

; ---- Protected objects (RM 9.4/9.5): one lock word per object, a
;      shared read lock for functions, one arrival-ordered entry queue
;      and a static per-type table of barrier/body pairs
define linkonce_odr void @__ada_prot_init(ptr %po, ptr %frame, ptr %table) nounwind {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  store i32 0, ptr %lw
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  store i32 0, ptr %lp
  %sp = getelementptr i8, ptr %po, i64 8  ; Protected_Header.OBJECT
  store ptr %po, ptr %sp
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  store ptr %frame, ptr %fp
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  store ptr %table, ptr %tp
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  store ptr null, ptr %qp
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  store i8 0, ptr %dp
  ret void
}

@__ada_dynamic_self = linkonce_odr constant [15 x i8] c"/proc/self/exe\00"
@__ada_dynamic_join = linkonce_odr constant [5 x i8] c"%s%s\00"
@__ada_dynamic_missing = linkonce_odr constant [34 x i8] c"%s is in none of the libraries %s\00"

define linkonce_odr void @__ada_dynamic_directory(ptr %buffer) nounwind {
entry:
  store i8 0, ptr %buffer
  %length = call i64 @readlink(ptr @__ada_dynamic_self, ptr %buffer, i64 4096)
  %some = icmp sgt i64 %length, 0
  %fits = icmp slt i64 %length, 4096
  %usable = and i1 %some, %fits
  br i1 %usable, label %ended, label %none
ended:
  %end = getelementptr i8, ptr %buffer, i64 %length
  store i8 0, ptr %end
  br label %back
back:
  %at = phi i64 [ %length, %ended ], [ %before, %next ]
  %exhausted = icmp eq i64 %at, 0
  br i1 %exhausted, label %none, label %test
test:
  %before = sub i64 %at, 1
  %byte_at = getelementptr i8, ptr %buffer, i64 %before
  %byte = load i8, ptr %byte_at
  %separates = icmp eq i8 %byte, 47
  br i1 %separates, label %cut, label %next
next:
  br label %back
cut:
  %after = getelementptr i8, ptr %buffer, i64 %at
  store i8 0, ptr %after
  ret void
none:
  store i8 0, ptr %buffer
  ret void
}

define linkonce_odr void @__ada_dynamic_open(ptr %library) nounwind {
entry:
  %directory = alloca [4096 x i8], align 1
  %path = alloca [4096 x i8], align 1
  call void @__ada_dynamic_directory(ptr %directory)
  %files_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 0
  %files = load ptr, ptr %files_at
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %lead = load i8, ptr %directory
  %has_directory = icmp ne i8 %lead, 0
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %i_next, %stored ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %one, label %done
one:
  %file_at = getelementptr ptr, ptr %files, i64 %i
  %file = load ptr, ptr %file_at
  %first = load i8, ptr %file
  %absolute = icmp eq i8 %first, 47
  %relative = xor i1 %absolute, true
  %beside = and i1 %relative, %has_directory
  br i1 %beside, label %local, label %system
local:
  %joined = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %path, i64 4096, ptr @__ada_dynamic_join, ptr %directory, ptr %file)
  %near = call ptr @dlopen(ptr %path, i32 2)
  %found_near = icmp ne ptr %near, null
  br i1 %found_near, label %stored, label %system
system:
  %far = call ptr @dlopen(ptr %file, i32 2)
  br label %stored
stored:
  %handle = phi ptr [ %near, %local ], [ %far, %system ]
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  store atomic ptr %handle, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  br label %loop
done:
  ret void
}

define linkonce_odr ptr @__ada_dynamic_find(ptr %library, ptr %name) nounwind {
entry:
  %handles_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 1
  %handles = load ptr, ptr %handles_at
  %count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 4
  %count = load i64, ptr %count_at
  %resolvers_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 2
  %resolvers = load ptr, ptr %resolvers_at
  %resolver_count_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 5
  %resolver_count = load i64, ptr %resolver_count_at
  br label %plain
plain:
  %i = phi i64 [ 0, %entry ], [ %i_next, %plain_next ]
  %more = icmp slt i64 %i, %count
  br i1 %more, label %plain_one, label %resolve
plain_one:
  %handle_at = getelementptr ptr, ptr %handles, i64 %i
  %handle = load atomic ptr, ptr %handle_at monotonic, align 8
  %i_next = add i64 %i, 1
  %opened = icmp ne ptr %handle, null
  br i1 %opened, label %plain_look, label %plain_next
plain_look:
  %plain_found = call ptr @dlsym(ptr %handle, ptr %name)
  %plain_hit = icmp ne ptr %plain_found, null
  br i1 %plain_hit, label %plain_done, label %plain_next
plain_next:
  br label %plain
plain_done:
  ret ptr %plain_found
resolve:
  br label %resolver
resolver:
  %j = phi i64 [ 0, %resolve ], [ %j_next, %resolver_next ]
  %more_resolvers = icmp slt i64 %j, %resolver_count
  br i1 %more_resolvers, label %resolver_one, label %missing
resolver_one:
  %resolver_name_at = getelementptr ptr, ptr %resolvers, i64 %j
  %resolver_name = load ptr, ptr %resolver_name_at
  %j_next = add i64 %j, 1
  br label %holder
holder:
  %k = phi i64 [ 0, %resolver_one ], [ %k_next, %holder_next ]
  %more_holders = icmp slt i64 %k, %count
  br i1 %more_holders, label %holder_one, label %resolver_next
holder_one:
  %holder_at = getelementptr ptr, ptr %handles, i64 %k
  %holding = load atomic ptr, ptr %holder_at monotonic, align 8
  %k_next = add i64 %k, 1
  %holder_open = icmp ne ptr %holding, null
  br i1 %holder_open, label %holder_look, label %holder_next
holder_look:
  %resolver_function = call ptr @dlsym(ptr %holding, ptr %resolver_name)
  %has_resolver = icmp ne ptr %resolver_function, null
  br i1 %has_resolver, label %ask, label %holder_next
ask:
  %resolved = call ptr %resolver_function(ptr %name)
  %resolved_word = ptrtoint ptr %resolved to i64
  %above_codes = icmp ugt i64 %resolved_word, 3
  %not_all_ones = icmp ne i64 %resolved_word, -1
  %plausible = and i1 %above_codes, %not_all_ones
  br i1 %plausible, label %resolved_done, label %holder_next
resolved_done:
  ret ptr %resolved
holder_next:
  br label %holder
resolver_next:
  br label %resolver
missing:
  ret ptr null
}

define linkonce_odr ptr @__ada_dynamic_bind(ptr %library, ptr %name, ptr %slot) uwtable {
entry:
  %message = alloca [256 x i8], align 1
  %opened_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 6
  %state = load atomic i32, ptr %opened_at acquire, align 4
  %ready = icmp eq i32 %state, 1
  br i1 %ready, label %look, label %claim
claim:
  %swap = cmpxchg ptr %opened_at, i32 0, i32 2 acquire acquire
  %won = extractvalue { i32, i1 } %swap, 1
  br i1 %won, label %open, label %wait
open:
  call void @__ada_dynamic_open(ptr %library)
  store atomic i32 1, ptr %opened_at release, align 4
  br label %look
wait:
  %seen = load atomic i32, ptr %opened_at acquire, align 4
  %settled = icmp eq i32 %seen, 1
  br i1 %settled, label %look, label %pause
pause:
  call void @__ada_cpu_relax()
  br label %wait
look:
  %found = call ptr @__ada_dynamic_find(ptr %library, ptr %name)
  %absent = icmp eq ptr %found, null
  br i1 %absent, label %refuse, label %keep
keep:
  store atomic ptr %found, ptr %slot release, align 8
  ret ptr %found
refuse:
  %spelled_at = getelementptr { ptr, ptr, ptr, ptr, i64, i64, i32 }, ptr %library, i32 0, i32 3
  %spelled = load ptr, ptr %spelled_at
  %written = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %message, i64 256, ptr @__ada_dynamic_missing, ptr %name, ptr %spelled)
  %length = call i64 @strlen(ptr %message)
  call void @__ada_pend_text(ptr %message, i64 %length)
  %program_error = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %program_error)
  unreachable
}

@sparrow__crypto.dl.file.0 = linkonce_odr constant [15 x i8] c"libcrypto.so.3\00"
@sparrow__crypto.dl.file.1 = linkonce_odr constant [13 x i8] c"libcrypto.so\00"
@sparrow__crypto.dl.file.2 = linkonce_odr constant [20 x i8] c"libcrypto-3-x64.dll\00"
@sparrow__crypto.dl.file.3 = linkonce_odr constant [18 x i8] c"libcrypto.3.dylib\00"
@sparrow__crypto.dl.spelled = linkonce_odr constant [69 x i8] c"libcrypto.so.3, libcrypto.so, libcrypto-3-x64.dll, libcrypto.3.dylib\00"
@sparrow__crypto.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__crypto.dl.file.0, ptr @sparrow__crypto.dl.file.1, ptr @sparrow__crypto.dl.file.2, ptr @sparrow__crypto.dl.file.3]
@sparrow__crypto.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__crypto.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__crypto.dl.files, ptr @sparrow__crypto.dl.handles, ptr null, ptr @sparrow__crypto.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__crypto__macs__c_hmac_s2704806244.name = linkonce_odr constant [5 x i8] c"HMAC\00"
@sparrow__crypto__macs__c_hmac_s2704806244.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %p0, i64 %p1, i32 %p2, i64 %p3, i64 %p4, i64 %p5, ptr %p6) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__macs__c_hmac_s2704806244.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__macs__c_hmac_s2704806244.name, ptr @sparrow__crypto__macs__c_hmac_s2704806244.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i32 %p2, i64 %p3, i64 %p4, i64 %p5, ptr %p6)
  ret i64 %result
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"



; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8, {ptr, ptr})
declare i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr})
declare void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr})
declare void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
declare i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8)
declare {ptr, ptr} @sparrow__crypto__libcrypto__name_of_s2201832625(i8)
declare i8 @sparrow__crypto__libcrypto__has_kdf_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr}, {ptr, ptr}, i32)
declare {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__image_s3903280918(i64)
declare {ptr, ptr} @sparrow__strings__image_s4000210170(i32)
declare i64 @sparrow__strings__value_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64)
declare {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64, i32)
declare i8 @sparrow__strings__to_lower_s3252237061(i8)
declare i8 @sparrow__strings__to_upper_s3252237061(i8)
declare {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_upper_s2511072277({ptr, ptr})
declare i32 @sparrow__strings__index_s3792999481({ptr, ptr}, {ptr, ptr}, i8)
declare i32 @sparrow__strings__index_s4229855066({ptr, ptr}, {ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__index_s2386504720({ptr, ptr}, i8, i8)
declare i32 @sparrow__strings__count_s3374516824({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr}, i32, i8)
declare {ptr, ptr} @sparrow__strings__tail_s2408407475({ptr, ptr}, i32, i8)
declare i32 @sparrow__strings__hash_s2236311633({ptr, ptr})
declare i32 @sparrow__strings__hash_case_insensitive_s2236311633({ptr, ptr})
declare i8 @sparrow__strings__equal_case_insensitive_s3429916118({ptr, ptr}, {ptr, ptr})
@sparrow__strings__null_str_unbound = external global ptr
declare ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr})
declare {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr nonnull readonly dereferenceable(24))
declare i32 @sparrow__strings__length_s4131204560(ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings__element_s3832266087(ptr nonnull readonly dereferenceable(24), i32)
declare {ptr, ptr} @sparrow__strings__slice_s2760011317(ptr nonnull readonly dereferenceable(24), i32, i32)
declare i32 @sparrow__strings__index_s3788277989(ptr nonnull readonly dereferenceable(24), {ptr, ptr}, i32)
declare ptr @sparrow__strings___26_s2719742189(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s2497048015(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare ptr @sparrow__strings___26_s3641713379({ptr, ptr}, ptr nonnull readonly dereferenceable(24))
declare ptr @sparrow__strings___26_s3229269726(ptr nonnull readonly dereferenceable(24), i8)
declare i8 @sparrow__strings___3d_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare i8 @sparrow__strings___3d_s3858517824(ptr nonnull readonly dereferenceable(24), {ptr, ptr})
declare i8 @sparrow__strings___3c_s2478752434(ptr nonnull readonly dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__append_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__append_s3950783022(ptr nonnull dereferenceable(24), i8)
declare void @sparrow__strings__append_s2483277851(ptr nonnull dereferenceable(24), ptr nonnull readonly dereferenceable(24))
declare void @sparrow__strings__set_s2452381181(ptr nonnull dereferenceable(24), {ptr, ptr})
declare void @sparrow__strings__replace_element_s3385204551(ptr nonnull dereferenceable(24), i32, i8)
declare void @sparrow__strings__delete_s3761450613(ptr nonnull dereferenceable(24), i32, i32)
declare void @sparrow__strings__insert_s2831483686(ptr nonnull dereferenceable(24), i32, {ptr, ptr})
declare i32 @sparrow__strings__hash_s2897655487(ptr nonnull readonly dereferenceable(24))

  ; [sparrow-crypto-macs.ads:19:4]
  ; CONST Max_Secret : i32

; ============================================================
; FUNCTION Algorithm_Of
  ; [sparrow-crypto-macs.ads:27:4]
; ============================================================
define i8 @sparrow__crypto__macs__algorithm_of_s3996487306(ptr nonnull readonly dereferenceable(149) %p0) inlinehint nounwind uwtable {
entry:
  %key_s12124 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-macs.ads:27:74]
  ; RETURN from Algorithm_Of
  %t6 = getelementptr i8, ptr %key_s12124, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Algorithm
  ; bound check omitted: the operands confine the value to Digest_Algorithm
  ret i8 %t7
}


; ============================================================
; FUNCTION Hmac
  ; [sparrow-crypto-macs.adb:16:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L4, label %L3, !prof !1  ; stack extent probe
L3:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L4
L4:
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec1(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 1 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec1(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec2(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 2 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec2(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec3(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 3 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec3(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec4(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 4 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec4(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec5(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 5 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec5(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec6(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 6 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec6(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec7(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 7 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec7(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec8(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; recursion copy 8 of 8: Hmac
define internal {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511.rec8(i8 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) alwaysinline {
entry:
  %algorithm_s12158 = alloca i8
  %secret_s12159 = alloca {ptr, ptr}
  %data_s12160 = alloca {ptr, ptr}
  %result_s12161 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %size_s12162 = alloca i32
  store i8 %p0, ptr %algorithm_s12158
  store {ptr, ptr} %p1, ptr %secret_s12159
  store {ptr, ptr} %p2, ptr %data_s12160
  ; [sparrow-crypto-macs.adb:17:7]
  ; VAR Result : {ptr, ptr}
  ; apply Digest_Length (function)
  %t5 = load i8, ptr %algorithm_s12158, !range !7
  %t6 = call i32 @sparrow__crypto__digest_length_s2919118214(i8 %t5)
  %t10 = icmp slt i32 1, 1
  %t11 = icmp sgt i32 %t6, 2147483647
  %t12 = or i1 %t10, %t11
  %t13 = icmp sle i32 1, %t6
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index range not compatible with index subtype
  unreachable
L6:
  %t17 = sext i32 1 to i64
  %t18 = sext i32 %t6 to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = mul i64 %t22, 1
  %t24 = icmp ugt i64 %t23, 2147483647
  br i1 %t24, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t25 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t25)  ; array object size exceeds INTEGER range
  unreachable
L9:
  %stack.now.26 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.27 = ptrtoint ptr %stack.now.26 to i64
  %frame.reaches = sub i64 %stack.now.addr.27, %t23  ; where this frame reaches
  %stack.floor.29 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.30 = icmp ugt i64 %frame.reaches, %stack.floor.29
  br i1 %stack.fits.30, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
  br label %L12
L12:
  %t31 = alloca i8, i64 %t23, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t31)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t6, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12161
  ; [sparrow-crypto-macs.adb:18:7]
  ; VAR Size : i32
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t37, ptr %size_s12162
  ; [sparrow-crypto-macs.adb:20:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t53 = sext i32 144 to i64
  %t52 = icmp sgt i64 %t50, %t53
  %t54 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L14, label %L15  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L14:
  ; [sparrow-crypto-macs.adb:21:10]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t56 = load i8, ptr %algorithm_s12158, !range !7
  ; apply Hash (function)
  %t57 = load i8, ptr %algorithm_s12158, !range !7
  %t58 = load {ptr, ptr}, ptr %secret_s12159
  %t59 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t57, {ptr, ptr} %t58)
  %t60 = load {ptr, ptr}, ptr %data_s12160
  %t61 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 %t56, {ptr, ptr} %t59, {ptr, ptr} %t60)
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = sext i32 %a1.first.65 to i64
  %t69 = sext i32 %a1.last.67 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = mul i64 %t73, 1
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.76, ptr %a.bounds.63, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t74, i1 false)
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr %a.bounds.76, 1
  ret {ptr, ptr} %fat.79
L15:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-crypto-macs.adb:23:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Hmac (function)
  ; apply Digest_Of (function)
  %t80 = load i8, ptr %algorithm_s12158, !range !7
  %t81 = call i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %t80)
  ; apply Start_Of (function)
  %t82 = load {ptr, ptr}, ptr %secret_s12159
  %t83 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t82)
  ; apply int (type conversion)
  %t85 = load {ptr, ptr}, ptr %secret_s12159
  %a.bounds.86 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t99 = sext i32 -2147483648 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L18, label %L17, !prof !1
L17:
  br label %L7  ; bound check
L18:
  %t104 = trunc i64 %t96 to i32
  ; apply Start_Of (function)
  %t105 = load {ptr, ptr}, ptr %data_s12160
  %t106 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t105)
  %t108 = load {ptr, ptr}, ptr %data_s12160
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %t122 = icmp uge i64 %t119, 0
  %t123 = icmp sge i64 %t119, 0
  %t124 = and i1 %t123, %t122
  %t125 = icmp ule i64 %t119, 18446744073709551615
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L20, label %L19, !prof !1
L19:
  br label %L7  ; bound check
L20:
  %t128 = load {ptr, ptr}, ptr %result_s12161
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %t127 = ptrtoint ptr %a.data.129 to i64  ; 'ADDRESS (array data)
  %t130 = getelementptr i8, ptr %size_s12162, i64 0  ; 'Access
  %t132 = call i64 @sparrow__crypto__macs__c_hmac_s2704806244(i64 %t81, i64 %t83, i32 %t104, i64 %t106, i64 %t119, i64 %t127, ptr %t130)
  %t134 = icmp eq i64 %t132, 0
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br label %Lorelse_check23
Lorelse_check23:
  br i1 %t136, label %Lorelse_done22, label %Lorelse_right21
Lorelse_right21:
  %t137 = load i32, ptr %size_s12162
  %t139 = load {ptr, ptr}, ptr %result_s12161
  %a.bounds.140 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t152 = zext i32 %t137 to i64
  %t151 = icmp ne i64 %t152, %t150
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br label %Lorelse_merge24
Lorelse_merge24:
  br label %Lorelse_done22
Lorelse_done22:
  %t155 = phi i1 [ true, %Lorelse_check23 ], [ %t154, %Lorelse_merge24 ]
  %t156 = zext i1 %t155 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-macs.adb:27:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t158 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd1, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.160)
  br label %L16
L26:
  br label %L16
  ; -- END IF
L16:
  ; [sparrow-crypto-macs.adb:29:7]
  ; RETURN from Hmac
  %t161 = load {ptr, ptr}, ptr %result_s12161
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = mul i64 %t173, 1
  %a.block.bytes.175 = add i64 %t174, 8  ; bounds and elements together
  %a.bounds.176 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.175)
  %a.data.177 = getelementptr i8, ptr %a.bounds.176, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.176, ptr %a.bounds.163, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.177, ptr %a.data.162, i64 %t174, i1 false)
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %a.data.177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr %a.bounds.176, 1
  ret {ptr, ptr} %fat.179
}


; ============================================================
; FUNCTION To_Hmac_Key
  ; [sparrow-crypto-macs.adb:32:4]
; ============================================================
define ptr @sparrow__crypto__macs__to_hmac_key_s3692073962(i8 %p0, {ptr, ptr} %p1) {
entry:
  %algorithm_s12163 = alloca i8
  %secret_s12164 = alloca {ptr, ptr}
  %kept_s12165 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %key_s12166 = alloca [149 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L28, label %L27, !prof !1  ; stack extent probe
L27:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L28
L28:
  store i8 %p0, ptr %algorithm_s12163
  store {ptr, ptr} %p1, ptr %secret_s12164
  ; [sparrow-crypto-macs.adb:33:7]
  ; CONST Kept : {ptr, ptr}
  ; [sparrow-crypto-macs.adb:33:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %secret_s12164
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = sext i32 %a1.first to i64
  %t13 = sext i32 %a1.last to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t20 = sext i32 144 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L30, label %L31  ; IF expression condition
L30:
  ; apply Hash (function)
  %t23 = load i8, ptr %algorithm_s12163, !range !7
  %t24 = load {ptr, ptr}, ptr %secret_s12164
  %t25 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 %t23, {ptr, ptr} %t24)
  br label %L32
L32:
  br label %L29
L31:
  %t26 = load {ptr, ptr}, ptr %secret_s12164
  br label %L33
L33:
  br label %L29
L29:
  %t27 = phi {ptr, ptr} [ %t25, %L32 ], [ %t26, %L33 ]
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = sext i32 %a1.first.31 to i64
  %t35 = sext i32 %a1.last.33 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %stack.now.40 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.41 = ptrtoint ptr %stack.now.40 to i64
  %frame.reaches = sub i64 %stack.now.addr.41, %t39  ; where this frame reaches
  %stack.floor.43 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.44 = icmp ugt i64 %frame.reaches, %stack.floor.43
  br i1 %stack.fits.44, label %L35, label %L34, !prof !1  ; stack extent probe
L34:
  call void @__ada_stack_check(i64 %t39)  ; storage exhaustion check
  br label %L35
L35:
  %t45 = alloca i8, i64 %t39, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t45)
  call void @llvm.memcpy.p0.p0.i64(ptr %t45, ptr %a.data, i64 %t39, i1 false)
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.31, ptr %a1.first.addr.47
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.33, ptr %a1.last.addr.48
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %kept_s12165
  ; [sparrow-crypto-macs.adb:34:7]
  ; VAR Key : ptr
  %t52 = getelementptr i8, ptr %key_s12166, i64 0  ; field
  %t53 = load i8, ptr %algorithm_s12163, !range !7
  store i8 %t53, ptr %t52
  %t54 = getelementptr i8, ptr %key_s12166, i64 1  ; field
  %t56 = load {ptr, ptr}, ptr %kept_s12165
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = sext i32 %a1.first.59 to i64
  %t63 = sext i32 %a1.last.61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = trunc i64 %t67 to i32
  %t71 = icmp sge i32 %t68, 0
  %t72 = icmp sle i32 %t68, 144
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L37, label %L36, !prof !1
L36:
  br label %L38
L38:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; bound check
  unreachable
L37:
  store i32 %t68, ptr %t54
  %t75 = getelementptr i8, ptr %key_s12166, i64 5  ; field
  call void @llvm.memset.p0.i64(ptr %t75, i8 0, i64 144, i1 false)  ; aggregate components 0 .. 143
  ; [sparrow-crypto-macs.adb:36:7]
  ; ASSIGN indexed/slice :=
  %t81 = getelementptr i8, ptr %key_s12166, i64 5  ; field
  %t82 = add i32 0, 1
  %t84 = load {ptr, ptr}, ptr %kept_s12165
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t90 = sext i32 %a1.first.87 to i64
  %t91 = sext i32 %a1.last.89 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = sext i32 %t82 to i64
  %t99 = icmp slt i64 %t96, 1
  %t100 = icmp sgt i64 %t96, 144
  %t101 = or i1 %t99, %t100
  %t102 = icmp slt i64 %t95, 1
  %t103 = or i1 %t101, %t102
  %t104 = icmp sgt i64 %t95, 144
  %t105 = or i1 %t103, %t104
  %t106 = icmp sle i64 %t96, %t95
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L39, label %L40, !prof !0
L39:
  br label %L38  ; slice bound outside array
L40:
  %t108 = sub i64 %t96, 1  ; slice start - array low
  %t109 = sext i64 %t96 to i128
  %t110 = sext i64 %t95 to i128
  %t111 = sub i128 %t110, %t109
  %t112 = add i128 %t111, 1
  %t113 = icmp sgt i128 %t109, %t110
  %t114 = select i1 %t113, i128 0, i128 %t112
  %t115 = trunc i128 %t114 to i64
  %t116 = load {ptr, ptr}, ptr %kept_s12165
  %a.data.118 = extractvalue {ptr, ptr} %t116, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %t116, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t125 = sext i32 %a1.first.122 to i64
  %t126 = sext i32 %a1.last.124 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = icmp ne i64 %t130, %t115
  br i1 %t131, label %L41, label %L42, !prof !0
L41:
  br label %L38  ; length check failed
L42:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t81, i64 %t108  ; &A (component)
  %a.elt.addr.133 = getelementptr inbounds [1 x i8], ptr %a.data.118, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.133, i64 %t115, i1 false)
  ; [sparrow-crypto-macs.adb:37:7]
  ; RETURN from To_Hmac_Key
  %t134 = call ptr @__ada_sec_stack_alloc(i64 149)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t134, ptr %key_s12166, i64 149, i1 false)  ; record return copy
  ret ptr %t134
}


; ============================================================
; FUNCTION Hmac
  ; [sparrow-crypto-macs.adb:40:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__macs__hmac_s3207821366(ptr nonnull readonly nocapture dereferenceable(149) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %data_s12168 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L44, label %L43, !prof !1  ; stack extent probe
L43:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L44
L44:
  %key_s12167 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12168
  ; [sparrow-crypto-macs.adb:41:12]
  ; RETURN from Hmac
  ; apply Hmac (function)
  %t6 = getelementptr i8, ptr %key_s12167, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Algorithm
  %t9 = getelementptr i8, ptr %key_s12167, i64 5  ; field
  %t10 = add i32 0, 1
  %t12 = getelementptr i8, ptr %key_s12167, i64 1  ; field
  %t13 = load i32, ptr %t12  ; .Length
  %t16 = icmp slt i32 %t10, 1
  %t17 = icmp sgt i32 %t10, 144
  %t18 = or i1 %t16, %t17
  %t19 = icmp slt i32 %t13, 1
  %t20 = or i1 %t18, %t19
  %t21 = icmp sgt i32 %t13, 144
  %t22 = or i1 %t20, %t21
  %t23 = icmp sle i32 %t10, %t13
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L45, label %L46, !prof !0
L45:
  br label %L47
L47:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; slice bound outside array
  unreachable
L46:
  %t26 = sub i32 %t10, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t9, i32 %t26  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t10, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t13, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t33 = load {ptr, ptr}, ptr %data_s12168
  %t34 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 %t7, {ptr, ptr} %fat, {ptr, ptr} %t33)
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.39
  %t41 = sext i32 %a1.first to i64
  %t42 = sext i32 %a1.last to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = mul i64 %t46, 1
  %a.block.bytes = add i64 %t47, 8  ; bounds and elements together
  %a.bounds.49 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.50 = getelementptr i8, ptr %a.bounds.49, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.49, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.50, ptr %a.data, i64 %t47, i1 false)
  %fat.data.51 = insertvalue {ptr, ptr} undef, ptr %a.data.50, 0
  %fat.52 = insertvalue {ptr, ptr} %fat.data.51, ptr %a.bounds.49, 1
  ret {ptr, ptr} %fat.52
}


; Package body elaboration
define void @sparrow__crypto__macs___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__crypto__macs__algorithm_of_s3996487306.elab  ; Algorithm_Of body elaborated
  store i1 true, ptr @sparrow__crypto__macs__hmac_s4182252511.elab  ; Hmac body elaborated
  store i1 true, ptr @sparrow__crypto__macs__to_hmac_key_s3692073962.elab  ; To_Hmac_Key body elaborated
  store i1 true, ptr @sparrow__crypto__macs__hmac_s3207821366.elab  ; Hmac body elaborated
  store i1 true, ptr @sparrow__crypto__macs.elab  ; Macs body elaborated
  ret void
}


; String constants
@sparrow__crypto__macs.elab = linkonce_odr global i1 false
@sparrow__crypto__macs__hmac_s4182252511.elab = linkonce_odr global i1 false
@sparrow__crypto__macs__to_hmac_key_s3692073962.elab = linkonce_odr global i1 false
@sparrow__crypto__macs__algorithm_of_s3996487306.elab = linkonce_odr global i1 false
@sparrow__crypto__macs__hmac_s3207821366.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [4 x i8] c"HMAC", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims


; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:43:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:45:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:47:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:50:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:52:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:54:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:56:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:58:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:61:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:63:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:65:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:67:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:69:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:72:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:74:3]
; ============================================================
; FUNCTION Shift_Left
  ; [turboada-runtime-legacy.ada:76:3]
; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
@system__system_name = linkonce_odr global i8 0
  ; [system.ads:10:1]
  ; [system.ads:11:1]
  ; CONST C_LONG_BITS : i32
  ; [system.ads:14:1]
  ; CONST NULL_ADDRESS : i64
; Spec-only package elaboration
define linkonce_odr void @system___elab() nounwind uwtable {
entry:
  ; elaborate SYSTEM_NAME
  store i8 0, ptr @system__system_name
  ret void
}

  ; [turboada-runtime-legacy.ada:90:3]
  ; CONST CHAR_BIT : i32
  ; [turboada-runtime-legacy.ada:91:3]
  ; CONST SCHAR_MIN : i32
  ; [turboada-runtime-legacy.ada:92:3]
  ; CONST SCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:93:3]
  ; CONST UCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:115:3]
  ; CONST nul : i8
@interfaces__c__nul = linkonce_odr global i8 0, align 4

; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:133:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:134:3]
; ============================================================
; FUNCTION Is_Nul_Terminated
  ; [turboada-runtime-legacy.ada:137:3]
; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:146:3]
; ============================================================
; FUNCTION Text_Length
  ; [turboada-runtime-legacy.ada:171:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:183:3]
; ============================================================
; PROCEDURE To_C
  ; [turboada-runtime-legacy.ada:191:3]
; ============================================================
; PROCEDURE To_Ada
  ; [turboada-runtime-legacy.ada:208:3]
; Package body elaboration
define linkonce_odr void @interfaces__c___elab() nounwind uwtable {
entry:
  ; elaborate nul
  %t5 = add i8 0, 0  ; First'FIRST
  store i8 %t5, ptr @interfaces__c__nul
  store i1 true, ptr @interfaces__c__to_c_s3694076133.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s3380838621.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__is_nul_terminated_s3399445180.elab  ; Is_Nul_Terminated body elaborated
  store i1 true, ptr @interfaces__c__to_c_s4199585234.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2966292888.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__to_c_s2947667258.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2233878263.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c.elab  ; C body elaborated
  ret void
}


; String constants
@interfaces__c.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s3694076133.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s3380838621.elab = linkonce_odr global i1 false
@interfaces__c__is_nul_terminated_s3399445180.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s4199585234.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2966292888.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s2947667258.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2233878263.elab = linkonce_odr global i1 false
; Protected type: Exclusive_Lock

; ============================================================
; FUNCTION Cursors_Prohibited
  ; [turboada-runtime-legacy.ada:2563:5]
; ============================================================
; FUNCTION Elements_Prohibited
  ; [turboada-runtime-legacy.ada:2564:5]
; Protected object: Serials
@ada__containers__balanced_trees__serials = linkonce_odr global [56 x i8] zeroinitializer, align 8  ; protected object
; Protected type: Object_Lock

; ============================================================
; FUNCTION New_Lock
  ; [turboada-runtime-legacy.ada:2595:5]
; ============================================================
; FUNCTION Lower
  ; [turboada-runtime-legacy.ada:4768:3]
; ============================================================
; FUNCTION Upper
  ; [turboada-runtime-legacy.ada:4770:3]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4781:5]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4786:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4790:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4794:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4798:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4802:3]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4807:3]
; ============================================================
; PROCEDURE Initialize
  ; [turboada-runtime-legacy.ada:4880:5]
; ============================================================
; PROCEDURE Finalize
  ; [turboada-runtime-legacy.ada:4885:5]
; ============================================================
; PROCEDURE Check_Cursors
  ; [turboada-runtime-legacy.ada:4890:5]
; ============================================================
; PROCEDURE Check_Elements
  ; [turboada-runtime-legacy.ada:4891:5]
; Protected body: Serials

; ============================================================
; PROCEDURE Next
  ; [turboada-runtime-legacy.ada:4893:7]
; ============================================================
; FUNCTION Fresh_Serial
  ; [turboada-runtime-legacy.ada:4895:5]
; ============================================================
; PROCEDURE Admit
  ; [turboada-runtime-legacy.ada:4899:7]
; ============================================================
; PROCEDURE Release
  ; [turboada-runtime-legacy.ada:4900:7]
; ============================================================
; PROCEDURE Take
  ; [turboada-runtime-legacy.ada:4905:5]
; ============================================================
; PROCEDURE Drop
  ; [turboada-runtime-legacy.ada:4911:5]
; Package body elaboration
define linkonce_odr void @ada__containers__balanced_trees___elab() nounwind uwtable {
entry:
  store i1 true, ptr @ada__containers__balanced_trees__initialize_s2860078277.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__finalize_s2860078277.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_cursors_s4070302389.elab  ; Check_Cursors body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_elements_s4070302389.elab  ; Check_Elements body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; Next body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__fresh_serial_s2162345698.elab  ; Fresh_Serial body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; Admit body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__guards.elab  ; Guards body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__indefinite.elab  ; Indefinite body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__trees.elab  ; Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__tables.elab  ; Tables body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__maps.elab  ; Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__sets.elab  ; Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_maps.elab  ; Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_sets.elab  ; Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees.elab  ; Balanced_Trees body elaborated
  ret void
}


; Package body elaboration
define linkonce_odr void @ada__containers___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L750, label %L749, !prof !1  ; stack extent probe
L749:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L750
L750:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L752, label %L751, !prof !1
L751:
  br label %L753
L753:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L752:
  %t13 = getelementptr i8, ptr %t5, i64 48  ; Count default
  store i32 %t6, ptr %t13
  store i1 true, ptr @ada__containers__exclusive_lock__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__initialize_s2835775280.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s2835775280.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s4129986124.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s4129986124.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__initialize_s3476503371.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__finalize_s3476503371.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__generic_sort.elab  ; Generic_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_array_sort.elab  ; Generic_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__generic_constrained_array_sort.elab  ; Generic_Constrained_Array_Sort body elaborated
  store i1 true, ptr @ada__containers__direct_storage.elab  ; Direct_Storage body elaborated
  store i1 true, ptr @ada__containers__indirect_storage.elab  ; Indirect_Storage body elaborated
  call void @ada__containers__balanced_trees___elab()  ; nested package body
  store i1 true, ptr @ada__containers__bounded_hashed_maps.elab  ; Bounded_Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_sets.elab  ; Bounded_Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__vector_core.elab  ; Vector_Core body elaborated
  store i1 true, ptr @ada__containers__list_core.elab  ; List_Core body elaborated
  store i1 true, ptr @ada__containers__holder_core.elab  ; Holder_Core body elaborated
  store i1 true, ptr @ada__containers.elab  ; Containers body elaborated
  ret void
}


; String constants
@ada__containers.elab = linkonce_odr global i1 false
@ada__containers__exclusive_lock__release_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__generic_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_constrained_array_sort.elab = linkonce_odr global i1 false
@ada__containers__generic_sort.elab = linkonce_odr global i1 false
@ada__containers__direct_storage.elab = linkonce_odr global i1 false
@ada__containers__indirect_storage.elab = linkonce_odr global i1 false
@ada__containers__vector_core.elab = linkonce_odr global i1 false
@ada__containers__list_core.elab = linkonce_odr global i1 false
@ada__containers__holder_core.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__initialize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__finalize_s2860078277.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_cursors_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_elements_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__serials__next_s2701081346.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__fresh_serial_s2162345698.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__indefinite.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__trees.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__tables.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__sets.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_maps.elab = linkonce_odr global i1 false
@ada__containers__bounded_hashed_sets.elab = linkonce_odr global i1 false
@ada__containers__initialize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__finalize_s2835775280.elab = linkonce_odr global i1 false
@ada__containers__initialize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__finalize_s4129986124.elab = linkonce_odr global i1 false
@ada__containers__initialize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__finalize_s3476503371.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees.elab = linkonce_odr global i1 false
declare i32 @sparrow__crypto__digest_length_s2919118214(i8)  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 6}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 -128}
!10 = !{i8 0, i8 2}
!11 = !{i32 1, i32 -2147483648}
!12 = !{i8 0, i8 3}
