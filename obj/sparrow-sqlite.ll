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
declare i32 @nanosleep (ptr, ptr)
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
declare i64 @llvm.fptosi.sat.i64.f64 (double)
declare double @llvm.fabs.f64 (double)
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
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
@__exc.tasking_error    = linkonce_odr constant [14 x i8] c"TASKING_ERROR\00"
@__exc.abort            = linkonce_odr constant [6 x i8] c"ABORT\00"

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

; every wait in the runtime is given an absolute deadline in the
; microseconds of __ada_rt_now_us, 9223372036854775807 for none; this
; is the one place a relative delay becomes one
define linkonce_odr i64 @__ada_deadline(i64 %us) nounwind {
  %now = call i64 @__ada_rt_now_us()
  %at = add i64 %now, %us
  ret i64 %at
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

define linkonce_odr void @__ada_task_signal(ptr %tcb) nounwind {
  %wp = getelementptr i8, ptr %tcb, i64 24  ; Task_Control_Block.WAKE_WORD
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %_bump = atomicrmw add ptr %wp, i32 1 seq_cst
  call void @__ada_wake_word(ptr %wp, ptr %pp)
  ret void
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

; ---- Integer'IMAGE and Modular'IMAGE: a sign or a leading blank, then the digits ----
define linkonce_odr {ptr, ptr} @__ada_integer_image(i64 %val) uwtable {
entry:
  %buf = call ptr @__ada_sec_stack_alloc(i64 24)
  %neg = icmp slt i64 %val, 0
  %negated = sub i64 0, %val
  %mag = select i1 %neg, i64 %negated, i64 %val  ; magnitude, read unsigned
  br label %digit
digit:
  %rest = phi i64 [ %mag, %entry ], [ %quotient, %digit ]
  %above = phi i64 [ 24, %entry ], [ %at, %digit ]
  %at = sub i64 %above, 1
  %digit_value = urem i64 %rest, 10
  %quotient = udiv i64 %rest, 10
  %digit_byte = trunc i64 %digit_value to i8
  %digit_char = add i8 %digit_byte, 48  ; '0'
  %digit_slot = getelementptr inbounds i8, ptr %buf, i64 %at
  store i8 %digit_char, ptr %digit_slot
  %last_digit = icmp eq i64 %quotient, 0
  br i1 %last_digit, label %sign, label %digit
sign:
  %start_at = sub i64 %at, 1
  %sign_char = select i1 %neg, i8 45, i8 32  ; '-' or ' '
  %start = getelementptr inbounds i8, ptr %buf, i64 %start_at
  store i8 %sign_char, ptr %start
  %len64 = sub i64 24, %start_at
  %len_bt = trunc i64 %len64 to i32
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len_bt, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %start, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

@sparrow__sqlite.dl.file.0 = linkonce_odr constant [16 x i8] c"libsqlite3.so.0\00"
@sparrow__sqlite.dl.file.1 = linkonce_odr constant [14 x i8] c"libsqlite3.so\00"
@sparrow__sqlite.dl.file.2 = linkonce_odr constant [12 x i8] c"sqlite3.dll\00"
@sparrow__sqlite.dl.file.3 = linkonce_odr constant [17 x i8] c"libsqlite3.dylib\00"
@sparrow__sqlite.dl.spelled = linkonce_odr constant [62 x i8] c"libsqlite3.so.0, libsqlite3.so, sqlite3.dll, libsqlite3.dylib\00"
@sparrow__sqlite.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__sqlite.dl.file.0, ptr @sparrow__sqlite.dl.file.1, ptr @sparrow__sqlite.dl.file.2, ptr @sparrow__sqlite.dl.file.3]
@sparrow__sqlite.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__sqlite.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__sqlite.dl.files, ptr @sparrow__sqlite.dl.handles, ptr null, ptr @sparrow__sqlite.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__sqlite__c_open_raw_s3805691207.name = linkonce_odr constant [16 x i8] c"sqlite3_open_v2\00"
@sparrow__sqlite__c_open_raw_s3805691207.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_open_raw_s3805691207(i64 %p0, ptr %p1, i32 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_open_raw_s3805691207.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_open_raw_s3805691207.name, ptr @sparrow__sqlite__c_open_raw_s3805691207.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, ptr %p1, i32 %p2, i64 %p3)
  ret i32 %result
}

@sparrow__sqlite__c_exec_raw_s2332770316.name = linkonce_odr constant [13 x i8] c"sqlite3_exec\00"
@sparrow__sqlite__c_exec_raw_s2332770316.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_exec_raw_s2332770316(i64 %p0, i64 %p1, i64 %p2, i64 %p3, ptr %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_exec_raw_s2332770316.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_exec_raw_s2332770316.name, ptr @sparrow__sqlite__c_exec_raw_s2332770316.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, ptr %p4)
  ret i32 %result
}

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

@sparrow__sqlite__c_close_s2296585664.name = linkonce_odr constant [17 x i8] c"sqlite3_close_v2\00"
@sparrow__sqlite__c_close_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_close_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_close_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_close_s2296585664.name, ptr @sparrow__sqlite__c_close_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__sqlite__c_extended_result_codes_s2227016965.name = linkonce_odr constant [30 x i8] c"sqlite3_extended_result_codes\00"
@sparrow__sqlite__c_extended_result_codes_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_extended_result_codes_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_extended_result_codes_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_extended_result_codes_s2227016965.name, ptr @sparrow__sqlite__c_extended_result_codes_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__sqlite__c_busy_timeout_s2227016965.name = linkonce_odr constant [21 x i8] c"sqlite3_busy_timeout\00"
@sparrow__sqlite__c_busy_timeout_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_busy_timeout_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_busy_timeout_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_busy_timeout_s2227016965.name, ptr @sparrow__sqlite__c_busy_timeout_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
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

@sparrow__sqlite__c_last_insert_rowid_s2753186516.name = linkonce_odr constant [26 x i8] c"sqlite3_last_insert_rowid\00"
@sparrow__sqlite__c_last_insert_rowid_s2753186516.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_last_insert_rowid_s2753186516(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_last_insert_rowid_s2753186516.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_last_insert_rowid_s2753186516.name, ptr @sparrow__sqlite__c_last_insert_rowid_s2753186516.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__sqlite__c_changes_s2296585664.name = linkonce_odr constant [16 x i8] c"sqlite3_changes\00"
@sparrow__sqlite__c_changes_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_changes_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_changes_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_changes_s2296585664.name, ptr @sparrow__sqlite__c_changes_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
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

@sparrow__sqlite__c_bind_text_s3663057812.name = linkonce_odr constant [18 x i8] c"sqlite3_bind_text\00"
@sparrow__sqlite__c_bind_text_s3663057812.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_bind_text_s3663057812(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_bind_text_s3663057812.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_bind_text_s3663057812.name, ptr @sparrow__sqlite__c_bind_text_s3663057812.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i64 %p4)
  ret i32 %result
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

@sparrow__sqlite__c_bind_double_s2436562572.name = linkonce_odr constant [20 x i8] c"sqlite3_bind_double\00"
@sparrow__sqlite__c_bind_double_s2436562572.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_bind_double_s2436562572(i64 %p0, i32 %p1, double %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_bind_double_s2436562572.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_bind_double_s2436562572.name, ptr @sparrow__sqlite__c_bind_double_s2436562572.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, double %p2)
  ret i32 %result
}

@sparrow__sqlite__c_bind_blob_s3663057812.name = linkonce_odr constant [18 x i8] c"sqlite3_bind_blob\00"
@sparrow__sqlite__c_bind_blob_s3663057812.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_bind_blob_s3663057812(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_bind_blob_s3663057812.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_bind_blob_s3663057812.name, ptr @sparrow__sqlite__c_bind_blob_s3663057812.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1, i64 %p2, i32 %p3, i64 %p4)
  ret i32 %result
}

@sparrow__sqlite__c_bind_null_s2227016965.name = linkonce_odr constant [18 x i8] c"sqlite3_bind_null\00"
@sparrow__sqlite__c_bind_null_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_bind_null_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_bind_null_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_bind_null_s2227016965.name, ptr @sparrow__sqlite__c_bind_null_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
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

@sparrow__sqlite__c_column_name_s3292390774.name = linkonce_odr constant [20 x i8] c"sqlite3_column_name\00"
@sparrow__sqlite__c_column_name_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_column_name_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_name_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_name_s3292390774.name, ptr @sparrow__sqlite__c_column_name_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__sqlite__c_column_type_s2227016965.name = linkonce_odr constant [20 x i8] c"sqlite3_column_type\00"
@sparrow__sqlite__c_column_type_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_column_type_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_type_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_type_s2227016965.name, ptr @sparrow__sqlite__c_column_type_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__sqlite__c_column_blob_s3292390774.name = linkonce_odr constant [20 x i8] c"sqlite3_column_blob\00"
@sparrow__sqlite__c_column_blob_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_column_blob_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_blob_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_blob_s3292390774.name, ptr @sparrow__sqlite__c_column_blob_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__sqlite__c_column_bytes_s2227016965.name = linkonce_odr constant [21 x i8] c"sqlite3_column_bytes\00"
@sparrow__sqlite__c_column_bytes_s2227016965.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__sqlite__c_column_bytes_s2227016965(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_bytes_s2227016965.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_bytes_s2227016965.name, ptr @sparrow__sqlite__c_column_bytes_s2227016965.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i32 %p1)
  ret i32 %result
}

@sparrow__sqlite__c_column_text_s3292390774.name = linkonce_odr constant [20 x i8] c"sqlite3_column_text\00"
@sparrow__sqlite__c_column_text_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__sqlite__c_column_text_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_text_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_text_s3292390774.name, ptr @sparrow__sqlite__c_column_text_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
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

@sparrow__sqlite__c_column_double_s3497875633.name = linkonce_odr constant [22 x i8] c"sqlite3_column_double\00"
@sparrow__sqlite__c_column_double_s3497875633.entry = linkonce_odr global ptr null, align 8
define linkonce_odr double @sparrow__sqlite__c_column_double_s3497875633(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__sqlite__c_column_double_s3497875633.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__sqlite.dl, ptr @sparrow__sqlite__c_column_double_s3497875633.name, ptr @sparrow__sqlite__c_column_double_s3497875633.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call double %target(i64 %p0, i32 %p1)
  ret double %result
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__sqlite__database_error = linkonce_odr constant [30 x i8] c"SPARROW.SQLITE.DATABASE_ERROR\00"
@__exc.sparrow__sqlite__constraint_violation = linkonce_odr constant [36 x i8] c"SPARROW.SQLITE.CONSTRAINT_VIOLATION\00"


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

  ; [sparrow-sqlite.ads:44:4]
  ; CONST Default_Options : ptr
@sparrow__sqlite__default_options = global [11 x i8] zeroinitializer, align 8
  ; [sparrow-sqlite.ads:46:4]
  ; CONST In_Memory : {ptr, ptr}
@sparrow__sqlite__in_memory.data = linkonce_odr constant [8 x i8] c":memory:"
@sparrow__sqlite__in_memory.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 8 }
@sparrow__sqlite__in_memory = linkonce_odr constant {ptr, ptr} { ptr @sparrow__sqlite__in_memory.data, ptr @sparrow__sqlite__in_memory.bounds }
  ; [sparrow-sqlite.ads:176:4]
  ; VAR Statement_View__COLLECTION : ptr
@sparrow__sqlite__statement_view__collection = global ptr null, align 8
  ; [sparrow-sqlite.adb:14:4]
  ; CONST SQLITE_OK : i32
  ; [sparrow-sqlite.adb:15:4]
  ; CONST SQLITE_BUSY : i32
  ; [sparrow-sqlite.adb:16:4]
  ; CONST SQLITE_CONSTRAINT : i32
  ; [sparrow-sqlite.adb:17:4]
  ; CONST SQLITE_ROW : i32
  ; [sparrow-sqlite.adb:18:4]
  ; CONST SQLITE_DONE : i32
  ; [sparrow-sqlite.adb:20:4]
  ; CONST SQLITE_OPEN_READONLY : i32
  ; [sparrow-sqlite.adb:21:4]
  ; CONST SQLITE_OPEN_READWRITE : i32
  ; [sparrow-sqlite.adb:22:4]
  ; CONST SQLITE_OPEN_CREATE : i32
  ; [sparrow-sqlite.adb:23:4]
  ; CONST SQLITE_OPEN_URI : i32
  ; [sparrow-sqlite.adb:24:4]
  ; CONST SQLITE_PREPARE_PERSISTENT : i32
  ; [sparrow-sqlite.adb:26:4]
  ; CONST SQLITE_NULL : i32
  ; [sparrow-sqlite.adb:31:4]
  ; CONST Transient : i64
@sparrow__sqlite__transient = global i64 0

; ============================================================
; FUNCTION C_Open
  ; [sparrow-sqlite.adb:36:4]
; ============================================================
define i32 @sparrow__sqlite__c_open_s4144502549({ptr, ptr} %p0, ptr %p1, i32 %p2, i64 %p3, i32 %__level, i32 %__level_p1) {
entry:
  %file_s12155 = alloca {ptr, ptr}
  %handle_s12156.level = alloca i32  ; the actual's accessibility level
  %handle_s12156 = alloca ptr
  %flags_s12157 = alloca i32
  %vfs_s12158 = alloca i64
  %file_bytes_s12159 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store {ptr, ptr} %p0, ptr %file_s12155
  store i32 %__level_p1, ptr %handle_s12156.level  ; the level the caller passed
  store ptr %p1, ptr %handle_s12156
  store i32 %p2, ptr %flags_s12157
  store i64 %p3, ptr %vfs_s12158
  ; [sparrow-sqlite.adb:37:7]
  ; CONST File_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %file_s12155
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L4, label %L3, !prof !1  ; stack extent probe
L3:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L4
L4:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %file_bytes_s12159
  ; [sparrow-sqlite.adb:39:7]
  ; RETURN from C_Open
  ; apply C_Open_Raw (function)
  %t30 = load {ptr, ptr}, ptr %file_bytes_s12159
  %a.data.31 = extractvalue {ptr, ptr} %t30, 0
  %t29 = ptrtoint ptr %a.data.31 to i64  ; 'ADDRESS (array data)
  %t32 = load ptr, ptr %handle_s12156
  %t33 = load i32, ptr %flags_s12157
  %t34 = load i64, ptr %vfs_s12158
  %t35 = call i32 @sparrow__sqlite__c_open_raw_s3805691207(i64 %t29, ptr %t32, i32 %t33, i64 %t34)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t35
}


; ============================================================
; FUNCTION C_Exec
  ; [sparrow-sqlite.adb:49:4]
; ============================================================
define i32 @sparrow__sqlite__c_exec_s3431421382(i64 %p0, {ptr, ptr} %p1, i64 %p2, i64 %p3, ptr %p4, i32 %__level, i32 %__level_p4) {
entry:
  %handle_s12165 = alloca i64
  %sql_s12166 = alloca {ptr, ptr}
  %callback_s12167 = alloca i64
  %argument_s12168 = alloca i64
  %error_s12169.level = alloca i32  ; the actual's accessibility level
  %error_s12169 = alloca ptr
  %sql_bytes_s12170 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L6, label %L5, !prof !1  ; stack extent probe
L5:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L6
L6:
  store i64 %p0, ptr %handle_s12165
  store {ptr, ptr} %p1, ptr %sql_s12166
  store i64 %p2, ptr %callback_s12167
  store i64 %p3, ptr %argument_s12168
  store i32 %__level_p4, ptr %error_s12169.level  ; the level the caller passed
  store ptr %p4, ptr %error_s12169
  ; [sparrow-sqlite.adb:50:7]
  ; CONST Sql_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %sql_s12166
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %stack.now.18 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.19 = ptrtoint ptr %stack.now.18 to i64
  %frame.reaches = sub i64 %stack.now.addr.19, %t17  ; where this frame reaches
  %stack.floor.21 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.22 = icmp ugt i64 %frame.reaches, %stack.floor.21
  br i1 %stack.fits.22, label %L8, label %L7, !prof !1  ; stack extent probe
L7:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L8
L8:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %sql_bytes_s12170
  ; [sparrow-sqlite.adb:52:7]
  ; RETURN from C_Exec
  ; apply C_Exec_Raw (function)
  %t29 = load i64, ptr %handle_s12165
  %t31 = load {ptr, ptr}, ptr %sql_bytes_s12170
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = load i64, ptr %callback_s12167
  %t34 = load i64, ptr %argument_s12168
  %t35 = load ptr, ptr %error_s12169
  %t36 = call i32 @sparrow__sqlite__c_exec_raw_s2332770316(i64 %t29, i64 %t30, i64 %t33, i64 %t34, ptr %t35)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t36
}

  ; [sparrow-sqlite.adb:117:4]
  ; CONST Nothing : i8
@sparrow__sqlite__nothing = global i8 0, align 2

; ============================================================
; FUNCTION Has_Nul
  ; [sparrow-sqlite.adb:119:4]
; ============================================================
define i8 @sparrow__sqlite__has_nul_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12197 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12358 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12197
  ; [sparrow-sqlite.adb:119:53]
  ; RETURN from Has_Nul
  ; [sparrow-sqlite.adb:119:53]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t6
  ; [sparrow-sqlite.adb:119:53]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12197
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
  br i1 %Symbol.none, label %L16, label %L13, !prof !5  ; -> loop.exit / loop.init
L13:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L14
L14:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12358  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12358  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L18, label %L17  ; the predicate decides / the domain goes on
L18:
  br label %L12
L17:
  br label %L15
L15:
  %t33 = icmp eq i64 %t25, %Symbol.last
  br i1 %t33, label %L16, label %L19  ; -> loop.exit / loop.inc
L19:
  %t34 = add nsw i64 %t25, 1
  store i64 %t34, ptr %t7
  br label %L14
L16:
  br label %L11
  ; -- the predicate decided the value before the domain ran out
L12:
  store i8 1, ptr %t6
  br label %L11
L11:
  %t35 = load i8, ptr %t6
  ret i8 %t35
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-sqlite.adb:122:4]
; ============================================================
define void @sparrow__sqlite__fail_s3611993838(i64 %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %handle_s12201 = alloca i64
  %code_s12202 = alloca i32
  %what_s12203 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %message_s12204 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L21, label %L20, !prof !1  ; stack extent probe
L20:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L21
L21:
  store i64 %p0, ptr %handle_s12201
  store i32 %p1, ptr %code_s12202
  store {ptr, ptr} %p2, ptr %what_s12203
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:123:7]
  ; CONST Message : {ptr, ptr}
  ; [sparrow-sqlite.adb:124:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t7 = load i64, ptr %handle_s12201
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L23, label %L24  ; IF expression condition
L23:
  ; apply From_C (function)
  ; apply C_Errmsg (function)
  %t12 = load i64, ptr %handle_s12201
  %t13 = call i64 @sparrow__sqlite__c_errmsg_s2657558939(i64 %t12)
  %t14 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t13)
  br label %L25
L25:
  br label %L22
L24:
  ; apply From_C (function)
  ; apply C_Errstr (function)
  %t15 = load i32, ptr %code_s12202
  %t16 = call i64 @sparrow__sqlite__c_errstr_s2832343818(i32 %t15)
  %t17 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t16)
  br label %L26
L26:
  br label %L22
L22:
  %t18 = phi {ptr, ptr} [ %t14, %L25 ], [ %t17, %L26 ]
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
  br i1 %stack.fits.35, label %L28, label %L27, !prof !1  ; stack extent probe
L27:
  call void @__ada_stack_check(i64 %t30)  ; storage exhaustion check
  br label %L28
L28:
  %t36 = alloca i8, i64 %t30, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t36)
  call void @llvm.memcpy.p0.p0.i64(ptr %t36, ptr %a.data, i64 %t30, i1 false)
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.38
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.39
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %message_s12204
  ; [sparrow-sqlite.adb:126:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = load i32, ptr %code_s12202
  %t43 = add i32 0, 256
  %t44 = and i32 %t42, 255  ; mod a power of two
  %t46 = icmp eq i32 %t44, 19
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L30, label %L31  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L30:
  ; [sparrow-sqlite.adb:127:10]
  ; RAISE sparrow__sqlite__constraint_violation
  ; apply To_String (function)
  %t49 = load {ptr, ptr}, ptr %what_s12203
  %t50 = getelementptr [2 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.51 = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat.52 = insertvalue {ptr, ptr} %fat.data.51, ptr @.bnd1, 1
  %t53 = load {ptr, ptr}, ptr %message_s12204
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
  br i1 %t105, label %L32, label %L33, !prof !0
L32:
  br label %L34
L34:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t106)  ; catenation result upper bound exceeds index subtype
  unreachable
L33:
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
L31:
  br label %L29
  ; -- END IF
L29:
  ; [sparrow-sqlite.adb:129:7]
  ; RAISE sparrow__sqlite__database_error
  ; apply To_String (function)
  %t120 = load {ptr, ptr}, ptr %what_s12203
  %t121 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.122 = insertvalue {ptr, ptr} undef, ptr %t121, 0
  %fat.123 = insertvalue {ptr, ptr} %fat.data.122, ptr @.bnd2, 1
  %t124 = load {ptr, ptr}, ptr %message_s12204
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
  br i1 %t176, label %L35, label %L36, !prof !0
L35:
  br label %L34  ; catenation result upper bound exceeds index subtype
L36:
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
  ; [sparrow-sqlite.adb:132:4]
; ============================================================
define void @sparrow__sqlite__check_s3611993838(i64 %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %handle_s12206 = alloca i64
  %code_s12207 = alloca i32
  %what_s12208 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L38, label %L37, !prof !1  ; stack extent probe
L37:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L38
L38:
  store i64 %p0, ptr %handle_s12206
  store i32 %p1, ptr %code_s12207
  store {ptr, ptr} %p2, ptr %what_s12208
  ; [sparrow-sqlite.adb:133:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %code_s12207
  %t7 = icmp ne i32 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L40, label %L41  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L40:
  ; [sparrow-sqlite.adb:134:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t10 = load i64, ptr %handle_s12206
  %t11 = load i32, ptr %code_s12207
  %t12 = load {ptr, ptr}, ptr %what_s12208
  call void @sparrow__sqlite__fail_s3611993838(i64 %t10, i32 %t11, {ptr, ptr} %t12)
  br label %L39
L41:
  br label %L39
  ; -- END IF
L39:
  ret void
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-sqlite.adb:141:4]
; ============================================================
define void @sparrow__sqlite__open_s2486627676(ptr nonnull noalias dereferenceable(12) %p0, {ptr, ptr} %p1, ptr nonnull readonly nocapture dereferenceable(11) %p2) personality ptr @__ada_personality {
entry:
  %path_s12210 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %handle_s12212 = alloca i64
  %code_s12213 = alloca i32
  %flags_s12214 = alloca i32
  %ss.mark.47 = alloca { ptr, i64, i64 }
  %message_s12215 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.209 = alloca { ptr, i64, i64 }
  %t212 = alloca ptr
  %t266 = alloca i1  ; whether the elements agree
  %attempt_s12216 = alloca i64  ; loop parameter
  %ss.mark.288 = alloca { ptr, i64, i64 }
  %ss.mark.290 = alloca { ptr, i64, i64 }
  %error_s12217 = alloca i64
  %t357 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L43, label %L42, !prof !1  ; stack extent probe
L42:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L43
L43:
  %this_s12209 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %path_s12210
  %settings_s12211 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:142:7]
  ; VAR Handle : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %handle_s12212
  ; [sparrow-sqlite.adb:143:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:144:7]
  ; CONST Flags : i32
  ; [sparrow-sqlite.adb:145:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t9 = getelementptr i8, ptr %settings_s12211, i64 0  ; field
  %t10 = load i8, ptr %t9  ; .Mode
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t10, label %L45 [ i8 0, label %L46 i8 1, label %L47 i8 2, label %L48 ]
  ; -- CASE expression alternatives
L46:
  br label %L49
L49:
  br label %L44
L47:
  br label %L50
L50:
  br label %L44
L48:
  %t13 = add i32 0, 6
  br label %L51
L51:
  br label %L44
L45:
  br label %L52
L52:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; case expression: no alternative covers the selecting expression
  unreachable
L44:
  %t15 = phi i32 [ 1, %L49 ], [ 2, %L50 ], [ %t13, %L51 ]
  %t18 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 64)
  %t19 = extractvalue {i32, i1} %t18, 0
  %t20 = extractvalue {i32, i1} %t18, 1
  br i1 %t20, label %L53, label %L54, !prof !0
L53:
  br label %L52  ; arithmetic overflow
L54:
  store i32 %t19, ptr %flags_s12214
  ; [sparrow-sqlite.adb:150:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t22 = call i8 @sparrow__sqlite__is_open_s4085612568(ptr %this_s12209)
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L56, label %L57  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L56:
  ; [sparrow-sqlite.adb:151:10]
  ; RAISE sparrow__sqlite__database_error
  %t24 = getelementptr [29 x i8], ptr @.str3, i64 0, i64 0
  store ptr %t24, ptr @__pending_detail  ; the next raise's message
  %t25 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t25)  ; raise statement
  unreachable

  ; -- ELSIF #1
  ; [sparrow-sqlite.adb:152:7]
L57:
  ; apply Has_Nul (function)
  %t26 = load {ptr, ptr}, ptr %path_s12210
  %t27 = call i8 @sparrow__sqlite__has_nul_s3862502820({ptr, ptr} %t26)
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L58, label %L59  ; ELSIF cond
L58:
  ; [sparrow-sqlite.adb:153:10]
  ; RAISE sparrow__sqlite__database_error
  %t29 = getelementptr [44 x i8], ptr @.str4, i64 0, i64 0
  store ptr %t29, ptr @__pending_detail  ; the next raise's message
  %t30 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t30)  ; raise statement
  unreachable
L59:
  br label %L55
  ; -- END IF
L55:
  ; [sparrow-sqlite.adb:156:7]
  ; ASSIGN Code :=
  ; apply C_Open (function)
  ; apply To_C (function)
  %t31 = load {ptr, ptr}, ptr %path_s12210
  %t32 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t31)
  %t33 = getelementptr i8, ptr %handle_s12212, i64 0  ; 'Access
  %t35 = load i32, ptr %flags_s12214
  %t37 = add i32 1, 0  ; static level of the master in hand
  %t38 = add i32 %t37, 1  ; the callee's activation level
  %t39 = add i32 1, 0  ; static level
  %t40 = call i32 @sparrow__sqlite__c_open_s4144502549({ptr, ptr} %t32, ptr %t33, i32 %t35, i64 0, i32 %t38, i32 %t39)
  ; bound check omitted: the operands confine the value to int
  store i32 %t40, ptr %code_s12213  ; assignment
  ; [sparrow-sqlite.adb:157:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = load i32, ptr %code_s12213
  %t44 = icmp ne i32 %t42, 0
  %t45 = zext i1 %t44 to i8
  %t46 = icmp ne i8 %t45, 0
  br i1 %t46, label %L61, label %L62  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L61:
  ; [sparrow-sqlite.adb:158:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.48 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.48, ptr %ss.mark.47
  ; [sparrow-sqlite.adb:159:13]
  ; CONST Message : {ptr, ptr}
  ; [sparrow-sqlite.adb:160:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t49 = load i64, ptr %handle_s12212
  %t51 = icmp eq i64 %t49, 0
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L64, label %L65  ; IF expression condition
L64:
  %t54 = getelementptr [13 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  br label %L66
L66:
  br label %L63
L65:
  ; apply From_C (function)
  ; apply C_Errmsg (function)
  %t57 = load i64, ptr %handle_s12212
  %t58 = call i64 @sparrow__sqlite__c_errmsg_s2657558939(i64 %t57)
  %t59 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t58)
  br label %L67
L67:
  br label %L63
L63:
  %t60 = phi {ptr, ptr} [ %fat, %L66 ], [ %t59, %L67 ]
  %a.data = extractvalue {ptr, ptr} %t60, 0
  %a.bounds = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t67 = sext i32 %a1.first to i64
  %t68 = sext i32 %a1.last to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %stack.now.73 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.74 = ptrtoint ptr %stack.now.73 to i64
  %frame.reaches = sub i64 %stack.now.addr.74, %t72  ; where this frame reaches
  %stack.floor.76 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.77 = icmp ugt i64 %frame.reaches, %stack.floor.76
  br i1 %stack.fits.77, label %L69, label %L68, !prof !1  ; stack extent probe
L68:
  call void @__ada_stack_check(i64 %t72)  ; storage exhaustion check
  br label %L69
L69:
  %t78 = alloca i8, i64 %t72, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t78)
  call void @llvm.memcpy.p0.p0.i64(ptr %t78, ptr %a.data, i64 %t72, i1 false)
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.80
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.81
  %fat.data.82 = insertvalue {ptr, ptr} undef, ptr %t78, 0
  %fat.83 = insertvalue {ptr, ptr} %fat.data.82, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.83, ptr %message_s12215
  ; [sparrow-sqlite.adb:162:13]
  ; ASSIGN Code :=
  ; apply C_Close (function)
  %t84 = load i64, ptr %handle_s12212
  %t85 = call i32 @sparrow__sqlite__c_close_s2296585664(i64 %t84)
  ; bound check omitted: the operands confine the value to int
  store i32 %t85, ptr %code_s12213  ; assignment
  ; [sparrow-sqlite.adb:163:13]
  ; RAISE sparrow__sqlite__database_error
  ; apply To_String (function)
  %t87 = getelementptr [12 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd4, 1
  %t90 = load {ptr, ptr}, ptr %path_s12210
  %t91 = getelementptr [2 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd5, 1
  %t94 = load {ptr, ptr}, ptr %message_s12215
  %a.bounds.95 = extractvalue {ptr, ptr} %fat.89, 1
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %a.data.100 = extractvalue {ptr, ptr} %fat.89, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %a.data.106 = extractvalue {ptr, ptr} %t90, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %fat.93, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %a.data.112 = extractvalue {ptr, ptr} %fat.93, 0
  %a.bounds.113 = extractvalue {ptr, ptr} %t94, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %a.data.118 = extractvalue {ptr, ptr} %t94, 0
  %t119 = sext i32 %a1.first.97 to i64
  %t120 = sext i32 %a1.last.99 to i64
  %t121 = sub i64 %t120, %t119
  %t122 = add i64 %t121, 1
  %t123 = icmp sgt i64 %t119, %t120
  %t124 = select i1 %t123, i64 0, i64 %t122
  %t125 = sext i32 %a1.first.103 to i64
  %t126 = sext i32 %a1.last.105 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = add i64 %t124, %t130
  %t132 = sext i32 %a1.first.109 to i64
  %t133 = sext i32 %a1.last.111 to i64
  %t134 = sub i64 %t133, %t132
  %t135 = add i64 %t134, 1
  %t136 = icmp sgt i64 %t132, %t133
  %t137 = select i1 %t136, i64 0, i64 %t135
  %t138 = add i64 %t131, %t137
  %t139 = sext i32 %a1.first.115 to i64
  %t140 = sext i32 %a1.last.117 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = add i64 %t138, %t144
  %t146 = icmp eq i64 %t124, 0
  %t147 = select i1 %t146, i32 %a1.first.103, i32 %a1.first.97  ; result low (null-left → right's low)
  %t148 = icmp eq i64 %t131, 0
  %t149 = select i1 %t148, i32 %a1.first.109, i32 %t147  ; result low (null-left → right's low)
  %t150 = icmp eq i64 %t138, 0
  %t151 = select i1 %t150, i32 %a1.first.115, i32 %t149  ; result low (null-left → right's low)
  %t152 = sext i32 %t151 to i64
  %t153 = add i64 %t152, %t145
  %t154 = sub i64 %t153, 1  ; low + total_len - 1
  %t155 = sext i32 %a1.last.117 to i64
  %t156 = select i1 %t150, i64 %t155, i64 %t154  ; result high (null-left → right's high)
  %t157 = icmp ne i64 %t145, 0
  %t159 = sext i32 2147483647 to i64
  %t160 = icmp sgt i64 %t156, %t159
  %t161 = and i1 %t160, %t157  ; upper-bound check (non-null result)
  br i1 %t161, label %L70, label %L71, !prof !0
L70:
  br label %L52  ; catenation result upper bound exceeds index subtype
L71:
  %a.block.bytes = add i64 %t145, 8  ; bounds and elements together
  %a.bounds.163 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.164 = getelementptr i8, ptr %a.bounds.163, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.164, ptr %a.data.100, i64 %t124, i1 false)
  %t165 = getelementptr i8, ptr %a.data.164, i64 %t124
  call void @llvm.memcpy.p0.p0.i64(ptr %t165, ptr %a.data.106, i64 %t130, i1 false)
  %t166 = add i64 %t124, %t130  ; past operand 2
  %t167 = getelementptr i8, ptr %a.data.164, i64 %t166
  call void @llvm.memcpy.p0.p0.i64(ptr %t167, ptr %a.data.112, i64 %t137, i1 false)
  %t168 = add i64 %t166, %t137  ; past operand 3
  %t169 = getelementptr i8, ptr %a.data.164, i64 %t168
  call void @llvm.memcpy.p0.p0.i64(ptr %t169, ptr %a.data.118, i64 %t144, i1 false)
  %t170 = trunc i64 %t156 to i32
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  store i32 %t151, ptr %a1.first.addr.171
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  store i32 %t170, ptr %a1.last.addr.172
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %a.data.164, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr %a.bounds.163, 1
  %t175 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.174)
  call void @__ada_pend_message({ptr, ptr} %t175)
  %t176 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t176)  ; raise statement
  unreachable
L62:
  br label %L60
  ; -- END IF
L60:
  ; [sparrow-sqlite.adb:167:7]
  ; ASSIGN .Handle :=
  %t178 = getelementptr i8, ptr %this_s12209, i64 4  ; field
  %t179 = load i64, ptr %handle_s12212
  store i64 %t179, ptr %t178  ; assignment
  ; [sparrow-sqlite.adb:168:7]
  ; CALL Check
  ; apply Check (procedure)
  %t180 = load i64, ptr %handle_s12212
  ; apply C_Extended_Result_Codes (function)
  %t181 = load i64, ptr %handle_s12212
  %t182 = add i32 0, 1
  %t183 = call i32 @sparrow__sqlite__c_extended_result_codes_s2227016965(i64 %t181, i32 %t182)
  %t184 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd6, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t180, i32 %t183, {ptr, ptr} %fat.186)
  ; [sparrow-sqlite.adb:169:7]
  ; ASSIGN Code :=
  ; apply C_Busy_Timeout (function)
  %t187 = load i64, ptr %handle_s12212
  ; apply int (type conversion)
  %t189 = add i32 0, 0
  %t192 = getelementptr i8, ptr %settings_s12211, i64 1  ; field
  %t193 = load i64, ptr %t192  ; .Busy_Timeout
  %t194 = add i32 0, 2147483647
  %t195 = sext i32 %t194 to i64
  %t196 = icmp slt i64 %t193, %t195
  %t190 = select i1 %t196, i64 %t193, i64 %t195  ; 'MIN
  %t197 = sext i32 %t189 to i64
  %t198 = icmp sgt i64 %t197, %t190
  %t188 = select i1 %t198, i64 %t197, i64 %t190  ; 'MAX
  %t201 = sext i32 -2147483648 to i64
  %t202 = sext i32 2147483647 to i64
  %t203 = icmp sge i64 %t188, %t201
  %t204 = icmp sle i64 %t188, %t202
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L73, label %L72, !prof !1
L72:
  br label %L52  ; bound check
L73:
  %t206 = trunc i64 %t188 to i32
  %t207 = call i32 @sparrow__sqlite__c_busy_timeout_s2227016965(i64 %t187, i32 %t206)
  ; bound check omitted: the operands confine the value to int
  store i32 %t207, ptr %code_s12213  ; assignment
  ; [sparrow-sqlite.adb:171:7]
  ; BLOCK (anonymous)
  ; -- has 1 exception handler(s)
  ; -- block declarations (not covered by handler)
  %ss.mark.entry.210 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.210, ptr %ss.mark.209
  ; -- setup exception handler for statement part
  %t211 = call ptr @__ada_master_current()
  store ptr %t211, ptr %t212
  br label %L75
L77:
  %t213 = load ptr, ptr %t212
  call void @__ada_master_unwind(ptr %t213)
  br label %L76
L75:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite.adb:172:10]
  ; IF statement
  ; -- evaluate condition
  %t215 = getelementptr i8, ptr %settings_s12211, i64 10  ; field
  %t216 = load i8, ptr %t215  ; .Foreign_Keys
  %t217 = icmp ne i8 %t216, 0
  br i1 %t217, label %L80, label %L81  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L80:
  ; [sparrow-sqlite.adb:173:13]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t219 = getelementptr [24 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %t219, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr @.bnd7, 1
  invoke void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12209, {ptr, ptr} %fat.221)
          to label %L82 unwind label %L78
L82:
  br label %L79
L81:
  br label %L79
  ; -- END IF
L79:
  ; [sparrow-sqlite.adb:175:10]
  ; IF statement
  ; -- evaluate condition
  %t223 = getelementptr i8, ptr %settings_s12211, i64 9  ; field
  %t224 = load i8, ptr %t223  ; .Write_Ahead_Log
  %t225 = icmp ne i8 %t224, 0
  br label %Landthen_check86
Landthen_check86:
  br i1 %t225, label %Landthen_right84, label %Landthen_done85
Landthen_right84:
  %t227 = getelementptr i8, ptr %settings_s12211, i64 0  ; field
  %t228 = load i8, ptr %t227  ; .Mode
  %t230 = icmp ne i8 %t228, 0
  %t231 = zext i1 %t230 to i8
  %t232 = icmp ne i8 %t231, 0
  br label %Landthen_merge87
Landthen_merge87:
  br label %Landthen_done85
Landthen_done85:
  %t233 = phi i1 [ false, %Landthen_check86 ], [ %t232, %Landthen_merge87 ]
  %t234 = zext i1 %t233 to i8
  %t235 = icmp ne i8 %t234, 0
  br label %Landthen_check90
Landthen_check90:
  br i1 %t235, label %Landthen_right88, label %Landthen_done89
Landthen_right88:
  %t236 = load {ptr, ptr}, ptr %path_s12210
  %t237 = load {ptr, ptr}, ptr @sparrow__sqlite__in_memory
  %a.bounds.238 = extractvalue {ptr, ptr} %t236, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %t243 = sext i32 %a1.first.240 to i64
  %t244 = sext i32 %a1.last.242 to i64
  %t245 = sub i64 %t244, %t243
  %t246 = add i64 %t245, 1
  %t247 = icmp sgt i64 %t243, %t244
  %t248 = select i1 %t247, i64 0, i64 %t246
  %a.bounds.249 = extractvalue {ptr, ptr} %t237, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = sext i32 %a1.first.251 to i64
  %t255 = sext i32 %a1.last.253 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %t260 = icmp eq i64 %t248, %t259
  %a.data.261 = extractvalue {ptr, ptr} %t236, 0
  %a.data.262 = extractvalue {ptr, ptr} %t237, 0
  %t263 = icmp eq i64 %t248, 0
  %t264 = icmp eq i64 %t259, 0
  %t265 = and i1 %t263, %t264
  store i1 %t260, ptr %t266
  br i1 %t260, label %L91, label %L92
L91:
  %t267 = invoke i32 @memcmp (ptr %a.data.261, ptr %a.data.262, i64 %t248)
          to label %L93 unwind label %L78
L93:
  %t268 = icmp eq i32 %t267, 0
  store i1 %t268, ptr %t266
  br label %L92
L92:
  %t269 = load i1, ptr %t266
  %t270 = or i1 %t265, %t269
  %t271 = xor i1 %t270, 1
  %t272 = zext i1 %t271 to i8
  %t273 = icmp ne i8 %t272, 0
  br label %Landthen_merge94
Landthen_merge94:
  br label %Landthen_done89
Landthen_done89:
  %t274 = phi i1 [ false, %Landthen_check90 ], [ %t273, %Landthen_merge94 ]
  %t275 = zext i1 %t274 to i8
  %t276 = icmp ne i8 %t275, 0
  br i1 %t276, label %L95, label %L96  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L95:
  ; [sparrow-sqlite.adb:179:13]
  ; FOR Attempt IN  ... LOOP
  ; -- storage for loop parameter Attempt
  ; -- compute range bounds
  %t277 = add i32 0, 0
  %t279 = getelementptr i8, ptr %settings_s12211, i64 1  ; field
  %t280 = load i64, ptr %t279  ; .Busy_Timeout
  %t281 = add i32 0, 10
  %t283 = sext i32 %t281 to i64
  %t282 = sdiv i64 %t280, %t283
  %t284 = sext i32 %t277 to i64
  ; -- loop.entry: no iteration at all if the range is null
  %Attempt.range.null = icmp sgt i64 %t284, %t282
  br i1 %Attempt.range.null, label %L100, label %L97, !prof !5  ; -> loop.exit / loop.init
L97:
  store i64 %t284, ptr %attempt_s12216
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
L98:
  %t287 = load i64, ptr %attempt_s12216
  %ss.mark.entry.289 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.289, ptr %ss.mark.288
  ; [sparrow-sqlite.adb:180:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.291 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.291, ptr %ss.mark.290
  ; [sparrow-sqlite.adb:181:19]
  ; VAR Error : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %error_s12217
  ; [sparrow-sqlite.adb:183:19]
  ; ASSIGN Code :=
  ; apply C_Exec (function)
  %t293 = load i64, ptr %handle_s12212
  ; apply To_C (function)
  %t294 = getelementptr [25 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.295 = insertvalue {ptr, ptr} undef, ptr %t294, 0
  %fat.296 = insertvalue {ptr, ptr} %fat.data.295, ptr @.bnd8, 1
  %t297 = invoke {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat.296)
          to label %L101 unwind label %L78
L101:
  %t300 = getelementptr i8, ptr %error_s12217, i64 0  ; 'Access
  %t302 = add i32 3, 0  ; static level of the master in hand
  %t303 = add i32 %t302, 1  ; the callee's activation level
  %t304 = add i32 3, 0  ; static level
  %t305 = invoke i32 @sparrow__sqlite__c_exec_s3431421382(i64 %t293, {ptr, ptr} %t297, i64 0, i64 0, ptr %t300, i32 %t303, i32 %t304)
          to label %L102 unwind label %L78
L102:
  ; bound check omitted: the operands confine the value to int
  store i32 %t305, ptr %code_s12213  ; assignment
  ; [sparrow-sqlite.adb:185:19]
  ; IF statement
  ; -- evaluate condition
  %t307 = load i64, ptr %error_s12217
  %t309 = icmp ne i64 %t307, 0
  %t310 = zext i1 %t309 to i8
  %t311 = icmp ne i8 %t310, 0
  br i1 %t311, label %L104, label %L105  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L104:
  ; [sparrow-sqlite.adb:186:22]
  ; CALL C_Free
  ; apply C_Free (procedure)
  %t312 = load i64, ptr %error_s12217
  invoke void @sparrow__sqlite__c_free_s3976579171(i64 %t312)
          to label %L106 unwind label %L78
L106:
  br label %L103
L105:
  br label %L103
  ; -- END IF
L103:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.290
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-sqlite.adb:189:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t314 = load i32, ptr %code_s12213
  %t315 = add i32 0, 256
  %t316 = and i32 %t314, 255  ; mod a power of two
  %t318 = icmp ne i32 %t316, 5
  %t319 = zext i1 %t318 to i8
  %t320 = icmp ne i8 %t319, 0
  br i1 %t320, label %L100, label %L107
L107:
  %t322 = fmul double 0x3F847AE147AE147B, 1.0e6
  %t323 = call i64 @llvm.fptosi.sat.i64.f64(double %t322)
  %t324 = call i64 @__ada_deadline(i64 %t323)
  %t325 = load ptr, ptr @__self_task
  %t326 = icmp ne ptr %t325, null
  br i1 %t326, label %L109, label %L108
L109:
  %t327 = getelementptr i8, ptr %t325, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t328 = load atomic i8, ptr %t327 monotonic, align 1
  %t329 = icmp ne i8 %t328, 0
  br i1 %t329, label %L110, label %L108, !prof !0
L110:
  %t330 = ptrtoint ptr @__exc.abort to i64
  %t331 = inttoptr i64 %t330 to ptr
  store ptr %t331, ptr @__current_exception  ; an aborted task completes here, unwinding to its body
  %t332 = load ptr, ptr @__pending_detail
  store ptr %t332, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L77
L108:
  call void @__ada_delay(i64 %t324)
  %t333 = load ptr, ptr @__self_task
  %t334 = icmp ne ptr %t333, null
  br i1 %t334, label %L112, label %L111
L112:
  %t335 = getelementptr i8, ptr %t333, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t336 = load atomic i8, ptr %t335 monotonic, align 1
  %t337 = icmp ne i8 %t336, 0
  br i1 %t337, label %L113, label %L111, !prof !0
L113:
  %t338 = ptrtoint ptr @__exc.abort to i64
  %t339 = inttoptr i64 %t338 to ptr
  store ptr %t339, ptr @__current_exception  ; an aborted task completes here, unwinding to its body
  %t340 = load ptr, ptr @__pending_detail
  store ptr %t340, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L77
L111:
  %ss.mark.held.341 = load { ptr, i64, i64 }, ptr %ss.mark.288
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.341)  ; secondary stack master left
  br label %L99
L99:
  %Attempt.at.last = icmp eq i64 %t287, %t282
  br i1 %Attempt.at.last, label %L100, label %L114  ; -> loop.exit / loop.inc
L114:
  %t343 = add nsw i64 %t287, 1
  store i64 %t343, ptr %attempt_s12216
  br label %L98
L100:
  ; [sparrow-sqlite.adb:192:13]
  ; CALL Check
  ; apply Check (procedure)
  %t344 = load i64, ptr %handle_s12212
  %t345 = load i32, ptr %code_s12213
  %t346 = getelementptr [4 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.347 = insertvalue {ptr, ptr} undef, ptr %t346, 0
  %fat.348 = insertvalue {ptr, ptr} %fat.data.347, ptr @.bnd9, 1
  invoke void @sparrow__sqlite__check_s3611993838(i64 %t344, i32 %t345, {ptr, ptr} %fat.348)
          to label %L115 unwind label %L78
L115:
  ; [sparrow-sqlite.adb:193:13]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t350 = getelementptr [27 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %t350, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr @.bnd10, 1
  invoke void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12209, {ptr, ptr} %fat.352)
          to label %L116 unwind label %L78
L116:
  br label %L83
L96:
  br label %L83
  ; -- END IF
L83:
  ; -- normal exit: leave the protected frame
  br label %L74
L78:
  %t353 = landingpad { ptr, i32 }
          cleanup
  br label %L77
L76:
  ; -- EXCEPTION handler entry (L76)
  %t354 = call i64 @__ada_current_exception()
  %t355 = ptrtoint ptr @__exc.abort to i64
  %t356 = icmp eq i64 %t354, %t355
  br i1 %t356, label %L117, label %L118, !prof !0
L118:
  call void @__ada_occurrence_capture(ptr %t357)  ; the occurrence this handler handles
  ; [sparrow-sqlite.adb:197:13]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__sqlite__close_s3041807513(ptr %this_s12209)
  ; [sparrow-sqlite.adb:198:13]
  call void @__ada_reraise_occurrence(ptr %t357)  ; the occurrence its handler handles
  unreachable
L117:
  call void @__ada_reraise()
  unreachable
L74:
  %ss.mark.held.359 = load { ptr, i64, i64 }, ptr %ss.mark.209
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.359)  ; secondary stack master left
  %ss.mark.held.360 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.360)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-sqlite.adb:202:4]
; ============================================================
define void @sparrow__sqlite__close_s3041807513(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
  %code_s12219 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L120, label %L119, !prof !1  ; stack extent probe
L119:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L120
L120:
  %this_s12218 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:203:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:205:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12218, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L122, label %L123  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L122:
  ; [sparrow-sqlite.adb:206:10]
  ; ASSIGN Code :=
  ; apply C_Close (function)
  %t13 = getelementptr i8, ptr %this_s12218, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i32 @sparrow__sqlite__c_close_s2296585664(i64 %t14)
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %code_s12219  ; assignment
  ; [sparrow-sqlite.adb:207:10]
  ; ASSIGN .Handle :=
  %t18 = getelementptr i8, ptr %this_s12218, i64 4  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t18  ; assignment
  br label %L121
L123:
  br label %L121
  ; -- END IF
L121:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-sqlite.adb:211:4]
; ============================================================
define void @sparrow__sqlite__finalize_s3041807513(ptr nonnull noalias dereferenceable(12) %p0) {
entry:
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
  %this_s12220 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:212:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__sqlite__close_s3041807513(ptr %this_s12220)
  ret void
}


; ============================================================
; FUNCTION Is_Open
  ; [sparrow-sqlite.adb:215:4]
; ============================================================
define i8 @sparrow__sqlite__is_open_s4085612568(ptr nonnull readonly nocapture dereferenceable(12) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12221 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:215:70]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %this_s12221, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; PROCEDURE Require_Open
  ; [sparrow-sqlite.adb:217:4]
; ============================================================
define void @sparrow__sqlite__require_open_s3041807513(ptr nonnull readonly nocapture dereferenceable(12) %p0) {
entry:
  %this_s12223 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:218:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t6 = call i8 @sparrow__sqlite__is_open_s4085612568(ptr %this_s12223)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L131, label %L132  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L131:
  ; [sparrow-sqlite.adb:219:10]
  ; RAISE sparrow__sqlite__database_error
  %t11 = getelementptr [25 x i8], ptr @.str13, i64 0, i64 0
  store ptr %t11, ptr @__pending_detail  ; the next raise's message
  %t12 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L132:
  br label %L130
  ; -- END IF
L130:
  ret void
}


; ============================================================
; PROCEDURE Run_Script
  ; [sparrow-sqlite.adb:223:4]
; ============================================================
define void @sparrow__sqlite__run_script_s2731006163(ptr nonnull noalias nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) {
entry:
  %sql_s12225 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %error_s12226 = alloca i64
  %code_s12227 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L134, label %L133, !prof !1  ; stack extent probe
L133:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L134
L134:
  %this_s12224 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %sql_s12225
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:224:7]
  ; VAR Error : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %error_s12226
  ; [sparrow-sqlite.adb:225:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:227:7]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  call void @sparrow__sqlite__require_open_s3041807513(ptr %this_s12224)
  ; [sparrow-sqlite.adb:228:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Has_Nul (function)
  %t9 = load {ptr, ptr}, ptr %sql_s12225
  %t10 = call i8 @sparrow__sqlite__has_nul_s3862502820({ptr, ptr} %t9)
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L136, label %L137  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L136:
  ; [sparrow-sqlite.adb:229:10]
  ; RAISE sparrow__sqlite__database_error
  %t12 = getelementptr [37 x i8], ptr @.str14, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L137:
  br label %L135
  ; -- END IF
L135:
  ; [sparrow-sqlite.adb:231:7]
  ; ASSIGN Code :=
  ; apply C_Exec (function)
  %t15 = getelementptr i8, ptr %this_s12224, i64 4  ; field
  %t16 = load i64, ptr %t15  ; .Handle
  ; apply To_C (function)
  %t17 = load {ptr, ptr}, ptr %sql_s12225
  %t18 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t17)
  %t21 = getelementptr i8, ptr %error_s12226, i64 0  ; 'Access
  %t23 = add i32 1, 0  ; static level of the master in hand
  %t24 = add i32 %t23, 1  ; the callee's activation level
  %t25 = add i32 1, 0  ; static level
  %t26 = call i32 @sparrow__sqlite__c_exec_s3431421382(i64 %t16, {ptr, ptr} %t18, i64 0, i64 0, ptr %t21, i32 %t24, i32 %t25)
  ; bound check omitted: the operands confine the value to int
  store i32 %t26, ptr %code_s12227  ; assignment
  ; [sparrow-sqlite.adb:232:7]
  ; IF statement
  ; -- evaluate condition
  %t28 = load i64, ptr %error_s12226
  %t30 = icmp ne i64 %t28, 0
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L139, label %L140  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L139:
  ; [sparrow-sqlite.adb:233:10]
  ; CALL C_Free
  ; apply C_Free (procedure)
  %t33 = load i64, ptr %error_s12226
  call void @sparrow__sqlite__c_free_s3976579171(i64 %t33)
  br label %L138
L140:
  br label %L138
  ; -- END IF
L138:
  ; [sparrow-sqlite.adb:235:7]
  ; CALL Check
  ; apply Check (procedure)
  %t35 = getelementptr i8, ptr %this_s12224, i64 4  ; field
  %t36 = load i64, ptr %t35  ; .Handle
  %t37 = load i32, ptr %code_s12227
  %t38 = getelementptr [6 x i8], ptr @.str15, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd11, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t36, i32 %t37, {ptr, ptr} %fat)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Begin_Transaction
  ; [sparrow-sqlite.adb:238:4]
; ============================================================
define void @sparrow__sqlite__begin_transaction_s2972845642(ptr nonnull noalias nocapture dereferenceable(12) %p0, i8 %p1) {
entry:
  %immediate_s12229 = alloca i8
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
  %this_s12228 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i8 %p1, ptr %immediate_s12229
  ; [sparrow-sqlite.adb:239:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  ; [sparrow-sqlite.adb:239:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load i8, ptr %immediate_s12229
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L144, label %L145  ; IF expression condition
L144:
  %t8 = getelementptr [15 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  br label %L146
L146:
  br label %L143
L145:
  %t11 = getelementptr [5 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd13, 1
  br label %L147
L147:
  br label %L143
L143:
  %t14 = phi {ptr, ptr} [ %fat, %L146 ], [ %fat.13, %L147 ]
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12228, {ptr, ptr} %t14)
  ret void
}


; ============================================================
; PROCEDURE Commit
  ; [sparrow-sqlite.adb:242:4]
; ============================================================
define void @sparrow__sqlite__commit_s3041807513(ptr nonnull noalias nocapture dereferenceable(12) %p0) {
entry:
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
  %this_s12230 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:243:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t6 = getelementptr [6 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd14, 1
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12230, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; PROCEDURE Rollback
  ; [sparrow-sqlite.adb:246:4]
; ============================================================
define void @sparrow__sqlite__rollback_s3041807513(ptr nonnull noalias nocapture dereferenceable(12) %p0) {
entry:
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
  %this_s12231 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:247:7]
  ; CALL Run_Script
  ; apply Run_Script (procedure)
  %t6 = getelementptr [8 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  call void @sparrow__sqlite__run_script_s2731006163(ptr %this_s12231, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; FUNCTION Last_Insert_Id
  ; [sparrow-sqlite.adb:250:4]
; ============================================================
define i64 @sparrow__sqlite__last_insert_id_s2850319224(ptr nonnull readonly dereferenceable(12) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L153, label %L152, !prof !1  ; stack extent probe
L152:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L153
L153:
  %this_s12232 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:251:7]
  ; RETURN from Last_Insert_Id
  ; [sparrow-sqlite.adb:251:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Open (function)
  %t6 = call i8 @sparrow__sqlite__is_open_s4085612568(ptr %this_s12232)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L155, label %L156  ; IF expression condition
L155:
  ; apply C_Last_Insert_Rowid (function)
  %t9 = getelementptr i8, ptr %this_s12232, i64 4  ; field
  %t10 = load i64, ptr %t9  ; .Handle
  %t11 = call i64 @sparrow__sqlite__c_last_insert_rowid_s2753186516(i64 %t10)
  br label %L157
L157:
  br label %L154
L156:
  %t12 = add i32 0, 0
  %t13 = sext i32 %t12 to i64
  br label %L158
L158:
  br label %L154
L154:
  %t14 = phi i64 [ %t11, %L157 ], [ %t13, %L158 ]
  ret i64 %t14
}


; ============================================================
; FUNCTION Changes
  ; [sparrow-sqlite.adb:253:4]
; ============================================================
define i32 @sparrow__sqlite__changes_s2875188582(ptr nonnull readonly dereferenceable(12) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L160, label %L159, !prof !1  ; stack extent probe
L159:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L160
L160:
  %this_s12233 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:254:7]
  ; RETURN from Changes
  ; [sparrow-sqlite.adb:254:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Open (function)
  %t6 = call i8 @sparrow__sqlite__is_open_s4085612568(ptr %this_s12233)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L162, label %L163  ; IF expression condition
L162:
  ; apply NATURAL (type conversion)
  %t9 = add i32 0, 0
  ; apply C_Changes (function)
  %t11 = getelementptr i8, ptr %this_s12233, i64 4  ; field
  %t12 = load i64, ptr %t11  ; .Handle
  %t13 = call i32 @sparrow__sqlite__c_changes_s2296585664(i64 %t12)
  %t14 = icmp sgt i32 %t9, %t13
  %t8 = select i1 %t14, i32 %t9, i32 %t13  ; 'MAX
  %t17 = icmp sge i32 %t8, 0
  %t18 = icmp sle i32 %t8, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L165, label %L164, !prof !1
L164:
  br label %L166
L166:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L165:
  br label %L167
L167:
  br label %L161
L163:
  %t21 = add i32 0, 0
  br label %L168
L168:
  br label %L161
L161:
  %t22 = phi i32 [ %t8, %L167 ], [ %t21, %L168 ]
  ret i32 %t22
}


; ============================================================
; PROCEDURE Prepare
  ; [sparrow-sqlite.adb:259:4]
; ============================================================
define void @sparrow__sqlite__prepare_s3728226305(ptr nonnull noalias dereferenceable(12) %p0, ptr nonnull noalias dereferenceable(13) %p1, {ptr, ptr} %p2) {
entry:
  %sql_s12236 = alloca {ptr, ptr}
  %handle_s12237 = alloca i64
  %tail_s12238 = alloca i64
  %code_s12239 = alloca i32
  %used_s12240 = alloca i64
  %t130 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t158 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t192 = alloca i8
  %symbol__component_s12360 = alloca ptr  ; the component this iteration names
  %t193 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t260 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L170, label %L169, !prof !1  ; stack extent probe
L169:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L170
L170:
  %this_s12234 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12235 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %sql_s12236
  ; [sparrow-sqlite.adb:260:7]
  ; VAR Handle : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %handle_s12237
  ; [sparrow-sqlite.adb:261:7]
  ; VAR Tail : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %tail_s12238
  ; [sparrow-sqlite.adb:262:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:264:7]
  ; CALL Require_Open
  ; apply Require_Open (procedure)
  call void @sparrow__sqlite__require_open_s3041807513(ptr %this_s12234)
  ; [sparrow-sqlite.adb:265:7]
  ; CALL Finalize
  ; apply Finalize (procedure)
  call void @sparrow__sqlite__finalize_s3348092449(ptr %into_s12235)
  ; [sparrow-sqlite.adb:266:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %sql_s12236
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
  br label %Lorelse_check174
Lorelse_check174:
  br i1 %t26, label %Lorelse_done173, label %Lorelse_right172
Lorelse_right172:
  %t28 = load {ptr, ptr}, ptr %sql_s12236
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
  br label %Lorelse_merge175
Lorelse_merge175:
  br label %Lorelse_done173
Lorelse_done173:
  %t45 = phi i1 [ true, %Lorelse_check174 ], [ %t44, %Lorelse_merge175 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L176, label %L177  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L176:
  ; [sparrow-sqlite.adb:267:10]
  ; RAISE sparrow__sqlite__database_error
  %t48 = getelementptr [16 x i8], ptr @.str20, i64 0, i64 0
  store ptr %t48, ptr @__pending_detail  ; the next raise's message
  %t49 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t49)  ; raise statement
  unreachable
L177:
  br label %L171
  ; -- END IF
L171:
  ; [sparrow-sqlite.adb:270:7]
  ; ASSIGN Code :=
  ; apply C_Prepare (function)
  %t51 = getelementptr i8, ptr %this_s12234, i64 4  ; field
  %t52 = load i64, ptr %t51  ; .Handle
  %t54 = load {ptr, ptr}, ptr %sql_s12236
  %a.data = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t62 = load {ptr, ptr}, ptr %sql_s12236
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
  br i1 %index.outside, label %L178, label %L179, !prof !0
L178:
  br label %L180
L180:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; index check failed
  unreachable
L179:
  %t76 = sext i32 %a1.first.65 to i64
  %t77 = sext i32 %a1.first.58 to i64
  %elt.offset = sub nsw i64 %t76, %t77  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t53 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply int (type conversion)
  %t81 = load {ptr, ptr}, ptr %sql_s12236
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
  br i1 %t99, label %L182, label %L181, !prof !1
L181:
  br label %L180  ; bound check
L182:
  %t100 = trunc i64 %t92 to i32
  %t104 = icmp uge i32 1, 0
  %t105 = icmp sge i32 1, 0
  %t106 = and i1 %t105, %t104
  %t107 = icmp ule i32 1, 4294967295
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L184, label %L183, !prof !1
L183:
  br label %L180  ; bound check
L184:
  %t109 = getelementptr i8, ptr %handle_s12237, i64 0  ; 'Access
  %t111 = getelementptr i8, ptr %tail_s12238, i64 0  ; 'Access
  %t113 = call i32 @sparrow__sqlite__c_prepare_s3678209106(i64 %t52, i64 %t53, i32 %t100, i32 1, ptr %t109, ptr %t111)
  ; bound check omitted: the operands confine the value to int
  store i32 %t113, ptr %code_s12239  ; assignment
  ; [sparrow-sqlite.adb:272:7]
  ; CALL Check
  ; apply Check (procedure)
  %t116 = getelementptr i8, ptr %this_s12234, i64 4  ; field
  %t117 = load i64, ptr %t116  ; .Handle
  %t118 = load i32, ptr %code_s12239
  %t119 = getelementptr [7 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd16, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t117, i32 %t118, {ptr, ptr} %fat)
  ; [sparrow-sqlite.adb:273:7]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i64, ptr %handle_s12237
  %t124 = icmp eq i64 %t122, 0
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L186, label %L187  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L186:
  ; [sparrow-sqlite.adb:274:10]
  ; RAISE sparrow__sqlite__database_error
  %t127 = getelementptr [36 x i8], ptr @.str22, i64 0, i64 0
  store ptr %t127, ptr @__pending_detail  ; the next raise's message
  %t128 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t128)  ; raise statement
  unreachable
L187:
  br label %L185
  ; -- END IF
L185:
  ; [sparrow-sqlite.adb:278:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-sqlite.adb:279:10]
  ; CONST Used : i64
  ; apply To_Long (function)
  %t129 = load i64, ptr %tail_s12238
  store i64 %t129, ptr %t130  ; UC src
  %t131 = load i64, ptr %t130  ; UC dst
  ; apply To_Long (function)
  %t133 = load {ptr, ptr}, ptr %sql_s12236
  %a.data.134 = extractvalue {ptr, ptr} %t133, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %t133, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t141 = load {ptr, ptr}, ptr %sql_s12236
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
  br i1 %index.outside.153, label %L188, label %L189, !prof !0
L188:
  br label %L180  ; index check failed
L189:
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
  br i1 %t163, label %L190, label %L191, !prof !0
L190:
  br label %L180  ; arithmetic overflow
L191:
  store i64 %t162, ptr %used_s12240
  ; [sparrow-sqlite.adb:281:10]
  ; IF statement
  ; -- evaluate condition
  %t164 = load i64, ptr %used_s12240
  %t165 = add i32 0, 0
  ; apply Long (type conversion)
  %t167 = load {ptr, ptr}, ptr %sql_s12236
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
  br i1 %t184, label %L193, label %L194, !prof !0
L193:
  br label %L180  ; arithmetic overflow
L194:
  %t185 = sext i32 %t165 to i64
  %t186 = icmp sge i64 %t164, %t185
  %t187 = icmp sle i64 %t164, %t183
  %t188 = and i1 %t186, %t187
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br label %Landthen_check197
Landthen_check197:
  br i1 %t190, label %Landthen_right195, label %Landthen_done196
Landthen_right195:
  ; [sparrow-sqlite.adb:282:22]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t192
  ; [sparrow-sqlite.adb:282:22]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  ; apply Sql (symbol)
  %t194 = load {ptr, ptr}, ptr %sql_s12236
  %a.data.195 = extractvalue {ptr, ptr} %t194, 0
  %a.bounds.196 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t202 = load {ptr, ptr}, ptr %sql_s12236
  %a.bounds.203 = extractvalue {ptr, ptr} %t202, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  ; apply INTEGER (type conversion)
  %t206 = load i64, ptr %used_s12240
  %t209 = sext i32 -2147483648 to i64
  %t210 = sext i32 2147483647 to i64
  %t211 = icmp sge i64 %t206, %t209
  %t212 = icmp sle i64 %t206, %t210
  %t213 = and i1 %t211, %t212
  br i1 %t213, label %L201, label %L200, !prof !1
L200:
  br label %L180  ; bound check
L201:
  %t214 = trunc i64 %t206 to i32
  %t216 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.205, i32 %t214)
  %t217 = extractvalue {i32, i1} %t216, 0
  %t218 = extractvalue {i32, i1} %t216, 1
  br i1 %t218, label %L202, label %L203, !prof !0
L202:
  br label %L180  ; arithmetic overflow
L203:
  %t220 = load {ptr, ptr}, ptr %sql_s12236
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
  br i1 %t232, label %L204, label %L205, !prof !0
L204:
  br label %L180  ; slice bound outside array
L205:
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
  br i1 %Symbol.none, label %L209, label %L206, !prof !5  ; -> loop.exit / loop.init
L206:
  store i64 0, ptr %t193
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L207
L207:
  %t256 = load i64, ptr %t193
  %a.elt.addr.257 = getelementptr inbounds i8, ptr %a.data.240, i64 %t256  ; &A (I)
  store ptr %a.elt.addr.257, ptr %symbol__component_s12360  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t259 = load ptr, ptr %symbol__component_s12360  ; renamed address
  %t258 = load i8, ptr %t259
  store i1 true, ptr %t260
  %t261 = add i8 0, 32
  %t262 = icmp eq i8 %t258, %t261
  %t263 = xor i1 %t262, 1
  %t264 = load i1, ptr %t260
  %t265 = and i1 %t264, %t263
  store i1 %t265, ptr %t260
  %t266 = load i1, ptr %t260
  br i1 %t266, label %L211, label %L210  ; try the next choice while none has matched
L211:
  %t267 = add i8 0, 59
  %t268 = icmp eq i8 %t258, %t267
  %t269 = xor i1 %t268, 1
  %t270 = load i1, ptr %t260
  %t271 = and i1 %t270, %t269
  store i1 %t271, ptr %t260
  %t272 = load i1, ptr %t260
  br i1 %t272, label %L212, label %L210  ; try the next choice while none has matched
L212:
  %t274 = icmp eq i8 %t258, 9
  %t275 = xor i1 %t274, 1
  %t276 = load i1, ptr %t260
  %t277 = and i1 %t276, %t275
  store i1 %t277, ptr %t260
  %t278 = load i1, ptr %t260
  br i1 %t278, label %L213, label %L210  ; try the next choice while none has matched
L213:
  %t280 = icmp eq i8 %t258, 10
  %t281 = xor i1 %t280, 1
  %t282 = load i1, ptr %t260
  %t283 = and i1 %t282, %t281
  store i1 %t283, ptr %t260
  %t284 = load i1, ptr %t260
  br i1 %t284, label %L214, label %L210  ; try the next choice while none has matched
L214:
  %t286 = icmp eq i8 %t258, 13
  %t287 = xor i1 %t286, 1
  %t288 = load i1, ptr %t260
  %t289 = and i1 %t288, %t287
  store i1 %t289, ptr %t260
  br label %L210
L210:
  %t290 = load i1, ptr %t260
  %t291 = xor i1 %t290, 1
  %t292 = xor i1 %t291, 1
  %t293 = zext i1 %t292 to i8
  %t294 = icmp ne i8 %t293, 0
  br i1 %t294, label %L216, label %L215  ; the predicate decides / the domain goes on
L216:
  br label %L199
L215:
  br label %L208
L208:
  %t295 = icmp eq i64 %t256, %Symbol.last
  br i1 %t295, label %L209, label %L217  ; -> loop.exit / loop.inc
L217:
  %t296 = add nsw i64 %t256, 1
  store i64 %t296, ptr %t193
  br label %L207
L209:
  br label %L198
  ; -- the predicate decided the value before the domain ran out
L199:
  store i8 1, ptr %t192
  br label %L198
L198:
  %t297 = load i8, ptr %t192
  %t298 = icmp ne i8 %t297, 0
  br label %Landthen_merge218
Landthen_merge218:
  br label %Landthen_done196
Landthen_done196:
  %t299 = phi i1 [ false, %Landthen_check197 ], [ %t298, %Landthen_merge218 ]
  %t300 = zext i1 %t299 to i8
  %t301 = icmp ne i8 %t300, 0
  br i1 %t301, label %L219, label %L220  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L219:
  ; [sparrow-sqlite.adb:285:13]
  ; ASSIGN Code :=
  ; apply C_Finalize (function)
  %t302 = load i64, ptr %handle_s12237
  %t303 = call i32 @sparrow__sqlite__c_finalize_s2296585664(i64 %t302)
  ; bound check omitted: the operands confine the value to int
  store i32 %t303, ptr %code_s12239  ; assignment
  ; [sparrow-sqlite.adb:286:13]
  ; RAISE sparrow__sqlite__database_error
  %t305 = getelementptr [62 x i8], ptr @.str23, i64 0, i64 0
  store ptr %t305, ptr @__pending_detail  ; the next raise's message
  %t306 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t306)  ; raise statement
  unreachable
L220:
  br label %L192
  ; -- END IF
L192:
  ; [sparrow-sqlite.adb:289:7]
  ; ASSIGN .Handle :=
  %t308 = getelementptr i8, ptr %into_s12235, i64 4  ; field
  %t309 = load i64, ptr %handle_s12237
  store i64 %t309, ptr %t308  ; assignment
  ; [sparrow-sqlite.adb:290:7]
  ; ASSIGN .Has_Row :=
  %t311 = getelementptr i8, ptr %into_s12235, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t311  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-sqlite.adb:293:4]
; ============================================================
define void @sparrow__sqlite__finalize_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12244 = alloca i32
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
  %this_s12243 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:294:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:296:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12243, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L224, label %L225  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L224:
  ; [sparrow-sqlite.adb:297:10]
  ; ASSIGN Code :=
  ; apply C_Finalize (function)
  %t13 = getelementptr i8, ptr %this_s12243, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i32 @sparrow__sqlite__c_finalize_s2296585664(i64 %t14)
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %code_s12244  ; assignment
  ; [sparrow-sqlite.adb:298:10]
  ; ASSIGN .Handle :=
  %t18 = getelementptr i8, ptr %this_s12243, i64 4  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t18  ; assignment
  ; [sparrow-sqlite.adb:299:10]
  ; ASSIGN .Has_Row :=
  %t21 = getelementptr i8, ptr %this_s12243, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t21  ; assignment
  br label %L223
L225:
  br label %L223
  ; -- END IF
L223:
  ret void
}


; ============================================================
; FUNCTION Is_Prepared
  ; [sparrow-sqlite.adb:303:4]
; ============================================================
define i8 @sparrow__sqlite__is_prepared_s3890650262(ptr nonnull readonly nocapture dereferenceable(13) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12245 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:303:75]
  ; RETURN from Is_Prepared
  %t6 = getelementptr i8, ptr %this_s12245, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Connection
  ; [sparrow-sqlite.adb:305:4]
; ============================================================
define i64 @sparrow__sqlite__connection_s2620241201(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L229, label %L228, !prof !1  ; stack extent probe
L228:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L229
L229:
  %this_s12247 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:305:81]
  ; RETURN from Connection
  ; apply C_Db_Handle (function)
  %t6 = getelementptr i8, ptr %this_s12247, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t8 = call i64 @sparrow__sqlite__c_db_handle_s2657558939(i64 %t7)
  ret i64 %t8
}


; ============================================================
; PROCEDURE Require_Prepared
  ; [sparrow-sqlite.adb:307:4]
; ============================================================
define void @sparrow__sqlite__require_prepared_s3348092449(ptr nonnull readonly nocapture dereferenceable(13) %p0) {
entry:
  %this_s12249 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:308:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Prepared (function)
  %t6 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12249)
  %t8 = icmp ne i8 %t6, 0
  %t9 = xor i1 %t8, 1
  %t7 = zext i1 %t9 to i8
  %t10 = icmp ne i8 %t7, 0
  br i1 %t10, label %L233, label %L234  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L233:
  ; [sparrow-sqlite.adb:309:10]
  ; RAISE sparrow__sqlite__database_error
  %t11 = getelementptr [30 x i8], ptr @.str24, i64 0, i64 0
  store ptr %t11, ptr @__pending_detail  ; the next raise's message
  %t12 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t12)  ; raise statement
  unreachable
L234:
  br label %L232
  ; -- END IF
L232:
  ret void
}


; ============================================================
; PROCEDURE Bound
  ; [sparrow-sqlite.adb:313:4]
; ============================================================
define void @sparrow__sqlite__bound_s3602526392(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) {
entry:
  %code_s12252 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L236, label %L235, !prof !1  ; stack extent probe
L235:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L236
L236:
  %this_s12251 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %code_s12252
  ; [sparrow-sqlite.adb:314:7]
  ; CALL Check
  ; apply Check (procedure)
  ; apply Connection (function)
  %t6 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12251)
  %t7 = load i32, ptr %code_s12252
  %t8 = getelementptr [4 x i8], ptr @.str25, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd17, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t6, i32 %t7, {ptr, ptr} %fat)
  ret void
}


; ============================================================
; FUNCTION Address_Of
  ; [sparrow-sqlite.adb:317:4]
; ============================================================
define i64 @sparrow__sqlite__address_of_s3915647011({ptr, ptr} %p0) inlinehint {
entry:
  %value_s12254 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %value_s12254
  ; [sparrow-sqlite.adb:318:7]
  ; RETURN from Address_Of
  ; [sparrow-sqlite.adb:318:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %value_s12254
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
  br i1 %t22, label %L240, label %L241  ; IF expression condition
L240:
  %t23 = ptrtoint ptr @sparrow__sqlite__nothing to i64  ; 'ADDRESS
  br label %L242
L242:
  br label %L239
L241:
  %t25 = load {ptr, ptr}, ptr %value_s12254
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds.27 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %t33 = load {ptr, ptr}, ptr %value_s12254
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
  br i1 %index.outside, label %L243, label %L244, !prof !0
L243:
  br label %L245
L245:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; index check failed
  unreachable
L244:
  %t47 = sext i32 %a1.first.36 to i64
  %t48 = sext i32 %a1.first.29 to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t24 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  br label %L246
L246:
  br label %L239
L239:
  %t51 = phi i64 [ %t23, %L242 ], [ %t24, %L246 ]
  ret i64 %t51
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:320:4]
; ============================================================
define void @sparrow__sqlite__bind_s4090000978(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %index_s12256 = alloca i32
  %value_s12257 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L248, label %L247, !prof !1  ; stack extent probe
L247:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L248
L248:
  %this_s12255 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12256
  store {ptr, ptr} %p2, ptr %value_s12257
  ; [sparrow-sqlite.adb:321:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12255)
  ; [sparrow-sqlite.adb:322:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %value_s12257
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
  %t19 = add i32 0, 2147483647  ; Last'LAST
  %t21 = sext i32 %t19 to i64
  %t20 = icmp sge i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L250, label %L251  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L250:
  ; [sparrow-sqlite.adb:323:10]
  ; RAISE sparrow__sqlite__database_error
  %t24 = getelementptr [20 x i8], ptr @.str26, i64 0, i64 0
  store ptr %t24, ptr @__pending_detail  ; the next raise's message
  %t25 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t25)  ; raise statement
  unreachable
L251:
  br label %L249
  ; -- END IF
L249:
  ; [sparrow-sqlite.adb:325:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Text (function)
  %t28 = getelementptr i8, ptr %this_s12255, i64 4  ; field
  %t29 = load i64, ptr %t28  ; .Handle
  ; apply int (type conversion)
  %t30 = load i32, ptr %index_s12256, !range !7
  ; bound check omitted: the operands confine the value to int
  ; apply Address_Of (function)
  ; apply Str (type conversion)
  %t31 = load {ptr, ptr}, ptr %value_s12257
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t39 = icmp sle i32 %a1.first.34, %a1.last.36
  %t40 = icmp slt i32 %a1.first.34, 1
  %t41 = icmp sgt i32 %a1.first.34, 2147483647
  %t42 = or i1 %t40, %t41  ; low bound outside index subtype
  %t43 = icmp slt i32 %a1.last.36, 1
  %t44 = icmp sgt i32 %a1.last.36, 2147483647
  %t45 = or i1 %t43, %t44  ; high bound outside index subtype
  %t46 = or i1 %t42, %t45
  %t47 = and i1 %t39, %t46  ; non-null dim bound outside index subtype
  br i1 %t47, label %L252, label %L253, !prof !0
L252:
  br label %L254
L254:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t48)  ; array bound outside target index subtype
  unreachable
L253:
  %t49 = call i64 @sparrow__sqlite__address_of_s3915647011({ptr, ptr} %t31)
  ; apply int (type conversion)
  %t51 = load {ptr, ptr}, ptr %value_s12257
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
  %t65 = sext i32 -2147483648 to i64
  %t66 = sext i32 2147483647 to i64
  %t67 = icmp sge i64 %t62, %t65
  %t68 = icmp sle i64 %t62, %t66
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L256, label %L255, !prof !1
L255:
  br label %L254  ; bound check
L256:
  %t70 = trunc i64 %t62 to i32
  %t71 = load i64, ptr @sparrow__sqlite__transient
  %t72 = call i32 @sparrow__sqlite__c_bind_text_s3663057812(i64 %t29, i32 %t30, i64 %t49, i32 %t70, i64 %t71)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12255, i32 %t72)
  ret void
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:329:4]
; ============================================================
define void @sparrow__sqlite__bind_s3050741307(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, i64 %p2) {
entry:
  %index_s12259 = alloca i32
  %value_s12260 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L258, label %L257, !prof !1  ; stack extent probe
L257:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L258
L258:
  %this_s12258 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12259
  store i64 %p2, ptr %value_s12260
  ; [sparrow-sqlite.adb:330:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12258)
  ; [sparrow-sqlite.adb:331:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Int64 (function)
  %t8 = getelementptr i8, ptr %this_s12258, i64 4  ; field
  %t9 = load i64, ptr %t8  ; .Handle
  ; apply int (type conversion)
  %t10 = load i32, ptr %index_s12259, !range !7
  ; bound check omitted: the operands confine the value to int
  %t11 = load i64, ptr %value_s12260
  %t12 = call i32 @sparrow__sqlite__c_bind_int64_s2473905138(i64 %t9, i32 %t10, i64 %t11)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12258, i32 %t12)
  ret void
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:334:4]
; ============================================================
define void @sparrow__sqlite__bind_s3838589300(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, double %p2) {
entry:
  %index_s12262 = alloca i32
  %value_s12263 = alloca double
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L260, label %L259, !prof !1  ; stack extent probe
L259:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L260
L260:
  %this_s12261 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12262
  store double %p2, ptr %value_s12263
  ; [sparrow-sqlite.adb:335:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12261)
  ; [sparrow-sqlite.adb:336:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load double, ptr %value_s12263
  %t8 = call double @llvm.fabs.f64(double %t7)
  %t9 = fcmp olt double %t8, 0x7FF0000000000000  ; 'VALID: finite
  %t10 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t10, 0
  %t13 = xor i1 %t12, 1
  %t11 = zext i1 %t13 to i8
  %t14 = icmp ne i8 %t11, 0
  br i1 %t14, label %L262, label %L263  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L262:
  ; [sparrow-sqlite.adb:337:10]
  ; RAISE sparrow__sqlite__database_error
  %t15 = getelementptr [19 x i8], ptr @.str27, i64 0, i64 0
  store ptr %t15, ptr @__pending_detail  ; the next raise's message
  %t16 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t16)  ; raise statement
  unreachable
L263:
  br label %L261
  ; -- END IF
L261:
  ; [sparrow-sqlite.adb:339:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Double (function)
  %t19 = getelementptr i8, ptr %this_s12261, i64 4  ; field
  %t20 = load i64, ptr %t19  ; .Handle
  ; apply int (type conversion)
  %t21 = load i32, ptr %index_s12262, !range !7
  ; bound check omitted: the operands confine the value to int
  ; apply double (type conversion)
  %t22 = load double, ptr %value_s12263
  %t23 = call i32 @sparrow__sqlite__c_bind_double_s2436562572(i64 %t20, i32 %t21, double %t22)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12261, i32 %t23)
  ret void
}


; ============================================================
; PROCEDURE Bind
  ; [sparrow-sqlite.adb:342:4]
; ============================================================
define void @sparrow__sqlite__bind_s4181353113(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, i8 %p2) {
entry:
  %index_s12265 = alloca i32
  %value_s12266 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L265, label %L264, !prof !1  ; stack extent probe
L264:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L265
L265:
  %this_s12264 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12265
  store i8 %p2, ptr %value_s12266
  ; [sparrow-sqlite.adb:343:7]
  ; CALL Bind
  ; apply Bind (procedure)
  %t6 = load i32, ptr %index_s12265, !range !7
  ; [sparrow-sqlite.adb:343:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t7 = load i8, ptr %value_s12266
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L267, label %L268  ; IF expression condition
L267:
  %t9 = add i32 0, 1
  %t10 = sext i32 %t9 to i64
  br label %L269
L269:
  br label %L266
L268:
  %t11 = add i32 0, 0
  %t12 = sext i32 %t11 to i64
  br label %L270
L270:
  br label %L266
L266:
  %t13 = phi i64 [ %t10, %L269 ], [ %t12, %L270 ]
  call void @sparrow__sqlite__bind_s3050741307(ptr %this_s12264, i32 %t6, i64 %t13)
  ret void
}


; ============================================================
; PROCEDURE Bind_Blob
  ; [sparrow-sqlite.adb:346:4]
; ============================================================
define void @sparrow__sqlite__bind_blob_s2316781624(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1, {ptr, ptr} %p2) {
entry:
  %index_s12268 = alloca i32
  %value_s12269 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L272, label %L271, !prof !1  ; stack extent probe
L271:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L272
L272:
  %this_s12267 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12268
  store {ptr, ptr} %p2, ptr %value_s12269
  ; [sparrow-sqlite.adb:347:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12267)
  ; [sparrow-sqlite.adb:348:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %value_s12269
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
  %t19 = add i32 0, 2147483647  ; Last'LAST
  %t21 = sext i32 %t19 to i64
  %t20 = icmp sge i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L274, label %L275  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L274:
  ; [sparrow-sqlite.adb:349:10]
  ; RAISE sparrow__sqlite__database_error
  %t24 = getelementptr [20 x i8], ptr @.str28, i64 0, i64 0
  store ptr %t24, ptr @__pending_detail  ; the next raise's message
  %t25 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t25)  ; raise statement
  unreachable
L275:
  br label %L273
  ; -- END IF
L273:
  ; [sparrow-sqlite.adb:351:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Blob (function)
  %t28 = getelementptr i8, ptr %this_s12267, i64 4  ; field
  %t29 = load i64, ptr %t28  ; .Handle
  ; apply int (type conversion)
  %t30 = load i32, ptr %index_s12268, !range !7
  ; bound check omitted: the operands confine the value to int
  ; apply Address_Of (function)
  %t31 = load {ptr, ptr}, ptr %value_s12269
  %t32 = call i64 @sparrow__sqlite__address_of_s3915647011({ptr, ptr} %t31)
  ; apply int (type conversion)
  %t34 = load {ptr, ptr}, ptr %value_s12269
  %a.bounds.35 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %t40 = sext i32 %a1.first.37 to i64
  %t41 = sext i32 %a1.last.39 to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t48 = sext i32 -2147483648 to i64
  %t49 = sext i32 2147483647 to i64
  %t50 = icmp sge i64 %t45, %t48
  %t51 = icmp sle i64 %t45, %t49
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L277, label %L276, !prof !1
L276:
  br label %L278
L278:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; bound check
  unreachable
L277:
  %t54 = trunc i64 %t45 to i32
  %t55 = load i64, ptr @sparrow__sqlite__transient
  %t56 = call i32 @sparrow__sqlite__c_bind_blob_s3663057812(i64 %t29, i32 %t30, i64 %t32, i32 %t54, i64 %t55)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12267, i32 %t56)
  ret void
}


; ============================================================
; PROCEDURE Bind_Null
  ; [sparrow-sqlite.adb:354:4]
; ============================================================
define void @sparrow__sqlite__bind_null_s3895326050(ptr nonnull noalias dereferenceable(13) %p0, i32 %p1) {
entry:
  %index_s12271 = alloca i32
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
  %this_s12270 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %index_s12271
  ; [sparrow-sqlite.adb:355:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12270)
  ; [sparrow-sqlite.adb:356:7]
  ; CALL Bound
  ; apply Bound (procedure)
  ; apply C_Bind_Null (function)
  %t8 = getelementptr i8, ptr %this_s12270, i64 4  ; field
  %t9 = load i64, ptr %t8  ; .Handle
  ; apply int (type conversion)
  %t10 = load i32, ptr %index_s12271, !range !7
  ; bound check omitted: the operands confine the value to int
  %t11 = call i32 @sparrow__sqlite__c_bind_null_s2227016965(i64 %t9, i32 %t10)
  call void @sparrow__sqlite__bound_s3602526392(ptr %this_s12270, i32 %t11)
  ret void
}


; ============================================================
; FUNCTION Next_Row
  ; [sparrow-sqlite.adb:359:4]
; ============================================================
define i8 @sparrow__sqlite__next_row_s3890650262(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12273 = alloca i32
  %ignored_s12274 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L282, label %L281, !prof !1  ; stack extent probe
L281:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L282
L282:
  %this_s12272 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:360:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:362:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12272)
  ; [sparrow-sqlite.adb:363:7]
  ; ASSIGN Code :=
  ; apply C_Step (function)
  %t7 = getelementptr i8, ptr %this_s12272, i64 4  ; field
  %t8 = load i64, ptr %t7  ; .Handle
  %t9 = call i32 @sparrow__sqlite__c_step_s2296585664(i64 %t8)
  ; bound check omitted: the operands confine the value to int
  store i32 %t9, ptr %code_s12273  ; assignment
  ; [sparrow-sqlite.adb:364:7]
  ; ASSIGN .Has_Row :=
  %t12 = getelementptr i8, ptr %this_s12272, i64 12  ; field
  %t13 = load i32, ptr %code_s12273
  %t15 = icmp eq i32 %t13, 100
  %t16 = zext i1 %t15 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t16, ptr %t12  ; assignment
  ; [sparrow-sqlite.adb:365:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = load i32, ptr %code_s12273
  %t19 = icmp ne i32 %t17, 100
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_check286
Landthen_check286:
  br i1 %t21, label %Landthen_right284, label %Landthen_done285
Landthen_right284:
  %t22 = load i32, ptr %code_s12273
  %t24 = icmp ne i32 %t22, 101
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_merge287
Landthen_merge287:
  br label %Landthen_done285
Landthen_done285:
  %t27 = phi i1 [ false, %Landthen_check286 ], [ %t26, %Landthen_merge287 ]
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L288, label %L289  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L288:
  ; [sparrow-sqlite.adb:366:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-sqlite.adb:367:13]
  ; CONST Ignored : i32
  ; apply C_Reset (function)
  %t31 = getelementptr i8, ptr %this_s12272, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Handle
  %t33 = call i32 @sparrow__sqlite__c_reset_s2296585664(i64 %t32)
  ; bound check omitted: the operands confine the value to int
  store i32 %t33, ptr %ignored_s12274
  ; [sparrow-sqlite.adb:369:13]
  ; CALL Fail
  ; apply Fail (procedure)
  ; apply Connection (function)
  %t35 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12272)
  %t36 = load i32, ptr %code_s12273
  %t37 = getelementptr [4 x i8], ptr @.str29, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  call void @sparrow__sqlite__fail_s3611993838(i64 %t35, i32 %t36, {ptr, ptr} %fat)
  br label %L283
L289:
  br label %L283
  ; -- END IF
L283:
  ; [sparrow-sqlite.adb:372:7]
  ; RETURN from Next_Row
  %t41 = getelementptr i8, ptr %this_s12272, i64 12  ; field
  %t42 = load i8, ptr %t41  ; .Has_Row
  ret i8 %t42
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-sqlite.adb:375:4]
; ============================================================
define void @sparrow__sqlite__run_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) personality ptr @__ada_personality {
entry:
  %t6 = alloca ptr
  %t17 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L291, label %L290, !prof !1  ; stack extent probe
L290:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L291
L291:
  %this_s12275 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; -- setup exception handler for statement part
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L293
L295:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L294
L293:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-sqlite.adb:376:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L297
  ; -- loop header (L297)
L297:
  ; -- WHILE condition
  ; apply Next_Row (function)
  %t10 = invoke i8 @sparrow__sqlite__next_row_s3890650262(ptr %this_s12275)
          to label %L300 unwind label %L296
L300:
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L298, label %L299  ; WHILE cond -> body/exit
  ; -- loop body (L298)
L298:
  ; -- back to loop header
  br label %L297
  ; -- END LOOP (L299)
L299:
  ; [sparrow-sqlite.adb:379:7]
  ; CALL Reset
  ; apply Reset (procedure)
  invoke void @sparrow__sqlite__reset_s3348092449(ptr %this_s12275)
          to label %L301 unwind label %L296
L301:
  ; -- normal exit: leave the protected frame
  br label %L292
L296:
  %t13 = landingpad { ptr, i32 }
          cleanup
  br label %L295
L294:
  ; -- EXCEPTION handler entry (L294)
  %t14 = call i64 @__ada_current_exception()
  %t15 = ptrtoint ptr @__exc.abort to i64
  %t16 = icmp eq i64 %t14, %t15
  br i1 %t16, label %L302, label %L303, !prof !0
L303:
  call void @__ada_occurrence_capture(ptr %t17)  ; the occurrence this handler handles
  ; [sparrow-sqlite.adb:382:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Prepared (function)
  %t19 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12275)
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L305, label %L306  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L305:
  ; [sparrow-sqlite.adb:383:13]
  ; CALL Reset
  ; apply Reset (procedure)
  call void @sparrow__sqlite__reset_s3348092449(ptr %this_s12275)
  br label %L304
L306:
  br label %L304
  ; -- END IF
L304:
  ; [sparrow-sqlite.adb:385:10]
  call void @__ada_reraise_occurrence(ptr %t17)  ; the occurrence its handler handles
  unreachable
L302:
  call void @__ada_reraise()
  unreachable
L292:
  ret void
}


; ============================================================
; PROCEDURE Reset
  ; [sparrow-sqlite.adb:388:4]
; ============================================================
define void @sparrow__sqlite__reset_s3348092449(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
  %code_s12277 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L308, label %L307, !prof !1  ; stack extent probe
L307:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L308
L308:
  %this_s12276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:389:7]
  ; VAR Code : i32
  ; [sparrow-sqlite.adb:391:7]
  ; CALL Require_Prepared
  ; apply Require_Prepared (procedure)
  call void @sparrow__sqlite__require_prepared_s3348092449(ptr %this_s12276)
  ; [sparrow-sqlite.adb:392:7]
  ; ASSIGN Code :=
  ; apply C_Reset (function)
  %t7 = getelementptr i8, ptr %this_s12276, i64 4  ; field
  %t8 = load i64, ptr %t7  ; .Handle
  %t9 = call i32 @sparrow__sqlite__c_reset_s2296585664(i64 %t8)
  ; bound check omitted: the operands confine the value to int
  store i32 %t9, ptr %code_s12277  ; assignment
  ; [sparrow-sqlite.adb:393:7]
  ; CALL Check
  ; apply Check (procedure)
  ; apply Connection (function)
  %t12 = call i64 @sparrow__sqlite__connection_s2620241201(ptr %this_s12276)
  ; apply C_Clear_Bindings (function)
  %t14 = getelementptr i8, ptr %this_s12276, i64 4  ; field
  %t15 = load i64, ptr %t14  ; .Handle
  %t16 = call i32 @sparrow__sqlite__c_clear_bindings_s2296585664(i64 %t15)
  %t17 = getelementptr [5 x i8], ptr @.str30, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  call void @sparrow__sqlite__check_s3611993838(i64 %t12, i32 %t16, {ptr, ptr} %fat)
  ; [sparrow-sqlite.adb:394:7]
  ; ASSIGN .Has_Row :=
  %t21 = getelementptr i8, ptr %this_s12276, i64 12  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t21  ; assignment
  ret void
}


; ============================================================
; FUNCTION Column_Count
  ; [sparrow-sqlite.adb:400:4]
; ============================================================
define i32 @sparrow__sqlite__column_count_s3135163928(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L310, label %L309, !prof !1  ; stack extent probe
L309:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L310
L310:
  %this_s12278 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:401:7]
  ; RETURN from Column_Count
  ; [sparrow-sqlite.adb:401:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Prepared (function)
  %t6 = call i8 @sparrow__sqlite__is_prepared_s3890650262(ptr %this_s12278)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L312, label %L313  ; IF expression condition
L312:
  ; apply NATURAL (type conversion)
  ; apply C_Column_Count (function)
  %t9 = getelementptr i8, ptr %this_s12278, i64 4  ; field
  %t10 = load i64, ptr %t9  ; .Handle
  %t11 = call i32 @sparrow__sqlite__c_column_count_s2296585664(i64 %t10)
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L315, label %L314, !prof !1
L314:
  br label %L316
L316:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L315:
  br label %L317
L317:
  br label %L311
L313:
  %t18 = add i32 0, 0
  br label %L318
L318:
  br label %L311
L311:
  %t19 = phi i32 [ %t11, %L317 ], [ %t18, %L318 ]
  ret i32 %t19
}


; ============================================================
; FUNCTION Column_Name
  ; [sparrow-sqlite.adb:403:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__column_name_s3719727128(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12280 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L320, label %L319, !prof !1  ; stack extent probe
L319:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L320
L320:
  %this_s12279 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12280
  ; [sparrow-sqlite.adb:404:7]
  ; RETURN from Column_Name
  ; [sparrow-sqlite.adb:404:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %column_s12280, !range !7
  ; apply Column_Count (function)
  %t7 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %this_s12279)
  %t8 = icmp sle i32 %t5, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L322, label %L323  ; IF expression condition
L322:
  ; apply From_C (function)
  ; apply C_Column_Name (function)
  %t12 = getelementptr i8, ptr %this_s12279, i64 4  ; field
  %t13 = load i64, ptr %t12  ; .Handle
  ; apply int (type conversion)
  %t14 = load i32, ptr %column_s12280, !range !7
  %t15 = add i32 0, 1
  %t17 = sub nsw i32 %t14, %t15  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t18 = call i64 @sparrow__sqlite__c_column_name_s3292390774(i64 %t13, i32 %t17)
  %t19 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t18)
  br label %L324
L324:
  br label %L321
L323:
  %t20 = getelementptr [0 x i8], ptr @.str31, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  br label %L325
L325:
  br label %L321
L321:
  %t23 = phi {ptr, ptr} [ %t19, %L324 ], [ %fat, %L325 ]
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
  %t36 = mul i64 %t35, 1
  %a.block.bytes = add i64 %t36, 8  ; bounds and elements together
  %a.bounds.38 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.39 = getelementptr i8, ptr %a.bounds.38, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.38, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.39, ptr %a.data, i64 %t36, i1 false)
  %fat.data.40 = insertvalue {ptr, ptr} undef, ptr %a.data.39, 0
  %fat.41 = insertvalue {ptr, ptr} %fat.data.40, ptr %a.bounds.38, 1
  ret {ptr, ptr} %fat.41
}


; ============================================================
; FUNCTION Readable
  ; [sparrow-sqlite.adb:407:4]
; ============================================================
define i8 @sparrow__sqlite__readable_s4233086201(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12283 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L327, label %L326, !prof !1  ; stack extent probe
L326:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L327
L327:
  %this_s12282 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12283
  ; [sparrow-sqlite.adb:408:20]
  ; RETURN from Readable
  %t6 = getelementptr i8, ptr %this_s12282, i64 12  ; field
  %t7 = load i8, ptr %t6  ; .Has_Row
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check330
Landthen_check330:
  br i1 %t8, label %Landthen_right328, label %Landthen_done329
Landthen_right328:
  %t9 = load i32, ptr %column_s12283, !range !7
  ; apply Column_Count (function)
  %t11 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %this_s12282)
  %t12 = icmp sle i32 %t9, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Landthen_merge331
Landthen_merge331:
  br label %Landthen_done329
Landthen_done329:
  %t15 = phi i1 [ false, %Landthen_check330 ], [ %t14, %Landthen_merge331 ]
  %t16 = zext i1 %t15 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t16
}


; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:410:4]
; ============================================================
define i8 @sparrow__sqlite__is_null_s4233086201(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12285 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L333, label %L332, !prof !1  ; stack extent probe
L332:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L333
L333:
  %this_s12284 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12285
  ; [sparrow-sqlite.adb:411:35]
  ; RETURN from Is_Null
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12285, !range !7
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12284, i32 %t6)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check336
Lorelse_check336:
  br i1 %t11, label %Lorelse_done335, label %Lorelse_right334
Lorelse_right334:
  ; apply C_Column_Type (function)
  %t13 = getelementptr i8, ptr %this_s12284, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  ; apply int (type conversion)
  %t15 = load i32, ptr %column_s12285, !range !7
  %t16 = add i32 0, 1
  %t18 = sub nsw i32 %t15, %t16  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t19 = call i32 @sparrow__sqlite__c_column_type_s2227016965(i64 %t14, i32 %t18)
  %t21 = icmp eq i32 %t19, 5
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Lorelse_merge337
Lorelse_merge337:
  br label %Lorelse_done335
Lorelse_done335:
  %t24 = phi i1 [ true, %Lorelse_check336 ], [ %t23, %Lorelse_merge337 ]
  %t25 = zext i1 %t24 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t25
}


; ============================================================
; FUNCTION Copy
  ; [sparrow-sqlite.adb:414:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__copy_s2387679694(i64 %p0, i32 %p1) {
entry:
  %where_s12287 = alloca i64
  %length_s12288 = alloca i32
  %value__at_s12290 = alloca {ptr, ptr}  ; overlay address cell
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %where_s12287
  store i32 %p1, ptr %length_s12288
  ; [sparrow-sqlite.adb:415:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i64, ptr %where_s12287
  %t7 = icmp eq i64 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br label %Lorelse_check343
Lorelse_check343:
  br i1 %t9, label %Lorelse_done342, label %Lorelse_right341
Lorelse_right341:
  %t10 = load i32, ptr %length_s12288
  %t11 = add i32 0, 0
  %t12 = icmp sle i32 %t10, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br label %Lorelse_merge344
Lorelse_merge344:
  br label %Lorelse_done342
Lorelse_done342:
  %t15 = phi i1 [ true, %Lorelse_check343 ], [ %t14, %Lorelse_merge344 ]
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L345, label %L346  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L345:
  ; [sparrow-sqlite.adb:416:10]
  ; RETURN from Copy
  %t18 = getelementptr [0 x i8], ptr @.str32, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd21, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %t29 = sub i64 %t28, %t27
  %t30 = add i64 %t29, 1
  %t31 = icmp sgt i64 %t27, %t28
  %t32 = select i1 %t31, i64 0, i64 %t30
  %t33 = mul i64 %t32, 1
  %a.block.bytes = add i64 %t33, 8  ; bounds and elements together
  %a.bounds.35 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.36 = getelementptr i8, ptr %a.bounds.35, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.35, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.36, ptr %a.data, i64 %t33, i1 false)
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %a.data.36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr %a.bounds.35, 1
  ret {ptr, ptr} %fat.38
L346:
  br label %L340
  ; -- END IF
L340:
  ; [sparrow-sqlite.adb:418:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-sqlite.adb:419:59]
  ; FOR Value USE AT (overlay)
  %t39 = load i64, ptr %where_s12287
  %t40 = inttoptr i64 %t39 to ptr
  ; apply NATURAL (type conversion)
  %t42 = load i32, ptr %length_s12288
  %t45 = icmp sge i32 %t42, 0
  %t46 = icmp sle i32 %t42, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L348, label %L347, !prof !1
L347:
  br label %L349
L349:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t48)  ; bound check
  unreachable
L348:
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.50
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t42, ptr %a1.last.addr.51
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.53, ptr %value__at_s12290  ; the overlaid object, with its own subtype's bounds
  ; [sparrow-sqlite.adb:421:10]
  ; RETURN from Copy
  %t54 = load {ptr, ptr}, ptr %value__at_s12290
  %a.data.56 = extractvalue {ptr, ptr} %t54, 0
  %t57 = icmp eq ptr %a.data.56, null
  br i1 %t57, label %L350, label %L351, !prof !0
L350:
  br label %L349  ; access check (null dereference)
L351:
  %a.data.58 = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t54, 1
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
  %t70 = mul i64 %t69, 1
  %a.block.bytes.71 = add i64 %t70, 8  ; bounds and elements together
  %a.bounds.72 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.71)
  %a.data.73 = getelementptr i8, ptr %a.bounds.72, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.72, ptr %a.bounds.59, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.73, ptr %a.data.58, i64 %t70, i1 false)
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.72, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:425:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__bytes_s3719727128(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) {
entry:
  %column_s12292 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %where_s12293 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L353, label %L352, !prof !1  ; stack extent probe
L352:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L353
L353:
  %this_s12291 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12292
  ; [sparrow-sqlite.adb:426:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12292, !range !7
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12291, i32 %t6)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L355, label %L356  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L355:
  ; [sparrow-sqlite.adb:427:10]
  ; RETURN from Bytes
  %t12 = getelementptr [0 x i8], ptr @.str33, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
L356:
  br label %L354
  ; -- END IF
L354:
  ; [sparrow-sqlite.adb:429:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:430:10]
  ; CONST Where : i64
  ; apply C_Column_Blob (function)
  %t36 = getelementptr i8, ptr %this_s12291, i64 4  ; field
  %t37 = load i64, ptr %t36  ; .Handle
  ; apply int (type conversion)
  %t38 = load i32, ptr %column_s12292, !range !7
  %t39 = add i32 0, 1
  %t41 = sub nsw i32 %t38, %t39  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t42 = call i64 @sparrow__sqlite__c_column_blob_s3292390774(i64 %t37, i32 %t41)
  store i64 %t42, ptr %where_s12293
  ; [sparrow-sqlite.adb:432:10]
  ; RETURN from Bytes
  ; apply Copy (function)
  %t43 = load i64, ptr %where_s12293
  ; apply C_Column_Bytes (function)
  %t45 = getelementptr i8, ptr %this_s12291, i64 4  ; field
  %t46 = load i64, ptr %t45  ; .Handle
  ; apply int (type conversion)
  %t47 = load i32, ptr %column_s12292, !range !7
  %t48 = add i32 0, 1
  %t50 = sub nsw i32 %t47, %t48  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t51 = call i32 @sparrow__sqlite__c_column_bytes_s2227016965(i64 %t46, i32 %t50)
  %t52 = call {ptr, ptr} @sparrow__sqlite__copy_s2387679694(i64 %t43, i32 %t51)
  %a.data.53 = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = sext i32 %a1.first.56 to i64
  %t60 = sext i32 %a1.last.58 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = mul i64 %t64, 1
  %a.block.bytes.66 = add i64 %t65, 8  ; bounds and elements together
  %a.bounds.67 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.66)
  %a.data.68 = getelementptr i8, ptr %a.bounds.67, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.67, ptr %a.bounds.54, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.68, ptr %a.data.53, i64 %t65, i1 false)
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %a.data.68, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr %a.bounds.67, 1
  ret {ptr, ptr} %fat.70
}


; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:436:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) {
entry:
  %column_s12295 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %where_s12296 = alloca i64
  %value_s12297 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L358, label %L357, !prof !1  ; stack extent probe
L357:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L358
L358:
  %this_s12294 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12295
  ; [sparrow-sqlite.adb:437:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12295, !range !7
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12294, i32 %t6)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L360, label %L361  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L360:
  ; [sparrow-sqlite.adb:438:10]
  ; RETURN from Text
  %t12 = getelementptr [0 x i8], ptr @.str34, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
L361:
  br label %L359
  ; -- END IF
L359:
  ; [sparrow-sqlite.adb:440:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:441:10]
  ; CONST Where : i64
  ; apply C_Column_Text (function)
  %t36 = getelementptr i8, ptr %this_s12294, i64 4  ; field
  %t37 = load i64, ptr %t36  ; .Handle
  ; apply int (type conversion)
  %t38 = load i32, ptr %column_s12295, !range !7
  %t39 = add i32 0, 1
  %t41 = sub nsw i32 %t38, %t39  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t42 = call i64 @sparrow__sqlite__c_column_text_s3292390774(i64 %t37, i32 %t41)
  store i64 %t42, ptr %where_s12296
  ; [sparrow-sqlite.adb:442:10]
  ; CONST Value : {ptr, ptr}
  ; apply Copy (function)
  %t43 = load i64, ptr %where_s12296
  ; apply C_Column_Bytes (function)
  %t45 = getelementptr i8, ptr %this_s12294, i64 4  ; field
  %t46 = load i64, ptr %t45  ; .Handle
  ; apply int (type conversion)
  %t47 = load i32, ptr %column_s12295, !range !7
  %t48 = add i32 0, 1
  %t50 = sub nsw i32 %t47, %t48  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t51 = call i32 @sparrow__sqlite__c_column_bytes_s2227016965(i64 %t46, i32 %t50)
  %t52 = call {ptr, ptr} @sparrow__sqlite__copy_s2387679694(i64 %t43, i32 %t51)
  store {ptr, ptr} %t52, ptr %value_s12297  ; the object IS the result
  ; [sparrow-sqlite.adb:444:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Valid_Utf8 (function)
  %t53 = load {ptr, ptr}, ptr %value_s12297
  %t54 = call i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %t53)
  %t56 = icmp ne i8 %t54, 0
  %t57 = xor i1 %t56, 1
  %t55 = zext i1 %t57 to i8
  %t58 = icmp ne i8 %t55, 0
  br i1 %t58, label %L363, label %L364  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L363:
  ; [sparrow-sqlite.adb:445:13]
  ; RAISE sparrow__sqlite__database_error
  %t59 = getelementptr [6 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr @.bnd24, 1
  %t63 = load i32, ptr %column_s12295, !range !7
  %t64 = sext i32 %t63 to i64
  %t65 = call {ptr, ptr} @__ada_integer_image(i64 %t64)  ; 'IMAGE
  %t66 = getelementptr [50 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd25, 1
  %a.bounds.69 = extractvalue {ptr, ptr} %fat.61, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %a.data.74 = extractvalue {ptr, ptr} %fat.61, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %a.data.80 = extractvalue {ptr, ptr} %t65, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %fat.68, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %a.data.86 = extractvalue {ptr, ptr} %fat.68, 0
  %t87 = sext i32 %a1.first.71 to i64
  %t88 = sext i32 %a1.last.73 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %t93 = sext i32 %a1.first.77 to i64
  %t94 = sext i32 %a1.last.79 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = add i64 %t92, %t98
  %t100 = sext i32 %a1.first.83 to i64
  %t101 = sext i32 %a1.last.85 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = add i64 %t99, %t105
  %t107 = icmp eq i64 %t92, 0
  %t108 = select i1 %t107, i32 %a1.first.77, i32 %a1.first.71  ; result low (null-left → right's low)
  %t109 = icmp eq i64 %t99, 0
  %t110 = select i1 %t109, i32 %a1.first.83, i32 %t108  ; result low (null-left → right's low)
  %t111 = sext i32 %t110 to i64
  %t112 = add i64 %t111, %t106
  %t113 = sub i64 %t112, 1  ; low + total_len - 1
  %t114 = sext i32 %a1.last.85 to i64
  %t115 = select i1 %t109, i64 %t114, i64 %t113  ; result high (null-left → right's high)
  %t116 = icmp ne i64 %t106, 0
  %t118 = sext i32 2147483647 to i64
  %t119 = icmp sgt i64 %t115, %t118
  %t120 = and i1 %t119, %t116  ; upper-bound check (non-null result)
  br i1 %t120, label %L365, label %L366, !prof !0
L365:
  br label %L367
L367:
  %t121 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t121)  ; catenation result upper bound exceeds index subtype
  unreachable
L366:
  %a.block.bytes.122 = add i64 %t106, 8  ; bounds and elements together
  %a.bounds.123 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.122)
  %a.data.124 = getelementptr i8, ptr %a.bounds.123, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.124, ptr %a.data.74, i64 %t92, i1 false)
  %t125 = getelementptr i8, ptr %a.data.124, i64 %t92
  call void @llvm.memcpy.p0.p0.i64(ptr %t125, ptr %a.data.80, i64 %t98, i1 false)
  %t126 = add i64 %t92, %t98  ; past operand 2
  %t127 = getelementptr i8, ptr %a.data.124, i64 %t126
  call void @llvm.memcpy.p0.p0.i64(ptr %t127, ptr %a.data.86, i64 %t105, i1 false)
  %t128 = trunc i64 %t115 to i32
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  store i32 %t110, ptr %a1.first.addr.129
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  store i32 %t128, ptr %a1.last.addr.130
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %a.data.124, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr %a.bounds.123, 1
  call void @__ada_pend_message({ptr, ptr} %fat.132)
  %t133 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t133)  ; raise statement
  unreachable
L364:
  br label %L362
  ; -- END IF
L362:
  ; [sparrow-sqlite.adb:447:10]
  ; RETURN from Text
  ; apply To_UTF8 (function)
  %t134 = load {ptr, ptr}, ptr %value_s12297
  %t135 = call {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr} %t134)
  %a.data.136 = extractvalue {ptr, ptr} %t135, 0
  %a.bounds.137 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %a1.last.addr.140 = getelementptr inbounds i32, ptr %a.bounds.137, i32 1
  %a1.last.141 = load i32, ptr %a1.last.addr.140
  %t142 = sext i32 %a1.first.139 to i64
  %t143 = sext i32 %a1.last.141 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %t148 = mul i64 %t147, 1
  %a.block.bytes.149 = add i64 %t148, 8  ; bounds and elements together
  %a.bounds.150 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.149)
  %a.data.151 = getelementptr i8, ptr %a.bounds.150, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.150, ptr %a.bounds.137, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.151, ptr %a.data.136, i64 %t148, i1 false)
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %a.data.151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr %a.bounds.150, 1
  ret {ptr, ptr} %fat.153
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:451:4]
; ============================================================
define i64 @sparrow__sqlite__integer_value_s2463450523(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12299 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L369, label %L368, !prof !1  ; stack extent probe
L368:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L369
L369:
  %this_s12298 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12299
  ; [sparrow-sqlite.adb:452:7]
  ; RETURN from Integer_Value
  ; [sparrow-sqlite.adb:452:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12299, !range !7
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12298, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L371, label %L372  ; IF expression condition
L371:
  ; apply C_Column_Int64 (function)
  %t10 = getelementptr i8, ptr %this_s12298, i64 4  ; field
  %t11 = load i64, ptr %t10  ; .Handle
  ; apply int (type conversion)
  %t12 = load i32, ptr %column_s12299, !range !7
  %t13 = add i32 0, 1
  %t15 = sub nsw i32 %t12, %t13  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t16 = call i64 @sparrow__sqlite__c_column_int64_s3433716113(i64 %t11, i32 %t15)
  br label %L373
L373:
  br label %L370
L372:
  %t17 = add i32 0, 0
  %t18 = sext i32 %t17 to i64
  br label %L374
L374:
  br label %L370
L370:
  %t19 = phi i64 [ %t16, %L373 ], [ %t18, %L374 ]
  ret i64 %t19
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:454:4]
; ============================================================
define double @sparrow__sqlite__float_value_s3679451924(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12301 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L376, label %L375, !prof !1  ; stack extent probe
L375:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L376
L376:
  %this_s12300 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12301
  ; [sparrow-sqlite.adb:455:7]
  ; RETURN from Float_Value
  ; [sparrow-sqlite.adb:455:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Readable (function)
  %t6 = load i32, ptr %column_s12301, !range !7
  %t7 = call i8 @sparrow__sqlite__readable_s4233086201(ptr %this_s12300, i32 %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L378, label %L379  ; IF expression condition
L378:
  ; apply LONG_FLOAT (type conversion)
  ; apply C_Column_Double (function)
  %t10 = getelementptr i8, ptr %this_s12300, i64 4  ; field
  %t11 = load i64, ptr %t10  ; .Handle
  ; apply int (type conversion)
  %t12 = load i32, ptr %column_s12301, !range !7
  %t13 = add i32 0, 1
  %t15 = sub nsw i32 %t12, %t13  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to int
  %t16 = call double @sparrow__sqlite__c_column_double_s3497875633(i64 %t11, i32 %t15)
  br label %L380
L380:
  br label %L377
L379:
  br label %L381
L381:
  br label %L377
L377:
  %t18 = phi double [ %t16, %L380 ], [ 0x0000000000000000, %L381 ]
  ret double %t18
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:457:4]
; ============================================================
define i8 @sparrow__sqlite__boolean_value_s4233086201(ptr nonnull readonly dereferenceable(13) %p0, i32 %p1) inlinehint {
entry:
  %column_s12303 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L383, label %L382, !prof !1  ; stack extent probe
L382:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L383
L383:
  %this_s12302 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12303
  ; [sparrow-sqlite.adb:457:113]
  ; RETURN from Boolean_Value
  ; apply Integer_Value (function)
  %t6 = load i32, ptr %column_s12303, !range !7
  %t7 = call i64 @sparrow__sqlite__integer_value_s2463450523(ptr %this_s12302, i32 %t6)
  %t8 = add i32 0, 0
  %t10 = sext i32 %t8 to i64
  %t9 = icmp ne i64 %t7, %t10
  %t11 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t11
}


; ============================================================
; FUNCTION Column_Index
  ; [sparrow-sqlite.adb:462:4]
; ============================================================
define i32 @sparrow__sqlite__column_index_s3018344464(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12305 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %column_s12306 = alloca i32  ; loop parameter
  %ss.mark.13 = alloca { ptr, i64, i64 }
  %t53 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L385, label %L384, !prof !1  ; stack extent probe
L384:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L385
L385:
  %this_s12304 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12305
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:464:7]
  ; FOR Column IN  ... LOOP
  ; -- storage for loop parameter Column
  ; -- compute range bounds
  %t7 = add i32 0, 1
  ; apply Column_Count (function)
  %t9 = call i32 @sparrow__sqlite__column_count_s3135163928(ptr %this_s12304)
  ; -- loop.entry: no iteration at all if the range is null
  %Column.range.null = icmp sgt i32 %t7, %t9
  br i1 %Column.range.null, label %L389, label %L386, !prof !5  ; -> loop.exit / loop.init
L386:
  store i32 %t7, ptr %column_s12306
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L387
L387:
  %t12 = load i32, ptr %column_s12306
  %ss.mark.entry.14 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.14, ptr %ss.mark.13
  ; [sparrow-sqlite.adb:465:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Column_Name (function)
  %t16 = load i32, ptr %column_s12306, !range !8
  %t19 = icmp sge i32 %t16, 1
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L392, label %L391, !prof !1
L391:
  br label %L393
L393:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; bound check
  unreachable
L392:
  %t23 = call {ptr, ptr} @sparrow__sqlite__column_name_s3719727128(ptr %this_s12304, i32 %t16)
  %t24 = load {ptr, ptr}, ptr %name_s12305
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
  %a.bounds.36 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t41 = sext i32 %a1.first.38 to i64
  %t42 = sext i32 %a1.last.40 to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = icmp eq i64 %t35, %t46
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.data.49 = extractvalue {ptr, ptr} %t24, 0
  %t50 = icmp eq i64 %t35, 0
  %t51 = icmp eq i64 %t46, 0
  %t52 = and i1 %t50, %t51
  store i1 %t47, ptr %t53
  br i1 %t47, label %L394, label %L395
L394:
  %t54 = call i32 @memcmp (ptr %a.data, ptr %a.data.49, i64 %t35)
  %t55 = icmp eq i32 %t54, 0
  store i1 %t55, ptr %t53
  br label %L395
L395:
  %t56 = load i1, ptr %t53
  %t57 = or i1 %t52, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L396, label %L397  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L396:
  ; [sparrow-sqlite.adb:466:13]
  ; RETURN from Column_Index
  %t60 = load i32, ptr %column_s12306, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t60
L397:
  br label %L390
  ; -- END IF
L390:
  %ss.mark.held.62 = load { ptr, i64, i64 }, ptr %ss.mark.13
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.62)  ; secondary stack master left
  br label %L388
L388:
  %Column.at.last = icmp eq i32 %t12, %t9
  br i1 %Column.at.last, label %L389, label %L398  ; -> loop.exit / loop.inc
L398:
  %t64 = add nsw i32 %t12, 1
  store i32 %t64, ptr %column_s12306
  br label %L387
L389:
  ; [sparrow-sqlite.adb:469:7]
  ; RETURN from Column_Index
  %t65 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held.66 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.66)  ; leaving every secondary stack master
  ret i32 %t65
}


; ============================================================
; FUNCTION Named
  ; [sparrow-sqlite.adb:472:4]
; ============================================================
define i32 @sparrow__sqlite__named_s3018344464(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12309 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %column_s12310 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L400, label %L399, !prof !1  ; stack extent probe
L399:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L400
L400:
  %this_s12308 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12309
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-sqlite.adb:473:7]
  ; CONST Column : i32
  ; apply Column_Index (function)
  %t8 = load {ptr, ptr}, ptr %name_s12309
  %t9 = call i32 @sparrow__sqlite__column_index_s3018344464(ptr %this_s12308, {ptr, ptr} %t8)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t9, ptr %column_s12310
  ; [sparrow-sqlite.adb:475:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load i32, ptr %column_s12310, !range !8
  %t11 = add i32 0, 0
  %t12 = icmp eq i32 %t10, %t11
  %t13 = zext i1 %t12 to i8
  %t14 = icmp ne i8 %t13, 0
  br i1 %t14, label %L402, label %L403  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L402:
  ; [sparrow-sqlite.adb:476:10]
  ; RAISE sparrow__sqlite__database_error
  ; apply To_String (function)
  %t15 = getelementptr [35 x i8], ptr @.str37, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd26, 1
  %t18 = load {ptr, ptr}, ptr %name_s12309
  %t19 = getelementptr [1 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd27, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %a.data.33 = extractvalue {ptr, ptr} %t18, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %fat.21, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %a.data.39 = extractvalue {ptr, ptr} %fat.21, 0
  %t40 = sext i32 %a1.first to i64
  %t41 = sext i32 %a1.last to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = sext i32 %a1.first.30 to i64
  %t47 = sext i32 %a1.last.32 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = add i64 %t45, %t51
  %t53 = sext i32 %a1.first.36 to i64
  %t54 = sext i32 %a1.last.38 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = add i64 %t52, %t58
  %t60 = icmp eq i64 %t45, 0
  %t61 = select i1 %t60, i32 %a1.first.30, i32 %a1.first  ; result low (null-left → right's low)
  %t62 = icmp eq i64 %t52, 0
  %t63 = select i1 %t62, i32 %a1.first.36, i32 %t61  ; result low (null-left → right's low)
  %t64 = sext i32 %t63 to i64
  %t65 = add i64 %t64, %t59
  %t66 = sub i64 %t65, 1  ; low + total_len - 1
  %t67 = sext i32 %a1.last.38 to i64
  %t68 = select i1 %t62, i64 %t67, i64 %t66  ; result high (null-left → right's high)
  %t69 = icmp ne i64 %t59, 0
  %t71 = sext i32 2147483647 to i64
  %t72 = icmp sgt i64 %t68, %t71
  %t73 = and i1 %t72, %t69  ; upper-bound check (non-null result)
  br i1 %t73, label %L404, label %L405, !prof !0
L404:
  br label %L406
L406:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; catenation result upper bound exceeds index subtype
  unreachable
L405:
  %a.block.bytes = add i64 %t59, 8  ; bounds and elements together
  %a.bounds.76 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.77 = getelementptr i8, ptr %a.bounds.76, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.77, ptr %a.data, i64 %t45, i1 false)
  %t78 = getelementptr i8, ptr %a.data.77, i64 %t45
  call void @llvm.memcpy.p0.p0.i64(ptr %t78, ptr %a.data.33, i64 %t51, i1 false)
  %t79 = add i64 %t45, %t51  ; past operand 2
  %t80 = getelementptr i8, ptr %a.data.77, i64 %t79
  call void @llvm.memcpy.p0.p0.i64(ptr %t80, ptr %a.data.39, i64 %t58, i1 false)
  %t81 = trunc i64 %t68 to i32
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  store i32 %t63, ptr %a1.first.addr.82
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  store i32 %t81, ptr %a1.last.addr.83
  %fat.data.84 = insertvalue {ptr, ptr} undef, ptr %a.data.77, 0
  %fat.85 = insertvalue {ptr, ptr} %fat.data.84, ptr %a.bounds.76, 1
  %t86 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.85)
  call void @__ada_pend_message({ptr, ptr} %t86)
  %t87 = ptrtoint ptr @__exc.sparrow__sqlite__database_error to i64
  call void @__ada_raise(i64 %t87)  ; raise statement
  unreachable
L403:
  br label %L401
  ; -- END IF
L401:
  ; [sparrow-sqlite.adb:478:7]
  ; RETURN from Named
  %t88 = load i32, ptr %column_s12310, !range !8
  %t91 = icmp sge i32 %t88, 1
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L408, label %L407, !prof !1
L407:
  br label %L406  ; bound check
L408:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t88
}


; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:481:4]
; ============================================================
define i8 @sparrow__sqlite__is_null_s2722288526(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12312 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L410, label %L409, !prof !1  ; stack extent probe
L409:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L410
L410:
  %this_s12311 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12312
  ; [sparrow-sqlite.adb:481:79]
  ; RETURN from Is_Null
  ; apply Is_Null (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12312
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12311, {ptr, ptr} %t7)
  %t9 = call i8 @sparrow__sqlite__is_null_s4233086201(ptr %this_s12311, i32 %t8)
  ret i8 %t9
}


; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:482:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12314 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L412, label %L411, !prof !1  ; stack extent probe
L411:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L412
L412:
  %this_s12313 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12314
  ; [sparrow-sqlite.adb:482:74]
  ; RETURN from Text
  ; apply Text (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12314
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12313, {ptr, ptr} %t7)
  %t9 = call {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr %this_s12313, i32 %t8)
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
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.24, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:483:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__bytes_s3067636079(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12316 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L414, label %L413, !prof !1  ; stack extent probe
L413:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L414
L414:
  %this_s12315 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12316
  ; [sparrow-sqlite.adb:483:71]
  ; RETURN from Bytes
  ; apply Bytes (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12316
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12315, {ptr, ptr} %t7)
  %t9 = call {ptr, ptr} @sparrow__sqlite__bytes_s3719727128(ptr %this_s12315, i32 %t8)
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
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.25, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.24, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:484:4]
; ============================================================
define i64 @sparrow__sqlite__integer_value_s3206698014(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12318 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L416, label %L415, !prof !1  ; stack extent probe
L415:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L416
L416:
  %this_s12317 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12318
  ; [sparrow-sqlite.adb:485:21]
  ; RETURN from Integer_Value
  ; apply Integer_Value (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12318
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12317, {ptr, ptr} %t7)
  %t9 = call i64 @sparrow__sqlite__integer_value_s2463450523(ptr %this_s12317, i32 %t8)
  ret i64 %t9
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:486:4]
; ============================================================
define double @sparrow__sqlite__float_value_s3569268813(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12320 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L418, label %L417, !prof !1  ; stack extent probe
L417:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L418
L418:
  %this_s12319 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12320
  ; [sparrow-sqlite.adb:487:19]
  ; RETURN from Float_Value
  ; apply Float_Value (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12320
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12319, {ptr, ptr} %t7)
  %t9 = call double @sparrow__sqlite__float_value_s3679451924(ptr %this_s12319, i32 %t8)
  ret double %t9
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:488:4]
; ============================================================
define i8 @sparrow__sqlite__boolean_value_s2722288526(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12322 = alloca {ptr, ptr}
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
  %this_s12321 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12322
  ; [sparrow-sqlite.adb:489:21]
  ; RETURN from Boolean_Value
  ; apply Boolean_Value (function)
  ; apply Named (function)
  %t7 = load {ptr, ptr}, ptr %name_s12322
  %t8 = call i32 @sparrow__sqlite__named_s3018344464(ptr %this_s12321, {ptr, ptr} %t7)
  %t9 = call i8 @sparrow__sqlite__boolean_value_s4233086201(ptr %this_s12321, i32 %t8)
  ret i8 %t9
}


; ============================================================
; FUNCTION Number
  ; [sparrow-sqlite.adb:494:4]
; ============================================================
define i32 @sparrow__sqlite__number_s4114185721(ptr nonnull readonly nocapture dereferenceable(12) %p0) inlinehint {
entry:
  %this_s12323 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:494:57]
  ; RETURN from Number
  %t6 = getelementptr i8, ptr %this_s12323, i64 8  ; field
  %t7 = load i32, ptr %t6  ; .Position
  %t10 = icmp sge i32 %t7, 1
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L424, label %L423, !prof !1
L423:
  br label %L425
L425:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L424:
  ret i32 %t7
}


; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:496:4]
; ============================================================
define i8 @sparrow__sqlite__is_null_s3628469563(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12325 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L427, label %L426, !prof !1  ; stack extent probe
L426:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L427
L427:
  %this_s12324 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12325
  ; [sparrow-sqlite.adb:496:75]
  ; RETURN from Is_Null
  ; apply Is_Null (function)
  %t6 = getelementptr i8, ptr %this_s12324, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L428, label %L429, !prof !0
L428:
  br label %L430
L430:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L429:
  %t11 = load {ptr, ptr}, ptr %column_s12325
  %t12 = call i8 @sparrow__sqlite__is_null_s2722288526(ptr %t7, {ptr, ptr} %t11)
  ret i8 %t12
}


; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:497:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__text_s2861639120(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12327 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L432, label %L431, !prof !1  ; stack extent probe
L431:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L432
L432:
  %this_s12326 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12327
  ; [sparrow-sqlite.adb:497:70]
  ; RETURN from Text
  ; apply Text (function)
  %t6 = getelementptr i8, ptr %this_s12326, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L433, label %L434, !prof !0
L433:
  br label %L435
L435:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L434:
  %t11 = load {ptr, ptr}, ptr %column_s12327
  %t12 = call {ptr, ptr} @sparrow__sqlite__text_s3829127511(ptr %t7, {ptr, ptr} %t11)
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
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:498:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__bytes_s3582564410(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12329 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L437, label %L436, !prof !1  ; stack extent probe
L436:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L437
L437:
  %this_s12328 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12329
  ; [sparrow-sqlite.adb:498:67]
  ; RETURN from Bytes
  ; apply Bytes (function)
  %t6 = getelementptr i8, ptr %this_s12328, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L438, label %L439, !prof !0
L438:
  br label %L440
L440:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L439:
  %t11 = load {ptr, ptr}, ptr %column_s12329
  %t12 = call {ptr, ptr} @sparrow__sqlite__bytes_s3067636079(ptr %t7, {ptr, ptr} %t11)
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
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:499:4]
; ============================================================
define i64 @sparrow__sqlite__integer_value_s3938832477(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12331 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L442, label %L441, !prof !1  ; stack extent probe
L441:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L442
L442:
  %this_s12330 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12331
  ; [sparrow-sqlite.adb:500:21]
  ; RETURN from Integer_Value
  ; apply Integer_Value (function)
  %t6 = getelementptr i8, ptr %this_s12330, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L443, label %L444, !prof !0
L443:
  br label %L445
L445:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L444:
  %t11 = load {ptr, ptr}, ptr %column_s12331
  %t12 = call i64 @sparrow__sqlite__integer_value_s3206698014(ptr %t7, {ptr, ptr} %t11)
  ret i64 %t12
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:501:4]
; ============================================================
define double @sparrow__sqlite__float_value_s2468709578(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12333 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L447, label %L446, !prof !1  ; stack extent probe
L446:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L447
L447:
  %this_s12332 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12333
  ; [sparrow-sqlite.adb:501:86]
  ; RETURN from Float_Value
  ; apply Float_Value (function)
  %t6 = getelementptr i8, ptr %this_s12332, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L448, label %L449, !prof !0
L448:
  br label %L450
L450:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L449:
  %t11 = load {ptr, ptr}, ptr %column_s12333
  %t12 = call double @sparrow__sqlite__float_value_s3569268813(ptr %t7, {ptr, ptr} %t11)
  ret double %t12
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:502:4]
; ============================================================
define i8 @sparrow__sqlite__boolean_value_s3628469563(ptr nonnull readonly nocapture dereferenceable(12) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %column_s12335 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L452, label %L451, !prof !1  ; stack extent probe
L451:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L452
L452:
  %this_s12334 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %column_s12335
  ; [sparrow-sqlite.adb:502:87]
  ; RETURN from Boolean_Value
  ; apply Boolean_Value (function)
  %t6 = getelementptr i8, ptr %this_s12334, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L453, label %L454, !prof !0
L453:
  br label %L455
L455:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L454:
  %t11 = load {ptr, ptr}, ptr %column_s12335
  %t12 = call i8 @sparrow__sqlite__boolean_value_s2722288526(ptr %t7, {ptr, ptr} %t11)
  ret i8 %t12
}


; ============================================================
; FUNCTION Is_Null
  ; [sparrow-sqlite.adb:504:4]
; ============================================================
define i8 @sparrow__sqlite__is_null_s4285596608(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12337 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L457, label %L456, !prof !1  ; stack extent probe
L456:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L457
L457:
  %this_s12336 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12337
  ; [sparrow-sqlite.adb:504:80]
  ; RETURN from Is_Null
  ; apply Is_Null (function)
  %t6 = getelementptr i8, ptr %this_s12336, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L458, label %L459, !prof !0
L458:
  br label %L460
L460:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L459:
  %t11 = load i32, ptr %column_s12337, !range !7
  %t12 = call i8 @sparrow__sqlite__is_null_s4233086201(ptr %t7, i32 %t11)
  ret i8 %t12
}


; ============================================================
; FUNCTION Text
  ; [sparrow-sqlite.adb:505:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__text_s3354798917(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12339 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L462, label %L461, !prof !1  ; stack extent probe
L461:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L462
L462:
  %this_s12338 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12339
  ; [sparrow-sqlite.adb:505:75]
  ; RETURN from Text
  ; apply Text (function)
  %t6 = getelementptr i8, ptr %this_s12338, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L463, label %L464, !prof !0
L463:
  br label %L465
L465:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L464:
  %t11 = load i32, ptr %column_s12339, !range !7
  %t12 = call {ptr, ptr} @sparrow__sqlite__text_s2638541554(ptr %t7, i32 %t11)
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
; FUNCTION Bytes
  ; [sparrow-sqlite.adb:506:4]
; ============================================================
define {ptr, ptr} @sparrow__sqlite__bytes_s2619251257(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12341 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L467, label %L466, !prof !1  ; stack extent probe
L466:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L467
L467:
  %this_s12340 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12341
  ; [sparrow-sqlite.adb:506:72]
  ; RETURN from Bytes
  ; apply Bytes (function)
  %t6 = getelementptr i8, ptr %this_s12340, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L468, label %L469, !prof !0
L468:
  br label %L470
L470:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L469:
  %t11 = load i32, ptr %column_s12341, !range !7
  %t12 = call {ptr, ptr} @sparrow__sqlite__bytes_s3719727128(ptr %t7, i32 %t11)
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
; FUNCTION Integer_Value
  ; [sparrow-sqlite.adb:507:4]
; ============================================================
define i64 @sparrow__sqlite__integer_value_s4182419616(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12343 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L472, label %L471, !prof !1  ; stack extent probe
L471:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L472
L472:
  %this_s12342 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12343
  ; [sparrow-sqlite.adb:508:21]
  ; RETURN from Integer_Value
  ; apply Integer_Value (function)
  %t6 = getelementptr i8, ptr %this_s12342, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L473, label %L474, !prof !0
L473:
  br label %L475
L475:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L474:
  %t11 = load i32, ptr %column_s12343, !range !7
  %t12 = call i64 @sparrow__sqlite__integer_value_s2463450523(ptr %t7, i32 %t11)
  ret i64 %t12
}


; ============================================================
; FUNCTION Float_Value
  ; [sparrow-sqlite.adb:509:4]
; ============================================================
define double @sparrow__sqlite__float_value_s2251861779(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12345 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L477, label %L476, !prof !1  ; stack extent probe
L476:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L477
L477:
  %this_s12344 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12345
  ; [sparrow-sqlite.adb:510:19]
  ; RETURN from Float_Value
  ; apply Float_Value (function)
  %t6 = getelementptr i8, ptr %this_s12344, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L478, label %L479, !prof !0
L478:
  br label %L480
L480:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L479:
  %t11 = load i32, ptr %column_s12345, !range !7
  %t12 = call double @sparrow__sqlite__float_value_s3679451924(ptr %t7, i32 %t11)
  ret double %t12
}


; ============================================================
; FUNCTION Boolean_Value
  ; [sparrow-sqlite.adb:511:4]
; ============================================================
define i8 @sparrow__sqlite__boolean_value_s4285596608(ptr nonnull readonly nocapture dereferenceable(12) %p0, i32 %p1) inlinehint {
entry:
  %column_s12347 = alloca i32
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
  %this_s12346 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %column_s12347
  ; [sparrow-sqlite.adb:512:21]
  ; RETURN from Boolean_Value
  ; apply Boolean_Value (function)
  %t6 = getelementptr i8, ptr %this_s12346, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t9 = icmp eq ptr %t7, null
  br i1 %t9, label %L483, label %L484, !prof !0
L483:
  br label %L485
L485:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; access check (null dereference)
  unreachable
L484:
  %t11 = load i32, ptr %column_s12347, !range !7
  %t12 = call i8 @sparrow__sqlite__boolean_value_s4233086201(ptr %t7, i32 %t11)
  ret i8 %t12
}


; ============================================================
; FUNCTION Has_Element
  ; [sparrow-sqlite.adb:514:4]
; ============================================================
define i8 @sparrow__sqlite__has_element_s2714326755(ptr nonnull readonly nocapture dereferenceable(12) %p0) inlinehint nounwind uwtable {
entry:
  %position_s12348 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:514:85]
  ; RETURN from Has_Element
  %t6 = getelementptr i8, ptr %position_s12348, i64 0  ; field
  %t7 = load ptr, ptr %t6  ; .Source
  %t8 = inttoptr i64 0 to ptr
  %t9 = icmp ne ptr %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check490
Landthen_check490:
  br i1 %t11, label %Landthen_right488, label %Landthen_done489
Landthen_right488:
  %t13 = getelementptr i8, ptr %position_s12348, i64 8  ; field
  %t14 = load i32, ptr %t13  ; .Position
  %t15 = add i32 0, 0
  %t16 = icmp sgt i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br label %Landthen_merge491
Landthen_merge491:
  br label %Landthen_done489
Landthen_done489:
  %t19 = phi i1 [ false, %Landthen_check490 ], [ %t18, %Landthen_merge491 ]
  %t20 = zext i1 %t19 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t20
}


; ============================================================
; FUNCTION First
  ; [sparrow-sqlite.adb:516:4]
; ============================================================
define i96 @sparrow__sqlite__first_s3638731551(ptr nonnull readonly nocapture dereferenceable(12) %p0) inlinehint {
entry:
  %t5 = alloca [12 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L493, label %L492, !prof !1  ; stack extent probe
L492:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L493
L493:
  %object_s12349 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:517:7]
  ; RETURN from First
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = getelementptr i8, ptr %object_s12349, i64 4  ; field
  %t9 = load ptr, ptr %t8  ; .Source
  store ptr %t9, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 8  ; field
  ; [sparrow-sqlite.adb:517:46]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Next_Row (function)
  %t12 = getelementptr i8, ptr %object_s12349, i64 4  ; field
  %t13 = load ptr, ptr %t12  ; .Source
  %t14 = icmp eq ptr %t13, null
  br i1 %t14, label %L495, label %L496, !prof !0
L495:
  br label %L497
L497:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; access check (null dereference)
  unreachable
L496:
  %t16 = call i8 @sparrow__sqlite__next_row_s3890650262(ptr %t13)
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L498, label %L499  ; IF expression condition
L498:
  %t18 = add i32 0, 1
  br label %L500
L500:
  br label %L494
L499:
  %t19 = add i32 0, 0
  br label %L501
L501:
  br label %L494
L494:
  %t20 = phi i32 [ %t18, %L500 ], [ %t19, %L501 ]
  store i32 %t20, ptr %t10
  %t21 = load i96, ptr %t5, align 1  ; the result travels in registers
  ret i96 %t21
}


; ============================================================
; FUNCTION Next
  ; [sparrow-sqlite.adb:519:4]
; ============================================================
define i96 @sparrow__sqlite__next_s4102402502(ptr nonnull readonly nocapture dereferenceable(12) %p0, ptr nonnull readonly nocapture dereferenceable(12) %p1) inlinehint {
entry:
  %t5 = alloca [12 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L503, label %L502, !prof !1  ; stack extent probe
L502:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L503
L503:
  %object_s12350 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %position_s12351 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:520:7]
  ; RETURN from Next
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  %t8 = getelementptr i8, ptr %object_s12350, i64 4  ; field
  %t9 = load ptr, ptr %t8  ; .Source
  store ptr %t9, ptr %t6
  %t10 = getelementptr i8, ptr %t5, i64 8  ; field
  ; [sparrow-sqlite.adb:521:21]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t12 = getelementptr i8, ptr %position_s12351, i64 8  ; field
  %t13 = load i32, ptr %t12  ; .Position
  %t14 = add i32 0, 0
  %t15 = icmp sgt i32 %t13, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br label %Landthen_check507
Landthen_check507:
  br i1 %t17, label %Landthen_right505, label %Landthen_done506
Landthen_right505:
  ; apply Next_Row (function)
  %t19 = getelementptr i8, ptr %object_s12350, i64 4  ; field
  %t20 = load ptr, ptr %t19  ; .Source
  %t21 = icmp eq ptr %t20, null
  br i1 %t21, label %L508, label %L509, !prof !0
L508:
  br label %L510
L510:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; access check (null dereference)
  unreachable
L509:
  %t23 = call i8 @sparrow__sqlite__next_row_s3890650262(ptr %t20)
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_merge511
Landthen_merge511:
  br label %Landthen_done506
Landthen_done506:
  %t25 = phi i1 [ false, %Landthen_check507 ], [ %t24, %Landthen_merge511 ]
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L512, label %L513  ; IF expression condition
L512:
  %t29 = getelementptr i8, ptr %position_s12351, i64 8  ; field
  %t30 = load i32, ptr %t29  ; .Position
  %t31 = add i32 0, 1
  %t33 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t30, i32 %t31)
  %t34 = extractvalue {i32, i1} %t33, 0
  %t35 = extractvalue {i32, i1} %t33, 1
  br i1 %t35, label %L514, label %L515, !prof !0
L514:
  br label %L510  ; arithmetic overflow
L515:
  br label %L516
L516:
  br label %L504
L513:
  %t36 = add i32 0, 0
  br label %L517
L517:
  br label %L504
L504:
  %t37 = phi i32 [ %t34, %L516 ], [ %t36, %L517 ]
  store i32 %t37, ptr %t10
  %t38 = load i96, ptr %t5, align 1  ; the result travels in registers
  ret i96 %t38
}


; ============================================================
; FUNCTION Rows
  ; [sparrow-sqlite.adb:527:4]
; ============================================================
define i96 @sparrow__sqlite__rows_s3022592642(ptr nonnull noalias dereferenceable(13) %p0) inlinehint nounwind uwtable {
entry:
  %t5 = alloca [12 x i8]  ; record aggregate
  %t8 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %this_s12356 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-sqlite.adb:527:63]
  ; RETURN from Rows
  %t6 = getelementptr i8, ptr %t5, i64 4  ; field
  ; apply To_View (function)
  %t7 = ptrtoint ptr %this_s12356 to i64  ; 'ADDRESS
  store i64 %t7, ptr %t8  ; UC src
  %t9 = load ptr, ptr %t8  ; UC dst
  store ptr %t9, ptr %t6
  %t10 = load i96, ptr %t5, align 1  ; the result travels in registers
  ret i96 %t10
}


; Package body elaboration
define void @sparrow__sqlite___elab() nounwind uwtable {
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
  br label %L522
L524:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L523
L522:
  br label %L526
L526:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L527 [ i32 1, label %L528 ]
L528:
  store i32 0, ptr %t1
  br label %L529
L529:
  %t8 = call ptr @__ada_chain_detach (ptr @sparrow__sqlite__statement_view__collection)
  %t9 = icmp ne ptr %t8, null
  br i1 %t9, label %L530, label %L531
L530:
  %t10 = getelementptr i8, ptr %t8, i64 16
  invoke void @sparrow__sqlite__statement.finalize(ptr %t10)
          to label %L532 unwind label %L525
L532:
  br label %L529
L531:
  br label %L526
L525:
  %t11 = landingpad { ptr, i32 }
          cleanup
  br label %L524
L523:
  store i8 1, ptr @__finalize_failed
  br label %L526
L527:
  %t12 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L533, label %L534, !prof !0
L533:
  br label %L535
L535:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; a Finalize propagated an exception
  unreachable
L534:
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
@sparrow__sqlite__c_open_s4144502549.elab = linkonce_odr global i1 false
@sparrow__sqlite__c_exec_s3431421382.elab = linkonce_odr global i1 false
@sparrow__sqlite__has_nul_s3862502820.elab = linkonce_odr global i1 false
@sparrow__sqlite__fail_s3611993838.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__sqlite__check_s3611993838.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [29 x i8] c"the database is already open\00", align 2
@.str4 = private unnamed_addr constant [44 x i8] c"a database path cannot hold a NUL character\00", align 2
@.str5 = private unnamed_addr constant [13 x i8] c"out of memory", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [12 x i8] c"cannot open ", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"open", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [24 x i8] c"PRAGMA foreign_keys = ON", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [25 x i8] c"PRAGMA journal_mode = WAL", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [4 x i8] c"open", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [27 x i8] c"PRAGMA synchronous = NORMAL", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@sparrow__sqlite__require_open_s3041807513.elab = linkonce_odr global i1 false
@.str13 = private unnamed_addr constant [25 x i8] c"the database is not open\00", align 2
@.str14 = private unnamed_addr constant [37 x i8] c"SQL text cannot hold a NUL character\00", align 2
@.str15 = private unnamed_addr constant [6 x i8] c"script", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [15 x i8] c"BEGIN IMMEDIATE", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [5 x i8] c"BEGIN", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [6 x i8] c"COMMIT", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [8 x i8] c"ROLLBACK", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [16 x i8] c"prepare: no SQL\00", align 2
@.str21 = private unnamed_addr constant [7 x i8] c"prepare", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [36 x i8] c"prepare: the SQL holds no statement\00", align 2
@.str23 = private unnamed_addr constant [62 x i8] c"prepare: one statement at a time (use Run_Script for several)\00", align 2
@sparrow__sqlite__connection_s2620241201.elab = linkonce_odr global i1 false
@sparrow__sqlite__require_prepared_s3348092449.elab = linkonce_odr global i1 false
@.str24 = private unnamed_addr constant [30 x i8] c"the statement is not prepared\00", align 2
@sparrow__sqlite__bound_s3602526392.elab = linkonce_odr global i1 false
@.str25 = private unnamed_addr constant [4 x i8] c"bind", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__sqlite__address_of_s3915647011.elab = linkonce_odr global i1 false
@.str26 = private unnamed_addr constant [20 x i8] c"bind: text too long\00", align 2
@.str27 = private unnamed_addr constant [19 x i8] c"bind: not a number\00", align 2
@.str28 = private unnamed_addr constant [20 x i8] c"bind: blob too long\00", align 2
@.str29 = private unnamed_addr constant [4 x i8] c"step", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [5 x i8] c"reset", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__sqlite__readable_s4233086201.elab = linkonce_odr global i1 false
@sparrow__sqlite__copy_s2387679694.elab = linkonce_odr global i1 false
@.str32 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [6 x i8] c"column", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [50 x i8] c" holds text that is not UTF-8 (read it with Bytes)", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@sparrow__sqlite__named_s3018344464.elab = linkonce_odr global i1 false
@.str37 = private unnamed_addr constant [35 x i8] c"the statement has no column named \22", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 35]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1238, label %L1237, !prof !1  ; stack extent probe
L1237:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1238
L1238:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1240, label %L1239, !prof !1
L1239:
  br label %L1241
L1241:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1240:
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
define linkonce_odr void @sparrow__sqlite__statement.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1260
L1262:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1261
L1260:
  invoke void @sparrow__sqlite__finalize_s3348092449(ptr %t1)
          to label %L1264 unwind label %L1263
L1264:
  br label %L1265
L1263:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1262
L1261:
  store i8 1, ptr @__finalize_failed
  br label %L1265
L1265:
  ret void
}

!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 -128}
!10 = !{i8 0, i8 3}
