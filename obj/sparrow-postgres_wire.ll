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
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i32 @getrlimit (i32, ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare float @llvm.fabs.f32 (float)
declare double @llvm.fabs.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; External Ada subprogram declarations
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

  ; [sparrow-postgres_wire.ads:13:4]
  ; CONST Null_Length : i32
  ; [sparrow-postgres_wire.ads:15:4]
  ; CONST Max_Buffer_Length : i32

; ============================================================
; FUNCTION Framed
  ; [sparrow-postgres_wire.ads:18:4]
; ============================================================
define i8 @sparrow__postgres_wire__framed_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %data_s11967 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %data_s11967
  ; [sparrow-postgres_wire.ads:18:67]
  ; RETURN from Framed
  %t6 = load {ptr, ptr}, ptr %data_s11967
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t10 = add i32 0, 1
  %t11 = icmp eq i32 %a1.first, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_check5
Landthen_check5:
  br i1 %t13, label %Landthen_right3, label %Landthen_done4
Landthen_right3:
  %t15 = load {ptr, ptr}, ptr %data_s11967
  %a.bounds.16 = extractvalue {ptr, ptr} %t15, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = add i32 0, 0
  %t21 = icmp sge i32 %a1.last, %t19
  %t22 = icmp sle i32 %a1.last, 1073741824
  %t23 = and i1 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_merge6
Landthen_merge6:
  br label %Landthen_done4
Landthen_done4:
  %t26 = phi i1 [ false, %Landthen_check5 ], [ %t25, %Landthen_merge6 ]
  %t27 = zext i1 %t26 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t27
}

  ; [sparrow-postgres_wire.ads:26:4]
  ; CONST Null_Field : ptr
@sparrow__postgres_wire__null_field = global [8 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Is_Null
  ; [sparrow-postgres_wire.ads:28:4]
; ============================================================
define i8 @sparrow__postgres_wire__is_null_s2489831448(ptr nonnull readonly dereferenceable(8) %p0) inlinehint nounwind uwtable {
entry:
  %item_s11971 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.ads:28:67]
  ; RETURN from Is_Null
  %t6 = getelementptr i8, ptr %item_s11971, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Length
  %t9 = icmp eq i32 %t7, -1
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Inside
  ; [sparrow-postgres_wire.ads:31:4]
; ============================================================
define i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %data_s11973 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %data_s11973
  %item_s11974 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.ads:32:61]
  ; RETURN from Inside
  %t6 = getelementptr i8, ptr %item_s11974, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Length
  %t8 = add i32 0, 0
  %t9 = icmp sge i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check13
Landthen_check13:
  br i1 %t11, label %Landthen_right11, label %Landthen_done12
Landthen_right11:
  %t13 = getelementptr i8, ptr %item_s11974, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .Position
  %t16 = load {ptr, ptr}, ptr %data_s11973
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t20 = icmp sge i32 %t14, %a1.first
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_merge14
Landthen_merge14:
  br label %Landthen_done12
Landthen_done12:
  %t23 = phi i1 [ false, %Landthen_check13 ], [ %t22, %Landthen_merge14 ]
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_check17
Landthen_check17:
  br i1 %t25, label %Landthen_right15, label %Landthen_done16
Landthen_right15:
  %t27 = getelementptr i8, ptr %item_s11974, i64 4  ; field
  %t28 = load i32, ptr %t27  ; .Length
  %t30 = load {ptr, ptr}, ptr %data_s11973
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = getelementptr i8, ptr %item_s11974, i64 0  ; field
  %t36 = load i32, ptr %t35  ; .Position
  %t38 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L18, label %L19, !prof !0
L18:
  br label %L20
L20:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; arithmetic overflow
  unreachable
L19:
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t39, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L21, label %L22, !prof !0
L21:
  br label %L20  ; arithmetic overflow
L22:
  %t47 = icmp sle i32 %t28, %t45
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge23
Landthen_merge23:
  br label %Landthen_done16
Landthen_done16:
  %t50 = phi i1 [ false, %Landthen_check17 ], [ %t49, %Landthen_merge23 ]
  %t51 = zext i1 %t50 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t51
}


; ============================================================
; FUNCTION Byte
  ; [sparrow-postgres_wire.adb:10:4]
; ============================================================
define i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %data_s11986 = alloca {ptr, ptr}
  %position_s11987 = alloca i32
  store {ptr, ptr} %p0, ptr %data_s11986
  store i32 %p1, ptr %position_s11987
  ; [sparrow-postgres_wire.adb:11:19]
  ; RETURN from Byte
  ; apply Unsigned_32 (type conversion)
  ; apply Data (symbol)
  %t6 = load {ptr, ptr}, ptr %data_s11986
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i32, ptr %position_s11987, !range !7
  %a.last = sext i32 %t13 to i64
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t15  ; index - first
  %t18 = sub i64 %t16, %t15
  %t19 = add i64 %t18, 1
  %t20 = icmp slt i64 %t19, 1
  %index.room = select i1 %t20, i64 0, i64 %t19  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L26, label %L27, !prof !0
L26:
  br label %L28
L28:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L27:
  %t24 = sext i32 %t13 to i64
  %t25 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t24, %t25  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t29 = zext i8 %a.elt to i32
  %t32 = icmp uge i32 %t29, 0
  %t33 = icmp sge i32 %t29, 0
  %t34 = and i1 %t33, %t32
  %t35 = icmp ule i32 %t29, 4294967295
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L30, label %L29, !prof !1
L29:
  br label %L28  ; bound check
L30:
  ; bound check omitted: the operands confine the value to Unsigned_32
  ret i32 %t29
}


; ============================================================
; FUNCTION Word
  ; [sparrow-postgres_wire.adb:17:4]
; ============================================================
define i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %data_s11988 = alloca {ptr, ptr}
  %position_s11989 = alloca i32
  store {ptr, ptr} %p0, ptr %data_s11988
  store i32 %p1, ptr %position_s11989
  ; [sparrow-postgres_wire.adb:19:52]
  ; RETURN from Word
  ; apply Shift_Left (function)
  ; apply Byte (function)
  %t5 = load {ptr, ptr}, ptr %data_s11988
  %t6 = load i32, ptr %position_s11989, !range !7
  %t7 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t5, i32 %t6)
  %t8 = add i32 0, 24
  %t11 = icmp sge i32 %t8, 0
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L34, label %L33, !prof !1
L33:
  br label %L35
L35:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L34:
  %t15 = call i32 @interfaces__shift_left_s3803206274(i32 %t7, i32 %t8)
  ; apply Shift_Left (function)
  ; apply Byte (function)
  %t16 = load {ptr, ptr}, ptr %data_s11988
  %t17 = load i32, ptr %position_s11989, !range !7
  %t18 = add i32 0, 1
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t17, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L36, label %L37, !prof !0
L36:
  br label %L35  ; arithmetic overflow
L37:
  %t23 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t16, i32 %t21)
  %t24 = add i32 0, 16
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L39, label %L38, !prof !1
L38:
  br label %L35  ; bound check
L39:
  %t30 = call i32 @interfaces__shift_left_s3803206274(i32 %t23, i32 %t24)
  %t31 = or i32 %t15, %t30
  ; apply Shift_Left (function)
  ; apply Byte (function)
  %t32 = load {ptr, ptr}, ptr %data_s11988
  %t33 = load i32, ptr %position_s11989, !range !7
  %t34 = add i32 0, 2
  %t36 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t33, i32 %t34)
  %t37 = extractvalue {i32, i1} %t36, 0
  %t38 = extractvalue {i32, i1} %t36, 1
  br i1 %t38, label %L40, label %L41, !prof !0
L40:
  br label %L35  ; arithmetic overflow
L41:
  %t39 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t32, i32 %t37)
  %t40 = add i32 0, 8
  %t43 = icmp sge i32 %t40, 0
  %t44 = icmp sle i32 %t40, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L43, label %L42, !prof !1
L42:
  br label %L35  ; bound check
L43:
  %t46 = call i32 @interfaces__shift_left_s3803206274(i32 %t39, i32 %t40)
  %t47 = or i32 %t31, %t46
  ; apply Byte (function)
  %t48 = load {ptr, ptr}, ptr %data_s11988
  %t49 = load i32, ptr %position_s11989, !range !7
  %t50 = add i32 0, 3
  %t52 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t49, i32 %t50)
  %t53 = extractvalue {i32, i1} %t52, 0
  %t54 = extractvalue {i32, i1} %t52, 1
  br i1 %t54, label %L44, label %L45, !prof !0
L44:
  br label %L35  ; arithmetic overflow
L45:
  %t55 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t48, i32 %t53)
  %t56 = or i32 %t47, %t55
  ret i32 %t56
}


; ============================================================
; FUNCTION Short
  ; [sparrow-postgres_wire.adb:25:4]
; ============================================================
define i32 @sparrow__postgres_wire__short_s2920819091({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %data_s11990 = alloca {ptr, ptr}
  %position_s11991 = alloca i32
  store {ptr, ptr} %p0, ptr %data_s11990
  store i32 %p1, ptr %position_s11991
  ; [sparrow-postgres_wire.adb:26:45]
  ; RETURN from Short
  ; apply NATURAL (type conversion)
  ; apply Byte (function)
  %t5 = load {ptr, ptr}, ptr %data_s11990
  %t6 = load i32, ptr %position_s11991, !range !7
  %t7 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t5, i32 %t6)
  %t10 = zext i32 %t7 to i64
  %t11 = sext i32 0 to i64
  %t12 = sext i32 2147483647 to i64
  %t13 = icmp sge i64 %t10, %t11
  %t14 = icmp sle i64 %t10, %t12
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L49, label %L48, !prof !1
L48:
  br label %L50
L50:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L49:
  %t17 = add i32 0, 256
  %t19 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t7, i32 %t17)
  %t20 = extractvalue {i32, i1} %t19, 0
  %t21 = extractvalue {i32, i1} %t19, 1
  br i1 %t21, label %L51, label %L52, !prof !0
L51:
  br label %L50  ; arithmetic overflow
L52:
  ; apply NATURAL (type conversion)
  ; apply Byte (function)
  %t22 = load {ptr, ptr}, ptr %data_s11990
  %t23 = load i32, ptr %position_s11991, !range !7
  %t24 = add i32 0, 1
  %t26 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t23, i32 %t24)
  %t27 = extractvalue {i32, i1} %t26, 0
  %t28 = extractvalue {i32, i1} %t26, 1
  br i1 %t28, label %L53, label %L54, !prof !0
L53:
  br label %L50  ; arithmetic overflow
L54:
  %t29 = call i32 @sparrow__postgres_wire__byte_s4141967080({ptr, ptr} %t22, i32 %t27)
  %t32 = zext i32 %t29 to i64
  %t33 = sext i32 0 to i64
  %t34 = sext i32 2147483647 to i64
  %t35 = icmp sge i64 %t32, %t33
  %t36 = icmp sle i64 %t32, %t34
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L56, label %L55, !prof !1
L55:
  br label %L50  ; bound check
L56:
  %t39 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t20, i32 %t29)
  %t40 = extractvalue {i32, i1} %t39, 0
  %t41 = extractvalue {i32, i1} %t39, 1
  br i1 %t41, label %L57, label %L58, !prof !0
L57:
  br label %L50  ; arithmetic overflow
L58:
  ret i32 %t40
}


; ============================================================
; FUNCTION Signed_Word
  ; [sparrow-postgres_wire.adb:32:4]
; ============================================================
define i64 @sparrow__postgres_wire__signed_word_s2547977187({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %data_s11993 = alloca {ptr, ptr}
  %position_s11994 = alloca i32
  store {ptr, ptr} %p0, ptr %data_s11993
  store i32 %p1, ptr %position_s11994
  ; [sparrow-postgres_wire.adb:33:36]
  ; RETURN from Signed_Word
  ; apply Long (type conversion)
  ; apply Word (function)
  %t5 = load {ptr, ptr}, ptr %data_s11993
  %t6 = load i32, ptr %position_s11994, !range !7
  %t7 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t5, i32 %t6)
  ; bound check omitted: the operands confine the value to Long
  %t8 = zext i32 %t7 to i64
  ; [sparrow-postgres_wire.adb:33:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Word (function)
  %t9 = load {ptr, ptr}, ptr %data_s11993
  %t10 = load i32, ptr %position_s11994, !range !7
  %t11 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t9, i32 %t10)
  %t12 = add i32 0, 2
  %t13 = add i32 0, 31
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L63, label %L62, !prof !0
L63:
  br label %L64
L64:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L62:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t24 = icmp uge i32 %t11, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L65, label %L66  ; IF expression condition
L65:
  %t27 = add i64 0, 4294967296
  %t28 = trunc i64 %t27 to i32
  br label %L67
L67:
  br label %L61
L66:
  %t29 = add i32 0, 0
  br label %L68
L68:
  br label %L61
L61:
  %t30 = phi i32 [ %t28, %L67 ], [ %t29, %L68 ]
  %t32 = sext i32 %t30 to i64
  %t33 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t8, i64 %t32)
  %t34 = extractvalue {i64, i1} %t33, 0
  %t35 = extractvalue {i64, i1} %t33, 1
  br i1 %t35, label %L69, label %L70, !prof !0
L69:
  br label %L64  ; arithmetic overflow
L70:
  ret i64 %t34
}


; ============================================================
; PROCEDURE Next_Column
  ; [sparrow-postgres_wire.adb:39:4]
; ============================================================
define void @sparrow__postgres_wire__next_column_s2650395296({ptr, ptr} %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(8) %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4) {
entry:
  %data_s11995 = alloca {ptr, ptr}
  %last_s11996 = alloca i32
  %length_s12000 = alloca i64
  %t62 = alloca [8 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %data_s11995
  store i32 %p1, ptr %last_s11996
  %position_s11997 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %item_s11998 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %valid_s11999 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:46:7]
  ; VAR Length : i64
  ; [sparrow-postgres_wire.adb:48:7]
  ; ASSIGN Item :=
  call void @llvm.memmove.p0.p0.i64(ptr %item_s11998, ptr @sparrow__postgres_wire__null_field, i64 8, i1 false)
  ; [sparrow-postgres_wire.adb:49:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11999  ; assignment
  ; [sparrow-postgres_wire.adb:50:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i32, ptr %position_s11997, !range !7
  %t11 = load i32, ptr %last_s11996, !range !8
  %t12 = add i32 0, 3
  %t14 = sub nsw i32 %t11, %t12  ; wrapping here is erroneous or impossible
  %t15 = icmp sgt i32 %t10, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Lorelse_check76
Lorelse_check76:
  br i1 %t17, label %Lorelse_done75, label %Lorelse_right74
Lorelse_right74:
  %t18 = load i32, ptr %last_s11996, !range !8
  %t19 = add i32 0, 4
  %t20 = icmp slt i32 %t18, %t19
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_merge77
Lorelse_merge77:
  br label %Lorelse_done75
Lorelse_done75:
  %t23 = phi i1 [ true, %Lorelse_check76 ], [ %t22, %Lorelse_merge77 ]
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br i1 %t25, label %L78, label %L79  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L78:
  ; [sparrow-postgres_wire.adb:51:10]
  ; RETURN from Next_Column
  ret void
L79:
  br label %L73
  ; -- END IF
L73:
  ; [sparrow-postgres_wire.adb:53:7]
  ; ASSIGN Length :=
  ; apply Signed_Word (function)
  %t26 = load {ptr, ptr}, ptr %data_s11995
  %t27 = load i32, ptr %position_s11997, !range !7
  %t28 = call i64 @sparrow__postgres_wire__signed_word_s2547977187({ptr, ptr} %t26, i32 %t27)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t28, ptr %length_s12000  ; assignment
  ; [sparrow-postgres_wire.adb:54:7]
  ; IF statement
  ; -- evaluate condition
  %t30 = load i64, ptr %length_s12000
  %t33 = sext i32 -1 to i64
  %t32 = icmp slt i64 %t30, %t33
  %t34 = zext i1 %t32 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_check83
Lorelse_check83:
  br i1 %t35, label %Lorelse_done82, label %Lorelse_right81
Lorelse_right81:
  %t36 = load i64, ptr %length_s12000
  ; apply Long (type conversion)
  %t37 = load i32, ptr %last_s11996, !range !8
  %t38 = load i32, ptr %position_s11997, !range !7
  %t39 = add i32 0, 4
  %t41 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t38, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L84, label %L85, !prof !0
L84:
  br label %L86
L86:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; arithmetic overflow
  unreachable
L85:
  %t46 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t37, i32 %t42)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L87, label %L88, !prof !0
L87:
  br label %L86  ; arithmetic overflow
L88:
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t47, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L89, label %L90, !prof !0
L89:
  br label %L86  ; arithmetic overflow
L90:
  ; bound check omitted: the operands confine the value to Long
  %t54 = sext i32 %t52 to i64
  %t55 = icmp sgt i64 %t36, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Lorelse_merge91
Lorelse_merge91:
  br label %Lorelse_done82
Lorelse_done82:
  %t58 = phi i1 [ true, %Lorelse_check83 ], [ %t57, %Lorelse_merge91 ]
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L92, label %L93  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L92:
  ; [sparrow-postgres_wire.adb:55:10]
  ; RETURN from Next_Column
  ret void
L93:
  br label %L80
  ; -- END IF
L80:
  ; [sparrow-postgres_wire.adb:57:7]
  ; ASSIGN Item :=
  %t63 = getelementptr i8, ptr %t62, i64 0  ; field
  %t64 = load i32, ptr %position_s11997, !range !7
  %t65 = add i32 0, 4
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t64, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L94, label %L95, !prof !0
L94:
  br label %L86  ; arithmetic overflow
L95:
  store i32 %t68, ptr %t63
  %t70 = getelementptr i8, ptr %t62, i64 4  ; field
  ; apply INTEGER (type conversion)
  %t71 = load i64, ptr %length_s12000
  %t74 = sext i32 -2147483648 to i64
  %t75 = sext i32 2147483647 to i64
  %t76 = icmp sge i64 %t71, %t74
  %t77 = icmp sle i64 %t71, %t75
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L97, label %L96, !prof !1
L96:
  br label %L86  ; bound check
L97:
  %t79 = trunc i64 %t71 to i32
  %t82 = icmp sge i32 %t79, -1
  %t83 = icmp sle i32 %t79, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L99, label %L98, !prof !1
L98:
  br label %L86  ; bound check
L99:
  store i32 %t79, ptr %t70
  call void @llvm.memmove.p0.p0.i64(ptr %item_s11998, ptr %t62, i64 8, i1 false)
  ; [sparrow-postgres_wire.adb:58:7]
  ; ASSIGN Position :=
  %t86 = load i32, ptr %position_s11997, !range !7
  %t87 = add i32 0, 4
  %t89 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t86, i32 %t87)
  %t90 = extractvalue {i32, i1} %t89, 0
  %t91 = extractvalue {i32, i1} %t89, 1
  br i1 %t91, label %L100, label %L101, !prof !0
L100:
  br label %L86  ; arithmetic overflow
L101:
  %t94 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t95 = load i32, ptr %t94  ; .Length
  %t96 = add i32 0, 0
  %t97 = icmp sgt i32 %t95, %t96
  %t92 = select i1 %t97, i32 %t95, i32 %t96  ; 'MAX
  %t99 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t90, i32 %t92)
  %t100 = extractvalue {i32, i1} %t99, 0
  %t101 = extractvalue {i32, i1} %t99, 1
  br i1 %t101, label %L102, label %L103, !prof !0
L102:
  br label %L86  ; arithmetic overflow
L103:
  %t105 = icmp sge i32 %t100, 1
  %t106 = icmp sle i32 %t100, 2147483647
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L105, label %L104, !prof !1
L104:
  br label %L86  ; bound check
L105:
  store i32 %t100, ptr %position_s11997  ; assignment
  ; [sparrow-postgres_wire.adb:59:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s11999  ; assignment
  ret void
}


; ============================================================
; FUNCTION Error_Field
  ; [sparrow-postgres_wire.adb:66:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres_wire__error_field_s3206232480({ptr, ptr} %p0, i32 %p1, i32 %p2, i8 %p3) {
entry:
  %data_s12001 = alloca {ptr, ptr}
  %first_s12002 = alloca i32
  %last_s12003 = alloca i32
  %code_s12004 = alloca i8
  %position_s12005 = alloca i32
  %field_code_s12006 = alloca i8, align 2
  %terminator_s12007 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %data_s12001
  store i32 %p1, ptr %first_s12002
  store i32 %p2, ptr %last_s12003
  store i8 %p3, ptr %code_s12004
  ; [sparrow-postgres_wire.adb:67:7]
  ; VAR Position : i32
  %t5 = load i32, ptr %first_s12002, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %position_s12005
  ; [sparrow-postgres_wire.adb:69:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L108
  ; -- loop header (L108)
L108:
  ; -- WHILE condition
  %t7 = load i32, ptr %position_s12005, !range !7
  %t8 = load i32, ptr %last_s12003, !range !8
  %t9 = icmp sle i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check113
Landthen_check113:
  br i1 %t11, label %Landthen_right111, label %Landthen_done112
Landthen_right111:
  ; apply Data (symbol)
  %t12 = load {ptr, ptr}, ptr %data_s12001
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = load i32, ptr %position_s12005, !range !7
  %a.last = sext i32 %t19 to i64
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t21  ; index - first
  %t24 = sub i64 %t22, %t21
  %t25 = add i64 %t24, 1
  %t26 = icmp slt i64 %t25, 1
  %index.room = select i1 %t26, i64 0, i64 %t25  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L114, label %L115, !prof !0
L114:
  br label %L116
L116:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; index check failed
  unreachable
L115:
  %t30 = sext i32 %t19 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t36 = icmp ne i8 %a.elt, 0
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge117
Landthen_merge117:
  br label %Landthen_done112
Landthen_done112:
  %t39 = phi i1 [ false, %Landthen_check113 ], [ %t38, %Landthen_merge117 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L109, label %L110  ; WHILE cond -> body/exit
  ; -- loop body (L109)
L109:
  ; [sparrow-postgres_wire.adb:70:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres_wire.adb:71:13]
  ; CONST Field_Code : i8
  ; apply Data (symbol)
  %t42 = load {ptr, ptr}, ptr %data_s12001
  %a.data.43 = extractvalue {ptr, ptr} %t42, 0
  %a.bounds.44 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = load i32, ptr %position_s12005, !range !7
  %a.last.50 = sext i32 %t49 to i64
  %t51 = sext i32 %a1.first.46 to i64
  %t52 = sext i32 %a1.last.48 to i64
  %index.offset.53 = sub i64 %a.last.50, %t51  ; index - first
  %t54 = sub i64 %t52, %t51
  %t55 = add i64 %t54, 1
  %t56 = icmp slt i64 %t55, 1
  %index.room.57 = select i1 %t56, i64 0, i64 %t55  ; the elements
  %index.outside.58 = icmp uge i64 %index.offset.53, %index.room.57
  br i1 %index.outside.58, label %L118, label %L119, !prof !0
L118:
  br label %L116  ; index check failed
L119:
  %t59 = sext i32 %t49 to i64
  %t60 = sext i32 %a1.first.46 to i64
  %elt.offset.61 = sub nsw i64 %t59, %t60  ; index - A'FIRST
  %a.elt.addr.62 = getelementptr inbounds i8, ptr %a.data.43, i64 %elt.offset.61  ; &A (I)
  %a.elt.63 = load i8, ptr %a.elt.addr.62  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.63, ptr %field_code_s12006
  ; [sparrow-postgres_wire.adb:72:13]
  ; VAR Terminator : i32
  %t64 = load i32, ptr %position_s12005, !range !7
  %t65 = add i32 0, 1
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t64, i32 %t65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L120, label %L121, !prof !0
L120:
  br label %L116  ; arithmetic overflow
L121:
  store i32 %t68, ptr %terminator_s12007
  ; [sparrow-postgres_wire.adb:74:13]
  ; LOOP (anonymous)
  %iteration.mark.70 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L122
  ; -- loop header (L122)
L122:
  ; -- WHILE condition
  %t71 = load i32, ptr %terminator_s12007, !range !7
  %t72 = load i32, ptr %last_s12003, !range !8
  %t73 = icmp sle i32 %t71, %t72
  %t74 = zext i1 %t73 to i8
  %t75 = icmp ne i8 %t74, 0
  br label %Landthen_check127
Landthen_check127:
  br i1 %t75, label %Landthen_right125, label %Landthen_done126
Landthen_right125:
  ; apply Data (symbol)
  %t76 = load {ptr, ptr}, ptr %data_s12001
  %a.data.77 = extractvalue {ptr, ptr} %t76, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = load i32, ptr %terminator_s12007, !range !7
  %a.last.84 = sext i32 %t83 to i64
  %t85 = sext i32 %a1.first.80 to i64
  %t86 = sext i32 %a1.last.82 to i64
  %index.offset.87 = sub i64 %a.last.84, %t85  ; index - first
  %t88 = sub i64 %t86, %t85
  %t89 = add i64 %t88, 1
  %t90 = icmp slt i64 %t89, 1
  %index.room.91 = select i1 %t90, i64 0, i64 %t89  ; the elements
  %index.outside.92 = icmp uge i64 %index.offset.87, %index.room.91
  br i1 %index.outside.92, label %L128, label %L129, !prof !0
L128:
  br label %L116  ; index check failed
L129:
  %t93 = sext i32 %t83 to i64
  %t94 = sext i32 %a1.first.80 to i64
  %elt.offset.95 = sub nsw i64 %t93, %t94  ; index - A'FIRST
  %a.elt.addr.96 = getelementptr inbounds i8, ptr %a.data.77, i64 %elt.offset.95  ; &A (I)
  %a.elt.97 = load i8, ptr %a.elt.addr.96  ; A (I)
  %t99 = icmp ne i8 %a.elt.97, 0
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_merge130
Landthen_merge130:
  br label %Landthen_done126
Landthen_done126:
  %t102 = phi i1 [ false, %Landthen_check127 ], [ %t101, %Landthen_merge130 ]
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L123, label %L124  ; WHILE cond -> body/exit
  ; -- loop body (L123)
L123:
  ; [sparrow-postgres_wire.adb:75:16]
  ; ASSIGN Terminator :=
  %t105 = load i32, ptr %terminator_s12007, !range !7
  %t106 = add i32 0, 1
  %t108 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t105, i32 %t106)
  %t109 = extractvalue {i32, i1} %t108, 0
  %t110 = extractvalue {i32, i1} %t108, 1
  br i1 %t110, label %L131, label %L132, !prof !0
L131:
  br label %L116  ; arithmetic overflow
L132:
  %t114 = icmp sge i32 %t109, 1
  %t115 = icmp sle i32 %t109, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L134, label %L133, !prof !1
L133:
  br label %L116  ; bound check
L134:
  store i32 %t109, ptr %terminator_s12007  ; assignment
  ; -- back to loop header
  br label %L122
  ; -- END LOOP (L124)
L124:
  ; [sparrow-postgres_wire.adb:77:13]
  ; IF statement
  ; -- evaluate condition
  %t117 = load i8, ptr %field_code_s12006
  %t118 = load i8, ptr %code_s12004
  %t119 = icmp eq i8 %t117, %t118
  %t120 = zext i1 %t119 to i8
  %t121 = icmp ne i8 %t120, 0
  br i1 %t121, label %L136, label %L137  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L136:
  ; [sparrow-postgres_wire.adb:78:16]
  ; RETURN from Error_Field
  ; apply Data (symbol)
  %t122 = load {ptr, ptr}, ptr %data_s12001
  %a.data.123 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.124 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.124, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t129 = load i32, ptr %position_s12005, !range !7
  %t130 = add i32 0, 1
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t129, i32 %t130)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L138, label %L139, !prof !0
L138:
  br label %L116  ; arithmetic overflow
L139:
  %t135 = load i32, ptr %terminator_s12007, !range !7
  %t136 = add i32 0, 1
  %t138 = sub nsw i32 %t135, %t136  ; wrapping here is erroneous or impossible
  %t139 = icmp slt i32 %t133, %a1.first.126
  %t140 = icmp sgt i32 %t133, %a1.last.128
  %t141 = or i1 %t139, %t140
  %t142 = icmp slt i32 %t138, %a1.first.126
  %t143 = or i1 %t141, %t142
  %t144 = icmp sgt i32 %t138, %a1.last.128
  %t145 = or i1 %t143, %t144
  %t146 = icmp sle i32 %t133, %t138
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L140, label %L141, !prof !0
L140:
  br label %L116  ; slice bound outside array
L141:
  %t148 = sub i32 %t133, %a1.first.126
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.123, i32 %t148  ; &A (slice'FIRST)
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t133, ptr %a1.first.addr.151
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t138, ptr %a1.last.addr.152
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.155 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.156 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %t161 = sext i32 %a1.first.158 to i64
  %t162 = sext i32 %a1.last.160 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = mul i64 %t166, 1
  %a.block.bytes = add i64 %t167, 8  ; bounds and elements together
  %a.bounds.169 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.170 = getelementptr i8, ptr %a.bounds.169, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.169, ptr %a.bounds.156, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.170, ptr %a.data.155, i64 %t167, i1 false)
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %a.data.170, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr %a.bounds.169, 1
  ret {ptr, ptr} %fat.172
L137:
  br label %L135
  ; -- END IF
L135:
  ; [sparrow-postgres_wire.adb:80:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t173 = load i32, ptr %terminator_s12007, !range !7
  %t174 = load i32, ptr %last_s12003, !range !8
  %t175 = icmp sge i32 %t173, %t174
  %t176 = zext i1 %t175 to i8
  %t177 = icmp ne i8 %t176, 0
  br i1 %t177, label %L143, label %L142
L143:
  br label %L110
L142:
  ; [sparrow-postgres_wire.adb:81:13]
  ; ASSIGN Position :=
  %t178 = load i32, ptr %terminator_s12007, !range !7
  %t179 = add i32 0, 1
  %t181 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t178, i32 %t179)
  %t182 = extractvalue {i32, i1} %t181, 0
  %t183 = extractvalue {i32, i1} %t181, 1
  br i1 %t183, label %L144, label %L145, !prof !0
L144:
  br label %L116  ; arithmetic overflow
L145:
  %t187 = icmp sge i32 %t182, 1
  %t188 = icmp sle i32 %t182, 2147483647
  %t189 = and i1 %t187, %t188
  br i1 %t189, label %L147, label %L146, !prof !1
L146:
  br label %L116  ; bound check
L147:
  store i32 %t182, ptr %position_s12005  ; assignment
  ; -- back to loop header
  br label %L108
  ; -- END LOOP (L110)
L110:
  ; [sparrow-postgres_wire.adb:84:7]
  ; RETURN from Error_Field
  %t190 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd1, 1
  %a.data.193 = extractvalue {ptr, ptr} %fat.192, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %fat.192, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = mul i64 %t204, 1
  %a.block.bytes.206 = add i64 %t205, 8  ; bounds and elements together
  %a.bounds.207 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.206)
  %a.data.208 = getelementptr i8, ptr %a.bounds.207, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.207, ptr %a.bounds.194, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.208, ptr %a.data.193, i64 %t205, i1 false)
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %a.data.208, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr %a.bounds.207, 1
  ret {ptr, ptr} %fat.210
}


; ============================================================
; FUNCTION Text
  ; [sparrow-postgres_wire.adb:91:4]
; ============================================================
define {ptr, ptr} @sparrow__postgres_wire__text_s2695507899({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %data_s12008 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L149, label %L148, !prof !1  ; stack extent probe
L148:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L149
L149:
  store {ptr, ptr} %p0, ptr %data_s12008
  %item_s12009 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:92:7]
  ; RETURN from Text
  ; [sparrow-postgres_wire.adb:92:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12008
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12009)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L151, label %L152  ; IF expression condition
L151:
  ; apply Data (symbol)
  %t9 = load {ptr, ptr}, ptr %data_s12008
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = getelementptr i8, ptr %item_s12009, i64 0  ; field
  %t18 = load i32, ptr %t17  ; .Position
  %t20 = getelementptr i8, ptr %item_s12009, i64 0  ; field
  %t21 = load i32, ptr %t20  ; .Position
  %t23 = getelementptr i8, ptr %item_s12009, i64 4  ; field
  %t24 = load i32, ptr %t23  ; .Length
  %t26 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t24)
  %t27 = extractvalue {i32, i1} %t26, 0
  %t28 = extractvalue {i32, i1} %t26, 1
  br i1 %t28, label %L153, label %L154, !prof !0
L153:
  br label %L155
L155:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; arithmetic overflow
  unreachable
L154:
  %t30 = add i32 0, 1
  %t32 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t27, i32 %t30)
  %t33 = extractvalue {i32, i1} %t32, 0
  %t34 = extractvalue {i32, i1} %t32, 1
  br i1 %t34, label %L156, label %L157, !prof !0
L156:
  br label %L155  ; arithmetic overflow
L157:
  %t35 = icmp slt i32 %t18, %a1.first
  %t36 = icmp sgt i32 %t18, %a1.last
  %t37 = or i1 %t35, %t36
  %t38 = icmp slt i32 %t33, %a1.first
  %t39 = or i1 %t37, %t38
  %t40 = icmp sgt i32 %t33, %a1.last
  %t41 = or i1 %t39, %t40
  %t42 = icmp sle i32 %t18, %t33
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L158, label %L159, !prof !0
L158:
  br label %L155  ; slice bound outside array
L159:
  %t44 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t44  ; &A (slice'FIRST)
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.47
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t33, ptr %a1.last.addr.48
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L160
L160:
  br label %L150
L152:
  %t51 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd2, 1
  br label %L161
L161:
  br label %L150
L150:
  %t54 = phi {ptr, ptr} [ %fat, %L160 ], [ %fat.53, %L161 ]
  %a.data.55 = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = sext i32 %a1.first.58 to i64
  %t62 = sext i32 %a1.last.60 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = mul i64 %t66, 1
  %a.block.bytes = add i64 %t67, 8  ; bounds and elements together
  %a.bounds.69 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.70 = getelementptr i8, ptr %a.bounds.69, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.69, ptr %a.bounds.56, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.70, ptr %a.data.55, i64 %t67, i1 false)
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %a.data.70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr %a.bounds.69, 1
  ret {ptr, ptr} %fat.72
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-postgres_wire.adb:98:4]
; ============================================================
define i64 @sparrow__postgres_wire__integer_value_s2901713690({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) {
entry:
  %data_s12010 = alloca {ptr, ptr}
  %bits_s12012 = alloca i64
  %value_s12013 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L163, label %L162, !prof !1  ; stack extent probe
L162:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L163
L163:
  store {ptr, ptr} %p0, ptr %data_s12010
  %item_s12011 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:99:7]
  ; VAR Bits : i64
  ; [sparrow-postgres_wire.adb:101:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12010
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12011)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L165, label %L166  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L165:
  ; [sparrow-postgres_wire.adb:102:10]
  ; RETURN from Integer_Value
  %t12 = add i32 0, 0
  %t13 = sext i32 %t12 to i64
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t13
L166:
  br label %L164
  ; -- END IF
L164:
  ; [sparrow-postgres_wire.adb:105:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t15 = getelementptr i8, ptr %item_s12011, i64 4  ; field
  %t16 = load i32, ptr %t15  ; .Length
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i32 %t16, label %L171 [ i32 2, label %L168 i32 4, label %L169 i32 8, label %L170 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L168)
L168:
  ; [sparrow-postgres_wire.adb:107:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres_wire.adb:108:16]
  ; CONST Value : i32
  ; apply Short (function)
  %t17 = load {ptr, ptr}, ptr %data_s12010
  %t19 = getelementptr i8, ptr %item_s12011, i64 0  ; field
  %t20 = load i32, ptr %t19  ; .Position
  %t21 = call i32 @sparrow__postgres_wire__short_s2920819091({ptr, ptr} %t17, i32 %t20)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t21, ptr %value_s12013
  ; [sparrow-postgres_wire.adb:110:16]
  ; RETURN from Integer_Value
  ; apply Long (type conversion)
  %t22 = load i32, ptr %value_s12013, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t23 = sext i32 %t22 to i64
  ; [sparrow-postgres_wire.adb:110:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t24 = load i32, ptr %value_s12013, !range !8
  %t25 = add i32 0, 2
  %t26 = add i32 0, 15
  %t28 = sext i32 %t25 to i64
  %t29 = sext i32 %t26 to i64
  %t30 = icmp slt i64 %t29, 0
  br i1 %t30, label %L174, label %L173, !prof !0
L174:
  br label %L175
L175:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; negative exponent
  unreachable
L173:
  %t32 = icmp sgt i64 %t29, 30
  br i1 %t32, label %L176, label %L177, !prof !0
L176:
  br label %L175  ; exponentiation overflow
L177:
  %t33 = icmp ult i64 %t29, 64
  %t34 = shl i64 1, %t29  ; 2 ** N
  %t35 = select i1 %t33, i64 %t34, i64 0
  %t36 = trunc i64 %t35 to i32
  %t37 = icmp sge i32 %t24, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L178, label %L179  ; IF expression condition
L178:
  %t40 = add i32 0, 65536
  br label %L180
L180:
  br label %L172
L179:
  %t41 = add i32 0, 0
  br label %L181
L181:
  br label %L172
L172:
  %t42 = phi i32 [ %t40, %L180 ], [ %t41, %L181 ]
  %t44 = sext i32 %t42 to i64
  %t45 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t23, i64 %t44)
  %t46 = extractvalue {i64, i1} %t45, 0
  %t47 = extractvalue {i64, i1} %t45, 1
  br i1 %t47, label %L182, label %L183, !prof !0
L182:
  br label %L175  ; arithmetic overflow
L183:
  ret i64 %t46
  ; -- alternative #2 body (L169)
L169:
  ; [sparrow-postgres_wire.adb:113:13]
  ; RETURN from Integer_Value
  ; apply Signed_Word (function)
  %t48 = load {ptr, ptr}, ptr %data_s12010
  %t50 = getelementptr i8, ptr %item_s12011, i64 0  ; field
  %t51 = load i32, ptr %t50  ; .Position
  %t52 = call i64 @sparrow__postgres_wire__signed_word_s2547977187({ptr, ptr} %t48, i32 %t51)
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t52
  ; -- alternative #3 body (L170)
L170:
  ; [sparrow-postgres_wire.adb:115:13]
  ; ASSIGN Bits :=
  ; apply Shift_Left (function)
  ; apply Unsigned_64 (type conversion)
  ; apply Word (function)
  %t53 = load {ptr, ptr}, ptr %data_s12010
  %t55 = getelementptr i8, ptr %item_s12011, i64 0  ; field
  %t56 = load i32, ptr %t55  ; .Position
  %t57 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t53, i32 %t56)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t58 = zext i32 %t57 to i64
  %t59 = add i32 0, 32
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L185, label %L184, !prof !1
L184:
  br label %L175  ; bound check
L185:
  %t65 = call i64 @interfaces__shift_left_s2218569712(i64 %t58, i32 %t59)
  ; apply Unsigned_64 (type conversion)
  ; apply Word (function)
  %t66 = load {ptr, ptr}, ptr %data_s12010
  %t68 = getelementptr i8, ptr %item_s12011, i64 0  ; field
  %t69 = load i32, ptr %t68  ; .Position
  %t70 = add i32 0, 4
  %t72 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t69, i32 %t70)
  %t73 = extractvalue {i32, i1} %t72, 0
  %t74 = extractvalue {i32, i1} %t72, 1
  br i1 %t74, label %L186, label %L187, !prof !0
L186:
  br label %L175  ; arithmetic overflow
L187:
  %t75 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t66, i32 %t73)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t76 = zext i32 %t75 to i64
  %t77 = or i64 %t65, %t76
  store i64 %t77, ptr %bits_s12012  ; assignment
  ; [sparrow-postgres_wire.adb:117:13]
  ; RETURN from Integer_Value
  ; [sparrow-postgres_wire.adb:117:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t79 = load i64, ptr %bits_s12012
  %t80 = add i32 0, 2
  %t81 = add i32 0, 63
  %t83 = sext i32 %t80 to i64
  %t84 = sext i32 %t81 to i64
  %t85 = icmp slt i64 %t84, 0
  br i1 %t85, label %L190, label %L189, !prof !0
L190:
  br label %L175  ; negative exponent
L189:
  %t86 = icmp ult i64 %t84, 64
  %t87 = shl i64 1, %t84  ; 2 ** N
  %t88 = select i1 %t86, i64 %t87, i64 0
  %t89 = icmp uge i64 %t79, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L191, label %L192  ; IF expression condition
L191:
  ; apply Long (type conversion)
  %t92 = load i64, ptr %bits_s12012
  %t93 = sub i64 18446744073709551615, %t92  ; modular NOT
  %t96 = zext i64 %t93 to i128
  %t97 = sext i64 -9223372036854775808 to i128
  %t98 = sext i64 9223372036854775807 to i128
  %t99 = icmp sge i128 %t96, %t97
  %t100 = icmp sle i128 %t96, %t98
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L194, label %L193, !prof !1
L193:
  br label %L175  ; bound check
L194:
  %t104 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t93)
  %t105 = extractvalue {i64, i1} %t104, 0
  %t106 = extractvalue {i64, i1} %t104, 1
  br i1 %t106, label %L195, label %L196, !prof !0
L195:
  br label %L175  ; arithmetic overflow
L196:
  %t107 = add i32 0, 1
  %t109 = sext i32 %t107 to i64
  %t110 = sub nsw i64 %t105, %t109  ; wrapping here is erroneous or impossible
  br label %L197
L197:
  br label %L188
L192:
  ; apply Long (type conversion)
  %t111 = load i64, ptr %bits_s12012
  %t114 = zext i64 %t111 to i128
  %t115 = sext i64 -9223372036854775808 to i128
  %t116 = sext i64 9223372036854775807 to i128
  %t117 = icmp sge i128 %t114, %t115
  %t118 = icmp sle i128 %t114, %t116
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L199, label %L198, !prof !1
L198:
  br label %L175  ; bound check
L199:
  br label %L200
L200:
  br label %L188
L188:
  %t120 = phi i64 [ %t110, %L197 ], [ %t111, %L200 ]
  ret i64 %t120
  ; -- alternative #4 body (L171)
L171:
  ; [sparrow-postgres_wire.adb:119:13]
  ; RETURN from Integer_Value
  %t121 = add i32 0, 0
  %t122 = sext i32 %t121 to i64
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t122
  ; -- END CASE (L167)
L167:
  br label %L201
L201:
  %t123 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t123)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-postgres_wire.adb:127:4]
; ============================================================
define i8 @sparrow__postgres_wire__boolean_value_s4225302770({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %data_s12014 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L203, label %L202, !prof !1  ; stack extent probe
L202:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L203
L203:
  store {ptr, ptr} %p0, ptr %data_s12014
  %item_s12015 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:128:53]
  ; RETURN from Boolean_Value
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12014
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12015)
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check206
Landthen_check206:
  br i1 %t8, label %Landthen_right204, label %Landthen_done205
Landthen_right204:
  %t10 = getelementptr i8, ptr %item_s12015, i64 4  ; field
  %t11 = load i32, ptr %t10  ; .Length
  %t12 = add i32 0, 1
  %t13 = icmp sge i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br label %Landthen_merge207
Landthen_merge207:
  br label %Landthen_done205
Landthen_done205:
  %t16 = phi i1 [ false, %Landthen_check206 ], [ %t15, %Landthen_merge207 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_check210
Landthen_check210:
  br i1 %t18, label %Landthen_right208, label %Landthen_done209
Landthen_right208:
  ; apply Data (symbol)
  %t19 = load {ptr, ptr}, ptr %data_s12014
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = getelementptr i8, ptr %item_s12015, i64 0  ; field
  %t28 = load i32, ptr %t27  ; .Position
  %a.last = sext i32 %t28 to i64
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t30  ; index - first
  %t33 = sub i64 %t31, %t30
  %t34 = add i64 %t33, 1
  %t35 = icmp slt i64 %t34, 1
  %index.room = select i1 %t35, i64 0, i64 %t34  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L211, label %L212, !prof !0
L211:
  br label %L213
L213:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; index check failed
  unreachable
L212:
  %t39 = sext i32 %t28 to i64
  %t40 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t39, %t40  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t45 = icmp ne i8 %a.elt, 0
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Landthen_merge214
Landthen_merge214:
  br label %Landthen_done209
Landthen_done209:
  %t48 = phi i1 [ false, %Landthen_check210 ], [ %t47, %Landthen_merge214 ]
  %t49 = zext i1 %t48 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t49
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-postgres_wire.adb:136:4]
; ============================================================
define double @sparrow__postgres_wire__float_value_s3709857337({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %data_s12016 = alloca {ptr, ptr}
  %value_s12026 = alloca float
  %t21 = alloca [4 x i8]  ; UNCHECKED_CONVERSION buffer
  %value_s12027 = alloca double
  %t59 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L216, label %L215, !prof !1  ; stack extent probe
L215:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L216
L216:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %data_s12016
  %item_s12017 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:140:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12016
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12017)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L218, label %L219  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L218:
  ; [sparrow-postgres_wire.adb:141:10]
  ; RETURN from Float_Value
  ret double 0x0000000000000000
L219:
  br label %L217
  ; -- END IF
L217:
  ; [sparrow-postgres_wire.adb:144:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t14 = getelementptr i8, ptr %item_s12017, i64 4  ; field
  %t15 = load i32, ptr %t14  ; .Length
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i32 %t15, label %L223 [ i32 4, label %L221 i32 8, label %L222 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L221)
L221:
  ; [sparrow-postgres_wire.adb:146:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres_wire.adb:147:16]
  ; CONST Value : float
  ; apply To_Float (function)
  ; apply Word (function)
  %t16 = load {ptr, ptr}, ptr %data_s12016
  %t18 = getelementptr i8, ptr %item_s12017, i64 0  ; field
  %t19 = load i32, ptr %t18  ; .Position
  %t20 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t16, i32 %t19)
  store i32 %t20, ptr %t21  ; UC src
  %t22 = load float, ptr %t21  ; UC dst
  store float %t22, ptr %value_s12026
  ; [sparrow-postgres_wire.adb:149:16]
  ; RETURN from Float_Value
  ; [sparrow-postgres_wire.adb:149:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t24 = load float, ptr %value_s12026
  %t25 = call float @llvm.fabs.f32(float %t24)
  %t26 = fcmp olt float %t25, 0x7FF0000000000000  ; 'VALID: finite
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L225, label %L226  ; IF expression condition
L225:
  ; apply LONG_FLOAT (type conversion)
  %t29 = load float, ptr %value_s12026
  %t30 = fpext float %t29 to double
  br label %L227
L227:
  br label %L224
L226:
  br label %L228
L228:
  br label %L224
L224:
  %t32 = phi double [ %t30, %L227 ], [ 0x0000000000000000, %L228 ]
  ret double %t32
  ; -- alternative #2 body (L222)
L222:
  ; [sparrow-postgres_wire.adb:152:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-postgres_wire.adb:153:16]
  ; CONST Value : double
  ; apply To_Long_Float (function)
  ; apply Shift_Left (function)
  ; apply Unsigned_64 (type conversion)
  ; apply Word (function)
  %t33 = load {ptr, ptr}, ptr %data_s12016
  %t35 = getelementptr i8, ptr %item_s12017, i64 0  ; field
  %t36 = load i32, ptr %t35  ; .Position
  %t37 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t33, i32 %t36)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t38 = zext i32 %t37 to i64
  %t39 = add i32 0, 32
  %t42 = icmp sge i32 %t39, 0
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L230, label %L229, !prof !1
L229:
  br label %L231
L231:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; bound check
  unreachable
L230:
  %t46 = call i64 @interfaces__shift_left_s2218569712(i64 %t38, i32 %t39)
  ; apply Unsigned_64 (type conversion)
  ; apply Word (function)
  %t47 = load {ptr, ptr}, ptr %data_s12016
  %t49 = getelementptr i8, ptr %item_s12017, i64 0  ; field
  %t50 = load i32, ptr %t49  ; .Position
  %t51 = add i32 0, 4
  %t53 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t50, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L232, label %L233, !prof !0
L232:
  br label %L231  ; arithmetic overflow
L233:
  %t56 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t47, i32 %t54)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t57 = zext i32 %t56 to i64
  %t58 = or i64 %t46, %t57
  store i64 %t58, ptr %t59  ; UC src
  %t60 = load double, ptr %t59  ; UC dst
  store double %t60, ptr %value_s12027
  ; [sparrow-postgres_wire.adb:157:16]
  ; RETURN from Float_Value
  ; [sparrow-postgres_wire.adb:157:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t62 = load double, ptr %value_s12027
  %t63 = call double @llvm.fabs.f64(double %t62)
  %t64 = fcmp olt double %t63, 0x7FF0000000000000  ; 'VALID: finite
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L235, label %L236  ; IF expression condition
L235:
  %t67 = load double, ptr %value_s12027
  br label %L237
L237:
  br label %L234
L236:
  br label %L238
L238:
  br label %L234
L234:
  %t69 = phi double [ %t67, %L237 ], [ 0x0000000000000000, %L238 ]
  ret double %t69
  ; -- alternative #3 body (L223)
L223:
  ; [sparrow-postgres_wire.adb:160:13]
  ; RETURN from Float_Value
  ret double 0x0000000000000000
  ; -- END CASE (L220)
L220:
  br label %L239
L239:
  %t71 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t71)  ; missing return
  unreachable
}

  ; [sparrow-postgres_wire.adb:164:4]
  ; CONST Array_Header : i32

; ============================================================
; FUNCTION Element_Count
  ; [sparrow-postgres_wire.adb:170:4]
; ============================================================
define i32 @sparrow__postgres_wire__element_count_s3548818068({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) {
entry:
  %data_s12029 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L241, label %L240, !prof !1  ; stack extent probe
L240:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L241
L241:
  store {ptr, ptr} %p0, ptr %data_s12029
  %item_s12030 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-postgres_wire.adb:171:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Inside (function)
  %t5 = load {ptr, ptr}, ptr %data_s12029
  %t7 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t5, ptr %item_s12030)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check245
Lorelse_check245:
  br i1 %t11, label %Lorelse_done244, label %Lorelse_right243
Lorelse_right243:
  %t13 = getelementptr i8, ptr %item_s12030, i64 4  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t16 = icmp slt i32 %t14, 20
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Lorelse_merge246
Lorelse_merge246:
  br label %Lorelse_done244
Lorelse_done244:
  %t19 = phi i1 [ true, %Lorelse_check245 ], [ %t18, %Lorelse_merge246 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check249
Lorelse_check249:
  br i1 %t21, label %Lorelse_done248, label %Lorelse_right247
Lorelse_right247:
  ; apply Word (function)
  %t22 = load {ptr, ptr}, ptr %data_s12029
  %t24 = getelementptr i8, ptr %item_s12030, i64 0  ; field
  %t25 = load i32, ptr %t24  ; .Position
  %t26 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t22, i32 %t25)
  %t27 = add i32 0, 0
  %t28 = icmp eq i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_merge250
Lorelse_merge250:
  br label %Lorelse_done248
Lorelse_done248:
  %t31 = phi i1 [ true, %Lorelse_check249 ], [ %t30, %Lorelse_merge250 ]
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L251, label %L252  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L251:
  ; [sparrow-postgres_wire.adb:172:10]
  ; RETURN from Element_Count
  %t34 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t34
L252:
  br label %L242
  ; -- END IF
L242:
  ; [sparrow-postgres_wire.adb:174:7]
  ; RETURN from Element_Count
  ; apply NATURAL (type conversion)
  ; apply Word (function)
  %t36 = load {ptr, ptr}, ptr %data_s12029
  %t38 = getelementptr i8, ptr %item_s12030, i64 0  ; field
  %t39 = load i32, ptr %t38  ; .Position
  %t40 = add i32 0, 12
  %t42 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t39, i32 %t40)
  %t43 = extractvalue {i32, i1} %t42, 0
  %t44 = extractvalue {i32, i1} %t42, 1
  br i1 %t44, label %L253, label %L254, !prof !0
L253:
  br label %L255
L255:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; arithmetic overflow
  unreachable
L254:
  %t46 = call i32 @sparrow__postgres_wire__word_s4141967080({ptr, ptr} %t36, i32 %t43)
  ; apply Unsigned_32 (type conversion)
  %t47 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t48 = icmp ult i32 %t46, %t47
  %t35 = select i1 %t48, i32 %t46, i32 %t47  ; 'MIN
  %t51 = zext i32 %t35 to i64
  %t52 = sext i32 0 to i64
  %t53 = sext i32 2147483647 to i64
  %t54 = icmp sge i64 %t51, %t52
  %t55 = icmp sle i64 %t51, %t53
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L257, label %L256, !prof !1
L256:
  br label %L255  ; bound check
L257:
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t35
}


; ============================================================
; FUNCTION Element
  ; [sparrow-postgres_wire.adb:181:4]
; ============================================================
define i64 @sparrow__postgres_wire__element_s3381496700({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1, i32 %p2) {
entry:
  %data_s12031 = alloca {ptr, ptr}
  %index_s12033 = alloca i32
  %last_s12034 = alloca i32
  %position_s12035 = alloca i32
  %current_s12036 = alloca [8 x i8], align 8  ; record type
  %valid_s12037 = alloca i8, align 4
  %count_s12038 = alloca i32  ; loop parameter
  %t84 = alloca i32  ; copy-in/copy-out temp
  %t88 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L259, label %L258, !prof !1  ; stack extent probe
L258:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L259
L259:
  store {ptr, ptr} %p0, ptr %data_s12031
  %item_s12032 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %index_s12033
  ; [sparrow-postgres_wire.adb:182:7]
  ; VAR Last : i32
  ; [sparrow-postgres_wire.adb:183:7]
  ; VAR Position : i32
  ; [sparrow-postgres_wire.adb:184:7]
  ; VAR Current : ptr
  %t5 = getelementptr i8, ptr %current_s12036, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 8, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %current_s12036, i64 0
  %t7 = add i32 0, 1
  %t10 = icmp sge i32 %t7, 1
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L261, label %L260, !prof !1
L260:
  br label %L262
L262:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L261:
  %t14 = getelementptr i8, ptr %t6, i64 0  ; Position default
  store i32 %t7, ptr %t14
  %t18 = icmp sge i32 -1, -1
  %t19 = icmp sle i32 -1, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L264, label %L263, !prof !1
L263:
  br label %L262  ; bound check
L264:
  %t21 = getelementptr i8, ptr %t6, i64 4  ; Length default
  store i32 -1, ptr %t21
  ; [sparrow-postgres_wire.adb:185:7]
  ; VAR Valid : i8
  ; [sparrow-postgres_wire.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Inside (function)
  %t22 = load {ptr, ptr}, ptr %data_s12031
  %t24 = call i8 @sparrow__postgres_wire__inside_s4225302770({ptr, ptr} %t22, ptr %item_s12032)
  %t26 = icmp ne i8 %t24, 0
  %t27 = xor i1 %t26, 1
  %t25 = zext i1 %t27 to i8
  %t28 = icmp ne i8 %t25, 0
  br label %Lorelse_check268
Lorelse_check268:
  br i1 %t28, label %Lorelse_done267, label %Lorelse_right266
Lorelse_right266:
  %t30 = getelementptr i8, ptr %item_s12032, i64 4  ; field
  %t31 = load i32, ptr %t30  ; .Length
  %t33 = icmp slt i32 %t31, 20
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge269
Lorelse_merge269:
  br label %Lorelse_done267
Lorelse_done267:
  %t36 = phi i1 [ true, %Lorelse_check268 ], [ %t35, %Lorelse_merge269 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L270, label %L271  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L270:
  ; [sparrow-postgres_wire.adb:188:10]
  ; RETURN from Element
  %t40 = load i64, ptr @sparrow__postgres_wire__null_field, align 1  ; the result travels in registers
  ret i64 %t40
L271:
  br label %L265
  ; -- END IF
L265:
  ; [sparrow-postgres_wire.adb:190:7]
  ; ASSIGN Last :=
  %t42 = getelementptr i8, ptr %item_s12032, i64 0  ; field
  %t43 = load i32, ptr %t42  ; .Position
  %t45 = getelementptr i8, ptr %item_s12032, i64 4  ; field
  %t46 = load i32, ptr %t45  ; .Length
  %t48 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t46)
  %t49 = extractvalue {i32, i1} %t48, 0
  %t50 = extractvalue {i32, i1} %t48, 1
  br i1 %t50, label %L272, label %L273, !prof !0
L272:
  br label %L262  ; arithmetic overflow
L273:
  %t51 = add i32 0, 1
  %t53 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t49, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L274, label %L275, !prof !0
L274:
  br label %L262  ; arithmetic overflow
L275:
  %t59 = icmp sge i32 %t54, 0
  %t60 = icmp sle i32 %t54, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L277, label %L276, !prof !1
L276:
  br label %L262  ; bound check
L277:
  store i32 %t54, ptr %last_s12034  ; assignment
  ; [sparrow-postgres_wire.adb:191:7]
  ; ASSIGN Position :=
  %t63 = getelementptr i8, ptr %item_s12032, i64 0  ; field
  %t64 = load i32, ptr %t63  ; .Position
  %t67 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t64, i32 20)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L278, label %L279, !prof !0
L278:
  br label %L262  ; arithmetic overflow
L279:
  %t73 = icmp sge i32 %t68, 1
  %t74 = icmp sle i32 %t68, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L281, label %L280, !prof !1
L280:
  br label %L262  ; bound check
L281:
  store i32 %t68, ptr %position_s12035  ; assignment
  ; [sparrow-postgres_wire.adb:192:7]
  ; FOR Count IN  ... LOOP
  ; -- storage for loop parameter Count
  ; -- compute range bounds
  %t76 = add i32 0, 1
  %t77 = load i32, ptr %index_s12033, !range !7
  ; -- loop.entry: no iteration at all if the range is null
  %Count.range.null = icmp sgt i32 %t76, %t77
  br i1 %Count.range.null, label %L285, label %L282, !prof !5  ; -> loop.exit / loop.init
L282:
  store i32 %t76, ptr %count_s12038
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L283
L283:
  %t80 = load i32, ptr %count_s12038
  ; [sparrow-postgres_wire.adb:193:10]
  ; CALL Next_Column
  ; apply Next_Column (procedure)
  %t81 = load {ptr, ptr}, ptr %data_s12031
  %t82 = load i32, ptr %last_s12034, !range !8
  %t85 = load i32, ptr %position_s12035
  store i32 %t85, ptr %t84  ; copy-in
  %t89 = load i8, ptr %valid_s12037
  store i8 %t89, ptr %t88  ; copy-in
  call void @sparrow__postgres_wire__next_column_s2650395296({ptr, ptr} %t81, i32 %t82, ptr %t84, ptr %current_s12036, ptr %t88)
  %t90 = load i32, ptr %t84  ; copy-out
  %t93 = icmp sge i32 %t90, 1
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L287, label %L286, !prof !1
L286:
  br label %L262  ; bound check
L287:
  store i32 %t90, ptr %position_s12035  ; OUT param copy-back
  %t96 = load i8, ptr %t88  ; copy-out
  %t99 = sext i8 %t96 to i32
  %t100 = icmp sge i32 %t99, 0
  %t101 = icmp sle i32 %t99, 1
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L289, label %L288, !prof !1
L288:
  br label %L262  ; bound check
L289:
  store i8 %t96, ptr %valid_s12037  ; OUT param copy-back
  ; [sparrow-postgres_wire.adb:194:10]
  ; IF statement
  ; -- evaluate condition
  %t103 = load i8, ptr %valid_s12037
  %t105 = icmp ne i8 %t103, 0
  %t106 = xor i1 %t105, 1
  %t104 = zext i1 %t106 to i8
  %t107 = icmp ne i8 %t104, 0
  br i1 %t107, label %L291, label %L292  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L291:
  ; [sparrow-postgres_wire.adb:195:13]
  ; RETURN from Element
  %t109 = load i64, ptr @sparrow__postgres_wire__null_field, align 1  ; the result travels in registers
  ret i64 %t109
L292:
  br label %L290
  ; -- END IF
L290:
  ; [sparrow-postgres_wire.adb:197:10]
  ; IF statement
  ; -- evaluate condition
  %t110 = load i32, ptr %count_s12038, !range !7
  %t111 = load i32, ptr %index_s12033, !range !7
  %t112 = icmp eq i32 %t110, %t111
  %t113 = zext i1 %t112 to i8
  %t114 = icmp ne i8 %t113, 0
  br i1 %t114, label %L294, label %L295  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L294:
  ; [sparrow-postgres_wire.adb:198:13]
  ; RETURN from Element
  %t116 = load i64, ptr %current_s12036, align 1  ; the result travels in registers
  ret i64 %t116
L295:
  br label %L293
  ; -- END IF
L293:
  br label %L284
L284:
  %Count.at.last = icmp eq i32 %t80, %t77
  br i1 %Count.at.last, label %L285, label %L296  ; -> loop.exit / loop.inc
L296:
  %t118 = add nsw i32 %t80, 1
  store i32 %t118, ptr %count_s12038
  br label %L283
L285:
  ; [sparrow-postgres_wire.adb:201:7]
  ; RETURN from Element
  %t120 = load i64, ptr @sparrow__postgres_wire__null_field, align 1  ; the result travels in registers
  ret i64 %t120
}


; Package body elaboration
define void @sparrow__postgres_wire___elab() {
entry:
  ; elaborate Null_Field
  %t6 = getelementptr i8, ptr @sparrow__postgres_wire__null_field, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 1
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L300, label %L299, !prof !1
L299:
  br label %L301
L301:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L300:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t19 = icmp sge i32 -1, -1
  %t20 = icmp sle i32 -1, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L303, label %L302, !prof !1
L302:
  br label %L301  ; bound check
L303:
  store i32 -1, ptr %t15
  store i1 true, ptr @sparrow__postgres_wire__word_s4141967080.elab  ; Word body elaborated
  store i1 true, ptr @sparrow__postgres_wire__short_s2920819091.elab  ; Short body elaborated
  store i1 true, ptr @sparrow__postgres_wire__next_column_s2650395296.elab  ; Next_Column body elaborated
  store i1 true, ptr @sparrow__postgres_wire__error_field_s3206232480.elab  ; Error_Field body elaborated
  store i1 true, ptr @sparrow__postgres_wire__text_s2695507899.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__postgres_wire__integer_value_s2901713690.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__boolean_value_s4225302770.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__float_value_s3709857337.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__postgres_wire__element_count_s3548818068.elab  ; Element_Count body elaborated
  store i1 true, ptr @sparrow__postgres_wire__element_s3381496700.elab  ; Element body elaborated
  store i1 true, ptr @sparrow__postgres_wire.elab  ; Postgres_Wire body elaborated
  ret void
}


; String constants
@sparrow__postgres_wire.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__framed_s3862502820.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__is_null_s2489831448.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__inside_s4225302770.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__word_s4141967080.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__short_s2920819091.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__next_column_s2650395296.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__error_field_s3206232480.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__text_s2695507899.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__integer_value_s2901713690.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__boolean_value_s4225302770.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__float_value_s3709857337.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__element_count_s3548818068.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__element_s3381496700.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__byte_s4141967080.elab = linkonce_odr global i1 false
@sparrow__postgres_wire__signed_word_s2547977187.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims

  ; [sparrow.ads:54:3]
  ; CONST Version : {ptr, ptr}

; ============================================================
; FUNCTION Truncation
  ; [sparrow.adb:10:3]
; ============================================================
; FUNCTION Floor
  ; [sparrow.adb:24:3]
; ============================================================
; FUNCTION Ceiling
  ; [sparrow.adb:34:3]
; Package body elaboration
define linkonce_odr void @sparrow___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__truncation_s2973613743.elab  ; Truncation body elaborated
  store i1 true, ptr @sparrow__floor_s2973613743.elab  ; Floor body elaborated
  store i1 true, ptr @sparrow__ceiling_s2973613743.elab  ; Ceiling body elaborated
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  ret void
}


; String constants
@sparrow.elab = linkonce_odr global i1 false
@sparrow__floor_s2973613743.elab = linkonce_odr global i1 false
@sparrow__ceiling_s2973613743.elab = linkonce_odr global i1 false
@sparrow__truncation_s2973613743.elab = linkonce_odr global i1 false

  ; [system.ads:4:1]
  ; CONST MIN_INT : i32
  ; [system.ads:4:28]
  ; CONST MAX_INT : i32
  ; [system.ads:5:1]
  ; CONST MAX_DIGITS : i32
  ; [system.ads:5:25]
  ; CONST MAX_MANTISSA : i32
  ; [system.ads:6:1]
  ; CONST FINE_DELTA : double
  ; [system.ads:6:33]
  ; CONST TICK : double
  ; [system.ads:7:1]
  ; CONST STORAGE_UNIT : i32
  ; [system.ads:7:26]
  ; CONST MEMORY_SIZE : i32
  ; [system.ads:8:1]
  ; CONST SYSTEM_NAME : i8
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
  br i1 %stack.fits, label %L725, label %L724, !prof !1  ; stack extent probe
L724:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L725
L725:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L727, label %L726, !prof !1
L726:
  br label %L728
L728:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L727:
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
define linkonce_odr i32 @interfaces__shift_left_s3803206274(i32 %p0, i32 %p1) inlinehint {
entry:
  %value_s11913 = alloca i32
  %amount_s11914 = alloca i32
  store i32 %p0, ptr %value_s11913
  store i32 %p1, ptr %amount_s11914
  ; [turboada-runtime-legacy.ada:66:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:66:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11914, !range !8
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L804, label %L805  ; IF expression condition
L804:
  %t10 = add i32 0, 0
  br label %L806
L806:
  br label %L803
L805:
  %t11 = load i32, ptr %value_s11913
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s11914, !range !8
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L808, label %L807, !prof !0
L808:
  br label %L809
L809:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L807:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = mul i32 %t11, %t23
  br label %L810
L810:
  br label %L803
L803:
  %t26 = phi i32 [ %t10, %L806 ], [ %t25, %L810 ]
  ret i32 %t26
}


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
define linkonce_odr i64 @interfaces__shift_left_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s11923 = alloca i64
  %amount_s11924 = alloca i32
  store i64 %p0, ptr %value_s11923
  store i32 %p1, ptr %amount_s11924
  ; [turboada-runtime-legacy.ada:77:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:77:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11924, !range !8
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L840, label %L841  ; IF expression condition
L840:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L842
L842:
  br label %L839
L841:
  %t12 = load i64, ptr %value_s11923
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s11924, !range !8
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L844, label %L843, !prof !0
L844:
  br label %L845
L845:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L843:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = mul i64 %t12, %t22
  br label %L846
L846:
  br label %L839
L839:
  %t25 = phi i64 [ %t11, %L842 ], [ %t24, %L846 ]
  ret i64 %t25
}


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
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
