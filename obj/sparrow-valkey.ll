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
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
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

; ---- Enumeration'IMAGE: the table row for POS ----
define linkonce_odr {ptr, ptr} @__ada_enum_image(ptr nocapture readonly %tab, i32 %n, i32 %pos) nounwind willreturn memory(argmem: read) {
entry:
  %under = icmp slt i32 %pos, 0
  %over = icmp sge i32 %pos, %n
  %outside = or i1 %under, %over
  br i1 %outside, label %none, label %hit
hit:
  %d_at = getelementptr inbounds {ptr, i32}, ptr %tab, i32 %pos, i32 0
  %d = load ptr, ptr %d_at
  %l_at = getelementptr inbounds {ptr, i32}, ptr %tab, i32 %pos, i32 1
  %l = load i32, ptr %l_at
  br label %done
none:
  br label %done
done:
  %data = phi ptr [ %d, %hit ], [ null, %none ]
  %len = phi i32 [ %l, %hit ], [ 0, %none ]
  %fat_bnd = call ptr @__ada_sec_stack_alloc(i64 8)
  %fat_lo_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 0
  store i32 1, ptr %fat_lo_gep
  %fat_hi_gep = getelementptr { i32, i32 }, ptr %fat_bnd, i32 0, i32 1
  store i32 %len, ptr %fat_hi_gep
  %fat1 = insertvalue {ptr, ptr} undef, ptr %data, 0
  %fat2 = insertvalue {ptr, ptr} %fat1, ptr %fat_bnd, 1
  ret {ptr, ptr} %fat2
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__valkey__connection_error = linkonce_odr constant [32 x i8] c"SPARROW.VALKEY.CONNECTION_ERROR\00"
@__exc.sparrow__valkey__command_error = linkonce_odr constant [29 x i8] c"SPARROW.VALKEY.COMMAND_ERROR\00"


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


; ============================================================
; FUNCTION Ready
  ; [sparrow-valkey.ads:62:4]
; ============================================================
define i8 @sparrow__valkey__ready_s3243197883(ptr nonnull readonly dereferenceable(538) %p0) inlinehint {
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
  %this_s12219 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:62:78]
  ; RETURN from Ready
  ; apply Is_Connected (function)
  %t6 = call i8 @sparrow__valkey__is_connected_s3243197883(ptr %this_s12219)
  %t7 = icmp ne i8 %t6, 0
  br label %Landthen_check5
Landthen_check5:
  br i1 %t7, label %Landthen_right3, label %Landthen_done4
Landthen_right3:
  ; apply Replies_Due (function)
  %t9 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %this_s12219)
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_merge6
Landthen_merge6:
  br label %Landthen_done4
Landthen_done4:
  %t14 = phi i1 [ false, %Landthen_check5 ], [ %t13, %Landthen_merge6 ]
  %t15 = zext i1 %t14 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t15
}


; ============================================================
; FUNCTION Is_Connected
  ; [sparrow-valkey.ads:164:4]
; ============================================================
define i8 @sparrow__valkey__is_connected_s3243197883(ptr nonnull readonly dereferenceable(538) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12308 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:164:73]
  ; RETURN from Is_Connected
  ; apply /= (function)
  %t6 = getelementptr i8, ptr %this_s12308, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Socket
  %t9 = icmp ne i64 %t7, -1
  %t10 = zext i1 %t9 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t10
}


; ============================================================
; FUNCTION Replies_Due
  ; [sparrow-valkey.ads:166:4]
; ============================================================
define i32 @sparrow__valkey__replies_due_s4181397617(ptr nonnull readonly dereferenceable(538) %p0) inlinehint {
entry:
  %this_s12309 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:166:74]
  ; RETURN from Replies_Due
  %t6 = getelementptr i8, ptr %this_s12309, i64 509  ; field
  %t7 = load i32, ptr %t6  ; .Sent
  ; [sparrow-valkey.ads:166:77]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t9 = getelementptr i8, ptr %this_s12309, i64 508  ; field
  %t10 = load i8, ptr %t9  ; .Building
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L12, label %L13  ; IF expression condition
L12:
  %t12 = add i32 0, 1
  br label %L14
L14:
  br label %L11
L13:
  %t13 = add i32 0, 0
  br label %L15
L15:
  br label %L11
L11:
  %t14 = phi i32 [ %t12, %L14 ], [ %t13, %L15 ]
  %t16 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L16, label %L17, !prof !0
L16:
  br label %L18
L18:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L17:
  ret i32 %t17
}


; ============================================================
; FUNCTION Kind
  ; [sparrow-valkey.ads:168:4]
; ============================================================
define i8 @sparrow__valkey__kind_s3476721760(ptr nonnull readonly dereferenceable(22) %p0) inlinehint nounwind uwtable {
entry:
  %answer_s12310 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:168:63]
  ; RETURN from Kind
  %t6 = getelementptr i8, ptr %answer_s12310, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Kind
  ; bound check omitted: the operands confine the value to Reply_Kind
  ret i8 %t7
}


; ============================================================
; FUNCTION Number
  ; [sparrow-valkey.ads:169:4]
; ============================================================
define i64 @sparrow__valkey__number_s3390785695(ptr nonnull readonly dereferenceable(22) %p0) inlinehint nounwind uwtable {
entry:
  %answer_s12311 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:169:64]
  ; RETURN from Number
  %t6 = getelementptr i8, ptr %answer_s12311, i64 1  ; field
  %t7 = getelementptr i8, ptr %t6, i64 9  ; field
  %t8 = load i64, ptr %t7  ; .Number
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t8
}


; ============================================================
; FUNCTION Count
  ; [sparrow-valkey.ads:170:4]
; ============================================================
define i32 @sparrow__valkey__count_s2509566663(ptr nonnull readonly dereferenceable(22) %p0) inlinehint {
entry:
  %answer_s12312 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.ads:170:63]
  ; RETURN from Count
  ; apply NATURAL (type conversion)
  %t6 = getelementptr i8, ptr %answer_s12312, i64 1  ; field
  %t7 = getelementptr i8, ptr %t6, i64 9  ; field
  %t8 = load i64, ptr %t7  ; .Number
  %t11 = sext i32 0 to i64
  %t12 = sext i32 2147483647 to i64
  %t13 = icmp sge i64 %t8, %t11
  %t14 = icmp sle i64 %t8, %t12
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L26, label %L25, !prof !1
L25:
  br label %L27
L27:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L26:
  %t17 = trunc i64 %t8 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t17
}

  ; [sparrow-valkey.adb:14:4]
  ; CONST Read_Chunk : i32

; ============================================================
; FUNCTION Server_At
  ; [sparrow-valkey.adb:20:4]
; ============================================================
define ptr @sparrow__valkey__server_at_s2588335536({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %trust_file_s12432 = alloca {ptr, ptr}
  %timeout_s12433 = alloca i32
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t9 = alloca i32  ; finalization cursor
  %t11 = alloca ptr
  %result_s12434 = alloca [109 x i8], align 8  ; record type
  %t17 = alloca ptr  ; anonymous object
  store ptr null, ptr %t17
  %first_s12448 = alloca i32
  %last_s12449 = alloca i32
  %index_s12450 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12451 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.329 = alloca { ptr, i64, i64 }
  %credentials__renamed_addr_s12452 = alloca ptr  ; renamed address slot
  %a.bounds.slot.357 = alloca [2 x i32]  ; bounds for 1 dims
  %t362 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %colon_s12454 = alloca i32
  %position_s12455 = alloca i32  ; loop parameter
  %t396 = alloca i32  ; finalization cursor
  %t398 = alloca ptr
  %t405 = alloca i32  ; finalization cursor
  %t407 = alloca ptr
  %t415 = alloca ptr  ; anonymous object
  store ptr null, ptr %t415
  %t418 = alloca ptr
  %t430 = alloca ptr
  %t444 = alloca ptr
  %t455 = alloca i32  ; finalization cursor
  %t457 = alloca ptr
  %a.bounds.slot.493 = alloca [2 x i32]  ; bounds for 1 dims
  %t500 = alloca ptr  ; anonymous object
  store ptr null, ptr %t500
  %t503 = alloca ptr
  %t515 = alloca ptr
  %t529 = alloca ptr
  %t540 = alloca i32  ; finalization cursor
  %t542 = alloca ptr
  %a.bounds.slot.583 = alloca [2 x i32]  ; bounds for 1 dims
  %t590 = alloca ptr  ; anonymous object
  store ptr null, ptr %t590
  %t593 = alloca ptr
  %t605 = alloca ptr
  %t619 = alloca ptr
  %ss.mark.652 = alloca { ptr, i64, i64 }
  %host_port__renamed_addr_s12456 = alloca ptr  ; renamed address slot
  %a.bounds.slot.677 = alloca [2 x i32]  ; bounds for 1 dims
  %t682 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %port_from_s12458 = alloca i32
  %t684 = alloca i32  ; finalization cursor
  %t686 = alloca ptr
  %t745 = alloca i32  ; finalization cursor
  %t747 = alloca ptr
  %index_s12459 = alloca i32  ; loop parameter
  %ss.mark.759 = alloca { ptr, i64, i64 }
  %t761 = alloca i32  ; finalization cursor
  %t763 = alloca ptr
  %t783 = alloca i32  ; finalization cursor
  %t785 = alloca ptr
  %a.bounds.slot.829 = alloca [2 x i32]  ; bounds for 1 dims
  %t835 = alloca ptr  ; anonymous object
  store ptr null, ptr %t835
  %t838 = alloca ptr
  %t850 = alloca ptr
  %t864 = alloca ptr
  %index_s12460 = alloca i32  ; loop parameter
  %t991 = alloca i32  ; finalization cursor
  %t993 = alloca ptr
  %a.bounds.slot.1041 = alloca [2 x i32]  ; bounds for 1 dims
  %t1047 = alloca ptr  ; anonymous object
  store ptr null, ptr %t1047
  %t1050 = alloca ptr
  %t1062 = alloca ptr
  %t1076 = alloca ptr
  %a.bounds.slot.1132 = alloca [2 x i32]  ; bounds for 1 dims
  %t1185 = alloca ptr
  %t1197 = alloca ptr
  %t1207 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L29, label %L28, !prof !1  ; stack extent probe
L28:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L29
L29:
  ; Frame for nested function access
  %url_s12431 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %url_s12431
  store {ptr, ptr} %p1, ptr %trust_file_s12432
  store i32 %p2, ptr %timeout_s12433
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L30
L32:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L31
L30:
  store i32 0, ptr %t9
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L34
L36:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L35
L34:
  ; [sparrow-valkey.adb:21:7]
  ; VAR Result : ptr
  %t14 = getelementptr i8, ptr %result_s12434, i64 81  ; field
  ; apply To_Str_Unbound (function)
  %t15 = load {ptr, ptr}, ptr %trust_file_s12432
  %t16 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t15)
          to label %L38 unwind label %L37
L38:
  store ptr %t16, ptr %t17
  store i32 1, ptr %t9
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr %t16, i64 24, i1 false)
  store ptr null, ptr %t17
  store i32 0, ptr %t9
  %t18 = getelementptr i8, ptr %result_s12434, i64 105  ; field
  %t19 = load i32, ptr %timeout_s12433, !range !7
  store i32 %t19, ptr %t18
  %t20 = getelementptr i8, ptr %result_s12434, i64 0  ; Host
  %t21 = inttoptr i64 0 to ptr
  %t22 = getelementptr i8, ptr %t20, i64 4  ; Data default
  %t24 = icmp eq ptr %t21, null
  br i1 %t24, label %L40, label %L39
L39:
  %t25 = load {ptr, ptr}, ptr %t21
  br label %L41
L40:
  br label %L41
L41:
  %t23 = phi {ptr, ptr} [ %t25, %L39 ], [ zeroinitializer, %L40 ]
  store {ptr, ptr} %t23, ptr %t22
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L43, label %L42, !prof !1
L42:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  %t33 = inttoptr i64 %t32 to ptr
  store ptr %t33, ptr @__current_exception  ; bound check
  %t34 = load ptr, ptr @__pending_detail
  store ptr %t34, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L36
L43:
  %t35 = getelementptr i8, ptr %t20, i64 20  ; Last default
  store i32 %t26, ptr %t35
  %t36 = getelementptr i8, ptr %result_s12434, i64 24  ; field
  %t37 = add i32 0, 6379
  %t40 = icmp sge i32 %t37, 0
  %t41 = icmp sle i32 %t37, 65535
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L45, label %L44, !prof !1
L44:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  %t44 = inttoptr i64 %t43 to ptr
  store ptr %t44, ptr @__current_exception  ; bound check
  %t45 = load ptr, ptr @__pending_detail
  store ptr %t45, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L36
L45:
  store i32 %t37, ptr %t36
  %t46 = getelementptr i8, ptr %result_s12434, i64 28  ; User
  %t47 = inttoptr i64 0 to ptr
  %t48 = getelementptr i8, ptr %t46, i64 4  ; Data default
  %t50 = icmp eq ptr %t47, null
  br i1 %t50, label %L47, label %L46
L46:
  %t51 = load {ptr, ptr}, ptr %t47
  br label %L48
L47:
  br label %L48
L48:
  %t49 = phi {ptr, ptr} [ %t51, %L46 ], [ zeroinitializer, %L47 ]
  store {ptr, ptr} %t49, ptr %t48
  %t52 = add i32 0, 0
  %t55 = icmp sge i32 %t52, 0
  %t56 = icmp sle i32 %t52, 2147483647
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L50, label %L49, !prof !1
L49:
  %t58 = ptrtoint ptr @__exc.constraint_error to i64
  %t59 = inttoptr i64 %t58 to ptr
  store ptr %t59, ptr @__current_exception  ; bound check
  %t60 = load ptr, ptr @__pending_detail
  store ptr %t60, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L36
L50:
  %t61 = getelementptr i8, ptr %t46, i64 20  ; Last default
  store i32 %t52, ptr %t61
  %t62 = getelementptr i8, ptr %result_s12434, i64 52  ; Password
  %t63 = inttoptr i64 0 to ptr
  %t64 = getelementptr i8, ptr %t62, i64 4  ; Data default
  %t66 = icmp eq ptr %t63, null
  br i1 %t66, label %L52, label %L51
L51:
  %t67 = load {ptr, ptr}, ptr %t63
  br label %L53
L52:
  br label %L53
L53:
  %t65 = phi {ptr, ptr} [ %t67, %L51 ], [ zeroinitializer, %L52 ]
  store {ptr, ptr} %t65, ptr %t64
  %t68 = add i32 0, 0
  %t71 = icmp sge i32 %t68, 0
  %t72 = icmp sle i32 %t68, 2147483647
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L55, label %L54, !prof !1
L54:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  %t75 = inttoptr i64 %t74 to ptr
  store ptr %t75, ptr @__current_exception  ; bound check
  %t76 = load ptr, ptr @__pending_detail
  store ptr %t76, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L36
L55:
  %t77 = getelementptr i8, ptr %t62, i64 20  ; Last default
  store i32 %t68, ptr %t77
  %t78 = getelementptr i8, ptr %result_s12434, i64 76  ; field
  %t79 = add i32 0, 0
  %t82 = icmp sge i32 %t79, 0
  %t83 = icmp sle i32 %t79, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L57, label %L56, !prof !1
L56:
  %t85 = ptrtoint ptr @__exc.constraint_error to i64
  %t86 = inttoptr i64 %t85 to ptr
  store ptr %t86, ptr @__current_exception  ; bound check
  %t87 = load ptr, ptr @__pending_detail
  store ptr %t87, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L36
L57:
  store i32 %t79, ptr %t78
  %t88 = getelementptr i8, ptr %result_s12434, i64 80  ; field
  store i8 0, ptr %t88
  store i32 1, ptr %t5
  br label %L58
L37:
  %t90 = landingpad { ptr, i32 }
          cleanup
  br label %L36
L35:
  br label %L32  ; reraise into the enclosing frame
L58:
  store i1 true, ptr @starts_s12435.elab  ; Starts body elaborated
  store i1 true, ptr @decoded_s12437.elab  ; Decoded body elaborated
  store i1 true, ptr @whole_s12442.elab  ; Whole body elaborated
  ; [sparrow-valkey.adb:56:7]
  ; VAR First : i32
  ; [sparrow-valkey.adb:57:7]
  ; VAR Last : i32
  %t92 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds = extractvalue {ptr, ptr} %t92, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  store i32 %a1.last, ptr %last_s12449
  ; [sparrow-valkey.adb:59:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Starts (function)
  %t96 = getelementptr [9 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t99 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat)
          to label %L60 unwind label %L33
L60:
  %t100 = icmp ne i8 %t99, 0
  br label %Lorelse_check63
Lorelse_check63:
  br i1 %t100, label %Lorelse_done62, label %Lorelse_right61
Lorelse_right61:
  ; apply Starts (function)
  %t101 = getelementptr [8 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %t101, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr @.bnd2, 1
  %t104 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat.103)
          to label %L64 unwind label %L33
L64:
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_merge65
Lorelse_merge65:
  br label %Lorelse_done62
Lorelse_done62:
  %t106 = phi i1 [ true, %Lorelse_check63 ], [ %t105, %Lorelse_merge65 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L66, label %L67  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L66:
  ; [sparrow-valkey.adb:60:10]
  ; ASSIGN First :=
  %t110 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  ; [sparrow-valkey.adb:60:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Starts (function)
  %t114 = getelementptr [9 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd3, 1
  %t117 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat.116)
          to label %L69 unwind label %L33
L69:
  %t118 = icmp ne i8 %t117, 0
  br i1 %t118, label %L70, label %L71  ; IF expression condition
L70:
  %t119 = add i32 0, 9
  br label %L72
L72:
  br label %L68
L71:
  %t120 = add i32 0, 8
  br label %L73
L73:
  br label %L68
L68:
  %t121 = phi i32 [ %t119, %L72 ], [ %t120, %L73 ]
  %t123 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first, i32 %t121)
  %t124 = extractvalue {i32, i1} %t123, 0
  %t125 = extractvalue {i32, i1} %t123, 1
  br i1 %t125, label %L74, label %L75, !prof !0
L74:
  %t126 = ptrtoint ptr @__exc.constraint_error to i64
  %t127 = inttoptr i64 %t126 to ptr
  store ptr %t127, ptr @__current_exception  ; arithmetic overflow
  %t128 = load ptr, ptr @__pending_detail
  store ptr %t128, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L75:
  %t132 = icmp sge i32 %t124, 1
  %t133 = icmp sle i32 %t124, 2147483647
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L77, label %L76, !prof !1
L76:
  %t135 = ptrtoint ptr @__exc.constraint_error to i64
  %t136 = inttoptr i64 %t135 to ptr
  store ptr %t136, ptr @__current_exception  ; bound check
  %t137 = load ptr, ptr @__pending_detail
  store ptr %t137, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L77:
  store i32 %t124, ptr %first_s12448  ; assignment
  br label %L59

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:61:7]
L67:
  ; apply Starts (function)
  %t138 = getelementptr [10 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr @.bnd4, 1
  %t141 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat.140)
          to label %L78 unwind label %L33
L78:
  %t142 = icmp ne i8 %t141, 0
  br label %Lorelse_check81
Lorelse_check81:
  br i1 %t142, label %Lorelse_done80, label %Lorelse_right79
Lorelse_right79:
  ; apply Starts (function)
  %t143 = getelementptr [9 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.144 = insertvalue {ptr, ptr} undef, ptr %t143, 0
  %fat.145 = insertvalue {ptr, ptr} %fat.data.144, ptr @.bnd5, 1
  %t146 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat.145)
          to label %L82 unwind label %L33
L82:
  %t147 = icmp ne i8 %t146, 0
  br label %Lorelse_merge83
Lorelse_merge83:
  br label %Lorelse_done80
Lorelse_done80:
  %t148 = phi i1 [ true, %Lorelse_check81 ], [ %t147, %Lorelse_merge83 ]
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L84, label %L85  ; ELSIF cond
L84:
  ; [sparrow-valkey.adb:62:10]
  ; ASSIGN First :=
  %t152 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.first.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 0
  %a1.first.155 = load i32, ptr %a1.first.addr.154
  ; [sparrow-valkey.adb:62:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Starts (function)
  %t156 = getelementptr [10 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.157 = insertvalue {ptr, ptr} undef, ptr %t156, 0
  %fat.158 = insertvalue {ptr, ptr} %fat.data.157, ptr @.bnd6, 1
  %t159 = invoke i8 @starts_s12435(ptr %__frame_base, {ptr, ptr} %fat.158)
          to label %L87 unwind label %L33
L87:
  %t160 = icmp ne i8 %t159, 0
  br i1 %t160, label %L88, label %L89  ; IF expression condition
L88:
  %t161 = add i32 0, 10
  br label %L90
L90:
  br label %L86
L89:
  %t162 = add i32 0, 9
  br label %L91
L91:
  br label %L86
L86:
  %t163 = phi i32 [ %t161, %L90 ], [ %t162, %L91 ]
  %t165 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.155, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L92, label %L93, !prof !0
L92:
  %t168 = ptrtoint ptr @__exc.constraint_error to i64
  %t169 = inttoptr i64 %t168 to ptr
  store ptr %t169, ptr @__current_exception  ; arithmetic overflow
  %t170 = load ptr, ptr @__pending_detail
  store ptr %t170, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L93:
  %t174 = icmp sge i32 %t166, 1
  %t175 = icmp sle i32 %t166, 2147483647
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L95, label %L94, !prof !1
L94:
  %t177 = ptrtoint ptr @__exc.constraint_error to i64
  %t178 = inttoptr i64 %t177 to ptr
  store ptr %t178, ptr @__current_exception  ; bound check
  %t179 = load ptr, ptr @__pending_detail
  store ptr %t179, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L95:
  store i32 %t166, ptr %first_s12448  ; assignment
  ; [sparrow-valkey.adb:63:10]
  ; ASSIGN .Use_Tls :=
  %t181 = getelementptr i8, ptr %result_s12434, i64 80  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t181  ; assignment
  br label %L59
L85:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:65:10]
  ; RAISE constraint_error
  %t183 = getelementptr [49 x i8], ptr @.str7, i64 0, i64 0
  store ptr %t183, ptr @__pending_detail  ; the next raise's message
  %t184 = ptrtoint ptr @__exc.constraint_error to i64
  %t185 = inttoptr i64 %t184 to ptr
  store ptr %t185, ptr @__current_exception  ; raise statement
  %t186 = load ptr, ptr @__pending_detail
  store ptr %t186, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
  ; -- END IF
L59:
  ; [sparrow-valkey.adb:68:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t187 = load i32, ptr %first_s12448
  %t189 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds.190 = extractvalue {ptr, ptr} %t189, 1
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t187, %a1.last.192
  br i1 %Index.range.null, label %L99, label %L96, !prof !5  ; -> loop.exit / loop.init
L96:
  store i32 %t187, ptr %index_s12450
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L97
L97:
  %t195 = load i32, ptr %index_s12450
  ; [sparrow-valkey.adb:69:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t196 = load {ptr, ptr}, ptr %url_s12431
  %a.data = extractvalue {ptr, ptr} %t196, 0
  %a.bounds.198 = extractvalue {ptr, ptr} %t196, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = load i32, ptr %index_s12450, !range !7
  %a.last = sext i32 %t203 to i64
  %t205 = sext i32 %a1.first.200 to i64
  %t206 = sext i32 %a1.last.202 to i64
  %index.offset = sub i64 %a.last, %t205  ; index - first
  %t208 = sub i64 %t206, %t205
  %t209 = add i64 %t208, 1
  %t210 = icmp slt i64 %t209, 1
  %index.room = select i1 %t210, i64 0, i64 %t209  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L101, label %L102, !prof !0
L101:
  %t213 = ptrtoint ptr @__exc.constraint_error to i64
  %t214 = inttoptr i64 %t213 to ptr
  store ptr %t214, ptr @__current_exception  ; index check failed
  %t215 = load ptr, ptr @__pending_detail
  store ptr %t215, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L102:
  %t216 = sext i32 %t203 to i64
  %t217 = sext i32 %a1.first.200 to i64
  %elt.offset = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t221 = add i8 0, 47
  %t222 = icmp eq i8 %a.elt, %t221
  %t223 = zext i1 %t222 to i8
  %t224 = icmp ne i8 %t223, 0
  br i1 %t224, label %L103, label %L104  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L103:
  ; [sparrow-valkey.adb:70:13]
  ; IF statement
  ; -- evaluate condition
  %t225 = load i32, ptr %index_s12450, !range !7
  %t227 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds.228 = extractvalue {ptr, ptr} %t227, 1
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.228, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = icmp slt i32 %t225, %a1.last.230
  %t232 = zext i1 %t231 to i8
  %t233 = icmp ne i8 %t232, 0
  br i1 %t233, label %L106, label %L107  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L106:
  ; [sparrow-valkey.adb:71:16]
  ; ASSIGN .Database :=
  %t235 = getelementptr i8, ptr %result_s12434, i64 76  ; field
  ; apply Whole (function)
  ; apply Url (symbol)
  %t236 = load {ptr, ptr}, ptr %url_s12431
  %a.data.237 = extractvalue {ptr, ptr} %t236, 0
  %a.bounds.238 = extractvalue {ptr, ptr} %t236, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %t243 = load i32, ptr %index_s12450, !range !7
  %t244 = add i32 0, 1
  %t246 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t243, i32 %t244)
  %t247 = extractvalue {i32, i1} %t246, 0
  %t248 = extractvalue {i32, i1} %t246, 1
  br i1 %t248, label %L108, label %L109, !prof !0
L108:
  %t249 = ptrtoint ptr @__exc.constraint_error to i64
  %t250 = inttoptr i64 %t249 to ptr
  store ptr %t250, ptr @__current_exception  ; arithmetic overflow
  %t251 = load ptr, ptr @__pending_detail
  store ptr %t251, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L109:
  %t253 = load {ptr, ptr}, ptr %url_s12431
  %a.bounds.254 = extractvalue {ptr, ptr} %t253, 1
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.254, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %t257 = icmp slt i32 %t247, %a1.first.240
  %t258 = icmp sgt i32 %t247, %a1.last.242
  %t259 = or i1 %t257, %t258
  %t260 = icmp slt i32 %a1.last.256, %a1.first.240
  %t261 = or i1 %t259, %t260
  %t262 = icmp sgt i32 %a1.last.256, %a1.last.242
  %t263 = or i1 %t261, %t262
  %t264 = icmp sle i32 %t247, %a1.last.256
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L110, label %L111, !prof !0
L110:
  %t266 = ptrtoint ptr @__exc.constraint_error to i64
  %t267 = inttoptr i64 %t266 to ptr
  store ptr %t267, ptr @__current_exception  ; slice bound outside array
  %t268 = load ptr, ptr @__pending_detail
  store ptr %t268, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L111:
  %t269 = sub i32 %t247, %a1.first.240
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.237, i32 %t269  ; &A (slice'FIRST)
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t247, ptr %a1.first.addr.272
  %a1.last.addr.273 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.256, ptr %a1.last.addr.273
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr %a.bounds.slot, 1
  %t276 = add i32 0, 65535
  %t279 = icmp sge i32 %t276, 0
  %t280 = icmp sle i32 %t276, 2147483647
  %t281 = and i1 %t279, %t280
  br i1 %t281, label %L113, label %L112, !prof !1
L112:
  %t282 = ptrtoint ptr @__exc.constraint_error to i64
  %t283 = inttoptr i64 %t282 to ptr
  store ptr %t283, ptr @__current_exception  ; bound check
  %t284 = load ptr, ptr @__pending_detail
  store ptr %t284, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L113:
  %t285 = invoke i32 @whole_s12442(ptr %__frame_base, {ptr, ptr} %fat.275, i32 %t276)
          to label %L114 unwind label %L33
L114:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t285, ptr %t235  ; assignment
  br label %L105
L107:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-valkey.adb:73:13]
  ; ASSIGN Last :=
  %t286 = load i32, ptr %index_s12450, !range !7
  %t287 = add i32 0, 1
  %t289 = sub nsw i32 %t286, %t287  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t289, ptr %last_s12449  ; assignment
  ; [sparrow-valkey.adb:74:13]
  ; EXIT (innermost loop)
  br label %L99  ; unconditional exit
L104:
  br label %L100
  ; -- END IF
L100:
  br label %L98
L98:
  %Index.at.last = icmp eq i32 %t195, %a1.last.192
  br i1 %Index.at.last, label %L99, label %L115  ; -> loop.exit / loop.inc
L115:
  %t292 = add nsw i32 %t195, 1
  store i32 %t292, ptr %index_s12450
  br label %L97
L99:
  ; [sparrow-valkey.adb:78:7]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t293 = load i32, ptr %first_s12448
  %t294 = load i32, ptr %last_s12449, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.295 = icmp sgt i32 %t293, %t294
  br i1 %Index.range.null.295, label %L119, label %L116, !prof !5  ; -> loop.exit / loop.init
L116:
  store i32 %t294, ptr %index_s12451
  %iteration.mark.296 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L117
L117:
  %t297 = load i32, ptr %index_s12451
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:79:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t300 = load {ptr, ptr}, ptr %url_s12431
  %a.data.301 = extractvalue {ptr, ptr} %t300, 0
  %a.bounds.302 = extractvalue {ptr, ptr} %t300, 1
  %a1.first.addr.303 = getelementptr inbounds i32, ptr %a.bounds.302, i32 0
  %a1.first.304 = load i32, ptr %a1.first.addr.303
  %a1.last.addr.305 = getelementptr inbounds i32, ptr %a.bounds.302, i32 1
  %a1.last.306 = load i32, ptr %a1.last.addr.305
  %t307 = load i32, ptr %index_s12451, !range !7
  %a.last.308 = sext i32 %t307 to i64
  %t309 = sext i32 %a1.first.304 to i64
  %t310 = sext i32 %a1.last.306 to i64
  %index.offset.311 = sub i64 %a.last.308, %t309  ; index - first
  %t312 = sub i64 %t310, %t309
  %t313 = add i64 %t312, 1
  %t314 = icmp slt i64 %t313, 1
  %index.room.315 = select i1 %t314, i64 0, i64 %t313  ; the elements
  %index.outside.316 = icmp uge i64 %index.offset.311, %index.room.315
  br i1 %index.outside.316, label %L121, label %L122, !prof !0
L121:
  %t317 = ptrtoint ptr @__exc.constraint_error to i64
  %t318 = inttoptr i64 %t317 to ptr
  store ptr %t318, ptr @__current_exception  ; index check failed
  %t319 = load ptr, ptr @__pending_detail
  store ptr %t319, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L122:
  %t320 = sext i32 %t307 to i64
  %t321 = sext i32 %a1.first.304 to i64
  %elt.offset.322 = sub nsw i64 %t320, %t321  ; index - A'FIRST
  %a.elt.addr.323 = getelementptr inbounds i8, ptr %a.data.301, i64 %elt.offset.322  ; &A (I)
  %a.elt.324 = load i8, ptr %a.elt.addr.323  ; A (I)
  %t325 = add i8 0, 64
  %t326 = icmp eq i8 %a.elt.324, %t325
  %t327 = zext i1 %t326 to i8
  %t328 = icmp ne i8 %t327, 0
  br i1 %t328, label %L123, label %L124  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L123:
  ; [sparrow-valkey.adb:80:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.330 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.330, ptr %ss.mark.329
  ; apply Url (symbol)
  %t331 = load {ptr, ptr}, ptr %url_s12431
  %a.data.332 = extractvalue {ptr, ptr} %t331, 0
  %a.bounds.333 = extractvalue {ptr, ptr} %t331, 1
  %a1.first.addr.334 = getelementptr inbounds i32, ptr %a.bounds.333, i32 0
  %a1.first.335 = load i32, ptr %a1.first.addr.334
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.333, i32 1
  %a1.last.337 = load i32, ptr %a1.last.addr.336
  %t338 = load i32, ptr %first_s12448
  %t339 = load i32, ptr %index_s12451, !range !7
  %t340 = add i32 0, 1
  %t342 = sub nsw i32 %t339, %t340  ; wrapping here is erroneous or impossible
  %t343 = icmp slt i32 %t338, %a1.first.335
  %t344 = icmp sgt i32 %t338, %a1.last.337
  %t345 = or i1 %t343, %t344
  %t346 = icmp slt i32 %t342, %a1.first.335
  %t347 = or i1 %t345, %t346
  %t348 = icmp sgt i32 %t342, %a1.last.337
  %t349 = or i1 %t347, %t348
  %t350 = icmp sle i32 %t338, %t342
  %t351 = and i1 %t349, %t350
  br i1 %t351, label %L125, label %L126, !prof !0
L125:
  %t352 = ptrtoint ptr @__exc.constraint_error to i64
  %t353 = inttoptr i64 %t352 to ptr
  store ptr %t353, ptr @__current_exception  ; slice bound outside array
  %t354 = load ptr, ptr @__pending_detail
  store ptr %t354, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L126:
  %t355 = sub i32 %t338, %a1.first.335
  %slice.data.356 = getelementptr inbounds [1 x i8], ptr %a.data.332, i32 %t355  ; &A (slice'FIRST)
  %a1.first.addr.358 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 0
  store i32 %t338, ptr %a1.first.addr.358
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 1
  store i32 %t342, ptr %a1.last.addr.359
  %fat.data.360 = insertvalue {ptr, ptr} undef, ptr %slice.data.356, 0
  %fat.361 = insertvalue {ptr, ptr} %fat.data.360, ptr %a.bounds.slot.357, 1
  store {ptr, ptr} %fat.361, ptr %t362
  store ptr %t362, ptr %credentials__renamed_addr_s12452
  ; [sparrow-valkey.adb:82:16]
  ; VAR Colon : i32
  %t363 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t363, ptr %colon_s12454
  ; [sparrow-valkey.adb:84:16]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t364 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.365 = load {ptr, ptr}, ptr %t364
  %a.bounds.366 = extractvalue {ptr, ptr} %fat.365, 1
  %a1.first.addr.367 = getelementptr inbounds i32, ptr %a.bounds.366, i32 0
  %a1.first.368 = load i32, ptr %a1.first.addr.367
  %a1.last.addr.369 = getelementptr inbounds i32, ptr %a.bounds.366, i32 1
  %a1.last.370 = load i32, ptr %a1.last.addr.369
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.368, %a1.last.370
  br i1 %Position.range.null, label %L130, label %L127, !prof !5  ; -> loop.exit / loop.init
L127:
  store i32 %a1.first.368, ptr %position_s12455
  %iteration.mark.372 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L128
L128:
  %t373 = load i32, ptr %position_s12455
  ; [sparrow-valkey.adb:85:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Credentials (symbol)
  %t374 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.375 = load {ptr, ptr}, ptr %t374
  %a.data.376 = extractvalue {ptr, ptr} %fat.375, 0
  %a.bounds.377 = extractvalue {ptr, ptr} %fat.375, 1
  %a1.first.addr.378 = getelementptr inbounds i32, ptr %a.bounds.377, i32 0
  %a1.first.379 = load i32, ptr %a1.first.addr.378
  %a1.last.addr.380 = getelementptr inbounds i32, ptr %a.bounds.377, i32 1
  %a1.last.381 = load i32, ptr %a1.last.addr.380
  %t382 = load i32, ptr %position_s12455, !range !7
  %t383 = sext i32 %t382 to i64
  %t384 = sext i32 %a1.first.379 to i64
  %elt.offset.385 = sub nsw i64 %t383, %t384  ; index - A'FIRST
  %a.elt.addr.386 = getelementptr inbounds i8, ptr %a.data.376, i64 %elt.offset.385  ; &A (I)
  %a.elt.387 = load i8, ptr %a.elt.addr.386  ; A (I)
  %t388 = add i8 0, 58
  %t389 = icmp eq i8 %a.elt.387, %t388
  %t390 = zext i1 %t389 to i8
  %t391 = icmp ne i8 %t390, 0
  br i1 %t391, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-valkey.adb:86:22]
  ; ASSIGN Colon :=
  %t392 = load i32, ptr %position_s12455, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t392, ptr %colon_s12454  ; assignment
  ; [sparrow-valkey.adb:87:22]
  ; EXIT (innermost loop)
  br label %L130  ; unconditional exit
L133:
  br label %L131
  ; -- END IF
L131:
  br label %L129
L129:
  %Position.at.last = icmp eq i32 %t373, %a1.last.370
  br i1 %Position.at.last, label %L130, label %L134  ; -> loop.exit / loop.inc
L134:
  %t395 = add nsw i32 %t373, 1
  store i32 %t395, ptr %position_s12455
  br label %L128
L130:
  store i32 0, ptr %t396
  %t397 = call ptr @__ada_master_current()
  store ptr %t397, ptr %t398
  br label %L135
L137:
  %t399 = load ptr, ptr %t398
  call void @__ada_master_unwind(ptr %t399)
  br label %L136
L135:
  ; [sparrow-valkey.adb:90:16]
  ; IF statement
  ; -- evaluate condition
  %t400 = load i32, ptr %colon_s12454, !range !8
  %t401 = add i32 0, 0
  %t402 = icmp eq i32 %t400, %t401
  %t403 = zext i1 %t402 to i8
  %t404 = icmp ne i8 %t403, 0
  br i1 %t404, label %L140, label %L141  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L140:
  store i32 0, ptr %t405
  %t406 = call ptr @__ada_master_current()
  store ptr %t406, ptr %t407
  br label %L142
L144:
  %t408 = load ptr, ptr %t407
  call void @__ada_master_unwind(ptr %t408)
  br label %L143
L142:
  ; [sparrow-valkey.adb:91:19]
  ; ASSIGN .User :=
  %t410 = getelementptr i8, ptr %result_s12434, i64 28  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  %t411 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.412 = load {ptr, ptr}, ptr %t411
  %t413 = invoke {ptr, ptr} @decoded_s12437(ptr %__frame_base, {ptr, ptr} %fat.412)
          to label %L146 unwind label %L145
L146:
  %t414 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t413)
          to label %L147 unwind label %L145
L147:
  store ptr %t414, ptr %t415
  store i32 1, ptr %t405
  %t417 = call ptr @__ada_master_current()
  store ptr %t417, ptr %t418
  br label %L148
L150:
  %t419 = load ptr, ptr %t418
  call void @__ada_master_unwind(ptr %t419)
  br label %L149
L148:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t410)
          to label %L152 unwind label %L151
L152:
  call void @llvm.memcpy.p0.p0.i64(ptr %t410, ptr %t414, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t410)
          to label %L153 unwind label %L151
L153:
  br label %L154
L151:
  %t420 = landingpad { ptr, i32 }
          cleanup
  br label %L150
L149:
  store i8 1, ptr @__finalize_failed
  br label %L154
L154:
  %t421 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t422 = icmp ne i8 %t421, 0
  br i1 %t422, label %L155, label %L156, !prof !0
L155:
  %t423 = ptrtoint ptr @__exc.program_error to i64
  %t424 = inttoptr i64 %t423 to ptr
  store ptr %t424, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t425 = load ptr, ptr @__pending_detail
  store ptr %t425, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L144
L156:
  br label %L157
L145:
  %t426 = landingpad { ptr, i32 }
          cleanup
  br label %L144
L143:
  %t427 = call i64 @__ada_current_exception()
  %t428 = load ptr, ptr @__reported_detail
  %t429 = call ptr @__ada_master_current()
  store ptr %t429, ptr %t430
  br label %L158
L160:
  %t431 = load ptr, ptr %t430
  call void @__ada_master_unwind(ptr %t431)
  br label %L159
L158:
  br label %L162
L162:
  %t432 = load i32, ptr %t405
  switch i32 %t432, label %L163 [ i32 1, label %L164 ]
L164:
  store i32 0, ptr %t405
  %t433 = load ptr, ptr %t415
  %t434 = icmp ne ptr %t433, null
  br i1 %t434, label %L165, label %L162
L165:
  store ptr null, ptr %t415
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t433)
          to label %L166 unwind label %L161
L166:
  br label %L162
L161:
  %t435 = landingpad { ptr, i32 }
          cleanup
  br label %L160
L159:
  store i8 1, ptr @__finalize_failed
  br label %L162
L163:
  %t436 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t437 = icmp ne i8 %t436, 0
  br i1 %t437, label %L167, label %L168, !prof !0
L167:
  %t438 = ptrtoint ptr @__exc.program_error to i64
  %t439 = inttoptr i64 %t438 to ptr
  store ptr %t439, ptr @__current_exception  ; a Finalize propagated an exception
  %t440 = load ptr, ptr @__pending_detail
  store ptr %t440, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L168:
  store ptr %t428, ptr @__pending_detail  ; its message goes on too
  %t441 = inttoptr i64 %t427 to ptr
  store ptr %t441, ptr @__current_exception  ; propagates after finalization
  %t442 = load ptr, ptr @__pending_detail
  store ptr %t442, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L157:
  %t443 = call ptr @__ada_master_current()
  store ptr %t443, ptr %t444
  br label %L169
L171:
  %t445 = load ptr, ptr %t444
  call void @__ada_master_unwind(ptr %t445)
  br label %L170
L169:
  br label %L173
L173:
  %t446 = load i32, ptr %t405
  switch i32 %t446, label %L174 [ i32 1, label %L175 ]
L175:
  store i32 0, ptr %t405
  %t447 = load ptr, ptr %t415
  %t448 = icmp ne ptr %t447, null
  br i1 %t448, label %L176, label %L173
L176:
  store ptr null, ptr %t415
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t447)
          to label %L177 unwind label %L172
L177:
  br label %L173
L172:
  %t449 = landingpad { ptr, i32 }
          cleanup
  br label %L171
L170:
  store i8 1, ptr @__finalize_failed
  br label %L173
L174:
  %t450 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t451 = icmp ne i8 %t450, 0
  br i1 %t451, label %L178, label %L179, !prof !0
L178:
  %t452 = ptrtoint ptr @__exc.program_error to i64
  %t453 = inttoptr i64 %t452 to ptr
  store ptr %t453, ptr @__current_exception  ; a Finalize propagated an exception
  %t454 = load ptr, ptr @__pending_detail
  store ptr %t454, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L179:
  br label %L139
L141:
  ; -- ELSE branch
  store i32 0, ptr %t455
  %t456 = call ptr @__ada_master_current()
  store ptr %t456, ptr %t457
  br label %L180
L182:
  %t458 = load ptr, ptr %t457
  call void @__ada_master_unwind(ptr %t458)
  br label %L181
L180:
  ; [sparrow-valkey.adb:93:19]
  ; ASSIGN .User :=
  %t460 = getelementptr i8, ptr %result_s12434, i64 28  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  ; apply Credentials (symbol)
  %t461 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.462 = load {ptr, ptr}, ptr %t461
  %a.data.463 = extractvalue {ptr, ptr} %fat.462, 0
  %a.bounds.464 = extractvalue {ptr, ptr} %fat.462, 1
  %a1.first.addr.465 = getelementptr inbounds i32, ptr %a.bounds.464, i32 0
  %a1.first.466 = load i32, ptr %a1.first.addr.465
  %a1.last.addr.467 = getelementptr inbounds i32, ptr %a.bounds.464, i32 1
  %a1.last.468 = load i32, ptr %a1.last.addr.467
  %t470 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.471 = load {ptr, ptr}, ptr %t470
  %a.bounds.472 = extractvalue {ptr, ptr} %fat.471, 1
  %a1.first.addr.473 = getelementptr inbounds i32, ptr %a.bounds.472, i32 0
  %a1.first.474 = load i32, ptr %a1.first.addr.473
  %t475 = load i32, ptr %colon_s12454, !range !8
  %t476 = add i32 0, 1
  %t478 = sub nsw i32 %t475, %t476  ; wrapping here is erroneous or impossible
  %t479 = icmp slt i32 %a1.first.474, %a1.first.466
  %t480 = icmp sgt i32 %a1.first.474, %a1.last.468
  %t481 = or i1 %t479, %t480
  %t482 = icmp slt i32 %t478, %a1.first.466
  %t483 = or i1 %t481, %t482
  %t484 = icmp sgt i32 %t478, %a1.last.468
  %t485 = or i1 %t483, %t484
  %t486 = icmp sle i32 %a1.first.474, %t478
  %t487 = and i1 %t485, %t486
  br i1 %t487, label %L184, label %L185, !prof !0
L184:
  %t488 = ptrtoint ptr @__exc.constraint_error to i64
  %t489 = inttoptr i64 %t488 to ptr
  store ptr %t489, ptr @__current_exception  ; slice bound outside array
  %t490 = load ptr, ptr @__pending_detail
  store ptr %t490, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L182
L185:
  %t491 = sub i32 %a1.first.474, %a1.first.466
  %slice.data.492 = getelementptr inbounds [1 x i8], ptr %a.data.463, i32 %t491  ; &A (slice'FIRST)
  %a1.first.addr.494 = getelementptr inbounds i32, ptr %a.bounds.slot.493, i32 0
  store i32 %a1.first.474, ptr %a1.first.addr.494
  %a1.last.addr.495 = getelementptr inbounds i32, ptr %a.bounds.slot.493, i32 1
  store i32 %t478, ptr %a1.last.addr.495
  %fat.data.496 = insertvalue {ptr, ptr} undef, ptr %slice.data.492, 0
  %fat.497 = insertvalue {ptr, ptr} %fat.data.496, ptr %a.bounds.slot.493, 1
  %t498 = invoke {ptr, ptr} @decoded_s12437(ptr %__frame_base, {ptr, ptr} %fat.497)
          to label %L186 unwind label %L183
L186:
  %t499 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t498)
          to label %L187 unwind label %L183
L187:
  store ptr %t499, ptr %t500
  store i32 1, ptr %t455
  %t502 = call ptr @__ada_master_current()
  store ptr %t502, ptr %t503
  br label %L188
L190:
  %t504 = load ptr, ptr %t503
  call void @__ada_master_unwind(ptr %t504)
  br label %L189
L188:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t460)
          to label %L192 unwind label %L191
L192:
  call void @llvm.memcpy.p0.p0.i64(ptr %t460, ptr %t499, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t460)
          to label %L193 unwind label %L191
L193:
  br label %L194
L191:
  %t505 = landingpad { ptr, i32 }
          cleanup
  br label %L190
L189:
  store i8 1, ptr @__finalize_failed
  br label %L194
L194:
  %t506 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t507 = icmp ne i8 %t506, 0
  br i1 %t507, label %L195, label %L196, !prof !0
L195:
  %t508 = ptrtoint ptr @__exc.program_error to i64
  %t509 = inttoptr i64 %t508 to ptr
  store ptr %t509, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t510 = load ptr, ptr @__pending_detail
  store ptr %t510, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L182
L196:
  br label %L197
L183:
  %t511 = landingpad { ptr, i32 }
          cleanup
  br label %L182
L181:
  %t512 = call i64 @__ada_current_exception()
  %t513 = load ptr, ptr @__reported_detail
  %t514 = call ptr @__ada_master_current()
  store ptr %t514, ptr %t515
  br label %L198
L200:
  %t516 = load ptr, ptr %t515
  call void @__ada_master_unwind(ptr %t516)
  br label %L199
L198:
  br label %L202
L202:
  %t517 = load i32, ptr %t455
  switch i32 %t517, label %L203 [ i32 1, label %L204 ]
L204:
  store i32 0, ptr %t455
  %t518 = load ptr, ptr %t500
  %t519 = icmp ne ptr %t518, null
  br i1 %t519, label %L205, label %L202
L205:
  store ptr null, ptr %t500
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t518)
          to label %L206 unwind label %L201
L206:
  br label %L202
L201:
  %t520 = landingpad { ptr, i32 }
          cleanup
  br label %L200
L199:
  store i8 1, ptr @__finalize_failed
  br label %L202
L203:
  %t521 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t522 = icmp ne i8 %t521, 0
  br i1 %t522, label %L207, label %L208, !prof !0
L207:
  %t523 = ptrtoint ptr @__exc.program_error to i64
  %t524 = inttoptr i64 %t523 to ptr
  store ptr %t524, ptr @__current_exception  ; a Finalize propagated an exception
  %t525 = load ptr, ptr @__pending_detail
  store ptr %t525, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L208:
  store ptr %t513, ptr @__pending_detail  ; its message goes on too
  %t526 = inttoptr i64 %t512 to ptr
  store ptr %t526, ptr @__current_exception  ; propagates after finalization
  %t527 = load ptr, ptr @__pending_detail
  store ptr %t527, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L197:
  %t528 = call ptr @__ada_master_current()
  store ptr %t528, ptr %t529
  br label %L209
L211:
  %t530 = load ptr, ptr %t529
  call void @__ada_master_unwind(ptr %t530)
  br label %L210
L209:
  br label %L213
L213:
  %t531 = load i32, ptr %t455
  switch i32 %t531, label %L214 [ i32 1, label %L215 ]
L215:
  store i32 0, ptr %t455
  %t532 = load ptr, ptr %t500
  %t533 = icmp ne ptr %t532, null
  br i1 %t533, label %L216, label %L213
L216:
  store ptr null, ptr %t500
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t532)
          to label %L217 unwind label %L212
L217:
  br label %L213
L212:
  %t534 = landingpad { ptr, i32 }
          cleanup
  br label %L211
L210:
  store i8 1, ptr @__finalize_failed
  br label %L213
L214:
  %t535 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t536 = icmp ne i8 %t535, 0
  br i1 %t536, label %L218, label %L219, !prof !0
L218:
  %t537 = ptrtoint ptr @__exc.program_error to i64
  %t538 = inttoptr i64 %t537 to ptr
  store ptr %t538, ptr @__current_exception  ; a Finalize propagated an exception
  %t539 = load ptr, ptr @__pending_detail
  store ptr %t539, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L219:
  store i32 0, ptr %t540
  %t541 = call ptr @__ada_master_current()
  store ptr %t541, ptr %t542
  br label %L220
L222:
  %t543 = load ptr, ptr %t542
  call void @__ada_master_unwind(ptr %t543)
  br label %L221
L220:
  ; [sparrow-valkey.adb:94:19]
  ; ASSIGN .Password :=
  %t545 = getelementptr i8, ptr %result_s12434, i64 52  ; field
  ; apply To_Str_Unbound (function)
  ; apply Decoded (function)
  ; apply Credentials (symbol)
  %t546 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.547 = load {ptr, ptr}, ptr %t546
  %a.data.548 = extractvalue {ptr, ptr} %fat.547, 0
  %a.bounds.549 = extractvalue {ptr, ptr} %fat.547, 1
  %a1.first.addr.550 = getelementptr inbounds i32, ptr %a.bounds.549, i32 0
  %a1.first.551 = load i32, ptr %a1.first.addr.550
  %a1.last.addr.552 = getelementptr inbounds i32, ptr %a.bounds.549, i32 1
  %a1.last.553 = load i32, ptr %a1.last.addr.552
  %t554 = load i32, ptr %colon_s12454, !range !8
  %t555 = add i32 0, 1
  %t557 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t554, i32 %t555)
  %t558 = extractvalue {i32, i1} %t557, 0
  %t559 = extractvalue {i32, i1} %t557, 1
  br i1 %t559, label %L224, label %L225, !prof !0
L224:
  %t560 = ptrtoint ptr @__exc.constraint_error to i64
  %t561 = inttoptr i64 %t560 to ptr
  store ptr %t561, ptr @__current_exception  ; arithmetic overflow
  %t562 = load ptr, ptr @__pending_detail
  store ptr %t562, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L222
L225:
  %t564 = load ptr, ptr %credentials__renamed_addr_s12452  ; renamed address
  %fat.565 = load {ptr, ptr}, ptr %t564
  %a.bounds.566 = extractvalue {ptr, ptr} %fat.565, 1
  %a1.last.addr.567 = getelementptr inbounds i32, ptr %a.bounds.566, i32 1
  %a1.last.568 = load i32, ptr %a1.last.addr.567
  %t569 = icmp slt i32 %t558, %a1.first.551
  %t570 = icmp sgt i32 %t558, %a1.last.553
  %t571 = or i1 %t569, %t570
  %t572 = icmp slt i32 %a1.last.568, %a1.first.551
  %t573 = or i1 %t571, %t572
  %t574 = icmp sgt i32 %a1.last.568, %a1.last.553
  %t575 = or i1 %t573, %t574
  %t576 = icmp sle i32 %t558, %a1.last.568
  %t577 = and i1 %t575, %t576
  br i1 %t577, label %L226, label %L227, !prof !0
L226:
  %t578 = ptrtoint ptr @__exc.constraint_error to i64
  %t579 = inttoptr i64 %t578 to ptr
  store ptr %t579, ptr @__current_exception  ; slice bound outside array
  %t580 = load ptr, ptr @__pending_detail
  store ptr %t580, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L222
L227:
  %t581 = sub i32 %t558, %a1.first.551
  %slice.data.582 = getelementptr inbounds [1 x i8], ptr %a.data.548, i32 %t581  ; &A (slice'FIRST)
  %a1.first.addr.584 = getelementptr inbounds i32, ptr %a.bounds.slot.583, i32 0
  store i32 %t558, ptr %a1.first.addr.584
  %a1.last.addr.585 = getelementptr inbounds i32, ptr %a.bounds.slot.583, i32 1
  store i32 %a1.last.568, ptr %a1.last.addr.585
  %fat.data.586 = insertvalue {ptr, ptr} undef, ptr %slice.data.582, 0
  %fat.587 = insertvalue {ptr, ptr} %fat.data.586, ptr %a.bounds.slot.583, 1
  %t588 = invoke {ptr, ptr} @decoded_s12437(ptr %__frame_base, {ptr, ptr} %fat.587)
          to label %L228 unwind label %L223
L228:
  %t589 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t588)
          to label %L229 unwind label %L223
L229:
  store ptr %t589, ptr %t590
  store i32 1, ptr %t540
  %t592 = call ptr @__ada_master_current()
  store ptr %t592, ptr %t593
  br label %L230
L232:
  %t594 = load ptr, ptr %t593
  call void @__ada_master_unwind(ptr %t594)
  br label %L231
L230:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t545)
          to label %L234 unwind label %L233
L234:
  call void @llvm.memcpy.p0.p0.i64(ptr %t545, ptr %t589, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t545)
          to label %L235 unwind label %L233
L235:
  br label %L236
L233:
  %t595 = landingpad { ptr, i32 }
          cleanup
  br label %L232
L231:
  store i8 1, ptr @__finalize_failed
  br label %L236
L236:
  %t596 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t597 = icmp ne i8 %t596, 0
  br i1 %t597, label %L237, label %L238, !prof !0
L237:
  %t598 = ptrtoint ptr @__exc.program_error to i64
  %t599 = inttoptr i64 %t598 to ptr
  store ptr %t599, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t600 = load ptr, ptr @__pending_detail
  store ptr %t600, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L222
L238:
  br label %L239
L223:
  %t601 = landingpad { ptr, i32 }
          cleanup
  br label %L222
L221:
  %t602 = call i64 @__ada_current_exception()
  %t603 = load ptr, ptr @__reported_detail
  %t604 = call ptr @__ada_master_current()
  store ptr %t604, ptr %t605
  br label %L240
L242:
  %t606 = load ptr, ptr %t605
  call void @__ada_master_unwind(ptr %t606)
  br label %L241
L240:
  br label %L244
L244:
  %t607 = load i32, ptr %t540
  switch i32 %t607, label %L245 [ i32 1, label %L246 ]
L246:
  store i32 0, ptr %t540
  %t608 = load ptr, ptr %t590
  %t609 = icmp ne ptr %t608, null
  br i1 %t609, label %L247, label %L244
L247:
  store ptr null, ptr %t590
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t608)
          to label %L248 unwind label %L243
L248:
  br label %L244
L243:
  %t610 = landingpad { ptr, i32 }
          cleanup
  br label %L242
L241:
  store i8 1, ptr @__finalize_failed
  br label %L244
L245:
  %t611 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t612 = icmp ne i8 %t611, 0
  br i1 %t612, label %L249, label %L250, !prof !0
L249:
  %t613 = ptrtoint ptr @__exc.program_error to i64
  %t614 = inttoptr i64 %t613 to ptr
  store ptr %t614, ptr @__current_exception  ; a Finalize propagated an exception
  %t615 = load ptr, ptr @__pending_detail
  store ptr %t615, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L250:
  store ptr %t603, ptr @__pending_detail  ; its message goes on too
  %t616 = inttoptr i64 %t602 to ptr
  store ptr %t616, ptr @__current_exception  ; propagates after finalization
  %t617 = load ptr, ptr @__pending_detail
  store ptr %t617, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L239:
  %t618 = call ptr @__ada_master_current()
  store ptr %t618, ptr %t619
  br label %L251
L253:
  %t620 = load ptr, ptr %t619
  call void @__ada_master_unwind(ptr %t620)
  br label %L252
L251:
  br label %L255
L255:
  %t621 = load i32, ptr %t540
  switch i32 %t621, label %L256 [ i32 1, label %L257 ]
L257:
  store i32 0, ptr %t540
  %t622 = load ptr, ptr %t590
  %t623 = icmp ne ptr %t622, null
  br i1 %t623, label %L258, label %L255
L258:
  store ptr null, ptr %t590
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t622)
          to label %L259 unwind label %L254
L259:
  br label %L255
L254:
  %t624 = landingpad { ptr, i32 }
          cleanup
  br label %L253
L252:
  store i8 1, ptr @__finalize_failed
  br label %L255
L256:
  %t625 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t626 = icmp ne i8 %t625, 0
  br i1 %t626, label %L260, label %L261, !prof !0
L260:
  %t627 = ptrtoint ptr @__exc.program_error to i64
  %t628 = inttoptr i64 %t627 to ptr
  store ptr %t628, ptr @__current_exception  ; a Finalize propagated an exception
  %t629 = load ptr, ptr @__pending_detail
  store ptr %t629, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L137
L261:
  br label %L139
  ; -- END IF
L139:
  br label %L262
L136:
  br label %L32  ; reraise into the enclosing frame
L262:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.329
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-valkey.adb:97:13]
  ; ASSIGN First :=
  %t631 = load i32, ptr %index_s12451, !range !7
  %t632 = add i32 0, 1
  %t634 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t631, i32 %t632)
  %t635 = extractvalue {i32, i1} %t634, 0
  %t636 = extractvalue {i32, i1} %t634, 1
  br i1 %t636, label %L263, label %L264, !prof !0
L263:
  %t637 = ptrtoint ptr @__exc.constraint_error to i64
  %t638 = inttoptr i64 %t637 to ptr
  store ptr %t638, ptr @__current_exception  ; arithmetic overflow
  %t639 = load ptr, ptr @__pending_detail
  store ptr %t639, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L264:
  %t643 = icmp sge i32 %t635, 1
  %t644 = icmp sle i32 %t635, 2147483647
  %t645 = and i1 %t643, %t644
  br i1 %t645, label %L266, label %L265, !prof !1
L265:
  %t646 = ptrtoint ptr @__exc.constraint_error to i64
  %t647 = inttoptr i64 %t646 to ptr
  store ptr %t647, ptr @__current_exception  ; bound check
  %t648 = load ptr, ptr @__pending_detail
  store ptr %t648, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L266:
  store i32 %t635, ptr %first_s12448  ; assignment
  ; [sparrow-valkey.adb:98:13]
  ; EXIT (innermost loop)
  br label %L119  ; unconditional exit
L124:
  br label %L120
  ; -- END IF
L120:
  %ss.mark.held.649 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.649)  ; secondary stack master left
  br label %L118
L118:
  %Index.at.last.650 = icmp eq i32 %t297, %t293
  br i1 %Index.at.last.650, label %L119, label %L267  ; -> loop.exit / loop.inc
L267:
  %t651 = sub nsw i32 %t297, 1
  store i32 %t651, ptr %index_s12451
  br label %L117
L119:
  ; [sparrow-valkey.adb:102:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.653 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.653, ptr %ss.mark.652
  ; apply Url (symbol)
  %t654 = load {ptr, ptr}, ptr %url_s12431
  %a.data.655 = extractvalue {ptr, ptr} %t654, 0
  %a.bounds.656 = extractvalue {ptr, ptr} %t654, 1
  %a1.first.addr.657 = getelementptr inbounds i32, ptr %a.bounds.656, i32 0
  %a1.first.658 = load i32, ptr %a1.first.addr.657
  %a1.last.addr.659 = getelementptr inbounds i32, ptr %a.bounds.656, i32 1
  %a1.last.660 = load i32, ptr %a1.last.addr.659
  %t661 = load i32, ptr %first_s12448
  %t662 = load i32, ptr %last_s12449, !range !8
  %t663 = icmp slt i32 %t661, %a1.first.658
  %t664 = icmp sgt i32 %t661, %a1.last.660
  %t665 = or i1 %t663, %t664
  %t666 = icmp slt i32 %t662, %a1.first.658
  %t667 = or i1 %t665, %t666
  %t668 = icmp sgt i32 %t662, %a1.last.660
  %t669 = or i1 %t667, %t668
  %t670 = icmp sle i32 %t661, %t662
  %t671 = and i1 %t669, %t670
  br i1 %t671, label %L268, label %L269, !prof !0
L268:
  %t672 = ptrtoint ptr @__exc.constraint_error to i64
  %t673 = inttoptr i64 %t672 to ptr
  store ptr %t673, ptr @__current_exception  ; slice bound outside array
  %t674 = load ptr, ptr @__pending_detail
  store ptr %t674, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L269:
  %t675 = sub i32 %t661, %a1.first.658
  %slice.data.676 = getelementptr inbounds [1 x i8], ptr %a.data.655, i32 %t675  ; &A (slice'FIRST)
  %a1.first.addr.678 = getelementptr inbounds i32, ptr %a.bounds.slot.677, i32 0
  store i32 %t661, ptr %a1.first.addr.678
  %a1.last.addr.679 = getelementptr inbounds i32, ptr %a.bounds.slot.677, i32 1
  store i32 %t662, ptr %a1.last.addr.679
  %fat.data.680 = insertvalue {ptr, ptr} undef, ptr %slice.data.676, 0
  %fat.681 = insertvalue {ptr, ptr} %fat.data.680, ptr %a.bounds.slot.677, 1
  store {ptr, ptr} %fat.681, ptr %t682
  store ptr %t682, ptr %host_port__renamed_addr_s12456
  ; [sparrow-valkey.adb:104:10]
  ; VAR Port_From : i32
  %t683 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t683, ptr %port_from_s12458
  store i32 0, ptr %t684
  %t685 = call ptr @__ada_master_current()
  store ptr %t685, ptr %t686
  br label %L270
L272:
  %t687 = load ptr, ptr %t686
  call void @__ada_master_unwind(ptr %t687)
  br label %L271
L270:
  ; [sparrow-valkey.adb:106:10]
  ; IF statement
  ; -- evaluate condition
  %t689 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.690 = load {ptr, ptr}, ptr %t689
  %a.bounds.691 = extractvalue {ptr, ptr} %fat.690, 1
  %a1.first.addr.692 = getelementptr inbounds i32, ptr %a.bounds.691, i32 0
  %a1.first.693 = load i32, ptr %a1.first.addr.692
  %a1.last.addr.694 = getelementptr inbounds i32, ptr %a.bounds.691, i32 1
  %a1.last.695 = load i32, ptr %a1.last.addr.694
  %t696 = sext i32 %a1.first.693 to i64
  %t697 = sext i32 %a1.last.695 to i64
  %t698 = sub i64 %t697, %t696
  %t699 = add i64 %t698, 1
  %t700 = icmp sgt i64 %t696, %t697
  %t701 = select i1 %t700, i64 0, i64 %t699
  %t702 = add i32 0, 0
  %t704 = sext i32 %t702 to i64
  %t703 = icmp sgt i64 %t701, %t704
  %t705 = zext i1 %t703 to i8
  %t706 = icmp ne i8 %t705, 0
  br label %Landthen_check277
Landthen_check277:
  br i1 %t706, label %Landthen_right275, label %Landthen_done276
Landthen_right275:
  ; apply Host_Port (symbol)
  %t707 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.708 = load {ptr, ptr}, ptr %t707
  %a.data.709 = extractvalue {ptr, ptr} %fat.708, 0
  %a.bounds.710 = extractvalue {ptr, ptr} %fat.708, 1
  %a1.first.addr.711 = getelementptr inbounds i32, ptr %a.bounds.710, i32 0
  %a1.first.712 = load i32, ptr %a1.first.addr.711
  %a1.last.addr.713 = getelementptr inbounds i32, ptr %a.bounds.710, i32 1
  %a1.last.714 = load i32, ptr %a1.last.addr.713
  %t716 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.717 = load {ptr, ptr}, ptr %t716
  %a.bounds.718 = extractvalue {ptr, ptr} %fat.717, 1
  %a1.first.addr.719 = getelementptr inbounds i32, ptr %a.bounds.718, i32 0
  %a1.first.720 = load i32, ptr %a1.first.addr.719
  %a.last.721 = sext i32 %a1.first.720 to i64
  %t722 = sext i32 %a1.first.712 to i64
  %t723 = sext i32 %a1.last.714 to i64
  %index.offset.724 = sub i64 %a.last.721, %t722  ; index - first
  %t725 = sub i64 %t723, %t722
  %t726 = add i64 %t725, 1
  %t727 = icmp slt i64 %t726, 1
  %index.room.728 = select i1 %t727, i64 0, i64 %t726  ; the elements
  %index.outside.729 = icmp uge i64 %index.offset.724, %index.room.728
  br i1 %index.outside.729, label %L278, label %L279, !prof !0
L278:
  %t730 = ptrtoint ptr @__exc.constraint_error to i64
  %t731 = inttoptr i64 %t730 to ptr
  store ptr %t731, ptr @__current_exception  ; index check failed
  %t732 = load ptr, ptr @__pending_detail
  store ptr %t732, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L272
L279:
  %t733 = sext i32 %a1.first.720 to i64
  %t734 = sext i32 %a1.first.712 to i64
  %elt.offset.735 = sub nsw i64 %t733, %t734  ; index - A'FIRST
  %a.elt.addr.736 = getelementptr inbounds i8, ptr %a.data.709, i64 %elt.offset.735  ; &A (I)
  %a.elt.737 = load i8, ptr %a.elt.addr.736  ; A (I)
  %t738 = add i8 0, 91
  %t739 = icmp eq i8 %a.elt.737, %t738
  %t740 = zext i1 %t739 to i8
  %t741 = icmp ne i8 %t740, 0
  br label %Landthen_merge280
Landthen_merge280:
  br label %Landthen_done276
Landthen_done276:
  %t742 = phi i1 [ false, %Landthen_check277 ], [ %t741, %Landthen_merge280 ]
  %t743 = zext i1 %t742 to i8
  %t744 = icmp ne i8 %t743, 0
  br i1 %t744, label %L281, label %L282  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L281:
  store i32 0, ptr %t745
  %t746 = call ptr @__ada_master_current()
  store ptr %t746, ptr %t747
  br label %L283
L285:
  %t748 = load ptr, ptr %t747
  call void @__ada_master_unwind(ptr %t748)
  br label %L284
L283:
  ; [sparrow-valkey.adb:107:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t749 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.750 = load {ptr, ptr}, ptr %t749
  %a.bounds.751 = extractvalue {ptr, ptr} %fat.750, 1
  %a1.first.addr.752 = getelementptr inbounds i32, ptr %a.bounds.751, i32 0
  %a1.first.753 = load i32, ptr %a1.first.addr.752
  %a1.last.addr.754 = getelementptr inbounds i32, ptr %a.bounds.751, i32 1
  %a1.last.755 = load i32, ptr %a1.last.addr.754
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.756 = icmp sgt i32 %a1.first.753, %a1.last.755
  br i1 %Index.range.null.756, label %L290, label %L287, !prof !5  ; -> loop.exit / loop.init
L287:
  store i32 %a1.first.753, ptr %index_s12459
  %iteration.mark.757 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L288
L288:
  %t758 = load i32, ptr %index_s12459
  %ss.mark.entry.760 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.760, ptr %ss.mark.759
  store i32 0, ptr %t761
  %t762 = call ptr @__ada_master_current()
  store ptr %t762, ptr %t763
  br label %L291
L293:
  %t764 = load ptr, ptr %t763
  call void @__ada_master_unwind(ptr %t764)
  br label %L292
L291:
  ; [sparrow-valkey.adb:108:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t765 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.766 = load {ptr, ptr}, ptr %t765
  %a.data.767 = extractvalue {ptr, ptr} %fat.766, 0
  %a.bounds.768 = extractvalue {ptr, ptr} %fat.766, 1
  %a1.first.addr.769 = getelementptr inbounds i32, ptr %a.bounds.768, i32 0
  %a1.first.770 = load i32, ptr %a1.first.addr.769
  %a1.last.addr.771 = getelementptr inbounds i32, ptr %a.bounds.768, i32 1
  %a1.last.772 = load i32, ptr %a1.last.addr.771
  %t773 = load i32, ptr %index_s12459, !range !7
  %t774 = sext i32 %t773 to i64
  %t775 = sext i32 %a1.first.770 to i64
  %elt.offset.776 = sub nsw i64 %t774, %t775  ; index - A'FIRST
  %a.elt.addr.777 = getelementptr inbounds i8, ptr %a.data.767, i64 %elt.offset.776  ; &A (I)
  %a.elt.778 = load i8, ptr %a.elt.addr.777  ; A (I)
  %t779 = add i8 0, 93
  %t780 = icmp eq i8 %a.elt.778, %t779
  %t781 = zext i1 %t780 to i8
  %t782 = icmp ne i8 %t781, 0
  br i1 %t782, label %L296, label %L297  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L296:
  store i32 0, ptr %t783
  %t784 = call ptr @__ada_master_current()
  store ptr %t784, ptr %t785
  br label %L298
L300:
  %t786 = load ptr, ptr %t785
  call void @__ada_master_unwind(ptr %t786)
  br label %L299
L298:
  ; [sparrow-valkey.adb:109:19]
  ; ASSIGN .Host :=
  %t788 = getelementptr i8, ptr %result_s12434, i64 0  ; field
  ; apply To_Str_Unbound (function)
  ; apply Host_Port (symbol)
  %t789 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.790 = load {ptr, ptr}, ptr %t789
  %a.data.791 = extractvalue {ptr, ptr} %fat.790, 0
  %a.bounds.792 = extractvalue {ptr, ptr} %fat.790, 1
  %a1.first.addr.793 = getelementptr inbounds i32, ptr %a.bounds.792, i32 0
  %a1.first.794 = load i32, ptr %a1.first.addr.793
  %a1.last.addr.795 = getelementptr inbounds i32, ptr %a.bounds.792, i32 1
  %a1.last.796 = load i32, ptr %a1.last.addr.795
  %t798 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.799 = load {ptr, ptr}, ptr %t798
  %a.bounds.800 = extractvalue {ptr, ptr} %fat.799, 1
  %a1.first.addr.801 = getelementptr inbounds i32, ptr %a.bounds.800, i32 0
  %a1.first.802 = load i32, ptr %a1.first.addr.801
  %t803 = add i32 0, 1
  %t805 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.802, i32 %t803)
  %t806 = extractvalue {i32, i1} %t805, 0
  %t807 = extractvalue {i32, i1} %t805, 1
  br i1 %t807, label %L302, label %L303, !prof !0
L302:
  %t808 = ptrtoint ptr @__exc.constraint_error to i64
  %t809 = inttoptr i64 %t808 to ptr
  store ptr %t809, ptr @__current_exception  ; arithmetic overflow
  %t810 = load ptr, ptr @__pending_detail
  store ptr %t810, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L300
L303:
  %t811 = load i32, ptr %index_s12459, !range !7
  %t812 = add i32 0, 1
  %t814 = sub nsw i32 %t811, %t812  ; wrapping here is erroneous or impossible
  %t815 = icmp slt i32 %t806, %a1.first.794
  %t816 = icmp sgt i32 %t806, %a1.last.796
  %t817 = or i1 %t815, %t816
  %t818 = icmp slt i32 %t814, %a1.first.794
  %t819 = or i1 %t817, %t818
  %t820 = icmp sgt i32 %t814, %a1.last.796
  %t821 = or i1 %t819, %t820
  %t822 = icmp sle i32 %t806, %t814
  %t823 = and i1 %t821, %t822
  br i1 %t823, label %L304, label %L305, !prof !0
L304:
  %t824 = ptrtoint ptr @__exc.constraint_error to i64
  %t825 = inttoptr i64 %t824 to ptr
  store ptr %t825, ptr @__current_exception  ; slice bound outside array
  %t826 = load ptr, ptr @__pending_detail
  store ptr %t826, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L300
L305:
  %t827 = sub i32 %t806, %a1.first.794
  %slice.data.828 = getelementptr inbounds [1 x i8], ptr %a.data.791, i32 %t827  ; &A (slice'FIRST)
  %a1.first.addr.830 = getelementptr inbounds i32, ptr %a.bounds.slot.829, i32 0
  store i32 %t806, ptr %a1.first.addr.830
  %a1.last.addr.831 = getelementptr inbounds i32, ptr %a.bounds.slot.829, i32 1
  store i32 %t814, ptr %a1.last.addr.831
  %fat.data.832 = insertvalue {ptr, ptr} undef, ptr %slice.data.828, 0
  %fat.833 = insertvalue {ptr, ptr} %fat.data.832, ptr %a.bounds.slot.829, 1
  %t834 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.833)
          to label %L306 unwind label %L301
L306:
  store ptr %t834, ptr %t835
  store i32 1, ptr %t783
  %t837 = call ptr @__ada_master_current()
  store ptr %t837, ptr %t838
  br label %L307
L309:
  %t839 = load ptr, ptr %t838
  call void @__ada_master_unwind(ptr %t839)
  br label %L308
L307:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t788)
          to label %L311 unwind label %L310
L311:
  call void @llvm.memcpy.p0.p0.i64(ptr %t788, ptr %t834, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t788)
          to label %L312 unwind label %L310
L312:
  br label %L313
L310:
  %t840 = landingpad { ptr, i32 }
          cleanup
  br label %L309
L308:
  store i8 1, ptr @__finalize_failed
  br label %L313
L313:
  %t841 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t842 = icmp ne i8 %t841, 0
  br i1 %t842, label %L314, label %L315, !prof !0
L314:
  %t843 = ptrtoint ptr @__exc.program_error to i64
  %t844 = inttoptr i64 %t843 to ptr
  store ptr %t844, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t845 = load ptr, ptr @__pending_detail
  store ptr %t845, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L300
L315:
  br label %L316
L301:
  %t846 = landingpad { ptr, i32 }
          cleanup
  br label %L300
L299:
  %t847 = call i64 @__ada_current_exception()
  %t848 = load ptr, ptr @__reported_detail
  %t849 = call ptr @__ada_master_current()
  store ptr %t849, ptr %t850
  br label %L317
L319:
  %t851 = load ptr, ptr %t850
  call void @__ada_master_unwind(ptr %t851)
  br label %L318
L317:
  br label %L321
L321:
  %t852 = load i32, ptr %t783
  switch i32 %t852, label %L322 [ i32 1, label %L323 ]
L323:
  store i32 0, ptr %t783
  %t853 = load ptr, ptr %t835
  %t854 = icmp ne ptr %t853, null
  br i1 %t854, label %L324, label %L321
L324:
  store ptr null, ptr %t835
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t853)
          to label %L325 unwind label %L320
L325:
  br label %L321
L320:
  %t855 = landingpad { ptr, i32 }
          cleanup
  br label %L319
L318:
  store i8 1, ptr @__finalize_failed
  br label %L321
L322:
  %t856 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t857 = icmp ne i8 %t856, 0
  br i1 %t857, label %L326, label %L327, !prof !0
L326:
  %t858 = ptrtoint ptr @__exc.program_error to i64
  %t859 = inttoptr i64 %t858 to ptr
  store ptr %t859, ptr @__current_exception  ; a Finalize propagated an exception
  %t860 = load ptr, ptr @__pending_detail
  store ptr %t860, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L327:
  store ptr %t848, ptr @__pending_detail  ; its message goes on too
  %t861 = inttoptr i64 %t847 to ptr
  store ptr %t861, ptr @__current_exception  ; propagates after finalization
  %t862 = load ptr, ptr @__pending_detail
  store ptr %t862, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L316:
  %t863 = call ptr @__ada_master_current()
  store ptr %t863, ptr %t864
  br label %L328
L330:
  %t865 = load ptr, ptr %t864
  call void @__ada_master_unwind(ptr %t865)
  br label %L329
L328:
  br label %L332
L332:
  %t866 = load i32, ptr %t783
  switch i32 %t866, label %L333 [ i32 1, label %L334 ]
L334:
  store i32 0, ptr %t783
  %t867 = load ptr, ptr %t835
  %t868 = icmp ne ptr %t867, null
  br i1 %t868, label %L335, label %L332
L335:
  store ptr null, ptr %t835
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t867)
          to label %L336 unwind label %L331
L336:
  br label %L332
L331:
  %t869 = landingpad { ptr, i32 }
          cleanup
  br label %L330
L329:
  store i8 1, ptr @__finalize_failed
  br label %L332
L333:
  %t870 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t871 = icmp ne i8 %t870, 0
  br i1 %t871, label %L337, label %L338, !prof !0
L337:
  %t872 = ptrtoint ptr @__exc.program_error to i64
  %t873 = inttoptr i64 %t872 to ptr
  store ptr %t873, ptr @__current_exception  ; a Finalize propagated an exception
  %t874 = load ptr, ptr @__pending_detail
  store ptr %t874, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L338:
  ; [sparrow-valkey.adb:110:19]
  ; IF statement
  ; -- evaluate condition
  %t875 = load i32, ptr %index_s12459, !range !7
  %t877 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.878 = load {ptr, ptr}, ptr %t877
  %a.bounds.879 = extractvalue {ptr, ptr} %fat.878, 1
  %a1.last.addr.880 = getelementptr inbounds i32, ptr %a.bounds.879, i32 1
  %a1.last.881 = load i32, ptr %a1.last.addr.880
  %t882 = icmp slt i32 %t875, %a1.last.881
  %t883 = zext i1 %t882 to i8
  %t884 = icmp ne i8 %t883, 0
  br i1 %t884, label %L340, label %L341  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L340:
  ; [sparrow-valkey.adb:111:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t885 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.886 = load {ptr, ptr}, ptr %t885
  %a.data.887 = extractvalue {ptr, ptr} %fat.886, 0
  %a.bounds.888 = extractvalue {ptr, ptr} %fat.886, 1
  %a1.first.addr.889 = getelementptr inbounds i32, ptr %a.bounds.888, i32 0
  %a1.first.890 = load i32, ptr %a1.first.addr.889
  %a1.last.addr.891 = getelementptr inbounds i32, ptr %a.bounds.888, i32 1
  %a1.last.892 = load i32, ptr %a1.last.addr.891
  %t893 = load i32, ptr %index_s12459, !range !7
  %t894 = add i32 0, 1
  %t896 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t893, i32 %t894)
  %t897 = extractvalue {i32, i1} %t896, 0
  %t898 = extractvalue {i32, i1} %t896, 1
  br i1 %t898, label %L343, label %L344, !prof !0
L343:
  %t899 = ptrtoint ptr @__exc.constraint_error to i64
  %t900 = inttoptr i64 %t899 to ptr
  store ptr %t900, ptr @__current_exception  ; arithmetic overflow
  %t901 = load ptr, ptr @__pending_detail
  store ptr %t901, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L344:
  %a.last.902 = sext i32 %t897 to i64
  %t903 = sext i32 %a1.first.890 to i64
  %t904 = sext i32 %a1.last.892 to i64
  %index.offset.905 = sub i64 %a.last.902, %t903  ; index - first
  %t906 = sub i64 %t904, %t903
  %t907 = add i64 %t906, 1
  %t908 = icmp slt i64 %t907, 1
  %index.room.909 = select i1 %t908, i64 0, i64 %t907  ; the elements
  %index.outside.910 = icmp uge i64 %index.offset.905, %index.room.909
  br i1 %index.outside.910, label %L345, label %L346, !prof !0
L345:
  %t911 = ptrtoint ptr @__exc.constraint_error to i64
  %t912 = inttoptr i64 %t911 to ptr
  store ptr %t912, ptr @__current_exception  ; index check failed
  %t913 = load ptr, ptr @__pending_detail
  store ptr %t913, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L346:
  %t914 = sext i32 %t897 to i64
  %t915 = sext i32 %a1.first.890 to i64
  %elt.offset.916 = sub nsw i64 %t914, %t915  ; index - A'FIRST
  %a.elt.addr.917 = getelementptr inbounds i8, ptr %a.data.887, i64 %elt.offset.916  ; &A (I)
  %a.elt.918 = load i8, ptr %a.elt.addr.917  ; A (I)
  %t919 = add i8 0, 58
  %t920 = icmp ne i8 %a.elt.918, %t919
  %t921 = zext i1 %t920 to i8
  %t922 = icmp ne i8 %t921, 0
  br i1 %t922, label %L347, label %L348  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L347:
  ; [sparrow-valkey.adb:112:25]
  ; RAISE constraint_error
  %t923 = getelementptr [29 x i8], ptr @.str8, i64 0, i64 0
  store ptr %t923, ptr @__pending_detail  ; the next raise's message
  %t924 = ptrtoint ptr @__exc.constraint_error to i64
  %t925 = inttoptr i64 %t924 to ptr
  store ptr %t925, ptr @__current_exception  ; raise statement
  %t926 = load ptr, ptr @__pending_detail
  store ptr %t926, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L348:
  br label %L342
  ; -- END IF
L342:
  ; [sparrow-valkey.adb:114:22]
  ; ASSIGN Port_From :=
  %t927 = load i32, ptr %index_s12459, !range !7
  %t928 = add i32 0, 1
  %t930 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t927, i32 %t928)
  %t931 = extractvalue {i32, i1} %t930, 0
  %t932 = extractvalue {i32, i1} %t930, 1
  br i1 %t932, label %L349, label %L350, !prof !0
L349:
  %t933 = ptrtoint ptr @__exc.constraint_error to i64
  %t934 = inttoptr i64 %t933 to ptr
  store ptr %t934, ptr @__current_exception  ; arithmetic overflow
  %t935 = load ptr, ptr @__pending_detail
  store ptr %t935, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L350:
  %t939 = icmp sge i32 %t931, 0
  %t940 = icmp sle i32 %t931, 2147483647
  %t941 = and i1 %t939, %t940
  br i1 %t941, label %L352, label %L351, !prof !1
L351:
  %t942 = ptrtoint ptr @__exc.constraint_error to i64
  %t943 = inttoptr i64 %t942 to ptr
  store ptr %t943, ptr @__current_exception  ; bound check
  %t944 = load ptr, ptr @__pending_detail
  store ptr %t944, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L293
L352:
  store i32 %t931, ptr %port_from_s12458  ; assignment
  br label %L339
L341:
  br label %L339
  ; -- END IF
L339:
  ; [sparrow-valkey.adb:116:19]
  ; EXIT (innermost loop)
  br label %L290  ; unconditional exit
L297:
  br label %L295
  ; -- END IF
L295:
  br label %L353
L292:
  br label %L285  ; reraise into the enclosing frame
L353:
  %ss.mark.held.945 = load { ptr, i64, i64 }, ptr %ss.mark.759
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.945)  ; secondary stack master left
  br label %L289
L289:
  %Index.at.last.946 = icmp eq i32 %t758, %a1.last.755
  br i1 %Index.at.last.946, label %L290, label %L354  ; -> loop.exit / loop.inc
L354:
  %t947 = add nsw i32 %t758, 1
  store i32 %t947, ptr %index_s12459
  br label %L288
L290:
  br label %L355
L284:
  br label %L272  ; reraise into the enclosing frame
L355:
  ; [sparrow-valkey.adb:119:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t949 = getelementptr i8, ptr %result_s12434, i64 0  ; field
  %t950 = invoke i32 @sparrow__strings__length_s4131204560(ptr %t949)
          to label %L357 unwind label %L273
L357:
  %t951 = add i32 0, 0
  %t952 = icmp eq i32 %t950, %t951
  %t953 = zext i1 %t952 to i8
  %t954 = icmp ne i8 %t953, 0
  br i1 %t954, label %L358, label %L359  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L358:
  ; [sparrow-valkey.adb:120:16]
  ; RAISE constraint_error
  %t955 = getelementptr [29 x i8], ptr @.str9, i64 0, i64 0
  store ptr %t955, ptr @__pending_detail  ; the next raise's message
  %t956 = ptrtoint ptr @__exc.constraint_error to i64
  %t957 = inttoptr i64 %t956 to ptr
  store ptr %t957, ptr @__current_exception  ; raise statement
  %t958 = load ptr, ptr @__pending_detail
  store ptr %t958, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L272
L359:
  br label %L356
  ; -- END IF
L356:
  br label %L274
L282:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:123:13]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t959 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.960 = load {ptr, ptr}, ptr %t959
  %a.bounds.961 = extractvalue {ptr, ptr} %fat.960, 1
  %a1.first.addr.962 = getelementptr inbounds i32, ptr %a.bounds.961, i32 0
  %a1.first.963 = load i32, ptr %a1.first.addr.962
  %a1.last.addr.964 = getelementptr inbounds i32, ptr %a.bounds.961, i32 1
  %a1.last.965 = load i32, ptr %a1.last.addr.964
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.966 = icmp sgt i32 %a1.first.963, %a1.last.965
  br i1 %Index.range.null.966, label %L363, label %L360, !prof !5  ; -> loop.exit / loop.init
L360:
  store i32 %a1.last.965, ptr %index_s12460
  %iteration.mark.967 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L361
L361:
  %t968 = load i32, ptr %index_s12460
  ; [sparrow-valkey.adb:124:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Host_Port (symbol)
  %t969 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.970 = load {ptr, ptr}, ptr %t969
  %a.data.971 = extractvalue {ptr, ptr} %fat.970, 0
  %a.bounds.972 = extractvalue {ptr, ptr} %fat.970, 1
  %a1.first.addr.973 = getelementptr inbounds i32, ptr %a.bounds.972, i32 0
  %a1.first.974 = load i32, ptr %a1.first.addr.973
  %a1.last.addr.975 = getelementptr inbounds i32, ptr %a.bounds.972, i32 1
  %a1.last.976 = load i32, ptr %a1.last.addr.975
  %t977 = load i32, ptr %index_s12460, !range !7
  %t978 = sext i32 %t977 to i64
  %t979 = sext i32 %a1.first.974 to i64
  %elt.offset.980 = sub nsw i64 %t978, %t979  ; index - A'FIRST
  %a.elt.addr.981 = getelementptr inbounds i8, ptr %a.data.971, i64 %elt.offset.980  ; &A (I)
  %a.elt.982 = load i8, ptr %a.elt.addr.981  ; A (I)
  %t983 = add i8 0, 58
  %t984 = icmp eq i8 %a.elt.982, %t983
  %t985 = zext i1 %t984 to i8
  %t986 = icmp ne i8 %t985, 0
  br i1 %t986, label %L365, label %L366  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L365:
  ; [sparrow-valkey.adb:125:19]
  ; ASSIGN Port_From :=
  %t987 = load i32, ptr %index_s12460, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t987, ptr %port_from_s12458  ; assignment
  ; [sparrow-valkey.adb:126:19]
  ; EXIT (innermost loop)
  br label %L363  ; unconditional exit
L366:
  br label %L364
  ; -- END IF
L364:
  br label %L362
L362:
  %Index.at.last.989 = icmp eq i32 %t968, %a1.first.963
  br i1 %Index.at.last.989, label %L363, label %L367  ; -> loop.exit / loop.inc
L367:
  %t990 = sub nsw i32 %t968, 1
  store i32 %t990, ptr %index_s12460
  br label %L361
L363:
  store i32 0, ptr %t991
  %t992 = call ptr @__ada_master_current()
  store ptr %t992, ptr %t993
  br label %L368
L370:
  %t994 = load ptr, ptr %t993
  call void @__ada_master_unwind(ptr %t994)
  br label %L369
L368:
  ; [sparrow-valkey.adb:129:13]
  ; ASSIGN .Host :=
  %t996 = getelementptr i8, ptr %result_s12434, i64 0  ; field
  ; apply To_Str_Unbound (function)
  ; apply Host_Port (symbol)
  %t997 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.998 = load {ptr, ptr}, ptr %t997
  %a.data.999 = extractvalue {ptr, ptr} %fat.998, 0
  %a.bounds.1000 = extractvalue {ptr, ptr} %fat.998, 1
  %a1.first.addr.1001 = getelementptr inbounds i32, ptr %a.bounds.1000, i32 0
  %a1.first.1002 = load i32, ptr %a1.first.addr.1001
  %a1.last.addr.1003 = getelementptr inbounds i32, ptr %a.bounds.1000, i32 1
  %a1.last.1004 = load i32, ptr %a1.last.addr.1003
  %t1006 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.1007 = load {ptr, ptr}, ptr %t1006
  %a.bounds.1008 = extractvalue {ptr, ptr} %fat.1007, 1
  %a1.first.addr.1009 = getelementptr inbounds i32, ptr %a.bounds.1008, i32 0
  %a1.first.1010 = load i32, ptr %a1.first.addr.1009
  ; [sparrow-valkey.adb:130:47]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t1011 = load i32, ptr %port_from_s12458, !range !8
  %t1012 = add i32 0, 0
  %t1013 = icmp eq i32 %t1011, %t1012
  %t1014 = zext i1 %t1013 to i8
  %t1015 = icmp ne i8 %t1014, 0
  br i1 %t1015, label %L373, label %L374  ; IF expression condition
L373:
  %t1017 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.1018 = load {ptr, ptr}, ptr %t1017
  %a.bounds.1019 = extractvalue {ptr, ptr} %fat.1018, 1
  %a1.last.addr.1020 = getelementptr inbounds i32, ptr %a.bounds.1019, i32 1
  %a1.last.1021 = load i32, ptr %a1.last.addr.1020
  br label %L375
L375:
  br label %L372
L374:
  %t1022 = load i32, ptr %port_from_s12458, !range !8
  %t1023 = add i32 0, 1
  %t1025 = sub nsw i32 %t1022, %t1023  ; wrapping here is erroneous or impossible
  br label %L376
L376:
  br label %L372
L372:
  %t1026 = phi i32 [ %a1.last.1021, %L375 ], [ %t1025, %L376 ]
  %t1027 = icmp slt i32 %a1.first.1010, %a1.first.1002
  %t1028 = icmp sgt i32 %a1.first.1010, %a1.last.1004
  %t1029 = or i1 %t1027, %t1028
  %t1030 = icmp slt i32 %t1026, %a1.first.1002
  %t1031 = or i1 %t1029, %t1030
  %t1032 = icmp sgt i32 %t1026, %a1.last.1004
  %t1033 = or i1 %t1031, %t1032
  %t1034 = icmp sle i32 %a1.first.1010, %t1026
  %t1035 = and i1 %t1033, %t1034
  br i1 %t1035, label %L377, label %L378, !prof !0
L377:
  %t1036 = ptrtoint ptr @__exc.constraint_error to i64
  %t1037 = inttoptr i64 %t1036 to ptr
  store ptr %t1037, ptr @__current_exception  ; slice bound outside array
  %t1038 = load ptr, ptr @__pending_detail
  store ptr %t1038, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L370
L378:
  %t1039 = sub i32 %a1.first.1010, %a1.first.1002
  %slice.data.1040 = getelementptr inbounds [1 x i8], ptr %a.data.999, i32 %t1039  ; &A (slice'FIRST)
  %a1.first.addr.1042 = getelementptr inbounds i32, ptr %a.bounds.slot.1041, i32 0
  store i32 %a1.first.1010, ptr %a1.first.addr.1042
  %a1.last.addr.1043 = getelementptr inbounds i32, ptr %a.bounds.slot.1041, i32 1
  store i32 %t1026, ptr %a1.last.addr.1043
  %fat.data.1044 = insertvalue {ptr, ptr} undef, ptr %slice.data.1040, 0
  %fat.1045 = insertvalue {ptr, ptr} %fat.data.1044, ptr %a.bounds.slot.1041, 1
  %t1046 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.1045)
          to label %L379 unwind label %L371
L379:
  store ptr %t1046, ptr %t1047
  store i32 1, ptr %t991
  %t1049 = call ptr @__ada_master_current()
  store ptr %t1049, ptr %t1050
  br label %L380
L382:
  %t1051 = load ptr, ptr %t1050
  call void @__ada_master_unwind(ptr %t1051)
  br label %L381
L380:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t996)
          to label %L384 unwind label %L383
L384:
  call void @llvm.memcpy.p0.p0.i64(ptr %t996, ptr %t1046, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t996)
          to label %L385 unwind label %L383
L385:
  br label %L386
L383:
  %t1052 = landingpad { ptr, i32 }
          cleanup
  br label %L382
L381:
  store i8 1, ptr @__finalize_failed
  br label %L386
L386:
  %t1053 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1054 = icmp ne i8 %t1053, 0
  br i1 %t1054, label %L387, label %L388, !prof !0
L387:
  %t1055 = ptrtoint ptr @__exc.program_error to i64
  %t1056 = inttoptr i64 %t1055 to ptr
  store ptr %t1056, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t1057 = load ptr, ptr @__pending_detail
  store ptr %t1057, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L370
L388:
  br label %L389
L371:
  %t1058 = landingpad { ptr, i32 }
          cleanup
  br label %L370
L369:
  %t1059 = call i64 @__ada_current_exception()
  %t1060 = load ptr, ptr @__reported_detail
  %t1061 = call ptr @__ada_master_current()
  store ptr %t1061, ptr %t1062
  br label %L390
L392:
  %t1063 = load ptr, ptr %t1062
  call void @__ada_master_unwind(ptr %t1063)
  br label %L391
L390:
  br label %L394
L394:
  %t1064 = load i32, ptr %t991
  switch i32 %t1064, label %L395 [ i32 1, label %L396 ]
L396:
  store i32 0, ptr %t991
  %t1065 = load ptr, ptr %t1047
  %t1066 = icmp ne ptr %t1065, null
  br i1 %t1066, label %L397, label %L394
L397:
  store ptr null, ptr %t1047
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t1065)
          to label %L398 unwind label %L393
L398:
  br label %L394
L393:
  %t1067 = landingpad { ptr, i32 }
          cleanup
  br label %L392
L391:
  store i8 1, ptr @__finalize_failed
  br label %L394
L395:
  %t1068 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1069 = icmp ne i8 %t1068, 0
  br i1 %t1069, label %L399, label %L400, !prof !0
L399:
  %t1070 = ptrtoint ptr @__exc.program_error to i64
  %t1071 = inttoptr i64 %t1070 to ptr
  store ptr %t1071, ptr @__current_exception  ; a Finalize propagated an exception
  %t1072 = load ptr, ptr @__pending_detail
  store ptr %t1072, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L272
L400:
  store ptr %t1060, ptr @__pending_detail  ; its message goes on too
  %t1073 = inttoptr i64 %t1059 to ptr
  store ptr %t1073, ptr @__current_exception  ; propagates after finalization
  %t1074 = load ptr, ptr @__pending_detail
  store ptr %t1074, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L272
L389:
  %t1075 = call ptr @__ada_master_current()
  store ptr %t1075, ptr %t1076
  br label %L401
L403:
  %t1077 = load ptr, ptr %t1076
  call void @__ada_master_unwind(ptr %t1077)
  br label %L402
L401:
  br label %L405
L405:
  %t1078 = load i32, ptr %t991
  switch i32 %t1078, label %L406 [ i32 1, label %L407 ]
L407:
  store i32 0, ptr %t991
  %t1079 = load ptr, ptr %t1047
  %t1080 = icmp ne ptr %t1079, null
  br i1 %t1080, label %L408, label %L405
L408:
  store ptr null, ptr %t1047
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t1079)
          to label %L409 unwind label %L404
L409:
  br label %L405
L404:
  %t1081 = landingpad { ptr, i32 }
          cleanup
  br label %L403
L402:
  store i8 1, ptr @__finalize_failed
  br label %L405
L406:
  %t1082 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1083 = icmp ne i8 %t1082, 0
  br i1 %t1083, label %L410, label %L411, !prof !0
L410:
  %t1084 = ptrtoint ptr @__exc.program_error to i64
  %t1085 = inttoptr i64 %t1084 to ptr
  store ptr %t1085, ptr @__current_exception  ; a Finalize propagated an exception
  %t1086 = load ptr, ptr @__pending_detail
  store ptr %t1086, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L272
L411:
  br label %L274
  ; -- END IF
L274:
  br label %L412
L273:
  %t1087 = landingpad { ptr, i32 }
          cleanup
  br label %L272
L271:
  br label %L32  ; reraise into the enclosing frame
L412:
  ; [sparrow-valkey.adb:132:10]
  ; IF statement
  ; -- evaluate condition
  %t1088 = load i32, ptr %port_from_s12458, !range !8
  %t1089 = add i32 0, 0
  %t1090 = icmp ne i32 %t1088, %t1089
  %t1091 = zext i1 %t1090 to i8
  %t1092 = icmp ne i8 %t1091, 0
  br i1 %t1092, label %L414, label %L415  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L414:
  ; [sparrow-valkey.adb:133:13]
  ; ASSIGN .Port :=
  %t1094 = getelementptr i8, ptr %result_s12434, i64 24  ; field
  ; apply Port_Number (type conversion)
  ; apply Whole (function)
  ; apply Host_Port (symbol)
  %t1095 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.1096 = load {ptr, ptr}, ptr %t1095
  %a.data.1097 = extractvalue {ptr, ptr} %fat.1096, 0
  %a.bounds.1098 = extractvalue {ptr, ptr} %fat.1096, 1
  %a1.first.addr.1099 = getelementptr inbounds i32, ptr %a.bounds.1098, i32 0
  %a1.first.1100 = load i32, ptr %a1.first.addr.1099
  %a1.last.addr.1101 = getelementptr inbounds i32, ptr %a.bounds.1098, i32 1
  %a1.last.1102 = load i32, ptr %a1.last.addr.1101
  %t1103 = load i32, ptr %port_from_s12458, !range !8
  %t1104 = add i32 0, 1
  %t1106 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1103, i32 %t1104)
  %t1107 = extractvalue {i32, i1} %t1106, 0
  %t1108 = extractvalue {i32, i1} %t1106, 1
  br i1 %t1108, label %L416, label %L417, !prof !0
L416:
  %t1109 = ptrtoint ptr @__exc.constraint_error to i64
  %t1110 = inttoptr i64 %t1109 to ptr
  store ptr %t1110, ptr @__current_exception  ; arithmetic overflow
  %t1111 = load ptr, ptr @__pending_detail
  store ptr %t1111, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L417:
  %t1113 = load ptr, ptr %host_port__renamed_addr_s12456  ; renamed address
  %fat.1114 = load {ptr, ptr}, ptr %t1113
  %a.bounds.1115 = extractvalue {ptr, ptr} %fat.1114, 1
  %a1.last.addr.1116 = getelementptr inbounds i32, ptr %a.bounds.1115, i32 1
  %a1.last.1117 = load i32, ptr %a1.last.addr.1116
  %t1118 = icmp slt i32 %t1107, %a1.first.1100
  %t1119 = icmp sgt i32 %t1107, %a1.last.1102
  %t1120 = or i1 %t1118, %t1119
  %t1121 = icmp slt i32 %a1.last.1117, %a1.first.1100
  %t1122 = or i1 %t1120, %t1121
  %t1123 = icmp sgt i32 %a1.last.1117, %a1.last.1102
  %t1124 = or i1 %t1122, %t1123
  %t1125 = icmp sle i32 %t1107, %a1.last.1117
  %t1126 = and i1 %t1124, %t1125
  br i1 %t1126, label %L418, label %L419, !prof !0
L418:
  %t1127 = ptrtoint ptr @__exc.constraint_error to i64
  %t1128 = inttoptr i64 %t1127 to ptr
  store ptr %t1128, ptr @__current_exception  ; slice bound outside array
  %t1129 = load ptr, ptr @__pending_detail
  store ptr %t1129, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L419:
  %t1130 = sub i32 %t1107, %a1.first.1100
  %slice.data.1131 = getelementptr inbounds [1 x i8], ptr %a.data.1097, i32 %t1130  ; &A (slice'FIRST)
  %a1.first.addr.1133 = getelementptr inbounds i32, ptr %a.bounds.slot.1132, i32 0
  store i32 %t1107, ptr %a1.first.addr.1133
  %a1.last.addr.1134 = getelementptr inbounds i32, ptr %a.bounds.slot.1132, i32 1
  store i32 %a1.last.1117, ptr %a1.last.addr.1134
  %fat.data.1135 = insertvalue {ptr, ptr} undef, ptr %slice.data.1131, 0
  %fat.1136 = insertvalue {ptr, ptr} %fat.data.1135, ptr %a.bounds.slot.1132, 1
  %t1137 = add i32 0, 65535
  %t1140 = icmp sge i32 %t1137, 0
  %t1141 = icmp sle i32 %t1137, 2147483647
  %t1142 = and i1 %t1140, %t1141
  br i1 %t1142, label %L421, label %L420, !prof !1
L420:
  %t1143 = ptrtoint ptr @__exc.constraint_error to i64
  %t1144 = inttoptr i64 %t1143 to ptr
  store ptr %t1144, ptr @__current_exception  ; bound check
  %t1145 = load ptr, ptr @__pending_detail
  store ptr %t1145, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L421:
  %t1146 = invoke i32 @whole_s12442(ptr %__frame_base, {ptr, ptr} %fat.1136, i32 %t1137)
          to label %L422 unwind label %L33
L422:
  %t1149 = icmp sge i32 %t1146, 0
  %t1150 = icmp sle i32 %t1146, 65535
  %t1151 = and i1 %t1149, %t1150
  br i1 %t1151, label %L424, label %L423, !prof !1
L423:
  %t1152 = ptrtoint ptr @__exc.constraint_error to i64
  %t1153 = inttoptr i64 %t1152 to ptr
  store ptr %t1153, ptr @__current_exception  ; bound check
  %t1154 = load ptr, ptr @__pending_detail
  store ptr %t1154, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L424:
  ; bound check omitted: the operands confine the value to Port_Number
  store i32 %t1146, ptr %t1094  ; assignment
  br label %L413
L415:
  br label %L413
  ; -- END IF
L413:
  %ss.mark.held.1155 = load { ptr, i64, i64 }, ptr %ss.mark.652
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1155)  ; secondary stack master left
  ; [sparrow-valkey.adb:137:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t1157 = getelementptr i8, ptr %result_s12434, i64 0  ; field
  %t1158 = invoke i32 @sparrow__strings__length_s4131204560(ptr %t1157)
          to label %L426 unwind label %L33
L426:
  %t1159 = add i32 0, 1
  %t1160 = add i32 0, 255
  %t1161 = icmp sge i32 %t1158, %t1159
  %t1162 = icmp sle i32 %t1158, %t1160
  %t1163 = and i1 %t1161, %t1162
  %t1164 = xor i1 %t1163, 1
  %t1165 = zext i1 %t1164 to i8
  %t1166 = icmp ne i8 %t1165, 0
  br label %Lorelse_check429
Lorelse_check429:
  br i1 %t1166, label %Lorelse_done428, label %Lorelse_right427
Lorelse_right427:
  %t1168 = getelementptr i8, ptr %result_s12434, i64 24  ; field
  %t1169 = load i32, ptr %t1168  ; .Port
  %t1170 = add i32 0, 0
  %t1171 = icmp eq i32 %t1169, %t1170
  %t1172 = zext i1 %t1171 to i8
  %t1173 = icmp ne i8 %t1172, 0
  br label %Lorelse_merge430
Lorelse_merge430:
  br label %Lorelse_done428
Lorelse_done428:
  %t1174 = phi i1 [ true, %Lorelse_check429 ], [ %t1173, %Lorelse_merge430 ]
  %t1175 = zext i1 %t1174 to i8
  %t1176 = icmp ne i8 %t1175, 0
  br i1 %t1176, label %L431, label %L432  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L431:
  ; [sparrow-valkey.adb:138:10]
  ; RAISE constraint_error
  %t1177 = getelementptr [37 x i8], ptr @.str10, i64 0, i64 0
  store ptr %t1177, ptr @__pending_detail  ; the next raise's message
  %t1178 = ptrtoint ptr @__exc.constraint_error to i64
  %t1179 = inttoptr i64 %t1178 to ptr
  store ptr %t1179, ptr @__current_exception  ; raise statement
  %t1180 = load ptr, ptr @__pending_detail
  store ptr %t1180, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L432:
  br label %L425
  ; -- END IF
L425:
  ; [sparrow-valkey.adb:140:7]
  ; RETURN from Server_At
  %t1181 = invoke ptr @__ada_sec_stack_alloc(i64 109)  ; the result, built where it is returned
          to label %L433 unwind label %L33
L433:
  call void @llvm.memcpy.p0.p0.i64(ptr %t1181, ptr %result_s12434, i64 109, i1 false)  ; record return copy
  %t1184 = call ptr @__ada_master_current()
  store ptr %t1184, ptr %t1185
  br label %L434
L436:
  %t1186 = load ptr, ptr %t1185
  call void @__ada_master_unwind(ptr %t1186)
  br label %L435
L434:
  br label %L438
L438:
  %t1187 = load i32, ptr %t5
  switch i32 %t1187, label %L439 [ i32 1, label %L440 ]
L440:
  store i32 0, ptr %t5
  br label %L438
L435:
  store i8 1, ptr @__finalize_failed
  br label %L438
L439:
  %t1188 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1189 = icmp ne i8 %t1188, 0
  br i1 %t1189, label %L441, label %L442, !prof !0
L441:
  %t1190 = ptrtoint ptr @__exc.program_error to i64
  %t1191 = inttoptr i64 %t1190 to ptr
  store ptr %t1191, ptr @__current_exception  ; a Finalize propagated an exception
  %t1192 = load ptr, ptr @__pending_detail
  store ptr %t1192, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L32
L442:
  ret ptr %t1181
L33:
  %t1193 = landingpad { ptr, i32 }
          cleanup
  br label %L32
L31:
  %t1194 = call i64 @__ada_current_exception()
  %t1195 = load ptr, ptr @__reported_detail
  %t1196 = call ptr @__ada_master_current()
  store ptr %t1196, ptr %t1197
  br label %L444
L446:
  %t1198 = load ptr, ptr %t1197
  call void @__ada_master_unwind(ptr %t1198)
  br label %L445
L444:
  br label %L448
L448:
  %t1199 = load i32, ptr %t5
  switch i32 %t1199, label %L449 [ i32 1, label %L450 ]
L450:
  store i32 0, ptr %t5
  invoke void @sparrow__valkey__server.finalize(ptr %result_s12434)
          to label %L451 unwind label %L447
L451:
  br label %L448
L447:
  %t1202 = landingpad { ptr, i32 }
          cleanup
  br label %L446
L445:
  store i8 1, ptr @__finalize_failed
  br label %L448
L449:
  %t1203 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1204 = icmp ne i8 %t1203, 0
  br i1 %t1204, label %L452, label %L453, !prof !0
L452:
  br label %L454
L454:
  %t1205 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t1205)  ; a Finalize propagated an exception
  unreachable
L453:
  store ptr %t1195, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t1194)  ; propagates after finalization
  unreachable
L443:
  %t1206 = call ptr @__ada_master_current()
  store ptr %t1206, ptr %t1207
  br label %L455
L457:
  %t1208 = load ptr, ptr %t1207
  call void @__ada_master_unwind(ptr %t1208)
  br label %L456
L455:
  br label %L459
L459:
  %t1209 = load i32, ptr %t5
  switch i32 %t1209, label %L460 [ i32 1, label %L461 ]
L461:
  store i32 0, ptr %t5
  invoke void @sparrow__valkey__server.finalize(ptr %result_s12434)
          to label %L462 unwind label %L458
L462:
  br label %L459
L458:
  %t1212 = landingpad { ptr, i32 }
          cleanup
  br label %L457
L456:
  store i8 1, ptr @__finalize_failed
  br label %L459
L460:
  %t1213 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t1214 = icmp ne i8 %t1213, 0
  br i1 %t1214, label %L463, label %L464, !prof !0
L463:
  br label %L454  ; a Finalize propagated an exception
L464:
  br label %L454  ; missing return
}


; ============================================================
; FUNCTION Whole (nested)
  ; [sparrow-valkey.adb:38:7]
; ============================================================
define internal i32 @whole_s12442(ptr %__parent_frame, {ptr, ptr} %p0, i32 %p1) {
entry:
  %text_s12443 = alloca {ptr, ptr}
  %limit_s12444 = alloca i32
  %value_s12445 = alloca i32
  %digit__component_s12446 = alloca ptr  ; the component this iteration names
  %t31 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12443
  store i32 %p1, ptr %limit_s12444
  ; [sparrow-valkey.adb:39:10]
  ; VAR Value : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %value_s12445
  ; [sparrow-valkey.adb:41:10]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %text_s12443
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
  %t19 = add i32 0, 1
  %t20 = add i32 0, 5
  %t21 = sext i32 %t19 to i64
  %t22 = sext i32 %t20 to i64
  %t23 = icmp sge i64 %t18, %t21
  %t24 = icmp sle i64 %t18, %t22
  %t25 = and i1 %t23, %t24
  %t26 = xor i1 %t25, 1
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L468, label %L469  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L468:
  ; [sparrow-valkey.adb:42:13]
  ; RAISE constraint_error
  %t29 = getelementptr [31 x i8], ptr @.str11, i64 0, i64 0
  store ptr %t29, ptr @__pending_detail  ; the next raise's message
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; raise statement
  unreachable
L469:
  br label %L467
  ; -- END IF
L467:
  ; [sparrow-valkey.adb:44:10]
  ; FOR Digit OF  ... LOOP
  ; -- where the component Digit names lives
  ; -- the array, evaluated once
  %t32 = load {ptr, ptr}, ptr %text_s12443
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t32, 1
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
  %Digit.last = sub i64 %t44, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Digit.none = icmp sle i64 %t44, 0
  br i1 %Digit.none, label %L473, label %L470, !prof !5  ; -> loop.exit / loop.init
L470:
  store i64 0, ptr %t31
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L471
L471:
  %t49 = load i64, ptr %t31
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t49  ; &A (I)
  store ptr %a.elt.addr, ptr %digit__component_s12446  ; the component this iteration names
  ; [sparrow-valkey.adb:45:13]
  ; IF statement
  ; -- evaluate condition
  %t52 = load ptr, ptr %digit__component_s12446  ; renamed address
  %t51 = load i8, ptr %t52
  %t53 = add i8 0, 48
  %t54 = add i8 0, 57
  %t55 = zext i8 %t51 to i32
  %t56 = zext i8 %t53 to i32
  %t57 = zext i8 %t54 to i32
  %t58 = icmp sge i32 %t55, %t56
  %t59 = icmp sle i32 %t55, %t57
  %t60 = and i1 %t58, %t59
  %t61 = xor i1 %t60, 1
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L475, label %L476  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L475:
  ; [sparrow-valkey.adb:46:16]
  ; RAISE constraint_error
  %t64 = getelementptr [31 x i8], ptr @.str12, i64 0, i64 0
  store ptr %t64, ptr @__pending_detail  ; the next raise's message
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t65)  ; raise statement
  unreachable
L476:
  br label %L474
  ; -- END IF
L474:
  ; [sparrow-valkey.adb:48:13]
  ; ASSIGN Value :=
  %t66 = load i32, ptr %value_s12445, !range !8
  %t67 = add i32 0, 10
  %t69 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L477, label %L478, !prof !0
L477:
  br label %L479
L479:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t72)  ; arithmetic overflow
  unreachable
L478:
  %t75 = load ptr, ptr %digit__component_s12446  ; renamed address
  %t74 = load i8, ptr %t75
  %t76 = zext i8 %t74 to i32
  %t78 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L480, label %L481, !prof !0
L480:
  br label %L479  ; arithmetic overflow
L481:
  %t82 = add i8 0, 48
  %t83 = zext i8 %t82 to i32
  %t85 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t79, i32 %t83)
  %t86 = extractvalue {i32, i1} %t85, 0
  %t87 = extractvalue {i32, i1} %t85, 1
  br i1 %t87, label %L482, label %L483, !prof !0
L482:
  br label %L479  ; arithmetic overflow
L483:
  %t91 = icmp sge i32 %t86, 0
  %t92 = icmp sle i32 %t86, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L485, label %L484, !prof !1
L484:
  br label %L479  ; bound check
L485:
  store i32 %t86, ptr %value_s12445  ; assignment
  br label %L472
L472:
  %t94 = icmp eq i64 %t49, %Digit.last
  br i1 %t94, label %L473, label %L486  ; -> loop.exit / loop.inc
L486:
  %t95 = add nsw i64 %t49, 1
  store i64 %t95, ptr %t31
  br label %L471
L473:
  ; [sparrow-valkey.adb:50:10]
  ; IF statement
  ; -- evaluate condition
  %t96 = load i32, ptr %value_s12445, !range !8
  %t97 = load i32, ptr %limit_s12444, !range !8
  %t98 = icmp sgt i32 %t96, %t97
  %t99 = zext i1 %t98 to i8
  %t100 = icmp ne i8 %t99, 0
  br i1 %t100, label %L488, label %L489  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L488:
  ; [sparrow-valkey.adb:51:13]
  ; RAISE constraint_error
  %t101 = getelementptr [40 x i8], ptr @.str13, i64 0, i64 0
  store ptr %t101, ptr @__pending_detail  ; the next raise's message
  %t102 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t102)  ; raise statement
  unreachable
L489:
  br label %L487
  ; -- END IF
L487:
  ; [sparrow-valkey.adb:53:10]
  ; RETURN from Whole
  %t103 = load i32, ptr %value_s12445, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t103
}


; ============================================================
; FUNCTION Decoded (nested)
  ; [sparrow-valkey.adb:26:7]
; ============================================================
define internal {ptr, ptr} @decoded_s12437(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %text_s12438 = alloca {ptr, ptr}
  %into_s12439 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12440 = alloca i32
  %valid_s12441 = alloca i8, align 4
  %t53 = alloca i32  ; copy-in/copy-out temp
  %t56 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.99 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L491, label %L490, !prof !1  ; stack extent probe
L490:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L491
L491:
  store {ptr, ptr} %p0, ptr %text_s12438
  ; [sparrow-valkey.adb:27:10]
  ; VAR Into : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %text_s12438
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
  %t19 = trunc i64 %t17 to i32
  %t22 = icmp slt i32 1, 1
  %t23 = icmp sgt i32 %t19, 2147483647
  %t24 = or i1 %t22, %t23
  %t25 = icmp sle i32 1, %t19
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L492, label %L493, !prof !0
L492:
  br label %L494
L494:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L493:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L495, label %L496, !prof !0
L495:
  br label %L497
L497:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L496:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L499, label %L498, !prof !1  ; stack extent probe
L498:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L499
L499:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %into_s12439
  ; [sparrow-valkey.adb:28:10]
  ; VAR Last : i32
  ; [sparrow-valkey.adb:29:10]
  ; VAR Valid : i8
  ; [sparrow-valkey.adb:31:10]
  ; CALL Percent_Decode
  ; apply Percent_Decode (procedure)
  %t50 = load {ptr, ptr}, ptr %text_s12438
  %t54 = load i32, ptr %last_s12440
  store i32 %t54, ptr %t53  ; copy-in
  %t57 = load i8, ptr %valid_s12441
  store i8 %t57, ptr %t56  ; copy-in
  call void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr} %t50, ptr %into_s12439, ptr %t53, ptr %t56, i8 0)
  %t59 = load i32, ptr %t53  ; copy-out
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L501, label %L500, !prof !1
L500:
  br label %L494  ; bound check
L501:
  store i32 %t59, ptr %last_s12440  ; OUT param copy-back
  %t65 = load i8, ptr %t56  ; copy-out
  %t68 = sext i8 %t65 to i32
  %t69 = icmp sge i32 %t68, 0
  %t70 = icmp sle i32 %t68, 1
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L503, label %L502, !prof !1
L502:
  br label %L494  ; bound check
L503:
  store i8 %t65, ptr %valid_s12441  ; OUT param copy-back
  ; [sparrow-valkey.adb:32:10]
  ; IF statement
  ; -- evaluate condition
  %t72 = load i8, ptr %valid_s12441
  %t74 = icmp ne i8 %t72, 0
  %t75 = xor i1 %t74, 1
  %t73 = zext i1 %t75 to i8
  %t76 = icmp ne i8 %t73, 0
  br i1 %t76, label %L505, label %L506  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L505:
  ; [sparrow-valkey.adb:33:13]
  ; RAISE constraint_error
  %t77 = getelementptr [36 x i8], ptr @.str14, i64 0, i64 0
  store ptr %t77, ptr @__pending_detail  ; the next raise's message
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; raise statement
  unreachable
L506:
  br label %L504
  ; -- END IF
L504:
  ; [sparrow-valkey.adb:35:10]
  ; RETURN from Decoded
  ; apply Into (symbol)
  %t79 = load {ptr, ptr}, ptr %into_s12439
  %a.data = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = add i32 0, 1
  %t87 = load i32, ptr %last_s12440
  %t88 = icmp slt i32 %t86, %a1.first.83
  %t89 = icmp sgt i32 %t86, %a1.last.85
  %t90 = or i1 %t88, %t89
  %t91 = icmp slt i32 %t87, %a1.first.83
  %t92 = or i1 %t90, %t91
  %t93 = icmp sgt i32 %t87, %a1.last.85
  %t94 = or i1 %t92, %t93
  %t95 = icmp sle i32 %t86, %t87
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L507, label %L508, !prof !0
L507:
  br label %L494  ; slice bound outside array
L508:
  %t97 = sub i32 %t86, %a1.first.83
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t97  ; &A (slice'FIRST)
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.slot.99, i32 0
  store i32 %t86, ptr %a1.first.addr.100
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.slot.99, i32 1
  store i32 %t87, ptr %a1.last.addr.101
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr %a.bounds.slot.99, 1
  %a.data.104 = extractvalue {ptr, ptr} %fat.103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %fat.103, 1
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
  %t116 = mul i64 %t115, 1
  %a.block.bytes = add i64 %t116, 8  ; bounds and elements together
  %a.bounds.118 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.119 = getelementptr i8, ptr %a.bounds.118, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.118, ptr %a.bounds.105, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.119, ptr %a.data.104, i64 %t116, i1 false)
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.119, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.118, 1
  ret {ptr, ptr} %fat.121
}


; ============================================================
; FUNCTION Starts (nested)
  ; [sparrow-valkey.adb:23:7]
; ============================================================
define internal i8 @starts_s12435(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %prefix_s12436 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t122 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L510, label %L509, !prof !1  ; stack extent probe
L509:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L510
L510:
  %__frame.url_s12431 = getelementptr i8, ptr %__parent_frame, i64 0
  store {ptr, ptr} %p0, ptr %prefix_s12436
  ; [sparrow-valkey.adb:24:38]
  ; RETURN from Starts
  %t6 = load {ptr, ptr}, ptr %__frame.url_s12431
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
  %t19 = load {ptr, ptr}, ptr %prefix_s12436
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
  br label %Landthen_check513
Landthen_check513:
  br i1 %t33, label %Landthen_right511, label %Landthen_done512
Landthen_right511:
  ; apply Url (symbol)
  %t34 = load {ptr, ptr}, ptr %__frame.url_s12431
  %a.data = extractvalue {ptr, ptr} %t34, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %t34, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t42 = load {ptr, ptr}, ptr %__frame.url_s12431
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %t47 = load {ptr, ptr}, ptr %__frame.url_s12431
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %t52 = load {ptr, ptr}, ptr %prefix_s12436
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %t58 = sext i32 %a1.first.55 to i64
  %t59 = sext i32 %a1.last.57 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t65 = sext i32 %a1.first.50 to i64
  %t66 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t65, i64 %t63)
  %t67 = extractvalue {i64, i1} %t66, 0
  %t68 = extractvalue {i64, i1} %t66, 1
  br i1 %t68, label %L514, label %L515, !prof !0
L514:
  br label %L516
L516:
  %t69 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t69)  ; arithmetic overflow
  unreachable
L515:
  %t70 = add i32 0, 1
  %t72 = sext i32 %t70 to i64
  %t73 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t67, i64 %t72)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L517, label %L518, !prof !0
L517:
  br label %L516  ; arithmetic overflow
L518:
  %t76 = trunc i64 %t74 to i32
  %t77 = icmp slt i32 %a1.first.45, %a1.first.38
  %t78 = icmp sgt i32 %a1.first.45, %a1.last.40
  %t79 = or i1 %t77, %t78
  %t80 = icmp slt i32 %t76, %a1.first.38
  %t81 = or i1 %t79, %t80
  %t82 = icmp sgt i32 %t76, %a1.last.40
  %t83 = or i1 %t81, %t82
  %t84 = icmp sle i32 %a1.first.45, %t76
  %t85 = and i1 %t83, %t84
  br i1 %t85, label %L519, label %L520, !prof !0
L519:
  br label %L516  ; slice bound outside array
L520:
  %t86 = sub i32 %a1.first.45, %a1.first.38
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t86  ; &A (slice'FIRST)
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.45, ptr %a1.first.addr.89
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t76, ptr %a1.last.addr.90
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t93 = load {ptr, ptr}, ptr %prefix_s12436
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
  br i1 %t116, label %L521, label %L522
L521:
  %t123 = call i32 @memcmp (ptr %a.data.117, ptr %a.data.118, i64 %t104)
  %t124 = icmp eq i32 %t123, 0
  store i1 %t124, ptr %t122
  br label %L522
L522:
  %t125 = load i1, ptr %t122
  %t126 = or i1 %t121, %t125
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br label %Landthen_merge523
Landthen_merge523:
  br label %Landthen_done512
Landthen_done512:
  %t129 = phi i1 [ false, %Landthen_check513 ], [ %t128, %Landthen_merge523 ]
  %t130 = zext i1 %t129 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t130
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-valkey.adb:144:4]
; ============================================================
define void @sparrow__valkey__fail_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12463 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %name_s12464 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L525, label %L524, !prof !1  ; stack extent probe
L524:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L525
L525:
  %this_s12462 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12463
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:145:7]
  ; CONST Name : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %this_s12462, i64 438  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %name_s12464  ; the object IS the result
  ; [sparrow-valkey.adb:147:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12462)
  ; [sparrow-valkey.adb:148:7]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t11 = getelementptr [7 x i8], ptr @.str15, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %t14 = load {ptr, ptr}, ptr %name_s12464
  %t15 = getelementptr [2 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd8, 1
  %t18 = load {ptr, ptr}, ptr %message_s12463
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %fat.17, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %fat.17, 0
  %a.bounds.37 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %a.data.42 = extractvalue {ptr, ptr} %t18, 0
  %t43 = sext i32 %a1.first to i64
  %t44 = sext i32 %a1.last to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = sext i32 %a1.first.27 to i64
  %t50 = sext i32 %a1.last.29 to i64
  %t51 = sub i64 %t50, %t49
  %t52 = add i64 %t51, 1
  %t53 = icmp sgt i64 %t49, %t50
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = add i64 %t48, %t54
  %t56 = sext i32 %a1.first.33 to i64
  %t57 = sext i32 %a1.last.35 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = add i64 %t55, %t61
  %t63 = sext i32 %a1.first.39 to i64
  %t64 = sext i32 %a1.last.41 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = add i64 %t62, %t68
  %t70 = icmp eq i64 %t48, 0
  %t71 = select i1 %t70, i32 %a1.first.27, i32 %a1.first  ; result low (null-left → right's low)
  %t72 = icmp eq i64 %t55, 0
  %t73 = select i1 %t72, i32 %a1.first.33, i32 %t71  ; result low (null-left → right's low)
  %t74 = icmp eq i64 %t62, 0
  %t75 = select i1 %t74, i32 %a1.first.39, i32 %t73  ; result low (null-left → right's low)
  %t76 = sext i32 %t75 to i64
  %t77 = add i64 %t76, %t69
  %t78 = sub i64 %t77, 1  ; low + total_len - 1
  %t79 = sext i32 %a1.last.41 to i64
  %t80 = select i1 %t74, i64 %t79, i64 %t78  ; result high (null-left → right's high)
  %t81 = icmp ne i64 %t69, 0
  %t83 = sext i32 2147483647 to i64
  %t84 = icmp sgt i64 %t80, %t83
  %t85 = and i1 %t84, %t81  ; upper-bound check (non-null result)
  br i1 %t85, label %L526, label %L527, !prof !0
L526:
  br label %L528
L528:
  %t86 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t86)  ; catenation result upper bound exceeds index subtype
  unreachable
L527:
  %a.block.bytes = add i64 %t69, 8  ; bounds and elements together
  %a.bounds.88 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.89 = getelementptr i8, ptr %a.bounds.88, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.89, ptr %a.data, i64 %t48, i1 false)
  %t90 = getelementptr i8, ptr %a.data.89, i64 %t48
  call void @llvm.memcpy.p0.p0.i64(ptr %t90, ptr %a.data.30, i64 %t54, i1 false)
  %t91 = add i64 %t48, %t54  ; past operand 2
  %t92 = getelementptr i8, ptr %a.data.89, i64 %t91
  call void @llvm.memcpy.p0.p0.i64(ptr %t92, ptr %a.data.36, i64 %t61, i1 false)
  %t93 = add i64 %t91, %t61  ; past operand 3
  %t94 = getelementptr i8, ptr %a.data.89, i64 %t93
  call void @llvm.memcpy.p0.p0.i64(ptr %t94, ptr %a.data.42, i64 %t68, i1 false)
  %t95 = trunc i64 %t80 to i32
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  store i32 %t75, ptr %a1.first.addr.96
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  store i32 %t95, ptr %a1.last.addr.97
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %a.data.89, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr %a.bounds.88, 1
  %t100 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.99)
  call void @__ada_pend_message({ptr, ptr} %t100)
  %t101 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t101)  ; raise statement
  unreachable
}


; ============================================================
; PROCEDURE Send_Output
  ; [sparrow-valkey.adb:152:4]
; ============================================================
define void @sparrow__valkey__send_output_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %sent_bytes_s12467 = alloca i32
  %ss.mark.9 = alloca { ptr, i64, i64 }
  %ss.mark.19 = alloca { ptr, i64, i64 }
  %ss.mark.21 = alloca { ptr, i64, i64 }
  %pending__renamed_addr_s12468 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t61 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.66 = alloca { ptr, i64, i64 }
  %count_s12470 = alloca i32
  %result_s12471 = alloca i8
  %t73 = alloca i32  ; copy-in/copy-out temp
  %t76 = alloca i8  ; copy-in/copy-out temp
  %t98 = alloca i1  ; membership choices
  %ss.mark.183 = alloca { ptr, i64, i64 }
  %count_s12472 = alloca i32
  %failure_s12473 = alloca [5 x i8], align 8  ; record type
  %t197 = alloca i32  ; copy-in/copy-out temp
  %t219 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L530, label %L529, !prof !1  ; stack extent probe
L529:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L530
L530:
  %this_s12466 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:153:7]
  ; VAR Sent_Bytes : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %sent_bytes_s12467
  ; [sparrow-valkey.adb:155:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L531
  ; -- loop header (L531)
L531:
  %ss.mark.entry.10 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.10, ptr %ss.mark.9
  ; -- WHILE condition
  %t11 = load i32, ptr %sent_bytes_s12467, !range !8
  %t13 = getelementptr i8, ptr %this_s12466, i64 462  ; field
  %t14 = getelementptr i8, ptr %t13, i64 16  ; field
  %t15 = load i32, ptr %t14  ; .Length
  %t16 = icmp slt i32 %t11, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L532, label %L533  ; WHILE cond -> body/exit
  ; -- loop body (L532)
L532:
  %ss.mark.entry.20 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.20, ptr %ss.mark.19
  ; [sparrow-valkey.adb:156:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.22 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.22, ptr %ss.mark.21
  %t24 = getelementptr i8, ptr %this_s12466, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  %t26 = load {ptr, ptr}, ptr %t25  ; .Data
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t33 = icmp eq ptr %a.data, null
  br i1 %t33, label %L534, label %L535, !prof !0
L534:
  br label %L536
L536:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; access check (null dereference)
  unreachable
L535:
  %t35 = load i32, ptr %sent_bytes_s12467, !range !8
  %t36 = add i32 0, 1
  %t38 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t35, i32 %t36)
  %t39 = extractvalue {i32, i1} %t38, 0
  %t40 = extractvalue {i32, i1} %t38, 1
  br i1 %t40, label %L537, label %L538, !prof !0
L537:
  br label %L536  ; arithmetic overflow
L538:
  %t42 = getelementptr i8, ptr %this_s12466, i64 462  ; field
  %t43 = getelementptr i8, ptr %t42, i64 16  ; field
  %t44 = load i32, ptr %t43  ; .Length
  %t45 = icmp slt i32 %t39, %a1.first
  %t46 = icmp sgt i32 %t39, %a1.last
  %t47 = or i1 %t45, %t46
  %t48 = icmp slt i32 %t44, %a1.first
  %t49 = or i1 %t47, %t48
  %t50 = icmp sgt i32 %t44, %a1.last
  %t51 = or i1 %t49, %t50
  %t52 = icmp sle i32 %t39, %t44
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L539, label %L540, !prof !0
L539:
  br label %L536  ; slice bound outside array
L540:
  %t54 = sub i32 %t39, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t54  ; &A (slice'FIRST)
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t39, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t44, ptr %a1.last.addr.58
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t61
  store ptr %t61, ptr %pending__renamed_addr_s12468
  ; [sparrow-valkey.adb:159:13]
  ; IF statement
  ; -- evaluate condition
  %t63 = getelementptr i8, ptr %this_s12466, i64 12  ; field
  %t64 = load i8, ptr %t63  ; .Use_Tls
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L542, label %L543  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L542:
  ; [sparrow-valkey.adb:160:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.67 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.67, ptr %ss.mark.66
  ; [sparrow-valkey.adb:161:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:162:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:164:19]
  ; CALL Send
  ; apply Send (procedure)
  %t69 = getelementptr i8, ptr %this_s12466, i64 226  ; field
  %t70 = load ptr, ptr %pending__renamed_addr_s12468  ; renamed address
  %fat.71 = load {ptr, ptr}, ptr %t70
  %t74 = load i32, ptr %count_s12470
  store i32 %t74, ptr %t73  ; copy-in
  %t77 = load i8, ptr %result_s12471
  store i8 %t77, ptr %t76  ; copy-in
  call void @sparrow__tls__send_s4091191834(ptr %t69, {ptr, ptr} %fat.71, ptr %t73, ptr %t76)
  %t78 = load i32, ptr %t73  ; copy-out
  %t81 = icmp sge i32 %t78, 0
  %t82 = icmp sle i32 %t78, 2147483647
  %t83 = and i1 %t81, %t82
  br i1 %t83, label %L545, label %L544, !prof !1
L544:
  br label %L536  ; bound check
L545:
  store i32 %t78, ptr %count_s12470  ; OUT param copy-back
  %t84 = load i8, ptr %t76  ; copy-out
  %t87 = sext i8 %t84 to i32
  %t88 = icmp sge i32 %t87, 0
  %t89 = icmp sle i32 %t87, 4
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L547, label %L546, !prof !1
L546:
  br label %L536  ; bound check
L547:
  store i8 %t84, ptr %result_s12471  ; OUT param copy-back
  ; [sparrow-valkey.adb:165:19]
  ; IF statement
  ; -- evaluate condition
  %t91 = load i8, ptr %result_s12471
  %t93 = icmp ne i8 %t91, 0
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L549, label %L550  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L549:
  ; [sparrow-valkey.adb:166:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:166:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t97 = load i8, ptr %result_s12471
  store i1 true, ptr %t98
  %t100 = icmp eq i8 %t97, 1
  %t101 = xor i1 %t100, 1
  %t102 = load i1, ptr %t98
  %t103 = and i1 %t102, %t101
  store i1 %t103, ptr %t98
  %t104 = load i1, ptr %t98
  br i1 %t104, label %L553, label %L552  ; try the next choice while none has matched
L553:
  %t106 = icmp eq i8 %t97, 2
  %t107 = xor i1 %t106, 1
  %t108 = load i1, ptr %t98
  %t109 = and i1 %t108, %t107
  store i1 %t109, ptr %t98
  br label %L552
L552:
  %t110 = load i1, ptr %t98
  %t111 = xor i1 %t110, 1
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L554, label %L555  ; IF expression condition
L554:
  %t114 = getelementptr [17 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd9, 1
  br label %L556
L556:
  br label %L551
L555:
  %t117 = getelementptr [16 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd10, 1
  ; apply Last_Failure (function)
  %t121 = getelementptr i8, ptr %this_s12466, i64 226  ; field
  %t122 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t121)
  %a.bounds.123 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %a.data.128 = extractvalue {ptr, ptr} %fat.119, 0
  %a.bounds.129 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %a.data.134 = extractvalue {ptr, ptr} %t122, 0
  %t135 = sext i32 %a1.first.125 to i64
  %t136 = sext i32 %a1.last.127 to i64
  %t137 = sub i64 %t136, %t135
  %t138 = add i64 %t137, 1
  %t139 = icmp sgt i64 %t135, %t136
  %t140 = select i1 %t139, i64 0, i64 %t138
  %t141 = sext i32 %a1.first.131 to i64
  %t142 = sext i32 %a1.last.133 to i64
  %t143 = sub i64 %t142, %t141
  %t144 = add i64 %t143, 1
  %t145 = icmp sgt i64 %t141, %t142
  %t146 = select i1 %t145, i64 0, i64 %t144
  %t147 = add i64 %t140, %t146
  %t148 = icmp eq i64 %t140, 0
  %t149 = select i1 %t148, i32 %a1.first.131, i32 %a1.first.125  ; result low (null-left → right's low)
  %t150 = sext i32 %t149 to i64
  %t151 = add i64 %t150, %t147
  %t152 = sub i64 %t151, 1  ; low + total_len - 1
  %t153 = sext i32 %a1.last.133 to i64
  %t154 = select i1 %t148, i64 %t153, i64 %t152  ; result high (null-left → right's high)
  %t155 = icmp ne i64 %t147, 0
  %t157 = sext i32 2147483647 to i64
  %t158 = icmp sgt i64 %t154, %t157
  %t159 = and i1 %t158, %t155  ; upper-bound check (non-null result)
  br i1 %t159, label %L557, label %L558, !prof !0
L557:
  br label %L536  ; catenation result upper bound exceeds index subtype
L558:
  %a.block.bytes = add i64 %t147, 8  ; bounds and elements together
  %a.bounds.161 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.162 = getelementptr i8, ptr %a.bounds.161, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.162, ptr %a.data.128, i64 %t140, i1 false)
  %t163 = getelementptr i8, ptr %a.data.162, i64 %t140
  call void @llvm.memcpy.p0.p0.i64(ptr %t163, ptr %a.data.134, i64 %t146, i1 false)
  %t164 = trunc i64 %t154 to i32
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  store i32 %t149, ptr %a1.first.addr.165
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  store i32 %t164, ptr %a1.last.addr.166
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.162, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.161, 1
  br label %L559
L559:
  br label %L551
L551:
  %t169 = phi {ptr, ptr} [ %fat.116, %L556 ], [ %fat.168, %L559 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12466, {ptr, ptr} %t169)
  br label %L548
L550:
  br label %L548
  ; -- END IF
L548:
  ; [sparrow-valkey.adb:169:19]
  ; ASSIGN Sent_Bytes :=
  %t170 = load i32, ptr %sent_bytes_s12467, !range !8
  %t171 = load i32, ptr %count_s12470
  %t173 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t170, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L560, label %L561, !prof !0
L560:
  br label %L536  ; arithmetic overflow
L561:
  %t179 = icmp sge i32 %t174, 0
  %t180 = icmp sle i32 %t174, 2147483647
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L563, label %L562, !prof !1
L562:
  br label %L536  ; bound check
L563:
  store i32 %t174, ptr %sent_bytes_s12467  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.66
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L541
L543:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:172:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.184 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.184, ptr %ss.mark.183
  ; [sparrow-valkey.adb:173:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:174:19]
  ; VAR Failure : ptr
  %t185 = getelementptr i8, ptr %failure_s12473, i64 0
  call void @llvm.memset.p0.i64(ptr %t185, i8 0, i64 5, i1 false)  ; cleared
  %t186 = getelementptr i8, ptr %failure_s12473, i64 0
  %t188 = getelementptr i8, ptr %t186, i64 0  ; Kind default
  store i8 0, ptr %t188
  %t189 = add i32 0, 0
  %t190 = getelementptr i8, ptr %t186, i64 1  ; Code default
  store i32 %t189, ptr %t190
  ; [sparrow-valkey.adb:176:19]
  ; CALL Send
  ; apply Send (procedure)
  %t192 = getelementptr i8, ptr %this_s12466, i64 4  ; field
  %t193 = load i64, ptr %t192  ; .Socket
  %t194 = load ptr, ptr %pending__renamed_addr_s12468  ; renamed address
  %fat.195 = load {ptr, ptr}, ptr %t194
  %t198 = load i32, ptr %count_s12472
  store i32 %t198, ptr %t197  ; copy-in
  call void @sparrow__io__sockets__send_s3252951851(i64 %t193, {ptr, ptr} %fat.195, ptr %t197, ptr %failure_s12473)
  %t200 = load i32, ptr %t197  ; copy-out
  store i32 %t200, ptr %count_s12472  ; OUT param copy-back
  ; [sparrow-valkey.adb:177:19]
  ; IF statement
  ; -- evaluate condition
  %t201 = load i32, ptr %count_s12472
  %t202 = add i32 0, 0
  %t203 = icmp slt i32 %t201, %t202
  %t204 = zext i1 %t203 to i8
  %t205 = icmp ne i8 %t204, 0
  br i1 %t205, label %L565, label %L566  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L565:
  ; [sparrow-valkey.adb:178:22]
  ; IF statement
  ; -- evaluate condition
  %t207 = getelementptr i8, ptr %failure_s12473, i64 0  ; field
  %t208 = load i8, ptr %t207  ; .Kind
  %t210 = icmp eq i8 %t208, 2
  %t211 = zext i1 %t210 to i8
  %t212 = icmp ne i8 %t211, 0
  br i1 %t212, label %L568, label %L569  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L568:
  ; [sparrow-valkey.adb:179:25]
  ; ASSIGN Count :=
  %t213 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t213, ptr %count_s12472  ; assignment
  br label %L567
L569:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:181:25]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:181:38]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t217 = getelementptr i8, ptr %failure_s12473, i64 0  ; field
  %t218 = load i8, ptr %t217  ; .Kind
  store i1 true, ptr %t219
  %t221 = icmp eq i8 %t218, 1
  %t222 = xor i1 %t221, 1
  %t223 = load i1, ptr %t219
  %t224 = and i1 %t223, %t222
  store i1 %t224, ptr %t219
  %t225 = load i1, ptr %t219
  br i1 %t225, label %L572, label %L571  ; try the next choice while none has matched
L572:
  %t227 = icmp eq i8 %t218, 5
  %t228 = xor i1 %t227, 1
  %t229 = load i1, ptr %t219
  %t230 = and i1 %t229, %t228
  store i1 %t230, ptr %t219
  br label %L571
L571:
  %t231 = load i1, ptr %t219
  %t232 = xor i1 %t231, 1
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br i1 %t234, label %L573, label %L574  ; IF expression condition
L573:
  %t235 = getelementptr [17 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %t235, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr @.bnd11, 1
  br label %L575
L575:
  br label %L570
L574:
  %t238 = getelementptr [16 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.239 = insertvalue {ptr, ptr} undef, ptr %t238, 0
  %fat.240 = insertvalue {ptr, ptr} %fat.data.239, ptr @.bnd12, 1
  ; apply Message (function)
  %t242 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12473)
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.240, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %a.data.248 = extractvalue {ptr, ptr} %fat.240, 0
  %a.bounds.249 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %a.data.254 = extractvalue {ptr, ptr} %t242, 0
  %t255 = sext i32 %a1.first.245 to i64
  %t256 = sext i32 %a1.last.247 to i64
  %t257 = sub i64 %t256, %t255
  %t258 = add i64 %t257, 1
  %t259 = icmp sgt i64 %t255, %t256
  %t260 = select i1 %t259, i64 0, i64 %t258
  %t261 = sext i32 %a1.first.251 to i64
  %t262 = sext i32 %a1.last.253 to i64
  %t263 = sub i64 %t262, %t261
  %t264 = add i64 %t263, 1
  %t265 = icmp sgt i64 %t261, %t262
  %t266 = select i1 %t265, i64 0, i64 %t264
  %t267 = add i64 %t260, %t266
  %t268 = icmp eq i64 %t260, 0
  %t269 = select i1 %t268, i32 %a1.first.251, i32 %a1.first.245  ; result low (null-left → right's low)
  %t270 = sext i32 %t269 to i64
  %t271 = add i64 %t270, %t267
  %t272 = sub i64 %t271, 1  ; low + total_len - 1
  %t273 = sext i32 %a1.last.253 to i64
  %t274 = select i1 %t268, i64 %t273, i64 %t272  ; result high (null-left → right's high)
  %t275 = icmp ne i64 %t267, 0
  %t277 = sext i32 2147483647 to i64
  %t278 = icmp sgt i64 %t274, %t277
  %t279 = and i1 %t278, %t275  ; upper-bound check (non-null result)
  br i1 %t279, label %L576, label %L577, !prof !0
L576:
  br label %L536  ; catenation result upper bound exceeds index subtype
L577:
  %a.block.bytes.280 = add i64 %t267, 8  ; bounds and elements together
  %a.bounds.281 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.280)
  %a.data.282 = getelementptr i8, ptr %a.bounds.281, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.282, ptr %a.data.248, i64 %t260, i1 false)
  %t283 = getelementptr i8, ptr %a.data.282, i64 %t260
  call void @llvm.memcpy.p0.p0.i64(ptr %t283, ptr %a.data.254, i64 %t266, i1 false)
  %t284 = trunc i64 %t274 to i32
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  store i32 %t269, ptr %a1.first.addr.285
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  store i32 %t284, ptr %a1.last.addr.286
  %fat.data.287 = insertvalue {ptr, ptr} undef, ptr %a.data.282, 0
  %fat.288 = insertvalue {ptr, ptr} %fat.data.287, ptr %a.bounds.281, 1
  br label %L578
L578:
  br label %L570
L570:
  %t289 = phi {ptr, ptr} [ %fat.237, %L575 ], [ %fat.288, %L578 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12466, {ptr, ptr} %t289)
  br label %L567
  ; -- END IF
L567:
  br label %L564
L566:
  br label %L564
  ; -- END IF
L564:
  ; [sparrow-valkey.adb:185:19]
  ; ASSIGN Sent_Bytes :=
  %t290 = load i32, ptr %sent_bytes_s12467, !range !8
  %t291 = load i32, ptr %count_s12472
  %t293 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t290, i32 %t291)
  %t294 = extractvalue {i32, i1} %t293, 0
  %t295 = extractvalue {i32, i1} %t293, 1
  br i1 %t295, label %L579, label %L580, !prof !0
L579:
  br label %L536  ; arithmetic overflow
L580:
  %t299 = icmp sge i32 %t294, 0
  %t300 = icmp sle i32 %t294, 2147483647
  %t301 = and i1 %t299, %t300
  br i1 %t301, label %L582, label %L581, !prof !1
L581:
  br label %L536  ; bound check
L582:
  store i32 %t294, ptr %sent_bytes_s12467  ; assignment
  %ss.mark.held.302 = load { ptr, i64, i64 }, ptr %ss.mark.183
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.302)  ; secondary stack master left
  br label %L541
  ; -- END IF
L541:
  %ss.mark.held.303 = load { ptr, i64, i64 }, ptr %ss.mark.21
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.303)  ; secondary stack master left
  %ss.mark.held.304 = load { ptr, i64, i64 }, ptr %ss.mark.19
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.304)  ; secondary stack master left
  %ss.mark.held.305 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.305)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L531
  ; -- END LOOP (L533)
L533:
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  ; [sparrow-valkey.adb:190:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t308 = getelementptr i8, ptr %this_s12466, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t308)
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Receive_More
  ; [sparrow-valkey.adb:194:4]
; ============================================================
define void @sparrow__valkey__receive_more_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.42 = alloca { ptr, i64, i64 }
  %ss.mark.44 = alloca { ptr, i64, i64 }
  %ss.mark.46 = alloca { ptr, i64, i64 }
  %room__renamed_addr_s12476 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t87 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.92 = alloca { ptr, i64, i64 }
  %count_s12478 = alloca i32
  %result_s12479 = alloca i8
  %t98 = alloca i32  ; copy-in/copy-out temp
  %t101 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.183 = alloca { ptr, i64, i64 }
  %count_s12480 = alloca i32
  %failure_s12481 = alloca [5 x i8], align 8  ; record type
  %t196 = alloca i32  ; copy-in/copy-out temp
  %t234 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L584, label %L583, !prof !1  ; stack extent probe
L583:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L584
L584:
  %this_s12475 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:196:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t8 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t12 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t16 = getelementptr i8, ptr %this_s12475, i64 534  ; field
  %t17 = load i32, ptr %t16  ; .Taken
  %t19 = sub nsw i32 %t14, %t17  ; wrapping here is erroneous or impossible
  %t20 = icmp sgt i32 16384, %t19
  %t9 = select i1 %t20, i32 16384, i32 %t19  ; 'MAX
  %t23 = icmp sge i32 %t9, 0
  %t24 = icmp sle i32 %t9, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L586, label %L585, !prof !1
L585:
  br label %L587
L587:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L586:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t8, i32 %t9)
  ; [sparrow-valkey.adb:197:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t28 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t29 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t28)
  %t31 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t32 = getelementptr i8, ptr %t31, i64 16  ; field
  %t33 = load i32, ptr %t32  ; .Length
  %t34 = icmp eq i32 %t29, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L589, label %L590  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L589:
  ; [sparrow-valkey.adb:198:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t38 = getelementptr [25 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd13, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %fat)
  br label %L588
L590:
  br label %L588
  ; -- END IF
L588:
  ; [sparrow-valkey.adb:200:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L591
  ; -- loop header (L591)
L591:
  %ss.mark.entry.43 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.43, ptr %ss.mark.42
  br label %L592
  ; -- loop body (L592)
L592:
  %ss.mark.entry.45 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.45, ptr %ss.mark.44
  ; [sparrow-valkey.adb:201:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.47 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.47, ptr %ss.mark.46
  %t49 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t50 = getelementptr i8, ptr %t49, i64 0  ; field
  %t51 = load {ptr, ptr}, ptr %t50  ; .Data
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t58 = icmp eq ptr %a.data, null
  br i1 %t58, label %L594, label %L595, !prof !0
L594:
  br label %L587  ; access check (null dereference)
L595:
  %t60 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t61 = getelementptr i8, ptr %t60, i64 16  ; field
  %t62 = load i32, ptr %t61  ; .Length
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L596, label %L597, !prof !0
L596:
  br label %L587  ; arithmetic overflow
L597:
  ; apply Capacity (function)
  %t69 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t70 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %t69)
  %t71 = icmp slt i32 %t66, %a1.first
  %t72 = icmp sgt i32 %t66, %a1.last
  %t73 = or i1 %t71, %t72
  %t74 = icmp slt i32 %t70, %a1.first
  %t75 = or i1 %t73, %t74
  %t76 = icmp sgt i32 %t70, %a1.last
  %t77 = or i1 %t75, %t76
  %t78 = icmp sle i32 %t66, %t70
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L598, label %L599, !prof !0
L598:
  br label %L587  ; slice bound outside array
L599:
  %t80 = sub i32 %t66, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t80  ; &A (slice'FIRST)
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t66, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t70, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.86, ptr %t87
  store ptr %t87, ptr %room__renamed_addr_s12476
  ; [sparrow-valkey.adb:204:13]
  ; IF statement
  ; -- evaluate condition
  %t89 = getelementptr i8, ptr %this_s12475, i64 12  ; field
  %t90 = load i8, ptr %t89  ; .Use_Tls
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L601, label %L602  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L601:
  ; [sparrow-valkey.adb:205:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.93 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.93, ptr %ss.mark.92
  ; [sparrow-valkey.adb:206:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:207:19]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:209:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t95 = getelementptr i8, ptr %this_s12475, i64 226  ; field
  %t96 = load ptr, ptr %room__renamed_addr_s12476  ; renamed address
  %t99 = load i32, ptr %count_s12478
  store i32 %t99, ptr %t98  ; copy-in
  %t102 = load i8, ptr %result_s12479
  store i8 %t102, ptr %t101  ; copy-in
  call void @sparrow__tls__receive_s4091191834(ptr %t95, ptr %t96, ptr %t98, ptr %t101)
  %t103 = load i32, ptr %t98  ; copy-out
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L604, label %L603, !prof !1
L603:
  br label %L587  ; bound check
L604:
  store i32 %t103, ptr %count_s12478  ; OUT param copy-back
  %t109 = load i8, ptr %t101  ; copy-out
  %t112 = sext i8 %t109 to i32
  %t113 = icmp sge i32 %t112, 0
  %t114 = icmp sle i32 %t112, 4
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L606, label %L605, !prof !1
L605:
  br label %L587  ; bound check
L606:
  store i8 %t109, ptr %result_s12479  ; OUT param copy-back
  ; [sparrow-valkey.adb:210:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t116 = load i8, ptr %result_s12479
  ; -- dispatch 4 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t116, label %L607 [ i8 0, label %L608 i8 1, label %L609 i8 2, label %L609 i8 3, label %L610 i8 4, label %L611 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L608)
L608:
  ; [sparrow-valkey.adb:212:25]
  ; CALL Extend
  ; apply Extend (procedure)
  %t118 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t119 = load i32, ptr %count_s12478
  call void @sparrow__buffers__extend_s2906297748(ptr %t118, i32 %t119)
  ; [sparrow-valkey.adb:213:25]
  ; RETURN from Receive_More
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L609)
L609:
  ; [sparrow-valkey.adb:215:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t122 = getelementptr [29 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.123 = insertvalue {ptr, ptr} undef, ptr %t122, 0
  %fat.124 = insertvalue {ptr, ptr} %fat.data.123, ptr @.bnd14, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %fat.124)
  br label %L607
  ; -- alternative #3 body (L610)
L610:
  ; [sparrow-valkey.adb:217:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t126 = getelementptr [32 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd15, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %fat.128)
  br label %L607
  ; -- alternative #4 body (L611)
L611:
  ; [sparrow-valkey.adb:219:25]
  ; CALL Fail
  ; apply Fail (procedure)
  %t130 = getelementptr [18 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd16, 1
  ; apply Last_Failure (function)
  %t134 = getelementptr i8, ptr %this_s12475, i64 226  ; field
  %t135 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t134)
  %a.bounds.136 = extractvalue {ptr, ptr} %fat.132, 1
  %a1.first.addr.137 = getelementptr inbounds i32, ptr %a.bounds.136, i32 0
  %a1.first.138 = load i32, ptr %a1.first.addr.137
  %a1.last.addr.139 = getelementptr inbounds i32, ptr %a.bounds.136, i32 1
  %a1.last.140 = load i32, ptr %a1.last.addr.139
  %a.data.141 = extractvalue {ptr, ptr} %fat.132, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t135, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %a.data.147 = extractvalue {ptr, ptr} %t135, 0
  %t148 = sext i32 %a1.first.138 to i64
  %t149 = sext i32 %a1.last.140 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t154 = sext i32 %a1.first.144 to i64
  %t155 = sext i32 %a1.last.146 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = add i64 %t153, %t159
  %t161 = icmp eq i64 %t153, 0
  %t162 = select i1 %t161, i32 %a1.first.144, i32 %a1.first.138  ; result low (null-left → right's low)
  %t163 = sext i32 %t162 to i64
  %t164 = add i64 %t163, %t160
  %t165 = sub i64 %t164, 1  ; low + total_len - 1
  %t166 = sext i32 %a1.last.146 to i64
  %t167 = select i1 %t161, i64 %t166, i64 %t165  ; result high (null-left → right's high)
  %t168 = icmp ne i64 %t160, 0
  %t170 = sext i32 2147483647 to i64
  %t171 = icmp sgt i64 %t167, %t170
  %t172 = and i1 %t171, %t168  ; upper-bound check (non-null result)
  br i1 %t172, label %L612, label %L613, !prof !0
L612:
  br label %L587  ; catenation result upper bound exceeds index subtype
L613:
  %a.block.bytes = add i64 %t160, 8  ; bounds and elements together
  %a.bounds.174 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.175 = getelementptr i8, ptr %a.bounds.174, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.175, ptr %a.data.141, i64 %t153, i1 false)
  %t176 = getelementptr i8, ptr %a.data.175, i64 %t153
  call void @llvm.memcpy.p0.p0.i64(ptr %t176, ptr %a.data.147, i64 %t159, i1 false)
  %t177 = trunc i64 %t167 to i32
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  store i32 %t162, ptr %a1.first.addr.178
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  store i32 %t177, ptr %a1.last.addr.179
  %fat.data.180 = insertvalue {ptr, ptr} undef, ptr %a.data.175, 0
  %fat.181 = insertvalue {ptr, ptr} %fat.data.180, ptr %a.bounds.174, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %fat.181)
  br label %L607
  ; -- END CASE (L607)
L607:
  %ss.mark.held.182 = load { ptr, i64, i64 }, ptr %ss.mark.92
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.182)  ; secondary stack master left
  br label %L600
L602:
  ; -- ELSE branch
  ; [sparrow-valkey.adb:223:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.184 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.184, ptr %ss.mark.183
  ; [sparrow-valkey.adb:224:19]
  ; VAR Count : i32
  ; [sparrow-valkey.adb:225:19]
  ; VAR Failure : ptr
  %t185 = getelementptr i8, ptr %failure_s12481, i64 0
  call void @llvm.memset.p0.i64(ptr %t185, i8 0, i64 5, i1 false)  ; cleared
  %t186 = getelementptr i8, ptr %failure_s12481, i64 0
  %t188 = getelementptr i8, ptr %t186, i64 0  ; Kind default
  store i8 0, ptr %t188
  %t189 = add i32 0, 0
  %t190 = getelementptr i8, ptr %t186, i64 1  ; Code default
  store i32 %t189, ptr %t190
  ; [sparrow-valkey.adb:227:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t192 = getelementptr i8, ptr %this_s12475, i64 4  ; field
  %t193 = load i64, ptr %t192  ; .Socket
  %t194 = load ptr, ptr %room__renamed_addr_s12476  ; renamed address
  %t197 = load i32, ptr %count_s12480
  store i32 %t197, ptr %t196  ; copy-in
  call void @sparrow__io__sockets__receive_s3252951851(i64 %t193, ptr %t194, ptr %t196, ptr %failure_s12481)
  %t199 = load i32, ptr %t196  ; copy-out
  store i32 %t199, ptr %count_s12480  ; OUT param copy-back
  ; [sparrow-valkey.adb:228:19]
  ; IF statement
  ; -- evaluate condition
  %t200 = load i32, ptr %count_s12480
  %t201 = add i32 0, 0
  %t202 = icmp sgt i32 %t200, %t201
  %t203 = zext i1 %t202 to i8
  %t204 = icmp ne i8 %t203, 0
  br i1 %t204, label %L615, label %L616  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L615:
  ; [sparrow-valkey.adb:229:22]
  ; CALL Extend
  ; apply Extend (procedure)
  %t206 = getelementptr i8, ptr %this_s12475, i64 513  ; field
  %t207 = load i32, ptr %count_s12480
  %t210 = icmp sge i32 %t207, 0
  %t211 = icmp sle i32 %t207, 2147483647
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L618, label %L617, !prof !1
L617:
  br label %L587  ; bound check
L618:
  call void @sparrow__buffers__extend_s2906297748(ptr %t206, i32 %t207)
  ; [sparrow-valkey.adb:230:22]
  ; RETURN from Receive_More
  %ss.mark.held.213 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.213)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:231:19]
L616:
  %t214 = load i32, ptr %count_s12480
  %t215 = add i32 0, 0
  %t216 = icmp eq i32 %t214, %t215
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br i1 %t218, label %L619, label %L620  ; ELSIF cond
L619:
  ; [sparrow-valkey.adb:232:22]
  ; CALL Fail
  ; apply Fail (procedure)
  %t220 = getelementptr [32 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr @.bnd17, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %fat.222)
  br label %L614

  ; -- ELSIF #2
  ; [sparrow-valkey.adb:233:19]
L620:
  %t224 = getelementptr i8, ptr %failure_s12481, i64 0  ; field
  %t225 = load i8, ptr %t224  ; .Kind
  %t227 = icmp ne i8 %t225, 2
  %t228 = zext i1 %t227 to i8
  %t229 = icmp ne i8 %t228, 0
  br i1 %t229, label %L621, label %L622  ; ELSIF cond
L621:
  ; [sparrow-valkey.adb:234:22]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:234:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t232 = getelementptr i8, ptr %failure_s12481, i64 0  ; field
  %t233 = load i8, ptr %t232  ; .Kind
  store i1 true, ptr %t234
  %t236 = icmp eq i8 %t233, 1
  %t237 = xor i1 %t236, 1
  %t238 = load i1, ptr %t234
  %t239 = and i1 %t238, %t237
  store i1 %t239, ptr %t234
  %t240 = load i1, ptr %t234
  br i1 %t240, label %L625, label %L624  ; try the next choice while none has matched
L625:
  %t242 = icmp eq i8 %t233, 5
  %t243 = xor i1 %t242, 1
  %t244 = load i1, ptr %t234
  %t245 = and i1 %t244, %t243
  store i1 %t245, ptr %t234
  br label %L624
L624:
  %t246 = load i1, ptr %t234
  %t247 = xor i1 %t246, 1
  %t248 = zext i1 %t247 to i8
  %t249 = icmp ne i8 %t248, 0
  br i1 %t249, label %L626, label %L627  ; IF expression condition
L626:
  %t250 = getelementptr [29 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.251 = insertvalue {ptr, ptr} undef, ptr %t250, 0
  %fat.252 = insertvalue {ptr, ptr} %fat.data.251, ptr @.bnd18, 1
  br label %L628
L628:
  br label %L623
L627:
  %t253 = getelementptr [18 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %t253, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr @.bnd19, 1
  ; apply Message (function)
  %t257 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12481)
  %a.bounds.258 = extractvalue {ptr, ptr} %fat.255, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %a.data.263 = extractvalue {ptr, ptr} %fat.255, 0
  %a.bounds.264 = extractvalue {ptr, ptr} %t257, 1
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %a.bounds.264, i32 0
  %a1.first.266 = load i32, ptr %a1.first.addr.265
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.264, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %a.data.269 = extractvalue {ptr, ptr} %t257, 0
  %t270 = sext i32 %a1.first.260 to i64
  %t271 = sext i32 %a1.last.262 to i64
  %t272 = sub i64 %t271, %t270
  %t273 = add i64 %t272, 1
  %t274 = icmp sgt i64 %t270, %t271
  %t275 = select i1 %t274, i64 0, i64 %t273
  %t276 = sext i32 %a1.first.266 to i64
  %t277 = sext i32 %a1.last.268 to i64
  %t278 = sub i64 %t277, %t276
  %t279 = add i64 %t278, 1
  %t280 = icmp sgt i64 %t276, %t277
  %t281 = select i1 %t280, i64 0, i64 %t279
  %t282 = add i64 %t275, %t281
  %t283 = icmp eq i64 %t275, 0
  %t284 = select i1 %t283, i32 %a1.first.266, i32 %a1.first.260  ; result low (null-left → right's low)
  %t285 = sext i32 %t284 to i64
  %t286 = add i64 %t285, %t282
  %t287 = sub i64 %t286, 1  ; low + total_len - 1
  %t288 = sext i32 %a1.last.268 to i64
  %t289 = select i1 %t283, i64 %t288, i64 %t287  ; result high (null-left → right's high)
  %t290 = icmp ne i64 %t282, 0
  %t292 = sext i32 2147483647 to i64
  %t293 = icmp sgt i64 %t289, %t292
  %t294 = and i1 %t293, %t290  ; upper-bound check (non-null result)
  br i1 %t294, label %L629, label %L630, !prof !0
L629:
  br label %L587  ; catenation result upper bound exceeds index subtype
L630:
  %a.block.bytes.295 = add i64 %t282, 8  ; bounds and elements together
  %a.bounds.296 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.295)
  %a.data.297 = getelementptr i8, ptr %a.bounds.296, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.297, ptr %a.data.263, i64 %t275, i1 false)
  %t298 = getelementptr i8, ptr %a.data.297, i64 %t275
  call void @llvm.memcpy.p0.p0.i64(ptr %t298, ptr %a.data.269, i64 %t281, i1 false)
  %t299 = trunc i64 %t289 to i32
  %a1.first.addr.300 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  store i32 %t284, ptr %a1.first.addr.300
  %a1.last.addr.301 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  store i32 %t299, ptr %a1.last.addr.301
  %fat.data.302 = insertvalue {ptr, ptr} undef, ptr %a.data.297, 0
  %fat.303 = insertvalue {ptr, ptr} %fat.data.302, ptr %a.bounds.296, 1
  br label %L631
L631:
  br label %L623
L623:
  %t304 = phi {ptr, ptr} [ %fat.252, %L628 ], [ %fat.303, %L631 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12475, {ptr, ptr} %t304)
  br label %L614
L622:
  br label %L614
  ; -- END IF
L614:
  %ss.mark.held.305 = load { ptr, i64, i64 }, ptr %ss.mark.183
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.305)  ; secondary stack master left
  br label %L600
  ; -- END IF
L600:
  %ss.mark.held.306 = load { ptr, i64, i64 }, ptr %ss.mark.46
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.306)  ; secondary stack master left
  %ss.mark.held.307 = load { ptr, i64, i64 }, ptr %ss.mark.44
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.307)  ; secondary stack master left
  %ss.mark.held.308 = load { ptr, i64, i64 }, ptr %ss.mark.42
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.308)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L591
  ; -- END LOOP (L593)
L593:
  %ss.mark.held.309 = load { ptr, i64, i64 }, ptr %ss.mark.42
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.309)  ; secondary stack master left
  %ss.mark.held.310 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.310)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Connect
  ; [sparrow-valkey.adb:247:4]
; ============================================================
define void @sparrow__valkey__connect_s2833065568(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull readonly dereferenceable(109) %p1) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %host_s12484 = alloca {ptr, ptr}
  %addresses_s12485 = alloca [8 x [17 x i8]], align 4
  %t12 = alloca i64  ; element index
  %t21 = alloca [16 x i8]  ; array aggregate
  %found_s12486 = alloca i32
  %failure_s12487 = alloca [5 x i8], align 8  ; record type
  %t41 = alloca i32  ; finalization cursor
  %t43 = alloca ptr
  %t48 = alloca i8
  %symbol__component_s12565 = alloca ptr  ; the component this iteration names
  %t49 = alloca i64  ; which component the iteration is at
  %t229 = alloca ptr  ; anonymous object
  store ptr null, ptr %t229
  %t232 = alloca ptr
  %t244 = alloca ptr
  %t254 = alloca ptr
  %t266 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t268 = alloca i32  ; copy-in/copy-out temp
  %address__component_s12490 = alloca ptr  ; the component this iteration names
  %t355 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t401 = alloca i64  ; copy-in/copy-out temp
  %ss.mark.612 = alloca { ptr, i64, i64 }
  %ss.mark.614 = alloca { ptr, i64, i64 }
  %ss.mark.616 = alloca { ptr, i64, i64 }
  %result_s12492 = alloca i8
  %t621 = alloca i8  ; copy-in/copy-out temp
  %t637 = alloca i1  ; membership choices
  %ss.mark.766 = alloca { ptr, i64, i64 }
  %ss.mark.774 = alloca { ptr, i64, i64 }
  %ss.mark.776 = alloca { ptr, i64, i64 }
  %answer_s12493 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L633, label %L632, !prof !1  ; stack extent probe
L632:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L633
L633:
  %this_s12482 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %where_s12483 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:248:7]
  ; CONST Host : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %where_s12483, i64 0  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %host_s12484  ; the object IS the result
  ; [sparrow-valkey.adb:249:7]
  ; VAR Addresses : ptr
  %t10 = getelementptr i8, ptr %addresses_s12485, i64 0
  call void @llvm.memset.p0.i64(ptr %t10, i8 0, i64 136, i1 false)  ; defaults
  %t14 = icmp uge i64 0, 8
  br i1 %t14, label %L637, label %L634, !prof !5  ; -> loop.exit / loop.init
L634:
  store i64 0, ptr %t12
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L635
L635:
  %t16 = load i64, ptr %t12
  %t17 = mul i64 %t16, 17
  %t18 = getelementptr i8, ptr %t10, i64 %t17
  %t20 = getelementptr i8, ptr %t18, i64 0  ; Family default
  store i8 0, ptr %t20
  call void @llvm.memset.p0.i64(ptr %t21, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t24 = icmp ne i32 1, 1
  br i1 %t24, label %L638, label %L639, !prof !0
L638:
  br label %L640
L640:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; record component array default does not slide
  unreachable
L639:
  %t26 = getelementptr i8, ptr %t18, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t26, ptr %t21, i64 16, i1 false)  ; Raw default memcpy
  br label %L636
L636:
  %t29 = add nuw i64 %t16, 1
  store i64 %t29, ptr %t12
  %t30 = icmp ult i64 %t29, 8
  br i1 %t30, label %L635, label %L637
L637:
  ; [sparrow-valkey.adb:250:7]
  ; VAR Found : i32
  ; [sparrow-valkey.adb:251:7]
  ; VAR Failure : ptr
  %t31 = getelementptr i8, ptr %failure_s12487, i64 0
  call void @llvm.memset.p0.i64(ptr %t31, i8 0, i64 5, i1 false)  ; cleared
  %t32 = getelementptr i8, ptr %failure_s12487, i64 0
  %t34 = getelementptr i8, ptr %t32, i64 0  ; Kind default
  store i8 0, ptr %t34
  %t35 = add i32 0, 0
  %t36 = getelementptr i8, ptr %t32, i64 1  ; Code default
  store i32 %t35, ptr %t36
  ; [sparrow-valkey.adb:253:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Connected (function)
  %t38 = call i8 @sparrow__valkey__is_connected_s3243197883(ptr %this_s12482)
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L642, label %L643  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L642:
  ; [sparrow-valkey.adb:254:10]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12482)
  br label %L641
L643:
  br label %L641
  ; -- END IF
L641:
  store i32 0, ptr %t41
  %t42 = call ptr @__ada_master_current()
  store ptr %t42, ptr %t43
  br label %L644
L646:
  %t44 = load ptr, ptr %t43
  call void @__ada_master_unwind(ptr %t44)
  br label %L645
L644:
  ; [sparrow-valkey.adb:256:7]
  ; ASSIGN .Name :=
  %t46 = getelementptr i8, ptr %this_s12482, i64 438  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-valkey.adb:257:11]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; [sparrow-valkey.adb:257:15]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t48
  ; [sparrow-valkey.adb:257:15]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t50 = load {ptr, ptr}, ptr %host_s12484
  %a.data = extractvalue {ptr, ptr} %t50, 0
  %a.bounds = extractvalue {ptr, ptr} %t50, 1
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
  %Symbol.last = sub i64 %t62, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t62, 0
  br i1 %Symbol.none, label %L654, label %L651, !prof !5  ; -> loop.exit / loop.init
L651:
  store i64 0, ptr %t49
  %iteration.mark.66 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L652
L652:
  %t67 = load i64, ptr %t49
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t67  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12565  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t70 = load ptr, ptr %symbol__component_s12565  ; renamed address
  %t69 = load i8, ptr %t70
  %t71 = add i8 0, 58
  %t72 = icmp eq i8 %t69, %t71
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L656, label %L655  ; the predicate decides / the domain goes on
L656:
  br label %L650
L655:
  br label %L653
L653:
  %t75 = icmp eq i64 %t67, %Symbol.last
  br i1 %t75, label %L654, label %L657  ; -> loop.exit / loop.inc
L657:
  %t76 = add nsw i64 %t67, 1
  store i64 %t76, ptr %t49
  br label %L652
L654:
  br label %L649
  ; -- the predicate decided the value before the domain ran out
L650:
  store i8 1, ptr %t48
  br label %L649
L649:
  %t77 = load i8, ptr %t48
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L658, label %L659  ; IF expression condition
L658:
  %t79 = getelementptr [1 x i8], ptr @.str28, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t79, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd20, 1
  %t82 = load {ptr, ptr}, ptr %host_s12484
  %t83 = getelementptr [1 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.84 = insertvalue {ptr, ptr} undef, ptr %t83, 0
  %fat.85 = insertvalue {ptr, ptr} %fat.data.84, ptr @.bnd21, 1
  %a.bounds.86 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %a.data.91 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %a.data.97 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.98 = extractvalue {ptr, ptr} %fat.85, 1
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %a.data.103 = extractvalue {ptr, ptr} %fat.85, 0
  %t104 = sext i32 %a1.first.88 to i64
  %t105 = sext i32 %a1.last.90 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = sext i32 %a1.first.94 to i64
  %t111 = sext i32 %a1.last.96 to i64
  %t112 = sub i64 %t111, %t110
  %t113 = add i64 %t112, 1
  %t114 = icmp sgt i64 %t110, %t111
  %t115 = select i1 %t114, i64 0, i64 %t113
  %t116 = add i64 %t109, %t115
  %t117 = sext i32 %a1.first.100 to i64
  %t118 = sext i32 %a1.last.102 to i64
  %t119 = sub i64 %t118, %t117
  %t120 = add i64 %t119, 1
  %t121 = icmp sgt i64 %t117, %t118
  %t122 = select i1 %t121, i64 0, i64 %t120
  %t123 = add i64 %t116, %t122
  %t124 = icmp eq i64 %t109, 0
  %t125 = select i1 %t124, i32 %a1.first.94, i32 %a1.first.88  ; result low (null-left → right's low)
  %t126 = icmp eq i64 %t116, 0
  %t127 = select i1 %t126, i32 %a1.first.100, i32 %t125  ; result low (null-left → right's low)
  %t128 = sext i32 %t127 to i64
  %t129 = add i64 %t128, %t123
  %t130 = sub i64 %t129, 1  ; low + total_len - 1
  %t131 = sext i32 %a1.last.102 to i64
  %t132 = select i1 %t126, i64 %t131, i64 %t130  ; result high (null-left → right's high)
  %t133 = icmp ne i64 %t123, 0
  %t135 = sext i32 2147483647 to i64
  %t136 = icmp sgt i64 %t132, %t135
  %t137 = and i1 %t136, %t133  ; upper-bound check (non-null result)
  br i1 %t137, label %L660, label %L661, !prof !0
L660:
  %t138 = ptrtoint ptr @__exc.constraint_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L646
L661:
  %a.block.bytes = add i64 %t123, 8  ; bounds and elements together
  %a.bounds.142 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L662 unwind label %L647
L662:
  %a.data.143 = getelementptr i8, ptr %a.bounds.142, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.143, ptr %a.data.91, i64 %t109, i1 false)
  %t144 = getelementptr i8, ptr %a.data.143, i64 %t109
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr %a.data.97, i64 %t115, i1 false)
  %t145 = add i64 %t109, %t115  ; past operand 2
  %t146 = getelementptr i8, ptr %a.data.143, i64 %t145
  call void @llvm.memcpy.p0.p0.i64(ptr %t146, ptr %a.data.103, i64 %t122, i1 false)
  %t147 = trunc i64 %t132 to i32
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  store i32 %t127, ptr %a1.first.addr.148
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  store i32 %t147, ptr %a1.last.addr.149
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %a.data.143, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.142, 1
  br label %L663
L663:
  br label %L648
L659:
  %t152 = load {ptr, ptr}, ptr %host_s12484
  br label %L664
L664:
  br label %L648
L648:
  %t153 = phi {ptr, ptr} [ %fat.151, %L663 ], [ %t152, %L664 ]
  %t154 = getelementptr [1 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.155 = insertvalue {ptr, ptr} undef, ptr %t154, 0
  %fat.156 = insertvalue {ptr, ptr} %fat.data.155, ptr @.bnd22, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t158 = getelementptr i8, ptr %where_s12483, i64 24  ; field
  %t159 = load i32, ptr %t158  ; .Port
  ; bound check omitted: the operands confine the value to Long
  %t160 = sext i32 %t159 to i64
  %t161 = invoke {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t160)
          to label %L665 unwind label %L647
L665:
  %a.bounds.162 = extractvalue {ptr, ptr} %t153, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %a.data.167 = extractvalue {ptr, ptr} %t153, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %fat.156, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %a.data.173 = extractvalue {ptr, ptr} %fat.156, 0
  %a.bounds.174 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %a.data.179 = extractvalue {ptr, ptr} %t161, 0
  %t180 = sext i32 %a1.first.164 to i64
  %t181 = sext i32 %a1.last.166 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t186 = sext i32 %a1.first.170 to i64
  %t187 = sext i32 %a1.last.172 to i64
  %t188 = sub i64 %t187, %t186
  %t189 = add i64 %t188, 1
  %t190 = icmp sgt i64 %t186, %t187
  %t191 = select i1 %t190, i64 0, i64 %t189
  %t192 = add i64 %t185, %t191
  %t193 = sext i32 %a1.first.176 to i64
  %t194 = sext i32 %a1.last.178 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = add i64 %t192, %t198
  %t200 = icmp eq i64 %t185, 0
  %t201 = select i1 %t200, i32 %a1.first.170, i32 %a1.first.164  ; result low (null-left → right's low)
  %t202 = icmp eq i64 %t192, 0
  %t203 = select i1 %t202, i32 %a1.first.176, i32 %t201  ; result low (null-left → right's low)
  %t204 = sext i32 %t203 to i64
  %t205 = add i64 %t204, %t199
  %t206 = sub i64 %t205, 1  ; low + total_len - 1
  %t207 = sext i32 %a1.last.178 to i64
  %t208 = select i1 %t202, i64 %t207, i64 %t206  ; result high (null-left → right's high)
  %t209 = icmp ne i64 %t199, 0
  %t211 = sext i32 2147483647 to i64
  %t212 = icmp sgt i64 %t208, %t211
  %t213 = and i1 %t212, %t209  ; upper-bound check (non-null result)
  br i1 %t213, label %L666, label %L667, !prof !0
L666:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  %t215 = inttoptr i64 %t214 to ptr
  store ptr %t215, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t216 = load ptr, ptr @__pending_detail
  store ptr %t216, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L646
L667:
  %a.block.bytes.217 = add i64 %t199, 8  ; bounds and elements together
  %a.bounds.218 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.217)
          to label %L668 unwind label %L647
L668:
  %a.data.219 = getelementptr i8, ptr %a.bounds.218, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.219, ptr %a.data.167, i64 %t185, i1 false)
  %t220 = getelementptr i8, ptr %a.data.219, i64 %t185
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.173, i64 %t191, i1 false)
  %t221 = add i64 %t185, %t191  ; past operand 2
  %t222 = getelementptr i8, ptr %a.data.219, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t222, ptr %a.data.179, i64 %t198, i1 false)
  %t223 = trunc i64 %t208 to i32
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  store i32 %t203, ptr %a1.first.addr.224
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  store i32 %t223, ptr %a1.last.addr.225
  %fat.data.226 = insertvalue {ptr, ptr} undef, ptr %a.data.219, 0
  %fat.227 = insertvalue {ptr, ptr} %fat.data.226, ptr %a.bounds.218, 1
  %t228 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.227)
          to label %L669 unwind label %L647
L669:
  store ptr %t228, ptr %t229
  store i32 1, ptr %t41
  %t231 = call ptr @__ada_master_current()
  store ptr %t231, ptr %t232
  br label %L670
L672:
  %t233 = load ptr, ptr %t232
  call void @__ada_master_unwind(ptr %t233)
  br label %L671
L670:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t46)
          to label %L674 unwind label %L673
L674:
  call void @llvm.memcpy.p0.p0.i64(ptr %t46, ptr %t228, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t46)
          to label %L675 unwind label %L673
L675:
  br label %L676
L673:
  %t234 = landingpad { ptr, i32 }
          cleanup
  br label %L672
L671:
  store i8 1, ptr @__finalize_failed
  br label %L676
L676:
  %t235 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L677, label %L678, !prof !0
L677:
  %t237 = ptrtoint ptr @__exc.program_error to i64
  %t238 = inttoptr i64 %t237 to ptr
  store ptr %t238, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t239 = load ptr, ptr @__pending_detail
  store ptr %t239, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L646
L678:
  br label %L679
L647:
  %t240 = landingpad { ptr, i32 }
          cleanup
  br label %L646
L645:
  %t241 = call i64 @__ada_current_exception()
  %t242 = load ptr, ptr @__reported_detail
  %t243 = call ptr @__ada_master_current()
  store ptr %t243, ptr %t244
  br label %L680
L682:
  %t245 = load ptr, ptr %t244
  call void @__ada_master_unwind(ptr %t245)
  br label %L681
L680:
  br label %L684
L684:
  %t246 = load i32, ptr %t41
  switch i32 %t246, label %L685 [ i32 1, label %L686 ]
L686:
  store i32 0, ptr %t41
  %t247 = load ptr, ptr %t229
  %t248 = icmp ne ptr %t247, null
  br i1 %t248, label %L687, label %L684
L687:
  store ptr null, ptr %t229
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t247)
          to label %L688 unwind label %L683
L688:
  br label %L684
L683:
  %t249 = landingpad { ptr, i32 }
          cleanup
  br label %L682
L681:
  store i8 1, ptr @__finalize_failed
  br label %L684
L685:
  %t250 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t251 = icmp ne i8 %t250, 0
  br i1 %t251, label %L689, label %L690, !prof !0
L689:
  br label %L691
L691:
  %t252 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t252)  ; a Finalize propagated an exception
  unreachable
L690:
  store ptr %t242, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t241)  ; propagates after finalization
  unreachable
L679:
  %t253 = call ptr @__ada_master_current()
  store ptr %t253, ptr %t254
  br label %L692
L694:
  %t255 = load ptr, ptr %t254
  call void @__ada_master_unwind(ptr %t255)
  br label %L693
L692:
  br label %L696
L696:
  %t256 = load i32, ptr %t41
  switch i32 %t256, label %L697 [ i32 1, label %L698 ]
L698:
  store i32 0, ptr %t41
  %t257 = load ptr, ptr %t229
  %t258 = icmp ne ptr %t257, null
  br i1 %t258, label %L699, label %L696
L699:
  store ptr null, ptr %t229
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t257)
          to label %L700 unwind label %L695
L700:
  br label %L696
L695:
  %t259 = landingpad { ptr, i32 }
          cleanup
  br label %L694
L693:
  store i8 1, ptr @__finalize_failed
  br label %L696
L697:
  %t260 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t261 = icmp ne i8 %t260, 0
  br i1 %t261, label %L701, label %L702, !prof !0
L701:
  br label %L691  ; a Finalize propagated an exception
L702:
  ; [sparrow-valkey.adb:260:7]
  ; CALL Resolve_All
  ; apply Resolve_All (procedure)
  %t262 = load {ptr, ptr}, ptr %host_s12484
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %addresses_s12485, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd23, 1
  store {ptr, ptr} %fat.265, ptr %t266
  %t269 = load i32, ptr %found_s12486
  store i32 %t269, ptr %t268  ; copy-in
  call void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr} %t262, ptr %t266, ptr %t268)
  %t270 = load i32, ptr %t268  ; copy-out
  %t273 = icmp sge i32 %t270, 0
  %t274 = icmp sle i32 %t270, 2147483647
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L704, label %L703, !prof !1
L703:
  br label %L640  ; bound check
L704:
  store i32 %t270, ptr %found_s12486  ; OUT param copy-back
  ; [sparrow-valkey.adb:261:7]
  ; IF statement
  ; -- evaluate condition
  %t276 = load i32, ptr %found_s12486
  %t277 = add i32 0, 0
  %t278 = icmp eq i32 %t276, %t277
  %t279 = zext i1 %t278 to i8
  %t280 = icmp ne i8 %t279, 0
  br i1 %t280, label %L706, label %L707  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L706:
  ; [sparrow-valkey.adb:262:10]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t281 = getelementptr [7 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.282 = insertvalue {ptr, ptr} undef, ptr %t281, 0
  %fat.283 = insertvalue {ptr, ptr} %fat.data.282, ptr @.bnd24, 1
  ; apply To_Str (function)
  %t285 = getelementptr i8, ptr %this_s12482, i64 438  ; field
  %t286 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t285)
  %t287 = getelementptr [32 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.288 = insertvalue {ptr, ptr} undef, ptr %t287, 0
  %fat.289 = insertvalue {ptr, ptr} %fat.data.288, ptr @.bnd25, 1
  %a.bounds.290 = extractvalue {ptr, ptr} %fat.283, 1
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.290, i32 0
  %a1.first.292 = load i32, ptr %a1.first.addr.291
  %a1.last.addr.293 = getelementptr inbounds i32, ptr %a.bounds.290, i32 1
  %a1.last.294 = load i32, ptr %a1.last.addr.293
  %a.data.295 = extractvalue {ptr, ptr} %fat.283, 0
  %a.bounds.296 = extractvalue {ptr, ptr} %t286, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %a.data.301 = extractvalue {ptr, ptr} %t286, 0
  %a.bounds.302 = extractvalue {ptr, ptr} %fat.289, 1
  %a1.first.addr.303 = getelementptr inbounds i32, ptr %a.bounds.302, i32 0
  %a1.first.304 = load i32, ptr %a1.first.addr.303
  %a1.last.addr.305 = getelementptr inbounds i32, ptr %a.bounds.302, i32 1
  %a1.last.306 = load i32, ptr %a1.last.addr.305
  %a.data.307 = extractvalue {ptr, ptr} %fat.289, 0
  %t308 = sext i32 %a1.first.292 to i64
  %t309 = sext i32 %a1.last.294 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %t314 = sext i32 %a1.first.298 to i64
  %t315 = sext i32 %a1.last.300 to i64
  %t316 = sub i64 %t315, %t314
  %t317 = add i64 %t316, 1
  %t318 = icmp sgt i64 %t314, %t315
  %t319 = select i1 %t318, i64 0, i64 %t317
  %t320 = add i64 %t313, %t319
  %t321 = sext i32 %a1.first.304 to i64
  %t322 = sext i32 %a1.last.306 to i64
  %t323 = sub i64 %t322, %t321
  %t324 = add i64 %t323, 1
  %t325 = icmp sgt i64 %t321, %t322
  %t326 = select i1 %t325, i64 0, i64 %t324
  %t327 = add i64 %t320, %t326
  %t328 = icmp eq i64 %t313, 0
  %t329 = select i1 %t328, i32 %a1.first.298, i32 %a1.first.292  ; result low (null-left → right's low)
  %t330 = icmp eq i64 %t320, 0
  %t331 = select i1 %t330, i32 %a1.first.304, i32 %t329  ; result low (null-left → right's low)
  %t332 = sext i32 %t331 to i64
  %t333 = add i64 %t332, %t327
  %t334 = sub i64 %t333, 1  ; low + total_len - 1
  %t335 = sext i32 %a1.last.306 to i64
  %t336 = select i1 %t330, i64 %t335, i64 %t334  ; result high (null-left → right's high)
  %t337 = icmp ne i64 %t327, 0
  %t339 = sext i32 2147483647 to i64
  %t340 = icmp sgt i64 %t336, %t339
  %t341 = and i1 %t340, %t337  ; upper-bound check (non-null result)
  br i1 %t341, label %L708, label %L709, !prof !0
L708:
  br label %L640  ; catenation result upper bound exceeds index subtype
L709:
  %a.block.bytes.342 = add i64 %t327, 8  ; bounds and elements together
  %a.bounds.343 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.342)
  %a.data.344 = getelementptr i8, ptr %a.bounds.343, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.344, ptr %a.data.295, i64 %t313, i1 false)
  %t345 = getelementptr i8, ptr %a.data.344, i64 %t313
  call void @llvm.memcpy.p0.p0.i64(ptr %t345, ptr %a.data.301, i64 %t319, i1 false)
  %t346 = add i64 %t313, %t319  ; past operand 2
  %t347 = getelementptr i8, ptr %a.data.344, i64 %t346
  call void @llvm.memcpy.p0.p0.i64(ptr %t347, ptr %a.data.307, i64 %t326, i1 false)
  %t348 = trunc i64 %t336 to i32
  %a1.first.addr.349 = getelementptr inbounds i32, ptr %a.bounds.343, i32 0
  store i32 %t331, ptr %a1.first.addr.349
  %a1.last.addr.350 = getelementptr inbounds i32, ptr %a.bounds.343, i32 1
  store i32 %t348, ptr %a1.last.addr.350
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %a.data.344, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr %a.bounds.343, 1
  %t353 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.352)
  call void @__ada_pend_message({ptr, ptr} %t353)
  %t354 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t354)  ; raise statement
  unreachable
L707:
  br label %L705
  ; -- END IF
L705:
  ; [sparrow-valkey.adb:264:7]
  ; FOR Address OF  ... LOOP
  ; -- where the component Address names lives
  ; -- the array, evaluated once
  ; apply Addresses (symbol)
  %t357 = add i32 0, 1
  %t358 = load i32, ptr %found_s12486
  %t361 = icmp slt i32 %t357, 1
  %t362 = icmp sgt i32 %t357, 8
  %t363 = or i1 %t361, %t362
  %t364 = icmp slt i32 %t358, 1
  %t365 = or i1 %t363, %t364
  %t366 = icmp sgt i32 %t358, 8
  %t367 = or i1 %t365, %t366
  %t368 = icmp sle i32 %t357, %t358
  %t369 = and i1 %t367, %t368
  br i1 %t369, label %L710, label %L711, !prof !0
L710:
  br label %L640  ; slice bound outside array
L711:
  %t370 = sub i32 %t357, 1
  %slice.data = getelementptr inbounds [17 x i8], ptr %addresses_s12485, i32 %t370  ; &A (slice'FIRST)
  %a1.first.addr.373 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t357, ptr %a1.first.addr.373
  %a1.last.addr.374 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t358, ptr %a1.last.addr.374
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr %a.bounds.slot, 1
  %a.data.377 = extractvalue {ptr, ptr} %fat.376, 0
  %a.bounds.378 = extractvalue {ptr, ptr} %fat.376, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %t383 = sext i32 %a1.first.380 to i64
  %t384 = sext i32 %a1.last.382 to i64
  %t385 = sub i64 %t384, %t383
  %t386 = add i64 %t385, 1
  %t387 = icmp sgt i64 %t383, %t384
  %t388 = select i1 %t387, i64 0, i64 %t386
  %Address.last = sub i64 %t388, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Address.none = icmp sle i64 %t388, 0
  br i1 %Address.none, label %L715, label %L712, !prof !5  ; -> loop.exit / loop.init
L712:
  store i64 0, ptr %t355
  %iteration.mark.392 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L713
L713:
  %t393 = load i64, ptr %t355
  %a.elt.addr.394 = getelementptr inbounds [17 x i8], ptr %a.data.377, i64 %t393  ; &A (I) (composite component)
  store ptr %a.elt.addr.394, ptr %address__component_s12490  ; the component this iteration names
  ; [sparrow-valkey.adb:265:10]
  ; CALL Connect
  ; apply Connect (procedure)
  %t395 = load ptr, ptr %address__component_s12490  ; renamed address
  %t397 = getelementptr i8, ptr %where_s12483, i64 24  ; field
  %t398 = load i32, ptr %t397  ; .Port
  %t400 = getelementptr i8, ptr %this_s12482, i64 4  ; field
  %t402 = load i64, ptr %t400
  store i64 %t402, ptr %t401  ; copy-in
  ; apply Milliseconds (type conversion)
  %t406 = getelementptr i8, ptr %where_s12483, i64 105  ; field
  %t407 = load i32, ptr %t406  ; .Timeout
  %t408 = add i32 0, 3600000
  %t409 = icmp slt i32 %t407, %t408
  %t404 = select i1 %t409, i32 %t407, i32 %t408  ; 'MIN
  %t410 = sext i32 %t404 to i64
  call void @sparrow__io__sockets__connect_s2480532474(ptr %t395, i32 %t398, ptr %t401, ptr %failure_s12487, i64 %t410)
  %t411 = load i64, ptr %t401  ; copy-out
  %t414 = sext i32 -1 to i64
  %t415 = icmp sge i64 %t411, %t414
  %t416 = icmp sle i64 %t411, 9223372036854775807
  %t417 = and i1 %t415, %t416
  br i1 %t417, label %L717, label %L716, !prof !1
L716:
  br label %L640  ; bound check
L717:
  store i64 %t411, ptr %t400  ; OUT param copy-back
  ; [sparrow-valkey.adb:268:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t419 = getelementptr i8, ptr %this_s12482, i64 4  ; field
  %t420 = load i64, ptr %t419  ; .Socket
  %t422 = icmp ne i64 %t420, -1
  %t423 = zext i1 %t422 to i8
  %t424 = icmp ne i8 %t423, 0
  br i1 %t424, label %L715, label %L718
L718:
  br label %L714
L714:
  %t425 = icmp eq i64 %t393, %Address.last
  br i1 %t425, label %L715, label %L719  ; -> loop.exit / loop.inc
L719:
  %t426 = add nsw i64 %t393, 1
  store i64 %t426, ptr %t355
  br label %L713
L715:
  ; [sparrow-valkey.adb:270:7]
  ; IF statement
  ; -- evaluate condition
  %t428 = getelementptr i8, ptr %this_s12482, i64 4  ; field
  %t429 = load i64, ptr %t428  ; .Socket
  %t431 = icmp eq i64 %t429, -1
  %t432 = zext i1 %t431 to i8
  %t433 = icmp ne i8 %t432, 0
  br i1 %t433, label %L721, label %L722  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L721:
  ; [sparrow-valkey.adb:271:10]
  ; RAISE sparrow__valkey__connection_error
  ; apply To_String (function)
  %t434 = getelementptr [7 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.435 = insertvalue {ptr, ptr} undef, ptr %t434, 0
  %fat.436 = insertvalue {ptr, ptr} %fat.data.435, ptr @.bnd26, 1
  ; apply To_Str (function)
  %t438 = getelementptr i8, ptr %this_s12482, i64 438  ; field
  %t439 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t438)
  %t440 = getelementptr [2 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.441 = insertvalue {ptr, ptr} undef, ptr %t440, 0
  %fat.442 = insertvalue {ptr, ptr} %fat.data.441, ptr @.bnd27, 1
  ; apply Message (function)
  %t444 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12487)
  %a.bounds.445 = extractvalue {ptr, ptr} %fat.436, 1
  %a1.first.addr.446 = getelementptr inbounds i32, ptr %a.bounds.445, i32 0
  %a1.first.447 = load i32, ptr %a1.first.addr.446
  %a1.last.addr.448 = getelementptr inbounds i32, ptr %a.bounds.445, i32 1
  %a1.last.449 = load i32, ptr %a1.last.addr.448
  %a.data.450 = extractvalue {ptr, ptr} %fat.436, 0
  %a.bounds.451 = extractvalue {ptr, ptr} %t439, 1
  %a1.first.addr.452 = getelementptr inbounds i32, ptr %a.bounds.451, i32 0
  %a1.first.453 = load i32, ptr %a1.first.addr.452
  %a1.last.addr.454 = getelementptr inbounds i32, ptr %a.bounds.451, i32 1
  %a1.last.455 = load i32, ptr %a1.last.addr.454
  %a.data.456 = extractvalue {ptr, ptr} %t439, 0
  %a.bounds.457 = extractvalue {ptr, ptr} %fat.442, 1
  %a1.first.addr.458 = getelementptr inbounds i32, ptr %a.bounds.457, i32 0
  %a1.first.459 = load i32, ptr %a1.first.addr.458
  %a1.last.addr.460 = getelementptr inbounds i32, ptr %a.bounds.457, i32 1
  %a1.last.461 = load i32, ptr %a1.last.addr.460
  %a.data.462 = extractvalue {ptr, ptr} %fat.442, 0
  %a.bounds.463 = extractvalue {ptr, ptr} %t444, 1
  %a1.first.addr.464 = getelementptr inbounds i32, ptr %a.bounds.463, i32 0
  %a1.first.465 = load i32, ptr %a1.first.addr.464
  %a1.last.addr.466 = getelementptr inbounds i32, ptr %a.bounds.463, i32 1
  %a1.last.467 = load i32, ptr %a1.last.addr.466
  %a.data.468 = extractvalue {ptr, ptr} %t444, 0
  %t469 = sext i32 %a1.first.447 to i64
  %t470 = sext i32 %a1.last.449 to i64
  %t471 = sub i64 %t470, %t469
  %t472 = add i64 %t471, 1
  %t473 = icmp sgt i64 %t469, %t470
  %t474 = select i1 %t473, i64 0, i64 %t472
  %t475 = sext i32 %a1.first.453 to i64
  %t476 = sext i32 %a1.last.455 to i64
  %t477 = sub i64 %t476, %t475
  %t478 = add i64 %t477, 1
  %t479 = icmp sgt i64 %t475, %t476
  %t480 = select i1 %t479, i64 0, i64 %t478
  %t481 = add i64 %t474, %t480
  %t482 = sext i32 %a1.first.459 to i64
  %t483 = sext i32 %a1.last.461 to i64
  %t484 = sub i64 %t483, %t482
  %t485 = add i64 %t484, 1
  %t486 = icmp sgt i64 %t482, %t483
  %t487 = select i1 %t486, i64 0, i64 %t485
  %t488 = add i64 %t481, %t487
  %t489 = sext i32 %a1.first.465 to i64
  %t490 = sext i32 %a1.last.467 to i64
  %t491 = sub i64 %t490, %t489
  %t492 = add i64 %t491, 1
  %t493 = icmp sgt i64 %t489, %t490
  %t494 = select i1 %t493, i64 0, i64 %t492
  %t495 = add i64 %t488, %t494
  %t496 = icmp eq i64 %t474, 0
  %t497 = select i1 %t496, i32 %a1.first.453, i32 %a1.first.447  ; result low (null-left → right's low)
  %t498 = icmp eq i64 %t481, 0
  %t499 = select i1 %t498, i32 %a1.first.459, i32 %t497  ; result low (null-left → right's low)
  %t500 = icmp eq i64 %t488, 0
  %t501 = select i1 %t500, i32 %a1.first.465, i32 %t499  ; result low (null-left → right's low)
  %t502 = sext i32 %t501 to i64
  %t503 = add i64 %t502, %t495
  %t504 = sub i64 %t503, 1  ; low + total_len - 1
  %t505 = sext i32 %a1.last.467 to i64
  %t506 = select i1 %t500, i64 %t505, i64 %t504  ; result high (null-left → right's high)
  %t507 = icmp ne i64 %t495, 0
  %t509 = sext i32 2147483647 to i64
  %t510 = icmp sgt i64 %t506, %t509
  %t511 = and i1 %t510, %t507  ; upper-bound check (non-null result)
  br i1 %t511, label %L723, label %L724, !prof !0
L723:
  br label %L640  ; catenation result upper bound exceeds index subtype
L724:
  %a.block.bytes.512 = add i64 %t495, 8  ; bounds and elements together
  %a.bounds.513 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.512)
  %a.data.514 = getelementptr i8, ptr %a.bounds.513, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.514, ptr %a.data.450, i64 %t474, i1 false)
  %t515 = getelementptr i8, ptr %a.data.514, i64 %t474
  call void @llvm.memcpy.p0.p0.i64(ptr %t515, ptr %a.data.456, i64 %t480, i1 false)
  %t516 = add i64 %t474, %t480  ; past operand 2
  %t517 = getelementptr i8, ptr %a.data.514, i64 %t516
  call void @llvm.memcpy.p0.p0.i64(ptr %t517, ptr %a.data.462, i64 %t487, i1 false)
  %t518 = add i64 %t516, %t487  ; past operand 3
  %t519 = getelementptr i8, ptr %a.data.514, i64 %t518
  call void @llvm.memcpy.p0.p0.i64(ptr %t519, ptr %a.data.468, i64 %t494, i1 false)
  %t520 = trunc i64 %t506 to i32
  %a1.first.addr.521 = getelementptr inbounds i32, ptr %a.bounds.513, i32 0
  store i32 %t501, ptr %a1.first.addr.521
  %a1.last.addr.522 = getelementptr inbounds i32, ptr %a.bounds.513, i32 1
  store i32 %t520, ptr %a1.last.addr.522
  %fat.data.523 = insertvalue {ptr, ptr} undef, ptr %a.data.514, 0
  %fat.524 = insertvalue {ptr, ptr} %fat.data.523, ptr %a.bounds.513, 1
  %t525 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.524)
  call void @__ada_pend_message({ptr, ptr} %t525)
  %t526 = ptrtoint ptr @__exc.sparrow__valkey__connection_error to i64
  call void @__ada_raise(i64 %t526)  ; raise statement
  unreachable
L722:
  br label %L720
  ; -- END IF
L720:
  ; [sparrow-valkey.adb:274:7]
  ; ASSIGN .Use_Tls :=
  %t528 = getelementptr i8, ptr %this_s12482, i64 12  ; field
  %t530 = getelementptr i8, ptr %where_s12483, i64 80  ; field
  %t531 = load i8, ptr %t530  ; .Use_Tls
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t531, ptr %t528  ; assignment
  ; [sparrow-valkey.adb:275:7]
  ; IF statement
  ; -- evaluate condition
  %t533 = getelementptr i8, ptr %where_s12483, i64 80  ; field
  %t534 = load i8, ptr %t533  ; .Use_Tls
  %t535 = icmp ne i8 %t534, 0
  br i1 %t535, label %L726, label %L727  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L726:
  ; [sparrow-valkey.adb:276:10]
  ; CALL Open_Client
  ; apply Open_Client (procedure)
  %t537 = getelementptr i8, ptr %this_s12482, i64 13  ; field
  ; apply To_Str (function)
  %t539 = getelementptr i8, ptr %where_s12483, i64 81  ; field
  %t540 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t539)
  call void @sparrow__tls__open_client_s2706797692(ptr %t537, i8 0, {ptr, ptr} %t540, i8 0)
  ; [sparrow-valkey.adb:277:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t544 = getelementptr i8, ptr %this_s12482, i64 13  ; field
  %t545 = call i8 @sparrow__tls__is_open_s3542379335(ptr %t544)
  %t547 = icmp ne i8 %t545, 0
  %t548 = xor i1 %t547, 1
  %t546 = zext i1 %t548 to i8
  %t549 = icmp ne i8 %t546, 0
  br i1 %t549, label %L729, label %L730  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L729:
  ; [sparrow-valkey.adb:278:13]
  ; CALL Fail
  ; apply Fail (procedure)
  %t551 = getelementptr [5 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.552 = insertvalue {ptr, ptr} undef, ptr %t551, 0
  %fat.553 = insertvalue {ptr, ptr} %fat.data.552, ptr @.bnd28, 1
  ; apply Last_Failure (function)
  %t555 = getelementptr i8, ptr %this_s12482, i64 13  ; field
  %t556 = call {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr %t555)
  %a.bounds.557 = extractvalue {ptr, ptr} %fat.553, 1
  %a1.first.addr.558 = getelementptr inbounds i32, ptr %a.bounds.557, i32 0
  %a1.first.559 = load i32, ptr %a1.first.addr.558
  %a1.last.addr.560 = getelementptr inbounds i32, ptr %a.bounds.557, i32 1
  %a1.last.561 = load i32, ptr %a1.last.addr.560
  %a.data.562 = extractvalue {ptr, ptr} %fat.553, 0
  %a.bounds.563 = extractvalue {ptr, ptr} %t556, 1
  %a1.first.addr.564 = getelementptr inbounds i32, ptr %a.bounds.563, i32 0
  %a1.first.565 = load i32, ptr %a1.first.addr.564
  %a1.last.addr.566 = getelementptr inbounds i32, ptr %a.bounds.563, i32 1
  %a1.last.567 = load i32, ptr %a1.last.addr.566
  %a.data.568 = extractvalue {ptr, ptr} %t556, 0
  %t569 = sext i32 %a1.first.559 to i64
  %t570 = sext i32 %a1.last.561 to i64
  %t571 = sub i64 %t570, %t569
  %t572 = add i64 %t571, 1
  %t573 = icmp sgt i64 %t569, %t570
  %t574 = select i1 %t573, i64 0, i64 %t572
  %t575 = sext i32 %a1.first.565 to i64
  %t576 = sext i32 %a1.last.567 to i64
  %t577 = sub i64 %t576, %t575
  %t578 = add i64 %t577, 1
  %t579 = icmp sgt i64 %t575, %t576
  %t580 = select i1 %t579, i64 0, i64 %t578
  %t581 = add i64 %t574, %t580
  %t582 = icmp eq i64 %t574, 0
  %t583 = select i1 %t582, i32 %a1.first.565, i32 %a1.first.559  ; result low (null-left → right's low)
  %t584 = sext i32 %t583 to i64
  %t585 = add i64 %t584, %t581
  %t586 = sub i64 %t585, 1  ; low + total_len - 1
  %t587 = sext i32 %a1.last.567 to i64
  %t588 = select i1 %t582, i64 %t587, i64 %t586  ; result high (null-left → right's high)
  %t589 = icmp ne i64 %t581, 0
  %t591 = sext i32 2147483647 to i64
  %t592 = icmp sgt i64 %t588, %t591
  %t593 = and i1 %t592, %t589  ; upper-bound check (non-null result)
  br i1 %t593, label %L731, label %L732, !prof !0
L731:
  br label %L640  ; catenation result upper bound exceeds index subtype
L732:
  %a.block.bytes.594 = add i64 %t581, 8  ; bounds and elements together
  %a.bounds.595 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.594)
  %a.data.596 = getelementptr i8, ptr %a.bounds.595, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.596, ptr %a.data.562, i64 %t574, i1 false)
  %t597 = getelementptr i8, ptr %a.data.596, i64 %t574
  call void @llvm.memcpy.p0.p0.i64(ptr %t597, ptr %a.data.568, i64 %t580, i1 false)
  %t598 = trunc i64 %t588 to i32
  %a1.first.addr.599 = getelementptr inbounds i32, ptr %a.bounds.595, i32 0
  store i32 %t583, ptr %a1.first.addr.599
  %a1.last.addr.600 = getelementptr inbounds i32, ptr %a.bounds.595, i32 1
  store i32 %t598, ptr %a1.last.addr.600
  %fat.data.601 = insertvalue {ptr, ptr} undef, ptr %a.data.596, 0
  %fat.602 = insertvalue {ptr, ptr} %fat.data.601, ptr %a.bounds.595, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12482, {ptr, ptr} %fat.602)
  br label %L728
L730:
  br label %L728
  ; -- END IF
L728:
  ; [sparrow-valkey.adb:280:10]
  ; CALL Start_Client
  ; apply Start_Client (procedure)
  %t604 = getelementptr i8, ptr %this_s12482, i64 226  ; field
  %t606 = getelementptr i8, ptr %this_s12482, i64 13  ; field
  ; apply Socket_Handle (type conversion)
  %t608 = getelementptr i8, ptr %this_s12482, i64 4  ; field
  %t609 = load i64, ptr %t608  ; .Socket
  ; bound check omitted: the operands confine the value to Socket_Handle
  %t610 = load {ptr, ptr}, ptr %host_s12484
  call void @sparrow__tls__start_client_s3993820098(ptr %t604, ptr %t606, i64 %t609, {ptr, ptr} %t610)
  ; [sparrow-valkey.adb:281:10]
  ; LOOP (anonymous)
  %iteration.mark.611 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L733
  ; -- loop header (L733)
L733:
  %ss.mark.entry.613 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.613, ptr %ss.mark.612
  br label %L734
  ; -- loop body (L734)
L734:
  %ss.mark.entry.615 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.615, ptr %ss.mark.614
  ; [sparrow-valkey.adb:282:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.617 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.617, ptr %ss.mark.616
  ; [sparrow-valkey.adb:283:16]
  ; VAR Result : i8
  ; [sparrow-valkey.adb:285:16]
  ; CALL Handshake
  ; apply Handshake (procedure)
  %t619 = getelementptr i8, ptr %this_s12482, i64 226  ; field
  %t622 = load i8, ptr %result_s12492
  store i8 %t622, ptr %t621  ; copy-in
  call void @sparrow__tls__handshake_s2909406275(ptr %t619, ptr %t621)
  %t623 = load i8, ptr %t621  ; copy-out
  %t626 = sext i8 %t623 to i32
  %t627 = icmp sge i32 %t626, 0
  %t628 = icmp sle i32 %t626, 4
  %t629 = and i1 %t627, %t628
  br i1 %t629, label %L737, label %L736, !prof !1
L736:
  br label %L640  ; bound check
L737:
  store i8 %t623, ptr %result_s12492  ; OUT param copy-back
  ; [sparrow-valkey.adb:286:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t630 = load i8, ptr %result_s12492
  %t632 = icmp eq i8 %t630, 0
  %t633 = zext i1 %t632 to i8
  %t634 = icmp ne i8 %t633, 0
  br i1 %t634, label %L739, label %L738
L739:
  br label %L735
L738:
  ; [sparrow-valkey.adb:287:16]
  ; CALL Fail
  ; apply Fail (procedure)
  ; [sparrow-valkey.adb:287:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t636 = load i8, ptr %result_s12492
  store i1 true, ptr %t637
  %t639 = icmp eq i8 %t636, 1
  %t640 = xor i1 %t639, 1
  %t641 = load i1, ptr %t637
  %t642 = and i1 %t641, %t640
  store i1 %t642, ptr %t637
  %t643 = load i1, ptr %t637
  br i1 %t643, label %L742, label %L741  ; try the next choice while none has matched
L742:
  %t645 = icmp eq i8 %t636, 2
  %t646 = xor i1 %t645, 1
  %t647 = load i1, ptr %t637
  %t648 = and i1 %t647, %t646
  store i1 %t648, ptr %t637
  br label %L741
L741:
  %t649 = load i1, ptr %t637
  %t650 = xor i1 %t649, 1
  %t651 = zext i1 %t650 to i8
  %t652 = icmp ne i8 %t651, 0
  br i1 %t652, label %L743, label %L744  ; IF expression condition
L743:
  %t653 = getelementptr [30 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.654 = insertvalue {ptr, ptr} undef, ptr %t653, 0
  %fat.655 = insertvalue {ptr, ptr} %fat.data.654, ptr @.bnd29, 1
  br label %L745
L745:
  br label %L740
L744:
  %t656 = getelementptr [5 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.657 = insertvalue {ptr, ptr} undef, ptr %t656, 0
  %fat.658 = insertvalue {ptr, ptr} %fat.data.657, ptr @.bnd30, 1
  ; apply Last_Failure (function)
  %t660 = getelementptr i8, ptr %this_s12482, i64 226  ; field
  %t661 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t660)
  %a.bounds.662 = extractvalue {ptr, ptr} %fat.658, 1
  %a1.first.addr.663 = getelementptr inbounds i32, ptr %a.bounds.662, i32 0
  %a1.first.664 = load i32, ptr %a1.first.addr.663
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.662, i32 1
  %a1.last.666 = load i32, ptr %a1.last.addr.665
  %a.data.667 = extractvalue {ptr, ptr} %fat.658, 0
  %a.bounds.668 = extractvalue {ptr, ptr} %t661, 1
  %a1.first.addr.669 = getelementptr inbounds i32, ptr %a.bounds.668, i32 0
  %a1.first.670 = load i32, ptr %a1.first.addr.669
  %a1.last.addr.671 = getelementptr inbounds i32, ptr %a.bounds.668, i32 1
  %a1.last.672 = load i32, ptr %a1.last.addr.671
  %a.data.673 = extractvalue {ptr, ptr} %t661, 0
  %t674 = sext i32 %a1.first.664 to i64
  %t675 = sext i32 %a1.last.666 to i64
  %t676 = sub i64 %t675, %t674
  %t677 = add i64 %t676, 1
  %t678 = icmp sgt i64 %t674, %t675
  %t679 = select i1 %t678, i64 0, i64 %t677
  %t680 = sext i32 %a1.first.670 to i64
  %t681 = sext i32 %a1.last.672 to i64
  %t682 = sub i64 %t681, %t680
  %t683 = add i64 %t682, 1
  %t684 = icmp sgt i64 %t680, %t681
  %t685 = select i1 %t684, i64 0, i64 %t683
  %t686 = add i64 %t679, %t685
  %t687 = icmp eq i64 %t679, 0
  %t688 = select i1 %t687, i32 %a1.first.670, i32 %a1.first.664  ; result low (null-left → right's low)
  %t689 = sext i32 %t688 to i64
  %t690 = add i64 %t689, %t686
  %t691 = sub i64 %t690, 1  ; low + total_len - 1
  %t692 = sext i32 %a1.last.672 to i64
  %t693 = select i1 %t687, i64 %t692, i64 %t691  ; result high (null-left → right's high)
  %t694 = icmp ne i64 %t686, 0
  %t696 = sext i32 2147483647 to i64
  %t697 = icmp sgt i64 %t693, %t696
  %t698 = and i1 %t697, %t694  ; upper-bound check (non-null result)
  br i1 %t698, label %L746, label %L747, !prof !0
L746:
  br label %L640  ; catenation result upper bound exceeds index subtype
L747:
  %a.block.bytes.699 = add i64 %t686, 8  ; bounds and elements together
  %a.bounds.700 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.699)
  %a.data.701 = getelementptr i8, ptr %a.bounds.700, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.701, ptr %a.data.667, i64 %t679, i1 false)
  %t702 = getelementptr i8, ptr %a.data.701, i64 %t679
  call void @llvm.memcpy.p0.p0.i64(ptr %t702, ptr %a.data.673, i64 %t685, i1 false)
  %t703 = trunc i64 %t693 to i32
  %a1.first.addr.704 = getelementptr inbounds i32, ptr %a.bounds.700, i32 0
  store i32 %t688, ptr %a1.first.addr.704
  %a1.last.addr.705 = getelementptr inbounds i32, ptr %a.bounds.700, i32 1
  store i32 %t703, ptr %a1.last.addr.705
  %fat.data.706 = insertvalue {ptr, ptr} undef, ptr %a.data.701, 0
  %fat.707 = insertvalue {ptr, ptr} %fat.data.706, ptr %a.bounds.700, 1
  br label %L748
L748:
  br label %L740
L740:
  %t708 = phi {ptr, ptr} [ %fat.655, %L745 ], [ %fat.707, %L748 ]
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12482, {ptr, ptr} %t708)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.616
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.710 = load { ptr, i64, i64 }, ptr %ss.mark.614
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.710)  ; secondary stack master left
  %ss.mark.held.711 = load { ptr, i64, i64 }, ptr %ss.mark.612
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.711)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L733
  ; -- END LOOP (L735)
L735:
  %ss.mark.held.712 = load { ptr, i64, i64 }, ptr %ss.mark.612
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.712)  ; secondary stack master left
  br label %L725
L727:
  br label %L725
  ; -- END IF
L725:
  ; [sparrow-valkey.adb:293:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t714 = getelementptr i8, ptr %where_s12483, i64 52  ; field
  %t715 = call i32 @sparrow__strings__length_s4131204560(ptr %t714)
  %t716 = add i32 0, 0
  %t717 = icmp sgt i32 %t715, %t716
  %t718 = zext i1 %t717 to i8
  %t719 = icmp ne i8 %t718, 0
  br i1 %t719, label %L750, label %L751  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L750:
  ; [sparrow-valkey.adb:294:10]
  ; CALL Start
  ; apply Start (procedure)
  %t721 = getelementptr [4 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.722 = insertvalue {ptr, ptr} undef, ptr %t721, 0
  %fat.723 = insertvalue {ptr, ptr} %fat.data.722, ptr @.bnd31, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12482, {ptr, ptr} %fat.723)
  ; [sparrow-valkey.adb:295:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t725 = getelementptr i8, ptr %where_s12483, i64 28  ; field
  %t726 = call i32 @sparrow__strings__length_s4131204560(ptr %t725)
  %t727 = add i32 0, 0
  %t728 = icmp sgt i32 %t726, %t727
  %t729 = zext i1 %t728 to i8
  %t730 = icmp ne i8 %t729, 0
  br i1 %t730, label %L753, label %L754  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L753:
  ; [sparrow-valkey.adb:296:13]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t733 = getelementptr i8, ptr %where_s12483, i64 28  ; field
  %t734 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t733)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12482, {ptr, ptr} %t734)
  br label %L752
L754:
  br label %L752
  ; -- END IF
L752:
  ; [sparrow-valkey.adb:298:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply To_Str (function)
  %t737 = getelementptr i8, ptr %where_s12483, i64 52  ; field
  %t738 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t737)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12482, {ptr, ptr} %t738)
  br label %L749
L751:
  br label %L749
  ; -- END IF
L749:
  ; [sparrow-valkey.adb:300:7]
  ; IF statement
  ; -- evaluate condition
  %t740 = getelementptr i8, ptr %where_s12483, i64 76  ; field
  %t741 = load i32, ptr %t740  ; .Database
  %t742 = add i32 0, 0
  %t743 = icmp ne i32 %t741, %t742
  %t744 = zext i1 %t743 to i8
  %t745 = icmp ne i8 %t744, 0
  br i1 %t745, label %L756, label %L757  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L756:
  ; [sparrow-valkey.adb:301:10]
  ; CALL Start
  ; apply Start (procedure)
  %t747 = getelementptr [6 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.748 = insertvalue {ptr, ptr} undef, ptr %t747, 0
  %fat.749 = insertvalue {ptr, ptr} %fat.data.748, ptr @.bnd32, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12482, {ptr, ptr} %fat.749)
  ; [sparrow-valkey.adb:302:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t752 = getelementptr i8, ptr %where_s12483, i64 76  ; field
  %t753 = load i32, ptr %t752  ; .Database
  ; bound check omitted: the operands confine the value to Long
  %t754 = sext i32 %t753 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12482, i64 %t754)
  br label %L755
L757:
  br label %L755
  ; -- END IF
L755:
  ; [sparrow-valkey.adb:304:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Replies_Due (function)
  %t756 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %this_s12482)
  %t757 = add i32 0, 0
  %t758 = icmp eq i32 %t756, %t757
  %t759 = zext i1 %t758 to i8
  %t760 = icmp ne i8 %t759, 0
  br i1 %t760, label %L759, label %L760  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L759:
  ; [sparrow-valkey.adb:305:10]
  ; CALL Start
  ; apply Start (procedure)
  %t762 = getelementptr [4 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.763 = insertvalue {ptr, ptr} undef, ptr %t762, 0
  %fat.764 = insertvalue {ptr, ptr} %fat.data.763, ptr @.bnd33, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12482, {ptr, ptr} %fat.764)
  br label %L758
L760:
  br label %L758
  ; -- END IF
L758:
  ; [sparrow-valkey.adb:307:7]
  ; LOOP (anonymous)
  %iteration.mark.765 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L761
  ; -- loop header (L761)
L761:
  %ss.mark.entry.767 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.767, ptr %ss.mark.766
  ; -- WHILE condition
  ; apply Replies_Due (function)
  %t769 = call i32 @sparrow__valkey__replies_due_s4181397617(ptr %this_s12482)
  %t770 = add i32 0, 0
  %t771 = icmp sgt i32 %t769, %t770
  %t772 = zext i1 %t771 to i8
  %t773 = icmp ne i8 %t772, 0
  br i1 %t773, label %L762, label %L763  ; WHILE cond -> body/exit
  ; -- loop body (L762)
L762:
  %ss.mark.entry.775 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.775, ptr %ss.mark.774
  ; [sparrow-valkey.adb:308:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.777 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.777, ptr %ss.mark.776
  ; [sparrow-valkey.adb:309:13]
  ; VAR Answer : ptr
  %t778 = getelementptr i8, ptr %answer_s12493, i64 0
  call void @llvm.memset.p0.i64(ptr %t778, i8 0, i64 22, i1 false)  ; cleared
  %t779 = getelementptr i8, ptr %answer_s12493, i64 0
  %t781 = getelementptr i8, ptr %t779, i64 0  ; Kind default
  store i8 4, ptr %t781
  %t782 = getelementptr i8, ptr %t779, i64 1  ; Item
  %t784 = getelementptr i8, ptr %t782, i64 0  ; Kind default
  store i8 6, ptr %t784
  %t785 = add i32 0, 0
  %t786 = getelementptr i8, ptr %t782, i64 9  ; Number default
  %t787 = sext i32 %t785 to i64
  store i64 %t787, ptr %t786
  %t788 = add i32 0, 1
  %t791 = icmp sge i32 %t788, 1
  %t792 = icmp sle i32 %t788, 2147483647
  %t793 = and i1 %t791, %t792
  br i1 %t793, label %L765, label %L764, !prof !1
L764:
  br label %L640  ; bound check
L765:
  %t794 = getelementptr i8, ptr %t782, i64 17  ; Next default
  store i32 %t788, ptr %t794
  %t795 = getelementptr i8, ptr %t782, i64 1  ; Text
  %t796 = add i32 0, 1
  %t799 = icmp sge i32 %t796, 1
  %t800 = icmp sle i32 %t796, 2147483647
  %t801 = and i1 %t799, %t800
  br i1 %t801, label %L767, label %L766, !prof !1
L766:
  br label %L640  ; bound check
L767:
  %t802 = getelementptr i8, ptr %t795, i64 0  ; First default
  store i32 %t796, ptr %t802
  %t803 = add i32 0, 0
  %t806 = icmp sge i32 %t803, 0
  %t807 = icmp sle i32 %t803, 2147483647
  %t808 = and i1 %t806, %t807
  br i1 %t808, label %L769, label %L768, !prof !1
L768:
  br label %L640  ; bound check
L769:
  %t809 = getelementptr i8, ptr %t795, i64 4  ; Last default
  store i32 %t803, ptr %t809
  ; [sparrow-valkey.adb:311:13]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %this_s12482, ptr %answer_s12493)
  ; [sparrow-valkey.adb:312:13]
  ; IF statement
  ; -- evaluate condition
  %t813 = getelementptr i8, ptr %answer_s12493, i64 0  ; field
  %t814 = load i8, ptr %t813  ; .Kind
  %t816 = icmp eq i8 %t814, 1
  %t817 = zext i1 %t816 to i8
  %t818 = icmp ne i8 %t817, 0
  br i1 %t818, label %L771, label %L772  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L771:
  ; [sparrow-valkey.adb:313:16]
  ; CALL Fail
  ; apply Fail (procedure)
  ; apply Text (function)
  %t822 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12482, ptr %answer_s12493)
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12482, {ptr, ptr} %t822)
  br label %L770
L772:
  br label %L770
  ; -- END IF
L770:
  %ss.mark.held.823 = load { ptr, i64, i64 }, ptr %ss.mark.776
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.823)  ; secondary stack master left
  %ss.mark.held.824 = load { ptr, i64, i64 }, ptr %ss.mark.774
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.824)  ; secondary stack master left
  %ss.mark.held.825 = load { ptr, i64, i64 }, ptr %ss.mark.766
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.825)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L761
  ; -- END LOOP (L763)
L763:
  %ss.mark.held.826 = load { ptr, i64, i64 }, ptr %ss.mark.766
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.826)  ; secondary stack master left
  %ss.mark.held.827 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.827)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-valkey.adb:323:4]
; ============================================================
define void @sparrow__valkey__close_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ignored_s12495 = alloca i8
  %t12 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L774, label %L773, !prof !1  ; stack extent probe
L773:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L774
L774:
  %this_s12494 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:325:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Active (function)
  %t6 = getelementptr i8, ptr %this_s12494, i64 226  ; field
  %t7 = call i8 @sparrow__tls__is_active_s2251480440(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L776, label %L777  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L776:
  ; [sparrow-valkey.adb:326:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey.adb:327:13]
  ; VAR Ignored : i8
  ; [sparrow-valkey.adb:329:13]
  ; CALL Shut_Down
  ; apply Shut_Down (procedure)
  %t10 = getelementptr i8, ptr %this_s12494, i64 226  ; field
  %t13 = load i8, ptr %ignored_s12495
  store i8 %t13, ptr %t12  ; copy-in
  call void @sparrow__tls__shut_down_s2909406275(ptr %t10, ptr %t12)
  %t14 = load i8, ptr %t12  ; copy-out
  %t17 = sext i8 %t14 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 4
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L779, label %L778, !prof !1
L778:
  br label %L780
L780:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L779:
  store i8 %t14, ptr %ignored_s12495  ; OUT param copy-back
  ; [sparrow-valkey.adb:331:10]
  ; CALL Free
  ; apply Free (procedure)
  %t23 = getelementptr i8, ptr %this_s12494, i64 226  ; field
  call void @sparrow__tls__free_s2356184169(ptr %t23)
  br label %L775
L777:
  br label %L775
  ; -- END IF
L775:
  ; [sparrow-valkey.adb:333:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t25 = getelementptr i8, ptr %this_s12494, i64 13  ; field
  %t26 = call i8 @sparrow__tls__is_open_s3542379335(ptr %t25)
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L782, label %L783  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L782:
  ; [sparrow-valkey.adb:334:10]
  ; CALL Close
  ; apply Close (procedure)
  %t29 = getelementptr i8, ptr %this_s12494, i64 13  ; field
  call void @sparrow__tls__close_s4137191494(ptr %t29)
  br label %L781
L783:
  br label %L781
  ; -- END IF
L781:
  ; [sparrow-valkey.adb:336:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = getelementptr i8, ptr %this_s12494, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Socket
  %t34 = icmp ne i64 %t32, -1
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L785, label %L786  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L785:
  ; [sparrow-valkey.adb:337:10]
  ; CALL Close
  ; apply Close (procedure)
  %t38 = getelementptr i8, ptr %this_s12494, i64 4  ; field
  %t39 = load i64, ptr %t38  ; .Socket
  call void @sparrow__io__close_s2769315645(i64 %t39)
  ; [sparrow-valkey.adb:338:10]
  ; ASSIGN .Socket :=
  %t41 = getelementptr i8, ptr %this_s12494, i64 4  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t41  ; assignment
  br label %L784
L786:
  br label %L784
  ; -- END IF
L784:
  ; [sparrow-valkey.adb:340:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t44 = getelementptr i8, ptr %this_s12494, i64 462  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t44)
  ; [sparrow-valkey.adb:341:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t46 = getelementptr i8, ptr %this_s12494, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t46)
  ; [sparrow-valkey.adb:342:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t48 = getelementptr i8, ptr %this_s12494, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t48)
  ; [sparrow-valkey.adb:343:7]
  ; ASSIGN .Argument_Sum :=
  %t50 = getelementptr i8, ptr %this_s12494, i64 504  ; field
  %t51 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t51, ptr %t50  ; assignment
  ; [sparrow-valkey.adb:344:7]
  ; ASSIGN .Building :=
  %t53 = getelementptr i8, ptr %this_s12494, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t53  ; assignment
  ; [sparrow-valkey.adb:345:7]
  ; ASSIGN .Sent :=
  %t56 = getelementptr i8, ptr %this_s12494, i64 509  ; field
  %t57 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t57, ptr %t56  ; assignment
  ; [sparrow-valkey.adb:346:7]
  ; ASSIGN .Taken :=
  %t59 = getelementptr i8, ptr %this_s12494, i64 534  ; field
  %t60 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t60, ptr %t59  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-valkey.adb:349:4]
; ============================================================
define void @sparrow__valkey__finalize_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L788, label %L787, !prof !1  ; stack extent probe
L787:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L788
L788:
  %this_s12496 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:351:7]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__valkey__close_s3557550934(ptr %this_s12496)
  ; [sparrow-valkey.adb:352:7]
  ; CALL Free
  ; apply Free (procedure)
  %t7 = getelementptr i8, ptr %this_s12496, i64 462  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t7)
  ; [sparrow-valkey.adb:353:7]
  ; CALL Free
  ; apply Free (procedure)
  %t9 = getelementptr i8, ptr %this_s12496, i64 483  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t9)
  ; [sparrow-valkey.adb:354:7]
  ; CALL Free
  ; apply Free (procedure)
  %t11 = getelementptr i8, ptr %this_s12496, i64 513  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t11)
  ret void
}


; ============================================================
; PROCEDURE End_Command
  ; [sparrow-valkey.adb:361:4]
; ============================================================
define void @sparrow__valkey__end_command_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L790, label %L789, !prof !1  ; stack extent probe
L789:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L790
L790:
  %this_s12498 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:363:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = getelementptr i8, ptr %this_s12498, i64 508  ; field
  %t9 = load i8, ptr %t8  ; .Building
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L792, label %L793  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L792:
  ; [sparrow-valkey.adb:364:10]
  ; CALL Append
  ; apply Append (procedure)
  %t12 = getelementptr i8, ptr %this_s12498, i64 462  ; field
  ; apply Header (function)
  %t14 = getelementptr i8, ptr %this_s12498, i64 504  ; field
  %t15 = load i32, ptr %t14  ; .Argument_Sum
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L795, label %L794, !prof !1
L794:
  br label %L796
L796:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L795:
  %t22 = call {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %t15)
  call void @sparrow__buffers__append_s3228682939(ptr %t12, {ptr, ptr} %t22)
  ; [sparrow-valkey.adb:365:10]
  ; CALL Append
  ; apply Append (procedure)
  %t24 = getelementptr i8, ptr %this_s12498, i64 462  ; field
  ; apply Content (function)
  %t26 = getelementptr i8, ptr %this_s12498, i64 483  ; field
  %t27 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t26)
  call void @sparrow__buffers__append_s3228682939(ptr %t24, {ptr, ptr} %t27)
  ; [sparrow-valkey.adb:366:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t29 = getelementptr i8, ptr %this_s12498, i64 483  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t29)
  ; [sparrow-valkey.adb:367:10]
  ; ASSIGN .Building :=
  %t31 = getelementptr i8, ptr %this_s12498, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t31  ; assignment
  ; [sparrow-valkey.adb:368:10]
  ; ASSIGN .Argument_Sum :=
  %t34 = getelementptr i8, ptr %this_s12498, i64 504  ; field
  %t35 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t35, ptr %t34  ; assignment
  ; [sparrow-valkey.adb:369:10]
  ; ASSIGN .Sent :=
  %t37 = getelementptr i8, ptr %this_s12498, i64 509  ; field
  %t39 = getelementptr i8, ptr %this_s12498, i64 509  ; field
  %t40 = load i32, ptr %t39  ; .Sent
  %t41 = add i32 0, 1
  %t43 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L797, label %L798, !prof !0
L797:
  br label %L796  ; arithmetic overflow
L798:
  %t48 = icmp sge i32 %t44, 0
  %t49 = icmp sle i32 %t44, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L800, label %L799, !prof !1
L799:
  br label %L796  ; bound check
L800:
  store i32 %t44, ptr %t37  ; assignment
  br label %L791
L793:
  br label %L791
  ; -- END IF
L791:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Start
  ; [sparrow-valkey.adb:373:4]
; ============================================================
define void @sparrow__valkey__start_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12500 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L802, label %L801, !prof !1  ; stack extent probe
L801:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L802
L802:
  %this_s12499 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12500
  ; [sparrow-valkey.adb:375:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12499)
  ; [sparrow-valkey.adb:376:7]
  ; ASSIGN .Building :=
  %t7 = getelementptr i8, ptr %this_s12499, i64 508  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t7  ; assignment
  ; [sparrow-valkey.adb:377:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %name_s12500
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12499, {ptr, ptr} %t10)
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:380:4]
; ============================================================
define void @sparrow__valkey__add_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12502 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L804, label %L803, !prof !1  ; stack extent probe
L803:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L804
L804:
  %this_s12501 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12502
  ; [sparrow-valkey.adb:382:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12501, i64 508  ; field
  %t7 = load i8, ptr %t6  ; .Building
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L806, label %L807  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L806:
  ; [sparrow-valkey.adb:383:10]
  ; RAISE program_error
  %t12 = getelementptr [17 x i8], ptr @.str41, i64 0, i64 0
  store ptr %t12, ptr @__pending_detail  ; the next raise's message
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; raise statement
  unreachable
L807:
  br label %L805
  ; -- END IF
L805:
  ; [sparrow-valkey.adb:385:7]
  ; CALL Append_Argument
  ; apply Append_Argument (procedure)
  %t15 = getelementptr i8, ptr %this_s12501, i64 483  ; field
  %t16 = load {ptr, ptr}, ptr %argument_s12502
  call void @sparrow__valkey_protocol__append_argument_s3228682939(ptr %t15, {ptr, ptr} %t16)
  ; [sparrow-valkey.adb:386:7]
  ; ASSIGN .Argument_Sum :=
  %t18 = getelementptr i8, ptr %this_s12501, i64 504  ; field
  %t20 = getelementptr i8, ptr %this_s12501, i64 504  ; field
  %t21 = load i32, ptr %t20  ; .Argument_Sum
  %t22 = add i32 0, 1
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L808, label %L809, !prof !0
L808:
  br label %L810
L810:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L809:
  %t30 = icmp sge i32 %t25, 0
  %t31 = icmp sle i32 %t25, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L812, label %L811, !prof !1
L811:
  br label %L810  ; bound check
L812:
  store i32 %t25, ptr %t18  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [sparrow-valkey.adb:389:4]
; ============================================================
define void @sparrow__valkey__add_s2330552799(ptr nonnull noalias dereferenceable(538) %p0, i64 %p1) {
entry:
  %argument_s12504 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L814, label %L813, !prof !1  ; stack extent probe
L813:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L814
L814:
  %this_s12503 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i64 %p1, ptr %argument_s12504
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:391:7]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Decimal_Image (function)
  %t8 = load i64, ptr %argument_s12504
  %t9 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t8)
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12503, {ptr, ptr} %t9)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Flush
  ; [sparrow-valkey.adb:394:4]
; ============================================================
define void @sparrow__valkey__flush_s3557550934(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L816, label %L815, !prof !1  ; stack extent probe
L815:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L816
L816:
  %this_s12505 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:396:7]
  ; CALL End_Command
  ; apply End_Command (procedure)
  call void @sparrow__valkey__end_command_s3557550934(ptr %this_s12505)
  ; [sparrow-valkey.adb:397:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = getelementptr i8, ptr %this_s12505, i64 462  ; field
  %t8 = getelementptr i8, ptr %t7, i64 20  ; field
  %t9 = load i8, ptr %t8  ; .Overflowed
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check820
Lorelse_check820:
  br i1 %t10, label %Lorelse_done819, label %Lorelse_right818
Lorelse_right818:
  %t12 = getelementptr i8, ptr %this_s12505, i64 483  ; field
  %t13 = getelementptr i8, ptr %t12, i64 20  ; field
  %t14 = load i8, ptr %t13  ; .Overflowed
  %t15 = icmp ne i8 %t14, 0
  br label %Lorelse_merge821
Lorelse_merge821:
  br label %Lorelse_done819
Lorelse_done819:
  %t16 = phi i1 [ true, %Lorelse_check820 ], [ %t15, %Lorelse_merge821 ]
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L822, label %L823  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L822:
  ; [sparrow-valkey.adb:398:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t20 = getelementptr [26 x i8], ptr @.str42, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd34, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12505, {ptr, ptr} %fat)
  br label %L817
L823:
  br label %L817
  ; -- END IF
L817:
  ; [sparrow-valkey.adb:400:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = getelementptr i8, ptr %this_s12505, i64 462  ; field
  %t25 = getelementptr i8, ptr %t24, i64 16  ; field
  %t26 = load i32, ptr %t25  ; .Length
  %t27 = add i32 0, 0
  %t28 = icmp sgt i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L825, label %L826  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L825:
  ; [sparrow-valkey.adb:401:10]
  ; CALL Send_Output
  ; apply Send_Output (procedure)
  call void @sparrow__valkey__send_output_s3557550934(ptr %this_s12505)
  br label %L824
L826:
  br label %L824
  ; -- END IF
L824:
  ret void
}


; ============================================================
; FUNCTION Reply_At
  ; [sparrow-valkey.adb:406:4]
; ============================================================
define i176 @sparrow__valkey__reply_at_s2483593144(ptr nonnull readonly nocapture dereferenceable(538) %p0, i32 %p1) {
entry:
  %position_s12508 = alloca i32
  %item_s12509 = alloca [21 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t41 = alloca i168, align 8  ; the result came back as a value
  %t43 = alloca [22 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L828, label %L827, !prof !1  ; stack extent probe
L827:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L828
L828:
  %this_s12507 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %position_s12508
  ; [sparrow-valkey.adb:407:7]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t7 = getelementptr i8, ptr %this_s12507, i64 513  ; field
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %t8  ; .Data
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp eq ptr %a.data, null
  br i1 %t16, label %L829, label %L830, !prof !0
L829:
  br label %L831
L831:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; access check (null dereference)
  unreachable
L830:
  %t18 = add i32 0, 1
  %t20 = getelementptr i8, ptr %this_s12507, i64 513  ; field
  %t21 = getelementptr i8, ptr %t20, i64 16  ; field
  %t22 = load i32, ptr %t21  ; .Length
  %t23 = icmp slt i32 %t18, %a1.first
  %t24 = icmp sgt i32 %t18, %a1.last
  %t25 = or i1 %t23, %t24
  %t26 = icmp slt i32 %t22, %a1.first
  %t27 = or i1 %t25, %t26
  %t28 = icmp sgt i32 %t22, %a1.last
  %t29 = or i1 %t27, %t28
  %t30 = icmp sle i32 %t18, %t22
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L832, label %L833, !prof !0
L832:
  br label %L831  ; slice bound outside array
L833:
  %t32 = sub i32 %t18, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t32  ; &A (slice'FIRST)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t18, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t22, ptr %a1.last.addr.36
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = load i32, ptr %position_s12508, !range !7
  %t40 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %fat, i32 %t39)
  store i168 %t40, ptr %t41, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12509, ptr %t41, i64 21, i1 false)
  ; [sparrow-valkey.adb:410:7]
  ; RETURN from Reply_At
  %t44 = getelementptr i8, ptr %t43, i64 0  ; field
  ; [sparrow-valkey.adb:411:19]
  ; CASE expression
  ; -- evaluate selecting expression
  %t46 = getelementptr i8, ptr %item_s12509, i64 0  ; field
  %t47 = load i8, ptr %t46  ; .Kind
  ; -- dispatch 6 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t47, label %L840 [ i8 0, label %L835 i8 1, label %L836 i8 2, label %L837 i8 3, label %L838 i8 5, label %L839 ]
  ; -- CASE expression alternatives
L835:
  br label %L841
L841:
  br label %L834
L836:
  br label %L842
L842:
  br label %L834
L837:
  br label %L843
L843:
  br label %L834
L838:
  br label %L844
L844:
  br label %L834
L839:
  br label %L845
L845:
  br label %L834
L840:
  br label %L846
L846:
  br label %L834
L834:
  %t54 = phi i8 [ 0, %L841 ], [ 1, %L842 ], [ 2, %L843 ], [ 3, %L844 ], [ 5, %L845 ], [ 4, %L846 ]
  store i8 %t54, ptr %t44
  %t55 = getelementptr i8, ptr %t43, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %item_s12509, i64 21, i1 false)
  %t57 = load i176, ptr %t43, align 1  ; the result travels in registers
  ret i176 %t57
}


; ============================================================
; PROCEDURE Read_Reply
  ; [sparrow-valkey.adb:421:4]
; ============================================================
define void @sparrow__valkey__read_reply_s3166641221(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull noalias nocapture dereferenceable(22) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.48 = alloca { ptr, i64, i64 }
  %ss.mark.50 = alloca { ptr, i64, i64 }
  %ss.mark.52 = alloca { ptr, i64, i64 }
  %found_s12512 = alloca [5 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t115 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L848, label %L847, !prof !1  ; stack extent probe
L847:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L848
L848:
  %this_s12510 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12511 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:423:7]
  ; CALL Flush
  ; apply Flush (procedure)
  call void @sparrow__valkey__flush_s3557550934(ptr %this_s12510)
  ; [sparrow-valkey.adb:425:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t10 = load i32, ptr %t9  ; .Taken
  %t12 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  %t13 = getelementptr i8, ptr %t12, i64 16  ; field
  %t14 = load i32, ptr %t13  ; .Length
  %t15 = icmp eq i32 %t10, %t14
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L850, label %L851  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L850:
  ; [sparrow-valkey.adb:426:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t19 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t19)
  ; [sparrow-valkey.adb:427:10]
  ; ASSIGN .Taken :=
  %t21 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t22 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t22, ptr %t21  ; assignment
  br label %L849

  ; -- ELSIF #1
  ; [sparrow-valkey.adb:428:7]
L851:
  %t24 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t25 = load i32, ptr %t24  ; .Taken
  %t26 = add i32 0, 65536
  %t27 = icmp sge i32 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L852, label %L853  ; ELSIF cond
L852:
  ; [sparrow-valkey.adb:429:10]
  ; CALL Consume
  ; apply Consume (procedure)
  %t31 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  %t33 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t34 = load i32, ptr %t33  ; .Taken
  call void @sparrow__buffers__consume_s2906297748(ptr %t31, i32 %t34)
  ; [sparrow-valkey.adb:430:10]
  ; ASSIGN .Taken :=
  %t36 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t37 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t37, ptr %t36  ; assignment
  br label %L849
L853:
  br label %L849
  ; -- END IF
L849:
  ; [sparrow-valkey.adb:432:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t39 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  %t43 = icmp sge i32 16384, 0
  %t44 = icmp sle i32 16384, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L855, label %L854, !prof !1
L854:
  br label %L856
L856:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; bound check
  unreachable
L855:
  call void @sparrow__buffers__reserve_s2906297748(ptr %t39, i32 16384)
  ; [sparrow-valkey.adb:433:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L857
  ; -- loop header (L857)
L857:
  %ss.mark.entry.49 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.49, ptr %ss.mark.48
  br label %L858
  ; -- loop body (L858)
L858:
  %ss.mark.entry.51 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.51, ptr %ss.mark.50
  ; [sparrow-valkey.adb:434:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.53 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.53, ptr %ss.mark.52
  ; [sparrow-valkey.adb:435:13]
  ; CONST Found : ptr
  ; apply Scan (function)
  %t56 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  %t57 = getelementptr i8, ptr %t56, i64 0  ; field
  %t58 = load {ptr, ptr}, ptr %t57  ; .Data
  %a.data = extractvalue {ptr, ptr} %t58, 0
  %a.bounds = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t65 = icmp eq ptr %a.data, null
  br i1 %t65, label %L860, label %L861, !prof !0
L860:
  br label %L856  ; access check (null dereference)
L861:
  %t67 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t68 = load i32, ptr %t67  ; .Taken
  %t69 = add i32 0, 1
  %t71 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L862, label %L863, !prof !0
L862:
  br label %L856  ; arithmetic overflow
L863:
  %t75 = getelementptr i8, ptr %this_s12510, i64 513  ; field
  %t76 = getelementptr i8, ptr %t75, i64 16  ; field
  %t77 = load i32, ptr %t76  ; .Length
  %t78 = icmp slt i32 %t72, %a1.first
  %t79 = icmp sgt i32 %t72, %a1.last
  %t80 = or i1 %t78, %t79
  %t81 = icmp slt i32 %t77, %a1.first
  %t82 = or i1 %t80, %t81
  %t83 = icmp sgt i32 %t77, %a1.last
  %t84 = or i1 %t82, %t83
  %t85 = icmp sle i32 %t72, %t77
  %t86 = and i1 %t84, %t85
  br i1 %t86, label %L864, label %L865, !prof !0
L864:
  br label %L856  ; slice bound outside array
L865:
  %t87 = sub i32 %t72, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t87  ; &A (slice'FIRST)
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t72, ptr %a1.first.addr.90
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t77, ptr %a1.last.addr.91
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t94 = call ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12512, ptr %t94, i64 5, i1 false)
  ; [sparrow-valkey.adb:438:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t97 = getelementptr i8, ptr %found_s12512, i64 0  ; field
  %t98 = load i8, ptr %t97  ; .Outcome
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t98, label %L866 [ i8 0, label %L867 i8 2, label %L868 i8 1, label %L869 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L867)
L867:
  ; [sparrow-valkey.adb:440:19]
  ; ASSIGN Answer :=
  ; apply Reply_At (function)
  %t102 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t103 = load i32, ptr %t102  ; .Taken
  %t104 = add i32 0, 1
  %t106 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t103, i32 %t104)
  %t107 = extractvalue {i32, i1} %t106, 0
  %t108 = extractvalue {i32, i1} %t106, 1
  br i1 %t108, label %L870, label %L871, !prof !0
L870:
  br label %L856  ; arithmetic overflow
L871:
  %t111 = icmp sge i32 %t107, 1
  %t112 = icmp sle i32 %t107, 2147483647
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L873, label %L872, !prof !1
L872:
  br label %L856  ; bound check
L873:
  %t114 = call i176 @sparrow__valkey__reply_at_s2483593144(ptr %this_s12510, i32 %t107)
  store i176 %t114, ptr %t115, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %answer_s12511, ptr %t115, i64 22, i1 false)
  ; [sparrow-valkey.adb:441:19]
  ; ASSIGN .Taken :=
  %t118 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t120 = getelementptr i8, ptr %this_s12510, i64 534  ; field
  %t121 = load i32, ptr %t120  ; .Taken
  %t123 = getelementptr i8, ptr %found_s12512, i64 0  ; field
  %t124 = load i8, ptr %t123  ; .Outcome
  %t126 = icmp eq i8 %t124, 0
  br i1 %t126, label %L875, label %L874, !prof !1
L874:
  br label %L856  ; discriminant check failed
L875:
  %t127 = getelementptr i8, ptr %found_s12512, i64 1  ; field
  %t128 = load i32, ptr %t127  ; .Length
  %t130 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t121, i32 %t128)
  %t131 = extractvalue {i32, i1} %t130, 0
  %t132 = extractvalue {i32, i1} %t130, 1
  br i1 %t132, label %L876, label %L877, !prof !0
L876:
  br label %L856  ; arithmetic overflow
L877:
  %t135 = icmp sge i32 %t131, 0
  %t136 = icmp sle i32 %t131, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L879, label %L878, !prof !1
L878:
  br label %L856  ; bound check
L879:
  store i32 %t131, ptr %t118  ; assignment
  ; [sparrow-valkey.adb:442:19]
  ; ASSIGN .Sent :=
  %t139 = getelementptr i8, ptr %this_s12510, i64 509  ; field
  %t141 = getelementptr i8, ptr %this_s12510, i64 509  ; field
  %t142 = load i32, ptr %t141  ; .Sent
  %t143 = add i32 0, 1
  %t145 = sub nsw i32 %t142, %t143  ; wrapping here is erroneous or impossible
  %t148 = icmp sge i32 %t145, 0
  %t149 = icmp sle i32 %t145, 2147483647
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L881, label %L880, !prof !1
L880:
  br label %L856  ; bound check
L881:
  store i32 %t145, ptr %t139  ; assignment
  ; [sparrow-valkey.adb:443:19]
  ; RETURN from Read_Reply
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
  ; -- alternative #2 body (L868)
L868:
  ; [sparrow-valkey.adb:445:19]
  ; CALL Fail
  ; apply Fail (procedure)
  %t153 = getelementptr [17 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd35, 1
  call void @sparrow__valkey__fail_s3122384204(ptr %this_s12510, {ptr, ptr} %fat.155)
  br label %L866
  ; -- alternative #3 body (L869)
L869:
  ; [sparrow-valkey.adb:447:19]
  ; CALL Receive_More
  ; apply Receive_More (procedure)
  call void @sparrow__valkey__receive_more_s3557550934(ptr %this_s12510)
  br label %L866
  ; -- END CASE (L866)
L866:
  %ss.mark.held.157 = load { ptr, i64, i64 }, ptr %ss.mark.52
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.157)  ; secondary stack master left
  %ss.mark.held.158 = load { ptr, i64, i64 }, ptr %ss.mark.50
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.158)  ; secondary stack master left
  %ss.mark.held.159 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.159)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L857
  ; -- END LOOP (L859)
L859:
  %ss.mark.held.160 = load { ptr, i64, i64 }, ptr %ss.mark.48
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.160)  ; secondary stack master left
  %ss.mark.held.161 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.161)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Text
  ; [sparrow-valkey.adb:453:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr nonnull readonly nocapture dereferenceable(538) %p0, ptr nonnull readonly dereferenceable(22) %p1) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L883, label %L882, !prof !1  ; stack extent probe
L882:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L883
L883:
  %this_s12513 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12514 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:454:22]
  ; RETURN from Text
  ; apply Slice (function)
  %t6 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load {ptr, ptr}, ptr %t7  ; .Data
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = icmp eq ptr %a.data, null
  br i1 %t15, label %L884, label %L885, !prof !0
L884:
  br label %L886
L886:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; access check (null dereference)
  unreachable
L885:
  %t17 = add i32 0, 1
  %t19 = getelementptr i8, ptr %this_s12513, i64 513  ; field
  %t20 = getelementptr i8, ptr %t19, i64 16  ; field
  %t21 = load i32, ptr %t20  ; .Length
  %t22 = icmp slt i32 %t17, %a1.first
  %t23 = icmp sgt i32 %t17, %a1.last
  %t24 = or i1 %t22, %t23
  %t25 = icmp slt i32 %t21, %a1.first
  %t26 = or i1 %t24, %t25
  %t27 = icmp sgt i32 %t21, %a1.last
  %t28 = or i1 %t26, %t27
  %t29 = icmp sle i32 %t17, %t21
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L887, label %L888, !prof !0
L887:
  br label %L886  ; slice bound outside array
L888:
  %t31 = sub i32 %t17, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t31  ; &A (slice'FIRST)
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t17, ptr %a1.first.addr.34
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t21, ptr %a1.last.addr.35
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t39 = getelementptr i8, ptr %answer_s12514, i64 1  ; field
  %t40 = getelementptr i8, ptr %t39, i64 1  ; field
  %t41 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %fat, ptr %t40)
  %a.data.42 = extractvalue {ptr, ptr} %t41, 0
  %a.bounds.43 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = sext i32 %a1.first.45 to i64
  %t49 = sext i32 %a1.last.47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = mul i64 %t53, 1
  %a.block.bytes = add i64 %t54, 8  ; bounds and elements together
  %a.bounds.56 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.57 = getelementptr i8, ptr %a.bounds.56, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.56, ptr %a.bounds.43, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.57, ptr %a.data.42, i64 %t54, i1 false)
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %a.data.57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr %a.bounds.56, 1
  ret {ptr, ptr} %fat.59
}


; ============================================================
; FUNCTION Item
  ; [sparrow-valkey.adb:456:4]
; ============================================================
define i176 @sparrow__valkey__item_s4082070171(ptr nonnull readonly nocapture dereferenceable(538) %p0, ptr nonnull readonly nocapture dereferenceable(22) %p1, i32 %p2) {
entry:
  %index_s12517 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %data__renamed_addr_s12518 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t40 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %position_s12520 = alloca i32
  %skipped_s12521 = alloca i32  ; loop parameter
  %ss.mark.53 = alloca { ptr, i64, i64 }
  %ss.mark.55 = alloca { ptr, i64, i64 }
  %found_s12522 = alloca [5 x i8], align 8  ; record type
  %a.bounds.slot.84 = alloca [2 x i32]  ; bounds for 1 dims
  %t116 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L890, label %L889, !prof !1  ; stack extent probe
L889:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L890
L890:
  %this_s12515 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12516 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %index_s12517
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = getelementptr i8, ptr %this_s12515, i64 513  ; field
  %t9 = getelementptr i8, ptr %t8, i64 0  ; field
  %t10 = load {ptr, ptr}, ptr %t9  ; .Data
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp eq ptr %a.data, null
  br i1 %t17, label %L891, label %L892, !prof !0
L891:
  br label %L893
L893:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; access check (null dereference)
  unreachable
L892:
  %t19 = add i32 0, 1
  %t21 = getelementptr i8, ptr %this_s12515, i64 513  ; field
  %t22 = getelementptr i8, ptr %t21, i64 16  ; field
  %t23 = load i32, ptr %t22  ; .Length
  %t24 = icmp slt i32 %t19, %a1.first
  %t25 = icmp sgt i32 %t19, %a1.last
  %t26 = or i1 %t24, %t25
  %t27 = icmp slt i32 %t23, %a1.first
  %t28 = or i1 %t26, %t27
  %t29 = icmp sgt i32 %t23, %a1.last
  %t30 = or i1 %t28, %t29
  %t31 = icmp sle i32 %t19, %t23
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L894, label %L895, !prof !0
L894:
  br label %L893  ; slice bound outside array
L895:
  %t33 = sub i32 %t19, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t33  ; &A (slice'FIRST)
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t19, ptr %a1.first.addr.36
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t23, ptr %a1.last.addr.37
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t40
  store ptr %t40, ptr %data__renamed_addr_s12518
  ; [sparrow-valkey.adb:458:7]
  ; VAR Position : i32
  %t42 = getelementptr i8, ptr %answer_s12516, i64 1  ; field
  %t43 = getelementptr i8, ptr %t42, i64 17  ; field
  %t44 = load i32, ptr %t43  ; .Next
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t44, ptr %position_s12520
  ; [sparrow-valkey.adb:460:7]
  ; FOR Skipped IN  ... LOOP
  ; -- storage for loop parameter Skipped
  ; -- compute range bounds
  %t45 = add i32 0, 1
  %t46 = load i32, ptr %index_s12517, !range !7
  %t47 = add i32 0, 1
  %t49 = sub nsw i32 %t46, %t47  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Skipped.range.null = icmp sgt i32 %t45, %t49
  br i1 %Skipped.range.null, label %L899, label %L896, !prof !5  ; -> loop.exit / loop.init
L896:
  store i32 %t45, ptr %skipped_s12521
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L897
L897:
  %t52 = load i32, ptr %skipped_s12521
  %ss.mark.entry.54 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.54, ptr %ss.mark.53
  ; [sparrow-valkey.adb:461:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.56 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.56, ptr %ss.mark.55
  ; [sparrow-valkey.adb:462:13]
  ; CONST Found : ptr
  ; apply Scan (function)
  ; apply Data (symbol)
  %t58 = load ptr, ptr %data__renamed_addr_s12518  ; renamed address
  %fat.59 = load {ptr, ptr}, ptr %t58
  %a.data.60 = extractvalue {ptr, ptr} %fat.59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = load i32, ptr %position_s12520, !range !7
  %t68 = load ptr, ptr %data__renamed_addr_s12518  ; renamed address
  %fat.69 = load {ptr, ptr}, ptr %t68
  %a.bounds.70 = extractvalue {ptr, ptr} %fat.69, 1
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = icmp slt i32 %t66, %a1.first.63
  %t74 = icmp sgt i32 %t66, %a1.last.65
  %t75 = or i1 %t73, %t74
  %t76 = icmp slt i32 %a1.last.72, %a1.first.63
  %t77 = or i1 %t75, %t76
  %t78 = icmp sgt i32 %a1.last.72, %a1.last.65
  %t79 = or i1 %t77, %t78
  %t80 = icmp sle i32 %t66, %a1.last.72
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L900, label %L901, !prof !0
L900:
  br label %L893  ; slice bound outside array
L901:
  %t82 = sub i32 %t66, %a1.first.63
  %slice.data.83 = getelementptr inbounds [1 x i8], ptr %a.data.60, i32 %t82  ; &A (slice'FIRST)
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.slot.84, i32 0
  store i32 %t66, ptr %a1.first.addr.85
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot.84, i32 1
  store i32 %a1.last.72, ptr %a1.last.addr.86
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %slice.data.83, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.slot.84, 1
  %t89 = call ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %fat.88)
  call void @llvm.memmove.p0.p0.i64(ptr %found_s12522, ptr %t89, i64 5, i1 false)
  ; [sparrow-valkey.adb:464:13]
  ; ASSIGN Position :=
  %t91 = load i32, ptr %position_s12520, !range !7
  %t93 = getelementptr i8, ptr %found_s12522, i64 0  ; field
  %t94 = load i8, ptr %t93  ; .Outcome
  %t96 = icmp eq i8 %t94, 0
  br i1 %t96, label %L903, label %L902, !prof !1
L902:
  br label %L893  ; discriminant check failed
L903:
  %t97 = getelementptr i8, ptr %found_s12522, i64 1  ; field
  %t98 = load i32, ptr %t97  ; .Length
  %t100 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t91, i32 %t98)
  %t101 = extractvalue {i32, i1} %t100, 0
  %t102 = extractvalue {i32, i1} %t100, 1
  br i1 %t102, label %L904, label %L905, !prof !0
L904:
  br label %L893  ; arithmetic overflow
L905:
  %t106 = icmp sge i32 %t101, 1
  %t107 = icmp sle i32 %t101, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L907, label %L906, !prof !1
L906:
  br label %L893  ; bound check
L907:
  store i32 %t101, ptr %position_s12520  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.55
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.110 = load { ptr, i64, i64 }, ptr %ss.mark.53
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.110)  ; secondary stack master left
  br label %L898
L898:
  %Skipped.at.last = icmp eq i32 %t52, %t49
  br i1 %Skipped.at.last, label %L899, label %L908  ; -> loop.exit / loop.inc
L908:
  %t112 = add nsw i32 %t52, 1
  store i32 %t112, ptr %skipped_s12521
  br label %L897
L899:
  ; [sparrow-valkey.adb:467:7]
  ; RETURN from Item
  ; apply Reply_At (function)
  %t114 = load i32, ptr %position_s12520, !range !7
  %t115 = call i176 @sparrow__valkey__reply_at_s2483593144(ptr %this_s12515, i32 %t114)
  store i176 %t115, ptr %t116, align 8
  %t117 = load i176, ptr %t116, align 1  ; the result travels in registers
  %ss.mark.held.118 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.118)  ; leaving every secondary stack master
  ret i176 %t117
}


; ============================================================
; PROCEDURE Run
  ; [sparrow-valkey.adb:474:4]
; ============================================================
define void @sparrow__valkey__run_s3166641221(ptr nonnull noalias dereferenceable(538) %p0, ptr nonnull noalias dereferenceable(22) %p1) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L910, label %L909, !prof !1  ; stack extent probe
L909:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L910
L910:
  %this_s12524 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12525 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:476:7]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %this_s12524, ptr %answer_s12525)
  ; [sparrow-valkey.adb:477:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = getelementptr i8, ptr %answer_s12525, i64 0  ; field
  %t11 = load i8, ptr %t10  ; .Kind
  %t13 = icmp eq i8 %t11, 1
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L912, label %L913  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L912:
  ; [sparrow-valkey.adb:478:10]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Text (function)
  %t18 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12524, ptr %answer_s12525)
  %t19 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t18)
  call void @__ada_pend_message({ptr, ptr} %t19)
  %t20 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t20)  ; raise statement
  unreachable
L913:
  br label %L911
  ; -- END IF
L911:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Unexpected
  ; [sparrow-valkey.adb:482:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr nonnull readonly dereferenceable(538) %p0, ptr nonnull readonly nocapture dereferenceable(22) %p1) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L915, label %L914, !prof !1  ; stack extent probe
L914:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L915
L915:
  %this_s12527 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %answer_s12528 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-valkey.adb:483:101]
  ; RETURN from Unexpected
  %t5 = getelementptr [7 x i8], ptr @.str44, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd36, 1
  ; apply To_Str (function)
  %t9 = getelementptr i8, ptr %this_s12527, i64 438  ; field
  %t10 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t9)
  %t11 = getelementptr [16 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd37, 1
  ; apply To_Str (function)
  %t16 = getelementptr i8, ptr %answer_s12528, i64 0  ; field
  %t17 = load i8, ptr %t16  ; .Kind
  %t18 = sext i8 %t17 to i32
  %t19 = call {ptr, ptr} @__ada_enum_image(ptr @.enum_lit1, i32 6, i32 %t18)  ; 'IMAGE
  %t20 = call {ptr, ptr} @sparrow__strings__to_str_s3135785843({ptr, ptr} %t19)
  %t21 = getelementptr [6 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd38, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %a.data.35 = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.36 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.36, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %a.data.41 = extractvalue {ptr, ptr} %fat.13, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %a.data.47 = extractvalue {ptr, ptr} %t20, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %fat.23, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %a.data.53 = extractvalue {ptr, ptr} %fat.23, 0
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = sext i32 %a1.first.32 to i64
  %t61 = sext i32 %a1.last.34 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = add i64 %t59, %t65
  %t67 = sext i32 %a1.first.38 to i64
  %t68 = sext i32 %a1.last.40 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = add i64 %t66, %t72
  %t74 = sext i32 %a1.first.44 to i64
  %t75 = sext i32 %a1.last.46 to i64
  %t76 = sub i64 %t75, %t74
  %t77 = add i64 %t76, 1
  %t78 = icmp sgt i64 %t74, %t75
  %t79 = select i1 %t78, i64 0, i64 %t77
  %t80 = add i64 %t73, %t79
  %t81 = sext i32 %a1.first.50 to i64
  %t82 = sext i32 %a1.last.52 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = add i64 %t80, %t86
  %t88 = icmp eq i64 %t59, 0
  %t89 = select i1 %t88, i32 %a1.first.32, i32 %a1.first  ; result low (null-left → right's low)
  %t90 = icmp eq i64 %t66, 0
  %t91 = select i1 %t90, i32 %a1.first.38, i32 %t89  ; result low (null-left → right's low)
  %t92 = icmp eq i64 %t73, 0
  %t93 = select i1 %t92, i32 %a1.first.44, i32 %t91  ; result low (null-left → right's low)
  %t94 = icmp eq i64 %t80, 0
  %t95 = select i1 %t94, i32 %a1.first.50, i32 %t93  ; result low (null-left → right's low)
  %t96 = sext i32 %t95 to i64
  %t97 = add i64 %t96, %t87
  %t98 = sub i64 %t97, 1  ; low + total_len - 1
  %t99 = sext i32 %a1.last.52 to i64
  %t100 = select i1 %t94, i64 %t99, i64 %t98  ; result high (null-left → right's high)
  %t101 = icmp ne i64 %t87, 0
  %t103 = sext i32 2147483647 to i64
  %t104 = icmp sgt i64 %t100, %t103
  %t105 = and i1 %t104, %t101  ; upper-bound check (non-null result)
  br i1 %t105, label %L916, label %L917, !prof !0
L916:
  br label %L918
L918:
  %t106 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t106)  ; catenation result upper bound exceeds index subtype
  unreachable
L917:
  %a.block.bytes = add i64 %t87, 8  ; bounds and elements together
  %a.bounds.108 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.109 = getelementptr i8, ptr %a.bounds.108, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.109, ptr %a.data, i64 %t59, i1 false)
  %t110 = getelementptr i8, ptr %a.data.109, i64 %t59
  call void @llvm.memcpy.p0.p0.i64(ptr %t110, ptr %a.data.35, i64 %t65, i1 false)
  %t111 = add i64 %t59, %t65  ; past operand 2
  %t112 = getelementptr i8, ptr %a.data.109, i64 %t111
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.41, i64 %t72, i1 false)
  %t113 = add i64 %t111, %t72  ; past operand 3
  %t114 = getelementptr i8, ptr %a.data.109, i64 %t113
  call void @llvm.memcpy.p0.p0.i64(ptr %t114, ptr %a.data.47, i64 %t79, i1 false)
  %t115 = add i64 %t113, %t79  ; past operand 4
  %t116 = getelementptr i8, ptr %a.data.109, i64 %t115
  call void @llvm.memcpy.p0.p0.i64(ptr %t116, ptr %a.data.53, i64 %t86, i1 false)
  %t117 = trunc i64 %t100 to i32
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  store i32 %t95, ptr %a1.first.addr.118
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  store i32 %t117, ptr %a1.last.addr.119
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %a.data.109, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr %a.bounds.108, 1
  ret {ptr, ptr} %fat.121
}


; ============================================================
; FUNCTION Get
  ; [sparrow-valkey.adb:485:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey__get_s3724478544(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %key_s12530 = alloca {ptr, ptr}
  %default_s12531 = alloca {ptr, ptr}
  %answer_s12532 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L920, label %L919, !prof !1  ; stack extent probe
L919:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L920
L920:
  %this_s12529 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12530
  store {ptr, ptr} %p2, ptr %default_s12531
  ; [sparrow-valkey.adb:486:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12532, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12532, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L922, label %L921, !prof !1
L921:
  br label %L923
L923:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L922:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L925, label %L924, !prof !1
L924:
  br label %L923  ; bound check
L925:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L927, label %L926, !prof !1
L926:
  br label %L923  ; bound check
L927:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:488:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str47, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd39, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12529, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:489:7]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12530
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12529, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:490:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12529, ptr %answer_s12532)
  ; [sparrow-valkey.adb:491:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t47 = getelementptr i8, ptr %answer_s12532, i64 0  ; field
  %t48 = load i8, ptr %t47  ; .Kind
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t48, label %L931 [ i8 3, label %L929 i8 4, label %L930 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L929)
L929:
  ; [sparrow-valkey.adb:492:25]
  ; RETURN from Get
  ; apply Text (function)
  %t51 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12529, ptr %answer_s12532)
  %a.data = extractvalue {ptr, ptr} %t51, 0
  %a.bounds = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t58 = sext i32 %a1.first to i64
  %t59 = sext i32 %a1.last to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = mul i64 %t63, 1
  %a.block.bytes = add i64 %t64, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.66, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t64, i1 false)
  %fat.data.68 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.69 = insertvalue {ptr, ptr} %fat.data.68, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.69
  ; -- alternative #2 body (L930)
L930:
  ; [sparrow-valkey.adb:493:25]
  ; RETURN from Get
  %t70 = load {ptr, ptr}, ptr %default_s12531
  %a.data.71 = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %t77 = sext i32 %a1.first.74 to i64
  %t78 = sext i32 %a1.last.76 to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t83 = mul i64 %t82, 1
  %a.block.bytes.84 = add i64 %t83, 8  ; bounds and elements together
  %a.bounds.85 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.84)
  %a.data.86 = getelementptr i8, ptr %a.bounds.85, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.85, ptr %a.bounds.72, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.86, ptr %a.data.71, i64 %t83, i1 false)
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %a.data.86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.85, 1
  ret {ptr, ptr} %fat.88
  ; -- alternative #3 body (L931)
L931:
  ; [sparrow-valkey.adb:494:25]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Unexpected (function)
  %t91 = call {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr %this_s12529, ptr %answer_s12532)
  %t92 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t91)
  call void @__ada_pend_message({ptr, ptr} %t92)
  %t93 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t93)  ; raise statement
  unreachable
  ; -- END CASE (L928)
L928:
  br label %L932
L932:
  %t94 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t94)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Set
  ; [sparrow-valkey.adb:498:4]
; ============================================================
define void @sparrow__valkey__set_s2930800625(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3) {
entry:
  %key_s12534 = alloca {ptr, ptr}
  %value_s12535 = alloca {ptr, ptr}
  %lifetime_s12536 = alloca i32
  %answer_s12537 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L934, label %L933, !prof !1  ; stack extent probe
L933:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L934
L934:
  %this_s12533 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12534
  store {ptr, ptr} %p2, ptr %value_s12535
  store i32 %p3, ptr %lifetime_s12536
  ; [sparrow-valkey.adb:499:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12537, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12537, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L936, label %L935, !prof !1
L935:
  br label %L937
L937:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L936:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L939, label %L938, !prof !1
L938:
  br label %L937  ; bound check
L939:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L941, label %L940, !prof !1
L940:
  br label %L937  ; bound check
L941:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:501:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str48, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd40, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12533, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:502:7]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12534
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12533, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:503:7]
  ; CALL Add
  ; apply Add (procedure)
  %t45 = load {ptr, ptr}, ptr %value_s12535
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12533, {ptr, ptr} %t45)
  ; [sparrow-valkey.adb:504:7]
  ; IF statement
  ; -- evaluate condition
  %t46 = load i32, ptr %lifetime_s12536, !range !8
  %t47 = add i32 0, 0
  %t48 = icmp sgt i32 %t46, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L943, label %L944  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L943:
  ; [sparrow-valkey.adb:505:10]
  ; CALL Add
  ; apply Add (procedure)
  %t52 = getelementptr [2 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd41, 1
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12533, {ptr, ptr} %fat.54)
  ; [sparrow-valkey.adb:506:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t56 = load i32, ptr %lifetime_s12536, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t57 = sext i32 %t56 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12533, i64 %t57)
  br label %L942
L944:
  br label %L942
  ; -- END IF
L942:
  ; [sparrow-valkey.adb:508:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12533, ptr %answer_s12537)
  ret void
}


; ============================================================
; PROCEDURE Delete
  ; [sparrow-valkey.adb:511:4]
; ============================================================
define void @sparrow__valkey__delete_s3122384204(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %key_s12539 = alloca {ptr, ptr}
  %answer_s12540 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L946, label %L945, !prof !1  ; stack extent probe
L945:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L946
L946:
  %this_s12538 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12539
  ; [sparrow-valkey.adb:512:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12540, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12540, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L948, label %L947, !prof !1
L947:
  br label %L949
L949:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L948:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L951, label %L950, !prof !1
L950:
  br label %L949  ; bound check
L951:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L953, label %L952, !prof !1
L952:
  br label %L949  ; bound check
L953:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:514:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str50, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd42, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12538, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:515:7]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12539
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12538, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:516:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12538, ptr %answer_s12540)
  ret void
}


; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey.adb:520:4]
; ============================================================
define i64 @sparrow__valkey__number_of_s3606534621(ptr nonnull noalias dereferenceable(538) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %answer_s12543 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L955, label %L954, !prof !1  ; stack extent probe
L954:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L955
L955:
  %this_s12542 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:521:7]
  ; VAR Answer : ptr
  %t7 = getelementptr i8, ptr %answer_s12543, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 22, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %answer_s12543, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Kind default
  store i8 4, ptr %t10
  %t11 = getelementptr i8, ptr %t8, i64 1  ; Item
  %t13 = getelementptr i8, ptr %t11, i64 0  ; Kind default
  store i8 6, ptr %t13
  %t14 = add i32 0, 0
  %t15 = getelementptr i8, ptr %t11, i64 9  ; Number default
  %t16 = sext i32 %t14 to i64
  store i64 %t16, ptr %t15
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L957, label %L956, !prof !1
L956:
  br label %L958
L958:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L957:
  %t24 = getelementptr i8, ptr %t11, i64 17  ; Next default
  store i32 %t17, ptr %t24
  %t25 = getelementptr i8, ptr %t11, i64 1  ; Text
  %t26 = add i32 0, 1
  %t29 = icmp sge i32 %t26, 1
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L960, label %L959, !prof !1
L959:
  br label %L958  ; bound check
L960:
  %t32 = getelementptr i8, ptr %t25, i64 0  ; First default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 0
  %t36 = icmp sge i32 %t33, 0
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L962, label %L961, !prof !1
L961:
  br label %L958  ; bound check
L962:
  %t39 = getelementptr i8, ptr %t25, i64 4  ; Last default
  store i32 %t33, ptr %t39
  ; [sparrow-valkey.adb:523:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12542, ptr %answer_s12543)
  ; [sparrow-valkey.adb:524:7]
  ; IF statement
  ; -- evaluate condition
  %t43 = getelementptr i8, ptr %answer_s12543, i64 0  ; field
  %t44 = load i8, ptr %t43  ; .Kind
  %t46 = icmp ne i8 %t44, 2
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L964, label %L965  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L964:
  ; [sparrow-valkey.adb:525:10]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Unexpected (function)
  %t51 = call {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr %this_s12542, ptr %answer_s12543)
  %t52 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t51)
  call void @__ada_pend_message({ptr, ptr} %t52)
  %t53 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t53)  ; raise statement
  unreachable
L965:
  br label %L963
  ; -- END IF
L963:
  ; [sparrow-valkey.adb:527:7]
  ; RETURN from Number_Of
  %t55 = getelementptr i8, ptr %answer_s12543, i64 1  ; field
  %t56 = getelementptr i8, ptr %t55, i64 9  ; field
  %t57 = load i64, ptr %t56  ; .Number
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t57
}


; ============================================================
; FUNCTION Exists
  ; [sparrow-valkey.adb:530:4]
; ============================================================
define i8 @sparrow__valkey__exists_s2865519297(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1) {
entry:
  %key_s12545 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L967, label %L966, !prof !1  ; stack extent probe
L966:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L967
L967:
  %this_s12544 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12545
  ; [sparrow-valkey.adb:532:7]
  ; CALL Start
  ; apply Start (procedure)
  %t6 = getelementptr [6 x i8], ptr @.str51, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd43, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12544, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:533:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %key_s12545
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12544, {ptr, ptr} %t10)
  ; [sparrow-valkey.adb:534:7]
  ; RETURN from Exists
  ; apply Number_Of (function)
  %t12 = call i64 @sparrow__valkey__number_of_s3606534621(ptr %this_s12544)
  %t13 = add i32 0, 0
  %t15 = sext i32 %t13 to i64
  %t14 = icmp sgt i64 %t12, %t15
  %t16 = zext i1 %t14 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t16
}


; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:537:4]
; ============================================================
define i64 @sparrow__valkey__increment_s4088431460(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %key_s12547 = alloca {ptr, ptr}
  %by_s12548 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L969, label %L968, !prof !1  ; stack extent probe
L968:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L969
L969:
  %this_s12546 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12547
  store i64 %p2, ptr %by_s12548
  ; [sparrow-valkey.adb:539:7]
  ; CALL Start
  ; apply Start (procedure)
  %t6 = getelementptr [6 x i8], ptr @.str52, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd44, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12546, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:540:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %key_s12547
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12546, {ptr, ptr} %t10)
  ; [sparrow-valkey.adb:541:7]
  ; CALL Add
  ; apply Add (procedure)
  %t12 = load i64, ptr %by_s12548
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12546, i64 %t12)
  ; [sparrow-valkey.adb:542:7]
  ; RETURN from Increment
  ; apply Number_Of (function)
  %t14 = call i64 @sparrow__valkey__number_of_s3606534621(ptr %this_s12546)
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t14
}


; ============================================================
; FUNCTION Increment
  ; [sparrow-valkey.adb:545:4]
; ============================================================
define i64 @sparrow__valkey__increment_s3767309237(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, i64 %p2, i32 %p3) {
entry:
  %key_s12550 = alloca {ptr, ptr}
  %by_s12551 = alloca i64
  %lifetime_s12552 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %answer_s12553 = alloca [22 x i8], align 8  ; record type
  %queued_s12554 = alloca i32  ; loop parameter
  %ss.mark.101 = alloca { ptr, i64, i64 }
  %sum_s12555 = alloca [22 x i8], align 8  ; record type
  %t113 = alloca i176, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L971, label %L970, !prof !1  ; stack extent probe
L970:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L971
L971:
  %this_s12549 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12550
  store i64 %p2, ptr %by_s12551
  store i32 %p3, ptr %lifetime_s12552
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey.adb:549:7]
  ; VAR Answer : ptr
  %t7 = getelementptr i8, ptr %answer_s12553, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 22, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %answer_s12553, i64 0
  %t10 = getelementptr i8, ptr %t8, i64 0  ; Kind default
  store i8 4, ptr %t10
  %t11 = getelementptr i8, ptr %t8, i64 1  ; Item
  %t13 = getelementptr i8, ptr %t11, i64 0  ; Kind default
  store i8 6, ptr %t13
  %t14 = add i32 0, 0
  %t15 = getelementptr i8, ptr %t11, i64 9  ; Number default
  %t16 = sext i32 %t14 to i64
  store i64 %t16, ptr %t15
  %t17 = add i32 0, 1
  %t20 = icmp sge i32 %t17, 1
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L973, label %L972, !prof !1
L972:
  br label %L974
L974:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; bound check
  unreachable
L973:
  %t24 = getelementptr i8, ptr %t11, i64 17  ; Next default
  store i32 %t17, ptr %t24
  %t25 = getelementptr i8, ptr %t11, i64 1  ; Text
  %t26 = add i32 0, 1
  %t29 = icmp sge i32 %t26, 1
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L976, label %L975, !prof !1
L975:
  br label %L974  ; bound check
L976:
  %t32 = getelementptr i8, ptr %t25, i64 0  ; First default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 0
  %t36 = icmp sge i32 %t33, 0
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L978, label %L977, !prof !1
L977:
  br label %L974  ; bound check
L978:
  %t39 = getelementptr i8, ptr %t25, i64 4  ; Last default
  store i32 %t33, ptr %t39
  ; [sparrow-valkey.adb:551:7]
  ; CALL Start
  ; apply Start (procedure)
  %t41 = getelementptr [5 x i8], ptr @.str53, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd45, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12549, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:552:7]
  ; CALL Start
  ; apply Start (procedure)
  %t45 = getelementptr [6 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd46, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12549, {ptr, ptr} %fat.47)
  ; [sparrow-valkey.adb:552:31]
  ; CALL Add
  ; apply Add (procedure)
  %t49 = load {ptr, ptr}, ptr %key_s12550
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12549, {ptr, ptr} %t49)
  ; [sparrow-valkey.adb:552:48]
  ; CALL Add
  ; apply Add (procedure)
  %t51 = load i64, ptr %by_s12551
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12549, i64 %t51)
  ; [sparrow-valkey.adb:553:7]
  ; CALL Start
  ; apply Start (procedure)
  %t53 = getelementptr [6 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.54 = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat.55 = insertvalue {ptr, ptr} %fat.data.54, ptr @.bnd47, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12549, {ptr, ptr} %fat.55)
  ; [sparrow-valkey.adb:553:31]
  ; CALL Add
  ; apply Add (procedure)
  %t57 = load {ptr, ptr}, ptr %key_s12550
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12549, {ptr, ptr} %t57)
  ; [sparrow-valkey.adb:553:48]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t59 = load i32, ptr %lifetime_s12552, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t60 = sext i32 %t59 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12549, i64 %t60)
  ; [sparrow-valkey.adb:553:77]
  ; CALL Add
  ; apply Add (procedure)
  %t62 = getelementptr [2 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd48, 1
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12549, {ptr, ptr} %fat.64)
  ; [sparrow-valkey.adb:554:7]
  ; CALL Start
  ; apply Start (procedure)
  %t66 = getelementptr [4 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd49, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12549, {ptr, ptr} %fat.68)
  ; [sparrow-valkey.adb:555:7]
  ; FOR Queued IN  ... LOOP
  ; -- storage for loop parameter Queued
  ; -- compute range bounds
  %t69 = add i32 0, 1
  %t70 = add i32 0, 3
  ; -- loop.entry: no iteration at all if the range is null
  %Queued.range.null = icmp sgt i32 %t69, %t70
  br i1 %Queued.range.null, label %L982, label %L979, !prof !5  ; -> loop.exit / loop.init
L979:
  store i32 %t69, ptr %queued_s12554
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L980
L980:
  %t73 = load i32, ptr %queued_s12554
  ; [sparrow-valkey.adb:556:10]
  ; CALL Read_Reply
  ; apply Read_Reply (procedure)
  call void @sparrow__valkey__read_reply_s3166641221(ptr %this_s12549, ptr %answer_s12553)
  br label %L981
L981:
  %Queued.at.last = icmp eq i32 %t73, %t70
  br i1 %Queued.at.last, label %L982, label %L983  ; -> loop.exit / loop.inc
L983:
  %t77 = add nsw i32 %t73, 1
  store i32 %t77, ptr %queued_s12554
  br label %L980
L982:
  ; [sparrow-valkey.adb:558:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12549, ptr %answer_s12553)
  ; [sparrow-valkey.adb:559:7]
  ; IF statement
  ; -- evaluate condition
  %t81 = getelementptr i8, ptr %answer_s12553, i64 0  ; field
  %t82 = load i8, ptr %t81  ; .Kind
  %t84 = icmp ne i8 %t82, 5
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Lorelse_check987
Lorelse_check987:
  br i1 %t86, label %Lorelse_done986, label %Lorelse_right985
Lorelse_right985:
  ; apply Count (function)
  %t88 = call i32 @sparrow__valkey__count_s2509566663(ptr %answer_s12553)
  %t89 = add i32 0, 2
  %t90 = icmp ne i32 %t88, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Lorelse_merge988
Lorelse_merge988:
  br label %Lorelse_done986
Lorelse_done986:
  %t93 = phi i1 [ true, %Lorelse_check987 ], [ %t92, %Lorelse_merge988 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L989, label %L990  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L989:
  ; [sparrow-valkey.adb:560:10]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Unexpected (function)
  %t98 = call {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr %this_s12549, ptr %answer_s12553)
  %t99 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t98)
  call void @__ada_pend_message({ptr, ptr} %t99)
  %t100 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t100)  ; raise statement
  unreachable
L990:
  br label %L984
  ; -- END IF
L984:
  ; [sparrow-valkey.adb:562:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.102 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.102, ptr %ss.mark.101
  ; [sparrow-valkey.adb:563:10]
  ; CONST Sum : ptr
  ; apply Item (function)
  %t106 = add i32 0, 1
  %t109 = icmp sge i32 %t106, 1
  %t110 = icmp sle i32 %t106, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L992, label %L991, !prof !1
L991:
  br label %L974  ; bound check
L992:
  %t112 = call i176 @sparrow__valkey__item_s4082070171(ptr %this_s12549, ptr %answer_s12553, i32 %t106)
  store i176 %t112, ptr %t113, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %sum_s12555, ptr %t113, i64 22, i1 false)
  ; [sparrow-valkey.adb:565:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t116 = getelementptr i8, ptr %sum_s12555, i64 0  ; field
  %t117 = load i8, ptr %t116  ; .Kind
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i8 %t117, label %L996 [ i8 2, label %L994 i8 1, label %L995 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L994)
L994:
  ; [sparrow-valkey.adb:566:28]
  ; RETURN from Increment
  %t119 = getelementptr i8, ptr %sum_s12555, i64 1  ; field
  %t120 = getelementptr i8, ptr %t119, i64 9  ; field
  %t121 = load i64, ptr %t120  ; .Number
  ; bound check omitted: the operands confine the value to Long
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t121
  ; -- alternative #2 body (L995)
L995:
  ; [sparrow-valkey.adb:567:28]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Text (function)
  %t125 = call {ptr, ptr} @sparrow__valkey__text_s2337787183(ptr %this_s12549, ptr %sum_s12555)
  %t126 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t125)
  call void @__ada_pend_message({ptr, ptr} %t126)
  %t127 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t127)  ; raise statement
  unreachable
  ; -- alternative #3 body (L996)
L996:
  ; [sparrow-valkey.adb:568:28]
  ; RAISE sparrow__valkey__command_error
  ; apply To_String (function)
  ; apply Unexpected (function)
  %t130 = call {ptr, ptr} @sparrow__valkey__unexpected_s2337787183(ptr %this_s12549, ptr %sum_s12555)
  %t131 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t130)
  call void @__ada_pend_message({ptr, ptr} %t131)
  %t132 = ptrtoint ptr @__exc.sparrow__valkey__command_error to i64
  call void @__ada_raise(i64 %t132)  ; raise statement
  unreachable
  ; -- END CASE (L993)
L993:
  %ss.mark.held.133 = load { ptr, i64, i64 }, ptr %ss.mark.101
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.133)  ; secondary stack master left
  %ss.mark.held.134 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.134)  ; secondary stack master left
  br label %L997
L997:
  %t135 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t135)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Set_If_Absent
  ; [sparrow-valkey.adb:573:4]
; ============================================================
define i8 @sparrow__valkey__set_if_absent_s3835330728(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3) {
entry:
  %key_s12557 = alloca {ptr, ptr}
  %value_s12558 = alloca {ptr, ptr}
  %lifetime_s12559 = alloca i32
  %answer_s12560 = alloca [22 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L999, label %L998, !prof !1  ; stack extent probe
L998:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L999
L999:
  %this_s12556 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12557
  store {ptr, ptr} %p2, ptr %value_s12558
  store i32 %p3, ptr %lifetime_s12559
  ; [sparrow-valkey.adb:576:7]
  ; VAR Answer : ptr
  %t5 = getelementptr i8, ptr %answer_s12560, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 22, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %answer_s12560, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Kind default
  store i8 4, ptr %t8
  %t9 = getelementptr i8, ptr %t6, i64 1  ; Item
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Kind default
  store i8 6, ptr %t11
  %t12 = add i32 0, 0
  %t13 = getelementptr i8, ptr %t9, i64 9  ; Number default
  %t14 = sext i32 %t12 to i64
  store i64 %t14, ptr %t13
  %t15 = add i32 0, 1
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L1001, label %L1000, !prof !1
L1000:
  br label %L1002
L1002:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L1001:
  %t22 = getelementptr i8, ptr %t9, i64 17  ; Next default
  store i32 %t15, ptr %t22
  %t23 = getelementptr i8, ptr %t9, i64 1  ; Text
  %t24 = add i32 0, 1
  %t27 = icmp sge i32 %t24, 1
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L1004, label %L1003, !prof !1
L1003:
  br label %L1002  ; bound check
L1004:
  %t30 = getelementptr i8, ptr %t23, i64 0  ; First default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L1006, label %L1005, !prof !1
L1005:
  br label %L1002  ; bound check
L1006:
  %t37 = getelementptr i8, ptr %t23, i64 4  ; Last default
  store i32 %t31, ptr %t37
  ; [sparrow-valkey.adb:578:7]
  ; CALL Start
  ; apply Start (procedure)
  %t39 = getelementptr [3 x i8], ptr @.str58, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd50, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12556, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:578:28]
  ; CALL Add
  ; apply Add (procedure)
  %t43 = load {ptr, ptr}, ptr %key_s12557
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12556, {ptr, ptr} %t43)
  ; [sparrow-valkey.adb:578:45]
  ; CALL Add
  ; apply Add (procedure)
  %t45 = load {ptr, ptr}, ptr %value_s12558
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12556, {ptr, ptr} %t45)
  ; [sparrow-valkey.adb:578:64]
  ; CALL Add
  ; apply Add (procedure)
  %t47 = getelementptr [2 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.48 = insertvalue {ptr, ptr} undef, ptr %t47, 0
  %fat.49 = insertvalue {ptr, ptr} %fat.data.48, ptr @.bnd51, 1
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12556, {ptr, ptr} %fat.49)
  ; [sparrow-valkey.adb:579:7]
  ; IF statement
  ; -- evaluate condition
  %t50 = load i32, ptr %lifetime_s12559, !range !8
  %t51 = add i32 0, 0
  %t52 = icmp sgt i32 %t50, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L1008, label %L1009  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1008:
  ; [sparrow-valkey.adb:580:10]
  ; CALL Add
  ; apply Add (procedure)
  %t56 = getelementptr [2 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd52, 1
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12556, {ptr, ptr} %fat.58)
  ; [sparrow-valkey.adb:581:10]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t60 = load i32, ptr %lifetime_s12559, !range !8
  ; bound check omitted: the operands confine the value to Long
  %t61 = sext i32 %t60 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12556, i64 %t61)
  br label %L1007
L1009:
  br label %L1007
  ; -- END IF
L1007:
  ; [sparrow-valkey.adb:583:7]
  ; CALL Run
  ; apply Run (procedure)
  call void @sparrow__valkey__run_s3166641221(ptr %this_s12556, ptr %answer_s12560)
  ; [sparrow-valkey.adb:584:7]
  ; RETURN from Set_If_Absent
  %t65 = getelementptr i8, ptr %answer_s12560, i64 0  ; field
  %t66 = load i8, ptr %t65  ; .Kind
  %t68 = icmp eq i8 %t66, 0
  %t69 = zext i1 %t68 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t69
}


; ============================================================
; FUNCTION Expire
  ; [sparrow-valkey.adb:587:4]
; ============================================================
define i8 @sparrow__valkey__expire_s3825336290(ptr nonnull noalias dereferenceable(538) %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %key_s12562 = alloca {ptr, ptr}
  %lifetime_s12563 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1011, label %L1010, !prof !1  ; stack extent probe
L1010:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1011
L1011:
  %this_s12561 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %key_s12562
  store i32 %p2, ptr %lifetime_s12563
  ; [sparrow-valkey.adb:589:7]
  ; CALL Start
  ; apply Start (procedure)
  %t6 = getelementptr [6 x i8], ptr @.str61, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd53, 1
  call void @sparrow__valkey__start_s3122384204(ptr %this_s12561, {ptr, ptr} %fat)
  ; [sparrow-valkey.adb:590:7]
  ; CALL Add
  ; apply Add (procedure)
  %t10 = load {ptr, ptr}, ptr %key_s12562
  call void @sparrow__valkey__add_s3122384204(ptr %this_s12561, {ptr, ptr} %t10)
  ; [sparrow-valkey.adb:591:7]
  ; CALL Add
  ; apply Add (procedure)
  ; apply Long (type conversion)
  %t12 = load i32, ptr %lifetime_s12563, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  call void @sparrow__valkey__add_s2330552799(ptr %this_s12561, i64 %t13)
  ; [sparrow-valkey.adb:592:7]
  ; RETURN from Expire
  ; apply Number_Of (function)
  %t15 = call i64 @sparrow__valkey__number_of_s3606534621(ptr %this_s12561)
  %t16 = add i32 0, 1
  %t18 = sext i32 %t16 to i64
  %t17 = icmp eq i64 %t15, %t18
  %t19 = zext i1 %t17 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t19
}


; Package body elaboration
define void @sparrow__valkey___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__valkey__is_connected_s3243197883.elab  ; Is_Connected body elaborated
  store i1 true, ptr @sparrow__valkey__replies_due_s4181397617.elab  ; Replies_Due body elaborated
  store i1 true, ptr @sparrow__valkey__kind_s3476721760.elab  ; Kind body elaborated
  store i1 true, ptr @sparrow__valkey__number_s3390785695.elab  ; Number body elaborated
  store i1 true, ptr @sparrow__valkey__count_s2509566663.elab  ; Count body elaborated
  store i1 true, ptr @sparrow__valkey__server_at_s2588335536.elab  ; Server_At body elaborated
  store i1 true, ptr @sparrow__valkey__connect_s2833065568.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__valkey__close_s3557550934.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__valkey__finalize_s3557550934.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__valkey__start_s3122384204.elab  ; Start body elaborated
  store i1 true, ptr @sparrow__valkey__add_s3122384204.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__add_s2330552799.elab  ; Add body elaborated
  store i1 true, ptr @sparrow__valkey__flush_s3557550934.elab  ; Flush body elaborated
  store i1 true, ptr @sparrow__valkey__read_reply_s3166641221.elab  ; Read_Reply body elaborated
  store i1 true, ptr @sparrow__valkey__text_s2337787183.elab  ; Text body elaborated
  store i1 true, ptr @sparrow__valkey__item_s4082070171.elab  ; Item body elaborated
  store i1 true, ptr @sparrow__valkey__get_s3724478544.elab  ; Get body elaborated
  store i1 true, ptr @sparrow__valkey__set_s2930800625.elab  ; Set body elaborated
  store i1 true, ptr @sparrow__valkey__delete_s3122384204.elab  ; Delete body elaborated
  store i1 true, ptr @sparrow__valkey__exists_s2865519297.elab  ; Exists body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s4088431460.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__increment_s3767309237.elab  ; Increment body elaborated
  store i1 true, ptr @sparrow__valkey__set_if_absent_s3835330728.elab  ; Set_If_Absent body elaborated
  store i1 true, ptr @sparrow__valkey__expire_s3825336290.elab  ; Expire body elaborated
  store i1 true, ptr @sparrow__valkey.elab  ; Valkey body elaborated
  ret void
}


; String constants
@sparrow__valkey.elab = linkonce_odr global i1 false
@sparrow__valkey__server_at_s2588335536.elab = linkonce_odr global i1 false
@sparrow__valkey__is_connected_s3243197883.elab = linkonce_odr global i1 false
@sparrow__valkey__connect_s2833065568.elab = linkonce_odr global i1 false
@sparrow__valkey__close_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__replies_due_s4181397617.elab = linkonce_odr global i1 false
@sparrow__valkey__ready_s3243197883.elab = linkonce_odr global i1 false
@sparrow__valkey__get_s3724478544.elab = linkonce_odr global i1 false
@sparrow__valkey__set_s2930800625.elab = linkonce_odr global i1 false
@sparrow__valkey__delete_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__exists_s2865519297.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s4088431460.elab = linkonce_odr global i1 false
@sparrow__valkey__increment_s3767309237.elab = linkonce_odr global i1 false
@sparrow__valkey__set_if_absent_s3835330728.elab = linkonce_odr global i1 false
@sparrow__valkey__expire_s3825336290.elab = linkonce_odr global i1 false
@sparrow__valkey__start_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s3122384204.elab = linkonce_odr global i1 false
@sparrow__valkey__add_s2330552799.elab = linkonce_odr global i1 false
@sparrow__valkey__flush_s3557550934.elab = linkonce_odr global i1 false
@sparrow__valkey__read_reply_s3166641221.elab = linkonce_odr global i1 false
@sparrow__valkey__kind_s3476721760.elab = linkonce_odr global i1 false
@sparrow__valkey__text_s2337787183.elab = linkonce_odr global i1 false
@sparrow__valkey__number_s3390785695.elab = linkonce_odr global i1 false
@sparrow__valkey__count_s2509566663.elab = linkonce_odr global i1 false
@sparrow__valkey__item_s4082070171.elab = linkonce_odr global i1 false
@sparrow__valkey__finalize_s3557550934.elab = linkonce_odr global i1 false
@starts_s12435.elab = linkonce_odr global i1 false
@decoded_s12437.elab = linkonce_odr global i1 false
@whole_s12442.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [9 x i8] c"valkey://", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [8 x i8] c"redis://", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [9 x i8] c"valkey://", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [10 x i8] c"valkeys://", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [9 x i8] c"rediss://", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [10 x i8] c"valkeys://", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [49 x i8] c"a server URL starts with valkey:// or valkeys://\00", align 2
@.str8 = private unnamed_addr constant [29 x i8] c"a bad host in the server URL\00", align 2
@.str9 = private unnamed_addr constant [29 x i8] c"a bad host in the server URL\00", align 2
@.str10 = private unnamed_addr constant [37 x i8] c"a bad host or port in the server URL\00", align 2
@.str11 = private unnamed_addr constant [31 x i8] c"a bad number in the server URL\00", align 2
@.str12 = private unnamed_addr constant [31 x i8] c"a bad number in the server URL\00", align 2
@.str13 = private unnamed_addr constant [40 x i8] c"a number out of range in the server URL\00", align 2
@.str14 = private unnamed_addr constant [36 x i8] c"a broken %-escape in the server URL\00", align 2
@sparrow__valkey__fail_s3122384204.elab = linkonce_odr global i1 false
@.str15 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__valkey__send_output_s3557550934.elab = linkonce_odr global i1 false
@.str17 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [17 x i8] c"timed out sending", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@sparrow__valkey__receive_more_s3557550934.elab = linkonce_odr global i1 false
@.str21 = private unnamed_addr constant [25 x i8] c"a reply too large to hold", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [32 x i8] c"the server closed the connection", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [29 x i8] c"timed out waiting for a reply", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [1 x i8] c"[", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [1 x i8] c"]", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [32 x i8] c": the host name does not resolve", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [30 x i8] c"timed out in the TLS handshake", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [4 x i8] c"AUTH", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [6 x i8] c"SELECT", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [4 x i8] c"PING", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__valkey__end_command_s3557550934.elab = linkonce_odr global i1 false
@.str41 = private unnamed_addr constant [17 x i8] c"Add before Start\00", align 2
@.str42 = private unnamed_addr constant [26 x i8] c"commands too large to send", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@sparrow__valkey__reply_at_s2483593144.elab = linkonce_odr global i1 false
@.str43 = private unnamed_addr constant [17 x i8] c"a malformed reply", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@sparrow__valkey__run_s3166641221.elab = linkonce_odr global i1 false
@sparrow__valkey__unexpected_s2337787183.elab = linkonce_odr global i1 false
@.str44 = private unnamed_addr constant [7 x i8] c"valkey ", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [16 x i8] c": an unexpected ", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.enum_lit1_0 = private unnamed_addr constant [7 x i8] c"STATUS\00"
@.enum_lit1_1 = private unnamed_addr constant [6 x i8] c"ERROR\00"
@.enum_lit1_2 = private unnamed_addr constant [7 x i8] c"NUMBER\00"
@.enum_lit1_3 = private unnamed_addr constant [5 x i8] c"TEXT\00"
@.enum_lit1_4 = private unnamed_addr constant [4 x i8] c"NIL\00"
@.enum_lit1_5 = private unnamed_addr constant [5 x i8] c"LIST\00"
@.enum_lit1 = private unnamed_addr constant [6 x {ptr, i32}] [{ptr, i32} {ptr @.enum_lit1_0, i32 6}, {ptr, i32} {ptr @.enum_lit1_1, i32 5}, {ptr, i32} {ptr @.enum_lit1_2, i32 6}, {ptr, i32} {ptr @.enum_lit1_3, i32 4}, {ptr, i32} {ptr @.enum_lit1_4, i32 3}, {ptr, i32} {ptr @.enum_lit1_5, i32 4}]
@.str46 = private unnamed_addr constant [6 x i8] c" reply", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [3 x i8] c"SET", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [2 x i8] c"EX", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [3 x i8] c"DEL", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@sparrow__valkey__number_of_s3606534621.elab = linkonce_odr global i1 false
@.str51 = private unnamed_addr constant [6 x i8] c"EXISTS", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [6 x i8] c"INCRBY", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [5 x i8] c"MULTI", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [6 x i8] c"INCRBY", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [6 x i8] c"EXPIRE", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [2 x i8] c"NX", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [4 x i8] c"EXEC", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [3 x i8] c"SET", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [2 x i8] c"NX", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [2 x i8] c"EX", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [6 x i8] c"EXPIRE", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1407, label %L1406, !prof !1  ; stack extent probe
L1406:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1407
L1407:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1409, label %L1408, !prof !1
L1408:
  br label %L1410
L1410:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1409:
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
define linkonce_odr void @sparrow__strings__str_unbound.finalize(ptr %0) personality ptr @__ada_personality {
entry:
  %t3 = alloca ptr
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L1581
L1583:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1582
L1581:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1585 unwind label %L1584
L1585:
  br label %L1586
L1584:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1583
L1582:
  store i8 1, ptr @__finalize_failed
  br label %L1586
L1586:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__valkey__server.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 81  ; Trust_File
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 52  ; Password
  call void @sparrow__strings__str_unbound.finalize(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 28  ; User
  call void @sparrow__strings__str_unbound.finalize(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 0  ; Host
  call void @sparrow__strings__str_unbound.finalize(ptr %t5)
  ret void
}

declare void @sparrow__tls__send_s4091191834(ptr nonnull dereferenceable(212), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__send_s3252951851(i64, {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__io__message_s3648455260(ptr nonnull readonly dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__tls__receive_s4091191834(ptr nonnull dereferenceable(212), ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__receive_s3252951851(i64, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4))  ; SEPARATE-boundary callee
declare void @sparrow__io__sockets__connect_s2480532474(ptr nonnull readonly dereferenceable(17), i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5), i64)  ; SEPARATE-boundary callee
declare void @sparrow__tls__open_client_s2706797692(ptr nonnull dereferenceable(213), i8, {ptr, ptr}, i8)  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_open_s3542379335(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr nonnull readonly dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__tls__start_client_s3993820098(ptr nonnull dereferenceable(212), ptr nonnull readonly dereferenceable(213), i64, {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__tls__handshake_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare i8 @sparrow__tls__is_active_s2251480440(ptr nonnull readonly dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__shut_down_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
declare void @sparrow__tls__free_s2356184169(ptr nonnull dereferenceable(212))  ; SEPARATE-boundary callee
declare void @sparrow__tls__close_s4137191494(ptr nonnull dereferenceable(213))  ; SEPARATE-boundary callee
declare void @sparrow__io__close_s2769315645(i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__valkey_protocol__append_argument_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr}, i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
