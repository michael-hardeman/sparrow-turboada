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
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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
@__exc.sparrow__client__request_error = linkonce_odr constant [29 x i8] c"SPARROW.CLIENT.REQUEST_ERROR\00"
@__exc.sparrow__s3__s3_error = linkonce_odr constant [20 x i8] c"SPARROW.S3.S3_ERROR\00"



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
declare {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr}, i8)
declare {ptr, ptr} @sparrow__s3__signatures__amz_date_s3849867844(i64)
declare {ptr, ptr} @sparrow__s3__signatures__payload_hash_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__s3__signatures__signed_headers_s2511072277({ptr, ptr})
declare {ptr, ptr} @sparrow__s3__signatures__canonical_request_s3907317785({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__s3__signatures__signature_s3907317785({ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__s3__signatures__scope_s3081327883({ptr, ptr}, {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__times__to_seconds_s4180690285(i64)
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)
declare i192 @sparrow__times__rfc3339_s3411323312(i64)
declare void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i232 @sparrow__times__http_date_s3849867844(i64)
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

  ; [sparrow-s3.adb:9:4]
  ; CONST Service : {ptr, ptr}
@sparrow__s3__service.data = linkonce_odr constant [2 x i8] c"s3"
@sparrow__s3__service.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 2 }
@sparrow__s3__service = linkonce_odr constant {ptr, ptr} { ptr @sparrow__s3__service.data, ptr @sparrow__s3__service.bounds }

; ============================================================
; FUNCTION Now
  ; [sparrow-s3.adb:11:4]
; ============================================================
define i64 @sparrow__s3__now_s3240360202() inlinehint {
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
  ; [sparrow-s3.adb:11:66]
  ; RETURN from Now
  ; apply Unix_Seconds (type conversion)
  %t5 = call i64 @sparrow__os__unix_seconds_s2187272380()
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ; bound check omitted: the operands confine the value to Unix_Seconds
  ret i64 %t5
}


; ============================================================
; FUNCTION Ends_With
  ; [sparrow-s3.adb:13:4]
; ============================================================
define i8 @sparrow__s3__ends_with_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %text_s12299 = alloca {ptr, ptr}
  %suffix_s12300 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t122 = alloca i1  ; whether the elements agree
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
  store {ptr, ptr} %p0, ptr %text_s12299
  store {ptr, ptr} %p1, ptr %suffix_s12300
  ; [sparrow-s3.adb:14:36]
  ; RETURN from Ends_With
  %t6 = load {ptr, ptr}, ptr %text_s12299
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
  %t19 = load {ptr, ptr}, ptr %suffix_s12300
  %a.bounds.20 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %t25 = sext i32 %a1.first.22 to i64
  %t26 = sext i32 %a1.last.24 to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = icmp sge i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check7
Landthen_check7:
  br i1 %t33, label %Landthen_right5, label %Landthen_done6
Landthen_right5:
  ; apply Text (symbol)
  %t34 = load {ptr, ptr}, ptr %text_s12299
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t42 = load {ptr, ptr}, ptr %text_s12299
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t47 = load {ptr, ptr}, ptr %suffix_s12300
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = sext i32 %a1.first.50 to i64
  %t54 = sext i32 %a1.last.52 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t60 = sext i32 %a1.last.45 to i64
  %t61 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t60, i64 %t58)
  %t62 = extractvalue {i64, i1} %t61, 0
  %t63 = extractvalue {i64, i1} %t61, 1
  br i1 %t63, label %L8, label %L9, !prof !0
L8:
  br label %L10
L10:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; arithmetic overflow
  unreachable
L9:
  %t65 = add i32 0, 1
  %t67 = sext i32 %t65 to i64
  %t68 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t62, i64 %t67)
  %t69 = extractvalue {i64, i1} %t68, 0
  %t70 = extractvalue {i64, i1} %t68, 1
  br i1 %t70, label %L11, label %L12, !prof !0
L11:
  br label %L10  ; arithmetic overflow
L12:
  %t72 = load {ptr, ptr}, ptr %text_s12299
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = trunc i64 %t69 to i32
  %t77 = icmp slt i32 %t76, %a1.first.38
  %t78 = icmp sgt i32 %t76, %a1.last.40
  %t79 = or i1 %t77, %t78
  %t80 = icmp slt i32 %a1.last.75, %a1.first.38
  %t81 = or i1 %t79, %t80
  %t82 = icmp sgt i32 %a1.last.75, %a1.last.40
  %t83 = or i1 %t81, %t82
  %t84 = icmp sle i32 %t76, %a1.last.75
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L13, label %L14, !prof !0
L13:
  br label %L10  ; slice bound outside array
L14:
  %t86 = sub i32 %t76, %a1.first.38
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t86  ; &A (slice'FIRST)
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t76, ptr %a1.first.addr.89
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.75, ptr %a1.last.addr.90
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t93 = load {ptr, ptr}, ptr %suffix_s12300
  %a.bounds.94 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = sext i32 %a1.first.96 to i64
  %t100 = sext i32 %a1.last.98 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %a.bounds.105 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t110 = sext i32 %a1.first.107 to i64
  %t111 = sext i32 %a1.last.109 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = icmp eq i64 %t104, %t115
  %a.data.117 = extractvalue {ptr, ptr} %fat, 0
  %a.data.118 = extractvalue {ptr, ptr} %t93, 0
  %t119 = icmp eq i64 %t104, 0
  %t120 = icmp eq i64 %t115, 0
  %t121 = and i1 %t119, %t120
  store i1 %t116, ptr %t122
  br i1 %t116, label %L15, label %L16
L15:
  %t123 = call i32 @memcmp (ptr %a.data.117, ptr %a.data.118, i64 %t104)
  %t124 = icmp eq i32 %t123, 0
  store i1 %t124, ptr %t122
  br label %L16
L16:
  %t125 = load i1, ptr %t122
  %t126 = or i1 %t121, %t125
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br label %Landthen_merge17
Landthen_merge17:
  br label %Landthen_done6
Landthen_done6:
  %t129 = phi i1 [ false, %Landthen_check7 ], [ %t128, %Landthen_merge17 ]
  %t130 = zext i1 %t129 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t130
}


; ============================================================
; FUNCTION Bucket_At
  ; [sparrow-s3.adb:16:4]
; ============================================================
define ptr @sparrow__s3__bucket_at_s3569603139({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, ptr nonnull readonly nocapture dereferenceable(29) %p6) personality ptr @__ada_personality {
entry:
  %endpoint_s12301 = alloca {ptr, ptr}
  %region_s12302 = alloca {ptr, ptr}
  %name_s12303 = alloca {ptr, ptr}
  %access_key_s12304 = alloca {ptr, ptr}
  %secret_key_s12305 = alloca {ptr, ptr}
  %session_token_s12306 = alloca {ptr, ptr}
  %scheme_end_s12308 = alloca i32
  %rest_s12309 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.73 = alloca [2 x i32]  ; bounds for 1 dims
  %slash_s12310 = alloca i32
  %host_s12311 = alloca {ptr, ptr}
  %a.bounds.slot.117 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.141 = alloca [2 x i32]  ; bounds for 1 dims
  %scheme_s12312 = alloca {ptr, ptr}
  %a.bounds.slot.183 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.207 = alloca [2 x i32]  ; bounds for 1 dims
  %virtual_s12313 = alloca i8, align 4
  %port_colon_s12314 = alloca i32
  %plain_host_s12315 = alloca {ptr, ptr}
  %t260 = alloca i1  ; whether the elements agree
  %a.bounds.slot.291 = alloca [2 x i32]  ; bounds for 1 dims
  %t327 = alloca i1  ; whether the elements agree
  %t369 = alloca i1  ; whether the elements agree
  %a.bounds.slot.400 = alloca [2 x i32]  ; bounds for 1 dims
  %t436 = alloca i1  ; whether the elements agree
  %a.bounds.slot.479 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.504 = alloca [2 x i32]  ; bounds for 1 dims
  %t510 = alloca i1  ; membership choices
  %t542 = alloca i1  ; whether the elements agree
  %t582 = alloca i1  ; whether the elements agree
  %t627 = alloca i1  ; whether the elements agree
  %t671 = alloca i1  ; whether the elements agree
  %t710 = alloca i1  ; whether the elements agree
  %t722 = alloca i32  ; finalization cursor
  %t724 = alloca ptr
  %t730 = alloca ptr  ; anonymous object
  store ptr null, ptr %t730
  %t808 = alloca ptr  ; anonymous object
  store ptr null, ptr %t808
  %t870 = alloca ptr  ; anonymous object
  store ptr null, ptr %t870
  %t874 = alloca ptr  ; anonymous object
  store ptr null, ptr %t874
  %t878 = alloca ptr  ; anonymous object
  store ptr null, ptr %t878
  %t882 = alloca ptr  ; anonymous object
  store ptr null, ptr %t882
  %t886 = alloca ptr  ; anonymous object
  store ptr null, ptr %t886
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L19, label %L18, !prof !1  ; stack extent probe
L18:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L19
L19:
  store {ptr, ptr} %p0, ptr %endpoint_s12301
  store {ptr, ptr} %p1, ptr %region_s12302
  store {ptr, ptr} %p2, ptr %name_s12303
  store {ptr, ptr} %p3, ptr %access_key_s12304
  store {ptr, ptr} %p4, ptr %secret_key_s12305
  store {ptr, ptr} %p5, ptr %session_token_s12306
  %using_s12307 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  ; [sparrow-s3.adb:25:7]
  ; CONST Scheme_End : i32
  ; apply Index (function)
  %t5 = load {ptr, ptr}, ptr %endpoint_s12301
  %t6 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t10 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t5, {ptr, ptr} %fat, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %scheme_end_s12308
  ; [sparrow-s3.adb:26:7]
  ; CONST Rest : {ptr, ptr}
  ; [sparrow-s3.adb:27:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t11 = load i32, ptr %scheme_end_s12308, !range !7
  %t12 = add i32 0, 0
  %t13 = icmp eq i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L21, label %L22  ; IF expression condition
L21:
  %t16 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd2, 1
  br label %L23
L23:
  br label %L20
L22:
  ; apply Endpoint (symbol)
  %t19 = load {ptr, ptr}, ptr %endpoint_s12301
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = load i32, ptr %scheme_end_s12308, !range !7
  %t27 = add i32 0, 3
  %t29 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t26, i32 %t27)
  %t30 = extractvalue {i32, i1} %t29, 0
  %t31 = extractvalue {i32, i1} %t29, 1
  br i1 %t31, label %L24, label %L25, !prof !0
L24:
  br label %L26
L26:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; arithmetic overflow
  unreachable
L25:
  %t34 = load {ptr, ptr}, ptr %endpoint_s12301
  %a.bounds.35 = extractvalue {ptr, ptr} %t34, 1
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = icmp slt i32 %t30, %a1.first
  %t39 = icmp sgt i32 %t30, %a1.last
  %t40 = or i1 %t38, %t39
  %t41 = icmp slt i32 %a1.last.37, %a1.first
  %t42 = or i1 %t40, %t41
  %t43 = icmp sgt i32 %a1.last.37, %a1.last
  %t44 = or i1 %t42, %t43
  %t45 = icmp sle i32 %t30, %a1.last.37
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L27, label %L28, !prof !0
L27:
  br label %L26  ; slice bound outside array
L28:
  %t47 = sub i32 %t30, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t47  ; &A (slice'FIRST)
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t30, ptr %a1.first.addr.50
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.37, ptr %a1.last.addr.51
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr %a.bounds.slot, 1
  br label %L29
L29:
  br label %L20
L20:
  %t54 = phi {ptr, ptr} [ %fat.18, %L23 ], [ %fat.53, %L29 ]
  %a.data.55 = extractvalue {ptr, ptr} %t54, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = sext i32 %a1.first.58 to i64
  %t62 = sext i32 %a1.last.60 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %stack.now.67 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.68 = ptrtoint ptr %stack.now.67 to i64
  %frame.reaches = sub i64 %stack.now.addr.68, %t66  ; where this frame reaches
  %stack.floor.70 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.71 = icmp ugt i64 %frame.reaches, %stack.floor.70
  br i1 %stack.fits.71, label %L31, label %L30, !prof !1  ; stack extent probe
L30:
  call void @__ada_stack_check(i64 %t66)  ; storage exhaustion check
  br label %L31
L31:
  %t72 = alloca i8, i64 %t66, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t72)
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.55, i64 %t66, i1 false)
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.slot.73, i32 0
  store i32 %a1.first.58, ptr %a1.first.addr.74
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.slot.73, i32 1
  store i32 %a1.last.60, ptr %a1.last.addr.75
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr %a.bounds.slot.73, 1
  store {ptr, ptr} %fat.77, ptr %rest_s12309
  ; [sparrow-s3.adb:28:7]
  ; CONST Slash : i32
  ; apply Index (function)
  %t78 = load {ptr, ptr}, ptr %rest_s12309
  %t79 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr @.bnd3, 1
  %t83 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t78, {ptr, ptr} %fat.81, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t83, ptr %slash_s12310
  ; [sparrow-s3.adb:29:7]
  ; CONST Host : {ptr, ptr}
  ; [sparrow-s3.adb:29:37]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t84 = load i32, ptr %slash_s12310, !range !7
  %t85 = add i32 0, 0
  %t86 = icmp eq i32 %t84, %t85
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L33, label %L34  ; IF expression condition
L33:
  %t89 = load {ptr, ptr}, ptr %rest_s12309
  br label %L35
L35:
  br label %L32
L34:
  ; apply Rest (symbol)
  %t90 = load {ptr, ptr}, ptr %rest_s12309
  %a.data.91 = extractvalue {ptr, ptr} %t90, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t98 = load {ptr, ptr}, ptr %rest_s12309
  %a.bounds.99 = extractvalue {ptr, ptr} %t98, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %t102 = load i32, ptr %slash_s12310, !range !7
  %t103 = add i32 0, 1
  %t105 = sub nsw i32 %t102, %t103  ; wrapping here is erroneous or impossible
  %t106 = icmp slt i32 %a1.first.101, %a1.first.94
  %t107 = icmp sgt i32 %a1.first.101, %a1.last.96
  %t108 = or i1 %t106, %t107
  %t109 = icmp slt i32 %t105, %a1.first.94
  %t110 = or i1 %t108, %t109
  %t111 = icmp sgt i32 %t105, %a1.last.96
  %t112 = or i1 %t110, %t111
  %t113 = icmp sle i32 %a1.first.101, %t105
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L36, label %L37, !prof !0
L36:
  br label %L26  ; slice bound outside array
L37:
  %t115 = sub i32 %a1.first.101, %a1.first.94
  %slice.data.116 = getelementptr inbounds [1 x i8], ptr %a.data.91, i32 %t115  ; &A (slice'FIRST)
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.slot.117, i32 0
  store i32 %a1.first.101, ptr %a1.first.addr.118
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.slot.117, i32 1
  store i32 %t105, ptr %a1.last.addr.119
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %slice.data.116, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.slot.117, 1
  br label %L38
L38:
  br label %L32
L32:
  %t122 = phi {ptr, ptr} [ %t89, %L35 ], [ %fat.121, %L38 ]
  %a.data.123 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.124 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.124, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t129 = sext i32 %a1.first.126 to i64
  %t130 = sext i32 %a1.last.128 to i64
  %t131 = sub i64 %t130, %t129
  %t132 = add i64 %t131, 1
  %t133 = icmp sgt i64 %t129, %t130
  %t134 = select i1 %t133, i64 0, i64 %t132
  %stack.now.135 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.136 = ptrtoint ptr %stack.now.135 to i64
  %frame.reaches.137 = sub i64 %stack.now.addr.136, %t134  ; where this frame reaches
  %stack.floor.138 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.139 = icmp ugt i64 %frame.reaches.137, %stack.floor.138
  br i1 %stack.fits.139, label %L40, label %L39, !prof !1  ; stack extent probe
L39:
  call void @__ada_stack_check(i64 %t134)  ; storage exhaustion check
  br label %L40
L40:
  %t140 = alloca i8, i64 %t134, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t140)
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.123, i64 %t134, i1 false)
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.slot.141, i32 0
  store i32 %a1.first.126, ptr %a1.first.addr.142
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.slot.141, i32 1
  store i32 %a1.last.128, ptr %a1.last.addr.143
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr %a.bounds.slot.141, 1
  store {ptr, ptr} %fat.145, ptr %host_s12311
  ; [sparrow-s3.adb:30:7]
  ; CONST Scheme : {ptr, ptr}
  ; [sparrow-s3.adb:30:37]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t146 = load i32, ptr %scheme_end_s12308, !range !7
  %t147 = add i32 0, 0
  %t148 = icmp eq i32 %t146, %t147
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L42, label %L43  ; IF expression condition
L42:
  %t151 = getelementptr [0 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr @.bnd4, 1
  br label %L44
L44:
  br label %L41
L43:
  ; apply Endpoint (symbol)
  %t154 = load {ptr, ptr}, ptr %endpoint_s12301
  %a.data.155 = extractvalue {ptr, ptr} %t154, 0
  %a.bounds.156 = extractvalue {ptr, ptr} %t154, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %t162 = load {ptr, ptr}, ptr %endpoint_s12301
  %a.bounds.163 = extractvalue {ptr, ptr} %t162, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %t166 = load i32, ptr %scheme_end_s12308, !range !7
  %t167 = add i32 0, 2
  %t169 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t166, i32 %t167)
  %t170 = extractvalue {i32, i1} %t169, 0
  %t171 = extractvalue {i32, i1} %t169, 1
  br i1 %t171, label %L45, label %L46, !prof !0
L45:
  br label %L26  ; arithmetic overflow
L46:
  %t172 = icmp slt i32 %a1.first.165, %a1.first.158
  %t173 = icmp sgt i32 %a1.first.165, %a1.last.160
  %t174 = or i1 %t172, %t173
  %t175 = icmp slt i32 %t170, %a1.first.158
  %t176 = or i1 %t174, %t175
  %t177 = icmp sgt i32 %t170, %a1.last.160
  %t178 = or i1 %t176, %t177
  %t179 = icmp sle i32 %a1.first.165, %t170
  %t180 = and i1 %t178, %t179
  br i1 %t180, label %L47, label %L48, !prof !0
L47:
  br label %L26  ; slice bound outside array
L48:
  %t181 = sub i32 %a1.first.165, %a1.first.158
  %slice.data.182 = getelementptr inbounds [1 x i8], ptr %a.data.155, i32 %t181  ; &A (slice'FIRST)
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.slot.183, i32 0
  store i32 %a1.first.165, ptr %a1.first.addr.184
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.slot.183, i32 1
  store i32 %t170, ptr %a1.last.addr.185
  %fat.data.186 = insertvalue {ptr, ptr} undef, ptr %slice.data.182, 0
  %fat.187 = insertvalue {ptr, ptr} %fat.data.186, ptr %a.bounds.slot.183, 1
  br label %L49
L49:
  br label %L41
L41:
  %t188 = phi {ptr, ptr} [ %fat.153, %L44 ], [ %fat.187, %L49 ]
  %a.data.189 = extractvalue {ptr, ptr} %t188, 0
  %a.bounds.190 = extractvalue {ptr, ptr} %t188, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 0
  %a1.first.192 = load i32, ptr %a1.first.addr.191
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.194 = load i32, ptr %a1.last.addr.193
  %t195 = sext i32 %a1.first.192 to i64
  %t196 = sext i32 %a1.last.194 to i64
  %t197 = sub i64 %t196, %t195
  %t198 = add i64 %t197, 1
  %t199 = icmp sgt i64 %t195, %t196
  %t200 = select i1 %t199, i64 0, i64 %t198
  %stack.now.201 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.202 = ptrtoint ptr %stack.now.201 to i64
  %frame.reaches.203 = sub i64 %stack.now.addr.202, %t200  ; where this frame reaches
  %stack.floor.204 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.205 = icmp ugt i64 %frame.reaches.203, %stack.floor.204
  br i1 %stack.fits.205, label %L51, label %L50, !prof !1  ; stack extent probe
L50:
  call void @__ada_stack_check(i64 %t200)  ; storage exhaustion check
  br label %L51
L51:
  %t206 = alloca i8, i64 %t200, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t206)
  call void @llvm.memcpy.p0.p0.i64(ptr %t206, ptr %a.data.189, i64 %t200, i1 false)
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.slot.207, i32 0
  store i32 %a1.first.192, ptr %a1.first.addr.208
  %a1.last.addr.209 = getelementptr inbounds i32, ptr %a.bounds.slot.207, i32 1
  store i32 %a1.last.194, ptr %a1.last.addr.209
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr %a.bounds.slot.207, 1
  store {ptr, ptr} %fat.211, ptr %scheme_s12312
  ; [sparrow-s3.adb:31:7]
  ; CONST Virtual : i8
  ; apply Ends_With (function)
  %t212 = load {ptr, ptr}, ptr %host_s12311
  %t213 = getelementptr [14 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd5, 1
  %t216 = call i8 @sparrow__s3__ends_with_s3429916118({ptr, ptr} %t212, {ptr, ptr} %fat.215)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t216, ptr %virtual_s12313
  ; [sparrow-s3.adb:32:7]
  ; CONST Port_Colon : i32
  ; apply Index (function)
  %t217 = load {ptr, ptr}, ptr %host_s12311
  %t218 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %t218, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr @.bnd6, 1
  %t222 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t217, {ptr, ptr} %fat.220, i8 1)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t222, ptr %port_colon_s12314
  ; [sparrow-s3.adb:33:7]
  ; CONST Plain_Host : {ptr, ptr}
  ; [sparrow-s3.adb:34:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t223 = load i32, ptr %port_colon_s12314, !range !7
  %t224 = add i32 0, 0
  %t225 = icmp sgt i32 %t223, %t224
  %t226 = zext i1 %t225 to i8
  %t227 = icmp ne i8 %t226, 0
  br label %Landthen_check55
Landthen_check55:
  br i1 %t227, label %Landthen_right53, label %Landthen_done54
Landthen_right53:
  %t228 = load {ptr, ptr}, ptr %scheme_s12312
  %t229 = getelementptr [8 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.230 = insertvalue {ptr, ptr} undef, ptr %t229, 0
  %fat.231 = insertvalue {ptr, ptr} %fat.data.230, ptr @.bnd7, 1
  %a.bounds.232 = extractvalue {ptr, ptr} %t228, 1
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
  %a.data.255 = extractvalue {ptr, ptr} %t228, 0
  %a.data.256 = extractvalue {ptr, ptr} %fat.231, 0
  %t257 = icmp eq i64 %t242, 0
  %t258 = icmp eq i64 %t253, 0
  %t259 = and i1 %t257, %t258
  store i1 %t254, ptr %t260
  br i1 %t254, label %L56, label %L57
L56:
  %t261 = call i32 @memcmp (ptr %a.data.255, ptr %a.data.256, i64 %t242)
  %t262 = icmp eq i32 %t261, 0
  store i1 %t262, ptr %t260
  br label %L57
L57:
  %t263 = load i1, ptr %t260
  %t264 = or i1 %t259, %t263
  %t265 = zext i1 %t264 to i8
  %t266 = icmp ne i8 %t265, 0
  br label %Landthen_check60
Landthen_check60:
  br i1 %t266, label %Landthen_right58, label %Landthen_done59
Landthen_right58:
  ; apply Host (symbol)
  %t267 = load {ptr, ptr}, ptr %host_s12311
  %a.data.268 = extractvalue {ptr, ptr} %t267, 0
  %a.bounds.269 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.269, i32 1
  %a1.last.273 = load i32, ptr %a1.last.addr.272
  %t274 = load i32, ptr %port_colon_s12314, !range !7
  %t276 = load {ptr, ptr}, ptr %host_s12311
  %a.bounds.277 = extractvalue {ptr, ptr} %t276, 1
  %a1.last.addr.278 = getelementptr inbounds i32, ptr %a.bounds.277, i32 1
  %a1.last.279 = load i32, ptr %a1.last.addr.278
  %t280 = icmp slt i32 %t274, %a1.first.271
  %t281 = icmp sgt i32 %t274, %a1.last.273
  %t282 = or i1 %t280, %t281
  %t283 = icmp slt i32 %a1.last.279, %a1.first.271
  %t284 = or i1 %t282, %t283
  %t285 = icmp sgt i32 %a1.last.279, %a1.last.273
  %t286 = or i1 %t284, %t285
  %t287 = icmp sle i32 %t274, %a1.last.279
  %t288 = and i1 %t286, %t287
  br i1 %t288, label %L61, label %L62, !prof !0
L61:
  br label %L26  ; slice bound outside array
L62:
  %t289 = sub i32 %t274, %a1.first.271
  %slice.data.290 = getelementptr inbounds [1 x i8], ptr %a.data.268, i32 %t289  ; &A (slice'FIRST)
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.slot.291, i32 0
  store i32 %t274, ptr %a1.first.addr.292
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.slot.291, i32 1
  store i32 %a1.last.279, ptr %a1.last.addr.293
  %fat.data.294 = insertvalue {ptr, ptr} undef, ptr %slice.data.290, 0
  %fat.295 = insertvalue {ptr, ptr} %fat.data.294, ptr %a.bounds.slot.291, 1
  %t296 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.297 = insertvalue {ptr, ptr} undef, ptr %t296, 0
  %fat.298 = insertvalue {ptr, ptr} %fat.data.297, ptr @.bnd8, 1
  %a.bounds.299 = extractvalue {ptr, ptr} %fat.295, 1
  %a1.first.addr.300 = getelementptr inbounds i32, ptr %a.bounds.299, i32 0
  %a1.first.301 = load i32, ptr %a1.first.addr.300
  %a1.last.addr.302 = getelementptr inbounds i32, ptr %a.bounds.299, i32 1
  %a1.last.303 = load i32, ptr %a1.last.addr.302
  %t304 = sext i32 %a1.first.301 to i64
  %t305 = sext i32 %a1.last.303 to i64
  %t306 = sub i64 %t305, %t304
  %t307 = add i64 %t306, 1
  %t308 = icmp sgt i64 %t304, %t305
  %t309 = select i1 %t308, i64 0, i64 %t307
  %a.bounds.310 = extractvalue {ptr, ptr} %fat.298, 1
  %a1.first.addr.311 = getelementptr inbounds i32, ptr %a.bounds.310, i32 0
  %a1.first.312 = load i32, ptr %a1.first.addr.311
  %a1.last.addr.313 = getelementptr inbounds i32, ptr %a.bounds.310, i32 1
  %a1.last.314 = load i32, ptr %a1.last.addr.313
  %t315 = sext i32 %a1.first.312 to i64
  %t316 = sext i32 %a1.last.314 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = icmp eq i64 %t309, %t320
  %a.data.322 = extractvalue {ptr, ptr} %fat.295, 0
  %a.data.323 = extractvalue {ptr, ptr} %fat.298, 0
  %t324 = icmp eq i64 %t309, 0
  %t325 = icmp eq i64 %t320, 0
  %t326 = and i1 %t324, %t325
  store i1 %t321, ptr %t327
  br i1 %t321, label %L63, label %L64
L63:
  %t328 = call i32 @memcmp (ptr %a.data.322, ptr %a.data.323, i64 %t309)
  %t329 = icmp eq i32 %t328, 0
  store i1 %t329, ptr %t327
  br label %L64
L64:
  %t330 = load i1, ptr %t327
  %t331 = or i1 %t326, %t330
  %t332 = zext i1 %t331 to i8
  %t333 = icmp ne i8 %t332, 0
  br label %Landthen_merge65
Landthen_merge65:
  br label %Landthen_done59
Landthen_done59:
  %t334 = phi i1 [ false, %Landthen_check60 ], [ %t333, %Landthen_merge65 ]
  %t335 = zext i1 %t334 to i8
  %t336 = icmp ne i8 %t335, 0
  br label %Lorelse_check68
Lorelse_check68:
  br i1 %t336, label %Lorelse_done67, label %Lorelse_right66
Lorelse_right66:
  %t337 = load {ptr, ptr}, ptr %scheme_s12312
  %t338 = getelementptr [7 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.339 = insertvalue {ptr, ptr} undef, ptr %t338, 0
  %fat.340 = insertvalue {ptr, ptr} %fat.data.339, ptr @.bnd9, 1
  %a.bounds.341 = extractvalue {ptr, ptr} %t337, 1
  %a1.first.addr.342 = getelementptr inbounds i32, ptr %a.bounds.341, i32 0
  %a1.first.343 = load i32, ptr %a1.first.addr.342
  %a1.last.addr.344 = getelementptr inbounds i32, ptr %a.bounds.341, i32 1
  %a1.last.345 = load i32, ptr %a1.last.addr.344
  %t346 = sext i32 %a1.first.343 to i64
  %t347 = sext i32 %a1.last.345 to i64
  %t348 = sub i64 %t347, %t346
  %t349 = add i64 %t348, 1
  %t350 = icmp sgt i64 %t346, %t347
  %t351 = select i1 %t350, i64 0, i64 %t349
  %a.bounds.352 = extractvalue {ptr, ptr} %fat.340, 1
  %a1.first.addr.353 = getelementptr inbounds i32, ptr %a.bounds.352, i32 0
  %a1.first.354 = load i32, ptr %a1.first.addr.353
  %a1.last.addr.355 = getelementptr inbounds i32, ptr %a.bounds.352, i32 1
  %a1.last.356 = load i32, ptr %a1.last.addr.355
  %t357 = sext i32 %a1.first.354 to i64
  %t358 = sext i32 %a1.last.356 to i64
  %t359 = sub i64 %t358, %t357
  %t360 = add i64 %t359, 1
  %t361 = icmp sgt i64 %t357, %t358
  %t362 = select i1 %t361, i64 0, i64 %t360
  %t363 = icmp eq i64 %t351, %t362
  %a.data.364 = extractvalue {ptr, ptr} %t337, 0
  %a.data.365 = extractvalue {ptr, ptr} %fat.340, 0
  %t366 = icmp eq i64 %t351, 0
  %t367 = icmp eq i64 %t362, 0
  %t368 = and i1 %t366, %t367
  store i1 %t363, ptr %t369
  br i1 %t363, label %L69, label %L70
L69:
  %t370 = call i32 @memcmp (ptr %a.data.364, ptr %a.data.365, i64 %t351)
  %t371 = icmp eq i32 %t370, 0
  store i1 %t371, ptr %t369
  br label %L70
L70:
  %t372 = load i1, ptr %t369
  %t373 = or i1 %t368, %t372
  %t374 = zext i1 %t373 to i8
  %t375 = icmp ne i8 %t374, 0
  br label %Landthen_check73
Landthen_check73:
  br i1 %t375, label %Landthen_right71, label %Landthen_done72
Landthen_right71:
  ; apply Host (symbol)
  %t376 = load {ptr, ptr}, ptr %host_s12311
  %a.data.377 = extractvalue {ptr, ptr} %t376, 0
  %a.bounds.378 = extractvalue {ptr, ptr} %t376, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %t383 = load i32, ptr %port_colon_s12314, !range !7
  %t385 = load {ptr, ptr}, ptr %host_s12311
  %a.bounds.386 = extractvalue {ptr, ptr} %t385, 1
  %a1.last.addr.387 = getelementptr inbounds i32, ptr %a.bounds.386, i32 1
  %a1.last.388 = load i32, ptr %a1.last.addr.387
  %t389 = icmp slt i32 %t383, %a1.first.380
  %t390 = icmp sgt i32 %t383, %a1.last.382
  %t391 = or i1 %t389, %t390
  %t392 = icmp slt i32 %a1.last.388, %a1.first.380
  %t393 = or i1 %t391, %t392
  %t394 = icmp sgt i32 %a1.last.388, %a1.last.382
  %t395 = or i1 %t393, %t394
  %t396 = icmp sle i32 %t383, %a1.last.388
  %t397 = and i1 %t395, %t396
  br i1 %t397, label %L74, label %L75, !prof !0
L74:
  br label %L26  ; slice bound outside array
L75:
  %t398 = sub i32 %t383, %a1.first.380
  %slice.data.399 = getelementptr inbounds [1 x i8], ptr %a.data.377, i32 %t398  ; &A (slice'FIRST)
  %a1.first.addr.401 = getelementptr inbounds i32, ptr %a.bounds.slot.400, i32 0
  store i32 %t383, ptr %a1.first.addr.401
  %a1.last.addr.402 = getelementptr inbounds i32, ptr %a.bounds.slot.400, i32 1
  store i32 %a1.last.388, ptr %a1.last.addr.402
  %fat.data.403 = insertvalue {ptr, ptr} undef, ptr %slice.data.399, 0
  %fat.404 = insertvalue {ptr, ptr} %fat.data.403, ptr %a.bounds.slot.400, 1
  %t405 = getelementptr [3 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.406 = insertvalue {ptr, ptr} undef, ptr %t405, 0
  %fat.407 = insertvalue {ptr, ptr} %fat.data.406, ptr @.bnd10, 1
  %a.bounds.408 = extractvalue {ptr, ptr} %fat.404, 1
  %a1.first.addr.409 = getelementptr inbounds i32, ptr %a.bounds.408, i32 0
  %a1.first.410 = load i32, ptr %a1.first.addr.409
  %a1.last.addr.411 = getelementptr inbounds i32, ptr %a.bounds.408, i32 1
  %a1.last.412 = load i32, ptr %a1.last.addr.411
  %t413 = sext i32 %a1.first.410 to i64
  %t414 = sext i32 %a1.last.412 to i64
  %t415 = sub i64 %t414, %t413
  %t416 = add i64 %t415, 1
  %t417 = icmp sgt i64 %t413, %t414
  %t418 = select i1 %t417, i64 0, i64 %t416
  %a.bounds.419 = extractvalue {ptr, ptr} %fat.407, 1
  %a1.first.addr.420 = getelementptr inbounds i32, ptr %a.bounds.419, i32 0
  %a1.first.421 = load i32, ptr %a1.first.addr.420
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %a.bounds.419, i32 1
  %a1.last.423 = load i32, ptr %a1.last.addr.422
  %t424 = sext i32 %a1.first.421 to i64
  %t425 = sext i32 %a1.last.423 to i64
  %t426 = sub i64 %t425, %t424
  %t427 = add i64 %t426, 1
  %t428 = icmp sgt i64 %t424, %t425
  %t429 = select i1 %t428, i64 0, i64 %t427
  %t430 = icmp eq i64 %t418, %t429
  %a.data.431 = extractvalue {ptr, ptr} %fat.404, 0
  %a.data.432 = extractvalue {ptr, ptr} %fat.407, 0
  %t433 = icmp eq i64 %t418, 0
  %t434 = icmp eq i64 %t429, 0
  %t435 = and i1 %t433, %t434
  store i1 %t430, ptr %t436
  br i1 %t430, label %L76, label %L77
L76:
  %t437 = call i32 @memcmp (ptr %a.data.431, ptr %a.data.432, i64 %t418)
  %t438 = icmp eq i32 %t437, 0
  store i1 %t438, ptr %t436
  br label %L77
L77:
  %t439 = load i1, ptr %t436
  %t440 = or i1 %t435, %t439
  %t441 = zext i1 %t440 to i8
  %t442 = icmp ne i8 %t441, 0
  br label %Landthen_merge78
Landthen_merge78:
  br label %Landthen_done72
Landthen_done72:
  %t443 = phi i1 [ false, %Landthen_check73 ], [ %t442, %Landthen_merge78 ]
  %t444 = zext i1 %t443 to i8
  %t445 = icmp ne i8 %t444, 0
  br label %Lorelse_merge79
Lorelse_merge79:
  br label %Lorelse_done67
Lorelse_done67:
  %t446 = phi i1 [ true, %Lorelse_check68 ], [ %t445, %Lorelse_merge79 ]
  %t447 = zext i1 %t446 to i8
  %t448 = icmp ne i8 %t447, 0
  br label %Landthen_merge80
Landthen_merge80:
  br label %Landthen_done54
Landthen_done54:
  %t449 = phi i1 [ false, %Landthen_check55 ], [ %t448, %Landthen_merge80 ]
  %t450 = zext i1 %t449 to i8
  %t451 = icmp ne i8 %t450, 0
  br i1 %t451, label %L81, label %L82  ; IF expression condition
L81:
  ; apply Host (symbol)
  %t452 = load {ptr, ptr}, ptr %host_s12311
  %a.data.453 = extractvalue {ptr, ptr} %t452, 0
  %a.bounds.454 = extractvalue {ptr, ptr} %t452, 1
  %a1.first.addr.455 = getelementptr inbounds i32, ptr %a.bounds.454, i32 0
  %a1.first.456 = load i32, ptr %a1.first.addr.455
  %a1.last.addr.457 = getelementptr inbounds i32, ptr %a.bounds.454, i32 1
  %a1.last.458 = load i32, ptr %a1.last.addr.457
  %t460 = load {ptr, ptr}, ptr %host_s12311
  %a.bounds.461 = extractvalue {ptr, ptr} %t460, 1
  %a1.first.addr.462 = getelementptr inbounds i32, ptr %a.bounds.461, i32 0
  %a1.first.463 = load i32, ptr %a1.first.addr.462
  %t464 = load i32, ptr %port_colon_s12314, !range !7
  %t465 = add i32 0, 1
  %t467 = sub nsw i32 %t464, %t465  ; wrapping here is erroneous or impossible
  %t468 = icmp slt i32 %a1.first.463, %a1.first.456
  %t469 = icmp sgt i32 %a1.first.463, %a1.last.458
  %t470 = or i1 %t468, %t469
  %t471 = icmp slt i32 %t467, %a1.first.456
  %t472 = or i1 %t470, %t471
  %t473 = icmp sgt i32 %t467, %a1.last.458
  %t474 = or i1 %t472, %t473
  %t475 = icmp sle i32 %a1.first.463, %t467
  %t476 = and i1 %t474, %t475
  br i1 %t476, label %L83, label %L84, !prof !0
L83:
  br label %L26  ; slice bound outside array
L84:
  %t477 = sub i32 %a1.first.463, %a1.first.456
  %slice.data.478 = getelementptr inbounds [1 x i8], ptr %a.data.453, i32 %t477  ; &A (slice'FIRST)
  %a1.first.addr.480 = getelementptr inbounds i32, ptr %a.bounds.slot.479, i32 0
  store i32 %a1.first.463, ptr %a1.first.addr.480
  %a1.last.addr.481 = getelementptr inbounds i32, ptr %a.bounds.slot.479, i32 1
  store i32 %t467, ptr %a1.last.addr.481
  %fat.data.482 = insertvalue {ptr, ptr} undef, ptr %slice.data.478, 0
  %fat.483 = insertvalue {ptr, ptr} %fat.data.482, ptr %a.bounds.slot.479, 1
  br label %L85
L85:
  br label %L52
L82:
  %t484 = load {ptr, ptr}, ptr %host_s12311
  br label %L86
L86:
  br label %L52
L52:
  %t485 = phi {ptr, ptr} [ %fat.483, %L85 ], [ %t484, %L86 ]
  %a.data.486 = extractvalue {ptr, ptr} %t485, 0
  %a.bounds.487 = extractvalue {ptr, ptr} %t485, 1
  %a1.first.addr.488 = getelementptr inbounds i32, ptr %a.bounds.487, i32 0
  %a1.first.489 = load i32, ptr %a1.first.addr.488
  %a1.last.addr.490 = getelementptr inbounds i32, ptr %a.bounds.487, i32 1
  %a1.last.491 = load i32, ptr %a1.last.addr.490
  %t492 = sext i32 %a1.first.489 to i64
  %t493 = sext i32 %a1.last.491 to i64
  %t494 = sub i64 %t493, %t492
  %t495 = add i64 %t494, 1
  %t496 = icmp sgt i64 %t492, %t493
  %t497 = select i1 %t496, i64 0, i64 %t495
  %stack.now.498 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.499 = ptrtoint ptr %stack.now.498 to i64
  %frame.reaches.500 = sub i64 %stack.now.addr.499, %t497  ; where this frame reaches
  %stack.floor.501 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.502 = icmp ugt i64 %frame.reaches.500, %stack.floor.501
  br i1 %stack.fits.502, label %L88, label %L87, !prof !1  ; stack extent probe
L87:
  call void @__ada_stack_check(i64 %t497)  ; storage exhaustion check
  br label %L88
L88:
  %t503 = alloca i8, i64 %t497, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t503)
  call void @llvm.memcpy.p0.p0.i64(ptr %t503, ptr %a.data.486, i64 %t497, i1 false)
  %a1.first.addr.505 = getelementptr inbounds i32, ptr %a.bounds.slot.504, i32 0
  store i32 %a1.first.489, ptr %a1.first.addr.505
  %a1.last.addr.506 = getelementptr inbounds i32, ptr %a.bounds.slot.504, i32 1
  store i32 %a1.last.491, ptr %a1.last.addr.506
  %fat.data.507 = insertvalue {ptr, ptr} undef, ptr %t503, 0
  %fat.508 = insertvalue {ptr, ptr} %fat.data.507, ptr %a.bounds.slot.504, 1
  store {ptr, ptr} %fat.508, ptr %plain_host_s12315
  ; [sparrow-s3.adb:39:7]
  ; IF statement
  ; -- evaluate condition
  %t509 = load {ptr, ptr}, ptr %scheme_s12312
  store i1 true, ptr %t510
  %t511 = getelementptr [8 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.512 = insertvalue {ptr, ptr} undef, ptr %t511, 0
  %fat.513 = insertvalue {ptr, ptr} %fat.data.512, ptr @.bnd11, 1
  %a.bounds.514 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.515 = getelementptr inbounds i32, ptr %a.bounds.514, i32 0
  %a1.first.516 = load i32, ptr %a1.first.addr.515
  %a1.last.addr.517 = getelementptr inbounds i32, ptr %a.bounds.514, i32 1
  %a1.last.518 = load i32, ptr %a1.last.addr.517
  %t519 = sext i32 %a1.first.516 to i64
  %t520 = sext i32 %a1.last.518 to i64
  %t521 = sub i64 %t520, %t519
  %t522 = add i64 %t521, 1
  %t523 = icmp sgt i64 %t519, %t520
  %t524 = select i1 %t523, i64 0, i64 %t522
  %a.bounds.525 = extractvalue {ptr, ptr} %fat.513, 1
  %a1.first.addr.526 = getelementptr inbounds i32, ptr %a.bounds.525, i32 0
  %a1.first.527 = load i32, ptr %a1.first.addr.526
  %a1.last.addr.528 = getelementptr inbounds i32, ptr %a.bounds.525, i32 1
  %a1.last.529 = load i32, ptr %a1.last.addr.528
  %t530 = sext i32 %a1.first.527 to i64
  %t531 = sext i32 %a1.last.529 to i64
  %t532 = sub i64 %t531, %t530
  %t533 = add i64 %t532, 1
  %t534 = icmp sgt i64 %t530, %t531
  %t535 = select i1 %t534, i64 0, i64 %t533
  %t536 = icmp eq i64 %t524, %t535
  %a.data.537 = extractvalue {ptr, ptr} %t509, 0
  %a.data.538 = extractvalue {ptr, ptr} %fat.513, 0
  %t539 = icmp eq i64 %t524, 0
  %t540 = icmp eq i64 %t535, 0
  %t541 = and i1 %t539, %t540
  store i1 %t536, ptr %t542
  br i1 %t536, label %L91, label %L92
L91:
  %t543 = call i32 @memcmp (ptr %a.data.537, ptr %a.data.538, i64 %t524)
  %t544 = icmp eq i32 %t543, 0
  store i1 %t544, ptr %t542
  br label %L92
L92:
  %t545 = load i1, ptr %t542
  %t546 = or i1 %t541, %t545
  %t547 = xor i1 %t546, 1
  %t548 = load i1, ptr %t510
  %t549 = and i1 %t548, %t547
  store i1 %t549, ptr %t510
  %t550 = load i1, ptr %t510
  br i1 %t550, label %L93, label %L90  ; try the next choice while none has matched
L93:
  %t551 = getelementptr [7 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.552 = insertvalue {ptr, ptr} undef, ptr %t551, 0
  %fat.553 = insertvalue {ptr, ptr} %fat.data.552, ptr @.bnd12, 1
  %a.bounds.554 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.555 = getelementptr inbounds i32, ptr %a.bounds.554, i32 0
  %a1.first.556 = load i32, ptr %a1.first.addr.555
  %a1.last.addr.557 = getelementptr inbounds i32, ptr %a.bounds.554, i32 1
  %a1.last.558 = load i32, ptr %a1.last.addr.557
  %t559 = sext i32 %a1.first.556 to i64
  %t560 = sext i32 %a1.last.558 to i64
  %t561 = sub i64 %t560, %t559
  %t562 = add i64 %t561, 1
  %t563 = icmp sgt i64 %t559, %t560
  %t564 = select i1 %t563, i64 0, i64 %t562
  %a.bounds.565 = extractvalue {ptr, ptr} %fat.553, 1
  %a1.first.addr.566 = getelementptr inbounds i32, ptr %a.bounds.565, i32 0
  %a1.first.567 = load i32, ptr %a1.first.addr.566
  %a1.last.addr.568 = getelementptr inbounds i32, ptr %a.bounds.565, i32 1
  %a1.last.569 = load i32, ptr %a1.last.addr.568
  %t570 = sext i32 %a1.first.567 to i64
  %t571 = sext i32 %a1.last.569 to i64
  %t572 = sub i64 %t571, %t570
  %t573 = add i64 %t572, 1
  %t574 = icmp sgt i64 %t570, %t571
  %t575 = select i1 %t574, i64 0, i64 %t573
  %t576 = icmp eq i64 %t564, %t575
  %a.data.577 = extractvalue {ptr, ptr} %t509, 0
  %a.data.578 = extractvalue {ptr, ptr} %fat.553, 0
  %t579 = icmp eq i64 %t564, 0
  %t580 = icmp eq i64 %t575, 0
  %t581 = and i1 %t579, %t580
  store i1 %t576, ptr %t582
  br i1 %t576, label %L94, label %L95
L94:
  %t583 = call i32 @memcmp (ptr %a.data.577, ptr %a.data.578, i64 %t564)
  %t584 = icmp eq i32 %t583, 0
  store i1 %t584, ptr %t582
  br label %L95
L95:
  %t585 = load i1, ptr %t582
  %t586 = or i1 %t581, %t585
  %t587 = xor i1 %t586, 1
  %t588 = load i1, ptr %t510
  %t589 = and i1 %t588, %t587
  store i1 %t589, ptr %t510
  br label %L90
L90:
  %t590 = load i1, ptr %t510
  %t591 = xor i1 %t590, 1
  %t592 = xor i1 %t591, 1
  %t593 = zext i1 %t592 to i8
  %t594 = icmp ne i8 %t593, 0
  br label %Lorelse_check98
Lorelse_check98:
  br i1 %t594, label %Lorelse_done97, label %Lorelse_right96
Lorelse_right96:
  %t595 = load {ptr, ptr}, ptr %host_s12311
  %t596 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.597 = insertvalue {ptr, ptr} undef, ptr %t596, 0
  %fat.598 = insertvalue {ptr, ptr} %fat.data.597, ptr @.bnd13, 1
  %a.bounds.599 = extractvalue {ptr, ptr} %t595, 1
  %a1.first.addr.600 = getelementptr inbounds i32, ptr %a.bounds.599, i32 0
  %a1.first.601 = load i32, ptr %a1.first.addr.600
  %a1.last.addr.602 = getelementptr inbounds i32, ptr %a.bounds.599, i32 1
  %a1.last.603 = load i32, ptr %a1.last.addr.602
  %t604 = sext i32 %a1.first.601 to i64
  %t605 = sext i32 %a1.last.603 to i64
  %t606 = sub i64 %t605, %t604
  %t607 = add i64 %t606, 1
  %t608 = icmp sgt i64 %t604, %t605
  %t609 = select i1 %t608, i64 0, i64 %t607
  %a.bounds.610 = extractvalue {ptr, ptr} %fat.598, 1
  %a1.first.addr.611 = getelementptr inbounds i32, ptr %a.bounds.610, i32 0
  %a1.first.612 = load i32, ptr %a1.first.addr.611
  %a1.last.addr.613 = getelementptr inbounds i32, ptr %a.bounds.610, i32 1
  %a1.last.614 = load i32, ptr %a1.last.addr.613
  %t615 = sext i32 %a1.first.612 to i64
  %t616 = sext i32 %a1.last.614 to i64
  %t617 = sub i64 %t616, %t615
  %t618 = add i64 %t617, 1
  %t619 = icmp sgt i64 %t615, %t616
  %t620 = select i1 %t619, i64 0, i64 %t618
  %t621 = icmp eq i64 %t609, %t620
  %a.data.622 = extractvalue {ptr, ptr} %t595, 0
  %a.data.623 = extractvalue {ptr, ptr} %fat.598, 0
  %t624 = icmp eq i64 %t609, 0
  %t625 = icmp eq i64 %t620, 0
  %t626 = and i1 %t624, %t625
  store i1 %t621, ptr %t627
  br i1 %t621, label %L99, label %L100
L99:
  %t628 = call i32 @memcmp (ptr %a.data.622, ptr %a.data.623, i64 %t609)
  %t629 = icmp eq i32 %t628, 0
  store i1 %t629, ptr %t627
  br label %L100
L100:
  %t630 = load i1, ptr %t627
  %t631 = or i1 %t626, %t630
  %t632 = zext i1 %t631 to i8
  %t633 = icmp ne i8 %t632, 0
  br label %Lorelse_merge101
Lorelse_merge101:
  br label %Lorelse_done97
Lorelse_done97:
  %t634 = phi i1 [ true, %Lorelse_check98 ], [ %t633, %Lorelse_merge101 ]
  %t635 = zext i1 %t634 to i8
  %t636 = icmp ne i8 %t635, 0
  br i1 %t636, label %L102, label %L103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L102:
  ; [sparrow-s3.adb:40:10]
  ; RAISE constraint_error
  %t637 = getelementptr [45 x i8], ptr @.str14, i64 0, i64 0
  store ptr %t637, ptr @__pending_detail  ; the next raise's message
  %t638 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t638)  ; raise statement
  unreachable

  ; -- ELSIF #1
  ; [sparrow-s3.adb:41:7]
L103:
  %t639 = load {ptr, ptr}, ptr %access_key_s12304
  %t640 = getelementptr [0 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.641 = insertvalue {ptr, ptr} undef, ptr %t640, 0
  %fat.642 = insertvalue {ptr, ptr} %fat.data.641, ptr @.bnd14, 1
  %a.bounds.643 = extractvalue {ptr, ptr} %t639, 1
  %a1.first.addr.644 = getelementptr inbounds i32, ptr %a.bounds.643, i32 0
  %a1.first.645 = load i32, ptr %a1.first.addr.644
  %a1.last.addr.646 = getelementptr inbounds i32, ptr %a.bounds.643, i32 1
  %a1.last.647 = load i32, ptr %a1.last.addr.646
  %t648 = sext i32 %a1.first.645 to i64
  %t649 = sext i32 %a1.last.647 to i64
  %t650 = sub i64 %t649, %t648
  %t651 = add i64 %t650, 1
  %t652 = icmp sgt i64 %t648, %t649
  %t653 = select i1 %t652, i64 0, i64 %t651
  %a.bounds.654 = extractvalue {ptr, ptr} %fat.642, 1
  %a1.first.addr.655 = getelementptr inbounds i32, ptr %a.bounds.654, i32 0
  %a1.first.656 = load i32, ptr %a1.first.addr.655
  %a1.last.addr.657 = getelementptr inbounds i32, ptr %a.bounds.654, i32 1
  %a1.last.658 = load i32, ptr %a1.last.addr.657
  %t659 = sext i32 %a1.first.656 to i64
  %t660 = sext i32 %a1.last.658 to i64
  %t661 = sub i64 %t660, %t659
  %t662 = add i64 %t661, 1
  %t663 = icmp sgt i64 %t659, %t660
  %t664 = select i1 %t663, i64 0, i64 %t662
  %t665 = icmp eq i64 %t653, %t664
  %a.data.666 = extractvalue {ptr, ptr} %t639, 0
  %a.data.667 = extractvalue {ptr, ptr} %fat.642, 0
  %t668 = icmp eq i64 %t653, 0
  %t669 = icmp eq i64 %t664, 0
  %t670 = and i1 %t668, %t669
  store i1 %t665, ptr %t671
  br i1 %t665, label %L104, label %L105
L104:
  %t672 = call i32 @memcmp (ptr %a.data.666, ptr %a.data.667, i64 %t653)
  %t673 = icmp eq i32 %t672, 0
  store i1 %t673, ptr %t671
  br label %L105
L105:
  %t674 = load i1, ptr %t671
  %t675 = or i1 %t670, %t674
  %t676 = zext i1 %t675 to i8
  %t677 = icmp ne i8 %t676, 0
  br label %Lorelse_check108
Lorelse_check108:
  br i1 %t677, label %Lorelse_done107, label %Lorelse_right106
Lorelse_right106:
  %t678 = load {ptr, ptr}, ptr %secret_key_s12305
  %t679 = getelementptr [0 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.680 = insertvalue {ptr, ptr} undef, ptr %t679, 0
  %fat.681 = insertvalue {ptr, ptr} %fat.data.680, ptr @.bnd15, 1
  %a.bounds.682 = extractvalue {ptr, ptr} %t678, 1
  %a1.first.addr.683 = getelementptr inbounds i32, ptr %a.bounds.682, i32 0
  %a1.first.684 = load i32, ptr %a1.first.addr.683
  %a1.last.addr.685 = getelementptr inbounds i32, ptr %a.bounds.682, i32 1
  %a1.last.686 = load i32, ptr %a1.last.addr.685
  %t687 = sext i32 %a1.first.684 to i64
  %t688 = sext i32 %a1.last.686 to i64
  %t689 = sub i64 %t688, %t687
  %t690 = add i64 %t689, 1
  %t691 = icmp sgt i64 %t687, %t688
  %t692 = select i1 %t691, i64 0, i64 %t690
  %a.bounds.693 = extractvalue {ptr, ptr} %fat.681, 1
  %a1.first.addr.694 = getelementptr inbounds i32, ptr %a.bounds.693, i32 0
  %a1.first.695 = load i32, ptr %a1.first.addr.694
  %a1.last.addr.696 = getelementptr inbounds i32, ptr %a.bounds.693, i32 1
  %a1.last.697 = load i32, ptr %a1.last.addr.696
  %t698 = sext i32 %a1.first.695 to i64
  %t699 = sext i32 %a1.last.697 to i64
  %t700 = sub i64 %t699, %t698
  %t701 = add i64 %t700, 1
  %t702 = icmp sgt i64 %t698, %t699
  %t703 = select i1 %t702, i64 0, i64 %t701
  %t704 = icmp eq i64 %t692, %t703
  %a.data.705 = extractvalue {ptr, ptr} %t678, 0
  %a.data.706 = extractvalue {ptr, ptr} %fat.681, 0
  %t707 = icmp eq i64 %t692, 0
  %t708 = icmp eq i64 %t703, 0
  %t709 = and i1 %t707, %t708
  store i1 %t704, ptr %t710
  br i1 %t704, label %L109, label %L110
L109:
  %t711 = call i32 @memcmp (ptr %a.data.705, ptr %a.data.706, i64 %t692)
  %t712 = icmp eq i32 %t711, 0
  store i1 %t712, ptr %t710
  br label %L110
L110:
  %t713 = load i1, ptr %t710
  %t714 = or i1 %t709, %t713
  %t715 = zext i1 %t714 to i8
  %t716 = icmp ne i8 %t715, 0
  br label %Lorelse_merge111
Lorelse_merge111:
  br label %Lorelse_done107
Lorelse_done107:
  %t717 = phi i1 [ true, %Lorelse_check108 ], [ %t716, %Lorelse_merge111 ]
  %t718 = zext i1 %t717 to i8
  %t719 = icmp ne i8 %t718, 0
  br i1 %t719, label %L112, label %L113  ; ELSIF cond
L112:
  ; [sparrow-s3.adb:42:10]
  ; RAISE constraint_error
  %t720 = getelementptr [40 x i8], ptr @.str17, i64 0, i64 0
  store ptr %t720, ptr @__pending_detail  ; the next raise's message
  %t721 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t721)  ; raise statement
  unreachable
L113:
  br label %L89
  ; -- END IF
L89:
  store i32 0, ptr %t722
  %t723 = call ptr @__ada_master_current()
  store ptr %t723, ptr %t724
  br label %L114
L116:
  %t725 = load ptr, ptr %t724
  call void @__ada_master_unwind(ptr %t725)
  br label %L115
L114:
  ; [sparrow-s3.adb:44:7]
  ; RETURN from Bucket_At
  %t726 = invoke ptr @__ada_sec_stack_alloc(i64 197)  ; the result, built where it is returned
          to label %L118 unwind label %L117
L118:
  %t727 = getelementptr i8, ptr %t726, i64 0  ; field
  ; apply To_Str_Unbound (function)
  %t728 = load {ptr, ptr}, ptr %scheme_s12312
  %t729 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t728)
          to label %L119 unwind label %L117
L119:
  store ptr %t729, ptr %t730
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t727, ptr %t729, i64 24, i1 false)
  store ptr null, ptr %t730
  store i32 0, ptr %t722
  %t731 = getelementptr i8, ptr %t726, i64 24  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-s3.adb:46:43]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t732 = load i8, ptr %virtual_s12313, !range !8
  %t733 = icmp ne i8 %t732, 0
  br i1 %t733, label %L121, label %L122  ; IF expression condition
L121:
  %t734 = load {ptr, ptr}, ptr %name_s12303
  %t735 = getelementptr [1 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.736 = insertvalue {ptr, ptr} undef, ptr %t735, 0
  %fat.737 = insertvalue {ptr, ptr} %fat.data.736, ptr @.bnd16, 1
  %t738 = load {ptr, ptr}, ptr %plain_host_s12315
  %a.bounds.739 = extractvalue {ptr, ptr} %t734, 1
  %a1.first.addr.740 = getelementptr inbounds i32, ptr %a.bounds.739, i32 0
  %a1.first.741 = load i32, ptr %a1.first.addr.740
  %a1.last.addr.742 = getelementptr inbounds i32, ptr %a.bounds.739, i32 1
  %a1.last.743 = load i32, ptr %a1.last.addr.742
  %a.data.744 = extractvalue {ptr, ptr} %t734, 0
  %a.bounds.745 = extractvalue {ptr, ptr} %fat.737, 1
  %a1.first.addr.746 = getelementptr inbounds i32, ptr %a.bounds.745, i32 0
  %a1.first.747 = load i32, ptr %a1.first.addr.746
  %a1.last.addr.748 = getelementptr inbounds i32, ptr %a.bounds.745, i32 1
  %a1.last.749 = load i32, ptr %a1.last.addr.748
  %a.data.750 = extractvalue {ptr, ptr} %fat.737, 0
  %a.bounds.751 = extractvalue {ptr, ptr} %t738, 1
  %a1.first.addr.752 = getelementptr inbounds i32, ptr %a.bounds.751, i32 0
  %a1.first.753 = load i32, ptr %a1.first.addr.752
  %a1.last.addr.754 = getelementptr inbounds i32, ptr %a.bounds.751, i32 1
  %a1.last.755 = load i32, ptr %a1.last.addr.754
  %a.data.756 = extractvalue {ptr, ptr} %t738, 0
  %t757 = sext i32 %a1.first.741 to i64
  %t758 = sext i32 %a1.last.743 to i64
  %t759 = sub i64 %t758, %t757
  %t760 = add i64 %t759, 1
  %t761 = icmp sgt i64 %t757, %t758
  %t762 = select i1 %t761, i64 0, i64 %t760
  %t763 = sext i32 %a1.first.747 to i64
  %t764 = sext i32 %a1.last.749 to i64
  %t765 = sub i64 %t764, %t763
  %t766 = add i64 %t765, 1
  %t767 = icmp sgt i64 %t763, %t764
  %t768 = select i1 %t767, i64 0, i64 %t766
  %t769 = add i64 %t762, %t768
  %t770 = sext i32 %a1.first.753 to i64
  %t771 = sext i32 %a1.last.755 to i64
  %t772 = sub i64 %t771, %t770
  %t773 = add i64 %t772, 1
  %t774 = icmp sgt i64 %t770, %t771
  %t775 = select i1 %t774, i64 0, i64 %t773
  %t776 = add i64 %t769, %t775
  %t777 = icmp eq i64 %t762, 0
  %t778 = select i1 %t777, i32 %a1.first.747, i32 %a1.first.741  ; result low (null-left → right's low)
  %t779 = icmp eq i64 %t769, 0
  %t780 = select i1 %t779, i32 %a1.first.753, i32 %t778  ; result low (null-left → right's low)
  %t781 = sext i32 %t780 to i64
  %t782 = add i64 %t781, %t776
  %t783 = sub i64 %t782, 1  ; low + total_len - 1
  %t784 = sext i32 %a1.last.755 to i64
  %t785 = select i1 %t779, i64 %t784, i64 %t783  ; result high (null-left → right's high)
  %t786 = icmp ne i64 %t776, 0
  %t788 = sext i32 2147483647 to i64
  %t789 = icmp sgt i64 %t785, %t788
  %t790 = and i1 %t789, %t786  ; upper-bound check (non-null result)
  br i1 %t790, label %L123, label %L124, !prof !0
L123:
  %t791 = ptrtoint ptr @__exc.constraint_error to i64
  %t792 = inttoptr i64 %t791 to ptr
  store ptr %t792, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t793 = load ptr, ptr @__pending_detail
  store ptr %t793, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L116
L124:
  %a.block.bytes = add i64 %t776, 8  ; bounds and elements together
  %a.bounds.795 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L125 unwind label %L117
L125:
  %a.data.796 = getelementptr i8, ptr %a.bounds.795, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.796, ptr %a.data.744, i64 %t762, i1 false)
  %t797 = getelementptr i8, ptr %a.data.796, i64 %t762
  call void @llvm.memcpy.p0.p0.i64(ptr %t797, ptr %a.data.750, i64 %t768, i1 false)
  %t798 = add i64 %t762, %t768  ; past operand 2
  %t799 = getelementptr i8, ptr %a.data.796, i64 %t798
  call void @llvm.memcpy.p0.p0.i64(ptr %t799, ptr %a.data.756, i64 %t775, i1 false)
  %t800 = trunc i64 %t785 to i32
  %a1.first.addr.801 = getelementptr inbounds i32, ptr %a.bounds.795, i32 0
  store i32 %t780, ptr %a1.first.addr.801
  %a1.last.addr.802 = getelementptr inbounds i32, ptr %a.bounds.795, i32 1
  store i32 %t800, ptr %a1.last.addr.802
  %fat.data.803 = insertvalue {ptr, ptr} undef, ptr %a.data.796, 0
  %fat.804 = insertvalue {ptr, ptr} %fat.data.803, ptr %a.bounds.795, 1
  br label %L126
L126:
  br label %L120
L122:
  %t805 = load {ptr, ptr}, ptr %plain_host_s12315
  br label %L127
L127:
  br label %L120
L120:
  %t806 = phi {ptr, ptr} [ %fat.804, %L126 ], [ %t805, %L127 ]
  %t807 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t806)
          to label %L128 unwind label %L117
L128:
  store ptr %t807, ptr %t808
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t731, ptr %t807, i64 24, i1 false)
  store ptr null, ptr %t808
  store i32 0, ptr %t722
  %t809 = getelementptr i8, ptr %t726, i64 48  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-s3.adb:47:43]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t810 = load i8, ptr %virtual_s12313, !range !8
  %t811 = icmp ne i8 %t810, 0
  br i1 %t811, label %L130, label %L131  ; IF expression condition
L130:
  %t812 = getelementptr [0 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.813 = insertvalue {ptr, ptr} undef, ptr %t812, 0
  %fat.814 = insertvalue {ptr, ptr} %fat.data.813, ptr @.bnd17, 1
  br label %L132
L132:
  br label %L129
L131:
  %t815 = getelementptr [1 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.816 = insertvalue {ptr, ptr} undef, ptr %t815, 0
  %fat.817 = insertvalue {ptr, ptr} %fat.data.816, ptr @.bnd18, 1
  %t818 = load {ptr, ptr}, ptr %name_s12303
  %a.bounds.819 = extractvalue {ptr, ptr} %fat.817, 1
  %a1.first.addr.820 = getelementptr inbounds i32, ptr %a.bounds.819, i32 0
  %a1.first.821 = load i32, ptr %a1.first.addr.820
  %a1.last.addr.822 = getelementptr inbounds i32, ptr %a.bounds.819, i32 1
  %a1.last.823 = load i32, ptr %a1.last.addr.822
  %a.data.824 = extractvalue {ptr, ptr} %fat.817, 0
  %a.bounds.825 = extractvalue {ptr, ptr} %t818, 1
  %a1.first.addr.826 = getelementptr inbounds i32, ptr %a.bounds.825, i32 0
  %a1.first.827 = load i32, ptr %a1.first.addr.826
  %a1.last.addr.828 = getelementptr inbounds i32, ptr %a.bounds.825, i32 1
  %a1.last.829 = load i32, ptr %a1.last.addr.828
  %a.data.830 = extractvalue {ptr, ptr} %t818, 0
  %t831 = sext i32 %a1.first.821 to i64
  %t832 = sext i32 %a1.last.823 to i64
  %t833 = sub i64 %t832, %t831
  %t834 = add i64 %t833, 1
  %t835 = icmp sgt i64 %t831, %t832
  %t836 = select i1 %t835, i64 0, i64 %t834
  %t837 = sext i32 %a1.first.827 to i64
  %t838 = sext i32 %a1.last.829 to i64
  %t839 = sub i64 %t838, %t837
  %t840 = add i64 %t839, 1
  %t841 = icmp sgt i64 %t837, %t838
  %t842 = select i1 %t841, i64 0, i64 %t840
  %t843 = add i64 %t836, %t842
  %t844 = icmp eq i64 %t836, 0
  %t845 = select i1 %t844, i32 %a1.first.827, i32 %a1.first.821  ; result low (null-left → right's low)
  %t846 = sext i32 %t845 to i64
  %t847 = add i64 %t846, %t843
  %t848 = sub i64 %t847, 1  ; low + total_len - 1
  %t849 = sext i32 %a1.last.829 to i64
  %t850 = select i1 %t844, i64 %t849, i64 %t848  ; result high (null-left → right's high)
  %t851 = icmp ne i64 %t843, 0
  %t853 = sext i32 2147483647 to i64
  %t854 = icmp sgt i64 %t850, %t853
  %t855 = and i1 %t854, %t851  ; upper-bound check (non-null result)
  br i1 %t855, label %L133, label %L134, !prof !0
L133:
  %t856 = ptrtoint ptr @__exc.constraint_error to i64
  %t857 = inttoptr i64 %t856 to ptr
  store ptr %t857, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t858 = load ptr, ptr @__pending_detail
  store ptr %t858, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L116
L134:
  %a.block.bytes.859 = add i64 %t843, 8  ; bounds and elements together
  %a.bounds.860 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.859)
          to label %L135 unwind label %L117
L135:
  %a.data.861 = getelementptr i8, ptr %a.bounds.860, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.861, ptr %a.data.824, i64 %t836, i1 false)
  %t862 = getelementptr i8, ptr %a.data.861, i64 %t836
  call void @llvm.memcpy.p0.p0.i64(ptr %t862, ptr %a.data.830, i64 %t842, i1 false)
  %t863 = trunc i64 %t850 to i32
  %a1.first.addr.864 = getelementptr inbounds i32, ptr %a.bounds.860, i32 0
  store i32 %t845, ptr %a1.first.addr.864
  %a1.last.addr.865 = getelementptr inbounds i32, ptr %a.bounds.860, i32 1
  store i32 %t863, ptr %a1.last.addr.865
  %fat.data.866 = insertvalue {ptr, ptr} undef, ptr %a.data.861, 0
  %fat.867 = insertvalue {ptr, ptr} %fat.data.866, ptr %a.bounds.860, 1
  br label %L136
L136:
  br label %L129
L129:
  %t868 = phi {ptr, ptr} [ %fat.814, %L132 ], [ %fat.867, %L136 ]
  %t869 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t868)
          to label %L137 unwind label %L117
L137:
  store ptr %t869, ptr %t870
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t809, ptr %t869, i64 24, i1 false)
  store ptr null, ptr %t870
  store i32 0, ptr %t722
  %t871 = getelementptr i8, ptr %t726, i64 72  ; field
  ; apply To_Str_Unbound (function)
  %t872 = load {ptr, ptr}, ptr %region_s12302
  %t873 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t872)
          to label %L138 unwind label %L117
L138:
  store ptr %t873, ptr %t874
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t871, ptr %t873, i64 24, i1 false)
  store ptr null, ptr %t874
  store i32 0, ptr %t722
  %t875 = getelementptr i8, ptr %t726, i64 96  ; field
  ; apply To_Str_Unbound (function)
  %t876 = load {ptr, ptr}, ptr %access_key_s12304
  %t877 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t876)
          to label %L139 unwind label %L117
L139:
  store ptr %t877, ptr %t878
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t875, ptr %t877, i64 24, i1 false)
  store ptr null, ptr %t878
  store i32 0, ptr %t722
  %t879 = getelementptr i8, ptr %t726, i64 120  ; field
  ; apply To_Str_Unbound (function)
  %t880 = load {ptr, ptr}, ptr %secret_key_s12305
  %t881 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t880)
          to label %L140 unwind label %L117
L140:
  store ptr %t881, ptr %t882
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t879, ptr %t881, i64 24, i1 false)
  store ptr null, ptr %t882
  store i32 0, ptr %t722
  %t883 = getelementptr i8, ptr %t726, i64 144  ; field
  ; apply To_Str_Unbound (function)
  %t884 = load {ptr, ptr}, ptr %session_token_s12306
  %t885 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t884)
          to label %L141 unwind label %L117
L141:
  store ptr %t885, ptr %t886
  store i32 1, ptr %t722
  call void @llvm.memcpy.p0.p0.i64(ptr %t883, ptr %t885, i64 24, i1 false)
  store ptr null, ptr %t886
  store i32 0, ptr %t722
  %t887 = getelementptr i8, ptr %t726, i64 168  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t887, ptr %using_s12307, i64 29, i1 false)
  ret ptr %t726
L117:
  %t889 = landingpad { ptr, i32 }
          cleanup
  br label %L116
L115:
  call void @__ada_reraise()
  unreachable
L142:
  br label %L143
L143:
  %t890 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t890)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Bucket_From_Environment
  ; [sparrow-s3.adb:55:4]
; ============================================================
define ptr @sparrow__s3__bucket_from_environment_s2421533292({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %name_s12316 = alloca {ptr, ptr}
  %region_s12320 = alloca {ptr, ptr}
  %endpoint_s12321 = alloca {ptr, ptr}
  %t91 = alloca i32  ; finalization cursor
  %t93 = alloca ptr
  %t122 = alloca ptr  ; anonymous object
  store ptr null, ptr %t122
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L145, label %L144, !prof !1  ; stack extent probe
L144:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L145
L145:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %name_s12316
  store i1 true, ptr @variable_s12317.elab  ; Variable body elaborated
  ; [sparrow-s3.adb:58:7]
  ; CONST Region : {ptr, ptr}
  ; apply Variable (function)
  %t5 = getelementptr [10 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  %t8 = getelementptr [9 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd20, 1
  %t11 = call {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat, {ptr, ptr} %fat.10)
  store {ptr, ptr} %t11, ptr %region_s12320  ; the object IS the result
  ; [sparrow-s3.adb:59:7]
  ; CONST Endpoint : {ptr, ptr}
  ; apply Variable (function)
  %t12 = getelementptr [19 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd21, 1
  ; apply Variable (function)
  %t15 = getelementptr [16 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd22, 1
  %t18 = getelementptr [11 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd23, 1
  %t21 = load {ptr, ptr}, ptr %region_s12320
  %t22 = getelementptr [14 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.23 = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat.24 = insertvalue {ptr, ptr} %fat.data.23, ptr @.bnd24, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.20, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.37 = extractvalue {ptr, ptr} %fat.24, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %fat.24, 0
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = sext i32 %a1.first.33 to i64
  %t50 = sext i32 %a1.last.35 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = sext i32 %a1.first.39 to i64
  %t57 = sext i32 %a1.last.41 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = add i64 %t55, %t61
  %t63 = icmp eq i64 %t48, 0
  %t64 = select i1 %t63, i32 %a1.first.33, i32 %a1.first  ; result low (null-left → right's low)
  %t65 = icmp eq i64 %t55, 0
  %t66 = select i1 %t65, i32 %a1.first.39, i32 %t64  ; result low (null-left → right's low)
  %t67 = sext i32 %t66 to i64
  %t68 = add i64 %t67, %t62
  %t69 = sub i64 %t68, 1  ; low + total_len - 1
  %t70 = sext i32 %a1.last.41 to i64
  %t71 = select i1 %t65, i64 %t70, i64 %t69  ; result high (null-left → right's high)
  %t72 = icmp ne i64 %t62, 0
  %t74 = sext i32 2147483647 to i64
  %t75 = icmp sgt i64 %t71, %t74
  %t76 = and i1 %t75, %t72  ; upper-bound check (non-null result)
  br i1 %t76, label %L146, label %L147, !prof !0
L146:
  br label %L148
L148:
  %t77 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t77)  ; catenation result upper bound exceeds index subtype
  unreachable
L147:
  %a.block.bytes = add i64 %t62, 8  ; bounds and elements together
  %a.bounds.79 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.80 = getelementptr i8, ptr %a.bounds.79, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.80, ptr %a.data, i64 %t48, i1 false)
  %t81 = getelementptr i8, ptr %a.data.80, i64 %t48
  call void @llvm.memcpy.p0.p0.i64(ptr %t81, ptr %a.data.36, i64 %t54, i1 false)
  %t82 = add i64 %t48, %t54  ; past operand 2
  %t83 = getelementptr i8, ptr %a.data.80, i64 %t82
  call void @llvm.memcpy.p0.p0.i64(ptr %t83, ptr %a.data.42, i64 %t61, i1 false)
  %t84 = trunc i64 %t71 to i32
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  store i32 %t66, ptr %a1.first.addr.85
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  store i32 %t84, ptr %a1.last.addr.86
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %a.data.80, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.79, 1
  %t89 = call {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat.17, {ptr, ptr} %fat.88)
  %t90 = call {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat.14, {ptr, ptr} %t89)
  store {ptr, ptr} %t90, ptr %endpoint_s12321  ; the object IS the result
  store i32 0, ptr %t91
  %t92 = call ptr @__ada_master_current()
  store ptr %t92, ptr %t93
  br label %L149
L151:
  %t94 = load ptr, ptr %t93
  call void @__ada_master_unwind(ptr %t94)
  br label %L150
L149:
  ; [sparrow-s3.adb:63:7]
  ; RETURN from Bucket_From_Environment
  %t95 = invoke ptr @__ada_sec_stack_alloc(i64 197)  ; the result, built where it is returned
          to label %L153 unwind label %L152
L153:
  ; apply Bucket_At (function)
  %t96 = load {ptr, ptr}, ptr %endpoint_s12321
  %t97 = load {ptr, ptr}, ptr %region_s12320
  %t98 = load {ptr, ptr}, ptr %name_s12316
  ; apply Variable (function)
  %t99 = getelementptr [17 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd25, 1
  %t102 = getelementptr [0 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.103 = insertvalue {ptr, ptr} undef, ptr %t102, 0
  %fat.104 = insertvalue {ptr, ptr} %fat.data.103, ptr @.bnd26, 1
  %t105 = invoke {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat.101, {ptr, ptr} %fat.104)
          to label %L154 unwind label %L152
L154:
  ; apply Variable (function)
  %t106 = getelementptr [21 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.107 = insertvalue {ptr, ptr} undef, ptr %t106, 0
  %fat.108 = insertvalue {ptr, ptr} %fat.data.107, ptr @.bnd27, 1
  %t109 = getelementptr [0 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.110 = insertvalue {ptr, ptr} undef, ptr %t109, 0
  %fat.111 = insertvalue {ptr, ptr} %fat.data.110, ptr @.bnd28, 1
  %t112 = invoke {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat.108, {ptr, ptr} %fat.111)
          to label %L155 unwind label %L152
L155:
  ; apply Variable (function)
  %t113 = getelementptr [17 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %t113, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr @.bnd29, 1
  %t116 = getelementptr [0 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd30, 1
  %t119 = invoke {ptr, ptr} @variable_s12317(ptr %__frame_base, {ptr, ptr} %fat.115, {ptr, ptr} %fat.118)
          to label %L156 unwind label %L152
L156:
  %t121 = invoke ptr @sparrow__s3__bucket_at_s3569603139({ptr, ptr} %t96, {ptr, ptr} %t97, {ptr, ptr} %t98, {ptr, ptr} %t105, {ptr, ptr} %t112, {ptr, ptr} %t119, ptr @sparrow__client__default_settings)
          to label %L157 unwind label %L152
L157:
  store ptr %t121, ptr %t122
  store i32 1, ptr %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t95, ptr %t121, i64 197, i1 false)  ; record return copy
  store ptr null, ptr %t122
  store i32 0, ptr %t91
  ret ptr %t95
L152:
  %t124 = landingpad { ptr, i32 }
          cleanup
  br label %L151
L150:
  call void @__ada_reraise()
  unreachable
L158:
  br label %L159
L159:
  %t125 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t125)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Variable (nested)
  ; [sparrow-s3.adb:56:7]
; ============================================================
define internal {ptr, ptr} @variable_s12317(ptr %__parent_frame, {ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12318 = alloca {ptr, ptr}
  %default_s12319 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L161, label %L160, !prof !1  ; stack extent probe
L160:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L161
L161:
  store {ptr, ptr} %p0, ptr %name_s12318
  store {ptr, ptr} %p1, ptr %default_s12319
  ; [sparrow-s3.adb:57:22]
  ; RETURN from Variable
  ; apply Variable (function)
  %t5 = load {ptr, ptr}, ptr %name_s12318
  %t6 = load {ptr, ptr}, ptr %default_s12319
  %t7 = call {ptr, ptr} @sparrow__os__variable_s2676459095({ptr, ptr} %t5, {ptr, ptr} %t6)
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
; FUNCTION Path_Of
  ; [sparrow-s3.adb:68:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__path_of_s2939395654(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %key_s12324 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L163, label %L162, !prof !1  ; stack extent probe
L162:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L163
L163:
  %where_s12323 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12324
  ; [sparrow-s3.adb:69:38]
  ; RETURN from Path_Of
  ; apply To_Str (function)
  %t6 = getelementptr i8, ptr %where_s12323, i64 48  ; field
  %t7 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t6)
  %t8 = getelementptr [1 x i8], ptr @.str33, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd31, 1
  ; apply Uri_Encode (function)
  %t11 = load {ptr, ptr}, ptr %key_s12324
  %t13 = call {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr} %t11, i8 1)
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds.20 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.21 = getelementptr inbounds i32, ptr %a.bounds.20, i32 0
  %a1.first.22 = load i32, ptr %a1.first.addr.21
  %a1.last.addr.23 = getelementptr inbounds i32, ptr %a.bounds.20, i32 1
  %a1.last.24 = load i32, ptr %a1.last.addr.23
  %a.data.25 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data.31 = extractvalue {ptr, ptr} %t13, 0
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = sext i32 %a1.first.22 to i64
  %t39 = sext i32 %a1.last.24 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i64 %t37, %t43
  %t45 = sext i32 %a1.first.28 to i64
  %t46 = sext i32 %a1.last.30 to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = add i64 %t44, %t50
  %t52 = icmp eq i64 %t37, 0
  %t53 = select i1 %t52, i32 %a1.first.22, i32 %a1.first  ; result low (null-left → right's low)
  %t54 = icmp eq i64 %t44, 0
  %t55 = select i1 %t54, i32 %a1.first.28, i32 %t53  ; result low (null-left → right's low)
  %t56 = sext i32 %t55 to i64
  %t57 = add i64 %t56, %t51
  %t58 = sub i64 %t57, 1  ; low + total_len - 1
  %t59 = sext i32 %a1.last.30 to i64
  %t60 = select i1 %t54, i64 %t59, i64 %t58  ; result high (null-left → right's high)
  %t61 = icmp ne i64 %t51, 0
  %t63 = sext i32 2147483647 to i64
  %t64 = icmp sgt i64 %t60, %t63
  %t65 = and i1 %t64, %t61  ; upper-bound check (non-null result)
  br i1 %t65, label %L164, label %L165, !prof !0
L164:
  br label %L166
L166:
  %t66 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t66)  ; catenation result upper bound exceeds index subtype
  unreachable
L165:
  %a.block.bytes = add i64 %t51, 8  ; bounds and elements together
  %a.bounds.68 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.69 = getelementptr i8, ptr %a.bounds.68, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.69, ptr %a.data, i64 %t37, i1 false)
  %t70 = getelementptr i8, ptr %a.data.69, i64 %t37
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.25, i64 %t43, i1 false)
  %t71 = add i64 %t37, %t43  ; past operand 2
  %t72 = getelementptr i8, ptr %a.data.69, i64 %t71
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.31, i64 %t50, i1 false)
  %t73 = trunc i64 %t60 to i32
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  store i32 %t55, ptr %a1.first.addr.74
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  store i32 %t73, ptr %a1.last.addr.75
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %a.data.69, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr %a.bounds.68, 1
  ret {ptr, ptr} %fat.77
}


; ============================================================
; FUNCTION Error_Of
  ; [sparrow-s3.adb:72:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr nonnull readonly dereferenceable(1677) %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %body_text_s12327 = getelementptr i8, ptr %__frame_base, i64 0  ; Body_Text in the activation record
  %code_s12332 = alloca {ptr, ptr}
  %t43 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L168, label %L167, !prof !1  ; stack extent probe
L167:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L168
L168:
  ; Frame for nested function access
  %answer_s12326 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-s3.adb:73:7]
  ; CONST Body_Text : {ptr, ptr}
  ; apply Content (function)
  %t6 = call {ptr, ptr} @sparrow__client__content_s4030174306(ptr %answer_s12326)
  store {ptr, ptr} %t6, ptr %body_text_s12327  ; the object IS the result
  store i1 true, ptr @element_s12328.elab  ; Element body elaborated
  ; [sparrow-s3.adb:85:7]
  ; CONST Code : {ptr, ptr}
  ; apply Element (function)
  %t7 = getelementptr [4 x i8], ptr @.str34, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd32, 1
  %t10 = call {ptr, ptr} @element_s12328(ptr %__frame_base, {ptr, ptr} %fat)
  store {ptr, ptr} %t10, ptr %code_s12332  ; the object IS the result
  ; [sparrow-s3.adb:87:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %code_s12332
  %t12 = getelementptr [0 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd33, 1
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
  br i1 %t37, label %L170, label %L171
L170:
  %t44 = call i32 @memcmp (ptr %a.data, ptr %a.data.39, i64 %t25)
  %t45 = icmp eq i32 %t44, 0
  store i1 %t45, ptr %t43
  br label %L171
L171:
  %t46 = load i1, ptr %t43
  %t47 = or i1 %t42, %t46
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br i1 %t49, label %L172, label %L173  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L172:
  ; [sparrow-s3.adb:88:10]
  ; RETURN from Error_Of
  %t50 = getelementptr [5 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.51 = insertvalue {ptr, ptr} undef, ptr %t50, 0
  %fat.52 = insertvalue {ptr, ptr} %fat.data.51, ptr @.bnd34, 1
  ; apply Image (function)
  ; apply Status (function)
  %t54 = call i32 @sparrow__client__status_s3065937977(ptr %answer_s12326)
  %t55 = call {ptr, ptr} @sparrow__strings__image_s4000210170(i32 %t54)
  %a.bounds.56 = extractvalue {ptr, ptr} %fat.52, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %a.data.61 = extractvalue {ptr, ptr} %fat.52, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %a.data.67 = extractvalue {ptr, ptr} %t55, 0
  %t68 = sext i32 %a1.first.58 to i64
  %t69 = sext i32 %a1.last.60 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = sext i32 %a1.first.64 to i64
  %t75 = sext i32 %a1.last.66 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i64 %t73, %t79
  %t81 = icmp eq i64 %t73, 0
  %t82 = select i1 %t81, i32 %a1.first.64, i32 %a1.first.58  ; result low (null-left → right's low)
  %t83 = sext i32 %t82 to i64
  %t84 = add i64 %t83, %t80
  %t85 = sub i64 %t84, 1  ; low + total_len - 1
  %t86 = sext i32 %a1.last.66 to i64
  %t87 = select i1 %t81, i64 %t86, i64 %t85  ; result high (null-left → right's high)
  %t88 = icmp ne i64 %t80, 0
  %t90 = sext i32 2147483647 to i64
  %t91 = icmp sgt i64 %t87, %t90
  %t92 = and i1 %t91, %t88  ; upper-bound check (non-null result)
  br i1 %t92, label %L174, label %L175, !prof !0
L174:
  br label %L176
L176:
  %t93 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t93)  ; catenation result upper bound exceeds index subtype
  unreachable
L175:
  %a.block.bytes = add i64 %t80, 8  ; bounds and elements together
  %a.bounds.95 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.96 = getelementptr i8, ptr %a.bounds.95, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.96, ptr %a.data.61, i64 %t73, i1 false)
  %t97 = getelementptr i8, ptr %a.data.96, i64 %t73
  call void @llvm.memcpy.p0.p0.i64(ptr %t97, ptr %a.data.67, i64 %t79, i1 false)
  %t98 = trunc i64 %t87 to i32
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  store i32 %t82, ptr %a1.first.addr.99
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  store i32 %t98, ptr %a1.last.addr.100
  %fat.data.101 = insertvalue {ptr, ptr} undef, ptr %a.data.96, 0
  %fat.102 = insertvalue {ptr, ptr} %fat.data.101, ptr %a.bounds.95, 1
  ret {ptr, ptr} %fat.102
L173:
  br label %L169
  ; -- END IF
L169:
  ; [sparrow-s3.adb:90:7]
  ; RETURN from Error_Of
  %t103 = load {ptr, ptr}, ptr %code_s12332
  %t104 = getelementptr [2 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.105 = insertvalue {ptr, ptr} undef, ptr %t104, 0
  %fat.106 = insertvalue {ptr, ptr} %fat.data.105, ptr @.bnd35, 1
  ; apply Element (function)
  %t107 = getelementptr [7 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.108 = insertvalue {ptr, ptr} undef, ptr %t107, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data.108, ptr @.bnd36, 1
  %t110 = call {ptr, ptr} @element_s12328(ptr %__frame_base, {ptr, ptr} %fat.109)
  %a.bounds.111 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %a.data.116 = extractvalue {ptr, ptr} %t103, 0
  %a.bounds.117 = extractvalue {ptr, ptr} %fat.106, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %a.data.122 = extractvalue {ptr, ptr} %fat.106, 0
  %a.bounds.123 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %a.data.128 = extractvalue {ptr, ptr} %t110, 0
  %t129 = sext i32 %a1.first.113 to i64
  %t130 = sext i32 %a1.last.115 to i64
  %t131 = sub i64 %t130, %t129
  %t132 = add i64 %t131, 1
  %t133 = icmp sgt i64 %t129, %t130
  %t134 = select i1 %t133, i64 0, i64 %t132
  %t135 = sext i32 %a1.first.119 to i64
  %t136 = sext i32 %a1.last.121 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = add i64 %t134, %t140
  %t142 = sext i32 %a1.first.125 to i64
  %t143 = sext i32 %a1.last.127 to i64
  %t144 = sub i64 %t143, %t142
  %t145 = add i64 %t144, 1
  %t146 = icmp sgt i64 %t142, %t143
  %t147 = select i1 %t146, i64 0, i64 %t145
  %t148 = add i64 %t141, %t147
  %t149 = icmp eq i64 %t134, 0
  %t150 = select i1 %t149, i32 %a1.first.119, i32 %a1.first.113  ; result low (null-left → right's low)
  %t151 = icmp eq i64 %t141, 0
  %t152 = select i1 %t151, i32 %a1.first.125, i32 %t150  ; result low (null-left → right's low)
  %t153 = sext i32 %t152 to i64
  %t154 = add i64 %t153, %t148
  %t155 = sub i64 %t154, 1  ; low + total_len - 1
  %t156 = sext i32 %a1.last.127 to i64
  %t157 = select i1 %t151, i64 %t156, i64 %t155  ; result high (null-left → right's high)
  %t158 = icmp ne i64 %t148, 0
  %t160 = sext i32 2147483647 to i64
  %t161 = icmp sgt i64 %t157, %t160
  %t162 = and i1 %t161, %t158  ; upper-bound check (non-null result)
  br i1 %t162, label %L177, label %L178, !prof !0
L177:
  br label %L176  ; catenation result upper bound exceeds index subtype
L178:
  %a.block.bytes.163 = add i64 %t148, 8  ; bounds and elements together
  %a.bounds.164 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.163)
  %a.data.165 = getelementptr i8, ptr %a.bounds.164, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.165, ptr %a.data.116, i64 %t134, i1 false)
  %t166 = getelementptr i8, ptr %a.data.165, i64 %t134
  call void @llvm.memcpy.p0.p0.i64(ptr %t166, ptr %a.data.122, i64 %t140, i1 false)
  %t167 = add i64 %t134, %t140  ; past operand 2
  %t168 = getelementptr i8, ptr %a.data.165, i64 %t167
  call void @llvm.memcpy.p0.p0.i64(ptr %t168, ptr %a.data.128, i64 %t147, i1 false)
  %t169 = trunc i64 %t157 to i32
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.164, i32 0
  store i32 %t152, ptr %a1.first.addr.170
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.164, i32 1
  store i32 %t169, ptr %a1.last.addr.171
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %a.data.165, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr %a.bounds.164, 1
  ret {ptr, ptr} %fat.173
}


; ============================================================
; FUNCTION Element (nested)
  ; [sparrow-s3.adb:75:7]
; ============================================================
define internal {ptr, ptr} @element_s12328(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %name_s12329 = alloca {ptr, ptr}
  %first_s12330 = alloca i32
  %last_s12331 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  %__frame.body_text_s12327 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %name_s12329
  ; [sparrow-s3.adb:76:10]
  ; CONST First : i32
  ; apply Index (function)
  %t5 = load {ptr, ptr}, ptr %__frame.body_text_s12327
  %t6 = getelementptr [1 x i8], ptr @.str39, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd37, 1
  %t9 = load {ptr, ptr}, ptr %name_s12329
  %t10 = getelementptr [1 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.11 = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat.12 = insertvalue {ptr, ptr} %fat.data.11, ptr @.bnd38, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.19 = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %a.data.24 = extractvalue {ptr, ptr} %t9, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %fat.12, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %fat.12, 0
  %t31 = sext i32 %a1.first to i64
  %t32 = sext i32 %a1.last to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = sext i32 %a1.first.21 to i64
  %t38 = sext i32 %a1.last.23 to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = add i64 %t36, %t42
  %t44 = sext i32 %a1.first.27 to i64
  %t45 = sext i32 %a1.last.29 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = add i64 %t43, %t49
  %t51 = icmp eq i64 %t36, 0
  %t52 = select i1 %t51, i32 %a1.first.21, i32 %a1.first  ; result low (null-left → right's low)
  %t53 = icmp eq i64 %t43, 0
  %t54 = select i1 %t53, i32 %a1.first.27, i32 %t52  ; result low (null-left → right's low)
  %t55 = sext i32 %t54 to i64
  %t56 = add i64 %t55, %t50
  %t57 = sub i64 %t56, 1  ; low + total_len - 1
  %t58 = sext i32 %a1.last.29 to i64
  %t59 = select i1 %t53, i64 %t58, i64 %t57  ; result high (null-left → right's high)
  %t60 = icmp ne i64 %t50, 0
  %t62 = sext i32 2147483647 to i64
  %t63 = icmp sgt i64 %t59, %t62
  %t64 = and i1 %t63, %t60  ; upper-bound check (non-null result)
  br i1 %t64, label %L181, label %L182, !prof !0
L181:
  br label %L183
L183:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; catenation result upper bound exceeds index subtype
  unreachable
L182:
  %a.block.bytes = add i64 %t50, 8  ; bounds and elements together
  %a.bounds.67 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.68 = getelementptr i8, ptr %a.bounds.67, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.68, ptr %a.data, i64 %t36, i1 false)
  %t69 = getelementptr i8, ptr %a.data.68, i64 %t36
  call void @llvm.memcpy.p0.p0.i64(ptr %t69, ptr %a.data.24, i64 %t42, i1 false)
  %t70 = add i64 %t36, %t42  ; past operand 2
  %t71 = getelementptr i8, ptr %a.data.68, i64 %t70
  call void @llvm.memcpy.p0.p0.i64(ptr %t71, ptr %a.data.30, i64 %t49, i1 false)
  %t72 = trunc i64 %t59 to i32
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  store i32 %t54, ptr %a1.first.addr.73
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  store i32 %t72, ptr %a1.last.addr.74
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %a.data.68, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr %a.bounds.67, 1
  %t78 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t5, {ptr, ptr} %fat.76, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t78, ptr %first_s12330
  ; [sparrow-s3.adb:77:10]
  ; CONST Last : i32
  ; apply Index (function)
  %t79 = load {ptr, ptr}, ptr %__frame.body_text_s12327
  %t80 = getelementptr [2 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr @.bnd39, 1
  %t83 = load {ptr, ptr}, ptr %name_s12329
  %t84 = getelementptr [1 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd40, 1
  %a.bounds.87 = extractvalue {ptr, ptr} %fat.82, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %fat.82, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t83, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %a.data.98 = extractvalue {ptr, ptr} %t83, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %a.data.104 = extractvalue {ptr, ptr} %fat.86, 0
  %t105 = sext i32 %a1.first.89 to i64
  %t106 = sext i32 %a1.last.91 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = sext i32 %a1.first.95 to i64
  %t112 = sext i32 %a1.last.97 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = add i64 %t110, %t116
  %t118 = sext i32 %a1.first.101 to i64
  %t119 = sext i32 %a1.last.103 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i64 %t117, %t123
  %t125 = icmp eq i64 %t110, 0
  %t126 = select i1 %t125, i32 %a1.first.95, i32 %a1.first.89  ; result low (null-left → right's low)
  %t127 = icmp eq i64 %t117, 0
  %t128 = select i1 %t127, i32 %a1.first.101, i32 %t126  ; result low (null-left → right's low)
  %t129 = sext i32 %t128 to i64
  %t130 = add i64 %t129, %t124
  %t131 = sub i64 %t130, 1  ; low + total_len - 1
  %t132 = sext i32 %a1.last.103 to i64
  %t133 = select i1 %t127, i64 %t132, i64 %t131  ; result high (null-left → right's high)
  %t134 = icmp ne i64 %t124, 0
  %t136 = sext i32 2147483647 to i64
  %t137 = icmp sgt i64 %t133, %t136
  %t138 = and i1 %t137, %t134  ; upper-bound check (non-null result)
  br i1 %t138, label %L184, label %L185, !prof !0
L184:
  br label %L183  ; catenation result upper bound exceeds index subtype
L185:
  %a.block.bytes.139 = add i64 %t124, 8  ; bounds and elements together
  %a.bounds.140 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.139)
  %a.data.141 = getelementptr i8, ptr %a.bounds.140, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.141, ptr %a.data.92, i64 %t110, i1 false)
  %t142 = getelementptr i8, ptr %a.data.141, i64 %t110
  call void @llvm.memcpy.p0.p0.i64(ptr %t142, ptr %a.data.98, i64 %t116, i1 false)
  %t143 = add i64 %t110, %t116  ; past operand 2
  %t144 = getelementptr i8, ptr %a.data.141, i64 %t143
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.104, i64 %t123, i1 false)
  %t145 = trunc i64 %t133 to i32
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  store i32 %t128, ptr %a1.first.addr.146
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  store i32 %t145, ptr %a1.last.addr.147
  %fat.data.148 = insertvalue {ptr, ptr} undef, ptr %a.data.141, 0
  %fat.149 = insertvalue {ptr, ptr} %fat.data.148, ptr %a.bounds.140, 1
  %t151 = call i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t79, {ptr, ptr} %fat.149, i8 0)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t151, ptr %last_s12331
  ; [sparrow-s3.adb:79:10]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i32, ptr %first_s12330, !range !7
  %t153 = add i32 0, 0
  %t154 = icmp eq i32 %t152, %t153
  %t155 = zext i1 %t154 to i8
  %t156 = icmp ne i8 %t155, 0
  br label %Lorelse_check189
Lorelse_check189:
  br i1 %t156, label %Lorelse_done188, label %Lorelse_right187
Lorelse_right187:
  %t157 = load i32, ptr %last_s12331, !range !7
  %t158 = load i32, ptr %first_s12330, !range !7
  %t159 = icmp slt i32 %t157, %t158
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br label %Lorelse_merge190
Lorelse_merge190:
  br label %Lorelse_done188
Lorelse_done188:
  %t162 = phi i1 [ true, %Lorelse_check189 ], [ %t161, %Lorelse_merge190 ]
  %t163 = zext i1 %t162 to i8
  %t164 = icmp ne i8 %t163, 0
  br i1 %t164, label %L191, label %L192  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L191:
  ; [sparrow-s3.adb:80:13]
  ; RETURN from Element
  %t165 = getelementptr [0 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.166 = insertvalue {ptr, ptr} undef, ptr %t165, 0
  %fat.167 = insertvalue {ptr, ptr} %fat.data.166, ptr @.bnd41, 1
  %a.data.168 = extractvalue {ptr, ptr} %fat.167, 0
  %a.bounds.169 = extractvalue {ptr, ptr} %fat.167, 1
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.169, i32 0
  %a1.first.171 = load i32, ptr %a1.first.addr.170
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.169, i32 1
  %a1.last.173 = load i32, ptr %a1.last.addr.172
  %t174 = sext i32 %a1.first.171 to i64
  %t175 = sext i32 %a1.last.173 to i64
  %t176 = sub i64 %t175, %t174
  %t177 = add i64 %t176, 1
  %t178 = icmp sgt i64 %t174, %t175
  %t179 = select i1 %t178, i64 0, i64 %t177
  %t180 = mul i64 %t179, 1
  %a.block.bytes.181 = add i64 %t180, 8  ; bounds and elements together
  %a.bounds.182 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.181)
  %a.data.183 = getelementptr i8, ptr %a.bounds.182, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.182, ptr %a.bounds.169, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.183, ptr %a.data.168, i64 %t180, i1 false)
  %fat.data.184 = insertvalue {ptr, ptr} undef, ptr %a.data.183, 0
  %fat.185 = insertvalue {ptr, ptr} %fat.data.184, ptr %a.bounds.182, 1
  ret {ptr, ptr} %fat.185
L192:
  br label %L186
  ; -- END IF
L186:
  ; [sparrow-s3.adb:82:10]
  ; RETURN from Element
  ; apply Body_Text (symbol)
  %t186 = load {ptr, ptr}, ptr %__frame.body_text_s12327
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = load i32, ptr %first_s12330, !range !7
  %t195 = load {ptr, ptr}, ptr %name_s12329
  %a.bounds.196 = extractvalue {ptr, ptr} %t195, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t201 = sext i32 %a1.first.198 to i64
  %t202 = sext i32 %a1.last.200 to i64
  %t203 = sub i64 %t202, %t201
  %t204 = add i64 %t203, 1
  %t205 = icmp sgt i64 %t201, %t202
  %t206 = select i1 %t205, i64 0, i64 %t204
  %t208 = sext i32 %t193 to i64
  %t209 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t208, i64 %t206)
  %t210 = extractvalue {i64, i1} %t209, 0
  %t211 = extractvalue {i64, i1} %t209, 1
  br i1 %t211, label %L193, label %L194, !prof !0
L193:
  br label %L183  ; arithmetic overflow
L194:
  %t212 = add i32 0, 2
  %t214 = sext i32 %t212 to i64
  %t215 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t210, i64 %t214)
  %t216 = extractvalue {i64, i1} %t215, 0
  %t217 = extractvalue {i64, i1} %t215, 1
  br i1 %t217, label %L195, label %L196, !prof !0
L195:
  br label %L183  ; arithmetic overflow
L196:
  %t218 = load i32, ptr %last_s12331, !range !7
  %t219 = add i32 0, 1
  %t221 = sub nsw i32 %t218, %t219  ; wrapping here is erroneous or impossible
  %t222 = trunc i64 %t216 to i32
  %t223 = icmp slt i32 %t222, %a1.first.190
  %t224 = icmp sgt i32 %t222, %a1.last.192
  %t225 = or i1 %t223, %t224
  %t226 = icmp slt i32 %t221, %a1.first.190
  %t227 = or i1 %t225, %t226
  %t228 = icmp sgt i32 %t221, %a1.last.192
  %t229 = or i1 %t227, %t228
  %t230 = icmp sle i32 %t222, %t221
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L197, label %L198, !prof !0
L197:
  br label %L183  ; slice bound outside array
L198:
  %t232 = sub i32 %t222, %a1.first.190
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.187, i32 %t232  ; &A (slice'FIRST)
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t222, ptr %a1.first.addr.235
  %a1.last.addr.236 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t221, ptr %a1.last.addr.236
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr %a.bounds.slot, 1
  %a.data.239 = extractvalue {ptr, ptr} %fat.238, 0
  %a.bounds.240 = extractvalue {ptr, ptr} %fat.238, 1
  %a1.first.addr.241 = getelementptr inbounds i32, ptr %a.bounds.240, i32 0
  %a1.first.242 = load i32, ptr %a1.first.addr.241
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.240, i32 1
  %a1.last.244 = load i32, ptr %a1.last.addr.243
  %t245 = sext i32 %a1.first.242 to i64
  %t246 = sext i32 %a1.last.244 to i64
  %t247 = sub i64 %t246, %t245
  %t248 = add i64 %t247, 1
  %t249 = icmp sgt i64 %t245, %t246
  %t250 = select i1 %t249, i64 0, i64 %t248
  %t251 = mul i64 %t250, 1
  %a.block.bytes.252 = add i64 %t251, 8  ; bounds and elements together
  %a.bounds.253 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.252)
  %a.data.254 = getelementptr i8, ptr %a.bounds.253, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.253, ptr %a.bounds.240, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.254, ptr %a.data.239, i64 %t251, i1 false)
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %a.data.254, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr %a.bounds.253, 1
  ret {ptr, ptr} %fat.256
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-s3.adb:94:4]
; ============================================================
define void @sparrow__s3__send_s3848941921(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(1677) %p3, {ptr, ptr} %p4, {ptr, ptr} %p5) {
entry:
  %method_s12335 = alloca {ptr, ptr}
  %key_s12336 = alloca {ptr, ptr}
  %content_s12338 = alloca {ptr, ptr}
  %media_type_s12339 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %stamp_s12340 = alloca {ptr, ptr}
  %hash_s12341 = alloca {ptr, ptr}
  %path_s12342 = alloca {ptr, ptr}
  %token_s12343 = alloca {ptr, ptr}
  %headers_s12344 = alloca {ptr, ptr}
  %t56 = alloca i1  ; whether the elements agree
  %t83 = alloca i8
  %t180 = alloca i1  ; whether the elements agree
  %t195 = alloca i8
  %t269 = alloca i8
  %t296 = alloca i8
  %signed_s12345 = alloca {ptr, ptr}
  %sent_s12346 = alloca {ptr, ptr}
  %t509 = alloca i1  ; whether the elements agree
  %t536 = alloca i8
  %t627 = alloca i8
  %t648 = alloca i8
  %t998 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L200, label %L199, !prof !1  ; stack extent probe
L199:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L200
L200:
  %where_s12334 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %method_s12335
  store {ptr, ptr} %p2, ptr %key_s12336
  %answer_s12337 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store {ptr, ptr} %p4, ptr %content_s12338
  store {ptr, ptr} %p5, ptr %media_type_s12339
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-s3.adb:102:7]
  ; CONST Stamp : {ptr, ptr}
  ; apply Amz_Date (function)
  %t7 = call i64 @sparrow__s3__now_s3240360202()
  %t8 = call {ptr, ptr} @sparrow__s3__signatures__amz_date_s3849867844(i64 %t7)
  store {ptr, ptr} %t8, ptr %stamp_s12340  ; the object IS the result
  ; [sparrow-s3.adb:103:7]
  ; CONST Hash : {ptr, ptr}
  ; apply Payload_Hash (function)
  %t9 = load {ptr, ptr}, ptr %content_s12338
  %t10 = call {ptr, ptr} @sparrow__s3__signatures__payload_hash_s2511072277({ptr, ptr} %t9)
  store {ptr, ptr} %t10, ptr %hash_s12341  ; the object IS the result
  ; [sparrow-s3.adb:104:7]
  ; CONST Path : {ptr, ptr}
  ; apply Path_Of (function)
  %t12 = load {ptr, ptr}, ptr %key_s12336
  %t13 = call {ptr, ptr} @sparrow__s3__path_of_s2939395654(ptr %where_s12334, {ptr, ptr} %t12)
  store {ptr, ptr} %t13, ptr %path_s12342  ; the object IS the result
  ; [sparrow-s3.adb:105:7]
  ; CONST Token : {ptr, ptr}
  ; apply To_Str (function)
  %t15 = getelementptr i8, ptr %where_s12334, i64 144  ; field
  %t16 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t15)
  store {ptr, ptr} %t16, ptr %token_s12343  ; the object IS the result
  ; [sparrow-s3.adb:106:7]
  ; CONST Headers : {ptr, ptr}
  %t17 = getelementptr [5 x i8], ptr @.str44, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd42, 1
  ; apply To_Str (function)
  %t21 = getelementptr i8, ptr %where_s12334, i64 24  ; field
  %t22 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t21)
  ; [sparrow-s3.adb:108:12]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t24 = load {ptr, ptr}, ptr %media_type_s12339
  %t25 = getelementptr [0 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.26 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.27 = insertvalue {ptr, ptr} %fat.data.26, ptr @.bnd43, 1
  %a.bounds = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t33 = sext i32 %a1.first to i64
  %t34 = sext i32 %a1.last to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %a.bounds.39 = extractvalue {ptr, ptr} %fat.27, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last.43 = load i32, ptr %a1.last.addr.42
  %t44 = sext i32 %a1.first.41 to i64
  %t45 = sext i32 %a1.last.43 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = icmp eq i64 %t38, %t49
  %a.data = extractvalue {ptr, ptr} %t24, 0
  %a.data.52 = extractvalue {ptr, ptr} %fat.27, 0
  %t53 = icmp eq i64 %t38, 0
  %t54 = icmp eq i64 %t49, 0
  %t55 = and i1 %t53, %t54
  store i1 %t50, ptr %t56
  br i1 %t50, label %L202, label %L203
L202:
  %t57 = call i32 @memcmp (ptr %a.data, ptr %a.data.52, i64 %t38)
  %t58 = icmp eq i32 %t57, 0
  store i1 %t58, ptr %t56
  br label %L203
L203:
  %t59 = load i1, ptr %t56
  %t60 = or i1 %t55, %t59
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L204, label %L205  ; IF expression condition
L204:
  %t63 = getelementptr [0 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %t63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr @.bnd44, 1
  br label %L206
L206:
  br label %L201
L205:
  %t66 = getelementptr [13 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd45, 1
  %t69 = load {ptr, ptr}, ptr %media_type_s12339
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.68, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %a.data.76 = extractvalue {ptr, ptr} %fat.68, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %a.data.82 = extractvalue {ptr, ptr} %t69, 0
  store i8 10, ptr %t83
  %fat.data.84 = insertvalue {ptr, ptr} undef, ptr %t83, 0
  %fat.85 = insertvalue {ptr, ptr} %fat.data.84, ptr @.bnd46, 1
  %a.bounds.86 = extractvalue {ptr, ptr} %fat.85, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %a.data.91 = extractvalue {ptr, ptr} %fat.85, 0
  %t92 = sext i32 %a1.first.73 to i64
  %t93 = sext i32 %a1.last.75 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = sext i32 %a1.first.79 to i64
  %t99 = sext i32 %a1.last.81 to i64
  %t100 = sub i64 %t99, %t98
  %t101 = add i64 %t100, 1
  %t102 = icmp sgt i64 %t98, %t99
  %t103 = select i1 %t102, i64 0, i64 %t101
  %t104 = add i64 %t97, %t103
  %t105 = sext i32 %a1.first.88 to i64
  %t106 = sext i32 %a1.last.90 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = add i64 %t104, %t110
  %t112 = icmp eq i64 %t97, 0
  %t113 = select i1 %t112, i32 %a1.first.79, i32 %a1.first.73  ; result low (null-left → right's low)
  %t114 = icmp eq i64 %t104, 0
  %t115 = select i1 %t114, i32 %a1.first.88, i32 %t113  ; result low (null-left → right's low)
  %t116 = sext i32 %t115 to i64
  %t117 = add i64 %t116, %t111
  %t118 = sub i64 %t117, 1  ; low + total_len - 1
  %t119 = sext i32 %a1.last.90 to i64
  %t120 = select i1 %t114, i64 %t119, i64 %t118  ; result high (null-left → right's high)
  %t121 = icmp ne i64 %t111, 0
  %t123 = sext i32 2147483647 to i64
  %t124 = icmp sgt i64 %t120, %t123
  %t125 = and i1 %t124, %t121  ; upper-bound check (non-null result)
  br i1 %t125, label %L207, label %L208, !prof !0
L207:
  br label %L209
L209:
  %t126 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t126)  ; catenation result upper bound exceeds index subtype
  unreachable
L208:
  %a.block.bytes = add i64 %t111, 8  ; bounds and elements together
  %a.bounds.128 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.129 = getelementptr i8, ptr %a.bounds.128, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.129, ptr %a.data.76, i64 %t97, i1 false)
  %t130 = getelementptr i8, ptr %a.data.129, i64 %t97
  call void @llvm.memcpy.p0.p0.i64(ptr %t130, ptr %a.data.82, i64 %t103, i1 false)
  %t131 = add i64 %t97, %t103  ; past operand 2
  %t132 = getelementptr i8, ptr %a.data.129, i64 %t131
  call void @llvm.memcpy.p0.p0.i64(ptr %t132, ptr %a.data.91, i64 %t110, i1 false)
  %t133 = trunc i64 %t120 to i32
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  store i32 %t115, ptr %a1.first.addr.134
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.128, i32 1
  store i32 %t133, ptr %a1.last.addr.135
  %fat.data.136 = insertvalue {ptr, ptr} undef, ptr %a.data.129, 0
  %fat.137 = insertvalue {ptr, ptr} %fat.data.136, ptr %a.bounds.128, 1
  br label %L210
L210:
  br label %L201
L201:
  %t138 = phi {ptr, ptr} [ %fat.65, %L206 ], [ %fat.137, %L210 ]
  %t139 = getelementptr [21 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.140 = insertvalue {ptr, ptr} undef, ptr %t139, 0
  %fat.141 = insertvalue {ptr, ptr} %fat.data.140, ptr @.bnd47, 1
  %t142 = load {ptr, ptr}, ptr %hash_s12341
  %t144 = getelementptr [11 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.145 = insertvalue {ptr, ptr} undef, ptr %t144, 0
  %fat.146 = insertvalue {ptr, ptr} %fat.data.145, ptr @.bnd48, 1
  %t147 = load {ptr, ptr}, ptr %stamp_s12340
  ; [sparrow-s3.adb:111:12]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t148 = load {ptr, ptr}, ptr %token_s12343
  %t149 = getelementptr [0 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %t149, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr @.bnd49, 1
  %a.bounds.152 = extractvalue {ptr, ptr} %t148, 1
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
  %a.bounds.163 = extractvalue {ptr, ptr} %fat.151, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = sext i32 %a1.first.165 to i64
  %t169 = sext i32 %a1.last.167 to i64
  %t170 = sub i64 %t169, %t168
  %t171 = add i64 %t170, 1
  %t172 = icmp sgt i64 %t168, %t169
  %t173 = select i1 %t172, i64 0, i64 %t171
  %t174 = icmp eq i64 %t162, %t173
  %a.data.175 = extractvalue {ptr, ptr} %t148, 0
  %a.data.176 = extractvalue {ptr, ptr} %fat.151, 0
  %t177 = icmp eq i64 %t162, 0
  %t178 = icmp eq i64 %t173, 0
  %t179 = and i1 %t177, %t178
  store i1 %t174, ptr %t180
  br i1 %t174, label %L212, label %L213
L212:
  %t181 = call i32 @memcmp (ptr %a.data.175, ptr %a.data.176, i64 %t162)
  %t182 = icmp eq i32 %t181, 0
  store i1 %t182, ptr %t180
  br label %L213
L213:
  %t183 = load i1, ptr %t180
  %t184 = or i1 %t179, %t183
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br i1 %t186, label %L214, label %L215  ; IF expression condition
L214:
  %t187 = getelementptr [0 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %t187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr @.bnd50, 1
  br label %L216
L216:
  br label %L211
L215:
  %t191 = getelementptr [21 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd51, 1
  %t194 = load {ptr, ptr}, ptr %token_s12343
  store i8 10, ptr %t195
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %t195, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr @.bnd52, 1
  %a.bounds.198 = extractvalue {ptr, ptr} %fat.197, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %a.data.203 = extractvalue {ptr, ptr} %fat.197, 0
  %a.bounds.204 = extractvalue {ptr, ptr} %fat.193, 1
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.204, i32 0
  %a1.first.206 = load i32, ptr %a1.first.addr.205
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.204, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %a.data.209 = extractvalue {ptr, ptr} %fat.193, 0
  %a.bounds.210 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %a.data.215 = extractvalue {ptr, ptr} %t194, 0
  %t216 = sext i32 %a1.first.200 to i64
  %t217 = sext i32 %a1.last.202 to i64
  %t218 = sub i64 %t217, %t216
  %t219 = add i64 %t218, 1
  %t220 = icmp sgt i64 %t216, %t217
  %t221 = select i1 %t220, i64 0, i64 %t219
  %t222 = sext i32 %a1.first.206 to i64
  %t223 = sext i32 %a1.last.208 to i64
  %t224 = sub i64 %t223, %t222
  %t225 = add i64 %t224, 1
  %t226 = icmp sgt i64 %t222, %t223
  %t227 = select i1 %t226, i64 0, i64 %t225
  %t228 = add i64 %t221, %t227
  %t229 = sext i32 %a1.first.212 to i64
  %t230 = sext i32 %a1.last.214 to i64
  %t231 = sub i64 %t230, %t229
  %t232 = add i64 %t231, 1
  %t233 = icmp sgt i64 %t229, %t230
  %t234 = select i1 %t233, i64 0, i64 %t232
  %t235 = add i64 %t228, %t234
  %t237 = sext i32 1 to i64
  %t238 = add i64 %t237, %t235
  %t239 = sub i64 %t238, 1  ; low + total_len - 1
  %t240 = icmp ne i64 %t235, 0
  %t242 = sext i32 2147483647 to i64
  %t243 = icmp sgt i64 %t239, %t242
  %t244 = and i1 %t243, %t240  ; upper-bound check (non-null result)
  br i1 %t244, label %L217, label %L218, !prof !0
L217:
  br label %L209  ; catenation result upper bound exceeds index subtype
L218:
  %a.block.bytes.245 = add i64 %t235, 8  ; bounds and elements together
  %a.bounds.246 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.245)
  %a.data.247 = getelementptr i8, ptr %a.bounds.246, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.247, ptr %a.data.203, i64 %t221, i1 false)
  %t248 = getelementptr i8, ptr %a.data.247, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t248, ptr %a.data.209, i64 %t227, i1 false)
  %t249 = add i64 %t221, %t227  ; past operand 2
  %t250 = getelementptr i8, ptr %a.data.247, i64 %t249
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.215, i64 %t234, i1 false)
  %t251 = trunc i64 %t239 to i32
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.246, i32 0
  store i32 1, ptr %a1.first.addr.252
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.246, i32 1
  store i32 %t251, ptr %a1.last.addr.253
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %a.data.247, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr %a.bounds.246, 1
  br label %L219
L219:
  br label %L211
L211:
  %t256 = phi {ptr, ptr} [ %fat.189, %L216 ], [ %fat.255, %L219 ]
  %a.bounds.257 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %a.data.262 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.263 = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr.264 = getelementptr inbounds i32, ptr %a.bounds.263, i32 0
  %a1.first.265 = load i32, ptr %a1.first.addr.264
  %a1.last.addr.266 = getelementptr inbounds i32, ptr %a.bounds.263, i32 1
  %a1.last.267 = load i32, ptr %a1.last.addr.266
  %a.data.268 = extractvalue {ptr, ptr} %t22, 0
  store i8 10, ptr %t269
  %fat.data.270 = insertvalue {ptr, ptr} undef, ptr %t269, 0
  %fat.271 = insertvalue {ptr, ptr} %fat.data.270, ptr @.bnd53, 1
  %a.bounds.272 = extractvalue {ptr, ptr} %fat.271, 1
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  %a1.first.274 = load i32, ptr %a1.first.addr.273
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  %a1.last.276 = load i32, ptr %a1.last.addr.275
  %a.data.277 = extractvalue {ptr, ptr} %fat.271, 0
  %a.bounds.278 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.279 = getelementptr inbounds i32, ptr %a.bounds.278, i32 0
  %a1.first.280 = load i32, ptr %a1.first.addr.279
  %a1.last.addr.281 = getelementptr inbounds i32, ptr %a.bounds.278, i32 1
  %a1.last.282 = load i32, ptr %a1.last.addr.281
  %a.data.283 = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.284 = extractvalue {ptr, ptr} %fat.141, 1
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.284, i32 0
  %a1.first.286 = load i32, ptr %a1.first.addr.285
  %a1.last.addr.287 = getelementptr inbounds i32, ptr %a.bounds.284, i32 1
  %a1.last.288 = load i32, ptr %a1.last.addr.287
  %a.data.289 = extractvalue {ptr, ptr} %fat.141, 0
  %a.bounds.290 = extractvalue {ptr, ptr} %t142, 1
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 0
  %a1.first.292 = load i32, ptr %a1.first.addr.291
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.294 = load i32, ptr %a1.last.addr.293
  %a.data.295 = extractvalue {ptr, ptr} %t142, 0
  store i8 10, ptr %t296
  %fat.data.297 = insertvalue {ptr, ptr} undef, ptr %t296, 0
  %fat.298 = insertvalue {ptr, ptr} %fat.data.297, ptr @.bnd54, 1
  %a.bounds.299 = extractvalue {ptr, ptr} %fat.298, 1
  %a1.first.addr.300 = getelementptr inbounds i32, ptr %a.bounds.299, i32 0
  %a1.first.301 = load i32, ptr %a1.first.addr.300
  %a1.last.addr.302 = getelementptr inbounds i32, ptr %a.bounds.299, i32 1
  %a1.last.303 = load i32, ptr %a1.last.addr.302
  %a.data.304 = extractvalue {ptr, ptr} %fat.298, 0
  %a.bounds.305 = extractvalue {ptr, ptr} %fat.146, 1
  %a1.first.addr.306 = getelementptr inbounds i32, ptr %a.bounds.305, i32 0
  %a1.first.307 = load i32, ptr %a1.first.addr.306
  %a1.last.addr.308 = getelementptr inbounds i32, ptr %a.bounds.305, i32 1
  %a1.last.309 = load i32, ptr %a1.last.addr.308
  %a.data.310 = extractvalue {ptr, ptr} %fat.146, 0
  %a.bounds.311 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.312 = getelementptr inbounds i32, ptr %a.bounds.311, i32 0
  %a1.first.313 = load i32, ptr %a1.first.addr.312
  %a1.last.addr.314 = getelementptr inbounds i32, ptr %a.bounds.311, i32 1
  %a1.last.315 = load i32, ptr %a1.last.addr.314
  %a.data.316 = extractvalue {ptr, ptr} %t147, 0
  %a.bounds.317 = extractvalue {ptr, ptr} %t256, 1
  %a1.first.addr.318 = getelementptr inbounds i32, ptr %a.bounds.317, i32 0
  %a1.first.319 = load i32, ptr %a1.first.addr.318
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.317, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %a.data.322 = extractvalue {ptr, ptr} %t256, 0
  %t323 = sext i32 %a1.first.259 to i64
  %t324 = sext i32 %a1.last.261 to i64
  %t325 = sub i64 %t324, %t323
  %t326 = add i64 %t325, 1
  %t327 = icmp sgt i64 %t323, %t324
  %t328 = select i1 %t327, i64 0, i64 %t326
  %t329 = sext i32 %a1.first.265 to i64
  %t330 = sext i32 %a1.last.267 to i64
  %t331 = sub i64 %t330, %t329
  %t332 = add i64 %t331, 1
  %t333 = icmp sgt i64 %t329, %t330
  %t334 = select i1 %t333, i64 0, i64 %t332
  %t335 = add i64 %t328, %t334
  %t336 = sext i32 %a1.first.274 to i64
  %t337 = sext i32 %a1.last.276 to i64
  %t338 = sub i64 %t337, %t336
  %t339 = add i64 %t338, 1
  %t340 = icmp sgt i64 %t336, %t337
  %t341 = select i1 %t340, i64 0, i64 %t339
  %t342 = add i64 %t335, %t341
  %t343 = sext i32 %a1.first.280 to i64
  %t344 = sext i32 %a1.last.282 to i64
  %t345 = sub i64 %t344, %t343
  %t346 = add i64 %t345, 1
  %t347 = icmp sgt i64 %t343, %t344
  %t348 = select i1 %t347, i64 0, i64 %t346
  %t349 = add i64 %t342, %t348
  %t350 = sext i32 %a1.first.286 to i64
  %t351 = sext i32 %a1.last.288 to i64
  %t352 = sub i64 %t351, %t350
  %t353 = add i64 %t352, 1
  %t354 = icmp sgt i64 %t350, %t351
  %t355 = select i1 %t354, i64 0, i64 %t353
  %t356 = add i64 %t349, %t355
  %t357 = sext i32 %a1.first.292 to i64
  %t358 = sext i32 %a1.last.294 to i64
  %t359 = sub i64 %t358, %t357
  %t360 = add i64 %t359, 1
  %t361 = icmp sgt i64 %t357, %t358
  %t362 = select i1 %t361, i64 0, i64 %t360
  %t363 = add i64 %t356, %t362
  %t364 = sext i32 %a1.first.301 to i64
  %t365 = sext i32 %a1.last.303 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = add i64 %t363, %t369
  %t371 = sext i32 %a1.first.307 to i64
  %t372 = sext i32 %a1.last.309 to i64
  %t373 = sub i64 %t372, %t371
  %t374 = add i64 %t373, 1
  %t375 = icmp sgt i64 %t371, %t372
  %t376 = select i1 %t375, i64 0, i64 %t374
  %t377 = add i64 %t370, %t376
  %t378 = sext i32 %a1.first.313 to i64
  %t379 = sext i32 %a1.last.315 to i64
  %t380 = sub i64 %t379, %t378
  %t381 = add i64 %t380, 1
  %t382 = icmp sgt i64 %t378, %t379
  %t383 = select i1 %t382, i64 0, i64 %t381
  %t384 = add i64 %t377, %t383
  %t385 = sext i32 %a1.first.319 to i64
  %t386 = sext i32 %a1.last.321 to i64
  %t387 = sub i64 %t386, %t385
  %t388 = add i64 %t387, 1
  %t389 = icmp sgt i64 %t385, %t386
  %t390 = select i1 %t389, i64 0, i64 %t388
  %t391 = add i64 %t384, %t390
  %t392 = icmp eq i64 %t328, 0
  %t393 = select i1 %t392, i32 %a1.first.265, i32 %a1.first.259  ; result low (null-left → right's low)
  %t394 = icmp eq i64 %t335, 0
  %t395 = select i1 %t394, i32 %a1.first.274, i32 %t393  ; result low (null-left → right's low)
  %t396 = icmp eq i64 %t342, 0
  %t397 = select i1 %t396, i32 %a1.first.280, i32 %t395  ; result low (null-left → right's low)
  %t398 = icmp eq i64 %t349, 0
  %t399 = select i1 %t398, i32 %a1.first.286, i32 %t397  ; result low (null-left → right's low)
  %t400 = icmp eq i64 %t356, 0
  %t401 = select i1 %t400, i32 %a1.first.292, i32 %t399  ; result low (null-left → right's low)
  %t402 = icmp eq i64 %t363, 0
  %t403 = select i1 %t402, i32 %a1.first.301, i32 %t401  ; result low (null-left → right's low)
  %t404 = icmp eq i64 %t370, 0
  %t405 = select i1 %t404, i32 %a1.first.307, i32 %t403  ; result low (null-left → right's low)
  %t406 = icmp eq i64 %t377, 0
  %t407 = select i1 %t406, i32 %a1.first.313, i32 %t405  ; result low (null-left → right's low)
  %t408 = icmp eq i64 %t384, 0
  %t409 = select i1 %t408, i32 %a1.first.319, i32 %t407  ; result low (null-left → right's low)
  %t410 = sext i32 %t409 to i64
  %t411 = add i64 %t410, %t391
  %t412 = sub i64 %t411, 1  ; low + total_len - 1
  %t413 = sext i32 %a1.last.321 to i64
  %t414 = select i1 %t408, i64 %t413, i64 %t412  ; result high (null-left → right's high)
  %t415 = icmp ne i64 %t391, 0
  %t417 = sext i32 2147483647 to i64
  %t418 = icmp sgt i64 %t414, %t417
  %t419 = and i1 %t418, %t415  ; upper-bound check (non-null result)
  br i1 %t419, label %L220, label %L221, !prof !0
L220:
  br label %L209  ; catenation result upper bound exceeds index subtype
L221:
  %a.block.bytes.420 = add i64 %t391, 8  ; bounds and elements together
  %stack.now.421 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.422 = ptrtoint ptr %stack.now.421 to i64
  %frame.reaches = sub i64 %stack.now.addr.422, %a.block.bytes.420  ; where this frame reaches
  %stack.floor.424 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.425 = icmp ugt i64 %frame.reaches, %stack.floor.424
  br i1 %stack.fits.425, label %L223, label %L222, !prof !1  ; stack extent probe
L222:
  call void @__ada_stack_check(i64 %a.block.bytes.420)  ; storage exhaustion check
  br label %L223
L223:
  %t426 = alloca i8, i64 %a.block.bytes.420, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t426)
  %a.data.427 = getelementptr i8, ptr %t426, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.427, ptr %a.data.262, i64 %t328, i1 false)
  %t428 = getelementptr i8, ptr %a.data.427, i64 %t328
  call void @llvm.memcpy.p0.p0.i64(ptr %t428, ptr %a.data.268, i64 %t334, i1 false)
  %t429 = add i64 %t328, %t334  ; past operand 2
  %t430 = getelementptr i8, ptr %a.data.427, i64 %t429
  call void @llvm.memcpy.p0.p0.i64(ptr %t430, ptr %a.data.277, i64 %t341, i1 false)
  %t431 = add i64 %t429, %t341  ; past operand 3
  %t432 = getelementptr i8, ptr %a.data.427, i64 %t431
  call void @llvm.memcpy.p0.p0.i64(ptr %t432, ptr %a.data.283, i64 %t348, i1 false)
  %t433 = add i64 %t431, %t348  ; past operand 4
  %t434 = getelementptr i8, ptr %a.data.427, i64 %t433
  call void @llvm.memcpy.p0.p0.i64(ptr %t434, ptr %a.data.289, i64 %t355, i1 false)
  %t435 = add i64 %t433, %t355  ; past operand 5
  %t436 = getelementptr i8, ptr %a.data.427, i64 %t435
  call void @llvm.memcpy.p0.p0.i64(ptr %t436, ptr %a.data.295, i64 %t362, i1 false)
  %t437 = add i64 %t435, %t362  ; past operand 6
  %t438 = getelementptr i8, ptr %a.data.427, i64 %t437
  call void @llvm.memcpy.p0.p0.i64(ptr %t438, ptr %a.data.304, i64 %t369, i1 false)
  %t439 = add i64 %t437, %t369  ; past operand 7
  %t440 = getelementptr i8, ptr %a.data.427, i64 %t439
  call void @llvm.memcpy.p0.p0.i64(ptr %t440, ptr %a.data.310, i64 %t376, i1 false)
  %t441 = add i64 %t439, %t376  ; past operand 8
  %t442 = getelementptr i8, ptr %a.data.427, i64 %t441
  call void @llvm.memcpy.p0.p0.i64(ptr %t442, ptr %a.data.316, i64 %t383, i1 false)
  %t443 = add i64 %t441, %t383  ; past operand 9
  %t444 = getelementptr i8, ptr %a.data.427, i64 %t443
  call void @llvm.memcpy.p0.p0.i64(ptr %t444, ptr %a.data.322, i64 %t390, i1 false)
  %t445 = trunc i64 %t414 to i32
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %t426, i32 0
  store i32 %t409, ptr %a1.first.addr.446
  %a1.last.addr.447 = getelementptr inbounds i32, ptr %t426, i32 1
  store i32 %t445, ptr %a1.last.addr.447
  %fat.data.448 = insertvalue {ptr, ptr} undef, ptr %a.data.427, 0
  %fat.449 = insertvalue {ptr, ptr} %fat.data.448, ptr %t426, 1
  store {ptr, ptr} %fat.449, ptr %headers_s12344  ; the object IS the result
  ; [sparrow-s3.adb:112:7]
  ; CONST Signed : {ptr, ptr}
  ; apply Signature (function)
  ; apply To_Str (function)
  %t451 = getelementptr i8, ptr %where_s12334, i64 120  ; field
  %t452 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t451)
  ; apply To_Str (function)
  %t454 = getelementptr i8, ptr %where_s12334, i64 72  ; field
  %t455 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t454)
  %t456 = load {ptr, ptr}, ptr @sparrow__s3__service
  %t457 = load {ptr, ptr}, ptr %stamp_s12340
  ; apply Canonical_Request (function)
  %t458 = load {ptr, ptr}, ptr %method_s12335
  %t459 = load {ptr, ptr}, ptr %path_s12342
  %t460 = getelementptr [0 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.461 = insertvalue {ptr, ptr} undef, ptr %t460, 0
  %fat.462 = insertvalue {ptr, ptr} %fat.data.461, ptr @.bnd55, 1
  %t463 = load {ptr, ptr}, ptr %headers_s12344
  %t464 = load {ptr, ptr}, ptr %hash_s12341
  %t465 = call {ptr, ptr} @sparrow__s3__signatures__canonical_request_s3907317785({ptr, ptr} %t458, {ptr, ptr} %t459, {ptr, ptr} %fat.462, {ptr, ptr} %t463, {ptr, ptr} %t464)
  %t466 = call {ptr, ptr} @sparrow__s3__signatures__signature_s3907317785({ptr, ptr} %t452, {ptr, ptr} %t455, {ptr, ptr} %t456, {ptr, ptr} %t457, {ptr, ptr} %t465)
  store {ptr, ptr} %t466, ptr %signed_s12345  ; the object IS the result
  ; [sparrow-s3.adb:115:7]
  ; CONST Sent : {ptr, ptr}
  %t467 = getelementptr [22 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.468 = insertvalue {ptr, ptr} undef, ptr %t467, 0
  %fat.469 = insertvalue {ptr, ptr} %fat.data.468, ptr @.bnd56, 1
  %t470 = load {ptr, ptr}, ptr %hash_s12341
  %t472 = getelementptr [12 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.473 = insertvalue {ptr, ptr} undef, ptr %t472, 0
  %fat.474 = insertvalue {ptr, ptr} %fat.data.473, ptr @.bnd57, 1
  %t475 = load {ptr, ptr}, ptr %stamp_s12340
  ; [sparrow-s3.adb:117:12]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t477 = load {ptr, ptr}, ptr %token_s12343
  %t478 = getelementptr [0 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.479 = insertvalue {ptr, ptr} undef, ptr %t478, 0
  %fat.480 = insertvalue {ptr, ptr} %fat.data.479, ptr @.bnd58, 1
  %a.bounds.481 = extractvalue {ptr, ptr} %t477, 1
  %a1.first.addr.482 = getelementptr inbounds i32, ptr %a.bounds.481, i32 0
  %a1.first.483 = load i32, ptr %a1.first.addr.482
  %a1.last.addr.484 = getelementptr inbounds i32, ptr %a.bounds.481, i32 1
  %a1.last.485 = load i32, ptr %a1.last.addr.484
  %t486 = sext i32 %a1.first.483 to i64
  %t487 = sext i32 %a1.last.485 to i64
  %t488 = sub i64 %t487, %t486
  %t489 = add i64 %t488, 1
  %t490 = icmp sgt i64 %t486, %t487
  %t491 = select i1 %t490, i64 0, i64 %t489
  %a.bounds.492 = extractvalue {ptr, ptr} %fat.480, 1
  %a1.first.addr.493 = getelementptr inbounds i32, ptr %a.bounds.492, i32 0
  %a1.first.494 = load i32, ptr %a1.first.addr.493
  %a1.last.addr.495 = getelementptr inbounds i32, ptr %a.bounds.492, i32 1
  %a1.last.496 = load i32, ptr %a1.last.addr.495
  %t497 = sext i32 %a1.first.494 to i64
  %t498 = sext i32 %a1.last.496 to i64
  %t499 = sub i64 %t498, %t497
  %t500 = add i64 %t499, 1
  %t501 = icmp sgt i64 %t497, %t498
  %t502 = select i1 %t501, i64 0, i64 %t500
  %t503 = icmp eq i64 %t491, %t502
  %a.data.504 = extractvalue {ptr, ptr} %t477, 0
  %a.data.505 = extractvalue {ptr, ptr} %fat.480, 0
  %t506 = icmp eq i64 %t491, 0
  %t507 = icmp eq i64 %t502, 0
  %t508 = and i1 %t506, %t507
  store i1 %t503, ptr %t509
  br i1 %t503, label %L225, label %L226
L225:
  %t510 = call i32 @memcmp (ptr %a.data.504, ptr %a.data.505, i64 %t491)
  %t511 = icmp eq i32 %t510, 0
  store i1 %t511, ptr %t509
  br label %L226
L226:
  %t512 = load i1, ptr %t509
  %t513 = or i1 %t508, %t512
  %t514 = zext i1 %t513 to i8
  %t515 = icmp ne i8 %t514, 0
  br i1 %t515, label %L227, label %L228  ; IF expression condition
L227:
  %t516 = getelementptr [0 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.517 = insertvalue {ptr, ptr} undef, ptr %t516, 0
  %fat.518 = insertvalue {ptr, ptr} %fat.data.517, ptr @.bnd59, 1
  br label %L229
L229:
  br label %L224
L228:
  %t519 = getelementptr [22 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.520 = insertvalue {ptr, ptr} undef, ptr %t519, 0
  %fat.521 = insertvalue {ptr, ptr} %fat.data.520, ptr @.bnd60, 1
  %t522 = load {ptr, ptr}, ptr %token_s12343
  %a.bounds.524 = extractvalue {ptr, ptr} %fat.521, 1
  %a1.first.addr.525 = getelementptr inbounds i32, ptr %a.bounds.524, i32 0
  %a1.first.526 = load i32, ptr %a1.first.addr.525
  %a1.last.addr.527 = getelementptr inbounds i32, ptr %a.bounds.524, i32 1
  %a1.last.528 = load i32, ptr %a1.last.addr.527
  %a.data.529 = extractvalue {ptr, ptr} %fat.521, 0
  %a.bounds.530 = extractvalue {ptr, ptr} %t522, 1
  %a1.first.addr.531 = getelementptr inbounds i32, ptr %a.bounds.530, i32 0
  %a1.first.532 = load i32, ptr %a1.first.addr.531
  %a1.last.addr.533 = getelementptr inbounds i32, ptr %a.bounds.530, i32 1
  %a1.last.534 = load i32, ptr %a1.last.addr.533
  %a.data.535 = extractvalue {ptr, ptr} %t522, 0
  store i8 10, ptr %t536
  %fat.data.537 = insertvalue {ptr, ptr} undef, ptr %t536, 0
  %fat.538 = insertvalue {ptr, ptr} %fat.data.537, ptr @.bnd61, 1
  %a.bounds.539 = extractvalue {ptr, ptr} %fat.538, 1
  %a1.first.addr.540 = getelementptr inbounds i32, ptr %a.bounds.539, i32 0
  %a1.first.541 = load i32, ptr %a1.first.addr.540
  %a1.last.addr.542 = getelementptr inbounds i32, ptr %a.bounds.539, i32 1
  %a1.last.543 = load i32, ptr %a1.last.addr.542
  %a.data.544 = extractvalue {ptr, ptr} %fat.538, 0
  %t545 = sext i32 %a1.first.526 to i64
  %t546 = sext i32 %a1.last.528 to i64
  %t547 = sub i64 %t546, %t545
  %t548 = add i64 %t547, 1
  %t549 = icmp sgt i64 %t545, %t546
  %t550 = select i1 %t549, i64 0, i64 %t548
  %t551 = sext i32 %a1.first.532 to i64
  %t552 = sext i32 %a1.last.534 to i64
  %t553 = sub i64 %t552, %t551
  %t554 = add i64 %t553, 1
  %t555 = icmp sgt i64 %t551, %t552
  %t556 = select i1 %t555, i64 0, i64 %t554
  %t557 = add i64 %t550, %t556
  %t558 = sext i32 %a1.first.541 to i64
  %t559 = sext i32 %a1.last.543 to i64
  %t560 = sub i64 %t559, %t558
  %t561 = add i64 %t560, 1
  %t562 = icmp sgt i64 %t558, %t559
  %t563 = select i1 %t562, i64 0, i64 %t561
  %t564 = add i64 %t557, %t563
  %t565 = icmp eq i64 %t550, 0
  %t566 = select i1 %t565, i32 %a1.first.532, i32 %a1.first.526  ; result low (null-left → right's low)
  %t567 = icmp eq i64 %t557, 0
  %t568 = select i1 %t567, i32 %a1.first.541, i32 %t566  ; result low (null-left → right's low)
  %t569 = sext i32 %t568 to i64
  %t570 = add i64 %t569, %t564
  %t571 = sub i64 %t570, 1  ; low + total_len - 1
  %t572 = sext i32 %a1.last.543 to i64
  %t573 = select i1 %t567, i64 %t572, i64 %t571  ; result high (null-left → right's high)
  %t574 = icmp ne i64 %t564, 0
  %t576 = sext i32 2147483647 to i64
  %t577 = icmp sgt i64 %t573, %t576
  %t578 = and i1 %t577, %t574  ; upper-bound check (non-null result)
  br i1 %t578, label %L230, label %L231, !prof !0
L230:
  br label %L209  ; catenation result upper bound exceeds index subtype
L231:
  %a.block.bytes.579 = add i64 %t564, 8  ; bounds and elements together
  %a.bounds.580 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.579)
  %a.data.581 = getelementptr i8, ptr %a.bounds.580, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.581, ptr %a.data.529, i64 %t550, i1 false)
  %t582 = getelementptr i8, ptr %a.data.581, i64 %t550
  call void @llvm.memcpy.p0.p0.i64(ptr %t582, ptr %a.data.535, i64 %t556, i1 false)
  %t583 = add i64 %t550, %t556  ; past operand 2
  %t584 = getelementptr i8, ptr %a.data.581, i64 %t583
  call void @llvm.memcpy.p0.p0.i64(ptr %t584, ptr %a.data.544, i64 %t563, i1 false)
  %t585 = trunc i64 %t573 to i32
  %a1.first.addr.586 = getelementptr inbounds i32, ptr %a.bounds.580, i32 0
  store i32 %t568, ptr %a1.first.addr.586
  %a1.last.addr.587 = getelementptr inbounds i32, ptr %a.bounds.580, i32 1
  store i32 %t585, ptr %a1.last.addr.587
  %fat.data.588 = insertvalue {ptr, ptr} undef, ptr %a.data.581, 0
  %fat.589 = insertvalue {ptr, ptr} %fat.data.588, ptr %a.bounds.580, 1
  br label %L232
L232:
  br label %L224
L224:
  %t590 = phi {ptr, ptr} [ %fat.518, %L229 ], [ %fat.589, %L232 ]
  %t591 = getelementptr [43 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.592 = insertvalue {ptr, ptr} undef, ptr %t591, 0
  %fat.593 = insertvalue {ptr, ptr} %fat.data.592, ptr @.bnd62, 1
  ; apply To_Str (function)
  %t595 = getelementptr i8, ptr %where_s12334, i64 96  ; field
  %t596 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t595)
  %t597 = getelementptr [1 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.598 = insertvalue {ptr, ptr} undef, ptr %t597, 0
  %fat.599 = insertvalue {ptr, ptr} %fat.data.598, ptr @.bnd63, 1
  ; apply Scope (function)
  %t600 = load {ptr, ptr}, ptr %stamp_s12340
  ; apply To_Str (function)
  %t602 = getelementptr i8, ptr %where_s12334, i64 72  ; field
  %t603 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t602)
  %t604 = load {ptr, ptr}, ptr @sparrow__s3__service
  %t605 = call {ptr, ptr} @sparrow__s3__signatures__scope_s3081327883({ptr, ptr} %t600, {ptr, ptr} %t603, {ptr, ptr} %t604)
  %t606 = getelementptr [16 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.607 = insertvalue {ptr, ptr} undef, ptr %t606, 0
  %fat.608 = insertvalue {ptr, ptr} %fat.data.607, ptr @.bnd64, 1
  ; apply Signed_Headers (function)
  %t609 = load {ptr, ptr}, ptr %headers_s12344
  %t610 = call {ptr, ptr} @sparrow__s3__signatures__signed_headers_s2511072277({ptr, ptr} %t609)
  %t611 = getelementptr [12 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.612 = insertvalue {ptr, ptr} undef, ptr %t611, 0
  %fat.613 = insertvalue {ptr, ptr} %fat.data.612, ptr @.bnd65, 1
  %t614 = load {ptr, ptr}, ptr %signed_s12345
  %a.bounds.615 = extractvalue {ptr, ptr} %fat.469, 1
  %a1.first.addr.616 = getelementptr inbounds i32, ptr %a.bounds.615, i32 0
  %a1.first.617 = load i32, ptr %a1.first.addr.616
  %a1.last.addr.618 = getelementptr inbounds i32, ptr %a.bounds.615, i32 1
  %a1.last.619 = load i32, ptr %a1.last.addr.618
  %a.data.620 = extractvalue {ptr, ptr} %fat.469, 0
  %a.bounds.621 = extractvalue {ptr, ptr} %t470, 1
  %a1.first.addr.622 = getelementptr inbounds i32, ptr %a.bounds.621, i32 0
  %a1.first.623 = load i32, ptr %a1.first.addr.622
  %a1.last.addr.624 = getelementptr inbounds i32, ptr %a.bounds.621, i32 1
  %a1.last.625 = load i32, ptr %a1.last.addr.624
  %a.data.626 = extractvalue {ptr, ptr} %t470, 0
  store i8 10, ptr %t627
  %fat.data.628 = insertvalue {ptr, ptr} undef, ptr %t627, 0
  %fat.629 = insertvalue {ptr, ptr} %fat.data.628, ptr @.bnd66, 1
  %a.bounds.630 = extractvalue {ptr, ptr} %fat.629, 1
  %a1.first.addr.631 = getelementptr inbounds i32, ptr %a.bounds.630, i32 0
  %a1.first.632 = load i32, ptr %a1.first.addr.631
  %a1.last.addr.633 = getelementptr inbounds i32, ptr %a.bounds.630, i32 1
  %a1.last.634 = load i32, ptr %a1.last.addr.633
  %a.data.635 = extractvalue {ptr, ptr} %fat.629, 0
  %a.bounds.636 = extractvalue {ptr, ptr} %fat.474, 1
  %a1.first.addr.637 = getelementptr inbounds i32, ptr %a.bounds.636, i32 0
  %a1.first.638 = load i32, ptr %a1.first.addr.637
  %a1.last.addr.639 = getelementptr inbounds i32, ptr %a.bounds.636, i32 1
  %a1.last.640 = load i32, ptr %a1.last.addr.639
  %a.data.641 = extractvalue {ptr, ptr} %fat.474, 0
  %a.bounds.642 = extractvalue {ptr, ptr} %t475, 1
  %a1.first.addr.643 = getelementptr inbounds i32, ptr %a.bounds.642, i32 0
  %a1.first.644 = load i32, ptr %a1.first.addr.643
  %a1.last.addr.645 = getelementptr inbounds i32, ptr %a.bounds.642, i32 1
  %a1.last.646 = load i32, ptr %a1.last.addr.645
  %a.data.647 = extractvalue {ptr, ptr} %t475, 0
  store i8 10, ptr %t648
  %fat.data.649 = insertvalue {ptr, ptr} undef, ptr %t648, 0
  %fat.650 = insertvalue {ptr, ptr} %fat.data.649, ptr @.bnd67, 1
  %a.bounds.651 = extractvalue {ptr, ptr} %fat.650, 1
  %a1.first.addr.652 = getelementptr inbounds i32, ptr %a.bounds.651, i32 0
  %a1.first.653 = load i32, ptr %a1.first.addr.652
  %a1.last.addr.654 = getelementptr inbounds i32, ptr %a.bounds.651, i32 1
  %a1.last.655 = load i32, ptr %a1.last.addr.654
  %a.data.656 = extractvalue {ptr, ptr} %fat.650, 0
  %a.bounds.657 = extractvalue {ptr, ptr} %t590, 1
  %a1.first.addr.658 = getelementptr inbounds i32, ptr %a.bounds.657, i32 0
  %a1.first.659 = load i32, ptr %a1.first.addr.658
  %a1.last.addr.660 = getelementptr inbounds i32, ptr %a.bounds.657, i32 1
  %a1.last.661 = load i32, ptr %a1.last.addr.660
  %a.data.662 = extractvalue {ptr, ptr} %t590, 0
  %a.bounds.663 = extractvalue {ptr, ptr} %fat.593, 1
  %a1.first.addr.664 = getelementptr inbounds i32, ptr %a.bounds.663, i32 0
  %a1.first.665 = load i32, ptr %a1.first.addr.664
  %a1.last.addr.666 = getelementptr inbounds i32, ptr %a.bounds.663, i32 1
  %a1.last.667 = load i32, ptr %a1.last.addr.666
  %a.data.668 = extractvalue {ptr, ptr} %fat.593, 0
  %a.bounds.669 = extractvalue {ptr, ptr} %t596, 1
  %a1.first.addr.670 = getelementptr inbounds i32, ptr %a.bounds.669, i32 0
  %a1.first.671 = load i32, ptr %a1.first.addr.670
  %a1.last.addr.672 = getelementptr inbounds i32, ptr %a.bounds.669, i32 1
  %a1.last.673 = load i32, ptr %a1.last.addr.672
  %a.data.674 = extractvalue {ptr, ptr} %t596, 0
  %a.bounds.675 = extractvalue {ptr, ptr} %fat.599, 1
  %a1.first.addr.676 = getelementptr inbounds i32, ptr %a.bounds.675, i32 0
  %a1.first.677 = load i32, ptr %a1.first.addr.676
  %a1.last.addr.678 = getelementptr inbounds i32, ptr %a.bounds.675, i32 1
  %a1.last.679 = load i32, ptr %a1.last.addr.678
  %a.data.680 = extractvalue {ptr, ptr} %fat.599, 0
  %a.bounds.681 = extractvalue {ptr, ptr} %t605, 1
  %a1.first.addr.682 = getelementptr inbounds i32, ptr %a.bounds.681, i32 0
  %a1.first.683 = load i32, ptr %a1.first.addr.682
  %a1.last.addr.684 = getelementptr inbounds i32, ptr %a.bounds.681, i32 1
  %a1.last.685 = load i32, ptr %a1.last.addr.684
  %a.data.686 = extractvalue {ptr, ptr} %t605, 0
  %a.bounds.687 = extractvalue {ptr, ptr} %fat.608, 1
  %a1.first.addr.688 = getelementptr inbounds i32, ptr %a.bounds.687, i32 0
  %a1.first.689 = load i32, ptr %a1.first.addr.688
  %a1.last.addr.690 = getelementptr inbounds i32, ptr %a.bounds.687, i32 1
  %a1.last.691 = load i32, ptr %a1.last.addr.690
  %a.data.692 = extractvalue {ptr, ptr} %fat.608, 0
  %a.bounds.693 = extractvalue {ptr, ptr} %t610, 1
  %a1.first.addr.694 = getelementptr inbounds i32, ptr %a.bounds.693, i32 0
  %a1.first.695 = load i32, ptr %a1.first.addr.694
  %a1.last.addr.696 = getelementptr inbounds i32, ptr %a.bounds.693, i32 1
  %a1.last.697 = load i32, ptr %a1.last.addr.696
  %a.data.698 = extractvalue {ptr, ptr} %t610, 0
  %a.bounds.699 = extractvalue {ptr, ptr} %fat.613, 1
  %a1.first.addr.700 = getelementptr inbounds i32, ptr %a.bounds.699, i32 0
  %a1.first.701 = load i32, ptr %a1.first.addr.700
  %a1.last.addr.702 = getelementptr inbounds i32, ptr %a.bounds.699, i32 1
  %a1.last.703 = load i32, ptr %a1.last.addr.702
  %a.data.704 = extractvalue {ptr, ptr} %fat.613, 0
  %a.bounds.705 = extractvalue {ptr, ptr} %t614, 1
  %a1.first.addr.706 = getelementptr inbounds i32, ptr %a.bounds.705, i32 0
  %a1.first.707 = load i32, ptr %a1.first.addr.706
  %a1.last.addr.708 = getelementptr inbounds i32, ptr %a.bounds.705, i32 1
  %a1.last.709 = load i32, ptr %a1.last.addr.708
  %a.data.710 = extractvalue {ptr, ptr} %t614, 0
  %t711 = sext i32 %a1.first.617 to i64
  %t712 = sext i32 %a1.last.619 to i64
  %t713 = sub i64 %t712, %t711
  %t714 = add i64 %t713, 1
  %t715 = icmp sgt i64 %t711, %t712
  %t716 = select i1 %t715, i64 0, i64 %t714
  %t717 = sext i32 %a1.first.623 to i64
  %t718 = sext i32 %a1.last.625 to i64
  %t719 = sub i64 %t718, %t717
  %t720 = add i64 %t719, 1
  %t721 = icmp sgt i64 %t717, %t718
  %t722 = select i1 %t721, i64 0, i64 %t720
  %t723 = add i64 %t716, %t722
  %t724 = sext i32 %a1.first.632 to i64
  %t725 = sext i32 %a1.last.634 to i64
  %t726 = sub i64 %t725, %t724
  %t727 = add i64 %t726, 1
  %t728 = icmp sgt i64 %t724, %t725
  %t729 = select i1 %t728, i64 0, i64 %t727
  %t730 = add i64 %t723, %t729
  %t731 = sext i32 %a1.first.638 to i64
  %t732 = sext i32 %a1.last.640 to i64
  %t733 = sub i64 %t732, %t731
  %t734 = add i64 %t733, 1
  %t735 = icmp sgt i64 %t731, %t732
  %t736 = select i1 %t735, i64 0, i64 %t734
  %t737 = add i64 %t730, %t736
  %t738 = sext i32 %a1.first.644 to i64
  %t739 = sext i32 %a1.last.646 to i64
  %t740 = sub i64 %t739, %t738
  %t741 = add i64 %t740, 1
  %t742 = icmp sgt i64 %t738, %t739
  %t743 = select i1 %t742, i64 0, i64 %t741
  %t744 = add i64 %t737, %t743
  %t745 = sext i32 %a1.first.653 to i64
  %t746 = sext i32 %a1.last.655 to i64
  %t747 = sub i64 %t746, %t745
  %t748 = add i64 %t747, 1
  %t749 = icmp sgt i64 %t745, %t746
  %t750 = select i1 %t749, i64 0, i64 %t748
  %t751 = add i64 %t744, %t750
  %t752 = sext i32 %a1.first.659 to i64
  %t753 = sext i32 %a1.last.661 to i64
  %t754 = sub i64 %t753, %t752
  %t755 = add i64 %t754, 1
  %t756 = icmp sgt i64 %t752, %t753
  %t757 = select i1 %t756, i64 0, i64 %t755
  %t758 = add i64 %t751, %t757
  %t759 = sext i32 %a1.first.665 to i64
  %t760 = sext i32 %a1.last.667 to i64
  %t761 = sub i64 %t760, %t759
  %t762 = add i64 %t761, 1
  %t763 = icmp sgt i64 %t759, %t760
  %t764 = select i1 %t763, i64 0, i64 %t762
  %t765 = add i64 %t758, %t764
  %t766 = sext i32 %a1.first.671 to i64
  %t767 = sext i32 %a1.last.673 to i64
  %t768 = sub i64 %t767, %t766
  %t769 = add i64 %t768, 1
  %t770 = icmp sgt i64 %t766, %t767
  %t771 = select i1 %t770, i64 0, i64 %t769
  %t772 = add i64 %t765, %t771
  %t773 = sext i32 %a1.first.677 to i64
  %t774 = sext i32 %a1.last.679 to i64
  %t775 = sub i64 %t774, %t773
  %t776 = add i64 %t775, 1
  %t777 = icmp sgt i64 %t773, %t774
  %t778 = select i1 %t777, i64 0, i64 %t776
  %t779 = add i64 %t772, %t778
  %t780 = sext i32 %a1.first.683 to i64
  %t781 = sext i32 %a1.last.685 to i64
  %t782 = sub i64 %t781, %t780
  %t783 = add i64 %t782, 1
  %t784 = icmp sgt i64 %t780, %t781
  %t785 = select i1 %t784, i64 0, i64 %t783
  %t786 = add i64 %t779, %t785
  %t787 = sext i32 %a1.first.689 to i64
  %t788 = sext i32 %a1.last.691 to i64
  %t789 = sub i64 %t788, %t787
  %t790 = add i64 %t789, 1
  %t791 = icmp sgt i64 %t787, %t788
  %t792 = select i1 %t791, i64 0, i64 %t790
  %t793 = add i64 %t786, %t792
  %t794 = sext i32 %a1.first.695 to i64
  %t795 = sext i32 %a1.last.697 to i64
  %t796 = sub i64 %t795, %t794
  %t797 = add i64 %t796, 1
  %t798 = icmp sgt i64 %t794, %t795
  %t799 = select i1 %t798, i64 0, i64 %t797
  %t800 = add i64 %t793, %t799
  %t801 = sext i32 %a1.first.701 to i64
  %t802 = sext i32 %a1.last.703 to i64
  %t803 = sub i64 %t802, %t801
  %t804 = add i64 %t803, 1
  %t805 = icmp sgt i64 %t801, %t802
  %t806 = select i1 %t805, i64 0, i64 %t804
  %t807 = add i64 %t800, %t806
  %t808 = sext i32 %a1.first.707 to i64
  %t809 = sext i32 %a1.last.709 to i64
  %t810 = sub i64 %t809, %t808
  %t811 = add i64 %t810, 1
  %t812 = icmp sgt i64 %t808, %t809
  %t813 = select i1 %t812, i64 0, i64 %t811
  %t814 = add i64 %t807, %t813
  %t815 = icmp eq i64 %t716, 0
  %t816 = select i1 %t815, i32 %a1.first.623, i32 %a1.first.617  ; result low (null-left → right's low)
  %t817 = icmp eq i64 %t723, 0
  %t818 = select i1 %t817, i32 %a1.first.632, i32 %t816  ; result low (null-left → right's low)
  %t819 = icmp eq i64 %t730, 0
  %t820 = select i1 %t819, i32 %a1.first.638, i32 %t818  ; result low (null-left → right's low)
  %t821 = icmp eq i64 %t737, 0
  %t822 = select i1 %t821, i32 %a1.first.644, i32 %t820  ; result low (null-left → right's low)
  %t823 = icmp eq i64 %t744, 0
  %t824 = select i1 %t823, i32 %a1.first.653, i32 %t822  ; result low (null-left → right's low)
  %t825 = icmp eq i64 %t751, 0
  %t826 = select i1 %t825, i32 %a1.first.659, i32 %t824  ; result low (null-left → right's low)
  %t827 = icmp eq i64 %t758, 0
  %t828 = select i1 %t827, i32 %a1.first.665, i32 %t826  ; result low (null-left → right's low)
  %t829 = icmp eq i64 %t765, 0
  %t830 = select i1 %t829, i32 %a1.first.671, i32 %t828  ; result low (null-left → right's low)
  %t831 = icmp eq i64 %t772, 0
  %t832 = select i1 %t831, i32 %a1.first.677, i32 %t830  ; result low (null-left → right's low)
  %t833 = icmp eq i64 %t779, 0
  %t834 = select i1 %t833, i32 %a1.first.683, i32 %t832  ; result low (null-left → right's low)
  %t835 = icmp eq i64 %t786, 0
  %t836 = select i1 %t835, i32 %a1.first.689, i32 %t834  ; result low (null-left → right's low)
  %t837 = icmp eq i64 %t793, 0
  %t838 = select i1 %t837, i32 %a1.first.695, i32 %t836  ; result low (null-left → right's low)
  %t839 = icmp eq i64 %t800, 0
  %t840 = select i1 %t839, i32 %a1.first.701, i32 %t838  ; result low (null-left → right's low)
  %t841 = icmp eq i64 %t807, 0
  %t842 = select i1 %t841, i32 %a1.first.707, i32 %t840  ; result low (null-left → right's low)
  %t843 = sext i32 %t842 to i64
  %t844 = add i64 %t843, %t814
  %t845 = sub i64 %t844, 1  ; low + total_len - 1
  %t846 = sext i32 %a1.last.709 to i64
  %t847 = select i1 %t841, i64 %t846, i64 %t845  ; result high (null-left → right's high)
  %t848 = icmp ne i64 %t814, 0
  %t850 = sext i32 2147483647 to i64
  %t851 = icmp sgt i64 %t847, %t850
  %t852 = and i1 %t851, %t848  ; upper-bound check (non-null result)
  br i1 %t852, label %L233, label %L234, !prof !0
L233:
  br label %L209  ; catenation result upper bound exceeds index subtype
L234:
  %a.block.bytes.853 = add i64 %t814, 8  ; bounds and elements together
  %stack.now.854 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.855 = ptrtoint ptr %stack.now.854 to i64
  %frame.reaches.856 = sub i64 %stack.now.addr.855, %a.block.bytes.853  ; where this frame reaches
  %stack.floor.857 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.858 = icmp ugt i64 %frame.reaches.856, %stack.floor.857
  br i1 %stack.fits.858, label %L236, label %L235, !prof !1  ; stack extent probe
L235:
  call void @__ada_stack_check(i64 %a.block.bytes.853)  ; storage exhaustion check
  br label %L236
L236:
  %t859 = alloca i8, i64 %a.block.bytes.853, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t859)
  %a.data.860 = getelementptr i8, ptr %t859, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.860, ptr %a.data.620, i64 %t716, i1 false)
  %t861 = getelementptr i8, ptr %a.data.860, i64 %t716
  call void @llvm.memcpy.p0.p0.i64(ptr %t861, ptr %a.data.626, i64 %t722, i1 false)
  %t862 = add i64 %t716, %t722  ; past operand 2
  %t863 = getelementptr i8, ptr %a.data.860, i64 %t862
  call void @llvm.memcpy.p0.p0.i64(ptr %t863, ptr %a.data.635, i64 %t729, i1 false)
  %t864 = add i64 %t862, %t729  ; past operand 3
  %t865 = getelementptr i8, ptr %a.data.860, i64 %t864
  call void @llvm.memcpy.p0.p0.i64(ptr %t865, ptr %a.data.641, i64 %t736, i1 false)
  %t866 = add i64 %t864, %t736  ; past operand 4
  %t867 = getelementptr i8, ptr %a.data.860, i64 %t866
  call void @llvm.memcpy.p0.p0.i64(ptr %t867, ptr %a.data.647, i64 %t743, i1 false)
  %t868 = add i64 %t866, %t743  ; past operand 5
  %t869 = getelementptr i8, ptr %a.data.860, i64 %t868
  call void @llvm.memcpy.p0.p0.i64(ptr %t869, ptr %a.data.656, i64 %t750, i1 false)
  %t870 = add i64 %t868, %t750  ; past operand 6
  %t871 = getelementptr i8, ptr %a.data.860, i64 %t870
  call void @llvm.memcpy.p0.p0.i64(ptr %t871, ptr %a.data.662, i64 %t757, i1 false)
  %t872 = add i64 %t870, %t757  ; past operand 7
  %t873 = getelementptr i8, ptr %a.data.860, i64 %t872
  call void @llvm.memcpy.p0.p0.i64(ptr %t873, ptr %a.data.668, i64 %t764, i1 false)
  %t874 = add i64 %t872, %t764  ; past operand 8
  %t875 = getelementptr i8, ptr %a.data.860, i64 %t874
  call void @llvm.memcpy.p0.p0.i64(ptr %t875, ptr %a.data.674, i64 %t771, i1 false)
  %t876 = add i64 %t874, %t771  ; past operand 9
  %t877 = getelementptr i8, ptr %a.data.860, i64 %t876
  call void @llvm.memcpy.p0.p0.i64(ptr %t877, ptr %a.data.680, i64 %t778, i1 false)
  %t878 = add i64 %t876, %t778  ; past operand 10
  %t879 = getelementptr i8, ptr %a.data.860, i64 %t878
  call void @llvm.memcpy.p0.p0.i64(ptr %t879, ptr %a.data.686, i64 %t785, i1 false)
  %t880 = add i64 %t878, %t785  ; past operand 11
  %t881 = getelementptr i8, ptr %a.data.860, i64 %t880
  call void @llvm.memcpy.p0.p0.i64(ptr %t881, ptr %a.data.692, i64 %t792, i1 false)
  %t882 = add i64 %t880, %t792  ; past operand 12
  %t883 = getelementptr i8, ptr %a.data.860, i64 %t882
  call void @llvm.memcpy.p0.p0.i64(ptr %t883, ptr %a.data.698, i64 %t799, i1 false)
  %t884 = add i64 %t882, %t799  ; past operand 13
  %t885 = getelementptr i8, ptr %a.data.860, i64 %t884
  call void @llvm.memcpy.p0.p0.i64(ptr %t885, ptr %a.data.704, i64 %t806, i1 false)
  %t886 = add i64 %t884, %t806  ; past operand 14
  %t887 = getelementptr i8, ptr %a.data.860, i64 %t886
  call void @llvm.memcpy.p0.p0.i64(ptr %t887, ptr %a.data.710, i64 %t813, i1 false)
  %t888 = trunc i64 %t847 to i32
  %a1.first.addr.889 = getelementptr inbounds i32, ptr %t859, i32 0
  store i32 %t842, ptr %a1.first.addr.889
  %a1.last.addr.890 = getelementptr inbounds i32, ptr %t859, i32 1
  store i32 %t888, ptr %a1.last.addr.890
  %fat.data.891 = insertvalue {ptr, ptr} undef, ptr %a.data.860, 0
  %fat.892 = insertvalue {ptr, ptr} %fat.data.891, ptr %t859, 1
  store {ptr, ptr} %fat.892, ptr %sent_s12346  ; the object IS the result
  ; [sparrow-s3.adb:122:7]
  ; CALL Send
  ; apply Send (procedure)
  %t893 = load {ptr, ptr}, ptr %method_s12335
  ; apply To_Str (function)
  %t895 = getelementptr i8, ptr %where_s12334, i64 0  ; field
  %t896 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t895)
  ; apply To_Str (function)
  %t898 = getelementptr i8, ptr %where_s12334, i64 24  ; field
  %t899 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t898)
  %t900 = load {ptr, ptr}, ptr %path_s12342
  %a.bounds.901 = extractvalue {ptr, ptr} %t896, 1
  %a1.first.addr.902 = getelementptr inbounds i32, ptr %a.bounds.901, i32 0
  %a1.first.903 = load i32, ptr %a1.first.addr.902
  %a1.last.addr.904 = getelementptr inbounds i32, ptr %a.bounds.901, i32 1
  %a1.last.905 = load i32, ptr %a1.last.addr.904
  %a.data.906 = extractvalue {ptr, ptr} %t896, 0
  %a.bounds.907 = extractvalue {ptr, ptr} %t899, 1
  %a1.first.addr.908 = getelementptr inbounds i32, ptr %a.bounds.907, i32 0
  %a1.first.909 = load i32, ptr %a1.first.addr.908
  %a1.last.addr.910 = getelementptr inbounds i32, ptr %a.bounds.907, i32 1
  %a1.last.911 = load i32, ptr %a1.last.addr.910
  %a.data.912 = extractvalue {ptr, ptr} %t899, 0
  %a.bounds.913 = extractvalue {ptr, ptr} %t900, 1
  %a1.first.addr.914 = getelementptr inbounds i32, ptr %a.bounds.913, i32 0
  %a1.first.915 = load i32, ptr %a1.first.addr.914
  %a1.last.addr.916 = getelementptr inbounds i32, ptr %a.bounds.913, i32 1
  %a1.last.917 = load i32, ptr %a1.last.addr.916
  %a.data.918 = extractvalue {ptr, ptr} %t900, 0
  %t919 = sext i32 %a1.first.903 to i64
  %t920 = sext i32 %a1.last.905 to i64
  %t921 = sub i64 %t920, %t919
  %t922 = add i64 %t921, 1
  %t923 = icmp sgt i64 %t919, %t920
  %t924 = select i1 %t923, i64 0, i64 %t922
  %t925 = sext i32 %a1.first.909 to i64
  %t926 = sext i32 %a1.last.911 to i64
  %t927 = sub i64 %t926, %t925
  %t928 = add i64 %t927, 1
  %t929 = icmp sgt i64 %t925, %t926
  %t930 = select i1 %t929, i64 0, i64 %t928
  %t931 = add i64 %t924, %t930
  %t932 = sext i32 %a1.first.915 to i64
  %t933 = sext i32 %a1.last.917 to i64
  %t934 = sub i64 %t933, %t932
  %t935 = add i64 %t934, 1
  %t936 = icmp sgt i64 %t932, %t933
  %t937 = select i1 %t936, i64 0, i64 %t935
  %t938 = add i64 %t931, %t937
  %t939 = icmp eq i64 %t924, 0
  %t940 = select i1 %t939, i32 %a1.first.909, i32 %a1.first.903  ; result low (null-left → right's low)
  %t941 = icmp eq i64 %t931, 0
  %t942 = select i1 %t941, i32 %a1.first.915, i32 %t940  ; result low (null-left → right's low)
  %t943 = sext i32 %t942 to i64
  %t944 = add i64 %t943, %t938
  %t945 = sub i64 %t944, 1  ; low + total_len - 1
  %t946 = sext i32 %a1.last.917 to i64
  %t947 = select i1 %t941, i64 %t946, i64 %t945  ; result high (null-left → right's high)
  %t948 = icmp ne i64 %t938, 0
  %t950 = sext i32 2147483647 to i64
  %t951 = icmp sgt i64 %t947, %t950
  %t952 = and i1 %t951, %t948  ; upper-bound check (non-null result)
  br i1 %t952, label %L237, label %L238, !prof !0
L237:
  br label %L209  ; catenation result upper bound exceeds index subtype
L238:
  %a.block.bytes.953 = add i64 %t938, 8  ; bounds and elements together
  %a.bounds.954 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.953)
  %a.data.955 = getelementptr i8, ptr %a.bounds.954, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.955, ptr %a.data.906, i64 %t924, i1 false)
  %t956 = getelementptr i8, ptr %a.data.955, i64 %t924
  call void @llvm.memcpy.p0.p0.i64(ptr %t956, ptr %a.data.912, i64 %t930, i1 false)
  %t957 = add i64 %t924, %t930  ; past operand 2
  %t958 = getelementptr i8, ptr %a.data.955, i64 %t957
  call void @llvm.memcpy.p0.p0.i64(ptr %t958, ptr %a.data.918, i64 %t937, i1 false)
  %t959 = trunc i64 %t947 to i32
  %a1.first.addr.960 = getelementptr inbounds i32, ptr %a.bounds.954, i32 0
  store i32 %t942, ptr %a1.first.addr.960
  %a1.last.addr.961 = getelementptr inbounds i32, ptr %a.bounds.954, i32 1
  store i32 %t959, ptr %a1.last.addr.961
  %fat.data.962 = insertvalue {ptr, ptr} undef, ptr %a.data.955, 0
  %fat.963 = insertvalue {ptr, ptr} %fat.data.962, ptr %a.bounds.954, 1
  %t965 = load {ptr, ptr}, ptr %content_s12338
  ; [sparrow-s3.adb:124:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t966 = load {ptr, ptr}, ptr %media_type_s12339
  %t967 = getelementptr [0 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.968 = insertvalue {ptr, ptr} undef, ptr %t967, 0
  %fat.969 = insertvalue {ptr, ptr} %fat.data.968, ptr @.bnd68, 1
  %a.bounds.970 = extractvalue {ptr, ptr} %t966, 1
  %a1.first.addr.971 = getelementptr inbounds i32, ptr %a.bounds.970, i32 0
  %a1.first.972 = load i32, ptr %a1.first.addr.971
  %a1.last.addr.973 = getelementptr inbounds i32, ptr %a.bounds.970, i32 1
  %a1.last.974 = load i32, ptr %a1.last.addr.973
  %t975 = sext i32 %a1.first.972 to i64
  %t976 = sext i32 %a1.last.974 to i64
  %t977 = sub i64 %t976, %t975
  %t978 = add i64 %t977, 1
  %t979 = icmp sgt i64 %t975, %t976
  %t980 = select i1 %t979, i64 0, i64 %t978
  %a.bounds.981 = extractvalue {ptr, ptr} %fat.969, 1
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
  %t992 = icmp eq i64 %t980, %t991
  %a.data.993 = extractvalue {ptr, ptr} %t966, 0
  %a.data.994 = extractvalue {ptr, ptr} %fat.969, 0
  %t995 = icmp eq i64 %t980, 0
  %t996 = icmp eq i64 %t991, 0
  %t997 = and i1 %t995, %t996
  store i1 %t992, ptr %t998
  br i1 %t992, label %L240, label %L241
L240:
  %t999 = call i32 @memcmp (ptr %a.data.993, ptr %a.data.994, i64 %t980)
  %t1000 = icmp eq i32 %t999, 0
  store i1 %t1000, ptr %t998
  br label %L241
L241:
  %t1001 = load i1, ptr %t998
  %t1002 = or i1 %t997, %t1001
  %t1003 = zext i1 %t1002 to i8
  %t1004 = icmp ne i8 %t1003, 0
  br i1 %t1004, label %L242, label %L243  ; IF expression condition
L242:
  %t1005 = getelementptr [24 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.1006 = insertvalue {ptr, ptr} undef, ptr %t1005, 0
  %fat.1007 = insertvalue {ptr, ptr} %fat.data.1006, ptr @.bnd69, 1
  br label %L244
L244:
  br label %L239
L243:
  %t1008 = load {ptr, ptr}, ptr %media_type_s12339
  br label %L245
L245:
  br label %L239
L239:
  %t1009 = phi {ptr, ptr} [ %fat.1007, %L244 ], [ %t1008, %L245 ]
  %t1010 = load {ptr, ptr}, ptr %sent_s12346
  %t1012 = getelementptr i8, ptr %where_s12334, i64 168  ; field
  call void @sparrow__client__send_s2754562025({ptr, ptr} %t893, {ptr, ptr} %fat.963, ptr %answer_s12337, {ptr, ptr} %t965, {ptr, ptr} %t1009, {ptr, ptr} %t1010, ptr %t1012)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Put
  ; [sparrow-s3.adb:129:4]
; ============================================================
define void @sparrow__s3__put_s3609012364(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) personality ptr @__ada_personality {
entry:
  %key_s12348 = alloca {ptr, ptr}
  %content_s12349 = alloca {ptr, ptr}
  %media_type_s12350 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %answer_s12351 = alloca [1677 x i8], align 8  ; record type
  %t72 = alloca i64  ; element index
  %t197 = alloca ptr
  %t207 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L247, label %L246, !prof !1  ; stack extent probe
L246:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L247
L247:
  %where_s12347 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12348
  store {ptr, ptr} %p2, ptr %content_s12349
  store {ptr, ptr} %p3, ptr %media_type_s12350
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L248
L250:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L249
L248:
  ; [sparrow-s3.adb:135:7]
  ; VAR Answer : ptr
  %t11 = getelementptr i8, ptr %answer_s12351, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 1677, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %answer_s12351, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L253, label %L252, !prof !1
L252:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L253:
  %t22 = getelementptr i8, ptr %t12, i64 4  ; Status default
  store i32 %t13, ptr %t22
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L255, label %L254, !prof !1
L254:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L255:
  %t32 = getelementptr i8, ptr %t12, i64 8  ; Version default
  store i32 %t23, ptr %t32
  %t33 = getelementptr i8, ptr %t12, i64 12  ; Head
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L257, label %L256, !prof !1
L256:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L257:
  %t43 = getelementptr i8, ptr %t33, i64 16  ; Length default
  store i32 %t34, ptr %t43
  %t45 = getelementptr i8, ptr %t33, i64 20  ; Overflowed default
  store i8 0, ptr %t45
  %t46 = getelementptr i8, ptr %t33, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t46  ; access default = null
  %t47 = getelementptr i8, ptr %t12, i64 33  ; Parsed
  %t49 = getelementptr i8, ptr %t47, i64 0  ; Outcome
  store i8 1, ptr %t49
  %t52 = sext i8 1 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 2
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L259, label %L258, !prof !1
L258:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; bound check
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L259:
  %t59 = getelementptr i8, ptr %t47, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t61 = getelementptr i8, ptr %t47, i64 0  ; Outcome disc bind
  %t63 = icmp eq i8 %t60, 0
  br i1 %t63, label %L260, label %L261
L260:
  br label %L261
L261:
  %t65 = icmp eq i8 %t60, 0
  br i1 %t65, label %L262, label %L263
L262:
  br label %L263
L263:
  %t67 = icmp eq i8 %t60, 0
  br i1 %t67, label %L264, label %L265
L264:
  %t70 = getelementptr i8, ptr %t47, i64 9  ; Headers
  %t74 = icmp uge i64 0, 100
  br i1 %t74, label %L269, label %L266, !prof !5  ; -> loop.exit / loop.init
L266:
  store i64 0, ptr %t72
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L267
L267:
  %t76 = load i64, ptr %t72
  %t77 = mul i64 %t76, 16
  %t78 = getelementptr i8, ptr %t70, i64 %t77
  %t79 = getelementptr i8, ptr %t78, i64 0  ; Name
  %t80 = add i32 0, 1
  %t83 = icmp sge i32 %t80, 1
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L271, label %L270, !prof !1
L270:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; bound check
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L271:
  %t89 = getelementptr i8, ptr %t79, i64 0  ; First default
  store i32 %t80, ptr %t89
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L273, label %L272, !prof !1
L272:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L273:
  %t99 = getelementptr i8, ptr %t79, i64 4  ; Last default
  store i32 %t90, ptr %t99
  %t100 = getelementptr i8, ptr %t78, i64 8  ; Value
  %t101 = add i32 0, 1
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L275, label %L274, !prof !1
L274:
  %t107 = ptrtoint ptr @__exc.constraint_error to i64
  %t108 = inttoptr i64 %t107 to ptr
  store ptr %t108, ptr @__current_exception  ; bound check
  %t109 = load ptr, ptr @__pending_detail
  store ptr %t109, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L275:
  %t110 = getelementptr i8, ptr %t100, i64 0  ; First default
  store i32 %t101, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L277, label %L276, !prof !1
L276:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; bound check
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L277:
  %t120 = getelementptr i8, ptr %t100, i64 4  ; Last default
  store i32 %t111, ptr %t120
  br label %L268
L268:
  %t121 = add nuw i64 %t76, 1
  store i64 %t121, ptr %t72
  %t122 = icmp ult i64 %t121, 100
  br i1 %t122, label %L267, label %L269
L269:
  br label %L265
L265:
  %t124 = icmp eq i8 %t60, 0
  br i1 %t124, label %L278, label %L279
L278:
  br label %L279
L279:
  %t126 = icmp eq i8 %t60, 0
  br i1 %t126, label %L280, label %L281
L280:
  br label %L281
L281:
  %t128 = icmp eq i8 %t60, 0
  br i1 %t128, label %L282, label %L283
L282:
  br label %L283
L283:
  %t130 = icmp eq i8 %t60, 0
  br i1 %t130, label %L284, label %L285
L284:
  br label %L285
L285:
  %t132 = icmp eq i8 %t60, 0
  br i1 %t132, label %L286, label %L287
L286:
  %t135 = icmp sgt i8 1, 100
  br i1 %t135, label %L288, label %L289
L289:
  %t138 = sext i8 1 to i32
  %t139 = icmp sge i32 %t138, 1
  %t140 = icmp sle i32 %t138, 100
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L291, label %L290, !prof !1
L290:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; bound check
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L291:
  %t147 = sext i8 100 to i32
  %t148 = icmp sge i32 %t147, 1
  %t149 = icmp sle i32 %t147, 100
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L293, label %L292, !prof !1
L292:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L293:
  br label %L288
L288:
  br label %L287
L287:
  %t154 = getelementptr i8, ptr %t12, i64 1656  ; Content
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L295, label %L294, !prof !1
L294:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  %t162 = inttoptr i64 %t161 to ptr
  store ptr %t162, ptr @__current_exception  ; bound check
  %t163 = load ptr, ptr @__pending_detail
  store ptr %t163, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L295:
  %t164 = getelementptr i8, ptr %t154, i64 16  ; Length default
  store i32 %t155, ptr %t164
  %t166 = getelementptr i8, ptr %t154, i64 20  ; Overflowed default
  store i8 0, ptr %t166
  %t167 = getelementptr i8, ptr %t154, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t167  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12351)
          to label %L296 unwind label %L251
L296:
  store i32 1, ptr %t7
  ; [sparrow-s3.adb:137:7]
  ; CALL Send
  ; apply Send (procedure)
  %t170 = getelementptr [3 x i8], ptr @.str65, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd70, 1
  %t173 = load {ptr, ptr}, ptr %key_s12348
  %t175 = load {ptr, ptr}, ptr %content_s12349
  %t176 = load {ptr, ptr}, ptr %media_type_s12350
  invoke void @sparrow__s3__send_s3848941921(ptr %where_s12347, {ptr, ptr} %fat, {ptr, ptr} %t173, ptr %answer_s12351, {ptr, ptr} %t175, {ptr, ptr} %t176)
          to label %L297 unwind label %L251
L297:
  ; [sparrow-s3.adb:138:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Status (function)
  %t178 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12351)
          to label %L299 unwind label %L251
L299:
  %t179 = add i32 0, 200
  %t180 = add i32 0, 299
  %t181 = icmp sge i32 %t178, %t179
  %t182 = icmp sle i32 %t178, %t180
  %t183 = and i1 %t181, %t182
  %t184 = xor i1 %t183, 1
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br i1 %t186, label %L300, label %L301  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L300:
  ; [sparrow-s3.adb:139:10]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  ; apply Error_Of (function)
  %t188 = invoke {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr %answer_s12351)
          to label %L302 unwind label %L251
L302:
  %t189 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t188)
          to label %L303 unwind label %L251
L303:
  call void @__ada_pend_message({ptr, ptr} %t189)
  %t190 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t191 = inttoptr i64 %t190 to ptr
  store ptr %t191, ptr @__current_exception  ; raise statement
  %t192 = load ptr, ptr @__pending_detail
  store ptr %t192, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L250
L301:
  br label %L298
  ; -- END IF
L298:
  br label %L304
L251:
  %t193 = landingpad { ptr, i32 }
          cleanup
  br label %L250
L249:
  %t194 = call i64 @__ada_current_exception()
  %t195 = load ptr, ptr @__reported_detail
  %t196 = call ptr @__ada_master_current()
  store ptr %t196, ptr %t197
  br label %L305
L307:
  %t198 = load ptr, ptr %t197
  call void @__ada_master_unwind(ptr %t198)
  br label %L306
L305:
  br label %L309
L309:
  %t199 = load i32, ptr %t7
  switch i32 %t199, label %L310 [ i32 1, label %L311 ]
L311:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12351)
          to label %L312 unwind label %L308
L312:
  br label %L309
L308:
  %t202 = landingpad { ptr, i32 }
          cleanup
  br label %L307
L306:
  store i8 1, ptr @__finalize_failed
  br label %L309
L310:
  %t203 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t204 = icmp ne i8 %t203, 0
  br i1 %t204, label %L313, label %L314, !prof !0
L313:
  br label %L315
L315:
  %t205 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t205)  ; a Finalize propagated an exception
  unreachable
L314:
  store ptr %t195, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t194)  ; propagates after finalization
  unreachable
L304:
  %t206 = call ptr @__ada_master_current()
  store ptr %t206, ptr %t207
  br label %L316
L318:
  %t208 = load ptr, ptr %t207
  call void @__ada_master_unwind(ptr %t208)
  br label %L317
L316:
  br label %L320
L320:
  %t209 = load i32, ptr %t7
  switch i32 %t209, label %L321 [ i32 1, label %L322 ]
L322:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12351)
          to label %L323 unwind label %L319
L323:
  br label %L320
L319:
  %t212 = landingpad { ptr, i32 }
          cleanup
  br label %L318
L317:
  store i8 1, ptr @__finalize_failed
  br label %L320
L321:
  %t213 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t214 = icmp ne i8 %t213, 0
  br i1 %t214, label %L324, label %L325, !prof !0
L324:
  br label %L315  ; a Finalize propagated an exception
L325:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Get
  ; [sparrow-s3.adb:143:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__get_s2939395654(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %key_s12353 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %answer_s12354 = alloca [1677 x i8], align 8  ; record type
  %t70 = alloca i64  ; element index
  %t213 = alloca ptr
  %t228 = alloca ptr
  %t238 = alloca ptr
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
  %where_s12352 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12353
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L328
L330:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L329
L328:
  ; [sparrow-s3.adb:144:7]
  ; VAR Answer : ptr
  %t9 = getelementptr i8, ptr %answer_s12354, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 1677, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %answer_s12354, i64 0
  %t11 = add i32 0, 0
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L333, label %L332, !prof !1
L332:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  %t18 = inttoptr i64 %t17 to ptr
  store ptr %t18, ptr @__current_exception  ; bound check
  %t19 = load ptr, ptr @__pending_detail
  store ptr %t19, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L333:
  %t20 = getelementptr i8, ptr %t10, i64 4  ; Status default
  store i32 %t11, ptr %t20
  %t21 = add i32 0, 0
  %t24 = icmp sge i32 %t21, 0
  %t25 = icmp sle i32 %t21, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L335, label %L334, !prof !1
L334:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  %t28 = inttoptr i64 %t27 to ptr
  store ptr %t28, ptr @__current_exception  ; bound check
  %t29 = load ptr, ptr @__pending_detail
  store ptr %t29, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L335:
  %t30 = getelementptr i8, ptr %t10, i64 8  ; Version default
  store i32 %t21, ptr %t30
  %t31 = getelementptr i8, ptr %t10, i64 12  ; Head
  %t32 = add i32 0, 0
  %t35 = icmp sge i32 %t32, 0
  %t36 = icmp sle i32 %t32, 2147483647
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L337, label %L336, !prof !1
L336:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  %t39 = inttoptr i64 %t38 to ptr
  store ptr %t39, ptr @__current_exception  ; bound check
  %t40 = load ptr, ptr @__pending_detail
  store ptr %t40, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L337:
  %t41 = getelementptr i8, ptr %t31, i64 16  ; Length default
  store i32 %t32, ptr %t41
  %t43 = getelementptr i8, ptr %t31, i64 20  ; Overflowed default
  store i8 0, ptr %t43
  %t44 = getelementptr i8, ptr %t31, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t44  ; access default = null
  %t45 = getelementptr i8, ptr %t10, i64 33  ; Parsed
  %t47 = getelementptr i8, ptr %t45, i64 0  ; Outcome
  store i8 1, ptr %t47
  %t50 = sext i8 1 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 2
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L339, label %L338, !prof !1
L338:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  %t55 = inttoptr i64 %t54 to ptr
  store ptr %t55, ptr @__current_exception  ; bound check
  %t56 = load ptr, ptr @__pending_detail
  store ptr %t56, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L339:
  %t57 = getelementptr i8, ptr %t45, i64 0  ; field
  %t58 = load i8, ptr %t57  ; .Outcome
  %t59 = getelementptr i8, ptr %t45, i64 0  ; Outcome disc bind
  %t61 = icmp eq i8 %t58, 0
  br i1 %t61, label %L340, label %L341
L340:
  br label %L341
L341:
  %t63 = icmp eq i8 %t58, 0
  br i1 %t63, label %L342, label %L343
L342:
  br label %L343
L343:
  %t65 = icmp eq i8 %t58, 0
  br i1 %t65, label %L344, label %L345
L344:
  %t68 = getelementptr i8, ptr %t45, i64 9  ; Headers
  %t72 = icmp uge i64 0, 100
  br i1 %t72, label %L349, label %L346, !prof !5  ; -> loop.exit / loop.init
L346:
  store i64 0, ptr %t70
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L347
L347:
  %t74 = load i64, ptr %t70
  %t75 = mul i64 %t74, 16
  %t76 = getelementptr i8, ptr %t68, i64 %t75
  %t77 = getelementptr i8, ptr %t76, i64 0  ; Name
  %t78 = add i32 0, 1
  %t81 = icmp sge i32 %t78, 1
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L351, label %L350, !prof !1
L350:
  %t84 = ptrtoint ptr @__exc.constraint_error to i64
  %t85 = inttoptr i64 %t84 to ptr
  store ptr %t85, ptr @__current_exception  ; bound check
  %t86 = load ptr, ptr @__pending_detail
  store ptr %t86, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L351:
  %t87 = getelementptr i8, ptr %t77, i64 0  ; First default
  store i32 %t78, ptr %t87
  %t88 = add i32 0, 0
  %t91 = icmp sge i32 %t88, 0
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L353, label %L352, !prof !1
L352:
  %t94 = ptrtoint ptr @__exc.constraint_error to i64
  %t95 = inttoptr i64 %t94 to ptr
  store ptr %t95, ptr @__current_exception  ; bound check
  %t96 = load ptr, ptr @__pending_detail
  store ptr %t96, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L353:
  %t97 = getelementptr i8, ptr %t77, i64 4  ; Last default
  store i32 %t88, ptr %t97
  %t98 = getelementptr i8, ptr %t76, i64 8  ; Value
  %t99 = add i32 0, 1
  %t102 = icmp sge i32 %t99, 1
  %t103 = icmp sle i32 %t99, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L355, label %L354, !prof !1
L354:
  %t105 = ptrtoint ptr @__exc.constraint_error to i64
  %t106 = inttoptr i64 %t105 to ptr
  store ptr %t106, ptr @__current_exception  ; bound check
  %t107 = load ptr, ptr @__pending_detail
  store ptr %t107, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L355:
  %t108 = getelementptr i8, ptr %t98, i64 0  ; First default
  store i32 %t99, ptr %t108
  %t109 = add i32 0, 0
  %t112 = icmp sge i32 %t109, 0
  %t113 = icmp sle i32 %t109, 2147483647
  %t114 = and i1 %t112, %t113
  br i1 %t114, label %L357, label %L356, !prof !1
L356:
  %t115 = ptrtoint ptr @__exc.constraint_error to i64
  %t116 = inttoptr i64 %t115 to ptr
  store ptr %t116, ptr @__current_exception  ; bound check
  %t117 = load ptr, ptr @__pending_detail
  store ptr %t117, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L357:
  %t118 = getelementptr i8, ptr %t98, i64 4  ; Last default
  store i32 %t109, ptr %t118
  br label %L348
L348:
  %t119 = add nuw i64 %t74, 1
  store i64 %t119, ptr %t70
  %t120 = icmp ult i64 %t119, 100
  br i1 %t120, label %L347, label %L349
L349:
  br label %L345
L345:
  %t122 = icmp eq i8 %t58, 0
  br i1 %t122, label %L358, label %L359
L358:
  br label %L359
L359:
  %t124 = icmp eq i8 %t58, 0
  br i1 %t124, label %L360, label %L361
L360:
  br label %L361
L361:
  %t126 = icmp eq i8 %t58, 0
  br i1 %t126, label %L362, label %L363
L362:
  br label %L363
L363:
  %t128 = icmp eq i8 %t58, 0
  br i1 %t128, label %L364, label %L365
L364:
  br label %L365
L365:
  %t130 = icmp eq i8 %t58, 0
  br i1 %t130, label %L366, label %L367
L366:
  %t133 = icmp sgt i8 1, 100
  br i1 %t133, label %L368, label %L369
L369:
  %t136 = sext i8 1 to i32
  %t137 = icmp sge i32 %t136, 1
  %t138 = icmp sle i32 %t136, 100
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L371, label %L370, !prof !1
L370:
  %t140 = ptrtoint ptr @__exc.constraint_error to i64
  %t141 = inttoptr i64 %t140 to ptr
  store ptr %t141, ptr @__current_exception  ; bound check
  %t142 = load ptr, ptr @__pending_detail
  store ptr %t142, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L371:
  %t145 = sext i8 100 to i32
  %t146 = icmp sge i32 %t145, 1
  %t147 = icmp sle i32 %t145, 100
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L373, label %L372, !prof !1
L372:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  %t150 = inttoptr i64 %t149 to ptr
  store ptr %t150, ptr @__current_exception  ; bound check
  %t151 = load ptr, ptr @__pending_detail
  store ptr %t151, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L373:
  br label %L368
L368:
  br label %L367
L367:
  %t152 = getelementptr i8, ptr %t10, i64 1656  ; Content
  %t153 = add i32 0, 0
  %t156 = icmp sge i32 %t153, 0
  %t157 = icmp sle i32 %t153, 2147483647
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L375, label %L374, !prof !1
L374:
  %t159 = ptrtoint ptr @__exc.constraint_error to i64
  %t160 = inttoptr i64 %t159 to ptr
  store ptr %t160, ptr @__current_exception  ; bound check
  %t161 = load ptr, ptr @__pending_detail
  store ptr %t161, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L375:
  %t162 = getelementptr i8, ptr %t152, i64 16  ; Length default
  store i32 %t153, ptr %t162
  %t164 = getelementptr i8, ptr %t152, i64 20  ; Overflowed default
  store i8 0, ptr %t164
  %t165 = getelementptr i8, ptr %t152, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t165  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12354)
          to label %L376 unwind label %L331
L376:
  store i32 1, ptr %t5
  ; [sparrow-s3.adb:146:7]
  ; CALL Send
  ; apply Send (procedure)
  %t168 = getelementptr [3 x i8], ptr @.str66, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd71, 1
  %t171 = load {ptr, ptr}, ptr %key_s12353
  %t173 = getelementptr [0 x i8], ptr @.str67, i64 0, i64 0
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %t173, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr @.bnd72, 1
  %t176 = getelementptr [0 x i8], ptr @.str68, i64 0, i64 0
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr @.bnd73, 1
  invoke void @sparrow__s3__send_s3848941921(ptr %where_s12352, {ptr, ptr} %fat, {ptr, ptr} %t171, ptr %answer_s12354, {ptr, ptr} %fat.175, {ptr, ptr} %fat.178)
          to label %L377 unwind label %L331
L377:
  ; [sparrow-s3.adb:147:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Status (function)
  %t180 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12354)
          to label %L379 unwind label %L331
L379:
  %t181 = add i32 0, 200
  %t182 = icmp ne i32 %t180, %t181
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br i1 %t184, label %L380, label %L381  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L380:
  ; [sparrow-s3.adb:148:10]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  ; apply Error_Of (function)
  %t186 = invoke {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr %answer_s12354)
          to label %L382 unwind label %L331
L382:
  %t187 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t186)
          to label %L383 unwind label %L331
L383:
  call void @__ada_pend_message({ptr, ptr} %t187)
  %t188 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t189 = inttoptr i64 %t188 to ptr
  store ptr %t189, ptr @__current_exception  ; raise statement
  %t190 = load ptr, ptr @__pending_detail
  store ptr %t190, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L381:
  br label %L378
  ; -- END IF
L378:
  ; [sparrow-s3.adb:150:7]
  ; RETURN from Get
  ; apply Content (function)
  %t192 = invoke {ptr, ptr} @sparrow__client__content_s4030174306(ptr %answer_s12354)
          to label %L384 unwind label %L331
L384:
  %a.data = extractvalue {ptr, ptr} %t192, 0
  %a.bounds = extractvalue {ptr, ptr} %t192, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t199 = sext i32 %a1.first to i64
  %t200 = sext i32 %a1.last to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = mul i64 %t204, 1
  %a.block.bytes = add i64 %t205, 8  ; bounds and elements together
  %a.bounds.207 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L385 unwind label %L331
L385:
  %a.data.208 = getelementptr i8, ptr %a.bounds.207, i64 8
  %a.bounds.209 = extractvalue {ptr, ptr} %t192, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.207, ptr %a.bounds.209, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.208, ptr %a.data, i64 %t205, i1 false)
  %fat.data.210 = insertvalue {ptr, ptr} undef, ptr %a.data.208, 0
  %fat.211 = insertvalue {ptr, ptr} %fat.data.210, ptr %a.bounds.207, 1
  %t212 = call ptr @__ada_master_current()
  store ptr %t212, ptr %t213
  br label %L386
L388:
  %t214 = load ptr, ptr %t213
  call void @__ada_master_unwind(ptr %t214)
  br label %L387
L386:
  br label %L390
L390:
  %t215 = load i32, ptr %t5
  switch i32 %t215, label %L391 [ i32 1, label %L392 ]
L392:
  store i32 0, ptr %t5
  invoke void @sparrow__client__response.finalize(ptr %answer_s12354)
          to label %L393 unwind label %L389
L393:
  br label %L390
L389:
  %t218 = landingpad { ptr, i32 }
          cleanup
  br label %L388
L387:
  store i8 1, ptr @__finalize_failed
  br label %L390
L391:
  %t219 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L394, label %L395, !prof !0
L394:
  %t221 = ptrtoint ptr @__exc.program_error to i64
  %t222 = inttoptr i64 %t221 to ptr
  store ptr %t222, ptr @__current_exception  ; a Finalize propagated an exception
  %t223 = load ptr, ptr @__pending_detail
  store ptr %t223, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L330
L395:
  ret {ptr, ptr} %fat.211
L331:
  %t224 = landingpad { ptr, i32 }
          cleanup
  br label %L330
L329:
  %t225 = call i64 @__ada_current_exception()
  %t226 = load ptr, ptr @__reported_detail
  %t227 = call ptr @__ada_master_current()
  store ptr %t227, ptr %t228
  br label %L397
L399:
  %t229 = load ptr, ptr %t228
  call void @__ada_master_unwind(ptr %t229)
  br label %L398
L397:
  br label %L401
L401:
  %t230 = load i32, ptr %t5
  switch i32 %t230, label %L402 [ i32 1, label %L403 ]
L403:
  store i32 0, ptr %t5
  invoke void @sparrow__client__response.finalize(ptr %answer_s12354)
          to label %L404 unwind label %L400
L404:
  br label %L401
L400:
  %t233 = landingpad { ptr, i32 }
          cleanup
  br label %L399
L398:
  store i8 1, ptr @__finalize_failed
  br label %L401
L402:
  %t234 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t235 = icmp ne i8 %t234, 0
  br i1 %t235, label %L405, label %L406, !prof !0
L405:
  br label %L407
L407:
  %t236 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t236)  ; a Finalize propagated an exception
  unreachable
L406:
  store ptr %t226, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t225)  ; propagates after finalization
  unreachable
L396:
  %t237 = call ptr @__ada_master_current()
  store ptr %t237, ptr %t238
  br label %L408
L410:
  %t239 = load ptr, ptr %t238
  call void @__ada_master_unwind(ptr %t239)
  br label %L409
L408:
  br label %L412
L412:
  %t240 = load i32, ptr %t5
  switch i32 %t240, label %L413 [ i32 1, label %L414 ]
L414:
  store i32 0, ptr %t5
  invoke void @sparrow__client__response.finalize(ptr %answer_s12354)
          to label %L415 unwind label %L411
L415:
  br label %L412
L411:
  %t243 = landingpad { ptr, i32 }
          cleanup
  br label %L410
L409:
  store i8 1, ptr @__finalize_failed
  br label %L412
L413:
  %t244 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L416, label %L417, !prof !0
L416:
  br label %L407  ; a Finalize propagated an exception
L417:
  br label %L407  ; missing return
}


; ============================================================
; FUNCTION Exists
  ; [sparrow-s3.adb:153:4]
; ============================================================
define i8 @sparrow__s3__exists_s3001777103(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %key_s12356 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %answer_s12357 = alloca [1677 x i8], align 8  ; record type
  %t72 = alloca i64  ; element index
  %t185 = alloca ptr
  %t199 = alloca ptr
  %t221 = alloca ptr
  %t231 = alloca ptr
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
  %where_s12355 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12356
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
  ; [sparrow-s3.adb:154:7]
  ; VAR Answer : ptr
  %t11 = getelementptr i8, ptr %answer_s12357, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 1677, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %answer_s12357, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L425, label %L424, !prof !1
L424:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L425:
  %t22 = getelementptr i8, ptr %t12, i64 4  ; Status default
  store i32 %t13, ptr %t22
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L427, label %L426, !prof !1
L426:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L427:
  %t32 = getelementptr i8, ptr %t12, i64 8  ; Version default
  store i32 %t23, ptr %t32
  %t33 = getelementptr i8, ptr %t12, i64 12  ; Head
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L429, label %L428, !prof !1
L428:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L429:
  %t43 = getelementptr i8, ptr %t33, i64 16  ; Length default
  store i32 %t34, ptr %t43
  %t45 = getelementptr i8, ptr %t33, i64 20  ; Overflowed default
  store i8 0, ptr %t45
  %t46 = getelementptr i8, ptr %t33, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t46  ; access default = null
  %t47 = getelementptr i8, ptr %t12, i64 33  ; Parsed
  %t49 = getelementptr i8, ptr %t47, i64 0  ; Outcome
  store i8 1, ptr %t49
  %t52 = sext i8 1 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 2
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L431, label %L430, !prof !1
L430:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; bound check
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L431:
  %t59 = getelementptr i8, ptr %t47, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t61 = getelementptr i8, ptr %t47, i64 0  ; Outcome disc bind
  %t63 = icmp eq i8 %t60, 0
  br i1 %t63, label %L432, label %L433
L432:
  br label %L433
L433:
  %t65 = icmp eq i8 %t60, 0
  br i1 %t65, label %L434, label %L435
L434:
  br label %L435
L435:
  %t67 = icmp eq i8 %t60, 0
  br i1 %t67, label %L436, label %L437
L436:
  %t70 = getelementptr i8, ptr %t47, i64 9  ; Headers
  %t74 = icmp uge i64 0, 100
  br i1 %t74, label %L441, label %L438, !prof !5  ; -> loop.exit / loop.init
L438:
  store i64 0, ptr %t72
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L439
L439:
  %t76 = load i64, ptr %t72
  %t77 = mul i64 %t76, 16
  %t78 = getelementptr i8, ptr %t70, i64 %t77
  %t79 = getelementptr i8, ptr %t78, i64 0  ; Name
  %t80 = add i32 0, 1
  %t83 = icmp sge i32 %t80, 1
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L443, label %L442, !prof !1
L442:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; bound check
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L443:
  %t89 = getelementptr i8, ptr %t79, i64 0  ; First default
  store i32 %t80, ptr %t89
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L445, label %L444, !prof !1
L444:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L445:
  %t99 = getelementptr i8, ptr %t79, i64 4  ; Last default
  store i32 %t90, ptr %t99
  %t100 = getelementptr i8, ptr %t78, i64 8  ; Value
  %t101 = add i32 0, 1
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L447, label %L446, !prof !1
L446:
  %t107 = ptrtoint ptr @__exc.constraint_error to i64
  %t108 = inttoptr i64 %t107 to ptr
  store ptr %t108, ptr @__current_exception  ; bound check
  %t109 = load ptr, ptr @__pending_detail
  store ptr %t109, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L447:
  %t110 = getelementptr i8, ptr %t100, i64 0  ; First default
  store i32 %t101, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L449, label %L448, !prof !1
L448:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; bound check
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L449:
  %t120 = getelementptr i8, ptr %t100, i64 4  ; Last default
  store i32 %t111, ptr %t120
  br label %L440
L440:
  %t121 = add nuw i64 %t76, 1
  store i64 %t121, ptr %t72
  %t122 = icmp ult i64 %t121, 100
  br i1 %t122, label %L439, label %L441
L441:
  br label %L437
L437:
  %t124 = icmp eq i8 %t60, 0
  br i1 %t124, label %L450, label %L451
L450:
  br label %L451
L451:
  %t126 = icmp eq i8 %t60, 0
  br i1 %t126, label %L452, label %L453
L452:
  br label %L453
L453:
  %t128 = icmp eq i8 %t60, 0
  br i1 %t128, label %L454, label %L455
L454:
  br label %L455
L455:
  %t130 = icmp eq i8 %t60, 0
  br i1 %t130, label %L456, label %L457
L456:
  br label %L457
L457:
  %t132 = icmp eq i8 %t60, 0
  br i1 %t132, label %L458, label %L459
L458:
  %t135 = icmp sgt i8 1, 100
  br i1 %t135, label %L460, label %L461
L461:
  %t138 = sext i8 1 to i32
  %t139 = icmp sge i32 %t138, 1
  %t140 = icmp sle i32 %t138, 100
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L463, label %L462, !prof !1
L462:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; bound check
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L463:
  %t147 = sext i8 100 to i32
  %t148 = icmp sge i32 %t147, 1
  %t149 = icmp sle i32 %t147, 100
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L465, label %L464, !prof !1
L464:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L465:
  br label %L460
L460:
  br label %L459
L459:
  %t154 = getelementptr i8, ptr %t12, i64 1656  ; Content
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L467, label %L466, !prof !1
L466:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  %t162 = inttoptr i64 %t161 to ptr
  store ptr %t162, ptr @__current_exception  ; bound check
  %t163 = load ptr, ptr @__pending_detail
  store ptr %t163, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L467:
  %t164 = getelementptr i8, ptr %t154, i64 16  ; Length default
  store i32 %t155, ptr %t164
  %t166 = getelementptr i8, ptr %t154, i64 20  ; Overflowed default
  store i8 0, ptr %t166
  %t167 = getelementptr i8, ptr %t154, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t167  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12357)
          to label %L468 unwind label %L423
L468:
  store i32 1, ptr %t7
  ; [sparrow-s3.adb:156:7]
  ; CALL Send
  ; apply Send (procedure)
  %t170 = getelementptr [4 x i8], ptr @.str69, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd74, 1
  %t173 = load {ptr, ptr}, ptr %key_s12356
  %t175 = getelementptr [0 x i8], ptr @.str70, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd75, 1
  %t178 = getelementptr [0 x i8], ptr @.str71, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd76, 1
  invoke void @sparrow__s3__send_s3848941921(ptr %where_s12355, {ptr, ptr} %fat, {ptr, ptr} %t173, ptr %answer_s12357, {ptr, ptr} %fat.177, {ptr, ptr} %fat.180)
          to label %L469 unwind label %L423
L469:
  ; [sparrow-s3.adb:157:7]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Status (function)
  %t182 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12357)
          to label %L470 unwind label %L423
L470:
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i32 %t182, label %L474 [ i32 200, label %L472 i32 404, label %L473 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L472)
L472:
  ; [sparrow-s3.adb:158:22]
  ; RETURN from Exists
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t184 = call ptr @__ada_master_current()
  store ptr %t184, ptr %t185
  br label %L475
L477:
  %t186 = load ptr, ptr %t185
  call void @__ada_master_unwind(ptr %t186)
  br label %L476
L475:
  br label %L479
L479:
  %t187 = load i32, ptr %t7
  switch i32 %t187, label %L480 [ i32 1, label %L481 ]
L481:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12357)
          to label %L482 unwind label %L478
L482:
  br label %L479
L478:
  %t190 = landingpad { ptr, i32 }
          cleanup
  br label %L477
L476:
  store i8 1, ptr @__finalize_failed
  br label %L479
L480:
  %t191 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t192 = icmp ne i8 %t191, 0
  br i1 %t192, label %L483, label %L484, !prof !0
L483:
  %t193 = ptrtoint ptr @__exc.program_error to i64
  %t194 = inttoptr i64 %t193 to ptr
  store ptr %t194, ptr @__current_exception  ; a Finalize propagated an exception
  %t195 = load ptr, ptr @__pending_detail
  store ptr %t195, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L484:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1
  ; -- alternative #2 body (L473)
L473:
  ; [sparrow-s3.adb:159:22]
  ; RETURN from Exists
  ; bound check omitted: the operands confine the value to BOOLEAN
  %t198 = call ptr @__ada_master_current()
  store ptr %t198, ptr %t199
  br label %L485
L487:
  %t200 = load ptr, ptr %t199
  call void @__ada_master_unwind(ptr %t200)
  br label %L486
L485:
  br label %L489
L489:
  %t201 = load i32, ptr %t7
  switch i32 %t201, label %L490 [ i32 1, label %L491 ]
L491:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12357)
          to label %L492 unwind label %L488
L492:
  br label %L489
L488:
  %t204 = landingpad { ptr, i32 }
          cleanup
  br label %L487
L486:
  store i8 1, ptr @__finalize_failed
  br label %L489
L490:
  %t205 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t206 = icmp ne i8 %t205, 0
  br i1 %t206, label %L493, label %L494, !prof !0
L493:
  %t207 = ptrtoint ptr @__exc.program_error to i64
  %t208 = inttoptr i64 %t207 to ptr
  store ptr %t208, ptr @__current_exception  ; a Finalize propagated an exception
  %t209 = load ptr, ptr @__pending_detail
  store ptr %t209, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
L494:
  %ss.mark.held.210 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.210)  ; leaving every secondary stack master
  ret i8 0
  ; -- alternative #3 body (L474)
L474:
  ; [sparrow-s3.adb:160:25]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  ; apply Error_Of (function)
  %t212 = invoke {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr %answer_s12357)
          to label %L495 unwind label %L423
L495:
  %t213 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t212)
          to label %L496 unwind label %L423
L496:
  call void @__ada_pend_message({ptr, ptr} %t213)
  %t214 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; raise statement
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L422
  ; -- END CASE (L471)
L471:
  br label %L497
L423:
  %t217 = landingpad { ptr, i32 }
          cleanup
  br label %L422
L421:
  %t218 = call i64 @__ada_current_exception()
  %t219 = load ptr, ptr @__reported_detail
  %t220 = call ptr @__ada_master_current()
  store ptr %t220, ptr %t221
  br label %L498
L500:
  %t222 = load ptr, ptr %t221
  call void @__ada_master_unwind(ptr %t222)
  br label %L499
L498:
  br label %L502
L502:
  %t223 = load i32, ptr %t7
  switch i32 %t223, label %L503 [ i32 1, label %L504 ]
L504:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12357)
          to label %L505 unwind label %L501
L505:
  br label %L502
L501:
  %t226 = landingpad { ptr, i32 }
          cleanup
  br label %L500
L499:
  store i8 1, ptr @__finalize_failed
  br label %L502
L503:
  %t227 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t228 = icmp ne i8 %t227, 0
  br i1 %t228, label %L506, label %L507, !prof !0
L506:
  br label %L508
L508:
  %t229 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t229)  ; a Finalize propagated an exception
  unreachable
L507:
  store ptr %t219, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t218)  ; propagates after finalization
  unreachable
L497:
  %t230 = call ptr @__ada_master_current()
  store ptr %t230, ptr %t231
  br label %L509
L511:
  %t232 = load ptr, ptr %t231
  call void @__ada_master_unwind(ptr %t232)
  br label %L510
L509:
  br label %L513
L513:
  %t233 = load i32, ptr %t7
  switch i32 %t233, label %L514 [ i32 1, label %L515 ]
L515:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12357)
          to label %L516 unwind label %L512
L516:
  br label %L513
L512:
  %t236 = landingpad { ptr, i32 }
          cleanup
  br label %L511
L510:
  store i8 1, ptr @__finalize_failed
  br label %L513
L514:
  %t237 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t238 = icmp ne i8 %t237, 0
  br i1 %t238, label %L517, label %L518, !prof !0
L517:
  br label %L508  ; a Finalize propagated an exception
L518:
  %ss.mark.held.239 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.239)  ; secondary stack master left
  br label %L508  ; missing return
}


; ============================================================
; FUNCTION Size
  ; [sparrow-s3.adb:164:4]
; ============================================================
define i64 @sparrow__s3__size_s3287354601(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %key_s12359 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %answer_s12360 = alloca [1677 x i8], align 8  ; record type
  %t72 = alloca i64  ; element index
  %value_s12361 = alloca i64
  %valid_s12362 = alloca i8, align 4
  %t189 = alloca i64  ; copy-in/copy-out temp
  %t192 = alloca i8  ; copy-in/copy-out temp
  %t298 = alloca ptr
  %t316 = alloca ptr
  %t338 = alloca ptr
  %t348 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L520, label %L519, !prof !1  ; stack extent probe
L519:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L520
L520:
  %where_s12358 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12359
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L521
L523:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L522
L521:
  ; [sparrow-s3.adb:165:7]
  ; VAR Answer : ptr
  %t11 = getelementptr i8, ptr %answer_s12360, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 1677, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %answer_s12360, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L526, label %L525, !prof !1
L525:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L526:
  %t22 = getelementptr i8, ptr %t12, i64 4  ; Status default
  store i32 %t13, ptr %t22
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L528, label %L527, !prof !1
L527:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L528:
  %t32 = getelementptr i8, ptr %t12, i64 8  ; Version default
  store i32 %t23, ptr %t32
  %t33 = getelementptr i8, ptr %t12, i64 12  ; Head
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L530, label %L529, !prof !1
L529:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L530:
  %t43 = getelementptr i8, ptr %t33, i64 16  ; Length default
  store i32 %t34, ptr %t43
  %t45 = getelementptr i8, ptr %t33, i64 20  ; Overflowed default
  store i8 0, ptr %t45
  %t46 = getelementptr i8, ptr %t33, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t46  ; access default = null
  %t47 = getelementptr i8, ptr %t12, i64 33  ; Parsed
  %t49 = getelementptr i8, ptr %t47, i64 0  ; Outcome
  store i8 1, ptr %t49
  %t52 = sext i8 1 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 2
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L532, label %L531, !prof !1
L531:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; bound check
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L532:
  %t59 = getelementptr i8, ptr %t47, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t61 = getelementptr i8, ptr %t47, i64 0  ; Outcome disc bind
  %t63 = icmp eq i8 %t60, 0
  br i1 %t63, label %L533, label %L534
L533:
  br label %L534
L534:
  %t65 = icmp eq i8 %t60, 0
  br i1 %t65, label %L535, label %L536
L535:
  br label %L536
L536:
  %t67 = icmp eq i8 %t60, 0
  br i1 %t67, label %L537, label %L538
L537:
  %t70 = getelementptr i8, ptr %t47, i64 9  ; Headers
  %t74 = icmp uge i64 0, 100
  br i1 %t74, label %L542, label %L539, !prof !5  ; -> loop.exit / loop.init
L539:
  store i64 0, ptr %t72
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L540
L540:
  %t76 = load i64, ptr %t72
  %t77 = mul i64 %t76, 16
  %t78 = getelementptr i8, ptr %t70, i64 %t77
  %t79 = getelementptr i8, ptr %t78, i64 0  ; Name
  %t80 = add i32 0, 1
  %t83 = icmp sge i32 %t80, 1
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L544, label %L543, !prof !1
L543:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; bound check
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L544:
  %t89 = getelementptr i8, ptr %t79, i64 0  ; First default
  store i32 %t80, ptr %t89
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L546, label %L545, !prof !1
L545:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L546:
  %t99 = getelementptr i8, ptr %t79, i64 4  ; Last default
  store i32 %t90, ptr %t99
  %t100 = getelementptr i8, ptr %t78, i64 8  ; Value
  %t101 = add i32 0, 1
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L548, label %L547, !prof !1
L547:
  %t107 = ptrtoint ptr @__exc.constraint_error to i64
  %t108 = inttoptr i64 %t107 to ptr
  store ptr %t108, ptr @__current_exception  ; bound check
  %t109 = load ptr, ptr @__pending_detail
  store ptr %t109, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L548:
  %t110 = getelementptr i8, ptr %t100, i64 0  ; First default
  store i32 %t101, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L550, label %L549, !prof !1
L549:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; bound check
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L550:
  %t120 = getelementptr i8, ptr %t100, i64 4  ; Last default
  store i32 %t111, ptr %t120
  br label %L541
L541:
  %t121 = add nuw i64 %t76, 1
  store i64 %t121, ptr %t72
  %t122 = icmp ult i64 %t121, 100
  br i1 %t122, label %L540, label %L542
L542:
  br label %L538
L538:
  %t124 = icmp eq i8 %t60, 0
  br i1 %t124, label %L551, label %L552
L551:
  br label %L552
L552:
  %t126 = icmp eq i8 %t60, 0
  br i1 %t126, label %L553, label %L554
L553:
  br label %L554
L554:
  %t128 = icmp eq i8 %t60, 0
  br i1 %t128, label %L555, label %L556
L555:
  br label %L556
L556:
  %t130 = icmp eq i8 %t60, 0
  br i1 %t130, label %L557, label %L558
L557:
  br label %L558
L558:
  %t132 = icmp eq i8 %t60, 0
  br i1 %t132, label %L559, label %L560
L559:
  %t135 = icmp sgt i8 1, 100
  br i1 %t135, label %L561, label %L562
L562:
  %t138 = sext i8 1 to i32
  %t139 = icmp sge i32 %t138, 1
  %t140 = icmp sle i32 %t138, 100
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L564, label %L563, !prof !1
L563:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; bound check
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L564:
  %t147 = sext i8 100 to i32
  %t148 = icmp sge i32 %t147, 1
  %t149 = icmp sle i32 %t147, 100
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L566, label %L565, !prof !1
L565:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L566:
  br label %L561
L561:
  br label %L560
L560:
  %t154 = getelementptr i8, ptr %t12, i64 1656  ; Content
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L568, label %L567, !prof !1
L567:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  %t162 = inttoptr i64 %t161 to ptr
  store ptr %t162, ptr @__current_exception  ; bound check
  %t163 = load ptr, ptr @__pending_detail
  store ptr %t163, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L568:
  %t164 = getelementptr i8, ptr %t154, i64 16  ; Length default
  store i32 %t155, ptr %t164
  %t166 = getelementptr i8, ptr %t154, i64 20  ; Overflowed default
  store i8 0, ptr %t166
  %t167 = getelementptr i8, ptr %t154, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t167  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12360)
          to label %L569 unwind label %L524
L569:
  store i32 1, ptr %t7
  ; [sparrow-s3.adb:166:7]
  ; VAR Value : i64
  ; [sparrow-s3.adb:167:7]
  ; VAR Valid : i8
  ; [sparrow-s3.adb:169:7]
  ; CALL Send
  ; apply Send (procedure)
  %t170 = getelementptr [4 x i8], ptr @.str72, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd77, 1
  %t173 = load {ptr, ptr}, ptr %key_s12359
  %t175 = getelementptr [0 x i8], ptr @.str73, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd78, 1
  %t178 = getelementptr [0 x i8], ptr @.str74, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd79, 1
  invoke void @sparrow__s3__send_s3848941921(ptr %where_s12358, {ptr, ptr} %fat, {ptr, ptr} %t173, ptr %answer_s12360, {ptr, ptr} %fat.177, {ptr, ptr} %fat.180)
          to label %L570 unwind label %L524
L570:
  ; [sparrow-s3.adb:170:7]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Status (function)
  %t182 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12360)
          to label %L571 unwind label %L524
L571:
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i32 %t182, label %L575 [ i32 200, label %L573 i32 404, label %L574 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L573)
L573:
  ; [sparrow-s3.adb:172:13]
  ; CALL Parse_Decimal
  ; apply Parse_Decimal (procedure)
  ; apply Header (function)
  %t184 = getelementptr [14 x i8], ptr @.str75, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd80, 1
  %t187 = invoke {ptr, ptr} @sparrow__client__header_s3097689088(ptr %answer_s12360, {ptr, ptr} %fat.186)
          to label %L576 unwind label %L524
L576:
  %t190 = load i64, ptr %value_s12361
  store i64 %t190, ptr %t189  ; copy-in
  %t193 = load i8, ptr %valid_s12362
  store i8 %t193, ptr %t192  ; copy-in
  invoke void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %t187, ptr %t189, ptr %t192)
          to label %L577 unwind label %L524
L577:
  %t194 = load i64, ptr %t189  ; copy-out
  store i64 %t194, ptr %value_s12361  ; OUT param copy-back
  %t195 = load i8, ptr %t192  ; copy-out
  %t198 = sext i8 %t195 to i32
  %t199 = icmp sge i32 %t198, 0
  %t200 = icmp sle i32 %t198, 1
  %t201 = and i1 %t199, %t200
  br i1 %t201, label %L579, label %L578, !prof !1
L578:
  %t202 = ptrtoint ptr @__exc.constraint_error to i64
  %t203 = inttoptr i64 %t202 to ptr
  store ptr %t203, ptr @__current_exception  ; bound check
  %t204 = load ptr, ptr @__pending_detail
  store ptr %t204, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L579:
  store i8 %t195, ptr %valid_s12362  ; OUT param copy-back
  ; [sparrow-s3.adb:173:13]
  ; IF statement
  ; -- evaluate condition
  %t205 = load i8, ptr %valid_s12362
  %t207 = icmp ne i8 %t205, 0
  %t208 = xor i1 %t207, 1
  %t206 = zext i1 %t208 to i8
  %t209 = icmp ne i8 %t206, 0
  br label %Lorelse_check583
Lorelse_check583:
  br i1 %t209, label %Lorelse_done582, label %Lorelse_right581
Lorelse_right581:
  %t210 = load i64, ptr %value_s12361
  %t211 = add i32 0, 0
  %t213 = sext i32 %t211 to i64
  %t212 = icmp slt i64 %t210, %t213
  %t214 = zext i1 %t212 to i8
  %t215 = icmp ne i8 %t214, 0
  br label %Lorelse_merge584
Lorelse_merge584:
  br label %Lorelse_done582
Lorelse_done582:
  %t216 = phi i1 [ true, %Lorelse_check583 ], [ %t215, %Lorelse_merge584 ]
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br i1 %t218, label %L585, label %L586  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L585:
  ; [sparrow-s3.adb:174:16]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  %t219 = getelementptr [5 x i8], ptr @.str76, i64 0, i64 0
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %t219, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr @.bnd81, 1
  %t222 = load {ptr, ptr}, ptr %key_s12359
  %t223 = getelementptr [19 x i8], ptr @.str77, i64 0, i64 0
  %fat.data.224 = insertvalue {ptr, ptr} undef, ptr %t223, 0
  %fat.225 = insertvalue {ptr, ptr} %fat.data.224, ptr @.bnd82, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.221, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.221, 0
  %a.bounds.232 = extractvalue {ptr, ptr} %t222, 1
  %a1.first.addr.233 = getelementptr inbounds i32, ptr %a.bounds.232, i32 0
  %a1.first.234 = load i32, ptr %a1.first.addr.233
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %a.bounds.232, i32 1
  %a1.last.236 = load i32, ptr %a1.last.addr.235
  %a.data.237 = extractvalue {ptr, ptr} %t222, 0
  %a.bounds.238 = extractvalue {ptr, ptr} %fat.225, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %a.data.243 = extractvalue {ptr, ptr} %fat.225, 0
  %t244 = sext i32 %a1.first to i64
  %t245 = sext i32 %a1.last to i64
  %t246 = sub i64 %t245, %t244
  %t247 = add i64 %t246, 1
  %t248 = icmp sgt i64 %t244, %t245
  %t249 = select i1 %t248, i64 0, i64 %t247
  %t250 = sext i32 %a1.first.234 to i64
  %t251 = sext i32 %a1.last.236 to i64
  %t252 = sub i64 %t251, %t250
  %t253 = add i64 %t252, 1
  %t254 = icmp sgt i64 %t250, %t251
  %t255 = select i1 %t254, i64 0, i64 %t253
  %t256 = add i64 %t249, %t255
  %t257 = sext i32 %a1.first.240 to i64
  %t258 = sext i32 %a1.last.242 to i64
  %t259 = sub i64 %t258, %t257
  %t260 = add i64 %t259, 1
  %t261 = icmp sgt i64 %t257, %t258
  %t262 = select i1 %t261, i64 0, i64 %t260
  %t263 = add i64 %t256, %t262
  %t264 = icmp eq i64 %t249, 0
  %t265 = select i1 %t264, i32 %a1.first.234, i32 %a1.first  ; result low (null-left → right's low)
  %t266 = icmp eq i64 %t256, 0
  %t267 = select i1 %t266, i32 %a1.first.240, i32 %t265  ; result low (null-left → right's low)
  %t268 = sext i32 %t267 to i64
  %t269 = add i64 %t268, %t263
  %t270 = sub i64 %t269, 1  ; low + total_len - 1
  %t271 = sext i32 %a1.last.242 to i64
  %t272 = select i1 %t266, i64 %t271, i64 %t270  ; result high (null-left → right's high)
  %t273 = icmp ne i64 %t263, 0
  %t275 = sext i32 2147483647 to i64
  %t276 = icmp sgt i64 %t272, %t275
  %t277 = and i1 %t276, %t273  ; upper-bound check (non-null result)
  br i1 %t277, label %L587, label %L588, !prof !0
L587:
  %t278 = ptrtoint ptr @__exc.constraint_error to i64
  %t279 = inttoptr i64 %t278 to ptr
  store ptr %t279, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t280 = load ptr, ptr @__pending_detail
  store ptr %t280, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L588:
  %a.block.bytes = add i64 %t263, 8  ; bounds and elements together
  %a.bounds.282 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L589 unwind label %L524
L589:
  %a.data.283 = getelementptr i8, ptr %a.bounds.282, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.283, ptr %a.data, i64 %t249, i1 false)
  %t284 = getelementptr i8, ptr %a.data.283, i64 %t249
  call void @llvm.memcpy.p0.p0.i64(ptr %t284, ptr %a.data.237, i64 %t255, i1 false)
  %t285 = add i64 %t249, %t255  ; past operand 2
  %t286 = getelementptr i8, ptr %a.data.283, i64 %t285
  call void @llvm.memcpy.p0.p0.i64(ptr %t286, ptr %a.data.243, i64 %t262, i1 false)
  %t287 = trunc i64 %t272 to i32
  %a1.first.addr.288 = getelementptr inbounds i32, ptr %a.bounds.282, i32 0
  store i32 %t267, ptr %a1.first.addr.288
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.282, i32 1
  store i32 %t287, ptr %a1.last.addr.289
  %fat.data.290 = insertvalue {ptr, ptr} undef, ptr %a.data.283, 0
  %fat.291 = insertvalue {ptr, ptr} %fat.data.290, ptr %a.bounds.282, 1
  %t292 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.291)
          to label %L590 unwind label %L524
L590:
  call void @__ada_pend_message({ptr, ptr} %t292)
  %t293 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t294 = inttoptr i64 %t293 to ptr
  store ptr %t294, ptr @__current_exception  ; raise statement
  %t295 = load ptr, ptr @__pending_detail
  store ptr %t295, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L586:
  br label %L580
  ; -- END IF
L580:
  ; [sparrow-s3.adb:176:13]
  ; RETURN from Size
  %t296 = load i64, ptr %value_s12361
  ; bound check omitted: the operands confine the value to Long
  %t297 = call ptr @__ada_master_current()
  store ptr %t297, ptr %t298
  br label %L591
L593:
  %t299 = load ptr, ptr %t298
  call void @__ada_master_unwind(ptr %t299)
  br label %L592
L591:
  br label %L595
L595:
  %t300 = load i32, ptr %t7
  switch i32 %t300, label %L596 [ i32 1, label %L597 ]
L597:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12360)
          to label %L598 unwind label %L594
L598:
  br label %L595
L594:
  %t303 = landingpad { ptr, i32 }
          cleanup
  br label %L593
L592:
  store i8 1, ptr @__finalize_failed
  br label %L595
L596:
  %t304 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t305 = icmp ne i8 %t304, 0
  br i1 %t305, label %L599, label %L600, !prof !0
L599:
  %t306 = ptrtoint ptr @__exc.program_error to i64
  %t307 = inttoptr i64 %t306 to ptr
  store ptr %t307, ptr @__current_exception  ; a Finalize propagated an exception
  %t308 = load ptr, ptr @__pending_detail
  store ptr %t308, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L600:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t296
  ; -- alternative #2 body (L574)
L574:
  ; [sparrow-s3.adb:177:22]
  ; RETURN from Size
  %t310 = add i32 0, 1
  %t313 = sub nsw i32 0, %t310  ; wrapping here is erroneous or impossible
  %t314 = sext i32 %t313 to i64
  ; bound check omitted: the operands confine the value to Long
  %t315 = call ptr @__ada_master_current()
  store ptr %t315, ptr %t316
  br label %L601
L603:
  %t317 = load ptr, ptr %t316
  call void @__ada_master_unwind(ptr %t317)
  br label %L602
L601:
  br label %L605
L605:
  %t318 = load i32, ptr %t7
  switch i32 %t318, label %L606 [ i32 1, label %L607 ]
L607:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12360)
          to label %L608 unwind label %L604
L608:
  br label %L605
L604:
  %t321 = landingpad { ptr, i32 }
          cleanup
  br label %L603
L602:
  store i8 1, ptr @__finalize_failed
  br label %L605
L606:
  %t322 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t323 = icmp ne i8 %t322, 0
  br i1 %t323, label %L609, label %L610, !prof !0
L609:
  %t324 = ptrtoint ptr @__exc.program_error to i64
  %t325 = inttoptr i64 %t324 to ptr
  store ptr %t325, ptr @__current_exception  ; a Finalize propagated an exception
  %t326 = load ptr, ptr @__pending_detail
  store ptr %t326, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L610:
  %ss.mark.held.327 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.327)  ; leaving every secondary stack master
  ret i64 %t314
  ; -- alternative #3 body (L575)
L575:
  ; [sparrow-s3.adb:178:25]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  ; apply Error_Of (function)
  %t329 = invoke {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr %answer_s12360)
          to label %L611 unwind label %L524
L611:
  %t330 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t329)
          to label %L612 unwind label %L524
L612:
  call void @__ada_pend_message({ptr, ptr} %t330)
  %t331 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t332 = inttoptr i64 %t331 to ptr
  store ptr %t332, ptr @__current_exception  ; raise statement
  %t333 = load ptr, ptr @__pending_detail
  store ptr %t333, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
  ; -- END CASE (L572)
L572:
  br label %L613
L524:
  %t334 = landingpad { ptr, i32 }
          cleanup
  br label %L523
L522:
  %t335 = call i64 @__ada_current_exception()
  %t336 = load ptr, ptr @__reported_detail
  %t337 = call ptr @__ada_master_current()
  store ptr %t337, ptr %t338
  br label %L614
L616:
  %t339 = load ptr, ptr %t338
  call void @__ada_master_unwind(ptr %t339)
  br label %L615
L614:
  br label %L618
L618:
  %t340 = load i32, ptr %t7
  switch i32 %t340, label %L619 [ i32 1, label %L620 ]
L620:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12360)
          to label %L621 unwind label %L617
L621:
  br label %L618
L617:
  %t343 = landingpad { ptr, i32 }
          cleanup
  br label %L616
L615:
  store i8 1, ptr @__finalize_failed
  br label %L618
L619:
  %t344 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t345 = icmp ne i8 %t344, 0
  br i1 %t345, label %L622, label %L623, !prof !0
L622:
  br label %L624
L624:
  %t346 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t346)  ; a Finalize propagated an exception
  unreachable
L623:
  store ptr %t336, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t335)  ; propagates after finalization
  unreachable
L613:
  %t347 = call ptr @__ada_master_current()
  store ptr %t347, ptr %t348
  br label %L625
L627:
  %t349 = load ptr, ptr %t348
  call void @__ada_master_unwind(ptr %t349)
  br label %L626
L625:
  br label %L629
L629:
  %t350 = load i32, ptr %t7
  switch i32 %t350, label %L630 [ i32 1, label %L631 ]
L631:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12360)
          to label %L632 unwind label %L628
L632:
  br label %L629
L628:
  %t353 = landingpad { ptr, i32 }
          cleanup
  br label %L627
L626:
  store i8 1, ptr @__finalize_failed
  br label %L629
L630:
  %t354 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t355 = icmp ne i8 %t354, 0
  br i1 %t355, label %L633, label %L634, !prof !0
L633:
  br label %L624  ; a Finalize propagated an exception
L634:
  %ss.mark.held.356 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.356)  ; secondary stack master left
  br label %L624  ; missing return
}


; ============================================================
; PROCEDURE Delete
  ; [sparrow-s3.adb:182:4]
; ============================================================
define void @sparrow__s3__delete_s2228492806(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %key_s12364 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %answer_s12365 = alloca [1677 x i8], align 8  ; record type
  %t72 = alloca i64  ; element index
  %t201 = alloca ptr
  %t211 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L636, label %L635, !prof !1  ; stack extent probe
L635:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L636
L636:
  %where_s12363 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12364
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L637
L639:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L638
L637:
  ; [sparrow-s3.adb:183:7]
  ; VAR Answer : ptr
  %t11 = getelementptr i8, ptr %answer_s12365, i64 0
  call void @llvm.memset.p0.i64(ptr %t11, i8 0, i64 1677, i1 false)  ; cleared
  %t12 = getelementptr i8, ptr %answer_s12365, i64 0
  %t13 = add i32 0, 0
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L642, label %L641, !prof !1
L641:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  %t20 = inttoptr i64 %t19 to ptr
  store ptr %t20, ptr @__current_exception  ; bound check
  %t21 = load ptr, ptr @__pending_detail
  store ptr %t21, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L642:
  %t22 = getelementptr i8, ptr %t12, i64 4  ; Status default
  store i32 %t13, ptr %t22
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L644, label %L643, !prof !1
L643:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  %t30 = inttoptr i64 %t29 to ptr
  store ptr %t30, ptr @__current_exception  ; bound check
  %t31 = load ptr, ptr @__pending_detail
  store ptr %t31, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L644:
  %t32 = getelementptr i8, ptr %t12, i64 8  ; Version default
  store i32 %t23, ptr %t32
  %t33 = getelementptr i8, ptr %t12, i64 12  ; Head
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L646, label %L645, !prof !1
L645:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  %t41 = inttoptr i64 %t40 to ptr
  store ptr %t41, ptr @__current_exception  ; bound check
  %t42 = load ptr, ptr @__pending_detail
  store ptr %t42, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L646:
  %t43 = getelementptr i8, ptr %t33, i64 16  ; Length default
  store i32 %t34, ptr %t43
  %t45 = getelementptr i8, ptr %t33, i64 20  ; Overflowed default
  store i8 0, ptr %t45
  %t46 = getelementptr i8, ptr %t33, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t46  ; access default = null
  %t47 = getelementptr i8, ptr %t12, i64 33  ; Parsed
  %t49 = getelementptr i8, ptr %t47, i64 0  ; Outcome
  store i8 1, ptr %t49
  %t52 = sext i8 1 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 2
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L648, label %L647, !prof !1
L647:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  %t57 = inttoptr i64 %t56 to ptr
  store ptr %t57, ptr @__current_exception  ; bound check
  %t58 = load ptr, ptr @__pending_detail
  store ptr %t58, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L648:
  %t59 = getelementptr i8, ptr %t47, i64 0  ; field
  %t60 = load i8, ptr %t59  ; .Outcome
  %t61 = getelementptr i8, ptr %t47, i64 0  ; Outcome disc bind
  %t63 = icmp eq i8 %t60, 0
  br i1 %t63, label %L649, label %L650
L649:
  br label %L650
L650:
  %t65 = icmp eq i8 %t60, 0
  br i1 %t65, label %L651, label %L652
L651:
  br label %L652
L652:
  %t67 = icmp eq i8 %t60, 0
  br i1 %t67, label %L653, label %L654
L653:
  %t70 = getelementptr i8, ptr %t47, i64 9  ; Headers
  %t74 = icmp uge i64 0, 100
  br i1 %t74, label %L658, label %L655, !prof !5  ; -> loop.exit / loop.init
L655:
  store i64 0, ptr %t72
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L656
L656:
  %t76 = load i64, ptr %t72
  %t77 = mul i64 %t76, 16
  %t78 = getelementptr i8, ptr %t70, i64 %t77
  %t79 = getelementptr i8, ptr %t78, i64 0  ; Name
  %t80 = add i32 0, 1
  %t83 = icmp sge i32 %t80, 1
  %t84 = icmp sle i32 %t80, 2147483647
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L660, label %L659, !prof !1
L659:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  %t87 = inttoptr i64 %t86 to ptr
  store ptr %t87, ptr @__current_exception  ; bound check
  %t88 = load ptr, ptr @__pending_detail
  store ptr %t88, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L660:
  %t89 = getelementptr i8, ptr %t79, i64 0  ; First default
  store i32 %t80, ptr %t89
  %t90 = add i32 0, 0
  %t93 = icmp sge i32 %t90, 0
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L662, label %L661, !prof !1
L661:
  %t96 = ptrtoint ptr @__exc.constraint_error to i64
  %t97 = inttoptr i64 %t96 to ptr
  store ptr %t97, ptr @__current_exception  ; bound check
  %t98 = load ptr, ptr @__pending_detail
  store ptr %t98, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L662:
  %t99 = getelementptr i8, ptr %t79, i64 4  ; Last default
  store i32 %t90, ptr %t99
  %t100 = getelementptr i8, ptr %t78, i64 8  ; Value
  %t101 = add i32 0, 1
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L664, label %L663, !prof !1
L663:
  %t107 = ptrtoint ptr @__exc.constraint_error to i64
  %t108 = inttoptr i64 %t107 to ptr
  store ptr %t108, ptr @__current_exception  ; bound check
  %t109 = load ptr, ptr @__pending_detail
  store ptr %t109, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L664:
  %t110 = getelementptr i8, ptr %t100, i64 0  ; First default
  store i32 %t101, ptr %t110
  %t111 = add i32 0, 0
  %t114 = icmp sge i32 %t111, 0
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L666, label %L665, !prof !1
L665:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; bound check
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L666:
  %t120 = getelementptr i8, ptr %t100, i64 4  ; Last default
  store i32 %t111, ptr %t120
  br label %L657
L657:
  %t121 = add nuw i64 %t76, 1
  store i64 %t121, ptr %t72
  %t122 = icmp ult i64 %t121, 100
  br i1 %t122, label %L656, label %L658
L658:
  br label %L654
L654:
  %t124 = icmp eq i8 %t60, 0
  br i1 %t124, label %L667, label %L668
L667:
  br label %L668
L668:
  %t126 = icmp eq i8 %t60, 0
  br i1 %t126, label %L669, label %L670
L669:
  br label %L670
L670:
  %t128 = icmp eq i8 %t60, 0
  br i1 %t128, label %L671, label %L672
L671:
  br label %L672
L672:
  %t130 = icmp eq i8 %t60, 0
  br i1 %t130, label %L673, label %L674
L673:
  br label %L674
L674:
  %t132 = icmp eq i8 %t60, 0
  br i1 %t132, label %L675, label %L676
L675:
  %t135 = icmp sgt i8 1, 100
  br i1 %t135, label %L677, label %L678
L678:
  %t138 = sext i8 1 to i32
  %t139 = icmp sge i32 %t138, 1
  %t140 = icmp sle i32 %t138, 100
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L680, label %L679, !prof !1
L679:
  %t142 = ptrtoint ptr @__exc.constraint_error to i64
  %t143 = inttoptr i64 %t142 to ptr
  store ptr %t143, ptr @__current_exception  ; bound check
  %t144 = load ptr, ptr @__pending_detail
  store ptr %t144, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L680:
  %t147 = sext i8 100 to i32
  %t148 = icmp sge i32 %t147, 1
  %t149 = icmp sle i32 %t147, 100
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L682, label %L681, !prof !1
L681:
  %t151 = ptrtoint ptr @__exc.constraint_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; bound check
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L682:
  br label %L677
L677:
  br label %L676
L676:
  %t154 = getelementptr i8, ptr %t12, i64 1656  ; Content
  %t155 = add i32 0, 0
  %t158 = icmp sge i32 %t155, 0
  %t159 = icmp sle i32 %t155, 2147483647
  %t160 = and i1 %t158, %t159
  br i1 %t160, label %L684, label %L683, !prof !1
L683:
  %t161 = ptrtoint ptr @__exc.constraint_error to i64
  %t162 = inttoptr i64 %t161 to ptr
  store ptr %t162, ptr @__current_exception  ; bound check
  %t163 = load ptr, ptr @__pending_detail
  store ptr %t163, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L684:
  %t164 = getelementptr i8, ptr %t154, i64 16  ; Length default
  store i32 %t155, ptr %t164
  %t166 = getelementptr i8, ptr %t154, i64 20  ; Overflowed default
  store i8 0, ptr %t166
  %t167 = getelementptr i8, ptr %t154, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t167  ; access default = null
  invoke void @sparrow__client__response.initialize(ptr %answer_s12365)
          to label %L685 unwind label %L640
L685:
  store i32 1, ptr %t7
  ; [sparrow-s3.adb:185:7]
  ; CALL Send
  ; apply Send (procedure)
  %t170 = getelementptr [6 x i8], ptr @.str78, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t170, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd83, 1
  %t173 = load {ptr, ptr}, ptr %key_s12364
  %t175 = getelementptr [0 x i8], ptr @.str79, i64 0, i64 0
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %t175, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr @.bnd84, 1
  %t178 = getelementptr [0 x i8], ptr @.str80, i64 0, i64 0
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd85, 1
  invoke void @sparrow__s3__send_s3848941921(ptr %where_s12363, {ptr, ptr} %fat, {ptr, ptr} %t173, ptr %answer_s12365, {ptr, ptr} %fat.177, {ptr, ptr} %fat.180)
          to label %L686 unwind label %L640
L686:
  ; [sparrow-s3.adb:186:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Status (function)
  %t182 = invoke i32 @sparrow__client__status_s3065937977(ptr %answer_s12365)
          to label %L688 unwind label %L640
L688:
  %t183 = add i32 0, 200
  %t184 = add i32 0, 299
  %t185 = icmp sge i32 %t182, %t183
  %t186 = icmp sle i32 %t182, %t184
  %t187 = and i1 %t185, %t186
  %t188 = xor i1 %t187, 1
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br i1 %t190, label %L689, label %L690  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L689:
  ; [sparrow-s3.adb:187:10]
  ; RAISE sparrow__s3__s3_error
  ; apply To_String (function)
  ; apply Error_Of (function)
  %t192 = invoke {ptr, ptr} @sparrow__s3__error_of_s4030174306(ptr %answer_s12365)
          to label %L691 unwind label %L640
L691:
  %t193 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t192)
          to label %L692 unwind label %L640
L692:
  call void @__ada_pend_message({ptr, ptr} %t193)
  %t194 = ptrtoint ptr @__exc.sparrow__s3__s3_error to i64
  %t195 = inttoptr i64 %t194 to ptr
  store ptr %t195, ptr @__current_exception  ; raise statement
  %t196 = load ptr, ptr @__pending_detail
  store ptr %t196, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L639
L690:
  br label %L687
  ; -- END IF
L687:
  br label %L693
L640:
  %t197 = landingpad { ptr, i32 }
          cleanup
  br label %L639
L638:
  %t198 = call i64 @__ada_current_exception()
  %t199 = load ptr, ptr @__reported_detail
  %t200 = call ptr @__ada_master_current()
  store ptr %t200, ptr %t201
  br label %L694
L696:
  %t202 = load ptr, ptr %t201
  call void @__ada_master_unwind(ptr %t202)
  br label %L695
L694:
  br label %L698
L698:
  %t203 = load i32, ptr %t7
  switch i32 %t203, label %L699 [ i32 1, label %L700 ]
L700:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12365)
          to label %L701 unwind label %L697
L701:
  br label %L698
L697:
  %t206 = landingpad { ptr, i32 }
          cleanup
  br label %L696
L695:
  store i8 1, ptr @__finalize_failed
  br label %L698
L699:
  %t207 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t208 = icmp ne i8 %t207, 0
  br i1 %t208, label %L702, label %L703, !prof !0
L702:
  br label %L704
L704:
  %t209 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t209)  ; a Finalize propagated an exception
  unreachable
L703:
  store ptr %t199, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t198)  ; propagates after finalization
  unreachable
L693:
  %t210 = call ptr @__ada_master_current()
  store ptr %t210, ptr %t211
  br label %L705
L707:
  %t212 = load ptr, ptr %t211
  call void @__ada_master_unwind(ptr %t212)
  br label %L706
L705:
  br label %L709
L709:
  %t213 = load i32, ptr %t7
  switch i32 %t213, label %L710 [ i32 1, label %L711 ]
L711:
  store i32 0, ptr %t7
  invoke void @sparrow__client__response.finalize(ptr %answer_s12365)
          to label %L712 unwind label %L708
L712:
  br label %L709
L708:
  %t216 = landingpad { ptr, i32 }
          cleanup
  br label %L707
L706:
  store i8 1, ptr @__finalize_failed
  br label %L709
L710:
  %t217 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t218 = icmp ne i8 %t217, 0
  br i1 %t218, label %L713, label %L714, !prof !0
L713:
  br label %L704  ; a Finalize propagated an exception
L714:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Presigned
  ; [sparrow-s3.adb:192:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__presigned_s2267557227(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, i32 %p4) {
entry:
  %method_s12368 = alloca {ptr, ptr}
  %key_s12369 = alloca {ptr, ptr}
  %media_type_s12370 = alloca {ptr, ptr}
  %lifetime_s12371 = alloca i32
  %stamp_s12372 = alloca {ptr, ptr}
  %path_s12373 = alloca {ptr, ptr}
  %token_s12374 = alloca {ptr, ptr}
  %headers_s12375 = alloca {ptr, ptr}
  %t51 = alloca i1  ; whether the elements agree
  %t66 = alloca i8
  %query_s12376 = alloca {ptr, ptr}
  %t322 = alloca i1  ; whether the elements agree
  %signed_s12377 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L716, label %L715, !prof !1  ; stack extent probe
L715:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L716
L716:
  %where_s12367 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %method_s12368
  store {ptr, ptr} %p2, ptr %key_s12369
  store {ptr, ptr} %p3, ptr %media_type_s12370
  store i32 %p4, ptr %lifetime_s12371
  ; [sparrow-s3.adb:195:7]
  ; CONST Stamp : {ptr, ptr}
  ; apply Amz_Date (function)
  %t5 = call i64 @sparrow__s3__now_s3240360202()
  %t6 = call {ptr, ptr} @sparrow__s3__signatures__amz_date_s3849867844(i64 %t5)
  store {ptr, ptr} %t6, ptr %stamp_s12372  ; the object IS the result
  ; [sparrow-s3.adb:196:7]
  ; CONST Path : {ptr, ptr}
  ; apply Path_Of (function)
  %t8 = load {ptr, ptr}, ptr %key_s12369
  %t9 = call {ptr, ptr} @sparrow__s3__path_of_s2939395654(ptr %where_s12367, {ptr, ptr} %t8)
  store {ptr, ptr} %t9, ptr %path_s12373  ; the object IS the result
  ; [sparrow-s3.adb:197:7]
  ; CONST Token : {ptr, ptr}
  ; apply To_Str (function)
  %t11 = getelementptr i8, ptr %where_s12367, i64 144  ; field
  %t12 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t11)
  store {ptr, ptr} %t12, ptr %token_s12374  ; the object IS the result
  ; [sparrow-s3.adb:198:7]
  ; CONST Headers : {ptr, ptr}
  %t13 = getelementptr [5 x i8], ptr @.str81, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd86, 1
  ; apply To_Str (function)
  %t17 = getelementptr i8, ptr %where_s12367, i64 24  ; field
  %t18 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t17)
  ; [sparrow-s3.adb:199:42]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t19 = load {ptr, ptr}, ptr %media_type_s12370
  %t20 = getelementptr [0 x i8], ptr @.str82, i64 0, i64 0
  %fat.data.21 = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat.22 = insertvalue {ptr, ptr} %fat.data.21, ptr @.bnd87, 1
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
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
  %a.bounds.34 = extractvalue {ptr, ptr} %fat.22, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %t39 = sext i32 %a1.first.36 to i64
  %t40 = sext i32 %a1.last.38 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = icmp eq i64 %t33, %t44
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.data.47 = extractvalue {ptr, ptr} %fat.22, 0
  %t48 = icmp eq i64 %t33, 0
  %t49 = icmp eq i64 %t44, 0
  %t50 = and i1 %t48, %t49
  store i1 %t45, ptr %t51
  br i1 %t45, label %L718, label %L719
L718:
  %t52 = call i32 @memcmp (ptr %a.data, ptr %a.data.47, i64 %t33)
  %t53 = icmp eq i32 %t52, 0
  store i1 %t53, ptr %t51
  br label %L719
L719:
  %t54 = load i1, ptr %t51
  %t55 = or i1 %t50, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L720, label %L721  ; IF expression condition
L720:
  %t58 = getelementptr [0 x i8], ptr @.str83, i64 0, i64 0
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr @.bnd88, 1
  br label %L722
L722:
  br label %L717
L721:
  %t62 = getelementptr [13 x i8], ptr @.str84, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd89, 1
  %t65 = load {ptr, ptr}, ptr %media_type_s12370
  store i8 10, ptr %t66
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd90, 1
  %a.bounds.69 = extractvalue {ptr, ptr} %fat.68, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %a.data.74 = extractvalue {ptr, ptr} %fat.68, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %fat.64, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %a.data.80 = extractvalue {ptr, ptr} %fat.64, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %a.data.86 = extractvalue {ptr, ptr} %t65, 0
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
  %t108 = sext i32 1 to i64
  %t109 = add i64 %t108, %t106
  %t110 = sub i64 %t109, 1  ; low + total_len - 1
  %t111 = icmp ne i64 %t106, 0
  %t113 = sext i32 2147483647 to i64
  %t114 = icmp sgt i64 %t110, %t113
  %t115 = and i1 %t114, %t111  ; upper-bound check (non-null result)
  br i1 %t115, label %L723, label %L724, !prof !0
L723:
  br label %L725
L725:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t116)  ; catenation result upper bound exceeds index subtype
  unreachable
L724:
  %a.block.bytes = add i64 %t106, 8  ; bounds and elements together
  %a.bounds.118 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.119 = getelementptr i8, ptr %a.bounds.118, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.119, ptr %a.data.74, i64 %t92, i1 false)
  %t120 = getelementptr i8, ptr %a.data.119, i64 %t92
  call void @llvm.memcpy.p0.p0.i64(ptr %t120, ptr %a.data.80, i64 %t98, i1 false)
  %t121 = add i64 %t92, %t98  ; past operand 2
  %t122 = getelementptr i8, ptr %a.data.119, i64 %t121
  call void @llvm.memcpy.p0.p0.i64(ptr %t122, ptr %a.data.86, i64 %t105, i1 false)
  %t123 = trunc i64 %t110 to i32
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  store i32 1, ptr %a1.first.addr.124
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  store i32 %t123, ptr %a1.last.addr.125
  %fat.data.126 = insertvalue {ptr, ptr} undef, ptr %a.data.119, 0
  %fat.127 = insertvalue {ptr, ptr} %fat.data.126, ptr %a.bounds.118, 1
  br label %L726
L726:
  br label %L717
L717:
  %t128 = phi {ptr, ptr} [ %fat.60, %L722 ], [ %fat.127, %L726 ]
  %a.bounds.129 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %a.data.134 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %a.data.140 = extractvalue {ptr, ptr} %t18, 0
  %a.bounds.141 = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 0
  %a1.first.143 = load i32, ptr %a1.first.addr.142
  %a1.last.addr.144 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.145 = load i32, ptr %a1.last.addr.144
  %a.data.146 = extractvalue {ptr, ptr} %t128, 0
  %t147 = sext i32 %a1.first.131 to i64
  %t148 = sext i32 %a1.last.133 to i64
  %t149 = sub i64 %t148, %t147
  %t150 = add i64 %t149, 1
  %t151 = icmp sgt i64 %t147, %t148
  %t152 = select i1 %t151, i64 0, i64 %t150
  %t153 = sext i32 %a1.first.137 to i64
  %t154 = sext i32 %a1.last.139 to i64
  %t155 = sub i64 %t154, %t153
  %t156 = add i64 %t155, 1
  %t157 = icmp sgt i64 %t153, %t154
  %t158 = select i1 %t157, i64 0, i64 %t156
  %t159 = add i64 %t152, %t158
  %t160 = sext i32 %a1.first.143 to i64
  %t161 = sext i32 %a1.last.145 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = add i64 %t159, %t165
  %t167 = icmp eq i64 %t152, 0
  %t168 = select i1 %t167, i32 %a1.first.137, i32 %a1.first.131  ; result low (null-left → right's low)
  %t169 = icmp eq i64 %t159, 0
  %t170 = select i1 %t169, i32 %a1.first.143, i32 %t168  ; result low (null-left → right's low)
  %t171 = sext i32 %t170 to i64
  %t172 = add i64 %t171, %t166
  %t173 = sub i64 %t172, 1  ; low + total_len - 1
  %t174 = sext i32 %a1.last.145 to i64
  %t175 = select i1 %t169, i64 %t174, i64 %t173  ; result high (null-left → right's high)
  %t176 = icmp ne i64 %t166, 0
  %t178 = sext i32 2147483647 to i64
  %t179 = icmp sgt i64 %t175, %t178
  %t180 = and i1 %t179, %t176  ; upper-bound check (non-null result)
  br i1 %t180, label %L727, label %L728, !prof !0
L727:
  br label %L725  ; catenation result upper bound exceeds index subtype
L728:
  %a.block.bytes.181 = add i64 %t166, 8  ; bounds and elements together
  %stack.now.182 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.183 = ptrtoint ptr %stack.now.182 to i64
  %frame.reaches = sub i64 %stack.now.addr.183, %a.block.bytes.181  ; where this frame reaches
  %stack.floor.185 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.186 = icmp ugt i64 %frame.reaches, %stack.floor.185
  br i1 %stack.fits.186, label %L730, label %L729, !prof !1  ; stack extent probe
L729:
  call void @__ada_stack_check(i64 %a.block.bytes.181)  ; storage exhaustion check
  br label %L730
L730:
  %t187 = alloca i8, i64 %a.block.bytes.181, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t187)
  %a.data.188 = getelementptr i8, ptr %t187, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.188, ptr %a.data.134, i64 %t152, i1 false)
  %t189 = getelementptr i8, ptr %a.data.188, i64 %t152
  call void @llvm.memcpy.p0.p0.i64(ptr %t189, ptr %a.data.140, i64 %t158, i1 false)
  %t190 = add i64 %t152, %t158  ; past operand 2
  %t191 = getelementptr i8, ptr %a.data.188, i64 %t190
  call void @llvm.memcpy.p0.p0.i64(ptr %t191, ptr %a.data.146, i64 %t165, i1 false)
  %t192 = trunc i64 %t175 to i32
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %t187, i32 0
  store i32 %t170, ptr %a1.first.addr.193
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %t187, i32 1
  store i32 %t192, ptr %a1.last.addr.194
  %fat.data.195 = insertvalue {ptr, ptr} undef, ptr %a.data.188, 0
  %fat.196 = insertvalue {ptr, ptr} %fat.data.195, ptr %t187, 1
  store {ptr, ptr} %fat.196, ptr %headers_s12375  ; the object IS the result
  ; [sparrow-s3.adb:200:7]
  ; CONST Query : {ptr, ptr}
  %t197 = getelementptr [32 x i8], ptr @.str85, i64 0, i64 0
  %fat.data.198 = insertvalue {ptr, ptr} undef, ptr %t197, 0
  %fat.199 = insertvalue {ptr, ptr} %fat.data.198, ptr @.bnd91, 1
  %t200 = getelementptr [18 x i8], ptr @.str86, i64 0, i64 0
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %t200, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr @.bnd92, 1
  ; apply Uri_Encode (function)
  ; apply To_Str (function)
  %t204 = getelementptr i8, ptr %where_s12367, i64 96  ; field
  %t205 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t204)
  %t206 = getelementptr [1 x i8], ptr @.str87, i64 0, i64 0
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr @.bnd93, 1
  ; apply Scope (function)
  %t209 = load {ptr, ptr}, ptr %stamp_s12372
  ; apply To_Str (function)
  %t211 = getelementptr i8, ptr %where_s12367, i64 72  ; field
  %t212 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t211)
  %t213 = load {ptr, ptr}, ptr @sparrow__s3__service
  %t214 = call {ptr, ptr} @sparrow__s3__signatures__scope_s3081327883({ptr, ptr} %t209, {ptr, ptr} %t212, {ptr, ptr} %t213)
  %a.bounds.215 = extractvalue {ptr, ptr} %t205, 1
  %a1.first.addr.216 = getelementptr inbounds i32, ptr %a.bounds.215, i32 0
  %a1.first.217 = load i32, ptr %a1.first.addr.216
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.215, i32 1
  %a1.last.219 = load i32, ptr %a1.last.addr.218
  %a.data.220 = extractvalue {ptr, ptr} %t205, 0
  %a.bounds.221 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.223 = load i32, ptr %a1.first.addr.222
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.225 = load i32, ptr %a1.last.addr.224
  %a.data.226 = extractvalue {ptr, ptr} %fat.208, 0
  %a.bounds.227 = extractvalue {ptr, ptr} %t214, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %a.data.232 = extractvalue {ptr, ptr} %t214, 0
  %t233 = sext i32 %a1.first.217 to i64
  %t234 = sext i32 %a1.last.219 to i64
  %t235 = sub i64 %t234, %t233
  %t236 = add i64 %t235, 1
  %t237 = icmp sgt i64 %t233, %t234
  %t238 = select i1 %t237, i64 0, i64 %t236
  %t239 = sext i32 %a1.first.223 to i64
  %t240 = sext i32 %a1.last.225 to i64
  %t241 = sub i64 %t240, %t239
  %t242 = add i64 %t241, 1
  %t243 = icmp sgt i64 %t239, %t240
  %t244 = select i1 %t243, i64 0, i64 %t242
  %t245 = add i64 %t238, %t244
  %t246 = sext i32 %a1.first.229 to i64
  %t247 = sext i32 %a1.last.231 to i64
  %t248 = sub i64 %t247, %t246
  %t249 = add i64 %t248, 1
  %t250 = icmp sgt i64 %t246, %t247
  %t251 = select i1 %t250, i64 0, i64 %t249
  %t252 = add i64 %t245, %t251
  %t253 = icmp eq i64 %t238, 0
  %t254 = select i1 %t253, i32 %a1.first.223, i32 %a1.first.217  ; result low (null-left → right's low)
  %t255 = icmp eq i64 %t245, 0
  %t256 = select i1 %t255, i32 %a1.first.229, i32 %t254  ; result low (null-left → right's low)
  %t257 = sext i32 %t256 to i64
  %t258 = add i64 %t257, %t252
  %t259 = sub i64 %t258, 1  ; low + total_len - 1
  %t260 = sext i32 %a1.last.231 to i64
  %t261 = select i1 %t255, i64 %t260, i64 %t259  ; result high (null-left → right's high)
  %t262 = icmp ne i64 %t252, 0
  %t264 = sext i32 2147483647 to i64
  %t265 = icmp sgt i64 %t261, %t264
  %t266 = and i1 %t265, %t262  ; upper-bound check (non-null result)
  br i1 %t266, label %L731, label %L732, !prof !0
L731:
  br label %L725  ; catenation result upper bound exceeds index subtype
L732:
  %a.block.bytes.267 = add i64 %t252, 8  ; bounds and elements together
  %a.bounds.268 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.267)
  %a.data.269 = getelementptr i8, ptr %a.bounds.268, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.269, ptr %a.data.220, i64 %t238, i1 false)
  %t270 = getelementptr i8, ptr %a.data.269, i64 %t238
  call void @llvm.memcpy.p0.p0.i64(ptr %t270, ptr %a.data.226, i64 %t244, i1 false)
  %t271 = add i64 %t238, %t244  ; past operand 2
  %t272 = getelementptr i8, ptr %a.data.269, i64 %t271
  call void @llvm.memcpy.p0.p0.i64(ptr %t272, ptr %a.data.232, i64 %t251, i1 false)
  %t273 = trunc i64 %t261 to i32
  %a1.first.addr.274 = getelementptr inbounds i32, ptr %a.bounds.268, i32 0
  store i32 %t256, ptr %a1.first.addr.274
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.268, i32 1
  store i32 %t273, ptr %a1.last.addr.275
  %fat.data.276 = insertvalue {ptr, ptr} undef, ptr %a.data.269, 0
  %fat.277 = insertvalue {ptr, ptr} %fat.data.276, ptr %a.bounds.268, 1
  %t279 = call {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr} %fat.277, i8 0)
  %t280 = getelementptr [12 x i8], ptr @.str88, i64 0, i64 0
  %fat.data.281 = insertvalue {ptr, ptr} undef, ptr %t280, 0
  %fat.282 = insertvalue {ptr, ptr} %fat.data.281, ptr @.bnd94, 1
  %t283 = load {ptr, ptr}, ptr %stamp_s12372
  %t284 = getelementptr [15 x i8], ptr @.str89, i64 0, i64 0
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %t284, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr @.bnd95, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t287 = load i32, ptr %lifetime_s12371, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t288 = sext i32 %t287 to i64
  %t289 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t288)
  ; [sparrow-s3.adb:206:12]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t290 = load {ptr, ptr}, ptr %token_s12374
  %t291 = getelementptr [0 x i8], ptr @.str90, i64 0, i64 0
  %fat.data.292 = insertvalue {ptr, ptr} undef, ptr %t291, 0
  %fat.293 = insertvalue {ptr, ptr} %fat.data.292, ptr @.bnd96, 1
  %a.bounds.294 = extractvalue {ptr, ptr} %t290, 1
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
  %a.bounds.305 = extractvalue {ptr, ptr} %fat.293, 1
  %a1.first.addr.306 = getelementptr inbounds i32, ptr %a.bounds.305, i32 0
  %a1.first.307 = load i32, ptr %a1.first.addr.306
  %a1.last.addr.308 = getelementptr inbounds i32, ptr %a.bounds.305, i32 1
  %a1.last.309 = load i32, ptr %a1.last.addr.308
  %t310 = sext i32 %a1.first.307 to i64
  %t311 = sext i32 %a1.last.309 to i64
  %t312 = sub i64 %t311, %t310
  %t313 = add i64 %t312, 1
  %t314 = icmp sgt i64 %t310, %t311
  %t315 = select i1 %t314, i64 0, i64 %t313
  %t316 = icmp eq i64 %t304, %t315
  %a.data.317 = extractvalue {ptr, ptr} %t290, 0
  %a.data.318 = extractvalue {ptr, ptr} %fat.293, 0
  %t319 = icmp eq i64 %t304, 0
  %t320 = icmp eq i64 %t315, 0
  %t321 = and i1 %t319, %t320
  store i1 %t316, ptr %t322
  br i1 %t316, label %L734, label %L735
L734:
  %t323 = call i32 @memcmp (ptr %a.data.317, ptr %a.data.318, i64 %t304)
  %t324 = icmp eq i32 %t323, 0
  store i1 %t324, ptr %t322
  br label %L735
L735:
  %t325 = load i1, ptr %t322
  %t326 = or i1 %t321, %t325
  %t327 = zext i1 %t326 to i8
  %t328 = icmp ne i8 %t327, 0
  br i1 %t328, label %L736, label %L737  ; IF expression condition
L736:
  %t329 = getelementptr [0 x i8], ptr @.str91, i64 0, i64 0
  %fat.data.330 = insertvalue {ptr, ptr} undef, ptr %t329, 0
  %fat.331 = insertvalue {ptr, ptr} %fat.data.330, ptr @.bnd97, 1
  br label %L738
L738:
  br label %L733
L737:
  %t332 = getelementptr [22 x i8], ptr @.str92, i64 0, i64 0
  %fat.data.333 = insertvalue {ptr, ptr} undef, ptr %t332, 0
  %fat.334 = insertvalue {ptr, ptr} %fat.data.333, ptr @.bnd98, 1
  ; apply Uri_Encode (function)
  %t335 = load {ptr, ptr}, ptr %token_s12374
  %t337 = call {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr} %t335, i8 0)
  %a.bounds.338 = extractvalue {ptr, ptr} %fat.334, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %a.data.343 = extractvalue {ptr, ptr} %fat.334, 0
  %a.bounds.344 = extractvalue {ptr, ptr} %t337, 1
  %a1.first.addr.345 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  %a1.first.346 = load i32, ptr %a1.first.addr.345
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  %a1.last.348 = load i32, ptr %a1.last.addr.347
  %a.data.349 = extractvalue {ptr, ptr} %t337, 0
  %t350 = sext i32 %a1.first.340 to i64
  %t351 = sext i32 %a1.last.342 to i64
  %t352 = sub i64 %t351, %t350
  %t353 = add i64 %t352, 1
  %t354 = icmp sgt i64 %t350, %t351
  %t355 = select i1 %t354, i64 0, i64 %t353
  %t356 = sext i32 %a1.first.346 to i64
  %t357 = sext i32 %a1.last.348 to i64
  %t358 = sub i64 %t357, %t356
  %t359 = add i64 %t358, 1
  %t360 = icmp sgt i64 %t356, %t357
  %t361 = select i1 %t360, i64 0, i64 %t359
  %t362 = add i64 %t355, %t361
  %t363 = icmp eq i64 %t355, 0
  %t364 = select i1 %t363, i32 %a1.first.346, i32 %a1.first.340  ; result low (null-left → right's low)
  %t365 = sext i32 %t364 to i64
  %t366 = add i64 %t365, %t362
  %t367 = sub i64 %t366, 1  ; low + total_len - 1
  %t368 = sext i32 %a1.last.348 to i64
  %t369 = select i1 %t363, i64 %t368, i64 %t367  ; result high (null-left → right's high)
  %t370 = icmp ne i64 %t362, 0
  %t372 = sext i32 2147483647 to i64
  %t373 = icmp sgt i64 %t369, %t372
  %t374 = and i1 %t373, %t370  ; upper-bound check (non-null result)
  br i1 %t374, label %L739, label %L740, !prof !0
L739:
  br label %L725  ; catenation result upper bound exceeds index subtype
L740:
  %a.block.bytes.375 = add i64 %t362, 8  ; bounds and elements together
  %a.bounds.376 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.375)
  %a.data.377 = getelementptr i8, ptr %a.bounds.376, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.377, ptr %a.data.343, i64 %t355, i1 false)
  %t378 = getelementptr i8, ptr %a.data.377, i64 %t355
  call void @llvm.memcpy.p0.p0.i64(ptr %t378, ptr %a.data.349, i64 %t361, i1 false)
  %t379 = trunc i64 %t369 to i32
  %a1.first.addr.380 = getelementptr inbounds i32, ptr %a.bounds.376, i32 0
  store i32 %t364, ptr %a1.first.addr.380
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.376, i32 1
  store i32 %t379, ptr %a1.last.addr.381
  %fat.data.382 = insertvalue {ptr, ptr} undef, ptr %a.data.377, 0
  %fat.383 = insertvalue {ptr, ptr} %fat.data.382, ptr %a.bounds.376, 1
  br label %L741
L741:
  br label %L733
L733:
  %t384 = phi {ptr, ptr} [ %fat.331, %L738 ], [ %fat.383, %L741 ]
  %t385 = getelementptr [21 x i8], ptr @.str93, i64 0, i64 0
  %fat.data.386 = insertvalue {ptr, ptr} undef, ptr %t385, 0
  %fat.387 = insertvalue {ptr, ptr} %fat.data.386, ptr @.bnd99, 1
  ; apply Uri_Encode (function)
  ; apply Signed_Headers (function)
  %t388 = load {ptr, ptr}, ptr %headers_s12375
  %t389 = call {ptr, ptr} @sparrow__s3__signatures__signed_headers_s2511072277({ptr, ptr} %t388)
  %t391 = call {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr} %t389, i8 0)
  %a.bounds.392 = extractvalue {ptr, ptr} %fat.199, 1
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.392, i32 0
  %a1.first.394 = load i32, ptr %a1.first.addr.393
  %a1.last.addr.395 = getelementptr inbounds i32, ptr %a.bounds.392, i32 1
  %a1.last.396 = load i32, ptr %a1.last.addr.395
  %a.data.397 = extractvalue {ptr, ptr} %fat.199, 0
  %a.bounds.398 = extractvalue {ptr, ptr} %fat.202, 1
  %a1.first.addr.399 = getelementptr inbounds i32, ptr %a.bounds.398, i32 0
  %a1.first.400 = load i32, ptr %a1.first.addr.399
  %a1.last.addr.401 = getelementptr inbounds i32, ptr %a.bounds.398, i32 1
  %a1.last.402 = load i32, ptr %a1.last.addr.401
  %a.data.403 = extractvalue {ptr, ptr} %fat.202, 0
  %a.bounds.404 = extractvalue {ptr, ptr} %t279, 1
  %a1.first.addr.405 = getelementptr inbounds i32, ptr %a.bounds.404, i32 0
  %a1.first.406 = load i32, ptr %a1.first.addr.405
  %a1.last.addr.407 = getelementptr inbounds i32, ptr %a.bounds.404, i32 1
  %a1.last.408 = load i32, ptr %a1.last.addr.407
  %a.data.409 = extractvalue {ptr, ptr} %t279, 0
  %a.bounds.410 = extractvalue {ptr, ptr} %fat.282, 1
  %a1.first.addr.411 = getelementptr inbounds i32, ptr %a.bounds.410, i32 0
  %a1.first.412 = load i32, ptr %a1.first.addr.411
  %a1.last.addr.413 = getelementptr inbounds i32, ptr %a.bounds.410, i32 1
  %a1.last.414 = load i32, ptr %a1.last.addr.413
  %a.data.415 = extractvalue {ptr, ptr} %fat.282, 0
  %a.bounds.416 = extractvalue {ptr, ptr} %t283, 1
  %a1.first.addr.417 = getelementptr inbounds i32, ptr %a.bounds.416, i32 0
  %a1.first.418 = load i32, ptr %a1.first.addr.417
  %a1.last.addr.419 = getelementptr inbounds i32, ptr %a.bounds.416, i32 1
  %a1.last.420 = load i32, ptr %a1.last.addr.419
  %a.data.421 = extractvalue {ptr, ptr} %t283, 0
  %a.bounds.422 = extractvalue {ptr, ptr} %fat.286, 1
  %a1.first.addr.423 = getelementptr inbounds i32, ptr %a.bounds.422, i32 0
  %a1.first.424 = load i32, ptr %a1.first.addr.423
  %a1.last.addr.425 = getelementptr inbounds i32, ptr %a.bounds.422, i32 1
  %a1.last.426 = load i32, ptr %a1.last.addr.425
  %a.data.427 = extractvalue {ptr, ptr} %fat.286, 0
  %a.bounds.428 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.429 = getelementptr inbounds i32, ptr %a.bounds.428, i32 0
  %a1.first.430 = load i32, ptr %a1.first.addr.429
  %a1.last.addr.431 = getelementptr inbounds i32, ptr %a.bounds.428, i32 1
  %a1.last.432 = load i32, ptr %a1.last.addr.431
  %a.data.433 = extractvalue {ptr, ptr} %t289, 0
  %a.bounds.434 = extractvalue {ptr, ptr} %t384, 1
  %a1.first.addr.435 = getelementptr inbounds i32, ptr %a.bounds.434, i32 0
  %a1.first.436 = load i32, ptr %a1.first.addr.435
  %a1.last.addr.437 = getelementptr inbounds i32, ptr %a.bounds.434, i32 1
  %a1.last.438 = load i32, ptr %a1.last.addr.437
  %a.data.439 = extractvalue {ptr, ptr} %t384, 0
  %a.bounds.440 = extractvalue {ptr, ptr} %fat.387, 1
  %a1.first.addr.441 = getelementptr inbounds i32, ptr %a.bounds.440, i32 0
  %a1.first.442 = load i32, ptr %a1.first.addr.441
  %a1.last.addr.443 = getelementptr inbounds i32, ptr %a.bounds.440, i32 1
  %a1.last.444 = load i32, ptr %a1.last.addr.443
  %a.data.445 = extractvalue {ptr, ptr} %fat.387, 0
  %a.bounds.446 = extractvalue {ptr, ptr} %t391, 1
  %a1.first.addr.447 = getelementptr inbounds i32, ptr %a.bounds.446, i32 0
  %a1.first.448 = load i32, ptr %a1.first.addr.447
  %a1.last.addr.449 = getelementptr inbounds i32, ptr %a.bounds.446, i32 1
  %a1.last.450 = load i32, ptr %a1.last.addr.449
  %a.data.451 = extractvalue {ptr, ptr} %t391, 0
  %t452 = sext i32 %a1.first.394 to i64
  %t453 = sext i32 %a1.last.396 to i64
  %t454 = sub i64 %t453, %t452
  %t455 = add i64 %t454, 1
  %t456 = icmp sgt i64 %t452, %t453
  %t457 = select i1 %t456, i64 0, i64 %t455
  %t458 = sext i32 %a1.first.400 to i64
  %t459 = sext i32 %a1.last.402 to i64
  %t460 = sub i64 %t459, %t458
  %t461 = add i64 %t460, 1
  %t462 = icmp sgt i64 %t458, %t459
  %t463 = select i1 %t462, i64 0, i64 %t461
  %t464 = add i64 %t457, %t463
  %t465 = sext i32 %a1.first.406 to i64
  %t466 = sext i32 %a1.last.408 to i64
  %t467 = sub i64 %t466, %t465
  %t468 = add i64 %t467, 1
  %t469 = icmp sgt i64 %t465, %t466
  %t470 = select i1 %t469, i64 0, i64 %t468
  %t471 = add i64 %t464, %t470
  %t472 = sext i32 %a1.first.412 to i64
  %t473 = sext i32 %a1.last.414 to i64
  %t474 = sub i64 %t473, %t472
  %t475 = add i64 %t474, 1
  %t476 = icmp sgt i64 %t472, %t473
  %t477 = select i1 %t476, i64 0, i64 %t475
  %t478 = add i64 %t471, %t477
  %t479 = sext i32 %a1.first.418 to i64
  %t480 = sext i32 %a1.last.420 to i64
  %t481 = sub i64 %t480, %t479
  %t482 = add i64 %t481, 1
  %t483 = icmp sgt i64 %t479, %t480
  %t484 = select i1 %t483, i64 0, i64 %t482
  %t485 = add i64 %t478, %t484
  %t486 = sext i32 %a1.first.424 to i64
  %t487 = sext i32 %a1.last.426 to i64
  %t488 = sub i64 %t487, %t486
  %t489 = add i64 %t488, 1
  %t490 = icmp sgt i64 %t486, %t487
  %t491 = select i1 %t490, i64 0, i64 %t489
  %t492 = add i64 %t485, %t491
  %t493 = sext i32 %a1.first.430 to i64
  %t494 = sext i32 %a1.last.432 to i64
  %t495 = sub i64 %t494, %t493
  %t496 = add i64 %t495, 1
  %t497 = icmp sgt i64 %t493, %t494
  %t498 = select i1 %t497, i64 0, i64 %t496
  %t499 = add i64 %t492, %t498
  %t500 = sext i32 %a1.first.436 to i64
  %t501 = sext i32 %a1.last.438 to i64
  %t502 = sub i64 %t501, %t500
  %t503 = add i64 %t502, 1
  %t504 = icmp sgt i64 %t500, %t501
  %t505 = select i1 %t504, i64 0, i64 %t503
  %t506 = add i64 %t499, %t505
  %t507 = sext i32 %a1.first.442 to i64
  %t508 = sext i32 %a1.last.444 to i64
  %t509 = sub i64 %t508, %t507
  %t510 = add i64 %t509, 1
  %t511 = icmp sgt i64 %t507, %t508
  %t512 = select i1 %t511, i64 0, i64 %t510
  %t513 = add i64 %t506, %t512
  %t514 = sext i32 %a1.first.448 to i64
  %t515 = sext i32 %a1.last.450 to i64
  %t516 = sub i64 %t515, %t514
  %t517 = add i64 %t516, 1
  %t518 = icmp sgt i64 %t514, %t515
  %t519 = select i1 %t518, i64 0, i64 %t517
  %t520 = add i64 %t513, %t519
  %t521 = icmp eq i64 %t457, 0
  %t522 = select i1 %t521, i32 %a1.first.400, i32 %a1.first.394  ; result low (null-left → right's low)
  %t523 = icmp eq i64 %t464, 0
  %t524 = select i1 %t523, i32 %a1.first.406, i32 %t522  ; result low (null-left → right's low)
  %t525 = icmp eq i64 %t471, 0
  %t526 = select i1 %t525, i32 %a1.first.412, i32 %t524  ; result low (null-left → right's low)
  %t527 = icmp eq i64 %t478, 0
  %t528 = select i1 %t527, i32 %a1.first.418, i32 %t526  ; result low (null-left → right's low)
  %t529 = icmp eq i64 %t485, 0
  %t530 = select i1 %t529, i32 %a1.first.424, i32 %t528  ; result low (null-left → right's low)
  %t531 = icmp eq i64 %t492, 0
  %t532 = select i1 %t531, i32 %a1.first.430, i32 %t530  ; result low (null-left → right's low)
  %t533 = icmp eq i64 %t499, 0
  %t534 = select i1 %t533, i32 %a1.first.436, i32 %t532  ; result low (null-left → right's low)
  %t535 = icmp eq i64 %t506, 0
  %t536 = select i1 %t535, i32 %a1.first.442, i32 %t534  ; result low (null-left → right's low)
  %t537 = icmp eq i64 %t513, 0
  %t538 = select i1 %t537, i32 %a1.first.448, i32 %t536  ; result low (null-left → right's low)
  %t539 = sext i32 %t538 to i64
  %t540 = add i64 %t539, %t520
  %t541 = sub i64 %t540, 1  ; low + total_len - 1
  %t542 = sext i32 %a1.last.450 to i64
  %t543 = select i1 %t537, i64 %t542, i64 %t541  ; result high (null-left → right's high)
  %t544 = icmp ne i64 %t520, 0
  %t546 = sext i32 2147483647 to i64
  %t547 = icmp sgt i64 %t543, %t546
  %t548 = and i1 %t547, %t544  ; upper-bound check (non-null result)
  br i1 %t548, label %L742, label %L743, !prof !0
L742:
  br label %L725  ; catenation result upper bound exceeds index subtype
L743:
  %a.block.bytes.549 = add i64 %t520, 8  ; bounds and elements together
  %stack.now.550 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.551 = ptrtoint ptr %stack.now.550 to i64
  %frame.reaches.552 = sub i64 %stack.now.addr.551, %a.block.bytes.549  ; where this frame reaches
  %stack.floor.553 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.554 = icmp ugt i64 %frame.reaches.552, %stack.floor.553
  br i1 %stack.fits.554, label %L745, label %L744, !prof !1  ; stack extent probe
L744:
  call void @__ada_stack_check(i64 %a.block.bytes.549)  ; storage exhaustion check
  br label %L745
L745:
  %t555 = alloca i8, i64 %a.block.bytes.549, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t555)
  %a.data.556 = getelementptr i8, ptr %t555, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.556, ptr %a.data.397, i64 %t457, i1 false)
  %t557 = getelementptr i8, ptr %a.data.556, i64 %t457
  call void @llvm.memcpy.p0.p0.i64(ptr %t557, ptr %a.data.403, i64 %t463, i1 false)
  %t558 = add i64 %t457, %t463  ; past operand 2
  %t559 = getelementptr i8, ptr %a.data.556, i64 %t558
  call void @llvm.memcpy.p0.p0.i64(ptr %t559, ptr %a.data.409, i64 %t470, i1 false)
  %t560 = add i64 %t558, %t470  ; past operand 3
  %t561 = getelementptr i8, ptr %a.data.556, i64 %t560
  call void @llvm.memcpy.p0.p0.i64(ptr %t561, ptr %a.data.415, i64 %t477, i1 false)
  %t562 = add i64 %t560, %t477  ; past operand 4
  %t563 = getelementptr i8, ptr %a.data.556, i64 %t562
  call void @llvm.memcpy.p0.p0.i64(ptr %t563, ptr %a.data.421, i64 %t484, i1 false)
  %t564 = add i64 %t562, %t484  ; past operand 5
  %t565 = getelementptr i8, ptr %a.data.556, i64 %t564
  call void @llvm.memcpy.p0.p0.i64(ptr %t565, ptr %a.data.427, i64 %t491, i1 false)
  %t566 = add i64 %t564, %t491  ; past operand 6
  %t567 = getelementptr i8, ptr %a.data.556, i64 %t566
  call void @llvm.memcpy.p0.p0.i64(ptr %t567, ptr %a.data.433, i64 %t498, i1 false)
  %t568 = add i64 %t566, %t498  ; past operand 7
  %t569 = getelementptr i8, ptr %a.data.556, i64 %t568
  call void @llvm.memcpy.p0.p0.i64(ptr %t569, ptr %a.data.439, i64 %t505, i1 false)
  %t570 = add i64 %t568, %t505  ; past operand 8
  %t571 = getelementptr i8, ptr %a.data.556, i64 %t570
  call void @llvm.memcpy.p0.p0.i64(ptr %t571, ptr %a.data.445, i64 %t512, i1 false)
  %t572 = add i64 %t570, %t512  ; past operand 9
  %t573 = getelementptr i8, ptr %a.data.556, i64 %t572
  call void @llvm.memcpy.p0.p0.i64(ptr %t573, ptr %a.data.451, i64 %t519, i1 false)
  %t574 = trunc i64 %t543 to i32
  %a1.first.addr.575 = getelementptr inbounds i32, ptr %t555, i32 0
  store i32 %t538, ptr %a1.first.addr.575
  %a1.last.addr.576 = getelementptr inbounds i32, ptr %t555, i32 1
  store i32 %t574, ptr %a1.last.addr.576
  %fat.data.577 = insertvalue {ptr, ptr} undef, ptr %a.data.556, 0
  %fat.578 = insertvalue {ptr, ptr} %fat.data.577, ptr %t555, 1
  store {ptr, ptr} %fat.578, ptr %query_s12376  ; the object IS the result
  ; [sparrow-s3.adb:208:7]
  ; CONST Signed : {ptr, ptr}
  ; apply Signature (function)
  ; apply To_Str (function)
  %t580 = getelementptr i8, ptr %where_s12367, i64 120  ; field
  %t581 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t580)
  ; apply To_Str (function)
  %t583 = getelementptr i8, ptr %where_s12367, i64 72  ; field
  %t584 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t583)
  %t585 = load {ptr, ptr}, ptr @sparrow__s3__service
  %t586 = load {ptr, ptr}, ptr %stamp_s12372
  ; apply Canonical_Request (function)
  %t587 = load {ptr, ptr}, ptr %method_s12368
  %t588 = load {ptr, ptr}, ptr %path_s12373
  %t589 = load {ptr, ptr}, ptr %query_s12376
  %t590 = load {ptr, ptr}, ptr %headers_s12375
  %t591 = getelementptr [16 x i8], ptr @.str94, i64 0, i64 0
  %fat.data.592 = insertvalue {ptr, ptr} undef, ptr %t591, 0
  %fat.593 = insertvalue {ptr, ptr} %fat.data.592, ptr @.bnd100, 1
  %t594 = call {ptr, ptr} @sparrow__s3__signatures__canonical_request_s3907317785({ptr, ptr} %t587, {ptr, ptr} %t588, {ptr, ptr} %t589, {ptr, ptr} %t590, {ptr, ptr} %fat.593)
  %t595 = call {ptr, ptr} @sparrow__s3__signatures__signature_s3907317785({ptr, ptr} %t581, {ptr, ptr} %t584, {ptr, ptr} %t585, {ptr, ptr} %t586, {ptr, ptr} %t594)
  store {ptr, ptr} %t595, ptr %signed_s12377  ; the object IS the result
  ; [sparrow-s3.adb:212:7]
  ; RETURN from Presigned
  ; apply To_Str (function)
  %t597 = getelementptr i8, ptr %where_s12367, i64 0  ; field
  %t598 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t597)
  ; apply To_Str (function)
  %t600 = getelementptr i8, ptr %where_s12367, i64 24  ; field
  %t601 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t600)
  %t602 = load {ptr, ptr}, ptr %path_s12373
  %t603 = getelementptr [1 x i8], ptr @.str95, i64 0, i64 0
  %fat.data.604 = insertvalue {ptr, ptr} undef, ptr %t603, 0
  %fat.605 = insertvalue {ptr, ptr} %fat.data.604, ptr @.bnd101, 1
  %t606 = load {ptr, ptr}, ptr %query_s12376
  %t607 = getelementptr [17 x i8], ptr @.str96, i64 0, i64 0
  %fat.data.608 = insertvalue {ptr, ptr} undef, ptr %t607, 0
  %fat.609 = insertvalue {ptr, ptr} %fat.data.608, ptr @.bnd102, 1
  %t610 = load {ptr, ptr}, ptr %signed_s12377
  %a.bounds.611 = extractvalue {ptr, ptr} %t598, 1
  %a1.first.addr.612 = getelementptr inbounds i32, ptr %a.bounds.611, i32 0
  %a1.first.613 = load i32, ptr %a1.first.addr.612
  %a1.last.addr.614 = getelementptr inbounds i32, ptr %a.bounds.611, i32 1
  %a1.last.615 = load i32, ptr %a1.last.addr.614
  %a.data.616 = extractvalue {ptr, ptr} %t598, 0
  %a.bounds.617 = extractvalue {ptr, ptr} %t601, 1
  %a1.first.addr.618 = getelementptr inbounds i32, ptr %a.bounds.617, i32 0
  %a1.first.619 = load i32, ptr %a1.first.addr.618
  %a1.last.addr.620 = getelementptr inbounds i32, ptr %a.bounds.617, i32 1
  %a1.last.621 = load i32, ptr %a1.last.addr.620
  %a.data.622 = extractvalue {ptr, ptr} %t601, 0
  %a.bounds.623 = extractvalue {ptr, ptr} %t602, 1
  %a1.first.addr.624 = getelementptr inbounds i32, ptr %a.bounds.623, i32 0
  %a1.first.625 = load i32, ptr %a1.first.addr.624
  %a1.last.addr.626 = getelementptr inbounds i32, ptr %a.bounds.623, i32 1
  %a1.last.627 = load i32, ptr %a1.last.addr.626
  %a.data.628 = extractvalue {ptr, ptr} %t602, 0
  %a.bounds.629 = extractvalue {ptr, ptr} %fat.605, 1
  %a1.first.addr.630 = getelementptr inbounds i32, ptr %a.bounds.629, i32 0
  %a1.first.631 = load i32, ptr %a1.first.addr.630
  %a1.last.addr.632 = getelementptr inbounds i32, ptr %a.bounds.629, i32 1
  %a1.last.633 = load i32, ptr %a1.last.addr.632
  %a.data.634 = extractvalue {ptr, ptr} %fat.605, 0
  %a.bounds.635 = extractvalue {ptr, ptr} %t606, 1
  %a1.first.addr.636 = getelementptr inbounds i32, ptr %a.bounds.635, i32 0
  %a1.first.637 = load i32, ptr %a1.first.addr.636
  %a1.last.addr.638 = getelementptr inbounds i32, ptr %a.bounds.635, i32 1
  %a1.last.639 = load i32, ptr %a1.last.addr.638
  %a.data.640 = extractvalue {ptr, ptr} %t606, 0
  %a.bounds.641 = extractvalue {ptr, ptr} %fat.609, 1
  %a1.first.addr.642 = getelementptr inbounds i32, ptr %a.bounds.641, i32 0
  %a1.first.643 = load i32, ptr %a1.first.addr.642
  %a1.last.addr.644 = getelementptr inbounds i32, ptr %a.bounds.641, i32 1
  %a1.last.645 = load i32, ptr %a1.last.addr.644
  %a.data.646 = extractvalue {ptr, ptr} %fat.609, 0
  %a.bounds.647 = extractvalue {ptr, ptr} %t610, 1
  %a1.first.addr.648 = getelementptr inbounds i32, ptr %a.bounds.647, i32 0
  %a1.first.649 = load i32, ptr %a1.first.addr.648
  %a1.last.addr.650 = getelementptr inbounds i32, ptr %a.bounds.647, i32 1
  %a1.last.651 = load i32, ptr %a1.last.addr.650
  %a.data.652 = extractvalue {ptr, ptr} %t610, 0
  %t653 = sext i32 %a1.first.613 to i64
  %t654 = sext i32 %a1.last.615 to i64
  %t655 = sub i64 %t654, %t653
  %t656 = add i64 %t655, 1
  %t657 = icmp sgt i64 %t653, %t654
  %t658 = select i1 %t657, i64 0, i64 %t656
  %t659 = sext i32 %a1.first.619 to i64
  %t660 = sext i32 %a1.last.621 to i64
  %t661 = sub i64 %t660, %t659
  %t662 = add i64 %t661, 1
  %t663 = icmp sgt i64 %t659, %t660
  %t664 = select i1 %t663, i64 0, i64 %t662
  %t665 = add i64 %t658, %t664
  %t666 = sext i32 %a1.first.625 to i64
  %t667 = sext i32 %a1.last.627 to i64
  %t668 = sub i64 %t667, %t666
  %t669 = add i64 %t668, 1
  %t670 = icmp sgt i64 %t666, %t667
  %t671 = select i1 %t670, i64 0, i64 %t669
  %t672 = add i64 %t665, %t671
  %t673 = sext i32 %a1.first.631 to i64
  %t674 = sext i32 %a1.last.633 to i64
  %t675 = sub i64 %t674, %t673
  %t676 = add i64 %t675, 1
  %t677 = icmp sgt i64 %t673, %t674
  %t678 = select i1 %t677, i64 0, i64 %t676
  %t679 = add i64 %t672, %t678
  %t680 = sext i32 %a1.first.637 to i64
  %t681 = sext i32 %a1.last.639 to i64
  %t682 = sub i64 %t681, %t680
  %t683 = add i64 %t682, 1
  %t684 = icmp sgt i64 %t680, %t681
  %t685 = select i1 %t684, i64 0, i64 %t683
  %t686 = add i64 %t679, %t685
  %t687 = sext i32 %a1.first.643 to i64
  %t688 = sext i32 %a1.last.645 to i64
  %t689 = sub i64 %t688, %t687
  %t690 = add i64 %t689, 1
  %t691 = icmp sgt i64 %t687, %t688
  %t692 = select i1 %t691, i64 0, i64 %t690
  %t693 = add i64 %t686, %t692
  %t694 = sext i32 %a1.first.649 to i64
  %t695 = sext i32 %a1.last.651 to i64
  %t696 = sub i64 %t695, %t694
  %t697 = add i64 %t696, 1
  %t698 = icmp sgt i64 %t694, %t695
  %t699 = select i1 %t698, i64 0, i64 %t697
  %t700 = add i64 %t693, %t699
  %t701 = icmp eq i64 %t658, 0
  %t702 = select i1 %t701, i32 %a1.first.619, i32 %a1.first.613  ; result low (null-left → right's low)
  %t703 = icmp eq i64 %t665, 0
  %t704 = select i1 %t703, i32 %a1.first.625, i32 %t702  ; result low (null-left → right's low)
  %t705 = icmp eq i64 %t672, 0
  %t706 = select i1 %t705, i32 %a1.first.631, i32 %t704  ; result low (null-left → right's low)
  %t707 = icmp eq i64 %t679, 0
  %t708 = select i1 %t707, i32 %a1.first.637, i32 %t706  ; result low (null-left → right's low)
  %t709 = icmp eq i64 %t686, 0
  %t710 = select i1 %t709, i32 %a1.first.643, i32 %t708  ; result low (null-left → right's low)
  %t711 = icmp eq i64 %t693, 0
  %t712 = select i1 %t711, i32 %a1.first.649, i32 %t710  ; result low (null-left → right's low)
  %t713 = sext i32 %t712 to i64
  %t714 = add i64 %t713, %t700
  %t715 = sub i64 %t714, 1  ; low + total_len - 1
  %t716 = sext i32 %a1.last.651 to i64
  %t717 = select i1 %t711, i64 %t716, i64 %t715  ; result high (null-left → right's high)
  %t718 = icmp ne i64 %t700, 0
  %t720 = sext i32 2147483647 to i64
  %t721 = icmp sgt i64 %t717, %t720
  %t722 = and i1 %t721, %t718  ; upper-bound check (non-null result)
  br i1 %t722, label %L746, label %L747, !prof !0
L746:
  br label %L725  ; catenation result upper bound exceeds index subtype
L747:
  %a.block.bytes.723 = add i64 %t700, 8  ; bounds and elements together
  %a.bounds.724 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.723)
  %a.data.725 = getelementptr i8, ptr %a.bounds.724, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.725, ptr %a.data.616, i64 %t658, i1 false)
  %t726 = getelementptr i8, ptr %a.data.725, i64 %t658
  call void @llvm.memcpy.p0.p0.i64(ptr %t726, ptr %a.data.622, i64 %t664, i1 false)
  %t727 = add i64 %t658, %t664  ; past operand 2
  %t728 = getelementptr i8, ptr %a.data.725, i64 %t727
  call void @llvm.memcpy.p0.p0.i64(ptr %t728, ptr %a.data.628, i64 %t671, i1 false)
  %t729 = add i64 %t727, %t671  ; past operand 3
  %t730 = getelementptr i8, ptr %a.data.725, i64 %t729
  call void @llvm.memcpy.p0.p0.i64(ptr %t730, ptr %a.data.634, i64 %t678, i1 false)
  %t731 = add i64 %t729, %t678  ; past operand 4
  %t732 = getelementptr i8, ptr %a.data.725, i64 %t731
  call void @llvm.memcpy.p0.p0.i64(ptr %t732, ptr %a.data.640, i64 %t685, i1 false)
  %t733 = add i64 %t731, %t685  ; past operand 5
  %t734 = getelementptr i8, ptr %a.data.725, i64 %t733
  call void @llvm.memcpy.p0.p0.i64(ptr %t734, ptr %a.data.646, i64 %t692, i1 false)
  %t735 = add i64 %t733, %t692  ; past operand 6
  %t736 = getelementptr i8, ptr %a.data.725, i64 %t735
  call void @llvm.memcpy.p0.p0.i64(ptr %t736, ptr %a.data.652, i64 %t699, i1 false)
  %t737 = trunc i64 %t717 to i32
  %a1.first.addr.738 = getelementptr inbounds i32, ptr %a.bounds.724, i32 0
  store i32 %t712, ptr %a1.first.addr.738
  %a1.last.addr.739 = getelementptr inbounds i32, ptr %a.bounds.724, i32 1
  store i32 %t737, ptr %a1.last.addr.739
  %fat.data.740 = insertvalue {ptr, ptr} undef, ptr %a.data.725, 0
  %fat.741 = insertvalue {ptr, ptr} %fat.data.740, ptr %a.bounds.724, 1
  ret {ptr, ptr} %fat.741
}


; ============================================================
; FUNCTION Presigned_Get
  ; [sparrow-s3.adb:215:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__presigned_get_s4137265497(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1, i32 %p2) inlinehint {
entry:
  %key_s12379 = alloca {ptr, ptr}
  %lifetime_s12380 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L749, label %L748, !prof !1  ; stack extent probe
L748:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L749
L749:
  %where_s12378 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12379
  store i32 %p2, ptr %lifetime_s12380
  ; [sparrow-s3.adb:216:17]
  ; RETURN from Presigned_Get
  ; apply Presigned (function)
  %t6 = getelementptr [3 x i8], ptr @.str97, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd103, 1
  %t9 = load {ptr, ptr}, ptr %key_s12379
  %t10 = getelementptr [0 x i8], ptr @.str98, i64 0, i64 0
  %fat.data.11 = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat.12 = insertvalue {ptr, ptr} %fat.data.11, ptr @.bnd104, 1
  %t13 = load i32, ptr %lifetime_s12380, !range !9
  %t14 = call {ptr, ptr} @sparrow__s3__presigned_s2267557227(ptr %where_s12378, {ptr, ptr} %fat, {ptr, ptr} %t9, {ptr, ptr} %fat.12, i32 %t13)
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
; FUNCTION Presigned_Put
  ; [sparrow-s3.adb:218:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__presigned_put_s3976450619(ptr nonnull readonly dereferenceable(197) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3) inlinehint {
entry:
  %key_s12382 = alloca {ptr, ptr}
  %media_type_s12383 = alloca {ptr, ptr}
  %lifetime_s12384 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L751, label %L750, !prof !1  ; stack extent probe
L750:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L751
L751:
  %where_s12381 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12382
  store {ptr, ptr} %p2, ptr %media_type_s12383
  store i32 %p3, ptr %lifetime_s12384
  ; [sparrow-s3.adb:221:17]
  ; RETURN from Presigned_Put
  ; apply Presigned (function)
  %t6 = getelementptr [3 x i8], ptr @.str99, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd105, 1
  %t9 = load {ptr, ptr}, ptr %key_s12382
  %t10 = load {ptr, ptr}, ptr %media_type_s12383
  %t11 = load i32, ptr %lifetime_s12384, !range !9
  %t12 = call {ptr, ptr} @sparrow__s3__presigned_s2267557227(ptr %where_s12381, {ptr, ptr} %fat, {ptr, ptr} %t9, {ptr, ptr} %t10, i32 %t11)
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
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %a.data.28, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr %a.bounds.27, 1
  ret {ptr, ptr} %fat.30
}


; Package body elaboration
define void @sparrow__s3___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__s3__bucket_at_s3569603139.elab  ; Bucket_At body elaborated
  store i1 true, ptr @sparrow__s3__bucket_from_environment_s2421533292.elab  ; Bucket_From_Environment body elaborated
  store i1 true, ptr @sparrow__s3__put_s3609012364.elab  ; Put body elaborated
  store i1 true, ptr @sparrow__s3__get_s2939395654.elab  ; Get body elaborated
  store i1 true, ptr @sparrow__s3__exists_s3001777103.elab  ; Exists body elaborated
  store i1 true, ptr @sparrow__s3__size_s3287354601.elab  ; Size body elaborated
  store i1 true, ptr @sparrow__s3__delete_s2228492806.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__s3__presigned_get_s4137265497.elab  ; Presigned_Get body elaborated
  store i1 true, ptr @sparrow__s3__presigned_put_s3976450619.elab  ; Presigned_Put body elaborated
  store i1 true, ptr @sparrow__s3.elab  ; S3 body elaborated
  ret void
}


; String constants
@sparrow__s3.elab = linkonce_odr global i1 false
@sparrow__s3__bucket_at_s3569603139.elab = linkonce_odr global i1 false
@sparrow__s3__bucket_from_environment_s2421533292.elab = linkonce_odr global i1 false
@sparrow__s3__put_s3609012364.elab = linkonce_odr global i1 false
@sparrow__s3__get_s2939395654.elab = linkonce_odr global i1 false
@sparrow__s3__exists_s3001777103.elab = linkonce_odr global i1 false
@sparrow__s3__size_s3287354601.elab = linkonce_odr global i1 false
@sparrow__s3__delete_s2228492806.elab = linkonce_odr global i1 false
@sparrow__s3__presigned_get_s4137265497.elab = linkonce_odr global i1 false
@sparrow__s3__presigned_put_s3976450619.elab = linkonce_odr global i1 false
@sparrow__s3__now_s3240360202.elab = linkonce_odr global i1 false
@sparrow__s3__ends_with_s3429916118.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"://", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [14 x i8] c".amazonaws.com", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c":443", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [3 x i8] c":80", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [45 x i8] c"an S3 endpoint is an http:// or https:// URL\00", align 2
@.str15 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [40 x i8] c"S3 needs an access key and a secret key\00", align 2
@.str18 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@variable_s12317.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [10 x i8] c"AWS_REGION", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [9 x i8] c"us-east-1", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [19 x i8] c"AWS_ENDPOINT_URL_S3", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [16 x i8] c"AWS_ENDPOINT_URL", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [11 x i8] c"https://s3.", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [14 x i8] c".amazonaws.com", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [17 x i8] c"AWS_ACCESS_KEY_ID", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [21 x i8] c"AWS_SECRET_ACCESS_KEY", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [17 x i8] c"AWS_SESSION_TOKEN", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__s3__path_of_s2939395654.elab = linkonce_odr global i1 false
@.str33 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__s3__error_of_s4030174306.elab = linkonce_odr global i1 false
@element_s12328.elab = linkonce_odr global i1 false
@.str34 = private unnamed_addr constant [4 x i8] c"Code", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [5 x i8] c"HTTP ", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [7 x i8] c"Message", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [1 x i8] c"<", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [1 x i8] c">", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [2 x i8] c"</", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [1 x i8] c">", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__s3__send_s3848941921.elab = linkonce_odr global i1 false
@.str44 = private unnamed_addr constant [5 x i8] c"host:", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [13 x i8] c"content-type:", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [21 x i8] c"x-amz-content-sha256:", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [11 x i8] c"x-amz-date:", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [21 x i8] c"x-amz-security-token:", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [22 x i8] c"x-amz-content-sha256: ", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [12 x i8] c"x-amz-date: ", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [22 x i8] c"x-amz-security-token: ", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [43 x i8] c"Authorization: AWS4-HMAC-SHA256 Credential=", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 43]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [16 x i8] c", SignedHeaders=", align 2
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [12 x i8] c", Signature=", align 2
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str64 = private unnamed_addr constant [24 x i8] c"application/octet-stream", align 2
@.bnd69 = private unnamed_addr constant [2 x i32] [i32 1, i32 24]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [3 x i8] c"PUT", align 2
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str66 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd71 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str67 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd72 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd73 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str69 = private unnamed_addr constant [4 x i8] c"HEAD", align 2
@.bnd74 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str70 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd75 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str71 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd76 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str72 = private unnamed_addr constant [4 x i8] c"HEAD", align 2
@.bnd77 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str73 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd78 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str74 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd79 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str75 = private unnamed_addr constant [14 x i8] c"Content-Length", align 2
@.bnd80 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str76 = private unnamed_addr constant [5 x i8] c"HEAD ", align 2
@.bnd81 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str77 = private unnamed_addr constant [19 x i8] c": no Content-Length", align 2
@.bnd82 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str78 = private unnamed_addr constant [6 x i8] c"DELETE", align 2
@.bnd83 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str79 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd84 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str80 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd85 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__s3__presigned_s2267557227.elab = linkonce_odr global i1 false
@.str81 = private unnamed_addr constant [5 x i8] c"host:", align 2
@.bnd86 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str82 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd87 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str83 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd88 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str84 = private unnamed_addr constant [13 x i8] c"content-type:", align 2
@.bnd89 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.bnd90 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str85 = private unnamed_addr constant [32 x i8] c"X-Amz-Algorithm=AWS4-HMAC-SHA256", align 2
@.bnd91 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str86 = private unnamed_addr constant [18 x i8] c"&X-Amz-Credential=", align 2
@.bnd92 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str87 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd93 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str88 = private unnamed_addr constant [12 x i8] c"&X-Amz-Date=", align 2
@.bnd94 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str89 = private unnamed_addr constant [15 x i8] c"&X-Amz-Expires=", align 2
@.bnd95 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str90 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd96 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str91 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd97 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str92 = private unnamed_addr constant [22 x i8] c"&X-Amz-Security-Token=", align 2
@.bnd98 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str93 = private unnamed_addr constant [21 x i8] c"&X-Amz-SignedHeaders=", align 2
@.bnd99 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str94 = private unnamed_addr constant [16 x i8] c"UNSIGNED-PAYLOAD", align 2
@.bnd100 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str95 = private unnamed_addr constant [1 x i8] c"?", align 2
@.bnd101 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str96 = private unnamed_addr constant [17 x i8] c"&X-Amz-Signature=", align 2
@.bnd102 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str97 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd103 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str98 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd104 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str99 = private unnamed_addr constant [3 x i8] c"PUT", align 2
@.bnd105 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1147, label %L1146, !prof !1  ; stack extent probe
L1146:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1147
L1147:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1149, label %L1148, !prof !1
L1148:
  br label %L1150
L1150:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1149:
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
define linkonce_odr void @sparrow__client__response.initialize(ptr %0) nounwind uwtable {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  ret void
}

define linkonce_odr void @sparrow__client__response.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1331
L1333:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1332
L1331:
  invoke void @sparrow__client__finalize_s2589919862(ptr %t1)
          to label %L1335 unwind label %L1334
L1335:
  br label %L1336
L1334:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1333
L1332:
  store i8 1, ptr @__finalize_failed
  br label %L1336
L1336:
  ret void
}

@sparrow__client__default_settings = external global [29 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__client__content_s4030174306(ptr nonnull readonly dereferenceable(1677))  ; SEPARATE-boundary callee
declare i32 @sparrow__client__status_s3065937977(ptr nonnull readonly dereferenceable(1677))  ; SEPARATE-boundary callee
declare void @sparrow__client__send_s2754562025({ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(1677), {ptr, ptr}, {ptr, ptr}, {ptr, ptr}, ptr nonnull readonly dereferenceable(29))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__client__header_s3097689088(ptr nonnull readonly dereferenceable(1677), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__client__finalize_s2589919862(ptr nonnull dereferenceable(1677))  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 3}
