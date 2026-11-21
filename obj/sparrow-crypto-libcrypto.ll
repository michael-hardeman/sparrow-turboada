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
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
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

; a mark: current chunk, bump pointer and its limit, restored as they
; were, so a release reads nothing
define linkonce_odr { ptr, i64, i64 } @__ada_sec_stack_mark() nounwind willreturn memory(read) {
entry:
  %chunk = load ptr, ptr @__ss_chunk
  %top = load i64, ptr @__ss_top
  %limit = load i64, ptr @__ss_limit
  %mark0 = insertvalue { ptr, i64, i64 } undef, ptr %chunk, 0
  %mark1 = insertvalue { ptr, i64, i64 } %mark0, i64 %top, 1
  %mark2 = insertvalue { ptr, i64, i64 } %mark1, i64 %limit, 2
  ret { ptr, i64, i64 } %mark2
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

define linkonce_odr void @__ada_pend_message({ptr, ptr} %message) nounwind {
entry:
  %data = extractvalue {ptr, ptr} %message, 0
  %message_bptr = extractvalue {ptr, ptr} %message, 1
  %low_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 0
  %low = load i32, ptr %low_gep
  %high_gep = getelementptr { i32, i32 }, ptr %message_bptr, i32 0, i32 1
  %high = load i32, ptr %high_gep
  %low64 = sext i32 %low to i64
  %high64 = sext i32 %high to i64
  %span = sub i64 %high64, %low64
  %length = add i64 %span, 1
  call void @__ada_pend_text(ptr %data, i64 %length)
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
@sparrow__crypto__libcrypto__err_clear_error_s3825267641.name = linkonce_odr constant [16 x i8] c"ERR_clear_error\00"
@sparrow__crypto__libcrypto__err_clear_error_s3825267641.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__libcrypto__err_clear_error_s3825267641() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__err_clear_error_s3825267641.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__err_clear_error_s3825267641.name, ptr @sparrow__crypto__libcrypto__err_clear_error_s3825267641.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target()
  ret void
}

@sparrow__crypto__libcrypto__err_get_error_s3075975147.name = linkonce_odr constant [14 x i8] c"ERR_get_error\00"
@sparrow__crypto__libcrypto__err_get_error_s3075975147.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__err_get_error_s3075975147() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__err_get_error_s3075975147.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__err_get_error_s3075975147.name, ptr @sparrow__crypto__libcrypto__err_get_error_s3075975147.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__err_error_string_n_s2826131649.name = linkonce_odr constant [19 x i8] c"ERR_error_string_n\00"
@sparrow__crypto__libcrypto__err_error_string_n_s2826131649.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__libcrypto__err_error_string_n_s2826131649(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__err_error_string_n_s2826131649.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__err_error_string_n_s2826131649.name, ptr @sparrow__crypto__libcrypto__err_error_string_n_s2826131649.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0, i64 %p1, i64 %p2)
  ret void
}

@sparrow__crypto__libcrypto__evp_sha256_s2588993603.name = linkonce_odr constant [11 x i8] c"EVP_sha256\00"
@sparrow__crypto__libcrypto__evp_sha256_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_sha256_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_sha256_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_sha256_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_sha256_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_sha384_s2588993603.name = linkonce_odr constant [11 x i8] c"EVP_sha384\00"
@sparrow__crypto__libcrypto__evp_sha384_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_sha384_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_sha384_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_sha384_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_sha384_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_sha512_s2588993603.name = linkonce_odr constant [11 x i8] c"EVP_sha512\00"
@sparrow__crypto__libcrypto__evp_sha512_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_sha512_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_sha512_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_sha512_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_sha512_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_sha3_256_s2588993603.name = linkonce_odr constant [13 x i8] c"EVP_sha3_256\00"
@sparrow__crypto__libcrypto__evp_sha3_256_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_sha3_256_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_sha3_256_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_sha3_256_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_sha3_256_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_blake2b512_s2588993603.name = linkonce_odr constant [15 x i8] c"EVP_blake2b512\00"
@sparrow__crypto__libcrypto__evp_blake2b512_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_blake2b512_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_blake2b512_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_blake2b512_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_blake2b512_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_sha1_s2588993603.name = linkonce_odr constant [9 x i8] c"EVP_sha1\00"
@sparrow__crypto__libcrypto__evp_sha1_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_sha1_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_sha1_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_sha1_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_sha1_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727.name = linkonce_odr constant [14 x i8] c"EVP_KDF_fetch\00"
@sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727.name, ptr @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i64 %p2)
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_kdf_free_s3976579171.name = linkonce_odr constant [13 x i8] c"EVP_KDF_free\00"
@sparrow__crypto__libcrypto__evp_kdf_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171.name, ptr @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939.name = linkonce_odr constant [16 x i8] c"EVP_KDF_CTX_new\00"
@sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939.name, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766.name = linkonce_odr constant [15 x i8] c"EVP_KDF_derive\00"
@sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766(i64 %p0, i64 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766.name, ptr @sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3)
  ret i32 %result
}

@sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171.name = linkonce_odr constant [17 x i8] c"EVP_KDF_CTX_free\00"
@sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171.name, ptr @sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"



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

  ; [sparrow-crypto-libcrypto.ads:35:4]
  ; CONST OSSL_PARAM_UNSIGNED_INTEGER : i32
  ; [sparrow-crypto-libcrypto.ads:36:4]
  ; CONST OSSL_PARAM_UTF8_STRING : i32
  ; [sparrow-crypto-libcrypto.ads:37:4]
  ; CONST OSSL_PARAM_OCTET_STRING : i32
  ; [sparrow-crypto-libcrypto.adb:5:4]
  ; CONST Empty : ptr
@sparrow__crypto__libcrypto__empty = global [1 x i8] zeroinitializer, align 4

; ============================================================
; FUNCTION Start_Of
  ; [sparrow-crypto-libcrypto.adb:7:4]
; ============================================================
define i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %p0) inlinehint {
entry:
  %data_s12134 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %data_s12134
  ; [sparrow-crypto-libcrypto.adb:8:7]
  ; RETURN from Start_Of
  ; [sparrow-crypto-libcrypto.adb:8:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %data_s12134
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L4, label %L5  ; IF expression condition
L4:
  %t23 = ptrtoint ptr @sparrow__crypto__libcrypto__empty to i64  ; 'ADDRESS
  br label %L6
L6:
  br label %L3
L5:
  %t25 = load {ptr, ptr}, ptr %data_s12134
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds.27 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t33 = load {ptr, ptr}, ptr %data_s12134
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a.last = sext i32 %a1.first.36 to i64
  %t38 = sext i32 %a1.first.29 to i64
  %t39 = sext i32 %a1.last.31 to i64
  %index.offset = sub i64 %a.last, %t38  ; index - first
  %t41 = sub i64 %t39, %t38
  %t42 = add i64 %t41, 1
  %t43 = icmp slt i64 %t42, 1
  %index.room = select i1 %t43, i64 0, i64 %t42  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L7, label %L8, !prof !0
L7:
  br label %L9
L9:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; index check failed
  unreachable
L8:
  %t47 = sext i32 %a1.first.36 to i64
  %t48 = sext i32 %a1.first.29 to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t24 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  br label %L10
L10:
  br label %L3
L3:
  %t51 = phi i64 [ %t23, %L6 ], [ %t24, %L10 ]
  ret i64 %t51
}


; ============================================================
; PROCEDURE Clear_Errors
  ; [sparrow-crypto-libcrypto.adb:15:4]
; ============================================================
define void @sparrow__crypto__libcrypto__clear_errors_s3825267641() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L12
L12:
  ; [sparrow-crypto-libcrypto.adb:16:7]
  ; CALL ERR_clear_error
  ; apply ERR_clear_error (procedure)
  call void @sparrow__crypto__libcrypto__err_clear_error_s3825267641()
  ret void
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-crypto-libcrypto.adb:19:4]
; ============================================================
define void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %p0) {
entry:
  %what_s12138 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %code_s12139 = alloca i64
  %detail_s12140 = alloca [256 x i8], align 4
  %last_s12141 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L14, label %L13, !prof !1  ; stack extent probe
L13:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L14
L14:
  store {ptr, ptr} %p0, ptr %what_s12138
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-libcrypto.adb:20:7]
  ; CONST Code : i64
  %t7 = call i64 @sparrow__crypto__libcrypto__err_get_error_s3075975147()
  ; bound check omitted: the operands confine the value to unsigned_long
  store i64 %t7, ptr %code_s12139
  ; [sparrow-crypto-libcrypto.adb:21:7]
  ; VAR Detail : ptr
  call void @llvm.memset.p0.i64(ptr %detail_s12140, i8 0, i64 256, i1 false)  ; aggregate components 0 .. 255
  ; [sparrow-crypto-libcrypto.adb:22:7]
  ; VAR Last : i32
  %t9 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t9, ptr %last_s12141
  ; [sparrow-crypto-libcrypto.adb:24:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i64, ptr %code_s12139
  %t11 = add i32 0, 0
  %t13 = zext i32 %t11 to i64
  %t12 = icmp ne i64 %t10, %t13
  %t14 = zext i1 %t12 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L16, label %L17  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L16:
  ; [sparrow-crypto-libcrypto.adb:25:10]
  ; CALL ERR_error_string_n
  ; apply ERR_error_string_n (procedure)
  %t16 = load i64, ptr %code_s12139
  %t17 = ptrtoint ptr %detail_s12140 to i64  ; 'ADDRESS
  %t18 = add i64 0, 256  ; 'LENGTH (1)
  %t21 = icmp uge i64 %t18, 0
  %t22 = icmp sge i64 %t18, 0
  %t23 = and i1 %t22, %t21
  %t24 = icmp ule i64 %t18, 18446744073709551615
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L19, label %L18, !prof !1
L18:
  br label %L20
L20:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L19:
  call void @sparrow__crypto__libcrypto__err_error_string_n_s2826131649(i64 %t16, i64 %t17, i64 %t18)
  ; [sparrow-crypto-libcrypto.adb:26:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L21
  ; -- loop header (L21)
L21:
  ; -- WHILE condition
  %t28 = load i32, ptr %last_s12141, !range !7
  %t29 = add i32 0, 256  ; Last'LAST(1)
  %t30 = icmp slt i32 %t28, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_check26
Landthen_check26:
  br i1 %t32, label %Landthen_right24, label %Landthen_done25
Landthen_right24:
  ; apply Detail (symbol)
  %t34 = load i32, ptr %last_s12141, !range !7
  %t35 = add i32 0, 1
  %t37 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t34, i32 %t35)
  %t38 = extractvalue {i32, i1} %t37, 0
  %t39 = extractvalue {i32, i1} %t37, 1
  br i1 %t39, label %L27, label %L28, !prof !0
L27:
  br label %L20  ; arithmetic overflow
L28:
  %index.below.first = icmp slt i32 %t38, 1
  %index.above.last = icmp sgt i32 %t38, 256
  %t42 = or i1 %index.below.first, %index.above.last
  br i1 %t42, label %L29, label %L30, !prof !0
L29:
  br label %L20  ; index check failed
L30:
  %t43 = zext i32 %t38 to i64
  %elt.offset = sub nsw i64 %t43, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %detail_s12140, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t48 = icmp ne i8 %a.elt, 0
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Landthen_merge31
Landthen_merge31:
  br label %Landthen_done25
Landthen_done25:
  %t51 = phi i1 [ false, %Landthen_check26 ], [ %t50, %Landthen_merge31 ]
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L22, label %L23  ; WHILE cond -> body/exit
  ; -- loop body (L22)
L22:
  ; [sparrow-crypto-libcrypto.adb:27:13]
  ; ASSIGN Last :=
  %t54 = load i32, ptr %last_s12141, !range !7
  %t55 = add i32 0, 1
  %t57 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t54, i32 %t55)
  %t58 = extractvalue {i32, i1} %t57, 0
  %t59 = extractvalue {i32, i1} %t57, 1
  br i1 %t59, label %L32, label %L33, !prof !0
L32:
  br label %L20  ; arithmetic overflow
L33:
  %t63 = icmp sge i32 %t58, 0
  %t64 = icmp sle i32 %t58, 2147483647
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L35, label %L34, !prof !1
L34:
  br label %L20  ; bound check
L35:
  store i32 %t58, ptr %last_s12141  ; assignment
  ; -- back to loop header
  br label %L21
  ; -- END LOOP (L23)
L23:
  br label %L15
L17:
  br label %L15
  ; -- END IF
L15:
  ; [sparrow-crypto-libcrypto.adb:30:7]
  ; CALL ERR_clear_error
  ; apply ERR_clear_error (procedure)
  call void @sparrow__crypto__libcrypto__err_clear_error_s3825267641()
  ; [sparrow-crypto-libcrypto.adb:31:7]
  ; RAISE sparrow__crypto__crypto_error
  ; apply To_String (function)
  %t66 = load {ptr, ptr}, ptr %what_s12138
  ; [sparrow-crypto-libcrypto.adb:31:50]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t67 = load i32, ptr %last_s12141, !range !7
  %t68 = add i32 0, 0
  %t69 = icmp eq i32 %t67, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br i1 %t71, label %L37, label %L38  ; IF expression condition
L37:
  %t72 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L39
L39:
  br label %L36
L38:
  %t75 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr @.bnd2, 1
  ; apply Detail (symbol)
  %t79 = add i32 0, 1
  %t80 = load i32, ptr %last_s12141, !range !7
  %t83 = icmp slt i32 %t79, 1
  %t84 = icmp sgt i32 %t79, 256
  %t85 = or i1 %t83, %t84
  %t86 = icmp slt i32 %t80, 1
  %t87 = or i1 %t85, %t86
  %t88 = icmp sgt i32 %t80, 256
  %t89 = or i1 %t87, %t88
  %t90 = icmp sle i32 %t79, %t80
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L40, label %L41, !prof !0
L40:
  br label %L20  ; slice bound outside array
L41:
  %t92 = sub i32 %t79, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %detail_s12140, i32 %t92  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t79, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t80, ptr %a1.last.addr
  %fat.data.97 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.98 = insertvalue {ptr, ptr} %fat.data.97, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.77, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.102
  %a.data = extractvalue {ptr, ptr} %fat.77, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %fat.98, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %a.data.110 = extractvalue {ptr, ptr} %fat.98, 0
  %t111 = sext i32 %a1.first to i64
  %t112 = sext i32 %a1.last to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = sext i32 %a1.first.107 to i64
  %t118 = sext i32 %a1.last.109 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = add i64 %t116, %t122
  %t124 = icmp eq i64 %t116, 0
  %t125 = select i1 %t124, i32 %a1.first.107, i32 %a1.first  ; result low (null-left → right's low)
  %t126 = sext i32 %t125 to i64
  %t127 = add i64 %t126, %t123
  %t128 = sub i64 %t127, 1  ; low + total_len - 1
  %t129 = sext i32 %a1.last.109 to i64
  %t130 = select i1 %t124, i64 %t129, i64 %t128  ; result high (null-left → right's high)
  %t131 = icmp ne i64 %t123, 0
  %t133 = sext i32 2147483647 to i64
  %t134 = icmp sgt i64 %t130, %t133
  %t135 = and i1 %t134, %t131  ; upper-bound check (non-null result)
  br i1 %t135, label %L42, label %L43, !prof !0
L42:
  br label %L20  ; catenation result upper bound exceeds index subtype
L43:
  %a.block.bytes = add i64 %t123, 8  ; bounds and elements together
  %a.bounds.137 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.138 = getelementptr i8, ptr %a.bounds.137, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.138, ptr %a.data, i64 %t116, i1 false)
  %t139 = getelementptr i8, ptr %a.data.138, i64 %t116
  call void @llvm.memcpy.p0.p0.i64(ptr %t139, ptr %a.data.110, i64 %t122, i1 false)
  %t140 = trunc i64 %t130 to i32
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  store i32 %t125, ptr %a1.first.addr.141
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  store i32 %t140, ptr %a1.last.addr.142
  %fat.data.143 = insertvalue {ptr, ptr} undef, ptr %a.data.138, 0
  %fat.144 = insertvalue {ptr, ptr} %fat.data.143, ptr %a.bounds.137, 1
  br label %L44
L44:
  br label %L36
L36:
  %t145 = phi {ptr, ptr} [ %fat, %L39 ], [ %fat.144, %L44 ]
  %a.bounds.146 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %a.data.151 = extractvalue {ptr, ptr} %t66, 0
  %a.bounds.152 = extractvalue {ptr, ptr} %t145, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %a.data.157 = extractvalue {ptr, ptr} %t145, 0
  %t158 = sext i32 %a1.first.148 to i64
  %t159 = sext i32 %a1.last.150 to i64
  %t160 = sub i64 %t159, %t158
  %t161 = add i64 %t160, 1
  %t162 = icmp sgt i64 %t158, %t159
  %t163 = select i1 %t162, i64 0, i64 %t161
  %t164 = sext i32 %a1.first.154 to i64
  %t165 = sext i32 %a1.last.156 to i64
  %t166 = sub i64 %t165, %t164
  %t167 = add i64 %t166, 1
  %t168 = icmp sgt i64 %t164, %t165
  %t169 = select i1 %t168, i64 0, i64 %t167
  %t170 = add i64 %t163, %t169
  %t171 = icmp eq i64 %t163, 0
  %t172 = select i1 %t171, i32 %a1.first.154, i32 %a1.first.148  ; result low (null-left → right's low)
  %t173 = sext i32 %t172 to i64
  %t174 = add i64 %t173, %t170
  %t175 = sub i64 %t174, 1  ; low + total_len - 1
  %t176 = sext i32 %a1.last.156 to i64
  %t177 = select i1 %t171, i64 %t176, i64 %t175  ; result high (null-left → right's high)
  %t178 = icmp ne i64 %t170, 0
  %t180 = sext i32 2147483647 to i64
  %t181 = icmp sgt i64 %t177, %t180
  %t182 = and i1 %t181, %t178  ; upper-bound check (non-null result)
  br i1 %t182, label %L45, label %L46, !prof !0
L45:
  br label %L20  ; catenation result upper bound exceeds index subtype
L46:
  %a.block.bytes.183 = add i64 %t170, 8  ; bounds and elements together
  %a.bounds.184 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.183)
  %a.data.185 = getelementptr i8, ptr %a.bounds.184, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.185, ptr %a.data.151, i64 %t163, i1 false)
  %t186 = getelementptr i8, ptr %a.data.185, i64 %t163
  call void @llvm.memcpy.p0.p0.i64(ptr %t186, ptr %a.data.157, i64 %t169, i1 false)
  %t187 = trunc i64 %t177 to i32
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.184, i32 0
  store i32 %t172, ptr %a1.first.addr.188
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.184, i32 1
  store i32 %t187, ptr %a1.last.addr.189
  %fat.data.190 = insertvalue {ptr, ptr} undef, ptr %a.data.185, 0
  %fat.191 = insertvalue {ptr, ptr} %fat.data.190, ptr %a.bounds.184, 1
  %t192 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.191)
  call void @__ada_pend_message({ptr, ptr} %t192)
  %t193 = ptrtoint ptr @__exc.sparrow__crypto__crypto_error to i64
  call void @__ada_raise(i64 %t193)  ; raise statement
  unreachable
}


; ============================================================
; FUNCTION Digest_Of
  ; [sparrow-crypto-libcrypto.adb:41:4]
; ============================================================
define i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8 %p0) inlinehint {
entry:
  %algorithm_s12148 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L48, label %L47, !prof !1  ; stack extent probe
L47:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L48
L48:
  store i8 %p0, ptr %algorithm_s12148
  ; [sparrow-crypto-libcrypto.adb:42:7]
  ; RETURN from Digest_Of
  ; [sparrow-crypto-libcrypto.adb:42:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %algorithm_s12148, !range !8
  ; -- dispatch 6 alternative(s): 6 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L50 [ i8 0, label %L51 i8 1, label %L52 i8 2, label %L53 i8 3, label %L54 i8 4, label %L55 i8 5, label %L56 ]
  ; -- CASE expression alternatives
L51:
  %t6 = call i64 @sparrow__crypto__libcrypto__evp_sha256_s2588993603()
  br label %L57
L57:
  br label %L49
L52:
  %t7 = call i64 @sparrow__crypto__libcrypto__evp_sha384_s2588993603()
  br label %L58
L58:
  br label %L49
L53:
  %t8 = call i64 @sparrow__crypto__libcrypto__evp_sha512_s2588993603()
  br label %L59
L59:
  br label %L49
L54:
  %t9 = call i64 @sparrow__crypto__libcrypto__evp_sha3_256_s2588993603()
  br label %L60
L60:
  br label %L49
L55:
  %t10 = call i64 @sparrow__crypto__libcrypto__evp_blake2b512_s2588993603()
  br label %L61
L61:
  br label %L49
L56:
  %t11 = call i64 @sparrow__crypto__libcrypto__evp_sha1_s2588993603()
  br label %L62
L62:
  br label %L49
L50:
  br label %L63
L63:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; case expression: no alternative covers the selecting expression
  unreachable
L49:
  %t13 = phi i64 [ %t6, %L57 ], [ %t7, %L58 ], [ %t8, %L59 ], [ %t9, %L60 ], [ %t10, %L61 ], [ %t11, %L62 ]
  ret i64 %t13
}


; ============================================================
; FUNCTION Name_Of
  ; [sparrow-crypto-libcrypto.adb:50:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__libcrypto__name_of_s2201832625(i8 %p0) inlinehint {
entry:
  %algorithm_s12149 = alloca i8
  %t33 = alloca i8
  store i8 %p0, ptr %algorithm_s12149
  ; [sparrow-crypto-libcrypto.adb:57:39]
  ; RETURN from Name_Of
  ; [sparrow-crypto-libcrypto.adb:51:12]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %algorithm_s12149, !range !8
  ; -- dispatch 6 alternative(s): 6 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L67 [ i8 0, label %L68 i8 1, label %L69 i8 2, label %L70 i8 3, label %L71 i8 4, label %L72 i8 5, label %L73 ]
  ; -- CASE expression alternatives
L68:
  %t6 = getelementptr [8 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  br label %L74
L74:
  br label %L66
L69:
  %t9 = getelementptr [8 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd4, 1
  br label %L75
L75:
  br label %L66
L70:
  %t12 = getelementptr [8 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd5, 1
  br label %L76
L76:
  br label %L66
L71:
  %t15 = getelementptr [8 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd6, 1
  br label %L77
L77:
  br label %L66
L72:
  %t18 = getelementptr [11 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd7, 1
  br label %L78
L78:
  br label %L66
L73:
  %t21 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd8, 1
  br label %L79
L79:
  br label %L66
L67:
  br label %L80
L80:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; case expression: no alternative covers the selecting expression
  unreachable
L66:
  %t25 = phi {ptr, ptr} [ %fat, %L74 ], [ %fat.11, %L75 ], [ %fat.14, %L76 ], [ %fat.17, %L77 ], [ %fat.20, %L78 ], [ %fat.23, %L79 ]
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t25, 0
  store i8 0, ptr %t33
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr @.bnd9, 1
  %a.bounds.36 = extractvalue {ptr, ptr} %fat.35, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %a.data.41 = extractvalue {ptr, ptr} %fat.35, 0
  %t42 = sext i32 %a1.first to i64
  %t43 = sext i32 %a1.last to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = sext i32 %a1.first.38 to i64
  %t49 = sext i32 %a1.last.40 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = add i64 %t47, %t53
  %t55 = icmp eq i64 %t47, 0
  %t56 = select i1 %t55, i32 %a1.first.38, i32 %a1.first  ; result low (null-left → right's low)
  %t57 = sext i32 %t56 to i64
  %t58 = add i64 %t57, %t54
  %t59 = sub i64 %t58, 1  ; low + total_len - 1
  %t60 = sext i32 %a1.last.40 to i64
  %t61 = select i1 %t55, i64 %t60, i64 %t59  ; result high (null-left → right's high)
  %t62 = icmp ne i64 %t54, 0
  %t64 = sext i32 2147483647 to i64
  %t65 = icmp sgt i64 %t61, %t64
  %t66 = and i1 %t65, %t62  ; upper-bound check (non-null result)
  br i1 %t66, label %L81, label %L82, !prof !0
L81:
  br label %L80  ; catenation result upper bound exceeds index subtype
L82:
  %a.block.bytes = add i64 %t54, 8  ; bounds and elements together
  %a.bounds.68 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.69 = getelementptr i8, ptr %a.bounds.68, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.69, ptr %a.data, i64 %t47, i1 false)
  %t70 = getelementptr i8, ptr %a.data.69, i64 %t47
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.41, i64 %t53, i1 false)
  %t71 = trunc i64 %t61 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  store i32 %t56, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.69, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.68, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; FUNCTION Has_Kdf
  ; [sparrow-crypto-libcrypto.adb:69:4]
; ============================================================
define i8 @sparrow__crypto__libcrypto__has_kdf_s3862502820({ptr, ptr} %p0) {
entry:
  %name_s12155 = alloca {ptr, ptr}
  %kdf_s12156 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L84, label %L83, !prof !1  ; stack extent probe
L83:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L84
L84:
  store {ptr, ptr} %p0, ptr %name_s12155
  ; [sparrow-crypto-libcrypto.adb:70:7]
  ; CONST Kdf : i64
  ; apply EVP_KDF_fetch (function)
  %t7 = load {ptr, ptr}, ptr %name_s12155
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %t6 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t10 = call i64 @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727(i64 0, i64 %t6, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t10, ptr %kdf_s12156
  ; [sparrow-crypto-libcrypto.adb:72:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i64, ptr %kdf_s12156
  %t13 = icmp eq i64 %t11, 0
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L86, label %L87  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L86:
  ; [sparrow-crypto-libcrypto.adb:73:10]
  ; CALL ERR_clear_error
  ; apply ERR_clear_error (procedure)
  call void @sparrow__crypto__libcrypto__err_clear_error_s3825267641()
  ; [sparrow-crypto-libcrypto.adb:74:10]
  ; RETURN from Has_Kdf
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L87:
  br label %L85
  ; -- END IF
L85:
  ; [sparrow-crypto-libcrypto.adb:76:7]
  ; CALL EVP_KDF_free
  ; apply EVP_KDF_free (procedure)
  %t17 = load i64, ptr %kdf_s12156
  call void @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171(i64 %t17)
  ; [sparrow-crypto-libcrypto.adb:77:7]
  ; RETURN from Has_Kdf
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; FUNCTION Derive
  ; [sparrow-crypto-libcrypto.adb:80:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %name_s12157 = alloca {ptr, ptr}
  %parameters_s12158 = alloca {ptr, ptr}
  %length_s12159 = alloca i32
  %kdf_s12160 = alloca i64
  %context_s12161 = alloca i64
  %result_s12162 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %status_s12163 = alloca i32
  %a.bounds.slot.83 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.199 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L89, label %L88, !prof !1  ; stack extent probe
L88:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L89
L89:
  store {ptr, ptr} %p0, ptr %name_s12157
  store {ptr, ptr} %p1, ptr %parameters_s12158
  store i32 %p2, ptr %length_s12159
  ; [sparrow-crypto-libcrypto.adb:81:7]
  ; CONST Kdf : i64
  ; apply EVP_KDF_fetch (function)
  %t7 = load {ptr, ptr}, ptr %name_s12157
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %t6 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t10 = call i64 @sparrow__crypto__libcrypto__evp_kdf_fetch_s4028079727(i64 0, i64 %t6, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t10, ptr %kdf_s12160
  ; [sparrow-crypto-libcrypto.adb:82:7]
  ; VAR Context : i64
  ; [sparrow-crypto-libcrypto.adb:83:7]
  ; VAR Result : {ptr, ptr}
  %t11 = load i32, ptr %length_s12159, !range !9
  %t15 = icmp slt i32 1, 1
  %t16 = icmp sgt i32 %t11, 2147483647
  %t17 = or i1 %t15, %t16
  %t18 = icmp sle i32 1, %t11
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L90, label %L91, !prof !0
L90:
  br label %L92
L92:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; index range not compatible with index subtype
  unreachable
L91:
  %t22 = sext i32 1 to i64
  %t23 = sext i32 %t11 to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = mul i64 %t27, 1
  %t29 = icmp ugt i64 %t28, 2147483647
  br i1 %t29, label %L93, label %L94, !prof !0
L93:
  br label %L95
L95:
  %t30 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t30)  ; array object size exceeds INTEGER range
  unreachable
L94:
  %stack.now.31 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.32 = ptrtoint ptr %stack.now.31 to i64
  %frame.reaches = sub i64 %stack.now.addr.32, %t28  ; where this frame reaches
  %stack.floor.34 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.35 = icmp ugt i64 %frame.reaches, %stack.floor.34
  br i1 %stack.fits.35, label %L97, label %L96, !prof !1  ; stack extent probe
L96:
  call void @__ada_stack_check(i64 %t28)  ; storage exhaustion check
  br label %L97
L97:
  %t36 = alloca i8, i64 %t28, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t36)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t11, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12162
  ; [sparrow-crypto-libcrypto.adb:84:7]
  ; VAR Status : i32
  ; [sparrow-crypto-libcrypto.adb:86:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = load i64, ptr %kdf_s12160
  %t44 = icmp eq i64 %t42, 0
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L99, label %L100  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L99:
  ; [sparrow-crypto-libcrypto.adb:87:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t47 = getelementptr [14 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr @.bnd10, 1
  ; apply Name (symbol)
  %t50 = load {ptr, ptr}, ptr %name_s12157
  %a.data.51 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.55
  %t58 = load {ptr, ptr}, ptr %name_s12157
  %a.bounds.59 = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %t63 = load {ptr, ptr}, ptr %name_s12157
  %a.bounds.64 = extractvalue {ptr, ptr} %t63, 1
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = add i32 0, 1
  %t69 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L101, label %L102, !prof !0
L101:
  br label %L92  ; arithmetic overflow
L102:
  %t72 = icmp slt i32 %a1.first.61, %a1.first
  %t73 = icmp sgt i32 %a1.first.61, %a1.last
  %t74 = or i1 %t72, %t73
  %t75 = icmp slt i32 %t70, %a1.first
  %t76 = or i1 %t74, %t75
  %t77 = icmp sgt i32 %t70, %a1.last
  %t78 = or i1 %t76, %t77
  %t79 = icmp sle i32 %a1.first.61, %t70
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L103, label %L104, !prof !0
L103:
  br label %L92  ; slice bound outside array
L104:
  %t81 = sub i32 %a1.first.61, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.51, i32 %t81  ; &A (slice'FIRST)
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot.83, i32 0
  store i32 %a1.first.61, ptr %a1.first.addr.84
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot.83, i32 1
  store i32 %t70, ptr %a1.last.addr.85
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr %a.bounds.slot.83, 1
  %a.bounds.88 = extractvalue {ptr, ptr} %fat.49, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %a.data.93 = extractvalue {ptr, ptr} %fat.49, 0
  %a.bounds.94 = extractvalue {ptr, ptr} %fat.87, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %a.data.99 = extractvalue {ptr, ptr} %fat.87, 0
  %t100 = sext i32 %a1.first.90 to i64
  %t101 = sext i32 %a1.last.92 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = sext i32 %a1.first.96 to i64
  %t107 = sext i32 %a1.last.98 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = add i64 %t105, %t111
  %t113 = icmp eq i64 %t105, 0
  %t114 = select i1 %t113, i32 %a1.first.96, i32 %a1.first.90  ; result low (null-left → right's low)
  %t115 = sext i32 %t114 to i64
  %t116 = add i64 %t115, %t112
  %t117 = sub i64 %t116, 1  ; low + total_len - 1
  %t118 = sext i32 %a1.last.98 to i64
  %t119 = select i1 %t113, i64 %t118, i64 %t117  ; result high (null-left → right's high)
  %t120 = icmp ne i64 %t112, 0
  %t122 = sext i32 2147483647 to i64
  %t123 = icmp sgt i64 %t119, %t122
  %t124 = and i1 %t123, %t120  ; upper-bound check (non-null result)
  br i1 %t124, label %L105, label %L106, !prof !0
L105:
  br label %L92  ; catenation result upper bound exceeds index subtype
L106:
  %a.block.bytes = add i64 %t112, 8  ; bounds and elements together
  %a.bounds.126 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.127 = getelementptr i8, ptr %a.bounds.126, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.127, ptr %a.data.93, i64 %t105, i1 false)
  %t128 = getelementptr i8, ptr %a.data.127, i64 %t105
  call void @llvm.memcpy.p0.p0.i64(ptr %t128, ptr %a.data.99, i64 %t111, i1 false)
  %t129 = trunc i64 %t119 to i32
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  store i32 %t114, ptr %a1.first.addr.130
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  store i32 %t129, ptr %a1.last.addr.131
  %fat.data.132 = insertvalue {ptr, ptr} undef, ptr %a.data.127, 0
  %fat.133 = insertvalue {ptr, ptr} %fat.data.132, ptr %a.bounds.126, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.133)
  br label %L98
L100:
  br label %L98
  ; -- END IF
L98:
  ; [sparrow-crypto-libcrypto.adb:89:7]
  ; ASSIGN Context :=
  ; apply EVP_KDF_CTX_new (function)
  %t134 = load i64, ptr %kdf_s12160
  %t135 = call i64 @sparrow__crypto__libcrypto__evp_kdf_ctx_new_s2657558939(i64 %t134)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t135, ptr %context_s12161  ; assignment
  ; [sparrow-crypto-libcrypto.adb:90:7]
  ; CALL EVP_KDF_free
  ; apply EVP_KDF_free (procedure)
  %t137 = load i64, ptr %kdf_s12160
  call void @sparrow__crypto__libcrypto__evp_kdf_free_s3976579171(i64 %t137)
  ; [sparrow-crypto-libcrypto.adb:91:7]
  ; IF statement
  ; -- evaluate condition
  %t138 = load i64, ptr %context_s12161
  %t140 = icmp eq i64 %t138, 0
  %t141 = zext i1 %t140 to i8
  %t142 = icmp ne i8 %t141, 0
  br i1 %t142, label %L108, label %L109  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L108:
  ; [sparrow-crypto-libcrypto.adb:92:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t143 = getelementptr [15 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr @.bnd11, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.145)
  br label %L107
L109:
  br label %L107
  ; -- END IF
L107:
  ; [sparrow-crypto-libcrypto.adb:94:7]
  ; ASSIGN Status :=
  ; apply EVP_KDF_derive (function)
  %t146 = load i64, ptr %context_s12161
  %t148 = load {ptr, ptr}, ptr %result_s12162
  %a.data.149 = extractvalue {ptr, ptr} %t148, 0
  %t147 = ptrtoint ptr %a.data.149 to i64  ; 'ADDRESS (array data)
  ; apply size_t (type conversion)
  %t150 = load i32, ptr %length_s12159, !range !9
  ; bound check omitted: the operands confine the value to size_t
  %t151 = zext i32 %t150 to i64
  %t153 = load {ptr, ptr}, ptr %parameters_s12158
  %a.data.154 = extractvalue {ptr, ptr} %t153, 0
  %t152 = ptrtoint ptr %a.data.154 to i64  ; 'ADDRESS (array data)
  %t155 = call i32 @sparrow__crypto__libcrypto__evp_kdf_derive_s2941241766(i64 %t146, i64 %t147, i64 %t151, i64 %t152)
  ; bound check omitted: the operands confine the value to int
  store i32 %t155, ptr %status_s12163  ; assignment
  ; [sparrow-crypto-libcrypto.adb:95:7]
  ; CALL EVP_KDF_CTX_free
  ; apply EVP_KDF_CTX_free (procedure)
  %t157 = load i64, ptr %context_s12161
  call void @sparrow__crypto__libcrypto__evp_kdf_ctx_free_s3976579171(i64 %t157)
  ; [sparrow-crypto-libcrypto.adb:96:7]
  ; IF statement
  ; -- evaluate condition
  %t158 = load i32, ptr %status_s12163
  %t159 = add i32 0, 1
  %t160 = icmp ne i32 %t158, %t159
  %t161 = zext i1 %t160 to i8
  %t162 = icmp ne i8 %t161, 0
  br i1 %t162, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [sparrow-crypto-libcrypto.adb:97:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t163 = getelementptr [15 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr @.bnd12, 1
  ; apply Name (symbol)
  %t166 = load {ptr, ptr}, ptr %name_s12157
  %a.data.167 = extractvalue {ptr, ptr} %t166, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t174 = load {ptr, ptr}, ptr %name_s12157
  %a.bounds.175 = extractvalue {ptr, ptr} %t174, 1
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %t179 = load {ptr, ptr}, ptr %name_s12157
  %a.bounds.180 = extractvalue {ptr, ptr} %t179, 1
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = add i32 0, 1
  %t185 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.182, i32 %t183)
  %t186 = extractvalue {i32, i1} %t185, 0
  %t187 = extractvalue {i32, i1} %t185, 1
  br i1 %t187, label %L113, label %L114, !prof !0
L113:
  br label %L92  ; arithmetic overflow
L114:
  %t188 = icmp slt i32 %a1.first.177, %a1.first.170
  %t189 = icmp sgt i32 %a1.first.177, %a1.last.172
  %t190 = or i1 %t188, %t189
  %t191 = icmp slt i32 %t186, %a1.first.170
  %t192 = or i1 %t190, %t191
  %t193 = icmp sgt i32 %t186, %a1.last.172
  %t194 = or i1 %t192, %t193
  %t195 = icmp sle i32 %a1.first.177, %t186
  %t196 = and i1 %t194, %t195
  br i1 %t196, label %L115, label %L116, !prof !0
L115:
  br label %L92  ; slice bound outside array
L116:
  %t197 = sub i32 %a1.first.177, %a1.first.170
  %slice.data.198 = getelementptr inbounds [1 x i8], ptr %a.data.167, i32 %t197  ; &A (slice'FIRST)
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.slot.199, i32 0
  store i32 %a1.first.177, ptr %a1.first.addr.200
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.slot.199, i32 1
  store i32 %t186, ptr %a1.last.addr.201
  %fat.data.202 = insertvalue {ptr, ptr} undef, ptr %slice.data.198, 0
  %fat.203 = insertvalue {ptr, ptr} %fat.data.202, ptr %a.bounds.slot.199, 1
  %a.bounds.204 = extractvalue {ptr, ptr} %fat.165, 1
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.204, i32 0
  %a1.first.206 = load i32, ptr %a1.first.addr.205
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.204, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %a.data.209 = extractvalue {ptr, ptr} %fat.165, 0
  %a.bounds.210 = extractvalue {ptr, ptr} %fat.203, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %a.data.215 = extractvalue {ptr, ptr} %fat.203, 0
  %t216 = sext i32 %a1.first.206 to i64
  %t217 = sext i32 %a1.last.208 to i64
  %t218 = sub i64 %t217, %t216
  %t219 = add i64 %t218, 1
  %t220 = icmp sgt i64 %t216, %t217
  %t221 = select i1 %t220, i64 0, i64 %t219
  %t222 = sext i32 %a1.first.212 to i64
  %t223 = sext i32 %a1.last.214 to i64
  %t224 = sub i64 %t223, %t222
  %t225 = add i64 %t224, 1
  %t226 = icmp sgt i64 %t222, %t223
  %t227 = select i1 %t226, i64 0, i64 %t225
  %t228 = add i64 %t221, %t227
  %t229 = icmp eq i64 %t221, 0
  %t230 = select i1 %t229, i32 %a1.first.212, i32 %a1.first.206  ; result low (null-left → right's low)
  %t231 = sext i32 %t230 to i64
  %t232 = add i64 %t231, %t228
  %t233 = sub i64 %t232, 1  ; low + total_len - 1
  %t234 = sext i32 %a1.last.214 to i64
  %t235 = select i1 %t229, i64 %t234, i64 %t233  ; result high (null-left → right's high)
  %t236 = icmp ne i64 %t228, 0
  %t238 = sext i32 2147483647 to i64
  %t239 = icmp sgt i64 %t235, %t238
  %t240 = and i1 %t239, %t236  ; upper-bound check (non-null result)
  br i1 %t240, label %L117, label %L118, !prof !0
L117:
  br label %L92  ; catenation result upper bound exceeds index subtype
L118:
  %a.block.bytes.241 = add i64 %t228, 8  ; bounds and elements together
  %a.bounds.242 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.241)
  %a.data.243 = getelementptr i8, ptr %a.bounds.242, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.243, ptr %a.data.209, i64 %t221, i1 false)
  %t244 = getelementptr i8, ptr %a.data.243, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t244, ptr %a.data.215, i64 %t227, i1 false)
  %t245 = trunc i64 %t235 to i32
  %a1.first.addr.246 = getelementptr inbounds i32, ptr %a.bounds.242, i32 0
  store i32 %t230, ptr %a1.first.addr.246
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.242, i32 1
  store i32 %t245, ptr %a1.last.addr.247
  %fat.data.248 = insertvalue {ptr, ptr} undef, ptr %a.data.243, 0
  %fat.249 = insertvalue {ptr, ptr} %fat.data.248, ptr %a.bounds.242, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.249)
  br label %L110
L112:
  br label %L110
  ; -- END IF
L110:
  ; [sparrow-crypto-libcrypto.adb:99:7]
  ; RETURN from Derive
  %t250 = load {ptr, ptr}, ptr %result_s12162
  %a.data.251 = extractvalue {ptr, ptr} %t250, 0
  %a.bounds.252 = extractvalue {ptr, ptr} %t250, 1
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %a.bounds.252, i32 0
  %a1.first.254 = load i32, ptr %a1.first.addr.253
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.252, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = sext i32 %a1.first.254 to i64
  %t258 = sext i32 %a1.last.256 to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t263 = mul i64 %t262, 1
  %a.block.bytes.264 = add i64 %t263, 8  ; bounds and elements together
  %a.bounds.265 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.264)
  %a.data.266 = getelementptr i8, ptr %a.bounds.265, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.265, ptr %a.bounds.252, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.266, ptr %a.data.251, i64 %t263, i1 false)
  %fat.data.267 = insertvalue {ptr, ptr} undef, ptr %a.data.266, 0
  %fat.268 = insertvalue {ptr, ptr} %fat.data.267, ptr %a.bounds.265, 1
  ret {ptr, ptr} %fat.268
}


; Package body elaboration
define void @sparrow__crypto__libcrypto___elab() {
entry:
  ; elaborate Empty
  %t6 = getelementptr i8, ptr @sparrow__crypto__libcrypto__empty, i64 0
  %t10 = zext i8 0 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L122, label %L121, !prof !1
L121:
  br label %L123
L123:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L122:
  %t15 = getelementptr i8, ptr %t6, i32 0
  store i8 0, ptr %t15
  store i1 true, ptr @sparrow__crypto__libcrypto__start_of_s3915647011.elab  ; Start_Of body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__clear_errors_s3825267641.elab  ; Clear_Errors body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__fail_s2428157781.elab  ; Fail body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__digest_of_s2582526351.elab  ; Digest_Of body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__name_of_s2201832625.elab  ; Name_Of body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__has_kdf_s3862502820.elab  ; Has_Kdf body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto__derive_s3889367366.elab  ; Derive body elaborated
  store i1 true, ptr @sparrow__crypto__libcrypto.elab  ; Libcrypto body elaborated
  ret void
}


; String constants
@sparrow__crypto__libcrypto.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__start_of_s3915647011.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__fail_s2428157781.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__clear_errors_s3825267641.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__digest_of_s2582526351.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__name_of_s2201832625.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__has_kdf_s3862502820.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto__derive_s3889367366.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [8 x i8] c"SHA2-256", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [8 x i8] c"SHA2-384", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [8 x i8] c"SHA2-512", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [8 x i8] c"SHA3-256", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [11 x i8] c"BLAKE2B-512", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"SHA1", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [14 x i8] c"EVP_KDF_fetch ", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [15 x i8] c"EVP_KDF_CTX_new", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [15 x i8] c"EVP_KDF_derive ", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L515, label %L514, !prof !1  ; stack extent probe
L514:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L515
L515:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L517, label %L516, !prof !1
L516:
  br label %L518
L518:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L517:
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
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 6}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
!12 = !{i8 0, i8 -128}
