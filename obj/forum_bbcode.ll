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
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; External Ada subprogram declarations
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

  ; [forum_bbcode.adb:9:4]
  ; CONST Closing_Html : ptr
@forum_bbcode__closing_html = global [5 x [24 x i8]] zeroinitializer, align 4
  ; [forum_bbcode.adb:14:4]
  ; CONST Max_Depth : i32
  ; [forum_bbcode.adb:15:4]
  ; CONST Max_Tag : i32

; ============================================================
; FUNCTION Escaped
  ; [forum_bbcode.adb:19:4]
; ============================================================
define {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %p0, i8 %p1) personality ptr @__ada_personality {
entry:
  %text_s12132 = alloca {ptr, ptr}
  %breaks_s12133 = alloca i8
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12134 = alloca [24 x i8], align 8  ; record type
  %symbol__component_s12135 = alloca ptr  ; the component this iteration names
  %t27 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %t84 = alloca i8
  %t130 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t156 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot.170 = alloca [2 x i32]  ; bounds for 1 dims
  %t213 = alloca ptr
  %t228 = alloca ptr
  %t238 = alloca ptr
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
  store {ptr, ptr} %p0, ptr %text_s12132
  store i8 %p1, ptr %breaks_s12133
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3
L5:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L4
L3:
  ; [forum_bbcode.adb:20:7]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12134, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12134, i64 0
  %t11 = inttoptr i64 0 to ptr
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Data default
  %t14 = icmp eq ptr %t11, null
  br i1 %t14, label %L8, label %L7
L7:
  %t15 = load {ptr, ptr}, ptr %t11
  br label %L9
L8:
  br label %L9
L9:
  %t13 = phi {ptr, ptr} [ %t15, %L7 ], [ zeroinitializer, %L8 ]
  store {ptr, ptr} %t13, ptr %t12
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L11, label %L10, !prof !1
L10:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L11:
  %t25 = getelementptr i8, ptr %t10, i64 20  ; Last default
  store i32 %t16, ptr %t25
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12134)
          to label %L12 unwind label %L6
L12:
  store i32 1, ptr %t5
  ; [forum_bbcode.adb:22:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t28 = load {ptr, ptr}, ptr %text_s12132
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = sext i32 %a1.first to i64
  %t36 = sext i32 %a1.last to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %Symbol.last = sub i64 %t40, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t40, 0
  br i1 %Symbol.none, label %L16, label %L13, !prof !5  ; -> loop.exit / loop.init
L13:
  store i64 0, ptr %t27
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L14
L14:
  %t45 = load i64, ptr %t27
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t45  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12135  ; the component this iteration names
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_bbcode.adb:23:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t50 = load ptr, ptr %symbol__component_s12135  ; renamed address
  %t49 = load i8, ptr %t50
  ; -- dispatch 8 alternative(s): 7 switch entry(s), 0 range compare(s)
  switch i8 %t49, label %L25 [ i8 38, label %L18 i8 60, label %L19 i8 62, label %L20 i8 34, label %L21 i8 39, label %L22 i8 10, label %L23 i8 13, label %L24 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L18)
L18:
  ; [forum_bbcode.adb:24:30]
  ; CALL Append
  ; apply Append (procedure)
  %t52 = getelementptr [5 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %fat)
          to label %L26 unwind label %L6
L26:
  br label %L17
  ; -- alternative #2 body (L19)
L19:
  ; [forum_bbcode.adb:25:30]
  ; CALL Append
  ; apply Append (procedure)
  %t56 = getelementptr [4 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd2, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %fat.58)
          to label %L27 unwind label %L6
L27:
  br label %L17
  ; -- alternative #3 body (L20)
L20:
  ; [forum_bbcode.adb:26:30]
  ; CALL Append
  ; apply Append (procedure)
  %t60 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd3, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %fat.62)
          to label %L28 unwind label %L6
L28:
  br label %L17
  ; -- alternative #4 body (L21)
L21:
  ; [forum_bbcode.adb:27:30]
  ; CALL Append
  ; apply Append (procedure)
  %t64 = getelementptr [6 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd4, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %fat.66)
          to label %L29 unwind label %L6
L29:
  br label %L17
  ; -- alternative #5 body (L22)
L22:
  ; [forum_bbcode.adb:28:30]
  ; CALL Append
  ; apply Append (procedure)
  %t68 = getelementptr [5 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr @.bnd5, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %fat.70)
          to label %L30 unwind label %L6
L30:
  br label %L17
  ; -- alternative #6 body (L23)
L23:
  ; [forum_bbcode.adb:29:24]
  ; CALL Append
  ; apply Append (procedure)
  ; [forum_bbcode.adb:29:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t72 = load i8, ptr %breaks_s12133, !range !7
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L32, label %L33  ; IF expression condition
L32:
  %t74 = getelementptr [4 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd6, 1
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %fat.76, 0
  store i8 10, ptr %t84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd7, 1
  %a.bounds.87 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %fat.86, 0
  %t93 = sext i32 %a1.first.80 to i64
  %t94 = sext i32 %a1.last.82 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %t99 = sext i32 %a1.first.89 to i64
  %t100 = sext i32 %a1.last.91 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = add i64 %t98, %t104
  %t106 = icmp eq i64 %t98, 0
  %t107 = select i1 %t106, i32 %a1.first.89, i32 %a1.first.80  ; result low (null-left → right's low)
  %t108 = sext i32 %t107 to i64
  %t109 = add i64 %t108, %t105
  %t110 = sub i64 %t109, 1  ; low + total_len - 1
  %t111 = sext i32 %a1.last.91 to i64
  %t112 = select i1 %t106, i64 %t111, i64 %t110  ; result high (null-left → right's high)
  %t113 = icmp ne i64 %t105, 0
  %t115 = sext i32 2147483647 to i64
  %t116 = icmp sgt i64 %t112, %t115
  %t117 = and i1 %t116, %t113  ; upper-bound check (non-null result)
  br i1 %t117, label %L34, label %L35, !prof !0
L34:
  %t118 = ptrtoint ptr @__exc.constraint_error to i64
  %t119 = inttoptr i64 %t118 to ptr
  store ptr %t119, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t120 = load ptr, ptr @__pending_detail
  store ptr %t120, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L35:
  %a.block.bytes = add i64 %t105, 8  ; bounds and elements together
  %a.bounds.122 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L36 unwind label %L6
L36:
  %a.data.123 = getelementptr i8, ptr %a.bounds.122, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.123, ptr %a.data.83, i64 %t98, i1 false)
  %t124 = getelementptr i8, ptr %a.data.123, i64 %t98
  call void @llvm.memcpy.p0.p0.i64(ptr %t124, ptr %a.data.92, i64 %t104, i1 false)
  %t125 = trunc i64 %t112 to i32
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  store i32 %t107, ptr %a1.first.addr.126
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  store i32 %t125, ptr %a1.last.addr.127
  %fat.data.128 = insertvalue {ptr, ptr} undef, ptr %a.data.123, 0
  %fat.129 = insertvalue {ptr, ptr} %fat.data.128, ptr %a.bounds.122, 1
  br label %L37
L37:
  br label %L31
L33:
  %t134 = zext i8 10 to i32
  %t135 = icmp sge i32 %t134, 0
  %t136 = icmp sle i32 %t134, 255
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L39, label %L38, !prof !1
L38:
  %t138 = ptrtoint ptr @__exc.constraint_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; bound check
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L39:
  %t141 = getelementptr i8, ptr %t130, i32 0
  store i8 10, ptr %t141
  %a1.first.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.145
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.146
  %fat.data.147 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.148 = insertvalue {ptr, ptr} %fat.data.147, ptr %a.bounds.slot, 1
  br label %L40
L40:
  br label %L31
L31:
  %t149 = phi {ptr, ptr} [ %fat.129, %L37 ], [ %fat.148, %L40 ]
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %t149)
          to label %L41 unwind label %L6
L41:
  br label %L17
  ; -- alternative #7 body (L24)
L24:
  ; [forum_bbcode.adb:30:24]
  ; CALL Append
  ; apply Append (procedure)
  ; [forum_bbcode.adb:30:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t151 = load i8, ptr %breaks_s12133, !range !7
  %t152 = icmp ne i8 %t151, 0
  br i1 %t152, label %L43, label %L44  ; IF expression condition
L43:
  %t153 = getelementptr [0 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd8, 1
  br label %L45
L45:
  br label %L42
L44:
  %t160 = zext i8 13 to i32
  %t161 = icmp sge i32 %t160, 0
  %t162 = icmp sle i32 %t160, 255
  %t163 = and i1 %t161, %t162
  br i1 %t163, label %L47, label %L46, !prof !1
L46:
  %t164 = ptrtoint ptr @__exc.constraint_error to i64
  %t165 = inttoptr i64 %t164 to ptr
  store ptr %t165, ptr @__current_exception  ; bound check
  %t166 = load ptr, ptr @__pending_detail
  store ptr %t166, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L47:
  %t167 = getelementptr i8, ptr %t156, i32 0
  store i8 13, ptr %t167
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %a.bounds.slot.170, i32 0
  store i32 1, ptr %a1.first.addr.171
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.slot.170, i32 1
  store i32 1, ptr %a1.last.addr.172
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %t156, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr %a.bounds.slot.170, 1
  br label %L48
L48:
  br label %L42
L42:
  %t175 = phi {ptr, ptr} [ %fat.155, %L45 ], [ %fat.174, %L48 ]
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12134, {ptr, ptr} %t175)
          to label %L49 unwind label %L6
L49:
  br label %L17
  ; -- alternative #8 body (L25)
L25:
  ; [forum_bbcode.adb:31:30]
  ; CALL Append
  ; apply Append (procedure)
  %t178 = load ptr, ptr %symbol__component_s12135  ; renamed address
  %t177 = load i8, ptr %t178
  %t181 = zext i8 %t177 to i32
  %t182 = icmp sge i32 %t181, 0
  %t183 = icmp sle i32 %t181, 255
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L51, label %L50, !prof !1
L50:
  %t185 = ptrtoint ptr @__exc.constraint_error to i64
  %t186 = inttoptr i64 %t185 to ptr
  store ptr %t186, ptr @__current_exception  ; bound check
  %t187 = load ptr, ptr @__pending_detail
  store ptr %t187, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L51:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12134, i8 %t177)
          to label %L52 unwind label %L6
L52:
  br label %L17
  ; -- END CASE (L17)
L17:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L15
L15:
  %t189 = icmp eq i64 %t45, %Symbol.last
  br i1 %t189, label %L16, label %L53  ; -> loop.exit / loop.inc
L53:
  %t190 = add nsw i64 %t45, 1
  store i64 %t190, ptr %t27
  br label %L14
L16:
  ; [forum_bbcode.adb:34:7]
  ; RETURN from Escaped
  ; apply To_Str (function)
  %t192 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12134)
          to label %L54 unwind label %L6
L54:
  %a.data.193 = extractvalue {ptr, ptr} %t192, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %t192, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = mul i64 %t204, 1
  %a.block.bytes.206 = add i64 %t205, 8  ; bounds and elements together
  %a.bounds.207 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.206)
          to label %L55 unwind label %L6
L55:
  %a.data.208 = getelementptr i8, ptr %a.bounds.207, i64 8
  %a.bounds.209 = extractvalue {ptr, ptr} %t192, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.207, ptr %a.bounds.209, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.208, ptr %a.data.193, i64 %t205, i1 false)
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %a.data.208, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr %a.bounds.207, 1
  %t212 = call ptr @__ada_master_current()
  store ptr %t212, ptr %t213
  br label %L56
L58:
  %t214 = load ptr, ptr %t213
  call void @__ada_master_unwind(ptr %t214)
  br label %L57
L56:
  br label %L60
L60:
  %t215 = load i32, ptr %t5
  switch i32 %t215, label %L61 [ i32 1, label %L62 ]
L62:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12134)
          to label %L63 unwind label %L59
L63:
  br label %L60
L59:
  %t218 = landingpad { ptr, i32 }
          cleanup
  br label %L58
L57:
  store i8 1, ptr @__finalize_failed
  br label %L60
L61:
  %t219 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L64, label %L65, !prof !0
L64:
  %t221 = ptrtoint ptr @__exc.program_error to i64
  %t222 = inttoptr i64 %t221 to ptr
  store ptr %t222, ptr @__current_exception  ; a Finalize propagated an exception
  %t223 = load ptr, ptr @__pending_detail
  store ptr %t223, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L65:
  ret {ptr, ptr} %fat.211
L6:
  %t224 = landingpad { ptr, i32 }
          cleanup
  br label %L5
L4:
  %t225 = call i64 @__ada_current_exception()
  %t226 = load ptr, ptr @__reported_detail
  %t227 = call ptr @__ada_master_current()
  store ptr %t227, ptr %t228
  br label %L67
L69:
  %t229 = load ptr, ptr %t228
  call void @__ada_master_unwind(ptr %t229)
  br label %L68
L67:
  br label %L71
L71:
  %t230 = load i32, ptr %t5
  switch i32 %t230, label %L72 [ i32 1, label %L73 ]
L73:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12134)
          to label %L74 unwind label %L70
L74:
  br label %L71
L70:
  %t233 = landingpad { ptr, i32 }
          cleanup
  br label %L69
L68:
  store i8 1, ptr @__finalize_failed
  br label %L71
L72:
  %t234 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t235 = icmp ne i8 %t234, 0
  br i1 %t235, label %L75, label %L76, !prof !0
L75:
  br label %L77
L77:
  %t236 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t236)  ; a Finalize propagated an exception
  unreachable
L76:
  store ptr %t226, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t225)  ; propagates after finalization
  unreachable
L66:
  %t237 = call ptr @__ada_master_current()
  store ptr %t237, ptr %t238
  br label %L78
L80:
  %t239 = load ptr, ptr %t238
  call void @__ada_master_unwind(ptr %t239)
  br label %L79
L78:
  br label %L82
L82:
  %t240 = load i32, ptr %t5
  switch i32 %t240, label %L83 [ i32 1, label %L84 ]
L84:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12134)
          to label %L85 unwind label %L81
L85:
  br label %L82
L81:
  %t243 = landingpad { ptr, i32 }
          cleanup
  br label %L80
L79:
  store i8 1, ptr @__finalize_failed
  br label %L82
L83:
  %t244 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L86, label %L87, !prof !0
L86:
  br label %L77  ; a Finalize propagated an exception
L87:
  br label %L77  ; missing return
}


; ============================================================
; FUNCTION Is_Web_Address
  ; [forum_bbcode.adb:37:4]
; ============================================================
define i8 @forum_bbcode__is_web_address_s3862502820({ptr, ptr} %p0) {
entry:
  %address_s12138 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t26 = alloca i8
  %symbol__component_s12173 = alloca ptr  ; the component this iteration names
  %t27 = alloca i64  ; which component the iteration is at
  %ss.mark.71 = alloca { ptr, i64, i64 }
  %lower_s12141 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t145 = alloca i1  ; whether the elements agree
  %a.bounds.slot.185 = alloca [2 x i32]  ; bounds for 1 dims
  %t221 = alloca i1  ; whether the elements agree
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
  store {ptr, ptr} %p0, ptr %address_s12138
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_bbcode.adb:39:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %address_s12138
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t20 = add i32 0, 8
  %t22 = sext i32 %t20 to i64
  %t21 = icmp sle i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check93
Lorelse_check93:
  br i1 %t24, label %Lorelse_done92, label %Lorelse_right91
Lorelse_right91:
  ; [forum_bbcode.adb:39:39]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t26
  ; [forum_bbcode.adb:39:39]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t28 = load {ptr, ptr}, ptr %address_s12138
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %Symbol.last = sub i64 %t40, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t40, 0
  br i1 %Symbol.none, label %L99, label %L96, !prof !5  ; -> loop.exit / loop.init
L96:
  store i64 0, ptr %t27
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L97
L97:
  %t45 = load i64, ptr %t27
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t45  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12173  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t48 = load ptr, ptr %symbol__component_s12173  ; renamed address
  %t47 = load i8, ptr %t48
  %t49 = add i8 0, 32
  %t50 = icmp ule i8 %t47, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Lorelse_check102
Lorelse_check102:
  br i1 %t52, label %Lorelse_done101, label %Lorelse_right100
Lorelse_right100:
  %t54 = load ptr, ptr %symbol__component_s12173  ; renamed address
  %t53 = load i8, ptr %t54
  %t55 = add i8 0, 34
  %t56 = icmp eq i8 %t53, %t55
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Lorelse_merge103
Lorelse_merge103:
  br label %Lorelse_done101
Lorelse_done101:
  %t59 = phi i1 [ true, %Lorelse_check102 ], [ %t58, %Lorelse_merge103 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L105, label %L104  ; the predicate decides / the domain goes on
L105:
  br label %L95
L104:
  br label %L98
L98:
  %t62 = icmp eq i64 %t45, %Symbol.last
  br i1 %t62, label %L99, label %L106  ; -> loop.exit / loop.inc
L106:
  %t63 = add nsw i64 %t45, 1
  store i64 %t63, ptr %t27
  br label %L97
L99:
  br label %L94
  ; -- the predicate decided the value before the domain ran out
L95:
  store i8 1, ptr %t26
  br label %L94
L94:
  %t64 = load i8, ptr %t26
  %t65 = icmp ne i8 %t64, 0
  br label %Lorelse_merge107
Lorelse_merge107:
  br label %Lorelse_done92
Lorelse_done92:
  %t66 = phi i1 [ true, %Lorelse_check93 ], [ %t65, %Lorelse_merge107 ]
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br i1 %t68, label %L108, label %L109  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L108:
  ; [forum_bbcode.adb:40:10]
  ; RETURN from Is_Web_Address
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L109:
  br label %L90
  ; -- END IF
L90:
  ; [forum_bbcode.adb:42:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.72 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.72, ptr %ss.mark.71
  ; [forum_bbcode.adb:43:10]
  ; CONST Lower : {ptr, ptr}
  ; apply To_Lower (function)
  ; apply Address (symbol)
  %t73 = load {ptr, ptr}, ptr %address_s12138
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t81 = load {ptr, ptr}, ptr %address_s12138
  %a.bounds.82 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %t86 = load {ptr, ptr}, ptr %address_s12138
  %a.bounds.87 = extractvalue {ptr, ptr} %t86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %t90 = add i32 0, 7
  %t92 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.89, i32 %t90)
  %t93 = extractvalue {i32, i1} %t92, 0
  %t94 = extractvalue {i32, i1} %t92, 1
  br i1 %t94, label %L110, label %L111, !prof !0
L110:
  br label %L112
L112:
  %t95 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t95)  ; arithmetic overflow
  unreachable
L111:
  %t96 = icmp slt i32 %a1.first.84, %a1.first.77
  %t97 = icmp sgt i32 %a1.first.84, %a1.last.79
  %t98 = or i1 %t96, %t97
  %t99 = icmp slt i32 %t93, %a1.first.77
  %t100 = or i1 %t98, %t99
  %t101 = icmp sgt i32 %t93, %a1.last.79
  %t102 = or i1 %t100, %t101
  %t103 = icmp sle i32 %a1.first.84, %t93
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L113, label %L114, !prof !0
L113:
  br label %L112  ; slice bound outside array
L114:
  %t105 = sub i32 %a1.first.84, %a1.first.77
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.74, i32 %t105  ; &A (slice'FIRST)
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.84, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t93, ptr %a1.last.addr.109
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t112 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %fat)
  store {ptr, ptr} %t112, ptr %lower_s12141  ; the object IS the result
  ; [forum_bbcode.adb:45:10]
  ; RETURN from Is_Web_Address
  %t113 = load {ptr, ptr}, ptr %lower_s12141
  %t114 = getelementptr [8 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd9, 1
  %a.bounds.117 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = sext i32 %a1.first.119 to i64
  %t123 = sext i32 %a1.last.121 to i64
  %t124 = sub i64 %t123, %t122
  %t125 = add i64 %t124, 1
  %t126 = icmp sgt i64 %t122, %t123
  %t127 = select i1 %t126, i64 0, i64 %t125
  %a.bounds.128 = extractvalue {ptr, ptr} %fat.116, 1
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
  %t139 = icmp eq i64 %t127, %t138
  %a.data.140 = extractvalue {ptr, ptr} %t113, 0
  %a.data.141 = extractvalue {ptr, ptr} %fat.116, 0
  %t142 = icmp eq i64 %t127, 0
  %t143 = icmp eq i64 %t138, 0
  %t144 = and i1 %t142, %t143
  store i1 %t139, ptr %t145
  br i1 %t139, label %L115, label %L116
L115:
  %t146 = call i32 @memcmp (ptr %a.data.140, ptr %a.data.141, i64 %t127)
  %t147 = icmp eq i32 %t146, 0
  store i1 %t147, ptr %t145
  br label %L116
L116:
  %t148 = load i1, ptr %t145
  %t149 = or i1 %t144, %t148
  %t150 = zext i1 %t149 to i8
  %t151 = icmp ne i8 %t150, 0
  br label %Lorelse_check119
Lorelse_check119:
  br i1 %t151, label %Lorelse_done118, label %Lorelse_right117
Lorelse_right117:
  ; apply Lower (symbol)
  %t152 = load {ptr, ptr}, ptr %lower_s12141
  %a.data.153 = extractvalue {ptr, ptr} %t152, 0
  %a.bounds.154 = extractvalue {ptr, ptr} %t152, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %t160 = load {ptr, ptr}, ptr %lower_s12141
  %a.bounds.161 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %t165 = load {ptr, ptr}, ptr %lower_s12141
  %a.bounds.166 = extractvalue {ptr, ptr} %t165, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %t169 = add i32 0, 6
  %t171 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.168, i32 %t169)
  %t172 = extractvalue {i32, i1} %t171, 0
  %t173 = extractvalue {i32, i1} %t171, 1
  br i1 %t173, label %L120, label %L121, !prof !0
L120:
  br label %L112  ; arithmetic overflow
L121:
  %t174 = icmp slt i32 %a1.first.163, %a1.first.156
  %t175 = icmp sgt i32 %a1.first.163, %a1.last.158
  %t176 = or i1 %t174, %t175
  %t177 = icmp slt i32 %t172, %a1.first.156
  %t178 = or i1 %t176, %t177
  %t179 = icmp sgt i32 %t172, %a1.last.158
  %t180 = or i1 %t178, %t179
  %t181 = icmp sle i32 %a1.first.163, %t172
  %t182 = and i1 %t180, %t181
  br i1 %t182, label %L122, label %L123, !prof !0
L122:
  br label %L112  ; slice bound outside array
L123:
  %t183 = sub i32 %a1.first.163, %a1.first.156
  %slice.data.184 = getelementptr inbounds [1 x i8], ptr %a.data.153, i32 %t183  ; &A (slice'FIRST)
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.slot.185, i32 0
  store i32 %a1.first.163, ptr %a1.first.addr.186
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.slot.185, i32 1
  store i32 %t172, ptr %a1.last.addr.187
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %slice.data.184, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr %a.bounds.slot.185, 1
  %t190 = getelementptr [7 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd10, 1
  %a.bounds.193 = extractvalue {ptr, ptr} %fat.189, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t198 = sext i32 %a1.first.195 to i64
  %t199 = sext i32 %a1.last.197 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %a.bounds.204 = extractvalue {ptr, ptr} %fat.192, 1
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.204, i32 0
  %a1.first.206 = load i32, ptr %a1.first.addr.205
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.204, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %t209 = sext i32 %a1.first.206 to i64
  %t210 = sext i32 %a1.last.208 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = icmp eq i64 %t203, %t214
  %a.data.216 = extractvalue {ptr, ptr} %fat.189, 0
  %a.data.217 = extractvalue {ptr, ptr} %fat.192, 0
  %t218 = icmp eq i64 %t203, 0
  %t219 = icmp eq i64 %t214, 0
  %t220 = and i1 %t218, %t219
  store i1 %t215, ptr %t221
  br i1 %t215, label %L124, label %L125
L124:
  %t222 = call i32 @memcmp (ptr %a.data.216, ptr %a.data.217, i64 %t203)
  %t223 = icmp eq i32 %t222, 0
  store i1 %t223, ptr %t221
  br label %L125
L125:
  %t224 = load i1, ptr %t221
  %t225 = or i1 %t220, %t224
  %t226 = zext i1 %t225 to i8
  %t227 = icmp ne i8 %t226, 0
  br label %Lorelse_merge126
Lorelse_merge126:
  br label %Lorelse_done118
Lorelse_done118:
  %t228 = phi i1 [ true, %Lorelse_check119 ], [ %t227, %Lorelse_merge126 ]
  %t229 = zext i1 %t228 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.230 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.230)  ; leaving every secondary stack master
  ret i8 %t229
}


; ============================================================
; FUNCTION Without_Quotes
  ; [forum_bbcode.adb:49:4]
; ============================================================
define {ptr, ptr} @forum_bbcode__without_quotes_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %value_s12143 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %value_s12143
  ; [forum_bbcode.adb:50:7]
  ; RETURN from Without_Quotes
  ; [forum_bbcode.adb:50:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load {ptr, ptr}, ptr %value_s12143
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
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sge i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check132
Landthen_check132:
  br i1 %t22, label %Landthen_right130, label %Landthen_done131
Landthen_right130:
  ; apply Value (symbol)
  %t23 = load {ptr, ptr}, ptr %value_s12143
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %value_s12143
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a.last = sext i32 %a1.first.34 to i64
  %t36 = sext i32 %a1.first.27 to i64
  %t37 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L133, label %L134, !prof !0
L133:
  br label %L135
L135:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L134:
  %t45 = sext i32 %a1.first.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 34
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge136
Landthen_merge136:
  br label %Landthen_done131
Landthen_done131:
  %t54 = phi i1 [ false, %Landthen_check132 ], [ %t53, %Landthen_merge136 ]
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_check139
Landthen_check139:
  br i1 %t56, label %Landthen_right137, label %Landthen_done138
Landthen_right137:
  ; apply Value (symbol)
  %t57 = load {ptr, ptr}, ptr %value_s12143
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t65 = load {ptr, ptr}, ptr %value_s12143
  %a.bounds.66 = extractvalue {ptr, ptr} %t65, 1
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.68 = load i32, ptr %a1.last.addr.67
  %a.last.69 = sext i32 %a1.last.68 to i64
  %t70 = sext i32 %a1.first.61 to i64
  %t71 = sext i32 %a1.last.63 to i64
  %index.offset.72 = sub i64 %a.last.69, %t70  ; index - first
  %t73 = sub i64 %t71, %t70
  %t74 = add i64 %t73, 1
  %t75 = icmp slt i64 %t74, 1
  %index.room.76 = select i1 %t75, i64 0, i64 %t74  ; the elements
  %index.outside.77 = icmp uge i64 %index.offset.72, %index.room.76
  br i1 %index.outside.77, label %L140, label %L141, !prof !0
L140:
  br label %L135  ; index check failed
L141:
  %t78 = sext i32 %a1.last.68 to i64
  %t79 = sext i32 %a1.first.61 to i64
  %elt.offset.80 = sub nsw i64 %t78, %t79  ; index - A'FIRST
  %a.elt.addr.81 = getelementptr inbounds i8, ptr %a.data.58, i64 %elt.offset.80  ; &A (I)
  %a.elt.82 = load i8, ptr %a.elt.addr.81  ; A (I)
  %t83 = add i8 0, 34
  %t84 = icmp eq i8 %a.elt.82, %t83
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge142
Landthen_merge142:
  br label %Landthen_done138
Landthen_done138:
  %t87 = phi i1 [ false, %Landthen_check139 ], [ %t86, %Landthen_merge142 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L143, label %L144  ; IF expression condition
L143:
  ; apply Value (symbol)
  %t90 = load {ptr, ptr}, ptr %value_s12143
  %a.data.91 = extractvalue {ptr, ptr} %t90, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t98 = load {ptr, ptr}, ptr %value_s12143
  %a.bounds.99 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %t102 = add i32 0, 1
  %t104 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.101, i32 %t102)
  %t105 = extractvalue {i32, i1} %t104, 0
  %t106 = extractvalue {i32, i1} %t104, 1
  br i1 %t106, label %L145, label %L146, !prof !0
L145:
  br label %L135  ; arithmetic overflow
L146:
  %t108 = load {ptr, ptr}, ptr %value_s12143
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = add i32 0, 1
  %t114 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.111, i32 %t112)
  %t115 = extractvalue {i32, i1} %t114, 0
  %t116 = extractvalue {i32, i1} %t114, 1
  br i1 %t116, label %L147, label %L148, !prof !0
L147:
  br label %L135  ; arithmetic overflow
L148:
  %t117 = icmp slt i32 %t105, %a1.first.94
  %t118 = icmp sgt i32 %t105, %a1.last.96
  %t119 = or i1 %t117, %t118
  %t120 = icmp slt i32 %t115, %a1.first.94
  %t121 = or i1 %t119, %t120
  %t122 = icmp sgt i32 %t115, %a1.last.96
  %t123 = or i1 %t121, %t122
  %t124 = icmp sle i32 %t105, %t115
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L149, label %L150, !prof !0
L149:
  br label %L135  ; slice bound outside array
L150:
  %t126 = sub i32 %t105, %a1.first.94
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.91, i32 %t126  ; &A (slice'FIRST)
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t105, ptr %a1.first.addr.129
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t115, ptr %a1.last.addr.130
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L151
L151:
  br label %L129
L144:
  %t133 = load {ptr, ptr}, ptr %value_s12143
  br label %L152
L152:
  br label %L129
L129:
  %t134 = phi {ptr, ptr} [ %fat, %L151 ], [ %t133, %L152 ]
  %a.data.135 = extractvalue {ptr, ptr} %t134, 0
  %a.bounds.136 = extractvalue {ptr, ptr} %t134, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %t141 = sext i32 %a1.first.138 to i64
  %t142 = sext i32 %a1.last.140 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = mul i64 %t146, 1
  %a.block.bytes = add i64 %t147, 8  ; bounds and elements together
  %a.bounds.149 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.150 = getelementptr i8, ptr %a.bounds.149, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.149, ptr %a.bounds.136, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.150, ptr %a.data.135, i64 %t147, i1 false)
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %a.data.150, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr %a.bounds.149, 1
  ret {ptr, ptr} %fat.152
}


; ============================================================
; FUNCTION To_Html
  ; [forum_bbcode.adb:53:4]
; ============================================================
define {ptr, ptr} @forum_bbcode__to_html_s2479921647({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 88, align 16
  %text_s12144 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %source_s12145 = getelementptr i8, ptr %__frame_base, i64 0  ; Source in the activation record
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12146 = getelementptr i8, ptr %__frame_base, i64 16  ; Result in the activation record
  %open_s12147 = getelementptr i8, ptr %__frame_base, i64 40  ; Open in the activation record
  %depth_s12148 = getelementptr i8, ptr %__frame_base, i64 72  ; Depth in the activation record
  %position_s12149 = getelementptr i8, ptr %__frame_base, i64 76  ; Position in the activation record
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.88 = alloca { ptr, i64, i64 }
  %ss.mark.90 = alloca { ptr, i64, i64 }
  %last_s12169 = alloca i32
  %a.bounds.slot.168 = alloca [2 x i32]  ; bounds for 1 dims
  %before_s12170 = alloca i32
  %a.bounds.slot.280 = alloca [2 x i32]  ; bounds for 1 dims
  %level_s12171 = alloca i32  ; loop parameter
  %t374 = alloca ptr
  %t389 = alloca ptr
  %t399 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L154, label %L153, !prof !1  ; stack extent probe
L153:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L154
L154:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %text_s12144
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L155
L157:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L156
L155:
  ; [forum_bbcode.adb:54:7]
  ; CONST Source : {ptr, ptr}
  ; apply Str (type conversion)
  %t9 = load {ptr, ptr}, ptr %text_s12144
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp sle i32 %a1.first, %a1.last
  %t18 = icmp slt i32 %a1.first, 1
  %t19 = icmp sgt i32 %a1.first, 2147483647
  %t20 = or i1 %t18, %t19  ; low bound outside index subtype
  %t21 = icmp slt i32 %a1.last, 1
  %t22 = icmp sgt i32 %a1.last, 2147483647
  %t23 = or i1 %t21, %t22  ; high bound outside index subtype
  %t24 = or i1 %t20, %t23
  %t25 = and i1 %t17, %t24  ; non-null dim bound outside index subtype
  br i1 %t25, label %L159, label %L160, !prof !0
L159:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  %t27 = inttoptr i64 %t26 to ptr
  store ptr %t27, ptr @__current_exception  ; array bound outside target index subtype
  %t28 = load ptr, ptr @__pending_detail
  store ptr %t28, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L160:
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %stack.now.41 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.42 = ptrtoint ptr %stack.now.41 to i64
  %frame.reaches = sub i64 %stack.now.addr.42, %t40  ; where this frame reaches
  %stack.floor.44 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.45 = icmp ugt i64 %frame.reaches, %stack.floor.44
  br i1 %stack.fits.45, label %L162, label %L161, !prof !1  ; stack extent probe
L161:
  invoke void @__ada_stack_check(i64 %t40)  ; storage exhaustion check
          to label %L163 unwind label %L158
L163:
  br label %L162
L162:
  %t46 = alloca i8, i64 %t40, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t46)
  call void @llvm.memcpy.p0.p0.i64(ptr %t46, ptr %a.data, i64 %t40, i1 false)
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.32, ptr %a1.first.addr.48
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.34, ptr %a1.last.addr.49
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %source_s12145
  ; [forum_bbcode.adb:55:7]
  ; VAR Result : ptr
  %t52 = getelementptr i8, ptr %result_s12146, i64 0
  call void @llvm.memset.p0.i64(ptr %t52, i8 0, i64 24, i1 false)  ; defaults
  %t53 = getelementptr i8, ptr %result_s12146, i64 0
  %t54 = inttoptr i64 0 to ptr
  %t55 = getelementptr i8, ptr %t53, i64 4  ; Data default
  %t57 = icmp eq ptr %t54, null
  br i1 %t57, label %L165, label %L164
L164:
  %t58 = load {ptr, ptr}, ptr %t54
  br label %L166
L165:
  br label %L166
L166:
  %t56 = phi {ptr, ptr} [ %t58, %L164 ], [ zeroinitializer, %L165 ]
  store {ptr, ptr} %t56, ptr %t55
  %t59 = add i32 0, 0
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L168, label %L167, !prof !1
L167:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  %t66 = inttoptr i64 %t65 to ptr
  store ptr %t66, ptr @__current_exception  ; bound check
  %t67 = load ptr, ptr @__pending_detail
  store ptr %t67, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L168:
  %t68 = getelementptr i8, ptr %t53, i64 20  ; Last default
  store i32 %t59, ptr %t68
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12146)
          to label %L169 unwind label %L158
L169:
  store i32 1, ptr %t5
  ; [forum_bbcode.adb:56:7]
  ; VAR Open : ptr
  ; [forum_bbcode.adb:57:7]
  ; VAR Depth : i32
  %t70 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t70, ptr %depth_s12148
  ; [forum_bbcode.adb:58:7]
  ; VAR Position : i32
  %t72 = load {ptr, ptr}, ptr %source_s12145
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  store i32 %a1.first.75, ptr %position_s12149
  store i1 true, ptr @find_s12150.elab  ; Find body elaborated
  store i1 true, ptr @push_s12154.elab  ; Push body elaborated
  store i1 true, ptr @close_s12157.elab  ; Close body elaborated
  store i1 true, ptr @took_tag_s12161.elab  ; Took_Tag body elaborated
  ; [forum_bbcode.adb:138:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L170
  ; -- loop header (L170)
L170:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; -- WHILE condition
  %t79 = load i32, ptr %position_s12149
  %t81 = load {ptr, ptr}, ptr %source_s12145
  %a.bounds.82 = extractvalue {ptr, ptr} %t81, 1
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = icmp sle i32 %t79, %a1.last.84
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L171, label %L172  ; WHILE cond -> body/exit
  ; -- loop body (L171)
L171:
  %ss.mark.entry.89 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.89, ptr %ss.mark.88
  ; [forum_bbcode.adb:139:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.91 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.91, ptr %ss.mark.90
  ; [forum_bbcode.adb:140:13]
  ; CONST Last : i32
  ; [forum_bbcode.adb:141:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Source (symbol)
  %t92 = load {ptr, ptr}, ptr %source_s12145
  %a.data.93 = extractvalue {ptr, ptr} %t92, 0
  %a.bounds.94 = extractvalue {ptr, ptr} %t92, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = load i32, ptr %position_s12149
  %a.last = sext i32 %t99 to i64
  %t101 = sext i32 %a1.first.96 to i64
  %t102 = sext i32 %a1.last.98 to i64
  %index.offset = sub i64 %a.last, %t101  ; index - first
  %t104 = sub i64 %t102, %t101
  %t105 = add i64 %t104, 1
  %t106 = icmp slt i64 %t105, 1
  %index.room = select i1 %t106, i64 0, i64 %t105  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L174, label %L175, !prof !0
L174:
  %t109 = ptrtoint ptr @__exc.constraint_error to i64
  %t110 = inttoptr i64 %t109 to ptr
  store ptr %t110, ptr @__current_exception  ; index check failed
  %t111 = load ptr, ptr @__pending_detail
  store ptr %t111, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L175:
  %t112 = sext i32 %t99 to i64
  %t113 = sext i32 %a1.first.96 to i64
  %elt.offset = sub nsw i64 %t112, %t113  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.93, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t117 = add i8 0, 91
  %t118 = icmp ne i8 %a.elt, %t117
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L176, label %L177  ; IF expression condition
L176:
  %t121 = add i32 0, 0
  br label %L178
L178:
  br label %L173
L177:
  ; apply Index (function)
  ; apply Source (symbol)
  %t122 = load {ptr, ptr}, ptr %source_s12145
  %a.data.123 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.124 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.124, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t129 = load i32, ptr %position_s12149
  %t130 = add i32 0, 1
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t129, i32 %t130)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L179, label %L180, !prof !0
L179:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; arithmetic overflow
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L180:
  %t140 = load {ptr, ptr}, ptr %source_s12145
  %a.bounds.141 = extractvalue {ptr, ptr} %t140, 1
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = load i32, ptr %position_s12149
  %t147 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t144, i32 2048)
  %t148 = extractvalue {i32, i1} %t147, 0
  %t149 = extractvalue {i32, i1} %t147, 1
  br i1 %t149, label %L181, label %L182, !prof !0
L181:
  %t150 = ptrtoint ptr @__exc.constraint_error to i64
  %t151 = inttoptr i64 %t150 to ptr
  store ptr %t151, ptr @__current_exception  ; arithmetic overflow
  %t152 = load ptr, ptr @__pending_detail
  store ptr %t152, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L182:
  %t153 = icmp slt i32 %a1.last.143, %t148
  %t138 = select i1 %t153, i32 %a1.last.143, i32 %t148  ; 'MIN
  %t154 = icmp slt i32 %t133, %a1.first.126
  %t155 = icmp sgt i32 %t133, %a1.last.128
  %t156 = or i1 %t154, %t155
  %t157 = icmp slt i32 %t138, %a1.first.126
  %t158 = or i1 %t156, %t157
  %t159 = icmp sgt i32 %t138, %a1.last.128
  %t160 = or i1 %t158, %t159
  %t161 = icmp sle i32 %t133, %t138
  %t162 = and i1 %t160, %t161
  br i1 %t162, label %L183, label %L184, !prof !0
L183:
  %t163 = ptrtoint ptr @__exc.constraint_error to i64
  %t164 = inttoptr i64 %t163 to ptr
  store ptr %t164, ptr @__current_exception  ; slice bound outside array
  %t165 = load ptr, ptr @__pending_detail
  store ptr %t165, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L184:
  %t166 = sub i32 %t133, %a1.first.126
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.123, i32 %t166  ; &A (slice'FIRST)
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.slot.168, i32 0
  store i32 %t133, ptr %a1.first.addr.169
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.slot.168, i32 1
  store i32 %t138, ptr %a1.last.addr.170
  %fat.data.171 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.172 = insertvalue {ptr, ptr} %fat.data.171, ptr %a.bounds.slot.168, 1
  %t173 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %t173, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr @.bnd11, 1
  %t177 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %fat.172, {ptr, ptr} %fat.175, i8 0)
          to label %L185 unwind label %L158
L185:
  br label %L186
L186:
  br label %L173
L173:
  %t178 = phi i32 [ %t121, %L178 ], [ %t177, %L186 ]
  store i32 %t178, ptr %last_s12169
  ; [forum_bbcode.adb:145:13]
  ; IF statement
  ; -- evaluate condition
  %t179 = load i32, ptr %last_s12169, !range !8
  %t180 = load i32, ptr %position_s12149
  %t181 = add i32 0, 1
  %t183 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t180, i32 %t181)
  %t184 = extractvalue {i32, i1} %t183, 0
  %t185 = extractvalue {i32, i1} %t183, 1
  br i1 %t185, label %L188, label %L189, !prof !0
L188:
  %t186 = ptrtoint ptr @__exc.constraint_error to i64
  %t187 = inttoptr i64 %t186 to ptr
  store ptr %t187, ptr @__current_exception  ; arithmetic overflow
  %t188 = load ptr, ptr @__pending_detail
  store ptr %t188, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L189:
  %t189 = icmp sgt i32 %t179, %t184
  %t190 = zext i1 %t189 to i8
  %t191 = icmp ne i8 %t190, 0
  br i1 %t191, label %L190, label %L191  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L190:
  ; [forum_bbcode.adb:146:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [forum_bbcode.adb:147:19]
  ; CONST Before : i32
  %t192 = load i32, ptr %position_s12149
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t192, ptr %before_s12170
  ; [forum_bbcode.adb:149:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Took_Tag (function)
  %t193 = load i32, ptr %last_s12169, !range !8
  %t196 = icmp sge i32 %t193, 1
  %t197 = icmp sle i32 %t193, 2147483647
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L194, label %L193, !prof !1
L193:
  %t199 = ptrtoint ptr @__exc.constraint_error to i64
  %t200 = inttoptr i64 %t199 to ptr
  store ptr %t200, ptr @__current_exception  ; bound check
  %t201 = load ptr, ptr @__pending_detail
  store ptr %t201, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L194:
  %t202 = invoke i8 @took_tag_s12161(ptr %__frame_base, i32 %t193)
          to label %L195 unwind label %L158
L195:
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L196, label %L197  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L196:
  ; [forum_bbcode.adb:150:22]
  ; IF statement
  ; -- evaluate condition
  %t204 = load i32, ptr %position_s12149
  %t205 = load i32, ptr %before_s12170, !range !8
  %t206 = icmp eq i32 %t204, %t205
  %t207 = zext i1 %t206 to i8
  %t208 = icmp ne i8 %t207, 0
  br i1 %t208, label %L199, label %L200  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L199:
  ; [forum_bbcode.adb:151:25]
  ; ASSIGN Position :=
  %t209 = load i32, ptr %last_s12169, !range !8
  %t210 = add i32 0, 1
  %t212 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t209, i32 %t210)
  %t213 = extractvalue {i32, i1} %t212, 0
  %t214 = extractvalue {i32, i1} %t212, 1
  br i1 %t214, label %L201, label %L202, !prof !0
L201:
  %t215 = ptrtoint ptr @__exc.constraint_error to i64
  %t216 = inttoptr i64 %t215 to ptr
  store ptr %t216, ptr @__current_exception  ; arithmetic overflow
  %t217 = load ptr, ptr @__pending_detail
  store ptr %t217, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L202:
  %t221 = icmp sge i32 %t213, 0
  %t222 = icmp sle i32 %t213, 2147483647
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L204, label %L203, !prof !1
L203:
  %t224 = ptrtoint ptr @__exc.constraint_error to i64
  %t225 = inttoptr i64 %t224 to ptr
  store ptr %t225, ptr @__current_exception  ; bound check
  %t226 = load ptr, ptr @__pending_detail
  store ptr %t226, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L204:
  store i32 %t213, ptr %position_s12149  ; assignment
  br label %L198
L200:
  br label %L198
  ; -- END IF
L198:
  br label %L192
L197:
  ; -- ELSE branch
  ; [forum_bbcode.adb:154:22]
  ; CALL Append
  ; apply Append (procedure)
  %t228 = add i8 0, 91
  %t231 = zext i8 %t228 to i32
  %t232 = icmp sge i32 %t231, 0
  %t233 = icmp sle i32 %t231, 255
  %t234 = and i1 %t232, %t233
  br i1 %t234, label %L206, label %L205, !prof !1
L205:
  %t235 = ptrtoint ptr @__exc.constraint_error to i64
  %t236 = inttoptr i64 %t235 to ptr
  store ptr %t236, ptr @__current_exception  ; bound check
  %t237 = load ptr, ptr @__pending_detail
  store ptr %t237, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L206:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12146, i8 %t228)
          to label %L207 unwind label %L158
L207:
  ; [forum_bbcode.adb:155:22]
  ; ASSIGN Position :=
  %t238 = load i32, ptr %position_s12149
  %t239 = add i32 0, 1
  %t241 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t238, i32 %t239)
  %t242 = extractvalue {i32, i1} %t241, 0
  %t243 = extractvalue {i32, i1} %t241, 1
  br i1 %t243, label %L208, label %L209, !prof !0
L208:
  %t244 = ptrtoint ptr @__exc.constraint_error to i64
  %t245 = inttoptr i64 %t244 to ptr
  store ptr %t245, ptr @__current_exception  ; arithmetic overflow
  %t246 = load ptr, ptr @__pending_detail
  store ptr %t246, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L209:
  %t250 = icmp sge i32 %t242, 0
  %t251 = icmp sle i32 %t242, 2147483647
  %t252 = and i1 %t250, %t251
  br i1 %t252, label %L211, label %L210, !prof !1
L210:
  %t253 = ptrtoint ptr @__exc.constraint_error to i64
  %t254 = inttoptr i64 %t253 to ptr
  store ptr %t254, ptr @__current_exception  ; bound check
  %t255 = load ptr, ptr @__pending_detail
  store ptr %t255, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L211:
  store i32 %t242, ptr %position_s12149  ; assignment
  br label %L192
  ; -- END IF
L192:
  br label %L187
L191:
  ; -- ELSE branch
  ; [forum_bbcode.adb:159:16]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Escaped (function)
  ; apply Source (symbol)
  %t257 = load {ptr, ptr}, ptr %source_s12145
  %a.data.258 = extractvalue {ptr, ptr} %t257, 0
  %a.bounds.259 = extractvalue {ptr, ptr} %t257, 1
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.259, i32 0
  %a1.first.261 = load i32, ptr %a1.first.addr.260
  %a1.last.addr.262 = getelementptr inbounds i32, ptr %a.bounds.259, i32 1
  %a1.last.263 = load i32, ptr %a1.last.addr.262
  %t264 = load i32, ptr %position_s12149
  %t265 = load i32, ptr %position_s12149
  %t266 = icmp slt i32 %t264, %a1.first.261
  %t267 = icmp sgt i32 %t264, %a1.last.263
  %t268 = or i1 %t266, %t267
  %t269 = icmp slt i32 %t265, %a1.first.261
  %t270 = or i1 %t268, %t269
  %t271 = icmp sgt i32 %t265, %a1.last.263
  %t272 = or i1 %t270, %t271
  %t273 = icmp sle i32 %t264, %t265
  %t274 = and i1 %t272, %t273
  br i1 %t274, label %L212, label %L213, !prof !0
L212:
  %t275 = ptrtoint ptr @__exc.constraint_error to i64
  %t276 = inttoptr i64 %t275 to ptr
  store ptr %t276, ptr @__current_exception  ; slice bound outside array
  %t277 = load ptr, ptr @__pending_detail
  store ptr %t277, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L213:
  %t278 = sub i32 %t264, %a1.first.261
  %slice.data.279 = getelementptr inbounds [1 x i8], ptr %a.data.258, i32 %t278  ; &A (slice'FIRST)
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.slot.280, i32 0
  store i32 %t264, ptr %a1.first.addr.281
  %a1.last.addr.282 = getelementptr inbounds i32, ptr %a.bounds.slot.280, i32 1
  store i32 %t265, ptr %a1.last.addr.282
  %fat.data.283 = insertvalue {ptr, ptr} undef, ptr %slice.data.279, 0
  %fat.284 = insertvalue {ptr, ptr} %fat.data.283, ptr %a.bounds.slot.280, 1
  %t286 = invoke {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %fat.284, i8 1)
          to label %L214 unwind label %L158
L214:
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12146, {ptr, ptr} %t286)
          to label %L215 unwind label %L158
L215:
  ; [forum_bbcode.adb:160:16]
  ; ASSIGN Position :=
  %t287 = load i32, ptr %position_s12149
  %t288 = add i32 0, 1
  %t290 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t287, i32 %t288)
  %t291 = extractvalue {i32, i1} %t290, 0
  %t292 = extractvalue {i32, i1} %t290, 1
  br i1 %t292, label %L216, label %L217, !prof !0
L216:
  %t293 = ptrtoint ptr @__exc.constraint_error to i64
  %t294 = inttoptr i64 %t293 to ptr
  store ptr %t294, ptr @__current_exception  ; arithmetic overflow
  %t295 = load ptr, ptr @__pending_detail
  store ptr %t295, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L217:
  %t299 = icmp sge i32 %t291, 0
  %t300 = icmp sle i32 %t291, 2147483647
  %t301 = and i1 %t299, %t300
  br i1 %t301, label %L219, label %L218, !prof !1
L218:
  %t302 = ptrtoint ptr @__exc.constraint_error to i64
  %t303 = inttoptr i64 %t302 to ptr
  store ptr %t303, ptr @__current_exception  ; bound check
  %t304 = load ptr, ptr @__pending_detail
  store ptr %t304, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L219:
  store i32 %t291, ptr %position_s12149  ; assignment
  br label %L187
  ; -- END IF
L187:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.90
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.88
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  %ss.mark.held.307 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.307)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L170
  ; -- END LOOP (L172)
L172:
  %ss.mark.held.308 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.308)  ; secondary stack master left
  ; [forum_bbcode.adb:164:7]
  ; FOR Level IN REVERSE ... LOOP
  ; -- storage for loop parameter Level
  ; -- compute range bounds
  %t309 = add i32 0, 1
  %t310 = load i32, ptr %depth_s12148
  ; -- loop.entry: no iteration at all if the range is null
  %Level.range.null = icmp sgt i32 %t309, %t310
  br i1 %Level.range.null, label %L223, label %L220, !prof !5  ; -> loop.exit / loop.init
L220:
  store i32 %t310, ptr %level_s12171
  %iteration.mark.312 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L221
L221:
  %t313 = load i32, ptr %level_s12171
  ; [forum_bbcode.adb:165:10]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Closing_Html (symbol)
  ; apply Open (symbol)
  %t317 = load i32, ptr %level_s12171, !range !8
  %index.below.first = icmp slt i32 %t317, 1
  %index.above.last = icmp sgt i32 %t317, 32
  %t320 = or i1 %index.below.first, %index.above.last
  br i1 %t320, label %L224, label %L225, !prof !0
L224:
  %t321 = ptrtoint ptr @__exc.constraint_error to i64
  %t322 = inttoptr i64 %t321 to ptr
  store ptr %t322, ptr @__current_exception  ; index check failed
  %t323 = load ptr, ptr @__pending_detail
  store ptr %t323, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L225:
  %t324 = zext i32 %t317 to i64
  %elt.offset.325 = sub nsw i64 %t324, 1  ; index - A'FIRST
  %a.elt.addr.326 = getelementptr inbounds i8, ptr %open_s12147, i64 %elt.offset.325  ; &A (I)
  %a.elt.327 = load i8, ptr %a.elt.addr.326  ; A (I)
  %t328 = sext i8 %a.elt.327 to i32
  %t329 = zext i32 %t328 to i64
  %a.elt.addr.330 = getelementptr inbounds [24 x i8], ptr @forum_bbcode__closing_html, i64 %t329  ; &A (I) (composite component)
  invoke void @sparrow__strings__append_s2483277851(ptr %result_s12146, ptr %a.elt.addr.330)
          to label %L226 unwind label %L158
L226:
  br label %L222
L222:
  %Level.at.last = icmp eq i32 %t313, %t309
  br i1 %Level.at.last, label %L223, label %L227  ; -> loop.exit / loop.inc
L227:
  %t332 = sub nsw i32 %t313, 1
  store i32 %t332, ptr %level_s12171
  br label %L221
L223:
  ; [forum_bbcode.adb:167:7]
  ; RETURN from To_Html
  ; apply Str_UTF8 (type conversion)
  ; apply To_Str (function)
  %t334 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12146)
          to label %L228 unwind label %L158
L228:
  %a.bounds.335 = extractvalue {ptr, ptr} %t334, 1
  %a1.first.addr.336 = getelementptr inbounds i32, ptr %a.bounds.335, i32 0
  %a1.first.337 = load i32, ptr %a1.first.addr.336
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.335, i32 1
  %a1.last.339 = load i32, ptr %a1.last.addr.338
  %t342 = icmp sle i32 %a1.first.337, %a1.last.339
  %t343 = icmp slt i32 %a1.first.337, 1
  %t344 = icmp sgt i32 %a1.first.337, 2147483647
  %t345 = or i1 %t343, %t344  ; low bound outside index subtype
  %t346 = icmp slt i32 %a1.last.339, 1
  %t347 = icmp sgt i32 %a1.last.339, 2147483647
  %t348 = or i1 %t346, %t347  ; high bound outside index subtype
  %t349 = or i1 %t345, %t348
  %t350 = and i1 %t342, %t349  ; non-null dim bound outside index subtype
  br i1 %t350, label %L229, label %L230, !prof !0
L229:
  %t351 = ptrtoint ptr @__exc.constraint_error to i64
  %t352 = inttoptr i64 %t351 to ptr
  store ptr %t352, ptr @__current_exception  ; array bound outside target index subtype
  %t353 = load ptr, ptr @__pending_detail
  store ptr %t353, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L230:
  %a.data.354 = extractvalue {ptr, ptr} %t334, 0
  %a.bounds.355 = extractvalue {ptr, ptr} %t334, 1
  %a1.first.addr.356 = getelementptr inbounds i32, ptr %a.bounds.355, i32 0
  %a1.first.357 = load i32, ptr %a1.first.addr.356
  %a1.last.addr.358 = getelementptr inbounds i32, ptr %a.bounds.355, i32 1
  %a1.last.359 = load i32, ptr %a1.last.addr.358
  %t360 = sext i32 %a1.first.357 to i64
  %t361 = sext i32 %a1.last.359 to i64
  %t362 = sub i64 %t361, %t360
  %t363 = add i64 %t362, 1
  %t364 = icmp sgt i64 %t360, %t361
  %t365 = select i1 %t364, i64 0, i64 %t363
  %t366 = mul i64 %t365, 1
  %a.block.bytes = add i64 %t366, 8  ; bounds and elements together
  %a.bounds.368 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L231 unwind label %L158
L231:
  %a.data.369 = getelementptr i8, ptr %a.bounds.368, i64 8
  %a.bounds.370 = extractvalue {ptr, ptr} %t334, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.368, ptr %a.bounds.370, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.369, ptr %a.data.354, i64 %t366, i1 false)
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %a.data.369, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr %a.bounds.368, 1
  %t373 = call ptr @__ada_master_current()
  store ptr %t373, ptr %t374
  br label %L232
L234:
  %t375 = load ptr, ptr %t374
  call void @__ada_master_unwind(ptr %t375)
  br label %L233
L232:
  br label %L236
L236:
  %t376 = load i32, ptr %t5
  switch i32 %t376, label %L237 [ i32 1, label %L238 ]
L238:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12146)
          to label %L239 unwind label %L235
L239:
  br label %L236
L235:
  %t379 = landingpad { ptr, i32 }
          cleanup
  br label %L234
L233:
  store i8 1, ptr @__finalize_failed
  br label %L236
L237:
  %t380 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t381 = icmp ne i8 %t380, 0
  br i1 %t381, label %L240, label %L241, !prof !0
L240:
  %t382 = ptrtoint ptr @__exc.program_error to i64
  %t383 = inttoptr i64 %t382 to ptr
  store ptr %t383, ptr @__current_exception  ; a Finalize propagated an exception
  %t384 = load ptr, ptr @__pending_detail
  store ptr %t384, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L157
L241:
  ret {ptr, ptr} %fat.372
L158:
  %t385 = landingpad { ptr, i32 }
          cleanup
  br label %L157
L156:
  %t386 = call i64 @__ada_current_exception()
  %t387 = load ptr, ptr @__reported_detail
  %t388 = call ptr @__ada_master_current()
  store ptr %t388, ptr %t389
  br label %L243
L245:
  %t390 = load ptr, ptr %t389
  call void @__ada_master_unwind(ptr %t390)
  br label %L244
L243:
  br label %L247
L247:
  %t391 = load i32, ptr %t5
  switch i32 %t391, label %L248 [ i32 1, label %L249 ]
L249:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12146)
          to label %L250 unwind label %L246
L250:
  br label %L247
L246:
  %t394 = landingpad { ptr, i32 }
          cleanup
  br label %L245
L244:
  store i8 1, ptr @__finalize_failed
  br label %L247
L248:
  %t395 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t396 = icmp ne i8 %t395, 0
  br i1 %t396, label %L251, label %L252, !prof !0
L251:
  br label %L253
L253:
  %t397 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t397)  ; a Finalize propagated an exception
  unreachable
L252:
  store ptr %t387, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t386)  ; propagates after finalization
  unreachable
L242:
  %t398 = call ptr @__ada_master_current()
  store ptr %t398, ptr %t399
  br label %L254
L256:
  %t400 = load ptr, ptr %t399
  call void @__ada_master_unwind(ptr %t400)
  br label %L255
L254:
  br label %L258
L258:
  %t401 = load i32, ptr %t5
  switch i32 %t401, label %L259 [ i32 1, label %L260 ]
L260:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12146)
          to label %L261 unwind label %L257
L261:
  br label %L258
L257:
  %t404 = landingpad { ptr, i32 }
          cleanup
  br label %L256
L255:
  store i8 1, ptr @__finalize_failed
  br label %L258
L259:
  %t405 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t406 = icmp ne i8 %t405, 0
  br i1 %t406, label %L262, label %L263, !prof !0
L262:
  br label %L253  ; a Finalize propagated an exception
L263:
  br label %L253  ; missing return
}


; ============================================================
; FUNCTION Took_Tag (nested)
  ; [forum_bbcode.adb:88:7]
; ============================================================
define internal i8 @took_tag_s12161(ptr %__parent_frame, i32 %p0) {
entry:
  %last_s12162 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %inside_s12163 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.59 = alloca [2 x i32]  ; bounds for 1 dims
  %name_s12164 = alloca {ptr, ptr}
  %a.bounds.slot.139 = alloca [2 x i32]  ; bounds for 1 dims
  %equals_s12165 = alloca i32
  %value_s12166 = alloca {ptr, ptr}
  %a.bounds.slot.187 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.212 = alloca [2 x i32]  ; bounds for 1 dims
  %head_s12167 = alloca {ptr, ptr}
  %a.bounds.slot.250 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.274 = alloca [2 x i32]  ; bounds for 1 dims
  %ending_s12168 = alloca i32
  %t311 = alloca i1  ; whether the elements agree
  %a.bounds.slot.373 = alloca [2 x i32]  ; bounds for 1 dims
  %t446 = alloca i1  ; whether the elements agree
  %a.bounds.slot.497 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.544 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.582 = alloca [2 x i32]  ; bounds for 1 dims
  %t765 = alloca i1  ; whether the elements agree
  %t810 = alloca i1  ; whether the elements agree
  %t858 = alloca i1  ; whether the elements agree
  %t906 = alloca i1  ; whether the elements agree
  %t954 = alloca i1  ; whether the elements agree
  %t1009 = alloca i1  ; whether the elements agree
  %t1052 = alloca i1  ; whether the elements agree
  %t1095 = alloca i1  ; whether the elements agree
  %t1138 = alloca i1  ; whether the elements agree
  %t1181 = alloca i1  ; whether the elements agree
  %t1318 = alloca i1  ; whether the elements agree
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
  %__frame.source_s12145 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.result_s12146 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.depth_s12148 = getelementptr i8, ptr %__parent_frame, i64 72
  %__frame.position_s12149 = getelementptr i8, ptr %__parent_frame, i64 76
  store i32 %p0, ptr %last_s12162
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_bbcode.adb:89:10]
  ; CONST Inside : {ptr, ptr}
  ; apply Source (symbol)
  %t7 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = load i32, ptr %__frame.position_s12149
  %t15 = add i32 0, 1
  %t17 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t14, i32 %t15)
  %t18 = extractvalue {i32, i1} %t17, 0
  %t19 = extractvalue {i32, i1} %t17, 1
  br i1 %t19, label %L266, label %L267, !prof !0
L266:
  br label %L268
L268:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; arithmetic overflow
  unreachable
L267:
  %t21 = load i32, ptr %last_s12162, !range !9
  %t22 = add i32 0, 1
  %t24 = sub nsw i32 %t21, %t22  ; wrapping here is erroneous or impossible
  %t25 = icmp slt i32 %t18, %a1.first
  %t26 = icmp sgt i32 %t18, %a1.last
  %t27 = or i1 %t25, %t26
  %t28 = icmp slt i32 %t24, %a1.first
  %t29 = or i1 %t27, %t28
  %t30 = icmp sgt i32 %t24, %a1.last
  %t31 = or i1 %t29, %t30
  %t32 = icmp sle i32 %t18, %t24
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L269, label %L270, !prof !0
L269:
  br label %L268  ; slice bound outside array
L270:
  %t34 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t34  ; &A (slice'FIRST)
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.37
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t24, ptr %a1.last.addr.38
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.41 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.53 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.54 = ptrtoint ptr %stack.now.53 to i64
  %frame.reaches = sub i64 %stack.now.addr.54, %t52  ; where this frame reaches
  %stack.floor.56 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.57 = icmp ugt i64 %frame.reaches, %stack.floor.56
  br i1 %stack.fits.57, label %L272, label %L271, !prof !1  ; stack extent probe
L271:
  call void @__ada_stack_check(i64 %t52)  ; storage exhaustion check
  br label %L272
L272:
  %t58 = alloca i8, i64 %t52, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t58)
  call void @llvm.memcpy.p0.p0.i64(ptr %t58, ptr %a.data.41, i64 %t52, i1 false)
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.slot.59, i32 0
  store i32 %a1.first.44, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.slot.59, i32 1
  store i32 %a1.last.46, ptr %a1.last.addr.61
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr %a.bounds.slot.59, 1
  store {ptr, ptr} %fat.63, ptr %inside_s12163
  ; [forum_bbcode.adb:90:10]
  ; CONST Name : {ptr, ptr}
  %t65 = load {ptr, ptr}, ptr %inside_s12163
  %a.bounds.66 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %t70 = load {ptr, ptr}, ptr %inside_s12163
  %a.bounds.71 = extractvalue {ptr, ptr} %t70, 1
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t76 = icmp slt i32 %a1.first.68, 1
  %t77 = icmp sgt i32 %a1.last.73, 2147483647
  %t78 = or i1 %t76, %t77
  %t79 = icmp sle i32 %a1.first.68, %a1.last.73
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L273, label %L274, !prof !0
L273:
  br label %L268  ; index range not compatible with index subtype
L274:
  ; apply To_Lower (function)
  %t81 = load {ptr, ptr}, ptr %inside_s12163
  %t82 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t81)
  %t83 = sext i32 %a1.first.68 to i64
  %t84 = sext i32 %a1.last.73 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %a.bounds.89 = extractvalue {ptr, ptr} %t82, 1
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
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first.101 to i64
  %t105 = sext i32 %a1.last.103 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = sext i32 %a1.first.68 to i64
  %t111 = sext i32 %a1.last.73 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = icmp ne i64 %t109, 0
  %t117 = icmp ne i64 %t88, 0
  %t118 = or i1 %t116, %t117
  %t119 = icmp ne i64 %t99, %t115
  %t120 = and i1 %t119, %t118
  br i1 %t120, label %L275, label %L276, !prof !0
L275:
  br label %L268  ; length check failed
L276:
  %a.data.121 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %t127 = sext i32 %a1.first.124 to i64
  %t128 = sext i32 %a1.last.126 to i64
  %t129 = sub i64 %t128, %t127
  %t130 = add i64 %t129, 1
  %t131 = icmp sgt i64 %t127, %t128
  %t132 = select i1 %t131, i64 0, i64 %t130
  %stack.now.133 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.134 = ptrtoint ptr %stack.now.133 to i64
  %frame.reaches.135 = sub i64 %stack.now.addr.134, %t132  ; where this frame reaches
  %stack.floor.136 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.137 = icmp ugt i64 %frame.reaches.135, %stack.floor.136
  br i1 %stack.fits.137, label %L278, label %L277, !prof !1  ; stack extent probe
L277:
  call void @__ada_stack_check(i64 %t132)  ; storage exhaustion check
  br label %L278
L278:
  %t138 = alloca i8, i64 %t132, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t138)
  call void @llvm.memcpy.p0.p0.i64(ptr %t138, ptr %a.data.121, i64 %t132, i1 false)
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.slot.139, i32 0
  store i32 %a1.first.68, ptr %a1.first.addr.140
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.slot.139, i32 1
  store i32 %a1.last.73, ptr %a1.last.addr.141
  %fat.data.142 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.143 = insertvalue {ptr, ptr} %fat.data.142, ptr %a.bounds.slot.139, 1
  store {ptr, ptr} %fat.143, ptr %name_s12164
  ; [forum_bbcode.adb:91:10]
  ; CONST Equals : i32
  ; apply Index (function)
  %t144 = load {ptr, ptr}, ptr %inside_s12163
  %t145 = getelementptr [1 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %t145, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr @.bnd12, 1
  %t149 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t144, {ptr, ptr} %fat.147, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t149, ptr %equals_s12165
  ; [forum_bbcode.adb:92:10]
  ; CONST Value : {ptr, ptr}
  ; [forum_bbcode.adb:92:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t150 = load i32, ptr %equals_s12165, !range !8
  %t151 = add i32 0, 0
  %t152 = icmp eq i32 %t150, %t151
  %t153 = zext i1 %t152 to i8
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L280, label %L281  ; IF expression condition
L280:
  %t155 = getelementptr [0 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd13, 1
  br label %L282
L282:
  br label %L279
L281:
  ; apply Without_Quotes (function)
  ; apply Inside (symbol)
  %t158 = load {ptr, ptr}, ptr %inside_s12163
  %a.data.159 = extractvalue {ptr, ptr} %t158, 0
  %a.bounds.160 = extractvalue {ptr, ptr} %t158, 1
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.160, i32 0
  %a1.first.162 = load i32, ptr %a1.first.addr.161
  %a1.last.addr.163 = getelementptr inbounds i32, ptr %a.bounds.160, i32 1
  %a1.last.164 = load i32, ptr %a1.last.addr.163
  %t165 = load i32, ptr %equals_s12165, !range !8
  %t166 = add i32 0, 1
  %t168 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t165, i32 %t166)
  %t169 = extractvalue {i32, i1} %t168, 0
  %t170 = extractvalue {i32, i1} %t168, 1
  br i1 %t170, label %L283, label %L284, !prof !0
L283:
  br label %L268  ; arithmetic overflow
L284:
  %t172 = load {ptr, ptr}, ptr %inside_s12163
  %a.bounds.173 = extractvalue {ptr, ptr} %t172, 1
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %t176 = icmp slt i32 %t169, %a1.first.162
  %t177 = icmp sgt i32 %t169, %a1.last.164
  %t178 = or i1 %t176, %t177
  %t179 = icmp slt i32 %a1.last.175, %a1.first.162
  %t180 = or i1 %t178, %t179
  %t181 = icmp sgt i32 %a1.last.175, %a1.last.164
  %t182 = or i1 %t180, %t181
  %t183 = icmp sle i32 %t169, %a1.last.175
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L285, label %L286, !prof !0
L285:
  br label %L268  ; slice bound outside array
L286:
  %t185 = sub i32 %t169, %a1.first.162
  %slice.data.186 = getelementptr inbounds [1 x i8], ptr %a.data.159, i32 %t185  ; &A (slice'FIRST)
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.slot.187, i32 0
  store i32 %t169, ptr %a1.first.addr.188
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.slot.187, i32 1
  store i32 %a1.last.175, ptr %a1.last.addr.189
  %fat.data.190 = insertvalue {ptr, ptr} undef, ptr %slice.data.186, 0
  %fat.191 = insertvalue {ptr, ptr} %fat.data.190, ptr %a.bounds.slot.187, 1
  %t192 = call {ptr, ptr} @forum_bbcode__without_quotes_s2511072277({ptr, ptr} %fat.191)
  br label %L287
L287:
  br label %L279
L279:
  %t193 = phi {ptr, ptr} [ %fat.157, %L282 ], [ %t192, %L287 ]
  %a.data.194 = extractvalue {ptr, ptr} %t193, 0
  %a.bounds.195 = extractvalue {ptr, ptr} %t193, 1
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
  %stack.now.206 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.207 = ptrtoint ptr %stack.now.206 to i64
  %frame.reaches.208 = sub i64 %stack.now.addr.207, %t205  ; where this frame reaches
  %stack.floor.209 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.210 = icmp ugt i64 %frame.reaches.208, %stack.floor.209
  br i1 %stack.fits.210, label %L289, label %L288, !prof !1  ; stack extent probe
L288:
  call void @__ada_stack_check(i64 %t205)  ; storage exhaustion check
  br label %L289
L289:
  %t211 = alloca i8, i64 %t205, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t211)
  call void @llvm.memcpy.p0.p0.i64(ptr %t211, ptr %a.data.194, i64 %t205, i1 false)
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.slot.212, i32 0
  store i32 %a1.first.197, ptr %a1.first.addr.213
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.slot.212, i32 1
  store i32 %a1.last.199, ptr %a1.last.addr.214
  %fat.data.215 = insertvalue {ptr, ptr} undef, ptr %t211, 0
  %fat.216 = insertvalue {ptr, ptr} %fat.data.215, ptr %a.bounds.slot.212, 1
  store {ptr, ptr} %fat.216, ptr %value_s12166
  ; [forum_bbcode.adb:93:10]
  ; CONST Head : {ptr, ptr}
  ; [forum_bbcode.adb:93:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t217 = load i32, ptr %equals_s12165, !range !8
  %t218 = add i32 0, 0
  %t219 = icmp eq i32 %t217, %t218
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br i1 %t221, label %L291, label %L292  ; IF expression condition
L291:
  %t222 = load {ptr, ptr}, ptr %name_s12164
  br label %L293
L293:
  br label %L290
L292:
  ; apply Name (symbol)
  %t223 = load {ptr, ptr}, ptr %name_s12164
  %a.data.224 = extractvalue {ptr, ptr} %t223, 0
  %a.bounds.225 = extractvalue {ptr, ptr} %t223, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %t231 = load {ptr, ptr}, ptr %name_s12164
  %a.bounds.232 = extractvalue {ptr, ptr} %t231, 1
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.232, i32 0
  %a1.first.234 = load i32, ptr %a1.first.addr.233
  %t235 = load i32, ptr %equals_s12165, !range !8
  %t236 = add i32 0, 1
  %t238 = sub nsw i32 %t235, %t236  ; wrapping here is erroneous or impossible
  %t239 = icmp slt i32 %a1.first.234, %a1.first.227
  %t240 = icmp sgt i32 %a1.first.234, %a1.last.229
  %t241 = or i1 %t239, %t240
  %t242 = icmp slt i32 %t238, %a1.first.227
  %t243 = or i1 %t241, %t242
  %t244 = icmp sgt i32 %t238, %a1.last.229
  %t245 = or i1 %t243, %t244
  %t246 = icmp sle i32 %a1.first.234, %t238
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L294, label %L295, !prof !0
L294:
  br label %L268  ; slice bound outside array
L295:
  %t248 = sub i32 %a1.first.234, %a1.first.227
  %slice.data.249 = getelementptr inbounds [1 x i8], ptr %a.data.224, i32 %t248  ; &A (slice'FIRST)
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.slot.250, i32 0
  store i32 %a1.first.234, ptr %a1.first.addr.251
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.slot.250, i32 1
  store i32 %t238, ptr %a1.last.addr.252
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %slice.data.249, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr %a.bounds.slot.250, 1
  br label %L296
L296:
  br label %L290
L290:
  %t255 = phi {ptr, ptr} [ %t222, %L293 ], [ %fat.254, %L296 ]
  %a.data.256 = extractvalue {ptr, ptr} %t255, 0
  %a.bounds.257 = extractvalue {ptr, ptr} %t255, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %t262 = sext i32 %a1.first.259 to i64
  %t263 = sext i32 %a1.last.261 to i64
  %t264 = sub i64 %t263, %t262
  %t265 = add i64 %t264, 1
  %t266 = icmp sgt i64 %t262, %t263
  %t267 = select i1 %t266, i64 0, i64 %t265
  %stack.now.268 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.269 = ptrtoint ptr %stack.now.268 to i64
  %frame.reaches.270 = sub i64 %stack.now.addr.269, %t267  ; where this frame reaches
  %stack.floor.271 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.272 = icmp ugt i64 %frame.reaches.270, %stack.floor.271
  br i1 %stack.fits.272, label %L298, label %L297, !prof !1  ; stack extent probe
L297:
  call void @__ada_stack_check(i64 %t267)  ; storage exhaustion check
  br label %L298
L298:
  %t273 = alloca i8, i64 %t267, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t273)
  call void @llvm.memcpy.p0.p0.i64(ptr %t273, ptr %a.data.256, i64 %t267, i1 false)
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.slot.274, i32 0
  store i32 %a1.first.259, ptr %a1.first.addr.275
  %a1.last.addr.276 = getelementptr inbounds i32, ptr %a.bounds.slot.274, i32 1
  store i32 %a1.last.261, ptr %a1.last.addr.276
  %fat.data.277 = insertvalue {ptr, ptr} undef, ptr %t273, 0
  %fat.278 = insertvalue {ptr, ptr} %fat.data.277, ptr %a.bounds.slot.274, 1
  store {ptr, ptr} %fat.278, ptr %head_s12167
  ; [forum_bbcode.adb:94:10]
  ; VAR Ending : i32
  ; [forum_bbcode.adb:96:10]
  ; IF statement
  ; -- evaluate condition
  %t279 = load {ptr, ptr}, ptr %name_s12164
  %t280 = getelementptr [4 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.281 = insertvalue {ptr, ptr} undef, ptr %t280, 0
  %fat.282 = insertvalue {ptr, ptr} %fat.data.281, ptr @.bnd14, 1
  %a.bounds.283 = extractvalue {ptr, ptr} %t279, 1
  %a1.first.addr.284 = getelementptr inbounds i32, ptr %a.bounds.283, i32 0
  %a1.first.285 = load i32, ptr %a1.first.addr.284
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.283, i32 1
  %a1.last.287 = load i32, ptr %a1.last.addr.286
  %t288 = sext i32 %a1.first.285 to i64
  %t289 = sext i32 %a1.last.287 to i64
  %t290 = sub i64 %t289, %t288
  %t291 = add i64 %t290, 1
  %t292 = icmp sgt i64 %t288, %t289
  %t293 = select i1 %t292, i64 0, i64 %t291
  %a.bounds.294 = extractvalue {ptr, ptr} %fat.282, 1
  %a1.first.addr.295 = getelementptr inbounds i32, ptr %a.bounds.294, i32 0
  %a1.first.296 = load i32, ptr %a1.first.addr.295
  %a1.last.addr.297 = getelementptr inbounds i32, ptr %a.bounds.294, i32 1
  %a1.last.298 = load i32, ptr %a1.last.addr.297
  %t299 = sext i32 %a1.first.296 to i64
  %t300 = sext i32 %a1.last.298 to i64
  %t301 = sub i64 %t300, %t299
  %t302 = add i64 %t301, 1
  %t303 = icmp sgt i64 %t299, %t300
  %t304 = select i1 %t303, i64 0, i64 %t302
  %t305 = icmp eq i64 %t293, %t304
  %a.data.306 = extractvalue {ptr, ptr} %t279, 0
  %a.data.307 = extractvalue {ptr, ptr} %fat.282, 0
  %t308 = icmp eq i64 %t293, 0
  %t309 = icmp eq i64 %t304, 0
  %t310 = and i1 %t308, %t309
  store i1 %t305, ptr %t311
  br i1 %t305, label %L300, label %L301
L300:
  %t312 = call i32 @memcmp (ptr %a.data.306, ptr %a.data.307, i64 %t293)
  %t313 = icmp eq i32 %t312, 0
  store i1 %t313, ptr %t311
  br label %L301
L301:
  %t314 = load i1, ptr %t311
  %t315 = or i1 %t310, %t314
  %t316 = zext i1 %t315 to i8
  %t317 = icmp ne i8 %t316, 0
  br i1 %t317, label %L302, label %L303  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L302:
  ; [forum_bbcode.adb:97:13]
  ; ASSIGN Ending :=
  ; apply Find (function)
  %t318 = getelementptr [7 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.319 = insertvalue {ptr, ptr} undef, ptr %t318, 0
  %fat.320 = insertvalue {ptr, ptr} %fat.data.319, ptr @.bnd15, 1
  %t321 = load i32, ptr %last_s12162, !range !9
  %t322 = add i32 0, 1
  %t324 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t321, i32 %t322)
  %t325 = extractvalue {i32, i1} %t324, 0
  %t326 = extractvalue {i32, i1} %t324, 1
  br i1 %t326, label %L304, label %L305, !prof !0
L304:
  br label %L268  ; arithmetic overflow
L305:
  %t327 = call i32 @find_s12150(ptr %__parent_frame, {ptr, ptr} %fat.320, i32 %t325)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t327, ptr %ending_s12168  ; assignment
  ; [forum_bbcode.adb:98:13]
  ; CALL Append
  ; apply Append (procedure)
  %t330 = getelementptr [56 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.331 = insertvalue {ptr, ptr} undef, ptr %t330, 0
  %fat.332 = insertvalue {ptr, ptr} %fat.data.331, ptr @.bnd16, 1
  call void @sparrow__strings__append_s2452381181(ptr %__frame.result_s12146, {ptr, ptr} %fat.332)
  ; [forum_bbcode.adb:99:13]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Escaped (function)
  ; apply Source (symbol)
  %t334 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data.335 = extractvalue {ptr, ptr} %t334, 0
  %a.bounds.336 = extractvalue {ptr, ptr} %t334, 1
  %a1.first.addr.337 = getelementptr inbounds i32, ptr %a.bounds.336, i32 0
  %a1.first.338 = load i32, ptr %a1.first.addr.337
  %a1.last.addr.339 = getelementptr inbounds i32, ptr %a.bounds.336, i32 1
  %a1.last.340 = load i32, ptr %a1.last.addr.339
  %t341 = load i32, ptr %last_s12162, !range !9
  %t342 = add i32 0, 1
  %t344 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t341, i32 %t342)
  %t345 = extractvalue {i32, i1} %t344, 0
  %t346 = extractvalue {i32, i1} %t344, 1
  br i1 %t346, label %L306, label %L307, !prof !0
L306:
  br label %L268  ; arithmetic overflow
L307:
  ; [forum_bbcode.adb:99:59]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t347 = load i32, ptr %ending_s12168, !range !8
  %t348 = add i32 0, 0
  %t349 = icmp eq i32 %t347, %t348
  %t350 = zext i1 %t349 to i8
  %t351 = icmp ne i8 %t350, 0
  br i1 %t351, label %L309, label %L310  ; IF expression condition
L309:
  %t353 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.bounds.354 = extractvalue {ptr, ptr} %t353, 1
  %a1.last.addr.355 = getelementptr inbounds i32, ptr %a.bounds.354, i32 1
  %a1.last.356 = load i32, ptr %a1.last.addr.355
  br label %L311
L311:
  br label %L308
L310:
  %t357 = load i32, ptr %ending_s12168, !range !8
  %t358 = add i32 0, 1
  %t360 = sub nsw i32 %t357, %t358  ; wrapping here is erroneous or impossible
  br label %L312
L312:
  br label %L308
L308:
  %t361 = phi i32 [ %a1.last.356, %L311 ], [ %t360, %L312 ]
  %t362 = icmp slt i32 %t345, %a1.first.338
  %t363 = icmp sgt i32 %t345, %a1.last.340
  %t364 = or i1 %t362, %t363
  %t365 = icmp slt i32 %t361, %a1.first.338
  %t366 = or i1 %t364, %t365
  %t367 = icmp sgt i32 %t361, %a1.last.340
  %t368 = or i1 %t366, %t367
  %t369 = icmp sle i32 %t345, %t361
  %t370 = and i1 %t368, %t369
  br i1 %t370, label %L313, label %L314, !prof !0
L313:
  br label %L268  ; slice bound outside array
L314:
  %t371 = sub i32 %t345, %a1.first.338
  %slice.data.372 = getelementptr inbounds [1 x i8], ptr %a.data.335, i32 %t371  ; &A (slice'FIRST)
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.slot.373, i32 0
  store i32 %t345, ptr %a1.first.addr.374
  %a1.last.addr.375 = getelementptr inbounds i32, ptr %a.bounds.slot.373, i32 1
  store i32 %t361, ptr %a1.last.addr.375
  %fat.data.376 = insertvalue {ptr, ptr} undef, ptr %slice.data.372, 0
  %fat.377 = insertvalue {ptr, ptr} %fat.data.376, ptr %a.bounds.slot.373, 1
  %t379 = call {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %fat.377, i8 0)
  call void @sparrow__strings__append_s2452381181(ptr %__frame.result_s12146, {ptr, ptr} %t379)
  ; [forum_bbcode.adb:100:13]
  ; CALL Append
  ; apply Append (procedure)
  %t381 = getelementptr [6 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.382 = insertvalue {ptr, ptr} undef, ptr %t381, 0
  %fat.383 = insertvalue {ptr, ptr} %fat.data.382, ptr @.bnd17, 1
  call void @sparrow__strings__append_s2452381181(ptr %__frame.result_s12146, {ptr, ptr} %fat.383)
  ; [forum_bbcode.adb:101:13]
  ; ASSIGN Position :=
  ; [forum_bbcode.adb:101:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t384 = load i32, ptr %ending_s12168, !range !8
  %t385 = add i32 0, 0
  %t386 = icmp eq i32 %t384, %t385
  %t387 = zext i1 %t386 to i8
  %t388 = icmp ne i8 %t387, 0
  br i1 %t388, label %L316, label %L317  ; IF expression condition
L316:
  %t390 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.bounds.391 = extractvalue {ptr, ptr} %t390, 1
  %a1.last.addr.392 = getelementptr inbounds i32, ptr %a.bounds.391, i32 1
  %a1.last.393 = load i32, ptr %a1.last.addr.392
  %t394 = add i32 0, 1
  %t396 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.393, i32 %t394)
  %t397 = extractvalue {i32, i1} %t396, 0
  %t398 = extractvalue {i32, i1} %t396, 1
  br i1 %t398, label %L318, label %L319, !prof !0
L318:
  br label %L268  ; arithmetic overflow
L319:
  br label %L320
L320:
  br label %L315
L317:
  %t399 = load i32, ptr %ending_s12168, !range !8
  %t400 = add i32 0, 7
  %t402 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t399, i32 %t400)
  %t403 = extractvalue {i32, i1} %t402, 0
  %t404 = extractvalue {i32, i1} %t402, 1
  br i1 %t404, label %L321, label %L322, !prof !0
L321:
  br label %L268  ; arithmetic overflow
L322:
  br label %L323
L323:
  br label %L315
L315:
  %t405 = phi i32 [ %t397, %L320 ], [ %t403, %L323 ]
  %t409 = icmp sge i32 %t405, 0
  %t410 = icmp sle i32 %t405, 2147483647
  %t411 = and i1 %t409, %t410
  br i1 %t411, label %L325, label %L324, !prof !1
L324:
  br label %L268  ; bound check
L325:
  store i32 %t405, ptr %__frame.position_s12149  ; assignment
  ; [forum_bbcode.adb:102:13]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1

  ; -- ELSIF #1
  ; [forum_bbcode.adb:103:10]
L303:
  %t414 = load {ptr, ptr}, ptr %name_s12164
  %t415 = getelementptr [3 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.416 = insertvalue {ptr, ptr} undef, ptr %t415, 0
  %fat.417 = insertvalue {ptr, ptr} %fat.data.416, ptr @.bnd18, 1
  %a.bounds.418 = extractvalue {ptr, ptr} %t414, 1
  %a1.first.addr.419 = getelementptr inbounds i32, ptr %a.bounds.418, i32 0
  %a1.first.420 = load i32, ptr %a1.first.addr.419
  %a1.last.addr.421 = getelementptr inbounds i32, ptr %a.bounds.418, i32 1
  %a1.last.422 = load i32, ptr %a1.last.addr.421
  %t423 = sext i32 %a1.first.420 to i64
  %t424 = sext i32 %a1.last.422 to i64
  %t425 = sub i64 %t424, %t423
  %t426 = add i64 %t425, 1
  %t427 = icmp sgt i64 %t423, %t424
  %t428 = select i1 %t427, i64 0, i64 %t426
  %a.bounds.429 = extractvalue {ptr, ptr} %fat.417, 1
  %a1.first.addr.430 = getelementptr inbounds i32, ptr %a.bounds.429, i32 0
  %a1.first.431 = load i32, ptr %a1.first.addr.430
  %a1.last.addr.432 = getelementptr inbounds i32, ptr %a.bounds.429, i32 1
  %a1.last.433 = load i32, ptr %a1.last.addr.432
  %t434 = sext i32 %a1.first.431 to i64
  %t435 = sext i32 %a1.last.433 to i64
  %t436 = sub i64 %t435, %t434
  %t437 = add i64 %t436, 1
  %t438 = icmp sgt i64 %t434, %t435
  %t439 = select i1 %t438, i64 0, i64 %t437
  %t440 = icmp eq i64 %t428, %t439
  %a.data.441 = extractvalue {ptr, ptr} %t414, 0
  %a.data.442 = extractvalue {ptr, ptr} %fat.417, 0
  %t443 = icmp eq i64 %t428, 0
  %t444 = icmp eq i64 %t439, 0
  %t445 = and i1 %t443, %t444
  store i1 %t440, ptr %t446
  br i1 %t440, label %L326, label %L327
L326:
  %t447 = call i32 @memcmp (ptr %a.data.441, ptr %a.data.442, i64 %t428)
  %t448 = icmp eq i32 %t447, 0
  store i1 %t448, ptr %t446
  br label %L327
L327:
  %t449 = load i1, ptr %t446
  %t450 = or i1 %t445, %t449
  %t451 = zext i1 %t450 to i8
  %t452 = icmp ne i8 %t451, 0
  br i1 %t452, label %L328, label %L329  ; ELSIF cond
L328:
  ; [forum_bbcode.adb:104:13]
  ; ASSIGN Ending :=
  ; apply Find (function)
  %t453 = getelementptr [6 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.454 = insertvalue {ptr, ptr} undef, ptr %t453, 0
  %fat.455 = insertvalue {ptr, ptr} %fat.data.454, ptr @.bnd19, 1
  %t456 = load i32, ptr %last_s12162, !range !9
  %t457 = add i32 0, 1
  %t459 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t456, i32 %t457)
  %t460 = extractvalue {i32, i1} %t459, 0
  %t461 = extractvalue {i32, i1} %t459, 1
  br i1 %t461, label %L330, label %L331, !prof !0
L330:
  br label %L268  ; arithmetic overflow
L331:
  %t462 = call i32 @find_s12150(ptr %__parent_frame, {ptr, ptr} %fat.455, i32 %t460)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t462, ptr %ending_s12168  ; assignment
  ; [forum_bbcode.adb:105:13]
  ; IF statement
  ; -- evaluate condition
  %t464 = load i32, ptr %ending_s12168, !range !8
  %t465 = add i32 0, 0
  %t466 = icmp eq i32 %t464, %t465
  %t467 = zext i1 %t466 to i8
  %t468 = icmp ne i8 %t467, 0
  br label %Lorelse_check335
Lorelse_check335:
  br i1 %t468, label %Lorelse_done334, label %Lorelse_right333
Lorelse_right333:
  ; apply Is_Web_Address (function)
  ; apply Source (symbol)
  %t469 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data.470 = extractvalue {ptr, ptr} %t469, 0
  %a.bounds.471 = extractvalue {ptr, ptr} %t469, 1
  %a1.first.addr.472 = getelementptr inbounds i32, ptr %a.bounds.471, i32 0
  %a1.first.473 = load i32, ptr %a1.first.addr.472
  %a1.last.addr.474 = getelementptr inbounds i32, ptr %a.bounds.471, i32 1
  %a1.last.475 = load i32, ptr %a1.last.addr.474
  %t476 = load i32, ptr %last_s12162, !range !9
  %t477 = add i32 0, 1
  %t479 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t476, i32 %t477)
  %t480 = extractvalue {i32, i1} %t479, 0
  %t481 = extractvalue {i32, i1} %t479, 1
  br i1 %t481, label %L336, label %L337, !prof !0
L336:
  br label %L268  ; arithmetic overflow
L337:
  %t482 = load i32, ptr %ending_s12168, !range !8
  %t483 = add i32 0, 1
  %t485 = sub nsw i32 %t482, %t483  ; wrapping here is erroneous or impossible
  %t486 = icmp slt i32 %t480, %a1.first.473
  %t487 = icmp sgt i32 %t480, %a1.last.475
  %t488 = or i1 %t486, %t487
  %t489 = icmp slt i32 %t485, %a1.first.473
  %t490 = or i1 %t488, %t489
  %t491 = icmp sgt i32 %t485, %a1.last.475
  %t492 = or i1 %t490, %t491
  %t493 = icmp sle i32 %t480, %t485
  %t494 = and i1 %t492, %t493
  br i1 %t494, label %L338, label %L339, !prof !0
L338:
  br label %L268  ; slice bound outside array
L339:
  %t495 = sub i32 %t480, %a1.first.473
  %slice.data.496 = getelementptr inbounds [1 x i8], ptr %a.data.470, i32 %t495  ; &A (slice'FIRST)
  %a1.first.addr.498 = getelementptr inbounds i32, ptr %a.bounds.slot.497, i32 0
  store i32 %t480, ptr %a1.first.addr.498
  %a1.last.addr.499 = getelementptr inbounds i32, ptr %a.bounds.slot.497, i32 1
  store i32 %t485, ptr %a1.last.addr.499
  %fat.data.500 = insertvalue {ptr, ptr} undef, ptr %slice.data.496, 0
  %fat.501 = insertvalue {ptr, ptr} %fat.data.500, ptr %a.bounds.slot.497, 1
  %t502 = call i8 @forum_bbcode__is_web_address_s3862502820({ptr, ptr} %fat.501)
  %t504 = icmp ne i8 %t502, 0
  %t505 = xor i1 %t504, 1
  %t503 = zext i1 %t505 to i8
  %t506 = icmp ne i8 %t503, 0
  br label %Lorelse_merge340
Lorelse_merge340:
  br label %Lorelse_done334
Lorelse_done334:
  %t507 = phi i1 [ true, %Lorelse_check335 ], [ %t506, %Lorelse_merge340 ]
  %t508 = zext i1 %t507 to i8
  %t509 = icmp ne i8 %t508, 0
  br i1 %t509, label %L341, label %L342  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L341:
  ; [forum_bbcode.adb:106:16]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.511 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.511)  ; leaving every secondary stack master
  ret i8 0
L342:
  br label %L332
  ; -- END IF
L332:
  ; [forum_bbcode.adb:108:13]
  ; CALL Append
  ; apply Append (procedure)
  %t513 = getelementptr [9 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.514 = insertvalue {ptr, ptr} undef, ptr %t513, 0
  %fat.515 = insertvalue {ptr, ptr} %fat.data.514, ptr @.bnd20, 1
  ; apply Escaped (function)
  ; apply Source (symbol)
  %t516 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data.517 = extractvalue {ptr, ptr} %t516, 0
  %a.bounds.518 = extractvalue {ptr, ptr} %t516, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %a1.last.addr.521 = getelementptr inbounds i32, ptr %a.bounds.518, i32 1
  %a1.last.522 = load i32, ptr %a1.last.addr.521
  %t523 = load i32, ptr %last_s12162, !range !9
  %t524 = add i32 0, 1
  %t526 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t523, i32 %t524)
  %t527 = extractvalue {i32, i1} %t526, 0
  %t528 = extractvalue {i32, i1} %t526, 1
  br i1 %t528, label %L343, label %L344, !prof !0
L343:
  br label %L268  ; arithmetic overflow
L344:
  %t529 = load i32, ptr %ending_s12168, !range !8
  %t530 = add i32 0, 1
  %t532 = sub nsw i32 %t529, %t530  ; wrapping here is erroneous or impossible
  %t533 = icmp slt i32 %t527, %a1.first.520
  %t534 = icmp sgt i32 %t527, %a1.last.522
  %t535 = or i1 %t533, %t534
  %t536 = icmp slt i32 %t532, %a1.first.520
  %t537 = or i1 %t535, %t536
  %t538 = icmp sgt i32 %t532, %a1.last.522
  %t539 = or i1 %t537, %t538
  %t540 = icmp sle i32 %t527, %t532
  %t541 = and i1 %t539, %t540
  br i1 %t541, label %L345, label %L346, !prof !0
L345:
  br label %L268  ; slice bound outside array
L346:
  %t542 = sub i32 %t527, %a1.first.520
  %slice.data.543 = getelementptr inbounds [1 x i8], ptr %a.data.517, i32 %t542  ; &A (slice'FIRST)
  %a1.first.addr.545 = getelementptr inbounds i32, ptr %a.bounds.slot.544, i32 0
  store i32 %t527, ptr %a1.first.addr.545
  %a1.last.addr.546 = getelementptr inbounds i32, ptr %a.bounds.slot.544, i32 1
  store i32 %t532, ptr %a1.last.addr.546
  %fat.data.547 = insertvalue {ptr, ptr} undef, ptr %slice.data.543, 0
  %fat.548 = insertvalue {ptr, ptr} %fat.data.547, ptr %a.bounds.slot.544, 1
  %t550 = call {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %fat.548, i8 0)
  %t551 = getelementptr [21 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.552 = insertvalue {ptr, ptr} undef, ptr %t551, 0
  %fat.553 = insertvalue {ptr, ptr} %fat.data.552, ptr @.bnd21, 1
  ; apply Escaped (function)
  ; apply Source (symbol)
  %t554 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data.555 = extractvalue {ptr, ptr} %t554, 0
  %a.bounds.556 = extractvalue {ptr, ptr} %t554, 1
  %a1.first.addr.557 = getelementptr inbounds i32, ptr %a.bounds.556, i32 0
  %a1.first.558 = load i32, ptr %a1.first.addr.557
  %a1.last.addr.559 = getelementptr inbounds i32, ptr %a.bounds.556, i32 1
  %a1.last.560 = load i32, ptr %a1.last.addr.559
  %t561 = load i32, ptr %last_s12162, !range !9
  %t562 = add i32 0, 1
  %t564 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t561, i32 %t562)
  %t565 = extractvalue {i32, i1} %t564, 0
  %t566 = extractvalue {i32, i1} %t564, 1
  br i1 %t566, label %L347, label %L348, !prof !0
L347:
  br label %L268  ; arithmetic overflow
L348:
  %t567 = load i32, ptr %ending_s12168, !range !8
  %t568 = add i32 0, 1
  %t570 = sub nsw i32 %t567, %t568  ; wrapping here is erroneous or impossible
  %t571 = icmp slt i32 %t565, %a1.first.558
  %t572 = icmp sgt i32 %t565, %a1.last.560
  %t573 = or i1 %t571, %t572
  %t574 = icmp slt i32 %t570, %a1.first.558
  %t575 = or i1 %t573, %t574
  %t576 = icmp sgt i32 %t570, %a1.last.560
  %t577 = or i1 %t575, %t576
  %t578 = icmp sle i32 %t565, %t570
  %t579 = and i1 %t577, %t578
  br i1 %t579, label %L349, label %L350, !prof !0
L349:
  br label %L268  ; slice bound outside array
L350:
  %t580 = sub i32 %t565, %a1.first.558
  %slice.data.581 = getelementptr inbounds [1 x i8], ptr %a.data.555, i32 %t580  ; &A (slice'FIRST)
  %a1.first.addr.583 = getelementptr inbounds i32, ptr %a.bounds.slot.582, i32 0
  store i32 %t565, ptr %a1.first.addr.583
  %a1.last.addr.584 = getelementptr inbounds i32, ptr %a.bounds.slot.582, i32 1
  store i32 %t570, ptr %a1.last.addr.584
  %fat.data.585 = insertvalue {ptr, ptr} undef, ptr %slice.data.581, 0
  %fat.586 = insertvalue {ptr, ptr} %fat.data.585, ptr %a.bounds.slot.582, 1
  %t588 = call {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %fat.586, i8 0)
  %t589 = getelementptr [4 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.590 = insertvalue {ptr, ptr} undef, ptr %t589, 0
  %fat.591 = insertvalue {ptr, ptr} %fat.data.590, ptr @.bnd22, 1
  %a.bounds.592 = extractvalue {ptr, ptr} %fat.515, 1
  %a1.first.addr.593 = getelementptr inbounds i32, ptr %a.bounds.592, i32 0
  %a1.first.594 = load i32, ptr %a1.first.addr.593
  %a1.last.addr.595 = getelementptr inbounds i32, ptr %a.bounds.592, i32 1
  %a1.last.596 = load i32, ptr %a1.last.addr.595
  %a.data.597 = extractvalue {ptr, ptr} %fat.515, 0
  %a.bounds.598 = extractvalue {ptr, ptr} %t550, 1
  %a1.first.addr.599 = getelementptr inbounds i32, ptr %a.bounds.598, i32 0
  %a1.first.600 = load i32, ptr %a1.first.addr.599
  %a1.last.addr.601 = getelementptr inbounds i32, ptr %a.bounds.598, i32 1
  %a1.last.602 = load i32, ptr %a1.last.addr.601
  %a.data.603 = extractvalue {ptr, ptr} %t550, 0
  %a.bounds.604 = extractvalue {ptr, ptr} %fat.553, 1
  %a1.first.addr.605 = getelementptr inbounds i32, ptr %a.bounds.604, i32 0
  %a1.first.606 = load i32, ptr %a1.first.addr.605
  %a1.last.addr.607 = getelementptr inbounds i32, ptr %a.bounds.604, i32 1
  %a1.last.608 = load i32, ptr %a1.last.addr.607
  %a.data.609 = extractvalue {ptr, ptr} %fat.553, 0
  %a.bounds.610 = extractvalue {ptr, ptr} %t588, 1
  %a1.first.addr.611 = getelementptr inbounds i32, ptr %a.bounds.610, i32 0
  %a1.first.612 = load i32, ptr %a1.first.addr.611
  %a1.last.addr.613 = getelementptr inbounds i32, ptr %a.bounds.610, i32 1
  %a1.last.614 = load i32, ptr %a1.last.addr.613
  %a.data.615 = extractvalue {ptr, ptr} %t588, 0
  %a.bounds.616 = extractvalue {ptr, ptr} %fat.591, 1
  %a1.first.addr.617 = getelementptr inbounds i32, ptr %a.bounds.616, i32 0
  %a1.first.618 = load i32, ptr %a1.first.addr.617
  %a1.last.addr.619 = getelementptr inbounds i32, ptr %a.bounds.616, i32 1
  %a1.last.620 = load i32, ptr %a1.last.addr.619
  %a.data.621 = extractvalue {ptr, ptr} %fat.591, 0
  %t622 = sext i32 %a1.first.594 to i64
  %t623 = sext i32 %a1.last.596 to i64
  %t624 = sub i64 %t623, %t622
  %t625 = add i64 %t624, 1
  %t626 = icmp sgt i64 %t622, %t623
  %t627 = select i1 %t626, i64 0, i64 %t625
  %t628 = sext i32 %a1.first.600 to i64
  %t629 = sext i32 %a1.last.602 to i64
  %t630 = sub i64 %t629, %t628
  %t631 = add i64 %t630, 1
  %t632 = icmp sgt i64 %t628, %t629
  %t633 = select i1 %t632, i64 0, i64 %t631
  %t634 = add i64 %t627, %t633
  %t635 = sext i32 %a1.first.606 to i64
  %t636 = sext i32 %a1.last.608 to i64
  %t637 = sub i64 %t636, %t635
  %t638 = add i64 %t637, 1
  %t639 = icmp sgt i64 %t635, %t636
  %t640 = select i1 %t639, i64 0, i64 %t638
  %t641 = add i64 %t634, %t640
  %t642 = sext i32 %a1.first.612 to i64
  %t643 = sext i32 %a1.last.614 to i64
  %t644 = sub i64 %t643, %t642
  %t645 = add i64 %t644, 1
  %t646 = icmp sgt i64 %t642, %t643
  %t647 = select i1 %t646, i64 0, i64 %t645
  %t648 = add i64 %t641, %t647
  %t649 = sext i32 %a1.first.618 to i64
  %t650 = sext i32 %a1.last.620 to i64
  %t651 = sub i64 %t650, %t649
  %t652 = add i64 %t651, 1
  %t653 = icmp sgt i64 %t649, %t650
  %t654 = select i1 %t653, i64 0, i64 %t652
  %t655 = add i64 %t648, %t654
  %t656 = icmp eq i64 %t627, 0
  %t657 = select i1 %t656, i32 %a1.first.600, i32 %a1.first.594  ; result low (null-left → right's low)
  %t658 = icmp eq i64 %t634, 0
  %t659 = select i1 %t658, i32 %a1.first.606, i32 %t657  ; result low (null-left → right's low)
  %t660 = icmp eq i64 %t641, 0
  %t661 = select i1 %t660, i32 %a1.first.612, i32 %t659  ; result low (null-left → right's low)
  %t662 = icmp eq i64 %t648, 0
  %t663 = select i1 %t662, i32 %a1.first.618, i32 %t661  ; result low (null-left → right's low)
  %t664 = sext i32 %t663 to i64
  %t665 = add i64 %t664, %t655
  %t666 = sub i64 %t665, 1  ; low + total_len - 1
  %t667 = sext i32 %a1.last.620 to i64
  %t668 = select i1 %t662, i64 %t667, i64 %t666  ; result high (null-left → right's high)
  %t669 = icmp ne i64 %t655, 0
  %t671 = sext i32 2147483647 to i64
  %t672 = icmp sgt i64 %t668, %t671
  %t673 = and i1 %t672, %t669  ; upper-bound check (non-null result)
  br i1 %t673, label %L351, label %L352, !prof !0
L351:
  br label %L268  ; catenation result upper bound exceeds index subtype
L352:
  %a.block.bytes = add i64 %t655, 8  ; bounds and elements together
  %a.bounds.675 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.676 = getelementptr i8, ptr %a.bounds.675, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.676, ptr %a.data.597, i64 %t627, i1 false)
  %t677 = getelementptr i8, ptr %a.data.676, i64 %t627
  call void @llvm.memcpy.p0.p0.i64(ptr %t677, ptr %a.data.603, i64 %t633, i1 false)
  %t678 = add i64 %t627, %t633  ; past operand 2
  %t679 = getelementptr i8, ptr %a.data.676, i64 %t678
  call void @llvm.memcpy.p0.p0.i64(ptr %t679, ptr %a.data.609, i64 %t640, i1 false)
  %t680 = add i64 %t678, %t640  ; past operand 3
  %t681 = getelementptr i8, ptr %a.data.676, i64 %t680
  call void @llvm.memcpy.p0.p0.i64(ptr %t681, ptr %a.data.615, i64 %t647, i1 false)
  %t682 = add i64 %t680, %t647  ; past operand 4
  %t683 = getelementptr i8, ptr %a.data.676, i64 %t682
  call void @llvm.memcpy.p0.p0.i64(ptr %t683, ptr %a.data.621, i64 %t654, i1 false)
  %t684 = trunc i64 %t668 to i32
  %a1.first.addr.685 = getelementptr inbounds i32, ptr %a.bounds.675, i32 0
  store i32 %t663, ptr %a1.first.addr.685
  %a1.last.addr.686 = getelementptr inbounds i32, ptr %a.bounds.675, i32 1
  store i32 %t684, ptr %a1.last.addr.686
  %fat.data.687 = insertvalue {ptr, ptr} undef, ptr %a.data.676, 0
  %fat.688 = insertvalue {ptr, ptr} %fat.data.687, ptr %a.bounds.675, 1
  call void @sparrow__strings__append_s2452381181(ptr %__frame.result_s12146, {ptr, ptr} %fat.688)
  ; [forum_bbcode.adb:110:13]
  ; ASSIGN Position :=
  %t689 = load i32, ptr %ending_s12168, !range !8
  %t690 = add i32 0, 6
  %t692 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t689, i32 %t690)
  %t693 = extractvalue {i32, i1} %t692, 0
  %t694 = extractvalue {i32, i1} %t692, 1
  br i1 %t694, label %L353, label %L354, !prof !0
L353:
  br label %L268  ; arithmetic overflow
L354:
  %t698 = icmp sge i32 %t693, 0
  %t699 = icmp sle i32 %t693, 2147483647
  %t700 = and i1 %t698, %t699
  br i1 %t700, label %L356, label %L355, !prof !1
L355:
  br label %L268  ; bound check
L356:
  store i32 %t693, ptr %__frame.position_s12149  ; assignment
  ; [forum_bbcode.adb:111:13]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.702 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.702)  ; leaving every secondary stack master
  ret i8 1

  ; -- ELSIF #2
  ; [forum_bbcode.adb:112:10]
L329:
  ; apply Name (symbol)
  %t703 = load {ptr, ptr}, ptr %name_s12164
  %a.data.704 = extractvalue {ptr, ptr} %t703, 0
  %a.bounds.705 = extractvalue {ptr, ptr} %t703, 1
  %a1.first.addr.706 = getelementptr inbounds i32, ptr %a.bounds.705, i32 0
  %a1.first.707 = load i32, ptr %a1.first.addr.706
  %a1.last.addr.708 = getelementptr inbounds i32, ptr %a.bounds.705, i32 1
  %a1.last.709 = load i32, ptr %a1.last.addr.708
  %t711 = load {ptr, ptr}, ptr %name_s12164
  %a.bounds.712 = extractvalue {ptr, ptr} %t711, 1
  %a1.first.addr.713 = getelementptr inbounds i32, ptr %a.bounds.712, i32 0
  %a1.first.714 = load i32, ptr %a1.first.addr.713
  %a.last = sext i32 %a1.first.714 to i64
  %t716 = sext i32 %a1.first.707 to i64
  %t717 = sext i32 %a1.last.709 to i64
  %index.offset = sub i64 %a.last, %t716  ; index - first
  %t719 = sub i64 %t717, %t716
  %t720 = add i64 %t719, 1
  %t721 = icmp slt i64 %t720, 1
  %index.room = select i1 %t721, i64 0, i64 %t720  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L357, label %L358, !prof !0
L357:
  br label %L268  ; index check failed
L358:
  %t724 = sext i32 %a1.first.714 to i64
  %t725 = sext i32 %a1.first.707 to i64
  %elt.offset = sub nsw i64 %t724, %t725  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.704, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t729 = add i8 0, 47
  %t730 = icmp eq i8 %a.elt, %t729
  %t731 = zext i1 %t730 to i8
  %t732 = icmp ne i8 %t731, 0
  br i1 %t732, label %L359, label %L360  ; ELSIF cond
L359:
  ; [forum_bbcode.adb:113:13]
  ; RETURN from Took_Tag
  %t733 = load {ptr, ptr}, ptr %name_s12164
  %t734 = getelementptr [2 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.735 = insertvalue {ptr, ptr} undef, ptr %t734, 0
  %fat.736 = insertvalue {ptr, ptr} %fat.data.735, ptr @.bnd23, 1
  %a.bounds.737 = extractvalue {ptr, ptr} %t733, 1
  %a1.first.addr.738 = getelementptr inbounds i32, ptr %a.bounds.737, i32 0
  %a1.first.739 = load i32, ptr %a1.first.addr.738
  %a1.last.addr.740 = getelementptr inbounds i32, ptr %a.bounds.737, i32 1
  %a1.last.741 = load i32, ptr %a1.last.addr.740
  %t742 = sext i32 %a1.first.739 to i64
  %t743 = sext i32 %a1.last.741 to i64
  %t744 = sub i64 %t743, %t742
  %t745 = add i64 %t744, 1
  %t746 = icmp sgt i64 %t742, %t743
  %t747 = select i1 %t746, i64 0, i64 %t745
  %a.bounds.748 = extractvalue {ptr, ptr} %fat.736, 1
  %a1.first.addr.749 = getelementptr inbounds i32, ptr %a.bounds.748, i32 0
  %a1.first.750 = load i32, ptr %a1.first.addr.749
  %a1.last.addr.751 = getelementptr inbounds i32, ptr %a.bounds.748, i32 1
  %a1.last.752 = load i32, ptr %a1.last.addr.751
  %t753 = sext i32 %a1.first.750 to i64
  %t754 = sext i32 %a1.last.752 to i64
  %t755 = sub i64 %t754, %t753
  %t756 = add i64 %t755, 1
  %t757 = icmp sgt i64 %t753, %t754
  %t758 = select i1 %t757, i64 0, i64 %t756
  %t759 = icmp eq i64 %t747, %t758
  %a.data.760 = extractvalue {ptr, ptr} %t733, 0
  %a.data.761 = extractvalue {ptr, ptr} %fat.736, 0
  %t762 = icmp eq i64 %t747, 0
  %t763 = icmp eq i64 %t758, 0
  %t764 = and i1 %t762, %t763
  store i1 %t759, ptr %t765
  br i1 %t759, label %L361, label %L362
L361:
  %t766 = call i32 @memcmp (ptr %a.data.760, ptr %a.data.761, i64 %t747)
  %t767 = icmp eq i32 %t766, 0
  store i1 %t767, ptr %t765
  br label %L362
L362:
  %t768 = load i1, ptr %t765
  %t769 = or i1 %t764, %t768
  %t770 = zext i1 %t769 to i8
  %t771 = icmp ne i8 %t770, 0
  br label %Landthen_check365
Landthen_check365:
  br i1 %t771, label %Landthen_right363, label %Landthen_done364
Landthen_right363:
  ; apply Close (function)
  %t773 = call i8 @close_s12157(ptr %__parent_frame, i8 0)
  %t774 = icmp ne i8 %t773, 0
  br label %Landthen_merge366
Landthen_merge366:
  br label %Landthen_done364
Landthen_done364:
  %t775 = phi i1 [ false, %Landthen_check365 ], [ %t774, %Landthen_merge366 ]
  %t776 = zext i1 %t775 to i8
  %t777 = icmp ne i8 %t776, 0
  br label %Lorelse_check369
Lorelse_check369:
  br i1 %t777, label %Lorelse_done368, label %Lorelse_right367
Lorelse_right367:
  %t778 = load {ptr, ptr}, ptr %name_s12164
  %t779 = getelementptr [2 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.780 = insertvalue {ptr, ptr} undef, ptr %t779, 0
  %fat.781 = insertvalue {ptr, ptr} %fat.data.780, ptr @.bnd24, 1
  %a.bounds.782 = extractvalue {ptr, ptr} %t778, 1
  %a1.first.addr.783 = getelementptr inbounds i32, ptr %a.bounds.782, i32 0
  %a1.first.784 = load i32, ptr %a1.first.addr.783
  %a1.last.addr.785 = getelementptr inbounds i32, ptr %a.bounds.782, i32 1
  %a1.last.786 = load i32, ptr %a1.last.addr.785
  %t787 = sext i32 %a1.first.784 to i64
  %t788 = sext i32 %a1.last.786 to i64
  %t789 = sub i64 %t788, %t787
  %t790 = add i64 %t789, 1
  %t791 = icmp sgt i64 %t787, %t788
  %t792 = select i1 %t791, i64 0, i64 %t790
  %a.bounds.793 = extractvalue {ptr, ptr} %fat.781, 1
  %a1.first.addr.794 = getelementptr inbounds i32, ptr %a.bounds.793, i32 0
  %a1.first.795 = load i32, ptr %a1.first.addr.794
  %a1.last.addr.796 = getelementptr inbounds i32, ptr %a.bounds.793, i32 1
  %a1.last.797 = load i32, ptr %a1.last.addr.796
  %t798 = sext i32 %a1.first.795 to i64
  %t799 = sext i32 %a1.last.797 to i64
  %t800 = sub i64 %t799, %t798
  %t801 = add i64 %t800, 1
  %t802 = icmp sgt i64 %t798, %t799
  %t803 = select i1 %t802, i64 0, i64 %t801
  %t804 = icmp eq i64 %t792, %t803
  %a.data.805 = extractvalue {ptr, ptr} %t778, 0
  %a.data.806 = extractvalue {ptr, ptr} %fat.781, 0
  %t807 = icmp eq i64 %t792, 0
  %t808 = icmp eq i64 %t803, 0
  %t809 = and i1 %t807, %t808
  store i1 %t804, ptr %t810
  br i1 %t804, label %L370, label %L371
L370:
  %t811 = call i32 @memcmp (ptr %a.data.805, ptr %a.data.806, i64 %t792)
  %t812 = icmp eq i32 %t811, 0
  store i1 %t812, ptr %t810
  br label %L371
L371:
  %t813 = load i1, ptr %t810
  %t814 = or i1 %t809, %t813
  %t815 = zext i1 %t814 to i8
  %t816 = icmp ne i8 %t815, 0
  br label %Landthen_check374
Landthen_check374:
  br i1 %t816, label %Landthen_right372, label %Landthen_done373
Landthen_right372:
  ; apply Close (function)
  %t818 = call i8 @close_s12157(ptr %__parent_frame, i8 1)
  %t819 = icmp ne i8 %t818, 0
  br label %Landthen_merge375
Landthen_merge375:
  br label %Landthen_done373
Landthen_done373:
  %t820 = phi i1 [ false, %Landthen_check374 ], [ %t819, %Landthen_merge375 ]
  %t821 = zext i1 %t820 to i8
  %t822 = icmp ne i8 %t821, 0
  br label %Lorelse_merge376
Lorelse_merge376:
  br label %Lorelse_done368
Lorelse_done368:
  %t823 = phi i1 [ true, %Lorelse_check369 ], [ %t822, %Lorelse_merge376 ]
  %t824 = zext i1 %t823 to i8
  %t825 = icmp ne i8 %t824, 0
  br label %Lorelse_check379
Lorelse_check379:
  br i1 %t825, label %Lorelse_done378, label %Lorelse_right377
Lorelse_right377:
  %t826 = load {ptr, ptr}, ptr %name_s12164
  %t827 = getelementptr [2 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.828 = insertvalue {ptr, ptr} undef, ptr %t827, 0
  %fat.829 = insertvalue {ptr, ptr} %fat.data.828, ptr @.bnd25, 1
  %a.bounds.830 = extractvalue {ptr, ptr} %t826, 1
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
  %a.bounds.841 = extractvalue {ptr, ptr} %fat.829, 1
  %a1.first.addr.842 = getelementptr inbounds i32, ptr %a.bounds.841, i32 0
  %a1.first.843 = load i32, ptr %a1.first.addr.842
  %a1.last.addr.844 = getelementptr inbounds i32, ptr %a.bounds.841, i32 1
  %a1.last.845 = load i32, ptr %a1.last.addr.844
  %t846 = sext i32 %a1.first.843 to i64
  %t847 = sext i32 %a1.last.845 to i64
  %t848 = sub i64 %t847, %t846
  %t849 = add i64 %t848, 1
  %t850 = icmp sgt i64 %t846, %t847
  %t851 = select i1 %t850, i64 0, i64 %t849
  %t852 = icmp eq i64 %t840, %t851
  %a.data.853 = extractvalue {ptr, ptr} %t826, 0
  %a.data.854 = extractvalue {ptr, ptr} %fat.829, 0
  %t855 = icmp eq i64 %t840, 0
  %t856 = icmp eq i64 %t851, 0
  %t857 = and i1 %t855, %t856
  store i1 %t852, ptr %t858
  br i1 %t852, label %L380, label %L381
L380:
  %t859 = call i32 @memcmp (ptr %a.data.853, ptr %a.data.854, i64 %t840)
  %t860 = icmp eq i32 %t859, 0
  store i1 %t860, ptr %t858
  br label %L381
L381:
  %t861 = load i1, ptr %t858
  %t862 = or i1 %t857, %t861
  %t863 = zext i1 %t862 to i8
  %t864 = icmp ne i8 %t863, 0
  br label %Landthen_check384
Landthen_check384:
  br i1 %t864, label %Landthen_right382, label %Landthen_done383
Landthen_right382:
  ; apply Close (function)
  %t866 = call i8 @close_s12157(ptr %__parent_frame, i8 2)
  %t867 = icmp ne i8 %t866, 0
  br label %Landthen_merge385
Landthen_merge385:
  br label %Landthen_done383
Landthen_done383:
  %t868 = phi i1 [ false, %Landthen_check384 ], [ %t867, %Landthen_merge385 ]
  %t869 = zext i1 %t868 to i8
  %t870 = icmp ne i8 %t869, 0
  br label %Lorelse_merge386
Lorelse_merge386:
  br label %Lorelse_done378
Lorelse_done378:
  %t871 = phi i1 [ true, %Lorelse_check379 ], [ %t870, %Lorelse_merge386 ]
  %t872 = zext i1 %t871 to i8
  %t873 = icmp ne i8 %t872, 0
  br label %Lorelse_check389
Lorelse_check389:
  br i1 %t873, label %Lorelse_done388, label %Lorelse_right387
Lorelse_right387:
  %t874 = load {ptr, ptr}, ptr %name_s12164
  %t875 = getelementptr [6 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.876 = insertvalue {ptr, ptr} undef, ptr %t875, 0
  %fat.877 = insertvalue {ptr, ptr} %fat.data.876, ptr @.bnd26, 1
  %a.bounds.878 = extractvalue {ptr, ptr} %t874, 1
  %a1.first.addr.879 = getelementptr inbounds i32, ptr %a.bounds.878, i32 0
  %a1.first.880 = load i32, ptr %a1.first.addr.879
  %a1.last.addr.881 = getelementptr inbounds i32, ptr %a.bounds.878, i32 1
  %a1.last.882 = load i32, ptr %a1.last.addr.881
  %t883 = sext i32 %a1.first.880 to i64
  %t884 = sext i32 %a1.last.882 to i64
  %t885 = sub i64 %t884, %t883
  %t886 = add i64 %t885, 1
  %t887 = icmp sgt i64 %t883, %t884
  %t888 = select i1 %t887, i64 0, i64 %t886
  %a.bounds.889 = extractvalue {ptr, ptr} %fat.877, 1
  %a1.first.addr.890 = getelementptr inbounds i32, ptr %a.bounds.889, i32 0
  %a1.first.891 = load i32, ptr %a1.first.addr.890
  %a1.last.addr.892 = getelementptr inbounds i32, ptr %a.bounds.889, i32 1
  %a1.last.893 = load i32, ptr %a1.last.addr.892
  %t894 = sext i32 %a1.first.891 to i64
  %t895 = sext i32 %a1.last.893 to i64
  %t896 = sub i64 %t895, %t894
  %t897 = add i64 %t896, 1
  %t898 = icmp sgt i64 %t894, %t895
  %t899 = select i1 %t898, i64 0, i64 %t897
  %t900 = icmp eq i64 %t888, %t899
  %a.data.901 = extractvalue {ptr, ptr} %t874, 0
  %a.data.902 = extractvalue {ptr, ptr} %fat.877, 0
  %t903 = icmp eq i64 %t888, 0
  %t904 = icmp eq i64 %t899, 0
  %t905 = and i1 %t903, %t904
  store i1 %t900, ptr %t906
  br i1 %t900, label %L390, label %L391
L390:
  %t907 = call i32 @memcmp (ptr %a.data.901, ptr %a.data.902, i64 %t888)
  %t908 = icmp eq i32 %t907, 0
  store i1 %t908, ptr %t906
  br label %L391
L391:
  %t909 = load i1, ptr %t906
  %t910 = or i1 %t905, %t909
  %t911 = zext i1 %t910 to i8
  %t912 = icmp ne i8 %t911, 0
  br label %Landthen_check394
Landthen_check394:
  br i1 %t912, label %Landthen_right392, label %Landthen_done393
Landthen_right392:
  ; apply Close (function)
  %t914 = call i8 @close_s12157(ptr %__parent_frame, i8 3)
  %t915 = icmp ne i8 %t914, 0
  br label %Landthen_merge395
Landthen_merge395:
  br label %Landthen_done393
Landthen_done393:
  %t916 = phi i1 [ false, %Landthen_check394 ], [ %t915, %Landthen_merge395 ]
  %t917 = zext i1 %t916 to i8
  %t918 = icmp ne i8 %t917, 0
  br label %Lorelse_merge396
Lorelse_merge396:
  br label %Lorelse_done388
Lorelse_done388:
  %t919 = phi i1 [ true, %Lorelse_check389 ], [ %t918, %Lorelse_merge396 ]
  %t920 = zext i1 %t919 to i8
  %t921 = icmp ne i8 %t920, 0
  br label %Lorelse_check399
Lorelse_check399:
  br i1 %t921, label %Lorelse_done398, label %Lorelse_right397
Lorelse_right397:
  %t922 = load {ptr, ptr}, ptr %name_s12164
  %t923 = getelementptr [4 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.924 = insertvalue {ptr, ptr} undef, ptr %t923, 0
  %fat.925 = insertvalue {ptr, ptr} %fat.data.924, ptr @.bnd27, 1
  %a.bounds.926 = extractvalue {ptr, ptr} %t922, 1
  %a1.first.addr.927 = getelementptr inbounds i32, ptr %a.bounds.926, i32 0
  %a1.first.928 = load i32, ptr %a1.first.addr.927
  %a1.last.addr.929 = getelementptr inbounds i32, ptr %a.bounds.926, i32 1
  %a1.last.930 = load i32, ptr %a1.last.addr.929
  %t931 = sext i32 %a1.first.928 to i64
  %t932 = sext i32 %a1.last.930 to i64
  %t933 = sub i64 %t932, %t931
  %t934 = add i64 %t933, 1
  %t935 = icmp sgt i64 %t931, %t932
  %t936 = select i1 %t935, i64 0, i64 %t934
  %a.bounds.937 = extractvalue {ptr, ptr} %fat.925, 1
  %a1.first.addr.938 = getelementptr inbounds i32, ptr %a.bounds.937, i32 0
  %a1.first.939 = load i32, ptr %a1.first.addr.938
  %a1.last.addr.940 = getelementptr inbounds i32, ptr %a.bounds.937, i32 1
  %a1.last.941 = load i32, ptr %a1.last.addr.940
  %t942 = sext i32 %a1.first.939 to i64
  %t943 = sext i32 %a1.last.941 to i64
  %t944 = sub i64 %t943, %t942
  %t945 = add i64 %t944, 1
  %t946 = icmp sgt i64 %t942, %t943
  %t947 = select i1 %t946, i64 0, i64 %t945
  %t948 = icmp eq i64 %t936, %t947
  %a.data.949 = extractvalue {ptr, ptr} %t922, 0
  %a.data.950 = extractvalue {ptr, ptr} %fat.925, 0
  %t951 = icmp eq i64 %t936, 0
  %t952 = icmp eq i64 %t947, 0
  %t953 = and i1 %t951, %t952
  store i1 %t948, ptr %t954
  br i1 %t948, label %L400, label %L401
L400:
  %t955 = call i32 @memcmp (ptr %a.data.949, ptr %a.data.950, i64 %t936)
  %t956 = icmp eq i32 %t955, 0
  store i1 %t956, ptr %t954
  br label %L401
L401:
  %t957 = load i1, ptr %t954
  %t958 = or i1 %t953, %t957
  %t959 = zext i1 %t958 to i8
  %t960 = icmp ne i8 %t959, 0
  br label %Landthen_check404
Landthen_check404:
  br i1 %t960, label %Landthen_right402, label %Landthen_done403
Landthen_right402:
  ; apply Close (function)
  %t962 = call i8 @close_s12157(ptr %__parent_frame, i8 4)
  %t963 = icmp ne i8 %t962, 0
  br label %Landthen_merge405
Landthen_merge405:
  br label %Landthen_done403
Landthen_done403:
  %t964 = phi i1 [ false, %Landthen_check404 ], [ %t963, %Landthen_merge405 ]
  %t965 = zext i1 %t964 to i8
  %t966 = icmp ne i8 %t965, 0
  br label %Lorelse_merge406
Lorelse_merge406:
  br label %Lorelse_done398
Lorelse_done398:
  %t967 = phi i1 [ true, %Lorelse_check399 ], [ %t966, %Lorelse_merge406 ]
  %t968 = zext i1 %t967 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.969 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.969)  ; leaving every secondary stack master
  ret i8 %t968

  ; -- ELSIF #3
  ; [forum_bbcode.adb:117:10]
L360:
  %t970 = load i32, ptr %__frame.depth_s12148
  %t972 = icmp eq i32 %t970, 32
  %t973 = zext i1 %t972 to i8
  %t974 = icmp ne i8 %t973, 0
  br i1 %t974, label %L407, label %L408  ; ELSIF cond
L407:
  ; [forum_bbcode.adb:118:13]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.976 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.976)  ; leaving every secondary stack master
  ret i8 0

  ; -- ELSIF #4
  ; [forum_bbcode.adb:119:10]
L408:
  %t977 = load {ptr, ptr}, ptr %name_s12164
  %t978 = getelementptr [1 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.979 = insertvalue {ptr, ptr} undef, ptr %t978, 0
  %fat.980 = insertvalue {ptr, ptr} %fat.data.979, ptr @.bnd28, 1
  %a.bounds.981 = extractvalue {ptr, ptr} %t977, 1
  %a1.first.addr.982 = getelementptr inbounds i32, ptr %a.bounds.981, i32 0
  %a1.first.983 = load i32, ptr %a1.first.addr.982
  %a1.last.addr.984 = getelementptr inbounds i32, ptr %a.bounds.981, i32 1
  %a1.last.985 = load i32, ptr %a1.last.addr.984
  %t986 = sext i32 %a1.first.983 to i64
  %t987 = sext i32 %a1.last.985 to i64
  %t988 = sub i64 %t987, %t986
  %t989 = add i64 %t988, 1
  %t990 = icmp sgt i64 %t986, %t987
  %t991 = select i1 %t990, i64 0, i64 %t989
  %a.bounds.992 = extractvalue {ptr, ptr} %fat.980, 1
  %a1.first.addr.993 = getelementptr inbounds i32, ptr %a.bounds.992, i32 0
  %a1.first.994 = load i32, ptr %a1.first.addr.993
  %a1.last.addr.995 = getelementptr inbounds i32, ptr %a.bounds.992, i32 1
  %a1.last.996 = load i32, ptr %a1.last.addr.995
  %t997 = sext i32 %a1.first.994 to i64
  %t998 = sext i32 %a1.last.996 to i64
  %t999 = sub i64 %t998, %t997
  %t1000 = add i64 %t999, 1
  %t1001 = icmp sgt i64 %t997, %t998
  %t1002 = select i1 %t1001, i64 0, i64 %t1000
  %t1003 = icmp eq i64 %t991, %t1002
  %a.data.1004 = extractvalue {ptr, ptr} %t977, 0
  %a.data.1005 = extractvalue {ptr, ptr} %fat.980, 0
  %t1006 = icmp eq i64 %t991, 0
  %t1007 = icmp eq i64 %t1002, 0
  %t1008 = and i1 %t1006, %t1007
  store i1 %t1003, ptr %t1009
  br i1 %t1003, label %L409, label %L410
L409:
  %t1010 = call i32 @memcmp (ptr %a.data.1004, ptr %a.data.1005, i64 %t991)
  %t1011 = icmp eq i32 %t1010, 0
  store i1 %t1011, ptr %t1009
  br label %L410
L410:
  %t1012 = load i1, ptr %t1009
  %t1013 = or i1 %t1008, %t1012
  %t1014 = zext i1 %t1013 to i8
  %t1015 = icmp ne i8 %t1014, 0
  br i1 %t1015, label %L411, label %L412  ; ELSIF cond
L411:
  ; [forum_bbcode.adb:120:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1017 = getelementptr [8 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.1018 = insertvalue {ptr, ptr} undef, ptr %t1017, 0
  %fat.1019 = insertvalue {ptr, ptr} %fat.data.1018, ptr @.bnd29, 1
  call void @push_s12154(ptr %__parent_frame, i8 0, {ptr, ptr} %fat.1019)
  br label %L299

  ; -- ELSIF #5
  ; [forum_bbcode.adb:121:10]
L412:
  %t1020 = load {ptr, ptr}, ptr %name_s12164
  %t1021 = getelementptr [1 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.1022 = insertvalue {ptr, ptr} undef, ptr %t1021, 0
  %fat.1023 = insertvalue {ptr, ptr} %fat.data.1022, ptr @.bnd30, 1
  %a.bounds.1024 = extractvalue {ptr, ptr} %t1020, 1
  %a1.first.addr.1025 = getelementptr inbounds i32, ptr %a.bounds.1024, i32 0
  %a1.first.1026 = load i32, ptr %a1.first.addr.1025
  %a1.last.addr.1027 = getelementptr inbounds i32, ptr %a.bounds.1024, i32 1
  %a1.last.1028 = load i32, ptr %a1.last.addr.1027
  %t1029 = sext i32 %a1.first.1026 to i64
  %t1030 = sext i32 %a1.last.1028 to i64
  %t1031 = sub i64 %t1030, %t1029
  %t1032 = add i64 %t1031, 1
  %t1033 = icmp sgt i64 %t1029, %t1030
  %t1034 = select i1 %t1033, i64 0, i64 %t1032
  %a.bounds.1035 = extractvalue {ptr, ptr} %fat.1023, 1
  %a1.first.addr.1036 = getelementptr inbounds i32, ptr %a.bounds.1035, i32 0
  %a1.first.1037 = load i32, ptr %a1.first.addr.1036
  %a1.last.addr.1038 = getelementptr inbounds i32, ptr %a.bounds.1035, i32 1
  %a1.last.1039 = load i32, ptr %a1.last.addr.1038
  %t1040 = sext i32 %a1.first.1037 to i64
  %t1041 = sext i32 %a1.last.1039 to i64
  %t1042 = sub i64 %t1041, %t1040
  %t1043 = add i64 %t1042, 1
  %t1044 = icmp sgt i64 %t1040, %t1041
  %t1045 = select i1 %t1044, i64 0, i64 %t1043
  %t1046 = icmp eq i64 %t1034, %t1045
  %a.data.1047 = extractvalue {ptr, ptr} %t1020, 0
  %a.data.1048 = extractvalue {ptr, ptr} %fat.1023, 0
  %t1049 = icmp eq i64 %t1034, 0
  %t1050 = icmp eq i64 %t1045, 0
  %t1051 = and i1 %t1049, %t1050
  store i1 %t1046, ptr %t1052
  br i1 %t1046, label %L413, label %L414
L413:
  %t1053 = call i32 @memcmp (ptr %a.data.1047, ptr %a.data.1048, i64 %t1034)
  %t1054 = icmp eq i32 %t1053, 0
  store i1 %t1054, ptr %t1052
  br label %L414
L414:
  %t1055 = load i1, ptr %t1052
  %t1056 = or i1 %t1051, %t1055
  %t1057 = zext i1 %t1056 to i8
  %t1058 = icmp ne i8 %t1057, 0
  br i1 %t1058, label %L415, label %L416  ; ELSIF cond
L415:
  ; [forum_bbcode.adb:122:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1060 = getelementptr [4 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.1061 = insertvalue {ptr, ptr} undef, ptr %t1060, 0
  %fat.1062 = insertvalue {ptr, ptr} %fat.data.1061, ptr @.bnd31, 1
  call void @push_s12154(ptr %__parent_frame, i8 1, {ptr, ptr} %fat.1062)
  br label %L299

  ; -- ELSIF #6
  ; [forum_bbcode.adb:123:10]
L416:
  %t1063 = load {ptr, ptr}, ptr %name_s12164
  %t1064 = getelementptr [1 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.1065 = insertvalue {ptr, ptr} undef, ptr %t1064, 0
  %fat.1066 = insertvalue {ptr, ptr} %fat.data.1065, ptr @.bnd32, 1
  %a.bounds.1067 = extractvalue {ptr, ptr} %t1063, 1
  %a1.first.addr.1068 = getelementptr inbounds i32, ptr %a.bounds.1067, i32 0
  %a1.first.1069 = load i32, ptr %a1.first.addr.1068
  %a1.last.addr.1070 = getelementptr inbounds i32, ptr %a.bounds.1067, i32 1
  %a1.last.1071 = load i32, ptr %a1.last.addr.1070
  %t1072 = sext i32 %a1.first.1069 to i64
  %t1073 = sext i32 %a1.last.1071 to i64
  %t1074 = sub i64 %t1073, %t1072
  %t1075 = add i64 %t1074, 1
  %t1076 = icmp sgt i64 %t1072, %t1073
  %t1077 = select i1 %t1076, i64 0, i64 %t1075
  %a.bounds.1078 = extractvalue {ptr, ptr} %fat.1066, 1
  %a1.first.addr.1079 = getelementptr inbounds i32, ptr %a.bounds.1078, i32 0
  %a1.first.1080 = load i32, ptr %a1.first.addr.1079
  %a1.last.addr.1081 = getelementptr inbounds i32, ptr %a.bounds.1078, i32 1
  %a1.last.1082 = load i32, ptr %a1.last.addr.1081
  %t1083 = sext i32 %a1.first.1080 to i64
  %t1084 = sext i32 %a1.last.1082 to i64
  %t1085 = sub i64 %t1084, %t1083
  %t1086 = add i64 %t1085, 1
  %t1087 = icmp sgt i64 %t1083, %t1084
  %t1088 = select i1 %t1087, i64 0, i64 %t1086
  %t1089 = icmp eq i64 %t1077, %t1088
  %a.data.1090 = extractvalue {ptr, ptr} %t1063, 0
  %a.data.1091 = extractvalue {ptr, ptr} %fat.1066, 0
  %t1092 = icmp eq i64 %t1077, 0
  %t1093 = icmp eq i64 %t1088, 0
  %t1094 = and i1 %t1092, %t1093
  store i1 %t1089, ptr %t1095
  br i1 %t1089, label %L417, label %L418
L417:
  %t1096 = call i32 @memcmp (ptr %a.data.1090, ptr %a.data.1091, i64 %t1077)
  %t1097 = icmp eq i32 %t1096, 0
  store i1 %t1097, ptr %t1095
  br label %L418
L418:
  %t1098 = load i1, ptr %t1095
  %t1099 = or i1 %t1094, %t1098
  %t1100 = zext i1 %t1099 to i8
  %t1101 = icmp ne i8 %t1100, 0
  br i1 %t1101, label %L419, label %L420  ; ELSIF cond
L419:
  ; [forum_bbcode.adb:124:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1103 = getelementptr [3 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.1104 = insertvalue {ptr, ptr} undef, ptr %t1103, 0
  %fat.1105 = insertvalue {ptr, ptr} %fat.data.1104, ptr @.bnd33, 1
  call void @push_s12154(ptr %__parent_frame, i8 2, {ptr, ptr} %fat.1105)
  br label %L299

  ; -- ELSIF #7
  ; [forum_bbcode.adb:125:10]
L420:
  %t1106 = load {ptr, ptr}, ptr %name_s12164
  %t1107 = getelementptr [5 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.1108 = insertvalue {ptr, ptr} undef, ptr %t1107, 0
  %fat.1109 = insertvalue {ptr, ptr} %fat.data.1108, ptr @.bnd34, 1
  %a.bounds.1110 = extractvalue {ptr, ptr} %t1106, 1
  %a1.first.addr.1111 = getelementptr inbounds i32, ptr %a.bounds.1110, i32 0
  %a1.first.1112 = load i32, ptr %a1.first.addr.1111
  %a1.last.addr.1113 = getelementptr inbounds i32, ptr %a.bounds.1110, i32 1
  %a1.last.1114 = load i32, ptr %a1.last.addr.1113
  %t1115 = sext i32 %a1.first.1112 to i64
  %t1116 = sext i32 %a1.last.1114 to i64
  %t1117 = sub i64 %t1116, %t1115
  %t1118 = add i64 %t1117, 1
  %t1119 = icmp sgt i64 %t1115, %t1116
  %t1120 = select i1 %t1119, i64 0, i64 %t1118
  %a.bounds.1121 = extractvalue {ptr, ptr} %fat.1109, 1
  %a1.first.addr.1122 = getelementptr inbounds i32, ptr %a.bounds.1121, i32 0
  %a1.first.1123 = load i32, ptr %a1.first.addr.1122
  %a1.last.addr.1124 = getelementptr inbounds i32, ptr %a.bounds.1121, i32 1
  %a1.last.1125 = load i32, ptr %a1.last.addr.1124
  %t1126 = sext i32 %a1.first.1123 to i64
  %t1127 = sext i32 %a1.last.1125 to i64
  %t1128 = sub i64 %t1127, %t1126
  %t1129 = add i64 %t1128, 1
  %t1130 = icmp sgt i64 %t1126, %t1127
  %t1131 = select i1 %t1130, i64 0, i64 %t1129
  %t1132 = icmp eq i64 %t1120, %t1131
  %a.data.1133 = extractvalue {ptr, ptr} %t1106, 0
  %a.data.1134 = extractvalue {ptr, ptr} %fat.1109, 0
  %t1135 = icmp eq i64 %t1120, 0
  %t1136 = icmp eq i64 %t1131, 0
  %t1137 = and i1 %t1135, %t1136
  store i1 %t1132, ptr %t1138
  br i1 %t1132, label %L421, label %L422
L421:
  %t1139 = call i32 @memcmp (ptr %a.data.1133, ptr %a.data.1134, i64 %t1120)
  %t1140 = icmp eq i32 %t1139, 0
  store i1 %t1140, ptr %t1138
  br label %L422
L422:
  %t1141 = load i1, ptr %t1138
  %t1142 = or i1 %t1137, %t1141
  %t1143 = zext i1 %t1142 to i8
  %t1144 = icmp ne i8 %t1143, 0
  br i1 %t1144, label %L423, label %L424  ; ELSIF cond
L423:
  ; [forum_bbcode.adb:126:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1146 = getelementptr [58 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.1147 = insertvalue {ptr, ptr} undef, ptr %t1146, 0
  %fat.1148 = insertvalue {ptr, ptr} %fat.data.1147, ptr @.bnd35, 1
  call void @push_s12154(ptr %__parent_frame, i8 3, {ptr, ptr} %fat.1148)
  br label %L299

  ; -- ELSIF #8
  ; [forum_bbcode.adb:127:10]
L424:
  %t1149 = load {ptr, ptr}, ptr %head_s12167
  %t1150 = getelementptr [5 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.1151 = insertvalue {ptr, ptr} undef, ptr %t1150, 0
  %fat.1152 = insertvalue {ptr, ptr} %fat.data.1151, ptr @.bnd36, 1
  %a.bounds.1153 = extractvalue {ptr, ptr} %t1149, 1
  %a1.first.addr.1154 = getelementptr inbounds i32, ptr %a.bounds.1153, i32 0
  %a1.first.1155 = load i32, ptr %a1.first.addr.1154
  %a1.last.addr.1156 = getelementptr inbounds i32, ptr %a.bounds.1153, i32 1
  %a1.last.1157 = load i32, ptr %a1.last.addr.1156
  %t1158 = sext i32 %a1.first.1155 to i64
  %t1159 = sext i32 %a1.last.1157 to i64
  %t1160 = sub i64 %t1159, %t1158
  %t1161 = add i64 %t1160, 1
  %t1162 = icmp sgt i64 %t1158, %t1159
  %t1163 = select i1 %t1162, i64 0, i64 %t1161
  %a.bounds.1164 = extractvalue {ptr, ptr} %fat.1152, 1
  %a1.first.addr.1165 = getelementptr inbounds i32, ptr %a.bounds.1164, i32 0
  %a1.first.1166 = load i32, ptr %a1.first.addr.1165
  %a1.last.addr.1167 = getelementptr inbounds i32, ptr %a.bounds.1164, i32 1
  %a1.last.1168 = load i32, ptr %a1.last.addr.1167
  %t1169 = sext i32 %a1.first.1166 to i64
  %t1170 = sext i32 %a1.last.1168 to i64
  %t1171 = sub i64 %t1170, %t1169
  %t1172 = add i64 %t1171, 1
  %t1173 = icmp sgt i64 %t1169, %t1170
  %t1174 = select i1 %t1173, i64 0, i64 %t1172
  %t1175 = icmp eq i64 %t1163, %t1174
  %a.data.1176 = extractvalue {ptr, ptr} %t1149, 0
  %a.data.1177 = extractvalue {ptr, ptr} %fat.1152, 0
  %t1178 = icmp eq i64 %t1163, 0
  %t1179 = icmp eq i64 %t1174, 0
  %t1180 = and i1 %t1178, %t1179
  store i1 %t1175, ptr %t1181
  br i1 %t1175, label %L425, label %L426
L425:
  %t1182 = call i32 @memcmp (ptr %a.data.1176, ptr %a.data.1177, i64 %t1163)
  %t1183 = icmp eq i32 %t1182, 0
  store i1 %t1183, ptr %t1181
  br label %L426
L426:
  %t1184 = load i1, ptr %t1181
  %t1185 = or i1 %t1180, %t1184
  %t1186 = zext i1 %t1185 to i8
  %t1187 = icmp ne i8 %t1186, 0
  br label %Landthen_check429
Landthen_check429:
  br i1 %t1187, label %Landthen_right427, label %Landthen_done428
Landthen_right427:
  %t1189 = load {ptr, ptr}, ptr %value_s12166
  %a.bounds.1190 = extractvalue {ptr, ptr} %t1189, 1
  %a1.first.addr.1191 = getelementptr inbounds i32, ptr %a.bounds.1190, i32 0
  %a1.first.1192 = load i32, ptr %a1.first.addr.1191
  %a1.last.addr.1193 = getelementptr inbounds i32, ptr %a.bounds.1190, i32 1
  %a1.last.1194 = load i32, ptr %a1.last.addr.1193
  %t1195 = sext i32 %a1.first.1192 to i64
  %t1196 = sext i32 %a1.last.1194 to i64
  %t1197 = sub i64 %t1196, %t1195
  %t1198 = add i64 %t1197, 1
  %t1199 = icmp sgt i64 %t1195, %t1196
  %t1200 = select i1 %t1199, i64 0, i64 %t1198
  %t1201 = add i32 0, 1
  %t1202 = add i32 0, 64
  %t1203 = sext i32 %t1201 to i64
  %t1204 = sext i32 %t1202 to i64
  %t1205 = icmp sge i64 %t1200, %t1203
  %t1206 = icmp sle i64 %t1200, %t1204
  %t1207 = and i1 %t1205, %t1206
  %t1208 = zext i1 %t1207 to i8
  %t1209 = icmp ne i8 %t1208, 0
  br label %Landthen_merge430
Landthen_merge430:
  br label %Landthen_done428
Landthen_done428:
  %t1210 = phi i1 [ false, %Landthen_check429 ], [ %t1209, %Landthen_merge430 ]
  %t1211 = zext i1 %t1210 to i8
  %t1212 = icmp ne i8 %t1211, 0
  br i1 %t1212, label %L431, label %L432  ; ELSIF cond
L431:
  ; [forum_bbcode.adb:128:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1214 = getelementptr [23 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.1215 = insertvalue {ptr, ptr} undef, ptr %t1214, 0
  %fat.1216 = insertvalue {ptr, ptr} %fat.data.1215, ptr @.bnd37, 1
  ; apply Escaped (function)
  %t1217 = load {ptr, ptr}, ptr %value_s12166
  %t1219 = call {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %t1217, i8 0)
  %t1220 = getelementptr [36 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.1221 = insertvalue {ptr, ptr} undef, ptr %t1220, 0
  %fat.1222 = insertvalue {ptr, ptr} %fat.data.1221, ptr @.bnd38, 1
  %a.bounds.1223 = extractvalue {ptr, ptr} %fat.1216, 1
  %a1.first.addr.1224 = getelementptr inbounds i32, ptr %a.bounds.1223, i32 0
  %a1.first.1225 = load i32, ptr %a1.first.addr.1224
  %a1.last.addr.1226 = getelementptr inbounds i32, ptr %a.bounds.1223, i32 1
  %a1.last.1227 = load i32, ptr %a1.last.addr.1226
  %a.data.1228 = extractvalue {ptr, ptr} %fat.1216, 0
  %a.bounds.1229 = extractvalue {ptr, ptr} %t1219, 1
  %a1.first.addr.1230 = getelementptr inbounds i32, ptr %a.bounds.1229, i32 0
  %a1.first.1231 = load i32, ptr %a1.first.addr.1230
  %a1.last.addr.1232 = getelementptr inbounds i32, ptr %a.bounds.1229, i32 1
  %a1.last.1233 = load i32, ptr %a1.last.addr.1232
  %a.data.1234 = extractvalue {ptr, ptr} %t1219, 0
  %a.bounds.1235 = extractvalue {ptr, ptr} %fat.1222, 1
  %a1.first.addr.1236 = getelementptr inbounds i32, ptr %a.bounds.1235, i32 0
  %a1.first.1237 = load i32, ptr %a1.first.addr.1236
  %a1.last.addr.1238 = getelementptr inbounds i32, ptr %a.bounds.1235, i32 1
  %a1.last.1239 = load i32, ptr %a1.last.addr.1238
  %a.data.1240 = extractvalue {ptr, ptr} %fat.1222, 0
  %t1241 = sext i32 %a1.first.1225 to i64
  %t1242 = sext i32 %a1.last.1227 to i64
  %t1243 = sub i64 %t1242, %t1241
  %t1244 = add i64 %t1243, 1
  %t1245 = icmp sgt i64 %t1241, %t1242
  %t1246 = select i1 %t1245, i64 0, i64 %t1244
  %t1247 = sext i32 %a1.first.1231 to i64
  %t1248 = sext i32 %a1.last.1233 to i64
  %t1249 = sub i64 %t1248, %t1247
  %t1250 = add i64 %t1249, 1
  %t1251 = icmp sgt i64 %t1247, %t1248
  %t1252 = select i1 %t1251, i64 0, i64 %t1250
  %t1253 = add i64 %t1246, %t1252
  %t1254 = sext i32 %a1.first.1237 to i64
  %t1255 = sext i32 %a1.last.1239 to i64
  %t1256 = sub i64 %t1255, %t1254
  %t1257 = add i64 %t1256, 1
  %t1258 = icmp sgt i64 %t1254, %t1255
  %t1259 = select i1 %t1258, i64 0, i64 %t1257
  %t1260 = add i64 %t1253, %t1259
  %t1261 = icmp eq i64 %t1246, 0
  %t1262 = select i1 %t1261, i32 %a1.first.1231, i32 %a1.first.1225  ; result low (null-left → right's low)
  %t1263 = icmp eq i64 %t1253, 0
  %t1264 = select i1 %t1263, i32 %a1.first.1237, i32 %t1262  ; result low (null-left → right's low)
  %t1265 = sext i32 %t1264 to i64
  %t1266 = add i64 %t1265, %t1260
  %t1267 = sub i64 %t1266, 1  ; low + total_len - 1
  %t1268 = sext i32 %a1.last.1239 to i64
  %t1269 = select i1 %t1263, i64 %t1268, i64 %t1267  ; result high (null-left → right's high)
  %t1270 = icmp ne i64 %t1260, 0
  %t1272 = sext i32 2147483647 to i64
  %t1273 = icmp sgt i64 %t1269, %t1272
  %t1274 = and i1 %t1273, %t1270  ; upper-bound check (non-null result)
  br i1 %t1274, label %L433, label %L434, !prof !0
L433:
  br label %L268  ; catenation result upper bound exceeds index subtype
L434:
  %a.block.bytes.1275 = add i64 %t1260, 8  ; bounds and elements together
  %a.bounds.1276 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1275)
  %a.data.1277 = getelementptr i8, ptr %a.bounds.1276, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1277, ptr %a.data.1228, i64 %t1246, i1 false)
  %t1278 = getelementptr i8, ptr %a.data.1277, i64 %t1246
  call void @llvm.memcpy.p0.p0.i64(ptr %t1278, ptr %a.data.1234, i64 %t1252, i1 false)
  %t1279 = add i64 %t1246, %t1252  ; past operand 2
  %t1280 = getelementptr i8, ptr %a.data.1277, i64 %t1279
  call void @llvm.memcpy.p0.p0.i64(ptr %t1280, ptr %a.data.1240, i64 %t1259, i1 false)
  %t1281 = trunc i64 %t1269 to i32
  %a1.first.addr.1282 = getelementptr inbounds i32, ptr %a.bounds.1276, i32 0
  store i32 %t1264, ptr %a1.first.addr.1282
  %a1.last.addr.1283 = getelementptr inbounds i32, ptr %a.bounds.1276, i32 1
  store i32 %t1281, ptr %a1.last.addr.1283
  %fat.data.1284 = insertvalue {ptr, ptr} undef, ptr %a.data.1277, 0
  %fat.1285 = insertvalue {ptr, ptr} %fat.data.1284, ptr %a.bounds.1276, 1
  call void @push_s12154(ptr %__parent_frame, i8 3, {ptr, ptr} %fat.1285)
  br label %L299

  ; -- ELSIF #9
  ; [forum_bbcode.adb:129:10]
L432:
  %t1286 = load {ptr, ptr}, ptr %head_s12167
  %t1287 = getelementptr [3 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.1288 = insertvalue {ptr, ptr} undef, ptr %t1287, 0
  %fat.1289 = insertvalue {ptr, ptr} %fat.data.1288, ptr @.bnd39, 1
  %a.bounds.1290 = extractvalue {ptr, ptr} %t1286, 1
  %a1.first.addr.1291 = getelementptr inbounds i32, ptr %a.bounds.1290, i32 0
  %a1.first.1292 = load i32, ptr %a1.first.addr.1291
  %a1.last.addr.1293 = getelementptr inbounds i32, ptr %a.bounds.1290, i32 1
  %a1.last.1294 = load i32, ptr %a1.last.addr.1293
  %t1295 = sext i32 %a1.first.1292 to i64
  %t1296 = sext i32 %a1.last.1294 to i64
  %t1297 = sub i64 %t1296, %t1295
  %t1298 = add i64 %t1297, 1
  %t1299 = icmp sgt i64 %t1295, %t1296
  %t1300 = select i1 %t1299, i64 0, i64 %t1298
  %a.bounds.1301 = extractvalue {ptr, ptr} %fat.1289, 1
  %a1.first.addr.1302 = getelementptr inbounds i32, ptr %a.bounds.1301, i32 0
  %a1.first.1303 = load i32, ptr %a1.first.addr.1302
  %a1.last.addr.1304 = getelementptr inbounds i32, ptr %a.bounds.1301, i32 1
  %a1.last.1305 = load i32, ptr %a1.last.addr.1304
  %t1306 = sext i32 %a1.first.1303 to i64
  %t1307 = sext i32 %a1.last.1305 to i64
  %t1308 = sub i64 %t1307, %t1306
  %t1309 = add i64 %t1308, 1
  %t1310 = icmp sgt i64 %t1306, %t1307
  %t1311 = select i1 %t1310, i64 0, i64 %t1309
  %t1312 = icmp eq i64 %t1300, %t1311
  %a.data.1313 = extractvalue {ptr, ptr} %t1286, 0
  %a.data.1314 = extractvalue {ptr, ptr} %fat.1289, 0
  %t1315 = icmp eq i64 %t1300, 0
  %t1316 = icmp eq i64 %t1311, 0
  %t1317 = and i1 %t1315, %t1316
  store i1 %t1312, ptr %t1318
  br i1 %t1312, label %L435, label %L436
L435:
  %t1319 = call i32 @memcmp (ptr %a.data.1313, ptr %a.data.1314, i64 %t1300)
  %t1320 = icmp eq i32 %t1319, 0
  store i1 %t1320, ptr %t1318
  br label %L436
L436:
  %t1321 = load i1, ptr %t1318
  %t1322 = or i1 %t1317, %t1321
  %t1323 = zext i1 %t1322 to i8
  %t1324 = icmp ne i8 %t1323, 0
  br label %Landthen_check439
Landthen_check439:
  br i1 %t1324, label %Landthen_right437, label %Landthen_done438
Landthen_right437:
  ; apply Is_Web_Address (function)
  %t1325 = load {ptr, ptr}, ptr %value_s12166
  %t1326 = call i8 @forum_bbcode__is_web_address_s3862502820({ptr, ptr} %t1325)
  %t1327 = icmp ne i8 %t1326, 0
  br label %Landthen_merge440
Landthen_merge440:
  br label %Landthen_done438
Landthen_done438:
  %t1328 = phi i1 [ false, %Landthen_check439 ], [ %t1327, %Landthen_merge440 ]
  %t1329 = zext i1 %t1328 to i8
  %t1330 = icmp ne i8 %t1329, 0
  br i1 %t1330, label %L441, label %L442  ; ELSIF cond
L441:
  ; [forum_bbcode.adb:130:13]
  ; CALL Push
  ; apply Push (procedure)
  %t1332 = getelementptr [9 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.1333 = insertvalue {ptr, ptr} undef, ptr %t1332, 0
  %fat.1334 = insertvalue {ptr, ptr} %fat.data.1333, ptr @.bnd40, 1
  ; apply Escaped (function)
  %t1335 = load {ptr, ptr}, ptr %value_s12166
  %t1337 = call {ptr, ptr} @forum_bbcode__escaped_s2889411810({ptr, ptr} %t1335, i8 0)
  %t1338 = getelementptr [21 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.1339 = insertvalue {ptr, ptr} undef, ptr %t1338, 0
  %fat.1340 = insertvalue {ptr, ptr} %fat.data.1339, ptr @.bnd41, 1
  %a.bounds.1341 = extractvalue {ptr, ptr} %fat.1334, 1
  %a1.first.addr.1342 = getelementptr inbounds i32, ptr %a.bounds.1341, i32 0
  %a1.first.1343 = load i32, ptr %a1.first.addr.1342
  %a1.last.addr.1344 = getelementptr inbounds i32, ptr %a.bounds.1341, i32 1
  %a1.last.1345 = load i32, ptr %a1.last.addr.1344
  %a.data.1346 = extractvalue {ptr, ptr} %fat.1334, 0
  %a.bounds.1347 = extractvalue {ptr, ptr} %t1337, 1
  %a1.first.addr.1348 = getelementptr inbounds i32, ptr %a.bounds.1347, i32 0
  %a1.first.1349 = load i32, ptr %a1.first.addr.1348
  %a1.last.addr.1350 = getelementptr inbounds i32, ptr %a.bounds.1347, i32 1
  %a1.last.1351 = load i32, ptr %a1.last.addr.1350
  %a.data.1352 = extractvalue {ptr, ptr} %t1337, 0
  %a.bounds.1353 = extractvalue {ptr, ptr} %fat.1340, 1
  %a1.first.addr.1354 = getelementptr inbounds i32, ptr %a.bounds.1353, i32 0
  %a1.first.1355 = load i32, ptr %a1.first.addr.1354
  %a1.last.addr.1356 = getelementptr inbounds i32, ptr %a.bounds.1353, i32 1
  %a1.last.1357 = load i32, ptr %a1.last.addr.1356
  %a.data.1358 = extractvalue {ptr, ptr} %fat.1340, 0
  %t1359 = sext i32 %a1.first.1343 to i64
  %t1360 = sext i32 %a1.last.1345 to i64
  %t1361 = sub i64 %t1360, %t1359
  %t1362 = add i64 %t1361, 1
  %t1363 = icmp sgt i64 %t1359, %t1360
  %t1364 = select i1 %t1363, i64 0, i64 %t1362
  %t1365 = sext i32 %a1.first.1349 to i64
  %t1366 = sext i32 %a1.last.1351 to i64
  %t1367 = sub i64 %t1366, %t1365
  %t1368 = add i64 %t1367, 1
  %t1369 = icmp sgt i64 %t1365, %t1366
  %t1370 = select i1 %t1369, i64 0, i64 %t1368
  %t1371 = add i64 %t1364, %t1370
  %t1372 = sext i32 %a1.first.1355 to i64
  %t1373 = sext i32 %a1.last.1357 to i64
  %t1374 = sub i64 %t1373, %t1372
  %t1375 = add i64 %t1374, 1
  %t1376 = icmp sgt i64 %t1372, %t1373
  %t1377 = select i1 %t1376, i64 0, i64 %t1375
  %t1378 = add i64 %t1371, %t1377
  %t1379 = icmp eq i64 %t1364, 0
  %t1380 = select i1 %t1379, i32 %a1.first.1349, i32 %a1.first.1343  ; result low (null-left → right's low)
  %t1381 = icmp eq i64 %t1371, 0
  %t1382 = select i1 %t1381, i32 %a1.first.1355, i32 %t1380  ; result low (null-left → right's low)
  %t1383 = sext i32 %t1382 to i64
  %t1384 = add i64 %t1383, %t1378
  %t1385 = sub i64 %t1384, 1  ; low + total_len - 1
  %t1386 = sext i32 %a1.last.1357 to i64
  %t1387 = select i1 %t1381, i64 %t1386, i64 %t1385  ; result high (null-left → right's high)
  %t1388 = icmp ne i64 %t1378, 0
  %t1390 = sext i32 2147483647 to i64
  %t1391 = icmp sgt i64 %t1387, %t1390
  %t1392 = and i1 %t1391, %t1388  ; upper-bound check (non-null result)
  br i1 %t1392, label %L443, label %L444, !prof !0
L443:
  br label %L268  ; catenation result upper bound exceeds index subtype
L444:
  %a.block.bytes.1393 = add i64 %t1378, 8  ; bounds and elements together
  %a.bounds.1394 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.1393)
  %a.data.1395 = getelementptr i8, ptr %a.bounds.1394, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.1395, ptr %a.data.1346, i64 %t1364, i1 false)
  %t1396 = getelementptr i8, ptr %a.data.1395, i64 %t1364
  call void @llvm.memcpy.p0.p0.i64(ptr %t1396, ptr %a.data.1352, i64 %t1370, i1 false)
  %t1397 = add i64 %t1364, %t1370  ; past operand 2
  %t1398 = getelementptr i8, ptr %a.data.1395, i64 %t1397
  call void @llvm.memcpy.p0.p0.i64(ptr %t1398, ptr %a.data.1358, i64 %t1377, i1 false)
  %t1399 = trunc i64 %t1387 to i32
  %a1.first.addr.1400 = getelementptr inbounds i32, ptr %a.bounds.1394, i32 0
  store i32 %t1382, ptr %a1.first.addr.1400
  %a1.last.addr.1401 = getelementptr inbounds i32, ptr %a.bounds.1394, i32 1
  store i32 %t1399, ptr %a1.last.addr.1401
  %fat.data.1402 = insertvalue {ptr, ptr} undef, ptr %a.data.1395, 0
  %fat.1403 = insertvalue {ptr, ptr} %fat.data.1402, ptr %a.bounds.1394, 1
  call void @push_s12154(ptr %__parent_frame, i8 4, {ptr, ptr} %fat.1403)
  br label %L299
L442:
  ; -- ELSE branch
  ; [forum_bbcode.adb:132:13]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.1405 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1405)  ; leaving every secondary stack master
  ret i8 0
  ; -- END IF
L299:
  ; [forum_bbcode.adb:134:10]
  ; RETURN from Took_Tag
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.1407 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1407)  ; leaving every secondary stack master
  ret i8 1
}


; ============================================================
; FUNCTION Close (nested)
  ; [forum_bbcode.adb:74:7]
; ============================================================
define internal i8 @close_s12157(ptr %__parent_frame, i8 %p0) {
entry:
  %tag_s12158 = alloca i8
  %level_s12159 = alloca i32  ; loop parameter
  %inner_s12160 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L446, label %L445, !prof !1  ; stack extent probe
L445:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L446
L446:
  %__frame.result_s12146 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.open_s12147 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.depth_s12148 = getelementptr i8, ptr %__parent_frame, i64 72
  store i8 %p0, ptr %tag_s12158
  ; [forum_bbcode.adb:75:10]
  ; FOR Level IN REVERSE ... LOOP
  ; -- storage for loop parameter Level
  ; -- compute range bounds
  %t5 = add i32 0, 1
  %t6 = load i32, ptr %__frame.depth_s12148
  ; -- loop.entry: no iteration at all if the range is null
  %Level.range.null = icmp sgt i32 %t5, %t6
  br i1 %Level.range.null, label %L450, label %L447, !prof !5  ; -> loop.exit / loop.init
L447:
  store i32 %t6, ptr %level_s12159
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L448
L448:
  %t9 = load i32, ptr %level_s12159
  ; [forum_bbcode.adb:76:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Open (symbol)
  %t11 = load i32, ptr %level_s12159, !range !8
  %index.below.first = icmp slt i32 %t11, 1
  %index.above.last = icmp sgt i32 %t11, 32
  %t14 = or i1 %index.below.first, %index.above.last
  br i1 %t14, label %L452, label %L453, !prof !0
L452:
  br label %L454
L454:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index check failed
  unreachable
L453:
  %t16 = zext i32 %t11 to i64
  %elt.offset = sub nsw i64 %t16, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %__frame.open_s12147, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t20 = load i8, ptr %tag_s12158, !range !10
  %t21 = icmp eq i8 %a.elt, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L455, label %L456  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L455:
  ; [forum_bbcode.adb:77:16]
  ; FOR Inner IN REVERSE ... LOOP
  ; -- storage for loop parameter Inner
  ; -- compute range bounds
  %t24 = load i32, ptr %level_s12159, !range !8
  %t25 = load i32, ptr %__frame.depth_s12148
  ; -- loop.entry: no iteration at all if the range is null
  %Inner.range.null = icmp sgt i32 %t24, %t25
  br i1 %Inner.range.null, label %L460, label %L457, !prof !5  ; -> loop.exit / loop.init
L457:
  store i32 %t25, ptr %inner_s12160
  %iteration.mark.27 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L458
L458:
  %t28 = load i32, ptr %inner_s12160
  ; [forum_bbcode.adb:78:19]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Closing_Html (symbol)
  ; apply Open (symbol)
  %t32 = load i32, ptr %inner_s12160, !range !8
  %index.below.first.33 = icmp slt i32 %t32, 1
  %index.above.last.34 = icmp sgt i32 %t32, 32
  %t35 = or i1 %index.below.first.33, %index.above.last.34
  br i1 %t35, label %L461, label %L462, !prof !0
L461:
  br label %L454  ; index check failed
L462:
  %t36 = zext i32 %t32 to i64
  %elt.offset.37 = sub nsw i64 %t36, 1  ; index - A'FIRST
  %a.elt.addr.38 = getelementptr inbounds i8, ptr %__frame.open_s12147, i64 %elt.offset.37  ; &A (I)
  %a.elt.39 = load i8, ptr %a.elt.addr.38  ; A (I)
  %t40 = sext i8 %a.elt.39 to i32
  %t41 = zext i32 %t40 to i64
  %a.elt.addr.42 = getelementptr inbounds [24 x i8], ptr @forum_bbcode__closing_html, i64 %t41  ; &A (I) (composite component)
  call void @sparrow__strings__append_s2483277851(ptr %__frame.result_s12146, ptr %a.elt.addr.42)
  br label %L459
L459:
  %Inner.at.last = icmp eq i32 %t28, %t24
  br i1 %Inner.at.last, label %L460, label %L463  ; -> loop.exit / loop.inc
L463:
  %t44 = sub nsw i32 %t28, 1
  store i32 %t44, ptr %inner_s12160
  br label %L458
L460:
  ; [forum_bbcode.adb:80:16]
  ; ASSIGN Depth :=
  %t45 = load i32, ptr %level_s12159, !range !8
  %t46 = add i32 0, 1
  %t48 = sub nsw i32 %t45, %t46  ; wrapping here is erroneous or impossible
  %t52 = icmp sge i32 %t48, 0
  %t53 = icmp sle i32 %t48, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L465, label %L464, !prof !1
L464:
  br label %L454  ; bound check
L465:
  store i32 %t48, ptr %__frame.depth_s12148  ; assignment
  ; [forum_bbcode.adb:81:16]
  ; RETURN from Close
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L456:
  br label %L451
  ; -- END IF
L451:
  br label %L449
L449:
  %Level.at.last = icmp eq i32 %t9, %t5
  br i1 %Level.at.last, label %L450, label %L466  ; -> loop.exit / loop.inc
L466:
  %t57 = sub nsw i32 %t9, 1
  store i32 %t57, ptr %level_s12159
  br label %L448
L450:
  ; [forum_bbcode.adb:84:10]
  ; RETURN from Close
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; PROCEDURE Push (nested)
  ; [forum_bbcode.adb:67:7]
; ============================================================
define internal void @push_s12154(ptr %__parent_frame, i8 %p0, {ptr, ptr} %p1) {
entry:
  %tag_s12155 = alloca i8
  %html_s12156 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L468, label %L467, !prof !1  ; stack extent probe
L467:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L468
L468:
  %__frame.result_s12146 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.open_s12147 = getelementptr i8, ptr %__parent_frame, i64 40
  %__frame.depth_s12148 = getelementptr i8, ptr %__parent_frame, i64 72
  store i8 %p0, ptr %tag_s12155
  store {ptr, ptr} %p1, ptr %html_s12156
  ; [forum_bbcode.adb:68:10]
  ; ASSIGN Depth :=
  %t5 = load i32, ptr %__frame.depth_s12148
  %t6 = add i32 0, 1
  %t8 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t5, i32 %t6)
  %t9 = extractvalue {i32, i1} %t8, 0
  %t10 = extractvalue {i32, i1} %t8, 1
  br i1 %t10, label %L469, label %L470, !prof !0
L469:
  br label %L471
L471:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; arithmetic overflow
  unreachable
L470:
  %t15 = icmp sge i32 %t9, 0
  %t16 = icmp sle i32 %t9, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L473, label %L472, !prof !1
L472:
  br label %L471  ; bound check
L473:
  store i32 %t9, ptr %__frame.depth_s12148  ; assignment
  ; [forum_bbcode.adb:69:10]
  ; ASSIGN indexed/slice :=
  %t19 = load i32, ptr %__frame.depth_s12148
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 32
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L474, label %L475, !prof !0
L474:
  br label %L471  ; index check failed
L475:
  %t23 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t23, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %__frame.open_s12147, i64 %elt.offset  ; &A (I)
  %t26 = load i8, ptr %tag_s12155, !range !10
  ; bound check omitted: the operands confine the value to Kind
  store i8 %t26, ptr %a.elt.addr  ; assignment
  ; [forum_bbcode.adb:70:10]
  ; CALL Append
  ; apply Append (procedure)
  %t28 = load {ptr, ptr}, ptr %html_s12156
  call void @sparrow__strings__append_s2452381181(ptr %__frame.result_s12146, {ptr, ptr} %t28)
  ret void
}


; ============================================================
; FUNCTION Find (nested)
  ; [forum_bbcode.adb:61:7]
; ============================================================
define internal i32 @find_s12150(ptr %__parent_frame, {ptr, ptr} %p0, i32 %p1) {
entry:
  %closing_s12151 = alloca {ptr, ptr}
  %from_s12152 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %lower_s12153 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.107 = alloca [2 x i32]  ; bounds for 1 dims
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
  %__frame.source_s12145 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %closing_s12151
  store i32 %p1, ptr %from_s12152
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [forum_bbcode.adb:62:10]
  ; CONST Lower : {ptr, ptr}
  %t7 = load i32, ptr %from_s12152, !range !9
  %t9 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp slt i32 %t7, 1
  %t16 = icmp sgt i32 %a1.last, 2147483647
  %t17 = or i1 %t15, %t16
  %t18 = icmp sle i32 %t7, %a1.last
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L478, label %L479, !prof !0
L478:
  br label %L480
L480:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; index range not compatible with index subtype
  unreachable
L479:
  ; apply To_Lower (function)
  ; apply Source (symbol)
  %t21 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.data = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.23 = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = load i32, ptr %from_s12152, !range !9
  %t30 = load {ptr, ptr}, ptr %__frame.source_s12145
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = icmp slt i32 %t28, %a1.first
  %t35 = icmp sgt i32 %t28, %a1.last.27
  %t36 = or i1 %t34, %t35
  %t37 = icmp slt i32 %a1.last.33, %a1.first
  %t38 = or i1 %t36, %t37
  %t39 = icmp sgt i32 %a1.last.33, %a1.last.27
  %t40 = or i1 %t38, %t39
  %t41 = icmp sle i32 %t28, %a1.last.33
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L481, label %L482, !prof !0
L481:
  br label %L480  ; slice bound outside array
L482:
  %t43 = sub i32 %t28, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t43  ; &A (slice'FIRST)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t28, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.33, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t50 = call {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %fat)
  %t51 = sext i32 %t7 to i64
  %t52 = sext i32 %a1.last to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %a.bounds.57 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = sext i32 %a1.first.59 to i64
  %t63 = sext i32 %a1.last.61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = sext i32 %a1.first.69 to i64
  %t73 = sext i32 %a1.last.71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = sext i32 %t7 to i64
  %t79 = sext i32 %a1.last to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = icmp ne i64 %t77, 0
  %t85 = icmp ne i64 %t56, 0
  %t86 = or i1 %t84, %t85
  %t87 = icmp ne i64 %t67, %t83
  %t88 = and i1 %t87, %t86
  br i1 %t88, label %L483, label %L484, !prof !0
L483:
  br label %L480  ; length check failed
L484:
  %a.data.89 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds.90 = extractvalue {ptr, ptr} %t50, 1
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
  %stack.now.101 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.102 = ptrtoint ptr %stack.now.101 to i64
  %frame.reaches = sub i64 %stack.now.addr.102, %t100  ; where this frame reaches
  %stack.floor.104 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.105 = icmp ugt i64 %frame.reaches, %stack.floor.104
  br i1 %stack.fits.105, label %L486, label %L485, !prof !1  ; stack extent probe
L485:
  call void @__ada_stack_check(i64 %t100)  ; storage exhaustion check
  br label %L486
L486:
  %t106 = alloca i8, i64 %t100, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t106)
  call void @llvm.memcpy.p0.p0.i64(ptr %t106, ptr %a.data.89, i64 %t100, i1 false)
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.slot.107, i32 0
  store i32 %t7, ptr %a1.first.addr.108
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.slot.107, i32 1
  store i32 %a1.last, ptr %a1.last.addr.109
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %t106, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr %a.bounds.slot.107, 1
  store {ptr, ptr} %fat.111, ptr %lower_s12153
  ; [forum_bbcode.adb:64:10]
  ; RETURN from Find
  ; apply Index (function)
  %t112 = load {ptr, ptr}, ptr %lower_s12153
  %t113 = load {ptr, ptr}, ptr %closing_s12151
  %t115 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t112, {ptr, ptr} %t113, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i32 %t115
}


; Package body elaboration
define void @forum_bbcode___elab() personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t19 = alloca ptr  ; anonymous object
  store ptr null, ptr %t19
  %t29 = alloca ptr  ; anonymous object
  store ptr null, ptr %t29
  %t39 = alloca ptr  ; anonymous object
  store ptr null, ptr %t39
  %t49 = alloca ptr  ; anonymous object
  store ptr null, ptr %t49
  %t59 = alloca ptr  ; anonymous object
  store ptr null, ptr %t59
  %t62 = alloca i32  ; finalization cursor
  %t64 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L488, label %L487, !prof !1  ; stack extent probe
L487:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L488
L488:
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L489
L491:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L490
L489:
  ; elaborate Closing_Html
  %t10 = getelementptr i8, ptr @forum_bbcode__closing_html, i64 0
  ; apply To_Str_Unbound (function)
  %t11 = getelementptr [9 x i8], ptr @.str41, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd42, 1
  %t14 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t14, label %L494, label %L493, !prof !1
L493:
  %t15 = ptrtoint ptr @__exc.program_error to i64
  %t16 = inttoptr i64 %t15 to ptr
  store ptr %t16, ptr @__current_exception  ; subprogram body not yet elaborated
  %t17 = load ptr, ptr @__pending_detail
  store ptr %t17, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L491
L494:
  %t18 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat)
          to label %L495 unwind label %L492
L495:
  store ptr %t18, ptr %t19
  store i32 1, ptr %t5
  %t20 = getelementptr i8, ptr %t10, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t20, ptr %t18, i64 24, i1 false)
  store ptr null, ptr %t19
  store i32 0, ptr %t5
  ; apply To_Str_Unbound (function)
  %t21 = getelementptr [5 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd43, 1
  %t24 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t24, label %L497, label %L496, !prof !1
L496:
  %t25 = ptrtoint ptr @__exc.program_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; subprogram body not yet elaborated
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L491
L497:
  %t28 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.23)
          to label %L498 unwind label %L492
L498:
  store ptr %t28, ptr %t29
  store i32 1, ptr %t5
  %t30 = getelementptr i8, ptr %t10, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %t30, ptr %t28, i64 24, i1 false)
  store ptr null, ptr %t29
  store i32 0, ptr %t5
  ; apply To_Str_Unbound (function)
  %t31 = getelementptr [4 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.32 = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat.33 = insertvalue {ptr, ptr} %fat.data.32, ptr @.bnd44, 1
  %t34 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t34, label %L500, label %L499, !prof !1
L499:
  %t35 = ptrtoint ptr @__exc.program_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; subprogram body not yet elaborated
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L491
L500:
  %t38 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.33)
          to label %L501 unwind label %L492
L501:
  store ptr %t38, ptr %t39
  store i32 1, ptr %t5
  %t40 = getelementptr i8, ptr %t10, i64 48
  call void @llvm.memcpy.p0.p0.i64(ptr %t40, ptr %t38, i64 24, i1 false)
  store ptr null, ptr %t39
  store i32 0, ptr %t5
  ; apply To_Str_Unbound (function)
  %t41 = getelementptr [6 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd45, 1
  %t44 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t44, label %L503, label %L502, !prof !1
L502:
  %t45 = ptrtoint ptr @__exc.program_error to i64
  %t46 = inttoptr i64 %t45 to ptr
  store ptr %t46, ptr @__current_exception  ; subprogram body not yet elaborated
  %t47 = load ptr, ptr @__pending_detail
  store ptr %t47, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L491
L503:
  %t48 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.43)
          to label %L504 unwind label %L492
L504:
  store ptr %t48, ptr %t49
  store i32 1, ptr %t5
  %t50 = getelementptr i8, ptr %t10, i64 72
  call void @llvm.memcpy.p0.p0.i64(ptr %t50, ptr %t48, i64 24, i1 false)
  store ptr null, ptr %t49
  store i32 0, ptr %t5
  ; apply To_Str_Unbound (function)
  %t51 = getelementptr [4 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd46, 1
  %t54 = load i1, ptr @sparrow.elab  ; access-before-elaboration flag of Sparrow
  br i1 %t54, label %L506, label %L505, !prof !1
L505:
  %t55 = ptrtoint ptr @__exc.program_error to i64
  %t56 = inttoptr i64 %t55 to ptr
  store ptr %t56, ptr @__current_exception  ; subprogram body not yet elaborated
  %t57 = load ptr, ptr @__pending_detail
  store ptr %t57, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L491
L506:
  %t58 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.53)
          to label %L507 unwind label %L492
L507:
  store ptr %t58, ptr %t59
  store i32 1, ptr %t5
  %t60 = getelementptr i8, ptr %t10, i64 96
  call void @llvm.memcpy.p0.p0.i64(ptr %t60, ptr %t58, i64 24, i1 false)
  store ptr null, ptr %t59
  store i32 0, ptr %t5
  br label %L508
L492:
  %t61 = landingpad { ptr, i32 }
          cleanup
  br label %L491
L490:
  call void @__ada_reraise()
  unreachable
L508:
  store i32 0, ptr %t62
  %t63 = call ptr @__ada_master_current()
  store ptr %t63, ptr %t64
  br label %L509
L511:
  %t65 = load ptr, ptr %t64
  call void @__ada_master_unwind(ptr %t65)
  br label %L510
L509:
  ; controlled Closing_Html
  br label %L513
L510:
  call void @__ada_reraise()
  unreachable
L513:
  store i1 true, ptr @forum_bbcode__to_html_s2479921647.elab  ; To_Html body elaborated
  store i1 true, ptr @forum_bbcode.elab  ; Forum_BBCode body elaborated
  ret void
}


define void @forum_bbcode___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  %t11 = alloca i64  ; element index
  store i32 1, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L514
L516:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L515
L514:
  br label %L518
L518:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L519 [ i32 1, label %L520 ]
L520:
  store i32 0, ptr %t1
  %t12 = sub i64 5, 1
  %t13 = icmp eq i64 5, 0
  br i1 %t13, label %L524, label %L521, !prof !5  ; -> loop.exit / loop.init
L521:
  store i64 %t12, ptr %t11
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L522
L522:
  %t15 = load i64, ptr %t11
  %t16 = mul i64 %t15, 24
  %t17 = getelementptr i8, ptr @forum_bbcode__closing_html, i64 %t16
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t17)
          to label %L525 unwind label %L517
L525:
  br label %L523
L523:
  %t18 = icmp eq i64 %t15, 0
  br i1 %t18, label %L524, label %L526  ; -> loop.exit / loop.inc
L526:
  %t19 = sub nuw i64 %t15, 1
  store i64 %t19, ptr %t11
  br label %L522
L524:
  br label %L518
L517:
  %t20 = landingpad { ptr, i32 }
          cleanup
  br label %L516
L515:
  store i8 1, ptr @__finalize_failed
  br label %L518
L519:
  %t21 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L527, label %L528, !prof !0
L527:
  br label %L529
L529:
  %t23 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t23)  ; a Finalize propagated an exception
  unreachable
L528:
  ret void
}

; String constants
@forum_bbcode.elab = linkonce_odr global i1 false
@forum_bbcode__to_html_s2479921647.elab = linkonce_odr global i1 false
@forum_bbcode__escaped_s2889411810.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [5 x i8] c"&amp;", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [4 x i8] c"&lt;", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [4 x i8] c"&gt;", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [6 x i8] c"&quot;", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [5 x i8] c"&#39;", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [4 x i8] c"<br>", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@forum_bbcode__is_web_address_s3862502820.elab = linkonce_odr global i1 false
@.str8 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@forum_bbcode__without_quotes_s2511072277.elab = linkonce_odr global i1 false
@find_s12150.elab = linkonce_odr global i1 false
@push_s12154.elab = linkonce_odr global i1 false
@close_s12157.elab = linkonce_odr global i1 false
@took_tag_s12161.elab = linkonce_odr global i1 false
@.str10 = private unnamed_addr constant [1 x i8] c"]", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [4 x i8] c"code", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [7 x i8] c"[/code]", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [56 x i8] c"<div class=\22genmed\22><b>Code:</b></div><pre class=\22code\22>", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 56]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [6 x i8] c"</pre>", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [6 x i8] c"[/url]", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [9 x i8] c"<a href=\22", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [21 x i8] c"\22 rel=\22nofollow ugc\22>", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [4 x i8] c"</a>", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [2 x i8] c"/b", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [2 x i8] c"/i", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [2 x i8] c"/u", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [6 x i8] c"/quote", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [4 x i8] c"/url", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [1 x i8] c"b", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [8 x i8] c"<strong>", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [1 x i8] c"i", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [4 x i8] c"<em>", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [1 x i8] c"u", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [3 x i8] c"<u>", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [5 x i8] c"quote", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [58 x i8] c"<div class=\22genmed\22><b>Quote:</b></div><div class=\22quote\22>", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 58]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [5 x i8] c"quote", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [23 x i8] c"<div class=\22genmed\22><b>", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 23]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [36 x i8] c" wrote:</b></div><div class=\22quote\22>", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 36]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [3 x i8] c"url", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [9 x i8] c"<a href=\22", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [21 x i8] c"\22 rel=\22nofollow ugc\22>", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [9 x i8] c"</strong>", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@sparrow.elab = linkonce_odr global i1 false
@.str42 = private unnamed_addr constant [5 x i8] c"</em>", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [4 x i8] c"</u>", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [6 x i8] c"</div>", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [4 x i8] c"</a>", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L921, label %L920, !prof !1  ; stack extent probe
L920:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L921
L921:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L923, label %L922, !prof !1
L922:
  br label %L924
L924:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L923:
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
  br label %L937
L939:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L938
L937:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L941 unwind label %L940
L941:
  br label %L942
L940:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L939
L938:
  store i8 1, ptr @__finalize_failed
  br label %L942
L942:
  ret void
}

declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 2}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 5}
!11 = !{i8 0, i8 3}
