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
declare i64 @syscall (i64, ...)
declare i32 @getrlimit (i32, ptr)
declare i32 @nanosleep (ptr, ptr)
declare i32 @clock_gettime (i32, ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare i64 @llvm.fptosi.sat.i64.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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
@__self_task = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr i64 @__ada_rt_now_us() nounwind willreturn {
  %ts = alloca [16 x i8], align 8
  %_r = call i32 @clock_gettime(i32 0, ptr %ts)
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  %sec = load i64, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  %ns = load i64, ptr %nsp
  %s_us = mul i64 %sec, 1000000
  %ns_us = sdiv i64 %ns, 1000
  %us = add i64 %s_us, %ns_us
  ret i64 %us
}
define linkonce_odr void @__ada_rt_sleep_us(i64 %us) {
entry:
  %ts = alloca [16 x i8], align 8
  %sec = sdiv i64 %us, 1000000
  %rem = srem i64 %us, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %loop
loop:
  %r = call i32 @nanosleep(ptr %ts, ptr %ts)
  %interrupted = icmp ne i32 %r, 0
  br i1 %interrupted, label %loop, label %done
done:
  ret void
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.abort            = linkonce_odr constant [6 x i8] c"ABORT\00"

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

; FUTEX_WAIT_BITSET (9) private (128) on the realtime clock (256),
; so the deadline is the absolute one __ada_rt_now_us reads, and
; FUTEX_WAKE (1) private wakes every bit set
; the one park in the runtime: spin while the word still reads
; %expected, then sleep on it until it changes or the absolute
; deadline passes; the spin is spent once, so a wait
; that has parked goes straight back to sleep on a spurious wake
define linkonce_odr i32 @__ada_wait_word(ptr %w, i32 %expected, ptr %parked, i32 %budget, i64 %deadline) {
entry:
  %ts = alloca [16 x i8], align 8
  br label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ %budget, %leave ]
  %v = load atomic i32, ptr %w acquire, align 4
  %done = icmp ne i32 %v, %expected
  br i1 %done, label %out, label %pause
pause:
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, %budget
  br i1 %more, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %spin
park:
  %now = call i64 @__ada_rt_now_us()
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %past = icmp sge i64 %now, %deadline
  br i1 %past, label %expired, label %arm
arm:
  %_up = atomicrmw add ptr %parked, i32 1 seq_cst
  %recheck = load atomic i32, ptr %w seq_cst, align 4
  %moved = icmp ne i32 %recheck, %expected
  br i1 %moved, label %leave, label %sleep
sleep:
  br i1 %timed, label %clocked, label %wait
clocked:
  %sec = sdiv i64 %deadline, 1000000
  %rem = srem i64 %deadline, 1000000
  %ns = mul i64 %rem, 1000
  %secp = getelementptr i8, ptr %ts, i64 0  ; Timespec.SECONDS
  store i64 %sec, ptr %secp
  %nsp = getelementptr i8, ptr %ts, i64 8  ; Timespec.NANOSECONDS
  store i64 %ns, ptr %nsp
  br label %wait
wait:
  %tsp = phi ptr [ %ts, %clocked ], [ null, %sleep ]
  %exp64 = sext i32 %expected to i64
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 393, i64 %exp64, ptr %tsp, ptr null, i64 4294967295)
  br label %leave
leave:
  %_down = atomicrmw sub ptr %parked, i32 1 seq_cst
  br label %spin
out:
  ret i32 0
expired:
  ret i32 1
}

; every wait in the runtime is given an absolute deadline in the
; microseconds of __ada_rt_now_us, 9223372036854775807 for none; this
; is the one place a relative delay becomes one
define linkonce_odr i64 @__ada_deadline(i64 %us) nounwind {
  %now = call i64 @__ada_rt_now_us()
  %at = add i64 %now, %us
  ret i64 %at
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

; Tasking runtime
; RM 9.10: a delay statement is a point an abnormal task completes at,
; so a task parks on its own word to the deadline and its aborter's
; signal ends the wait; the environment task, which nothing can
; abort, keeps the bare sleep
define linkonce_odr void @__ada_delay(i64 %deadline) {
entry:
  %self = load ptr, ptr @__self_task
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %sleep, label %abortable
sleep:
  %now = call i64 @__ada_rt_now_us()
  %left = sub i64 %deadline, %now
  %pos = icmp sgt i64 %left, 0
  br i1 %pos, label %nap, label %done
nap:
  call void @__ada_rt_sleep_us(i64 %left)
  br label %done
abortable:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  br label %wloop
wloop:
  %seq = call i32 @__ada_task_wake_seq(ptr %self)
  %ap = load atomic i8, ptr %apf monotonic, align 1
  %abandoned = icmp ne i8 %ap, 0
  br i1 %abandoned, label %done, label %park
park:
  %expired = call i32 @__ada_task_park(ptr %self, i32 %seq, i32 0, i64 %deadline)
  %over = icmp ne i32 %expired, 0
  br i1 %over, label %done, label %wloop
done:
  ret void
}

define linkonce_odr i32 @__ada_task_wake_seq(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %seq = load atomic i32, ptr %wp acquire, align 4
  ret i32 %seq
}

; a task parks on its own word: %seq is the wake count it read before
; it tested its condition, so a signal between the test and the park
; is never lost.  Returns 1 when the deadline passed first
define linkonce_odr i32 @__ada_task_park(ptr %tcb, i32 %seq, i32 %budget, i64 %deadline) {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %expired = call i32 @__ada_wait_word(ptr %wp, i32 %seq, ptr %pp, i32 %budget, i64 %deadline)
  ret i32 %expired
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
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"



; External Ada subprogram declarations
declare ptr @__errno_location()
@sparrow__io__platform__balances_ports = external global i8
@sparrow__io__platform__storage_layout = external global ptr
@sparrow__io__platform__clock_realtime_fast = external global i32
@sparrow__io__platform__clock_monotonic_fast = external global i32
declare i32 @sparrow__io__posix__last_errno_s3548187960()
declare i40 @sparrow__io__posix__last_failure_s3628972314()
declare i40 @sparrow__io__posix__classify_s2907241055(i32)
declare i64 @read(i32, i64, i64)
declare i64 @write(i32, i64, i64)
declare i32 @close(i32)
declare i32 @pipe(i64)
declare i64 @signal(i32, i64)
declare i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32, i8)
declare i8 @sparrow__os__has_variable_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__os__processor_count_s2162345698()
declare {ptr, ptr} @sparrow__os__error_message_s4000210170(i32)
declare void @sparrow__os__write_error_s2428157781({ptr, ptr})
declare void @sparrow__os__quit_s2701081346(i32)
declare i8 @sparrow__os__exists_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_directory_s3862502820({ptr, ptr})
declare i8 @sparrow__os__is_file_s3862502820({ptr, ptr})
declare i64 @sparrow__os__size_s3864825756({ptr, ptr})
declare i64 @sparrow__os__modified_s3864825756({ptr, ptr})
declare {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__os__rename_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__os__delete_file_s2428157781({ptr, ptr})
declare void @sparrow__os__create_path_s2428157781({ptr, ptr})
declare {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr})
declare i32 @sparrow__os__read_part_s4114207478({ptr, ptr}, i64, i64, i32)
declare void @sparrow__os__copy_file_s4156967407({ptr, ptr}, {ptr, ptr})
@sparrow__os__no_file = external global ptr
declare i32 @sparrow__os__create_file_s2476084859({ptr, ptr})
declare i8 @sparrow__os__is_open_s3577344920(ptr nonnull readonly dereferenceable(4))
declare void @sparrow__os__write_file_s4245399271(ptr nonnull readonly dereferenceable(4), {ptr, ptr})
declare void @sparrow__os__close_file_s2526518331(ptr nonnull dereferenceable(4))
declare i64 @sparrow__os__monotonic_s2385909576()
declare i64 @sparrow__os__unix_nanoseconds_s2187272380()
declare i64 @sparrow__os__unix_seconds_s2187272380()
declare i64 @sparrow__os__fetch_add_s2506649125(ptr, i64, i32, i32)
declare void @sparrow__os__add_s2912189042(ptr, i64, i32, i32)
declare void @sparrow__os__store_s2912189042(ptr, i64, i32, i32)
declare i64 @sparrow__os__load_s2570083880(ptr, i32, i32)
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

  ; [sparrow-io-process.adb:30:4]
  ; CONST SIG_IGN : i32

; ============================================================
; FUNCTION Read
  ; [sparrow-io-process.adb:35:4]
; ============================================================
define i128 @sparrow__io__process__read_s4262825323(i32 %p0) {
entry:
  %clock_s12362 = alloca i32
  %time_s12363 = alloca [16 x i8], align 8  ; record type
  %t18 = alloca [16 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L2, label %L1, !prof !1  ; stack extent probe
L1:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2
L2:
  store i32 %p0, ptr %clock_s12362
  ; [sparrow-io-process.adb:36:7]
  ; VAR Time : ptr
  %t6 = getelementptr i8, ptr %time_s12363, i64 0  ; field
  %t7 = add i64 0, 0
  store i64 %t7, ptr %t6
  %t8 = getelementptr i8, ptr %time_s12363, i64 8  ; field
  %t9 = add i64 0, 0
  store i64 %t9, ptr %t8
  ; [sparrow-io-process.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Clock_Gettime (function)
  %t10 = load i32, ptr %clock_s12362
  %t11 = getelementptr i8, ptr %time_s12363, i64 0  ; 'Access
  %t13 = call i32 @clock_gettime(i32 %t10, ptr %t11)
  %t14 = add i32 0, 0
  %t15 = icmp ne i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-io-process.adb:39:10]
  ; RETURN from Read
  %t19 = getelementptr i8, ptr %t18, i64 0  ; field
  %t20 = add i64 0, 0
  store i64 %t20, ptr %t19
  %t21 = getelementptr i8, ptr %t18, i64 8  ; field
  %t22 = add i64 0, 0
  store i64 %t22, ptr %t21
  %t23 = load i128, ptr %t18, align 1  ; the result travels in registers
  ret i128 %t23
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-io-process.adb:41:7]
  ; RETURN from Read
  %t25 = load i128, ptr %time_s12363, align 1  ; the result travels in registers
  ret i128 %t25
}


; ============================================================
; PROCEDURE Read_Clock
  ; [sparrow-io-process.adb:48:4]
; ============================================================
define void @sparrow__io__process__read_clock_s2277500266(ptr nonnull noalias nocapture dereferenceable(8) %p0) {
entry:
  %time_s12365 = alloca [16 x i8], align 8  ; record type
  %t8 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L7, label %L6, !prof !1  ; stack extent probe
L6:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L7
L7:
  %now_s12364 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-process.adb:49:7]
  ; CONST Time : ptr
  ; apply Read (function)
  %t7 = call i128 @sparrow__io__process__read_s4262825323(i32 5)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %time_s12365, ptr %t8, i64 16, i1 false)
  ; [sparrow-io-process.adb:51:7]
  ; ASSIGN Now :=
  %t11 = add i32 0, 0
  %t13 = add i32 0, 10
  %t14 = add i32 0, 15
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = call i64 @__ada_integer_pow(i64 %t16, i64 %t17)
  ; apply Unix_Seconds (type conversion)
  %t20 = getelementptr i8, ptr %time_s12365, i64 0  ; field
  %t21 = load i64, ptr %t20  ; .Seconds
  ; bound check omitted: the operands confine the value to Unix_Seconds
  %t22 = icmp slt i64 %t18, %t21
  %t12 = select i1 %t22, i64 %t18, i64 %t21  ; 'MIN
  %t23 = sext i32 %t11 to i64
  %t24 = icmp sgt i64 %t23, %t12
  %t10 = select i1 %t24, i64 %t23, i64 %t12  ; 'MAX
  store i64 %t10, ptr %now_s12364  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Read_Clock
  ; [sparrow-io-process.adb:54:4]
; ============================================================
define void @sparrow__io__process__read_clock_s2454131600(ptr nonnull noalias nocapture dereferenceable(8) %p0) {
entry:
  %time_s12367 = alloca [16 x i8], align 8  ; record type
  %t8 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L9, label %L8, !prof !1  ; stack extent probe
L8:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L9
L9:
  %now_s12366 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-process.adb:55:7]
  ; CONST Time : ptr
  ; apply Read (function)
  %t7 = call i128 @sparrow__io__process__read_s4262825323(i32 5)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %time_s12367, ptr %t8, i64 16, i1 false)
  ; [sparrow-io-process.adb:57:7]
  ; ASSIGN Now :=
  %t11 = add i32 0, 0
  %t13 = add i32 0, 10
  %t14 = add i32 0, 18
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = call i64 @__ada_integer_pow(i64 %t16, i64 %t17)
  ; apply Unix_Microseconds (type conversion)
  %t20 = getelementptr i8, ptr %time_s12367, i64 0  ; field
  %t21 = load i64, ptr %t20  ; .Seconds
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  %t22 = add i32 0, 1000000
  %t24 = sext i32 %t22 to i64
  %t25 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t21, i64 %t24)
  %t26 = extractvalue {i64, i1} %t25, 0
  %t27 = extractvalue {i64, i1} %t25, 1
  br i1 %t27, label %L10, label %L11, !prof !0
L10:
  br label %L12
L12:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; arithmetic overflow
  unreachable
L11:
  ; apply Unix_Microseconds (type conversion)
  %t30 = getelementptr i8, ptr %time_s12367, i64 8  ; field
  %t31 = load i64, ptr %t30  ; .Nanoseconds
  ; bound check omitted: the operands confine the value to Unix_Microseconds
  %t32 = add i32 0, 1000
  %t34 = sext i32 %t32 to i64
  %t33 = sdiv i64 %t31, %t34
  %t36 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t26, i64 %t33)
  %t37 = extractvalue {i64, i1} %t36, 0
  %t38 = extractvalue {i64, i1} %t36, 1
  br i1 %t38, label %L13, label %L14, !prof !0
L13:
  br label %L12  ; arithmetic overflow
L14:
  %t39 = icmp slt i64 %t18, %t37
  %t12 = select i1 %t39, i64 %t18, i64 %t37  ; 'MIN
  %t40 = sext i32 %t11 to i64
  %t41 = icmp sgt i64 %t40, %t12
  %t10 = select i1 %t41, i64 %t40, i64 %t12  ; 'MAX
  store i64 %t10, ptr %now_s12366  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Read_Monotonic
  ; [sparrow-io-process.adb:66:4]
; ============================================================
define void @sparrow__io__process__read_monotonic_s2768053516(ptr nonnull noalias nocapture dereferenceable(8) %p0) {
entry:
  %time_s12369 = alloca [16 x i8], align 8  ; record type
  %t8 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L16, label %L15, !prof !1  ; stack extent probe
L15:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L16
L16:
  %now_s12368 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-process.adb:67:7]
  ; CONST Time : ptr
  ; apply Read (function)
  %t7 = call i128 @sparrow__io__process__read_s4262825323(i32 6)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %time_s12369, ptr %t8, i64 16, i1 false)
  ; [sparrow-io-process.adb:69:7]
  ; ASSIGN Now :=
  %t11 = add i32 0, 0
  %t13 = add i32 0, 2
  %t14 = add i32 0, 62
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L18, label %L17, !prof !0
L18:
  br label %L19
L19:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L17:
  %t20 = icmp sgt i64 %t17, 62
  br i1 %t20, label %L20, label %L21, !prof !0
L20:
  br label %L19  ; exponentiation overflow
L21:
  %t21 = icmp ult i64 %t17, 64
  %t22 = shl i64 1, %t17  ; 2 ** N
  %t23 = select i1 %t21, i64 %t22, i64 0
  ; apply Milliseconds (type conversion)
  %t25 = getelementptr i8, ptr %time_s12369, i64 0  ; field
  %t26 = load i64, ptr %t25  ; .Seconds
  ; bound check omitted: the operands confine the value to Milliseconds
  %t27 = add i32 0, 1000
  %t29 = sext i32 %t27 to i64
  %t30 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t26, i64 %t29)
  %t31 = extractvalue {i64, i1} %t30, 0
  %t32 = extractvalue {i64, i1} %t30, 1
  br i1 %t32, label %L22, label %L23, !prof !0
L22:
  br label %L19  ; arithmetic overflow
L23:
  ; apply Milliseconds (type conversion)
  %t34 = getelementptr i8, ptr %time_s12369, i64 8  ; field
  %t35 = load i64, ptr %t34  ; .Nanoseconds
  ; bound check omitted: the operands confine the value to Milliseconds
  %t36 = add i32 0, 1000000
  %t38 = sext i32 %t36 to i64
  %t37 = sdiv i64 %t35, %t38
  %t40 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t31, i64 %t37)
  %t41 = extractvalue {i64, i1} %t40, 0
  %t42 = extractvalue {i64, i1} %t40, 1
  br i1 %t42, label %L24, label %L25, !prof !0
L24:
  br label %L19  ; arithmetic overflow
L25:
  %t43 = icmp slt i64 %t23, %t41
  %t12 = select i1 %t43, i64 %t23, i64 %t41  ; 'MIN
  %t44 = sext i32 %t11 to i64
  %t45 = icmp sgt i64 %t44, %t12
  %t10 = select i1 %t45, i64 %t44, i64 %t12  ; 'MAX
  store i64 %t10, ptr %now_s12368  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Sleep
  ; [sparrow-io-process.adb:78:4]
; ============================================================
define void @sparrow__io__process__sleep_s2768053516(i64 %p0) {
entry:
  %time_s12370 = alloca i64
  store i64 %p0, ptr %time_s12370
  ; [sparrow-io-process.adb:79:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i64, ptr %time_s12370
  %t6 = add i32 0, 0
  %t8 = sext i32 %t6 to i64
  %t7 = icmp sgt i64 %t5, %t8
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L29, label %L30  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L29:
  ; apply DURATION (type conversion)
  %t12 = load i64, ptr %time_s12370
  %t13 = add i32 0, 86400000
  %t14 = sext i32 %t13 to i64
  %t15 = icmp slt i64 %t12, %t14
  %t11 = select i1 %t15, i64 %t12, i64 %t14  ; 'MIN
  %t16 = sext i64 %t11 to i128
  %t17 = mul i128 %t16, 100000
  %t18 = trunc i128 %t17 to i64
  %t19 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t20 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t21 = icmp sge i64 %t18, %t19
  %t22 = icmp sle i64 %t18, %t20
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L32, label %L31, !prof !1
L31:
  br label %L33
L33:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L32:
  %t25 = add i32 0, 1000
  %t27 = sext i32 %t25 to i64
  %t26 = sdiv i64 %t18, %t27
  %t28 = sitofp i64 %t26 to double
  %t29 = fmul double %t28, 0x3EE4F8B588E368F1
  %t30 = fmul double %t29, 1.0e6
  %t31 = call i64 @llvm.fptosi.sat.i64.f64(double %t30)
  %t32 = call i64 @__ada_deadline(i64 %t31)
  %t33 = load ptr, ptr @__self_task
  %t34 = icmp ne ptr %t33, null
  br i1 %t34, label %L35, label %L34
L35:
  %t35 = getelementptr i8, ptr %t33, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t36 = load atomic i8, ptr %t35 monotonic, align 1
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L36, label %L34, !prof !0
L36:
  br label %L37
L37:
  %t38 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t38)  ; an aborted task completes here, unwinding to its body
  unreachable
L34:
  call void @__ada_delay(i64 %t32)
  %t39 = load ptr, ptr @__self_task
  %t40 = icmp ne ptr %t39, null
  br i1 %t40, label %L39, label %L38
L39:
  %t41 = getelementptr i8, ptr %t39, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t42 = load atomic i8, ptr %t41 monotonic, align 1
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L40, label %L38, !prof !0
L40:
  br label %L37  ; an aborted task completes here, unwinding to its body
L38:
  br label %L28
L30:
  br label %L28
  ; -- END IF
L28:
  ret void
}


; ============================================================
; FUNCTION Environment
  ; [sparrow-io-process.adb:88:4]
; ============================================================
define {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %name_s12371 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L42, label %L41, !prof !1  ; stack extent probe
L41:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L42
L42:
  store {ptr, ptr} %p0, ptr %name_s12371
  ; [sparrow-io-process.adb:89:19]
  ; RETURN from Environment
  ; apply Environment (function)
  %t5 = load {ptr, ptr}, ptr %name_s12371
  %t6 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t9 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %t5, {ptr, ptr} %fat)
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = sext i32 %a1.first to i64
  %t17 = sext i32 %a1.last to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %a.block.bytes = add i64 %t22, 8  ; bounds and elements together
  %a.bounds.24 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.25 = getelementptr i8, ptr %a.bounds.24, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.24, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.25, ptr %a.data, i64 %t22, i1 false)
  %fat.data.26 = insertvalue {ptr, ptr} undef, ptr %a.data.25, 0
  %fat.27 = insertvalue {ptr, ptr} %fat.data.26, ptr %a.bounds.24, 1
  ret {ptr, ptr} %fat.27
}


; ============================================================
; FUNCTION Normalized
  ; [sparrow-io-process.adb:92:4]
; ============================================================
define {ptr, ptr} @sparrow__io__process__normalized_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12373 = alloca {ptr, ptr}
  %kept_s12374 = alloca i32
  %copy_s12375 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.138 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12373
  ; [sparrow-io-process.adb:93:7]
  ; CONST Kept : i32
  %t7 = load {ptr, ptr}, ptr %text_s12373
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = sext i32 %a1.first to i64
  %t14 = sext i32 %a1.last to i64
  %t15 = sub i64 %t14, %t13
  %t16 = add i64 %t15, 1
  %t17 = icmp sgt i64 %t13, %t14
  %t18 = select i1 %t17, i64 0, i64 %t16
  %t19 = add i32 0, 65536
  %t20 = trunc i64 %t18 to i32
  %t21 = icmp slt i32 %t20, %t19
  %t5 = select i1 %t21, i32 %t20, i32 %t19  ; 'MIN
  %t24 = icmp sge i32 %t5, 0
  %t25 = icmp sle i32 %t5, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L46, label %L45, !prof !1
L45:
  br label %L47
L47:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; bound check
  unreachable
L46:
  store i32 %t5, ptr %kept_s12374
  ; [sparrow-io-process.adb:94:7]
  ; CONST Copy : {ptr, ptr}
  %t28 = load i32, ptr %kept_s12374, !range !7
  %t32 = icmp slt i32 1, 1
  %t33 = icmp sgt i32 %t28, 2147483647
  %t34 = or i1 %t32, %t33
  %t35 = icmp sle i32 1, %t28
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L48, label %L49, !prof !0
L48:
  br label %L47  ; index range not compatible with index subtype
L49:
  ; apply Text (symbol)
  %t37 = load {ptr, ptr}, ptr %text_s12373
  %a.data = extractvalue {ptr, ptr} %t37, 0
  %a.bounds.39 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %t45 = load {ptr, ptr}, ptr %text_s12373
  %a.bounds.46 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %t50 = load {ptr, ptr}, ptr %text_s12373
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %t54 = load i32, ptr %kept_s12374, !range !7
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L50, label %L51, !prof !0
L50:
  br label %L47  ; arithmetic overflow
L51:
  %t59 = add i32 0, 1
  %t61 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t57, i32 %t59)
  %t62 = extractvalue {i32, i1} %t61, 0
  %t63 = extractvalue {i32, i1} %t61, 1
  br i1 %t63, label %L52, label %L53, !prof !0
L52:
  br label %L47  ; arithmetic overflow
L53:
  %t64 = icmp slt i32 %a1.first.48, %a1.first.41
  %t65 = icmp sgt i32 %a1.first.48, %a1.last.43
  %t66 = or i1 %t64, %t65
  %t67 = icmp slt i32 %t62, %a1.first.41
  %t68 = or i1 %t66, %t67
  %t69 = icmp sgt i32 %t62, %a1.last.43
  %t70 = or i1 %t68, %t69
  %t71 = icmp sle i32 %a1.first.48, %t62
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L54, label %L55, !prof !0
L54:
  br label %L47  ; slice bound outside array
L55:
  %t73 = sub i32 %a1.first.48, %a1.first.41
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t73  ; &A (slice'FIRST)
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.48, ptr %a1.first.addr.76
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t62, ptr %a1.last.addr.77
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t81 = sext i32 1 to i64
  %t82 = sext i32 %t28 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %a.bounds.87 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t92 = sext i32 %a1.first.89 to i64
  %t93 = sext i32 %a1.last.91 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = sext i32 %a1.first.99 to i64
  %t103 = sext i32 %a1.last.101 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %t108 = sext i32 1 to i64
  %t109 = sext i32 %t28 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = icmp ne i64 %t107, 0
  %t115 = icmp ne i64 %t86, 0
  %t116 = or i1 %t114, %t115
  %t117 = icmp ne i64 %t97, %t113
  %t118 = and i1 %t117, %t116
  br i1 %t118, label %L56, label %L57, !prof !0
L56:
  br label %L47  ; length check failed
L57:
  %a.data.119 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.131 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.132 = ptrtoint ptr %stack.now.131 to i64
  %frame.reaches = sub i64 %stack.now.addr.132, %t130  ; where this frame reaches
  %stack.floor.134 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.135 = icmp ugt i64 %frame.reaches, %stack.floor.134
  br i1 %stack.fits.135, label %L59, label %L58, !prof !1  ; stack extent probe
L58:
  call void @__ada_stack_check(i64 %t130)  ; storage exhaustion check
  br label %L59
L59:
  %t136 = alloca i8, i64 %t130, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t136)
  call void @llvm.memcpy.p0.p0.i64(ptr %t136, ptr %a.data.119, i64 %t130, i1 false)
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.slot.138, i32 0
  store i32 1, ptr %a1.first.addr.139
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.slot.138, i32 1
  store i32 %t28, ptr %a1.last.addr.140
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t136, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr %a.bounds.slot.138, 1
  store {ptr, ptr} %fat.142, ptr %copy_s12375
  ; [sparrow-io-process.adb:96:7]
  ; RETURN from Normalized
  %t143 = load {ptr, ptr}, ptr %copy_s12375
  %a.data.144 = extractvalue {ptr, ptr} %t143, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %t143, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = sext i32 %a1.first.147 to i64
  %t151 = sext i32 %a1.last.149 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = mul i64 %t155, 1
  %a.block.bytes = add i64 %t156, 8  ; bounds and elements together
  %a.bounds.158 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.159 = getelementptr i8, ptr %a.bounds.158, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.158, ptr %a.bounds.145, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.159, ptr %a.data.144, i64 %t156, i1 false)
  %fat.data.160 = insertvalue {ptr, ptr} undef, ptr %a.data.159, 0
  %fat.161 = insertvalue {ptr, ptr} %fat.data.160, ptr %a.bounds.158, 1
  ret {ptr, ptr} %fat.161
}


; ============================================================
; FUNCTION Environment
  ; [sparrow-io-process.adb:99:4]
; ============================================================
define {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %name_s12376 = alloca {ptr, ptr}
  %default_s12377 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L61, label %L60, !prof !1  ; stack extent probe
L60:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L61
L61:
  store {ptr, ptr} %p0, ptr %name_s12376
  store {ptr, ptr} %p1, ptr %default_s12377
  ; [sparrow-io-process.adb:100:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %name_s12376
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
  br label %Lorelse_check65
Lorelse_check65:
  br i1 %t22, label %Lorelse_done64, label %Lorelse_right63
Lorelse_right63:
  ; apply Variable (function)
  %t24 = load {ptr, ptr}, ptr %name_s12376
  %t25 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t28 = call {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr} %t24, {ptr, ptr} %fat)
  %a.bounds.29 = extractvalue {ptr, ptr} %t28, 1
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
  %t40 = add i32 0, 0
  %t42 = sext i32 %t40 to i64
  %t41 = icmp eq i64 %t39, %t42
  %t43 = zext i1 %t41 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Lorelse_merge66
Lorelse_merge66:
  br label %Lorelse_done64
Lorelse_done64:
  %t45 = phi i1 [ true, %Lorelse_check65 ], [ %t44, %Lorelse_merge66 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L67, label %L68  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L67:
  ; [sparrow-io-process.adb:101:10]
  ; RETURN from Environment
  ; apply Normalized (function)
  %t48 = load {ptr, ptr}, ptr %default_s12377
  %t49 = call {ptr, ptr} @sparrow__io__process__normalized_s2511072277({ptr, ptr} %t48)
  %a.data = extractvalue {ptr, ptr} %t49, 0
  %a.bounds.51 = extractvalue {ptr, ptr} %t49, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  %t56 = sext i32 %a1.first.53 to i64
  %t57 = sext i32 %a1.last.55 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = mul i64 %t61, 1
  %a.block.bytes = add i64 %t62, 8  ; bounds and elements together
  %a.bounds.64 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.65 = getelementptr i8, ptr %a.bounds.64, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.64, ptr %a.bounds.51, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.65, ptr %a.data, i64 %t62, i1 false)
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %a.data.65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr %a.bounds.64, 1
  ret {ptr, ptr} %fat.67
L68:
  br label %L62
  ; -- END IF
L62:
  ; [sparrow-io-process.adb:103:7]
  ; RETURN from Environment
  ; apply Normalized (function)
  ; apply Variable (function)
  %t68 = load {ptr, ptr}, ptr %name_s12376
  %t69 = getelementptr [0 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %t69, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr @.bnd3, 1
  %t72 = call {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr} %t68, {ptr, ptr} %fat.71)
  %t73 = call {ptr, ptr} @sparrow__io__process__normalized_s2511072277({ptr, ptr} %t72)
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %t86 = mul i64 %t85, 1
  %a.block.bytes.87 = add i64 %t86, 8  ; bounds and elements together
  %a.bounds.88 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.87)
  %a.data.89 = getelementptr i8, ptr %a.bounds.88, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.88, ptr %a.bounds.75, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.89, ptr %a.data.74, i64 %t86, i1 false)
  %fat.data.90 = insertvalue {ptr, ptr} undef, ptr %a.data.89, 0
  %fat.91 = insertvalue {ptr, ptr} %fat.data.90, ptr %a.bounds.88, 1
  ret {ptr, ptr} %fat.91
}


; ============================================================
; FUNCTION Processor_Count
  ; [sparrow-io-process.adb:110:4]
; ============================================================
define i32 @sparrow__io__process__processor_count_s2162345698() inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L70, label %L69, !prof !1  ; stack extent probe
L69:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L70
L70:
  ; [sparrow-io-process.adb:110:51]
  ; RETURN from Processor_Count
  %t5 = call i32 @sparrow__os__processor_count_s2162345698()
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t5
}


; ============================================================
; PROCEDURE Prepare_Networking
  ; [sparrow-io-process.adb:116:4]
; ============================================================
define void @sparrow__io__process__prepare_networking_s4196202084(ptr nonnull noalias nocapture dereferenceable(1) %p0) {
entry:
  %previous_s12379 = alloca i64
  %t17 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L72, label %L71, !prof !1  ; stack extent probe
L71:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L72
L72:
  %ready_s12378 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-process.adb:117:7]
  ; VAR Previous : i64
  ; [sparrow-io-process.adb:119:7]
  ; ASSIGN Previous :=
  ; apply C_Signal (function)
  ; apply To_Address (function)
  %t9 = zext i32 1 to i64
  %t10 = icmp uge i64 %t9, 0
  %t11 = icmp sge i32 1, 0
  %t12 = and i1 %t11, %t10
  %t13 = icmp ule i64 %t9, 18446744073709551615
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L74, label %L73, !prof !1
L73:
  br label %L75
L75:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L74:
  %t16 = sext i32 1 to i64
  store i64 %t16, ptr %t17  ; UC src
  %t18 = load i64, ptr %t17  ; UC dst
  %t19 = call i64 @signal(i32 13, i64 %t18)
  store i64 %t19, ptr %previous_s12379  ; assignment
  ; [sparrow-io-process.adb:120:7]
  ; ASSIGN Ready :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %ready_s12378  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Raise_Descriptor_Limit
  ; [sparrow-io-process.adb:127:4]
; ============================================================
define void @sparrow__io__process__raise_descriptor_limit_s2701081346(ptr nonnull noalias nocapture dereferenceable(4) %p0) {
entry:
  %now_s12381 = alloca [16 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L77, label %L76, !prof !1  ; stack extent probe
L76:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L77
L77:
  %limit_s12380 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-process.adb:128:7]
  ; VAR Now : ptr
  %t5 = getelementptr i8, ptr %now_s12381, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 16, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %now_s12381, i64 0
  ; [sparrow-io-process.adb:130:7]
  ; ASSIGN Limit :=
  %t7 = add i32 0, 1024
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %limit_s12380  ; assignment
  ; [sparrow-io-process.adb:131:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Getrlimit (function)
  %t10 = getelementptr i8, ptr %now_s12381, i64 0  ; 'Access
  %t12 = call i32 @getrlimit(i32 7, ptr %t10)
  %t13 = add i32 0, 0
  %t14 = icmp ne i32 %t12, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L79, label %L80  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L79:
  ; [sparrow-io-process.adb:132:10]
  ; RETURN from Raise_Descriptor_Limit
  ret void
L80:
  br label %L78
  ; -- END IF
L78:
  ; [sparrow-io-process.adb:135:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = getelementptr i8, ptr %now_s12381, i64 0  ; field
  %t19 = load i64, ptr %t18  ; .Current
  %t22 = getelementptr i8, ptr %now_s12381, i64 8  ; field
  %t23 = load i64, ptr %t22  ; .Maximum
  %t25 = sext i32 4000000 to i64
  %t26 = icmp ult i64 %t23, %t25
  %t20 = select i1 %t26, i64 %t23, i64 %t25  ; 'MIN
  %t27 = icmp ult i64 %t19, %t20
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L82, label %L83  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L82:
  ; [sparrow-io-process.adb:136:10]
  ; ASSIGN .Current :=
  %t31 = getelementptr i8, ptr %now_s12381, i64 0  ; field
  %t34 = getelementptr i8, ptr %now_s12381, i64 8  ; field
  %t35 = load i64, ptr %t34  ; .Maximum
  %t37 = sext i32 4000000 to i64
  %t38 = icmp ult i64 %t35, %t37
  %t32 = select i1 %t38, i64 %t35, i64 %t37  ; 'MIN
  store i64 %t32, ptr %t31  ; assignment
  ; [sparrow-io-process.adb:137:10]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setrlimit (function)
  %t40 = getelementptr i8, ptr %now_s12381, i64 0  ; 'Access
  %t42 = call i32 @setrlimit(i32 7, ptr %t40)
  %t43 = add i32 0, 0
  %t44 = icmp ne i32 %t42, %t43
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br label %Lorelse_check87
Lorelse_check87:
  br i1 %t46, label %Lorelse_done86, label %Lorelse_right85
Lorelse_right85:
  ; apply C_Getrlimit (function)
  %t48 = getelementptr i8, ptr %now_s12381, i64 0  ; 'Access
  %t50 = call i32 @getrlimit(i32 7, ptr %t48)
  %t51 = add i32 0, 0
  %t52 = icmp ne i32 %t50, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Lorelse_merge88
Lorelse_merge88:
  br label %Lorelse_done86
Lorelse_done86:
  %t55 = phi i1 [ true, %Lorelse_check87 ], [ %t54, %Lorelse_merge88 ]
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L89, label %L90  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L89:
  br label %L84
L90:
  br label %L84
  ; -- END IF
L84:
  br label %L81
L83:
  br label %L81
  ; -- END IF
L81:
  ; [sparrow-io-process.adb:142:7]
  ; ASSIGN Limit :=
  ; apply NATURAL (type conversion)
  %t60 = getelementptr i8, ptr %now_s12381, i64 0  ; field
  %t61 = load i64, ptr %t60  ; .Current
  %t63 = sext i32 4000000 to i64
  %t64 = icmp ult i64 %t61, %t63
  %t58 = select i1 %t64, i64 %t61, i64 %t63  ; 'MIN
  %t67 = zext i64 %t58 to i128
  %t68 = sext i32 0 to i128
  %t69 = sext i32 2147483647 to i128
  %t70 = icmp sge i128 %t67, %t68
  %t71 = icmp sle i128 %t67, %t69
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L92, label %L91, !prof !1
L91:
  br label %L93
L93:
  %t73 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t73)  ; bound check
  unreachable
L92:
  %t74 = trunc i64 %t58 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t74, ptr %limit_s12380  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Log
  ; [sparrow-io-process.adb:149:4]
; ============================================================
define void @sparrow__io__process__log_s2428157781({ptr, ptr} %p0) {
entry:
  %message_s12382 = alloca {ptr, ptr}
  %line_s12383 = alloca {ptr, ptr}
  %t13 = alloca i8
  %written_s12384 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L95, label %L94, !prof !1  ; stack extent probe
L94:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L95
L95:
  store {ptr, ptr} %p0, ptr %message_s12382
  ; [sparrow-io-process.adb:150:7]
  ; CONST Line : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %message_s12382
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t5, 0
  store i8 10, ptr %t13
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %a.bounds.16 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %a.data.21 = extractvalue {ptr, ptr} %fat, 0
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = sext i32 %a1.first.18 to i64
  %t29 = sext i32 %a1.last.20 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = add i64 %t27, %t33
  %t35 = icmp eq i64 %t27, 0
  %t36 = select i1 %t35, i32 %a1.first.18, i32 %a1.first  ; result low (null-left → right's low)
  %t37 = sext i32 %t36 to i64
  %t38 = add i64 %t37, %t34
  %t39 = sub i64 %t38, 1  ; low + total_len - 1
  %t40 = sext i32 %a1.last.20 to i64
  %t41 = select i1 %t35, i64 %t40, i64 %t39  ; result high (null-left → right's high)
  %t42 = icmp ne i64 %t34, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L96, label %L97, !prof !0
L96:
  br label %L98
L98:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L97:
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %stack.now.49 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.50 = ptrtoint ptr %stack.now.49 to i64
  %frame.reaches = sub i64 %stack.now.addr.50, %a.block.bytes  ; where this frame reaches
  %stack.floor.52 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.53 = icmp ugt i64 %frame.reaches, %stack.floor.52
  br i1 %stack.fits.53, label %L100, label %L99, !prof !1  ; stack extent probe
L99:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L100
L100:
  %t54 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t54)
  %a.data.55 = getelementptr i8, ptr %t54, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t27, i1 false)
  %t56 = getelementptr i8, ptr %a.data.55, i64 %t27
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %a.data.21, i64 %t33, i1 false)
  %t57 = trunc i64 %t41 to i32
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %t54, i32 0
  store i32 %t36, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %t54, i32 1
  store i32 %t57, ptr %a1.last.addr.59
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr %t54, 1
  store {ptr, ptr} %fat.61, ptr %line_s12383  ; the object IS the result
  ; [sparrow-io-process.adb:151:7]
  ; VAR Written : i64
  ; [sparrow-io-process.adb:153:7]
  ; ASSIGN Written :=
  ; apply C_Write (function)
  %t62 = add i32 0, 2
  %t64 = load {ptr, ptr}, ptr %line_s12383
  %a.data.65 = extractvalue {ptr, ptr} %t64, 0
  %a.bounds.66 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %t72 = load {ptr, ptr}, ptr %line_s12383
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a.last = sext i32 %a1.first.75 to i64
  %t77 = sext i32 %a1.first.68 to i64
  %t78 = sext i32 %a1.last.70 to i64
  %index.offset = sub i64 %a.last, %t77  ; index - first
  %t80 = sub i64 %t78, %t77
  %t81 = add i64 %t80, 1
  %t82 = icmp slt i64 %t81, 1
  %index.room = select i1 %t82, i64 0, i64 %t81  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L101, label %L102, !prof !0
L101:
  br label %L98  ; index check failed
L102:
  %t85 = sext i32 %a1.first.75 to i64
  %t86 = sext i32 %a1.first.68 to i64
  %elt.offset = sub nsw i64 %t85, %t86  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.65, i64 %elt.offset  ; &A (I)
  %t63 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t90 = load {ptr, ptr}, ptr %line_s12383
  %a.bounds.91 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t96 = sext i32 %a1.first.93 to i64
  %t97 = sext i32 %a1.last.95 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %t104 = icmp uge i64 %t101, 0
  %t105 = icmp sge i64 %t101, 0
  %t106 = and i1 %t105, %t104
  %t107 = icmp ule i64 %t101, 18446744073709551615
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L104, label %L103, !prof !1
L103:
  br label %L98  ; bound check
L104:
  %t109 = call i64 @write(i32 %t62, i64 %t63, i64 %t101)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t109, ptr %written_s12384  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Write_Error
  ; [sparrow-io-process.adb:156:4]
; ============================================================
define void @sparrow__io__process__write_error_s2428157781({ptr, ptr} %p0) {
entry:
  %data_s12385 = alloca {ptr, ptr}
  %next_s12386 = alloca i32
  %written_s12387 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L106, label %L105, !prof !1  ; stack extent probe
L105:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L106
L106:
  store {ptr, ptr} %p0, ptr %data_s12385
  ; [sparrow-io-process.adb:157:7]
  ; VAR Next : i32
  %t6 = load {ptr, ptr}, ptr %data_s12385
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %next_s12386
  ; [sparrow-io-process.adb:158:7]
  ; VAR Written : i64
  ; [sparrow-io-process.adb:160:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L107
  ; -- loop header (L107)
L107:
  ; -- WHILE condition
  %t11 = load i32, ptr %next_s12386, !range !7
  %t13 = load {ptr, ptr}, ptr %data_s12385
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp sle i32 %t11, %a1.last
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L108, label %L109  ; WHILE cond -> body/exit
  ; -- loop body (L108)
L108:
  ; [sparrow-io-process.adb:161:10]
  ; ASSIGN Written :=
  ; apply C_Write (function)
  %t20 = add i32 0, 2
  %t22 = load {ptr, ptr}, ptr %data_s12385
  %a.data = extractvalue {ptr, ptr} %t22, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = load i32, ptr %next_s12386, !range !7
  %a.last = sext i32 %t29 to i64
  %t31 = sext i32 %a1.first.26 to i64
  %t32 = sext i32 %a1.last.28 to i64
  %index.offset = sub i64 %a.last, %t31  ; index - first
  %t34 = sub i64 %t32, %t31
  %t35 = add i64 %t34, 1
  %t36 = icmp slt i64 %t35, 1
  %index.room = select i1 %t36, i64 0, i64 %t35  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L110, label %L111, !prof !0
L110:
  br label %L112
L112:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; index check failed
  unreachable
L111:
  %t40 = sext i32 %t29 to i64
  %t41 = sext i32 %a1.first.26 to i64
  %elt.offset = sub nsw i64 %t40, %t41  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t21 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t45 = load {ptr, ptr}, ptr %data_s12385
  %a.bounds.46 = extractvalue {ptr, ptr} %t45, 1
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %t49 = load i32, ptr %next_s12386, !range !7
  %t51 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L113, label %L114, !prof !0
L113:
  br label %L112  ; arithmetic overflow
L114:
  %t54 = add i32 0, 1
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t52, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L115, label %L116, !prof !0
L115:
  br label %L112  ; arithmetic overflow
L116:
  %t61 = zext i32 %t57 to i64
  %t62 = icmp uge i64 %t61, 0
  %t63 = icmp sge i32 %t57, 0
  %t64 = and i1 %t63, %t62
  %t65 = icmp ule i64 %t61, 18446744073709551615
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L118, label %L117, !prof !1
L117:
  br label %L112  ; bound check
L118:
  %t67 = zext i32 %t57 to i64
  %t68 = call i64 @write(i32 %t20, i64 %t21, i64 %t67)
  ; bound check omitted: the operands confine the value to Long
  store i64 %t68, ptr %written_s12387  ; assignment
  ; [sparrow-io-process.adb:162:10]
  ; IF statement
  ; -- evaluate condition
  %t70 = load i64, ptr %written_s12387
  %t71 = add i32 0, 0
  %t73 = sext i32 %t71 to i64
  %t72 = icmp sgt i64 %t70, %t73
  %t74 = zext i1 %t72 to i8
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L120, label %L121  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L120:
  ; [sparrow-io-process.adb:163:13]
  ; ASSIGN Next :=
  %t76 = load i32, ptr %next_s12386, !range !7
  ; apply NATURAL (type conversion)
  %t77 = load i64, ptr %written_s12387
  %t80 = sext i32 0 to i64
  %t81 = sext i32 2147483647 to i64
  %t82 = icmp sge i64 %t77, %t80
  %t83 = icmp sle i64 %t77, %t81
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L123, label %L122, !prof !1
L122:
  br label %L112  ; bound check
L123:
  %t85 = trunc i64 %t77 to i32
  %t87 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t76, i32 %t85)
  %t88 = extractvalue {i32, i1} %t87, 0
  %t89 = extractvalue {i32, i1} %t87, 1
  br i1 %t89, label %L124, label %L125, !prof !0
L124:
  br label %L112  ; arithmetic overflow
L125:
  %t93 = icmp sge i32 %t88, 0
  %t94 = icmp sle i32 %t88, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L127, label %L126, !prof !1
L126:
  br label %L112  ; bound check
L127:
  store i32 %t88, ptr %next_s12386  ; assignment
  br label %L119

  ; -- ELSIF #1
  ; [sparrow-io-process.adb:164:10]
L121:
  %t96 = load i64, ptr %written_s12387
  %t97 = add i32 0, 0
  %t99 = sext i32 %t97 to i64
  %t98 = icmp slt i64 %t96, %t99
  %t100 = zext i1 %t98 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_check130
Landthen_check130:
  br i1 %t101, label %Landthen_right128, label %Landthen_done129
Landthen_right128:
  %t102 = call i32 @sparrow__io__posix__last_errno_s3548187960()
  %t104 = icmp eq i32 %t102, 4
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_merge131
Landthen_merge131:
  br label %Landthen_done129
Landthen_done129:
  %t107 = phi i1 [ false, %Landthen_check130 ], [ %t106, %Landthen_merge131 ]
  %t108 = zext i1 %t107 to i8
  %t109 = icmp ne i8 %t108, 0
  br i1 %t109, label %L132, label %L133  ; ELSIF cond
L132:
  br label %L119
L133:
  ; -- ELSE branch
  ; [sparrow-io-process.adb:167:13]
  ; EXIT (innermost loop)
  br label %L109  ; unconditional exit
  ; -- END IF
L119:
  ; -- back to loop header
  br label %L107
  ; -- END LOOP (L109)
L109:
  ret void
}


; ============================================================
; PROCEDURE Stop
  ; [sparrow-io-process.adb:176:4]
; ============================================================
define void @sparrow__io__process__stop_s2701081346(i32 %p0) {
entry:
  %code_s12388 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L135, label %L134, !prof !1  ; stack extent probe
L134:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L135
L135:
  store i32 %p0, ptr %code_s12388
  ; [sparrow-io-process.adb:177:7]
  ; CALL Quit
  ; apply Quit (procedure)
  %t5 = load i32, ptr %code_s12388
  call void @sparrow__os__quit_s2701081346(i32 %t5)
  ret void
}


; Package body elaboration
define void @sparrow__io__process___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__io__process__read_clock_s2277500266.elab  ; Read_Clock body elaborated
  store i1 true, ptr @sparrow__io__process__read_clock_s2454131600.elab  ; Read_Clock body elaborated
  store i1 true, ptr @sparrow__io__process__read_monotonic_s2768053516.elab  ; Read_Monotonic body elaborated
  store i1 true, ptr @sparrow__io__process__sleep_s2768053516.elab  ; Sleep body elaborated
  store i1 true, ptr @sparrow__io__process__environment_s2511072277.elab  ; Environment body elaborated
  store i1 true, ptr @sparrow__io__process__environment_s2676459095.elab  ; Environment body elaborated
  store i1 true, ptr @sparrow__io__process__processor_count_s2162345698.elab  ; Processor_Count body elaborated
  store i1 true, ptr @sparrow__io__process__prepare_networking_s4196202084.elab  ; Prepare_Networking body elaborated
  store i1 true, ptr @sparrow__io__process__raise_descriptor_limit_s2701081346.elab  ; Raise_Descriptor_Limit body elaborated
  store i1 true, ptr @sparrow__io__process__log_s2428157781.elab  ; Log body elaborated
  store i1 true, ptr @sparrow__io__process__write_error_s2428157781.elab  ; Write_Error body elaborated
  store i1 true, ptr @sparrow__io__process__stop_s2701081346.elab  ; Stop body elaborated
  store i1 true, ptr @sparrow__io__process.elab  ; Process body elaborated
  ret void
}

declare i32 @setrlimit(i32, ptr)

; String constants
@sparrow__io__process.elab = linkonce_odr global i1 false
@sparrow__io__process__read_clock_s2277500266.elab = linkonce_odr global i1 false
@sparrow__io__process__read_clock_s2454131600.elab = linkonce_odr global i1 false
@sparrow__io__process__read_monotonic_s2768053516.elab = linkonce_odr global i1 false
@sparrow__io__process__sleep_s2768053516.elab = linkonce_odr global i1 false
@sparrow__io__process__environment_s2511072277.elab = linkonce_odr global i1 false
@sparrow__io__process__environment_s2676459095.elab = linkonce_odr global i1 false
@sparrow__io__process__processor_count_s2162345698.elab = linkonce_odr global i1 false
@sparrow__io__process__prepare_networking_s4196202084.elab = linkonce_odr global i1 false
@sparrow__io__process__raise_descriptor_limit_s2701081346.elab = linkonce_odr global i1 false
@sparrow__io__process__log_s2428157781.elab = linkonce_odr global i1 false
@sparrow__io__process__write_error_s2428157781.elab = linkonce_odr global i1 false
@sparrow__io__process__stop_s2701081346.elab = linkonce_odr global i1 false
@sparrow__io__process__read_s4262825323.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__io__process__normalized_s2511072277.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L838, label %L837, !prof !1  ; stack extent probe
L837:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L838
L838:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L840, label %L839, !prof !1
L839:
  br label %L841
L841:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L840:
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
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 -128}
!9 = !{i8 0, i8 2}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i8 0, i8 3}
