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
declare void @free (ptr)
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
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare double @llvm.round.f64 (double)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
; online cores as __ada_tasking_init found them, 0 where the host
; does not say; spun task threads, raised once a thread is running
; and lowered by whichever join claims its identifier.  Both are
; advice to __ada_spin_budget and nothing reads them for a decision
; that has to be right, so a stale read only mistunes one spin.
@__ada_spin_cores = linkonce_odr global i32 0
@__ada_task_threads = linkonce_odr global i32 0
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; a Finalize that propagated leaves its mark here; the finalization
; that invoked it carries on, and turns the mark into PROGRAM_ERROR
; once every object it owes has been finalized
@__finalize_failed = linkonce_odr thread_local(initialexec) global i8 0
@__master_chain = linkonce_odr thread_local(initialexec) global ptr null
; retired master records, reusable by this thread; enter and release
; both run on the owning task's thread, so no lock guards this list
@__master_free = linkonce_odr thread_local(initialexec) global ptr null
; retired task control blocks, reusable by this thread; created and
; reclaimed by the master's owner, so no lock guards this list either
@__tcb_free = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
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
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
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

define linkonce_odr void @__ada_cpu_relax() alwaysinline nounwind {
  call void asm sideeffect "pause", "~{memory}"()
  ret void
}

; sized for the largest host pthread objects (macOS: mutex 64, cond 48);
; zeroed storage is not a valid mutex or condition everywhere, so main
; initialises them through __ada_tasking_init before elaboration
@__rv_mutex = linkonce_odr global [64 x i8] zeroinitializer, align 8
define linkonce_odr void @__ada_rt_lock() {
entry:
  %rc_fast = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_fast = icmp eq i32 %rc_fast, 0
  br i1 %got_fast, label %out, label %spin
spin:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ]
  call void @__ada_cpu_relax()
  %rc_spun = call i32 @pthread_mutex_trylock(ptr @__rv_mutex)
  %got_spun = icmp eq i32 %rc_spun, 0
  br i1 %got_spun, label %out, label %more
more:
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, 48
  br i1 %keep, label %again, label %block
again:
  br label %spin
block:
  %_l = call i32 @pthread_mutex_lock(ptr @__rv_mutex)
  br label %out
out:
  ret void
}
define linkonce_odr void @__ada_rt_unlock() {
  %_u = call i32 @pthread_mutex_unlock(ptr @__rv_mutex)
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

; the fence orders the caller's store of the word before the read of
; the parked count, so no caller has to store it seq_cst itself
define linkonce_odr void @__ada_wake_word(ptr %w, ptr %parked) {
entry:
  fence seq_cst
  %asleep = load atomic i32, ptr %parked seq_cst, align 4
  %any = icmp ne i32 %asleep, 0
  br i1 %any, label %rouse, label %out
rouse:
  %_rc = call i64 (i64, ...) @syscall(i64 202, ptr %w, i64 129, i64 2147483647, ptr null)
  br label %out
out:
  ret void
}

; entered with the runtime lock held, which is why it may take the
; task's: that order is the one every path in the runtime keeps
define linkonce_odr void @__ada_release_callers(ptr %tcb) {
entry:
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %qhp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %svp = getelementptr i8, ptr %tcb, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tcb)
  br label %qloop
qloop:
  %q = load ptr, ptr %qhp
  %qend = icmp eq ptr %q, null
  br i1 %qend, label %sloop, label %qrel
qrel:
  %qnxp = getelementptr i8, ptr %q, i64 32  ; Rendezvous_Record.NEXT
  %qnx = load ptr, ptr %qnxp
  store atomic ptr %qnx, ptr %qhp monotonic, align 8
  %qep = getelementptr i8, ptr %q, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %qep
  %qcp = getelementptr i8, ptr %q, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %qwp = getelementptr i8, ptr %q, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %qcp seq_cst, align 4
  call void @__ada_wake_word(ptr %qcp, ptr %qwp)
  br label %qloop
sloop:
  %s = load ptr, ptr %svp
  %send = icmp eq ptr %s, null
  br i1 %send, label %done, label %srel
srel:
  %snxp = getelementptr i8, ptr %s, i64 32  ; Rendezvous_Record.NEXT
  %snx = load ptr, ptr %snxp
  store ptr %snx, ptr %svp
  %sep = getelementptr i8, ptr %s, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %sep
  %scp = getelementptr i8, ptr %s, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %swp = getelementptr i8, ptr %s, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %scp seq_cst, align 4
  call void @__ada_wake_word(ptr %scp, ptr %swp)
  br label %sloop
done:
  call void @__ada_task_unlock(ptr %tcb)
  ret void
}

; completion (RM 9.4): the task accepts no more calls, so every caller
; queued or served is released with TASKING_ERROR, and whoever waits
; on this block's word -- an activator, a caller awaiting its
; teardown, a dependent at a terminate alternative -- is told.  Run
; under the runtime lock
define linkonce_odr void @__ada_task_complete(ptr %tcb, i8 %terminated) {
entry:
  %cp = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  store i8 1, ptr %cp
  %dead = icmp ne i8 %terminated, 0
  br i1 %dead, label %mark, label %release
mark:
  %tp = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  store atomic i8 1, ptr %tp release, align 1
  br label %release
release:
  call void @__ada_release_callers(ptr %tcb)
  call void @__ada_task_signal(ptr %tcb)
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

define linkonce_odr void @__ada_reraise() uwtable noinline cold {
  %exc = call i64 @__ada_current_exception()
  %detail = load ptr, ptr @__reported_detail
  store ptr %detail, ptr @__pending_detail
  tail call void @__ada_raise(i64 %exc)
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
define linkonce_odr i64 @__ada_current_exception() nounwind willreturn {
  %idp = load ptr, ptr @__current_exception
  %exc = ptrtoint ptr %idp to i64
  ret i64 %exc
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

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
}

; ---- One mutual-exclusion word, 0 free and -1 held, over a parked
;      count beside it: a task's entry queue and a protected object
;      each keep one in their own storage, and each takes it through
;      here.  A thread that holds one never asks for the runtime
;      lock: the order is always runtime lock first, own lock second
define linkonce_odr void @__ada_lock_word(ptr %lw, ptr %lp) {
entry:
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %got = cmpxchg ptr %lw, i32 0, i32 -1 acquire monotonic
  %ok = extractvalue { i32, i1 } %got, 1
  br i1 %ok, label %out, label %busy
busy:
  %fresh = icmp slt i32 %b, 0
  br i1 %fresh, label %ask, label %have
ask:
  %asked = call i32 @__ada_spin_budget()
  br label %have
have:
  %budget = phi i32 [ %asked, %ask ], [ %b, %busy ]
  %i2 = add i32 %i, 1
  %keep = icmp ult i32 %i2, %budget
  br i1 %keep, label %again, label %park
again:
  call void @__ada_cpu_relax()
  br label %try
park:
  %held = extractvalue { i32, i1 } %got, 0
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 %held, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_unlock_word(ptr %lw, ptr %lp) {
  store atomic i32 0, ptr %lw release, align 4
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_lock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_task_unlock(ptr %tcb) {
  %lw = getelementptr i8, ptr %tcb, i64 128  ; Task_Control_Block.RENDEZVOUS_LOCK
  %lp = getelementptr i8, ptr %tcb, i64 132  ; Task_Control_Block.RENDEZVOUS_LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; ---- What a spin is worth right now: one unit of budget per online
;      core, never more than the cap, nothing at all on a uniprocessor
;      where the holder cannot be running beside us, and only a token
;      when the task threads already outnumber the cores
define linkonce_odr i32 @__ada_spin_budget() nounwind willreturn {
entry:
  %cores = load atomic i32, ptr @__ada_spin_cores monotonic, align 4
  %unknown = icmp slt i32 %cores, 1
  br i1 %unknown, label %flat, label %known
flat:
  ret i32 16384
known:
  %alone = icmp eq i32 %cores, 1
  br i1 %alone, label %cold, label %share
share:
  %threads = load atomic i32, ptr @__ada_task_threads monotonic, align 4
  %runnable = add i32 %threads, 1
  %crowded = icmp sgt i32 %runnable, %cores
  br i1 %crowded, label %token, label %room
token:
  ret i32 64
room:
  %wide = icmp sgt i32 %cores, 8
  %spread = select i1 %wide, i32 8, i32 %cores
  %budget = mul i32 %spread, 2048
  ret i32 %budget
cold:
  ret i32 0
}

define linkonce_odr void @__ada_master_disown(ptr %rec) {
entry:
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %walk
walk:
  %oh = getelementptr i8, ptr %owner, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  br label %loop
loop:
  %slot = phi ptr [ %oh, %walk ], [ %np, %step ]
  %node = load ptr, ptr %slot
  %end = icmp eq ptr %node, null
  br i1 %end, label %done, label %chk
chk:
  %hit = icmp eq ptr %node, %rec
  br i1 %hit, label %unlink, label %step
unlink:
  %np2 = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  %next = load ptr, ptr %np2
  store ptr %next, ptr %slot
  br label %done
step:
  %np = getelementptr i8, ptr %node, i64 40  ; Master_Record.OWNER_NEXT
  br label %loop
done:
  ret void
}

define linkonce_odr void @__ada_all_tasks_unlink(ptr %tcb) {
entry:
  %nxp = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %restart
restart:
  %head = load atomic ptr, ptr @__all_tasks acquire, align 8
  %ishead = icmp eq ptr %head, %tcb
  br i1 %ishead, label %pophead, label %walkstart
pophead:
  %nx = load ptr, ptr %nxp
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %nx acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %out, label %restart  ; a push made this interior
walkstart:
  %none = icmp eq ptr %head, null
  br i1 %none, label %out, label %walk
walk:
  %prev = phi ptr [ %head, %walkstart ], [ %cur, %step ]
  %pnp = getelementptr i8, ptr %prev, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %cur = load ptr, ptr %pnp
  %atend = icmp eq ptr %cur, null
  br i1 %atend, label %out, label %chk
chk:
  %hit = icmp eq ptr %cur, %tcb
  br i1 %hit, label %unlink, label %step
step:
  br label %walk
unlink:
  %nx2 = load ptr, ptr %nxp
  store ptr %nx2, ptr %pnp
  br label %out
out:
  ret void
}

define linkonce_odr void @__ada_master_release(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  call void @__ada_master_disown(ptr %rec)
  %headp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  %rp = getelementptr i8, ptr %rec, i64 49  ; Master_Record.RECLAIM_DEPENDENTS
  %rd = load i8, ptr %rp
  %reclaim = icmp ne i8 %rd, 0
  br i1 %reclaim, label %uloop, label %keep
keep:
  call void @__ada_rt_unlock()
  br label %pop
uloop:
  %ut = phi ptr [ %head, %entry ], [ %unext, %ubody ]
  %uend = icmp eq ptr %ut, null
  br i1 %uend, label %unlocked, label %ubody
ubody:
  call void @__ada_all_tasks_unlink(ptr %ut)
  %unp = getelementptr i8, ptr %ut, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %unext = load ptr, ptr %unp
  br label %uloop
unlocked:
  call void @__ada_rt_unlock()
  br label %floop
floop:
  %ft = phi ptr [ %head, %unlocked ], [ %fnext, %fbody ]
  %fend = icmp eq ptr %ft, null
  br i1 %fend, label %pop, label %fbody
fbody:
  %fnp = getelementptr i8, ptr %ft, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %fnext = load ptr, ptr %fnp
  %fdp = getelementptr i8, ptr %ft, i64 144  ; Task_Control_Block.DISCRIMINANT_BLOCK
  %fdb = load ptr, ptr %fdp
  call void @free(ptr %fdb)
  %fal = getelementptr i8, ptr %ft, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %ffh = load ptr, ptr @__tcb_free
  store ptr %ffh, ptr %fal  ; RM 9.4: dies with its master, block reused
  store ptr %ft, ptr @__tcb_free
  br label %floop
pop:
  %pp = getelementptr i8, ptr %rec, i64 8  ; Master_Record.ENCLOSING_MASTER
  %prev = load ptr, ptr %pp
  store ptr %prev, ptr @__master_chain
  %flh = load ptr, ptr @__master_free
  store ptr %flh, ptr %pp  ; freelist threads the enclosing link
  store ptr %rec, ptr @__master_free
  ret void
}

; the dependents of a master re-test their terminate condition when
; the master's state moves: at its completion, and when its awake
; count reaches zero
define linkonce_odr void @__ada_master_signal_dependents(ptr %rec) {
entry:
  %hp = getelementptr i8, ptr %rec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load atomic ptr, ptr %hp acquire, align 8
  br label %loop
loop:
  %dep = phi ptr [ %head, %entry ], [ %next, %body ]
  %end = icmp eq ptr %dep, null
  br i1 %end, label %out, label %body
body:
  call void @__ada_task_signal(ptr %dep)
  %np = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %next = load ptr, ptr %np
  br label %loop
out:
  ret void
}

define linkonce_odr void @__ada_master_complete(ptr %rec) {
entry:
  call void @__ada_rt_lock()
  %fp = getelementptr i8, ptr %rec, i64 48  ; Master_Record.DONE
  store i8 1, ptr %fp
  call void @__ada_master_signal_dependents(ptr %rec)
  call void @__ada_rt_unlock()
  ret void
}

define linkonce_odr ptr @__ada_master_current() {
entry:
  %rec = load ptr, ptr @__master_chain
  ret ptr %rec
}

define linkonce_odr void @__ada_master_unwind(ptr %saved) {
entry:
  br label %check
check:
  %cur = call ptr @__ada_master_current()
  %atsaved = icmp eq ptr %cur, %saved
  br i1 %atsaved, label %done, label %chknull
chknull:
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %done, label %flag
flag:
  call void @__ada_master_complete(ptr %cur)  ; master complete (unwind)
  br label %complete_pass
complete_pass:
  call void @__ada_rt_lock()
  %headp = getelementptr i8, ptr %cur, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %head = load ptr, ptr %headp
  br label %cloop
cloop:
  %ctcb = phi ptr [ %head, %complete_pass ], [ %cnext, %cstep ]
  %cdone = icmp eq ptr %ctcb, null
  br i1 %cdone, label %join_pass, label %cbody
cbody:
  %ctid_slot = getelementptr i8, ptr %ctcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %ctid = load ptr, ptr %ctid_slot
  %unactivated = icmp eq ptr %ctid, null
  br i1 %unactivated, label %cmark, label %cstep
cmark:
  call void @__ada_task_complete(ptr %ctcb, i8 1)  ; completed without activation, hence terminated
  br label %cstep
cstep:
  %cnp = getelementptr i8, ptr %ctcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %cnext = load ptr, ptr %cnp
  br label %cloop
join_pass:
  call void @__ada_rt_unlock()
  br label %jloop
jloop:
  %jtcb = phi ptr [ %head, %join_pass ], [ %jnext, %jbody ]
  %jdone = icmp eq ptr %jtcb, null
  br i1 %jdone, label %pop, label %jbody
jbody:
  call void @__ada_task_join(ptr %jtcb)
  %jnp = getelementptr i8, ptr %jtcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %jnext = load ptr, ptr %jnp
  br label %jloop
pop:
  call void @__ada_master_release(ptr %cur)
  br label %check
done:
  ret void
}

define linkonce_odr void @__ada_task_join(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %peek = load ptr, ptr %tid_slot
  %pn = icmp eq ptr %peek, null
  br i1 %pn, label %done, label %claim
claim:
  call void @__ada_rt_lock()
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %tn = icmp eq ptr %tid, null
  br i1 %tn, label %done, label %join
join:
  %_thdn = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %done
done:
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

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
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
declare i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr})
declare void @sparrow__crypto__random__fill_s2428157781(ptr nonnull)
declare void @sparrow__crypto__random__token_s2159667787(i32, ptr nonnull, ptr nonnull dereferenceable(4))
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651), ptr nonnull, ptr nonnull readonly dereferenceable(1))
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651))
declare i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651))
declare i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651))
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))
declare ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__set_context_s2828936454(ptr nonnull dereferenceable(1651), ptr nonnull readonly dereferenceable(159))
declare void @sparrow__http__requests__load_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__load_head_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))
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

  ; [sparrow-http-spans.ads:32:4]
  ; CONST Max_Text : i32

; ============================================================
; FUNCTION Now
  ; [sparrow-http-spans.adb:10:4]
; ============================================================
define i64 @sparrow__http__spans__now_s2894663203() inlinehint {
entry:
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
  ; [sparrow-http-spans.adb:10:62]
  ; RETURN from Now
  ; apply Unix_Nanoseconds (type conversion)
  %t5 = call i64 @sparrow__os__unix_nanoseconds_s2187272380()
  ; bound check omitted: the operands confine the value to Unix_Nanoseconds
  ; bound check omitted: the operands confine the value to Unix_Nanoseconds
  ret i64 %t5
}

  ; [sparrow-http-spans.adb:13:4]
  ; CONST Full_Range : i32
  ; [sparrow-http-spans.adb:15:4]
  ; VAR Active_Exporter : {ptr, ptr}
@sparrow__http__spans__active_exporter = global {ptr, ptr} zeroinitializer, align 8
  ; [sparrow-http-spans.adb:16:4]
  ; VAR Threshold : i64
@sparrow__http__spans__threshold = global i64 0

; ============================================================
; PROCEDURE Set_Exporter
  ; [sparrow-http-spans.adb:18:4]
; ============================================================
define void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr} %p0, double %p1) {
entry:
  %export_s12549 = alloca {ptr, ptr}
  %sample_ratio_s12550 = alloca double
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
  store {ptr, ptr} %p0, ptr %export_s12549
  store double %p1, ptr %sample_ratio_s12550
  ; [sparrow-http-spans.adb:19:7]
  ; ASSIGN Threshold :=
  ; apply Unsigned_64 (type conversion)
  ; apply Floor (function)
  %t5 = load double, ptr %sample_ratio_s12550
  ; apply LONG_FLOAT (type conversion)
  %t7 = sitofp i64 72057594037927936 to double
  %t8 = fmul double %t5, %t7
  %t9 = call double @sparrow__floor_s2973613743(double %t8)
  %t11 = call double @llvm.round.f64(double %t9)
  %t10 = fptoui double %t11 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store atomic volatile i64 %t10, ptr @sparrow__http__spans__threshold seq_cst, align 8  ; assignment
  ; [sparrow-http-spans.adb:20:7]
  ; ASSIGN Active_Exporter :=
  %t13 = load {ptr, ptr}, ptr %export_s12549
  store {ptr, ptr} %t13, ptr @sparrow__http__spans__active_exporter  ; assignment
  ret void
}


; ============================================================
; FUNCTION Recording
  ; [sparrow-http-spans.adb:23:4]
; ============================================================
define i8 @sparrow__http__spans__recording_s3439844926(ptr nonnull readonly nocapture dereferenceable(133) %p0) inlinehint nounwind uwtable {
entry:
  %trace_s12551 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-spans.adb:24:21]
  ; RETURN from Recording
  %t6 = getelementptr i8, ptr %trace_s12551, i64 64  ; field
  %t7 = load i8, ptr %t6  ; .Sampled
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check9
Landthen_check9:
  br i1 %t8, label %Landthen_right7, label %Landthen_done8
Landthen_right7:
  %t9 = load {ptr, ptr}, ptr @sparrow__http__spans__active_exporter
  %t10 = inttoptr i64 0 to ptr
  %t12 = extractvalue {ptr, ptr} %t9, 0
  %t11 = icmp ne ptr %t12, %t10
  %t13 = zext i1 %t11 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_merge10
Landthen_merge10:
  br label %Landthen_done8
Landthen_done8:
  %t15 = phi i1 [ false, %Landthen_check9 ], [ %t14, %Landthen_merge10 ]
  %t16 = zext i1 %t15 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t16
}


; ============================================================
; FUNCTION Sampled_By_Ratio
  ; [sparrow-http-spans.adb:26:4]
; ============================================================
define i8 @sparrow__http__spans__sampled_by_ratio_s3862502820({ptr, ptr} %p0) {
entry:
  %trace_id_s12552 = alloca {ptr, ptr}
  %value_s12553 = alloca i64
  %digit__component_s12554 = alloca ptr  ; the component this iteration names
  %t35 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %trace_id_s12552
  ; [sparrow-http-spans.adb:27:7]
  ; VAR Value : i64
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %value_s12553
  ; [sparrow-http-spans.adb:29:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load atomic volatile i64, ptr @sparrow__http__spans__threshold seq_cst, align 8
  %t8 = add i32 0, 0
  %t10 = zext i32 %t8 to i64
  %t9 = icmp eq i64 %t7, %t10
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Lorelse_check16
Lorelse_check16:
  br i1 %t12, label %Lorelse_done15, label %Lorelse_right14
Lorelse_right14:
  %t14 = load {ptr, ptr}, ptr %trace_id_s12552
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = add i32 0, 14
  %t28 = sext i32 %t26 to i64
  %t27 = icmp slt i64 %t25, %t28
  %t29 = zext i1 %t27 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_merge17
Lorelse_merge17:
  br label %Lorelse_done15
Lorelse_done15:
  %t31 = phi i1 [ true, %Lorelse_check16 ], [ %t30, %Lorelse_merge17 ]
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L18, label %L19  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L18:
  ; [sparrow-http-spans.adb:30:10]
  ; RETURN from Sampled_By_Ratio
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L19:
  br label %L13
  ; -- END IF
L13:
  ; [sparrow-http-spans.adb:32:7]
  ; FOR Digit OF  ... LOOP
  ; -- where the component Digit names lives
  ; -- the array, evaluated once
  ; apply Trace_Id (symbol)
  %t36 = load {ptr, ptr}, ptr %trace_id_s12552
  %a.data = extractvalue {ptr, ptr} %t36, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t44 = load {ptr, ptr}, ptr %trace_id_s12552
  %a.bounds.45 = extractvalue {ptr, ptr} %t44, 1
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = add i32 0, 13
  %t50 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.47, i32 %t48)
  %t51 = extractvalue {i32, i1} %t50, 0
  %t52 = extractvalue {i32, i1} %t50, 1
  br i1 %t52, label %L20, label %L21, !prof !0
L20:
  br label %L22
L22:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; arithmetic overflow
  unreachable
L21:
  %t55 = load {ptr, ptr}, ptr %trace_id_s12552
  %a.bounds.56 = extractvalue {ptr, ptr} %t55, 1
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = icmp slt i32 %t51, %a1.first.40
  %t60 = icmp sgt i32 %t51, %a1.last.42
  %t61 = or i1 %t59, %t60
  %t62 = icmp slt i32 %a1.last.58, %a1.first.40
  %t63 = or i1 %t61, %t62
  %t64 = icmp sgt i32 %a1.last.58, %a1.last.42
  %t65 = or i1 %t63, %t64
  %t66 = icmp sle i32 %t51, %a1.last.58
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L23, label %L24, !prof !0
L23:
  br label %L22  ; slice bound outside array
L24:
  %t68 = sub i32 %t51, %a1.first.40
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t68  ; &A (slice'FIRST)
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t51, ptr %a1.first.addr.71
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.58, ptr %a1.last.addr.72
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.75 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.76 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %t81 = sext i32 %a1.first.78 to i64
  %t82 = sext i32 %a1.last.80 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %Digit.last = sub i64 %t86, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Digit.none = icmp sle i64 %t86, 0
  br i1 %Digit.none, label %L28, label %L25, !prof !5  ; -> loop.exit / loop.init
L25:
  store i64 0, ptr %t35
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L26
L26:
  %t91 = load i64, ptr %t35
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.75, i64 %t91  ; &A (I)
  store ptr %a.elt.addr, ptr %digit__component_s12554  ; the component this iteration names
  ; [sparrow-http-spans.adb:33:10]
  ; ASSIGN Value :=
  %t93 = load i64, ptr %value_s12553
  %t94 = add i32 0, 16
  %t96 = sext i32 %t94 to i64
  %t97 = mul i64 %t93, %t96
  ; [sparrow-http-spans.adb:33:33]
  ; CASE expression
  ; -- evaluate selecting expression
  %t99 = load ptr, ptr %digit__component_s12554  ; renamed address
  %t98 = load i8, ptr %t99
  ; -- dispatch 4 alternative(s): 22 switch entry(s), 0 range compare(s)
  switch i8 %t98, label %L33 [ i8 48, label %L30 i8 49, label %L30 i8 50, label %L30 i8 51, label %L30 i8 52, label %L30 i8 53, label %L30 i8 54, label %L30 i8 55, label %L30 i8 56, label %L30 i8 57, label %L30 i8 97, label %L31 i8 98, label %L31 i8 99, label %L31 i8 100, label %L31 i8 101, label %L31 i8 102, label %L31 i8 65, label %L32 i8 66, label %L32 i8 67, label %L32 i8 68, label %L32 i8 69, label %L32 i8 70, label %L32 ]
  ; -- CASE expression alternatives
L30:
  %t102 = load ptr, ptr %digit__component_s12554  ; renamed address
  %t101 = load i8, ptr %t102
  %t103 = zext i8 %t101 to i32
  %t105 = add i8 0, 48
  %t106 = zext i8 %t105 to i32
  %t108 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t103, i32 %t106)
  %t109 = extractvalue {i32, i1} %t108, 0
  %t110 = extractvalue {i32, i1} %t108, 1
  br i1 %t110, label %L34, label %L35, !prof !0
L34:
  br label %L22  ; arithmetic overflow
L35:
  br label %L36
L36:
  br label %L29
L31:
  %t113 = load ptr, ptr %digit__component_s12554  ; renamed address
  %t112 = load i8, ptr %t113
  %t114 = zext i8 %t112 to i32
  %t116 = add i8 0, 97
  %t117 = zext i8 %t116 to i32
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t114, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L37, label %L38, !prof !0
L37:
  br label %L22  ; arithmetic overflow
L38:
  %t122 = add i32 0, 10
  %t124 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t120, i32 %t122)
  %t125 = extractvalue {i32, i1} %t124, 0
  %t126 = extractvalue {i32, i1} %t124, 1
  br i1 %t126, label %L39, label %L40, !prof !0
L39:
  br label %L22  ; arithmetic overflow
L40:
  br label %L41
L41:
  br label %L29
L32:
  %t129 = load ptr, ptr %digit__component_s12554  ; renamed address
  %t128 = load i8, ptr %t129
  %t130 = zext i8 %t128 to i32
  %t132 = add i8 0, 65
  %t133 = zext i8 %t132 to i32
  %t135 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t130, i32 %t133)
  %t136 = extractvalue {i32, i1} %t135, 0
  %t137 = extractvalue {i32, i1} %t135, 1
  br i1 %t137, label %L42, label %L43, !prof !0
L42:
  br label %L22  ; arithmetic overflow
L43:
  %t138 = add i32 0, 10
  %t140 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t136, i32 %t138)
  %t141 = extractvalue {i32, i1} %t140, 0
  %t142 = extractvalue {i32, i1} %t140, 1
  br i1 %t142, label %L44, label %L45, !prof !0
L44:
  br label %L22  ; arithmetic overflow
L45:
  br label %L46
L46:
  br label %L29
L33:
  %t143 = add i32 0, 0
  br label %L47
L47:
  br label %L29
L29:
  %t144 = phi i32 [ %t109, %L36 ], [ %t125, %L41 ], [ %t141, %L46 ], [ %t143, %L47 ]
  %t146 = sext i32 %t144 to i64
  %t147 = add i64 %t97, %t146
  store i64 %t147, ptr %value_s12553  ; assignment
  br label %L27
L27:
  %t149 = icmp eq i64 %t91, %Digit.last
  br i1 %t149, label %L28, label %L48  ; -> loop.exit / loop.inc
L48:
  %t150 = add nsw i64 %t91, 1
  store i64 %t150, ptr %t35
  br label %L26
L28:
  ; [sparrow-http-spans.adb:39:7]
  ; RETURN from Sampled_By_Ratio
  %t151 = load i64, ptr %value_s12553
  %t152 = load atomic volatile i64, ptr @sparrow__http__spans__threshold seq_cst, align 8
  %t153 = icmp ult i64 %t151, %t152
  %t154 = zext i1 %t153 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t154
}


; ============================================================
; PROCEDURE Finish
  ; [sparrow-http-spans.adb:42:4]
; ============================================================
define void @sparrow__http__spans__finish_s3734746384(ptr nonnull readonly dereferenceable(768) %p0) {
entry:
  %export_s12557 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L50, label %L49, !prof !1  ; stack extent probe
L49:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L50
L50:
  %item_s12556 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-spans.adb:43:7]
  ; CONST Export : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__http__spans__active_exporter
  store {ptr, ptr} %t5, ptr %export_s12557
  ; [sparrow-http-spans.adb:45:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %export_s12557
  %t7 = inttoptr i64 0 to ptr
  %t9 = extractvalue {ptr, ptr} %t6, 0
  %t8 = icmp ne ptr %t9, %t7
  %t10 = zext i1 %t8 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check54
Landthen_check54:
  br i1 %t11, label %Landthen_right52, label %Landthen_done53
Landthen_right52:
  %t13 = getelementptr i8, ptr %item_s12556, i64 0  ; field
  %t14 = getelementptr i8, ptr %t13, i64 64  ; field
  %t15 = load i8, ptr %t14  ; .Sampled
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_merge55
Landthen_merge55:
  br label %Landthen_done53
Landthen_done53:
  %t17 = phi i1 [ false, %Landthen_check54 ], [ %t16, %Landthen_merge55 ]
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L56, label %L57  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L56:
  ; [sparrow-http-spans.adb:46:10]
  ; apply Export (symbol)
  %t20 = load {ptr, ptr}, ptr %export_s12557
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %t23 = icmp eq ptr %a.data, null
  br i1 %t23, label %L58, label %L59, !prof !0
L58:
  br label %L60
L60:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; access check (null dereference)
  unreachable
L59:
  call void %a.data(ptr %a.bounds, ptr %item_s12556)
  br label %L51
L57:
  br label %L51
  ; -- END IF
L51:
  ret void
}


; ============================================================
; PROCEDURE Put
  ; [sparrow-http-spans.adb:50:4]
; ============================================================
define void @sparrow__http__spans__put_s4114229120(ptr nonnull noalias nocapture %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, {ptr, ptr} %p2) {
entry:
  %text_s12560 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t62 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %into_s12558 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %length_s12559 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %text_s12560
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-spans.adb:51:7]
  ; ASSIGN Length :=
  %t9 = load {ptr, ptr}, ptr %text_s12560
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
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
  %t22 = load {ptr, ptr}, ptr %into_s12558
  %a.bounds.23 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first.25 = load i32, ptr %a1.first.addr.24
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = sext i32 %a1.first.25 to i64
  %t29 = sext i32 %a1.last.27 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = trunc i64 %t20 to i32
  %t35 = trunc i64 %t33 to i32
  %t36 = icmp slt i32 %t34, %t35
  %t7 = select i1 %t36, i32 %t34, i32 %t35  ; 'MIN
  %t40 = icmp sge i32 %t7, 0
  %t41 = icmp sle i32 %t7, 2147483647
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L64, label %L63, !prof !1
L63:
  br label %L65
L65:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t43)  ; bound check
  unreachable
L64:
  store i32 %t7, ptr %length_s12559  ; assignment
  ; [sparrow-http-spans.adb:52:7]
  ; ASSIGN Into :=
  %t44 = load {ptr, ptr}, ptr %into_s12558
  %a.bounds.45 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = sext i32 %a1.first.47 to i64
  %t51 = sext i32 %a1.last.49 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = mul i64 %t55, 1
  %t57 = icmp slt i64 %t56, 0
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = icmp ugt i64 %t58, 2147483647
  br i1 %t59, label %L66, label %L67, !prof !0
L66:
  br label %L68
L68:
  %t60 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t60)  ; aggregate size exceeds INTEGER range
  unreachable
L67:
  %t61 = call ptr @__ada_sec_stack_alloc(i64 %t58)  ; an actual too large to trust to the stack
  %t63 = icmp sgt i32 %a1.first.47, %a1.last.49
  br i1 %t63, label %L72, label %L69, !prof !5  ; -> loop.exit / loop.init
L69:
  store i32 %a1.first.47, ptr %t62
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L70
L70:
  %t65 = load i32, ptr %t62
  %t66 = sub i32 %t65, %a1.first.47
  %t67 = add i8 0, 32
  %t70 = zext i8 %t67 to i32
  %t71 = icmp sge i32 %t70, 0
  %t72 = icmp sle i32 %t70, 255
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L74, label %L73, !prof !1
L73:
  br label %L65  ; bound check
L74:
  %t74 = getelementptr i8, ptr %t61, i32 %t66
  store i8 %t67, ptr %t74
  br label %L71
L71:
  %t75 = icmp eq i32 %t65, %a1.last.49
  br i1 %t75, label %L72, label %L75  ; -> loop.exit / loop.inc
L75:
  %t76 = add nsw i32 %t65, 1
  store i32 %t76, ptr %t62
  br label %L70
L72:
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.47, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.49, ptr %a1.last.addr.79
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = sext i32 %a1.first.85 to i64
  %t89 = sext i32 %a1.last.87 to i64
  %t90 = sub i64 %t89, %t88
  %t91 = add i64 %t90, 1
  %t92 = icmp sgt i64 %t88, %t89
  %t93 = select i1 %t92, i64 0, i64 %t91
  %t94 = icmp slt i64 %t93, 0
  %t95 = select i1 %t94, i64 0, i64 %t93
  %a.bounds.96 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = sext i32 %a1.first.98 to i64
  %t102 = sext i32 %a1.last.100 to i64
  %t103 = sub i64 %t102, %t101
  %t104 = add i64 %t103, 1
  %t105 = icmp sgt i64 %t101, %t102
  %t106 = select i1 %t105, i64 0, i64 %t104
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.108 = load i32, ptr %a1.first.addr.107
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = sext i32 %a1.first.108 to i64
  %t112 = sext i32 %a1.last.110 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = sext i32 %a1.first.118 to i64
  %t122 = sext i32 %a1.last.120 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t131 = sext i32 %a1.first.128 to i64
  %t132 = sext i32 %a1.last.130 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = icmp ne i64 %t116, 0
  %t138 = icmp ne i64 %t136, 0
  %t139 = or i1 %t137, %t138
  %t140 = icmp ne i64 %t106, %t126
  %t141 = and i1 %t140, %t139
  br i1 %t141, label %L76, label %L77, !prof !0
L76:
  br label %L65  ; length check failed
L77:
  %a.data.142 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.142, i64 %t95, i1 false)
  ; [sparrow-http-spans.adb:53:7]
  ; ASSIGN indexed/slice :=
  %t143 = load {ptr, ptr}, ptr %into_s12558
  %a.data.144 = extractvalue {ptr, ptr} %t143, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %t143, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t151 = load {ptr, ptr}, ptr %into_s12558
  %a.bounds.152 = extractvalue {ptr, ptr} %t151, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %t156 = load {ptr, ptr}, ptr %into_s12558
  %a.bounds.157 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %t160 = load i32, ptr %length_s12559, !range !7
  %t162 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.159, i32 %t160)
  %t163 = extractvalue {i32, i1} %t162, 0
  %t164 = extractvalue {i32, i1} %t162, 1
  br i1 %t164, label %L78, label %L79, !prof !0
L78:
  br label %L65  ; arithmetic overflow
L79:
  %t165 = add i32 0, 1
  %t167 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t163, i32 %t165)
  %t168 = extractvalue {i32, i1} %t167, 0
  %t169 = extractvalue {i32, i1} %t167, 1
  br i1 %t169, label %L80, label %L81, !prof !0
L80:
  br label %L65  ; arithmetic overflow
L81:
  %t170 = sext i32 %a1.first.154 to i64
  %t171 = sext i32 %t168 to i64
  %t172 = sext i32 %a1.first.147 to i64
  %t173 = sext i32 %a1.last.149 to i64
  %t174 = icmp slt i64 %t170, %t172
  %t175 = icmp sgt i64 %t170, %t173
  %t176 = or i1 %t174, %t175
  %t177 = icmp slt i64 %t171, %t172
  %t178 = or i1 %t176, %t177
  %t179 = icmp sgt i64 %t171, %t173
  %t180 = or i1 %t178, %t179
  %t181 = icmp sle i64 %t170, %t171
  %t182 = and i1 %t180, %t181
  br i1 %t182, label %L82, label %L83, !prof !0
L82:
  br label %L65  ; slice bound outside array
L83:
  %t183 = sub i64 %t170, %t172  ; slice start - array low
  %t184 = sext i64 %t170 to i128
  %t185 = sext i64 %t171 to i128
  %t186 = sub i128 %t185, %t184
  %t187 = add i128 %t186, 1
  %t188 = icmp sgt i128 %t184, %t185
  %t189 = select i1 %t188, i128 0, i128 %t187
  %t190 = trunc i128 %t189 to i64
  %t191 = load {ptr, ptr}, ptr %text_s12560
  %a.data.192 = extractvalue {ptr, ptr} %t191, 0
  %a.bounds.193 = extractvalue {ptr, ptr} %t191, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t199 = load {ptr, ptr}, ptr %text_s12560
  %a.bounds.200 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %t204 = load {ptr, ptr}, ptr %text_s12560
  %a.bounds.205 = extractvalue {ptr, ptr} %t204, 1
  %a1.first.addr.206 = getelementptr inbounds i32, ptr %a.bounds.205, i32 0
  %a1.first.207 = load i32, ptr %a1.first.addr.206
  %t208 = load i32, ptr %length_s12559, !range !7
  %t210 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.207, i32 %t208)
  %t211 = extractvalue {i32, i1} %t210, 0
  %t212 = extractvalue {i32, i1} %t210, 1
  br i1 %t212, label %L84, label %L85, !prof !0
L84:
  br label %L65  ; arithmetic overflow
L85:
  %t213 = add i32 0, 1
  %t215 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t211, i32 %t213)
  %t216 = extractvalue {i32, i1} %t215, 0
  %t217 = extractvalue {i32, i1} %t215, 1
  br i1 %t217, label %L86, label %L87, !prof !0
L86:
  br label %L65  ; arithmetic overflow
L87:
  %t218 = sext i32 %a1.first.202 to i64
  %t219 = sext i32 %t216 to i64
  %t220 = sext i32 %a1.first.195 to i64
  %t221 = sext i32 %a1.last.197 to i64
  %t222 = icmp slt i64 %t218, %t220
  %t223 = icmp sgt i64 %t218, %t221
  %t224 = or i1 %t222, %t223
  %t225 = icmp slt i64 %t219, %t220
  %t226 = or i1 %t224, %t225
  %t227 = icmp sgt i64 %t219, %t221
  %t228 = or i1 %t226, %t227
  %t229 = icmp sle i64 %t218, %t219
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L88, label %L89, !prof !0
L88:
  br label %L65  ; slice bound outside array
L89:
  %t231 = sub i64 %t218, %t220  ; slice start - array low
  %t232 = sext i64 %t218 to i128
  %t233 = sext i64 %t219 to i128
  %t234 = sub i128 %t233, %t232
  %t235 = add i128 %t234, 1
  %t236 = icmp sgt i128 %t232, %t233
  %t237 = select i1 %t236, i128 0, i128 %t235
  %t238 = trunc i128 %t237 to i64
  %t239 = icmp ne i64 %t238, %t190
  br i1 %t239, label %L90, label %L91, !prof !0
L90:
  br label %L65  ; length check failed
L91:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data.144, i64 %t183  ; &A (component)
  %a.elt.addr.241 = getelementptr inbounds [1 x i8], ptr %a.data.192, i64 %t231  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.241, i64 %t190, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Start
  ; [sparrow-http-spans.adb:58:4]
; ============================================================
define void @sparrow__http__spans__start_s2430184330(i32 %__BIPalloc, ptr %__BIPaccess, ptr nonnull readonly nocapture dereferenceable(159) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %name_s12562 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.7 = alloca { ptr, i64, i64 }
  %t9 = alloca i32  ; finalization cursor
  %t11 = alloca ptr
  %t30 = alloca [200 x i8]  ; array aggregate
  %t58 = alloca [200 x i8]  ; array aggregate
  %t76 = alloca [200 x i8]  ; array aggregate
  %t105 = alloca [32 x i8]  ; array aggregate
  %t113 = alloca [16 x i8]  ; array aggregate
  %t121 = alloca [16 x i8]  ; array aggregate
  %t131 = alloca [64 x i8]  ; array aggregate
  %ss.mark.172 = alloca { ptr, i64, i64 }
  %bytes_s12564 = alloca [8 x i8], align 4
  %t177 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t216 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t220 = alloca i32  ; copy-in/copy-out temp
  %t237 = alloca ptr
  %t250 = alloca ptr
  %t260 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L93, label %L92, !prof !1  ; stack extent probe
L92:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L93
L93:
  %context_s12561 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12562
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-spans.adb:60:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.8 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.8, ptr %ss.mark.7
  store i32 0, ptr %t9
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L94
L96:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L95
L94:
  ; [sparrow-http-spans.adb:60:14]
  ; VAR Result : ptr
  %result_s12563 = getelementptr i8, ptr %__BIPaccess, i64 0  ; the return object, built where the caller wants the result
  %t13 = getelementptr i8, ptr %result_s12563, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 932, i1 false)  ; cleared before initialisation
  %t14 = getelementptr i8, ptr %result_s12563, i64 0
  %t16 = getelementptr i8, ptr %t14, i64 931  ; Records default
  store i8 0, ptr %t16
  %t17 = getelementptr i8, ptr %t14, i64 4  ; Within
  %t19 = getelementptr i8, ptr %t17, i64 0  ; Worker default
  store i16 0, ptr %t19
  %t20 = add i32 0, 0
  %t21 = getelementptr i8, ptr %t17, i64 2  ; Now default
  %t22 = sext i32 %t20 to i64
  store i64 %t22, ptr %t21
  %t24 = getelementptr i8, ptr %t17, i64 10  ; Connection default
  call void @llvm.memcpy.p0.p0.i64(ptr %t24, ptr @sparrow__http__no_connection, i64 16, i1 false)  ; Connection default memcpy
  %t26 = getelementptr i8, ptr %t17, i64 26  ; Trace default
  call void @llvm.memcpy.p0.p0.i64(ptr %t26, ptr @sparrow__http__no_trace, i64 133, i1 false)  ; Trace default memcpy
  %t27 = getelementptr i8, ptr %t14, i64 163  ; Item
  %t29 = getelementptr i8, ptr %t27, i64 133  ; Kind default
  store i8 1, ptr %t29
  call void @llvm.memset.p0.i64(ptr %t30, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t33 = icmp ne i32 1, 1
  br i1 %t33, label %L98, label %L99, !prof !0
L98:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  %t35 = inttoptr i64 %t34 to ptr
  store ptr %t35, ptr @__current_exception  ; record component array default does not slide
  %t36 = load ptr, ptr @__pending_detail
  store ptr %t36, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L99:
  %t37 = getelementptr i8, ptr %t27, i64 134  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t37, ptr %t30, i64 200, i1 false)  ; Name default memcpy
  %t38 = add i32 0, 0
  %t41 = icmp sge i32 %t38, 0
  %t42 = icmp sle i32 %t38, 200
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L101, label %L100, !prof !1
L100:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; bound check
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L101:
  %t47 = getelementptr i8, ptr %t27, i64 334  ; Name_Length default
  store i32 %t38, ptr %t47
  %t48 = add i32 0, 0
  %t49 = getelementptr i8, ptr %t27, i64 338  ; Started default
  %t50 = sext i32 %t48 to i64
  store i64 %t50, ptr %t49
  %t51 = add i32 0, 0
  %t52 = getelementptr i8, ptr %t27, i64 346  ; Ended default
  %t53 = sext i32 %t51 to i64
  store i64 %t53, ptr %t52
  %t55 = getelementptr i8, ptr %t27, i64 354  ; Failed default
  store i8 0, ptr %t55
  %t57 = getelementptr i8, ptr %t27, i64 355  ; Verb default
  store i8 0, ptr %t57
  call void @llvm.memset.p0.i64(ptr %t58, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t61 = icmp ne i32 1, 1
  br i1 %t61, label %L102, label %L103, !prof !0
L102:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  %t63 = inttoptr i64 %t62 to ptr
  store ptr %t63, ptr @__current_exception  ; record component array default does not slide
  %t64 = load ptr, ptr @__pending_detail
  store ptr %t64, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L103:
  %t65 = getelementptr i8, ptr %t27, i64 356  ; Route default
  call void @llvm.memcpy.p0.p0.i64(ptr %t65, ptr %t58, i64 200, i1 false)  ; Route default memcpy
  %t66 = add i32 0, 0
  %t69 = icmp sge i32 %t66, 0
  %t70 = icmp sle i32 %t66, 200
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L105, label %L104, !prof !1
L104:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  %t73 = inttoptr i64 %t72 to ptr
  store ptr %t73, ptr @__current_exception  ; bound check
  %t74 = load ptr, ptr @__pending_detail
  store ptr %t74, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L105:
  %t75 = getelementptr i8, ptr %t27, i64 556  ; Route_Length default
  store i32 %t66, ptr %t75
  call void @llvm.memset.p0.i64(ptr %t76, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t79 = icmp ne i32 1, 1
  br i1 %t79, label %L106, label %L107, !prof !0
L106:
  %t80 = ptrtoint ptr @__exc.constraint_error to i64
  %t81 = inttoptr i64 %t80 to ptr
  store ptr %t81, ptr @__current_exception  ; record component array default does not slide
  %t82 = load ptr, ptr @__pending_detail
  store ptr %t82, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L107:
  %t83 = getelementptr i8, ptr %t27, i64 560  ; Path default
  call void @llvm.memcpy.p0.p0.i64(ptr %t83, ptr %t76, i64 200, i1 false)  ; Path default memcpy
  %t84 = add i32 0, 0
  %t87 = icmp sge i32 %t84, 0
  %t88 = icmp sle i32 %t84, 200
  %t89 = and i1 %t87, %t88
  br i1 %t89, label %L109, label %L108, !prof !1
L108:
  %t90 = ptrtoint ptr @__exc.constraint_error to i64
  %t91 = inttoptr i64 %t90 to ptr
  store ptr %t91, ptr @__current_exception  ; bound check
  %t92 = load ptr, ptr @__pending_detail
  store ptr %t92, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L109:
  %t93 = getelementptr i8, ptr %t27, i64 760  ; Path_Length default
  store i32 %t84, ptr %t93
  %t94 = add i32 0, 0
  %t97 = icmp sge i32 %t94, 0
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L111, label %L110, !prof !1
L110:
  %t100 = ptrtoint ptr @__exc.constraint_error to i64
  %t101 = inttoptr i64 %t100 to ptr
  store ptr %t101, ptr @__current_exception  ; bound check
  %t102 = load ptr, ptr @__pending_detail
  store ptr %t102, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L111:
  %t103 = getelementptr i8, ptr %t27, i64 764  ; Status default
  store i32 %t94, ptr %t103
  %t104 = getelementptr i8, ptr %t27, i64 0  ; Trace
  call void @llvm.memset.p0.i64(ptr %t105, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t108 = icmp ne i32 1, 1
  br i1 %t108, label %L112, label %L113, !prof !0
L112:
  %t109 = ptrtoint ptr @__exc.constraint_error to i64
  %t110 = inttoptr i64 %t109 to ptr
  store ptr %t110, ptr @__current_exception  ; record component array default does not slide
  %t111 = load ptr, ptr @__pending_detail
  store ptr %t111, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L113:
  %t112 = getelementptr i8, ptr %t104, i64 0  ; Trace_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %t105, i64 32, i1 false)  ; Trace_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t113, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t116 = icmp ne i32 1, 1
  br i1 %t116, label %L114, label %L115, !prof !0
L114:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; record component array default does not slide
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L115:
  %t120 = getelementptr i8, ptr %t104, i64 32  ; Span_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t120, ptr %t113, i64 16, i1 false)  ; Span_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t121, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t124 = icmp ne i32 1, 1
  br i1 %t124, label %L116, label %L117, !prof !0
L116:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; record component array default does not slide
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L117:
  %t128 = getelementptr i8, ptr %t104, i64 48  ; Parent_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t128, ptr %t121, i64 16, i1 false)  ; Parent_Id default memcpy
  %t130 = getelementptr i8, ptr %t104, i64 64  ; Sampled default
  store i8 0, ptr %t130
  call void @llvm.memset.p0.i64(ptr %t131, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t134 = icmp ne i32 1, 1
  br i1 %t134, label %L118, label %L119, !prof !0
L118:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; record component array default does not slide
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L119:
  %t138 = getelementptr i8, ptr %t104, i64 65  ; Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t138, ptr %t131, i64 64, i1 false)  ; Id default memcpy
  %t139 = add i32 0, 0
  %t142 = icmp sge i32 %t139, 0
  %t143 = icmp sle i32 %t139, 64
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L121, label %L120, !prof !1
L120:
  %t145 = ptrtoint ptr @__exc.constraint_error to i64
  %t146 = inttoptr i64 %t145 to ptr
  store ptr %t146, ptr @__current_exception  ; bound check
  %t147 = load ptr, ptr @__pending_detail
  store ptr %t147, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L121:
  %t148 = getelementptr i8, ptr %t104, i64 129  ; Id_Length default
  store i32 %t139, ptr %t148
  invoke void @sparrow__http__spans__span.initialize(ptr %result_s12563)
          to label %L122 unwind label %L97
L122:
  store i32 1, ptr %t9
  ; [sparrow-http-spans.adb:61:10]
  ; ASSIGN .Within :=
  %t165 = getelementptr i8, ptr %result_s12563, i64 4  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t165, ptr %context_s12561, i64 159, i1 false)
  ; [sparrow-http-spans.adb:62:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Recording (function)
  %t169 = getelementptr i8, ptr %context_s12561, i64 26  ; field
  %t170 = call i8 @sparrow__http__spans__recording_s3439844926(ptr %t169)
  %t171 = icmp ne i8 %t170, 0
  br i1 %t171, label %L124, label %L125  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L124:
  ; [sparrow-http-spans.adb:63:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.173 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.173, ptr %ss.mark.172
  ; [sparrow-http-spans.adb:64:16]
  ; VAR Bytes : ptr
  ; [sparrow-http-spans.adb:66:16]
  ; CALL Fill
  ; apply Fill (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %bytes_s12564, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  store {ptr, ptr} %fat, ptr %t177
  invoke void @sparrow__crypto__random__fill_s2428157781(ptr %t177)
          to label %L126 unwind label %L97
L126:
  ; [sparrow-http-spans.adb:67:16]
  ; ASSIGN .Parent_Id :=
  %t179 = getelementptr i8, ptr %result_s12563, i64 4  ; field
  %t180 = getelementptr i8, ptr %t179, i64 26  ; field
  %t181 = getelementptr i8, ptr %t180, i64 48  ; field
  %t183 = getelementptr i8, ptr %context_s12561, i64 26  ; field
  %t184 = getelementptr i8, ptr %t183, i64 32  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t181, ptr %t184, i64 16, i1 false)
  ; [sparrow-http-spans.adb:68:16]
  ; ASSIGN .Span_Id :=
  %t187 = getelementptr i8, ptr %result_s12563, i64 4  ; field
  %t188 = getelementptr i8, ptr %t187, i64 26  ; field
  %t189 = getelementptr i8, ptr %t188, i64 32  ; field
  ; apply To_Hex (function)
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %bytes_s12564, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd2, 1
  %t193 = invoke {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr} %fat.192)
          to label %L127 unwind label %L97
L127:
  %a.data = extractvalue {ptr, ptr} %t193, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t189, ptr %a.data, i64 16, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.172
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-http-spans.adb:70:13]
  ; ASSIGN .Records :=
  %t198 = getelementptr i8, ptr %result_s12563, i64 931  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t198  ; assignment
  ; [sparrow-http-spans.adb:71:13]
  ; ASSIGN .Trace :=
  %t201 = getelementptr i8, ptr %result_s12563, i64 163  ; field
  %t202 = getelementptr i8, ptr %t201, i64 0  ; field
  %t204 = getelementptr i8, ptr %result_s12563, i64 4  ; field
  %t205 = getelementptr i8, ptr %t204, i64 26  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t202, ptr %t205, i64 133, i1 false)
  ; [sparrow-http-spans.adb:72:13]
  ; ASSIGN .Kind :=
  %t208 = getelementptr i8, ptr %result_s12563, i64 163  ; field
  %t209 = getelementptr i8, ptr %t208, i64 133  ; field
  ; bound check omitted: the operands confine the value to Span_Kind
  store i8 1, ptr %t209  ; assignment
  ; [sparrow-http-spans.adb:73:13]
  ; CALL Put
  ; apply Put (procedure)
  %t212 = getelementptr i8, ptr %result_s12563, i64 163  ; field
  %t213 = getelementptr i8, ptr %t212, i64 134  ; field
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd3, 1
  store {ptr, ptr} %fat.215, ptr %t216
  %t218 = getelementptr i8, ptr %result_s12563, i64 163  ; field
  %t219 = getelementptr i8, ptr %t218, i64 334  ; field
  %t221 = load i32, ptr %t219
  store i32 %t221, ptr %t220  ; copy-in
  %t222 = load {ptr, ptr}, ptr %name_s12562
  invoke void @sparrow__http__spans__put_s4114229120(ptr %t216, ptr %t220, {ptr, ptr} %t222)
          to label %L128 unwind label %L97
L128:
  %t223 = load i32, ptr %t220  ; copy-out
  %t226 = icmp sge i32 %t223, 0
  %t227 = icmp sle i32 %t223, 200
  %t228 = and i1 %t226, %t227
  br i1 %t228, label %L130, label %L129, !prof !1
L129:
  %t229 = ptrtoint ptr @__exc.constraint_error to i64
  %t230 = inttoptr i64 %t229 to ptr
  store ptr %t230, ptr @__current_exception  ; bound check
  %t231 = load ptr, ptr @__pending_detail
  store ptr %t231, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L130:
  store i32 %t223, ptr %t219  ; OUT param copy-back
  ; [sparrow-http-spans.adb:74:13]
  ; ASSIGN .Started :=
  %t233 = getelementptr i8, ptr %result_s12563, i64 163  ; field
  %t234 = getelementptr i8, ptr %t233, i64 338  ; field
  %t235 = invoke i64 @sparrow__http__spans__now_s2894663203()
          to label %L131 unwind label %L97
L131:
  ; bound check omitted: the operands confine the value to Unix_Nanoseconds
  store i64 %t235, ptr %t234  ; assignment
  br label %L123
L125:
  br label %L123
  ; -- END IF
L123:
  ; [sparrow-http-spans.adb:60:7]
  ; RETURN from Start (BIP)
  %t236 = call ptr @__ada_master_current()
  store ptr %t236, ptr %t237
  br label %L132
L134:
  %t238 = load ptr, ptr %t237
  call void @__ada_master_unwind(ptr %t238)
  br label %L133
L132:
  br label %L136
L136:
  %t239 = load i32, ptr %t9
  switch i32 %t239, label %L137 [ i32 1, label %L138 ]
L138:
  store i32 0, ptr %t9
  br label %L136
L133:
  store i8 1, ptr @__finalize_failed
  br label %L136
L137:
  %t240 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t241 = icmp ne i8 %t240, 0
  br i1 %t241, label %L139, label %L140, !prof !0
L139:
  %t242 = ptrtoint ptr @__exc.program_error to i64
  %t243 = inttoptr i64 %t242 to ptr
  store ptr %t243, ptr @__current_exception  ; a Finalize propagated an exception
  %t244 = load ptr, ptr @__pending_detail
  store ptr %t244, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L96
L140:
  %ss.mark.held.245 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.245)  ; leaving every secondary stack master
  ret void
L97:
  %t246 = landingpad { ptr, i32 }
          cleanup
  br label %L96
L95:
  %t247 = call i64 @__ada_current_exception()
  %t248 = load ptr, ptr @__reported_detail
  %t249 = call ptr @__ada_master_current()
  store ptr %t249, ptr %t250
  br label %L142
L144:
  %t251 = load ptr, ptr %t250
  call void @__ada_master_unwind(ptr %t251)
  br label %L143
L142:
  br label %L146
L146:
  %t252 = load i32, ptr %t9
  switch i32 %t252, label %L147 [ i32 1, label %L148 ]
L148:
  store i32 0, ptr %t9
  invoke void @sparrow__http__spans__span.finalize(ptr %result_s12563)
          to label %L149 unwind label %L145
L149:
  br label %L146
L145:
  %t255 = landingpad { ptr, i32 }
          cleanup
  br label %L144
L143:
  store i8 1, ptr @__finalize_failed
  br label %L146
L147:
  %t256 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t257 = icmp ne i8 %t256, 0
  br i1 %t257, label %L150, label %L151, !prof !0
L150:
  br label %L152
L152:
  %t258 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t258)  ; a Finalize propagated an exception
  unreachable
L151:
  store ptr %t248, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t247)  ; propagates after finalization
  unreachable
L141:
  %t259 = call ptr @__ada_master_current()
  store ptr %t259, ptr %t260
  br label %L153
L155:
  %t261 = load ptr, ptr %t260
  call void @__ada_master_unwind(ptr %t261)
  br label %L154
L153:
  br label %L157
L157:
  %t262 = load i32, ptr %t9
  switch i32 %t262, label %L158 [ i32 1, label %L159 ]
L159:
  store i32 0, ptr %t9
  invoke void @sparrow__http__spans__span.finalize(ptr %result_s12563)
          to label %L160 unwind label %L156
L160:
  br label %L157
L156:
  %t265 = landingpad { ptr, i32 }
          cleanup
  br label %L155
L154:
  store i8 1, ptr @__finalize_failed
  br label %L157
L158:
  %t266 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t267 = icmp ne i8 %t266, 0
  br i1 %t267, label %L161, label %L162, !prof !0
L161:
  br label %L152  ; a Finalize propagated an exception
L162:
  %ss.mark.held.268 = load { ptr, i64, i64 }, ptr %ss.mark.7
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.268)  ; secondary stack master left
  %ss.mark.held.269 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.269)  ; secondary stack master left
  br label %L152  ; missing return
}


; ============================================================
; FUNCTION Start
  ; [sparrow-http-spans.adb:79:4]
; ============================================================
define void @sparrow__http__spans__start_s3539067599(i32 %__BIPalloc, ptr %__BIPaccess, ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) inlinehint personality ptr @__ada_personality {
entry:
  %name_s12566 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L164, label %L163, !prof !1  ; stack extent probe
L163:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L164
L164:
  %request_s12565 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12566
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L165
L167:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L166
L165:
  ; [sparrow-http-spans.adb:80:13]
  ; RETURN from Start (BIP)
  %t11 = getelementptr i8, ptr %__BIPaccess, i64 0  ; the result, where the caller put it
  ; apply Start (function)
  ; apply Context (function)
  %t13 = invoke ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12565)
          to label %L169 unwind label %L168
L169:
  %t14 = load {ptr, ptr}, ptr %name_s12566
  invoke void @sparrow__http__spans__start_s2430184330(i32 1, ptr %t11, ptr %t13, {ptr, ptr} %t14)
          to label %L170 unwind label %L168
L170:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L168:
  %t17 = landingpad { ptr, i32 }
          cleanup
  br label %L167
L166:
  call void @__ada_reraise()
  unreachable
L171:
  %ss.mark.held.18 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.18)  ; secondary stack master left
  br label %L172
L172:
  %t19 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t19)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-http-spans.adb:82:4]
; ============================================================
define void @sparrow__http__spans__fail_s3272316229(ptr nonnull noalias nocapture dereferenceable(932) %p0) nounwind uwtable {
entry:
  %this_s12567 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-spans.adb:83:7]
  ; ASSIGN .Failed :=
  %t6 = getelementptr i8, ptr %this_s12567, i64 163  ; field
  %t7 = getelementptr i8, ptr %t6, i64 354  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t7  ; assignment
  ret void
}


; ============================================================
; FUNCTION Context
  ; [sparrow-http-spans.adb:86:4]
; ============================================================
define ptr @sparrow__http__spans__context_s4276835208(ptr nonnull readonly nocapture dereferenceable(932) %p0) inlinehint {
entry:
  %this_s12568 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-spans.adb:86:66]
  ; RETURN from Context
  %t5 = call ptr @__ada_sec_stack_alloc(i64 159)  ; the result, built where it is returned
  %t7 = getelementptr i8, ptr %this_s12568, i64 4  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t7, i64 159, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-http-spans.adb:88:4]
; ============================================================
define void @sparrow__http__spans__finalize_s3272316229(ptr nonnull noalias dereferenceable(932) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L178, label %L177, !prof !1  ; stack extent probe
L177:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L178
L178:
  %this_s12569 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-spans.adb:89:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12569, i64 931  ; field
  %t7 = load i8, ptr %t6  ; .Records
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L180, label %L181  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L180:
  ; [sparrow-http-spans.adb:90:10]
  ; ASSIGN .Records :=
  %t10 = getelementptr i8, ptr %this_s12569, i64 931  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t10  ; assignment
  ; [sparrow-http-spans.adb:91:10]
  ; ASSIGN .Ended :=
  %t13 = getelementptr i8, ptr %this_s12569, i64 163  ; field
  %t14 = getelementptr i8, ptr %t13, i64 346  ; field
  %t15 = call i64 @sparrow__http__spans__now_s2894663203()
  ; bound check omitted: the operands confine the value to Unix_Nanoseconds
  store i64 %t15, ptr %t14  ; assignment
  ; [sparrow-http-spans.adb:92:10]
  ; CALL Finish
  ; apply Finish (procedure)
  %t17 = getelementptr i8, ptr %this_s12569, i64 163  ; field
  call void @sparrow__http__spans__finish_s3734746384(ptr %t17)
  br label %L179
L181:
  br label %L179
  ; -- END IF
L179:
  ret void
}


; Package body elaboration
define void @sparrow__http__spans___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__spans__now_s2894663203.elab  ; Now body elaborated
  ; elaborate Active_Exporter
  %t5 = inttoptr i64 0 to ptr
  %t7 = icmp eq ptr %t5, null
  br i1 %t7, label %L185, label %L184
L184:
  %t8 = load {ptr, ptr}, ptr %t5
  br label %L186
L185:
  br label %L186
L186:
  %t6 = phi {ptr, ptr} [ %t8, %L184 ], [ zeroinitializer, %L185 ]
  store {ptr, ptr} %t6, ptr @sparrow__http__spans__active_exporter
  store i1 true, ptr @sparrow__http__spans__set_exporter_s2775160702.elab  ; Set_Exporter body elaborated
  store i1 true, ptr @sparrow__http__spans__recording_s3439844926.elab  ; Recording body elaborated
  store i1 true, ptr @sparrow__http__spans__sampled_by_ratio_s3862502820.elab  ; Sampled_By_Ratio body elaborated
  store i1 true, ptr @sparrow__http__spans__finish_s3734746384.elab  ; Finish body elaborated
  store i1 true, ptr @sparrow__http__spans__put_s4114229120.elab  ; Put body elaborated
  store i1 true, ptr @sparrow__http__spans__start_s2430184330.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__http__spans__start_s3539067599.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__http__spans__fail_s3272316229.elab  ; Fail body elaborated
  store i1 true, ptr @sparrow__http__spans__context_s4276835208.elab  ; Context body elaborated
  store i1 true, ptr @sparrow__http__spans__finalize_s3272316229.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__http__spans.elab  ; Spans body elaborated
  ret void
}


; String constants
@sparrow__http__spans.elab = linkonce_odr global i1 false
@sparrow__http__spans__now_s2894663203.elab = linkonce_odr global i1 false
@sparrow__http__spans__set_exporter_s2775160702.elab = linkonce_odr global i1 false
@sparrow__http__spans__recording_s3439844926.elab = linkonce_odr global i1 false
@sparrow__http__spans__start_s3539067599.elab = linkonce_odr global i1 false
@sparrow__http__spans__start_s2430184330.elab = linkonce_odr global i1 false
@sparrow__http__spans__fail_s3272316229.elab = linkonce_odr global i1 false
@sparrow__http__spans__context_s4276835208.elab = linkonce_odr global i1 false
@sparrow__http__spans__sampled_by_ratio_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__spans__finish_s3734746384.elab = linkonce_odr global i1 false
@sparrow__http__spans__put_s4114229120.elab = linkonce_odr global i1 false
@sparrow__http__spans__finalize_s3272316229.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 200]  ; static bounds for 1 dims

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
; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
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
  br i1 %stack.fits, label %L726, label %L725, !prof !1  ; stack extent probe
L725:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L726
L726:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L728, label %L727, !prof !1
L727:
  br label %L729
L729:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L728:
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
define linkonce_odr void @sparrow__http__spans__span.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__http__spans__span.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L736
L738:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L737
L736:
  invoke void @sparrow__http__spans__finalize_s3272316229(ptr %t1)
          to label %L740 unwind label %L739
L740:
  br label %L741
L739:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L738
L737:
  store i8 1, ptr @__finalize_failed
  br label %L741
L741:
  ret void
}

declare double @sparrow__floor_s2973613743(double)  ; SEPARATE-boundary callee
@sparrow__http__no_connection = external global [16 x i8]  ; SEPARATE-boundary data
@sparrow__http__no_trace = external global [133 x i8]  ; SEPARATE-boundary data
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i8 0, i8 3}
