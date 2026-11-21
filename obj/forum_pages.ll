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
declare void @llvm.stackrestore.p0 (ptr)
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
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
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"
@__exc.sparrow__http__sessions__too_large = linkonce_odr constant [32 x i8] c"SPARROW.HTTP.SESSIONS.TOO_LARGE\00"
@__exc.sparrow__sqlite__database_error = linkonce_odr constant [30 x i8] c"SPARROW.SQLITE.DATABASE_ERROR\00"
@__exc.sparrow__sqlite__constraint_violation = linkonce_odr constant [36 x i8] c"SPARROW.SQLITE.CONSTRAINT_VIOLATION\00"
@__exc.sparrow__valkey__connection_error = linkonce_odr constant [32 x i8] c"SPARROW.VALKEY.CONNECTION_ERROR\00"
@__exc.sparrow__valkey__command_error = linkonce_odr constant [29 x i8] c"SPARROW.VALKEY.COMMAND_ERROR\00"



; External Ada subprogram declarations
declare {ptr, ptr} @forum_bbcode__to_html_s2479921647({ptr, ptr})
@sparrow__crypto__passwords__default_cost = external global ptr
@sparrow__crypto__passwords__default_fallback = external global ptr
@sparrow__crypto__passwords__max_memory = external global i32
declare {ptr, ptr} @sparrow__crypto__passwords__hash_s3321507655({ptr, ptr}, ptr nonnull readonly dereferenceable(16), ptr nonnull readonly dereferenceable(12), ptr nonnull readonly dereferenceable(12), i8)
declare i8 @sparrow__crypto__passwords__verify_s3429916118({ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__crypto__passwords__needs_rehash_s2552087171({ptr, ptr}, ptr nonnull readonly dereferenceable(12), ptr nonnull readonly dereferenceable(12))
declare void @sparrow__crypto__random__fill_s2428157781(ptr nonnull)
declare void @sparrow__crypto__random__token_s2159667787(i32, ptr nonnull, ptr nonnull dereferenceable(4))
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
declare void @sparrow__http__event_streams__begin_events_s2792967428(ptr nonnull dereferenceable(51), i32)
declare {ptr, ptr} @sparrow__http__event_streams__event_s3418022677({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__event_streams__send_s3381516012(ptr nonnull readonly dereferenceable(16), {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__event_streams__send_s3630108024(ptr nonnull, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
@sparrow__http__log__no_fields = external global {ptr, ptr}
declare void @sparrow__http__log__debug_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__info_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__warning_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__error_s2184953789(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__debug_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__info_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__warning_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__log__error_s4110951024(ptr nonnull readonly dereferenceable(159), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__request_id_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__log__request_id_s3418849640(ptr nonnull readonly dereferenceable(159))
declare {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__trace_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__span_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__parent_id_s2508887327(ptr nonnull readonly dereferenceable(133))
declare {ptr, ptr} @sparrow__http__log__trace_headers_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__log__trace_headers_s3418849640(ptr nonnull readonly dereferenceable(159))
declare ptr @sparrow__http__log__start_trace_s2968638132({ptr, ptr}, {ptr, ptr}, i8)
declare i8 @sparrow__http__log__valid_traceparent_s3862502820({ptr, ptr})
declare i8 @sparrow__http__log__valid_request_id_s3862502820({ptr, ptr})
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
declare {ptr, ptr} @sparrow__http__sessions__get_s2861883951(ptr nonnull readonly dereferenceable(137), {ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__http__sessions__has_s3353159172(ptr nonnull readonly dereferenceable(137), {ptr, ptr})
declare void @sparrow__http__sessions__set_s4123154713(ptr nonnull dereferenceable(137), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__http__sessions__remove_s2947035513(ptr nonnull dereferenceable(137), {ptr, ptr})
declare void @sparrow__http__sessions__clear_s2174823711(ptr nonnull dereferenceable(137))
declare void @sparrow__http__sessions__renew_s2174823711(ptr nonnull dereferenceable(137))
declare void @sparrow__http__sessions__set_generation_s2591838734(ptr nonnull dereferenceable(137), i32)
declare i32 @sparrow__http__sessions__generation_s3509874796(ptr nonnull readonly dereferenceable(137))
declare void @sparrow__http__sessions__check_generation_s2591838734(ptr nonnull dereferenceable(137), i32)
declare {ptr, ptr} @sparrow__http__sessions__csrf_token_s3561941011(ptr nonnull readonly dereferenceable(137))
declare {ptr, ptr} @sparrow__http__sessions__csrf_field_s3561941011(ptr nonnull readonly dereferenceable(137))
declare i8 @sparrow__http__sessions__csrf_valid_s3073687852(ptr nonnull readonly dereferenceable(137), ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__sessions__random_secret_s3376723893()
declare ptr @sparrow__http__sessions__memory_table_s4229760424()
declare i32 @sparrow__http__sessions__count_s3620727491(ptr)
declare ptr @sparrow__http__sessions__cookie_store_s3841013030({ptr, ptr}, {ptr, ptr}, i32, i8, i8, {ptr, ptr})
declare ptr @sparrow__http__sessions__table_store_s3750846537(ptr, {ptr, ptr}, i32, i8, i8)
declare void @sparrow__http__sessions__revoke_user_s3729658016(ptr nonnull readonly dereferenceable(95), {ptr, ptr})
declare ptr @sparrow__http__sessions__load_s3065144342(ptr nonnull readonly dereferenceable(95), ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__sessions__save_s2277091686(ptr nonnull readonly dereferenceable(95), ptr nonnull dereferenceable(137), ptr nonnull dereferenceable(51))
declare void @sparrow__http__streams__send_s4037670866(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare void @sparrow__http__streams__send_bytes_s2175346872(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare void @sparrow__http__streams__close_s3100738348(ptr nonnull readonly dereferenceable(16))
declare i8 @sparrow__http__streams__is_open_s3565073231(ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__add_s3832205082(ptr nonnull, ptr nonnull readonly dereferenceable(16), ptr nonnull dereferenceable(1))
declare void @sparrow__http__streams__add_s2742914731(ptr nonnull, ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__remove_s2742914731(ptr nonnull, ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__send_s3371722426(ptr nonnull, {ptr, ptr})
declare void @sparrow__http__streams__send_bytes_s4245842320(ptr nonnull, {ptr, ptr})
declare i32 @sparrow__http__streams__count_s2995968945(ptr nonnull readonly)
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
@sparrow__logs__no_fields = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr}, i64)
declare {ptr, ptr} @sparrow__logs__field_s3738088511({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__logs__field_s4142691905({ptr, ptr}, i64)
declare void @sparrow__logs__log_s2918265702(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__debug_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__info_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__warning_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__error_s3689801159({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__logs__enabled_s2965963150(i8)
declare void @sparrow__logs__start_s4179053747(ptr nonnull, i8, {ptr, ptr})
declare void @sparrow__logs__add_s4075418929(ptr nonnull, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__add_s3941665816(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__add_s3058316260(ptr nonnull, {ptr, ptr}, i64)
declare void @sparrow__logs__write_s2980442583(ptr nonnull)
declare {ptr, ptr} @sparrow__logs__format_line_s4274324660(i8, {ptr, ptr}, {ptr, ptr})
declare void @sparrow__logs__configure_s2561426150(i8, i8)
declare void @sparrow__logs__configure_output_s2632593752(i8, i64, i8)
declare void @sparrow__logs__flush_s3825267641()
declare void @sparrow__logs__set_sink_s3361721162({ptr, ptr})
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
declare ptr @sparrow__valkey__sessions__table_s3537605759({ptr, ptr}, {ptr, ptr}, i32, {ptr, ptr})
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

  ; [forum_pages.adb:27:4]
  ; VAR Views : ptr
@forum_pages__views = global [20 x i8] zeroinitializer, align 8
  ; [forum_pages.adb:30:4]
  ; CONST Steps : {ptr, ptr}
@forum_pages__steps.data = linkonce_odr global [2 x [20 x i8]] zeroinitializer
@forum_pages__steps.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 2 }
@forum_pages__steps = linkonce_odr constant {ptr, ptr} { ptr @forum_pages__steps.data, ptr @forum_pages__steps.bounds }
  ; [sparrow-sqlite-per_worker.adb:5:4]
  ; VAR Connections : ptr
@forum_pages__databases__connections = global [1024 x [12 x i8]] zeroinitializer, align 4
; Protected object: Gate
@forum_pages__databases__gate = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Gate

; Entry barrier of Seize: RM 9.5.3 evaluates it under the lock,
; and an exception in it gives every queued caller PROGRAM_ERROR
define internal i1 @forum_pages__databases__gate__seize_s15016.bar(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__err) nounwind uwtable {
entry:
  %t7 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %forum_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3
L5:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L4
L3:
  %t9 = load i8, ptr %forum_pages__databases__gate__busy_s0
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
define internal ptr @forum_pages__databases__gate__seize_s15016.ent(ptr %__parent_frame, ptr %__po, i64 %__idx, ptr %__rv) nounwind uwtable {
entry:
  %t7 = alloca ptr  ; requeued call, if any
  %t9 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %forum_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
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
  store i8 1, ptr %forum_pages__databases__gate__busy_s0  ; assignment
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
define void @forum_pages__databases__gate__release_s3825267641(ptr %__po) nounwind uwtable {
entry:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %forum_pages__databases__gate__busy_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  ; [sparrow-sqlite-per_worker.adb:22:10]
  ; ASSIGN Busy :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %forum_pages__databases__gate__busy_s0  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-sqlite-per_worker.adb:26:4]
; ============================================================
define void @forum_pages__databases__open_s2335419486(i16 %p0) personality ptr @__ada_personality {
entry:
  %worker_s15019 = alloca i16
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
  store i16 %p0, ptr %worker_s15019
  ; [sparrow-sqlite-per_worker.adb:27:7]
  ; CALL Seize
  ; apply Seize (symbol)
  ; Entry call: Seize
  %t6 = call ptr @llvm.stacksave.p0()
  %t7 = inttoptr i64 0 to ptr  ; no parameters
  %t8 = add i32 0, 0  ; static level
  %t9 = getelementptr i8, ptr @forum_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t8, ptr %t9 monotonic, align 4  ; the level its bodies read
  %t10 = add i32 0, 0  ; entry index (simple entry)
  %t11 = sext i32 %t10 to i64
  %t12 = add i64 0, 9223372036854775807  ; no deadline
  %t13 = call i8 @__ada_prot_entry_call(ptr @forum_pages__databases__gate, i64 %t11, ptr %t7, i64 %t12)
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
  %t24 = load i16, ptr %worker_s15019, !range !7
  %t25 = sext i16 %t24 to i32
  %t26 = zext i32 %t25 to i64
  %elt.offset = sub nsw i64 %t26, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @forum_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  %t29 = load {ptr, ptr}, ptr @forum_pages__databases__path_s15005
  invoke void @sparrow__sqlite__open_s2486627676(ptr %a.elt.addr, {ptr, ptr} %t29, ptr @forum_pages__databases__settings_s15006)
          to label %L27 unwind label %L26
L27:
  ; [sparrow-sqlite-per_worker.adb:30:10]
  ; IF statement
  ; -- evaluate condition
  %t32 = load {ptr, ptr}, ptr @forum_pages__databases__schema_s15007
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
  %t50 = load i16, ptr %worker_s15019, !range !7
  %t51 = sext i16 %t50 to i32
  %t52 = zext i32 %t51 to i64
  %elt.offset.53 = sub nsw i64 %t52, 1  ; index - A'FIRST
  %a.elt.addr.54 = getelementptr inbounds [12 x i8], ptr @forum_pages__databases__connections, i64 %elt.offset.53  ; &A (I) (composite component)
  %t55 = load {ptr, ptr}, ptr @forum_pages__databases__schema_s15007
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
  %t57 = load {ptr, ptr}, ptr @forum_pages__databases__steps_s15008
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
  %t75 = load i16, ptr %worker_s15019, !range !7
  %t76 = sext i16 %t75 to i32
  %t77 = zext i32 %t76 to i64
  %elt.offset.78 = sub nsw i64 %t77, 1  ; index - A'FIRST
  %a.elt.addr.79 = getelementptr inbounds [12 x i8], ptr @forum_pages__databases__connections, i64 %elt.offset.78  ; &A (I) (composite component)
  %t80 = load {ptr, ptr}, ptr @forum_pages__databases__steps_s15008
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
  %t86 = load i1, ptr @forum_pages__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t86, label %L39, label %L38, !prof !1
L38:
  br label %L40
L40:
  %t87 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t87)  ; subprogram body not yet elaborated
  unreachable
L39:
  %t89 = add i32 0, 0  ; static level
  %t90 = getelementptr i8, ptr @forum_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t89, ptr %t90 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @forum_pages__databases__gate)
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L42
L44:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L43
L42:
  invoke void @forum_pages__databases__gate__release_s3825267641(ptr @forum_pages__databases__gate)
          to label %L46 unwind label %L45
L46:
  call void @__ada_prot_service(ptr @forum_pages__databases__gate)
  br label %L41
L45:
  %t94 = landingpad { ptr, i32 }
          cleanup
  br label %L44
L43:
  call void @__ada_prot_service(ptr @forum_pages__databases__gate)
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
  %t95 = load i1, ptr @forum_pages__databases__gate__release_s3825267641.elab  ; access-before-elaboration flag of Release
  br i1 %t95, label %L48, label %L47, !prof !1
L47:
  br label %L40  ; subprogram body not yet elaborated
L48:
  %t97 = add i32 0, 0  ; static level
  %t98 = getelementptr i8, ptr @forum_pages__databases__gate, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t97, ptr %t98 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @forum_pages__databases__gate)
  %t99 = call ptr @__ada_master_current()
  store ptr %t99, ptr %t100
  br label %L50
L52:
  %t101 = load ptr, ptr %t100
  call void @__ada_master_unwind(ptr %t101)
  br label %L51
L50:
  invoke void @forum_pages__databases__gate__release_s3825267641(ptr @forum_pages__databases__gate)
          to label %L54 unwind label %L53
L54:
  call void @__ada_prot_service(ptr @forum_pages__databases__gate)
  br label %L49
L53:
  %t102 = landingpad { ptr, i32 }
          cleanup
  br label %L52
L51:
  call void @__ada_prot_service(ptr @forum_pages__databases__gate)
  call void @__ada_reraise()
  unreachable
L49:
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-sqlite-per_worker.adb:44:4]
; ============================================================
define void @forum_pages__databases__close_s2335419486(i16 %p0) {
entry:
  %worker_s15020 = alloca i16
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
  store i16 %p0, ptr %worker_s15020
  ; [sparrow-sqlite-per_worker.adb:45:7]
  ; CALL Close
  ; apply Close (procedure)
  %t6 = load i16, ptr %worker_s15020, !range !7
  %t7 = sext i16 %t6 to i32
  %t8 = zext i32 %t7 to i64
  %elt.offset = sub nsw i64 %t8, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @forum_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
  call void @sparrow__sqlite__close_s3041807513(ptr %a.elt.addr)
  ret void
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-sqlite-per_worker.adb:48:4]
; ============================================================
define ptr @forum_pages__databases__connection_s2227743858(i16 %p0, i32 %__level, ptr %__level_result) inlinehint {
entry:
  %worker_s15021 = alloca i16
  store i16 %p0, ptr %worker_s15021
  ; [sparrow-sqlite-per_worker.adb:49:7]
  ; RETURN from Connection
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t9 = load i16, ptr %worker_s15021, !range !7
  %t10 = sext i16 %t9 to i32
  %t11 = zext i32 %t10 to i64
  %elt.offset = sub nsw i64 %t11, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [12 x i8], ptr @forum_pages__databases__connections, i64 %elt.offset  ; &A (I) (composite component)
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
define void @forum_pages__databases___elab() personality ptr @__ada_personality {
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
  %t5 = getelementptr i8, ptr @forum_pages__databases__connections, i64 0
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
  store ptr @forum_pages__databases__connections, ptr %t22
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
  %t33 = getelementptr i8, ptr @forum_pages__databases__connections, i64 %t32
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
  %t62 = getelementptr i8, ptr @forum_pages__databases__gate, i64 0
  call void @__ada_prot_init(ptr %t62, ptr null, ptr @__prot.forum_pages__databases__gate.entries)
  %t64 = getelementptr i8, ptr %t62, i64 48  ; Busy default
  store i8 0, ptr %t64
  store i1 true, ptr @forum_pages__databases__gate__release_s3825267641.elab  ; Release body elaborated
  store i1 true, ptr @forum_pages__databases__open_s2335419486.elab  ; Open body elaborated
  store i1 true, ptr @forum_pages__databases__close_s2335419486.elab  ; Close body elaborated
  store i1 true, ptr @forum_pages__databases__connection_s2227743858.elab  ; Connection body elaborated
  store i1 true, ptr @forum_pages__databases.elab  ; Databases body elaborated
  ret void
}


define void @forum_pages__databases___fin() personality ptr @__ada_personality {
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
  %t17 = getelementptr i8, ptr @forum_pages__databases__connections, i64 %t16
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
define void @forum_pages__add_statement_rows_s2286823457(ptr nonnull noalias dereferenceable(28) %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(13) %p2, i32 %p3) {
entry:
  %name_s15029 = alloca {ptr, ptr}
  %within_s15031 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %item_s15033 = alloca i32
  %ss.mark.11 = alloca { ptr, i64, i64 }
  %ss.mark.16 = alloca { ptr, i64, i64 }
  %column_s15034 = alloca i32  ; loop parameter
  %ss.mark.29 = alloca { ptr, i64, i64 }
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %key_s15035 = alloca {ptr, ptr}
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
  %this_s15028 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s15029
  %from_s15030 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store i32 %p3, ptr %within_s15031
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-templates-bindings.adb:186:7]
  ; VAR Item : i32
  ; [sparrow-templates-bindings.adb:188:7]
  ; CALL Set_Empty_List
  ; apply Set_Empty_List (procedure)
  %t8 = load {ptr, ptr}, ptr %name_s15029
  %t9 = load i32, ptr %within_s15031
  call void @sparrow__templates__bindings__set_empty_list_s4090442109(ptr %this_s15028, {ptr, ptr} %t8, i32 %t9)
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
  %t14 = call i8 @sparrow__sqlite__next_row_s3890650262(ptr %from_s15030)
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L117, label %L118  ; WHILE cond -> body/exit
  ; -- loop body (L117)
L117:
  %ss.mark.entry.17 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.17, ptr %ss.mark.16
  ; [sparrow-templates-bindings.adb:190:10]
  ; ASSIGN Item :=
  ; apply Add_Item (function)
  %t19 = load {ptr, ptr}, ptr %name_s15029
  %t20 = load i32, ptr %within_s15031
  %t21 = call i32 @sparrow__templates__bindings__add_item_s2652999963(ptr %this_s15028, {ptr, ptr} %t19, i32 %t20)
  store i32 %t21, ptr %item_s15033  ; assignment
  ; [sparrow-templates-bindings.adb:191:10]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t23 = add i32 0, 1
  ; apply Column_Count (function)
  %t25 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %from_s15030)
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t23, %t25
  br i1 %Column.range.null, label %L122, label %L119, !prof !5  ; -> loop.exit / loop.init
L119:
  store i32 %t23, ptr %column_s15034
  %iteration.mark.27 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L120
L120:
  %t28 = load i32, ptr %column_s15034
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
  %t34 = load i32, ptr %column_s15034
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
  %t41 = call {ptr, ptr} @sparrow__sqlite__column_name_s3719727128(ptr %from_s15030, i32 %t34)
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
  store {ptr, ptr} %fat, ptr %key_s15035
  ; [sparrow-templates-bindings.adb:195:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Null (function)
  %t82 = load i32, ptr %column_s15034
  %t85 = icmp sge i32 %t82, 1
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L132, label %L131, !prof !1
L131:
  br label %L125  ; bound check
L132:
  %t88 = call i8 @sparrow__sqlite__is_null_s4233086201(ptr %from_s15030, i32 %t82)
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L133, label %L134  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L133:
  ; [sparrow-templates-bindings.adb:196:19]
  ; CALL Set
  ; apply Set (procedure)
  %t91 = load {ptr, ptr}, ptr %key_s15035
  %t93 = load i32, ptr %item_s15033
  call void @sparrow__templates__bindings__set_s3984935922(ptr %this_s15028, {ptr, ptr} %t91, i8 0, i32 %t93)
  br label %L130
L134:
  ; -- ELSE branch
  ; [sparrow-templates-bindings.adb:198:19]
  ; CALL Set
  ; apply Set (procedure)
  %t95 = load {ptr, ptr}, ptr %key_s15035
  ; apply Text (function)
  %t97 = load i32, ptr %column_s15034
  %t100 = icmp sge i32 %t97, 1
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L136, label %L135, !prof !1
L135:
  br label %L125  ; bound check
L136:
  %t103 = call {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr %from_s15030, i32 %t97)
  %t104 = load i32, ptr %item_s15033
  call void @sparrow__templates__bindings__set_s3370489537(ptr %this_s15028, {ptr, ptr} %t95, {ptr, ptr} %t103, i32 %t104)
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
  store i32 %t108, ptr %column_s15034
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
  ; [forum_pages.adb:78:4]
; ============================================================
define void @forum_pages__open_connection_s2335419486(i16 %p0) {
entry:
  %worker_s15037 = alloca i16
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
  store i16 %p0, ptr %worker_s15037
  ; [forum_pages.adb:78:4]
  ; CALL Open
  ; apply Open (procedure)
  %t5 = load i16, ptr %worker_s15037, !range !7
  call void @forum_pages__databases__open_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; PROCEDURE Close_Connection
  ; [forum_pages.adb:79:4]
; ============================================================
define void @forum_pages__close_connection_s2335419486(i16 %p0) {
entry:
  %worker_s15038 = alloca i16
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
  store i16 %p0, ptr %worker_s15038
  ; [forum_pages.adb:79:4]
  ; CALL Close
  ; apply Close (procedure)
  %t5 = load i16, ptr %worker_s15038, !range !7
  call void @forum_pages__databases__close_s2335419486(i16 %t5)
  ret void
}


; ============================================================
; FUNCTION Worker_Database
  ; [forum_pages.adb:82:4]
; ============================================================
define ptr @forum_pages__worker_database_s3200528529(ptr nonnull readonly dereferenceable(1651) %p0, i32 %__level, ptr %__level_result) inlinehint {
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
  %request_s15040 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [forum_pages.adb:83:28]
  ; RETURN from Worker_Database
  %t5 = call ptr @__ada_sec_stack_alloc(i64 8)  ; the result, built where it is returned
  ; apply Connection (function)
  ; apply Worker (function)
  %t7 = call i16 @sparrow__http__requests__worker_s3755308694(ptr %request_s15040)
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
  %t20 = call ptr @forum_pages__databases__connection_s2227743858(i16 %t7, i32 %t19, ptr %t16)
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
; FUNCTION Session_Secret
  ; [forum_pages.adb:86:4]
; ============================================================
define {ptr, ptr} @forum_pages__session_secret_s3376723893() {
entry:
  %configured_s15042 = alloca {ptr, ptr}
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
  ; [forum_pages.adb:87:7]
  ; CONST Configured : {ptr, ptr}
  ; apply Environment (function)
  %t5 = getelementptr [14 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t8 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd2, 1
  %t11 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat, {ptr, ptr} %fat.10)
  store {ptr, ptr} %t11, ptr %configured_s15042  ; the object IS the result
  ; [forum_pages.adb:89:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load {ptr, ptr}, ptr %configured_s15042
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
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
  %t25 = add i32 0, 0
  %t27 = sext i32 %t25 to i64
  %t26 = icmp sgt i64 %t24, %t27
  %t28 = zext i1 %t26 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L153, label %L154  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L153:
  ; [forum_pages.adb:90:10]
  ; RETURN from Session_Secret
  %t30 = load {ptr, ptr}, ptr %configured_s15042
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first.34 to i64
  %t38 = sext i32 %a1.last.36 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = mul i64 %t42, 1
  %a.block.bytes = add i64 %t43, 8  ; bounds and elements together
  %a.bounds.45 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.46 = getelementptr i8, ptr %a.bounds.45, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.45, ptr %a.bounds.32, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.46, ptr %a.data, i64 %t43, i1 false)
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %a.data.46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr %a.bounds.45, 1
  ret {ptr, ptr} %fat.48
L154:
  br label %L152
  ; -- END IF
L152:
  ; [forum_pages.adb:92:7]
  ; CALL Warning
  ; apply Warning (procedure)
  %t49 = getelementptr [66 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.50 = insertvalue {ptr, ptr} undef, ptr %t49, 0
  %fat.51 = insertvalue {ptr, ptr} %fat.data.50, ptr @.bnd3, 1
  %t52 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t53 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t54 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t55 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t56 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t57 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  call void @sparrow__logs__warning_s3689801159({ptr, ptr} %fat.51, {ptr, ptr} %t52, {ptr, ptr} %t53, {ptr, ptr} %t54, {ptr, ptr} %t55, {ptr, ptr} %t56, {ptr, ptr} %t57)
  ; [forum_pages.adb:93:7]
  ; RETURN from Session_Secret
  %t58 = call {ptr, ptr} @sparrow__http__sessions__random_secret_s3376723893()
  %a.data.59 = extractvalue {ptr, ptr} %t58, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %t58, 1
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
  %t71 = mul i64 %t70, 1
  %a.block.bytes.72 = add i64 %t71, 8  ; bounds and elements together
  %a.bounds.73 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.72)
  %a.data.74 = getelementptr i8, ptr %a.bounds.73, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.73, ptr %a.bounds.60, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.74, ptr %a.data.59, i64 %t71, i1 false)
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %a.data.74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr %a.bounds.73, 1
  ret {ptr, ptr} %fat.76
}


; ============================================================
; FUNCTION Visitor_Store
  ; [forum_pages.adb:97:4]
; ============================================================
define ptr @forum_pages__visitor_store_s4046849558() {
entry:
  %shared_s15044 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L156, label %L155, !prof !1  ; stack extent probe
L155:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L156
L156:
  ; [forum_pages.adb:98:7]
  ; CONST Shared : {ptr, ptr}
  ; apply Environment (function)
  %t5 = getelementptr [10 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %t8 = getelementptr [0 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd5, 1
  %t11 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat, {ptr, ptr} %fat.10)
  store {ptr, ptr} %t11, ptr %shared_s15044  ; the object IS the result
  ; [forum_pages.adb:100:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load {ptr, ptr}, ptr %shared_s15044
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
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
  %t25 = add i32 0, 0
  %t27 = sext i32 %t25 to i64
  %t26 = icmp sgt i64 %t24, %t27
  %t28 = zext i1 %t26 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L158, label %L159  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L158:
  ; [forum_pages.adb:101:10]
  ; RETURN from Visitor_Store
  %t30 = call ptr @__ada_sec_stack_alloc(i64 95)  ; the result, built where it is returned
  ; apply Table_Store (function)
  ; apply Table (function)
  %t31 = load {ptr, ptr}, ptr %shared_s15044
  %t32 = getelementptr [6 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd6, 1
  %t35 = add i32 0, 8
  %t36 = getelementptr [0 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr @.bnd7, 1
  %t39 = call ptr @sparrow__valkey__sessions__table_s3537605759({ptr, ptr} %t31, {ptr, ptr} %fat.34, i32 %t35, {ptr, ptr} %fat.38)
  %t40 = icmp eq ptr %t39, null
  br i1 %t40, label %L160, label %L161, !prof !0
L160:
  br label %L162
L162:
  %t41 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t41)  ; access check (null exclusion)
  unreachable
L161:
  %t42 = getelementptr [13 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.43 = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat.44 = insertvalue {ptr, ptr} %fat.data.43, ptr @.bnd8, 1
  %t45 = add i32 0, 1209600
  %t48 = call ptr @sparrow__http__sessions__table_store_s3750846537(ptr %t39, {ptr, ptr} %fat.44, i32 %t45, i8 1, i8 1)
  call void @llvm.memcpy.p0.p0.i64(ptr %t30, ptr %t48, i64 95, i1 false)  ; record return copy
  ret ptr %t30
L159:
  br label %L157
  ; -- END IF
L157:
  ; [forum_pages.adb:104:7]
  ; RETURN from Visitor_Store
  %t50 = call ptr @__ada_sec_stack_alloc(i64 95)  ; the result, built where it is returned
  ; apply Cookie_Store (function)
  %t51 = call {ptr, ptr} @forum_pages__session_secret_s3376723893()
  %t52 = getelementptr [13 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd9, 1
  ; apply Environment (function)
  %t55 = getelementptr [23 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.56 = insertvalue {ptr, ptr} undef, ptr %t55, 0
  %fat.57 = insertvalue {ptr, ptr} %fat.data.56, ptr @.bnd10, 1
  %t58 = getelementptr [0 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd11, 1
  %t61 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.57, {ptr, ptr} %fat.60)
  %t62 = add i32 0, 1209600
  %t65 = call ptr @sparrow__http__sessions__cookie_store_s3841013030({ptr, ptr} %t51, {ptr, ptr} %fat.54, i32 %t62, i8 1, i8 1, {ptr, ptr} %t61)
  call void @llvm.memcpy.p0.p0.i64(ptr %t50, ptr %t65, i64 95, i1 false)  ; record return copy
  ret ptr %t50
}

  ; [forum_pages.adb:110:4]
  ; CONST Visitors : ptr
@forum_pages__visitors = global [95 x i8] zeroinitializer, align 8
  ; [forum_pages.adb:113:4]
  ; VAR Watchers : ptr
@forum_pages__watchers = global [16400 x i8] zeroinitializer, align 8

; ============================================================
; PROCEDURE Load_Views
  ; [forum_pages.adb:115:4]
; ============================================================
define void @forum_pages__load_views_s2428157781({ptr, ptr} %p0) {
entry:
  %directory_s15047 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %loaded_s15048 = alloca i32
  %failed_s15049 = alloca i32
  %t10 = alloca i32  ; copy-in/copy-out temp
  %t13 = alloca i32  ; copy-in/copy-out temp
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
  store {ptr, ptr} %p0, ptr %directory_s15047
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_pages.adb:116:7]
  ; VAR Loaded : i32
  ; VAR Failed : i32
  ; [forum_pages.adb:118:7]
  ; CALL Load_Directory
  ; apply Load_Directory (procedure)
  %t8 = load {ptr, ptr}, ptr %directory_s15047
  %t11 = load i32, ptr %loaded_s15048
  store i32 %t11, ptr %t10  ; copy-in
  %t14 = load i32, ptr %failed_s15049
  store i32 %t14, ptr %t13  ; copy-in
  %t15 = getelementptr [9 x i8], ptr @.str12, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  call void @sparrow__templates__load_directory_s3570350276(ptr @forum_pages__views, {ptr, ptr} %t8, ptr %t10, ptr %t13, {ptr, ptr} %fat)
  %t18 = load i32, ptr %t10  ; copy-out
  %t21 = icmp sge i32 %t18, 0
  %t22 = icmp sle i32 %t18, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L166, label %L165, !prof !1
L165:
  br label %L167
L167:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L166:
  store i32 %t18, ptr %loaded_s15048  ; OUT param copy-back
  %t25 = load i32, ptr %t13  ; copy-out
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L169, label %L168, !prof !1
L168:
  br label %L167  ; bound check
L169:
  store i32 %t25, ptr %failed_s15049  ; OUT param copy-back
  ; [forum_pages.adb:119:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = load i32, ptr %failed_s15049
  %t32 = add i32 0, 0
  %t33 = icmp sgt i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_check173
Lorelse_check173:
  br i1 %t35, label %Lorelse_done172, label %Lorelse_right171
Lorelse_right171:
  %t36 = load i32, ptr %loaded_s15048
  %t37 = add i32 0, 0
  %t38 = icmp eq i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_merge174
Lorelse_merge174:
  br label %Lorelse_done172
Lorelse_done172:
  %t41 = phi i1 [ true, %Lorelse_check173 ], [ %t40, %Lorelse_merge174 ]
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L175, label %L176  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L175:
  ; [forum_pages.adb:120:10]
  ; RAISE program_error
  ; apply To_String (function)
  %t44 = getelementptr [13 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd13, 1
  %t47 = load {ptr, ptr}, ptr %directory_s15047
  %t48 = getelementptr [2 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd14, 1
  ; apply Image (function)
  %t51 = load i32, ptr %failed_s15049
  %t52 = call {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %t51)
  %t53 = getelementptr [16 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd15, 1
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
  br i1 %t137, label %L177, label %L178, !prof !0
L177:
  br label %L167  ; catenation result upper bound exceeds index subtype
L178:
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
L176:
  br label %L170
  ; -- END IF
L170:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Style_Folder
  ; [forum_pages.adb:124:4]
; ============================================================
define {ptr, ptr} @forum_pages__style_folder_s3376723893() inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L180, label %L179, !prof !1  ; stack extent probe
L179:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L180
L180:
  ; [forum_pages.adb:124:72]
  ; RETURN from Style_Folder
  ; apply Environment (function)
  %t5 = getelementptr [11 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd16, 1
  %t8 = getelementptr [20 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd17, 1
  %t11 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat, {ptr, ptr} %fat.10)
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = mul i64 %t23, 1
  %a.block.bytes = add i64 %t24, 8  ; bounds and elements together
  %a.bounds.26 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.27 = getelementptr i8, ptr %a.bounds.26, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.26, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.27, ptr %a.data, i64 %t24, i1 false)
  %fat.data.28 = insertvalue {ptr, ptr} undef, ptr %a.data.27, 0
  %fat.29 = insertvalue {ptr, ptr} %fat.data.28, ptr %a.bounds.26, 1
  ret {ptr, ptr} %fat.29
}


; ============================================================
; FUNCTION Simple_Name
  ; [forum_pages.adb:127:4]
; ============================================================
define {ptr, ptr} @forum_pages__simple_name_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %path_s15051 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L182, label %L181, !prof !1  ; stack extent probe
L181:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L182
L182:
  store {ptr, ptr} %p0, ptr %path_s15051
  ; [forum_pages.adb:128:10]
  ; RETURN from Simple_Name
  ; apply Path (symbol)
  %t5 = load {ptr, ptr}, ptr %path_s15051
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; apply Index (function)
  %t12 = load {ptr, ptr}, ptr %path_s15051
  %t13 = add i8 0, 47
  %t16 = zext i8 %t13 to i32
  %t17 = icmp sge i32 %t16, 0
  %t18 = icmp sle i32 %t16, 255
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L184, label %L183, !prof !1
L183:
  br label %L185
L185:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L184:
  %t22 = call i32 @sparrow__strings__index_s2386504720({ptr, ptr} %t12, i8 %t13, i8 1)
  %t23 = add i32 0, 1
  %t25 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t22, i32 %t23)
  %t26 = extractvalue {i32, i1} %t25, 0
  %t27 = extractvalue {i32, i1} %t25, 1
  br i1 %t27, label %L186, label %L187, !prof !0
L186:
  br label %L185  ; arithmetic overflow
L187:
  %t29 = load {ptr, ptr}, ptr %path_s15051
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = icmp slt i32 %t26, %a1.first
  %t34 = icmp sgt i32 %t26, %a1.last
  %t35 = or i1 %t33, %t34
  %t36 = icmp slt i32 %a1.last.32, %a1.first
  %t37 = or i1 %t35, %t36
  %t38 = icmp sgt i32 %a1.last.32, %a1.last
  %t39 = or i1 %t37, %t38
  %t40 = icmp sle i32 %t26, %a1.last.32
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L188, label %L189, !prof !0
L188:
  br label %L185  ; slice bound outside array
L189:
  %t42 = sub i32 %t26, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t42  ; &A (slice'FIRST)
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t26, ptr %a1.first.addr.45
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.32, ptr %a1.last.addr.46
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.49 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %t55 = sext i32 %a1.first.52 to i64
  %t56 = sext i32 %a1.last.54 to i64
  %t57 = sub i64 %t56, %t55
  %t58 = add i64 %t57, 1
  %t59 = icmp sgt i64 %t55, %t56
  %t60 = select i1 %t59, i64 0, i64 %t58
  %t61 = mul i64 %t60, 1
  %a.block.bytes = add i64 %t61, 8  ; bounds and elements together
  %a.bounds.63 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.64 = getelementptr i8, ptr %a.bounds.63, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.63, ptr %a.bounds.50, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.64, ptr %a.data.49, i64 %t61, i1 false)
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %a.data.64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr %a.bounds.63, 1
  ret {ptr, ptr} %fat.66
}

  ; [forum_pages.adb:130:4]
  ; CONST Style_Sheet : {ptr, ptr}
@forum_pages__style_sheet = global {ptr, ptr} zeroinitializer, align 4
  ; [forum_pages.adb:135:4]
  ; CONST Topics_Per_Page : i32
  ; [forum_pages.adb:136:4]
  ; CONST Posts_Per_Page : i32

; ============================================================
; FUNCTION Rank_Of
  ; [forum_pages.adb:139:4]
; ============================================================
define {ptr, ptr} @forum_pages__rank_of_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %posts_s15056 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %posts_s15056
  ; [forum_pages.adb:141:15]
  ; RETURN from Rank_Of
  %t5 = getelementptr [10 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  %t8 = load {ptr, ptr}, ptr %posts_s15056
  %t9 = getelementptr [28 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd19, 1
  %t12 = load {ptr, ptr}, ptr %posts_s15056
  %t13 = getelementptr [25 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd20, 1
  %t16 = load {ptr, ptr}, ptr %posts_s15056
  %t17 = getelementptr [40 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd21, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data.31 = extractvalue {ptr, ptr} %t8, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %fat.11, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %a.data.37 = extractvalue {ptr, ptr} %fat.11, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %a.data.43 = extractvalue {ptr, ptr} %t12, 0
  %a.bounds.44 = extractvalue {ptr, ptr} %fat.15, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %a.data.49 = extractvalue {ptr, ptr} %fat.15, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %a.data.55 = extractvalue {ptr, ptr} %t16, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %fat.19, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %a.data.61 = extractvalue {ptr, ptr} %fat.19, 0
  %t62 = sext i32 %a1.first to i64
  %t63 = sext i32 %a1.last to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = sext i32 %a1.first.28 to i64
  %t69 = sext i32 %a1.last.30 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = add i64 %t67, %t73
  %t75 = sext i32 %a1.first.34 to i64
  %t76 = sext i32 %a1.last.36 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = add i64 %t74, %t80
  %t82 = sext i32 %a1.first.40 to i64
  %t83 = sext i32 %a1.last.42 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %t88 = add i64 %t81, %t87
  %t89 = sext i32 %a1.first.46 to i64
  %t90 = sext i32 %a1.last.48 to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %t95 = add i64 %t88, %t94
  %t96 = sext i32 %a1.first.52 to i64
  %t97 = sext i32 %a1.last.54 to i64
  %t98 = sub i64 %t97, %t96
  %t99 = add i64 %t98, 1
  %t100 = icmp sgt i64 %t96, %t97
  %t101 = select i1 %t100, i64 0, i64 %t99
  %t102 = add i64 %t95, %t101
  %t103 = sext i32 %a1.first.58 to i64
  %t104 = sext i32 %a1.last.60 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = add i64 %t102, %t108
  %t110 = icmp eq i64 %t67, 0
  %t111 = select i1 %t110, i32 %a1.first.28, i32 %a1.first  ; result low (null-left → right's low)
  %t112 = icmp eq i64 %t74, 0
  %t113 = select i1 %t112, i32 %a1.first.34, i32 %t111  ; result low (null-left → right's low)
  %t114 = icmp eq i64 %t81, 0
  %t115 = select i1 %t114, i32 %a1.first.40, i32 %t113  ; result low (null-left → right's low)
  %t116 = icmp eq i64 %t88, 0
  %t117 = select i1 %t116, i32 %a1.first.46, i32 %t115  ; result low (null-left → right's low)
  %t118 = icmp eq i64 %t95, 0
  %t119 = select i1 %t118, i32 %a1.first.52, i32 %t117  ; result low (null-left → right's low)
  %t120 = icmp eq i64 %t102, 0
  %t121 = select i1 %t120, i32 %a1.first.58, i32 %t119  ; result low (null-left → right's low)
  %t122 = sext i32 %t121 to i64
  %t123 = add i64 %t122, %t109
  %t124 = sub i64 %t123, 1  ; low + total_len - 1
  %t125 = sext i32 %a1.last.60 to i64
  %t126 = select i1 %t120, i64 %t125, i64 %t124  ; result high (null-left → right's high)
  %t127 = icmp ne i64 %t109, 0
  %t129 = sext i32 2147483647 to i64
  %t130 = icmp sgt i64 %t126, %t129
  %t131 = and i1 %t130, %t127  ; upper-bound check (non-null result)
  br i1 %t131, label %L192, label %L193, !prof !0
L192:
  br label %L194
L194:
  %t132 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t132)  ; catenation result upper bound exceeds index subtype
  unreachable
L193:
  %a.block.bytes = add i64 %t109, 8  ; bounds and elements together
  %a.bounds.134 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.135 = getelementptr i8, ptr %a.bounds.134, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.135, ptr %a.data, i64 %t67, i1 false)
  %t136 = getelementptr i8, ptr %a.data.135, i64 %t67
  call void @llvm.memcpy.p0.p0.i64(ptr %t136, ptr %a.data.31, i64 %t73, i1 false)
  %t137 = add i64 %t67, %t73  ; past operand 2
  %t138 = getelementptr i8, ptr %a.data.135, i64 %t137
  call void @llvm.memcpy.p0.p0.i64(ptr %t138, ptr %a.data.37, i64 %t80, i1 false)
  %t139 = add i64 %t137, %t80  ; past operand 3
  %t140 = getelementptr i8, ptr %a.data.135, i64 %t139
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.43, i64 %t87, i1 false)
  %t141 = add i64 %t139, %t87  ; past operand 4
  %t142 = getelementptr i8, ptr %a.data.135, i64 %t141
  call void @llvm.memcpy.p0.p0.i64(ptr %t142, ptr %a.data.49, i64 %t94, i1 false)
  %t143 = add i64 %t141, %t94  ; past operand 5
  %t144 = getelementptr i8, ptr %a.data.135, i64 %t143
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.55, i64 %t101, i1 false)
  %t145 = add i64 %t143, %t101  ; past operand 6
  %t146 = getelementptr i8, ptr %a.data.135, i64 %t145
  call void @llvm.memcpy.p0.p0.i64(ptr %t146, ptr %a.data.61, i64 %t108, i1 false)
  %t147 = trunc i64 %t126 to i32
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  store i32 %t121, ptr %a1.first.addr.148
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  store i32 %t147, ptr %a1.last.addr.149
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %a.data.135, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.134, 1
  ret {ptr, ptr} %fat.151
}


; ============================================================
; FUNCTION Page_Holding
  ; [forum_pages.adb:144:4]
; ============================================================
define {ptr, ptr} @forum_pages__page_holding_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %position_s15058 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %position_s15058
  ; [forum_pages.adb:145:75]
  ; RETURN from Page_Holding
  %t5 = getelementptr [2 x i8], ptr @.str22, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  %t8 = load {ptr, ptr}, ptr %position_s15058
  %t9 = getelementptr [9 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd23, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 15 to i64
  %t14 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t13)
  %t15 = getelementptr [4 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd24, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t8, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %fat.11, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %fat.11, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %a.data.41 = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %fat.17, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %a.data.47 = extractvalue {ptr, ptr} %fat.17, 0
  %t48 = sext i32 %a1.first to i64
  %t49 = sext i32 %a1.last to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = sext i32 %a1.first.26 to i64
  %t55 = sext i32 %a1.last.28 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 %t53, %t59
  %t61 = sext i32 %a1.first.32 to i64
  %t62 = sext i32 %a1.last.34 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = add i64 %t60, %t66
  %t68 = sext i32 %a1.first.38 to i64
  %t69 = sext i32 %a1.last.40 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = add i64 %t67, %t73
  %t75 = sext i32 %a1.first.44 to i64
  %t76 = sext i32 %a1.last.46 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = add i64 %t74, %t80
  %t82 = icmp eq i64 %t53, 0
  %t83 = select i1 %t82, i32 %a1.first.26, i32 %a1.first  ; result low (null-left → right's low)
  %t84 = icmp eq i64 %t60, 0
  %t85 = select i1 %t84, i32 %a1.first.32, i32 %t83  ; result low (null-left → right's low)
  %t86 = icmp eq i64 %t67, 0
  %t87 = select i1 %t86, i32 %a1.first.38, i32 %t85  ; result low (null-left → right's low)
  %t88 = icmp eq i64 %t74, 0
  %t89 = select i1 %t88, i32 %a1.first.44, i32 %t87  ; result low (null-left → right's low)
  %t90 = sext i32 %t89 to i64
  %t91 = add i64 %t90, %t81
  %t92 = sub i64 %t91, 1  ; low + total_len - 1
  %t93 = sext i32 %a1.last.46 to i64
  %t94 = select i1 %t88, i64 %t93, i64 %t92  ; result high (null-left → right's high)
  %t95 = icmp ne i64 %t81, 0
  %t97 = sext i32 2147483647 to i64
  %t98 = icmp sgt i64 %t94, %t97
  %t99 = and i1 %t98, %t95  ; upper-bound check (non-null result)
  br i1 %t99, label %L197, label %L198, !prof !0
L197:
  br label %L199
L199:
  %t100 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t100)  ; catenation result upper bound exceeds index subtype
  unreachable
L198:
  %a.block.bytes = add i64 %t81, 8  ; bounds and elements together
  %a.bounds.102 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.103 = getelementptr i8, ptr %a.bounds.102, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.103, ptr %a.data, i64 %t53, i1 false)
  %t104 = getelementptr i8, ptr %a.data.103, i64 %t53
  call void @llvm.memcpy.p0.p0.i64(ptr %t104, ptr %a.data.29, i64 %t59, i1 false)
  %t105 = add i64 %t53, %t59  ; past operand 2
  %t106 = getelementptr i8, ptr %a.data.103, i64 %t105
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.35, i64 %t66, i1 false)
  %t107 = add i64 %t105, %t66  ; past operand 3
  %t108 = getelementptr i8, ptr %a.data.103, i64 %t107
  call void @llvm.memcpy.p0.p0.i64(ptr %t108, ptr %a.data.41, i64 %t73, i1 false)
  %t109 = add i64 %t107, %t73  ; past operand 4
  %t110 = getelementptr i8, ptr %a.data.103, i64 %t109
  call void @llvm.memcpy.p0.p0.i64(ptr %t110, ptr %a.data.47, i64 %t80, i1 false)
  %t111 = trunc i64 %t94 to i32
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  store i32 %t89, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  store i32 %t111, ptr %a1.last.addr.113
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %a.data.103, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.102, 1
  ret {ptr, ptr} %fat.115
}


; ============================================================
; FUNCTION Logged_In
  ; [forum_pages.adb:149:4]
; ============================================================
define i8 @forum_pages__logged_in_s3407082506(ptr nonnull readonly dereferenceable(137) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L201, label %L200, !prof !1  ; stack extent probe
L200:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L201
L201:
  %session_s15061 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [forum_pages.adb:149:88]
  ; RETURN from Logged_In
  ; apply Has (function)
  %t6 = getelementptr [7 x i8], ptr @.str25, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  %t9 = call i8 @sparrow__http__sessions__has_s3353159172(ptr %session_s15061, {ptr, ptr} %fat)
  ret i8 %t9
}


; ============================================================
; FUNCTION User_Id
  ; [forum_pages.adb:151:4]
; ============================================================
define i64 @forum_pages__user_id_s4071087634(ptr nonnull readonly dereferenceable(137) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %value_s15064 = alloca i64
  %valid_s15065 = alloca i8, align 4
  %t33 = alloca i64  ; copy-in/copy-out temp
  %t36 = alloca i8  ; copy-in/copy-out temp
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
  %session_s15063 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_pages.adb:152:7]
  ; VAR Value : i64
  ; [forum_pages.adb:153:7]
  ; VAR Valid : i8
  ; [forum_pages.adb:155:7]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  ; apply Str (type conversion)
  ; apply Get (function)
  %t8 = getelementptr [7 x i8], ptr @.str26, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd26, 1
  %t11 = getelementptr [0 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd27, 1
  %t14 = call {ptr, ptr} @sparrow__http__sessions__get_s2861883951(ptr %session_s15063, {ptr, ptr} %fat, {ptr, ptr} %fat.13)
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = icmp sle i32 %a1.first, %a1.last
  %t23 = icmp slt i32 %a1.first, 1
  %t24 = icmp sgt i32 %a1.first, 2147483647
  %t25 = or i1 %t23, %t24  ; low bound outside index subtype
  %t26 = icmp slt i32 %a1.last, 1
  %t27 = icmp sgt i32 %a1.last, 2147483647
  %t28 = or i1 %t26, %t27  ; high bound outside index subtype
  %t29 = or i1 %t25, %t28
  %t30 = and i1 %t22, %t29  ; non-null dim bound outside index subtype
  br i1 %t30, label %L204, label %L205, !prof !0
L204:
  br label %L206
L206:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; array bound outside target index subtype
  unreachable
L205:
  %t34 = load i64, ptr %value_s15064
  store i64 %t34, ptr %t33  ; copy-in
  %t37 = load i8, ptr %valid_s15065
  store i8 %t37, ptr %t36  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t14, ptr %t33, ptr %t36)
  %t38 = load i64, ptr %t33  ; copy-out
  store i64 %t38, ptr %value_s15064  ; OUT param copy-back
  %t39 = load i8, ptr %t36  ; copy-out
  %t42 = sext i8 %t39 to i32
  %t43 = icmp sge i32 %t42, 0
  %t44 = icmp sle i32 %t42, 1
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L208, label %L207, !prof !1
L207:
  br label %L206  ; bound check
L208:
  store i8 %t39, ptr %valid_s15065  ; OUT param copy-back
  ; [forum_pages.adb:156:7]
  ; RETURN from User_Id
  ; [forum_pages.adb:156:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t46 = load i8, ptr %valid_s15065
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L210, label %L211  ; IF expression condition
L210:
  %t48 = load i64, ptr %value_s15064
  br label %L212
L212:
  br label %L209
L211:
  %t49 = add i32 0, 0
  %t50 = sext i32 %t49 to i64
  br label %L213
L213:
  br label %L209
L209:
  %t51 = phi i64 [ %t48, %L212 ], [ %t50, %L213 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t51
}


; ============================================================
; FUNCTION Trimmed
  ; [forum_pages.adb:159:4]
; ============================================================
define {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %p0) inlinehint {
entry:
  %text_s15067 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L215, label %L214, !prof !1  ; stack extent probe
L214:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L215
L215:
  store {ptr, ptr} %p0, ptr %text_s15067
  ; [forum_pages.adb:160:16]
  ; RETURN from Trimmed
  ; apply Str_UTF8 (type conversion)
  ; apply Trim (function)
  ; apply Str (type conversion)
  %t5 = load {ptr, ptr}, ptr %text_s15067
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sle i32 %a1.first, %a1.last
  %t14 = icmp slt i32 %a1.first, 1
  %t15 = icmp sgt i32 %a1.first, 2147483647
  %t16 = or i1 %t14, %t15  ; low bound outside index subtype
  %t17 = icmp slt i32 %a1.last, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18  ; high bound outside index subtype
  %t20 = or i1 %t16, %t19
  %t21 = and i1 %t13, %t20  ; non-null dim bound outside index subtype
  br i1 %t21, label %L216, label %L217, !prof !0
L216:
  br label %L218
L218:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; array bound outside target index subtype
  unreachable
L217:
  %t24 = call {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %t5, i8 2)
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t32 = icmp sle i32 %a1.first.27, %a1.last.29
  %t33 = icmp slt i32 %a1.first.27, 1
  %t34 = icmp sgt i32 %a1.first.27, 2147483647
  %t35 = or i1 %t33, %t34  ; low bound outside index subtype
  %t36 = icmp slt i32 %a1.last.29, 1
  %t37 = icmp sgt i32 %a1.last.29, 2147483647
  %t38 = or i1 %t36, %t37  ; high bound outside index subtype
  %t39 = or i1 %t35, %t38
  %t40 = and i1 %t32, %t39  ; non-null dim bound outside index subtype
  br i1 %t40, label %L219, label %L220, !prof !0
L219:
  br label %L218  ; array bound outside target index subtype
L220:
  %a.data = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = sext i32 %a1.first.44 to i64
  %t48 = sext i32 %a1.last.46 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = mul i64 %t52, 1
  %a.block.bytes = add i64 %t53, 8  ; bounds and elements together
  %a.bounds.55 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.56 = getelementptr i8, ptr %a.bounds.55, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.55, ptr %a.bounds.42, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.56, ptr %a.data, i64 %t53, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.56, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.55, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Query_Number
  ; [forum_pages.adb:163:4]
; ============================================================
define i64 @forum_pages__query_number_s3669640394(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1) {
entry:
  %name_s15070 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %value_s15071 = alloca i64
  %valid_s15072 = alloca i8, align 4
  %t11 = alloca i64  ; copy-in/copy-out temp
  %t14 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L222, label %L221, !prof !1  ; stack extent probe
L221:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L222
L222:
  %request_s15069 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s15070
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_pages.adb:164:7]
  ; VAR Value : i64
  ; [forum_pages.adb:165:7]
  ; VAR Valid : i8
  ; [forum_pages.adb:167:7]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  ; apply Query_Value (function)
  %t8 = load {ptr, ptr}, ptr %name_s15070
  %t9 = call {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr %request_s15069, {ptr, ptr} %t8)
  %t12 = load i64, ptr %value_s15071
  store i64 %t12, ptr %t11  ; copy-in
  %t15 = load i8, ptr %valid_s15072
  store i8 %t15, ptr %t14  ; copy-in
  call void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t9, ptr %t11, ptr %t14)
  %t16 = load i64, ptr %t11  ; copy-out
  store i64 %t16, ptr %value_s15071  ; OUT param copy-back
  %t17 = load i8, ptr %t14  ; copy-out
  %t20 = sext i8 %t17 to i32
  %t21 = icmp sge i32 %t20, 0
  %t22 = icmp sle i32 %t20, 1
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L224, label %L223, !prof !1
L223:
  br label %L225
L225:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L224:
  store i8 %t17, ptr %valid_s15072  ; OUT param copy-back
  ; [forum_pages.adb:168:7]
  ; RETURN from Query_Number
  ; [forum_pages.adb:168:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t25 = load i8, ptr %valid_s15072
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L227, label %L228  ; IF expression condition
L227:
  %t27 = load i64, ptr %value_s15071
  br label %L229
L229:
  br label %L226
L228:
  %t28 = add i32 0, 0
  %t29 = sext i32 %t28 to i64
  br label %L230
L230:
  br label %L226
L226:
  %t30 = phi i64 [ %t27, %L229 ], [ %t29, %L230 ]
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t30
}


; ============================================================
; FUNCTION Count_Of
  ; [forum_pages.adb:172:4]
; ============================================================
define i32 @forum_pages__count_of_s2359119987(ptr nonnull noalias dereferenceable(12) %p0, {ptr, ptr} %p1, i64 %p2) personality ptr @__ada_personality {
entry:
  %sql_s15075 = alloca {ptr, ptr}
  %id_s15076 = alloca i64
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %query_s15077 = alloca [13 x i8], align 8  ; record type
  %t58 = alloca ptr
  %t73 = alloca ptr
  %t83 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L232, label %L231, !prof !1  ; stack extent probe
L231:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L232
L232:
  %db_s15074 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s15075
  store i64 %p2, ptr %id_s15076
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L233
L235:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L234
L233:
  ; [forum_pages.adb:173:7]
  ; VAR Query : ptr
  %t9 = getelementptr i8, ptr %query_s15077, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 13, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %query_s15077, i64 0
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Handle default
  store i64 0, ptr %t12
  %t14 = getelementptr i8, ptr %t10, i64 12  ; Has_Row default
  store i8 0, ptr %t14
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s15077)
          to label %L237 unwind label %L236
L237:
  store i32 1, ptr %t5
  ; [forum_pages.adb:175:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t18 = load {ptr, ptr}, ptr %sql_s15075
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %db_s15074, ptr %query_s15077, {ptr, ptr} %t18)
          to label %L238 unwind label %L236
L238:
  ; [forum_pages.adb:176:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t20 = add i32 0, 1
  %t23 = icmp sge i32 %t20, 1
  %t24 = icmp sle i32 %t20, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L240, label %L239, !prof !1
L239:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L235
L240:
  %t29 = load i64, ptr %id_s15076
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %query_s15077, i32 %t20, i64 %t29)
          to label %L241 unwind label %L236
L241:
  ; [forum_pages.adb:177:7]
  ; RETURN from Count_Of
  ; [forum_pages.adb:177:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Next_Row (function)
  %t31 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s15077)
          to label %L243 unwind label %L236
L243:
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L244, label %L245  ; IF expression condition
L244:
  ; apply NATURAL (type conversion)
  ; apply Integer_Value (function)
  %t34 = add i32 0, 1
  %t37 = icmp sge i32 %t34, 1
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L247, label %L246, !prof !1
L246:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L235
L247:
  %t43 = invoke i64 @sparrow__sqlite__integer_value_s2463450523(ptr %query_s15077, i32 %t34)
          to label %L248 unwind label %L236
L248:
  %t46 = sext i32 0 to i64
  %t47 = sext i32 2147483647 to i64
  %t48 = icmp sge i64 %t43, %t46
  %t49 = icmp sle i64 %t43, %t47
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L250, label %L249, !prof !1
L249:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; bound check
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L235
L250:
  %t54 = trunc i64 %t43 to i32
  br label %L251
L251:
  br label %L242
L245:
  %t55 = add i32 0, 0
  br label %L252
L252:
  br label %L242
L242:
  %t56 = phi i32 [ %t54, %L251 ], [ %t55, %L252 ]
  %t57 = call ptr @__ada_master_current()
  store ptr %t57, ptr %t58
  br label %L253
L255:
  %t59 = load ptr, ptr %t58
  call void @__ada_master_unwind(ptr %t59)
  br label %L254
L253:
  br label %L257
L257:
  %t60 = load i32, ptr %t5
  switch i32 %t60, label %L258 [ i32 1, label %L259 ]
L259:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s15077)
          to label %L260 unwind label %L256
L260:
  br label %L257
L256:
  %t63 = landingpad { ptr, i32 }
          cleanup
  br label %L255
L254:
  store i8 1, ptr @__finalize_failed
  br label %L257
L258:
  %t64 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L261, label %L262, !prof !0
L261:
  %t66 = ptrtoint ptr @__exc.program_error to i64
  %t67 = inttoptr i64 %t66 to ptr
  store ptr %t67, ptr @__current_exception  ; a Finalize propagated an exception
  %t68 = load ptr, ptr @__pending_detail
  store ptr %t68, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L235
L262:
  ret i32 %t56
L236:
  %t69 = landingpad { ptr, i32 }
          cleanup
  br label %L235
L234:
  %t70 = call i64 @__ada_current_exception()
  %t71 = load ptr, ptr @__reported_detail
  %t72 = call ptr @__ada_master_current()
  store ptr %t72, ptr %t73
  br label %L264
L266:
  %t74 = load ptr, ptr %t73
  call void @__ada_master_unwind(ptr %t74)
  br label %L265
L264:
  br label %L268
L268:
  %t75 = load i32, ptr %t5
  switch i32 %t75, label %L269 [ i32 1, label %L270 ]
L270:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s15077)
          to label %L271 unwind label %L267
L271:
  br label %L268
L267:
  %t78 = landingpad { ptr, i32 }
          cleanup
  br label %L266
L265:
  store i8 1, ptr @__finalize_failed
  br label %L268
L269:
  %t79 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L272, label %L273, !prof !0
L272:
  br label %L274
L274:
  %t81 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t81)  ; a Finalize propagated an exception
  unreachable
L273:
  store ptr %t71, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t70)  ; propagates after finalization
  unreachable
L263:
  %t82 = call ptr @__ada_master_current()
  store ptr %t82, ptr %t83
  br label %L275
L277:
  %t84 = load ptr, ptr %t83
  call void @__ada_master_unwind(ptr %t84)
  br label %L276
L275:
  br label %L279
L279:
  %t85 = load i32, ptr %t5
  switch i32 %t85, label %L280 [ i32 1, label %L281 ]
L281:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s15077)
          to label %L282 unwind label %L278
L282:
  br label %L279
L278:
  %t88 = landingpad { ptr, i32 }
          cleanup
  br label %L277
L276:
  store i8 1, ptr @__finalize_failed
  br label %L279
L280:
  %t89 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L283, label %L284, !prof !0
L283:
  br label %L274  ; a Finalize propagated an exception
L284:
  br label %L274  ; missing return
}


; ============================================================
; FUNCTION Paged
  ; [forum_pages.adb:182:4]
; ============================================================
define i32 @forum_pages__paged_s2168400018(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(28) %p1, i32 %p2, i32 %p3) {
entry:
  %items_s15081 = alloca i32
  %per_page_s15082 = alloca i32
  %last_s15083 = alloca i32
  %current_s15084 = alloca i32
  %number_s15085 = alloca i32  ; loop parameter
  %item_s15086 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L286, label %L285, !prof !1  ; stack extent probe
L285:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L286
L286:
  %request_s15079 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %data_s15080 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %items_s15081
  store i32 %p3, ptr %per_page_s15082
  ; [forum_pages.adb:185:7]
  ; CONST Last : i32
  %t6 = add i32 0, 1
  %t7 = load i32, ptr %items_s15081
  %t8 = load i32, ptr %per_page_s15082
  %t10 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t8)
  %t11 = extractvalue {i32, i1} %t10, 0
  %t12 = extractvalue {i32, i1} %t10, 1
  br i1 %t12, label %L287, label %L288, !prof !0
L287:
  br label %L289
L289:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; arithmetic overflow
  unreachable
L288:
  %t14 = add i32 0, 1
  %t16 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t11, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L290, label %L291, !prof !0
L290:
  br label %L289  ; arithmetic overflow
L291:
  %t19 = load i32, ptr %per_page_s15082
  %t21 = icmp eq i32 %t19, 0
  br i1 %t21, label %L292, label %L293, !prof !0
L292:
  br label %L289  ; division by zero
L293:
  %t22 = icmp eq i32 %t19, -1
  %t23 = shl i32 1, 31  ; type min magnitude
  %t24 = sub i32 0, %t23  ; negate to get actual min
  %t25 = icmp eq i32 %t17, %t24
  %t26 = and i1 %t22, %t25
  br i1 %t26, label %L294, label %L295, !prof !0
L294:
  br label %L289  ; division overflow (T'FIRST / -1)
L295:
  %t20 = sdiv i32 %t17, %t19
  %t27 = icmp sgt i32 %t6, %t20
  %t5 = select i1 %t27, i32 %t6, i32 %t20  ; 'MAX
  %t30 = icmp sge i32 %t5, 1
  %t31 = icmp sle i32 %t5, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L297, label %L296, !prof !1
L296:
  br label %L289  ; bound check
L297:
  store i32 %t5, ptr %last_s15083
  ; [forum_pages.adb:186:7]
  ; CONST Current : i32
  ; apply POSITIVE (type conversion)
  %t34 = add i32 0, 1
  ; apply Long (type conversion)
  %t36 = load i32, ptr %last_s15083
  %t37 = sext i32 %t36 to i64
  ; apply Query_Number (function)
  %t39 = getelementptr [4 x i8], ptr @.str28, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd28, 1
  %t42 = call i64 @forum_pages__query_number_s3669640394(ptr %request_s15079, {ptr, ptr} %fat)
  %t43 = icmp slt i64 %t37, %t42
  %t35 = select i1 %t43, i64 %t37, i64 %t42  ; 'MIN
  %t44 = sext i32 %t34 to i64
  %t45 = icmp sgt i64 %t44, %t35
  %t33 = select i1 %t45, i64 %t44, i64 %t35  ; 'MAX
  %t48 = sext i32 1 to i64
  %t49 = sext i32 2147483647 to i64
  %t50 = icmp sge i64 %t33, %t48
  %t51 = icmp sle i64 %t33, %t49
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L299, label %L298, !prof !1
L298:
  br label %L289  ; bound check
L299:
  %t53 = trunc i64 %t33 to i32
  store i32 %t53, ptr %current_s15084
  ; [forum_pages.adb:189:7]
  ; CALL Set
  ; apply Set (procedure)
  %t55 = getelementptr [4 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.56 = insertvalue {ptr, ptr} undef, ptr %t55, 0
  %fat.57 = insertvalue {ptr, ptr} %fat.data.56, ptr @.bnd29, 1
  ; apply Long (type conversion)
  %t58 = load i32, ptr %current_s15084
  %t59 = sext i32 %t58 to i64
  call void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15080, {ptr, ptr} %fat.57, i64 %t59, i32 0)
  ; [forum_pages.adb:190:7]
  ; CALL Set
  ; apply Set (procedure)
  %t62 = getelementptr [5 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd30, 1
  %t65 = load i32, ptr %last_s15083
  %t66 = add i32 0, 1
  %t67 = icmp sgt i32 %t65, %t66
  %t68 = zext i1 %t67 to i8
  call void @sparrow__templates__bindings__set_s3984935922(ptr %data_s15080, {ptr, ptr} %fat.64, i8 %t68, i32 0)
  ; [forum_pages.adb:191:7]
  ; FOR Number IN  ... LOOP
  ; -- storage for loop parameter Number
  ; -- compute range bounds
  %t70 = add i32 0, 1
  %t71 = load i32, ptr %last_s15083
  ; -- loop.entry: no iteration at all if the range is null
  %Number.range.null = icmp sgt i32 %t70, %t71
  br i1 %Number.range.null, label %L303, label %L300, !prof !5  ; -> loop.exit / loop.init
L300:
  store i32 %t70, ptr %number_s15085
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L301
L301:
  %t74 = load i32, ptr %number_s15085
  ; [forum_pages.adb:192:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [forum_pages.adb:193:13]
  ; CONST Item : i32
  ; apply Add_Item (function)
  %t76 = getelementptr [5 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr @.bnd31, 1
  %t80 = call i32 @sparrow__templates__bindings__add_item_s2652999963(ptr %data_s15080, {ptr, ptr} %fat.78, i32 0)
  store i32 %t80, ptr %item_s15086
  ; [forum_pages.adb:195:13]
  ; CALL Set
  ; apply Set (procedure)
  %t82 = getelementptr [6 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.83 = insertvalue {ptr, ptr} undef, ptr %t82, 0
  %fat.84 = insertvalue {ptr, ptr} %fat.data.83, ptr @.bnd32, 1
  ; apply Long (type conversion)
  %t85 = load i32, ptr %number_s15085
  %t86 = sext i32 %t85 to i64
  %t87 = load i32, ptr %item_s15086
  call void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15080, {ptr, ptr} %fat.84, i64 %t86, i32 %t87)
  ; [forum_pages.adb:196:13]
  ; CALL Set
  ; apply Set (procedure)
  %t89 = getelementptr [7 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.90 = insertvalue {ptr, ptr} undef, ptr %t89, 0
  %fat.91 = insertvalue {ptr, ptr} %fat.data.90, ptr @.bnd33, 1
  %t92 = load i32, ptr %number_s15085
  %t93 = load i32, ptr %current_s15084
  %t94 = icmp eq i32 %t92, %t93
  %t95 = zext i1 %t94 to i8
  %t96 = load i32, ptr %item_s15086
  call void @sparrow__templates__bindings__set_s3984935922(ptr %data_s15080, {ptr, ptr} %fat.91, i8 %t95, i32 %t96)
  br label %L302
L302:
  %Number.at.last = icmp eq i32 %t74, %t71
  br i1 %Number.at.last, label %L303, label %L304  ; -> loop.exit / loop.inc
L304:
  %t98 = add nsw i32 %t74, 1
  store i32 %t98, ptr %number_s15085
  br label %L301
L303:
  ; [forum_pages.adb:199:7]
  ; RETURN from Paged
  %t99 = load i32, ptr %current_s15084
  ret i32 %t99
}


; ============================================================
; PROCEDURE Render_Page
  ; [forum_pages.adb:204:4]
; ============================================================
define void @forum_pages__render_page_s3206373324(ptr nonnull noalias dereferenceable(51) %p0, ptr nonnull noalias dereferenceable(137) %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(28) %p3, i16 %p4) {
entry:
  %name_s15090 = alloca {ptr, ptr}
  %status_s15092 = alloca i16
  %ss.mark = alloca { ptr, i64, i64 }
  %found_s15093 = alloca i8, align 4
  %t109 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L306, label %L305, !prof !1  ; stack extent probe
L305:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L306
L306:
  %response_s15088 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %session_s15089 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s15090
  %data_s15091 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i16 %p4, ptr %status_s15092
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_pages.adb:211:7]
  ; VAR Found : i8
  ; [forum_pages.adb:213:7]
  ; CALL Set
  ; apply Set (procedure)
  %t8 = getelementptr [11 x i8], ptr @.str34, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd34, 1
  ; apply Str_UTF8 (type conversion)
  %t11 = load {ptr, ptr}, ptr @forum_pages__style_sheet
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = icmp sle i32 %a1.first, %a1.last
  %t20 = icmp slt i32 %a1.first, 1
  %t21 = icmp sgt i32 %a1.first, 2147483647
  %t22 = or i1 %t20, %t21  ; low bound outside index subtype
  %t23 = icmp slt i32 %a1.last, 1
  %t24 = icmp sgt i32 %a1.last, 2147483647
  %t25 = or i1 %t23, %t24  ; high bound outside index subtype
  %t26 = or i1 %t22, %t25
  %t27 = and i1 %t19, %t26  ; non-null dim bound outside index subtype
  br i1 %t27, label %L307, label %L308, !prof !0
L307:
  br label %L309
L309:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; array bound outside target index subtype
  unreachable
L308:
  call void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15091, {ptr, ptr} %fat, {ptr, ptr} %t11, i32 0)
  ; [forum_pages.adb:214:7]
  ; CALL Set
  ; apply Set (procedure)
  %t31 = getelementptr [9 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr @.bnd35, 1
  ; apply Logged_In (function)
  %t35 = call i8 @forum_pages__logged_in_s3407082506(ptr %session_s15089)
  call void @sparrow__templates__bindings__set_s3984935922(ptr %data_s15091, {ptr, ptr} %fat.33, i8 %t35, i32 0)
  ; [forum_pages.adb:215:7]
  ; CALL Set
  ; apply Set (procedure)
  %t38 = getelementptr [9 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd36, 1
  ; apply Get (function)
  %t42 = getelementptr [9 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.43 = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat.44 = insertvalue {ptr, ptr} %fat.data.43, ptr @.bnd37, 1
  %t45 = getelementptr [0 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd38, 1
  %t48 = call {ptr, ptr} @sparrow__http__sessions__get_s2861883951(ptr %session_s15089, {ptr, ptr} %fat.44, {ptr, ptr} %fat.47)
  call void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15091, {ptr, ptr} %fat.40, {ptr, ptr} %t48, i32 0)
  ; [forum_pages.adb:216:7]
  ; CALL Set
  ; apply Set (procedure)
  %t51 = getelementptr [10 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd39, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Csrf_Token (function)
  %t55 = call {ptr, ptr} @sparrow__http__sessions__csrf_token_s3561941011(ptr %session_s15089)
  %a.bounds.56 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t63 = icmp sle i32 %a1.first.58, %a1.last.60
  %t64 = icmp slt i32 %a1.first.58, 1
  %t65 = icmp sgt i32 %a1.first.58, 2147483647
  %t66 = or i1 %t64, %t65  ; low bound outside index subtype
  %t67 = icmp slt i32 %a1.last.60, 1
  %t68 = icmp sgt i32 %a1.last.60, 2147483647
  %t69 = or i1 %t67, %t68  ; high bound outside index subtype
  %t70 = or i1 %t66, %t69
  %t71 = and i1 %t63, %t70  ; non-null dim bound outside index subtype
  br i1 %t71, label %L310, label %L311, !prof !0
L310:
  br label %L309  ; array bound outside target index subtype
L311:
  call void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15091, {ptr, ptr} %fat.53, {ptr, ptr} %t55, i32 0)
  ; [forum_pages.adb:217:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has (function)
  %t74 = getelementptr [5 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd40, 1
  %t77 = call i8 @sparrow__http__sessions__has_s3353159172(ptr %session_s15089, {ptr, ptr} %fat.76)
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L313, label %L314  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L313:
  ; [forum_pages.adb:218:10]
  ; CALL Set
  ; apply Set (procedure)
  %t80 = getelementptr [5 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr @.bnd41, 1
  ; apply Get (function)
  %t84 = getelementptr [5 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd42, 1
  %t87 = getelementptr [0 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd43, 1
  %t90 = call {ptr, ptr} @sparrow__http__sessions__get_s2861883951(ptr %session_s15089, {ptr, ptr} %fat.86, {ptr, ptr} %fat.89)
  call void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15091, {ptr, ptr} %fat.82, {ptr, ptr} %t90, i32 0)
  ; [forum_pages.adb:219:10]
  ; CALL Remove
  ; apply Remove (procedure)
  %t93 = getelementptr [5 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %t93, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr @.bnd44, 1
  call void @sparrow__http__sessions__remove_s2947035513(ptr %session_s15089, {ptr, ptr} %fat.95)
  br label %L312
L314:
  br label %L312
  ; -- END IF
L312:
  ; [forum_pages.adb:221:7]
  ; CALL Save
  ; apply Save (procedure)
  call void @sparrow__http__sessions__save_s2277091686(ptr @forum_pages__visitors, ptr %session_s15089, ptr %response_s15088)
  ; [forum_pages.adb:222:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t100 = load i16, ptr %status_s15092, !range !8
  %t101 = load {ptr, ptr}, ptr @sparrow__http__text_html
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15088, i16 %t100, {ptr, ptr} %t101)
  ; [forum_pages.adb:223:7]
  ; CALL Render
  ; apply Render (procedure)
  %t103 = load {ptr, ptr}, ptr %name_s15090
  ; apply Source (function)
  %t105 = call ptr @sparrow__templates__bindings__source_s2185807151(ptr %data_s15091)
  %t107 = getelementptr i8, ptr %response_s15088, i64 23  ; field
  %t110 = load i8, ptr %found_s15093
  store i8 %t110, ptr %t109  ; copy-in
  call void @sparrow__templates__render_s4139482953(ptr @forum_pages__views, {ptr, ptr} %t103, ptr %t105, ptr %t107, ptr %t109)
  %t111 = load i8, ptr %t109  ; copy-out
  %t114 = sext i8 %t111 to i32
  %t115 = icmp sge i32 %t114, 0
  %t116 = icmp sle i32 %t114, 1
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L316, label %L315, !prof !1
L315:
  br label %L309  ; bound check
L316:
  store i8 %t111, ptr %found_s15093  ; OUT param copy-back
  ; [forum_pages.adb:224:7]
  ; IF statement
  ; -- evaluate condition
  %t118 = load i8, ptr %found_s15093
  %t120 = icmp ne i8 %t118, 0
  %t121 = xor i1 %t120, 1
  %t119 = zext i1 %t121 to i8
  %t122 = icmp ne i8 %t119, 0
  br i1 %t122, label %L318, label %L319  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L318:
  ; [forum_pages.adb:225:10]
  ; RAISE program_error
  ; apply To_String (function)
  %t123 = getelementptr [12 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %t123, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr @.bnd45, 1
  %t126 = load {ptr, ptr}, ptr %name_s15090
  %a.bounds.127 = extractvalue {ptr, ptr} %fat.125, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %a.data = extractvalue {ptr, ptr} %fat.125, 0
  %a.bounds.133 = extractvalue {ptr, ptr} %t126, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %a.data.138 = extractvalue {ptr, ptr} %t126, 0
  %t139 = sext i32 %a1.first.129 to i64
  %t140 = sext i32 %a1.last.131 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = sext i32 %a1.first.135 to i64
  %t146 = sext i32 %a1.last.137 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = add i64 %t144, %t150
  %t152 = icmp eq i64 %t144, 0
  %t153 = select i1 %t152, i32 %a1.first.135, i32 %a1.first.129  ; result low (null-left → right's low)
  %t154 = sext i32 %t153 to i64
  %t155 = add i64 %t154, %t151
  %t156 = sub i64 %t155, 1  ; low + total_len - 1
  %t157 = sext i32 %a1.last.137 to i64
  %t158 = select i1 %t152, i64 %t157, i64 %t156  ; result high (null-left → right's high)
  %t159 = icmp ne i64 %t151, 0
  %t161 = sext i32 2147483647 to i64
  %t162 = icmp sgt i64 %t158, %t161
  %t163 = and i1 %t162, %t159  ; upper-bound check (non-null result)
  br i1 %t163, label %L320, label %L321, !prof !0
L320:
  br label %L309  ; catenation result upper bound exceeds index subtype
L321:
  %a.block.bytes = add i64 %t151, 8  ; bounds and elements together
  %a.bounds.165 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.166 = getelementptr i8, ptr %a.bounds.165, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.166, ptr %a.data, i64 %t144, i1 false)
  %t167 = getelementptr i8, ptr %a.data.166, i64 %t144
  call void @llvm.memcpy.p0.p0.i64(ptr %t167, ptr %a.data.138, i64 %t150, i1 false)
  %t168 = trunc i64 %t158 to i32
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  store i32 %t153, ptr %a1.first.addr.169
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  store i32 %t168, ptr %a1.last.addr.170
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %a.data.166, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr %a.bounds.165, 1
  %t173 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.172)
  call void @__ada_pend_message({ptr, ptr} %t173)
  %t174 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t174)  ; raise statement
  unreachable
L319:
  br label %L317
  ; -- END IF
L317:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Redirect_With
  ; [forum_pages.adb:230:4]
; ============================================================
define void @forum_pages__redirect_with_s3030765679(ptr nonnull noalias dereferenceable(51) %p0, ptr nonnull noalias dereferenceable(137) %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %location_s15097 = alloca {ptr, ptr}
  %message_s15098 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L323, label %L322, !prof !1  ; stack extent probe
L322:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L323
L323:
  %response_s15095 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %session_s15096 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %location_s15097
  store {ptr, ptr} %p3, ptr %message_s15098
  ; [forum_pages.adb:233:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %message_s15098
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
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L325, label %L326  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L325:
  ; [forum_pages.adb:234:10]
  ; CALL Set
  ; apply Set (procedure)
  %t24 = getelementptr [5 x i8], ptr @.str46, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd46, 1
  ; apply Str_UTF8 (type conversion)
  %t27 = load {ptr, ptr}, ptr %message_s15098
  %a.bounds.28 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t35 = icmp sle i32 %a1.first.30, %a1.last.32
  %t36 = icmp slt i32 %a1.first.30, 1
  %t37 = icmp sgt i32 %a1.first.30, 2147483647
  %t38 = or i1 %t36, %t37  ; low bound outside index subtype
  %t39 = icmp slt i32 %a1.last.32, 1
  %t40 = icmp sgt i32 %a1.last.32, 2147483647
  %t41 = or i1 %t39, %t40  ; high bound outside index subtype
  %t42 = or i1 %t38, %t41
  %t43 = and i1 %t35, %t42  ; non-null dim bound outside index subtype
  br i1 %t43, label %L327, label %L328, !prof !0
L327:
  br label %L329
L329:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; array bound outside target index subtype
  unreachable
L328:
  call void @sparrow__http__sessions__set_s4123154713(ptr %session_s15096, {ptr, ptr} %fat, {ptr, ptr} %t27)
  br label %L324
L326:
  br label %L324
  ; -- END IF
L324:
  ; [forum_pages.adb:236:7]
  ; CALL Save
  ; apply Save (procedure)
  call void @sparrow__http__sessions__save_s2277091686(ptr @forum_pages__visitors, ptr %session_s15096, ptr %response_s15095)
  ; [forum_pages.adb:237:7]
  ; CALL Redirect
  ; apply Redirect (procedure)
  %t49 = load {ptr, ptr}, ptr %location_s15097
  call void @sparrow__http__responses__redirect_s2174453284(ptr %response_s15095, {ptr, ptr} %t49, i16 303)
  ret void
}


; ============================================================
; FUNCTION Form_Is_Ours
  ; [forum_pages.adb:241:4]
; ============================================================
define i8 @forum_pages__form_is_ours_s4213283068(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1, ptr nonnull readonly dereferenceable(137) %p2) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L331, label %L330, !prof !1  ; stack extent probe
L330:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L331
L331:
  %request_s15100 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15101 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %session_s15102 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [forum_pages.adb:244:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Csrf_Valid (function)
  %t7 = call i8 @sparrow__http__sessions__csrf_valid_s3073687852(ptr %session_s15102, ptr %request_s15100)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L333, label %L334  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L333:
  ; [forum_pages.adb:245:10]
  ; RETURN from Form_Is_Ours
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L334:
  br label %L332
  ; -- END IF
L332:
  ; [forum_pages.adb:247:7]
  ; CALL Send
  ; apply Send (procedure)
  %t12 = getelementptr [62 x i8], ptr @.str47, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd47, 1
  %t15 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  call void @sparrow__http__responses__send_s3223637838(ptr %response_s15101, i16 403, {ptr, ptr} %fat, {ptr, ptr} %t15)
  ; [forum_pages.adb:248:7]
  ; RETURN from Form_Is_Ours
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; PROCEDURE Home
  ; [forum_pages.adb:254:4]
; ============================================================
define void @forum_pages__home_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15105 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %data_s15106 = alloca [28 x i8], align 8  ; record type
  %db__renamed_addr_s15107 = alloca ptr  ; renamed address slot
  %t40 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %categories_s15109 = alloca [13 x i8], align 8  ; record type
  %boards_s15110 = alloca [13 x i8], align 8  ; record type
  %totals_s15111 = alloca [13 x i8], align 8  ; record type
  %ss.mark.379 = alloca { ptr, i64, i64 }
  %ss.mark.384 = alloca { ptr, i64, i64 }
  %ss.mark.386 = alloca { ptr, i64, i64 }
  %category_s15112 = alloca i32
  %t524 = alloca ptr
  %t542 = alloca ptr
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
  %request_s15103 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15104 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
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
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L341
L343:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L342
L341:
  ; [forum_pages.adb:255:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15103)
          to label %L345 unwind label %L344
L345:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15105, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L346
L344:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L343
L342:
  br label %L339  ; reraise into the enclosing frame
L346:
  ; [forum_pages.adb:256:7]
  ; VAR Data : ptr
  %t22 = getelementptr i8, ptr %data_s15106, i64 0
  call void @llvm.memset.p0.i64(ptr %t22, i8 0, i64 28, i1 false)  ; cleared
  %t23 = getelementptr i8, ptr %data_s15106, i64 0
  %t24 = add i32 0, 0
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L348, label %L347, !prof !1
L347:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  %t31 = inttoptr i64 %t30 to ptr
  store ptr %t31, ptr @__current_exception  ; bound check
  %t32 = load ptr, ptr @__pending_detail
  store ptr %t32, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L348:
  %t33 = getelementptr i8, ptr %t23, i64 20  ; Total default
  store i32 %t24, ptr %t33
  %t35 = getelementptr i8, ptr %t23, i64 24  ; Scope_Total default
  store i32 0, ptr %t35
  %t36 = getelementptr i8, ptr %t23, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t36  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s15106)
          to label %L349 unwind label %L340
L349:
  store i32 2, ptr %t7
  ; apply Worker_Database (function)
  %t39 = add i32 1, 0  ; static level of the master in hand
  store i32 %t39, ptr %t40
  %t41 = getelementptr i8, ptr %t40, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t41  ; nothing handed over yet
  %t42 = add i32 1, 0  ; static level of the master in hand
  %t43 = add i32 %t42, 1  ; the callee's activation level
  %t44 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15103, i32 %t43, ptr %t40)
          to label %L350 unwind label %L340
L350:
  %t45 = load i32, ptr %t40  ; the level of the value it returned
  %t46 = getelementptr i8, ptr %t40, i64 8  ; the coextensions a result hands over
  %t47 = load i64, ptr %t46  ; the coextensions it handed over
  %t48 = getelementptr i8, ptr %t44, i64 0  ; field
  %t49 = load ptr, ptr %t48  ; .Element
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L351, label %L352, !prof !0
L351:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null dereference)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L352:
  store ptr %t49, ptr %db__renamed_addr_s15107
  ; [forum_pages.adb:258:7]
  ; VAR Categories : ptr
  %t54 = getelementptr i8, ptr %categories_s15109, i64 0
  call void @llvm.memset.p0.i64(ptr %t54, i8 0, i64 13, i1 false)  ; cleared
  %t55 = getelementptr i8, ptr %categories_s15109, i64 0
  %t57 = getelementptr i8, ptr %t55, i64 4  ; Handle default
  store i64 0, ptr %t57
  %t59 = getelementptr i8, ptr %t55, i64 12  ; Has_Row default
  store i8 0, ptr %t59
  invoke void @sparrow__sqlite__statement.initialize(ptr %categories_s15109)
          to label %L353 unwind label %L340
L353:
  store i32 3, ptr %t7
  ; [forum_pages.adb:259:7]
  ; VAR Boards : ptr
  %t61 = getelementptr i8, ptr %boards_s15110, i64 0
  call void @llvm.memset.p0.i64(ptr %t61, i8 0, i64 13, i1 false)  ; cleared
  %t62 = getelementptr i8, ptr %boards_s15110, i64 0
  %t64 = getelementptr i8, ptr %t62, i64 4  ; Handle default
  store i64 0, ptr %t64
  %t66 = getelementptr i8, ptr %t62, i64 12  ; Has_Row default
  store i8 0, ptr %t66
  invoke void @sparrow__sqlite__statement.initialize(ptr %boards_s15110)
          to label %L354 unwind label %L340
L354:
  store i32 4, ptr %t7
  ; [forum_pages.adb:260:7]
  ; VAR Totals : ptr
  %t68 = getelementptr i8, ptr %totals_s15111, i64 0
  call void @llvm.memset.p0.i64(ptr %t68, i8 0, i64 13, i1 false)  ; cleared
  %t69 = getelementptr i8, ptr %totals_s15111, i64 0
  %t71 = getelementptr i8, ptr %t69, i64 4  ; Handle default
  store i64 0, ptr %t71
  %t73 = getelementptr i8, ptr %t69, i64 12  ; Has_Row default
  store i8 0, ptr %t73
  invoke void @sparrow__sqlite__statement.initialize(ptr %totals_s15111)
          to label %L355 unwind label %L340
L355:
  store i32 5, ptr %t7
  ; [forum_pages.adb:262:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t75 = load ptr, ptr %db__renamed_addr_s15107  ; renamed address
  %t77 = getelementptr [49 x i8], ptr @.str48, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t77, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd48, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t75, ptr %categories_s15109, {ptr, ptr} %fat)
          to label %L356 unwind label %L340
L356:
  ; [forum_pages.adb:263:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t80 = load ptr, ptr %db__renamed_addr_s15107  ; renamed address
  %t82 = getelementptr [64 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.83 = insertvalue {ptr, ptr} undef, ptr %t82, 0
  %fat.84 = insertvalue {ptr, ptr} %fat.data.83, ptr @.bnd49, 1
  %t85 = getelementptr [67 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t85, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr @.bnd50, 1
  %t88 = getelementptr [70 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr @.bnd51, 1
  %t91 = getelementptr [40 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd52, 1
  %t94 = getelementptr [74 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd53, 1
  %t97 = getelementptr [81 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %t97, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr @.bnd54, 1
  %t100 = getelementptr [15 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.101 = insertvalue {ptr, ptr} undef, ptr %t100, 0
  %fat.102 = insertvalue {ptr, ptr} %fat.data.101, ptr @.bnd55, 1
  ; apply Page_Holding (function)
  %t103 = getelementptr [8 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.104 = insertvalue {ptr, ptr} undef, ptr %t103, 0
  %fat.105 = insertvalue {ptr, ptr} %fat.data.104, ptr @.bnd56, 1
  %t106 = invoke {ptr, ptr} @forum_pages__page_holding_s2511072277({ptr, ptr} %fat.105)
          to label %L357 unwind label %L340
L357:
  %t107 = getelementptr [52 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd57, 1
  %t110 = getelementptr [15 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %t110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd58, 1
  %t113 = getelementptr [35 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr @.bnd59, 1
  %t116 = getelementptr [93 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd60, 1
  %t119 = getelementptr [45 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr @.bnd61, 1
  %t122 = getelementptr [42 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd62, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.84, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.84, 0
  %a.bounds.131 = extractvalue {ptr, ptr} %fat.87, 1
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.131, i32 0
  %a1.first.133 = load i32, ptr %a1.first.addr.132
  %a1.last.addr.134 = getelementptr inbounds i32, ptr %a.bounds.131, i32 1
  %a1.last.135 = load i32, ptr %a1.last.addr.134
  %a.data.136 = extractvalue {ptr, ptr} %fat.87, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %fat.90, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %a.data.142 = extractvalue {ptr, ptr} %fat.90, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.93, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %a.data.148 = extractvalue {ptr, ptr} %fat.93, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %fat.96, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %a.data.154 = extractvalue {ptr, ptr} %fat.96, 0
  %a.bounds.155 = extractvalue {ptr, ptr} %fat.99, 1
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %a.bounds.155, i32 0
  %a1.first.157 = load i32, ptr %a1.first.addr.156
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %a.bounds.155, i32 1
  %a1.last.159 = load i32, ptr %a1.last.addr.158
  %a.data.160 = extractvalue {ptr, ptr} %fat.99, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %fat.102, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %a.data.166 = extractvalue {ptr, ptr} %fat.102, 0
  %a.bounds.167 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %a.data.172 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.109, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %a.data.178 = extractvalue {ptr, ptr} %fat.109, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %fat.112, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %a.data.184 = extractvalue {ptr, ptr} %fat.112, 0
  %a.bounds.185 = extractvalue {ptr, ptr} %fat.115, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.185, i32 1
  %a1.last.189 = load i32, ptr %a1.last.addr.188
  %a.data.190 = extractvalue {ptr, ptr} %fat.115, 0
  %a.bounds.191 = extractvalue {ptr, ptr} %fat.118, 1
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.191, i32 0
  %a1.first.193 = load i32, ptr %a1.first.addr.192
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %a.bounds.191, i32 1
  %a1.last.195 = load i32, ptr %a1.last.addr.194
  %a.data.196 = extractvalue {ptr, ptr} %fat.118, 0
  %a.bounds.197 = extractvalue {ptr, ptr} %fat.121, 1
  %a1.first.addr.198 = getelementptr inbounds i32, ptr %a.bounds.197, i32 0
  %a1.first.199 = load i32, ptr %a1.first.addr.198
  %a1.last.addr.200 = getelementptr inbounds i32, ptr %a.bounds.197, i32 1
  %a1.last.201 = load i32, ptr %a1.last.addr.200
  %a.data.202 = extractvalue {ptr, ptr} %fat.121, 0
  %a.bounds.203 = extractvalue {ptr, ptr} %fat.124, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %a.data.208 = extractvalue {ptr, ptr} %fat.124, 0
  %t209 = sext i32 %a1.first to i64
  %t210 = sext i32 %a1.last to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = sext i32 %a1.first.133 to i64
  %t216 = sext i32 %a1.last.135 to i64
  %t217 = sub i64 %t216, %t215
  %t218 = add i64 %t217, 1
  %t219 = icmp sgt i64 %t215, %t216
  %t220 = select i1 %t219, i64 0, i64 %t218
  %t221 = add i64 %t214, %t220
  %t222 = sext i32 %a1.first.139 to i64
  %t223 = sext i32 %a1.last.141 to i64
  %t224 = sub i64 %t223, %t222
  %t225 = add i64 %t224, 1
  %t226 = icmp sgt i64 %t222, %t223
  %t227 = select i1 %t226, i64 0, i64 %t225
  %t228 = add i64 %t221, %t227
  %t229 = sext i32 %a1.first.145 to i64
  %t230 = sext i32 %a1.last.147 to i64
  %t231 = sub i64 %t230, %t229
  %t232 = add i64 %t231, 1
  %t233 = icmp sgt i64 %t229, %t230
  %t234 = select i1 %t233, i64 0, i64 %t232
  %t235 = add i64 %t228, %t234
  %t236 = sext i32 %a1.first.151 to i64
  %t237 = sext i32 %a1.last.153 to i64
  %t238 = sub i64 %t237, %t236
  %t239 = add i64 %t238, 1
  %t240 = icmp sgt i64 %t236, %t237
  %t241 = select i1 %t240, i64 0, i64 %t239
  %t242 = add i64 %t235, %t241
  %t243 = sext i32 %a1.first.157 to i64
  %t244 = sext i32 %a1.last.159 to i64
  %t245 = sub i64 %t244, %t243
  %t246 = add i64 %t245, 1
  %t247 = icmp sgt i64 %t243, %t244
  %t248 = select i1 %t247, i64 0, i64 %t246
  %t249 = add i64 %t242, %t248
  %t250 = sext i32 %a1.first.163 to i64
  %t251 = sext i32 %a1.last.165 to i64
  %t252 = sub i64 %t251, %t250
  %t253 = add i64 %t252, 1
  %t254 = icmp sgt i64 %t250, %t251
  %t255 = select i1 %t254, i64 0, i64 %t253
  %t256 = add i64 %t249, %t255
  %t257 = sext i32 %a1.first.169 to i64
  %t258 = sext i32 %a1.last.171 to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t263 = add i64 %t256, %t262
  %t264 = sext i32 %a1.first.175 to i64
  %t265 = sext i32 %a1.last.177 to i64
  %t266 = sub i64 %t265, %t264
  %t267 = add i64 %t266, 1
  %t268 = icmp sgt i64 %t264, %t265
  %t269 = select i1 %t268, i64 0, i64 %t267
  %t270 = add i64 %t263, %t269
  %t271 = sext i32 %a1.first.181 to i64
  %t272 = sext i32 %a1.last.183 to i64
  %t273 = sub i64 %t272, %t271
  %t274 = add i64 %t273, 1
  %t275 = icmp sgt i64 %t271, %t272
  %t276 = select i1 %t275, i64 0, i64 %t274
  %t277 = add i64 %t270, %t276
  %t278 = sext i32 %a1.first.187 to i64
  %t279 = sext i32 %a1.last.189 to i64
  %t280 = sub i64 %t279, %t278
  %t281 = add i64 %t280, 1
  %t282 = icmp sgt i64 %t278, %t279
  %t283 = select i1 %t282, i64 0, i64 %t281
  %t284 = add i64 %t277, %t283
  %t285 = sext i32 %a1.first.193 to i64
  %t286 = sext i32 %a1.last.195 to i64
  %t287 = sub i64 %t286, %t285
  %t288 = add i64 %t287, 1
  %t289 = icmp sgt i64 %t285, %t286
  %t290 = select i1 %t289, i64 0, i64 %t288
  %t291 = add i64 %t284, %t290
  %t292 = sext i32 %a1.first.199 to i64
  %t293 = sext i32 %a1.last.201 to i64
  %t294 = sub i64 %t293, %t292
  %t295 = add i64 %t294, 1
  %t296 = icmp sgt i64 %t292, %t293
  %t297 = select i1 %t296, i64 0, i64 %t295
  %t298 = add i64 %t291, %t297
  %t299 = sext i32 %a1.first.205 to i64
  %t300 = sext i32 %a1.last.207 to i64
  %t301 = sub i64 %t300, %t299
  %t302 = add i64 %t301, 1
  %t303 = icmp sgt i64 %t299, %t300
  %t304 = select i1 %t303, i64 0, i64 %t302
  %t305 = add i64 %t298, %t304
  %t306 = icmp eq i64 %t214, 0
  %t307 = select i1 %t306, i32 %a1.first.133, i32 %a1.first  ; result low (null-left → right's low)
  %t308 = icmp eq i64 %t221, 0
  %t309 = select i1 %t308, i32 %a1.first.139, i32 %t307  ; result low (null-left → right's low)
  %t310 = icmp eq i64 %t228, 0
  %t311 = select i1 %t310, i32 %a1.first.145, i32 %t309  ; result low (null-left → right's low)
  %t312 = icmp eq i64 %t235, 0
  %t313 = select i1 %t312, i32 %a1.first.151, i32 %t311  ; result low (null-left → right's low)
  %t314 = icmp eq i64 %t242, 0
  %t315 = select i1 %t314, i32 %a1.first.157, i32 %t313  ; result low (null-left → right's low)
  %t316 = icmp eq i64 %t249, 0
  %t317 = select i1 %t316, i32 %a1.first.163, i32 %t315  ; result low (null-left → right's low)
  %t318 = icmp eq i64 %t256, 0
  %t319 = select i1 %t318, i32 %a1.first.169, i32 %t317  ; result low (null-left → right's low)
  %t320 = icmp eq i64 %t263, 0
  %t321 = select i1 %t320, i32 %a1.first.175, i32 %t319  ; result low (null-left → right's low)
  %t322 = icmp eq i64 %t270, 0
  %t323 = select i1 %t322, i32 %a1.first.181, i32 %t321  ; result low (null-left → right's low)
  %t324 = icmp eq i64 %t277, 0
  %t325 = select i1 %t324, i32 %a1.first.187, i32 %t323  ; result low (null-left → right's low)
  %t326 = icmp eq i64 %t284, 0
  %t327 = select i1 %t326, i32 %a1.first.193, i32 %t325  ; result low (null-left → right's low)
  %t328 = icmp eq i64 %t291, 0
  %t329 = select i1 %t328, i32 %a1.first.199, i32 %t327  ; result low (null-left → right's low)
  %t330 = icmp eq i64 %t298, 0
  %t331 = select i1 %t330, i32 %a1.first.205, i32 %t329  ; result low (null-left → right's low)
  %t332 = sext i32 %t331 to i64
  %t333 = add i64 %t332, %t305
  %t334 = sub i64 %t333, 1  ; low + total_len - 1
  %t335 = sext i32 %a1.last.207 to i64
  %t336 = select i1 %t330, i64 %t335, i64 %t334  ; result high (null-left → right's high)
  %t337 = icmp ne i64 %t305, 0
  %t339 = sext i32 2147483647 to i64
  %t340 = icmp sgt i64 %t336, %t339
  %t341 = and i1 %t340, %t337  ; upper-bound check (non-null result)
  br i1 %t341, label %L358, label %L359, !prof !0
L358:
  %t342 = ptrtoint ptr @__exc.constraint_error to i64
  %t343 = inttoptr i64 %t342 to ptr
  store ptr %t343, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t344 = load ptr, ptr @__pending_detail
  store ptr %t344, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L359:
  %a.block.bytes = add i64 %t305, 8  ; bounds and elements together
  %a.bounds.346 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L360 unwind label %L340
L360:
  %a.data.347 = getelementptr i8, ptr %a.bounds.346, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.347, ptr %a.data, i64 %t214, i1 false)
  %t348 = getelementptr i8, ptr %a.data.347, i64 %t214
  call void @llvm.memcpy.p0.p0.i64(ptr %t348, ptr %a.data.136, i64 %t220, i1 false)
  %t349 = add i64 %t214, %t220  ; past operand 2
  %t350 = getelementptr i8, ptr %a.data.347, i64 %t349
  call void @llvm.memcpy.p0.p0.i64(ptr %t350, ptr %a.data.142, i64 %t227, i1 false)
  %t351 = add i64 %t349, %t227  ; past operand 3
  %t352 = getelementptr i8, ptr %a.data.347, i64 %t351
  call void @llvm.memcpy.p0.p0.i64(ptr %t352, ptr %a.data.148, i64 %t234, i1 false)
  %t353 = add i64 %t351, %t234  ; past operand 4
  %t354 = getelementptr i8, ptr %a.data.347, i64 %t353
  call void @llvm.memcpy.p0.p0.i64(ptr %t354, ptr %a.data.154, i64 %t241, i1 false)
  %t355 = add i64 %t353, %t241  ; past operand 5
  %t356 = getelementptr i8, ptr %a.data.347, i64 %t355
  call void @llvm.memcpy.p0.p0.i64(ptr %t356, ptr %a.data.160, i64 %t248, i1 false)
  %t357 = add i64 %t355, %t248  ; past operand 6
  %t358 = getelementptr i8, ptr %a.data.347, i64 %t357
  call void @llvm.memcpy.p0.p0.i64(ptr %t358, ptr %a.data.166, i64 %t255, i1 false)
  %t359 = add i64 %t357, %t255  ; past operand 7
  %t360 = getelementptr i8, ptr %a.data.347, i64 %t359
  call void @llvm.memcpy.p0.p0.i64(ptr %t360, ptr %a.data.172, i64 %t262, i1 false)
  %t361 = add i64 %t359, %t262  ; past operand 8
  %t362 = getelementptr i8, ptr %a.data.347, i64 %t361
  call void @llvm.memcpy.p0.p0.i64(ptr %t362, ptr %a.data.178, i64 %t269, i1 false)
  %t363 = add i64 %t361, %t269  ; past operand 9
  %t364 = getelementptr i8, ptr %a.data.347, i64 %t363
  call void @llvm.memcpy.p0.p0.i64(ptr %t364, ptr %a.data.184, i64 %t276, i1 false)
  %t365 = add i64 %t363, %t276  ; past operand 10
  %t366 = getelementptr i8, ptr %a.data.347, i64 %t365
  call void @llvm.memcpy.p0.p0.i64(ptr %t366, ptr %a.data.190, i64 %t283, i1 false)
  %t367 = add i64 %t365, %t283  ; past operand 11
  %t368 = getelementptr i8, ptr %a.data.347, i64 %t367
  call void @llvm.memcpy.p0.p0.i64(ptr %t368, ptr %a.data.196, i64 %t290, i1 false)
  %t369 = add i64 %t367, %t290  ; past operand 12
  %t370 = getelementptr i8, ptr %a.data.347, i64 %t369
  call void @llvm.memcpy.p0.p0.i64(ptr %t370, ptr %a.data.202, i64 %t297, i1 false)
  %t371 = add i64 %t369, %t297  ; past operand 13
  %t372 = getelementptr i8, ptr %a.data.347, i64 %t371
  call void @llvm.memcpy.p0.p0.i64(ptr %t372, ptr %a.data.208, i64 %t304, i1 false)
  %t373 = trunc i64 %t336 to i32
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.346, i32 0
  store i32 %t331, ptr %a1.first.addr.374
  %a1.last.addr.375 = getelementptr inbounds i32, ptr %a.bounds.346, i32 1
  store i32 %t373, ptr %a1.last.addr.375
  %fat.data.376 = insertvalue {ptr, ptr} undef, ptr %a.data.347, 0
  %fat.377 = insertvalue {ptr, ptr} %fat.data.376, ptr %a.bounds.346, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t80, ptr %boards_s15110, {ptr, ptr} %fat.377)
          to label %L361 unwind label %L340
L361:
  ; [forum_pages.adb:276:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L362
  ; -- loop header (L362)
L362:
  %ss.mark.entry.380 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.380, ptr %ss.mark.379
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t382 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %categories_s15109)
          to label %L365 unwind label %L340
L365:
  %t383 = icmp ne i8 %t382, 0
  br i1 %t383, label %L363, label %L364  ; WHILE cond -> body/exit
  ; -- loop body (L363)
L363:
  %ss.mark.entry.385 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.385, ptr %ss.mark.384
  ; [forum_pages.adb:277:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.387 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.387, ptr %ss.mark.386
  ; [forum_pages.adb:278:13]
  ; CONST Category : i32
  ; apply Add_Item (function)
  %t389 = getelementptr [10 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.390 = insertvalue {ptr, ptr} undef, ptr %t389, 0
  %fat.391 = insertvalue {ptr, ptr} %fat.data.390, ptr @.bnd63, 1
  %t393 = invoke i32 @sparrow__templates__bindings__add_item_s2652999963(ptr %data_s15106, {ptr, ptr} %fat.391, i32 0)
          to label %L366 unwind label %L340
L366:
  store i32 %t393, ptr %category_s15112
  ; [forum_pages.adb:280:13]
  ; CALL Set
  ; apply Set (procedure)
  %t395 = getelementptr [4 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.396 = insertvalue {ptr, ptr} undef, ptr %t395, 0
  %fat.397 = insertvalue {ptr, ptr} %fat.data.396, ptr @.bnd64, 1
  ; apply Text (function)
  %t399 = getelementptr [4 x i8], ptr @.str65, i64 0, i64 0
  %fat.data.400 = insertvalue {ptr, ptr} undef, ptr %t399, 0
  %fat.401 = insertvalue {ptr, ptr} %fat.data.400, ptr @.bnd65, 1
  %t402 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %categories_s15109, {ptr, ptr} %fat.401)
          to label %L367 unwind label %L340
L367:
  %t403 = load i32, ptr %category_s15112
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15106, {ptr, ptr} %fat.397, {ptr, ptr} %t402, i32 %t403)
          to label %L368 unwind label %L340
L368:
  ; [forum_pages.adb:281:13]
  ; CALL Reset
  ; apply Reset (procedure)
  invoke void @sparrow__sqlite__reset_s3348092449(ptr %boards_s15110)
          to label %L369 unwind label %L340
L369:
  ; [forum_pages.adb:282:13]
  ; CALL Bind
  ; apply Bind (procedure)
  %t406 = add i32 0, 1
  %t409 = icmp sge i32 %t406, 1
  %t410 = icmp sle i32 %t406, 2147483647
  %t411 = and i1 %t409, %t410
  br i1 %t411, label %L371, label %L370, !prof !1
L370:
  %t412 = ptrtoint ptr @__exc.constraint_error to i64
  %t413 = inttoptr i64 %t412 to ptr
  store ptr %t413, ptr @__current_exception  ; bound check
  %t414 = load ptr, ptr @__pending_detail
  store ptr %t414, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L371:
  ; apply Integer_Value (function)
  %t416 = getelementptr [2 x i8], ptr @.str66, i64 0, i64 0
  %fat.data.417 = insertvalue {ptr, ptr} undef, ptr %t416, 0
  %fat.418 = insertvalue {ptr, ptr} %fat.data.417, ptr @.bnd66, 1
  %t419 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %categories_s15109, {ptr, ptr} %fat.418)
          to label %L372 unwind label %L340
L372:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %boards_s15110, i32 %t406, i64 %t419)
          to label %L373 unwind label %L340
L373:
  ; [forum_pages.adb:283:13]
  ; CALL Add_Statement_Rows
  ; apply Add_Statement_Rows (procedure)
  %t421 = getelementptr [6 x i8], ptr @.str67, i64 0, i64 0
  %fat.data.422 = insertvalue {ptr, ptr} undef, ptr %t421, 0
  %fat.423 = insertvalue {ptr, ptr} %fat.data.422, ptr @.bnd67, 1
  %t425 = load i32, ptr %category_s15112
  invoke void @forum_pages__add_statement_rows_s2286823457(ptr %data_s15106, {ptr, ptr} %fat.423, ptr %boards_s15110, i32 %t425)
          to label %L374 unwind label %L340
L374:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.386
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.427 = load { ptr, i64, i64 }, ptr %ss.mark.384
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.427)  ; secondary stack master left
  %ss.mark.held.428 = load { ptr, i64, i64 }, ptr %ss.mark.379
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.428)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L362
  ; -- END LOOP (L364)
L364:
  %ss.mark.held.429 = load { ptr, i64, i64 }, ptr %ss.mark.379
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.429)  ; secondary stack master left
  ; [forum_pages.adb:287:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t430 = load ptr, ptr %db__renamed_addr_s15107  ; renamed address
  %t432 = getelementptr [87 x i8], ptr @.str68, i64 0, i64 0
  %fat.data.433 = insertvalue {ptr, ptr} undef, ptr %t432, 0
  %fat.434 = insertvalue {ptr, ptr} %fat.data.433, ptr @.bnd68, 1
  %t435 = getelementptr [47 x i8], ptr @.str69, i64 0, i64 0
  %fat.data.436 = insertvalue {ptr, ptr} undef, ptr %t435, 0
  %fat.437 = insertvalue {ptr, ptr} %fat.data.436, ptr @.bnd69, 1
  %t438 = getelementptr [66 x i8], ptr @.str70, i64 0, i64 0
  %fat.data.439 = insertvalue {ptr, ptr} undef, ptr %t438, 0
  %fat.440 = insertvalue {ptr, ptr} %fat.data.439, ptr @.bnd70, 1
  %a.bounds.441 = extractvalue {ptr, ptr} %fat.434, 1
  %a1.first.addr.442 = getelementptr inbounds i32, ptr %a.bounds.441, i32 0
  %a1.first.443 = load i32, ptr %a1.first.addr.442
  %a1.last.addr.444 = getelementptr inbounds i32, ptr %a.bounds.441, i32 1
  %a1.last.445 = load i32, ptr %a1.last.addr.444
  %a.data.446 = extractvalue {ptr, ptr} %fat.434, 0
  %a.bounds.447 = extractvalue {ptr, ptr} %fat.437, 1
  %a1.first.addr.448 = getelementptr inbounds i32, ptr %a.bounds.447, i32 0
  %a1.first.449 = load i32, ptr %a1.first.addr.448
  %a1.last.addr.450 = getelementptr inbounds i32, ptr %a.bounds.447, i32 1
  %a1.last.451 = load i32, ptr %a1.last.addr.450
  %a.data.452 = extractvalue {ptr, ptr} %fat.437, 0
  %a.bounds.453 = extractvalue {ptr, ptr} %fat.440, 1
  %a1.first.addr.454 = getelementptr inbounds i32, ptr %a.bounds.453, i32 0
  %a1.first.455 = load i32, ptr %a1.first.addr.454
  %a1.last.addr.456 = getelementptr inbounds i32, ptr %a.bounds.453, i32 1
  %a1.last.457 = load i32, ptr %a1.last.addr.456
  %a.data.458 = extractvalue {ptr, ptr} %fat.440, 0
  %t459 = sext i32 %a1.first.443 to i64
  %t460 = sext i32 %a1.last.445 to i64
  %t461 = sub i64 %t460, %t459
  %t462 = add i64 %t461, 1
  %t463 = icmp sgt i64 %t459, %t460
  %t464 = select i1 %t463, i64 0, i64 %t462
  %t465 = sext i32 %a1.first.449 to i64
  %t466 = sext i32 %a1.last.451 to i64
  %t467 = sub i64 %t466, %t465
  %t468 = add i64 %t467, 1
  %t469 = icmp sgt i64 %t465, %t466
  %t470 = select i1 %t469, i64 0, i64 %t468
  %t471 = add i64 %t464, %t470
  %t472 = sext i32 %a1.first.455 to i64
  %t473 = sext i32 %a1.last.457 to i64
  %t474 = sub i64 %t473, %t472
  %t475 = add i64 %t474, 1
  %t476 = icmp sgt i64 %t472, %t473
  %t477 = select i1 %t476, i64 0, i64 %t475
  %t478 = add i64 %t471, %t477
  %t479 = icmp eq i64 %t464, 0
  %t480 = select i1 %t479, i32 %a1.first.449, i32 %a1.first.443  ; result low (null-left → right's low)
  %t481 = icmp eq i64 %t471, 0
  %t482 = select i1 %t481, i32 %a1.first.455, i32 %t480  ; result low (null-left → right's low)
  %t483 = sext i32 %t482 to i64
  %t484 = add i64 %t483, %t478
  %t485 = sub i64 %t484, 1  ; low + total_len - 1
  %t486 = sext i32 %a1.last.457 to i64
  %t487 = select i1 %t481, i64 %t486, i64 %t485  ; result high (null-left → right's high)
  %t488 = icmp ne i64 %t478, 0
  %t490 = sext i32 2147483647 to i64
  %t491 = icmp sgt i64 %t487, %t490
  %t492 = and i1 %t491, %t488  ; upper-bound check (non-null result)
  br i1 %t492, label %L375, label %L376, !prof !0
L375:
  %t493 = ptrtoint ptr @__exc.constraint_error to i64
  %t494 = inttoptr i64 %t493 to ptr
  store ptr %t494, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t495 = load ptr, ptr @__pending_detail
  store ptr %t495, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L339
L376:
  %a.block.bytes.496 = add i64 %t478, 8  ; bounds and elements together
  %a.bounds.497 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.496)
          to label %L377 unwind label %L340
L377:
  %a.data.498 = getelementptr i8, ptr %a.bounds.497, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.498, ptr %a.data.446, i64 %t464, i1 false)
  %t499 = getelementptr i8, ptr %a.data.498, i64 %t464
  call void @llvm.memcpy.p0.p0.i64(ptr %t499, ptr %a.data.452, i64 %t470, i1 false)
  %t500 = add i64 %t464, %t470  ; past operand 2
  %t501 = getelementptr i8, ptr %a.data.498, i64 %t500
  call void @llvm.memcpy.p0.p0.i64(ptr %t501, ptr %a.data.458, i64 %t477, i1 false)
  %t502 = trunc i64 %t487 to i32
  %a1.first.addr.503 = getelementptr inbounds i32, ptr %a.bounds.497, i32 0
  store i32 %t482, ptr %a1.first.addr.503
  %a1.last.addr.504 = getelementptr inbounds i32, ptr %a.bounds.497, i32 1
  store i32 %t502, ptr %a1.last.addr.504
  %fat.data.505 = insertvalue {ptr, ptr} undef, ptr %a.data.498, 0
  %fat.506 = insertvalue {ptr, ptr} %fat.data.505, ptr %a.bounds.497, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t430, ptr %totals_s15111, {ptr, ptr} %fat.506)
          to label %L378 unwind label %L340
L378:
  ; [forum_pages.adb:291:7]
  ; CALL Add_Statement_Rows
  ; apply Add_Statement_Rows (procedure)
  %t508 = getelementptr [6 x i8], ptr @.str71, i64 0, i64 0
  %fat.data.509 = insertvalue {ptr, ptr} undef, ptr %t508, 0
  %fat.510 = insertvalue {ptr, ptr} %fat.data.509, ptr @.bnd71, 1
  invoke void @forum_pages__add_statement_rows_s2286823457(ptr %data_s15106, {ptr, ptr} %fat.510, ptr %totals_s15111, i32 0)
          to label %L379 unwind label %L340
L379:
  ; [forum_pages.adb:292:7]
  ; CALL Render_Page
  ; apply Render_Page (procedure)
  %t515 = getelementptr [5 x i8], ptr @.str72, i64 0, i64 0
  %fat.data.516 = insertvalue {ptr, ptr} undef, ptr %t515, 0
  %fat.517 = insertvalue {ptr, ptr} %fat.data.516, ptr @.bnd72, 1
  invoke void @forum_pages__render_page_s3206373324(ptr %response_s15104, ptr %session_s15105, {ptr, ptr} %fat.517, ptr %data_s15106, i16 200)
          to label %L380 unwind label %L340
L380:
  br label %L381
L340:
  %t520 = landingpad { ptr, i32 }
          cleanup
  br label %L339
L338:
  %t521 = call i64 @__ada_current_exception()
  %t522 = load ptr, ptr @__reported_detail
  %t523 = call ptr @__ada_master_current()
  store ptr %t523, ptr %t524
  br label %L382
L384:
  %t525 = load ptr, ptr %t524
  call void @__ada_master_unwind(ptr %t525)
  br label %L383
L382:
  br label %L386
L386:
  %t526 = load i32, ptr %t7
  switch i32 %t526, label %L387 [ i32 1, label %L388 i32 2, label %L389 i32 3, label %L390 i32 4, label %L391 i32 5, label %L392 ]
L392:
  store i32 4, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %totals_s15111)
          to label %L393 unwind label %L385
L393:
  br label %L386
L391:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %boards_s15110)
          to label %L394 unwind label %L385
L394:
  br label %L386
L390:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %categories_s15109)
          to label %L395 unwind label %L385
L395:
  br label %L386
L389:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15106)
          to label %L396 unwind label %L385
L396:
  br label %L386
L388:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15105)
          to label %L397 unwind label %L385
L397:
  br label %L386
L385:
  %t537 = landingpad { ptr, i32 }
          cleanup
  br label %L384
L383:
  store i8 1, ptr @__finalize_failed
  br label %L386
L387:
  %t538 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t539 = icmp ne i8 %t538, 0
  br i1 %t539, label %L398, label %L399, !prof !0
L398:
  br label %L400
L400:
  %t540 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t540)  ; a Finalize propagated an exception
  unreachable
L399:
  store ptr %t522, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t521)  ; propagates after finalization
  unreachable
L381:
  %t541 = call ptr @__ada_master_current()
  store ptr %t541, ptr %t542
  br label %L401
L403:
  %t543 = load ptr, ptr %t542
  call void @__ada_master_unwind(ptr %t543)
  br label %L402
L401:
  br label %L405
L405:
  %t544 = load i32, ptr %t7
  switch i32 %t544, label %L406 [ i32 1, label %L407 i32 2, label %L408 i32 3, label %L409 i32 4, label %L410 i32 5, label %L411 ]
L411:
  store i32 4, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %totals_s15111)
          to label %L412 unwind label %L404
L412:
  br label %L405
L410:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %boards_s15110)
          to label %L413 unwind label %L404
L413:
  br label %L405
L409:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %categories_s15109)
          to label %L414 unwind label %L404
L414:
  br label %L405
L408:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15106)
          to label %L415 unwind label %L404
L415:
  br label %L405
L407:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15105)
          to label %L416 unwind label %L404
L416:
  br label %L405
L404:
  %t555 = landingpad { ptr, i32 }
          cleanup
  br label %L403
L402:
  store i8 1, ptr @__finalize_failed
  br label %L405
L406:
  %t556 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t557 = icmp ne i8 %t556, 0
  br i1 %t557, label %L417, label %L418, !prof !0
L417:
  br label %L400  ; a Finalize propagated an exception
L418:
  %ss.mark.held.558 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.558)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Show_Board
  ; [forum_pages.adb:295:4]
; ============================================================
define void @forum_pages__show_board_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15115 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %id_s15116 = alloca i64
  %db__renamed_addr_s15117 = alloca ptr  ; renamed address slot
  %t31 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %data_s15119 = alloca [28 x i8], align 8  ; record type
  %board_s15120 = alloca [13 x i8], align 8  ; record type
  %topics_s15121 = alloca [13 x i8], align 8  ; record type
  %page_s15122 = alloca i32
  %t104 = alloca ptr
  %t493 = alloca ptr
  %t509 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L420, label %L419, !prof !1  ; stack extent probe
L419:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L420
L420:
  %request_s15113 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15114 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L421
L423:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L422
L421:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L425
L427:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L426
L425:
  ; [forum_pages.adb:296:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15113)
          to label %L429 unwind label %L428
L429:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15115, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L430
L428:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L427
L426:
  br label %L423  ; reraise into the enclosing frame
L430:
  ; [forum_pages.adb:297:7]
  ; CONST Id : i64
  ; apply Integer_Parameter (function)
  %t23 = getelementptr [2 x i8], ptr @.str73, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd73, 1
  %t26 = add i32 0, 0
  %t27 = sext i32 %t26 to i64
  %t28 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15113, {ptr, ptr} %fat, i64 %t27)
          to label %L431 unwind label %L424
L431:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t28, ptr %id_s15116
  ; apply Worker_Database (function)
  %t30 = add i32 1, 0  ; static level of the master in hand
  store i32 %t30, ptr %t31
  %t32 = getelementptr i8, ptr %t31, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t32  ; nothing handed over yet
  %t33 = add i32 1, 0  ; static level of the master in hand
  %t34 = add i32 %t33, 1  ; the callee's activation level
  %t35 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15113, i32 %t34, ptr %t31)
          to label %L432 unwind label %L424
L432:
  %t36 = load i32, ptr %t31  ; the level of the value it returned
  %t37 = getelementptr i8, ptr %t31, i64 8  ; the coextensions a result hands over
  %t38 = load i64, ptr %t37  ; the coextensions it handed over
  %t39 = getelementptr i8, ptr %t35, i64 0  ; field
  %t40 = load ptr, ptr %t39  ; .Element
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L433, label %L434, !prof !0
L433:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  %t43 = inttoptr i64 %t42 to ptr
  store ptr %t43, ptr @__current_exception  ; access check (null dereference)
  %t44 = load ptr, ptr @__pending_detail
  store ptr %t44, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L434:
  store ptr %t40, ptr %db__renamed_addr_s15117
  ; [forum_pages.adb:299:7]
  ; VAR Data : ptr
  %t45 = getelementptr i8, ptr %data_s15119, i64 0
  call void @llvm.memset.p0.i64(ptr %t45, i8 0, i64 28, i1 false)  ; cleared
  %t46 = getelementptr i8, ptr %data_s15119, i64 0
  %t47 = add i32 0, 0
  %t50 = icmp sge i32 %t47, 0
  %t51 = icmp sle i32 %t47, 2147483647
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L436, label %L435, !prof !1
L435:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; bound check
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L436:
  %t56 = getelementptr i8, ptr %t46, i64 20  ; Total default
  store i32 %t47, ptr %t56
  %t58 = getelementptr i8, ptr %t46, i64 24  ; Scope_Total default
  store i32 0, ptr %t58
  %t59 = getelementptr i8, ptr %t46, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t59  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s15119)
          to label %L437 unwind label %L424
L437:
  store i32 2, ptr %t7
  ; [forum_pages.adb:300:7]
  ; VAR Board : ptr
  %t61 = getelementptr i8, ptr %board_s15120, i64 0
  call void @llvm.memset.p0.i64(ptr %t61, i8 0, i64 13, i1 false)  ; cleared
  %t62 = getelementptr i8, ptr %board_s15120, i64 0
  %t64 = getelementptr i8, ptr %t62, i64 4  ; Handle default
  store i64 0, ptr %t64
  %t66 = getelementptr i8, ptr %t62, i64 12  ; Has_Row default
  store i8 0, ptr %t66
  invoke void @sparrow__sqlite__statement.initialize(ptr %board_s15120)
          to label %L438 unwind label %L424
L438:
  store i32 3, ptr %t7
  ; [forum_pages.adb:301:7]
  ; VAR Topics : ptr
  %t68 = getelementptr i8, ptr %topics_s15121, i64 0
  call void @llvm.memset.p0.i64(ptr %t68, i8 0, i64 13, i1 false)  ; cleared
  %t69 = getelementptr i8, ptr %topics_s15121, i64 0
  %t71 = getelementptr i8, ptr %t69, i64 4  ; Handle default
  store i64 0, ptr %t71
  %t73 = getelementptr i8, ptr %t69, i64 12  ; Has_Row default
  store i8 0, ptr %t73
  invoke void @sparrow__sqlite__statement.initialize(ptr %topics_s15121)
          to label %L439 unwind label %L424
L439:
  store i32 4, ptr %t7
  ; [forum_pages.adb:302:7]
  ; VAR Page : i32
  ; [forum_pages.adb:304:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t75 = load ptr, ptr %db__renamed_addr_s15117  ; renamed address
  %t77 = getelementptr [50 x i8], ptr @.str74, i64 0, i64 0
  %fat.data.78 = insertvalue {ptr, ptr} undef, ptr %t77, 0
  %fat.79 = insertvalue {ptr, ptr} %fat.data.78, ptr @.bnd74, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t75, ptr %board_s15120, {ptr, ptr} %fat.79)
          to label %L440 unwind label %L424
L440:
  ; [forum_pages.adb:305:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t81 = add i32 0, 1
  %t84 = icmp sge i32 %t81, 1
  %t85 = icmp sle i32 %t81, 2147483647
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L442, label %L441, !prof !1
L441:
  %t87 = ptrtoint ptr @__exc.constraint_error to i64
  %t88 = inttoptr i64 %t87 to ptr
  store ptr %t88, ptr @__current_exception  ; bound check
  %t89 = load ptr, ptr @__pending_detail
  store ptr %t89, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L442:
  %t90 = load i64, ptr %id_s15116
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %board_s15120, i32 %t81, i64 %t90)
          to label %L443 unwind label %L424
L443:
  ; [forum_pages.adb:306:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t92 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %board_s15120)
          to label %L445 unwind label %L424
L445:
  %t94 = icmp ne i8 %t92, 0
  %t95 = xor i1 %t94, 1
  %t93 = zext i1 %t95 to i8
  %t96 = icmp ne i8 %t93, 0
  br i1 %t96, label %L446, label %L447  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L446:
  ; [forum_pages.adb:307:10]
  ; CALL Send
  ; apply Send (procedure)
  %t99 = getelementptr [23 x i8], ptr @.str75, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd75, 1
  %t102 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s15114, i16 404, {ptr, ptr} %fat.101, {ptr, ptr} %t102)
          to label %L448 unwind label %L424
L448:
  ; [forum_pages.adb:308:10]
  ; RETURN from Show_Board
  %t103 = call ptr @__ada_master_current()
  store ptr %t103, ptr %t104
  br label %L449
L451:
  %t105 = load ptr, ptr %t104
  call void @__ada_master_unwind(ptr %t105)
  br label %L450
L449:
  br label %L453
L453:
  %t106 = load i32, ptr %t7
  switch i32 %t106, label %L454 [ i32 1, label %L455 i32 2, label %L456 i32 3, label %L457 i32 4, label %L458 ]
L458:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %topics_s15121)
          to label %L459 unwind label %L452
L459:
  br label %L453
L457:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %board_s15120)
          to label %L460 unwind label %L452
L460:
  br label %L453
L456:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15119)
          to label %L461 unwind label %L452
L461:
  br label %L453
L455:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15115)
          to label %L462 unwind label %L452
L462:
  br label %L453
L452:
  %t115 = landingpad { ptr, i32 }
          cleanup
  br label %L451
L450:
  store i8 1, ptr @__finalize_failed
  br label %L453
L454:
  %t116 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t117 = icmp ne i8 %t116, 0
  br i1 %t117, label %L463, label %L464, !prof !0
L463:
  %t118 = ptrtoint ptr @__exc.program_error to i64
  %t119 = inttoptr i64 %t118 to ptr
  store ptr %t119, ptr @__current_exception  ; a Finalize propagated an exception
  %t120 = load ptr, ptr @__pending_detail
  store ptr %t120, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L464:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L447:
  br label %L444
  ; -- END IF
L444:
  ; [forum_pages.adb:310:7]
  ; CALL Set
  ; apply Set (procedure)
  %t123 = getelementptr [8 x i8], ptr @.str76, i64 0, i64 0
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %t123, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr @.bnd76, 1
  %t126 = load i64, ptr %id_s15116
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15119, {ptr, ptr} %fat.125, i64 %t126, i32 0)
          to label %L465 unwind label %L424
L465:
  ; [forum_pages.adb:311:7]
  ; CALL Set
  ; apply Set (procedure)
  %t129 = getelementptr [5 x i8], ptr @.str77, i64 0, i64 0
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %t129, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr @.bnd77, 1
  ; apply Text (function)
  %t133 = getelementptr [4 x i8], ptr @.str78, i64 0, i64 0
  %fat.data.134 = insertvalue {ptr, ptr} undef, ptr %t133, 0
  %fat.135 = insertvalue {ptr, ptr} %fat.data.134, ptr @.bnd78, 1
  %t136 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %board_s15120, {ptr, ptr} %fat.135)
          to label %L466 unwind label %L424
L466:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15119, {ptr, ptr} %fat.131, {ptr, ptr} %t136, i32 0)
          to label %L467 unwind label %L424
L467:
  ; [forum_pages.adb:312:7]
  ; CALL Set
  ; apply Set (procedure)
  %t139 = getelementptr [11 x i8], ptr @.str79, i64 0, i64 0
  %fat.data.140 = insertvalue {ptr, ptr} undef, ptr %t139, 0
  %fat.141 = insertvalue {ptr, ptr} %fat.data.140, ptr @.bnd79, 1
  ; apply Text (function)
  %t143 = getelementptr [11 x i8], ptr @.str80, i64 0, i64 0
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr @.bnd80, 1
  %t146 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %board_s15120, {ptr, ptr} %fat.145)
          to label %L468 unwind label %L424
L468:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15119, {ptr, ptr} %fat.141, {ptr, ptr} %t146, i32 0)
          to label %L469 unwind label %L424
L469:
  ; [forum_pages.adb:313:7]
  ; ASSIGN Page :=
  ; apply Paged (function)
  ; apply Count_Of (function)
  %t150 = load ptr, ptr %db__renamed_addr_s15117  ; renamed address
  %t151 = getelementptr [45 x i8], ptr @.str81, i64 0, i64 0
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd81, 1
  %t154 = load i64, ptr %id_s15116
  %t155 = invoke i32 @forum_pages__count_of_s2359119987(ptr %t150, {ptr, ptr} %fat.153, i64 %t154)
          to label %L470 unwind label %L424
L470:
  %t159 = icmp sge i32 25, 1
  %t160 = icmp sle i32 25, 2147483647
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L472, label %L471, !prof !1
L471:
  %t162 = ptrtoint ptr @__exc.constraint_error to i64
  %t163 = inttoptr i64 %t162 to ptr
  store ptr %t163, ptr @__current_exception  ; bound check
  %t164 = load ptr, ptr @__pending_detail
  store ptr %t164, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L472:
  %t165 = invoke i32 @forum_pages__paged_s2168400018(ptr %request_s15113, ptr %data_s15119, i32 %t155, i32 25)
          to label %L473 unwind label %L424
L473:
  store i32 %t165, ptr %page_s15122  ; assignment
  ; [forum_pages.adb:316:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t167 = load ptr, ptr %db__renamed_addr_s15117  ; renamed address
  %t169 = getelementptr [78 x i8], ptr @.str82, i64 0, i64 0
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %t169, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr @.bnd82, 1
  %t172 = getelementptr [71 x i8], ptr @.str83, i64 0, i64 0
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %t172, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr @.bnd83, 1
  %t175 = getelementptr [74 x i8], ptr @.str84, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd84, 1
  %t178 = getelementptr [53 x i8], ptr @.str85, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd85, 1
  %t181 = getelementptr [15 x i8], ptr @.str86, i64 0, i64 0
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %t181, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr @.bnd86, 1
  ; apply Page_Holding (function)
  %t184 = getelementptr [8 x i8], ptr @.str87, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd87, 1
  %t187 = invoke {ptr, ptr} @forum_pages__page_holding_s2511072277({ptr, ptr} %fat.186)
          to label %L474 unwind label %L424
L474:
  %t188 = getelementptr [45 x i8], ptr @.str88, i64 0, i64 0
  %fat.data.189 = insertvalue {ptr, ptr} undef, ptr %t188, 0
  %fat.190 = insertvalue {ptr, ptr} %fat.data.189, ptr @.bnd88, 1
  %t191 = getelementptr [16 x i8], ptr @.str89, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd89, 1
  %t194 = getelementptr [45 x i8], ptr @.str90, i64 0, i64 0
  %fat.data.195 = insertvalue {ptr, ptr} undef, ptr %t194, 0
  %fat.196 = insertvalue {ptr, ptr} %fat.data.195, ptr @.bnd90, 1
  %t197 = getelementptr [78 x i8], ptr @.str91, i64 0, i64 0
  %fat.data.198 = insertvalue {ptr, ptr} undef, ptr %t197, 0
  %fat.199 = insertvalue {ptr, ptr} %fat.data.198, ptr @.bnd91, 1
  %t200 = getelementptr [40 x i8], ptr @.str92, i64 0, i64 0
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %t200, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr @.bnd92, 1
  %t203 = getelementptr [75 x i8], ptr @.str93, i64 0, i64 0
  %fat.data.204 = insertvalue {ptr, ptr} undef, ptr %t203, 0
  %fat.205 = insertvalue {ptr, ptr} %fat.data.204, ptr @.bnd93, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.171, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.171, 0
  %a.bounds.212 = extractvalue {ptr, ptr} %fat.174, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %a.data.217 = extractvalue {ptr, ptr} %fat.174, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %fat.177, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %a.data.223 = extractvalue {ptr, ptr} %fat.177, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %fat.180, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %a.data.229 = extractvalue {ptr, ptr} %fat.180, 0
  %a.bounds.230 = extractvalue {ptr, ptr} %fat.183, 1
  %a1.first.addr.231 = getelementptr inbounds i32, ptr %a.bounds.230, i32 0
  %a1.first.232 = load i32, ptr %a1.first.addr.231
  %a1.last.addr.233 = getelementptr inbounds i32, ptr %a.bounds.230, i32 1
  %a1.last.234 = load i32, ptr %a1.last.addr.233
  %a.data.235 = extractvalue {ptr, ptr} %fat.183, 0
  %a.bounds.236 = extractvalue {ptr, ptr} %t187, 1
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 0
  %a1.first.238 = load i32, ptr %a1.first.addr.237
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.236, i32 1
  %a1.last.240 = load i32, ptr %a1.last.addr.239
  %a.data.241 = extractvalue {ptr, ptr} %t187, 0
  %a.bounds.242 = extractvalue {ptr, ptr} %fat.190, 1
  %a1.first.addr.243 = getelementptr inbounds i32, ptr %a.bounds.242, i32 0
  %a1.first.244 = load i32, ptr %a1.first.addr.243
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %a.bounds.242, i32 1
  %a1.last.246 = load i32, ptr %a1.last.addr.245
  %a.data.247 = extractvalue {ptr, ptr} %fat.190, 0
  %a.bounds.248 = extractvalue {ptr, ptr} %fat.193, 1
  %a1.first.addr.249 = getelementptr inbounds i32, ptr %a.bounds.248, i32 0
  %a1.first.250 = load i32, ptr %a1.first.addr.249
  %a1.last.addr.251 = getelementptr inbounds i32, ptr %a.bounds.248, i32 1
  %a1.last.252 = load i32, ptr %a1.last.addr.251
  %a.data.253 = extractvalue {ptr, ptr} %fat.193, 0
  %a.bounds.254 = extractvalue {ptr, ptr} %fat.196, 1
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.254, i32 0
  %a1.first.256 = load i32, ptr %a1.first.addr.255
  %a1.last.addr.257 = getelementptr inbounds i32, ptr %a.bounds.254, i32 1
  %a1.last.258 = load i32, ptr %a1.last.addr.257
  %a.data.259 = extractvalue {ptr, ptr} %fat.196, 0
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.199, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %a.data.265 = extractvalue {ptr, ptr} %fat.199, 0
  %a.bounds.266 = extractvalue {ptr, ptr} %fat.202, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %a.data.271 = extractvalue {ptr, ptr} %fat.202, 0
  %a.bounds.272 = extractvalue {ptr, ptr} %fat.205, 1
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  %a1.first.274 = load i32, ptr %a1.first.addr.273
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  %a1.last.276 = load i32, ptr %a1.last.addr.275
  %a.data.277 = extractvalue {ptr, ptr} %fat.205, 0
  %t278 = sext i32 %a1.first to i64
  %t279 = sext i32 %a1.last to i64
  %t280 = sub i64 %t279, %t278
  %t281 = add i64 %t280, 1
  %t282 = icmp sgt i64 %t278, %t279
  %t283 = select i1 %t282, i64 0, i64 %t281
  %t284 = sext i32 %a1.first.214 to i64
  %t285 = sext i32 %a1.last.216 to i64
  %t286 = sub i64 %t285, %t284
  %t287 = add i64 %t286, 1
  %t288 = icmp sgt i64 %t284, %t285
  %t289 = select i1 %t288, i64 0, i64 %t287
  %t290 = add i64 %t283, %t289
  %t291 = sext i32 %a1.first.220 to i64
  %t292 = sext i32 %a1.last.222 to i64
  %t293 = sub i64 %t292, %t291
  %t294 = add i64 %t293, 1
  %t295 = icmp sgt i64 %t291, %t292
  %t296 = select i1 %t295, i64 0, i64 %t294
  %t297 = add i64 %t290, %t296
  %t298 = sext i32 %a1.first.226 to i64
  %t299 = sext i32 %a1.last.228 to i64
  %t300 = sub i64 %t299, %t298
  %t301 = add i64 %t300, 1
  %t302 = icmp sgt i64 %t298, %t299
  %t303 = select i1 %t302, i64 0, i64 %t301
  %t304 = add i64 %t297, %t303
  %t305 = sext i32 %a1.first.232 to i64
  %t306 = sext i32 %a1.last.234 to i64
  %t307 = sub i64 %t306, %t305
  %t308 = add i64 %t307, 1
  %t309 = icmp sgt i64 %t305, %t306
  %t310 = select i1 %t309, i64 0, i64 %t308
  %t311 = add i64 %t304, %t310
  %t312 = sext i32 %a1.first.238 to i64
  %t313 = sext i32 %a1.last.240 to i64
  %t314 = sub i64 %t313, %t312
  %t315 = add i64 %t314, 1
  %t316 = icmp sgt i64 %t312, %t313
  %t317 = select i1 %t316, i64 0, i64 %t315
  %t318 = add i64 %t311, %t317
  %t319 = sext i32 %a1.first.244 to i64
  %t320 = sext i32 %a1.last.246 to i64
  %t321 = sub i64 %t320, %t319
  %t322 = add i64 %t321, 1
  %t323 = icmp sgt i64 %t319, %t320
  %t324 = select i1 %t323, i64 0, i64 %t322
  %t325 = add i64 %t318, %t324
  %t326 = sext i32 %a1.first.250 to i64
  %t327 = sext i32 %a1.last.252 to i64
  %t328 = sub i64 %t327, %t326
  %t329 = add i64 %t328, 1
  %t330 = icmp sgt i64 %t326, %t327
  %t331 = select i1 %t330, i64 0, i64 %t329
  %t332 = add i64 %t325, %t331
  %t333 = sext i32 %a1.first.256 to i64
  %t334 = sext i32 %a1.last.258 to i64
  %t335 = sub i64 %t334, %t333
  %t336 = add i64 %t335, 1
  %t337 = icmp sgt i64 %t333, %t334
  %t338 = select i1 %t337, i64 0, i64 %t336
  %t339 = add i64 %t332, %t338
  %t340 = sext i32 %a1.first.262 to i64
  %t341 = sext i32 %a1.last.264 to i64
  %t342 = sub i64 %t341, %t340
  %t343 = add i64 %t342, 1
  %t344 = icmp sgt i64 %t340, %t341
  %t345 = select i1 %t344, i64 0, i64 %t343
  %t346 = add i64 %t339, %t345
  %t347 = sext i32 %a1.first.268 to i64
  %t348 = sext i32 %a1.last.270 to i64
  %t349 = sub i64 %t348, %t347
  %t350 = add i64 %t349, 1
  %t351 = icmp sgt i64 %t347, %t348
  %t352 = select i1 %t351, i64 0, i64 %t350
  %t353 = add i64 %t346, %t352
  %t354 = sext i32 %a1.first.274 to i64
  %t355 = sext i32 %a1.last.276 to i64
  %t356 = sub i64 %t355, %t354
  %t357 = add i64 %t356, 1
  %t358 = icmp sgt i64 %t354, %t355
  %t359 = select i1 %t358, i64 0, i64 %t357
  %t360 = add i64 %t353, %t359
  %t361 = icmp eq i64 %t283, 0
  %t362 = select i1 %t361, i32 %a1.first.214, i32 %a1.first  ; result low (null-left → right's low)
  %t363 = icmp eq i64 %t290, 0
  %t364 = select i1 %t363, i32 %a1.first.220, i32 %t362  ; result low (null-left → right's low)
  %t365 = icmp eq i64 %t297, 0
  %t366 = select i1 %t365, i32 %a1.first.226, i32 %t364  ; result low (null-left → right's low)
  %t367 = icmp eq i64 %t304, 0
  %t368 = select i1 %t367, i32 %a1.first.232, i32 %t366  ; result low (null-left → right's low)
  %t369 = icmp eq i64 %t311, 0
  %t370 = select i1 %t369, i32 %a1.first.238, i32 %t368  ; result low (null-left → right's low)
  %t371 = icmp eq i64 %t318, 0
  %t372 = select i1 %t371, i32 %a1.first.244, i32 %t370  ; result low (null-left → right's low)
  %t373 = icmp eq i64 %t325, 0
  %t374 = select i1 %t373, i32 %a1.first.250, i32 %t372  ; result low (null-left → right's low)
  %t375 = icmp eq i64 %t332, 0
  %t376 = select i1 %t375, i32 %a1.first.256, i32 %t374  ; result low (null-left → right's low)
  %t377 = icmp eq i64 %t339, 0
  %t378 = select i1 %t377, i32 %a1.first.262, i32 %t376  ; result low (null-left → right's low)
  %t379 = icmp eq i64 %t346, 0
  %t380 = select i1 %t379, i32 %a1.first.268, i32 %t378  ; result low (null-left → right's low)
  %t381 = icmp eq i64 %t353, 0
  %t382 = select i1 %t381, i32 %a1.first.274, i32 %t380  ; result low (null-left → right's low)
  %t383 = sext i32 %t382 to i64
  %t384 = add i64 %t383, %t360
  %t385 = sub i64 %t384, 1  ; low + total_len - 1
  %t386 = sext i32 %a1.last.276 to i64
  %t387 = select i1 %t381, i64 %t386, i64 %t385  ; result high (null-left → right's high)
  %t388 = icmp ne i64 %t360, 0
  %t390 = sext i32 2147483647 to i64
  %t391 = icmp sgt i64 %t387, %t390
  %t392 = and i1 %t391, %t388  ; upper-bound check (non-null result)
  br i1 %t392, label %L475, label %L476, !prof !0
L475:
  %t393 = ptrtoint ptr @__exc.constraint_error to i64
  %t394 = inttoptr i64 %t393 to ptr
  store ptr %t394, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t395 = load ptr, ptr @__pending_detail
  store ptr %t395, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L476:
  %a.block.bytes = add i64 %t360, 8  ; bounds and elements together
  %a.bounds.397 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L477 unwind label %L424
L477:
  %a.data.398 = getelementptr i8, ptr %a.bounds.397, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.398, ptr %a.data, i64 %t283, i1 false)
  %t399 = getelementptr i8, ptr %a.data.398, i64 %t283
  call void @llvm.memcpy.p0.p0.i64(ptr %t399, ptr %a.data.217, i64 %t289, i1 false)
  %t400 = add i64 %t283, %t289  ; past operand 2
  %t401 = getelementptr i8, ptr %a.data.398, i64 %t400
  call void @llvm.memcpy.p0.p0.i64(ptr %t401, ptr %a.data.223, i64 %t296, i1 false)
  %t402 = add i64 %t400, %t296  ; past operand 3
  %t403 = getelementptr i8, ptr %a.data.398, i64 %t402
  call void @llvm.memcpy.p0.p0.i64(ptr %t403, ptr %a.data.229, i64 %t303, i1 false)
  %t404 = add i64 %t402, %t303  ; past operand 4
  %t405 = getelementptr i8, ptr %a.data.398, i64 %t404
  call void @llvm.memcpy.p0.p0.i64(ptr %t405, ptr %a.data.235, i64 %t310, i1 false)
  %t406 = add i64 %t404, %t310  ; past operand 5
  %t407 = getelementptr i8, ptr %a.data.398, i64 %t406
  call void @llvm.memcpy.p0.p0.i64(ptr %t407, ptr %a.data.241, i64 %t317, i1 false)
  %t408 = add i64 %t406, %t317  ; past operand 6
  %t409 = getelementptr i8, ptr %a.data.398, i64 %t408
  call void @llvm.memcpy.p0.p0.i64(ptr %t409, ptr %a.data.247, i64 %t324, i1 false)
  %t410 = add i64 %t408, %t324  ; past operand 7
  %t411 = getelementptr i8, ptr %a.data.398, i64 %t410
  call void @llvm.memcpy.p0.p0.i64(ptr %t411, ptr %a.data.253, i64 %t331, i1 false)
  %t412 = add i64 %t410, %t331  ; past operand 8
  %t413 = getelementptr i8, ptr %a.data.398, i64 %t412
  call void @llvm.memcpy.p0.p0.i64(ptr %t413, ptr %a.data.259, i64 %t338, i1 false)
  %t414 = add i64 %t412, %t338  ; past operand 9
  %t415 = getelementptr i8, ptr %a.data.398, i64 %t414
  call void @llvm.memcpy.p0.p0.i64(ptr %t415, ptr %a.data.265, i64 %t345, i1 false)
  %t416 = add i64 %t414, %t345  ; past operand 10
  %t417 = getelementptr i8, ptr %a.data.398, i64 %t416
  call void @llvm.memcpy.p0.p0.i64(ptr %t417, ptr %a.data.271, i64 %t352, i1 false)
  %t418 = add i64 %t416, %t352  ; past operand 11
  %t419 = getelementptr i8, ptr %a.data.398, i64 %t418
  call void @llvm.memcpy.p0.p0.i64(ptr %t419, ptr %a.data.277, i64 %t359, i1 false)
  %t420 = trunc i64 %t387 to i32
  %a1.first.addr.421 = getelementptr inbounds i32, ptr %a.bounds.397, i32 0
  store i32 %t382, ptr %a1.first.addr.421
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %a.bounds.397, i32 1
  store i32 %t420, ptr %a1.last.addr.422
  %fat.data.423 = insertvalue {ptr, ptr} undef, ptr %a.data.398, 0
  %fat.424 = insertvalue {ptr, ptr} %fat.data.423, ptr %a.bounds.397, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t167, ptr %topics_s15121, {ptr, ptr} %fat.424)
          to label %L478 unwind label %L424
L478:
  ; [forum_pages.adb:327:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t426 = add i32 0, 1
  %t429 = icmp sge i32 %t426, 1
  %t430 = icmp sle i32 %t426, 2147483647
  %t431 = and i1 %t429, %t430
  br i1 %t431, label %L480, label %L479, !prof !1
L479:
  %t432 = ptrtoint ptr @__exc.constraint_error to i64
  %t433 = inttoptr i64 %t432 to ptr
  store ptr %t433, ptr @__current_exception  ; bound check
  %t434 = load ptr, ptr @__pending_detail
  store ptr %t434, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L480:
  %t435 = load i64, ptr %id_s15116
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %topics_s15121, i32 %t426, i64 %t435)
          to label %L481 unwind label %L424
L481:
  ; [forum_pages.adb:328:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t437 = add i32 0, 2
  %t440 = icmp sge i32 %t437, 1
  %t441 = icmp sle i32 %t437, 2147483647
  %t442 = and i1 %t440, %t441
  br i1 %t442, label %L483, label %L482, !prof !1
L482:
  %t443 = ptrtoint ptr @__exc.constraint_error to i64
  %t444 = inttoptr i64 %t443 to ptr
  store ptr %t444, ptr @__current_exception  ; bound check
  %t445 = load ptr, ptr @__pending_detail
  store ptr %t445, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L483:
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t447 = sext i32 25 to i64
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %topics_s15121, i32 %t437, i64 %t447)
          to label %L484 unwind label %L424
L484:
  ; [forum_pages.adb:329:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t449 = add i32 0, 3
  %t452 = icmp sge i32 %t449, 1
  %t453 = icmp sle i32 %t449, 2147483647
  %t454 = and i1 %t452, %t453
  br i1 %t454, label %L486, label %L485, !prof !1
L485:
  %t455 = ptrtoint ptr @__exc.constraint_error to i64
  %t456 = inttoptr i64 %t455 to ptr
  store ptr %t456, ptr @__current_exception  ; bound check
  %t457 = load ptr, ptr @__pending_detail
  store ptr %t457, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L486:
  ; apply Long (type conversion)
  %t458 = load i32, ptr %page_s15122
  %t459 = add i32 0, 1
  %t461 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t458, i32 %t459)
  %t462 = extractvalue {i32, i1} %t461, 0
  %t463 = extractvalue {i32, i1} %t461, 1
  br i1 %t463, label %L487, label %L488, !prof !0
L487:
  %t464 = ptrtoint ptr @__exc.constraint_error to i64
  %t465 = inttoptr i64 %t464 to ptr
  store ptr %t465, ptr @__current_exception  ; arithmetic overflow
  %t466 = load ptr, ptr @__pending_detail
  store ptr %t466, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L488:
  %t469 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t462, i32 25)
  %t470 = extractvalue {i32, i1} %t469, 0
  %t471 = extractvalue {i32, i1} %t469, 1
  br i1 %t471, label %L489, label %L490, !prof !0
L489:
  %t472 = ptrtoint ptr @__exc.constraint_error to i64
  %t473 = inttoptr i64 %t472 to ptr
  store ptr %t473, ptr @__current_exception  ; arithmetic overflow
  %t474 = load ptr, ptr @__pending_detail
  store ptr %t474, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L423
L490:
  %t475 = sext i32 %t470 to i64
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %topics_s15121, i32 %t449, i64 %t475)
          to label %L491 unwind label %L424
L491:
  ; [forum_pages.adb:330:7]
  ; CALL Add_Statement_Rows
  ; apply Add_Statement_Rows (procedure)
  %t477 = getelementptr [6 x i8], ptr @.str94, i64 0, i64 0
  %fat.data.478 = insertvalue {ptr, ptr} undef, ptr %t477, 0
  %fat.479 = insertvalue {ptr, ptr} %fat.data.478, ptr @.bnd94, 1
  invoke void @forum_pages__add_statement_rows_s2286823457(ptr %data_s15119, {ptr, ptr} %fat.479, ptr %topics_s15121, i32 0)
          to label %L492 unwind label %L424
L492:
  ; [forum_pages.adb:331:7]
  ; CALL Render_Page
  ; apply Render_Page (procedure)
  %t484 = getelementptr [5 x i8], ptr @.str95, i64 0, i64 0
  %fat.data.485 = insertvalue {ptr, ptr} undef, ptr %t484, 0
  %fat.486 = insertvalue {ptr, ptr} %fat.data.485, ptr @.bnd95, 1
  invoke void @forum_pages__render_page_s3206373324(ptr %response_s15114, ptr %session_s15115, {ptr, ptr} %fat.486, ptr %data_s15119, i16 200)
          to label %L493 unwind label %L424
L493:
  br label %L494
L424:
  %t489 = landingpad { ptr, i32 }
          cleanup
  br label %L423
L422:
  %t490 = call i64 @__ada_current_exception()
  %t491 = load ptr, ptr @__reported_detail
  %t492 = call ptr @__ada_master_current()
  store ptr %t492, ptr %t493
  br label %L495
L497:
  %t494 = load ptr, ptr %t493
  call void @__ada_master_unwind(ptr %t494)
  br label %L496
L495:
  br label %L499
L499:
  %t495 = load i32, ptr %t7
  switch i32 %t495, label %L500 [ i32 1, label %L501 i32 2, label %L502 i32 3, label %L503 i32 4, label %L504 ]
L504:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %topics_s15121)
          to label %L505 unwind label %L498
L505:
  br label %L499
L503:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %board_s15120)
          to label %L506 unwind label %L498
L506:
  br label %L499
L502:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15119)
          to label %L507 unwind label %L498
L507:
  br label %L499
L501:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15115)
          to label %L508 unwind label %L498
L508:
  br label %L499
L498:
  %t504 = landingpad { ptr, i32 }
          cleanup
  br label %L497
L496:
  store i8 1, ptr @__finalize_failed
  br label %L499
L500:
  %t505 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t506 = icmp ne i8 %t505, 0
  br i1 %t506, label %L509, label %L510, !prof !0
L509:
  br label %L511
L511:
  %t507 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t507)  ; a Finalize propagated an exception
  unreachable
L510:
  store ptr %t491, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t490)  ; propagates after finalization
  unreachable
L494:
  %t508 = call ptr @__ada_master_current()
  store ptr %t508, ptr %t509
  br label %L512
L514:
  %t510 = load ptr, ptr %t509
  call void @__ada_master_unwind(ptr %t510)
  br label %L513
L512:
  br label %L516
L516:
  %t511 = load i32, ptr %t7
  switch i32 %t511, label %L517 [ i32 1, label %L518 i32 2, label %L519 i32 3, label %L520 i32 4, label %L521 ]
L521:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %topics_s15121)
          to label %L522 unwind label %L515
L522:
  br label %L516
L520:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %board_s15120)
          to label %L523 unwind label %L515
L523:
  br label %L516
L519:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15119)
          to label %L524 unwind label %L515
L524:
  br label %L516
L518:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15115)
          to label %L525 unwind label %L515
L525:
  br label %L516
L515:
  %t520 = landingpad { ptr, i32 }
          cleanup
  br label %L514
L513:
  store i8 1, ptr @__finalize_failed
  br label %L516
L517:
  %t521 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t522 = icmp ne i8 %t521, 0
  br i1 %t522, label %L526, label %L527, !prof !0
L526:
  br label %L511  ; a Finalize propagated an exception
L527:
  %ss.mark.held.523 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.523)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Thread_Page
  ; [forum_pages.adb:336:4]
; ============================================================
define void @forum_pages__thread_page_s2270447715(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1, ptr nonnull noalias dereferenceable(137) %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %error_s15127 = alloca {ptr, ptr}
  %draft_s15128 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %id_s15129 = alloca i64
  %data_s15130 = alloca [28 x i8], align 8  ; record type
  %thread_s15131 = alloca [13 x i8], align 8  ; record type
  %posts_s15132 = alloca [13 x i8], align 8  ; record type
  %quoted_s15133 = alloca [13 x i8], align 8  ; record type
  %db__renamed_addr_s15134 = alloca ptr  ; renamed address slot
  %t57 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %page_s15136 = alloca i32
  %t152 = alloca ptr
  %ss.mark.474 = alloca { ptr, i64, i64 }
  %number_s15137 = alloca i32
  %ss.mark.494 = alloca { ptr, i64, i64 }
  %ss.mark.499 = alloca { ptr, i64, i64 }
  %ss.mark.519 = alloca { ptr, i64, i64 }
  %post_s15138 = alloca i32
  %t861 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t1029 = alloca ptr
  %t1045 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L529, label %L528, !prof !1  ; stack extent probe
L528:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L529
L529:
  %request_s15124 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15125 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %session_s15126 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %error_s15127
  store {ptr, ptr} %p4, ptr %draft_s15128
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L530
L532:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L531
L530:
  ; [forum_pages.adb:343:7]
  ; CONST Id : i64
  ; apply Integer_Parameter (function)
  %t12 = getelementptr [2 x i8], ptr @.str96, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd96, 1
  %t15 = add i32 0, 0
  %t16 = sext i32 %t15 to i64
  %t17 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15124, {ptr, ptr} %fat, i64 %t16)
          to label %L534 unwind label %L533
L534:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t17, ptr %id_s15129
  ; [forum_pages.adb:344:7]
  ; VAR Data : ptr
  %t18 = getelementptr i8, ptr %data_s15130, i64 0
  call void @llvm.memset.p0.i64(ptr %t18, i8 0, i64 28, i1 false)  ; cleared
  %t19 = getelementptr i8, ptr %data_s15130, i64 0
  %t20 = add i32 0, 0
  %t23 = icmp sge i32 %t20, 0
  %t24 = icmp sle i32 %t20, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L536, label %L535, !prof !1
L535:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; bound check
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L536:
  %t29 = getelementptr i8, ptr %t19, i64 20  ; Total default
  store i32 %t20, ptr %t29
  %t31 = getelementptr i8, ptr %t19, i64 24  ; Scope_Total default
  store i32 0, ptr %t31
  %t32 = getelementptr i8, ptr %t19, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t32  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s15130)
          to label %L537 unwind label %L533
L537:
  store i32 1, ptr %t7
  ; [forum_pages.adb:345:7]
  ; VAR Thread : ptr
  %t34 = getelementptr i8, ptr %thread_s15131, i64 0
  call void @llvm.memset.p0.i64(ptr %t34, i8 0, i64 13, i1 false)  ; cleared
  %t35 = getelementptr i8, ptr %thread_s15131, i64 0
  %t37 = getelementptr i8, ptr %t35, i64 4  ; Handle default
  store i64 0, ptr %t37
  %t39 = getelementptr i8, ptr %t35, i64 12  ; Has_Row default
  store i8 0, ptr %t39
  invoke void @sparrow__sqlite__statement.initialize(ptr %thread_s15131)
          to label %L538 unwind label %L533
L538:
  store i32 2, ptr %t7
  ; [forum_pages.adb:346:7]
  ; VAR Posts : ptr
  %t41 = getelementptr i8, ptr %posts_s15132, i64 0
  call void @llvm.memset.p0.i64(ptr %t41, i8 0, i64 13, i1 false)  ; cleared
  %t42 = getelementptr i8, ptr %posts_s15132, i64 0
  %t44 = getelementptr i8, ptr %t42, i64 4  ; Handle default
  store i64 0, ptr %t44
  %t46 = getelementptr i8, ptr %t42, i64 12  ; Has_Row default
  store i8 0, ptr %t46
  invoke void @sparrow__sqlite__statement.initialize(ptr %posts_s15132)
          to label %L539 unwind label %L533
L539:
  store i32 3, ptr %t7
  ; [forum_pages.adb:347:7]
  ; VAR Quoted : ptr
  %t48 = getelementptr i8, ptr %quoted_s15133, i64 0
  call void @llvm.memset.p0.i64(ptr %t48, i8 0, i64 13, i1 false)  ; cleared
  %t49 = getelementptr i8, ptr %quoted_s15133, i64 0
  %t51 = getelementptr i8, ptr %t49, i64 4  ; Handle default
  store i64 0, ptr %t51
  %t53 = getelementptr i8, ptr %t49, i64 12  ; Has_Row default
  store i8 0, ptr %t53
  invoke void @sparrow__sqlite__statement.initialize(ptr %quoted_s15133)
          to label %L540 unwind label %L533
L540:
  store i32 4, ptr %t7
  ; apply Worker_Database (function)
  %t56 = add i32 1, 0  ; static level of the master in hand
  store i32 %t56, ptr %t57
  %t58 = getelementptr i8, ptr %t57, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t58  ; nothing handed over yet
  %t59 = add i32 1, 0  ; static level of the master in hand
  %t60 = add i32 %t59, 1  ; the callee's activation level
  %t61 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15124, i32 %t60, ptr %t57)
          to label %L541 unwind label %L533
L541:
  %t62 = load i32, ptr %t57  ; the level of the value it returned
  %t63 = getelementptr i8, ptr %t57, i64 8  ; the coextensions a result hands over
  %t64 = load i64, ptr %t63  ; the coextensions it handed over
  %t65 = getelementptr i8, ptr %t61, i64 0  ; field
  %t66 = load ptr, ptr %t65  ; .Element
  %t67 = icmp eq ptr %t66, null
  br i1 %t67, label %L542, label %L543, !prof !0
L542:
  %t68 = ptrtoint ptr @__exc.constraint_error to i64
  %t69 = inttoptr i64 %t68 to ptr
  store ptr %t69, ptr @__current_exception  ; access check (null dereference)
  %t70 = load ptr, ptr @__pending_detail
  store ptr %t70, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L543:
  store ptr %t66, ptr %db__renamed_addr_s15134
  ; [forum_pages.adb:349:7]
  ; VAR Page : i32
  ; [forum_pages.adb:351:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t71 = load ptr, ptr %db__renamed_addr_s15134  ; renamed address
  %t73 = getelementptr [63 x i8], ptr @.str97, i64 0, i64 0
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %t73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr @.bnd97, 1
  %t76 = getelementptr [64 x i8], ptr @.str98, i64 0, i64 0
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr @.bnd98, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.75, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.75, 0
  %a.bounds.85 = extractvalue {ptr, ptr} %fat.78, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %a.data.90 = extractvalue {ptr, ptr} %fat.78, 0
  %t91 = sext i32 %a1.first to i64
  %t92 = sext i32 %a1.last to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t97 = sext i32 %a1.first.87 to i64
  %t98 = sext i32 %a1.last.89 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i64 %t96, %t102
  %t104 = icmp eq i64 %t96, 0
  %t105 = select i1 %t104, i32 %a1.first.87, i32 %a1.first  ; result low (null-left → right's low)
  %t106 = sext i32 %t105 to i64
  %t107 = add i64 %t106, %t103
  %t108 = sub i64 %t107, 1  ; low + total_len - 1
  %t109 = sext i32 %a1.last.89 to i64
  %t110 = select i1 %t104, i64 %t109, i64 %t108  ; result high (null-left → right's high)
  %t111 = icmp ne i64 %t103, 0
  %t113 = sext i32 2147483647 to i64
  %t114 = icmp sgt i64 %t110, %t113
  %t115 = and i1 %t114, %t111  ; upper-bound check (non-null result)
  br i1 %t115, label %L544, label %L545, !prof !0
L544:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  %t117 = inttoptr i64 %t116 to ptr
  store ptr %t117, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t118 = load ptr, ptr @__pending_detail
  store ptr %t118, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L545:
  %a.block.bytes = add i64 %t103, 8  ; bounds and elements together
  %a.bounds.120 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L546 unwind label %L533
L546:
  %a.data.121 = getelementptr i8, ptr %a.bounds.120, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.121, ptr %a.data, i64 %t96, i1 false)
  %t122 = getelementptr i8, ptr %a.data.121, i64 %t96
  call void @llvm.memcpy.p0.p0.i64(ptr %t122, ptr %a.data.90, i64 %t102, i1 false)
  %t123 = trunc i64 %t110 to i32
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  store i32 %t105, ptr %a1.first.addr.124
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  store i32 %t123, ptr %a1.last.addr.125
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %a.data.121, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr %a.bounds.120, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t71, ptr %thread_s15131, {ptr, ptr} %fat.127)
          to label %L547 unwind label %L533
L547:
  ; [forum_pages.adb:354:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t129 = add i32 0, 1
  %t132 = icmp sge i32 %t129, 1
  %t133 = icmp sle i32 %t129, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L549, label %L548, !prof !1
L548:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; bound check
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L549:
  %t138 = load i64, ptr %id_s15129
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %thread_s15131, i32 %t129, i64 %t138)
          to label %L550 unwind label %L533
L550:
  ; [forum_pages.adb:355:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t140 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %thread_s15131)
          to label %L552 unwind label %L533
L552:
  %t142 = icmp ne i8 %t140, 0
  %t143 = xor i1 %t142, 1
  %t141 = zext i1 %t143 to i8
  %t144 = icmp ne i8 %t141, 0
  br i1 %t144, label %L553, label %L554  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L553:
  ; [forum_pages.adb:356:10]
  ; CALL Send
  ; apply Send (procedure)
  %t147 = getelementptr [23 x i8], ptr @.str99, i64 0, i64 0
  %fat.data.148 = insertvalue {ptr, ptr} undef, ptr %t147, 0
  %fat.149 = insertvalue {ptr, ptr} %fat.data.148, ptr @.bnd99, 1
  %t150 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s15125, i16 404, {ptr, ptr} %fat.149, {ptr, ptr} %t150)
          to label %L555 unwind label %L533
L555:
  ; [forum_pages.adb:357:10]
  ; RETURN from Thread_Page
  %t151 = call ptr @__ada_master_current()
  store ptr %t151, ptr %t152
  br label %L556
L558:
  %t153 = load ptr, ptr %t152
  call void @__ada_master_unwind(ptr %t153)
  br label %L557
L556:
  br label %L560
L560:
  %t154 = load i32, ptr %t7
  switch i32 %t154, label %L561 [ i32 1, label %L562 i32 2, label %L563 i32 3, label %L564 i32 4, label %L565 ]
L565:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %quoted_s15133)
          to label %L566 unwind label %L559
L566:
  br label %L560
L564:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %posts_s15132)
          to label %L567 unwind label %L559
L567:
  br label %L560
L563:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %thread_s15131)
          to label %L568 unwind label %L559
L568:
  br label %L560
L562:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15130)
          to label %L569 unwind label %L559
L569:
  br label %L560
L559:
  %t163 = landingpad { ptr, i32 }
          cleanup
  br label %L558
L557:
  store i8 1, ptr @__finalize_failed
  br label %L560
L561:
  %t164 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L570, label %L571, !prof !0
L570:
  %t166 = ptrtoint ptr @__exc.program_error to i64
  %t167 = inttoptr i64 %t166 to ptr
  store ptr %t167, ptr @__current_exception  ; a Finalize propagated an exception
  %t168 = load ptr, ptr @__pending_detail
  store ptr %t168, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L571:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L554:
  br label %L551
  ; -- END IF
L551:
  ; [forum_pages.adb:359:7]
  ; CALL Set
  ; apply Set (procedure)
  %t171 = getelementptr [2 x i8], ptr @.str100, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd100, 1
  %t174 = load i64, ptr %id_s15129
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15130, {ptr, ptr} %fat.173, i64 %t174, i32 0)
          to label %L572 unwind label %L533
L572:
  ; [forum_pages.adb:360:7]
  ; CALL Set
  ; apply Set (procedure)
  %t177 = getelementptr [5 x i8], ptr @.str101, i64 0, i64 0
  %fat.data.178 = insertvalue {ptr, ptr} undef, ptr %t177, 0
  %fat.179 = insertvalue {ptr, ptr} %fat.data.178, ptr @.bnd101, 1
  ; apply Text (function)
  %t181 = getelementptr [5 x i8], ptr @.str102, i64 0, i64 0
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %t181, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr @.bnd102, 1
  %t184 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %thread_s15131, {ptr, ptr} %fat.183)
          to label %L573 unwind label %L533
L573:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.179, {ptr, ptr} %t184, i32 0)
          to label %L574 unwind label %L533
L574:
  ; [forum_pages.adb:361:7]
  ; CALL Set
  ; apply Set (procedure)
  %t187 = getelementptr [8 x i8], ptr @.str103, i64 0, i64 0
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %t187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr @.bnd103, 1
  ; apply Integer_Value (function)
  %t191 = getelementptr [8 x i8], ptr @.str104, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd104, 1
  %t194 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %thread_s15131, {ptr, ptr} %fat.193)
          to label %L575 unwind label %L533
L575:
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15130, {ptr, ptr} %fat.189, i64 %t194, i32 0)
          to label %L576 unwind label %L533
L576:
  ; [forum_pages.adb:362:7]
  ; CALL Set
  ; apply Set (procedure)
  %t197 = getelementptr [10 x i8], ptr @.str105, i64 0, i64 0
  %fat.data.198 = insertvalue {ptr, ptr} undef, ptr %t197, 0
  %fat.199 = insertvalue {ptr, ptr} %fat.data.198, ptr @.bnd105, 1
  ; apply Text (function)
  %t201 = getelementptr [10 x i8], ptr @.str106, i64 0, i64 0
  %fat.data.202 = insertvalue {ptr, ptr} undef, ptr %t201, 0
  %fat.203 = insertvalue {ptr, ptr} %fat.data.202, ptr @.bnd106, 1
  %t204 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %thread_s15131, {ptr, ptr} %fat.203)
          to label %L577 unwind label %L533
L577:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.199, {ptr, ptr} %t204, i32 0)
          to label %L578 unwind label %L533
L578:
  ; [forum_pages.adb:363:7]
  ; ASSIGN Page :=
  ; apply Paged (function)
  ; apply Count_Of (function)
  %t208 = load ptr, ptr %db__renamed_addr_s15134  ; renamed address
  %t209 = getelementptr [44 x i8], ptr @.str107, i64 0, i64 0
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %t209, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr @.bnd107, 1
  %t212 = load i64, ptr %id_s15129
  %t213 = invoke i32 @forum_pages__count_of_s2359119987(ptr %t208, {ptr, ptr} %fat.211, i64 %t212)
          to label %L579 unwind label %L533
L579:
  %t217 = icmp sge i32 15, 1
  %t218 = icmp sle i32 15, 2147483647
  %t219 = and i1 %t217, %t218
  br i1 %t219, label %L581, label %L580, !prof !1
L580:
  %t220 = ptrtoint ptr @__exc.constraint_error to i64
  %t221 = inttoptr i64 %t220 to ptr
  store ptr %t221, ptr @__current_exception  ; bound check
  %t222 = load ptr, ptr @__pending_detail
  store ptr %t222, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L581:
  %t223 = invoke i32 @forum_pages__paged_s2168400018(ptr %request_s15124, ptr %data_s15130, i32 %t213, i32 15)
          to label %L582 unwind label %L533
L582:
  store i32 %t223, ptr %page_s15136  ; assignment
  ; [forum_pages.adb:366:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t225 = load ptr, ptr %db__renamed_addr_s15134  ; renamed address
  %t227 = getelementptr [57 x i8], ptr @.str108, i64 0, i64 0
  %fat.data.228 = insertvalue {ptr, ptr} undef, ptr %t227, 0
  %fat.229 = insertvalue {ptr, ptr} %fat.data.228, ptr @.bnd108, 1
  %t230 = getelementptr [69 x i8], ptr @.str109, i64 0, i64 0
  %fat.data.231 = insertvalue {ptr, ptr} undef, ptr %t230, 0
  %fat.232 = insertvalue {ptr, ptr} %fat.data.231, ptr @.bnd109, 1
  %t233 = getelementptr [61 x i8], ptr @.str110, i64 0, i64 0
  %fat.data.234 = insertvalue {ptr, ptr} undef, ptr %t233, 0
  %fat.235 = insertvalue {ptr, ptr} %fat.data.234, ptr @.bnd110, 1
  %t236 = getelementptr [72 x i8], ptr @.str111, i64 0, i64 0
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr @.bnd111, 1
  %t239 = getelementptr [7 x i8], ptr @.str112, i64 0, i64 0
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %t239, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr @.bnd112, 1
  ; apply Rank_Of (function)
  %t242 = getelementptr [48 x i8], ptr @.str113, i64 0, i64 0
  %fat.data.243 = insertvalue {ptr, ptr} undef, ptr %t242, 0
  %fat.244 = insertvalue {ptr, ptr} %fat.data.243, ptr @.bnd113, 1
  %t245 = invoke {ptr, ptr} @forum_pages__rank_of_s2511072277({ptr, ptr} %fat.244)
          to label %L583 unwind label %L533
L583:
  %t246 = getelementptr [8 x i8], ptr @.str114, i64 0, i64 0
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %t246, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr @.bnd114, 1
  %t249 = getelementptr [46 x i8], ptr @.str115, i64 0, i64 0
  %fat.data.250 = insertvalue {ptr, ptr} undef, ptr %t249, 0
  %fat.251 = insertvalue {ptr, ptr} %fat.data.250, ptr @.bnd115, 1
  %t252 = getelementptr [53 x i8], ptr @.str116, i64 0, i64 0
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr @.bnd116, 1
  %a.bounds.255 = extractvalue {ptr, ptr} %fat.229, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %a.data.260 = extractvalue {ptr, ptr} %fat.229, 0
  %a.bounds.261 = extractvalue {ptr, ptr} %fat.232, 1
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  %a1.first.263 = load i32, ptr %a1.first.addr.262
  %a1.last.addr.264 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  %a1.last.265 = load i32, ptr %a1.last.addr.264
  %a.data.266 = extractvalue {ptr, ptr} %fat.232, 0
  %a.bounds.267 = extractvalue {ptr, ptr} %fat.235, 1
  %a1.first.addr.268 = getelementptr inbounds i32, ptr %a.bounds.267, i32 0
  %a1.first.269 = load i32, ptr %a1.first.addr.268
  %a1.last.addr.270 = getelementptr inbounds i32, ptr %a.bounds.267, i32 1
  %a1.last.271 = load i32, ptr %a1.last.addr.270
  %a.data.272 = extractvalue {ptr, ptr} %fat.235, 0
  %a.bounds.273 = extractvalue {ptr, ptr} %fat.238, 1
  %a1.first.addr.274 = getelementptr inbounds i32, ptr %a.bounds.273, i32 0
  %a1.first.275 = load i32, ptr %a1.first.addr.274
  %a1.last.addr.276 = getelementptr inbounds i32, ptr %a.bounds.273, i32 1
  %a1.last.277 = load i32, ptr %a1.last.addr.276
  %a.data.278 = extractvalue {ptr, ptr} %fat.238, 0
  %a.bounds.279 = extractvalue {ptr, ptr} %fat.241, 1
  %a1.first.addr.280 = getelementptr inbounds i32, ptr %a.bounds.279, i32 0
  %a1.first.281 = load i32, ptr %a1.first.addr.280
  %a1.last.addr.282 = getelementptr inbounds i32, ptr %a.bounds.279, i32 1
  %a1.last.283 = load i32, ptr %a1.last.addr.282
  %a.data.284 = extractvalue {ptr, ptr} %fat.241, 0
  %a.bounds.285 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.285, i32 0
  %a1.first.287 = load i32, ptr %a1.first.addr.286
  %a1.last.addr.288 = getelementptr inbounds i32, ptr %a.bounds.285, i32 1
  %a1.last.289 = load i32, ptr %a1.last.addr.288
  %a.data.290 = extractvalue {ptr, ptr} %t245, 0
  %a.bounds.291 = extractvalue {ptr, ptr} %fat.248, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  %a.data.296 = extractvalue {ptr, ptr} %fat.248, 0
  %a.bounds.297 = extractvalue {ptr, ptr} %fat.251, 1
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.297, i32 0
  %a1.first.299 = load i32, ptr %a1.first.addr.298
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.297, i32 1
  %a1.last.301 = load i32, ptr %a1.last.addr.300
  %a.data.302 = extractvalue {ptr, ptr} %fat.251, 0
  %a.bounds.303 = extractvalue {ptr, ptr} %fat.254, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %a.data.308 = extractvalue {ptr, ptr} %fat.254, 0
  %t309 = sext i32 %a1.first.257 to i64
  %t310 = sext i32 %a1.last.259 to i64
  %t311 = sub i64 %t310, %t309
  %t312 = add i64 %t311, 1
  %t313 = icmp sgt i64 %t309, %t310
  %t314 = select i1 %t313, i64 0, i64 %t312
  %t315 = sext i32 %a1.first.263 to i64
  %t316 = sext i32 %a1.last.265 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = add i64 %t314, %t320
  %t322 = sext i32 %a1.first.269 to i64
  %t323 = sext i32 %a1.last.271 to i64
  %t324 = sub i64 %t323, %t322
  %t325 = add i64 %t324, 1
  %t326 = icmp sgt i64 %t322, %t323
  %t327 = select i1 %t326, i64 0, i64 %t325
  %t328 = add i64 %t321, %t327
  %t329 = sext i32 %a1.first.275 to i64
  %t330 = sext i32 %a1.last.277 to i64
  %t331 = sub i64 %t330, %t329
  %t332 = add i64 %t331, 1
  %t333 = icmp sgt i64 %t329, %t330
  %t334 = select i1 %t333, i64 0, i64 %t332
  %t335 = add i64 %t328, %t334
  %t336 = sext i32 %a1.first.281 to i64
  %t337 = sext i32 %a1.last.283 to i64
  %t338 = sub i64 %t337, %t336
  %t339 = add i64 %t338, 1
  %t340 = icmp sgt i64 %t336, %t337
  %t341 = select i1 %t340, i64 0, i64 %t339
  %t342 = add i64 %t335, %t341
  %t343 = sext i32 %a1.first.287 to i64
  %t344 = sext i32 %a1.last.289 to i64
  %t345 = sub i64 %t344, %t343
  %t346 = add i64 %t345, 1
  %t347 = icmp sgt i64 %t343, %t344
  %t348 = select i1 %t347, i64 0, i64 %t346
  %t349 = add i64 %t342, %t348
  %t350 = sext i32 %a1.first.293 to i64
  %t351 = sext i32 %a1.last.295 to i64
  %t352 = sub i64 %t351, %t350
  %t353 = add i64 %t352, 1
  %t354 = icmp sgt i64 %t350, %t351
  %t355 = select i1 %t354, i64 0, i64 %t353
  %t356 = add i64 %t349, %t355
  %t357 = sext i32 %a1.first.299 to i64
  %t358 = sext i32 %a1.last.301 to i64
  %t359 = sub i64 %t358, %t357
  %t360 = add i64 %t359, 1
  %t361 = icmp sgt i64 %t357, %t358
  %t362 = select i1 %t361, i64 0, i64 %t360
  %t363 = add i64 %t356, %t362
  %t364 = sext i32 %a1.first.305 to i64
  %t365 = sext i32 %a1.last.307 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = add i64 %t363, %t369
  %t371 = icmp eq i64 %t314, 0
  %t372 = select i1 %t371, i32 %a1.first.263, i32 %a1.first.257  ; result low (null-left → right's low)
  %t373 = icmp eq i64 %t321, 0
  %t374 = select i1 %t373, i32 %a1.first.269, i32 %t372  ; result low (null-left → right's low)
  %t375 = icmp eq i64 %t328, 0
  %t376 = select i1 %t375, i32 %a1.first.275, i32 %t374  ; result low (null-left → right's low)
  %t377 = icmp eq i64 %t335, 0
  %t378 = select i1 %t377, i32 %a1.first.281, i32 %t376  ; result low (null-left → right's low)
  %t379 = icmp eq i64 %t342, 0
  %t380 = select i1 %t379, i32 %a1.first.287, i32 %t378  ; result low (null-left → right's low)
  %t381 = icmp eq i64 %t349, 0
  %t382 = select i1 %t381, i32 %a1.first.293, i32 %t380  ; result low (null-left → right's low)
  %t383 = icmp eq i64 %t356, 0
  %t384 = select i1 %t383, i32 %a1.first.299, i32 %t382  ; result low (null-left → right's low)
  %t385 = icmp eq i64 %t363, 0
  %t386 = select i1 %t385, i32 %a1.first.305, i32 %t384  ; result low (null-left → right's low)
  %t387 = sext i32 %t386 to i64
  %t388 = add i64 %t387, %t370
  %t389 = sub i64 %t388, 1  ; low + total_len - 1
  %t390 = sext i32 %a1.last.307 to i64
  %t391 = select i1 %t385, i64 %t390, i64 %t389  ; result high (null-left → right's high)
  %t392 = icmp ne i64 %t370, 0
  %t394 = sext i32 2147483647 to i64
  %t395 = icmp sgt i64 %t391, %t394
  %t396 = and i1 %t395, %t392  ; upper-bound check (non-null result)
  br i1 %t396, label %L584, label %L585, !prof !0
L584:
  %t397 = ptrtoint ptr @__exc.constraint_error to i64
  %t398 = inttoptr i64 %t397 to ptr
  store ptr %t398, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t399 = load ptr, ptr @__pending_detail
  store ptr %t399, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L585:
  %a.block.bytes.400 = add i64 %t370, 8  ; bounds and elements together
  %a.bounds.401 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.400)
          to label %L586 unwind label %L533
L586:
  %a.data.402 = getelementptr i8, ptr %a.bounds.401, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.402, ptr %a.data.260, i64 %t314, i1 false)
  %t403 = getelementptr i8, ptr %a.data.402, i64 %t314
  call void @llvm.memcpy.p0.p0.i64(ptr %t403, ptr %a.data.266, i64 %t320, i1 false)
  %t404 = add i64 %t314, %t320  ; past operand 2
  %t405 = getelementptr i8, ptr %a.data.402, i64 %t404
  call void @llvm.memcpy.p0.p0.i64(ptr %t405, ptr %a.data.272, i64 %t327, i1 false)
  %t406 = add i64 %t404, %t327  ; past operand 3
  %t407 = getelementptr i8, ptr %a.data.402, i64 %t406
  call void @llvm.memcpy.p0.p0.i64(ptr %t407, ptr %a.data.278, i64 %t334, i1 false)
  %t408 = add i64 %t406, %t334  ; past operand 4
  %t409 = getelementptr i8, ptr %a.data.402, i64 %t408
  call void @llvm.memcpy.p0.p0.i64(ptr %t409, ptr %a.data.284, i64 %t341, i1 false)
  %t410 = add i64 %t408, %t341  ; past operand 5
  %t411 = getelementptr i8, ptr %a.data.402, i64 %t410
  call void @llvm.memcpy.p0.p0.i64(ptr %t411, ptr %a.data.290, i64 %t348, i1 false)
  %t412 = add i64 %t410, %t348  ; past operand 6
  %t413 = getelementptr i8, ptr %a.data.402, i64 %t412
  call void @llvm.memcpy.p0.p0.i64(ptr %t413, ptr %a.data.296, i64 %t355, i1 false)
  %t414 = add i64 %t412, %t355  ; past operand 7
  %t415 = getelementptr i8, ptr %a.data.402, i64 %t414
  call void @llvm.memcpy.p0.p0.i64(ptr %t415, ptr %a.data.302, i64 %t362, i1 false)
  %t416 = add i64 %t414, %t362  ; past operand 8
  %t417 = getelementptr i8, ptr %a.data.402, i64 %t416
  call void @llvm.memcpy.p0.p0.i64(ptr %t417, ptr %a.data.308, i64 %t369, i1 false)
  %t418 = trunc i64 %t391 to i32
  %a1.first.addr.419 = getelementptr inbounds i32, ptr %a.bounds.401, i32 0
  store i32 %t386, ptr %a1.first.addr.419
  %a1.last.addr.420 = getelementptr inbounds i32, ptr %a.bounds.401, i32 1
  store i32 %t418, ptr %a1.last.addr.420
  %fat.data.421 = insertvalue {ptr, ptr} undef, ptr %a.data.402, 0
  %fat.422 = insertvalue {ptr, ptr} %fat.data.421, ptr %a.bounds.401, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t225, ptr %posts_s15132, {ptr, ptr} %fat.422)
          to label %L587 unwind label %L533
L587:
  ; [forum_pages.adb:374:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t424 = add i32 0, 1
  %t427 = icmp sge i32 %t424, 1
  %t428 = icmp sle i32 %t424, 2147483647
  %t429 = and i1 %t427, %t428
  br i1 %t429, label %L589, label %L588, !prof !1
L588:
  %t430 = ptrtoint ptr @__exc.constraint_error to i64
  %t431 = inttoptr i64 %t430 to ptr
  store ptr %t431, ptr @__current_exception  ; bound check
  %t432 = load ptr, ptr @__pending_detail
  store ptr %t432, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L589:
  %t433 = load i64, ptr %id_s15129
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %posts_s15132, i32 %t424, i64 %t433)
          to label %L590 unwind label %L533
L590:
  ; [forum_pages.adb:375:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t435 = add i32 0, 2
  %t438 = icmp sge i32 %t435, 1
  %t439 = icmp sle i32 %t435, 2147483647
  %t440 = and i1 %t438, %t439
  br i1 %t440, label %L592, label %L591, !prof !1
L591:
  %t441 = ptrtoint ptr @__exc.constraint_error to i64
  %t442 = inttoptr i64 %t441 to ptr
  store ptr %t442, ptr @__current_exception  ; bound check
  %t443 = load ptr, ptr @__pending_detail
  store ptr %t443, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L592:
  ; apply Long (type conversion)
  ; bound check omitted: the operands confine the value to Long
  %t445 = sext i32 15 to i64
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %posts_s15132, i32 %t435, i64 %t445)
          to label %L593 unwind label %L533
L593:
  ; [forum_pages.adb:376:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t447 = add i32 0, 3
  %t450 = icmp sge i32 %t447, 1
  %t451 = icmp sle i32 %t447, 2147483647
  %t452 = and i1 %t450, %t451
  br i1 %t452, label %L595, label %L594, !prof !1
L594:
  %t453 = ptrtoint ptr @__exc.constraint_error to i64
  %t454 = inttoptr i64 %t453 to ptr
  store ptr %t454, ptr @__current_exception  ; bound check
  %t455 = load ptr, ptr @__pending_detail
  store ptr %t455, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L595:
  ; apply Long (type conversion)
  %t456 = load i32, ptr %page_s15136
  %t457 = add i32 0, 1
  %t459 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t456, i32 %t457)
  %t460 = extractvalue {i32, i1} %t459, 0
  %t461 = extractvalue {i32, i1} %t459, 1
  br i1 %t461, label %L596, label %L597, !prof !0
L596:
  %t462 = ptrtoint ptr @__exc.constraint_error to i64
  %t463 = inttoptr i64 %t462 to ptr
  store ptr %t463, ptr @__current_exception  ; arithmetic overflow
  %t464 = load ptr, ptr @__pending_detail
  store ptr %t464, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L597:
  %t467 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t460, i32 15)
  %t468 = extractvalue {i32, i1} %t467, 0
  %t469 = extractvalue {i32, i1} %t467, 1
  br i1 %t469, label %L598, label %L599, !prof !0
L598:
  %t470 = ptrtoint ptr @__exc.constraint_error to i64
  %t471 = inttoptr i64 %t470 to ptr
  store ptr %t471, ptr @__current_exception  ; arithmetic overflow
  %t472 = load ptr, ptr @__pending_detail
  store ptr %t472, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L599:
  %t473 = sext i32 %t468 to i64
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %posts_s15132, i32 %t447, i64 %t473)
          to label %L600 unwind label %L533
L600:
  ; [forum_pages.adb:377:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.475 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.475, ptr %ss.mark.474
  ; [forum_pages.adb:378:10]
  ; VAR Number : i32
  %t476 = load i32, ptr %page_s15136
  %t477 = add i32 0, 1
  %t479 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t476, i32 %t477)
  %t480 = extractvalue {i32, i1} %t479, 0
  %t481 = extractvalue {i32, i1} %t479, 1
  br i1 %t481, label %L601, label %L602, !prof !0
L601:
  %t482 = ptrtoint ptr @__exc.constraint_error to i64
  %t483 = inttoptr i64 %t482 to ptr
  store ptr %t483, ptr @__current_exception  ; arithmetic overflow
  %t484 = load ptr, ptr @__pending_detail
  store ptr %t484, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L602:
  %t487 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t480, i32 15)
  %t488 = extractvalue {i32, i1} %t487, 0
  %t489 = extractvalue {i32, i1} %t487, 1
  br i1 %t489, label %L603, label %L604, !prof !0
L603:
  %t490 = ptrtoint ptr @__exc.constraint_error to i64
  %t491 = inttoptr i64 %t490 to ptr
  store ptr %t491, ptr @__current_exception  ; arithmetic overflow
  %t492 = load ptr, ptr @__pending_detail
  store ptr %t492, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L604:
  store i32 %t488, ptr %number_s15137
  ; [forum_pages.adb:380:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L605
  ; -- loop header (L605)
L605:
  %ss.mark.entry.495 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.495, ptr %ss.mark.494
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t497 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %posts_s15132)
          to label %L608 unwind label %L533
L608:
  %t498 = icmp ne i8 %t497, 0
  br i1 %t498, label %L606, label %L607  ; WHILE cond -> body/exit
  ; -- loop body (L606)
L606:
  %ss.mark.entry.500 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.500, ptr %ss.mark.499
  ; [forum_pages.adb:381:13]
  ; ASSIGN Number :=
  %t501 = load i32, ptr %number_s15137
  %t502 = add i32 0, 1
  %t504 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t501, i32 %t502)
  %t505 = extractvalue {i32, i1} %t504, 0
  %t506 = extractvalue {i32, i1} %t504, 1
  br i1 %t506, label %L609, label %L610, !prof !0
L609:
  %t507 = ptrtoint ptr @__exc.constraint_error to i64
  %t508 = inttoptr i64 %t507 to ptr
  store ptr %t508, ptr @__current_exception  ; arithmetic overflow
  %t509 = load ptr, ptr @__pending_detail
  store ptr %t509, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L610:
  %t513 = icmp sge i32 %t505, 0
  %t514 = icmp sle i32 %t505, 2147483647
  %t515 = and i1 %t513, %t514
  br i1 %t515, label %L612, label %L611, !prof !1
L611:
  %t516 = ptrtoint ptr @__exc.constraint_error to i64
  %t517 = inttoptr i64 %t516 to ptr
  store ptr %t517, ptr @__current_exception  ; bound check
  %t518 = load ptr, ptr @__pending_detail
  store ptr %t518, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L612:
  store i32 %t505, ptr %number_s15137  ; assignment
  ; [forum_pages.adb:382:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.520 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.520, ptr %ss.mark.519
  ; [forum_pages.adb:383:16]
  ; CONST Post : i32
  ; apply Add_Item (function)
  %t522 = getelementptr [5 x i8], ptr @.str117, i64 0, i64 0
  %fat.data.523 = insertvalue {ptr, ptr} undef, ptr %t522, 0
  %fat.524 = insertvalue {ptr, ptr} %fat.data.523, ptr @.bnd117, 1
  %t526 = invoke i32 @sparrow__templates__bindings__add_item_s2652999963(ptr %data_s15130, {ptr, ptr} %fat.524, i32 0)
          to label %L613 unwind label %L533
L613:
  store i32 %t526, ptr %post_s15138
  ; [forum_pages.adb:385:16]
  ; CALL Set
  ; apply Set (procedure)
  %t528 = getelementptr [7 x i8], ptr @.str118, i64 0, i64 0
  %fat.data.529 = insertvalue {ptr, ptr} undef, ptr %t528, 0
  %fat.530 = insertvalue {ptr, ptr} %fat.data.529, ptr @.bnd118, 1
  ; apply Integer_Value (function)
  %t532 = getelementptr [7 x i8], ptr @.str119, i64 0, i64 0
  %fat.data.533 = insertvalue {ptr, ptr} undef, ptr %t532, 0
  %fat.534 = insertvalue {ptr, ptr} %fat.data.533, ptr @.bnd119, 1
  %t535 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %posts_s15132, {ptr, ptr} %fat.534)
          to label %L614 unwind label %L533
L614:
  %t536 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15130, {ptr, ptr} %fat.530, i64 %t535, i32 %t536)
          to label %L615 unwind label %L533
L615:
  ; [forum_pages.adb:386:16]
  ; CALL Set
  ; apply Set (procedure)
  %t538 = getelementptr [9 x i8], ptr @.str120, i64 0, i64 0
  %fat.data.539 = insertvalue {ptr, ptr} undef, ptr %t538, 0
  %fat.540 = insertvalue {ptr, ptr} %fat.data.539, ptr @.bnd120, 1
  ; [forum_pages.adb:386:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t541 = load i32, ptr %number_s15137
  %t542 = add i32 0, 2
  %t543 = and i32 %t541, 1  ; mod a power of two
  %t544 = add i32 0, 1
  %t545 = icmp eq i32 %t543, %t544
  %t546 = zext i1 %t545 to i8
  %t547 = icmp ne i8 %t546, 0
  br i1 %t547, label %L617, label %L618  ; IF expression condition
L617:
  %t548 = getelementptr [4 x i8], ptr @.str121, i64 0, i64 0
  %fat.data.549 = insertvalue {ptr, ptr} undef, ptr %t548, 0
  %fat.550 = insertvalue {ptr, ptr} %fat.data.549, ptr @.bnd121, 1
  br label %L619
L619:
  br label %L616
L618:
  %t551 = getelementptr [4 x i8], ptr @.str122, i64 0, i64 0
  %fat.data.552 = insertvalue {ptr, ptr} undef, ptr %t551, 0
  %fat.553 = insertvalue {ptr, ptr} %fat.data.552, ptr @.bnd122, 1
  br label %L620
L620:
  br label %L616
L616:
  %t554 = phi {ptr, ptr} [ %fat.550, %L619 ], [ %fat.553, %L620 ]
  %t555 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.540, {ptr, ptr} %t554, i32 %t555)
          to label %L621 unwind label %L533
L621:
  ; [forum_pages.adb:387:16]
  ; CALL Set
  ; apply Set (procedure)
  %t557 = getelementptr [7 x i8], ptr @.str123, i64 0, i64 0
  %fat.data.558 = insertvalue {ptr, ptr} undef, ptr %t557, 0
  %fat.559 = insertvalue {ptr, ptr} %fat.data.558, ptr @.bnd123, 1
  ; [forum_pages.adb:387:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t560 = load i32, ptr %number_s15137
  %t561 = add i32 0, 1
  %t562 = icmp eq i32 %t560, %t561
  %t563 = zext i1 %t562 to i8
  %t564 = icmp ne i8 %t563, 0
  br i1 %t564, label %L623, label %L624  ; IF expression condition
L623:
  %t565 = getelementptr [0 x i8], ptr @.str124, i64 0, i64 0
  %fat.data.566 = insertvalue {ptr, ptr} undef, ptr %t565, 0
  %fat.567 = insertvalue {ptr, ptr} %fat.data.566, ptr @.bnd124, 1
  br label %L625
L625:
  br label %L622
L624:
  %t568 = getelementptr [4 x i8], ptr @.str125, i64 0, i64 0
  %fat.data.569 = insertvalue {ptr, ptr} undef, ptr %t568, 0
  %fat.570 = insertvalue {ptr, ptr} %fat.data.569, ptr @.bnd125, 1
  br label %L626
L626:
  br label %L622
L622:
  %t571 = phi {ptr, ptr} [ %fat.567, %L625 ], [ %fat.570, %L626 ]
  ; apply Text (function)
  %t573 = getelementptr [5 x i8], ptr @.str126, i64 0, i64 0
  %fat.data.574 = insertvalue {ptr, ptr} undef, ptr %t573, 0
  %fat.575 = insertvalue {ptr, ptr} %fat.data.574, ptr @.bnd126, 1
  %t576 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %thread_s15131, {ptr, ptr} %fat.575)
          to label %L627 unwind label %L533
L627:
  %a.bounds.577 = extractvalue {ptr, ptr} %t571, 1
  %a1.first.addr.578 = getelementptr inbounds i32, ptr %a.bounds.577, i32 0
  %a1.first.579 = load i32, ptr %a1.first.addr.578
  %a1.last.addr.580 = getelementptr inbounds i32, ptr %a.bounds.577, i32 1
  %a1.last.581 = load i32, ptr %a1.last.addr.580
  %a.data.582 = extractvalue {ptr, ptr} %t571, 0
  %a.bounds.583 = extractvalue {ptr, ptr} %t576, 1
  %a1.first.addr.584 = getelementptr inbounds i32, ptr %a.bounds.583, i32 0
  %a1.first.585 = load i32, ptr %a1.first.addr.584
  %a1.last.addr.586 = getelementptr inbounds i32, ptr %a.bounds.583, i32 1
  %a1.last.587 = load i32, ptr %a1.last.addr.586
  %a.data.588 = extractvalue {ptr, ptr} %t576, 0
  %t589 = sext i32 %a1.first.579 to i64
  %t590 = sext i32 %a1.last.581 to i64
  %t591 = sub i64 %t590, %t589
  %t592 = add i64 %t591, 1
  %t593 = icmp sgt i64 %t589, %t590
  %t594 = select i1 %t593, i64 0, i64 %t592
  %t595 = sext i32 %a1.first.585 to i64
  %t596 = sext i32 %a1.last.587 to i64
  %t597 = sub i64 %t596, %t595
  %t598 = add i64 %t597, 1
  %t599 = icmp sgt i64 %t595, %t596
  %t600 = select i1 %t599, i64 0, i64 %t598
  %t601 = add i64 %t594, %t600
  %t602 = icmp eq i64 %t594, 0
  %t603 = select i1 %t602, i32 %a1.first.585, i32 %a1.first.579  ; result low (null-left → right's low)
  %t604 = sext i32 %t603 to i64
  %t605 = add i64 %t604, %t601
  %t606 = sub i64 %t605, 1  ; low + total_len - 1
  %t607 = sext i32 %a1.last.587 to i64
  %t608 = select i1 %t602, i64 %t607, i64 %t606  ; result high (null-left → right's high)
  %t609 = icmp ne i64 %t601, 0
  %t611 = sext i32 2147483647 to i64
  %t612 = icmp sgt i64 %t608, %t611
  %t613 = and i1 %t612, %t609  ; upper-bound check (non-null result)
  br i1 %t613, label %L628, label %L629, !prof !0
L628:
  %t614 = ptrtoint ptr @__exc.constraint_error to i64
  %t615 = inttoptr i64 %t614 to ptr
  store ptr %t615, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t616 = load ptr, ptr @__pending_detail
  store ptr %t616, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L629:
  %a.block.bytes.617 = add i64 %t601, 8  ; bounds and elements together
  %a.bounds.618 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.617)
          to label %L630 unwind label %L533
L630:
  %a.data.619 = getelementptr i8, ptr %a.bounds.618, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.619, ptr %a.data.582, i64 %t594, i1 false)
  %t620 = getelementptr i8, ptr %a.data.619, i64 %t594
  call void @llvm.memcpy.p0.p0.i64(ptr %t620, ptr %a.data.588, i64 %t600, i1 false)
  %t621 = trunc i64 %t608 to i32
  %a1.first.addr.622 = getelementptr inbounds i32, ptr %a.bounds.618, i32 0
  store i32 %t603, ptr %a1.first.addr.622
  %a1.last.addr.623 = getelementptr inbounds i32, ptr %a.bounds.618, i32 1
  store i32 %t621, ptr %a1.last.addr.623
  %fat.data.624 = insertvalue {ptr, ptr} undef, ptr %a.data.619, 0
  %fat.625 = insertvalue {ptr, ptr} %fat.data.624, ptr %a.bounds.618, 1
  %t626 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.559, {ptr, ptr} %fat.625, i32 %t626)
          to label %L631 unwind label %L533
L631:
  ; [forum_pages.adb:388:16]
  ; CALL Set
  ; apply Set (procedure)
  %t628 = getelementptr [9 x i8], ptr @.str127, i64 0, i64 0
  %fat.data.629 = insertvalue {ptr, ptr} undef, ptr %t628, 0
  %fat.630 = insertvalue {ptr, ptr} %fat.data.629, ptr @.bnd127, 1
  ; apply To_Html (function)
  ; apply Text (function)
  %t632 = getelementptr [4 x i8], ptr @.str128, i64 0, i64 0
  %fat.data.633 = insertvalue {ptr, ptr} undef, ptr %t632, 0
  %fat.634 = insertvalue {ptr, ptr} %fat.data.633, ptr @.bnd128, 1
  %t635 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %posts_s15132, {ptr, ptr} %fat.634)
          to label %L632 unwind label %L533
L632:
  %t636 = invoke {ptr, ptr} @forum_bbcode__to_html_s2479921647({ptr, ptr} %t635)
          to label %L633 unwind label %L533
L633:
  %t637 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.630, {ptr, ptr} %t636, i32 %t637)
          to label %L634 unwind label %L533
L634:
  ; [forum_pages.adb:389:16]
  ; CALL Set
  ; apply Set (procedure)
  %t639 = getelementptr [6 x i8], ptr @.str129, i64 0, i64 0
  %fat.data.640 = insertvalue {ptr, ptr} undef, ptr %t639, 0
  %fat.641 = insertvalue {ptr, ptr} %fat.data.640, ptr @.bnd129, 1
  ; apply Text (function)
  %t643 = getelementptr [6 x i8], ptr @.str130, i64 0, i64 0
  %fat.data.644 = insertvalue {ptr, ptr} undef, ptr %t643, 0
  %fat.645 = insertvalue {ptr, ptr} %fat.data.644, ptr @.bnd130, 1
  %t646 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %posts_s15132, {ptr, ptr} %fat.645)
          to label %L635 unwind label %L533
L635:
  %t647 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.641, {ptr, ptr} %t646, i32 %t647)
          to label %L636 unwind label %L533
L636:
  ; [forum_pages.adb:390:16]
  ; CALL Set
  ; apply Set (procedure)
  %t649 = getelementptr [7 x i8], ptr @.str131, i64 0, i64 0
  %fat.data.650 = insertvalue {ptr, ptr} undef, ptr %t649, 0
  %fat.651 = insertvalue {ptr, ptr} %fat.data.650, ptr @.bnd131, 1
  ; apply Text (function)
  %t653 = getelementptr [7 x i8], ptr @.str132, i64 0, i64 0
  %fat.data.654 = insertvalue {ptr, ptr} undef, ptr %t653, 0
  %fat.655 = insertvalue {ptr, ptr} %fat.data.654, ptr @.bnd132, 1
  %t656 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %posts_s15132, {ptr, ptr} %fat.655)
          to label %L637 unwind label %L533
L637:
  %t657 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.651, {ptr, ptr} %t656, i32 %t657)
          to label %L638 unwind label %L533
L638:
  ; [forum_pages.adb:391:16]
  ; CALL Set
  ; apply Set (procedure)
  %t659 = getelementptr [6 x i8], ptr @.str133, i64 0, i64 0
  %fat.data.660 = insertvalue {ptr, ptr} undef, ptr %t659, 0
  %fat.661 = insertvalue {ptr, ptr} %fat.data.660, ptr @.bnd133, 1
  ; apply Text (function)
  %t663 = getelementptr [6 x i8], ptr @.str134, i64 0, i64 0
  %fat.data.664 = insertvalue {ptr, ptr} undef, ptr %t663, 0
  %fat.665 = insertvalue {ptr, ptr} %fat.data.664, ptr @.bnd134, 1
  %t666 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %posts_s15132, {ptr, ptr} %fat.665)
          to label %L639 unwind label %L533
L639:
  %t667 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.661, {ptr, ptr} %t666, i32 %t667)
          to label %L640 unwind label %L533
L640:
  ; [forum_pages.adb:392:16]
  ; CALL Set
  ; apply Set (procedure)
  %t669 = getelementptr [4 x i8], ptr @.str135, i64 0, i64 0
  %fat.data.670 = insertvalue {ptr, ptr} undef, ptr %t669, 0
  %fat.671 = insertvalue {ptr, ptr} %fat.data.670, ptr @.bnd135, 1
  ; apply Text (function)
  %t673 = getelementptr [4 x i8], ptr @.str136, i64 0, i64 0
  %fat.data.674 = insertvalue {ptr, ptr} undef, ptr %t673, 0
  %fat.675 = insertvalue {ptr, ptr} %fat.data.674, ptr @.bnd136, 1
  %t676 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %posts_s15132, {ptr, ptr} %fat.675)
          to label %L641 unwind label %L533
L641:
  %t677 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.671, {ptr, ptr} %t676, i32 %t677)
          to label %L642 unwind label %L533
L642:
  ; [forum_pages.adb:393:16]
  ; CALL Set
  ; apply Set (procedure)
  %t679 = getelementptr [12 x i8], ptr @.str137, i64 0, i64 0
  %fat.data.680 = insertvalue {ptr, ptr} undef, ptr %t679, 0
  %fat.681 = insertvalue {ptr, ptr} %fat.data.680, ptr @.bnd137, 1
  ; apply Integer_Value (function)
  %t683 = getelementptr [12 x i8], ptr @.str138, i64 0, i64 0
  %fat.data.684 = insertvalue {ptr, ptr} undef, ptr %t683, 0
  %fat.685 = insertvalue {ptr, ptr} %fat.data.684, ptr @.bnd138, 1
  %t686 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %posts_s15132, {ptr, ptr} %fat.685)
          to label %L643 unwind label %L533
L643:
  %t687 = load i32, ptr %post_s15138
  invoke void @sparrow__templates__bindings__set_s3132247916(ptr %data_s15130, {ptr, ptr} %fat.681, i64 %t686, i32 %t687)
          to label %L644 unwind label %L533
L644:
  %ss.mark.held.688 = load { ptr, i64, i64 }, ptr %ss.mark.519
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.688)  ; secondary stack master left
  %ss.mark.held.689 = load { ptr, i64, i64 }, ptr %ss.mark.499
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.689)  ; secondary stack master left
  %ss.mark.held.690 = load { ptr, i64, i64 }, ptr %ss.mark.494
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.690)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L605
  ; -- END LOOP (L607)
L607:
  %ss.mark.held.691 = load { ptr, i64, i64 }, ptr %ss.mark.494
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.691)  ; secondary stack master left
  %ss.mark.held.692 = load { ptr, i64, i64 }, ptr %ss.mark.474
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.692)  ; secondary stack master left
  ; [forum_pages.adb:398:7]
  ; IF statement
  ; -- evaluate condition
  %t694 = load {ptr, ptr}, ptr %error_s15127
  %a.bounds.695 = extractvalue {ptr, ptr} %t694, 1
  %a1.first.addr.696 = getelementptr inbounds i32, ptr %a.bounds.695, i32 0
  %a1.first.697 = load i32, ptr %a1.first.addr.696
  %a1.last.addr.698 = getelementptr inbounds i32, ptr %a.bounds.695, i32 1
  %a1.last.699 = load i32, ptr %a1.last.addr.698
  %t700 = sext i32 %a1.first.697 to i64
  %t701 = sext i32 %a1.last.699 to i64
  %t702 = sub i64 %t701, %t700
  %t703 = add i64 %t702, 1
  %t704 = icmp sgt i64 %t700, %t701
  %t705 = select i1 %t704, i64 0, i64 %t703
  %t706 = add i32 0, 0
  %t708 = sext i32 %t706 to i64
  %t707 = icmp sgt i64 %t705, %t708
  %t709 = zext i1 %t707 to i8
  %t710 = icmp ne i8 %t709, 0
  br i1 %t710, label %L646, label %L647  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L646:
  ; [forum_pages.adb:399:10]
  ; CALL Set
  ; apply Set (procedure)
  %t712 = getelementptr [5 x i8], ptr @.str139, i64 0, i64 0
  %fat.data.713 = insertvalue {ptr, ptr} undef, ptr %t712, 0
  %fat.714 = insertvalue {ptr, ptr} %fat.data.713, ptr @.bnd139, 1
  ; apply Str_UTF8 (type conversion)
  %t715 = load {ptr, ptr}, ptr %error_s15127
  %a.bounds.716 = extractvalue {ptr, ptr} %t715, 1
  %a1.first.addr.717 = getelementptr inbounds i32, ptr %a.bounds.716, i32 0
  %a1.first.718 = load i32, ptr %a1.first.addr.717
  %a1.last.addr.719 = getelementptr inbounds i32, ptr %a.bounds.716, i32 1
  %a1.last.720 = load i32, ptr %a1.last.addr.719
  %t723 = icmp sle i32 %a1.first.718, %a1.last.720
  %t724 = icmp slt i32 %a1.first.718, 1
  %t725 = icmp sgt i32 %a1.first.718, 2147483647
  %t726 = or i1 %t724, %t725  ; low bound outside index subtype
  %t727 = icmp slt i32 %a1.last.720, 1
  %t728 = icmp sgt i32 %a1.last.720, 2147483647
  %t729 = or i1 %t727, %t728  ; high bound outside index subtype
  %t730 = or i1 %t726, %t729
  %t731 = and i1 %t723, %t730  ; non-null dim bound outside index subtype
  br i1 %t731, label %L648, label %L649, !prof !0
L648:
  %t732 = ptrtoint ptr @__exc.constraint_error to i64
  %t733 = inttoptr i64 %t732 to ptr
  store ptr %t733, ptr @__current_exception  ; array bound outside target index subtype
  %t734 = load ptr, ptr @__pending_detail
  store ptr %t734, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L649:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.714, {ptr, ptr} %t715, i32 0)
          to label %L650 unwind label %L533
L650:
  ; [forum_pages.adb:400:10]
  ; CALL Set
  ; apply Set (procedure)
  %t737 = getelementptr [5 x i8], ptr @.str140, i64 0, i64 0
  %fat.data.738 = insertvalue {ptr, ptr} undef, ptr %t737, 0
  %fat.739 = insertvalue {ptr, ptr} %fat.data.738, ptr @.bnd140, 1
  %t740 = load {ptr, ptr}, ptr %draft_s15128
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.739, {ptr, ptr} %t740, i32 0)
          to label %L651 unwind label %L533
L651:
  br label %L645

  ; -- ELSIF #1
  ; [forum_pages.adb:401:7]
L647:
  ; apply Query_Number (function)
  %t743 = getelementptr [5 x i8], ptr @.str141, i64 0, i64 0
  %fat.data.744 = insertvalue {ptr, ptr} undef, ptr %t743, 0
  %fat.745 = insertvalue {ptr, ptr} %fat.data.744, ptr @.bnd141, 1
  %t746 = invoke i64 @forum_pages__query_number_s3669640394(ptr %request_s15124, {ptr, ptr} %fat.745)
          to label %L652 unwind label %L533
L652:
  %t747 = add i32 0, 0
  %t749 = sext i32 %t747 to i64
  %t748 = icmp sgt i64 %t746, %t749
  %t750 = zext i1 %t748 to i8
  %t751 = icmp ne i8 %t750, 0
  br i1 %t751, label %L653, label %L654  ; ELSIF cond
L653:
  ; [forum_pages.adb:402:10]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t752 = load ptr, ptr %db__renamed_addr_s15134  ; renamed address
  %t754 = getelementptr [84 x i8], ptr @.str142, i64 0, i64 0
  %fat.data.755 = insertvalue {ptr, ptr} undef, ptr %t754, 0
  %fat.756 = insertvalue {ptr, ptr} %fat.data.755, ptr @.bnd142, 1
  %t757 = getelementptr [34 x i8], ptr @.str143, i64 0, i64 0
  %fat.data.758 = insertvalue {ptr, ptr} undef, ptr %t757, 0
  %fat.759 = insertvalue {ptr, ptr} %fat.data.758, ptr @.bnd143, 1
  %a.bounds.760 = extractvalue {ptr, ptr} %fat.756, 1
  %a1.first.addr.761 = getelementptr inbounds i32, ptr %a.bounds.760, i32 0
  %a1.first.762 = load i32, ptr %a1.first.addr.761
  %a1.last.addr.763 = getelementptr inbounds i32, ptr %a.bounds.760, i32 1
  %a1.last.764 = load i32, ptr %a1.last.addr.763
  %a.data.765 = extractvalue {ptr, ptr} %fat.756, 0
  %a.bounds.766 = extractvalue {ptr, ptr} %fat.759, 1
  %a1.first.addr.767 = getelementptr inbounds i32, ptr %a.bounds.766, i32 0
  %a1.first.768 = load i32, ptr %a1.first.addr.767
  %a1.last.addr.769 = getelementptr inbounds i32, ptr %a.bounds.766, i32 1
  %a1.last.770 = load i32, ptr %a1.last.addr.769
  %a.data.771 = extractvalue {ptr, ptr} %fat.759, 0
  %t772 = sext i32 %a1.first.762 to i64
  %t773 = sext i32 %a1.last.764 to i64
  %t774 = sub i64 %t773, %t772
  %t775 = add i64 %t774, 1
  %t776 = icmp sgt i64 %t772, %t773
  %t777 = select i1 %t776, i64 0, i64 %t775
  %t778 = sext i32 %a1.first.768 to i64
  %t779 = sext i32 %a1.last.770 to i64
  %t780 = sub i64 %t779, %t778
  %t781 = add i64 %t780, 1
  %t782 = icmp sgt i64 %t778, %t779
  %t783 = select i1 %t782, i64 0, i64 %t781
  %t784 = add i64 %t777, %t783
  %t785 = icmp eq i64 %t777, 0
  %t786 = select i1 %t785, i32 %a1.first.768, i32 %a1.first.762  ; result low (null-left → right's low)
  %t787 = sext i32 %t786 to i64
  %t788 = add i64 %t787, %t784
  %t789 = sub i64 %t788, 1  ; low + total_len - 1
  %t790 = sext i32 %a1.last.770 to i64
  %t791 = select i1 %t785, i64 %t790, i64 %t789  ; result high (null-left → right's high)
  %t792 = icmp ne i64 %t784, 0
  %t794 = sext i32 2147483647 to i64
  %t795 = icmp sgt i64 %t791, %t794
  %t796 = and i1 %t795, %t792  ; upper-bound check (non-null result)
  br i1 %t796, label %L655, label %L656, !prof !0
L655:
  %t797 = ptrtoint ptr @__exc.constraint_error to i64
  %t798 = inttoptr i64 %t797 to ptr
  store ptr %t798, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t799 = load ptr, ptr @__pending_detail
  store ptr %t799, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L656:
  %a.block.bytes.800 = add i64 %t784, 8  ; bounds and elements together
  %a.bounds.801 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.800)
          to label %L657 unwind label %L533
L657:
  %a.data.802 = getelementptr i8, ptr %a.bounds.801, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.802, ptr %a.data.765, i64 %t777, i1 false)
  %t803 = getelementptr i8, ptr %a.data.802, i64 %t777
  call void @llvm.memcpy.p0.p0.i64(ptr %t803, ptr %a.data.771, i64 %t783, i1 false)
  %t804 = trunc i64 %t791 to i32
  %a1.first.addr.805 = getelementptr inbounds i32, ptr %a.bounds.801, i32 0
  store i32 %t786, ptr %a1.first.addr.805
  %a1.last.addr.806 = getelementptr inbounds i32, ptr %a.bounds.801, i32 1
  store i32 %t804, ptr %a1.last.addr.806
  %fat.data.807 = insertvalue {ptr, ptr} undef, ptr %a.data.802, 0
  %fat.808 = insertvalue {ptr, ptr} %fat.data.807, ptr %a.bounds.801, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t752, ptr %quoted_s15133, {ptr, ptr} %fat.808)
          to label %L658 unwind label %L533
L658:
  ; [forum_pages.adb:405:10]
  ; CALL Bind
  ; apply Bind (procedure)
  %t810 = add i32 0, 1
  %t813 = icmp sge i32 %t810, 1
  %t814 = icmp sle i32 %t810, 2147483647
  %t815 = and i1 %t813, %t814
  br i1 %t815, label %L660, label %L659, !prof !1
L659:
  %t816 = ptrtoint ptr @__exc.constraint_error to i64
  %t817 = inttoptr i64 %t816 to ptr
  store ptr %t817, ptr @__current_exception  ; bound check
  %t818 = load ptr, ptr @__pending_detail
  store ptr %t818, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L660:
  ; apply Query_Number (function)
  %t820 = getelementptr [5 x i8], ptr @.str144, i64 0, i64 0
  %fat.data.821 = insertvalue {ptr, ptr} undef, ptr %t820, 0
  %fat.822 = insertvalue {ptr, ptr} %fat.data.821, ptr @.bnd144, 1
  %t823 = invoke i64 @forum_pages__query_number_s3669640394(ptr %request_s15124, {ptr, ptr} %fat.822)
          to label %L661 unwind label %L533
L661:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %quoted_s15133, i32 %t810, i64 %t823)
          to label %L662 unwind label %L533
L662:
  ; [forum_pages.adb:406:10]
  ; CALL Bind
  ; apply Bind (procedure)
  %t825 = add i32 0, 2
  %t828 = icmp sge i32 %t825, 1
  %t829 = icmp sle i32 %t825, 2147483647
  %t830 = and i1 %t828, %t829
  br i1 %t830, label %L664, label %L663, !prof !1
L663:
  %t831 = ptrtoint ptr @__exc.constraint_error to i64
  %t832 = inttoptr i64 %t831 to ptr
  store ptr %t832, ptr @__current_exception  ; bound check
  %t833 = load ptr, ptr @__pending_detail
  store ptr %t833, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L664:
  %t834 = load i64, ptr %id_s15129
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %quoted_s15133, i32 %t825, i64 %t834)
          to label %L665 unwind label %L533
L665:
  ; [forum_pages.adb:407:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t836 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %quoted_s15133)
          to label %L667 unwind label %L533
L667:
  %t837 = icmp ne i8 %t836, 0
  br i1 %t837, label %L668, label %L669  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L668:
  ; [forum_pages.adb:408:13]
  ; CALL Set
  ; apply Set (procedure)
  %t839 = getelementptr [5 x i8], ptr @.str145, i64 0, i64 0
  %fat.data.840 = insertvalue {ptr, ptr} undef, ptr %t839, 0
  %fat.841 = insertvalue {ptr, ptr} %fat.data.840, ptr @.bnd145, 1
  %t842 = getelementptr [8 x i8], ptr @.str146, i64 0, i64 0
  %fat.data.843 = insertvalue {ptr, ptr} undef, ptr %t842, 0
  %fat.844 = insertvalue {ptr, ptr} %fat.data.843, ptr @.bnd146, 1
  ; apply Text (function)
  %t846 = getelementptr [6 x i8], ptr @.str147, i64 0, i64 0
  %fat.data.847 = insertvalue {ptr, ptr} undef, ptr %t846, 0
  %fat.848 = insertvalue {ptr, ptr} %fat.data.847, ptr @.bnd147, 1
  %t849 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %quoted_s15133, {ptr, ptr} %fat.848)
          to label %L670 unwind label %L533
L670:
  %t850 = getelementptr [2 x i8], ptr @.str148, i64 0, i64 0
  %fat.data.851 = insertvalue {ptr, ptr} undef, ptr %t850, 0
  %fat.852 = insertvalue {ptr, ptr} %fat.data.851, ptr @.bnd148, 1
  ; apply Text (function)
  %t854 = getelementptr [4 x i8], ptr @.str149, i64 0, i64 0
  %fat.data.855 = insertvalue {ptr, ptr} undef, ptr %t854, 0
  %fat.856 = insertvalue {ptr, ptr} %fat.data.855, ptr @.bnd149, 1
  %t857 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %quoted_s15133, {ptr, ptr} %fat.856)
          to label %L671 unwind label %L533
L671:
  %t858 = getelementptr [8 x i8], ptr @.str150, i64 0, i64 0
  %fat.data.859 = insertvalue {ptr, ptr} undef, ptr %t858, 0
  %fat.860 = insertvalue {ptr, ptr} %fat.data.859, ptr @.bnd150, 1
  %t865 = zext i8 10 to i32
  %t866 = icmp sge i32 %t865, 0
  %t867 = icmp sle i32 %t865, 255
  %t868 = and i1 %t866, %t867
  br i1 %t868, label %L673, label %L672, !prof !1
L672:
  %t869 = ptrtoint ptr @__exc.constraint_error to i64
  %t870 = inttoptr i64 %t869 to ptr
  store ptr %t870, ptr @__current_exception  ; bound check
  %t871 = load ptr, ptr @__pending_detail
  store ptr %t871, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L673:
  %t872 = getelementptr i8, ptr %t861, i32 0
  store i8 10, ptr %t872
  %a1.first.addr.876 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.876
  %a1.last.addr.877 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.877
  %fat.data.878 = insertvalue {ptr, ptr} undef, ptr %t861, 0
  %fat.879 = insertvalue {ptr, ptr} %fat.data.878, ptr %a.bounds.slot, 1
  %a.bounds.880 = extractvalue {ptr, ptr} %fat.844, 1
  %a1.first.addr.881 = getelementptr inbounds i32, ptr %a.bounds.880, i32 0
  %a1.first.882 = load i32, ptr %a1.first.addr.881
  %a1.last.addr.883 = getelementptr inbounds i32, ptr %a.bounds.880, i32 1
  %a1.last.884 = load i32, ptr %a1.last.addr.883
  %a.data.885 = extractvalue {ptr, ptr} %fat.844, 0
  %a.bounds.886 = extractvalue {ptr, ptr} %t849, 1
  %a1.first.addr.887 = getelementptr inbounds i32, ptr %a.bounds.886, i32 0
  %a1.first.888 = load i32, ptr %a1.first.addr.887
  %a1.last.addr.889 = getelementptr inbounds i32, ptr %a.bounds.886, i32 1
  %a1.last.890 = load i32, ptr %a1.last.addr.889
  %a.data.891 = extractvalue {ptr, ptr} %t849, 0
  %a.bounds.892 = extractvalue {ptr, ptr} %fat.852, 1
  %a1.first.addr.893 = getelementptr inbounds i32, ptr %a.bounds.892, i32 0
  %a1.first.894 = load i32, ptr %a1.first.addr.893
  %a1.last.addr.895 = getelementptr inbounds i32, ptr %a.bounds.892, i32 1
  %a1.last.896 = load i32, ptr %a1.last.addr.895
  %a.data.897 = extractvalue {ptr, ptr} %fat.852, 0
  %a.bounds.898 = extractvalue {ptr, ptr} %t857, 1
  %a1.first.addr.899 = getelementptr inbounds i32, ptr %a.bounds.898, i32 0
  %a1.first.900 = load i32, ptr %a1.first.addr.899
  %a1.last.addr.901 = getelementptr inbounds i32, ptr %a.bounds.898, i32 1
  %a1.last.902 = load i32, ptr %a1.last.addr.901
  %a.data.903 = extractvalue {ptr, ptr} %t857, 0
  %a.bounds.904 = extractvalue {ptr, ptr} %fat.860, 1
  %a1.first.addr.905 = getelementptr inbounds i32, ptr %a.bounds.904, i32 0
  %a1.first.906 = load i32, ptr %a1.first.addr.905
  %a1.last.addr.907 = getelementptr inbounds i32, ptr %a.bounds.904, i32 1
  %a1.last.908 = load i32, ptr %a1.last.addr.907
  %a.data.909 = extractvalue {ptr, ptr} %fat.860, 0
  %a.bounds.910 = extractvalue {ptr, ptr} %fat.879, 1
  %a1.first.addr.911 = getelementptr inbounds i32, ptr %a.bounds.910, i32 0
  %a1.first.912 = load i32, ptr %a1.first.addr.911
  %a1.last.addr.913 = getelementptr inbounds i32, ptr %a.bounds.910, i32 1
  %a1.last.914 = load i32, ptr %a1.last.addr.913
  %a.data.915 = extractvalue {ptr, ptr} %fat.879, 0
  %t916 = sext i32 %a1.first.882 to i64
  %t917 = sext i32 %a1.last.884 to i64
  %t918 = sub i64 %t917, %t916
  %t919 = add i64 %t918, 1
  %t920 = icmp sgt i64 %t916, %t917
  %t921 = select i1 %t920, i64 0, i64 %t919
  %t922 = sext i32 %a1.first.888 to i64
  %t923 = sext i32 %a1.last.890 to i64
  %t924 = sub i64 %t923, %t922
  %t925 = add i64 %t924, 1
  %t926 = icmp sgt i64 %t922, %t923
  %t927 = select i1 %t926, i64 0, i64 %t925
  %t928 = add i64 %t921, %t927
  %t929 = sext i32 %a1.first.894 to i64
  %t930 = sext i32 %a1.last.896 to i64
  %t931 = sub i64 %t930, %t929
  %t932 = add i64 %t931, 1
  %t933 = icmp sgt i64 %t929, %t930
  %t934 = select i1 %t933, i64 0, i64 %t932
  %t935 = add i64 %t928, %t934
  %t936 = sext i32 %a1.first.900 to i64
  %t937 = sext i32 %a1.last.902 to i64
  %t938 = sub i64 %t937, %t936
  %t939 = add i64 %t938, 1
  %t940 = icmp sgt i64 %t936, %t937
  %t941 = select i1 %t940, i64 0, i64 %t939
  %t942 = add i64 %t935, %t941
  %t943 = sext i32 %a1.first.906 to i64
  %t944 = sext i32 %a1.last.908 to i64
  %t945 = sub i64 %t944, %t943
  %t946 = add i64 %t945, 1
  %t947 = icmp sgt i64 %t943, %t944
  %t948 = select i1 %t947, i64 0, i64 %t946
  %t949 = add i64 %t942, %t948
  %t950 = sext i32 %a1.first.912 to i64
  %t951 = sext i32 %a1.last.914 to i64
  %t952 = sub i64 %t951, %t950
  %t953 = add i64 %t952, 1
  %t954 = icmp sgt i64 %t950, %t951
  %t955 = select i1 %t954, i64 0, i64 %t953
  %t956 = add i64 %t949, %t955
  %t957 = icmp eq i64 %t921, 0
  %t958 = select i1 %t957, i32 %a1.first.888, i32 %a1.first.882  ; result low (null-left → right's low)
  %t959 = icmp eq i64 %t928, 0
  %t960 = select i1 %t959, i32 %a1.first.894, i32 %t958  ; result low (null-left → right's low)
  %t961 = icmp eq i64 %t935, 0
  %t962 = select i1 %t961, i32 %a1.first.900, i32 %t960  ; result low (null-left → right's low)
  %t963 = icmp eq i64 %t942, 0
  %t964 = select i1 %t963, i32 %a1.first.906, i32 %t962  ; result low (null-left → right's low)
  %t965 = icmp eq i64 %t949, 0
  %t966 = select i1 %t965, i32 %a1.first.912, i32 %t964  ; result low (null-left → right's low)
  %t967 = sext i32 %t966 to i64
  %t968 = add i64 %t967, %t956
  %t969 = sub i64 %t968, 1  ; low + total_len - 1
  %t970 = sext i32 %a1.last.914 to i64
  %t971 = select i1 %t965, i64 %t970, i64 %t969  ; result high (null-left → right's high)
  %t972 = icmp ne i64 %t956, 0
  %t974 = sext i32 2147483647 to i64
  %t975 = icmp sgt i64 %t971, %t974
  %t976 = and i1 %t975, %t972  ; upper-bound check (non-null result)
  br i1 %t976, label %L674, label %L675, !prof !0
L674:
  %t977 = ptrtoint ptr @__exc.constraint_error to i64
  %t978 = inttoptr i64 %t977 to ptr
  store ptr %t978, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t979 = load ptr, ptr @__pending_detail
  store ptr %t979, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L532
L675:
  %a.block.bytes.980 = add i64 %t956, 8  ; bounds and elements together
  %a.bounds.981 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.980)
          to label %L676 unwind label %L533
L676:
  %a.data.982 = getelementptr i8, ptr %a.bounds.981, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.982, ptr %a.data.885, i64 %t921, i1 false)
  %t983 = getelementptr i8, ptr %a.data.982, i64 %t921
  call void @llvm.memcpy.p0.p0.i64(ptr %t983, ptr %a.data.891, i64 %t927, i1 false)
  %t984 = add i64 %t921, %t927  ; past operand 2
  %t985 = getelementptr i8, ptr %a.data.982, i64 %t984
  call void @llvm.memcpy.p0.p0.i64(ptr %t985, ptr %a.data.897, i64 %t934, i1 false)
  %t986 = add i64 %t984, %t934  ; past operand 3
  %t987 = getelementptr i8, ptr %a.data.982, i64 %t986
  call void @llvm.memcpy.p0.p0.i64(ptr %t987, ptr %a.data.903, i64 %t941, i1 false)
  %t988 = add i64 %t986, %t941  ; past operand 4
  %t989 = getelementptr i8, ptr %a.data.982, i64 %t988
  call void @llvm.memcpy.p0.p0.i64(ptr %t989, ptr %a.data.909, i64 %t948, i1 false)
  %t990 = add i64 %t988, %t948  ; past operand 5
  %t991 = getelementptr i8, ptr %a.data.982, i64 %t990
  call void @llvm.memcpy.p0.p0.i64(ptr %t991, ptr %a.data.915, i64 %t955, i1 false)
  %t992 = trunc i64 %t971 to i32
  %a1.first.addr.993 = getelementptr inbounds i32, ptr %a.bounds.981, i32 0
  store i32 %t966, ptr %a1.first.addr.993
  %a1.last.addr.994 = getelementptr inbounds i32, ptr %a.bounds.981, i32 1
  store i32 %t992, ptr %a1.last.addr.994
  %fat.data.995 = insertvalue {ptr, ptr} undef, ptr %a.data.982, 0
  %fat.996 = insertvalue {ptr, ptr} %fat.data.995, ptr %a.bounds.981, 1
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15130, {ptr, ptr} %fat.841, {ptr, ptr} %fat.996, i32 0)
          to label %L677 unwind label %L533
L677:
  br label %L666
L669:
  br label %L666
  ; -- END IF
L666:
  br label %L645
L654:
  br label %L645
  ; -- END IF
L645:
  ; [forum_pages.adb:412:7]
  ; CALL Render_Page
  ; apply Render_Page (procedure)
  %t1000 = getelementptr [6 x i8], ptr @.str151, i64 0, i64 0
  %fat.data.1001 = insertvalue {ptr, ptr} undef, ptr %t1000, 0
  %fat.1002 = insertvalue {ptr, ptr} %fat.data.1001, ptr @.bnd151, 1
  ; [forum_pages.adb:413:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t1005 = load {ptr, ptr}, ptr %error_s15127
  %a.bounds.1006 = extractvalue {ptr, ptr} %t1005, 1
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
  %t1017 = add i32 0, 0
  %t1019 = sext i32 %t1017 to i64
  %t1018 = icmp sgt i64 %t1016, %t1019
  %t1020 = zext i1 %t1018 to i8
  %t1021 = icmp ne i8 %t1020, 0
  br i1 %t1021, label %L679, label %L680  ; IF expression condition
L679:
  br label %L681
L681:
  br label %L678
L680:
  br label %L682
L682:
  br label %L678
L678:
  %t1024 = phi i16 [ 422, %L681 ], [ 200, %L682 ]
  invoke void @forum_pages__render_page_s3206373324(ptr %response_s15125, ptr %session_s15126, {ptr, ptr} %fat.1002, ptr %data_s15130, i16 %t1024)
          to label %L683 unwind label %L533
L683:
  br label %L684
L533:
  %t1025 = landingpad { ptr, i32 }
          cleanup
  br label %L532
L531:
  %t1026 = call i64 @__ada_current_exception()
  %t1027 = load ptr, ptr @__reported_detail
  %t1028 = call ptr @__ada_master_current()
  store ptr %t1028, ptr %t1029
  br label %L685
L687:
  %t1030 = load ptr, ptr %t1029
  call void @__ada_master_unwind(ptr %t1030)
  br label %L686
L685:
  br label %L689
L689:
  %t1031 = load i32, ptr %t7
  switch i32 %t1031, label %L690 [ i32 1, label %L691 i32 2, label %L692 i32 3, label %L693 i32 4, label %L694 ]
L694:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %quoted_s15133)
          to label %L695 unwind label %L688
L695:
  br label %L689
L693:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %posts_s15132)
          to label %L696 unwind label %L688
L696:
  br label %L689
L692:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %thread_s15131)
          to label %L697 unwind label %L688
L697:
  br label %L689
L691:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15130)
          to label %L698 unwind label %L688
L698:
  br label %L689
L688:
  %t1040 = landingpad { ptr, i32 }
          cleanup
  br label %L687
L686:
  store i8 1, ptr @__finalize_failed
  br label %L689
L690:
  %t1041 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1042 = icmp ne i8 %t1041, 0
  br i1 %t1042, label %L699, label %L700, !prof !0
L699:
  br label %L701
L701:
  %t1043 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t1043)  ; a Finalize propagated an exception
  unreachable
L700:
  store ptr %t1027, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t1026)  ; propagates after finalization
  unreachable
L684:
  %t1044 = call ptr @__ada_master_current()
  store ptr %t1044, ptr %t1045
  br label %L702
L704:
  %t1046 = load ptr, ptr %t1045
  call void @__ada_master_unwind(ptr %t1046)
  br label %L703
L702:
  br label %L706
L706:
  %t1047 = load i32, ptr %t7
  switch i32 %t1047, label %L707 [ i32 1, label %L708 i32 2, label %L709 i32 3, label %L710 i32 4, label %L711 ]
L711:
  store i32 3, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %quoted_s15133)
          to label %L712 unwind label %L705
L712:
  br label %L706
L710:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %posts_s15132)
          to label %L713 unwind label %L705
L713:
  br label %L706
L709:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %thread_s15131)
          to label %L714 unwind label %L705
L714:
  br label %L706
L708:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15130)
          to label %L715 unwind label %L705
L715:
  br label %L706
L705:
  %t1056 = landingpad { ptr, i32 }
          cleanup
  br label %L704
L703:
  store i8 1, ptr @__finalize_failed
  br label %L706
L707:
  %t1057 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1058 = icmp ne i8 %t1057, 0
  br i1 %t1058, label %L716, label %L717, !prof !0
L716:
  br label %L701  ; a Finalize propagated an exception
L717:
  %ss.mark.held.1059 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1059)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Show_Thread
  ; [forum_pages.adb:416:4]
; ============================================================
define void @forum_pages__show_thread_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15141 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %seen_s15142 = alloca [13 x i8], align 8  ; record type
  %t31 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t80 = alloca ptr
  %t92 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L719, label %L718, !prof !1  ; stack extent probe
L718:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L719
L719:
  %request_s15139 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15140 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L720
L722:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L721
L720:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L724
L726:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L725
L724:
  ; [forum_pages.adb:417:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15139)
          to label %L728 unwind label %L727
L728:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15141, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L729
L727:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L726
L725:
  br label %L722  ; reraise into the enclosing frame
L729:
  ; [forum_pages.adb:418:7]
  ; VAR Seen : ptr
  %t22 = getelementptr i8, ptr %seen_s15142, i64 0
  call void @llvm.memset.p0.i64(ptr %t22, i8 0, i64 13, i1 false)  ; cleared
  %t23 = getelementptr i8, ptr %seen_s15142, i64 0
  %t25 = getelementptr i8, ptr %t23, i64 4  ; Handle default
  store i64 0, ptr %t25
  %t27 = getelementptr i8, ptr %t23, i64 12  ; Has_Row default
  store i8 0, ptr %t27
  invoke void @sparrow__sqlite__statement.initialize(ptr %seen_s15142)
          to label %L730 unwind label %L723
L730:
  store i32 2, ptr %t7
  ; [forum_pages.adb:420:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t30 = add i32 1, 0  ; static level of the master in hand
  store i32 %t30, ptr %t31
  %t32 = getelementptr i8, ptr %t31, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t32  ; nothing handed over yet
  %t33 = add i32 1, 0  ; static level of the master in hand
  %t34 = add i32 %t33, 1  ; the callee's activation level
  %t35 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15139, i32 %t34, ptr %t31)
          to label %L731 unwind label %L723
L731:
  %t36 = load i32, ptr %t31  ; the level of the value it returned
  %t37 = getelementptr i8, ptr %t31, i64 8  ; the coextensions a result hands over
  %t38 = load i64, ptr %t37  ; the coextensions it handed over
  %t39 = getelementptr i8, ptr %t35, i64 0  ; field
  %t40 = load ptr, ptr %t39  ; .Element
  %t41 = icmp eq ptr %t40, null
  br i1 %t41, label %L732, label %L733, !prof !0
L732:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  %t43 = inttoptr i64 %t42 to ptr
  store ptr %t43, ptr @__current_exception  ; access check (null dereference)
  %t44 = load ptr, ptr @__pending_detail
  store ptr %t44, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L722
L733:
  %t46 = getelementptr [50 x i8], ptr @.str152, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd152, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t40, ptr %seen_s15142, {ptr, ptr} %fat)
          to label %L734 unwind label %L723
L734:
  ; [forum_pages.adb:421:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t50 = add i32 0, 1
  %t53 = icmp sge i32 %t50, 1
  %t54 = icmp sle i32 %t50, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L736, label %L735, !prof !1
L735:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; bound check
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L722
L736:
  ; apply Integer_Parameter (function)
  %t60 = getelementptr [2 x i8], ptr @.str153, i64 0, i64 0
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd153, 1
  %t63 = add i32 0, 0
  %t64 = sext i32 %t63 to i64
  %t65 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15139, {ptr, ptr} %fat.62, i64 %t64)
          to label %L737 unwind label %L723
L737:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %seen_s15142, i32 %t50, i64 %t65)
          to label %L738 unwind label %L723
L738:
  ; [forum_pages.adb:422:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %seen_s15142)
          to label %L739 unwind label %L723
L739:
  ; [forum_pages.adb:423:7]
  ; CALL Thread_Page
  ; apply Thread_Page (procedure)
  %t70 = getelementptr [0 x i8], ptr @.str154, i64 0, i64 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd154, 1
  %t73 = getelementptr [0 x i8], ptr @.str155, i64 0, i64 0
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %t73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr @.bnd155, 1
  invoke void @forum_pages__thread_page_s2270447715(ptr %request_s15139, ptr %response_s15140, ptr %session_s15141, {ptr, ptr} %fat.72, {ptr, ptr} %fat.75)
          to label %L740 unwind label %L723
L740:
  br label %L741
L723:
  %t76 = landingpad { ptr, i32 }
          cleanup
  br label %L722
L721:
  %t77 = call i64 @__ada_current_exception()
  %t78 = load ptr, ptr @__reported_detail
  %t79 = call ptr @__ada_master_current()
  store ptr %t79, ptr %t80
  br label %L742
L744:
  %t81 = load ptr, ptr %t80
  call void @__ada_master_unwind(ptr %t81)
  br label %L743
L742:
  br label %L746
L746:
  %t82 = load i32, ptr %t7
  switch i32 %t82, label %L747 [ i32 1, label %L748 i32 2, label %L749 ]
L749:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %seen_s15142)
          to label %L750 unwind label %L745
L750:
  br label %L746
L748:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15141)
          to label %L751 unwind label %L745
L751:
  br label %L746
L745:
  %t87 = landingpad { ptr, i32 }
          cleanup
  br label %L744
L743:
  store i8 1, ptr @__finalize_failed
  br label %L746
L747:
  %t88 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L752, label %L753, !prof !0
L752:
  br label %L754
L754:
  %t90 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t90)  ; a Finalize propagated an exception
  unreachable
L753:
  store ptr %t78, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t77)  ; propagates after finalization
  unreachable
L741:
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L755
L757:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L756
L755:
  br label %L759
L759:
  %t94 = load i32, ptr %t7
  switch i32 %t94, label %L760 [ i32 1, label %L761 i32 2, label %L762 ]
L762:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %seen_s15142)
          to label %L763 unwind label %L758
L763:
  br label %L759
L761:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15141)
          to label %L764 unwind label %L758
L764:
  br label %L759
L758:
  %t99 = landingpad { ptr, i32 }
          cleanup
  br label %L757
L756:
  store i8 1, ptr @__finalize_failed
  br label %L759
L760:
  %t100 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t101 = icmp ne i8 %t100, 0
  br i1 %t101, label %L765, label %L766, !prof !0
L765:
  br label %L754  ; a Finalize propagated an exception
L766:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Members
  ; [forum_pages.adb:426:4]
; ============================================================
define void @forum_pages__members_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15145 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %data_s15146 = alloca [28 x i8], align 8  ; record type
  %list_s15147 = alloca [13 x i8], align 8  ; record type
  %t47 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t223 = alloca ptr
  %t237 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L768, label %L767, !prof !1  ; stack extent probe
L767:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L768
L768:
  %request_s15143 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15144 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L769
L771:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L770
L769:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L773
L775:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L774
L773:
  ; [forum_pages.adb:427:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15143)
          to label %L777 unwind label %L776
L777:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15145, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L778
L776:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L775
L774:
  br label %L771  ; reraise into the enclosing frame
L778:
  ; [forum_pages.adb:428:7]
  ; VAR Data : ptr
  %t22 = getelementptr i8, ptr %data_s15146, i64 0
  call void @llvm.memset.p0.i64(ptr %t22, i8 0, i64 28, i1 false)  ; cleared
  %t23 = getelementptr i8, ptr %data_s15146, i64 0
  %t24 = add i32 0, 0
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L780, label %L779, !prof !1
L779:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  %t31 = inttoptr i64 %t30 to ptr
  store ptr %t31, ptr @__current_exception  ; bound check
  %t32 = load ptr, ptr @__pending_detail
  store ptr %t32, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L771
L780:
  %t33 = getelementptr i8, ptr %t23, i64 20  ; Total default
  store i32 %t24, ptr %t33
  %t35 = getelementptr i8, ptr %t23, i64 24  ; Scope_Total default
  store i32 0, ptr %t35
  %t36 = getelementptr i8, ptr %t23, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t36  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s15146)
          to label %L781 unwind label %L772
L781:
  store i32 2, ptr %t7
  ; [forum_pages.adb:429:7]
  ; VAR List : ptr
  %t38 = getelementptr i8, ptr %list_s15147, i64 0
  call void @llvm.memset.p0.i64(ptr %t38, i8 0, i64 13, i1 false)  ; cleared
  %t39 = getelementptr i8, ptr %list_s15147, i64 0
  %t41 = getelementptr i8, ptr %t39, i64 4  ; Handle default
  store i64 0, ptr %t41
  %t43 = getelementptr i8, ptr %t39, i64 12  ; Has_Row default
  store i8 0, ptr %t43
  invoke void @sparrow__sqlite__statement.initialize(ptr %list_s15147)
          to label %L782 unwind label %L772
L782:
  store i32 3, ptr %t7
  ; [forum_pages.adb:431:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t46 = add i32 1, 0  ; static level of the master in hand
  store i32 %t46, ptr %t47
  %t48 = getelementptr i8, ptr %t47, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t48  ; nothing handed over yet
  %t49 = add i32 1, 0  ; static level of the master in hand
  %t50 = add i32 %t49, 1  ; the callee's activation level
  %t51 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15143, i32 %t50, ptr %t47)
          to label %L783 unwind label %L772
L783:
  %t52 = load i32, ptr %t47  ; the level of the value it returned
  %t53 = getelementptr i8, ptr %t47, i64 8  ; the coextensions a result hands over
  %t54 = load i64, ptr %t53  ; the coextensions it handed over
  %t55 = getelementptr i8, ptr %t51, i64 0  ; field
  %t56 = load ptr, ptr %t55  ; .Element
  %t57 = icmp eq ptr %t56, null
  br i1 %t57, label %L784, label %L785, !prof !0
L784:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  %t59 = inttoptr i64 %t58 to ptr
  store ptr %t59, ptr @__current_exception  ; access check (null dereference)
  %t60 = load ptr, ptr @__pending_detail
  store ptr %t60, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L771
L785:
  %t62 = getelementptr [73 x i8], ptr @.str156, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd156, 1
  ; apply Rank_Of (function)
  %t65 = getelementptr [5 x i8], ptr @.str157, i64 0, i64 0
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd157, 1
  %t68 = invoke {ptr, ptr} @forum_pages__rank_of_s2511072277({ptr, ptr} %fat.67)
          to label %L786 unwind label %L772
L786:
  %t69 = getelementptr [8 x i8], ptr @.str158, i64 0, i64 0
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %t69, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr @.bnd158, 1
  %t72 = getelementptr [50 x i8], ptr @.str159, i64 0, i64 0
  %fat.data.73 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.74 = insertvalue {ptr, ptr} %fat.data.73, ptr @.bnd159, 1
  %t75 = getelementptr [86 x i8], ptr @.str160, i64 0, i64 0
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr @.bnd160, 1
  %t78 = getelementptr [36 x i8], ptr @.str161, i64 0, i64 0
  %fat.data.79 = insertvalue {ptr, ptr} undef, ptr %t78, 0
  %fat.80 = insertvalue {ptr, ptr} %fat.data.79, ptr @.bnd161, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.87 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %fat.71, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %a.data.98 = extractvalue {ptr, ptr} %fat.71, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.74, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %a.data.104 = extractvalue {ptr, ptr} %fat.74, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %fat.77, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %a.data.110 = extractvalue {ptr, ptr} %fat.77, 0
  %a.bounds.111 = extractvalue {ptr, ptr} %fat.80, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %a.data.116 = extractvalue {ptr, ptr} %fat.80, 0
  %t117 = sext i32 %a1.first to i64
  %t118 = sext i32 %a1.last to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = sext i32 %a1.first.89 to i64
  %t124 = sext i32 %a1.last.91 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = add i64 %t122, %t128
  %t130 = sext i32 %a1.first.95 to i64
  %t131 = sext i32 %a1.last.97 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = add i64 %t129, %t135
  %t137 = sext i32 %a1.first.101 to i64
  %t138 = sext i32 %a1.last.103 to i64
  %t139 = sub i64 %t138, %t137
  %t140 = add i64 %t139, 1
  %t141 = icmp sgt i64 %t137, %t138
  %t142 = select i1 %t141, i64 0, i64 %t140
  %t143 = add i64 %t136, %t142
  %t144 = sext i32 %a1.first.107 to i64
  %t145 = sext i32 %a1.last.109 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = add i64 %t143, %t149
  %t151 = sext i32 %a1.first.113 to i64
  %t152 = sext i32 %a1.last.115 to i64
  %t153 = sub i64 %t152, %t151
  %t154 = add i64 %t153, 1
  %t155 = icmp sgt i64 %t151, %t152
  %t156 = select i1 %t155, i64 0, i64 %t154
  %t157 = add i64 %t150, %t156
  %t158 = icmp eq i64 %t122, 0
  %t159 = select i1 %t158, i32 %a1.first.89, i32 %a1.first  ; result low (null-left → right's low)
  %t160 = icmp eq i64 %t129, 0
  %t161 = select i1 %t160, i32 %a1.first.95, i32 %t159  ; result low (null-left → right's low)
  %t162 = icmp eq i64 %t136, 0
  %t163 = select i1 %t162, i32 %a1.first.101, i32 %t161  ; result low (null-left → right's low)
  %t164 = icmp eq i64 %t143, 0
  %t165 = select i1 %t164, i32 %a1.first.107, i32 %t163  ; result low (null-left → right's low)
  %t166 = icmp eq i64 %t150, 0
  %t167 = select i1 %t166, i32 %a1.first.113, i32 %t165  ; result low (null-left → right's low)
  %t168 = sext i32 %t167 to i64
  %t169 = add i64 %t168, %t157
  %t170 = sub i64 %t169, 1  ; low + total_len - 1
  %t171 = sext i32 %a1.last.115 to i64
  %t172 = select i1 %t166, i64 %t171, i64 %t170  ; result high (null-left → right's high)
  %t173 = icmp ne i64 %t157, 0
  %t175 = sext i32 2147483647 to i64
  %t176 = icmp sgt i64 %t172, %t175
  %t177 = and i1 %t176, %t173  ; upper-bound check (non-null result)
  br i1 %t177, label %L787, label %L788, !prof !0
L787:
  %t178 = ptrtoint ptr @__exc.constraint_error to i64
  %t179 = inttoptr i64 %t178 to ptr
  store ptr %t179, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t180 = load ptr, ptr @__pending_detail
  store ptr %t180, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L771
L788:
  %a.block.bytes = add i64 %t157, 8  ; bounds and elements together
  %a.bounds.182 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L789 unwind label %L772
L789:
  %a.data.183 = getelementptr i8, ptr %a.bounds.182, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.183, ptr %a.data, i64 %t122, i1 false)
  %t184 = getelementptr i8, ptr %a.data.183, i64 %t122
  call void @llvm.memcpy.p0.p0.i64(ptr %t184, ptr %a.data.92, i64 %t128, i1 false)
  %t185 = add i64 %t122, %t128  ; past operand 2
  %t186 = getelementptr i8, ptr %a.data.183, i64 %t185
  call void @llvm.memcpy.p0.p0.i64(ptr %t186, ptr %a.data.98, i64 %t135, i1 false)
  %t187 = add i64 %t185, %t135  ; past operand 3
  %t188 = getelementptr i8, ptr %a.data.183, i64 %t187
  call void @llvm.memcpy.p0.p0.i64(ptr %t188, ptr %a.data.104, i64 %t142, i1 false)
  %t189 = add i64 %t187, %t142  ; past operand 4
  %t190 = getelementptr i8, ptr %a.data.183, i64 %t189
  call void @llvm.memcpy.p0.p0.i64(ptr %t190, ptr %a.data.110, i64 %t149, i1 false)
  %t191 = add i64 %t189, %t149  ; past operand 5
  %t192 = getelementptr i8, ptr %a.data.183, i64 %t191
  call void @llvm.memcpy.p0.p0.i64(ptr %t192, ptr %a.data.116, i64 %t156, i1 false)
  %t193 = trunc i64 %t172 to i32
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.182, i32 0
  store i32 %t167, ptr %a1.first.addr.194
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.182, i32 1
  store i32 %t193, ptr %a1.last.addr.195
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %a.data.183, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr %a.bounds.182, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t56, ptr %list_s15147, {ptr, ptr} %fat.197)
          to label %L790 unwind label %L772
L790:
  ; [forum_pages.adb:437:7]
  ; CALL Add_Statement_Rows
  ; apply Add_Statement_Rows (procedure)
  %t199 = getelementptr [7 x i8], ptr @.str162, i64 0, i64 0
  %fat.data.200 = insertvalue {ptr, ptr} undef, ptr %t199, 0
  %fat.201 = insertvalue {ptr, ptr} %fat.data.200, ptr @.bnd162, 1
  invoke void @forum_pages__add_statement_rows_s2286823457(ptr %data_s15146, {ptr, ptr} %fat.201, ptr %list_s15147, i32 0)
          to label %L791 unwind label %L772
L791:
  ; [forum_pages.adb:438:7]
  ; CALL Set
  ; apply Set (procedure)
  %t205 = getelementptr [5 x i8], ptr @.str163, i64 0, i64 0
  %fat.data.206 = insertvalue {ptr, ptr} undef, ptr %t205, 0
  %fat.207 = insertvalue {ptr, ptr} %fat.data.206, ptr @.bnd163, 1
  %t208 = getelementptr [7 x i8], ptr @.str164, i64 0, i64 0
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %t208, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr @.bnd164, 1
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15146, {ptr, ptr} %fat.207, {ptr, ptr} %fat.210, i32 0)
          to label %L792 unwind label %L772
L792:
  ; [forum_pages.adb:439:7]
  ; CALL Render_Page
  ; apply Render_Page (procedure)
  %t214 = getelementptr [7 x i8], ptr @.str165, i64 0, i64 0
  %fat.data.215 = insertvalue {ptr, ptr} undef, ptr %t214, 0
  %fat.216 = insertvalue {ptr, ptr} %fat.data.215, ptr @.bnd165, 1
  invoke void @forum_pages__render_page_s3206373324(ptr %response_s15144, ptr %session_s15145, {ptr, ptr} %fat.216, ptr %data_s15146, i16 200)
          to label %L793 unwind label %L772
L793:
  br label %L794
L772:
  %t219 = landingpad { ptr, i32 }
          cleanup
  br label %L771
L770:
  %t220 = call i64 @__ada_current_exception()
  %t221 = load ptr, ptr @__reported_detail
  %t222 = call ptr @__ada_master_current()
  store ptr %t222, ptr %t223
  br label %L795
L797:
  %t224 = load ptr, ptr %t223
  call void @__ada_master_unwind(ptr %t224)
  br label %L796
L795:
  br label %L799
L799:
  %t225 = load i32, ptr %t7
  switch i32 %t225, label %L800 [ i32 1, label %L801 i32 2, label %L802 i32 3, label %L803 ]
L803:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %list_s15147)
          to label %L804 unwind label %L798
L804:
  br label %L799
L802:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15146)
          to label %L805 unwind label %L798
L805:
  br label %L799
L801:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15145)
          to label %L806 unwind label %L798
L806:
  br label %L799
L798:
  %t232 = landingpad { ptr, i32 }
          cleanup
  br label %L797
L796:
  store i8 1, ptr @__finalize_failed
  br label %L799
L800:
  %t233 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t234 = icmp ne i8 %t233, 0
  br i1 %t234, label %L807, label %L808, !prof !0
L807:
  br label %L809
L809:
  %t235 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t235)  ; a Finalize propagated an exception
  unreachable
L808:
  store ptr %t221, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t220)  ; propagates after finalization
  unreachable
L794:
  %t236 = call ptr @__ada_master_current()
  store ptr %t236, ptr %t237
  br label %L810
L812:
  %t238 = load ptr, ptr %t237
  call void @__ada_master_unwind(ptr %t238)
  br label %L811
L810:
  br label %L814
L814:
  %t239 = load i32, ptr %t7
  switch i32 %t239, label %L815 [ i32 1, label %L816 i32 2, label %L817 i32 3, label %L818 ]
L818:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %list_s15147)
          to label %L819 unwind label %L813
L819:
  br label %L814
L817:
  store i32 1, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15146)
          to label %L820 unwind label %L813
L820:
  br label %L814
L816:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15145)
          to label %L821 unwind label %L813
L821:
  br label %L814
L813:
  %t246 = landingpad { ptr, i32 }
          cleanup
  br label %L812
L811:
  store i8 1, ptr @__finalize_failed
  br label %L814
L815:
  %t247 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t248 = icmp ne i8 %t247, 0
  br i1 %t248, label %L822, label %L823, !prof !0
L822:
  br label %L809  ; a Finalize propagated an exception
L823:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Events
  ; [forum_pages.adb:442:4]
; ============================================================
define void @forum_pages__events_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  %t16 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L825, label %L824, !prof !1  ; stack extent probe
L824:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L825
L825:
  %request_s15148 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15149 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [forum_pages.adb:444:7]
  ; CALL Begin_Events
  ; apply Begin_Events (procedure)
  %t6 = add i32 0, 5000
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L827, label %L826, !prof !1
L826:
  br label %L828
L828:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L827:
  call void @sparrow__http__event_streams__begin_events_s2792967428(ptr %response_s15149, i32 %t6)
  ; [forum_pages.adb:445:7]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Connection (function)
  %t15 = call i128 @sparrow__http__requests__connection_s3804695972(ptr %request_s15148)
  store i128 %t15, ptr %t16, align 8
  call void @sparrow__http__streams__add_s2742914731(ptr @forum_pages__watchers, ptr %t16)
  %t18 = getelementptr i8, ptr @forum_pages__watchers, i64 0  ; field
  %t19 = load i32, ptr %t18  ; .Capacity
  %t20 = icmp eq i32 %t19, 1024
  br i1 %t20, label %L830, label %L829, !prof !1
L829:
  br label %L828  ; discriminant check failed
L830:
  ret void
}

  ; [forum_pages.adb:451:4]
  ; CONST Max_Title : i32
  ; [forum_pages.adb:452:4]
  ; CONST Max_Body : i32

; ============================================================
; PROCEDURE New_Thread
  ; [forum_pages.adb:454:4]
; ============================================================
define void @forum_pages__new_thread_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15154 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %board_s15155 = alloca i64
  %here_s15156 = alloca {ptr, ptr}
  %title_s15157 = alloca {ptr, ptr}
  %text_of_s15158 = alloca {ptr, ptr}
  %db__renamed_addr_s15159 = alloca ptr  ; renamed address slot
  %t108 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %insert_s15161 = alloca [13 x i8], align 8  ; record type
  %id_s15162 = alloca i64
  %t138 = alloca ptr
  %t167 = alloca ptr
  %t198 = alloca ptr
  %t268 = alloca ptr
  %t485 = alloca ptr
  %t497 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L832, label %L831, !prof !1  ; stack extent probe
L831:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L832
L832:
  %request_s15152 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15153 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L833
L835:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L834
L833:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L837
L839:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L838
L837:
  ; [forum_pages.adb:455:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15152)
          to label %L841 unwind label %L840
L841:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15154, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L842
L840:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L839
L838:
  br label %L835  ; reraise into the enclosing frame
L842:
  ; [forum_pages.adb:456:7]
  ; CONST Board : i64
  ; apply Integer_Parameter (function)
  %t23 = getelementptr [2 x i8], ptr @.str166, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd166, 1
  %t26 = add i32 0, 0
  %t27 = sext i32 %t26 to i64
  %t28 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15152, {ptr, ptr} %fat, i64 %t27)
          to label %L843 unwind label %L836
L843:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t28, ptr %board_s15155
  ; [forum_pages.adb:457:7]
  ; CONST Here : {ptr, ptr}
  %t29 = getelementptr [8 x i8], ptr @.str167, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd167, 1
  ; apply Image (function)
  %t32 = load i64, ptr %board_s15155
  %t33 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t32)
          to label %L844 unwind label %L836
L844:
  %a.bounds = extractvalue {ptr, ptr} %fat.31, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.31, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %a.data.45 = extractvalue {ptr, ptr} %t33, 0
  %t46 = sext i32 %a1.first to i64
  %t47 = sext i32 %a1.last to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = sext i32 %a1.first.42 to i64
  %t53 = sext i32 %a1.last.44 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = add i64 %t51, %t57
  %t59 = icmp eq i64 %t51, 0
  %t60 = select i1 %t59, i32 %a1.first.42, i32 %a1.first  ; result low (null-left → right's low)
  %t61 = sext i32 %t60 to i64
  %t62 = add i64 %t61, %t58
  %t63 = sub i64 %t62, 1  ; low + total_len - 1
  %t64 = sext i32 %a1.last.44 to i64
  %t65 = select i1 %t59, i64 %t64, i64 %t63  ; result high (null-left → right's high)
  %t66 = icmp ne i64 %t58, 0
  %t68 = sext i32 2147483647 to i64
  %t69 = icmp sgt i64 %t65, %t68
  %t70 = and i1 %t69, %t66  ; upper-bound check (non-null result)
  br i1 %t70, label %L845, label %L846, !prof !0
L845:
  %t71 = ptrtoint ptr @__exc.constraint_error to i64
  %t72 = inttoptr i64 %t71 to ptr
  store ptr %t72, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t73 = load ptr, ptr @__pending_detail
  store ptr %t73, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L846:
  %a.block.bytes = add i64 %t58, 8  ; bounds and elements together
  %stack.now.75 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.76 = ptrtoint ptr %stack.now.75 to i64
  %frame.reaches = sub i64 %stack.now.addr.76, %a.block.bytes  ; where this frame reaches
  %stack.floor.78 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.79 = icmp ugt i64 %frame.reaches, %stack.floor.78
  br i1 %stack.fits.79, label %L848, label %L847, !prof !1  ; stack extent probe
L847:
  invoke void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
          to label %L849 unwind label %L836
L849:
  br label %L848
L848:
  %t80 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t80)
  %a.data.81 = getelementptr i8, ptr %t80, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.81, ptr %a.data, i64 %t51, i1 false)
  %t82 = getelementptr i8, ptr %a.data.81, i64 %t51
  call void @llvm.memcpy.p0.p0.i64(ptr %t82, ptr %a.data.45, i64 %t57, i1 false)
  %t83 = trunc i64 %t65 to i32
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %t80, i32 0
  store i32 %t60, ptr %a1.first.addr.84
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %t80, i32 1
  store i32 %t83, ptr %a1.last.addr.85
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %a.data.81, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr %t80, 1
  store {ptr, ptr} %fat.87, ptr %here_s15156  ; the object IS the result
  ; [forum_pages.adb:458:7]
  ; CONST Title : {ptr, ptr}
  ; apply Trimmed (function)
  ; apply Form_Text (function)
  %t89 = getelementptr [5 x i8], ptr @.str168, i64 0, i64 0
  %fat.data.90 = insertvalue {ptr, ptr} undef, ptr %t89, 0
  %fat.91 = insertvalue {ptr, ptr} %fat.data.90, ptr @.bnd168, 1
  %t92 = getelementptr [0 x i8], ptr @.str169, i64 0, i64 0
  %fat.data.93 = insertvalue {ptr, ptr} undef, ptr %t92, 0
  %fat.94 = insertvalue {ptr, ptr} %fat.data.93, ptr @.bnd169, 1
  %t95 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15152, {ptr, ptr} %fat.91, {ptr, ptr} %fat.94)
          to label %L850 unwind label %L836
L850:
  %t96 = invoke {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %t95)
          to label %L851 unwind label %L836
L851:
  store {ptr, ptr} %t96, ptr %title_s15157  ; the object IS the result
  ; [forum_pages.adb:459:7]
  ; CONST Text_Of : {ptr, ptr}
  ; apply Trimmed (function)
  ; apply Form_Text (function)
  %t98 = getelementptr [4 x i8], ptr @.str170, i64 0, i64 0
  %fat.data.99 = insertvalue {ptr, ptr} undef, ptr %t98, 0
  %fat.100 = insertvalue {ptr, ptr} %fat.data.99, ptr @.bnd170, 1
  %t101 = getelementptr [0 x i8], ptr @.str171, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd171, 1
  %t104 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15152, {ptr, ptr} %fat.100, {ptr, ptr} %fat.103)
          to label %L852 unwind label %L836
L852:
  %t105 = invoke {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %t104)
          to label %L853 unwind label %L836
L853:
  store {ptr, ptr} %t105, ptr %text_of_s15158  ; the object IS the result
  ; apply Worker_Database (function)
  %t107 = add i32 1, 0  ; static level of the master in hand
  store i32 %t107, ptr %t108
  %t109 = getelementptr i8, ptr %t108, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t109  ; nothing handed over yet
  %t110 = add i32 1, 0  ; static level of the master in hand
  %t111 = add i32 %t110, 1  ; the callee's activation level
  %t112 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15152, i32 %t111, ptr %t108)
          to label %L854 unwind label %L836
L854:
  %t113 = load i32, ptr %t108  ; the level of the value it returned
  %t114 = getelementptr i8, ptr %t108, i64 8  ; the coextensions a result hands over
  %t115 = load i64, ptr %t114  ; the coextensions it handed over
  %t116 = getelementptr i8, ptr %t112, i64 0  ; field
  %t117 = load ptr, ptr %t116  ; .Element
  %t118 = icmp eq ptr %t117, null
  br i1 %t118, label %L855, label %L856, !prof !0
L855:
  %t119 = ptrtoint ptr @__exc.constraint_error to i64
  %t120 = inttoptr i64 %t119 to ptr
  store ptr %t120, ptr @__current_exception  ; access check (null dereference)
  %t121 = load ptr, ptr @__pending_detail
  store ptr %t121, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L856:
  store ptr %t117, ptr %db__renamed_addr_s15159
  ; [forum_pages.adb:461:7]
  ; VAR Insert : ptr
  %t122 = getelementptr i8, ptr %insert_s15161, i64 0
  call void @llvm.memset.p0.i64(ptr %t122, i8 0, i64 13, i1 false)  ; cleared
  %t123 = getelementptr i8, ptr %insert_s15161, i64 0
  %t125 = getelementptr i8, ptr %t123, i64 4  ; Handle default
  store i64 0, ptr %t125
  %t127 = getelementptr i8, ptr %t123, i64 12  ; Has_Row default
  store i8 0, ptr %t127
  invoke void @sparrow__sqlite__statement.initialize(ptr %insert_s15161)
          to label %L857 unwind label %L836
L857:
  store i32 2, ptr %t7
  ; [forum_pages.adb:462:7]
  ; VAR Id : i64
  ; [forum_pages.adb:464:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Form_Is_Ours (function)
  %t132 = invoke i8 @forum_pages__form_is_ours_s4213283068(ptr %request_s15152, ptr %response_s15153, ptr %session_s15154)
          to label %L859 unwind label %L836
L859:
  %t134 = icmp ne i8 %t132, 0
  %t135 = xor i1 %t134, 1
  %t133 = zext i1 %t135 to i8
  %t136 = icmp ne i8 %t133, 0
  br i1 %t136, label %L860, label %L861  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L860:
  ; [forum_pages.adb:465:10]
  ; RETURN from New_Thread
  %t137 = call ptr @__ada_master_current()
  store ptr %t137, ptr %t138
  br label %L862
L864:
  %t139 = load ptr, ptr %t138
  call void @__ada_master_unwind(ptr %t139)
  br label %L863
L862:
  br label %L866
L866:
  %t140 = load i32, ptr %t7
  switch i32 %t140, label %L867 [ i32 1, label %L868 i32 2, label %L869 ]
L869:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L870 unwind label %L865
L870:
  br label %L866
L868:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L871 unwind label %L865
L871:
  br label %L866
L865:
  %t145 = landingpad { ptr, i32 }
          cleanup
  br label %L864
L863:
  store i8 1, ptr @__finalize_failed
  br label %L866
L867:
  %t146 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t147 = icmp ne i8 %t146, 0
  br i1 %t147, label %L872, label %L873, !prof !0
L872:
  %t148 = ptrtoint ptr @__exc.program_error to i64
  %t149 = inttoptr i64 %t148 to ptr
  store ptr %t149, ptr @__current_exception  ; a Finalize propagated an exception
  %t150 = load ptr, ptr @__pending_detail
  store ptr %t150, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L873:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [forum_pages.adb:466:7]
L861:
  ; apply Logged_In (function)
  %t153 = invoke i8 @forum_pages__logged_in_s3407082506(ptr %session_s15154)
          to label %L874 unwind label %L836
L874:
  %t155 = icmp ne i8 %t153, 0
  %t156 = xor i1 %t155, 1
  %t154 = zext i1 %t156 to i8
  %t157 = icmp ne i8 %t154, 0
  br i1 %t157, label %L875, label %L876  ; ELSIF cond
L875:
  ; [forum_pages.adb:467:10]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t160 = getelementptr [6 x i8], ptr @.str172, i64 0, i64 0
  %fat.data.161 = insertvalue {ptr, ptr} undef, ptr %t160, 0
  %fat.162 = insertvalue {ptr, ptr} %fat.data.161, ptr @.bnd172, 1
  %t163 = getelementptr [24 x i8], ptr @.str173, i64 0, i64 0
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr @.bnd173, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15153, ptr %session_s15154, {ptr, ptr} %fat.162, {ptr, ptr} %fat.165)
          to label %L877 unwind label %L836
L877:
  ; [forum_pages.adb:468:10]
  ; RETURN from New_Thread
  %t166 = call ptr @__ada_master_current()
  store ptr %t166, ptr %t167
  br label %L878
L880:
  %t168 = load ptr, ptr %t167
  call void @__ada_master_unwind(ptr %t168)
  br label %L879
L878:
  br label %L882
L882:
  %t169 = load i32, ptr %t7
  switch i32 %t169, label %L883 [ i32 1, label %L884 i32 2, label %L885 ]
L885:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L886 unwind label %L881
L886:
  br label %L882
L884:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L887 unwind label %L881
L887:
  br label %L882
L881:
  %t174 = landingpad { ptr, i32 }
          cleanup
  br label %L880
L879:
  store i8 1, ptr @__finalize_failed
  br label %L882
L883:
  %t175 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t176 = icmp ne i8 %t175, 0
  br i1 %t176, label %L888, label %L889, !prof !0
L888:
  %t177 = ptrtoint ptr @__exc.program_error to i64
  %t178 = inttoptr i64 %t177 to ptr
  store ptr %t178, ptr @__current_exception  ; a Finalize propagated an exception
  %t179 = load ptr, ptr @__pending_detail
  store ptr %t179, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L889:
  %ss.mark.held.180 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.180)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #2
  ; [forum_pages.adb:469:7]
L876:
  ; apply Count_Of (function)
  %t181 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  %t182 = getelementptr [41 x i8], ptr @.str174, i64 0, i64 0
  %fat.data.183 = insertvalue {ptr, ptr} undef, ptr %t182, 0
  %fat.184 = insertvalue {ptr, ptr} %fat.data.183, ptr @.bnd174, 1
  %t185 = load i64, ptr %board_s15155
  %t186 = invoke i32 @forum_pages__count_of_s2359119987(ptr %t181, {ptr, ptr} %fat.184, i64 %t185)
          to label %L890 unwind label %L836
L890:
  %t187 = add i32 0, 0
  %t188 = icmp eq i32 %t186, %t187
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br i1 %t190, label %L891, label %L892  ; ELSIF cond
L891:
  ; [forum_pages.adb:470:10]
  ; CALL Send
  ; apply Send (procedure)
  %t193 = getelementptr [23 x i8], ptr @.str175, i64 0, i64 0
  %fat.data.194 = insertvalue {ptr, ptr} undef, ptr %t193, 0
  %fat.195 = insertvalue {ptr, ptr} %fat.data.194, ptr @.bnd175, 1
  %t196 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s15153, i16 404, {ptr, ptr} %fat.195, {ptr, ptr} %t196)
          to label %L893 unwind label %L836
L893:
  ; [forum_pages.adb:471:10]
  ; RETURN from New_Thread
  %t197 = call ptr @__ada_master_current()
  store ptr %t197, ptr %t198
  br label %L894
L896:
  %t199 = load ptr, ptr %t198
  call void @__ada_master_unwind(ptr %t199)
  br label %L895
L894:
  br label %L898
L898:
  %t200 = load i32, ptr %t7
  switch i32 %t200, label %L899 [ i32 1, label %L900 i32 2, label %L901 ]
L901:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L902 unwind label %L897
L902:
  br label %L898
L900:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L903 unwind label %L897
L903:
  br label %L898
L897:
  %t205 = landingpad { ptr, i32 }
          cleanup
  br label %L896
L895:
  store i8 1, ptr @__finalize_failed
  br label %L898
L899:
  %t206 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t207 = icmp ne i8 %t206, 0
  br i1 %t207, label %L904, label %L905, !prof !0
L904:
  %t208 = ptrtoint ptr @__exc.program_error to i64
  %t209 = inttoptr i64 %t208 to ptr
  store ptr %t209, ptr @__current_exception  ; a Finalize propagated an exception
  %t210 = load ptr, ptr @__pending_detail
  store ptr %t210, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L905:
  %ss.mark.held.211 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.211)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #3
  ; [forum_pages.adb:472:7]
L892:
  %t213 = load {ptr, ptr}, ptr %title_s15157
  %a.bounds.214 = extractvalue {ptr, ptr} %t213, 1
  %a1.first.addr.215 = getelementptr inbounds i32, ptr %a.bounds.214, i32 0
  %a1.first.216 = load i32, ptr %a1.first.addr.215
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  %a1.last.218 = load i32, ptr %a1.last.addr.217
  %t219 = sext i32 %a1.first.216 to i64
  %t220 = sext i32 %a1.last.218 to i64
  %t221 = sub i64 %t220, %t219
  %t222 = add i64 %t221, 1
  %t223 = icmp sgt i64 %t219, %t220
  %t224 = select i1 %t223, i64 0, i64 %t222
  %t225 = add i32 0, 1
  %t227 = sext i32 %t225 to i64
  %t228 = sext i32 120 to i64
  %t229 = icmp sge i64 %t224, %t227
  %t230 = icmp sle i64 %t224, %t228
  %t231 = and i1 %t229, %t230
  %t232 = xor i1 %t231, 1
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br label %Lorelse_check908
Lorelse_check908:
  br i1 %t234, label %Lorelse_done907, label %Lorelse_right906
Lorelse_right906:
  %t236 = load {ptr, ptr}, ptr %text_of_s15158
  %a.bounds.237 = extractvalue {ptr, ptr} %t236, 1
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.239 = load i32, ptr %a1.first.addr.238
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.241 = load i32, ptr %a1.last.addr.240
  %t242 = sext i32 %a1.first.239 to i64
  %t243 = sext i32 %a1.last.241 to i64
  %t244 = sub i64 %t243, %t242
  %t245 = add i64 %t244, 1
  %t246 = icmp sgt i64 %t242, %t243
  %t247 = select i1 %t246, i64 0, i64 %t245
  %t248 = add i32 0, 1
  %t250 = sext i32 %t248 to i64
  %t251 = sext i32 10000 to i64
  %t252 = icmp sge i64 %t247, %t250
  %t253 = icmp sle i64 %t247, %t251
  %t254 = and i1 %t252, %t253
  %t255 = xor i1 %t254, 1
  %t256 = zext i1 %t255 to i8
  %t257 = icmp ne i8 %t256, 0
  br label %Lorelse_merge909
Lorelse_merge909:
  br label %Lorelse_done907
Lorelse_done907:
  %t258 = phi i1 [ true, %Lorelse_check908 ], [ %t257, %Lorelse_merge909 ]
  %t259 = zext i1 %t258 to i8
  %t260 = icmp ne i8 %t259, 0
  br i1 %t260, label %L910, label %L911  ; ELSIF cond
L910:
  ; [forum_pages.adb:473:10]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t263 = load {ptr, ptr}, ptr %here_s15156
  %t264 = getelementptr [59 x i8], ptr @.str176, i64 0, i64 0
  %fat.data.265 = insertvalue {ptr, ptr} undef, ptr %t264, 0
  %fat.266 = insertvalue {ptr, ptr} %fat.data.265, ptr @.bnd176, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15153, ptr %session_s15154, {ptr, ptr} %t263, {ptr, ptr} %fat.266)
          to label %L912 unwind label %L836
L912:
  ; [forum_pages.adb:474:10]
  ; RETURN from New_Thread
  %t267 = call ptr @__ada_master_current()
  store ptr %t267, ptr %t268
  br label %L913
L915:
  %t269 = load ptr, ptr %t268
  call void @__ada_master_unwind(ptr %t269)
  br label %L914
L913:
  br label %L917
L917:
  %t270 = load i32, ptr %t7
  switch i32 %t270, label %L918 [ i32 1, label %L919 i32 2, label %L920 ]
L920:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L921 unwind label %L916
L921:
  br label %L917
L919:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L922 unwind label %L916
L922:
  br label %L917
L916:
  %t275 = landingpad { ptr, i32 }
          cleanup
  br label %L915
L914:
  store i8 1, ptr @__finalize_failed
  br label %L917
L918:
  %t276 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t277 = icmp ne i8 %t276, 0
  br i1 %t277, label %L923, label %L924, !prof !0
L923:
  %t278 = ptrtoint ptr @__exc.program_error to i64
  %t279 = inttoptr i64 %t278 to ptr
  store ptr %t279, ptr @__current_exception  ; a Finalize propagated an exception
  %t280 = load ptr, ptr @__pending_detail
  store ptr %t280, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L924:
  %ss.mark.held.281 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.281)  ; leaving every secondary stack master
  ret void
L911:
  br label %L858
  ; -- END IF
L858:
  ; [forum_pages.adb:477:7]
  ; CALL Begin_Transaction
  ; apply Begin_Transaction (procedure)
  %t282 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  invoke void @sparrow__sqlite__begin_transaction_s2972845642(ptr %t282, i8 1)
          to label %L925 unwind label %L836
L925:
  ; [forum_pages.adb:478:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t284 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  %t286 = getelementptr [62 x i8], ptr @.str177, i64 0, i64 0
  %fat.data.287 = insertvalue {ptr, ptr} undef, ptr %t286, 0
  %fat.288 = insertvalue {ptr, ptr} %fat.data.287, ptr @.bnd177, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t284, ptr %insert_s15161, {ptr, ptr} %fat.288)
          to label %L926 unwind label %L836
L926:
  ; [forum_pages.adb:479:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t290 = add i32 0, 1
  %t293 = icmp sge i32 %t290, 1
  %t294 = icmp sle i32 %t290, 2147483647
  %t295 = and i1 %t293, %t294
  br i1 %t295, label %L928, label %L927, !prof !1
L927:
  %t296 = ptrtoint ptr @__exc.constraint_error to i64
  %t297 = inttoptr i64 %t296 to ptr
  store ptr %t297, ptr @__current_exception  ; bound check
  %t298 = load ptr, ptr @__pending_detail
  store ptr %t298, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L928:
  %t299 = load {ptr, ptr}, ptr %title_s15157
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s15161, i32 %t290, {ptr, ptr} %t299)
          to label %L929 unwind label %L836
L929:
  ; [forum_pages.adb:480:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t301 = add i32 0, 2
  %t304 = icmp sge i32 %t301, 1
  %t305 = icmp sle i32 %t301, 2147483647
  %t306 = and i1 %t304, %t305
  br i1 %t306, label %L931, label %L930, !prof !1
L930:
  %t307 = ptrtoint ptr @__exc.constraint_error to i64
  %t308 = inttoptr i64 %t307 to ptr
  store ptr %t308, ptr @__current_exception  ; bound check
  %t309 = load ptr, ptr @__pending_detail
  store ptr %t309, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L931:
  ; apply User_Id (function)
  %t311 = invoke i64 @forum_pages__user_id_s4071087634(ptr %session_s15154)
          to label %L932 unwind label %L836
L932:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15161, i32 %t301, i64 %t311)
          to label %L933 unwind label %L836
L933:
  ; [forum_pages.adb:481:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t313 = add i32 0, 3
  %t316 = icmp sge i32 %t313, 1
  %t317 = icmp sle i32 %t313, 2147483647
  %t318 = and i1 %t316, %t317
  br i1 %t318, label %L935, label %L934, !prof !1
L934:
  %t319 = ptrtoint ptr @__exc.constraint_error to i64
  %t320 = inttoptr i64 %t319 to ptr
  store ptr %t320, ptr @__current_exception  ; bound check
  %t321 = load ptr, ptr @__pending_detail
  store ptr %t321, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L935:
  %t322 = load i64, ptr %board_s15155
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15161, i32 %t313, i64 %t322)
          to label %L936 unwind label %L836
L936:
  ; [forum_pages.adb:482:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %insert_s15161)
          to label %L937 unwind label %L836
L937:
  ; [forum_pages.adb:483:7]
  ; ASSIGN Id :=
  ; apply Last_Insert_Id (function)
  %t324 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  %t325 = invoke i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr %t324)
          to label %L938 unwind label %L836
L938:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t325, ptr %id_s15162  ; assignment
  ; [forum_pages.adb:484:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t327 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  %t329 = getelementptr [60 x i8], ptr @.str178, i64 0, i64 0
  %fat.data.330 = insertvalue {ptr, ptr} undef, ptr %t329, 0
  %fat.331 = insertvalue {ptr, ptr} %fat.data.330, ptr @.bnd178, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t327, ptr %insert_s15161, {ptr, ptr} %fat.331)
          to label %L939 unwind label %L836
L939:
  ; [forum_pages.adb:485:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t333 = add i32 0, 1
  %t336 = icmp sge i32 %t333, 1
  %t337 = icmp sle i32 %t333, 2147483647
  %t338 = and i1 %t336, %t337
  br i1 %t338, label %L941, label %L940, !prof !1
L940:
  %t339 = ptrtoint ptr @__exc.constraint_error to i64
  %t340 = inttoptr i64 %t339 to ptr
  store ptr %t340, ptr @__current_exception  ; bound check
  %t341 = load ptr, ptr @__pending_detail
  store ptr %t341, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L941:
  %t342 = load i64, ptr %id_s15162
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15161, i32 %t333, i64 %t342)
          to label %L942 unwind label %L836
L942:
  ; [forum_pages.adb:486:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t344 = add i32 0, 2
  %t347 = icmp sge i32 %t344, 1
  %t348 = icmp sle i32 %t344, 2147483647
  %t349 = and i1 %t347, %t348
  br i1 %t349, label %L944, label %L943, !prof !1
L943:
  %t350 = ptrtoint ptr @__exc.constraint_error to i64
  %t351 = inttoptr i64 %t350 to ptr
  store ptr %t351, ptr @__current_exception  ; bound check
  %t352 = load ptr, ptr @__pending_detail
  store ptr %t352, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L944:
  ; apply User_Id (function)
  %t354 = invoke i64 @forum_pages__user_id_s4071087634(ptr %session_s15154)
          to label %L945 unwind label %L836
L945:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15161, i32 %t344, i64 %t354)
          to label %L946 unwind label %L836
L946:
  ; [forum_pages.adb:487:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t356 = add i32 0, 3
  %t359 = icmp sge i32 %t356, 1
  %t360 = icmp sle i32 %t356, 2147483647
  %t361 = and i1 %t359, %t360
  br i1 %t361, label %L948, label %L947, !prof !1
L947:
  %t362 = ptrtoint ptr @__exc.constraint_error to i64
  %t363 = inttoptr i64 %t362 to ptr
  store ptr %t363, ptr @__current_exception  ; bound check
  %t364 = load ptr, ptr @__pending_detail
  store ptr %t364, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L948:
  %t365 = load {ptr, ptr}, ptr %text_of_s15158
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s15161, i32 %t356, {ptr, ptr} %t365)
          to label %L949 unwind label %L836
L949:
  ; [forum_pages.adb:488:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %insert_s15161)
          to label %L950 unwind label %L836
L950:
  ; [forum_pages.adb:489:7]
  ; CALL Commit
  ; apply Commit (procedure)
  %t367 = load ptr, ptr %db__renamed_addr_s15159  ; renamed address
  invoke void @sparrow__sqlite__commit_s3041807513(ptr %t367)
          to label %L951 unwind label %L836
L951:
  ; [forum_pages.adb:491:7]
  ; CALL Info
  ; apply Info (procedure)
  %t369 = getelementptr [14 x i8], ptr @.str179, i64 0, i64 0
  %fat.data.370 = insertvalue {ptr, ptr} undef, ptr %t369, 0
  %fat.371 = insertvalue {ptr, ptr} %fat.data.370, ptr @.bnd179, 1
  ; apply Field (function)
  %t372 = getelementptr [6 x i8], ptr @.str180, i64 0, i64 0
  %fat.data.373 = insertvalue {ptr, ptr} undef, ptr %t372, 0
  %fat.374 = insertvalue {ptr, ptr} %fat.data.373, ptr @.bnd180, 1
  %t375 = load i64, ptr %id_s15162
  %t376 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.374, i64 %t375)
          to label %L952 unwind label %L836
L952:
  ; apply Field (function)
  %t377 = getelementptr [4 x i8], ptr @.str181, i64 0, i64 0
  %fat.data.378 = insertvalue {ptr, ptr} undef, ptr %t377, 0
  %fat.379 = insertvalue {ptr, ptr} %fat.data.378, ptr @.bnd181, 1
  ; apply User_Id (function)
  %t381 = invoke i64 @forum_pages__user_id_s4071087634(ptr %session_s15154)
          to label %L953 unwind label %L836
L953:
  %t382 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.379, i64 %t381)
          to label %L954 unwind label %L836
L954:
  %t383 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t384 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t385 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t386 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  invoke void @sparrow__http__log__info_s2184953789(ptr %request_s15152, {ptr, ptr} %fat.371, {ptr, ptr} %t376, {ptr, ptr} %t382, {ptr, ptr} %t383, {ptr, ptr} %t384, {ptr, ptr} %t385, {ptr, ptr} %t386)
          to label %L955 unwind label %L836
L955:
  ; [forum_pages.adb:493:7]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Str_UTF8 (type conversion)
  ; apply Image (function)
  %t388 = load i64, ptr %id_s15162
  %t389 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t388)
          to label %L956 unwind label %L836
L956:
  %a.bounds.390 = extractvalue {ptr, ptr} %t389, 1
  %a1.first.addr.391 = getelementptr inbounds i32, ptr %a.bounds.390, i32 0
  %a1.first.392 = load i32, ptr %a1.first.addr.391
  %a1.last.addr.393 = getelementptr inbounds i32, ptr %a.bounds.390, i32 1
  %a1.last.394 = load i32, ptr %a1.last.addr.393
  %t397 = icmp sle i32 %a1.first.392, %a1.last.394
  %t398 = icmp slt i32 %a1.first.392, 1
  %t399 = icmp sgt i32 %a1.first.392, 2147483647
  %t400 = or i1 %t398, %t399  ; low bound outside index subtype
  %t401 = icmp slt i32 %a1.last.394, 1
  %t402 = icmp sgt i32 %a1.last.394, 2147483647
  %t403 = or i1 %t401, %t402  ; high bound outside index subtype
  %t404 = or i1 %t400, %t403
  %t405 = and i1 %t397, %t404  ; non-null dim bound outside index subtype
  br i1 %t405, label %L957, label %L958, !prof !0
L957:
  %t406 = ptrtoint ptr @__exc.constraint_error to i64
  %t407 = inttoptr i64 %t406 to ptr
  store ptr %t407, ptr @__current_exception  ; array bound outside target index subtype
  %t408 = load ptr, ptr @__pending_detail
  store ptr %t408, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L958:
  %t409 = getelementptr [6 x i8], ptr @.str182, i64 0, i64 0
  %fat.data.410 = insertvalue {ptr, ptr} undef, ptr %t409, 0
  %fat.411 = insertvalue {ptr, ptr} %fat.data.410, ptr @.bnd182, 1
  %t412 = getelementptr [0 x i8], ptr @.str183, i64 0, i64 0
  %fat.data.413 = insertvalue {ptr, ptr} undef, ptr %t412, 0
  %fat.414 = insertvalue {ptr, ptr} %fat.data.413, ptr @.bnd183, 1
  invoke void @sparrow__http__event_streams__send_s3630108024(ptr @forum_pages__watchers, {ptr, ptr} %t389, {ptr, ptr} %fat.411, {ptr, ptr} %fat.414)
          to label %L959 unwind label %L836
L959:
  %t416 = getelementptr i8, ptr @forum_pages__watchers, i64 0  ; field
  %t417 = load i32, ptr %t416  ; .Capacity
  %t418 = icmp eq i32 %t417, 1024
  br i1 %t418, label %L961, label %L960, !prof !1
L960:
  %t419 = ptrtoint ptr @__exc.constraint_error to i64
  %t420 = inttoptr i64 %t419 to ptr
  store ptr %t420, ptr @__current_exception  ; discriminant check failed
  %t421 = load ptr, ptr @__pending_detail
  store ptr %t421, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L961:
  ; [forum_pages.adb:494:7]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t424 = getelementptr [9 x i8], ptr @.str184, i64 0, i64 0
  %fat.data.425 = insertvalue {ptr, ptr} undef, ptr %t424, 0
  %fat.426 = insertvalue {ptr, ptr} %fat.data.425, ptr @.bnd184, 1
  ; apply Image (function)
  %t427 = load i64, ptr %id_s15162
  %t428 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t427)
          to label %L962 unwind label %L836
L962:
  %a.bounds.429 = extractvalue {ptr, ptr} %fat.426, 1
  %a1.first.addr.430 = getelementptr inbounds i32, ptr %a.bounds.429, i32 0
  %a1.first.431 = load i32, ptr %a1.first.addr.430
  %a1.last.addr.432 = getelementptr inbounds i32, ptr %a.bounds.429, i32 1
  %a1.last.433 = load i32, ptr %a1.last.addr.432
  %a.data.434 = extractvalue {ptr, ptr} %fat.426, 0
  %a.bounds.435 = extractvalue {ptr, ptr} %t428, 1
  %a1.first.addr.436 = getelementptr inbounds i32, ptr %a.bounds.435, i32 0
  %a1.first.437 = load i32, ptr %a1.first.addr.436
  %a1.last.addr.438 = getelementptr inbounds i32, ptr %a.bounds.435, i32 1
  %a1.last.439 = load i32, ptr %a1.last.addr.438
  %a.data.440 = extractvalue {ptr, ptr} %t428, 0
  %t441 = sext i32 %a1.first.431 to i64
  %t442 = sext i32 %a1.last.433 to i64
  %t443 = sub i64 %t442, %t441
  %t444 = add i64 %t443, 1
  %t445 = icmp sgt i64 %t441, %t442
  %t446 = select i1 %t445, i64 0, i64 %t444
  %t447 = sext i32 %a1.first.437 to i64
  %t448 = sext i32 %a1.last.439 to i64
  %t449 = sub i64 %t448, %t447
  %t450 = add i64 %t449, 1
  %t451 = icmp sgt i64 %t447, %t448
  %t452 = select i1 %t451, i64 0, i64 %t450
  %t453 = add i64 %t446, %t452
  %t454 = icmp eq i64 %t446, 0
  %t455 = select i1 %t454, i32 %a1.first.437, i32 %a1.first.431  ; result low (null-left → right's low)
  %t456 = sext i32 %t455 to i64
  %t457 = add i64 %t456, %t453
  %t458 = sub i64 %t457, 1  ; low + total_len - 1
  %t459 = sext i32 %a1.last.439 to i64
  %t460 = select i1 %t454, i64 %t459, i64 %t458  ; result high (null-left → right's high)
  %t461 = icmp ne i64 %t453, 0
  %t463 = sext i32 2147483647 to i64
  %t464 = icmp sgt i64 %t460, %t463
  %t465 = and i1 %t464, %t461  ; upper-bound check (non-null result)
  br i1 %t465, label %L963, label %L964, !prof !0
L963:
  %t466 = ptrtoint ptr @__exc.constraint_error to i64
  %t467 = inttoptr i64 %t466 to ptr
  store ptr %t467, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t468 = load ptr, ptr @__pending_detail
  store ptr %t468, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L835
L964:
  %a.block.bytes.469 = add i64 %t453, 8  ; bounds and elements together
  %a.bounds.470 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.469)
          to label %L965 unwind label %L836
L965:
  %a.data.471 = getelementptr i8, ptr %a.bounds.470, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.471, ptr %a.data.434, i64 %t446, i1 false)
  %t472 = getelementptr i8, ptr %a.data.471, i64 %t446
  call void @llvm.memcpy.p0.p0.i64(ptr %t472, ptr %a.data.440, i64 %t452, i1 false)
  %t473 = trunc i64 %t460 to i32
  %a1.first.addr.474 = getelementptr inbounds i32, ptr %a.bounds.470, i32 0
  store i32 %t455, ptr %a1.first.addr.474
  %a1.last.addr.475 = getelementptr inbounds i32, ptr %a.bounds.470, i32 1
  store i32 %t473, ptr %a1.last.addr.475
  %fat.data.476 = insertvalue {ptr, ptr} undef, ptr %a.data.471, 0
  %fat.477 = insertvalue {ptr, ptr} %fat.data.476, ptr %a.bounds.470, 1
  %t478 = getelementptr [0 x i8], ptr @.str185, i64 0, i64 0
  %fat.data.479 = insertvalue {ptr, ptr} undef, ptr %t478, 0
  %fat.480 = insertvalue {ptr, ptr} %fat.data.479, ptr @.bnd185, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15153, ptr %session_s15154, {ptr, ptr} %fat.477, {ptr, ptr} %fat.480)
          to label %L966 unwind label %L836
L966:
  br label %L967
L836:
  %t481 = landingpad { ptr, i32 }
          cleanup
  br label %L835
L834:
  %t482 = call i64 @__ada_current_exception()
  %t483 = load ptr, ptr @__reported_detail
  %t484 = call ptr @__ada_master_current()
  store ptr %t484, ptr %t485
  br label %L968
L970:
  %t486 = load ptr, ptr %t485
  call void @__ada_master_unwind(ptr %t486)
  br label %L969
L968:
  br label %L972
L972:
  %t487 = load i32, ptr %t7
  switch i32 %t487, label %L973 [ i32 1, label %L974 i32 2, label %L975 ]
L975:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L976 unwind label %L971
L976:
  br label %L972
L974:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L977 unwind label %L971
L977:
  br label %L972
L971:
  %t492 = landingpad { ptr, i32 }
          cleanup
  br label %L970
L969:
  store i8 1, ptr @__finalize_failed
  br label %L972
L973:
  %t493 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t494 = icmp ne i8 %t493, 0
  br i1 %t494, label %L978, label %L979, !prof !0
L978:
  br label %L980
L980:
  %t495 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t495)  ; a Finalize propagated an exception
  unreachable
L979:
  store ptr %t483, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t482)  ; propagates after finalization
  unreachable
L967:
  %t496 = call ptr @__ada_master_current()
  store ptr %t496, ptr %t497
  br label %L981
L983:
  %t498 = load ptr, ptr %t497
  call void @__ada_master_unwind(ptr %t498)
  br label %L982
L981:
  br label %L985
L985:
  %t499 = load i32, ptr %t7
  switch i32 %t499, label %L986 [ i32 1, label %L987 i32 2, label %L988 ]
L988:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15161)
          to label %L989 unwind label %L984
L989:
  br label %L985
L987:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15154)
          to label %L990 unwind label %L984
L990:
  br label %L985
L984:
  %t504 = landingpad { ptr, i32 }
          cleanup
  br label %L983
L982:
  store i8 1, ptr @__finalize_failed
  br label %L985
L986:
  %t505 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t506 = icmp ne i8 %t505, 0
  br i1 %t506, label %L991, label %L992, !prof !0
L991:
  br label %L980  ; a Finalize propagated an exception
L992:
  %ss.mark.held.507 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.507)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Reply
  ; [forum_pages.adb:497:4]
; ============================================================
define void @forum_pages__reply_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15165 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %id_s15166 = alloca i64
  %text_of_s15167 = alloca {ptr, ptr}
  %db__renamed_addr_s15168 = alloca ptr  ; renamed address slot
  %t40 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %insert_s15170 = alloca [13 x i8], align 8  ; record type
  %touch_s15171 = alloca [13 x i8], align 8  ; record type
  %post_s15172 = alloca i64
  %page_s15173 = alloca i64
  %t77 = alloca ptr
  %t108 = alloca ptr
  %t155 = alloca ptr
  %t204 = alloca ptr
  %t521 = alloca ptr
  %t535 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L994, label %L993, !prof !1  ; stack extent probe
L993:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L994
L994:
  %request_s15163 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15164 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L995
L997:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L996
L995:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L999
L1001:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1000
L999:
  ; [forum_pages.adb:498:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15163)
          to label %L1003 unwind label %L1002
L1003:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15165, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1004
L1002:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1001
L1000:
  br label %L997  ; reraise into the enclosing frame
L1004:
  ; [forum_pages.adb:499:7]
  ; CONST Id : i64
  ; apply Integer_Parameter (function)
  %t23 = getelementptr [2 x i8], ptr @.str186, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd186, 1
  %t26 = add i32 0, 0
  %t27 = sext i32 %t26 to i64
  %t28 = invoke i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr %request_s15163, {ptr, ptr} %fat, i64 %t27)
          to label %L1005 unwind label %L998
L1005:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t28, ptr %id_s15166
  ; [forum_pages.adb:500:7]
  ; CONST Text_Of : {ptr, ptr}
  ; apply Trimmed (function)
  ; apply Form_Text (function)
  %t30 = getelementptr [4 x i8], ptr @.str187, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd187, 1
  %t33 = getelementptr [0 x i8], ptr @.str188, i64 0, i64 0
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr @.bnd188, 1
  %t36 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15163, {ptr, ptr} %fat.32, {ptr, ptr} %fat.35)
          to label %L1006 unwind label %L998
L1006:
  %t37 = invoke {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %t36)
          to label %L1007 unwind label %L998
L1007:
  store {ptr, ptr} %t37, ptr %text_of_s15167  ; the object IS the result
  ; apply Worker_Database (function)
  %t39 = add i32 1, 0  ; static level of the master in hand
  store i32 %t39, ptr %t40
  %t41 = getelementptr i8, ptr %t40, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t41  ; nothing handed over yet
  %t42 = add i32 1, 0  ; static level of the master in hand
  %t43 = add i32 %t42, 1  ; the callee's activation level
  %t44 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15163, i32 %t43, ptr %t40)
          to label %L1008 unwind label %L998
L1008:
  %t45 = load i32, ptr %t40  ; the level of the value it returned
  %t46 = getelementptr i8, ptr %t40, i64 8  ; the coextensions a result hands over
  %t47 = load i64, ptr %t46  ; the coextensions it handed over
  %t48 = getelementptr i8, ptr %t44, i64 0  ; field
  %t49 = load ptr, ptr %t48  ; .Element
  %t50 = icmp eq ptr %t49, null
  br i1 %t50, label %L1009, label %L1010, !prof !0
L1009:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  %t52 = inttoptr i64 %t51 to ptr
  store ptr %t52, ptr @__current_exception  ; access check (null dereference)
  %t53 = load ptr, ptr @__pending_detail
  store ptr %t53, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1010:
  store ptr %t49, ptr %db__renamed_addr_s15168
  ; [forum_pages.adb:502:7]
  ; VAR Insert : ptr
  %t54 = getelementptr i8, ptr %insert_s15170, i64 0
  call void @llvm.memset.p0.i64(ptr %t54, i8 0, i64 13, i1 false)  ; cleared
  %t55 = getelementptr i8, ptr %insert_s15170, i64 0
  %t57 = getelementptr i8, ptr %t55, i64 4  ; Handle default
  store i64 0, ptr %t57
  %t59 = getelementptr i8, ptr %t55, i64 12  ; Has_Row default
  store i8 0, ptr %t59
  invoke void @sparrow__sqlite__statement.initialize(ptr %insert_s15170)
          to label %L1011 unwind label %L998
L1011:
  store i32 2, ptr %t7
  ; [forum_pages.adb:503:7]
  ; VAR Touch : ptr
  %t61 = getelementptr i8, ptr %touch_s15171, i64 0
  call void @llvm.memset.p0.i64(ptr %t61, i8 0, i64 13, i1 false)  ; cleared
  %t62 = getelementptr i8, ptr %touch_s15171, i64 0
  %t64 = getelementptr i8, ptr %t62, i64 4  ; Handle default
  store i64 0, ptr %t64
  %t66 = getelementptr i8, ptr %t62, i64 12  ; Has_Row default
  store i8 0, ptr %t66
  invoke void @sparrow__sqlite__statement.initialize(ptr %touch_s15171)
          to label %L1012 unwind label %L998
L1012:
  store i32 3, ptr %t7
  ; [forum_pages.adb:504:7]
  ; VAR Post : i64
  ; [forum_pages.adb:505:7]
  ; VAR Page : i64
  ; [forum_pages.adb:507:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Form_Is_Ours (function)
  %t71 = invoke i8 @forum_pages__form_is_ours_s4213283068(ptr %request_s15163, ptr %response_s15164, ptr %session_s15165)
          to label %L1014 unwind label %L998
L1014:
  %t73 = icmp ne i8 %t71, 0
  %t74 = xor i1 %t73, 1
  %t72 = zext i1 %t74 to i8
  %t75 = icmp ne i8 %t72, 0
  br i1 %t75, label %L1015, label %L1016  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1015:
  ; [forum_pages.adb:508:10]
  ; RETURN from Reply
  %t76 = call ptr @__ada_master_current()
  store ptr %t76, ptr %t77
  br label %L1017
L1019:
  %t78 = load ptr, ptr %t77
  call void @__ada_master_unwind(ptr %t78)
  br label %L1018
L1017:
  br label %L1021
L1021:
  %t79 = load i32, ptr %t7
  switch i32 %t79, label %L1022 [ i32 1, label %L1023 i32 2, label %L1024 i32 3, label %L1025 ]
L1025:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1026 unwind label %L1020
L1026:
  br label %L1021
L1024:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1027 unwind label %L1020
L1027:
  br label %L1021
L1023:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1028 unwind label %L1020
L1028:
  br label %L1021
L1020:
  %t86 = landingpad { ptr, i32 }
          cleanup
  br label %L1019
L1018:
  store i8 1, ptr @__finalize_failed
  br label %L1021
L1022:
  %t87 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L1029, label %L1030, !prof !0
L1029:
  %t89 = ptrtoint ptr @__exc.program_error to i64
  %t90 = inttoptr i64 %t89 to ptr
  store ptr %t90, ptr @__current_exception  ; a Finalize propagated an exception
  %t91 = load ptr, ptr @__pending_detail
  store ptr %t91, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1030:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [forum_pages.adb:509:7]
L1016:
  ; apply Logged_In (function)
  %t94 = invoke i8 @forum_pages__logged_in_s3407082506(ptr %session_s15165)
          to label %L1031 unwind label %L998
L1031:
  %t96 = icmp ne i8 %t94, 0
  %t97 = xor i1 %t96, 1
  %t95 = zext i1 %t97 to i8
  %t98 = icmp ne i8 %t95, 0
  br i1 %t98, label %L1032, label %L1033  ; ELSIF cond
L1032:
  ; [forum_pages.adb:510:10]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t101 = getelementptr [6 x i8], ptr @.str189, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd189, 1
  %t104 = getelementptr [16 x i8], ptr @.str190, i64 0, i64 0
  %fat.data.105 = insertvalue {ptr, ptr} undef, ptr %t104, 0
  %fat.106 = insertvalue {ptr, ptr} %fat.data.105, ptr @.bnd190, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15164, ptr %session_s15165, {ptr, ptr} %fat.103, {ptr, ptr} %fat.106)
          to label %L1034 unwind label %L998
L1034:
  ; [forum_pages.adb:511:10]
  ; RETURN from Reply
  %t107 = call ptr @__ada_master_current()
  store ptr %t107, ptr %t108
  br label %L1035
L1037:
  %t109 = load ptr, ptr %t108
  call void @__ada_master_unwind(ptr %t109)
  br label %L1036
L1035:
  br label %L1039
L1039:
  %t110 = load i32, ptr %t7
  switch i32 %t110, label %L1040 [ i32 1, label %L1041 i32 2, label %L1042 i32 3, label %L1043 ]
L1043:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1044 unwind label %L1038
L1044:
  br label %L1039
L1042:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1045 unwind label %L1038
L1045:
  br label %L1039
L1041:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1046 unwind label %L1038
L1046:
  br label %L1039
L1038:
  %t117 = landingpad { ptr, i32 }
          cleanup
  br label %L1037
L1036:
  store i8 1, ptr @__finalize_failed
  br label %L1039
L1040:
  %t118 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L1047, label %L1048, !prof !0
L1047:
  %t120 = ptrtoint ptr @__exc.program_error to i64
  %t121 = inttoptr i64 %t120 to ptr
  store ptr %t121, ptr @__current_exception  ; a Finalize propagated an exception
  %t122 = load ptr, ptr @__pending_detail
  store ptr %t122, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1048:
  %ss.mark.held.123 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.123)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #2
  ; [forum_pages.adb:512:7]
L1033:
  %t125 = load {ptr, ptr}, ptr %text_of_s15167
  %a.bounds = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t131 = sext i32 %a1.first to i64
  %t132 = sext i32 %a1.last to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = add i32 0, 1
  %t139 = sext i32 %t137 to i64
  %t140 = sext i32 10000 to i64
  %t141 = icmp sge i64 %t136, %t139
  %t142 = icmp sle i64 %t136, %t140
  %t143 = and i1 %t141, %t142
  %t144 = xor i1 %t143, 1
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L1049, label %L1050  ; ELSIF cond
L1049:
  ; [forum_pages.adb:513:10]
  ; CALL Thread_Page
  ; apply Thread_Page (procedure)
  %t150 = getelementptr [29 x i8], ptr @.str191, i64 0, i64 0
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %t150, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr @.bnd191, 1
  %t153 = load {ptr, ptr}, ptr %text_of_s15167
  invoke void @forum_pages__thread_page_s2270447715(ptr %request_s15163, ptr %response_s15164, ptr %session_s15165, {ptr, ptr} %fat.152, {ptr, ptr} %t153)
          to label %L1051 unwind label %L998
L1051:
  ; [forum_pages.adb:514:10]
  ; RETURN from Reply
  %t154 = call ptr @__ada_master_current()
  store ptr %t154, ptr %t155
  br label %L1052
L1054:
  %t156 = load ptr, ptr %t155
  call void @__ada_master_unwind(ptr %t156)
  br label %L1053
L1052:
  br label %L1056
L1056:
  %t157 = load i32, ptr %t7
  switch i32 %t157, label %L1057 [ i32 1, label %L1058 i32 2, label %L1059 i32 3, label %L1060 ]
L1060:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1061 unwind label %L1055
L1061:
  br label %L1056
L1059:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1062 unwind label %L1055
L1062:
  br label %L1056
L1058:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1063 unwind label %L1055
L1063:
  br label %L1056
L1055:
  %t164 = landingpad { ptr, i32 }
          cleanup
  br label %L1054
L1053:
  store i8 1, ptr @__finalize_failed
  br label %L1056
L1057:
  %t165 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t166 = icmp ne i8 %t165, 0
  br i1 %t166, label %L1064, label %L1065, !prof !0
L1064:
  %t167 = ptrtoint ptr @__exc.program_error to i64
  %t168 = inttoptr i64 %t167 to ptr
  store ptr %t168, ptr @__current_exception  ; a Finalize propagated an exception
  %t169 = load ptr, ptr @__pending_detail
  store ptr %t169, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1065:
  %ss.mark.held.170 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.170)  ; leaving every secondary stack master
  ret void
L1050:
  br label %L1013
  ; -- END IF
L1013:
  ; [forum_pages.adb:517:7]
  ; CALL Begin_Transaction
  ; apply Begin_Transaction (procedure)
  %t171 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  invoke void @sparrow__sqlite__begin_transaction_s2972845642(ptr %t171, i8 1)
          to label %L1066 unwind label %L998
L1066:
  ; [forum_pages.adb:518:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t173 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  %t175 = getelementptr [56 x i8], ptr @.str192, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd192, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t173, ptr %touch_s15171, {ptr, ptr} %fat.177)
          to label %L1067 unwind label %L998
L1067:
  ; [forum_pages.adb:519:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t179 = add i32 0, 1
  %t182 = icmp sge i32 %t179, 1
  %t183 = icmp sle i32 %t179, 2147483647
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L1069, label %L1068, !prof !1
L1068:
  %t185 = ptrtoint ptr @__exc.constraint_error to i64
  %t186 = inttoptr i64 %t185 to ptr
  store ptr %t186, ptr @__current_exception  ; bound check
  %t187 = load ptr, ptr @__pending_detail
  store ptr %t187, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1069:
  %t188 = load i64, ptr %id_s15166
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %touch_s15171, i32 %t179, i64 %t188)
          to label %L1070 unwind label %L998
L1070:
  ; [forum_pages.adb:520:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %touch_s15171)
          to label %L1071 unwind label %L998
L1071:
  ; [forum_pages.adb:521:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Changes (function)
  %t190 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  %t191 = invoke i32 @sparrow__sqlite__changes_s2875188582(ptr %t190)
          to label %L1073 unwind label %L998
L1073:
  %t192 = add i32 0, 0
  %t193 = icmp eq i32 %t191, %t192
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L1074, label %L1075  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1074:
  ; [forum_pages.adb:522:10]
  ; CALL Rollback
  ; apply Rollback (procedure)
  %t196 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  invoke void @sparrow__sqlite__rollback_s3041807513(ptr %t196)
          to label %L1076 unwind label %L998
L1076:
  ; [forum_pages.adb:523:10]
  ; CALL Send
  ; apply Send (procedure)
  %t199 = getelementptr [23 x i8], ptr @.str193, i64 0, i64 0
  %fat.data.200 = insertvalue {ptr, ptr} undef, ptr %t199, 0
  %fat.201 = insertvalue {ptr, ptr} %fat.data.200, ptr @.bnd193, 1
  %t202 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s15164, i16 404, {ptr, ptr} %fat.201, {ptr, ptr} %t202)
          to label %L1077 unwind label %L998
L1077:
  ; [forum_pages.adb:524:10]
  ; RETURN from Reply
  %t203 = call ptr @__ada_master_current()
  store ptr %t203, ptr %t204
  br label %L1078
L1080:
  %t205 = load ptr, ptr %t204
  call void @__ada_master_unwind(ptr %t205)
  br label %L1079
L1078:
  br label %L1082
L1082:
  %t206 = load i32, ptr %t7
  switch i32 %t206, label %L1083 [ i32 1, label %L1084 i32 2, label %L1085 i32 3, label %L1086 ]
L1086:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1087 unwind label %L1081
L1087:
  br label %L1082
L1085:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1088 unwind label %L1081
L1088:
  br label %L1082
L1084:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1089 unwind label %L1081
L1089:
  br label %L1082
L1081:
  %t213 = landingpad { ptr, i32 }
          cleanup
  br label %L1080
L1079:
  store i8 1, ptr @__finalize_failed
  br label %L1082
L1083:
  %t214 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t215 = icmp ne i8 %t214, 0
  br i1 %t215, label %L1090, label %L1091, !prof !0
L1090:
  %t216 = ptrtoint ptr @__exc.program_error to i64
  %t217 = inttoptr i64 %t216 to ptr
  store ptr %t217, ptr @__current_exception  ; a Finalize propagated an exception
  %t218 = load ptr, ptr @__pending_detail
  store ptr %t218, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1091:
  %ss.mark.held.219 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.219)  ; leaving every secondary stack master
  ret void
L1075:
  br label %L1072
  ; -- END IF
L1072:
  ; [forum_pages.adb:526:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t220 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  %t222 = getelementptr [60 x i8], ptr @.str194, i64 0, i64 0
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %t222, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr @.bnd194, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t220, ptr %insert_s15170, {ptr, ptr} %fat.224)
          to label %L1092 unwind label %L998
L1092:
  ; [forum_pages.adb:527:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t226 = add i32 0, 1
  %t229 = icmp sge i32 %t226, 1
  %t230 = icmp sle i32 %t226, 2147483647
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L1094, label %L1093, !prof !1
L1093:
  %t232 = ptrtoint ptr @__exc.constraint_error to i64
  %t233 = inttoptr i64 %t232 to ptr
  store ptr %t233, ptr @__current_exception  ; bound check
  %t234 = load ptr, ptr @__pending_detail
  store ptr %t234, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1094:
  %t235 = load i64, ptr %id_s15166
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15170, i32 %t226, i64 %t235)
          to label %L1095 unwind label %L998
L1095:
  ; [forum_pages.adb:528:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t237 = add i32 0, 2
  %t240 = icmp sge i32 %t237, 1
  %t241 = icmp sle i32 %t237, 2147483647
  %t242 = and i1 %t240, %t241
  br i1 %t242, label %L1097, label %L1096, !prof !1
L1096:
  %t243 = ptrtoint ptr @__exc.constraint_error to i64
  %t244 = inttoptr i64 %t243 to ptr
  store ptr %t244, ptr @__current_exception  ; bound check
  %t245 = load ptr, ptr @__pending_detail
  store ptr %t245, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1097:
  ; apply User_Id (function)
  %t247 = invoke i64 @forum_pages__user_id_s4071087634(ptr %session_s15165)
          to label %L1098 unwind label %L998
L1098:
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %insert_s15170, i32 %t237, i64 %t247)
          to label %L1099 unwind label %L998
L1099:
  ; [forum_pages.adb:529:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t249 = add i32 0, 3
  %t252 = icmp sge i32 %t249, 1
  %t253 = icmp sle i32 %t249, 2147483647
  %t254 = and i1 %t252, %t253
  br i1 %t254, label %L1101, label %L1100, !prof !1
L1100:
  %t255 = ptrtoint ptr @__exc.constraint_error to i64
  %t256 = inttoptr i64 %t255 to ptr
  store ptr %t256, ptr @__current_exception  ; bound check
  %t257 = load ptr, ptr @__pending_detail
  store ptr %t257, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1101:
  %t258 = load {ptr, ptr}, ptr %text_of_s15167
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s15170, i32 %t249, {ptr, ptr} %t258)
          to label %L1102 unwind label %L998
L1102:
  ; [forum_pages.adb:530:7]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %insert_s15170)
          to label %L1103 unwind label %L998
L1103:
  ; [forum_pages.adb:531:7]
  ; ASSIGN Post :=
  ; apply Last_Insert_Id (function)
  %t260 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  %t261 = invoke i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr %t260)
          to label %L1104 unwind label %L998
L1104:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t261, ptr %post_s15172  ; assignment
  ; [forum_pages.adb:532:7]
  ; ASSIGN Page :=
  ; apply Long (type conversion)
  ; apply Count_Of (function)
  %t263 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  %t264 = getelementptr [7 x i8], ptr @.str195, i64 0, i64 0
  %fat.data.265 = insertvalue {ptr, ptr} undef, ptr %t264, 0
  %fat.266 = insertvalue {ptr, ptr} %fat.data.265, ptr @.bnd195, 1
  ; apply Page_Holding (function)
  %t267 = getelementptr [8 x i8], ptr @.str196, i64 0, i64 0
  %fat.data.268 = insertvalue {ptr, ptr} undef, ptr %t267, 0
  %fat.269 = insertvalue {ptr, ptr} %fat.data.268, ptr @.bnd196, 1
  %t270 = invoke {ptr, ptr} @forum_pages__page_holding_s2511072277({ptr, ptr} %fat.269)
          to label %L1105 unwind label %L998
L1105:
  %t271 = getelementptr [29 x i8], ptr @.str197, i64 0, i64 0
  %fat.data.272 = insertvalue {ptr, ptr} undef, ptr %t271, 0
  %fat.273 = insertvalue {ptr, ptr} %fat.data.272, ptr @.bnd197, 1
  %a.bounds.274 = extractvalue {ptr, ptr} %fat.266, 1
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.274, i32 0
  %a1.first.276 = load i32, ptr %a1.first.addr.275
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %a.bounds.274, i32 1
  %a1.last.278 = load i32, ptr %a1.last.addr.277
  %a.data = extractvalue {ptr, ptr} %fat.266, 0
  %a.bounds.280 = extractvalue {ptr, ptr} %t270, 1
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.280, i32 0
  %a1.first.282 = load i32, ptr %a1.first.addr.281
  %a1.last.addr.283 = getelementptr inbounds i32, ptr %a.bounds.280, i32 1
  %a1.last.284 = load i32, ptr %a1.last.addr.283
  %a.data.285 = extractvalue {ptr, ptr} %t270, 0
  %a.bounds.286 = extractvalue {ptr, ptr} %fat.273, 1
  %a1.first.addr.287 = getelementptr inbounds i32, ptr %a.bounds.286, i32 0
  %a1.first.288 = load i32, ptr %a1.first.addr.287
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.286, i32 1
  %a1.last.290 = load i32, ptr %a1.last.addr.289
  %a.data.291 = extractvalue {ptr, ptr} %fat.273, 0
  %t292 = sext i32 %a1.first.276 to i64
  %t293 = sext i32 %a1.last.278 to i64
  %t294 = sub i64 %t293, %t292
  %t295 = add i64 %t294, 1
  %t296 = icmp sgt i64 %t292, %t293
  %t297 = select i1 %t296, i64 0, i64 %t295
  %t298 = sext i32 %a1.first.282 to i64
  %t299 = sext i32 %a1.last.284 to i64
  %t300 = sub i64 %t299, %t298
  %t301 = add i64 %t300, 1
  %t302 = icmp sgt i64 %t298, %t299
  %t303 = select i1 %t302, i64 0, i64 %t301
  %t304 = add i64 %t297, %t303
  %t305 = sext i32 %a1.first.288 to i64
  %t306 = sext i32 %a1.last.290 to i64
  %t307 = sub i64 %t306, %t305
  %t308 = add i64 %t307, 1
  %t309 = icmp sgt i64 %t305, %t306
  %t310 = select i1 %t309, i64 0, i64 %t308
  %t311 = add i64 %t304, %t310
  %t312 = icmp eq i64 %t297, 0
  %t313 = select i1 %t312, i32 %a1.first.282, i32 %a1.first.276  ; result low (null-left → right's low)
  %t314 = icmp eq i64 %t304, 0
  %t315 = select i1 %t314, i32 %a1.first.288, i32 %t313  ; result low (null-left → right's low)
  %t316 = sext i32 %t315 to i64
  %t317 = add i64 %t316, %t311
  %t318 = sub i64 %t317, 1  ; low + total_len - 1
  %t319 = sext i32 %a1.last.290 to i64
  %t320 = select i1 %t314, i64 %t319, i64 %t318  ; result high (null-left → right's high)
  %t321 = icmp ne i64 %t311, 0
  %t323 = sext i32 2147483647 to i64
  %t324 = icmp sgt i64 %t320, %t323
  %t325 = and i1 %t324, %t321  ; upper-bound check (non-null result)
  br i1 %t325, label %L1106, label %L1107, !prof !0
L1106:
  %t326 = ptrtoint ptr @__exc.constraint_error to i64
  %t327 = inttoptr i64 %t326 to ptr
  store ptr %t327, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t328 = load ptr, ptr @__pending_detail
  store ptr %t328, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1107:
  %a.block.bytes = add i64 %t311, 8  ; bounds and elements together
  %a.bounds.330 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L1108 unwind label %L998
L1108:
  %a.data.331 = getelementptr i8, ptr %a.bounds.330, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.331, ptr %a.data, i64 %t297, i1 false)
  %t332 = getelementptr i8, ptr %a.data.331, i64 %t297
  call void @llvm.memcpy.p0.p0.i64(ptr %t332, ptr %a.data.285, i64 %t303, i1 false)
  %t333 = add i64 %t297, %t303  ; past operand 2
  %t334 = getelementptr i8, ptr %a.data.331, i64 %t333
  call void @llvm.memcpy.p0.p0.i64(ptr %t334, ptr %a.data.291, i64 %t310, i1 false)
  %t335 = trunc i64 %t320 to i32
  %a1.first.addr.336 = getelementptr inbounds i32, ptr %a.bounds.330, i32 0
  store i32 %t315, ptr %a1.first.addr.336
  %a1.last.addr.337 = getelementptr inbounds i32, ptr %a.bounds.330, i32 1
  store i32 %t335, ptr %a1.last.addr.337
  %fat.data.338 = insertvalue {ptr, ptr} undef, ptr %a.data.331, 0
  %fat.339 = insertvalue {ptr, ptr} %fat.data.338, ptr %a.bounds.330, 1
  %t340 = load i64, ptr %id_s15166
  %t341 = invoke i32 @forum_pages__count_of_s2359119987(ptr %t263, {ptr, ptr} %fat.339, i64 %t340)
          to label %L1109 unwind label %L998
L1109:
  %t342 = sext i32 %t341 to i64
  ; bound check omitted: the operands confine the value to Long
  store i64 %t342, ptr %page_s15173  ; assignment
  ; [forum_pages.adb:534:7]
  ; CALL Commit
  ; apply Commit (procedure)
  %t344 = load ptr, ptr %db__renamed_addr_s15168  ; renamed address
  invoke void @sparrow__sqlite__commit_s3041807513(ptr %t344)
          to label %L1110 unwind label %L998
L1110:
  ; [forum_pages.adb:536:7]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Str_UTF8 (type conversion)
  ; apply Image (function)
  %t346 = load i64, ptr %id_s15166
  %t347 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t346)
          to label %L1111 unwind label %L998
L1111:
  %a.bounds.348 = extractvalue {ptr, ptr} %t347, 1
  %a1.first.addr.349 = getelementptr inbounds i32, ptr %a.bounds.348, i32 0
  %a1.first.350 = load i32, ptr %a1.first.addr.349
  %a1.last.addr.351 = getelementptr inbounds i32, ptr %a.bounds.348, i32 1
  %a1.last.352 = load i32, ptr %a1.last.addr.351
  %t355 = icmp sle i32 %a1.first.350, %a1.last.352
  %t356 = icmp slt i32 %a1.first.350, 1
  %t357 = icmp sgt i32 %a1.first.350, 2147483647
  %t358 = or i1 %t356, %t357  ; low bound outside index subtype
  %t359 = icmp slt i32 %a1.last.352, 1
  %t360 = icmp sgt i32 %a1.last.352, 2147483647
  %t361 = or i1 %t359, %t360  ; high bound outside index subtype
  %t362 = or i1 %t358, %t361
  %t363 = and i1 %t355, %t362  ; non-null dim bound outside index subtype
  br i1 %t363, label %L1112, label %L1113, !prof !0
L1112:
  %t364 = ptrtoint ptr @__exc.constraint_error to i64
  %t365 = inttoptr i64 %t364 to ptr
  store ptr %t365, ptr @__current_exception  ; array bound outside target index subtype
  %t366 = load ptr, ptr @__pending_detail
  store ptr %t366, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1113:
  %t367 = getelementptr [5 x i8], ptr @.str198, i64 0, i64 0
  %fat.data.368 = insertvalue {ptr, ptr} undef, ptr %t367, 0
  %fat.369 = insertvalue {ptr, ptr} %fat.data.368, ptr @.bnd198, 1
  %t370 = getelementptr [0 x i8], ptr @.str199, i64 0, i64 0
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %t370, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr @.bnd199, 1
  invoke void @sparrow__http__event_streams__send_s3630108024(ptr @forum_pages__watchers, {ptr, ptr} %t347, {ptr, ptr} %fat.369, {ptr, ptr} %fat.372)
          to label %L1114 unwind label %L998
L1114:
  %t374 = getelementptr i8, ptr @forum_pages__watchers, i64 0  ; field
  %t375 = load i32, ptr %t374  ; .Capacity
  %t376 = icmp eq i32 %t375, 1024
  br i1 %t376, label %L1116, label %L1115, !prof !1
L1115:
  %t377 = ptrtoint ptr @__exc.constraint_error to i64
  %t378 = inttoptr i64 %t377 to ptr
  store ptr %t378, ptr @__current_exception  ; discriminant check failed
  %t379 = load ptr, ptr @__pending_detail
  store ptr %t379, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1116:
  ; [forum_pages.adb:537:7]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t382 = getelementptr [9 x i8], ptr @.str200, i64 0, i64 0
  %fat.data.383 = insertvalue {ptr, ptr} undef, ptr %t382, 0
  %fat.384 = insertvalue {ptr, ptr} %fat.data.383, ptr @.bnd200, 1
  ; apply Image (function)
  %t385 = load i64, ptr %id_s15166
  %t386 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t385)
          to label %L1117 unwind label %L998
L1117:
  %t387 = getelementptr [6 x i8], ptr @.str201, i64 0, i64 0
  %fat.data.388 = insertvalue {ptr, ptr} undef, ptr %t387, 0
  %fat.389 = insertvalue {ptr, ptr} %fat.data.388, ptr @.bnd201, 1
  ; apply Image (function)
  %t390 = load i64, ptr %page_s15173
  %t391 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t390)
          to label %L1118 unwind label %L998
L1118:
  %t392 = getelementptr [6 x i8], ptr @.str202, i64 0, i64 0
  %fat.data.393 = insertvalue {ptr, ptr} undef, ptr %t392, 0
  %fat.394 = insertvalue {ptr, ptr} %fat.data.393, ptr @.bnd202, 1
  ; apply Image (function)
  %t395 = load i64, ptr %post_s15172
  %t396 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t395)
          to label %L1119 unwind label %L998
L1119:
  %a.bounds.397 = extractvalue {ptr, ptr} %fat.384, 1
  %a1.first.addr.398 = getelementptr inbounds i32, ptr %a.bounds.397, i32 0
  %a1.first.399 = load i32, ptr %a1.first.addr.398
  %a1.last.addr.400 = getelementptr inbounds i32, ptr %a.bounds.397, i32 1
  %a1.last.401 = load i32, ptr %a1.last.addr.400
  %a.data.402 = extractvalue {ptr, ptr} %fat.384, 0
  %a.bounds.403 = extractvalue {ptr, ptr} %t386, 1
  %a1.first.addr.404 = getelementptr inbounds i32, ptr %a.bounds.403, i32 0
  %a1.first.405 = load i32, ptr %a1.first.addr.404
  %a1.last.addr.406 = getelementptr inbounds i32, ptr %a.bounds.403, i32 1
  %a1.last.407 = load i32, ptr %a1.last.addr.406
  %a.data.408 = extractvalue {ptr, ptr} %t386, 0
  %a.bounds.409 = extractvalue {ptr, ptr} %fat.389, 1
  %a1.first.addr.410 = getelementptr inbounds i32, ptr %a.bounds.409, i32 0
  %a1.first.411 = load i32, ptr %a1.first.addr.410
  %a1.last.addr.412 = getelementptr inbounds i32, ptr %a.bounds.409, i32 1
  %a1.last.413 = load i32, ptr %a1.last.addr.412
  %a.data.414 = extractvalue {ptr, ptr} %fat.389, 0
  %a.bounds.415 = extractvalue {ptr, ptr} %t391, 1
  %a1.first.addr.416 = getelementptr inbounds i32, ptr %a.bounds.415, i32 0
  %a1.first.417 = load i32, ptr %a1.first.addr.416
  %a1.last.addr.418 = getelementptr inbounds i32, ptr %a.bounds.415, i32 1
  %a1.last.419 = load i32, ptr %a1.last.addr.418
  %a.data.420 = extractvalue {ptr, ptr} %t391, 0
  %a.bounds.421 = extractvalue {ptr, ptr} %fat.394, 1
  %a1.first.addr.422 = getelementptr inbounds i32, ptr %a.bounds.421, i32 0
  %a1.first.423 = load i32, ptr %a1.first.addr.422
  %a1.last.addr.424 = getelementptr inbounds i32, ptr %a.bounds.421, i32 1
  %a1.last.425 = load i32, ptr %a1.last.addr.424
  %a.data.426 = extractvalue {ptr, ptr} %fat.394, 0
  %a.bounds.427 = extractvalue {ptr, ptr} %t396, 1
  %a1.first.addr.428 = getelementptr inbounds i32, ptr %a.bounds.427, i32 0
  %a1.first.429 = load i32, ptr %a1.first.addr.428
  %a1.last.addr.430 = getelementptr inbounds i32, ptr %a.bounds.427, i32 1
  %a1.last.431 = load i32, ptr %a1.last.addr.430
  %a.data.432 = extractvalue {ptr, ptr} %t396, 0
  %t433 = sext i32 %a1.first.399 to i64
  %t434 = sext i32 %a1.last.401 to i64
  %t435 = sub i64 %t434, %t433
  %t436 = add i64 %t435, 1
  %t437 = icmp sgt i64 %t433, %t434
  %t438 = select i1 %t437, i64 0, i64 %t436
  %t439 = sext i32 %a1.first.405 to i64
  %t440 = sext i32 %a1.last.407 to i64
  %t441 = sub i64 %t440, %t439
  %t442 = add i64 %t441, 1
  %t443 = icmp sgt i64 %t439, %t440
  %t444 = select i1 %t443, i64 0, i64 %t442
  %t445 = add i64 %t438, %t444
  %t446 = sext i32 %a1.first.411 to i64
  %t447 = sext i32 %a1.last.413 to i64
  %t448 = sub i64 %t447, %t446
  %t449 = add i64 %t448, 1
  %t450 = icmp sgt i64 %t446, %t447
  %t451 = select i1 %t450, i64 0, i64 %t449
  %t452 = add i64 %t445, %t451
  %t453 = sext i32 %a1.first.417 to i64
  %t454 = sext i32 %a1.last.419 to i64
  %t455 = sub i64 %t454, %t453
  %t456 = add i64 %t455, 1
  %t457 = icmp sgt i64 %t453, %t454
  %t458 = select i1 %t457, i64 0, i64 %t456
  %t459 = add i64 %t452, %t458
  %t460 = sext i32 %a1.first.423 to i64
  %t461 = sext i32 %a1.last.425 to i64
  %t462 = sub i64 %t461, %t460
  %t463 = add i64 %t462, 1
  %t464 = icmp sgt i64 %t460, %t461
  %t465 = select i1 %t464, i64 0, i64 %t463
  %t466 = add i64 %t459, %t465
  %t467 = sext i32 %a1.first.429 to i64
  %t468 = sext i32 %a1.last.431 to i64
  %t469 = sub i64 %t468, %t467
  %t470 = add i64 %t469, 1
  %t471 = icmp sgt i64 %t467, %t468
  %t472 = select i1 %t471, i64 0, i64 %t470
  %t473 = add i64 %t466, %t472
  %t474 = icmp eq i64 %t438, 0
  %t475 = select i1 %t474, i32 %a1.first.405, i32 %a1.first.399  ; result low (null-left → right's low)
  %t476 = icmp eq i64 %t445, 0
  %t477 = select i1 %t476, i32 %a1.first.411, i32 %t475  ; result low (null-left → right's low)
  %t478 = icmp eq i64 %t452, 0
  %t479 = select i1 %t478, i32 %a1.first.417, i32 %t477  ; result low (null-left → right's low)
  %t480 = icmp eq i64 %t459, 0
  %t481 = select i1 %t480, i32 %a1.first.423, i32 %t479  ; result low (null-left → right's low)
  %t482 = icmp eq i64 %t466, 0
  %t483 = select i1 %t482, i32 %a1.first.429, i32 %t481  ; result low (null-left → right's low)
  %t484 = sext i32 %t483 to i64
  %t485 = add i64 %t484, %t473
  %t486 = sub i64 %t485, 1  ; low + total_len - 1
  %t487 = sext i32 %a1.last.431 to i64
  %t488 = select i1 %t482, i64 %t487, i64 %t486  ; result high (null-left → right's high)
  %t489 = icmp ne i64 %t473, 0
  %t491 = sext i32 2147483647 to i64
  %t492 = icmp sgt i64 %t488, %t491
  %t493 = and i1 %t492, %t489  ; upper-bound check (non-null result)
  br i1 %t493, label %L1120, label %L1121, !prof !0
L1120:
  %t494 = ptrtoint ptr @__exc.constraint_error to i64
  %t495 = inttoptr i64 %t494 to ptr
  store ptr %t495, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t496 = load ptr, ptr @__pending_detail
  store ptr %t496, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L997
L1121:
  %a.block.bytes.497 = add i64 %t473, 8  ; bounds and elements together
  %a.bounds.498 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.497)
          to label %L1122 unwind label %L998
L1122:
  %a.data.499 = getelementptr i8, ptr %a.bounds.498, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.499, ptr %a.data.402, i64 %t438, i1 false)
  %t500 = getelementptr i8, ptr %a.data.499, i64 %t438
  call void @llvm.memcpy.p0.p0.i64(ptr %t500, ptr %a.data.408, i64 %t444, i1 false)
  %t501 = add i64 %t438, %t444  ; past operand 2
  %t502 = getelementptr i8, ptr %a.data.499, i64 %t501
  call void @llvm.memcpy.p0.p0.i64(ptr %t502, ptr %a.data.414, i64 %t451, i1 false)
  %t503 = add i64 %t501, %t451  ; past operand 3
  %t504 = getelementptr i8, ptr %a.data.499, i64 %t503
  call void @llvm.memcpy.p0.p0.i64(ptr %t504, ptr %a.data.420, i64 %t458, i1 false)
  %t505 = add i64 %t503, %t458  ; past operand 4
  %t506 = getelementptr i8, ptr %a.data.499, i64 %t505
  call void @llvm.memcpy.p0.p0.i64(ptr %t506, ptr %a.data.426, i64 %t465, i1 false)
  %t507 = add i64 %t505, %t465  ; past operand 5
  %t508 = getelementptr i8, ptr %a.data.499, i64 %t507
  call void @llvm.memcpy.p0.p0.i64(ptr %t508, ptr %a.data.432, i64 %t472, i1 false)
  %t509 = trunc i64 %t488 to i32
  %a1.first.addr.510 = getelementptr inbounds i32, ptr %a.bounds.498, i32 0
  store i32 %t483, ptr %a1.first.addr.510
  %a1.last.addr.511 = getelementptr inbounds i32, ptr %a.bounds.498, i32 1
  store i32 %t509, ptr %a1.last.addr.511
  %fat.data.512 = insertvalue {ptr, ptr} undef, ptr %a.data.499, 0
  %fat.513 = insertvalue {ptr, ptr} %fat.data.512, ptr %a.bounds.498, 1
  %t514 = getelementptr [0 x i8], ptr @.str203, i64 0, i64 0
  %fat.data.515 = insertvalue {ptr, ptr} undef, ptr %t514, 0
  %fat.516 = insertvalue {ptr, ptr} %fat.data.515, ptr @.bnd203, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15164, ptr %session_s15165, {ptr, ptr} %fat.513, {ptr, ptr} %fat.516)
          to label %L1123 unwind label %L998
L1123:
  br label %L1124
L998:
  %t517 = landingpad { ptr, i32 }
          cleanup
  br label %L997
L996:
  %t518 = call i64 @__ada_current_exception()
  %t519 = load ptr, ptr @__reported_detail
  %t520 = call ptr @__ada_master_current()
  store ptr %t520, ptr %t521
  br label %L1125
L1127:
  %t522 = load ptr, ptr %t521
  call void @__ada_master_unwind(ptr %t522)
  br label %L1126
L1125:
  br label %L1129
L1129:
  %t523 = load i32, ptr %t7
  switch i32 %t523, label %L1130 [ i32 1, label %L1131 i32 2, label %L1132 i32 3, label %L1133 ]
L1133:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1134 unwind label %L1128
L1134:
  br label %L1129
L1132:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1135 unwind label %L1128
L1135:
  br label %L1129
L1131:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1136 unwind label %L1128
L1136:
  br label %L1129
L1128:
  %t530 = landingpad { ptr, i32 }
          cleanup
  br label %L1127
L1126:
  store i8 1, ptr @__finalize_failed
  br label %L1129
L1130:
  %t531 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t532 = icmp ne i8 %t531, 0
  br i1 %t532, label %L1137, label %L1138, !prof !0
L1137:
  br label %L1139
L1139:
  %t533 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t533)  ; a Finalize propagated an exception
  unreachable
L1138:
  store ptr %t519, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t518)  ; propagates after finalization
  unreachable
L1124:
  %t534 = call ptr @__ada_master_current()
  store ptr %t534, ptr %t535
  br label %L1140
L1142:
  %t536 = load ptr, ptr %t535
  call void @__ada_master_unwind(ptr %t536)
  br label %L1141
L1140:
  br label %L1144
L1144:
  %t537 = load i32, ptr %t7
  switch i32 %t537, label %L1145 [ i32 1, label %L1146 i32 2, label %L1147 i32 3, label %L1148 ]
L1148:
  store i32 2, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %touch_s15171)
          to label %L1149 unwind label %L1143
L1149:
  br label %L1144
L1147:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15170)
          to label %L1150 unwind label %L1143
L1150:
  br label %L1144
L1146:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15165)
          to label %L1151 unwind label %L1143
L1151:
  br label %L1144
L1143:
  %t544 = landingpad { ptr, i32 }
          cleanup
  br label %L1142
L1141:
  store i8 1, ptr @__finalize_failed
  br label %L1144
L1145:
  %t545 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t546 = icmp ne i8 %t545, 0
  br i1 %t546, label %L1152, label %L1153, !prof !0
L1152:
  br label %L1139  ; a Finalize propagated an exception
L1153:
  %ss.mark.held.547 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.547)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Account_Page
  ; [forum_pages.adb:544:4]
; ============================================================
define void @forum_pages__account_page_s3605371027(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1, ptr nonnull noalias dereferenceable(137) %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %name_s15178 = alloca {ptr, ptr}
  %error_s15179 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %data_s15180 = alloca [28 x i8], align 8  ; record type
  %t112 = alloca ptr
  %t122 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1155, label %L1154, !prof !1  ; stack extent probe
L1154:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1155
L1155:
  %request_s15175 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15176 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %session_s15177 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %name_s15178
  store {ptr, ptr} %p4, ptr %error_s15179
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1156
L1158:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1157
L1156:
  ; [forum_pages.adb:551:7]
  ; VAR Data : ptr
  %t11 = getelementptr i8, ptr %data_s15180, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 28, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %data_s15180, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L1161, label %L1160, !prof !1
L1160:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1158
L1161:
  %t22 = getelementptr i8, ptr %t12, i64 20  ; Total default
  store i32 %t13, ptr %t22
  %t24 = getelementptr i8, ptr %t12, i64 24  ; Scope_Total default
  store i32 0, ptr %t24
  %t25 = getelementptr i8, ptr %t12, i64 4  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t25  ; access default = null
  invoke void @sparrow__templates__bindings__binding_set.initialize(ptr %data_s15180)
          to label %L1162 unwind label %L1159
L1162:
  store i32 1, ptr %t7
  ; [forum_pages.adb:553:7]
  ; CALL Set
  ; apply Set (procedure)
  %t28 = getelementptr [4 x i8], ptr @.str204, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd204, 1
  ; apply Form_Text (function)
  %t32 = getelementptr [4 x i8], ptr @.str205, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd205, 1
  %t35 = getelementptr [0 x i8], ptr @.str206, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd206, 1
  %t38 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15175, {ptr, ptr} %fat.34, {ptr, ptr} %fat.37)
          to label %L1163 unwind label %L1159
L1163:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15180, {ptr, ptr} %fat, {ptr, ptr} %t38, i32 0)
          to label %L1164 unwind label %L1159
L1164:
  ; [forum_pages.adb:554:7]
  ; IF statement
  ; -- evaluate condition
  %t41 = load {ptr, ptr}, ptr %error_s15179
  %a.bounds = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t47 = sext i32 %a1.first to i64
  %t48 = sext i32 %a1.last to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = add i32 0, 0
  %t55 = sext i32 %t53 to i64
  %t54 = icmp sgt i64 %t52, %t55
  %t56 = zext i1 %t54 to i8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L1166, label %L1167  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1166:
  ; [forum_pages.adb:555:10]
  ; CALL Set
  ; apply Set (procedure)
  %t59 = getelementptr [5 x i8], ptr @.str207, i64 0, i64 0
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr @.bnd207, 1
  ; apply Str_UTF8 (type conversion)
  %t62 = load {ptr, ptr}, ptr %error_s15179
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t70 = icmp sle i32 %a1.first.65, %a1.last.67
  %t71 = icmp slt i32 %a1.first.65, 1
  %t72 = icmp sgt i32 %a1.first.65, 2147483647
  %t73 = or i1 %t71, %t72  ; low bound outside index subtype
  %t74 = icmp slt i32 %a1.last.67, 1
  %t75 = icmp sgt i32 %a1.last.67, 2147483647
  %t76 = or i1 %t74, %t75  ; high bound outside index subtype
  %t77 = or i1 %t73, %t76
  %t78 = and i1 %t70, %t77  ; non-null dim bound outside index subtype
  br i1 %t78, label %L1168, label %L1169, !prof !0
L1168:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  %t80 = inttoptr i64 %t79 to ptr
  store ptr %t80, ptr @__current_exception  ; array bound outside target index subtype
  %t81 = load ptr, ptr @__pending_detail
  store ptr %t81, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1158
L1169:
  invoke void @sparrow__templates__bindings__set_s3370489537(ptr %data_s15180, {ptr, ptr} %fat.61, {ptr, ptr} %t62, i32 0)
          to label %L1170 unwind label %L1159
L1170:
  br label %L1165
L1167:
  br label %L1165
  ; -- END IF
L1165:
  ; [forum_pages.adb:557:7]
  ; CALL Render_Page
  ; apply Render_Page (procedure)
  %t85 = load {ptr, ptr}, ptr %name_s15178
  ; [forum_pages.adb:558:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t88 = load {ptr, ptr}, ptr %error_s15179
  %a.bounds.89 = extractvalue {ptr, ptr} %t88, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = sext i32 %a1.first.91 to i64
  %t95 = sext i32 %a1.last.93 to i64
  %t96 = sub i64 %t95, %t94
  %t97 = add i64 %t96, 1
  %t98 = icmp sgt i64 %t94, %t95
  %t99 = select i1 %t98, i64 0, i64 %t97
  %t100 = add i32 0, 0
  %t102 = sext i32 %t100 to i64
  %t101 = icmp sgt i64 %t99, %t102
  %t103 = zext i1 %t101 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L1172, label %L1173  ; IF expression condition
L1172:
  br label %L1174
L1174:
  br label %L1171
L1173:
  br label %L1175
L1175:
  br label %L1171
L1171:
  %t107 = phi i16 [ 422, %L1174 ], [ 200, %L1175 ]
  invoke void @forum_pages__render_page_s3206373324(ptr %response_s15176, ptr %session_s15177, {ptr, ptr} %t85, ptr %data_s15180, i16 %t107)
          to label %L1176 unwind label %L1159
L1176:
  br label %L1177
L1159:
  %t108 = landingpad { ptr, i32 }
          cleanup
  br label %L1158
L1157:
  %t109 = call i64 @__ada_current_exception()
  %t110 = load ptr, ptr @__reported_detail
  %t111 = call ptr @__ada_master_current()
  store ptr %t111, ptr %t112
  br label %L1178
L1180:
  %t113 = load ptr, ptr %t112
  call void @__ada_master_unwind(ptr %t113)
  br label %L1179
L1178:
  br label %L1182
L1182:
  %t114 = load i32, ptr %t7
  switch i32 %t114, label %L1183 [ i32 1, label %L1184 ]
L1184:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15180)
          to label %L1185 unwind label %L1181
L1185:
  br label %L1182
L1181:
  %t117 = landingpad { ptr, i32 }
          cleanup
  br label %L1180
L1179:
  store i8 1, ptr @__finalize_failed
  br label %L1182
L1183:
  %t118 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L1186, label %L1187, !prof !0
L1186:
  br label %L1188
L1188:
  %t120 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t120)  ; a Finalize propagated an exception
  unreachable
L1187:
  store ptr %t110, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t109)  ; propagates after finalization
  unreachable
L1177:
  %t121 = call ptr @__ada_master_current()
  store ptr %t121, ptr %t122
  br label %L1189
L1191:
  %t123 = load ptr, ptr %t122
  call void @__ada_master_unwind(ptr %t123)
  br label %L1190
L1189:
  br label %L1193
L1193:
  %t124 = load i32, ptr %t7
  switch i32 %t124, label %L1194 [ i32 1, label %L1195 ]
L1195:
  store i32 0, ptr %t7
  invoke void @sparrow__templates__bindings__binding_set.finalize(ptr %data_s15180)
          to label %L1196 unwind label %L1192
L1196:
  br label %L1193
L1192:
  %t127 = landingpad { ptr, i32 }
          cleanup
  br label %L1191
L1190:
  store i8 1, ptr @__finalize_failed
  br label %L1193
L1194:
  %t128 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t129 = icmp ne i8 %t128, 0
  br i1 %t129, label %L1197, label %L1198, !prof !0
L1197:
  br label %L1188  ; a Finalize propagated an exception
L1198:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Register_Form
  ; [forum_pages.adb:561:4]
; ============================================================
define void @forum_pages__register_form_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15183 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %t35 = alloca ptr
  %t45 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1200, label %L1199, !prof !1  ; stack extent probe
L1199:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1200
L1200:
  %request_s15181 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15182 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1201
L1203:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1202
L1201:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L1205
L1207:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1206
L1205:
  ; [forum_pages.adb:562:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15181)
          to label %L1209 unwind label %L1208
L1209:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15183, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1210
L1208:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1207
L1206:
  br label %L1203  ; reraise into the enclosing frame
L1210:
  ; [forum_pages.adb:564:7]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t25 = getelementptr [8 x i8], ptr @.str208, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd208, 1
  %t28 = getelementptr [0 x i8], ptr @.str209, i64 0, i64 0
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr @.bnd209, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15181, ptr %response_s15182, ptr %session_s15183, {ptr, ptr} %fat, {ptr, ptr} %fat.30)
          to label %L1211 unwind label %L1204
L1211:
  br label %L1212
L1204:
  %t31 = landingpad { ptr, i32 }
          cleanup
  br label %L1203
L1202:
  %t32 = call i64 @__ada_current_exception()
  %t33 = load ptr, ptr @__reported_detail
  %t34 = call ptr @__ada_master_current()
  store ptr %t34, ptr %t35
  br label %L1213
L1215:
  %t36 = load ptr, ptr %t35
  call void @__ada_master_unwind(ptr %t36)
  br label %L1214
L1213:
  br label %L1217
L1217:
  %t37 = load i32, ptr %t7
  switch i32 %t37, label %L1218 [ i32 1, label %L1219 ]
L1219:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15183)
          to label %L1220 unwind label %L1216
L1220:
  br label %L1217
L1216:
  %t40 = landingpad { ptr, i32 }
          cleanup
  br label %L1215
L1214:
  store i8 1, ptr @__finalize_failed
  br label %L1217
L1218:
  %t41 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L1221, label %L1222, !prof !0
L1221:
  br label %L1223
L1223:
  %t43 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t43)  ; a Finalize propagated an exception
  unreachable
L1222:
  store ptr %t33, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t32)  ; propagates after finalization
  unreachable
L1212:
  %t44 = call ptr @__ada_master_current()
  store ptr %t44, ptr %t45
  br label %L1224
L1226:
  %t46 = load ptr, ptr %t45
  call void @__ada_master_unwind(ptr %t46)
  br label %L1225
L1224:
  br label %L1228
L1228:
  %t47 = load i32, ptr %t7
  switch i32 %t47, label %L1229 [ i32 1, label %L1230 ]
L1230:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15183)
          to label %L1231 unwind label %L1227
L1231:
  br label %L1228
L1227:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L1226
L1225:
  store i8 1, ptr @__finalize_failed
  br label %L1228
L1229:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L1232, label %L1233, !prof !0
L1232:
  br label %L1223  ; a Finalize propagated an exception
L1233:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Login_Form
  ; [forum_pages.adb:567:4]
; ============================================================
define void @forum_pages__login_form_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15186 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %t35 = alloca ptr
  %t45 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1235, label %L1234, !prof !1  ; stack extent probe
L1234:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1235
L1235:
  %request_s15184 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15185 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1236
L1238:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1237
L1236:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L1240
L1242:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1241
L1240:
  ; [forum_pages.adb:568:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15184)
          to label %L1244 unwind label %L1243
L1244:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15186, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1245
L1243:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1242
L1241:
  br label %L1238  ; reraise into the enclosing frame
L1245:
  ; [forum_pages.adb:570:7]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t25 = getelementptr [5 x i8], ptr @.str210, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd210, 1
  %t28 = getelementptr [0 x i8], ptr @.str211, i64 0, i64 0
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr @.bnd211, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15184, ptr %response_s15185, ptr %session_s15186, {ptr, ptr} %fat, {ptr, ptr} %fat.30)
          to label %L1246 unwind label %L1239
L1246:
  br label %L1247
L1239:
  %t31 = landingpad { ptr, i32 }
          cleanup
  br label %L1238
L1237:
  %t32 = call i64 @__ada_current_exception()
  %t33 = load ptr, ptr @__reported_detail
  %t34 = call ptr @__ada_master_current()
  store ptr %t34, ptr %t35
  br label %L1248
L1250:
  %t36 = load ptr, ptr %t35
  call void @__ada_master_unwind(ptr %t36)
  br label %L1249
L1248:
  br label %L1252
L1252:
  %t37 = load i32, ptr %t7
  switch i32 %t37, label %L1253 [ i32 1, label %L1254 ]
L1254:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15186)
          to label %L1255 unwind label %L1251
L1255:
  br label %L1252
L1251:
  %t40 = landingpad { ptr, i32 }
          cleanup
  br label %L1250
L1249:
  store i8 1, ptr @__finalize_failed
  br label %L1252
L1253:
  %t41 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L1256, label %L1257, !prof !0
L1256:
  br label %L1258
L1258:
  %t43 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t43)  ; a Finalize propagated an exception
  unreachable
L1257:
  store ptr %t33, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t32)  ; propagates after finalization
  unreachable
L1247:
  %t44 = call ptr @__ada_master_current()
  store ptr %t44, ptr %t45
  br label %L1259
L1261:
  %t46 = load ptr, ptr %t45
  call void @__ada_master_unwind(ptr %t46)
  br label %L1260
L1259:
  br label %L1263
L1263:
  %t47 = load i32, ptr %t7
  switch i32 %t47, label %L1264 [ i32 1, label %L1265 ]
L1265:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15186)
          to label %L1266 unwind label %L1262
L1266:
  br label %L1263
L1262:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L1261
L1260:
  store i8 1, ptr @__finalize_failed
  br label %L1263
L1264:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L1267, label %L1268, !prof !0
L1267:
  br label %L1258  ; a Finalize propagated an exception
L1268:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Log_In
  ; [forum_pages.adb:574:4]
; ============================================================
define void @forum_pages__log_in_s3240286260(ptr nonnull noalias dereferenceable(137) %p0, i64 %p1, {ptr, ptr} %p2) {
entry:
  %id_s15189 = alloca i64
  %name_s15190 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1270, label %L1269, !prof !1  ; stack extent probe
L1269:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1270
L1270:
  %session_s15188 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %id_s15189
  store {ptr, ptr} %p2, ptr %name_s15190
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_pages.adb:575:7]
  ; CALL Set
  ; apply Set (procedure)
  %t8 = getelementptr [7 x i8], ptr @.str212, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd212, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Decimal_Image (function)
  %t11 = load i64, ptr %id_s15189
  %t12 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t11)
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = icmp sle i32 %a1.first, %a1.last
  %t21 = icmp slt i32 %a1.first, 1
  %t22 = icmp sgt i32 %a1.first, 2147483647
  %t23 = or i1 %t21, %t22  ; low bound outside index subtype
  %t24 = icmp slt i32 %a1.last, 1
  %t25 = icmp sgt i32 %a1.last, 2147483647
  %t26 = or i1 %t24, %t25  ; high bound outside index subtype
  %t27 = or i1 %t23, %t26
  %t28 = and i1 %t20, %t27  ; non-null dim bound outside index subtype
  br i1 %t28, label %L1271, label %L1272, !prof !0
L1271:
  br label %L1273
L1273:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; array bound outside target index subtype
  unreachable
L1272:
  call void @sparrow__http__sessions__set_s4123154713(ptr %session_s15188, {ptr, ptr} %fat, {ptr, ptr} %t12)
  ; [forum_pages.adb:576:7]
  ; CALL Set
  ; apply Set (procedure)
  %t31 = getelementptr [9 x i8], ptr @.str213, i64 0, i64 0
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr @.bnd213, 1
  %t34 = load {ptr, ptr}, ptr %name_s15190
  call void @sparrow__http__sessions__set_s4123154713(ptr %session_s15188, {ptr, ptr} %fat.33, {ptr, ptr} %t34)
  ; [forum_pages.adb:577:7]
  ; CALL Renew
  ; apply Renew (procedure)
  call void @sparrow__http__sessions__renew_s2174823711(ptr %session_s15188)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Valid_Name
  ; [forum_pages.adb:580:4]
; ============================================================
define i8 @forum_pages__valid_name_s3206959734({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %name_s15192 = alloca {ptr, ptr}
  %t28 = alloca i8
  %symbol__component_s15216 = alloca ptr  ; the component this iteration names
  %t29 = alloca i64  ; which component the iteration is at
  %t51 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %name_s15192
  ; [forum_pages.adb:582:7]
  ; RETURN from Valid_Name
  %t6 = load {ptr, ptr}, ptr %name_s15192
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
  %t18 = add i32 0, 3
  %t19 = add i32 0, 24
  %t20 = sext i32 %t18 to i64
  %t21 = sext i32 %t19 to i64
  %t22 = icmp sge i64 %t17, %t20
  %t23 = icmp sle i64 %t17, %t21
  %t24 = and i1 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check1278
Landthen_check1278:
  br i1 %t26, label %Landthen_right1276, label %Landthen_done1277
Landthen_right1276:
  ; [forum_pages.adb:582:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t28
  ; [forum_pages.adb:582:17]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t30 = load {ptr, ptr}, ptr %name_s15192
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first.34 to i64
  %t38 = sext i32 %a1.last.36 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %Symbol.last = sub i64 %t42, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t42, 0
  br i1 %Symbol.none, label %L1284, label %L1281, !prof !5  ; -> loop.exit / loop.init
L1281:
  store i64 0, ptr %t29
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1282
L1282:
  %t47 = load i64, ptr %t29
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t47  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s15216  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t50 = load ptr, ptr %symbol__component_s15216  ; renamed address
  %t49 = load i8, ptr %t50
  store i1 true, ptr %t51
  %t52 = add i8 0, 97
  %t53 = add i8 0, 122
  %t54 = zext i8 %t49 to i32
  %t55 = zext i8 %t52 to i32
  %t56 = zext i8 %t53 to i32
  %t57 = icmp sge i32 %t54, %t55
  %t58 = icmp sle i32 %t54, %t56
  %t59 = and i1 %t57, %t58
  %t60 = xor i1 %t59, 1
  %t61 = load i1, ptr %t51
  %t62 = and i1 %t61, %t60
  store i1 %t62, ptr %t51
  %t63 = load i1, ptr %t51
  br i1 %t63, label %L1286, label %L1285  ; try the next choice while none has matched
L1286:
  %t64 = add i8 0, 65
  %t65 = add i8 0, 90
  %t66 = zext i8 %t49 to i32
  %t67 = zext i8 %t64 to i32
  %t68 = zext i8 %t65 to i32
  %t69 = icmp sge i32 %t66, %t67
  %t70 = icmp sle i32 %t66, %t68
  %t71 = and i1 %t69, %t70
  %t72 = xor i1 %t71, 1
  %t73 = load i1, ptr %t51
  %t74 = and i1 %t73, %t72
  store i1 %t74, ptr %t51
  %t75 = load i1, ptr %t51
  br i1 %t75, label %L1287, label %L1285  ; try the next choice while none has matched
L1287:
  %t76 = add i8 0, 48
  %t77 = add i8 0, 57
  %t78 = zext i8 %t49 to i32
  %t79 = zext i8 %t76 to i32
  %t80 = zext i8 %t77 to i32
  %t81 = icmp sge i32 %t78, %t79
  %t82 = icmp sle i32 %t78, %t80
  %t83 = and i1 %t81, %t82
  %t84 = xor i1 %t83, 1
  %t85 = load i1, ptr %t51
  %t86 = and i1 %t85, %t84
  store i1 %t86, ptr %t51
  %t87 = load i1, ptr %t51
  br i1 %t87, label %L1288, label %L1285  ; try the next choice while none has matched
L1288:
  %t88 = add i8 0, 95
  %t89 = icmp eq i8 %t49, %t88
  %t90 = xor i1 %t89, 1
  %t91 = load i1, ptr %t51
  %t92 = and i1 %t91, %t90
  store i1 %t92, ptr %t51
  %t93 = load i1, ptr %t51
  br i1 %t93, label %L1289, label %L1285  ; try the next choice while none has matched
L1289:
  %t94 = add i8 0, 45
  %t95 = icmp eq i8 %t49, %t94
  %t96 = xor i1 %t95, 1
  %t97 = load i1, ptr %t51
  %t98 = and i1 %t97, %t96
  store i1 %t98, ptr %t51
  br label %L1285
L1285:
  %t99 = load i1, ptr %t51
  %t100 = xor i1 %t99, 1
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br i1 %t102, label %L1290, label %L1291  ; the predicate decides / the domain goes on
L1291:
  br label %L1280
L1290:
  br label %L1283
L1283:
  %t103 = icmp eq i64 %t47, %Symbol.last
  br i1 %t103, label %L1284, label %L1292  ; -> loop.exit / loop.inc
L1292:
  %t104 = add nsw i64 %t47, 1
  store i64 %t104, ptr %t29
  br label %L1282
L1284:
  br label %L1279
  ; -- the predicate decided the value before the domain ran out
L1280:
  store i8 0, ptr %t28
  br label %L1279
L1279:
  %t105 = load i8, ptr %t28
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_merge1293
Landthen_merge1293:
  br label %Landthen_done1277
Landthen_done1277:
  %t107 = phi i1 [ false, %Landthen_check1278 ], [ %t106, %Landthen_merge1293 ]
  %t108 = zext i1 %t107 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t108
}


; ============================================================
; FUNCTION New_Hash
  ; [forum_pages.adb:584:4]
; ============================================================
define {ptr, ptr} @forum_pages__new_hash_s2511072277({ptr, ptr} %p0) {
entry:
  %password_s15196 = alloca {ptr, ptr}
  %salt_s15197 = alloca [16 x i8], align 4
  %t8 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1295, label %L1294, !prof !1  ; stack extent probe
L1294:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1295
L1295:
  store {ptr, ptr} %p0, ptr %password_s15196
  ; [forum_pages.adb:585:7]
  ; VAR Salt : ptr
  ; [forum_pages.adb:587:7]
  ; CALL Fill
  ; apply Fill (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %salt_s15197, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd214, 1
  store {ptr, ptr} %fat, ptr %t8
  call void @sparrow__crypto__random__fill_s2428157781(ptr %t8)
  ; [forum_pages.adb:588:7]
  ; RETURN from New_Hash
  ; apply Hash (function)
  %t9 = load {ptr, ptr}, ptr %password_s15196
  %t13 = call i8 @sparrow__crypto__passwords__preferred_s2239471012()
  %t14 = call {ptr, ptr} @sparrow__crypto__passwords__hash_s3321507655({ptr, ptr} %t9, ptr %salt_s15197, ptr @sparrow__crypto__passwords__default_cost, ptr @sparrow__crypto__passwords__default_fallback, i8 %t13)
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
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %a.data.30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr %a.bounds.29, 1
  ret {ptr, ptr} %fat.32
}


; ============================================================
; PROCEDURE Register
  ; [forum_pages.adb:591:4]
; ============================================================
define void @forum_pages__register_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15200 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %name_s15201 = alloca {ptr, ptr}
  %password_s15202 = alloca {ptr, ptr}
  %db__renamed_addr_s15203 = alloca ptr  ; renamed address slot
  %t38 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %insert_s15205 = alloca [13 x i8], align 8  ; record type
  %t68 = alloca ptr
  %t98 = alloca ptr
  %t145 = alloca ptr
  %t207 = alloca ptr
  %t224 = alloca ptr
  %t381 = alloca ptr
  %t393 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1297, label %L1296, !prof !1  ; stack extent probe
L1296:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1297
L1297:
  %request_s15198 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15199 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1298
L1300:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1299
L1298:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L1302
L1304:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1303
L1302:
  ; [forum_pages.adb:592:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15198)
          to label %L1306 unwind label %L1305
L1306:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15200, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1307
L1305:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1304
L1303:
  br label %L1300  ; reraise into the enclosing frame
L1307:
  ; [forum_pages.adb:593:7]
  ; CONST Name : {ptr, ptr}
  ; apply Trimmed (function)
  ; apply Form_Text (function)
  %t23 = getelementptr [4 x i8], ptr @.str214, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd215, 1
  %t26 = getelementptr [0 x i8], ptr @.str215, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd216, 1
  %t29 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15198, {ptr, ptr} %fat, {ptr, ptr} %fat.28)
          to label %L1308 unwind label %L1301
L1308:
  %t30 = invoke {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %t29)
          to label %L1309 unwind label %L1301
L1309:
  store {ptr, ptr} %t30, ptr %name_s15201  ; the object IS the result
  ; [forum_pages.adb:594:7]
  ; CONST Password : {ptr, ptr}
  ; apply Form_Value (function)
  %t32 = getelementptr [8 x i8], ptr @.str216, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd217, 1
  %t35 = invoke {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr %request_s15198, {ptr, ptr} %fat.34)
          to label %L1310 unwind label %L1301
L1310:
  store {ptr, ptr} %t35, ptr %password_s15202  ; the object IS the result
  ; apply Worker_Database (function)
  %t37 = add i32 1, 0  ; static level of the master in hand
  store i32 %t37, ptr %t38
  %t39 = getelementptr i8, ptr %t38, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t39  ; nothing handed over yet
  %t40 = add i32 1, 0  ; static level of the master in hand
  %t41 = add i32 %t40, 1  ; the callee's activation level
  %t42 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15198, i32 %t41, ptr %t38)
          to label %L1311 unwind label %L1301
L1311:
  %t43 = load i32, ptr %t38  ; the level of the value it returned
  %t44 = getelementptr i8, ptr %t38, i64 8  ; the coextensions a result hands over
  %t45 = load i64, ptr %t44  ; the coextensions it handed over
  %t46 = getelementptr i8, ptr %t42, i64 0  ; field
  %t47 = load ptr, ptr %t46  ; .Element
  %t48 = icmp eq ptr %t47, null
  br i1 %t48, label %L1312, label %L1313, !prof !0
L1312:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  %t50 = inttoptr i64 %t49 to ptr
  store ptr %t50, ptr @__current_exception  ; access check (null dereference)
  %t51 = load ptr, ptr @__pending_detail
  store ptr %t51, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1313:
  store ptr %t47, ptr %db__renamed_addr_s15203
  ; [forum_pages.adb:596:7]
  ; VAR Insert : ptr
  %t52 = getelementptr i8, ptr %insert_s15205, i64 0
  call void @llvm.memset.p0.i64(ptr %t52, i8 0, i64 13, i1 false)  ; cleared
  %t53 = getelementptr i8, ptr %insert_s15205, i64 0
  %t55 = getelementptr i8, ptr %t53, i64 4  ; Handle default
  store i64 0, ptr %t55
  %t57 = getelementptr i8, ptr %t53, i64 12  ; Has_Row default
  store i8 0, ptr %t57
  invoke void @sparrow__sqlite__statement.initialize(ptr %insert_s15205)
          to label %L1314 unwind label %L1301
L1314:
  store i32 2, ptr %t7
  ; [forum_pages.adb:598:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Form_Is_Ours (function)
  %t62 = invoke i8 @forum_pages__form_is_ours_s4213283068(ptr %request_s15198, ptr %response_s15199, ptr %session_s15200)
          to label %L1316 unwind label %L1301
L1316:
  %t64 = icmp ne i8 %t62, 0
  %t65 = xor i1 %t64, 1
  %t63 = zext i1 %t65 to i8
  %t66 = icmp ne i8 %t63, 0
  br i1 %t66, label %L1317, label %L1318  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1317:
  ; [forum_pages.adb:599:10]
  ; RETURN from Register
  %t67 = call ptr @__ada_master_current()
  store ptr %t67, ptr %t68
  br label %L1319
L1321:
  %t69 = load ptr, ptr %t68
  call void @__ada_master_unwind(ptr %t69)
  br label %L1320
L1319:
  br label %L1323
L1323:
  %t70 = load i32, ptr %t7
  switch i32 %t70, label %L1324 [ i32 1, label %L1325 i32 2, label %L1326 ]
L1326:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1327 unwind label %L1322
L1327:
  br label %L1323
L1325:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1328 unwind label %L1322
L1328:
  br label %L1323
L1322:
  %t75 = landingpad { ptr, i32 }
          cleanup
  br label %L1321
L1320:
  store i8 1, ptr @__finalize_failed
  br label %L1323
L1324:
  %t76 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t77 = icmp ne i8 %t76, 0
  br i1 %t77, label %L1329, label %L1330, !prof !0
L1329:
  %t78 = ptrtoint ptr @__exc.program_error to i64
  %t79 = inttoptr i64 %t78 to ptr
  store ptr %t79, ptr @__current_exception  ; a Finalize propagated an exception
  %t80 = load ptr, ptr @__pending_detail
  store ptr %t80, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1330:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [forum_pages.adb:600:7]
L1318:
  ; apply Valid_Name (function)
  %t82 = load {ptr, ptr}, ptr %name_s15201
  %t83 = invoke i8 @forum_pages__valid_name_s3206959734({ptr, ptr} %t82)
          to label %L1331 unwind label %L1301
L1331:
  %t85 = icmp ne i8 %t83, 0
  %t86 = xor i1 %t85, 1
  %t84 = zext i1 %t86 to i8
  %t87 = icmp ne i8 %t84, 0
  br i1 %t87, label %L1332, label %L1333  ; ELSIF cond
L1332:
  ; [forum_pages.adb:601:10]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t91 = getelementptr [8 x i8], ptr @.str217, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd218, 1
  %t94 = getelementptr [57 x i8], ptr @.str218, i64 0, i64 0
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t94, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr @.bnd219, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15198, ptr %response_s15199, ptr %session_s15200, {ptr, ptr} %fat.93, {ptr, ptr} %fat.96)
          to label %L1334 unwind label %L1301
L1334:
  ; [forum_pages.adb:603:10]
  ; RETURN from Register
  %t97 = call ptr @__ada_master_current()
  store ptr %t97, ptr %t98
  br label %L1335
L1337:
  %t99 = load ptr, ptr %t98
  call void @__ada_master_unwind(ptr %t99)
  br label %L1336
L1335:
  br label %L1339
L1339:
  %t100 = load i32, ptr %t7
  switch i32 %t100, label %L1340 [ i32 1, label %L1341 i32 2, label %L1342 ]
L1342:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1343 unwind label %L1338
L1343:
  br label %L1339
L1341:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1344 unwind label %L1338
L1344:
  br label %L1339
L1338:
  %t105 = landingpad { ptr, i32 }
          cleanup
  br label %L1337
L1336:
  store i8 1, ptr @__finalize_failed
  br label %L1339
L1340:
  %t106 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t107 = icmp ne i8 %t106, 0
  br i1 %t107, label %L1345, label %L1346, !prof !0
L1345:
  %t108 = ptrtoint ptr @__exc.program_error to i64
  %t109 = inttoptr i64 %t108 to ptr
  store ptr %t109, ptr @__current_exception  ; a Finalize propagated an exception
  %t110 = load ptr, ptr @__pending_detail
  store ptr %t110, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1346:
  %ss.mark.held.111 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.111)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #2
  ; [forum_pages.adb:604:7]
L1333:
  %t113 = load {ptr, ptr}, ptr %password_s15202
  %a.bounds = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t119 = sext i32 %a1.first to i64
  %t120 = sext i32 %a1.last to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = add i32 0, 8
  %t126 = add i32 0, 200
  %t127 = sext i32 %t125 to i64
  %t128 = sext i32 %t126 to i64
  %t129 = icmp sge i64 %t124, %t127
  %t130 = icmp sle i64 %t124, %t128
  %t131 = and i1 %t129, %t130
  %t132 = xor i1 %t131, 1
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L1347, label %L1348  ; ELSIF cond
L1347:
  ; [forum_pages.adb:605:10]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t138 = getelementptr [8 x i8], ptr @.str219, i64 0, i64 0
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr @.bnd220, 1
  %t141 = getelementptr [34 x i8], ptr @.str220, i64 0, i64 0
  %fat.data.142 = insertvalue {ptr, ptr} undef, ptr %t141, 0
  %fat.143 = insertvalue {ptr, ptr} %fat.data.142, ptr @.bnd221, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15198, ptr %response_s15199, ptr %session_s15200, {ptr, ptr} %fat.140, {ptr, ptr} %fat.143)
          to label %L1349 unwind label %L1301
L1349:
  ; [forum_pages.adb:606:10]
  ; RETURN from Register
  %t144 = call ptr @__ada_master_current()
  store ptr %t144, ptr %t145
  br label %L1350
L1352:
  %t146 = load ptr, ptr %t145
  call void @__ada_master_unwind(ptr %t146)
  br label %L1351
L1350:
  br label %L1354
L1354:
  %t147 = load i32, ptr %t7
  switch i32 %t147, label %L1355 [ i32 1, label %L1356 i32 2, label %L1357 ]
L1357:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1358 unwind label %L1353
L1358:
  br label %L1354
L1356:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1359 unwind label %L1353
L1359:
  br label %L1354
L1353:
  %t152 = landingpad { ptr, i32 }
          cleanup
  br label %L1352
L1351:
  store i8 1, ptr @__finalize_failed
  br label %L1354
L1355:
  %t153 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L1360, label %L1361, !prof !0
L1360:
  %t155 = ptrtoint ptr @__exc.program_error to i64
  %t156 = inttoptr i64 %t155 to ptr
  store ptr %t156, ptr @__current_exception  ; a Finalize propagated an exception
  %t157 = load ptr, ptr @__pending_detail
  store ptr %t157, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1361:
  %ss.mark.held.158 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.158)  ; leaving every secondary stack master
  ret void
L1348:
  br label %L1315
  ; -- END IF
L1315:
  ; [forum_pages.adb:609:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t159 = load ptr, ptr %db__renamed_addr_s15203  ; renamed address
  %t161 = getelementptr [50 x i8], ptr @.str221, i64 0, i64 0
  %fat.data.162 = insertvalue {ptr, ptr} undef, ptr %t161, 0
  %fat.163 = insertvalue {ptr, ptr} %fat.data.162, ptr @.bnd222, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t159, ptr %insert_s15205, {ptr, ptr} %fat.163)
          to label %L1362 unwind label %L1301
L1362:
  ; [forum_pages.adb:610:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t165 = add i32 0, 1
  %t168 = icmp sge i32 %t165, 1
  %t169 = icmp sle i32 %t165, 2147483647
  %t170 = and i1 %t168, %t169
  br i1 %t170, label %L1364, label %L1363, !prof !1
L1363:
  %t171 = ptrtoint ptr @__exc.constraint_error to i64
  %t172 = inttoptr i64 %t171 to ptr
  store ptr %t172, ptr @__current_exception  ; bound check
  %t173 = load ptr, ptr @__pending_detail
  store ptr %t173, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1364:
  %t174 = load {ptr, ptr}, ptr %name_s15201
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s15205, i32 %t165, {ptr, ptr} %t174)
          to label %L1365 unwind label %L1301
L1365:
  ; [forum_pages.adb:611:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t176 = add i32 0, 2
  %t179 = icmp sge i32 %t176, 1
  %t180 = icmp sle i32 %t176, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L1367, label %L1366, !prof !1
L1366:
  %t182 = ptrtoint ptr @__exc.constraint_error to i64
  %t183 = inttoptr i64 %t182 to ptr
  store ptr %t183, ptr @__current_exception  ; bound check
  %t184 = load ptr, ptr @__pending_detail
  store ptr %t184, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1367:
  ; apply Str_UTF8 (type conversion)
  ; apply New_Hash (function)
  %t185 = load {ptr, ptr}, ptr %password_s15202
  %t186 = invoke {ptr, ptr} @forum_pages__new_hash_s2511072277({ptr, ptr} %t185)
          to label %L1368 unwind label %L1301
L1368:
  %a.bounds.187 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.187, i32 0
  %a1.first.189 = load i32, ptr %a1.first.addr.188
  %a1.last.addr.190 = getelementptr inbounds i32, ptr %a.bounds.187, i32 1
  %a1.last.191 = load i32, ptr %a1.last.addr.190
  %t194 = icmp sle i32 %a1.first.189, %a1.last.191
  %t195 = icmp slt i32 %a1.first.189, 1
  %t196 = icmp sgt i32 %a1.first.189, 2147483647
  %t197 = or i1 %t195, %t196  ; low bound outside index subtype
  %t198 = icmp slt i32 %a1.last.191, 1
  %t199 = icmp sgt i32 %a1.last.191, 2147483647
  %t200 = or i1 %t198, %t199  ; high bound outside index subtype
  %t201 = or i1 %t197, %t200
  %t202 = and i1 %t194, %t201  ; non-null dim bound outside index subtype
  br i1 %t202, label %L1369, label %L1370, !prof !0
L1369:
  %t203 = ptrtoint ptr @__exc.constraint_error to i64
  %t204 = inttoptr i64 %t203 to ptr
  store ptr %t204, ptr @__current_exception  ; array bound outside target index subtype
  %t205 = load ptr, ptr @__pending_detail
  store ptr %t205, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1370:
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %insert_s15205, i32 %t176, {ptr, ptr} %t186)
          to label %L1371 unwind label %L1301
L1371:
  ; [forum_pages.adb:612:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  ; -- setup exception handler for statement part
  %t206 = call ptr @__ada_master_current()
  store ptr %t206, ptr %t207
  br label %L1373
L1375:
  %t208 = load ptr, ptr %t207
  call void @__ada_master_unwind(ptr %t208)
  br label %L1374
L1373:
  ; -- BEGIN statements (covered by handler)
  ; [forum_pages.adb:613:10]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %insert_s15205)
          to label %L1377 unwind label %L1376
L1377:
  ; -- normal exit: leave the protected frame
  br label %L1372
L1376:
  %t210 = landingpad { ptr, i32 }
          cleanup
  br label %L1375
L1374:
  ; -- EXCEPTION handler entry (L1374)
  %t211 = call i64 @__ada_current_exception()
  %t212 = ptrtoint ptr @__exc.sparrow__sqlite__constraint_violation to i64
  %t213 = icmp eq i64 %t211, %t212
  br i1 %t213, label %L1379, label %L1378
L1379:
  ; [forum_pages.adb:616:13]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t217 = getelementptr [8 x i8], ptr @.str222, i64 0, i64 0
  %fat.data.218 = insertvalue {ptr, ptr} undef, ptr %t217, 0
  %fat.219 = insertvalue {ptr, ptr} %fat.data.218, ptr @.bnd223, 1
  %t220 = getelementptr [19 x i8], ptr @.str223, i64 0, i64 0
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr @.bnd224, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15198, ptr %response_s15199, ptr %session_s15200, {ptr, ptr} %fat.219, {ptr, ptr} %fat.222)
          to label %L1380 unwind label %L1301
L1380:
  ; [forum_pages.adb:617:13]
  ; RETURN from Register
  %t223 = call ptr @__ada_master_current()
  store ptr %t223, ptr %t224
  br label %L1381
L1383:
  %t225 = load ptr, ptr %t224
  call void @__ada_master_unwind(ptr %t225)
  br label %L1382
L1381:
  br label %L1385
L1385:
  %t226 = load i32, ptr %t7
  switch i32 %t226, label %L1386 [ i32 1, label %L1387 i32 2, label %L1388 ]
L1388:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1389 unwind label %L1384
L1389:
  br label %L1385
L1387:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1390 unwind label %L1384
L1390:
  br label %L1385
L1384:
  %t231 = landingpad { ptr, i32 }
          cleanup
  br label %L1383
L1382:
  store i8 1, ptr @__finalize_failed
  br label %L1385
L1386:
  %t232 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t233 = icmp ne i8 %t232, 0
  br i1 %t233, label %L1391, label %L1392, !prof !0
L1391:
  %t234 = ptrtoint ptr @__exc.program_error to i64
  %t235 = inttoptr i64 %t234 to ptr
  store ptr %t235, ptr @__current_exception  ; a Finalize propagated an exception
  %t236 = load ptr, ptr @__pending_detail
  store ptr %t236, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1392:
  %ss.mark.held.237 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.237)  ; leaving every secondary stack master
  ret void
L1378:
  br label %L1300  ; reraise into the enclosing frame
L1372:
  ; [forum_pages.adb:619:7]
  ; CALL Log_In
  ; apply Log_In (procedure)
  ; apply Last_Insert_Id (function)
  %t239 = load ptr, ptr %db__renamed_addr_s15203  ; renamed address
  %t240 = invoke i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr %t239)
          to label %L1393 unwind label %L1301
L1393:
  %t241 = load {ptr, ptr}, ptr %name_s15201
  invoke void @forum_pages__log_in_s3240286260(ptr %session_s15200, i64 %t240, {ptr, ptr} %t241)
          to label %L1394 unwind label %L1301
L1394:
  ; [forum_pages.adb:620:7]
  ; CALL Info
  ; apply Info (procedure)
  %t243 = getelementptr [15 x i8], ptr @.str224, i64 0, i64 0
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %t243, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr @.bnd225, 1
  ; apply Field (function)
  %t246 = getelementptr [4 x i8], ptr @.str225, i64 0, i64 0
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %t246, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr @.bnd226, 1
  ; apply Last_Insert_Id (function)
  %t249 = load ptr, ptr %db__renamed_addr_s15203  ; renamed address
  %t250 = invoke i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr %t249)
          to label %L1395 unwind label %L1301
L1395:
  %t251 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.248, i64 %t250)
          to label %L1396 unwind label %L1301
L1396:
  ; apply Field (function)
  %t252 = getelementptr [4 x i8], ptr @.str226, i64 0, i64 0
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr @.bnd227, 1
  ; apply Str (type conversion)
  %t255 = load {ptr, ptr}, ptr %name_s15201
  %a.bounds.256 = extractvalue {ptr, ptr} %t255, 1
  %a1.first.addr.257 = getelementptr inbounds i32, ptr %a.bounds.256, i32 0
  %a1.first.258 = load i32, ptr %a1.first.addr.257
  %a1.last.addr.259 = getelementptr inbounds i32, ptr %a.bounds.256, i32 1
  %a1.last.260 = load i32, ptr %a1.last.addr.259
  %t263 = icmp sle i32 %a1.first.258, %a1.last.260
  %t264 = icmp slt i32 %a1.first.258, 1
  %t265 = icmp sgt i32 %a1.first.258, 2147483647
  %t266 = or i1 %t264, %t265  ; low bound outside index subtype
  %t267 = icmp slt i32 %a1.last.260, 1
  %t268 = icmp sgt i32 %a1.last.260, 2147483647
  %t269 = or i1 %t267, %t268  ; high bound outside index subtype
  %t270 = or i1 %t266, %t269
  %t271 = and i1 %t263, %t270  ; non-null dim bound outside index subtype
  br i1 %t271, label %L1397, label %L1398, !prof !0
L1397:
  %t272 = ptrtoint ptr @__exc.constraint_error to i64
  %t273 = inttoptr i64 %t272 to ptr
  store ptr %t273, ptr @__current_exception  ; array bound outside target index subtype
  %t274 = load ptr, ptr @__pending_detail
  store ptr %t274, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1398:
  %t275 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.254, {ptr, ptr} %t255)
          to label %L1399 unwind label %L1301
L1399:
  %t276 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t277 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t278 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t279 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  invoke void @sparrow__http__log__info_s2184953789(ptr %request_s15198, {ptr, ptr} %fat.245, {ptr, ptr} %t251, {ptr, ptr} %t275, {ptr, ptr} %t276, {ptr, ptr} %t277, {ptr, ptr} %t278, {ptr, ptr} %t279)
          to label %L1400 unwind label %L1301
L1400:
  ; [forum_pages.adb:622:7]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t282 = getelementptr [1 x i8], ptr @.str227, i64 0, i64 0
  %fat.data.283 = insertvalue {ptr, ptr} undef, ptr %t282, 0
  %fat.284 = insertvalue {ptr, ptr} %fat.data.283, ptr @.bnd228, 1
  %t285 = getelementptr [9 x i8], ptr @.str228, i64 0, i64 0
  %fat.data.286 = insertvalue {ptr, ptr} undef, ptr %t285, 0
  %fat.287 = insertvalue {ptr, ptr} %fat.data.286, ptr @.bnd229, 1
  ; apply Str (type conversion)
  %t288 = load {ptr, ptr}, ptr %name_s15201
  %a.bounds.289 = extractvalue {ptr, ptr} %t288, 1
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 0
  %a1.first.291 = load i32, ptr %a1.first.addr.290
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %t296 = icmp sle i32 %a1.first.291, %a1.last.293
  %t297 = icmp slt i32 %a1.first.291, 1
  %t298 = icmp sgt i32 %a1.first.291, 2147483647
  %t299 = or i1 %t297, %t298  ; low bound outside index subtype
  %t300 = icmp slt i32 %a1.last.293, 1
  %t301 = icmp sgt i32 %a1.last.293, 2147483647
  %t302 = or i1 %t300, %t301  ; high bound outside index subtype
  %t303 = or i1 %t299, %t302
  %t304 = and i1 %t296, %t303  ; non-null dim bound outside index subtype
  br i1 %t304, label %L1401, label %L1402, !prof !0
L1401:
  %t305 = ptrtoint ptr @__exc.constraint_error to i64
  %t306 = inttoptr i64 %t305 to ptr
  store ptr %t306, ptr @__current_exception  ; array bound outside target index subtype
  %t307 = load ptr, ptr @__pending_detail
  store ptr %t307, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1402:
  %t308 = getelementptr [1 x i8], ptr @.str229, i64 0, i64 0
  %fat.data.309 = insertvalue {ptr, ptr} undef, ptr %t308, 0
  %fat.310 = insertvalue {ptr, ptr} %fat.data.309, ptr @.bnd230, 1
  %a.bounds.311 = extractvalue {ptr, ptr} %fat.287, 1
  %a1.first.addr.312 = getelementptr inbounds i32, ptr %a.bounds.311, i32 0
  %a1.first.313 = load i32, ptr %a1.first.addr.312
  %a1.last.addr.314 = getelementptr inbounds i32, ptr %a.bounds.311, i32 1
  %a1.last.315 = load i32, ptr %a1.last.addr.314
  %a.data = extractvalue {ptr, ptr} %fat.287, 0
  %a.bounds.317 = extractvalue {ptr, ptr} %t288, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %a.data.322 = extractvalue {ptr, ptr} %t288, 0
  %a.bounds.323 = extractvalue {ptr, ptr} %fat.310, 1
  %a1.first.addr.324 = getelementptr inbounds i32, ptr %a.bounds.323, i32 0
  %a1.first.325 = load i32, ptr %a1.first.addr.324
  %a1.last.addr.326 = getelementptr inbounds i32, ptr %a.bounds.323, i32 1
  %a1.last.327 = load i32, ptr %a1.last.addr.326
  %a.data.328 = extractvalue {ptr, ptr} %fat.310, 0
  %t329 = sext i32 %a1.first.313 to i64
  %t330 = sext i32 %a1.last.315 to i64
  %t331 = sub i64 %t330, %t329
  %t332 = add i64 %t331, 1
  %t333 = icmp sgt i64 %t329, %t330
  %t334 = select i1 %t333, i64 0, i64 %t332
  %t335 = sext i32 %a1.first.319 to i64
  %t336 = sext i32 %a1.last.321 to i64
  %t337 = sub i64 %t336, %t335
  %t338 = add i64 %t337, 1
  %t339 = icmp sgt i64 %t335, %t336
  %t340 = select i1 %t339, i64 0, i64 %t338
  %t341 = add i64 %t334, %t340
  %t342 = sext i32 %a1.first.325 to i64
  %t343 = sext i32 %a1.last.327 to i64
  %t344 = sub i64 %t343, %t342
  %t345 = add i64 %t344, 1
  %t346 = icmp sgt i64 %t342, %t343
  %t347 = select i1 %t346, i64 0, i64 %t345
  %t348 = add i64 %t341, %t347
  %t349 = icmp eq i64 %t334, 0
  %t350 = select i1 %t349, i32 %a1.first.319, i32 %a1.first.313  ; result low (null-left → right's low)
  %t351 = icmp eq i64 %t341, 0
  %t352 = select i1 %t351, i32 %a1.first.325, i32 %t350  ; result low (null-left → right's low)
  %t353 = sext i32 %t352 to i64
  %t354 = add i64 %t353, %t348
  %t355 = sub i64 %t354, 1  ; low + total_len - 1
  %t356 = sext i32 %a1.last.327 to i64
  %t357 = select i1 %t351, i64 %t356, i64 %t355  ; result high (null-left → right's high)
  %t358 = icmp ne i64 %t348, 0
  %t360 = sext i32 2147483647 to i64
  %t361 = icmp sgt i64 %t357, %t360
  %t362 = and i1 %t361, %t358  ; upper-bound check (non-null result)
  br i1 %t362, label %L1403, label %L1404, !prof !0
L1403:
  %t363 = ptrtoint ptr @__exc.constraint_error to i64
  %t364 = inttoptr i64 %t363 to ptr
  store ptr %t364, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t365 = load ptr, ptr @__pending_detail
  store ptr %t365, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1300
L1404:
  %a.block.bytes = add i64 %t348, 8  ; bounds and elements together
  %a.bounds.367 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L1405 unwind label %L1301
L1405:
  %a.data.368 = getelementptr i8, ptr %a.bounds.367, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.368, ptr %a.data, i64 %t334, i1 false)
  %t369 = getelementptr i8, ptr %a.data.368, i64 %t334
  call void @llvm.memcpy.p0.p0.i64(ptr %t369, ptr %a.data.322, i64 %t340, i1 false)
  %t370 = add i64 %t334, %t340  ; past operand 2
  %t371 = getelementptr i8, ptr %a.data.368, i64 %t370
  call void @llvm.memcpy.p0.p0.i64(ptr %t371, ptr %a.data.328, i64 %t347, i1 false)
  %t372 = trunc i64 %t357 to i32
  %a1.first.addr.373 = getelementptr inbounds i32, ptr %a.bounds.367, i32 0
  store i32 %t352, ptr %a1.first.addr.373
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.367, i32 1
  store i32 %t372, ptr %a1.last.addr.374
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %a.data.368, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr %a.bounds.367, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15199, ptr %session_s15200, {ptr, ptr} %fat.284, {ptr, ptr} %fat.376)
          to label %L1406 unwind label %L1301
L1406:
  br label %L1407
L1301:
  %t377 = landingpad { ptr, i32 }
          cleanup
  br label %L1300
L1299:
  %t378 = call i64 @__ada_current_exception()
  %t379 = load ptr, ptr @__reported_detail
  %t380 = call ptr @__ada_master_current()
  store ptr %t380, ptr %t381
  br label %L1408
L1410:
  %t382 = load ptr, ptr %t381
  call void @__ada_master_unwind(ptr %t382)
  br label %L1409
L1408:
  br label %L1412
L1412:
  %t383 = load i32, ptr %t7
  switch i32 %t383, label %L1413 [ i32 1, label %L1414 i32 2, label %L1415 ]
L1415:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1416 unwind label %L1411
L1416:
  br label %L1412
L1414:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1417 unwind label %L1411
L1417:
  br label %L1412
L1411:
  %t388 = landingpad { ptr, i32 }
          cleanup
  br label %L1410
L1409:
  store i8 1, ptr @__finalize_failed
  br label %L1412
L1413:
  %t389 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t390 = icmp ne i8 %t389, 0
  br i1 %t390, label %L1418, label %L1419, !prof !0
L1418:
  br label %L1420
L1420:
  %t391 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t391)  ; a Finalize propagated an exception
  unreachable
L1419:
  store ptr %t379, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t378)  ; propagates after finalization
  unreachable
L1407:
  %t392 = call ptr @__ada_master_current()
  store ptr %t392, ptr %t393
  br label %L1421
L1423:
  %t394 = load ptr, ptr %t393
  call void @__ada_master_unwind(ptr %t394)
  br label %L1422
L1421:
  br label %L1425
L1425:
  %t395 = load i32, ptr %t7
  switch i32 %t395, label %L1426 [ i32 1, label %L1427 i32 2, label %L1428 ]
L1428:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %insert_s15205)
          to label %L1429 unwind label %L1424
L1429:
  br label %L1425
L1427:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15200)
          to label %L1430 unwind label %L1424
L1430:
  br label %L1425
L1424:
  %t400 = landingpad { ptr, i32 }
          cleanup
  br label %L1423
L1422:
  store i8 1, ptr @__finalize_failed
  br label %L1425
L1426:
  %t401 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t402 = icmp ne i8 %t401, 0
  br i1 %t402, label %L1431, label %L1432, !prof !0
L1431:
  br label %L1420  ; a Finalize propagated an exception
L1432:
  %ss.mark.held.403 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.403)  ; secondary stack master left
  ret void
}

  ; [forum_pages.adb:626:4]
  ; CONST Decoy_Hash : {ptr, ptr}
@forum_pages__decoy_hash = global {ptr, ptr} zeroinitializer, align 4

; ============================================================
; PROCEDURE Login
  ; [forum_pages.adb:628:4]
; ============================================================
define void @forum_pages__login_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15209 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %password_s15210 = alloca {ptr, ptr}
  %find_s15211 = alloca [13 x i8], align 8  ; record type
  %t43 = alloca ptr
  %t59 = alloca { i32, i64 }  ; the call's master, then what it hands over
  %t278 = alloca ptr
  %t329 = alloca ptr
  %t341 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1434, label %L1433, !prof !1  ; stack extent probe
L1433:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1434
L1434:
  %request_s15207 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15208 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1435
L1437:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1436
L1435:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L1439
L1441:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1440
L1439:
  ; [forum_pages.adb:629:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15207)
          to label %L1443 unwind label %L1442
L1443:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15209, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1444
L1442:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1441
L1440:
  br label %L1437  ; reraise into the enclosing frame
L1444:
  ; [forum_pages.adb:630:7]
  ; CONST Password : {ptr, ptr}
  ; apply Form_Value (function)
  %t23 = getelementptr [8 x i8], ptr @.str230, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd231, 1
  %t26 = invoke {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr %request_s15207, {ptr, ptr} %fat)
          to label %L1445 unwind label %L1438
L1445:
  store {ptr, ptr} %t26, ptr %password_s15210  ; the object IS the result
  ; [forum_pages.adb:631:7]
  ; VAR Find : ptr
  %t27 = getelementptr i8, ptr %find_s15211, i64 0
  call void @llvm.memset.p0.i64(ptr %t27, i8 0, i64 13, i1 false)  ; cleared
  %t28 = getelementptr i8, ptr %find_s15211, i64 0
  %t30 = getelementptr i8, ptr %t28, i64 4  ; Handle default
  store i64 0, ptr %t30
  %t32 = getelementptr i8, ptr %t28, i64 12  ; Has_Row default
  store i8 0, ptr %t32
  invoke void @sparrow__sqlite__statement.initialize(ptr %find_s15211)
          to label %L1446 unwind label %L1438
L1446:
  store i32 2, ptr %t7
  ; [forum_pages.adb:633:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Form_Is_Ours (function)
  %t37 = invoke i8 @forum_pages__form_is_ours_s4213283068(ptr %request_s15207, ptr %response_s15208, ptr %session_s15209)
          to label %L1448 unwind label %L1438
L1448:
  %t39 = icmp ne i8 %t37, 0
  %t40 = xor i1 %t39, 1
  %t38 = zext i1 %t40 to i8
  %t41 = icmp ne i8 %t38, 0
  br i1 %t41, label %L1449, label %L1450  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1449:
  ; [forum_pages.adb:634:10]
  ; RETURN from Login
  %t42 = call ptr @__ada_master_current()
  store ptr %t42, ptr %t43
  br label %L1451
L1453:
  %t44 = load ptr, ptr %t43
  call void @__ada_master_unwind(ptr %t44)
  br label %L1452
L1451:
  br label %L1455
L1455:
  %t45 = load i32, ptr %t7
  switch i32 %t45, label %L1456 [ i32 1, label %L1457 i32 2, label %L1458 ]
L1458:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %find_s15211)
          to label %L1459 unwind label %L1454
L1459:
  br label %L1455
L1457:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15209)
          to label %L1460 unwind label %L1454
L1460:
  br label %L1455
L1454:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L1453
L1452:
  store i8 1, ptr @__finalize_failed
  br label %L1455
L1456:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L1461, label %L1462, !prof !0
L1461:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; a Finalize propagated an exception
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1462:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L1450:
  br label %L1447
  ; -- END IF
L1447:
  ; [forum_pages.adb:636:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  ; apply Worker_Database (function)
  %t58 = add i32 1, 0  ; static level of the master in hand
  store i32 %t58, ptr %t59
  %t60 = getelementptr i8, ptr %t59, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t60  ; nothing handed over yet
  %t61 = add i32 1, 0  ; static level of the master in hand
  %t62 = add i32 %t61, 1  ; the callee's activation level
  %t63 = invoke ptr @forum_pages__worker_database_s3200528529(ptr %request_s15207, i32 %t62, ptr %t59)
          to label %L1463 unwind label %L1438
L1463:
  %t64 = load i32, ptr %t59  ; the level of the value it returned
  %t65 = getelementptr i8, ptr %t59, i64 8  ; the coextensions a result hands over
  %t66 = load i64, ptr %t65  ; the coextensions it handed over
  %t67 = getelementptr i8, ptr %t63, i64 0  ; field
  %t68 = load ptr, ptr %t67  ; .Element
  %t69 = icmp eq ptr %t68, null
  br i1 %t69, label %L1464, label %L1465, !prof !0
L1464:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  %t71 = inttoptr i64 %t70 to ptr
  store ptr %t71, ptr @__current_exception  ; access check (null dereference)
  %t72 = load ptr, ptr @__pending_detail
  store ptr %t72, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1465:
  %t74 = getelementptr [52 x i8], ptr @.str231, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd232, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %t68, ptr %find_s15211, {ptr, ptr} %fat.76)
          to label %L1466 unwind label %L1438
L1466:
  ; [forum_pages.adb:638:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t78 = add i32 0, 1
  %t81 = icmp sge i32 %t78, 1
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L1468, label %L1467, !prof !1
L1467:
  %t84 = ptrtoint ptr @__exc.constraint_error to i64
  %t85 = inttoptr i64 %t84 to ptr
  store ptr %t85, ptr @__current_exception  ; bound check
  %t86 = load ptr, ptr @__pending_detail
  store ptr %t86, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1468:
  ; apply Trimmed (function)
  ; apply Form_Text (function)
  %t88 = getelementptr [4 x i8], ptr @.str232, i64 0, i64 0
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr @.bnd233, 1
  %t91 = getelementptr [0 x i8], ptr @.str233, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd234, 1
  %t94 = invoke {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr %request_s15207, {ptr, ptr} %fat.90, {ptr, ptr} %fat.93)
          to label %L1469 unwind label %L1438
L1469:
  %t95 = invoke {ptr, ptr} @forum_pages__trimmed_s2479921647({ptr, ptr} %t94)
          to label %L1470 unwind label %L1438
L1470:
  invoke void @sparrow__sqlite__bind_s4090000978(ptr %find_s15211, i32 %t78, {ptr, ptr} %t95)
          to label %L1471 unwind label %L1438
L1471:
  ; [forum_pages.adb:639:7]
  ; IF statement
  ; -- evaluate condition
  %t97 = load {ptr, ptr}, ptr %password_s15210
  %a.bounds = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t103 = sext i32 %a1.first to i64
  %t104 = sext i32 %a1.last to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = add i32 0, 200
  %t111 = sext i32 %t109 to i64
  %t110 = icmp sle i64 %t108, %t111
  %t112 = zext i1 %t110 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_check1475
Landthen_check1475:
  br i1 %t113, label %Landthen_right1473, label %Landthen_done1474
Landthen_right1473:
  ; apply Next_Row (function)
  %t115 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %find_s15211)
          to label %L1476 unwind label %L1438
L1476:
  %t116 = icmp ne i8 %t115, 0
  br label %Landthen_merge1477
Landthen_merge1477:
  br label %Landthen_done1474
Landthen_done1474:
  %t117 = phi i1 [ false, %Landthen_check1475 ], [ %t116, %Landthen_merge1477 ]
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L1478, label %L1479  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1478:
  ; [forum_pages.adb:640:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Verify (function)
  %t120 = load {ptr, ptr}, ptr %password_s15210
  ; apply Str (type conversion)
  ; apply Text (function)
  %t122 = getelementptr [8 x i8], ptr @.str234, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd235, 1
  %t125 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %find_s15211, {ptr, ptr} %fat.124)
          to label %L1481 unwind label %L1438
L1481:
  %a.bounds.126 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t133 = icmp sle i32 %a1.first.128, %a1.last.130
  %t134 = icmp slt i32 %a1.first.128, 1
  %t135 = icmp sgt i32 %a1.first.128, 2147483647
  %t136 = or i1 %t134, %t135  ; low bound outside index subtype
  %t137 = icmp slt i32 %a1.last.130, 1
  %t138 = icmp sgt i32 %a1.last.130, 2147483647
  %t139 = or i1 %t137, %t138  ; high bound outside index subtype
  %t140 = or i1 %t136, %t139
  %t141 = and i1 %t133, %t140  ; non-null dim bound outside index subtype
  br i1 %t141, label %L1482, label %L1483, !prof !0
L1482:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; array bound outside target index subtype
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1483:
  %t145 = invoke i8 @sparrow__crypto__passwords__verify_s3429916118({ptr, ptr} %t120, {ptr, ptr} %t125)
          to label %L1484 unwind label %L1438
L1484:
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L1485, label %L1486  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1485:
  ; [forum_pages.adb:641:13]
  ; CALL Log_In
  ; apply Log_In (procedure)
  ; apply Integer_Value (function)
  %t149 = getelementptr [2 x i8], ptr @.str235, i64 0, i64 0
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %t149, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr @.bnd236, 1
  %t152 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %find_s15211, {ptr, ptr} %fat.151)
          to label %L1487 unwind label %L1438
L1487:
  ; apply Text (function)
  %t154 = getelementptr [4 x i8], ptr @.str236, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd237, 1
  %t157 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %find_s15211, {ptr, ptr} %fat.156)
          to label %L1488 unwind label %L1438
L1488:
  invoke void @forum_pages__log_in_s3240286260(ptr %session_s15209, i64 %t152, {ptr, ptr} %t157)
          to label %L1489 unwind label %L1438
L1489:
  ; [forum_pages.adb:642:13]
  ; CALL Info
  ; apply Info (procedure)
  %t159 = getelementptr [9 x i8], ptr @.str237, i64 0, i64 0
  %fat.data.160 = insertvalue {ptr, ptr} undef, ptr %t159, 0
  %fat.161 = insertvalue {ptr, ptr} %fat.data.160, ptr @.bnd238, 1
  ; apply Field (function)
  %t162 = getelementptr [4 x i8], ptr @.str238, i64 0, i64 0
  %fat.data.163 = insertvalue {ptr, ptr} undef, ptr %t162, 0
  %fat.164 = insertvalue {ptr, ptr} %fat.data.163, ptr @.bnd239, 1
  ; apply Integer_Value (function)
  %t166 = getelementptr [2 x i8], ptr @.str239, i64 0, i64 0
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %t166, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr @.bnd240, 1
  %t169 = invoke i64 @sparrow__sqlite__integer_value_s3206698014(ptr %find_s15211, {ptr, ptr} %fat.168)
          to label %L1490 unwind label %L1438
L1490:
  %t170 = invoke {ptr, ptr} @sparrow__logs__field_s3720745613({ptr, ptr} %fat.164, i64 %t169)
          to label %L1491 unwind label %L1438
L1491:
  %t171 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t172 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t173 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t174 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t175 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  invoke void @sparrow__http__log__info_s2184953789(ptr %request_s15207, {ptr, ptr} %fat.161, {ptr, ptr} %t170, {ptr, ptr} %t171, {ptr, ptr} %t172, {ptr, ptr} %t173, {ptr, ptr} %t174, {ptr, ptr} %t175)
          to label %L1492 unwind label %L1438
L1492:
  ; [forum_pages.adb:643:13]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t178 = getelementptr [1 x i8], ptr @.str240, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd241, 1
  %t181 = getelementptr [14 x i8], ptr @.str241, i64 0, i64 0
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %t181, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr @.bnd242, 1
  ; apply Str (type conversion)
  ; apply Text (function)
  %t185 = getelementptr [4 x i8], ptr @.str242, i64 0, i64 0
  %fat.data.186 = insertvalue {ptr, ptr} undef, ptr %t185, 0
  %fat.187 = insertvalue {ptr, ptr} %fat.data.186, ptr @.bnd243, 1
  %t188 = invoke {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %find_s15211, {ptr, ptr} %fat.187)
          to label %L1493 unwind label %L1438
L1493:
  %a.bounds.189 = extractvalue {ptr, ptr} %t188, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.191 = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %t196 = icmp sle i32 %a1.first.191, %a1.last.193
  %t197 = icmp slt i32 %a1.first.191, 1
  %t198 = icmp sgt i32 %a1.first.191, 2147483647
  %t199 = or i1 %t197, %t198  ; low bound outside index subtype
  %t200 = icmp slt i32 %a1.last.193, 1
  %t201 = icmp sgt i32 %a1.last.193, 2147483647
  %t202 = or i1 %t200, %t201  ; high bound outside index subtype
  %t203 = or i1 %t199, %t202
  %t204 = and i1 %t196, %t203  ; non-null dim bound outside index subtype
  br i1 %t204, label %L1494, label %L1495, !prof !0
L1494:
  %t205 = ptrtoint ptr @__exc.constraint_error to i64
  %t206 = inttoptr i64 %t205 to ptr
  store ptr %t206, ptr @__current_exception  ; array bound outside target index subtype
  %t207 = load ptr, ptr @__pending_detail
  store ptr %t207, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1495:
  %t208 = getelementptr [1 x i8], ptr @.str243, i64 0, i64 0
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %t208, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr @.bnd244, 1
  %a.bounds.211 = extractvalue {ptr, ptr} %fat.183, 1
  %a1.first.addr.212 = getelementptr inbounds i32, ptr %a.bounds.211, i32 0
  %a1.first.213 = load i32, ptr %a1.first.addr.212
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.211, i32 1
  %a1.last.215 = load i32, ptr %a1.last.addr.214
  %a.data = extractvalue {ptr, ptr} %fat.183, 0
  %a.bounds.217 = extractvalue {ptr, ptr} %t188, 1
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.217, i32 0
  %a1.first.219 = load i32, ptr %a1.first.addr.218
  %a1.last.addr.220 = getelementptr inbounds i32, ptr %a.bounds.217, i32 1
  %a1.last.221 = load i32, ptr %a1.last.addr.220
  %a.data.222 = extractvalue {ptr, ptr} %t188, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %fat.210, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %a.data.228 = extractvalue {ptr, ptr} %fat.210, 0
  %t229 = sext i32 %a1.first.213 to i64
  %t230 = sext i32 %a1.last.215 to i64
  %t231 = sub i64 %t230, %t229
  %t232 = add i64 %t231, 1
  %t233 = icmp sgt i64 %t229, %t230
  %t234 = select i1 %t233, i64 0, i64 %t232
  %t235 = sext i32 %a1.first.219 to i64
  %t236 = sext i32 %a1.last.221 to i64
  %t237 = sub i64 %t236, %t235
  %t238 = add i64 %t237, 1
  %t239 = icmp sgt i64 %t235, %t236
  %t240 = select i1 %t239, i64 0, i64 %t238
  %t241 = add i64 %t234, %t240
  %t242 = sext i32 %a1.first.225 to i64
  %t243 = sext i32 %a1.last.227 to i64
  %t244 = sub i64 %t243, %t242
  %t245 = add i64 %t244, 1
  %t246 = icmp sgt i64 %t242, %t243
  %t247 = select i1 %t246, i64 0, i64 %t245
  %t248 = add i64 %t241, %t247
  %t249 = icmp eq i64 %t234, 0
  %t250 = select i1 %t249, i32 %a1.first.219, i32 %a1.first.213  ; result low (null-left → right's low)
  %t251 = icmp eq i64 %t241, 0
  %t252 = select i1 %t251, i32 %a1.first.225, i32 %t250  ; result low (null-left → right's low)
  %t253 = sext i32 %t252 to i64
  %t254 = add i64 %t253, %t248
  %t255 = sub i64 %t254, 1  ; low + total_len - 1
  %t256 = sext i32 %a1.last.227 to i64
  %t257 = select i1 %t251, i64 %t256, i64 %t255  ; result high (null-left → right's high)
  %t258 = icmp ne i64 %t248, 0
  %t260 = sext i32 2147483647 to i64
  %t261 = icmp sgt i64 %t257, %t260
  %t262 = and i1 %t261, %t258  ; upper-bound check (non-null result)
  br i1 %t262, label %L1496, label %L1497, !prof !0
L1496:
  %t263 = ptrtoint ptr @__exc.constraint_error to i64
  %t264 = inttoptr i64 %t263 to ptr
  store ptr %t264, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t265 = load ptr, ptr @__pending_detail
  store ptr %t265, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1497:
  %a.block.bytes = add i64 %t248, 8  ; bounds and elements together
  %a.bounds.267 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L1498 unwind label %L1438
L1498:
  %a.data.268 = getelementptr i8, ptr %a.bounds.267, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.268, ptr %a.data, i64 %t234, i1 false)
  %t269 = getelementptr i8, ptr %a.data.268, i64 %t234
  call void @llvm.memcpy.p0.p0.i64(ptr %t269, ptr %a.data.222, i64 %t240, i1 false)
  %t270 = add i64 %t234, %t240  ; past operand 2
  %t271 = getelementptr i8, ptr %a.data.268, i64 %t270
  call void @llvm.memcpy.p0.p0.i64(ptr %t271, ptr %a.data.228, i64 %t247, i1 false)
  %t272 = trunc i64 %t257 to i32
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.267, i32 0
  store i32 %t252, ptr %a1.first.addr.273
  %a1.last.addr.274 = getelementptr inbounds i32, ptr %a.bounds.267, i32 1
  store i32 %t272, ptr %a1.last.addr.274
  %fat.data.275 = insertvalue {ptr, ptr} undef, ptr %a.data.268, 0
  %fat.276 = insertvalue {ptr, ptr} %fat.data.275, ptr %a.bounds.267, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15208, ptr %session_s15209, {ptr, ptr} %fat.180, {ptr, ptr} %fat.276)
          to label %L1499 unwind label %L1438
L1499:
  ; [forum_pages.adb:644:13]
  ; RETURN from Login
  %t277 = call ptr @__ada_master_current()
  store ptr %t277, ptr %t278
  br label %L1500
L1502:
  %t279 = load ptr, ptr %t278
  call void @__ada_master_unwind(ptr %t279)
  br label %L1501
L1500:
  br label %L1504
L1504:
  %t280 = load i32, ptr %t7
  switch i32 %t280, label %L1505 [ i32 1, label %L1506 i32 2, label %L1507 ]
L1507:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %find_s15211)
          to label %L1508 unwind label %L1503
L1508:
  br label %L1504
L1506:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15209)
          to label %L1509 unwind label %L1503
L1509:
  br label %L1504
L1503:
  %t285 = landingpad { ptr, i32 }
          cleanup
  br label %L1502
L1501:
  store i8 1, ptr @__finalize_failed
  br label %L1504
L1505:
  %t286 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t287 = icmp ne i8 %t286, 0
  br i1 %t287, label %L1510, label %L1511, !prof !0
L1510:
  %t288 = ptrtoint ptr @__exc.program_error to i64
  %t289 = inttoptr i64 %t288 to ptr
  store ptr %t289, ptr @__current_exception  ; a Finalize propagated an exception
  %t290 = load ptr, ptr @__pending_detail
  store ptr %t290, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1437
L1511:
  %ss.mark.held.291 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.291)  ; leaving every secondary stack master
  ret void
L1486:
  br label %L1480
  ; -- END IF
L1480:
  br label %L1472

  ; -- ELSIF #1
  ; [forum_pages.adb:646:7]
L1479:
  ; apply Verify (function)
  %t292 = getelementptr [0 x i8], ptr @.str244, i64 0, i64 0
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %t292, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr @.bnd245, 1
  %t295 = load {ptr, ptr}, ptr @forum_pages__decoy_hash
  %t296 = invoke i8 @sparrow__crypto__passwords__verify_s3429916118({ptr, ptr} %fat.294, {ptr, ptr} %t295)
          to label %L1512 unwind label %L1438
L1512:
  %t297 = icmp ne i8 %t296, 0
  br i1 %t297, label %L1513, label %L1514  ; ELSIF cond
L1513:
  br label %L1472
L1514:
  br label %L1472
  ; -- END IF
L1472:
  ; [forum_pages.adb:650:7]
  ; CALL Warning
  ; apply Warning (procedure)
  %t299 = getelementptr [12 x i8], ptr @.str245, i64 0, i64 0
  %fat.data.300 = insertvalue {ptr, ptr} undef, ptr %t299, 0
  %fat.301 = insertvalue {ptr, ptr} %fat.data.300, ptr @.bnd246, 1
  ; apply Field (function)
  %t302 = getelementptr [4 x i8], ptr @.str246, i64 0, i64 0
  %fat.data.303 = insertvalue {ptr, ptr} undef, ptr %t302, 0
  %fat.304 = insertvalue {ptr, ptr} %fat.data.303, ptr @.bnd247, 1
  ; apply Form_Value (function)
  %t306 = getelementptr [4 x i8], ptr @.str247, i64 0, i64 0
  %fat.data.307 = insertvalue {ptr, ptr} undef, ptr %t306, 0
  %fat.308 = insertvalue {ptr, ptr} %fat.data.307, ptr @.bnd248, 1
  %t309 = invoke {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr %request_s15207, {ptr, ptr} %fat.308)
          to label %L1515 unwind label %L1438
L1515:
  %t310 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.304, {ptr, ptr} %t309)
          to label %L1516 unwind label %L1438
L1516:
  %t311 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t312 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t313 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t314 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  %t315 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  invoke void @sparrow__http__log__warning_s2184953789(ptr %request_s15207, {ptr, ptr} %fat.301, {ptr, ptr} %t310, {ptr, ptr} %t311, {ptr, ptr} %t312, {ptr, ptr} %t313, {ptr, ptr} %t314, {ptr, ptr} %t315)
          to label %L1517 unwind label %L1438
L1517:
  ; [forum_pages.adb:652:7]
  ; CALL Account_Page
  ; apply Account_Page (procedure)
  %t319 = getelementptr [5 x i8], ptr @.str248, i64 0, i64 0
  %fat.data.320 = insertvalue {ptr, ptr} undef, ptr %t319, 0
  %fat.321 = insertvalue {ptr, ptr} %fat.data.320, ptr @.bnd249, 1
  %t322 = getelementptr [36 x i8], ptr @.str249, i64 0, i64 0
  %fat.data.323 = insertvalue {ptr, ptr} undef, ptr %t322, 0
  %fat.324 = insertvalue {ptr, ptr} %fat.data.323, ptr @.bnd250, 1
  invoke void @forum_pages__account_page_s3605371027(ptr %request_s15207, ptr %response_s15208, ptr %session_s15209, {ptr, ptr} %fat.321, {ptr, ptr} %fat.324)
          to label %L1518 unwind label %L1438
L1518:
  br label %L1519
L1438:
  %t325 = landingpad { ptr, i32 }
          cleanup
  br label %L1437
L1436:
  %t326 = call i64 @__ada_current_exception()
  %t327 = load ptr, ptr @__reported_detail
  %t328 = call ptr @__ada_master_current()
  store ptr %t328, ptr %t329
  br label %L1520
L1522:
  %t330 = load ptr, ptr %t329
  call void @__ada_master_unwind(ptr %t330)
  br label %L1521
L1520:
  br label %L1524
L1524:
  %t331 = load i32, ptr %t7
  switch i32 %t331, label %L1525 [ i32 1, label %L1526 i32 2, label %L1527 ]
L1527:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %find_s15211)
          to label %L1528 unwind label %L1523
L1528:
  br label %L1524
L1526:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15209)
          to label %L1529 unwind label %L1523
L1529:
  br label %L1524
L1523:
  %t336 = landingpad { ptr, i32 }
          cleanup
  br label %L1522
L1521:
  store i8 1, ptr @__finalize_failed
  br label %L1524
L1525:
  %t337 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t338 = icmp ne i8 %t337, 0
  br i1 %t338, label %L1530, label %L1531, !prof !0
L1530:
  br label %L1532
L1532:
  %t339 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t339)  ; a Finalize propagated an exception
  unreachable
L1531:
  store ptr %t327, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t326)  ; propagates after finalization
  unreachable
L1519:
  %t340 = call ptr @__ada_master_current()
  store ptr %t340, ptr %t341
  br label %L1533
L1535:
  %t342 = load ptr, ptr %t341
  call void @__ada_master_unwind(ptr %t342)
  br label %L1534
L1533:
  br label %L1537
L1537:
  %t343 = load i32, ptr %t7
  switch i32 %t343, label %L1538 [ i32 1, label %L1539 i32 2, label %L1540 ]
L1540:
  store i32 1, ptr %t7
  invoke void @sparrow__sqlite__statement.finalize(ptr %find_s15211)
          to label %L1541 unwind label %L1536
L1541:
  br label %L1537
L1539:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15209)
          to label %L1542 unwind label %L1536
L1542:
  br label %L1537
L1536:
  %t348 = landingpad { ptr, i32 }
          cleanup
  br label %L1535
L1534:
  store i8 1, ptr @__finalize_failed
  br label %L1537
L1538:
  %t349 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t350 = icmp ne i8 %t349, 0
  br i1 %t350, label %L1543, label %L1544, !prof !0
L1543:
  br label %L1532  ; a Finalize propagated an exception
L1544:
  %ss.mark.held.351 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.351)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Logout
  ; [forum_pages.adb:655:4]
; ============================================================
define void @forum_pages__logout_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t11 = alloca i32  ; finalization cursor
  %t13 = alloca ptr
  %session_s15214 = alloca [137 x i8], align 8  ; record type
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %t40 = alloca ptr
  %t50 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1546, label %L1545, !prof !1  ; stack extent probe
L1545:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1546
L1546:
  %request_s15212 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15213 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L1547
L1549:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L1548
L1547:
  store i32 0, ptr %t11
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L1551
L1553:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L1552
L1551:
  ; [forum_pages.adb:656:7]
  ; VAR Session : ptr
  ; apply Load (function)
  %t18 = invoke ptr @sparrow__http__sessions__load_s3065144342(ptr @forum_pages__visitors, ptr %request_s15212)
          to label %L1555 unwind label %L1554
L1555:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t11
  call void @llvm.memmove.p0.p0.i64(ptr %session_s15214, ptr %t18, i64 137, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t11
  store i32 1, ptr %t7
  br label %L1556
L1554:
  %t21 = landingpad { ptr, i32 }
          cleanup
  br label %L1553
L1552:
  br label %L1549  ; reraise into the enclosing frame
L1556:
  ; [forum_pages.adb:658:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Form_Is_Ours (function)
  %t25 = invoke i8 @forum_pages__form_is_ours_s4213283068(ptr %request_s15212, ptr %response_s15213, ptr %session_s15214)
          to label %L1558 unwind label %L1550
L1558:
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L1559, label %L1560  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1559:
  ; [forum_pages.adb:659:10]
  ; CALL Clear
  ; apply Clear (procedure)
  invoke void @sparrow__http__sessions__clear_s2174823711(ptr %session_s15214)
          to label %L1561 unwind label %L1550
L1561:
  ; [forum_pages.adb:660:10]
  ; CALL Redirect_With
  ; apply Redirect_With (procedure)
  %t30 = getelementptr [1 x i8], ptr @.str250, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd251, 1
  %t33 = getelementptr [19 x i8], ptr @.str251, i64 0, i64 0
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr @.bnd252, 1
  invoke void @forum_pages__redirect_with_s3030765679(ptr %response_s15213, ptr %session_s15214, {ptr, ptr} %fat, {ptr, ptr} %fat.35)
          to label %L1562 unwind label %L1550
L1562:
  br label %L1557
L1560:
  br label %L1557
  ; -- END IF
L1557:
  br label %L1563
L1550:
  %t36 = landingpad { ptr, i32 }
          cleanup
  br label %L1549
L1548:
  %t37 = call i64 @__ada_current_exception()
  %t38 = load ptr, ptr @__reported_detail
  %t39 = call ptr @__ada_master_current()
  store ptr %t39, ptr %t40
  br label %L1564
L1566:
  %t41 = load ptr, ptr %t40
  call void @__ada_master_unwind(ptr %t41)
  br label %L1565
L1564:
  br label %L1568
L1568:
  %t42 = load i32, ptr %t7
  switch i32 %t42, label %L1569 [ i32 1, label %L1570 ]
L1570:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15214)
          to label %L1571 unwind label %L1567
L1571:
  br label %L1568
L1567:
  %t45 = landingpad { ptr, i32 }
          cleanup
  br label %L1566
L1565:
  store i8 1, ptr @__finalize_failed
  br label %L1568
L1569:
  %t46 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L1572, label %L1573, !prof !0
L1572:
  br label %L1574
L1574:
  %t48 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t48)  ; a Finalize propagated an exception
  unreachable
L1573:
  store ptr %t38, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t37)  ; propagates after finalization
  unreachable
L1563:
  %t49 = call ptr @__ada_master_current()
  store ptr %t49, ptr %t50
  br label %L1575
L1577:
  %t51 = load ptr, ptr %t50
  call void @__ada_master_unwind(ptr %t51)
  br label %L1576
L1575:
  br label %L1579
L1579:
  %t52 = load i32, ptr %t7
  switch i32 %t52, label %L1580 [ i32 1, label %L1581 ]
L1581:
  store i32 0, ptr %t7
  invoke void @sparrow__http__sessions__session.finalize(ptr %session_s15214)
          to label %L1582 unwind label %L1578
L1582:
  br label %L1579
L1578:
  %t55 = landingpad { ptr, i32 }
          cleanup
  br label %L1577
L1576:
  store i8 1, ptr @__finalize_failed
  br label %L1579
L1580:
  %t56 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L1583, label %L1584, !prof !0
L1583:
  br label %L1574  ; a Finalize propagated an exception
L1584:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @forum_pages___elab() {
entry:
  %t16 = alloca [40 x i8]  ; array aggregate (composite elems)
  %t398 = alloca i160, align 8  ; the result came back as a value
  %t820 = alloca i160, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t941 = alloca i32
  %t966 = alloca i32
  %t1021 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1586, label %L1585, !prof !1  ; stack extent probe
L1585:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1586
L1586:
  ; elaborate Views
  %t5 = getelementptr i8, ptr @forum_pages__views, i64 0
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1588, label %L1587, !prof !1
L1587:
  br label %L1589
L1589:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1588:
  %t13 = getelementptr i8, ptr %t5, i64 16  ; Total default
  store i32 %t6, ptr %t13
  %t14 = getelementptr i8, ptr %t5, i64 0  ; Items
  store {ptr, ptr} zeroinitializer, ptr %t14  ; access default = null
  ; elaborate Steps
  %t15 = getelementptr i8, ptr @forum_pages__steps.data, i64 0
  ; apply Step (function)
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L1591, label %L1590, !prof !1
L1590:
  br label %L1589  ; bound check
L1591:
  %t23 = getelementptr [34 x i8], ptr @.str252, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd253, 1
  %t26 = getelementptr [31 x i8], ptr @.str253, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd254, 1
  %t29 = getelementptr [47 x i8], ptr @.str254, i64 0, i64 0
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr @.bnd255, 1
  %t32 = getelementptr [25 x i8], ptr @.str255, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd256, 1
  %t35 = getelementptr [51 x i8], ptr @.str256, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd257, 1
  %t38 = getelementptr [36 x i8], ptr @.str257, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd258, 1
  %t41 = getelementptr [32 x i8], ptr @.str258, i64 0, i64 0
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd259, 1
  %t44 = getelementptr [26 x i8], ptr @.str259, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd260, 1
  %t47 = getelementptr [46 x i8], ptr @.str260, i64 0, i64 0
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr @.bnd261, 1
  %t50 = getelementptr [52 x i8], ptr @.str261, i64 0, i64 0
  %fat.data.51 = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat.52 = insertvalue {ptr, ptr} %fat.data.51, ptr @.bnd262, 1
  %t53 = getelementptr [34 x i8], ptr @.str262, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd263, 1
  %t56 = getelementptr [30 x i8], ptr @.str263, i64 0, i64 0
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd264, 1
  %t59 = getelementptr [46 x i8], ptr @.str264, i64 0, i64 0
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr @.bnd265, 1
  %t62 = getelementptr [44 x i8], ptr @.str265, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd266, 1
  %t65 = getelementptr [24 x i8], ptr @.str266, i64 0, i64 0
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd267, 1
  %t68 = getelementptr [50 x i8], ptr @.str267, i64 0, i64 0
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr @.bnd268, 1
  %t71 = getelementptr [65 x i8], ptr @.str268, i64 0, i64 0
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr @.bnd269, 1
  %t74 = getelementptr [74 x i8], ptr @.str269, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd270, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %fat.28, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %a.data.88 = extractvalue {ptr, ptr} %fat.28, 0
  %a.bounds.89 = extractvalue {ptr, ptr} %fat.31, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %a.data.94 = extractvalue {ptr, ptr} %fat.31, 0
  %a.bounds.95 = extractvalue {ptr, ptr} %fat.34, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %a.data.100 = extractvalue {ptr, ptr} %fat.34, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %fat.37, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %a.data.106 = extractvalue {ptr, ptr} %fat.37, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %fat.40, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %a.data.112 = extractvalue {ptr, ptr} %fat.40, 0
  %a.bounds.113 = extractvalue {ptr, ptr} %fat.43, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %a.data.118 = extractvalue {ptr, ptr} %fat.43, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %fat.46, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %a.data.124 = extractvalue {ptr, ptr} %fat.46, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %fat.49, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %a.data.130 = extractvalue {ptr, ptr} %fat.49, 0
  %a.bounds.131 = extractvalue {ptr, ptr} %fat.52, 1
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.131, i32 0
  %a1.first.133 = load i32, ptr %a1.first.addr.132
  %a1.last.addr.134 = getelementptr inbounds i32, ptr %a.bounds.131, i32 1
  %a1.last.135 = load i32, ptr %a1.last.addr.134
  %a.data.136 = extractvalue {ptr, ptr} %fat.52, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %fat.55, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %a.data.142 = extractvalue {ptr, ptr} %fat.55, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %fat.58, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %a.data.148 = extractvalue {ptr, ptr} %fat.58, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %fat.61, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %a.data.154 = extractvalue {ptr, ptr} %fat.61, 0
  %a.bounds.155 = extractvalue {ptr, ptr} %fat.64, 1
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %a.bounds.155, i32 0
  %a1.first.157 = load i32, ptr %a1.first.addr.156
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %a.bounds.155, i32 1
  %a1.last.159 = load i32, ptr %a1.last.addr.158
  %a.data.160 = extractvalue {ptr, ptr} %fat.64, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %fat.67, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %a.data.166 = extractvalue {ptr, ptr} %fat.67, 0
  %a.bounds.167 = extractvalue {ptr, ptr} %fat.70, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  %a.data.172 = extractvalue {ptr, ptr} %fat.70, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %fat.73, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %a.data.178 = extractvalue {ptr, ptr} %fat.73, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %a.data.184 = extractvalue {ptr, ptr} %fat.76, 0
  %t185 = sext i32 %a1.first to i64
  %t186 = sext i32 %a1.last to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = sext i32 %a1.first.85 to i64
  %t192 = sext i32 %a1.last.87 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = add i64 %t190, %t196
  %t198 = sext i32 %a1.first.91 to i64
  %t199 = sext i32 %a1.last.93 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = add i64 %t197, %t203
  %t205 = sext i32 %a1.first.97 to i64
  %t206 = sext i32 %a1.last.99 to i64
  %t207 = sub i64 %t206, %t205
  %t208 = add i64 %t207, 1
  %t209 = icmp sgt i64 %t205, %t206
  %t210 = select i1 %t209, i64 0, i64 %t208
  %t211 = add i64 %t204, %t210
  %t212 = sext i32 %a1.first.103 to i64
  %t213 = sext i32 %a1.last.105 to i64
  %t214 = sub i64 %t213, %t212
  %t215 = add i64 %t214, 1
  %t216 = icmp sgt i64 %t212, %t213
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = add i64 %t211, %t217
  %t219 = sext i32 %a1.first.109 to i64
  %t220 = sext i32 %a1.last.111 to i64
  %t221 = sub i64 %t220, %t219
  %t222 = add i64 %t221, 1
  %t223 = icmp sgt i64 %t219, %t220
  %t224 = select i1 %t223, i64 0, i64 %t222
  %t225 = add i64 %t218, %t224
  %t226 = sext i32 %a1.first.115 to i64
  %t227 = sext i32 %a1.last.117 to i64
  %t228 = sub i64 %t227, %t226
  %t229 = add i64 %t228, 1
  %t230 = icmp sgt i64 %t226, %t227
  %t231 = select i1 %t230, i64 0, i64 %t229
  %t232 = add i64 %t225, %t231
  %t233 = sext i32 %a1.first.121 to i64
  %t234 = sext i32 %a1.last.123 to i64
  %t235 = sub i64 %t234, %t233
  %t236 = add i64 %t235, 1
  %t237 = icmp sgt i64 %t233, %t234
  %t238 = select i1 %t237, i64 0, i64 %t236
  %t239 = add i64 %t232, %t238
  %t240 = sext i32 %a1.first.127 to i64
  %t241 = sext i32 %a1.last.129 to i64
  %t242 = sub i64 %t241, %t240
  %t243 = add i64 %t242, 1
  %t244 = icmp sgt i64 %t240, %t241
  %t245 = select i1 %t244, i64 0, i64 %t243
  %t246 = add i64 %t239, %t245
  %t247 = sext i32 %a1.first.133 to i64
  %t248 = sext i32 %a1.last.135 to i64
  %t249 = sub i64 %t248, %t247
  %t250 = add i64 %t249, 1
  %t251 = icmp sgt i64 %t247, %t248
  %t252 = select i1 %t251, i64 0, i64 %t250
  %t253 = add i64 %t246, %t252
  %t254 = sext i32 %a1.first.139 to i64
  %t255 = sext i32 %a1.last.141 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %t260 = add i64 %t253, %t259
  %t261 = sext i32 %a1.first.145 to i64
  %t262 = sext i32 %a1.last.147 to i64
  %t263 = sub i64 %t262, %t261
  %t264 = add i64 %t263, 1
  %t265 = icmp sgt i64 %t261, %t262
  %t266 = select i1 %t265, i64 0, i64 %t264
  %t267 = add i64 %t260, %t266
  %t268 = sext i32 %a1.first.151 to i64
  %t269 = sext i32 %a1.last.153 to i64
  %t270 = sub i64 %t269, %t268
  %t271 = add i64 %t270, 1
  %t272 = icmp sgt i64 %t268, %t269
  %t273 = select i1 %t272, i64 0, i64 %t271
  %t274 = add i64 %t267, %t273
  %t275 = sext i32 %a1.first.157 to i64
  %t276 = sext i32 %a1.last.159 to i64
  %t277 = sub i64 %t276, %t275
  %t278 = add i64 %t277, 1
  %t279 = icmp sgt i64 %t275, %t276
  %t280 = select i1 %t279, i64 0, i64 %t278
  %t281 = add i64 %t274, %t280
  %t282 = sext i32 %a1.first.163 to i64
  %t283 = sext i32 %a1.last.165 to i64
  %t284 = sub i64 %t283, %t282
  %t285 = add i64 %t284, 1
  %t286 = icmp sgt i64 %t282, %t283
  %t287 = select i1 %t286, i64 0, i64 %t285
  %t288 = add i64 %t281, %t287
  %t289 = sext i32 %a1.first.169 to i64
  %t290 = sext i32 %a1.last.171 to i64
  %t291 = sub i64 %t290, %t289
  %t292 = add i64 %t291, 1
  %t293 = icmp sgt i64 %t289, %t290
  %t294 = select i1 %t293, i64 0, i64 %t292
  %t295 = add i64 %t288, %t294
  %t296 = sext i32 %a1.first.175 to i64
  %t297 = sext i32 %a1.last.177 to i64
  %t298 = sub i64 %t297, %t296
  %t299 = add i64 %t298, 1
  %t300 = icmp sgt i64 %t296, %t297
  %t301 = select i1 %t300, i64 0, i64 %t299
  %t302 = add i64 %t295, %t301
  %t303 = sext i32 %a1.first.181 to i64
  %t304 = sext i32 %a1.last.183 to i64
  %t305 = sub i64 %t304, %t303
  %t306 = add i64 %t305, 1
  %t307 = icmp sgt i64 %t303, %t304
  %t308 = select i1 %t307, i64 0, i64 %t306
  %t309 = add i64 %t302, %t308
  %t310 = icmp eq i64 %t190, 0
  %t311 = select i1 %t310, i32 %a1.first.85, i32 %a1.first  ; result low (null-left → right's low)
  %t312 = icmp eq i64 %t197, 0
  %t313 = select i1 %t312, i32 %a1.first.91, i32 %t311  ; result low (null-left → right's low)
  %t314 = icmp eq i64 %t204, 0
  %t315 = select i1 %t314, i32 %a1.first.97, i32 %t313  ; result low (null-left → right's low)
  %t316 = icmp eq i64 %t211, 0
  %t317 = select i1 %t316, i32 %a1.first.103, i32 %t315  ; result low (null-left → right's low)
  %t318 = icmp eq i64 %t218, 0
  %t319 = select i1 %t318, i32 %a1.first.109, i32 %t317  ; result low (null-left → right's low)
  %t320 = icmp eq i64 %t225, 0
  %t321 = select i1 %t320, i32 %a1.first.115, i32 %t319  ; result low (null-left → right's low)
  %t322 = icmp eq i64 %t232, 0
  %t323 = select i1 %t322, i32 %a1.first.121, i32 %t321  ; result low (null-left → right's low)
  %t324 = icmp eq i64 %t239, 0
  %t325 = select i1 %t324, i32 %a1.first.127, i32 %t323  ; result low (null-left → right's low)
  %t326 = icmp eq i64 %t246, 0
  %t327 = select i1 %t326, i32 %a1.first.133, i32 %t325  ; result low (null-left → right's low)
  %t328 = icmp eq i64 %t253, 0
  %t329 = select i1 %t328, i32 %a1.first.139, i32 %t327  ; result low (null-left → right's low)
  %t330 = icmp eq i64 %t260, 0
  %t331 = select i1 %t330, i32 %a1.first.145, i32 %t329  ; result low (null-left → right's low)
  %t332 = icmp eq i64 %t267, 0
  %t333 = select i1 %t332, i32 %a1.first.151, i32 %t331  ; result low (null-left → right's low)
  %t334 = icmp eq i64 %t274, 0
  %t335 = select i1 %t334, i32 %a1.first.157, i32 %t333  ; result low (null-left → right's low)
  %t336 = icmp eq i64 %t281, 0
  %t337 = select i1 %t336, i32 %a1.first.163, i32 %t335  ; result low (null-left → right's low)
  %t338 = icmp eq i64 %t288, 0
  %t339 = select i1 %t338, i32 %a1.first.169, i32 %t337  ; result low (null-left → right's low)
  %t340 = icmp eq i64 %t295, 0
  %t341 = select i1 %t340, i32 %a1.first.175, i32 %t339  ; result low (null-left → right's low)
  %t342 = icmp eq i64 %t302, 0
  %t343 = select i1 %t342, i32 %a1.first.181, i32 %t341  ; result low (null-left → right's low)
  %t344 = sext i32 %t343 to i64
  %t345 = add i64 %t344, %t309
  %t346 = sub i64 %t345, 1  ; low + total_len - 1
  %t347 = sext i32 %a1.last.183 to i64
  %t348 = select i1 %t342, i64 %t347, i64 %t346  ; result high (null-left → right's high)
  %t349 = icmp ne i64 %t309, 0
  %t351 = sext i32 2147483647 to i64
  %t352 = icmp sgt i64 %t348, %t351
  %t353 = and i1 %t352, %t349  ; upper-bound check (non-null result)
  br i1 %t353, label %L1592, label %L1593, !prof !0
L1592:
  br label %L1589  ; catenation result upper bound exceeds index subtype
L1593:
  %a.block.bytes = add i64 %t309, 8  ; bounds and elements together
  %a.bounds.355 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.356 = getelementptr i8, ptr %a.bounds.355, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.356, ptr %a.data, i64 %t190, i1 false)
  %t357 = getelementptr i8, ptr %a.data.356, i64 %t190
  call void @llvm.memcpy.p0.p0.i64(ptr %t357, ptr %a.data.88, i64 %t196, i1 false)
  %t358 = add i64 %t190, %t196  ; past operand 2
  %t359 = getelementptr i8, ptr %a.data.356, i64 %t358
  call void @llvm.memcpy.p0.p0.i64(ptr %t359, ptr %a.data.94, i64 %t203, i1 false)
  %t360 = add i64 %t358, %t203  ; past operand 3
  %t361 = getelementptr i8, ptr %a.data.356, i64 %t360
  call void @llvm.memcpy.p0.p0.i64(ptr %t361, ptr %a.data.100, i64 %t210, i1 false)
  %t362 = add i64 %t360, %t210  ; past operand 4
  %t363 = getelementptr i8, ptr %a.data.356, i64 %t362
  call void @llvm.memcpy.p0.p0.i64(ptr %t363, ptr %a.data.106, i64 %t217, i1 false)
  %t364 = add i64 %t362, %t217  ; past operand 5
  %t365 = getelementptr i8, ptr %a.data.356, i64 %t364
  call void @llvm.memcpy.p0.p0.i64(ptr %t365, ptr %a.data.112, i64 %t224, i1 false)
  %t366 = add i64 %t364, %t224  ; past operand 6
  %t367 = getelementptr i8, ptr %a.data.356, i64 %t366
  call void @llvm.memcpy.p0.p0.i64(ptr %t367, ptr %a.data.118, i64 %t231, i1 false)
  %t368 = add i64 %t366, %t231  ; past operand 7
  %t369 = getelementptr i8, ptr %a.data.356, i64 %t368
  call void @llvm.memcpy.p0.p0.i64(ptr %t369, ptr %a.data.124, i64 %t238, i1 false)
  %t370 = add i64 %t368, %t238  ; past operand 8
  %t371 = getelementptr i8, ptr %a.data.356, i64 %t370
  call void @llvm.memcpy.p0.p0.i64(ptr %t371, ptr %a.data.130, i64 %t245, i1 false)
  %t372 = add i64 %t370, %t245  ; past operand 9
  %t373 = getelementptr i8, ptr %a.data.356, i64 %t372
  call void @llvm.memcpy.p0.p0.i64(ptr %t373, ptr %a.data.136, i64 %t252, i1 false)
  %t374 = add i64 %t372, %t252  ; past operand 10
  %t375 = getelementptr i8, ptr %a.data.356, i64 %t374
  call void @llvm.memcpy.p0.p0.i64(ptr %t375, ptr %a.data.142, i64 %t259, i1 false)
  %t376 = add i64 %t374, %t259  ; past operand 11
  %t377 = getelementptr i8, ptr %a.data.356, i64 %t376
  call void @llvm.memcpy.p0.p0.i64(ptr %t377, ptr %a.data.148, i64 %t266, i1 false)
  %t378 = add i64 %t376, %t266  ; past operand 12
  %t379 = getelementptr i8, ptr %a.data.356, i64 %t378
  call void @llvm.memcpy.p0.p0.i64(ptr %t379, ptr %a.data.154, i64 %t273, i1 false)
  %t380 = add i64 %t378, %t273  ; past operand 13
  %t381 = getelementptr i8, ptr %a.data.356, i64 %t380
  call void @llvm.memcpy.p0.p0.i64(ptr %t381, ptr %a.data.160, i64 %t280, i1 false)
  %t382 = add i64 %t380, %t280  ; past operand 14
  %t383 = getelementptr i8, ptr %a.data.356, i64 %t382
  call void @llvm.memcpy.p0.p0.i64(ptr %t383, ptr %a.data.166, i64 %t287, i1 false)
  %t384 = add i64 %t382, %t287  ; past operand 15
  %t385 = getelementptr i8, ptr %a.data.356, i64 %t384
  call void @llvm.memcpy.p0.p0.i64(ptr %t385, ptr %a.data.172, i64 %t294, i1 false)
  %t386 = add i64 %t384, %t294  ; past operand 16
  %t387 = getelementptr i8, ptr %a.data.356, i64 %t386
  call void @llvm.memcpy.p0.p0.i64(ptr %t387, ptr %a.data.178, i64 %t301, i1 false)
  %t388 = add i64 %t386, %t301  ; past operand 17
  %t389 = getelementptr i8, ptr %a.data.356, i64 %t388
  call void @llvm.memcpy.p0.p0.i64(ptr %t389, ptr %a.data.184, i64 %t308, i1 false)
  %t390 = trunc i64 %t348 to i32
  %a1.first.addr.391 = getelementptr inbounds i32, ptr %a.bounds.355, i32 0
  store i32 %t343, ptr %a1.first.addr.391
  %a1.last.addr.392 = getelementptr inbounds i32, ptr %a.bounds.355, i32 1
  store i32 %t390, ptr %a1.last.addr.392
  %fat.data.393 = insertvalue {ptr, ptr} undef, ptr %a.data.356, 0
  %fat.394 = insertvalue {ptr, ptr} %fat.data.393, ptr %a.bounds.355, 1
  %t395 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t395, label %L1595, label %L1594, !prof !1
L1594:
  br label %L1596
L1596:
  %t396 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t396)  ; subprogram body not yet elaborated
  unreachable
L1595:
  %t397 = call i160 @sparrow__migrations__step_s3322750333(i32 %t17, {ptr, ptr} %fat.394)
  store i160 %t397, ptr %t398, align 8
  %t399 = getelementptr i8, ptr %t16, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t399, ptr %t398, i64 20, i1 false)
  ; apply Step (function)
  %t400 = add i32 0, 2
  %t403 = icmp sge i32 %t400, 1
  %t404 = icmp sle i32 %t400, 2147483647
  %t405 = and i1 %t403, %t404
  br i1 %t405, label %L1598, label %L1597, !prof !1
L1597:
  br label %L1589  ; bound check
L1598:
  %t406 = getelementptr [25 x i8], ptr @.str270, i64 0, i64 0
  %fat.data.407 = insertvalue {ptr, ptr} undef, ptr %t406, 0
  %fat.408 = insertvalue {ptr, ptr} %fat.data.407, ptr @.bnd271, 1
  %t409 = getelementptr [31 x i8], ptr @.str271, i64 0, i64 0
  %fat.data.410 = insertvalue {ptr, ptr} undef, ptr %t409, 0
  %fat.411 = insertvalue {ptr, ptr} %fat.data.410, ptr @.bnd272, 1
  %t412 = getelementptr [25 x i8], ptr @.str272, i64 0, i64 0
  %fat.data.413 = insertvalue {ptr, ptr} undef, ptr %t412, 0
  %fat.414 = insertvalue {ptr, ptr} %fat.data.413, ptr @.bnd273, 1
  %t415 = getelementptr [29 x i8], ptr @.str273, i64 0, i64 0
  %fat.data.416 = insertvalue {ptr, ptr} undef, ptr %t415, 0
  %fat.417 = insertvalue {ptr, ptr} %fat.data.416, ptr @.bnd274, 1
  %t418 = getelementptr [21 x i8], ptr @.str274, i64 0, i64 0
  %fat.data.419 = insertvalue {ptr, ptr} undef, ptr %t418, 0
  %fat.420 = insertvalue {ptr, ptr} %fat.data.419, ptr @.bnd275, 1
  %t421 = getelementptr [34 x i8], ptr @.str275, i64 0, i64 0
  %fat.data.422 = insertvalue {ptr, ptr} undef, ptr %t421, 0
  %fat.423 = insertvalue {ptr, ptr} %fat.data.422, ptr @.bnd276, 1
  %t424 = getelementptr [53 x i8], ptr @.str276, i64 0, i64 0
  %fat.data.425 = insertvalue {ptr, ptr} undef, ptr %t424, 0
  %fat.426 = insertvalue {ptr, ptr} %fat.data.425, ptr @.bnd277, 1
  %t427 = getelementptr [28 x i8], ptr @.str277, i64 0, i64 0
  %fat.data.428 = insertvalue {ptr, ptr} undef, ptr %t427, 0
  %fat.429 = insertvalue {ptr, ptr} %fat.data.428, ptr @.bnd278, 1
  %t430 = getelementptr [28 x i8], ptr @.str278, i64 0, i64 0
  %fat.data.431 = insertvalue {ptr, ptr} undef, ptr %t430, 0
  %fat.432 = insertvalue {ptr, ptr} %fat.data.431, ptr @.bnd279, 1
  %t433 = getelementptr [32 x i8], ptr @.str279, i64 0, i64 0
  %fat.data.434 = insertvalue {ptr, ptr} undef, ptr %t433, 0
  %fat.435 = insertvalue {ptr, ptr} %fat.data.434, ptr @.bnd280, 1
  %t436 = getelementptr [71 x i8], ptr @.str280, i64 0, i64 0
  %fat.data.437 = insertvalue {ptr, ptr} undef, ptr %t436, 0
  %fat.438 = insertvalue {ptr, ptr} %fat.data.437, ptr @.bnd281, 1
  %t439 = getelementptr [25 x i8], ptr @.str281, i64 0, i64 0
  %fat.data.440 = insertvalue {ptr, ptr} undef, ptr %t439, 0
  %fat.441 = insertvalue {ptr, ptr} %fat.data.440, ptr @.bnd282, 1
  %t442 = getelementptr [81 x i8], ptr @.str282, i64 0, i64 0
  %fat.data.443 = insertvalue {ptr, ptr} undef, ptr %t442, 0
  %fat.444 = insertvalue {ptr, ptr} %fat.data.443, ptr @.bnd283, 1
  %t445 = getelementptr [52 x i8], ptr @.str283, i64 0, i64 0
  %fat.data.446 = insertvalue {ptr, ptr} undef, ptr %t445, 0
  %fat.447 = insertvalue {ptr, ptr} %fat.data.446, ptr @.bnd284, 1
  %t448 = getelementptr [70 x i8], ptr @.str284, i64 0, i64 0
  %fat.data.449 = insertvalue {ptr, ptr} undef, ptr %t448, 0
  %fat.450 = insertvalue {ptr, ptr} %fat.data.449, ptr @.bnd285, 1
  %t451 = getelementptr [55 x i8], ptr @.str285, i64 0, i64 0
  %fat.data.452 = insertvalue {ptr, ptr} undef, ptr %t451, 0
  %fat.453 = insertvalue {ptr, ptr} %fat.data.452, ptr @.bnd286, 1
  %t454 = getelementptr [64 x i8], ptr @.str286, i64 0, i64 0
  %fat.data.455 = insertvalue {ptr, ptr} undef, ptr %t454, 0
  %fat.456 = insertvalue {ptr, ptr} %fat.data.455, ptr @.bnd287, 1
  %t457 = getelementptr [64 x i8], ptr @.str287, i64 0, i64 0
  %fat.data.458 = insertvalue {ptr, ptr} undef, ptr %t457, 0
  %fat.459 = insertvalue {ptr, ptr} %fat.data.458, ptr @.bnd288, 1
  %t460 = getelementptr [65 x i8], ptr @.str288, i64 0, i64 0
  %fat.data.461 = insertvalue {ptr, ptr} undef, ptr %t460, 0
  %fat.462 = insertvalue {ptr, ptr} %fat.data.461, ptr @.bnd289, 1
  %t463 = getelementptr [46 x i8], ptr @.str289, i64 0, i64 0
  %fat.data.464 = insertvalue {ptr, ptr} undef, ptr %t463, 0
  %fat.465 = insertvalue {ptr, ptr} %fat.data.464, ptr @.bnd290, 1
  %a.bounds.466 = extractvalue {ptr, ptr} %fat.408, 1
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.466, i32 0
  %a1.first.468 = load i32, ptr %a1.first.addr.467
  %a1.last.addr.469 = getelementptr inbounds i32, ptr %a.bounds.466, i32 1
  %a1.last.470 = load i32, ptr %a1.last.addr.469
  %a.data.471 = extractvalue {ptr, ptr} %fat.408, 0
  %a.bounds.472 = extractvalue {ptr, ptr} %fat.411, 1
  %a1.first.addr.473 = getelementptr inbounds i32, ptr %a.bounds.472, i32 0
  %a1.first.474 = load i32, ptr %a1.first.addr.473
  %a1.last.addr.475 = getelementptr inbounds i32, ptr %a.bounds.472, i32 1
  %a1.last.476 = load i32, ptr %a1.last.addr.475
  %a.data.477 = extractvalue {ptr, ptr} %fat.411, 0
  %a.bounds.478 = extractvalue {ptr, ptr} %fat.414, 1
  %a1.first.addr.479 = getelementptr inbounds i32, ptr %a.bounds.478, i32 0
  %a1.first.480 = load i32, ptr %a1.first.addr.479
  %a1.last.addr.481 = getelementptr inbounds i32, ptr %a.bounds.478, i32 1
  %a1.last.482 = load i32, ptr %a1.last.addr.481
  %a.data.483 = extractvalue {ptr, ptr} %fat.414, 0
  %a.bounds.484 = extractvalue {ptr, ptr} %fat.417, 1
  %a1.first.addr.485 = getelementptr inbounds i32, ptr %a.bounds.484, i32 0
  %a1.first.486 = load i32, ptr %a1.first.addr.485
  %a1.last.addr.487 = getelementptr inbounds i32, ptr %a.bounds.484, i32 1
  %a1.last.488 = load i32, ptr %a1.last.addr.487
  %a.data.489 = extractvalue {ptr, ptr} %fat.417, 0
  %a.bounds.490 = extractvalue {ptr, ptr} %fat.420, 1
  %a1.first.addr.491 = getelementptr inbounds i32, ptr %a.bounds.490, i32 0
  %a1.first.492 = load i32, ptr %a1.first.addr.491
  %a1.last.addr.493 = getelementptr inbounds i32, ptr %a.bounds.490, i32 1
  %a1.last.494 = load i32, ptr %a1.last.addr.493
  %a.data.495 = extractvalue {ptr, ptr} %fat.420, 0
  %a.bounds.496 = extractvalue {ptr, ptr} %fat.423, 1
  %a1.first.addr.497 = getelementptr inbounds i32, ptr %a.bounds.496, i32 0
  %a1.first.498 = load i32, ptr %a1.first.addr.497
  %a1.last.addr.499 = getelementptr inbounds i32, ptr %a.bounds.496, i32 1
  %a1.last.500 = load i32, ptr %a1.last.addr.499
  %a.data.501 = extractvalue {ptr, ptr} %fat.423, 0
  %a.bounds.502 = extractvalue {ptr, ptr} %fat.426, 1
  %a1.first.addr.503 = getelementptr inbounds i32, ptr %a.bounds.502, i32 0
  %a1.first.504 = load i32, ptr %a1.first.addr.503
  %a1.last.addr.505 = getelementptr inbounds i32, ptr %a.bounds.502, i32 1
  %a1.last.506 = load i32, ptr %a1.last.addr.505
  %a.data.507 = extractvalue {ptr, ptr} %fat.426, 0
  %a.bounds.508 = extractvalue {ptr, ptr} %fat.429, 1
  %a1.first.addr.509 = getelementptr inbounds i32, ptr %a.bounds.508, i32 0
  %a1.first.510 = load i32, ptr %a1.first.addr.509
  %a1.last.addr.511 = getelementptr inbounds i32, ptr %a.bounds.508, i32 1
  %a1.last.512 = load i32, ptr %a1.last.addr.511
  %a.data.513 = extractvalue {ptr, ptr} %fat.429, 0
  %a.bounds.514 = extractvalue {ptr, ptr} %fat.432, 1
  %a1.first.addr.515 = getelementptr inbounds i32, ptr %a.bounds.514, i32 0
  %a1.first.516 = load i32, ptr %a1.first.addr.515
  %a1.last.addr.517 = getelementptr inbounds i32, ptr %a.bounds.514, i32 1
  %a1.last.518 = load i32, ptr %a1.last.addr.517
  %a.data.519 = extractvalue {ptr, ptr} %fat.432, 0
  %a.bounds.520 = extractvalue {ptr, ptr} %fat.435, 1
  %a1.first.addr.521 = getelementptr inbounds i32, ptr %a.bounds.520, i32 0
  %a1.first.522 = load i32, ptr %a1.first.addr.521
  %a1.last.addr.523 = getelementptr inbounds i32, ptr %a.bounds.520, i32 1
  %a1.last.524 = load i32, ptr %a1.last.addr.523
  %a.data.525 = extractvalue {ptr, ptr} %fat.435, 0
  %a.bounds.526 = extractvalue {ptr, ptr} %fat.438, 1
  %a1.first.addr.527 = getelementptr inbounds i32, ptr %a.bounds.526, i32 0
  %a1.first.528 = load i32, ptr %a1.first.addr.527
  %a1.last.addr.529 = getelementptr inbounds i32, ptr %a.bounds.526, i32 1
  %a1.last.530 = load i32, ptr %a1.last.addr.529
  %a.data.531 = extractvalue {ptr, ptr} %fat.438, 0
  %a.bounds.532 = extractvalue {ptr, ptr} %fat.441, 1
  %a1.first.addr.533 = getelementptr inbounds i32, ptr %a.bounds.532, i32 0
  %a1.first.534 = load i32, ptr %a1.first.addr.533
  %a1.last.addr.535 = getelementptr inbounds i32, ptr %a.bounds.532, i32 1
  %a1.last.536 = load i32, ptr %a1.last.addr.535
  %a.data.537 = extractvalue {ptr, ptr} %fat.441, 0
  %a.bounds.538 = extractvalue {ptr, ptr} %fat.444, 1
  %a1.first.addr.539 = getelementptr inbounds i32, ptr %a.bounds.538, i32 0
  %a1.first.540 = load i32, ptr %a1.first.addr.539
  %a1.last.addr.541 = getelementptr inbounds i32, ptr %a.bounds.538, i32 1
  %a1.last.542 = load i32, ptr %a1.last.addr.541
  %a.data.543 = extractvalue {ptr, ptr} %fat.444, 0
  %a.bounds.544 = extractvalue {ptr, ptr} %fat.447, 1
  %a1.first.addr.545 = getelementptr inbounds i32, ptr %a.bounds.544, i32 0
  %a1.first.546 = load i32, ptr %a1.first.addr.545
  %a1.last.addr.547 = getelementptr inbounds i32, ptr %a.bounds.544, i32 1
  %a1.last.548 = load i32, ptr %a1.last.addr.547
  %a.data.549 = extractvalue {ptr, ptr} %fat.447, 0
  %a.bounds.550 = extractvalue {ptr, ptr} %fat.450, 1
  %a1.first.addr.551 = getelementptr inbounds i32, ptr %a.bounds.550, i32 0
  %a1.first.552 = load i32, ptr %a1.first.addr.551
  %a1.last.addr.553 = getelementptr inbounds i32, ptr %a.bounds.550, i32 1
  %a1.last.554 = load i32, ptr %a1.last.addr.553
  %a.data.555 = extractvalue {ptr, ptr} %fat.450, 0
  %a.bounds.556 = extractvalue {ptr, ptr} %fat.453, 1
  %a1.first.addr.557 = getelementptr inbounds i32, ptr %a.bounds.556, i32 0
  %a1.first.558 = load i32, ptr %a1.first.addr.557
  %a1.last.addr.559 = getelementptr inbounds i32, ptr %a.bounds.556, i32 1
  %a1.last.560 = load i32, ptr %a1.last.addr.559
  %a.data.561 = extractvalue {ptr, ptr} %fat.453, 0
  %a.bounds.562 = extractvalue {ptr, ptr} %fat.456, 1
  %a1.first.addr.563 = getelementptr inbounds i32, ptr %a.bounds.562, i32 0
  %a1.first.564 = load i32, ptr %a1.first.addr.563
  %a1.last.addr.565 = getelementptr inbounds i32, ptr %a.bounds.562, i32 1
  %a1.last.566 = load i32, ptr %a1.last.addr.565
  %a.data.567 = extractvalue {ptr, ptr} %fat.456, 0
  %a.bounds.568 = extractvalue {ptr, ptr} %fat.459, 1
  %a1.first.addr.569 = getelementptr inbounds i32, ptr %a.bounds.568, i32 0
  %a1.first.570 = load i32, ptr %a1.first.addr.569
  %a1.last.addr.571 = getelementptr inbounds i32, ptr %a.bounds.568, i32 1
  %a1.last.572 = load i32, ptr %a1.last.addr.571
  %a.data.573 = extractvalue {ptr, ptr} %fat.459, 0
  %a.bounds.574 = extractvalue {ptr, ptr} %fat.462, 1
  %a1.first.addr.575 = getelementptr inbounds i32, ptr %a.bounds.574, i32 0
  %a1.first.576 = load i32, ptr %a1.first.addr.575
  %a1.last.addr.577 = getelementptr inbounds i32, ptr %a.bounds.574, i32 1
  %a1.last.578 = load i32, ptr %a1.last.addr.577
  %a.data.579 = extractvalue {ptr, ptr} %fat.462, 0
  %a.bounds.580 = extractvalue {ptr, ptr} %fat.465, 1
  %a1.first.addr.581 = getelementptr inbounds i32, ptr %a.bounds.580, i32 0
  %a1.first.582 = load i32, ptr %a1.first.addr.581
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %a.bounds.580, i32 1
  %a1.last.584 = load i32, ptr %a1.last.addr.583
  %a.data.585 = extractvalue {ptr, ptr} %fat.465, 0
  %t586 = sext i32 %a1.first.468 to i64
  %t587 = sext i32 %a1.last.470 to i64
  %t588 = sub i64 %t587, %t586
  %t589 = add i64 %t588, 1
  %t590 = icmp sgt i64 %t586, %t587
  %t591 = select i1 %t590, i64 0, i64 %t589
  %t592 = sext i32 %a1.first.474 to i64
  %t593 = sext i32 %a1.last.476 to i64
  %t594 = sub i64 %t593, %t592
  %t595 = add i64 %t594, 1
  %t596 = icmp sgt i64 %t592, %t593
  %t597 = select i1 %t596, i64 0, i64 %t595
  %t598 = add i64 %t591, %t597
  %t599 = sext i32 %a1.first.480 to i64
  %t600 = sext i32 %a1.last.482 to i64
  %t601 = sub i64 %t600, %t599
  %t602 = add i64 %t601, 1
  %t603 = icmp sgt i64 %t599, %t600
  %t604 = select i1 %t603, i64 0, i64 %t602
  %t605 = add i64 %t598, %t604
  %t606 = sext i32 %a1.first.486 to i64
  %t607 = sext i32 %a1.last.488 to i64
  %t608 = sub i64 %t607, %t606
  %t609 = add i64 %t608, 1
  %t610 = icmp sgt i64 %t606, %t607
  %t611 = select i1 %t610, i64 0, i64 %t609
  %t612 = add i64 %t605, %t611
  %t613 = sext i32 %a1.first.492 to i64
  %t614 = sext i32 %a1.last.494 to i64
  %t615 = sub i64 %t614, %t613
  %t616 = add i64 %t615, 1
  %t617 = icmp sgt i64 %t613, %t614
  %t618 = select i1 %t617, i64 0, i64 %t616
  %t619 = add i64 %t612, %t618
  %t620 = sext i32 %a1.first.498 to i64
  %t621 = sext i32 %a1.last.500 to i64
  %t622 = sub i64 %t621, %t620
  %t623 = add i64 %t622, 1
  %t624 = icmp sgt i64 %t620, %t621
  %t625 = select i1 %t624, i64 0, i64 %t623
  %t626 = add i64 %t619, %t625
  %t627 = sext i32 %a1.first.504 to i64
  %t628 = sext i32 %a1.last.506 to i64
  %t629 = sub i64 %t628, %t627
  %t630 = add i64 %t629, 1
  %t631 = icmp sgt i64 %t627, %t628
  %t632 = select i1 %t631, i64 0, i64 %t630
  %t633 = add i64 %t626, %t632
  %t634 = sext i32 %a1.first.510 to i64
  %t635 = sext i32 %a1.last.512 to i64
  %t636 = sub i64 %t635, %t634
  %t637 = add i64 %t636, 1
  %t638 = icmp sgt i64 %t634, %t635
  %t639 = select i1 %t638, i64 0, i64 %t637
  %t640 = add i64 %t633, %t639
  %t641 = sext i32 %a1.first.516 to i64
  %t642 = sext i32 %a1.last.518 to i64
  %t643 = sub i64 %t642, %t641
  %t644 = add i64 %t643, 1
  %t645 = icmp sgt i64 %t641, %t642
  %t646 = select i1 %t645, i64 0, i64 %t644
  %t647 = add i64 %t640, %t646
  %t648 = sext i32 %a1.first.522 to i64
  %t649 = sext i32 %a1.last.524 to i64
  %t650 = sub i64 %t649, %t648
  %t651 = add i64 %t650, 1
  %t652 = icmp sgt i64 %t648, %t649
  %t653 = select i1 %t652, i64 0, i64 %t651
  %t654 = add i64 %t647, %t653
  %t655 = sext i32 %a1.first.528 to i64
  %t656 = sext i32 %a1.last.530 to i64
  %t657 = sub i64 %t656, %t655
  %t658 = add i64 %t657, 1
  %t659 = icmp sgt i64 %t655, %t656
  %t660 = select i1 %t659, i64 0, i64 %t658
  %t661 = add i64 %t654, %t660
  %t662 = sext i32 %a1.first.534 to i64
  %t663 = sext i32 %a1.last.536 to i64
  %t664 = sub i64 %t663, %t662
  %t665 = add i64 %t664, 1
  %t666 = icmp sgt i64 %t662, %t663
  %t667 = select i1 %t666, i64 0, i64 %t665
  %t668 = add i64 %t661, %t667
  %t669 = sext i32 %a1.first.540 to i64
  %t670 = sext i32 %a1.last.542 to i64
  %t671 = sub i64 %t670, %t669
  %t672 = add i64 %t671, 1
  %t673 = icmp sgt i64 %t669, %t670
  %t674 = select i1 %t673, i64 0, i64 %t672
  %t675 = add i64 %t668, %t674
  %t676 = sext i32 %a1.first.546 to i64
  %t677 = sext i32 %a1.last.548 to i64
  %t678 = sub i64 %t677, %t676
  %t679 = add i64 %t678, 1
  %t680 = icmp sgt i64 %t676, %t677
  %t681 = select i1 %t680, i64 0, i64 %t679
  %t682 = add i64 %t675, %t681
  %t683 = sext i32 %a1.first.552 to i64
  %t684 = sext i32 %a1.last.554 to i64
  %t685 = sub i64 %t684, %t683
  %t686 = add i64 %t685, 1
  %t687 = icmp sgt i64 %t683, %t684
  %t688 = select i1 %t687, i64 0, i64 %t686
  %t689 = add i64 %t682, %t688
  %t690 = sext i32 %a1.first.558 to i64
  %t691 = sext i32 %a1.last.560 to i64
  %t692 = sub i64 %t691, %t690
  %t693 = add i64 %t692, 1
  %t694 = icmp sgt i64 %t690, %t691
  %t695 = select i1 %t694, i64 0, i64 %t693
  %t696 = add i64 %t689, %t695
  %t697 = sext i32 %a1.first.564 to i64
  %t698 = sext i32 %a1.last.566 to i64
  %t699 = sub i64 %t698, %t697
  %t700 = add i64 %t699, 1
  %t701 = icmp sgt i64 %t697, %t698
  %t702 = select i1 %t701, i64 0, i64 %t700
  %t703 = add i64 %t696, %t702
  %t704 = sext i32 %a1.first.570 to i64
  %t705 = sext i32 %a1.last.572 to i64
  %t706 = sub i64 %t705, %t704
  %t707 = add i64 %t706, 1
  %t708 = icmp sgt i64 %t704, %t705
  %t709 = select i1 %t708, i64 0, i64 %t707
  %t710 = add i64 %t703, %t709
  %t711 = sext i32 %a1.first.576 to i64
  %t712 = sext i32 %a1.last.578 to i64
  %t713 = sub i64 %t712, %t711
  %t714 = add i64 %t713, 1
  %t715 = icmp sgt i64 %t711, %t712
  %t716 = select i1 %t715, i64 0, i64 %t714
  %t717 = add i64 %t710, %t716
  %t718 = sext i32 %a1.first.582 to i64
  %t719 = sext i32 %a1.last.584 to i64
  %t720 = sub i64 %t719, %t718
  %t721 = add i64 %t720, 1
  %t722 = icmp sgt i64 %t718, %t719
  %t723 = select i1 %t722, i64 0, i64 %t721
  %t724 = add i64 %t717, %t723
  %t725 = icmp eq i64 %t591, 0
  %t726 = select i1 %t725, i32 %a1.first.474, i32 %a1.first.468  ; result low (null-left → right's low)
  %t727 = icmp eq i64 %t598, 0
  %t728 = select i1 %t727, i32 %a1.first.480, i32 %t726  ; result low (null-left → right's low)
  %t729 = icmp eq i64 %t605, 0
  %t730 = select i1 %t729, i32 %a1.first.486, i32 %t728  ; result low (null-left → right's low)
  %t731 = icmp eq i64 %t612, 0
  %t732 = select i1 %t731, i32 %a1.first.492, i32 %t730  ; result low (null-left → right's low)
  %t733 = icmp eq i64 %t619, 0
  %t734 = select i1 %t733, i32 %a1.first.498, i32 %t732  ; result low (null-left → right's low)
  %t735 = icmp eq i64 %t626, 0
  %t736 = select i1 %t735, i32 %a1.first.504, i32 %t734  ; result low (null-left → right's low)
  %t737 = icmp eq i64 %t633, 0
  %t738 = select i1 %t737, i32 %a1.first.510, i32 %t736  ; result low (null-left → right's low)
  %t739 = icmp eq i64 %t640, 0
  %t740 = select i1 %t739, i32 %a1.first.516, i32 %t738  ; result low (null-left → right's low)
  %t741 = icmp eq i64 %t647, 0
  %t742 = select i1 %t741, i32 %a1.first.522, i32 %t740  ; result low (null-left → right's low)
  %t743 = icmp eq i64 %t654, 0
  %t744 = select i1 %t743, i32 %a1.first.528, i32 %t742  ; result low (null-left → right's low)
  %t745 = icmp eq i64 %t661, 0
  %t746 = select i1 %t745, i32 %a1.first.534, i32 %t744  ; result low (null-left → right's low)
  %t747 = icmp eq i64 %t668, 0
  %t748 = select i1 %t747, i32 %a1.first.540, i32 %t746  ; result low (null-left → right's low)
  %t749 = icmp eq i64 %t675, 0
  %t750 = select i1 %t749, i32 %a1.first.546, i32 %t748  ; result low (null-left → right's low)
  %t751 = icmp eq i64 %t682, 0
  %t752 = select i1 %t751, i32 %a1.first.552, i32 %t750  ; result low (null-left → right's low)
  %t753 = icmp eq i64 %t689, 0
  %t754 = select i1 %t753, i32 %a1.first.558, i32 %t752  ; result low (null-left → right's low)
  %t755 = icmp eq i64 %t696, 0
  %t756 = select i1 %t755, i32 %a1.first.564, i32 %t754  ; result low (null-left → right's low)
  %t757 = icmp eq i64 %t703, 0
  %t758 = select i1 %t757, i32 %a1.first.570, i32 %t756  ; result low (null-left → right's low)
  %t759 = icmp eq i64 %t710, 0
  %t760 = select i1 %t759, i32 %a1.first.576, i32 %t758  ; result low (null-left → right's low)
  %t761 = icmp eq i64 %t717, 0
  %t762 = select i1 %t761, i32 %a1.first.582, i32 %t760  ; result low (null-left → right's low)
  %t763 = sext i32 %t762 to i64
  %t764 = add i64 %t763, %t724
  %t765 = sub i64 %t764, 1  ; low + total_len - 1
  %t766 = sext i32 %a1.last.584 to i64
  %t767 = select i1 %t761, i64 %t766, i64 %t765  ; result high (null-left → right's high)
  %t768 = icmp ne i64 %t724, 0
  %t770 = sext i32 2147483647 to i64
  %t771 = icmp sgt i64 %t767, %t770
  %t772 = and i1 %t771, %t768  ; upper-bound check (non-null result)
  br i1 %t772, label %L1599, label %L1600, !prof !0
L1599:
  br label %L1589  ; catenation result upper bound exceeds index subtype
L1600:
  %a.block.bytes.773 = add i64 %t724, 8  ; bounds and elements together
  %a.bounds.774 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.773)
  %a.data.775 = getelementptr i8, ptr %a.bounds.774, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.775, ptr %a.data.471, i64 %t591, i1 false)
  %t776 = getelementptr i8, ptr %a.data.775, i64 %t591
  call void @llvm.memcpy.p0.p0.i64(ptr %t776, ptr %a.data.477, i64 %t597, i1 false)
  %t777 = add i64 %t591, %t597  ; past operand 2
  %t778 = getelementptr i8, ptr %a.data.775, i64 %t777
  call void @llvm.memcpy.p0.p0.i64(ptr %t778, ptr %a.data.483, i64 %t604, i1 false)
  %t779 = add i64 %t777, %t604  ; past operand 3
  %t780 = getelementptr i8, ptr %a.data.775, i64 %t779
  call void @llvm.memcpy.p0.p0.i64(ptr %t780, ptr %a.data.489, i64 %t611, i1 false)
  %t781 = add i64 %t779, %t611  ; past operand 4
  %t782 = getelementptr i8, ptr %a.data.775, i64 %t781
  call void @llvm.memcpy.p0.p0.i64(ptr %t782, ptr %a.data.495, i64 %t618, i1 false)
  %t783 = add i64 %t781, %t618  ; past operand 5
  %t784 = getelementptr i8, ptr %a.data.775, i64 %t783
  call void @llvm.memcpy.p0.p0.i64(ptr %t784, ptr %a.data.501, i64 %t625, i1 false)
  %t785 = add i64 %t783, %t625  ; past operand 6
  %t786 = getelementptr i8, ptr %a.data.775, i64 %t785
  call void @llvm.memcpy.p0.p0.i64(ptr %t786, ptr %a.data.507, i64 %t632, i1 false)
  %t787 = add i64 %t785, %t632  ; past operand 7
  %t788 = getelementptr i8, ptr %a.data.775, i64 %t787
  call void @llvm.memcpy.p0.p0.i64(ptr %t788, ptr %a.data.513, i64 %t639, i1 false)
  %t789 = add i64 %t787, %t639  ; past operand 8
  %t790 = getelementptr i8, ptr %a.data.775, i64 %t789
  call void @llvm.memcpy.p0.p0.i64(ptr %t790, ptr %a.data.519, i64 %t646, i1 false)
  %t791 = add i64 %t789, %t646  ; past operand 9
  %t792 = getelementptr i8, ptr %a.data.775, i64 %t791
  call void @llvm.memcpy.p0.p0.i64(ptr %t792, ptr %a.data.525, i64 %t653, i1 false)
  %t793 = add i64 %t791, %t653  ; past operand 10
  %t794 = getelementptr i8, ptr %a.data.775, i64 %t793
  call void @llvm.memcpy.p0.p0.i64(ptr %t794, ptr %a.data.531, i64 %t660, i1 false)
  %t795 = add i64 %t793, %t660  ; past operand 11
  %t796 = getelementptr i8, ptr %a.data.775, i64 %t795
  call void @llvm.memcpy.p0.p0.i64(ptr %t796, ptr %a.data.537, i64 %t667, i1 false)
  %t797 = add i64 %t795, %t667  ; past operand 12
  %t798 = getelementptr i8, ptr %a.data.775, i64 %t797
  call void @llvm.memcpy.p0.p0.i64(ptr %t798, ptr %a.data.543, i64 %t674, i1 false)
  %t799 = add i64 %t797, %t674  ; past operand 13
  %t800 = getelementptr i8, ptr %a.data.775, i64 %t799
  call void @llvm.memcpy.p0.p0.i64(ptr %t800, ptr %a.data.549, i64 %t681, i1 false)
  %t801 = add i64 %t799, %t681  ; past operand 14
  %t802 = getelementptr i8, ptr %a.data.775, i64 %t801
  call void @llvm.memcpy.p0.p0.i64(ptr %t802, ptr %a.data.555, i64 %t688, i1 false)
  %t803 = add i64 %t801, %t688  ; past operand 15
  %t804 = getelementptr i8, ptr %a.data.775, i64 %t803
  call void @llvm.memcpy.p0.p0.i64(ptr %t804, ptr %a.data.561, i64 %t695, i1 false)
  %t805 = add i64 %t803, %t695  ; past operand 16
  %t806 = getelementptr i8, ptr %a.data.775, i64 %t805
  call void @llvm.memcpy.p0.p0.i64(ptr %t806, ptr %a.data.567, i64 %t702, i1 false)
  %t807 = add i64 %t805, %t702  ; past operand 17
  %t808 = getelementptr i8, ptr %a.data.775, i64 %t807
  call void @llvm.memcpy.p0.p0.i64(ptr %t808, ptr %a.data.573, i64 %t709, i1 false)
  %t809 = add i64 %t807, %t709  ; past operand 18
  %t810 = getelementptr i8, ptr %a.data.775, i64 %t809
  call void @llvm.memcpy.p0.p0.i64(ptr %t810, ptr %a.data.579, i64 %t716, i1 false)
  %t811 = add i64 %t809, %t716  ; past operand 19
  %t812 = getelementptr i8, ptr %a.data.775, i64 %t811
  call void @llvm.memcpy.p0.p0.i64(ptr %t812, ptr %a.data.585, i64 %t723, i1 false)
  %t813 = trunc i64 %t767 to i32
  %a1.first.addr.814 = getelementptr inbounds i32, ptr %a.bounds.774, i32 0
  store i32 %t762, ptr %a1.first.addr.814
  %a1.last.addr.815 = getelementptr inbounds i32, ptr %a.bounds.774, i32 1
  store i32 %t813, ptr %a1.last.addr.815
  %fat.data.816 = insertvalue {ptr, ptr} undef, ptr %a.data.775, 0
  %fat.817 = insertvalue {ptr, ptr} %fat.data.816, ptr %a.bounds.774, 1
  %t818 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t818, label %L1602, label %L1601, !prof !1
L1601:
  br label %L1596  ; subprogram body not yet elaborated
L1602:
  %t819 = call i160 @sparrow__migrations__step_s3322750333(i32 %t400, {ptr, ptr} %fat.817)
  store i160 %t819, ptr %t820, align 8
  %t821 = getelementptr i8, ptr %t16, i64 20
  call void @llvm.memcpy.p0.p0.i64(ptr %t821, ptr %t820, i64 20, i1 false)
  %a1.first.addr.825 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.825
  %a1.last.addr.826 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr.826
  %fat.data.827 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.828 = insertvalue {ptr, ptr} %fat.data.827, ptr %a.bounds.slot, 1
  %a.data.829 = extractvalue {ptr, ptr} %fat.828, 0
  %a.bounds.830 = extractvalue {ptr, ptr} %fat.828, 1
  %a1.first.addr.831 = getelementptr inbounds i32, ptr %a.bounds.830, i32 0
  %a1.first.832 = load i32, ptr %a1.first.addr.831
  %a1.last.addr.833 = getelementptr inbounds i32, ptr %a.bounds.830, i32 1
  %a1.last.834 = load i32, ptr %a1.last.addr.833
  %t835 = sext i32 %a1.first.832 to i64
  %t836 = sext i32 %a1.last.834 to i64
  %t837 = sub i64 %t836, %t835
  %t838 = add i64 %t837, 1
  %t839 = icmp sgt i64 %t835, %t836
  %t840 = select i1 %t839, i64 0, i64 %t838
  %t841 = icmp slt i64 %t840, 0
  %t842 = select i1 %t841, i64 0, i64 %t840
  %t843 = mul i64 %t842, 20  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t15, ptr %a.data.829, i64 %t843, i1 false)
  %t844 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t844, label %L1604, label %L1603, !prof !1
L1603:
  br label %L1596  ; subprogram body not yet elaborated
L1604:
  ; apply Environment (function)
  %t845 = getelementptr [8 x i8], ptr @.str290, i64 0, i64 0
  %fat.data.846 = insertvalue {ptr, ptr} undef, ptr %t845, 0
  %fat.847 = insertvalue {ptr, ptr} %fat.data.846, ptr @.bnd291, 1
  %t848 = getelementptr [8 x i8], ptr @.str291, i64 0, i64 0
  %fat.data.849 = insertvalue {ptr, ptr} undef, ptr %t848, 0
  %fat.850 = insertvalue {ptr, ptr} %fat.data.849, ptr @.bnd292, 1
  %t851 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t851, label %L1606, label %L1605, !prof !1
L1605:
  br label %L1596  ; subprogram body not yet elaborated
L1606:
  %t852 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat.847, {ptr, ptr} %fat.850)
  %a.data.853 = extractvalue {ptr, ptr} %t852, 0
  %a.bounds.854 = extractvalue {ptr, ptr} %t852, 1
  %a1.first.addr.855 = getelementptr inbounds i32, ptr %a.bounds.854, i32 0
  %a1.first.856 = load i32, ptr %a1.first.addr.855
  %a1.last.addr.857 = getelementptr inbounds i32, ptr %a.bounds.854, i32 1
  %a1.last.858 = load i32, ptr %a1.last.addr.857
  %t859 = sext i32 %a1.first.856 to i64
  %t860 = sext i32 %a1.last.858 to i64
  %t861 = sub i64 %t860, %t859
  %t862 = add i64 %t861, 1
  %t863 = icmp sgt i64 %t859, %t860
  %t864 = select i1 %t863, i64 0, i64 %t862
  %t865 = mul i64 %t864, 1
  %a.block.bytes.866 = add i64 %t865, 8  ; bounds and elements together
  %a.bounds.867 = call ptr @malloc (i64 %a.block.bytes.866)
  %a.data.868 = getelementptr i8, ptr %a.bounds.867, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.867, ptr %a.bounds.854, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.868, ptr %a.data.853, i64 %t865, i1 false)
  %fat.data.869 = insertvalue {ptr, ptr} undef, ptr %a.data.868, 0
  %fat.870 = insertvalue {ptr, ptr} %fat.data.869, ptr %a.bounds.867, 1
  store {ptr, ptr} %fat.870, ptr @forum_pages__databases__path_s15005
  %t871 = load {ptr, ptr}, ptr @forum_pages__steps
  %a.data.872 = extractvalue {ptr, ptr} %t871, 0
  %a.bounds.873 = extractvalue {ptr, ptr} %t871, 1
  %a1.first.addr.874 = getelementptr inbounds i32, ptr %a.bounds.873, i32 0
  %a1.first.875 = load i32, ptr %a1.first.addr.874
  %a1.last.addr.876 = getelementptr inbounds i32, ptr %a.bounds.873, i32 1
  %a1.last.877 = load i32, ptr %a1.last.addr.876
  %t878 = sext i32 %a1.first.875 to i64
  %t879 = sext i32 %a1.last.877 to i64
  %t880 = sub i64 %t879, %t878
  %t881 = add i64 %t880, 1
  %t882 = icmp sgt i64 %t878, %t879
  %t883 = select i1 %t882, i64 0, i64 %t881
  %t884 = mul i64 %t883, 20
  %a.block.bytes.885 = add i64 %t884, 8  ; bounds and elements together
  %a.bounds.886 = call ptr @malloc (i64 %a.block.bytes.885)
  %a.data.887 = getelementptr i8, ptr %a.bounds.886, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.886, ptr %a.bounds.873, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.887, ptr %a.data.872, i64 %t884, i1 false)
  %fat.data.888 = insertvalue {ptr, ptr} undef, ptr %a.data.887, 0
  %fat.889 = insertvalue {ptr, ptr} %fat.data.888, ptr %a.bounds.886, 1
  store {ptr, ptr} %fat.889, ptr @forum_pages__databases__steps_s15008
  %t890 = getelementptr i8, ptr @forum_pages__databases__settings_s15006, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t890, ptr @sparrow__sqlite__default_options, i64 11, i1 false)
  %t893 = getelementptr [0 x i8], ptr @.str292, i64 0, i64 0
  %fat.data.894 = insertvalue {ptr, ptr} undef, ptr %t893, 0
  %fat.895 = insertvalue {ptr, ptr} %fat.data.894, ptr @.bnd293, 1
  %a.data.896 = extractvalue {ptr, ptr} %fat.895, 0
  %a.bounds.897 = extractvalue {ptr, ptr} %fat.895, 1
  %a1.first.addr.898 = getelementptr inbounds i32, ptr %a.bounds.897, i32 0
  %a1.first.899 = load i32, ptr %a1.first.addr.898
  %a1.last.addr.900 = getelementptr inbounds i32, ptr %a.bounds.897, i32 1
  %a1.last.901 = load i32, ptr %a1.last.addr.900
  %t902 = sext i32 %a1.first.899 to i64
  %t903 = sext i32 %a1.last.901 to i64
  %t904 = sub i64 %t903, %t902
  %t905 = add i64 %t904, 1
  %t906 = icmp sgt i64 %t902, %t903
  %t907 = select i1 %t906, i64 0, i64 %t905
  %t908 = mul i64 %t907, 1
  %a.block.bytes.909 = add i64 %t908, 8  ; bounds and elements together
  %a.bounds.910 = call ptr @malloc (i64 %a.block.bytes.909)
  %a.data.911 = getelementptr i8, ptr %a.bounds.910, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.910, ptr %a.bounds.897, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.911, ptr %a.data.896, i64 %t908, i1 false)
  %fat.data.912 = insertvalue {ptr, ptr} undef, ptr %a.data.911, 0
  %fat.913 = insertvalue {ptr, ptr} %fat.data.912, ptr %a.bounds.910, 1
  store {ptr, ptr} %fat.913, ptr @forum_pages__databases__schema_s15007
  call void @forum_pages__databases___elab()  ; nested package body
  %t914 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t914, label %L1608, label %L1607, !prof !1
L1607:
  br label %L1596  ; subprogram body not yet elaborated
L1608:
  store i1 true, ptr @forum_pages__open_connection_s2335419486.elab  ; Open_Connection body elaborated
  store i1 true, ptr @forum_pages__close_connection_s2335419486.elab  ; Close_Connection body elaborated
  ; elaborate Visitors
  %t916 = getelementptr i8, ptr @forum_pages__visitors, i64 0
  %t917 = call ptr @forum_pages__visitor_store_s4046849558()
  call void @llvm.memmove.p0.p0.i64(ptr %t916, ptr %t917, i64 95, i1 false)
  ; elaborate Watchers
  %t919 = getelementptr i8, ptr @forum_pages__watchers, i64 0
  %t923 = icmp sge i32 1024, 1
  %t924 = icmp sle i32 1024, 2147483647
  %t925 = and i1 %t923, %t924
  br i1 %t925, label %L1610, label %L1609, !prof !1
L1609:
  br label %L1589  ; bound check
L1610:
  %t926 = getelementptr i8, ptr %t919, i64 0  ; field
  store i32 1024, ptr %t926  ; .Capacity
  %t930 = icmp sge i32 1024, 1
  %t931 = icmp sle i32 1024, 2147483647
  %t932 = and i1 %t930, %t931
  br i1 %t932, label %L1612, label %L1611, !prof !1
L1611:
  br label %L1589  ; bound check
L1612:
  %t936 = icmp sge i32 1, 1
  %t937 = icmp sle i32 1, 2147483647
  %t938 = and i1 %t936, %t937
  br i1 %t938, label %L1614, label %L1613, !prof !1
L1613:
  br label %L1589  ; bound check
L1614:
  %t939 = getelementptr i8, ptr %t919, i64 0  ; field
  %t940 = load i32, ptr %t939  ; .Capacity
  store i32 %t940, ptr %t941
  %t942 = getelementptr i8, ptr %t919, i64 0  ; Capacity disc bind
  %t943 = getelementptr i8, ptr %t919, i64 8  ; List
  call void @__ada_prot_init(ptr %t943, ptr null, ptr null)
  %t944 = load i32, ptr %t941
  %t947 = icmp sge i32 %t944, 1
  %t948 = icmp sle i32 %t944, 2147483647
  %t949 = and i1 %t947, %t948
  br i1 %t949, label %L1616, label %L1615, !prof !1
L1615:
  br label %L1589  ; bound check
L1616:
  %t950 = getelementptr i8, ptr %t943, i64 48  ; field
  store i32 %t944, ptr %t950  ; .Capacity
  %t952 = load i32, ptr %t941
  %t953 = icmp sgt i32 1, %t952
  br i1 %t953, label %L1617, label %L1618
L1618:
  %t956 = icmp sge i32 1, 1
  %t957 = icmp sle i32 1, 2147483647
  %t958 = and i1 %t956, %t957
  br i1 %t958, label %L1620, label %L1619, !prof !1
L1619:
  br label %L1589  ; bound check
L1620:
  %t961 = icmp sge i32 %t952, 1
  %t962 = icmp sle i32 %t952, 2147483647
  %t963 = and i1 %t961, %t962
  br i1 %t963, label %L1622, label %L1621, !prof !1
L1621:
  br label %L1589  ; bound check
L1622:
  br label %L1617
L1617:
  %t964 = getelementptr i8, ptr %t943, i64 48  ; field
  %t965 = load i32, ptr %t964  ; .Capacity
  store i32 %t965, ptr %t966
  %t967 = getelementptr i8, ptr %t943, i64 48  ; Capacity disc bind
  %t968 = add i32 0, 0
  %t971 = icmp sge i32 %t968, 0
  %t972 = icmp sle i32 %t968, 2147483647
  %t973 = and i1 %t971, %t972
  br i1 %t973, label %L1624, label %L1623, !prof !1
L1623:
  br label %L1589  ; bound check
L1624:
  %t974 = getelementptr i8, ptr %t943, i64 48
  %t975 = load i32, ptr %t974  ; instance discriminant
  %t976 = sext i32 %t975 to i64
  %t979 = add i64 48, 4
  %t982 = sext i64 1 to i128
  %t983 = sext i64 %t976 to i128
  %t984 = sub i128 %t983, %t982
  %t985 = add i128 %t984, 1
  %t986 = icmp sgt i128 %t982, %t983
  %t987 = select i1 %t986, i128 0, i128 %t985
  %t988 = trunc i128 %t987 to i64
  %t989 = mul i64 1, %t988
  %t990 = mul i64 %t989, 16  ; * element size
  %t991 = add i64 %t979, %t990
  %t992 = getelementptr i8, ptr %t943, i64 %t991  ; Total rt default
  store i32 %t968, ptr %t992
  %t994 = getelementptr i8, ptr %t943, i64 48  ; field
  %t995 = load i32, ptr %t994  ; .Capacity
  %t996 = icmp sgt i32 1, %t995
  br i1 %t996, label %L1625, label %L1626
L1626:
  %t999 = icmp sge i32 1, 1
  %t1000 = icmp sle i32 1, 2147483647
  %t1001 = and i1 %t999, %t1000
  br i1 %t1001, label %L1628, label %L1627, !prof !1
L1627:
  br label %L1589  ; bound check
L1628:
  %t1004 = icmp sge i32 %t995, 1
  %t1005 = icmp sle i32 %t995, 2147483647
  %t1006 = and i1 %t1004, %t1005
  br i1 %t1006, label %L1630, label %L1629, !prof !1
L1629:
  br label %L1589  ; bound check
L1630:
  br label %L1625
L1625:
  %t1007 = getelementptr i8, ptr %t943, i64 48
  %t1008 = load i32, ptr %t1007  ; instance discriminant
  %t1009 = sext i32 %t1008 to i64
  %t1012 = sext i64 1 to i128
  %t1013 = sext i64 %t1009 to i128
  %t1014 = sub i128 %t1013, %t1012
  %t1015 = add i128 %t1014, 1
  %t1016 = icmp sgt i128 %t1012, %t1013
  %t1017 = select i1 %t1016, i128 0, i128 %t1015
  %t1018 = trunc i128 %t1017 to i64
  %t1019 = mul i64 1, %t1018
  %t1020 = getelementptr i8, ptr %t943, i64 52  ; Items
  %t1023 = icmp uge i64 0, %t1019
  br i1 %t1023, label %L1634, label %L1631, !prof !5  ; -> loop.exit / loop.init
L1631:
  store i64 0, ptr %t1021
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1632
L1632:
  %t1025 = load i64, ptr %t1021
  %t1026 = mul i64 %t1025, 16
  %t1027 = getelementptr i8, ptr %t1020, i64 %t1026
  %t1028 = add i32 0, 0
  %t1031 = icmp sge i32 %t1028, 0
  %t1032 = icmp sle i32 %t1028, 2147483647
  %t1033 = and i1 %t1031, %t1032
  br i1 %t1033, label %L1636, label %L1635, !prof !1
L1635:
  br label %L1589  ; bound check
L1636:
  %t1034 = getelementptr i8, ptr %t1027, i64 0  ; Reactor default
  store i32 %t1028, ptr %t1034
  %t1035 = add i32 0, 0
  %t1038 = icmp sge i32 %t1035, 0
  %t1039 = icmp sle i32 %t1035, 2147483647
  %t1040 = and i1 %t1038, %t1039
  br i1 %t1040, label %L1638, label %L1637, !prof !1
L1637:
  br label %L1589  ; bound check
L1638:
  %t1041 = getelementptr i8, ptr %t1027, i64 4  ; Slot default
  store i32 %t1035, ptr %t1041
  %t1042 = add i32 0, 0
  %t1045 = icmp sge i32 %t1042, 0
  %t1046 = icmp sle i32 %t1042, 2147483647
  %t1047 = and i1 %t1045, %t1046
  br i1 %t1047, label %L1640, label %L1639, !prof !1
L1639:
  br label %L1589  ; bound check
L1640:
  %t1048 = getelementptr i8, ptr %t1027, i64 8  ; Generation default
  store i32 %t1042, ptr %t1048
  %t1049 = add i32 0, 0
  %t1052 = icmp sge i32 %t1049, 0
  %t1053 = icmp sle i32 %t1049, 2147483647
  %t1054 = and i1 %t1052, %t1053
  br i1 %t1054, label %L1642, label %L1641, !prof !1
L1641:
  br label %L1589  ; bound check
L1642:
  %t1055 = getelementptr i8, ptr %t1027, i64 12  ; Stream default
  store i32 %t1049, ptr %t1055
  br label %L1633
L1633:
  %t1056 = add nuw i64 %t1025, 1
  store i64 %t1056, ptr %t1021
  %t1057 = icmp ult i64 %t1056, %t1019
  br i1 %t1057, label %L1632, label %L1634
L1634:
  %t1058 = getelementptr i8, ptr %t919, i64 0  ; field
  %t1059 = load i32, ptr %t1058  ; .Capacity
  store i1 true, ptr @forum_pages__load_views_s2428157781.elab  ; Load_Views body elaborated
  store i1 true, ptr @forum_pages__style_folder_s3376723893.elab  ; Style_Folder body elaborated
  ; elaborate Style_Sheet
  %t1060 = getelementptr [7 x i8], ptr @.str293, i64 0, i64 0
  %fat.data.1061 = insertvalue {ptr, ptr} undef, ptr %t1060, 0
  %fat.1062 = insertvalue {ptr, ptr} %fat.data.1061, ptr @.bnd294, 1
  ; apply Simple_Name (function)
  %t1063 = load i1, ptr @forum_pages__style_folder_s3376723893.elab  ; access-before-elaboration flag of Style_Folder
  br i1 %t1063, label %L1644, label %L1643, !prof !1
L1643:
  br label %L1596  ; subprogram body not yet elaborated
L1644:
  %t1064 = call {ptr, ptr} @forum_pages__style_folder_s3376723893()
  %t1065 = call {ptr, ptr} @forum_pages__simple_name_s2511072277({ptr, ptr} %t1064)
  %t1066 = getelementptr [4 x i8], ptr @.str294, i64 0, i64 0
  %fat.data.1067 = insertvalue {ptr, ptr} undef, ptr %t1066, 0
  %fat.1068 = insertvalue {ptr, ptr} %fat.data.1067, ptr @.bnd295, 1
  %a.bounds.1069 = extractvalue {ptr, ptr} %fat.1062, 1
  %a1.first.addr.1070 = getelementptr inbounds i32, ptr %a.bounds.1069, i32 0
  %a1.first.1071 = load i32, ptr %a1.first.addr.1070
  %a1.last.addr.1072 = getelementptr inbounds i32, ptr %a.bounds.1069, i32 1
  %a1.last.1073 = load i32, ptr %a1.last.addr.1072
  %a.data.1074 = extractvalue {ptr, ptr} %fat.1062, 0
  %a.bounds.1075 = extractvalue {ptr, ptr} %t1065, 1
  %a1.first.addr.1076 = getelementptr inbounds i32, ptr %a.bounds.1075, i32 0
  %a1.first.1077 = load i32, ptr %a1.first.addr.1076
  %a1.last.addr.1078 = getelementptr inbounds i32, ptr %a.bounds.1075, i32 1
  %a1.last.1079 = load i32, ptr %a1.last.addr.1078
  %a.data.1080 = extractvalue {ptr, ptr} %t1065, 0
  %a.bounds.1081 = extractvalue {ptr, ptr} %fat.1068, 1
  %a1.first.addr.1082 = getelementptr inbounds i32, ptr %a.bounds.1081, i32 0
  %a1.first.1083 = load i32, ptr %a1.first.addr.1082
  %a1.last.addr.1084 = getelementptr inbounds i32, ptr %a.bounds.1081, i32 1
  %a1.last.1085 = load i32, ptr %a1.last.addr.1084
  %a.data.1086 = extractvalue {ptr, ptr} %fat.1068, 0
  %t1087 = sext i32 %a1.first.1071 to i64
  %t1088 = sext i32 %a1.last.1073 to i64
  %t1089 = sub i64 %t1088, %t1087
  %t1090 = add i64 %t1089, 1
  %t1091 = icmp sgt i64 %t1087, %t1088
  %t1092 = select i1 %t1091, i64 0, i64 %t1090
  %t1093 = sext i32 %a1.first.1077 to i64
  %t1094 = sext i32 %a1.last.1079 to i64
  %t1095 = sub i64 %t1094, %t1093
  %t1096 = add i64 %t1095, 1
  %t1097 = icmp sgt i64 %t1093, %t1094
  %t1098 = select i1 %t1097, i64 0, i64 %t1096
  %t1099 = add i64 %t1092, %t1098
  %t1100 = sext i32 %a1.first.1083 to i64
  %t1101 = sext i32 %a1.last.1085 to i64
  %t1102 = sub i64 %t1101, %t1100
  %t1103 = add i64 %t1102, 1
  %t1104 = icmp sgt i64 %t1100, %t1101
  %t1105 = select i1 %t1104, i64 0, i64 %t1103
  %t1106 = add i64 %t1099, %t1105
  %t1107 = icmp eq i64 %t1092, 0
  %t1108 = select i1 %t1107, i32 %a1.first.1077, i32 %a1.first.1071  ; result low (null-left → right's low)
  %t1109 = icmp eq i64 %t1099, 0
  %t1110 = select i1 %t1109, i32 %a1.first.1083, i32 %t1108  ; result low (null-left → right's low)
  %t1111 = sext i32 %t1110 to i64
  %t1112 = add i64 %t1111, %t1106
  %t1113 = sub i64 %t1112, 1  ; low + total_len - 1
  %t1114 = sext i32 %a1.last.1085 to i64
  %t1115 = select i1 %t1109, i64 %t1114, i64 %t1113  ; result high (null-left → right's high)
  %t1116 = icmp ne i64 %t1106, 0
  %t1118 = sext i32 2147483647 to i64
  %t1119 = icmp sgt i64 %t1115, %t1118
  %t1120 = and i1 %t1119, %t1116  ; upper-bound check (non-null result)
  br i1 %t1120, label %L1645, label %L1646, !prof !0
L1645:
  br label %L1589  ; catenation result upper bound exceeds index subtype
L1646:
  %a.block.bytes.1121 = add i64 %t1106, 8  ; bounds and elements together
  %a.bounds.1122 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1121)
  %a.data.1123 = getelementptr i8, ptr %a.bounds.1122, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1123, ptr %a.data.1074, i64 %t1092, i1 false)
  %t1124 = getelementptr i8, ptr %a.data.1123, i64 %t1092
  call void @llvm.memcpy.p0.p0.i64(ptr %t1124, ptr %a.data.1080, i64 %t1098, i1 false)
  %t1125 = add i64 %t1092, %t1098  ; past operand 2
  %t1126 = getelementptr i8, ptr %a.data.1123, i64 %t1125
  call void @llvm.memcpy.p0.p0.i64(ptr %t1126, ptr %a.data.1086, i64 %t1105, i1 false)
  %t1127 = trunc i64 %t1115 to i32
  %a1.first.addr.1128 = getelementptr inbounds i32, ptr %a.bounds.1122, i32 0
  store i32 %t1110, ptr %a1.first.addr.1128
  %a1.last.addr.1129 = getelementptr inbounds i32, ptr %a.bounds.1122, i32 1
  store i32 %t1127, ptr %a1.last.addr.1129
  %fat.data.1130 = insertvalue {ptr, ptr} undef, ptr %a.data.1123, 0
  %fat.1131 = insertvalue {ptr, ptr} %fat.data.1130, ptr %a.bounds.1122, 1
  %a.bounds.1132 = extractvalue {ptr, ptr} %fat.1131, 1
  %a1.first.addr.1133 = getelementptr inbounds i32, ptr %a.bounds.1132, i32 0
  %a1.first.1134 = load i32, ptr %a1.first.addr.1133
  %a1.last.addr.1135 = getelementptr inbounds i32, ptr %a.bounds.1132, i32 1
  %a1.last.1136 = load i32, ptr %a1.last.addr.1135
  %a1.first.addr.1137 = getelementptr inbounds i32, ptr %a.bounds.1132, i32 0
  %a1.first.1138 = load i32, ptr %a1.first.addr.1137
  %a1.last.addr.1139 = getelementptr inbounds i32, ptr %a.bounds.1132, i32 1
  %a1.last.1140 = load i32, ptr %a1.last.addr.1139
  %t1141 = sext i32 %a1.first.1138 to i64
  %t1142 = sext i32 %a1.last.1140 to i64
  %t1143 = sub i64 %t1142, %t1141
  %t1144 = add i64 %t1143, 1
  %t1145 = icmp sgt i64 %t1141, %t1142
  %t1146 = select i1 %t1145, i64 0, i64 %t1144
  %t1147 = call ptr @__ada_allocate (i64 %t1146)
  %a.data.1148 = extractvalue {ptr, ptr} %fat.1131, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t1147, ptr %a.data.1148, i64 %t1146, i1 false)
  %t1149 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.1150 = getelementptr inbounds i32, ptr %t1149, i32 0
  store i32 %a1.first.1134, ptr %a1.first.addr.1150
  %a1.last.addr.1151 = getelementptr inbounds i32, ptr %t1149, i32 1
  store i32 %a1.last.1136, ptr %a1.last.addr.1151
  %fat.data.1152 = insertvalue {ptr, ptr} undef, ptr %t1147, 0
  %fat.1153 = insertvalue {ptr, ptr} %fat.data.1152, ptr %t1149, 1
  store {ptr, ptr} %fat.1153, ptr @forum_pages__style_sheet
  store i1 true, ptr @forum_pages__home_s2983952399.elab  ; Home body elaborated
  store i1 true, ptr @forum_pages__show_board_s2983952399.elab  ; Show_Board body elaborated
  store i1 true, ptr @forum_pages__show_thread_s2983952399.elab  ; Show_Thread body elaborated
  store i1 true, ptr @forum_pages__members_s2983952399.elab  ; Members body elaborated
  store i1 true, ptr @forum_pages__events_s2983952399.elab  ; Events body elaborated
  store i1 true, ptr @forum_pages__new_thread_s2983952399.elab  ; New_Thread body elaborated
  store i1 true, ptr @forum_pages__reply_s2983952399.elab  ; Reply body elaborated
  store i1 true, ptr @forum_pages__register_form_s2983952399.elab  ; Register_Form body elaborated
  store i1 true, ptr @forum_pages__login_form_s2983952399.elab  ; Login_Form body elaborated
  store i1 true, ptr @forum_pages__register_s2983952399.elab  ; Register body elaborated
  ; elaborate Decoy_Hash
  ; apply New_Hash (function)
  %t1154 = getelementptr [21 x i8], ptr @.str295, i64 0, i64 0
  %fat.data.1155 = insertvalue {ptr, ptr} undef, ptr %t1154, 0
  %fat.1156 = insertvalue {ptr, ptr} %fat.data.1155, ptr @.bnd296, 1
  %t1157 = call {ptr, ptr} @forum_pages__new_hash_s2511072277({ptr, ptr} %fat.1156)
  %a.bounds.1158 = extractvalue {ptr, ptr} %t1157, 1
  %a1.first.addr.1159 = getelementptr inbounds i32, ptr %a.bounds.1158, i32 0
  %a1.first.1160 = load i32, ptr %a1.first.addr.1159
  %a1.last.addr.1161 = getelementptr inbounds i32, ptr %a.bounds.1158, i32 1
  %a1.last.1162 = load i32, ptr %a1.last.addr.1161
  %a1.first.addr.1163 = getelementptr inbounds i32, ptr %a.bounds.1158, i32 0
  %a1.first.1164 = load i32, ptr %a1.first.addr.1163
  %a1.last.addr.1165 = getelementptr inbounds i32, ptr %a.bounds.1158, i32 1
  %a1.last.1166 = load i32, ptr %a1.last.addr.1165
  %t1167 = sext i32 %a1.first.1164 to i64
  %t1168 = sext i32 %a1.last.1166 to i64
  %t1169 = sub i64 %t1168, %t1167
  %t1170 = add i64 %t1169, 1
  %t1171 = icmp sgt i64 %t1167, %t1168
  %t1172 = select i1 %t1171, i64 0, i64 %t1170
  %t1173 = call ptr @__ada_allocate (i64 %t1172)
  %a.data.1174 = extractvalue {ptr, ptr} %t1157, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t1173, ptr %a.data.1174, i64 %t1172, i1 false)
  %t1175 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.1176 = getelementptr inbounds i32, ptr %t1175, i32 0
  store i32 %a1.first.1160, ptr %a1.first.addr.1176
  %a1.last.addr.1177 = getelementptr inbounds i32, ptr %t1175, i32 1
  store i32 %a1.last.1162, ptr %a1.last.addr.1177
  %fat.data.1178 = insertvalue {ptr, ptr} undef, ptr %t1173, 0
  %fat.1179 = insertvalue {ptr, ptr} %fat.data.1178, ptr %t1175, 1
  store {ptr, ptr} %fat.1179, ptr @forum_pages__decoy_hash
  store i1 true, ptr @forum_pages__login_s2983952399.elab  ; Login body elaborated
  store i1 true, ptr @forum_pages__logout_s2983952399.elab  ; Logout body elaborated
  store i1 true, ptr @forum_pages.elab  ; Forum_Pages body elaborated
  ret void
}


; String constants
@forum_pages.elab = linkonce_odr global i1 false
@forum_pages__load_views_s2428157781.elab = linkonce_odr global i1 false
@forum_pages__style_folder_s3376723893.elab = linkonce_odr global i1 false
@forum_pages__open_connection_s2335419486.elab = linkonce_odr global i1 false
@forum_pages__close_connection_s2335419486.elab = linkonce_odr global i1 false
@forum_pages__home_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__show_board_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__show_thread_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__members_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__new_thread_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__reply_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__register_form_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__register_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__login_form_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__login_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__logout_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__events_s2983952399.elab = linkonce_odr global i1 false
@forum_pages__databases__open_s2335419486.elab = linkonce_odr global i1 false
@forum_pages__databases__close_s2335419486.elab = linkonce_odr global i1 false
@forum_pages__databases__connection_s2227743858.elab = linkonce_odr global i1 false
@forum_pages__databases.elab = linkonce_odr global i1 false
@__prot.forum_pages__databases__gate.entries = internal constant [1 x { ptr, ptr }] [{ ptr, ptr } { ptr @forum_pages__databases__gate__seize_s15016.bar, ptr @forum_pages__databases__gate__seize_s15016.ent }]
@forum_pages__databases__gate__release_s3825267641.elab = linkonce_odr global i1 false
@forum_pages__worker_database_s3200528529.elab = linkonce_odr global i1 false
@forum_pages__session_secret_s3376723893.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [14 x i8] c"SESSION_SECRET", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [66 x i8] c"no SESSION_SECRET: everyone is logged out when the server restarts", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 66]  ; static bounds for 1 dims
@forum_pages__visitor_store_s4046849558.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [10 x i8] c"VALKEY_URL", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [6 x i8] c"forum:", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [13 x i8] c"forum_session", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [13 x i8] c"forum_session", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [23 x i8] c"SESSION_SECRET_PREVIOUS", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [9 x i8] c".mustache", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [13 x i8] c"templates in ", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [16 x i8] c" did not compile", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [11 x i8] c"FORUM_STYLE", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [20 x i8] c"forum/styles/classic", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 20]  ; static bounds for 1 dims
@forum_pages__simple_name_s2511072277.elab = linkonce_odr global i1 false
@forum_pages__rank_of_s2511072277.elab = linkonce_odr global i1 false
@.str18 = private unnamed_addr constant [10 x i8] c"CASE WHEN ", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [28 x i8] c" < 5 THEN 'New member' WHEN ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [25 x i8] c" < 25 THEN 'Member' WHEN ", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [40 x i8] c" < 100 THEN 'Regular' ELSE 'Veteran' END", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@forum_pages__page_holding_s2511072277.elab = linkonce_odr global i1 false
@.str22 = private unnamed_addr constant [2 x i8] c"((", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [9 x i8] c") - 1) / ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [4 x i8] c" + 1", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@forum_pages__logged_in_s3407082506.elab = linkonce_odr global i1 false
@.str25 = private unnamed_addr constant [7 x i8] c"user_id", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@forum_pages__user_id_s4071087634.elab = linkonce_odr global i1 false
@.str26 = private unnamed_addr constant [7 x i8] c"user_id", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@forum_pages__trimmed_s2479921647.elab = linkonce_odr global i1 false
@forum_pages__query_number_s3669640394.elab = linkonce_odr global i1 false
@forum_pages__count_of_s2359119987.elab = linkonce_odr global i1 false
@forum_pages__paged_s2168400018.elab = linkonce_odr global i1 false
@.str28 = private unnamed_addr constant [4 x i8] c"page", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [4 x i8] c"page", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [5 x i8] c"paged", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [5 x i8] c"pages", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [6 x i8] c"number", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [7 x i8] c"current", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@forum_pages__render_page_s3206373324.elab = linkonce_odr global i1 false
@.str34 = private unnamed_addr constant [11 x i8] c"style_sheet", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [9 x i8] c"logged_in", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [9 x i8] c"user_name", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [9 x i8] c"user_name", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [10 x i8] c"csrf_token", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [5 x i8] c"flash", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [5 x i8] c"flash", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [5 x i8] c"flash", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [5 x i8] c"flash", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [12 x i8] c"no template ", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@forum_pages__redirect_with_s3030765679.elab = linkonce_odr global i1 false
@.str46 = private unnamed_addr constant [5 x i8] c"flash", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@forum_pages__form_is_ours_s4213283068.elab = linkonce_odr global i1 false
@.str47 = private unnamed_addr constant [62 x i8] c"This form has expired. Go back, reload the page and try again.", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 62]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [49 x i8] c"SELECT id, name FROM categories ORDER BY position", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 49]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [64 x i8] c"SELECT b.id AS id, b.name AS name, b.description AS description,", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [67 x i8] c"       (SELECT count(*) FROM threads WHERE board = b.id) AS topics,", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 67]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [70 x i8] c"       (SELECT count(*) FROM posts p JOIN threads t ON t.id = p.thread", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 70]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [40 x i8] c"         WHERE t.board = b.id) AS posts,", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [74 x i8] c"       strftime('%Y-%m-%d %H:%M', last.written, 'unixepoch') AS last_time,", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 74]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [81 x i8] c"       who.name AS last_author, last.thread AS last_thread, last.id AS last_post,", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 81]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [15 x i8] c"       (SELECT ", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [8 x i8] c"count(*)", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [52 x i8] c" FROM posts WHERE thread = last.thread) AS last_page", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [15 x i8] c"  FROM boards b", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [35 x i8] c"  LEFT JOIN posts last ON last.id =", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [93 x i8] c"       (SELECT max(p.id) FROM posts p JOIN threads t ON t.id = p.thread WHERE t.board = b.id)", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 93]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [45 x i8] c"  LEFT JOIN users who ON who.id = last.author", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [42 x i8] c" WHERE b.category = ?1 ORDER BY b.position", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 42]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [10 x i8] c"categories", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str64 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str66 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str67 = private unnamed_addr constant [6 x i8] c"boards", align 2
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [87 x i8] c"SELECT (SELECT count(*) FROM posts) AS posts, (SELECT count(*) FROM threads) AS topics,", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 87]  ; static bounds for 1 dims
@.str69 = private unnamed_addr constant [47 x i8] c"       (SELECT count(*) FROM users) AS members,", align 2
@.bnd69 = private unnamed_addr constant [2 x i32] [i32 1, i32 47]  ; static bounds for 1 dims
@.str70 = private unnamed_addr constant [66 x i8] c"       (SELECT name FROM users ORDER BY id DESC LIMIT 1) AS newest", align 2
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 66]  ; static bounds for 1 dims
@.str71 = private unnamed_addr constant [6 x i8] c"totals", align 2
@.bnd71 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str72 = private unnamed_addr constant [5 x i8] c"index", align 2
@.bnd72 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str73 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd73 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str74 = private unnamed_addr constant [50 x i8] c"SELECT name, description FROM boards WHERE id = ?1", align 2
@.bnd74 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str75 = private unnamed_addr constant [23 x i8] c"There is no such forum.", align 2
@.bnd75 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str76 = private unnamed_addr constant [8 x i8] c"board_id", align 2
@.bnd76 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str77 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd77 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str78 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd78 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str79 = private unnamed_addr constant [11 x i8] c"description", align 2
@.bnd79 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str80 = private unnamed_addr constant [11 x i8] c"description", align 2
@.bnd80 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str81 = private unnamed_addr constant [45 x i8] c"SELECT count(*) FROM threads WHERE board = ?1", align 2
@.bnd81 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.str82 = private unnamed_addr constant [78 x i8] c"SELECT t.id AS id, t.title AS title, starter.name AS author, t.views AS views,", align 2
@.bnd82 = private unnamed_addr constant [2 x i32] [i32 1, i32 78]  ; static bounds for 1 dims
@.str83 = private unnamed_addr constant [71 x i8] c"       (SELECT count(*) - 1 FROM posts WHERE thread = t.id) AS replies,", align 2
@.bnd83 = private unnamed_addr constant [2 x i32] [i32 1, i32 71]  ; static bounds for 1 dims
@.str84 = private unnamed_addr constant [74 x i8] c"       strftime('%Y-%m-%d %H:%M', last.written, 'unixepoch') AS last_time,", align 2
@.bnd84 = private unnamed_addr constant [2 x i32] [i32 1, i32 74]  ; static bounds for 1 dims
@.str85 = private unnamed_addr constant [53 x i8] c"       who.name AS last_author, last.id AS last_post,", align 2
@.bnd85 = private unnamed_addr constant [2 x i32] [i32 1, i32 53]  ; static bounds for 1 dims
@.str86 = private unnamed_addr constant [15 x i8] c"       (SELECT ", align 2
@.bnd86 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str87 = private unnamed_addr constant [8 x i8] c"count(*)", align 2
@.bnd87 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str88 = private unnamed_addr constant [45 x i8] c" FROM posts WHERE thread = t.id) AS last_page", align 2
@.bnd88 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.str89 = private unnamed_addr constant [16 x i8] c"  FROM threads t", align 2
@.bnd89 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str90 = private unnamed_addr constant [45 x i8] c"  JOIN users starter ON starter.id = t.author", align 2
@.bnd90 = private unnamed_addr constant [2 x i32] [i32 1, i32 45]  ; static bounds for 1 dims
@.str91 = private unnamed_addr constant [78 x i8] c"  JOIN posts last ON last.id = (SELECT max(id) FROM posts WHERE thread = t.id)", align 2
@.bnd91 = private unnamed_addr constant [2 x i32] [i32 1, i32 78]  ; static bounds for 1 dims
@.str92 = private unnamed_addr constant [40 x i8] c"  JOIN users who ON who.id = last.author", align 2
@.bnd92 = private unnamed_addr constant [2 x i32] [i32 1, i32 40]  ; static bounds for 1 dims
@.str93 = private unnamed_addr constant [75 x i8] c" WHERE t.board = ?1 ORDER BY t.last_post DESC, t.id DESC LIMIT ?2 OFFSET ?3", align 2
@.bnd93 = private unnamed_addr constant [2 x i32] [i32 1, i32 75]  ; static bounds for 1 dims
@.str94 = private unnamed_addr constant [6 x i8] c"topics", align 2
@.bnd94 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str95 = private unnamed_addr constant [5 x i8] c"board", align 2
@.bnd95 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@forum_pages__thread_page_s2270447715.elab = linkonce_odr global i1 false
@.str96 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd96 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str97 = private unnamed_addr constant [63 x i8] c"SELECT t.title AS title, b.id AS board_id, b.name AS board_name", align 2
@.bnd97 = private unnamed_addr constant [2 x i32] [i32 1, i32 63]  ; static bounds for 1 dims
@.str98 = private unnamed_addr constant [64 x i8] c"  FROM threads t JOIN boards b ON b.id = t.board WHERE t.id = ?1", align 2
@.bnd98 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@.str99 = private unnamed_addr constant [23 x i8] c"There is no such topic.", align 2
@.bnd99 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str100 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd100 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str101 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd101 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str102 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd102 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str103 = private unnamed_addr constant [8 x i8] c"board_id", align 2
@.bnd103 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str104 = private unnamed_addr constant [8 x i8] c"board_id", align 2
@.bnd104 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str105 = private unnamed_addr constant [10 x i8] c"board_name", align 2
@.bnd105 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str106 = private unnamed_addr constant [10 x i8] c"board_name", align 2
@.bnd106 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str107 = private unnamed_addr constant [44 x i8] c"SELECT count(*) FROM posts WHERE thread = ?1", align 2
@.bnd107 = private unnamed_addr constant [2 x i32] [i32 1, i32 44]  ; static bounds for 1 dims
@.str108 = private unnamed_addr constant [57 x i8] c"SELECT p.id AS post_id, p.body AS body, u.name AS author,", align 2
@.bnd108 = private unnamed_addr constant [2 x i32] [i32 1, i32 57]  ; static bounds for 1 dims
@.str109 = private unnamed_addr constant [69 x i8] c"       strftime('%Y-%m-%d %H:%M', p.written, 'unixepoch') AS written,", align 2
@.bnd109 = private unnamed_addr constant [2 x i32] [i32 1, i32 69]  ; static bounds for 1 dims
@.str110 = private unnamed_addr constant [61 x i8] c"       strftime('%Y-%m-%d', u.joined, 'unixepoch') AS joined,", align 2
@.bnd110 = private unnamed_addr constant [2 x i32] [i32 1, i32 61]  ; static bounds for 1 dims
@.str111 = private unnamed_addr constant [72 x i8] c"       (SELECT count(*) FROM posts WHERE author = u.id) AS author_posts,", align 2
@.bnd111 = private unnamed_addr constant [2 x i32] [i32 1, i32 72]  ; static bounds for 1 dims
@.str112 = private unnamed_addr constant [7 x i8] c"       ", align 2
@.bnd112 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str113 = private unnamed_addr constant [48 x i8] c"(SELECT count(*) FROM posts WHERE author = u.id)", align 2
@.bnd113 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str114 = private unnamed_addr constant [8 x i8] c" AS rank", align 2
@.bnd114 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str115 = private unnamed_addr constant [46 x i8] c"  FROM posts p JOIN users u ON u.id = p.author", align 2
@.bnd115 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str116 = private unnamed_addr constant [53 x i8] c" WHERE p.thread = ?1 ORDER BY p.id LIMIT ?2 OFFSET ?3", align 2
@.bnd116 = private unnamed_addr constant [2 x i32] [i32 1, i32 53]  ; static bounds for 1 dims
@.str117 = private unnamed_addr constant [5 x i8] c"posts", align 2
@.bnd117 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str118 = private unnamed_addr constant [7 x i8] c"post_id", align 2
@.bnd118 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str119 = private unnamed_addr constant [7 x i8] c"post_id", align 2
@.bnd119 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str120 = private unnamed_addr constant [9 x i8] c"row_class", align 2
@.bnd120 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str121 = private unnamed_addr constant [4 x i8] c"row1", align 2
@.bnd121 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str122 = private unnamed_addr constant [4 x i8] c"row2", align 2
@.bnd122 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str123 = private unnamed_addr constant [7 x i8] c"subject", align 2
@.bnd123 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str124 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd124 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str125 = private unnamed_addr constant [4 x i8] c"Re: ", align 2
@.bnd125 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str126 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd126 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str127 = private unnamed_addr constant [9 x i8] c"body_html", align 2
@.bnd127 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str128 = private unnamed_addr constant [4 x i8] c"body", align 2
@.bnd128 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str129 = private unnamed_addr constant [6 x i8] c"author", align 2
@.bnd129 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str130 = private unnamed_addr constant [6 x i8] c"author", align 2
@.bnd130 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str131 = private unnamed_addr constant [7 x i8] c"written", align 2
@.bnd131 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str132 = private unnamed_addr constant [7 x i8] c"written", align 2
@.bnd132 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str133 = private unnamed_addr constant [6 x i8] c"joined", align 2
@.bnd133 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str134 = private unnamed_addr constant [6 x i8] c"joined", align 2
@.bnd134 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str135 = private unnamed_addr constant [4 x i8] c"rank", align 2
@.bnd135 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str136 = private unnamed_addr constant [4 x i8] c"rank", align 2
@.bnd136 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str137 = private unnamed_addr constant [12 x i8] c"author_posts", align 2
@.bnd137 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str138 = private unnamed_addr constant [12 x i8] c"author_posts", align 2
@.bnd138 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str139 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd139 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str140 = private unnamed_addr constant [5 x i8] c"draft", align 2
@.bnd140 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str141 = private unnamed_addr constant [5 x i8] c"quote", align 2
@.bnd141 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str142 = private unnamed_addr constant [84 x i8] c"SELECT u.name AS author, p.body AS body FROM posts p JOIN users u ON u.id = p.author", align 2
@.bnd142 = private unnamed_addr constant [2 x i32] [i32 1, i32 84]  ; static bounds for 1 dims
@.str143 = private unnamed_addr constant [34 x i8] c" WHERE p.id = ?1 AND p.thread = ?2", align 2
@.bnd143 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str144 = private unnamed_addr constant [5 x i8] c"quote", align 2
@.bnd144 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str145 = private unnamed_addr constant [5 x i8] c"draft", align 2
@.bnd145 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str146 = private unnamed_addr constant [8 x i8] c"[quote=\22", align 2
@.bnd146 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str147 = private unnamed_addr constant [6 x i8] c"author", align 2
@.bnd147 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str148 = private unnamed_addr constant [2 x i8] c"\22]", align 2
@.bnd148 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str149 = private unnamed_addr constant [4 x i8] c"body", align 2
@.bnd149 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str150 = private unnamed_addr constant [8 x i8] c"[/quote]", align 2
@.bnd150 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str151 = private unnamed_addr constant [6 x i8] c"thread", align 2
@.bnd151 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str152 = private unnamed_addr constant [50 x i8] c"UPDATE threads SET views = views + 1 WHERE id = ?1", align 2
@.bnd152 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str153 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd153 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str154 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd154 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str155 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd155 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str156 = private unnamed_addr constant [73 x i8] c"SELECT name, strftime('%Y-%m-%d', joined, 'unixepoch') AS joined, posts, ", align 2
@.bnd156 = private unnamed_addr constant [2 x i32] [i32 1, i32 73]  ; static bounds for 1 dims
@.str157 = private unnamed_addr constant [5 x i8] c"posts", align 2
@.bnd157 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str158 = private unnamed_addr constant [8 x i8] c" AS rank", align 2
@.bnd158 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str159 = private unnamed_addr constant [50 x i8] c"  FROM (SELECT u.name AS name, u.joined AS joined,", align 2
@.bnd159 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str160 = private unnamed_addr constant [86 x i8] c"               (SELECT count(*) FROM posts WHERE author = u.id) AS posts FROM users u)", align 2
@.bnd160 = private unnamed_addr constant [2 x i32] [i32 1, i32 86]  ; static bounds for 1 dims
@.str161 = private unnamed_addr constant [36 x i8] c" ORDER BY posts DESC, name LIMIT 500", align 2
@.bnd161 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str162 = private unnamed_addr constant [7 x i8] c"members", align 2
@.bnd162 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str163 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd163 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str164 = private unnamed_addr constant [7 x i8] c"Members", align 2
@.bnd164 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str165 = private unnamed_addr constant [7 x i8] c"members", align 2
@.bnd165 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str166 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd166 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str167 = private unnamed_addr constant [8 x i8] c"/boards/", align 2
@.bnd167 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str168 = private unnamed_addr constant [5 x i8] c"title", align 2
@.bnd168 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str169 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd169 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str170 = private unnamed_addr constant [4 x i8] c"body", align 2
@.bnd170 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str171 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd171 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str172 = private unnamed_addr constant [6 x i8] c"/login", align 2
@.bnd172 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str173 = private unnamed_addr constant [24 x i8] c"Log in to start a topic.", align 2
@.bnd173 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str174 = private unnamed_addr constant [41 x i8] c"SELECT count(*) FROM boards WHERE id = ?1", align 2
@.bnd174 = private unnamed_addr constant [2 x i32] [i32 1, i32 41]  ; static bounds for 1 dims
@.str175 = private unnamed_addr constant [23 x i8] c"There is no such forum.", align 2
@.bnd175 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str176 = private unnamed_addr constant [59 x i8] c"A topic needs a subject (up to 120 bytes) and a first post.", align 2
@.bnd176 = private unnamed_addr constant [2 x i32] [i32 1, i32 59]  ; static bounds for 1 dims
@.str177 = private unnamed_addr constant [62 x i8] c"INSERT INTO threads (title, author, board) VALUES (?1, ?2, ?3)", align 2
@.bnd177 = private unnamed_addr constant [2 x i32] [i32 1, i32 62]  ; static bounds for 1 dims
@.str178 = private unnamed_addr constant [60 x i8] c"INSERT INTO posts (thread, author, body) VALUES (?1, ?2, ?3)", align 2
@.bnd178 = private unnamed_addr constant [2 x i32] [i32 1, i32 60]  ; static bounds for 1 dims
@.str179 = private unnamed_addr constant [14 x i8] c"thread started", align 2
@.bnd179 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str180 = private unnamed_addr constant [6 x i8] c"thread", align 2
@.bnd180 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str181 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd181 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str182 = private unnamed_addr constant [6 x i8] c"thread", align 2
@.bnd182 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str183 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd183 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str184 = private unnamed_addr constant [9 x i8] c"/threads/", align 2
@.bnd184 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str185 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd185 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str186 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd186 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str187 = private unnamed_addr constant [4 x i8] c"body", align 2
@.bnd187 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str188 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd188 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str189 = private unnamed_addr constant [6 x i8] c"/login", align 2
@.bnd189 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str190 = private unnamed_addr constant [16 x i8] c"Log in to reply.", align 2
@.bnd190 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str191 = private unnamed_addr constant [29 x i8] c"A reply is 1 to 10,000 bytes.", align 2
@.bnd191 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str192 = private unnamed_addr constant [56 x i8] c"UPDATE threads SET last_post = unixepoch() WHERE id = ?1", align 2
@.bnd192 = private unnamed_addr constant [2 x i32] [i32 1, i32 56]  ; static bounds for 1 dims
@.str193 = private unnamed_addr constant [23 x i8] c"There is no such topic.", align 2
@.bnd193 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str194 = private unnamed_addr constant [60 x i8] c"INSERT INTO posts (thread, author, body) VALUES (?1, ?2, ?3)", align 2
@.bnd194 = private unnamed_addr constant [2 x i32] [i32 1, i32 60]  ; static bounds for 1 dims
@.str195 = private unnamed_addr constant [7 x i8] c"SELECT ", align 2
@.bnd195 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str196 = private unnamed_addr constant [8 x i8] c"count(*)", align 2
@.bnd196 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str197 = private unnamed_addr constant [29 x i8] c" FROM posts WHERE thread = ?1", align 2
@.bnd197 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str198 = private unnamed_addr constant [5 x i8] c"reply", align 2
@.bnd198 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str199 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd199 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str200 = private unnamed_addr constant [9 x i8] c"/threads/", align 2
@.bnd200 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str201 = private unnamed_addr constant [6 x i8] c"?page=", align 2
@.bnd201 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str202 = private unnamed_addr constant [6 x i8] c"#post-", align 2
@.bnd202 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str203 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd203 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@forum_pages__account_page_s3605371027.elab = linkonce_odr global i1 false
@.str204 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd204 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str205 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd205 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str206 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd206 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str207 = private unnamed_addr constant [5 x i8] c"error", align 2
@.bnd207 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str208 = private unnamed_addr constant [8 x i8] c"register", align 2
@.bnd208 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str209 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd209 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str210 = private unnamed_addr constant [5 x i8] c"login", align 2
@.bnd210 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str211 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd211 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@forum_pages__log_in_s3240286260.elab = linkonce_odr global i1 false
@.str212 = private unnamed_addr constant [7 x i8] c"user_id", align 2
@.bnd212 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str213 = private unnamed_addr constant [9 x i8] c"user_name", align 2
@.bnd213 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@forum_pages__valid_name_s3206959734.elab = linkonce_odr global i1 false
@forum_pages__new_hash_s2511072277.elab = linkonce_odr global i1 false
@.bnd214 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str214 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd215 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str215 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd216 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str216 = private unnamed_addr constant [8 x i8] c"password", align 2
@.bnd217 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str217 = private unnamed_addr constant [8 x i8] c"register", align 2
@.bnd218 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str218 = private unnamed_addr constant [57 x i8] c"A name is 3 to 24 letters, digits, dashes or underscores.", align 2
@.bnd219 = private unnamed_addr constant [2 x i32] [i32 1, i32 57]  ; static bounds for 1 dims
@.str219 = private unnamed_addr constant [8 x i8] c"register", align 2
@.bnd220 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str220 = private unnamed_addr constant [34 x i8] c"A password is 8 to 200 characters.", align 2
@.bnd221 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str221 = private unnamed_addr constant [50 x i8] c"INSERT INTO users (name, password) VALUES (?1, ?2)", align 2
@.bnd222 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str222 = private unnamed_addr constant [8 x i8] c"register", align 2
@.bnd223 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str223 = private unnamed_addr constant [19 x i8] c"That name is taken.", align 2
@.bnd224 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str224 = private unnamed_addr constant [15 x i8] c"user registered", align 2
@.bnd225 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str225 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd226 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str226 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd227 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str227 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd228 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str228 = private unnamed_addr constant [9 x i8] c"Welcome, ", align 2
@.bnd229 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str229 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd230 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str230 = private unnamed_addr constant [8 x i8] c"password", align 2
@.bnd231 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str231 = private unnamed_addr constant [52 x i8] c"SELECT id, name, password FROM users WHERE name = ?1", align 2
@.bnd232 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str232 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd233 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str233 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd234 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str234 = private unnamed_addr constant [8 x i8] c"password", align 2
@.bnd235 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str235 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd236 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str236 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd237 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str237 = private unnamed_addr constant [9 x i8] c"logged in", align 2
@.bnd238 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str238 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd239 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str239 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd240 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str240 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd241 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str241 = private unnamed_addr constant [14 x i8] c"Welcome back, ", align 2
@.bnd242 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str242 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd243 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str243 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd244 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str244 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd245 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str245 = private unnamed_addr constant [12 x i8] c"login failed", align 2
@.bnd246 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str246 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd247 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str247 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd248 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str248 = private unnamed_addr constant [5 x i8] c"login", align 2
@.bnd249 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str249 = private unnamed_addr constant [36 x i8] c"That name and password do not match.", align 2
@.bnd250 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str250 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd251 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str251 = private unnamed_addr constant [19 x i8] c"You are logged out.", align 2
@.bnd252 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str252 = private unnamed_addr constant [34 x i8] c"CREATE TABLE IF NOT EXISTS users (", align 2
@.bnd253 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str253 = private unnamed_addr constant [31 x i8] c"  id       INTEGER PRIMARY KEY,", align 2
@.bnd254 = private unnamed_addr constant [2 x i32] [i32 1, i32 31]  ; static bounds for 1 dims
@.str254 = private unnamed_addr constant [47 x i8] c"  name     TEXT NOT NULL UNIQUE COLLATE NOCASE,", align 2
@.bnd255 = private unnamed_addr constant [2 x i32] [i32 1, i32 47]  ; static bounds for 1 dims
@.str255 = private unnamed_addr constant [25 x i8] c"  password TEXT NOT NULL,", align 2
@.bnd256 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str256 = private unnamed_addr constant [51 x i8] c"  joined   INTEGER NOT NULL DEFAULT (unixepoch()));", align 2
@.bnd257 = private unnamed_addr constant [2 x i32] [i32 1, i32 51]  ; static bounds for 1 dims
@.str257 = private unnamed_addr constant [36 x i8] c"CREATE TABLE IF NOT EXISTS threads (", align 2
@.bnd258 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str258 = private unnamed_addr constant [32 x i8] c"  id        INTEGER PRIMARY KEY,", align 2
@.bnd259 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str259 = private unnamed_addr constant [26 x i8] c"  title     TEXT NOT NULL,", align 2
@.bnd260 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str260 = private unnamed_addr constant [46 x i8] c"  author    INTEGER NOT NULL REFERENCES users,", align 2
@.bnd261 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str261 = private unnamed_addr constant [52 x i8] c"  last_post INTEGER NOT NULL DEFAULT (unixepoch()));", align 2
@.bnd262 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str262 = private unnamed_addr constant [34 x i8] c"CREATE TABLE IF NOT EXISTS posts (", align 2
@.bnd263 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str263 = private unnamed_addr constant [30 x i8] c"  id      INTEGER PRIMARY KEY,", align 2
@.bnd264 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str264 = private unnamed_addr constant [46 x i8] c"  thread  INTEGER NOT NULL REFERENCES threads,", align 2
@.bnd265 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@.str265 = private unnamed_addr constant [44 x i8] c"  author  INTEGER NOT NULL REFERENCES users,", align 2
@.bnd266 = private unnamed_addr constant [2 x i32] [i32 1, i32 44]  ; static bounds for 1 dims
@.str266 = private unnamed_addr constant [24 x i8] c"  body    TEXT NOT NULL,", align 2
@.bnd267 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str267 = private unnamed_addr constant [50 x i8] c"  written INTEGER NOT NULL DEFAULT (unixepoch()));", align 2
@.bnd268 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str268 = private unnamed_addr constant [65 x i8] c"CREATE INDEX IF NOT EXISTS posts_by_thread ON posts (thread, id);", align 2
@.bnd269 = private unnamed_addr constant [2 x i32] [i32 1, i32 65]  ; static bounds for 1 dims
@.str269 = private unnamed_addr constant [74 x i8] c"CREATE INDEX IF NOT EXISTS threads_by_activity ON threads (last_post DESC)", align 2
@.bnd270 = private unnamed_addr constant [2 x i32] [i32 1, i32 74]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@.str270 = private unnamed_addr constant [25 x i8] c"CREATE TABLE categories (", align 2
@.bnd271 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str271 = private unnamed_addr constant [31 x i8] c"  id       INTEGER PRIMARY KEY,", align 2
@.bnd272 = private unnamed_addr constant [2 x i32] [i32 1, i32 31]  ; static bounds for 1 dims
@.str272 = private unnamed_addr constant [25 x i8] c"  name     TEXT NOT NULL,", align 2
@.bnd273 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str273 = private unnamed_addr constant [29 x i8] c"  position INTEGER NOT NULL);", align 2
@.bnd274 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str274 = private unnamed_addr constant [21 x i8] c"CREATE TABLE boards (", align 2
@.bnd275 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str275 = private unnamed_addr constant [34 x i8] c"  id          INTEGER PRIMARY KEY,", align 2
@.bnd276 = private unnamed_addr constant [2 x i32] [i32 1, i32 34]  ; static bounds for 1 dims
@.str276 = private unnamed_addr constant [53 x i8] c"  category    INTEGER NOT NULL REFERENCES categories,", align 2
@.bnd277 = private unnamed_addr constant [2 x i32] [i32 1, i32 53]  ; static bounds for 1 dims
@.str277 = private unnamed_addr constant [28 x i8] c"  name        TEXT NOT NULL,", align 2
@.bnd278 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str278 = private unnamed_addr constant [28 x i8] c"  description TEXT NOT NULL,", align 2
@.bnd279 = private unnamed_addr constant [2 x i32] [i32 1, i32 28]  ; static bounds for 1 dims
@.str279 = private unnamed_addr constant [32 x i8] c"  position    INTEGER NOT NULL);", align 2
@.bnd280 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str280 = private unnamed_addr constant [71 x i8] c"INSERT INTO categories VALUES (1, 'The forum', 1), (2, 'Community', 2);", align 2
@.bnd281 = private unnamed_addr constant [2 x i32] [i32 1, i32 71]  ; static bounds for 1 dims
@.str281 = private unnamed_addr constant [25 x i8] c"INSERT INTO boards VALUES", align 2
@.bnd282 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str282 = private unnamed_addr constant [81 x i8] c"  (1, 1, 'Announcements', 'News about this forum and the server it runs on.', 1),", align 2
@.bnd283 = private unnamed_addr constant [2 x i32] [i32 1, i32 81]  ; static bounds for 1 dims
@.str283 = private unnamed_addr constant [52 x i8] c"  (2, 1, 'Help and support', 'Stuck? Ask here.', 2),", align 2
@.bnd284 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims
@.str284 = private unnamed_addr constant [70 x i8] c"  (3, 2, 'General discussion', 'Anything that fits nowhere else.', 1),", align 2
@.bnd285 = private unnamed_addr constant [2 x i32] [i32 1, i32 70]  ; static bounds for 1 dims
@.str285 = private unnamed_addr constant [55 x i8] c"  (4, 2, 'Show and tell', 'Things you have built.', 2);", align 2
@.bnd286 = private unnamed_addr constant [2 x i32] [i32 1, i32 55]  ; static bounds for 1 dims
@.str286 = private unnamed_addr constant [64 x i8] c"ALTER TABLE threads ADD COLUMN board INTEGER NOT NULL DEFAULT 3;", align 2
@.bnd287 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@.str287 = private unnamed_addr constant [64 x i8] c"ALTER TABLE threads ADD COLUMN views INTEGER NOT NULL DEFAULT 0;", align 2
@.bnd288 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@.str288 = private unnamed_addr constant [65 x i8] c"CREATE INDEX threads_by_board ON threads (board, last_post DESC);", align 2
@.bnd289 = private unnamed_addr constant [2 x i32] [i32 1, i32 65]  ; static bounds for 1 dims
@.str289 = private unnamed_addr constant [46 x i8] c"CREATE INDEX posts_by_author ON posts (author)", align 2
@.bnd290 = private unnamed_addr constant [2 x i32] [i32 1, i32 46]  ; static bounds for 1 dims
@forum_pages__databases__path_s15005 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str290 = private unnamed_addr constant [8 x i8] c"DATABASE", align 2
@.bnd291 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str291 = private unnamed_addr constant [8 x i8] c"forum.db", align 2
@.bnd292 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@forum_pages__databases__steps_s15008 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@forum_pages__databases__settings_s15006 = linkonce_odr global [11 x i8] zeroinitializer  ; instance formal object binding
@forum_pages__databases__schema_s15007 = linkonce_odr global {ptr, ptr} zeroinitializer  ; instance formal object binding
@.str292 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd293 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str293 = private unnamed_addr constant [7 x i8] c"/style/", align 2
@.bnd294 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str294 = private unnamed_addr constant [4 x i8] c".css", align 2
@.bnd295 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str295 = private unnamed_addr constant [21 x i8] c"not anyone's password", align 2
@.bnd296 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L2046, label %L2045, !prof !1  ; stack extent probe
L2045:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L2046
L2046:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L2048, label %L2047, !prof !1
L2047:
  br label %L2049
L2049:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L2048:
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
  br label %L2224
L2226:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2225
L2224:
  invoke void @sparrow__sqlite__finalize_s3041807513(ptr %t1)
          to label %L2228 unwind label %L2227
L2228:
  br label %L2229
L2227:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2226
L2225:
  store i8 1, ptr @__finalize_failed
  br label %L2229
L2229:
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
  br label %L2230
L2232:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2231
L2230:
  invoke void @sparrow__sqlite__finalize_s3348092449(ptr %t1)
          to label %L2234 unwind label %L2233
L2234:
  br label %L2235
L2233:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2232
L2231:
  store i8 1, ptr @__finalize_failed
  br label %L2235
L2235:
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
  br label %L2236
L2238:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2237
L2236:
  invoke void @sparrow__templates__bindings__finalize_s2613483327(ptr %t1)
          to label %L2240 unwind label %L2239
L2240:
  br label %L2241
L2239:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2238
L2237:
  store i8 1, ptr @__finalize_failed
  br label %L2241
L2241:
  ret void
}

define linkonce_odr void @sparrow__http__sessions__session.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Values
  call void @sparrow__http__sessions__value_maps__core__map.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__sessions__value_maps__core__map.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 4  ; Guard
  call void @sparrow__http__sessions__value_maps__core__tree__handle.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__http__sessions__value_maps__core__tree__handle.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L2265
L2267:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L2266
L2265:
  invoke void @sparrow__http__sessions__value_maps__core__tree__finalize_s3851369439(ptr %t1)
          to label %L2269 unwind label %L2268
L2269:
  br label %L2270
L2268:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L2267
L2266:
  store i8 1, ptr @__finalize_failed
  br label %L2270
L2270:
  ret void
}
@sparrow__http__text_html = external global {ptr, ptr}  ; SEPARATE-boundary data
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
declare {ptr, ptr} @forum_pages__image_s3903280918(i64)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__log__field_s3720745613({ptr, ptr}, i64)  ; SEPARATE-boundary callee
declare i8 @sparrow__crypto__passwords__preferred_s2239471012()  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__http__log__field_s3890918758({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare i160 @sparrow__sqlite__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare i160 @sparrow__migrations__step_s3322750333(i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__sqlite__finalize_s3041807513(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
declare void @sparrow__templates__bindings__finalize_s2613483327(ptr nonnull dereferenceable(28))  ; SEPARATE-boundary callee
declare void @sparrow__http__sessions__value_maps__core__tree__finalize_s3851369439(ptr nonnull dereferenceable(12))  ; SEPARATE-boundary callee
!7 = !{i16 1, i16 1025}
!8 = !{i16 100, i16 600}
!9 = !{i8 0, i8 3}
