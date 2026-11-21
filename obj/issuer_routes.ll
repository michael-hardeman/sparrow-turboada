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
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare double @sparrow__floor_s2973613743(double)
declare double @sparrow__ceiling_s2973613743(double)
declare double @sparrow__truncation_s2973613743(double)
@sparrow__version = external global {ptr, ptr}
declare {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr}, i8)
declare void @sparrow__base64__decode_s4034653504({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
declare void @sparrow__buffers__free_s2370060905(ptr nonnull)
declare void @sparrow__buffers__free_s3262354864(ptr nonnull)
declare void @sparrow__buffers__allocate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__truncate_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__append_big_endian_s4261311799(ptr nonnull dereferenceable(21), i16)
declare void @sparrow__buffers__append_big_endian_s3926105193(ptr nonnull dereferenceable(21), i32)
declare void @sparrow__buffers__append_big_endian_s4262150442(ptr nonnull dereferenceable(21), i64)
declare void @sparrow__buffers__overwrite_big_endian_s3486034610(ptr nonnull dereferenceable(21), i32, i32)
@sparrow__crypto__public_keys__no_public_key = external global ptr
declare i8 @sparrow__crypto__public_keys__kind_s4177502218(ptr nonnull readonly dereferenceable(13))
declare ptr @sparrow__crypto__public_keys__rsa_key_s3216207632({ptr, ptr}, {ptr, ptr})
declare ptr @sparrow__crypto__public_keys__ec_p256_key_s3216207632({ptr, ptr}, {ptr, ptr})
declare ptr @sparrow__crypto__public_keys__ed25519_key_s2352694566({ptr, ptr})
declare ptr @sparrow__crypto__public_keys__from_pem_s2352694566({ptr, ptr})
declare i8 @sparrow__crypto__public_keys__verify_s4133295541(ptr nonnull readonly dereferenceable(13), {ptr, ptr}, {ptr, ptr})
declare i8 @sparrow__crypto__public_keys__kind_s3009508704(ptr nonnull readonly dereferenceable(13))
declare ptr @sparrow__crypto__public_keys__private_from_pem_s3413633030({ptr, ptr})
declare ptr @sparrow__crypto__public_keys__ed25519_private_s3413633030({ptr, ptr})
declare ptr @sparrow__crypto__public_keys__public_of_s2157902583(ptr nonnull readonly dereferenceable(13))
declare {ptr, ptr} @sparrow__crypto__public_keys__sign_s2749283100(ptr nonnull readonly dereferenceable(13), {ptr, ptr})
declare void @sparrow__crypto__random__fill_s2428157781(ptr nonnull)
declare void @sparrow__crypto__random__token_s2159667787(i32, ptr nonnull, ptr nonnull dereferenceable(4))
declare i256 @sparrow__crypto__signatures__public_of_s2511072277(ptr nonnull readonly dereferenceable(32))
declare i512 @sparrow__crypto__signatures__sign_s2676459095(ptr nonnull readonly dereferenceable(32), {ptr, ptr})
declare i8 @sparrow__crypto__signatures__verify_s2526997186(ptr nonnull readonly dereferenceable(32), {ptr, ptr}, {ptr, ptr})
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
@sparrow__jwt__key_sets__empty_set = external global ptr
declare ptr @sparrow__jwt__key_sets__parse_jwks_s2945088896({ptr, ptr})
declare void @sparrow__jwt__key_sets__add_s2745444797(ptr nonnull dereferenceable(16), {ptr, ptr}, ptr nonnull readonly dereferenceable(13))
declare i32 @sparrow__jwt__key_sets__count_s3531484657(ptr nonnull readonly dereferenceable(16))
declare i8 @sparrow__jwt__key_sets__has_key_s2508671827(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__key_sets__key_id_of_s2511072277({ptr, ptr})
declare void @sparrow__jwt__key_sets__verify_s2620633913(ptr nonnull readonly dereferenceable(16), {ptr, ptr}, i64, ptr nonnull, ptr nonnull dereferenceable(1), i8)
declare {ptr, ptr} @sparrow__jwt__key_sets__sign_s3410771930(ptr nonnull readonly dereferenceable(13), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__jwt__key_sets__algorithm_of_s2924439969(i8)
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

  ; [issuer_routes.adb:21:4]
  ; CONST Issuer : {ptr, ptr}
@issuer_routes__issuer = global {ptr, ptr} zeroinitializer, align 4
  ; [issuer_routes.adb:22:4]
  ; CONST Lifetime : i32
  ; [issuer_routes.adb:24:4]
  ; VAR Seed : ptr
@issuer_routes__seed = global [32 x i8] zeroinitializer, align 4

; ============================================================
; FUNCTION Public_X
  ; [issuer_routes.adb:27:4]
; ============================================================
define {ptr, ptr} @issuer_routes__public_x_s3376723893() inlinehint {
entry:
  %t7 = alloca i256, align 8  ; the result came back as a value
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
  ; [issuer_routes.adb:28:29]
  ; RETURN from Public_X
  ; apply Encode (function)
  ; apply Public_Of (function)
  %t6 = call i256 @sparrow__crypto__signatures__public_of_s2511072277(ptr @issuer_routes__seed)
  store i256 %t6, ptr %t7, align 8
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t11 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %fat, i8 1)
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
; FUNCTION Key_Id
  ; [issuer_routes.adb:29:4]
; ============================================================
define {ptr, ptr} @issuer_routes__key_id_s3376723893() inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  ; [issuer_routes.adb:29:44]
  ; RETURN from Key_Id
  ; apply Public_X (function)
  %t5 = call {ptr, ptr} @issuer_routes__public_x_s3376723893()
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = add i32 0, 1
  %t13 = add i32 0, 12
  %t14 = icmp slt i32 %t12, %a1.first
  %t15 = icmp sgt i32 %t12, %a1.last
  %t16 = or i1 %t14, %t15
  %t17 = icmp slt i32 %t13, %a1.first
  %t18 = or i1 %t16, %t17
  %t19 = icmp sgt i32 %t13, %a1.last
  %t20 = or i1 %t18, %t19
  %t21 = icmp sle i32 %t12, %t13
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; slice bound outside array
  unreachable
L6:
  %t24 = sub i32 %t12, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t24  ; &A (slice'FIRST)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t12, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t13, ptr %a1.last.addr.28
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.31 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %fat, 1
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
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.46, ptr %a.data.31, i64 %t43, i1 false)
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %a.data.46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr %a.bounds.45, 1
  ret {ptr, ptr} %fat.48
}


; ============================================================
; PROCEDURE Key_Set
  ; [issuer_routes.adb:31:4]
; ============================================================
define void @issuer_routes__key_set_s2983952399(ptr nonnull readonly nocapture dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %t11 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t12 = load i64, ptr @__rt_cbnd_1
  store i64 %t12, ptr %t11
  %json_s15020 = alloca [203 x i8], align 8  ; record type
  %t22 = alloca ptr
  %t41 = alloca i64  ; element index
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
  %request_s15018 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15019 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [issuer_routes.adb:32:7]
  ; VAR Json : ptr
  %t9 = getelementptr i8, ptr %response_s15019, i64 23  ; field
  %t7 = getelementptr i8, ptr %t9, i64 0  ; 'Access
  %t10 = ptrtoint ptr %t7 to i64
  store i64 %t10, ptr @__rt_cbnd_1
  store i64 %t10, ptr %t11
  %t13 = getelementptr i8, ptr %json_s15020, i64 0
  call void @llvm.memset.p0.i64(ptr %t13, i8 0, i64 203, i1 false)  ; cleared
  %t14 = getelementptr i8, ptr %json_s15020, i64 0
  %t15 = load i64, ptr %t11
  %t16 = inttoptr i64 %t15 to ptr
  %t17 = icmp eq ptr %t16, null
  br i1 %t17, label %L10, label %L11, !prof !0
L10:
  br label %L12
L12:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access check (null exclusion)
  unreachable
L11:
  %t19 = getelementptr i8, ptr %t14, i64 0  ; field
  store ptr %t16, ptr %t19  ; .Into
  %t20 = getelementptr i8, ptr %t14, i64 0  ; field
  %t21 = load ptr, ptr %t20  ; .Into
  store ptr %t21, ptr %t22
  %t23 = getelementptr i8, ptr %t14, i64 0  ; Into disc bind
  %t24 = getelementptr i8, ptr %t14, i64 8  ; State
  %t25 = add i32 0, 0
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 64
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L14, label %L13, !prof !1
L13:
  br label %L12  ; bound check
L14:
  %t31 = getelementptr i8, ptr %t24, i64 192  ; Current default
  %t32 = trunc i32 %t25 to i8
  store i8 %t32, ptr %t31
  %t34 = getelementptr i8, ptr %t24, i64 193  ; Done default
  store i8 0, ptr %t34
  %t36 = getelementptr i8, ptr %t24, i64 194  ; Sound default
  store i8 1, ptr %t36
  %t39 = getelementptr i8, ptr %t24, i64 0  ; Levels
  %t43 = icmp uge i64 0, 64
  br i1 %t43, label %L18, label %L15, !prof !5  ; -> loop.exit / loop.init
L15:
  store i64 0, ptr %t41
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L16
L16:
  %t45 = load i64, ptr %t41
  %t46 = mul i64 %t45, 3
  %t47 = getelementptr i8, ptr %t39, i64 %t46
  %t49 = getelementptr i8, ptr %t47, i64 0  ; In_Object default
  store i8 0, ptr %t49
  %t51 = getelementptr i8, ptr %t47, i64 1  ; Has_Items default
  store i8 0, ptr %t51
  %t53 = getelementptr i8, ptr %t47, i64 2  ; After_Key default
  store i8 0, ptr %t53
  br label %L17
L17:
  %t54 = add nuw i64 %t45, 1
  store i64 %t54, ptr %t41
  %t55 = icmp ult i64 %t54, 64
  br i1 %t55, label %L16, label %L18
L18:
  ; [issuer_routes.adb:34:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t58 = load {ptr, ptr}, ptr @sparrow__http__application_json
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15019, i16 200, {ptr, ptr} %t58)
  ; [issuer_routes.adb:35:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t60 = getelementptr [13 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t63 = getelementptr [11 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %t63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr @.bnd3, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %response_s15019, {ptr, ptr} %fat, {ptr, ptr} %fat.65)
  ; [issuer_routes.adb:36:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t67 = add i32 1, 0  ; static level of the master in hand
  %t68 = add i32 %t67, 1  ; the callee's activation level
  %t69 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s15020, i32 %t68, i32 %t69)
  ; [issuer_routes.adb:37:7]
  ; CALL Key
  ; apply Key (procedure)
  %t71 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr @.bnd4, 1
  %t74 = add i32 1, 0  ; static level of the master in hand
  %t75 = add i32 %t74, 1  ; the callee's activation level
  %t76 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s15020, {ptr, ptr} %fat.73, i32 %t75, i32 %t76)
  ; [issuer_routes.adb:38:7]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t78 = add i32 1, 0  ; static level of the master in hand
  %t79 = add i32 %t78, 1  ; the callee's activation level
  %t80 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s15020, i32 %t79, i32 %t80)
  ; [issuer_routes.adb:39:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t82 = add i32 1, 0  ; static level of the master in hand
  %t83 = add i32 %t82, 1  ; the callee's activation level
  %t84 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s15020, i32 %t83, i32 %t84)
  ; [issuer_routes.adb:40:7]
  ; CALL Member
  ; apply Member (procedure)
  %t86 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr @.bnd5, 1
  %t89 = getelementptr [3 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.90 = insertvalue {ptr, ptr} undef, ptr %t89, 0
  %fat.91 = insertvalue {ptr, ptr} %fat.data.90, ptr @.bnd6, 1
  %t92 = add i32 1, 0  ; static level of the master in hand
  %t93 = add i32 %t92, 1  ; the callee's activation level
  %t94 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.88, {ptr, ptr} %fat.91, i32 %t93, i32 %t94)
  ; [issuer_routes.adb:41:7]
  ; CALL Member
  ; apply Member (procedure)
  %t96 = getelementptr [3 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.97 = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat.98 = insertvalue {ptr, ptr} %fat.data.97, ptr @.bnd7, 1
  %t99 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd8, 1
  %t102 = add i32 1, 0  ; static level of the master in hand
  %t103 = add i32 %t102, 1  ; the callee's activation level
  %t104 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.98, {ptr, ptr} %fat.101, i32 %t103, i32 %t104)
  ; [issuer_routes.adb:42:7]
  ; CALL Member
  ; apply Member (procedure)
  %t106 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.107 = insertvalue {ptr, ptr} undef, ptr %t106, 0
  %fat.108 = insertvalue {ptr, ptr} %fat.data.107, ptr @.bnd9, 1
  ; apply Str_UTF8 (type conversion)
  %t109 = call {ptr, ptr} @issuer_routes__public_x_s3376723893()
  %a.bounds = extractvalue {ptr, ptr} %t109, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t117 = icmp sle i32 %a1.first, %a1.last
  %t118 = icmp slt i32 %a1.first, 1
  %t119 = icmp sgt i32 %a1.first, 2147483647
  %t120 = or i1 %t118, %t119  ; low bound outside index subtype
  %t121 = icmp slt i32 %a1.last, 1
  %t122 = icmp sgt i32 %a1.last, 2147483647
  %t123 = or i1 %t121, %t122  ; high bound outside index subtype
  %t124 = or i1 %t120, %t123
  %t125 = and i1 %t117, %t124  ; non-null dim bound outside index subtype
  br i1 %t125, label %L19, label %L20, !prof !0
L19:
  br label %L12  ; array bound outside target index subtype
L20:
  %t126 = add i32 1, 0  ; static level of the master in hand
  %t127 = add i32 %t126, 1  ; the callee's activation level
  %t128 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.108, {ptr, ptr} %t109, i32 %t127, i32 %t128)
  ; [issuer_routes.adb:43:7]
  ; CALL Member
  ; apply Member (procedure)
  %t130 = getelementptr [3 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd10, 1
  ; apply Str_UTF8 (type conversion)
  %t133 = call {ptr, ptr} @issuer_routes__key_id_s3376723893()
  %a.bounds.134 = extractvalue {ptr, ptr} %t133, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t141 = icmp sle i32 %a1.first.136, %a1.last.138
  %t142 = icmp slt i32 %a1.first.136, 1
  %t143 = icmp sgt i32 %a1.first.136, 2147483647
  %t144 = or i1 %t142, %t143  ; low bound outside index subtype
  %t145 = icmp slt i32 %a1.last.138, 1
  %t146 = icmp sgt i32 %a1.last.138, 2147483647
  %t147 = or i1 %t145, %t146  ; high bound outside index subtype
  %t148 = or i1 %t144, %t147
  %t149 = and i1 %t141, %t148  ; non-null dim bound outside index subtype
  br i1 %t149, label %L21, label %L22, !prof !0
L21:
  br label %L12  ; array bound outside target index subtype
L22:
  %t150 = add i32 1, 0  ; static level of the master in hand
  %t151 = add i32 %t150, 1  ; the callee's activation level
  %t152 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.132, {ptr, ptr} %t133, i32 %t151, i32 %t152)
  ; [issuer_routes.adb:44:7]
  ; CALL Member
  ; apply Member (procedure)
  %t154 = getelementptr [3 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd11, 1
  %t157 = getelementptr [5 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.158 = insertvalue {ptr, ptr} undef, ptr %t157, 0
  %fat.159 = insertvalue {ptr, ptr} %fat.data.158, ptr @.bnd12, 1
  %t160 = add i32 1, 0  ; static level of the master in hand
  %t161 = add i32 %t160, 1  ; the callee's activation level
  %t162 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.156, {ptr, ptr} %fat.159, i32 %t161, i32 %t162)
  ; [issuer_routes.adb:45:7]
  ; CALL Member
  ; apply Member (procedure)
  %t164 = getelementptr [3 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr @.bnd13, 1
  %t167 = getelementptr [3 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.168 = insertvalue {ptr, ptr} undef, ptr %t167, 0
  %fat.169 = insertvalue {ptr, ptr} %fat.data.168, ptr @.bnd14, 1
  %t170 = add i32 1, 0  ; static level of the master in hand
  %t171 = add i32 %t170, 1  ; the callee's activation level
  %t172 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s15020, {ptr, ptr} %fat.166, {ptr, ptr} %fat.169, i32 %t171, i32 %t172)
  ; [issuer_routes.adb:46:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t174 = add i32 1, 0  ; static level of the master in hand
  %t175 = add i32 %t174, 1  ; the callee's activation level
  %t176 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s15020, i32 %t175, i32 %t176)
  ; [issuer_routes.adb:47:7]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t178 = add i32 1, 0  ; static level of the master in hand
  %t179 = add i32 %t178, 1  ; the callee's activation level
  %t180 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s15020, i32 %t179, i32 %t180)
  ; [issuer_routes.adb:48:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t182 = add i32 1, 0  ; static level of the master in hand
  %t183 = add i32 %t182, 1  ; the callee's activation level
  %t184 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s15020, i32 %t183, i32 %t184)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}

  ; [issuer_routes.adb:51:4]
  ; CONST Token_Rules : {ptr, ptr}
@issuer_routes__token_rules.data = linkonce_odr global [1 x [94 x i8]] zeroinitializer
@issuer_routes__token_rules.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 1 }
@issuer_routes__token_rules = linkonce_odr constant {ptr, ptr} { ptr @issuer_routes__token_rules.data, ptr @issuer_routes__token_rules.bounds }

; ============================================================
; PROCEDURE Token
  ; [issuer_routes.adb:53:4]
; ============================================================
define void @issuer_routes__token_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull noalias dereferenceable(51) %p1) personality ptr @__ada_personality {
entry:
  %__type_state = alloca [96 x i8], align 16  ; the state of the types this activation elaborates
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t14 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_2
  %t15 = load i64, ptr @__rt_cbnd_2
  store i64 %t15, ptr %t14
  %t19 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_cbnd_3
  %t20 = load i64, ptr @__rt_cbnd_3
  store i64 %t20, ptr %t19
  %t24 = getelementptr i8, ptr %__type_state, i64 16  ; this activation's __rt_rec_4_off0
  %t25 = load i64, ptr @__rt_rec_4_off0
  store i64 %t25, ptr %t24
  %t28 = getelementptr i8, ptr %__type_state, i64 24  ; this activation's __rt_rec_4_off1
  %t29 = load i64, ptr @__rt_rec_4_off1
  store i64 %t29, ptr %t28
  %t32 = getelementptr i8, ptr %__type_state, i64 32  ; this activation's __rt_rec_4_off2
  %t33 = load i64, ptr @__rt_rec_4_off2
  store i64 %t33, ptr %t32
  %t36 = getelementptr i8, ptr %__type_state, i64 40  ; this activation's __rt_rec_4_off3
  %t37 = load i64, ptr @__rt_rec_4_off3
  store i64 %t37, ptr %t36
  %t40 = getelementptr i8, ptr %__type_state, i64 48  ; this activation's __rt_rec_4_off4
  %t41 = load i64, ptr @__rt_rec_4_off4
  store i64 %t41, ptr %t40
  %t53 = getelementptr i8, ptr %__type_state, i64 56  ; this activation's __rt_rec_4_off5
  %t54 = load i64, ptr @__rt_rec_4_off5
  store i64 %t54, ptr %t53
  %t57 = getelementptr i8, ptr %__type_state, i64 64  ; this activation's __rt_rec_4_off6
  %t58 = load i64, ptr @__rt_rec_4_off6
  store i64 %t58, ptr %t57
  %t61 = getelementptr i8, ptr %__type_state, i64 72  ; this activation's __rt_rec_4_size
  %t62 = load i64, ptr @__rt_rec_4_size
  store i64 %t62, ptr %t61
  %t120 = alloca i32
  %t124 = alloca i32
  %t161 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t243 = alloca ptr  ; finalizable object
  store ptr null, ptr %t243
  %now_s15025 = alloca i64
  %claims_s15026 = alloca [21 x i8], align 8  ; record type
  %t265 = getelementptr i8, ptr %__type_state, i64 80  ; this activation's __rt_cbnd_5
  %t266 = load i64, ptr @__rt_cbnd_5
  store i64 %t266, ptr %t265
  %json_s15027 = alloca [203 x i8], align 8  ; record type
  %t278 = alloca ptr
  %t300 = alloca i64  ; element index
  %t377 = alloca i1  ; whether the elements agree
  %t395 = alloca ptr
  %ss.mark.415 = alloca { ptr, i64, i64 }
  %t420 = getelementptr i8, ptr %__type_state, i64 88  ; this activation's __rt_cbnd_6
  %t421 = load i64, ptr @__rt_cbnd_6
  store i64 %t421, ptr %t420
  %writer_s15028 = alloca [203 x i8], align 8  ; record type
  %t433 = alloca ptr
  %t455 = alloca i64  ; element index
  %t564 = alloca i32  ; finalization cursor
  %t566 = alloca ptr
  %t576 = alloca ptr  ; anonymous object
  store ptr null, ptr %t576
  %t626 = alloca ptr
  %t640 = alloca ptr
  %t709 = alloca ptr
  %t727 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L24, label %L23, !prof !1  ; stack extent probe
L23:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L24
L24:
  %request_s15022 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %response_s15023 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L25
L27:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L26
L25:
  ; [issuer_routes.adb:54:7]
  ; VAR Fields : ptr
  ; apply Json_Nodes (function)
  %t12 = invoke i32 @sparrow__http__requests__json_nodes_s2351373030(ptr %request_s15022)
          to label %L29 unwind label %L28
L29:
  %t13 = sext i32 %t12 to i64
  store i64 %t13, ptr @__rt_cbnd_2
  store i64 %t13, ptr %t14
  ; apply Json_Text (function)
  %t17 = invoke i32 @sparrow__http__requests__json_text_s4013837098(ptr %request_s15022)
          to label %L30 unwind label %L28
L30:
  %t18 = sext i32 %t17 to i64
  store i64 %t18, ptr @__rt_cbnd_3
  store i64 %t18, ptr %t19
  %t21 = load i64, ptr %t14
  %t22 = load i64, ptr %t19
  store i64 0, ptr @__rt_rec_4_off0
  store i64 0, ptr %t24
  %t27 = add i64 0, 4
  store i64 %t27, ptr @__rt_rec_4_off1
  store i64 %t27, ptr %t28
  %t31 = add i64 %t27, 4
  store i64 %t31, ptr @__rt_rec_4_off2
  store i64 %t31, ptr %t32
  %t35 = add i64 %t31, 16
  store i64 %t35, ptr @__rt_rec_4_off3
  store i64 %t35, ptr %t36
  %t39 = add i64 %t35, 4
  store i64 %t39, ptr @__rt_rec_4_off4
  store i64 %t39, ptr %t40
  %t44 = sext i64 1 to i128
  %t45 = sext i64 %t22 to i128
  %t46 = sub i128 %t45, %t44
  %t47 = add i128 %t46, 1
  %t48 = icmp sgt i128 %t44, %t45
  %t49 = select i1 %t48, i128 0, i128 %t47
  %t50 = trunc i128 %t49 to i64
  %t51 = mul i64 1, %t50
  %t52 = add i64 %t39, %t51
  store i64 %t52, ptr @__rt_rec_4_off5
  store i64 %t52, ptr %t53
  %t56 = add i64 %t52, 4
  store i64 %t56, ptr @__rt_rec_4_off6
  store i64 %t56, ptr %t57
  %t60 = add i64 %t56, 1
  store i64 %t60, ptr @__rt_rec_4_size
  store i64 %t60, ptr %t61
  %t64 = load i64, ptr %t61
  %t63 = add i64 %t64, 0  ; rt record size
  %stack.now.65 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.66 = ptrtoint ptr %stack.now.65 to i64
  %frame.reaches = sub i64 %stack.now.addr.66, %t63  ; where this frame reaches
  %stack.floor.68 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.69 = icmp ugt i64 %frame.reaches, %stack.floor.68
  br i1 %stack.fits.69, label %L32, label %L31, !prof !1  ; stack extent probe
L31:
  invoke void @__ada_stack_check(i64 %t63)  ; storage exhaustion check
          to label %L33 unwind label %L28
L33:
  br label %L32
L32:
  %t70 = alloca i8, i64 %t63, align 16  ; record sized by its discriminants
  call void asm sideeffect "", "r"(ptr %t70)
  %fields_s15024 = getelementptr i8, ptr %t70, i64 0  ; record sized by its discriminants
  %t71 = getelementptr i8, ptr %fields_s15024, i64 0
  call void @llvm.memset.p0.i64(ptr %t71, i8 0, i64 %t63, i1 false)  ; cleared before initialisation
  %t72 = getelementptr i8, ptr %fields_s15024, i64 0
  %t73 = load i64, ptr %t14
  %t74 = trunc i64 %t73 to i32
  %t77 = icmp sge i32 %t74, 1
  %t78 = icmp sle i32 %t74, 1048576
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L35, label %L34, !prof !1
L34:
  %t80 = ptrtoint ptr @__exc.constraint_error to i64
  %t81 = inttoptr i64 %t80 to ptr
  store ptr %t81, ptr @__current_exception  ; bound check
  %t82 = load ptr, ptr @__pending_detail
  store ptr %t82, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L35:
  %t83 = load i64, ptr %t24
  %t84 = getelementptr i8, ptr %t72, i64 %t83  ; placed field
  store i32 %t74, ptr %t84  ; .Node_Capacity
  %t85 = load i64, ptr %t19
  %t86 = trunc i64 %t85 to i32
  %t89 = icmp sge i32 %t86, 1
  %t90 = icmp sle i32 %t86, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L37, label %L36, !prof !1
L36:
  %t92 = ptrtoint ptr @__exc.constraint_error to i64
  %t93 = inttoptr i64 %t92 to ptr
  store ptr %t93, ptr @__current_exception  ; bound check
  %t94 = load ptr, ptr @__pending_detail
  store ptr %t94, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L37:
  %t95 = load i64, ptr %t28
  %t96 = getelementptr i8, ptr %t72, i64 %t95  ; placed field
  store i32 %t86, ptr %t96  ; .Text_Capacity
  %t98 = load i64, ptr %t19
  %t99 = trunc i64 %t98 to i32
  %t100 = icmp sgt i32 1, %t99
  br i1 %t100, label %L38, label %L39
L39:
  %t103 = icmp sge i32 1, 1
  %t104 = icmp sle i32 1, 2147483647
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L41, label %L40, !prof !1
L40:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  %t107 = inttoptr i64 %t106 to ptr
  store ptr %t107, ptr @__current_exception  ; bound check
  %t108 = load ptr, ptr @__pending_detail
  store ptr %t108, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L41:
  %t111 = icmp sge i32 %t99, 1
  %t112 = icmp sle i32 %t99, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L43, label %L42, !prof !1
L42:
  %t114 = ptrtoint ptr @__exc.constraint_error to i64
  %t115 = inttoptr i64 %t114 to ptr
  store ptr %t115, ptr @__current_exception  ; bound check
  %t116 = load ptr, ptr @__pending_detail
  store ptr %t116, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L43:
  br label %L38
L38:
  %t117 = load i64, ptr %t24
  %t118 = getelementptr i8, ptr %t72, i64 %t117  ; placed field
  %t119 = load i32, ptr %t118  ; .Node_Capacity
  store i32 %t119, ptr %t120
  %t121 = load i64, ptr %t28
  %t122 = getelementptr i8, ptr %t72, i64 %t121  ; placed field
  %t123 = load i32, ptr %t122  ; .Text_Capacity
  store i32 %t123, ptr %t124
  %t125 = load i64, ptr %t24
  %t126 = getelementptr i8, ptr %t72, i64 %t125  ; Node_Capacity disc bind
  %t127 = load i64, ptr %t28
  %t128 = getelementptr i8, ptr %t72, i64 %t127  ; Text_Capacity disc bind
  %t129 = add i32 0, 0
  %t132 = icmp sge i32 %t129, 0
  %t133 = icmp sle i32 %t129, 1048576
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L45, label %L44, !prof !1
L44:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; bound check
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L45:
  %t138 = load i64, ptr %t36
  %t139 = getelementptr i8, ptr %t72, i64 %t138  ; Node_Total rt default
  store i32 %t129, ptr %t139
  %t141 = load i32, ptr %t124
  %t142 = sext i32 1 to i64
  %t143 = sext i32 %t141 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %t148 = mul i64 %t147, 1
  %t149 = icmp slt i64 %t148, 0
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = icmp ugt i64 %t150, 2147483647
  br i1 %t151, label %L46, label %L47, !prof !0
L46:
  %t152 = ptrtoint ptr @__exc.storage_error to i64
  %t153 = inttoptr i64 %t152 to ptr
  store ptr %t153, ptr @__current_exception  ; aggregate size exceeds INTEGER range
  %t154 = load ptr, ptr @__pending_detail
  store ptr %t154, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L47:
  %stack.now.155 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.156 = ptrtoint ptr %stack.now.155 to i64
  %frame.reaches.157 = sub i64 %stack.now.addr.156, %t150  ; where this frame reaches
  %stack.floor.158 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.159 = icmp ugt i64 %frame.reaches.157, %stack.floor.158
  br i1 %stack.fits.159, label %L49, label %L48, !prof !1  ; stack extent probe
L48:
  invoke void @__ada_stack_check(i64 %t150)  ; storage exhaustion check
          to label %L50 unwind label %L28
L50:
  br label %L49
L49:
  %t160 = alloca i8, i64 %t150, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t160)
  %t162 = icmp sgt i32 1, %t141
  br i1 %t162, label %L54, label %L51, !prof !5  ; -> loop.exit / loop.init
L51:
  store i32 1, ptr %t161
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L52
L52:
  %t164 = load i32, ptr %t161
  %t165 = sub i32 %t164, 1
  %t166 = add i8 0, 32
  %t169 = zext i8 %t166 to i32
  %t170 = icmp sge i32 %t169, 0
  %t171 = icmp sle i32 %t169, 255
  %t172 = and i1 %t170, %t171
  br i1 %t172, label %L56, label %L55, !prof !1
L55:
  %t173 = ptrtoint ptr @__exc.constraint_error to i64
  %t174 = inttoptr i64 %t173 to ptr
  store ptr %t174, ptr @__current_exception  ; bound check
  %t175 = load ptr, ptr @__pending_detail
  store ptr %t175, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L56:
  %t176 = getelementptr i8, ptr %t160, i32 %t165
  store i8 %t166, ptr %t176
  br label %L53
L53:
  %t177 = icmp eq i32 %t164, %t141
  br i1 %t177, label %L54, label %L57  ; -> loop.exit / loop.inc
L57:
  %t178 = add nsw i32 %t164, 1
  store i32 %t178, ptr %t161
  br label %L52
L54:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t141, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t160, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t186 = icmp ne i32 1, 1
  br i1 %t186, label %L58, label %L59, !prof !0
L58:
  %t187 = ptrtoint ptr @__exc.constraint_error to i64
  %t188 = inttoptr i64 %t187 to ptr
  store ptr %t188, ptr @__current_exception  ; record component array default does not slide
  %t189 = load ptr, ptr @__pending_detail
  store ptr %t189, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L59:
  %t190 = load i64, ptr %t40
  %t191 = getelementptr i8, ptr %t72, i64 %t190  ; Text rt default
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.196
  %t198 = sext i32 %a1.first to i64
  %t199 = sext i32 %a1.last to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  call void @llvm.memcpy.p0.p0.i64(ptr %t191, ptr %a.data, i64 %t203, i1 false)
  %t204 = add i32 0, 0
  %t207 = icmp sge i32 %t204, 0
  %t208 = icmp sle i32 %t204, 2147483647
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L61, label %L60, !prof !1
L60:
  %t210 = ptrtoint ptr @__exc.constraint_error to i64
  %t211 = inttoptr i64 %t210 to ptr
  store ptr %t211, ptr @__current_exception  ; bound check
  %t212 = load ptr, ptr @__pending_detail
  store ptr %t212, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L61:
  %t213 = load i64, ptr %t53
  %t214 = getelementptr i8, ptr %t72, i64 %t213  ; Text_Length rt default
  store i32 %t204, ptr %t214
  %t216 = load i64, ptr %t57
  %t217 = getelementptr i8, ptr %t72, i64 %t216  ; Parsed rt default
  store i8 0, ptr %t217
  %t218 = load i64, ptr %t32
  %t219 = getelementptr i8, ptr %t72, i64 %t218  ; Nodes
  store {ptr, ptr} zeroinitializer, ptr %t219  ; access default = null
  %t221 = load i64, ptr %t28
  %t222 = getelementptr i8, ptr %t72, i64 %t221  ; placed field
  %t223 = load i32, ptr %t222  ; .Text_Capacity
  %t224 = icmp sgt i32 1, %t223
  br i1 %t224, label %L62, label %L63
L63:
  %t227 = icmp sge i32 1, 1
  %t228 = icmp sle i32 1, 2147483647
  %t229 = and i1 %t227, %t228
  br i1 %t229, label %L65, label %L64, !prof !1
L64:
  %t230 = ptrtoint ptr @__exc.constraint_error to i64
  %t231 = inttoptr i64 %t230 to ptr
  store ptr %t231, ptr @__current_exception  ; bound check
  %t232 = load ptr, ptr @__pending_detail
  store ptr %t232, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L65:
  %t235 = icmp sge i32 %t223, 1
  %t236 = icmp sle i32 %t223, 2147483647
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L67, label %L66, !prof !1
L66:
  %t238 = ptrtoint ptr @__exc.constraint_error to i64
  %t239 = inttoptr i64 %t238 to ptr
  store ptr %t239, ptr @__current_exception  ; bound check
  %t240 = load ptr, ptr @__pending_detail
  store ptr %t240, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L67:
  br label %L62
L62:
  invoke void @sparrow__json__document.initialize(ptr %fields_s15024)
          to label %L68 unwind label %L28
L68:
  store ptr %fields_s15024, ptr %t243
  store i32 1, ptr %t7
  ; [issuer_routes.adb:55:7]
  ; CONST Now : i64
  ; apply Long (type conversion)
  ; apply Now (function)
  %t245 = invoke i64 @sparrow__http__requests__now_s2724145426(ptr %request_s15022)
          to label %L69 unwind label %L28
L69:
  ; bound check omitted: the operands confine the value to Long
  ; bound check omitted: the operands confine the value to Long
  store i64 %t245, ptr %now_s15025
  ; [issuer_routes.adb:56:7]
  ; VAR Claims : ptr
  %t246 = getelementptr i8, ptr %claims_s15026, i64 0
  call void @llvm.memset.p0.i64(ptr %t246, i8 0, i64 21, i1 false)  ; cleared
  %t247 = getelementptr i8, ptr %claims_s15026, i64 0
  %t248 = add i32 0, 0
  %t251 = icmp sge i32 %t248, 0
  %t252 = icmp sle i32 %t248, 2147483647
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L71, label %L70, !prof !1
L70:
  %t254 = ptrtoint ptr @__exc.constraint_error to i64
  %t255 = inttoptr i64 %t254 to ptr
  store ptr %t255, ptr @__current_exception  ; bound check
  %t256 = load ptr, ptr @__pending_detail
  store ptr %t256, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L71:
  %t257 = getelementptr i8, ptr %t247, i64 16  ; Length default
  store i32 %t248, ptr %t257
  %t259 = getelementptr i8, ptr %t247, i64 20  ; Overflowed default
  store i8 0, ptr %t259
  %t260 = getelementptr i8, ptr %t247, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t260  ; access default = null
  ; [issuer_routes.adb:57:7]
  ; VAR Json : ptr
  %t263 = getelementptr i8, ptr %response_s15023, i64 23  ; field
  %t261 = getelementptr i8, ptr %t263, i64 0  ; 'Access
  %t264 = ptrtoint ptr %t261 to i64
  store i64 %t264, ptr @__rt_cbnd_5
  store i64 %t264, ptr %t265
  %t267 = getelementptr i8, ptr %json_s15027, i64 0
  call void @llvm.memset.p0.i64(ptr %t267, i8 0, i64 203, i1 false)  ; cleared
  %t268 = getelementptr i8, ptr %json_s15027, i64 0
  %t269 = load i64, ptr %t265
  %t270 = inttoptr i64 %t269 to ptr
  %t271 = icmp eq ptr %t270, null
  br i1 %t271, label %L72, label %L73, !prof !0
L72:
  %t272 = ptrtoint ptr @__exc.constraint_error to i64
  %t273 = inttoptr i64 %t272 to ptr
  store ptr %t273, ptr @__current_exception  ; access check (null exclusion)
  %t274 = load ptr, ptr @__pending_detail
  store ptr %t274, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L73:
  %t275 = getelementptr i8, ptr %t268, i64 0  ; field
  store ptr %t270, ptr %t275  ; .Into
  %t276 = getelementptr i8, ptr %t268, i64 0  ; field
  %t277 = load ptr, ptr %t276  ; .Into
  store ptr %t277, ptr %t278
  %t279 = getelementptr i8, ptr %t268, i64 0  ; Into disc bind
  %t280 = getelementptr i8, ptr %t268, i64 8  ; State
  %t281 = add i32 0, 0
  %t284 = icmp sge i32 %t281, 0
  %t285 = icmp sle i32 %t281, 64
  %t286 = and i1 %t284, %t285
  br i1 %t286, label %L75, label %L74, !prof !1
L74:
  %t287 = ptrtoint ptr @__exc.constraint_error to i64
  %t288 = inttoptr i64 %t287 to ptr
  store ptr %t288, ptr @__current_exception  ; bound check
  %t289 = load ptr, ptr @__pending_detail
  store ptr %t289, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L75:
  %t290 = getelementptr i8, ptr %t280, i64 192  ; Current default
  %t291 = trunc i32 %t281 to i8
  store i8 %t291, ptr %t290
  %t293 = getelementptr i8, ptr %t280, i64 193  ; Done default
  store i8 0, ptr %t293
  %t295 = getelementptr i8, ptr %t280, i64 194  ; Sound default
  store i8 1, ptr %t295
  %t298 = getelementptr i8, ptr %t280, i64 0  ; Levels
  %t302 = icmp uge i64 0, 64
  br i1 %t302, label %L79, label %L76, !prof !5  ; -> loop.exit / loop.init
L76:
  store i64 0, ptr %t300
  %iteration.mark.303 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L77
L77:
  %t304 = load i64, ptr %t300
  %t305 = mul i64 %t304, 3
  %t306 = getelementptr i8, ptr %t298, i64 %t305
  %t308 = getelementptr i8, ptr %t306, i64 0  ; In_Object default
  store i8 0, ptr %t308
  %t310 = getelementptr i8, ptr %t306, i64 1  ; Has_Items default
  store i8 0, ptr %t310
  %t312 = getelementptr i8, ptr %t306, i64 2  ; After_Key default
  store i8 0, ptr %t312
  br label %L78
L78:
  %t313 = add nuw i64 %t304, 1
  store i64 %t313, ptr %t300
  %t314 = icmp ult i64 %t313, 64
  br i1 %t314, label %L77, label %L79
L79:
  store i32 2, ptr %t7
  ; [issuer_routes.adb:59:7]
  ; CALL Parse_Json
  ; apply Parse_Json (procedure)
  invoke void @sparrow__http__requests__parse_json_s2794339464(ptr %request_s15022, ptr %fields_s15024, ptr @sparrow__json__default_options)
          to label %L80 unwind label %L28
L80:
  %t318 = load i64, ptr %t14
  %t319 = trunc i64 %t318 to i32
  %t320 = load i64, ptr %t24
  %t321 = getelementptr i8, ptr %fields_s15024, i64 %t320  ; placed field
  %t322 = load i32, ptr %t321  ; .Node_Capacity
  %t323 = icmp eq i32 %t322, %t319
  br i1 %t323, label %L82, label %L81, !prof !1
L81:
  %t324 = ptrtoint ptr @__exc.constraint_error to i64
  %t325 = inttoptr i64 %t324 to ptr
  store ptr %t325, ptr @__current_exception  ; discriminant check failed
  %t326 = load ptr, ptr @__pending_detail
  store ptr %t326, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L82:
  %t327 = load i64, ptr %t19
  %t328 = trunc i64 %t327 to i32
  %t329 = load i64, ptr %t28
  %t330 = getelementptr i8, ptr %fields_s15024, i64 %t329  ; placed field
  %t331 = load i32, ptr %t330  ; .Text_Capacity
  %t332 = icmp eq i32 %t331, %t328
  br i1 %t332, label %L84, label %L83, !prof !1
L83:
  %t333 = ptrtoint ptr @__exc.constraint_error to i64
  %t334 = inttoptr i64 %t333 to ptr
  store ptr %t334, ptr @__current_exception  ; discriminant check failed
  %t335 = load ptr, ptr @__pending_detail
  store ptr %t335, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L84:
  ; [issuer_routes.adb:60:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Valid (function)
  %t337 = invoke i8 @sparrow__json__is_valid_s2705485922(ptr %fields_s15024)
          to label %L86 unwind label %L28
L86:
  %t339 = icmp ne i8 %t337, 0
  %t340 = xor i1 %t339, 1
  %t338 = zext i1 %t340 to i8
  %t341 = icmp ne i8 %t338, 0
  br label %Lorelse_check89
Lorelse_check89:
  br i1 %t341, label %Lorelse_done88, label %Lorelse_right87
Lorelse_right87:
  ; apply Problem (function)
  %t343 = load {ptr, ptr}, ptr @issuer_routes__token_rules
  %t345 = invoke {ptr, ptr} @sparrow__json__problem_s3900233084(ptr %fields_s15024, {ptr, ptr} %t343, i32 1)
          to label %L90 unwind label %L28
L90:
  %t346 = getelementptr [0 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.347 = insertvalue {ptr, ptr} undef, ptr %t346, 0
  %fat.348 = insertvalue {ptr, ptr} %fat.data.347, ptr @.bnd15, 1
  %a.bounds.349 = extractvalue {ptr, ptr} %t345, 1
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %a.bounds.349, i32 0
  %a1.first.351 = load i32, ptr %a1.first.addr.350
  %a1.last.addr.352 = getelementptr inbounds i32, ptr %a.bounds.349, i32 1
  %a1.last.353 = load i32, ptr %a1.last.addr.352
  %t354 = sext i32 %a1.first.351 to i64
  %t355 = sext i32 %a1.last.353 to i64
  %t356 = sub i64 %t355, %t354
  %t357 = add i64 %t356, 1
  %t358 = icmp sgt i64 %t354, %t355
  %t359 = select i1 %t358, i64 0, i64 %t357
  %a.bounds.360 = extractvalue {ptr, ptr} %fat.348, 1
  %a1.first.addr.361 = getelementptr inbounds i32, ptr %a.bounds.360, i32 0
  %a1.first.362 = load i32, ptr %a1.first.addr.361
  %a1.last.addr.363 = getelementptr inbounds i32, ptr %a.bounds.360, i32 1
  %a1.last.364 = load i32, ptr %a1.last.addr.363
  %t365 = sext i32 %a1.first.362 to i64
  %t366 = sext i32 %a1.last.364 to i64
  %t367 = sub i64 %t366, %t365
  %t368 = add i64 %t367, 1
  %t369 = icmp sgt i64 %t365, %t366
  %t370 = select i1 %t369, i64 0, i64 %t368
  %t371 = icmp eq i64 %t359, %t370
  %a.data.372 = extractvalue {ptr, ptr} %t345, 0
  %a.data.373 = extractvalue {ptr, ptr} %fat.348, 0
  %t374 = icmp eq i64 %t359, 0
  %t375 = icmp eq i64 %t370, 0
  %t376 = and i1 %t374, %t375
  store i1 %t371, ptr %t377
  br i1 %t371, label %L91, label %L92
L91:
  %t378 = invoke i32 @memcmp (ptr %a.data.372, ptr %a.data.373, i64 %t359)
          to label %L93 unwind label %L28
L93:
  %t379 = icmp eq i32 %t378, 0
  store i1 %t379, ptr %t377
  br label %L92
L92:
  %t380 = load i1, ptr %t377
  %t381 = or i1 %t376, %t380
  %t382 = xor i1 %t381, 1
  %t383 = zext i1 %t382 to i8
  %t384 = icmp ne i8 %t383, 0
  br label %Lorelse_merge94
Lorelse_merge94:
  br label %Lorelse_done88
Lorelse_done88:
  %t385 = phi i1 [ true, %Lorelse_check89 ], [ %t384, %Lorelse_merge94 ]
  %t386 = zext i1 %t385 to i8
  %t387 = icmp ne i8 %t386, 0
  br i1 %t387, label %L95, label %L96  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L95:
  ; [issuer_routes.adb:61:10]
  ; CALL Send
  ; apply Send (procedure)
  %t390 = getelementptr [23 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.391 = insertvalue {ptr, ptr} undef, ptr %t390, 0
  %fat.392 = insertvalue {ptr, ptr} %fat.data.391, ptr @.bnd16, 1
  %t393 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  invoke void @sparrow__http__responses__send_s3223637838(ptr %response_s15023, i16 400, {ptr, ptr} %fat.392, {ptr, ptr} %t393)
          to label %L97 unwind label %L28
L97:
  ; [issuer_routes.adb:62:10]
  ; RETURN from Token
  %t394 = call ptr @__ada_master_current()
  store ptr %t394, ptr %t395
  br label %L98
L100:
  %t396 = load ptr, ptr %t395
  call void @__ada_master_unwind(ptr %t396)
  br label %L99
L98:
  br label %L102
L102:
  %t397 = load i32, ptr %t7
  switch i32 %t397, label %L103 [ i32 1, label %L104 i32 2, label %L105 ]
L105:
  store i32 1, ptr %t7
  %t399 = add i64 0, 0  ; the discriminants this object allocated
  %t400 = getelementptr i8, ptr %json_s15027, i64 0  ; a coextension of .Into
  %t401 = load ptr, ptr %t400
  %t402 = and i64 %t399, 1  ; did this object allocate .Into?
  %t403 = icmp ne i64 %t402, 0
  %t404 = icmp ne ptr %t401, null
  %t405 = and i1 %t404, %t403
  br i1 %t405, label %L106, label %L107
L106:
  call void @__ada_deallocate (ptr %t401, i64 0)  ; the coextension goes with its owner
  store ptr null, ptr %t400
  br label %L107
L107:
  br label %L102
L104:
  store i32 0, ptr %t7
  %t406 = load ptr, ptr %t243
  %t407 = icmp ne ptr %t406, null
  br i1 %t407, label %L108, label %L102
L108:
  store ptr null, ptr %t243
  invoke void @sparrow__json__document.finalize(ptr %t406)
          to label %L109 unwind label %L101
L109:
  br label %L102
L101:
  %t408 = landingpad { ptr, i32 }
          cleanup
  br label %L100
L99:
  store i8 1, ptr @__finalize_failed
  br label %L102
L103:
  %t409 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t410 = icmp ne i8 %t409, 0
  br i1 %t410, label %L110, label %L111, !prof !0
L110:
  %t411 = ptrtoint ptr @__exc.program_error to i64
  %t412 = inttoptr i64 %t411 to ptr
  store ptr %t412, ptr @__current_exception  ; a Finalize propagated an exception
  %t413 = load ptr, ptr @__pending_detail
  store ptr %t413, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L111:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L96:
  br label %L85
  ; -- END IF
L85:
  ; [issuer_routes.adb:64:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.416 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.416, ptr %ss.mark.415
  ; [issuer_routes.adb:65:10]
  ; VAR Writer : ptr
  %t417 = getelementptr i8, ptr %claims_s15026, i64 0  ; 'Access
  %t419 = ptrtoint ptr %t417 to i64
  store i64 %t419, ptr @__rt_cbnd_6
  store i64 %t419, ptr %t420
  %t422 = getelementptr i8, ptr %writer_s15028, i64 0
  call void @llvm.memset.p0.i64(ptr %t422, i8 0, i64 203, i1 false)  ; cleared
  %t423 = getelementptr i8, ptr %writer_s15028, i64 0
  %t424 = load i64, ptr %t420
  %t425 = inttoptr i64 %t424 to ptr
  %t426 = icmp eq ptr %t425, null
  br i1 %t426, label %L112, label %L113, !prof !0
L112:
  %t427 = ptrtoint ptr @__exc.constraint_error to i64
  %t428 = inttoptr i64 %t427 to ptr
  store ptr %t428, ptr @__current_exception  ; access check (null exclusion)
  %t429 = load ptr, ptr @__pending_detail
  store ptr %t429, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L113:
  %t430 = getelementptr i8, ptr %t423, i64 0  ; field
  store ptr %t425, ptr %t430  ; .Into
  %t431 = getelementptr i8, ptr %t423, i64 0  ; field
  %t432 = load ptr, ptr %t431  ; .Into
  store ptr %t432, ptr %t433
  %t434 = getelementptr i8, ptr %t423, i64 0  ; Into disc bind
  %t435 = getelementptr i8, ptr %t423, i64 8  ; State
  %t436 = add i32 0, 0
  %t439 = icmp sge i32 %t436, 0
  %t440 = icmp sle i32 %t436, 64
  %t441 = and i1 %t439, %t440
  br i1 %t441, label %L115, label %L114, !prof !1
L114:
  %t442 = ptrtoint ptr @__exc.constraint_error to i64
  %t443 = inttoptr i64 %t442 to ptr
  store ptr %t443, ptr @__current_exception  ; bound check
  %t444 = load ptr, ptr @__pending_detail
  store ptr %t444, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L115:
  %t445 = getelementptr i8, ptr %t435, i64 192  ; Current default
  %t446 = trunc i32 %t436 to i8
  store i8 %t446, ptr %t445
  %t448 = getelementptr i8, ptr %t435, i64 193  ; Done default
  store i8 0, ptr %t448
  %t450 = getelementptr i8, ptr %t435, i64 194  ; Sound default
  store i8 1, ptr %t450
  %t453 = getelementptr i8, ptr %t435, i64 0  ; Levels
  %t457 = icmp uge i64 0, 64
  br i1 %t457, label %L119, label %L116, !prof !5  ; -> loop.exit / loop.init
L116:
  store i64 0, ptr %t455
  %iteration.mark.458 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L117
L117:
  %t459 = load i64, ptr %t455
  %t460 = mul i64 %t459, 3
  %t461 = getelementptr i8, ptr %t453, i64 %t460
  %t463 = getelementptr i8, ptr %t461, i64 0  ; In_Object default
  store i8 0, ptr %t463
  %t465 = getelementptr i8, ptr %t461, i64 1  ; Has_Items default
  store i8 0, ptr %t465
  %t467 = getelementptr i8, ptr %t461, i64 2  ; After_Key default
  store i8 0, ptr %t467
  br label %L118
L118:
  %t468 = add nuw i64 %t459, 1
  store i64 %t468, ptr %t455
  %t469 = icmp ult i64 %t468, 64
  br i1 %t469, label %L117, label %L119
L119:
  ; [issuer_routes.adb:67:10]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t471 = add i32 2, 0  ; static level of the master in hand
  %t472 = add i32 %t471, 1  ; the callee's activation level
  %t473 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__begin_object_s2799492887(ptr %writer_s15028, i32 %t472, i32 %t473)
          to label %L120 unwind label %L28
L120:
  ; [issuer_routes.adb:68:10]
  ; CALL Member
  ; apply Member (procedure)
  %t475 = getelementptr [3 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.476 = insertvalue {ptr, ptr} undef, ptr %t475, 0
  %fat.477 = insertvalue {ptr, ptr} %fat.data.476, ptr @.bnd17, 1
  ; apply Str_UTF8 (type conversion)
  %t478 = load {ptr, ptr}, ptr @issuer_routes__issuer
  %a.bounds.479 = extractvalue {ptr, ptr} %t478, 1
  %a1.first.addr.480 = getelementptr inbounds i32, ptr %a.bounds.479, i32 0
  %a1.first.481 = load i32, ptr %a1.first.addr.480
  %a1.last.addr.482 = getelementptr inbounds i32, ptr %a.bounds.479, i32 1
  %a1.last.483 = load i32, ptr %a1.last.addr.482
  %t486 = icmp sle i32 %a1.first.481, %a1.last.483
  %t487 = icmp slt i32 %a1.first.481, 1
  %t488 = icmp sgt i32 %a1.first.481, 2147483647
  %t489 = or i1 %t487, %t488  ; low bound outside index subtype
  %t490 = icmp slt i32 %a1.last.483, 1
  %t491 = icmp sgt i32 %a1.last.483, 2147483647
  %t492 = or i1 %t490, %t491  ; high bound outside index subtype
  %t493 = or i1 %t489, %t492
  %t494 = and i1 %t486, %t493  ; non-null dim bound outside index subtype
  br i1 %t494, label %L121, label %L122, !prof !0
L121:
  %t495 = ptrtoint ptr @__exc.constraint_error to i64
  %t496 = inttoptr i64 %t495 to ptr
  store ptr %t496, ptr @__current_exception  ; array bound outside target index subtype
  %t497 = load ptr, ptr @__pending_detail
  store ptr %t497, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L122:
  %t498 = add i32 2, 0  ; static level of the master in hand
  %t499 = add i32 %t498, 1  ; the callee's activation level
  %t500 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__member_s3056702607(ptr %writer_s15028, {ptr, ptr} %fat.477, {ptr, ptr} %t478, i32 %t499, i32 %t500)
          to label %L123 unwind label %L28
L123:
  ; [issuer_routes.adb:69:10]
  ; CALL Member
  ; apply Member (procedure)
  %t502 = getelementptr [3 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.503 = insertvalue {ptr, ptr} undef, ptr %t502, 0
  %fat.504 = insertvalue {ptr, ptr} %fat.data.503, ptr @.bnd18, 1
  %t505 = getelementptr [5 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.506 = insertvalue {ptr, ptr} undef, ptr %t505, 0
  %fat.507 = insertvalue {ptr, ptr} %fat.data.506, ptr @.bnd19, 1
  %t508 = add i32 2, 0  ; static level of the master in hand
  %t509 = add i32 %t508, 1  ; the callee's activation level
  %t510 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__member_s3056702607(ptr %writer_s15028, {ptr, ptr} %fat.504, {ptr, ptr} %fat.507, i32 %t509, i32 %t510)
          to label %L124 unwind label %L28
L124:
  ; [issuer_routes.adb:70:10]
  ; CALL Member
  ; apply Member (procedure)
  %t512 = getelementptr [3 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.513 = insertvalue {ptr, ptr} undef, ptr %t512, 0
  %fat.514 = insertvalue {ptr, ptr} %fat.data.513, ptr @.bnd20, 1
  ; apply Text (function)
  %t516 = getelementptr [4 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.517 = insertvalue {ptr, ptr} undef, ptr %t516, 0
  %fat.518 = insertvalue {ptr, ptr} %fat.data.517, ptr @.bnd21, 1
  %t519 = getelementptr [0 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.520 = insertvalue {ptr, ptr} undef, ptr %t519, 0
  %fat.521 = insertvalue {ptr, ptr} %fat.data.520, ptr @.bnd22, 1
  %t523 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s15024, {ptr, ptr} %fat.518, {ptr, ptr} %fat.521, i32 1)
          to label %L125 unwind label %L28
L125:
  %t524 = add i32 2, 0  ; static level of the master in hand
  %t525 = add i32 %t524, 1  ; the callee's activation level
  %t526 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__member_s3056702607(ptr %writer_s15028, {ptr, ptr} %fat.514, {ptr, ptr} %t523, i32 %t525, i32 %t526)
          to label %L126 unwind label %L28
L126:
  ; [issuer_routes.adb:71:10]
  ; CALL Member
  ; apply Member (procedure)
  %t528 = getelementptr [3 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.529 = insertvalue {ptr, ptr} undef, ptr %t528, 0
  %fat.530 = insertvalue {ptr, ptr} %fat.data.529, ptr @.bnd23, 1
  %t531 = load i64, ptr %now_s15025
  %t532 = add i32 2, 0  ; static level of the master in hand
  %t533 = add i32 %t532, 1  ; the callee's activation level
  %t534 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__member_s2845580134(ptr %writer_s15028, {ptr, ptr} %fat.530, i64 %t531, i32 %t533, i32 %t534)
          to label %L127 unwind label %L28
L127:
  ; [issuer_routes.adb:72:10]
  ; CALL Member
  ; apply Member (procedure)
  %t536 = getelementptr [3 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.537 = insertvalue {ptr, ptr} undef, ptr %t536, 0
  %fat.538 = insertvalue {ptr, ptr} %fat.data.537, ptr @.bnd24, 1
  %t539 = load i64, ptr %now_s15025
  %t542 = sext i32 3600 to i64
  %t543 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t539, i64 %t542)
  %t544 = extractvalue {i64, i1} %t543, 0
  %t545 = extractvalue {i64, i1} %t543, 1
  br i1 %t545, label %L128, label %L129, !prof !0
L128:
  %t546 = ptrtoint ptr @__exc.constraint_error to i64
  %t547 = inttoptr i64 %t546 to ptr
  store ptr %t547, ptr @__current_exception  ; arithmetic overflow
  %t548 = load ptr, ptr @__pending_detail
  store ptr %t548, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L129:
  %t549 = add i32 2, 0  ; static level of the master in hand
  %t550 = add i32 %t549, 1  ; the callee's activation level
  %t551 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__member_s2845580134(ptr %writer_s15028, {ptr, ptr} %fat.538, i64 %t544, i32 %t550, i32 %t551)
          to label %L130 unwind label %L28
L130:
  ; [issuer_routes.adb:73:10]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t553 = add i32 2, 0  ; static level of the master in hand
  %t554 = add i32 %t553, 1  ; the callee's activation level
  %t555 = add i32 2, 0  ; static level
  invoke void @sparrow__json__builders__end_object_s2799492887(ptr %writer_s15028, i32 %t554, i32 %t555)
          to label %L131 unwind label %L28
L131:
  %ss.mark.held.556 = load { ptr, i64, i64 }, ptr %ss.mark.415
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.556)  ; secondary stack master left
  ; [issuer_routes.adb:75:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t559 = load {ptr, ptr}, ptr @sparrow__http__application_json
  invoke void @sparrow__http__responses__begin_content_s3038229358(ptr %response_s15023, i16 200, {ptr, ptr} %t559)
          to label %L132 unwind label %L28
L132:
  ; [issuer_routes.adb:76:7]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t561 = add i32 1, 0  ; static level of the master in hand
  %t562 = add i32 %t561, 1  ; the callee's activation level
  %t563 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s15027, i32 %t562, i32 %t563)
          to label %L133 unwind label %L28
L133:
  store i32 0, ptr %t564
  %t565 = call ptr @__ada_master_current()
  store ptr %t565, ptr %t566
  br label %L134
L136:
  %t567 = load ptr, ptr %t566
  call void @__ada_master_unwind(ptr %t567)
  br label %L135
L134:
  ; [issuer_routes.adb:77:7]
  ; CALL Member
  ; apply Member (procedure)
  %t569 = getelementptr [5 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.570 = insertvalue {ptr, ptr} undef, ptr %t569, 0
  %fat.571 = insertvalue {ptr, ptr} %fat.data.570, ptr @.bnd25, 1
  ; apply Str_UTF8 (type conversion)
  ; apply Sign (function)
  ; apply Ed25519_Private (function)
  %fat.data.573 = insertvalue {ptr, ptr} undef, ptr @issuer_routes__seed, 0
  %fat.574 = insertvalue {ptr, ptr} %fat.data.573, ptr @.bnd26, 1
  %t575 = invoke ptr @sparrow__crypto__public_keys__ed25519_private_s3413633030({ptr, ptr} %fat.574)
          to label %L138 unwind label %L137
L138:
  store ptr %t575, ptr %t576
  store i32 1, ptr %t564
  %t577 = invoke {ptr, ptr} @issuer_routes__key_id_s3376723893()
          to label %L139 unwind label %L137
L139:
  ; apply Str_UTF8 (type conversion)
  ; apply Content (function)
  %t579 = invoke {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %claims_s15026)
          to label %L140 unwind label %L137
L140:
  %a.bounds.580 = extractvalue {ptr, ptr} %t579, 1
  %a1.first.addr.581 = getelementptr inbounds i32, ptr %a.bounds.580, i32 0
  %a1.first.582 = load i32, ptr %a1.first.addr.581
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %a.bounds.580, i32 1
  %a1.last.584 = load i32, ptr %a1.last.addr.583
  %t587 = icmp sle i32 %a1.first.582, %a1.last.584
  %t588 = icmp slt i32 %a1.first.582, 1
  %t589 = icmp sgt i32 %a1.first.582, 2147483647
  %t590 = or i1 %t588, %t589  ; low bound outside index subtype
  %t591 = icmp slt i32 %a1.last.584, 1
  %t592 = icmp sgt i32 %a1.last.584, 2147483647
  %t593 = or i1 %t591, %t592  ; high bound outside index subtype
  %t594 = or i1 %t590, %t593
  %t595 = and i1 %t587, %t594  ; non-null dim bound outside index subtype
  br i1 %t595, label %L141, label %L142, !prof !0
L141:
  %t596 = ptrtoint ptr @__exc.constraint_error to i64
  %t597 = inttoptr i64 %t596 to ptr
  store ptr %t597, ptr @__current_exception  ; array bound outside target index subtype
  %t598 = load ptr, ptr @__pending_detail
  store ptr %t598, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L136
L142:
  %t599 = invoke {ptr, ptr} @sparrow__jwt__key_sets__sign_s3410771930(ptr %t575, {ptr, ptr} %t577, {ptr, ptr} %t579)
          to label %L143 unwind label %L137
L143:
  %a.bounds.600 = extractvalue {ptr, ptr} %t599, 1
  %a1.first.addr.601 = getelementptr inbounds i32, ptr %a.bounds.600, i32 0
  %a1.first.602 = load i32, ptr %a1.first.addr.601
  %a1.last.addr.603 = getelementptr inbounds i32, ptr %a.bounds.600, i32 1
  %a1.last.604 = load i32, ptr %a1.last.addr.603
  %t607 = icmp sle i32 %a1.first.602, %a1.last.604
  %t608 = icmp slt i32 %a1.first.602, 1
  %t609 = icmp sgt i32 %a1.first.602, 2147483647
  %t610 = or i1 %t608, %t609  ; low bound outside index subtype
  %t611 = icmp slt i32 %a1.last.604, 1
  %t612 = icmp sgt i32 %a1.last.604, 2147483647
  %t613 = or i1 %t611, %t612  ; high bound outside index subtype
  %t614 = or i1 %t610, %t613
  %t615 = and i1 %t607, %t614  ; non-null dim bound outside index subtype
  br i1 %t615, label %L144, label %L145, !prof !0
L144:
  %t616 = ptrtoint ptr @__exc.constraint_error to i64
  %t617 = inttoptr i64 %t616 to ptr
  store ptr %t617, ptr @__current_exception  ; array bound outside target index subtype
  %t618 = load ptr, ptr @__pending_detail
  store ptr %t618, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L136
L145:
  %t619 = add i32 1, 0  ; static level of the master in hand
  %t620 = add i32 %t619, 1  ; the callee's activation level
  %t621 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__member_s3056702607(ptr %json_s15027, {ptr, ptr} %fat.571, {ptr, ptr} %t599, i32 %t620, i32 %t621)
          to label %L146 unwind label %L137
L146:
  br label %L147
L137:
  %t622 = landingpad { ptr, i32 }
          cleanup
  br label %L136
L135:
  %t623 = call i64 @__ada_current_exception()
  %t624 = load ptr, ptr @__reported_detail
  %t625 = call ptr @__ada_master_current()
  store ptr %t625, ptr %t626
  br label %L148
L150:
  %t627 = load ptr, ptr %t626
  call void @__ada_master_unwind(ptr %t627)
  br label %L149
L148:
  br label %L152
L152:
  %t628 = load i32, ptr %t564
  switch i32 %t628, label %L153 [ i32 1, label %L154 ]
L154:
  store i32 0, ptr %t564
  %t629 = load ptr, ptr %t576
  %t630 = icmp ne ptr %t629, null
  br i1 %t630, label %L155, label %L152
L155:
  store ptr null, ptr %t576
  invoke void @sparrow__crypto__public_keys__private_key.finalize(ptr %t629)
          to label %L156 unwind label %L151
L156:
  br label %L152
L151:
  %t631 = landingpad { ptr, i32 }
          cleanup
  br label %L150
L149:
  store i8 1, ptr @__finalize_failed
  br label %L152
L153:
  %t632 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t633 = icmp ne i8 %t632, 0
  br i1 %t633, label %L157, label %L158, !prof !0
L157:
  %t634 = ptrtoint ptr @__exc.program_error to i64
  %t635 = inttoptr i64 %t634 to ptr
  store ptr %t635, ptr @__current_exception  ; a Finalize propagated an exception
  %t636 = load ptr, ptr @__pending_detail
  store ptr %t636, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L158:
  store ptr %t624, ptr @__pending_detail  ; its message goes on too
  %t637 = inttoptr i64 %t623 to ptr
  store ptr %t637, ptr @__current_exception  ; propagates after finalization
  %t638 = load ptr, ptr @__pending_detail
  store ptr %t638, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L147:
  %t639 = call ptr @__ada_master_current()
  store ptr %t639, ptr %t640
  br label %L159
L161:
  %t641 = load ptr, ptr %t640
  call void @__ada_master_unwind(ptr %t641)
  br label %L160
L159:
  br label %L163
L163:
  %t642 = load i32, ptr %t564
  switch i32 %t642, label %L164 [ i32 1, label %L165 ]
L165:
  store i32 0, ptr %t564
  %t643 = load ptr, ptr %t576
  %t644 = icmp ne ptr %t643, null
  br i1 %t644, label %L166, label %L163
L166:
  store ptr null, ptr %t576
  invoke void @sparrow__crypto__public_keys__private_key.finalize(ptr %t643)
          to label %L167 unwind label %L162
L167:
  br label %L163
L162:
  %t645 = landingpad { ptr, i32 }
          cleanup
  br label %L161
L160:
  store i8 1, ptr @__finalize_failed
  br label %L163
L164:
  %t646 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t647 = icmp ne i8 %t646, 0
  br i1 %t647, label %L168, label %L169, !prof !0
L168:
  %t648 = ptrtoint ptr @__exc.program_error to i64
  %t649 = inttoptr i64 %t648 to ptr
  store ptr %t649, ptr @__current_exception  ; a Finalize propagated an exception
  %t650 = load ptr, ptr @__pending_detail
  store ptr %t650, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L169:
  ; [issuer_routes.adb:80:7]
  ; CALL Member
  ; apply Member (procedure)
  %t652 = getelementptr [10 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.653 = insertvalue {ptr, ptr} undef, ptr %t652, 0
  %fat.654 = insertvalue {ptr, ptr} %fat.data.653, ptr @.bnd27, 1
  %t656 = sext i32 3600 to i64
  %t657 = add i32 1, 0  ; static level of the master in hand
  %t658 = add i32 %t657, 1  ; the callee's activation level
  %t659 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__member_s2845580134(ptr %json_s15027, {ptr, ptr} %fat.654, i64 %t656, i32 %t658, i32 %t659)
          to label %L170 unwind label %L28
L170:
  ; [issuer_routes.adb:81:7]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t661 = add i32 1, 0  ; static level of the master in hand
  %t662 = add i32 %t661, 1  ; the callee's activation level
  %t663 = add i32 1, 0  ; static level
  invoke void @sparrow__json__builders__end_object_s2799492887(ptr %json_s15027, i32 %t662, i32 %t663)
          to label %L171 unwind label %L28
L171:
  ; [issuer_routes.adb:82:7]
  ; CALL Free
  ; apply Free (procedure)
  invoke void @sparrow__buffers__free_s2642611327(ptr %claims_s15026)
          to label %L172 unwind label %L28
L172:
  ; [issuer_routes.adb:83:7]
  ; CALL Info
  ; apply Info (procedure)
  %t665 = getelementptr [12 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.666 = insertvalue {ptr, ptr} undef, ptr %t665, 0
  %fat.667 = insertvalue {ptr, ptr} %fat.data.666, ptr @.bnd28, 1
  ; apply Field (function)
  %t668 = getelementptr [4 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.669 = insertvalue {ptr, ptr} undef, ptr %t668, 0
  %fat.670 = insertvalue {ptr, ptr} %fat.data.669, ptr @.bnd29, 1
  ; apply Str (type conversion)
  ; apply Text (function)
  %t672 = getelementptr [4 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.673 = insertvalue {ptr, ptr} undef, ptr %t672, 0
  %fat.674 = insertvalue {ptr, ptr} %fat.data.673, ptr @.bnd30, 1
  %t675 = getelementptr [0 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.676 = insertvalue {ptr, ptr} undef, ptr %t675, 0
  %fat.677 = insertvalue {ptr, ptr} %fat.data.676, ptr @.bnd31, 1
  %t679 = invoke {ptr, ptr} @sparrow__json__text_s4063376488(ptr %fields_s15024, {ptr, ptr} %fat.674, {ptr, ptr} %fat.677, i32 1)
          to label %L173 unwind label %L28
L173:
  %a.bounds.680 = extractvalue {ptr, ptr} %t679, 1
  %a1.first.addr.681 = getelementptr inbounds i32, ptr %a.bounds.680, i32 0
  %a1.first.682 = load i32, ptr %a1.first.addr.681
  %a1.last.addr.683 = getelementptr inbounds i32, ptr %a.bounds.680, i32 1
  %a1.last.684 = load i32, ptr %a1.last.addr.683
  %t687 = icmp sle i32 %a1.first.682, %a1.last.684
  %t688 = icmp slt i32 %a1.first.682, 1
  %t689 = icmp sgt i32 %a1.first.682, 2147483647
  %t690 = or i1 %t688, %t689  ; low bound outside index subtype
  %t691 = icmp slt i32 %a1.last.684, 1
  %t692 = icmp sgt i32 %a1.last.684, 2147483647
  %t693 = or i1 %t691, %t692  ; high bound outside index subtype
  %t694 = or i1 %t690, %t693
  %t695 = and i1 %t687, %t694  ; non-null dim bound outside index subtype
  br i1 %t695, label %L174, label %L175, !prof !0
L174:
  %t696 = ptrtoint ptr @__exc.constraint_error to i64
  %t697 = inttoptr i64 %t696 to ptr
  store ptr %t697, ptr @__current_exception  ; array bound outside target index subtype
  %t698 = load ptr, ptr @__pending_detail
  store ptr %t698, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L27
L175:
  %t699 = invoke {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.670, {ptr, ptr} %t679)
          to label %L176 unwind label %L28
L176:
  %t700 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t701 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t702 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t703 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t704 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  invoke void @sparrow__logs__info_s3689801159({ptr, ptr} %fat.667, {ptr, ptr} %t699, {ptr, ptr} %t700, {ptr, ptr} %t701, {ptr, ptr} %t702, {ptr, ptr} %t703, {ptr, ptr} %t704)
          to label %L177 unwind label %L28
L177:
  br label %L178
L28:
  %t705 = landingpad { ptr, i32 }
          cleanup
  br label %L27
L26:
  %t706 = call i64 @__ada_current_exception()
  %t707 = load ptr, ptr @__reported_detail
  %t708 = call ptr @__ada_master_current()
  store ptr %t708, ptr %t709
  br label %L179
L181:
  %t710 = load ptr, ptr %t709
  call void @__ada_master_unwind(ptr %t710)
  br label %L180
L179:
  br label %L183
L183:
  %t711 = load i32, ptr %t7
  switch i32 %t711, label %L184 [ i32 1, label %L185 i32 2, label %L186 ]
L186:
  store i32 1, ptr %t7
  %t713 = add i64 0, 0  ; the discriminants this object allocated
  %t714 = getelementptr i8, ptr %json_s15027, i64 0  ; a coextension of .Into
  %t715 = load ptr, ptr %t714
  %t716 = and i64 %t713, 1  ; did this object allocate .Into?
  %t717 = icmp ne i64 %t716, 0
  %t718 = icmp ne ptr %t715, null
  %t719 = and i1 %t718, %t717
  br i1 %t719, label %L187, label %L188
L187:
  call void @__ada_deallocate (ptr %t715, i64 0)  ; the coextension goes with its owner
  store ptr null, ptr %t714
  br label %L188
L188:
  br label %L183
L185:
  store i32 0, ptr %t7
  %t720 = load ptr, ptr %t243
  %t721 = icmp ne ptr %t720, null
  br i1 %t721, label %L189, label %L183
L189:
  store ptr null, ptr %t243
  invoke void @sparrow__json__document.finalize(ptr %t720)
          to label %L190 unwind label %L182
L190:
  br label %L183
L182:
  %t722 = landingpad { ptr, i32 }
          cleanup
  br label %L181
L180:
  store i8 1, ptr @__finalize_failed
  br label %L183
L184:
  %t723 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t724 = icmp ne i8 %t723, 0
  br i1 %t724, label %L191, label %L192, !prof !0
L191:
  br label %L193
L193:
  %t725 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t725)  ; a Finalize propagated an exception
  unreachable
L192:
  store ptr %t707, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t706)  ; propagates after finalization
  unreachable
L178:
  %t726 = call ptr @__ada_master_current()
  store ptr %t726, ptr %t727
  br label %L194
L196:
  %t728 = load ptr, ptr %t727
  call void @__ada_master_unwind(ptr %t728)
  br label %L195
L194:
  br label %L198
L198:
  %t729 = load i32, ptr %t7
  switch i32 %t729, label %L199 [ i32 1, label %L200 i32 2, label %L201 ]
L201:
  store i32 1, ptr %t7
  %t731 = add i64 0, 0  ; the discriminants this object allocated
  %t732 = getelementptr i8, ptr %json_s15027, i64 0  ; a coextension of .Into
  %t733 = load ptr, ptr %t732
  %t734 = and i64 %t731, 1  ; did this object allocate .Into?
  %t735 = icmp ne i64 %t734, 0
  %t736 = icmp ne ptr %t733, null
  %t737 = and i1 %t736, %t735
  br i1 %t737, label %L202, label %L203
L202:
  call void @__ada_deallocate (ptr %t733, i64 0)  ; the coextension goes with its owner
  store ptr null, ptr %t732
  br label %L203
L203:
  br label %L198
L200:
  store i32 0, ptr %t7
  %t738 = load ptr, ptr %t243
  %t739 = icmp ne ptr %t738, null
  br i1 %t739, label %L204, label %L198
L204:
  store ptr null, ptr %t243
  invoke void @sparrow__json__document.finalize(ptr %t738)
          to label %L205 unwind label %L197
L205:
  br label %L198
L197:
  %t740 = landingpad { ptr, i32 }
          cleanup
  br label %L196
L195:
  store i8 1, ptr @__finalize_failed
  br label %L198
L199:
  %t741 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t742 = icmp ne i8 %t741, 0
  br i1 %t742, label %L206, label %L207, !prof !0
L206:
  br label %L193  ; a Finalize propagated an exception
L207:
  %ss.mark.held.743 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.743)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Start
  ; [issuer_routes.adb:86:4]
; ============================================================
define void @issuer_routes__start_s3825267641() {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %t10 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L209, label %L208, !prof !1  ; stack extent probe
L208:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L209
L209:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [issuer_routes.adb:87:7]
  ; CALL Fill
  ; apply Fill (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr @issuer_routes__seed, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd32, 1
  store {ptr, ptr} %fat, ptr %t10
  call void @sparrow__crypto__random__fill_s2428157781(ptr %t10)
  ; [issuer_routes.adb:88:7]
  ; CALL Info
  ; apply Info (procedure)
  %t11 = getelementptr [11 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd33, 1
  ; apply Field (function)
  %t14 = getelementptr [3 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd34, 1
  %t17 = call {ptr, ptr} @issuer_routes__key_id_s3376723893()
  %t18 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.16, {ptr, ptr} %t17)
  ; apply Field (function)
  %t19 = getelementptr [6 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.20 = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat.21 = insertvalue {ptr, ptr} %fat.data.20, ptr @.bnd35, 1
  %t22 = load {ptr, ptr}, ptr @issuer_routes__issuer
  %t23 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.21, {ptr, ptr} %t22)
  %t24 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t25 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t26 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t27 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  call void @sparrow__logs__info_s3689801159({ptr, ptr} %fat.13, {ptr, ptr} %t18, {ptr, ptr} %t23, {ptr, ptr} %t24, {ptr, ptr} %t25, {ptr, ptr} %t26, {ptr, ptr} %t27)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @issuer_routes___elab() {
entry:
  %t37 = alloca [94 x i8]  ; array aggregate (composite elems)
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L211, label %L210, !prof !1  ; stack extent probe
L210:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L211
L211:
  ; elaborate Issuer
  ; apply Environment (function)
  %t5 = getelementptr [10 x i8], ptr @.str33, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd36, 1
  %t8 = getelementptr [21 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd37, 1
  %t11 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t11, label %L213, label %L212, !prof !1
L212:
  br label %L214
L214:
  %t12 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t12)  ; subprogram body not yet elaborated
  unreachable
L213:
  %t13 = call {ptr, ptr} @sparrow__io__process__environment_s2676459095({ptr, ptr} %fat, {ptr, ptr} %fat.10)
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %t23 = sext i32 %a1.first.20 to i64
  %t24 = sext i32 %a1.last.22 to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = call ptr @__ada_allocate (i64 %t28)
  %a.data = extractvalue {ptr, ptr} %t13, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %a.data, i64 %t28, i1 false)
  %t31 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %t31, i32 0
  store i32 %a1.first, ptr %a1.first.addr.32
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %t31, i32 1
  store i32 %a1.last, ptr %a1.last.addr.33
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr %t31, 1
  store {ptr, ptr} %fat.35, ptr @issuer_routes__issuer
  store i1 true, ptr @issuer_routes__key_set_s2983952399.elab  ; Key_Set body elaborated
  ; elaborate Token_Rules
  %t36 = getelementptr i8, ptr @issuer_routes__token_rules.data, i64 0
  ; apply Required (function)
  %t38 = getelementptr [4 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.39 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.40 = insertvalue {ptr, ptr} %fat.data.39, ptr @.bnd38, 1
  %t42 = add i32 0, 1
  %t45 = icmp sge i32 %t42, 0
  %t46 = icmp sle i32 %t42, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L216, label %L215, !prof !1
L215:
  br label %L217
L217:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t48)  ; bound check
  unreachable
L216:
  %t49 = add i32 0, 64
  %t52 = icmp sge i32 %t49, 0
  %t53 = icmp sle i32 %t49, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L219, label %L218, !prof !1
L218:
  br label %L217  ; bound check
L219:
  %t55 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t55, label %L221, label %L220, !prof !1
L220:
  br label %L214  ; subprogram body not yet elaborated
L221:
  %t56 = add i64 0, -9223372036854775808  ; First'FIRST
  %t57 = add i64 0, 9223372036854775807  ; Last'LAST
  %t58 = call ptr @sparrow__json__required_s2395580118({ptr, ptr} %fat.40, i8 0, i32 %t42, i32 %t49, i64 %t56, i64 %t57)
  %t59 = getelementptr i8, ptr %t37, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t59, ptr %t58, i64 94, i1 false)
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.63
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.64
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr %a.bounds.slot, 1
  %a.data.67 = extractvalue {ptr, ptr} %fat.66, 0
  %a.bounds.68 = extractvalue {ptr, ptr} %fat.66, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = sext i32 %a1.first.70 to i64
  %t74 = sext i32 %a1.last.72 to i64
  %t75 = sub i64 %t74, %t73
  %t76 = add i64 %t75, 1
  %t77 = icmp sgt i64 %t73, %t74
  %t78 = select i1 %t77, i64 0, i64 %t76
  %t79 = icmp slt i64 %t78, 0
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = mul i64 %t80, 94  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %t36, ptr %a.data.67, i64 %t81, i1 false)
  store i1 true, ptr @issuer_routes__token_s2983952399.elab  ; Token body elaborated
  store i1 true, ptr @issuer_routes__start_s3825267641.elab  ; Start body elaborated
  store i1 true, ptr @issuer_routes.elab  ; Issuer_Routes body elaborated
  ret void
}


; String constants
@issuer_routes.elab = linkonce_odr global i1 false
@issuer_routes__start_s3825267641.elab = linkonce_odr global i1 false
@issuer_routes__key_set_s2983952399.elab = linkonce_odr global i1 false
@issuer_routes__token_s2983952399.elab = linkonce_odr global i1 false
@issuer_routes__public_x_s3376723893.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@issuer_routes__key_id_s3376723893.elab = linkonce_odr global i1 false
@__rt_cbnd_1 = internal global i64 zeroinitializer
@.str1 = private unnamed_addr constant [13 x i8] c"Cache-Control", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [11 x i8] c"max-age=300", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [4 x i8] c"keys", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [3 x i8] c"kty", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [3 x i8] c"OKP", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [3 x i8] c"crv", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [7 x i8] c"Ed25519", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"x", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [3 x i8] c"kid", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [3 x i8] c"alg", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [5 x i8] c"EdDSA", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [3 x i8] c"use", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [3 x i8] c"sig", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@__rt_cbnd_2 = internal global i64 zeroinitializer
@__rt_cbnd_3 = internal global i64 zeroinitializer
@__rt_rec_4_size = internal global i64 0
@__rt_rec_4_off0 = internal global i64 0
@__rt_rec_4_off1 = internal global i64 0
@__rt_rec_4_off2 = internal global i64 0
@__rt_rec_4_off3 = internal global i64 0
@__rt_rec_4_off4 = internal global i64 0
@__rt_rec_4_off5 = internal global i64 0
@__rt_rec_4_off6 = internal global i64 0
@__rt_cbnd_5 = internal global i64 zeroinitializer
@.str14 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [23 x i8] c"send {\22user\22: \22a name\22}", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@__rt_cbnd_6 = internal global i64 zeroinitializer
@.str16 = private unnamed_addr constant [3 x i8] c"iss", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [3 x i8] c"aud", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [5 x i8] c"notes", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [3 x i8] c"sub", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [3 x i8] c"iat", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [3 x i8] c"exp", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [5 x i8] c"token", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [10 x i8] c"expires_in", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [12 x i8] c"token issued", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [11 x i8] c"signing key", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [3 x i8] c"kid", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [6 x i8] c"issuer", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [10 x i8] c"ISSUER_URL", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [21 x i8] c"http://localhost:8081", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@.str35 = private unnamed_addr constant [4 x i8] c"user", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L615, label %L614, !prof !1  ; stack extent probe
L614:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L615
L615:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L617, label %L616, !prof !1
L616:
  br label %L618
L618:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L617:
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
  br label %L777
L779:
  %t5 = load ptr, ptr %t4
  call void @__ada_master_unwind(ptr %t5)
  br label %L778
L777:
  store ptr %t1, ptr %t6
  store i32 1, ptr %t2
  invoke void @sparrow__json__initialize_s3745807643(ptr %t1)
          to label %L781 unwind label %L780
L781:
  br label %L782
L780:
  %t7 = landingpad { ptr, i32 }
          cleanup
  br label %L779
L778:
  %t8 = call i64 @__ada_current_exception()
  %t9 = load ptr, ptr @__reported_detail
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L783
L785:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L784
L783:
  br label %L787
L787:
  %t13 = load i32, ptr %t2
  switch i32 %t13, label %L788 [ i32 1, label %L789 ]
L789:
  store i32 0, ptr %t2
  %t14 = load ptr, ptr %t6
  %t15 = icmp ne ptr %t14, null
  br i1 %t15, label %L790, label %L787
L790:
  store ptr null, ptr %t6
  br label %L787
L784:
  store i8 1, ptr @__finalize_failed
  br label %L787
L788:
  %t16 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L791, label %L792, !prof !0
L791:
  br label %L793
L793:
  %t18 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t18)  ; a Finalize propagated an exception
  unreachable
L792:
  store ptr %t9, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t8)  ; propagates after finalization
  unreachable
L782:
  ret void
}

define linkonce_odr void @sparrow__json__document.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L794
L796:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L795
L794:
  invoke void @sparrow__json__finalize_s3745807643(ptr %t1)
          to label %L798 unwind label %L797
L798:
  br label %L799
L797:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L796
L795:
  store i8 1, ptr @__finalize_failed
  br label %L799
L799:
  ret void
}

define linkonce_odr void @sparrow__crypto__public_keys__private_key.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Reference
  call void @sparrow__crypto__public_keys__key_reference.finalize(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__crypto__public_keys__key_reference.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L823
L825:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L824
L823:
  invoke void @sparrow__crypto__public_keys__finalize_s4059083040(ptr %t1)
          to label %L827 unwind label %L826
L827:
  br label %L828
L826:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L825
L824:
  store i8 1, ptr @__finalize_failed
  br label %L828
L828:
  ret void
}
@sparrow__http__application_json = external global {ptr, ptr}  ; SEPARATE-boundary data
@sparrow__http__text_plain = external global {ptr, ptr}  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__json__initialize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__json__finalize_s3745807643(ptr nonnull)  ; SEPARATE-boundary callee
declare void @sparrow__crypto__public_keys__finalize_s4059083040(ptr nonnull dereferenceable(13))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 3}
!9 = !{i32 0, i32 -2147483648}
