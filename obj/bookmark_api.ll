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
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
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

define linkonce_odr void @__ada_deallocate(ptr %p, i64 %size) nounwind {
entry:
  call void @free (ptr %p)  ; free(null) is defined and does nothing
  ret void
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
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__sqlite__database_error = linkonce_odr constant [30 x i8] c"SPARROW.SQLITE.DATABASE_ERROR\00"
@__exc.sparrow__sqlite__constraint_violation = linkonce_odr constant [36 x i8] c"SPARROW.SQLITE.CONSTRAINT_VIOLATION\00"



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
declare i64 @sparrow__http__spans__now_s2894663203()
declare void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr}, double)
declare i8 @sparrow__http__spans__recording_s3439844926(ptr nonnull readonly dereferenceable(133))
declare void @sparrow__http__spans__start_s3539067599(i32, ptr, ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__spans__start_s2430184330(i32, ptr, ptr nonnull readonly dereferenceable(159), {ptr, ptr})
declare void @sparrow__http__spans__fail_s3272316229(ptr nonnull dereferenceable(932))
declare ptr @sparrow__http__spans__context_s4276835208(ptr nonnull readonly dereferenceable(932))
declare i8 @sparrow__http__spans__sampled_by_ratio_s3862502820({ptr, ptr})
declare void @sparrow__http__spans__finish_s3734746384(ptr nonnull readonly dereferenceable(768))
declare void @sparrow__http__spans__put_s4114229120(ptr nonnull, ptr nonnull dereferenceable(4), {ptr, ptr})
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
@sparrow__json__no_node = external global i32
@sparrow__json__root = external global i32
@sparrow__json__default_options = external global ptr
declare void @sparrow__json__parse_s2921517333(ptr nonnull, {ptr, ptr}, ptr nonnull dereferenceable(1), ptr nonnull readonly dereferenceable(1))
declare i8 @sparrow__json__is_valid_s2705485922(ptr nonnull readonly)
declare i8 @sparrow__json__kind_of_s2843593631(ptr nonnull readonly, i32)
declare i32 @sparrow__json__member_s4135874505(ptr nonnull readonly, i32, {ptr, ptr})
declare i32 @sparrow__json__first_child_s3434965801(ptr nonnull readonly, i32)
declare i32 @sparrow__json__next_sibling_s3434965801(ptr nonnull readonly, i32)
declare i32 @sparrow__json__child_count_s2242993069(ptr nonnull readonly, i32)
declare {ptr, ptr} @sparrow__json__name_s3969430348(ptr nonnull readonly, i32)
declare {ptr, ptr} @sparrow__json__value_s3969430348(ptr nonnull readonly, i32)
declare i8 @sparrow__json__boolean_value_s3676453575(ptr nonnull readonly, i32)
declare void @sparrow__json__get_integer_s2198352556(ptr nonnull readonly, i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare void @sparrow__json__get_float_s3279158819(ptr nonnull readonly, i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i32 @sparrow__json__find_s2785186249(ptr nonnull readonly, {ptr, ptr}, i32)
declare i32 @sparrow__json__element_s3866508850(ptr nonnull readonly, i32, i32)
declare {ptr, ptr} @sparrow__json__text_s4063376488(ptr nonnull readonly, {ptr, ptr}, {ptr, ptr}, i32)
declare i64 @sparrow__json__integer_value_s3733771962(ptr nonnull readonly, {ptr, ptr}, i64, i32)
declare double @sparrow__json__float_value_s3842019328(ptr nonnull readonly, {ptr, ptr}, double, i32)
declare i8 @sparrow__json__boolean_value_s3642084594(ptr nonnull readonly, {ptr, ptr}, i8, i32)
declare i32 @sparrow__json__length_s2492444813(ptr nonnull readonly, {ptr, ptr}, i32)
declare ptr @sparrow__json__required_s2395580118({ptr, ptr}, i8, i32, i32, i64, i64)
declare ptr @sparrow__json__optional_s2395580118({ptr, ptr}, i8, i32, i32, i64, i64)
declare {ptr, ptr} @sparrow__json__problem_s3900233084(ptr nonnull readonly, {ptr, ptr}, i32)
declare i8 @sparrow__json__builders__well_formed_s2396212094(ptr nonnull readonly dereferenceable(203), i32, i32)
declare i8 @sparrow__json__builders__complete_s2396212094(ptr nonnull readonly dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__begin_object_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__end_object_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__begin_array_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__end_array_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__key_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__value_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__value_s3767192164(ptr nonnull dereferenceable(203), i64, i32, i32)
declare void @sparrow__json__builders__value_s2991909351(ptr nonnull dereferenceable(203), double, i32, i32)
declare void @sparrow__json__builders__value_s4063040908(ptr nonnull dereferenceable(203), i8, i32, i32)
declare void @sparrow__json__builders__null_value_s2799492887(ptr nonnull dereferenceable(203), i32, i32)
declare void @sparrow__json__builders__raw_value_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__member_s3056702607(ptr nonnull dereferenceable(203), {ptr, ptr}, {ptr, ptr}, i32, i32)
declare void @sparrow__json__builders__member_s2845580134(ptr nonnull dereferenceable(203), {ptr, ptr}, i64, i32, i32)
declare void @sparrow__json__builders__member_s3142835141(ptr nonnull dereferenceable(203), {ptr, ptr}, double, i32, i32)
declare void @sparrow__json__builders__member_s2771679190(ptr nonnull dereferenceable(203), {ptr, ptr}, i8, i32, i32)
declare void @sparrow__json__builders__null_member_s2976672881(ptr nonnull dereferenceable(203), {ptr, ptr}, i32, i32)
declare ptr @sparrow__jwt__to_key_s3015147798({ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__sign_s2615897632(ptr nonnull readonly dereferenceable(149), {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__sign_subject_s3678209258(ptr nonnull readonly dereferenceable(149), {ptr, ptr}, i64, i64)
declare void @sparrow__jwt__verify_s3987756841(ptr nonnull readonly dereferenceable(149), {ptr, ptr}, i64, ptr nonnull, ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__jwt__bearer_token_s2511072277({ptr, ptr})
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
@sparrow__encoding__empty = external global ptr
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr})
declare {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr})
declare void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)
declare void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})
declare void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__times__to_seconds_s4180690285(i64)
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)
declare i192 @sparrow__times__rfc3339_s3411323312(i64)
declare void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i232 @sparrow__times__http_date_s3849867844(i64)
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

  ; [bookmark_api.adb:21:4]
  ; VAR Signing_Key : ptr
@bookmark_api__signing_key = global [149 x i8] zeroinitializer, align 8
  ; [bookmark_api.adb:24:4]
  ; CONST Steps : {ptr, ptr}
@bookmark_api__steps.data = linkonce_odr global [1 x [20 x i8]] zeroinitializer
@bookmark_api__steps.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@bookmark_api__steps = linkonce_odr constant {ptr, ptr} { ptr @bookmark_api__steps.data, ptr @bookmark_api__steps.bounds }
  ; [bookmark_api.adb:34:4]
  ; CONST Columns : {ptr, ptr}
@bookmark_api__columns.data = linkonce_odr constant [29 x i8] c"id, url, title, note, created"
@bookmark_api__columns.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 29 }
@bookmark_api__columns = linkonce_odr constant {ptr, ptr} { ptr @bookmark_api__columns.data, ptr @bookmark_api__columns.bounds }
  ; [sparrow-sqlite-per_worker.adb:5:4]
  ; VAR Connections : ptr
@bookmark_api__databases__connections = global [1024 x [12 x i8]] zeroinitializer, align 4
; Protected object: Gate
@bookmark_api__databases__gate = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Gate

; Entry barrier of Seize: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @bookmark_api__databases__gate__seize_s13229.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %bookmark_api__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3
L5:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L4
L3:
  %t9 = load i8, ptr %bookmark_api__databases__gate__busy_s0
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
define internal ptr @bookmark_api__databases__gate__seize_s13229.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %bookmark_api__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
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
  store i8 1, ptr %bookmark_api__databases__gate__busy_s0  ; assignment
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
define void @bookmark_api__databases__gate__release_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %bookmark_api__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  ; [sparrow-sqlite-per_worker.adb:22:10]
  ; ASSIGN Busy :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %bookmark_api__databases__gate__busy_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-sqlite-per_worker.adb:26:4]
; ============================================================
define void @bookmark_api__databases__open_s2335419486(i16 %p0) personality ptr @__ada_personality {
entry:
  %worker_s13232 = alloca i16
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
  store i16 %p0, ptr %worker_s13232
  ; [sparrow-sqlite-per_worker.adb:27:7]
  ; CALL Seize
  ; apply Seize (symbol)
  ; Entry call: Seize
  %t6 = call ptr @llvm.stacksave.p0()
  %t7 = inttoptr i64 0 to ptr  ; no parameters
  %t8 = add i32 0, 0  ; static level
  %t9 = getelementptr i8, ptr @bookmark_api__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t8, ptr %t9 monotonic, align 4  ; the level its bodies read
  %t10 = add i32 0, 0  ; entry index (simple entry)
  %t11 = sext i32 %t10 to i64
  %t12 = add i64 0, 9223372036854775807  ; no deadline
  %t13 = call i8 @__ada_prot_entry_call(ptr @bookmark_api__databases__gate, i64 %t11, ptr %t7, i64 %t12)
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
  %t24 = load i16, ptr %worker_s13232, !range !7
  %t25 = sext i16 %t24 to i32
  %t26 = zext i32 %t25 to i64
  %elt.offset = sub nsw i64 %t26, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @bookmark_api__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  %t29 = load {ptr, ptr}, ptr @bookmark_api__databases__path_s13218
  invoke void @sparrow__sqlite__open_s2486627676(ptr %a.elt.addr, {ptr, ptr} %t29, ptr @bookmark_api__databases__settings_s13219)
          to label %L27 unwind label %L26
L27:
  ; [sparrow-sqlite-per_worker.adb:30:10]
  ; IF statement
  ; -- evaluate condition
  %t32 = load {ptr, ptr}, ptr @bookmark_api__databases__schema_s13220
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
  %t50 = load i16, ptr %worker_s13232, !range !7
  %t51 = sext i16 %t50 to i32
  %t52 = zext i32 %t51 to i64
  %elt.offset.53 = sub nsw i64 %t52, 1  ; index - A'FIRST
  %a.elt.addr.54 = getelementptr inbounds [12 x i8], ptr @bookmark_api__databases__connections, i64 %elt.offset.53  ; &A (I) (composite component)
  %t55 = load {ptr, ptr}, ptr @bookmark_api__databases__schema_s13220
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
  %t57 = load {ptr, ptr}, ptr @bookmark_api__databases__steps_s13221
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
  %t75 = load i16, ptr %worker_s13232, !range !7
  %t76 = sext i16 %t75 to i32
  %t77 = zext i32 %t76 to i64
  %elt.offset.78 = sub nsw i64 %t77, 1  ; index - A'FIRST
  %a.elt.addr.79 = getelementptr inbounds [12 x i8], ptr @bookmark_api__databases__connections, i64 %elt.offset.78  ; &A (I) (composite component)
  %t80 = load {ptr, ptr}, ptr @bookmark_api__databases__steps_s13221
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
  %t86 = load i1, ptr @bookmark_api__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t86, label %L39, label %L38, !prof !1
L38:
  br label %L40
L40:
  %t87 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t87)  ; subprogram body not yet elaborated
  unreachable
L39:
  %t89 = add i32 0, 0  ; static level
  %t90 = getelementptr i8, ptr @bookmark_api__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t89, ptr %t90 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @bookmark_api__databases__gate)
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L42
L44:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L43
L42:
  invoke void @bookmark_api__databases__gate__release_s3825267641(ptr @bookmark_api__databases__gate)
          to label %L46 unwind label %L45
L46:
  call void @__ada_prot_service(ptr @bookmark_api__databases__gate)
  br label %L41
L45:
  %t94 = landingpad { ptr, i32 }
          cleanup
  br label %L44
L43:
  call void @__ada_prot_service(ptr @bookmark_api__databases__gate)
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
  %t95 = load i1, ptr @bookmark_api__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t95, label %L48, label %L47, !prof !1
L47:
  br label %L40  ; subprogram body not yet elaborated
L48:
  %t97 = add i32 0, 0  ; static level
  %t98 = getelementptr i8, ptr @bookmark_api__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t97, ptr %t98 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @bookmark_api__databases__gate)
  %t99 = call ptr @__ada_master_current()
  store ptr %t99, ptr %t100
  br label %L50
L52:
  %t101 = load ptr, ptr %t100
  call void @__ada_master_unwind(ptr %t101)
  br label %L51
L50:
  invoke void @bookmark_api__databases__gate__release_s3825267641(ptr @bookmark_api__databases__gate)
          to label %L54 unwind label %L53
L54:
  call void @__ada_prot_service(ptr @bookmark_api__databases__gate)
  br label %L49
L53:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L52
L51:
  call void @__ada_prot_service(ptr @bookmark_api__databases__gate)
  call void @__ada_reraise()
  unreachable
L49:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-sqlite-per_worker.adb:44:4]
; ============================================================
define void @bookmark_api__databases__close_s2335419486(i16 %p0) {
entry:
  %worker_s13233 = alloca i16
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
  store i16 %p0, ptr %worker_s13233
  ; [sparrow-sqlite-per_worker.adb:45:7]
  ; CALL Close
  ; apply Close (procedure)
  %t6 = load i16, ptr %worker_s13233, !range !7
  %t7 = sext i16 %t6 to i32
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @bookmark_api__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  call void @sparrow__sqlite__close_s3041807513(ptr %a.elt.addr)
  ret void
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-sqlite-per_worker.adb:48:4]
; ============================================================
define ptr @bookmark_api__databases__connection_s2653205081(i16 %p0, i32 %__level, ptr %__level_result) inlinehint {
entry:
  %worker_s13234 = alloca i16
  store i16 %p0, ptr %worker_s13234
  ; [sparrow-sqlite-per_worker.adb:49:7]
  ; RETURN from Connection
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load i16, ptr %worker_s13234, !range !7
  %t10 = sext i16 %t9 to i32
  %t11 = zext i32 %t10 to i64
  %elt.offset = sub nsw i64 %t11, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @bookmark_api__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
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
define void @bookmark_api__databases___elab() personality ptr @__ada_personality {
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
  %t5 = getelementptr i8, ptr @bookmark_api__databases__connections, i64 0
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
  store ptr @bookmark_api__databases__connections, ptr %t22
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
  %t33 = getelementptr i8, ptr @bookmark_api__databases__connections, i64 %t32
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
  %t62 = getelementptr i8, ptr @bookmark_api__databases__gate, i64 0
  call void @__ada_prot_init(ptr %t62, ptr null, ptr @__prot.bookmark_api__databases__gate.entries)
  %t64 = getelementptr i8, ptr %t62, i64 48  ; Busy default
  store i8 0, ptr %t64
  store i1 true, ptr @bookmark_api__databases__gate__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @bookmark_api__databases__open_s2335419486.elab  ; Open body elaborated
  store i1 true, ptr @bookmark_api__databases__close_s2335419486.elab  ; Close body elaborated
  store i1 true, ptr @bookmark_api__databases__connection_s2653205081.elab  ; Connection body elaborated
  store i1 true, ptr @bookmark_api__databases.elab  ; Databases body elaborated
  ret void
}


define void @bookmark_api__databases___fin() personality ptr @__ada_personality {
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
  %t17 = getelementptr i8, ptr @bookmark_api__databases__connections, i64 %t16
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
; PROCEDURE Set_Secret
  ; [bookmark_api.adb:42:4]
; ============================================================
define void @bookmark_api__set_secret_s2428157781({ptr, ptr} %p0) {
entry:
  %secret_s13235 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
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
  store {ptr, ptr} %p0, ptr %secret_s13235
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [bookmark_api.adb:43:7]
  ; ASSIGN Signing_Key :=
  ; apply To_Key (function)
  %t8 = load {ptr, ptr}, ptr %secret_s13235
  %t9 = call ptr @sparrow__jwt__to_key_s3015147798({ptr, ptr} %t8)
  call void @llvm.memmove.p0.p0.i64(ptr @bookmark_api__signing_key, ptr %t9, i64 149, i1 false)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Demo_Token
  ; [bookmark_api.adb:46:4]
; ============================================================
define {ptr, ptr} @bookmark_api__demo_token_s2392387959({ptr, ptr} %p0) {
entry:
  %subject_s13236 = alloca {ptr, ptr}
  %now_s13237 = alloca i64
  %t6 = alloca i64  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L117, label %L116, !prof !1  ; stack extent probe
L116:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L117
L117:
  store {ptr, ptr} %p0, ptr %subject_s13236
  ; [bookmark_api.adb:47:7]
  ; VAR Now : i64
  ; [bookmark_api.adb:49:7]
  ; CALL Read_Clock
  ; apply Read_Clock (procedure)
  %t7 = load i64, ptr %now_s13237
  store i64 %t7, ptr %t6  ; copy-in
  call void @sparrow__io__process__read_clock_s2277500266(ptr %t6)
  %t8 = load i64, ptr %t6  ; copy-out
  store i64 %t8, ptr %now_s13237  ; OUT param copy-back
  ; [bookmark_api.adb:50:7]
  ; RETURN from Demo_Token
  ; apply Sign_Subject (function)
  %t10 = load {ptr, ptr}, ptr %subject_s13236
  %t11 = load i64, ptr %now_s13237
  %t12 = add i32 0, 3600
  %t13 = sext i32 %t12 to i64
  %t14 = call {ptr, ptr} @sparrow__jwt__sign_subject_s3678209258(ptr @bookmark_api__signing_key, {ptr, ptr} %t10, i64 %t11, i64 %t13)
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = mul i64 %t26, 1
  %a.block.bytes = add i64 %t27, 8  ; bounds and elements together
  %a.bounds.29 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.30 = getelementptr i8, ptr %a.bounds.29, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.29, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.30, ptr %a.data, i64 %t27, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.29, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Open_Connection
  ; [bookmark_api.adb:53:4]
; ============================================================
define void @bookmark_api__open_connection_s2335419486(i16 %p0) {
entry:
  %worker_s13238 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L119, label %L118, !prof !1  ; stack extent probe
L118:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L119
L119:
  store i16 %p0, ptr %worker_s13238
  ; [bookmark_api.adb:53:4]
  ; CALL Open
  ; apply Open (procedure)
  %t5 = load i16, ptr %worker_s13238, !range !7
  call void @bookmark_api__databases__open_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; PROCEDURE Close_Connection
  ; [bookmark_api.adb:54:4]
; ============================================================
define void @bookmark_api__close_connection_s2335419486(i16 %p0) {
entry:
  %worker_s13239 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L121, label %L120, !prof !1  ; stack extent probe
L120:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L121
L121:
  store i16 %p0, ptr %worker_s13239
  ; [bookmark_api.adb:54:4]
  ; CALL Close
  ; apply Close (procedure)
  %t5 = load i16, ptr %worker_s13239, !range !7
  call void @bookmark_api__databases__close_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; FUNCTION Worker_Database
  ; [bookmark_api.adb:57:4]
; ============================================================
define ptr @bookmark_api__worker_database_s3808319592(ptr nonnull readonly dereferenceable(1651) %p0, i32 %__level, ptr %__level_result) inlinehint {
entry:
  %t16 = alloca { i32, i64 }  ; the call's master, then what it hands over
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
  %request_s13241 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [bookmark_api.adb:58:28]
  ; RETURN from Worker_Database
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  ; apply Connection (function)
  ; apply Worker (function)
  %t7 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s13241)
  %t10 = sext i16 %t7 to i32
  %t11 = icmp sge i32 %t10, 1
  %t12 = icmp sle i32 %t10, 1024
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L125, label %L124, !prof !1
L124:
  br label %L126
L126:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L125:
  %t15 = load i32, ptr %__level_result  ; the master of the call that wants this one
  store i32 %t15, ptr %t16
  %t17 = getelementptr i8, ptr %t16, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t17  ; nothing handed over yet
  %t18 = add i32 %__level, 0  ; the master in hand
  %t19 = add i32 %t18, 1  ; the callee's activation level
  %t20 = call ptr @bookmark_api__databases__connection_s2653205081(i16 %t7, i32 %t19, ptr %t16)
  %t21 = load i32, ptr %t16  ; the level of the value it returned
  %t22 = getelementptr i8, ptr %t16, i64 8  ; the coextensions a result hands over
  %t23 = load i64, ptr %t22  ; the coextensions it handed over
  %t24 = load i32, ptr %__level_result  ; the master of the call
  %t25 = icmp sgt i32 %t21, %t24
  br i1 %t25, label %L127, label %L128, !prof !0
L127:
  br label %L129
L129:
  %t26 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t26)  ; accessibility check
  unreachable
L128:
  store i32 %t21, ptr %__level_result  ; the level of the value returned
  %t27 = getelementptr i8, ptr %__level_result, i64 8  ; the coextensions a result hands over
  store i64 %t23, ptr %t27  ; what the returned call handed over
  call void @llvm.memcpy.p0.p0.i64(ptr %t5, ptr %t20, i64 8, i1 false)  ; record return copy
  ret ptr %t5
}


; ============================================================
; PROCEDURE Send_Error
  ; [bookmark_api.adb:63:4]
; ============================================================
define void @bookmark_api__send_error_s3479104604(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1, {ptr, ptr} %p2) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %status_s13244 = alloca i16
  %message_s13245 = alloca {ptr, ptr}
  %t9 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t10 = load i64, ptr @__rt_cbnd_1
  store i64 %t10, ptr %t9
  %json_s13246 = alloca [203 x i8], align 8  ; record type
  %t20 = alloca ptr
  %t39 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L131, label %L130, !prof !1  ; stack extent probe
L130:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L131
L131:
  %response_s13243 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s13244
  store {ptr, ptr} %p2, ptr %message_s13245
  ; [bookmark_api.adb:64:7]
  ; VAR Json : ptr
  %t7 = getelementptr i8, ptr %response_s13243, i64 23  ; field
  %t5 = getelementptr i8, ptr %t7, i64 0  ; 'Access
  %t8 = ptrtoint ptr %t5 to i64
  store i64 %t8, ptr @__rt_cbnd_1
  store i64 %t8, ptr %t9
  %t11 = getelementptr i8, ptr %json_s13246, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 203, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %json_s13246, i64 0
  %t13 = load i64, ptr %t9
  %t14 = inttoptr i64 %t13 to ptr
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L132, label %L133, !prof !0
L132:
  br label %L134
L134:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null exclusion)
  unreachable
L133:
  %t17 = getelementptr i8, ptr %t12, i64 0  ; field
  store ptr %t14, ptr %t17  ; .Into
  %t18 = getelementptr i8, ptr %t12, i64 0  ; field
  %t19 = load ptr, ptr %t18  ; .Into
  store ptr %t19, ptr %t20
  %t21 = getelementptr i8, ptr %t12, i64 0  ; Into disc bind
  %t22 = getelementptr i8, ptr %t12, i64 8  ; State
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 64
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L136, label %L135, !prof !1
L135:
  br label %L134  ; bound check
L136:
  %t29 = getelementptr i8, ptr %t22, i64 192  ; Current default
  %t30 = trunc i32 %t23 to i8
  store i8 %t30, ptr %t29
  %t32 = getelementptr i8, ptr %t22, i64 193  ; Done default
  store i8 0, ptr %t32
  %t34 = getelementptr i8, ptr %t22, i64 194  ; Sound default
  store i8 1, ptr %t34
  %t37 = getelementptr i8, ptr %t22, i64 0  ; Levels
  %t41 = icmp uge i64 0, 64
  br i1 %t41, label %L140, label %L137, !prof !5  ; -> loop.exit / loop.init
L137:
  store i64 0, ptr %t39
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L138
L138:
  %t43 = load i64, ptr %t39
  %t44 = mul i64 %t43, 3
  %t45 = getelementptr i8, ptr %t37, i64 %t44
  %t47 = getelementptr i8, ptr %t45, i64 0  ; In_Object default
  store i8 0, ptr %t47
  %t49 = getelementptr i8, ptr %t45, i64 1  ; Has_Items default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t45, i64 2  ; After_Key default
  store i8 0, ptr %t51
  br label %L139
L139:
  %t52 = add nuw i64 %t43, 1
  store i64 %t52, ptr %t39
  %t53 = icmp ult i64 %t52, 64
  br i1 %t53, label %L138, label %L140
L140:
  ; [bookmark_api.adb:66:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t55 = load i16, ptr %status_s13244, !range !8
  %t56 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s13243, i16 %t55, {ptr, ptr} %t56)
  ; [bookmark_api.adb:67:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t58 = add i32 1, 0  ; static level of the master in hand
  %t59 = add i32 %t58, 1  ; the callee's activation level
  %t60 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s13246, i32 %t59, i32 %t60)
  ; [bookmark_api.adb:68:7]
  ; CALL Member
  ; apply Member (procedure)
  %t62 = getelementptr [5 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t65 = load {ptr, ptr}, ptr %message_s13245
  %t66 = add i32 1, 0  ; static level of the master in hand
  %t67 = add i32 %t66, 1  ; the callee's activation level
  %t68 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s13246, {ptr, ptr} %fat, {ptr, ptr} %t65, i32 %t67, i32 %t68)
  ; [bookmark_api.adb:69:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t70 = add i32 1, 0  ; static level of the master in hand
  %t71 = add i32 %t70, 1  ; the callee's activation level
  %t72 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s13246, i32 %t71, i32 %t72)
  ret void
}


; ============================================================
; PROCEDURE Write_Bookmark
  ; [bookmark_api.adb:73:4]
; ============================================================
define void @bookmark_api__write_bookmark_s3521470729(ptr nonnull noalias dereferenceable(203) %p0, ptr nonnull readonly dereferenceable(13) %p1, i32 %__level, i32 %__level_p0) {
entry:
  %json_s13248.level = alloca i32  ; the actual's accessibility level
  %ss.mark = alloca { ptr, i64, i64 }
  %created_s13250 = alloca i64
  %t71 = alloca i192, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L142, label %L141, !prof !1  ; stack extent probe
L141:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L142
L142:
  store i32 %__level_p0, ptr %json_s13248.level  ; the level the caller passed
  %json_s13248 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %row_s13249 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [bookmark_api.adb:74:7]
  ; CONST Created : i64
  ; apply Unix_Seconds (type conversion)
  ; apply Integer_Value (function)
  %t8 = getelementptr [7 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t11 = call i64 @sparrow__sqlite__integer_value_s3206698014(ptr %row_s13249, {ptr, ptr} %fat)
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t11, ptr %created_s13250
  ; [bookmark_api.adb:76:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t13 = add i32 %__level, 0  ; the master in hand
  %t14 = add i32 %t13, 1  ; the callee's activation level
  %t15 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s13248, i32 %t14, i32 %t15)
  ; [bookmark_api.adb:77:7]
  ; CALL Member
  ; apply Member (procedure)
  %t17 = getelementptr [2 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd3, 1
  ; apply Integer_Value (function)
  %t21 = getelementptr [2 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd4, 1
  %t24 = call i64 @sparrow__sqlite__integer_value_s3206698014(ptr %row_s13249, {ptr, ptr} %fat.23)
  %t25 = add i32 %__level, 0  ; the master in hand
  %t26 = add i32 %t25, 1  ; the callee's activation level
  %t27 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s13248, {ptr, ptr} %fat.19, i64 %t24, i32 %t26, i32 %t27)
  ; [bookmark_api.adb:78:7]
  ; CALL Member
  ; apply Member (procedure)
  %t29 = getelementptr [3 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd5, 1
  ; apply Text (function)
  %t33 = getelementptr [3 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr @.bnd6, 1
  %t36 = call {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %row_s13249, {ptr, ptr} %fat.35)
  %t37 = add i32 %__level, 0  ; the master in hand
  %t38 = add i32 %t37, 1  ; the callee's activation level
  %t39 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s13248, {ptr, ptr} %fat.31, {ptr, ptr} %t36, i32 %t38, i32 %t39)
  ; [bookmark_api.adb:79:7]
  ; CALL Member
  ; apply Member (procedure)
  %t41 = getelementptr [5 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd7, 1
  ; apply Text (function)
  %t45 = getelementptr [5 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd8, 1
  %t48 = call {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %row_s13249, {ptr, ptr} %fat.47)
  %t49 = add i32 %__level, 0  ; the master in hand
  %t50 = add i32 %t49, 1  ; the callee's activation level
  %t51 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s13248, {ptr, ptr} %fat.43, {ptr, ptr} %t48, i32 %t50, i32 %t51)
  ; [bookmark_api.adb:80:7]
  ; CALL Member
  ; apply Member (procedure)
  %t53 = getelementptr [4 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd9, 1
  ; apply Text (function)
  %t57 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr @.bnd10, 1
  %t60 = call {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %row_s13249, {ptr, ptr} %fat.59)
  %t61 = add i32 %__level, 0  ; the master in hand
  %t62 = add i32 %t61, 1  ; the callee's activation level
  %t63 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s13248, {ptr, ptr} %fat.55, {ptr, ptr} %t60, i32 %t62, i32 %t63)
  ; [bookmark_api.adb:81:7]
  ; CALL Member
  ; apply Member (procedure)
  %t65 = getelementptr [7 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd11, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Rfc3339 (function)
  ; apply To_Microseconds (function)
  %t68 = load i64, ptr %created_s13250
  %t69 = call i64 @sparrow__times__to_microseconds_s2798457269(i64 %t68)
  %t70 = call i192 @sparrow__times__rfc3339_s3411323312(i64 %t69)
  store i192 %t70, ptr %t71, align 8
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr @.bnd12, 1
  %t74 = add i32 %__level, 0  ; the master in hand
  %t75 = add i32 %t74, 1  ; the callee's activation level
  %t76 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s13248, {ptr, ptr} %fat.67, {ptr, ptr} %fat.73, i32 %t75, i32 %t76)
  ; [bookmark_api.adb:82:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t78 = add i32 %__level, 0  ; the master in hand
  %t79 = add i32 %t78, 1  ; the callee's activation level
  %t80 = load i32, ptr %json_s13248.level  ; the level it carries
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s13248, i32 %t79, i32 %t80)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Send_Bookmark
  ; [bookmark_api.adb:86:4]
; ============================================================
define void @bookmark_api__send_bookmark_s4028073222(ptr nonnull noalias dereferenceable(51) %p0, ptr nonnull noalias dereferenceable(13) %p1, i16 %p2) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %status_s13254 = alloca i16
  %t9 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_2
  %t10 = load i64, ptr @__rt_cbnd_2
  store i64 %t10, ptr %t9
  %json_s13255 = alloca [203 x i8], align 8  ; record type
  %t20 = alloca ptr
  %t39 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L144, label %L143, !prof !1  ; stack extent probe
L143:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L144
L144:
  %response_s13252 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %query_s13253 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i16 %p2, ptr %status_s13254
  ; [bookmark_api.adb:87:7]
  ; VAR Json : ptr
  %t7 = getelementptr i8, ptr %response_s13252, i64 23  ; field
  %t5 = getelementptr i8, ptr %t7, i64 0  ; 'Access
  %t8 = ptrtoint ptr %t5 to i64
  store i64 %t8, ptr @__rt_cbnd_2
  store i64 %t8, ptr %t9
  %t11 = getelementptr i8, ptr %json_s13255, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 203, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %json_s13255, i64 0
  %t13 = load i64, ptr %t9
  %t14 = inttoptr i64 %t13 to ptr
  %t15 = icmp eq ptr %t14, null
  br i1 %t15, label %L145, label %L146, !prof !0
L145:
  br label %L147
L147:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null exclusion)
  unreachable
L146:
  %t17 = getelementptr i8, ptr %t12, i64 0  ; field
  store ptr %t14, ptr %t17  ; .Into
  %t18 = getelementptr i8, ptr %t12, i64 0  ; field
  %t19 = load ptr, ptr %t18  ; .Into
  store ptr %t19, ptr %t20
  %t21 = getelementptr i8, ptr %t12, i64 0  ; Into disc bind
  %t22 = getelementptr i8, ptr %t12, i64 8  ; State
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 64
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L149, label %L148, !prof !1
L148:
  br label %L147  ; bound check
L149:
  %t29 = getelementptr i8, ptr %t22, i64 192  ; Current default
  %t30 = trunc i32 %t23 to i8
  store i8 %t30, ptr %t29
  %t32 = getelementptr i8, ptr %t22, i64 193  ; Done default
  store i8 0, ptr %t32
  %t34 = getelementptr i8, ptr %t22, i64 194  ; Sound default
  store i8 1, ptr %t34
  %t37 = getelementptr i8, ptr %t22, i64 0  ; Levels
  %t41 = icmp uge i64 0, 64
  br i1 %t41, label %L153, label %L150, !prof !5  ; -> loop.exit / loop.init
L150:
  store i64 0, ptr %t39
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L151
L151:
  %t43 = load i64, ptr %t39
  %t44 = mul i64 %t43, 3
  %t45 = getelementptr i8, ptr %t37, i64 %t44
  %t47 = getelementptr i8, ptr %t45, i64 0  ; In_Object default
  store i8 0, ptr %t47
  %t49 = getelementptr i8, ptr %t45, i64 1  ; Has_Items default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t45, i64 2  ; After_Key default
  store i8 0, ptr %t51
  br label %L152
L152:
  %t52 = add nuw i64 %t43, 1
  store i64 %t52, ptr %t39
  %t53 = icmp ult i64 %t52, 64
  br i1 %t53, label %L151, label %L153
L153:
  ; [bookmark_api.adb:89:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t55 = call i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s13253)
  %t57 = icmp ne i8 %t55, 0
  %t58 = xor i1 %t57, 1
  %t56 = zext i1 %t58 to i8
  %t59 = icmp ne i8 %t56, 0
  br i1 %t59, label %L155, label %L156  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L155:
  ; [bookmark_api.adb:90:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t62 = getelementptr [16 x i8], ptr @.str12, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd13, 1
  call void @bookmark_api__send_error_s3479104604(ptr %response_s13252, i16 404, {ptr, ptr} %fat)
  ; [bookmark_api.adb:91:10]
  ; RETURN from Send_Bookmark
  ret void
L156:
  br label %L154
  ; -- END IF
L154:
  ; [bookmark_api.adb:93:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t66 = load i16, ptr %status_s13254, !range !8
  %t67 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s13252, i16 %t66, {ptr, ptr} %t67)
  ; [bookmark_api.adb:94:7]
  ; CALL Write_Bookmark
  ; apply Write_Bookmark (procedure)
  %t70 = add i32 1, 0  ; static level of the master in hand
  %t71 = add i32 %t70, 1  ; the callee's activation level
  %t72 = add i32 1, 0  ; static level
  call void @bookmark_api__write_bookmark_s3521470729(ptr %json_s13255, ptr %query_s13253, i32 %t71, i32 %t72)
  ret void
}


; ============================================================
; FUNCTION Authorized
  ; [bookmark_api.adb:101:4]
; ============================================================
define i8 @bookmark_api__authorized_s4048297390(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %claims_s13259 = alloca [1057 x i8], align 8  ; record type
  %t54 = alloca i32
  %t57 = alloca i32
  %t91 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %valid_s13260 = alloca i8, align 4
  %t232 = alloca i8  ; copy-in/copy-out temp
  %t278 = alloca ptr
  %t294 = alloca ptr
  %t304 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L158, label %L157, !prof !1  ; stack extent probe
L157:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L158
L158:
  %request_s13257 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13258 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L159
L161:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L160
L159:
  ; [bookmark_api.adb:104:7]
  ; VAR Claims : ptr
  %t11 = getelementptr i8, ptr %claims_s13259, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 1057, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %claims_s13259, i64 0
  %t16 = icmp sge i32 16, 1
  %t17 = icmp sle i32 16, 1048576
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L164, label %L163, !prof !1
L163:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L164:
  %t22 = getelementptr i8, ptr %t12, i64 0  ; field
  store i32 16, ptr %t22  ; .Node_Capacity
  %t26 = icmp sge i32 1024, 1
  %t27 = icmp sle i32 1024, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L166, label %L165, !prof !1
L165:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L166:
  %t32 = getelementptr i8, ptr %t12, i64 4  ; field
  store i32 1024, ptr %t32  ; .Text_Capacity
  %t35 = icmp sgt i32 1, 1024
  br i1 %t35, label %L167, label %L168
L168:
  %t38 = icmp sge i32 1, 1
  %t39 = icmp sle i32 1, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L170, label %L169, !prof !1
L169:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  %t42 = inttoptr i64 %t41 to ptr
  store ptr %t42, ptr @__current_exception  ; bound check
  %t43 = load ptr, ptr @__pending_detail
  store ptr %t43, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L170:
  %t46 = icmp sge i32 1024, 1
  %t47 = icmp sle i32 1024, 2147483647
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L172, label %L171, !prof !1
L171:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  %t50 = inttoptr i64 %t49 to ptr
  store ptr %t50, ptr @__current_exception  ; bound check
  %t51 = load ptr, ptr @__pending_detail
  store ptr %t51, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L172:
  br label %L167
L167:
  %t52 = getelementptr i8, ptr %t12, i64 0  ; field
  %t53 = load i32, ptr %t52  ; .Node_Capacity
  store i32 %t53, ptr %t54
  %t55 = getelementptr i8, ptr %t12, i64 4  ; field
  %t56 = load i32, ptr %t55  ; .Text_Capacity
  store i32 %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t12, i64 0  ; Node_Capacity disc bind
  %t59 = getelementptr i8, ptr %t12, i64 4  ; Text_Capacity disc bind
  %t60 = add i32 0, 0
  %t63 = icmp sge i32 %t60, 0
  %t64 = icmp sle i32 %t60, 1048576
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L174, label %L173, !prof !1
L173:
  %t66 = ptrtoint ptr @__exc.constraint_error to i64
  %t67 = inttoptr i64 %t66 to ptr
  store ptr %t67, ptr @__current_exception  ; bound check
  %t68 = load ptr, ptr @__pending_detail
  store ptr %t68, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L174:
  %t69 = getelementptr i8, ptr %t12, i64 24  ; Node_Total default
  store i32 %t60, ptr %t69
  %t71 = load i32, ptr %t57
  %t72 = sext i32 1 to i64
  %t73 = sext i32 %t71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = mul i64 %t77, 1
  %t79 = icmp slt i64 %t78, 0
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = icmp ugt i64 %t80, 2147483647
  br i1 %t81, label %L175, label %L176, !prof !0
L175:
  %t82 = ptrtoint ptr @__exc.storage_error to i64
  %t83 = inttoptr i64 %t82 to ptr
  store ptr %t83, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t84 = load ptr, ptr @__pending_detail
  store ptr %t84, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L176:
  %stack.now.85 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.86 = ptrtoint ptr %stack.now.85 to i64
  %frame.reaches = sub i64 %stack.now.addr.86, %t80  ; where this frame reaches
  %stack.floor.88 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.89 = icmp ugt i64 %frame.reaches, %stack.floor.88
  br i1 %stack.fits.89, label %L178, label %L177, !prof !1  ; stack extent probe
L177:
  invoke void @__ada_stack_check(i64 %t80)  ; storage exhaustion check
          to label %L179 unwind label %L162
L179:
  br label %L178
L178:
  %t90 = alloca i8, i64 %t80, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t90)
  %t92 = icmp sgt i32 1, %t71
  br i1 %t92, label %L183, label %L180, !prof !5  ; -> loop.exit / loop.init
L180:
  store i32 1, ptr %t91
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L181
L181:
  %t94 = load i32, ptr %t91
  %t95 = sub i32 %t94, 1
  %t96 = add i8 0, 32
  %t99 = zext i8 %t96 to i32
  %t100 = icmp sge i32 %t99, 0
  %t101 = icmp sle i32 %t99, 255
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L185, label %L184, !prof !1
L184:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  %t104 = inttoptr i64 %t103 to ptr
  store ptr %t104, ptr @__current_exception  ; bound check
  %t105 = load ptr, ptr @__pending_detail
  store ptr %t105, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L185:
  %t106 = getelementptr i8, ptr %t90, i32 %t95
  store i8 %t96, ptr %t106
  br label %L182
L182:
  %t107 = icmp eq i32 %t94, %t71
  br i1 %t107, label %L183, label %L186  ; -> loop.exit / loop.inc
L186:
  %t108 = add nsw i32 %t94, 1
  store i32 %t108, ptr %t91
  br label %L181
L183:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t71, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t116 = icmp ne i32 1, 1
  br i1 %t116, label %L187, label %L188, !prof !0
L187:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; record component array default does not slide
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L188:
  %t120 = getelementptr i8, ptr %t12, i64 28  ; Text default
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.125
  %t127 = sext i32 %a1.first to i64
  %t128 = sext i32 %a1.last to i64
  %t129 = sub i64 %t128, %t127
  %t130 = add i64 %t129, 1
  %t131 = icmp sgt i64 %t127, %t128
  %t132 = select i1 %t131, i64 0, i64 %t130
  call void @llvm.memcpy.p0.p0.i64(ptr %t120, ptr %a.data, i64 %t132, i1 false)
  %t133 = add i32 0, 0
  %t136 = icmp sge i32 %t133, 0
  %t137 = icmp sle i32 %t133, 2147483647
  %t138 = and i1 %t136, %t137
  br i1 %t138, label %L190, label %L189, !prof !1
L189:
  %t139 = ptrtoint ptr @__exc.constraint_error to i64
  %t140 = inttoptr i64 %t139 to ptr
  store ptr %t140, ptr @__current_exception  ; bound check
  %t141 = load ptr, ptr @__pending_detail
  store ptr %t141, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L190:
  %t142 = getelementptr i8, ptr %t12, i64 0
  %t143 = load i32, ptr %t142  ; instance discriminant
  %t144 = sext i32 %t143 to i64
  %t145 = getelementptr i8, ptr %t12, i64 4
  %t146 = load i32, ptr %t145  ; instance discriminant
  %t147 = sext i32 %t146 to i64
  %t150 = add i64 0, 4
  %t152 = add i64 %t150, 4
  %t154 = add i64 %t152, 16
  %t156 = add i64 %t154, 4
  %t159 = sext i64 1 to i128
  %t160 = sext i64 %t147 to i128
  %t161 = sub i128 %t160, %t159
  %t162 = add i128 %t161, 1
  %t163 = icmp sgt i128 %t159, %t160
  %t164 = select i1 %t163, i128 0, i128 %t162
  %t165 = trunc i128 %t164 to i64
  %t166 = mul i64 1, %t165
  %t167 = add i64 %t156, %t166
  %t168 = getelementptr i8, ptr %t12, i64 %t167  ; Text_Length rt default
  store i32 %t133, ptr %t168
  %t170 = getelementptr i8, ptr %t12, i64 0
  %t171 = load i32, ptr %t170  ; instance discriminant
  %t172 = sext i32 %t171 to i64
  %t173 = getelementptr i8, ptr %t12, i64 4
  %t174 = load i32, ptr %t173  ; instance discriminant
  %t175 = sext i32 %t174 to i64
  %t178 = add i64 0, 4
  %t180 = add i64 %t178, 4
  %t182 = add i64 %t180, 16
  %t184 = add i64 %t182, 4
  %t187 = sext i64 1 to i128
  %t188 = sext i64 %t175 to i128
  %t189 = sub i128 %t188, %t187
  %t190 = add i128 %t189, 1
  %t191 = icmp sgt i128 %t187, %t188
  %t192 = select i1 %t191, i128 0, i128 %t190
  %t193 = trunc i128 %t192 to i64
  %t194 = mul i64 1, %t193
  %t195 = add i64 %t184, %t194
  %t197 = add i64 %t195, 4
  %t198 = getelementptr i8, ptr %t12, i64 %t197  ; Parsed rt default
  store i8 0, ptr %t198
  %t199 = getelementptr i8, ptr %t12, i64 8  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t199  ; access default = null
  %t201 = getelementptr i8, ptr %t12, i64 4  ; field
  %t202 = load i32, ptr %t201  ; .Text_Capacity
  %t203 = icmp sgt i32 1, %t202
  br i1 %t203, label %L191, label %L192
L192:
  %t206 = icmp sge i32 1, 1
  %t207 = icmp sle i32 1, 2147483647
  %t208 = and i1 %t206, %t207
  br i1 %t208, label %L194, label %L193, !prof !1
L193:
  %t209 = ptrtoint ptr @__exc.constraint_error to i64
  %t210 = inttoptr i64 %t209 to ptr
  store ptr %t210, ptr @__current_exception  ; bound check
  %t211 = load ptr, ptr @__pending_detail
  store ptr %t211, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L194:
  %t214 = icmp sge i32 %t202, 1
  %t215 = icmp sle i32 %t202, 2147483647
  %t216 = and i1 %t214, %t215
  br i1 %t216, label %L196, label %L195, !prof !1
L195:
  %t217 = ptrtoint ptr @__exc.constraint_error to i64
  %t218 = inttoptr i64 %t217 to ptr
  store ptr %t218, ptr @__current_exception  ; bound check
  %t219 = load ptr, ptr @__pending_detail
  store ptr %t219, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L196:
  br label %L191
L191:
  invoke void @sparrow__json__document.initialize(ptr %claims_s13259)
          to label %L197 unwind label %L162
L197:
  store i32 1, ptr %t7
  ; [bookmark_api.adb:105:7]
  ; VAR Valid : i8
  ; [bookmark_api.adb:107:7]
  ; CALL Verify
  ; apply Verify (procedure)
  ; apply Bearer_Token (function)
  ; apply Header (function)
  %t223 = getelementptr [13 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.224 = insertvalue {ptr, ptr} undef, ptr %t223, 0
  %fat.225 = insertvalue {ptr, ptr} %fat.data.224, ptr @.bnd14, 1
  %t226 = invoke {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr %request_s13257, {ptr, ptr} %fat.225)
          to label %L198 unwind label %L162
L198:
  %t227 = invoke {ptr, ptr} @sparrow__jwt__bearer_token_s2511072277({ptr, ptr} %t226)
          to label %L199 unwind label %L162
L199:
  ; apply Now (function)
  %t229 = invoke i64 @sparrow__http__requests__now_s2724145426(ptr %request_s13257)
          to label %L200 unwind label %L162
L200:
  %t233 = load i8, ptr %valid_s13260
  store i8 %t233, ptr %t232  ; copy-in
  invoke void @sparrow__jwt__verify_s3987756841(ptr @bookmark_api__signing_key, {ptr, ptr} %t227, i64 %t229, ptr %claims_s13259, ptr %t232, i8 1)
          to label %L201 unwind label %L162
L201:
  %t236 = getelementptr i8, ptr %claims_s13259, i64 0  ; field
  %t237 = load i32, ptr %t236  ; .Node_Capacity
  %t238 = icmp eq i32 %t237, 16
  br i1 %t238, label %L203, label %L202, !prof !1
L202:
  %t239 = ptrtoint ptr @__exc.constraint_error to i64
  %t240 = inttoptr i64 %t239 to ptr
  store ptr %t240, ptr @__current_exception  ; discriminant check failed
  %t241 = load ptr, ptr @__pending_detail
  store ptr %t241, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L203:
  %t243 = getelementptr i8, ptr %claims_s13259, i64 4  ; field
  %t244 = load i32, ptr %t243  ; .Text_Capacity
  %t245 = icmp eq i32 %t244, 1024
  br i1 %t245, label %L205, label %L204, !prof !1
L204:
  %t246 = ptrtoint ptr @__exc.constraint_error to i64
  %t247 = inttoptr i64 %t246 to ptr
  store ptr %t247, ptr @__current_exception  ; discriminant check failed
  %t248 = load ptr, ptr @__pending_detail
  store ptr %t248, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L205:
  %t249 = load i8, ptr %t232  ; copy-out
  %t252 = sext i8 %t249 to i32
  %t253 = icmp sge i32 %t252, 0
  %t254 = icmp sle i32 %t252, 1
  %t255 = and i1 %t253, %t254
  br i1 %t255, label %L207, label %L206, !prof !1
L206:
  %t256 = ptrtoint ptr @__exc.constraint_error to i64
  %t257 = inttoptr i64 %t256 to ptr
  store ptr %t257, ptr @__current_exception  ; bound check
  %t258 = load ptr, ptr @__pending_detail
  store ptr %t258, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L207:
  store i8 %t249, ptr %valid_s13260  ; OUT param copy-back
  ; [bookmark_api.adb:110:7]
  ; IF statement
  ; -- evaluate condition
  %t259 = load i8, ptr %valid_s13260
  %t261 = icmp ne i8 %t259, 0
  %t262 = xor i1 %t261, 1
  %t260 = zext i1 %t262 to i8
  %t263 = icmp ne i8 %t260, 0
  br i1 %t263, label %L209, label %L210  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L209:
  ; [bookmark_api.adb:111:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t265 = getelementptr [16 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.266 = insertvalue {ptr, ptr} undef, ptr %t265, 0
  %fat.267 = insertvalue {ptr, ptr} %fat.data.266, ptr @.bnd15, 1
  %t268 = getelementptr [6 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.269 = insertvalue {ptr, ptr} undef, ptr %t268, 0
  %fat.270 = insertvalue {ptr, ptr} %fat.data.269, ptr @.bnd16, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s13258, {ptr, ptr} %fat.267, {ptr, ptr} %fat.270)
          to label %L211 unwind label %L162
L211:
  ; [bookmark_api.adb:112:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t273 = getelementptr [32 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %t273, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr @.bnd17, 1
  invoke void @bookmark_api__send_error_s3479104604(ptr %response_s13258, i16 401, {ptr, ptr} %fat.275)
          to label %L212 unwind label %L162
L212:
  br label %L208
L210:
  br label %L208
  ; -- END IF
L208:
  ; [bookmark_api.adb:114:7]
  ; RETURN from Authorized
  %t276 = load i8, ptr %valid_s13260
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t277 = call ptr @__ada_master_current()
  store ptr %t277, ptr %t278
  br label %L213
L215:
  %t279 = load ptr, ptr %t278
  call void @__ada_master_unwind(ptr %t279)
  br label %L214
L213:
  br label %L217
L217:
  %t280 = load i32, ptr %t7
  switch i32 %t280, label %L218 [ i32 1, label %L219 ]
L219:
  store i32 0, ptr %t7
  invoke void @sparrow__json__document.finalize(ptr %claims_s13259)
          to label %L220 unwind label %L216
L220:
  br label %L217
L216:
  %t283 = landingpad { ptr, i32 }
          cleanup
  br label %L215
L214:
  store i8 1, ptr @__finalize_failed
  br label %L217
L218:
  %t284 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L221, label %L222, !prof !0
L221:
  %t286 = ptrtoint ptr @__exc.program_error to i64
  %t287 = inttoptr i64 %t286 to ptr
  store ptr %t287, ptr @__current_exception  ; a Finalize propagated an exception
  %t288 = load ptr, ptr @__pending_detail
  store ptr %t288, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L161
L222:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t276
L162:
  %t290 = landingpad { ptr, i32 }
          cleanup
  br label %L161
L160:
  %t291 = call i64 @__ada_current_exception()
  %t292 = load ptr, ptr @__reported_detail
  %t293 = call ptr @__ada_master_current()
  store ptr %t293, ptr %t294
  br label %L224
L226:
  %t295 = load ptr, ptr %t294
  call void @__ada_master_unwind(ptr %t295)
  br label %L225
L224:
  br label %L228
L228:
  %t296 = load i32, ptr %t7
  switch i32 %t296, label %L229 [ i32 1, label %L230 ]
L230:
  store i32 0, ptr %t7
  invoke void @sparrow__json__document.finalize(ptr %claims_s13259)
          to label %L231 unwind label %L227
L231:
  br label %L228
L227:
  %t299 = landingpad { ptr, i32 }
          cleanup
  br label %L226
L225:
  store i8 1, ptr @__finalize_failed
  br label %L228
L229:
  %t300 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L232, label %L233, !prof !0
L232:
  br label %L234
L234:
  %t302 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t302)  ; a Finalize propagated an exception
  unreachable
L233:
  store ptr %t292, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t291)  ; propagates after finalization
  unreachable
L223:
  %t303 = call ptr @__ada_master_current()
  store ptr %t303, ptr %t304
  br label %L235
L237:
  %t305 = load ptr, ptr %t304
  call void @__ada_master_unwind(ptr %t305)
  br label %L236
L235:
  br label %L239
L239:
  %t306 = load i32, ptr %t7
  switch i32 %t306, label %L240 [ i32 1, label %L241 ]
L241:
  store i32 0, ptr %t7
  invoke void @sparrow__json__document.finalize(ptr %claims_s13259)
          to label %L242 unwind label %L238
L242:
  br label %L239
L238:
  %t309 = landingpad { ptr, i32 }
          cleanup
  br label %L237
L236:
  store i8 1, ptr @__finalize_failed
  br label %L239
L240:
  %t310 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t311 = icmp ne i8 %t310, 0
  br i1 %t311, label %L243, label %L244, !prof !0
L243:
  br label %L234  ; a Finalize propagated an exception
L244:
  %ss.mark.held.312 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.312)  ; secondary stack master left
  br label %L234  ; missing return
}

  ; [bookmark_api.adb:118:4]
  ; CONST Bookmark_Rules : {ptr, ptr}
@bookmark_api__bookmark_rules.data = linkonce_odr global [3 x [94 x i8]] zeroinitializer
@bookmark_api__bookmark_rules.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 3 }
@bookmark_api__bookmark_rules = linkonce_odr constant {ptr, ptr} { ptr @bookmark_api__bookmark_rules.data, ptr @bookmark_api__bookmark_rules.bounds }

; ============================================================
; FUNCTION Acceptable
  ; [bookmark_api.adb:124:4]
; ============================================================
define i8 @bookmark_api__acceptable_s2467062832(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1, ptr nonnull readonly %p2) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %url_s13266 = alloca {ptr, ptr}
  %t80 = alloca i1  ; whether the elements agree
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t184 = alloca i1  ; whether the elements agree
  %a.bounds.slot.224 = alloca [2 x i32]  ; bounds for 1 dims
  %t260 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L246, label %L245, !prof !1  ; stack extent probe
L245:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L246
L246:
  %request_s13263 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13264 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %fields_s13265 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [bookmark_api.adb:125:7]
  ; CONST Url : {ptr, ptr}
  ; apply Text (function)
  %t8 = getelementptr [3 x i8], ptr @.str17, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  %t11 = getelementptr [0 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd19, 1
  %t15 = call {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s13265, {ptr, ptr} %fat, {ptr, ptr} %fat.13, i32 1)
  store {ptr, ptr} %t15, ptr %url_s13266  ; the object IS the result
  ; [bookmark_api.adb:127:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Content_Type (function)
  %t17 = getelementptr [16 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd20, 1
  %t20 = call i8 @sparrow__http__requests__has_content_type_s3153714850(ptr %request_s13263, {ptr, ptr} %fat.19)
  %t22 = icmp ne i8 %t20, 0
  %t23 = xor i1 %t22, 1
  %t21 = zext i1 %t23 to i8
  %t24 = icmp ne i8 %t21, 0
  br i1 %t24, label %L248, label %L249  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L248:
  ; [bookmark_api.adb:128:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t27 = getelementptr [21 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.28 = insertvalue {ptr, ptr} undef, ptr %t27, 0
  %fat.29 = insertvalue {ptr, ptr} %fat.data.28, ptr @.bnd21, 1
  call void @bookmark_api__send_error_s3479104604(ptr %response_s13264, i16 415, {ptr, ptr} %fat.29)
  ; [bookmark_api.adb:129:10]
  ; RETURN from Acceptable
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0

  ; -- ELSIF #1
  ; [bookmark_api.adb:130:7]
L249:
  ; apply Is_Valid (function)
  %t33 = call i8 @sparrow__json__is_valid_s2705485922(ptr %fields_s13265)
  %t35 = icmp ne i8 %t33, 0
  %t36 = xor i1 %t35, 1
  %t34 = zext i1 %t36 to i8
  %t37 = icmp ne i8 %t34, 0
  br i1 %t37, label %L250, label %L251  ; ELSIF cond
L250:
  ; [bookmark_api.adb:131:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t40 = getelementptr [20 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd22, 1
  call void @bookmark_api__send_error_s3479104604(ptr %response_s13264, i16 400, {ptr, ptr} %fat.42)
  ; [bookmark_api.adb:132:10]
  ; RETURN from Acceptable
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.44 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.44)  ; leaving every secondary stack master
  ret i8 0

  ; -- ELSIF #2
  ; [bookmark_api.adb:133:7]
L251:
  ; apply Problem (function)
  %t46 = load {ptr, ptr}, ptr @bookmark_api__bookmark_rules
  %t48 = call {ptr, ptr} @sparrow__json__problem_s3900233084(ptr %fields_s13265, {ptr, ptr} %t46, i32 1)
  %t49 = getelementptr [0 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.50 = insertvalue {ptr, ptr} undef, ptr %t49, 0
  %fat.51 = insertvalue {ptr, ptr} %fat.data.50, ptr @.bnd23, 1
  %a.bounds = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t57 = sext i32 %a1.first to i64
  %t58 = sext i32 %a1.last to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %a.bounds.63 = extractvalue {ptr, ptr} %fat.51, 1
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
  %t74 = icmp eq i64 %t62, %t73
  %a.data = extractvalue {ptr, ptr} %t48, 0
  %a.data.76 = extractvalue {ptr, ptr} %fat.51, 0
  %t77 = icmp eq i64 %t62, 0
  %t78 = icmp eq i64 %t73, 0
  %t79 = and i1 %t77, %t78
  store i1 %t74, ptr %t80
  br i1 %t74, label %L252, label %L253
L252:
  %t81 = call i32 @memcmp (ptr %a.data, ptr %a.data.76, i64 %t62)
  %t82 = icmp eq i32 %t81, 0
  store i1 %t82, ptr %t80
  br label %L253
L253:
  %t83 = load i1, ptr %t80
  %t84 = or i1 %t79, %t83
  %t85 = xor i1 %t84, 1
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L254, label %L255  ; ELSIF cond
L254:
  ; [bookmark_api.adb:134:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  ; apply Problem (function)
  %t91 = load {ptr, ptr}, ptr @bookmark_api__bookmark_rules
  %t93 = call {ptr, ptr} @sparrow__json__problem_s3900233084(ptr %fields_s13265, {ptr, ptr} %t91, i32 1)
  call void @bookmark_api__send_error_s3479104604(ptr %response_s13264, i16 422, {ptr, ptr} %t93)
  ; [bookmark_api.adb:135:10]
  ; RETURN from Acceptable
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.95 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.95)  ; leaving every secondary stack master
  ret i8 0

  ; -- ELSIF #3
  ; [bookmark_api.adb:136:7]
L255:
  %t97 = load {ptr, ptr}, ptr %url_s13266
  %a.bounds.98 = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %t103 = sext i32 %a1.first.100 to i64
  %t104 = sext i32 %a1.last.102 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = add i32 0, 7
  %t111 = sext i32 %t109 to i64
  %t110 = icmp sgt i64 %t108, %t111
  %t112 = zext i1 %t110 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_check258
Landthen_check258:
  br i1 %t113, label %Landthen_right256, label %Landthen_done257
Landthen_right256:
  ; apply Url (symbol)
  %t114 = load {ptr, ptr}, ptr %url_s13266
  %a.data.115 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.116 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t122 = load {ptr, ptr}, ptr %url_s13266
  %a.bounds.123 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %t127 = load {ptr, ptr}, ptr %url_s13266
  %a.bounds.128 = extractvalue {ptr, ptr} %t127, 1
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  %a1.first.130 = load i32, ptr %a1.first.addr.129
  %t131 = add i32 0, 6
  %t133 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.130, i32 %t131)
  %t134 = extractvalue {i32, i1} %t133, 0
  %t135 = extractvalue {i32, i1} %t133, 1
  br i1 %t135, label %L259, label %L260, !prof !0
L259:
  br label %L261
L261:
  %t136 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t136)  ; arithmetic overflow
  unreachable
L260:
  %t137 = icmp slt i32 %a1.first.125, %a1.first.118
  %t138 = icmp sgt i32 %a1.first.125, %a1.last.120
  %t139 = or i1 %t137, %t138
  %t140 = icmp slt i32 %t134, %a1.first.118
  %t141 = or i1 %t139, %t140
  %t142 = icmp sgt i32 %t134, %a1.last.120
  %t143 = or i1 %t141, %t142
  %t144 = icmp sle i32 %a1.first.125, %t134
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L262, label %L263, !prof !0
L262:
  br label %L261  ; slice bound outside array
L263:
  %t146 = sub i32 %a1.first.125, %a1.first.118
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.115, i32 %t146  ; &A (slice'FIRST)
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.125, ptr %a1.first.addr.149
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t134, ptr %a1.last.addr.150
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr %a.bounds.slot, 1
  %t153 = getelementptr [7 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd24, 1
  %a.bounds.156 = extractvalue {ptr, ptr} %fat.152, 1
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
  %a.bounds.167 = extractvalue {ptr, ptr} %fat.155, 1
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
  %t178 = icmp eq i64 %t166, %t177
  %a.data.179 = extractvalue {ptr, ptr} %fat.152, 0
  %a.data.180 = extractvalue {ptr, ptr} %fat.155, 0
  %t181 = icmp eq i64 %t166, 0
  %t182 = icmp eq i64 %t177, 0
  %t183 = and i1 %t181, %t182
  store i1 %t178, ptr %t184
  br i1 %t178, label %L264, label %L265
L264:
  %t185 = call i32 @memcmp (ptr %a.data.179, ptr %a.data.180, i64 %t166)
  %t186 = icmp eq i32 %t185, 0
  store i1 %t186, ptr %t184
  br label %L265
L265:
  %t187 = load i1, ptr %t184
  %t188 = or i1 %t183, %t187
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br label %Lorelse_check268
Lorelse_check268:
  br i1 %t190, label %Lorelse_done267, label %Lorelse_right266
Lorelse_right266:
  ; apply Url (symbol)
  %t191 = load {ptr, ptr}, ptr %url_s13266
  %a.data.192 = extractvalue {ptr, ptr} %t191, 0
  %a.bounds.193 = extractvalue {ptr, ptr} %t191, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t199 = load {ptr, ptr}, ptr %url_s13266
  %a.bounds.200 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.201 = getelementptr inbounds i32, ptr %a.bounds.200, i32 0
  %a1.first.202 = load i32, ptr %a1.first.addr.201
  %t204 = load {ptr, ptr}, ptr %url_s13266
  %a.bounds.205 = extractvalue {ptr, ptr} %t204, 1
  %a1.first.addr.206 = getelementptr inbounds i32, ptr %a.bounds.205, i32 0
  %a1.first.207 = load i32, ptr %a1.first.addr.206
  %t208 = add i32 0, 7
  %t210 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.207, i32 %t208)
  %t211 = extractvalue {i32, i1} %t210, 0
  %t212 = extractvalue {i32, i1} %t210, 1
  br i1 %t212, label %L269, label %L270, !prof !0
L269:
  br label %L261  ; arithmetic overflow
L270:
  %t213 = icmp slt i32 %a1.first.202, %a1.first.195
  %t214 = icmp sgt i32 %a1.first.202, %a1.last.197
  %t215 = or i1 %t213, %t214
  %t216 = icmp slt i32 %t211, %a1.first.195
  %t217 = or i1 %t215, %t216
  %t218 = icmp sgt i32 %t211, %a1.last.197
  %t219 = or i1 %t217, %t218
  %t220 = icmp sle i32 %a1.first.202, %t211
  %t221 = and i1 %t219, %t220
  br i1 %t221, label %L271, label %L272, !prof !0
L271:
  br label %L261  ; slice bound outside array
L272:
  %t222 = sub i32 %a1.first.202, %a1.first.195
  %slice.data.223 = getelementptr inbounds [1 x i8], ptr %a.data.192, i32 %t222  ; &A (slice'FIRST)
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.slot.224, i32 0
  store i32 %a1.first.202, ptr %a1.first.addr.225
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.slot.224, i32 1
  store i32 %t211, ptr %a1.last.addr.226
  %fat.data.227 = insertvalue {ptr, ptr} undef, ptr %slice.data.223, 0
  %fat.228 = insertvalue {ptr, ptr} %fat.data.227, ptr %a.bounds.slot.224, 1
  %t229 = getelementptr [8 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.230 = insertvalue {ptr, ptr} undef, ptr %t229, 0
  %fat.231 = insertvalue {ptr, ptr} %fat.data.230, ptr @.bnd25, 1
  %a.bounds.232 = extractvalue {ptr, ptr} %fat.228, 1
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
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.231, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %t248 = sext i32 %a1.first.245 to i64
  %t249 = sext i32 %a1.last.247 to i64
  %t250 = sub i64 %t249, %t248
  %t251 = add i64 %t250, 1
  %t252 = icmp sgt i64 %t248, %t249
  %t253 = select i1 %t252, i64 0, i64 %t251
  %t254 = icmp eq i64 %t242, %t253
  %a.data.255 = extractvalue {ptr, ptr} %fat.228, 0
  %a.data.256 = extractvalue {ptr, ptr} %fat.231, 0
  %t257 = icmp eq i64 %t242, 0
  %t258 = icmp eq i64 %t253, 0
  %t259 = and i1 %t257, %t258
  store i1 %t254, ptr %t260
  br i1 %t254, label %L273, label %L274
L273:
  %t261 = call i32 @memcmp (ptr %a.data.255, ptr %a.data.256, i64 %t242)
  %t262 = icmp eq i32 %t261, 0
  store i1 %t262, ptr %t260
  br label %L274
L274:
  %t263 = load i1, ptr %t260
  %t264 = or i1 %t259, %t263
  %t265 = zext i1 %t264 to i8
  %t266 = icmp ne i8 %t265, 0
  br label %Lorelse_merge275
Lorelse_merge275:
  br label %Lorelse_done267
Lorelse_done267:
  %t267 = phi i1 [ true, %Lorelse_check268 ], [ %t266, %Lorelse_merge275 ]
  %t268 = zext i1 %t267 to i8
  %t269 = icmp ne i8 %t268, 0
  br label %Landthen_merge276
Landthen_merge276:
  br label %Landthen_done257
Landthen_done257:
  %t270 = phi i1 [ false, %Landthen_check258 ], [ %t269, %Landthen_merge276 ]
  %t271 = zext i1 %t270 to i8
  %t273 = icmp ne i8 %t271, 0
  %t274 = xor i1 %t273, 1
  %t272 = zext i1 %t274 to i8
  %t275 = icmp ne i8 %t272, 0
  br i1 %t275, label %L277, label %L278  ; ELSIF cond
L277:
  ; [bookmark_api.adb:139:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t278 = getelementptr [33 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.279 = insertvalue {ptr, ptr} undef, ptr %t278, 0
  %fat.280 = insertvalue {ptr, ptr} %fat.data.279, ptr @.bnd26, 1
  call void @bookmark_api__send_error_s3479104604(ptr %response_s13264, i16 422, {ptr, ptr} %fat.280)
  ; [bookmark_api.adb:140:10]
  ; RETURN from Acceptable
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.282 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.282)  ; leaving every secondary stack master
  ret i8 0
L278:
  br label %L247
  ; -- END IF
L247:
  ; [bookmark_api.adb:142:7]
  ; RETURN from Acceptable
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.284 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.284)  ; leaving every secondary stack master
  ret i8 1
}


; ============================================================
; PROCEDURE Bind_Fields
  ; [bookmark_api.adb:146:4]
; ============================================================
define void @bookmark_api__bind_fields_s4104836219(ptr nonnull noalias dereferenceable(13) %p0, ptr nonnull readonly %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L280, label %L279, !prof !1  ; stack extent probe
L279:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L280
L280:
  %query_s13268 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %fields_s13269 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [bookmark_api.adb:147:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t8 = add i32 0, 1
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L282, label %L281, !prof !1
L281:
  br label %L283
L283:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L282:
  ; apply Text (function)
  %t16 = getelementptr [3 x i8], ptr @.str26, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd27, 1
  %t19 = getelementptr [0 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd28, 1
  %t23 = call {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s13269, {ptr, ptr} %fat, {ptr, ptr} %fat.21, i32 1)
  call void @sparrow__sqlite__bind_s4090000978(ptr %query_s13268, i32 %t8, {ptr, ptr} %t23)
  ; [bookmark_api.adb:148:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t25 = add i32 0, 2
  %t28 = icmp sge i32 %t25, 1
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L285, label %L284, !prof !1
L284:
  br label %L283  ; bound check
L285:
  ; apply Text (function)
  %t32 = getelementptr [5 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd29, 1
  %t35 = getelementptr [0 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd30, 1
  %t39 = call {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s13269, {ptr, ptr} %fat.34, {ptr, ptr} %fat.37, i32 1)
  call void @sparrow__sqlite__bind_s4090000978(ptr %query_s13268, i32 %t25, {ptr, ptr} %t39)
  ; [bookmark_api.adb:149:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t41 = add i32 0, 3
  %t44 = icmp sge i32 %t41, 1
  %t45 = icmp sle i32 %t41, 2147483647
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L287, label %L286, !prof !1
L286:
  br label %L283  ; bound check
L287:
  ; apply Text (function)
  %t48 = getelementptr [4 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd31, 1
  %t51 = getelementptr [0 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd32, 1
  %t55 = call {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s13269, {ptr, ptr} %fat.50, {ptr, ptr} %fat.53, i32 1)
  call void @sparrow__sqlite__bind_s4090000978(ptr %query_s13268, i32 %t41, {ptr, ptr} %t55)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Contains_Pattern
  ; [bookmark_api.adb:153:4]
; ============================================================
define {ptr, ptr} @bookmark_api__contains_pattern_s2479921647({ptr, ptr} %p0) {
entry:
  %text_s13271 = alloca {ptr, ptr}
  %result_s13272 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s13273 = alloca i32
  %symbol__component_s13274 = alloca ptr  ; the component this iteration names
  %t85 = alloca i64  ; which component the iteration is at
  %t107 = alloca i1  ; membership choices
  %a.bounds.slot.254 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s13271
  ; [bookmark_api.adb:154:7]
  ; VAR Result : {ptr, ptr}
  %t5 = add i32 0, 2
  %t7 = load {ptr, ptr}, ptr %text_s13271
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
  %t20 = sext i32 %t5 to i64
  %t21 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t20, i64 %t18)
  %t22 = extractvalue {i64, i1} %t21, 0
  %t23 = extractvalue {i64, i1} %t21, 1
  br i1 %t23, label %L290, label %L291, !prof !0
L290:
  br label %L292
L292:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L291:
  %t25 = add i32 0, 2
  %t27 = sext i32 %t25 to i64
  %t28 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t22, i64 %t27)
  %t29 = extractvalue {i64, i1} %t28, 0
  %t30 = extractvalue {i64, i1} %t28, 1
  br i1 %t30, label %L293, label %L294, !prof !0
L293:
  br label %L292  ; arithmetic overflow
L294:
  %t32 = trunc i64 %t29 to i32
  %t35 = icmp slt i32 1, 1
  %t36 = icmp sgt i32 %t32, 2147483647
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 1, %t32
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L295, label %L296, !prof !0
L295:
  br label %L292  ; index range not compatible with index subtype
L296:
  %t41 = trunc i64 %t29 to i32
  %t42 = sext i32 1 to i64
  %t43 = sext i32 %t41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %t48 = mul i64 %t47, 1
  %t49 = icmp ugt i64 %t48, 2147483647
  br i1 %t49, label %L297, label %L298, !prof !0
L297:
  br label %L299
L299:
  %t50 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t50)  ; array object size exceeds INTEGER range
  unreachable
L298:
  %stack.now.51 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.52 = ptrtoint ptr %stack.now.51 to i64
  %frame.reaches = sub i64 %stack.now.addr.52, %t48  ; where this frame reaches
  %stack.floor.54 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.55 = icmp ugt i64 %frame.reaches, %stack.floor.54
  br i1 %stack.fits.55, label %L301, label %L300, !prof !1  ; stack extent probe
L300:
  call void @__ada_stack_check(i64 %t48)  ; storage exhaustion check
  br label %L301
L301:
  %t56 = alloca i8, i64 %t48, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t56)
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t41, ptr %a1.last.addr.59
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s13272
  ; [bookmark_api.adb:155:7]
  ; VAR Last : i32
  %t62 = add i32 0, 1
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t62, ptr %last_s13273
  ; [bookmark_api.adb:157:7]
  ; ASSIGN indexed/slice :=
  %t63 = load {ptr, ptr}, ptr %result_s13272
  %a.data = extractvalue {ptr, ptr} %t63, 0
  %a.bounds.65 = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t70 = add i32 0, 1
  %a.last = sext i32 %t70 to i64
  %t72 = sext i32 %a1.first.67 to i64
  %t73 = sext i32 %a1.last.69 to i64
  %index.offset = sub i64 %a.last, %t72  ; index - first
  %t75 = sub i64 %t73, %t72
  %t76 = add i64 %t75, 1
  %t77 = icmp slt i64 %t76, 1
  %index.room = select i1 %t77, i64 0, i64 %t76  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L302, label %L303, !prof !0
L302:
  br label %L292  ; index check failed
L303:
  %t80 = sext i32 %t70 to i64
  %t81 = sext i32 %a1.first.67 to i64
  %elt.offset = sub nsw i64 %t80, %t81  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t84 = add i8 0, 37
  ; bound check omitted: the operands confine the value to Char
  store i8 %t84, ptr %a.elt.addr  ; assignment
  ; [bookmark_api.adb:158:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t86 = load {ptr, ptr}, ptr %text_s13271
  %a.data.87 = extractvalue {ptr, ptr} %t86, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %Symbol.last = sub i64 %t98, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t98, 0
  br i1 %Symbol.none, label %L307, label %L304, !prof !5  ; -> loop.exit / loop.init
L304:
  store i64 0, ptr %t85
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L305
L305:
  %t103 = load i64, ptr %t85
  %a.elt.addr.104 = getelementptr inbounds i8, ptr %a.data.87, i64 %t103  ; &A (I)
  store ptr %a.elt.addr.104, ptr %symbol__component_s13274  ; the component this iteration names
  ; [bookmark_api.adb:159:10]
  ; IF statement
  ; -- evaluate condition
  %t106 = load ptr, ptr %symbol__component_s13274  ; renamed address
  %t105 = load i8, ptr %t106
  store i1 true, ptr %t107
  %t108 = add i8 0, 37
  %t109 = icmp eq i8 %t105, %t108
  %t110 = xor i1 %t109, 1
  %t111 = load i1, ptr %t107
  %t112 = and i1 %t111, %t110
  store i1 %t112, ptr %t107
  %t113 = load i1, ptr %t107
  br i1 %t113, label %L310, label %L309  ; try the next choice while none has matched
L310:
  %t114 = add i8 0, 95
  %t115 = icmp eq i8 %t105, %t114
  %t116 = xor i1 %t115, 1
  %t117 = load i1, ptr %t107
  %t118 = and i1 %t117, %t116
  store i1 %t118, ptr %t107
  %t119 = load i1, ptr %t107
  br i1 %t119, label %L311, label %L309  ; try the next choice while none has matched
L311:
  %t120 = add i8 0, 92
  %t121 = icmp eq i8 %t105, %t120
  %t122 = xor i1 %t121, 1
  %t123 = load i1, ptr %t107
  %t124 = and i1 %t123, %t122
  store i1 %t124, ptr %t107
  br label %L309
L309:
  %t125 = load i1, ptr %t107
  %t126 = xor i1 %t125, 1
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br i1 %t128, label %L312, label %L313  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L312:
  ; [bookmark_api.adb:160:13]
  ; ASSIGN Last :=
  %t129 = load i32, ptr %last_s13273, !range !9
  %t130 = add i32 0, 1
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t129, i32 %t130)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L314, label %L315, !prof !0
L314:
  br label %L292  ; arithmetic overflow
L315:
  %t138 = icmp sge i32 %t133, 0
  %t139 = icmp sle i32 %t133, 2147483647
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L317, label %L316, !prof !1
L316:
  br label %L292  ; bound check
L317:
  store i32 %t133, ptr %last_s13273  ; assignment
  ; [bookmark_api.adb:161:13]
  ; ASSIGN indexed/slice :=
  %t141 = load {ptr, ptr}, ptr %result_s13272
  %a.data.142 = extractvalue {ptr, ptr} %t141, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %t141, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = load i32, ptr %last_s13273, !range !9
  %a.last.149 = sext i32 %t148 to i64
  %t150 = sext i32 %a1.first.145 to i64
  %t151 = sext i32 %a1.last.147 to i64
  %index.offset.152 = sub i64 %a.last.149, %t150  ; index - first
  %t153 = sub i64 %t151, %t150
  %t154 = add i64 %t153, 1
  %t155 = icmp slt i64 %t154, 1
  %index.room.156 = select i1 %t155, i64 0, i64 %t154  ; the elements
  %index.outside.157 = icmp uge i64 %index.offset.152, %index.room.156
  br i1 %index.outside.157, label %L318, label %L319, !prof !0
L318:
  br label %L292  ; index check failed
L319:
  %t158 = sext i32 %t148 to i64
  %t159 = sext i32 %a1.first.145 to i64
  %elt.offset.160 = sub nsw i64 %t158, %t159  ; index - A'FIRST
  %a.elt.addr.161 = getelementptr inbounds i8, ptr %a.data.142, i64 %elt.offset.160  ; &A (I)
  %t162 = add i8 0, 92
  ; bound check omitted: the operands confine the value to Char
  store i8 %t162, ptr %a.elt.addr.161  ; assignment
  br label %L308
L313:
  br label %L308
  ; -- END IF
L308:
  ; [bookmark_api.adb:163:10]
  ; ASSIGN Last :=
  %t163 = load i32, ptr %last_s13273, !range !9
  %t164 = add i32 0, 1
  %t166 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t163, i32 %t164)
  %t167 = extractvalue {i32, i1} %t166, 0
  %t168 = extractvalue {i32, i1} %t166, 1
  br i1 %t168, label %L320, label %L321, !prof !0
L320:
  br label %L292  ; arithmetic overflow
L321:
  %t172 = icmp sge i32 %t167, 0
  %t173 = icmp sle i32 %t167, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L323, label %L322, !prof !1
L322:
  br label %L292  ; bound check
L323:
  store i32 %t167, ptr %last_s13273  ; assignment
  ; [bookmark_api.adb:164:10]
  ; ASSIGN indexed/slice :=
  %t175 = load {ptr, ptr}, ptr %result_s13272
  %a.data.176 = extractvalue {ptr, ptr} %t175, 0
  %a.bounds.177 = extractvalue {ptr, ptr} %t175, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = load i32, ptr %last_s13273, !range !9
  %a.last.183 = sext i32 %t182 to i64
  %t184 = sext i32 %a1.first.179 to i64
  %t185 = sext i32 %a1.last.181 to i64
  %index.offset.186 = sub i64 %a.last.183, %t184  ; index - first
  %t187 = sub i64 %t185, %t184
  %t188 = add i64 %t187, 1
  %t189 = icmp slt i64 %t188, 1
  %index.room.190 = select i1 %t189, i64 0, i64 %t188  ; the elements
  %index.outside.191 = icmp uge i64 %index.offset.186, %index.room.190
  br i1 %index.outside.191, label %L324, label %L325, !prof !0
L324:
  br label %L292  ; index check failed
L325:
  %t192 = sext i32 %t182 to i64
  %t193 = sext i32 %a1.first.179 to i64
  %elt.offset.194 = sub nsw i64 %t192, %t193  ; index - A'FIRST
  %a.elt.addr.195 = getelementptr inbounds i8, ptr %a.data.176, i64 %elt.offset.194  ; &A (I)
  %t197 = load ptr, ptr %symbol__component_s13274  ; renamed address
  %t196 = load i8, ptr %t197
  ; bound check omitted: the operands confine the value to Char
  store i8 %t196, ptr %a.elt.addr.195  ; assignment
  br label %L306
L306:
  %t198 = icmp eq i64 %t103, %Symbol.last
  br i1 %t198, label %L307, label %L326  ; -> loop.exit / loop.inc
L326:
  %t199 = add nsw i64 %t103, 1
  store i64 %t199, ptr %t85
  br label %L305
L307:
  ; [bookmark_api.adb:166:7]
  ; ASSIGN Last :=
  %t200 = load i32, ptr %last_s13273, !range !9
  %t201 = add i32 0, 1
  %t203 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t200, i32 %t201)
  %t204 = extractvalue {i32, i1} %t203, 0
  %t205 = extractvalue {i32, i1} %t203, 1
  br i1 %t205, label %L327, label %L328, !prof !0
L327:
  br label %L292  ; arithmetic overflow
L328:
  %t209 = icmp sge i32 %t204, 0
  %t210 = icmp sle i32 %t204, 2147483647
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L330, label %L329, !prof !1
L329:
  br label %L292  ; bound check
L330:
  store i32 %t204, ptr %last_s13273  ; assignment
  ; [bookmark_api.adb:167:7]
  ; ASSIGN indexed/slice :=
  %t212 = load {ptr, ptr}, ptr %result_s13272
  %a.data.213 = extractvalue {ptr, ptr} %t212, 0
  %a.bounds.214 = extractvalue {ptr, ptr} %t212, 1
  %a1.first.addr.215 = getelementptr inbounds i32, ptr %a.bounds.214, i32 0
  %a1.first.216 = load i32, ptr %a1.first.addr.215
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  %a1.last.218 = load i32, ptr %a1.last.addr.217
  %t219 = load i32, ptr %last_s13273, !range !9
  %a.last.220 = sext i32 %t219 to i64
  %t221 = sext i32 %a1.first.216 to i64
  %t222 = sext i32 %a1.last.218 to i64
  %index.offset.223 = sub i64 %a.last.220, %t221  ; index - first
  %t224 = sub i64 %t222, %t221
  %t225 = add i64 %t224, 1
  %t226 = icmp slt i64 %t225, 1
  %index.room.227 = select i1 %t226, i64 0, i64 %t225  ; the elements
  %index.outside.228 = icmp uge i64 %index.offset.223, %index.room.227
  br i1 %index.outside.228, label %L331, label %L332, !prof !0
L331:
  br label %L292  ; index check failed
L332:
  %t229 = sext i32 %t219 to i64
  %t230 = sext i32 %a1.first.216 to i64
  %elt.offset.231 = sub nsw i64 %t229, %t230  ; index - A'FIRST
  %a.elt.addr.232 = getelementptr inbounds i8, ptr %a.data.213, i64 %elt.offset.231  ; &A (I)
  %t233 = add i8 0, 37
  ; bound check omitted: the operands confine the value to Char
  store i8 %t233, ptr %a.elt.addr.232  ; assignment
  ; [bookmark_api.adb:168:7]
  ; RETURN from Contains_Pattern
  ; apply Result (symbol)
  %t234 = load {ptr, ptr}, ptr %result_s13272
  %a.data.235 = extractvalue {ptr, ptr} %t234, 0
  %a.bounds.236 = extractvalue {ptr, ptr} %t234, 1
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 0
  %a1.first.238 = load i32, ptr %a1.first.addr.237
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.236, i32 1
  %a1.last.240 = load i32, ptr %a1.last.addr.239
  %t241 = add i32 0, 1
  %t242 = load i32, ptr %last_s13273, !range !9
  %t243 = icmp slt i32 %t241, %a1.first.238
  %t244 = icmp sgt i32 %t241, %a1.last.240
  %t245 = or i1 %t243, %t244
  %t246 = icmp slt i32 %t242, %a1.first.238
  %t247 = or i1 %t245, %t246
  %t248 = icmp sgt i32 %t242, %a1.last.240
  %t249 = or i1 %t247, %t248
  %t250 = icmp sle i32 %t241, %t242
  %t251 = and i1 %t249, %t250
  br i1 %t251, label %L333, label %L334, !prof !0
L333:
  br label %L292  ; slice bound outside array
L334:
  %t252 = sub i32 %t241, %a1.first.238
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.235, i32 %t252  ; &A (slice'FIRST)
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.slot.254, i32 0
  store i32 %t241, ptr %a1.first.addr.255
  %a1.last.addr.256 = getelementptr inbounds i32, ptr %a.bounds.slot.254, i32 1
  store i32 %t242, ptr %a1.last.addr.256
  %fat.data.257 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.258 = insertvalue {ptr, ptr} %fat.data.257, ptr %a.bounds.slot.254, 1
  %a.data.259 = extractvalue {ptr, ptr} %fat.258, 0
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.258, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t265 = sext i32 %a1.first.262 to i64
  %t266 = sext i32 %a1.last.264 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %t271 = mul i64 %t270, 1
  %a.block.bytes = add i64 %t271, 8  ; bounds and elements together
  %a.bounds.273 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.274 = getelementptr i8, ptr %a.bounds.273, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.273, ptr %a.bounds.260, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.274, ptr %a.data.259, i64 %t271, i1 false)
  %fat.data.275 = insertvalue {ptr, ptr} undef, ptr %a.data.274, 0
  %fat.276 = insertvalue {ptr, ptr} %fat.data.275, ptr %a.bounds.273, 1
  ret {ptr, ptr} %fat.276
}


; ============================================================
; PROCEDURE List
  ; [bookmark_api.adb:174:4]
; ============================================================
define void @bookmark_api__list_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13278 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %search_s13280 = alloca {ptr, ptr}
  %limit_s13281 = alloca i64
  %query_s13282 = alloca [13 x i8], align 8  ; record type
  %t57 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_3
  %t58 = load i64, ptr @__rt_cbnd_3
  store i64 %t58, ptr %t57
  %json_s13283 = alloca [203 x i8], align 8  ; record type
  %t70 = alloca ptr
  %t92 = alloca i64  ; element index
  %t107 = alloca i32  ; finalization cursor
  %t109 = alloca ptr
  %timed_s13284 = alloca [932 x i8], align 8  ; record type
  %t309 = alloca ptr
  %t329 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L336, label %L335, !prof !1  ; stack extent probe
L335:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L336
L336:
  %request_s13276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13277 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L337
L339:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L338
L337:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13276, i32 %t16, ptr %t13)
          to label %L341 unwind label %L340
L341:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L342, label %L343, !prof !0
L342:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L343:
  store ptr %t22, ptr %db__renamed_addr_s13278
  ; [bookmark_api.adb:176:7]
  ; CONST Search : {ptr, ptr}
  ; apply Query_Text (function)
  %t28 = getelementptr [1 x i8], ptr @.str32, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd33, 1
  %t31 = getelementptr [0 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr @.bnd34, 1
  %t34 = invoke {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr %request_s13276, {ptr, ptr} %fat, {ptr, ptr} %fat.33)
          to label %L344 unwind label %L340
L344:
  store {ptr, ptr} %t34, ptr %search_s13280  ; the object IS the result
  ; [bookmark_api.adb:177:7]
  ; CONST Limit : i64
  %t36 = add i32 0, 200
  ; apply Integer_Query (function)
  %t38 = getelementptr [5 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd35, 1
  %t41 = add i32 0, 50
  %t42 = sext i32 %t41 to i64
  %t43 = invoke i64 @sparrow__http__requests__integer_query_s3061895435(ptr %request_s13276, {ptr, ptr} %fat.40, i64 %t42)
          to label %L345 unwind label %L340
L345:
  %t44 = sext i32 %t36 to i64
  %t45 = icmp slt i64 %t44, %t43
  %t35 = select i1 %t45, i64 %t44, i64 %t43  ; 'MIN
  store i64 %t35, ptr %limit_s13281
  ; [bookmark_api.adb:178:7]
  ; VAR Query : ptr
  %t46 = getelementptr i8, ptr %query_s13282, i64 0
  call void @llvm.memset.p0.i64(ptr %t46, i8 0, i64 13, i1 false)  ; cleared
  %t47 = getelementptr i8, ptr %query_s13282, i64 0
  %t49 = getelementptr i8, ptr %t47, i64 4  ; Handle default
  store i64 0, ptr %t49
  %t51 = getelementptr i8, ptr %t47, i64 12  ; Has_Row default
  store i8 0, ptr %t51
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s13282)
          to label %L346 unwind label %L340
L346:
  store i32 1, ptr %t7
  ; [bookmark_api.adb:179:7]
  ; VAR Json : ptr
  %t55 = getelementptr i8, ptr %response_s13277, i64 23  ; field
  %t53 = getelementptr i8, ptr %t55, i64 0  ; 'Access
  %t56 = ptrtoint ptr %t53 to i64
  store i64 %t56, ptr @__rt_cbnd_3
  store i64 %t56, ptr %t57
  %t59 = getelementptr i8, ptr %json_s13283, i64 0
  call void @llvm.memset.p0.i64(ptr %t59, i8 0, i64 203, i1 false)  ; cleared
  %t60 = getelementptr i8, ptr %json_s13283, i64 0
  %t61 = load i64, ptr %t57
  %t62 = inttoptr i64 %t61 to ptr
  %t63 = icmp eq ptr %t62, null
  br i1 %t63, label %L347, label %L348, !prof !0
L347:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  %t65 = inttoptr i64 %t64 to ptr
  store ptr %t65, ptr @__current_exception  ; access check (null exclusion)
  %t66 = load ptr, ptr @__pending_detail
  store ptr %t66, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L348:
  %t67 = getelementptr i8, ptr %t60, i64 0  ; field
  store ptr %t62, ptr %t67  ; .Into
  %t68 = getelementptr i8, ptr %t60, i64 0  ; field
  %t69 = load ptr, ptr %t68  ; .Into
  store ptr %t69, ptr %t70
  %t71 = getelementptr i8, ptr %t60, i64 0  ; Into disc bind
  %t72 = getelementptr i8, ptr %t60, i64 8  ; State
  %t73 = add i32 0, 0
  %t76 = icmp sge i32 %t73, 0
  %t77 = icmp sle i32 %t73, 64
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L350, label %L349, !prof !1
L349:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  %t80 = inttoptr i64 %t79 to ptr
  store ptr %t80, ptr @__current_exception  ; bound check
  %t81 = load ptr, ptr @__pending_detail
  store ptr %t81, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L350:
  %t82 = getelementptr i8, ptr %t72, i64 192  ; Current default
  %t83 = trunc i32 %t73 to i8
  store i8 %t83, ptr %t82
  %t85 = getelementptr i8, ptr %t72, i64 193  ; Done default
  store i8 0, ptr %t85
  %t87 = getelementptr i8, ptr %t72, i64 194  ; Sound default
  store i8 1, ptr %t87
  %t90 = getelementptr i8, ptr %t72, i64 0  ; Levels
  %t94 = icmp uge i64 0, 64
  br i1 %t94, label %L354, label %L351, !prof !5  ; -> loop.exit / loop.init
L351:
  store i64 0, ptr %t92
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L352
L352:
  %t96 = load i64, ptr %t92
  %t97 = mul i64 %t96, 3
  %t98 = getelementptr i8, ptr %t90, i64 %t97
  %t100 = getelementptr i8, ptr %t98, i64 0  ; In_Object default
  store i8 0, ptr %t100
  %t102 = getelementptr i8, ptr %t98, i64 1  ; Has_Items default
  store i8 0, ptr %t102
  %t104 = getelementptr i8, ptr %t98, i64 2  ; After_Key default
  store i8 0, ptr %t104
  br label %L353
L353:
  %t105 = add nuw i64 %t96, 1
  store i64 %t105, ptr %t92
  %t106 = icmp ult i64 %t105, 64
  br i1 %t106, label %L352, label %L354
L354:
  store i32 2, ptr %t7
  store i32 0, ptr %t107
  %t108 = call ptr @__ada_master_current()
  store ptr %t108, ptr %t109
  br label %L355
L357:
  %t110 = load ptr, ptr %t109
  call void @__ada_master_unwind(ptr %t110)
  br label %L356
L355:
  ; [bookmark_api.adb:180:7]
  ; CONST Timed : ptr
  ; apply Start (function)
  %t113 = getelementptr [16 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr @.bnd36, 1
  invoke void @sparrow__http__spans__start_s3539067599(i32 1, ptr %timed_s13284, ptr %request_s13276, {ptr, ptr} %fat.115)
          to label %L359 unwind label %L358
L359:
  store i32 3, ptr %t7
  br label %L360
L358:
  %t116 = landingpad { ptr, i32 }
          cleanup
  br label %L357
L356:
  br label %L339  ; reraise into the enclosing frame
L360:
  ; [bookmark_api.adb:182:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t117 = load ptr, ptr %db__renamed_addr_s13278  ; renamed address
  %t119 = getelementptr [7 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr @.bnd37, 1
  %t122 = load {ptr, ptr}, ptr @bookmark_api__columns
  %t123 = getelementptr [15 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %t123, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr @.bnd38, 1
  %t126 = getelementptr [68 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd39, 1
  %t129 = getelementptr [26 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd40, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.121, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.121, 0
  %a.bounds.138 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %a.data.143 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.144 = extractvalue {ptr, ptr} %fat.125, 1
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 0
  %a1.first.146 = load i32, ptr %a1.first.addr.145
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.148 = load i32, ptr %a1.last.addr.147
  %a.data.149 = extractvalue {ptr, ptr} %fat.125, 0
  %a.bounds.150 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.150, i32 0
  %a1.first.152 = load i32, ptr %a1.first.addr.151
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.150, i32 1
  %a1.last.154 = load i32, ptr %a1.last.addr.153
  %a.data.155 = extractvalue {ptr, ptr} %fat.128, 0
  %a.bounds.156 = extractvalue {ptr, ptr} %fat.131, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %a.data.161 = extractvalue {ptr, ptr} %fat.131, 0
  %t162 = sext i32 %a1.first to i64
  %t163 = sext i32 %a1.last to i64
  %t164 = sub i64 %t163, %t162
  %t165 = add i64 %t164, 1
  %t166 = icmp sgt i64 %t162, %t163
  %t167 = select i1 %t166, i64 0, i64 %t165
  %t168 = sext i32 %a1.first.140 to i64
  %t169 = sext i32 %a1.last.142 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = add i64 %t167, %t173
  %t175 = sext i32 %a1.first.146 to i64
  %t176 = sext i32 %a1.last.148 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t181 = add i64 %t174, %t180
  %t182 = sext i32 %a1.first.152 to i64
  %t183 = sext i32 %a1.last.154 to i64
  %t184 = sub i64 %t183, %t182
  %t185 = add i64 %t184, 1
  %t186 = icmp sgt i64 %t182, %t183
  %t187 = select i1 %t186, i64 0, i64 %t185
  %t188 = add i64 %t181, %t187
  %t189 = sext i32 %a1.first.158 to i64
  %t190 = sext i32 %a1.last.160 to i64
  %t191 = sub i64 %t190, %t189
  %t192 = add i64 %t191, 1
  %t193 = icmp sgt i64 %t189, %t190
  %t194 = select i1 %t193, i64 0, i64 %t192
  %t195 = add i64 %t188, %t194
  %t196 = icmp eq i64 %t167, 0
  %t197 = select i1 %t196, i32 %a1.first.140, i32 %a1.first  ; result low (null-left → right's low)
  %t198 = icmp eq i64 %t174, 0
  %t199 = select i1 %t198, i32 %a1.first.146, i32 %t197  ; result low (null-left → right's low)
  %t200 = icmp eq i64 %t181, 0
  %t201 = select i1 %t200, i32 %a1.first.152, i32 %t199  ; result low (null-left → right's low)
  %t202 = icmp eq i64 %t188, 0
  %t203 = select i1 %t202, i32 %a1.first.158, i32 %t201  ; result low (null-left → right's low)
  %t204 = sext i32 %t203 to i64
  %t205 = add i64 %t204, %t195
  %t206 = sub i64 %t205, 1  ; low + total_len - 1
  %t207 = sext i32 %a1.last.160 to i64
  %t208 = select i1 %t202, i64 %t207, i64 %t206  ; result high (null-left → right's high)
  %t209 = icmp ne i64 %t195, 0
  %t211 = sext i32 2147483647 to i64
  %t212 = icmp sgt i64 %t208, %t211
  %t213 = and i1 %t212, %t209  ; upper-bound check (non-null result)
  br i1 %t213, label %L361, label %L362, !prof !0
L361:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L362:
  %a.block.bytes = add i64 %t195, 8  ; bounds and elements together
  %a.bounds.218 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L363 unwind label %L340
L363:
  %a.data.219 = getelementptr i8, ptr %a.bounds.218, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.219, ptr %a.data, i64 %t167, i1 false)
  %t220 = getelementptr i8, ptr %a.data.219, i64 %t167
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.143, i64 %t173, i1 false)
  %t221 = add i64 %t167, %t173  ; past operand 2
  %t222 = getelementptr i8, ptr %a.data.219, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t222, ptr %a.data.149, i64 %t180, i1 false)
  %t223 = add i64 %t221, %t180  ; past operand 3
  %t224 = getelementptr i8, ptr %a.data.219, i64 %t223
  call void @llvm.memcpy.p0.p0.i64(ptr %t224, ptr %a.data.155, i64 %t187, i1 false)
  %t225 = add i64 %t223, %t187  ; past operand 4
  %t226 = getelementptr i8, ptr %a.data.219, i64 %t225
  call void @llvm.memcpy.p0.p0.i64(ptr %t226, ptr %a.data.161, i64 %t194, i1 false)
  %t227 = trunc i64 %t208 to i32
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  store i32 %t203, ptr %a1.first.addr.228
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  store i32 %t227, ptr %a1.last.addr.229
  %fat.data.230 = insertvalue {ptr, ptr} undef, ptr %a.data.219, 0
  %fat.231 = insertvalue {ptr, ptr} %fat.data.230, ptr %a.bounds.218, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t117, ptr %query_s13282, {ptr, ptr} %fat.231)
          to label %L364 unwind label %L340
L364:
  ; [bookmark_api.adb:186:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t233 = add i32 0, 1
  %t236 = icmp sge i32 %t233, 1
  %t237 = icmp sle i32 %t233, 2147483647
  %t238 = and i1 %t236, %t237
  br i1 %t238, label %L366, label %L365, !prof !1
L365:
  %t239 = ptrtoint ptr @__exc.constraint_error to i64
  %t240 = inttoptr i64 %t239 to ptr
  store ptr %t240, ptr @__current_exception  ; bound check
  %t241 = load ptr, ptr @__pending_detail
  store ptr %t241, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L366:
  %t242 = load {ptr, ptr}, ptr %search_s13280
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %query_s13282, i32 %t233, {ptr, ptr} %t242)
          to label %L367 unwind label %L340
L367:
  ; [bookmark_api.adb:187:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t244 = add i32 0, 2
  %t247 = icmp sge i32 %t244, 1
  %t248 = icmp sle i32 %t244, 2147483647
  %t249 = and i1 %t247, %t248
  br i1 %t249, label %L369, label %L368, !prof !1
L368:
  %t250 = ptrtoint ptr @__exc.constraint_error to i64
  %t251 = inttoptr i64 %t250 to ptr
  store ptr %t251, ptr @__current_exception  ; bound check
  %t252 = load ptr, ptr @__pending_detail
  store ptr %t252, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L369:
  ; apply Contains_Pattern (function)
  %t253 = load {ptr, ptr}, ptr %search_s13280
  %t254 = invoke {ptr, ptr} @bookmark_api__contains_pattern_s2479921647({ptr, ptr} %t253)
          to label %L370 unwind label %L340
L370:
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %query_s13282, i32 %t244, {ptr, ptr} %t254)
          to label %L371 unwind label %L340
L371:
  ; [bookmark_api.adb:188:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t256 = add i32 0, 3
  %t259 = icmp sge i32 %t256, 1
  %t260 = icmp sle i32 %t256, 2147483647
  %t261 = and i1 %t259, %t260
  br i1 %t261, label %L373, label %L372, !prof !1
L372:
  %t262 = ptrtoint ptr @__exc.constraint_error to i64
  %t263 = inttoptr i64 %t262 to ptr
  store ptr %t263, ptr @__current_exception  ; bound check
  %t264 = load ptr, ptr @__pending_detail
  store ptr %t264, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L373:
  %t266 = add i32 0, 1
  %t267 = load i64, ptr %limit_s13281
  %t268 = sext i32 %t266 to i64
  %t269 = icmp sgt i64 %t268, %t267
  %t265 = select i1 %t269, i64 %t268, i64 %t267  ; 'MAX
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %query_s13282, i32 %t256, i64 %t265)
          to label %L374 unwind label %L340
L374:
  ; [bookmark_api.adb:190:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t272 = load {ptr, ptr}, ptr @sparrow__http__application_json
  invoke void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s13277, i16 200, {ptr, ptr} %t272)
          to label %L375 unwind label %L340
L375:
  ; [bookmark_api.adb:191:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t274 = add i32 1, 0  ; static level of the master in hand
  %t275 = add i32 %t274, 1  ; the callee's activation level
  %t276 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s13283, i32 %t275, i32 %t276)
          to label %L376 unwind label %L340
L376:
  ; [bookmark_api.adb:192:7]
  ; CALL Key
  ; apply Key (procedure)
  %t278 = getelementptr [9 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.279 = insertvalue {ptr, ptr} undef, ptr %t278, 0
  %fat.280 = insertvalue {ptr, ptr} %fat.data.279, ptr @.bnd41, 1
  %t281 = add i32 1, 0  ; static level of the master in hand
  %t282 = add i32 %t281, 1  ; the callee's activation level
  %t283 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__key_s2976672881(ptr %json_s13283, {ptr, ptr} %fat.280, i32 %t282, i32 %t283)
          to label %L377 unwind label %L340
L377:
  ; [bookmark_api.adb:193:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t285 = add i32 1, 0  ; static level of the master in hand
  %t286 = add i32 %t285, 1  ; the callee's activation level
  %t287 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s13283, i32 %t286, i32 %t287)
          to label %L378 unwind label %L340
L378:
  ; [bookmark_api.adb:194:7]
  ; LOOP (anonymous)
  %iteration.mark.288 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L379
  ; -- loop header (L379)
L379:
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t290 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s13282)
          to label %L382 unwind label %L340
L382:
  %t291 = icmp ne i8 %t290, 0
  br i1 %t291, label %L380, label %L381  ; WHILE cond -> body/exit
  ; -- loop body (L380)
L380:
  ; [bookmark_api.adb:195:10]
  ; CALL Write_Bookmark
  ; apply Write_Bookmark (procedure)
  %t294 = add i32 1, 0  ; static level of the master in hand
  %t295 = add i32 %t294, 1  ; the callee's activation level
  %t296 = add i32 1, 0  ; static level
  invoke void @bookmark_api__write_bookmark_s3521470729(ptr %json_s13283, ptr %query_s13282, i32 %t295, i32 %t296)
          to label %L383 unwind label %L340
L383:
  ; -- back to loop header
  br label %L379
  ; -- END LOOP (L381)
L381:
  ; [bookmark_api.adb:197:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t298 = add i32 1, 0  ; static level of the master in hand
  %t299 = add i32 %t298, 1  ; the callee's activation level
  %t300 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__end_array_s2799492887(ptr %json_s13283, i32 %t299, i32 %t300)
          to label %L384 unwind label %L340
L384:
  ; [bookmark_api.adb:198:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t302 = add i32 1, 0  ; static level of the master in hand
  %t303 = add i32 %t302, 1  ; the callee's activation level
  %t304 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__end_object_s2799492887(ptr %json_s13283, i32 %t303, i32 %t304)
          to label %L385 unwind label %L340
L385:
  br label %L386
L340:
  %t305 = landingpad { ptr, i32 }
          cleanup
  br label %L339
L338:
  %t306 = call i64 @__ada_current_exception()
  %t307 = load ptr, ptr @__reported_detail
  %t308 = call ptr @__ada_master_current()
  store ptr %t308, ptr %t309
  br label %L387
L389:
  %t310 = load ptr, ptr %t309
  call void @__ada_master_unwind(ptr %t310)
  br label %L388
L387:
  br label %L391
L391:
  %t311 = load i32, ptr %t7
  switch i32 %t311, label %L392 [ i32 1, label %L393 i32 2, label %L394 i32 3, label %L395 ]
L395:
  store i32 2, ptr %t7
  invoke void @sparrow__http__spans__span.finalize(ptr %timed_s13284)
          to label %L396 unwind label %L390
L396:
  br label %L391
L394:
  store i32 1, ptr %t7
  %t315 = add i64 0, 0  ; the discriminants this object allocated
  %t316 = getelementptr i8, ptr %json_s13283, i64 0  ; a coextension of .Into
  %t317 = load ptr, ptr %t316
  %t318 = and i64 %t315, 1  ; did this object allocate .Into?
  %t319 = icmp ne i64 %t318, 0
  %t320 = icmp ne ptr %t317, null
  %t321 = and i1 %t320, %t319
  br i1 %t321, label %L397, label %L398
L397:
  call void @__ada_deallocate (ptr %t317, i64 0)  ; the coextension goes with its owner
  store ptr null, ptr %t316
  br label %L398
L398:
  br label %L391
L393:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13282)
          to label %L399 unwind label %L390
L399:
  br label %L391
L390:
  %t324 = landingpad { ptr, i32 }
          cleanup
  br label %L389
L388:
  store i8 1, ptr @__finalize_failed
  br label %L391
L392:
  %t325 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t326 = icmp ne i8 %t325, 0
  br i1 %t326, label %L400, label %L401, !prof !0
L400:
  br label %L402
L402:
  %t327 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t327)  ; a Finalize propagated an exception
  unreachable
L401:
  store ptr %t307, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t306)  ; propagates after finalization
  unreachable
L386:
  %t328 = call ptr @__ada_master_current()
  store ptr %t328, ptr %t329
  br label %L403
L405:
  %t330 = load ptr, ptr %t329
  call void @__ada_master_unwind(ptr %t330)
  br label %L404
L403:
  br label %L407
L407:
  %t331 = load i32, ptr %t7
  switch i32 %t331, label %L408 [ i32 1, label %L409 i32 2, label %L410 i32 3, label %L411 ]
L411:
  store i32 2, ptr %t7
  invoke void @sparrow__http__spans__span.finalize(ptr %timed_s13284)
          to label %L412 unwind label %L406
L412:
  br label %L407
L410:
  store i32 1, ptr %t7
  %t335 = add i64 0, 0  ; the discriminants this object allocated
  %t336 = getelementptr i8, ptr %json_s13283, i64 0  ; a coextension of .Into
  %t337 = load ptr, ptr %t336
  %t338 = and i64 %t335, 1  ; did this object allocate .Into?
  %t339 = icmp ne i64 %t338, 0
  %t340 = icmp ne ptr %t337, null
  %t341 = and i1 %t340, %t339
  br i1 %t341, label %L413, label %L414
L413:
  call void @__ada_deallocate (ptr %t337, i64 0)  ; the coextension goes with its owner
  store ptr null, ptr %t336
  br label %L414
L414:
  br label %L407
L409:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13282)
          to label %L415 unwind label %L406
L415:
  br label %L407
L406:
  %t344 = landingpad { ptr, i32 }
          cleanup
  br label %L405
L404:
  store i8 1, ptr @__finalize_failed
  br label %L407
L408:
  %t345 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t346 = icmp ne i8 %t345, 0
  br i1 %t346, label %L416, label %L417, !prof !0
L416:
  br label %L402  ; a Finalize propagated an exception
L417:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Show
  ; [bookmark_api.adb:201:4]
; ============================================================
define void @bookmark_api__show_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13287 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %query_s13289 = alloca [13 x i8], align 8  ; record type
  %t133 = alloca ptr
  %t143 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L419, label %L418, !prof !1  ; stack extent probe
L418:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L419
L419:
  %request_s13285 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13286 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L420
L422:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L421
L420:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13285, i32 %t16, ptr %t13)
          to label %L424 unwind label %L423
L424:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L425, label %L426, !prof !0
L425:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L426:
  store ptr %t22, ptr %db__renamed_addr_s13287
  ; [bookmark_api.adb:203:7]
  ; VAR Query : ptr
  %t27 = getelementptr i8, ptr %query_s13289, i64 0
  call void @llvm.memset.p0.i64(ptr %t27, i8 0, i64 13, i1 false)  ; cleared
  %t28 = getelementptr i8, ptr %query_s13289, i64 0
  %t30 = getelementptr i8, ptr %t28, i64 4  ; Handle default
  store i64 0, ptr %t30
  %t32 = getelementptr i8, ptr %t28, i64 12  ; Has_Row default
  store i8 0, ptr %t32
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s13289)
          to label %L427 unwind label %L423
L427:
  store i32 1, ptr %t7
  ; [bookmark_api.adb:205:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t34 = load ptr, ptr %db__renamed_addr_s13287  ; renamed address
  %t36 = getelementptr [7 x i8], ptr @.str41, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd42, 1
  %t39 = load {ptr, ptr}, ptr @bookmark_api__columns
  %t40 = getelementptr [29 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd43, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %a.data.54 = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.55 = extractvalue {ptr, ptr} %fat.42, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %a.data.60 = extractvalue {ptr, ptr} %fat.42, 0
  %t61 = sext i32 %a1.first to i64
  %t62 = sext i32 %a1.last to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = sext i32 %a1.first.51 to i64
  %t68 = sext i32 %a1.last.53 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = add i64 %t66, %t72
  %t74 = sext i32 %a1.first.57 to i64
  %t75 = sext i32 %a1.last.59 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i64 %t73, %t79
  %t81 = icmp eq i64 %t66, 0
  %t82 = select i1 %t81, i32 %a1.first.51, i32 %a1.first  ; result low (null-left → right's low)
  %t83 = icmp eq i64 %t73, 0
  %t84 = select i1 %t83, i32 %a1.first.57, i32 %t82  ; result low (null-left → right's low)
  %t85 = sext i32 %t84 to i64
  %t86 = add i64 %t85, %t80
  %t87 = sub i64 %t86, 1  ; low + total_len - 1
  %t88 = sext i32 %a1.last.59 to i64
  %t89 = select i1 %t83, i64 %t88, i64 %t87  ; result high (null-left → right's high)
  %t90 = icmp ne i64 %t80, 0
  %t92 = sext i32 2147483647 to i64
  %t93 = icmp sgt i64 %t89, %t92
  %t94 = and i1 %t93, %t90  ; upper-bound check (non-null result)
  br i1 %t94, label %L428, label %L429, !prof !0
L428:
  %t95 = ptrtoint ptr @__exc.constraint_error to i64
  %t96 = inttoptr i64 %t95 to ptr
  store ptr %t96, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t97 = load ptr, ptr @__pending_detail
  store ptr %t97, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L429:
  %a.block.bytes = add i64 %t80, 8  ; bounds and elements together
  %a.bounds.99 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L430 unwind label %L423
L430:
  %a.data.100 = getelementptr i8, ptr %a.bounds.99, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.100, ptr %a.data, i64 %t66, i1 false)
  %t101 = getelementptr i8, ptr %a.data.100, i64 %t66
  call void @llvm.memcpy.p0.p0.i64(ptr %t101, ptr %a.data.54, i64 %t72, i1 false)
  %t102 = add i64 %t66, %t72  ; past operand 2
  %t103 = getelementptr i8, ptr %a.data.100, i64 %t102
  call void @llvm.memcpy.p0.p0.i64(ptr %t103, ptr %a.data.60, i64 %t79, i1 false)
  %t104 = trunc i64 %t89 to i32
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  store i32 %t84, ptr %a1.first.addr.105
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  store i32 %t104, ptr %a1.last.addr.106
  %fat.data.107 = insertvalue {ptr, ptr} undef, ptr %a.data.100, 0
  %fat.108 = insertvalue {ptr, ptr} %fat.data.107, ptr %a.bounds.99, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t34, ptr %query_s13289, {ptr, ptr} %fat.108)
          to label %L431 unwind label %L423
L431:
  ; [bookmark_api.adb:206:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t110 = add i32 0, 1
  %t113 = icmp sge i32 %t110, 1
  %t114 = icmp sle i32 %t110, 2147483647
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L433, label %L432, !prof !1
L432:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  %t117 = inttoptr i64 %t116 to ptr
  store ptr %t117, ptr @__current_exception  ; bound check
  %t118 = load ptr, ptr @__pending_detail
  store ptr %t118, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L433:
  ; apply Integer_Parameter (function)
  %t120 = getelementptr [2 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr @.bnd44, 1
  %t123 = add i32 0, 0
  %t124 = sext i32 %t123 to i64
  %t125 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s13285, {ptr, ptr} %fat.122, i64 %t124)
          to label %L434 unwind label %L423
L434:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %query_s13289, i32 %t110, i64 %t125)
          to label %L435 unwind label %L423
L435:
  ; [bookmark_api.adb:207:7]
  ; CALL Send_Bookmark
  ; apply Send_Bookmark (procedure)
  invoke void @bookmark_api__send_bookmark_s4028073222(ptr %response_s13286, ptr %query_s13289, i16 200)
          to label %L436 unwind label %L423
L436:
  br label %L437
L423:
  %t129 = landingpad { ptr, i32 }
          cleanup
  br label %L422
L421:
  %t130 = call i64 @__ada_current_exception()
  %t131 = load ptr, ptr @__reported_detail
  %t132 = call ptr @__ada_master_current()
  store ptr %t132, ptr %t133
  br label %L438
L440:
  %t134 = load ptr, ptr %t133
  call void @__ada_master_unwind(ptr %t134)
  br label %L439
L438:
  br label %L442
L442:
  %t135 = load i32, ptr %t7
  switch i32 %t135, label %L443 [ i32 1, label %L444 ]
L444:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13289)
          to label %L445 unwind label %L441
L445:
  br label %L442
L441:
  %t138 = landingpad { ptr, i32 }
          cleanup
  br label %L440
L439:
  store i8 1, ptr @__finalize_failed
  br label %L442
L443:
  %t139 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t140 = icmp ne i8 %t139, 0
  br i1 %t140, label %L446, label %L447, !prof !0
L446:
  br label %L448
L448:
  %t141 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t141)  ; a Finalize propagated an exception
  unreachable
L447:
  store ptr %t131, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t130)  ; propagates after finalization
  unreachable
L437:
  %t142 = call ptr @__ada_master_current()
  store ptr %t142, ptr %t143
  br label %L449
L451:
  %t144 = load ptr, ptr %t143
  call void @__ada_master_unwind(ptr %t144)
  br label %L450
L449:
  br label %L453
L453:
  %t145 = load i32, ptr %t7
  switch i32 %t145, label %L454 [ i32 1, label %L455 ]
L455:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13289)
          to label %L456 unwind label %L452
L456:
  br label %L453
L452:
  %t148 = landingpad { ptr, i32 }
          cleanup
  br label %L451
L450:
  store i8 1, ptr @__finalize_failed
  br label %L453
L454:
  %t149 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L457, label %L458, !prof !0
L457:
  br label %L448  ; a Finalize propagated an exception
L458:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Create
  ; [bookmark_api.adb:210:4]
; ============================================================
define void @bookmark_api__create_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [80 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13292 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t30 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_4
  %t31 = load i64, ptr @__rt_cbnd_4
  store i64 %t31, ptr %t30
  %t35 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_5
  %t36 = load i64, ptr @__rt_cbnd_5
  store i64 %t36, ptr %t35
  %t40 = getelementptr i8, ptr %__type_state, i64 16  ; this activation's __rt_rec_6_off0
  %t41 = load i64, ptr @__rt_rec_6_off0
  store i64 %t41, ptr %t40
  %t44 = getelementptr i8, ptr %__type_state, i64 24  ; this activation's __rt_rec_6_off1
  %t45 = load i64, ptr @__rt_rec_6_off1
  store i64 %t45, ptr %t44
  %t48 = getelementptr i8, ptr %__type_state, i64 32  ; this activation's __rt_rec_6_off2
  %t49 = load i64, ptr @__rt_rec_6_off2
  store i64 %t49, ptr %t48
  %t52 = getelementptr i8, ptr %__type_state, i64 40  ; this activation's __rt_rec_6_off3
  %t53 = load i64, ptr @__rt_rec_6_off3
  store i64 %t53, ptr %t52
  %t56 = getelementptr i8, ptr %__type_state, i64 48  ; this activation's __rt_rec_6_off4
  %t57 = load i64, ptr @__rt_rec_6_off4
  store i64 %t57, ptr %t56
  %t69 = getelementptr i8, ptr %__type_state, i64 56  ; this activation's __rt_rec_6_off5
  %t70 = load i64, ptr @__rt_rec_6_off5
  store i64 %t70, ptr %t69
  %t73 = getelementptr i8, ptr %__type_state, i64 64  ; this activation's __rt_rec_6_off6
  %t74 = load i64, ptr @__rt_rec_6_off6
  store i64 %t74, ptr %t73
  %t77 = getelementptr i8, ptr %__type_state, i64 72  ; this activation's __rt_rec_6_size
  %t78 = load i64, ptr @__rt_rec_6_size
  store i64 %t78, ptr %t77
  %t136 = alloca i32
  %t140 = alloca i32
  %t177 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t259 = alloca ptr  ; finalizable object
  store ptr null, ptr %t259
  %insert_s13295 = alloca [13 x i8], align 8  ; record type
  %t307 = alloca ptr
  %t456 = alloca ptr
  %t468 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L460, label %L459, !prof !1  ; stack extent probe
L459:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L460
L460:
  %request_s13290 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13291 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L461
L463:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L462
L461:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13290, i32 %t16, ptr %t13)
          to label %L465 unwind label %L464
L465:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L466, label %L467, !prof !0
L466:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L467:
  store ptr %t22, ptr %db__renamed_addr_s13292
  ; [bookmark_api.adb:212:7]
  ; VAR Fields : ptr
  ; apply Json_Nodes (function)
  %t28 = invoke i32 @sparrow__http__requests__json_nodes_s2351373030(ptr %request_s13290)
          to label %L468 unwind label %L464
L468:
  %t29 = sext i32 %t28 to i64
  store i64 %t29, ptr @__rt_cbnd_4
  store i64 %t29, ptr %t30
  ; apply Json_Text (function)
  %t33 = invoke i32 @sparrow__http__requests__json_text_s4013837098(ptr %request_s13290)
          to label %L469 unwind label %L464
L469:
  %t34 = sext i32 %t33 to i64
  store i64 %t34, ptr @__rt_cbnd_5
  store i64 %t34, ptr %t35
  %t37 = load i64, ptr %t30
  %t38 = load i64, ptr %t35
  store i64 0, ptr @__rt_rec_6_off0
  store i64 0, ptr %t40
  %t43 = add i64 0, 4
  store i64 %t43, ptr @__rt_rec_6_off1
  store i64 %t43, ptr %t44
  %t47 = add i64 %t43, 4
  store i64 %t47, ptr @__rt_rec_6_off2
  store i64 %t47, ptr %t48
  %t51 = add i64 %t47, 16
  store i64 %t51, ptr @__rt_rec_6_off3
  store i64 %t51, ptr %t52
  %t55 = add i64 %t51, 4
  store i64 %t55, ptr @__rt_rec_6_off4
  store i64 %t55, ptr %t56
  %t60 = sext i64 1 to i128
  %t61 = sext i64 %t38 to i128
  %t62 = sub i128 %t61, %t60
  %t63 = add i128 %t62, 1
  %t64 = icmp sgt i128 %t60, %t61
  %t65 = select i1 %t64, i128 0, i128 %t63
  %t66 = trunc i128 %t65 to i64
  %t67 = mul i64 1, %t66
  %t68 = add i64 %t55, %t67
  store i64 %t68, ptr @__rt_rec_6_off5
  store i64 %t68, ptr %t69
  %t72 = add i64 %t68, 4
  store i64 %t72, ptr @__rt_rec_6_off6
  store i64 %t72, ptr %t73
  %t76 = add i64 %t72, 1
  store i64 %t76, ptr @__rt_rec_6_size
  store i64 %t76, ptr %t77
  %t80 = load i64, ptr %t77
  %t79 = add i64 %t80, 0  ; rt record size
  %stack.now.81 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.82 = ptrtoint ptr %stack.now.81 to i64
  %frame.reaches = sub i64 %stack.now.addr.82, %t79  ; where this frame reaches
  %stack.floor.84 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.85 = icmp ugt i64 %frame.reaches, %stack.floor.84
  br i1 %stack.fits.85, label %L471, label %L470, !prof !1  ; stack extent probe
L470:
  invoke void @__ada_stack_check(i64 %t79)  ; storage exhaustion check
          to label %L472 unwind label %L464
L472:
  br label %L471
L471:
  %t86 = alloca i8, i64 %t79, align 16  ; record sized by its discriminants
  call void asm sideeffect "", "r"(ptr %t86)
  %fields_s13294 = getelementptr i8, ptr %t86, i64 0  ; record sized by its discriminants
  %t87 = getelementptr i8, ptr %fields_s13294, i64 0
  call void @llvm.memset.p0.i64(ptr %t87, i8 0, i64 %t79, i1 false)  ; cleared before initialisation
  %t88 = getelementptr i8, ptr %fields_s13294, i64 0
  %t89 = load i64, ptr %t30
  %t90 = trunc i64 %t89 to i32
  %t93 = icmp sge i32 %t90, 1
  %t94 = icmp sle i32 %t90, 1048576
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L474, label %L473, !prof !1
L473:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L474:
  %t99 = load i64, ptr %t40
  %t100 = getelementptr i8, ptr %t88, i64 %t99  ; placed field
  store i32 %t90, ptr %t100  ; .Node_Capacity
  %t101 = load i64, ptr %t35
  %t102 = trunc i64 %t101 to i32
  %t105 = icmp sge i32 %t102, 1
  %t106 = icmp sle i32 %t102, 2147483647
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L476, label %L475, !prof !1
L475:
  %t108 = ptrtoint ptr @__exc.constraint_error to i64
  %t109 = inttoptr i64 %t108 to ptr
  store ptr %t109, ptr @__current_exception  ; bound check
  %t110 = load ptr, ptr @__pending_detail
  store ptr %t110, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L476:
  %t111 = load i64, ptr %t44
  %t112 = getelementptr i8, ptr %t88, i64 %t111  ; placed field
  store i32 %t102, ptr %t112  ; .Text_Capacity
  %t114 = load i64, ptr %t35
  %t115 = trunc i64 %t114 to i32
  %t116 = icmp sgt i32 1, %t115
  br i1 %t116, label %L477, label %L478
L478:
  %t119 = icmp sge i32 1, 1
  %t120 = icmp sle i32 1, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L480, label %L479, !prof !1
L479:
  %t122 = ptrtoint ptr @__exc.constraint_error to i64
  %t123 = inttoptr i64 %t122 to ptr
  store ptr %t123, ptr @__current_exception  ; bound check
  %t124 = load ptr, ptr @__pending_detail
  store ptr %t124, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L480:
  %t127 = icmp sge i32 %t115, 1
  %t128 = icmp sle i32 %t115, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L482, label %L481, !prof !1
L481:
  %t130 = ptrtoint ptr @__exc.constraint_error to i64
  %t131 = inttoptr i64 %t130 to ptr
  store ptr %t131, ptr @__current_exception  ; bound check
  %t132 = load ptr, ptr @__pending_detail
  store ptr %t132, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L482:
  br label %L477
L477:
  %t133 = load i64, ptr %t40
  %t134 = getelementptr i8, ptr %t88, i64 %t133  ; placed field
  %t135 = load i32, ptr %t134  ; .Node_Capacity
  store i32 %t135, ptr %t136
  %t137 = load i64, ptr %t44
  %t138 = getelementptr i8, ptr %t88, i64 %t137  ; placed field
  %t139 = load i32, ptr %t138  ; .Text_Capacity
  store i32 %t139, ptr %t140
  %t141 = load i64, ptr %t40
  %t142 = getelementptr i8, ptr %t88, i64 %t141  ; Node_Capacity disc bind
  %t143 = load i64, ptr %t44
  %t144 = getelementptr i8, ptr %t88, i64 %t143  ; Text_Capacity disc bind
  %t145 = add i32 0, 0
  %t148 = icmp sge i32 %t145, 0
  %t149 = icmp sle i32 %t145, 1048576
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L484, label %L483, !prof !1
L483:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L484:
  %t154 = load i64, ptr %t52
  %t155 = getelementptr i8, ptr %t88, i64 %t154  ; Node_Total rt default
  store i32 %t145, ptr %t155
  %t157 = load i32, ptr %t140
  %t158 = sext i32 1 to i64
  %t159 = sext i32 %t157 to i64
  %t160 = sub i64 %t159, %t158
  %t161 = add i64 %t160, 1
  %t162 = icmp sgt i64 %t158, %t159
  %t163 = select i1 %t162, i64 0, i64 %t161
  %t164 = mul i64 %t163, 1
  %t165 = icmp slt i64 %t164, 0
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = icmp ugt i64 %t166, 2147483647
  br i1 %t167, label %L485, label %L486, !prof !0
L485:
  %t168 = ptrtoint ptr @__exc.storage_error to i64
  %t169 = inttoptr i64 %t168 to ptr
  store ptr %t169, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t170 = load ptr, ptr @__pending_detail
  store ptr %t170, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L486:
  %stack.now.171 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.172 = ptrtoint ptr %stack.now.171 to i64
  %frame.reaches.173 = sub i64 %stack.now.addr.172, %t166  ; where this frame reaches
  %stack.floor.174 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.175 = icmp ugt i64 %frame.reaches.173, %stack.floor.174
  br i1 %stack.fits.175, label %L488, label %L487, !prof !1  ; stack extent probe
L487:
  invoke void @__ada_stack_check(i64 %t166)  ; storage exhaustion check
          to label %L489 unwind label %L464
L489:
  br label %L488
L488:
  %t176 = alloca i8, i64 %t166, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t176)
  %t178 = icmp sgt i32 1, %t157
  br i1 %t178, label %L493, label %L490, !prof !5  ; -> loop.exit / loop.init
L490:
  store i32 1, ptr %t177
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L491
L491:
  %t180 = load i32, ptr %t177
  %t181 = sub i32 %t180, 1
  %t182 = add i8 0, 32
  %t185 = zext i8 %t182 to i32
  %t186 = icmp sge i32 %t185, 0
  %t187 = icmp sle i32 %t185, 255
  %t188 = and i1 %t186, %t187
  br i1 %t188, label %L495, label %L494, !prof !1
L494:
  %t189 = ptrtoint ptr @__exc.constraint_error to i64
  %t190 = inttoptr i64 %t189 to ptr
  store ptr %t190, ptr @__current_exception  ; bound check
  %t191 = load ptr, ptr @__pending_detail
  store ptr %t191, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L495:
  %t192 = getelementptr i8, ptr %t176, i32 %t181
  store i8 %t182, ptr %t192
  br label %L492
L492:
  %t193 = icmp eq i32 %t180, %t157
  br i1 %t193, label %L493, label %L496  ; -> loop.exit / loop.inc
L496:
  %t194 = add nsw i32 %t180, 1
  store i32 %t194, ptr %t177
  br label %L491
L493:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t157, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t202 = icmp ne i32 1, 1
  br i1 %t202, label %L497, label %L498, !prof !0
L497:
  %t203 = ptrtoint ptr @__exc.constraint_error to i64
  %t204 = inttoptr i64 %t203 to ptr
  store ptr %t204, ptr @__current_exception  ; record component array default does not slide
  %t205 = load ptr, ptr @__pending_detail
  store ptr %t205, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L498:
  %t206 = load i64, ptr %t56
  %t207 = getelementptr i8, ptr %t88, i64 %t206  ; Text rt default
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.210 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.210
  %a1.last.addr.212 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.212
  %t214 = sext i32 %a1.first to i64
  %t215 = sext i32 %a1.last to i64
  %t216 = sub i64 %t215, %t214
  %t217 = add i64 %t216, 1
  %t218 = icmp sgt i64 %t214, %t215
  %t219 = select i1 %t218, i64 0, i64 %t217
  call void @llvm.memcpy.p0.p0.i64(ptr %t207, ptr %a.data, i64 %t219, i1 false)
  %t220 = add i32 0, 0
  %t223 = icmp sge i32 %t220, 0
  %t224 = icmp sle i32 %t220, 2147483647
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L500, label %L499, !prof !1
L499:
  %t226 = ptrtoint ptr @__exc.constraint_error to i64
  %t227 = inttoptr i64 %t226 to ptr
  store ptr %t227, ptr @__current_exception  ; bound check
  %t228 = load ptr, ptr @__pending_detail
  store ptr %t228, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L500:
  %t229 = load i64, ptr %t69
  %t230 = getelementptr i8, ptr %t88, i64 %t229  ; Text_Length rt default
  store i32 %t220, ptr %t230
  %t232 = load i64, ptr %t73
  %t233 = getelementptr i8, ptr %t88, i64 %t232  ; Parsed rt default
  store i8 0, ptr %t233
  %t234 = load i64, ptr %t48
  %t235 = getelementptr i8, ptr %t88, i64 %t234  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t235  ; access default = null
  %t237 = load i64, ptr %t44
  %t238 = getelementptr i8, ptr %t88, i64 %t237  ; placed field
  %t239 = load i32, ptr %t238  ; .Text_Capacity
  %t240 = icmp sgt i32 1, %t239
  br i1 %t240, label %L501, label %L502
L502:
  %t243 = icmp sge i32 1, 1
  %t244 = icmp sle i32 1, 2147483647
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L504, label %L503, !prof !1
L503:
  %t246 = ptrtoint ptr @__exc.constraint_error to i64
  %t247 = inttoptr i64 %t246 to ptr
  store ptr %t247, ptr @__current_exception  ; bound check
  %t248 = load ptr, ptr @__pending_detail
  store ptr %t248, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L504:
  %t251 = icmp sge i32 %t239, 1
  %t252 = icmp sle i32 %t239, 2147483647
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L506, label %L505, !prof !1
L505:
  %t254 = ptrtoint ptr @__exc.constraint_error to i64
  %t255 = inttoptr i64 %t254 to ptr
  store ptr %t255, ptr @__current_exception  ; bound check
  %t256 = load ptr, ptr @__pending_detail
  store ptr %t256, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L506:
  br label %L501
L501:
  invoke void @sparrow__json__document.initialize(ptr %fields_s13294)
          to label %L507 unwind label %L464
L507:
  store ptr %fields_s13294, ptr %t259
  store i32 1, ptr %t7
  ; [bookmark_api.adb:213:7]
  ; VAR Insert : ptr
  %t260 = getelementptr i8, ptr %insert_s13295, i64 0
  call void @llvm.memset.p0.i64(ptr %t260, i8 0, i64 13, i1 false)  ; cleared
  %t261 = getelementptr i8, ptr %insert_s13295, i64 0
  %t263 = getelementptr i8, ptr %t261, i64 4  ; Handle default
  store i64 0, ptr %t263
  %t265 = getelementptr i8, ptr %t261, i64 12  ; Has_Row default
  store i8 0, ptr %t265
  invoke void @sparrow__sqlite__statement.initialize(ptr %insert_s13295)
          to label %L508 unwind label %L464
L508:
  store i32 2, ptr %t7
  ; [bookmark_api.adb:215:7]
  ; CALL Parse_Json
  ; apply Parse_Json (procedure)
  invoke void @sparrow__http__requests__parse_json_s2794339464(ptr %request_s13290, ptr %fields_s13294, ptr @sparrow__json__default_options)
          to label %L509 unwind label %L464
L509:
  %t270 = load i64, ptr %t30
  %t271 = trunc i64 %t270 to i32
  %t272 = load i64, ptr %t40
  %t273 = getelementptr i8, ptr %fields_s13294, i64 %t272  ; placed field
  %t274 = load i32, ptr %t273  ; .Node_Capacity
  %t275 = icmp eq i32 %t274, %t271
  br i1 %t275, label %L511, label %L510, !prof !1
L510:
  %t276 = ptrtoint ptr @__exc.constraint_error to i64
  %t277 = inttoptr i64 %t276 to ptr
  store ptr %t277, ptr @__current_exception  ; discriminant check failed
  %t278 = load ptr, ptr @__pending_detail
  store ptr %t278, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L511:
  %t279 = load i64, ptr %t35
  %t280 = trunc i64 %t279 to i32
  %t281 = load i64, ptr %t44
  %t282 = getelementptr i8, ptr %fields_s13294, i64 %t281  ; placed field
  %t283 = load i32, ptr %t282  ; .Text_Capacity
  %t284 = icmp eq i32 %t283, %t280
  br i1 %t284, label %L513, label %L512, !prof !1
L512:
  %t285 = ptrtoint ptr @__exc.constraint_error to i64
  %t286 = inttoptr i64 %t285 to ptr
  store ptr %t286, ptr @__current_exception  ; discriminant check failed
  %t287 = load ptr, ptr @__pending_detail
  store ptr %t287, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L513:
  ; [bookmark_api.adb:216:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Authorized (function)
  %t290 = invoke i8 @bookmark_api__authorized_s4048297390(ptr %request_s13290, ptr %response_s13291)
          to label %L515 unwind label %L464
L515:
  %t292 = icmp ne i8 %t290, 0
  %t293 = xor i1 %t292, 1
  %t291 = zext i1 %t293 to i8
  %t294 = icmp ne i8 %t291, 0
  br label %Lorelse_check518
Lorelse_check518:
  br i1 %t294, label %Lorelse_done517, label %Lorelse_right516
Lorelse_right516:
  ; apply Acceptable (function)
  %t298 = invoke i8 @bookmark_api__acceptable_s2467062832(ptr %request_s13290, ptr %response_s13291, ptr %fields_s13294)
          to label %L519 unwind label %L464
L519:
  %t300 = icmp ne i8 %t298, 0
  %t301 = xor i1 %t300, 1
  %t299 = zext i1 %t301 to i8
  %t302 = icmp ne i8 %t299, 0
  br label %Lorelse_merge520
Lorelse_merge520:
  br label %Lorelse_done517
Lorelse_done517:
  %t303 = phi i1 [ true, %Lorelse_check518 ], [ %t302, %Lorelse_merge520 ]
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L521, label %L522  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L521:
  ; [bookmark_api.adb:217:10]
  ; RETURN from Create
  %t306 = call ptr @__ada_master_current()
  store ptr %t306, ptr %t307
  br label %L523
L525:
  %t308 = load ptr, ptr %t307
  call void @__ada_master_unwind(ptr %t308)
  br label %L524
L523:
  br label %L527
L527:
  %t309 = load i32, ptr %t7
  switch i32 %t309, label %L528 [ i32 1, label %L529 i32 2, label %L530 ]
L530:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13295)
          to label %L531 unwind label %L526
L531:
  br label %L527
L529:
  store i32 0, ptr %t7
  %t312 = load ptr, ptr %t259
  %t313 = icmp ne ptr %t312, null
  br i1 %t313, label %L532, label %L527
L532:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t312)
          to label %L533 unwind label %L526
L533:
  br label %L527
L526:
  %t314 = landingpad { ptr, i32 }
          cleanup
  br label %L525
L524:
  store i8 1, ptr @__finalize_failed
  br label %L527
L528:
  %t315 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t316 = icmp ne i8 %t315, 0
  br i1 %t316, label %L534, label %L535, !prof !0
L534:
  %t317 = ptrtoint ptr @__exc.program_error to i64
  %t318 = inttoptr i64 %t317 to ptr
  store ptr %t318, ptr @__current_exception  ; a Finalize propagated an exception
  %t319 = load ptr, ptr @__pending_detail
  store ptr %t319, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L535:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L522:
  br label %L514
  ; -- END IF
L514:
  ; [bookmark_api.adb:219:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t321 = load ptr, ptr %db__renamed_addr_s13292  ; renamed address
  %t323 = getelementptr [84 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.324 = insertvalue {ptr, ptr} undef, ptr %t323, 0
  %fat.325 = insertvalue {ptr, ptr} %fat.data.324, ptr @.bnd45, 1
  %t326 = load {ptr, ptr}, ptr @bookmark_api__columns
  %a.bounds.327 = extractvalue {ptr, ptr} %fat.325, 1
  %a1.first.addr.328 = getelementptr inbounds i32, ptr %a.bounds.327, i32 0
  %a1.first.329 = load i32, ptr %a1.first.addr.328
  %a1.last.addr.330 = getelementptr inbounds i32, ptr %a.bounds.327, i32 1
  %a1.last.331 = load i32, ptr %a1.last.addr.330
  %a.data.332 = extractvalue {ptr, ptr} %fat.325, 0
  %a.bounds.333 = extractvalue {ptr, ptr} %t326, 1
  %a1.first.addr.334 = getelementptr inbounds i32, ptr %a.bounds.333, i32 0
  %a1.first.335 = load i32, ptr %a1.first.addr.334
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.333, i32 1
  %a1.last.337 = load i32, ptr %a1.last.addr.336
  %a.data.338 = extractvalue {ptr, ptr} %t326, 0
  %t339 = sext i32 %a1.first.329 to i64
  %t340 = sext i32 %a1.last.331 to i64
  %t341 = sub i64 %t340, %t339
  %t342 = add i64 %t341, 1
  %t343 = icmp sgt i64 %t339, %t340
  %t344 = select i1 %t343, i64 0, i64 %t342
  %t345 = sext i32 %a1.first.335 to i64
  %t346 = sext i32 %a1.last.337 to i64
  %t347 = sub i64 %t346, %t345
  %t348 = add i64 %t347, 1
  %t349 = icmp sgt i64 %t345, %t346
  %t350 = select i1 %t349, i64 0, i64 %t348
  %t351 = add i64 %t344, %t350
  %t352 = icmp eq i64 %t344, 0
  %t353 = select i1 %t352, i32 %a1.first.335, i32 %a1.first.329  ; result low (null-left → right's low)
  %t354 = sext i32 %t353 to i64
  %t355 = add i64 %t354, %t351
  %t356 = sub i64 %t355, 1  ; low + total_len - 1
  %t357 = sext i32 %a1.last.337 to i64
  %t358 = select i1 %t352, i64 %t357, i64 %t356  ; result high (null-left → right's high)
  %t359 = icmp ne i64 %t351, 0
  %t361 = sext i32 2147483647 to i64
  %t362 = icmp sgt i64 %t358, %t361
  %t363 = and i1 %t362, %t359  ; upper-bound check (non-null result)
  br i1 %t363, label %L536, label %L537, !prof !0
L536:
  %t364 = ptrtoint ptr @__exc.constraint_error to i64
  %t365 = inttoptr i64 %t364 to ptr
  store ptr %t365, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t366 = load ptr, ptr @__pending_detail
  store ptr %t366, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L537:
  %a.block.bytes = add i64 %t351, 8  ; bounds and elements together
  %a.bounds.368 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L538 unwind label %L464
L538:
  %a.data.369 = getelementptr i8, ptr %a.bounds.368, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.369, ptr %a.data.332, i64 %t344, i1 false)
  %t370 = getelementptr i8, ptr %a.data.369, i64 %t344
  call void @llvm.memcpy.p0.p0.i64(ptr %t370, ptr %a.data.338, i64 %t350, i1 false)
  %t371 = trunc i64 %t358 to i32
  %a1.first.addr.372 = getelementptr inbounds i32, ptr %a.bounds.368, i32 0
  store i32 %t353, ptr %a1.first.addr.372
  %a1.last.addr.373 = getelementptr inbounds i32, ptr %a.bounds.368, i32 1
  store i32 %t371, ptr %a1.last.addr.373
  %fat.data.374 = insertvalue {ptr, ptr} undef, ptr %a.data.369, 0
  %fat.375 = insertvalue {ptr, ptr} %fat.data.374, ptr %a.bounds.368, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t321, ptr %insert_s13295, {ptr, ptr} %fat.375)
          to label %L539 unwind label %L464
L539:
  ; [bookmark_api.adb:221:7]
  ; CALL Bind_Fields
  ; apply Bind_Fields (procedure)
  invoke void @bookmark_api__bind_fields_s4104836219(ptr %insert_s13295, ptr %fields_s13294)
          to label %L540 unwind label %L464
L540:
  ; [bookmark_api.adb:222:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t379 = add i32 0, 4
  %t382 = icmp sge i32 %t379, 1
  %t383 = icmp sle i32 %t379, 2147483647
  %t384 = and i1 %t382, %t383
  br i1 %t384, label %L542, label %L541, !prof !1
L541:
  %t385 = ptrtoint ptr @__exc.constraint_error to i64
  %t386 = inttoptr i64 %t385 to ptr
  store ptr %t386, ptr @__current_exception  ; bound check
  %t387 = load ptr, ptr @__pending_detail
  store ptr %t387, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L542:
  ; apply Long (type conversion)
  ; apply Now (function)
  %t389 = invoke i64 @sparrow__http__requests__now_s2724145426(ptr %request_s13290)
          to label %L543 unwind label %L464
L543:
  ; bound check omitted: the operands confine the value to Long
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s13295, i32 %t379, i64 %t389)
          to label %L544 unwind label %L464
L544:
  ; [bookmark_api.adb:223:7]
  ; CALL Send_Bookmark
  ; apply Send_Bookmark (procedure)
  invoke void @bookmark_api__send_bookmark_s4028073222(ptr %response_s13291, ptr %insert_s13295, i16 201)
          to label %L545 unwind label %L464
L545:
  ; [bookmark_api.adb:224:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t394 = getelementptr [8 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.395 = insertvalue {ptr, ptr} undef, ptr %t394, 0
  %fat.396 = insertvalue {ptr, ptr} %fat.data.395, ptr @.bnd46, 1
  %t397 = getelementptr [15 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.398 = insertvalue {ptr, ptr} undef, ptr %t397, 0
  %fat.399 = insertvalue {ptr, ptr} %fat.data.398, ptr @.bnd47, 1
  ; apply Decimal_Image (function)
  ; apply Last_Insert_Id (function)
  %t400 = load ptr, ptr %db__renamed_addr_s13292  ; renamed address
  %t401 = invoke i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr %t400)
          to label %L546 unwind label %L464
L546:
  %t402 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t401)
          to label %L547 unwind label %L464
L547:
  %a.bounds.403 = extractvalue {ptr, ptr} %fat.399, 1
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %a.bounds.403, i32 0
  %a1.first.405 = load i32, ptr %a1.first.addr.404
  %a1.last.addr.406 = getelementptr inbounds i32, ptr %a.bounds.403, i32 1
  %a1.last.407 = load i32, ptr %a1.last.addr.406
  %a.data.408 = extractvalue {ptr, ptr} %fat.399, 0
  %a.bounds.409 = extractvalue {ptr, ptr} %t402, 1
  %a1.first.addr.410 = getelementptr inbounds i32, ptr %a.bounds.409, i32 0
  %a1.first.411 = load i32, ptr %a1.first.addr.410
  %a1.last.addr.412 = getelementptr inbounds i32, ptr %a.bounds.409, i32 1
  %a1.last.413 = load i32, ptr %a1.last.addr.412
  %a.data.414 = extractvalue {ptr, ptr} %t402, 0
  %t415 = sext i32 %a1.first.405 to i64
  %t416 = sext i32 %a1.last.407 to i64
  %t417 = sub i64 %t416, %t415
  %t418 = add i64 %t417, 1
  %t419 = icmp sgt i64 %t415, %t416
  %t420 = select i1 %t419, i64 0, i64 %t418
  %t421 = sext i32 %a1.first.411 to i64
  %t422 = sext i32 %a1.last.413 to i64
  %t423 = sub i64 %t422, %t421
  %t424 = add i64 %t423, 1
  %t425 = icmp sgt i64 %t421, %t422
  %t426 = select i1 %t425, i64 0, i64 %t424
  %t427 = add i64 %t420, %t426
  %t428 = icmp eq i64 %t420, 0
  %t429 = select i1 %t428, i32 %a1.first.411, i32 %a1.first.405  ; result low (null-left → right's low)
  %t430 = sext i32 %t429 to i64
  %t431 = add i64 %t430, %t427
  %t432 = sub i64 %t431, 1  ; low + total_len - 1
  %t433 = sext i32 %a1.last.413 to i64
  %t434 = select i1 %t428, i64 %t433, i64 %t432  ; result high (null-left → right's high)
  %t435 = icmp ne i64 %t427, 0
  %t437 = sext i32 2147483647 to i64
  %t438 = icmp sgt i64 %t434, %t437
  %t439 = and i1 %t438, %t435  ; upper-bound check (non-null result)
  br i1 %t439, label %L548, label %L549, !prof !0
L548:
  %t440 = ptrtoint ptr @__exc.constraint_error to i64
  %t441 = inttoptr i64 %t440 to ptr
  store ptr %t441, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t442 = load ptr, ptr @__pending_detail
  store ptr %t442, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L463
L549:
  %a.block.bytes.443 = add i64 %t427, 8  ; bounds and elements together
  %a.bounds.444 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.443)
          to label %L550 unwind label %L464
L550:
  %a.data.445 = getelementptr i8, ptr %a.bounds.444, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.445, ptr %a.data.408, i64 %t420, i1 false)
  %t446 = getelementptr i8, ptr %a.data.445, i64 %t420
  call void @llvm.memcpy.p0.p0.i64(ptr %t446, ptr %a.data.414, i64 %t426, i1 false)
  %t447 = trunc i64 %t434 to i32
  %a1.first.addr.448 = getelementptr inbounds i32, ptr %a.bounds.444, i32 0
  store i32 %t429, ptr %a1.first.addr.448
  %a1.last.addr.449 = getelementptr inbounds i32, ptr %a.bounds.444, i32 1
  store i32 %t447, ptr %a1.last.addr.449
  %fat.data.450 = insertvalue {ptr, ptr} undef, ptr %a.data.445, 0
  %fat.451 = insertvalue {ptr, ptr} %fat.data.450, ptr %a.bounds.444, 1
  invoke void @sparrow__http__responses__set_header_s3016099915(ptr %response_s13291, {ptr, ptr} %fat.396, {ptr, ptr} %fat.451)
          to label %L551 unwind label %L464
L551:
  br label %L552
L464:
  %t452 = landingpad { ptr, i32 }
          cleanup
  br label %L463
L462:
  %t453 = call i64 @__ada_current_exception()
  %t454 = load ptr, ptr @__reported_detail
  %t455 = call ptr @__ada_master_current()
  store ptr %t455, ptr %t456
  br label %L553
L555:
  %t457 = load ptr, ptr %t456
  call void @__ada_master_unwind(ptr %t457)
  br label %L554
L553:
  br label %L557
L557:
  %t458 = load i32, ptr %t7
  switch i32 %t458, label %L558 [ i32 1, label %L559 i32 2, label %L560 ]
L560:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13295)
          to label %L561 unwind label %L556
L561:
  br label %L557
L559:
  store i32 0, ptr %t7
  %t461 = load ptr, ptr %t259
  %t462 = icmp ne ptr %t461, null
  br i1 %t462, label %L562, label %L557
L562:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t461)
          to label %L563 unwind label %L556
L563:
  br label %L557
L556:
  %t463 = landingpad { ptr, i32 }
          cleanup
  br label %L555
L554:
  store i8 1, ptr @__finalize_failed
  br label %L557
L558:
  %t464 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t465 = icmp ne i8 %t464, 0
  br i1 %t465, label %L564, label %L565, !prof !0
L564:
  br label %L566
L566:
  %t466 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t466)  ; a Finalize propagated an exception
  unreachable
L565:
  store ptr %t454, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t453)  ; propagates after finalization
  unreachable
L552:
  %t467 = call ptr @__ada_master_current()
  store ptr %t467, ptr %t468
  br label %L567
L569:
  %t469 = load ptr, ptr %t468
  call void @__ada_master_unwind(ptr %t469)
  br label %L568
L567:
  br label %L571
L571:
  %t470 = load i32, ptr %t7
  switch i32 %t470, label %L572 [ i32 1, label %L573 i32 2, label %L574 ]
L574:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s13295)
          to label %L575 unwind label %L570
L575:
  br label %L571
L573:
  store i32 0, ptr %t7
  %t473 = load ptr, ptr %t259
  %t474 = icmp ne ptr %t473, null
  br i1 %t474, label %L576, label %L571
L576:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t473)
          to label %L577 unwind label %L570
L577:
  br label %L571
L570:
  %t475 = landingpad { ptr, i32 }
          cleanup
  br label %L569
L568:
  store i8 1, ptr @__finalize_failed
  br label %L571
L572:
  %t476 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t477 = icmp ne i8 %t476, 0
  br i1 %t477, label %L578, label %L579, !prof !0
L578:
  br label %L566  ; a Finalize propagated an exception
L579:
  %ss.mark.held.478 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.478)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Replace
  ; [bookmark_api.adb:228:4]
; ============================================================
define void @bookmark_api__replace_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [80 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13298 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t30 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_7
  %t31 = load i64, ptr @__rt_cbnd_7
  store i64 %t31, ptr %t30
  %t35 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_8
  %t36 = load i64, ptr @__rt_cbnd_8
  store i64 %t36, ptr %t35
  %t40 = getelementptr i8, ptr %__type_state, i64 16  ; this activation's __rt_rec_9_off0
  %t41 = load i64, ptr @__rt_rec_9_off0
  store i64 %t41, ptr %t40
  %t44 = getelementptr i8, ptr %__type_state, i64 24  ; this activation's __rt_rec_9_off1
  %t45 = load i64, ptr @__rt_rec_9_off1
  store i64 %t45, ptr %t44
  %t48 = getelementptr i8, ptr %__type_state, i64 32  ; this activation's __rt_rec_9_off2
  %t49 = load i64, ptr @__rt_rec_9_off2
  store i64 %t49, ptr %t48
  %t52 = getelementptr i8, ptr %__type_state, i64 40  ; this activation's __rt_rec_9_off3
  %t53 = load i64, ptr @__rt_rec_9_off3
  store i64 %t53, ptr %t52
  %t56 = getelementptr i8, ptr %__type_state, i64 48  ; this activation's __rt_rec_9_off4
  %t57 = load i64, ptr @__rt_rec_9_off4
  store i64 %t57, ptr %t56
  %t69 = getelementptr i8, ptr %__type_state, i64 56  ; this activation's __rt_rec_9_off5
  %t70 = load i64, ptr @__rt_rec_9_off5
  store i64 %t70, ptr %t69
  %t73 = getelementptr i8, ptr %__type_state, i64 64  ; this activation's __rt_rec_9_off6
  %t74 = load i64, ptr @__rt_rec_9_off6
  store i64 %t74, ptr %t73
  %t77 = getelementptr i8, ptr %__type_state, i64 72  ; this activation's __rt_rec_9_size
  %t78 = load i64, ptr @__rt_rec_9_size
  store i64 %t78, ptr %t77
  %t136 = alloca i32
  %t140 = alloca i32
  %t177 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t259 = alloca ptr  ; finalizable object
  store ptr null, ptr %t259
  %update_s13301 = alloca [13 x i8], align 8  ; record type
  %t307 = alloca ptr
  %t402 = alloca ptr
  %t414 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L581, label %L580, !prof !1  ; stack extent probe
L580:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L581
L581:
  %request_s13296 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13297 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L582
L584:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L583
L582:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13296, i32 %t16, ptr %t13)
          to label %L586 unwind label %L585
L586:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L587, label %L588, !prof !0
L587:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L588:
  store ptr %t22, ptr %db__renamed_addr_s13298
  ; [bookmark_api.adb:230:7]
  ; VAR Fields : ptr
  ; apply Json_Nodes (function)
  %t28 = invoke i32 @sparrow__http__requests__json_nodes_s2351373030(ptr %request_s13296)
          to label %L589 unwind label %L585
L589:
  %t29 = sext i32 %t28 to i64
  store i64 %t29, ptr @__rt_cbnd_7
  store i64 %t29, ptr %t30
  ; apply Json_Text (function)
  %t33 = invoke i32 @sparrow__http__requests__json_text_s4013837098(ptr %request_s13296)
          to label %L590 unwind label %L585
L590:
  %t34 = sext i32 %t33 to i64
  store i64 %t34, ptr @__rt_cbnd_8
  store i64 %t34, ptr %t35
  %t37 = load i64, ptr %t30
  %t38 = load i64, ptr %t35
  store i64 0, ptr @__rt_rec_9_off0
  store i64 0, ptr %t40
  %t43 = add i64 0, 4
  store i64 %t43, ptr @__rt_rec_9_off1
  store i64 %t43, ptr %t44
  %t47 = add i64 %t43, 4
  store i64 %t47, ptr @__rt_rec_9_off2
  store i64 %t47, ptr %t48
  %t51 = add i64 %t47, 16
  store i64 %t51, ptr @__rt_rec_9_off3
  store i64 %t51, ptr %t52
  %t55 = add i64 %t51, 4
  store i64 %t55, ptr @__rt_rec_9_off4
  store i64 %t55, ptr %t56
  %t60 = sext i64 1 to i128
  %t61 = sext i64 %t38 to i128
  %t62 = sub i128 %t61, %t60
  %t63 = add i128 %t62, 1
  %t64 = icmp sgt i128 %t60, %t61
  %t65 = select i1 %t64, i128 0, i128 %t63
  %t66 = trunc i128 %t65 to i64
  %t67 = mul i64 1, %t66
  %t68 = add i64 %t55, %t67
  store i64 %t68, ptr @__rt_rec_9_off5
  store i64 %t68, ptr %t69
  %t72 = add i64 %t68, 4
  store i64 %t72, ptr @__rt_rec_9_off6
  store i64 %t72, ptr %t73
  %t76 = add i64 %t72, 1
  store i64 %t76, ptr @__rt_rec_9_size
  store i64 %t76, ptr %t77
  %t80 = load i64, ptr %t77
  %t79 = add i64 %t80, 0  ; rt record size
  %stack.now.81 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.82 = ptrtoint ptr %stack.now.81 to i64
  %frame.reaches = sub i64 %stack.now.addr.82, %t79  ; where this frame reaches
  %stack.floor.84 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.85 = icmp ugt i64 %frame.reaches, %stack.floor.84
  br i1 %stack.fits.85, label %L592, label %L591, !prof !1  ; stack extent probe
L591:
  invoke void @__ada_stack_check(i64 %t79)  ; storage exhaustion check
          to label %L593 unwind label %L585
L593:
  br label %L592
L592:
  %t86 = alloca i8, i64 %t79, align 16  ; record sized by its discriminants
  call void asm sideeffect "", "r"(ptr %t86)
  %fields_s13300 = getelementptr i8, ptr %t86, i64 0  ; record sized by its discriminants
  %t87 = getelementptr i8, ptr %fields_s13300, i64 0
  call void @llvm.memset.p0.i64(ptr %t87, i8 0, i64 %t79, i1 false)  ; cleared before initialisation
  %t88 = getelementptr i8, ptr %fields_s13300, i64 0
  %t89 = load i64, ptr %t30
  %t90 = trunc i64 %t89 to i32
  %t93 = icmp sge i32 %t90, 1
  %t94 = icmp sle i32 %t90, 1048576
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L595, label %L594, !prof !1
L594:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L595:
  %t99 = load i64, ptr %t40
  %t100 = getelementptr i8, ptr %t88, i64 %t99  ; placed field
  store i32 %t90, ptr %t100  ; .Node_Capacity
  %t101 = load i64, ptr %t35
  %t102 = trunc i64 %t101 to i32
  %t105 = icmp sge i32 %t102, 1
  %t106 = icmp sle i32 %t102, 2147483647
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L597, label %L596, !prof !1
L596:
  %t108 = ptrtoint ptr @__exc.constraint_error to i64
  %t109 = inttoptr i64 %t108 to ptr
  store ptr %t109, ptr @__current_exception  ; bound check
  %t110 = load ptr, ptr @__pending_detail
  store ptr %t110, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L597:
  %t111 = load i64, ptr %t44
  %t112 = getelementptr i8, ptr %t88, i64 %t111  ; placed field
  store i32 %t102, ptr %t112  ; .Text_Capacity
  %t114 = load i64, ptr %t35
  %t115 = trunc i64 %t114 to i32
  %t116 = icmp sgt i32 1, %t115
  br i1 %t116, label %L598, label %L599
L599:
  %t119 = icmp sge i32 1, 1
  %t120 = icmp sle i32 1, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L601, label %L600, !prof !1
L600:
  %t122 = ptrtoint ptr @__exc.constraint_error to i64
  %t123 = inttoptr i64 %t122 to ptr
  store ptr %t123, ptr @__current_exception  ; bound check
  %t124 = load ptr, ptr @__pending_detail
  store ptr %t124, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L601:
  %t127 = icmp sge i32 %t115, 1
  %t128 = icmp sle i32 %t115, 2147483647
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L603, label %L602, !prof !1
L602:
  %t130 = ptrtoint ptr @__exc.constraint_error to i64
  %t131 = inttoptr i64 %t130 to ptr
  store ptr %t131, ptr @__current_exception  ; bound check
  %t132 = load ptr, ptr @__pending_detail
  store ptr %t132, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L603:
  br label %L598
L598:
  %t133 = load i64, ptr %t40
  %t134 = getelementptr i8, ptr %t88, i64 %t133  ; placed field
  %t135 = load i32, ptr %t134  ; .Node_Capacity
  store i32 %t135, ptr %t136
  %t137 = load i64, ptr %t44
  %t138 = getelementptr i8, ptr %t88, i64 %t137  ; placed field
  %t139 = load i32, ptr %t138  ; .Text_Capacity
  store i32 %t139, ptr %t140
  %t141 = load i64, ptr %t40
  %t142 = getelementptr i8, ptr %t88, i64 %t141  ; Node_Capacity disc bind
  %t143 = load i64, ptr %t44
  %t144 = getelementptr i8, ptr %t88, i64 %t143  ; Text_Capacity disc bind
  %t145 = add i32 0, 0
  %t148 = icmp sge i32 %t145, 0
  %t149 = icmp sle i32 %t145, 1048576
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L605, label %L604, !prof !1
L604:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L605:
  %t154 = load i64, ptr %t52
  %t155 = getelementptr i8, ptr %t88, i64 %t154  ; Node_Total rt default
  store i32 %t145, ptr %t155
  %t157 = load i32, ptr %t140
  %t158 = sext i32 1 to i64
  %t159 = sext i32 %t157 to i64
  %t160 = sub i64 %t159, %t158
  %t161 = add i64 %t160, 1
  %t162 = icmp sgt i64 %t158, %t159
  %t163 = select i1 %t162, i64 0, i64 %t161
  %t164 = mul i64 %t163, 1
  %t165 = icmp slt i64 %t164, 0
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = icmp ugt i64 %t166, 2147483647
  br i1 %t167, label %L606, label %L607, !prof !0
L606:
  %t168 = ptrtoint ptr @__exc.storage_error to i64
  %t169 = inttoptr i64 %t168 to ptr
  store ptr %t169, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t170 = load ptr, ptr @__pending_detail
  store ptr %t170, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L607:
  %stack.now.171 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.172 = ptrtoint ptr %stack.now.171 to i64
  %frame.reaches.173 = sub i64 %stack.now.addr.172, %t166  ; where this frame reaches
  %stack.floor.174 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.175 = icmp ugt i64 %frame.reaches.173, %stack.floor.174
  br i1 %stack.fits.175, label %L609, label %L608, !prof !1  ; stack extent probe
L608:
  invoke void @__ada_stack_check(i64 %t166)  ; storage exhaustion check
          to label %L610 unwind label %L585
L610:
  br label %L609
L609:
  %t176 = alloca i8, i64 %t166, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t176)
  %t178 = icmp sgt i32 1, %t157
  br i1 %t178, label %L614, label %L611, !prof !5  ; -> loop.exit / loop.init
L611:
  store i32 1, ptr %t177
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L612
L612:
  %t180 = load i32, ptr %t177
  %t181 = sub i32 %t180, 1
  %t182 = add i8 0, 32
  %t185 = zext i8 %t182 to i32
  %t186 = icmp sge i32 %t185, 0
  %t187 = icmp sle i32 %t185, 255
  %t188 = and i1 %t186, %t187
  br i1 %t188, label %L616, label %L615, !prof !1
L615:
  %t189 = ptrtoint ptr @__exc.constraint_error to i64
  %t190 = inttoptr i64 %t189 to ptr
  store ptr %t190, ptr @__current_exception  ; bound check
  %t191 = load ptr, ptr @__pending_detail
  store ptr %t191, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L616:
  %t192 = getelementptr i8, ptr %t176, i32 %t181
  store i8 %t182, ptr %t192
  br label %L613
L613:
  %t193 = icmp eq i32 %t180, %t157
  br i1 %t193, label %L614, label %L617  ; -> loop.exit / loop.inc
L617:
  %t194 = add nsw i32 %t180, 1
  store i32 %t194, ptr %t177
  br label %L612
L614:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t157, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t202 = icmp ne i32 1, 1
  br i1 %t202, label %L618, label %L619, !prof !0
L618:
  %t203 = ptrtoint ptr @__exc.constraint_error to i64
  %t204 = inttoptr i64 %t203 to ptr
  store ptr %t204, ptr @__current_exception  ; record component array default does not slide
  %t205 = load ptr, ptr @__pending_detail
  store ptr %t205, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L619:
  %t206 = load i64, ptr %t56
  %t207 = getelementptr i8, ptr %t88, i64 %t206  ; Text rt default
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.210 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.210
  %a1.last.addr.212 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.212
  %t214 = sext i32 %a1.first to i64
  %t215 = sext i32 %a1.last to i64
  %t216 = sub i64 %t215, %t214
  %t217 = add i64 %t216, 1
  %t218 = icmp sgt i64 %t214, %t215
  %t219 = select i1 %t218, i64 0, i64 %t217
  call void @llvm.memcpy.p0.p0.i64(ptr %t207, ptr %a.data, i64 %t219, i1 false)
  %t220 = add i32 0, 0
  %t223 = icmp sge i32 %t220, 0
  %t224 = icmp sle i32 %t220, 2147483647
  %t225 = and i1 %t223, %t224
  br i1 %t225, label %L621, label %L620, !prof !1
L620:
  %t226 = ptrtoint ptr @__exc.constraint_error to i64
  %t227 = inttoptr i64 %t226 to ptr
  store ptr %t227, ptr @__current_exception  ; bound check
  %t228 = load ptr, ptr @__pending_detail
  store ptr %t228, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L621:
  %t229 = load i64, ptr %t69
  %t230 = getelementptr i8, ptr %t88, i64 %t229  ; Text_Length rt default
  store i32 %t220, ptr %t230
  %t232 = load i64, ptr %t73
  %t233 = getelementptr i8, ptr %t88, i64 %t232  ; Parsed rt default
  store i8 0, ptr %t233
  %t234 = load i64, ptr %t48
  %t235 = getelementptr i8, ptr %t88, i64 %t234  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t235  ; access default = null
  %t237 = load i64, ptr %t44
  %t238 = getelementptr i8, ptr %t88, i64 %t237  ; placed field
  %t239 = load i32, ptr %t238  ; .Text_Capacity
  %t240 = icmp sgt i32 1, %t239
  br i1 %t240, label %L622, label %L623
L623:
  %t243 = icmp sge i32 1, 1
  %t244 = icmp sle i32 1, 2147483647
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L625, label %L624, !prof !1
L624:
  %t246 = ptrtoint ptr @__exc.constraint_error to i64
  %t247 = inttoptr i64 %t246 to ptr
  store ptr %t247, ptr @__current_exception  ; bound check
  %t248 = load ptr, ptr @__pending_detail
  store ptr %t248, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L625:
  %t251 = icmp sge i32 %t239, 1
  %t252 = icmp sle i32 %t239, 2147483647
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L627, label %L626, !prof !1
L626:
  %t254 = ptrtoint ptr @__exc.constraint_error to i64
  %t255 = inttoptr i64 %t254 to ptr
  store ptr %t255, ptr @__current_exception  ; bound check
  %t256 = load ptr, ptr @__pending_detail
  store ptr %t256, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L627:
  br label %L622
L622:
  invoke void @sparrow__json__document.initialize(ptr %fields_s13300)
          to label %L628 unwind label %L585
L628:
  store ptr %fields_s13300, ptr %t259
  store i32 1, ptr %t7
  ; [bookmark_api.adb:231:7]
  ; VAR Update : ptr
  %t260 = getelementptr i8, ptr %update_s13301, i64 0
  call void @llvm.memset.p0.i64(ptr %t260, i8 0, i64 13, i1 false)  ; cleared
  %t261 = getelementptr i8, ptr %update_s13301, i64 0
  %t263 = getelementptr i8, ptr %t261, i64 4  ; Handle default
  store i64 0, ptr %t263
  %t265 = getelementptr i8, ptr %t261, i64 12  ; Has_Row default
  store i8 0, ptr %t265
  invoke void @sparrow__sqlite__statement.initialize(ptr %update_s13301)
          to label %L629 unwind label %L585
L629:
  store i32 2, ptr %t7
  ; [bookmark_api.adb:233:7]
  ; CALL Parse_Json
  ; apply Parse_Json (procedure)
  invoke void @sparrow__http__requests__parse_json_s2794339464(ptr %request_s13296, ptr %fields_s13300, ptr @sparrow__json__default_options)
          to label %L630 unwind label %L585
L630:
  %t270 = load i64, ptr %t30
  %t271 = trunc i64 %t270 to i32
  %t272 = load i64, ptr %t40
  %t273 = getelementptr i8, ptr %fields_s13300, i64 %t272  ; placed field
  %t274 = load i32, ptr %t273  ; .Node_Capacity
  %t275 = icmp eq i32 %t274, %t271
  br i1 %t275, label %L632, label %L631, !prof !1
L631:
  %t276 = ptrtoint ptr @__exc.constraint_error to i64
  %t277 = inttoptr i64 %t276 to ptr
  store ptr %t277, ptr @__current_exception  ; discriminant check failed
  %t278 = load ptr, ptr @__pending_detail
  store ptr %t278, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L632:
  %t279 = load i64, ptr %t35
  %t280 = trunc i64 %t279 to i32
  %t281 = load i64, ptr %t44
  %t282 = getelementptr i8, ptr %fields_s13300, i64 %t281  ; placed field
  %t283 = load i32, ptr %t282  ; .Text_Capacity
  %t284 = icmp eq i32 %t283, %t280
  br i1 %t284, label %L634, label %L633, !prof !1
L633:
  %t285 = ptrtoint ptr @__exc.constraint_error to i64
  %t286 = inttoptr i64 %t285 to ptr
  store ptr %t286, ptr @__current_exception  ; discriminant check failed
  %t287 = load ptr, ptr @__pending_detail
  store ptr %t287, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L634:
  ; [bookmark_api.adb:234:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Authorized (function)
  %t290 = invoke i8 @bookmark_api__authorized_s4048297390(ptr %request_s13296, ptr %response_s13297)
          to label %L636 unwind label %L585
L636:
  %t292 = icmp ne i8 %t290, 0
  %t293 = xor i1 %t292, 1
  %t291 = zext i1 %t293 to i8
  %t294 = icmp ne i8 %t291, 0
  br label %Lorelse_check639
Lorelse_check639:
  br i1 %t294, label %Lorelse_done638, label %Lorelse_right637
Lorelse_right637:
  ; apply Acceptable (function)
  %t298 = invoke i8 @bookmark_api__acceptable_s2467062832(ptr %request_s13296, ptr %response_s13297, ptr %fields_s13300)
          to label %L640 unwind label %L585
L640:
  %t300 = icmp ne i8 %t298, 0
  %t301 = xor i1 %t300, 1
  %t299 = zext i1 %t301 to i8
  %t302 = icmp ne i8 %t299, 0
  br label %Lorelse_merge641
Lorelse_merge641:
  br label %Lorelse_done638
Lorelse_done638:
  %t303 = phi i1 [ true, %Lorelse_check639 ], [ %t302, %Lorelse_merge641 ]
  %t304 = zext i1 %t303 to i8
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L642, label %L643  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L642:
  ; [bookmark_api.adb:235:10]
  ; RETURN from Replace
  %t306 = call ptr @__ada_master_current()
  store ptr %t306, ptr %t307
  br label %L644
L646:
  %t308 = load ptr, ptr %t307
  call void @__ada_master_unwind(ptr %t308)
  br label %L645
L644:
  br label %L648
L648:
  %t309 = load i32, ptr %t7
  switch i32 %t309, label %L649 [ i32 1, label %L650 i32 2, label %L651 ]
L651:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %update_s13301)
          to label %L652 unwind label %L647
L652:
  br label %L648
L650:
  store i32 0, ptr %t7
  %t312 = load ptr, ptr %t259
  %t313 = icmp ne ptr %t312, null
  br i1 %t313, label %L653, label %L648
L653:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t312)
          to label %L654 unwind label %L647
L654:
  br label %L648
L647:
  %t314 = landingpad { ptr, i32 }
          cleanup
  br label %L646
L645:
  store i8 1, ptr @__finalize_failed
  br label %L648
L649:
  %t315 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t316 = icmp ne i8 %t315, 0
  br i1 %t316, label %L655, label %L656, !prof !0
L655:
  %t317 = ptrtoint ptr @__exc.program_error to i64
  %t318 = inttoptr i64 %t317 to ptr
  store ptr %t318, ptr @__current_exception  ; a Finalize propagated an exception
  %t319 = load ptr, ptr @__pending_detail
  store ptr %t319, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L656:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L643:
  br label %L635
  ; -- END IF
L635:
  ; [bookmark_api.adb:237:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t321 = load ptr, ptr %db__renamed_addr_s13298  ; renamed address
  %t323 = getelementptr [77 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.324 = insertvalue {ptr, ptr} undef, ptr %t323, 0
  %fat.325 = insertvalue {ptr, ptr} %fat.data.324, ptr @.bnd48, 1
  %t326 = load {ptr, ptr}, ptr @bookmark_api__columns
  %a.bounds.327 = extractvalue {ptr, ptr} %fat.325, 1
  %a1.first.addr.328 = getelementptr inbounds i32, ptr %a.bounds.327, i32 0
  %a1.first.329 = load i32, ptr %a1.first.addr.328
  %a1.last.addr.330 = getelementptr inbounds i32, ptr %a.bounds.327, i32 1
  %a1.last.331 = load i32, ptr %a1.last.addr.330
  %a.data.332 = extractvalue {ptr, ptr} %fat.325, 0
  %a.bounds.333 = extractvalue {ptr, ptr} %t326, 1
  %a1.first.addr.334 = getelementptr inbounds i32, ptr %a.bounds.333, i32 0
  %a1.first.335 = load i32, ptr %a1.first.addr.334
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.333, i32 1
  %a1.last.337 = load i32, ptr %a1.last.addr.336
  %a.data.338 = extractvalue {ptr, ptr} %t326, 0
  %t339 = sext i32 %a1.first.329 to i64
  %t340 = sext i32 %a1.last.331 to i64
  %t341 = sub i64 %t340, %t339
  %t342 = add i64 %t341, 1
  %t343 = icmp sgt i64 %t339, %t340
  %t344 = select i1 %t343, i64 0, i64 %t342
  %t345 = sext i32 %a1.first.335 to i64
  %t346 = sext i32 %a1.last.337 to i64
  %t347 = sub i64 %t346, %t345
  %t348 = add i64 %t347, 1
  %t349 = icmp sgt i64 %t345, %t346
  %t350 = select i1 %t349, i64 0, i64 %t348
  %t351 = add i64 %t344, %t350
  %t352 = icmp eq i64 %t344, 0
  %t353 = select i1 %t352, i32 %a1.first.335, i32 %a1.first.329  ; result low (null-left → right's low)
  %t354 = sext i32 %t353 to i64
  %t355 = add i64 %t354, %t351
  %t356 = sub i64 %t355, 1  ; low + total_len - 1
  %t357 = sext i32 %a1.last.337 to i64
  %t358 = select i1 %t352, i64 %t357, i64 %t356  ; result high (null-left → right's high)
  %t359 = icmp ne i64 %t351, 0
  %t361 = sext i32 2147483647 to i64
  %t362 = icmp sgt i64 %t358, %t361
  %t363 = and i1 %t362, %t359  ; upper-bound check (non-null result)
  br i1 %t363, label %L657, label %L658, !prof !0
L657:
  %t364 = ptrtoint ptr @__exc.constraint_error to i64
  %t365 = inttoptr i64 %t364 to ptr
  store ptr %t365, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t366 = load ptr, ptr @__pending_detail
  store ptr %t366, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L658:
  %a.block.bytes = add i64 %t351, 8  ; bounds and elements together
  %a.bounds.368 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L659 unwind label %L585
L659:
  %a.data.369 = getelementptr i8, ptr %a.bounds.368, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.369, ptr %a.data.332, i64 %t344, i1 false)
  %t370 = getelementptr i8, ptr %a.data.369, i64 %t344
  call void @llvm.memcpy.p0.p0.i64(ptr %t370, ptr %a.data.338, i64 %t350, i1 false)
  %t371 = trunc i64 %t358 to i32
  %a1.first.addr.372 = getelementptr inbounds i32, ptr %a.bounds.368, i32 0
  store i32 %t353, ptr %a1.first.addr.372
  %a1.last.addr.373 = getelementptr inbounds i32, ptr %a.bounds.368, i32 1
  store i32 %t371, ptr %a1.last.addr.373
  %fat.data.374 = insertvalue {ptr, ptr} undef, ptr %a.data.369, 0
  %fat.375 = insertvalue {ptr, ptr} %fat.data.374, ptr %a.bounds.368, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t321, ptr %update_s13301, {ptr, ptr} %fat.375)
          to label %L660 unwind label %L585
L660:
  ; [bookmark_api.adb:239:7]
  ; CALL Bind_Fields
  ; apply Bind_Fields (procedure)
  invoke void @bookmark_api__bind_fields_s4104836219(ptr %update_s13301, ptr %fields_s13300)
          to label %L661 unwind label %L585
L661:
  ; [bookmark_api.adb:240:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t379 = add i32 0, 4
  %t382 = icmp sge i32 %t379, 1
  %t383 = icmp sle i32 %t379, 2147483647
  %t384 = and i1 %t382, %t383
  br i1 %t384, label %L663, label %L662, !prof !1
L662:
  %t385 = ptrtoint ptr @__exc.constraint_error to i64
  %t386 = inttoptr i64 %t385 to ptr
  store ptr %t386, ptr @__current_exception  ; bound check
  %t387 = load ptr, ptr @__pending_detail
  store ptr %t387, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L584
L663:
  ; apply Integer_Parameter (function)
  %t389 = getelementptr [2 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.390 = insertvalue {ptr, ptr} undef, ptr %t389, 0
  %fat.391 = insertvalue {ptr, ptr} %fat.data.390, ptr @.bnd49, 1
  %t392 = add i32 0, 0
  %t393 = sext i32 %t392 to i64
  %t394 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s13296, {ptr, ptr} %fat.391, i64 %t393)
          to label %L664 unwind label %L585
L664:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %update_s13301, i32 %t379, i64 %t394)
          to label %L665 unwind label %L585
L665:
  ; [bookmark_api.adb:241:7]
  ; CALL Send_Bookmark
  ; apply Send_Bookmark (procedure)
  invoke void @bookmark_api__send_bookmark_s4028073222(ptr %response_s13297, ptr %update_s13301, i16 200)
          to label %L666 unwind label %L585
L666:
  br label %L667
L585:
  %t398 = landingpad { ptr, i32 }
          cleanup
  br label %L584
L583:
  %t399 = call i64 @__ada_current_exception()
  %t400 = load ptr, ptr @__reported_detail
  %t401 = call ptr @__ada_master_current()
  store ptr %t401, ptr %t402
  br label %L668
L670:
  %t403 = load ptr, ptr %t402
  call void @__ada_master_unwind(ptr %t403)
  br label %L669
L668:
  br label %L672
L672:
  %t404 = load i32, ptr %t7
  switch i32 %t404, label %L673 [ i32 1, label %L674 i32 2, label %L675 ]
L675:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %update_s13301)
          to label %L676 unwind label %L671
L676:
  br label %L672
L674:
  store i32 0, ptr %t7
  %t407 = load ptr, ptr %t259
  %t408 = icmp ne ptr %t407, null
  br i1 %t408, label %L677, label %L672
L677:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t407)
          to label %L678 unwind label %L671
L678:
  br label %L672
L671:
  %t409 = landingpad { ptr, i32 }
          cleanup
  br label %L670
L669:
  store i8 1, ptr @__finalize_failed
  br label %L672
L673:
  %t410 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t411 = icmp ne i8 %t410, 0
  br i1 %t411, label %L679, label %L680, !prof !0
L679:
  br label %L681
L681:
  %t412 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t412)  ; a Finalize propagated an exception
  unreachable
L680:
  store ptr %t400, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t399)  ; propagates after finalization
  unreachable
L667:
  %t413 = call ptr @__ada_master_current()
  store ptr %t413, ptr %t414
  br label %L682
L684:
  %t415 = load ptr, ptr %t414
  call void @__ada_master_unwind(ptr %t415)
  br label %L683
L682:
  br label %L686
L686:
  %t416 = load i32, ptr %t7
  switch i32 %t416, label %L687 [ i32 1, label %L688 i32 2, label %L689 ]
L689:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %update_s13301)
          to label %L690 unwind label %L685
L690:
  br label %L686
L688:
  store i32 0, ptr %t7
  %t419 = load ptr, ptr %t259
  %t420 = icmp ne ptr %t419, null
  br i1 %t420, label %L691, label %L686
L691:
  store ptr null, ptr %t259
  invoke void @sparrow__json__document.finalize(ptr %t419)
          to label %L692 unwind label %L685
L692:
  br label %L686
L685:
  %t421 = landingpad { ptr, i32 }
          cleanup
  br label %L684
L683:
  store i8 1, ptr @__finalize_failed
  br label %L686
L687:
  %t422 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t423 = icmp ne i8 %t422, 0
  br i1 %t423, label %L693, label %L694, !prof !0
L693:
  br label %L681  ; a Finalize propagated an exception
L694:
  %ss.mark.held.424 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.424)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [bookmark_api.adb:244:4]
; ============================================================
define void @bookmark_api__remove_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13304 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %delete_s13306 = alloca [13 x i8], align 8  ; record type
  %t42 = alloca ptr
  %t95 = alloca ptr
  %t105 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L696, label %L695, !prof !1  ; stack extent probe
L695:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L696
L696:
  %request_s13302 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s13303 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L697
L699:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L698
L697:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13302, i32 %t16, ptr %t13)
          to label %L701 unwind label %L700
L701:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L702, label %L703, !prof !0
L702:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L699
L703:
  store ptr %t22, ptr %db__renamed_addr_s13304
  ; [bookmark_api.adb:246:7]
  ; VAR Delete : ptr
  %t27 = getelementptr i8, ptr %delete_s13306, i64 0
  call void @llvm.memset.p0.i64(ptr %t27, i8 0, i64 13, i1 false)  ; cleared
  %t28 = getelementptr i8, ptr %delete_s13306, i64 0
  %t30 = getelementptr i8, ptr %t28, i64 4  ; Handle default
  store i64 0, ptr %t30
  %t32 = getelementptr i8, ptr %t28, i64 12  ; Has_Row default
  store i8 0, ptr %t32
  invoke void @sparrow__sqlite__statement.initialize(ptr %delete_s13306)
          to label %L704 unwind label %L700
L704:
  store i32 1, ptr %t7
  ; [bookmark_api.adb:248:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Authorized (function)
  %t36 = invoke i8 @bookmark_api__authorized_s4048297390(ptr %request_s13302, ptr %response_s13303)
          to label %L706 unwind label %L700
L706:
  %t38 = icmp ne i8 %t36, 0
  %t39 = xor i1 %t38, 1
  %t37 = zext i1 %t39 to i8
  %t40 = icmp ne i8 %t37, 0
  br i1 %t40, label %L707, label %L708  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L707:
  ; [bookmark_api.adb:249:10]
  ; RETURN from Remove
  %t41 = call ptr @__ada_master_current()
  store ptr %t41, ptr %t42
  br label %L709
L711:
  %t43 = load ptr, ptr %t42
  call void @__ada_master_unwind(ptr %t43)
  br label %L710
L709:
  br label %L713
L713:
  %t44 = load i32, ptr %t7
  switch i32 %t44, label %L714 [ i32 1, label %L715 ]
L715:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %delete_s13306)
          to label %L716 unwind label %L712
L716:
  br label %L713
L712:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L711
L710:
  store i8 1, ptr @__finalize_failed
  br label %L713
L714:
  %t48 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t49 = icmp ne i8 %t48, 0
  br i1 %t49, label %L717, label %L718, !prof !0
L717:
  %t50 = ptrtoint ptr @__exc.program_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; a Finalize propagated an exception
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L699
L718:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L708:
  br label %L705
  ; -- END IF
L705:
  ; [bookmark_api.adb:251:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t54 = load ptr, ptr %db__renamed_addr_s13304  ; renamed address
  %t56 = getelementptr [35 x i8], ptr @.str49, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd50, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t54, ptr %delete_s13306, {ptr, ptr} %fat)
          to label %L719 unwind label %L700
L719:
  ; [bookmark_api.adb:252:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t60 = add i32 0, 1
  %t63 = icmp sge i32 %t60, 1
  %t64 = icmp sle i32 %t60, 2147483647
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L721, label %L720, !prof !1
L720:
  %t66 = ptrtoint ptr @__exc.constraint_error to i64
  %t67 = inttoptr i64 %t66 to ptr
  store ptr %t67, ptr @__current_exception  ; bound check
  %t68 = load ptr, ptr @__pending_detail
  store ptr %t68, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L699
L721:
  ; apply Integer_Parameter (function)
  %t70 = getelementptr [2 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd51, 1
  %t73 = add i32 0, 0
  %t74 = sext i32 %t73 to i64
  %t75 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s13302, {ptr, ptr} %fat.72, i64 %t74)
          to label %L722 unwind label %L700
L722:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %delete_s13306, i32 %t60, i64 %t75)
          to label %L723 unwind label %L700
L723:
  ; [bookmark_api.adb:253:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %delete_s13306)
          to label %L724 unwind label %L700
L724:
  ; [bookmark_api.adb:254:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Changes (function)
  %t77 = load ptr, ptr %db__renamed_addr_s13304  ; renamed address
  %t78 = invoke i32 @sparrow__sqlite__changes_s2875188582(ptr %t77)
          to label %L726 unwind label %L700
L726:
  %t79 = add i32 0, 0
  %t80 = icmp eq i32 %t78, %t79
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br i1 %t82, label %L727, label %L728  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L727:
  ; [bookmark_api.adb:255:10]
  ; CALL Send_Error
  ; apply Send_Error (procedure)
  %t85 = getelementptr [16 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t85, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr @.bnd52, 1
  invoke void @bookmark_api__send_error_s3479104604(ptr %response_s13303, i16 404, {ptr, ptr} %fat.87)
          to label %L729 unwind label %L700
L729:
  br label %L725
L728:
  ; -- ELSE branch
  ; [bookmark_api.adb:257:10]
  ; ASSIGN .Status :=
  %t89 = getelementptr i8, ptr %response_s13303, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 204, ptr %t89  ; assignment
  br label %L725
  ; -- END IF
L725:
  br label %L730
L700:
  %t91 = landingpad { ptr, i32 }
          cleanup
  br label %L699
L698:
  %t92 = call i64 @__ada_current_exception()
  %t93 = load ptr, ptr @__reported_detail
  %t94 = call ptr @__ada_master_current()
  store ptr %t94, ptr %t95
  br label %L731
L733:
  %t96 = load ptr, ptr %t95
  call void @__ada_master_unwind(ptr %t96)
  br label %L732
L731:
  br label %L735
L735:
  %t97 = load i32, ptr %t7
  switch i32 %t97, label %L736 [ i32 1, label %L737 ]
L737:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %delete_s13306)
          to label %L738 unwind label %L734
L738:
  br label %L735
L734:
  %t100 = landingpad { ptr, i32 }
          cleanup
  br label %L733
L732:
  store i8 1, ptr @__finalize_failed
  br label %L735
L736:
  %t101 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t102 = icmp ne i8 %t101, 0
  br i1 %t102, label %L739, label %L740, !prof !0
L739:
  br label %L741
L741:
  %t103 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t103)  ; a Finalize propagated an exception
  unreachable
L740:
  store ptr %t93, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t92)  ; propagates after finalization
  unreachable
L730:
  %t104 = call ptr @__ada_master_current()
  store ptr %t104, ptr %t105
  br label %L742
L744:
  %t106 = load ptr, ptr %t105
  call void @__ada_master_unwind(ptr %t106)
  br label %L743
L742:
  br label %L746
L746:
  %t107 = load i32, ptr %t7
  switch i32 %t107, label %L747 [ i32 1, label %L748 ]
L748:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %delete_s13306)
          to label %L749 unwind label %L745
L749:
  br label %L746
L745:
  %t110 = landingpad { ptr, i32 }
          cleanup
  br label %L744
L743:
  store i8 1, ptr @__finalize_failed
  br label %L746
L747:
  %t111 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t112 = icmp ne i8 %t111, 0
  br i1 %t112, label %L750, label %L751, !prof !0
L750:
  br label %L741  ; a Finalize propagated an exception
L751:
  %ss.mark.held.113 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.113)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Database_Ready
  ; [bookmark_api.adb:261:4]
; ============================================================
define i8 @bookmark_api__database_ready_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %db__renamed_addr_s13308 = alloca ptr  ; renamed address slot
  %t13 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %query_s13310 = alloca [13 x i8], align 8  ; record type
  %t42 = alloca ptr
  %t58 = alloca ptr
  %t68 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L753, label %L752, !prof !1  ; stack extent probe
L752:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L753
L753:
  %request_s13307 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L754
L756:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L755
L754:
  ; apply Worker_Database (function)
  %t12 = add i32 1, 0  ; static level of the master in hand
  store i32 %t12, ptr %t13
  %t14 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t14  ; nothing handed over yet
  %t15 = add i32 1, 0  ; static level of the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = invoke ptr @bookmark_api__worker_database_s3808319592(ptr %request_s13307, i32 %t16, ptr %t13)
          to label %L758 unwind label %L757
L758:
  %t18 = load i32, ptr %t13  ; the level of the value it returned
  %t19 = getelementptr i8, ptr %t13, i64 8  ; the coextensions a result hands over
  %t20 = load i64, ptr %t19  ; the coextensions it handed over
  %t21 = getelementptr i8, ptr %t17, i64 0  ; field
  %t22 = load ptr, ptr %t21  ; .Element
  %t23 = icmp eq ptr %t22, null
  br i1 %t23, label %L759, label %L760, !prof !0
L759:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  %t25 = inttoptr i64 %t24 to ptr
  store ptr %t25, ptr @__current_exception  ; access check (null dereference)
  %t26 = load ptr, ptr @__pending_detail
  store ptr %t26, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L756
L760:
  store ptr %t22, ptr %db__renamed_addr_s13308
  ; [bookmark_api.adb:263:7]
  ; VAR Query : ptr
  %t27 = getelementptr i8, ptr %query_s13310, i64 0
  call void @llvm.memset.p0.i64(ptr %t27, i8 0, i64 13, i1 false)  ; cleared
  %t28 = getelementptr i8, ptr %query_s13310, i64 0
  %t30 = getelementptr i8, ptr %t28, i64 4  ; Handle default
  store i64 0, ptr %t30
  %t32 = getelementptr i8, ptr %t28, i64 12  ; Has_Row default
  store i8 0, ptr %t32
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s13310)
          to label %L761 unwind label %L757
L761:
  store i32 1, ptr %t7
  ; [bookmark_api.adb:265:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t34 = load ptr, ptr %db__renamed_addr_s13308  ; renamed address
  %t36 = getelementptr [8 x i8], ptr @.str52, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd53, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t34, ptr %query_s13310, {ptr, ptr} %fat)
          to label %L762 unwind label %L757
L762:
  ; [bookmark_api.adb:266:7]
  ; RETURN from Database_Ready
  ; apply Next_Row (function)
  %t40 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s13310)
          to label %L763 unwind label %L757
L763:
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t41 = call ptr @__ada_master_current()
  store ptr %t41, ptr %t42
  br label %L764
L766:
  %t43 = load ptr, ptr %t42
  call void @__ada_master_unwind(ptr %t43)
  br label %L765
L764:
  br label %L768
L768:
  %t44 = load i32, ptr %t7
  switch i32 %t44, label %L769 [ i32 1, label %L770 ]
L770:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13310)
          to label %L771 unwind label %L767
L771:
  br label %L768
L767:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L766
L765:
  store i8 1, ptr @__finalize_failed
  br label %L768
L769:
  %t48 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t49 = icmp ne i8 %t48, 0
  br i1 %t49, label %L772, label %L773, !prof !0
L772:
  %t50 = ptrtoint ptr @__exc.program_error to i64
  %t51 = inttoptr i64 %t50 to ptr
  store ptr %t51, ptr @__current_exception  ; a Finalize propagated an exception
  %t52 = load ptr, ptr @__pending_detail
  store ptr %t52, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L756
L773:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t40
L757:
  %t54 = landingpad { ptr, i32 }
          cleanup
  br label %L756
L755:
  %t55 = call i64 @__ada_current_exception()
  %t56 = load ptr, ptr @__reported_detail
  %t57 = call ptr @__ada_master_current()
  store ptr %t57, ptr %t58
  br label %L775
L777:
  %t59 = load ptr, ptr %t58
  call void @__ada_master_unwind(ptr %t59)
  br label %L776
L775:
  br label %L779
L779:
  %t60 = load i32, ptr %t7
  switch i32 %t60, label %L780 [ i32 1, label %L781 ]
L781:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13310)
          to label %L782 unwind label %L778
L782:
  br label %L779
L778:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L777
L776:
  store i8 1, ptr @__finalize_failed
  br label %L779
L780:
  %t64 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L783, label %L784, !prof !0
L783:
  br label %L785
L785:
  %t66 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t66)  ; a Finalize propagated an exception
  unreachable
L784:
  store ptr %t56, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t55)  ; propagates after finalization
  unreachable
L774:
  %t67 = call ptr @__ada_master_current()
  store ptr %t67, ptr %t68
  br label %L786
L788:
  %t69 = load ptr, ptr %t68
  call void @__ada_master_unwind(ptr %t69)
  br label %L787
L786:
  br label %L790
L790:
  %t70 = load i32, ptr %t7
  switch i32 %t70, label %L791 [ i32 1, label %L792 ]
L792:
  store i32 0, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s13310)
          to label %L793 unwind label %L789
L793:
  br label %L790
L789:
  %t73 = landingpad { ptr, i32 }
          cleanup
  br label %L788
L787:
  store i8 1, ptr @__finalize_failed
  br label %L790
L791:
  %t74 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L794, label %L795, !prof !0
L794:
  br label %L785  ; a Finalize propagated an exception
L795:
  %ss.mark.held.76 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.76)  ; secondary stack master left
  br label %L785  ; missing return
}


; Package body elaboration
define void @bookmark_api___elab() {
entry:
  %t17 = alloca [144 x i8]  ; array aggregate
  %t25 = alloca [20 x i8]  ; array aggregate (composite elems)
  %t167 = alloca i160, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t262 = alloca [282 x i8]  ; array aggregate (composite elems)
  %a.bounds.slot.323 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L797, label %L796, !prof !1  ; stack extent probe
L796:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L797
L797:
  ; elaborate Signing_Key
  %t5 = getelementptr i8, ptr @bookmark_api__signing_key, i64 0
  %t6 = getelementptr i8, ptr %t5, i64 0  ; Mac
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Algorithm default
  store i8 0, ptr %t8
  %t9 = add i32 0, 0
  %t12 = icmp sge i32 %t9, 0
  %t13 = icmp sle i32 %t9, 144
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L799, label %L798, !prof !1
L798:
  br label %L800
L800:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L799:
  %t16 = getelementptr i8, ptr %t6, i64 1  ; Length default
  store i32 %t9, ptr %t16
  call void @llvm.memset.p0.i64(ptr %t17, i8 0, i64 144, i1 false)  ; aggregate components 0 .. 143
  %t20 = icmp ne i32 1, 1
  br i1 %t20, label %L801, label %L802, !prof !0
L801:
  br label %L800  ; record component array default does not slide
L802:
  %t21 = getelementptr i8, ptr %t6, i64 5  ; Secret default
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr %t17, i64 144, i1 false)  ; Secret default memcpy
  ; elaborate Steps
  %t24 = getelementptr i8, ptr @bookmark_api__steps.data, i64 0
  ; apply Step (function)
  %t26 = add i32 0, 1
  %t29 = icmp sge i32 %t26, 1
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L804, label %L803, !prof !1
L803:
  br label %L800  ; bound check
L804:
  %t32 = getelementptr [38 x i8], ptr @.str53, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd54, 1
  %t35 = getelementptr [30 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd55, 1
  %t38 = getelementptr [24 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd56, 1
  %t41 = getelementptr [24 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd57, 1
  %t44 = getelementptr [35 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd58, 1
  %t47 = getelementptr [27 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr @.bnd59, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %fat.37, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %a.data.61 = extractvalue {ptr, ptr} %fat.37, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %fat.40, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %a.data.67 = extractvalue {ptr, ptr} %fat.40, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %fat.43, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %a.data.73 = extractvalue {ptr, ptr} %fat.43, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %fat.46, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %a.data.79 = extractvalue {ptr, ptr} %fat.46, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %fat.49, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %a.data.85 = extractvalue {ptr, ptr} %fat.49, 0
  %t86 = sext i32 %a1.first to i64
  %t87 = sext i32 %a1.last to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = sext i32 %a1.first.58 to i64
  %t93 = sext i32 %a1.last.60 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = add i64 %t91, %t97
  %t99 = sext i32 %a1.first.64 to i64
  %t100 = sext i32 %a1.last.66 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = add i64 %t98, %t104
  %t106 = sext i32 %a1.first.70 to i64
  %t107 = sext i32 %a1.last.72 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = add i64 %t105, %t111
  %t113 = sext i32 %a1.first.76 to i64
  %t114 = sext i32 %a1.last.78 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = add i64 %t112, %t118
  %t120 = sext i32 %a1.first.82 to i64
  %t121 = sext i32 %a1.last.84 to i64
  %t122 = sub i64 %t121, %t120
  %t123 = add i64 %t122, 1
  %t124 = icmp sgt i64 %t120, %t121
  %t125 = select i1 %t124, i64 0, i64 %t123
  %t126 = add i64 %t119, %t125
  %t127 = icmp eq i64 %t91, 0
  %t128 = select i1 %t127, i32 %a1.first.58, i32 %a1.first  ; result low (null-left → right's low)
  %t129 = icmp eq i64 %t98, 0
  %t130 = select i1 %t129, i32 %a1.first.64, i32 %t128  ; result low (null-left → right's low)
  %t131 = icmp eq i64 %t105, 0
  %t132 = select i1 %t131, i32 %a1.first.70, i32 %t130  ; result low (null-left → right's low)
  %t133 = icmp eq i64 %t112, 0
  %t134 = select i1 %t133, i32 %a1.first.76, i32 %t132  ; result low (null-left → right's low)
  %t135 = icmp eq i64 %t119, 0
  %t136 = select i1 %t135, i32 %a1.first.82, i32 %t134  ; result low (null-left → right's low)
  %t137 = sext i32 %t136 to i64
  %t138 = add i64 %t137, %t126
  %t139 = sub i64 %t138, 1  ; low + total_len - 1
  %t140 = sext i32 %a1.last.84 to i64
  %t141 = select i1 %t135, i64 %t140, i64 %t139  ; result high (null-left → right's high)
  %t142 = icmp ne i64 %t126, 0
  %t144 = sext i32 2147483647 to i64
  %t145 = icmp sgt i64 %t141, %t144
  %t146 = and i1 %t145, %t142  ; upper-bound check (non-null result)
  br i1 %t146, label %L805, label %L806, !prof !0
L805:
  br label %L800  ; catenation result upper bound exceeds index subtype
L806:
  %a.block.bytes = add i64 %t126, 8  ; bounds and elements together
  %a.bounds.148 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.149 = getelementptr i8, ptr %a.bounds.148, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.149, ptr %a.data, i64 %t91, i1 false)
  %t150 = getelementptr i8, ptr %a.data.149, i64 %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t150, ptr %a.data.61, i64 %t97, i1 false)
  %t151 = add i64 %t91, %t97  ; past operand 2
  %t152 = getelementptr i8, ptr %a.data.149, i64 %t151
  call void @llvm.memcpy.p0.p0.i64(ptr %t152, ptr %a.data.67, i64 %t104, i1 false)
  %t153 = add i64 %t151, %t104  ; past operand 3
  %t154 = getelementptr i8, ptr %a.data.149, i64 %t153
  call void @llvm.memcpy.p0.p0.i64(ptr %t154, ptr %a.data.73, i64 %t111, i1 false)
  %t155 = add i64 %t153, %t111  ; past operand 4
  %t156 = getelementptr i8, ptr %a.data.149, i64 %t155
  call void @llvm.memcpy.p0.p0.i64(ptr %t156, ptr %a.data.79, i64 %t118, i1 false)
  %t157 = add i64 %t155, %t118  ; past operand 5
  %t158 = getelementptr i8, ptr %a.data.149, i64 %t157
  call void @llvm.memcpy.p0.p0.i64(ptr %t158, ptr %a.data.85, i64 %t125, i1 false)
  %t159 = trunc i64 %t141 to i32
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  store i32 %t136, ptr %a1.first.addr.160
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  store i32 %t159, ptr %a1.last.addr.161
  %fat.data.162 = insertvalue {ptr, ptr} undef, ptr %a.data.149, 0
  %fat.163 = insertvalue {ptr, ptr} %fat.data.162, ptr %a.bounds.148, 1
  %t164 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t164, label %L808, label %L807, !prof !1
L807:
  br label %L809
L809:
  %t165 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t165)  ; subprogram body not yet elaborated
  unreachable
L808:
  %t166 = call i160 @sparrow__migrations__step_s3322750333(i32 %t26, {ptr, ptr} %fat.163)
  store i160 %t166, ptr %t167, align 8
  %t168 = getelementptr i8, ptr %t25, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t168, ptr %t167, i64 20, i1 false)
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.172
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.173
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr %a.bounds.slot, 1
  %a.data.176 = extractvalue {ptr, ptr} %fat.175, 0
  %a.bounds.177 = extractvalue {ptr, ptr} %fat.175, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = sext i32 %a1.first.179 to i64
  %t183 = sext i32 %a1.last.181 to i64
  %t184 = sub i64 %t183, %t182
  %t185 = add i64 %t184, 1
  %t186 = icmp sgt i64 %t182, %t183
  %t187 = select i1 %t186, i64 0, i64 %t185
  %t188 = icmp slt i64 %t187, 0
  %t189 = select i1 %t188, i64 0, i64 %t187
  %t190 = mul i64 %t189, 20  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t24, ptr %a.data.176, i64 %t190, i1 false)
  %t191 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t191, label %L811, label %L810, !prof !1
L810:
  br label %L809  ; subprogram body not yet elaborated
L811:
  ; apply Environment (function)
  %t192 = getelementptr [8 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.193 = insertvalue {ptr, ptr} undef, ptr %t192, 0
  %fat.194 = insertvalue {ptr, ptr} %fat.data.193, ptr @.bnd60, 1
  %t195 = getelementptr [12 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %t195, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr @.bnd61, 1
  %t198 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t198, label %L813, label %L812, !prof !1
L812:
  br label %L809  ; subprogram body not yet elaborated
L813:
  %t199 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.194, {ptr, ptr} %fat.197)
  %a.data.200 = extractvalue {ptr, ptr} %t199, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = sext i32 %a1.first.203 to i64
  %t207 = sext i32 %a1.last.205 to i64
  %t208 = sub i64 %t207, %t206
  %t209 = add i64 %t208, 1
  %t210 = icmp sgt i64 %t206, %t207
  %t211 = select i1 %t210, i64 0, i64 %t209
  %t212 = mul i64 %t211, 1
  %a.block.bytes.213 = add i64 %t212, 8  ; bounds and elements together
  %a.bounds.214 = call ptr @malloc (i64 %a.block.bytes.213)
  %a.data.215 = getelementptr i8, ptr %a.bounds.214, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.214, ptr %a.bounds.201, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.215, ptr %a.data.200, i64 %t212, i1 false)
  %fat.data.216 = insertvalue {ptr, ptr} undef, ptr %a.data.215, 0
  %fat.217 = insertvalue {ptr, ptr} %fat.data.216, ptr %a.bounds.214, 1
  store {ptr, ptr} %fat.217, ptr @bookmark_api__databases__path_s13218
  %t218 = load {ptr, ptr}, ptr @bookmark_api__steps
  %a.data.219 = extractvalue {ptr, ptr} %t218, 0
  %a.bounds.220 = extractvalue {ptr, ptr} %t218, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = sext i32 %a1.first.222 to i64
  %t226 = sext i32 %a1.last.224 to i64
  %t227 = sub i64 %t226, %t225
  %t228 = add i64 %t227, 1
  %t229 = icmp sgt i64 %t225, %t226
  %t230 = select i1 %t229, i64 0, i64 %t228
  %t231 = mul i64 %t230, 20
  %a.block.bytes.232 = add i64 %t231, 8  ; bounds and elements together
  %a.bounds.233 = call ptr @malloc (i64 %a.block.bytes.232)
  %a.data.234 = getelementptr i8, ptr %a.bounds.233, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.233, ptr %a.bounds.220, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.234, ptr %a.data.219, i64 %t231, i1 false)
  %fat.data.235 = insertvalue {ptr, ptr} undef, ptr %a.data.234, 0
  %fat.236 = insertvalue {ptr, ptr} %fat.data.235, ptr %a.bounds.233, 1
  store {ptr, ptr} %fat.236, ptr @bookmark_api__databases__steps_s13221
  %t237 = getelementptr i8, ptr @bookmark_api__databases__settings_s13219, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t237, ptr @sparrow__sqlite__default_options, i64 11, i1 false)
  %t240 = getelementptr [0 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.241 = insertvalue {ptr, ptr} undef, ptr %t240, 0
  %fat.242 = insertvalue {ptr, ptr} %fat.data.241, ptr @.bnd62, 1
  %a.data.243 = extractvalue {ptr, ptr} %fat.242, 0
  %a.bounds.244 = extractvalue {ptr, ptr} %fat.242, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %t249 = sext i32 %a1.first.246 to i64
  %t250 = sext i32 %a1.last.248 to i64
  %t251 = sub i64 %t250, %t249
  %t252 = add i64 %t251, 1
  %t253 = icmp sgt i64 %t249, %t250
  %t254 = select i1 %t253, i64 0, i64 %t252
  %t255 = mul i64 %t254, 1
  %a.block.bytes.256 = add i64 %t255, 8  ; bounds and elements together
  %a.bounds.257 = call ptr @malloc (i64 %a.block.bytes.256)
  %a.data.258 = getelementptr i8, ptr %a.bounds.257, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.257, ptr %a.bounds.244, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.258, ptr %a.data.243, i64 %t255, i1 false)
  %fat.data.259 = insertvalue {ptr, ptr} undef, ptr %a.data.258, 0
  %fat.260 = insertvalue {ptr, ptr} %fat.data.259, ptr %a.bounds.257, 1
  store {ptr, ptr} %fat.260, ptr @bookmark_api__databases__schema_s13220
  call void @bookmark_api__databases___elab()  ; nested package body
  store i1 true, ptr @bookmark_api__set_secret_s2428157781.elab  ; Set_Secret body elaborated
  store i1 true, ptr @bookmark_api__demo_token_s2392387959.elab  ; Demo_Token body elaborated
  store i1 true, ptr @bookmark_api__open_connection_s2335419486.elab  ; Open_Connection body elaborated
  store i1 true, ptr @bookmark_api__close_connection_s2335419486.elab  ; Close_Connection body elaborated
  ; elaborate Bookmark_Rules
  %t261 = getelementptr i8, ptr @bookmark_api__bookmark_rules.data, i64 0
  ; apply Required (function)
  %t263 = getelementptr [3 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %t263, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd63, 1
  %t267 = add i32 0, 1
  %t270 = icmp sge i32 %t267, 0
  %t271 = icmp sle i32 %t267, 2147483647
  %t272 = and i1 %t270, %t271
  br i1 %t272, label %L815, label %L814, !prof !1
L814:
  br label %L800  ; bound check
L815:
  %t273 = add i32 0, 2048
  %t276 = icmp sge i32 %t273, 0
  %t277 = icmp sle i32 %t273, 2147483647
  %t278 = and i1 %t276, %t277
  br i1 %t278, label %L817, label %L816, !prof !1
L816:
  br label %L800  ; bound check
L817:
  %t279 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t279, label %L819, label %L818, !prof !1
L818:
  br label %L809  ; subprogram body not yet elaborated
L819:
  %t280 = add i64 0, -9223372036854775808  ; First'FIRST
  %t281 = add i64 0, 9223372036854775807  ; Last'LAST
  %t282 = call ptr @sparrow__json__required_s2395580118({ptr, ptr} %fat.265, i8 0, i32 %t267, i32 %t273, i64 %t280, i64 %t281)
  %t283 = getelementptr i8, ptr %t262, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t283, ptr %t282, i64 94, i1 false)
  ; apply Required (function)
  %t284 = getelementptr [5 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %t284, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr @.bnd64, 1
  %t288 = add i32 0, 1
  %t291 = icmp sge i32 %t288, 0
  %t292 = icmp sle i32 %t288, 2147483647
  %t293 = and i1 %t291, %t292
  br i1 %t293, label %L821, label %L820, !prof !1
L820:
  br label %L800  ; bound check
L821:
  %t294 = add i32 0, 200
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 2147483647
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L823, label %L822, !prof !1
L822:
  br label %L800  ; bound check
L823:
  %t300 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t300, label %L825, label %L824, !prof !1
L824:
  br label %L809  ; subprogram body not yet elaborated
L825:
  %t301 = add i64 0, -9223372036854775808  ; First'FIRST
  %t302 = add i64 0, 9223372036854775807  ; Last'LAST
  %t303 = call ptr @sparrow__json__required_s2395580118({ptr, ptr} %fat.286, i8 0, i32 %t288, i32 %t294, i64 %t301, i64 %t302)
  %t304 = getelementptr i8, ptr %t262, i64 94
  call void @llvm.memcpy.p0.p0.i64(ptr %t304, ptr %t303, i64 94, i1 false)
  ; apply Optional (function)
  %t305 = getelementptr [4 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.306 = insertvalue {ptr, ptr} undef, ptr %t305, 0
  %fat.307 = insertvalue {ptr, ptr} %fat.data.306, ptr @.bnd65, 1
  %t309 = add i32 0, 2000
  %t312 = icmp sge i32 %t309, 0
  %t313 = icmp sle i32 %t309, 2147483647
  %t314 = and i1 %t312, %t313
  br i1 %t314, label %L827, label %L826, !prof !1
L826:
  br label %L800  ; bound check
L827:
  %t315 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t315, label %L829, label %L828, !prof !1
L828:
  br label %L809  ; subprogram body not yet elaborated
L829:
  %t316 = add i32 0, 0
  %t317 = add i64 0, -9223372036854775808  ; First'FIRST
  %t318 = add i64 0, 9223372036854775807  ; Last'LAST
  %t319 = call ptr @sparrow__json__optional_s2395580118({ptr, ptr} %fat.307, i8 0, i32 %t316, i32 %t309, i64 %t317, i64 %t318)
  %t320 = getelementptr i8, ptr %t262, i64 188
  call void @llvm.memcpy.p0.p0.i64(ptr %t320, ptr %t319, i64 94, i1 false)
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.slot.323, i32 0
  store i32 1, ptr %a1.first.addr.324
  %a1.last.addr.325 = getelementptr inbounds i32, ptr %a.bounds.slot.323, i32 1
  store i32 3, ptr %a1.last.addr.325
  %fat.data.326 = insertvalue {ptr, ptr} undef, ptr %t262, 0
  %fat.327 = insertvalue {ptr, ptr} %fat.data.326, ptr %a.bounds.slot.323, 1
  %a.data.328 = extractvalue {ptr, ptr} %fat.327, 0
  %a.bounds.329 = extractvalue {ptr, ptr} %fat.327, 1
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.329, i32 0
  %a1.first.331 = load i32, ptr %a1.first.addr.330
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.329, i32 1
  %a1.last.333 = load i32, ptr %a1.last.addr.332
  %t334 = sext i32 %a1.first.331 to i64
  %t335 = sext i32 %a1.last.333 to i64
  %t336 = sub i64 %t335, %t334
  %t337 = add i64 %t336, 1
  %t338 = icmp sgt i64 %t334, %t335
  %t339 = select i1 %t338, i64 0, i64 %t337
  %t340 = icmp slt i64 %t339, 0
  %t341 = select i1 %t340, i64 0, i64 %t339
  %t342 = mul i64 %t341, 94  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t261, ptr %a.data.328, i64 %t342, i1 false)
  store i1 true, ptr @bookmark_api__list_s2983952399.elab  ; List body elaborated
  store i1 true, ptr @bookmark_api__show_s2983952399.elab  ; Show body elaborated
  store i1 true, ptr @bookmark_api__create_s2983952399.elab  ; Create body elaborated
  store i1 true, ptr @bookmark_api__replace_s2983952399.elab  ; Replace body elaborated
  store i1 true, ptr @bookmark_api__remove_s2983952399.elab  ; Remove body elaborated
  store i1 true, ptr @bookmark_api__database_ready_s3092824268.elab  ; Database_Ready body elaborated
  store i1 true, ptr @bookmark_api.elab  ; Bookmark_Api body elaborated
  ret void
}


; String constants
@bookmark_api.elab = linkonce_odr global i1 false
@bookmark_api__set_secret_s2428157781.elab = linkonce_odr global i1 false
@bookmark_api__demo_token_s2392387959.elab = linkonce_odr global i1 false
@bookmark_api__open_connection_s2335419486.elab = linkonce_odr global i1 false
@bookmark_api__close_connection_s2335419486.elab = linkonce_odr global i1 false
@bookmark_api__list_s2983952399.elab = linkonce_odr global i1 false
@bookmark_api__show_s2983952399.elab = linkonce_odr global i1 false
@bookmark_api__create_s2983952399.elab = linkonce_odr global i1 false
@bookmark_api__replace_s2983952399.elab = linkonce_odr global i1 false
@bookmark_api__remove_s2983952399.elab = linkonce_odr global i1 false
@bookmark_api__database_ready_s3092824268.elab = linkonce_odr global i1 false
@bookmark_api__databases__open_s2335419486.elab = linkonce_odr global i1 false
@bookmark_api__databases__close_s2335419486.elab = linkonce_odr global i1 false
@bookmark_api__databases__connection_s2653205081.elab = linkonce_odr global i1 false
@bookmark_api__databases.elab = linkonce_odr global i1 false
@__prot.bookmark_api__databases__gate.entries = internal constant [1 x { ptr, ptr }] [{ ptr, ptr } { ptr @bookmark_api__databases__gate__seize_s13229.bar, ptr @bookmark_api__databases__gate__seize_s13229.ent }]
@bookmark_api__databases__gate__release_s3825267641.elab = linkonce_odr global i1 false
@bookmark_api__worker_database_s3808319592.elab = linkonce_odr global i1 false
@bookmark_api__send_error_s3479104604.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@.str1 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@bookmark_api__write_bookmark_s3521470729.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [7 x i8] c"created", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [4 x i8] c"note", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"note", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [7 x i8] c"created", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@bookmark_api__send_bookmark_s4028073222.elab = linkonce_odr global i1 false
@__rt_cbnd_2 = internal global i64 zeroinitializer
@.str12 = private unnamed_addr constant [16 x i8] c"no such bookmark", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@bookmark_api__authorized_s4048297390.elab = linkonce_odr global i1 false
@.str13 = private unnamed_addr constant [13 x i8] c"Authorization", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [16 x i8] c"WWW-Authenticate", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [6 x i8] c"Bearer", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [32 x i8] c"a valid bearer token is required", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@bookmark_api__acceptable_s2467062832.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [16 x i8] c"application/json", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [21 x i8] c"send application/json", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [20 x i8] c"the body is not JSON", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [33 x i8] c"url: must be an http or https URL", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 33]  ; static bounds for 1 dims
@bookmark_api__bind_fields_s4104836219.elab = linkonce_odr global i1 false
@.str26 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [4 x i8] c"note", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@bookmark_api__contains_pattern_s2479921647.elab = linkonce_odr global i1 false
@.str32 = private unnamed_addr constant [1 x i8] c"q", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [5 x i8] c"limit", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@__rt_cbnd_3 = internal global i64 zeroinitializer
@.str35 = private unnamed_addr constant [16 x i8] c"search bookmarks", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [7 x i8] c"SELECT ", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [15 x i8] c" FROM bookmarks", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [68 x i8] c" WHERE ?1 = '' OR title LIKE ?2 ESCAPE '\5C' OR url LIKE ?2 ESCAPE '\5C'", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 68]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [26 x i8] c" ORDER BY id DESC LIMIT ?3", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [9 x i8] c"bookmarks", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [7 x i8] c"SELECT ", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [29 x i8] c" FROM bookmarks WHERE id = ?1", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@__rt_cbnd_4 = internal global i64 zeroinitializer
@__rt_cbnd_5 = internal global i64 zeroinitializer
@__rt_rec_6_size = internal global i64 0
@__rt_rec_6_off0 = internal global i64 0
@__rt_rec_6_off1 = internal global i64 0
@__rt_rec_6_off2 = internal global i64 0
@__rt_rec_6_off3 = internal global i64 0
@__rt_rec_6_off4 = internal global i64 0
@__rt_rec_6_off5 = internal global i64 0
@__rt_rec_6_off6 = internal global i64 0
@.str44 = private unnamed_addr constant [84 x i8] c"INSERT INTO bookmarks (url, title, note, created) VALUES (?1, ?2, ?3, ?4) RETURNING ", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 84]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [8 x i8] c"Location", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [15 x i8] c"/api/bookmarks/", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@__rt_cbnd_7 = internal global i64 zeroinitializer
@__rt_cbnd_8 = internal global i64 zeroinitializer
@__rt_rec_9_size = internal global i64 0
@__rt_rec_9_off0 = internal global i64 0
@__rt_rec_9_off1 = internal global i64 0
@__rt_rec_9_off2 = internal global i64 0
@__rt_rec_9_off3 = internal global i64 0
@__rt_rec_9_off4 = internal global i64 0
@__rt_rec_9_off5 = internal global i64 0
@__rt_rec_9_off6 = internal global i64 0
@.str47 = private unnamed_addr constant [77 x i8] c"UPDATE bookmarks SET url = ?1, title = ?2, note = ?3 WHERE id = ?4 RETURNING ", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 77]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [35 x i8] c"DELETE FROM bookmarks WHERE id = ?1", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [16 x i8] c"no such bookmark", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [8 x i8] c"SELECT 1", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [38 x i8] c"CREATE TABLE IF NOT EXISTS bookmarks (", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 38]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [30 x i8] c"  id      INTEGER PRIMARY KEY,", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [24 x i8] c"  url     TEXT NOT NULL,", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [24 x i8] c"  title   TEXT NOT NULL,", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [35 x i8] c"  note    TEXT NOT NULL DEFAULT '',", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [27 x i8] c"  created INTEGER NOT NULL)", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@bookmark_api__databases__path_s13218 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str59 = private unnamed_addr constant [8 x i8] c"DATABASE", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [12 x i8] c"bookmarks.db", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@bookmark_api__databases__steps_s13221 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@bookmark_api__databases__settings_s13219 = linkonce_odr global [11 x i8] zeroinitializer  ; instance formal object binding
@bookmark_api__databases__schema_s13220 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str61 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str64 = private unnamed_addr constant [4 x i8] c"note", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1223, label %L1222, !prof !1  ; stack extent probe
L1222:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1223
L1223:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1225, label %L1224, !prof !1
L1224:
  br label %L1226
L1226:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1225:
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
  br label %L1397
L1399:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1398
L1397:
  invoke void @sparrow__sqlite__finalize_s3041807513(ptr %t1)
          to label %L1401 unwind label %L1400
L1401:
  br label %L1402
L1400:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1399
L1398:
  store i8 1, ptr @__finalize_failed
  br label %L1402
L1402:
  ret void
}

define linkonce_odr void @sparrow__json__document.initialize(ptr %0) personality ptr @__ada_personality {
entry:
  %t2 = alloca i32  ; finalization cursor
  %t4 = alloca ptr
  %t6 = alloca ptr  ; anonymous object
  store ptr null, ptr %t6
  %t11 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  store i32 0, ptr %t2
  %t3 = call ptr @__ada_master_current()
  store ptr %t3, ptr %t4
  br label %L1403
L1405:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L1404
L1403:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__json__initialize_s3745807643(ptr %t1)
          to label %L1407 unwind label %L1406
L1407:
  br label %L1408
L1406:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L1405
L1404:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L1409
L1411:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L1410
L1409:
  br label %L1413
L1413:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L1414 [ i32 1, label %L1415 ]
L1415:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L1416, label %L1413
L1416:
  store ptr null, ptr %t6
  br label %L1413
L1410:
  store i8 1, ptr @__finalize_failed
  br label %L1413
L1414:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L1417, label %L1418, !prof !0
L1417:
  br label %L1419
L1419:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L1418:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L1408:
  ret void
}

define linkonce_odr void @sparrow__json__document.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1420
L1422:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1421
L1420:
  invoke void @sparrow__json__finalize_s3745807643(ptr %t1)
          to label %L1424 unwind label %L1423
L1424:
  br label %L1425
L1423:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1422
L1421:
  store i8 1, ptr @__finalize_failed
  br label %L1425
L1425:
  ret void
}

define linkonce_odr void @sparrow__sqlite__statement.initialize(ptr %0) nounwind uwtable {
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
  br label %L1426
L1428:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1427
L1426:
  invoke void @sparrow__http__spans__finalize_s3272316229(ptr %t1)
          to label %L1430 unwind label %L1429
L1430:
  br label %L1431
L1429:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1428
L1427:
  store i8 1, ptr @__finalize_failed
  br label %L1431
L1431:
  ret void
}

define linkonce_odr void @sparrow__sqlite__statement.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1432
L1434:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1433
L1432:
  invoke void @sparrow__sqlite__finalize_s3348092449(ptr %t1)
          to label %L1436 unwind label %L1435
L1436:
  br label %L1437
L1435:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1434
L1433:
  store i8 1, ptr @__finalize_failed
  br label %L1437
L1437:
  ret void
}

@sparrow__http__application_json = external global {ptr, ptr}  ; SEPARATE-boundary data
declare i160 @sparrow__sqlite__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare i160 @sparrow__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__sqlite__finalize_s3041807513(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
declare void @sparrow__json__initialize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__json__finalize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__http__spans__finalize_s3272316229(ptr nonnull dereferenceable(932))  ; SEPARATE-boundary callee
!7 = !{i16 1, i16 1025}
!8 = !{i16 100, i16 600}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
