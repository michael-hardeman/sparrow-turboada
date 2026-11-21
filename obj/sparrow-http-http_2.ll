; Ada83 Compiler Output
; A check's raise arm is the exceptional one (RM 11.1); a null loop
; range (RM 5.5), a polled select (RM 9.7.1) and a pending abort
; (RM 9.10) are merely lopsided. These are the only weights the front
; end claims to know.
!0 = !{!"branch_weights", i32 1, i32 2000}
!1 = !{!"branch_weights", i32 2000, i32 1}
!5 = !{!"branch_weights", i32 1, i32 10}
!6 = !{!"branch_weights", i32 10, i32 1}
declare i32 @memcmp (ptr, ptr, i64)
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
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
; ---- "**": square-and-multiply, checked, wrapping and reduced ----
define linkonce_odr i64 @__ada_integer_pow (i64 %base, i64 %exp) uwtable {
entry:
  %negative = icmp slt i64 %exp, 0
  br i1 %negative, label %no_value, label %start
no_value:  ; a negative exponent has no integer value
  %exc_negative = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_negative)
  unreachable
start:
  %is_zero = icmp eq i64 %exp, 0
  br i1 %is_zero, label %ret_one, label %loop
ret_one:
  ret i64 1
loop:
  %result = phi i64 [ 1, %start ], [ %squared, %step ]
  %b = phi i64 [ %base, %start ], [ %next_b, %step ]
  %e = phi i64 [ %exp, %start ], [ %next_e, %step ]
  %low_bit = and i64 %e, 1
  %odd = icmp ne i64 %low_bit, 0
  br i1 %odd, label %multiply, label %square
multiply:
  %pair_r = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %result, i64 %b)
  %product = extractvalue {i64, i1} %pair_r, 0
  %over_r = extractvalue {i64, i1} %pair_r, 1
  br i1 %over_r, label %overflow, label %square
square:
  %squared = phi i64 [ %result, %loop ], [ %product, %multiply ]
  %next_e = lshr i64 %e, 1
  %spent = icmp eq i64 %next_e, 0
  br i1 %spent, label %exit, label %step
step:
  %pair_b = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %b, i64 %b)
  %next_b = extractvalue {i64, i1} %pair_b, 0
  %over_b = extractvalue {i64, i1} %pair_b, 1
  br i1 %over_b, label %overflow, label %loop
overflow:
  %exc_overflow = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %exc_overflow)
  unreachable
exit:
  ret i64 %squared
}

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
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
; ---- Storage: the general heap, the collection pools, the stack probe,
;      the secondary stack ----
; new returns fresh storage, so it aliases nothing the caller holds.
; This is the storage that belongs to no collection -- the bounds of a
; library-level unconstrained array, and the allocator of a pooled
; collection whose created subtype outgrew the block -- so the only
; exhaustion it can report is the operating system's refusal.  A
; collection's own reservation is @__ada_collection_spare, and a
; collection sized by RM 13.2 'STORAGE_SIZE is counted object by object
; by its own @__rt_sscap global.
define linkonce_odr noalias ptr @__ada_allocate(i64 %size) uwtable {
entry:
  %p = call ptr @malloc (i64 %size)
  %isnull = icmp eq ptr %p, null
  br i1 %isnull, label %exhausted, label %ok
ok:
  ret ptr %p
exhausted:
  %e = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %e)
  unreachable
}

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

define linkonce_odr void @__ada_sec_stack_release({ ptr, i64, i64 } %mark) nounwind willreturn {
entry:
  %chunk = extractvalue { ptr, i64, i64 } %mark, 0
  %top = extractvalue { ptr, i64, i64 } %mark, 1
  %limit = extractvalue { ptr, i64, i64 } %mark, 2
  store ptr %chunk, ptr @__ss_chunk
  store i64 %top, ptr @__ss_top
  store i64 %limit, ptr @__ss_limit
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

  ; [sparrow-http-http_2.ads:24:4]
  ; CONST Preface : {ptr, ptr}
@sparrow__http__http_2__preface = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-http-http_2.ads:27:4]
  ; CONST Max_Streams : i32
  ; [sparrow-http-http_2.ads:28:4]
  ; CONST Frame_Size : i32
  ; [sparrow-http-http_2.ads:152:4]
  ; CONST Largest_Window : i32
  ; [sparrow-http-http_2.ads:153:4]
  ; CONST Connection_Window : i32
  ; [sparrow-http-http_2.ads:180:4]
  ; CONST Max_Events : i32
  ; [sparrow-http-http_2.adb:9:4]
  ; CONST CRLF : {ptr, ptr}
@sparrow__http__http_2__crlf = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-http-http_2.adb:12:4]
  ; CONST Data_Frame : i32
  ; [sparrow-http-http_2.adb:13:4]
  ; CONST Headers_Frame : i32
  ; [sparrow-http-http_2.adb:14:4]
  ; CONST Priority_Frame : i32
  ; [sparrow-http-http_2.adb:15:4]
  ; CONST Reset_Frame : i32
  ; [sparrow-http-http_2.adb:16:4]
  ; CONST Settings_Frame : i32
  ; [sparrow-http-http_2.adb:17:4]
  ; CONST Push_Promise_Frame : i32
  ; [sparrow-http-http_2.adb:18:4]
  ; CONST Ping_Frame : i32
  ; [sparrow-http-http_2.adb:19:4]
  ; CONST Goaway_Frame : i32
  ; [sparrow-http-http_2.adb:20:4]
  ; CONST Window_Update_Frame : i32
  ; [sparrow-http-http_2.adb:21:4]
  ; CONST Continuation_Frame : i32
  ; [sparrow-http-http_2.adb:24:4]
  ; CONST End_Stream_Flag : i32
  ; [sparrow-http-http_2.adb:25:4]
  ; CONST Ack_Flag : i32
  ; [sparrow-http-http_2.adb:26:4]
  ; CONST End_Headers_Flag : i32
  ; [sparrow-http-http_2.adb:27:4]
  ; CONST Padded_Flag : i32
  ; [sparrow-http-http_2.adb:28:4]
  ; CONST Priority_Flag : i32
  ; [sparrow-http-http_2.adb:32:4]
  ; CONST No_Error : i32
@sparrow__http__http_2__no_error = linkonce_odr constant i32 0
  ; [sparrow-http-http_2.adb:33:4]
  ; CONST Protocol_Error : i32
@sparrow__http__http_2__protocol_error = linkonce_odr constant i32 1
  ; [sparrow-http-http_2.adb:34:4]
  ; CONST Flow_Control_Error : i32
@sparrow__http__http_2__flow_control_error = linkonce_odr constant i32 3
  ; [sparrow-http-http_2.adb:35:4]
  ; CONST Stream_Closed : i32
@sparrow__http__http_2__stream_closed = linkonce_odr constant i32 5
  ; [sparrow-http-http_2.adb:36:4]
  ; CONST Frame_Size_Error : i32
@sparrow__http__http_2__frame_size_error = linkonce_odr constant i32 6
  ; [sparrow-http-http_2.adb:37:4]
  ; CONST Refused_Stream : i32
@sparrow__http__http_2__refused_stream = linkonce_odr constant i32 7
  ; [sparrow-http-http_2.adb:38:4]
  ; CONST Compression_Error : i32
@sparrow__http__http_2__compression_error = linkonce_odr constant i32 9
  ; [sparrow-http-http_2.adb:39:4]
  ; CONST Enhance_Your_Calm : i32
@sparrow__http__http_2__enhance_your_calm = linkonce_odr constant i32 11
  ; [sparrow-http-http_2.adb:41:4]
  ; CONST Stream_Window : i32
  ; [sparrow-http-http_2.adb:42:4]
  ; CONST Default_Window : i32
  ; [sparrow-http-http_2.adb:44:4]
  ; CONST Max_Resets_Per_Second : i32

; ============================================================
; FUNCTION Byte_At
  ; [sparrow-http-http_2.adb:48:4]
; ============================================================
define i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %text_s12283 = alloca {ptr, ptr}
  %position_s12284 = alloca i32
  store {ptr, ptr} %p0, ptr %text_s12283
  store i32 %p1, ptr %position_s12284
  ; [sparrow-http-http_2.adb:48:75]
  ; RETURN from Byte_At
  ; apply Text (symbol)
  %t6 = load {ptr, ptr}, ptr %text_s12283
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i32, ptr %position_s12284, !range !7
  %a.last = sext i32 %t13 to i64
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t15  ; index - first
  %t18 = sub i64 %t16, %t15
  %t19 = add i64 %t18, 1
  %t20 = icmp slt i64 %t19, 1
  %index.room = select i1 %t20, i64 0, i64 %t19  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L4:
  %t24 = sext i32 %t13 to i64
  %t25 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t24, %t25  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t29 = zext i8 %a.elt to i32
  %t30 = trunc i32 %t29 to i8
  ret i8 %t30
}


; ============================================================
; FUNCTION Number_At
  ; [sparrow-http-http_2.adb:51:4]
; ============================================================
define i32 @sparrow__http__http_2__number_at_s4141967080({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %text_s12286 = alloca {ptr, ptr}
  %position_s12287 = alloca i32
  store {ptr, ptr} %p0, ptr %text_s12286
  store i32 %p1, ptr %position_s12287
  ; [sparrow-http-http_2.adb:55:7]
  ; RETURN from Number_At
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t5 = load {ptr, ptr}, ptr %text_s12286
  %t6 = load i32, ptr %position_s12287, !range !7
  %t7 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t5, i32 %t6)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t8 = zext i8 %t7 to i32
  %t9 = add i32 0, 127
  %t10 = and i32 %t8, %t9
  %t11 = add i32 0, 24
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L9, label %L8, !prof !1
L8:
  br label %L10
L10:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L9:
  %t18 = call i32 @interfaces__shift_left_s3803206274(i32 %t10, i32 %t11)
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t19 = load {ptr, ptr}, ptr %text_s12286
  %t20 = load i32, ptr %position_s12287, !range !7
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L11, label %L12, !prof !0
L11:
  br label %L10  ; arithmetic overflow
L12:
  %t26 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t19, i32 %t24)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t27 = zext i8 %t26 to i32
  %t28 = add i32 0, 16
  %t31 = icmp sge i32 %t28, 0
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L14, label %L13, !prof !1
L13:
  br label %L10  ; bound check
L14:
  %t34 = call i32 @interfaces__shift_left_s3803206274(i32 %t27, i32 %t28)
  %t35 = or i32 %t18, %t34
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t36 = load {ptr, ptr}, ptr %text_s12286
  %t37 = load i32, ptr %position_s12287, !range !7
  %t38 = add i32 0, 2
  %t40 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t37, i32 %t38)
  %t41 = extractvalue {i32, i1} %t40, 0
  %t42 = extractvalue {i32, i1} %t40, 1
  br i1 %t42, label %L15, label %L16, !prof !0
L15:
  br label %L10  ; arithmetic overflow
L16:
  %t43 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t36, i32 %t41)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t44 = zext i8 %t43 to i32
  %t45 = add i32 0, 8
  %t48 = icmp sge i32 %t45, 0
  %t49 = icmp sle i32 %t45, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L18, label %L17, !prof !1
L17:
  br label %L10  ; bound check
L18:
  %t51 = call i32 @interfaces__shift_left_s3803206274(i32 %t44, i32 %t45)
  %t52 = or i32 %t35, %t51
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t53 = load {ptr, ptr}, ptr %text_s12286
  %t54 = load i32, ptr %position_s12287, !range !7
  %t55 = add i32 0, 3
  %t57 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t54, i32 %t55)
  %t58 = extractvalue {i32, i1} %t57, 0
  %t59 = extractvalue {i32, i1} %t57, 1
  br i1 %t59, label %L19, label %L20, !prof !0
L19:
  br label %L10  ; arithmetic overflow
L20:
  %t60 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t53, i32 %t58)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t61 = zext i8 %t60 to i32
  %t62 = or i32 %t52, %t61
  ret i32 %t62
}


; ============================================================
; PROCEDURE Append_Frame_Head
  ; [sparrow-http-http_2.adb:60:4]
; ============================================================
define void @sparrow__http__http_2__append_frame_head_s2270686672(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1, i8 %p2, i8 %p3, i32 %p4) {
entry:
  %length_s12290 = alloca i32
  %kind_s12291 = alloca i8
  %flags_s12292 = alloca i8
  %stream_s12293 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L22, label %L21, !prof !1  ; stack extent probe
L21:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L22
L22:
  %output_s12289 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %length_s12290
  store i8 %p2, ptr %kind_s12291
  store i8 %p3, ptr %flags_s12292
  store i32 %p4, ptr %stream_s12293
  ; [sparrow-http-http_2.adb:64:7]
  ; CALL Append
  ; apply Append (procedure)
  %t7 = load i32, ptr %length_s12290, !range !8
  %t8 = add i32 0, 2
  %t9 = add i32 0, 16
  %t11 = sext i32 %t8 to i64
  %t12 = sext i32 %t9 to i64
  %t13 = icmp slt i64 %t12, 0
  br i1 %t13, label %L24, label %L23, !prof !0
L24:
  br label %L25
L25:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; negative exponent
  unreachable
L23:
  %t15 = icmp sgt i64 %t12, 30
  br i1 %t15, label %L26, label %L27, !prof !0
L26:
  br label %L25  ; exponentiation overflow
L27:
  %t16 = icmp ult i64 %t12, 64
  %t17 = shl i64 1, %t12  ; 2 ** N
  %t18 = select i1 %t16, i64 %t17, i64 0
  %t19 = trunc i64 %t18 to i32
  %t20 = udiv i32 %t7, %t19
  %t21 = icmp slt i32 %t20, 0
  br i1 %t21, label %L30, label %L28, !prof !0
L28:
  %t22 = icmp sgt i32 %t20, 255
  br i1 %t22, label %L30, label %L29, !prof !0
L30:
  br label %L25  ; 'VAL
L29:
  %t23 = trunc i32 %t20 to i8
  %t26 = zext i8 %t23 to i32
  %t27 = icmp sge i32 %t26, 0
  %t28 = icmp sle i32 %t26, 255
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L32, label %L31, !prof !1
L31:
  br label %L25  ; bound check
L32:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12289, i8 %t23)
  ; [sparrow-http-http_2.adb:65:7]
  ; CALL Append
  ; apply Append (procedure)
  %t32 = load i32, ptr %length_s12290, !range !8
  %t33 = add i32 0, 2
  %t34 = add i32 0, 8
  %t36 = sext i32 %t33 to i64
  %t37 = sext i32 %t34 to i64
  %t38 = icmp slt i64 %t37, 0
  br i1 %t38, label %L34, label %L33, !prof !0
L34:
  br label %L25  ; negative exponent
L33:
  %t39 = icmp sgt i64 %t37, 30
  br i1 %t39, label %L35, label %L36, !prof !0
L35:
  br label %L25  ; exponentiation overflow
L36:
  %t40 = icmp ult i64 %t37, 64
  %t41 = shl i64 1, %t37  ; 2 ** N
  %t42 = select i1 %t40, i64 %t41, i64 0
  %t43 = trunc i64 %t42 to i32
  %t44 = udiv i32 %t32, %t43
  %t45 = add i32 0, 256
  %t46 = and i32 %t44, 255  ; mod a power of two
  %t47 = icmp slt i32 %t46, 0
  br i1 %t47, label %L39, label %L37, !prof !0
L37:
  %t48 = icmp sgt i32 %t46, 255
  br i1 %t48, label %L39, label %L38, !prof !0
L39:
  br label %L25  ; 'VAL
L38:
  %t49 = trunc i32 %t46 to i8
  %t52 = zext i8 %t49 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 255
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L41, label %L40, !prof !1
L40:
  br label %L25  ; bound check
L41:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12289, i8 %t49)
  ; [sparrow-http-http_2.adb:66:7]
  ; CALL Append
  ; apply Append (procedure)
  %t58 = load i32, ptr %length_s12290, !range !8
  %t59 = add i32 0, 256
  %t60 = and i32 %t58, 255  ; mod a power of two
  %t61 = icmp slt i32 %t60, 0
  br i1 %t61, label %L44, label %L42, !prof !0
L42:
  %t62 = icmp sgt i32 %t60, 255
  br i1 %t62, label %L44, label %L43, !prof !0
L44:
  br label %L25  ; 'VAL
L43:
  %t63 = trunc i32 %t60 to i8
  %t66 = zext i8 %t63 to i32
  %t67 = icmp sge i32 %t66, 0
  %t68 = icmp sle i32 %t66, 255
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L46, label %L45, !prof !1
L45:
  br label %L25  ; bound check
L46:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12289, i8 %t63)
  ; [sparrow-http-http_2.adb:67:7]
  ; CALL Append
  ; apply Append (procedure)
  %t72 = load i8, ptr %kind_s12291
  %t73 = zext i8 %t72 to i32
  %t74 = icmp slt i32 %t73, 0
  br i1 %t74, label %L49, label %L47, !prof !0
L47:
  %t75 = icmp sgt i32 %t73, 255
  br i1 %t75, label %L49, label %L48, !prof !0
L49:
  br label %L25  ; 'VAL
L48:
  %t78 = zext i8 %t72 to i32
  %t79 = icmp sge i32 %t78, 0
  %t80 = icmp sle i32 %t78, 255
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L51, label %L50, !prof !1
L50:
  br label %L25  ; bound check
L51:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12289, i8 %t72)
  ; [sparrow-http-http_2.adb:68:7]
  ; CALL Append
  ; apply Append (procedure)
  %t84 = load i8, ptr %flags_s12292
  %t85 = zext i8 %t84 to i32
  %t86 = icmp slt i32 %t85, 0
  br i1 %t86, label %L54, label %L52, !prof !0
L52:
  %t87 = icmp sgt i32 %t85, 255
  br i1 %t87, label %L54, label %L53, !prof !0
L54:
  br label %L25  ; 'VAL
L53:
  %t90 = zext i8 %t84 to i32
  %t91 = icmp sge i32 %t90, 0
  %t92 = icmp sle i32 %t90, 255
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L56, label %L55, !prof !1
L55:
  br label %L25  ; bound check
L56:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12289, i8 %t84)
  ; [sparrow-http-http_2.adb:69:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t95 = load i32, ptr %stream_s12293, !range !8
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12289, i32 %t95)
  ret void
}


; ============================================================
; PROCEDURE Append_Reset
  ; [sparrow-http-http_2.adb:72:4]
; ============================================================
define void @sparrow__http__http_2__append_reset_s3145564745(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1, i32 %p2) {
entry:
  %stream_s12296 = alloca i32
  %code_s12297 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L58, label %L57, !prof !1  ; stack extent probe
L57:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L58
L58:
  %output_s12295 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12296
  store i32 %p2, ptr %code_s12297
  ; [sparrow-http-http_2.adb:75:7]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t6 = add i32 0, 4
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L60, label %L59, !prof !1
L59:
  br label %L61
L61:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L60:
  %t16 = zext i8 0 to i32
  %t17 = zext i8 255 to i32
  %t18 = icmp uge i32 3, %t16
  %t19 = icmp sge i32 3, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i32 3, %t17
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L63, label %L62, !prof !1
L62:
  br label %L61  ; bound check
L63:
  %t23 = trunc i32 3 to i8
  %t24 = add i32 0, 0
  %t27 = zext i8 0 to i32
  %t28 = zext i8 255 to i32
  %t29 = icmp uge i32 %t24, %t27
  %t30 = icmp sge i32 %t24, 0
  %t31 = and i1 %t30, %t29
  %t32 = icmp ule i32 %t24, %t28
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L65, label %L64, !prof !1
L64:
  br label %L61  ; bound check
L65:
  %t34 = trunc i32 %t24 to i8
  %t35 = load i32, ptr %stream_s12296, !range !8
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12295, i32 %t6, i8 %t23, i8 %t34, i32 %t35)
  ; [sparrow-http-http_2.adb:76:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t37 = load i32, ptr %code_s12297
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12295, i32 %t37)
  ret void
}


; ============================================================
; PROCEDURE Append_Window_Update
  ; [sparrow-http-http_2.adb:79:4]
; ============================================================
define void @sparrow__http__http_2__append_window_update_s3205220464(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1, i32 %p2) {
entry:
  %stream_s12300 = alloca i32
  %increment_s12301 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L67, label %L66, !prof !1  ; stack extent probe
L66:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L67
L67:
  %output_s12299 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12300
  store i32 %p2, ptr %increment_s12301
  ; [sparrow-http-http_2.adb:82:7]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t6 = add i32 0, 4
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L69, label %L68, !prof !1
L68:
  br label %L70
L70:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L69:
  %t16 = zext i8 0 to i32
  %t17 = zext i8 255 to i32
  %t18 = icmp uge i32 8, %t16
  %t19 = icmp sge i32 8, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i32 8, %t17
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L72, label %L71, !prof !1
L71:
  br label %L70  ; bound check
L72:
  %t23 = trunc i32 8 to i8
  %t24 = add i32 0, 0
  %t27 = zext i8 0 to i32
  %t28 = zext i8 255 to i32
  %t29 = icmp uge i32 %t24, %t27
  %t30 = icmp sge i32 %t24, 0
  %t31 = and i1 %t30, %t29
  %t32 = icmp ule i32 %t24, %t28
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L74, label %L73, !prof !1
L73:
  br label %L70  ; bound check
L74:
  %t34 = trunc i32 %t24 to i8
  %t35 = load i32, ptr %stream_s12300, !range !8
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12299, i32 %t6, i8 %t23, i8 %t34, i32 %t35)
  ; [sparrow-http-http_2.adb:83:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t37 = load i32, ptr %increment_s12301, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12299, i32 %t37)
  ret void
}


; ============================================================
; PROCEDURE Append_Goaway
  ; [sparrow-http-http_2.adb:86:4]
; ============================================================
define void @sparrow__http__http_2__append_goaway_s3145564745(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1, i32 %p2) {
entry:
  %last_stream_s12304 = alloca i32
  %code_s12305 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L76, label %L75, !prof !1  ; stack extent probe
L75:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L76
L76:
  %output_s12303 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %last_stream_s12304
  store i32 %p2, ptr %code_s12305
  ; [sparrow-http-http_2.adb:89:7]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t6 = add i32 0, 8
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L78, label %L77, !prof !1
L77:
  br label %L79
L79:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L78:
  %t16 = zext i8 0 to i32
  %t17 = zext i8 255 to i32
  %t18 = icmp uge i32 7, %t16
  %t19 = icmp sge i32 7, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i32 7, %t17
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L81, label %L80, !prof !1
L80:
  br label %L79  ; bound check
L81:
  %t23 = trunc i32 7 to i8
  %t24 = add i32 0, 0
  %t27 = zext i8 0 to i32
  %t28 = zext i8 255 to i32
  %t29 = icmp uge i32 %t24, %t27
  %t30 = icmp sge i32 %t24, 0
  %t31 = and i1 %t30, %t29
  %t32 = icmp ule i32 %t24, %t28
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L83, label %L82, !prof !1
L82:
  br label %L79  ; bound check
L83:
  %t34 = trunc i32 %t24 to i8
  %t35 = add i32 0, 0
  %t38 = icmp sge i32 %t35, 0
  %t39 = icmp sle i32 %t35, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L85, label %L84, !prof !1
L84:
  br label %L79  ; bound check
L85:
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12303, i32 %t6, i8 %t23, i8 %t34, i32 %t35)
  ; [sparrow-http-http_2.adb:90:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t42 = load i32, ptr %last_stream_s12304, !range !8
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12303, i32 %t42)
  ; [sparrow-http-http_2.adb:91:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t44 = load i32, ptr %code_s12305
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12303, i32 %t44)
  ret void
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-http-http_2.adb:100:4]
; ============================================================
define void @sparrow__http__http_2__fail_s4073256807(ptr nonnull noalias nocapture dereferenceable(20901) %p0, i32 %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %code_s12309 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L87, label %L86, !prof !1  ; stack extent probe
L86:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L87
L87:
  %this_s12308 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %code_s12309
  %output_s12310 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:103:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12308, i64 20819  ; field
  %t7 = load i8, ptr %t6  ; .Failed
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L89, label %L90  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L89:
  ; [sparrow-http-http_2.adb:104:10]
  ; CALL Append_Goaway
  ; apply Append_Goaway (procedure)
  %t14 = getelementptr i8, ptr %this_s12308, i64 20821  ; field
  %t15 = load i32, ptr %t14  ; .Last_Client_Stream
  %t16 = load i32, ptr %code_s12309
  call void @sparrow__http__http_2__append_goaway_s3145564745(ptr %output_s12310, i32 %t15, i32 %t16)
  br label %L88
L90:
  br label %L88
  ; -- END IF
L88:
  ; [sparrow-http-http_2.adb:106:7]
  ; ASSIGN .Failed :=
  %t18 = getelementptr i8, ptr %this_s12308, i64 20819  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t18  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Push_Event
  ; [sparrow-http-http_2.adb:109:4]
; ============================================================
define void @sparrow__http__http_2__push_event_s3239838349(ptr nonnull noalias nocapture dereferenceable(20901) %p0, ptr nonnull readonly nocapture dereferenceable(11) %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L92, label %L91, !prof !1  ; stack extent probe
L91:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L92
L92:
  %this_s12311 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12312 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %output_s12313 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:111:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12311, i64 20813  ; field
  %t7 = load i32, ptr %t6  ; .Event_Count
  %t9 = icmp eq i32 %t7, 400
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L94, label %L95  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L94:
  ; [sparrow-http-http_2.adb:112:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12311, i32 11, ptr %output_s12313)
  ; [sparrow-http-http_2.adb:113:10]
  ; RETURN from Push_Event
  ret void
L95:
  br label %L93
  ; -- END IF
L93:
  ; [sparrow-http-http_2.adb:115:7]
  ; ASSIGN indexed/slice :=
  %t16 = getelementptr i8, ptr %this_s12311, i64 16411  ; field
  %t18 = getelementptr i8, ptr %this_s12311, i64 20811  ; field
  %t19 = load i16, ptr %t18  ; .First_Event
  %t22 = getelementptr i8, ptr %this_s12311, i64 20813  ; field
  %t23 = load i32, ptr %t22  ; .Event_Count
  %t24 = sext i32 %t23 to i128
  %t25 = srem i128 %t24, 400  ; 'MOD
  %t26 = icmp slt i128 %t25, 0
  %t27 = add i128 %t25, 400
  %t28 = select i1 %t26, i128 %t27, i128 %t25
  %t29 = trunc i128 %t28 to i16
  %t31 = zext i16 %t19 to i32
  %t32 = zext i16 %t29 to i32
  %t33 = add i32 %t31, %t32
  %t34 = add i32 0, 400  ; modulus
  %t35 = urem i32 %t33, %t34
  %t36 = trunc i32 %t35 to i16
  %t37 = zext i16 %t36 to i32
  %index.below.first = icmp slt i32 %t37, 0
  %index.above.last = icmp sgt i32 %t37, 399
  %t40 = or i1 %index.below.first, %index.above.last
  br i1 %t40, label %L96, label %L97, !prof !0
L96:
  br label %L98
L98:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; index check failed
  unreachable
L97:
  %t42 = zext i32 %t37 to i64
  %a.elt.addr = getelementptr inbounds [11 x i8], ptr %t16, i64 %t42  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %item_s12312, i64 11, i1 false)
  ; [sparrow-http-http_2.adb:116:7]
  ; ASSIGN .Event_Count :=
  %t47 = getelementptr i8, ptr %this_s12311, i64 20813  ; field
  %t49 = getelementptr i8, ptr %this_s12311, i64 20813  ; field
  %t50 = load i32, ptr %t49  ; .Event_Count
  %t51 = add i32 0, 1
  %t53 = add nsw i32 %t50, %t51  ; wrapping here is erroneous or impossible
  %t56 = icmp sge i32 %t53, 0
  %t57 = icmp sle i32 %t53, 400
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L100, label %L99, !prof !1
L99:
  br label %L98  ; bound check
L100:
  store i32 %t53, ptr %t47  ; assignment
  ret void
}


; ============================================================
; FUNCTION Find
  ; [sparrow-http-http_2.adb:119:4]
; ============================================================
define i32 @sparrow__http__http_2__find_s2651041160(ptr nonnull readonly nocapture dereferenceable(20901) %p0, i32 %p1) nounwind uwtable {
entry:
  %stream_s12316 = alloca i32
  %place_s12317 = alloca i32  ; loop parameter
  %this_s12315 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12316
  ; [sparrow-http-http_2.adb:122:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %stream_s12316, !range !8
  %t6 = add i32 0, 0
  %t7 = icmp eq i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L104, label %L105  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L104:
  ; [sparrow-http-http_2.adb:123:10]
  ; RETURN from Find
  %t10 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t10
L105:
  br label %L103
  ; -- END IF
L103:
  ; [sparrow-http-http_2.adb:125:7]
  ; FOR Place IN  ... LOOP
  ; -- storage for loop parameter Place
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Place.range.null = icmp sgt i32 1, 100
  br i1 %Place.range.null, label %L109, label %L106, !prof !5  ; -> loop.exit / loop.init
L106:
  store i32 1, ptr %place_s12317
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L107
L107:
  %t15 = load i32, ptr %place_s12317
  ; [sparrow-http-http_2.adb:126:10]
  ; IF statement
  ; -- evaluate condition
  %t17 = getelementptr i8, ptr %this_s12315, i64 5407  ; field
  %t18 = load i32, ptr %place_s12317, !range !9
  %t19 = zext i32 %t18 to i64
  %elt.offset = sub nsw i64 %t19, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t17, i64 %elt.offset  ; &A (I) (composite component)
  %t22 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t23 = load i32, ptr %t22  ; .Id
  %t24 = load i32, ptr %stream_s12316, !range !8
  %t25 = icmp eq i32 %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [sparrow-http-http_2.adb:127:13]
  ; RETURN from Find
  %t28 = load i32, ptr %place_s12317, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t28
L112:
  br label %L110
  ; -- END IF
L110:
  br label %L108
L108:
  %Place.at.last = icmp eq i32 %t15, 100
  br i1 %Place.at.last, label %L109, label %L113  ; -> loop.exit / loop.inc
L113:
  %t30 = add nsw i32 %t15, 1
  store i32 %t30, ptr %place_s12317
  br label %L107
L109:
  ; [sparrow-http-http_2.adb:130:7]
  ; RETURN from Find
  %t31 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t31
}


; ============================================================
; FUNCTION Place_Of
  ; [sparrow-http-http_2.adb:133:4]
; ============================================================
define i32 @sparrow__http__http_2__place_of_s2651041160(ptr nonnull readonly nocapture dereferenceable(20901) %p0, i32 %p1) inlinehint {
entry:
  %stream_s12319 = alloca i32
  %this_s12318 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12319
  ; [sparrow-http-http_2.adb:133:83]
  ; RETURN from Place_Of
  ; apply Find (function)
  %t6 = load i32, ptr %stream_s12319, !range !8
  %t7 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12318, i32 %t6)
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t7
}


; ============================================================
; FUNCTION Holds
  ; [sparrow-http-http_2.adb:135:4]
; ============================================================
define i8 @sparrow__http__http_2__holds_s2538749853(ptr nonnull readonly nocapture dereferenceable(20901) %p0, i32 %p1, i32 %p2) inlinehint nounwind uwtable {
entry:
  %place_s12321 = alloca i32
  %stream_s12322 = alloca i32
  %this_s12320 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12321
  store i32 %p2, ptr %stream_s12322
  ; [sparrow-http-http_2.adb:136:19]
  ; RETURN from Holds
  %t5 = load i32, ptr %stream_s12322, !range !8
  %t6 = add i32 0, 0
  %t7 = icmp ne i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Landthen_check120
Landthen_check120:
  br i1 %t9, label %Landthen_right118, label %Landthen_done119
Landthen_right118:
  %t11 = getelementptr i8, ptr %this_s12320, i64 5407  ; field
  %t12 = load i32, ptr %place_s12321, !range !9
  %t13 = zext i32 %t12 to i64
  %elt.offset = sub nsw i64 %t13, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t11, i64 %elt.offset  ; &A (I) (composite component)
  %t16 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t17 = load i32, ptr %t16  ; .Id
  %t18 = load i32, ptr %stream_s12322, !range !8
  %t19 = icmp eq i32 %t17, %t18
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_merge121
Landthen_merge121:
  br label %Landthen_done119
Landthen_done119:
  %t22 = phi i1 [ false, %Landthen_check120 ], [ %t21, %Landthen_merge121 ]
  %t23 = zext i1 %t22 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t23
}


; ============================================================
; PROCEDURE Close_Lane
  ; [sparrow-http-http_2.adb:139:4]
; ============================================================
define void @sparrow__http__http_2__close_lane_s2308111691(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i8 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %place_s12325 = alloca i32
  %notify_s12326 = alloca i8
  %item__renamed_addr_s12328 = alloca ptr  ; renamed address slot
  %t28 = alloca [11 x i8]  ; record aggregate
  %t47 = alloca [110 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L123, label %L122, !prof !1  ; stack extent probe
L122:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L123
L123:
  %this_s12324 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12325
  store i8 %p2, ptr %notify_s12326
  %output_s12327 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %this_s12324, i64 5407  ; field
  %t7 = load i32, ptr %place_s12325, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12328
  ; [sparrow-http-http_2.adb:143:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  %t13 = load i32, ptr %t12  ; .Id
  %t14 = add i32 0, 0
  %t15 = icmp eq i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-http-http_2.adb:144:10]
  ; RETURN from Close_Lane
  ret void
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-http-http_2.adb:146:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %notify_s12326, !range !10
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_check130
Landthen_check130:
  br i1 %t19, label %Landthen_right128, label %Landthen_done129
Landthen_right128:
  %t20 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t21 = getelementptr i8, ptr %t20, i64 7  ; field
  %t22 = load i8, ptr %t21  ; .Reported
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_merge131
Landthen_merge131:
  br label %Landthen_done129
Landthen_done129:
  %t24 = phi i1 [ false, %Landthen_check130 ], [ %t23, %Landthen_merge131 ]
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-http-http_2.adb:147:10]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t29 = getelementptr i8, ptr %t28, i64 0  ; field
  store i8 5, ptr %t29
  %t31 = getelementptr i8, ptr %t28, i64 1  ; field
  %t32 = load i32, ptr %place_s12325, !range !9
  store i32 %t32, ptr %t31
  %t33 = getelementptr i8, ptr %t28, i64 5  ; field
  %t34 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t35 = getelementptr i8, ptr %t34, i64 0  ; field
  %t36 = load i32, ptr %t35  ; .Id
  store i32 %t36, ptr %t33
  %t37 = getelementptr i8, ptr %t28, i64 9  ; field
  store i16 200, ptr %t37
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12324, ptr %t28, ptr %output_s12327)
  br label %L127
L133:
  br label %L127
  ; -- END IF
L127:
  ; [sparrow-http-http_2.adb:149:7]
  ; CALL Free
  ; apply Free (procedure)
  %t40 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t41 = getelementptr i8, ptr %t40, i64 10  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t41)
  ; [sparrow-http-http_2.adb:150:7]
  ; CALL Free
  ; apply Free (procedure)
  %t42 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t43 = getelementptr i8, ptr %t42, i64 31  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t43)
  ; [sparrow-http-http_2.adb:151:7]
  ; CALL Free
  ; apply Free (procedure)
  %t44 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t45 = getelementptr i8, ptr %t44, i64 84  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t45)
  ; [sparrow-http-http_2.adb:152:7]
  ; ASSIGN Item :=
  %t46 = load ptr, ptr %item__renamed_addr_s12328  ; renamed address
  %t48 = getelementptr i8, ptr %t47, i64 0  ; field
  %t49 = add i32 0, 0
  %t52 = icmp sge i32 %t49, 0
  %t53 = icmp sle i32 %t49, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L135, label %L134, !prof !1
L134:
  br label %L136
L136:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; bound check
  unreachable
L135:
  store i32 %t49, ptr %t48
  %t56 = getelementptr i8, ptr %t47, i64 4  ; field
  store i8 0, ptr %t56
  %t58 = getelementptr i8, ptr %t47, i64 5  ; field
  store i8 0, ptr %t58
  %t60 = getelementptr i8, ptr %t47, i64 6  ; field
  store i8 0, ptr %t60
  %t62 = getelementptr i8, ptr %t47, i64 7  ; field
  store i8 0, ptr %t62
  %t64 = getelementptr i8, ptr %t47, i64 8  ; field
  store i8 0, ptr %t64
  %t66 = getelementptr i8, ptr %t47, i64 9  ; field
  store i8 0, ptr %t66
  %t68 = getelementptr i8, ptr %t47, i64 10  ; Head
  %t69 = add i32 0, 0
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L138, label %L137, !prof !1
L137:
  br label %L136  ; bound check
L138:
  %t75 = getelementptr i8, ptr %t68, i64 16  ; Length default
  store i32 %t69, ptr %t75
  %t77 = getelementptr i8, ptr %t68, i64 20  ; Overflowed default
  store i8 0, ptr %t77
  %t78 = getelementptr i8, ptr %t68, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t78  ; access default = null
  %t79 = getelementptr i8, ptr %t47, i64 31  ; Content
  %t80 = add i32 0, 0
  %t83 = icmp sge i32 %t80, 0
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L140, label %L139, !prof !1
L139:
  br label %L136  ; bound check
L140:
  %t86 = getelementptr i8, ptr %t79, i64 16  ; Length default
  store i32 %t80, ptr %t86
  %t88 = getelementptr i8, ptr %t79, i64 20  ; Overflowed default
  store i8 0, ptr %t88
  %t89 = getelementptr i8, ptr %t79, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t89  ; access default = null
  %t90 = getelementptr i8, ptr %t47, i64 52  ; field
  %t91 = add i32 0, 1
  %t94 = sub nsw i32 0, %t91  ; wrapping here is erroneous or impossible
  %t95 = sext i32 %t94 to i64
  %t98 = sext i32 -1 to i64
  %t99 = icmp sge i64 %t95, %t98
  %t100 = icmp sle i64 %t95, 1000000000000000000
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L142, label %L141, !prof !1
L141:
  br label %L136  ; bound check
L142:
  store i64 %t95, ptr %t90
  %t102 = getelementptr i8, ptr %t47, i64 60  ; field
  %t103 = add i64 0, 0
  %t106 = sext i32 0 to i64
  %t107 = icmp sge i64 %t103, %t106
  %t108 = icmp sle i64 %t103, 4611686018427387904
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L144, label %L143, !prof !1
L143:
  br label %L136  ; bound check
L144:
  store i64 %t103, ptr %t102
  %t110 = getelementptr i8, ptr %t47, i64 68  ; field
  %t111 = add i64 0, 0
  %t114 = sext i32 -2147483647 to i64
  %t115 = sext i32 2147483647 to i64
  %t116 = icmp sge i64 %t111, %t114
  %t117 = icmp sle i64 %t111, %t115
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L146, label %L145, !prof !1
L145:
  br label %L136  ; bound check
L146:
  store i64 %t111, ptr %t110
  %t119 = getelementptr i8, ptr %t47, i64 76  ; field
  %t120 = add i64 0, 0
  %t123 = sext i32 -2147483647 to i64
  %t124 = sext i32 2147483647 to i64
  %t125 = icmp sge i64 %t120, %t123
  %t126 = icmp sle i64 %t120, %t124
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L148, label %L147, !prof !1
L147:
  br label %L136  ; bound check
L148:
  store i64 %t120, ptr %t119
  %t128 = getelementptr i8, ptr %t47, i64 84  ; Output
  %t129 = add i32 0, 0
  %t132 = icmp sge i32 %t129, 0
  %t133 = icmp sle i32 %t129, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L150, label %L149, !prof !1
L149:
  br label %L136  ; bound check
L150:
  %t135 = getelementptr i8, ptr %t128, i64 16  ; Length default
  store i32 %t129, ptr %t135
  %t137 = getelementptr i8, ptr %t128, i64 20  ; Overflowed default
  store i8 0, ptr %t137
  %t138 = getelementptr i8, ptr %t128, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t138  ; access default = null
  %t139 = getelementptr i8, ptr %t47, i64 105  ; field
  %t140 = add i32 0, 0
  %t143 = icmp sge i32 %t140, 0
  %t144 = icmp sle i32 %t140, 2147483647
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L152, label %L151, !prof !1
L151:
  br label %L136  ; bound check
L152:
  store i32 %t140, ptr %t139
  %t146 = getelementptr i8, ptr %t47, i64 109  ; field
  store i8 0, ptr %t146
  call void @llvm.memmove.p0.p0.i64(ptr %t46, ptr %t47, i64 110, i1 false)
  ; [sparrow-http-http_2.adb:153:7]
  ; IF statement
  ; -- evaluate condition
  %t150 = getelementptr i8, ptr %this_s12324, i64 16407  ; field
  %t151 = load i32, ptr %t150  ; .Open_Count
  %t152 = add i32 0, 0
  %t153 = icmp sgt i32 %t151, %t152
  %t154 = zext i1 %t153 to i8
  %t155 = icmp ne i8 %t154, 0
  br i1 %t155, label %L154, label %L155  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L154:
  ; [sparrow-http-http_2.adb:154:10]
  ; ASSIGN .Open_Count :=
  %t157 = getelementptr i8, ptr %this_s12324, i64 16407  ; field
  %t159 = getelementptr i8, ptr %this_s12324, i64 16407  ; field
  %t160 = load i32, ptr %t159  ; .Open_Count
  %t161 = add i32 0, 1
  %t163 = sub nsw i32 %t160, %t161  ; wrapping here is erroneous or impossible
  %t166 = icmp sge i32 %t163, 0
  %t167 = icmp sle i32 %t163, 100
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L157, label %L156, !prof !1
L156:
  br label %L136  ; bound check
L157:
  store i32 %t163, ptr %t157  ; assignment
  br label %L153
L155:
  br label %L153
  ; -- END IF
L153:
  ret void
}


; ============================================================
; PROCEDURE Reset_Stream
  ; [sparrow-http-http_2.adb:159:4]
; ============================================================
define void @sparrow__http__http_2__reset_stream_s3888295207(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i32 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %stream_s12332 = alloca i32
  %code_s12333 = alloca i32
  %place_s12335 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L159, label %L158, !prof !1  ; stack extent probe
L158:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L159
L159:
  %this_s12331 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12332
  store i32 %p2, ptr %code_s12333
  %output_s12334 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:161:7]
  ; CONST Place : i32
  ; apply Find (function)
  %t6 = load i32, ptr %stream_s12332, !range !8
  %t7 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12331, i32 %t6)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %place_s12335
  ; [sparrow-http-http_2.adb:163:7]
  ; CALL Append_Reset
  ; apply Append_Reset (procedure)
  %t9 = load i32, ptr %stream_s12332, !range !8
  %t10 = load i32, ptr %code_s12333
  call void @sparrow__http__http_2__append_reset_s3145564745(ptr %output_s12334, i32 %t9, i32 %t10)
  ; [sparrow-http-http_2.adb:164:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i32, ptr %place_s12335, !range !8
  %t12 = add i32 0, 0
  %t13 = icmp ne i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L161, label %L162  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L161:
  ; [sparrow-http-http_2.adb:165:10]
  ; CALL Close_Lane
  ; apply Close_Lane (procedure)
  %t17 = load i32, ptr %place_s12335, !range !8
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 100
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L164, label %L163, !prof !1
L163:
  br label %L165
L165:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L164:
  call void @sparrow__http__http_2__close_lane_s2308111691(ptr %this_s12331, i32 %t17, i8 1, ptr %output_s12334)
  br label %L160
L162:
  br label %L160
  ; -- END IF
L160:
  ret void
}


; ============================================================
; PROCEDURE Response_Done
  ; [sparrow-http-http_2.adb:170:4]
; ============================================================
define void @sparrow__http__http_2__response_done_s3014758914(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %place_s12338 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L167, label %L166, !prof !1  ; stack extent probe
L166:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L167
L167:
  %this_s12337 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12338
  %output_s12339 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:173:7]
  ; ASSIGN .Sending :=
  %t6 = getelementptr i8, ptr %this_s12337, i64 5407  ; field
  %t7 = load i32, ptr %place_s12338, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 5  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t11  ; assignment
  ; [sparrow-http-http_2.adb:174:7]
  ; IF statement
  ; -- evaluate condition
  %t14 = getelementptr i8, ptr %this_s12337, i64 5407  ; field
  %t15 = load i32, ptr %place_s12338, !range !9
  %t16 = zext i32 %t15 to i64
  %elt.offset.17 = sub nsw i64 %t16, 1  ; index - A'FIRST
  %a.elt.addr.18 = getelementptr inbounds [110 x i8], ptr %t14, i64 %elt.offset.17  ; &A (I) (composite component)
  %t19 = getelementptr i8, ptr %a.elt.addr.18, i64 4  ; field
  %t20 = load i8, ptr %t19  ; .Receiving
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L169, label %L170  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L169:
  ; [sparrow-http-http_2.adb:176:10]
  ; CALL Append_Reset
  ; apply Append_Reset (procedure)
  %t24 = getelementptr i8, ptr %this_s12337, i64 5407  ; field
  %t25 = load i32, ptr %place_s12338, !range !9
  %t26 = zext i32 %t25 to i64
  %elt.offset.27 = sub nsw i64 %t26, 1  ; index - A'FIRST
  %a.elt.addr.28 = getelementptr inbounds [110 x i8], ptr %t24, i64 %elt.offset.27  ; &A (I) (composite component)
  %t29 = getelementptr i8, ptr %a.elt.addr.28, i64 0  ; field
  %t30 = load i32, ptr %t29  ; .Id
  call void @sparrow__http__http_2__append_reset_s3145564745(ptr %output_s12339, i32 %t30, i32 0)
  br label %L168
L170:
  br label %L168
  ; -- END IF
L168:
  ; [sparrow-http-http_2.adb:178:7]
  ; CALL Close_Lane
  ; apply Close_Lane (procedure)
  %t33 = load i32, ptr %place_s12338, !range !9
  call void @sparrow__http__http_2__close_lane_s2308111691(ptr %this_s12337, i32 %t33, i8 0, ptr %output_s12339)
  ret void
}


; ============================================================
; PROCEDURE Refuse
  ; [sparrow-http-http_2.adb:182:4]
; ============================================================
define void @sparrow__http__http_2__refuse_s2309721709(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i16 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %place_s12342 = alloca i32
  %status_s12343 = alloca i16
  %item__renamed_addr_s12345 = alloca ptr  ; renamed address slot
  %t20 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L172, label %L171, !prof !1  ; stack extent probe
L171:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L172
L172:
  %this_s12341 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12342
  store i16 %p2, ptr %status_s12343
  %output_s12344 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %this_s12341, i64 5407  ; field
  %t7 = load i32, ptr %place_s12342, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12345
  ; [sparrow-http-http_2.adb:186:7]
  ; ASSIGN .Discarding :=
  %t11 = load ptr, ptr %item__renamed_addr_s12345  ; renamed address
  %t12 = getelementptr i8, ptr %t11, i64 8  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t12  ; assignment
  ; [sparrow-http-http_2.adb:187:7]
  ; ASSIGN .Reported :=
  %t14 = load ptr, ptr %item__renamed_addr_s12345  ; renamed address
  %t15 = getelementptr i8, ptr %t14, i64 7  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t15  ; assignment
  ; [sparrow-http-http_2.adb:188:7]
  ; CALL Free
  ; apply Free (procedure)
  %t17 = load ptr, ptr %item__renamed_addr_s12345  ; renamed address
  %t18 = getelementptr i8, ptr %t17, i64 31  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t18)
  ; [sparrow-http-http_2.adb:189:7]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t21 = getelementptr i8, ptr %t20, i64 0  ; field
  store i8 3, ptr %t21
  %t23 = getelementptr i8, ptr %t20, i64 1  ; field
  %t24 = load i32, ptr %place_s12342, !range !9
  store i32 %t24, ptr %t23
  %t25 = getelementptr i8, ptr %t20, i64 5  ; field
  %t26 = load ptr, ptr %item__renamed_addr_s12345  ; renamed address
  %t27 = getelementptr i8, ptr %t26, i64 0  ; field
  %t28 = load i32, ptr %t27  ; .Id
  store i32 %t28, ptr %t25
  %t29 = getelementptr i8, ptr %t20, i64 9  ; field
  %t30 = load i16, ptr %status_s12343, !range !11
  store i16 %t30, ptr %t29
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12341, ptr %t20, ptr %output_s12344)
  ret void
}


; ============================================================
; PROCEDURE Credit_Stream
  ; [sparrow-http-http_2.adb:193:4]
; ============================================================
define void @sparrow__http__http_2__credit_stream_s2813422029(ptr nonnull noalias nocapture dereferenceable(20901) %p0, i32 %p1, i32 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %place_s12349 = alloca i32
  %count_s12350 = alloca i32
  %item__renamed_addr_s12352 = alloca ptr  ; renamed address slot
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L174, label %L173, !prof !1  ; stack extent probe
L173:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L174
L174:
  %this_s12348 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12349
  store i32 %p2, ptr %count_s12350
  %output_s12351 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %this_s12348, i64 5407  ; field
  %t7 = load i32, ptr %place_s12349, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12352
  ; [sparrow-http-http_2.adb:197:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i32, ptr %count_s12350, !range !8
  %t12 = add i32 0, 0
  %t13 = icmp sgt i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br label %Landthen_check178
Landthen_check178:
  br i1 %t15, label %Landthen_right176, label %Landthen_done177
Landthen_right176:
  %t16 = load ptr, ptr %item__renamed_addr_s12352  ; renamed address
  %t17 = getelementptr i8, ptr %t16, i64 4  ; field
  %t18 = load i8, ptr %t17  ; .Receiving
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge179
Landthen_merge179:
  br label %Landthen_done177
Landthen_done177:
  %t20 = phi i1 [ false, %Landthen_check178 ], [ %t19, %Landthen_merge179 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check182
Landthen_check182:
  br i1 %t22, label %Landthen_right180, label %Landthen_done181
Landthen_right180:
  %t23 = load ptr, ptr %item__renamed_addr_s12352  ; renamed address
  %t24 = getelementptr i8, ptr %t23, i64 68  ; field
  %t25 = load i64, ptr %t24  ; .Receive_Window
  ; apply Long (type conversion)
  %t27 = load i32, ptr %count_s12350, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t28 = sext i32 %t27 to i64
  %t30 = sext i32 2147483647 to i64
  %t31 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t30, i64 %t28)
  %t32 = extractvalue {i64, i1} %t31, 0
  %t33 = extractvalue {i64, i1} %t31, 1
  br i1 %t33, label %L183, label %L184, !prof !0
L183:
  br label %L185
L185:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; arithmetic overflow
  unreachable
L184:
  %t35 = icmp sle i64 %t25, %t32
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_merge186
Landthen_merge186:
  br label %Landthen_done181
Landthen_done181:
  %t38 = phi i1 [ false, %Landthen_check182 ], [ %t37, %Landthen_merge186 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  ; [sparrow-http-http_2.adb:200:10]
  ; ASSIGN .Receive_Window :=
  %t41 = load ptr, ptr %item__renamed_addr_s12352  ; renamed address
  %t42 = getelementptr i8, ptr %t41, i64 68  ; field
  %t43 = load ptr, ptr %item__renamed_addr_s12352  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 68  ; field
  %t45 = load i64, ptr %t44  ; .Receive_Window
  ; apply Long (type conversion)
  %t46 = load i32, ptr %count_s12350, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t47 = sext i32 %t46 to i64
  %t49 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t45, i64 %t47)
  %t50 = extractvalue {i64, i1} %t49, 0
  %t51 = extractvalue {i64, i1} %t49, 1
  br i1 %t51, label %L189, label %L190, !prof !0
L189:
  br label %L185  ; arithmetic overflow
L190:
  %t54 = sext i32 -2147483647 to i64
  %t55 = sext i32 2147483647 to i64
  %t56 = icmp sge i64 %t50, %t54
  %t57 = icmp sle i64 %t50, %t55
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L192, label %L191, !prof !1
L191:
  br label %L185  ; bound check
L192:
  store i64 %t50, ptr %t42  ; assignment
  ; [sparrow-http-http_2.adb:201:10]
  ; CALL Append_Window_Update
  ; apply Append_Window_Update (procedure)
  %t60 = load ptr, ptr %item__renamed_addr_s12352  ; renamed address
  %t61 = getelementptr i8, ptr %t60, i64 0  ; field
  %t62 = load i32, ptr %t61  ; .Id
  %t63 = load i32, ptr %count_s12350, !range !8
  %t66 = icmp sge i32 %t63, 1
  %t67 = icmp sle i32 %t63, 2147483647
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L194, label %L193, !prof !1
L193:
  br label %L185  ; bound check
L194:
  call void @sparrow__http__http_2__append_window_update_s3205220464(ptr %output_s12351, i32 %t62, i32 %t63)
  br label %L175
L188:
  br label %L175
  ; -- END IF
L175:
  ret void
}


; ============================================================
; PROCEDURE End_Request
  ; [sparrow-http-http_2.adb:206:4]
; ============================================================
define void @sparrow__http__http_2__end_request_s3014758914(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %place_s12356 = alloca i32
  %item__renamed_addr_s12358 = alloca ptr  ; renamed address slot
  %t59 = alloca [11 x i8]  ; record aggregate
  %t72 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L196, label %L195, !prof !1  ; stack extent probe
L195:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L196
L196:
  %this_s12355 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12356
  %output_s12357 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %this_s12355, i64 5407  ; field
  %t7 = load i32, ptr %place_s12356, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12358
  ; [sparrow-http-http_2.adb:210:7]
  ; ASSIGN .Receiving :=
  %t11 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t12 = getelementptr i8, ptr %t11, i64 4  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t12  ; assignment
  ; [sparrow-http-http_2.adb:211:7]
  ; IF statement
  ; -- evaluate condition
  %t14 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t15 = getelementptr i8, ptr %t14, i64 52  ; field
  %t16 = load i64, ptr %t15  ; .Declared_Length
  %t17 = add i32 0, 0
  %t19 = sext i32 %t17 to i64
  %t18 = icmp sge i64 %t16, %t19
  %t20 = zext i1 %t18 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_check200
Landthen_check200:
  br i1 %t21, label %Landthen_right198, label %Landthen_done199
Landthen_right198:
  %t22 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t23 = getelementptr i8, ptr %t22, i64 52  ; field
  %t24 = load i64, ptr %t23  ; .Declared_Length
  %t25 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t26 = getelementptr i8, ptr %t25, i64 60  ; field
  %t27 = load i64, ptr %t26  ; .Received_Total
  %t28 = icmp ne i64 %t24, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Landthen_merge201
Landthen_merge201:
  br label %Landthen_done199
Landthen_done199:
  %t31 = phi i1 [ false, %Landthen_check200 ], [ %t30, %Landthen_merge201 ]
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L202, label %L203  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L202:
  ; [sparrow-http-http_2.adb:212:10]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t35 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t36 = getelementptr i8, ptr %t35, i64 0  ; field
  %t37 = load i32, ptr %t36  ; .Id
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12355, i32 %t37, i32 1, ptr %output_s12357)
  ; [sparrow-http-http_2.adb:213:10]
  ; RETURN from End_Request
  ret void
L203:
  br label %L197
  ; -- END IF
L197:
  ; [sparrow-http-http_2.adb:215:7]
  ; IF statement
  ; -- evaluate condition
  %t40 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t41 = getelementptr i8, ptr %t40, i64 8  ; field
  %t42 = load i8, ptr %t41  ; .Discarding
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L205, label %L206  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L205:
  ; [sparrow-http-http_2.adb:216:10]
  ; IF statement
  ; -- evaluate condition
  %t44 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t45 = getelementptr i8, ptr %t44, i64 5  ; field
  %t46 = load i8, ptr %t45  ; .Sending
  %t48 = icmp ne i8 %t46, 0
  %t49 = xor i1 %t48, 1
  %t47 = zext i1 %t49 to i8
  %t50 = icmp ne i8 %t47, 0
  br i1 %t50, label %L208, label %L209  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L208:
  ; [sparrow-http-http_2.adb:217:13]
  ; CALL Close_Lane
  ; apply Close_Lane (procedure)
  %t52 = load i32, ptr %place_s12356, !range !9
  call void @sparrow__http__http_2__close_lane_s2308111691(ptr %this_s12355, i32 %t52, i8 0, ptr %output_s12357)
  br label %L207
L209:
  br label %L207
  ; -- END IF
L207:
  ; [sparrow-http-http_2.adb:219:10]
  ; RETURN from End_Request
  ret void
L206:
  br label %L204
  ; -- END IF
L204:
  ; [sparrow-http-http_2.adb:221:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t55 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t56 = getelementptr i8, ptr %t55, i64 9  ; field
  %t57 = load i8, ptr %t56  ; .Handling
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t57, label %L210 [ i8 1, label %L211 i8 2, label %L212 i8 0, label %L213 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L211)
L211:
  ; [sparrow-http-http_2.adb:223:13]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t60 = getelementptr i8, ptr %t59, i64 0  ; field
  store i8 2, ptr %t60
  %t62 = getelementptr i8, ptr %t59, i64 1  ; field
  %t63 = load i32, ptr %place_s12356, !range !9
  store i32 %t63, ptr %t62
  %t64 = getelementptr i8, ptr %t59, i64 5  ; field
  %t65 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t66 = getelementptr i8, ptr %t65, i64 0  ; field
  %t67 = load i32, ptr %t66  ; .Id
  store i32 %t67, ptr %t64
  %t68 = getelementptr i8, ptr %t59, i64 9  ; field
  store i16 200, ptr %t68
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12355, ptr %t59, ptr %output_s12357)
  br label %L210
  ; -- alternative #2 body (L212)
L212:
  ; [sparrow-http-http_2.adb:225:13]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t73 = getelementptr i8, ptr %t72, i64 0  ; field
  store i8 4, ptr %t73
  %t75 = getelementptr i8, ptr %t72, i64 1  ; field
  %t76 = load i32, ptr %place_s12356, !range !9
  store i32 %t76, ptr %t75
  %t77 = getelementptr i8, ptr %t72, i64 5  ; field
  %t78 = load ptr, ptr %item__renamed_addr_s12358  ; renamed address
  %t79 = getelementptr i8, ptr %t78, i64 0  ; field
  %t80 = load i32, ptr %t79  ; .Id
  store i32 %t80, ptr %t77
  %t81 = getelementptr i8, ptr %t72, i64 9  ; field
  store i16 200, ptr %t81
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12355, ptr %t72, ptr %output_s12357)
  br label %L210
  ; -- alternative #3 body (L213)
L213:
  br label %L210
  ; -- END CASE (L210)
L210:
  ret void
}


; ============================================================
; FUNCTION Is_Name_Character
  ; [sparrow-http-http_2.adb:234:4]
; ============================================================
define i8 @sparrow__http__http_2__is_name_character_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %item_s12361 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %item_s12361
  ; [sparrow-http-http_2.adb:235:12]
  ; RETURN from Is_Name_Character
  %t5 = load i8, ptr %item_s12361
  store i1 true, ptr %t6
  %t7 = add i8 0, 97
  %t8 = add i8 0, 122
  %t9 = zext i8 %t5 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = zext i8 %t8 to i32
  %t12 = icmp sge i32 %t9, %t10
  %t13 = icmp sle i32 %t9, %t11
  %t14 = and i1 %t12, %t13
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t6
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t6
  %t18 = load i1, ptr %t6
  br i1 %t18, label %L217, label %L216  ; try the next choice while none has matched
L217:
  %t19 = add i8 0, 48
  %t20 = add i8 0, 57
  %t21 = zext i8 %t5 to i32
  %t22 = zext i8 %t19 to i32
  %t23 = zext i8 %t20 to i32
  %t24 = icmp sge i32 %t21, %t22
  %t25 = icmp sle i32 %t21, %t23
  %t26 = and i1 %t24, %t25
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t6
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t6
  %t30 = load i1, ptr %t6
  br i1 %t30, label %L218, label %L216  ; try the next choice while none has matched
L218:
  %t31 = add i8 0, 33
  %t32 = icmp eq i8 %t5, %t31
  %t33 = xor i1 %t32, 1
  %t34 = load i1, ptr %t6
  %t35 = and i1 %t34, %t33
  store i1 %t35, ptr %t6
  %t36 = load i1, ptr %t6
  br i1 %t36, label %L219, label %L216  ; try the next choice while none has matched
L219:
  %t37 = add i8 0, 35
  %t38 = icmp eq i8 %t5, %t37
  %t39 = xor i1 %t38, 1
  %t40 = load i1, ptr %t6
  %t41 = and i1 %t40, %t39
  store i1 %t41, ptr %t6
  %t42 = load i1, ptr %t6
  br i1 %t42, label %L220, label %L216  ; try the next choice while none has matched
L220:
  %t43 = add i8 0, 36
  %t44 = icmp eq i8 %t5, %t43
  %t45 = xor i1 %t44, 1
  %t46 = load i1, ptr %t6
  %t47 = and i1 %t46, %t45
  store i1 %t47, ptr %t6
  %t48 = load i1, ptr %t6
  br i1 %t48, label %L221, label %L216  ; try the next choice while none has matched
L221:
  %t49 = add i8 0, 37
  %t50 = icmp eq i8 %t5, %t49
  %t51 = xor i1 %t50, 1
  %t52 = load i1, ptr %t6
  %t53 = and i1 %t52, %t51
  store i1 %t53, ptr %t6
  %t54 = load i1, ptr %t6
  br i1 %t54, label %L222, label %L216  ; try the next choice while none has matched
L222:
  %t55 = add i8 0, 38
  %t56 = icmp eq i8 %t5, %t55
  %t57 = xor i1 %t56, 1
  %t58 = load i1, ptr %t6
  %t59 = and i1 %t58, %t57
  store i1 %t59, ptr %t6
  %t60 = load i1, ptr %t6
  br i1 %t60, label %L223, label %L216  ; try the next choice while none has matched
L223:
  %t61 = add i8 0, 39
  %t62 = icmp eq i8 %t5, %t61
  %t63 = xor i1 %t62, 1
  %t64 = load i1, ptr %t6
  %t65 = and i1 %t64, %t63
  store i1 %t65, ptr %t6
  %t66 = load i1, ptr %t6
  br i1 %t66, label %L224, label %L216  ; try the next choice while none has matched
L224:
  %t67 = add i8 0, 42
  %t68 = icmp eq i8 %t5, %t67
  %t69 = xor i1 %t68, 1
  %t70 = load i1, ptr %t6
  %t71 = and i1 %t70, %t69
  store i1 %t71, ptr %t6
  %t72 = load i1, ptr %t6
  br i1 %t72, label %L225, label %L216  ; try the next choice while none has matched
L225:
  %t73 = add i8 0, 43
  %t74 = icmp eq i8 %t5, %t73
  %t75 = xor i1 %t74, 1
  %t76 = load i1, ptr %t6
  %t77 = and i1 %t76, %t75
  store i1 %t77, ptr %t6
  %t78 = load i1, ptr %t6
  br i1 %t78, label %L226, label %L216  ; try the next choice while none has matched
L226:
  %t79 = add i8 0, 45
  %t80 = icmp eq i8 %t5, %t79
  %t81 = xor i1 %t80, 1
  %t82 = load i1, ptr %t6
  %t83 = and i1 %t82, %t81
  store i1 %t83, ptr %t6
  %t84 = load i1, ptr %t6
  br i1 %t84, label %L227, label %L216  ; try the next choice while none has matched
L227:
  %t85 = add i8 0, 46
  %t86 = icmp eq i8 %t5, %t85
  %t87 = xor i1 %t86, 1
  %t88 = load i1, ptr %t6
  %t89 = and i1 %t88, %t87
  store i1 %t89, ptr %t6
  %t90 = load i1, ptr %t6
  br i1 %t90, label %L228, label %L216  ; try the next choice while none has matched
L228:
  %t91 = add i8 0, 94
  %t92 = icmp eq i8 %t5, %t91
  %t93 = xor i1 %t92, 1
  %t94 = load i1, ptr %t6
  %t95 = and i1 %t94, %t93
  store i1 %t95, ptr %t6
  %t96 = load i1, ptr %t6
  br i1 %t96, label %L229, label %L216  ; try the next choice while none has matched
L229:
  %t97 = add i8 0, 95
  %t98 = icmp eq i8 %t5, %t97
  %t99 = xor i1 %t98, 1
  %t100 = load i1, ptr %t6
  %t101 = and i1 %t100, %t99
  store i1 %t101, ptr %t6
  %t102 = load i1, ptr %t6
  br i1 %t102, label %L230, label %L216  ; try the next choice while none has matched
L230:
  %t103 = add i8 0, 96
  %t104 = icmp eq i8 %t5, %t103
  %t105 = xor i1 %t104, 1
  %t106 = load i1, ptr %t6
  %t107 = and i1 %t106, %t105
  store i1 %t107, ptr %t6
  %t108 = load i1, ptr %t6
  br i1 %t108, label %L231, label %L216  ; try the next choice while none has matched
L231:
  %t109 = add i8 0, 124
  %t110 = icmp eq i8 %t5, %t109
  %t111 = xor i1 %t110, 1
  %t112 = load i1, ptr %t6
  %t113 = and i1 %t112, %t111
  store i1 %t113, ptr %t6
  %t114 = load i1, ptr %t6
  br i1 %t114, label %L232, label %L216  ; try the next choice while none has matched
L232:
  %t115 = add i8 0, 126
  %t116 = icmp eq i8 %t5, %t115
  %t117 = xor i1 %t116, 1
  %t118 = load i1, ptr %t6
  %t119 = and i1 %t118, %t117
  store i1 %t119, ptr %t6
  br label %L216
L216:
  %t120 = load i1, ptr %t6
  %t121 = xor i1 %t120, 1
  %t122 = zext i1 %t121 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t122
}


; ============================================================
; FUNCTION Is_Connection_Specific
  ; [sparrow-http-http_2.adb:238:4]
; ============================================================
define i8 @sparrow__http__http_2__is_connection_specific_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %name_s12363 = alloca {ptr, ptr}
  %t37 = alloca i1  ; whether the elements agree
  %t76 = alloca i1  ; whether the elements agree
  %t118 = alloca i1  ; whether the elements agree
  %t160 = alloca i1  ; whether the elements agree
  %t202 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L234, label %L233, !prof !1  ; stack extent probe
L233:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L234
L234:
  store {ptr, ptr} %p0, ptr %name_s12363
  ; [sparrow-http-http_2.adb:240:42]
  ; RETURN from Is_Connection_Specific
  %t5 = load {ptr, ptr}, ptr %name_s12363
  %t6 = getelementptr [10 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = sext i32 %a1.first to i64
  %t15 = sext i32 %a1.last to i64
  %t16 = sub i64 %t15, %t14
  %t17 = add i64 %t16, 1
  %t18 = icmp sgt i64 %t14, %t15
  %t19 = select i1 %t18, i64 0, i64 %t17
  %a.bounds.20 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = sext i32 %a1.first.22 to i64
  %t26 = sext i32 %a1.last.24 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = icmp eq i64 %t19, %t30
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.data.33 = extractvalue {ptr, ptr} %fat, 0
  %t34 = icmp eq i64 %t19, 0
  %t35 = icmp eq i64 %t30, 0
  %t36 = and i1 %t34, %t35
  store i1 %t31, ptr %t37
  br i1 %t31, label %L235, label %L236
L235:
  %t38 = call i32 @memcmp (ptr %a.data, ptr %a.data.33, i64 %t19)
  %t39 = icmp eq i32 %t38, 0
  store i1 %t39, ptr %t37
  br label %L236
L236:
  %t40 = load i1, ptr %t37
  %t41 = or i1 %t36, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check239
Lorelse_check239:
  br i1 %t43, label %Lorelse_done238, label %Lorelse_right237
Lorelse_right237:
  %t44 = load {ptr, ptr}, ptr %name_s12363
  %t45 = getelementptr [10 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd2, 1
  %a.bounds.48 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = sext i32 %a1.first.50 to i64
  %t54 = sext i32 %a1.last.52 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %a.bounds.59 = extractvalue {ptr, ptr} %fat.47, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = sext i32 %a1.first.61 to i64
  %t65 = sext i32 %a1.last.63 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t70 = icmp eq i64 %t58, %t69
  %a.data.71 = extractvalue {ptr, ptr} %t44, 0
  %a.data.72 = extractvalue {ptr, ptr} %fat.47, 0
  %t73 = icmp eq i64 %t58, 0
  %t74 = icmp eq i64 %t69, 0
  %t75 = and i1 %t73, %t74
  store i1 %t70, ptr %t76
  br i1 %t70, label %L240, label %L241
L240:
  %t77 = call i32 @memcmp (ptr %a.data.71, ptr %a.data.72, i64 %t58)
  %t78 = icmp eq i32 %t77, 0
  store i1 %t78, ptr %t76
  br label %L241
L241:
  %t79 = load i1, ptr %t76
  %t80 = or i1 %t75, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br label %Lorelse_merge242
Lorelse_merge242:
  br label %Lorelse_done238
Lorelse_done238:
  %t83 = phi i1 [ true, %Lorelse_check239 ], [ %t82, %Lorelse_merge242 ]
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br label %Lorelse_check245
Lorelse_check245:
  br i1 %t85, label %Lorelse_done244, label %Lorelse_right243
Lorelse_right243:
  %t86 = load {ptr, ptr}, ptr %name_s12363
  %t87 = getelementptr [16 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd3, 1
  %a.bounds.90 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 0
  %a1.first.92 = load i32, ptr %a1.first.addr.91
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  %t95 = sext i32 %a1.first.92 to i64
  %t96 = sext i32 %a1.last.94 to i64
  %t97 = sub i64 %t96, %t95
  %t98 = add i64 %t97, 1
  %t99 = icmp sgt i64 %t95, %t96
  %t100 = select i1 %t99, i64 0, i64 %t98
  %a.bounds.101 = extractvalue {ptr, ptr} %fat.89, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t106 = sext i32 %a1.first.103 to i64
  %t107 = sext i32 %a1.last.105 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = icmp eq i64 %t100, %t111
  %a.data.113 = extractvalue {ptr, ptr} %t86, 0
  %a.data.114 = extractvalue {ptr, ptr} %fat.89, 0
  %t115 = icmp eq i64 %t100, 0
  %t116 = icmp eq i64 %t111, 0
  %t117 = and i1 %t115, %t116
  store i1 %t112, ptr %t118
  br i1 %t112, label %L246, label %L247
L246:
  %t119 = call i32 @memcmp (ptr %a.data.113, ptr %a.data.114, i64 %t100)
  %t120 = icmp eq i32 %t119, 0
  store i1 %t120, ptr %t118
  br label %L247
L247:
  %t121 = load i1, ptr %t118
  %t122 = or i1 %t117, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Lorelse_merge248
Lorelse_merge248:
  br label %Lorelse_done244
Lorelse_done244:
  %t125 = phi i1 [ true, %Lorelse_check245 ], [ %t124, %Lorelse_merge248 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br label %Lorelse_check251
Lorelse_check251:
  br i1 %t127, label %Lorelse_done250, label %Lorelse_right249
Lorelse_right249:
  %t128 = load {ptr, ptr}, ptr %name_s12363
  %t129 = getelementptr [17 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd4, 1
  %a.bounds.132 = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 0
  %a1.first.134 = load i32, ptr %a1.first.addr.133
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.132, i32 1
  %a1.last.136 = load i32, ptr %a1.last.addr.135
  %t137 = sext i32 %a1.first.134 to i64
  %t138 = sext i32 %a1.last.136 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.131, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = sext i32 %a1.first.145 to i64
  %t149 = sext i32 %a1.last.147 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t154 = icmp eq i64 %t142, %t153
  %a.data.155 = extractvalue {ptr, ptr} %t128, 0
  %a.data.156 = extractvalue {ptr, ptr} %fat.131, 0
  %t157 = icmp eq i64 %t142, 0
  %t158 = icmp eq i64 %t153, 0
  %t159 = and i1 %t157, %t158
  store i1 %t154, ptr %t160
  br i1 %t154, label %L252, label %L253
L252:
  %t161 = call i32 @memcmp (ptr %a.data.155, ptr %a.data.156, i64 %t142)
  %t162 = icmp eq i32 %t161, 0
  store i1 %t162, ptr %t160
  br label %L253
L253:
  %t163 = load i1, ptr %t160
  %t164 = or i1 %t159, %t163
  %t165 = zext i1 %t164 to i8
  %t166 = icmp ne i8 %t165, 0
  br label %Lorelse_merge254
Lorelse_merge254:
  br label %Lorelse_done250
Lorelse_done250:
  %t167 = phi i1 [ true, %Lorelse_check251 ], [ %t166, %Lorelse_merge254 ]
  %t168 = zext i1 %t167 to i8
  %t169 = icmp ne i8 %t168, 0
  br label %Lorelse_check257
Lorelse_check257:
  br i1 %t169, label %Lorelse_done256, label %Lorelse_right255
Lorelse_right255:
  %t170 = load {ptr, ptr}, ptr %name_s12363
  %t171 = getelementptr [7 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd5, 1
  %a.bounds.174 = extractvalue {ptr, ptr} %t170, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %t179 = sext i32 %a1.first.176 to i64
  %t180 = sext i32 %a1.last.178 to i64
  %t181 = sub i64 %t180, %t179
  %t182 = add i64 %t181, 1
  %t183 = icmp sgt i64 %t179, %t180
  %t184 = select i1 %t183, i64 0, i64 %t182
  %a.bounds.185 = extractvalue {ptr, ptr} %fat.173, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.185, i32 1
  %a1.last.189 = load i32, ptr %a1.last.addr.188
  %t190 = sext i32 %a1.first.187 to i64
  %t191 = sext i32 %a1.last.189 to i64
  %t192 = sub i64 %t191, %t190
  %t193 = add i64 %t192, 1
  %t194 = icmp sgt i64 %t190, %t191
  %t195 = select i1 %t194, i64 0, i64 %t193
  %t196 = icmp eq i64 %t184, %t195
  %a.data.197 = extractvalue {ptr, ptr} %t170, 0
  %a.data.198 = extractvalue {ptr, ptr} %fat.173, 0
  %t199 = icmp eq i64 %t184, 0
  %t200 = icmp eq i64 %t195, 0
  %t201 = and i1 %t199, %t200
  store i1 %t196, ptr %t202
  br i1 %t196, label %L258, label %L259
L258:
  %t203 = call i32 @memcmp (ptr %a.data.197, ptr %a.data.198, i64 %t184)
  %t204 = icmp eq i32 %t203, 0
  store i1 %t204, ptr %t202
  br label %L259
L259:
  %t205 = load i1, ptr %t202
  %t206 = or i1 %t201, %t205
  %t207 = zext i1 %t206 to i8
  %t208 = icmp ne i8 %t207, 0
  br label %Lorelse_merge260
Lorelse_merge260:
  br label %Lorelse_done256
Lorelse_done256:
  %t209 = phi i1 [ true, %Lorelse_check257 ], [ %t208, %Lorelse_merge260 ]
  %t210 = zext i1 %t209 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t210
}


; ============================================================
; FUNCTION Is_Clean_Value
  ; [sparrow-http-http_2.adb:243:4]
; ============================================================
define i8 @sparrow__http__http_2__is_clean_value_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %value_s12365 = alloca {ptr, ptr}
  %t6 = alloca i8
  %item__component_s12573 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %t29 = alloca i1  ; membership choices
  %t101 = alloca i1  ; membership choices
  %t144 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %value_s12365
  ; [sparrow-http-http_2.adb:245:7]
  ; RETURN from Is_Clean_Value
  ; [sparrow-http-http_2.adb:244:8]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-http_2.adb:244:8]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %value_s12365
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %Item.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t20, 0
  br i1 %Item.none, label %L268, label %L265, !prof !5  ; -> loop.exit / loop.init
L265:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L266
L266:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %item__component_s12573  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %item__component_s12573  ; renamed address
  %t27 = load i8, ptr %t28
  store i1 true, ptr %t29
  %t31 = icmp eq i8 %t27, 0
  %t32 = xor i1 %t31, 1
  %t33 = load i1, ptr %t29
  %t34 = and i1 %t33, %t32
  store i1 %t34, ptr %t29
  %t35 = load i1, ptr %t29
  br i1 %t35, label %L270, label %L269  ; try the next choice while none has matched
L270:
  %t37 = icmp eq i8 %t27, 13
  %t38 = xor i1 %t37, 1
  %t39 = load i1, ptr %t29
  %t40 = and i1 %t39, %t38
  store i1 %t40, ptr %t29
  %t41 = load i1, ptr %t29
  br i1 %t41, label %L271, label %L269  ; try the next choice while none has matched
L271:
  %t43 = icmp eq i8 %t27, 10
  %t44 = xor i1 %t43, 1
  %t45 = load i1, ptr %t29
  %t46 = and i1 %t45, %t44
  store i1 %t46, ptr %t29
  br label %L269
L269:
  %t47 = load i1, ptr %t29
  %t48 = xor i1 %t47, 1
  %t49 = xor i1 %t48, 1
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L272, label %L273  ; the predicate decides / the domain goes on
L273:
  br label %L264
L272:
  br label %L267
L267:
  %t52 = icmp eq i64 %t25, %Item.last
  br i1 %t52, label %L268, label %L274  ; -> loop.exit / loop.inc
L274:
  %t53 = add nsw i64 %t25, 1
  store i64 %t53, ptr %t7
  br label %L266
L268:
  br label %L263
  ; -- the predicate decided the value before the domain ran out
L264:
  store i8 0, ptr %t6
  br label %L263
L263:
  %t54 = load i8, ptr %t6
  %t55 = icmp ne i8 %t54, 0
  br label %Landthen_check277
Landthen_check277:
  br i1 %t55, label %Landthen_right275, label %Landthen_done276
Landthen_right275:
  %t57 = load {ptr, ptr}, ptr %value_s12365
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = add i32 0, 0
  %t71 = sext i32 %t69 to i64
  %t70 = icmp eq i64 %t68, %t71
  %t72 = zext i1 %t70 to i8
  %t73 = icmp ne i8 %t72, 0
  br label %Lorelse_check280
Lorelse_check280:
  br i1 %t73, label %Lorelse_done279, label %Lorelse_right278
Lorelse_right278:
  ; apply Value (symbol)
  %t74 = load {ptr, ptr}, ptr %value_s12365
  %a.data.75 = extractvalue {ptr, ptr} %t74, 0
  %a.bounds.76 = extractvalue {ptr, ptr} %t74, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %t82 = load {ptr, ptr}, ptr %value_s12365
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a.last = sext i32 %a1.first.85 to i64
  %t87 = sext i32 %a1.first.78 to i64
  %t88 = sext i32 %a1.last.80 to i64
  %index.offset = sub i64 %a.last, %t87  ; index - first
  %t90 = sub i64 %t88, %t87
  %t91 = add i64 %t90, 1
  %t92 = icmp slt i64 %t91, 1
  %index.room = select i1 %t92, i64 0, i64 %t91  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L281, label %L282, !prof !0
L281:
  br label %L283
L283:
  %t95 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t95)  ; index check failed
  unreachable
L282:
  %t96 = sext i32 %a1.first.85 to i64
  %t97 = sext i32 %a1.first.78 to i64
  %elt.offset = sub nsw i64 %t96, %t97  ; index - A'FIRST
  %a.elt.addr.99 = getelementptr inbounds i8, ptr %a.data.75, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.99  ; A (I)
  store i1 true, ptr %t101
  %t102 = add i8 0, 32
  %t103 = icmp eq i8 %a.elt, %t102
  %t104 = xor i1 %t103, 1
  %t105 = load i1, ptr %t101
  %t106 = and i1 %t105, %t104
  store i1 %t106, ptr %t101
  %t107 = load i1, ptr %t101
  br i1 %t107, label %L285, label %L284  ; try the next choice while none has matched
L285:
  %t109 = icmp eq i8 %a.elt, 9
  %t110 = xor i1 %t109, 1
  %t111 = load i1, ptr %t101
  %t112 = and i1 %t111, %t110
  store i1 %t112, ptr %t101
  br label %L284
L284:
  %t113 = load i1, ptr %t101
  %t114 = xor i1 %t113, 1
  %t115 = xor i1 %t114, 1
  %t116 = zext i1 %t115 to i8
  %t117 = icmp ne i8 %t116, 0
  br label %Landthen_check288
Landthen_check288:
  br i1 %t117, label %Landthen_right286, label %Landthen_done287
Landthen_right286:
  ; apply Value (symbol)
  %t118 = load {ptr, ptr}, ptr %value_s12365
  %a.data.119 = extractvalue {ptr, ptr} %t118, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %t126 = load {ptr, ptr}, ptr %value_s12365
  %a.bounds.127 = extractvalue {ptr, ptr} %t126, 1
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %a.last.130 = sext i32 %a1.last.129 to i64
  %t131 = sext i32 %a1.first.122 to i64
  %t132 = sext i32 %a1.last.124 to i64
  %index.offset.133 = sub i64 %a.last.130, %t131  ; index - first
  %t134 = sub i64 %t132, %t131
  %t135 = add i64 %t134, 1
  %t136 = icmp slt i64 %t135, 1
  %index.room.137 = select i1 %t136, i64 0, i64 %t135  ; the elements
  %index.outside.138 = icmp uge i64 %index.offset.133, %index.room.137
  br i1 %index.outside.138, label %L289, label %L290, !prof !0
L289:
  br label %L283  ; index check failed
L290:
  %t139 = sext i32 %a1.last.129 to i64
  %t140 = sext i32 %a1.first.122 to i64
  %elt.offset.141 = sub nsw i64 %t139, %t140  ; index - A'FIRST
  %a.elt.addr.142 = getelementptr inbounds i8, ptr %a.data.119, i64 %elt.offset.141  ; &A (I)
  %a.elt.143 = load i8, ptr %a.elt.addr.142  ; A (I)
  store i1 true, ptr %t144
  %t145 = add i8 0, 32
  %t146 = icmp eq i8 %a.elt.143, %t145
  %t147 = xor i1 %t146, 1
  %t148 = load i1, ptr %t144
  %t149 = and i1 %t148, %t147
  store i1 %t149, ptr %t144
  %t150 = load i1, ptr %t144
  br i1 %t150, label %L292, label %L291  ; try the next choice while none has matched
L292:
  %t152 = icmp eq i8 %a.elt.143, 9
  %t153 = xor i1 %t152, 1
  %t154 = load i1, ptr %t144
  %t155 = and i1 %t154, %t153
  store i1 %t155, ptr %t144
  br label %L291
L291:
  %t156 = load i1, ptr %t144
  %t157 = xor i1 %t156, 1
  %t158 = xor i1 %t157, 1
  %t159 = zext i1 %t158 to i8
  %t160 = icmp ne i8 %t159, 0
  br label %Landthen_merge293
Landthen_merge293:
  br label %Landthen_done287
Landthen_done287:
  %t161 = phi i1 [ false, %Landthen_check288 ], [ %t160, %Landthen_merge293 ]
  %t162 = zext i1 %t161 to i8
  %t163 = icmp ne i8 %t162, 0
  br label %Lorelse_merge294
Lorelse_merge294:
  br label %Lorelse_done279
Lorelse_done279:
  %t164 = phi i1 [ true, %Lorelse_check280 ], [ %t163, %Lorelse_merge294 ]
  %t165 = zext i1 %t164 to i8
  %t166 = icmp ne i8 %t165, 0
  br label %Landthen_merge295
Landthen_merge295:
  br label %Landthen_done276
Landthen_done276:
  %t167 = phi i1 [ false, %Landthen_check277 ], [ %t166, %Landthen_merge295 ]
  %t168 = zext i1 %t167 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t168
}


; ============================================================
; PROCEDURE Build_Head
  ; [sparrow-http-http_2.adb:250:4]
; ============================================================
define void @sparrow__http__http_2__build_head_s3905458397(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i32 %p4, ptr nonnull noalias nocapture dereferenceable(1) %p5, ptr nonnull noalias nocapture dereferenceable(1) %p6) {
entry:
  %place_s12370 = alloca i32
  %text_s12371 = alloca {ptr, ptr}
  %fields_s12372 = alloca {ptr, ptr}
  %count_s12373 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %item__renamed_addr_s12376 = alloca ptr  ; renamed address slot
  %method_first_s12378 = alloca i32
  %method_last_s12379 = alloca i32
  %path_first_s12380 = alloca i32
  %path_last_s12381 = alloca i32
  %host_first_s12382 = alloca i32
  %host_last_s12383 = alloca i32
  %has_method_s12384 = alloca i8, align 4
  %has_scheme_s12385 = alloca i8, align 4
  %has_path_s12386 = alloca i8, align 4
  %has_authority_s12387 = alloca i8, align 4
  %has_host_s12388 = alloca i8, align 4
  %regular_seen_s12389 = alloca i8, align 4
  %lines_s12390 = alloca [21 x i8], align 8  ; record type
  %cookies_s12391 = alloca [21 x i8], align 8  ; record type
  %line_count_s12392 = alloca i32
  %index_s12393 = alloca i32  ; loop parameter
  %ss.mark.60 = alloca { ptr, i64, i64 }
  %ss.mark.62 = alloca { ptr, i64, i64 }
  %name_s12394 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.151 = alloca [2 x i32]  ; bounds for 1 dims
  %value_s12395 = alloca {ptr, ptr}
  %a.bounds.slot.220 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.243 = alloca [2 x i32]  ; bounds for 1 dims
  %t345 = alloca i1  ; whether the elements agree
  %t463 = alloca i1  ; whether the elements agree
  %t512 = alloca i1  ; whether the elements agree
  %t630 = alloca i1  ; whether the elements agree
  %t701 = alloca i8
  %symbol__component_s12575 = alloca ptr  ; the component this iteration names
  %t702 = alloca i64  ; which component the iteration is at
  %t777 = alloca i1  ; whether the elements agree
  %t816 = alloca i1  ; whether the elements agree
  %t865 = alloca i1  ; whether the elements agree
  %a.bounds.slot.897 = alloca [2 x i32]  ; bounds for 1 dims
  %t930 = alloca i1  ; whether the elements agree
  %t1034 = alloca i1  ; whether the elements agree
  %t1086 = alloca i1  ; whether the elements agree
  %length_s12398 = alloca i64
  %t1135 = alloca i8
  %symbol__component_s12577 = alloca ptr  ; the component this iteration names
  %t1136 = alloca i64  ; which component the iteration is at
  %symbol__component_s12401 = alloca ptr  ; the component this iteration names
  %t1192 = alloca i64  ; which component the iteration is at
  %a.bounds.slot.1503 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1539 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1628 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L297, label %L296, !prof !1  ; stack extent probe
L296:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L297
L297:
  %this_s12369 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12370
  store {ptr, ptr} %p2, ptr %text_s12371
  store {ptr, ptr} %p3, ptr %fields_s12372
  store i32 %p4, ptr %count_s12373
  %valid_s12374 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %too_large_s12375 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = getelementptr i8, ptr %this_s12369, i64 5407  ; field
  %t9 = load i32, ptr %place_s12370, !range !9
  %t10 = zext i32 %t9 to i64
  %elt.offset = sub nsw i64 %t10, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t8, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12376
  ; [sparrow-http-http_2.adb:260:7]
  ; VAR Method_First : i32
  %t13 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t13, ptr %method_first_s12378
  ; [sparrow-http-http_2.adb:261:7]
  ; VAR Method_Last : i32
  %t14 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t14, ptr %method_last_s12379
  ; [sparrow-http-http_2.adb:262:7]
  ; VAR Path_First : i32
  %t15 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t15, ptr %path_first_s12380
  ; [sparrow-http-http_2.adb:263:7]
  ; VAR Path_Last : i32
  %t16 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t16, ptr %path_last_s12381
  ; [sparrow-http-http_2.adb:264:7]
  ; VAR Host_First : i32
  %t17 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t17, ptr %host_first_s12382
  ; [sparrow-http-http_2.adb:265:7]
  ; VAR Host_Last : i32
  %t18 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t18, ptr %host_last_s12383
  ; [sparrow-http-http_2.adb:266:7]
  ; VAR Has_Method : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_method_s12384
  ; [sparrow-http-http_2.adb:267:7]
  ; VAR Has_Scheme : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_scheme_s12385
  ; [sparrow-http-http_2.adb:268:7]
  ; VAR Has_Path : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_path_s12386
  ; [sparrow-http-http_2.adb:269:7]
  ; VAR Has_Authority : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_authority_s12387
  ; [sparrow-http-http_2.adb:270:7]
  ; VAR Has_Host : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_host_s12388
  ; [sparrow-http-http_2.adb:271:7]
  ; VAR Regular_Seen : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %regular_seen_s12389
  ; [sparrow-http-http_2.adb:272:7]
  ; VAR Lines : ptr
  %t25 = getelementptr i8, ptr %lines_s12390, i64 0
  call void @llvm.memset.p0.i64(ptr %t25, i8 0, i64 21, i1 false)  ; cleared
  %t26 = getelementptr i8, ptr %lines_s12390, i64 0
  %t27 = add i32 0, 0
  %t30 = icmp sge i32 %t27, 0
  %t31 = icmp sle i32 %t27, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L299, label %L298, !prof !1
L298:
  br label %L300
L300:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; bound check
  unreachable
L299:
  %t34 = getelementptr i8, ptr %t26, i64 16  ; Length default
  store i32 %t27, ptr %t34
  %t36 = getelementptr i8, ptr %t26, i64 20  ; Overflowed default
  store i8 0, ptr %t36
  %t37 = getelementptr i8, ptr %t26, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t37  ; access default = null
  ; [sparrow-http-http_2.adb:273:7]
  ; VAR Cookies : ptr
  %t38 = getelementptr i8, ptr %cookies_s12391, i64 0
  call void @llvm.memset.p0.i64(ptr %t38, i8 0, i64 21, i1 false)  ; cleared
  %t39 = getelementptr i8, ptr %cookies_s12391, i64 0
  %t40 = add i32 0, 0
  %t43 = icmp sge i32 %t40, 0
  %t44 = icmp sle i32 %t40, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L302, label %L301, !prof !1
L301:
  br label %L300  ; bound check
L302:
  %t46 = getelementptr i8, ptr %t39, i64 16  ; Length default
  store i32 %t40, ptr %t46
  %t48 = getelementptr i8, ptr %t39, i64 20  ; Overflowed default
  store i8 0, ptr %t48
  %t49 = getelementptr i8, ptr %t39, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t49  ; access default = null
  ; [sparrow-http-http_2.adb:274:7]
  ; VAR Line_Count : i32
  %t50 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t50, ptr %line_count_s12392
  ; [sparrow-http-http_2.adb:276:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12374  ; assignment
  ; [sparrow-http-http_2.adb:277:7]
  ; ASSIGN Too_Large :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %too_large_s12375  ; assignment
  ; [sparrow-http-http_2.adb:278:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t55 = add i32 0, 1
  %t56 = load i32, ptr %count_s12373, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t55, %t56
  br i1 %Index.range.null, label %L306, label %L303, !prof !5  ; -> loop.exit / loop.init
L303:
  store i32 %t55, ptr %index_s12393
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L304
L304:
  %t59 = load i32, ptr %index_s12393
  %ss.mark.entry.61 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.61, ptr %ss.mark.60
  ; [sparrow-http-http_2.adb:279:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.63 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.63, ptr %ss.mark.62
  ; [sparrow-http-http_2.adb:280:13]
  ; CONST Name : {ptr, ptr}
  ; apply Text (symbol)
  %t64 = load {ptr, ptr}, ptr %text_s12371
  %a.data = extractvalue {ptr, ptr} %t64, 0
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t71 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.72 = extractvalue {ptr, ptr} %t71, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = load i32, ptr %index_s12393, !range !8
  %a.last = sext i32 %t78 to i64
  %t80 = sext i32 %a1.first.75 to i64
  %t81 = sext i32 %a1.last.77 to i64
  %index.offset = sub i64 %a.last, %t80  ; index - first
  %t83 = sub i64 %t81, %t80
  %t84 = add i64 %t83, 1
  %t85 = icmp slt i64 %t84, 1
  %index.room = select i1 %t85, i64 0, i64 %t84  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L307, label %L308, !prof !0
L307:
  br label %L300  ; index check failed
L308:
  %t88 = sext i32 %t78 to i64
  %t89 = sext i32 %a1.first.75 to i64
  %elt.offset.90 = sub nsw i64 %t88, %t89  ; index - A'FIRST
  %a.elt.addr.91 = getelementptr inbounds [16 x i8], ptr %a.data.72, i64 %elt.offset.90  ; &A (I) (composite component)
  %t92 = getelementptr i8, ptr %a.elt.addr.91, i64 0  ; field
  %t93 = load i32, ptr %t92  ; .Name_First
  %t94 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.95 = extractvalue {ptr, ptr} %t94, 0
  %a.bounds.96 = extractvalue {ptr, ptr} %t94, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = load i32, ptr %index_s12393, !range !8
  %a.last.102 = sext i32 %t101 to i64
  %t103 = sext i32 %a1.first.98 to i64
  %t104 = sext i32 %a1.last.100 to i64
  %index.offset.105 = sub i64 %a.last.102, %t103  ; index - first
  %t106 = sub i64 %t104, %t103
  %t107 = add i64 %t106, 1
  %t108 = icmp slt i64 %t107, 1
  %index.room.109 = select i1 %t108, i64 0, i64 %t107  ; the elements
  %index.outside.110 = icmp uge i64 %index.offset.105, %index.room.109
  br i1 %index.outside.110, label %L309, label %L310, !prof !0
L309:
  br label %L300  ; index check failed
L310:
  %t111 = sext i32 %t101 to i64
  %t112 = sext i32 %a1.first.98 to i64
  %elt.offset.113 = sub nsw i64 %t111, %t112  ; index - A'FIRST
  %a.elt.addr.114 = getelementptr inbounds [16 x i8], ptr %a.data.95, i64 %elt.offset.113  ; &A (I) (composite component)
  %t115 = getelementptr i8, ptr %a.elt.addr.114, i64 4  ; field
  %t116 = load i32, ptr %t115  ; .Name_Last
  %t117 = icmp slt i32 %t93, %a1.first
  %t118 = icmp sgt i32 %t93, %a1.last
  %t119 = or i1 %t117, %t118
  %t120 = icmp slt i32 %t116, %a1.first
  %t121 = or i1 %t119, %t120
  %t122 = icmp sgt i32 %t116, %a1.last
  %t123 = or i1 %t121, %t122
  %t124 = icmp sle i32 %t93, %t116
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L311, label %L312, !prof !0
L311:
  br label %L300  ; slice bound outside array
L312:
  %t126 = sub i32 %t93, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t126  ; &A (slice'FIRST)
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t93, ptr %a1.first.addr.129
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t116, ptr %a1.last.addr.130
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.133 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = sext i32 %a1.first.136 to i64
  %t140 = sext i32 %a1.last.138 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %stack.now.145 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.146 = ptrtoint ptr %stack.now.145 to i64
  %frame.reaches = sub i64 %stack.now.addr.146, %t144  ; where this frame reaches
  %stack.floor.148 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.149 = icmp ugt i64 %frame.reaches, %stack.floor.148
  br i1 %stack.fits.149, label %L314, label %L313, !prof !1  ; stack extent probe
L313:
  call void @__ada_stack_check(i64 %t144)  ; storage exhaustion check
  br label %L314
L314:
  %t150 = alloca i8, i64 %t144, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t150)
  call void @llvm.memcpy.p0.p0.i64(ptr %t150, ptr %a.data.133, i64 %t144, i1 false)
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.slot.151, i32 0
  store i32 %a1.first.136, ptr %a1.first.addr.152
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.slot.151, i32 1
  store i32 %a1.last.138, ptr %a1.last.addr.153
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t150, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr %a.bounds.slot.151, 1
  store {ptr, ptr} %fat.155, ptr %name_s12394
  ; [sparrow-http-http_2.adb:281:13]
  ; CONST Value : {ptr, ptr}
  ; apply Text (symbol)
  %t156 = load {ptr, ptr}, ptr %text_s12371
  %a.data.157 = extractvalue {ptr, ptr} %t156, 0
  %a.bounds.158 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.164 = extractvalue {ptr, ptr} %t163, 0
  %a.bounds.165 = extractvalue {ptr, ptr} %t163, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = load i32, ptr %index_s12393, !range !8
  %a.last.171 = sext i32 %t170 to i64
  %t172 = sext i32 %a1.first.167 to i64
  %t173 = sext i32 %a1.last.169 to i64
  %index.offset.174 = sub i64 %a.last.171, %t172  ; index - first
  %t175 = sub i64 %t173, %t172
  %t176 = add i64 %t175, 1
  %t177 = icmp slt i64 %t176, 1
  %index.room.178 = select i1 %t177, i64 0, i64 %t176  ; the elements
  %index.outside.179 = icmp uge i64 %index.offset.174, %index.room.178
  br i1 %index.outside.179, label %L315, label %L316, !prof !0
L315:
  br label %L300  ; index check failed
L316:
  %t180 = sext i32 %t170 to i64
  %t181 = sext i32 %a1.first.167 to i64
  %elt.offset.182 = sub nsw i64 %t180, %t181  ; index - A'FIRST
  %a.elt.addr.183 = getelementptr inbounds [16 x i8], ptr %a.data.164, i64 %elt.offset.182  ; &A (I) (composite component)
  %t184 = getelementptr i8, ptr %a.elt.addr.183, i64 8  ; field
  %t185 = load i32, ptr %t184  ; .Value_First
  %t186 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = load i32, ptr %index_s12393, !range !8
  %a.last.194 = sext i32 %t193 to i64
  %t195 = sext i32 %a1.first.190 to i64
  %t196 = sext i32 %a1.last.192 to i64
  %index.offset.197 = sub i64 %a.last.194, %t195  ; index - first
  %t198 = sub i64 %t196, %t195
  %t199 = add i64 %t198, 1
  %t200 = icmp slt i64 %t199, 1
  %index.room.201 = select i1 %t200, i64 0, i64 %t199  ; the elements
  %index.outside.202 = icmp uge i64 %index.offset.197, %index.room.201
  br i1 %index.outside.202, label %L317, label %L318, !prof !0
L317:
  br label %L300  ; index check failed
L318:
  %t203 = sext i32 %t193 to i64
  %t204 = sext i32 %a1.first.190 to i64
  %elt.offset.205 = sub nsw i64 %t203, %t204  ; index - A'FIRST
  %a.elt.addr.206 = getelementptr inbounds [16 x i8], ptr %a.data.187, i64 %elt.offset.205  ; &A (I) (composite component)
  %t207 = getelementptr i8, ptr %a.elt.addr.206, i64 12  ; field
  %t208 = load i32, ptr %t207  ; .Value_Last
  %t209 = icmp slt i32 %t185, %a1.first.160
  %t210 = icmp sgt i32 %t185, %a1.last.162
  %t211 = or i1 %t209, %t210
  %t212 = icmp slt i32 %t208, %a1.first.160
  %t213 = or i1 %t211, %t212
  %t214 = icmp sgt i32 %t208, %a1.last.162
  %t215 = or i1 %t213, %t214
  %t216 = icmp sle i32 %t185, %t208
  %t217 = and i1 %t215, %t216
  br i1 %t217, label %L319, label %L320, !prof !0
L319:
  br label %L300  ; slice bound outside array
L320:
  %t218 = sub i32 %t185, %a1.first.160
  %slice.data.219 = getelementptr inbounds [1 x i8], ptr %a.data.157, i32 %t218  ; &A (slice'FIRST)
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.slot.220, i32 0
  store i32 %t185, ptr %a1.first.addr.221
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.slot.220, i32 1
  store i32 %t208, ptr %a1.last.addr.222
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %slice.data.219, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr %a.bounds.slot.220, 1
  %a.data.225 = extractvalue {ptr, ptr} %fat.224, 0
  %a.bounds.226 = extractvalue {ptr, ptr} %fat.224, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = sext i32 %a1.first.228 to i64
  %t232 = sext i32 %a1.last.230 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %stack.now.237 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.238 = ptrtoint ptr %stack.now.237 to i64
  %frame.reaches.239 = sub i64 %stack.now.addr.238, %t236  ; where this frame reaches
  %stack.floor.240 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.241 = icmp ugt i64 %frame.reaches.239, %stack.floor.240
  br i1 %stack.fits.241, label %L322, label %L321, !prof !1  ; stack extent probe
L321:
  call void @__ada_stack_check(i64 %t236)  ; storage exhaustion check
  br label %L322
L322:
  %t242 = alloca i8, i64 %t236, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t242)
  call void @llvm.memcpy.p0.p0.i64(ptr %t242, ptr %a.data.225, i64 %t236, i1 false)
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.slot.243, i32 0
  store i32 %a1.first.228, ptr %a1.first.addr.244
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %a.bounds.slot.243, i32 1
  store i32 %a1.last.230, ptr %a1.last.addr.245
  %fat.data.246 = insertvalue {ptr, ptr} undef, ptr %t242, 0
  %fat.247 = insertvalue {ptr, ptr} %fat.data.246, ptr %a.bounds.slot.243, 1
  store {ptr, ptr} %fat.247, ptr %value_s12395
  ; [sparrow-http-http_2.adb:283:13]
  ; IF statement
  ; -- evaluate condition
  %t249 = load {ptr, ptr}, ptr %name_s12394
  %a.bounds.250 = extractvalue {ptr, ptr} %t249, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %t255 = sext i32 %a1.first.252 to i64
  %t256 = sext i32 %a1.last.254 to i64
  %t257 = sub i64 %t256, %t255
  %t258 = add i64 %t257, 1
  %t259 = icmp sgt i64 %t255, %t256
  %t260 = select i1 %t259, i64 0, i64 %t258
  %t261 = add i32 0, 0
  %t263 = sext i32 %t261 to i64
  %t262 = icmp eq i64 %t260, %t263
  %t264 = zext i1 %t262 to i8
  %t265 = icmp ne i8 %t264, 0
  br label %Lorelse_check326
Lorelse_check326:
  br i1 %t265, label %Lorelse_done325, label %Lorelse_right324
Lorelse_right324:
  ; apply Is_Clean_Value (function)
  %t266 = load {ptr, ptr}, ptr %value_s12395
  %t267 = call i8 @sparrow__http__http_2__is_clean_value_s3862502820({ptr, ptr} %t266)
  %t269 = icmp ne i8 %t267, 0
  %t270 = xor i1 %t269, 1
  %t268 = zext i1 %t270 to i8
  %t271 = icmp ne i8 %t268, 0
  br label %Lorelse_merge327
Lorelse_merge327:
  br label %Lorelse_done325
Lorelse_done325:
  %t272 = phi i1 [ true, %Lorelse_check326 ], [ %t271, %Lorelse_merge327 ]
  %t273 = zext i1 %t272 to i8
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L328, label %L329  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L328:
  ; [sparrow-http-http_2.adb:284:16]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:285:16]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:286:16]
  ; RETURN from Build_Head
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L329:
  br label %L323
  ; -- END IF
L323:
  ; [sparrow-http-http_2.adb:288:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Name (symbol)
  %t278 = load {ptr, ptr}, ptr %name_s12394
  %a.data.279 = extractvalue {ptr, ptr} %t278, 0
  %a.bounds.280 = extractvalue {ptr, ptr} %t278, 1
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.280, i32 0
  %a1.first.282 = load i32, ptr %a1.first.addr.281
  %a1.last.addr.283 = getelementptr inbounds i32, ptr %a.bounds.280, i32 1
  %a1.last.284 = load i32, ptr %a1.last.addr.283
  %t286 = load {ptr, ptr}, ptr %name_s12394
  %a.bounds.287 = extractvalue {ptr, ptr} %t286, 1
  %a1.first.addr.288 = getelementptr inbounds i32, ptr %a.bounds.287, i32 0
  %a1.first.289 = load i32, ptr %a1.first.addr.288
  %a.last.290 = sext i32 %a1.first.289 to i64
  %t291 = sext i32 %a1.first.282 to i64
  %t292 = sext i32 %a1.last.284 to i64
  %index.offset.293 = sub i64 %a.last.290, %t291  ; index - first
  %t294 = sub i64 %t292, %t291
  %t295 = add i64 %t294, 1
  %t296 = icmp slt i64 %t295, 1
  %index.room.297 = select i1 %t296, i64 0, i64 %t295  ; the elements
  %index.outside.298 = icmp uge i64 %index.offset.293, %index.room.297
  br i1 %index.outside.298, label %L331, label %L332, !prof !0
L331:
  br label %L300  ; index check failed
L332:
  %t299 = sext i32 %a1.first.289 to i64
  %t300 = sext i32 %a1.first.282 to i64
  %elt.offset.301 = sub nsw i64 %t299, %t300  ; index - A'FIRST
  %a.elt.addr.302 = getelementptr inbounds i8, ptr %a.data.279, i64 %elt.offset.301  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.302  ; A (I)
  %t304 = add i8 0, 58
  %t305 = icmp eq i8 %a.elt, %t304
  %t306 = zext i1 %t305 to i8
  %t307 = icmp ne i8 %t306, 0
  br i1 %t307, label %L333, label %L334  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L333:
  ; [sparrow-http-http_2.adb:290:16]
  ; IF statement
  ; -- evaluate condition
  %t308 = load i8, ptr %regular_seen_s12389, !range !10
  %t309 = icmp ne i8 %t308, 0
  br i1 %t309, label %L336, label %L337  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L336:
  ; [sparrow-http-http_2.adb:291:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:292:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:293:19]
  ; RETURN from Build_Head
  %ss.mark.held.312 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.312)  ; leaving every secondary stack master
  ret void
L337:
  br label %L335
  ; -- END IF
L335:
  ; [sparrow-http-http_2.adb:295:16]
  ; IF statement
  ; -- evaluate condition
  %t313 = load {ptr, ptr}, ptr %name_s12394
  %t314 = getelementptr [7 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.315 = insertvalue {ptr, ptr} undef, ptr %t314, 0
  %fat.316 = insertvalue {ptr, ptr} %fat.data.315, ptr @.bnd6, 1
  %a.bounds.317 = extractvalue {ptr, ptr} %t313, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %t322 = sext i32 %a1.first.319 to i64
  %t323 = sext i32 %a1.last.321 to i64
  %t324 = sub i64 %t323, %t322
  %t325 = add i64 %t324, 1
  %t326 = icmp sgt i64 %t322, %t323
  %t327 = select i1 %t326, i64 0, i64 %t325
  %a.bounds.328 = extractvalue {ptr, ptr} %fat.316, 1
  %a1.first.addr.329 = getelementptr inbounds i32, ptr %a.bounds.328, i32 0
  %a1.first.330 = load i32, ptr %a1.first.addr.329
  %a1.last.addr.331 = getelementptr inbounds i32, ptr %a.bounds.328, i32 1
  %a1.last.332 = load i32, ptr %a1.last.addr.331
  %t333 = sext i32 %a1.first.330 to i64
  %t334 = sext i32 %a1.last.332 to i64
  %t335 = sub i64 %t334, %t333
  %t336 = add i64 %t335, 1
  %t337 = icmp sgt i64 %t333, %t334
  %t338 = select i1 %t337, i64 0, i64 %t336
  %t339 = icmp eq i64 %t327, %t338
  %a.data.340 = extractvalue {ptr, ptr} %t313, 0
  %a.data.341 = extractvalue {ptr, ptr} %fat.316, 0
  %t342 = icmp eq i64 %t327, 0
  %t343 = icmp eq i64 %t338, 0
  %t344 = and i1 %t342, %t343
  store i1 %t339, ptr %t345
  br i1 %t339, label %L339, label %L340
L339:
  %t346 = call i32 @memcmp (ptr %a.data.340, ptr %a.data.341, i64 %t327)
  %t347 = icmp eq i32 %t346, 0
  store i1 %t347, ptr %t345
  br label %L340
L340:
  %t348 = load i1, ptr %t345
  %t349 = or i1 %t344, %t348
  %t350 = zext i1 %t349 to i8
  %t351 = icmp ne i8 %t350, 0
  br label %Landthen_check343
Landthen_check343:
  br i1 %t351, label %Landthen_right341, label %Landthen_done342
Landthen_right341:
  %t352 = load i8, ptr %has_method_s12384, !range !10
  %t354 = icmp ne i8 %t352, 0
  %t355 = xor i1 %t354, 1
  %t353 = zext i1 %t355 to i8
  %t356 = icmp ne i8 %t353, 0
  br label %Landthen_merge344
Landthen_merge344:
  br label %Landthen_done342
Landthen_done342:
  %t357 = phi i1 [ false, %Landthen_check343 ], [ %t356, %Landthen_merge344 ]
  %t358 = zext i1 %t357 to i8
  %t359 = icmp ne i8 %t358, 0
  br label %Landthen_check347
Landthen_check347:
  br i1 %t359, label %Landthen_right345, label %Landthen_done346
Landthen_right345:
  %t361 = load {ptr, ptr}, ptr %value_s12395
  %a.bounds.362 = extractvalue {ptr, ptr} %t361, 1
  %a1.first.addr.363 = getelementptr inbounds i32, ptr %a.bounds.362, i32 0
  %a1.first.364 = load i32, ptr %a1.first.addr.363
  %a1.last.addr.365 = getelementptr inbounds i32, ptr %a.bounds.362, i32 1
  %a1.last.366 = load i32, ptr %a1.last.addr.365
  %t367 = sext i32 %a1.first.364 to i64
  %t368 = sext i32 %a1.last.366 to i64
  %t369 = sub i64 %t368, %t367
  %t370 = add i64 %t369, 1
  %t371 = icmp sgt i64 %t367, %t368
  %t372 = select i1 %t371, i64 0, i64 %t370
  %t373 = add i32 0, 0
  %t375 = sext i32 %t373 to i64
  %t374 = icmp sgt i64 %t372, %t375
  %t376 = zext i1 %t374 to i8
  %t377 = icmp ne i8 %t376, 0
  br label %Landthen_merge348
Landthen_merge348:
  br label %Landthen_done346
Landthen_done346:
  %t378 = phi i1 [ false, %Landthen_check347 ], [ %t377, %Landthen_merge348 ]
  %t379 = zext i1 %t378 to i8
  %t380 = icmp ne i8 %t379, 0
  br i1 %t380, label %L349, label %L350  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L349:
  ; [sparrow-http-http_2.adb:296:19]
  ; ASSIGN Has_Method :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_method_s12384  ; assignment
  ; [sparrow-http-http_2.adb:297:19]
  ; ASSIGN Method_First :=
  %t383 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.384 = extractvalue {ptr, ptr} %t383, 0
  %a.bounds.385 = extractvalue {ptr, ptr} %t383, 1
  %a1.first.addr.386 = getelementptr inbounds i32, ptr %a.bounds.385, i32 0
  %a1.first.387 = load i32, ptr %a1.first.addr.386
  %a1.last.addr.388 = getelementptr inbounds i32, ptr %a.bounds.385, i32 1
  %a1.last.389 = load i32, ptr %a1.last.addr.388
  %t390 = load i32, ptr %index_s12393, !range !8
  %a.last.391 = sext i32 %t390 to i64
  %t392 = sext i32 %a1.first.387 to i64
  %t393 = sext i32 %a1.last.389 to i64
  %index.offset.394 = sub i64 %a.last.391, %t392  ; index - first
  %t395 = sub i64 %t393, %t392
  %t396 = add i64 %t395, 1
  %t397 = icmp slt i64 %t396, 1
  %index.room.398 = select i1 %t397, i64 0, i64 %t396  ; the elements
  %index.outside.399 = icmp uge i64 %index.offset.394, %index.room.398
  br i1 %index.outside.399, label %L351, label %L352, !prof !0
L351:
  br label %L300  ; index check failed
L352:
  %t400 = sext i32 %t390 to i64
  %t401 = sext i32 %a1.first.387 to i64
  %elt.offset.402 = sub nsw i64 %t400, %t401  ; index - A'FIRST
  %a.elt.addr.403 = getelementptr inbounds [16 x i8], ptr %a.data.384, i64 %elt.offset.402  ; &A (I) (composite component)
  %t404 = getelementptr i8, ptr %a.elt.addr.403, i64 8  ; field
  %t405 = load i32, ptr %t404  ; .Value_First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t405, ptr %method_first_s12378  ; assignment
  ; [sparrow-http-http_2.adb:298:19]
  ; ASSIGN Method_Last :=
  %t407 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.408 = extractvalue {ptr, ptr} %t407, 0
  %a.bounds.409 = extractvalue {ptr, ptr} %t407, 1
  %a1.first.addr.410 = getelementptr inbounds i32, ptr %a.bounds.409, i32 0
  %a1.first.411 = load i32, ptr %a1.first.addr.410
  %a1.last.addr.412 = getelementptr inbounds i32, ptr %a.bounds.409, i32 1
  %a1.last.413 = load i32, ptr %a1.last.addr.412
  %t414 = load i32, ptr %index_s12393, !range !8
  %a.last.415 = sext i32 %t414 to i64
  %t416 = sext i32 %a1.first.411 to i64
  %t417 = sext i32 %a1.last.413 to i64
  %index.offset.418 = sub i64 %a.last.415, %t416  ; index - first
  %t419 = sub i64 %t417, %t416
  %t420 = add i64 %t419, 1
  %t421 = icmp slt i64 %t420, 1
  %index.room.422 = select i1 %t421, i64 0, i64 %t420  ; the elements
  %index.outside.423 = icmp uge i64 %index.offset.418, %index.room.422
  br i1 %index.outside.423, label %L353, label %L354, !prof !0
L353:
  br label %L300  ; index check failed
L354:
  %t424 = sext i32 %t414 to i64
  %t425 = sext i32 %a1.first.411 to i64
  %elt.offset.426 = sub nsw i64 %t424, %t425  ; index - A'FIRST
  %a.elt.addr.427 = getelementptr inbounds [16 x i8], ptr %a.data.408, i64 %elt.offset.426  ; &A (I) (composite component)
  %t428 = getelementptr i8, ptr %a.elt.addr.427, i64 12  ; field
  %t429 = load i32, ptr %t428  ; .Value_Last
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t429, ptr %method_last_s12379  ; assignment
  br label %L338

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:299:16]
L350:
  %t431 = load {ptr, ptr}, ptr %name_s12394
  %t432 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.433 = insertvalue {ptr, ptr} undef, ptr %t432, 0
  %fat.434 = insertvalue {ptr, ptr} %fat.data.433, ptr @.bnd7, 1
  %a.bounds.435 = extractvalue {ptr, ptr} %t431, 1
  %a1.first.addr.436 = getelementptr inbounds i32, ptr %a.bounds.435, i32 0
  %a1.first.437 = load i32, ptr %a1.first.addr.436
  %a1.last.addr.438 = getelementptr inbounds i32, ptr %a.bounds.435, i32 1
  %a1.last.439 = load i32, ptr %a1.last.addr.438
  %t440 = sext i32 %a1.first.437 to i64
  %t441 = sext i32 %a1.last.439 to i64
  %t442 = sub i64 %t441, %t440
  %t443 = add i64 %t442, 1
  %t444 = icmp sgt i64 %t440, %t441
  %t445 = select i1 %t444, i64 0, i64 %t443
  %a.bounds.446 = extractvalue {ptr, ptr} %fat.434, 1
  %a1.first.addr.447 = getelementptr inbounds i32, ptr %a.bounds.446, i32 0
  %a1.first.448 = load i32, ptr %a1.first.addr.447
  %a1.last.addr.449 = getelementptr inbounds i32, ptr %a.bounds.446, i32 1
  %a1.last.450 = load i32, ptr %a1.last.addr.449
  %t451 = sext i32 %a1.first.448 to i64
  %t452 = sext i32 %a1.last.450 to i64
  %t453 = sub i64 %t452, %t451
  %t454 = add i64 %t453, 1
  %t455 = icmp sgt i64 %t451, %t452
  %t456 = select i1 %t455, i64 0, i64 %t454
  %t457 = icmp eq i64 %t445, %t456
  %a.data.458 = extractvalue {ptr, ptr} %t431, 0
  %a.data.459 = extractvalue {ptr, ptr} %fat.434, 0
  %t460 = icmp eq i64 %t445, 0
  %t461 = icmp eq i64 %t456, 0
  %t462 = and i1 %t460, %t461
  store i1 %t457, ptr %t463
  br i1 %t457, label %L355, label %L356
L355:
  %t464 = call i32 @memcmp (ptr %a.data.458, ptr %a.data.459, i64 %t445)
  %t465 = icmp eq i32 %t464, 0
  store i1 %t465, ptr %t463
  br label %L356
L356:
  %t466 = load i1, ptr %t463
  %t467 = or i1 %t462, %t466
  %t468 = zext i1 %t467 to i8
  %t469 = icmp ne i8 %t468, 0
  br label %Landthen_check359
Landthen_check359:
  br i1 %t469, label %Landthen_right357, label %Landthen_done358
Landthen_right357:
  %t470 = load i8, ptr %has_scheme_s12385, !range !10
  %t472 = icmp ne i8 %t470, 0
  %t473 = xor i1 %t472, 1
  %t471 = zext i1 %t473 to i8
  %t474 = icmp ne i8 %t471, 0
  br label %Landthen_merge360
Landthen_merge360:
  br label %Landthen_done358
Landthen_done358:
  %t475 = phi i1 [ false, %Landthen_check359 ], [ %t474, %Landthen_merge360 ]
  %t476 = zext i1 %t475 to i8
  %t477 = icmp ne i8 %t476, 0
  br i1 %t477, label %L361, label %L362  ; ELSIF cond
L361:
  ; [sparrow-http-http_2.adb:300:19]
  ; ASSIGN Has_Scheme :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_scheme_s12385  ; assignment
  br label %L338

  ; -- ELSIF #2
  ; [sparrow-http-http_2.adb:301:16]
L362:
  %t480 = load {ptr, ptr}, ptr %name_s12394
  %t481 = getelementptr [5 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.482 = insertvalue {ptr, ptr} undef, ptr %t481, 0
  %fat.483 = insertvalue {ptr, ptr} %fat.data.482, ptr @.bnd8, 1
  %a.bounds.484 = extractvalue {ptr, ptr} %t480, 1
  %a1.first.addr.485 = getelementptr inbounds i32, ptr %a.bounds.484, i32 0
  %a1.first.486 = load i32, ptr %a1.first.addr.485
  %a1.last.addr.487 = getelementptr inbounds i32, ptr %a.bounds.484, i32 1
  %a1.last.488 = load i32, ptr %a1.last.addr.487
  %t489 = sext i32 %a1.first.486 to i64
  %t490 = sext i32 %a1.last.488 to i64
  %t491 = sub i64 %t490, %t489
  %t492 = add i64 %t491, 1
  %t493 = icmp sgt i64 %t489, %t490
  %t494 = select i1 %t493, i64 0, i64 %t492
  %a.bounds.495 = extractvalue {ptr, ptr} %fat.483, 1
  %a1.first.addr.496 = getelementptr inbounds i32, ptr %a.bounds.495, i32 0
  %a1.first.497 = load i32, ptr %a1.first.addr.496
  %a1.last.addr.498 = getelementptr inbounds i32, ptr %a.bounds.495, i32 1
  %a1.last.499 = load i32, ptr %a1.last.addr.498
  %t500 = sext i32 %a1.first.497 to i64
  %t501 = sext i32 %a1.last.499 to i64
  %t502 = sub i64 %t501, %t500
  %t503 = add i64 %t502, 1
  %t504 = icmp sgt i64 %t500, %t501
  %t505 = select i1 %t504, i64 0, i64 %t503
  %t506 = icmp eq i64 %t494, %t505
  %a.data.507 = extractvalue {ptr, ptr} %t480, 0
  %a.data.508 = extractvalue {ptr, ptr} %fat.483, 0
  %t509 = icmp eq i64 %t494, 0
  %t510 = icmp eq i64 %t505, 0
  %t511 = and i1 %t509, %t510
  store i1 %t506, ptr %t512
  br i1 %t506, label %L363, label %L364
L363:
  %t513 = call i32 @memcmp (ptr %a.data.507, ptr %a.data.508, i64 %t494)
  %t514 = icmp eq i32 %t513, 0
  store i1 %t514, ptr %t512
  br label %L364
L364:
  %t515 = load i1, ptr %t512
  %t516 = or i1 %t511, %t515
  %t517 = zext i1 %t516 to i8
  %t518 = icmp ne i8 %t517, 0
  br label %Landthen_check367
Landthen_check367:
  br i1 %t518, label %Landthen_right365, label %Landthen_done366
Landthen_right365:
  %t519 = load i8, ptr %has_path_s12386, !range !10
  %t521 = icmp ne i8 %t519, 0
  %t522 = xor i1 %t521, 1
  %t520 = zext i1 %t522 to i8
  %t523 = icmp ne i8 %t520, 0
  br label %Landthen_merge368
Landthen_merge368:
  br label %Landthen_done366
Landthen_done366:
  %t524 = phi i1 [ false, %Landthen_check367 ], [ %t523, %Landthen_merge368 ]
  %t525 = zext i1 %t524 to i8
  %t526 = icmp ne i8 %t525, 0
  br label %Landthen_check371
Landthen_check371:
  br i1 %t526, label %Landthen_right369, label %Landthen_done370
Landthen_right369:
  %t528 = load {ptr, ptr}, ptr %value_s12395
  %a.bounds.529 = extractvalue {ptr, ptr} %t528, 1
  %a1.first.addr.530 = getelementptr inbounds i32, ptr %a.bounds.529, i32 0
  %a1.first.531 = load i32, ptr %a1.first.addr.530
  %a1.last.addr.532 = getelementptr inbounds i32, ptr %a.bounds.529, i32 1
  %a1.last.533 = load i32, ptr %a1.last.addr.532
  %t534 = sext i32 %a1.first.531 to i64
  %t535 = sext i32 %a1.last.533 to i64
  %t536 = sub i64 %t535, %t534
  %t537 = add i64 %t536, 1
  %t538 = icmp sgt i64 %t534, %t535
  %t539 = select i1 %t538, i64 0, i64 %t537
  %t540 = add i32 0, 0
  %t542 = sext i32 %t540 to i64
  %t541 = icmp sgt i64 %t539, %t542
  %t543 = zext i1 %t541 to i8
  %t544 = icmp ne i8 %t543, 0
  br label %Landthen_merge372
Landthen_merge372:
  br label %Landthen_done370
Landthen_done370:
  %t545 = phi i1 [ false, %Landthen_check371 ], [ %t544, %Landthen_merge372 ]
  %t546 = zext i1 %t545 to i8
  %t547 = icmp ne i8 %t546, 0
  br i1 %t547, label %L373, label %L374  ; ELSIF cond
L373:
  ; [sparrow-http-http_2.adb:302:19]
  ; ASSIGN Has_Path :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_path_s12386  ; assignment
  ; [sparrow-http-http_2.adb:303:19]
  ; ASSIGN Path_First :=
  %t550 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.551 = extractvalue {ptr, ptr} %t550, 0
  %a.bounds.552 = extractvalue {ptr, ptr} %t550, 1
  %a1.first.addr.553 = getelementptr inbounds i32, ptr %a.bounds.552, i32 0
  %a1.first.554 = load i32, ptr %a1.first.addr.553
  %a1.last.addr.555 = getelementptr inbounds i32, ptr %a.bounds.552, i32 1
  %a1.last.556 = load i32, ptr %a1.last.addr.555
  %t557 = load i32, ptr %index_s12393, !range !8
  %a.last.558 = sext i32 %t557 to i64
  %t559 = sext i32 %a1.first.554 to i64
  %t560 = sext i32 %a1.last.556 to i64
  %index.offset.561 = sub i64 %a.last.558, %t559  ; index - first
  %t562 = sub i64 %t560, %t559
  %t563 = add i64 %t562, 1
  %t564 = icmp slt i64 %t563, 1
  %index.room.565 = select i1 %t564, i64 0, i64 %t563  ; the elements
  %index.outside.566 = icmp uge i64 %index.offset.561, %index.room.565
  br i1 %index.outside.566, label %L375, label %L376, !prof !0
L375:
  br label %L300  ; index check failed
L376:
  %t567 = sext i32 %t557 to i64
  %t568 = sext i32 %a1.first.554 to i64
  %elt.offset.569 = sub nsw i64 %t567, %t568  ; index - A'FIRST
  %a.elt.addr.570 = getelementptr inbounds [16 x i8], ptr %a.data.551, i64 %elt.offset.569  ; &A (I) (composite component)
  %t571 = getelementptr i8, ptr %a.elt.addr.570, i64 8  ; field
  %t572 = load i32, ptr %t571  ; .Value_First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t572, ptr %path_first_s12380  ; assignment
  ; [sparrow-http-http_2.adb:304:19]
  ; ASSIGN Path_Last :=
  %t574 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.575 = extractvalue {ptr, ptr} %t574, 0
  %a.bounds.576 = extractvalue {ptr, ptr} %t574, 1
  %a1.first.addr.577 = getelementptr inbounds i32, ptr %a.bounds.576, i32 0
  %a1.first.578 = load i32, ptr %a1.first.addr.577
  %a1.last.addr.579 = getelementptr inbounds i32, ptr %a.bounds.576, i32 1
  %a1.last.580 = load i32, ptr %a1.last.addr.579
  %t581 = load i32, ptr %index_s12393, !range !8
  %a.last.582 = sext i32 %t581 to i64
  %t583 = sext i32 %a1.first.578 to i64
  %t584 = sext i32 %a1.last.580 to i64
  %index.offset.585 = sub i64 %a.last.582, %t583  ; index - first
  %t586 = sub i64 %t584, %t583
  %t587 = add i64 %t586, 1
  %t588 = icmp slt i64 %t587, 1
  %index.room.589 = select i1 %t588, i64 0, i64 %t587  ; the elements
  %index.outside.590 = icmp uge i64 %index.offset.585, %index.room.589
  br i1 %index.outside.590, label %L377, label %L378, !prof !0
L377:
  br label %L300  ; index check failed
L378:
  %t591 = sext i32 %t581 to i64
  %t592 = sext i32 %a1.first.578 to i64
  %elt.offset.593 = sub nsw i64 %t591, %t592  ; index - A'FIRST
  %a.elt.addr.594 = getelementptr inbounds [16 x i8], ptr %a.data.575, i64 %elt.offset.593  ; &A (I) (composite component)
  %t595 = getelementptr i8, ptr %a.elt.addr.594, i64 12  ; field
  %t596 = load i32, ptr %t595  ; .Value_Last
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t596, ptr %path_last_s12381  ; assignment
  br label %L338

  ; -- ELSIF #3
  ; [sparrow-http-http_2.adb:305:16]
L374:
  %t598 = load {ptr, ptr}, ptr %name_s12394
  %t599 = getelementptr [10 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.600 = insertvalue {ptr, ptr} undef, ptr %t599, 0
  %fat.601 = insertvalue {ptr, ptr} %fat.data.600, ptr @.bnd9, 1
  %a.bounds.602 = extractvalue {ptr, ptr} %t598, 1
  %a1.first.addr.603 = getelementptr inbounds i32, ptr %a.bounds.602, i32 0
  %a1.first.604 = load i32, ptr %a1.first.addr.603
  %a1.last.addr.605 = getelementptr inbounds i32, ptr %a.bounds.602, i32 1
  %a1.last.606 = load i32, ptr %a1.last.addr.605
  %t607 = sext i32 %a1.first.604 to i64
  %t608 = sext i32 %a1.last.606 to i64
  %t609 = sub i64 %t608, %t607
  %t610 = add i64 %t609, 1
  %t611 = icmp sgt i64 %t607, %t608
  %t612 = select i1 %t611, i64 0, i64 %t610
  %a.bounds.613 = extractvalue {ptr, ptr} %fat.601, 1
  %a1.first.addr.614 = getelementptr inbounds i32, ptr %a.bounds.613, i32 0
  %a1.first.615 = load i32, ptr %a1.first.addr.614
  %a1.last.addr.616 = getelementptr inbounds i32, ptr %a.bounds.613, i32 1
  %a1.last.617 = load i32, ptr %a1.last.addr.616
  %t618 = sext i32 %a1.first.615 to i64
  %t619 = sext i32 %a1.last.617 to i64
  %t620 = sub i64 %t619, %t618
  %t621 = add i64 %t620, 1
  %t622 = icmp sgt i64 %t618, %t619
  %t623 = select i1 %t622, i64 0, i64 %t621
  %t624 = icmp eq i64 %t612, %t623
  %a.data.625 = extractvalue {ptr, ptr} %t598, 0
  %a.data.626 = extractvalue {ptr, ptr} %fat.601, 0
  %t627 = icmp eq i64 %t612, 0
  %t628 = icmp eq i64 %t623, 0
  %t629 = and i1 %t627, %t628
  store i1 %t624, ptr %t630
  br i1 %t624, label %L379, label %L380
L379:
  %t631 = call i32 @memcmp (ptr %a.data.625, ptr %a.data.626, i64 %t612)
  %t632 = icmp eq i32 %t631, 0
  store i1 %t632, ptr %t630
  br label %L380
L380:
  %t633 = load i1, ptr %t630
  %t634 = or i1 %t629, %t633
  %t635 = zext i1 %t634 to i8
  %t636 = icmp ne i8 %t635, 0
  br label %Landthen_check383
Landthen_check383:
  br i1 %t636, label %Landthen_right381, label %Landthen_done382
Landthen_right381:
  %t637 = load i8, ptr %has_authority_s12387, !range !10
  %t639 = icmp ne i8 %t637, 0
  %t640 = xor i1 %t639, 1
  %t638 = zext i1 %t640 to i8
  %t641 = icmp ne i8 %t638, 0
  br label %Landthen_merge384
Landthen_merge384:
  br label %Landthen_done382
Landthen_done382:
  %t642 = phi i1 [ false, %Landthen_check383 ], [ %t641, %Landthen_merge384 ]
  %t643 = zext i1 %t642 to i8
  %t644 = icmp ne i8 %t643, 0
  br i1 %t644, label %L385, label %L386  ; ELSIF cond
L385:
  ; [sparrow-http-http_2.adb:306:19]
  ; ASSIGN Has_Authority :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_authority_s12387  ; assignment
  ; [sparrow-http-http_2.adb:307:19]
  ; ASSIGN Host_First :=
  %t647 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.648 = extractvalue {ptr, ptr} %t647, 0
  %a.bounds.649 = extractvalue {ptr, ptr} %t647, 1
  %a1.first.addr.650 = getelementptr inbounds i32, ptr %a.bounds.649, i32 0
  %a1.first.651 = load i32, ptr %a1.first.addr.650
  %a1.last.addr.652 = getelementptr inbounds i32, ptr %a.bounds.649, i32 1
  %a1.last.653 = load i32, ptr %a1.last.addr.652
  %t654 = load i32, ptr %index_s12393, !range !8
  %a.last.655 = sext i32 %t654 to i64
  %t656 = sext i32 %a1.first.651 to i64
  %t657 = sext i32 %a1.last.653 to i64
  %index.offset.658 = sub i64 %a.last.655, %t656  ; index - first
  %t659 = sub i64 %t657, %t656
  %t660 = add i64 %t659, 1
  %t661 = icmp slt i64 %t660, 1
  %index.room.662 = select i1 %t661, i64 0, i64 %t660  ; the elements
  %index.outside.663 = icmp uge i64 %index.offset.658, %index.room.662
  br i1 %index.outside.663, label %L387, label %L388, !prof !0
L387:
  br label %L300  ; index check failed
L388:
  %t664 = sext i32 %t654 to i64
  %t665 = sext i32 %a1.first.651 to i64
  %elt.offset.666 = sub nsw i64 %t664, %t665  ; index - A'FIRST
  %a.elt.addr.667 = getelementptr inbounds [16 x i8], ptr %a.data.648, i64 %elt.offset.666  ; &A (I) (composite component)
  %t668 = getelementptr i8, ptr %a.elt.addr.667, i64 8  ; field
  %t669 = load i32, ptr %t668  ; .Value_First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t669, ptr %host_first_s12382  ; assignment
  ; [sparrow-http-http_2.adb:308:19]
  ; ASSIGN Host_Last :=
  %t671 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.672 = extractvalue {ptr, ptr} %t671, 0
  %a.bounds.673 = extractvalue {ptr, ptr} %t671, 1
  %a1.first.addr.674 = getelementptr inbounds i32, ptr %a.bounds.673, i32 0
  %a1.first.675 = load i32, ptr %a1.first.addr.674
  %a1.last.addr.676 = getelementptr inbounds i32, ptr %a.bounds.673, i32 1
  %a1.last.677 = load i32, ptr %a1.last.addr.676
  %t678 = load i32, ptr %index_s12393, !range !8
  %a.last.679 = sext i32 %t678 to i64
  %t680 = sext i32 %a1.first.675 to i64
  %t681 = sext i32 %a1.last.677 to i64
  %index.offset.682 = sub i64 %a.last.679, %t680  ; index - first
  %t683 = sub i64 %t681, %t680
  %t684 = add i64 %t683, 1
  %t685 = icmp slt i64 %t684, 1
  %index.room.686 = select i1 %t685, i64 0, i64 %t684  ; the elements
  %index.outside.687 = icmp uge i64 %index.offset.682, %index.room.686
  br i1 %index.outside.687, label %L389, label %L390, !prof !0
L389:
  br label %L300  ; index check failed
L390:
  %t688 = sext i32 %t678 to i64
  %t689 = sext i32 %a1.first.675 to i64
  %elt.offset.690 = sub nsw i64 %t688, %t689  ; index - A'FIRST
  %a.elt.addr.691 = getelementptr inbounds [16 x i8], ptr %a.data.672, i64 %elt.offset.690  ; &A (I) (composite component)
  %t692 = getelementptr i8, ptr %a.elt.addr.691, i64 12  ; field
  %t693 = load i32, ptr %t692  ; .Value_Last
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t693, ptr %host_last_s12383  ; assignment
  br label %L338
L386:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:310:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:311:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:312:19]
  ; RETURN from Build_Head
  %ss.mark.held.697 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.697)  ; leaving every secondary stack master
  ret void
  ; -- END IF
L338:
  br label %L330
L334:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:315:16]
  ; ASSIGN Regular_Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %regular_seen_s12389  ; assignment
  ; [sparrow-http-http_2.adb:316:16]
  ; IF statement
  ; -- evaluate condition
  ; [sparrow-http-http_2.adb:316:24]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t701
  ; [sparrow-http-http_2.adb:316:24]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t703 = load {ptr, ptr}, ptr %name_s12394
  %a.data.704 = extractvalue {ptr, ptr} %t703, 0
  %a.bounds.705 = extractvalue {ptr, ptr} %t703, 1
  %a1.first.addr.706 = getelementptr inbounds i32, ptr %a.bounds.705, i32 0
  %a1.first.707 = load i32, ptr %a1.first.addr.706
  %a1.last.addr.708 = getelementptr inbounds i32, ptr %a.bounds.705, i32 1
  %a1.last.709 = load i32, ptr %a1.last.addr.708
  %t710 = sext i32 %a1.first.707 to i64
  %t711 = sext i32 %a1.last.709 to i64
  %t712 = sub i64 %t711, %t710
  %t713 = add i64 %t712, 1
  %t714 = icmp sgt i64 %t710, %t711
  %t715 = select i1 %t714, i64 0, i64 %t713
  %Symbol.last = sub i64 %t715, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t715, 0
  br i1 %Symbol.none, label %L397, label %L394, !prof !5  ; -> loop.exit / loop.init
L394:
  store i64 0, ptr %t702
  %iteration.mark.719 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L395
L395:
  %t720 = load i64, ptr %t702
  %a.elt.addr.721 = getelementptr inbounds i8, ptr %a.data.704, i64 %t720  ; &A (I)
  store ptr %a.elt.addr.721, ptr %symbol__component_s12575  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  ; apply Is_Name_Character (function)
  %t723 = load ptr, ptr %symbol__component_s12575  ; renamed address
  %t722 = load i8, ptr %t723
  %t726 = zext i8 %t722 to i32
  %t727 = icmp sge i32 %t726, 0
  %t728 = icmp sle i32 %t726, 255
  %t729 = and i1 %t727, %t728
  br i1 %t729, label %L399, label %L398, !prof !1
L398:
  br label %L300  ; bound check
L399:
  %t730 = call i8 @sparrow__http__http_2__is_name_character_s3819386617(i8 %t722)
  %t731 = icmp ne i8 %t730, 0
  br i1 %t731, label %L400, label %L401  ; the predicate decides / the domain goes on
L401:
  br label %L393
L400:
  br label %L396
L396:
  %t732 = icmp eq i64 %t720, %Symbol.last
  br i1 %t732, label %L397, label %L402  ; -> loop.exit / loop.inc
L402:
  %t733 = add nsw i64 %t720, 1
  store i64 %t733, ptr %t702
  br label %L395
L397:
  br label %L392
  ; -- the predicate decided the value before the domain ran out
L393:
  store i8 0, ptr %t701
  br label %L392
L392:
  %t734 = load i8, ptr %t701
  %t736 = icmp ne i8 %t734, 0
  %t737 = xor i1 %t736, 1
  %t735 = zext i1 %t737 to i8
  %t738 = icmp ne i8 %t735, 0
  br label %Lorelse_check405
Lorelse_check405:
  br i1 %t738, label %Lorelse_done404, label %Lorelse_right403
Lorelse_right403:
  ; apply Is_Connection_Specific (function)
  %t739 = load {ptr, ptr}, ptr %name_s12394
  %t740 = call i8 @sparrow__http__http_2__is_connection_specific_s3862502820({ptr, ptr} %t739)
  %t741 = icmp ne i8 %t740, 0
  br label %Lorelse_merge406
Lorelse_merge406:
  br label %Lorelse_done404
Lorelse_done404:
  %t742 = phi i1 [ true, %Lorelse_check405 ], [ %t741, %Lorelse_merge406 ]
  %t743 = zext i1 %t742 to i8
  %t744 = icmp ne i8 %t743, 0
  br label %Lorelse_check409
Lorelse_check409:
  br i1 %t744, label %Lorelse_done408, label %Lorelse_right407
Lorelse_right407:
  %t745 = load {ptr, ptr}, ptr %name_s12394
  %t746 = getelementptr [2 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.747 = insertvalue {ptr, ptr} undef, ptr %t746, 0
  %fat.748 = insertvalue {ptr, ptr} %fat.data.747, ptr @.bnd10, 1
  %a.bounds.749 = extractvalue {ptr, ptr} %t745, 1
  %a1.first.addr.750 = getelementptr inbounds i32, ptr %a.bounds.749, i32 0
  %a1.first.751 = load i32, ptr %a1.first.addr.750
  %a1.last.addr.752 = getelementptr inbounds i32, ptr %a.bounds.749, i32 1
  %a1.last.753 = load i32, ptr %a1.last.addr.752
  %t754 = sext i32 %a1.first.751 to i64
  %t755 = sext i32 %a1.last.753 to i64
  %t756 = sub i64 %t755, %t754
  %t757 = add i64 %t756, 1
  %t758 = icmp sgt i64 %t754, %t755
  %t759 = select i1 %t758, i64 0, i64 %t757
  %a.bounds.760 = extractvalue {ptr, ptr} %fat.748, 1
  %a1.first.addr.761 = getelementptr inbounds i32, ptr %a.bounds.760, i32 0
  %a1.first.762 = load i32, ptr %a1.first.addr.761
  %a1.last.addr.763 = getelementptr inbounds i32, ptr %a.bounds.760, i32 1
  %a1.last.764 = load i32, ptr %a1.last.addr.763
  %t765 = sext i32 %a1.first.762 to i64
  %t766 = sext i32 %a1.last.764 to i64
  %t767 = sub i64 %t766, %t765
  %t768 = add i64 %t767, 1
  %t769 = icmp sgt i64 %t765, %t766
  %t770 = select i1 %t769, i64 0, i64 %t768
  %t771 = icmp eq i64 %t759, %t770
  %a.data.772 = extractvalue {ptr, ptr} %t745, 0
  %a.data.773 = extractvalue {ptr, ptr} %fat.748, 0
  %t774 = icmp eq i64 %t759, 0
  %t775 = icmp eq i64 %t770, 0
  %t776 = and i1 %t774, %t775
  store i1 %t771, ptr %t777
  br i1 %t771, label %L410, label %L411
L410:
  %t778 = call i32 @memcmp (ptr %a.data.772, ptr %a.data.773, i64 %t759)
  %t779 = icmp eq i32 %t778, 0
  store i1 %t779, ptr %t777
  br label %L411
L411:
  %t780 = load i1, ptr %t777
  %t781 = or i1 %t776, %t780
  %t782 = zext i1 %t781 to i8
  %t783 = icmp ne i8 %t782, 0
  br label %Landthen_check414
Landthen_check414:
  br i1 %t783, label %Landthen_right412, label %Landthen_done413
Landthen_right412:
  %t784 = load {ptr, ptr}, ptr %value_s12395
  %t785 = getelementptr [8 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.786 = insertvalue {ptr, ptr} undef, ptr %t785, 0
  %fat.787 = insertvalue {ptr, ptr} %fat.data.786, ptr @.bnd11, 1
  %a.bounds.788 = extractvalue {ptr, ptr} %t784, 1
  %a1.first.addr.789 = getelementptr inbounds i32, ptr %a.bounds.788, i32 0
  %a1.first.790 = load i32, ptr %a1.first.addr.789
  %a1.last.addr.791 = getelementptr inbounds i32, ptr %a.bounds.788, i32 1
  %a1.last.792 = load i32, ptr %a1.last.addr.791
  %t793 = sext i32 %a1.first.790 to i64
  %t794 = sext i32 %a1.last.792 to i64
  %t795 = sub i64 %t794, %t793
  %t796 = add i64 %t795, 1
  %t797 = icmp sgt i64 %t793, %t794
  %t798 = select i1 %t797, i64 0, i64 %t796
  %a.bounds.799 = extractvalue {ptr, ptr} %fat.787, 1
  %a1.first.addr.800 = getelementptr inbounds i32, ptr %a.bounds.799, i32 0
  %a1.first.801 = load i32, ptr %a1.first.addr.800
  %a1.last.addr.802 = getelementptr inbounds i32, ptr %a.bounds.799, i32 1
  %a1.last.803 = load i32, ptr %a1.last.addr.802
  %t804 = sext i32 %a1.first.801 to i64
  %t805 = sext i32 %a1.last.803 to i64
  %t806 = sub i64 %t805, %t804
  %t807 = add i64 %t806, 1
  %t808 = icmp sgt i64 %t804, %t805
  %t809 = select i1 %t808, i64 0, i64 %t807
  %t810 = icmp eq i64 %t798, %t809
  %a.data.811 = extractvalue {ptr, ptr} %t784, 0
  %a.data.812 = extractvalue {ptr, ptr} %fat.787, 0
  %t813 = icmp eq i64 %t798, 0
  %t814 = icmp eq i64 %t809, 0
  %t815 = and i1 %t813, %t814
  store i1 %t810, ptr %t816
  br i1 %t810, label %L415, label %L416
L415:
  %t817 = call i32 @memcmp (ptr %a.data.811, ptr %a.data.812, i64 %t798)
  %t818 = icmp eq i32 %t817, 0
  store i1 %t818, ptr %t816
  br label %L416
L416:
  %t819 = load i1, ptr %t816
  %t820 = or i1 %t815, %t819
  %t821 = xor i1 %t820, 1
  %t822 = zext i1 %t821 to i8
  %t823 = icmp ne i8 %t822, 0
  br label %Landthen_merge417
Landthen_merge417:
  br label %Landthen_done413
Landthen_done413:
  %t824 = phi i1 [ false, %Landthen_check414 ], [ %t823, %Landthen_merge417 ]
  %t825 = zext i1 %t824 to i8
  %t826 = icmp ne i8 %t825, 0
  br label %Lorelse_merge418
Lorelse_merge418:
  br label %Lorelse_done408
Lorelse_done408:
  %t827 = phi i1 [ true, %Lorelse_check409 ], [ %t826, %Lorelse_merge418 ]
  %t828 = zext i1 %t827 to i8
  %t829 = icmp ne i8 %t828, 0
  br i1 %t829, label %L419, label %L420  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L419:
  ; [sparrow-http-http_2.adb:320:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:321:19]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:322:19]
  ; RETURN from Build_Head
  %ss.mark.held.832 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.832)  ; leaving every secondary stack master
  ret void
L420:
  br label %L391
  ; -- END IF
L391:
  ; [sparrow-http-http_2.adb:324:16]
  ; IF statement
  ; -- evaluate condition
  %t833 = load {ptr, ptr}, ptr %name_s12394
  %t834 = getelementptr [4 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.835 = insertvalue {ptr, ptr} undef, ptr %t834, 0
  %fat.836 = insertvalue {ptr, ptr} %fat.data.835, ptr @.bnd12, 1
  %a.bounds.837 = extractvalue {ptr, ptr} %t833, 1
  %a1.first.addr.838 = getelementptr inbounds i32, ptr %a.bounds.837, i32 0
  %a1.first.839 = load i32, ptr %a1.first.addr.838
  %a1.last.addr.840 = getelementptr inbounds i32, ptr %a.bounds.837, i32 1
  %a1.last.841 = load i32, ptr %a1.last.addr.840
  %t842 = sext i32 %a1.first.839 to i64
  %t843 = sext i32 %a1.last.841 to i64
  %t844 = sub i64 %t843, %t842
  %t845 = add i64 %t844, 1
  %t846 = icmp sgt i64 %t842, %t843
  %t847 = select i1 %t846, i64 0, i64 %t845
  %a.bounds.848 = extractvalue {ptr, ptr} %fat.836, 1
  %a1.first.addr.849 = getelementptr inbounds i32, ptr %a.bounds.848, i32 0
  %a1.first.850 = load i32, ptr %a1.first.addr.849
  %a1.last.addr.851 = getelementptr inbounds i32, ptr %a.bounds.848, i32 1
  %a1.last.852 = load i32, ptr %a1.last.addr.851
  %t853 = sext i32 %a1.first.850 to i64
  %t854 = sext i32 %a1.last.852 to i64
  %t855 = sub i64 %t854, %t853
  %t856 = add i64 %t855, 1
  %t857 = icmp sgt i64 %t853, %t854
  %t858 = select i1 %t857, i64 0, i64 %t856
  %t859 = icmp eq i64 %t847, %t858
  %a.data.860 = extractvalue {ptr, ptr} %t833, 0
  %a.data.861 = extractvalue {ptr, ptr} %fat.836, 0
  %t862 = icmp eq i64 %t847, 0
  %t863 = icmp eq i64 %t858, 0
  %t864 = and i1 %t862, %t863
  store i1 %t859, ptr %t865
  br i1 %t859, label %L422, label %L423
L422:
  %t866 = call i32 @memcmp (ptr %a.data.860, ptr %a.data.861, i64 %t847)
  %t867 = icmp eq i32 %t866, 0
  store i1 %t867, ptr %t865
  br label %L423
L423:
  %t868 = load i1, ptr %t865
  %t869 = or i1 %t864, %t868
  %t870 = zext i1 %t869 to i8
  %t871 = icmp ne i8 %t870, 0
  br i1 %t871, label %L424, label %L425  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L424:
  ; [sparrow-http-http_2.adb:325:19]
  ; IF statement
  ; -- evaluate condition
  %t872 = load i8, ptr %has_host_s12388, !range !10
  %t873 = icmp ne i8 %t872, 0
  br label %Lorelse_check429
Lorelse_check429:
  br i1 %t873, label %Lorelse_done428, label %Lorelse_right427
Lorelse_right427:
  %t874 = load i8, ptr %has_authority_s12387, !range !10
  %t875 = icmp ne i8 %t874, 0
  br label %Landthen_check432
Landthen_check432:
  br i1 %t875, label %Landthen_right430, label %Landthen_done431
Landthen_right430:
  %t876 = load {ptr, ptr}, ptr %value_s12395
  ; apply Text (symbol)
  %t877 = load {ptr, ptr}, ptr %text_s12371
  %a.data.878 = extractvalue {ptr, ptr} %t877, 0
  %a.bounds.879 = extractvalue {ptr, ptr} %t877, 1
  %a1.first.addr.880 = getelementptr inbounds i32, ptr %a.bounds.879, i32 0
  %a1.first.881 = load i32, ptr %a1.first.addr.880
  %a1.last.addr.882 = getelementptr inbounds i32, ptr %a.bounds.879, i32 1
  %a1.last.883 = load i32, ptr %a1.last.addr.882
  %t884 = load i32, ptr %host_first_s12382, !range !7
  %t885 = load i32, ptr %host_last_s12383, !range !8
  %t886 = icmp slt i32 %t884, %a1.first.881
  %t887 = icmp sgt i32 %t884, %a1.last.883
  %t888 = or i1 %t886, %t887
  %t889 = icmp slt i32 %t885, %a1.first.881
  %t890 = or i1 %t888, %t889
  %t891 = icmp sgt i32 %t885, %a1.last.883
  %t892 = or i1 %t890, %t891
  %t893 = icmp sle i32 %t884, %t885
  %t894 = and i1 %t892, %t893
  br i1 %t894, label %L433, label %L434, !prof !0
L433:
  br label %L300  ; slice bound outside array
L434:
  %t895 = sub i32 %t884, %a1.first.881
  %slice.data.896 = getelementptr inbounds [1 x i8], ptr %a.data.878, i32 %t895  ; &A (slice'FIRST)
  %a1.first.addr.898 = getelementptr inbounds i32, ptr %a.bounds.slot.897, i32 0
  store i32 %t884, ptr %a1.first.addr.898
  %a1.last.addr.899 = getelementptr inbounds i32, ptr %a.bounds.slot.897, i32 1
  store i32 %t885, ptr %a1.last.addr.899
  %fat.data.900 = insertvalue {ptr, ptr} undef, ptr %slice.data.896, 0
  %fat.901 = insertvalue {ptr, ptr} %fat.data.900, ptr %a.bounds.slot.897, 1
  %a.bounds.902 = extractvalue {ptr, ptr} %t876, 1
  %a1.first.addr.903 = getelementptr inbounds i32, ptr %a.bounds.902, i32 0
  %a1.first.904 = load i32, ptr %a1.first.addr.903
  %a1.last.addr.905 = getelementptr inbounds i32, ptr %a.bounds.902, i32 1
  %a1.last.906 = load i32, ptr %a1.last.addr.905
  %t907 = sext i32 %a1.first.904 to i64
  %t908 = sext i32 %a1.last.906 to i64
  %t909 = sub i64 %t908, %t907
  %t910 = add i64 %t909, 1
  %t911 = icmp sgt i64 %t907, %t908
  %t912 = select i1 %t911, i64 0, i64 %t910
  %a.bounds.913 = extractvalue {ptr, ptr} %fat.901, 1
  %a1.first.addr.914 = getelementptr inbounds i32, ptr %a.bounds.913, i32 0
  %a1.first.915 = load i32, ptr %a1.first.addr.914
  %a1.last.addr.916 = getelementptr inbounds i32, ptr %a.bounds.913, i32 1
  %a1.last.917 = load i32, ptr %a1.last.addr.916
  %t918 = sext i32 %a1.first.915 to i64
  %t919 = sext i32 %a1.last.917 to i64
  %t920 = sub i64 %t919, %t918
  %t921 = add i64 %t920, 1
  %t922 = icmp sgt i64 %t918, %t919
  %t923 = select i1 %t922, i64 0, i64 %t921
  %t924 = icmp eq i64 %t912, %t923
  %a.data.925 = extractvalue {ptr, ptr} %t876, 0
  %a.data.926 = extractvalue {ptr, ptr} %fat.901, 0
  %t927 = icmp eq i64 %t912, 0
  %t928 = icmp eq i64 %t923, 0
  %t929 = and i1 %t927, %t928
  store i1 %t924, ptr %t930
  br i1 %t924, label %L435, label %L436
L435:
  %t931 = call i32 @memcmp (ptr %a.data.925, ptr %a.data.926, i64 %t912)
  %t932 = icmp eq i32 %t931, 0
  store i1 %t932, ptr %t930
  br label %L436
L436:
  %t933 = load i1, ptr %t930
  %t934 = or i1 %t929, %t933
  %t935 = xor i1 %t934, 1
  %t936 = zext i1 %t935 to i8
  %t937 = icmp ne i8 %t936, 0
  br label %Landthen_merge437
Landthen_merge437:
  br label %Landthen_done431
Landthen_done431:
  %t938 = phi i1 [ false, %Landthen_check432 ], [ %t937, %Landthen_merge437 ]
  %t939 = zext i1 %t938 to i8
  %t940 = icmp ne i8 %t939, 0
  br label %Lorelse_merge438
Lorelse_merge438:
  br label %Lorelse_done428
Lorelse_done428:
  %t941 = phi i1 [ true, %Lorelse_check429 ], [ %t940, %Lorelse_merge438 ]
  %t942 = zext i1 %t941 to i8
  %t943 = icmp ne i8 %t942, 0
  br i1 %t943, label %L439, label %L440  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L439:
  ; [sparrow-http-http_2.adb:326:22]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:327:22]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:328:22]
  ; RETURN from Build_Head
  %ss.mark.held.946 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.946)  ; leaving every secondary stack master
  ret void
L440:
  br label %L426
  ; -- END IF
L426:
  ; [sparrow-http-http_2.adb:330:19]
  ; ASSIGN Has_Host :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_host_s12388  ; assignment
  ; [sparrow-http-http_2.adb:331:19]
  ; IF statement
  ; -- evaluate condition
  %t949 = load i8, ptr %has_authority_s12387, !range !10
  %t951 = icmp ne i8 %t949, 0
  %t952 = xor i1 %t951, 1
  %t950 = zext i1 %t952 to i8
  %t953 = icmp ne i8 %t950, 0
  br i1 %t953, label %L442, label %L443  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L442:
  ; [sparrow-http-http_2.adb:332:22]
  ; ASSIGN Host_First :=
  %t954 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.955 = extractvalue {ptr, ptr} %t954, 0
  %a.bounds.956 = extractvalue {ptr, ptr} %t954, 1
  %a1.first.addr.957 = getelementptr inbounds i32, ptr %a.bounds.956, i32 0
  %a1.first.958 = load i32, ptr %a1.first.addr.957
  %a1.last.addr.959 = getelementptr inbounds i32, ptr %a.bounds.956, i32 1
  %a1.last.960 = load i32, ptr %a1.last.addr.959
  %t961 = load i32, ptr %index_s12393, !range !8
  %a.last.962 = sext i32 %t961 to i64
  %t963 = sext i32 %a1.first.958 to i64
  %t964 = sext i32 %a1.last.960 to i64
  %index.offset.965 = sub i64 %a.last.962, %t963  ; index - first
  %t966 = sub i64 %t964, %t963
  %t967 = add i64 %t966, 1
  %t968 = icmp slt i64 %t967, 1
  %index.room.969 = select i1 %t968, i64 0, i64 %t967  ; the elements
  %index.outside.970 = icmp uge i64 %index.offset.965, %index.room.969
  br i1 %index.outside.970, label %L444, label %L445, !prof !0
L444:
  br label %L300  ; index check failed
L445:
  %t971 = sext i32 %t961 to i64
  %t972 = sext i32 %a1.first.958 to i64
  %elt.offset.973 = sub nsw i64 %t971, %t972  ; index - A'FIRST
  %a.elt.addr.974 = getelementptr inbounds [16 x i8], ptr %a.data.955, i64 %elt.offset.973  ; &A (I) (composite component)
  %t975 = getelementptr i8, ptr %a.elt.addr.974, i64 8  ; field
  %t976 = load i32, ptr %t975  ; .Value_First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t976, ptr %host_first_s12382  ; assignment
  ; [sparrow-http-http_2.adb:333:22]
  ; ASSIGN Host_Last :=
  %t978 = load {ptr, ptr}, ptr %fields_s12372
  %a.data.979 = extractvalue {ptr, ptr} %t978, 0
  %a.bounds.980 = extractvalue {ptr, ptr} %t978, 1
  %a1.first.addr.981 = getelementptr inbounds i32, ptr %a.bounds.980, i32 0
  %a1.first.982 = load i32, ptr %a1.first.addr.981
  %a1.last.addr.983 = getelementptr inbounds i32, ptr %a.bounds.980, i32 1
  %a1.last.984 = load i32, ptr %a1.last.addr.983
  %t985 = load i32, ptr %index_s12393, !range !8
  %a.last.986 = sext i32 %t985 to i64
  %t987 = sext i32 %a1.first.982 to i64
  %t988 = sext i32 %a1.last.984 to i64
  %index.offset.989 = sub i64 %a.last.986, %t987  ; index - first
  %t990 = sub i64 %t988, %t987
  %t991 = add i64 %t990, 1
  %t992 = icmp slt i64 %t991, 1
  %index.room.993 = select i1 %t992, i64 0, i64 %t991  ; the elements
  %index.outside.994 = icmp uge i64 %index.offset.989, %index.room.993
  br i1 %index.outside.994, label %L446, label %L447, !prof !0
L446:
  br label %L300  ; index check failed
L447:
  %t995 = sext i32 %t985 to i64
  %t996 = sext i32 %a1.first.982 to i64
  %elt.offset.997 = sub nsw i64 %t995, %t996  ; index - A'FIRST
  %a.elt.addr.998 = getelementptr inbounds [16 x i8], ptr %a.data.979, i64 %elt.offset.997  ; &A (I) (composite component)
  %t999 = getelementptr i8, ptr %a.elt.addr.998, i64 12  ; field
  %t1000 = load i32, ptr %t999  ; .Value_Last
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t1000, ptr %host_last_s12383  ; assignment
  br label %L441
L443:
  br label %L441
  ; -- END IF
L441:
  br label %L421

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:335:16]
L425:
  %t1002 = load {ptr, ptr}, ptr %name_s12394
  %t1003 = getelementptr [6 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.1004 = insertvalue {ptr, ptr} undef, ptr %t1003, 0
  %fat.1005 = insertvalue {ptr, ptr} %fat.data.1004, ptr @.bnd13, 1
  %a.bounds.1006 = extractvalue {ptr, ptr} %t1002, 1
  %a1.first.addr.1007 = getelementptr inbounds i32, ptr %a.bounds.1006, i32 0
  %a1.first.1008 = load i32, ptr %a1.first.addr.1007
  %a1.last.addr.1009 = getelementptr inbounds i32, ptr %a.bounds.1006, i32 1
  %a1.last.1010 = load i32, ptr %a1.last.addr.1009
  %t1011 = sext i32 %a1.first.1008 to i64
  %t1012 = sext i32 %a1.last.1010 to i64
  %t1013 = sub i64 %t1012, %t1011
  %t1014 = add i64 %t1013, 1
  %t1015 = icmp sgt i64 %t1011, %t1012
  %t1016 = select i1 %t1015, i64 0, i64 %t1014
  %a.bounds.1017 = extractvalue {ptr, ptr} %fat.1005, 1
  %a1.first.addr.1018 = getelementptr inbounds i32, ptr %a.bounds.1017, i32 0
  %a1.first.1019 = load i32, ptr %a1.first.addr.1018
  %a1.last.addr.1020 = getelementptr inbounds i32, ptr %a.bounds.1017, i32 1
  %a1.last.1021 = load i32, ptr %a1.last.addr.1020
  %t1022 = sext i32 %a1.first.1019 to i64
  %t1023 = sext i32 %a1.last.1021 to i64
  %t1024 = sub i64 %t1023, %t1022
  %t1025 = add i64 %t1024, 1
  %t1026 = icmp sgt i64 %t1022, %t1023
  %t1027 = select i1 %t1026, i64 0, i64 %t1025
  %t1028 = icmp eq i64 %t1016, %t1027
  %a.data.1029 = extractvalue {ptr, ptr} %t1002, 0
  %a.data.1030 = extractvalue {ptr, ptr} %fat.1005, 0
  %t1031 = icmp eq i64 %t1016, 0
  %t1032 = icmp eq i64 %t1027, 0
  %t1033 = and i1 %t1031, %t1032
  store i1 %t1028, ptr %t1034
  br i1 %t1028, label %L448, label %L449
L448:
  %t1035 = call i32 @memcmp (ptr %a.data.1029, ptr %a.data.1030, i64 %t1016)
  %t1036 = icmp eq i32 %t1035, 0
  store i1 %t1036, ptr %t1034
  br label %L449
L449:
  %t1037 = load i1, ptr %t1034
  %t1038 = or i1 %t1033, %t1037
  %t1039 = zext i1 %t1038 to i8
  %t1040 = icmp ne i8 %t1039, 0
  br i1 %t1040, label %L450, label %L451  ; ELSIF cond
L450:
  ; [sparrow-http-http_2.adb:336:19]
  ; IF statement
  ; -- evaluate condition
  %t1042 = getelementptr i8, ptr %cookies_s12391, i64 16  ; field
  %t1043 = load i32, ptr %t1042  ; .Length
  %t1044 = add i32 0, 0
  %t1045 = icmp sgt i32 %t1043, %t1044
  %t1046 = zext i1 %t1045 to i8
  %t1047 = icmp ne i8 %t1046, 0
  br i1 %t1047, label %L453, label %L454  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L453:
  ; [sparrow-http-http_2.adb:337:22]
  ; CALL Append
  ; apply Append (procedure)
  %t1049 = getelementptr [2 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.1050 = insertvalue {ptr, ptr} undef, ptr %t1049, 0
  %fat.1051 = insertvalue {ptr, ptr} %fat.data.1050, ptr @.bnd14, 1
  call void @sparrow__buffers__append_s3228682939(ptr %cookies_s12391, {ptr, ptr} %fat.1051)
  br label %L452
L454:
  br label %L452
  ; -- END IF
L452:
  ; [sparrow-http-http_2.adb:339:19]
  ; CALL Append
  ; apply Append (procedure)
  %t1053 = load {ptr, ptr}, ptr %value_s12395
  call void @sparrow__buffers__append_s3228682939(ptr %cookies_s12391, {ptr, ptr} %t1053)
  br label %L421

  ; -- ELSIF #2
  ; [sparrow-http-http_2.adb:340:16]
L451:
  %t1054 = load {ptr, ptr}, ptr %name_s12394
  %t1055 = getelementptr [14 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.1056 = insertvalue {ptr, ptr} undef, ptr %t1055, 0
  %fat.1057 = insertvalue {ptr, ptr} %fat.data.1056, ptr @.bnd15, 1
  %a.bounds.1058 = extractvalue {ptr, ptr} %t1054, 1
  %a1.first.addr.1059 = getelementptr inbounds i32, ptr %a.bounds.1058, i32 0
  %a1.first.1060 = load i32, ptr %a1.first.addr.1059
  %a1.last.addr.1061 = getelementptr inbounds i32, ptr %a.bounds.1058, i32 1
  %a1.last.1062 = load i32, ptr %a1.last.addr.1061
  %t1063 = sext i32 %a1.first.1060 to i64
  %t1064 = sext i32 %a1.last.1062 to i64
  %t1065 = sub i64 %t1064, %t1063
  %t1066 = add i64 %t1065, 1
  %t1067 = icmp sgt i64 %t1063, %t1064
  %t1068 = select i1 %t1067, i64 0, i64 %t1066
  %a.bounds.1069 = extractvalue {ptr, ptr} %fat.1057, 1
  %a1.first.addr.1070 = getelementptr inbounds i32, ptr %a.bounds.1069, i32 0
  %a1.first.1071 = load i32, ptr %a1.first.addr.1070
  %a1.last.addr.1072 = getelementptr inbounds i32, ptr %a.bounds.1069, i32 1
  %a1.last.1073 = load i32, ptr %a1.last.addr.1072
  %t1074 = sext i32 %a1.first.1071 to i64
  %t1075 = sext i32 %a1.last.1073 to i64
  %t1076 = sub i64 %t1075, %t1074
  %t1077 = add i64 %t1076, 1
  %t1078 = icmp sgt i64 %t1074, %t1075
  %t1079 = select i1 %t1078, i64 0, i64 %t1077
  %t1080 = icmp eq i64 %t1068, %t1079
  %a.data.1081 = extractvalue {ptr, ptr} %t1054, 0
  %a.data.1082 = extractvalue {ptr, ptr} %fat.1057, 0
  %t1083 = icmp eq i64 %t1068, 0
  %t1084 = icmp eq i64 %t1079, 0
  %t1085 = and i1 %t1083, %t1084
  store i1 %t1080, ptr %t1086
  br i1 %t1080, label %L455, label %L456
L455:
  %t1087 = call i32 @memcmp (ptr %a.data.1081, ptr %a.data.1082, i64 %t1068)
  %t1088 = icmp eq i32 %t1087, 0
  store i1 %t1088, ptr %t1086
  br label %L456
L456:
  %t1089 = load i1, ptr %t1086
  %t1090 = or i1 %t1085, %t1089
  %t1091 = zext i1 %t1090 to i8
  %t1092 = icmp ne i8 %t1091, 0
  br i1 %t1092, label %L457, label %L458  ; ELSIF cond
L457:
  ; [sparrow-http-http_2.adb:341:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:342:22]
  ; VAR Length : i64
  %t1093 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t1094 = sext i32 %t1093 to i64
  store i64 %t1094, ptr %length_s12398
  ; [sparrow-http-http_2.adb:344:22]
  ; IF statement
  ; -- evaluate condition
  %t1096 = load {ptr, ptr}, ptr %value_s12395
  %a.bounds.1097 = extractvalue {ptr, ptr} %t1096, 1
  %a1.first.addr.1098 = getelementptr inbounds i32, ptr %a.bounds.1097, i32 0
  %a1.first.1099 = load i32, ptr %a1.first.addr.1098
  %a1.last.addr.1100 = getelementptr inbounds i32, ptr %a.bounds.1097, i32 1
  %a1.last.1101 = load i32, ptr %a1.last.addr.1100
  %t1102 = sext i32 %a1.first.1099 to i64
  %t1103 = sext i32 %a1.last.1101 to i64
  %t1104 = sub i64 %t1103, %t1102
  %t1105 = add i64 %t1104, 1
  %t1106 = icmp sgt i64 %t1102, %t1103
  %t1107 = select i1 %t1106, i64 0, i64 %t1105
  %t1108 = add i32 0, 0
  %t1110 = sext i32 %t1108 to i64
  %t1109 = icmp eq i64 %t1107, %t1110
  %t1111 = zext i1 %t1109 to i8
  %t1112 = icmp ne i8 %t1111, 0
  br label %Lorelse_check462
Lorelse_check462:
  br i1 %t1112, label %Lorelse_done461, label %Lorelse_right460
Lorelse_right460:
  %t1114 = load {ptr, ptr}, ptr %value_s12395
  %a.bounds.1115 = extractvalue {ptr, ptr} %t1114, 1
  %a1.first.addr.1116 = getelementptr inbounds i32, ptr %a.bounds.1115, i32 0
  %a1.first.1117 = load i32, ptr %a1.first.addr.1116
  %a1.last.addr.1118 = getelementptr inbounds i32, ptr %a.bounds.1115, i32 1
  %a1.last.1119 = load i32, ptr %a1.last.addr.1118
  %t1120 = sext i32 %a1.first.1117 to i64
  %t1121 = sext i32 %a1.last.1119 to i64
  %t1122 = sub i64 %t1121, %t1120
  %t1123 = add i64 %t1122, 1
  %t1124 = icmp sgt i64 %t1120, %t1121
  %t1125 = select i1 %t1124, i64 0, i64 %t1123
  %t1126 = add i32 0, 18
  %t1128 = sext i32 %t1126 to i64
  %t1127 = icmp sgt i64 %t1125, %t1128
  %t1129 = zext i1 %t1127 to i8
  %t1130 = icmp ne i8 %t1129, 0
  br label %Lorelse_merge463
Lorelse_merge463:
  br label %Lorelse_done461
Lorelse_done461:
  %t1131 = phi i1 [ true, %Lorelse_check462 ], [ %t1130, %Lorelse_merge463 ]
  %t1132 = zext i1 %t1131 to i8
  %t1133 = icmp ne i8 %t1132, 0
  br label %Lorelse_check466
Lorelse_check466:
  br i1 %t1133, label %Lorelse_done465, label %Lorelse_right464
Lorelse_right464:
  ; [sparrow-http-http_2.adb:345:37]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t1135
  ; [sparrow-http-http_2.adb:345:37]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t1137 = load {ptr, ptr}, ptr %value_s12395
  %a.data.1138 = extractvalue {ptr, ptr} %t1137, 0
  %a.bounds.1139 = extractvalue {ptr, ptr} %t1137, 1
  %a1.first.addr.1140 = getelementptr inbounds i32, ptr %a.bounds.1139, i32 0
  %a1.first.1141 = load i32, ptr %a1.first.addr.1140
  %a1.last.addr.1142 = getelementptr inbounds i32, ptr %a.bounds.1139, i32 1
  %a1.last.1143 = load i32, ptr %a1.last.addr.1142
  %t1144 = sext i32 %a1.first.1141 to i64
  %t1145 = sext i32 %a1.last.1143 to i64
  %t1146 = sub i64 %t1145, %t1144
  %t1147 = add i64 %t1146, 1
  %t1148 = icmp sgt i64 %t1144, %t1145
  %t1149 = select i1 %t1148, i64 0, i64 %t1147
  %Symbol.last.1150 = sub i64 %t1149, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none.1152 = icmp sle i64 %t1149, 0
  br i1 %Symbol.none.1152, label %L472, label %L469, !prof !5  ; -> loop.exit / loop.init
L469:
  store i64 0, ptr %t1136
  %iteration.mark.1153 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L470
L470:
  %t1154 = load i64, ptr %t1136
  %a.elt.addr.1155 = getelementptr inbounds i8, ptr %a.data.1138, i64 %t1154  ; &A (I)
  store ptr %a.elt.addr.1155, ptr %symbol__component_s12577  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t1157 = load ptr, ptr %symbol__component_s12577  ; renamed address
  %t1156 = load i8, ptr %t1157
  %t1158 = add i8 0, 48
  %t1159 = add i8 0, 57
  %t1160 = zext i8 %t1156 to i32
  %t1161 = zext i8 %t1158 to i32
  %t1162 = zext i8 %t1159 to i32
  %t1163 = icmp sge i32 %t1160, %t1161
  %t1164 = icmp sle i32 %t1160, %t1162
  %t1165 = and i1 %t1163, %t1164
  %t1166 = zext i1 %t1165 to i8
  %t1167 = icmp ne i8 %t1166, 0
  br i1 %t1167, label %L473, label %L474  ; the predicate decides / the domain goes on
L474:
  br label %L468
L473:
  br label %L471
L471:
  %t1168 = icmp eq i64 %t1154, %Symbol.last.1150
  br i1 %t1168, label %L472, label %L475  ; -> loop.exit / loop.inc
L475:
  %t1169 = add nsw i64 %t1154, 1
  store i64 %t1169, ptr %t1136
  br label %L470
L472:
  br label %L467
  ; -- the predicate decided the value before the domain ran out
L468:
  store i8 0, ptr %t1135
  br label %L467
L467:
  %t1170 = load i8, ptr %t1135
  %t1172 = icmp ne i8 %t1170, 0
  %t1173 = xor i1 %t1172, 1
  %t1171 = zext i1 %t1173 to i8
  %t1174 = icmp ne i8 %t1171, 0
  br label %Lorelse_merge476
Lorelse_merge476:
  br label %Lorelse_done465
Lorelse_done465:
  %t1175 = phi i1 [ true, %Lorelse_check466 ], [ %t1174, %Lorelse_merge476 ]
  %t1176 = zext i1 %t1175 to i8
  %t1177 = icmp ne i8 %t1176, 0
  br label %Lorelse_check479
Lorelse_check479:
  br i1 %t1177, label %Lorelse_done478, label %Lorelse_right477
Lorelse_right477:
  %t1178 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1179 = getelementptr i8, ptr %t1178, i64 52  ; field
  %t1180 = load i64, ptr %t1179  ; .Declared_Length
  %t1181 = add i32 0, 0
  %t1183 = sext i32 %t1181 to i64
  %t1182 = icmp sge i64 %t1180, %t1183
  %t1184 = zext i1 %t1182 to i8
  %t1185 = icmp ne i8 %t1184, 0
  br label %Lorelse_merge480
Lorelse_merge480:
  br label %Lorelse_done478
Lorelse_done478:
  %t1186 = phi i1 [ true, %Lorelse_check479 ], [ %t1185, %Lorelse_merge480 ]
  %t1187 = zext i1 %t1186 to i8
  %t1188 = icmp ne i8 %t1187, 0
  br i1 %t1188, label %L481, label %L482  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L481:
  ; [sparrow-http-http_2.adb:348:25]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:349:25]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:350:25]
  ; RETURN from Build_Head
  %ss.mark.held.1191 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1191)  ; leaving every secondary stack master
  ret void
L482:
  br label %L459
  ; -- END IF
L459:
  ; [sparrow-http-http_2.adb:352:22]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t1193 = load {ptr, ptr}, ptr %value_s12395
  %a.data.1194 = extractvalue {ptr, ptr} %t1193, 0
  %a.bounds.1195 = extractvalue {ptr, ptr} %t1193, 1
  %a1.first.addr.1196 = getelementptr inbounds i32, ptr %a.bounds.1195, i32 0
  %a1.first.1197 = load i32, ptr %a1.first.addr.1196
  %a1.last.addr.1198 = getelementptr inbounds i32, ptr %a.bounds.1195, i32 1
  %a1.last.1199 = load i32, ptr %a1.last.addr.1198
  %t1200 = sext i32 %a1.first.1197 to i64
  %t1201 = sext i32 %a1.last.1199 to i64
  %t1202 = sub i64 %t1201, %t1200
  %t1203 = add i64 %t1202, 1
  %t1204 = icmp sgt i64 %t1200, %t1201
  %t1205 = select i1 %t1204, i64 0, i64 %t1203
  %Symbol.last.1206 = sub i64 %t1205, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none.1208 = icmp sle i64 %t1205, 0
  br i1 %Symbol.none.1208, label %L486, label %L483, !prof !5  ; -> loop.exit / loop.init
L483:
  store i64 0, ptr %t1192
  %iteration.mark.1209 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L484
L484:
  %t1210 = load i64, ptr %t1192
  %a.elt.addr.1211 = getelementptr inbounds i8, ptr %a.data.1194, i64 %t1210  ; &A (I)
  store ptr %a.elt.addr.1211, ptr %symbol__component_s12401  ; the component this iteration names
  ; [sparrow-http-http_2.adb:353:25]
  ; ASSIGN Length :=
  %t1212 = load i64, ptr %length_s12398
  %t1213 = add i32 0, 10
  %t1215 = sext i32 %t1213 to i64
  %t1216 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t1212, i64 %t1215)
  %t1217 = extractvalue {i64, i1} %t1216, 0
  %t1218 = extractvalue {i64, i1} %t1216, 1
  br i1 %t1218, label %L487, label %L488, !prof !0
L487:
  br label %L300  ; arithmetic overflow
L488:
  ; apply Long (type conversion)
  %t1221 = load ptr, ptr %symbol__component_s12401  ; renamed address
  %t1220 = load i8, ptr %t1221
  %t1222 = zext i8 %t1220 to i32
  %t1224 = add i8 0, 48
  %t1225 = zext i8 %t1224 to i32
  %t1227 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1222, i32 %t1225)
  %t1228 = extractvalue {i32, i1} %t1227, 0
  %t1229 = extractvalue {i32, i1} %t1227, 1
  br i1 %t1229, label %L489, label %L490, !prof !0
L489:
  br label %L300  ; arithmetic overflow
L490:
  %t1230 = sext i32 %t1228 to i64
  %t1232 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t1217, i64 %t1230)
  %t1233 = extractvalue {i64, i1} %t1232, 0
  %t1234 = extractvalue {i64, i1} %t1232, 1
  br i1 %t1234, label %L491, label %L492, !prof !0
L491:
  br label %L300  ; arithmetic overflow
L492:
  store i64 %t1233, ptr %length_s12398  ; assignment
  ; [sparrow-http-http_2.adb:354:25]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t1236 = load i64, ptr %length_s12398
  %t1237 = add i32 0, 10
  %t1238 = add i32 0, 17
  %t1240 = sext i32 %t1237 to i64
  %t1241 = sext i32 %t1238 to i64
  %t1242 = call i64 @__ada_integer_pow(i64 %t1240, i64 %t1241)
  %t1243 = icmp sge i64 %t1236, %t1242
  %t1244 = zext i1 %t1243 to i8
  %t1245 = icmp ne i8 %t1244, 0
  br i1 %t1245, label %L486, label %L493
L493:
  br label %L485
L485:
  %t1246 = icmp eq i64 %t1210, %Symbol.last.1206
  br i1 %t1246, label %L486, label %L494  ; -> loop.exit / loop.inc
L494:
  %t1247 = add nsw i64 %t1210, 1
  store i64 %t1247, ptr %t1192
  br label %L484
L486:
  ; [sparrow-http-http_2.adb:356:22]
  ; ASSIGN .Declared_Length :=
  %t1248 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1249 = getelementptr i8, ptr %t1248, i64 52  ; field
  %t1250 = load i64, ptr %length_s12398
  %t1253 = sext i32 -1 to i64
  %t1254 = icmp sge i64 %t1250, %t1253
  %t1255 = icmp sle i64 %t1250, 1000000000000000000
  %t1256 = and i1 %t1254, %t1255
  br i1 %t1256, label %L496, label %L495, !prof !1
L495:
  br label %L300  ; bound check
L496:
  store i64 %t1250, ptr %t1249  ; assignment
  ; [sparrow-http-http_2.adb:358:19]
  ; ASSIGN Line_Count :=
  %t1257 = load i32, ptr %line_count_s12392, !range !8
  %t1258 = add i32 0, 1
  %t1260 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1257, i32 %t1258)
  %t1261 = extractvalue {i32, i1} %t1260, 0
  %t1262 = extractvalue {i32, i1} %t1260, 1
  br i1 %t1262, label %L497, label %L498, !prof !0
L497:
  br label %L300  ; arithmetic overflow
L498:
  %t1266 = icmp sge i32 %t1261, 0
  %t1267 = icmp sle i32 %t1261, 2147483647
  %t1268 = and i1 %t1266, %t1267
  br i1 %t1268, label %L500, label %L499, !prof !1
L499:
  br label %L300  ; bound check
L500:
  store i32 %t1261, ptr %line_count_s12392  ; assignment
  ; [sparrow-http-http_2.adb:359:19]
  ; CALL Append
  ; apply Append (procedure)
  %t1270 = load {ptr, ptr}, ptr %name_s12394
  %t1271 = getelementptr [2 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.1272 = insertvalue {ptr, ptr} undef, ptr %t1271, 0
  %fat.1273 = insertvalue {ptr, ptr} %fat.data.1272, ptr @.bnd16, 1
  %t1274 = load {ptr, ptr}, ptr %value_s12395
  %t1275 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  %a.bounds.1276 = extractvalue {ptr, ptr} %t1270, 1
  %a1.first.addr.1277 = getelementptr inbounds i32, ptr %a.bounds.1276, i32 0
  %a1.first.1278 = load i32, ptr %a1.first.addr.1277
  %a1.last.addr.1279 = getelementptr inbounds i32, ptr %a.bounds.1276, i32 1
  %a1.last.1280 = load i32, ptr %a1.last.addr.1279
  %a.data.1281 = extractvalue {ptr, ptr} %t1270, 0
  %a.bounds.1282 = extractvalue {ptr, ptr} %fat.1273, 1
  %a1.first.addr.1283 = getelementptr inbounds i32, ptr %a.bounds.1282, i32 0
  %a1.first.1284 = load i32, ptr %a1.first.addr.1283
  %a1.last.addr.1285 = getelementptr inbounds i32, ptr %a.bounds.1282, i32 1
  %a1.last.1286 = load i32, ptr %a1.last.addr.1285
  %a.data.1287 = extractvalue {ptr, ptr} %fat.1273, 0
  %a.bounds.1288 = extractvalue {ptr, ptr} %t1274, 1
  %a1.first.addr.1289 = getelementptr inbounds i32, ptr %a.bounds.1288, i32 0
  %a1.first.1290 = load i32, ptr %a1.first.addr.1289
  %a1.last.addr.1291 = getelementptr inbounds i32, ptr %a.bounds.1288, i32 1
  %a1.last.1292 = load i32, ptr %a1.last.addr.1291
  %a.data.1293 = extractvalue {ptr, ptr} %t1274, 0
  %a.bounds.1294 = extractvalue {ptr, ptr} %t1275, 1
  %a1.first.addr.1295 = getelementptr inbounds i32, ptr %a.bounds.1294, i32 0
  %a1.first.1296 = load i32, ptr %a1.first.addr.1295
  %a1.last.addr.1297 = getelementptr inbounds i32, ptr %a.bounds.1294, i32 1
  %a1.last.1298 = load i32, ptr %a1.last.addr.1297
  %a.data.1299 = extractvalue {ptr, ptr} %t1275, 0
  %t1300 = sext i32 %a1.first.1278 to i64
  %t1301 = sext i32 %a1.last.1280 to i64
  %t1302 = sub i64 %t1301, %t1300
  %t1303 = add i64 %t1302, 1
  %t1304 = icmp sgt i64 %t1300, %t1301
  %t1305 = select i1 %t1304, i64 0, i64 %t1303
  %t1306 = sext i32 %a1.first.1284 to i64
  %t1307 = sext i32 %a1.last.1286 to i64
  %t1308 = sub i64 %t1307, %t1306
  %t1309 = add i64 %t1308, 1
  %t1310 = icmp sgt i64 %t1306, %t1307
  %t1311 = select i1 %t1310, i64 0, i64 %t1309
  %t1312 = add i64 %t1305, %t1311
  %t1313 = sext i32 %a1.first.1290 to i64
  %t1314 = sext i32 %a1.last.1292 to i64
  %t1315 = sub i64 %t1314, %t1313
  %t1316 = add i64 %t1315, 1
  %t1317 = icmp sgt i64 %t1313, %t1314
  %t1318 = select i1 %t1317, i64 0, i64 %t1316
  %t1319 = add i64 %t1312, %t1318
  %t1320 = sext i32 %a1.first.1296 to i64
  %t1321 = sext i32 %a1.last.1298 to i64
  %t1322 = sub i64 %t1321, %t1320
  %t1323 = add i64 %t1322, 1
  %t1324 = icmp sgt i64 %t1320, %t1321
  %t1325 = select i1 %t1324, i64 0, i64 %t1323
  %t1326 = add i64 %t1319, %t1325
  %t1327 = icmp eq i64 %t1305, 0
  %t1328 = select i1 %t1327, i32 %a1.first.1284, i32 %a1.first.1278  ; result low (null-left → right's low)
  %t1329 = icmp eq i64 %t1312, 0
  %t1330 = select i1 %t1329, i32 %a1.first.1290, i32 %t1328  ; result low (null-left → right's low)
  %t1331 = icmp eq i64 %t1319, 0
  %t1332 = select i1 %t1331, i32 %a1.first.1296, i32 %t1330  ; result low (null-left → right's low)
  %t1333 = sext i32 %t1332 to i64
  %t1334 = add i64 %t1333, %t1326
  %t1335 = sub i64 %t1334, 1  ; low + total_len - 1
  %t1336 = sext i32 %a1.last.1298 to i64
  %t1337 = select i1 %t1331, i64 %t1336, i64 %t1335  ; result high (null-left → right's high)
  %t1338 = icmp ne i64 %t1326, 0
  %t1340 = sext i32 2147483647 to i64
  %t1341 = icmp sgt i64 %t1337, %t1340
  %t1342 = and i1 %t1341, %t1338  ; upper-bound check (non-null result)
  br i1 %t1342, label %L501, label %L502, !prof !0
L501:
  br label %L300  ; catenation result upper bound exceeds index subtype
L502:
  %a.block.bytes = add i64 %t1326, 8  ; bounds and elements together
  %a.bounds.1344 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.1345 = getelementptr i8, ptr %a.bounds.1344, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1345, ptr %a.data.1281, i64 %t1305, i1 false)
  %t1346 = getelementptr i8, ptr %a.data.1345, i64 %t1305
  call void @llvm.memcpy.p0.p0.i64(ptr %t1346, ptr %a.data.1287, i64 %t1311, i1 false)
  %t1347 = add i64 %t1305, %t1311  ; past operand 2
  %t1348 = getelementptr i8, ptr %a.data.1345, i64 %t1347
  call void @llvm.memcpy.p0.p0.i64(ptr %t1348, ptr %a.data.1293, i64 %t1318, i1 false)
  %t1349 = add i64 %t1347, %t1318  ; past operand 3
  %t1350 = getelementptr i8, ptr %a.data.1345, i64 %t1349
  call void @llvm.memcpy.p0.p0.i64(ptr %t1350, ptr %a.data.1299, i64 %t1325, i1 false)
  %t1351 = trunc i64 %t1337 to i32
  %a1.first.addr.1352 = getelementptr inbounds i32, ptr %a.bounds.1344, i32 0
  store i32 %t1332, ptr %a1.first.addr.1352
  %a1.last.addr.1353 = getelementptr inbounds i32, ptr %a.bounds.1344, i32 1
  store i32 %t1351, ptr %a1.last.addr.1353
  %fat.data.1354 = insertvalue {ptr, ptr} undef, ptr %a.data.1345, 0
  %fat.1355 = insertvalue {ptr, ptr} %fat.data.1354, ptr %a.bounds.1344, 1
  call void @sparrow__buffers__append_s3228682939(ptr %lines_s12390, {ptr, ptr} %fat.1355)
  br label %L421
L458:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:361:19]
  ; ASSIGN Line_Count :=
  %t1356 = load i32, ptr %line_count_s12392, !range !8
  %t1357 = add i32 0, 1
  %t1359 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1356, i32 %t1357)
  %t1360 = extractvalue {i32, i1} %t1359, 0
  %t1361 = extractvalue {i32, i1} %t1359, 1
  br i1 %t1361, label %L503, label %L504, !prof !0
L503:
  br label %L300  ; arithmetic overflow
L504:
  %t1365 = icmp sge i32 %t1360, 0
  %t1366 = icmp sle i32 %t1360, 2147483647
  %t1367 = and i1 %t1365, %t1366
  br i1 %t1367, label %L506, label %L505, !prof !1
L505:
  br label %L300  ; bound check
L506:
  store i32 %t1360, ptr %line_count_s12392  ; assignment
  ; [sparrow-http-http_2.adb:362:19]
  ; CALL Append
  ; apply Append (procedure)
  %t1369 = load {ptr, ptr}, ptr %name_s12394
  %t1370 = getelementptr [2 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.1371 = insertvalue {ptr, ptr} undef, ptr %t1370, 0
  %fat.1372 = insertvalue {ptr, ptr} %fat.data.1371, ptr @.bnd17, 1
  %t1373 = load {ptr, ptr}, ptr %value_s12395
  %t1374 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  %a.bounds.1375 = extractvalue {ptr, ptr} %t1369, 1
  %a1.first.addr.1376 = getelementptr inbounds i32, ptr %a.bounds.1375, i32 0
  %a1.first.1377 = load i32, ptr %a1.first.addr.1376
  %a1.last.addr.1378 = getelementptr inbounds i32, ptr %a.bounds.1375, i32 1
  %a1.last.1379 = load i32, ptr %a1.last.addr.1378
  %a.data.1380 = extractvalue {ptr, ptr} %t1369, 0
  %a.bounds.1381 = extractvalue {ptr, ptr} %fat.1372, 1
  %a1.first.addr.1382 = getelementptr inbounds i32, ptr %a.bounds.1381, i32 0
  %a1.first.1383 = load i32, ptr %a1.first.addr.1382
  %a1.last.addr.1384 = getelementptr inbounds i32, ptr %a.bounds.1381, i32 1
  %a1.last.1385 = load i32, ptr %a1.last.addr.1384
  %a.data.1386 = extractvalue {ptr, ptr} %fat.1372, 0
  %a.bounds.1387 = extractvalue {ptr, ptr} %t1373, 1
  %a1.first.addr.1388 = getelementptr inbounds i32, ptr %a.bounds.1387, i32 0
  %a1.first.1389 = load i32, ptr %a1.first.addr.1388
  %a1.last.addr.1390 = getelementptr inbounds i32, ptr %a.bounds.1387, i32 1
  %a1.last.1391 = load i32, ptr %a1.last.addr.1390
  %a.data.1392 = extractvalue {ptr, ptr} %t1373, 0
  %a.bounds.1393 = extractvalue {ptr, ptr} %t1374, 1
  %a1.first.addr.1394 = getelementptr inbounds i32, ptr %a.bounds.1393, i32 0
  %a1.first.1395 = load i32, ptr %a1.first.addr.1394
  %a1.last.addr.1396 = getelementptr inbounds i32, ptr %a.bounds.1393, i32 1
  %a1.last.1397 = load i32, ptr %a1.last.addr.1396
  %a.data.1398 = extractvalue {ptr, ptr} %t1374, 0
  %t1399 = sext i32 %a1.first.1377 to i64
  %t1400 = sext i32 %a1.last.1379 to i64
  %t1401 = sub i64 %t1400, %t1399
  %t1402 = add i64 %t1401, 1
  %t1403 = icmp sgt i64 %t1399, %t1400
  %t1404 = select i1 %t1403, i64 0, i64 %t1402
  %t1405 = sext i32 %a1.first.1383 to i64
  %t1406 = sext i32 %a1.last.1385 to i64
  %t1407 = sub i64 %t1406, %t1405
  %t1408 = add i64 %t1407, 1
  %t1409 = icmp sgt i64 %t1405, %t1406
  %t1410 = select i1 %t1409, i64 0, i64 %t1408
  %t1411 = add i64 %t1404, %t1410
  %t1412 = sext i32 %a1.first.1389 to i64
  %t1413 = sext i32 %a1.last.1391 to i64
  %t1414 = sub i64 %t1413, %t1412
  %t1415 = add i64 %t1414, 1
  %t1416 = icmp sgt i64 %t1412, %t1413
  %t1417 = select i1 %t1416, i64 0, i64 %t1415
  %t1418 = add i64 %t1411, %t1417
  %t1419 = sext i32 %a1.first.1395 to i64
  %t1420 = sext i32 %a1.last.1397 to i64
  %t1421 = sub i64 %t1420, %t1419
  %t1422 = add i64 %t1421, 1
  %t1423 = icmp sgt i64 %t1419, %t1420
  %t1424 = select i1 %t1423, i64 0, i64 %t1422
  %t1425 = add i64 %t1418, %t1424
  %t1426 = icmp eq i64 %t1404, 0
  %t1427 = select i1 %t1426, i32 %a1.first.1383, i32 %a1.first.1377  ; result low (null-left → right's low)
  %t1428 = icmp eq i64 %t1411, 0
  %t1429 = select i1 %t1428, i32 %a1.first.1389, i32 %t1427  ; result low (null-left → right's low)
  %t1430 = icmp eq i64 %t1418, 0
  %t1431 = select i1 %t1430, i32 %a1.first.1395, i32 %t1429  ; result low (null-left → right's low)
  %t1432 = sext i32 %t1431 to i64
  %t1433 = add i64 %t1432, %t1425
  %t1434 = sub i64 %t1433, 1  ; low + total_len - 1
  %t1435 = sext i32 %a1.last.1397 to i64
  %t1436 = select i1 %t1430, i64 %t1435, i64 %t1434  ; result high (null-left → right's high)
  %t1437 = icmp ne i64 %t1425, 0
  %t1439 = sext i32 2147483647 to i64
  %t1440 = icmp sgt i64 %t1436, %t1439
  %t1441 = and i1 %t1440, %t1437  ; upper-bound check (non-null result)
  br i1 %t1441, label %L507, label %L508, !prof !0
L507:
  br label %L300  ; catenation result upper bound exceeds index subtype
L508:
  %a.block.bytes.1442 = add i64 %t1425, 8  ; bounds and elements together
  %a.bounds.1443 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1442)
  %a.data.1444 = getelementptr i8, ptr %a.bounds.1443, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1444, ptr %a.data.1380, i64 %t1404, i1 false)
  %t1445 = getelementptr i8, ptr %a.data.1444, i64 %t1404
  call void @llvm.memcpy.p0.p0.i64(ptr %t1445, ptr %a.data.1386, i64 %t1410, i1 false)
  %t1446 = add i64 %t1404, %t1410  ; past operand 2
  %t1447 = getelementptr i8, ptr %a.data.1444, i64 %t1446
  call void @llvm.memcpy.p0.p0.i64(ptr %t1447, ptr %a.data.1392, i64 %t1417, i1 false)
  %t1448 = add i64 %t1446, %t1417  ; past operand 3
  %t1449 = getelementptr i8, ptr %a.data.1444, i64 %t1448
  call void @llvm.memcpy.p0.p0.i64(ptr %t1449, ptr %a.data.1398, i64 %t1424, i1 false)
  %t1450 = trunc i64 %t1436 to i32
  %a1.first.addr.1451 = getelementptr inbounds i32, ptr %a.bounds.1443, i32 0
  store i32 %t1431, ptr %a1.first.addr.1451
  %a1.last.addr.1452 = getelementptr inbounds i32, ptr %a.bounds.1443, i32 1
  store i32 %t1450, ptr %a1.last.addr.1452
  %fat.data.1453 = insertvalue {ptr, ptr} undef, ptr %a.data.1444, 0
  %fat.1454 = insertvalue {ptr, ptr} %fat.data.1453, ptr %a.bounds.1443, 1
  call void @sparrow__buffers__append_s3228682939(ptr %lines_s12390, {ptr, ptr} %fat.1454)
  br label %L421
  ; -- END IF
L421:
  br label %L330
  ; -- END IF
L330:
  %ss.mark.held.1455 = load { ptr, i64, i64 }, ptr %ss.mark.62
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1455)  ; secondary stack master left
  %ss.mark.held.1456 = load { ptr, i64, i64 }, ptr %ss.mark.60
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1456)  ; secondary stack master left
  br label %L305
L305:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Index.at.last = icmp eq i32 %t59, %t56
  br i1 %Index.at.last, label %L306, label %L509  ; -> loop.exit / loop.inc
L509:
  %t1458 = add nsw i32 %t59, 1
  store i32 %t1458, ptr %index_s12393
  br label %L304
L306:
  ; [sparrow-http-http_2.adb:368:7]
  ; IF statement
  ; -- evaluate condition
  %t1459 = load i8, ptr %has_method_s12384, !range !10
  %t1460 = icmp ne i8 %t1459, 0
  br label %Landthen_check513
Landthen_check513:
  br i1 %t1460, label %Landthen_right511, label %Landthen_done512
Landthen_right511:
  %t1461 = load i8, ptr %has_scheme_s12385, !range !10
  %t1462 = icmp ne i8 %t1461, 0
  br label %Landthen_merge514
Landthen_merge514:
  br label %Landthen_done512
Landthen_done512:
  %t1463 = phi i1 [ false, %Landthen_check513 ], [ %t1462, %Landthen_merge514 ]
  %t1464 = zext i1 %t1463 to i8
  %t1465 = icmp ne i8 %t1464, 0
  br label %Landthen_check517
Landthen_check517:
  br i1 %t1465, label %Landthen_right515, label %Landthen_done516
Landthen_right515:
  %t1466 = load i8, ptr %has_path_s12386, !range !10
  %t1467 = icmp ne i8 %t1466, 0
  br label %Landthen_merge518
Landthen_merge518:
  br label %Landthen_done516
Landthen_done516:
  %t1468 = phi i1 [ false, %Landthen_check517 ], [ %t1467, %Landthen_merge518 ]
  %t1469 = zext i1 %t1468 to i8
  %t1471 = icmp ne i8 %t1469, 0
  %t1472 = xor i1 %t1471, 1
  %t1470 = zext i1 %t1472 to i8
  %t1473 = icmp ne i8 %t1470, 0
  br i1 %t1473, label %L519, label %L520  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L519:
  ; [sparrow-http-http_2.adb:369:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:370:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:371:10]
  ; RETURN from Build_Head
  %ss.mark.held.1476 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1476)  ; leaving every secondary stack master
  ret void
L520:
  br label %L510
  ; -- END IF
L510:
  ; [sparrow-http-http_2.adb:373:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12374  ; assignment
  ; [sparrow-http-http_2.adb:375:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t1479 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1480 = getelementptr i8, ptr %t1479, i64 10  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t1480)
  ; [sparrow-http-http_2.adb:376:7]
  ; CALL Append
  ; apply Append (procedure)
  %t1481 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1482 = getelementptr i8, ptr %t1481, i64 10  ; field
  ; apply Text (symbol)
  %t1483 = load {ptr, ptr}, ptr %text_s12371
  %a.data.1484 = extractvalue {ptr, ptr} %t1483, 0
  %a.bounds.1485 = extractvalue {ptr, ptr} %t1483, 1
  %a1.first.addr.1486 = getelementptr inbounds i32, ptr %a.bounds.1485, i32 0
  %a1.first.1487 = load i32, ptr %a1.first.addr.1486
  %a1.last.addr.1488 = getelementptr inbounds i32, ptr %a.bounds.1485, i32 1
  %a1.last.1489 = load i32, ptr %a1.last.addr.1488
  %t1490 = load i32, ptr %method_first_s12378, !range !7
  %t1491 = load i32, ptr %method_last_s12379, !range !8
  %t1492 = icmp slt i32 %t1490, %a1.first.1487
  %t1493 = icmp sgt i32 %t1490, %a1.last.1489
  %t1494 = or i1 %t1492, %t1493
  %t1495 = icmp slt i32 %t1491, %a1.first.1487
  %t1496 = or i1 %t1494, %t1495
  %t1497 = icmp sgt i32 %t1491, %a1.last.1489
  %t1498 = or i1 %t1496, %t1497
  %t1499 = icmp sle i32 %t1490, %t1491
  %t1500 = and i1 %t1498, %t1499
  br i1 %t1500, label %L521, label %L522, !prof !0
L521:
  br label %L300  ; slice bound outside array
L522:
  %t1501 = sub i32 %t1490, %a1.first.1487
  %slice.data.1502 = getelementptr inbounds [1 x i8], ptr %a.data.1484, i32 %t1501  ; &A (slice'FIRST)
  %a1.first.addr.1504 = getelementptr inbounds i32, ptr %a.bounds.slot.1503, i32 0
  store i32 %t1490, ptr %a1.first.addr.1504
  %a1.last.addr.1505 = getelementptr inbounds i32, ptr %a.bounds.slot.1503, i32 1
  store i32 %t1491, ptr %a1.last.addr.1505
  %fat.data.1506 = insertvalue {ptr, ptr} undef, ptr %slice.data.1502, 0
  %fat.1507 = insertvalue {ptr, ptr} %fat.data.1506, ptr %a.bounds.slot.1503, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1482, {ptr, ptr} %fat.1507)
  ; [sparrow-http-http_2.adb:377:7]
  ; CALL Append
  ; apply Append (procedure)
  %t1508 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1509 = getelementptr i8, ptr %t1508, i64 10  ; field
  %t1510 = add i8 0, 32
  %t1513 = zext i8 %t1510 to i32
  %t1514 = icmp sge i32 %t1513, 0
  %t1515 = icmp sle i32 %t1513, 255
  %t1516 = and i1 %t1514, %t1515
  br i1 %t1516, label %L524, label %L523, !prof !1
L523:
  br label %L300  ; bound check
L524:
  call void @sparrow__buffers__append_s2228589080(ptr %t1509, i8 %t1510)
  ; [sparrow-http-http_2.adb:378:7]
  ; CALL Append
  ; apply Append (procedure)
  %t1517 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1518 = getelementptr i8, ptr %t1517, i64 10  ; field
  ; apply Text (symbol)
  %t1519 = load {ptr, ptr}, ptr %text_s12371
  %a.data.1520 = extractvalue {ptr, ptr} %t1519, 0
  %a.bounds.1521 = extractvalue {ptr, ptr} %t1519, 1
  %a1.first.addr.1522 = getelementptr inbounds i32, ptr %a.bounds.1521, i32 0
  %a1.first.1523 = load i32, ptr %a1.first.addr.1522
  %a1.last.addr.1524 = getelementptr inbounds i32, ptr %a.bounds.1521, i32 1
  %a1.last.1525 = load i32, ptr %a1.last.addr.1524
  %t1526 = load i32, ptr %path_first_s12380, !range !7
  %t1527 = load i32, ptr %path_last_s12381, !range !8
  %t1528 = icmp slt i32 %t1526, %a1.first.1523
  %t1529 = icmp sgt i32 %t1526, %a1.last.1525
  %t1530 = or i1 %t1528, %t1529
  %t1531 = icmp slt i32 %t1527, %a1.first.1523
  %t1532 = or i1 %t1530, %t1531
  %t1533 = icmp sgt i32 %t1527, %a1.last.1525
  %t1534 = or i1 %t1532, %t1533
  %t1535 = icmp sle i32 %t1526, %t1527
  %t1536 = and i1 %t1534, %t1535
  br i1 %t1536, label %L525, label %L526, !prof !0
L525:
  br label %L300  ; slice bound outside array
L526:
  %t1537 = sub i32 %t1526, %a1.first.1523
  %slice.data.1538 = getelementptr inbounds [1 x i8], ptr %a.data.1520, i32 %t1537  ; &A (slice'FIRST)
  %a1.first.addr.1540 = getelementptr inbounds i32, ptr %a.bounds.slot.1539, i32 0
  store i32 %t1526, ptr %a1.first.addr.1540
  %a1.last.addr.1541 = getelementptr inbounds i32, ptr %a.bounds.slot.1539, i32 1
  store i32 %t1527, ptr %a1.last.addr.1541
  %fat.data.1542 = insertvalue {ptr, ptr} undef, ptr %slice.data.1538, 0
  %fat.1543 = insertvalue {ptr, ptr} %fat.data.1542, ptr %a.bounds.slot.1539, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1518, {ptr, ptr} %fat.1543)
  ; [sparrow-http-http_2.adb:379:7]
  ; CALL Append
  ; apply Append (procedure)
  %t1544 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1545 = getelementptr i8, ptr %t1544, i64 10  ; field
  %t1546 = getelementptr [9 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.1547 = insertvalue {ptr, ptr} undef, ptr %t1546, 0
  %fat.1548 = insertvalue {ptr, ptr} %fat.data.1547, ptr @.bnd18, 1
  %t1549 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  %a.bounds.1550 = extractvalue {ptr, ptr} %fat.1548, 1
  %a1.first.addr.1551 = getelementptr inbounds i32, ptr %a.bounds.1550, i32 0
  %a1.first.1552 = load i32, ptr %a1.first.addr.1551
  %a1.last.addr.1553 = getelementptr inbounds i32, ptr %a.bounds.1550, i32 1
  %a1.last.1554 = load i32, ptr %a1.last.addr.1553
  %a.data.1555 = extractvalue {ptr, ptr} %fat.1548, 0
  %a.bounds.1556 = extractvalue {ptr, ptr} %t1549, 1
  %a1.first.addr.1557 = getelementptr inbounds i32, ptr %a.bounds.1556, i32 0
  %a1.first.1558 = load i32, ptr %a1.first.addr.1557
  %a1.last.addr.1559 = getelementptr inbounds i32, ptr %a.bounds.1556, i32 1
  %a1.last.1560 = load i32, ptr %a1.last.addr.1559
  %a.data.1561 = extractvalue {ptr, ptr} %t1549, 0
  %t1562 = sext i32 %a1.first.1552 to i64
  %t1563 = sext i32 %a1.last.1554 to i64
  %t1564 = sub i64 %t1563, %t1562
  %t1565 = add i64 %t1564, 1
  %t1566 = icmp sgt i64 %t1562, %t1563
  %t1567 = select i1 %t1566, i64 0, i64 %t1565
  %t1568 = sext i32 %a1.first.1558 to i64
  %t1569 = sext i32 %a1.last.1560 to i64
  %t1570 = sub i64 %t1569, %t1568
  %t1571 = add i64 %t1570, 1
  %t1572 = icmp sgt i64 %t1568, %t1569
  %t1573 = select i1 %t1572, i64 0, i64 %t1571
  %t1574 = add i64 %t1567, %t1573
  %t1575 = icmp eq i64 %t1567, 0
  %t1576 = select i1 %t1575, i32 %a1.first.1558, i32 %a1.first.1552  ; result low (null-left → right's low)
  %t1577 = sext i32 %t1576 to i64
  %t1578 = add i64 %t1577, %t1574
  %t1579 = sub i64 %t1578, 1  ; low + total_len - 1
  %t1580 = sext i32 %a1.last.1560 to i64
  %t1581 = select i1 %t1575, i64 %t1580, i64 %t1579  ; result high (null-left → right's high)
  %t1582 = icmp ne i64 %t1574, 0
  %t1584 = sext i32 2147483647 to i64
  %t1585 = icmp sgt i64 %t1581, %t1584
  %t1586 = and i1 %t1585, %t1582  ; upper-bound check (non-null result)
  br i1 %t1586, label %L527, label %L528, !prof !0
L527:
  br label %L300  ; catenation result upper bound exceeds index subtype
L528:
  %a.block.bytes.1587 = add i64 %t1574, 8  ; bounds and elements together
  %a.bounds.1588 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1587)
  %a.data.1589 = getelementptr i8, ptr %a.bounds.1588, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1589, ptr %a.data.1555, i64 %t1567, i1 false)
  %t1590 = getelementptr i8, ptr %a.data.1589, i64 %t1567
  call void @llvm.memcpy.p0.p0.i64(ptr %t1590, ptr %a.data.1561, i64 %t1573, i1 false)
  %t1591 = trunc i64 %t1581 to i32
  %a1.first.addr.1592 = getelementptr inbounds i32, ptr %a.bounds.1588, i32 0
  store i32 %t1576, ptr %a1.first.addr.1592
  %a1.last.addr.1593 = getelementptr inbounds i32, ptr %a.bounds.1588, i32 1
  store i32 %t1591, ptr %a1.last.addr.1593
  %fat.data.1594 = insertvalue {ptr, ptr} undef, ptr %a.data.1589, 0
  %fat.1595 = insertvalue {ptr, ptr} %fat.data.1594, ptr %a.bounds.1588, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1545, {ptr, ptr} %fat.1595)
  ; [sparrow-http-http_2.adb:380:7]
  ; IF statement
  ; -- evaluate condition
  %t1596 = load i32, ptr %host_last_s12383, !range !8
  %t1597 = load i32, ptr %host_first_s12382, !range !7
  %t1598 = icmp sge i32 %t1596, %t1597
  %t1599 = zext i1 %t1598 to i8
  %t1600 = icmp ne i8 %t1599, 0
  br i1 %t1600, label %L530, label %L531  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L530:
  ; [sparrow-http-http_2.adb:381:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1601 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1602 = getelementptr i8, ptr %t1601, i64 10  ; field
  %t1603 = getelementptr [6 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.1604 = insertvalue {ptr, ptr} undef, ptr %t1603, 0
  %fat.1605 = insertvalue {ptr, ptr} %fat.data.1604, ptr @.bnd19, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1602, {ptr, ptr} %fat.1605)
  ; [sparrow-http-http_2.adb:382:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1606 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1607 = getelementptr i8, ptr %t1606, i64 10  ; field
  ; apply Text (symbol)
  %t1608 = load {ptr, ptr}, ptr %text_s12371
  %a.data.1609 = extractvalue {ptr, ptr} %t1608, 0
  %a.bounds.1610 = extractvalue {ptr, ptr} %t1608, 1
  %a1.first.addr.1611 = getelementptr inbounds i32, ptr %a.bounds.1610, i32 0
  %a1.first.1612 = load i32, ptr %a1.first.addr.1611
  %a1.last.addr.1613 = getelementptr inbounds i32, ptr %a.bounds.1610, i32 1
  %a1.last.1614 = load i32, ptr %a1.last.addr.1613
  %t1615 = load i32, ptr %host_first_s12382, !range !7
  %t1616 = load i32, ptr %host_last_s12383, !range !8
  %t1617 = icmp slt i32 %t1615, %a1.first.1612
  %t1618 = icmp sgt i32 %t1615, %a1.last.1614
  %t1619 = or i1 %t1617, %t1618
  %t1620 = icmp slt i32 %t1616, %a1.first.1612
  %t1621 = or i1 %t1619, %t1620
  %t1622 = icmp sgt i32 %t1616, %a1.last.1614
  %t1623 = or i1 %t1621, %t1622
  %t1624 = icmp sle i32 %t1615, %t1616
  %t1625 = and i1 %t1623, %t1624
  br i1 %t1625, label %L532, label %L533, !prof !0
L532:
  br label %L300  ; slice bound outside array
L533:
  %t1626 = sub i32 %t1615, %a1.first.1612
  %slice.data.1627 = getelementptr inbounds [1 x i8], ptr %a.data.1609, i32 %t1626  ; &A (slice'FIRST)
  %a1.first.addr.1629 = getelementptr inbounds i32, ptr %a.bounds.slot.1628, i32 0
  store i32 %t1615, ptr %a1.first.addr.1629
  %a1.last.addr.1630 = getelementptr inbounds i32, ptr %a.bounds.slot.1628, i32 1
  store i32 %t1616, ptr %a1.last.addr.1630
  %fat.data.1631 = insertvalue {ptr, ptr} undef, ptr %slice.data.1627, 0
  %fat.1632 = insertvalue {ptr, ptr} %fat.data.1631, ptr %a.bounds.slot.1628, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1607, {ptr, ptr} %fat.1632)
  ; [sparrow-http-http_2.adb:383:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1633 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1634 = getelementptr i8, ptr %t1633, i64 10  ; field
  %t1635 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %t1634, {ptr, ptr} %t1635)
  br label %L529
L531:
  br label %L529
  ; -- END IF
L529:
  ; [sparrow-http-http_2.adb:385:7]
  ; CALL Append
  ; apply Append (procedure)
  %t1636 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1637 = getelementptr i8, ptr %t1636, i64 10  ; field
  ; apply Content (function)
  %t1639 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %lines_s12390)
  call void @sparrow__buffers__append_s3228682939(ptr %t1637, {ptr, ptr} %t1639)
  ; [sparrow-http-http_2.adb:386:7]
  ; IF statement
  ; -- evaluate condition
  %t1641 = getelementptr i8, ptr %cookies_s12391, i64 16  ; field
  %t1642 = load i32, ptr %t1641  ; .Length
  %t1643 = add i32 0, 0
  %t1644 = icmp sgt i32 %t1642, %t1643
  %t1645 = zext i1 %t1644 to i8
  %t1646 = icmp ne i8 %t1645, 0
  br i1 %t1646, label %L535, label %L536  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L535:
  ; [sparrow-http-http_2.adb:387:10]
  ; ASSIGN Line_Count :=
  %t1647 = load i32, ptr %line_count_s12392, !range !8
  %t1648 = add i32 0, 1
  %t1650 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1647, i32 %t1648)
  %t1651 = extractvalue {i32, i1} %t1650, 0
  %t1652 = extractvalue {i32, i1} %t1650, 1
  br i1 %t1652, label %L537, label %L538, !prof !0
L537:
  br label %L300  ; arithmetic overflow
L538:
  %t1656 = icmp sge i32 %t1651, 0
  %t1657 = icmp sle i32 %t1651, 2147483647
  %t1658 = and i1 %t1656, %t1657
  br i1 %t1658, label %L540, label %L539, !prof !1
L539:
  br label %L300  ; bound check
L540:
  store i32 %t1651, ptr %line_count_s12392  ; assignment
  ; [sparrow-http-http_2.adb:388:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1659 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1660 = getelementptr i8, ptr %t1659, i64 10  ; field
  %t1661 = getelementptr [8 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.1662 = insertvalue {ptr, ptr} undef, ptr %t1661, 0
  %fat.1663 = insertvalue {ptr, ptr} %fat.data.1662, ptr @.bnd20, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t1660, {ptr, ptr} %fat.1663)
  ; [sparrow-http-http_2.adb:389:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1664 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1665 = getelementptr i8, ptr %t1664, i64 10  ; field
  ; apply Content (function)
  %t1667 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %cookies_s12391)
  call void @sparrow__buffers__append_s3228682939(ptr %t1665, {ptr, ptr} %t1667)
  ; [sparrow-http-http_2.adb:390:10]
  ; CALL Append
  ; apply Append (procedure)
  %t1668 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1669 = getelementptr i8, ptr %t1668, i64 10  ; field
  %t1670 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %t1669, {ptr, ptr} %t1670)
  br label %L534
L536:
  br label %L534
  ; -- END IF
L534:
  ; [sparrow-http-http_2.adb:392:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %lines_s12390)
  ; [sparrow-http-http_2.adb:393:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %cookies_s12391)
  ; [sparrow-http-http_2.adb:394:7]
  ; ASSIGN Too_Large :=
  %t1673 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1674 = getelementptr i8, ptr %t1673, i64 10  ; field
  %t1675 = getelementptr i8, ptr %t1674, i64 20  ; field
  %t1676 = load i8, ptr %t1675  ; .Overflowed
  %t1677 = icmp ne i8 %t1676, 0
  br label %Lorelse_check543
Lorelse_check543:
  br i1 %t1677, label %Lorelse_done542, label %Lorelse_right541
Lorelse_right541:
  %t1678 = load ptr, ptr %item__renamed_addr_s12376  ; renamed address
  %t1679 = getelementptr i8, ptr %t1678, i64 10  ; field
  %t1680 = getelementptr i8, ptr %t1679, i64 16  ; field
  %t1681 = load i32, ptr %t1680  ; .Length
  %t1683 = getelementptr i8, ptr %this_s12369, i64 0  ; field
  %t1684 = getelementptr i8, ptr %t1683, i64 0  ; field
  %t1685 = load i32, ptr %t1684  ; .Max_Head_Length
  %t1686 = icmp sgt i32 %t1681, %t1685
  %t1687 = zext i1 %t1686 to i8
  %t1688 = icmp ne i8 %t1687, 0
  br label %Lorelse_merge544
Lorelse_merge544:
  br label %Lorelse_done542
Lorelse_done542:
  %t1689 = phi i1 [ true, %Lorelse_check543 ], [ %t1688, %Lorelse_merge544 ]
  %t1690 = zext i1 %t1689 to i8
  %t1691 = icmp ne i8 %t1690, 0
  br label %Lorelse_check547
Lorelse_check547:
  br i1 %t1691, label %Lorelse_done546, label %Lorelse_right545
Lorelse_right545:
  %t1692 = load i32, ptr %line_count_s12392, !range !8
  %t1694 = icmp sge i32 %t1692, 64
  %t1695 = zext i1 %t1694 to i8
  %t1696 = icmp ne i8 %t1695, 0
  br label %Lorelse_merge548
Lorelse_merge548:
  br label %Lorelse_done546
Lorelse_done546:
  %t1697 = phi i1 [ true, %Lorelse_check547 ], [ %t1696, %Lorelse_merge548 ]
  %t1698 = zext i1 %t1697 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t1698, ptr %too_large_s12375  ; assignment
  %ss.mark.held.1700 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1700)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Finish_Block
  ; [sparrow-http-http_2.adb:399:4]
; ============================================================
define void @sparrow__http__http_2__finish_block_s2575740067(ptr nonnull noalias dereferenceable(20901) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %stream_s12406 = alloca i32
  %place_s12407 = alloca i32
  %room_s12408 = alloca i32
  %text_s12409 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %fields_s12410 = alloca [256 x [16 x i8]], align 4
  %t73 = alloca i64  ; element index
  %count_s12411 = alloca i32
  %last_s12412 = alloca i32
  %result_s12413 = alloca i8
  %ignored_s12414 = alloca i8, align 4
  %ss.mark.123 = alloca { ptr, i64, i64 }
  %length_s12415 = alloca i32
  %block_s12416 = alloca {ptr, ptr}
  %a.bounds.slot.199 = alloca [2 x i32]  ; bounds for 1 dims
  %t209 = alloca i32  ; copy-in/copy-out temp
  %t214 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t216 = alloca i32  ; copy-in/copy-out temp
  %t219 = alloca i8  ; copy-in/copy-out temp
  %index_s12417 = alloca i32  ; loop parameter
  %valid_s12418 = alloca i8, align 4
  %too_large_s12419 = alloca i8, align 4
  %a.bounds.slot.392 = alloca [2 x i32]  ; bounds for 1 dims
  %t402 = alloca i8  ; copy-in/copy-out temp
  %t405 = alloca i8  ; copy-in/copy-out temp
  %t497 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L550, label %L549, !prof !1  ; stack extent probe
L549:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L550
L550:
  %this_s12404 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12405 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-http_2.adb:401:7]
  ; CONST Stream : i32
  %t8 = getelementptr i8, ptr %this_s12404, i64 20846  ; field
  %t9 = load i32, ptr %t8  ; .Block_Stream
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t9, ptr %stream_s12406
  ; [sparrow-http-http_2.adb:402:7]
  ; CONST Place : i32
  ; apply Find (function)
  %t11 = load i32, ptr %stream_s12406, !range !8
  %t12 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12404, i32 %t11)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t12, ptr %place_s12407
  ; [sparrow-http-http_2.adb:403:7]
  ; CONST Room : i32
  %t13 = add i32 0, 2
  %t16 = getelementptr i8, ptr %this_s12404, i64 0  ; field
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  %t18 = load i32, ptr %t17  ; .Max_Head_Length
  %t19 = add i32 0, 2
  %t20 = add i32 0, 24
  %t22 = sext i32 %t19 to i64
  %t23 = sext i32 %t20 to i64
  %t24 = icmp slt i64 %t23, 0
  br i1 %t24, label %L552, label %L551, !prof !0
L552:
  br label %L553
L553:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; negative exponent
  unreachable
L551:
  %t26 = icmp sgt i64 %t23, 30
  br i1 %t26, label %L554, label %L555, !prof !0
L554:
  br label %L553  ; exponentiation overflow
L555:
  %t27 = icmp ult i64 %t23, 64
  %t28 = shl i64 1, %t23  ; 2 ** N
  %t29 = select i1 %t27, i64 %t28, i64 0
  %t30 = trunc i64 %t29 to i32
  %t31 = icmp slt i32 %t18, %t30
  %t14 = select i1 %t31, i32 %t18, i32 %t30  ; 'MIN
  %t33 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t13, i32 %t14)
  %t34 = extractvalue {i32, i1} %t33, 0
  %t35 = extractvalue {i32, i1} %t33, 1
  br i1 %t35, label %L556, label %L557, !prof !0
L556:
  br label %L553  ; arithmetic overflow
L557:
  %t38 = icmp sge i32 %t34, 1
  %t39 = icmp sle i32 %t34, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L559, label %L558, !prof !1
L558:
  br label %L553  ; bound check
L559:
  store i32 %t34, ptr %room_s12408
  ; [sparrow-http-http_2.adb:404:7]
  ; VAR Text : {ptr, ptr}
  %t41 = load i32, ptr %room_s12408, !range !7
  %t45 = icmp slt i32 1, 1
  %t46 = icmp sgt i32 %t41, 2147483647
  %t47 = or i1 %t45, %t46
  %t48 = icmp sle i32 1, %t41
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L560, label %L561, !prof !0
L560:
  br label %L553  ; index range not compatible with index subtype
L561:
  %t51 = sext i32 1 to i64
  %t52 = sext i32 %t41 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = mul i64 %t56, 1
  %t58 = icmp ugt i64 %t57, 2147483647
  br i1 %t58, label %L562, label %L563, !prof !0
L562:
  br label %L564
L564:
  %t59 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t59)  ; array object size exceeds INTEGER range
  unreachable
L563:
  %stack.now.60 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.61 = ptrtoint ptr %stack.now.60 to i64
  %frame.reaches = sub i64 %stack.now.addr.61, %t57  ; where this frame reaches
  %stack.floor.63 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.64 = icmp ugt i64 %frame.reaches, %stack.floor.63
  br i1 %stack.fits.64, label %L566, label %L565, !prof !1  ; stack extent probe
L565:
  call void @__ada_stack_check(i64 %t57)  ; storage exhaustion check
  br label %L566
L566:
  %t65 = alloca i8, i64 %t57, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t65)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t41, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %text_s12409
  ; [sparrow-http-http_2.adb:405:7]
  ; VAR Fields : ptr
  %t71 = getelementptr i8, ptr %fields_s12410, i64 0
  call void @llvm.memset.p0.i64(ptr %t71, i8 0, i64 4096, i1 false)  ; defaults
  %t75 = icmp uge i64 0, 256
  br i1 %t75, label %L570, label %L567, !prof !5  ; -> loop.exit / loop.init
L567:
  store i64 0, ptr %t73
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L568
L568:
  %t77 = load i64, ptr %t73
  %t78 = mul i64 %t77, 16
  %t79 = getelementptr i8, ptr %t71, i64 %t78
  %t80 = add i32 0, 1
  %t83 = icmp sge i32 %t80, 1
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L572, label %L571, !prof !1
L571:
  br label %L553  ; bound check
L572:
  %t86 = getelementptr i8, ptr %t79, i64 0  ; Name_First default
  store i32 %t80, ptr %t86
  %t87 = add i32 0, 0
  %t90 = icmp sge i32 %t87, 0
  %t91 = icmp sle i32 %t87, 2147483647
  %t92 = and i1 %t90, %t91
  br i1 %t92, label %L574, label %L573, !prof !1
L573:
  br label %L553  ; bound check
L574:
  %t93 = getelementptr i8, ptr %t79, i64 4  ; Name_Last default
  store i32 %t87, ptr %t93
  %t94 = add i32 0, 1
  %t97 = icmp sge i32 %t94, 1
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L576, label %L575, !prof !1
L575:
  br label %L553  ; bound check
L576:
  %t100 = getelementptr i8, ptr %t79, i64 8  ; Value_First default
  store i32 %t94, ptr %t100
  %t101 = add i32 0, 0
  %t104 = icmp sge i32 %t101, 0
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L578, label %L577, !prof !1
L577:
  br label %L553  ; bound check
L578:
  %t107 = getelementptr i8, ptr %t79, i64 12  ; Value_Last default
  store i32 %t101, ptr %t107
  br label %L569
L569:
  %t108 = add nuw i64 %t77, 1
  store i64 %t108, ptr %t73
  %t109 = icmp ult i64 %t108, 256
  br i1 %t109, label %L568, label %L570
L570:
  ; [sparrow-http-http_2.adb:406:7]
  ; VAR Count : i32
  ; [sparrow-http-http_2.adb:407:7]
  ; VAR Last : i32
  ; [sparrow-http-http_2.adb:408:7]
  ; VAR Result : i8
  ; [sparrow-http-http_2.adb:409:7]
  ; VAR Ignored : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %ignored_s12414
  ; [sparrow-http-http_2.adb:411:7]
  ; ASSIGN .Block_Stream :=
  %t112 = getelementptr i8, ptr %this_s12404, i64 20846  ; field
  %t113 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t113, ptr %t112  ; assignment
  ; [sparrow-http-http_2.adb:412:7]
  ; IF statement
  ; -- evaluate condition
  %t115 = getelementptr i8, ptr %this_s12404, i64 20852  ; field
  %t116 = load i8, ptr %t115  ; .Block_Ignored
  %t117 = icmp ne i8 %t116, 0
  br i1 %t117, label %L580, label %L581  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L580:
  ; [sparrow-http-http_2.adb:413:10]
  ; ASSIGN Ignored :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %ignored_s12414  ; assignment
  ; [sparrow-http-http_2.adb:414:10]
  ; ASSIGN .Block_Ignored :=
  %t121 = getelementptr i8, ptr %this_s12404, i64 20852  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t121  ; assignment
  br label %L579
L581:
  br label %L579
  ; -- END IF
L579:
  ; [sparrow-http-http_2.adb:416:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.124 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.124, ptr %ss.mark.123
  ; [sparrow-http-http_2.adb:417:10]
  ; CONST Length : i32
  %t126 = getelementptr i8, ptr %this_s12404, i64 20825  ; field
  %t127 = getelementptr i8, ptr %t126, i64 16  ; field
  %t128 = load i32, ptr %t127  ; .Length
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t128, ptr %length_s12415
  ; [sparrow-http-http_2.adb:418:10]
  ; CONST Block : {ptr, ptr}
  %t129 = load i32, ptr %length_s12415, !range !8
  %t133 = icmp slt i32 1, 1
  %t134 = icmp sgt i32 %t129, 2147483647
  %t135 = or i1 %t133, %t134
  %t136 = icmp sle i32 1, %t129
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L582, label %L583, !prof !0
L582:
  br label %L553  ; index range not compatible with index subtype
L583:
  ; apply Content (function)
  %t139 = getelementptr i8, ptr %this_s12404, i64 20825  ; field
  %t140 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t139)
  %t142 = sext i32 1 to i64
  %t143 = sext i32 %t129 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %a.bounds = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.151
  %t153 = sext i32 %a1.first to i64
  %t154 = sext i32 %a1.last to i64
  %t155 = sub i64 %t154, %t153
  %t156 = add i64 %t155, 1
  %t157 = icmp sgt i64 %t153, %t154
  %t158 = select i1 %t157, i64 0, i64 %t156
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = sext i32 %a1.first.160 to i64
  %t164 = sext i32 %a1.last.162 to i64
  %t165 = sub i64 %t164, %t163
  %t166 = add i64 %t165, 1
  %t167 = icmp sgt i64 %t163, %t164
  %t168 = select i1 %t167, i64 0, i64 %t166
  %t169 = sext i32 1 to i64
  %t170 = sext i32 %t129 to i64
  %t171 = sub i64 %t170, %t169
  %t172 = add i64 %t171, 1
  %t173 = icmp sgt i64 %t169, %t170
  %t174 = select i1 %t173, i64 0, i64 %t172
  %t175 = icmp ne i64 %t168, 0
  %t176 = icmp ne i64 %t147, 0
  %t177 = or i1 %t175, %t176
  %t178 = icmp ne i64 %t158, %t174
  %t179 = and i1 %t178, %t177
  br i1 %t179, label %L584, label %L585, !prof !0
L584:
  br label %L553  ; length check failed
L585:
  %a.data = extractvalue {ptr, ptr} %t140, 0
  %a.bounds.181 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.181, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %t186 = sext i32 %a1.first.183 to i64
  %t187 = sext i32 %a1.last.185 to i64
  %t188 = sub i64 %t187, %t186
  %t189 = add i64 %t188, 1
  %t190 = icmp sgt i64 %t186, %t187
  %t191 = select i1 %t190, i64 0, i64 %t189
  %stack.now.192 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.193 = ptrtoint ptr %stack.now.192 to i64
  %frame.reaches.194 = sub i64 %stack.now.addr.193, %t191  ; where this frame reaches
  %stack.floor.195 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.196 = icmp ugt i64 %frame.reaches.194, %stack.floor.195
  br i1 %stack.fits.196, label %L587, label %L586, !prof !1  ; stack extent probe
L586:
  call void @__ada_stack_check(i64 %t191)  ; storage exhaustion check
  br label %L587
L587:
  %t197 = alloca i8, i64 %t191, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t197)
  call void @llvm.memcpy.p0.p0.i64(ptr %t197, ptr %a.data, i64 %t191, i1 false)
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.slot.199, i32 0
  store i32 1, ptr %a1.first.addr.200
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.slot.199, i32 1
  store i32 %t129, ptr %a1.last.addr.201
  %fat.data.202 = insertvalue {ptr, ptr} undef, ptr %t197, 0
  %fat.203 = insertvalue {ptr, ptr} %fat.data.202, ptr %a.bounds.slot.199, 1
  store {ptr, ptr} %fat.203, ptr %block_s12416
  ; [sparrow-http-http_2.adb:420:10]
  ; CALL Decode
  ; apply Decode (procedure)
  %t205 = getelementptr i8, ptr %this_s12404, i64 16  ; field
  %t206 = load {ptr, ptr}, ptr %block_s12416
  %t210 = load i32, ptr %last_s12412
  store i32 %t210, ptr %t209  ; copy-in
  %fat.data.212 = insertvalue {ptr, ptr} undef, ptr %fields_s12410, 0
  %fat.213 = insertvalue {ptr, ptr} %fat.data.212, ptr @.bnd21, 1
  store {ptr, ptr} %fat.213, ptr %t214
  %t217 = load i32, ptr %count_s12411
  store i32 %t217, ptr %t216  ; copy-in
  %t220 = load i8, ptr %result_s12413
  store i8 %t220, ptr %t219  ; copy-in
  call void @sparrow__http__hpack__decode_s2291932449(ptr %t205, {ptr, ptr} %t206, ptr %text_s12409, ptr %t209, ptr %t214, ptr %t216, ptr %t219)
  %t221 = load i32, ptr %t209  ; copy-out
  %t224 = icmp sge i32 %t221, 0
  %t225 = icmp sle i32 %t221, 2147483647
  %t226 = and i1 %t224, %t225
  br i1 %t226, label %L589, label %L588, !prof !1
L588:
  br label %L553  ; bound check
L589:
  store i32 %t221, ptr %last_s12412  ; OUT param copy-back
  %t227 = load i32, ptr %t216  ; copy-out
  %t230 = icmp sge i32 %t227, 0
  %t231 = icmp sle i32 %t227, 2147483647
  %t232 = and i1 %t230, %t231
  br i1 %t232, label %L591, label %L590, !prof !1
L590:
  br label %L553  ; bound check
L591:
  store i32 %t227, ptr %count_s12411  ; OUT param copy-back
  %t233 = load i8, ptr %t219  ; copy-out
  %t236 = sext i8 %t233 to i32
  %t237 = icmp sge i32 %t236, 0
  %t238 = icmp sle i32 %t236, 2
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L593, label %L592, !prof !1
L592:
  br label %L553  ; bound check
L593:
  store i8 %t233, ptr %result_s12413  ; OUT param copy-back
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.123
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-http-http_2.adb:422:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t242 = getelementptr i8, ptr %this_s12404, i64 20825  ; field
  %t243 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t242)
  %t244 = add i32 0, 65536
  %t245 = icmp sgt i32 %t243, %t244
  %t246 = zext i1 %t245 to i8
  %t247 = icmp ne i8 %t246, 0
  br i1 %t247, label %L595, label %L596  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L595:
  ; [sparrow-http-http_2.adb:423:10]
  ; CALL Free
  ; apply Free (procedure)
  %t249 = getelementptr i8, ptr %this_s12404, i64 20825  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t249)
  br label %L594
L596:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:425:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t251 = getelementptr i8, ptr %this_s12404, i64 20825  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t251)
  br label %L594
  ; -- END IF
L594:
  ; [sparrow-http-http_2.adb:427:7]
  ; IF statement
  ; -- evaluate condition
  %t252 = load i8, ptr %result_s12413
  %t254 = icmp ne i8 %t252, 0
  %t255 = zext i1 %t254 to i8
  %t256 = icmp ne i8 %t255, 0
  br i1 %t256, label %L598, label %L599  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L598:
  ; [sparrow-http-http_2.adb:429:10]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-http-http_2.adb:429:23]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t258 = load i8, ptr %result_s12413
  %t260 = icmp eq i8 %t258, 1
  %t261 = zext i1 %t260 to i8
  %t262 = icmp ne i8 %t261, 0
  br i1 %t262, label %L601, label %L602  ; IF expression condition
L601:
  br label %L603
L603:
  br label %L600
L602:
  br label %L604
L604:
  br label %L600
L600:
  %t265 = phi i32 [ 9, %L603 ], [ 11, %L604 ]
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12404, i32 %t265, ptr %output_s12405)
  ; [sparrow-http-http_2.adb:430:10]
  ; RETURN from Finish_Block
  %ss.mark.held.267 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.267)  ; leaving every secondary stack master
  ret void
L599:
  br label %L597
  ; -- END IF
L597:
  ; [sparrow-http-http_2.adb:433:7]
  ; IF statement
  ; -- evaluate condition
  %t268 = load i32, ptr %place_s12407, !range !8
  %t269 = add i32 0, 0
  %t270 = icmp eq i32 %t268, %t269
  %t271 = zext i1 %t270 to i8
  %t272 = icmp ne i8 %t271, 0
  br label %Lorelse_check608
Lorelse_check608:
  br i1 %t272, label %Lorelse_done607, label %Lorelse_right606
Lorelse_right606:
  %t273 = load i8, ptr %ignored_s12414, !range !10
  %t274 = icmp ne i8 %t273, 0
  br label %Lorelse_merge609
Lorelse_merge609:
  br label %Lorelse_done607
Lorelse_done607:
  %t275 = phi i1 [ true, %Lorelse_check608 ], [ %t274, %Lorelse_merge609 ]
  %t276 = zext i1 %t275 to i8
  %t277 = icmp ne i8 %t276, 0
  br i1 %t277, label %L610, label %L611  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L610:
  ; [sparrow-http-http_2.adb:435:10]
  ; RETURN from Finish_Block
  %ss.mark.held.278 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.278)  ; leaving every secondary stack master
  ret void
L611:
  br label %L605
  ; -- END IF
L605:
  ; [sparrow-http-http_2.adb:438:7]
  ; IF statement
  ; -- evaluate condition
  %t280 = getelementptr i8, ptr %this_s12404, i64 20851  ; field
  %t281 = load i8, ptr %t280  ; .Block_Is_Trailer
  %t282 = icmp ne i8 %t281, 0
  br i1 %t282, label %L613, label %L614  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L613:
  ; [sparrow-http-http_2.adb:440:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t283 = add i32 0, 1
  %t284 = load i32, ptr %count_s12411
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t283, %t284
  br i1 %Index.range.null, label %L618, label %L615, !prof !5  ; -> loop.exit / loop.init
L615:
  store i32 %t283, ptr %index_s12417
  %iteration.mark.286 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L616
L616:
  %t287 = load i32, ptr %index_s12417
  ; [sparrow-http-http_2.adb:441:13]
  ; IF statement
  ; -- evaluate condition
  %t289 = load i32, ptr %index_s12417, !range !8
  %index.below.first = icmp slt i32 %t289, 1
  %index.above.last = icmp sgt i32 %t289, 256
  %t292 = or i1 %index.below.first, %index.above.last
  br i1 %t292, label %L620, label %L621, !prof !0
L620:
  br label %L553  ; index check failed
L621:
  %t293 = zext i32 %t289 to i64
  %elt.offset = sub nsw i64 %t293, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %fields_s12410, i64 %elt.offset  ; &A (I) (composite component)
  %t296 = getelementptr i8, ptr %a.elt.addr, i64 4  ; field
  %t297 = load i32, ptr %t296  ; .Name_Last
  %t299 = load i32, ptr %index_s12417, !range !8
  %index.below.first.300 = icmp slt i32 %t299, 1
  %index.above.last.301 = icmp sgt i32 %t299, 256
  %t302 = or i1 %index.below.first.300, %index.above.last.301
  br i1 %t302, label %L622, label %L623, !prof !0
L622:
  br label %L553  ; index check failed
L623:
  %t303 = zext i32 %t299 to i64
  %elt.offset.304 = sub nsw i64 %t303, 1  ; index - A'FIRST
  %a.elt.addr.305 = getelementptr inbounds [16 x i8], ptr %fields_s12410, i64 %elt.offset.304  ; &A (I) (composite component)
  %t306 = getelementptr i8, ptr %a.elt.addr.305, i64 0  ; field
  %t307 = load i32, ptr %t306  ; .Name_First
  %t308 = icmp sge i32 %t297, %t307
  %t309 = zext i1 %t308 to i8
  %t310 = icmp ne i8 %t309, 0
  br label %Landthen_check626
Landthen_check626:
  br i1 %t310, label %Landthen_right624, label %Landthen_done625
Landthen_right624:
  ; apply Text (symbol)
  %t311 = load {ptr, ptr}, ptr %text_s12409
  %a.data.312 = extractvalue {ptr, ptr} %t311, 0
  %a.bounds.313 = extractvalue {ptr, ptr} %t311, 1
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.313, i32 0
  %a1.first.315 = load i32, ptr %a1.first.addr.314
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.313, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %t319 = load i32, ptr %index_s12417, !range !8
  %index.below.first.320 = icmp slt i32 %t319, 1
  %index.above.last.321 = icmp sgt i32 %t319, 256
  %t322 = or i1 %index.below.first.320, %index.above.last.321
  br i1 %t322, label %L627, label %L628, !prof !0
L627:
  br label %L553  ; index check failed
L628:
  %t323 = zext i32 %t319 to i64
  %elt.offset.324 = sub nsw i64 %t323, 1  ; index - A'FIRST
  %a.elt.addr.325 = getelementptr inbounds [16 x i8], ptr %fields_s12410, i64 %elt.offset.324  ; &A (I) (composite component)
  %t326 = getelementptr i8, ptr %a.elt.addr.325, i64 0  ; field
  %t327 = load i32, ptr %t326  ; .Name_First
  %a.last = sext i32 %t327 to i64
  %t329 = sext i32 %a1.first.315 to i64
  %t330 = sext i32 %a1.last.317 to i64
  %index.offset = sub i64 %a.last, %t329  ; index - first
  %t332 = sub i64 %t330, %t329
  %t333 = add i64 %t332, 1
  %t334 = icmp slt i64 %t333, 1
  %index.room = select i1 %t334, i64 0, i64 %t333  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L629, label %L630, !prof !0
L629:
  br label %L553  ; index check failed
L630:
  %t337 = sext i32 %t327 to i64
  %t338 = sext i32 %a1.first.315 to i64
  %elt.offset.339 = sub nsw i64 %t337, %t338  ; index - A'FIRST
  %a.elt.addr.340 = getelementptr inbounds i8, ptr %a.data.312, i64 %elt.offset.339  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.340  ; A (I)
  %t342 = add i8 0, 58
  %t343 = icmp eq i8 %a.elt, %t342
  %t344 = zext i1 %t343 to i8
  %t345 = icmp ne i8 %t344, 0
  br label %Landthen_merge631
Landthen_merge631:
  br label %Landthen_done625
Landthen_done625:
  %t346 = phi i1 [ false, %Landthen_check626 ], [ %t345, %Landthen_merge631 ]
  %t347 = zext i1 %t346 to i8
  %t348 = icmp ne i8 %t347, 0
  br i1 %t348, label %L632, label %L633  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L632:
  ; [sparrow-http-http_2.adb:444:16]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t350 = load i32, ptr %stream_s12406, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12404, i32 %t350, i32 1, ptr %output_s12405)
  ; [sparrow-http-http_2.adb:445:16]
  ; RETURN from Finish_Block
  %ss.mark.held.353 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.353)  ; leaving every secondary stack master
  ret void
L633:
  br label %L619
  ; -- END IF
L619:
  br label %L617
L617:
  %Index.at.last = icmp eq i32 %t287, %t284
  br i1 %Index.at.last, label %L618, label %L634  ; -> loop.exit / loop.inc
L634:
  %t355 = add nsw i32 %t287, 1
  store i32 %t355, ptr %index_s12417
  br label %L616
L618:
  ; [sparrow-http-http_2.adb:448:10]
  ; CALL End_Request
  ; apply End_Request (procedure)
  %t357 = load i32, ptr %place_s12407, !range !8
  %t360 = icmp sge i32 %t357, 1
  %t361 = icmp sle i32 %t357, 100
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L636, label %L635, !prof !1
L635:
  br label %L553  ; bound check
L636:
  call void @sparrow__http__http_2__end_request_s3014758914(ptr %this_s12404, i32 %t357, ptr %output_s12405)
  ; [sparrow-http-http_2.adb:449:10]
  ; RETURN from Finish_Block
  %ss.mark.held.364 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.364)  ; leaving every secondary stack master
  ret void
L614:
  br label %L612
  ; -- END IF
L612:
  ; [sparrow-http-http_2.adb:452:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:453:10]
  ; VAR Valid : i8
  ; VAR Too_Large : i8
  ; [sparrow-http-http_2.adb:455:10]
  ; CALL Build_Head
  ; apply Build_Head (procedure)
  %t366 = load i32, ptr %place_s12407, !range !8
  %t369 = icmp sge i32 %t366, 1
  %t370 = icmp sle i32 %t366, 100
  %t371 = and i1 %t369, %t370
  br i1 %t371, label %L638, label %L637, !prof !1
L637:
  br label %L553  ; bound check
L638:
  ; apply Text (symbol)
  %t372 = load {ptr, ptr}, ptr %text_s12409
  %a.data.373 = extractvalue {ptr, ptr} %t372, 0
  %a.bounds.374 = extractvalue {ptr, ptr} %t372, 1
  %a1.first.addr.375 = getelementptr inbounds i32, ptr %a.bounds.374, i32 0
  %a1.first.376 = load i32, ptr %a1.first.addr.375
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.374, i32 1
  %a1.last.378 = load i32, ptr %a1.last.addr.377
  %t379 = add i32 0, 1
  %t380 = load i32, ptr %last_s12412
  %t381 = icmp slt i32 %t379, %a1.first.376
  %t382 = icmp sgt i32 %t379, %a1.last.378
  %t383 = or i1 %t381, %t382
  %t384 = icmp slt i32 %t380, %a1.first.376
  %t385 = or i1 %t383, %t384
  %t386 = icmp sgt i32 %t380, %a1.last.378
  %t387 = or i1 %t385, %t386
  %t388 = icmp sle i32 %t379, %t380
  %t389 = and i1 %t387, %t388
  br i1 %t389, label %L639, label %L640, !prof !0
L639:
  br label %L553  ; slice bound outside array
L640:
  %t390 = sub i32 %t379, %a1.first.376
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.373, i32 %t390  ; &A (slice'FIRST)
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 0
  store i32 %t379, ptr %a1.first.addr.393
  %a1.last.addr.394 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 1
  store i32 %t380, ptr %a1.last.addr.394
  %fat.data.395 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.396 = insertvalue {ptr, ptr} %fat.data.395, ptr %a.bounds.slot.392, 1
  %fat.data.398 = insertvalue {ptr, ptr} undef, ptr %fields_s12410, 0
  %fat.399 = insertvalue {ptr, ptr} %fat.data.398, ptr @.bnd22, 1
  %t400 = load i32, ptr %count_s12411
  %t403 = load i8, ptr %valid_s12418
  store i8 %t403, ptr %t402  ; copy-in
  %t406 = load i8, ptr %too_large_s12419
  store i8 %t406, ptr %t405  ; copy-in
  call void @sparrow__http__http_2__build_head_s3905458397(ptr %this_s12404, i32 %t366, {ptr, ptr} %fat.396, {ptr, ptr} %fat.399, i32 %t400, ptr %t402, ptr %t405)
  %t407 = load i8, ptr %t402  ; copy-out
  %t410 = sext i8 %t407 to i32
  %t411 = icmp sge i32 %t410, 0
  %t412 = icmp sle i32 %t410, 1
  %t413 = and i1 %t411, %t412
  br i1 %t413, label %L642, label %L641, !prof !1
L641:
  br label %L553  ; bound check
L642:
  store i8 %t407, ptr %valid_s12418  ; OUT param copy-back
  %t414 = load i8, ptr %t405  ; copy-out
  %t417 = sext i8 %t414 to i32
  %t418 = icmp sge i32 %t417, 0
  %t419 = icmp sle i32 %t417, 1
  %t420 = and i1 %t418, %t419
  br i1 %t420, label %L644, label %L643, !prof !1
L643:
  br label %L553  ; bound check
L644:
  store i8 %t414, ptr %too_large_s12419  ; OUT param copy-back
  ; [sparrow-http-http_2.adb:456:10]
  ; IF statement
  ; -- evaluate condition
  %t421 = load i8, ptr %valid_s12418
  %t423 = icmp ne i8 %t421, 0
  %t424 = xor i1 %t423, 1
  %t422 = zext i1 %t424 to i8
  %t425 = icmp ne i8 %t422, 0
  br i1 %t425, label %L646, label %L647  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L646:
  ; [sparrow-http-http_2.adb:457:13]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t427 = load i32, ptr %stream_s12406, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12404, i32 %t427, i32 1, ptr %output_s12405)
  ; [sparrow-http-http_2.adb:458:13]
  ; RETURN from Finish_Block
  %ss.mark.held.430 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.430)  ; leaving every secondary stack master
  ret void
L647:
  br label %L645
  ; -- END IF
L645:
  ; [sparrow-http-http_2.adb:460:10]
  ; IF statement
  ; -- evaluate condition
  %t432 = getelementptr i8, ptr %this_s12404, i64 20850  ; field
  %t433 = load i8, ptr %t432  ; .Block_Ends_Stream
  %t434 = icmp ne i8 %t433, 0
  br i1 %t434, label %L649, label %L650  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L649:
  ; [sparrow-http-http_2.adb:461:13]
  ; ASSIGN .Handling :=
  %t436 = getelementptr i8, ptr %this_s12404, i64 5407  ; field
  %t437 = load i32, ptr %place_s12407, !range !8
  %index.below.first.438 = icmp slt i32 %t437, 1
  %index.above.last.439 = icmp sgt i32 %t437, 100
  %t440 = or i1 %index.below.first.438, %index.above.last.439
  br i1 %t440, label %L651, label %L652, !prof !0
L651:
  br label %L553  ; index check failed
L652:
  %t441 = zext i32 %t437 to i64
  %elt.offset.442 = sub nsw i64 %t441, 1  ; index - A'FIRST
  %a.elt.addr.443 = getelementptr inbounds [110 x i8], ptr %t436, i64 %elt.offset.442  ; &A (I) (composite component)
  %t444 = getelementptr i8, ptr %a.elt.addr.443, i64 9  ; field
  ; bound check omitted: the operands confine the value to Body_Handling
  store i8 1, ptr %t444  ; assignment
  br label %L648
L650:
  br label %L648
  ; -- END IF
L648:
  ; [sparrow-http-http_2.adb:463:10]
  ; IF statement
  ; -- evaluate condition
  %t446 = load i8, ptr %too_large_s12419
  %t447 = icmp ne i8 %t446, 0
  br i1 %t447, label %L654, label %L655  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L654:
  ; [sparrow-http-http_2.adb:464:13]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t449 = load i32, ptr %place_s12407, !range !8
  %t452 = icmp sge i32 %t449, 1
  %t453 = icmp sle i32 %t449, 100
  %t454 = and i1 %t452, %t453
  br i1 %t454, label %L657, label %L656, !prof !1
L656:
  br label %L553  ; bound check
L657:
  call void @sparrow__http__http_2__refuse_s2309721709(ptr %this_s12404, i32 %t449, i16 431, ptr %output_s12405)
  ; [sparrow-http-http_2.adb:465:13]
  ; IF statement
  ; -- evaluate condition
  %t458 = getelementptr i8, ptr %this_s12404, i64 20850  ; field
  %t459 = load i8, ptr %t458  ; .Block_Ends_Stream
  %t460 = icmp ne i8 %t459, 0
  br i1 %t460, label %L659, label %L660  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L659:
  ; [sparrow-http-http_2.adb:466:16]
  ; ASSIGN .Receiving :=
  %t462 = getelementptr i8, ptr %this_s12404, i64 5407  ; field
  %t463 = load i32, ptr %place_s12407, !range !8
  %index.below.first.464 = icmp slt i32 %t463, 1
  %index.above.last.465 = icmp sgt i32 %t463, 100
  %t466 = or i1 %index.below.first.464, %index.above.last.465
  br i1 %t466, label %L661, label %L662, !prof !0
L661:
  br label %L553  ; index check failed
L662:
  %t467 = zext i32 %t463 to i64
  %elt.offset.468 = sub nsw i64 %t467, 1  ; index - A'FIRST
  %a.elt.addr.469 = getelementptr inbounds [110 x i8], ptr %t462, i64 %elt.offset.468  ; &A (I) (composite component)
  %t470 = getelementptr i8, ptr %a.elt.addr.469, i64 4  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t470  ; assignment
  br label %L658
L660:
  br label %L658
  ; -- END IF
L658:
  ; [sparrow-http-http_2.adb:468:13]
  ; RETURN from Finish_Block
  %ss.mark.held.472 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.472)  ; leaving every secondary stack master
  ret void
L655:
  br label %L653
  ; -- END IF
L653:
  ; [sparrow-http-http_2.adb:470:10]
  ; ASSIGN .Reported :=
  %t474 = getelementptr i8, ptr %this_s12404, i64 5407  ; field
  %t475 = load i32, ptr %place_s12407, !range !8
  %index.below.first.476 = icmp slt i32 %t475, 1
  %index.above.last.477 = icmp sgt i32 %t475, 100
  %t478 = or i1 %index.below.first.476, %index.above.last.477
  br i1 %t478, label %L663, label %L664, !prof !0
L663:
  br label %L553  ; index check failed
L664:
  %t479 = zext i32 %t475 to i64
  %elt.offset.480 = sub nsw i64 %t479, 1  ; index - A'FIRST
  %a.elt.addr.481 = getelementptr inbounds [110 x i8], ptr %t474, i64 %elt.offset.480  ; &A (I) (composite component)
  %t482 = getelementptr i8, ptr %a.elt.addr.481, i64 7  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t482  ; assignment
  ; [sparrow-http-http_2.adb:471:10]
  ; IF statement
  ; -- evaluate condition
  %t485 = getelementptr i8, ptr %this_s12404, i64 20850  ; field
  %t486 = load i8, ptr %t485  ; .Block_Ends_Stream
  %t487 = icmp ne i8 %t486, 0
  br i1 %t487, label %L666, label %L667  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L666:
  ; [sparrow-http-http_2.adb:472:13]
  ; CALL End_Request
  ; apply End_Request (procedure)
  %t489 = load i32, ptr %place_s12407, !range !8
  %t492 = icmp sge i32 %t489, 1
  %t493 = icmp sle i32 %t489, 100
  %t494 = and i1 %t492, %t493
  br i1 %t494, label %L669, label %L668, !prof !1
L668:
  br label %L553  ; bound check
L669:
  call void @sparrow__http__http_2__end_request_s3014758914(ptr %this_s12404, i32 %t489, ptr %output_s12405)
  br label %L665
L667:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:474:13]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t498 = getelementptr i8, ptr %t497, i64 0  ; field
  store i8 1, ptr %t498
  %t500 = getelementptr i8, ptr %t497, i64 1  ; field
  %t501 = load i32, ptr %place_s12407, !range !8
  %t504 = icmp sge i32 %t501, 1
  %t505 = icmp sle i32 %t501, 100
  %t506 = and i1 %t504, %t505
  br i1 %t506, label %L671, label %L670, !prof !1
L670:
  br label %L553  ; bound check
L671:
  store i32 %t501, ptr %t500
  %t507 = getelementptr i8, ptr %t497, i64 5  ; field
  %t508 = load i32, ptr %stream_s12406, !range !8
  store i32 %t508, ptr %t507
  %t509 = getelementptr i8, ptr %t497, i64 9  ; field
  store i16 200, ptr %t509
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12404, ptr %t497, ptr %output_s12405)
  br label %L665
  ; -- END IF
L665:
  %ss.mark.held.512 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.512)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Add_To_Block
  ; [sparrow-http-http_2.adb:482:4]
; ============================================================
define void @sparrow__http__http_2__add_to_block_s3119287863(ptr nonnull noalias dereferenceable(20901) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %fragment_s12422 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L673, label %L672, !prof !1  ; stack extent probe
L672:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L673
L673:
  %this_s12421 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %fragment_s12422
  %output_s12423 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:485:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Long (type conversion)
  %t6 = load {ptr, ptr}, ptr %fragment_s12422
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
  %t18 = add i32 0, 2
  ; apply Long (type conversion)
  %t20 = getelementptr i8, ptr %this_s12421, i64 0  ; field
  %t21 = getelementptr i8, ptr %t20, i64 0  ; field
  %t22 = load i32, ptr %t21  ; .Max_Head_Length
  ; bound check omitted: the operands confine the value to Long
  %t23 = sext i32 %t22 to i64
  %t25 = sext i32 %t18 to i64
  %t26 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t25, i64 %t23)
  %t27 = extractvalue {i64, i1} %t26, 0
  %t28 = extractvalue {i64, i1} %t26, 1
  br i1 %t28, label %L675, label %L676, !prof !0
L675:
  br label %L677
L677:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; arithmetic overflow
  unreachable
L676:
  ; apply Long (type conversion)
  %t31 = getelementptr i8, ptr %this_s12421, i64 20825  ; field
  %t32 = getelementptr i8, ptr %t31, i64 16  ; field
  %t33 = load i32, ptr %t32  ; .Length
  ; bound check omitted: the operands confine the value to Long
  %t34 = sext i32 %t33 to i64
  %t36 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t27, i64 %t34)
  %t37 = extractvalue {i64, i1} %t36, 0
  %t38 = extractvalue {i64, i1} %t36, 1
  br i1 %t38, label %L678, label %L679, !prof !0
L678:
  br label %L677  ; arithmetic overflow
L679:
  %t39 = icmp sgt i64 %t17, %t37
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L680, label %L681  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L680:
  ; [sparrow-http-http_2.adb:488:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12421, i32 11, ptr %output_s12423)
  ; [sparrow-http-http_2.adb:489:10]
  ; RETURN from Add_To_Block
  ret void
L681:
  br label %L674
  ; -- END IF
L674:
  ; [sparrow-http-http_2.adb:491:7]
  ; CALL Append
  ; apply Append (procedure)
  %t46 = getelementptr i8, ptr %this_s12421, i64 20825  ; field
  %t47 = load {ptr, ptr}, ptr %fragment_s12422
  call void @sparrow__buffers__append_s3228682939(ptr %t46, {ptr, ptr} %t47)
  ret void
}


; ============================================================
; PROCEDURE On_Headers
  ; [sparrow-http-http_2.adb:494:4]
; ============================================================
define void @sparrow__http__http_2__on_headers_s2430064713(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i8 %p2, {ptr, ptr} %p3, ptr nonnull noalias dereferenceable(21) %p4) {
entry:
  %stream_s12426 = alloca i32
  %flags_s12427 = alloca i8
  %payload_s12428 = alloca {ptr, ptr}
  %first_s12430 = alloca i32
  %last_s12431 = alloca i32
  %place_s12432 = alloca i32
  %refusal_s12433 = alloca i32
  %free_place_s12434 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L683, label %L682, !prof !1  ; stack extent probe
L682:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L683
L683:
  %this_s12425 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12426
  store i8 %p2, ptr %flags_s12427
  store {ptr, ptr} %p3, ptr %payload_s12428
  %output_s12429 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:497:7]
  ; VAR First : i32
  %t6 = load {ptr, ptr}, ptr %payload_s12428
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12430
  ; [sparrow-http-http_2.adb:498:7]
  ; VAR Last : i32
  %t11 = load {ptr, ptr}, ptr %payload_s12428
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12431
  ; [sparrow-http-http_2.adb:499:7]
  ; VAR Place : i32
  ; [sparrow-http-http_2.adb:500:7]
  ; VAR Refusal : i32
  ; bound check omitted: the operands confine the value to Error_Code
  store i32 0, ptr %refusal_s12433
  ; [sparrow-http-http_2.adb:502:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i32, ptr %stream_s12426, !range !8
  %t17 = add i32 0, 0
  %t18 = icmp eq i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L685, label %L686  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L685:
  ; [sparrow-http-http_2.adb:503:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12425, i32 1, ptr %output_s12429)
  ; [sparrow-http-http_2.adb:504:10]
  ; RETURN from On_Headers
  ret void
L686:
  br label %L684
  ; -- END IF
L684:
  ; [sparrow-http-http_2.adb:506:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load i8, ptr %flags_s12427
  %t27 = zext i8 %t24 to i32
  %t26 = and i32 %t27, 8
  %t28 = and i32 %t26, 255  ; wrap at the modulus
  %t29 = trunc i32 %t28 to i8
  %t30 = add i32 0, 0
  %t32 = zext i8 %t29 to i32
  %t31 = icmp ne i32 %t32, %t30
  %t33 = zext i1 %t31 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L688, label %L689  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L688:
  ; [sparrow-http-http_2.adb:507:10]
  ; IF statement
  ; -- evaluate condition
  %t36 = load {ptr, ptr}, ptr %payload_s12428
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t42 = sext i32 %a1.first.39 to i64
  %t43 = sext i32 %a1.last.41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = add i32 0, 0
  %t50 = sext i32 %t48 to i64
  %t49 = icmp eq i64 %t47, %t50
  %t51 = zext i1 %t49 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Lorelse_check693
Lorelse_check693:
  br i1 %t52, label %Lorelse_done692, label %Lorelse_right691
Lorelse_right691:
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t53 = load {ptr, ptr}, ptr %payload_s12428
  %t54 = load i32, ptr %first_s12430, !range !8
  %t57 = icmp sge i32 %t54, 1
  %t58 = icmp sle i32 %t54, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L695, label %L694, !prof !1
L694:
  br label %L696
L696:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; bound check
  unreachable
L695:
  %t61 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t53, i32 %t54)
  ; bound check omitted: the operands confine the value to NATURAL
  %t62 = zext i8 %t61 to i32
  %t64 = load {ptr, ptr}, ptr %payload_s12428
  %a.bounds.65 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t70 = sext i32 %a1.first.67 to i64
  %t71 = sext i32 %a1.last.69 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t77 = sext i32 %t62 to i64
  %t76 = icmp sge i64 %t77, %t75
  %t78 = zext i1 %t76 to i8
  %t79 = icmp ne i8 %t78, 0
  br label %Lorelse_merge697
Lorelse_merge697:
  br label %Lorelse_done692
Lorelse_done692:
  %t80 = phi i1 [ true, %Lorelse_check693 ], [ %t79, %Lorelse_merge697 ]
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br i1 %t82, label %L698, label %L699  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L698:
  ; [sparrow-http-http_2.adb:508:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12425, i32 1, ptr %output_s12429)
  ; [sparrow-http-http_2.adb:509:13]
  ; RETURN from On_Headers
  ret void
L699:
  br label %L690
  ; -- END IF
L690:
  ; [sparrow-http-http_2.adb:511:10]
  ; ASSIGN Last :=
  %t86 = load i32, ptr %last_s12431, !range !8
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t87 = load {ptr, ptr}, ptr %payload_s12428
  %t88 = load i32, ptr %first_s12430, !range !8
  %t91 = icmp sge i32 %t88, 1
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L701, label %L700, !prof !1
L700:
  br label %L696  ; bound check
L701:
  %t94 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t87, i32 %t88)
  ; bound check omitted: the operands confine the value to NATURAL
  %t95 = zext i8 %t94 to i32
  %t97 = sub nsw i32 %t86, %t95  ; wrapping here is erroneous or impossible
  %t101 = icmp sge i32 %t97, 0
  %t102 = icmp sle i32 %t97, 2147483647
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L703, label %L702, !prof !1
L702:
  br label %L696  ; bound check
L703:
  store i32 %t97, ptr %last_s12431  ; assignment
  ; [sparrow-http-http_2.adb:512:10]
  ; ASSIGN First :=
  %t104 = load i32, ptr %first_s12430, !range !8
  %t105 = add i32 0, 1
  %t107 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t104, i32 %t105)
  %t108 = extractvalue {i32, i1} %t107, 0
  %t109 = extractvalue {i32, i1} %t107, 1
  br i1 %t109, label %L704, label %L705, !prof !0
L704:
  br label %L696  ; arithmetic overflow
L705:
  %t113 = icmp sge i32 %t108, 0
  %t114 = icmp sle i32 %t108, 2147483647
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L707, label %L706, !prof !1
L706:
  br label %L696  ; bound check
L707:
  store i32 %t108, ptr %first_s12430  ; assignment
  br label %L687
L689:
  br label %L687
  ; -- END IF
L687:
  ; [sparrow-http-http_2.adb:514:7]
  ; IF statement
  ; -- evaluate condition
  %t116 = load i8, ptr %flags_s12427
  %t119 = zext i8 %t116 to i32
  %t118 = and i32 %t119, 32
  %t120 = and i32 %t118, 255  ; wrap at the modulus
  %t121 = trunc i32 %t120 to i8
  %t122 = add i32 0, 0
  %t124 = zext i8 %t121 to i32
  %t123 = icmp ne i32 %t124, %t122
  %t125 = zext i1 %t123 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L709, label %L710  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L709:
  ; [sparrow-http-http_2.adb:515:10]
  ; IF statement
  ; -- evaluate condition
  %t127 = load i32, ptr %last_s12431, !range !8
  %t128 = load i32, ptr %first_s12430, !range !8
  %t130 = sub nsw i32 %t127, %t128  ; wrapping here is erroneous or impossible
  %t131 = add i32 0, 1
  %t133 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t130, i32 %t131)
  %t134 = extractvalue {i32, i1} %t133, 0
  %t135 = extractvalue {i32, i1} %t133, 1
  br i1 %t135, label %L712, label %L713, !prof !0
L712:
  br label %L696  ; arithmetic overflow
L713:
  %t136 = add i32 0, 5
  %t137 = icmp slt i32 %t134, %t136
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L714, label %L715  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L714:
  ; [sparrow-http-http_2.adb:516:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12425, i32 1, ptr %output_s12429)
  ; [sparrow-http-http_2.adb:517:13]
  ; RETURN from On_Headers
  ret void
L715:
  br label %L711
  ; -- END IF
L711:
  ; [sparrow-http-http_2.adb:519:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Stream_Id (type conversion)
  ; apply Number_At (function)
  %t143 = load {ptr, ptr}, ptr %payload_s12428
  %t144 = load i32, ptr %first_s12430, !range !8
  %t147 = icmp sge i32 %t144, 1
  %t148 = icmp sle i32 %t144, 2147483647
  %t149 = and i1 %t147, %t148
  br i1 %t149, label %L718, label %L717, !prof !1
L717:
  br label %L696  ; bound check
L718:
  %t150 = call i32 @sparrow__http__http_2__number_at_s4141967080({ptr, ptr} %t143, i32 %t144)
  %t153 = zext i32 %t150 to i64
  %t154 = sext i32 0 to i64
  %t155 = sext i32 2147483647 to i64
  %t156 = icmp sge i64 %t153, %t154
  %t157 = icmp sle i64 %t153, %t155
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L720, label %L719, !prof !1
L719:
  br label %L696  ; bound check
L720:
  %t159 = load i32, ptr %stream_s12426, !range !8
  %t160 = icmp eq i32 %t150, %t159
  %t161 = zext i1 %t160 to i8
  %t162 = icmp ne i8 %t161, 0
  br i1 %t162, label %L721, label %L722  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L721:
  ; [sparrow-http-http_2.adb:520:13]
  ; ASSIGN Refusal :=
  ; bound check omitted: the operands confine the value to Error_Code
  store i32 1, ptr %refusal_s12433  ; assignment
  br label %L716
L722:
  br label %L716
  ; -- END IF
L716:
  ; [sparrow-http-http_2.adb:522:10]
  ; ASSIGN First :=
  %t165 = load i32, ptr %first_s12430, !range !8
  %t166 = add i32 0, 5
  %t168 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t165, i32 %t166)
  %t169 = extractvalue {i32, i1} %t168, 0
  %t170 = extractvalue {i32, i1} %t168, 1
  br i1 %t170, label %L723, label %L724, !prof !0
L723:
  br label %L696  ; arithmetic overflow
L724:
  %t174 = icmp sge i32 %t169, 0
  %t175 = icmp sle i32 %t169, 2147483647
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L726, label %L725, !prof !1
L725:
  br label %L696  ; bound check
L726:
  store i32 %t169, ptr %first_s12430  ; assignment
  br label %L708
L710:
  br label %L708
  ; -- END IF
L708:
  ; [sparrow-http-http_2.adb:525:7]
  ; ASSIGN Place :=
  ; apply Find (function)
  %t178 = load i32, ptr %stream_s12426, !range !8
  %t179 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12425, i32 %t178)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t179, ptr %place_s12432  ; assignment
  ; [sparrow-http-http_2.adb:526:7]
  ; ASSIGN .Block_Is_Trailer :=
  %t182 = getelementptr i8, ptr %this_s12425, i64 20851  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t182  ; assignment
  ; [sparrow-http-http_2.adb:527:7]
  ; IF statement
  ; -- evaluate condition
  %t184 = load i32, ptr %place_s12432, !range !8
  %t185 = add i32 0, 0
  %t186 = icmp ne i32 %t184, %t185
  %t187 = zext i1 %t186 to i8
  %t188 = icmp ne i8 %t187, 0
  br i1 %t188, label %L728, label %L729  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L728:
  ; [sparrow-http-http_2.adb:528:10]
  ; IF statement
  ; -- evaluate condition
  %t190 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t191 = load i32, ptr %place_s12432, !range !8
  %index.below.first = icmp slt i32 %t191, 1
  %index.above.last = icmp sgt i32 %t191, 100
  %t194 = or i1 %index.below.first, %index.above.last
  br i1 %t194, label %L731, label %L732, !prof !0
L731:
  br label %L696  ; index check failed
L732:
  %t195 = zext i32 %t191 to i64
  %elt.offset = sub nsw i64 %t195, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t190, i64 %elt.offset  ; &A (I) (composite component)
  %t198 = getelementptr i8, ptr %a.elt.addr, i64 4  ; field
  %t199 = load i8, ptr %t198  ; .Receiving
  %t201 = icmp ne i8 %t199, 0
  %t202 = xor i1 %t201, 1
  %t200 = zext i1 %t202 to i8
  %t203 = icmp ne i8 %t200, 0
  br i1 %t203, label %L733, label %L734  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L733:
  ; [sparrow-http-http_2.adb:529:13]
  ; ASSIGN Refusal :=
  ; bound check omitted: the operands confine the value to Error_Code
  store i32 5, ptr %refusal_s12433  ; assignment
  br label %L730

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:530:10]
L734:
  %t206 = load i8, ptr %flags_s12427
  %t209 = zext i8 %t206 to i32
  %t208 = and i32 %t209, 1
  %t210 = and i32 %t208, 255  ; wrap at the modulus
  %t211 = trunc i32 %t210 to i8
  %t212 = add i32 0, 0
  %t214 = zext i8 %t211 to i32
  %t213 = icmp eq i32 %t214, %t212
  %t215 = zext i1 %t213 to i8
  %t216 = icmp ne i8 %t215, 0
  br i1 %t216, label %L735, label %L736  ; ELSIF cond
L735:
  ; [sparrow-http-http_2.adb:531:13]
  ; ASSIGN Refusal :=
  ; bound check omitted: the operands confine the value to Error_Code
  store i32 1, ptr %refusal_s12433  ; assignment
  br label %L730
L736:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:533:13]
  ; ASSIGN .Block_Is_Trailer :=
  %t220 = getelementptr i8, ptr %this_s12425, i64 20851  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t220  ; assignment
  br label %L730
  ; -- END IF
L730:
  br label %L727

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:535:7]
L729:
  %t222 = load i32, ptr %stream_s12426, !range !8
  %t223 = add i32 0, 2
  %t224 = and i32 %t222, 1  ; mod a power of two
  %t225 = add i32 0, 0
  %t226 = icmp eq i32 %t224, %t225
  %t227 = zext i1 %t226 to i8
  %t228 = icmp ne i8 %t227, 0
  br i1 %t228, label %L737, label %L738  ; ELSIF cond
L737:
  ; [sparrow-http-http_2.adb:536:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12425, i32 1, ptr %output_s12429)
  ; [sparrow-http-http_2.adb:537:10]
  ; RETURN from On_Headers
  ret void

  ; -- ELSIF #2
  ; [sparrow-http-http_2.adb:538:7]
L738:
  %t232 = load i32, ptr %stream_s12426, !range !8
  %t234 = getelementptr i8, ptr %this_s12425, i64 20821  ; field
  %t235 = load i32, ptr %t234  ; .Last_Client_Stream
  %t236 = icmp sle i32 %t232, %t235
  %t237 = zext i1 %t236 to i8
  %t238 = icmp ne i8 %t237, 0
  br i1 %t238, label %L739, label %L740  ; ELSIF cond
L739:
  ; [sparrow-http-http_2.adb:539:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12425, i32 5, ptr %output_s12429)
  ; [sparrow-http-http_2.adb:540:10]
  ; RETURN from On_Headers
  ret void
L740:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:542:10]
  ; ASSIGN .Last_Client_Stream :=
  %t243 = getelementptr i8, ptr %this_s12425, i64 20821  ; field
  %t244 = load i32, ptr %stream_s12426, !range !8
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t244, ptr %t243  ; assignment
  ; [sparrow-http-http_2.adb:543:10]
  ; IF statement
  ; -- evaluate condition
  %t246 = getelementptr i8, ptr %this_s12425, i64 20820  ; field
  %t247 = load i8, ptr %t246  ; .Going_Away
  %t248 = icmp ne i8 %t247, 0
  br label %Lorelse_check744
Lorelse_check744:
  br i1 %t248, label %Lorelse_done743, label %Lorelse_right742
Lorelse_right742:
  %t250 = getelementptr i8, ptr %this_s12425, i64 16407  ; field
  %t251 = load i32, ptr %t250  ; .Open_Count
  %t253 = icmp eq i32 %t251, 100
  %t254 = zext i1 %t253 to i8
  %t255 = icmp ne i8 %t254, 0
  br label %Lorelse_merge745
Lorelse_merge745:
  br label %Lorelse_done743
Lorelse_done743:
  %t256 = phi i1 [ true, %Lorelse_check744 ], [ %t255, %Lorelse_merge745 ]
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L746, label %L747  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L746:
  ; [sparrow-http-http_2.adb:544:13]
  ; ASSIGN Refusal :=
  ; bound check omitted: the operands confine the value to Error_Code
  store i32 7, ptr %refusal_s12433  ; assignment
  br label %L741

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:545:10]
L747:
  %t261 = load i32, ptr %refusal_s12433
  %t263 = icmp eq i32 %t261, 0
  %t264 = zext i1 %t263 to i8
  %t265 = icmp ne i8 %t264, 0
  br i1 %t265, label %L748, label %L749  ; ELSIF cond
L748:
  ; [sparrow-http-http_2.adb:546:13]
  ; FOR Free_Place IN  ... LOOP
  ; -- storage for loop parameter Free_Place
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Free_Place.range.null = icmp sgt i32 1, 100
  br i1 %Free_Place.range.null, label %L753, label %L750, !prof !5  ; -> loop.exit / loop.init
L750:
  store i32 1, ptr %free_place_s12434
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L751
L751:
  %t270 = load i32, ptr %free_place_s12434
  ; [sparrow-http-http_2.adb:547:16]
  ; IF statement
  ; -- evaluate condition
  %t272 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t273 = load i32, ptr %free_place_s12434, !range !9
  %t274 = zext i32 %t273 to i64
  %elt.offset.275 = sub nsw i64 %t274, 1  ; index - A'FIRST
  %a.elt.addr.276 = getelementptr inbounds [110 x i8], ptr %t272, i64 %elt.offset.275  ; &A (I) (composite component)
  %t277 = getelementptr i8, ptr %a.elt.addr.276, i64 0  ; field
  %t278 = load i32, ptr %t277  ; .Id
  %t279 = add i32 0, 0
  %t280 = icmp eq i32 %t278, %t279
  %t281 = zext i1 %t280 to i8
  %t282 = icmp ne i8 %t281, 0
  br i1 %t282, label %L755, label %L756  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L755:
  ; [sparrow-http-http_2.adb:549:19]
  ; ASSIGN .Id :=
  %t284 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t285 = load i32, ptr %free_place_s12434, !range !9
  %t286 = zext i32 %t285 to i64
  %elt.offset.287 = sub nsw i64 %t286, 1  ; index - A'FIRST
  %a.elt.addr.288 = getelementptr inbounds [110 x i8], ptr %t284, i64 %elt.offset.287  ; &A (I) (composite component)
  %t289 = getelementptr i8, ptr %a.elt.addr.288, i64 0  ; field
  %t290 = load i32, ptr %stream_s12426, !range !8
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t290, ptr %t289  ; assignment
  ; [sparrow-http-http_2.adb:550:19]
  ; ASSIGN .Receiving :=
  %t292 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t293 = load i32, ptr %free_place_s12434, !range !9
  %t294 = zext i32 %t293 to i64
  %elt.offset.295 = sub nsw i64 %t294, 1  ; index - A'FIRST
  %a.elt.addr.296 = getelementptr inbounds [110 x i8], ptr %t292, i64 %elt.offset.295  ; &A (I) (composite component)
  %t297 = getelementptr i8, ptr %a.elt.addr.296, i64 4  ; field
  %t298 = load i8, ptr %flags_s12427
  %t301 = zext i8 %t298 to i32
  %t300 = and i32 %t301, 1
  %t302 = and i32 %t300, 255  ; wrap at the modulus
  %t303 = trunc i32 %t302 to i8
  %t304 = add i32 0, 0
  %t306 = zext i8 %t303 to i32
  %t305 = icmp eq i32 %t306, %t304
  %t307 = zext i1 %t305 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t307, ptr %t297  ; assignment
  ; [sparrow-http-http_2.adb:551:19]
  ; ASSIGN .Sending :=
  %t309 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t310 = load i32, ptr %free_place_s12434, !range !9
  %t311 = zext i32 %t310 to i64
  %elt.offset.312 = sub nsw i64 %t311, 1  ; index - A'FIRST
  %a.elt.addr.313 = getelementptr inbounds [110 x i8], ptr %t309, i64 %elt.offset.312  ; &A (I) (composite component)
  %t314 = getelementptr i8, ptr %a.elt.addr.313, i64 5  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t314  ; assignment
  ; [sparrow-http-http_2.adb:552:19]
  ; ASSIGN .Receive_Window :=
  %t317 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t318 = load i32, ptr %free_place_s12434, !range !9
  %t319 = zext i32 %t318 to i64
  %elt.offset.320 = sub nsw i64 %t319, 1  ; index - A'FIRST
  %a.elt.addr.321 = getelementptr inbounds [110 x i8], ptr %t317, i64 %elt.offset.320  ; &A (I) (composite component)
  %t322 = getelementptr i8, ptr %a.elt.addr.321, i64 68  ; field
  ; bound check omitted: the operands confine the value to Long
  %t324 = sext i32 262144 to i64
  store i64 %t324, ptr %t322  ; assignment
  ; [sparrow-http-http_2.adb:553:19]
  ; ASSIGN .Send_Window :=
  %t326 = getelementptr i8, ptr %this_s12425, i64 5407  ; field
  %t327 = load i32, ptr %free_place_s12434, !range !9
  %t328 = zext i32 %t327 to i64
  %elt.offset.329 = sub nsw i64 %t328, 1  ; index - A'FIRST
  %a.elt.addr.330 = getelementptr inbounds [110 x i8], ptr %t326, i64 %elt.offset.329  ; &A (I) (composite component)
  %t331 = getelementptr i8, ptr %a.elt.addr.330, i64 76  ; field
  %t333 = getelementptr i8, ptr %this_s12425, i64 20877  ; field
  %t334 = load i64, ptr %t333  ; .Peer_Initial
  ; bound check omitted: the operands confine the value to Long
  store i64 %t334, ptr %t331  ; assignment
  ; [sparrow-http-http_2.adb:554:19]
  ; ASSIGN .Open_Count :=
  %t336 = getelementptr i8, ptr %this_s12425, i64 16407  ; field
  %t338 = getelementptr i8, ptr %this_s12425, i64 16407  ; field
  %t339 = load i32, ptr %t338  ; .Open_Count
  %t340 = add i32 0, 1
  %t342 = add nsw i32 %t339, %t340  ; wrapping here is erroneous or impossible
  %t345 = icmp sge i32 %t342, 0
  %t346 = icmp sle i32 %t342, 100
  %t347 = and i1 %t345, %t346
  br i1 %t347, label %L758, label %L757, !prof !1
L757:
  br label %L696  ; bound check
L758:
  store i32 %t342, ptr %t336  ; assignment
  ; [sparrow-http-http_2.adb:555:19]
  ; EXIT (innermost loop)
  br label %L753  ; unconditional exit
L756:
  br label %L754
  ; -- END IF
L754:
  br label %L752
L752:
  %Free_Place.at.last = icmp eq i32 %t270, 100
  br i1 %Free_Place.at.last, label %L753, label %L759  ; -> loop.exit / loop.inc
L759:
  %t349 = add nsw i32 %t270, 1
  store i32 %t349, ptr %free_place_s12434
  br label %L751
L753:
  br label %L741
L749:
  br label %L741
  ; -- END IF
L741:
  br label %L727
  ; -- END IF
L727:
  ; [sparrow-http-http_2.adb:561:7]
  ; ASSIGN .Block_Stream :=
  %t351 = getelementptr i8, ptr %this_s12425, i64 20846  ; field
  %t352 = load i32, ptr %stream_s12426, !range !8
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t352, ptr %t351  ; assignment
  ; [sparrow-http-http_2.adb:562:7]
  ; ASSIGN .Block_Ends_Stream :=
  %t354 = getelementptr i8, ptr %this_s12425, i64 20850  ; field
  %t355 = load i8, ptr %flags_s12427
  %t358 = zext i8 %t355 to i32
  %t357 = and i32 %t358, 1
  %t359 = and i32 %t357, 255  ; wrap at the modulus
  %t360 = trunc i32 %t359 to i8
  %t361 = add i32 0, 0
  %t363 = zext i8 %t360 to i32
  %t362 = icmp ne i32 %t363, %t361
  %t364 = zext i1 %t362 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t364, ptr %t354  ; assignment
  ; [sparrow-http-http_2.adb:563:7]
  ; ASSIGN .Block_Ignored :=
  %t366 = getelementptr i8, ptr %this_s12425, i64 20852  ; field
  %t367 = load i32, ptr %refusal_s12433
  %t369 = icmp ne i32 %t367, 0
  %t370 = zext i1 %t369 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t370, ptr %t366  ; assignment
  ; [sparrow-http-http_2.adb:564:7]
  ; IF statement
  ; -- evaluate condition
  %t371 = load i32, ptr %first_s12430, !range !8
  %t372 = load i32, ptr %last_s12431, !range !8
  %t373 = icmp sle i32 %t371, %t372
  %t374 = zext i1 %t373 to i8
  %t375 = icmp ne i8 %t374, 0
  br i1 %t375, label %L761, label %L762  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L761:
  ; [sparrow-http-http_2.adb:565:10]
  ; CALL Add_To_Block
  ; apply Add_To_Block (procedure)
  ; apply Payload (symbol)
  %t377 = load {ptr, ptr}, ptr %payload_s12428
  %a.data = extractvalue {ptr, ptr} %t377, 0
  %a.bounds.379 = extractvalue {ptr, ptr} %t377, 1
  %a1.first.addr.380 = getelementptr inbounds i32, ptr %a.bounds.379, i32 0
  %a1.first.381 = load i32, ptr %a1.first.addr.380
  %a1.last.addr.382 = getelementptr inbounds i32, ptr %a.bounds.379, i32 1
  %a1.last.383 = load i32, ptr %a1.last.addr.382
  %t384 = load i32, ptr %first_s12430, !range !8
  %t385 = load i32, ptr %last_s12431, !range !8
  %t386 = icmp slt i32 %t384, %a1.first.381
  %t387 = icmp sgt i32 %t384, %a1.last.383
  %t388 = or i1 %t386, %t387
  %t389 = icmp slt i32 %t385, %a1.first.381
  %t390 = or i1 %t388, %t389
  %t391 = icmp sgt i32 %t385, %a1.last.383
  %t392 = or i1 %t390, %t391
  %t393 = icmp sle i32 %t384, %t385
  %t394 = and i1 %t392, %t393
  br i1 %t394, label %L763, label %L764, !prof !0
L763:
  br label %L696  ; slice bound outside array
L764:
  %t395 = sub i32 %t384, %a1.first.381
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t395  ; &A (slice'FIRST)
  %a1.first.addr.398 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t384, ptr %a1.first.addr.398
  %a1.last.addr.399 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t385, ptr %a1.last.addr.399
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__http__http_2__add_to_block_s3119287863(ptr %this_s12425, {ptr, ptr} %fat, ptr %output_s12429)
  br label %L760
L762:
  br label %L760
  ; -- END IF
L760:
  ; [sparrow-http-http_2.adb:567:7]
  ; IF statement
  ; -- evaluate condition
  %t404 = getelementptr i8, ptr %this_s12425, i64 20819  ; field
  %t405 = load i8, ptr %t404  ; .Failed
  %t406 = icmp ne i8 %t405, 0
  br i1 %t406, label %L766, label %L767  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L766:
  ; [sparrow-http-http_2.adb:568:10]
  ; RETURN from On_Headers
  ret void
L767:
  br label %L765
  ; -- END IF
L765:
  ; [sparrow-http-http_2.adb:570:7]
  ; IF statement
  ; -- evaluate condition
  %t407 = load i32, ptr %refusal_s12433
  %t409 = icmp ne i32 %t407, 0
  %t410 = zext i1 %t409 to i8
  %t411 = icmp ne i8 %t410, 0
  br i1 %t411, label %L769, label %L770  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L769:
  ; [sparrow-http-http_2.adb:572:10]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t413 = load i32, ptr %stream_s12426, !range !8
  %t414 = load i32, ptr %refusal_s12433
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12425, i32 %t413, i32 %t414, ptr %output_s12429)
  br label %L768
L770:
  br label %L768
  ; -- END IF
L768:
  ; [sparrow-http-http_2.adb:574:7]
  ; IF statement
  ; -- evaluate condition
  %t416 = load i8, ptr %flags_s12427
  %t419 = zext i8 %t416 to i32
  %t418 = and i32 %t419, 4
  %t420 = and i32 %t418, 255  ; wrap at the modulus
  %t421 = trunc i32 %t420 to i8
  %t422 = add i32 0, 0
  %t424 = zext i8 %t421 to i32
  %t423 = icmp ne i32 %t424, %t422
  %t425 = zext i1 %t423 to i8
  %t426 = icmp ne i8 %t425, 0
  br i1 %t426, label %L772, label %L773  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L772:
  ; [sparrow-http-http_2.adb:575:10]
  ; CALL Finish_Block
  ; apply Finish_Block (procedure)
  call void @sparrow__http__http_2__finish_block_s2575740067(ptr %this_s12425, ptr %output_s12429)
  br label %L771
L773:
  br label %L771
  ; -- END IF
L771:
  ret void
}


; ============================================================
; PROCEDURE On_Data
  ; [sparrow-http-http_2.adb:579:4]
; ============================================================
define void @sparrow__http__http_2__on_data_s2430064713(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i8 %p2, {ptr, ptr} %p3, ptr nonnull noalias dereferenceable(21) %p4) {
entry:
  %stream_s12437 = alloca i32
  %flags_s12438 = alloca i8
  %payload_s12439 = alloca {ptr, ptr}
  %first_s12441 = alloca i32
  %last_s12442 = alloca i32
  %place_s12443 = alloca i32
  %credit_s12444 = alloca i64
  %found_s12445 = alloca i32
  %item__renamed_addr_s12446 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.523 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.560 = alloca [2 x i32]  ; bounds for 1 dims
  %t566 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L775, label %L774, !prof !1  ; stack extent probe
L774:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L775
L775:
  %this_s12436 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12437
  store i8 %p2, ptr %flags_s12438
  store {ptr, ptr} %p3, ptr %payload_s12439
  %output_s12440 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:582:7]
  ; VAR First : i32
  %t6 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12441
  ; [sparrow-http-http_2.adb:583:7]
  ; VAR Last : i32
  %t11 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12442
  ; [sparrow-http-http_2.adb:584:7]
  ; VAR Place : i32
  ; [sparrow-http-http_2.adb:586:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load i32, ptr %stream_s12437, !range !8
  %t16 = add i32 0, 0
  %t17 = icmp eq i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L777, label %L778  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L777:
  ; [sparrow-http-http_2.adb:587:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12436, i32 1, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:588:10]
  ; RETURN from On_Data
  ret void
L778:
  br label %L776
  ; -- END IF
L776:
  ; [sparrow-http-http_2.adb:592:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t37 = getelementptr i8, ptr %this_s12436, i64 20853  ; field
  %t38 = load i64, ptr %t37  ; .Receive_Window
  %t39 = icmp sgt i64 %t35, %t38
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L780, label %L781  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L780:
  ; [sparrow-http-http_2.adb:593:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12436, i32 3, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:594:10]
  ; RETURN from On_Data
  ret void
L781:
  br label %L779
  ; -- END IF
L779:
  ; [sparrow-http-http_2.adb:596:7]
  ; ASSIGN .Receive_Window :=
  %t46 = getelementptr i8, ptr %this_s12436, i64 20853  ; field
  %t48 = getelementptr i8, ptr %this_s12436, i64 20853  ; field
  %t49 = load i64, ptr %t48  ; .Receive_Window
  %t51 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.52 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = sext i32 %a1.first.54 to i64
  %t58 = sext i32 %a1.last.56 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t64 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t49, i64 %t62)
  %t65 = extractvalue {i64, i1} %t64, 0
  %t66 = extractvalue {i64, i1} %t64, 1
  br i1 %t66, label %L782, label %L783, !prof !0
L782:
  br label %L784
L784:
  %t67 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t67)  ; arithmetic overflow
  unreachable
L783:
  %t70 = sext i32 -2147483647 to i64
  %t71 = sext i32 2147483647 to i64
  %t72 = icmp sge i64 %t65, %t70
  %t73 = icmp sle i64 %t65, %t71
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L786, label %L785, !prof !1
L785:
  br label %L784  ; bound check
L786:
  store i64 %t65, ptr %t46  ; assignment
  ; [sparrow-http-http_2.adb:597:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:598:10]
  ; CONST Credit : i64
  %t76 = getelementptr i8, ptr %this_s12436, i64 20861  ; field
  %t77 = load i64, ptr %t76  ; .Receive_Credit
  %t79 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.80 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = sext i32 %a1.first.82 to i64
  %t86 = sext i32 %a1.last.84 to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t92 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t77, i64 %t90)
  %t93 = extractvalue {i64, i1} %t92, 0
  %t94 = extractvalue {i64, i1} %t92, 1
  br i1 %t94, label %L787, label %L788, !prof !0
L787:
  br label %L784  ; arithmetic overflow
L788:
  store i64 %t93, ptr %credit_s12444
  ; [sparrow-http-http_2.adb:600:10]
  ; IF statement
  ; -- evaluate condition
  %t95 = load i64, ptr %credit_s12444
  %t96 = add i32 0, 8388608
  %t98 = sext i32 %t96 to i64
  %t97 = icmp sge i64 %t95, %t98
  %t99 = zext i1 %t97 to i8
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L790, label %L791  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L790:
  ; [sparrow-http-http_2.adb:601:13]
  ; CALL Append_Window_Update
  ; apply Append_Window_Update (procedure)
  %t102 = add i32 0, 0
  %t105 = icmp sge i32 %t102, 0
  %t106 = icmp sle i32 %t102, 2147483647
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L793, label %L792, !prof !1
L792:
  br label %L784  ; bound check
L793:
  ; apply POSITIVE (type conversion)
  %t108 = load i64, ptr %credit_s12444
  %t111 = sext i32 1 to i64
  %t112 = sext i32 2147483647 to i64
  %t113 = icmp sge i64 %t108, %t111
  %t114 = icmp sle i64 %t108, %t112
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L795, label %L794, !prof !1
L794:
  br label %L784  ; bound check
L795:
  %t116 = trunc i64 %t108 to i32
  call void @sparrow__http__http_2__append_window_update_s3205220464(ptr %output_s12440, i32 %t102, i32 %t116)
  ; [sparrow-http-http_2.adb:602:13]
  ; ASSIGN .Receive_Window :=
  %t118 = getelementptr i8, ptr %this_s12436, i64 20853  ; field
  %t122 = getelementptr i8, ptr %this_s12436, i64 20853  ; field
  %t123 = load i64, ptr %t122  ; .Receive_Window
  %t124 = load i64, ptr %credit_s12444
  %t126 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t123, i64 %t124)
  %t127 = extractvalue {i64, i1} %t126, 0
  %t128 = extractvalue {i64, i1} %t126, 1
  br i1 %t128, label %L796, label %L797, !prof !0
L796:
  br label %L784  ; arithmetic overflow
L797:
  %t129 = sext i32 2147483647 to i64
  %t130 = icmp slt i64 %t129, %t127
  %t119 = select i1 %t130, i64 %t129, i64 %t127  ; 'MIN
  %t133 = sext i32 -2147483647 to i64
  %t134 = sext i32 2147483647 to i64
  %t135 = icmp sge i64 %t119, %t133
  %t136 = icmp sle i64 %t119, %t134
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L799, label %L798, !prof !1
L798:
  br label %L784  ; bound check
L799:
  store i64 %t119, ptr %t118  ; assignment
  ; [sparrow-http-http_2.adb:603:13]
  ; ASSIGN .Receive_Credit :=
  %t139 = getelementptr i8, ptr %this_s12436, i64 20861  ; field
  %t140 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t141 = sext i32 %t140 to i64
  store i64 %t141, ptr %t139  ; assignment
  br label %L789
L791:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:605:13]
  ; ASSIGN .Receive_Credit :=
  %t143 = getelementptr i8, ptr %this_s12436, i64 20861  ; field
  %t144 = load i64, ptr %credit_s12444
  %t147 = sext i32 0 to i64
  %t148 = sext i32 8388608 to i64
  %t149 = icmp sge i64 %t144, %t147
  %t150 = icmp sle i64 %t144, %t148
  %t151 = and i1 %t149, %t150
  br i1 %t151, label %L801, label %L800, !prof !1
L800:
  br label %L784  ; bound check
L801:
  store i64 %t144, ptr %t143  ; assignment
  br label %L789
  ; -- END IF
L789:
  ; [sparrow-http-http_2.adb:609:7]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i8, ptr %flags_s12438
  %t155 = zext i8 %t152 to i32
  %t154 = and i32 %t155, 8
  %t156 = and i32 %t154, 255  ; wrap at the modulus
  %t157 = trunc i32 %t156 to i8
  %t158 = add i32 0, 0
  %t160 = zext i8 %t157 to i32
  %t159 = icmp ne i32 %t160, %t158
  %t161 = zext i1 %t159 to i8
  %t162 = icmp ne i8 %t161, 0
  br i1 %t162, label %L803, label %L804  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L803:
  ; [sparrow-http-http_2.adb:610:10]
  ; IF statement
  ; -- evaluate condition
  %t164 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.165 = extractvalue {ptr, ptr} %t164, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = sext i32 %a1.first.167 to i64
  %t171 = sext i32 %a1.last.169 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = add i32 0, 0
  %t178 = sext i32 %t176 to i64
  %t177 = icmp eq i64 %t175, %t178
  %t179 = zext i1 %t177 to i8
  %t180 = icmp ne i8 %t179, 0
  br label %Lorelse_check808
Lorelse_check808:
  br i1 %t180, label %Lorelse_done807, label %Lorelse_right806
Lorelse_right806:
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t181 = load {ptr, ptr}, ptr %payload_s12439
  %t182 = load i32, ptr %first_s12441, !range !8
  %t185 = icmp sge i32 %t182, 1
  %t186 = icmp sle i32 %t182, 2147483647
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L810, label %L809, !prof !1
L809:
  br label %L784  ; bound check
L810:
  %t188 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t181, i32 %t182)
  ; bound check omitted: the operands confine the value to NATURAL
  %t189 = zext i8 %t188 to i32
  %t191 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.192 = extractvalue {ptr, ptr} %t191, 1
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.192, i32 0
  %a1.first.194 = load i32, ptr %a1.first.addr.193
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.192, i32 1
  %a1.last.196 = load i32, ptr %a1.last.addr.195
  %t197 = sext i32 %a1.first.194 to i64
  %t198 = sext i32 %a1.last.196 to i64
  %t199 = sub i64 %t198, %t197
  %t200 = add i64 %t199, 1
  %t201 = icmp sgt i64 %t197, %t198
  %t202 = select i1 %t201, i64 0, i64 %t200
  %t204 = sext i32 %t189 to i64
  %t203 = icmp sge i64 %t204, %t202
  %t205 = zext i1 %t203 to i8
  %t206 = icmp ne i8 %t205, 0
  br label %Lorelse_merge811
Lorelse_merge811:
  br label %Lorelse_done807
Lorelse_done807:
  %t207 = phi i1 [ true, %Lorelse_check808 ], [ %t206, %Lorelse_merge811 ]
  %t208 = zext i1 %t207 to i8
  %t209 = icmp ne i8 %t208, 0
  br i1 %t209, label %L812, label %L813  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L812:
  ; [sparrow-http-http_2.adb:611:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12436, i32 1, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:612:13]
  ; RETURN from On_Data
  ret void
L813:
  br label %L805
  ; -- END IF
L805:
  ; [sparrow-http-http_2.adb:614:10]
  ; ASSIGN Last :=
  %t213 = load i32, ptr %last_s12442, !range !8
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t214 = load {ptr, ptr}, ptr %payload_s12439
  %t215 = load i32, ptr %first_s12441, !range !8
  %t218 = icmp sge i32 %t215, 1
  %t219 = icmp sle i32 %t215, 2147483647
  %t220 = and i1 %t218, %t219
  br i1 %t220, label %L815, label %L814, !prof !1
L814:
  br label %L784  ; bound check
L815:
  %t221 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t214, i32 %t215)
  ; bound check omitted: the operands confine the value to NATURAL
  %t222 = zext i8 %t221 to i32
  %t224 = sub nsw i32 %t213, %t222  ; wrapping here is erroneous or impossible
  %t228 = icmp sge i32 %t224, 0
  %t229 = icmp sle i32 %t224, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L817, label %L816, !prof !1
L816:
  br label %L784  ; bound check
L817:
  store i32 %t224, ptr %last_s12442  ; assignment
  ; [sparrow-http-http_2.adb:615:10]
  ; ASSIGN First :=
  %t231 = load i32, ptr %first_s12441, !range !8
  %t232 = add i32 0, 1
  %t234 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t231, i32 %t232)
  %t235 = extractvalue {i32, i1} %t234, 0
  %t236 = extractvalue {i32, i1} %t234, 1
  br i1 %t236, label %L818, label %L819, !prof !0
L818:
  br label %L784  ; arithmetic overflow
L819:
  %t240 = icmp sge i32 %t235, 0
  %t241 = icmp sle i32 %t235, 2147483647
  %t242 = and i1 %t240, %t241
  br i1 %t242, label %L821, label %L820, !prof !1
L820:
  br label %L784  ; bound check
L821:
  store i32 %t235, ptr %first_s12441  ; assignment
  br label %L802
L804:
  br label %L802
  ; -- END IF
L802:
  ; [sparrow-http-http_2.adb:618:7]
  ; ASSIGN Place :=
  ; apply Find (function)
  %t244 = load i32, ptr %stream_s12437, !range !8
  %t245 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12436, i32 %t244)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t245, ptr %place_s12443  ; assignment
  ; [sparrow-http-http_2.adb:619:7]
  ; IF statement
  ; -- evaluate condition
  %t247 = load i32, ptr %place_s12443, !range !8
  %t248 = add i32 0, 0
  %t249 = icmp eq i32 %t247, %t248
  %t250 = zext i1 %t249 to i8
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L823, label %L824  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L823:
  ; [sparrow-http-http_2.adb:620:10]
  ; IF statement
  ; -- evaluate condition
  %t252 = load i32, ptr %stream_s12437, !range !8
  %t254 = getelementptr i8, ptr %this_s12436, i64 20821  ; field
  %t255 = load i32, ptr %t254  ; .Last_Client_Stream
  %t256 = icmp sgt i32 %t252, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L826, label %L827  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L826:
  ; [sparrow-http-http_2.adb:621:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12436, i32 1, ptr %output_s12440)
  br label %L825
L827:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:623:13]
  ; CALL Append_Reset
  ; apply Append_Reset (procedure)
  %t263 = load i32, ptr %stream_s12437, !range !8
  call void @sparrow__http__http_2__append_reset_s3145564745(ptr %output_s12440, i32 %t263, i32 5)
  br label %L825
  ; -- END IF
L825:
  ; [sparrow-http-http_2.adb:625:10]
  ; RETURN from On_Data
  ret void
L824:
  br label %L822
  ; -- END IF
L822:
  ; [sparrow-http-http_2.adb:628:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:629:10]
  ; CONST Found : i32
  %t265 = load i32, ptr %place_s12443, !range !8
  %t268 = icmp sge i32 %t265, 1
  %t269 = icmp sle i32 %t265, 100
  %t270 = and i1 %t268, %t269
  br i1 %t270, label %L829, label %L828, !prof !1
L828:
  br label %L784  ; bound check
L829:
  store i32 %t265, ptr %found_s12445
  %t272 = getelementptr i8, ptr %this_s12436, i64 5407  ; field
  %t273 = load i32, ptr %found_s12445, !range !9
  %t274 = zext i32 %t273 to i64
  %elt.offset = sub nsw i64 %t274, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t272, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12446
  ; [sparrow-http-http_2.adb:632:10]
  ; IF statement
  ; -- evaluate condition
  %t277 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t278 = getelementptr i8, ptr %t277, i64 4  ; field
  %t279 = load i8, ptr %t278  ; .Receiving
  %t281 = icmp ne i8 %t279, 0
  %t282 = xor i1 %t281, 1
  %t280 = zext i1 %t282 to i8
  %t283 = icmp ne i8 %t280, 0
  br i1 %t283, label %L831, label %L832  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L831:
  ; [sparrow-http-http_2.adb:633:13]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t285 = load i32, ptr %stream_s12437, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12436, i32 %t285, i32 5, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:634:13]
  ; RETURN from On_Data
  ret void
L832:
  br label %L830
  ; -- END IF
L830:
  ; [sparrow-http-http_2.adb:636:10]
  ; IF statement
  ; -- evaluate condition
  %t289 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.290 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 0
  %a1.first.292 = load i32, ptr %a1.first.addr.291
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.294 = load i32, ptr %a1.last.addr.293
  %t295 = sext i32 %a1.first.292 to i64
  %t296 = sext i32 %a1.last.294 to i64
  %t297 = sub i64 %t296, %t295
  %t298 = add i64 %t297, 1
  %t299 = icmp sgt i64 %t295, %t296
  %t300 = select i1 %t299, i64 0, i64 %t298
  %t301 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t302 = getelementptr i8, ptr %t301, i64 68  ; field
  %t303 = load i64, ptr %t302  ; .Receive_Window
  %t304 = icmp sgt i64 %t300, %t303
  %t305 = zext i1 %t304 to i8
  %t306 = icmp ne i8 %t305, 0
  br i1 %t306, label %L834, label %L835  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L834:
  ; [sparrow-http-http_2.adb:637:13]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t308 = load i32, ptr %stream_s12437, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12436, i32 %t308, i32 3, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:638:13]
  ; RETURN from On_Data
  ret void
L835:
  br label %L833
  ; -- END IF
L833:
  ; [sparrow-http-http_2.adb:640:10]
  ; ASSIGN .Receive_Window :=
  %t311 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t312 = getelementptr i8, ptr %t311, i64 68  ; field
  %t313 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t314 = getelementptr i8, ptr %t313, i64 68  ; field
  %t315 = load i64, ptr %t314  ; .Receive_Window
  %t317 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.318 = extractvalue {ptr, ptr} %t317, 1
  %a1.first.addr.319 = getelementptr inbounds i32, ptr %a.bounds.318, i32 0
  %a1.first.320 = load i32, ptr %a1.first.addr.319
  %a1.last.addr.321 = getelementptr inbounds i32, ptr %a.bounds.318, i32 1
  %a1.last.322 = load i32, ptr %a1.last.addr.321
  %t323 = sext i32 %a1.first.320 to i64
  %t324 = sext i32 %a1.last.322 to i64
  %t325 = sub i64 %t324, %t323
  %t326 = add i64 %t325, 1
  %t327 = icmp sgt i64 %t323, %t324
  %t328 = select i1 %t327, i64 0, i64 %t326
  %t330 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t315, i64 %t328)
  %t331 = extractvalue {i64, i1} %t330, 0
  %t332 = extractvalue {i64, i1} %t330, 1
  br i1 %t332, label %L836, label %L837, !prof !0
L836:
  br label %L784  ; arithmetic overflow
L837:
  %t335 = sext i32 -2147483647 to i64
  %t336 = sext i32 2147483647 to i64
  %t337 = icmp sge i64 %t331, %t335
  %t338 = icmp sle i64 %t331, %t336
  %t339 = and i1 %t337, %t338
  br i1 %t339, label %L839, label %L838, !prof !1
L838:
  br label %L784  ; bound check
L839:
  store i64 %t331, ptr %t312  ; assignment
  ; [sparrow-http-http_2.adb:641:10]
  ; IF statement
  ; -- evaluate condition
  %t340 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t341 = getelementptr i8, ptr %t340, i64 60  ; field
  %t342 = load i64, ptr %t341  ; .Received_Total
  %t343 = add i64 0, 4611686018427387904  ; Last'LAST
  %t346 = sext i32 16384 to i64
  %t347 = sub nsw i64 %t343, %t346  ; wrapping here is erroneous or impossible
  %t348 = icmp sgt i64 %t342, %t347
  %t349 = zext i1 %t348 to i8
  %t350 = icmp ne i8 %t349, 0
  br i1 %t350, label %L841, label %L842  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L841:
  ; [sparrow-http-http_2.adb:642:13]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t352 = load i32, ptr %stream_s12437, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12436, i32 %t352, i32 1, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:643:13]
  ; RETURN from On_Data
  ret void
L842:
  br label %L840
  ; -- END IF
L840:
  ; [sparrow-http-http_2.adb:645:10]
  ; ASSIGN .Received_Total :=
  %t355 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t356 = getelementptr i8, ptr %t355, i64 60  ; field
  %t357 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t358 = getelementptr i8, ptr %t357, i64 60  ; field
  %t359 = load i64, ptr %t358  ; .Received_Total
  ; apply Long (type conversion)
  %t360 = load i32, ptr %last_s12442, !range !8
  %t361 = load i32, ptr %first_s12441, !range !8
  %t363 = sub nsw i32 %t360, %t361  ; wrapping here is erroneous or impossible
  %t364 = add i32 0, 1
  %t366 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t363, i32 %t364)
  %t367 = extractvalue {i32, i1} %t366, 0
  %t368 = extractvalue {i32, i1} %t366, 1
  br i1 %t368, label %L843, label %L844, !prof !0
L843:
  br label %L784  ; arithmetic overflow
L844:
  ; bound check omitted: the operands confine the value to Long
  %t369 = sext i32 %t367 to i64
  %t371 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t359, i64 %t369)
  %t372 = extractvalue {i64, i1} %t371, 0
  %t373 = extractvalue {i64, i1} %t371, 1
  br i1 %t373, label %L845, label %L846, !prof !0
L845:
  br label %L784  ; arithmetic overflow
L846:
  %t376 = sext i32 0 to i64
  %t377 = icmp sge i64 %t372, %t376
  %t378 = icmp sle i64 %t372, 4611686018427387904
  %t379 = and i1 %t377, %t378
  br i1 %t379, label %L848, label %L847, !prof !1
L847:
  br label %L784  ; bound check
L848:
  store i64 %t372, ptr %t356  ; assignment
  ; [sparrow-http-http_2.adb:646:10]
  ; IF statement
  ; -- evaluate condition
  %t380 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t381 = getelementptr i8, ptr %t380, i64 52  ; field
  %t382 = load i64, ptr %t381  ; .Declared_Length
  %t383 = add i32 0, 0
  %t385 = sext i32 %t383 to i64
  %t384 = icmp sge i64 %t382, %t385
  %t386 = zext i1 %t384 to i8
  %t387 = icmp ne i8 %t386, 0
  br label %Landthen_check852
Landthen_check852:
  br i1 %t387, label %Landthen_right850, label %Landthen_done851
Landthen_right850:
  %t388 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t389 = getelementptr i8, ptr %t388, i64 60  ; field
  %t390 = load i64, ptr %t389  ; .Received_Total
  %t391 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t392 = getelementptr i8, ptr %t391, i64 52  ; field
  %t393 = load i64, ptr %t392  ; .Declared_Length
  %t394 = icmp sgt i64 %t390, %t393
  %t395 = zext i1 %t394 to i8
  %t396 = icmp ne i8 %t395, 0
  br label %Landthen_merge853
Landthen_merge853:
  br label %Landthen_done851
Landthen_done851:
  %t397 = phi i1 [ false, %Landthen_check852 ], [ %t396, %Landthen_merge853 ]
  %t398 = zext i1 %t397 to i8
  %t399 = icmp ne i8 %t398, 0
  br i1 %t399, label %L854, label %L855  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L854:
  ; [sparrow-http-http_2.adb:647:13]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t401 = load i32, ptr %stream_s12437, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12436, i32 %t401, i32 1, ptr %output_s12440)
  ; [sparrow-http-http_2.adb:648:13]
  ; RETURN from On_Data
  ret void
L855:
  br label %L849
  ; -- END IF
L849:
  ; [sparrow-http-http_2.adb:651:10]
  ; IF statement
  ; -- evaluate condition
  %t404 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t405 = getelementptr i8, ptr %t404, i64 8  ; field
  %t406 = load i8, ptr %t405  ; .Discarding
  %t408 = icmp ne i8 %t406, 0
  %t409 = xor i1 %t408, 1
  %t407 = zext i1 %t409 to i8
  %t410 = icmp ne i8 %t407, 0
  br i1 %t410, label %L857, label %L858  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L857:
  ; [sparrow-http-http_2.adb:652:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t411 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t412 = getelementptr i8, ptr %t411, i64 9  ; field
  %t413 = load i8, ptr %t412  ; .Handling
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t413, label %L859 [ i8 1, label %L860 i8 0, label %L861 i8 2, label %L862 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L860)
L860:
  ; [sparrow-http-http_2.adb:654:19]
  ; IF statement
  ; -- evaluate condition
  %t414 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t415 = getelementptr i8, ptr %t414, i64 60  ; field
  %t416 = load i64, ptr %t415  ; .Received_Total
  ; apply Long (type conversion)
  %t418 = getelementptr i8, ptr %this_s12436, i64 0  ; field
  %t419 = getelementptr i8, ptr %t418, i64 4  ; field
  %t420 = load i32, ptr %t419  ; .Max_Body_Length
  ; bound check omitted: the operands confine the value to Long
  %t421 = sext i32 %t420 to i64
  %t422 = icmp sgt i64 %t416, %t421
  %t423 = zext i1 %t422 to i8
  %t424 = icmp ne i8 %t423, 0
  br i1 %t424, label %L864, label %L865  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L864:
  ; [sparrow-http-http_2.adb:655:22]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t426 = load i32, ptr %place_s12443, !range !8
  %t429 = icmp sge i32 %t426, 1
  %t430 = icmp sle i32 %t426, 100
  %t431 = and i1 %t429, %t430
  br i1 %t431, label %L867, label %L866, !prof !1
L866:
  br label %L784  ; bound check
L867:
  call void @sparrow__http__http_2__refuse_s2309721709(ptr %this_s12436, i32 %t426, i16 413, ptr %output_s12440)
  br label %L863
L865:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:657:22]
  ; CALL Append
  ; apply Append (procedure)
  %t434 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t435 = getelementptr i8, ptr %t434, i64 31  ; field
  ; apply Payload (symbol)
  %t436 = load {ptr, ptr}, ptr %payload_s12439
  %a.data = extractvalue {ptr, ptr} %t436, 0
  %a.bounds.438 = extractvalue {ptr, ptr} %t436, 1
  %a1.first.addr.439 = getelementptr inbounds i32, ptr %a.bounds.438, i32 0
  %a1.first.440 = load i32, ptr %a1.first.addr.439
  %a1.last.addr.441 = getelementptr inbounds i32, ptr %a.bounds.438, i32 1
  %a1.last.442 = load i32, ptr %a1.last.addr.441
  %t443 = load i32, ptr %first_s12441, !range !8
  %t444 = load i32, ptr %last_s12442, !range !8
  %t445 = icmp slt i32 %t443, %a1.first.440
  %t446 = icmp sgt i32 %t443, %a1.last.442
  %t447 = or i1 %t445, %t446
  %t448 = icmp slt i32 %t444, %a1.first.440
  %t449 = or i1 %t447, %t448
  %t450 = icmp sgt i32 %t444, %a1.last.442
  %t451 = or i1 %t449, %t450
  %t452 = icmp sle i32 %t443, %t444
  %t453 = and i1 %t451, %t452
  br i1 %t453, label %L868, label %L869, !prof !0
L868:
  br label %L784  ; slice bound outside array
L869:
  %t454 = sub i32 %t443, %a1.first.440
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t454  ; &A (slice'FIRST)
  %a1.first.addr.457 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t443, ptr %a1.first.addr.457
  %a1.last.addr.458 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t444, ptr %a1.last.addr.458
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t435, {ptr, ptr} %fat)
  ; [sparrow-http-http_2.adb:658:22]
  ; IF statement
  ; -- evaluate condition
  %t461 = load i8, ptr %flags_s12438
  %t464 = zext i8 %t461 to i32
  %t463 = and i32 %t464, 1
  %t465 = and i32 %t463, 255  ; wrap at the modulus
  %t466 = trunc i32 %t465 to i8
  %t467 = add i32 0, 0
  %t469 = zext i8 %t466 to i32
  %t468 = icmp eq i32 %t469, %t467
  %t470 = zext i1 %t468 to i8
  %t471 = icmp ne i8 %t470, 0
  br i1 %t471, label %L871, label %L872  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L871:
  ; [sparrow-http-http_2.adb:659:25]
  ; CALL Credit_Stream
  ; apply Credit_Stream (procedure)
  %t473 = load i32, ptr %place_s12443, !range !8
  %t476 = icmp sge i32 %t473, 1
  %t477 = icmp sle i32 %t473, 100
  %t478 = and i1 %t476, %t477
  br i1 %t478, label %L874, label %L873, !prof !1
L873:
  br label %L784  ; bound check
L874:
  %t480 = load {ptr, ptr}, ptr %payload_s12439
  %a.bounds.481 = extractvalue {ptr, ptr} %t480, 1
  %a1.first.addr.482 = getelementptr inbounds i32, ptr %a.bounds.481, i32 0
  %a1.first.483 = load i32, ptr %a1.first.addr.482
  %a1.last.addr.484 = getelementptr inbounds i32, ptr %a.bounds.481, i32 1
  %a1.last.485 = load i32, ptr %a1.last.addr.484
  %t486 = sext i32 %a1.first.483 to i64
  %t487 = sext i32 %a1.last.485 to i64
  %t488 = sub i64 %t487, %t486
  %t489 = add i64 %t488, 1
  %t490 = icmp sgt i64 %t486, %t487
  %t491 = select i1 %t490, i64 0, i64 %t489
  %t494 = sext i32 0 to i64
  %t495 = sext i32 2147483647 to i64
  %t496 = icmp sge i64 %t491, %t494
  %t497 = icmp sle i64 %t491, %t495
  %t498 = and i1 %t496, %t497
  br i1 %t498, label %L876, label %L875, !prof !1
L875:
  br label %L784  ; bound check
L876:
  %t499 = trunc i64 %t491 to i32
  call void @sparrow__http__http_2__credit_stream_s2813422029(ptr %this_s12436, i32 %t473, i32 %t499, ptr %output_s12440)
  br label %L870
L872:
  br label %L870
  ; -- END IF
L870:
  br label %L863
  ; -- END IF
L863:
  br label %L859
  ; -- alternative #2 body (L861)
L861:
  ; [sparrow-http-http_2.adb:663:19]
  ; CALL Append
  ; apply Append (procedure)
  %t501 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t502 = getelementptr i8, ptr %t501, i64 31  ; field
  ; apply Payload (symbol)
  %t503 = load {ptr, ptr}, ptr %payload_s12439
  %a.data.504 = extractvalue {ptr, ptr} %t503, 0
  %a.bounds.505 = extractvalue {ptr, ptr} %t503, 1
  %a1.first.addr.506 = getelementptr inbounds i32, ptr %a.bounds.505, i32 0
  %a1.first.507 = load i32, ptr %a1.first.addr.506
  %a1.last.addr.508 = getelementptr inbounds i32, ptr %a.bounds.505, i32 1
  %a1.last.509 = load i32, ptr %a1.last.addr.508
  %t510 = load i32, ptr %first_s12441, !range !8
  %t511 = load i32, ptr %last_s12442, !range !8
  %t512 = icmp slt i32 %t510, %a1.first.507
  %t513 = icmp sgt i32 %t510, %a1.last.509
  %t514 = or i1 %t512, %t513
  %t515 = icmp slt i32 %t511, %a1.first.507
  %t516 = or i1 %t514, %t515
  %t517 = icmp sgt i32 %t511, %a1.last.509
  %t518 = or i1 %t516, %t517
  %t519 = icmp sle i32 %t510, %t511
  %t520 = and i1 %t518, %t519
  br i1 %t520, label %L877, label %L878, !prof !0
L877:
  br label %L784  ; slice bound outside array
L878:
  %t521 = sub i32 %t510, %a1.first.507
  %slice.data.522 = getelementptr inbounds [1 x i8], ptr %a.data.504, i32 %t521  ; &A (slice'FIRST)
  %a1.first.addr.524 = getelementptr inbounds i32, ptr %a.bounds.slot.523, i32 0
  store i32 %t510, ptr %a1.first.addr.524
  %a1.last.addr.525 = getelementptr inbounds i32, ptr %a.bounds.slot.523, i32 1
  store i32 %t511, ptr %a1.last.addr.525
  %fat.data.526 = insertvalue {ptr, ptr} undef, ptr %slice.data.522, 0
  %fat.527 = insertvalue {ptr, ptr} %fat.data.526, ptr %a.bounds.slot.523, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t502, {ptr, ptr} %fat.527)
  br label %L859
  ; -- alternative #3 body (L862)
L862:
  ; [sparrow-http-http_2.adb:665:19]
  ; IF statement
  ; -- evaluate condition
  %t528 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t529 = getelementptr i8, ptr %t528, i64 60  ; field
  %t530 = load i64, ptr %t529  ; .Received_Total
  %t532 = getelementptr i8, ptr %this_s12436, i64 0  ; field
  %t533 = getelementptr i8, ptr %t532, i64 8  ; field
  %t534 = load i64, ptr %t533  ; .Max_Streamed_Length
  %t535 = icmp sle i64 %t530, %t534
  %t536 = zext i1 %t535 to i8
  %t537 = icmp ne i8 %t536, 0
  br i1 %t537, label %L880, label %L881  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L880:
  ; [sparrow-http-http_2.adb:666:22]
  ; CALL Append
  ; apply Append (procedure)
  %t538 = load ptr, ptr %item__renamed_addr_s12446  ; renamed address
  %t539 = getelementptr i8, ptr %t538, i64 31  ; field
  ; apply Payload (symbol)
  %t540 = load {ptr, ptr}, ptr %payload_s12439
  %a.data.541 = extractvalue {ptr, ptr} %t540, 0
  %a.bounds.542 = extractvalue {ptr, ptr} %t540, 1
  %a1.first.addr.543 = getelementptr inbounds i32, ptr %a.bounds.542, i32 0
  %a1.first.544 = load i32, ptr %a1.first.addr.543
  %a1.last.addr.545 = getelementptr inbounds i32, ptr %a.bounds.542, i32 1
  %a1.last.546 = load i32, ptr %a1.last.addr.545
  %t547 = load i32, ptr %first_s12441, !range !8
  %t548 = load i32, ptr %last_s12442, !range !8
  %t549 = icmp slt i32 %t547, %a1.first.544
  %t550 = icmp sgt i32 %t547, %a1.last.546
  %t551 = or i1 %t549, %t550
  %t552 = icmp slt i32 %t548, %a1.first.544
  %t553 = or i1 %t551, %t552
  %t554 = icmp sgt i32 %t548, %a1.last.546
  %t555 = or i1 %t553, %t554
  %t556 = icmp sle i32 %t547, %t548
  %t557 = and i1 %t555, %t556
  br i1 %t557, label %L882, label %L883, !prof !0
L882:
  br label %L784  ; slice bound outside array
L883:
  %t558 = sub i32 %t547, %a1.first.544
  %slice.data.559 = getelementptr inbounds [1 x i8], ptr %a.data.541, i32 %t558  ; &A (slice'FIRST)
  %a1.first.addr.561 = getelementptr inbounds i32, ptr %a.bounds.slot.560, i32 0
  store i32 %t547, ptr %a1.first.addr.561
  %a1.last.addr.562 = getelementptr inbounds i32, ptr %a.bounds.slot.560, i32 1
  store i32 %t548, ptr %a1.last.addr.562
  %fat.data.563 = insertvalue {ptr, ptr} undef, ptr %slice.data.559, 0
  %fat.564 = insertvalue {ptr, ptr} %fat.data.563, ptr %a.bounds.slot.560, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t539, {ptr, ptr} %fat.564)
  br label %L879
L881:
  br label %L879
  ; -- END IF
L879:
  ; [sparrow-http-http_2.adb:668:19]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t567 = getelementptr i8, ptr %t566, i64 0  ; field
  store i8 4, ptr %t567
  %t569 = getelementptr i8, ptr %t566, i64 1  ; field
  %t570 = load i32, ptr %place_s12443, !range !8
  %t573 = icmp sge i32 %t570, 1
  %t574 = icmp sle i32 %t570, 100
  %t575 = and i1 %t573, %t574
  br i1 %t575, label %L885, label %L884, !prof !1
L884:
  br label %L784  ; bound check
L885:
  store i32 %t570, ptr %t569
  %t576 = getelementptr i8, ptr %t566, i64 5  ; field
  %t577 = load i32, ptr %stream_s12437, !range !8
  store i32 %t577, ptr %t576
  %t578 = getelementptr i8, ptr %t566, i64 9  ; field
  store i16 200, ptr %t578
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12436, ptr %t566, ptr %output_s12440)
  br label %L859
  ; -- END CASE (L859)
L859:
  br label %L856
L858:
  br label %L856
  ; -- END IF
L856:
  ; [sparrow-http-http_2.adb:672:7]
  ; IF statement
  ; -- evaluate condition
  %t581 = load i8, ptr %flags_s12438
  %t584 = zext i8 %t581 to i32
  %t583 = and i32 %t584, 1
  %t585 = and i32 %t583, 255  ; wrap at the modulus
  %t586 = trunc i32 %t585 to i8
  %t587 = add i32 0, 0
  %t589 = zext i8 %t586 to i32
  %t588 = icmp ne i32 %t589, %t587
  %t590 = zext i1 %t588 to i8
  %t591 = icmp ne i8 %t590, 0
  br label %Landthen_check889
Landthen_check889:
  br i1 %t591, label %Landthen_right887, label %Landthen_done888
Landthen_right887:
  ; apply Find (function)
  %t593 = load i32, ptr %stream_s12437, !range !8
  %t594 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12436, i32 %t593)
  %t595 = load i32, ptr %place_s12443, !range !8
  %t596 = icmp eq i32 %t594, %t595
  %t597 = zext i1 %t596 to i8
  %t598 = icmp ne i8 %t597, 0
  br label %Landthen_merge890
Landthen_merge890:
  br label %Landthen_done888
Landthen_done888:
  %t599 = phi i1 [ false, %Landthen_check889 ], [ %t598, %Landthen_merge890 ]
  %t600 = zext i1 %t599 to i8
  %t601 = icmp ne i8 %t600, 0
  br i1 %t601, label %L891, label %L892  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L891:
  ; [sparrow-http-http_2.adb:673:10]
  ; CALL End_Request
  ; apply End_Request (procedure)
  %t603 = load i32, ptr %place_s12443, !range !8
  %t606 = icmp sge i32 %t603, 1
  %t607 = icmp sle i32 %t603, 100
  %t608 = and i1 %t606, %t607
  br i1 %t608, label %L894, label %L893, !prof !1
L893:
  br label %L784  ; bound check
L894:
  call void @sparrow__http__http_2__end_request_s3014758914(ptr %this_s12436, i32 %t603, ptr %output_s12440)
  br label %L886
L892:
  br label %L886
  ; -- END IF
L886:
  ret void
}


; ============================================================
; PROCEDURE On_Settings
  ; [sparrow-http-http_2.adb:677:4]
; ============================================================
define void @sparrow__http__http_2__on_settings_s4045957287(ptr nonnull noalias nocapture dereferenceable(20901) %p0, i8 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %flags_s12450 = alloca i8
  %payload_s12451 = alloca {ptr, ptr}
  %entry_index_s12453 = alloca i32  ; loop parameter
  %position_s12454 = alloca i32
  %identifier_s12455 = alloca i32
  %value_s12456 = alloca i32
  %difference_s12457 = alloca i64
  %place_s12458 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L896, label %L895, !prof !1  ; stack extent probe
L895:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L896
L896:
  %this_s12449 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %flags_s12450
  store {ptr, ptr} %p2, ptr %payload_s12451
  %output_s12452 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:680:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %flags_s12450
  %t8 = zext i8 %t5 to i32
  %t7 = and i32 %t8, 1
  %t9 = and i32 %t7, 255  ; wrap at the modulus
  %t10 = trunc i32 %t9 to i8
  %t11 = add i32 0, 0
  %t13 = zext i8 %t10 to i32
  %t12 = icmp ne i32 %t13, %t11
  %t14 = zext i1 %t12 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L898, label %L899  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L898:
  ; [sparrow-http-http_2.adb:681:10]
  ; IF statement
  ; -- evaluate condition
  %t17 = load {ptr, ptr}, ptr %payload_s12451
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = add i32 0, 0
  %t31 = sext i32 %t29 to i64
  %t30 = icmp ne i64 %t28, %t31
  %t32 = zext i1 %t30 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L901, label %L902  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L901:
  ; [sparrow-http-http_2.adb:682:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 6, ptr %output_s12452)
  br label %L900
L902:
  br label %L900
  ; -- END IF
L900:
  ; [sparrow-http-http_2.adb:684:10]
  ; RETURN from On_Settings
  ret void
L899:
  br label %L897
  ; -- END IF
L897:
  ; [sparrow-http-http_2.adb:686:7]
  ; IF statement
  ; -- evaluate condition
  %t38 = load {ptr, ptr}, ptr %payload_s12451
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %t44 = sext i32 %a1.first.41 to i64
  %t45 = sext i32 %a1.last.43 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = add i32 0, 6
  %t52 = sext i32 %t50 to i64
  %t53 = ashr i64 %t49, 63  ; all ones when the dividend is negative
  %t54 = xor i64 %t49, %t53  ; reflect a negative dividend
  %t55 = udiv i64 %t54, 6
  %t56 = xor i64 %t55, %t53  ; floor quotient
  %t57 = mul i64 %t56, 6
  %t51 = sub i64 %t49, %t57
  %t58 = add i32 0, 0
  %t60 = sext i32 %t58 to i64
  %t59 = icmp ne i64 %t51, %t60
  %t61 = zext i1 %t59 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L904, label %L905  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L904:
  ; [sparrow-http-http_2.adb:687:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 6, ptr %output_s12452)
  ; [sparrow-http-http_2.adb:688:10]
  ; RETURN from On_Settings
  ret void
L905:
  br label %L903
  ; -- END IF
L903:
  ; [sparrow-http-http_2.adb:690:7]
  ; FOR Entry_Index IN  ... LOOP
  ; -- storage for loop parameter Entry_Index
  ; -- compute range bounds
  %t66 = add i32 0, 0
  %t68 = load {ptr, ptr}, ptr %payload_s12451
  %a.bounds.69 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = sext i32 %a1.first.71 to i64
  %t75 = sext i32 %a1.last.73 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i32 0, 6
  %t82 = sext i32 %t80 to i64
  %t81 = sdiv i64 %t79, %t82
  %t83 = add i32 0, 1
  %t85 = sext i32 %t83 to i64
  %t86 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t81, i64 %t85)
  %t87 = extractvalue {i64, i1} %t86, 0
  %t88 = extractvalue {i64, i1} %t86, 1
  br i1 %t88, label %L906, label %L907, !prof !0
L906:
  br label %L908
L908:
  %t89 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t89)  ; arithmetic overflow
  unreachable
L907:
  %t92 = sext i32 -2147483648 to i64
  %t93 = sext i32 2147483647 to i64
  %t94 = icmp sge i64 %t87, %t92
  %t95 = icmp sle i64 %t87, %t93
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L910, label %L909, !prof !1
L909:
  br label %L908  ; bound check
L910:
  %t97 = trunc i64 %t87 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Entry_Index.range.null = icmp sgt i32 %t66, %t97
  br i1 %Entry_Index.range.null, label %L914, label %L911, !prof !5  ; -> loop.exit / loop.init
L911:
  store i32 %t66, ptr %entry_index_s12453
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L912
L912:
  %t100 = load i32, ptr %entry_index_s12453
  ; [sparrow-http-http_2.adb:691:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:692:13]
  ; CONST Position : i32
  %t102 = load {ptr, ptr}, ptr %payload_s12451
  %a.bounds.103 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  %a1.first.105 = load i32, ptr %a1.first.addr.104
  %t106 = add i32 0, 6
  %t107 = load i32, ptr %entry_index_s12453
  %t109 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t106, i32 %t107)
  %t110 = extractvalue {i32, i1} %t109, 0
  %t111 = extractvalue {i32, i1} %t109, 1
  br i1 %t111, label %L915, label %L916, !prof !0
L915:
  br label %L908  ; arithmetic overflow
L916:
  %t113 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.105, i32 %t110)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L917, label %L918, !prof !0
L917:
  br label %L908  ; arithmetic overflow
L918:
  store i32 %t114, ptr %position_s12454
  ; [sparrow-http-http_2.adb:693:13]
  ; CONST Identifier : i32
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t116 = load {ptr, ptr}, ptr %payload_s12451
  %t117 = load i32, ptr %position_s12454, !range !7
  %t118 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t116, i32 %t117)
  ; bound check omitted: the operands confine the value to NATURAL
  %t119 = zext i8 %t118 to i32
  %t120 = add i32 0, 256
  %t122 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t119, i32 %t120)
  %t123 = extractvalue {i32, i1} %t122, 0
  %t124 = extractvalue {i32, i1} %t122, 1
  br i1 %t124, label %L919, label %L920, !prof !0
L919:
  br label %L908  ; arithmetic overflow
L920:
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t125 = load {ptr, ptr}, ptr %payload_s12451
  %t126 = load i32, ptr %position_s12454, !range !7
  %t127 = add i32 0, 1
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L921, label %L922, !prof !0
L921:
  br label %L908  ; arithmetic overflow
L922:
  %t132 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t125, i32 %t130)
  ; bound check omitted: the operands confine the value to NATURAL
  %t133 = zext i8 %t132 to i32
  %t135 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t123, i32 %t133)
  %t136 = extractvalue {i32, i1} %t135, 0
  %t137 = extractvalue {i32, i1} %t135, 1
  br i1 %t137, label %L923, label %L924, !prof !0
L923:
  br label %L908  ; arithmetic overflow
L924:
  store i32 %t136, ptr %identifier_s12455
  ; [sparrow-http-http_2.adb:695:13]
  ; CONST Value : i32
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t138 = load {ptr, ptr}, ptr %payload_s12451
  %t139 = load i32, ptr %position_s12454, !range !7
  %t140 = add i32 0, 2
  %t142 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t139, i32 %t140)
  %t143 = extractvalue {i32, i1} %t142, 0
  %t144 = extractvalue {i32, i1} %t142, 1
  br i1 %t144, label %L925, label %L926, !prof !0
L925:
  br label %L908  ; arithmetic overflow
L926:
  %t145 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t138, i32 %t143)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t146 = zext i8 %t145 to i32
  %t147 = add i32 0, 24
  %t150 = icmp sge i32 %t147, 0
  %t151 = icmp sle i32 %t147, 2147483647
  %t152 = and i1 %t150, %t151
  br i1 %t152, label %L928, label %L927, !prof !1
L927:
  br label %L908  ; bound check
L928:
  %t153 = call i32 @interfaces__shift_left_s3803206274(i32 %t146, i32 %t147)
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t154 = load {ptr, ptr}, ptr %payload_s12451
  %t155 = load i32, ptr %position_s12454, !range !7
  %t156 = add i32 0, 3
  %t158 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t155, i32 %t156)
  %t159 = extractvalue {i32, i1} %t158, 0
  %t160 = extractvalue {i32, i1} %t158, 1
  br i1 %t160, label %L929, label %L930, !prof !0
L929:
  br label %L908  ; arithmetic overflow
L930:
  %t161 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t154, i32 %t159)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t162 = zext i8 %t161 to i32
  %t163 = add i32 0, 16
  %t166 = icmp sge i32 %t163, 0
  %t167 = icmp sle i32 %t163, 2147483647
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L932, label %L931, !prof !1
L931:
  br label %L908  ; bound check
L932:
  %t169 = call i32 @interfaces__shift_left_s3803206274(i32 %t162, i32 %t163)
  %t170 = or i32 %t153, %t169
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t171 = load {ptr, ptr}, ptr %payload_s12451
  %t172 = load i32, ptr %position_s12454, !range !7
  %t173 = add i32 0, 4
  %t175 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t172, i32 %t173)
  %t176 = extractvalue {i32, i1} %t175, 0
  %t177 = extractvalue {i32, i1} %t175, 1
  br i1 %t177, label %L933, label %L934, !prof !0
L933:
  br label %L908  ; arithmetic overflow
L934:
  %t178 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t171, i32 %t176)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t179 = zext i8 %t178 to i32
  %t180 = add i32 0, 8
  %t183 = icmp sge i32 %t180, 0
  %t184 = icmp sle i32 %t180, 2147483647
  %t185 = and i1 %t183, %t184
  br i1 %t185, label %L936, label %L935, !prof !1
L935:
  br label %L908  ; bound check
L936:
  %t186 = call i32 @interfaces__shift_left_s3803206274(i32 %t179, i32 %t180)
  %t187 = or i32 %t170, %t186
  ; apply Unsigned_32 (type conversion)
  ; apply Byte_At (function)
  %t188 = load {ptr, ptr}, ptr %payload_s12451
  %t189 = load i32, ptr %position_s12454, !range !7
  %t190 = add i32 0, 5
  %t192 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t189, i32 %t190)
  %t193 = extractvalue {i32, i1} %t192, 0
  %t194 = extractvalue {i32, i1} %t192, 1
  br i1 %t194, label %L937, label %L938, !prof !0
L937:
  br label %L908  ; arithmetic overflow
L938:
  %t195 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t188, i32 %t193)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t196 = zext i8 %t195 to i32
  %t197 = or i32 %t187, %t196
  store i32 %t197, ptr %value_s12456
  ; [sparrow-http-http_2.adb:701:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t198 = load i32, ptr %identifier_s12455, !range !8
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i32 %t198, label %L943 [ i32 2, label %L940 i32 4, label %L941 i32 5, label %L942 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L940)
L940:
  ; [sparrow-http-http_2.adb:703:19]
  ; IF statement
  ; -- evaluate condition
  %t199 = load i32, ptr %value_s12456
  %t200 = add i32 0, 1
  %t201 = icmp ugt i32 %t199, %t200
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L945, label %L946  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L945:
  ; [sparrow-http-http_2.adb:704:22]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 1, ptr %output_s12452)
  ; [sparrow-http-http_2.adb:705:22]
  ; RETURN from On_Settings
  ret void
L946:
  br label %L944
  ; -- END IF
L944:
  br label %L939
  ; -- alternative #2 body (L941)
L941:
  ; [sparrow-http-http_2.adb:708:19]
  ; IF statement
  ; -- evaluate condition
  %t207 = load i32, ptr %value_s12456
  %t209 = icmp ugt i32 %t207, 2147483647
  %t210 = zext i1 %t209 to i8
  %t211 = icmp ne i8 %t210, 0
  br i1 %t211, label %L948, label %L949  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L948:
  ; [sparrow-http-http_2.adb:709:22]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 3, ptr %output_s12452)
  ; [sparrow-http-http_2.adb:710:22]
  ; RETURN from On_Settings
  ret void
L949:
  br label %L947
  ; -- END IF
L947:
  ; [sparrow-http-http_2.adb:712:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:713:22]
  ; CONST Difference : i64
  ; apply Long (type conversion)
  %t215 = load i32, ptr %value_s12456
  ; bound check omitted: the operands confine the value to Long
  %t216 = zext i32 %t215 to i64
  %t218 = getelementptr i8, ptr %this_s12449, i64 20877  ; field
  %t219 = load i64, ptr %t218  ; .Peer_Initial
  %t221 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t216, i64 %t219)
  %t222 = extractvalue {i64, i1} %t221, 0
  %t223 = extractvalue {i64, i1} %t221, 1
  br i1 %t223, label %L950, label %L951, !prof !0
L950:
  br label %L908  ; arithmetic overflow
L951:
  store i64 %t222, ptr %difference_s12457
  ; [sparrow-http-http_2.adb:715:22]
  ; FOR Place IN  ... LOOP
  ; -- storage for loop parameter Place
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Place.range.null = icmp sgt i32 1, 100
  br i1 %Place.range.null, label %L955, label %L952, !prof !5  ; -> loop.exit / loop.init
L952:
  store i32 1, ptr %place_s12458
  %iteration.mark.227 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L953
L953:
  %t228 = load i32, ptr %place_s12458
  ; [sparrow-http-http_2.adb:716:25]
  ; IF statement
  ; -- evaluate condition
  %t230 = getelementptr i8, ptr %this_s12449, i64 5407  ; field
  %t231 = load i32, ptr %place_s12458, !range !9
  %t232 = zext i32 %t231 to i64
  %elt.offset = sub nsw i64 %t232, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t230, i64 %elt.offset  ; &A (I) (composite component)
  %t235 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t236 = load i32, ptr %t235  ; .Id
  %t237 = add i32 0, 0
  %t238 = icmp ne i32 %t236, %t237
  %t239 = zext i1 %t238 to i8
  %t240 = icmp ne i8 %t239, 0
  br i1 %t240, label %L957, label %L958  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L957:
  ; [sparrow-http-http_2.adb:717:28]
  ; IF statement
  ; -- evaluate condition
  %t242 = getelementptr i8, ptr %this_s12449, i64 5407  ; field
  %t243 = load i32, ptr %place_s12458, !range !9
  %t244 = zext i32 %t243 to i64
  %elt.offset.245 = sub nsw i64 %t244, 1  ; index - A'FIRST
  %a.elt.addr.246 = getelementptr inbounds [110 x i8], ptr %t242, i64 %elt.offset.245  ; &A (I) (composite component)
  %t247 = getelementptr i8, ptr %a.elt.addr.246, i64 76  ; field
  %t248 = load i64, ptr %t247  ; .Send_Window
  %t249 = load i64, ptr %difference_s12457
  %t251 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t248, i64 %t249)
  %t252 = extractvalue {i64, i1} %t251, 0
  %t253 = extractvalue {i64, i1} %t251, 1
  br i1 %t253, label %L960, label %L961, !prof !0
L960:
  br label %L908  ; arithmetic overflow
L961:
  %t254 = add i1 0, 1  ; operand subtype covered by membership type
  %t255 = xor i1 %t254, 1
  %t256 = zext i1 %t255 to i8
  %t257 = icmp ne i8 %t256, 0
  br i1 %t257, label %L962, label %L963  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L962:
  ; [sparrow-http-http_2.adb:718:31]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 3, ptr %output_s12452)
  ; [sparrow-http-http_2.adb:719:31]
  ; RETURN from On_Settings
  ret void
L963:
  br label %L959
  ; -- END IF
L959:
  ; [sparrow-http-http_2.adb:721:28]
  ; ASSIGN .Send_Window :=
  %t262 = getelementptr i8, ptr %this_s12449, i64 5407  ; field
  %t263 = load i32, ptr %place_s12458, !range !9
  %t264 = zext i32 %t263 to i64
  %elt.offset.265 = sub nsw i64 %t264, 1  ; index - A'FIRST
  %a.elt.addr.266 = getelementptr inbounds [110 x i8], ptr %t262, i64 %elt.offset.265  ; &A (I) (composite component)
  %t267 = getelementptr i8, ptr %a.elt.addr.266, i64 76  ; field
  %t269 = getelementptr i8, ptr %this_s12449, i64 5407  ; field
  %t270 = load i32, ptr %place_s12458, !range !9
  %t271 = zext i32 %t270 to i64
  %elt.offset.272 = sub nsw i64 %t271, 1  ; index - A'FIRST
  %a.elt.addr.273 = getelementptr inbounds [110 x i8], ptr %t269, i64 %elt.offset.272  ; &A (I) (composite component)
  %t274 = getelementptr i8, ptr %a.elt.addr.273, i64 76  ; field
  %t275 = load i64, ptr %t274  ; .Send_Window
  %t276 = load i64, ptr %difference_s12457
  %t278 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t275, i64 %t276)
  %t279 = extractvalue {i64, i1} %t278, 0
  %t280 = extractvalue {i64, i1} %t278, 1
  br i1 %t280, label %L964, label %L965, !prof !0
L964:
  br label %L908  ; arithmetic overflow
L965:
  %t283 = sext i32 -2147483647 to i64
  %t284 = sext i32 2147483647 to i64
  %t285 = icmp sge i64 %t279, %t283
  %t286 = icmp sle i64 %t279, %t284
  %t287 = and i1 %t285, %t286
  br i1 %t287, label %L967, label %L966, !prof !1
L966:
  br label %L908  ; bound check
L967:
  store i64 %t279, ptr %t267  ; assignment
  br label %L956
L958:
  br label %L956
  ; -- END IF
L956:
  br label %L954
L954:
  %Place.at.last = icmp eq i32 %t228, 100
  br i1 %Place.at.last, label %L955, label %L968  ; -> loop.exit / loop.inc
L968:
  %t289 = add nsw i32 %t228, 1
  store i32 %t289, ptr %place_s12458
  br label %L953
L955:
  ; [sparrow-http-http_2.adb:724:22]
  ; ASSIGN .Peer_Initial :=
  %t291 = getelementptr i8, ptr %this_s12449, i64 20877  ; field
  ; apply Long (type conversion)
  %t292 = load i32, ptr %value_s12456
  ; bound check omitted: the operands confine the value to Long
  %t293 = zext i32 %t292 to i64
  %t296 = sext i32 0 to i64
  %t297 = sext i32 2147483647 to i64
  %t298 = icmp sge i64 %t293, %t296
  %t299 = icmp sle i64 %t293, %t297
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L970, label %L969, !prof !1
L969:
  br label %L908  ; bound check
L970:
  store i64 %t293, ptr %t291  ; assignment
  br label %L939
  ; -- alternative #3 body (L942)
L942:
  ; [sparrow-http-http_2.adb:727:19]
  ; IF statement
  ; -- evaluate condition
  %t301 = load i32, ptr %value_s12456
  %t302 = add i32 0, 2
  %t303 = add i32 0, 14
  %t305 = sext i32 %t302 to i64
  %t306 = sext i32 %t303 to i64
  %t307 = icmp slt i64 %t306, 0
  br i1 %t307, label %L973, label %L972, !prof !0
L973:
  br label %L908  ; negative exponent
L972:
  %t308 = icmp ult i64 %t306, 64
  %t309 = shl i64 1, %t306  ; 2 ** N
  %t310 = select i1 %t308, i64 %t309, i64 0
  %t311 = and i64 %t310, 4294967295  ; wrap at the modulus
  %t312 = trunc i64 %t311 to i32
  %t313 = icmp ult i32 %t301, %t312
  %t314 = zext i1 %t313 to i8
  %t315 = icmp ne i8 %t314, 0
  br label %Lorelse_check976
Lorelse_check976:
  br i1 %t315, label %Lorelse_done975, label %Lorelse_right974
Lorelse_right974:
  %t316 = load i32, ptr %value_s12456
  %t317 = add i32 0, 16777215
  %t318 = icmp ugt i32 %t316, %t317
  %t319 = zext i1 %t318 to i8
  %t320 = icmp ne i8 %t319, 0
  br label %Lorelse_merge977
Lorelse_merge977:
  br label %Lorelse_done975
Lorelse_done975:
  %t321 = phi i1 [ true, %Lorelse_check976 ], [ %t320, %Lorelse_merge977 ]
  %t322 = zext i1 %t321 to i8
  %t323 = icmp ne i8 %t322, 0
  br i1 %t323, label %L978, label %L979  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L978:
  ; [sparrow-http-http_2.adb:728:22]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12449, i32 1, ptr %output_s12452)
  ; [sparrow-http-http_2.adb:729:22]
  ; RETURN from On_Settings
  ret void
L979:
  br label %L971
  ; -- END IF
L971:
  br label %L939
  ; -- alternative #4 body (L943)
L943:
  br label %L939
  ; -- END CASE (L939)
L939:
  br label %L913
L913:
  %Entry_Index.at.last = icmp eq i32 %t100, %t97
  br i1 %Entry_Index.at.last, label %L914, label %L980  ; -> loop.exit / loop.inc
L980:
  %t328 = add nsw i32 %t100, 1
  store i32 %t328, ptr %entry_index_s12453
  br label %L912
L914:
  ; [sparrow-http-http_2.adb:736:7]
  ; ASSIGN .Settings_Seen :=
  %t330 = getelementptr i8, ptr %this_s12449, i64 20818  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t330  ; assignment
  ; [sparrow-http-http_2.adb:737:7]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t333 = add i32 0, 0
  %t336 = icmp sge i32 %t333, 0
  %t337 = icmp sle i32 %t333, 2147483647
  %t338 = and i1 %t336, %t337
  br i1 %t338, label %L982, label %L981, !prof !1
L981:
  br label %L908  ; bound check
L982:
  %t342 = zext i8 0 to i32
  %t343 = zext i8 255 to i32
  %t344 = icmp uge i32 4, %t342
  %t345 = icmp sge i32 4, 0
  %t346 = and i1 %t345, %t344
  %t347 = icmp ule i32 4, %t343
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L984, label %L983, !prof !1
L983:
  br label %L908  ; bound check
L984:
  %t349 = trunc i32 4 to i8
  %t353 = zext i8 0 to i32
  %t354 = zext i8 255 to i32
  %t355 = icmp uge i32 1, %t353
  %t356 = icmp sge i32 1, 0
  %t357 = and i1 %t356, %t355
  %t358 = icmp ule i32 1, %t354
  %t359 = and i1 %t357, %t358
  br i1 %t359, label %L986, label %L985, !prof !1
L985:
  br label %L908  ; bound check
L986:
  %t360 = trunc i32 1 to i8
  %t361 = add i32 0, 0
  %t364 = icmp sge i32 %t361, 0
  %t365 = icmp sle i32 %t361, 2147483647
  %t366 = and i1 %t364, %t365
  br i1 %t366, label %L988, label %L987, !prof !1
L987:
  br label %L908  ; bound check
L988:
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12452, i32 %t333, i8 %t349, i8 %t360, i32 %t361)
  ret void
}


; ============================================================
; PROCEDURE On_Window_Update
  ; [sparrow-http-http_2.adb:740:4]
; ============================================================
define void @sparrow__http__http_2__on_window_update_s3537626487(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %stream_s12461 = alloca i32
  %payload_s12462 = alloca {ptr, ptr}
  %increment_s12464 = alloca i64
  %place_s12465 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L990, label %L989, !prof !1  ; stack extent probe
L989:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L990
L990:
  %this_s12460 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12461
  store {ptr, ptr} %p2, ptr %payload_s12462
  %output_s12463 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:742:7]
  ; CONST Increment : i64
  ; apply Long (type conversion)
  ; apply Number_At (function)
  %t5 = load {ptr, ptr}, ptr %payload_s12462
  %t7 = load {ptr, ptr}, ptr %payload_s12462
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = call i32 @sparrow__http__http_2__number_at_s4141967080({ptr, ptr} %t5, i32 %a1.first)
  ; bound check omitted: the operands confine the value to Long
  %t12 = zext i32 %t11 to i64
  ; bound check omitted: the operands confine the value to Long
  store i64 %t12, ptr %increment_s12464
  ; [sparrow-http-http_2.adb:743:7]
  ; VAR Place : i32
  ; [sparrow-http-http_2.adb:745:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i32, ptr %stream_s12461, !range !8
  %t14 = add i32 0, 0
  %t15 = icmp eq i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L992, label %L993  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L992:
  ; [sparrow-http-http_2.adb:746:10]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i64, ptr %increment_s12464
  %t19 = add i32 0, 0
  %t21 = sext i32 %t19 to i64
  %t20 = icmp eq i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L995, label %L996  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L995:
  ; [sparrow-http-http_2.adb:747:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12460, i32 1, ptr %output_s12463)
  br label %L994

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:748:10]
L996:
  %t28 = getelementptr i8, ptr %this_s12460, i64 20869  ; field
  %t29 = load i64, ptr %t28  ; .Send_Window
  %t30 = load i64, ptr %increment_s12464
  %t32 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t29, i64 %t30)
  %t33 = extractvalue {i64, i1} %t32, 0
  %t34 = extractvalue {i64, i1} %t32, 1
  br i1 %t34, label %L997, label %L998, !prof !0
L997:
  br label %L999
L999:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t35)  ; arithmetic overflow
  unreachable
L998:
  %t38 = sext i32 2147483647 to i64
  %t37 = icmp sgt i64 %t33, %t38
  %t39 = zext i1 %t37 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L1000, label %L1001  ; ELSIF cond
L1000:
  ; [sparrow-http-http_2.adb:749:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12460, i32 3, ptr %output_s12463)
  br label %L994
L1001:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:751:13]
  ; ASSIGN .Send_Window :=
  %t45 = getelementptr i8, ptr %this_s12460, i64 20869  ; field
  %t47 = getelementptr i8, ptr %this_s12460, i64 20869  ; field
  %t48 = load i64, ptr %t47  ; .Send_Window
  %t49 = load i64, ptr %increment_s12464
  %t51 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t48, i64 %t49)
  %t52 = extractvalue {i64, i1} %t51, 0
  %t53 = extractvalue {i64, i1} %t51, 1
  br i1 %t53, label %L1002, label %L1003, !prof !0
L1002:
  br label %L999  ; arithmetic overflow
L1003:
  %t56 = sext i32 -2147483647 to i64
  %t57 = sext i32 2147483647 to i64
  %t58 = icmp sge i64 %t52, %t56
  %t59 = icmp sle i64 %t52, %t57
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L1005, label %L1004, !prof !1
L1004:
  br label %L999  ; bound check
L1005:
  store i64 %t52, ptr %t45  ; assignment
  br label %L994
  ; -- END IF
L994:
  ; [sparrow-http-http_2.adb:753:10]
  ; RETURN from On_Window_Update
  ret void
L993:
  br label %L991
  ; -- END IF
L991:
  ; [sparrow-http-http_2.adb:755:7]
  ; ASSIGN Place :=
  ; apply Find (function)
  %t62 = load i32, ptr %stream_s12461, !range !8
  %t63 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12460, i32 %t62)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t63, ptr %place_s12465  ; assignment
  ; [sparrow-http-http_2.adb:756:7]
  ; IF statement
  ; -- evaluate condition
  %t65 = load i32, ptr %place_s12465, !range !8
  %t66 = add i32 0, 0
  %t67 = icmp eq i32 %t65, %t66
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L1007, label %L1008  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1007:
  ; [sparrow-http-http_2.adb:757:10]
  ; IF statement
  ; -- evaluate condition
  %t70 = load i32, ptr %stream_s12461, !range !8
  %t72 = getelementptr i8, ptr %this_s12460, i64 20821  ; field
  %t73 = load i32, ptr %t72  ; .Last_Client_Stream
  %t74 = icmp sgt i32 %t70, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L1010, label %L1011  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1010:
  ; [sparrow-http-http_2.adb:758:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12460, i32 1, ptr %output_s12463)
  br label %L1009
L1011:
  br label %L1009
  ; -- END IF
L1009:
  ; [sparrow-http-http_2.adb:760:10]
  ; RETURN from On_Window_Update
  ret void
L1008:
  br label %L1006
  ; -- END IF
L1006:
  ; [sparrow-http-http_2.adb:762:7]
  ; IF statement
  ; -- evaluate condition
  %t80 = load i64, ptr %increment_s12464
  %t81 = add i32 0, 0
  %t83 = sext i32 %t81 to i64
  %t82 = icmp eq i64 %t80, %t83
  %t84 = zext i1 %t82 to i8
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L1013, label %L1014  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1013:
  ; [sparrow-http-http_2.adb:763:10]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t87 = load i32, ptr %stream_s12461, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12460, i32 %t87, i32 1, ptr %output_s12463)
  br label %L1012

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:764:7]
L1014:
  %t91 = getelementptr i8, ptr %this_s12460, i64 5407  ; field
  %t92 = load i32, ptr %place_s12465, !range !8
  %index.below.first = icmp slt i32 %t92, 1
  %index.above.last = icmp sgt i32 %t92, 100
  %t95 = or i1 %index.below.first, %index.above.last
  br i1 %t95, label %L1015, label %L1016, !prof !0
L1015:
  br label %L999  ; index check failed
L1016:
  %t96 = zext i32 %t92 to i64
  %elt.offset = sub nsw i64 %t96, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t91, i64 %elt.offset  ; &A (I) (composite component)
  %t99 = getelementptr i8, ptr %a.elt.addr, i64 76  ; field
  %t100 = load i64, ptr %t99  ; .Send_Window
  %t101 = load i64, ptr %increment_s12464
  %t103 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t100, i64 %t101)
  %t104 = extractvalue {i64, i1} %t103, 0
  %t105 = extractvalue {i64, i1} %t103, 1
  br i1 %t105, label %L1017, label %L1018, !prof !0
L1017:
  br label %L999  ; arithmetic overflow
L1018:
  %t108 = sext i32 2147483647 to i64
  %t107 = icmp sgt i64 %t104, %t108
  %t109 = zext i1 %t107 to i8
  %t110 = icmp ne i8 %t109, 0
  br i1 %t110, label %L1019, label %L1020  ; ELSIF cond
L1019:
  ; [sparrow-http-http_2.adb:765:10]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t112 = load i32, ptr %stream_s12461, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12460, i32 %t112, i32 3, ptr %output_s12463)
  br label %L1012
L1020:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:767:10]
  ; ASSIGN .Send_Window :=
  %t116 = getelementptr i8, ptr %this_s12460, i64 5407  ; field
  %t117 = load i32, ptr %place_s12465, !range !8
  %index.below.first.118 = icmp slt i32 %t117, 1
  %index.above.last.119 = icmp sgt i32 %t117, 100
  %t120 = or i1 %index.below.first.118, %index.above.last.119
  br i1 %t120, label %L1021, label %L1022, !prof !0
L1021:
  br label %L999  ; index check failed
L1022:
  %t121 = zext i32 %t117 to i64
  %elt.offset.122 = sub nsw i64 %t121, 1  ; index - A'FIRST
  %a.elt.addr.123 = getelementptr inbounds [110 x i8], ptr %t116, i64 %elt.offset.122  ; &A (I) (composite component)
  %t124 = getelementptr i8, ptr %a.elt.addr.123, i64 76  ; field
  %t126 = getelementptr i8, ptr %this_s12460, i64 5407  ; field
  %t127 = load i32, ptr %place_s12465, !range !8
  %index.below.first.128 = icmp slt i32 %t127, 1
  %index.above.last.129 = icmp sgt i32 %t127, 100
  %t130 = or i1 %index.below.first.128, %index.above.last.129
  br i1 %t130, label %L1023, label %L1024, !prof !0
L1023:
  br label %L999  ; index check failed
L1024:
  %t131 = zext i32 %t127 to i64
  %elt.offset.132 = sub nsw i64 %t131, 1  ; index - A'FIRST
  %a.elt.addr.133 = getelementptr inbounds [110 x i8], ptr %t126, i64 %elt.offset.132  ; &A (I) (composite component)
  %t134 = getelementptr i8, ptr %a.elt.addr.133, i64 76  ; field
  %t135 = load i64, ptr %t134  ; .Send_Window
  %t136 = load i64, ptr %increment_s12464
  %t138 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t135, i64 %t136)
  %t139 = extractvalue {i64, i1} %t138, 0
  %t140 = extractvalue {i64, i1} %t138, 1
  br i1 %t140, label %L1025, label %L1026, !prof !0
L1025:
  br label %L999  ; arithmetic overflow
L1026:
  %t143 = sext i32 -2147483647 to i64
  %t144 = sext i32 2147483647 to i64
  %t145 = icmp sge i64 %t139, %t143
  %t146 = icmp sle i64 %t139, %t144
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L1028, label %L1027, !prof !1
L1027:
  br label %L999  ; bound check
L1028:
  store i64 %t139, ptr %t124  ; assignment
  br label %L1012
  ; -- END IF
L1012:
  ret void
}


; ============================================================
; PROCEDURE On_Reset
  ; [sparrow-http-http_2.adb:771:4]
; ============================================================
define void @sparrow__http__http_2__on_reset_s3579496802(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i64 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %stream_s12468 = alloca i32
  %now_s12469 = alloca i64
  %place_s12471 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1030, label %L1029, !prof !1  ; stack extent probe
L1029:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1030
L1030:
  %this_s12467 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %stream_s12468
  store i64 %p2, ptr %now_s12469
  %output_s12470 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:775:7]
  ; CONST Place : i32
  ; apply Find (function)
  %t6 = load i32, ptr %stream_s12468, !range !8
  %t7 = call i32 @sparrow__http__http_2__find_s2651041160(ptr %this_s12467, i32 %t6)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %place_s12471
  ; [sparrow-http-http_2.adb:777:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i32, ptr %stream_s12468, !range !8
  %t9 = add i32 0, 0
  %t10 = icmp eq i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check1034
Lorelse_check1034:
  br i1 %t12, label %Lorelse_done1033, label %Lorelse_right1032
Lorelse_right1032:
  %t13 = load i32, ptr %place_s12471, !range !8
  %t14 = add i32 0, 0
  %t15 = icmp eq i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_check1037
Landthen_check1037:
  br i1 %t17, label %Landthen_right1035, label %Landthen_done1036
Landthen_right1035:
  %t18 = load i32, ptr %stream_s12468, !range !8
  %t20 = getelementptr i8, ptr %this_s12467, i64 20821  ; field
  %t21 = load i32, ptr %t20  ; .Last_Client_Stream
  %t22 = icmp sgt i32 %t18, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_merge1038
Landthen_merge1038:
  br label %Landthen_done1036
Landthen_done1036:
  %t25 = phi i1 [ false, %Landthen_check1037 ], [ %t24, %Landthen_merge1038 ]
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_merge1039
Lorelse_merge1039:
  br label %Lorelse_done1033
Lorelse_done1033:
  %t28 = phi i1 [ true, %Lorelse_check1034 ], [ %t27, %Lorelse_merge1039 ]
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L1040, label %L1041  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1040:
  ; [sparrow-http-http_2.adb:778:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12467, i32 1, ptr %output_s12470)
  ; [sparrow-http-http_2.adb:779:10]
  ; RETURN from On_Reset
  ret void
L1041:
  br label %L1031
  ; -- END IF
L1031:
  ; [sparrow-http-http_2.adb:781:7]
  ; IF statement
  ; -- evaluate condition
  %t34 = load i32, ptr %place_s12471, !range !8
  %t35 = add i32 0, 0
  %t36 = icmp eq i32 %t34, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L1043, label %L1044  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1043:
  ; [sparrow-http-http_2.adb:782:10]
  ; RETURN from On_Reset
  ret void
L1044:
  br label %L1042
  ; -- END IF
L1042:
  ; [sparrow-http-http_2.adb:786:7]
  ; IF statement
  ; -- evaluate condition
  %t39 = load i64, ptr %now_s12469
  %t41 = getelementptr i8, ptr %this_s12467, i64 20889  ; field
  %t42 = load i64, ptr %t41  ; .Reset_Window_Start
  %t43 = icmp slt i64 %t39, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Lorelse_check1048
Lorelse_check1048:
  br i1 %t45, label %Lorelse_done1047, label %Lorelse_right1046
Lorelse_right1046:
  %t46 = load i64, ptr %now_s12469
  %t47 = add i32 0, 2
  %t49 = sext i32 %t47 to i64
  %t48 = sdiv i64 %t46, %t49
  %t51 = getelementptr i8, ptr %this_s12467, i64 20889  ; field
  %t52 = load i64, ptr %t51  ; .Reset_Window_Start
  %t53 = add i32 0, 2
  %t55 = sext i32 %t53 to i64
  %t54 = sdiv i64 %t52, %t55
  %t57 = sub nsw i64 %t48, %t54  ; wrapping here is erroneous or impossible
  %t58 = add i32 0, 500
  %t60 = sext i32 %t58 to i64
  %t59 = icmp sge i64 %t57, %t60
  %t61 = zext i1 %t59 to i8
  %t62 = icmp ne i8 %t61, 0
  br label %Lorelse_merge1049
Lorelse_merge1049:
  br label %Lorelse_done1047
Lorelse_done1047:
  %t63 = phi i1 [ true, %Lorelse_check1048 ], [ %t62, %Lorelse_merge1049 ]
  %t64 = zext i1 %t63 to i8
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L1050, label %L1051  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1050:
  ; [sparrow-http-http_2.adb:787:10]
  ; ASSIGN .Reset_Window_Start :=
  %t67 = getelementptr i8, ptr %this_s12467, i64 20889  ; field
  %t68 = load i64, ptr %now_s12469
  ; bound check omitted: the operands confine the value to Milliseconds
  store i64 %t68, ptr %t67  ; assignment
  ; [sparrow-http-http_2.adb:788:10]
  ; ASSIGN .Resets_In_Window :=
  %t70 = getelementptr i8, ptr %this_s12467, i64 20897  ; field
  %t71 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t71, ptr %t70  ; assignment
  br label %L1045
L1051:
  br label %L1045
  ; -- END IF
L1045:
  ; [sparrow-http-http_2.adb:790:7]
  ; ASSIGN .Resets_In_Window :=
  %t73 = getelementptr i8, ptr %this_s12467, i64 20897  ; field
  %t76 = getelementptr i8, ptr %this_s12467, i64 20897  ; field
  %t77 = load i32, ptr %t76  ; .Resets_In_Window
  %t78 = add i32 0, 1
  %t80 = add nsw i32 %t77, %t78  ; wrapping here is erroneous or impossible
  %t81 = add i32 0, 201
  %t82 = icmp slt i32 %t80, %t81
  %t74 = select i1 %t82, i32 %t80, i32 %t81  ; 'MIN
  %t85 = icmp sge i32 %t74, 0
  %t86 = icmp sle i32 %t74, 1000
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L1053, label %L1052, !prof !1
L1052:
  br label %L1054
L1054:
  %t88 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t88)  ; bound check
  unreachable
L1053:
  store i32 %t74, ptr %t73  ; assignment
  ; [sparrow-http-http_2.adb:791:7]
  ; CALL Close_Lane
  ; apply Close_Lane (procedure)
  %t90 = load i32, ptr %place_s12471, !range !8
  %t93 = icmp sge i32 %t90, 1
  %t94 = icmp sle i32 %t90, 100
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L1056, label %L1055, !prof !1
L1055:
  br label %L1054  ; bound check
L1056:
  call void @sparrow__http__http_2__close_lane_s2308111691(ptr %this_s12467, i32 %t90, i8 1, ptr %output_s12470)
  ; [sparrow-http-http_2.adb:792:7]
  ; IF statement
  ; -- evaluate condition
  %t99 = getelementptr i8, ptr %this_s12467, i64 20897  ; field
  %t100 = load i32, ptr %t99  ; .Resets_In_Window
  %t102 = icmp sgt i32 %t100, 200
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L1058, label %L1059  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1058:
  ; [sparrow-http-http_2.adb:793:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12467, i32 11, ptr %output_s12470)
  br label %L1057
L1059:
  br label %L1057
  ; -- END IF
L1057:
  ret void
}


; ============================================================
; PROCEDURE Start
  ; [sparrow-http-http_2.adb:799:4]
; ============================================================
define void @sparrow__http__http_2__start_s3073844835(ptr nonnull noalias dereferenceable(20901) %p0, ptr nonnull readonly nocapture dereferenceable(16) %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1061, label %L1060, !prof !1  ; stack extent probe
L1060:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1061
L1061:
  %this_s12472 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %limits_s12473 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %output_s12474 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-http_2.adb:801:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__http__http_2__free_s2764815583(ptr %this_s12472)
  ; [sparrow-http-http_2.adb:802:7]
  ; ASSIGN .Limits :=
  %t9 = getelementptr i8, ptr %this_s12472, i64 0  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t9, ptr %limits_s12473, i64 16, i1 false)
  ; [sparrow-http-http_2.adb:803:7]
  ; ASSIGN .Decoder :=
  %t13 = getelementptr i8, ptr %this_s12472, i64 16  ; field
  %t14 = call ptr @sparrow__http__hpack__new_decoder_s4155983819()
  call void @llvm.memmove.p0.p0.i64(ptr %t13, ptr %t14, i64 5391, i1 false)
  ; [sparrow-http-http_2.adb:805:7]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t17 = add i32 0, 24
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L1063, label %L1062, !prof !1
L1062:
  br label %L1064
L1064:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L1063:
  %t27 = zext i8 0 to i32
  %t28 = zext i8 255 to i32
  %t29 = icmp uge i32 4, %t27
  %t30 = icmp sge i32 4, 0
  %t31 = and i1 %t30, %t29
  %t32 = icmp ule i32 4, %t28
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L1066, label %L1065, !prof !1
L1065:
  br label %L1064  ; bound check
L1066:
  %t34 = trunc i32 4 to i8
  %t35 = add i32 0, 0
  %t38 = zext i8 0 to i32
  %t39 = zext i8 255 to i32
  %t40 = icmp uge i32 %t35, %t38
  %t41 = icmp sge i32 %t35, 0
  %t42 = and i1 %t41, %t40
  %t43 = icmp ule i32 %t35, %t39
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L1068, label %L1067, !prof !1
L1067:
  br label %L1064  ; bound check
L1068:
  %t45 = trunc i32 %t35 to i8
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L1070, label %L1069, !prof !1
L1069:
  br label %L1064  ; bound check
L1070:
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12474, i32 %t17, i8 %t34, i8 %t45, i32 %t46)
  ; [sparrow-http-http_2.adb:806:7]
  ; CALL Append
  ; apply Append (procedure)
  %t54 = add i32 0, 0
  %t55 = icmp slt i32 %t54, 0
  br i1 %t55, label %L1073, label %L1071, !prof !0
L1071:
  %t56 = icmp sgt i32 %t54, 255
  br i1 %t56, label %L1073, label %L1072, !prof !0
L1073:
  br label %L1064  ; 'VAL
L1072:
  %t57 = trunc i32 %t54 to i8
  %t60 = zext i8 %t57 to i32
  %t61 = icmp sge i32 %t60, 0
  %t62 = icmp sle i32 %t60, 255
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L1075, label %L1074, !prof !1
L1074:
  br label %L1064  ; bound check
L1075:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t57)
  ; [sparrow-http-http_2.adb:807:7]
  ; CALL Append
  ; apply Append (procedure)
  %t66 = add i32 0, 2
  %t67 = icmp slt i32 %t66, 0
  br i1 %t67, label %L1078, label %L1076, !prof !0
L1076:
  %t68 = icmp sgt i32 %t66, 255
  br i1 %t68, label %L1078, label %L1077, !prof !0
L1078:
  br label %L1064  ; 'VAL
L1077:
  %t69 = trunc i32 %t66 to i8
  %t72 = zext i8 %t69 to i32
  %t73 = icmp sge i32 %t72, 0
  %t74 = icmp sle i32 %t72, 255
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L1080, label %L1079, !prof !1
L1079:
  br label %L1064  ; bound check
L1080:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t69)
  ; [sparrow-http-http_2.adb:808:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t77 = add i32 0, 0
  %t80 = icmp uge i32 %t77, 0
  %t81 = icmp sge i32 %t77, 0
  %t82 = and i1 %t81, %t80
  %t83 = icmp ule i32 %t77, 4294967295
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L1082, label %L1081, !prof !1
L1081:
  br label %L1064  ; bound check
L1082:
  %t87 = icmp uge i32 %t77, 0
  %t88 = icmp sge i32 %t77, 0
  %t89 = and i1 %t88, %t87
  %t90 = icmp ule i32 %t77, 4294967295
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L1084, label %L1083, !prof !1
L1083:
  br label %L1064  ; bound check
L1084:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12474, i32 %t77)
  ; [sparrow-http-http_2.adb:809:7]
  ; CALL Append
  ; apply Append (procedure)
  %t94 = add i32 0, 0
  %t95 = icmp slt i32 %t94, 0
  br i1 %t95, label %L1087, label %L1085, !prof !0
L1085:
  %t96 = icmp sgt i32 %t94, 255
  br i1 %t96, label %L1087, label %L1086, !prof !0
L1087:
  br label %L1064  ; 'VAL
L1086:
  %t97 = trunc i32 %t94 to i8
  %t100 = zext i8 %t97 to i32
  %t101 = icmp sge i32 %t100, 0
  %t102 = icmp sle i32 %t100, 255
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L1089, label %L1088, !prof !1
L1088:
  br label %L1064  ; bound check
L1089:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t97)
  ; [sparrow-http-http_2.adb:810:7]
  ; CALL Append
  ; apply Append (procedure)
  %t106 = add i32 0, 3
  %t107 = icmp slt i32 %t106, 0
  br i1 %t107, label %L1092, label %L1090, !prof !0
L1090:
  %t108 = icmp sgt i32 %t106, 255
  br i1 %t108, label %L1092, label %L1091, !prof !0
L1092:
  br label %L1064  ; 'VAL
L1091:
  %t109 = trunc i32 %t106 to i8
  %t112 = zext i8 %t109 to i32
  %t113 = icmp sge i32 %t112, 0
  %t114 = icmp sle i32 %t112, 255
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L1094, label %L1093, !prof !1
L1093:
  br label %L1064  ; bound check
L1094:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t109)
  ; [sparrow-http-http_2.adb:811:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t120 = icmp uge i32 100, 0
  %t121 = icmp sge i32 100, 0
  %t122 = and i1 %t121, %t120
  %t123 = icmp ule i32 100, 4294967295
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L1096, label %L1095, !prof !1
L1095:
  br label %L1064  ; bound check
L1096:
  %t127 = icmp uge i32 100, 0
  %t128 = icmp sge i32 100, 0
  %t129 = and i1 %t128, %t127
  %t130 = icmp ule i32 100, 4294967295
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L1098, label %L1097, !prof !1
L1097:
  br label %L1064  ; bound check
L1098:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12474, i32 100)
  ; [sparrow-http-http_2.adb:812:7]
  ; CALL Append
  ; apply Append (procedure)
  %t134 = add i32 0, 0
  %t135 = icmp slt i32 %t134, 0
  br i1 %t135, label %L1101, label %L1099, !prof !0
L1099:
  %t136 = icmp sgt i32 %t134, 255
  br i1 %t136, label %L1101, label %L1100, !prof !0
L1101:
  br label %L1064  ; 'VAL
L1100:
  %t137 = trunc i32 %t134 to i8
  %t140 = zext i8 %t137 to i32
  %t141 = icmp sge i32 %t140, 0
  %t142 = icmp sle i32 %t140, 255
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L1103, label %L1102, !prof !1
L1102:
  br label %L1064  ; bound check
L1103:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t137)
  ; [sparrow-http-http_2.adb:813:7]
  ; CALL Append
  ; apply Append (procedure)
  %t146 = add i32 0, 4
  %t147 = icmp slt i32 %t146, 0
  br i1 %t147, label %L1106, label %L1104, !prof !0
L1104:
  %t148 = icmp sgt i32 %t146, 255
  br i1 %t148, label %L1106, label %L1105, !prof !0
L1106:
  br label %L1064  ; 'VAL
L1105:
  %t149 = trunc i32 %t146 to i8
  %t152 = zext i8 %t149 to i32
  %t153 = icmp sge i32 %t152, 0
  %t154 = icmp sle i32 %t152, 255
  %t155 = and i1 %t153, %t154
  br i1 %t155, label %L1108, label %L1107, !prof !1
L1107:
  br label %L1064  ; bound check
L1108:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t149)
  ; [sparrow-http-http_2.adb:814:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  %t160 = icmp uge i32 262144, 0
  %t161 = icmp sge i32 262144, 0
  %t162 = and i1 %t161, %t160
  %t163 = icmp ule i32 262144, 4294967295
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L1110, label %L1109, !prof !1
L1109:
  br label %L1064  ; bound check
L1110:
  %t167 = icmp uge i32 262144, 0
  %t168 = icmp sge i32 262144, 0
  %t169 = and i1 %t168, %t167
  %t170 = icmp ule i32 262144, 4294967295
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L1112, label %L1111, !prof !1
L1111:
  br label %L1064  ; bound check
L1112:
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12474, i32 262144)
  ; [sparrow-http-http_2.adb:815:7]
  ; CALL Append
  ; apply Append (procedure)
  %t174 = add i32 0, 0
  %t175 = icmp slt i32 %t174, 0
  br i1 %t175, label %L1115, label %L1113, !prof !0
L1113:
  %t176 = icmp sgt i32 %t174, 255
  br i1 %t176, label %L1115, label %L1114, !prof !0
L1115:
  br label %L1064  ; 'VAL
L1114:
  %t177 = trunc i32 %t174 to i8
  %t180 = zext i8 %t177 to i32
  %t181 = icmp sge i32 %t180, 0
  %t182 = icmp sle i32 %t180, 255
  %t183 = and i1 %t181, %t182
  br i1 %t183, label %L1117, label %L1116, !prof !1
L1116:
  br label %L1064  ; bound check
L1117:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t177)
  ; [sparrow-http-http_2.adb:816:7]
  ; CALL Append
  ; apply Append (procedure)
  %t186 = add i32 0, 6
  %t187 = icmp slt i32 %t186, 0
  br i1 %t187, label %L1120, label %L1118, !prof !0
L1118:
  %t188 = icmp sgt i32 %t186, 255
  br i1 %t188, label %L1120, label %L1119, !prof !0
L1120:
  br label %L1064  ; 'VAL
L1119:
  %t189 = trunc i32 %t186 to i8
  %t192 = zext i8 %t189 to i32
  %t193 = icmp sge i32 %t192, 0
  %t194 = icmp sle i32 %t192, 255
  %t195 = and i1 %t193, %t194
  br i1 %t195, label %L1122, label %L1121, !prof !1
L1121:
  br label %L1064  ; bound check
L1122:
  call void @sparrow__buffers__append_s2228589080(ptr %output_s12474, i8 %t189)
  ; [sparrow-http-http_2.adb:817:7]
  ; CALL Append_Big_Endian
  ; apply Append_Big_Endian (procedure)
  ; apply Unsigned_32 (type conversion)
  %t198 = getelementptr i8, ptr %limits_s12473, i64 0  ; field
  %t199 = load i32, ptr %t198  ; .Max_Head_Length
  ; bound check omitted: the operands confine the value to Unsigned_32
  call void @sparrow__buffers__append_big_endian_s3926105193(ptr %output_s12474, i32 %t199)
  ; [sparrow-http-http_2.adb:818:7]
  ; CALL Append_Window_Update
  ; apply Append_Window_Update (procedure)
  %t201 = add i32 0, 0
  %t204 = icmp sge i32 %t201, 0
  %t205 = icmp sle i32 %t201, 2147483647
  %t206 = and i1 %t204, %t205
  br i1 %t206, label %L1124, label %L1123, !prof !1
L1123:
  br label %L1064  ; bound check
L1124:
  %t207 = add i32 0, 16711681
  %t210 = icmp sge i32 %t207, 1
  %t211 = icmp sle i32 %t207, 2147483647
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L1126, label %L1125, !prof !1
L1125:
  br label %L1064  ; bound check
L1126:
  call void @sparrow__http__http_2__append_window_update_s3205220464(ptr %output_s12474, i32 %t201, i32 %t207)
  ; [sparrow-http-http_2.adb:819:7]
  ; ASSIGN .Receive_Window :=
  %t214 = getelementptr i8, ptr %this_s12472, i64 20853  ; field
  ; bound check omitted: the operands confine the value to Long
  %t216 = sext i32 16777216 to i64
  store i64 %t216, ptr %t214  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Receive
  ; [sparrow-http-http_2.adb:822:4]
; ============================================================
define void @sparrow__http__http_2__receive_s2312516371(ptr nonnull noalias dereferenceable(20901) %p0, {ptr, ptr} %p1, i64 %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3, ptr nonnull noalias dereferenceable(21) %p4) {
entry:
  %input_s12476 = alloca {ptr, ptr}
  %now_s12477 = alloca i64
  %position_s12480 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t140 = alloca i1  ; whether the elements agree
  %a.bounds.slot.204 = alloca [2 x i32]  ; bounds for 1 dims
  %t238 = alloca i1  ; whether the elements agree
  %length_s12481 = alloca i32
  %kind_s12482 = alloca i8
  %flags_s12483 = alloca i8
  %stream_s12484 = alloca i32
  %first_s12485 = alloca i32
  %last_s12486 = alloca i32
  %payload__renamed_addr_s12487 = alloca ptr  ; renamed address slot
  %a.bounds.slot.506 = alloca [2 x i32]  ; bounds for 1 dims
  %t511 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1128, label %L1127, !prof !1  ; stack extent probe
L1127:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1128
L1128:
  %this_s12475 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %input_s12476
  store i64 %p2, ptr %now_s12477
  %used_s12478 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %output_s12479 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:829:7]
  ; VAR Position : i32
  %t6 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %position_s12480
  ; [sparrow-http-http_2.adb:831:7]
  ; ASSIGN Used :=
  %t10 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %used_s12478  ; assignment
  ; [sparrow-http-http_2.adb:832:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = getelementptr i8, ptr %this_s12475, i64 20819  ; field
  %t14 = load i8, ptr %t13  ; .Failed
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L1130, label %L1131  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1130:
  ; [sparrow-http-http_2.adb:833:10]
  ; RETURN from Receive
  ret void
L1131:
  br label %L1129
  ; -- END IF
L1129:
  ; [sparrow-http-http_2.adb:835:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = getelementptr i8, ptr %this_s12475, i64 20817  ; field
  %t18 = load i8, ptr %t17  ; .Preface_Seen
  %t20 = icmp ne i8 %t18, 0
  %t21 = xor i1 %t20, 1
  %t19 = zext i1 %t21 to i8
  %t22 = icmp ne i8 %t19, 0
  br i1 %t22, label %L1133, label %L1134  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1133:
  ; [sparrow-http-http_2.adb:836:10]
  ; IF statement
  ; -- evaluate condition
  %t24 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t37 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = sext i32 %a1.first.40 to i64
  %t44 = sext i32 %a1.last.42 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = icmp slt i64 %t35, %t48
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L1136, label %L1137  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1136:
  ; [sparrow-http-http_2.adb:837:13]
  ; IF statement
  ; -- evaluate condition
  %t52 = load {ptr, ptr}, ptr %input_s12476
  ; apply Preface (symbol)
  %t53 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.data = extractvalue {ptr, ptr} %t53, 0
  %a.bounds.55 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %t61 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %t66 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.67 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %t71 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.72 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %t77 = sext i32 %a1.first.74 to i64
  %t78 = sext i32 %a1.last.76 to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t84 = sext i32 %a1.first.69 to i64
  %t85 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t84, i64 %t82)
  %t86 = extractvalue {i64, i1} %t85, 0
  %t87 = extractvalue {i64, i1} %t85, 1
  br i1 %t87, label %L1139, label %L1140, !prof !0
L1139:
  br label %L1141
L1141:
  %t88 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t88)  ; arithmetic overflow
  unreachable
L1140:
  %t89 = add i32 0, 1
  %t91 = sext i32 %t89 to i64
  %t92 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t86, i64 %t91)
  %t93 = extractvalue {i64, i1} %t92, 0
  %t94 = extractvalue {i64, i1} %t92, 1
  br i1 %t94, label %L1142, label %L1143, !prof !0
L1142:
  br label %L1141  ; arithmetic overflow
L1143:
  %t95 = trunc i64 %t93 to i32
  %t96 = icmp slt i32 %a1.first.64, %a1.first.57
  %t97 = icmp sgt i32 %a1.first.64, %a1.last.59
  %t98 = or i1 %t96, %t97
  %t99 = icmp slt i32 %t95, %a1.first.57
  %t100 = or i1 %t98, %t99
  %t101 = icmp sgt i32 %t95, %a1.last.59
  %t102 = or i1 %t100, %t101
  %t103 = icmp sle i32 %a1.first.64, %t95
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L1144, label %L1145, !prof !0
L1144:
  br label %L1141  ; slice bound outside array
L1145:
  %t105 = sub i32 %a1.first.64, %a1.first.57
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t105  ; &A (slice'FIRST)
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.64, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t95, ptr %a1.last.addr.109
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.112 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %t117 = sext i32 %a1.first.114 to i64
  %t118 = sext i32 %a1.last.116 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %a.bounds.123 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %t128 = sext i32 %a1.first.125 to i64
  %t129 = sext i32 %a1.last.127 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %t134 = icmp eq i64 %t122, %t133
  %a.data.135 = extractvalue {ptr, ptr} %t52, 0
  %a.data.136 = extractvalue {ptr, ptr} %fat, 0
  %t137 = icmp eq i64 %t122, 0
  %t138 = icmp eq i64 %t133, 0
  %t139 = and i1 %t137, %t138
  store i1 %t134, ptr %t140
  br i1 %t134, label %L1146, label %L1147
L1146:
  %t141 = call i32 @memcmp (ptr %a.data.135, ptr %a.data.136, i64 %t122)
  %t142 = icmp eq i32 %t141, 0
  store i1 %t142, ptr %t140
  br label %L1147
L1147:
  %t143 = load i1, ptr %t140
  %t144 = or i1 %t139, %t143
  %t145 = xor i1 %t144, 1
  %t146 = zext i1 %t145 to i8
  %t147 = icmp ne i8 %t146, 0
  br i1 %t147, label %L1148, label %L1149  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1148:
  ; [sparrow-http-http_2.adb:838:16]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1138
L1149:
  br label %L1138
  ; -- END IF
L1138:
  ; [sparrow-http-http_2.adb:840:13]
  ; RETURN from Receive
  ret void

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:841:10]
L1137:
  ; apply Input (symbol)
  %t151 = load {ptr, ptr}, ptr %input_s12476
  %a.data.152 = extractvalue {ptr, ptr} %t151, 0
  %a.bounds.153 = extractvalue {ptr, ptr} %t151, 1
  %a1.first.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 0
  %a1.first.155 = load i32, ptr %a1.first.addr.154
  %a1.last.addr.156 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.157 = load i32, ptr %a1.last.addr.156
  %t159 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.160 = extractvalue {ptr, ptr} %t159, 1
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.160, i32 0
  %a1.first.162 = load i32, ptr %a1.first.addr.161
  %t164 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.165 = extractvalue {ptr, ptr} %t164, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %t169 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.170 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %a.bounds.170, i32 0
  %a1.first.172 = load i32, ptr %a1.first.addr.171
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.170, i32 1
  %a1.last.174 = load i32, ptr %a1.last.addr.173
  %t175 = sext i32 %a1.first.172 to i64
  %t176 = sext i32 %a1.last.174 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t182 = sext i32 %a1.first.167 to i64
  %t183 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t182, i64 %t180)
  %t184 = extractvalue {i64, i1} %t183, 0
  %t185 = extractvalue {i64, i1} %t183, 1
  br i1 %t185, label %L1150, label %L1151, !prof !0
L1150:
  br label %L1141  ; arithmetic overflow
L1151:
  %t186 = add i32 0, 1
  %t188 = sext i32 %t186 to i64
  %t189 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t184, i64 %t188)
  %t190 = extractvalue {i64, i1} %t189, 0
  %t191 = extractvalue {i64, i1} %t189, 1
  br i1 %t191, label %L1152, label %L1153, !prof !0
L1152:
  br label %L1141  ; arithmetic overflow
L1153:
  %t192 = trunc i64 %t190 to i32
  %t193 = icmp slt i32 %a1.first.162, %a1.first.155
  %t194 = icmp sgt i32 %a1.first.162, %a1.last.157
  %t195 = or i1 %t193, %t194
  %t196 = icmp slt i32 %t192, %a1.first.155
  %t197 = or i1 %t195, %t196
  %t198 = icmp sgt i32 %t192, %a1.last.157
  %t199 = or i1 %t197, %t198
  %t200 = icmp sle i32 %a1.first.162, %t192
  %t201 = and i1 %t199, %t200
  br i1 %t201, label %L1154, label %L1155, !prof !0
L1154:
  br label %L1141  ; slice bound outside array
L1155:
  %t202 = sub i32 %a1.first.162, %a1.first.155
  %slice.data.203 = getelementptr inbounds [1 x i8], ptr %a.data.152, i32 %t202  ; &A (slice'FIRST)
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.slot.204, i32 0
  store i32 %a1.first.162, ptr %a1.first.addr.205
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.slot.204, i32 1
  store i32 %t192, ptr %a1.last.addr.206
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %slice.data.203, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr %a.bounds.slot.204, 1
  %t209 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.210 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %t215 = sext i32 %a1.first.212 to i64
  %t216 = sext i32 %a1.last.214 to i64
  %t217 = sub i64 %t216, %t215
  %t218 = add i64 %t217, 1
  %t219 = icmp sgt i64 %t215, %t216
  %t220 = select i1 %t219, i64 0, i64 %t218
  %a.bounds.221 = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.223 = load i32, ptr %a1.first.addr.222
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.225 = load i32, ptr %a1.last.addr.224
  %t226 = sext i32 %a1.first.223 to i64
  %t227 = sext i32 %a1.last.225 to i64
  %t228 = sub i64 %t227, %t226
  %t229 = add i64 %t228, 1
  %t230 = icmp sgt i64 %t226, %t227
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t232 = icmp eq i64 %t220, %t231
  %a.data.233 = extractvalue {ptr, ptr} %fat.208, 0
  %a.data.234 = extractvalue {ptr, ptr} %t209, 0
  %t235 = icmp eq i64 %t220, 0
  %t236 = icmp eq i64 %t231, 0
  %t237 = and i1 %t235, %t236
  store i1 %t232, ptr %t238
  br i1 %t232, label %L1156, label %L1157
L1156:
  %t239 = call i32 @memcmp (ptr %a.data.233, ptr %a.data.234, i64 %t220)
  %t240 = icmp eq i32 %t239, 0
  store i1 %t240, ptr %t238
  br label %L1157
L1157:
  %t241 = load i1, ptr %t238
  %t242 = or i1 %t237, %t241
  %t243 = xor i1 %t242, 1
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L1158, label %L1159  ; ELSIF cond
L1158:
  ; [sparrow-http-http_2.adb:842:13]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  ; [sparrow-http-http_2.adb:843:13]
  ; RETURN from Receive
  ret void
L1159:
  br label %L1135
  ; -- END IF
L1135:
  ; [sparrow-http-http_2.adb:845:10]
  ; ASSIGN .Preface_Seen :=
  %t250 = getelementptr i8, ptr %this_s12475, i64 20817  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t250  ; assignment
  ; [sparrow-http-http_2.adb:846:10]
  ; ASSIGN Position :=
  %t252 = load i32, ptr %position_s12480, !range !8
  %t254 = load {ptr, ptr}, ptr @sparrow__http__http_2__preface
  %a.bounds.255 = extractvalue {ptr, ptr} %t254, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %t260 = sext i32 %a1.first.257 to i64
  %t261 = sext i32 %a1.last.259 to i64
  %t262 = sub i64 %t261, %t260
  %t263 = add i64 %t262, 1
  %t264 = icmp sgt i64 %t260, %t261
  %t265 = select i1 %t264, i64 0, i64 %t263
  %t267 = sext i32 %t252 to i64
  %t268 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t267, i64 %t265)
  %t269 = extractvalue {i64, i1} %t268, 0
  %t270 = extractvalue {i64, i1} %t268, 1
  br i1 %t270, label %L1160, label %L1161, !prof !0
L1160:
  br label %L1141  ; arithmetic overflow
L1161:
  %t274 = sext i32 0 to i64
  %t275 = sext i32 2147483647 to i64
  %t276 = icmp sge i64 %t269, %t274
  %t277 = icmp sle i64 %t269, %t275
  %t278 = and i1 %t276, %t277
  br i1 %t278, label %L1163, label %L1162, !prof !1
L1162:
  br label %L1141  ; bound check
L1163:
  %t279 = trunc i64 %t269 to i32
  store i32 %t279, ptr %position_s12480  ; assignment
  br label %L1132
L1134:
  br label %L1132
  ; -- END IF
L1132:
  ; [sparrow-http-http_2.adb:849:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1164
  ; -- loop header (L1164)
L1164:
  ; -- WHILE condition
  %t282 = getelementptr i8, ptr %this_s12475, i64 20819  ; field
  %t283 = load i8, ptr %t282  ; .Failed
  %t285 = icmp ne i8 %t283, 0
  %t286 = xor i1 %t285, 1
  %t284 = zext i1 %t286 to i8
  %t287 = icmp ne i8 %t284, 0
  br label %Landthen_check1169
Landthen_check1169:
  br i1 %t287, label %Landthen_right1167, label %Landthen_done1168
Landthen_right1167:
  %t289 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.290 = extractvalue {ptr, ptr} %t289, 1
  %a1.last.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.292 = load i32, ptr %a1.last.addr.291
  %t293 = load i32, ptr %position_s12480, !range !8
  %t295 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.292, i32 %t293)
  %t296 = extractvalue {i32, i1} %t295, 0
  %t297 = extractvalue {i32, i1} %t295, 1
  br i1 %t297, label %L1170, label %L1171, !prof !0
L1170:
  br label %L1141  ; arithmetic overflow
L1171:
  %t298 = add i32 0, 1
  %t300 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t296, i32 %t298)
  %t301 = extractvalue {i32, i1} %t300, 0
  %t302 = extractvalue {i32, i1} %t300, 1
  br i1 %t302, label %L1172, label %L1173, !prof !0
L1172:
  br label %L1141  ; arithmetic overflow
L1173:
  %t303 = add i32 0, 9
  %t304 = icmp sge i32 %t301, %t303
  %t305 = zext i1 %t304 to i8
  %t306 = icmp ne i8 %t305, 0
  br label %Landthen_merge1174
Landthen_merge1174:
  br label %Landthen_done1168
Landthen_done1168:
  %t307 = phi i1 [ false, %Landthen_check1169 ], [ %t306, %Landthen_merge1174 ]
  %t308 = zext i1 %t307 to i8
  %t309 = icmp ne i8 %t308, 0
  br i1 %t309, label %L1165, label %L1166  ; WHILE cond -> body/exit
  ; -- loop body (L1165)
L1165:
  ; [sparrow-http-http_2.adb:850:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:851:13]
  ; CONST Length : i32
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t310 = load {ptr, ptr}, ptr %input_s12476
  %t311 = load i32, ptr %position_s12480, !range !8
  %t314 = icmp sge i32 %t311, 1
  %t315 = icmp sle i32 %t311, 2147483647
  %t316 = and i1 %t314, %t315
  br i1 %t316, label %L1176, label %L1175, !prof !1
L1175:
  br label %L1141  ; bound check
L1176:
  %t317 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t310, i32 %t311)
  ; bound check omitted: the operands confine the value to NATURAL
  %t318 = zext i8 %t317 to i32
  %t319 = add i32 0, 2
  %t320 = add i32 0, 16
  %t322 = sext i32 %t319 to i64
  %t323 = sext i32 %t320 to i64
  %t324 = icmp slt i64 %t323, 0
  br i1 %t324, label %L1178, label %L1177, !prof !0
L1178:
  br label %L1141  ; negative exponent
L1177:
  %t325 = icmp sgt i64 %t323, 30
  br i1 %t325, label %L1179, label %L1180, !prof !0
L1179:
  br label %L1141  ; exponentiation overflow
L1180:
  %t326 = icmp ult i64 %t323, 64
  %t327 = shl i64 1, %t323  ; 2 ** N
  %t328 = select i1 %t326, i64 %t327, i64 0
  %t329 = trunc i64 %t328 to i32
  %t331 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t318, i32 %t329)
  %t332 = extractvalue {i32, i1} %t331, 0
  %t333 = extractvalue {i32, i1} %t331, 1
  br i1 %t333, label %L1181, label %L1182, !prof !0
L1181:
  br label %L1141  ; arithmetic overflow
L1182:
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t334 = load {ptr, ptr}, ptr %input_s12476
  %t335 = load i32, ptr %position_s12480, !range !8
  %t336 = add i32 0, 1
  %t338 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t335, i32 %t336)
  %t339 = extractvalue {i32, i1} %t338, 0
  %t340 = extractvalue {i32, i1} %t338, 1
  br i1 %t340, label %L1183, label %L1184, !prof !0
L1183:
  br label %L1141  ; arithmetic overflow
L1184:
  %t343 = icmp sge i32 %t339, 1
  %t344 = icmp sle i32 %t339, 2147483647
  %t345 = and i1 %t343, %t344
  br i1 %t345, label %L1186, label %L1185, !prof !1
L1185:
  br label %L1141  ; bound check
L1186:
  %t346 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t334, i32 %t339)
  ; bound check omitted: the operands confine the value to NATURAL
  %t347 = zext i8 %t346 to i32
  %t348 = add i32 0, 2
  %t349 = add i32 0, 8
  %t351 = sext i32 %t348 to i64
  %t352 = sext i32 %t349 to i64
  %t353 = icmp slt i64 %t352, 0
  br i1 %t353, label %L1188, label %L1187, !prof !0
L1188:
  br label %L1141  ; negative exponent
L1187:
  %t354 = icmp sgt i64 %t352, 30
  br i1 %t354, label %L1189, label %L1190, !prof !0
L1189:
  br label %L1141  ; exponentiation overflow
L1190:
  %t355 = icmp ult i64 %t352, 64
  %t356 = shl i64 1, %t352  ; 2 ** N
  %t357 = select i1 %t355, i64 %t356, i64 0
  %t358 = trunc i64 %t357 to i32
  %t360 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t347, i32 %t358)
  %t361 = extractvalue {i32, i1} %t360, 0
  %t362 = extractvalue {i32, i1} %t360, 1
  br i1 %t362, label %L1191, label %L1192, !prof !0
L1191:
  br label %L1141  ; arithmetic overflow
L1192:
  %t364 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t332, i32 %t361)
  %t365 = extractvalue {i32, i1} %t364, 0
  %t366 = extractvalue {i32, i1} %t364, 1
  br i1 %t366, label %L1193, label %L1194, !prof !0
L1193:
  br label %L1141  ; arithmetic overflow
L1194:
  ; apply NATURAL (type conversion)
  ; apply Byte_At (function)
  %t367 = load {ptr, ptr}, ptr %input_s12476
  %t368 = load i32, ptr %position_s12480, !range !8
  %t369 = add i32 0, 2
  %t371 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t368, i32 %t369)
  %t372 = extractvalue {i32, i1} %t371, 0
  %t373 = extractvalue {i32, i1} %t371, 1
  br i1 %t373, label %L1195, label %L1196, !prof !0
L1195:
  br label %L1141  ; arithmetic overflow
L1196:
  %t376 = icmp sge i32 %t372, 1
  %t377 = icmp sle i32 %t372, 2147483647
  %t378 = and i1 %t376, %t377
  br i1 %t378, label %L1198, label %L1197, !prof !1
L1197:
  br label %L1141  ; bound check
L1198:
  %t379 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t367, i32 %t372)
  ; bound check omitted: the operands confine the value to NATURAL
  %t380 = zext i8 %t379 to i32
  %t382 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t365, i32 %t380)
  %t383 = extractvalue {i32, i1} %t382, 0
  %t384 = extractvalue {i32, i1} %t382, 1
  br i1 %t384, label %L1199, label %L1200, !prof !0
L1199:
  br label %L1141  ; arithmetic overflow
L1200:
  store i32 %t383, ptr %length_s12481
  ; [sparrow-http-http_2.adb:854:13]
  ; CONST Kind : i8
  ; apply Byte_At (function)
  %t385 = load {ptr, ptr}, ptr %input_s12476
  %t386 = load i32, ptr %position_s12480, !range !8
  %t387 = add i32 0, 3
  %t389 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t386, i32 %t387)
  %t390 = extractvalue {i32, i1} %t389, 0
  %t391 = extractvalue {i32, i1} %t389, 1
  br i1 %t391, label %L1201, label %L1202, !prof !0
L1201:
  br label %L1141  ; arithmetic overflow
L1202:
  %t394 = icmp sge i32 %t390, 1
  %t395 = icmp sle i32 %t390, 2147483647
  %t396 = and i1 %t394, %t395
  br i1 %t396, label %L1204, label %L1203, !prof !1
L1203:
  br label %L1141  ; bound check
L1204:
  %t397 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t385, i32 %t390)
  ; bound check omitted: the operands confine the value to Byte
  store i8 %t397, ptr %kind_s12482
  ; [sparrow-http-http_2.adb:855:13]
  ; CONST Flags : i8
  ; apply Byte_At (function)
  %t398 = load {ptr, ptr}, ptr %input_s12476
  %t399 = load i32, ptr %position_s12480, !range !8
  %t400 = add i32 0, 4
  %t402 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t399, i32 %t400)
  %t403 = extractvalue {i32, i1} %t402, 0
  %t404 = extractvalue {i32, i1} %t402, 1
  br i1 %t404, label %L1205, label %L1206, !prof !0
L1205:
  br label %L1141  ; arithmetic overflow
L1206:
  %t407 = icmp sge i32 %t403, 1
  %t408 = icmp sle i32 %t403, 2147483647
  %t409 = and i1 %t407, %t408
  br i1 %t409, label %L1208, label %L1207, !prof !1
L1207:
  br label %L1141  ; bound check
L1208:
  %t410 = call i8 @sparrow__http__http_2__byte_at_s2845171064({ptr, ptr} %t398, i32 %t403)
  ; bound check omitted: the operands confine the value to Byte
  store i8 %t410, ptr %flags_s12483
  ; [sparrow-http-http_2.adb:856:13]
  ; CONST Stream : i32
  ; apply Stream_Id (type conversion)
  ; apply Number_At (function)
  %t411 = load {ptr, ptr}, ptr %input_s12476
  %t412 = load i32, ptr %position_s12480, !range !8
  %t413 = add i32 0, 5
  %t415 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t412, i32 %t413)
  %t416 = extractvalue {i32, i1} %t415, 0
  %t417 = extractvalue {i32, i1} %t415, 1
  br i1 %t417, label %L1209, label %L1210, !prof !0
L1209:
  br label %L1141  ; arithmetic overflow
L1210:
  %t420 = icmp sge i32 %t416, 1
  %t421 = icmp sle i32 %t416, 2147483647
  %t422 = and i1 %t420, %t421
  br i1 %t422, label %L1212, label %L1211, !prof !1
L1211:
  br label %L1141  ; bound check
L1212:
  %t423 = call i32 @sparrow__http__http_2__number_at_s4141967080({ptr, ptr} %t411, i32 %t416)
  %t426 = zext i32 %t423 to i64
  %t427 = sext i32 0 to i64
  %t428 = sext i32 2147483647 to i64
  %t429 = icmp sge i64 %t426, %t427
  %t430 = icmp sle i64 %t426, %t428
  %t431 = and i1 %t429, %t430
  br i1 %t431, label %L1214, label %L1213, !prof !1
L1213:
  br label %L1141  ; bound check
L1214:
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t423, ptr %stream_s12484
  ; [sparrow-http-http_2.adb:858:13]
  ; IF statement
  ; -- evaluate condition
  %t432 = load i32, ptr %length_s12481, !range !8
  %t434 = icmp sgt i32 %t432, 16384
  %t435 = zext i1 %t434 to i8
  %t436 = icmp ne i8 %t435, 0
  br i1 %t436, label %L1216, label %L1217  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1216:
  ; [sparrow-http-http_2.adb:859:16]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 6, ptr %output_s12479)
  ; [sparrow-http-http_2.adb:860:16]
  ; EXIT (innermost loop)
  br label %L1166  ; unconditional exit
L1217:
  br label %L1215
  ; -- END IF
L1215:
  ; [sparrow-http-http_2.adb:862:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t441 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.442 = extractvalue {ptr, ptr} %t441, 1
  %a1.last.addr.443 = getelementptr inbounds i32, ptr %a.bounds.442, i32 1
  %a1.last.444 = load i32, ptr %a1.last.addr.443
  %t445 = load i32, ptr %position_s12480, !range !8
  %t447 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.444, i32 %t445)
  %t448 = extractvalue {i32, i1} %t447, 0
  %t449 = extractvalue {i32, i1} %t447, 1
  br i1 %t449, label %L1218, label %L1219, !prof !0
L1218:
  br label %L1141  ; arithmetic overflow
L1219:
  %t450 = add i32 0, 1
  %t452 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t448, i32 %t450)
  %t453 = extractvalue {i32, i1} %t452, 0
  %t454 = extractvalue {i32, i1} %t452, 1
  br i1 %t454, label %L1220, label %L1221, !prof !0
L1220:
  br label %L1141  ; arithmetic overflow
L1221:
  %t455 = add i32 0, 9
  %t457 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t453, i32 %t455)
  %t458 = extractvalue {i32, i1} %t457, 0
  %t459 = extractvalue {i32, i1} %t457, 1
  br i1 %t459, label %L1222, label %L1223, !prof !0
L1222:
  br label %L1141  ; arithmetic overflow
L1223:
  %t460 = load i32, ptr %length_s12481, !range !8
  %t461 = icmp slt i32 %t458, %t460
  %t462 = zext i1 %t461 to i8
  %t463 = icmp ne i8 %t462, 0
  br i1 %t463, label %L1225, label %L1224
L1225:
  br label %L1166
L1224:
  ; [sparrow-http-http_2.adb:863:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:864:16]
  ; CONST First : i32
  %t464 = load i32, ptr %position_s12480, !range !8
  %t465 = add i32 0, 9
  %t467 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t464, i32 %t465)
  %t468 = extractvalue {i32, i1} %t467, 0
  %t469 = extractvalue {i32, i1} %t467, 1
  br i1 %t469, label %L1226, label %L1227, !prof !0
L1226:
  br label %L1141  ; arithmetic overflow
L1227:
  %t472 = icmp sge i32 %t468, 1
  %t473 = icmp sle i32 %t468, 2147483647
  %t474 = and i1 %t472, %t473
  br i1 %t474, label %L1229, label %L1228, !prof !1
L1228:
  br label %L1141  ; bound check
L1229:
  store i32 %t468, ptr %first_s12485
  ; [sparrow-http-http_2.adb:865:16]
  ; CONST Last : i32
  %t475 = load i32, ptr %position_s12480, !range !8
  %t476 = add i32 0, 8
  %t478 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t475, i32 %t476)
  %t479 = extractvalue {i32, i1} %t478, 0
  %t480 = extractvalue {i32, i1} %t478, 1
  br i1 %t480, label %L1230, label %L1231, !prof !0
L1230:
  br label %L1141  ; arithmetic overflow
L1231:
  %t481 = load i32, ptr %length_s12481, !range !8
  %t483 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t479, i32 %t481)
  %t484 = extractvalue {i32, i1} %t483, 0
  %t485 = extractvalue {i32, i1} %t483, 1
  br i1 %t485, label %L1232, label %L1233, !prof !0
L1232:
  br label %L1141  ; arithmetic overflow
L1233:
  store i32 %t484, ptr %last_s12486
  ; apply Input (symbol)
  %t486 = load {ptr, ptr}, ptr %input_s12476
  %a.data.487 = extractvalue {ptr, ptr} %t486, 0
  %a.bounds.488 = extractvalue {ptr, ptr} %t486, 1
  %a1.first.addr.489 = getelementptr inbounds i32, ptr %a.bounds.488, i32 0
  %a1.first.490 = load i32, ptr %a1.first.addr.489
  %a1.last.addr.491 = getelementptr inbounds i32, ptr %a.bounds.488, i32 1
  %a1.last.492 = load i32, ptr %a1.last.addr.491
  %t493 = load i32, ptr %first_s12485, !range !7
  %t494 = load i32, ptr %last_s12486, !range !8
  %t495 = icmp slt i32 %t493, %a1.first.490
  %t496 = icmp sgt i32 %t493, %a1.last.492
  %t497 = or i1 %t495, %t496
  %t498 = icmp slt i32 %t494, %a1.first.490
  %t499 = or i1 %t497, %t498
  %t500 = icmp sgt i32 %t494, %a1.last.492
  %t501 = or i1 %t499, %t500
  %t502 = icmp sle i32 %t493, %t494
  %t503 = and i1 %t501, %t502
  br i1 %t503, label %L1234, label %L1235, !prof !0
L1234:
  br label %L1141  ; slice bound outside array
L1235:
  %t504 = sub i32 %t493, %a1.first.490
  %slice.data.505 = getelementptr inbounds [1 x i8], ptr %a.data.487, i32 %t504  ; &A (slice'FIRST)
  %a1.first.addr.507 = getelementptr inbounds i32, ptr %a.bounds.slot.506, i32 0
  store i32 %t493, ptr %a1.first.addr.507
  %a1.last.addr.508 = getelementptr inbounds i32, ptr %a.bounds.slot.506, i32 1
  store i32 %t494, ptr %a1.last.addr.508
  %fat.data.509 = insertvalue {ptr, ptr} undef, ptr %slice.data.505, 0
  %fat.510 = insertvalue {ptr, ptr} %fat.data.509, ptr %a.bounds.slot.506, 1
  store {ptr, ptr} %fat.510, ptr %t511
  store ptr %t511, ptr %payload__renamed_addr_s12487
  ; [sparrow-http-http_2.adb:868:16]
  ; IF statement
  ; -- evaluate condition
  %t513 = getelementptr i8, ptr %this_s12475, i64 20846  ; field
  %t514 = load i32, ptr %t513  ; .Block_Stream
  %t515 = add i32 0, 0
  %t516 = icmp ne i32 %t514, %t515
  %t517 = zext i1 %t516 to i8
  %t518 = icmp ne i8 %t517, 0
  br label %Landthen_check1239
Landthen_check1239:
  br i1 %t518, label %Landthen_right1237, label %Landthen_done1238
Landthen_right1237:
  %t519 = load i8, ptr %kind_s12482
  %t522 = zext i8 %t519 to i32
  %t521 = icmp ne i32 %t522, 9
  %t523 = zext i1 %t521 to i8
  %t524 = icmp ne i8 %t523, 0
  br label %Lorelse_check1242
Lorelse_check1242:
  br i1 %t524, label %Lorelse_done1241, label %Lorelse_right1240
Lorelse_right1240:
  %t525 = load i32, ptr %stream_s12484, !range !8
  %t527 = getelementptr i8, ptr %this_s12475, i64 20846  ; field
  %t528 = load i32, ptr %t527  ; .Block_Stream
  %t529 = icmp ne i32 %t525, %t528
  %t530 = zext i1 %t529 to i8
  %t531 = icmp ne i8 %t530, 0
  br label %Lorelse_merge1243
Lorelse_merge1243:
  br label %Lorelse_done1241
Lorelse_done1241:
  %t532 = phi i1 [ true, %Lorelse_check1242 ], [ %t531, %Lorelse_merge1243 ]
  %t533 = zext i1 %t532 to i8
  %t534 = icmp ne i8 %t533, 0
  br label %Landthen_merge1244
Landthen_merge1244:
  br label %Landthen_done1238
Landthen_done1238:
  %t535 = phi i1 [ false, %Landthen_check1239 ], [ %t534, %Landthen_merge1244 ]
  %t536 = zext i1 %t535 to i8
  %t537 = icmp ne i8 %t536, 0
  br i1 %t537, label %L1245, label %L1246  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1245:
  ; [sparrow-http-http_2.adb:869:19]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1236

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:870:16]
L1246:
  %t542 = getelementptr i8, ptr %this_s12475, i64 20818  ; field
  %t543 = load i8, ptr %t542  ; .Settings_Seen
  %t545 = icmp ne i8 %t543, 0
  %t546 = xor i1 %t545, 1
  %t544 = zext i1 %t546 to i8
  %t547 = icmp ne i8 %t544, 0
  br label %Landthen_check1249
Landthen_check1249:
  br i1 %t547, label %Landthen_right1247, label %Landthen_done1248
Landthen_right1247:
  %t548 = load i8, ptr %kind_s12482
  %t551 = zext i8 %t548 to i32
  %t550 = icmp ne i32 %t551, 4
  %t552 = zext i1 %t550 to i8
  %t553 = icmp ne i8 %t552, 0
  br label %Landthen_merge1250
Landthen_merge1250:
  br label %Landthen_done1248
Landthen_done1248:
  %t554 = phi i1 [ false, %Landthen_check1249 ], [ %t553, %Landthen_merge1250 ]
  %t555 = zext i1 %t554 to i8
  %t556 = icmp ne i8 %t555, 0
  br i1 %t556, label %L1251, label %L1252  ; ELSIF cond
L1251:
  ; [sparrow-http-http_2.adb:871:19]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1236
L1252:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:873:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t560 = load i8, ptr %kind_s12482
  ; -- dispatch 11 alternative(s): 10 switch entry(s), 0 range compare(s)
  switch i8 %t560, label %L1264 [ i8 0, label %L1254 i8 1, label %L1255 i8 2, label %L1256 i8 3, label %L1257 i8 4, label %L1258 i8 5, label %L1259 i8 6, label %L1260 i8 7, label %L1261 i8 8, label %L1262 i8 9, label %L1263 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L1254)
L1254:
  ; [sparrow-http-http_2.adb:875:25]
  ; CALL On_Data
  ; apply On_Data (procedure)
  %t562 = load i32, ptr %stream_s12484, !range !8
  %t563 = load i8, ptr %flags_s12483
  %t564 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.565 = load {ptr, ptr}, ptr %t564
  call void @sparrow__http__http_2__on_data_s2430064713(ptr %this_s12475, i32 %t562, i8 %t563, {ptr, ptr} %fat.565, ptr %output_s12479)
  br label %L1253
  ; -- alternative #2 body (L1255)
L1255:
  ; [sparrow-http-http_2.adb:877:25]
  ; CALL On_Headers
  ; apply On_Headers (procedure)
  %t568 = load i32, ptr %stream_s12484, !range !8
  %t569 = load i8, ptr %flags_s12483
  %t570 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.571 = load {ptr, ptr}, ptr %t570
  call void @sparrow__http__http_2__on_headers_s2430064713(ptr %this_s12475, i32 %t568, i8 %t569, {ptr, ptr} %fat.571, ptr %output_s12479)
  br label %L1253
  ; -- alternative #3 body (L1256)
L1256:
  ; [sparrow-http-http_2.adb:879:25]
  ; IF statement
  ; -- evaluate condition
  %t573 = load i32, ptr %stream_s12484, !range !8
  %t574 = add i32 0, 0
  %t575 = icmp eq i32 %t573, %t574
  %t576 = zext i1 %t575 to i8
  %t577 = icmp ne i8 %t576, 0
  br i1 %t577, label %L1266, label %L1267  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1266:
  ; [sparrow-http-http_2.adb:880:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1265

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:881:25]
L1267:
  %t581 = load i32, ptr %length_s12481, !range !8
  %t582 = add i32 0, 5
  %t583 = icmp ne i32 %t581, %t582
  %t584 = zext i1 %t583 to i8
  %t585 = icmp ne i8 %t584, 0
  br i1 %t585, label %L1268, label %L1269  ; ELSIF cond
L1268:
  ; [sparrow-http-http_2.adb:882:28]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t587 = load i32, ptr %stream_s12484, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12475, i32 %t587, i32 6, ptr %output_s12479)
  br label %L1265

  ; -- ELSIF #2
  ; [sparrow-http-http_2.adb:883:25]
L1269:
  ; apply Stream_Id (type conversion)
  ; apply Number_At (function)
  %t590 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.591 = load {ptr, ptr}, ptr %t590
  %t593 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.594 = load {ptr, ptr}, ptr %t593
  %a.bounds.595 = extractvalue {ptr, ptr} %fat.594, 1
  %a1.first.addr.596 = getelementptr inbounds i32, ptr %a.bounds.595, i32 0
  %a1.first.597 = load i32, ptr %a1.first.addr.596
  %t598 = call i32 @sparrow__http__http_2__number_at_s4141967080({ptr, ptr} %fat.591, i32 %a1.first.597)
  %t601 = zext i32 %t598 to i64
  %t602 = sext i32 0 to i64
  %t603 = sext i32 2147483647 to i64
  %t604 = icmp sge i64 %t601, %t602
  %t605 = icmp sle i64 %t601, %t603
  %t606 = and i1 %t604, %t605
  br i1 %t606, label %L1271, label %L1270, !prof !1
L1270:
  br label %L1141  ; bound check
L1271:
  %t607 = load i32, ptr %stream_s12484, !range !8
  %t608 = icmp eq i32 %t598, %t607
  %t609 = zext i1 %t608 to i8
  %t610 = icmp ne i8 %t609, 0
  br i1 %t610, label %L1272, label %L1273  ; ELSIF cond
L1272:
  ; [sparrow-http-http_2.adb:884:28]
  ; CALL Reset_Stream
  ; apply Reset_Stream (procedure)
  %t612 = load i32, ptr %stream_s12484, !range !8
  call void @sparrow__http__http_2__reset_stream_s3888295207(ptr %this_s12475, i32 %t612, i32 1, ptr %output_s12479)
  br label %L1265
L1273:
  br label %L1265
  ; -- END IF
L1265:
  br label %L1253
  ; -- alternative #4 body (L1257)
L1257:
  ; [sparrow-http-http_2.adb:887:25]
  ; IF statement
  ; -- evaluate condition
  %t615 = load i32, ptr %length_s12481, !range !8
  %t616 = add i32 0, 4
  %t617 = icmp ne i32 %t615, %t616
  %t618 = zext i1 %t617 to i8
  %t619 = icmp ne i8 %t618, 0
  br i1 %t619, label %L1275, label %L1276  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1275:
  ; [sparrow-http-http_2.adb:888:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 6, ptr %output_s12479)
  br label %L1274
L1276:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:890:28]
  ; CALL On_Reset
  ; apply On_Reset (procedure)
  %t624 = load i32, ptr %stream_s12484, !range !8
  %t625 = load i64, ptr %now_s12477
  call void @sparrow__http__http_2__on_reset_s3579496802(ptr %this_s12475, i32 %t624, i64 %t625, ptr %output_s12479)
  br label %L1274
  ; -- END IF
L1274:
  br label %L1253
  ; -- alternative #5 body (L1258)
L1258:
  ; [sparrow-http-http_2.adb:893:25]
  ; IF statement
  ; -- evaluate condition
  %t627 = load i32, ptr %stream_s12484, !range !8
  %t628 = add i32 0, 0
  %t629 = icmp ne i32 %t627, %t628
  %t630 = zext i1 %t629 to i8
  %t631 = icmp ne i8 %t630, 0
  br i1 %t631, label %L1278, label %L1279  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1278:
  ; [sparrow-http-http_2.adb:894:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1277
L1279:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:896:28]
  ; CALL On_Settings
  ; apply On_Settings (procedure)
  %t636 = load i8, ptr %flags_s12483
  %t637 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.638 = load {ptr, ptr}, ptr %t637
  call void @sparrow__http__http_2__on_settings_s4045957287(ptr %this_s12475, i8 %t636, {ptr, ptr} %fat.638, ptr %output_s12479)
  br label %L1277
  ; -- END IF
L1277:
  br label %L1253
  ; -- alternative #6 body (L1259)
L1259:
  ; [sparrow-http-http_2.adb:899:25]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1253
  ; -- alternative #7 body (L1260)
L1260:
  ; [sparrow-http-http_2.adb:901:25]
  ; IF statement
  ; -- evaluate condition
  %t643 = load i32, ptr %length_s12481, !range !8
  %t644 = add i32 0, 8
  %t645 = icmp ne i32 %t643, %t644
  %t646 = zext i1 %t645 to i8
  %t647 = icmp ne i8 %t646, 0
  br i1 %t647, label %L1281, label %L1282  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1281:
  ; [sparrow-http-http_2.adb:902:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 6, ptr %output_s12479)
  br label %L1280

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:903:25]
L1282:
  %t651 = load i32, ptr %stream_s12484, !range !8
  %t652 = add i32 0, 0
  %t653 = icmp ne i32 %t651, %t652
  %t654 = zext i1 %t653 to i8
  %t655 = icmp ne i8 %t654, 0
  br i1 %t655, label %L1283, label %L1284  ; ELSIF cond
L1283:
  ; [sparrow-http-http_2.adb:904:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1280

  ; -- ELSIF #2
  ; [sparrow-http-http_2.adb:905:25]
L1284:
  %t659 = load i8, ptr %flags_s12483
  %t662 = zext i8 %t659 to i32
  %t661 = and i32 %t662, 1
  %t663 = and i32 %t661, 255  ; wrap at the modulus
  %t664 = trunc i32 %t663 to i8
  %t665 = add i32 0, 0
  %t667 = zext i8 %t664 to i32
  %t666 = icmp eq i32 %t667, %t665
  %t668 = zext i1 %t666 to i8
  %t669 = icmp ne i8 %t668, 0
  br i1 %t669, label %L1285, label %L1286  ; ELSIF cond
L1285:
  ; [sparrow-http-http_2.adb:906:28]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t671 = add i32 0, 8
  %t674 = icmp sge i32 %t671, 0
  %t675 = icmp sle i32 %t671, 2147483647
  %t676 = and i1 %t674, %t675
  br i1 %t676, label %L1288, label %L1287, !prof !1
L1287:
  br label %L1141  ; bound check
L1288:
  %t680 = zext i8 0 to i32
  %t681 = zext i8 255 to i32
  %t682 = icmp uge i32 6, %t680
  %t683 = icmp sge i32 6, 0
  %t684 = and i1 %t683, %t682
  %t685 = icmp ule i32 6, %t681
  %t686 = and i1 %t684, %t685
  br i1 %t686, label %L1290, label %L1289, !prof !1
L1289:
  br label %L1141  ; bound check
L1290:
  %t687 = trunc i32 6 to i8
  %t691 = zext i8 0 to i32
  %t692 = zext i8 255 to i32
  %t693 = icmp uge i32 1, %t691
  %t694 = icmp sge i32 1, 0
  %t695 = and i1 %t694, %t693
  %t696 = icmp ule i32 1, %t692
  %t697 = and i1 %t695, %t696
  br i1 %t697, label %L1292, label %L1291, !prof !1
L1291:
  br label %L1141  ; bound check
L1292:
  %t698 = trunc i32 1 to i8
  %t699 = add i32 0, 0
  %t702 = icmp sge i32 %t699, 0
  %t703 = icmp sle i32 %t699, 2147483647
  %t704 = and i1 %t702, %t703
  br i1 %t704, label %L1294, label %L1293, !prof !1
L1293:
  br label %L1141  ; bound check
L1294:
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12479, i32 %t671, i8 %t687, i8 %t698, i32 %t699)
  ; [sparrow-http-http_2.adb:907:28]
  ; CALL Append
  ; apply Append (procedure)
  %t706 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.707 = load {ptr, ptr}, ptr %t706
  call void @sparrow__buffers__append_s3228682939(ptr %output_s12479, {ptr, ptr} %fat.707)
  br label %L1280
L1286:
  br label %L1280
  ; -- END IF
L1280:
  br label %L1253
  ; -- alternative #8 body (L1261)
L1261:
  ; [sparrow-http-http_2.adb:910:25]
  ; IF statement
  ; -- evaluate condition
  %t708 = load i32, ptr %stream_s12484, !range !8
  %t709 = add i32 0, 0
  %t710 = icmp ne i32 %t708, %t709
  %t711 = zext i1 %t710 to i8
  %t712 = icmp ne i8 %t711, 0
  br i1 %t712, label %L1296, label %L1297  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1296:
  ; [sparrow-http-http_2.adb:911:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1295

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:912:25]
L1297:
  %t716 = load i32, ptr %length_s12481, !range !8
  %t717 = add i32 0, 8
  %t718 = icmp slt i32 %t716, %t717
  %t719 = zext i1 %t718 to i8
  %t720 = icmp ne i8 %t719, 0
  br i1 %t720, label %L1298, label %L1299  ; ELSIF cond
L1298:
  ; [sparrow-http-http_2.adb:913:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 6, ptr %output_s12479)
  br label %L1295
L1299:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:915:28]
  ; ASSIGN .Going_Away :=
  %t725 = getelementptr i8, ptr %this_s12475, i64 20820  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t725  ; assignment
  br label %L1295
  ; -- END IF
L1295:
  br label %L1253
  ; -- alternative #9 body (L1262)
L1262:
  ; [sparrow-http-http_2.adb:918:25]
  ; IF statement
  ; -- evaluate condition
  %t727 = load i32, ptr %length_s12481, !range !8
  %t728 = add i32 0, 4
  %t729 = icmp ne i32 %t727, %t728
  %t730 = zext i1 %t729 to i8
  %t731 = icmp ne i8 %t730, 0
  br i1 %t731, label %L1301, label %L1302  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1301:
  ; [sparrow-http-http_2.adb:919:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 6, ptr %output_s12479)
  br label %L1300
L1302:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:921:28]
  ; CALL On_Window_Update
  ; apply On_Window_Update (procedure)
  %t736 = load i32, ptr %stream_s12484, !range !8
  %t737 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.738 = load {ptr, ptr}, ptr %t737
  call void @sparrow__http__http_2__on_window_update_s3537626487(ptr %this_s12475, i32 %t736, {ptr, ptr} %fat.738, ptr %output_s12479)
  br label %L1300
  ; -- END IF
L1300:
  br label %L1253
  ; -- alternative #10 body (L1263)
L1263:
  ; [sparrow-http-http_2.adb:924:25]
  ; IF statement
  ; -- evaluate condition
  %t741 = getelementptr i8, ptr %this_s12475, i64 20846  ; field
  %t742 = load i32, ptr %t741  ; .Block_Stream
  %t743 = add i32 0, 0
  %t744 = icmp eq i32 %t742, %t743
  %t745 = zext i1 %t744 to i8
  %t746 = icmp ne i8 %t745, 0
  br i1 %t746, label %L1304, label %L1305  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1304:
  ; [sparrow-http-http_2.adb:925:28]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__http_2__fail_s4073256807(ptr %this_s12475, i32 1, ptr %output_s12479)
  br label %L1303
L1305:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:927:28]
  ; CALL Add_To_Block
  ; apply Add_To_Block (procedure)
  %t751 = load ptr, ptr %payload__renamed_addr_s12487  ; renamed address
  %fat.752 = load {ptr, ptr}, ptr %t751
  call void @sparrow__http__http_2__add_to_block_s3119287863(ptr %this_s12475, {ptr, ptr} %fat.752, ptr %output_s12479)
  ; [sparrow-http-http_2.adb:928:28]
  ; IF statement
  ; -- evaluate condition
  %t755 = getelementptr i8, ptr %this_s12475, i64 20819  ; field
  %t756 = load i8, ptr %t755  ; .Failed
  %t758 = icmp ne i8 %t756, 0
  %t759 = xor i1 %t758, 1
  %t757 = zext i1 %t759 to i8
  %t760 = icmp ne i8 %t757, 0
  br label %Landthen_check1309
Landthen_check1309:
  br i1 %t760, label %Landthen_right1307, label %Landthen_done1308
Landthen_right1307:
  %t761 = load i8, ptr %flags_s12483
  %t764 = zext i8 %t761 to i32
  %t763 = and i32 %t764, 4
  %t765 = and i32 %t763, 255  ; wrap at the modulus
  %t766 = trunc i32 %t765 to i8
  %t767 = add i32 0, 0
  %t769 = zext i8 %t766 to i32
  %t768 = icmp ne i32 %t769, %t767
  %t770 = zext i1 %t768 to i8
  %t771 = icmp ne i8 %t770, 0
  br label %Landthen_merge1310
Landthen_merge1310:
  br label %Landthen_done1308
Landthen_done1308:
  %t772 = phi i1 [ false, %Landthen_check1309 ], [ %t771, %Landthen_merge1310 ]
  %t773 = zext i1 %t772 to i8
  %t774 = icmp ne i8 %t773, 0
  br i1 %t774, label %L1311, label %L1312  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1311:
  ; [sparrow-http-http_2.adb:929:31]
  ; CALL Finish_Block
  ; apply Finish_Block (procedure)
  call void @sparrow__http__http_2__finish_block_s2575740067(ptr %this_s12475, ptr %output_s12479)
  br label %L1306
L1312:
  br label %L1306
  ; -- END IF
L1306:
  br label %L1303
  ; -- END IF
L1303:
  br label %L1253
  ; -- alternative #11 body (L1264)
L1264:
  br label %L1253
  ; -- END CASE (L1253)
L1253:
  br label %L1236
  ; -- END IF
L1236:
  ; [sparrow-http-http_2.adb:937:13]
  ; ASSIGN Position :=
  %t777 = load i32, ptr %position_s12480, !range !8
  %t778 = add i32 0, 9
  %t780 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t777, i32 %t778)
  %t781 = extractvalue {i32, i1} %t780, 0
  %t782 = extractvalue {i32, i1} %t780, 1
  br i1 %t782, label %L1313, label %L1314, !prof !0
L1313:
  br label %L1141  ; arithmetic overflow
L1314:
  %t783 = load i32, ptr %length_s12481, !range !8
  %t785 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t781, i32 %t783)
  %t786 = extractvalue {i32, i1} %t785, 0
  %t787 = extractvalue {i32, i1} %t785, 1
  br i1 %t787, label %L1315, label %L1316, !prof !0
L1315:
  br label %L1141  ; arithmetic overflow
L1316:
  %t791 = icmp sge i32 %t786, 0
  %t792 = icmp sle i32 %t786, 2147483647
  %t793 = and i1 %t791, %t792
  br i1 %t793, label %L1318, label %L1317, !prof !1
L1317:
  br label %L1141  ; bound check
L1318:
  store i32 %t786, ptr %position_s12480  ; assignment
  ; -- back to loop header
  br label %L1164
  ; -- END LOOP (L1166)
L1166:
  ; [sparrow-http-http_2.adb:940:7]
  ; ASSIGN Used :=
  %t794 = load i32, ptr %position_s12480, !range !8
  %t796 = load {ptr, ptr}, ptr %input_s12476
  %a.bounds.797 = extractvalue {ptr, ptr} %t796, 1
  %a1.first.addr.798 = getelementptr inbounds i32, ptr %a.bounds.797, i32 0
  %a1.first.799 = load i32, ptr %a1.first.addr.798
  %t801 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t794, i32 %a1.first.799)
  %t802 = extractvalue {i32, i1} %t801, 0
  %t803 = extractvalue {i32, i1} %t801, 1
  br i1 %t803, label %L1319, label %L1320, !prof !0
L1319:
  br label %L1141  ; arithmetic overflow
L1320:
  %t807 = icmp sge i32 %t802, 0
  %t808 = icmp sle i32 %t802, 2147483647
  %t809 = and i1 %t807, %t808
  br i1 %t809, label %L1322, label %L1321, !prof !1
L1321:
  br label %L1141  ; bound check
L1322:
  store i32 %t802, ptr %used_s12478  ; assignment
  ret void
}


; ============================================================
; FUNCTION Failed
  ; [sparrow-http-http_2.adb:943:4]
; ============================================================
define i8 @sparrow__http__http_2__failed_s3105768098(ptr nonnull readonly nocapture dereferenceable(20901) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12489 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:943:60]
  ; RETURN from Failed
  %t6 = getelementptr i8, ptr %this_s12489, i64 20819  ; field
  %t7 = load i8, ptr %t6  ; .Failed
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Going_Away
  ; [sparrow-http-http_2.adb:944:4]
; ============================================================
define i8 @sparrow__http__http_2__going_away_s3105768098(ptr nonnull readonly nocapture dereferenceable(20901) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12490 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:944:64]
  ; RETURN from Going_Away
  %t6 = getelementptr i8, ptr %this_s12490, i64 20820  ; field
  %t7 = load i8, ptr %t6  ; .Going_Away
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t7
}


; ============================================================
; FUNCTION Open_Streams
  ; [sparrow-http-http_2.adb:945:4]
; ============================================================
define i32 @sparrow__http__http_2__open_streams_s4196658564(ptr nonnull readonly nocapture dereferenceable(20901) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12491 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:945:66]
  ; RETURN from Open_Streams
  %t6 = getelementptr i8, ptr %this_s12491, i64 16407  ; field
  %t7 = load i32, ptr %t6  ; .Open_Count
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t7
}


; ============================================================
; PROCEDURE Next_Event
  ; [sparrow-http-http_2.adb:947:4]
; ============================================================
define void @sparrow__http__http_2__next_event_s2492957547(ptr nonnull noalias nocapture dereferenceable(20901) %p0, ptr nonnull noalias nocapture dereferenceable(11) %p1) {
entry:
  %t13 = alloca [11 x i8]  ; record aggregate
  %this_s12492 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %item_s12493 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:949:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12492, i64 20813  ; field
  %t7 = load i32, ptr %t6  ; .Event_Count
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1332, label %L1333  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1332:
  ; [sparrow-http-http_2.adb:950:10]
  ; ASSIGN Item :=
  %t14 = getelementptr i8, ptr %t13, i64 0  ; field
  store i8 0, ptr %t14
  %t16 = getelementptr i8, ptr %t13, i64 1  ; field
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 100
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L1335, label %L1334, !prof !1
L1334:
  br label %L1336
L1336:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L1335:
  store i32 %t17, ptr %t16
  %t24 = getelementptr i8, ptr %t13, i64 5  ; field
  %t25 = add i32 0, 0
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L1338, label %L1337, !prof !1
L1337:
  br label %L1336  ; bound check
L1338:
  store i32 %t25, ptr %t24
  %t31 = getelementptr i8, ptr %t13, i64 9  ; field
  store i16 200, ptr %t31
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12493, ptr %t13, i64 11, i1 false)
  ; [sparrow-http-http_2.adb:951:10]
  ; RETURN from Next_Event
  ret void
L1333:
  br label %L1331
  ; -- END IF
L1331:
  ; [sparrow-http-http_2.adb:953:7]
  ; ASSIGN Item :=
  %t36 = getelementptr i8, ptr %this_s12492, i64 16411  ; field
  %t38 = getelementptr i8, ptr %this_s12492, i64 20811  ; field
  %t39 = load i16, ptr %t38  ; .First_Event
  %t40 = zext i16 %t39 to i32
  %t41 = zext i32 %t40 to i64
  %a.elt.addr = getelementptr inbounds [11 x i8], ptr %t36, i64 %t41  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12493, ptr %a.elt.addr, i64 11, i1 false)
  ; [sparrow-http-http_2.adb:954:7]
  ; ASSIGN .First_Event :=
  %t45 = getelementptr i8, ptr %this_s12492, i64 20811  ; field
  %t47 = getelementptr i8, ptr %this_s12492, i64 20811  ; field
  %t48 = load i16, ptr %t47  ; .First_Event
  %t49 = add i32 0, 1
  %t51 = zext i16 %t48 to i32
  %t52 = add i32 %t51, %t49
  %t53 = add i32 0, 400  ; modulus
  %t54 = urem i32 %t52, %t53
  %t55 = trunc i32 %t54 to i16
  store i16 %t55, ptr %t45  ; assignment
  ; [sparrow-http-http_2.adb:955:7]
  ; ASSIGN .Event_Count :=
  %t57 = getelementptr i8, ptr %this_s12492, i64 20813  ; field
  %t59 = getelementptr i8, ptr %this_s12492, i64 20813  ; field
  %t60 = load i32, ptr %t59  ; .Event_Count
  %t61 = add i32 0, 1
  %t63 = sub nsw i32 %t60, %t61  ; wrapping here is erroneous or impossible
  %t66 = icmp sge i32 %t63, 0
  %t67 = icmp sle i32 %t63, 400
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L1340, label %L1339, !prof !1
L1339:
  br label %L1336  ; bound check
L1340:
  store i32 %t63, ptr %t57  ; assignment
  ret void
}


; ============================================================
; FUNCTION Head
  ; [sparrow-http-http_2.adb:958:4]
; ============================================================
define {ptr, ptr} @sparrow__http__http_2__head_s2760089970(ptr nonnull readonly dereferenceable(20901) %p0, i32 %p1) inlinehint {
entry:
  %place_s12495 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1342, label %L1341, !prof !1  ; stack extent probe
L1341:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1342
L1342:
  %this_s12494 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12495
  ; [sparrow-http-http_2.adb:958:72]
  ; RETURN from Head
  ; apply Content (function)
  %t6 = getelementptr i8, ptr %this_s12494, i64 5407  ; field
  %t7 = load i32, ptr %place_s12495, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 10  ; field
  %t12 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t11)
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = mul i64 %t24, 1
  %a.block.bytes = add i64 %t25, 8  ; bounds and elements together
  %a.bounds.27 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.28 = getelementptr i8, ptr %a.bounds.27, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.27, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.28, ptr %a.data, i64 %t25, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.27, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Buffer_Body
  ; [sparrow-http-http_2.adb:960:4]
; ============================================================
define void @sparrow__http__http_2__buffer_body_s3014758914(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %place_s12497 = alloca i32
  %item__renamed_addr_s12499 = alloca ptr  ; renamed address slot
  %t76 = alloca [11 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1344, label %L1343, !prof !1  ; stack extent probe
L1343:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1344
L1344:
  %this_s12496 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12497
  %output_s12498 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %this_s12496, i64 5407  ; field
  %t7 = load i32, ptr %place_s12497, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12499
  ; [sparrow-http-http_2.adb:963:7]
  ; ASSIGN .Handling :=
  %t11 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t12 = getelementptr i8, ptr %t11, i64 9  ; field
  ; bound check omitted: the operands confine the value to Body_Handling
  store i8 1, ptr %t12  ; assignment
  ; [sparrow-http-http_2.adb:964:7]
  ; IF statement
  ; -- evaluate condition
  %t14 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t15 = getelementptr i8, ptr %t14, i64 52  ; field
  %t16 = load i64, ptr %t15  ; .Declared_Length
  ; apply Long (type conversion)
  %t18 = getelementptr i8, ptr %this_s12496, i64 0  ; field
  %t19 = getelementptr i8, ptr %t18, i64 4  ; field
  %t20 = load i32, ptr %t19  ; .Max_Body_Length
  ; bound check omitted: the operands confine the value to Long
  %t21 = sext i32 %t20 to i64
  %t22 = icmp sgt i64 %t16, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check1348
Lorelse_check1348:
  br i1 %t24, label %Lorelse_done1347, label %Lorelse_right1346
Lorelse_right1346:
  %t25 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t26 = getelementptr i8, ptr %t25, i64 60  ; field
  %t27 = load i64, ptr %t26  ; .Received_Total
  ; apply Long (type conversion)
  %t29 = getelementptr i8, ptr %this_s12496, i64 0  ; field
  %t30 = getelementptr i8, ptr %t29, i64 4  ; field
  %t31 = load i32, ptr %t30  ; .Max_Body_Length
  ; bound check omitted: the operands confine the value to Long
  %t32 = sext i32 %t31 to i64
  %t33 = icmp sgt i64 %t27, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge1349
Lorelse_merge1349:
  br label %Lorelse_done1347
Lorelse_done1347:
  %t36 = phi i1 [ true, %Lorelse_check1348 ], [ %t35, %Lorelse_merge1349 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L1350, label %L1351  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1350:
  ; [sparrow-http-http_2.adb:967:10]
  ; CALL Refuse
  ; apply Refuse (procedure)
  %t40 = load i32, ptr %place_s12497, !range !9
  call void @sparrow__http__http_2__refuse_s2309721709(ptr %this_s12496, i32 %t40, i16 413, ptr %output_s12498)
  ; [sparrow-http-http_2.adb:968:10]
  ; IF statement
  ; -- evaluate condition
  %t43 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 4  ; field
  %t45 = load i8, ptr %t44  ; .Receiving
  %t47 = icmp ne i8 %t45, 0
  %t48 = xor i1 %t47, 1
  %t46 = zext i1 %t48 to i8
  %t49 = icmp ne i8 %t46, 0
  br label %Landthen_check1355
Landthen_check1355:
  br i1 %t49, label %Landthen_right1353, label %Landthen_done1354
Landthen_right1353:
  %t50 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t51 = getelementptr i8, ptr %t50, i64 5  ; field
  %t52 = load i8, ptr %t51  ; .Sending
  %t54 = icmp ne i8 %t52, 0
  %t55 = xor i1 %t54, 1
  %t53 = zext i1 %t55 to i8
  %t56 = icmp ne i8 %t53, 0
  br label %Landthen_merge1356
Landthen_merge1356:
  br label %Landthen_done1354
Landthen_done1354:
  %t57 = phi i1 [ false, %Landthen_check1355 ], [ %t56, %Landthen_merge1356 ]
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L1357, label %L1358  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1357:
  ; [sparrow-http-http_2.adb:969:13]
  ; CALL Close_Lane
  ; apply Close_Lane (procedure)
  %t61 = load i32, ptr %place_s12497, !range !9
  call void @sparrow__http__http_2__close_lane_s2308111691(ptr %this_s12496, i32 %t61, i8 0, ptr %output_s12498)
  br label %L1352
L1358:
  br label %L1352
  ; -- END IF
L1352:
  ; [sparrow-http-http_2.adb:971:10]
  ; RETURN from Buffer_Body
  ret void
L1351:
  br label %L1345
  ; -- END IF
L1345:
  ; [sparrow-http-http_2.adb:973:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t65 = getelementptr i8, ptr %t64, i64 4  ; field
  %t66 = load i8, ptr %t65  ; .Receiving
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L1360, label %L1361  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1360:
  ; [sparrow-http-http_2.adb:974:10]
  ; CALL Credit_Stream
  ; apply Credit_Stream (procedure)
  %t69 = load i32, ptr %place_s12497, !range !9
  %t70 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t71 = getelementptr i8, ptr %t70, i64 31  ; field
  %t72 = getelementptr i8, ptr %t71, i64 16  ; field
  %t73 = load i32, ptr %t72  ; .Length
  call void @sparrow__http__http_2__credit_stream_s2813422029(ptr %this_s12496, i32 %t69, i32 %t73, ptr %output_s12498)
  br label %L1359
L1361:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:976:10]
  ; CALL Push_Event
  ; apply Push_Event (procedure)
  %t77 = getelementptr i8, ptr %t76, i64 0  ; field
  store i8 2, ptr %t77
  %t79 = getelementptr i8, ptr %t76, i64 1  ; field
  %t80 = load i32, ptr %place_s12497, !range !9
  store i32 %t80, ptr %t79
  %t81 = getelementptr i8, ptr %t76, i64 5  ; field
  %t82 = load ptr, ptr %item__renamed_addr_s12499  ; renamed address
  %t83 = getelementptr i8, ptr %t82, i64 0  ; field
  %t84 = load i32, ptr %t83  ; .Id
  store i32 %t84, ptr %t81
  %t85 = getelementptr i8, ptr %t76, i64 9  ; field
  store i16 200, ptr %t85
  call void @sparrow__http__http_2__push_event_s3239838349(ptr %this_s12496, ptr %t76, ptr %output_s12498)
  br label %L1359
  ; -- END IF
L1359:
  ret void
}


; ============================================================
; PROCEDURE Stream_Body
  ; [sparrow-http-http_2.adb:980:4]
; ============================================================
define void @sparrow__http__http_2__stream_body_s3048770294(ptr nonnull noalias nocapture dereferenceable(20901) %p0, i32 %p1) nounwind uwtable {
entry:
  %place_s12502 = alloca i32
  %this_s12501 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12502
  ; [sparrow-http-http_2.adb:982:7]
  ; ASSIGN .Handling :=
  %t6 = getelementptr i8, ptr %this_s12501, i64 5407  ; field
  %t7 = load i32, ptr %place_s12502, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 9  ; field
  ; bound check omitted: the operands confine the value to Body_Handling
  store i8 2, ptr %t11  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Take_Request
  ; [sparrow-http-http_2.adb:985:4]
; ============================================================
define void @sparrow__http__http_2__take_request_s3014758914(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, ptr nonnull noalias dereferenceable(21) %p2) {
entry:
  %place_s12504 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %item__renamed_addr_s12506 = alloca ptr  ; renamed address slot
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1365, label %L1364, !prof !1  ; stack extent probe
L1364:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1365
L1365:
  %this_s12503 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12504
  %into_s12505 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = getelementptr i8, ptr %this_s12503, i64 5407  ; field
  %t9 = load i32, ptr %place_s12504, !range !9
  %t10 = zext i32 %t9 to i64
  %elt.offset = sub nsw i64 %t10, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t8, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12506
  ; [sparrow-http-http_2.adb:988:7]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__buffers__clear_s2642611327(ptr %into_s12505)
  ; [sparrow-http-http_2.adb:989:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  ; apply NATURAL (type conversion)
  ; apply Long (type conversion)
  %t17 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t18 = getelementptr i8, ptr %t17, i64 10  ; field
  %t19 = getelementptr i8, ptr %t18, i64 16  ; field
  %t20 = load i32, ptr %t19  ; .Length
  ; bound check omitted: the operands confine the value to Long
  %t21 = sext i32 %t20 to i64
  %t22 = add i32 0, 40
  %t24 = sext i32 %t22 to i64
  %t25 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t21, i64 %t24)
  %t26 = extractvalue {i64, i1} %t25, 0
  %t27 = extractvalue {i64, i1} %t25, 1
  br i1 %t27, label %L1366, label %L1367, !prof !0
L1366:
  br label %L1368
L1368:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; arithmetic overflow
  unreachable
L1367:
  ; apply Long (type conversion)
  %t29 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t30 = getelementptr i8, ptr %t29, i64 31  ; field
  %t31 = getelementptr i8, ptr %t30, i64 16  ; field
  %t32 = load i32, ptr %t31  ; .Length
  ; bound check omitted: the operands confine the value to Long
  %t33 = sext i32 %t32 to i64
  %t35 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t26, i64 %t33)
  %t36 = extractvalue {i64, i1} %t35, 0
  %t37 = extractvalue {i64, i1} %t35, 1
  br i1 %t37, label %L1369, label %L1370, !prof !0
L1369:
  br label %L1368  ; arithmetic overflow
L1370:
  %t38 = sext i32 1073741824 to i64
  %t39 = icmp slt i64 %t38, %t36
  %t15 = select i1 %t39, i64 %t38, i64 %t36  ; 'MIN
  %t42 = sext i32 0 to i64
  %t43 = sext i32 2147483647 to i64
  %t44 = icmp sge i64 %t15, %t42
  %t45 = icmp sle i64 %t15, %t43
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L1372, label %L1371, !prof !1
L1371:
  br label %L1368  ; bound check
L1372:
  %t47 = trunc i64 %t15 to i32
  call void @sparrow__buffers__reserve_s2906297748(ptr %into_s12505, i32 %t47)
  ; [sparrow-http-http_2.adb:991:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Content (function)
  %t49 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t50 = getelementptr i8, ptr %t49, i64 10  ; field
  %t51 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t50)
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12505, {ptr, ptr} %t51)
  ; [sparrow-http-http_2.adb:992:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t53 = getelementptr i8, ptr %t52, i64 31  ; field
  %t54 = getelementptr i8, ptr %t53, i64 16  ; field
  %t55 = load i32, ptr %t54  ; .Length
  %t56 = add i32 0, 0
  %t57 = icmp sgt i32 %t55, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_check1376
Lorelse_check1376:
  br i1 %t59, label %Lorelse_done1375, label %Lorelse_right1374
Lorelse_right1374:
  %t60 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t61 = getelementptr i8, ptr %t60, i64 52  ; field
  %t62 = load i64, ptr %t61  ; .Declared_Length
  %t63 = add i32 0, 0
  %t65 = sext i32 %t63 to i64
  %t64 = icmp sge i64 %t62, %t65
  %t66 = zext i1 %t64 to i8
  %t67 = icmp ne i8 %t66, 0
  br label %Lorelse_merge1377
Lorelse_merge1377:
  br label %Lorelse_done1375
Lorelse_done1375:
  %t68 = phi i1 [ true, %Lorelse_check1376 ], [ %t67, %Lorelse_merge1377 ]
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L1378, label %L1379  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1378:
  ; [sparrow-http-http_2.adb:993:10]
  ; CALL Append
  ; apply Append (procedure)
  %t72 = getelementptr [16 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12505, {ptr, ptr} %fat)
  ; [sparrow-http-http_2.adb:994:10]
  ; CALL Append_Integer
  ; apply Append_Integer (procedure)
  ; apply Long (type conversion)
  %t76 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t77 = getelementptr i8, ptr %t76, i64 31  ; field
  %t78 = getelementptr i8, ptr %t77, i64 16  ; field
  %t79 = load i32, ptr %t78  ; .Length
  ; bound check omitted: the operands confine the value to Long
  %t80 = sext i32 %t79 to i64
  call void @sparrow__buffers__append_integer_s3022890010(ptr %into_s12505, i64 %t80)
  ; [sparrow-http-http_2.adb:995:10]
  ; CALL Append
  ; apply Append (procedure)
  %t82 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12505, {ptr, ptr} %t82)
  br label %L1373
L1379:
  br label %L1373
  ; -- END IF
L1373:
  ; [sparrow-http-http_2.adb:997:7]
  ; CALL Append
  ; apply Append (procedure)
  %t84 = load {ptr, ptr}, ptr @sparrow__http__http_2__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12505, {ptr, ptr} %t84)
  ; [sparrow-http-http_2.adb:998:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Content (function)
  %t86 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t87 = getelementptr i8, ptr %t86, i64 31  ; field
  %t88 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t87)
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12505, {ptr, ptr} %t88)
  ; [sparrow-http-http_2.adb:999:7]
  ; CALL Free
  ; apply Free (procedure)
  %t89 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t90 = getelementptr i8, ptr %t89, i64 31  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t90)
  ; [sparrow-http-http_2.adb:1000:7]
  ; CALL Free
  ; apply Free (procedure)
  %t91 = load ptr, ptr %item__renamed_addr_s12506  ; renamed address
  %t92 = getelementptr i8, ptr %t91, i64 10  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t92)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Received
  ; [sparrow-http-http_2.adb:1003:4]
; ============================================================
define {ptr, ptr} @sparrow__http__http_2__received_s2760089970(ptr nonnull readonly dereferenceable(20901) %p0, i32 %p1) inlinehint {
entry:
  %place_s12509 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1381, label %L1380, !prof !1  ; stack extent probe
L1380:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1381
L1381:
  %this_s12508 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12509
  ; [sparrow-http-http_2.adb:1003:76]
  ; RETURN from Received
  ; apply Content (function)
  %t6 = getelementptr i8, ptr %this_s12508, i64 5407  ; field
  %t7 = load i32, ptr %place_s12509, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 31  ; field
  %t12 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t11)
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = mul i64 %t24, 1
  %a.block.bytes = add i64 %t25, 8  ; bounds and elements together
  %a.bounds.27 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.28 = getelementptr i8, ptr %a.bounds.27, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.27, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.28, ptr %a.data, i64 %t25, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.27, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Take_Body
  ; [sparrow-http-http_2.adb:1005:4]
; ============================================================
define void @sparrow__http__http_2__take_body_s2813422029(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i32 %p2, ptr nonnull noalias dereferenceable(21) %p3) {
entry:
  %place_s12511 = alloca i32
  %count_s12512 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1383, label %L1382, !prof !1  ; stack extent probe
L1382:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1383
L1383:
  %this_s12510 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12511
  store i32 %p2, ptr %count_s12512
  %output_s12513 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:1007:7]
  ; CALL Consume
  ; apply Consume (procedure)
  %t6 = getelementptr i8, ptr %this_s12510, i64 5407  ; field
  %t7 = load i32, ptr %place_s12511, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 31  ; field
  %t12 = load i32, ptr %count_s12512, !range !8
  call void @sparrow__buffers__consume_s2906297748(ptr %t11, i32 %t12)
  ; [sparrow-http-http_2.adb:1008:7]
  ; CALL Credit_Stream
  ; apply Credit_Stream (procedure)
  %t14 = load i32, ptr %place_s12511, !range !9
  %t15 = load i32, ptr %count_s12512, !range !8
  call void @sparrow__http__http_2__credit_stream_s2813422029(ptr %this_s12510, i32 %t14, i32 %t15, ptr %output_s12513)
  ret void
}


; ============================================================
; FUNCTION Body_Ended
  ; [sparrow-http-http_2.adb:1011:4]
; ============================================================
define i8 @sparrow__http__http_2__body_ended_s3335419251(ptr nonnull readonly nocapture dereferenceable(20901) %p0, i32 %p1) inlinehint nounwind uwtable {
entry:
  %place_s12515 = alloca i32
  %this_s12514 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12515
  ; [sparrow-http-http_2.adb:1012:42]
  ; RETURN from Body_Ended
  %t6 = getelementptr i8, ptr %this_s12514, i64 5407  ; field
  %t7 = load i32, ptr %place_s12515, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 4  ; field
  %t12 = load i8, ptr %t11  ; .Receiving
  %t14 = icmp ne i8 %t12, 0
  %t15 = xor i1 %t14, 1
  %t13 = zext i1 %t15 to i8
  %t16 = icmp ne i8 %t13, 0
  br label %Landthen_check1388
Landthen_check1388:
  br i1 %t16, label %Landthen_right1386, label %Landthen_done1387
Landthen_right1386:
  %t18 = getelementptr i8, ptr %this_s12514, i64 5407  ; field
  %t19 = load i32, ptr %place_s12515, !range !9
  %t20 = zext i32 %t19 to i64
  %elt.offset.21 = sub nsw i64 %t20, 1  ; index - A'FIRST
  %a.elt.addr.22 = getelementptr inbounds [110 x i8], ptr %t18, i64 %elt.offset.21  ; &A (I) (composite component)
  %t23 = getelementptr i8, ptr %a.elt.addr.22, i64 31  ; field
  %t24 = getelementptr i8, ptr %t23, i64 16  ; field
  %t25 = load i32, ptr %t24  ; .Length
  %t26 = add i32 0, 0
  %t27 = icmp eq i32 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br label %Landthen_merge1389
Landthen_merge1389:
  br label %Landthen_done1387
Landthen_done1387:
  %t30 = phi i1 [ false, %Landthen_check1388 ], [ %t29, %Landthen_merge1389 ]
  %t31 = zext i1 %t30 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t31
}


; ============================================================
; FUNCTION Body_Too_Long
  ; [sparrow-http-http_2.adb:1014:4]
; ============================================================
define i8 @sparrow__http__http_2__body_too_long_s3335419251(ptr nonnull readonly nocapture dereferenceable(20901) %p0, i32 %p1) inlinehint nounwind uwtable {
entry:
  %place_s12517 = alloca i32
  %this_s12516 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12517
  ; [sparrow-http-http_2.adb:1015:43]
  ; RETURN from Body_Too_Long
  %t6 = getelementptr i8, ptr %this_s12516, i64 5407  ; field
  %t7 = load i32, ptr %place_s12517, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 60  ; field
  %t12 = load i64, ptr %t11  ; .Received_Total
  %t14 = getelementptr i8, ptr %this_s12516, i64 0  ; field
  %t15 = getelementptr i8, ptr %t14, i64 8  ; field
  %t16 = load i64, ptr %t15  ; .Max_Streamed_Length
  %t17 = icmp sgt i64 %t12, %t16
  %t18 = zext i1 %t17 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t18
}


; ============================================================
; PROCEDURE Encode_Lines
  ; [sparrow-http-http_2.adb:1021:4]
; ============================================================
define void @sparrow__http__http_2__encode_lines_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %header_lines_s12520 = alloca {ptr, ptr}
  %line_first_s12521 = alloca i32
  %line_last_s12522 = alloca i32
  %colon_s12523 = alloca i32
  %name_first_s12524 = alloca i32
  %name_last_s12525 = alloca i32
  %name_s12526 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.218 = alloca [2 x i32]  ; bounds for 1 dims
  %value_first_s12527 = alloca i32
  %symbol__component_s12528 = alloca ptr  ; the component this iteration names
  %t229 = alloca i64  ; which component the iteration is at
  %a.bounds.slot.403 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1393, label %L1392, !prof !1  ; stack extent probe
L1392:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1393
L1393:
  %into_s12519 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %header_lines_s12520
  ; [sparrow-http-http_2.adb:1023:7]
  ; VAR Line_First : i32
  %t6 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %line_first_s12521
  ; [sparrow-http-http_2.adb:1025:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1394
  ; -- loop header (L1394)
L1394:
  ; -- WHILE condition
  %t11 = load i32, ptr %line_first_s12521, !range !7
  %t13 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp sle i32 %t11, %a1.last
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L1395, label %L1396  ; WHILE cond -> body/exit
  ; -- loop body (L1395)
L1395:
  ; [sparrow-http-http_2.adb:1026:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:1027:13]
  ; VAR Line_Last : i32
  %t20 = load i32, ptr %line_first_s12521, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t20, ptr %line_last_s12522
  ; [sparrow-http-http_2.adb:1028:13]
  ; VAR Colon : i32
  %t21 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t21, ptr %colon_s12523
  ; [sparrow-http-http_2.adb:1030:13]
  ; LOOP (anonymous)
  %iteration.mark.22 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1397
  ; -- loop header (L1397)
L1397:
  ; -- WHILE condition
  %t23 = load i32, ptr %line_last_s12522, !range !8
  %t25 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.bounds.26 = extractvalue {ptr, ptr} %t25, 1
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = icmp sle i32 %t23, %a1.last.28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Landthen_check1402
Landthen_check1402:
  br i1 %t31, label %Landthen_right1400, label %Landthen_done1401
Landthen_right1400:
  ; apply Header_Lines (symbol)
  %t32 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = load i32, ptr %line_last_s12522, !range !8
  %a.last = sext i32 %t39 to i64
  %t41 = sext i32 %a1.first.36 to i64
  %t42 = sext i32 %a1.last.38 to i64
  %index.offset = sub i64 %a.last, %t41  ; index - first
  %t44 = sub i64 %t42, %t41
  %t45 = add i64 %t44, 1
  %t46 = icmp slt i64 %t45, 1
  %index.room = select i1 %t46, i64 0, i64 %t45  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1403, label %L1404, !prof !0
L1403:
  br label %L1405
L1405:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; index check failed
  unreachable
L1404:
  %t50 = sext i32 %t39 to i64
  %t51 = sext i32 %a1.first.36 to i64
  %elt.offset = sub nsw i64 %t50, %t51  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t56 = icmp ne i8 %a.elt, 13
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Landthen_merge1406
Landthen_merge1406:
  br label %Landthen_done1401
Landthen_done1401:
  %t59 = phi i1 [ false, %Landthen_check1402 ], [ %t58, %Landthen_merge1406 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L1398, label %L1399  ; WHILE cond -> body/exit
  ; -- loop body (L1398)
L1398:
  ; [sparrow-http-http_2.adb:1031:16]
  ; IF statement
  ; -- evaluate condition
  %t62 = load i32, ptr %colon_s12523, !range !8
  %t63 = add i32 0, 0
  %t64 = icmp eq i32 %t62, %t63
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br label %Landthen_check1410
Landthen_check1410:
  br i1 %t66, label %Landthen_right1408, label %Landthen_done1409
Landthen_right1408:
  ; apply Header_Lines (symbol)
  %t67 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.data.68 = extractvalue {ptr, ptr} %t67, 0
  %a.bounds.69 = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t74 = load i32, ptr %line_last_s12522, !range !8
  %a.last.75 = sext i32 %t74 to i64
  %t76 = sext i32 %a1.first.71 to i64
  %t77 = sext i32 %a1.last.73 to i64
  %index.offset.78 = sub i64 %a.last.75, %t76  ; index - first
  %t79 = sub i64 %t77, %t76
  %t80 = add i64 %t79, 1
  %t81 = icmp slt i64 %t80, 1
  %index.room.82 = select i1 %t81, i64 0, i64 %t80  ; the elements
  %index.outside.83 = icmp uge i64 %index.offset.78, %index.room.82
  br i1 %index.outside.83, label %L1411, label %L1412, !prof !0
L1411:
  br label %L1405  ; index check failed
L1412:
  %t84 = sext i32 %t74 to i64
  %t85 = sext i32 %a1.first.71 to i64
  %elt.offset.86 = sub nsw i64 %t84, %t85  ; index - A'FIRST
  %a.elt.addr.87 = getelementptr inbounds i8, ptr %a.data.68, i64 %elt.offset.86  ; &A (I)
  %a.elt.88 = load i8, ptr %a.elt.addr.87  ; A (I)
  %t89 = add i8 0, 58
  %t90 = icmp eq i8 %a.elt.88, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Landthen_merge1413
Landthen_merge1413:
  br label %Landthen_done1409
Landthen_done1409:
  %t93 = phi i1 [ false, %Landthen_check1410 ], [ %t92, %Landthen_merge1413 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L1414, label %L1415  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1414:
  ; [sparrow-http-http_2.adb:1032:19]
  ; ASSIGN Colon :=
  %t96 = load i32, ptr %line_last_s12522, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t96, ptr %colon_s12523  ; assignment
  br label %L1407
L1415:
  br label %L1407
  ; -- END IF
L1407:
  ; [sparrow-http-http_2.adb:1034:16]
  ; ASSIGN Line_Last :=
  %t98 = load i32, ptr %line_last_s12522, !range !8
  %t99 = add i32 0, 1
  %t101 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t98, i32 %t99)
  %t102 = extractvalue {i32, i1} %t101, 0
  %t103 = extractvalue {i32, i1} %t101, 1
  br i1 %t103, label %L1416, label %L1417, !prof !0
L1416:
  br label %L1405  ; arithmetic overflow
L1417:
  %t107 = icmp sge i32 %t102, 0
  %t108 = icmp sle i32 %t102, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L1419, label %L1418, !prof !1
L1418:
  br label %L1405  ; bound check
L1419:
  store i32 %t102, ptr %line_last_s12522  ; assignment
  ; -- back to loop header
  br label %L1397
  ; -- END LOOP (L1399)
L1399:
  ; [sparrow-http-http_2.adb:1037:13]
  ; IF statement
  ; -- evaluate condition
  %t110 = load i32, ptr %colon_s12523, !range !8
  %t111 = load i32, ptr %line_first_s12521, !range !7
  %t112 = icmp sgt i32 %t110, %t111
  %t113 = zext i1 %t112 to i8
  %t114 = icmp ne i8 %t113, 0
  br i1 %t114, label %L1421, label %L1422  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1421:
  ; [sparrow-http-http_2.adb:1038:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:1039:19]
  ; CONST Name_First : i32
  %t115 = load i32, ptr %line_first_s12521, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t115, ptr %name_first_s12524
  ; [sparrow-http-http_2.adb:1040:19]
  ; CONST Name_Last : i32
  %t116 = load i32, ptr %colon_s12523, !range !8
  %t117 = add i32 0, 1
  %t119 = sub nsw i32 %t116, %t117  ; wrapping here is erroneous or impossible
  store i32 %t119, ptr %name_last_s12525
  ; [sparrow-http-http_2.adb:1041:19]
  ; VAR Name : {ptr, ptr}
  %t120 = load i32, ptr %name_last_s12525, !range !8
  %t121 = load i32, ptr %name_first_s12524, !range !7
  %t123 = sub nsw i32 %t120, %t121  ; wrapping here is erroneous or impossible
  %t124 = add i32 0, 1
  %t126 = add nsw i32 %t123, %t124  ; wrapping here is erroneous or impossible
  %t130 = icmp slt i32 1, 1
  %t131 = icmp sgt i32 %t126, 2147483647
  %t132 = or i1 %t130, %t131
  %t133 = icmp sle i32 1, %t126
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L1423, label %L1424, !prof !0
L1423:
  br label %L1405  ; index range not compatible with index subtype
L1424:
  ; apply Header_Lines (symbol)
  %t135 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.data.136 = extractvalue {ptr, ptr} %t135, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %t142 = load i32, ptr %name_first_s12524, !range !7
  %t143 = load i32, ptr %name_last_s12525, !range !8
  %t144 = icmp slt i32 %t142, %a1.first.139
  %t145 = icmp sgt i32 %t142, %a1.last.141
  %t146 = or i1 %t144, %t145
  %t147 = icmp slt i32 %t143, %a1.first.139
  %t148 = or i1 %t146, %t147
  %t149 = icmp sgt i32 %t143, %a1.last.141
  %t150 = or i1 %t148, %t149
  %t151 = icmp sle i32 %t142, %t143
  %t152 = and i1 %t150, %t151
  br i1 %t152, label %L1425, label %L1426, !prof !0
L1425:
  br label %L1405  ; slice bound outside array
L1426:
  %t153 = sub i32 %t142, %a1.first.139
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.136, i32 %t153  ; &A (slice'FIRST)
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t142, ptr %a1.first.addr.156
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t143, ptr %a1.last.addr.157
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t161 = sext i32 1 to i64
  %t162 = sext i32 %t126 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %a.bounds.167 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %t172 = sext i32 %a1.first.169 to i64
  %t173 = sext i32 %a1.last.171 to i64
  %t174 = sub i64 %t173, %t172
  %t175 = add i64 %t174, 1
  %t176 = icmp sgt i64 %t172, %t173
  %t177 = select i1 %t176, i64 0, i64 %t175
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = sext i32 %a1.first.179 to i64
  %t183 = sext i32 %a1.last.181 to i64
  %t184 = sub i64 %t183, %t182
  %t185 = add i64 %t184, 1
  %t186 = icmp sgt i64 %t182, %t183
  %t187 = select i1 %t186, i64 0, i64 %t185
  %t188 = sext i32 1 to i64
  %t189 = sext i32 %t126 to i64
  %t190 = sub i64 %t189, %t188
  %t191 = add i64 %t190, 1
  %t192 = icmp sgt i64 %t188, %t189
  %t193 = select i1 %t192, i64 0, i64 %t191
  %t194 = icmp ne i64 %t187, 0
  %t195 = icmp ne i64 %t166, 0
  %t196 = or i1 %t194, %t195
  %t197 = icmp ne i64 %t177, %t193
  %t198 = and i1 %t197, %t196
  br i1 %t198, label %L1427, label %L1428, !prof !0
L1427:
  br label %L1405  ; length check failed
L1428:
  %a.data.199 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.200 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.200, i32 1
  %a1.last.204 = load i32, ptr %a1.last.addr.203
  %t205 = sext i32 %a1.first.202 to i64
  %t206 = sext i32 %a1.last.204 to i64
  %t207 = sub i64 %t206, %t205
  %t208 = add i64 %t207, 1
  %t209 = icmp sgt i64 %t205, %t206
  %t210 = select i1 %t209, i64 0, i64 %t208
  %stack.now.211 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.212 = ptrtoint ptr %stack.now.211 to i64
  %frame.reaches = sub i64 %stack.now.addr.212, %t210  ; where this frame reaches
  %stack.floor.214 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.215 = icmp ugt i64 %frame.reaches, %stack.floor.214
  br i1 %stack.fits.215, label %L1430, label %L1429, !prof !1  ; stack extent probe
L1429:
  call void @__ada_stack_check(i64 %t210)  ; storage exhaustion check
  br label %L1430
L1430:
  %t216 = alloca i8, i64 %t210, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t216)
  call void @llvm.memcpy.p0.p0.i64(ptr %t216, ptr %a.data.199, i64 %t210, i1 false)
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.slot.218, i32 0
  store i32 1, ptr %a1.first.addr.219
  %a1.last.addr.220 = getelementptr inbounds i32, ptr %a.bounds.slot.218, i32 1
  store i32 %t126, ptr %a1.last.addr.220
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t216, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr %a.bounds.slot.218, 1
  store {ptr, ptr} %fat.222, ptr %name_s12526
  ; [sparrow-http-http_2.adb:1042:19]
  ; VAR Value_First : i32
  %t223 = load i32, ptr %colon_s12523, !range !8
  %t224 = add i32 0, 1
  %t226 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t223, i32 %t224)
  %t227 = extractvalue {i32, i1} %t226, 0
  %t228 = extractvalue {i32, i1} %t226, 1
  br i1 %t228, label %L1431, label %L1432, !prof !0
L1431:
  br label %L1405  ; arithmetic overflow
L1432:
  store i32 %t227, ptr %value_first_s12527
  ; [sparrow-http-http_2.adb:1044:19]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t230 = load {ptr, ptr}, ptr %name_s12526
  %a.data.231 = extractvalue {ptr, ptr} %t230, 0
  %a.bounds.232 = extractvalue {ptr, ptr} %t230, 1
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.232, i32 0
  %a1.first.234 = load i32, ptr %a1.first.addr.233
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %a.bounds.232, i32 1
  %a1.last.236 = load i32, ptr %a1.last.addr.235
  %t237 = sext i32 %a1.first.234 to i64
  %t238 = sext i32 %a1.last.236 to i64
  %t239 = sub i64 %t238, %t237
  %t240 = add i64 %t239, 1
  %t241 = icmp sgt i64 %t237, %t238
  %t242 = select i1 %t241, i64 0, i64 %t240
  %Symbol.last = sub i64 %t242, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t242, 0
  br i1 %Symbol.none, label %L1436, label %L1433, !prof !5  ; -> loop.exit / loop.init
L1433:
  store i64 0, ptr %t229
  %iteration.mark.246 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1434
L1434:
  %t247 = load i64, ptr %t229
  %a.elt.addr.248 = getelementptr inbounds i8, ptr %a.data.231, i64 %t247  ; &A (I)
  store ptr %a.elt.addr.248, ptr %symbol__component_s12528  ; the component this iteration names
  ; [sparrow-http-http_2.adb:1045:22]
  ; IF statement
  ; -- evaluate condition
  %t250 = load ptr, ptr %symbol__component_s12528  ; renamed address
  %t249 = load i8, ptr %t250
  %t251 = add i8 0, 65
  %t252 = add i8 0, 90
  %t253 = zext i8 %t249 to i32
  %t254 = zext i8 %t251 to i32
  %t255 = zext i8 %t252 to i32
  %t256 = icmp sge i32 %t253, %t254
  %t257 = icmp sle i32 %t253, %t255
  %t258 = and i1 %t256, %t257
  %t259 = zext i1 %t258 to i8
  %t260 = icmp ne i8 %t259, 0
  br i1 %t260, label %L1438, label %L1439  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1438:
  ; [sparrow-http-http_2.adb:1046:25]
  ; ASSIGN Symbol :=
  %t264 = load ptr, ptr %symbol__component_s12528  ; renamed address
  %t263 = load i8, ptr %t264
  %t265 = zext i8 %t263 to i32
  %t266 = add i32 0, 32
  %t268 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t265, i32 %t266)
  %t269 = extractvalue {i32, i1} %t268, 0
  %t270 = extractvalue {i32, i1} %t268, 1
  br i1 %t270, label %L1440, label %L1441, !prof !0
L1440:
  br label %L1405  ; arithmetic overflow
L1441:
  %t271 = icmp slt i32 %t269, 0
  br i1 %t271, label %L1444, label %L1442, !prof !0
L1442:
  %t272 = icmp sgt i32 %t269, 255
  br i1 %t272, label %L1444, label %L1443, !prof !0
L1444:
  br label %L1405  ; 'VAL
L1443:
  %t273 = trunc i32 %t269 to i8
  %t274 = load ptr, ptr %symbol__component_s12528  ; renamed address
  %t277 = zext i8 %t273 to i32
  %t278 = icmp sge i32 %t277, 0
  %t279 = icmp sle i32 %t277, 255
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L1446, label %L1445, !prof !1
L1445:
  br label %L1405  ; bound check
L1446:
  store i8 %t273, ptr %t274  ; assignment
  br label %L1437
L1439:
  br label %L1437
  ; -- END IF
L1437:
  br label %L1435
L1435:
  %t281 = icmp eq i64 %t247, %Symbol.last
  br i1 %t281, label %L1436, label %L1447  ; -> loop.exit / loop.inc
L1447:
  %t282 = add nsw i64 %t247, 1
  store i64 %t282, ptr %t229
  br label %L1434
L1436:
  ; [sparrow-http-http_2.adb:1049:19]
  ; LOOP (anonymous)
  %iteration.mark.283 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1448
  ; -- loop header (L1448)
L1448:
  ; -- WHILE condition
  %t284 = load i32, ptr %value_first_s12527, !range !8
  %t285 = load i32, ptr %line_last_s12522, !range !8
  %t286 = icmp slt i32 %t284, %t285
  %t287 = zext i1 %t286 to i8
  %t288 = icmp ne i8 %t287, 0
  br label %Landthen_check1453
Landthen_check1453:
  br i1 %t288, label %Landthen_right1451, label %Landthen_done1452
Landthen_right1451:
  ; apply Header_Lines (symbol)
  %t289 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.data.290 = extractvalue {ptr, ptr} %t289, 0
  %a.bounds.291 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  %t296 = load i32, ptr %value_first_s12527, !range !8
  %a.last.297 = sext i32 %t296 to i64
  %t298 = sext i32 %a1.first.293 to i64
  %t299 = sext i32 %a1.last.295 to i64
  %index.offset.300 = sub i64 %a.last.297, %t298  ; index - first
  %t301 = sub i64 %t299, %t298
  %t302 = add i64 %t301, 1
  %t303 = icmp slt i64 %t302, 1
  %index.room.304 = select i1 %t303, i64 0, i64 %t302  ; the elements
  %index.outside.305 = icmp uge i64 %index.offset.300, %index.room.304
  br i1 %index.outside.305, label %L1454, label %L1455, !prof !0
L1454:
  br label %L1405  ; index check failed
L1455:
  %t306 = sext i32 %t296 to i64
  %t307 = sext i32 %a1.first.293 to i64
  %elt.offset.308 = sub nsw i64 %t306, %t307  ; index - A'FIRST
  %a.elt.addr.309 = getelementptr inbounds i8, ptr %a.data.290, i64 %elt.offset.308  ; &A (I)
  %a.elt.310 = load i8, ptr %a.elt.addr.309  ; A (I)
  %t311 = add i8 0, 32
  %t312 = icmp eq i8 %a.elt.310, %t311
  %t313 = zext i1 %t312 to i8
  %t314 = icmp ne i8 %t313, 0
  br label %Landthen_merge1456
Landthen_merge1456:
  br label %Landthen_done1452
Landthen_done1452:
  %t315 = phi i1 [ false, %Landthen_check1453 ], [ %t314, %Landthen_merge1456 ]
  %t316 = zext i1 %t315 to i8
  %t317 = icmp ne i8 %t316, 0
  br i1 %t317, label %L1449, label %L1450  ; WHILE cond -> body/exit
  ; -- loop body (L1449)
L1449:
  ; [sparrow-http-http_2.adb:1050:22]
  ; ASSIGN Value_First :=
  %t318 = load i32, ptr %value_first_s12527, !range !8
  %t319 = add i32 0, 1
  %t321 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t318, i32 %t319)
  %t322 = extractvalue {i32, i1} %t321, 0
  %t323 = extractvalue {i32, i1} %t321, 1
  br i1 %t323, label %L1457, label %L1458, !prof !0
L1457:
  br label %L1405  ; arithmetic overflow
L1458:
  %t327 = icmp sge i32 %t322, 0
  %t328 = icmp sle i32 %t322, 2147483647
  %t329 = and i1 %t327, %t328
  br i1 %t329, label %L1460, label %L1459, !prof !1
L1459:
  br label %L1405  ; bound check
L1460:
  store i32 %t322, ptr %value_first_s12527  ; assignment
  ; -- back to loop header
  br label %L1448
  ; -- END LOOP (L1450)
L1450:
  ; [sparrow-http-http_2.adb:1052:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Connection_Specific (function)
  %t330 = load {ptr, ptr}, ptr %name_s12526
  %t331 = call i8 @sparrow__http__http_2__is_connection_specific_s3862502820({ptr, ptr} %t330)
  %t333 = icmp ne i8 %t331, 0
  %t334 = xor i1 %t333, 1
  %t332 = zext i1 %t334 to i8
  %t335 = icmp ne i8 %t332, 0
  br label %Landthen_check1464
Landthen_check1464:
  br i1 %t335, label %Landthen_right1462, label %Landthen_done1463
Landthen_right1462:
  %t337 = load {ptr, ptr}, ptr %name_s12526
  %a.bounds.338 = extractvalue {ptr, ptr} %t337, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %t343 = sext i32 %a1.first.340 to i64
  %t344 = sext i32 %a1.last.342 to i64
  %t345 = sub i64 %t344, %t343
  %t346 = add i64 %t345, 1
  %t347 = icmp sgt i64 %t343, %t344
  %t348 = select i1 %t347, i64 0, i64 %t346
  %t349 = add i32 0, 1048576
  %t351 = sext i32 %t349 to i64
  %t350 = icmp sle i64 %t348, %t351
  %t352 = zext i1 %t350 to i8
  %t353 = icmp ne i8 %t352, 0
  br label %Landthen_merge1465
Landthen_merge1465:
  br label %Landthen_done1463
Landthen_done1463:
  %t354 = phi i1 [ false, %Landthen_check1464 ], [ %t353, %Landthen_merge1465 ]
  %t355 = zext i1 %t354 to i8
  %t356 = icmp ne i8 %t355, 0
  br label %Landthen_check1468
Landthen_check1468:
  br i1 %t356, label %Landthen_right1466, label %Landthen_done1467
Landthen_right1466:
  %t357 = load i32, ptr %line_last_s12522, !range !8
  %t358 = load i32, ptr %value_first_s12527, !range !8
  %t360 = sub nsw i32 %t357, %t358  ; wrapping here is erroneous or impossible
  %t361 = add i32 0, 2
  %t362 = add i32 0, 20
  %t364 = sext i32 %t361 to i64
  %t365 = sext i32 %t362 to i64
  %t366 = icmp slt i64 %t365, 0
  br i1 %t366, label %L1470, label %L1469, !prof !0
L1470:
  br label %L1405  ; negative exponent
L1469:
  %t367 = icmp sgt i64 %t365, 30
  br i1 %t367, label %L1471, label %L1472, !prof !0
L1471:
  br label %L1405  ; exponentiation overflow
L1472:
  %t368 = icmp ult i64 %t365, 64
  %t369 = shl i64 1, %t365  ; 2 ** N
  %t370 = select i1 %t368, i64 %t369, i64 0
  %t371 = trunc i64 %t370 to i32
  %t372 = icmp sle i32 %t360, %t371
  %t373 = zext i1 %t372 to i8
  %t374 = icmp ne i8 %t373, 0
  br label %Landthen_merge1473
Landthen_merge1473:
  br label %Landthen_done1467
Landthen_done1467:
  %t375 = phi i1 [ false, %Landthen_check1468 ], [ %t374, %Landthen_merge1473 ]
  %t376 = zext i1 %t375 to i8
  %t377 = icmp ne i8 %t376, 0
  br i1 %t377, label %L1474, label %L1475  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1474:
  ; [sparrow-http-http_2.adb:1055:22]
  ; CALL Encode_Field
  ; apply Encode_Field (procedure)
  %t379 = load {ptr, ptr}, ptr %name_s12526
  ; apply Header_Lines (symbol)
  %t380 = load {ptr, ptr}, ptr %header_lines_s12520
  %a.data.381 = extractvalue {ptr, ptr} %t380, 0
  %a.bounds.382 = extractvalue {ptr, ptr} %t380, 1
  %a1.first.addr.383 = getelementptr inbounds i32, ptr %a.bounds.382, i32 0
  %a1.first.384 = load i32, ptr %a1.first.addr.383
  %a1.last.addr.385 = getelementptr inbounds i32, ptr %a.bounds.382, i32 1
  %a1.last.386 = load i32, ptr %a1.last.addr.385
  %t387 = load i32, ptr %value_first_s12527, !range !8
  %t388 = load i32, ptr %line_last_s12522, !range !8
  %t389 = add i32 0, 1
  %t391 = sub nsw i32 %t388, %t389  ; wrapping here is erroneous or impossible
  %t392 = icmp slt i32 %t387, %a1.first.384
  %t393 = icmp sgt i32 %t387, %a1.last.386
  %t394 = or i1 %t392, %t393
  %t395 = icmp slt i32 %t391, %a1.first.384
  %t396 = or i1 %t394, %t395
  %t397 = icmp sgt i32 %t391, %a1.last.386
  %t398 = or i1 %t396, %t397
  %t399 = icmp sle i32 %t387, %t391
  %t400 = and i1 %t398, %t399
  br i1 %t400, label %L1476, label %L1477, !prof !0
L1476:
  br label %L1405  ; slice bound outside array
L1477:
  %t401 = sub i32 %t387, %a1.first.384
  %slice.data.402 = getelementptr inbounds [1 x i8], ptr %a.data.381, i32 %t401  ; &A (slice'FIRST)
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %a.bounds.slot.403, i32 0
  store i32 %t387, ptr %a1.first.addr.404
  %a1.last.addr.405 = getelementptr inbounds i32, ptr %a.bounds.slot.403, i32 1
  store i32 %t391, ptr %a1.last.addr.405
  %fat.data.406 = insertvalue {ptr, ptr} undef, ptr %slice.data.402, 0
  %fat.407 = insertvalue {ptr, ptr} %fat.data.406, ptr %a.bounds.slot.403, 1
  call void @sparrow__http__hpack__encode_field_s2995909397(ptr %into_s12519, {ptr, ptr} %t379, {ptr, ptr} %fat.407)
  br label %L1461
L1475:
  br label %L1461
  ; -- END IF
L1461:
  br label %L1420
L1422:
  br label %L1420
  ; -- END IF
L1420:
  ; [sparrow-http-http_2.adb:1059:13]
  ; ASSIGN Line_First :=
  %t408 = load i32, ptr %line_last_s12522, !range !8
  %t409 = add i32 0, 2
  %t411 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t408, i32 %t409)
  %t412 = extractvalue {i32, i1} %t411, 0
  %t413 = extractvalue {i32, i1} %t411, 1
  br i1 %t413, label %L1478, label %L1479, !prof !0
L1478:
  br label %L1405  ; arithmetic overflow
L1479:
  %t417 = icmp sge i32 %t412, 1
  %t418 = icmp sle i32 %t412, 2147483647
  %t419 = and i1 %t417, %t418
  br i1 %t419, label %L1481, label %L1480, !prof !1
L1480:
  br label %L1405  ; bound check
L1481:
  store i32 %t412, ptr %line_first_s12521  ; assignment
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L1394
  ; -- END LOOP (L1396)
L1396:
  ret void
}


; ============================================================
; PROCEDURE Respond
  ; [sparrow-http-http_2.adb:1064:4]
; ============================================================
define void @sparrow__http__http_2__respond_s3585442641(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, i16 %p2, {ptr, ptr} %p3, ptr nonnull noalias dereferenceable(21) %p4, i64 %p5, i8 %p6, ptr nonnull noalias dereferenceable(21) %p7) {
entry:
  %place_s12531 = alloca i32
  %status_s12532 = alloca i16
  %header_lines_s12533 = alloca {ptr, ptr}
  %content_length_s12535 = alloca i64
  %finished_s12536 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %item__renamed_addr_s12538 = alloca ptr  ; renamed address slot
  %block_s12540 = alloca [21 x i8], align 8  ; record type
  %ends_s12541 = alloca i8, align 4
  %ss.mark.66 = alloca { ptr, i64, i64 }
  %digits_of_s12542 = alloca [21 x i8], align 8  ; record type
  %sent_s12543 = alloca i32
  %size_s12544 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t245 = alloca [21 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1483, label %L1482, !prof !1  ; stack extent probe
L1482:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1483
L1483:
  %this_s12530 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12531
  store i16 %p2, ptr %status_s12532
  store {ptr, ptr} %p3, ptr %header_lines_s12533
  %content_s12534 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  store i64 %p5, ptr %content_length_s12535
  store i8 %p6, ptr %finished_s12536
  %output_s12537 = getelementptr i8, ptr %p7, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = getelementptr i8, ptr %this_s12530, i64 5407  ; field
  %t9 = load i32, ptr %place_s12531, !range !9
  %t10 = zext i32 %t9 to i64
  %elt.offset = sub nsw i64 %t10, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t8, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12538
  ; [sparrow-http-http_2.adb:1075:7]
  ; VAR Block : ptr
  %t13 = getelementptr i8, ptr %block_s12540, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 21, i1 false)  ; cleared
  %t14 = getelementptr i8, ptr %block_s12540, i64 0
  %t15 = add i32 0, 0
  %t18 = icmp sge i32 %t15, 0
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1485, label %L1484, !prof !1
L1484:
  br label %L1486
L1486:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1485:
  %t22 = getelementptr i8, ptr %t14, i64 16  ; Length default
  store i32 %t15, ptr %t22
  %t24 = getelementptr i8, ptr %t14, i64 20  ; Overflowed default
  store i8 0, ptr %t24
  %t25 = getelementptr i8, ptr %t14, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t25  ; access default = null
  ; [sparrow-http-http_2.adb:1076:7]
  ; CONST Ends : i8
  %t26 = load i8, ptr %finished_s12536, !range !10
  %t27 = icmp ne i8 %t26, 0
  br label %Landthen_check1489
Landthen_check1489:
  br i1 %t27, label %Landthen_right1487, label %Landthen_done1488
Landthen_right1487:
  %t29 = getelementptr i8, ptr %content_s12534, i64 16  ; field
  %t30 = load i32, ptr %t29  ; .Length
  %t31 = add i32 0, 0
  %t32 = icmp eq i32 %t30, %t31
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br label %Landthen_merge1490
Landthen_merge1490:
  br label %Landthen_done1488
Landthen_done1488:
  %t35 = phi i1 [ false, %Landthen_check1489 ], [ %t34, %Landthen_merge1490 ]
  %t36 = zext i1 %t35 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t36, ptr %ends_s12541
  ; [sparrow-http-http_2.adb:1078:7]
  ; IF statement
  ; -- evaluate condition
  %t37 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t38 = getelementptr i8, ptr %t37, i64 0  ; field
  %t39 = load i32, ptr %t38  ; .Id
  %t40 = add i32 0, 0
  %t41 = icmp eq i32 %t39, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br label %Lorelse_check1494
Lorelse_check1494:
  br i1 %t43, label %Lorelse_done1493, label %Lorelse_right1492
Lorelse_right1492:
  %t44 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t45 = getelementptr i8, ptr %t44, i64 6  ; field
  %t46 = load i8, ptr %t45  ; .Responded
  %t47 = icmp ne i8 %t46, 0
  br label %Lorelse_merge1495
Lorelse_merge1495:
  br label %Lorelse_done1493
Lorelse_done1493:
  %t48 = phi i1 [ true, %Lorelse_check1494 ], [ %t47, %Lorelse_merge1495 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L1496, label %L1497  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1496:
  ; [sparrow-http-http_2.adb:1079:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %content_s12534)
  ; [sparrow-http-http_2.adb:1080:10]
  ; RETURN from Respond
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L1497:
  br label %L1491
  ; -- END IF
L1491:
  ; [sparrow-http-http_2.adb:1082:7]
  ; ASSIGN .Responded :=
  %t53 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t54 = getelementptr i8, ptr %t53, i64 6  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t54  ; assignment
  ; [sparrow-http-http_2.adb:1083:7]
  ; CALL Encode_Status
  ; apply Encode_Status (procedure)
  %t57 = load i16, ptr %status_s12532, !range !11
  call void @sparrow__http__hpack__encode_status_s3242111476(ptr %block_s12540, i16 %t57)
  ; [sparrow-http-http_2.adb:1084:7]
  ; CALL Encode_Lines
  ; apply Encode_Lines (procedure)
  %t59 = load {ptr, ptr}, ptr %header_lines_s12533
  call void @sparrow__http__http_2__encode_lines_s3228682939(ptr %block_s12540, {ptr, ptr} %t59)
  ; [sparrow-http-http_2.adb:1085:7]
  ; IF statement
  ; -- evaluate condition
  %t60 = load i64, ptr %content_length_s12535
  %t61 = add i32 0, 0
  %t63 = sext i32 %t61 to i64
  %t62 = icmp sge i64 %t60, %t63
  %t64 = zext i1 %t62 to i8
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L1499, label %L1500  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1499:
  ; [sparrow-http-http_2.adb:1086:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.67 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.67, ptr %ss.mark.66
  ; [sparrow-http-http_2.adb:1087:13]
  ; VAR Digits_Of : ptr
  %t68 = getelementptr i8, ptr %digits_of_s12542, i64 0
  call void @llvm.memset.p0.i64(ptr %t68, i8 0, i64 21, i1 false)  ; cleared
  %t69 = getelementptr i8, ptr %digits_of_s12542, i64 0
  %t70 = add i32 0, 0
  %t73 = icmp sge i32 %t70, 0
  %t74 = icmp sle i32 %t70, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L1502, label %L1501, !prof !1
L1501:
  br label %L1486  ; bound check
L1502:
  %t76 = getelementptr i8, ptr %t69, i64 16  ; Length default
  store i32 %t70, ptr %t76
  %t78 = getelementptr i8, ptr %t69, i64 20  ; Overflowed default
  store i8 0, ptr %t78
  %t79 = getelementptr i8, ptr %t69, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t79  ; access default = null
  ; [sparrow-http-http_2.adb:1089:13]
  ; CALL Append_Integer
  ; apply Append_Integer (procedure)
  %t81 = load i64, ptr %content_length_s12535
  call void @sparrow__buffers__append_integer_s3022890010(ptr %digits_of_s12542, i64 %t81)
  ; [sparrow-http-http_2.adb:1090:13]
  ; IF statement
  ; -- evaluate condition
  %t83 = getelementptr i8, ptr %digits_of_s12542, i64 16  ; field
  %t84 = load i32, ptr %t83  ; .Length
  %t85 = add i32 0, 20
  %t86 = icmp sle i32 %t84, %t85
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L1504, label %L1505  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1504:
  ; [sparrow-http-http_2.adb:1091:16]
  ; CALL Encode_Field
  ; apply Encode_Field (procedure)
  %t90 = getelementptr [14 x i8], ptr @.str22, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd24, 1
  ; apply Content (function)
  %t94 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %digits_of_s12542)
  call void @sparrow__http__hpack__encode_field_s2995909397(ptr %block_s12540, {ptr, ptr} %fat, {ptr, ptr} %t94)
  br label %L1503
L1505:
  br label %L1503
  ; -- END IF
L1503:
  ; [sparrow-http-http_2.adb:1093:13]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %digits_of_s12542)
  %ss.mark.held.96 = load { ptr, i64, i64 }, ptr %ss.mark.66
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.96)  ; secondary stack master left
  br label %L1498
L1500:
  br label %L1498
  ; -- END IF
L1498:
  ; [sparrow-http-http_2.adb:1098:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:1099:10]
  ; VAR Sent : i32
  %t97 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t97, ptr %sent_s12543
  ; [sparrow-http-http_2.adb:1100:10]
  ; VAR Size : i32
  ; [sparrow-http-http_2.adb:1102:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1506
  ; -- loop header (L1506)
L1506:
  br label %L1507
  ; -- loop body (L1507)
L1507:
  ; [sparrow-http-http_2.adb:1103:13]
  ; ASSIGN Size :=
  %t102 = getelementptr i8, ptr %block_s12540, i64 16  ; field
  %t103 = load i32, ptr %t102  ; .Length
  %t104 = load i32, ptr %sent_s12543, !range !8
  %t106 = sub nsw i32 %t103, %t104  ; wrapping here is erroneous or impossible
  %t107 = icmp slt i32 16384, %t106
  %t99 = select i1 %t107, i32 16384, i32 %t106  ; 'MIN
  %t111 = icmp sge i32 %t99, 0
  %t112 = icmp sle i32 %t99, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L1510, label %L1509, !prof !1
L1509:
  br label %L1486  ; bound check
L1510:
  store i32 %t99, ptr %size_s12544  ; assignment
  ; [sparrow-http-http_2.adb:1104:13]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t115 = load i32, ptr %size_s12544, !range !8
  ; [sparrow-http-http_2.adb:1105:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t116 = load i32, ptr %sent_s12543, !range !8
  %t117 = add i32 0, 0
  %t118 = icmp eq i32 %t116, %t117
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L1512, label %L1513  ; IF expression condition
L1512:
  br label %L1514
L1514:
  br label %L1511
L1513:
  br label %L1515
L1515:
  br label %L1511
L1511:
  %t123 = phi i32 [ 1, %L1514 ], [ 9, %L1515 ]
  %t126 = zext i8 0 to i32
  %t127 = zext i8 255 to i32
  %t128 = icmp uge i32 %t123, %t126
  %t129 = icmp sge i32 %t123, 0
  %t130 = and i1 %t129, %t128
  %t131 = icmp ule i32 %t123, %t127
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L1517, label %L1516, !prof !1
L1516:
  br label %L1486  ; bound check
L1517:
  %t133 = trunc i32 %t123 to i8
  ; [sparrow-http-http_2.adb:1106:17]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t134 = load i32, ptr %sent_s12543, !range !8
  %t135 = load i32, ptr %size_s12544, !range !8
  %t137 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t134, i32 %t135)
  %t138 = extractvalue {i32, i1} %t137, 0
  %t139 = extractvalue {i32, i1} %t137, 1
  br i1 %t139, label %L1519, label %L1520, !prof !0
L1519:
  br label %L1486  ; arithmetic overflow
L1520:
  %t141 = getelementptr i8, ptr %block_s12540, i64 16  ; field
  %t142 = load i32, ptr %t141  ; .Length
  %t143 = icmp eq i32 %t138, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L1521, label %L1522  ; IF expression condition
L1521:
  br label %L1523
L1523:
  br label %L1518
L1522:
  %t147 = add i32 0, 0
  br label %L1524
L1524:
  br label %L1518
L1518:
  %t148 = phi i32 [ 4, %L1523 ], [ %t147, %L1524 ]
  ; [sparrow-http-http_2.adb:1107:20]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t149 = load i32, ptr %sent_s12543, !range !8
  %t150 = add i32 0, 0
  %t151 = icmp eq i32 %t149, %t150
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br label %Landthen_check1528
Landthen_check1528:
  br i1 %t153, label %Landthen_right1526, label %Landthen_done1527
Landthen_right1526:
  %t154 = load i8, ptr %ends_s12541, !range !10
  %t155 = icmp ne i8 %t154, 0
  br label %Landthen_merge1529
Landthen_merge1529:
  br label %Landthen_done1527
Landthen_done1527:
  %t156 = phi i1 [ false, %Landthen_check1528 ], [ %t155, %Landthen_merge1529 ]
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L1530, label %L1531  ; IF expression condition
L1530:
  br label %L1532
L1532:
  br label %L1525
L1531:
  %t160 = add i32 0, 0
  br label %L1533
L1533:
  br label %L1525
L1525:
  %t161 = phi i32 [ 1, %L1532 ], [ %t160, %L1533 ]
  %t162 = or i32 %t148, %t161
  %t163 = and i32 %t162, 255  ; wrap at the modulus
  %t164 = trunc i32 %t163 to i8
  %t165 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t166 = getelementptr i8, ptr %t165, i64 0  ; field
  %t167 = load i32, ptr %t166  ; .Id
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12537, i32 %t115, i8 %t133, i8 %t164, i32 %t167)
  ; [sparrow-http-http_2.adb:1109:13]
  ; IF statement
  ; -- evaluate condition
  %t168 = load i32, ptr %size_s12544, !range !8
  %t169 = add i32 0, 0
  %t170 = icmp sgt i32 %t168, %t169
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br i1 %t172, label %L1535, label %L1536  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1535:
  ; [sparrow-http-http_2.adb:1110:16]
  ; CALL Append
  ; apply Append (procedure)
  %t175 = getelementptr i8, ptr %block_s12540, i64 0  ; field
  %t176 = load {ptr, ptr}, ptr %t175  ; .Data
  %a.data = extractvalue {ptr, ptr} %t176, 0
  %a.bounds = extractvalue {ptr, ptr} %t176, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t183 = icmp eq ptr %a.data, null
  br i1 %t183, label %L1537, label %L1538, !prof !0
L1537:
  br label %L1486  ; access check (null dereference)
L1538:
  %t184 = load i32, ptr %sent_s12543, !range !8
  %t185 = add i32 0, 1
  %t187 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t184, i32 %t185)
  %t188 = extractvalue {i32, i1} %t187, 0
  %t189 = extractvalue {i32, i1} %t187, 1
  br i1 %t189, label %L1539, label %L1540, !prof !0
L1539:
  br label %L1486  ; arithmetic overflow
L1540:
  %t190 = load i32, ptr %sent_s12543, !range !8
  %t191 = load i32, ptr %size_s12544, !range !8
  %t193 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t190, i32 %t191)
  %t194 = extractvalue {i32, i1} %t193, 0
  %t195 = extractvalue {i32, i1} %t193, 1
  br i1 %t195, label %L1541, label %L1542, !prof !0
L1541:
  br label %L1486  ; arithmetic overflow
L1542:
  %t196 = icmp slt i32 %t188, %a1.first
  %t197 = icmp sgt i32 %t188, %a1.last
  %t198 = or i1 %t196, %t197
  %t199 = icmp slt i32 %t194, %a1.first
  %t200 = or i1 %t198, %t199
  %t201 = icmp sgt i32 %t194, %a1.last
  %t202 = or i1 %t200, %t201
  %t203 = icmp sle i32 %t188, %t194
  %t204 = and i1 %t202, %t203
  br i1 %t204, label %L1543, label %L1544, !prof !0
L1543:
  br label %L1486  ; slice bound outside array
L1544:
  %t205 = sub i32 %t188, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t205  ; &A (slice'FIRST)
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t188, ptr %a1.first.addr.208
  %a1.last.addr.209 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t194, ptr %a1.last.addr.209
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_s3228682939(ptr %output_s12537, {ptr, ptr} %fat.211)
  br label %L1534
L1536:
  br label %L1534
  ; -- END IF
L1534:
  ; [sparrow-http-http_2.adb:1112:13]
  ; ASSIGN Sent :=
  %t212 = load i32, ptr %sent_s12543, !range !8
  %t213 = load i32, ptr %size_s12544, !range !8
  %t215 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t212, i32 %t213)
  %t216 = extractvalue {i32, i1} %t215, 0
  %t217 = extractvalue {i32, i1} %t215, 1
  br i1 %t217, label %L1545, label %L1546, !prof !0
L1545:
  br label %L1486  ; arithmetic overflow
L1546:
  %t221 = icmp sge i32 %t216, 0
  %t222 = icmp sle i32 %t216, 2147483647
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L1548, label %L1547, !prof !1
L1547:
  br label %L1486  ; bound check
L1548:
  store i32 %t216, ptr %sent_s12543  ; assignment
  ; [sparrow-http-http_2.adb:1113:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t224 = load i32, ptr %sent_s12543, !range !8
  %t226 = getelementptr i8, ptr %block_s12540, i64 16  ; field
  %t227 = load i32, ptr %t226  ; .Length
  %t228 = icmp sge i32 %t224, %t227
  %t229 = zext i1 %t228 to i8
  %t230 = icmp ne i8 %t229, 0
  br i1 %t230, label %L1508, label %L1549
L1549:
  ; -- back to loop header
  br label %L1506
  ; -- END LOOP (L1508)
L1508:
  ; [sparrow-http-http_2.adb:1116:7]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %block_s12540)
  ; [sparrow-http-http_2.adb:1118:7]
  ; IF statement
  ; -- evaluate condition
  %t232 = load i8, ptr %ends_s12541, !range !10
  %t233 = icmp ne i8 %t232, 0
  br i1 %t233, label %L1551, label %L1552  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1551:
  ; [sparrow-http-http_2.adb:1119:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %content_s12534)
  ; [sparrow-http-http_2.adb:1120:10]
  ; CALL Response_Done
  ; apply Response_Done (procedure)
  %t236 = load i32, ptr %place_s12531, !range !9
  call void @sparrow__http__http_2__response_done_s3014758914(ptr %this_s12530, i32 %t236, ptr %output_s12537)
  br label %L1550
L1552:
  ; -- ELSE branch
  ; [sparrow-http-http_2.adb:1122:10]
  ; CALL Free
  ; apply Free (procedure)
  %t238 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t239 = getelementptr i8, ptr %t238, i64 84  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t239)
  ; [sparrow-http-http_2.adb:1123:10]
  ; ASSIGN .Output :=
  %t240 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t241 = getelementptr i8, ptr %t240, i64 84  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t241, ptr %content_s12534, i64 21, i1 false)
  ; [sparrow-http-http_2.adb:1124:10]
  ; ASSIGN Content :=
  %t246 = getelementptr i8, ptr %t245, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t246  ; access default = null
  %t247 = getelementptr i8, ptr %t245, i64 16  ; field
  %t248 = add i32 0, 0
  %t251 = icmp sge i32 %t248, 0
  %t252 = icmp sle i32 %t248, 2147483647
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L1554, label %L1553, !prof !1
L1553:
  br label %L1486  ; bound check
L1554:
  store i32 %t248, ptr %t247
  %t254 = getelementptr i8, ptr %t245, i64 20  ; field
  store i8 0, ptr %t254
  call void @llvm.memmove.p0.p0.i64(ptr %content_s12534, ptr %t245, i64 21, i1 false)
  ; [sparrow-http-http_2.adb:1125:10]
  ; ASSIGN .Output_Sent :=
  %t257 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t258 = getelementptr i8, ptr %t257, i64 105  ; field
  %t259 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t259, ptr %t258  ; assignment
  ; [sparrow-http-http_2.adb:1126:10]
  ; ASSIGN .End_After :=
  %t260 = load ptr, ptr %item__renamed_addr_s12538  ; renamed address
  %t261 = getelementptr i8, ptr %t260, i64 109  ; field
  %t262 = load i8, ptr %finished_s12536, !range !10
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t262, ptr %t261  ; assignment
  br label %L1550
  ; -- END IF
L1550:
  %ss.mark.held.263 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.263)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Push
  ; [sparrow-http-http_2.adb:1130:4]
; ============================================================
define void @sparrow__http__http_2__push_s2457566034(ptr nonnull noalias dereferenceable(20901) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %place_s12546 = alloca i32
  %data_s12547 = alloca {ptr, ptr}
  %item__renamed_addr_s12548 = alloca ptr  ; renamed address slot
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1556, label %L1555, !prof !1  ; stack extent probe
L1555:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1556
L1556:
  %this_s12545 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12546
  store {ptr, ptr} %p2, ptr %data_s12547
  %t6 = getelementptr i8, ptr %this_s12545, i64 5407  ; field
  %t7 = load i32, ptr %place_s12546, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12548
  ; [sparrow-http-http_2.adb:1133:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  %t13 = load i32, ptr %t12  ; .Id
  %t14 = add i32 0, 0
  %t15 = icmp ne i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_check1560
Landthen_check1560:
  br i1 %t17, label %Landthen_right1558, label %Landthen_done1559
Landthen_right1558:
  %t18 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t19 = getelementptr i8, ptr %t18, i64 6  ; field
  %t20 = load i8, ptr %t19  ; .Responded
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_merge1561
Landthen_merge1561:
  br label %Landthen_done1559
Landthen_done1559:
  %t22 = phi i1 [ false, %Landthen_check1560 ], [ %t21, %Landthen_merge1561 ]
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_check1564
Landthen_check1564:
  br i1 %t24, label %Landthen_right1562, label %Landthen_done1563
Landthen_right1562:
  %t25 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t26 = getelementptr i8, ptr %t25, i64 109  ; field
  %t27 = load i8, ptr %t26  ; .End_After
  %t29 = icmp ne i8 %t27, 0
  %t30 = xor i1 %t29, 1
  %t28 = zext i1 %t30 to i8
  %t31 = icmp ne i8 %t28, 0
  br label %Landthen_merge1565
Landthen_merge1565:
  br label %Landthen_done1563
Landthen_done1563:
  %t32 = phi i1 [ false, %Landthen_check1564 ], [ %t31, %Landthen_merge1565 ]
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L1566, label %L1567  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1566:
  ; [sparrow-http-http_2.adb:1134:10]
  ; IF statement
  ; -- evaluate condition
  %t35 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t36 = getelementptr i8, ptr %t35, i64 105  ; field
  %t37 = load i32, ptr %t36  ; .Output_Sent
  %t38 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t39 = getelementptr i8, ptr %t38, i64 84  ; field
  %t40 = getelementptr i8, ptr %t39, i64 16  ; field
  %t41 = load i32, ptr %t40  ; .Length
  %t42 = icmp eq i32 %t37, %t41
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L1569, label %L1570  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1569:
  ; [sparrow-http-http_2.adb:1135:13]
  ; CALL Clear
  ; apply Clear (procedure)
  %t45 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t46 = getelementptr i8, ptr %t45, i64 84  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t46)
  ; [sparrow-http-http_2.adb:1136:13]
  ; ASSIGN .Output_Sent :=
  %t47 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t48 = getelementptr i8, ptr %t47, i64 105  ; field
  %t49 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t49, ptr %t48  ; assignment
  br label %L1568
L1570:
  br label %L1568
  ; -- END IF
L1568:
  ; [sparrow-http-http_2.adb:1138:10]
  ; CALL Append
  ; apply Append (procedure)
  %t50 = load ptr, ptr %item__renamed_addr_s12548  ; renamed address
  %t51 = getelementptr i8, ptr %t50, i64 84  ; field
  %t52 = load {ptr, ptr}, ptr %data_s12547
  call void @sparrow__buffers__append_s3228682939(ptr %t51, {ptr, ptr} %t52)
  br label %L1557
L1567:
  br label %L1557
  ; -- END IF
L1557:
  ret void
}


; ============================================================
; PROCEDURE Finish
  ; [sparrow-http-http_2.adb:1142:4]
; ============================================================
define void @sparrow__http__http_2__finish_s3048770294(ptr nonnull noalias nocapture dereferenceable(20901) %p0, i32 %p1) nounwind uwtable {
entry:
  %place_s12551 = alloca i32
  %this_s12550 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %place_s12551
  ; [sparrow-http-http_2.adb:1144:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12550, i64 5407  ; field
  %t7 = load i32, ptr %place_s12551, !range !9
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t6, i64 %elt.offset  ; &A (I) (composite component)
  %t11 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t12 = load i32, ptr %t11  ; .Id
  %t13 = add i32 0, 0
  %t14 = icmp ne i32 %t12, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_check1576
Landthen_check1576:
  br i1 %t16, label %Landthen_right1574, label %Landthen_done1575
Landthen_right1574:
  %t18 = getelementptr i8, ptr %this_s12550, i64 5407  ; field
  %t19 = load i32, ptr %place_s12551, !range !9
  %t20 = zext i32 %t19 to i64
  %elt.offset.21 = sub nsw i64 %t20, 1  ; index - A'FIRST
  %a.elt.addr.22 = getelementptr inbounds [110 x i8], ptr %t18, i64 %elt.offset.21  ; &A (I) (composite component)
  %t23 = getelementptr i8, ptr %a.elt.addr.22, i64 6  ; field
  %t24 = load i8, ptr %t23  ; .Responded
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_merge1577
Landthen_merge1577:
  br label %Landthen_done1575
Landthen_done1575:
  %t26 = phi i1 [ false, %Landthen_check1576 ], [ %t25, %Landthen_merge1577 ]
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L1578, label %L1579  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1578:
  ; [sparrow-http-http_2.adb:1145:10]
  ; ASSIGN .End_After :=
  %t30 = getelementptr i8, ptr %this_s12550, i64 5407  ; field
  %t31 = load i32, ptr %place_s12551, !range !9
  %t32 = zext i32 %t31 to i64
  %elt.offset.33 = sub nsw i64 %t32, 1  ; index - A'FIRST
  %a.elt.addr.34 = getelementptr inbounds [110 x i8], ptr %t30, i64 %elt.offset.33  ; &A (I) (composite component)
  %t35 = getelementptr i8, ptr %a.elt.addr.34, i64 109  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t35  ; assignment
  br label %L1573
L1579:
  br label %L1573
  ; -- END IF
L1573:
  ret void
}


; ============================================================
; FUNCTION Pending_Data
  ; [sparrow-http-http_2.adb:1149:4]
; ============================================================
define i32 @sparrow__http__http_2__pending_data_s4196658564(ptr nonnull readonly nocapture dereferenceable(20901) %p0) {
entry:
  %total_s12553 = alloca i32
  %item__component_s12554 = alloca ptr  ; the component this iteration names
  %t6 = alloca i64  ; which component the iteration is at
  %this_s12552 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:1150:7]
  ; VAR Total : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %total_s12553
  ; [sparrow-http-http_2.adb:1152:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t8 = getelementptr i8, ptr %this_s12552, i64 5407  ; field
  %Item.last = sub i64 100, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 100, 0
  br i1 %Item.none, label %L1585, label %L1582, !prof !5  ; -> loop.exit / loop.init
L1582:
  store i64 0, ptr %t6
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1583
L1583:
  %t14 = load i64, ptr %t6
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t8, i64 %t14  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12554  ; the component this iteration names
  ; [sparrow-http-http_2.adb:1153:10]
  ; IF statement
  ; -- evaluate condition
  %t16 = load ptr, ptr %item__component_s12554  ; renamed address
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  %t18 = load i32, ptr %t17  ; .Id
  %t19 = add i32 0, 0
  %t20 = icmp ne i32 %t18, %t19
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check1589
Landthen_check1589:
  br i1 %t22, label %Landthen_right1587, label %Landthen_done1588
Landthen_right1587:
  %t23 = load ptr, ptr %item__component_s12554  ; renamed address
  %t24 = getelementptr i8, ptr %t23, i64 84  ; field
  %t25 = getelementptr i8, ptr %t24, i64 16  ; field
  %t26 = load i32, ptr %t25  ; .Length
  %t27 = load ptr, ptr %item__component_s12554  ; renamed address
  %t28 = getelementptr i8, ptr %t27, i64 105  ; field
  %t29 = load i32, ptr %t28  ; .Output_Sent
  %t30 = icmp sgt i32 %t26, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_merge1590
Landthen_merge1590:
  br label %Landthen_done1588
Landthen_done1588:
  %t33 = phi i1 [ false, %Landthen_check1589 ], [ %t32, %Landthen_merge1590 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L1591, label %L1592  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1591:
  ; [sparrow-http-http_2.adb:1154:13]
  ; ASSIGN Total :=
  ; apply NATURAL (type conversion)
  ; apply Long (type conversion)
  %t37 = load i32, ptr %total_s12553, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t38 = sext i32 %t37 to i64
  ; apply Long (type conversion)
  %t39 = load ptr, ptr %item__component_s12554  ; renamed address
  %t40 = getelementptr i8, ptr %t39, i64 84  ; field
  %t41 = getelementptr i8, ptr %t40, i64 16  ; field
  %t42 = load i32, ptr %t41  ; .Length
  %t43 = load ptr, ptr %item__component_s12554  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 105  ; field
  %t45 = load i32, ptr %t44  ; .Output_Sent
  %t47 = sub nsw i32 %t42, %t45  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Long
  %t48 = sext i32 %t47 to i64
  %t50 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t38, i64 %t48)
  %t51 = extractvalue {i64, i1} %t50, 0
  %t52 = extractvalue {i64, i1} %t50, 1
  br i1 %t52, label %L1593, label %L1594, !prof !0
L1593:
  br label %L1595
L1595:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; arithmetic overflow
  unreachable
L1594:
  ; apply Long (type conversion)
  %t54 = add i32 0, 2147483647  ; Last'LAST
  %t55 = add i32 0, 2
  %t56 = udiv i32 %t54, %t55
  ; bound check omitted: the operands confine the value to Long
  %t57 = sext i32 %t56 to i64
  %t58 = icmp slt i64 %t51, %t57
  %t36 = select i1 %t58, i64 %t51, i64 %t57  ; 'MIN
  %t61 = sext i32 0 to i64
  %t62 = sext i32 2147483647 to i64
  %t63 = icmp sge i64 %t36, %t61
  %t64 = icmp sle i64 %t36, %t62
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L1597, label %L1596, !prof !1
L1596:
  br label %L1595  ; bound check
L1597:
  %t66 = trunc i64 %t36 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t66, ptr %total_s12553  ; assignment
  br label %L1586
L1592:
  br label %L1586
  ; -- END IF
L1586:
  br label %L1584
L1584:
  %t68 = icmp eq i64 %t14, %Item.last
  br i1 %t68, label %L1585, label %L1598  ; -> loop.exit / loop.inc
L1598:
  %t69 = add nsw i64 %t14, 1
  store i64 %t69, ptr %t6
  br label %L1583
L1585:
  ; [sparrow-http-http_2.adb:1159:7]
  ; RETURN from Pending_Data
  %t70 = load i32, ptr %total_s12553, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t70
}


; ============================================================
; PROCEDURE Fill
  ; [sparrow-http-http_2.adb:1162:4]
; ============================================================
define void @sparrow__http__http_2__fill_s3356125458(ptr nonnull noalias dereferenceable(20901) %p0, ptr nonnull noalias dereferenceable(21) %p1, i32 %p2) {
entry:
  %limit_s12558 = alloca i32
  %progress_s12559 = alloca i8, align 4
  %turn_s12560 = alloca i32  ; loop parameter
  %place_s12561 = alloca i32
  %item__renamed_addr_s12562 = alloca ptr  ; renamed address slot
  %waiting_s12564 = alloca i32
  %size_s12565 = alloca i32
  %last_s12566 = alloca i8, align 4
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1600, label %L1599, !prof !1  ; stack extent probe
L1599:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1600
L1600:
  %this_s12556 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12557 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %limit_s12558
  ; [sparrow-http-http_2.adb:1163:7]
  ; VAR Progress : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %progress_s12559
  ; [sparrow-http-http_2.adb:1165:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1601
  ; -- loop header (L1601)
L1601:
  ; -- WHILE condition
  %t7 = load i8, ptr %progress_s12559, !range !10
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check1606
Landthen_check1606:
  br i1 %t8, label %Landthen_right1604, label %Landthen_done1605
Landthen_right1604:
  %t10 = getelementptr i8, ptr %output_s12557, i64 16  ; field
  %t11 = load i32, ptr %t10  ; .Length
  %t12 = load i32, ptr %limit_s12558, !range !8
  %t13 = icmp slt i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br label %Landthen_merge1607
Landthen_merge1607:
  br label %Landthen_done1605
Landthen_done1605:
  %t16 = phi i1 [ false, %Landthen_check1606 ], [ %t15, %Landthen_merge1607 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L1602, label %L1603  ; WHILE cond -> body/exit
  ; -- loop body (L1602)
L1602:
  ; [sparrow-http-http_2.adb:1166:10]
  ; ASSIGN Progress :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %progress_s12559  ; assignment
  ; [sparrow-http-http_2.adb:1167:10]
  ; FOR Turn IN  ... LOOP
  ; -- storage for loop parameter Turn
  ; -- compute range bounds
  %t21 = add i32 0, 0
  %t22 = add i32 0, 99
  ; -- loop.entry: no iteration at all if the range is null
  %Turn.range.null = icmp sgt i32 %t21, %t22
  br i1 %Turn.range.null, label %L1611, label %L1608, !prof !5  ; -> loop.exit / loop.init
L1608:
  store i32 %t21, ptr %turn_s12560
  %iteration.mark.24 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1609
L1609:
  %t25 = load i32, ptr %turn_s12560
  ; [sparrow-http-http_2.adb:1168:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t27 = getelementptr i8, ptr %output_s12557, i64 16  ; field
  %t28 = load i32, ptr %t27  ; .Length
  %t29 = load i32, ptr %limit_s12558, !range !8
  %t30 = icmp sge i32 %t28, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L1611, label %L1612
L1612:
  ; [sparrow-http-http_2.adb:1169:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:1170:16]
  ; CONST Place : i32
  %t34 = getelementptr i8, ptr %this_s12556, i64 20885  ; field
  %t35 = load i32, ptr %t34  ; .Next_Lane
  %t36 = add i32 0, 1
  %t38 = sub nsw i32 %t35, %t36  ; wrapping here is erroneous or impossible
  %t39 = load i32, ptr %turn_s12560, !range !12
  %t41 = add nsw i32 %t38, %t39  ; wrapping here is erroneous or impossible
  %t43 = urem i32 %t41, 100
  %t44 = icmp ne i32 %t43, 0
  %t45 = xor i32 %t43, 100
  %t46 = icmp slt i32 %t45, 0
  %t47 = and i1 %t44, %t46
  %t48 = add i32 %t43, 100
  %t49 = select i1 %t47, i32 %t48, i32 %t43
  %t50 = add i32 0, 1
  %t52 = add nsw i32 %t49, %t50  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t52, ptr %place_s12561
  %t54 = getelementptr i8, ptr %this_s12556, i64 5407  ; field
  %t55 = load i32, ptr %place_s12561, !range !9
  %t56 = zext i32 %t55 to i64
  %elt.offset = sub nsw i64 %t56, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t54, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__renamed_addr_s12562
  ; [sparrow-http-http_2.adb:1173:16]
  ; IF statement
  ; -- evaluate condition
  %t59 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t60 = getelementptr i8, ptr %t59, i64 0  ; field
  %t61 = load i32, ptr %t60  ; .Id
  %t62 = add i32 0, 0
  %t63 = icmp ne i32 %t61, %t62
  %t64 = zext i1 %t63 to i8
  %t65 = icmp ne i8 %t64, 0
  br label %Landthen_check1616
Landthen_check1616:
  br i1 %t65, label %Landthen_right1614, label %Landthen_done1615
Landthen_right1614:
  %t66 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t67 = getelementptr i8, ptr %t66, i64 6  ; field
  %t68 = load i8, ptr %t67  ; .Responded
  %t69 = icmp ne i8 %t68, 0
  br label %Landthen_merge1617
Landthen_merge1617:
  br label %Landthen_done1615
Landthen_done1615:
  %t70 = phi i1 [ false, %Landthen_check1616 ], [ %t69, %Landthen_merge1617 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check1620
Landthen_check1620:
  br i1 %t72, label %Landthen_right1618, label %Landthen_done1619
Landthen_right1618:
  %t73 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t74 = getelementptr i8, ptr %t73, i64 5  ; field
  %t75 = load i8, ptr %t74  ; .Sending
  %t76 = icmp ne i8 %t75, 0
  br label %Landthen_merge1621
Landthen_merge1621:
  br label %Landthen_done1619
Landthen_done1619:
  %t77 = phi i1 [ false, %Landthen_check1620 ], [ %t76, %Landthen_merge1621 ]
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br label %Landthen_check1624
Landthen_check1624:
  br i1 %t79, label %Landthen_right1622, label %Landthen_done1623
Landthen_right1622:
  %t80 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t81 = getelementptr i8, ptr %t80, i64 105  ; field
  %t82 = load i32, ptr %t81  ; .Output_Sent
  %t83 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t84 = getelementptr i8, ptr %t83, i64 84  ; field
  %t85 = getelementptr i8, ptr %t84, i64 16  ; field
  %t86 = load i32, ptr %t85  ; .Length
  %t87 = icmp sle i32 %t82, %t86
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br label %Landthen_merge1625
Landthen_merge1625:
  br label %Landthen_done1623
Landthen_done1623:
  %t90 = phi i1 [ false, %Landthen_check1624 ], [ %t89, %Landthen_merge1625 ]
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br i1 %t92, label %L1626, label %L1627  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1626:
  ; [sparrow-http-http_2.adb:1176:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-http_2.adb:1177:22]
  ; CONST Waiting : i32
  %t93 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t94 = getelementptr i8, ptr %t93, i64 84  ; field
  %t95 = getelementptr i8, ptr %t94, i64 16  ; field
  %t96 = load i32, ptr %t95  ; .Length
  %t97 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t98 = getelementptr i8, ptr %t97, i64 105  ; field
  %t99 = load i32, ptr %t98  ; .Output_Sent
  %t101 = sub nsw i32 %t96, %t99  ; wrapping here is erroneous or impossible
  store i32 %t101, ptr %waiting_s12564
  ; [sparrow-http-http_2.adb:1178:22]
  ; CONST Size : i32
  ; apply NATURAL (type conversion)
  ; apply Long (type conversion)
  %t105 = load i32, ptr %waiting_s12564, !range !8
  %t106 = icmp slt i32 16384, %t105
  %t103 = select i1 %t106, i32 16384, i32 %t105  ; 'MIN
  %t107 = sext i32 %t103 to i64
  %t109 = add i32 0, 0
  %t111 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t112 = getelementptr i8, ptr %t111, i64 76  ; field
  %t113 = load i64, ptr %t112  ; .Send_Window
  %t115 = getelementptr i8, ptr %this_s12556, i64 20869  ; field
  %t116 = load i64, ptr %t115  ; .Send_Window
  %t117 = icmp slt i64 %t113, %t116
  %t110 = select i1 %t117, i64 %t113, i64 %t116  ; 'MIN
  %t118 = sext i32 %t109 to i64
  %t119 = icmp sgt i64 %t118, %t110
  %t108 = select i1 %t119, i64 %t118, i64 %t110  ; 'MAX
  %t120 = icmp slt i64 %t107, %t108
  %t102 = select i1 %t120, i64 %t107, i64 %t108  ; 'MIN
  %t123 = sext i32 0 to i64
  %t124 = sext i32 2147483647 to i64
  %t125 = icmp sge i64 %t102, %t123
  %t126 = icmp sle i64 %t102, %t124
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L1629, label %L1628, !prof !1
L1628:
  br label %L1630
L1630:
  %t128 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t128)  ; bound check
  unreachable
L1629:
  %t129 = trunc i64 %t102 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t129, ptr %size_s12565
  ; [sparrow-http-http_2.adb:1183:22]
  ; CONST Last : i8
  %t130 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t131 = getelementptr i8, ptr %t130, i64 109  ; field
  %t132 = load i8, ptr %t131  ; .End_After
  %t133 = icmp ne i8 %t132, 0
  br label %Landthen_check1633
Landthen_check1633:
  br i1 %t133, label %Landthen_right1631, label %Landthen_done1632
Landthen_right1631:
  %t134 = load i32, ptr %size_s12565, !range !8
  %t135 = load i32, ptr %waiting_s12564, !range !8
  %t136 = icmp eq i32 %t134, %t135
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br label %Landthen_merge1634
Landthen_merge1634:
  br label %Landthen_done1632
Landthen_done1632:
  %t139 = phi i1 [ false, %Landthen_check1633 ], [ %t138, %Landthen_merge1634 ]
  %t140 = zext i1 %t139 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t140, ptr %last_s12566
  ; [sparrow-http-http_2.adb:1185:22]
  ; IF statement
  ; -- evaluate condition
  %t141 = load i32, ptr %size_s12565, !range !8
  %t142 = add i32 0, 0
  %t143 = icmp sgt i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br label %Lorelse_check1638
Lorelse_check1638:
  br i1 %t145, label %Lorelse_done1637, label %Lorelse_right1636
Lorelse_right1636:
  %t146 = load i8, ptr %last_s12566, !range !10
  %t147 = icmp ne i8 %t146, 0
  br label %Lorelse_merge1639
Lorelse_merge1639:
  br label %Lorelse_done1637
Lorelse_done1637:
  %t148 = phi i1 [ true, %Lorelse_check1638 ], [ %t147, %Lorelse_merge1639 ]
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L1640, label %L1641  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1640:
  ; [sparrow-http-http_2.adb:1186:25]
  ; CALL Append_Frame_Head
  ; apply Append_Frame_Head (procedure)
  %t152 = load i32, ptr %size_s12565, !range !8
  %t156 = zext i8 0 to i32
  %t157 = zext i8 255 to i32
  %t158 = icmp uge i32 0, %t156
  %t159 = icmp sge i32 0, 0
  %t160 = and i1 %t159, %t158
  %t161 = icmp ule i32 0, %t157
  %t162 = and i1 %t160, %t161
  br i1 %t162, label %L1643, label %L1642, !prof !1
L1642:
  br label %L1630  ; bound check
L1643:
  %t163 = trunc i32 0 to i8
  ; [sparrow-http-http_2.adb:1186:71]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t164 = load i8, ptr %last_s12566, !range !10
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L1645, label %L1646  ; IF expression condition
L1645:
  br label %L1647
L1647:
  br label %L1644
L1646:
  %t167 = add i32 0, 0
  br label %L1648
L1648:
  br label %L1644
L1644:
  %t168 = phi i32 [ 1, %L1647 ], [ %t167, %L1648 ]
  %t171 = zext i8 0 to i32
  %t172 = zext i8 255 to i32
  %t173 = icmp uge i32 %t168, %t171
  %t174 = icmp sge i32 %t168, 0
  %t175 = and i1 %t174, %t173
  %t176 = icmp ule i32 %t168, %t172
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L1650, label %L1649, !prof !1
L1649:
  br label %L1630  ; bound check
L1650:
  %t178 = trunc i32 %t168 to i8
  %t179 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t180 = getelementptr i8, ptr %t179, i64 0  ; field
  %t181 = load i32, ptr %t180  ; .Id
  call void @sparrow__http__http_2__append_frame_head_s2270686672(ptr %output_s12557, i32 %t152, i8 %t163, i8 %t178, i32 %t181)
  ; [sparrow-http-http_2.adb:1187:25]
  ; IF statement
  ; -- evaluate condition
  %t182 = load i32, ptr %size_s12565, !range !8
  %t183 = add i32 0, 0
  %t184 = icmp sgt i32 %t182, %t183
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br i1 %t186, label %L1652, label %L1653  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1652:
  ; [sparrow-http-http_2.adb:1188:28]
  ; CALL Append
  ; apply Append (procedure)
  %t188 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t189 = getelementptr i8, ptr %t188, i64 84  ; field
  %t190 = getelementptr i8, ptr %t189, i64 0  ; field
  %t191 = load {ptr, ptr}, ptr %t190  ; .Data
  %a.data = extractvalue {ptr, ptr} %t191, 0
  %a.bounds = extractvalue {ptr, ptr} %t191, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t198 = icmp eq ptr %a.data, null
  br i1 %t198, label %L1654, label %L1655, !prof !0
L1654:
  br label %L1630  ; access check (null dereference)
L1655:
  %t199 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t200 = getelementptr i8, ptr %t199, i64 105  ; field
  %t201 = load i32, ptr %t200  ; .Output_Sent
  %t202 = add i32 0, 1
  %t204 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t201, i32 %t202)
  %t205 = extractvalue {i32, i1} %t204, 0
  %t206 = extractvalue {i32, i1} %t204, 1
  br i1 %t206, label %L1656, label %L1657, !prof !0
L1656:
  br label %L1630  ; arithmetic overflow
L1657:
  %t207 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t208 = getelementptr i8, ptr %t207, i64 105  ; field
  %t209 = load i32, ptr %t208  ; .Output_Sent
  %t210 = load i32, ptr %size_s12565, !range !8
  %t212 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t209, i32 %t210)
  %t213 = extractvalue {i32, i1} %t212, 0
  %t214 = extractvalue {i32, i1} %t212, 1
  br i1 %t214, label %L1658, label %L1659, !prof !0
L1658:
  br label %L1630  ; arithmetic overflow
L1659:
  %t215 = icmp slt i32 %t205, %a1.first
  %t216 = icmp sgt i32 %t205, %a1.last
  %t217 = or i1 %t215, %t216
  %t218 = icmp slt i32 %t213, %a1.first
  %t219 = or i1 %t217, %t218
  %t220 = icmp sgt i32 %t213, %a1.last
  %t221 = or i1 %t219, %t220
  %t222 = icmp sle i32 %t205, %t213
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L1660, label %L1661, !prof !0
L1660:
  br label %L1630  ; slice bound outside array
L1661:
  %t224 = sub i32 %t205, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t224  ; &A (slice'FIRST)
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t205, ptr %a1.first.addr.227
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t213, ptr %a1.last.addr.228
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  call void @sparrow__buffers__append_s3228682939(ptr %output_s12557, {ptr, ptr} %fat)
  br label %L1651
L1653:
  br label %L1651
  ; -- END IF
L1651:
  ; [sparrow-http-http_2.adb:1190:25]
  ; ASSIGN .Output_Sent :=
  %t231 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t232 = getelementptr i8, ptr %t231, i64 105  ; field
  %t233 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t234 = getelementptr i8, ptr %t233, i64 105  ; field
  %t235 = load i32, ptr %t234  ; .Output_Sent
  %t236 = load i32, ptr %size_s12565, !range !8
  %t238 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t235, i32 %t236)
  %t239 = extractvalue {i32, i1} %t238, 0
  %t240 = extractvalue {i32, i1} %t238, 1
  br i1 %t240, label %L1662, label %L1663, !prof !0
L1662:
  br label %L1630  ; arithmetic overflow
L1663:
  %t243 = icmp sge i32 %t239, 0
  %t244 = icmp sle i32 %t239, 2147483647
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L1665, label %L1664, !prof !1
L1664:
  br label %L1630  ; bound check
L1665:
  store i32 %t239, ptr %t232  ; assignment
  ; [sparrow-http-http_2.adb:1191:25]
  ; ASSIGN .Send_Window :=
  %t246 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t247 = getelementptr i8, ptr %t246, i64 76  ; field
  %t248 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t249 = getelementptr i8, ptr %t248, i64 76  ; field
  %t250 = load i64, ptr %t249  ; .Send_Window
  ; apply Long (type conversion)
  %t251 = load i32, ptr %size_s12565, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t252 = sext i32 %t251 to i64
  %t254 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t250, i64 %t252)
  %t255 = extractvalue {i64, i1} %t254, 0
  %t256 = extractvalue {i64, i1} %t254, 1
  br i1 %t256, label %L1666, label %L1667, !prof !0
L1666:
  br label %L1630  ; arithmetic overflow
L1667:
  %t259 = sext i32 -2147483647 to i64
  %t260 = sext i32 2147483647 to i64
  %t261 = icmp sge i64 %t255, %t259
  %t262 = icmp sle i64 %t255, %t260
  %t263 = and i1 %t261, %t262
  br i1 %t263, label %L1669, label %L1668, !prof !1
L1668:
  br label %L1630  ; bound check
L1669:
  store i64 %t255, ptr %t247  ; assignment
  ; [sparrow-http-http_2.adb:1192:25]
  ; ASSIGN .Send_Window :=
  %t265 = getelementptr i8, ptr %this_s12556, i64 20869  ; field
  %t267 = getelementptr i8, ptr %this_s12556, i64 20869  ; field
  %t268 = load i64, ptr %t267  ; .Send_Window
  ; apply Long (type conversion)
  %t269 = load i32, ptr %size_s12565, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t270 = sext i32 %t269 to i64
  %t272 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t268, i64 %t270)
  %t273 = extractvalue {i64, i1} %t272, 0
  %t274 = extractvalue {i64, i1} %t272, 1
  br i1 %t274, label %L1670, label %L1671, !prof !0
L1670:
  br label %L1630  ; arithmetic overflow
L1671:
  %t277 = sext i32 -2147483647 to i64
  %t278 = sext i32 2147483647 to i64
  %t279 = icmp sge i64 %t273, %t277
  %t280 = icmp sle i64 %t273, %t278
  %t281 = and i1 %t279, %t280
  br i1 %t281, label %L1673, label %L1672, !prof !1
L1672:
  br label %L1630  ; bound check
L1673:
  store i64 %t273, ptr %t265  ; assignment
  ; [sparrow-http-http_2.adb:1193:25]
  ; ASSIGN Progress :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %progress_s12559  ; assignment
  ; [sparrow-http-http_2.adb:1194:25]
  ; IF statement
  ; -- evaluate condition
  %t284 = load i8, ptr %last_s12566, !range !10
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L1675, label %L1676  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1675:
  ; [sparrow-http-http_2.adb:1195:28]
  ; CALL Response_Done
  ; apply Response_Done (procedure)
  %t287 = load i32, ptr %place_s12561, !range !9
  call void @sparrow__http__http_2__response_done_s3014758914(ptr %this_s12556, i32 %t287, ptr %output_s12557)
  br label %L1674

  ; -- ELSIF #1
  ; [sparrow-http-http_2.adb:1196:25]
L1676:
  %t289 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t290 = getelementptr i8, ptr %t289, i64 105  ; field
  %t291 = load i32, ptr %t290  ; .Output_Sent
  %t292 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t293 = getelementptr i8, ptr %t292, i64 84  ; field
  %t294 = getelementptr i8, ptr %t293, i64 16  ; field
  %t295 = load i32, ptr %t294  ; .Length
  %t296 = icmp eq i32 %t291, %t295
  %t297 = zext i1 %t296 to i8
  %t298 = icmp ne i8 %t297, 0
  br i1 %t298, label %L1677, label %L1678  ; ELSIF cond
L1677:
  ; [sparrow-http-http_2.adb:1197:28]
  ; CALL Clear
  ; apply Clear (procedure)
  %t299 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t300 = getelementptr i8, ptr %t299, i64 84  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t300)
  ; [sparrow-http-http_2.adb:1198:28]
  ; ASSIGN .Output_Sent :=
  %t301 = load ptr, ptr %item__renamed_addr_s12562  ; renamed address
  %t302 = getelementptr i8, ptr %t301, i64 105  ; field
  %t303 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t303, ptr %t302  ; assignment
  br label %L1674
L1678:
  br label %L1674
  ; -- END IF
L1674:
  ; [sparrow-http-http_2.adb:1200:25]
  ; ASSIGN .Next_Lane :=
  %t305 = getelementptr i8, ptr %this_s12556, i64 20885  ; field
  %t306 = load i32, ptr %place_s12561, !range !9
  %t308 = urem i32 %t306, 100
  %t309 = icmp ne i32 %t308, 0
  %t310 = xor i32 %t308, 100
  %t311 = icmp slt i32 %t310, 0
  %t312 = and i1 %t309, %t311
  %t313 = add i32 %t308, 100
  %t314 = select i1 %t312, i32 %t313, i32 %t308
  %t315 = add i32 0, 1
  %t317 = add nsw i32 %t314, %t315  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t317, ptr %t305  ; assignment
  br label %L1635
L1641:
  br label %L1635
  ; -- END IF
L1635:
  br label %L1613
L1627:
  br label %L1613
  ; -- END IF
L1613:
  br label %L1610
L1610:
  %Turn.at.last = icmp eq i32 %t25, %t22
  br i1 %Turn.at.last, label %L1611, label %L1679  ; -> loop.exit / loop.inc
L1679:
  %t319 = add nsw i32 %t25, 1
  store i32 %t319, ptr %turn_s12560
  br label %L1609
L1611:
  ; -- back to loop header
  br label %L1601
  ; -- END LOOP (L1603)
L1603:
  ret void
}


; ============================================================
; PROCEDURE Go_Away
  ; [sparrow-http-http_2.adb:1209:4]
; ============================================================
define void @sparrow__http__http_2__go_away_s2575740067(ptr nonnull noalias nocapture dereferenceable(20901) %p0, ptr nonnull noalias dereferenceable(21) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1681, label %L1680, !prof !1  ; stack extent probe
L1680:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1681
L1681:
  %this_s12567 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12568 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:1211:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12567, i64 20820  ; field
  %t7 = load i8, ptr %t6  ; .Going_Away
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Landthen_check1685
Landthen_check1685:
  br i1 %t11, label %Landthen_right1683, label %Landthen_done1684
Landthen_right1683:
  %t13 = getelementptr i8, ptr %this_s12567, i64 20819  ; field
  %t14 = load i8, ptr %t13  ; .Failed
  %t16 = icmp ne i8 %t14, 0
  %t17 = xor i1 %t16, 1
  %t15 = zext i1 %t17 to i8
  %t18 = icmp ne i8 %t15, 0
  br label %Landthen_merge1686
Landthen_merge1686:
  br label %Landthen_done1684
Landthen_done1684:
  %t19 = phi i1 [ false, %Landthen_check1685 ], [ %t18, %Landthen_merge1686 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L1687, label %L1688  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1687:
  ; [sparrow-http-http_2.adb:1212:10]
  ; CALL Append_Goaway
  ; apply Append_Goaway (procedure)
  %t24 = getelementptr i8, ptr %this_s12567, i64 20821  ; field
  %t25 = load i32, ptr %t24  ; .Last_Client_Stream
  call void @sparrow__http__http_2__append_goaway_s3145564745(ptr %output_s12568, i32 %t25, i32 0)
  br label %L1682
L1688:
  br label %L1682
  ; -- END IF
L1682:
  ; [sparrow-http-http_2.adb:1214:7]
  ; ASSIGN .Going_Away :=
  %t28 = getelementptr i8, ptr %this_s12567, i64 20820  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t28  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-http-http_2.adb:1217:4]
; ============================================================
define void @sparrow__http__http_2__free_s2764815583(ptr nonnull noalias dereferenceable(20901) %p0) {
entry:
  %item__component_s12570 = alloca ptr  ; the component this iteration names
  %t5 = alloca i64  ; which component the iteration is at
  %t22 = alloca [110 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1690, label %L1689, !prof !1  ; stack extent probe
L1689:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1690
L1690:
  %this_s12569 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-http_2.adb:1219:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t7 = getelementptr i8, ptr %this_s12569, i64 5407  ; field
  %Item.last = sub i64 100, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 100, 0
  br i1 %Item.none, label %L1694, label %L1691, !prof !5  ; -> loop.exit / loop.init
L1691:
  store i64 0, ptr %t5
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1692
L1692:
  %t13 = load i64, ptr %t5
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %t7, i64 %t13  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12570  ; the component this iteration names
  ; [sparrow-http-http_2.adb:1220:10]
  ; CALL Free
  ; apply Free (procedure)
  %t15 = load ptr, ptr %item__component_s12570  ; renamed address
  %t16 = getelementptr i8, ptr %t15, i64 10  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t16)
  ; [sparrow-http-http_2.adb:1221:10]
  ; CALL Free
  ; apply Free (procedure)
  %t17 = load ptr, ptr %item__component_s12570  ; renamed address
  %t18 = getelementptr i8, ptr %t17, i64 31  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t18)
  ; [sparrow-http-http_2.adb:1222:10]
  ; CALL Free
  ; apply Free (procedure)
  %t19 = load ptr, ptr %item__component_s12570  ; renamed address
  %t20 = getelementptr i8, ptr %t19, i64 84  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t20)
  ; [sparrow-http-http_2.adb:1223:10]
  ; ASSIGN Item :=
  %t21 = load ptr, ptr %item__component_s12570  ; renamed address
  %t23 = getelementptr i8, ptr %t22, i64 0  ; field
  %t24 = add i32 0, 0
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L1696, label %L1695, !prof !1
L1695:
  br label %L1697
L1697:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; bound check
  unreachable
L1696:
  store i32 %t24, ptr %t23
  %t31 = getelementptr i8, ptr %t22, i64 4  ; field
  store i8 0, ptr %t31
  %t33 = getelementptr i8, ptr %t22, i64 5  ; field
  store i8 0, ptr %t33
  %t35 = getelementptr i8, ptr %t22, i64 6  ; field
  store i8 0, ptr %t35
  %t37 = getelementptr i8, ptr %t22, i64 7  ; field
  store i8 0, ptr %t37
  %t39 = getelementptr i8, ptr %t22, i64 8  ; field
  store i8 0, ptr %t39
  %t41 = getelementptr i8, ptr %t22, i64 9  ; field
  store i8 0, ptr %t41
  %t43 = getelementptr i8, ptr %t22, i64 10  ; Head
  %t44 = add i32 0, 0
  %t47 = icmp sge i32 %t44, 0
  %t48 = icmp sle i32 %t44, 2147483647
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L1699, label %L1698, !prof !1
L1698:
  br label %L1697  ; bound check
L1699:
  %t50 = getelementptr i8, ptr %t43, i64 16  ; Length default
  store i32 %t44, ptr %t50
  %t52 = getelementptr i8, ptr %t43, i64 20  ; Overflowed default
  store i8 0, ptr %t52
  %t53 = getelementptr i8, ptr %t43, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t53  ; access default = null
  %t54 = getelementptr i8, ptr %t22, i64 31  ; Content
  %t55 = add i32 0, 0
  %t58 = icmp sge i32 %t55, 0
  %t59 = icmp sle i32 %t55, 2147483647
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L1701, label %L1700, !prof !1
L1700:
  br label %L1697  ; bound check
L1701:
  %t61 = getelementptr i8, ptr %t54, i64 16  ; Length default
  store i32 %t55, ptr %t61
  %t63 = getelementptr i8, ptr %t54, i64 20  ; Overflowed default
  store i8 0, ptr %t63
  %t64 = getelementptr i8, ptr %t54, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t64  ; access default = null
  %t65 = getelementptr i8, ptr %t22, i64 52  ; field
  %t66 = add i32 0, 1
  %t69 = sub nsw i32 0, %t66  ; wrapping here is erroneous or impossible
  %t70 = sext i32 %t69 to i64
  %t73 = sext i32 -1 to i64
  %t74 = icmp sge i64 %t70, %t73
  %t75 = icmp sle i64 %t70, 1000000000000000000
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L1703, label %L1702, !prof !1
L1702:
  br label %L1697  ; bound check
L1703:
  store i64 %t70, ptr %t65
  %t77 = getelementptr i8, ptr %t22, i64 60  ; field
  %t78 = add i64 0, 0
  %t81 = sext i32 0 to i64
  %t82 = icmp sge i64 %t78, %t81
  %t83 = icmp sle i64 %t78, 4611686018427387904
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L1705, label %L1704, !prof !1
L1704:
  br label %L1697  ; bound check
L1705:
  store i64 %t78, ptr %t77
  %t85 = getelementptr i8, ptr %t22, i64 68  ; field
  %t86 = add i64 0, 0
  %t89 = sext i32 -2147483647 to i64
  %t90 = sext i32 2147483647 to i64
  %t91 = icmp sge i64 %t86, %t89
  %t92 = icmp sle i64 %t86, %t90
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L1707, label %L1706, !prof !1
L1706:
  br label %L1697  ; bound check
L1707:
  store i64 %t86, ptr %t85
  %t94 = getelementptr i8, ptr %t22, i64 76  ; field
  %t95 = add i64 0, 0
  %t98 = sext i32 -2147483647 to i64
  %t99 = sext i32 2147483647 to i64
  %t100 = icmp sge i64 %t95, %t98
  %t101 = icmp sle i64 %t95, %t99
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L1709, label %L1708, !prof !1
L1708:
  br label %L1697  ; bound check
L1709:
  store i64 %t95, ptr %t94
  %t103 = getelementptr i8, ptr %t22, i64 84  ; Output
  %t104 = add i32 0, 0
  %t107 = icmp sge i32 %t104, 0
  %t108 = icmp sle i32 %t104, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L1711, label %L1710, !prof !1
L1710:
  br label %L1697  ; bound check
L1711:
  %t110 = getelementptr i8, ptr %t103, i64 16  ; Length default
  store i32 %t104, ptr %t110
  %t112 = getelementptr i8, ptr %t103, i64 20  ; Overflowed default
  store i8 0, ptr %t112
  %t113 = getelementptr i8, ptr %t103, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t113  ; access default = null
  %t114 = getelementptr i8, ptr %t22, i64 105  ; field
  %t115 = add i32 0, 0
  %t118 = icmp sge i32 %t115, 0
  %t119 = icmp sle i32 %t115, 2147483647
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L1713, label %L1712, !prof !1
L1712:
  br label %L1697  ; bound check
L1713:
  store i32 %t115, ptr %t114
  %t121 = getelementptr i8, ptr %t22, i64 109  ; field
  store i8 0, ptr %t121
  call void @llvm.memmove.p0.p0.i64(ptr %t21, ptr %t22, i64 110, i1 false)
  br label %L1693
L1693:
  %t124 = icmp eq i64 %t13, %Item.last
  br i1 %t124, label %L1694, label %L1714  ; -> loop.exit / loop.inc
L1714:
  %t125 = add nsw i64 %t13, 1
  store i64 %t125, ptr %t5
  br label %L1692
L1694:
  ; [sparrow-http-http_2.adb:1225:7]
  ; CALL Free
  ; apply Free (procedure)
  %t127 = getelementptr i8, ptr %this_s12569, i64 20825  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t127)
  ; [sparrow-http-http_2.adb:1226:7]
  ; ASSIGN .Open_Count :=
  %t129 = getelementptr i8, ptr %this_s12569, i64 16407  ; field
  %t130 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t130, ptr %t129  ; assignment
  ; [sparrow-http-http_2.adb:1227:7]
  ; ASSIGN .Event_Count :=
  %t132 = getelementptr i8, ptr %this_s12569, i64 20813  ; field
  %t133 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t133, ptr %t132  ; assignment
  ; [sparrow-http-http_2.adb:1228:7]
  ; ASSIGN .First_Event :=
  %t135 = getelementptr i8, ptr %this_s12569, i64 20811  ; field
  %t136 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Event_Position
  %t137 = trunc i32 %t136 to i16
  store i16 %t137, ptr %t135  ; assignment
  ; [sparrow-http-http_2.adb:1229:7]
  ; ASSIGN .Preface_Seen :=
  %t139 = getelementptr i8, ptr %this_s12569, i64 20817  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t139  ; assignment
  ; [sparrow-http-http_2.adb:1230:7]
  ; ASSIGN .Settings_Seen :=
  %t142 = getelementptr i8, ptr %this_s12569, i64 20818  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t142  ; assignment
  ; [sparrow-http-http_2.adb:1231:7]
  ; ASSIGN .Failed :=
  %t145 = getelementptr i8, ptr %this_s12569, i64 20819  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t145  ; assignment
  ; [sparrow-http-http_2.adb:1232:7]
  ; ASSIGN .Going_Away :=
  %t148 = getelementptr i8, ptr %this_s12569, i64 20820  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t148  ; assignment
  ; [sparrow-http-http_2.adb:1233:7]
  ; ASSIGN .Last_Client_Stream :=
  %t151 = getelementptr i8, ptr %this_s12569, i64 20821  ; field
  %t152 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t152, ptr %t151  ; assignment
  ; [sparrow-http-http_2.adb:1234:7]
  ; ASSIGN .Block_Stream :=
  %t154 = getelementptr i8, ptr %this_s12569, i64 20846  ; field
  %t155 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Stream_Id
  store i32 %t155, ptr %t154  ; assignment
  ; [sparrow-http-http_2.adb:1235:7]
  ; ASSIGN .Receive_Window :=
  %t157 = getelementptr i8, ptr %this_s12569, i64 20853  ; field
  ; bound check omitted: the operands confine the value to Long
  %t159 = sext i32 65535 to i64
  store i64 %t159, ptr %t157  ; assignment
  ; [sparrow-http-http_2.adb:1236:7]
  ; ASSIGN .Receive_Credit :=
  %t161 = getelementptr i8, ptr %this_s12569, i64 20861  ; field
  %t162 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t163 = sext i32 %t162 to i64
  store i64 %t163, ptr %t161  ; assignment
  ; [sparrow-http-http_2.adb:1237:7]
  ; ASSIGN .Send_Window :=
  %t165 = getelementptr i8, ptr %this_s12569, i64 20869  ; field
  ; bound check omitted: the operands confine the value to Long
  %t167 = sext i32 65535 to i64
  store i64 %t167, ptr %t165  ; assignment
  ; [sparrow-http-http_2.adb:1238:7]
  ; ASSIGN .Peer_Initial :=
  %t169 = getelementptr i8, ptr %this_s12569, i64 20877  ; field
  ; bound check omitted: the operands confine the value to Long
  %t171 = sext i32 65535 to i64
  store i64 %t171, ptr %t169  ; assignment
  ; [sparrow-http-http_2.adb:1239:7]
  ; ASSIGN .Next_Lane :=
  %t173 = getelementptr i8, ptr %this_s12569, i64 20885  ; field
  %t174 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t174, ptr %t173  ; assignment
  ; [sparrow-http-http_2.adb:1240:7]
  ; ASSIGN .Resets_In_Window :=
  %t176 = getelementptr i8, ptr %this_s12569, i64 20897  ; field
  %t177 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t177, ptr %t176  ; assignment
  ; [sparrow-http-http_2.adb:1241:7]
  ; ASSIGN .Reset_Window_Start :=
  %t179 = getelementptr i8, ptr %this_s12569, i64 20889  ; field
  %t180 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Milliseconds
  %t181 = sext i32 %t180 to i64
  store i64 %t181, ptr %t179  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__http__http_2___elab() {
entry:
  %t25 = alloca i8
  %t34 = alloca i8
  %t43 = alloca i8
  %t52 = alloca i8
  %t67 = alloca i8
  %t76 = alloca i8
  %t85 = alloca i8
  %t94 = alloca i8
  %t250 = alloca i8
  %t259 = alloca i8
  ; elaborate Preface
  %t5 = getelementptr [14 x i8], ptr @.str23, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  %t12 = getelementptr [2 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd26, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 13, ptr %t25
  %fat.data.26 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.27 = insertvalue {ptr, ptr} %fat.data.26, ptr @.bnd27, 1
  %a.bounds.28 = extractvalue {ptr, ptr} %fat.27, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %a.data.33 = extractvalue {ptr, ptr} %fat.27, 0
  store i8 10, ptr %t34
  %fat.data.35 = insertvalue {ptr, ptr} undef, ptr %t34, 0
  %fat.36 = insertvalue {ptr, ptr} %fat.data.35, ptr @.bnd28, 1
  %a.bounds.37 = extractvalue {ptr, ptr} %fat.36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %fat.36, 0
  store i8 13, ptr %t43
  %fat.data.44 = insertvalue {ptr, ptr} undef, ptr %t43, 0
  %fat.45 = insertvalue {ptr, ptr} %fat.data.44, ptr @.bnd29, 1
  %a.bounds.46 = extractvalue {ptr, ptr} %fat.45, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %a.data.51 = extractvalue {ptr, ptr} %fat.45, 0
  store i8 10, ptr %t52
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd30, 1
  %a.bounds.55 = extractvalue {ptr, ptr} %fat.54, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %a.data.60 = extractvalue {ptr, ptr} %fat.54, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.14, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %a.data.66 = extractvalue {ptr, ptr} %fat.14, 0
  store i8 13, ptr %t67
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %t67, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr @.bnd31, 1
  %a.bounds.70 = extractvalue {ptr, ptr} %fat.69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %a.data.75 = extractvalue {ptr, ptr} %fat.69, 0
  store i8 10, ptr %t76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr @.bnd32, 1
  %a.bounds.79 = extractvalue {ptr, ptr} %fat.78, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %fat.78, 0
  store i8 13, ptr %t85
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t85, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr @.bnd33, 1
  %a.bounds.88 = extractvalue {ptr, ptr} %fat.87, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %a.data.93 = extractvalue {ptr, ptr} %fat.87, 0
  store i8 10, ptr %t94
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd34, 1
  %a.bounds.97 = extractvalue {ptr, ptr} %fat.96, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %a.data.102 = extractvalue {ptr, ptr} %fat.96, 0
  %t103 = sext i32 %a1.first to i64
  %t104 = sext i32 %a1.last to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = sext i32 %a1.first.30 to i64
  %t110 = sext i32 %a1.last.32 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %t115 = add i64 %t108, %t114
  %t116 = sext i32 %a1.first.39 to i64
  %t117 = sext i32 %a1.last.41 to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = add i64 %t115, %t121
  %t123 = sext i32 %a1.first.48 to i64
  %t124 = sext i32 %a1.last.50 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = add i64 %t122, %t128
  %t130 = sext i32 %a1.first.57 to i64
  %t131 = sext i32 %a1.last.59 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = add i64 %t129, %t135
  %t137 = sext i32 %a1.first.63 to i64
  %t138 = sext i32 %a1.last.65 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = add i64 %t136, %t142
  %t144 = sext i32 %a1.first.72 to i64
  %t145 = sext i32 %a1.last.74 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = add i64 %t143, %t149
  %t151 = sext i32 %a1.first.81 to i64
  %t152 = sext i32 %a1.last.83 to i64
  %t153 = sub i64 %t152, %t151
  %t154 = add i64 %t153, 1
  %t155 = icmp sgt i64 %t151, %t152
  %t156 = select i1 %t155, i64 0, i64 %t154
  %t157 = add i64 %t150, %t156
  %t158 = sext i32 %a1.first.90 to i64
  %t159 = sext i32 %a1.last.92 to i64
  %t160 = sub i64 %t159, %t158
  %t161 = add i64 %t160, 1
  %t162 = icmp sgt i64 %t158, %t159
  %t163 = select i1 %t162, i64 0, i64 %t161
  %t164 = add i64 %t157, %t163
  %t165 = sext i32 %a1.first.99 to i64
  %t166 = sext i32 %a1.last.101 to i64
  %t167 = sub i64 %t166, %t165
  %t168 = add i64 %t167, 1
  %t169 = icmp sgt i64 %t165, %t166
  %t170 = select i1 %t169, i64 0, i64 %t168
  %t171 = add i64 %t164, %t170
  %t172 = icmp eq i64 %t108, 0
  %t173 = select i1 %t172, i32 %a1.first.30, i32 %a1.first  ; result low (null-left → right's low)
  %t174 = icmp eq i64 %t115, 0
  %t175 = select i1 %t174, i32 %a1.first.39, i32 %t173  ; result low (null-left → right's low)
  %t176 = icmp eq i64 %t122, 0
  %t177 = select i1 %t176, i32 %a1.first.48, i32 %t175  ; result low (null-left → right's low)
  %t178 = icmp eq i64 %t129, 0
  %t179 = select i1 %t178, i32 %a1.first.57, i32 %t177  ; result low (null-left → right's low)
  %t180 = icmp eq i64 %t136, 0
  %t181 = select i1 %t180, i32 %a1.first.63, i32 %t179  ; result low (null-left → right's low)
  %t182 = icmp eq i64 %t143, 0
  %t183 = select i1 %t182, i32 %a1.first.72, i32 %t181  ; result low (null-left → right's low)
  %t184 = icmp eq i64 %t150, 0
  %t185 = select i1 %t184, i32 %a1.first.81, i32 %t183  ; result low (null-left → right's low)
  %t186 = icmp eq i64 %t157, 0
  %t187 = select i1 %t186, i32 %a1.first.90, i32 %t185  ; result low (null-left → right's low)
  %t188 = icmp eq i64 %t164, 0
  %t189 = select i1 %t188, i32 %a1.first.99, i32 %t187  ; result low (null-left → right's low)
  %t190 = sext i32 %t189 to i64
  %t191 = add i64 %t190, %t171
  %t192 = sub i64 %t191, 1  ; low + total_len - 1
  %t193 = sext i32 %a1.last.101 to i64
  %t194 = select i1 %t188, i64 %t193, i64 %t192  ; result high (null-left → right's high)
  %t195 = icmp ne i64 %t171, 0
  %t197 = sext i32 2147483647 to i64
  %t198 = icmp sgt i64 %t194, %t197
  %t199 = and i1 %t198, %t195  ; upper-bound check (non-null result)
  br i1 %t199, label %L1717, label %L1718, !prof !0
L1717:
  br label %L1719
L1719:
  %t200 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t200)  ; catenation result upper bound exceeds index subtype
  unreachable
L1718:
  %a.block.bytes = add i64 %t171, 8  ; bounds and elements together
  %a.bounds.202 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.203 = getelementptr i8, ptr %a.bounds.202, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.203, ptr %a.data, i64 %t108, i1 false)
  %t204 = getelementptr i8, ptr %a.data.203, i64 %t108
  call void @llvm.memcpy.p0.p0.i64(ptr %t204, ptr %a.data.33, i64 %t114, i1 false)
  %t205 = add i64 %t108, %t114  ; past operand 2
  %t206 = getelementptr i8, ptr %a.data.203, i64 %t205
  call void @llvm.memcpy.p0.p0.i64(ptr %t206, ptr %a.data.42, i64 %t121, i1 false)
  %t207 = add i64 %t205, %t121  ; past operand 3
  %t208 = getelementptr i8, ptr %a.data.203, i64 %t207
  call void @llvm.memcpy.p0.p0.i64(ptr %t208, ptr %a.data.51, i64 %t128, i1 false)
  %t209 = add i64 %t207, %t128  ; past operand 4
  %t210 = getelementptr i8, ptr %a.data.203, i64 %t209
  call void @llvm.memcpy.p0.p0.i64(ptr %t210, ptr %a.data.60, i64 %t135, i1 false)
  %t211 = add i64 %t209, %t135  ; past operand 5
  %t212 = getelementptr i8, ptr %a.data.203, i64 %t211
  call void @llvm.memcpy.p0.p0.i64(ptr %t212, ptr %a.data.66, i64 %t142, i1 false)
  %t213 = add i64 %t211, %t142  ; past operand 6
  %t214 = getelementptr i8, ptr %a.data.203, i64 %t213
  call void @llvm.memcpy.p0.p0.i64(ptr %t214, ptr %a.data.75, i64 %t149, i1 false)
  %t215 = add i64 %t213, %t149  ; past operand 7
  %t216 = getelementptr i8, ptr %a.data.203, i64 %t215
  call void @llvm.memcpy.p0.p0.i64(ptr %t216, ptr %a.data.84, i64 %t156, i1 false)
  %t217 = add i64 %t215, %t156  ; past operand 8
  %t218 = getelementptr i8, ptr %a.data.203, i64 %t217
  call void @llvm.memcpy.p0.p0.i64(ptr %t218, ptr %a.data.93, i64 %t163, i1 false)
  %t219 = add i64 %t217, %t163  ; past operand 9
  %t220 = getelementptr i8, ptr %a.data.203, i64 %t219
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.102, i64 %t170, i1 false)
  %t221 = trunc i64 %t194 to i32
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  store i32 %t189, ptr %a1.first.addr.222
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.202, i32 1
  store i32 %t221, ptr %a1.last.addr.223
  %fat.data.224 = insertvalue {ptr, ptr} undef, ptr %a.data.203, 0
  %fat.225 = insertvalue {ptr, ptr} %fat.data.224, ptr %a.bounds.202, 1
  %a.bounds.226 = extractvalue {ptr, ptr} %fat.225, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %a1.first.addr.231 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.232 = load i32, ptr %a1.first.addr.231
  %a1.last.addr.233 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.234 = load i32, ptr %a1.last.addr.233
  %t235 = sext i32 %a1.first.232 to i64
  %t236 = sext i32 %a1.last.234 to i64
  %t237 = sub i64 %t236, %t235
  %t238 = add i64 %t237, 1
  %t239 = icmp sgt i64 %t235, %t236
  %t240 = select i1 %t239, i64 0, i64 %t238
  %t241 = call ptr @__ada_allocate (i64 %t240)
  %a.data.242 = extractvalue {ptr, ptr} %fat.225, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t241, ptr %a.data.242, i64 %t240, i1 false)
  %t243 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %t243, i32 0
  store i32 %a1.first.228, ptr %a1.first.addr.244
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %t243, i32 1
  store i32 %a1.last.230, ptr %a1.last.addr.245
  %fat.data.246 = insertvalue {ptr, ptr} undef, ptr %t241, 0
  %fat.247 = insertvalue {ptr, ptr} %fat.data.246, ptr %t243, 1
  store {ptr, ptr} %fat.247, ptr @sparrow__http__http_2__preface
  ; elaborate CRLF
  store i8 13, ptr %t250
  %fat.data.251 = insertvalue {ptr, ptr} undef, ptr %t250, 0
  %fat.252 = insertvalue {ptr, ptr} %fat.data.251, ptr @.bnd35, 1
  %a.bounds.253 = extractvalue {ptr, ptr} %fat.252, 1
  %a1.first.addr.254 = getelementptr inbounds i32, ptr %a.bounds.253, i32 0
  %a1.first.255 = load i32, ptr %a1.first.addr.254
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.253, i32 1
  %a1.last.257 = load i32, ptr %a1.last.addr.256
  %a.data.258 = extractvalue {ptr, ptr} %fat.252, 0
  store i8 10, ptr %t259
  %fat.data.260 = insertvalue {ptr, ptr} undef, ptr %t259, 0
  %fat.261 = insertvalue {ptr, ptr} %fat.data.260, ptr @.bnd36, 1
  %a.bounds.262 = extractvalue {ptr, ptr} %fat.261, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %a.data.267 = extractvalue {ptr, ptr} %fat.261, 0
  %t268 = sext i32 %a1.first.255 to i64
  %t269 = sext i32 %a1.last.257 to i64
  %t270 = sub i64 %t269, %t268
  %t271 = add i64 %t270, 1
  %t272 = icmp sgt i64 %t268, %t269
  %t273 = select i1 %t272, i64 0, i64 %t271
  %t274 = sext i32 %a1.first.264 to i64
  %t275 = sext i32 %a1.last.266 to i64
  %t276 = sub i64 %t275, %t274
  %t277 = add i64 %t276, 1
  %t278 = icmp sgt i64 %t274, %t275
  %t279 = select i1 %t278, i64 0, i64 %t277
  %t280 = add i64 %t273, %t279
  %t282 = sext i32 1 to i64
  %t283 = add i64 %t282, %t280
  %t284 = sub i64 %t283, 1  ; low + total_len - 1
  %t285 = icmp ne i64 %t280, 0
  %t287 = sext i32 2147483647 to i64
  %t288 = icmp sgt i64 %t284, %t287
  %t289 = and i1 %t288, %t285  ; upper-bound check (non-null result)
  br i1 %t289, label %L1720, label %L1721, !prof !0
L1720:
  br label %L1719  ; catenation result upper bound exceeds index subtype
L1721:
  %a.block.bytes.290 = add i64 %t280, 8  ; bounds and elements together
  %a.bounds.291 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.290)
  %a.data.292 = getelementptr i8, ptr %a.bounds.291, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.292, ptr %a.data.258, i64 %t273, i1 false)
  %t293 = getelementptr i8, ptr %a.data.292, i64 %t273
  call void @llvm.memcpy.p0.p0.i64(ptr %t293, ptr %a.data.267, i64 %t279, i1 false)
  %t294 = trunc i64 %t284 to i32
  %a1.first.addr.295 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  store i32 1, ptr %a1.first.addr.295
  %a1.last.addr.296 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  store i32 %t294, ptr %a1.last.addr.296
  %fat.data.297 = insertvalue {ptr, ptr} undef, ptr %a.data.292, 0
  %fat.298 = insertvalue {ptr, ptr} %fat.data.297, ptr %a.bounds.291, 1
  %a.bounds.299 = extractvalue {ptr, ptr} %fat.298, 1
  %a1.first.addr.300 = getelementptr inbounds i32, ptr %a.bounds.299, i32 0
  %a1.first.301 = load i32, ptr %a1.first.addr.300
  %a1.last.addr.302 = getelementptr inbounds i32, ptr %a.bounds.299, i32 1
  %a1.last.303 = load i32, ptr %a1.last.addr.302
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.299, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.299, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %t308 = sext i32 %a1.first.305 to i64
  %t309 = sext i32 %a1.last.307 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %t314 = call ptr @__ada_allocate (i64 %t313)
  %a.data.315 = extractvalue {ptr, ptr} %fat.298, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t314, ptr %a.data.315, i64 %t313, i1 false)
  %t316 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.317 = getelementptr inbounds i32, ptr %t316, i32 0
  store i32 %a1.first.301, ptr %a1.first.addr.317
  %a1.last.addr.318 = getelementptr inbounds i32, ptr %t316, i32 1
  store i32 %a1.last.303, ptr %a1.last.addr.318
  %fat.data.319 = insertvalue {ptr, ptr} undef, ptr %t314, 0
  %fat.320 = insertvalue {ptr, ptr} %fat.data.319, ptr %t316, 1
  store {ptr, ptr} %fat.320, ptr @sparrow__http__http_2__crlf
  store i1 true, ptr @sparrow__http__http_2__push_event_s3239838349.elab  ; Push_Event body elaborated
  store i1 true, ptr @sparrow__http__http_2__place_of_s2651041160.elab  ; Place_Of body elaborated
  store i1 true, ptr @sparrow__http__http_2__holds_s2538749853.elab  ; Holds body elaborated
  store i1 true, ptr @sparrow__http__http_2__start_s3073844835.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__http__http_2__receive_s2312516371.elab  ; Receive body elaborated
  store i1 true, ptr @sparrow__http__http_2__failed_s3105768098.elab  ; Failed body elaborated
  store i1 true, ptr @sparrow__http__http_2__going_away_s3105768098.elab  ; Going_Away body elaborated
  store i1 true, ptr @sparrow__http__http_2__open_streams_s4196658564.elab  ; Open_Streams body elaborated
  store i1 true, ptr @sparrow__http__http_2__next_event_s2492957547.elab  ; Next_Event body elaborated
  store i1 true, ptr @sparrow__http__http_2__head_s2760089970.elab  ; Head body elaborated
  store i1 true, ptr @sparrow__http__http_2__buffer_body_s3014758914.elab  ; Buffer_Body body elaborated
  store i1 true, ptr @sparrow__http__http_2__stream_body_s3048770294.elab  ; Stream_Body body elaborated
  store i1 true, ptr @sparrow__http__http_2__take_request_s3014758914.elab  ; Take_Request body elaborated
  store i1 true, ptr @sparrow__http__http_2__received_s2760089970.elab  ; Received body elaborated
  store i1 true, ptr @sparrow__http__http_2__take_body_s2813422029.elab  ; Take_Body body elaborated
  store i1 true, ptr @sparrow__http__http_2__body_ended_s3335419251.elab  ; Body_Ended body elaborated
  store i1 true, ptr @sparrow__http__http_2__body_too_long_s3335419251.elab  ; Body_Too_Long body elaborated
  store i1 true, ptr @sparrow__http__http_2__respond_s3585442641.elab  ; Respond body elaborated
  store i1 true, ptr @sparrow__http__http_2__push_s2457566034.elab  ; Push body elaborated
  store i1 true, ptr @sparrow__http__http_2__finish_s3048770294.elab  ; Finish body elaborated
  store i1 true, ptr @sparrow__http__http_2__pending_data_s4196658564.elab  ; Pending_Data body elaborated
  store i1 true, ptr @sparrow__http__http_2__fill_s3356125458.elab  ; Fill body elaborated
  store i1 true, ptr @sparrow__http__http_2__go_away_s2575740067.elab  ; Go_Away body elaborated
  store i1 true, ptr @sparrow__http__http_2__free_s2764815583.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__http_2.elab  ; Http_2 body elaborated
  ret void
}


; String constants
@sparrow__http__http_2.elab = linkonce_odr global i1 false
@sparrow__http__http_2__start_s3073844835.elab = linkonce_odr global i1 false
@sparrow__http__http_2__receive_s2312516371.elab = linkonce_odr global i1 false
@sparrow__http__http_2__failed_s3105768098.elab = linkonce_odr global i1 false
@sparrow__http__http_2__going_away_s3105768098.elab = linkonce_odr global i1 false
@sparrow__http__http_2__open_streams_s4196658564.elab = linkonce_odr global i1 false
@sparrow__http__http_2__next_event_s2492957547.elab = linkonce_odr global i1 false
@sparrow__http__http_2__place_of_s2651041160.elab = linkonce_odr global i1 false
@sparrow__http__http_2__holds_s2538749853.elab = linkonce_odr global i1 false
@sparrow__http__http_2__head_s2760089970.elab = linkonce_odr global i1 false
@sparrow__http__http_2__buffer_body_s3014758914.elab = linkonce_odr global i1 false
@sparrow__http__http_2__stream_body_s3048770294.elab = linkonce_odr global i1 false
@sparrow__http__http_2__take_request_s3014758914.elab = linkonce_odr global i1 false
@sparrow__http__http_2__received_s2760089970.elab = linkonce_odr global i1 false
@sparrow__http__http_2__take_body_s2813422029.elab = linkonce_odr global i1 false
@sparrow__http__http_2__body_ended_s3335419251.elab = linkonce_odr global i1 false
@sparrow__http__http_2__body_too_long_s3335419251.elab = linkonce_odr global i1 false
@sparrow__http__http_2__respond_s3585442641.elab = linkonce_odr global i1 false
@sparrow__http__http_2__push_s2457566034.elab = linkonce_odr global i1 false
@sparrow__http__http_2__finish_s3048770294.elab = linkonce_odr global i1 false
@sparrow__http__http_2__pending_data_s4196658564.elab = linkonce_odr global i1 false
@sparrow__http__http_2__fill_s3356125458.elab = linkonce_odr global i1 false
@sparrow__http__http_2__go_away_s2575740067.elab = linkonce_odr global i1 false
@sparrow__http__http_2__free_s2764815583.elab = linkonce_odr global i1 false
@sparrow__http__http_2__byte_at_s2845171064.elab = linkonce_odr global i1 false
@sparrow__http__http_2__number_at_s4141967080.elab = linkonce_odr global i1 false
@sparrow__http__http_2__append_frame_head_s2270686672.elab = linkonce_odr global i1 false
@sparrow__http__http_2__append_reset_s3145564745.elab = linkonce_odr global i1 false
@sparrow__http__http_2__append_window_update_s3205220464.elab = linkonce_odr global i1 false
@sparrow__http__http_2__append_goaway_s3145564745.elab = linkonce_odr global i1 false
@sparrow__http__http_2__push_event_s3239838349.elab = linkonce_odr global i1 false
@sparrow__http__http_2__fail_s4073256807.elab = linkonce_odr global i1 false
@sparrow__http__http_2__find_s2651041160.elab = linkonce_odr global i1 false
@sparrow__http__http_2__close_lane_s2308111691.elab = linkonce_odr global i1 false
@sparrow__http__http_2__reset_stream_s3888295207.elab = linkonce_odr global i1 false
@sparrow__http__http_2__response_done_s3014758914.elab = linkonce_odr global i1 false
@sparrow__http__http_2__refuse_s2309721709.elab = linkonce_odr global i1 false
@sparrow__http__http_2__credit_stream_s2813422029.elab = linkonce_odr global i1 false
@sparrow__http__http_2__end_request_s3014758914.elab = linkonce_odr global i1 false
@sparrow__http__http_2__is_name_character_s3819386617.elab = linkonce_odr global i1 false
@sparrow__http__http_2__is_connection_specific_s3862502820.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [10 x i8] c"connection", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [10 x i8] c"keep-alive", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [16 x i8] c"proxy-connection", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [17 x i8] c"transfer-encoding", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [7 x i8] c"upgrade", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@sparrow__http__http_2__is_clean_value_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__http_2__build_head_s3905458397.elab = linkonce_odr global i1 false
@.str6 = private unnamed_addr constant [7 x i8] c":method", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [7 x i8] c":scheme", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [5 x i8] c":path", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [10 x i8] c":authority", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [2 x i8] c"te", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [8 x i8] c"trailers", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [4 x i8] c"host", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [6 x i8] c"cookie", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [2 x i8] c"; ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [14 x i8] c"content-length", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [9 x i8] c" HTTP/1.1", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [6 x i8] c"Host: ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [8 x i8] c"Cookie: ", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@sparrow__http__http_2__finish_block_s2575740067.elab = linkonce_odr global i1 false
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 256]  ; static bounds for 1 dims
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 256]  ; static bounds for 1 dims
@sparrow__http__http_2__add_to_block_s3119287863.elab = linkonce_odr global i1 false
@sparrow__http__http_2__on_headers_s2430064713.elab = linkonce_odr global i1 false
@sparrow__http__http_2__on_data_s2430064713.elab = linkonce_odr global i1 false
@sparrow__http__http_2__on_settings_s4045957287.elab = linkonce_odr global i1 false
@sparrow__http__http_2__on_window_update_s3537626487.elab = linkonce_odr global i1 false
@sparrow__http__http_2__on_reset_s3579496802.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [16 x i8] c"Content-Length: ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@sparrow__http__http_2__encode_lines_s3228682939.elab = linkonce_odr global i1 false
@.str22 = private unnamed_addr constant [14 x i8] c"content-length", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [14 x i8] c"PRI * HTTP/2.0", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [2 x i8] c"SM", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  %value_s136 = alloca i32
  %amount_s137 = alloca i32
  store i32 %p0, ptr %value_s136
  store i32 %p1, ptr %amount_s137
  ; [turboada-runtime-legacy.ada:66:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:66:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s137, !range !8
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1797, label %L1798  ; IF expression condition
L1797:
  %t10 = add i32 0, 0
  br label %L1799
L1799:
  br label %L1796
L1798:
  %t11 = load i32, ptr %value_s136
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s137, !range !8
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L1801, label %L1800, !prof !0
L1801:
  br label %L1802
L1802:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L1800:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = mul i32 %t11, %t23
  br label %L1803
L1803:
  br label %L1796
L1796:
  %t26 = phi i32 [ %t10, %L1799 ], [ %t25, %L1803 ]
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
  br i1 %stack.fits, label %L2289, label %L2288, !prof !1  ; stack extent probe
L2288:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2289
L2289:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L2291, label %L2290, !prof !1
L2290:
  br label %L2292
L2292:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L2291:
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
; External Ada subprogram declarations

  ; [sparrow-http.ads:16:4]
  ; CONST Switching_Protocols : i16
@sparrow__http__crlf = linkonce_odr global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-http.ads:55:4]
  ; CONST Text_Plain : {ptr, ptr}
@sparrow__http__no_connection = linkonce_odr global [16 x i8] zeroinitializer, align 8
  ; [sparrow-http.ads:110:4]
  ; CONST No_Trace : ptr
@sparrow__http__no_trace = linkonce_odr global [133 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Reason_Phrase
  ; [sparrow-http.adb:5:4]
; Package body elaboration
define linkonce_odr void @sparrow__http___elab() {
entry:
  %t7 = alloca i8
  %t16 = alloca i8
  ; elaborate CRLF
  store i8 13, ptr %t7
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd76, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd77, 1
  %a.bounds.19 = extractvalue {ptr, ptr} %fat.18, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %a.data.24 = extractvalue {ptr, ptr} %fat.18, 0
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = sext i32 %a1.first.21 to i64
  %t32 = sext i32 %a1.last.23 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i64 %t30, %t36
  %t39 = sext i32 1 to i64
  %t40 = add i64 %t39, %t37
  %t41 = sub i64 %t40, 1  ; low + total_len - 1
  %t42 = icmp ne i64 %t37, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L2376, label %L2377, !prof !0
L2376:
  br label %L2378
L2378:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L2377:
  %a.block.bytes = add i64 %t37, 8  ; bounds and elements together
  %a.bounds.49 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.50 = getelementptr i8, ptr %a.bounds.49, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.50, ptr %a.data, i64 %t30, i1 false)
  %t51 = getelementptr i8, ptr %a.data.50, i64 %t30
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.24, i64 %t36, i1 false)
  %t52 = trunc i64 %t41 to i32
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  store i32 1, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  store i32 %t52, ptr %a1.last.addr.54
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %a.data.50, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.49, 1
  %a.bounds.57 = extractvalue {ptr, ptr} %fat.56, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = sext i32 %a1.first.63 to i64
  %t67 = sext i32 %a1.last.65 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = call ptr @__ada_allocate (i64 %t71)
  %a.data.73 = extractvalue {ptr, ptr} %fat.56, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.73, i64 %t71, i1 false)
  %t74 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %t74, i32 0
  store i32 %a1.first.59, ptr %a1.first.addr.75
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %t74, i32 1
  store i32 %a1.last.61, ptr %a1.last.addr.76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr %t74, 1
  store {ptr, ptr} %fat.78, ptr @sparrow__http__crlf
  ; elaborate No_Connection
  %t80 = getelementptr i8, ptr @sparrow__http__no_connection, i64 0
  %t81 = getelementptr i8, ptr %t80, i64 0  ; field
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L2380, label %L2379, !prof !1
L2379:
  br label %L2378  ; bound check
L2380:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L2382, label %L2381, !prof !1
L2381:
  br label %L2378  ; bound check
L2382:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L2384, label %L2383, !prof !1
L2383:
  br label %L2378  ; bound check
L2384:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L2386, label %L2385, !prof !1
L2385:
  br label %L2378  ; bound check
L2386:
  store i32 %t103, ptr %t102
  ; elaborate No_Trace
  %t110 = getelementptr i8, ptr @sparrow__http__no_trace, i64 0
  %t111 = getelementptr i8, ptr %t110, i64 0  ; field
  call void @llvm.memset.p0.i64(ptr %t111, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t116 = getelementptr i8, ptr %t110, i64 32  ; field
  call void @llvm.memset.p0.i64(ptr %t116, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t121 = getelementptr i8, ptr %t110, i64 48  ; field
  call void @llvm.memset.p0.i64(ptr %t121, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t126 = getelementptr i8, ptr %t110, i64 64  ; field
  store i8 0, ptr %t126
  %t128 = getelementptr i8, ptr %t110, i64 65  ; field
  call void @llvm.memset.p0.i64(ptr %t128, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t133 = getelementptr i8, ptr %t110, i64 129  ; field
  %t134 = add i32 0, 0
  %t137 = icmp sge i32 %t134, 0
  %t138 = icmp sle i32 %t134, 64
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L2388, label %L2387, !prof !1
L2387:
  br label %L2378  ; bound check
L2388:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd76 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd77 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__http__hpack__decode_s2291932449(ptr nonnull dereferenceable(5391), {ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare ptr @sparrow__http__hpack__new_decoder_s4155983819()  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__http__hpack__encode_field_s2995909397(ptr nonnull dereferenceable(21), {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__http__hpack__encode_status_s3242111476(ptr nonnull dereferenceable(21), i16)  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 101}
!10 = !{i8 0, i8 2}
!11 = !{i16 100, i16 600}
!12 = !{i32 0, i32 100}
!13 = !{i8 0, i8 3}
