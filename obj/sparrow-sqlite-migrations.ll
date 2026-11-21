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
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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

; ---- Collection pools (RM 4.8): size classes, a chain of chunks ----
@__ada_tasks_started = linkonce_odr global i8 0
; ---- Collection chains: each node's second word is the address of
; the cell that points at it, the head's own for the first node ----
@__ada_chain_lock = linkonce_odr global i32 0
; the newest node leaves the chain before it is finalized, so a
; Finalize that frees another node of the chain unlinks that one
; first; the node left behind points at itself, and unlinking it
; again changes nothing
define linkonce_odr ptr @__ada_chain_detach(ptr %head) nounwind {
entry:
  %shared.take = load atomic i8, ptr @__ada_tasks_started monotonic, align 1
  %guarded.take = icmp ne i8 %shared.take, 0
  br i1 %guarded.take, label %spin.take, label %held.take
spin.take:
  %was.take = atomicrmw xchg ptr @__ada_chain_lock, i32 1 acquire, align 4
  %busy.take = icmp ne i32 %was.take, 0
  br i1 %busy.take, label %spin.take, label %held.take
held.take:
  %node = load ptr, ptr %head
  %some = icmp ne ptr %node, null
  br i1 %some, label %take, label %taken
take:
  %next = load ptr, ptr %node
  store ptr %next, ptr %head
  %more = icmp ne ptr %next, null
  br i1 %more, label %behind, label %alone
behind:
  %next.cell = getelementptr inbounds i8, ptr %next, i64 8
  store ptr %head, ptr %next.cell
  br label %alone
alone:
  store ptr null, ptr %node
  %cell = getelementptr inbounds i8, ptr %node, i64 8
  store ptr %node, ptr %cell
  br label %taken
taken:
  %got = phi ptr [ null, %held.take ], [ %node, %alone ]
  br i1 %guarded.take, label %unlock.take, label %done
unlock.take:
  store atomic i32 0, ptr @__ada_chain_lock release, align 4
  br label %done
done:
  ret ptr %got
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
@.detail.message_null_occurrence = linkonce_odr constant [66 x i8] c"Exception_Message was given an occurrence that holds no exception\00", align 2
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

define linkonce_odr ptr @__ada_occurrence_text(ptr %x, ptr %length_out) nounwind {
entry:
  %detail_at = getelementptr i8, ptr %x, i64 8
  %detail_word = load i64, ptr %detail_at, align 1
  %kept = icmp ne i64 %detail_word, 0
  br i1 %kept, label %shared, label %held
shared:
  %detail = inttoptr i64 %detail_word to ptr
  %detail_length = call i64 @strlen(ptr %detail)
  store i64 %detail_length, ptr %length_out
  ret ptr %detail
held:
  %length_at = getelementptr i8, ptr %x, i64 16
  %held_length32 = load i32, ptr %length_at, align 1
  %held_length = sext i32 %held_length32 to i64
  store i64 %held_length, ptr %length_out
  %text_at = getelementptr i8, ptr %x, i64 20
  ret ptr %text_at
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

define linkonce_odr {ptr, ptr} @__ada_exception_message(ptr %x) uwtable {
entry:
  %length_slot = alloca i64, align 8
  %id = load i64, ptr %x, align 1
  %null = icmp eq i64 %id, 0
  br i1 %null, label %refuse, label %live
refuse:
  store ptr @.detail.message_null_occurrence, ptr @__pending_detail
  %refused = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %refused)
  unreachable
live:
  %data = call ptr @__ada_occurrence_text(ptr %x, ptr %length_slot)
  %length = load i64, ptr %length_slot
  %length_bt = trunc i64 %length to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %length_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %data, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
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

@sparrow__sqlite.dl.file.0 = linkonce_odr constant [16 x i8] c"libsqlite3.so.0\00"
@sparrow__sqlite.dl.file.1 = linkonce_odr constant [14 x i8] c"libsqlite3.so\00"
@sparrow__sqlite.dl.file.2 = linkonce_odr constant [12 x i8] c"sqlite3.dll\00"
@sparrow__sqlite.dl.file.3 = linkonce_odr constant [17 x i8] c"libsqlite3.dylib\00"
@sparrow__sqlite.dl.spelled = linkonce_odr constant [62 x i8] c"libsqlite3.so.0, libsqlite3.so, sqlite3.dll, libsqlite3.dylib\00"
@sparrow__sqlite.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__sqlite.dl.file.0, ptr @sparrow__sqlite.dl.file.1, ptr @sparrow__sqlite.dl.file.2, ptr @sparrow__sqlite.dl.file.3]
@sparrow__sqlite.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__sqlite.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__sqlite.dl.files, ptr @sparrow__sqlite.dl.handles, ptr null, ptr @sparrow__sqlite.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__sqlite__c_errmsg_s2657558939.name = linkonce_odr constant [15 x i8] c"sqlite3_errmsg\00"
@sparrow__sqlite__c_errmsg_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_errmsg_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_errmsg_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_errmsg_s2657558939.name, ptr @sparrow__sqlite__c_errmsg_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__sqlite__c_errstr_s2832343818.name = linkonce_odr constant [15 x i8] c"sqlite3_errstr\00"
@sparrow__sqlite__c_errstr_s2832343818.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_errstr_s2832343818(i32 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_errstr_s2832343818.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_errstr_s2832343818.name, ptr @sparrow__sqlite__c_errstr_s2832343818.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i32 %p0)
  ret i64 %result
}

@sparrow__sqlite__c_exec_s3431421382.name = linkonce_odr constant [13 x i8] c"sqlite3_exec\00"
@sparrow__sqlite__c_exec_s3431421382.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_exec_s3431421382(i64 %p0, {ptr, ptr} %p1, i64 %p2, i64 %p3, ptr %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_exec_s3431421382.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_exec_s3431421382.name, ptr @sparrow__sqlite__c_exec_s3431421382.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, {ptr, ptr} %p1, i64 %p2, i64 %p3, ptr %p4)
  ret i32 %result
}

@sparrow__sqlite__c_free_s3976579171.name = linkonce_odr constant [13 x i8] c"sqlite3_free\00"
@sparrow__sqlite__c_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__sqlite__c_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_free_s3976579171.name, ptr @sparrow__sqlite__c_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__sqlite__c_prepare_s3678209106.name = linkonce_odr constant [19 x i8] c"sqlite3_prepare_v3\00"
@sparrow__sqlite__c_prepare_s3678209106.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_prepare_s3678209106(i64 %p0, i64 %p1, i32 %p2, i32 %p3, ptr %p4, ptr %p5) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_prepare_s3678209106.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_prepare_s3678209106.name, ptr @sparrow__sqlite__c_prepare_s3678209106.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2, i32 %p3, ptr %p4, ptr %p5)
  ret i32 %result
}

@sparrow__sqlite__c_finalize_s2296585664.name = linkonce_odr constant [17 x i8] c"sqlite3_finalize\00"
@sparrow__sqlite__c_finalize_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_finalize_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_finalize_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_finalize_s2296585664.name, ptr @sparrow__sqlite__c_finalize_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_db_handle_s2657558939.name = linkonce_odr constant [18 x i8] c"sqlite3_db_handle\00"
@sparrow__sqlite__c_db_handle_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_db_handle_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_db_handle_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_db_handle_s2657558939.name, ptr @sparrow__sqlite__c_db_handle_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__sqlite__c_bind_int64_s2473905138.name = linkonce_odr constant [19 x i8] c"sqlite3_bind_int64\00"
@sparrow__sqlite__c_bind_int64_s2473905138.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_bind_int64_s2473905138(i64 %p0, i32 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_bind_int64_s2473905138.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_bind_int64_s2473905138.name, ptr @sparrow__sqlite__c_bind_int64_s2473905138.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i64 %p2)
  ret i32 %result
}

@sparrow__sqlite__c_step_s2296585664.name = linkonce_odr constant [13 x i8] c"sqlite3_step\00"
@sparrow__sqlite__c_step_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_step_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_step_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_step_s2296585664.name, ptr @sparrow__sqlite__c_step_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_reset_s2296585664.name = linkonce_odr constant [14 x i8] c"sqlite3_reset\00"
@sparrow__sqlite__c_reset_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_reset_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_reset_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_reset_s2296585664.name, ptr @sparrow__sqlite__c_reset_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_clear_bindings_s2296585664.name = linkonce_odr constant [23 x i8] c"sqlite3_clear_bindings\00"
@sparrow__sqlite__c_clear_bindings_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_clear_bindings_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_clear_bindings_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_clear_bindings_s2296585664.name, ptr @sparrow__sqlite__c_clear_bindings_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_column_count_s2296585664.name = linkonce_odr constant [21 x i8] c"sqlite3_column_count\00"
@sparrow__sqlite__c_column_count_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_column_count_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_count_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_count_s2296585664.name, ptr @sparrow__sqlite__c_column_count_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_column_int64_s3433716113.name = linkonce_odr constant [21 x i8] c"sqlite3_column_int64\00"
@sparrow__sqlite__c_column_int64_s3433716113.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_column_int64_s3433716113(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_int64_s3433716113.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_int64_s3433716113.name, ptr @sparrow__sqlite__c_column_int64_s3433716113.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__sqlite__database_error = linkonce_odr constant [30 x i8] c"SPARROW.SQLITE.DATABASE_ERROR\00"
@__exc.sparrow__sqlite__constraint_violation = linkonce_odr constant [36 x i8] c"SPARROW.SQLITE.CONSTRAINT_VIOLATION\00"
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"


@sparrow__encoding__empty = external global ptr

; External Ada subprogram declarations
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

  ; [sparrow-sqlite-migrations.ads:16:4]
  ; CONST No_Steps : {ptr, ptr}
@sparrow__sqlite__migrations__no_steps = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-sqlite-migrations.adb:6:4]
  ; CONST Bookkeeping : {ptr, ptr}
@sparrow__sqlite__migrations__bookkeeping.data = linkonce_odr constant [100 x i8] c"CREATE TABLE IF NOT EXISTS schema_migrations (version INTEGER PRIMARY KEY, applied INTEGER NOT NULL)"
@sparrow__sqlite__migrations__bookkeeping.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 100 }
@sparrow__sqlite__migrations__bookkeeping = linkonce_odr constant {ptr, ptr} { ptr @sparrow__sqlite__migrations__bookkeeping.data, ptr @sparrow__sqlite__migrations__bookkeeping.bounds }

; ============================================================
; FUNCTION Image
  ; [sparrow-sqlite-migrations.adb:9:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__migrations__image_s4000210170(i32 %p0) inlinehint {
entry:
  %value_s12369 = alloca i32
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
  store i32 %p0, ptr %value_s12369
  ; [sparrow-sqlite-migrations.adb:9:75]
  ; RETURN from Image
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t5 = load i32, ptr %value_s12369, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  %t7 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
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
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Recorded
  ; [sparrow-sqlite-migrations.adb:12:4]
; ============================================================
define i32 @sparrow__sqlite__migrations__recorded_s2875188582(ptr nonnull noalias dereferenceable(12) %p0) personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %query_s12372 = alloca [13 x i8], align 8  ; record type
  %t47 = alloca ptr
  %t60 = alloca ptr
  %t75 = alloca ptr
  %t85 = alloca ptr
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
  %this_s12371 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L5
L7:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L6
L5:
  ; [sparrow-sqlite-migrations.adb:13:7]
  ; VAR Query : ptr
  %t9 = getelementptr i8, ptr %query_s12372, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 13, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %query_s12372, i64 0
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Handle default
  store i64 0, ptr %t12
  %t14 = getelementptr i8, ptr %t10, i64 12  ; Has_Row default
  store i8 0, ptr %t14
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s12372)
          to label %L9 unwind label %L8
L9:
  store i32 1, ptr %t5
  ; [sparrow-sqlite-migrations.adb:15:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t18 = getelementptr [55 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %this_s12371, ptr %query_s12372, {ptr, ptr} %fat)
          to label %L10 unwind label %L8
L10:
  ; [sparrow-sqlite-migrations.adb:16:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t22 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s12372)
          to label %L12 unwind label %L8
L12:
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L13, label %L14  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L13:
  ; [sparrow-sqlite-migrations.adb:17:10]
  ; RETURN from Recorded
  ; apply NATURAL (type conversion)
  ; apply Integer_Value (function)
  %t25 = add i32 0, 1
  %t28 = icmp sge i32 %t25, 1
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L16, label %L15, !prof !1
L15:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L7
L16:
  %t34 = invoke i64 @sparrow__sqlite__integer_value_s2463450523(ptr %query_s12372, i32 %t25)
          to label %L17 unwind label %L8
L17:
  %t37 = sext i32 0 to i64
  %t38 = sext i32 2147483647 to i64
  %t39 = icmp sge i64 %t34, %t37
  %t40 = icmp sle i64 %t34, %t38
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L19, label %L18, !prof !1
L18:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  %t43 = inttoptr i64 %t42 to ptr
  store ptr %t43, ptr @__current_exception  ; bound check
  %t44 = load ptr, ptr @__pending_detail
  store ptr %t44, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L7
L19:
  %t45 = trunc i64 %t34 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  %t46 = call ptr @__ada_master_current()
  store ptr %t46, ptr %t47
  br label %L20
L22:
  %t48 = load ptr, ptr %t47
  call void @__ada_master_unwind(ptr %t48)
  br label %L21
L20:
  br label %L24
L24:
  %t49 = load i32, ptr %t5
  switch i32 %t49, label %L25 [ i32 1, label %L26 ]
L26:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12372)
          to label %L27 unwind label %L23
L27:
  br label %L24
L23:
  %t52 = landingpad { ptr, i32 }
          cleanup
  br label %L22
L21:
  store i8 1, ptr @__finalize_failed
  br label %L24
L25:
  %t53 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L28, label %L29, !prof !0
L28:
  %t55 = ptrtoint ptr @__exc.program_error to i64
  %t56 = inttoptr i64 %t55 to ptr
  store ptr %t56, ptr @__current_exception  ; a Finalize propagated an exception
  %t57 = load ptr, ptr @__pending_detail
  store ptr %t57, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L7
L29:
  ret i32 %t45
L14:
  br label %L11
  ; -- END IF
L11:
  ; [sparrow-sqlite-migrations.adb:19:7]
  ; RETURN from Recorded
  %t58 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %t59 = call ptr @__ada_master_current()
  store ptr %t59, ptr %t60
  br label %L30
L32:
  %t61 = load ptr, ptr %t60
  call void @__ada_master_unwind(ptr %t61)
  br label %L31
L30:
  br label %L34
L34:
  %t62 = load i32, ptr %t5
  switch i32 %t62, label %L35 [ i32 1, label %L36 ]
L36:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12372)
          to label %L37 unwind label %L33
L37:
  br label %L34
L33:
  %t65 = landingpad { ptr, i32 }
          cleanup
  br label %L32
L31:
  store i8 1, ptr @__finalize_failed
  br label %L34
L35:
  %t66 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L38, label %L39, !prof !0
L38:
  %t68 = ptrtoint ptr @__exc.program_error to i64
  %t69 = inttoptr i64 %t68 to ptr
  store ptr %t69, ptr @__current_exception  ; a Finalize propagated an exception
  %t70 = load ptr, ptr @__pending_detail
  store ptr %t70, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L7
L39:
  ret i32 %t58
L8:
  %t71 = landingpad { ptr, i32 }
          cleanup
  br label %L7
L6:
  %t72 = call i64 @__ada_current_exception()
  %t73 = load ptr, ptr @__reported_detail
  %t74 = call ptr @__ada_master_current()
  store ptr %t74, ptr %t75
  br label %L41
L43:
  %t76 = load ptr, ptr %t75
  call void @__ada_master_unwind(ptr %t76)
  br label %L42
L41:
  br label %L45
L45:
  %t77 = load i32, ptr %t5
  switch i32 %t77, label %L46 [ i32 1, label %L47 ]
L47:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12372)
          to label %L48 unwind label %L44
L48:
  br label %L45
L44:
  %t80 = landingpad { ptr, i32 }
          cleanup
  br label %L43
L42:
  store i8 1, ptr @__finalize_failed
  br label %L45
L46:
  %t81 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t82 = icmp ne i8 %t81, 0
  br i1 %t82, label %L49, label %L50, !prof !0
L49:
  br label %L51
L51:
  %t83 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t83)  ; a Finalize propagated an exception
  unreachable
L50:
  store ptr %t73, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t72)  ; propagates after finalization
  unreachable
L40:
  %t84 = call ptr @__ada_master_current()
  store ptr %t84, ptr %t85
  br label %L52
L54:
  %t86 = load ptr, ptr %t85
  call void @__ada_master_unwind(ptr %t86)
  br label %L53
L52:
  br label %L56
L56:
  %t87 = load i32, ptr %t5
  switch i32 %t87, label %L57 [ i32 1, label %L58 ]
L58:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12372)
          to label %L59 unwind label %L55
L59:
  br label %L56
L55:
  %t90 = landingpad { ptr, i32 }
          cleanup
  br label %L54
L53:
  store i8 1, ptr @__finalize_failed
  br label %L56
L57:
  %t91 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t92 = icmp ne i8 %t91, 0
  br i1 %t92, label %L60, label %L61, !prof !0
L60:
  br label %L51  ; a Finalize propagated an exception
L61:
  br label %L51  ; missing return
}


; ============================================================
; FUNCTION Version
  ; [sparrow-sqlite-migrations.adb:22:4]
; ============================================================
define i32 @sparrow__sqlite__migrations__version_s2875188582(ptr nonnull noalias dereferenceable(12) %p0) personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %query_s12374 = alloca [13 x i8], align 8  ; record type
  %t45 = alloca ptr
  %t59 = alloca ptr
  %t74 = alloca ptr
  %t84 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L63, label %L62, !prof !1  ; stack extent probe
L62:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L63
L63:
  %this_s12373 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L64
L66:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L65
L64:
  ; [sparrow-sqlite-migrations.adb:23:7]
  ; VAR Query : ptr
  %t9 = getelementptr i8, ptr %query_s12374, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 13, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %query_s12374, i64 0
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Handle default
  store i64 0, ptr %t12
  %t14 = getelementptr i8, ptr %t10, i64 12  ; Has_Row default
  store i8 0, ptr %t14
  invoke void @sparrow__sqlite__statement.initialize(ptr %query_s12374)
          to label %L68 unwind label %L67
L68:
  store i32 1, ptr %t5
  ; [sparrow-sqlite-migrations.adb:25:7]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t18 = getelementptr [86 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %this_s12373, ptr %query_s12374, {ptr, ptr} %fat)
          to label %L69 unwind label %L67
L69:
  ; [sparrow-sqlite-migrations.adb:26:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Row (function)
  %t22 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %query_s12374)
          to label %L71 unwind label %L67
L71:
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_check74
Landthen_check74:
  br i1 %t23, label %Landthen_right72, label %Landthen_done73
Landthen_right72:
  ; apply Integer_Value (function)
  %t25 = add i32 0, 1
  %t28 = icmp sge i32 %t25, 1
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L76, label %L75, !prof !1
L75:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  %t32 = inttoptr i64 %t31 to ptr
  store ptr %t32, ptr @__current_exception  ; bound check
  %t33 = load ptr, ptr @__pending_detail
  store ptr %t33, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L66
L76:
  %t34 = invoke i64 @sparrow__sqlite__integer_value_s2463450523(ptr %query_s12374, i32 %t25)
          to label %L77 unwind label %L67
L77:
  %t35 = add i32 0, 0
  %t37 = sext i32 %t35 to i64
  %t36 = icmp eq i64 %t34, %t37
  %t38 = zext i1 %t36 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge78
Landthen_merge78:
  br label %Landthen_done73
Landthen_done73:
  %t40 = phi i1 [ false, %Landthen_check74 ], [ %t39, %Landthen_merge78 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L79, label %L80  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L79:
  ; [sparrow-sqlite-migrations.adb:27:10]
  ; RETURN from Version
  %t43 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %t44 = call ptr @__ada_master_current()
  store ptr %t44, ptr %t45
  br label %L81
L83:
  %t46 = load ptr, ptr %t45
  call void @__ada_master_unwind(ptr %t46)
  br label %L82
L81:
  br label %L85
L85:
  %t47 = load i32, ptr %t5
  switch i32 %t47, label %L86 [ i32 1, label %L87 ]
L87:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12374)
          to label %L88 unwind label %L84
L88:
  br label %L85
L84:
  %t50 = landingpad { ptr, i32 }
          cleanup
  br label %L83
L82:
  store i8 1, ptr @__finalize_failed
  br label %L85
L86:
  %t51 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L89, label %L90, !prof !0
L89:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; a Finalize propagated an exception
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L66
L90:
  ret i32 %t43
L80:
  br label %L70
  ; -- END IF
L70:
  ; [sparrow-sqlite-migrations.adb:29:7]
  ; RETURN from Version
  ; apply Recorded (function)
  %t57 = invoke i32 @sparrow__sqlite__migrations__recorded_s2875188582(ptr %this_s12373)
          to label %L91 unwind label %L67
L91:
  ; bound check omitted: the operands confine the value to NATURAL
  %t58 = call ptr @__ada_master_current()
  store ptr %t58, ptr %t59
  br label %L92
L94:
  %t60 = load ptr, ptr %t59
  call void @__ada_master_unwind(ptr %t60)
  br label %L93
L92:
  br label %L96
L96:
  %t61 = load i32, ptr %t5
  switch i32 %t61, label %L97 [ i32 1, label %L98 ]
L98:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12374)
          to label %L99 unwind label %L95
L99:
  br label %L96
L95:
  %t64 = landingpad { ptr, i32 }
          cleanup
  br label %L94
L93:
  store i8 1, ptr @__finalize_failed
  br label %L96
L97:
  %t65 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L100, label %L101, !prof !0
L100:
  %t67 = ptrtoint ptr @__exc.program_error to i64
  %t68 = inttoptr i64 %t67 to ptr
  store ptr %t68, ptr @__current_exception  ; a Finalize propagated an exception
  %t69 = load ptr, ptr @__pending_detail
  store ptr %t69, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L66
L101:
  ret i32 %t57
L67:
  %t70 = landingpad { ptr, i32 }
          cleanup
  br label %L66
L65:
  %t71 = call i64 @__ada_current_exception()
  %t72 = load ptr, ptr @__reported_detail
  %t73 = call ptr @__ada_master_current()
  store ptr %t73, ptr %t74
  br label %L103
L105:
  %t75 = load ptr, ptr %t74
  call void @__ada_master_unwind(ptr %t75)
  br label %L104
L103:
  br label %L107
L107:
  %t76 = load i32, ptr %t5
  switch i32 %t76, label %L108 [ i32 1, label %L109 ]
L109:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12374)
          to label %L110 unwind label %L106
L110:
  br label %L107
L106:
  %t79 = landingpad { ptr, i32 }
          cleanup
  br label %L105
L104:
  store i8 1, ptr @__finalize_failed
  br label %L107
L108:
  %t80 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L111, label %L112, !prof !0
L111:
  br label %L113
L113:
  %t82 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t82)  ; a Finalize propagated an exception
  unreachable
L112:
  store ptr %t72, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t71)  ; propagates after finalization
  unreachable
L102:
  %t83 = call ptr @__ada_master_current()
  store ptr %t83, ptr %t84
  br label %L114
L116:
  %t85 = load ptr, ptr %t84
  call void @__ada_master_unwind(ptr %t85)
  br label %L115
L114:
  br label %L118
L118:
  %t86 = load i32, ptr %t5
  switch i32 %t86, label %L119 [ i32 1, label %L120 ]
L120:
  store i32 0, ptr %t5
  invoke void @sparrow__sqlite__statement.finalize(ptr %query_s12374)
          to label %L121 unwind label %L117
L121:
  br label %L118
L117:
  %t89 = landingpad { ptr, i32 }
          cleanup
  br label %L116
L115:
  store i8 1, ptr @__finalize_failed
  br label %L118
L119:
  %t90 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L122, label %L123, !prof !0
L122:
  br label %L113  ; a Finalize propagated an exception
L123:
  br label %L113  ; missing return
}


; ============================================================
; PROCEDURE Apply
  ; [sparrow-sqlite-migrations.adb:32:4]
; ============================================================
define void @sparrow__sqlite__migrations__apply_s4030229648(ptr nonnull noalias dereferenceable(12) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %steps_s12376 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %current_s12377 = alloca i32
  %ss.mark.10 = alloca { ptr, i64, i64 }
  %t13 = alloca ptr
  %each__component_s12378 = alloca ptr  ; the component this iteration names
  %t20 = alloca i64  ; which component the iteration is at
  %ss.mark.40 = alloca { ptr, i64, i64 }
  %ss.mark.48 = alloca { ptr, i64, i64 }
  %t51 = alloca ptr
  %error_s12380 = alloca [220 x i8], align 8  ; record type
  %ss.mark.163 = alloca { ptr, i64, i64 }
  %t165 = alloca i32  ; finalization cursor
  %t167 = alloca ptr
  %record_it_s12381 = alloca [13 x i8], align 8  ; record type
  %t251 = alloca ptr
  %t265 = alloca ptr
  %t285 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L125, label %L124, !prof !1  ; stack extent probe
L124:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L125
L125:
  %this_s12375 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %steps_s12376
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite-migrations.adb:33:7]
  ; VAR Current : i32
  ; [sparrow-sqlite-migrations.adb:35:7]
  ; CALL Check_Order
  ; apply Check_Order (procedure)
  %t7 = load {ptr, ptr}, ptr %steps_s12376
  call void @sparrow__migrations__check_order_s2291904442({ptr, ptr} %t7)
  ; [sparrow-sqlite-migrations.adb:37:7]
  ; CALL Begin_Transaction
  ; apply Begin_Transaction (procedure)
  call void @sparrow__sqlite__begin_transaction_s2972845642(ptr %this_s12375, i8 1)
  ; [sparrow-sqlite-migrations.adb:38:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.11 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.11, ptr %ss.mark.10
  ; -- setup exception handler for statement part
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L127
L129:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L128
L127:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite-migrations.adb:39:10]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t16 = load {ptr, ptr}, ptr @sparrow__sqlite__migrations__bookkeeping
  invoke void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12375, {ptr, ptr} %t16)
          to label %L131 unwind label %L130
L131:
  ; [sparrow-sqlite-migrations.adb:40:10]
  ; ASSIGN Current :=
  ; apply Recorded (function)
  %t18 = invoke i32 @sparrow__sqlite__migrations__recorded_s2875188582(ptr %this_s12375)
          to label %L132 unwind label %L130
L132:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t18, ptr %current_s12377  ; assignment
  ; [sparrow-sqlite-migrations.adb:41:10]
  ; FOR Each OF  ... LOOP
  ; -- where the component Each names lives
  ; -- the array, evaluated once
  %t21 = load {ptr, ptr}, ptr %steps_s12376
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %Each.last = sub i64 %t33, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Each.none = icmp sle i64 %t33, 0
  br i1 %Each.none, label %L136, label %L133, !prof !5  ; -> loop.exit / loop.init
L133:
  store i64 0, ptr %t20
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L134
L134:
  %t38 = load i64, ptr %t20
  %a.elt.addr = getelementptr inbounds [20 x i8], ptr %a.data, i64 %t38  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %each__component_s12378  ; the component this iteration names
  %ss.mark.entry.41 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.41, ptr %ss.mark.40
  ; [sparrow-sqlite-migrations.adb:42:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Version (function)
  %t42 = load ptr, ptr %each__component_s12378  ; renamed address
  %t43 = invoke i32 @sparrow__migrations__version_s3971421031(ptr %t42)
          to label %L138 unwind label %L130
L138:
  %t44 = load i32, ptr %current_s12377, !range !7
  %t45 = icmp sgt i32 %t43, %t44
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L139, label %L140  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L139:
  ; [sparrow-sqlite-migrations.adb:43:16]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.49 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.49, ptr %ss.mark.48
  ; -- setup exception handler for statement part
  %t50 = call ptr @__ada_master_current()
  store ptr %t50, ptr %t51
  br label %L142
L144:
  %t52 = load ptr, ptr %t51
  call void @__ada_master_unwind(ptr %t52)
  br label %L143
L142:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite-migrations.adb:44:19]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  ; apply Sql (function)
  %t54 = load ptr, ptr %each__component_s12378  ; renamed address
  %t55 = invoke {ptr, ptr} @sparrow__migrations__sql_s3075684652(ptr %t54)
          to label %L146 unwind label %L145
L146:
  invoke void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12375, {ptr, ptr} %t55)
          to label %L147 unwind label %L145
L147:
  ; -- normal exit: leave the protected frame
  br label %L141
L145:
  %t56 = landingpad { ptr, i32 }
          cleanup
  br label %L144
L143:
  ; -- EXCEPTION handler entry (L143)
  %t57 = call i64 @__ada_current_exception()
  %t58 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  %t59 = icmp eq i64 %t57, %t58
  br i1 %t59, label %L149, label %L150
L150:
  %t60 = ptrtoint ptr @__exc.sparrow__sqlite__constraint_violation to i64
  %t61 = icmp eq i64 %t57, %t60
  br i1 %t61, label %L149, label %L148
L149:
  ; [sparrow-sqlite-migrations.adb:46:24]
  %t62 = getelementptr i8, ptr %error_s12380, i64 0
  call void @llvm.memset.p0.i64(ptr %t62, i8 0, i64 20, i1 false)  ; cleared up to TEXT
  call void @__ada_occurrence_capture(ptr %error_s12380)  ; the occurrence this handler handles
  ; [sparrow-sqlite-migrations.adb:47:22]
  ; RAISE sparrow__sqlite__database_error
  %t64 = getelementptr [10 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  ; apply To_String (function)
  ; apply Image (function)
  ; apply Version (function)
  %t67 = load ptr, ptr %each__component_s12378  ; renamed address
  %t68 = invoke i32 @sparrow__migrations__version_s3971421031(ptr %t67)
          to label %L151 unwind label %L130
L151:
  %t69 = invoke {ptr, ptr} @sparrow__sqlite__migrations__image_s4000210170(i32 %t68)
          to label %L152 unwind label %L130
L152:
  %t70 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t69)
          to label %L153 unwind label %L130
L153:
  %t71 = getelementptr [2 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr @.bnd4, 1
  ; apply EXCEPTION_MESSAGE (function)
  %t75 = invoke {ptr, ptr} @__ada_exception_message(ptr %error_s12380)
          to label %L154 unwind label %L130
L154:
  %a.bounds.76 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %a.data.81 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.82 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %a.data.87 = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.88 = extractvalue {ptr, ptr} %fat.73, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %a.data.93 = extractvalue {ptr, ptr} %fat.73, 0
  %a.bounds.94 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %a.data.99 = extractvalue {ptr, ptr} %t75, 0
  %t100 = sext i32 %a1.first.78 to i64
  %t101 = sext i32 %a1.last.80 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = sext i32 %a1.first.84 to i64
  %t107 = sext i32 %a1.last.86 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = add i64 %t105, %t111
  %t113 = sext i32 %a1.first.90 to i64
  %t114 = sext i32 %a1.last.92 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %t119 = add i64 %t112, %t118
  %t120 = sext i32 %a1.first.96 to i64
  %t121 = sext i32 %a1.last.98 to i64
  %t122 = sub i64 %t121, %t120
  %t123 = add i64 %t122, 1
  %t124 = icmp sgt i64 %t120, %t121
  %t125 = select i1 %t124, i64 0, i64 %t123
  %t126 = add i64 %t119, %t125
  %t127 = icmp eq i64 %t105, 0
  %t128 = select i1 %t127, i32 %a1.first.84, i32 %a1.first.78  ; result low (null-left → right's low)
  %t129 = icmp eq i64 %t112, 0
  %t130 = select i1 %t129, i32 %a1.first.90, i32 %t128  ; result low (null-left → right's low)
  %t131 = icmp eq i64 %t119, 0
  %t132 = select i1 %t131, i32 %a1.first.96, i32 %t130  ; result low (null-left → right's low)
  %t133 = sext i32 %t132 to i64
  %t134 = add i64 %t133, %t126
  %t135 = sub i64 %t134, 1  ; low + total_len - 1
  %t136 = sext i32 %a1.last.98 to i64
  %t137 = select i1 %t131, i64 %t136, i64 %t135  ; result high (null-left → right's high)
  %t138 = icmp ne i64 %t126, 0
  %t140 = sext i32 2147483647 to i64
  %t141 = icmp sgt i64 %t137, %t140
  %t142 = and i1 %t141, %t138  ; upper-bound check (non-null result)
  br i1 %t142, label %L155, label %L156, !prof !0
L155:
  %t143 = ptrtoint ptr @__exc.constraint_error to i64
  %t144 = inttoptr i64 %t143 to ptr
  store ptr %t144, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t145 = load ptr, ptr @__pending_detail
  store ptr %t145, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L129
L156:
  %a.block.bytes = add i64 %t126, 8  ; bounds and elements together
  %a.bounds.147 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L157 unwind label %L130
L157:
  %a.data.148 = getelementptr i8, ptr %a.bounds.147, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.148, ptr %a.data.81, i64 %t105, i1 false)
  %t149 = getelementptr i8, ptr %a.data.148, i64 %t105
  call void @llvm.memcpy.p0.p0.i64(ptr %t149, ptr %a.data.87, i64 %t111, i1 false)
  %t150 = add i64 %t105, %t111  ; past operand 2
  %t151 = getelementptr i8, ptr %a.data.148, i64 %t150
  call void @llvm.memcpy.p0.p0.i64(ptr %t151, ptr %a.data.93, i64 %t118, i1 false)
  %t152 = add i64 %t150, %t118  ; past operand 3
  %t153 = getelementptr i8, ptr %a.data.148, i64 %t152
  call void @llvm.memcpy.p0.p0.i64(ptr %t153, ptr %a.data.99, i64 %t125, i1 false)
  %t154 = trunc i64 %t137 to i32
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.147, i32 0
  store i32 %t132, ptr %a1.first.addr.155
  %a1.last.addr.156 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  store i32 %t154, ptr %a1.last.addr.156
  %fat.data.157 = insertvalue {ptr, ptr} undef, ptr %a.data.148, 0
  %fat.158 = insertvalue {ptr, ptr} %fat.data.157, ptr %a.bounds.147, 1
  call void @__ada_pend_message({ptr, ptr} %fat.158)
  %t159 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  %t160 = inttoptr i64 %t159 to ptr
  store ptr %t160, ptr @__current_exception  ; raise statement
  %t161 = load ptr, ptr @__pending_detail
  store ptr %t161, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L129
L148:
  br label %L129  ; reraise into the enclosing frame
L141:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-sqlite-migrations.adb:50:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.164 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.164, ptr %ss.mark.163
  store i32 0, ptr %t165
  %t166 = call ptr @__ada_master_current()
  store ptr %t166, ptr %t167
  br label %L158
L160:
  %t168 = load ptr, ptr %t167
  call void @__ada_master_unwind(ptr %t168)
  br label %L159
L158:
  ; [sparrow-sqlite-migrations.adb:51:19]
  ; VAR Record_It : ptr
  %t169 = getelementptr i8, ptr %record_it_s12381, i64 0
  call void @llvm.memset.p0.i64(ptr %t169, i8 0, i64 13, i1 false)  ; cleared
  %t170 = getelementptr i8, ptr %record_it_s12381, i64 0
  %t172 = getelementptr i8, ptr %t170, i64 4  ; Handle default
  store i64 0, ptr %t172
  %t174 = getelementptr i8, ptr %t170, i64 12  ; Has_Row default
  store i8 0, ptr %t174
  invoke void @sparrow__sqlite__statement.initialize(ptr %record_it_s12381)
          to label %L162 unwind label %L161
L162:
  store i32 1, ptr %t165
  ; [sparrow-sqlite-migrations.adb:53:19]
  ; CALL Prepare
  ; apply Prepare (procedure)
  %t178 = getelementptr [48 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd5, 1
  %t181 = getelementptr [52 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.182 = insertvalue {ptr, ptr} undef, ptr %t181, 0
  %fat.183 = insertvalue {ptr, ptr} %fat.data.182, ptr @.bnd6, 1
  %a.bounds.184 = extractvalue {ptr, ptr} %fat.180, 1
  %a1.first.addr.185 = getelementptr inbounds i32, ptr %a.bounds.184, i32 0
  %a1.first.186 = load i32, ptr %a1.first.addr.185
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.184, i32 1
  %a1.last.188 = load i32, ptr %a1.last.addr.187
  %a.data.189 = extractvalue {ptr, ptr} %fat.180, 0
  %a.bounds.190 = extractvalue {ptr, ptr} %fat.183, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 0
  %a1.first.192 = load i32, ptr %a1.first.addr.191
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.194 = load i32, ptr %a1.last.addr.193
  %a.data.195 = extractvalue {ptr, ptr} %fat.183, 0
  %t196 = sext i32 %a1.first.186 to i64
  %t197 = sext i32 %a1.last.188 to i64
  %t198 = sub i64 %t197, %t196
  %t199 = add i64 %t198, 1
  %t200 = icmp sgt i64 %t196, %t197
  %t201 = select i1 %t200, i64 0, i64 %t199
  %t202 = sext i32 %a1.first.192 to i64
  %t203 = sext i32 %a1.last.194 to i64
  %t204 = sub i64 %t203, %t202
  %t205 = add i64 %t204, 1
  %t206 = icmp sgt i64 %t202, %t203
  %t207 = select i1 %t206, i64 0, i64 %t205
  %t208 = add i64 %t201, %t207
  %t209 = icmp eq i64 %t201, 0
  %t210 = select i1 %t209, i32 %a1.first.192, i32 %a1.first.186  ; result low (null-left → right's low)
  %t211 = sext i32 %t210 to i64
  %t212 = add i64 %t211, %t208
  %t213 = sub i64 %t212, 1  ; low + total_len - 1
  %t214 = sext i32 %a1.last.194 to i64
  %t215 = select i1 %t209, i64 %t214, i64 %t213  ; result high (null-left → right's high)
  %t216 = icmp ne i64 %t208, 0
  %t218 = sext i32 2147483647 to i64
  %t219 = icmp sgt i64 %t215, %t218
  %t220 = and i1 %t219, %t216  ; upper-bound check (non-null result)
  br i1 %t220, label %L163, label %L164, !prof !0
L163:
  %t221 = ptrtoint ptr @__exc.constraint_error to i64
  %t222 = inttoptr i64 %t221 to ptr
  store ptr %t222, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t223 = load ptr, ptr @__pending_detail
  store ptr %t223, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L160
L164:
  %a.block.bytes.224 = add i64 %t208, 8  ; bounds and elements together
  %a.bounds.225 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.224)
          to label %L165 unwind label %L161
L165:
  %a.data.226 = getelementptr i8, ptr %a.bounds.225, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.226, ptr %a.data.189, i64 %t201, i1 false)
  %t227 = getelementptr i8, ptr %a.data.226, i64 %t201
  call void @llvm.memcpy.p0.p0.i64(ptr %t227, ptr %a.data.195, i64 %t207, i1 false)
  %t228 = trunc i64 %t215 to i32
  %a1.first.addr.229 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  store i32 %t210, ptr %a1.first.addr.229
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  store i32 %t228, ptr %a1.last.addr.230
  %fat.data.231 = insertvalue {ptr, ptr} undef, ptr %a.data.226, 0
  %fat.232 = insertvalue {ptr, ptr} %fat.data.231, ptr %a.bounds.225, 1
  invoke void @sparrow__sqlite__prepare_s3728226305(ptr %this_s12375, ptr %record_it_s12381, {ptr, ptr} %fat.232)
          to label %L166 unwind label %L161
L166:
  ; [sparrow-sqlite-migrations.adb:56:19]
  ; CALL Bind
  ; apply Bind (procedure)
  %t234 = add i32 0, 1
  %t237 = icmp sge i32 %t234, 1
  %t238 = icmp sle i32 %t234, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L168, label %L167, !prof !1
L167:
  %t240 = ptrtoint ptr @__exc.constraint_error to i64
  %t241 = inttoptr i64 %t240 to ptr
  store ptr %t241, ptr @__current_exception  ; bound check
  %t242 = load ptr, ptr @__pending_detail
  store ptr %t242, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L160
L168:
  ; apply Long (type conversion)
  ; apply Version (function)
  %t243 = load ptr, ptr %each__component_s12378  ; renamed address
  %t244 = invoke i32 @sparrow__migrations__version_s3971421031(ptr %t243)
          to label %L169 unwind label %L161
L169:
  ; bound check omitted: the operands confine the value to Long
  %t245 = sext i32 %t244 to i64
  invoke void @sparrow__sqlite__bind_s3050741307(ptr %record_it_s12381, i32 %t234, i64 %t245)
          to label %L170 unwind label %L161
L170:
  ; [sparrow-sqlite-migrations.adb:57:19]
  ; CALL Run
  ; apply Run (procedure)
  invoke void @sparrow__sqlite__run_s3348092449(ptr %record_it_s12381)
          to label %L171 unwind label %L161
L171:
  br label %L172
L161:
  %t247 = landingpad { ptr, i32 }
          cleanup
  br label %L160
L159:
  %t248 = call i64 @__ada_current_exception()
  %t249 = load ptr, ptr @__reported_detail
  %t250 = call ptr @__ada_master_current()
  store ptr %t250, ptr %t251
  br label %L173
L175:
  %t252 = load ptr, ptr %t251
  call void @__ada_master_unwind(ptr %t252)
  br label %L174
L173:
  br label %L177
L177:
  %t253 = load i32, ptr %t165
  switch i32 %t253, label %L178 [ i32 1, label %L179 ]
L179:
  store i32 0, ptr %t165
  invoke void @sparrow__sqlite__statement.finalize(ptr %record_it_s12381)
          to label %L180 unwind label %L176
L180:
  br label %L177
L176:
  %t256 = landingpad { ptr, i32 }
          cleanup
  br label %L175
L174:
  store i8 1, ptr @__finalize_failed
  br label %L177
L178:
  %t257 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L181, label %L182, !prof !0
L181:
  %t259 = ptrtoint ptr @__exc.program_error to i64
  %t260 = inttoptr i64 %t259 to ptr
  store ptr %t260, ptr @__current_exception  ; a Finalize propagated an exception
  %t261 = load ptr, ptr @__pending_detail
  store ptr %t261, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L129
L182:
  store ptr %t249, ptr @__pending_detail  ; its message goes on too
  %t262 = inttoptr i64 %t248 to ptr
  store ptr %t262, ptr @__current_exception  ; propagates after finalization
  %t263 = load ptr, ptr @__pending_detail
  store ptr %t263, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L129
L172:
  %t264 = call ptr @__ada_master_current()
  store ptr %t264, ptr %t265
  br label %L183
L185:
  %t266 = load ptr, ptr %t265
  call void @__ada_master_unwind(ptr %t266)
  br label %L184
L183:
  br label %L187
L187:
  %t267 = load i32, ptr %t165
  switch i32 %t267, label %L188 [ i32 1, label %L189 ]
L189:
  store i32 0, ptr %t165
  invoke void @sparrow__sqlite__statement.finalize(ptr %record_it_s12381)
          to label %L190 unwind label %L186
L190:
  br label %L187
L186:
  %t270 = landingpad { ptr, i32 }
          cleanup
  br label %L185
L184:
  store i8 1, ptr @__finalize_failed
  br label %L187
L188:
  %t271 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t272 = icmp ne i8 %t271, 0
  br i1 %t272, label %L191, label %L192, !prof !0
L191:
  %t273 = ptrtoint ptr @__exc.program_error to i64
  %t274 = inttoptr i64 %t273 to ptr
  store ptr %t274, ptr @__current_exception  ; a Finalize propagated an exception
  %t275 = load ptr, ptr @__pending_detail
  store ptr %t275, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L129
L192:
  %ss.mark.held.276 = load { ptr, i64, i64 }, ptr %ss.mark.163
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.276)  ; secondary stack master left
  br label %L137
L140:
  br label %L137
  ; -- END IF
L137:
  %ss.mark.held.277 = load { ptr, i64, i64 }, ptr %ss.mark.40
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.277)  ; secondary stack master left
  br label %L135
L135:
  %t278 = icmp eq i64 %t38, %Each.last
  br i1 %t278, label %L136, label %L193  ; -> loop.exit / loop.inc
L193:
  %t279 = add nsw i64 %t38, 1
  store i64 %t279, ptr %t20
  br label %L134
L136:
  ; [sparrow-sqlite-migrations.adb:61:10]
  ; CALL Commit
  ; apply Commit (procedure)
  invoke void @sparrow__sqlite__commit_s3041807513(ptr %this_s12375)
          to label %L194 unwind label %L130
L194:
  ; -- normal exit: leave the protected frame
  br label %L126
L130:
  %t281 = landingpad { ptr, i32 }
          cleanup
  br label %L129
L128:
  ; -- EXCEPTION handler entry (L128)
  %t282 = call i64 @__ada_current_exception()
  %t283 = ptrtoint ptr @__exc.abort to i64
  %t284 = icmp eq i64 %t282, %t283
  br i1 %t284, label %L195, label %L196, !prof !0
L196:
  call void @__ada_occurrence_capture(ptr %t285)  ; the occurrence this handler handles
  ; [sparrow-sqlite-migrations.adb:64:13]
  ; CALL Rollback
  ; apply Rollback (procedure)
  call void @sparrow__sqlite__rollback_s3041807513(ptr %this_s12375)
  ; [sparrow-sqlite-migrations.adb:65:13]
  call void @__ada_reraise_occurrence(ptr %t285)  ; the occurrence its handler handles
  unreachable
L195:
  call void @__ada_reraise()
  unreachable
L126:
  %ss.mark.held.287 = load { ptr, i64, i64 }, ptr %ss.mark.10
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.287)  ; secondary stack master left
  %ss.mark.held.288 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.288)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__sqlite__migrations___elab() {
entry:
  ; elaborate No_Steps
  %t8 = sext i32 1 to i64
  %t9 = sext i32 0 to i64
  %t10 = sub i64 %t9, %t8
  %t11 = add i64 %t10, 1
  %t12 = icmp sgt i64 %t8, %t9
  %t13 = select i1 %t12, i64 0, i64 %t11
  %t14 = mul i64 %t13, 20  ; * element size
  %t15 = mul i64 %t13, 20  ; * element size
  %t16 = call ptr @__ada_allocate (i64 %t15)
  call void @llvm.memcpy.p0.p0.i64(ptr %t16, ptr @sparrow__migrations__no_steps, i64 %t14, i1 false)
  %t17 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr = getelementptr inbounds i32, ptr %t17, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %t17, i32 1
  store i32 0, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t17, 1
  store {ptr, ptr} %fat, ptr @sparrow__sqlite__migrations__no_steps
  store i1 true, ptr @sparrow__sqlite__migrations__version_s2875188582.elab  ; Version body elaborated
  store i1 true, ptr @sparrow__sqlite__migrations__apply_s4030229648.elab  ; Apply body elaborated
  store i1 true, ptr @sparrow__sqlite__migrations.elab  ; Migrations body elaborated
  ret void
}


; String constants
@sparrow__sqlite__migrations.elab = linkonce_odr global i1 false
@sparrow__sqlite__migrations__apply_s4030229648.elab = linkonce_odr global i1 false
@sparrow__sqlite__migrations__version_s2875188582.elab = linkonce_odr global i1 false
@sparrow__sqlite__migrations__image_s4000210170.elab = linkonce_odr global i1 false
@sparrow__sqlite__migrations__recorded_s2875188582.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [55 x i8] c"SELECT coalesce(max(version), 0) FROM schema_migrations", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 55]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [86 x i8] c"SELECT count(*) FROM sqlite_master WHERE type = 'table' AND name = 'schema_migrations'", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 86]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [10 x i8] c"migration ", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [48 x i8] c"INSERT INTO schema_migrations (version, applied)", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [52 x i8] c" VALUES (?1, CAST(strftime('%s', 'now') AS INTEGER))", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 52]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L622, label %L621, !prof !1  ; stack extent probe
L621:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L622
L622:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L624, label %L623, !prof !1
L623:
  br label %L625
L625:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L624:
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
; External Ada subprogram declarations

  ; [sparrow-sqlite.ads:44:4]
  ; CONST Default_Options : ptr
@sparrow__sqlite__default_options = linkonce_odr global [11 x i8] zeroinitializer, align 8
  ; [sparrow-sqlite.ads:46:4]
  ; CONST In_Memory : {ptr, ptr}
@sparrow__sqlite__statement_view__collection = linkonce_odr global ptr null, align 8
  ; [sparrow-sqlite.adb:12:4]
  ; CONST SQLITE_OK : i32
  ; [sparrow-sqlite.adb:13:4]
  ; CONST SQLITE_BUSY : i32
  ; [sparrow-sqlite.adb:14:4]
  ; CONST SQLITE_CONSTRAINT : i32
  ; [sparrow-sqlite.adb:15:4]
  ; CONST SQLITE_ROW : i32
  ; [sparrow-sqlite.adb:16:4]
  ; CONST SQLITE_DONE : i32
  ; [sparrow-sqlite.adb:18:4]
  ; CONST SQLITE_OPEN_READONLY : i32
  ; [sparrow-sqlite.adb:19:4]
  ; CONST SQLITE_OPEN_READWRITE : i32
  ; [sparrow-sqlite.adb:20:4]
  ; CONST SQLITE_OPEN_CREATE : i32
  ; [sparrow-sqlite.adb:21:4]
  ; CONST SQLITE_OPEN_URI : i32
  ; [sparrow-sqlite.adb:22:4]
  ; CONST SQLITE_PREPARE_PERSISTENT : i32
  ; [sparrow-sqlite.adb:24:4]
  ; CONST SQLITE_NULL : i32
  ; [sparrow-sqlite.adb:29:4]
  ; CONST Transient : i64
@sparrow__sqlite__transient = linkonce_odr global i64 0
  ; [sparrow-sqlite.adb:106:4]
  ; CONST Nothing : i8
@sparrow__sqlite__nothing = linkonce_odr global i8 0, align 2

; ============================================================
; FUNCTION Has_Nul
  ; [sparrow-sqlite.adb:108:4]
; ============================================================
define linkonce_odr i8 @sparrow__sqlite__has_nul_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12191 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12383 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12191
  ; [sparrow-sqlite.adb:108:53]
  ; RETURN from Has_Nul
  ; [sparrow-sqlite.adb:108:53]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t6
  ; [sparrow-sqlite.adb:108:53]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12191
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
  %Symbol.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t20, 0
  br i1 %Symbol.none, label %L942, label %L939, !prof !5  ; -> loop.exit / loop.init
L939:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L940
L940:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12383  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12383  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L944, label %L943  ; the predicate decides / the domain goes on
L944:
  br label %L938
L943:
  br label %L941
L941:
  %t33 = icmp eq i64 %t25, %Symbol.last
  br i1 %t33, label %L942, label %L945  ; -> loop.exit / loop.inc
L945:
  %t34 = add nsw i64 %t25, 1
  store i64 %t34, ptr %t7
  br label %L940
L942:
  br label %L937
  ; -- the predicate decided the value before the domain ran out
L938:
  store i8 1, ptr %t6
  br label %L937
L937:
  %t35 = load i8, ptr %t6
  ret i8 %t35
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-sqlite.adb:111:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__fail_s3611993838(i64 %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %handle_s12195 = alloca i64
  %code_s12196 = alloca i32
  %what_s12197 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %message_s12198 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L947, label %L946, !prof !1  ; stack extent probe
L946:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L947
L947:
  store i64 %p0, ptr %handle_s12195
  store i32 %p1, ptr %code_s12196
  store {ptr, ptr} %p2, ptr %what_s12197
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:112:7]
  ; CONST Message : {ptr, ptr}
  ; [sparrow-sqlite.adb:113:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t7 = load i64, ptr %handle_s12195
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L949, label %L950  ; IF expression condition
L949:
  ; apply From_C (function)
  ; apply C_Errmsg (function)
  %t12 = load i64, ptr %handle_s12195
  %t13 = call i64 @sparrow__sqlite__c_errmsg_s2657558939(i64 %t12)
  %t14 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t13)
  br label %L951
L951:
  br label %L948
L950:
  ; apply From_C (function)
  ; apply C_Errstr (function)
  %t15 = load i32, ptr %code_s12196
  %t16 = call i64 @sparrow__sqlite__c_errstr_s2832343818(i32 %t15)
  %t17 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t16)
  br label %L952
L952:
  br label %L948
L948:
  %t18 = phi {ptr, ptr} [ %t14, %L951 ], [ %t17, %L952 ]
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %stack.now.31 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.32 = ptrtoint ptr %stack.now.31 to i64
  %frame.reaches = sub i64 %stack.now.addr.32, %t30  ; where this frame reaches
  %stack.floor.34 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.35 = icmp ugt i64 %frame.reaches, %stack.floor.34
  br i1 %stack.fits.35, label %L954, label %L953, !prof !1  ; stack extent probe
L953:
  call void @__ada_stack_check(i64 %t30)  ; storage exhaustion check
  br label %L954
L954:
  %t36 = alloca i8, i64 %t30, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t36)
  call void @llvm.memcpy.p0.p0.i64(ptr %t36, ptr %a.data, i64 %t30, i1 false)
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.38
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.39
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %message_s12198
  ; [sparrow-sqlite.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = load i32, ptr %code_s12196
  %t43 = add i32 0, 256
  %t44 = and i32 %t42, 255  ; mod a power of two
  %t46 = icmp eq i32 %t44, 19
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L956, label %L957  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L956:
  ; [sparrow-sqlite.adb:116:10]
  ; RAISE sparrow__sqlite__constraint_violation
  ; apply To_String (function)
  %t49 = load {ptr, ptr}, ptr %what_s12197
  %t50 = getelementptr [2 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.51 = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat.52 = insertvalue {ptr, ptr} %fat.data.51, ptr @.bnd7, 1
  %t53 = load {ptr, ptr}, ptr %message_s12198
  %a.bounds.54 = extractvalue {ptr, ptr} %t49, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %a.data.59 = extractvalue {ptr, ptr} %t49, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %fat.52, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %a.data.65 = extractvalue {ptr, ptr} %fat.52, 0
  %a.bounds.66 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %a.data.71 = extractvalue {ptr, ptr} %t53, 0
  %t72 = sext i32 %a1.first.56 to i64
  %t73 = sext i32 %a1.last.58 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = sext i32 %a1.first.62 to i64
  %t79 = sext i32 %a1.last.64 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = add i64 %t77, %t83
  %t85 = sext i32 %a1.first.68 to i64
  %t86 = sext i32 %a1.last.70 to i64
  %t87 = sub i64 %t86, %t85
  %t88 = add i64 %t87, 1
  %t89 = icmp sgt i64 %t85, %t86
  %t90 = select i1 %t89, i64 0, i64 %t88
  %t91 = add i64 %t84, %t90
  %t92 = icmp eq i64 %t77, 0
  %t93 = select i1 %t92, i32 %a1.first.62, i32 %a1.first.56  ; result low (null-left → right's low)
  %t94 = icmp eq i64 %t84, 0
  %t95 = select i1 %t94, i32 %a1.first.68, i32 %t93  ; result low (null-left → right's low)
  %t96 = sext i32 %t95 to i64
  %t97 = add i64 %t96, %t91
  %t98 = sub i64 %t97, 1  ; low + total_len - 1
  %t99 = sext i32 %a1.last.70 to i64
  %t100 = select i1 %t94, i64 %t99, i64 %t98  ; result high (null-left → right's high)
  %t101 = icmp ne i64 %t91, 0
  %t103 = sext i32 2147483647 to i64
  %t104 = icmp sgt i64 %t100, %t103
  %t105 = and i1 %t104, %t101  ; upper-bound check (non-null result)
  br i1 %t105, label %L958, label %L959, !prof !0
L958:
  br label %L960
L960:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t106)  ; catenation result upper bound exceeds index subtype
  unreachable
L959:
  %a.block.bytes = add i64 %t91, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data.59, i64 %t77, i1 false)
  %t110 = getelementptr i8, ptr %a.data.109, i64 %t77
  call void @llvm.memcpy.p0.p0.i64(ptr %t110, ptr %a.data.65, i64 %t83, i1 false)
  %t111 = add i64 %t77, %t83  ; past operand 2
  %t112 = getelementptr i8, ptr %a.data.109, i64 %t111
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.71, i64 %t90, i1 false)
  %t113 = trunc i64 %t100 to i32
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  store i32 %t95, ptr %a1.first.addr.114
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  store i32 %t113, ptr %a1.last.addr.115
  %fat.data.116 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.117 = insertvalue {ptr, ptr} %fat.data.116, ptr %a.bounds.108, 1
  %t118 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.117)
  call void @__ada_pend_message({ptr, ptr} %t118)
  %t119 = ptrtoint ptr @__exc.sparrow__sqlite__constraint_violation to i64
  call void @__ada_raise(i64 %t119)  ; raise statement
  unreachable
L957:
  br label %L955
  ; -- END IF
L955:
  ; [sparrow-sqlite.adb:118:7]
  ; RAISE sparrow__sqlite__database_error
  ; apply To_String (function)
  %t120 = load {ptr, ptr}, ptr %what_s12197
  %t121 = getelementptr [2 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.122 = insertvalue {ptr, ptr} undef, ptr %t121, 0
  %fat.123 = insertvalue {ptr, ptr} %fat.data.122, ptr @.bnd8, 1
  %t124 = load {ptr, ptr}, ptr %message_s12198
  %a.bounds.125 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %a.data.130 = extractvalue {ptr, ptr} %t120, 0
  %a.bounds.131 = extractvalue {ptr, ptr} %fat.123, 1
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.131, i32 0
  %a1.first.133 = load i32, ptr %a1.first.addr.132
  %a1.last.addr.134 = getelementptr inbounds i32, ptr %a.bounds.131, i32 1
  %a1.last.135 = load i32, ptr %a1.last.addr.134
  %a.data.136 = extractvalue {ptr, ptr} %fat.123, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %t124, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %a.data.142 = extractvalue {ptr, ptr} %t124, 0
  %t143 = sext i32 %a1.first.127 to i64
  %t144 = sext i32 %a1.last.129 to i64
  %t145 = sub i64 %t144, %t143
  %t146 = add i64 %t145, 1
  %t147 = icmp sgt i64 %t143, %t144
  %t148 = select i1 %t147, i64 0, i64 %t146
  %t149 = sext i32 %a1.first.133 to i64
  %t150 = sext i32 %a1.last.135 to i64
  %t151 = sub i64 %t150, %t149
  %t152 = add i64 %t151, 1
  %t153 = icmp sgt i64 %t149, %t150
  %t154 = select i1 %t153, i64 0, i64 %t152
  %t155 = add i64 %t148, %t154
  %t156 = sext i32 %a1.first.139 to i64
  %t157 = sext i32 %a1.last.141 to i64
  %t158 = sub i64 %t157, %t156
  %t159 = add i64 %t158, 1
  %t160 = icmp sgt i64 %t156, %t157
  %t161 = select i1 %t160, i64 0, i64 %t159
  %t162 = add i64 %t155, %t161
  %t163 = icmp eq i64 %t148, 0
  %t164 = select i1 %t163, i32 %a1.first.133, i32 %a1.first.127  ; result low (null-left → right's low)
  %t165 = icmp eq i64 %t155, 0
  %t166 = select i1 %t165, i32 %a1.first.139, i32 %t164  ; result low (null-left → right's low)
  %t167 = sext i32 %t166 to i64
  %t168 = add i64 %t167, %t162
  %t169 = sub i64 %t168, 1  ; low + total_len - 1
  %t170 = sext i32 %a1.last.141 to i64
  %t171 = select i1 %t165, i64 %t170, i64 %t169  ; result high (null-left → right's high)
  %t172 = icmp ne i64 %t162, 0
  %t174 = sext i32 2147483647 to i64
  %t175 = icmp sgt i64 %t171, %t174
  %t176 = and i1 %t175, %t172  ; upper-bound check (non-null result)
  br i1 %t176, label %L961, label %L962, !prof !0
L961:
  br label %L960  ; catenation result upper bound exceeds index subtype
L962:
  %a.block.bytes.177 = add i64 %t162, 8  ; bounds and elements together
  %a.bounds.178 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.177)
  %a.data.179 = getelementptr i8, ptr %a.bounds.178, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.179, ptr %a.data.130, i64 %t148, i1 false)
  %t180 = getelementptr i8, ptr %a.data.179, i64 %t148
  call void @llvm.memcpy.p0.p0.i64(ptr %t180, ptr %a.data.136, i64 %t154, i1 false)
  %t181 = add i64 %t148, %t154  ; past operand 2
  %t182 = getelementptr i8, ptr %a.data.179, i64 %t181
  call void @llvm.memcpy.p0.p0.i64(ptr %t182, ptr %a.data.142, i64 %t161, i1 false)
  %t183 = trunc i64 %t171 to i32
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  store i32 %t166, ptr %a1.first.addr.184
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  store i32 %t183, ptr %a1.last.addr.185
  %fat.data.186 = insertvalue {ptr, ptr} undef, ptr %a.data.179, 0
  %fat.187 = insertvalue {ptr, ptr} %fat.data.186, ptr %a.bounds.178, 1
  %t188 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.187)
  call void @__ada_pend_message({ptr, ptr} %t188)
  %t189 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t189)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Check
  ; [sparrow-sqlite.adb:121:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__check_s3611993838(i64 %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %handle_s12200 = alloca i64
  %code_s12201 = alloca i32
  %what_s12202 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L964, label %L963, !prof !1  ; stack extent probe
L963:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L964
L964:
  store i64 %p0, ptr %handle_s12200
  store i32 %p1, ptr %code_s12201
  store {ptr, ptr} %p2, ptr %what_s12202
  ; [sparrow-sqlite.adb:122:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %code_s12201
  %t7 = icmp ne i32 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L966, label %L967  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L966:
  ; [sparrow-sqlite.adb:123:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t10 = load i64, ptr %handle_s12200
  %t11 = load i32, ptr %code_s12201
  %t12 = load {ptr, ptr}, ptr %what_s12202
  call void @sparrow__sqlite__fail_s3611993838(i64 %t10, i32 %t11, {ptr, ptr} %t12)
  br label %L965
L967:
  br label %L965
  ; -- END IF
L965:
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-sqlite.adb:130:4]
; ============================================================
; PROCEDURE Close
  ; [sparrow-sqlite.adb:191:4]
; ============================================================
; PROCEDURE Finalize
  ; [sparrow-sqlite.adb:200:4]
; ============================================================
; FUNCTION Is_Open
  ; [sparrow-sqlite.adb:204:4]
; ============================================================
define linkonce_odr i8 @sparrow__sqlite__is_open_s4085612568(ptr nonnull readonly nocapture dereferenceable(12) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12215 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:204:70]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %this_s12215, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; PROCEDURE Require_Open
  ; [sparrow-sqlite.adb:206:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__require_open_s3041807513(ptr nonnull readonly nocapture dereferenceable(12) %p0) {
entry:
  %this_s12217 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:207:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t6 = call i8 @sparrow__sqlite__is_open_s4085612568(ptr %this_s12217)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L1057, label %L1058  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1057:
  ; [sparrow-sqlite.adb:208:10]
  ; RAISE sparrow__sqlite__database_error
  %t11 = getelementptr [25 x i8], ptr @.str19, i64 0, i64 0
  store ptr %t11, ptr @__pending_detail  ; the next raise's message
  %t12 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L1058:
  br label %L1056
  ; -- END IF
L1056:
  ret void
}


; ============================================================
; PROCEDURE Run_Script
  ; [sparrow-sqlite.adb:212:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__run_script_s2731006163(ptr nonnull noalias dereferenceable(12) %p0, {ptr, ptr} %p1) {
entry:
  %sql_s12219 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %error_s12220 = alloca i64
  %code_s12221 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1060, label %L1059, !prof !1  ; stack extent probe
L1059:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1060
L1060:
  %this_s12218 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12219
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:213:7]
  ; VAR Error : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %error_s12220
  ; [sparrow-sqlite.adb:214:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:216:7]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  call void @sparrow__sqlite__require_open_s3041807513(ptr %this_s12218)
  ; [sparrow-sqlite.adb:217:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t9 = load {ptr, ptr}, ptr %sql_s12219
  %t10 = call i8 @sparrow__sqlite__has_nul_s3862502820({ptr, ptr} %t9)
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1062, label %L1063  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1062:
  ; [sparrow-sqlite.adb:218:10]
  ; RAISE sparrow__sqlite__database_error
  %t12 = getelementptr [37 x i8], ptr @.str20, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L1063:
  br label %L1061
  ; -- END IF
L1061:
  ; [sparrow-sqlite.adb:220:7]
  ; ASSIGN Code :=
  ; apply C_Exec (function)
  %t15 = getelementptr i8, ptr %this_s12218, i64 4  ; field
  %t16 = load i64, ptr %t15  ; .Handle
  ; apply To_C (function)
  %t17 = load {ptr, ptr}, ptr %sql_s12219
  %t18 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t17)
  %t21 = getelementptr i8, ptr %error_s12220, i64 0  ; 'Access
  %t23 = call i32 @sparrow__sqlite__c_exec_s3431421382(i64 %t16, {ptr, ptr} %t18, i64 0, i64 0, ptr %t21)
  ; bound check omitted: the operands confine the value to int
  store i32 %t23, ptr %code_s12221  ; assignment
  ; [sparrow-sqlite.adb:221:7]
  ; IF statement
  ; -- evaluate condition
  %t25 = load i64, ptr %error_s12220
  %t27 = icmp ne i64 %t25, 0
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L1065, label %L1066  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1065:
  ; [sparrow-sqlite.adb:222:10]
  ; CALL C_Free
  ; apply C_Free (procedure)
  %t30 = load i64, ptr %error_s12220
  call void @sparrow__sqlite__c_free_s3976579171(i64 %t30)
  br label %L1064
L1066:
  br label %L1064
  ; -- END IF
L1064:
  ; [sparrow-sqlite.adb:224:7]
  ; CALL Check
  ; apply Check (procedure)
  %t32 = getelementptr i8, ptr %this_s12218, i64 4  ; field
  %t33 = load i64, ptr %t32  ; .Handle
  %t34 = load i32, ptr %code_s12221
  %t35 = getelementptr [6 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t33, i32 %t34, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Begin_Transaction
  ; [sparrow-sqlite.adb:227:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__begin_transaction_s2972845642(ptr nonnull noalias dereferenceable(12) %p0, i8 %p1) {
entry:
  %immediate_s12223 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1068, label %L1067, !prof !1  ; stack extent probe
L1067:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1068
L1068:
  %this_s12222 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %immediate_s12223
  ; [sparrow-sqlite.adb:228:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  ; [sparrow-sqlite.adb:228:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load i8, ptr %immediate_s12223
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L1070, label %L1071  ; IF expression condition
L1070:
  %t8 = getelementptr [15 x i8], ptr @.str22, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  br label %L1072
L1072:
  br label %L1069
L1071:
  %t11 = getelementptr [5 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd19, 1
  br label %L1073
L1073:
  br label %L1069
L1069:
  %t14 = phi {ptr, ptr} [ %fat, %L1072 ], [ %fat.13, %L1073 ]
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12222, {ptr, ptr} %t14)
  ret void
}


; ============================================================
; PROCEDURE Commit
  ; [sparrow-sqlite.adb:231:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__commit_s3041807513(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1075, label %L1074, !prof !1  ; stack extent probe
L1074:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1075
L1075:
  %this_s12224 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:232:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t6 = getelementptr [6 x i8], ptr @.str24, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12224, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Rollback
  ; [sparrow-sqlite.adb:235:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__rollback_s3041807513(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1077, label %L1076, !prof !1  ; stack extent probe
L1076:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1077
L1077:
  %this_s12225 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:236:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t6 = getelementptr [8 x i8], ptr @.str25, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd21, 1
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12225, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; FUNCTION Last_Insert_Id
  ; [sparrow-sqlite.adb:239:4]
; ============================================================
; FUNCTION Changes
  ; [sparrow-sqlite.adb:242:4]
; ============================================================
; PROCEDURE Prepare
  ; [sparrow-sqlite.adb:248:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__prepare_s3728226305(ptr nonnull noalias dereferenceable(12) %p0, ptr nonnull noalias dereferenceable(13) %p1, {ptr, ptr} %p2) {
entry:
  %sql_s12230 = alloca {ptr, ptr}
  %handle_s12231 = alloca i64
  %tail_s12232 = alloca i64
  %code_s12233 = alloca i32
  %used_s12234 = alloca i64
  %t130 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t158 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t192 = alloca i8
  %symbol__component_s12385 = alloca ptr  ; the component this iteration names
  %t193 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t260 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1096, label %L1095, !prof !1  ; stack extent probe
L1095:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1096
L1096:
  %this_s12228 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12229 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %sql_s12230
  ; [sparrow-sqlite.adb:249:7]
  ; VAR Handle : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %handle_s12231
  ; [sparrow-sqlite.adb:250:7]
  ; VAR Tail : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %tail_s12232
  ; [sparrow-sqlite.adb:251:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:253:7]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  call void @sparrow__sqlite__require_open_s3041807513(ptr %this_s12228)
  ; [sparrow-sqlite.adb:254:7]
  ; CALL Finalize
  ; apply Finalize (procedure)
  call void @sparrow__sqlite__finalize_s3348092449(ptr %into_s12229)
  ; [sparrow-sqlite.adb:255:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %t22 = add i32 0, 0
  %t24 = sext i32 %t22 to i64
  %t23 = icmp eq i64 %t21, %t24
  %t25 = zext i1 %t23 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Lorelse_check1100
Lorelse_check1100:
  br i1 %t26, label %Lorelse_done1099, label %Lorelse_right1098
Lorelse_right1098:
  %t28 = load {ptr, ptr}, ptr %sql_s12230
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
  %t40 = add i32 0, 2147483647  ; Last'LAST
  %t42 = sext i32 %t40 to i64
  %t41 = icmp sge i64 %t39, %t42
  %t43 = zext i1 %t41 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Lorelse_merge1101
Lorelse_merge1101:
  br label %Lorelse_done1099
Lorelse_done1099:
  %t45 = phi i1 [ true, %Lorelse_check1100 ], [ %t44, %Lorelse_merge1101 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L1102, label %L1103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1102:
  ; [sparrow-sqlite.adb:256:10]
  ; RAISE sparrow__sqlite__database_error
  %t48 = getelementptr [16 x i8], ptr @.str26, i64 0, i64 0
  store ptr %t48, ptr @__pending_detail  ; the next raise's message
  %t49 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t49)  ; raise statement
  unreachable
L1103:
  br label %L1097
  ; -- END IF
L1097:
  ; [sparrow-sqlite.adb:259:7]
  ; ASSIGN Code :=
  ; apply C_Prepare (function)
  %t51 = getelementptr i8, ptr %this_s12228, i64 4  ; field
  %t52 = load i64, ptr %t51  ; .Handle
  %t54 = load {ptr, ptr}, ptr %sql_s12230
  %a.data = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t62 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a.last = sext i32 %a1.first.65 to i64
  %t67 = sext i32 %a1.first.58 to i64
  %t68 = sext i32 %a1.last.60 to i64
  %index.offset = sub i64 %a.last, %t67  ; index - first
  %t70 = sub i64 %t68, %t67
  %t71 = add i64 %t70, 1
  %t72 = icmp slt i64 %t71, 1
  %index.room = select i1 %t72, i64 0, i64 %t71  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1104, label %L1105, !prof !0
L1104:
  br label %L1106
L1106:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; index check failed
  unreachable
L1105:
  %t76 = sext i32 %a1.first.65 to i64
  %t77 = sext i32 %a1.first.58 to i64
  %elt.offset = sub nsw i64 %t76, %t77  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t53 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply int (type conversion)
  %t81 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.82 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = sext i32 %a1.first.84 to i64
  %t88 = sext i32 %a1.last.86 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %t95 = sext i32 -2147483648 to i64
  %t96 = sext i32 2147483647 to i64
  %t97 = icmp sge i64 %t92, %t95
  %t98 = icmp sle i64 %t92, %t96
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L1108, label %L1107, !prof !1
L1107:
  br label %L1106  ; bound check
L1108:
  %t100 = trunc i64 %t92 to i32
  %t104 = icmp uge i32 1, 0
  %t105 = icmp sge i32 1, 0
  %t106 = and i1 %t105, %t104
  %t107 = icmp ule i32 1, 4294967295
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L1110, label %L1109, !prof !1
L1109:
  br label %L1106  ; bound check
L1110:
  %t109 = getelementptr i8, ptr %handle_s12231, i64 0  ; 'Access
  %t111 = getelementptr i8, ptr %tail_s12232, i64 0  ; 'Access
  %t113 = call i32 @sparrow__sqlite__c_prepare_s3678209106(i64 %t52, i64 %t53, i32 %t100, i32 1, ptr %t109, ptr %t111)
  ; bound check omitted: the operands confine the value to int
  store i32 %t113, ptr %code_s12233  ; assignment
  ; [sparrow-sqlite.adb:261:7]
  ; CALL Check
  ; apply Check (procedure)
  %t116 = getelementptr i8, ptr %this_s12228, i64 4  ; field
  %t117 = load i64, ptr %t116  ; .Handle
  %t118 = load i32, ptr %code_s12233
  %t119 = getelementptr [7 x i8], ptr @.str27, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t117, i32 %t118, {ptr, ptr} %fat)
  ; [sparrow-sqlite.adb:262:7]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i64, ptr %handle_s12231
  %t124 = icmp eq i64 %t122, 0
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L1112, label %L1113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1112:
  ; [sparrow-sqlite.adb:263:10]
  ; RAISE sparrow__sqlite__database_error
  %t127 = getelementptr [36 x i8], ptr @.str28, i64 0, i64 0
  store ptr %t127, ptr @__pending_detail  ; the next raise's message
  %t128 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t128)  ; raise statement
  unreachable
L1113:
  br label %L1111
  ; -- END IF
L1111:
  ; [sparrow-sqlite.adb:267:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-sqlite.adb:268:10]
  ; CONST Used : i64
  ; apply To_Long (function)
  %t129 = load i64, ptr %tail_s12232
  store i64 %t129, ptr %t130  ; UC src
  %t131 = load i64, ptr %t130  ; UC dst
  ; apply To_Long (function)
  %t133 = load {ptr, ptr}, ptr %sql_s12230
  %a.data.134 = extractvalue {ptr, ptr} %t133, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %t133, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t141 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.142 = extractvalue {ptr, ptr} %t141, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a.last.145 = sext i32 %a1.first.144 to i64
  %t146 = sext i32 %a1.first.137 to i64
  %t147 = sext i32 %a1.last.139 to i64
  %index.offset.148 = sub i64 %a.last.145, %t146  ; index - first
  %t149 = sub i64 %t147, %t146
  %t150 = add i64 %t149, 1
  %t151 = icmp slt i64 %t150, 1
  %index.room.152 = select i1 %t151, i64 0, i64 %t150  ; the elements
  %index.outside.153 = icmp uge i64 %index.offset.148, %index.room.152
  br i1 %index.outside.153, label %L1114, label %L1115, !prof !0
L1114:
  br label %L1106  ; index check failed
L1115:
  %t154 = sext i32 %a1.first.144 to i64
  %t155 = sext i32 %a1.first.137 to i64
  %elt.offset.156 = sub nsw i64 %t154, %t155  ; index - A'FIRST
  %a.elt.addr.157 = getelementptr inbounds i8, ptr %a.data.134, i64 %elt.offset.156  ; &A (I)
  %t132 = ptrtoint ptr %a.elt.addr.157 to i64  ; 'ADDRESS (component)
  store i64 %t132, ptr %t158  ; UC src
  %t159 = load i64, ptr %t158  ; UC dst
  %t161 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t131, i64 %t159)
  %t162 = extractvalue {i64, i1} %t161, 0
  %t163 = extractvalue {i64, i1} %t161, 1
  br i1 %t163, label %L1116, label %L1117, !prof !0
L1116:
  br label %L1106  ; arithmetic overflow
L1117:
  store i64 %t162, ptr %used_s12234
  ; [sparrow-sqlite.adb:270:10]
  ; IF statement
  ; -- evaluate condition
  %t164 = load i64, ptr %used_s12234
  %t165 = add i32 0, 0
  ; apply Long (type conversion)
  %t167 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.168 = extractvalue {ptr, ptr} %t167, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = sext i32 %a1.first.170 to i64
  %t174 = sext i32 %a1.last.172 to i64
  %t175 = sub i64 %t174, %t173
  %t176 = add i64 %t175, 1
  %t177 = icmp sgt i64 %t173, %t174
  %t178 = select i1 %t177, i64 0, i64 %t176
  %t179 = add i32 0, 1
  %t181 = sext i32 %t179 to i64
  %t182 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t178, i64 %t181)
  %t183 = extractvalue {i64, i1} %t182, 0
  %t184 = extractvalue {i64, i1} %t182, 1
  br i1 %t184, label %L1119, label %L1120, !prof !0
L1119:
  br label %L1106  ; arithmetic overflow
L1120:
  %t185 = sext i32 %t165 to i64
  %t186 = icmp sge i64 %t164, %t185
  %t187 = icmp sle i64 %t164, %t183
  %t188 = and i1 %t186, %t187
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br label %Landthen_check1123
Landthen_check1123:
  br i1 %t190, label %Landthen_right1121, label %Landthen_done1122
Landthen_right1121:
  ; [sparrow-sqlite.adb:271:22]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t192
  ; [sparrow-sqlite.adb:271:22]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  ; apply Sql (symbol)
  %t194 = load {ptr, ptr}, ptr %sql_s12230
  %a.data.195 = extractvalue {ptr, ptr} %t194, 0
  %a.bounds.196 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t202 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.203 = extractvalue {ptr, ptr} %t202, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  ; apply INTEGER (type conversion)
  %t206 = load i64, ptr %used_s12234
  %t209 = sext i32 -2147483648 to i64
  %t210 = sext i32 2147483647 to i64
  %t211 = icmp sge i64 %t206, %t209
  %t212 = icmp sle i64 %t206, %t210
  %t213 = and i1 %t211, %t212
  br i1 %t213, label %L1127, label %L1126, !prof !1
L1126:
  br label %L1106  ; bound check
L1127:
  %t214 = trunc i64 %t206 to i32
  %t216 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.205, i32 %t214)
  %t217 = extractvalue {i32, i1} %t216, 0
  %t218 = extractvalue {i32, i1} %t216, 1
  br i1 %t218, label %L1128, label %L1129, !prof !0
L1128:
  br label %L1106  ; arithmetic overflow
L1129:
  %t220 = load {ptr, ptr}, ptr %sql_s12230
  %a.bounds.221 = extractvalue {ptr, ptr} %t220, 1
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %t224 = icmp slt i32 %t217, %a1.first.198
  %t225 = icmp sgt i32 %t217, %a1.last.200
  %t226 = or i1 %t224, %t225
  %t227 = icmp slt i32 %a1.last.223, %a1.first.198
  %t228 = or i1 %t226, %t227
  %t229 = icmp sgt i32 %a1.last.223, %a1.last.200
  %t230 = or i1 %t228, %t229
  %t231 = icmp sle i32 %t217, %a1.last.223
  %t232 = and i1 %t230, %t231
  br i1 %t232, label %L1130, label %L1131, !prof !0
L1130:
  br label %L1106  ; slice bound outside array
L1131:
  %t233 = sub i32 %t217, %a1.first.198
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.195, i32 %t233  ; &A (slice'FIRST)
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t217, ptr %a1.first.addr.236
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.223, ptr %a1.last.addr.237
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.slot, 1
  %a.data.240 = extractvalue {ptr, ptr} %fat.239, 0
  %a.bounds.241 = extractvalue {ptr, ptr} %fat.239, 1
  %a1.first.addr.242 = getelementptr inbounds i32, ptr %a.bounds.241, i32 0
  %a1.first.243 = load i32, ptr %a1.first.addr.242
  %a1.last.addr.244 = getelementptr inbounds i32, ptr %a.bounds.241, i32 1
  %a1.last.245 = load i32, ptr %a1.last.addr.244
  %t246 = sext i32 %a1.first.243 to i64
  %t247 = sext i32 %a1.last.245 to i64
  %t248 = sub i64 %t247, %t246
  %t249 = add i64 %t248, 1
  %t250 = icmp sgt i64 %t246, %t247
  %t251 = select i1 %t250, i64 0, i64 %t249
  %Symbol.last = sub i64 %t251, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t251, 0
  br i1 %Symbol.none, label %L1135, label %L1132, !prof !5  ; -> loop.exit / loop.init
L1132:
  store i64 0, ptr %t193
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1133
L1133:
  %t256 = load i64, ptr %t193
  %a.elt.addr.257 = getelementptr inbounds i8, ptr %a.data.240, i64 %t256  ; &A (I)
  store ptr %a.elt.addr.257, ptr %symbol__component_s12385  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t259 = load ptr, ptr %symbol__component_s12385  ; renamed address
  %t258 = load i8, ptr %t259
  store i1 true, ptr %t260
  %t261 = add i8 0, 32
  %t262 = icmp eq i8 %t258, %t261
  %t263 = xor i1 %t262, 1
  %t264 = load i1, ptr %t260
  %t265 = and i1 %t264, %t263
  store i1 %t265, ptr %t260
  %t266 = load i1, ptr %t260
  br i1 %t266, label %L1137, label %L1136  ; try the next choice while none has matched
L1137:
  %t267 = add i8 0, 59
  %t268 = icmp eq i8 %t258, %t267
  %t269 = xor i1 %t268, 1
  %t270 = load i1, ptr %t260
  %t271 = and i1 %t270, %t269
  store i1 %t271, ptr %t260
  %t272 = load i1, ptr %t260
  br i1 %t272, label %L1138, label %L1136  ; try the next choice while none has matched
L1138:
  %t274 = icmp eq i8 %t258, 9
  %t275 = xor i1 %t274, 1
  %t276 = load i1, ptr %t260
  %t277 = and i1 %t276, %t275
  store i1 %t277, ptr %t260
  %t278 = load i1, ptr %t260
  br i1 %t278, label %L1139, label %L1136  ; try the next choice while none has matched
L1139:
  %t280 = icmp eq i8 %t258, 10
  %t281 = xor i1 %t280, 1
  %t282 = load i1, ptr %t260
  %t283 = and i1 %t282, %t281
  store i1 %t283, ptr %t260
  %t284 = load i1, ptr %t260
  br i1 %t284, label %L1140, label %L1136  ; try the next choice while none has matched
L1140:
  %t286 = icmp eq i8 %t258, 13
  %t287 = xor i1 %t286, 1
  %t288 = load i1, ptr %t260
  %t289 = and i1 %t288, %t287
  store i1 %t289, ptr %t260
  br label %L1136
L1136:
  %t290 = load i1, ptr %t260
  %t291 = xor i1 %t290, 1
  %t292 = xor i1 %t291, 1
  %t293 = zext i1 %t292 to i8
  %t294 = icmp ne i8 %t293, 0
  br i1 %t294, label %L1142, label %L1141  ; the predicate decides / the domain goes on
L1142:
  br label %L1125
L1141:
  br label %L1134
L1134:
  %t295 = icmp eq i64 %t256, %Symbol.last
  br i1 %t295, label %L1135, label %L1143  ; -> loop.exit / loop.inc
L1143:
  %t296 = add nsw i64 %t256, 1
  store i64 %t296, ptr %t193
  br label %L1133
L1135:
  br label %L1124
  ; -- the predicate decided the value before the domain ran out
L1125:
  store i8 1, ptr %t192
  br label %L1124
L1124:
  %t297 = load i8, ptr %t192
  %t298 = icmp ne i8 %t297, 0
  br label %Landthen_merge1144
Landthen_merge1144:
  br label %Landthen_done1122
Landthen_done1122:
  %t299 = phi i1 [ false, %Landthen_check1123 ], [ %t298, %Landthen_merge1144 ]
  %t300 = zext i1 %t299 to i8
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L1145, label %L1146  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1145:
  ; [sparrow-sqlite.adb:274:13]
  ; ASSIGN Code :=
  ; apply C_Finalize (function)
  %t302 = load i64, ptr %handle_s12231
  %t303 = call i32 @sparrow__sqlite__c_finalize_s2296585664(i64 %t302)
  ; bound check omitted: the operands confine the value to int
  store i32 %t303, ptr %code_s12233  ; assignment
  ; [sparrow-sqlite.adb:275:13]
  ; RAISE sparrow__sqlite__database_error
  %t305 = getelementptr [62 x i8], ptr @.str29, i64 0, i64 0
  store ptr %t305, ptr @__pending_detail  ; the next raise's message
  %t306 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t306)  ; raise statement
  unreachable
L1146:
  br label %L1118
  ; -- END IF
L1118:
  ; [sparrow-sqlite.adb:278:7]
  ; ASSIGN .Handle :=
  %t308 = getelementptr i8, ptr %into_s12229, i64 4  ; field
  %t309 = load i64, ptr %handle_s12231
  store i64 %t309, ptr %t308  ; assignment
  ; [sparrow-sqlite.adb:279:7]
  ; ASSIGN .Has_Row :=
  %t311 = getelementptr i8, ptr %into_s12229, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t311  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-sqlite.adb:282:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__finalize_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12238 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1148, label %L1147, !prof !1  ; stack extent probe
L1147:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1148
L1148:
  %this_s12237 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:283:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:285:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12237, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1150, label %L1151  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1150:
  ; [sparrow-sqlite.adb:286:10]
  ; ASSIGN Code :=
  ; apply C_Finalize (function)
  %t13 = getelementptr i8, ptr %this_s12237, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i32 @sparrow__sqlite__c_finalize_s2296585664(i64 %t14)
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %code_s12238  ; assignment
  ; [sparrow-sqlite.adb:287:10]
  ; ASSIGN .Handle :=
  %t18 = getelementptr i8, ptr %this_s12237, i64 4  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t18  ; assignment
  ; [sparrow-sqlite.adb:288:10]
  ; ASSIGN .Has_Row :=
  %t21 = getelementptr i8, ptr %this_s12237, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t21  ; assignment
  br label %L1149
L1151:
  br label %L1149
  ; -- END IF
L1149:
  ret void
}


; ============================================================
; FUNCTION Is_Prepared
  ; [sparrow-sqlite.adb:292:4]
; ============================================================
define linkonce_odr i8 @sparrow__sqlite__is_prepared_s3890650262(ptr nonnull readonly nocapture dereferenceable(13) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12239 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:292:75]
  ; RETURN from Is_Prepared
  %t6 = getelementptr i8, ptr %this_s12239, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-sqlite.adb:294:4]
; ============================================================
define linkonce_odr i64 @sparrow__sqlite__connection_s2620241201(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
entry:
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
  %this_s12241 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:294:81]
  ; RETURN from Connection
  ; apply C_Db_Handle (function)
  %t6 = getelementptr i8, ptr %this_s12241, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t8 = call i64 @sparrow__sqlite__c_db_handle_s2657558939(i64 %t7)
  ret i64 %t8
}


; ============================================================
; PROCEDURE Require_Prepared
  ; [sparrow-sqlite.adb:296:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__require_prepared_s3348092449(ptr nonnull readonly nocapture dereferenceable(13) %p0) {
entry:
  %this_s12243 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:297:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Prepared (function)
  %t6 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12243)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L1159, label %L1160  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1159:
  ; [sparrow-sqlite.adb:298:10]
  ; RAISE sparrow__sqlite__database_error
  %t11 = getelementptr [30 x i8], ptr @.str30, i64 0, i64 0
  store ptr %t11, ptr @__pending_detail  ; the next raise's message
  %t12 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L1160:
  br label %L1158
  ; -- END IF
L1158:
  ret void
}


; ============================================================
; PROCEDURE Bound
  ; [sparrow-sqlite.adb:302:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__bound_s3602526392(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) {
entry:
  %code_s12246 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1162, label %L1161, !prof !1  ; stack extent probe
L1161:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1162
L1162:
  %this_s12245 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %code_s12246
  ; [sparrow-sqlite.adb:303:7]
  ; CALL Check
  ; apply Check (procedure)
  ; apply Connection (function)
  %t6 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12245)
  %t7 = load i32, ptr %code_s12246
  %t8 = getelementptr [4 x i8], ptr @.str31, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t6, i32 %t7, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; FUNCTION Address_Of
  ; [sparrow-sqlite.adb:306:4]
; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:309:4]
; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:318:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__bind_s3050741307(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, i64 %p2) {
entry:
  %index_s12253 = alloca i32
  %value_s12254 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1184, label %L1183, !prof !1  ; stack extent probe
L1183:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1184
L1184:
  %this_s12252 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12253
  store i64 %p2, ptr %value_s12254
  ; [sparrow-sqlite.adb:319:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12252)
  ; [sparrow-sqlite.adb:320:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Int64 (function)
  %t8 = getelementptr i8, ptr %this_s12252, i64 4  ; field
  %t9 = load i64, ptr %t8  ; .Handle
  ; apply int (type conversion)
  %t10 = load i32, ptr %index_s12253, !range !10
  ; bound check omitted: the operands confine the value to int
  %t11 = load i64, ptr %value_s12254
  %t12 = call i32 @sparrow__sqlite__c_bind_int64_s2473905138(i64 %t9, i32 %t10, i64 %t11)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12252, i32 %t12)
  ret void
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:323:4]
; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:331:4]
; ============================================================
; PROCEDURE Bind_Blob
  ; [sparrow-sqlite.adb:335:4]
; ============================================================
; PROCEDURE Bind_Null
  ; [sparrow-sqlite.adb:343:4]
; ============================================================
; FUNCTION Next_Row
  ; [sparrow-sqlite.adb:348:4]
; ============================================================
define linkonce_odr i8 @sparrow__sqlite__next_row_s3890650262(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12267 = alloca i32
  %ignored_s12268 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1208, label %L1207, !prof !1  ; stack extent probe
L1207:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1208
L1208:
  %this_s12266 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:349:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:351:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12266)
  ; [sparrow-sqlite.adb:352:7]
  ; ASSIGN Code :=
  ; apply C_Step (function)
  %t7 = getelementptr i8, ptr %this_s12266, i64 4  ; field
  %t8 = load i64, ptr %t7  ; .Handle
  %t9 = call i32 @sparrow__sqlite__c_step_s2296585664(i64 %t8)
  ; bound check omitted: the operands confine the value to int
  store i32 %t9, ptr %code_s12267  ; assignment
  ; [sparrow-sqlite.adb:353:7]
  ; ASSIGN .Has_Row :=
  %t12 = getelementptr i8, ptr %this_s12266, i64 12  ; field
  %t13 = load i32, ptr %code_s12267
  %t15 = icmp eq i32 %t13, 100
  %t16 = zext i1 %t15 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t16, ptr %t12  ; assignment
  ; [sparrow-sqlite.adb:354:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = load i32, ptr %code_s12267
  %t19 = icmp ne i32 %t17, 100
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_check1212
Landthen_check1212:
  br i1 %t21, label %Landthen_right1210, label %Landthen_done1211
Landthen_right1210:
  %t22 = load i32, ptr %code_s12267
  %t24 = icmp ne i32 %t22, 101
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_merge1213
Landthen_merge1213:
  br label %Landthen_done1211
Landthen_done1211:
  %t27 = phi i1 [ false, %Landthen_check1212 ], [ %t26, %Landthen_merge1213 ]
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L1214, label %L1215  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1214:
  ; [sparrow-sqlite.adb:355:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-sqlite.adb:356:13]
  ; CONST Ignored : i32
  ; apply C_Reset (function)
  %t31 = getelementptr i8, ptr %this_s12266, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Handle
  %t33 = call i32 @sparrow__sqlite__c_reset_s2296585664(i64 %t32)
  ; bound check omitted: the operands confine the value to int
  store i32 %t33, ptr %ignored_s12268
  ; [sparrow-sqlite.adb:358:13]
  ; CALL Fail
  ; apply Fail (procedure)
  ; apply Connection (function)
  %t35 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12266)
  %t36 = load i32, ptr %code_s12267
  %t37 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd24, 1
  call void @sparrow__sqlite__fail_s3611993838(i64 %t35, i32 %t36, {ptr, ptr} %fat)
  br label %L1209
L1215:
  br label %L1209
  ; -- END IF
L1209:
  ; [sparrow-sqlite.adb:361:7]
  ; RETURN from Next_Row
  %t41 = getelementptr i8, ptr %this_s12266, i64 12  ; field
  %t42 = load i8, ptr %t41  ; .Has_Row
  ret i8 %t42
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-sqlite.adb:364:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__run_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) personality ptr @__ada_personality {
entry:
  %t6 = alloca ptr
  %t17 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1217, label %L1216, !prof !1  ; stack extent probe
L1216:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1217
L1217:
  %this_s12269 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; -- setup exception handler for statement part
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L1219
L1221:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L1220
L1219:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite.adb:365:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1223
  ; -- loop header (L1223)
L1223:
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t10 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %this_s12269)
          to label %L1226 unwind label %L1222
L1226:
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L1224, label %L1225  ; WHILE cond -> body/exit
  ; -- loop body (L1224)
L1224:
  ; -- back to loop header
  br label %L1223
  ; -- END LOOP (L1225)
L1225:
  ; [sparrow-sqlite.adb:368:7]
  ; CALL Reset
  ; apply Reset (procedure)
  invoke void @sparrow__sqlite__reset_s3348092449(ptr %this_s12269)
          to label %L1227 unwind label %L1222
L1227:
  ; -- normal exit: leave the protected frame
  br label %L1218
L1222:
  %t13 = landingpad { ptr, i32 }
          cleanup
  br label %L1221
L1220:
  ; -- EXCEPTION handler entry (L1220)
  %t14 = call i64 @__ada_current_exception()
  %t15 = ptrtoint ptr @__exc.abort to i64
  %t16 = icmp eq i64 %t14, %t15
  br i1 %t16, label %L1228, label %L1229, !prof !0
L1229:
  call void @__ada_occurrence_capture(ptr %t17)  ; the occurrence this handler handles
  ; [sparrow-sqlite.adb:371:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Prepared (function)
  %t19 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12269)
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L1231, label %L1232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1231:
  ; [sparrow-sqlite.adb:372:13]
  ; CALL Reset
  ; apply Reset (procedure)
  call void @sparrow__sqlite__reset_s3348092449(ptr %this_s12269)
  br label %L1230
L1232:
  br label %L1230
  ; -- END IF
L1230:
  ; [sparrow-sqlite.adb:374:10]
  call void @__ada_reraise_occurrence(ptr %t17)  ; the occurrence its handler handles
  unreachable
L1228:
  call void @__ada_reraise()
  unreachable
L1218:
  ret void
}


; ============================================================
; PROCEDURE Reset
  ; [sparrow-sqlite.adb:377:4]
; ============================================================
define linkonce_odr void @sparrow__sqlite__reset_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12271 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1234, label %L1233, !prof !1  ; stack extent probe
L1233:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1234
L1234:
  %this_s12270 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:378:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:380:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12270)
  ; [sparrow-sqlite.adb:381:7]
  ; ASSIGN Code :=
  ; apply C_Reset (function)
  %t7 = getelementptr i8, ptr %this_s12270, i64 4  ; field
  %t8 = load i64, ptr %t7  ; .Handle
  %t9 = call i32 @sparrow__sqlite__c_reset_s2296585664(i64 %t8)
  ; bound check omitted: the operands confine the value to int
  store i32 %t9, ptr %code_s12271  ; assignment
  ; [sparrow-sqlite.adb:382:7]
  ; CALL Check
  ; apply Check (procedure)
  ; apply Connection (function)
  %t12 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12270)
  ; apply C_Clear_Bindings (function)
  %t14 = getelementptr i8, ptr %this_s12270, i64 4  ; field
  %t15 = load i64, ptr %t14  ; .Handle
  %t16 = call i32 @sparrow__sqlite__c_clear_bindings_s2296585664(i64 %t15)
  %t17 = getelementptr [5 x i8], ptr @.str36, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t12, i32 %t16, {ptr, ptr} %fat)
  ; [sparrow-sqlite.adb:383:7]
  ; ASSIGN .Has_Row :=
  %t21 = getelementptr i8, ptr %this_s12270, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t21  ; assignment
  ret void
}


; ============================================================
; FUNCTION Column_Count
  ; [sparrow-sqlite.adb:389:4]
; ============================================================
define linkonce_odr i32 @sparrow__sqlite__column_count_s3135163928(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1236, label %L1235, !prof !1  ; stack extent probe
L1235:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1236
L1236:
  %this_s12272 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:390:7]
  ; RETURN from Column_Count
  ; [sparrow-sqlite.adb:390:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Prepared (function)
  %t6 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12272)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L1238, label %L1239  ; IF expression condition
L1238:
  ; apply NATURAL (type conversion)
  ; apply C_Column_Count (function)
  %t9 = getelementptr i8, ptr %this_s12272, i64 4  ; field
  %t10 = load i64, ptr %t9  ; .Handle
  %t11 = call i32 @sparrow__sqlite__c_column_count_s2296585664(i64 %t10)
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L1241, label %L1240, !prof !1
L1240:
  br label %L1242
L1242:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L1241:
  br label %L1243
L1243:
  br label %L1237
L1239:
  %t18 = add i32 0, 0
  br label %L1244
L1244:
  br label %L1237
L1237:
  %t19 = phi i32 [ %t11, %L1243 ], [ %t18, %L1244 ]
  ret i32 %t19
}


; ============================================================
; FUNCTION Column_Name
  ; [sparrow-sqlite.adb:392:4]
; ============================================================
; FUNCTION Readable
  ; [sparrow-sqlite.adb:396:4]
; ============================================================
define linkonce_odr i8 @sparrow__sqlite__readable_s4233086201(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12277 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1253, label %L1252, !prof !1  ; stack extent probe
L1252:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1253
L1253:
  %this_s12276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12277
  ; [sparrow-sqlite.adb:397:20]
  ; RETURN from Readable
  %t6 = getelementptr i8, ptr %this_s12276, i64 12  ; field
  %t7 = load i8, ptr %t6  ; .Has_Row
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check1256
Landthen_check1256:
  br i1 %t8, label %Landthen_right1254, label %Landthen_done1255
Landthen_right1254:
  %t9 = load i32, ptr %column_s12277, !range !10
  ; apply Column_Count (function)
  %t11 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %this_s12276)
  %t12 = icmp sle i32 %t9, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_merge1257
Landthen_merge1257:
  br label %Landthen_done1255
Landthen_done1255:
  %t15 = phi i1 [ false, %Landthen_check1256 ], [ %t14, %Landthen_merge1257 ]
  %t16 = zext i1 %t15 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t16
}


; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:399:4]
; ============================================================
; FUNCTION Copy
  ; [sparrow-sqlite.adb:403:4]
; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:414:4]
; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:425:4]
; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:440:4]
; ============================================================
define linkonce_odr i64 @sparrow__sqlite__integer_value_s2463450523(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12293 = alloca i32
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
  %this_s12292 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12293
  ; [sparrow-sqlite.adb:441:7]
  ; RETURN from Integer_Value
  ; [sparrow-sqlite.adb:441:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12293, !range !10
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12292, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L1297, label %L1298  ; IF expression condition
L1297:
  ; apply C_Column_Int64 (function)
  %t10 = getelementptr i8, ptr %this_s12292, i64 4  ; field
  %t11 = load i64, ptr %t10  ; .Handle
  ; apply int (type conversion)
  %t12 = load i32, ptr %column_s12293, !range !10
  %t13 = add i32 0, 1
  %t15 = sub nsw i32 %t12, %t13  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t16 = call i64 @sparrow__sqlite__c_column_int64_s3433716113(i64 %t11, i32 %t15)
  br label %L1299
L1299:
  br label %L1296
L1298:
  %t17 = add i32 0, 0
  %t18 = sext i32 %t17 to i64
  br label %L1300
L1300:
  br label %L1296
L1296:
  %t19 = phi i64 [ %t16, %L1299 ], [ %t18, %L1300 ]
  ret i64 %t19
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:443:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:446:4]
; ============================================================
; FUNCTION Column_Index
  ; [sparrow-sqlite.adb:451:4]
; ============================================================
; FUNCTION Named
  ; [sparrow-sqlite.adb:461:4]
; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:470:4]
; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:471:4]
; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:472:4]
; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:473:4]
; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:475:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:477:4]
; ============================================================
; FUNCTION Number
  ; [sparrow-sqlite.adb:483:4]
; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:485:4]
; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:486:4]
; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:487:4]
; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:488:4]
; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:490:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:491:4]
; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:493:4]
; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:494:4]
; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:495:4]
; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:496:4]
; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:498:4]
; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:500:4]
; ============================================================
; FUNCTION Has_Element
  ; [sparrow-sqlite.adb:503:4]
; ============================================================
; FUNCTION First
  ; [sparrow-sqlite.adb:505:4]
; ============================================================
; FUNCTION Next
  ; [sparrow-sqlite.adb:508:4]
; ============================================================
; FUNCTION Rows
  ; [sparrow-sqlite.adb:516:4]
; Package body elaboration
define linkonce_odr void @sparrow__sqlite___elab() nounwind uwtable {
entry:
  %t20 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; elaborate Default_Options
  %t6 = getelementptr i8, ptr @sparrow__sqlite__default_options, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  store i8 2, ptr %t7
  %t9 = getelementptr i8, ptr %t6, i64 1  ; field
  %t10 = add i64 0, 5000
  store i64 %t10, ptr %t9
  %t11 = getelementptr i8, ptr %t6, i64 9  ; field
  store i8 1, ptr %t11
  %t13 = getelementptr i8, ptr %t6, i64 10  ; field
  store i8 1, ptr %t13
  ; controlled Statement_View__COLLECTION
  ; elaborate Transient
  ; apply To_Address (function)
  %t15 = add i32 0, 1
  %t18 = sub nsw i32 0, %t15  ; wrapping here is erroneous or impossible
  %t19 = sext i32 %t18 to i64
  store i64 %t19, ptr %t20  ; UC src
  %t21 = load i64, ptr %t20  ; UC dst
  store i64 %t21, ptr @sparrow__sqlite__transient
  ; elaborate Nothing
  store i8 0, ptr @sparrow__sqlite__nothing
  store i1 true, ptr @sparrow__sqlite__open_s2486627676.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__sqlite__close_s3041807513.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__sqlite__finalize_s3041807513.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__sqlite__is_open_s4085612568.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__sqlite__run_script_s2731006163.elab  ; Run_Script body elaborated
  store i1 true, ptr @sparrow__sqlite__begin_transaction_s2972845642.elab  ; Begin_Transaction body elaborated
  store i1 true, ptr @sparrow__sqlite__commit_s3041807513.elab  ; Commit body elaborated
  store i1 true, ptr @sparrow__sqlite__rollback_s3041807513.elab  ; Rollback body elaborated
  store i1 true, ptr @sparrow__sqlite__last_insert_id_s2850319224.elab  ; Last_Insert_Id body elaborated
  store i1 true, ptr @sparrow__sqlite__changes_s2875188582.elab  ; Changes body elaborated
  store i1 true, ptr @sparrow__sqlite__prepare_s3728226305.elab  ; Prepare body elaborated
  store i1 true, ptr @sparrow__sqlite__finalize_s3348092449.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__sqlite__is_prepared_s3890650262.elab  ; Is_Prepared body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_s4090000978.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_s3050741307.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_s3838589300.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_s4181353113.elab  ; Bind body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_blob_s2316781624.elab  ; Bind_Blob body elaborated
  store i1 true, ptr @sparrow__sqlite__bind_null_s3895326050.elab  ; Bind_Null body elaborated
  store i1 true, ptr @sparrow__sqlite__next_row_s3890650262.elab  ; Next_Row body elaborated
  store i1 true, ptr @sparrow__sqlite__run_s3348092449.elab  ; Run body elaborated
  store i1 true, ptr @sparrow__sqlite__reset_s3348092449.elab  ; Reset body elaborated
  store i1 true, ptr @sparrow__sqlite__column_count_s3135163928.elab  ; Column_Count body elaborated
  store i1 true, ptr @sparrow__sqlite__column_name_s3719727128.elab  ; Column_Name body elaborated
  store i1 true, ptr @sparrow__sqlite__is_null_s4233086201.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__sqlite__bytes_s3719727128.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__sqlite__text_s2638541554.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__sqlite__integer_value_s2463450523.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__float_value_s3679451924.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__boolean_value_s4233086201.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__column_index_s3018344464.elab  ; Column_Index body elaborated
  store i1 true, ptr @sparrow__sqlite__is_null_s2722288526.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__sqlite__text_s3829127511.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__sqlite__bytes_s3067636079.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__sqlite__integer_value_s3206698014.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__float_value_s3569268813.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__boolean_value_s2722288526.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__number_s4114185721.elab  ; Number body elaborated
  store i1 true, ptr @sparrow__sqlite__is_null_s3628469563.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__sqlite__text_s2861639120.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__sqlite__bytes_s3582564410.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__sqlite__integer_value_s3938832477.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__float_value_s2468709578.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__boolean_value_s3628469563.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__is_null_s4285596608.elab  ; Is_Null body elaborated
  store i1 true, ptr @sparrow__sqlite__text_s3354798917.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__sqlite__bytes_s2619251257.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__sqlite__integer_value_s4182419616.elab  ; Integer_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__float_value_s2251861779.elab  ; Float_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__boolean_value_s4285596608.elab  ; Boolean_Value body elaborated
  store i1 true, ptr @sparrow__sqlite__has_element_s2714326755.elab  ; Has_Element body elaborated
  store i1 true, ptr @sparrow__sqlite__first_s3638731551.elab  ; First body elaborated
  store i1 true, ptr @sparrow__sqlite__next_s4102402502.elab  ; Next body elaborated
  store i1 true, ptr @sparrow__sqlite__rows_s3022592642.elab  ; Rows body elaborated
  store i1 true, ptr @sparrow__sqlite.elab  ; Sqlite body elaborated
  ret void
}


define void @sparrow__sqlite___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1448
L1450:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1449
L1448:
  br label %L1452
L1452:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L1453 [ i32 1, label %L1454 ]
L1454:
  store i32 0, ptr %t1
  br label %L1455
L1455:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__sqlite__statement_view__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L1456, label %L1457
L1456:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__sqlite__statement.finalize(ptr %t10)
          to label %L1458 unwind label %L1451
L1458:
  br label %L1455
L1457:
  br label %L1452
L1451:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L1450
L1449:
  store i8 1, ptr @__finalize_failed
  br label %L1452
L1453:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L1459, label %L1460, !prof !0
L1459:
  br label %L1461
L1461:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L1460:
  ret void
}

; String constants
@sparrow__sqlite.elab = linkonce_odr global i1 false
@sparrow__sqlite__open_s2486627676.elab = linkonce_odr global i1 false
@sparrow__sqlite__close_s3041807513.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_open_s4085612568.elab = linkonce_odr global i1 false
@sparrow__sqlite__run_script_s2731006163.elab = linkonce_odr global i1 false
@sparrow__sqlite__begin_transaction_s2972845642.elab = linkonce_odr global i1 false
@sparrow__sqlite__commit_s3041807513.elab = linkonce_odr global i1 false
@sparrow__sqlite__rollback_s3041807513.elab = linkonce_odr global i1 false
@sparrow__sqlite__last_insert_id_s2850319224.elab = linkonce_odr global i1 false
@sparrow__sqlite__changes_s2875188582.elab = linkonce_odr global i1 false
@sparrow__sqlite__prepare_s3728226305.elab = linkonce_odr global i1 false
@sparrow__sqlite__finalize_s3348092449.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_prepared_s3890650262.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_s4090000978.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_s3050741307.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_s3838589300.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_s4181353113.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_blob_s2316781624.elab = linkonce_odr global i1 false
@sparrow__sqlite__bind_null_s3895326050.elab = linkonce_odr global i1 false
@sparrow__sqlite__next_row_s3890650262.elab = linkonce_odr global i1 false
@sparrow__sqlite__run_s3348092449.elab = linkonce_odr global i1 false
@sparrow__sqlite__reset_s3348092449.elab = linkonce_odr global i1 false
@sparrow__sqlite__column_count_s3135163928.elab = linkonce_odr global i1 false
@sparrow__sqlite__column_name_s3719727128.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_null_s4233086201.elab = linkonce_odr global i1 false
@sparrow__sqlite__text_s2638541554.elab = linkonce_odr global i1 false
@sparrow__sqlite__bytes_s3719727128.elab = linkonce_odr global i1 false
@sparrow__sqlite__integer_value_s2463450523.elab = linkonce_odr global i1 false
@sparrow__sqlite__float_value_s3679451924.elab = linkonce_odr global i1 false
@sparrow__sqlite__boolean_value_s4233086201.elab = linkonce_odr global i1 false
@sparrow__sqlite__column_index_s3018344464.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_null_s2722288526.elab = linkonce_odr global i1 false
@sparrow__sqlite__text_s3829127511.elab = linkonce_odr global i1 false
@sparrow__sqlite__bytes_s3067636079.elab = linkonce_odr global i1 false
@sparrow__sqlite__integer_value_s3206698014.elab = linkonce_odr global i1 false
@sparrow__sqlite__float_value_s3569268813.elab = linkonce_odr global i1 false
@sparrow__sqlite__boolean_value_s2722288526.elab = linkonce_odr global i1 false
@sparrow__sqlite__number_s4114185721.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_null_s3628469563.elab = linkonce_odr global i1 false
@sparrow__sqlite__text_s2861639120.elab = linkonce_odr global i1 false
@sparrow__sqlite__bytes_s3582564410.elab = linkonce_odr global i1 false
@sparrow__sqlite__integer_value_s3938832477.elab = linkonce_odr global i1 false
@sparrow__sqlite__float_value_s2468709578.elab = linkonce_odr global i1 false
@sparrow__sqlite__boolean_value_s3628469563.elab = linkonce_odr global i1 false
@sparrow__sqlite__is_null_s4285596608.elab = linkonce_odr global i1 false
@sparrow__sqlite__text_s3354798917.elab = linkonce_odr global i1 false
@sparrow__sqlite__bytes_s2619251257.elab = linkonce_odr global i1 false
@sparrow__sqlite__integer_value_s4182419616.elab = linkonce_odr global i1 false
@sparrow__sqlite__float_value_s2251861779.elab = linkonce_odr global i1 false
@sparrow__sqlite__boolean_value_s4285596608.elab = linkonce_odr global i1 false
@sparrow__sqlite__has_element_s2714326755.elab = linkonce_odr global i1 false
@sparrow__sqlite__rows_s3022592642.elab = linkonce_odr global i1 false
@sparrow__sqlite__finalize_s3041807513.elab = linkonce_odr global i1 false
@sparrow__sqlite__first_s3638731551.elab = linkonce_odr global i1 false
@sparrow__sqlite__next_s4102402502.elab = linkonce_odr global i1 false
@.str7 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [25 x i8] c"the database is not open\00", align 2
@.str20 = private unnamed_addr constant [37 x i8] c"SQL text cannot hold a NUL character\00", align 2
@.str21 = private unnamed_addr constant [6 x i8] c"script", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [15 x i8] c"BEGIN IMMEDIATE", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [5 x i8] c"BEGIN", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [6 x i8] c"COMMIT", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [8 x i8] c"ROLLBACK", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [16 x i8] c"prepare: no SQL\00", align 2
@.str27 = private unnamed_addr constant [7 x i8] c"prepare", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [36 x i8] c"prepare: the SQL holds no statement\00", align 2
@.str29 = private unnamed_addr constant [62 x i8] c"prepare: one statement at a time (use Run_Script for several)\00", align 2
@.str30 = private unnamed_addr constant [30 x i8] c"the statement is not prepared\00", align 2
@.str31 = private unnamed_addr constant [4 x i8] c"bind", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [4 x i8] c"step", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [5 x i8] c"reset", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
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
  br label %L1480
L1482:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1481
L1480:
  invoke void @sparrow__sqlite__finalize_s3348092449(ptr %t1)
          to label %L1484 unwind label %L1483
L1484:
  br label %L1485
L1483:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1482
L1481:
  store i8 1, ptr @__finalize_failed
  br label %L1485
L1485:
  ret void
}

declare void @sparrow__migrations__check_order_s2291904442({ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__migrations__version_s3971421031(ptr nonnull readonly dereferenceable(20))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__migrations__sql_s3075684652(ptr nonnull readonly dereferenceable(20))  ; SEPARATE-boundary callee
@sparrow__migrations__no_steps = external global [1 x i8]  ; SEPARATE-boundary data
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 3}
!9 = !{i8 0, i8 -128}
!10 = !{i32 1, i32 -2147483648}
