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
declare i64 @sysconf (i32)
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
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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

; the lock word is 0 free, -1 held exclusively, n > 0 with n readers
define linkonce_odr void @__ada_prot_lock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_lock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_lock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  br label %try
try:
  %i = phi i32 [ 0, %entry ], [ %i2, %again ], [ 0, %park ]
  %b = phi i32 [ -1, %entry ], [ %budget, %again ], [ -1, %park ]
  %cur = load atomic i32, ptr %lw acquire, align 4
  %free = icmp sge i32 %cur, 0
  br i1 %free, label %join, label %busy
join:
  %next = add i32 %cur, 1
  %got = cmpxchg ptr %lw, i32 %cur, i32 %next acquire monotonic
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
  %_w = call i32 @__ada_wait_word(ptr %lw, i32 -1, ptr %lp, i32 0, i64 9223372036854775807)
  br label %try
out:
  ret void
}

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

define linkonce_odr void @__ada_prot_unlock_shared(ptr %po) {
entry:
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  %was = atomicrmw sub ptr %lw, i32 1 seq_cst
  %last = icmp eq i32 %was, 1
  br i1 %last, label %wake, label %out
wake:
  call void @__ada_wake_word(ptr %lw, ptr %lp)
  br label %out
out:
  ret void
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.interfaces__c__strings__dereference_error = linkonce_odr constant [39 x i8] c"INTERFACES.C.STRINGS.DEREFERENCE_ERROR\00"
@__exc.interfaces__c__strings__update_error = linkonce_odr constant [34 x i8] c"INTERFACES.C.STRINGS.UPDATE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"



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

  ; [sparrow-os.ads:47:3]
  ; [sparrow-os.ads:81:3]
  ; CONST No_File : ptr
@sparrow__os__no_file = global [4 x i8] zeroinitializer, align 8
  ; [sparrow-os.adb:12:3]
  ; CONST STAT_SIZE : i32
  ; [sparrow-os.adb:13:3]
  ; CONST STAT_MODE_OFFSET : i32
  ; [sparrow-os.adb:14:3]
  ; CONST STAT_SIZE_OFFSET : i32
  ; [sparrow-os.adb:15:3]
  ; CONST STAT_MTIME_OFFSET : i32
  ; [sparrow-os.adb:16:3]
  ; CONST MODE_DIRECTORY : i32
  ; [sparrow-os.adb:17:3]
  ; CONST MODE_FILE : i32
  ; [sparrow-os.adb:18:3]
  ; CONST CLOCK_REALTIME : i32
  ; [sparrow-os.adb:19:3]
  ; CONST CLOCK_MONOTONIC : i32
  ; [sparrow-os.adb:20:3]
  ; CONST NPROCESSORS_ONLN : i32
  ; [sparrow-os.adb:21:3]
  ; CONST O_RDONLY : i32
  ; [sparrow-os.adb:22:3]
  ; CONST O_WRONLY_CREAT : i32

; ============================================================
; FUNCTION Terminated
  ; [sparrow-os.adb:68:3]
; ============================================================
define {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %item_s12166 = alloca {ptr, ptr}
  %t13 = alloca i8
  store {ptr, ptr} %p0, ptr %item_s12166
  ; [sparrow-os.adb:68:56]
  ; RETURN from Terminated
  %t5 = load {ptr, ptr}, ptr %item_s12166
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t5, 0
  store i8 0, ptr %t13
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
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
  br i1 %t46, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L4:
  %a.block.bytes = add i64 %t34, 8  ; bounds and elements together
  %a.bounds.49 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.50 = getelementptr i8, ptr %a.bounds.49, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.50, ptr %a.data, i64 %t27, i1 false)
  %t51 = getelementptr i8, ptr %a.data.50, i64 %t27
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.21, i64 %t33, i1 false)
  %t52 = trunc i64 %t41 to i32
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  store i32 %t36, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  store i32 %t52, ptr %a1.last.addr.54
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %a.data.50, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.49, 1
  ret {ptr, ptr} %fat.56
}


; ============================================================
; FUNCTION Text_Of
  ; [sparrow-os.adb:70:3]
; ============================================================
define {ptr, ptr} @sparrow__os__text_of_s2183666495(i64 %p0) inlinehint {
entry:
  %item_s12168 = alloca i64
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
  store i64 %p0, ptr %item_s12168
  ; [sparrow-os.adb:71:6]
  ; RETURN from Text_Of
  ; [sparrow-os.adb:71:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply = (function)
  %t5 = load i64, ptr %item_s12168
  %t7 = icmp eq i64 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L9, label %L10  ; IF expression condition
L9:
  %t10 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  br label %L11
L11:
  br label %L8
L10:
  ; apply To_Str (function)
  ; apply Value (function)
  %t13 = load i64, ptr %item_s12168
  %t14 = call {ptr, ptr} @interfaces__c__strings__value_s2395089191(i64 %t13)
  %t15 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t14)
  br label %L12
L12:
  br label %L8
L8:
  %t16 = phi {ptr, ptr} [ %fat, %L11 ], [ %t15, %L12 ]
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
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
  %t29 = mul i64 %t28, 1
  %a.block.bytes = add i64 %t29, 8  ; bounds and elements together
  %a.bounds.31 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.32 = getelementptr i8, ptr %a.bounds.31, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.31, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.32, ptr %a.data, i64 %t29, i1 false)
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %a.data.32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr %a.bounds.31, 1
  ret {ptr, ptr} %fat.34
}


; ============================================================
; FUNCTION Has_Variable
  ; [sparrow-os.adb:78:3]
; ============================================================
define i8 @sparrow__os__has_variable_s3862502820({ptr, ptr} %p0) {
entry:
  %name_s12169 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %c_name_s12170 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %name_s12169
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:79:5]
  ; CONST C_Name : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %name_s12169
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_name_s12170  ; the object IS the result
  ; [sparrow-os.adb:81:7]
  ; RETURN from Has_Variable
  ; apply /= (function)
  ; apply C_Getenv (function)
  %t10 = load {ptr, ptr}, ptr %c_name_s12170
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %t9 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t12 = call i64 @getenv(i64 %t9)
  %t14 = icmp ne i64 %t12, 0
  %t15 = zext i1 %t14 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t15
}


; ============================================================
; FUNCTION Variable
  ; [sparrow-os.adb:88:3]
; ============================================================
define {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %name_s12171 = alloca {ptr, ptr}
  %default_s12172 = alloca {ptr, ptr}
  %c_name_s12173 = alloca {ptr, ptr}
  %found_s12174 = alloca i64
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
  store {ptr, ptr} %p0, ptr %name_s12171
  store {ptr, ptr} %p1, ptr %default_s12172
  ; [sparrow-os.adb:89:5]
  ; CONST C_Name : {ptr, ptr}
  ; apply Terminated (function)
  %t5 = load {ptr, ptr}, ptr %name_s12171
  %t6 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t5)
  store {ptr, ptr} %t6, ptr %c_name_s12173  ; the object IS the result
  ; [sparrow-os.adb:90:5]
  ; CONST Found : i64
  ; apply C_Getenv (function)
  %t8 = load {ptr, ptr}, ptr %c_name_s12173
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %t7 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t10 = call i64 @getenv(i64 %t7)
  store i64 %t10, ptr %found_s12174
  ; [sparrow-os.adb:92:7]
  ; RETURN from Variable
  ; [sparrow-os.adb:92:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply = (function)
  %t11 = load i64, ptr %found_s12174
  %t13 = icmp eq i64 %t11, 0
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L18, label %L19  ; IF expression condition
L18:
  %t16 = load {ptr, ptr}, ptr %default_s12172
  br label %L20
L20:
  br label %L17
L19:
  ; apply Text_Of (function)
  %t17 = load i64, ptr %found_s12174
  %t18 = call {ptr, ptr} @sparrow__os__text_of_s2183666495(i64 %t17)
  br label %L21
L21:
  br label %L17
L17:
  %t19 = phi {ptr, ptr} [ %t16, %L20 ], [ %t18, %L21 ]
  %a.data.20 = extractvalue {ptr, ptr} %t19, 0
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = sext i32 %a1.first to i64
  %t27 = sext i32 %a1.last to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = mul i64 %t31, 1
  %a.block.bytes = add i64 %t32, 8  ; bounds and elements together
  %a.bounds.34 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.35 = getelementptr i8, ptr %a.bounds.34, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.34, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.35, ptr %a.data.20, i64 %t32, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.35, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.34, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Processor_Count
  ; [sparrow-os.adb:95:3]
; ============================================================
define i32 @sparrow__os__processor_count_s2162345698() inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L23, label %L22, !prof !1  ; stack extent probe
L22:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L23
L23:
  ; [sparrow-os.adb:95:71]
  ; RETURN from Processor_Count
  ; apply POSITIVE (type conversion)
  %t6 = add i32 0, 1
  ; apply C_Sysconf (function)
  %t8 = call i64 @sysconf(i32 84)
  %t9 = sext i32 %t6 to i64
  %t10 = icmp sgt i64 %t9, %t8
  %t5 = select i1 %t10, i64 %t9, i64 %t8  ; 'MAX
  %t13 = sext i32 1 to i64
  %t14 = sext i32 2147483647 to i64
  %t15 = icmp sge i64 %t5, %t13
  %t16 = icmp sle i64 %t5, %t14
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L25, label %L24, !prof !1
L24:
  br label %L26
L26:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; bound check
  unreachable
L25:
  %t19 = trunc i64 %t5 to i32
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t19
}


; ============================================================
; FUNCTION Error_Message
  ; [sparrow-os.adb:96:3]
; ============================================================
define {ptr, ptr} @sparrow__os__error_message_s4000210170(i32 %p0) inlinehint {
entry:
  %code_s12175 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L28, label %L27, !prof !1  ; stack extent probe
L27:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L28
L28:
  store i32 %p0, ptr %code_s12175
  ; [sparrow-os.adb:96:70]
  ; RETURN from Error_Message
  ; apply Text_Of (function)
  ; apply C_Strerror (function)
  ; apply int (type conversion)
  %t5 = load i32, ptr %code_s12175
  ; bound check omitted: the operands confine the value to int
  %t6 = call i64 @strerror(i32 %t5)
  %t7 = call {ptr, ptr} @sparrow__os__text_of_s2183666495(i64 %t6)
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
; PROCEDURE Write_Error
  ; [sparrow-os.adb:102:3]
; ============================================================
define void @sparrow__os__write_error_s2428157781({ptr, ptr} %p0) {
entry:
  %item_s12176 = alloca {ptr, ptr}
  %written_s12177 = alloca i64
  %done_s12178 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L30, label %L29, !prof !1  ; stack extent probe
L29:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L30
L30:
  store {ptr, ptr} %p0, ptr %item_s12176
  ; [sparrow-os.adb:103:5]
  ; VAR Written : i64
  ; [sparrow-os.adb:104:5]
  ; VAR Done : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %done_s12178
  ; [sparrow-os.adb:106:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L31
  ; -- loop header (L31)
L31:
  ; -- WHILE condition
  %t7 = load i32, ptr %done_s12178, !range !7
  %t9 = load {ptr, ptr}, ptr %item_s12176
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
  %t22 = sext i32 %t7 to i64
  %t21 = icmp slt i64 %t22, %t20
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L32, label %L33  ; WHILE cond -> body/exit
  ; -- loop body (L32)
L32:
  ; [sparrow-os.adb:107:9]
  ; ASSIGN Written :=
  ; apply C_Write (function)
  %t25 = add i32 0, 2
  %t27 = load {ptr, ptr}, ptr %item_s12176
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t35 = load {ptr, ptr}, ptr %item_s12176
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %t39 = load i32, ptr %done_s12178, !range !7
  %t41 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.38, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L34, label %L35, !prof !0
L34:
  br label %L36
L36:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; arithmetic overflow
  unreachable
L35:
  %a.last = sext i32 %t42 to i64
  %t46 = sext i32 %a1.first.31 to i64
  %t47 = sext i32 %a1.last.33 to i64
  %index.offset = sub i64 %a.last, %t46  ; index - first
  %t49 = sub i64 %t47, %t46
  %t50 = add i64 %t49, 1
  %t51 = icmp slt i64 %t50, 1
  %index.room = select i1 %t51, i64 0, i64 %t50  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L37, label %L38, !prof !0
L37:
  br label %L36  ; index check failed
L38:
  %t54 = sext i32 %t42 to i64
  %t55 = sext i32 %a1.first.31 to i64
  %elt.offset = sub nsw i64 %t54, %t55  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t26 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t59 = load {ptr, ptr}, ptr %item_s12176
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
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
  %t71 = load i32, ptr %done_s12178, !range !7
  %t73 = sext i32 %t71 to i64
  %t74 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t70, i64 %t73)
  %t75 = extractvalue {i64, i1} %t74, 0
  %t76 = extractvalue {i64, i1} %t74, 1
  br i1 %t76, label %L39, label %L40, !prof !0
L39:
  br label %L36  ; arithmetic overflow
L40:
  %t79 = icmp uge i64 %t75, 0
  %t80 = icmp sge i64 %t75, 0
  %t81 = and i1 %t80, %t79
  %t82 = icmp ule i64 %t75, 18446744073709551615
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L42, label %L41, !prof !1
L41:
  br label %L36  ; bound check
L42:
  %t84 = call i64 @write(i32 %t25, i64 %t26, i64 %t75)
  store i64 %t84, ptr %written_s12177  ; assignment
  ; [sparrow-os.adb:108:9]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t86 = load i64, ptr %written_s12177
  %t87 = add i32 0, 0
  %t89 = sext i32 %t87 to i64
  %t88 = icmp sle i64 %t86, %t89
  %t90 = zext i1 %t88 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L33, label %L43
L43:
  ; [sparrow-os.adb:109:9]
  ; ASSIGN Done :=
  %t92 = load i32, ptr %done_s12178, !range !7
  ; apply NATURAL (type conversion)
  %t93 = load i64, ptr %written_s12177
  %t96 = sext i32 0 to i64
  %t97 = sext i32 2147483647 to i64
  %t98 = icmp sge i64 %t93, %t96
  %t99 = icmp sle i64 %t93, %t97
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L45, label %L44, !prof !1
L44:
  br label %L36  ; bound check
L45:
  %t101 = trunc i64 %t93 to i32
  %t103 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t92, i32 %t101)
  %t104 = extractvalue {i32, i1} %t103, 0
  %t105 = extractvalue {i32, i1} %t103, 1
  br i1 %t105, label %L46, label %L47, !prof !0
L46:
  br label %L36  ; arithmetic overflow
L47:
  %t109 = icmp sge i32 %t104, 0
  %t110 = icmp sle i32 %t104, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L49, label %L48, !prof !1
L48:
  br label %L36  ; bound check
L49:
  store i32 %t104, ptr %done_s12178  ; assignment
  ; -- back to loop header
  br label %L31
  ; -- END LOOP (L33)
L33:
  ret void
}


; ============================================================
; PROCEDURE Quit
  ; [sparrow-os.adb:113:3]
; ============================================================
define void @sparrow__os__quit_s2701081346(i32 %p0) {
entry:
  %code_s12179 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L51, label %L50, !prof !1  ; stack extent probe
L50:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L51
L51:
  store i32 %p0, ptr %code_s12179
  ; [sparrow-os.adb:113:44]
  ; CALL C_Exit
  ; apply C_Exit (procedure)
  ; apply int (type conversion)
  %t5 = load i32, ptr %code_s12179
  ; bound check omitted: the operands confine the value to int
  call void @_exit(i32 %t5)
  ret void
}


; ============================================================
; FUNCTION Stat_Of
  ; [sparrow-os.adb:119:3]
; ============================================================
define i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %p0, ptr %p1, i32 %__level, i32 %__level_p1) {
entry:
  %path_s12181 = alloca {ptr, ptr}
  %into_s12182.level = alloca i32  ; the actual's accessibility level
  %into_s12182 = alloca ptr
  %ss.mark = alloca { ptr, i64, i64 }
  %c_path_s12183 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L53, label %L52, !prof !1  ; stack extent probe
L52:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L53
L53:
  store {ptr, ptr} %p0, ptr %path_s12181
  store i32 %__level_p1, ptr %into_s12182.level  ; the level the caller passed
  store ptr %p1, ptr %into_s12182
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:120:5]
  ; CONST C_Path : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %path_s12181
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_path_s12183  ; the object IS the result
  ; [sparrow-os.adb:122:7]
  ; RETURN from Stat_Of
  ; apply C_Stat (function)
  %t10 = load {ptr, ptr}, ptr %c_path_s12183
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %t9 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t13 = load ptr, ptr %into_s12182
  %t14 = icmp eq ptr %t13, null
  br i1 %t14, label %L54, label %L55, !prof !0
L54:
  br label %L56
L56:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; access check (null dereference)
  unreachable
L55:
  %t12 = ptrtoint ptr %t13 to i64  ; 'ADDRESS (component)
  %t16 = call i32 @stat(i64 %t9, i64 %t12)
  %t17 = add i32 0, 0
  %t18 = icmp eq i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t19
}


; ============================================================
; FUNCTION Word_At
  ; [sparrow-os.adb:125:3]
; ============================================================
define i64 @sparrow__os__word_at_s2826493931(ptr nonnull readonly nocapture dereferenceable(256) %p0, i32 %p1, i32 %p2) {
entry:
  %offset_s12186 = alloca i32
  %width_s12187 = alloca i32
  %result_s12188 = alloca i64
  %i_s12189 = alloca i32  ; loop parameter
  %data_s12185 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %offset_s12186
  store i32 %p2, ptr %width_s12187
  ; [sparrow-os.adb:126:5]
  ; VAR Result : i64
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %result_s12188
  ; [sparrow-os.adb:128:7]
  ; FOR I IN REVERSE ... LOOP
  ; -- storage for loop parameter I
  ; -- compute range bounds
  %t7 = load i32, ptr %offset_s12186, !range !7
  %t8 = load i32, ptr %offset_s12186, !range !7
  %t9 = load i32, ptr %width_s12187, !range !7
  %t11 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t8, i32 %t9)
  %t12 = extractvalue {i32, i1} %t11, 0
  %t13 = extractvalue {i32, i1} %t11, 1
  br i1 %t13, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; arithmetic overflow
  unreachable
L60:
  %t15 = add i32 0, 1
  %t17 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t12, i32 %t15)
  %t18 = extractvalue {i32, i1} %t17, 0
  %t19 = extractvalue {i32, i1} %t17, 1
  br i1 %t19, label %L62, label %L63, !prof !0
L62:
  br label %L61  ; arithmetic overflow
L63:
  ; -- loop.entry: no iteration at all if the range is null
  %I.range.null = icmp sgt i32 %t7, %t18
  br i1 %I.range.null, label %L67, label %L64, !prof !5  ; -> loop.exit / loop.init
L64:
  store i32 %t18, ptr %i_s12189
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L65
L65:
  %t22 = load i32, ptr %i_s12189
  ; [sparrow-os.adb:129:9]
  ; ASSIGN Result :=
  %t23 = load i64, ptr %result_s12188
  %t24 = add i32 0, 256
  %t26 = sext i32 %t24 to i64
  %t27 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t23, i64 %t26)
  %t28 = extractvalue {i64, i1} %t27, 0
  %t29 = extractvalue {i64, i1} %t27, 1
  br i1 %t29, label %L68, label %L69, !prof !0
L68:
  br label %L61  ; arithmetic overflow
L69:
  ; apply Long (type conversion)
  ; apply Data (symbol)
  %t31 = load i32, ptr %i_s12189, !range !7
  %index.below.first = icmp slt i32 %t31, 0
  %index.above.last = icmp sgt i32 %t31, 255
  %t34 = or i1 %index.below.first, %index.above.last
  br i1 %t34, label %L70, label %L71, !prof !0
L70:
  br label %L61  ; index check failed
L71:
  %t35 = zext i32 %t31 to i64
  %a.elt.addr = getelementptr inbounds i8, ptr %data_s12185, i64 %t35  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Long
  %t38 = zext i8 %a.elt to i64
  %t40 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t28, i64 %t38)
  %t41 = extractvalue {i64, i1} %t40, 0
  %t42 = extractvalue {i64, i1} %t40, 1
  br i1 %t42, label %L72, label %L73, !prof !0
L72:
  br label %L61  ; arithmetic overflow
L73:
  store i64 %t41, ptr %result_s12188  ; assignment
  br label %L66
L66:
  %I.at.last = icmp eq i32 %t22, %t7
  br i1 %I.at.last, label %L67, label %L74  ; -> loop.exit / loop.inc
L74:
  %t45 = sub nsw i32 %t22, 1
  store i32 %t45, ptr %i_s12189
  br label %L65
L67:
  ; [sparrow-os.adb:131:7]
  ; RETURN from Word_At
  %t46 = load i64, ptr %result_s12188
  ret i64 %t46
}


; ============================================================
; FUNCTION Exists
  ; [sparrow-os.adb:134:3]
; ============================================================
define i8 @sparrow__os__exists_s3862502820({ptr, ptr} %p0) {
entry:
  %path_s12190 = alloca {ptr, ptr}
  %data_s12191 = alloca [256 x i8], align 4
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
  store {ptr, ptr} %p0, ptr %path_s12190
  ; [sparrow-os.adb:135:5]
  ; VAR Data : ptr
  ; [sparrow-os.adb:137:7]
  ; RETURN from Exists
  ; apply Stat_Of (function)
  %t5 = load {ptr, ptr}, ptr %path_s12190
  %t6 = getelementptr i8, ptr %data_s12191, i64 0  ; 'Access
  %t8 = add i32 1, 0  ; static level of the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = add i32 1, 0  ; static level
  %t11 = call i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %t5, ptr %t6, i32 %t9, i32 %t10)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t11
}


; ============================================================
; FUNCTION Is_Directory
  ; [sparrow-os.adb:140:3]
; ============================================================
define i8 @sparrow__os__is_directory_s3862502820({ptr, ptr} %p0) {
entry:
  %path_s12192 = alloca {ptr, ptr}
  %data_s12193 = alloca [256 x i8], align 4
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L78, label %L77, !prof !1  ; stack extent probe
L77:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L78
L78:
  store {ptr, ptr} %p0, ptr %path_s12192
  ; [sparrow-os.adb:141:5]
  ; VAR Data : ptr
  ; [sparrow-os.adb:143:7]
  ; RETURN from Is_Directory
  ; apply Stat_Of (function)
  %t5 = load {ptr, ptr}, ptr %path_s12192
  %t6 = getelementptr i8, ptr %data_s12193, i64 0  ; 'Access
  %t8 = add i32 1, 0  ; static level of the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = add i32 1, 0  ; static level
  %t11 = call i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %t5, ptr %t6, i32 %t9, i32 %t10)
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check81
Landthen_check81:
  br i1 %t12, label %Landthen_right79, label %Landthen_done80
Landthen_right79:
  ; apply Word_At (function)
  %t17 = icmp sge i32 24, 0
  %t18 = icmp sle i32 24, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L83, label %L82, !prof !1
L82:
  br label %L84
L84:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L83:
  %t21 = add i32 0, 4
  %t24 = icmp sge i32 %t21, 0
  %t25 = icmp sle i32 %t21, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L86, label %L85, !prof !1
L85:
  br label %L84  ; bound check
L86:
  %t27 = call i64 @sparrow__os__word_at_s2826493931(ptr %data_s12193, i32 24, i32 %t21)
  %t28 = add i32 0, 4096
  %t30 = sext i32 %t28 to i64
  %t29 = sdiv i64 %t27, %t30
  %t31 = add i32 0, 16
  %t33 = sext i32 %t31 to i64
  %t32 = and i64 %t29, 15  ; mod a power of two
  %t36 = sext i32 4 to i64
  %t35 = icmp eq i64 %t32, %t36
  %t37 = zext i1 %t35 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge87
Landthen_merge87:
  br label %Landthen_done80
Landthen_done80:
  %t39 = phi i1 [ false, %Landthen_check81 ], [ %t38, %Landthen_merge87 ]
  %t40 = zext i1 %t39 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t40
}


; ============================================================
; FUNCTION Is_File
  ; [sparrow-os.adb:146:3]
; ============================================================
define i8 @sparrow__os__is_file_s3862502820({ptr, ptr} %p0) {
entry:
  %path_s12194 = alloca {ptr, ptr}
  %data_s12195 = alloca [256 x i8], align 4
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
  store {ptr, ptr} %p0, ptr %path_s12194
  ; [sparrow-os.adb:147:5]
  ; VAR Data : ptr
  ; [sparrow-os.adb:149:7]
  ; RETURN from Is_File
  ; apply Stat_Of (function)
  %t5 = load {ptr, ptr}, ptr %path_s12194
  %t6 = getelementptr i8, ptr %data_s12195, i64 0  ; 'Access
  %t8 = add i32 1, 0  ; static level of the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = add i32 1, 0  ; static level
  %t11 = call i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %t5, ptr %t6, i32 %t9, i32 %t10)
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check92
Landthen_check92:
  br i1 %t12, label %Landthen_right90, label %Landthen_done91
Landthen_right90:
  ; apply Word_At (function)
  %t17 = icmp sge i32 24, 0
  %t18 = icmp sle i32 24, 2147483647
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L94, label %L93, !prof !1
L93:
  br label %L95
L95:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L94:
  %t21 = add i32 0, 4
  %t24 = icmp sge i32 %t21, 0
  %t25 = icmp sle i32 %t21, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L97, label %L96, !prof !1
L96:
  br label %L95  ; bound check
L97:
  %t27 = call i64 @sparrow__os__word_at_s2826493931(ptr %data_s12195, i32 24, i32 %t21)
  %t28 = add i32 0, 4096
  %t30 = sext i32 %t28 to i64
  %t29 = sdiv i64 %t27, %t30
  %t31 = add i32 0, 16
  %t33 = sext i32 %t31 to i64
  %t32 = and i64 %t29, 15  ; mod a power of two
  %t36 = sext i32 8 to i64
  %t35 = icmp eq i64 %t32, %t36
  %t37 = zext i1 %t35 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge98
Landthen_merge98:
  br label %Landthen_done91
Landthen_done91:
  %t39 = phi i1 [ false, %Landthen_check92 ], [ %t38, %Landthen_merge98 ]
  %t40 = zext i1 %t39 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t40
}


; ============================================================
; FUNCTION Size
  ; [sparrow-os.adb:152:3]
; ============================================================
define i64 @sparrow__os__size_s3864825756({ptr, ptr} %p0) {
entry:
  %path_s12196 = alloca {ptr, ptr}
  %data_s12197 = alloca [256 x i8], align 4
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L100, label %L99, !prof !1  ; stack extent probe
L99:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L100
L100:
  store {ptr, ptr} %p0, ptr %path_s12196
  ; [sparrow-os.adb:153:5]
  ; VAR Data : ptr
  ; [sparrow-os.adb:155:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Stat_Of (function)
  %t5 = load {ptr, ptr}, ptr %path_s12196
  %t6 = getelementptr i8, ptr %data_s12197, i64 0  ; 'Access
  %t8 = add i32 1, 0  ; static level of the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = add i32 1, 0  ; static level
  %t11 = call i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %t5, ptr %t6, i32 %t9, i32 %t10)
  %t13 = icmp ne i8 %t11, 0
  %t14 = xor i1 %t13, 1
  %t12 = zext i1 %t14 to i8
  %t15 = icmp ne i8 %t12, 0
  br i1 %t15, label %L102, label %L103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L102:
  ; [sparrow-os.adb:155:47]
  ; RAISE sparrow__os__use_error
  %t16 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t16)  ; raise statement
  unreachable
L103:
  br label %L101
  ; -- END IF
L101:
  ; [sparrow-os.adb:156:7]
  ; RETURN from Size
  ; apply Word_At (function)
  %t21 = icmp sge i32 48, 0
  %t22 = icmp sle i32 48, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L105, label %L104, !prof !1
L104:
  br label %L106
L106:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L105:
  %t25 = add i32 0, 8
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L108, label %L107, !prof !1
L107:
  br label %L106  ; bound check
L108:
  %t31 = call i64 @sparrow__os__word_at_s2826493931(ptr %data_s12197, i32 48, i32 %t25)
  ret i64 %t31
}


; ============================================================
; FUNCTION Modified
  ; [sparrow-os.adb:159:3]
; ============================================================
define i64 @sparrow__os__modified_s3864825756({ptr, ptr} %p0) {
entry:
  %path_s12198 = alloca {ptr, ptr}
  %data_s12199 = alloca [256 x i8], align 4
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L110, label %L109, !prof !1  ; stack extent probe
L109:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L110
L110:
  store {ptr, ptr} %p0, ptr %path_s12198
  ; [sparrow-os.adb:160:5]
  ; VAR Data : ptr
  ; [sparrow-os.adb:162:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Stat_Of (function)
  %t5 = load {ptr, ptr}, ptr %path_s12198
  %t6 = getelementptr i8, ptr %data_s12199, i64 0  ; 'Access
  %t8 = add i32 1, 0  ; static level of the master in hand
  %t9 = add i32 %t8, 1  ; the callee's activation level
  %t10 = add i32 1, 0  ; static level
  %t11 = call i8 @sparrow__os__stat_of_s2865179266({ptr, ptr} %t5, ptr %t6, i32 %t9, i32 %t10)
  %t13 = icmp ne i8 %t11, 0
  %t14 = xor i1 %t13, 1
  %t12 = zext i1 %t14 to i8
  %t15 = icmp ne i8 %t12, 0
  br i1 %t15, label %L112, label %L113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L112:
  ; [sparrow-os.adb:162:47]
  ; RAISE sparrow__os__use_error
  %t16 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t16)  ; raise statement
  unreachable
L113:
  br label %L111
  ; -- END IF
L111:
  ; [sparrow-os.adb:163:7]
  ; RETURN from Modified
  ; apply Word_At (function)
  %t21 = icmp sge i32 88, 0
  %t22 = icmp sle i32 88, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L115, label %L114, !prof !1
L114:
  br label %L116
L116:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L115:
  %t25 = add i32 0, 8
  %t28 = icmp sge i32 %t25, 0
  %t29 = icmp sle i32 %t25, 2147483647
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L118, label %L117, !prof !1
L117:
  br label %L116  ; bound check
L118:
  %t31 = call i64 @sparrow__os__word_at_s2826493931(ptr %data_s12199, i32 88, i32 %t25)
  ret i64 %t31
}


; ============================================================
; FUNCTION Compose
  ; [sparrow-os.adb:166:3]
; ============================================================
define {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %directory_s12200 = alloca {ptr, ptr}
  %name_s12201 = alloca {ptr, ptr}
  %t112 = alloca i8
  store {ptr, ptr} %p0, ptr %directory_s12200
  store {ptr, ptr} %p1, ptr %name_s12201
  ; [sparrow-os.adb:167:6]
  ; RETURN from Compose
  ; [sparrow-os.adb:167:6]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %directory_s12200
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
  br i1 %t22, label %L122, label %L123  ; IF expression condition
L122:
  %t23 = load {ptr, ptr}, ptr %name_s12201
  br label %L124
L124:
  br label %L121
L123:
  ; -- condition of arm #2
  ; apply Directory (symbol)
  %t24 = load {ptr, ptr}, ptr %directory_s12200
  %a.data = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %t32 = load {ptr, ptr}, ptr %directory_s12200
  %a.bounds.33 = extractvalue {ptr, ptr} %t32, 1
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.last = sext i32 %a1.last.35 to i64
  %t37 = sext i32 %a1.first.28 to i64
  %t38 = sext i32 %a1.last.30 to i64
  %index.offset = sub i64 %a.last, %t37  ; index - first
  %t40 = sub i64 %t38, %t37
  %t41 = add i64 %t40, 1
  %t42 = icmp slt i64 %t41, 1
  %index.room = select i1 %t42, i64 0, i64 %t41  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L125, label %L126, !prof !0
L125:
  br label %L127
L127:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; index check failed
  unreachable
L126:
  %t46 = sext i32 %a1.last.35 to i64
  %t47 = sext i32 %a1.first.28 to i64
  %elt.offset = sub nsw i64 %t46, %t47  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t51 = add i8 0, 47
  %t52 = icmp eq i8 %a.elt, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L128, label %L129  ; IF expression condition
L128:
  %t55 = load {ptr, ptr}, ptr %directory_s12200
  %t56 = load {ptr, ptr}, ptr %name_s12201
  %a.bounds.57 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %a.data.62 = extractvalue {ptr, ptr} %t55, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %a.data.68 = extractvalue {ptr, ptr} %t56, 0
  %t69 = sext i32 %a1.first.59 to i64
  %t70 = sext i32 %a1.last.61 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t75 = sext i32 %a1.first.65 to i64
  %t76 = sext i32 %a1.last.67 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %t81 = add i64 %t74, %t80
  %t82 = icmp eq i64 %t74, 0
  %t83 = select i1 %t82, i32 %a1.first.65, i32 %a1.first.59  ; result low (null-left → right's low)
  %t84 = sext i32 %t83 to i64
  %t85 = add i64 %t84, %t81
  %t86 = sub i64 %t85, 1  ; low + total_len - 1
  %t87 = sext i32 %a1.last.67 to i64
  %t88 = select i1 %t82, i64 %t87, i64 %t86  ; result high (null-left → right's high)
  %t89 = icmp ne i64 %t81, 0
  %t91 = sext i32 2147483647 to i64
  %t92 = icmp sgt i64 %t88, %t91
  %t93 = and i1 %t92, %t89  ; upper-bound check (non-null result)
  br i1 %t93, label %L130, label %L131, !prof !0
L130:
  br label %L127  ; catenation result upper bound exceeds index subtype
L131:
  %a.block.bytes = add i64 %t81, 8  ; bounds and elements together
  %a.bounds.95 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.96 = getelementptr i8, ptr %a.bounds.95, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.96, ptr %a.data.62, i64 %t74, i1 false)
  %t97 = getelementptr i8, ptr %a.data.96, i64 %t74
  call void @llvm.memcpy.p0.p0.i64(ptr %t97, ptr %a.data.68, i64 %t80, i1 false)
  %t98 = trunc i64 %t88 to i32
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  store i32 %t83, ptr %a1.first.addr.99
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  store i32 %t98, ptr %a1.last.addr.100
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.96, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.95, 1
  br label %L132
L132:
  br label %L121
L129:
  %t103 = load {ptr, ptr}, ptr %directory_s12200
  %t104 = add i8 0, 47
  %t105 = load {ptr, ptr}, ptr %name_s12201
  %a.bounds.106 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 0
  %a1.first.108 = load i32, ptr %a1.first.addr.107
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %a.data.111 = extractvalue {ptr, ptr} %t103, 0
  store i8 %t104, ptr %t112
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %t112, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr @.bnd3, 1
  %a.bounds.115 = extractvalue {ptr, ptr} %fat.114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %a.data.120 = extractvalue {ptr, ptr} %fat.114, 0
  %a.bounds.121 = extractvalue {ptr, ptr} %t105, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  %a1.last.125 = load i32, ptr %a1.last.addr.124
  %a.data.126 = extractvalue {ptr, ptr} %t105, 0
  %t127 = sext i32 %a1.first.108 to i64
  %t128 = sext i32 %a1.last.110 to i64
  %t129 = sub i64 %t128, %t127
  %t130 = add i64 %t129, 1
  %t131 = icmp sgt i64 %t127, %t128
  %t132 = select i1 %t131, i64 0, i64 %t130
  %t133 = sext i32 %a1.first.117 to i64
  %t134 = sext i32 %a1.last.119 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = add i64 %t132, %t138
  %t140 = sext i32 %a1.first.123 to i64
  %t141 = sext i32 %a1.last.125 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = add i64 %t139, %t145
  %t147 = icmp eq i64 %t132, 0
  %t148 = select i1 %t147, i32 %a1.first.117, i32 %a1.first.108  ; result low (null-left → right's low)
  %t149 = icmp eq i64 %t139, 0
  %t150 = select i1 %t149, i32 %a1.first.123, i32 %t148  ; result low (null-left → right's low)
  %t151 = sext i32 %t150 to i64
  %t152 = add i64 %t151, %t146
  %t153 = sub i64 %t152, 1  ; low + total_len - 1
  %t154 = sext i32 %a1.last.125 to i64
  %t155 = select i1 %t149, i64 %t154, i64 %t153  ; result high (null-left → right's high)
  %t156 = icmp ne i64 %t146, 0
  %t158 = sext i32 2147483647 to i64
  %t159 = icmp sgt i64 %t155, %t158
  %t160 = and i1 %t159, %t156  ; upper-bound check (non-null result)
  br i1 %t160, label %L133, label %L134, !prof !0
L133:
  br label %L127  ; catenation result upper bound exceeds index subtype
L134:
  %a.block.bytes.161 = add i64 %t146, 8  ; bounds and elements together
  %a.bounds.162 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.161)
  %a.data.163 = getelementptr i8, ptr %a.bounds.162, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.163, ptr %a.data.111, i64 %t132, i1 false)
  %t164 = getelementptr i8, ptr %a.data.163, i64 %t132
  call void @llvm.memcpy.p0.p0.i64(ptr %t164, ptr %a.data.120, i64 %t138, i1 false)
  %t165 = add i64 %t132, %t138  ; past operand 2
  %t166 = getelementptr i8, ptr %a.data.163, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t166, ptr %a.data.126, i64 %t145, i1 false)
  %t167 = trunc i64 %t155 to i32
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  store i32 %t150, ptr %a1.first.addr.168
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  store i32 %t167, ptr %a1.last.addr.169
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %a.data.163, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr %a.bounds.162, 1
  br label %L135
L135:
  br label %L121
L121:
  %t172 = phi {ptr, ptr} [ %t23, %L124 ], [ %fat, %L132 ], [ %fat.171, %L135 ]
  %a.data.173 = extractvalue {ptr, ptr} %t172, 0
  %a.bounds.174 = extractvalue {ptr, ptr} %t172, 1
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
  %t185 = mul i64 %t184, 1
  %a.block.bytes.186 = add i64 %t185, 8  ; bounds and elements together
  %a.bounds.187 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.186)
  %a.data.188 = getelementptr i8, ptr %a.bounds.187, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.187, ptr %a.bounds.174, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.188, ptr %a.data.173, i64 %t185, i1 false)
  %fat.data.189 = insertvalue {ptr, ptr} undef, ptr %a.data.188, 0
  %fat.190 = insertvalue {ptr, ptr} %fat.data.189, ptr %a.bounds.187, 1
  ret {ptr, ptr} %fat.190
}


; ============================================================
; FUNCTION Rename
  ; [sparrow-os.adb:171:3]
; ============================================================
define i8 @sparrow__os__rename_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %from_s12202 = alloca {ptr, ptr}
  %to_s12203 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %c_from_s12204 = alloca {ptr, ptr}
  %c_to_s12205 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L137, label %L136, !prof !1  ; stack extent probe
L136:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L137
L137:
  store {ptr, ptr} %p0, ptr %from_s12202
  store {ptr, ptr} %p1, ptr %to_s12203
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:172:5]
  ; CONST C_From : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %from_s12202
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_from_s12204  ; the object IS the result
  ; [sparrow-os.adb:173:5]
  ; CONST C_To : {ptr, ptr}
  ; apply Terminated (function)
  %t9 = load {ptr, ptr}, ptr %to_s12203
  %t10 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t9)
  store {ptr, ptr} %t10, ptr %c_to_s12205  ; the object IS the result
  ; [sparrow-os.adb:175:7]
  ; RETURN from Rename
  ; apply C_Rename (function)
  %t12 = load {ptr, ptr}, ptr %c_from_s12204
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %t11 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t15 = load {ptr, ptr}, ptr %c_to_s12205
  %a.data.16 = extractvalue {ptr, ptr} %t15, 0
  %t14 = ptrtoint ptr %a.data.16 to i64  ; 'ADDRESS (array data)
  %t17 = call i32 @rename(i64 %t11, i64 %t14)
  %t18 = add i32 0, 0
  %t19 = icmp eq i32 %t17, %t18
  %t20 = zext i1 %t19 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 %t20
}


; ============================================================
; PROCEDURE Delete_File
  ; [sparrow-os.adb:178:3]
; ============================================================
define void @sparrow__os__delete_file_s2428157781({ptr, ptr} %p0) {
entry:
  %path_s12206 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %c_path_s12207 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %path_s12206
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:179:5]
  ; CONST C_Path : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %path_s12206
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_path_s12207  ; the object IS the result
  ; [sparrow-os.adb:181:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Unlink (function)
  %t10 = load {ptr, ptr}, ptr %c_path_s12207
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %t9 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t12 = call i32 @unlink(i64 %t9)
  %t13 = add i32 0, 0
  %t14 = icmp ne i32 %t12, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L141, label %L142  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L141:
  ; [sparrow-os.adb:181:46]
  ; RAISE sparrow__os__use_error
  %t17 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t17)  ; raise statement
  unreachable
L142:
  br label %L140
  ; -- END IF
L140:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Create_Path
  ; [sparrow-os.adb:188:3]
; ============================================================
define void @sparrow__os__create_path_s2428157781({ptr, ptr} %p0) {
entry:
  %path_s12208 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %status_s12209 = alloca i32
  %last_s12210 = alloca i32  ; loop parameter
  %ss.mark.16 = alloca { ptr, i64, i64 }
  %ss.mark.59 = alloca { ptr, i64, i64 }
  %part_s12211 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.143 = alloca [2 x i32]  ; bounds for 1 dims
  %c_part_s12212 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %path_s12208
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:189:5]
  ; VAR Status : i32
  ; [sparrow-os.adb:191:7]
  ; FOR Last IN  ... LOOP
  ; -- storage for loop parameter Last
  ; -- compute range bounds
  %t7 = load {ptr, ptr}, ptr %path_s12208
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Last.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Last.range.null, label %L148, label %L145, !prof !5  ; -> loop.exit / loop.init
L145:
  store i32 %a1.first, ptr %last_s12210
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L146
L146:
  %t15 = load i32, ptr %last_s12210
  %ss.mark.entry.17 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.17, ptr %ss.mark.16
  ; [sparrow-os.adb:192:9]
  ; IF statement
  ; -- evaluate condition
  ; apply Path (symbol)
  %t18 = load {ptr, ptr}, ptr %path_s12208
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = load i32, ptr %last_s12210, !range !8
  %t26 = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first.22 to i64
  %elt.offset = sub nsw i64 %t26, %t27  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t31 = add i8 0, 47
  %t32 = icmp eq i8 %a.elt, %t31
  %t33 = zext i1 %t32 to i8
  %t34 = load i32, ptr %last_s12210, !range !8
  %t36 = load {ptr, ptr}, ptr %path_s12208
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %t40 = icmp sgt i32 %t34, %a1.first.39
  %t41 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t33, 0
  %t44 = icmp ne i8 %t41, 0
  %t42 = and i1 %t43, %t44
  %t45 = zext i1 %t42 to i8
  %t46 = load i32, ptr %last_s12210, !range !8
  %t48 = load {ptr, ptr}, ptr %path_s12208
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = icmp eq i32 %t46, %a1.last.51
  %t53 = zext i1 %t52 to i8
  %t55 = icmp ne i8 %t45, 0
  %t56 = icmp ne i8 %t53, 0
  %t54 = or i1 %t55, %t56
  %t57 = zext i1 %t54 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L150, label %L151  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L150:
  ; [sparrow-os.adb:193:11]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.60 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.60, ptr %ss.mark.59
  ; [sparrow-os.adb:194:13]
  ; CONST Part : {ptr, ptr}
  ; apply Path (symbol)
  %t61 = load {ptr, ptr}, ptr %path_s12208
  %a.data.62 = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t69 = load {ptr, ptr}, ptr %path_s12208
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  ; [sparrow-os.adb:194:57]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t73 = load i32, ptr %last_s12210, !range !8
  %t75 = load {ptr, ptr}, ptr %path_s12208
  %a.bounds.76 = extractvalue {ptr, ptr} %t75, 1
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = icmp eq i32 %t73, %a1.last.78
  %t80 = zext i1 %t79 to i8
  ; apply Path (symbol)
  %t81 = load {ptr, ptr}, ptr %path_s12208
  %a.data.82 = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %last_s12210, !range !8
  %t89 = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first.85 to i64
  %elt.offset.91 = sub nsw i64 %t89, %t90  ; index - A'FIRST
  %a.elt.addr.92 = getelementptr inbounds i8, ptr %a.data.82, i64 %elt.offset.91  ; &A (I)
  %a.elt.93 = load i8, ptr %a.elt.addr.92  ; A (I)
  %t94 = add i8 0, 47
  %t95 = icmp ne i8 %a.elt.93, %t94
  %t96 = zext i1 %t95 to i8
  %t98 = icmp ne i8 %t80, 0
  %t99 = icmp ne i8 %t96, 0
  %t97 = and i1 %t98, %t99
  %t100 = zext i1 %t97 to i8
  %t101 = icmp ne i8 %t100, 0
  br i1 %t101, label %L153, label %L154  ; IF expression condition
L153:
  %t102 = load i32, ptr %last_s12210, !range !8
  br label %L155
L155:
  br label %L152
L154:
  %t103 = load i32, ptr %last_s12210, !range !8
  %t104 = add i32 0, 1
  %t106 = sub nsw i32 %t103, %t104  ; wrapping here is erroneous or impossible
  br label %L156
L156:
  br label %L152
L152:
  %t107 = phi i32 [ %t102, %L155 ], [ %t106, %L156 ]
  %t108 = icmp slt i32 %a1.first.72, %a1.first.65
  %t109 = icmp sgt i32 %a1.first.72, %a1.last.67
  %t110 = or i1 %t108, %t109
  %t111 = icmp slt i32 %t107, %a1.first.65
  %t112 = or i1 %t110, %t111
  %t113 = icmp sgt i32 %t107, %a1.last.67
  %t114 = or i1 %t112, %t113
  %t115 = icmp sle i32 %a1.first.72, %t107
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L157, label %L158, !prof !0
L157:
  br label %L159
L159:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t117)  ; slice bound outside array
  unreachable
L158:
  %t118 = sub i32 %a1.first.72, %a1.first.65
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.62, i32 %t118  ; &A (slice'FIRST)
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.72, ptr %a1.first.addr.121
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t107, ptr %a1.last.addr.122
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.125 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.126 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t131 = sext i32 %a1.first.128 to i64
  %t132 = sext i32 %a1.last.130 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %stack.now.137 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.138 = ptrtoint ptr %stack.now.137 to i64
  %frame.reaches = sub i64 %stack.now.addr.138, %t136  ; where this frame reaches
  %stack.floor.140 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.141 = icmp ugt i64 %frame.reaches, %stack.floor.140
  br i1 %stack.fits.141, label %L161, label %L160, !prof !1  ; stack extent probe
L160:
  call void @__ada_stack_check(i64 %t136)  ; storage exhaustion check
  br label %L161
L161:
  %t142 = alloca i8, i64 %t136, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t142)
  call void @llvm.memcpy.p0.p0.i64(ptr %t142, ptr %a.data.125, i64 %t136, i1 false)
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 0
  store i32 %a1.first.128, ptr %a1.first.addr.144
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 1
  store i32 %a1.last.130, ptr %a1.last.addr.145
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %t142, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr %a.bounds.slot.143, 1
  store {ptr, ptr} %fat.147, ptr %part_s12211
  ; [sparrow-os.adb:195:13]
  ; CONST C_Part : {ptr, ptr}
  ; apply Terminated (function)
  %t148 = load {ptr, ptr}, ptr %part_s12211
  %t149 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t148)
  store {ptr, ptr} %t149, ptr %c_part_s12212  ; the object IS the result
  ; [sparrow-os.adb:197:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Directory (function)
  %t150 = load {ptr, ptr}, ptr %part_s12211
  %t151 = call i8 @sparrow__os__is_directory_s3862502820({ptr, ptr} %t150)
  %t153 = icmp ne i8 %t151, 0
  %t154 = xor i1 %t153, 1
  %t152 = zext i1 %t154 to i8
  %t155 = icmp ne i8 %t152, 0
  br i1 %t155, label %L163, label %L164  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L163:
  ; [sparrow-os.adb:198:15]
  ; ASSIGN Status :=
  ; apply C_Mkdir (function)
  %t157 = load {ptr, ptr}, ptr %c_part_s12212
  %a.data.158 = extractvalue {ptr, ptr} %t157, 0
  %t156 = ptrtoint ptr %a.data.158 to i64  ; 'ADDRESS (array data)
  %t159 = add i32 0, 493
  %t160 = call i32 @mkdir(i64 %t156, i32 %t159)
  ; bound check omitted: the operands confine the value to int
  store i32 %t160, ptr %status_s12209  ; assignment
  ; [sparrow-os.adb:199:15]
  ; IF statement
  ; -- evaluate condition
  %t162 = load i32, ptr %status_s12209
  %t163 = add i32 0, 0
  %t164 = icmp ne i32 %t162, %t163
  %t165 = zext i1 %t164 to i8
  ; apply Is_Directory (function)
  %t166 = load {ptr, ptr}, ptr %part_s12211
  %t167 = call i8 @sparrow__os__is_directory_s3862502820({ptr, ptr} %t166)
  %t169 = icmp ne i8 %t167, 0
  %t170 = xor i1 %t169, 1
  %t168 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t165, 0
  %t173 = icmp ne i8 %t168, 0
  %t171 = and i1 %t172, %t173
  %t174 = zext i1 %t171 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L166, label %L167  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L166:
  ; [sparrow-os.adb:199:63]
  ; RAISE sparrow__os__use_error
  %t176 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t176)  ; raise statement
  unreachable
L167:
  br label %L165
  ; -- END IF
L165:
  br label %L162
L164:
  br label %L162
  ; -- END IF
L162:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.59
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L149
L151:
  br label %L149
  ; -- END IF
L149:
  %ss.mark.held.178 = load { ptr, i64, i64 }, ptr %ss.mark.16
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.178)  ; secondary stack master left
  br label %L147
L147:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Last.at.last = icmp eq i32 %t15, %a1.last
  br i1 %Last.at.last, label %L148, label %L168  ; -> loop.exit / loop.inc
L168:
  %t180 = add nsw i32 %t15, 1
  store i32 %t180, ptr %last_s12210
  br label %L146
L148:
  %ss.mark.held.181 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.181)  ; secondary stack master left
  ret void
}

  ; [sparrow-os.adb:211:3]
  ; CONST DIRENT_TYPE_OFFSET : i32
  ; [sparrow-os.adb:212:3]
  ; CONST DIRENT_NAME_OFFSET : i32
  ; [sparrow-os.adb:213:3]
  ; CONST TYPE_UNKNOWN : i32
  ; [sparrow-os.adb:214:3]
  ; CONST TYPE_FILE : i32

; ============================================================
; FUNCTION File_Names
  ; [sparrow-os.adb:216:3]
; ============================================================
define {ptr, ptr} @sparrow__os__file_names_s2511072277({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %directory_s12217 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %c_path_s12228 = alloca {ptr, ptr}
  %handle_s12229 = alloca i64
  %found_s12230 = alloca i64
  %result_s12231 = alloca [24 x i8], align 8  ; record type
  %status_s12232 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.44 = alloca { ptr, i64, i64 }
  %ss.mark.54 = alloca { ptr, i64, i64 }
  %kind_s12233 = alloca {ptr, ptr}
  %t57 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t68 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %name_s12234 = alloca {ptr, ptr}
  %t81 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t92 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t177 = alloca i8
  %t252 = alloca ptr
  %t267 = alloca ptr
  %t277 = alloca ptr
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
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %directory_s12217
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L171
L173:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L172
L171:
  ; [sparrow-os.adb:220:5]
  ; CONST C_Path : {ptr, ptr}
  ; apply Terminated (function)
  %t9 = load {ptr, ptr}, ptr %directory_s12217
  %t10 = invoke {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t9)
          to label %L175 unwind label %L174
L175:
  store {ptr, ptr} %t10, ptr %c_path_s12228  ; the object IS the result
  ; [sparrow-os.adb:221:5]
  ; CONST Handle : i64
  ; apply C_Opendir (function)
  %t12 = load {ptr, ptr}, ptr %c_path_s12228
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %t11 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t14 = invoke i64 @opendir(i64 %t11)
          to label %L176 unwind label %L174
L176:
  store i64 %t14, ptr %handle_s12229
  ; [sparrow-os.adb:222:5]
  ; VAR Found : i64
  ; [sparrow-os.adb:223:5]
  ; VAR Result : ptr
  %t15 = getelementptr i8, ptr %result_s12231, i64 0
  call void @llvm.memset.p0.i64(ptr %t15, i8 0, i64 24, i1 false)  ; cleared
  %t16 = getelementptr i8, ptr %result_s12231, i64 0
  %t17 = inttoptr i64 0 to ptr
  %t18 = getelementptr i8, ptr %t16, i64 4  ; Data default
  %t20 = icmp eq ptr %t17, null
  br i1 %t20, label %L178, label %L177
L177:
  %t21 = load {ptr, ptr}, ptr %t17
  br label %L179
L178:
  br label %L179
L179:
  %t19 = phi {ptr, ptr} [ %t21, %L177 ], [ zeroinitializer, %L178 ]
  store {ptr, ptr} %t19, ptr %t18
  %t22 = add i32 0, 0
  %t25 = icmp sge i32 %t22, 0
  %t26 = icmp sle i32 %t22, 2147483647
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L181, label %L180, !prof !1
L180:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  %t29 = inttoptr i64 %t28 to ptr
  store ptr %t29, ptr @__current_exception  ; bound check
  %t30 = load ptr, ptr @__pending_detail
  store ptr %t30, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L181:
  %t31 = getelementptr i8, ptr %t16, i64 20  ; Last default
  store i32 %t22, ptr %t31
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12231)
          to label %L182 unwind label %L174
L182:
  store i32 1, ptr %t5
  ; [sparrow-os.adb:224:5]
  ; VAR Status : i32
  ; [sparrow-os.adb:226:7]
  ; IF statement
  ; -- evaluate condition
  %t33 = load i64, ptr %handle_s12229
  %t35 = icmp eq i64 %t33, 0
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-os.adb:226:44]
  ; RAISE sparrow__os__use_error
  %t38 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  %t39 = inttoptr i64 %t38 to ptr
  store ptr %t39, ptr @__current_exception  ; raise statement
  %t40 = load ptr, ptr @__pending_detail
  store ptr %t40, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-os.adb:227:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L186
  ; -- loop header (L186)
L186:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  br label %L187
  ; -- loop body (L187)
L187:
  %ss.mark.entry.45 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.45, ptr %ss.mark.44
  ; [sparrow-os.adb:228:9]
  ; ASSIGN Found :=
  ; apply C_Readdir (function)
  %t46 = load i64, ptr %handle_s12229
  %t47 = invoke i64 @readdir(i64 %t46)
          to label %L189 unwind label %L174
L189:
  store i64 %t47, ptr %found_s12230  ; assignment
  ; [sparrow-os.adb:229:9]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t49 = load i64, ptr %found_s12230
  %t51 = icmp eq i64 %t49, 0
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L188, label %L190
L190:
  ; [sparrow-os.adb:230:9]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.55 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.55, ptr %ss.mark.54
  ; [sparrow-os.adb:231:11]
  ; CONST Kind : {ptr, ptr}
  ; apply From_C (function)
  ; apply To_Address (function)
  ; apply To_Long (function)
  %t56 = load i64, ptr %found_s12230
  store i64 %t56, ptr %t57  ; UC src
  %t58 = load i64, ptr %t57  ; UC dst
  %t61 = sext i32 18 to i64
  %t62 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t58, i64 %t61)
  %t63 = extractvalue {i64, i1} %t62, 0
  %t64 = extractvalue {i64, i1} %t62, 1
  br i1 %t64, label %L191, label %L192, !prof !0
L191:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  %t66 = inttoptr i64 %t65 to ptr
  store ptr %t66, ptr @__current_exception  ; arithmetic overflow
  %t67 = load ptr, ptr @__pending_detail
  store ptr %t67, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L192:
  store i64 %t63, ptr %t68  ; UC src
  %t69 = load i64, ptr %t68  ; UC dst
  %t70 = add i32 0, 1
  %t73 = icmp sge i32 %t70, 0
  %t74 = icmp sle i32 %t70, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L194, label %L193, !prof !1
L193:
  %t76 = ptrtoint ptr @__exc.constraint_error to i64
  %t77 = inttoptr i64 %t76 to ptr
  store ptr %t77, ptr @__current_exception  ; bound check
  %t78 = load ptr, ptr @__pending_detail
  store ptr %t78, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L194:
  %t79 = invoke {ptr, ptr} @sparrow__strings__from_c_s3378780558(i64 %t69, i32 %t70)
          to label %L195 unwind label %L174
L195:
  store {ptr, ptr} %t79, ptr %kind_s12233  ; the object IS the result
  ; [sparrow-os.adb:232:11]
  ; CONST Name : {ptr, ptr}
  ; apply From_C (function)
  ; apply To_Address (function)
  ; apply To_Long (function)
  %t80 = load i64, ptr %found_s12230
  store i64 %t80, ptr %t81  ; UC src
  %t82 = load i64, ptr %t81  ; UC dst
  %t85 = sext i32 19 to i64
  %t86 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t82, i64 %t85)
  %t87 = extractvalue {i64, i1} %t86, 0
  %t88 = extractvalue {i64, i1} %t86, 1
  br i1 %t88, label %L196, label %L197, !prof !0
L196:
  %t89 = ptrtoint ptr @__exc.constraint_error to i64
  %t90 = inttoptr i64 %t89 to ptr
  store ptr %t90, ptr @__current_exception  ; arithmetic overflow
  %t91 = load ptr, ptr @__pending_detail
  store ptr %t91, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L197:
  store i64 %t87, ptr %t92  ; UC src
  %t93 = load i64, ptr %t92  ; UC dst
  %t94 = invoke {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t93)
          to label %L198 unwind label %L174
L198:
  store {ptr, ptr} %t94, ptr %name_s12234  ; the object IS the result
  ; [sparrow-os.adb:234:11]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind (symbol)
  %t96 = load {ptr, ptr}, ptr %kind_s12233
  %a.data.97 = extractvalue {ptr, ptr} %t96, 0
  %a.bounds = extractvalue {ptr, ptr} %t96, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t103 = add i32 0, 1
  %a.last = sext i32 %t103 to i64
  %t105 = sext i32 %a1.first to i64
  %t106 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t105  ; index - first
  %t108 = sub i64 %t106, %t105
  %t109 = add i64 %t108, 1
  %t110 = icmp slt i64 %t109, 1
  %index.room = select i1 %t110, i64 0, i64 %t109  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L200, label %L201, !prof !0
L200:
  %t113 = ptrtoint ptr @__exc.constraint_error to i64
  %t114 = inttoptr i64 %t113 to ptr
  store ptr %t114, ptr @__current_exception  ; index check failed
  %t115 = load ptr, ptr @__pending_detail
  store ptr %t115, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L201:
  %t116 = sext i32 %t103 to i64
  %t117 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t116, %t117  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.97, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t121 = zext i8 %a.elt to i32
  %t123 = icmp eq i32 %t121, 8
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br label %Lorelse_check204
Lorelse_check204:
  br i1 %t125, label %Lorelse_done203, label %Lorelse_right202
Lorelse_right202:
  ; apply Kind (symbol)
  %t127 = load {ptr, ptr}, ptr %kind_s12233
  %a.data.128 = extractvalue {ptr, ptr} %t127, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t127, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = add i32 0, 1
  %a.last.135 = sext i32 %t134 to i64
  %t136 = sext i32 %a1.first.131 to i64
  %t137 = sext i32 %a1.last.133 to i64
  %index.offset.138 = sub i64 %a.last.135, %t136  ; index - first
  %t139 = sub i64 %t137, %t136
  %t140 = add i64 %t139, 1
  %t141 = icmp slt i64 %t140, 1
  %index.room.142 = select i1 %t141, i64 0, i64 %t140  ; the elements
  %index.outside.143 = icmp uge i64 %index.offset.138, %index.room.142
  br i1 %index.outside.143, label %L205, label %L206, !prof !0
L205:
  %t144 = ptrtoint ptr @__exc.constraint_error to i64
  %t145 = inttoptr i64 %t144 to ptr
  store ptr %t145, ptr @__current_exception  ; index check failed
  %t146 = load ptr, ptr @__pending_detail
  store ptr %t146, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L206:
  %t147 = sext i32 %t134 to i64
  %t148 = sext i32 %a1.first.131 to i64
  %elt.offset.149 = sub nsw i64 %t147, %t148  ; index - A'FIRST
  %a.elt.addr.150 = getelementptr inbounds i8, ptr %a.data.128, i64 %elt.offset.149  ; &A (I)
  %a.elt.151 = load i8, ptr %a.elt.addr.150  ; A (I)
  %t152 = zext i8 %a.elt.151 to i32
  %t154 = icmp eq i32 %t152, 0
  %t155 = zext i1 %t154 to i8
  %t156 = icmp ne i8 %t155, 0
  br label %Landthen_check209
Landthen_check209:
  br i1 %t156, label %Landthen_right207, label %Landthen_done208
Landthen_right207:
  ; apply Is_File (function)
  ; apply Compose (function)
  %t157 = load {ptr, ptr}, ptr %directory_s12217
  %t158 = load {ptr, ptr}, ptr %name_s12234
  %t159 = invoke {ptr, ptr} @sparrow__os__compose_s2676459095({ptr, ptr} %t157, {ptr, ptr} %t158)
          to label %L210 unwind label %L174
L210:
  %t160 = invoke i8 @sparrow__os__is_file_s3862502820({ptr, ptr} %t159)
          to label %L211 unwind label %L174
L211:
  %t161 = icmp ne i8 %t160, 0
  br label %Landthen_merge212
Landthen_merge212:
  br label %Landthen_done208
Landthen_done208:
  %t162 = phi i1 [ false, %Landthen_check209 ], [ %t161, %Landthen_merge212 ]
  %t163 = zext i1 %t162 to i8
  %t164 = icmp ne i8 %t163, 0
  br label %Lorelse_merge213
Lorelse_merge213:
  br label %Lorelse_done203
Lorelse_done203:
  %t165 = phi i1 [ true, %Lorelse_check204 ], [ %t164, %Lorelse_merge213 ]
  %t166 = zext i1 %t165 to i8
  %t167 = icmp ne i8 %t166, 0
  br i1 %t167, label %L214, label %L215  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L214:
  ; [sparrow-os.adb:237:13]
  ; CALL Append
  ; apply Append (procedure)
  %t169 = load {ptr, ptr}, ptr %name_s12234
  %a.bounds.171 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  %a1.first.173 = load i32, ptr %a1.first.addr.172
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %a.data.176 = extractvalue {ptr, ptr} %t169, 0
  store i8 0, ptr %t177
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t177, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %a.bounds.180 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 0
  %a1.first.182 = load i32, ptr %a1.first.addr.181
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.184 = load i32, ptr %a1.last.addr.183
  %a.data.185 = extractvalue {ptr, ptr} %fat, 0
  %t186 = sext i32 %a1.first.173 to i64
  %t187 = sext i32 %a1.last.175 to i64
  %t188 = sub i64 %t187, %t186
  %t189 = add i64 %t188, 1
  %t190 = icmp sgt i64 %t186, %t187
  %t191 = select i1 %t190, i64 0, i64 %t189
  %t192 = sext i32 %a1.first.182 to i64
  %t193 = sext i32 %a1.last.184 to i64
  %t194 = sub i64 %t193, %t192
  %t195 = add i64 %t194, 1
  %t196 = icmp sgt i64 %t192, %t193
  %t197 = select i1 %t196, i64 0, i64 %t195
  %t198 = add i64 %t191, %t197
  %t199 = icmp eq i64 %t191, 0
  %t200 = select i1 %t199, i32 %a1.first.182, i32 %a1.first.173  ; result low (null-left → right's low)
  %t201 = sext i32 %t200 to i64
  %t202 = add i64 %t201, %t198
  %t203 = sub i64 %t202, 1  ; low + total_len - 1
  %t204 = sext i32 %a1.last.184 to i64
  %t205 = select i1 %t199, i64 %t204, i64 %t203  ; result high (null-left → right's high)
  %t206 = icmp ne i64 %t198, 0
  %t208 = sext i32 2147483647 to i64
  %t209 = icmp sgt i64 %t205, %t208
  %t210 = and i1 %t209, %t206  ; upper-bound check (non-null result)
  br i1 %t210, label %L216, label %L217, !prof !0
L216:
  %t211 = ptrtoint ptr @__exc.constraint_error to i64
  %t212 = inttoptr i64 %t211 to ptr
  store ptr %t212, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t213 = load ptr, ptr @__pending_detail
  store ptr %t213, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L217:
  %a.block.bytes = add i64 %t198, 8  ; bounds and elements together
  %a.bounds.215 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L218 unwind label %L174
L218:
  %a.data.216 = getelementptr i8, ptr %a.bounds.215, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.216, ptr %a.data.176, i64 %t191, i1 false)
  %t217 = getelementptr i8, ptr %a.data.216, i64 %t191
  call void @llvm.memcpy.p0.p0.i64(ptr %t217, ptr %a.data.185, i64 %t197, i1 false)
  %t218 = trunc i64 %t205 to i32
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.215, i32 0
  store i32 %t200, ptr %a1.first.addr.219
  %a1.last.addr.220 = getelementptr inbounds i32, ptr %a.bounds.215, i32 1
  store i32 %t218, ptr %a1.last.addr.220
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %a.data.216, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr %a.bounds.215, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12231, {ptr, ptr} %fat.222)
          to label %L219 unwind label %L174
L219:
  br label %L199
L215:
  br label %L199
  ; -- END IF
L199:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.54
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.224 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.224)  ; secondary stack master left
  %ss.mark.held.225 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.225)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L186
  ; -- END LOOP (L188)
L188:
  %ss.mark.held.226 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.226)  ; secondary stack master left
  ; [sparrow-os.adb:241:7]
  ; ASSIGN Status :=
  ; apply C_Closedir (function)
  %t227 = load i64, ptr %handle_s12229
  %t228 = invoke i32 @closedir(i64 %t227)
          to label %L220 unwind label %L174
L220:
  ; bound check omitted: the operands confine the value to int
  store i32 %t228, ptr %status_s12232  ; assignment
  ; [sparrow-os.adb:242:7]
  ; RETURN from File_Names
  ; apply To_Str (function)
  %t231 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12231)
          to label %L221 unwind label %L174
L221:
  %a.data.232 = extractvalue {ptr, ptr} %t231, 0
  %a.bounds.233 = extractvalue {ptr, ptr} %t231, 1
  %a1.first.addr.234 = getelementptr inbounds i32, ptr %a.bounds.233, i32 0
  %a1.first.235 = load i32, ptr %a1.first.addr.234
  %a1.last.addr.236 = getelementptr inbounds i32, ptr %a.bounds.233, i32 1
  %a1.last.237 = load i32, ptr %a1.last.addr.236
  %t238 = sext i32 %a1.first.235 to i64
  %t239 = sext i32 %a1.last.237 to i64
  %t240 = sub i64 %t239, %t238
  %t241 = add i64 %t240, 1
  %t242 = icmp sgt i64 %t238, %t239
  %t243 = select i1 %t242, i64 0, i64 %t241
  %t244 = mul i64 %t243, 1
  %a.block.bytes.245 = add i64 %t244, 8  ; bounds and elements together
  %a.bounds.246 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.245)
          to label %L222 unwind label %L174
L222:
  %a.data.247 = getelementptr i8, ptr %a.bounds.246, i64 8
  %a.bounds.248 = extractvalue {ptr, ptr} %t231, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.246, ptr %a.bounds.248, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.247, ptr %a.data.232, i64 %t244, i1 false)
  %fat.data.249 = insertvalue {ptr, ptr} undef, ptr %a.data.247, 0
  %fat.250 = insertvalue {ptr, ptr} %fat.data.249, ptr %a.bounds.246, 1
  %t251 = call ptr @__ada_master_current()
  store ptr %t251, ptr %t252
  br label %L223
L225:
  %t253 = load ptr, ptr %t252
  call void @__ada_master_unwind(ptr %t253)
  br label %L224
L223:
  br label %L227
L227:
  %t254 = load i32, ptr %t5
  switch i32 %t254, label %L228 [ i32 1, label %L229 ]
L229:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12231)
          to label %L230 unwind label %L226
L230:
  br label %L227
L226:
  %t257 = landingpad { ptr, i32 }
          cleanup
  br label %L225
L224:
  store i8 1, ptr @__finalize_failed
  br label %L227
L228:
  %t258 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t259 = icmp ne i8 %t258, 0
  br i1 %t259, label %L231, label %L232, !prof !0
L231:
  %t260 = ptrtoint ptr @__exc.program_error to i64
  %t261 = inttoptr i64 %t260 to ptr
  store ptr %t261, ptr @__current_exception  ; a Finalize propagated an exception
  %t262 = load ptr, ptr @__pending_detail
  store ptr %t262, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L173
L232:
  ret {ptr, ptr} %fat.250
L174:
  %t263 = landingpad { ptr, i32 }
          cleanup
  br label %L173
L172:
  %t264 = call i64 @__ada_current_exception()
  %t265 = load ptr, ptr @__reported_detail
  %t266 = call ptr @__ada_master_current()
  store ptr %t266, ptr %t267
  br label %L234
L236:
  %t268 = load ptr, ptr %t267
  call void @__ada_master_unwind(ptr %t268)
  br label %L235
L234:
  br label %L238
L238:
  %t269 = load i32, ptr %t5
  switch i32 %t269, label %L239 [ i32 1, label %L240 ]
L240:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12231)
          to label %L241 unwind label %L237
L241:
  br label %L238
L237:
  %t272 = landingpad { ptr, i32 }
          cleanup
  br label %L236
L235:
  store i8 1, ptr @__finalize_failed
  br label %L238
L239:
  %t273 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L242, label %L243, !prof !0
L242:
  br label %L244
L244:
  %t275 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t275)  ; a Finalize propagated an exception
  unreachable
L243:
  store ptr %t265, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t264)  ; propagates after finalization
  unreachable
L233:
  %t276 = call ptr @__ada_master_current()
  store ptr %t276, ptr %t277
  br label %L245
L247:
  %t278 = load ptr, ptr %t277
  call void @__ada_master_unwind(ptr %t278)
  br label %L246
L245:
  br label %L249
L249:
  %t279 = load i32, ptr %t5
  switch i32 %t279, label %L250 [ i32 1, label %L251 ]
L251:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12231)
          to label %L252 unwind label %L248
L252:
  br label %L249
L248:
  %t282 = landingpad { ptr, i32 }
          cleanup
  br label %L247
L246:
  store i8 1, ptr @__finalize_failed
  br label %L249
L250:
  %t283 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t284 = icmp ne i8 %t283, 0
  br i1 %t284, label %L253, label %L254, !prof !0
L253:
  br label %L244  ; a Finalize propagated an exception
L254:
  br label %L244  ; missing return
}


; ============================================================
; FUNCTION Read_Part
  ; [sparrow-os.adb:249:3]
; ============================================================
define i32 @sparrow__os__read_part_s4114207478({ptr, ptr} %p0, i64 %p1, i64 %p2, i32 %p3) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %path_s12235 = alloca {ptr, ptr}
  %offset_s12236 = alloca i64
  %into_s12237 = alloca i64
  %count_s12238 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %c_path_s12249 = alloca {ptr, ptr}
  %file_s12250 = alloca i32
  %done_s12251 = alloca i32
  %got_s12252 = alloca i64
  %status_s12253 = alloca i32
  %t30 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t39 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L256, label %L255, !prof !1  ; stack extent probe
L255:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L256
L256:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %path_s12235
  store i64 %p1, ptr %offset_s12236
  store i64 %p2, ptr %into_s12237
  store i32 %p3, ptr %count_s12238
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:253:5]
  ; CONST C_Path : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %path_s12235
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_path_s12249  ; the object IS the result
  ; [sparrow-os.adb:254:5]
  ; CONST File : i32
  ; apply C_Open (function)
  %t10 = load {ptr, ptr}, ptr %c_path_s12249
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %t9 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t13 = add i32 0, 0
  %t14 = call i32 @open(i64 %t9, i32 0, i32 %t13)
  ; bound check omitted: the operands confine the value to int
  store i32 %t14, ptr %file_s12250
  ; [sparrow-os.adb:255:5]
  ; VAR Done : i32
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t15, ptr %done_s12251
  ; [sparrow-os.adb:256:5]
  ; VAR Got : i64
  ; [sparrow-os.adb:257:5]
  ; VAR Status : i32
  ; [sparrow-os.adb:259:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i32, ptr %file_s12250
  %t17 = add i32 0, 0
  %t18 = icmp slt i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L258, label %L259  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L258:
  ; [sparrow-os.adb:259:24]
  ; RAISE sparrow__os__use_error
  %t21 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t21)  ; raise statement
  unreachable
L259:
  br label %L257
  ; -- END IF
L257:
  ; [sparrow-os.adb:260:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L260
  ; -- loop header (L260)
L260:
  ; -- WHILE condition
  %t23 = load i32, ptr %done_s12251, !range !7
  %t24 = load i32, ptr %count_s12238, !range !7
  %t25 = icmp slt i32 %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L261, label %L262  ; WHILE cond -> body/exit
  ; -- loop body (L261)
L261:
  ; [sparrow-os.adb:261:9]
  ; ASSIGN Got :=
  ; apply C_Pread (function)
  %t28 = load i32, ptr %file_s12250
  ; apply To_Address (function)
  ; apply To_Long (function)
  %t29 = load i64, ptr %into_s12237
  store i64 %t29, ptr %t30  ; UC src
  %t31 = load i64, ptr %t30  ; UC dst
  ; apply Long (type conversion)
  %t32 = load i32, ptr %done_s12251, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t33 = sext i32 %t32 to i64
  %t35 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t31, i64 %t33)
  %t36 = extractvalue {i64, i1} %t35, 0
  %t37 = extractvalue {i64, i1} %t35, 1
  br i1 %t37, label %L263, label %L264, !prof !0
L263:
  br label %L265
L265:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; arithmetic overflow
  unreachable
L264:
  store i64 %t36, ptr %t39  ; UC src
  %t40 = load i64, ptr %t39  ; UC dst
  ; apply size_t (type conversion)
  %t41 = load i32, ptr %count_s12238, !range !7
  %t42 = load i32, ptr %done_s12251, !range !7
  %t44 = sub nsw i32 %t41, %t42  ; wrapping here is erroneous or impossible
  %t47 = zext i32 %t44 to i64
  %t48 = icmp uge i64 %t47, 0
  %t49 = icmp sge i32 %t44, 0
  %t50 = and i1 %t49, %t48
  %t51 = icmp ule i64 %t47, 18446744073709551615
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L267, label %L266, !prof !1
L266:
  br label %L265  ; bound check
L267:
  %t53 = zext i32 %t44 to i64
  ; apply Long (type conversion)
  %t54 = load i64, ptr %offset_s12236
  ; apply Long (type conversion)
  %t55 = load i32, ptr %done_s12251, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t56 = sext i32 %t55 to i64
  %t58 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t54, i64 %t56)
  %t59 = extractvalue {i64, i1} %t58, 0
  %t60 = extractvalue {i64, i1} %t58, 1
  br i1 %t60, label %L268, label %L269, !prof !0
L268:
  br label %L265  ; arithmetic overflow
L269:
  %t61 = call i64 @pread(i32 %t28, i64 %t40, i64 %t53, i64 %t59)
  store i64 %t61, ptr %got_s12252  ; assignment
  ; [sparrow-os.adb:262:9]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t63 = load i64, ptr %got_s12252
  %t64 = add i32 0, 0
  %t66 = sext i32 %t64 to i64
  %t65 = icmp eq i64 %t63, %t66
  %t67 = zext i1 %t65 to i8
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L262, label %L270
L270:
  ; [sparrow-os.adb:263:9]
  ; IF statement
  ; -- evaluate condition
  %t69 = load i64, ptr %got_s12252
  %t70 = add i32 0, 0
  %t72 = sext i32 %t70 to i64
  %t71 = icmp slt i64 %t69, %t72
  %t73 = zext i1 %t71 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L272, label %L273  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L272:
  ; [sparrow-os.adb:264:11]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t75 = load i32, ptr %file_s12250
  %t76 = call i32 @close(i32 %t75)
  ; bound check omitted: the operands confine the value to int
  store i32 %t76, ptr %status_s12253  ; assignment
  ; [sparrow-os.adb:265:11]
  ; RAISE sparrow__os__use_error
  %t78 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t78)  ; raise statement
  unreachable
L273:
  br label %L271
  ; -- END IF
L271:
  ; [sparrow-os.adb:267:9]
  ; ASSIGN Done :=
  %t79 = load i32, ptr %done_s12251, !range !7
  ; apply NATURAL (type conversion)
  %t80 = load i64, ptr %got_s12252
  %t83 = sext i32 0 to i64
  %t84 = sext i32 2147483647 to i64
  %t85 = icmp sge i64 %t80, %t83
  %t86 = icmp sle i64 %t80, %t84
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L275, label %L274, !prof !1
L274:
  br label %L265  ; bound check
L275:
  %t88 = trunc i64 %t80 to i32
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t79, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L276, label %L277, !prof !0
L276:
  br label %L265  ; arithmetic overflow
L277:
  %t96 = icmp sge i32 %t91, 0
  %t97 = icmp sle i32 %t91, 2147483647
  %t98 = and i1 %t96, %t97
  br i1 %t98, label %L279, label %L278, !prof !1
L278:
  br label %L265  ; bound check
L279:
  store i32 %t91, ptr %done_s12251  ; assignment
  ; -- back to loop header
  br label %L260
  ; -- END LOOP (L262)
L262:
  ; [sparrow-os.adb:269:7]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t99 = load i32, ptr %file_s12250
  %t100 = call i32 @close(i32 %t99)
  ; bound check omitted: the operands confine the value to int
  store i32 %t100, ptr %status_s12253  ; assignment
  ; [sparrow-os.adb:270:7]
  ; RETURN from Read_Part
  %t102 = load i32, ptr %done_s12251, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t102
}


; ============================================================
; PROCEDURE Copy_File
  ; [sparrow-os.adb:277:3]
; ============================================================
define void @sparrow__os__copy_file_s4156967407({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %from_s12254 = alloca {ptr, ptr}
  %to_s12255 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %c_from_s12256 = alloca {ptr, ptr}
  %c_to_s12257 = alloca {ptr, ptr}
  %source_s12258 = alloca i32
  %target_s12259 = alloca i32
  %chunk_s12260 = alloca [65536 x i8], align 4
  %got_s12261 = alloca i64
  %status_s12262 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L281, label %L280, !prof !1  ; stack extent probe
L280:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L281
L281:
  store {ptr, ptr} %p0, ptr %from_s12254
  store {ptr, ptr} %p1, ptr %to_s12255
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:278:5]
  ; CONST C_From : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %from_s12254
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_from_s12256  ; the object IS the result
  ; [sparrow-os.adb:279:5]
  ; CONST C_To : {ptr, ptr}
  ; apply Terminated (function)
  %t9 = load {ptr, ptr}, ptr %to_s12255
  %t10 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t9)
  store {ptr, ptr} %t10, ptr %c_to_s12257  ; the object IS the result
  ; [sparrow-os.adb:280:5]
  ; CONST Source : i32
  ; apply C_Open (function)
  %t12 = load {ptr, ptr}, ptr %c_from_s12256
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %t11 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t15 = add i32 0, 0
  %t16 = call i32 @open(i64 %t11, i32 0, i32 %t15)
  ; bound check omitted: the operands confine the value to int
  store i32 %t16, ptr %source_s12258
  ; [sparrow-os.adb:281:5]
  ; VAR Target : i32
  ; [sparrow-os.adb:282:5]
  ; VAR Chunk : ptr
  ; [sparrow-os.adb:283:5]
  ; VAR Got : i64
  ; [sparrow-os.adb:284:5]
  ; VAR Status : i32
  ; [sparrow-os.adb:286:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = load i32, ptr %source_s12258
  %t18 = add i32 0, 0
  %t19 = icmp slt i32 %t17, %t18
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br i1 %t21, label %L283, label %L284  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L283:
  ; [sparrow-os.adb:286:26]
  ; RAISE sparrow__os__use_error
  %t22 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t22)  ; raise statement
  unreachable
L284:
  br label %L282
  ; -- END IF
L282:
  ; [sparrow-os.adb:287:7]
  ; ASSIGN Target :=
  ; apply C_Open (function)
  %t24 = load {ptr, ptr}, ptr %c_to_s12257
  %a.data.25 = extractvalue {ptr, ptr} %t24, 0
  %t23 = ptrtoint ptr %a.data.25 to i64  ; 'ADDRESS (array data)
  %t27 = add i32 0, 420
  %t28 = call i32 @open(i64 %t23, i32 577, i32 %t27)
  ; bound check omitted: the operands confine the value to int
  store i32 %t28, ptr %target_s12259  ; assignment
  ; [sparrow-os.adb:288:7]
  ; IF statement
  ; -- evaluate condition
  %t30 = load i32, ptr %target_s12259
  %t31 = add i32 0, 0
  %t32 = icmp slt i32 %t30, %t31
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L286, label %L287  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L286:
  ; [sparrow-os.adb:289:9]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t35 = load i32, ptr %source_s12258
  %t36 = call i32 @close(i32 %t35)
  ; bound check omitted: the operands confine the value to int
  store i32 %t36, ptr %status_s12262  ; assignment
  ; [sparrow-os.adb:290:9]
  ; RAISE sparrow__os__use_error
  %t38 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t38)  ; raise statement
  unreachable
L287:
  br label %L285
  ; -- END IF
L285:
  ; [sparrow-os.adb:292:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L288
  ; -- loop header (L288)
L288:
  br label %L289
  ; -- loop body (L289)
L289:
  ; [sparrow-os.adb:293:9]
  ; ASSIGN Got :=
  ; apply C_Read (function)
  %t40 = load i32, ptr %source_s12258
  %t41 = ptrtoint ptr %chunk_s12260 to i64  ; 'ADDRESS
  %t42 = add i64 0, 65536  ; 'LENGTH (1)
  %t45 = icmp uge i64 %t42, 0
  %t46 = icmp sge i64 %t42, 0
  %t47 = and i1 %t46, %t45
  %t48 = icmp ule i64 %t42, 18446744073709551615
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L292, label %L291, !prof !1
L291:
  br label %L293
L293:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; bound check
  unreachable
L292:
  %t51 = call i64 @read(i32 %t40, i64 %t41, i64 %t42)
  store i64 %t51, ptr %got_s12261  ; assignment
  ; [sparrow-os.adb:294:9]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t53 = load i64, ptr %got_s12261
  %t54 = add i32 0, 0
  %t56 = sext i32 %t54 to i64
  %t55 = icmp sle i64 %t53, %t56
  %t57 = zext i1 %t55 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L290, label %L294
L294:
  ; [sparrow-os.adb:295:9]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Write (function)
  %t59 = load i32, ptr %target_s12259
  %t60 = ptrtoint ptr %chunk_s12260 to i64  ; 'ADDRESS
  ; apply size_t (type conversion)
  %t61 = load i64, ptr %got_s12261
  %t64 = icmp uge i64 %t61, 0
  %t65 = icmp sge i64 %t61, 0
  %t66 = and i1 %t65, %t64
  %t67 = icmp ule i64 %t61, 18446744073709551615
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L297, label %L296, !prof !1
L296:
  br label %L293  ; bound check
L297:
  %t69 = call i64 @write(i32 %t59, i64 %t60, i64 %t61)
  %t70 = load i64, ptr %got_s12261
  %t71 = icmp ne i64 %t69, %t70
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L298, label %L299  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L298:
  ; [sparrow-os.adb:296:11]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t74 = load i32, ptr %source_s12258
  %t75 = call i32 @close(i32 %t74)
  ; bound check omitted: the operands confine the value to int
  store i32 %t75, ptr %status_s12262  ; assignment
  ; [sparrow-os.adb:297:11]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t77 = load i32, ptr %target_s12259
  %t78 = call i32 @close(i32 %t77)
  ; bound check omitted: the operands confine the value to int
  store i32 %t78, ptr %status_s12262  ; assignment
  ; [sparrow-os.adb:298:11]
  ; RAISE sparrow__os__use_error
  %t80 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t80)  ; raise statement
  unreachable
L299:
  br label %L295
  ; -- END IF
L295:
  ; -- back to loop header
  br label %L288
  ; -- END LOOP (L290)
L290:
  ; [sparrow-os.adb:301:7]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  %t81 = load i32, ptr %source_s12258
  %t82 = call i32 @close(i32 %t81)
  ; bound check omitted: the operands confine the value to int
  store i32 %t82, ptr %status_s12262  ; assignment
  ; [sparrow-os.adb:302:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Close (function)
  %t84 = load i32, ptr %target_s12259
  %t85 = call i32 @close(i32 %t84)
  %t86 = add i32 0, 0
  %t87 = icmp ne i32 %t85, %t86
  %t88 = zext i1 %t87 to i8
  %t89 = load i64, ptr %got_s12261
  %t90 = add i32 0, 0
  %t92 = sext i32 %t90 to i64
  %t91 = icmp slt i64 %t89, %t92
  %t93 = zext i1 %t91 to i8
  %t95 = icmp ne i8 %t88, 0
  %t96 = icmp ne i8 %t93, 0
  %t94 = or i1 %t95, %t96
  %t97 = zext i1 %t94 to i8
  %t98 = icmp ne i8 %t97, 0
  br i1 %t98, label %L301, label %L302  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L301:
  ; [sparrow-os.adb:302:48]
  ; RAISE sparrow__os__use_error
  %t99 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t99)  ; raise statement
  unreachable
L302:
  br label %L300
  ; -- END IF
L300:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Create_File
  ; [sparrow-os.adb:309:3]
; ============================================================
define i32 @sparrow__os__create_file_s2476084859({ptr, ptr} %p0) {
entry:
  %path_s12263 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %c_path_s12264 = alloca {ptr, ptr}
  %file_s12265 = alloca i32
  %t21 = alloca [4 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L304, label %L303, !prof !1  ; stack extent probe
L303:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L304
L304:
  store {ptr, ptr} %p0, ptr %path_s12263
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-os.adb:310:5]
  ; CONST C_Path : {ptr, ptr}
  ; apply Terminated (function)
  %t7 = load {ptr, ptr}, ptr %path_s12263
  %t8 = call {ptr, ptr} @sparrow__os__terminated_s2511072277({ptr, ptr} %t7)
  store {ptr, ptr} %t8, ptr %c_path_s12264  ; the object IS the result
  ; [sparrow-os.adb:311:5]
  ; CONST File : i32
  ; apply C_Open (function)
  %t10 = load {ptr, ptr}, ptr %c_path_s12264
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %t9 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t13 = add i32 0, 420
  %t14 = call i32 @open(i64 %t9, i32 577, i32 %t13)
  ; bound check omitted: the operands confine the value to int
  store i32 %t14, ptr %file_s12265
  ; [sparrow-os.adb:313:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load i32, ptr %file_s12265
  %t16 = add i32 0, 0
  %t17 = icmp slt i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L306, label %L307  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L306:
  ; [sparrow-os.adb:313:24]
  ; RAISE sparrow__os__use_error
  %t20 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t20)  ; raise statement
  unreachable
L307:
  br label %L305
  ; -- END IF
L305:
  ; [sparrow-os.adb:314:7]
  ; RETURN from Create_File
  %t22 = getelementptr i8, ptr %t21, i64 0  ; field
  ; apply INTEGER (type conversion)
  %t23 = load i32, ptr %file_s12265
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t23, ptr %t22
  %t24 = load i32, ptr %t21, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t24
}


; ============================================================
; FUNCTION Is_Open
  ; [sparrow-os.adb:317:3]
; ============================================================
define i8 @sparrow__os__is_open_s3577344920(ptr nonnull readonly nocapture dereferenceable(4) %p0) inlinehint nounwind uwtable {
entry:
  %handle_s12266 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-os.adb:317:80]
  ; RETURN from Is_Open
  %t6 = getelementptr i8, ptr %handle_s12266, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Descriptor
  %t8 = add i32 0, 0
  %t9 = icmp sge i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; PROCEDURE Write_File
  ; [sparrow-os.adb:319:3]
; ============================================================
define void @sparrow__os__write_file_s4245399271(ptr nonnull readonly dereferenceable(4) %p0, {ptr, ptr} %p1) {
entry:
  %data_s12268 = alloca {ptr, ptr}
  %done_s12269 = alloca i32
  %sent_s12270 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L311, label %L310, !prof !1  ; stack extent probe
L310:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L311
L311:
  %handle_s12267 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12268
  ; [sparrow-os.adb:320:5]
  ; VAR Done : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %done_s12269
  ; [sparrow-os.adb:321:5]
  ; VAR Sent : i64
  ; [sparrow-os.adb:323:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L312
  ; -- loop header (L312)
L312:
  ; -- WHILE condition
  %t7 = load i32, ptr %done_s12269, !range !7
  %t9 = load {ptr, ptr}, ptr %data_s12268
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
  %t22 = sext i32 %t7 to i64
  %t21 = icmp slt i64 %t22, %t20
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L313, label %L314  ; WHILE cond -> body/exit
  ; -- loop body (L313)
L313:
  ; [sparrow-os.adb:324:9]
  ; ASSIGN Sent :=
  ; apply C_Write (function)
  ; apply int (type conversion)
  %t26 = getelementptr i8, ptr %handle_s12267, i64 0  ; field
  %t27 = load i32, ptr %t26  ; .Descriptor
  ; bound check omitted: the operands confine the value to int
  %t29 = load {ptr, ptr}, ptr %data_s12268
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t37 = load {ptr, ptr}, ptr %data_s12268
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %t41 = load i32, ptr %done_s12269, !range !7
  %t43 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L315, label %L316, !prof !0
L315:
  br label %L317
L317:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; arithmetic overflow
  unreachable
L316:
  %a.last = sext i32 %t44 to i64
  %t48 = sext i32 %a1.first.33 to i64
  %t49 = sext i32 %a1.last.35 to i64
  %index.offset = sub i64 %a.last, %t48  ; index - first
  %t51 = sub i64 %t49, %t48
  %t52 = add i64 %t51, 1
  %t53 = icmp slt i64 %t52, 1
  %index.room = select i1 %t53, i64 0, i64 %t52  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L318, label %L319, !prof !0
L318:
  br label %L317  ; index check failed
L319:
  %t56 = sext i32 %t44 to i64
  %t57 = sext i32 %a1.first.33 to i64
  %elt.offset = sub nsw i64 %t56, %t57  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t28 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t61 = load {ptr, ptr}, ptr %data_s12268
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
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
  %t73 = load i32, ptr %done_s12269, !range !7
  %t75 = sext i32 %t73 to i64
  %t76 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t72, i64 %t75)
  %t77 = extractvalue {i64, i1} %t76, 0
  %t78 = extractvalue {i64, i1} %t76, 1
  br i1 %t78, label %L320, label %L321, !prof !0
L320:
  br label %L317  ; arithmetic overflow
L321:
  %t81 = icmp uge i64 %t77, 0
  %t82 = icmp sge i64 %t77, 0
  %t83 = and i1 %t82, %t81
  %t84 = icmp ule i64 %t77, 18446744073709551615
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L323, label %L322, !prof !1
L322:
  br label %L317  ; bound check
L323:
  %t86 = call i64 @write(i32 %t27, i64 %t28, i64 %t77)
  store i64 %t86, ptr %sent_s12270  ; assignment
  ; [sparrow-os.adb:325:9]
  ; IF statement
  ; -- evaluate condition
  %t88 = load i64, ptr %sent_s12270
  %t89 = add i32 0, 0
  %t91 = sext i32 %t89 to i64
  %t90 = icmp sle i64 %t88, %t91
  %t92 = zext i1 %t90 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L325, label %L326  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L325:
  ; [sparrow-os.adb:325:27]
  ; RAISE sparrow__os__use_error
  %t94 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t94)  ; raise statement
  unreachable
L326:
  br label %L324
  ; -- END IF
L324:
  ; [sparrow-os.adb:326:9]
  ; ASSIGN Done :=
  %t95 = load i32, ptr %done_s12269, !range !7
  ; apply NATURAL (type conversion)
  %t96 = load i64, ptr %sent_s12270
  %t99 = sext i32 0 to i64
  %t100 = sext i32 2147483647 to i64
  %t101 = icmp sge i64 %t96, %t99
  %t102 = icmp sle i64 %t96, %t100
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L328, label %L327, !prof !1
L327:
  br label %L317  ; bound check
L328:
  %t104 = trunc i64 %t96 to i32
  %t106 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t104)
  %t107 = extractvalue {i32, i1} %t106, 0
  %t108 = extractvalue {i32, i1} %t106, 1
  br i1 %t108, label %L329, label %L330, !prof !0
L329:
  br label %L317  ; arithmetic overflow
L330:
  %t112 = icmp sge i32 %t107, 0
  %t113 = icmp sle i32 %t107, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L332, label %L331, !prof !1
L331:
  br label %L317  ; bound check
L332:
  store i32 %t107, ptr %done_s12269  ; assignment
  ; -- back to loop header
  br label %L312
  ; -- END LOOP (L314)
L314:
  ret void
}


; ============================================================
; PROCEDURE Close_File
  ; [sparrow-os.adb:330:3]
; ============================================================
define void @sparrow__os__close_file_s2526518331(ptr nonnull noalias dereferenceable(4) %p0) {
entry:
  %status_s12272 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L334, label %L333, !prof !1  ; stack extent probe
L333:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L334
L334:
  %handle_s12271 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-os.adb:331:5]
  ; VAR Status : i32
  ; [sparrow-os.adb:333:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %handle_s12271, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Descriptor
  %t8 = add i32 0, 0
  %t9 = icmp slt i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L336, label %L337  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L336:
  ; [sparrow-os.adb:333:37]
  ; RETURN from Close_File
  ret void
L337:
  br label %L335
  ; -- END IF
L335:
  ; [sparrow-os.adb:334:7]
  ; ASSIGN Status :=
  ; apply C_Close (function)
  ; apply int (type conversion)
  %t13 = getelementptr i8, ptr %handle_s12271, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .Descriptor
  ; bound check omitted: the operands confine the value to int
  %t15 = call i32 @close(i32 %t14)
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %status_s12272  ; assignment
  ; [sparrow-os.adb:335:7]
  ; ASSIGN .Descriptor :=
  %t18 = getelementptr i8, ptr %handle_s12271, i64 0  ; field
  %t19 = add i32 0, 1
  %t22 = sub nsw i32 0, %t19  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t22, ptr %t18  ; assignment
  ; [sparrow-os.adb:336:7]
  ; IF statement
  ; -- evaluate condition
  %t23 = load i32, ptr %status_s12272
  %t24 = add i32 0, 0
  %t25 = icmp ne i32 %t23, %t24
  %t26 = zext i1 %t25 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L339, label %L340  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L339:
  ; [sparrow-os.adb:336:27]
  ; RAISE sparrow__os__use_error
  %t28 = ptrtoint ptr @__exc.sparrow__os__use_error to i64
  call void @__ada_raise(i64 %t28)  ; raise statement
  unreachable
L340:
  br label %L338
  ; -- END IF
L338:
  ret void
}


; ============================================================
; FUNCTION Now
  ; [sparrow-os.adb:343:3]
; ============================================================
define i128 @sparrow__os__now_s2605198683(i32 %p0) {
entry:
  %clock_s12274 = alloca i32
  %result_s12275 = alloca [16 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L342, label %L341, !prof !1  ; stack extent probe
L341:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L342
L342:
  store i32 %p0, ptr %clock_s12274
  ; [sparrow-os.adb:344:5]
  ; VAR Result : ptr
  %t5 = getelementptr i8, ptr %result_s12275, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 16, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %result_s12275, i64 0
  %t7 = add i32 0, 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Seconds default
  %t9 = sext i32 %t7 to i64
  store i64 %t9, ptr %t8
  %t10 = add i32 0, 0
  %t11 = getelementptr i8, ptr %t6, i64 8  ; Nanoseconds default
  %t12 = sext i32 %t10 to i64
  store i64 %t12, ptr %t11
  ; [sparrow-os.adb:346:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Clock_Gettime (function)
  %t13 = load i32, ptr %clock_s12274
  %t14 = getelementptr i8, ptr %result_s12275, i64 0  ; 'Access
  %t16 = call i32 @clock_gettime(i32 %t13, ptr %t14)
  %t17 = add i32 0, 0
  %t18 = icmp ne i32 %t16, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br i1 %t20, label %L344, label %L345  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L344:
  ; [sparrow-os.adb:346:59]
  ; RAISE program_error
  %t21 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t21)  ; raise statement
  unreachable
L345:
  br label %L343
  ; -- END IF
L343:
  ; [sparrow-os.adb:347:7]
  ; RETURN from Now
  %t23 = load i128, ptr %result_s12275, align 1  ; the result travels in registers
  ret i128 %t23
}


; ============================================================
; FUNCTION Monotonic
  ; [sparrow-os.adb:350:3]
; ============================================================
define i64 @sparrow__os__monotonic_s2385909576() {
entry:
  %time_s12276 = alloca [16 x i8], align 8  ; record type
  %t8 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L347, label %L346, !prof !1  ; stack extent probe
L346:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L347
L347:
  ; [sparrow-os.adb:351:5]
  ; CONST Time : ptr
  ; apply Now (function)
  %t7 = call i128 @sparrow__os__now_s2605198683(i32 1)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %time_s12276, ptr %t8, i64 16, i1 false)
  ; [sparrow-os.adb:353:7]
  ; RETURN from Monotonic
  ; apply DURATION (type conversion)
  %t11 = getelementptr i8, ptr %time_s12276, i64 0  ; field
  %t12 = load i64, ptr %t11  ; .Seconds
  %t13 = sext i64 %t12 to i128
  %t14 = mul i128 %t13, 100000
  %t15 = trunc i128 %t14 to i64
  %t16 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t17 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t18 = icmp sge i64 %t15, %t16
  %t19 = icmp sle i64 %t15, %t17
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L349, label %L348, !prof !1
L348:
  br label %L350
L350:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L349:
  ; apply DURATION (type conversion)
  %t23 = getelementptr i8, ptr %time_s12276, i64 8  ; field
  %t24 = load i64, ptr %t23  ; .Nanoseconds
  %t25 = sext i64 %t24 to i128
  %t26 = mul i128 %t25, 100000
  %t27 = trunc i128 %t26 to i64
  %t28 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t29 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t30 = icmp sge i64 %t27, %t28
  %t31 = icmp sle i64 %t27, %t29
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L352, label %L351, !prof !1
L351:
  br label %L350  ; bound check
L352:
  %t33 = add i32 0, 1000000000
  %t35 = sext i32 %t33 to i64
  %t34 = sdiv i64 %t27, %t35
  %t37 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t15, i64 %t34)
  %t38 = extractvalue {i64, i1} %t37, 0
  %t39 = extractvalue {i64, i1} %t37, 1
  br i1 %t39, label %L353, label %L354, !prof !0
L353:
  br label %L350  ; arithmetic overflow
L354:
  %t40 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t41 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t42 = icmp sge i64 %t38, %t40
  %t43 = icmp sle i64 %t38, %t41
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L356, label %L355, !prof !1
L355:
  br label %L350  ; bound check
L356:
  ret i64 %t38
}


; ============================================================
; FUNCTION Unix_Nanoseconds
  ; [sparrow-os.adb:356:3]
; ============================================================
define i64 @sparrow__os__unix_nanoseconds_s2187272380() {
entry:
  %time_s12277 = alloca [16 x i8], align 8  ; record type
  %t8 = alloca i128, align 8  ; the result came back as a value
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
  ; [sparrow-os.adb:357:5]
  ; CONST Time : ptr
  ; apply Now (function)
  %t7 = call i128 @sparrow__os__now_s2605198683(i32 0)
  store i128 %t7, ptr %t8, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %time_s12277, ptr %t8, i64 16, i1 false)
  ; [sparrow-os.adb:359:7]
  ; RETURN from Unix_Nanoseconds
  ; apply Long (type conversion)
  %t11 = getelementptr i8, ptr %time_s12277, i64 0  ; field
  %t12 = load i64, ptr %t11  ; .Seconds
  %t13 = add i32 0, 1000000000
  %t15 = sext i32 %t13 to i64
  %t16 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t12, i64 %t15)
  %t17 = extractvalue {i64, i1} %t16, 0
  %t18 = extractvalue {i64, i1} %t16, 1
  br i1 %t18, label %L359, label %L360, !prof !0
L359:
  br label %L361
L361:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L360:
  ; apply Long (type conversion)
  %t21 = getelementptr i8, ptr %time_s12277, i64 8  ; field
  %t22 = load i64, ptr %t21  ; .Nanoseconds
  %t24 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t17, i64 %t22)
  %t25 = extractvalue {i64, i1} %t24, 0
  %t26 = extractvalue {i64, i1} %t24, 1
  br i1 %t26, label %L362, label %L363, !prof !0
L362:
  br label %L361  ; arithmetic overflow
L363:
  ret i64 %t25
}


; ============================================================
; FUNCTION Unix_Seconds
  ; [sparrow-os.adb:362:3]
; ============================================================
define i64 @sparrow__os__unix_seconds_s2187272380() inlinehint {
entry:
  %t7 = alloca i128, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L365, label %L364, !prof !1  ; stack extent probe
L364:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L365
L365:
  ; [sparrow-os.adb:362:46]
  ; RETURN from Unix_Seconds
  ; apply Long (type conversion)
  ; apply Now (function)
  %t6 = call i128 @sparrow__os__now_s2605198683(i32 0)
  store i128 %t6, ptr %t7, align 8
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  %t9 = load i64, ptr %t8  ; .Seconds
  ret i64 %t9
}

; Protected object: Counter_Lock
@sparrow__os__counter_lock = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Counter_Lock

; ============================================================
; PROCEDURE Add
  ; [sparrow-os.adb:376:7]
; ============================================================
define void @sparrow__os__counter_lock__add_s2421379653(ptr %__po, ptr %p0, i64 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, i32 %__level, i32 %__level_p0) {
entry:
  %item_s12283.level = alloca i32  ; the actual's accessibility level
  %item_s12283 = alloca ptr
  %amount_s12284 = alloca i64
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  store i32 %__level_p0, ptr %item_s12283.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12283
  store i64 %p1, ptr %amount_s12284
  %before_s12285 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-os.adb:378:11]
  ; ASSIGN Before :=
  ; apply Long (type conversion)
  %t6 = load ptr, ptr %item_s12283
  %t8 = icmp eq ptr %t6, null
  br i1 %t8, label %L368, label %L369, !prof !0
L368:
  br label %L370
L370:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L369:
  %t7 = load i64, ptr %t6  ; .ALL dereference
  store i64 %t7, ptr %before_s12285  ; assignment
  ; [sparrow-os.adb:379:11]
  %t11 = load ptr, ptr %item_s12283
  %t12 = icmp eq ptr %t11, null
  br i1 %t12, label %L371, label %L372, !prof !0
L371:
  br label %L370  ; access check (null dereference)
L372:
  %t13 = load ptr, ptr %item_s12283
  %t15 = icmp eq ptr %t13, null
  br i1 %t15, label %L373, label %L374, !prof !0
L373:
  br label %L370  ; access check (null dereference)
L374:
  %t14 = load i64, ptr %t13  ; .ALL dereference
  ; apply Atomic_Count (type conversion)
  %t16 = load i64, ptr %amount_s12284
  %t18 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t14, i64 %t16)
  %t19 = extractvalue {i64, i1} %t18, 0
  %t20 = extractvalue {i64, i1} %t18, 1
  br i1 %t20, label %L375, label %L376, !prof !0
L375:
  br label %L370  ; arithmetic overflow
L376:
  store i64 %t19, ptr %t11  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Store
  ; [sparrow-os.adb:382:7]
; ============================================================
define void @sparrow__os__counter_lock__store_s2912189042(ptr %__po, ptr %p0, i64 %p1, i32 %__level, i32 %__level_p0) {
entry:
  %item_s12286.level = alloca i32  ; the actual's accessibility level
  %item_s12286 = alloca ptr
  %val_s12287 = alloca i64
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  store i32 %__level_p0, ptr %item_s12286.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12286
  store i64 %p1, ptr %val_s12287
  ; [sparrow-os.adb:384:11]
  %t6 = load ptr, ptr %item_s12286
  %t7 = icmp eq ptr %t6, null
  br i1 %t7, label %L379, label %L380, !prof !0
L379:
  br label %L381
L381:
  %t8 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t8)  ; access check (null dereference)
  unreachable
L380:
  ; apply Atomic_Count (type conversion)
  %t9 = load i64, ptr %val_s12287
  ; bound check omitted: the operands confine the value to Atomic_Count
  store i64 %t9, ptr %t6  ; assignment
  ret void
}


; ============================================================
; FUNCTION Load
  ; [sparrow-os.adb:387:7]
; ============================================================
define i64 @sparrow__os__counter_lock__load_s2570083880(ptr %__po, ptr %p0, i32 %__level, i32 %__level_p0) inlinehint {
entry:
  %item_s12288.level = alloca i32  ; the actual's accessibility level
  %item_s12288 = alloca ptr
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  store i32 %__level_p0, ptr %item_s12288.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12288
  ; [sparrow-os.adb:387:71]
  ; RETURN from Load
  ; apply Long (type conversion)
  %t6 = load ptr, ptr %item_s12288
  %t8 = icmp eq ptr %t6, null
  br i1 %t8, label %L384, label %L385, !prof !0
L384:
  br label %L386
L386:
  %t9 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t9)  ; access check (null dereference)
  unreachable
L385:
  %t7 = load i64, ptr %t6  ; .ALL dereference
  ret i64 %t7
}


; ============================================================
; FUNCTION Fetch_Add
  ; [sparrow-os.adb:391:3]
; ============================================================
define i64 @sparrow__os__fetch_add_s2506649125(ptr %p0, i64 %p1, i32 %__level, i32 %__level_p0) personality ptr @__ada_personality {
entry:
  %item_s12289.level = alloca i32  ; the actual's accessibility level
  %item_s12289 = alloca ptr
  %amount_s12290 = alloca i64
  %before_s12291 = alloca i64
  %t8 = alloca i64  ; copy-in/copy-out temp
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L388, label %L387, !prof !1  ; stack extent probe
L387:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L388
L388:
  store i32 %__level_p0, ptr %item_s12289.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12289
  store i64 %p1, ptr %amount_s12290
  ; [sparrow-os.adb:392:5]
  ; VAR Before : i64
  ; [sparrow-os.adb:394:7]
  ; CALL Add
  ; apply Add (procedure)
  %t5 = load ptr, ptr %item_s12289
  %t6 = load i64, ptr %amount_s12290
  %t9 = load i64, ptr %before_s12291
  store i64 %t9, ptr %t8  ; copy-in
  %t10 = load i1, ptr @sparrow__os__counter_lock__add_s2421379653.elab  ; access-before-elaboration flag of Add
  br i1 %t10, label %L390, label %L389, !prof !1
L389:
  br label %L391
L391:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; subprogram body not yet elaborated
  unreachable
L390:
  %t13 = add i32 0, 0  ; static level
  %t14 = getelementptr i8, ptr @sparrow__os__counter_lock, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__os__counter_lock)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L393
L395:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L394
L393:
  %t18 = add i32 %__level, 0  ; the master in hand
  %t19 = add i32 %t18, 1  ; the callee's activation level
  %t20 = load i32, ptr %item_s12289.level  ; the level it carries
  invoke void @sparrow__os__counter_lock__add_s2421379653(ptr @sparrow__os__counter_lock, ptr %t5, i64 %t6, ptr %t8, i32 %t19, i32 %t20)
          to label %L397 unwind label %L396
L397:
  %t21 = load i64, ptr %t8  ; copy-out
  store i64 %t21, ptr %before_s12291  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  br label %L392
L396:
  %t22 = landingpad { ptr, i32 }
          cleanup
  br label %L395
L394:
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  call void @__ada_reraise()
  unreachable
L392:
  ; [sparrow-os.adb:395:7]
  ; RETURN from Fetch_Add
  %t23 = load i64, ptr %before_s12291
  ret i64 %t23
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-os.adb:398:3]
; ============================================================
define void @sparrow__os__add_s2912189042(ptr %p0, i64 %p1, i32 %__level, i32 %__level_p0) personality ptr @__ada_personality {
entry:
  %item_s12292.level = alloca i32  ; the actual's accessibility level
  %item_s12292 = alloca ptr
  %amount_s12293 = alloca i64
  %before_s12294 = alloca i64
  %t8 = alloca i64  ; copy-in/copy-out temp
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L399, label %L398, !prof !1  ; stack extent probe
L398:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L399
L399:
  store i32 %__level_p0, ptr %item_s12292.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12292
  store i64 %p1, ptr %amount_s12293
  ; [sparrow-os.adb:399:5]
  ; VAR Before : i64
  ; [sparrow-os.adb:401:7]
  ; CALL Add
  ; apply Add (procedure)
  %t5 = load ptr, ptr %item_s12292
  %t6 = load i64, ptr %amount_s12293
  %t9 = load i64, ptr %before_s12294
  store i64 %t9, ptr %t8  ; copy-in
  %t10 = load i1, ptr @sparrow__os__counter_lock__add_s2421379653.elab  ; access-before-elaboration flag of Add
  br i1 %t10, label %L401, label %L400, !prof !1
L400:
  br label %L402
L402:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; subprogram body not yet elaborated
  unreachable
L401:
  %t13 = add i32 0, 0  ; static level
  %t14 = getelementptr i8, ptr @sparrow__os__counter_lock, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__os__counter_lock)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L404
L406:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L405
L404:
  %t18 = add i32 %__level, 0  ; the master in hand
  %t19 = add i32 %t18, 1  ; the callee's activation level
  %t20 = load i32, ptr %item_s12292.level  ; the level it carries
  invoke void @sparrow__os__counter_lock__add_s2421379653(ptr @sparrow__os__counter_lock, ptr %t5, i64 %t6, ptr %t8, i32 %t19, i32 %t20)
          to label %L408 unwind label %L407
L408:
  %t21 = load i64, ptr %t8  ; copy-out
  store i64 %t21, ptr %before_s12294  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  br label %L403
L407:
  %t22 = landingpad { ptr, i32 }
          cleanup
  br label %L406
L405:
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  call void @__ada_reraise()
  unreachable
L403:
  ret void
}


; ============================================================
; PROCEDURE Store
  ; [sparrow-os.adb:404:3]
; ============================================================
define void @sparrow__os__store_s2912189042(ptr %p0, i64 %p1, i32 %__level, i32 %__level_p0) personality ptr @__ada_personality {
entry:
  %item_s12295.level = alloca i32  ; the actual's accessibility level
  %item_s12295 = alloca ptr
  %val_s12296 = alloca i64
  %t13 = alloca ptr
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
  store i32 %__level_p0, ptr %item_s12295.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12295
  store i64 %p1, ptr %val_s12296
  ; [sparrow-os.adb:404:69]
  ; CALL Store
  ; apply Store (procedure)
  %t5 = load ptr, ptr %item_s12295
  %t6 = load i64, ptr %val_s12296
  %t7 = load i1, ptr @sparrow__os__counter_lock__store_s2912189042.elab  ; access-before-elaboration flag of Store
  br i1 %t7, label %L412, label %L411, !prof !1
L411:
  br label %L413
L413:
  %t8 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t8)  ; subprogram body not yet elaborated
  unreachable
L412:
  %t10 = add i32 0, 0  ; static level
  %t11 = getelementptr i8, ptr @sparrow__os__counter_lock, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t10, ptr %t11 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__os__counter_lock)
  %t12 = call ptr @__ada_master_current()
  store ptr %t12, ptr %t13
  br label %L415
L417:
  %t14 = load ptr, ptr %t13
  call void @__ada_master_unwind(ptr %t14)
  br label %L416
L415:
  %t15 = add i32 %__level, 0  ; the master in hand
  %t16 = add i32 %t15, 1  ; the callee's activation level
  %t17 = load i32, ptr %item_s12295.level  ; the level it carries
  invoke void @sparrow__os__counter_lock__store_s2912189042(ptr @sparrow__os__counter_lock, ptr %t5, i64 %t6, i32 %t16, i32 %t17)
          to label %L419 unwind label %L418
L419:
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  br label %L414
L418:
  %t18 = landingpad { ptr, i32 }
          cleanup
  br label %L417
L416:
  call void @__ada_prot_unlock(ptr @sparrow__os__counter_lock)
  call void @__ada_reraise()
  unreachable
L414:
  ret void
}


; ============================================================
; FUNCTION Load
  ; [sparrow-os.adb:406:3]
; ============================================================
define i64 @sparrow__os__load_s2570083880(ptr %p0, i32 %__level, i32 %__level_p0) inlinehint personality ptr @__ada_personality {
entry:
  %item_s12297.level = alloca i32  ; the actual's accessibility level
  %item_s12297 = alloca ptr
  %t12 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L421, label %L420, !prof !1  ; stack extent probe
L420:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L421
L421:
  store i32 %__level_p0, ptr %item_s12297.level  ; the level the caller passed
  store ptr %p0, ptr %item_s12297
  ; [sparrow-os.adb:406:80]
  ; RETURN from Load
  ; apply Load (function)
  %t5 = load ptr, ptr %item_s12297
  %t6 = load i1, ptr @sparrow__os__counter_lock__load_s2570083880.elab  ; access-before-elaboration flag of Load
  br i1 %t6, label %L423, label %L422, !prof !1
L422:
  br label %L424
L424:
  %t7 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t7)  ; subprogram body not yet elaborated
  unreachable
L423:
  %t9 = add i32 0, 0  ; static level
  %t10 = getelementptr i8, ptr @sparrow__os__counter_lock, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t9, ptr %t10 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @sparrow__os__counter_lock)
  %t11 = call ptr @__ada_master_current()
  store ptr %t11, ptr %t12
  br label %L426
L428:
  %t13 = load ptr, ptr %t12
  call void @__ada_master_unwind(ptr %t13)
  br label %L427
L426:
  %t14 = add i32 %__level, 0  ; the master in hand
  %t15 = add i32 %t14, 1  ; the callee's activation level
  %t16 = load i32, ptr %item_s12297.level  ; the level it carries
  %t17 = invoke i64 @sparrow__os__counter_lock__load_s2570083880(ptr @sparrow__os__counter_lock, ptr %t5, i32 %t15, i32 %t16)
          to label %L430 unwind label %L429
L430:
  call void @__ada_prot_unlock_shared(ptr @sparrow__os__counter_lock)
  br label %L425
L429:
  %t18 = landingpad { ptr, i32 }
          cleanup
  br label %L428
L427:
  call void @__ada_prot_unlock_shared(ptr @sparrow__os__counter_lock)
  call void @__ada_reraise()
  unreachable
L425:
  ret i64 %t17
}


; Package body elaboration
define void @sparrow__os___elab() nounwind uwtable {
entry:
  ; elaborate No_File
  %t6 = getelementptr i8, ptr @sparrow__os__no_file, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 1
  %t11 = sub nsw i32 0, %t8  ; wrapping here is erroneous or impossible
  store i32 %t11, ptr %t7
  store i1 true, ptr @sparrow__os__has_variable_s3862502820.elab  ; Has_Variable body elaborated
  store i1 true, ptr @sparrow__os__variable_s2676459095.elab  ; Variable body elaborated
  store i1 true, ptr @sparrow__os__processor_count_s2162345698.elab  ; Processor_Count body elaborated
  store i1 true, ptr @sparrow__os__error_message_s4000210170.elab  ; Error_Message body elaborated
  store i1 true, ptr @sparrow__os__write_error_s2428157781.elab  ; Write_Error body elaborated
  store i1 true, ptr @sparrow__os__quit_s2701081346.elab  ; Quit body elaborated
  store i1 true, ptr @sparrow__os__exists_s3862502820.elab  ; Exists body elaborated
  store i1 true, ptr @sparrow__os__is_directory_s3862502820.elab  ; Is_Directory body elaborated
  store i1 true, ptr @sparrow__os__is_file_s3862502820.elab  ; Is_File body elaborated
  store i1 true, ptr @sparrow__os__size_s3864825756.elab  ; Size body elaborated
  store i1 true, ptr @sparrow__os__modified_s3864825756.elab  ; Modified body elaborated
  store i1 true, ptr @sparrow__os__compose_s2676459095.elab  ; Compose body elaborated
  store i1 true, ptr @sparrow__os__rename_s3429916118.elab  ; Rename body elaborated
  store i1 true, ptr @sparrow__os__delete_file_s2428157781.elab  ; Delete_File body elaborated
  store i1 true, ptr @sparrow__os__create_path_s2428157781.elab  ; Create_Path body elaborated
  store i1 true, ptr @sparrow__os__file_names_s2511072277.elab  ; File_Names body elaborated
  store i1 true, ptr @sparrow__os__read_part_s4114207478.elab  ; Read_Part body elaborated
  store i1 true, ptr @sparrow__os__copy_file_s4156967407.elab  ; Copy_File body elaborated
  store i1 true, ptr @sparrow__os__create_file_s2476084859.elab  ; Create_File body elaborated
  store i1 true, ptr @sparrow__os__is_open_s3577344920.elab  ; Is_Open body elaborated
  store i1 true, ptr @sparrow__os__write_file_s4245399271.elab  ; Write_File body elaborated
  store i1 true, ptr @sparrow__os__close_file_s2526518331.elab  ; Close_File body elaborated
  store i1 true, ptr @sparrow__os__monotonic_s2385909576.elab  ; Monotonic body elaborated
  store i1 true, ptr @sparrow__os__unix_nanoseconds_s2187272380.elab  ; Unix_Nanoseconds body elaborated
  store i1 true, ptr @sparrow__os__unix_seconds_s2187272380.elab  ; Unix_Seconds body elaborated
  ; elaborate Counter_Lock
  %t12 = getelementptr i8, ptr @sparrow__os__counter_lock, i64 0
  call void @__ada_prot_init(ptr %t12, ptr null, ptr null)
  store i1 true, ptr @sparrow__os__counter_lock__add_s2421379653.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__os__counter_lock__store_s2912189042.elab  ; Store body elaborated
  store i1 true, ptr @sparrow__os__counter_lock__load_s2570083880.elab  ; Load body elaborated
  store i1 true, ptr @sparrow__os__fetch_add_s2506649125.elab  ; Fetch_Add body elaborated
  store i1 true, ptr @sparrow__os__add_s2912189042.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__os__store_s2912189042.elab  ; Store body elaborated
  store i1 true, ptr @sparrow__os__load_s2570083880.elab  ; Load body elaborated
  store i1 true, ptr @sparrow__os.elab  ; OS body elaborated
  ret void
}

declare i64 @getenv(i64)
declare i64 @strerror(i32)
declare i64 @write(i32, i64, i64)
declare i64 @read(i32, i64, i64)
declare i32 @open(i64, i32, i32)
declare i32 @close(i32)
declare i32 @stat(i64, i64)
declare i32 @unlink(i64)
declare i32 @mkdir(i64, i32)
declare i64 @pread(i32, i64, i64, i64)
declare i32 @rename(i64, i64)
declare i64 @opendir(i64)
declare i64 @readdir(i64)
declare i32 @closedir(i64)
declare void @_exit(i32)

; String constants
@sparrow__os.elab = linkonce_odr global i1 false
@sparrow__os__has_variable_s3862502820.elab = linkonce_odr global i1 false
@sparrow__os__variable_s2676459095.elab = linkonce_odr global i1 false
@sparrow__os__processor_count_s2162345698.elab = linkonce_odr global i1 false
@sparrow__os__error_message_s4000210170.elab = linkonce_odr global i1 false
@sparrow__os__write_error_s2428157781.elab = linkonce_odr global i1 false
@sparrow__os__quit_s2701081346.elab = linkonce_odr global i1 false
@sparrow__os__exists_s3862502820.elab = linkonce_odr global i1 false
@sparrow__os__is_directory_s3862502820.elab = linkonce_odr global i1 false
@sparrow__os__is_file_s3862502820.elab = linkonce_odr global i1 false
@sparrow__os__size_s3864825756.elab = linkonce_odr global i1 false
@sparrow__os__modified_s3864825756.elab = linkonce_odr global i1 false
@sparrow__os__compose_s2676459095.elab = linkonce_odr global i1 false
@sparrow__os__rename_s3429916118.elab = linkonce_odr global i1 false
@sparrow__os__delete_file_s2428157781.elab = linkonce_odr global i1 false
@sparrow__os__create_path_s2428157781.elab = linkonce_odr global i1 false
@sparrow__os__file_names_s2511072277.elab = linkonce_odr global i1 false
@sparrow__os__read_part_s4114207478.elab = linkonce_odr global i1 false
@sparrow__os__copy_file_s4156967407.elab = linkonce_odr global i1 false
@sparrow__os__create_file_s2476084859.elab = linkonce_odr global i1 false
@sparrow__os__is_open_s3577344920.elab = linkonce_odr global i1 false
@sparrow__os__write_file_s4245399271.elab = linkonce_odr global i1 false
@sparrow__os__close_file_s2526518331.elab = linkonce_odr global i1 false
@sparrow__os__monotonic_s2385909576.elab = linkonce_odr global i1 false
@sparrow__os__unix_nanoseconds_s2187272380.elab = linkonce_odr global i1 false
@sparrow__os__unix_seconds_s2187272380.elab = linkonce_odr global i1 false
@sparrow__os__fetch_add_s2506649125.elab = linkonce_odr global i1 false
@sparrow__os__add_s2912189042.elab = linkonce_odr global i1 false
@sparrow__os__store_s2912189042.elab = linkonce_odr global i1 false
@sparrow__os__load_s2570083880.elab = linkonce_odr global i1 false
@sparrow__os__terminated_s2511072277.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__os__text_of_s2183666495.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__os__stat_of_s2865179266.elab = linkonce_odr global i1 false
@sparrow__os__word_at_s2826493931.elab = linkonce_odr global i1 false
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__os__now_s2605198683.elab = linkonce_odr global i1 false
@sparrow__os__counter_lock__add_s2421379653.elab = linkonce_odr global i1 false
@sparrow__os__counter_lock__store_s2912189042.elab = linkonce_odr global i1 false
@sparrow__os__counter_lock__load_s2570083880.elab = linkonce_odr global i1 false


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
define linkonce_odr i8 @interfaces__c__to_ada_s3380838621(i8 %p0) inlinehint {
entry:
  %item_s212 = alloca i8
  store i8 %p0, ptr %item_s212
  ; [turboada-runtime-legacy.ada:135:6]
  ; RETURN from To_Ada
  ; [turboada-runtime-legacy.ada:135:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load i8, ptr %item_s212, !range !9
  %t7 = sext i8 %t6 to i32
  %t9 = add i8 0, 127  ; Last'LAST
  %t10 = sext i8 %t9 to i32
  %t11 = icmp sgt i32 %t7, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L590, label %L591  ; IF expression condition
L590:
  %t14 = add i8 0, 63
  br label %L592
L592:
  br label %L589
L591:
  %t17 = load i8, ptr %item_s212, !range !9
  %t18 = sext i8 %t17 to i32
  %t19 = icmp slt i32 %t18, 0
  br i1 %t19, label %L595, label %L593, !prof !0
L593:
  %t20 = icmp sgt i32 %t18, 127
  br i1 %t20, label %L595, label %L594, !prof !0
L595:
  br label %L596
L596:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; 'VAL
  unreachable
L594:
  %t22 = trunc i32 %t18 to i8
  br label %L597
L597:
  br label %L589
L589:
  %t23 = phi i8 [ %t14, %L592 ], [ %t22, %L597 ]
  ret i8 %t23
}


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
define linkonce_odr i32 @interfaces__c__text_length_s2888014885({ptr, ptr} %p0, i8 %p1) {
entry:
  %item_s222 = alloca {ptr, ptr}
  %trim_nul_s223 = alloca i8
  %index_s224 = alloca i64  ; loop parameter
  store {ptr, ptr} %p0, ptr %item_s222
  store i8 %p1, ptr %trim_nul_s223
  ; [turboada-runtime-legacy.ada:173:5]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i8, ptr %trim_nul_s223, !range !10
  %t7 = icmp ne i8 %t5, 0
  %t8 = xor i1 %t7, 1
  %t6 = zext i1 %t8 to i8
  %t9 = icmp ne i8 %t6, 0
  br i1 %t9, label %L661, label %L662  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L661:
  ; [turboada-runtime-legacy.ada:174:7]
  ; RETURN from Text_Length
  %t11 = load {ptr, ptr}, ptr %item_s222
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i64, ptr %a.bounds, i32 0
  %a1.first = load i64, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i64, ptr %a.bounds, i32 1
  %a1.last = load i64, ptr %a1.last.addr
  %t17 = zext i64 %a1.first to i128
  %t18 = zext i64 %a1.last to i128
  %t19 = sub i128 %t18, %t17
  %t20 = add i128 %t19, 1
  %t21 = icmp sgt i128 %t17, %t18
  %t22 = select i1 %t21, i128 0, i128 %t20
  %t23 = trunc i128 %t22 to i32
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L664, label %L663, !prof !1
L663:
  br label %L665
L665:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; bound check
  unreachable
L664:
  ret i32 %t23
L662:
  br label %L660
  ; -- END IF
L660:
  ; [turboada-runtime-legacy.ada:176:5]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t30 = load {ptr, ptr}, ptr %item_s222
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.32 = getelementptr inbounds i64, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i64, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i64, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i64, ptr %a1.last.addr.34
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i64 %a1.first.33, %a1.last.35
  br i1 %Index.range.null, label %L669, label %L666, !prof !5  ; -> loop.exit / loop.init
L666:
  store i64 %a1.first.33, ptr %index_s224
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L667
L667:
  %t38 = load i64, ptr %index_s224
  ; [turboada-runtime-legacy.ada:177:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Item (symbol)
  %t39 = load {ptr, ptr}, ptr %item_s222
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i64, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i64, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i64, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i64, ptr %a1.last.addr.44
  %t46 = load i64, ptr %index_s224
  %elt.offset = sub nsw i64 %t46, %a1.first.43  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t51 = icmp eq i8 %a.elt, 0
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L671, label %L672  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L671:
  ; [turboada-runtime-legacy.ada:178:9]
  ; RETURN from Text_Length
  ; apply NATURAL (type conversion)
  %t54 = load i64, ptr %index_s224
  %t56 = load {ptr, ptr}, ptr %item_s222
  %a.bounds.57 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.58 = getelementptr inbounds i64, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i64, ptr %a1.first.addr.58
  %t61 = sub i64 %t54, %a1.first.59
  %t64 = zext i64 %t61 to i128
  %t65 = sext i32 0 to i128
  %t66 = sext i32 2147483647 to i128
  %t67 = icmp sge i128 %t64, %t65
  %t68 = icmp sle i128 %t64, %t66
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L674, label %L673, !prof !1
L673:
  br label %L665  ; bound check
L674:
  %t70 = trunc i64 %t61 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t70
L672:
  br label %L670
  ; -- END IF
L670:
  br label %L668
L668:
  %Index.at.last = icmp eq i64 %t38, %a1.last.35
  br i1 %Index.at.last, label %L669, label %L675  ; -> loop.exit / loop.inc
L675:
  %t72 = add nuw i64 %t38, 1
  store i64 %t72, ptr %index_s224
  br label %L667
L669:
  ; [turboada-runtime-legacy.ada:181:5]
  ; RAISE interfaces__c__terminator_error
  %t73 = ptrtoint ptr @__exc.interfaces__c__terminator_error to i64
  call void @__ada_raise(i64 %t73)  ; raise statement
  unreachable
}


; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:183:3]
; ============================================================
define linkonce_odr {ptr, ptr} @interfaces__c__to_ada_s2966292888({ptr, ptr} %p0, i8 %p1) {
entry:
  %item_s225 = alloca {ptr, ptr}
  %trim_nul_s226 = alloca i8
  %result_s227 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s228 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %item_s225
  store i8 %p1, ptr %trim_nul_s226
  ; [turboada-runtime-legacy.ada:184:5]
  ; VAR Result : {ptr, ptr}
  ; apply Text_Length (function)
  %t5 = load {ptr, ptr}, ptr %item_s225
  %t6 = load i8, ptr %trim_nul_s226, !range !10
  %t7 = call i32 @interfaces__c__text_length_s2888014885({ptr, ptr} %t5, i8 %t6)
  %t11 = icmp slt i32 1, 1
  %t12 = icmp sgt i32 %t7, 2147483647
  %t13 = or i1 %t11, %t12
  %t14 = icmp sle i32 1, %t7
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L678, label %L679, !prof !0
L678:
  br label %L680
L680:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; index range not compatible with index subtype
  unreachable
L679:
  %t18 = sext i32 1 to i64
  %t19 = sext i32 %t7 to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = mul i64 %t23, 1
  %t25 = icmp ugt i64 %t24, 2147483647
  br i1 %t25, label %L681, label %L682, !prof !0
L681:
  br label %L683
L683:
  %t26 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t26)  ; array object size exceeds INTEGER range
  unreachable
L682:
  %stack.now.27 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.28 = ptrtoint ptr %stack.now.27 to i64
  %frame.reaches = sub i64 %stack.now.addr.28, %t24  ; where this frame reaches
  %stack.floor.30 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.31 = icmp ugt i64 %frame.reaches, %stack.floor.30
  br i1 %stack.fits.31, label %L685, label %L684, !prof !1  ; stack extent probe
L684:
  call void @__ada_stack_check(i64 %t24)  ; storage exhaustion check
  br label %L685
L685:
  %t32 = alloca i8, i64 %t24, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t32)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t7, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s227
  ; [turboada-runtime-legacy.ada:186:5]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t38 = load {ptr, ptr}, ptr %result_s227
  %a.bounds = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.42
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L689, label %L686, !prof !5  ; -> loop.exit / loop.init
L686:
  store i32 %a1.first, ptr %index_s228
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L687
L687:
  %t46 = load i32, ptr %index_s228
  ; [turboada-runtime-legacy.ada:187:7]
  ; ASSIGN indexed/slice :=
  %t47 = load {ptr, ptr}, ptr %result_s227
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = load i32, ptr %index_s228, !range !8
  %t55 = sext i32 %t54 to i64
  %t56 = sext i32 %a1.first.51 to i64
  %elt.offset = sub nsw i64 %t55, %t56  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply To_Ada (function)
  ; apply Item (symbol)
  %t59 = load {ptr, ptr}, ptr %item_s225
  %a.data.60 = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i64, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i64, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i64, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i64, ptr %a1.last.addr.64
  %t67 = load {ptr, ptr}, ptr %item_s225
  %a.bounds.68 = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.69 = getelementptr inbounds i64, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i64, ptr %a1.first.addr.69
  ; apply size_t (type conversion)
  %t71 = load i32, ptr %index_s228, !range !8
  %t72 = add i32 0, 1
  %t74 = sub nsw i32 %t71, %t72  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to size_t
  %t75 = zext i32 %t74 to i64
  %t77 = add i64 %a1.first.70, %t75
  %index.offset = sub i64 %t77, %a1.first.63  ; index - first
  %t79 = sub i64 %a1.last.65, %a1.first.63
  %t80 = add i64 %t79, 1
  %t81 = icmp ugt i64 %a1.first.63, %a1.last.65
  %index.room = select i1 %t81, i64 0, i64 %t80  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L690, label %L691, !prof !0
L690:
  br label %L680  ; index check failed
L691:
  %elt.offset.84 = sub nsw i64 %t77, %a1.first.63  ; index - A'FIRST
  %a.elt.addr.85 = getelementptr inbounds i8, ptr %a.data.60, i64 %elt.offset.84  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.85  ; A (I)
  %t87 = call i8 @interfaces__c__to_ada_s3380838621(i8 %a.elt)
  ; bound check omitted: the operands confine the value to CHARACTER
  store i8 %t87, ptr %a.elt.addr  ; assignment
  br label %L688
L688:
  %Index.at.last = icmp eq i32 %t46, %a1.last
  br i1 %Index.at.last, label %L689, label %L692  ; -> loop.exit / loop.inc
L692:
  %t89 = add nsw i32 %t46, 1
  store i32 %t89, ptr %index_s228
  br label %L687
L689:
  ; [turboada-runtime-legacy.ada:189:5]
  ; RETURN from To_Ada
  %t90 = load {ptr, ptr}, ptr %result_s227
  %a.data.91 = extractvalue {ptr, ptr} %t90, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t97 = sext i32 %a1.first.94 to i64
  %t98 = sext i32 %a1.last.96 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = mul i64 %t102, 1
  %a.block.bytes = add i64 %t103, 8  ; bounds and elements together
  %a.bounds.105 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.106 = getelementptr i8, ptr %a.bounds.105, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.105, ptr %a.bounds.92, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.106, ptr %a.data.91, i64 %t103, i1 false)
  %fat.data.107 = insertvalue {ptr, ptr} undef, ptr %a.data.106, 0
  %fat.108 = insertvalue {ptr, ptr} %fat.data.107, ptr %a.bounds.105, 1
  ret {ptr, ptr} %fat.108
}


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
@interfaces__c__strings__null_ptr = linkonce_odr global i64 0

; ============================================================
; PROCEDURE Memory_Copy
  ; [turboada-runtime-legacy.ada:268:3]
; ============================================================
define linkonce_odr void @interfaces__c__strings__memory_copy_s3164761609(i64 %p0, i64 %p1, i64 %p2) {
entry:
  %target_s273 = alloca i64
  %source_s274 = alloca i64
  %size_s275 = alloca i64
  %copied_to_s276 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L745, label %L744, !prof !1  ; stack extent probe
L744:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L745
L745:
  store i64 %p0, ptr %target_s273
  store i64 %p1, ptr %source_s274
  store i64 %p2, ptr %size_s275
  ; [turboada-runtime-legacy.ada:269:5]
  ; CONST Copied_To : i64
  ; apply Memory_Copy_Raw (function)
  %t5 = load i64, ptr %target_s273
  %t6 = load i64, ptr %source_s274
  %t7 = load i64, ptr %size_s275
  %t8 = call i64 @memcpy(i64 %t5, i64 %t6, i64 %t7)
  store i64 %t8, ptr %copied_to_s276
  ; [turboada-runtime-legacy.ada:271:5]
  ; IF statement
  ; -- evaluate condition
  ; apply /= (function)
  %t9 = load i64, ptr %copied_to_s276
  %t10 = load i64, ptr %target_s273
  %t11 = icmp ne i64 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L747, label %L748  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L747:
  ; [turboada-runtime-legacy.ada:271:45]
  ; RAISE program_error
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; raise statement
  unreachable
L748:
  br label %L746
  ; -- END IF
L746:
  ret void
}


; ============================================================
; FUNCTION Offset_Of
  ; [turboada-runtime-legacy.ada:273:3]
; ============================================================
; FUNCTION Copied
  ; [turboada-runtime-legacy.ada:275:3]
; ============================================================
; FUNCTION To_Chars_Ptr
  ; [turboada-runtime-legacy.ada:286:3]
; ============================================================
; FUNCTION New_Char_Array
  ; [turboada-runtime-legacy.ada:297:3]
; ============================================================
; FUNCTION New_String
  ; [turboada-runtime-legacy.ada:314:3]
; ============================================================
; PROCEDURE Free
  ; [turboada-runtime-legacy.ada:316:3]
; ============================================================
; FUNCTION Strlen
  ; [turboada-runtime-legacy.ada:323:3]
; ============================================================
define linkonce_odr i64 @interfaces__c__strings__strlen_s3465164227(i64 %p0) {
entry:
  %item_s291 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L830, label %L829, !prof !1  ; stack extent probe
L829:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L830
L830:
  store i64 %p0, ptr %item_s291
  ; [turboada-runtime-legacy.ada:325:5]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i64, ptr %item_s291
  %t7 = icmp eq i64 %t5, 0
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L832, label %L833  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L832:
  ; [turboada-runtime-legacy.ada:326:7]
  ; RAISE interfaces__c__strings__dereference_error
  %t10 = ptrtoint ptr @__exc.interfaces__c__strings__dereference_error to i64
  call void @__ada_raise(i64 %t10)  ; raise statement
  unreachable
L833:
  br label %L831
  ; -- END IF
L831:
  ; [turboada-runtime-legacy.ada:328:5]
  ; RETURN from Strlen
  ; apply C_Strlen (function)
  %t11 = load i64, ptr %item_s291
  %t12 = call i64 @strlen(i64 %t11)
  ret i64 %t12
}


; ============================================================
; FUNCTION Value
  ; [turboada-runtime-legacy.ada:330:3]
; ============================================================
; FUNCTION Prefix_Length
  ; [turboada-runtime-legacy.ada:337:3]
; ============================================================
; FUNCTION Value
  ; [turboada-runtime-legacy.ada:349:3]
; ============================================================
; FUNCTION Value
  ; [turboada-runtime-legacy.ada:368:3]
; ============================================================
define linkonce_odr {ptr, ptr} @interfaces__c__strings__value_s2395089191(i64 %p0) {
entry:
  %item_s303 = alloca i64
  %length_s304 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s305 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i64]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L875, label %L874, !prof !1  ; stack extent probe
L874:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L875
L875:
  store i64 %p0, ptr %item_s303
  ; [turboada-runtime-legacy.ada:369:5]
  ; CONST Length : i64
  ; apply Strlen (function)
  %t5 = load i64, ptr %item_s303
  %t6 = call i64 @interfaces__c__strings__strlen_s3465164227(i64 %t5)
  store i64 %t6, ptr %length_s304
  ; [turboada-runtime-legacy.ada:371:5]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i64, ptr %length_s304
  %t8 = add i32 0, 0
  %t10 = zext i32 %t8 to i64
  %t9 = icmp eq i64 %t7, %t10
  %t11 = zext i1 %t9 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L877, label %L878  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L877:
  ; [turboada-runtime-legacy.ada:372:7]
  ; RETURN from Value
  %t13 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %t24 = sub i64 %t23, %t22
  %t25 = add i64 %t24, 1
  %t26 = icmp sgt i64 %t22, %t23
  %t27 = select i1 %t26, i64 0, i64 %t25
  %t28 = mul i64 %t27, 1
  %a.block.bytes = add i64 %t28, 8  ; bounds and elements together
  %a.bounds.30 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.31 = getelementptr i8, ptr %a.bounds.30, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.30, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.31, ptr %a.data, i64 %t28, i1 false)
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %a.data.31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr %a.bounds.30, 1
  ret {ptr, ptr} %fat.33
L878:
  br label %L876
  ; -- END IF
L876:
  ; [turboada-runtime-legacy.ada:374:5]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [turboada-runtime-legacy.ada:375:7]
  ; VAR Text : {ptr, ptr}
  %t36 = load i64, ptr %length_s304
  %t37 = add i32 0, 1
  %t39 = sext i32 %t37 to i64
  %t40 = sub i64 %t36, %t39
  %t44 = icmp ult i64 0, 0
  %t45 = icmp ugt i64 %t40, 18446744073709551615
  %t46 = or i1 %t44, %t45
  %t47 = icmp ule i64 0, %t40
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L879, label %L880, !prof !0
L879:
  br label %L881
L881:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; index range not compatible with index subtype
  unreachable
L880:
  %t51 = trunc i64 %t40 to i32
  %t52 = sext i32 0 to i64
  %t53 = sext i32 %t51 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = mul i64 %t57, 1
  %t59 = icmp ugt i64 %t58, 2147483647
  br i1 %t59, label %L882, label %L883, !prof !0
L882:
  br label %L884
L884:
  %t60 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t60)  ; array object size exceeds INTEGER range
  unreachable
L883:
  %stack.now.61 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.62 = ptrtoint ptr %stack.now.61 to i64
  %frame.reaches = sub i64 %stack.now.addr.62, %t58  ; where this frame reaches
  %stack.floor.64 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.65 = icmp ugt i64 %frame.reaches, %stack.floor.64
  br i1 %stack.fits.65, label %L886, label %L885, !prof !1  ; stack extent probe
L885:
  call void @__ada_stack_check(i64 %t58)  ; storage exhaustion check
  br label %L886
L886:
  %t66 = alloca i8, i64 %t58, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t66)
  %t68 = sext i32 0 to i64
  %t69 = sext i32 %t51 to i64
  %a1.first.addr.70 = getelementptr inbounds i64, ptr %a.bounds.slot, i32 0
  store i64 %t68, ptr %a1.first.addr.70
  %a1.last.addr.71 = getelementptr inbounds i64, ptr %a.bounds.slot, i32 1
  store i64 %t69, ptr %a1.last.addr.71
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.73, ptr %text_s305
  ; [turboada-runtime-legacy.ada:377:7]
  ; CALL Memory_Copy
  ; apply Memory_Copy (procedure)
  %t75 = load {ptr, ptr}, ptr %text_s305
  %a.data.76 = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i64, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i64, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i64, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i64, ptr %a1.last.addr.80
  %t82 = add i32 0, 0
  %t83 = sext i32 %t82 to i64
  %index.offset = sub i64 %t83, %a1.first.79  ; index - first
  %t85 = sub i64 %a1.last.81, %a1.first.79
  %t86 = add i64 %t85, 1
  %t87 = icmp ugt i64 %a1.first.79, %a1.last.81
  %index.room = select i1 %t87, i64 0, i64 %t86  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L887, label %L888, !prof !0
L887:
  br label %L881  ; index check failed
L888:
  %elt.offset = sub nsw i64 %t83, %a1.first.79  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.76, i64 %elt.offset  ; &A (I)
  %t74 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply ADDRESS (type conversion)
  %t92 = load i64, ptr %item_s303
  %t93 = load i64, ptr %length_s304
  call void @interfaces__c__strings__memory_copy_s3164761609(i64 %t74, i64 %t92, i64 %t93)
  ; [turboada-runtime-legacy.ada:378:7]
  ; RETURN from Value
  ; apply To_Ada (function)
  %t94 = load {ptr, ptr}, ptr %text_s305
  %t96 = call {ptr, ptr} @interfaces__c__to_ada_s2966292888({ptr, ptr} %t94, i8 0)
  %a.data.97 = extractvalue {ptr, ptr} %t96, 0
  %a.bounds.98 = extractvalue {ptr, ptr} %t96, 1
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
  %t109 = mul i64 %t108, 1
  %a.block.bytes.110 = add i64 %t109, 8  ; bounds and elements together
  %a.bounds.111 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.110)
  %a.data.112 = getelementptr i8, ptr %a.bounds.111, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.111, ptr %a.bounds.98, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.112, ptr %a.data.97, i64 %t109, i1 false)
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %a.data.112, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr %a.bounds.111, 1
  ret {ptr, ptr} %fat.114
}


; ============================================================
; FUNCTION Value
  ; [turboada-runtime-legacy.ada:381:3]
; ============================================================
; PROCEDURE Update
  ; [turboada-runtime-legacy.ada:394:3]
; ============================================================
; PROCEDURE Update
  ; [turboada-runtime-legacy.ada:410:3]
; Package body elaboration
define linkonce_odr void @interfaces__c__strings___elab() nounwind uwtable {
entry:
  ; elaborate Null_Ptr
  ; apply chars_ptr (type conversion)
  ; bound check omitted: the operands confine the value to chars_ptr
  store i64 0, ptr @interfaces__c__strings__null_ptr
  store i1 true, ptr @interfaces__c__strings__to_chars_ptr_s3187049803.elab  ; To_Chars_Ptr body elaborated
  store i1 true, ptr @interfaces__c__strings__new_char_array_s2881803117.elab  ; New_Char_Array body elaborated
  store i1 true, ptr @interfaces__c__strings__new_string_s4072179635.elab  ; New_String body elaborated
  store i1 true, ptr @interfaces__c__strings__free_s2712666261.elab  ; Free body elaborated
  store i1 true, ptr @interfaces__c__strings__strlen_s3465164227.elab  ; Strlen body elaborated
  store i1 true, ptr @interfaces__c__strings__value_s2744217195.elab  ; Value body elaborated
  store i1 true, ptr @interfaces__c__strings__value_s2779369743.elab  ; Value body elaborated
  store i1 true, ptr @interfaces__c__strings__value_s2395089191.elab  ; Value body elaborated
  store i1 true, ptr @interfaces__c__strings__value_s4040187803.elab  ; Value body elaborated
  store i1 true, ptr @interfaces__c__strings__update_s2309551086.elab  ; Update body elaborated
  store i1 true, ptr @interfaces__c__strings__update_s3817056964.elab  ; Update body elaborated
  store i1 true, ptr @interfaces__c__strings.elab  ; Strings body elaborated
  ret void
}

declare i64 @memcpy(i64, i64, i64)

; String constants
@interfaces__c__strings.elab = linkonce_odr global i1 false
@interfaces__c__strings__to_chars_ptr_s3187049803.elab = linkonce_odr global i1 false
@interfaces__c__strings__new_char_array_s2881803117.elab = linkonce_odr global i1 false
@interfaces__c__strings__new_string_s4072179635.elab = linkonce_odr global i1 false
@interfaces__c__strings__free_s2712666261.elab = linkonce_odr global i1 false
@interfaces__c__strings__value_s2744217195.elab = linkonce_odr global i1 false
@interfaces__c__strings__value_s2779369743.elab = linkonce_odr global i1 false
@interfaces__c__strings__value_s2395089191.elab = linkonce_odr global i1 false
@interfaces__c__strings__value_s4040187803.elab = linkonce_odr global i1 false
@interfaces__c__strings__strlen_s3465164227.elab = linkonce_odr global i1 false
@interfaces__c__strings__update_s2309551086.elab = linkonce_odr global i1 false
@interfaces__c__strings__update_s3817056964.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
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
  br i1 %stack.fits, label %L1317, label %L1316, !prof !1  ; stack extent probe
L1316:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1317
L1317:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1319, label %L1318, !prof !1
L1318:
  br label %L1320
L1320:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1319:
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
define linkonce_odr void @sparrow__strings__str_unbound.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1347
L1349:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1348
L1347:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1351 unwind label %L1350
L1351:
  br label %L1352
L1350:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1349
L1348:
  store i8 1, ptr @__finalize_failed
  br label %L1352
L1352:
  ret void
}

declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i8 0, i8 -128}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
