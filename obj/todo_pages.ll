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
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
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
@__self_task = linkonce_odr thread_local(initialexec) global ptr null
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

define linkonce_odr void @__ada_rv_init(ptr %rv, ptr %task, i64 %entry_idx, ptr %params) nounwind {
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store ptr %task, ptr %tp
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %entry_idx, ptr %ip
  %pp = getelementptr i8, ptr %rv, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  store ptr %params, ptr %pp
  %cfp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  store i32 0, ptr %cfp
  %wpp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store i32 0, ptr %wpp
  %nxp = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %nxp
  %exp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 0, ptr %exp
  %emp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr null, ptr %emp
; a call starts on the server it names, may be withdrawn while it is
;   queued, and has no deadline until its caller gives it one
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 9223372036854775807, ptr %dlp
  %callerp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = call ptr @__ada_self()
  store ptr %caller, ptr %callerp
  %tkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 0, ptr %tkp
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store i8 1, ptr %canp
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store i8 0, ptr %rqp
  ret void
}

; a call joins its queue at the tail, in arrival order, under the lock
; of whatever owns the queue -- a task's, or a protected object's
define linkonce_odr void @__ada_queue_append(ptr %qhp, ptr %rv) {
entry:
  br label %walk
walk:
  %linkp = phi ptr [ %qhp, %entry ], [ %nxp, %adv ]
  %cur = load ptr, ptr %linkp
  %tail = icmp eq ptr %cur, null
  br i1 %tail, label %append, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  br label %walk
append:
  store atomic ptr %rv, ptr %linkp seq_cst, align 8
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

define linkonce_odr void @__ada_occurrence_capture(ptr %x) nounwind {
entry:
  %current = load ptr, ptr @__current_exception
  %identity = ptrtoint ptr %current to i64
  store i64 %identity, ptr %x, align 1
  %detail_at = getelementptr i8, ptr %x, i64 8
  %length_at = getelementptr i8, ptr %x, i64 16
  %text_at = getelementptr i8, ptr %x, i64 20
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %held, label %kept
kept:
  %detail_word = ptrtoint ptr %detail to i64
  store i64 %detail_word, ptr %detail_at, align 1
  store i32 0, ptr %length_at, align 1
  ret void
held:
  %length = call i64 @strlen(ptr %detail)
  call void @llvm.memcpy.p0.p0.i64(ptr %text_at, ptr %detail, i64 %length, i1 false)
  store i64 0, ptr %detail_at, align 1
  %length32 = trunc i64 %length to i32
  store i32 %length32, ptr %length_at, align 1
  ret void
}

define linkonce_odr void @__ada_reraise_occurrence(ptr %x) uwtable noinline cold {
entry:
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %none, label %live
none:
  ret void
live:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  store ptr %detail, ptr @__pending_detail
  br label %raise
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %length32 = load i32, ptr %length_at, align 1
  %length = sext i32 %length32 to i64
  %text_at = getelementptr i8, ptr %x, i64 20
  call void @__ada_pend_text(ptr %text_at, i64 %length)
  br label %raise
raise:
  tail call void @__ada_raise(i64 %id)
  ret void
}

define linkonce_odr ptr @__ada_message_export() nounwind {
entry:
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %copy, label %shared
shared:
  ret ptr %detail
copy:
  %length = call i64 @strlen(ptr %detail)
  %room = add i64 %length, 1
  %block = call ptr @malloc(i64 %room)
  %lost = icmp eq ptr %block, null
  br i1 %lost, label %none, label %fill
none:
  ret ptr null
fill:
  call void @llvm.memcpy.p0.p0.i64(ptr %block, ptr %detail, i64 %room, i1 false)
  %address = ptrtoint ptr %block to i64
  %marked = or i64 %address, 1
  %handle = inttoptr i64 %marked to ptr
  ret ptr %handle
}

define linkonce_odr void @__ada_message_import(ptr %handle) nounwind {
entry:
  %address = ptrtoint ptr %handle to i64
  %mark = and i64 %address, 1
  %copied = icmp ne i64 %mark, 0
  br i1 %copied, label %adopt, label %share
share:
  store ptr %handle, ptr @__pending_detail
  ret void
adopt:
  %cleared = and i64 %address, -2
  %block = inttoptr i64 %cleared to ptr
  %length = call i64 @strlen(ptr %block)
  call void @__ada_pend_text(ptr %block, i64 %length)
  call void @free(ptr %block)
  ret void
}

; an aborter reads the queue before the record, and this writes them
; the other way about, so a record it reads is one whose queue it has
; already read -- and a record is only ever dereferenced after the
; unlink below finds it still queued, which is to say still alive
define linkonce_odr void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 %protected) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %done, label %record
record:
  %prvp = getelementptr i8, ptr %self, i64 72  ; Task_Control_Block.PENDING_RENDEZVOUS
  %ptp = getelementptr i8, ptr %self, i64 136  ; Task_Control_Block.PENDING_TARGET
  %dropping = icmp eq ptr %rv, null
  br i1 %dropping, label %clear, label %fill
fill:
  %pkp = getelementptr i8, ptr %self, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %protected, ptr %pkp seq_cst, align 1
  store atomic ptr %task, ptr %ptp seq_cst, align 8
  store atomic ptr %rv, ptr %prvp seq_cst, align 8
  br label %done
clear:
  store atomic ptr null, ptr %prvp seq_cst, align 8
  store atomic ptr null, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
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

define linkonce_odr ptr @__ada_self() nounwind willreturn {
entry:
  %tcb = load ptr, ptr @__self_task
  ret ptr %tcb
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

define linkonce_odr void @__ada_unpassify(ptr %tcb) {
entry:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %notp = icmp eq i8 %p, 0
  br i1 %notp, label %done, label %wake
wake:
  store i8 0, ptr %pp  ; awake again
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %done, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  %op = getelementptr i8, ptr %mrec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %up
up:
  call void @__ada_unpassify(ptr %owner)
  br label %done
done:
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

define linkonce_odr i8 @__ada_queue_unlink(ptr %qhp, ptr %rv) {
entry:
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %prev = phi ptr [ null, %entry ], [ %cur, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %notfound, label %chk
chk:
  %ismatch = icmp eq ptr %cur, %rv
  br i1 %ismatch, label %remove, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
remove:
  %curnxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %curnx = load ptr, ptr %curnxp
  %ph = icmp eq ptr %prev, null
  br i1 %ph, label %rmhead, label %rmmid
rmhead:
  store atomic ptr %curnx, ptr %qhp monotonic, align 8
  br label %found
rmmid:
  %prevnxp = getelementptr i8, ptr %prev, i64 32  ; Rendezvous_Record.NEXT
  store ptr %curnx, ptr %prevnxp
  br label %found
found:
  ret i8 1
notfound:
  ret i8 0
}

define linkonce_odr i1 @__ada_caller_abandoned(ptr %self) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %no, label %ask
ask:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %ap = load i8, ptr %apf
  %ab = icmp ne i8 %ap, 0
  ret i1 %ab
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_task_dead(ptr %tcb) {
entry:
  %c = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cv = load i8, ptr %c
  %t = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  %tv = load i8, ptr %t
  %a = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %av = load i8, ptr %a
  %o1 = or i8 %cv, %tv
  %over = icmp ne i8 %o1, 0
  %abnormal = icmp eq i8 %av, 1
  %r = or i1 %over, %abnormal
  ret i1 %r
}

define linkonce_odr i8 @__ada_open_entry(ptr %self, i64 %entry_idx) {
entry:
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  %ol = load ptr, ptr %olp
  %noset = icmp eq ptr %ol, null
  br i1 %noset, label %none, label %init
init:
  %cnt = load i64, ptr %ol  ; the open-entry list counts itself first
  br label %wl
wl:
  %i = phi i64 [ 0, %init ], [ %i1, %adv ]
  %more = icmp slt i64 %i, %cnt
  br i1 %more, label %chk, label %none
chk:
  %i1 = add i64 %i, 1
  %ep = getelementptr i64, ptr %ol, i64 %i1
  %ev = load i64, ptr %ep
  %m = icmp eq i64 %ev, %entry_idx
  br i1 %m, label %found, label %adv
adv:
  br label %wl
found:
  ret i8 1
none:
  ret i8 0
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

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; RM 9.5.3: every queued caller of every entry of the object is
; completed with the identity given, in arrival order
define linkonce_odr void @__ada_prot_release(ptr %po, i64 %eid) {
entry:
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %loop
loop:
  %cur = load ptr, ptr %qp
  %done = icmp eq ptr %cur, null
  br i1 %done, label %out, label %rel
rel:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %qp
  %ep = getelementptr i8, ptr %cur, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %eid, ptr %ep
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %loop
out:
  ret void
}

; RM 9.5.3(13): the service loop closes a protected action.  It walks
; the queue in arrival order, runs the first call whose barrier is
; open, and starts again -- so a body that opens another barrier is
; served in the same action -- until no queued call has an open
; barrier.  The lock is held on entry and released before the return.
define linkonce_odr void @__ada_prot_service(ptr %po) {
  call void @__ada_prot_serve(ptr %po)
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; the pass itself, which leaves the lock held
define linkonce_odr void @__ada_prot_serve(ptr %po) {
entry:
  %err = alloca i64, align 8
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  %tp = getelementptr i8, ptr %po, i64 24  ; Protected_Header.ENTRY_TABLE
  %fp = getelementptr i8, ptr %po, i64 16  ; Protected_Header.PARENT_FRAME
  %table = load ptr, ptr %tp
  %frame = load ptr, ptr %fp
  %notable = icmp eq ptr %table, null
  br i1 %notable, label %release, label %restart
restart:
  store i64 0, ptr %err
  br label %walk
walk:
  %linkp = phi ptr [ %qp, %restart ], [ %nxp, %skip ]
  %cur = load ptr, ptr %linkp
  %end = icmp eq ptr %cur, null
  br i1 %end, label %release, label %test
test:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %idx = load i64, ptr %ip
  %slot = sdiv i64 %idx, 1000
  %bp = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 0
  %barrier = load ptr, ptr %bp
  %open = call i1 %barrier(ptr %frame, ptr %po, i64 %idx, ptr %err)
  %eid = load i64, ptr %err
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %barrier_raised, label %chosen
chosen:
  br i1 %open, label %serve, label %skip
skip:
  br label %walk
serve:
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %linkp
  %ep = getelementptr { ptr, ptr }, ptr %table, i64 %slot, i32 1
  %body = load ptr, ptr %ep
  %_ran = call ptr %body(ptr %frame, ptr %po, i64 %idx, ptr %cur)
; RM 9.5.4: a body that requeued its caller hands the record back, and
; the call is not complete -- it is queued again, under its new index
  %moved = icmp ne ptr %_ran, null
  br i1 %moved, label %restart, label %complete
complete:
  %cp = getelementptr i8, ptr %cur, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %cur, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  br label %restart
; RM 9.5.3(7): an exception in a barrier gives Program_Error to every
; caller queued on the object, the one that triggered this pass first
barrier_raised:
  %pe = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_prot_release(ptr %po, i64 %pe)
  br label %release
release:
  ret void
}

; one entry call for the plain, conditional and timed forms (RM 9.5.3,
; 9.7.2, 9.7.3): the deadline is 0, never, or the moment a timed call
; gives up.  The call is queued and the service pass the queueing
; starts serves it when its barrier is open -- on the caller's own
; thread, with no context switch at all.  What differs is what happens
; when that pass leaves it queued: the conditional form withdraws it
; at once, the timed form at the deadline, and the plain form waits.
; Withdrawal retakes the object's lock, so a body that is being run
; for this call has already stored the completion word by then and
; the call counts as accepted.  The result is 1 when the body ran and
; 0 when the call was withdrawn
define linkonce_odr i8 @__ada_prot_entry_call(ptr %po, i64 %idx, ptr %params, i64 %deadline) {
entry:
  %self = call ptr @__ada_self()
  %rv = alloca i8, i64 80, align 8
  call void @__ada_rv_init(ptr %rv, ptr %po, i64 %idx, ptr %params)
  %rtkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 1, ptr %rtkp
  %rdlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 %deadline, ptr %rdlp
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  %xp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %finalized, label %queue
finalized:
  call void @__ada_prot_unlock(ptr %po)
  %peid = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %peid)
  unreachable
queue:
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_prot_service(ptr %po)
  %state = load atomic i32, ptr %cp acquire, align 4
  %ran = icmp ne i32 %state, 0
  br i1 %ran, label %taken, label %pending
pending:
  %conditional = icmp eq i64 %deadline, 0
  br i1 %conditional, label %withdraw, label %wait
; RM 9.10: while it waits the call is pending on the object, so the
;   caller's aborter withdraws it and marks the record; an abort marked
;   before the slot was filled is answered by the recall below
wait:
  call void @__ada_register_pending(ptr %self, ptr %rv)
  %spurned = call i1 @__ada_caller_abandoned(ptr %self)
  br i1 %spurned, label %withdraw, label %park
park:
  %qbudget = call i32 @__ada_spin_budget()
  %expired = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 %qbudget, i64 %deadline)
  %late = icmp ne i32 %expired, 0
  br i1 %late, label %withdraw, label %taken
withdraw:
  %removed = call i8 @__ada_rv_withdraw(ptr %rv)
  %cancelled = icmp ne i8 %removed, 0
  br i1 %cancelled, label %withdrawn, label %served
; a call no longer on the object's queue was taken, or requeued to
;   another entry that has yet to complete it
served:
  %_sw = call i32 @__ada_wait_word(ptr %cp, i32 0, ptr %wp, i32 0, i64 9223372036854775807)
  br label %taken
withdrawn:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  ret i8 0
taken:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %po, i8 1)
  %outcome = load atomic i32, ptr %cp acquire, align 4
  %recalled = icmp eq i32 %outcome, 2
  br i1 %recalled, label %spurned_out, label %complete
spurned_out:
  ret i8 0
complete:
  %eid = load i64, ptr %xp
  %raised = icmp ne i64 %eid, 0
  br i1 %raised, label %reraise, label %out
reraise:
  %eid_mp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  %eid_m = load ptr, ptr %eid_mp
  call void @__ada_message_import(ptr %eid_m)
  call void @__ada_raise(i64 %eid)
  unreachable
out:
  ret i8 1
}

; RM 9.5.4: a requeue hands the call -- its record and its parameter
; block -- to another entry, and the caller goes on waiting on the
; record until that entry completes it.  A call requeued out of a
; protected action waits on the thread that ran it until the action's
; lock is released, so no other object is locked inside an action
@__requeued_to_protected = linkonce_odr thread_local(initialexec) global ptr null
@__requeued_to_tasks = linkonce_odr thread_local(initialexec) global ptr null

; the record names the server it is queued on and how that server
; locks its queue; whether the caller may still withdraw it is
; written with them
define linkonce_odr void @__ada_requeue_aim(ptr %rv, ptr %target, i64 %idx, i8 %kind, i8 %abort) nounwind {
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %idx, ptr %ip
  %np = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %np
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store atomic i8 %kind, ptr %kp seq_cst, align 1
  %cp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store atomic i8 %abort, ptr %cp seq_cst, align 1
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store atomic i8 1, ptr %rqp seq_cst, align 1
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store atomic ptr %target, ptr %tp seq_cst, align 8
  ret void
}

; the caller's aborter finds the call through the caller's pending
; target: the target is cleared first and written last, so a reader
; that sees it unchanged across the kind has a matching pair.  A call
; requeued without abort is no longer pending on anything an abort can
; withdraw it from
define linkonce_odr void @__ada_requeue_publish(ptr %rv, ptr %target, i8 %kind, i8 %abort) nounwind {
entry:
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %anonymous = icmp eq ptr %caller, null
  br i1 %anonymous, label %done, label %clear
clear:
  %ptp = getelementptr i8, ptr %caller, i64 136  ; Task_Control_Block.PENDING_TARGET
  store atomic ptr null, ptr %ptp seq_cst, align 8
  %settled = icmp eq i8 %abort, 0
  br i1 %settled, label %done, label %name
name:
  %pkp = getelementptr i8, ptr %caller, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %kind, ptr %pkp seq_cst, align 1
  store atomic ptr %target, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

; RM 9.5.4(13-14): a call requeued with abort is cancelled when its
; caller has been aborted, and keeps the expiration time of its timed
; or conditional call, which may already have passed
define linkonce_odr i1 @__ada_requeue_aborted(ptr %caller, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  br i1 %willing, label %ask, label %no
ask:
  %gone = call i1 @__ada_caller_abandoned(ptr %caller)
  ret i1 %gone
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_requeue_late(i64 %deadline, i8 %abort) {
entry:
  %willing = icmp ne i8 %abort, 0
  %timed = icmp ne i64 %deadline, 9223372036854775807
  %both = and i1 %willing, %timed
  br i1 %both, label %clock, label %no
clock:
  %now = call i64 @__ada_rt_now_us()
  %past = icmp sge i64 %now, %deadline
  ret i1 %past
no:
  ret i1 false
}

define linkonce_odr void @__ada_requeue_cancel(ptr %rv) {
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 2, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
}

; a caller withdraws its call from wherever the call is queued now:
; it locks the server the record names and reads the record again,
; and when a requeue moved the call meanwhile it follows it.  A call
; requeued without abort, or one being served, stays
define linkonce_odr i8 @__ada_rv_withdraw(ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %look
look:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  br i1 %settled, label %kept, label %where
where:
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %object = icmp ne i8 %kind, 0
  br i1 %object, label %lock_object, label %lock_task
lock_task:
  call void @__ada_task_lock(ptr %tgt)
  %tqhp = getelementptr i8, ptr %tgt, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  br label %held
lock_object:
  call void @__ada_prot_lock(ptr %tgt)
  %pqhp = getelementptr i8, ptr %tgt, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %held
held:
  %qhp = phi ptr [ %tqhp, %lock_task ], [ %pqhp, %lock_object ]
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same = and i1 %same_target, %same_kind
  %still = icmp ne i8 %can2, 0
  %pullable = and i1 %same, %still
  br i1 %pullable, label %pull, label %let_go
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  br label %let_go
let_go:
  %found = phi i8 [ 0, %held ], [ %rm, %pull ]
  br i1 %object, label %unlock_object, label %unlock_task
unlock_object:
  call void @__ada_prot_unlock(ptr %tgt)
  br label %judge
unlock_task:
  call void @__ada_task_unlock(ptr %tgt)
  br label %judge
judge:
  br i1 %same, label %answer, label %look
answer:
  ret i8 %found
kept:
  ret i8 0
}

; the pending slot a protected call fills names where the call is now,
; read again until a requeue no longer moves it underneath
define linkonce_odr void @__ada_register_pending(ptr %self, ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %read
read:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  %slot = select i1 %settled, ptr null, ptr %rv
  call void @__ada_set_pending_rendezvous(ptr %self, ptr %slot, ptr %tgt, i8 %kind)
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %same_can = icmp eq i8 %can2, %can
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same_place = and i1 %same_target, %same_kind
  %same = and i1 %same_place, %same_can
  br i1 %same, label %done, label %read
done:
  ret void
}

; the call joins the task's queue; a task that can no longer accept it
; completes it at once with Tasking_Error for the caller.  A call
; requeued with abort whose caller has been aborted, or whose deadline
; has passed while the task does not offer the entry, is withdrawn
define linkonce_odr void @__ada_requeue_on_task(ptr %task, ptr %rv, i64 %idx, i8 %abort) {
entry:
  %qhp = getelementptr i8, ptr %task, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  call void @__ada_task_lock(ptr %task)
  %dead = call i1 @__ada_task_dead(ptr %task)
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_task_unlock(ptr %task)
  %te = ptrtoint ptr @__exc.tasking_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %te, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %task, i64 %idx, i8 0, i8 %abort)
  call void @__ada_queue_append(ptr %qhp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %task, i8 0, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  br i1 %aborted, label %pull, label %timing
timing:
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  br i1 %late, label %offered, label %keep
offered:
  %wep = getelementptr i8, ptr %task, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  %we = load i64, ptr %wep
  %bare = icmp eq i64 %we, %idx
  br i1 %bare, label %keep, label %selective
selective:
  %sel = icmp eq i64 %we, -2
  br i1 %sel, label %open, label %pull
open:
  %oc = call i8 @__ada_open_entry(ptr %task, i64 %idx)
  %opened = icmp ne i8 %oc, 0
  br i1 %opened, label %keep, label %pull
pull:
  %_rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  call void @__ada_task_unlock(ptr %task)
  call void @__ada_requeue_cancel(ptr %rv)
  ret void
keep:
  call void @__ada_task_unlock(ptr %task)
  %pasp = getelementptr i8, ptr %task, i64 60  ; Task_Control_Block.PASSIVE
  %pas = load atomic i8, ptr %pasp seq_cst, align 1
  %dozing = icmp ne i8 %pas, 0
  br i1 %dozing, label %rouse, label %signal
rouse:
  call void @__ada_rt_lock()
  call void @__ada_unpassify(ptr %task)
  call void @__ada_rt_unlock()
  br label %signal
signal:
  call void @__ada_task_signal(ptr %task)
  ret void
}

; the call joins the object's queue and the object is served at once,
; as for a call; a finalized object gives the caller Program_Error.
; What the record says of its caller is read while the call is still
; queued, since a pass that completes it lets the caller return
define linkonce_odr void @__ada_requeue_on_protected(ptr %po, ptr %rv, i64 %idx, i8 %abort) {
entry:
  call void @__ada_prot_lock(ptr %po)
  %dp = getelementptr i8, ptr %po, i64 40  ; Protected_Header.FINALIZED
  %gone = load i8, ptr %dp
  %dead = icmp ne i8 %gone, 0
  br i1 %dead, label %refused, label %queue
refused:
  call void @__ada_prot_unlock(ptr %po)
  %pe = ptrtoint ptr @__exc.program_error to i64
  %ep = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %pe, ptr %ep
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
queue:
  call void @__ada_requeue_aim(ptr %rv, ptr %po, i64 %idx, i8 1, i8 %abort)
  %qp = getelementptr i8, ptr %po, i64 32  ; Protected_Header.QUEUE_HEAD
  call void @__ada_queue_append(ptr %qp, ptr %rv)
  call void @__ada_requeue_publish(ptr %rv, ptr %po, i8 1, i8 %abort)
  %callp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = load ptr, ptr %callp
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  %deadline = load i64, ptr %dlp
  call void @__ada_prot_serve(ptr %po)
  %aborted = call i1 @__ada_requeue_aborted(ptr %caller, i8 %abort)
  %late = call i1 @__ada_requeue_late(i64 %deadline, i8 %abort)
  %quit = or i1 %aborted, %late
  br i1 %quit, label %pull, label %release
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qp, ptr %rv)
  %was = icmp ne i8 %rm, 0
  br i1 %was, label %cancel, label %release
cancel:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_cancel(ptr %rv)
  call void @__ada_requeue_drain()
  ret void
release:
  call void @__ada_prot_unlock(ptr %po)
  call void @__ada_requeue_drain()
  ret void
}

; run when a protected action's lock has been released: every call it
; requeued elsewhere joins its new queue now
define linkonce_odr void @__ada_requeue_drain() {
entry:
  br label %objects
objects:
  %p = load ptr, ptr @__requeued_to_protected
  %pnone = icmp eq ptr %p, null
  br i1 %pnone, label %tasks, label %pmove
pmove:
  %pnp = getelementptr i8, ptr %p, i64 32  ; Rendezvous_Record.NEXT
  %pnext = load ptr, ptr %pnp
  store ptr %pnext, ptr @__requeued_to_protected
  %ptp = getelementptr i8, ptr %p, i64 0  ; Rendezvous_Record.TARGET_TASK
  %po = load ptr, ptr %ptp
  %pip = getelementptr i8, ptr %p, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %pidx = load i64, ptr %pip
  %pcp = getelementptr i8, ptr %p, i64 73  ; Rendezvous_Record.CANCELLABLE
  %pabort = load i8, ptr %pcp
  call void @__ada_requeue_on_protected(ptr %po, ptr %p, i64 %pidx, i8 %pabort)
  br label %objects
tasks:
  %t = load ptr, ptr @__requeued_to_tasks
  %tnone = icmp eq ptr %t, null
  br i1 %tnone, label %done, label %tmove
tmove:
  %tnp = getelementptr i8, ptr %t, i64 32  ; Rendezvous_Record.NEXT
  %tnext = load ptr, ptr %tnp
  store ptr %tnext, ptr @__requeued_to_tasks
  %ttp = getelementptr i8, ptr %t, i64 0  ; Rendezvous_Record.TARGET_TASK
  %task = load ptr, ptr %ttp
  %tip = getelementptr i8, ptr %t, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %tidx = load i64, ptr %tip
  %tcp = getelementptr i8, ptr %t, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tabort = load i8, ptr %tcp
  call void @__ada_requeue_on_task(ptr %task, ptr %t, i64 %tidx, i8 %tabort)
  br label %objects
done:
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__sqlite__database_error = linkonce_odr constant [30 x i8] c"SPARROW.SQLITE.DATABASE_ERROR\00"
@__exc.sparrow__sqlite__constraint_violation = linkonce_odr constant [36 x i8] c"SPARROW.SQLITE.CONSTRAINT_VIOLATION\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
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
declare void @sparrow__http__responses__set_header_s3016099915(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull dereferenceable(51), {ptr, ptr})
declare void @sparrow__http__responses__set_cookie_s2218535062(ptr nonnull dereferenceable(51), {ptr, ptr}, {ptr, ptr}, i32, {ptr, ptr}, i8, i8, i8)
declare void @sparrow__http__responses__send_s3223637838(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__begin_content_s3038229358(ptr nonnull dereferenceable(51), i16, {ptr, ptr})
declare void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__send_bytes_s2501522866(ptr nonnull dereferenceable(51), i16, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__responses__fail_s3285478788(ptr nonnull dereferenceable(51), i16)
declare void @sparrow__http__responses__redirect_s2174453284(ptr nonnull dereferenceable(51), {ptr, ptr}, i16)
declare void @sparrow__http__responses__clear_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__free_s4078500789(ptr nonnull dereferenceable(51))
declare void @sparrow__http__responses__write_head_s4104401671(ptr nonnull readonly dereferenceable(51), ptr nonnull dereferenceable(21), i64, i8)
declare void @sparrow__io__process__read_clock_s2277500266(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_clock_s2454131600(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__read_monotonic_s2768053516(ptr nonnull dereferenceable(8))
declare void @sparrow__io__process__sleep_s2768053516(i64)
declare {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr}, {ptr, ptr})
declare i32 @sparrow__io__process__processor_count_s2162345698()
declare void @sparrow__io__process__prepare_networking_s4196202084(ptr nonnull dereferenceable(1))
declare void @sparrow__io__process__raise_descriptor_limit_s2701081346(ptr nonnull dereferenceable(4))
declare void @sparrow__io__process__log_s2428157781({ptr, ptr})
declare void @sparrow__io__process__write_error_s2428157781({ptr, ptr})
declare void @sparrow__io__process__stop_s2701081346(i32)
@sparrow__sqlite__default_options = external global ptr
@sparrow__sqlite__in_memory = external global {ptr, ptr}
declare void @sparrow__sqlite__open_s2486627676(ptr nonnull dereferenceable(12), {ptr, ptr}, ptr nonnull readonly dereferenceable(11))
declare void @sparrow__sqlite__close_s3041807513(ptr nonnull dereferenceable(12))
declare i8 @sparrow__sqlite__is_open_s4085612568(ptr nonnull readonly dereferenceable(12))
declare void @sparrow__sqlite__run_script_s2731006163(ptr nonnull dereferenceable(12), {ptr, ptr})
declare void @sparrow__sqlite__begin_transaction_s2972845642(ptr nonnull dereferenceable(12), i8)
declare void @sparrow__sqlite__commit_s3041807513(ptr nonnull dereferenceable(12))
declare void @sparrow__sqlite__rollback_s3041807513(ptr nonnull dereferenceable(12))
declare i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr nonnull readonly dereferenceable(12))
declare i32 @sparrow__sqlite__changes_s2875188582(ptr nonnull readonly dereferenceable(12))
declare void @sparrow__sqlite__prepare_s3728226305(ptr nonnull dereferenceable(12), ptr nonnull dereferenceable(13), {ptr, ptr})
declare void @sparrow__sqlite__finalize_s3348092449(ptr nonnull dereferenceable(13))
declare i8 @sparrow__sqlite__is_prepared_s3890650262(ptr nonnull readonly dereferenceable(13))
declare void @sparrow__sqlite__bind_s4090000978(ptr nonnull dereferenceable(13), i32, {ptr, ptr})
declare void @sparrow__sqlite__bind_s3050741307(ptr nonnull dereferenceable(13), i32, i64)
declare void @sparrow__sqlite__bind_s3838589300(ptr nonnull dereferenceable(13), i32, double)
declare void @sparrow__sqlite__bind_s4181353113(ptr nonnull dereferenceable(13), i32, i8)
declare void @sparrow__sqlite__bind_blob_s2316781624(ptr nonnull dereferenceable(13), i32, {ptr, ptr})
declare void @sparrow__sqlite__bind_null_s3895326050(ptr nonnull dereferenceable(13), i32)
declare i8 @sparrow__sqlite__next_row_s3890650262(ptr nonnull dereferenceable(13))
declare void @sparrow__sqlite__run_s3348092449(ptr nonnull dereferenceable(13))
declare void @sparrow__sqlite__reset_s3348092449(ptr nonnull dereferenceable(13))
declare i32 @sparrow__sqlite__column_count_s3135163928(ptr nonnull readonly dereferenceable(13))
declare {ptr, ptr} @sparrow__sqlite__column_name_s3719727128(ptr nonnull readonly dereferenceable(13), i32)
declare i8 @sparrow__sqlite__is_null_s4233086201(ptr nonnull readonly dereferenceable(13), i32)
declare {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr nonnull readonly dereferenceable(13), i32)
declare {ptr, ptr} @sparrow__sqlite__bytes_s3719727128(ptr nonnull readonly dereferenceable(13), i32)
declare i64 @sparrow__sqlite__integer_value_s2463450523(ptr nonnull readonly dereferenceable(13), i32)
declare double @sparrow__sqlite__float_value_s3679451924(ptr nonnull readonly dereferenceable(13), i32)
declare i8 @sparrow__sqlite__boolean_value_s4233086201(ptr nonnull readonly dereferenceable(13), i32)
declare i32 @sparrow__sqlite__column_index_s3018344464(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare i8 @sparrow__sqlite__is_null_s2722288526(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare {ptr, ptr} @sparrow__sqlite__bytes_s3067636079(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare i64 @sparrow__sqlite__integer_value_s3206698014(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare double @sparrow__sqlite__float_value_s3569268813(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare i8 @sparrow__sqlite__boolean_value_s2722288526(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare i32 @sparrow__sqlite__number_s4114185721(ptr nonnull readonly dereferenceable(12))
declare i8 @sparrow__sqlite__is_null_s3628469563(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare {ptr, ptr} @sparrow__sqlite__text_s2861639120(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare {ptr, ptr} @sparrow__sqlite__bytes_s3582564410(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare i64 @sparrow__sqlite__integer_value_s3938832477(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare double @sparrow__sqlite__float_value_s2468709578(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare i8 @sparrow__sqlite__boolean_value_s3628469563(ptr nonnull readonly dereferenceable(12), {ptr, ptr})
declare i8 @sparrow__sqlite__is_null_s4285596608(ptr nonnull readonly dereferenceable(12), i32)
declare {ptr, ptr} @sparrow__sqlite__text_s3354798917(ptr nonnull readonly dereferenceable(12), i32)
declare {ptr, ptr} @sparrow__sqlite__bytes_s2619251257(ptr nonnull readonly dereferenceable(12), i32)
declare i64 @sparrow__sqlite__integer_value_s4182419616(ptr nonnull readonly dereferenceable(12), i32)
declare double @sparrow__sqlite__float_value_s2251861779(ptr nonnull readonly dereferenceable(12), i32)
declare i8 @sparrow__sqlite__boolean_value_s4285596608(ptr nonnull readonly dereferenceable(12), i32)
declare i8 @sparrow__sqlite__has_element_s2714326755(ptr nonnull readonly dereferenceable(12))
declare i96 @sparrow__sqlite__rows_s3022592642(ptr nonnull dereferenceable(13))
@sparrow__sqlite__migrations__no_steps = external global {ptr, ptr}
declare void @sparrow__sqlite__migrations__apply_s4030229648(ptr nonnull dereferenceable(12), {ptr, ptr})
declare i32 @sparrow__sqlite__migrations__version_s2875188582(ptr nonnull dereferenceable(12))
declare void @sparrow__templates__append_value_s3560443373(ptr nonnull readonly dereferenceable(76), i32, {ptr, ptr}, ptr nonnull dereferenceable(21))
declare void @sparrow__templates__compile_s3604467084(ptr nonnull dereferenceable(40), {ptr, ptr}, ptr nonnull dereferenceable(1))
declare i32 @sparrow__templates__error_position_s3188641714(ptr nonnull readonly dereferenceable(40))
declare void @sparrow__templates__render_s3301559149(ptr nonnull readonly dereferenceable(40), ptr nonnull readonly dereferenceable(76), ptr nonnull dereferenceable(21))
declare void @sparrow__templates__free_s3133166999(ptr nonnull dereferenceable(40))
declare void @sparrow__templates__add_s4285930691(ptr nonnull dereferenceable(20), {ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(1))
declare void @sparrow__templates__load_directory_s3570350276(ptr nonnull dereferenceable(20), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(4), {ptr, ptr})
declare i8 @sparrow__templates__contains_s3867610991(ptr nonnull readonly dereferenceable(20), {ptr, ptr})
declare void @sparrow__templates__render_s4139482953(ptr nonnull readonly dereferenceable(20), {ptr, ptr}, ptr nonnull readonly dereferenceable(76), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__templates__free_s2378329564(ptr nonnull dereferenceable(20))
declare void @sparrow__templates__append_html_escaped_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
@sparrow__templates__bindings__top_scope = external global i32
declare void @sparrow__templates__bindings__set_s3370489537(ptr nonnull dereferenceable(28), {ptr, ptr}, {ptr, ptr}, i32)
declare void @sparrow__templates__bindings__set_s3132247916(ptr nonnull dereferenceable(28), {ptr, ptr}, i64, i32)
declare void @sparrow__templates__bindings__set_s3984935922(ptr nonnull dereferenceable(28), {ptr, ptr}, i8, i32)
declare i32 @sparrow__templates__bindings__add_item_s2652999963(ptr nonnull dereferenceable(28), {ptr, ptr}, i32)
declare void @sparrow__templates__bindings__set_empty_list_s4090442109(ptr nonnull dereferenceable(28), {ptr, ptr}, i32)
declare i32 @sparrow__templates__bindings__add_object_s2652999963(ptr nonnull dereferenceable(28), {ptr, ptr}, i32)
declare void @sparrow__templates__bindings__clear_s2613483327(ptr nonnull dereferenceable(28))
declare void @sparrow__templates__bindings__free_s2613483327(ptr nonnull dereferenceable(28))
declare ptr @sparrow__templates__bindings__source_s2185807151(ptr nonnull readonly dereferenceable(28))
declare double @sparrow__floor_s2973613743(double)
declare double @sparrow__ceiling_s2973613743(double)
declare double @sparrow__truncation_s2973613743(double)
@sparrow__version = external global {ptr, ptr}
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

  ; [todo_pages.adb:17:4]
  ; VAR Views : ptr
@todo_pages__views = global [20 x i8] zeroinitializer, align 8
  ; [todo_pages.adb:20:4]
  ; CONST Steps : {ptr, ptr}
@todo_pages__steps.data = linkonce_odr global [1 x [20 x i8]] zeroinitializer
@todo_pages__steps.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@todo_pages__steps = linkonce_odr constant {ptr, ptr} { ptr @todo_pages__steps.data, ptr @todo_pages__steps.bounds }
  ; [sparrow-sqlite-per_worker.adb:5:4]
  ; VAR Connections : ptr
@todo_pages__databases__connections = global [1024 x [12 x i8]] zeroinitializer, align 4
; Protected object: Gate
@todo_pages__databases__gate = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Gate

; Entry barrier of Seize: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @todo_pages__databases__gate__seize_s13264.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %todo_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3
L5:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L4
L3:
  %t9 = load i8, ptr %todo_pages__databases__gate__busy_s0
  %t11 = icmp ne i8 %t9, 0
  %t12 = xor i1 %t11, 1
  %t10 = zext i1 %t12 to i8
  %t13 = icmp ne i8 %t10, 0
  ret i1 %t13
L4:
  %t14 = call i64 @__ada_current_exception()
  store i64 %t14, ptr %__err
  ret i1 0  ; the service loop turns this into PROGRAM_ERROR
}


; Entry body of Seize: the servicing thread runs it under the lock,
; exactly as a caller runs a monitor accept body
define internal ptr @todo_pages__databases__gate__seize_s13264.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %todo_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t6 = getelementptr i8, ptr %__rv, i64 0
  store ptr null, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L10
L12:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L11
L10:
  ; [sparrow-sqlite-per_worker.adb:17:7]
  ; BLOCK (anonymous)
  ; [sparrow-sqlite-per_worker.adb:18:10]
  ; ASSIGN Busy :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %todo_pages__databases__gate__busy_s0  ; assignment
  br label %L9
L11:
  %t13 = call i64 @__ada_current_exception()
  %t13_ep = getelementptr i8, ptr %t6, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t13, ptr %t13_ep  ; bridge exception to caller
  %t14 = call ptr @__ada_message_export()
  %t14_mp = getelementptr i8, ptr %t6, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t14, ptr %t14_mp  ; and its message
  ret ptr null  ; the caller raises it from the record
L9:
  %t15 = load ptr, ptr %t7  ; requeued?
  ret ptr %t15
}


; ============================================================
; PROCEDURE Release
  ; [sparrow-sqlite-per_worker.adb:21:7]
; ============================================================
define void @todo_pages__databases__gate__release_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %todo_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  ; [sparrow-sqlite-per_worker.adb:22:10]
  ; ASSIGN Busy :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %todo_pages__databases__gate__busy_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-sqlite-per_worker.adb:26:4]
; ============================================================
define void @todo_pages__databases__open_s2335419486(i16 %p0) personality ptr @__ada_personality {
entry:
  %worker_s13267 = alloca i16
  %t21 = alloca ptr
  %t85 = alloca [220 x i8]  ; what a bare raise raises again
  %t92 = alloca ptr
  %t100 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L17, label %L16, !prof !1  ; stack extent probe
L16:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L17
L17:
  store i16 %p0, ptr %worker_s13267
  ; [sparrow-sqlite-per_worker.adb:27:7]
  ; CALL Seize
  ; apply Seize (symbol)
  ; Entry call: Seize
  %t6 = call ptr @llvm.stacksave.p0()
  %t7 = inttoptr i64 0 to ptr  ; no parameters
  %t8 = add i32 0, 0  ; static level
  %t9 = getelementptr i8, ptr @todo_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t8, ptr %t9 monotonic, align 4  ; the level its bodies read
  %t10 = add i32 0, 0  ; entry index (simple entry)
  %t11 = sext i32 %t10 to i64
  %t12 = add i64 0, 9223372036854775807  ; no deadline
  %t13 = call i8 @__ada_prot_entry_call(ptr @todo_pages__databases__gate, i64 %t11, ptr %t7, i64 %t12)
  %t14 = load ptr, ptr @__self_task
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L19, label %L18
L19:
  %t16 = getelementptr i8, ptr %t14, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t17 = load atomic i8, ptr %t16 monotonic, align 1
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L20, label %L18, !prof !0
L20:
  br label %L21
L21:
  %t19 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t19)  ; an aborted task completes here, unwinding to its body
  unreachable
L18:
  call void @llvm.stackrestore.p0(ptr %t6)
  ; [sparrow-sqlite-per_worker.adb:28:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  ; -- setup exception handler for statement part
  %t20 = call ptr @__ada_master_current()
  store ptr %t20, ptr %t21
  br label %L23
L25:
  %t22 = load ptr, ptr %t21
  call void @__ada_master_unwind(ptr %t22)
  br label %L24
L23:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite-per_worker.adb:29:10]
  ; CALL Open
  ; apply Open (procedure)
  %t24 = load i16, ptr %worker_s13267, !range !7
  %t25 = sext i16 %t24 to i32
  %t26 = zext i32 %t25 to i64
  %elt.offset = sub nsw i64 %t26, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @todo_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  %t29 = load {ptr, ptr}, ptr @todo_pages__databases__path_s13253
  invoke void @sparrow__sqlite__open_s2486627676(ptr %a.elt.addr, {ptr, ptr} %t29, ptr @todo_pages__databases__settings_s13254)
          to label %L27 unwind label %L26
L27:
  ; [sparrow-sqlite-per_worker.adb:30:10]
  ; IF statement
  ; -- evaluate condition
  %t32 = load {ptr, ptr}, ptr @todo_pages__databases__schema_s13255
  %a.bounds = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = sext i32 %a1.first to i64
  %t39 = sext i32 %a1.last to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i32 0, 0
  %t46 = sext i32 %t44 to i64
  %t45 = icmp sgt i64 %t43, %t46
  %t47 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L29, label %L30  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L29:
  ; [sparrow-sqlite-per_worker.adb:31:13]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t50 = load i16, ptr %worker_s13267, !range !7
  %t51 = sext i16 %t50 to i32
  %t52 = zext i32 %t51 to i64
  %elt.offset.53 = sub nsw i64 %t52, 1  ; index - A'FIRST
  %a.elt.addr.54 = getelementptr inbounds [12 x i8], ptr @todo_pages__databases__connections, i64 %elt.offset.53  ; &A (I) (composite component)
  %t55 = load {ptr, ptr}, ptr @todo_pages__databases__schema_s13255
  invoke void @sparrow__sqlite__run_script_s2731006163(ptr %a.elt.addr.54, {ptr, ptr} %t55)
          to label %L31 unwind label %L26
L31:
  br label %L28
L30:
  br label %L28
  ; -- END IF
L28:
  ; [sparrow-sqlite-per_worker.adb:33:10]
  ; IF statement
  ; -- evaluate condition
  %t57 = load {ptr, ptr}, ptr @todo_pages__databases__steps_s13256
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
  %t70 = icmp sgt i64 %t68, %t71
  %t72 = zext i1 %t70 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L33, label %L34  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L33:
  ; [sparrow-sqlite-per_worker.adb:34:13]
  ; CALL Apply
  ; apply Apply (procedure)
  %t75 = load i16, ptr %worker_s13267, !range !7
  %t76 = sext i16 %t75 to i32
  %t77 = zext i32 %t76 to i64
  %elt.offset.78 = sub nsw i64 %t77, 1  ; index - A'FIRST
  %a.elt.addr.79 = getelementptr inbounds [12 x i8], ptr @todo_pages__databases__connections, i64 %elt.offset.78  ; &A (I) (composite component)
  %t80 = load {ptr, ptr}, ptr @todo_pages__databases__steps_s13256
  invoke void @sparrow__sqlite__migrations__apply_s4030229648(ptr %a.elt.addr.79, {ptr, ptr} %t80)
          to label %L35 unwind label %L26
L35:
  br label %L32
L34:
  br label %L32
  ; -- END IF
L32:
  ; -- normal exit: leave the protected frame
  br label %L22
L26:
  %t81 = landingpad { ptr, i32 }
          cleanup
  br label %L25
L24:
  ; -- EXCEPTION handler entry (L24)
  %t82 = call i64 @__ada_current_exception()
  %t83 = ptrtoint ptr @__exc.abort to i64
  %t84 = icmp eq i64 %t82, %t83
  br i1 %t84, label %L36, label %L37, !prof !0
L37:
  call void @__ada_occurrence_capture(ptr %t85)  ; the occurrence this handler handles
  ; [sparrow-sqlite-per_worker.adb:38:13]
  ; CALL Release
  ; apply Release (procedure)
  %t86 = load i1, ptr @todo_pages__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t86, label %L39, label %L38, !prof !1
L38:
  br label %L40
L40:
  %t87 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t87)  ; subprogram body not yet elaborated
  unreachable
L39:
  %t89 = add i32 0, 0  ; static level
  %t90 = getelementptr i8, ptr @todo_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t89, ptr %t90 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @todo_pages__databases__gate)
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L42
L44:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L43
L42:
  invoke void @todo_pages__databases__gate__release_s3825267641(ptr @todo_pages__databases__gate)
          to label %L46 unwind label %L45
L46:
  call void @__ada_prot_service(ptr @todo_pages__databases__gate)
  br label %L41
L45:
  %t94 = landingpad { ptr, i32 }
          cleanup
  br label %L44
L43:
  call void @__ada_prot_service(ptr @todo_pages__databases__gate)
  call void @__ada_reraise()
  unreachable
L41:
  ; [sparrow-sqlite-per_worker.adb:39:13]
  call void @__ada_reraise_occurrence(ptr %t85)  ; the occurrence its handler handles
  unreachable
L36:
  call void @__ada_reraise()
  unreachable
L22:
  ; [sparrow-sqlite-per_worker.adb:41:7]
  ; CALL Release
  ; apply Release (procedure)
  %t95 = load i1, ptr @todo_pages__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t95, label %L48, label %L47, !prof !1
L47:
  br label %L40  ; subprogram body not yet elaborated
L48:
  %t97 = add i32 0, 0  ; static level
  %t98 = getelementptr i8, ptr @todo_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t97, ptr %t98 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @todo_pages__databases__gate)
  %t99 = call ptr @__ada_master_current()
  store ptr %t99, ptr %t100
  br label %L50
L52:
  %t101 = load ptr, ptr %t100
  call void @__ada_master_unwind(ptr %t101)
  br label %L51
L50:
  invoke void @todo_pages__databases__gate__release_s3825267641(ptr @todo_pages__databases__gate)
          to label %L54 unwind label %L53
L54:
  call void @__ada_prot_service(ptr @todo_pages__databases__gate)
  br label %L49
L53:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L52
L51:
  call void @__ada_prot_service(ptr @todo_pages__databases__gate)
  call void @__ada_reraise()
  unreachable
L49:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-sqlite-per_worker.adb:44:4]
; ============================================================
define void @todo_pages__databases__close_s2335419486(i16 %p0) {
entry:
  %worker_s13268 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L56, label %L55, !prof !1  ; stack extent probe
L55:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L56
L56:
  store i16 %p0, ptr %worker_s13268
  ; [sparrow-sqlite-per_worker.adb:45:7]
  ; CALL Close
  ; apply Close (procedure)
  %t6 = load i16, ptr %worker_s13268, !range !7
  %t7 = sext i16 %t6 to i32
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @todo_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  call void @sparrow__sqlite__close_s3041807513(ptr %a.elt.addr)
  ret void
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-sqlite-per_worker.adb:48:4]
; ============================================================
define ptr @todo_pages__databases__connection_s3654509989(i16 %p0, i32 %__level, ptr %__level_result) inlinehint {
entry:
  %worker_s13269 = alloca i16
  store i16 %p0, ptr %worker_s13269
  ; [sparrow-sqlite-per_worker.adb:49:7]
  ; RETURN from Connection
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load i16, ptr %worker_s13269, !range !7
  %t10 = sext i16 %t9 to i32
  %t11 = zext i32 %t10 to i64
  %elt.offset = sub nsw i64 %t11, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @todo_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  %t7 = getelementptr i8, ptr %a.elt.addr, i64 0  ; 'Access
  %t14 = icmp eq ptr %t7, null
  br i1 %t14, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; access check (null exclusion)
  unreachable
L60:
  store ptr %t7, ptr %t6
  %t16 = add i32 0, 0  ; static level
  %t17 = load i32, ptr %__level_result  ; the master of the call
  %t18 = icmp sgt i32 %t16, %t17
  br i1 %t18, label %L62, label %L63, !prof !0
L62:
  br label %L64
L64:
  %t19 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t19)  ; accessibility check
  unreachable
L63:
  store i32 %t16, ptr %__level_result  ; the level of the value returned
  ret ptr %t5
}


; Package body elaboration
define void @todo_pages__databases___elab() personality ptr @__ada_personality {
entry:
  %t7 = alloca i64  ; element index
  %t20 = alloca i64  ; elements this build has already initialized
  %t21 = alloca i32  ; finalization cursor
  %t22 = alloca ptr  ; elements this build has already initialized
  store ptr null, ptr %t22
  %t24 = alloca ptr
  %t28 = alloca i64  ; element index
  %t41 = alloca ptr
  %t49 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L66, label %L65, !prof !1  ; stack extent probe
L65:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L66
L66:
  ; elaborate Connections
  %t5 = getelementptr i8, ptr @todo_pages__databases__connections, i64 0
  %t9 = icmp uge i64 0, 1024
  br i1 %t9, label %L70, label %L67, !prof !5  ; -> loop.exit / loop.init
L67:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L68
L68:
  %t11 = load i64, ptr %t7
  %t12 = mul i64 %t11, 12
  %t13 = getelementptr i8, ptr %t5, i64 %t12
  %t15 = getelementptr i8, ptr %t13, i64 4  ; Handle default
  store i64 0, ptr %t15
  br label %L69
L69:
  %t16 = add nuw i64 %t11, 1
  store i64 %t16, ptr %t7
  %t17 = icmp ult i64 %t16, 1024
  br i1 %t17, label %L68, label %L70
L70:
  ; controlled Connections
  store i64 0, ptr %t20
  store i32 1, ptr %t21
  store ptr @todo_pages__databases__connections, ptr %t22
  %t23 = call ptr @__ada_master_current()
  store ptr %t23, ptr %t24
  br label %L71
L73:
  %t25 = load ptr, ptr %t24
  call void @__ada_master_unwind(ptr %t25)
  br label %L72
L71:
  %t29 = icmp uge i64 0, 1024
  br i1 %t29, label %L78, label %L75, !prof !5  ; -> loop.exit / loop.init
L75:
  store i64 0, ptr %t28
  %iteration.mark.30 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L76
L76:
  %t31 = load i64, ptr %t28
  %t32 = mul i64 %t31, 12
  %t33 = getelementptr i8, ptr @todo_pages__databases__connections, i64 %t32
  invoke void @sparrow__sqlite__database.initialize(ptr %t33)
          to label %L79 unwind label %L74
L79:
  %t34 = add i64 %t31, 1
  store i64 %t34, ptr %t20
  br label %L77
L77:
  %t35 = add nuw i64 %t31, 1
  store i64 %t35, ptr %t28
  %t36 = icmp ult i64 %t35, 1024
  br i1 %t36, label %L76, label %L78
L78:
  br label %L80
L74:
  %t37 = landingpad { ptr, i32 }
          cleanup
  br label %L73
L72:
  %t38 = call i64 @__ada_current_exception()
  %t39 = load ptr, ptr @__reported_detail
  %t40 = call ptr @__ada_master_current()
  store ptr %t40, ptr %t41
  br label %L81
L83:
  %t42 = load ptr, ptr %t41
  call void @__ada_master_unwind(ptr %t42)
  br label %L82
L81:
  br label %L85
L85:
  %t43 = load i32, ptr %t21
  switch i32 %t43, label %L86 [ i32 1, label %L87 ]
L87:
  store i32 0, ptr %t21
  %t44 = load ptr, ptr %t22
  %t45 = icmp ne ptr %t44, null
  br i1 %t45, label %L88, label %L85
L88:
  store ptr null, ptr %t22
  %t46 = load i64, ptr %t20
  %t50 = sub i64 %t46, 1
  %t51 = icmp eq i64 %t46, 0
  br i1 %t51, label %L92, label %L89, !prof !5  ; -> loop.exit / loop.init
L89:
  store i64 %t50, ptr %t49
  %iteration.mark.52 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L90
L90:
  %t53 = load i64, ptr %t49
  %t54 = mul i64 %t53, 12
  %t55 = getelementptr i8, ptr %t44, i64 %t54
  invoke void @sparrow__sqlite__database.finalize(ptr %t55)
          to label %L93 unwind label %L84
L93:
  br label %L91
L91:
  %t56 = icmp eq i64 %t53, 0
  br i1 %t56, label %L92, label %L94  ; -> loop.exit / loop.inc
L94:
  %t57 = sub nuw i64 %t53, 1
  store i64 %t57, ptr %t49
  br label %L90
L92:
  br label %L85
L84:
  %t58 = landingpad { ptr, i32 }
          cleanup
  br label %L83
L82:
  store i8 1, ptr @__finalize_failed
  br label %L85
L86:
  %t59 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L95, label %L96, !prof !0
L95:
  br label %L97
L97:
  %t61 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t61)  ; a Finalize propagated an exception
  unreachable
L96:
  store ptr %t39, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t38)  ; propagates after finalization
  unreachable
L80:
  ; elaborate Gate
  %t62 = getelementptr i8, ptr @todo_pages__databases__gate, i64 0
  call void @__ada_prot_init(ptr %t62, ptr null, ptr @__prot.todo_pages__databases__gate.entries)
  %t64 = getelementptr i8, ptr %t62, i64 48  ; Busy default
  store i8 0, ptr %t64
  store i1 true, ptr @todo_pages__databases__gate__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @todo_pages__databases__open_s2335419486.elab  ; Open body elaborated
  store i1 true, ptr @todo_pages__databases__close_s2335419486.elab  ; Close body elaborated
  store i1 true, ptr @todo_pages__databases__connection_s3654509989.elab  ; Connection body elaborated
  store i1 true, ptr @todo_pages__databases.elab  ; Databases body elaborated
  ret void
}


define void @todo_pages__databases___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  %t11 = alloca i64  ; element index
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L98
L100:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L99
L98:
  br label %L102
L102:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L103 [ i32 1, label %L104 ]
L104:
  store i32 0, ptr %t1
  %t12 = sub i64 1024, 1
  %t13 = icmp eq i64 1024, 0
  br i1 %t13, label %L108, label %L105, !prof !5  ; -> loop.exit / loop.init
L105:
  store i64 %t12, ptr %t11
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L106
L106:
  %t15 = load i64, ptr %t11
  %t16 = mul i64 %t15, 12
  %t17 = getelementptr i8, ptr @todo_pages__databases__connections, i64 %t16
  invoke void @sparrow__sqlite__database.finalize(ptr %t17)
          to label %L109 unwind label %L101
L109:
  br label %L107
L107:
  %t18 = icmp eq i64 %t15, 0
  br i1 %t18, label %L108, label %L110  ; -> loop.exit / loop.inc
L110:
  %t19 = sub nuw i64 %t15, 1
  store i64 %t19, ptr %t11
  br label %L106
L108:
  br label %L102
L101:
  %t20 = landingpad { ptr, i32 }
          cleanup
  br label %L100
L99:
  store i8 1, ptr @__finalize_failed
  br label %L102
L103:
  %t21 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L111, label %L112, !prof !0
L111:
  br label %L113
L113:
  %t23 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t23)  ; a Finalize propagated an exception
  unreachable
L112:
  ret void
}

; ============================================================
; PROCEDURE Add_Statement_Rows
  ; [sparrow-templates-bindings.adb:184:4]
; ============================================================
define void @todo_pages__add_statement_rows_s2286823457(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(13) %p2, i32 %p3) {
entry:
  %name_s13277 = alloca {ptr, ptr}
  %within_s13279 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %item_s13281 = alloca i32
  %ss.mark.11 = alloca { ptr, i64, i64 }
  %ss.mark.16 = alloca { ptr, i64, i64 }
  %column_s13282 = alloca i32  ; loop parameter
  %ss.mark.29 = alloca { ptr, i64, i64 }
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %key_s13283 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L115, label %L114, !prof !1  ; stack extent probe
L114:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L115
L115:
  %this_s13276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s13277
  %from_s13278 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i32 %p3, ptr %within_s13279
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-templates-bindings.adb:186:7]
  ; VAR Item : i32
  ; [sparrow-templates-bindings.adb:188:7]
  ; CALL Set_Empty_List
  ; apply Set_Empty_List (procedure)
  %t8 = load {ptr, ptr}, ptr %name_s13277
  %t9 = load i32, ptr %within_s13279
  call void @sparrow__templates__bindings__set_empty_list_s4090442109(ptr %this_s13276, {ptr, ptr} %t8, i32 %t9)
  ; [sparrow-templates-bindings.adb:189:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L116
  ; -- loop header (L116)
L116:
  %ss.mark.entry.12 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.12, ptr %ss.mark.11
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t14 = call i8 @sparrow__sqlite__next_row_s3890650262(ptr %from_s13278)
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L117, label %L118  ; WHILE cond -> body/exit
  ; -- loop body (L117)
L117:
  %ss.mark.entry.17 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.17, ptr %ss.mark.16
  ; [sparrow-templates-bindings.adb:190:10]
  ; ASSIGN Item :=
  ; apply Add_Item (function)
  %t19 = load {ptr, ptr}, ptr %name_s13277
  %t20 = load i32, ptr %within_s13279
  %t21 = call i32 @sparrow__templates__bindings__add_item_s2652999963(ptr %this_s13276, {ptr, ptr} %t19, i32 %t20)
  store i32 %t21, ptr %item_s13281  ; assignment
  ; [sparrow-templates-bindings.adb:191:10]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t23 = add i32 0, 1
  ; apply Column_Count (function)
  %t25 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %from_s13278)
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t23, %t25
  br i1 %Column.range.null, label %L122, label %L119, !prof !5  ; -> loop.exit / loop.init
L119:
  store i32 %t23, ptr %column_s13282
  %iteration.mark.27 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L120
L120:
  %t28 = load i32, ptr %column_s13282
  %ss.mark.entry.30 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.30, ptr %ss.mark.29
  ; [sparrow-templates-bindings.adb:192:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.32 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.32, ptr %ss.mark.31
  ; [sparrow-templates-bindings.adb:193:16]
  ; CONST Key : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  ; apply Column_Name (function)
  %t34 = load i32, ptr %column_s13282
  %t37 = icmp sge i32 %t34, 1
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L124, label %L123, !prof !1
L123:
  br label %L125
L125:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; bound check
  unreachable
L124:
  %t41 = call {ptr, ptr} @sparrow__sqlite__column_name_s3719727128(ptr %from_s13278, i32 %t34)
  %a.bounds = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t49 = icmp sle i32 %a1.first, %a1.last
  %t50 = icmp slt i32 %a1.first, 1
  %t51 = icmp sgt i32 %a1.first, 2147483647
  %t52 = or i1 %t50, %t51  ; low bound outside index subtype
  %t53 = icmp slt i32 %a1.last, 1
  %t54 = icmp sgt i32 %a1.last, 2147483647
  %t55 = or i1 %t53, %t54  ; high bound outside index subtype
  %t56 = or i1 %t52, %t55
  %t57 = and i1 %t49, %t56  ; non-null dim bound outside index subtype
  br i1 %t57, label %L126, label %L127, !prof !0
L126:
  br label %L125  ; array bound outside target index subtype
L127:
  %a.data = extractvalue {ptr, ptr} %t41, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t41, 1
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
  %stack.now.70 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.71 = ptrtoint ptr %stack.now.70 to i64
  %frame.reaches = sub i64 %stack.now.addr.71, %t69  ; where this frame reaches
  %stack.floor.73 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.74 = icmp ugt i64 %frame.reaches, %stack.floor.73
  br i1 %stack.fits.74, label %L129, label %L128, !prof !1  ; stack extent probe
L128:
  call void @__ada_stack_check(i64 %t69)  ; storage exhaustion check
  br label %L129
L129:
  %t75 = alloca i8, i64 %t69, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t75)
  call void @llvm.memcpy.p0.p0.i64(ptr %t75, ptr %a.data, i64 %t69, i1 false)
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.61, ptr %a1.first.addr.77
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.63, ptr %a1.last.addr.78
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %key_s13283
  ; [sparrow-templates-bindings.adb:195:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Null (function)
  %t82 = load i32, ptr %column_s13282
  %t85 = icmp sge i32 %t82, 1
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L132, label %L131, !prof !1
L131:
  br label %L125  ; bound check
L132:
  %t88 = call i8 @sparrow__sqlite__is_null_s4233086201(ptr %from_s13278, i32 %t82)
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L133, label %L134  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L133:
  ; [sparrow-templates-bindings.adb:196:19]
  ; CALL Set
  ; apply Set (procedure)
  %t91 = load {ptr, ptr}, ptr %key_s13283
  %t93 = load i32, ptr %item_s13281
  call void @sparrow__templates__bindings__set_s3984935922(ptr %this_s13276, {ptr, ptr} %t91, i8 0, i32 %t93)
  br label %L130
L134:
  ; -- ELSE branch
  ; [sparrow-templates-bindings.adb:198:19]
  ; CALL Set
  ; apply Set (procedure)
  %t95 = load {ptr, ptr}, ptr %key_s13283
  ; apply Text (function)
  %t97 = load i32, ptr %column_s13282
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L136, label %L135, !prof !1
L135:
  br label %L125  ; bound check
L136:
  %t103 = call {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr %from_s13278, i32 %t97)
  %t104 = load i32, ptr %item_s13281
  call void @sparrow__templates__bindings__set_s3370489537(ptr %this_s13276, {ptr, ptr} %t95, {ptr, ptr} %t103, i32 %t104)
  br label %L130
  ; -- END IF
L130:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.106 = load { ptr, i64, i64 }, ptr %ss.mark.29
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.106)  ; secondary stack master left
  br label %L121
L121:
  call void @llvm.stackrestore.p0(ptr %iteration.mark.27)  ; the iteration's own storage goes back
  %Column.at.last = icmp eq i32 %t28, %t25
  br i1 %Column.at.last, label %L122, label %L137  ; -> loop.exit / loop.inc
L137:
  %t108 = add nsw i32 %t28, 1
  store i32 %t108, ptr %column_s13282
  br label %L120
L122:
  %ss.mark.held.109 = load { ptr, i64, i64 }, ptr %ss.mark.16
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.109)  ; secondary stack master left
  %ss.mark.held.110 = load { ptr, i64, i64 }, ptr %ss.mark.11
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.110)  ; secondary stack reclaimed
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  ; -- back to loop header
  br label %L116
  ; -- END LOOP (L118)
L118:
  %ss.mark.held.111 = load { ptr, i64, i64 }, ptr %ss.mark.11
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.111)  ; secondary stack master left
  %ss.mark.held.112 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.112)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Open_Connection
  ; [todo_pages.adb:33:4]
; ============================================================
define void @todo_pages__open_connection_s2335419486(i16 %p0) {
entry:
  %worker_s13285 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L139, label %L138, !prof !1  ; stack extent probe
L138:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L139
L139:
  store i16 %p0, ptr %worker_s13285
  ; [todo_pages.adb:33:4]
  ; CALL Open
  ; apply Open (procedure)
  %t5 = load i16, ptr %worker_s13285, !range !7
  call void @todo_pages__databases__open_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; PROCEDURE Close_Connection
  ; [todo_pages.adb:34:4]
; ============================================================
define void @todo_pages__close_connection_s2335419486(i16 %p0) {
entry:
  %worker_s13286 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L141, label %L140, !prof !1  ; stack extent probe
L140:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L141
L141:
  store i16 %p0, ptr %worker_s13286
  ; [todo_pages.adb:34:4]
  ; CALL Close
  ; apply Close (procedure)
  %t5 = load i16, ptr %worker_s13286, !range !7
  call void @todo_pages__databases__close_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; FUNCTION Worker_Database
  ; [todo_pages.adb:37:4]
; ============================================================
define ptr @todo_pages__worker_database_s2882134856(ptr nonnull readonly dereferenceable(1651) %p0, i32 %__level, ptr %__level_result) inlinehint {
entry:
  %t16 = alloca { i32, i64 }  ; the call's master, then what it hands over
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L143, label %L142, !prof !1  ; stack extent probe
L142:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L143
L143:
  %request_s13288 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [todo_pages.adb:38:28]
  ; RETURN from Worker_Database
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  ; apply Connection (function)
  ; apply Worker (function)
  %t7 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s13288)
  %t10 = sext i16 %t7 to i32
  %t11 = icmp sge i32 %t10, 1
  %t12 = icmp sle i32 %t10, 1024
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L145, label %L144, !prof !1
L144:
  br label %L146
L146:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L145:
  %t15 = load i32, ptr %__level_result  ; the master of the call that wants this one
  store i32 %t15, ptr %t16
  %t17 = getelementptr i8, ptr %t16, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t17  ; nothing handed over yet
  %t18 = add i32 %__level, 0  ; the master in hand
  %t19 = add i32 %t18, 1  ; the callee's activation level
  %t20 = call ptr @todo_pages__databases__connection_s3654509989(i16 %t7, i32 %t19, ptr %t16)
  %t21 = load i32, ptr %t16  ; the level of the value it returned
  %t22 = getelementptr i8, ptr %t16, i64 8  ; the coextensions a result hands over
  %t23 = load i64, ptr %t22  ; the coextensions it handed over
  %t24 = load i32, ptr %__level_result  ; the master of the call
  %t25 = icmp sgt i32 %t21, %t24
  br i1 %t25, label %L147, label %L148, !prof !0
L147:
  br label %L149
L149:
  %t26 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t26)  ; accessibility check
  unreachable
L148:
  store i32 %t21, ptr %__level_result  ; the level of the value returned
  %t27 = getelementptr i8, ptr %__level_result, i64 8  ; the coextensions a result hands over
  store i64 %t23, ptr %t27  ; what the returned call handed over
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t20, i64 8, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; PROCEDURE Load_Views
  ; [todo_pages.adb:40:4]
; ============================================================
define void @todo_pages__load_views_s2428157781({ptr, ptr} %p0) {
entry:
  %directory_s13289 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %loaded_s13290 = alloca i32
  %failed_s13291 = alloca i32
  %t10 = alloca i32  ; copy-in/copy-out temp
  %t13 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L151, label %L150, !prof !1  ; stack extent probe
L150:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L151
L151:
  store {ptr, ptr} %p0, ptr %directory_s13289
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [todo_pages.adb:41:7]
  ; VAR Loaded : i32
  ; VAR Failed : i32
  ; [todo_pages.adb:43:7]
  ; CALL Load_Directory
  ; apply Load_Directory (procedure)
  %t8 = load {ptr, ptr}, ptr %directory_s13289
  %t11 = load i32, ptr %loaded_s13290
  store i32 %t11, ptr %t10  ; copy-in
  %t14 = load i32, ptr %failed_s13291
  store i32 %t14, ptr %t13  ; copy-in
  %t15 = getelementptr [9 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__templates__load_directory_s3570350276(ptr @todo_pages__views, {ptr, ptr} %t8, ptr %t10, ptr %t13, {ptr, ptr} %fat)
  %t18 = load i32, ptr %t10  ; copy-out
  %t21 = icmp sge i32 %t18, 0
  %t22 = icmp sle i32 %t18, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L153, label %L152, !prof !1
L152:
  br label %L154
L154:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L153:
  store i32 %t18, ptr %loaded_s13290  ; OUT param copy-back
  %t25 = load i32, ptr %t13  ; copy-out
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L156, label %L155, !prof !1
L155:
  br label %L154  ; bound check
L156:
  store i32 %t25, ptr %failed_s13291  ; OUT param copy-back
  ; [todo_pages.adb:44:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = load i32, ptr %failed_s13291
  %t32 = add i32 0, 0
  %t33 = icmp sgt i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_check160
Lorelse_check160:
  br i1 %t35, label %Lorelse_done159, label %Lorelse_right158
Lorelse_right158:
  %t36 = load i32, ptr %loaded_s13290
  %t37 = add i32 0, 0
  %t38 = icmp eq i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_merge161
Lorelse_merge161:
  br label %Lorelse_done159
Lorelse_done159:
  %t41 = phi i1 [ true, %Lorelse_check160 ], [ %t40, %Lorelse_merge161 ]
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L162, label %L163  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L162:
  ; [todo_pages.adb:45:10]
  ; RAISE program_error
  ; apply To_String (function)
  %t44 = getelementptr [13 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd2, 1
  %t47 = load {ptr, ptr}, ptr %directory_s13289
  %t48 = getelementptr [2 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd3, 1
  ; apply Image (function)
  %t51 = load i32, ptr %failed_s13291
  %t52 = call {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %t51)
  %t53 = getelementptr [16 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd4, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.46, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.46, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %a.data.67 = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %fat.50, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %fat.50, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %a.data.79 = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %fat.55, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %a.data.85 = extractvalue {ptr, ptr} %fat.55, 0
  %t86 = sext i32 %a1.first to i64
  %t87 = sext i32 %a1.last to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = sext i32 %a1.first.64 to i64
  %t93 = sext i32 %a1.last.66 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = add i64 %t91, %t97
  %t99 = sext i32 %a1.first.70 to i64
  %t100 = sext i32 %a1.last.72 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = add i64 %t98, %t104
  %t106 = sext i32 %a1.first.76 to i64
  %t107 = sext i32 %a1.last.78 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = add i64 %t105, %t111
  %t113 = sext i32 %a1.first.82 to i64
  %t114 = sext i32 %a1.last.84 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = add i64 %t112, %t118
  %t120 = icmp eq i64 %t91, 0
  %t121 = select i1 %t120, i32 %a1.first.64, i32 %a1.first  ; result low (null-left → right's low)
  %t122 = icmp eq i64 %t98, 0
  %t123 = select i1 %t122, i32 %a1.first.70, i32 %t121  ; result low (null-left → right's low)
  %t124 = icmp eq i64 %t105, 0
  %t125 = select i1 %t124, i32 %a1.first.76, i32 %t123  ; result low (null-left → right's low)
  %t126 = icmp eq i64 %t112, 0
  %t127 = select i1 %t126, i32 %a1.first.82, i32 %t125  ; result low (null-left → right's low)
  %t128 = sext i32 %t127 to i64
  %t129 = add i64 %t128, %t119
  %t130 = sub i64 %t129, 1  ; low + total_len - 1
  %t131 = sext i32 %a1.last.84 to i64
  %t132 = select i1 %t126, i64 %t131, i64 %t130  ; result high (null-left → right's high)
  %t133 = icmp ne i64 %t119, 0
  %t135 = sext i32 2147483647 to i64
  %t136 = icmp sgt i64 %t132, %t135
  %t137 = and i1 %t136, %t133  ; upper-bound check (non-null result)
  br i1 %t137, label %L164, label %L165, !prof !0
L164:
  br label %L154  ; catenation result upper bound exceeds index subtype
L165:
  %a.block.bytes = add i64 %t119, 8  ; bounds and elements together
  %a.bounds.139 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.140 = getelementptr i8, ptr %a.bounds.139, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.140, ptr %a.data, i64 %t91, i1 false)
  %t141 = getelementptr i8, ptr %a.data.140, i64 %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t141, ptr %a.data.67, i64 %t97, i1 false)
  %t142 = add i64 %t91, %t97  ; past operand 2
  %t143 = getelementptr i8, ptr %a.data.140, i64 %t142
  call void @llvm.memcpy.p0.p0.i64(ptr %t143, ptr %a.data.73, i64 %t104, i1 false)
  %t144 = add i64 %t142, %t104  ; past operand 3
  %t145 = getelementptr i8, ptr %a.data.140, i64 %t144
  call void @llvm.memcpy.p0.p0.i64(ptr %t145, ptr %a.data.79, i64 %t111, i1 false)
  %t146 = add i64 %t144, %t111  ; past operand 4
  %t147 = getelementptr i8, ptr %a.data.140, i64 %t146
  call void @llvm.memcpy.p0.p0.i64(ptr %t147, ptr %a.data.85, i64 %t118, i1 false)
  %t148 = trunc i64 %t132 to i32
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  store i32 %t127, ptr %a1.first.addr.149
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  store i32 %t148, ptr %a1.last.addr.150
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %a.data.140, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr %a.bounds.139, 1
  %t153 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.152)
  call void @__ada_pend_message({ptr, ptr} %t153)
  %t154 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t154)  ; raise statement
  unreachable
L163:
  br label %L157
  ; -- END IF
L157:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Filter_Of
  ; [todo_pages.adb:54:4]
; ============================================================
define i8 @todo_pages__filter_of_s4130195085(ptr nonnull readonly dereferenceable(1651) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %name_s13298 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t79 = alloca i1  ; whether the elements agree
  %t119 = alloca i1  ; whether the elements agree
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
  %request_s13297 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [todo_pages.adb:56:7]
  ; CONST Name : {ptr, ptr}
  ; [todo_pages.adb:57:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Has_Query_Value (function)
  %t8 = getelementptr [6 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  %t11 = call i8 @sparrow__http__requests__has_query_value_s3153714850(ptr %request_s13297, {ptr, ptr} %fat)
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L169, label %L170  ; IF expression condition
L169:
  ; apply Query_Value (function)
  %t14 = getelementptr [6 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd6, 1
  %t17 = call {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr %request_s13297, {ptr, ptr} %fat.16)
  br label %L171
L171:
  br label %L168
L170:
  ; apply Form_Value (function)
  %t19 = getelementptr [6 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd7, 1
  %t22 = call {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr %request_s13297, {ptr, ptr} %fat.21)
  br label %L172
L172:
  br label %L168
L168:
  %t23 = phi {ptr, ptr} [ %t17, %L171 ], [ %t22, %L172 ]
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %stack.now.36 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.37 = ptrtoint ptr %stack.now.36 to i64
  %frame.reaches = sub i64 %stack.now.addr.37, %t35  ; where this frame reaches
  %stack.floor.39 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.40 = icmp ugt i64 %frame.reaches, %stack.floor.39
  br i1 %stack.fits.40, label %L174, label %L173, !prof !1  ; stack extent probe
L173:
  call void @__ada_stack_check(i64 %t35)  ; storage exhaustion check
  br label %L174
L174:
  %t41 = alloca i8, i64 %t35, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t41)
  call void @llvm.memcpy.p0.p0.i64(ptr %t41, ptr %a.data, i64 %t35, i1 false)
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.43
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.44
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.46, ptr %name_s13298
  ; [todo_pages.adb:60:7]
  ; RETURN from Filter_Of
  ; [todo_pages.adb:60:15]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t47 = load {ptr, ptr}, ptr %name_s13298
  %t48 = getelementptr [6 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd8, 1
  %a.bounds.51 = extractvalue {ptr, ptr} %t47, 1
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
  %a.bounds.62 = extractvalue {ptr, ptr} %fat.50, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = sext i32 %a1.first.64 to i64
  %t68 = sext i32 %a1.last.66 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = icmp eq i64 %t61, %t72
  %a.data.74 = extractvalue {ptr, ptr} %t47, 0
  %a.data.75 = extractvalue {ptr, ptr} %fat.50, 0
  %t76 = icmp eq i64 %t61, 0
  %t77 = icmp eq i64 %t72, 0
  %t78 = and i1 %t76, %t77
  store i1 %t73, ptr %t79
  br i1 %t73, label %L176, label %L177
L176:
  %t80 = call i32 @memcmp (ptr %a.data.74, ptr %a.data.75, i64 %t61)
  %t81 = icmp eq i32 %t80, 0
  store i1 %t81, ptr %t79
  br label %L177
L177:
  %t82 = load i1, ptr %t79
  %t83 = or i1 %t78, %t82
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L178, label %L179  ; IF expression condition
L178:
  br label %L180
L180:
  br label %L175
L179:
  ; -- condition of arm #2
  %t87 = load {ptr, ptr}, ptr %name_s13298
  %t88 = getelementptr [4 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr @.bnd9, 1
  %a.bounds.91 = extractvalue {ptr, ptr} %t87, 1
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
  %a.bounds.102 = extractvalue {ptr, ptr} %fat.90, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = sext i32 %a1.first.104 to i64
  %t108 = sext i32 %a1.last.106 to i64
  %t109 = sub i64 %t108, %t107
  %t110 = add i64 %t109, 1
  %t111 = icmp sgt i64 %t107, %t108
  %t112 = select i1 %t111, i64 0, i64 %t110
  %t113 = icmp eq i64 %t101, %t112
  %a.data.114 = extractvalue {ptr, ptr} %t87, 0
  %a.data.115 = extractvalue {ptr, ptr} %fat.90, 0
  %t116 = icmp eq i64 %t101, 0
  %t117 = icmp eq i64 %t112, 0
  %t118 = and i1 %t116, %t117
  store i1 %t113, ptr %t119
  br i1 %t113, label %L181, label %L182
L181:
  %t120 = call i32 @memcmp (ptr %a.data.114, ptr %a.data.115, i64 %t101)
  %t121 = icmp eq i32 %t120, 0
  store i1 %t121, ptr %t119
  br label %L182
L182:
  %t122 = load i1, ptr %t119
  %t123 = or i1 %t118, %t122
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br i1 %t125, label %L183, label %L184  ; IF expression condition
L183:
  br label %L185
L185:
  br label %L175
L184:
  br label %L186
L186:
  br label %L175
L175:
  %t128 = phi i8 [ 1, %L180 ], [ 2, %L185 ], [ 0, %L186 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t128
}


; ============================================================
; PROCEDURE Bind_Todos
  ; [todo_pages.adb:64:4]
; ============================================================
define void @todo_pages__bind_todos_s2697577769(ptr nonnull noalias dereferenceable(28) %p0, ptr nonnull noalias dereferenceable(12) %p1, i8 %p2) personality ptr @__ada_personality {
entry:
  %shown_s13302 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %todos_s13303 = alloca [13 x i8], align 8  ; record type
  %counts_s13304 = alloca [13 x i8], align 8  ; record type
  %t255 = alloca ptr
  %t267 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L188, label %L187, !prof !1  ; stack extent probe
L187:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L188
L188:
  %data_s13300 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %db_s13301 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i8 %p2, ptr %shown_s13302
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L189
L191:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L190
L189:
  ; [todo_pages.adb:65:7]
  ; VAR Todos : ptr
  %t11 = getelementptr i8, ptr %todos_s13303, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 13, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %todos_s13303, i64 0
  %t14 = getelementptr i8, ptr %t12, i64 4  ; Handle default
  store i64 0, ptr %t14
  %t16 = getelementptr i8, ptr %t12, i64 12  ; Has_Row default
  store i8 0, ptr %t16
  invoke void @sparrow__sqlite__statement.initialize(ptr %todos_s13303)
          to label %L193 unwind label %L192
L193:
  store i32 1, ptr %t7
  ; [todo_pages.adb:66:7]
  ; VAR Counts : ptr
  %t18 = getelementptr i8, ptr %counts_s13304, i64 0
  call void @llvm.memset.p0.i64(ptr %t18, i8 0, i64 13, i1 false)  ; cleared
  %t19 = getelementptr i8, ptr %counts_s13304, i64 0
  %t21 = getelementptr i8, ptr %t19, i64 4  ; Handle default
  store i64 0, ptr %t21
  %t23 = getelementptr i8, ptr %t19, i64 12  ; Has_Row default
  store i8 0, ptr %t23
  invoke void @sparrow__sqlite__statement.initialize(ptr %counts_s13304)
          to label %L194 unwind label %L192
L194:
  store i32 2, ptr %t7
  ; [todo_pages.adb:68:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t27 = getelementptr [52 x i8], ptr @.str10, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t27, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd10, 1
  %t30 = getelementptr [42 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd11, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.39 = extractvalue {ptr, ptr} %fat.32, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %a.data.44 = extractvalue {ptr, ptr} %fat.32, 0
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = sext i32 %a1.first.41 to i64
  %t52 = sext i32 %a1.last.43 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = add i64 %t50, %t56
  %t58 = icmp eq i64 %t50, 0
  %t59 = select i1 %t58, i32 %a1.first.41, i32 %a1.first  ; result low (null-left → right's low)
  %t60 = sext i32 %t59 to i64
  %t61 = add i64 %t60, %t57
  %t62 = sub i64 %t61, 1  ; low + total_len - 1
  %t63 = sext i32 %a1.last.43 to i64
  %t64 = select i1 %t58, i64 %t63, i64 %t62  ; result high (null-left → right's high)
  %t65 = icmp ne i64 %t57, 0
  %t67 = sext i32 2147483647 to i64
  %t68 = icmp sgt i64 %t64, %t67
  %t69 = and i1 %t68, %t65  ; upper-bound check (non-null result)
  br i1 %t69, label %L195, label %L196, !prof !0
L195:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  %t71 = inttoptr i64 %t70 to ptr
  store ptr %t71, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t72 = load ptr, ptr @__pending_detail
  store ptr %t72, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L196:
  %a.block.bytes = add i64 %t57, 8  ; bounds and elements together
  %a.bounds.74 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L197 unwind label %L192
L197:
  %a.data.75 = getelementptr i8, ptr %a.bounds.74, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.75, ptr %a.data, i64 %t50, i1 false)
  %t76 = getelementptr i8, ptr %a.data.75, i64 %t50
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data.44, i64 %t56, i1 false)
  %t77 = trunc i64 %t64 to i32
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  store i32 %t59, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  store i32 %t77, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %a.data.75, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.74, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %db_s13301, ptr %todos_s13303, {ptr, ptr} %fat.81)
          to label %L198 unwind label %L192
L198:
  ; [todo_pages.adb:70:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t82 = load i8, ptr %shown_s13302, !range !8
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t82, label %L199 [ i8 0, label %L200 i8 1, label %L201 i8 2, label %L202 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L200)
L200:
  ; [todo_pages.adb:71:28]
  ; CALL Bind_Null
  ; apply Bind_Null (procedure)
  %t84 = add i32 0, 1
  %t87 = icmp sge i32 %t84, 1
  %t88 = icmp sle i32 %t84, 2147483647
  %t89 = and i1 %t87, %t88
  br i1 %t89, label %L204, label %L203, !prof !1
L203:
  %t90 = ptrtoint ptr @__exc.constraint_error to i64
  %t91 = inttoptr i64 %t90 to ptr
  store ptr %t91, ptr @__current_exception  ; bound check
  %t92 = load ptr, ptr @__pending_detail
  store ptr %t92, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L204:
  invoke void @sparrow__sqlite__bind_null_s3895326050(ptr %todos_s13303, i32 %t84)
          to label %L205 unwind label %L192
L205:
  br label %L199
  ; -- alternative #2 body (L201)
L201:
  ; [todo_pages.adb:72:28]
  ; CALL Bind
  ; apply Bind (procedure)
  %t94 = add i32 0, 1
  %t97 = icmp sge i32 %t94, 1
  %t98 = icmp sle i32 %t94, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L207, label %L206, !prof !1
L206:
  %t100 = ptrtoint ptr @__exc.constraint_error to i64
  %t101 = inttoptr i64 %t100 to ptr
  store ptr %t101, ptr @__current_exception  ; bound check
  %t102 = load ptr, ptr @__pending_detail
  store ptr %t102, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L207:
  invoke void @sparrow__sqlite__bind_s4181353113(ptr %todos_s13303, i32 %t94, i8 0)
          to label %L208 unwind label %L192
L208:
  br label %L199
  ; -- alternative #3 body (L202)
L202:
  ; [todo_pages.adb:73:28]
  ; CALL Bind
  ; apply Bind (procedure)
  %t105 = add i32 0, 1
  %t108 = icmp sge i32 %t105, 1
  %t109 = icmp sle i32 %t105, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L210, label %L209, !prof !1
L209:
  %t111 = ptrtoint ptr @__exc.constraint_error to i64
  %t112 = inttoptr i64 %t111 to ptr
  store ptr %t112, ptr @__current_exception  ; bound check
  %t113 = load ptr, ptr @__pending_detail
  store ptr %t113, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L210:
  invoke void @sparrow__sqlite__bind_s4181353113(ptr %todos_s13303, i32 %t105, i8 1)
          to label %L211 unwind label %L192
L211:
  br label %L199
  ; -- END CASE (L199)
L199:
  ; [todo_pages.adb:75:7]
  ; CALL Add_Statement_Rows
  ; apply Add_Statement_Rows (procedure)
  %t116 = getelementptr [5 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd12, 1
  invoke void @todo_pages__add_statement_rows_s2286823457(ptr %data_s13300, {ptr, ptr} %fat.118, ptr %todos_s13303, i32 0)
          to label %L212 unwind label %L192
L212:
  ; [todo_pages.adb:77:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t123 = getelementptr [48 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %t123, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr @.bnd13, 1
  %t126 = getelementptr [52 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd14, 1
  %a.bounds.129 = extractvalue {ptr, ptr} %fat.125, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %a.data.134 = extractvalue {ptr, ptr} %fat.125, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %a.data.140 = extractvalue {ptr, ptr} %fat.128, 0
  %t141 = sext i32 %a1.first.131 to i64
  %t142 = sext i32 %a1.last.133 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = sext i32 %a1.first.137 to i64
  %t148 = sext i32 %a1.last.139 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = add i64 %t146, %t152
  %t154 = icmp eq i64 %t146, 0
  %t155 = select i1 %t154, i32 %a1.first.137, i32 %a1.first.131  ; result low (null-left → right's low)
  %t156 = sext i32 %t155 to i64
  %t157 = add i64 %t156, %t153
  %t158 = sub i64 %t157, 1  ; low + total_len - 1
  %t159 = sext i32 %a1.last.139 to i64
  %t160 = select i1 %t154, i64 %t159, i64 %t158  ; result high (null-left → right's high)
  %t161 = icmp ne i64 %t153, 0
  %t163 = sext i32 2147483647 to i64
  %t164 = icmp sgt i64 %t160, %t163
  %t165 = and i1 %t164, %t161  ; upper-bound check (non-null result)
  br i1 %t165, label %L213, label %L214, !prof !0
L213:
  %t166 = ptrtoint ptr @__exc.constraint_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L214:
  %a.block.bytes.169 = add i64 %t153, 8  ; bounds and elements together
  %a.bounds.170 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.169)
          to label %L215 unwind label %L192
L215:
  %a.data.171 = getelementptr i8, ptr %a.bounds.170, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.171, ptr %a.data.134, i64 %t146, i1 false)
  %t172 = getelementptr i8, ptr %a.data.171, i64 %t146
  call void @llvm.memcpy.p0.p0.i64(ptr %t172, ptr %a.data.140, i64 %t152, i1 false)
  %t173 = trunc i64 %t160 to i32
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.170, i32 0
  store i32 %t155, ptr %a1.first.addr.174
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.170, i32 1
  store i32 %t173, ptr %a1.last.addr.175
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %a.data.171, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr %a.bounds.170, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %db_s13301, ptr %counts_s13304, {ptr, ptr} %fat.177)
          to label %L216 unwind label %L192
L216:
  ; [todo_pages.adb:79:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t179 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %counts_s13304)
          to label %L218 unwind label %L192
L218:
  %t180 = icmp ne i8 %t179, 0
  br i1 %t180, label %L219, label %L220  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L219:
  ; [todo_pages.adb:80:10]
  ; CALL Set
  ; apply Set (procedure)
  %t182 = getelementptr [4 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.183 = insertvalue {ptr, ptr} undef, ptr %t182, 0
  %fat.184 = insertvalue {ptr, ptr} %fat.data.183, ptr @.bnd15, 1
  ; apply Integer_Value (function)
  %t186 = getelementptr [4 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %t186, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr @.bnd16, 1
  %t189 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %counts_s13304, {ptr, ptr} %fat.188)
          to label %L221 unwind label %L192
L221:
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s13300, {ptr, ptr} %fat.184, i64 %t189, i32 0)
          to label %L222 unwind label %L192
L222:
  ; [todo_pages.adb:81:10]
  ; CALL Set
  ; apply Set (procedure)
  %t192 = getelementptr [8 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.193 = insertvalue {ptr, ptr} undef, ptr %t192, 0
  %fat.194 = insertvalue {ptr, ptr} %fat.data.193, ptr @.bnd17, 1
  ; apply Integer_Value (function)
  %t196 = getelementptr [8 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.197 = insertvalue {ptr, ptr} undef, ptr %t196, 0
  %fat.198 = insertvalue {ptr, ptr} %fat.data.197, ptr @.bnd18, 1
  %t199 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %counts_s13304, {ptr, ptr} %fat.198)
          to label %L223 unwind label %L192
L223:
  %t200 = add i32 0, 0
  %t202 = sext i32 %t200 to i64
  %t201 = icmp sgt i64 %t199, %t202
  %t203 = zext i1 %t201 to i8
  invoke void @sparrow__templates__bindings__set_s3984935922(ptr %data_s13300, {ptr, ptr} %fat.194, i8 %t203, i32 0)
          to label %L224 unwind label %L192
L224:
  br label %L217
L220:
  br label %L217
  ; -- END IF
L217:
  ; [todo_pages.adb:84:7]
  ; CALL Set
  ; apply Set (procedure)
  %t206 = getelementptr [6 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr @.bnd19, 1
  ; [todo_pages.adb:84:29]
  ; CASE expression
  ; -- evaluate selecting expression
  %t209 = load i8, ptr %shown_s13302, !range !8
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t209, label %L226 [ i8 0, label %L227 i8 1, label %L228 i8 2, label %L229 ]
  ; -- CASE expression alternatives
L227:
  %t210 = getelementptr [3 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.211 = insertvalue {ptr, ptr} undef, ptr %t210, 0
  %fat.212 = insertvalue {ptr, ptr} %fat.data.211, ptr @.bnd20, 1
  br label %L230
L230:
  br label %L225
L228:
  %t213 = getelementptr [6 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd21, 1
  br label %L231
L231:
  br label %L225
L229:
  %t216 = getelementptr [4 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.217 = insertvalue {ptr, ptr} undef, ptr %t216, 0
  %fat.218 = insertvalue {ptr, ptr} %fat.data.217, ptr @.bnd22, 1
  br label %L232
L232:
  br label %L225
L226:
  %t219 = ptrtoint ptr @__exc.constraint_error to i64
  %t220 = inttoptr i64 %t219 to ptr
  store ptr %t220, ptr @__current_exception  ; case expression: no alternative covers the selecting expression
  %t221 = load ptr, ptr @__pending_detail
  store ptr %t221, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L191
L225:
  %t222 = phi {ptr, ptr} [ %fat.212, %L230 ], [ %fat.215, %L231 ], [ %fat.218, %L232 ]
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s13300, {ptr, ptr} %fat.208, {ptr, ptr} %t222, i32 0)
          to label %L233 unwind label %L192
L233:
  ; [todo_pages.adb:85:7]
  ; CALL Set
  ; apply Set (procedure)
  %t225 = getelementptr [10 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.226 = insertvalue {ptr, ptr} undef, ptr %t225, 0
  %fat.227 = insertvalue {ptr, ptr} %fat.data.226, ptr @.bnd23, 1
  %t228 = load i8, ptr %shown_s13302, !range !8
  %t230 = icmp eq i8 %t228, 0
  %t231 = zext i1 %t230 to i8
  invoke void @sparrow__templates__bindings__set_s3984935922(ptr %data_s13300, {ptr, ptr} %fat.227, i8 %t231, i32 0)
          to label %L234 unwind label %L192
L234:
  ; [todo_pages.adb:86:7]
  ; CALL Set
  ; apply Set (procedure)
  %t234 = getelementptr [13 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.235 = insertvalue {ptr, ptr} undef, ptr %t234, 0
  %fat.236 = insertvalue {ptr, ptr} %fat.data.235, ptr @.bnd24, 1
  %t237 = load i8, ptr %shown_s13302, !range !8
  %t239 = icmp eq i8 %t237, 1
  %t240 = zext i1 %t239 to i8
  invoke void @sparrow__templates__bindings__set_s3984935922(ptr %data_s13300, {ptr, ptr} %fat.236, i8 %t240, i32 0)
          to label %L235 unwind label %L192
L235:
  ; [todo_pages.adb:87:7]
  ; CALL Set
  ; apply Set (procedure)
  %t243 = getelementptr [11 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %t243, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr @.bnd25, 1
  %t246 = load i8, ptr %shown_s13302, !range !8
  %t248 = icmp eq i8 %t246, 2
  %t249 = zext i1 %t248 to i8
  invoke void @sparrow__templates__bindings__set_s3984935922(ptr %data_s13300, {ptr, ptr} %fat.245, i8 %t249, i32 0)
          to label %L236 unwind label %L192
L236:
  br label %L237
L192:
  %t251 = landingpad { ptr, i32 }
          cleanup
  br label %L191
L190:
  %t252 = call i64 @__ada_current_exception()
  %t253 = load ptr, ptr @__reported_detail
  %t254 = call ptr @__ada_master_current()
  store ptr %t254, ptr %t255
  br label %L238
L240:
  %t256 = load ptr, ptr %t255
  call void @__ada_master_unwind(ptr %t256)
  br label %L239
L238:
  br label %L242
L242:
  %t257 = load i32, ptr %t7
  switch i32 %t257, label %L243 [ i32 1, label %L244 i32 2, label %L245 ]
L245:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %counts_s13304)
          to label %L246 unwind label %L241
L246:
  br label %L242
L244:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %todos_s13303)
          to label %L247 unwind label %L241
L247:
  br label %L242
L241:
  %t262 = landingpad { ptr, i32 }
          cleanup
  br label %L240
L239:
  store i8 1, ptr @__finalize_failed
  br label %L242
L243:
  %t263 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t264 = icmp ne i8 %t263, 0
  br i1 %t264, label %L248, label %L249, !prof !0
L248:
  br label %L250
L250:
  %t265 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t265)  ; a Finalize propagated an exception
  unreachable
L249:
  store ptr %t253, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t252)  ; propagates after finalization
  unreachable
L237:
  %t266 = call ptr @__ada_master_current()
  store ptr %t266, ptr %t267
  br label %L251
L253:
  %t268 = load ptr, ptr %t267
  call void @__ada_master_unwind(ptr %t268)
  br label %L252
L251:
  br label %L255
L255:
  %t269 = load i32, ptr %t7
  switch i32 %t269, label %L256 [ i32 1, label %L257 i32 2, label %L258 ]
L258:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %counts_s13304)
          to label %L259 unwind label %L254
L259:
  br label %L255
L257:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %todos_s13303)
          to label %L260 unwind label %L254
L260:
  br label %L255
L254:
  %t274 = landingpad { ptr, i32 }
          cleanup
  br label %L253
L252:
  store i8 1, ptr @__finalize_failed
  br label %L255
L256:
  %t275 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t276 = icmp ne i8 %t275, 0
  br i1 %t276, label %L261, label %L262, !prof !0
L261:
  br label %L250  ; a Finalize propagated an exception
L262:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Render
  ; [todo_pages.adb:91:4]
; ============================================================
define void @todo_pages__render_s4282715745(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1, ptr nonnull readonly dereferenceable(28) %p2) {
entry:
  %name_s13307 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %found_s13309 = alloca i8, align 4
  %t14 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L264, label %L263, !prof !1  ; stack extent probe
L263:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L264
L264:
  %response_s13306 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s13307
  %data_s13308 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [todo_pages.adb:92:7]
  ; VAR Found : i8
  ; [todo_pages.adb:94:7]
  ; CALL Render
  ; apply Render (procedure)
  %t8 = load {ptr, ptr}, ptr %name_s13307
  ; apply Source (function)
  %t10 = call ptr @sparrow__templates__bindings__source_s2185807151(ptr %data_s13308)
  %t12 = getelementptr i8, ptr %response_s13306, i64 23  ; field
  %t15 = load i8, ptr %found_s13309
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__templates__render_s4139482953(ptr @todo_pages__views, {ptr, ptr} %t8, ptr %t10, ptr %t12, ptr %t14)
  %t16 = load i8, ptr %t14  ; copy-out
  %t19 = sext i8 %t16 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 1
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L266, label %L265, !prof !1
L265:
  br label %L267
L267:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L266:
  store i8 %t16, ptr %found_s13309  ; OUT param copy-back
  ; [todo_pages.adb:95:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load i8, ptr %found_s13309
  %t26 = icmp ne i8 %t24, 0
  %t27 = xor i1 %t26, 1
  %t25 = zext i1 %t27 to i8
  %t28 = icmp ne i8 %t25, 0
  br i1 %t28, label %L269, label %L270  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L269:
  ; [todo_pages.adb:96:10]
  ; RAISE program_error
  ; apply To_String (function)
  %t29 = getelementptr [12 x i8], ptr @.str26, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd26, 1
  %t32 = load {ptr, ptr}, ptr %name_s13307
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.39 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %a.data.44 = extractvalue {ptr, ptr} %t32, 0
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = sext i32 %a1.first.41 to i64
  %t52 = sext i32 %a1.last.43 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = add i64 %t50, %t56
  %t58 = icmp eq i64 %t50, 0
  %t59 = select i1 %t58, i32 %a1.first.41, i32 %a1.first  ; result low (null-left → right's low)
  %t60 = sext i32 %t59 to i64
  %t61 = add i64 %t60, %t57
  %t62 = sub i64 %t61, 1  ; low + total_len - 1
  %t63 = sext i32 %a1.last.43 to i64
  %t64 = select i1 %t58, i64 %t63, i64 %t62  ; result high (null-left → right's high)
  %t65 = icmp ne i64 %t57, 0
  %t67 = sext i32 2147483647 to i64
  %t68 = icmp sgt i64 %t64, %t67
  %t69 = and i1 %t68, %t65  ; upper-bound check (non-null result)
  br i1 %t69, label %L271, label %L272, !prof !0
L271:
  br label %L267  ; catenation result upper bound exceeds index subtype
L272:
  %a.block.bytes = add i64 %t57, 8  ; bounds and elements together
  %a.bounds.71 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.72 = getelementptr i8, ptr %a.bounds.71, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.72, ptr %a.data, i64 %t50, i1 false)
  %t73 = getelementptr i8, ptr %a.data.72, i64 %t50
  call void @llvm.memcpy.p0.p0.i64(ptr %t73, ptr %a.data.44, i64 %t56, i1 false)
  %t74 = trunc i64 %t64 to i32
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  store i32 %t59, ptr %a1.first.addr.75
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  store i32 %t74, ptr %a1.last.addr.76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %a.data.72, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr %a.bounds.71, 1
  %t79 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.78)
  call void @__ada_pend_message({ptr, ptr} %t79)
  %t80 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t80)  ; raise statement
  unreachable
L270:
  br label %L268
  ; -- END IF
L268:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send_List
  ; [todo_pages.adb:101:4]
; ============================================================
define void @todo_pages__send_list_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %data_s13313 = alloca [28 x i8], align 8  ; record type
  %t30 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t69 = alloca ptr
  %t79 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L274, label %L273, !prof !1  ; stack extent probe
L273:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L274
L274:
  %request_s13311 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13312 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L275
L277:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L276
L275:
  ; [todo_pages.adb:102:7]
  ; VAR Data : ptr
  %t11 = getelementptr i8, ptr %data_s13313, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 28, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %data_s13313, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L280, label %L279, !prof !1
L279:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L277
L280:
  %t22 = getelementptr i8, ptr %t12, i64 20  ; Total default
  store i32 %t13, ptr %t22
  %t24 = getelementptr i8, ptr %t12, i64 24  ; Scope_Total default
  store i32 0, ptr %t24
  %t25 = getelementptr i8, ptr %t12, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t25  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s13313)
          to label %L281 unwind label %L278
L281:
  store i32 1, ptr %t7
  ; [todo_pages.adb:104:7]
  ; CALL Bind_Todos
  ; apply Bind_Todos (procedure)
  ; apply Worker_Database (function)
  %t29 = add i32 1, 0  ; static level of the master in hand
  store i32 %t29, ptr %t30
  %t31 = getelementptr i8, ptr %t30, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t31  ; nothing handed over yet
  %t32 = add i32 1, 0  ; static level of the master in hand
  %t33 = add i32 %t32, 1  ; the callee's activation level
  %t34 = invoke ptr @todo_pages__worker_database_s2882134856(ptr %request_s13311, i32 %t33, ptr %t30)
          to label %L282 unwind label %L278
L282:
  %t35 = load i32, ptr %t30  ; the level of the value it returned
  %t36 = getelementptr i8, ptr %t30, i64 8  ; the coextensions a result hands over
  %t37 = load i64, ptr %t36  ; the coextensions it handed over
  %t38 = getelementptr i8, ptr %t34, i64 0  ; field
  %t39 = load ptr, ptr %t38  ; .Element
  %t40 = icmp eq ptr %t39, null
  br i1 %t40, label %L283, label %L284, !prof !0
L283:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  %t42 = inttoptr i64 %t41 to ptr
  store ptr %t42, ptr @__current_exception  ; access check (null dereference)
  %t43 = load ptr, ptr @__pending_detail
  store ptr %t43, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L277
L284:
  ; apply Filter_Of (function)
  %t45 = invoke i8 @todo_pages__filter_of_s4130195085(ptr %request_s13311)
          to label %L285 unwind label %L278
L285:
  invoke void @todo_pages__bind_todos_s2697577769(ptr %data_s13313, ptr %t39, i8 %t45)
          to label %L286 unwind label %L278
L286:
  ; [todo_pages.adb:105:7]
  ; CALL Set
  ; apply Set (procedure)
  %t47 = getelementptr [3 x i8], ptr @.str27, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd27, 1
  invoke void @sparrow__templates__bindings__set_s3984935922(ptr %data_s13313, {ptr, ptr} %fat, i8 1, i32 0)
          to label %L287 unwind label %L278
L287:
  ; [todo_pages.adb:106:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t54 = load {ptr, ptr}, ptr @sparrow__http__text_html
  invoke void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s13312, i16 200, {ptr, ptr} %t54)
          to label %L288 unwind label %L278
L288:
  ; [todo_pages.adb:107:7]
  ; CALL Render
  ; apply Render (procedure)
  %t56 = getelementptr [4 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd28, 1
  invoke void @todo_pages__render_s4282715745(ptr %response_s13312, {ptr, ptr} %fat.58, ptr %data_s13313)
          to label %L289 unwind label %L278
L289:
  ; [todo_pages.adb:108:7]
  ; CALL Render
  ; apply Render (procedure)
  %t61 = getelementptr [6 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr @.bnd29, 1
  invoke void @todo_pages__render_s4282715745(ptr %response_s13312, {ptr, ptr} %fat.63, ptr %data_s13313)
          to label %L290 unwind label %L278
L290:
  br label %L291
L278:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L277
L276:
  %t66 = call i64 @__ada_current_exception()
  %t67 = load ptr, ptr @__reported_detail
  %t68 = call ptr @__ada_master_current()
  store ptr %t68, ptr %t69
  br label %L292
L294:
  %t70 = load ptr, ptr %t69
  call void @__ada_master_unwind(ptr %t70)
  br label %L293
L292:
  br label %L296
L296:
  %t71 = load i32, ptr %t7
  switch i32 %t71, label %L297 [ i32 1, label %L298 ]
L298:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s13313)
          to label %L299 unwind label %L295
L299:
  br label %L296
L295:
  %t74 = landingpad { ptr, i32 }
          cleanup
  br label %L294
L293:
  store i8 1, ptr @__finalize_failed
  br label %L296
L297:
  %t75 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L300, label %L301, !prof !0
L300:
  br label %L302
L302:
  %t77 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t77)  ; a Finalize propagated an exception
  unreachable
L301:
  store ptr %t67, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t66)  ; propagates after finalization
  unreachable
L291:
  %t78 = call ptr @__ada_master_current()
  store ptr %t78, ptr %t79
  br label %L303
L305:
  %t80 = load ptr, ptr %t79
  call void @__ada_master_unwind(ptr %t80)
  br label %L304
L303:
  br label %L307
L307:
  %t81 = load i32, ptr %t7
  switch i32 %t81, label %L308 [ i32 1, label %L309 ]
L309:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s13313)
          to label %L310 unwind label %L306
L310:
  br label %L307
L306:
  %t84 = landingpad { ptr, i32 }
          cleanup
  br label %L305
L304:
  store i8 1, ptr @__finalize_failed
  br label %L307
L308:
  %t85 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L311, label %L312, !prof !0
L311:
  br label %L302  ; a Finalize propagated an exception
L312:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION From_Our_Page
  ; [todo_pages.adb:112:4]
; ============================================================
define i8 @todo_pages__from_our_page_s4048297390(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ours_s13317 = alloca i8, align 4
  %t43 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L314, label %L313, !prof !1  ; stack extent probe
L313:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L314
L314:
  %request_s13315 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13316 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [todo_pages.adb:113:7]
  ; CONST Ours : i8
  ; apply Header (function)
  %t8 = getelementptr [16 x i8], ptr @.str30, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd30, 1
  %t11 = call {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s13315, {ptr, ptr} %fat)
  %t12 = getelementptr [4 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd31, 1
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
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
  %a.bounds.26 = extractvalue {ptr, ptr} %fat.14, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %t31 = sext i32 %a1.first.28 to i64
  %t32 = sext i32 %a1.last.30 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = icmp eq i64 %t25, %t36
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.data.39 = extractvalue {ptr, ptr} %fat.14, 0
  %t40 = icmp eq i64 %t25, 0
  %t41 = icmp eq i64 %t36, 0
  %t42 = and i1 %t40, %t41
  store i1 %t37, ptr %t43
  br i1 %t37, label %L315, label %L316
L315:
  %t44 = call i32 @memcmp (ptr %a.data, ptr %a.data.39, i64 %t25)
  %t45 = icmp eq i32 %t44, 0
  store i1 %t45, ptr %t43
  br label %L316
L316:
  %t46 = load i1, ptr %t43
  %t47 = or i1 %t42, %t46
  %t48 = zext i1 %t47 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t48, ptr %ours_s13317
  ; [todo_pages.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t49 = load i8, ptr %ours_s13317
  %t51 = icmp ne i8 %t49, 0
  %t52 = xor i1 %t51, 1
  %t50 = zext i1 %t52 to i8
  %t53 = icmp ne i8 %t50, 0
  br i1 %t53, label %L318, label %L319  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L318:
  ; [todo_pages.adb:116:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__responses__fail_s3285478788(ptr %response_s13316, i16 403)
  br label %L317
L319:
  br label %L317
  ; -- END IF
L317:
  ; [todo_pages.adb:118:7]
  ; RETURN from From_Our_Page
  %t56 = load i8, ptr %ours_s13317
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t56
}


; ============================================================
; PROCEDURE Change_One
  ; [todo_pages.adb:122:4]
; ============================================================
define void @todo_pages__change_one_s3682481583(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1, {ptr, ptr} %p2) personality ptr @__ada_personality {
entry:
  %sql_s13321 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %change_s13322 = alloca [13 x i8], align 8  ; record type
  %t24 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t64 = alloca ptr
  %t74 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L321, label %L320, !prof !1  ; stack extent probe
L320:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L321
L321:
  %request_s13319 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13320 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %sql_s13321
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L322
L324:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L323
L322:
  ; [todo_pages.adb:125:7]
  ; VAR Change : ptr
  %t11 = getelementptr i8, ptr %change_s13322, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 13, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %change_s13322, i64 0
  %t14 = getelementptr i8, ptr %t12, i64 4  ; Handle default
  store i64 0, ptr %t14
  %t16 = getelementptr i8, ptr %t12, i64 12  ; Has_Row default
  store i8 0, ptr %t16
  invoke void @sparrow__sqlite__statement.initialize(ptr %change_s13322)
          to label %L326 unwind label %L325
L326:
  store i32 1, ptr %t7
  ; [todo_pages.adb:127:7]
  ; IF statement
  ; -- evaluate condition
  ; apply From_Our_Page (function)
  %t20 = invoke i8 @todo_pages__from_our_page_s4048297390(ptr %request_s13319, ptr %response_s13320)
          to label %L328 unwind label %L325
L328:
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L329, label %L330  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L329:
  ; [todo_pages.adb:128:10]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t23 = add i32 1, 0  ; static level of the master in hand
  store i32 %t23, ptr %t24
  %t25 = getelementptr i8, ptr %t24, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t25  ; nothing handed over yet
  %t26 = add i32 1, 0  ; static level of the master in hand
  %t27 = add i32 %t26, 1  ; the callee's activation level
  %t28 = invoke ptr @todo_pages__worker_database_s2882134856(ptr %request_s13319, i32 %t27, ptr %t24)
          to label %L331 unwind label %L325
L331:
  %t29 = load i32, ptr %t24  ; the level of the value it returned
  %t30 = getelementptr i8, ptr %t24, i64 8  ; the coextensions a result hands over
  %t31 = load i64, ptr %t30  ; the coextensions it handed over
  %t32 = getelementptr i8, ptr %t28, i64 0  ; field
  %t33 = load ptr, ptr %t32  ; .Element
  %t34 = icmp eq ptr %t33, null
  br i1 %t34, label %L332, label %L333, !prof !0
L332:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; access check (null dereference)
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L324
L333:
  %t39 = load {ptr, ptr}, ptr %sql_s13321
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t33, ptr %change_s13322, {ptr, ptr} %t39)
          to label %L334 unwind label %L325
L334:
  ; [todo_pages.adb:129:10]
  ; CALL Bind
  ; apply Bind (procedure)
  %t41 = add i32 0, 1
  %t44 = icmp sge i32 %t41, 1
  %t45 = icmp sle i32 %t41, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L336, label %L335, !prof !1
L335:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; bound check
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L324
L336:
  ; apply Integer_Parameter (function)
  %t51 = getelementptr [2 x i8], ptr @.str32, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd32, 1
  %t54 = add i32 0, 0
  %t55 = sext i32 %t54 to i64
  %t56 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s13319, {ptr, ptr} %fat, i64 %t55)
          to label %L337 unwind label %L325
L337:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %change_s13322, i32 %t41, i64 %t56)
          to label %L338 unwind label %L325
L338:
  ; [todo_pages.adb:130:10]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %change_s13322)
          to label %L339 unwind label %L325
L339:
  ; [todo_pages.adb:131:10]
  ; CALL Send_List
  ; apply Send_List (procedure)
  invoke void @todo_pages__send_list_s2983952399(ptr %request_s13319, ptr %response_s13320)
          to label %L340 unwind label %L325
L340:
  br label %L327
L330:
  br label %L327
  ; -- END IF
L327:
  br label %L341
L325:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L324
L323:
  %t61 = call i64 @__ada_current_exception()
  %t62 = load ptr, ptr @__reported_detail
  %t63 = call ptr @__ada_master_current()
  store ptr %t63, ptr %t64
  br label %L342
L344:
  %t65 = load ptr, ptr %t64
  call void @__ada_master_unwind(ptr %t65)
  br label %L343
L342:
  br label %L346
L346:
  %t66 = load i32, ptr %t7
  switch i32 %t66, label %L347 [ i32 1, label %L348 ]
L348:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %change_s13322)
          to label %L349 unwind label %L345
L349:
  br label %L346
L345:
  %t69 = landingpad { ptr, i32 }
          cleanup
  br label %L344
L343:
  store i8 1, ptr @__finalize_failed
  br label %L346
L347:
  %t70 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t71 = icmp ne i8 %t70, 0
  br i1 %t71, label %L350, label %L351, !prof !0
L350:
  br label %L352
L352:
  %t72 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t72)  ; a Finalize propagated an exception
  unreachable
L351:
  store ptr %t62, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t61)  ; propagates after finalization
  unreachable
L341:
  %t73 = call ptr @__ada_master_current()
  store ptr %t73, ptr %t74
  br label %L353
L355:
  %t75 = load ptr, ptr %t74
  call void @__ada_master_unwind(ptr %t75)
  br label %L354
L353:
  br label %L357
L357:
  %t76 = load i32, ptr %t7
  switch i32 %t76, label %L358 [ i32 1, label %L359 ]
L359:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %change_s13322)
          to label %L360 unwind label %L356
L360:
  br label %L357
L356:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L355
L354:
  store i8 1, ptr @__finalize_failed
  br label %L357
L358:
  %t80 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L361, label %L362, !prof !0
L361:
  br label %L352  ; a Finalize propagated an exception
L362:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Home
  ; [todo_pages.adb:138:4]
; ============================================================
define void @todo_pages__home_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %data_s13325 = alloca [28 x i8], align 8  ; record type
  %t30 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t58 = alloca ptr
  %t68 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L364, label %L363, !prof !1  ; stack extent probe
L363:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L364
L364:
  %request_s13323 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13324 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L365
L367:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L366
L365:
  ; [todo_pages.adb:139:7]
  ; VAR Data : ptr
  %t11 = getelementptr i8, ptr %data_s13325, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 28, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %data_s13325, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L370, label %L369, !prof !1
L369:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L367
L370:
  %t22 = getelementptr i8, ptr %t12, i64 20  ; Total default
  store i32 %t13, ptr %t22
  %t24 = getelementptr i8, ptr %t12, i64 24  ; Scope_Total default
  store i32 0, ptr %t24
  %t25 = getelementptr i8, ptr %t12, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t25  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s13325)
          to label %L371 unwind label %L368
L371:
  store i32 1, ptr %t7
  ; [todo_pages.adb:141:7]
  ; CALL Bind_Todos
  ; apply Bind_Todos (procedure)
  ; apply Worker_Database (function)
  %t29 = add i32 1, 0  ; static level of the master in hand
  store i32 %t29, ptr %t30
  %t31 = getelementptr i8, ptr %t30, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t31  ; nothing handed over yet
  %t32 = add i32 1, 0  ; static level of the master in hand
  %t33 = add i32 %t32, 1  ; the callee's activation level
  %t34 = invoke ptr @todo_pages__worker_database_s2882134856(ptr %request_s13323, i32 %t33, ptr %t30)
          to label %L372 unwind label %L368
L372:
  %t35 = load i32, ptr %t30  ; the level of the value it returned
  %t36 = getelementptr i8, ptr %t30, i64 8  ; the coextensions a result hands over
  %t37 = load i64, ptr %t36  ; the coextensions it handed over
  %t38 = getelementptr i8, ptr %t34, i64 0  ; field
  %t39 = load ptr, ptr %t38  ; .Element
  %t40 = icmp eq ptr %t39, null
  br i1 %t40, label %L373, label %L374, !prof !0
L373:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  %t42 = inttoptr i64 %t41 to ptr
  store ptr %t42, ptr @__current_exception  ; access check (null dereference)
  %t43 = load ptr, ptr @__pending_detail
  store ptr %t43, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L367
L374:
  ; apply Filter_Of (function)
  %t45 = invoke i8 @todo_pages__filter_of_s4130195085(ptr %request_s13323)
          to label %L375 unwind label %L368
L375:
  invoke void @todo_pages__bind_todos_s2697577769(ptr %data_s13325, ptr %t39, i8 %t45)
          to label %L376 unwind label %L368
L376:
  ; [todo_pages.adb:142:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t48 = load {ptr, ptr}, ptr @sparrow__http__text_html
  invoke void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s13324, i16 200, {ptr, ptr} %t48)
          to label %L377 unwind label %L368
L377:
  ; [todo_pages.adb:143:7]
  ; CALL Render
  ; apply Render (procedure)
  %t50 = getelementptr [4 x i8], ptr @.str33, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd33, 1
  invoke void @todo_pages__render_s4282715745(ptr %response_s13324, {ptr, ptr} %fat, ptr %data_s13325)
          to label %L378 unwind label %L368
L378:
  br label %L379
L368:
  %t54 = landingpad { ptr, i32 }
          cleanup
  br label %L367
L366:
  %t55 = call i64 @__ada_current_exception()
  %t56 = load ptr, ptr @__reported_detail
  %t57 = call ptr @__ada_master_current()
  store ptr %t57, ptr %t58
  br label %L380
L382:
  %t59 = load ptr, ptr %t58
  call void @__ada_master_unwind(ptr %t59)
  br label %L381
L380:
  br label %L384
L384:
  %t60 = load i32, ptr %t7
  switch i32 %t60, label %L385 [ i32 1, label %L386 ]
L386:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s13325)
          to label %L387 unwind label %L383
L387:
  br label %L384
L383:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L382
L381:
  store i8 1, ptr @__finalize_failed
  br label %L384
L385:
  %t64 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L388, label %L389, !prof !0
L388:
  br label %L390
L390:
  %t66 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t66)  ; a Finalize propagated an exception
  unreachable
L389:
  store ptr %t56, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t55)  ; propagates after finalization
  unreachable
L379:
  %t67 = call ptr @__ada_master_current()
  store ptr %t67, ptr %t68
  br label %L391
L393:
  %t69 = load ptr, ptr %t68
  call void @__ada_master_unwind(ptr %t69)
  br label %L392
L391:
  br label %L395
L395:
  %t70 = load i32, ptr %t7
  switch i32 %t70, label %L396 [ i32 1, label %L397 ]
L397:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s13325)
          to label %L398 unwind label %L394
L398:
  br label %L395
L394:
  %t73 = landingpad { ptr, i32 }
          cleanup
  br label %L393
L392:
  store i8 1, ptr @__finalize_failed
  br label %L395
L396:
  %t74 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L399, label %L400, !prof !0
L399:
  br label %L390  ; a Finalize propagated an exception
L400:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE List
  ; [todo_pages.adb:146:4]
; ============================================================
define void @todo_pages__list_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L402, label %L401, !prof !1  ; stack extent probe
L401:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L402
L402:
  %request_s13326 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13327 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [todo_pages.adb:146:4]
  ; CALL Send_List
  ; apply Send_List (procedure)
  call void @todo_pages__send_list_s2983952399(ptr %request_s13326, ptr %response_s13327)
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [todo_pages.adb:149:4]
; ============================================================
define void @todo_pages__add_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %title_s13330 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %insert_s13331 = alloca [13 x i8], align 8  ; record type
  %t97 = alloca ptr
  %t139 = alloca ptr
  %t153 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t189 = alloca ptr
  %t199 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L404, label %L403, !prof !1  ; stack extent probe
L403:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L404
L404:
  %request_s13328 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13329 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L405
L407:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L406
L405:
  ; [todo_pages.adb:150:7]
  ; CONST Title : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  ; apply Trim (function)
  ; apply Str (type conversion)
  ; apply Form_Text (function)
  %t12 = getelementptr [5 x i8], ptr @.str34, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd34, 1
  %t15 = getelementptr [0 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd35, 1
  %t18 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s13328, {ptr, ptr} %fat, {ptr, ptr} %fat.17)
          to label %L409 unwind label %L408
L409:
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = icmp sle i32 %a1.first, %a1.last
  %t27 = icmp slt i32 %a1.first, 1
  %t28 = icmp sgt i32 %a1.first, 2147483647
  %t29 = or i1 %t27, %t28  ; low bound outside index subtype
  %t30 = icmp slt i32 %a1.last, 1
  %t31 = icmp sgt i32 %a1.last, 2147483647
  %t32 = or i1 %t30, %t31  ; high bound outside index subtype
  %t33 = or i1 %t29, %t32
  %t34 = and i1 %t26, %t33  ; non-null dim bound outside index subtype
  br i1 %t34, label %L410, label %L411, !prof !0
L410:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; array bound outside target index subtype
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L411:
  %t39 = invoke {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %t18, i8 2)
          to label %L412 unwind label %L408
L412:
  %a.bounds.40 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t47 = icmp sle i32 %a1.first.42, %a1.last.44
  %t48 = icmp slt i32 %a1.first.42, 1
  %t49 = icmp sgt i32 %a1.first.42, 2147483647
  %t50 = or i1 %t48, %t49  ; low bound outside index subtype
  %t51 = icmp slt i32 %a1.last.44, 1
  %t52 = icmp sgt i32 %a1.last.44, 2147483647
  %t53 = or i1 %t51, %t52  ; high bound outside index subtype
  %t54 = or i1 %t50, %t53
  %t55 = and i1 %t47, %t54  ; non-null dim bound outside index subtype
  br i1 %t55, label %L413, label %L414, !prof !0
L413:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; array bound outside target index subtype
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L414:
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = sext i32 %a1.first.62 to i64
  %t66 = sext i32 %a1.last.64 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %stack.now.71 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.72 = ptrtoint ptr %stack.now.71 to i64
  %frame.reaches = sub i64 %stack.now.addr.72, %t70  ; where this frame reaches
  %stack.floor.74 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.75 = icmp ugt i64 %frame.reaches, %stack.floor.74
  br i1 %stack.fits.75, label %L416, label %L415, !prof !1  ; stack extent probe
L415:
  invoke void @__ada_stack_check(i64 %t70)  ; storage exhaustion check
          to label %L417 unwind label %L408
L417:
  br label %L416
L416:
  %t76 = alloca i8, i64 %t70, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t76)
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data, i64 %t70, i1 false)
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.62, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.64, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.81, ptr %title_s13330
  ; [todo_pages.adb:152:7]
  ; VAR Insert : ptr
  %t82 = getelementptr i8, ptr %insert_s13331, i64 0
  call void @llvm.memset.p0.i64(ptr %t82, i8 0, i64 13, i1 false)  ; cleared
  %t83 = getelementptr i8, ptr %insert_s13331, i64 0
  %t85 = getelementptr i8, ptr %t83, i64 4  ; Handle default
  store i64 0, ptr %t85
  %t87 = getelementptr i8, ptr %t83, i64 12  ; Has_Row default
  store i8 0, ptr %t87
  invoke void @sparrow__sqlite__statement.initialize(ptr %insert_s13331)
          to label %L418 unwind label %L408
L418:
  store i32 1, ptr %t7
  ; [todo_pages.adb:154:7]
  ; IF statement
  ; -- evaluate condition
  ; apply From_Our_Page (function)
  %t91 = invoke i8 @todo_pages__from_our_page_s4048297390(ptr %request_s13328, ptr %response_s13329)
          to label %L420 unwind label %L408
L420:
  %t93 = icmp ne i8 %t91, 0
  %t94 = xor i1 %t93, 1
  %t92 = zext i1 %t94 to i8
  %t95 = icmp ne i8 %t92, 0
  br i1 %t95, label %L421, label %L422  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L421:
  ; [todo_pages.adb:155:10]
  ; RETURN from Add
  %t96 = call ptr @__ada_master_current()
  store ptr %t96, ptr %t97
  br label %L423
L425:
  %t98 = load ptr, ptr %t97
  call void @__ada_master_unwind(ptr %t98)
  br label %L424
L423:
  br label %L427
L427:
  %t99 = load i32, ptr %t7
  switch i32 %t99, label %L428 [ i32 1, label %L429 ]
L429:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13331)
          to label %L430 unwind label %L426
L430:
  br label %L427
L426:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L425
L424:
  store i8 1, ptr @__finalize_failed
  br label %L427
L428:
  %t103 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L431, label %L432, !prof !0
L431:
  %t105 = ptrtoint ptr @__exc.program_error to i64
  %t106 = inttoptr i64 %t105 to ptr
  store ptr %t106, ptr @__current_exception  ; a Finalize propagated an exception
  %t107 = load ptr, ptr @__pending_detail
  store ptr %t107, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L432:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [todo_pages.adb:156:7]
L422:
  %t110 = load {ptr, ptr}, ptr %title_s13330
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %t116 = sext i32 %a1.first.113 to i64
  %t117 = sext i32 %a1.last.115 to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = add i32 0, 1
  %t123 = add i32 0, 200
  %t124 = sext i32 %t122 to i64
  %t125 = sext i32 %t123 to i64
  %t126 = icmp sge i64 %t121, %t124
  %t127 = icmp sle i64 %t121, %t125
  %t128 = and i1 %t126, %t127
  %t129 = xor i1 %t128, 1
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br i1 %t131, label %L433, label %L434  ; ELSIF cond
L433:
  ; [todo_pages.adb:157:10]
  ; CALL Send
  ; apply Send (procedure)
  %t134 = getelementptr [34 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.135 = insertvalue {ptr, ptr} undef, ptr %t134, 0
  %fat.136 = insertvalue {ptr, ptr} %fat.data.135, ptr @.bnd36, 1
  %t137 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s13329, i16 422, {ptr, ptr} %fat.136, {ptr, ptr} %t137)
          to label %L435 unwind label %L408
L435:
  ; [todo_pages.adb:158:10]
  ; RETURN from Add
  %t138 = call ptr @__ada_master_current()
  store ptr %t138, ptr %t139
  br label %L436
L438:
  %t140 = load ptr, ptr %t139
  call void @__ada_master_unwind(ptr %t140)
  br label %L437
L436:
  br label %L440
L440:
  %t141 = load i32, ptr %t7
  switch i32 %t141, label %L441 [ i32 1, label %L442 ]
L442:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13331)
          to label %L443 unwind label %L439
L443:
  br label %L440
L439:
  %t144 = landingpad { ptr, i32 }
          cleanup
  br label %L438
L437:
  store i8 1, ptr @__finalize_failed
  br label %L440
L441:
  %t145 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L444, label %L445, !prof !0
L444:
  %t147 = ptrtoint ptr @__exc.program_error to i64
  %t148 = inttoptr i64 %t147 to ptr
  store ptr %t148, ptr @__current_exception  ; a Finalize propagated an exception
  %t149 = load ptr, ptr @__pending_detail
  store ptr %t149, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L445:
  %ss.mark.held.150 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.150)  ; leaving every secondary stack master
  ret void
L434:
  br label %L419
  ; -- END IF
L419:
  ; [todo_pages.adb:160:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t152 = add i32 1, 0  ; static level of the master in hand
  store i32 %t152, ptr %t153
  %t154 = getelementptr i8, ptr %t153, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t154  ; nothing handed over yet
  %t155 = add i32 1, 0  ; static level of the master in hand
  %t156 = add i32 %t155, 1  ; the callee's activation level
  %t157 = invoke ptr @todo_pages__worker_database_s2882134856(ptr %request_s13328, i32 %t156, ptr %t153)
          to label %L446 unwind label %L408
L446:
  %t158 = load i32, ptr %t153  ; the level of the value it returned
  %t159 = getelementptr i8, ptr %t153, i64 8  ; the coextensions a result hands over
  %t160 = load i64, ptr %t159  ; the coextensions it handed over
  %t161 = getelementptr i8, ptr %t157, i64 0  ; field
  %t162 = load ptr, ptr %t161  ; .Element
  %t163 = icmp eq ptr %t162, null
  br i1 %t163, label %L447, label %L448, !prof !0
L447:
  %t164 = ptrtoint ptr @__exc.constraint_error to i64
  %t165 = inttoptr i64 %t164 to ptr
  store ptr %t165, ptr @__current_exception  ; access check (null dereference)
  %t166 = load ptr, ptr @__pending_detail
  store ptr %t166, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L448:
  %t168 = getelementptr [37 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd37, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t162, ptr %insert_s13331, {ptr, ptr} %fat.170)
          to label %L449 unwind label %L408
L449:
  ; [todo_pages.adb:161:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t172 = add i32 0, 1
  %t175 = icmp sge i32 %t172, 1
  %t176 = icmp sle i32 %t172, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L451, label %L450, !prof !1
L450:
  %t178 = ptrtoint ptr @__exc.constraint_error to i64
  %t179 = inttoptr i64 %t178 to ptr
  store ptr %t179, ptr @__current_exception  ; bound check
  %t180 = load ptr, ptr @__pending_detail
  store ptr %t180, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L407
L451:
  %t181 = load {ptr, ptr}, ptr %title_s13330
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s13331, i32 %t172, {ptr, ptr} %t181)
          to label %L452 unwind label %L408
L452:
  ; [todo_pages.adb:162:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %insert_s13331)
          to label %L453 unwind label %L408
L453:
  ; [todo_pages.adb:163:7]
  ; CALL Send_List
  ; apply Send_List (procedure)
  invoke void @todo_pages__send_list_s2983952399(ptr %request_s13328, ptr %response_s13329)
          to label %L454 unwind label %L408
L454:
  br label %L455
L408:
  %t185 = landingpad { ptr, i32 }
          cleanup
  br label %L407
L406:
  %t186 = call i64 @__ada_current_exception()
  %t187 = load ptr, ptr @__reported_detail
  %t188 = call ptr @__ada_master_current()
  store ptr %t188, ptr %t189
  br label %L456
L458:
  %t190 = load ptr, ptr %t189
  call void @__ada_master_unwind(ptr %t190)
  br label %L457
L456:
  br label %L460
L460:
  %t191 = load i32, ptr %t7
  switch i32 %t191, label %L461 [ i32 1, label %L462 ]
L462:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13331)
          to label %L463 unwind label %L459
L463:
  br label %L460
L459:
  %t194 = landingpad { ptr, i32 }
          cleanup
  br label %L458
L457:
  store i8 1, ptr @__finalize_failed
  br label %L460
L461:
  %t195 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t196 = icmp ne i8 %t195, 0
  br i1 %t196, label %L464, label %L465, !prof !0
L464:
  br label %L466
L466:
  %t197 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t197)  ; a Finalize propagated an exception
  unreachable
L465:
  store ptr %t187, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t186)  ; propagates after finalization
  unreachable
L455:
  %t198 = call ptr @__ada_master_current()
  store ptr %t198, ptr %t199
  br label %L467
L469:
  %t200 = load ptr, ptr %t199
  call void @__ada_master_unwind(ptr %t200)
  br label %L468
L467:
  br label %L471
L471:
  %t201 = load i32, ptr %t7
  switch i32 %t201, label %L472 [ i32 1, label %L473 ]
L473:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13331)
          to label %L474 unwind label %L470
L474:
  br label %L471
L470:
  %t204 = landingpad { ptr, i32 }
          cleanup
  br label %L469
L468:
  store i8 1, ptr @__finalize_failed
  br label %L471
L472:
  %t205 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t206 = icmp ne i8 %t205, 0
  br i1 %t206, label %L475, label %L476, !prof !0
L475:
  br label %L466  ; a Finalize propagated an exception
L476:
  %ss.mark.held.207 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.207)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Toggle
  ; [todo_pages.adb:166:4]
; ============================================================
define void @todo_pages__toggle_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L478, label %L477, !prof !1  ; stack extent probe
L477:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L478
L478:
  %request_s13332 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13333 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [todo_pages.adb:167:7]
  ; CALL Change_One
  ; apply Change_One (procedure)
  %t7 = getelementptr [46 x i8], ptr @.str38, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd38, 1
  call void @todo_pages__change_one_s3682481583(ptr %request_s13332, ptr %response_s13333, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [todo_pages.adb:170:4]
; ============================================================
define void @todo_pages__remove_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L480, label %L479, !prof !1  ; stack extent probe
L479:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L480
L480:
  %request_s13334 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13335 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [todo_pages.adb:171:7]
  ; CALL Change_One
  ; apply Change_One (procedure)
  %t7 = getelementptr [31 x i8], ptr @.str39, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd39, 1
  call void @todo_pages__change_one_s3682481583(ptr %request_s13334, ptr %response_s13335, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Clear_Done
  ; [todo_pages.adb:174:4]
; ============================================================
define void @todo_pages__clear_done_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %clear_s13338 = alloca [13 x i8], align 8  ; record type
  %t24 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t49 = alloca ptr
  %t59 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L482, label %L481, !prof !1  ; stack extent probe
L481:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L482
L482:
  %request_s13336 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13337 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L483
L485:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L484
L483:
  ; [todo_pages.adb:175:7]
  ; VAR Clear : ptr
  %t11 = getelementptr i8, ptr %clear_s13338, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 13, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %clear_s13338, i64 0
  %t14 = getelementptr i8, ptr %t12, i64 4  ; Handle default
  store i64 0, ptr %t14
  %t16 = getelementptr i8, ptr %t12, i64 12  ; Has_Row default
  store i8 0, ptr %t16
  invoke void @sparrow__sqlite__statement.initialize(ptr %clear_s13338)
          to label %L487 unwind label %L486
L487:
  store i32 1, ptr %t7
  ; [todo_pages.adb:177:7]
  ; IF statement
  ; -- evaluate condition
  ; apply From_Our_Page (function)
  %t20 = invoke i8 @todo_pages__from_our_page_s4048297390(ptr %request_s13336, ptr %response_s13337)
          to label %L489 unwind label %L486
L489:
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L490, label %L491  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L490:
  ; [todo_pages.adb:178:10]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t23 = add i32 1, 0  ; static level of the master in hand
  store i32 %t23, ptr %t24
  %t25 = getelementptr i8, ptr %t24, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t25  ; nothing handed over yet
  %t26 = add i32 1, 0  ; static level of the master in hand
  %t27 = add i32 %t26, 1  ; the callee's activation level
  %t28 = invoke ptr @todo_pages__worker_database_s2882134856(ptr %request_s13336, i32 %t27, ptr %t24)
          to label %L492 unwind label %L486
L492:
  %t29 = load i32, ptr %t24  ; the level of the value it returned
  %t30 = getelementptr i8, ptr %t24, i64 8  ; the coextensions a result hands over
  %t31 = load i64, ptr %t30  ; the coextensions it handed over
  %t32 = getelementptr i8, ptr %t28, i64 0  ; field
  %t33 = load ptr, ptr %t32  ; .Element
  %t34 = icmp eq ptr %t33, null
  br i1 %t34, label %L493, label %L494, !prof !0
L493:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; access check (null dereference)
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L485
L494:
  %t39 = getelementptr [28 x i8], ptr @.str40, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd40, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t33, ptr %clear_s13338, {ptr, ptr} %fat)
          to label %L495 unwind label %L486
L495:
  ; [todo_pages.adb:179:10]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %clear_s13338)
          to label %L496 unwind label %L486
L496:
  ; [todo_pages.adb:180:10]
  ; CALL Send_List
  ; apply Send_List (procedure)
  invoke void @todo_pages__send_list_s2983952399(ptr %request_s13336, ptr %response_s13337)
          to label %L497 unwind label %L486
L497:
  br label %L488
L491:
  br label %L488
  ; -- END IF
L488:
  br label %L498
L486:
  %t45 = landingpad { ptr, i32 }
          cleanup
  br label %L485
L484:
  %t46 = call i64 @__ada_current_exception()
  %t47 = load ptr, ptr @__reported_detail
  %t48 = call ptr @__ada_master_current()
  store ptr %t48, ptr %t49
  br label %L499
L501:
  %t50 = load ptr, ptr %t49
  call void @__ada_master_unwind(ptr %t50)
  br label %L500
L499:
  br label %L503
L503:
  %t51 = load i32, ptr %t7
  switch i32 %t51, label %L504 [ i32 1, label %L505 ]
L505:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %clear_s13338)
          to label %L506 unwind label %L502
L506:
  br label %L503
L502:
  %t54 = landingpad { ptr, i32 }
          cleanup
  br label %L501
L500:
  store i8 1, ptr @__finalize_failed
  br label %L503
L504:
  %t55 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L507, label %L508, !prof !0
L507:
  br label %L509
L509:
  %t57 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t57)  ; a Finalize propagated an exception
  unreachable
L508:
  store ptr %t47, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t46)  ; propagates after finalization
  unreachable
L498:
  %t58 = call ptr @__ada_master_current()
  store ptr %t58, ptr %t59
  br label %L510
L512:
  %t60 = load ptr, ptr %t59
  call void @__ada_master_unwind(ptr %t60)
  br label %L511
L510:
  br label %L514
L514:
  %t61 = load i32, ptr %t7
  switch i32 %t61, label %L515 [ i32 1, label %L516 ]
L516:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %clear_s13338)
          to label %L517 unwind label %L513
L517:
  br label %L514
L513:
  %t64 = landingpad { ptr, i32 }
          cleanup
  br label %L512
L511:
  store i8 1, ptr @__finalize_failed
  br label %L514
L515:
  %t65 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L518, label %L519, !prof !0
L518:
  br label %L509  ; a Finalize propagated an exception
L519:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @todo_pages___elab() {
entry:
  %t16 = alloca [20 x i8]  ; array aggregate (composite elems)
  %t118 = alloca i160, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L521, label %L520, !prof !1  ; stack extent probe
L520:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L521
L521:
  ; elaborate Views
  %t5 = getelementptr i8, ptr @todo_pages__views, i64 0
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L523, label %L522, !prof !1
L522:
  br label %L524
L524:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L523:
  %t13 = getelementptr i8, ptr %t5, i64 16  ; Total default
  store i32 %t6, ptr %t13
  %t14 = getelementptr i8, ptr %t5, i64 0  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t14  ; access default = null
  ; elaborate Steps
  %t15 = getelementptr i8, ptr @todo_pages__steps.data, i64 0
  ; apply Step (function)
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L526, label %L525, !prof !1
L525:
  br label %L524  ; bound check
L526:
  %t23 = getelementptr [34 x i8], ptr @.str41, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd41, 1
  %t26 = getelementptr [28 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd42, 1
  %t29 = getelementptr [22 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd43, 1
  %t32 = getelementptr [35 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd44, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %fat.28, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %a.data.46 = extractvalue {ptr, ptr} %fat.28, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %fat.31, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %a.data.52 = extractvalue {ptr, ptr} %fat.31, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %fat.34, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %a.data.58 = extractvalue {ptr, ptr} %fat.34, 0
  %t59 = sext i32 %a1.first to i64
  %t60 = sext i32 %a1.last to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = sext i32 %a1.first.43 to i64
  %t66 = sext i32 %a1.last.45 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = add i64 %t64, %t70
  %t72 = sext i32 %a1.first.49 to i64
  %t73 = sext i32 %a1.last.51 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = add i64 %t71, %t77
  %t79 = sext i32 %a1.first.55 to i64
  %t80 = sext i32 %a1.last.57 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %t85 = add i64 %t78, %t84
  %t86 = icmp eq i64 %t64, 0
  %t87 = select i1 %t86, i32 %a1.first.43, i32 %a1.first  ; result low (null-left → right's low)
  %t88 = icmp eq i64 %t71, 0
  %t89 = select i1 %t88, i32 %a1.first.49, i32 %t87  ; result low (null-left → right's low)
  %t90 = icmp eq i64 %t78, 0
  %t91 = select i1 %t90, i32 %a1.first.55, i32 %t89  ; result low (null-left → right's low)
  %t92 = sext i32 %t91 to i64
  %t93 = add i64 %t92, %t85
  %t94 = sub i64 %t93, 1  ; low + total_len - 1
  %t95 = sext i32 %a1.last.57 to i64
  %t96 = select i1 %t90, i64 %t95, i64 %t94  ; result high (null-left → right's high)
  %t97 = icmp ne i64 %t85, 0
  %t99 = sext i32 2147483647 to i64
  %t100 = icmp sgt i64 %t96, %t99
  %t101 = and i1 %t100, %t97  ; upper-bound check (non-null result)
  br i1 %t101, label %L527, label %L528, !prof !0
L527:
  br label %L524  ; catenation result upper bound exceeds index subtype
L528:
  %a.block.bytes = add i64 %t85, 8  ; bounds and elements together
  %a.bounds.103 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.104 = getelementptr i8, ptr %a.bounds.103, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.104, ptr %a.data, i64 %t64, i1 false)
  %t105 = getelementptr i8, ptr %a.data.104, i64 %t64
  call void @llvm.memcpy.p0.p0.i64(ptr %t105, ptr %a.data.46, i64 %t70, i1 false)
  %t106 = add i64 %t64, %t70  ; past operand 2
  %t107 = getelementptr i8, ptr %a.data.104, i64 %t106
  call void @llvm.memcpy.p0.p0.i64(ptr %t107, ptr %a.data.52, i64 %t77, i1 false)
  %t108 = add i64 %t106, %t77  ; past operand 3
  %t109 = getelementptr i8, ptr %a.data.104, i64 %t108
  call void @llvm.memcpy.p0.p0.i64(ptr %t109, ptr %a.data.58, i64 %t84, i1 false)
  %t110 = trunc i64 %t96 to i32
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  store i32 %t91, ptr %a1.first.addr.111
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  store i32 %t110, ptr %a1.last.addr.112
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %a.data.104, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr %a.bounds.103, 1
  %t115 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t115, label %L530, label %L529, !prof !1
L529:
  br label %L531
L531:
  %t116 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t116)  ; subprogram body not yet elaborated
  unreachable
L530:
  %t117 = call i160 @sparrow__migrations__step_s3322750333(i32 %t17, {ptr, ptr} %fat.114)
  store i160 %t117, ptr %t118, align 8
  %t119 = getelementptr i8, ptr %t16, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t119, ptr %t118, i64 20, i1 false)
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.123
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.124
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr %a.bounds.slot, 1
  %a.data.127 = extractvalue {ptr, ptr} %fat.126, 0
  %a.bounds.128 = extractvalue {ptr, ptr} %fat.126, 1
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  %a1.first.130 = load i32, ptr %a1.first.addr.129
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds.128, i32 1
  %a1.last.132 = load i32, ptr %a1.last.addr.131
  %t133 = sext i32 %a1.first.130 to i64
  %t134 = sext i32 %a1.last.132 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = icmp slt i64 %t138, 0
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = mul i64 %t140, 20  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t15, ptr %a.data.127, i64 %t141, i1 false)
  %t142 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t142, label %L533, label %L532, !prof !1
L532:
  br label %L531  ; subprogram body not yet elaborated
L533:
  ; apply Environment (function)
  %t143 = getelementptr [8 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr @.bnd45, 1
  %t146 = getelementptr [8 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.147 = insertvalue {ptr, ptr} undef, ptr %t146, 0
  %fat.148 = insertvalue {ptr, ptr} %fat.data.147, ptr @.bnd46, 1
  %t149 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t149, label %L535, label %L534, !prof !1
L534:
  br label %L531  ; subprogram body not yet elaborated
L535:
  %t150 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.145, {ptr, ptr} %fat.148)
  %a.data.151 = extractvalue {ptr, ptr} %t150, 0
  %a.bounds.152 = extractvalue {ptr, ptr} %t150, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %t157 = sext i32 %a1.first.154 to i64
  %t158 = sext i32 %a1.last.156 to i64
  %t159 = sub i64 %t158, %t157
  %t160 = add i64 %t159, 1
  %t161 = icmp sgt i64 %t157, %t158
  %t162 = select i1 %t161, i64 0, i64 %t160
  %t163 = mul i64 %t162, 1
  %a.block.bytes.164 = add i64 %t163, 8  ; bounds and elements together
  %a.bounds.165 = call ptr @malloc (i64 %a.block.bytes.164)
  %a.data.166 = getelementptr i8, ptr %a.bounds.165, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.165, ptr %a.bounds.152, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.166, ptr %a.data.151, i64 %t163, i1 false)
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.166, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.165, 1
  store {ptr, ptr} %fat.168, ptr @todo_pages__databases__path_s13253
  %t169 = load {ptr, ptr}, ptr @todo_pages__steps
  %a.data.170 = extractvalue {ptr, ptr} %t169, 0
  %a.bounds.171 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  %a1.first.173 = load i32, ptr %a1.first.addr.172
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %t176 = sext i32 %a1.first.173 to i64
  %t177 = sext i32 %a1.last.175 to i64
  %t178 = sub i64 %t177, %t176
  %t179 = add i64 %t178, 1
  %t180 = icmp sgt i64 %t176, %t177
  %t181 = select i1 %t180, i64 0, i64 %t179
  %t182 = mul i64 %t181, 20
  %a.block.bytes.183 = add i64 %t182, 8  ; bounds and elements together
  %a.bounds.184 = call ptr @malloc (i64 %a.block.bytes.183)
  %a.data.185 = getelementptr i8, ptr %a.bounds.184, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.184, ptr %a.bounds.171, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.185, ptr %a.data.170, i64 %t182, i1 false)
  %fat.data.186 = insertvalue {ptr, ptr} undef, ptr %a.data.185, 0
  %fat.187 = insertvalue {ptr, ptr} %fat.data.186, ptr %a.bounds.184, 1
  store {ptr, ptr} %fat.187, ptr @todo_pages__databases__steps_s13256
  %t188 = getelementptr i8, ptr @todo_pages__databases__settings_s13254, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t188, ptr @sparrow__sqlite__default_options, i64 11, i1 false)
  %t191 = getelementptr [0 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd47, 1
  %a.data.194 = extractvalue {ptr, ptr} %fat.193, 0
  %a.bounds.195 = extractvalue {ptr, ptr} %fat.193, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %t200 = sext i32 %a1.first.197 to i64
  %t201 = sext i32 %a1.last.199 to i64
  %t202 = sub i64 %t201, %t200
  %t203 = add i64 %t202, 1
  %t204 = icmp sgt i64 %t200, %t201
  %t205 = select i1 %t204, i64 0, i64 %t203
  %t206 = mul i64 %t205, 1
  %a.block.bytes.207 = add i64 %t206, 8  ; bounds and elements together
  %a.bounds.208 = call ptr @malloc (i64 %a.block.bytes.207)
  %a.data.209 = getelementptr i8, ptr %a.bounds.208, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.208, ptr %a.bounds.195, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.209, ptr %a.data.194, i64 %t206, i1 false)
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %a.data.209, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr %a.bounds.208, 1
  store {ptr, ptr} %fat.211, ptr @todo_pages__databases__schema_s13255
  call void @todo_pages__databases___elab()  ; nested package body
  %t212 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t212, label %L537, label %L536, !prof !1
L536:
  br label %L531  ; subprogram body not yet elaborated
L537:
  store i1 true, ptr @todo_pages__open_connection_s2335419486.elab  ; Open_Connection body elaborated
  store i1 true, ptr @todo_pages__close_connection_s2335419486.elab  ; Close_Connection body elaborated
  store i1 true, ptr @todo_pages__load_views_s2428157781.elab  ; Load_Views body elaborated
  store i1 true, ptr @todo_pages__home_s2983952399.elab  ; Home body elaborated
  store i1 true, ptr @todo_pages__list_s2983952399.elab  ; List body elaborated
  store i1 true, ptr @todo_pages__add_s2983952399.elab  ; Add body elaborated
  store i1 true, ptr @todo_pages__toggle_s2983952399.elab  ; Toggle body elaborated
  store i1 true, ptr @todo_pages__remove_s2983952399.elab  ; Remove body elaborated
  store i1 true, ptr @todo_pages__clear_done_s2983952399.elab  ; Clear_Done body elaborated
  store i1 true, ptr @todo_pages.elab  ; Todo_Pages body elaborated
  ret void
}


; String constants
@todo_pages.elab = linkonce_odr global i1 false
@todo_pages__load_views_s2428157781.elab = linkonce_odr global i1 false
@todo_pages__open_connection_s2335419486.elab = linkonce_odr global i1 false
@todo_pages__close_connection_s2335419486.elab = linkonce_odr global i1 false
@todo_pages__home_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__list_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__add_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__toggle_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__remove_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__clear_done_s2983952399.elab = linkonce_odr global i1 false
@todo_pages__databases__open_s2335419486.elab = linkonce_odr global i1 false
@todo_pages__databases__close_s2335419486.elab = linkonce_odr global i1 false
@todo_pages__databases__connection_s3654509989.elab = linkonce_odr global i1 false
@todo_pages__databases.elab = linkonce_odr global i1 false
@__prot.todo_pages__databases__gate.entries = internal constant [1 x { ptr, ptr }] [{ ptr, ptr } { ptr @todo_pages__databases__gate__seize_s13264.bar, ptr @todo_pages__databases__gate__seize_s13264.ent }]
@todo_pages__databases__gate__release_s3825267641.elab = linkonce_odr global i1 false
@todo_pages__worker_database_s2882134856.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [9 x i8] c".mustache", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [13 x i8] c"templates in ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [16 x i8] c" did not compile", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@todo_pages__filter_of_s4130195085.elab = linkonce_odr global i1 false
@.str5 = private unnamed_addr constant [6 x i8] c"filter", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [6 x i8] c"filter", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [6 x i8] c"filter", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [6 x i8] c"active", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [4 x i8] c"done", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@todo_pages__bind_todos_s2697577769.elab = linkonce_odr global i1 false
@.str10 = private unnamed_addr constant [52 x i8] c"SELECT id, title, nullif(done, 0) AS done FROM todos", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [42 x i8] c" WHERE ?1 IS NULL OR done = ?1 ORDER BY id", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 42]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [5 x i8] c"todos", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [48 x i8] c"SELECT count(*) FILTER (WHERE NOT done) AS left,", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [52 x i8] c" count(*) FILTER (WHERE done) AS finished FROM todos", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [4 x i8] c"left", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [4 x i8] c"left", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [8 x i8] c"finished", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [8 x i8] c"finished", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [6 x i8] c"filter", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [3 x i8] c"all", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [6 x i8] c"active", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [4 x i8] c"done", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [10 x i8] c"filter_all", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [13 x i8] c"filter_active", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [11 x i8] c"filter_done", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@todo_pages__render_s4282715745.elab = linkonce_odr global i1 false
@.str26 = private unnamed_addr constant [12 x i8] c"no template ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@todo_pages__send_list_s2983952399.elab = linkonce_odr global i1 false
@.str27 = private unnamed_addr constant [3 x i8] c"oob", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [4 x i8] c"list", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [6 x i8] c"footer", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@todo_pages__from_our_page_s4048297390.elab = linkonce_odr global i1 false
@.str30 = private unnamed_addr constant [16 x i8] c"X-Requested-With", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [4 x i8] c"htmx", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@todo_pages__change_one_s3682481583.elab = linkonce_odr global i1 false
@.str32 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [4 x i8] c"page", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [34 x i8] c"A title is 1 to 200 bytes of text.", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [37 x i8] c"INSERT INTO todos (title) VALUES (?1)", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 37]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [46 x i8] c"UPDATE todos SET done = NOT done WHERE id = ?1", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [31 x i8] c"DELETE FROM todos WHERE id = ?1", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 31]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [28 x i8] c"DELETE FROM todos WHERE done", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [34 x i8] c"CREATE TABLE IF NOT EXISTS todos (", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [28 x i8] c"  id    INTEGER PRIMARY KEY,", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [22 x i8] c"  title TEXT NOT NULL,", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [35 x i8] c"  done  INTEGER NOT NULL DEFAULT 0)", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@todo_pages__databases__path_s13253 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str45 = private unnamed_addr constant [8 x i8] c"DATABASE", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [8 x i8] c"todos.db", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@todo_pages__databases__steps_s13256 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@todo_pages__databases__settings_s13254 = linkonce_odr global [11 x i8] zeroinitializer  ; instance formal object binding
@todo_pages__databases__schema_s13255 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str47 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims


; Spec-only package elaboration
define linkonce_odr void @ada___elab() nounwind uwtable {
entry:
  ret void
}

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
  br i1 %stack.fits, label %L937, label %L936, !prof !1  ; stack extent probe
L936:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L937
L937:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L939, label %L938, !prof !1
L938:
  br label %L940
L940:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L939:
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
define linkonce_odr void @sparrow__sqlite__database.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__sqlite__database.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1111
L1113:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1112
L1111:
  invoke void @sparrow__sqlite__finalize_s3041807513(ptr %t1)
          to label %L1115 unwind label %L1114
L1115:
  br label %L1116
L1114:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1113
L1112:
  store i8 1, ptr @__finalize_failed
  br label %L1116
L1116:
  ret void
}

define linkonce_odr void @sparrow__sqlite__statement.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__sqlite__statement.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1117
L1119:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1118
L1117:
  invoke void @sparrow__sqlite__finalize_s3348092449(ptr %t1)
          to label %L1121 unwind label %L1120
L1121:
  br label %L1122
L1120:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1119
L1118:
  store i8 1, ptr @__finalize_failed
  br label %L1122
L1122:
  ret void
}

define linkonce_odr void @sparrow__templates__bindings__binding_set.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__templates__bindings__binding_set.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1123
L1125:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1124
L1123:
  invoke void @sparrow__templates__bindings__finalize_s2613483327(ptr %t1)
          to label %L1127 unwind label %L1126
L1127:
  br label %L1128
L1126:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1125
L1124:
  store i8 1, ptr @__finalize_failed
  br label %L1128
L1128:
  ret void
}

@sparrow__http__text_html = external global {ptr, ptr}  ; SEPARATE-boundary data
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
declare i160 @sparrow__sqlite__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare i160 @sparrow__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__sqlite__finalize_s3041807513(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
declare void @sparrow__templates__bindings__finalize_s2613483327(ptr nonnull dereferenceable(28))  ; SEPARATE-boundary callee
!7 = !{i16 1, i16 1025}
!8 = !{i8 0, i8 3}
