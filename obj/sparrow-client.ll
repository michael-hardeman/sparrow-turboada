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

define linkonce_odr void @__ada_prot_unlock(ptr %po) {
  %lw = getelementptr i8, ptr %po, i64 0  ; Protected_Header.LOCK_WORD
  %lp = getelementptr i8, ptr %po, i64 4  ; Protected_Header.LOCK_PARKED
  call void @__ada_unlock_word(ptr %lw, ptr %lp)
  ret void
}

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__client__request_error = linkonce_odr constant [29 x i8] c"SPARROW.CLIENT.REQUEST_ERROR\00"



; External Ada subprogram declarations
declare void @sparrow__chunked__decode_s2643381909(ptr nonnull dereferenceable(34), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(8))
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
@sparrow__io__no_descriptor = external global i64
@sparrow__io__no_error = external global ptr
declare {ptr, ptr} @sparrow__io__message_s3648455260(ptr nonnull readonly dereferenceable(5))
declare void @sparrow__io__close_s2769315645(i64)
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
@sparrow__io__sockets__version_4 = external global i8
@sparrow__io__sockets__version_6 = external global i8
@sparrow__io__sockets__any_ipv4 = external global ptr
@sparrow__io__sockets__any_ipv6 = external global ptr
@sparrow__io__sockets__loopback = external global ptr
@sparrow__io__sockets__loopback_ipv6 = external global ptr
declare void @sparrow__io__sockets__parse_address_s2468842835({ptr, ptr}, ptr nonnull dereferenceable(17), ptr nonnull dereferenceable(1))
declare void @sparrow__io__sockets__resolve_s2468842835({ptr, ptr}, ptr nonnull dereferenceable(17), ptr nonnull dereferenceable(1))
declare void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4))
declare i8 @sparrow__io__sockets__shares_ports_s2215151940()
declare void @sparrow__io__sockets__open_listener_s3061630723(ptr nonnull readonly dereferenceable(17), i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5), i8, i32)
declare void @sparrow__io__sockets__accept_client_s2627131892(i64, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5))
declare void @sparrow__io__sockets__accept_client_s3563655129(i64, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(17), ptr nonnull dereferenceable(5))
declare void @sparrow__io__sockets__connect_s2480532474(ptr nonnull readonly dereferenceable(17), i32, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(5), i64)
declare void @sparrow__io__sockets__set_timeout_s3704239990(i64, i64)
declare void @sparrow__io__sockets__receive_s3252951851(i64, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))
declare void @sparrow__io__sockets__send_s3252951851(i64, {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))
declare void @sparrow__io__sockets__send_pair_s2564543275(i64, {ptr, ptr}, {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(5))
declare i64 @sparrow__times__to_seconds_s4180690285(i64)
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)
declare i192 @sparrow__times__rfc3339_s3411323312(i64)
declare void @sparrow__times__parse_rfc3339_s3688438107({ptr, ptr}, ptr nonnull dereferenceable(8), ptr nonnull dereferenceable(1))
declare i232 @sparrow__times__http_date_s3849867844(i64)
declare i8 @sparrow__tls__is_open_s3542379335(ptr nonnull readonly dereferenceable(213))
declare void @sparrow__tls__open_server_s4140012450(ptr nonnull dereferenceable(213), {ptr, ptr}, {ptr, ptr}, i8, i8)
declare void @sparrow__tls__open_client_s2706797692(ptr nonnull dereferenceable(213), i8, {ptr, ptr}, i8)
declare void @sparrow__tls__close_s4137191494(ptr nonnull dereferenceable(213))
declare {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr nonnull readonly dereferenceable(213))
declare i8 @sparrow__tls__is_active_s2251480440(ptr nonnull readonly dereferenceable(212))
declare void @sparrow__tls__start_server_s3450594372(ptr nonnull dereferenceable(212), ptr nonnull readonly dereferenceable(213), i64)
declare void @sparrow__tls__start_client_s3993820098(ptr nonnull dereferenceable(212), ptr nonnull readonly dereferenceable(213), i64, {ptr, ptr})
declare void @sparrow__tls__handshake_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))
declare void @sparrow__tls__receive_s4091191834(ptr nonnull dereferenceable(212), ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare i8 @sparrow__tls__has_pending_s2251480440(ptr nonnull readonly dereferenceable(212))
declare void @sparrow__tls__send_s4091191834(ptr nonnull dereferenceable(212), {ptr, ptr}, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))
declare void @sparrow__tls__shut_down_s2909406275(ptr nonnull dereferenceable(212), ptr nonnull dereferenceable(1))
declare void @sparrow__tls__free_s2356184169(ptr nonnull dereferenceable(212))
declare i8 @sparrow__tls__negotiated_version_s3794030932(ptr nonnull readonly dereferenceable(212))
declare {ptr, ptr} @sparrow__tls__negotiated_protocol_s2996809841(ptr nonnull readonly dereferenceable(212))
declare {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr nonnull readonly dereferenceable(212))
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

  ; [sparrow-client.ads:32:4]
  ; CONST Max_Redirects : i32
  ; [sparrow-client.ads:34:4]
  ; CONST Default_Settings : ptr
@sparrow__client__default_settings = global [29 x i8] zeroinitializer, align 8
  ; [sparrow-client.ads:82:4]
  ; CONST Form_Media_Type : {ptr, ptr}
@sparrow__client__form_media_type.data = linkonce_odr constant [33 x i8] c"application/x-www-form-urlencoded"
@sparrow__client__form_media_type.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 33 }
@sparrow__client__form_media_type = linkonce_odr constant {ptr, ptr} { ptr @sparrow__client__form_media_type.data, ptr @sparrow__client__form_media_type.bounds }

; ============================================================
; FUNCTION Form_Pair
  ; [sparrow-client.ads:88:4]
; ============================================================
define {ptr, ptr} @sparrow__client__form_pair_s2676459095({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %name_s12270 = alloca {ptr, ptr}
  %value_s12271 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %name_s12270
  store {ptr, ptr} %p1, ptr %value_s12271
  ; [sparrow-client.ads:88:82]
  ; RETURN from Form_Pair
  ; apply Url_Encode (function)
  %t5 = load {ptr, ptr}, ptr %name_s12270
  %t6 = call {ptr, ptr} @sparrow__client__url_encode_s2511072277({ptr, ptr} %t5)
  %t7 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  ; apply Url_Encode (function)
  %t10 = load {ptr, ptr}, ptr %value_s12271
  %t11 = call {ptr, ptr} @sparrow__client__url_encode_s2511072277({ptr, ptr} %t10)
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L4:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}

  ; [sparrow-client.adb:19:4]
  ; CONST Max_Head_Length : i32
  ; [sparrow-client.adb:20:4]
  ; CONST Read_Size : i32
  ; [sparrow-client.adb:21:4]
  ; CONST Max_Addresses : i32
  ; [sparrow-client.adb:24:4]
  ; VAR System_Trust : ptr
@sparrow__client__system_trust = global [213 x i8] zeroinitializer, align 8
; Protected object: Trust_Opening
@sparrow__client__trust_opening = global [56 x i8] zeroinitializer, align 8  ; protected object

; Protected body: Trust_Opening

; ============================================================
; PROCEDURE Open
  ; [sparrow-client.adb:31:7]
; ============================================================
define void @sparrow__client__trust_opening__open_s4196202084(ptr %__po, ptr nonnull noalias nocapture dereferenceable(1) %p0) {
entry:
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
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %opened_s12319 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:32:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t7 = call i8 @sparrow__tls__is_open_s3542379335(ptr @sparrow__client__system_trust)
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br i1 %t11, label %L9, label %L10  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L9:
  ; [sparrow-client.adb:33:13]
  ; CALL Open_Client
  ; apply Open_Client (procedure)
  %t14 = getelementptr [0 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  call void @sparrow__tls__open_client_s2706797692(ptr @sparrow__client__system_trust, i8 0, {ptr, ptr} %fat, i8 0)
  br label %L8
L10:
  br label %L8
  ; -- END IF
L8:
  ; [sparrow-client.adb:35:10]
  ; ASSIGN Opened :=
  ; apply Is_Open (function)
  %t19 = call i8 @sparrow__tls__is_open_s3542379335(ptr @sparrow__client__system_trust)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t19, ptr %opened_s12319  ; assignment
  ret void
}


; ============================================================
; FUNCTION Is_Token
  ; [sparrow-client.adb:42:4]
; ============================================================
define i8 @sparrow__client__is_token_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s12321 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %symbol_s12321
  ; [sparrow-client.adb:43:14]
  ; RETURN from Is_Token
  %t5 = load i8, ptr %symbol_s12321
  store i1 true, ptr %t6
  %t7 = add i8 0, 97
  %t8 = add i8 0, 122
  %t9 = zext i8 %t5 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = zext i8 %t8 to i32
  %t12 = icmp sge i32 %t9, %t10
  %t13 = icmp sle i32 %t9, %t11
  %t14 = and i1 %t12, %t13
  %t15 = xor i1 %t14, 1
  %t16 = load i1, ptr %t6
  %t17 = and i1 %t16, %t15
  store i1 %t17, ptr %t6
  %t18 = load i1, ptr %t6
  br i1 %t18, label %L14, label %L13  ; try the next choice while none has matched
L14:
  %t19 = add i8 0, 65
  %t20 = add i8 0, 90
  %t21 = zext i8 %t5 to i32
  %t22 = zext i8 %t19 to i32
  %t23 = zext i8 %t20 to i32
  %t24 = icmp sge i32 %t21, %t22
  %t25 = icmp sle i32 %t21, %t23
  %t26 = and i1 %t24, %t25
  %t27 = xor i1 %t26, 1
  %t28 = load i1, ptr %t6
  %t29 = and i1 %t28, %t27
  store i1 %t29, ptr %t6
  %t30 = load i1, ptr %t6
  br i1 %t30, label %L15, label %L13  ; try the next choice while none has matched
L15:
  %t31 = add i8 0, 48
  %t32 = add i8 0, 57
  %t33 = zext i8 %t5 to i32
  %t34 = zext i8 %t31 to i32
  %t35 = zext i8 %t32 to i32
  %t36 = icmp sge i32 %t33, %t34
  %t37 = icmp sle i32 %t33, %t35
  %t38 = and i1 %t36, %t37
  %t39 = xor i1 %t38, 1
  %t40 = load i1, ptr %t6
  %t41 = and i1 %t40, %t39
  store i1 %t41, ptr %t6
  %t42 = load i1, ptr %t6
  br i1 %t42, label %L16, label %L13  ; try the next choice while none has matched
L16:
  %t43 = add i8 0, 33
  %t44 = icmp eq i8 %t5, %t43
  %t45 = xor i1 %t44, 1
  %t46 = load i1, ptr %t6
  %t47 = and i1 %t46, %t45
  store i1 %t47, ptr %t6
  %t48 = load i1, ptr %t6
  br i1 %t48, label %L17, label %L13  ; try the next choice while none has matched
L17:
  %t49 = add i8 0, 35
  %t50 = icmp eq i8 %t5, %t49
  %t51 = xor i1 %t50, 1
  %t52 = load i1, ptr %t6
  %t53 = and i1 %t52, %t51
  store i1 %t53, ptr %t6
  %t54 = load i1, ptr %t6
  br i1 %t54, label %L18, label %L13  ; try the next choice while none has matched
L18:
  %t55 = add i8 0, 36
  %t56 = icmp eq i8 %t5, %t55
  %t57 = xor i1 %t56, 1
  %t58 = load i1, ptr %t6
  %t59 = and i1 %t58, %t57
  store i1 %t59, ptr %t6
  %t60 = load i1, ptr %t6
  br i1 %t60, label %L19, label %L13  ; try the next choice while none has matched
L19:
  %t61 = add i8 0, 37
  %t62 = icmp eq i8 %t5, %t61
  %t63 = xor i1 %t62, 1
  %t64 = load i1, ptr %t6
  %t65 = and i1 %t64, %t63
  store i1 %t65, ptr %t6
  %t66 = load i1, ptr %t6
  br i1 %t66, label %L20, label %L13  ; try the next choice while none has matched
L20:
  %t67 = add i8 0, 38
  %t68 = icmp eq i8 %t5, %t67
  %t69 = xor i1 %t68, 1
  %t70 = load i1, ptr %t6
  %t71 = and i1 %t70, %t69
  store i1 %t71, ptr %t6
  %t72 = load i1, ptr %t6
  br i1 %t72, label %L21, label %L13  ; try the next choice while none has matched
L21:
  %t73 = add i8 0, 39
  %t74 = icmp eq i8 %t5, %t73
  %t75 = xor i1 %t74, 1
  %t76 = load i1, ptr %t6
  %t77 = and i1 %t76, %t75
  store i1 %t77, ptr %t6
  %t78 = load i1, ptr %t6
  br i1 %t78, label %L22, label %L13  ; try the next choice while none has matched
L22:
  %t79 = add i8 0, 42
  %t80 = icmp eq i8 %t5, %t79
  %t81 = xor i1 %t80, 1
  %t82 = load i1, ptr %t6
  %t83 = and i1 %t82, %t81
  store i1 %t83, ptr %t6
  %t84 = load i1, ptr %t6
  br i1 %t84, label %L23, label %L13  ; try the next choice while none has matched
L23:
  %t85 = add i8 0, 43
  %t86 = icmp eq i8 %t5, %t85
  %t87 = xor i1 %t86, 1
  %t88 = load i1, ptr %t6
  %t89 = and i1 %t88, %t87
  store i1 %t89, ptr %t6
  %t90 = load i1, ptr %t6
  br i1 %t90, label %L24, label %L13  ; try the next choice while none has matched
L24:
  %t91 = add i8 0, 45
  %t92 = icmp eq i8 %t5, %t91
  %t93 = xor i1 %t92, 1
  %t94 = load i1, ptr %t6
  %t95 = and i1 %t94, %t93
  store i1 %t95, ptr %t6
  %t96 = load i1, ptr %t6
  br i1 %t96, label %L25, label %L13  ; try the next choice while none has matched
L25:
  %t97 = add i8 0, 46
  %t98 = icmp eq i8 %t5, %t97
  %t99 = xor i1 %t98, 1
  %t100 = load i1, ptr %t6
  %t101 = and i1 %t100, %t99
  store i1 %t101, ptr %t6
  %t102 = load i1, ptr %t6
  br i1 %t102, label %L26, label %L13  ; try the next choice while none has matched
L26:
  %t103 = add i8 0, 94
  %t104 = icmp eq i8 %t5, %t103
  %t105 = xor i1 %t104, 1
  %t106 = load i1, ptr %t6
  %t107 = and i1 %t106, %t105
  store i1 %t107, ptr %t6
  %t108 = load i1, ptr %t6
  br i1 %t108, label %L27, label %L13  ; try the next choice while none has matched
L27:
  %t109 = add i8 0, 95
  %t110 = icmp eq i8 %t5, %t109
  %t111 = xor i1 %t110, 1
  %t112 = load i1, ptr %t6
  %t113 = and i1 %t112, %t111
  store i1 %t113, ptr %t6
  %t114 = load i1, ptr %t6
  br i1 %t114, label %L28, label %L13  ; try the next choice while none has matched
L28:
  %t115 = add i8 0, 96
  %t116 = icmp eq i8 %t5, %t115
  %t117 = xor i1 %t116, 1
  %t118 = load i1, ptr %t6
  %t119 = and i1 %t118, %t117
  store i1 %t119, ptr %t6
  %t120 = load i1, ptr %t6
  br i1 %t120, label %L29, label %L13  ; try the next choice while none has matched
L29:
  %t121 = add i8 0, 124
  %t122 = icmp eq i8 %t5, %t121
  %t123 = xor i1 %t122, 1
  %t124 = load i1, ptr %t6
  %t125 = and i1 %t124, %t123
  store i1 %t125, ptr %t6
  %t126 = load i1, ptr %t6
  br i1 %t126, label %L30, label %L13  ; try the next choice while none has matched
L30:
  %t127 = add i8 0, 126
  %t128 = icmp eq i8 %t5, %t127
  %t129 = xor i1 %t128, 1
  %t130 = load i1, ptr %t6
  %t131 = and i1 %t130, %t129
  store i1 %t131, ptr %t6
  br label %L13
L13:
  %t132 = load i1, ptr %t6
  %t133 = xor i1 %t132, 1
  %t134 = zext i1 %t133 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t134
}


; ============================================================
; FUNCTION Is_Field_Text
  ; [sparrow-client.adb:46:4]
; ============================================================
define i8 @sparrow__client__is_field_text_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12323 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12480 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12323
  ; [sparrow-client.adb:47:7]
  ; RETURN from Is_Field_Text
  ; [sparrow-client.adb:47:7]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-client.adb:47:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12323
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
  br i1 %Symbol.none, label %L38, label %L35, !prof !5  ; -> loop.exit / loop.init
L35:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L36
L36:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12480  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12480  ; renamed address
  %t27 = load i8, ptr %t28
  %t29 = add i8 0, 32
  %t30 = icmp uge i8 %t27, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check41
Lorelse_check41:
  br i1 %t32, label %Lorelse_done40, label %Lorelse_right39
Lorelse_right39:
  %t34 = load ptr, ptr %symbol__component_s12480  ; renamed address
  %t33 = load i8, ptr %t34
  %t36 = icmp eq i8 %t33, 9
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Lorelse_merge42
Lorelse_merge42:
  br label %Lorelse_done40
Lorelse_done40:
  %t39 = phi i1 [ true, %Lorelse_check41 ], [ %t38, %Lorelse_merge42 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Landthen_check45
Landthen_check45:
  br i1 %t41, label %Landthen_right43, label %Landthen_done44
Landthen_right43:
  %t43 = load ptr, ptr %symbol__component_s12480  ; renamed address
  %t42 = load i8, ptr %t43
  %t45 = add i32 0, 127
  %t46 = icmp slt i32 %t45, 0
  br i1 %t46, label %L48, label %L46, !prof !0
L46:
  %t47 = icmp sgt i32 %t45, 255
  br i1 %t47, label %L48, label %L47, !prof !0
L48:
  br label %L49
L49:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t48)  ; 'VAL
  unreachable
L47:
  %t49 = trunc i32 %t45 to i8
  %t50 = icmp ne i8 %t42, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Landthen_merge50
Landthen_merge50:
  br label %Landthen_done44
Landthen_done44:
  %t53 = phi i1 [ false, %Landthen_check45 ], [ %t52, %Landthen_merge50 ]
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L51, label %L52  ; the predicate decides / the domain goes on
L52:
  br label %L34
L51:
  br label %L37
L37:
  %t56 = icmp eq i64 %t25, %Symbol.last
  br i1 %t56, label %L38, label %L53  ; -> loop.exit / loop.inc
L53:
  %t57 = add nsw i64 %t25, 1
  store i64 %t57, ptr %t7
  br label %L36
L38:
  br label %L33
  ; -- the predicate decided the value before the domain ran out
L34:
  store i8 0, ptr %t6
  br label %L33
L33:
  %t58 = load i8, ptr %t6
  ret i8 %t58
}


; ============================================================
; FUNCTION Checked_Headers
  ; [sparrow-client.adb:50:4]
; ============================================================
define {ptr, ptr} @sparrow__client__checked_headers_s2511072277({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %headers_s12327 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12328 = alloca [24 x i8], align 8  ; record type
  %start_s12329 = alloca i32
  %index_s12330 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.96 = alloca { ptr, i64, i64 }
  %last_s12331 = alloca i32
  %ss.mark.157 = alloca { ptr, i64, i64 }
  %line__renamed_addr_s12332 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t187 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %colon_s12334 = alloca i32
  %position_s12335 = alloca i32  ; loop parameter
  %t232 = alloca i8
  %symbol__component_s12482 = alloca ptr  ; the component this iteration names
  %t233 = alloca i64  ; which component the iteration is at
  %a.bounds.slot.266 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.349 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.420 = alloca { ptr, i64, i64 }
  %name_s12338 = alloca {ptr, ptr}
  %a.bounds.slot.454 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.477 = alloca [2 x i32]  ; bounds for 1 dims
  %t604 = alloca i8
  %t613 = alloca i8
  %t715 = alloca ptr
  %t730 = alloca ptr
  %t740 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L55, label %L54, !prof !1  ; stack extent probe
L54:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L55
L55:
  store {ptr, ptr} %p0, ptr %headers_s12327
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L56
L58:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L57
L56:
  ; [sparrow-client.adb:51:7]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12328, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12328, i64 0
  %t11 = inttoptr i64 0 to ptr
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Data default
  %t14 = icmp eq ptr %t11, null
  br i1 %t14, label %L61, label %L60
L60:
  %t15 = load {ptr, ptr}, ptr %t11
  br label %L62
L61:
  br label %L62
L62:
  %t13 = phi {ptr, ptr} [ %t15, %L60 ], [ zeroinitializer, %L61 ]
  store {ptr, ptr} %t13, ptr %t12
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L64, label %L63, !prof !1
L63:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L64:
  %t25 = getelementptr i8, ptr %t10, i64 20  ; Last default
  store i32 %t16, ptr %t25
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12328)
          to label %L65 unwind label %L59
L65:
  store i32 1, ptr %t5
  ; [sparrow-client.adb:52:7]
  ; VAR Start : i32
  %t28 = load {ptr, ptr}, ptr %headers_s12327
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12329
  ; [sparrow-client.adb:54:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t33 = load {ptr, ptr}, ptr %headers_s12327
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %t38 = load {ptr, ptr}, ptr %headers_s12327
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.39, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L66, label %L67, !prof !0
L66:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; arithmetic overflow
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L67:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.36, %t45
  br i1 %Index.range.null, label %L71, label %L68, !prof !5  ; -> loop.exit / loop.init
L68:
  store i32 %a1.first.36, ptr %index_s12330
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L69
L69:
  %t52 = load i32, ptr %index_s12330
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:55:10]
  ; IF statement
  ; -- evaluate condition
  %t55 = load i32, ptr %index_s12330, !range !7
  %t57 = load {ptr, ptr}, ptr %headers_s12327
  %a.bounds.58 = extractvalue {ptr, ptr} %t57, 1
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = icmp sgt i32 %t55, %a1.last.60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Lorelse_check75
Lorelse_check75:
  br i1 %t63, label %Lorelse_done74, label %Lorelse_right73
Lorelse_right73:
  ; apply Headers (symbol)
  %t64 = load {ptr, ptr}, ptr %headers_s12327
  %a.data = extractvalue {ptr, ptr} %t64, 0
  %a.bounds.66 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %t71 = load i32, ptr %index_s12330, !range !7
  %a.last = sext i32 %t71 to i64
  %t73 = sext i32 %a1.first.68 to i64
  %t74 = sext i32 %a1.last.70 to i64
  %index.offset = sub i64 %a.last, %t73  ; index - first
  %t76 = sub i64 %t74, %t73
  %t77 = add i64 %t76, 1
  %t78 = icmp slt i64 %t77, 1
  %index.room = select i1 %t78, i64 0, i64 %t77  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L76, label %L77, !prof !0
L76:
  %t81 = ptrtoint ptr @__exc.constraint_error to i64
  %t82 = inttoptr i64 %t81 to ptr
  store ptr %t82, ptr @__current_exception  ; index check failed
  %t83 = load ptr, ptr @__pending_detail
  store ptr %t83, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L77:
  %t84 = sext i32 %t71 to i64
  %t85 = sext i32 %a1.first.68 to i64
  %elt.offset = sub nsw i64 %t84, %t85  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t90 = icmp eq i8 %a.elt, 10
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Lorelse_merge78
Lorelse_merge78:
  br label %Lorelse_done74
Lorelse_done74:
  %t93 = phi i1 [ true, %Lorelse_check75 ], [ %t92, %Lorelse_merge78 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L79, label %L80  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L79:
  ; [sparrow-client.adb:56:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.97 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.97, ptr %ss.mark.96
  ; [sparrow-client.adb:57:16]
  ; VAR Last : i32
  %t98 = load i32, ptr %index_s12330, !range !7
  %t99 = add i32 0, 1
  %t101 = sub nsw i32 %t98, %t99  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t101, ptr %last_s12331
  ; [sparrow-client.adb:59:16]
  ; IF statement
  ; -- evaluate condition
  %t102 = load i32, ptr %last_s12331, !range !8
  %t103 = load i32, ptr %start_s12329, !range !7
  %t104 = icmp sge i32 %t102, %t103
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_check84
Landthen_check84:
  br i1 %t106, label %Landthen_right82, label %Landthen_done83
Landthen_right82:
  ; apply Headers (symbol)
  %t107 = load {ptr, ptr}, ptr %headers_s12327
  %a.data.108 = extractvalue {ptr, ptr} %t107, 0
  %a.bounds.109 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = load i32, ptr %last_s12331, !range !8
  %a.last.115 = sext i32 %t114 to i64
  %t116 = sext i32 %a1.first.111 to i64
  %t117 = sext i32 %a1.last.113 to i64
  %index.offset.118 = sub i64 %a.last.115, %t116  ; index - first
  %t119 = sub i64 %t117, %t116
  %t120 = add i64 %t119, 1
  %t121 = icmp slt i64 %t120, 1
  %index.room.122 = select i1 %t121, i64 0, i64 %t120  ; the elements
  %index.outside.123 = icmp uge i64 %index.offset.118, %index.room.122
  br i1 %index.outside.123, label %L85, label %L86, !prof !0
L85:
  %t124 = ptrtoint ptr @__exc.constraint_error to i64
  %t125 = inttoptr i64 %t124 to ptr
  store ptr %t125, ptr @__current_exception  ; index check failed
  %t126 = load ptr, ptr @__pending_detail
  store ptr %t126, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L86:
  %t127 = sext i32 %t114 to i64
  %t128 = sext i32 %a1.first.111 to i64
  %elt.offset.129 = sub nsw i64 %t127, %t128  ; index - A'FIRST
  %a.elt.addr.130 = getelementptr inbounds i8, ptr %a.data.108, i64 %elt.offset.129  ; &A (I)
  %a.elt.131 = load i8, ptr %a.elt.addr.130  ; A (I)
  %t133 = icmp eq i8 %a.elt.131, 13
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br label %Landthen_merge87
Landthen_merge87:
  br label %Landthen_done83
Landthen_done83:
  %t136 = phi i1 [ false, %Landthen_check84 ], [ %t135, %Landthen_merge87 ]
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L88, label %L89  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L88:
  ; [sparrow-client.adb:60:19]
  ; ASSIGN Last :=
  %t139 = load i32, ptr %last_s12331, !range !8
  %t140 = add i32 0, 1
  %t142 = sub nsw i32 %t139, %t140  ; wrapping here is erroneous or impossible
  %t146 = icmp sge i32 %t142, 0
  %t147 = icmp sle i32 %t142, 2147483647
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L91, label %L90, !prof !1
L90:
  %t149 = ptrtoint ptr @__exc.constraint_error to i64
  %t150 = inttoptr i64 %t149 to ptr
  store ptr %t150, ptr @__current_exception  ; bound check
  %t151 = load ptr, ptr @__pending_detail
  store ptr %t151, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L91:
  store i32 %t142, ptr %last_s12331  ; assignment
  br label %L81
L89:
  br label %L81
  ; -- END IF
L81:
  ; [sparrow-client.adb:62:16]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i32, ptr %last_s12331, !range !8
  %t153 = load i32, ptr %start_s12329, !range !7
  %t154 = icmp sge i32 %t152, %t153
  %t155 = zext i1 %t154 to i8
  %t156 = icmp ne i8 %t155, 0
  br i1 %t156, label %L93, label %L94  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L93:
  ; [sparrow-client.adb:63:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.158 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.158, ptr %ss.mark.157
  ; apply Headers (symbol)
  %t159 = load {ptr, ptr}, ptr %headers_s12327
  %a.data.160 = extractvalue {ptr, ptr} %t159, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %t159, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t166 = load i32, ptr %start_s12329, !range !7
  %t167 = load i32, ptr %last_s12331, !range !8
  %t168 = icmp slt i32 %t166, %a1.first.163
  %t169 = icmp sgt i32 %t166, %a1.last.165
  %t170 = or i1 %t168, %t169
  %t171 = icmp slt i32 %t167, %a1.first.163
  %t172 = or i1 %t170, %t171
  %t173 = icmp sgt i32 %t167, %a1.last.165
  %t174 = or i1 %t172, %t173
  %t175 = icmp sle i32 %t166, %t167
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L95, label %L96, !prof !0
L95:
  %t177 = ptrtoint ptr @__exc.constraint_error to i64
  %t178 = inttoptr i64 %t177 to ptr
  store ptr %t178, ptr @__current_exception  ; slice bound outside array
  %t179 = load ptr, ptr @__pending_detail
  store ptr %t179, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L96:
  %t180 = sub i32 %t166, %a1.first.163
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.160, i32 %t180  ; &A (slice'FIRST)
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t166, ptr %a1.first.addr.183
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t167, ptr %a1.last.addr.184
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t187
  store ptr %t187, ptr %line__renamed_addr_s12332
  ; [sparrow-client.adb:65:22]
  ; VAR Colon : i32
  %t188 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t188, ptr %colon_s12334
  ; [sparrow-client.adb:67:22]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t189 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.190 = load {ptr, ptr}, ptr %t189
  %a.bounds.191 = extractvalue {ptr, ptr} %fat.190, 1
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.191, i32 0
  %a1.first.193 = load i32, ptr %a1.first.addr.192
  %a1.last.addr.194 = getelementptr inbounds i32, ptr %a.bounds.191, i32 1
  %a1.last.195 = load i32, ptr %a1.last.addr.194
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.193, %a1.last.195
  br i1 %Position.range.null, label %L100, label %L97, !prof !5  ; -> loop.exit / loop.init
L97:
  store i32 %a1.first.193, ptr %position_s12335
  %iteration.mark.197 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
L98:
  %t198 = load i32, ptr %position_s12335
  ; [sparrow-client.adb:68:25]
  ; IF statement
  ; -- evaluate condition
  ; apply Line (symbol)
  %t199 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.200 = load {ptr, ptr}, ptr %t199
  %a.data.201 = extractvalue {ptr, ptr} %fat.200, 0
  %a.bounds.202 = extractvalue {ptr, ptr} %fat.200, 1
  %a1.first.addr.203 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  %a1.first.204 = load i32, ptr %a1.first.addr.203
  %a1.last.addr.205 = getelementptr inbounds i32, ptr %a.bounds.202, i32 1
  %a1.last.206 = load i32, ptr %a1.last.addr.205
  %t207 = load i32, ptr %position_s12335, !range !7
  %t208 = sext i32 %t207 to i64
  %t209 = sext i32 %a1.first.204 to i64
  %elt.offset.210 = sub nsw i64 %t208, %t209  ; index - A'FIRST
  %a.elt.addr.211 = getelementptr inbounds i8, ptr %a.data.201, i64 %elt.offset.210  ; &A (I)
  %a.elt.212 = load i8, ptr %a.elt.addr.211  ; A (I)
  %t213 = add i8 0, 58
  %t214 = icmp eq i8 %a.elt.212, %t213
  %t215 = zext i1 %t214 to i8
  %t216 = icmp ne i8 %t215, 0
  br i1 %t216, label %L102, label %L103  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L102:
  ; [sparrow-client.adb:69:28]
  ; ASSIGN Colon :=
  %t217 = load i32, ptr %position_s12335, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t217, ptr %colon_s12334  ; assignment
  ; [sparrow-client.adb:70:28]
  ; EXIT (innermost loop)
  br label %L100  ; unconditional exit
L103:
  br label %L101
  ; -- END IF
L101:
  br label %L99
L99:
  %Position.at.last = icmp eq i32 %t198, %a1.last.195
  br i1 %Position.at.last, label %L100, label %L104  ; -> loop.exit / loop.inc
L104:
  %t220 = add nsw i32 %t198, 1
  store i32 %t220, ptr %position_s12335
  br label %L98
L100:
  ; [sparrow-client.adb:73:22]
  ; IF statement
  ; -- evaluate condition
  %t221 = load i32, ptr %colon_s12334, !range !8
  %t223 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.224 = load {ptr, ptr}, ptr %t223
  %a.bounds.225 = extractvalue {ptr, ptr} %fat.224, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %t228 = icmp sle i32 %t221, %a1.first.227
  %t229 = zext i1 %t228 to i8
  %t230 = icmp ne i8 %t229, 0
  br label %Lorelse_check108
Lorelse_check108:
  br i1 %t230, label %Lorelse_done107, label %Lorelse_right106
Lorelse_right106:
  ; [sparrow-client.adb:74:33]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t232
  ; [sparrow-client.adb:74:33]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  ; apply Line (symbol)
  %t234 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.235 = load {ptr, ptr}, ptr %t234
  %a.data.236 = extractvalue {ptr, ptr} %fat.235, 0
  %a.bounds.237 = extractvalue {ptr, ptr} %fat.235, 1
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.239 = load i32, ptr %a1.first.addr.238
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.241 = load i32, ptr %a1.last.addr.240
  %t243 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.244 = load {ptr, ptr}, ptr %t243
  %a.bounds.245 = extractvalue {ptr, ptr} %fat.244, 1
  %a1.first.addr.246 = getelementptr inbounds i32, ptr %a.bounds.245, i32 0
  %a1.first.247 = load i32, ptr %a1.first.addr.246
  %t248 = load i32, ptr %colon_s12334, !range !8
  %t249 = add i32 0, 1
  %t251 = sub nsw i32 %t248, %t249  ; wrapping here is erroneous or impossible
  %t252 = icmp slt i32 %a1.first.247, %a1.first.239
  %t253 = icmp sgt i32 %a1.first.247, %a1.last.241
  %t254 = or i1 %t252, %t253
  %t255 = icmp slt i32 %t251, %a1.first.239
  %t256 = or i1 %t254, %t255
  %t257 = icmp sgt i32 %t251, %a1.last.241
  %t258 = or i1 %t256, %t257
  %t259 = icmp sle i32 %a1.first.247, %t251
  %t260 = and i1 %t258, %t259
  br i1 %t260, label %L111, label %L112, !prof !0
L111:
  %t261 = ptrtoint ptr @__exc.constraint_error to i64
  %t262 = inttoptr i64 %t261 to ptr
  store ptr %t262, ptr @__current_exception  ; slice bound outside array
  %t263 = load ptr, ptr @__pending_detail
  store ptr %t263, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L112:
  %t264 = sub i32 %a1.first.247, %a1.first.239
  %slice.data.265 = getelementptr inbounds [1 x i8], ptr %a.data.236, i32 %t264  ; &A (slice'FIRST)
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.slot.266, i32 0
  store i32 %a1.first.247, ptr %a1.first.addr.267
  %a1.last.addr.268 = getelementptr inbounds i32, ptr %a.bounds.slot.266, i32 1
  store i32 %t251, ptr %a1.last.addr.268
  %fat.data.269 = insertvalue {ptr, ptr} undef, ptr %slice.data.265, 0
  %fat.270 = insertvalue {ptr, ptr} %fat.data.269, ptr %a.bounds.slot.266, 1
  %a.data.271 = extractvalue {ptr, ptr} %fat.270, 0
  %a.bounds.272 = extractvalue {ptr, ptr} %fat.270, 1
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  %a1.first.274 = load i32, ptr %a1.first.addr.273
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  %a1.last.276 = load i32, ptr %a1.last.addr.275
  %t277 = sext i32 %a1.first.274 to i64
  %t278 = sext i32 %a1.last.276 to i64
  %t279 = sub i64 %t278, %t277
  %t280 = add i64 %t279, 1
  %t281 = icmp sgt i64 %t277, %t278
  %t282 = select i1 %t281, i64 0, i64 %t280
  %Symbol.last = sub i64 %t282, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t282, 0
  br i1 %Symbol.none, label %L116, label %L113, !prof !5  ; -> loop.exit / loop.init
L113:
  store i64 0, ptr %t233
  %iteration.mark.286 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L114
L114:
  %t287 = load i64, ptr %t233
  %a.elt.addr.288 = getelementptr inbounds i8, ptr %a.data.271, i64 %t287  ; &A (I)
  store ptr %a.elt.addr.288, ptr %symbol__component_s12482  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  ; apply Is_Token (function)
  %t290 = load ptr, ptr %symbol__component_s12482  ; renamed address
  %t289 = load i8, ptr %t290
  %t293 = zext i8 %t289 to i32
  %t294 = icmp sge i32 %t293, 0
  %t295 = icmp sle i32 %t293, 255
  %t296 = and i1 %t294, %t295
  br i1 %t296, label %L118, label %L117, !prof !1
L117:
  %t297 = ptrtoint ptr @__exc.constraint_error to i64
  %t298 = inttoptr i64 %t297 to ptr
  store ptr %t298, ptr @__current_exception  ; bound check
  %t299 = load ptr, ptr @__pending_detail
  store ptr %t299, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L118:
  %t300 = invoke i8 @sparrow__client__is_token_s3819386617(i8 %t289)
          to label %L119 unwind label %L59
L119:
  %t302 = icmp ne i8 %t300, 0
  %t303 = xor i1 %t302, 1
  %t301 = zext i1 %t303 to i8
  %t304 = icmp ne i8 %t301, 0
  br i1 %t304, label %L121, label %L120  ; the predicate decides / the domain goes on
L121:
  br label %L110
L120:
  br label %L115
L115:
  %t305 = icmp eq i64 %t287, %Symbol.last
  br i1 %t305, label %L116, label %L122  ; -> loop.exit / loop.inc
L122:
  %t306 = add nsw i64 %t287, 1
  store i64 %t306, ptr %t233
  br label %L114
L116:
  br label %L109
  ; -- the predicate decided the value before the domain ran out
L110:
  store i8 1, ptr %t232
  br label %L109
L109:
  %t307 = load i8, ptr %t232
  %t308 = icmp ne i8 %t307, 0
  br label %Lorelse_merge123
Lorelse_merge123:
  br label %Lorelse_done107
Lorelse_done107:
  %t309 = phi i1 [ true, %Lorelse_check108 ], [ %t308, %Lorelse_merge123 ]
  %t310 = zext i1 %t309 to i8
  %t311 = icmp ne i8 %t310, 0
  br label %Lorelse_check126
Lorelse_check126:
  br i1 %t311, label %Lorelse_done125, label %Lorelse_right124
Lorelse_right124:
  ; apply Is_Field_Text (function)
  ; apply Line (symbol)
  %t312 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.313 = load {ptr, ptr}, ptr %t312
  %a.data.314 = extractvalue {ptr, ptr} %fat.313, 0
  %a.bounds.315 = extractvalue {ptr, ptr} %fat.313, 1
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.315, i32 0
  %a1.first.317 = load i32, ptr %a1.first.addr.316
  %a1.last.addr.318 = getelementptr inbounds i32, ptr %a.bounds.315, i32 1
  %a1.last.319 = load i32, ptr %a1.last.addr.318
  %t320 = load i32, ptr %colon_s12334, !range !8
  %t321 = add i32 0, 1
  %t323 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t320, i32 %t321)
  %t324 = extractvalue {i32, i1} %t323, 0
  %t325 = extractvalue {i32, i1} %t323, 1
  br i1 %t325, label %L127, label %L128, !prof !0
L127:
  %t326 = ptrtoint ptr @__exc.constraint_error to i64
  %t327 = inttoptr i64 %t326 to ptr
  store ptr %t327, ptr @__current_exception  ; arithmetic overflow
  %t328 = load ptr, ptr @__pending_detail
  store ptr %t328, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L128:
  %t330 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.331 = load {ptr, ptr}, ptr %t330
  %a.bounds.332 = extractvalue {ptr, ptr} %fat.331, 1
  %a1.last.addr.333 = getelementptr inbounds i32, ptr %a.bounds.332, i32 1
  %a1.last.334 = load i32, ptr %a1.last.addr.333
  %t335 = icmp slt i32 %t324, %a1.first.317
  %t336 = icmp sgt i32 %t324, %a1.last.319
  %t337 = or i1 %t335, %t336
  %t338 = icmp slt i32 %a1.last.334, %a1.first.317
  %t339 = or i1 %t337, %t338
  %t340 = icmp sgt i32 %a1.last.334, %a1.last.319
  %t341 = or i1 %t339, %t340
  %t342 = icmp sle i32 %t324, %a1.last.334
  %t343 = and i1 %t341, %t342
  br i1 %t343, label %L129, label %L130, !prof !0
L129:
  %t344 = ptrtoint ptr @__exc.constraint_error to i64
  %t345 = inttoptr i64 %t344 to ptr
  store ptr %t345, ptr @__current_exception  ; slice bound outside array
  %t346 = load ptr, ptr @__pending_detail
  store ptr %t346, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L130:
  %t347 = sub i32 %t324, %a1.first.317
  %slice.data.348 = getelementptr inbounds [1 x i8], ptr %a.data.314, i32 %t347  ; &A (slice'FIRST)
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %a.bounds.slot.349, i32 0
  store i32 %t324, ptr %a1.first.addr.350
  %a1.last.addr.351 = getelementptr inbounds i32, ptr %a.bounds.slot.349, i32 1
  store i32 %a1.last.334, ptr %a1.last.addr.351
  %fat.data.352 = insertvalue {ptr, ptr} undef, ptr %slice.data.348, 0
  %fat.353 = insertvalue {ptr, ptr} %fat.data.352, ptr %a.bounds.slot.349, 1
  %t354 = invoke i8 @sparrow__client__is_field_text_s3862502820({ptr, ptr} %fat.353)
          to label %L131 unwind label %L59
L131:
  %t356 = icmp ne i8 %t354, 0
  %t357 = xor i1 %t356, 1
  %t355 = zext i1 %t357 to i8
  %t358 = icmp ne i8 %t355, 0
  br label %Lorelse_merge132
Lorelse_merge132:
  br label %Lorelse_done125
Lorelse_done125:
  %t359 = phi i1 [ true, %Lorelse_check126 ], [ %t358, %Lorelse_merge132 ]
  %t360 = zext i1 %t359 to i8
  %t361 = icmp ne i8 %t360, 0
  br i1 %t361, label %L133, label %L134  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L133:
  ; [sparrow-client.adb:77:25]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t362 = getelementptr [25 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.363 = insertvalue {ptr, ptr} undef, ptr %t362, 0
  %fat.364 = insertvalue {ptr, ptr} %fat.data.363, ptr @.bnd3, 1
  %t365 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.366 = load {ptr, ptr}, ptr %t365
  %a.bounds.367 = extractvalue {ptr, ptr} %fat.364, 1
  %a1.first.addr.368 = getelementptr inbounds i32, ptr %a.bounds.367, i32 0
  %a1.first.369 = load i32, ptr %a1.first.addr.368
  %a1.last.addr.370 = getelementptr inbounds i32, ptr %a.bounds.367, i32 1
  %a1.last.371 = load i32, ptr %a1.last.addr.370
  %a.data.372 = extractvalue {ptr, ptr} %fat.364, 0
  %a.bounds.373 = extractvalue {ptr, ptr} %fat.366, 1
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.373, i32 0
  %a1.first.375 = load i32, ptr %a1.first.addr.374
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.373, i32 1
  %a1.last.377 = load i32, ptr %a1.last.addr.376
  %a.data.378 = extractvalue {ptr, ptr} %fat.366, 0
  %t379 = sext i32 %a1.first.369 to i64
  %t380 = sext i32 %a1.last.371 to i64
  %t381 = sub i64 %t380, %t379
  %t382 = add i64 %t381, 1
  %t383 = icmp sgt i64 %t379, %t380
  %t384 = select i1 %t383, i64 0, i64 %t382
  %t385 = sext i32 %a1.first.375 to i64
  %t386 = sext i32 %a1.last.377 to i64
  %t387 = sub i64 %t386, %t385
  %t388 = add i64 %t387, 1
  %t389 = icmp sgt i64 %t385, %t386
  %t390 = select i1 %t389, i64 0, i64 %t388
  %t391 = add i64 %t384, %t390
  %t392 = icmp eq i64 %t384, 0
  %t393 = select i1 %t392, i32 %a1.first.375, i32 %a1.first.369  ; result low (null-left → right's low)
  %t394 = sext i32 %t393 to i64
  %t395 = add i64 %t394, %t391
  %t396 = sub i64 %t395, 1  ; low + total_len - 1
  %t397 = sext i32 %a1.last.377 to i64
  %t398 = select i1 %t392, i64 %t397, i64 %t396  ; result high (null-left → right's high)
  %t399 = icmp ne i64 %t391, 0
  %t401 = sext i32 2147483647 to i64
  %t402 = icmp sgt i64 %t398, %t401
  %t403 = and i1 %t402, %t399  ; upper-bound check (non-null result)
  br i1 %t403, label %L135, label %L136, !prof !0
L135:
  %t404 = ptrtoint ptr @__exc.constraint_error to i64
  %t405 = inttoptr i64 %t404 to ptr
  store ptr %t405, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t406 = load ptr, ptr @__pending_detail
  store ptr %t406, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L136:
  %a.block.bytes = add i64 %t391, 8  ; bounds and elements together
  %a.bounds.408 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L137 unwind label %L59
L137:
  %a.data.409 = getelementptr i8, ptr %a.bounds.408, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.409, ptr %a.data.372, i64 %t384, i1 false)
  %t410 = getelementptr i8, ptr %a.data.409, i64 %t384
  call void @llvm.memcpy.p0.p0.i64(ptr %t410, ptr %a.data.378, i64 %t390, i1 false)
  %t411 = trunc i64 %t398 to i32
  %a1.first.addr.412 = getelementptr inbounds i32, ptr %a.bounds.408, i32 0
  store i32 %t393, ptr %a1.first.addr.412
  %a1.last.addr.413 = getelementptr inbounds i32, ptr %a.bounds.408, i32 1
  store i32 %t411, ptr %a1.last.addr.413
  %fat.data.414 = insertvalue {ptr, ptr} undef, ptr %a.data.409, 0
  %fat.415 = insertvalue {ptr, ptr} %fat.data.414, ptr %a.bounds.408, 1
  %t416 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.415)
          to label %L138 unwind label %L59
L138:
  call void @__ada_pend_message({ptr, ptr} %t416)
  %t417 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t418 = inttoptr i64 %t417 to ptr
  store ptr %t418, ptr @__current_exception  ; raise statement
  %t419 = load ptr, ptr @__pending_detail
  store ptr %t419, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L134:
  br label %L105
  ; -- END IF
L105:
  ; [sparrow-client.adb:79:22]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.421 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.421, ptr %ss.mark.420
  ; [sparrow-client.adb:80:25]
  ; CONST Name : {ptr, ptr}
  ; apply Line (symbol)
  %t422 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.423 = load {ptr, ptr}, ptr %t422
  %a.data.424 = extractvalue {ptr, ptr} %fat.423, 0
  %a.bounds.425 = extractvalue {ptr, ptr} %fat.423, 1
  %a1.first.addr.426 = getelementptr inbounds i32, ptr %a.bounds.425, i32 0
  %a1.first.427 = load i32, ptr %a1.first.addr.426
  %a1.last.addr.428 = getelementptr inbounds i32, ptr %a.bounds.425, i32 1
  %a1.last.429 = load i32, ptr %a1.last.addr.428
  %t431 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.432 = load {ptr, ptr}, ptr %t431
  %a.bounds.433 = extractvalue {ptr, ptr} %fat.432, 1
  %a1.first.addr.434 = getelementptr inbounds i32, ptr %a.bounds.433, i32 0
  %a1.first.435 = load i32, ptr %a1.first.addr.434
  %t436 = load i32, ptr %colon_s12334, !range !8
  %t437 = add i32 0, 1
  %t439 = sub nsw i32 %t436, %t437  ; wrapping here is erroneous or impossible
  %t440 = icmp slt i32 %a1.first.435, %a1.first.427
  %t441 = icmp sgt i32 %a1.first.435, %a1.last.429
  %t442 = or i1 %t440, %t441
  %t443 = icmp slt i32 %t439, %a1.first.427
  %t444 = or i1 %t442, %t443
  %t445 = icmp sgt i32 %t439, %a1.last.429
  %t446 = or i1 %t444, %t445
  %t447 = icmp sle i32 %a1.first.435, %t439
  %t448 = and i1 %t446, %t447
  br i1 %t448, label %L139, label %L140, !prof !0
L139:
  %t449 = ptrtoint ptr @__exc.constraint_error to i64
  %t450 = inttoptr i64 %t449 to ptr
  store ptr %t450, ptr @__current_exception  ; slice bound outside array
  %t451 = load ptr, ptr @__pending_detail
  store ptr %t451, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L140:
  %t452 = sub i32 %a1.first.435, %a1.first.427
  %slice.data.453 = getelementptr inbounds [1 x i8], ptr %a.data.424, i32 %t452  ; &A (slice'FIRST)
  %a1.first.addr.455 = getelementptr inbounds i32, ptr %a.bounds.slot.454, i32 0
  store i32 %a1.first.435, ptr %a1.first.addr.455
  %a1.last.addr.456 = getelementptr inbounds i32, ptr %a.bounds.slot.454, i32 1
  store i32 %t439, ptr %a1.last.addr.456
  %fat.data.457 = insertvalue {ptr, ptr} undef, ptr %slice.data.453, 0
  %fat.458 = insertvalue {ptr, ptr} %fat.data.457, ptr %a.bounds.slot.454, 1
  %a.data.459 = extractvalue {ptr, ptr} %fat.458, 0
  %a.bounds.460 = extractvalue {ptr, ptr} %fat.458, 1
  %a1.first.addr.461 = getelementptr inbounds i32, ptr %a.bounds.460, i32 0
  %a1.first.462 = load i32, ptr %a1.first.addr.461
  %a1.last.addr.463 = getelementptr inbounds i32, ptr %a.bounds.460, i32 1
  %a1.last.464 = load i32, ptr %a1.last.addr.463
  %t465 = sext i32 %a1.first.462 to i64
  %t466 = sext i32 %a1.last.464 to i64
  %t467 = sub i64 %t466, %t465
  %t468 = add i64 %t467, 1
  %t469 = icmp sgt i64 %t465, %t466
  %t470 = select i1 %t469, i64 0, i64 %t468
  %stack.now.471 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.472 = ptrtoint ptr %stack.now.471 to i64
  %frame.reaches = sub i64 %stack.now.addr.472, %t470  ; where this frame reaches
  %stack.floor.474 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.475 = icmp ugt i64 %frame.reaches, %stack.floor.474
  br i1 %stack.fits.475, label %L142, label %L141, !prof !1  ; stack extent probe
L141:
  invoke void @__ada_stack_check(i64 %t470)  ; storage exhaustion check
          to label %L143 unwind label %L59
L143:
  br label %L142
L142:
  %t476 = alloca i8, i64 %t470, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t476)
  call void @llvm.memcpy.p0.p0.i64(ptr %t476, ptr %a.data.459, i64 %t470, i1 false)
  %a1.first.addr.478 = getelementptr inbounds i32, ptr %a.bounds.slot.477, i32 0
  store i32 %a1.first.462, ptr %a1.first.addr.478
  %a1.last.addr.479 = getelementptr inbounds i32, ptr %a.bounds.slot.477, i32 1
  store i32 %a1.last.464, ptr %a1.last.addr.479
  %fat.data.480 = insertvalue {ptr, ptr} undef, ptr %t476, 0
  %fat.481 = insertvalue {ptr, ptr} %fat.data.480, ptr %a.bounds.slot.477, 1
  store {ptr, ptr} %fat.481, ptr %name_s12338
  ; [sparrow-client.adb:82:25]
  ; IF statement
  ; -- evaluate condition
  ; apply Equal_Ignoring_Case (function)
  %t482 = load {ptr, ptr}, ptr %name_s12338
  %t483 = getelementptr [4 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.484 = insertvalue {ptr, ptr} undef, ptr %t483, 0
  %fat.485 = insertvalue {ptr, ptr} %fat.data.484, ptr @.bnd4, 1
  %t486 = invoke i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t482, {ptr, ptr} %fat.485)
          to label %L145 unwind label %L59
L145:
  %t487 = icmp ne i8 %t486, 0
  br label %Lorelse_check148
Lorelse_check148:
  br i1 %t487, label %Lorelse_done147, label %Lorelse_right146
Lorelse_right146:
  ; apply Equal_Ignoring_Case (function)
  %t488 = load {ptr, ptr}, ptr %name_s12338
  %t489 = getelementptr [14 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.490 = insertvalue {ptr, ptr} undef, ptr %t489, 0
  %fat.491 = insertvalue {ptr, ptr} %fat.data.490, ptr @.bnd5, 1
  %t492 = invoke i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t488, {ptr, ptr} %fat.491)
          to label %L149 unwind label %L59
L149:
  %t493 = icmp ne i8 %t492, 0
  br label %Lorelse_merge150
Lorelse_merge150:
  br label %Lorelse_done147
Lorelse_done147:
  %t494 = phi i1 [ true, %Lorelse_check148 ], [ %t493, %Lorelse_merge150 ]
  %t495 = zext i1 %t494 to i8
  %t496 = icmp ne i8 %t495, 0
  br label %Lorelse_check153
Lorelse_check153:
  br i1 %t496, label %Lorelse_done152, label %Lorelse_right151
Lorelse_right151:
  ; apply Equal_Ignoring_Case (function)
  %t497 = load {ptr, ptr}, ptr %name_s12338
  %t498 = getelementptr [17 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.499 = insertvalue {ptr, ptr} undef, ptr %t498, 0
  %fat.500 = insertvalue {ptr, ptr} %fat.data.499, ptr @.bnd6, 1
  %t501 = invoke i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t497, {ptr, ptr} %fat.500)
          to label %L154 unwind label %L59
L154:
  %t502 = icmp ne i8 %t501, 0
  br label %Lorelse_merge155
Lorelse_merge155:
  br label %Lorelse_done152
Lorelse_done152:
  %t503 = phi i1 [ true, %Lorelse_check153 ], [ %t502, %Lorelse_merge155 ]
  %t504 = zext i1 %t503 to i8
  %t505 = icmp ne i8 %t504, 0
  br label %Lorelse_check158
Lorelse_check158:
  br i1 %t505, label %Lorelse_done157, label %Lorelse_right156
Lorelse_right156:
  ; apply Equal_Ignoring_Case (function)
  %t506 = load {ptr, ptr}, ptr %name_s12338
  %t507 = getelementptr [10 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.508 = insertvalue {ptr, ptr} undef, ptr %t507, 0
  %fat.509 = insertvalue {ptr, ptr} %fat.data.508, ptr @.bnd7, 1
  %t510 = invoke i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t506, {ptr, ptr} %fat.509)
          to label %L159 unwind label %L59
L159:
  %t511 = icmp ne i8 %t510, 0
  br label %Lorelse_merge160
Lorelse_merge160:
  br label %Lorelse_done157
Lorelse_done157:
  %t512 = phi i1 [ true, %Lorelse_check158 ], [ %t511, %Lorelse_merge160 ]
  %t513 = zext i1 %t512 to i8
  %t514 = icmp ne i8 %t513, 0
  br i1 %t514, label %L161, label %L162  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L161:
  ; [sparrow-client.adb:86:28]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t515 = getelementptr [22 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.516 = insertvalue {ptr, ptr} undef, ptr %t515, 0
  %fat.517 = insertvalue {ptr, ptr} %fat.data.516, ptr @.bnd8, 1
  %t518 = load {ptr, ptr}, ptr %name_s12338
  %t519 = getelementptr [14 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.520 = insertvalue {ptr, ptr} undef, ptr %t519, 0
  %fat.521 = insertvalue {ptr, ptr} %fat.data.520, ptr @.bnd9, 1
  %a.bounds.522 = extractvalue {ptr, ptr} %fat.517, 1
  %a1.first.addr.523 = getelementptr inbounds i32, ptr %a.bounds.522, i32 0
  %a1.first.524 = load i32, ptr %a1.first.addr.523
  %a1.last.addr.525 = getelementptr inbounds i32, ptr %a.bounds.522, i32 1
  %a1.last.526 = load i32, ptr %a1.last.addr.525
  %a.data.527 = extractvalue {ptr, ptr} %fat.517, 0
  %a.bounds.528 = extractvalue {ptr, ptr} %t518, 1
  %a1.first.addr.529 = getelementptr inbounds i32, ptr %a.bounds.528, i32 0
  %a1.first.530 = load i32, ptr %a1.first.addr.529
  %a1.last.addr.531 = getelementptr inbounds i32, ptr %a.bounds.528, i32 1
  %a1.last.532 = load i32, ptr %a1.last.addr.531
  %a.data.533 = extractvalue {ptr, ptr} %t518, 0
  %a.bounds.534 = extractvalue {ptr, ptr} %fat.521, 1
  %a1.first.addr.535 = getelementptr inbounds i32, ptr %a.bounds.534, i32 0
  %a1.first.536 = load i32, ptr %a1.first.addr.535
  %a1.last.addr.537 = getelementptr inbounds i32, ptr %a.bounds.534, i32 1
  %a1.last.538 = load i32, ptr %a1.last.addr.537
  %a.data.539 = extractvalue {ptr, ptr} %fat.521, 0
  %t540 = sext i32 %a1.first.524 to i64
  %t541 = sext i32 %a1.last.526 to i64
  %t542 = sub i64 %t541, %t540
  %t543 = add i64 %t542, 1
  %t544 = icmp sgt i64 %t540, %t541
  %t545 = select i1 %t544, i64 0, i64 %t543
  %t546 = sext i32 %a1.first.530 to i64
  %t547 = sext i32 %a1.last.532 to i64
  %t548 = sub i64 %t547, %t546
  %t549 = add i64 %t548, 1
  %t550 = icmp sgt i64 %t546, %t547
  %t551 = select i1 %t550, i64 0, i64 %t549
  %t552 = add i64 %t545, %t551
  %t553 = sext i32 %a1.first.536 to i64
  %t554 = sext i32 %a1.last.538 to i64
  %t555 = sub i64 %t554, %t553
  %t556 = add i64 %t555, 1
  %t557 = icmp sgt i64 %t553, %t554
  %t558 = select i1 %t557, i64 0, i64 %t556
  %t559 = add i64 %t552, %t558
  %t560 = icmp eq i64 %t545, 0
  %t561 = select i1 %t560, i32 %a1.first.530, i32 %a1.first.524  ; result low (null-left → right's low)
  %t562 = icmp eq i64 %t552, 0
  %t563 = select i1 %t562, i32 %a1.first.536, i32 %t561  ; result low (null-left → right's low)
  %t564 = sext i32 %t563 to i64
  %t565 = add i64 %t564, %t559
  %t566 = sub i64 %t565, 1  ; low + total_len - 1
  %t567 = sext i32 %a1.last.538 to i64
  %t568 = select i1 %t562, i64 %t567, i64 %t566  ; result high (null-left → right's high)
  %t569 = icmp ne i64 %t559, 0
  %t571 = sext i32 2147483647 to i64
  %t572 = icmp sgt i64 %t568, %t571
  %t573 = and i1 %t572, %t569  ; upper-bound check (non-null result)
  br i1 %t573, label %L163, label %L164, !prof !0
L163:
  %t574 = ptrtoint ptr @__exc.constraint_error to i64
  %t575 = inttoptr i64 %t574 to ptr
  store ptr %t575, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t576 = load ptr, ptr @__pending_detail
  store ptr %t576, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L164:
  %a.block.bytes.577 = add i64 %t559, 8  ; bounds and elements together
  %a.bounds.578 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.577)
          to label %L165 unwind label %L59
L165:
  %a.data.579 = getelementptr i8, ptr %a.bounds.578, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.579, ptr %a.data.527, i64 %t545, i1 false)
  %t580 = getelementptr i8, ptr %a.data.579, i64 %t545
  call void @llvm.memcpy.p0.p0.i64(ptr %t580, ptr %a.data.533, i64 %t551, i1 false)
  %t581 = add i64 %t545, %t551  ; past operand 2
  %t582 = getelementptr i8, ptr %a.data.579, i64 %t581
  call void @llvm.memcpy.p0.p0.i64(ptr %t582, ptr %a.data.539, i64 %t558, i1 false)
  %t583 = trunc i64 %t568 to i32
  %a1.first.addr.584 = getelementptr inbounds i32, ptr %a.bounds.578, i32 0
  store i32 %t563, ptr %a1.first.addr.584
  %a1.last.addr.585 = getelementptr inbounds i32, ptr %a.bounds.578, i32 1
  store i32 %t583, ptr %a1.last.addr.585
  %fat.data.586 = insertvalue {ptr, ptr} undef, ptr %a.data.579, 0
  %fat.587 = insertvalue {ptr, ptr} %fat.data.586, ptr %a.bounds.578, 1
  %t588 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.587)
          to label %L166 unwind label %L59
L166:
  call void @__ada_pend_message({ptr, ptr} %t588)
  %t589 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t590 = inttoptr i64 %t589 to ptr
  store ptr %t590, ptr @__current_exception  ; raise statement
  %t591 = load ptr, ptr @__pending_detail
  store ptr %t591, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L162:
  br label %L144
  ; -- END IF
L144:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.420
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ; [sparrow-client.adb:89:22]
  ; CALL Append
  ; apply Append (procedure)
  %t594 = load ptr, ptr %line__renamed_addr_s12332  ; renamed address
  %fat.595 = load {ptr, ptr}, ptr %t594
  %a.bounds.598 = extractvalue {ptr, ptr} %fat.595, 1
  %a1.first.addr.599 = getelementptr inbounds i32, ptr %a.bounds.598, i32 0
  %a1.first.600 = load i32, ptr %a1.first.addr.599
  %a1.last.addr.601 = getelementptr inbounds i32, ptr %a.bounds.598, i32 1
  %a1.last.602 = load i32, ptr %a1.last.addr.601
  %a.data.603 = extractvalue {ptr, ptr} %fat.595, 0
  store i8 13, ptr %t604
  %fat.data.605 = insertvalue {ptr, ptr} undef, ptr %t604, 0
  %fat.606 = insertvalue {ptr, ptr} %fat.data.605, ptr @.bnd10, 1
  %a.bounds.607 = extractvalue {ptr, ptr} %fat.606, 1
  %a1.first.addr.608 = getelementptr inbounds i32, ptr %a.bounds.607, i32 0
  %a1.first.609 = load i32, ptr %a1.first.addr.608
  %a1.last.addr.610 = getelementptr inbounds i32, ptr %a.bounds.607, i32 1
  %a1.last.611 = load i32, ptr %a1.last.addr.610
  %a.data.612 = extractvalue {ptr, ptr} %fat.606, 0
  store i8 10, ptr %t613
  %fat.data.614 = insertvalue {ptr, ptr} undef, ptr %t613, 0
  %fat.615 = insertvalue {ptr, ptr} %fat.data.614, ptr @.bnd11, 1
  %a.bounds.616 = extractvalue {ptr, ptr} %fat.615, 1
  %a1.first.addr.617 = getelementptr inbounds i32, ptr %a.bounds.616, i32 0
  %a1.first.618 = load i32, ptr %a1.first.addr.617
  %a1.last.addr.619 = getelementptr inbounds i32, ptr %a.bounds.616, i32 1
  %a1.last.620 = load i32, ptr %a1.last.addr.619
  %a.data.621 = extractvalue {ptr, ptr} %fat.615, 0
  %t622 = sext i32 %a1.first.600 to i64
  %t623 = sext i32 %a1.last.602 to i64
  %t624 = sub i64 %t623, %t622
  %t625 = add i64 %t624, 1
  %t626 = icmp sgt i64 %t622, %t623
  %t627 = select i1 %t626, i64 0, i64 %t625
  %t628 = sext i32 %a1.first.609 to i64
  %t629 = sext i32 %a1.last.611 to i64
  %t630 = sub i64 %t629, %t628
  %t631 = add i64 %t630, 1
  %t632 = icmp sgt i64 %t628, %t629
  %t633 = select i1 %t632, i64 0, i64 %t631
  %t634 = add i64 %t627, %t633
  %t635 = sext i32 %a1.first.618 to i64
  %t636 = sext i32 %a1.last.620 to i64
  %t637 = sub i64 %t636, %t635
  %t638 = add i64 %t637, 1
  %t639 = icmp sgt i64 %t635, %t636
  %t640 = select i1 %t639, i64 0, i64 %t638
  %t641 = add i64 %t634, %t640
  %t642 = icmp eq i64 %t627, 0
  %t643 = select i1 %t642, i32 %a1.first.609, i32 %a1.first.600  ; result low (null-left → right's low)
  %t644 = icmp eq i64 %t634, 0
  %t645 = select i1 %t644, i32 %a1.first.618, i32 %t643  ; result low (null-left → right's low)
  %t646 = sext i32 %t645 to i64
  %t647 = add i64 %t646, %t641
  %t648 = sub i64 %t647, 1  ; low + total_len - 1
  %t649 = sext i32 %a1.last.620 to i64
  %t650 = select i1 %t644, i64 %t649, i64 %t648  ; result high (null-left → right's high)
  %t651 = icmp ne i64 %t641, 0
  %t653 = sext i32 2147483647 to i64
  %t654 = icmp sgt i64 %t650, %t653
  %t655 = and i1 %t654, %t651  ; upper-bound check (non-null result)
  br i1 %t655, label %L167, label %L168, !prof !0
L167:
  %t656 = ptrtoint ptr @__exc.constraint_error to i64
  %t657 = inttoptr i64 %t656 to ptr
  store ptr %t657, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t658 = load ptr, ptr @__pending_detail
  store ptr %t658, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L168:
  %a.block.bytes.659 = add i64 %t641, 8  ; bounds and elements together
  %a.bounds.660 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.659)
          to label %L169 unwind label %L59
L169:
  %a.data.661 = getelementptr i8, ptr %a.bounds.660, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.661, ptr %a.data.603, i64 %t627, i1 false)
  %t662 = getelementptr i8, ptr %a.data.661, i64 %t627
  call void @llvm.memcpy.p0.p0.i64(ptr %t662, ptr %a.data.612, i64 %t633, i1 false)
  %t663 = add i64 %t627, %t633  ; past operand 2
  %t664 = getelementptr i8, ptr %a.data.661, i64 %t663
  call void @llvm.memcpy.p0.p0.i64(ptr %t664, ptr %a.data.621, i64 %t640, i1 false)
  %t665 = trunc i64 %t650 to i32
  %a1.first.addr.666 = getelementptr inbounds i32, ptr %a.bounds.660, i32 0
  store i32 %t645, ptr %a1.first.addr.666
  %a1.last.addr.667 = getelementptr inbounds i32, ptr %a.bounds.660, i32 1
  store i32 %t665, ptr %a1.last.addr.667
  %fat.data.668 = insertvalue {ptr, ptr} undef, ptr %a.data.661, 0
  %fat.669 = insertvalue {ptr, ptr} %fat.data.668, ptr %a.bounds.660, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12328, {ptr, ptr} %fat.669)
          to label %L170 unwind label %L59
L170:
  %ss.mark.held.670 = load { ptr, i64, i64 }, ptr %ss.mark.157
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.670)  ; secondary stack master left
  br label %L92
L94:
  br label %L92
  ; -- END IF
L92:
  ; [sparrow-client.adb:92:16]
  ; ASSIGN Start :=
  %t671 = load i32, ptr %index_s12330, !range !7
  %t672 = add i32 0, 1
  %t674 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t671, i32 %t672)
  %t675 = extractvalue {i32, i1} %t674, 0
  %t676 = extractvalue {i32, i1} %t674, 1
  br i1 %t676, label %L171, label %L172, !prof !0
L171:
  %t677 = ptrtoint ptr @__exc.constraint_error to i64
  %t678 = inttoptr i64 %t677 to ptr
  store ptr %t678, ptr @__current_exception  ; arithmetic overflow
  %t679 = load ptr, ptr @__pending_detail
  store ptr %t679, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L172:
  %t683 = icmp sge i32 %t675, 1
  %t684 = icmp sle i32 %t675, 2147483647
  %t685 = and i1 %t683, %t684
  br i1 %t685, label %L174, label %L173, !prof !1
L173:
  %t686 = ptrtoint ptr @__exc.constraint_error to i64
  %t687 = inttoptr i64 %t686 to ptr
  store ptr %t687, ptr @__current_exception  ; bound check
  %t688 = load ptr, ptr @__pending_detail
  store ptr %t688, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L174:
  store i32 %t675, ptr %start_s12329  ; assignment
  %ss.mark.held.689 = load { ptr, i64, i64 }, ptr %ss.mark.96
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.689)  ; secondary stack master left
  br label %L72
L80:
  br label %L72
  ; -- END IF
L72:
  %ss.mark.held.690 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.690)  ; secondary stack master left
  br label %L70
L70:
  call void @llvm.stackrestore.p0(ptr %iteration.mark)  ; the iteration's own storage goes back
  %Index.at.last = icmp eq i32 %t52, %t45
  br i1 %Index.at.last, label %L71, label %L175  ; -> loop.exit / loop.inc
L175:
  %t692 = add nsw i32 %t52, 1
  store i32 %t692, ptr %index_s12330
  br label %L69
L71:
  ; [sparrow-client.adb:96:7]
  ; RETURN from Checked_Headers
  ; apply To_Str (function)
  %t694 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12328)
          to label %L176 unwind label %L59
L176:
  %a.data.695 = extractvalue {ptr, ptr} %t694, 0
  %a.bounds.696 = extractvalue {ptr, ptr} %t694, 1
  %a1.first.addr.697 = getelementptr inbounds i32, ptr %a.bounds.696, i32 0
  %a1.first.698 = load i32, ptr %a1.first.addr.697
  %a1.last.addr.699 = getelementptr inbounds i32, ptr %a.bounds.696, i32 1
  %a1.last.700 = load i32, ptr %a1.last.addr.699
  %t701 = sext i32 %a1.first.698 to i64
  %t702 = sext i32 %a1.last.700 to i64
  %t703 = sub i64 %t702, %t701
  %t704 = add i64 %t703, 1
  %t705 = icmp sgt i64 %t701, %t702
  %t706 = select i1 %t705, i64 0, i64 %t704
  %t707 = mul i64 %t706, 1
  %a.block.bytes.708 = add i64 %t707, 8  ; bounds and elements together
  %a.bounds.709 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.708)
          to label %L177 unwind label %L59
L177:
  %a.data.710 = getelementptr i8, ptr %a.bounds.709, i64 8
  %a.bounds.711 = extractvalue {ptr, ptr} %t694, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.709, ptr %a.bounds.711, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.710, ptr %a.data.695, i64 %t707, i1 false)
  %fat.data.712 = insertvalue {ptr, ptr} undef, ptr %a.data.710, 0
  %fat.713 = insertvalue {ptr, ptr} %fat.data.712, ptr %a.bounds.709, 1
  %t714 = call ptr @__ada_master_current()
  store ptr %t714, ptr %t715
  br label %L178
L180:
  %t716 = load ptr, ptr %t715
  call void @__ada_master_unwind(ptr %t716)
  br label %L179
L178:
  br label %L182
L182:
  %t717 = load i32, ptr %t5
  switch i32 %t717, label %L183 [ i32 1, label %L184 ]
L184:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12328)
          to label %L185 unwind label %L181
L185:
  br label %L182
L181:
  %t720 = landingpad { ptr, i32 }
          cleanup
  br label %L180
L179:
  store i8 1, ptr @__finalize_failed
  br label %L182
L183:
  %t721 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t722 = icmp ne i8 %t721, 0
  br i1 %t722, label %L186, label %L187, !prof !0
L186:
  %t723 = ptrtoint ptr @__exc.program_error to i64
  %t724 = inttoptr i64 %t723 to ptr
  store ptr %t724, ptr @__current_exception  ; a Finalize propagated an exception
  %t725 = load ptr, ptr @__pending_detail
  store ptr %t725, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L58
L187:
  ret {ptr, ptr} %fat.713
L59:
  %t726 = landingpad { ptr, i32 }
          cleanup
  br label %L58
L57:
  %t727 = call i64 @__ada_current_exception()
  %t728 = load ptr, ptr @__reported_detail
  %t729 = call ptr @__ada_master_current()
  store ptr %t729, ptr %t730
  br label %L189
L191:
  %t731 = load ptr, ptr %t730
  call void @__ada_master_unwind(ptr %t731)
  br label %L190
L189:
  br label %L193
L193:
  %t732 = load i32, ptr %t5
  switch i32 %t732, label %L194 [ i32 1, label %L195 ]
L195:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12328)
          to label %L196 unwind label %L192
L196:
  br label %L193
L192:
  %t735 = landingpad { ptr, i32 }
          cleanup
  br label %L191
L190:
  store i8 1, ptr @__finalize_failed
  br label %L193
L194:
  %t736 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t737 = icmp ne i8 %t736, 0
  br i1 %t737, label %L197, label %L198, !prof !0
L197:
  br label %L199
L199:
  %t738 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t738)  ; a Finalize propagated an exception
  unreachable
L198:
  store ptr %t728, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t727)  ; propagates after finalization
  unreachable
L188:
  %t739 = call ptr @__ada_master_current()
  store ptr %t739, ptr %t740
  br label %L200
L202:
  %t741 = load ptr, ptr %t740
  call void @__ada_master_unwind(ptr %t741)
  br label %L201
L200:
  br label %L204
L204:
  %t742 = load i32, ptr %t5
  switch i32 %t742, label %L205 [ i32 1, label %L206 ]
L206:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12328)
          to label %L207 unwind label %L203
L207:
  br label %L204
L203:
  %t745 = landingpad { ptr, i32 }
          cleanup
  br label %L202
L201:
  store i8 1, ptr @__finalize_failed
  br label %L204
L205:
  %t746 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t747 = icmp ne i8 %t746, 0
  br i1 %t747, label %L208, label %L209, !prof !0
L208:
  br label %L199  ; a Finalize propagated an exception
L209:
  br label %L199  ; missing return
}


; ============================================================
; FUNCTION Has_Header
  ; [sparrow-client.adb:99:4]
; ============================================================
define i8 @sparrow__client__has_header_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %lines_s12340 = alloca {ptr, ptr}
  %name_s12341 = alloca {ptr, ptr}
  %start_s12342 = alloca i32
  %index_s12343 = alloca i32  ; loop parameter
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
  store {ptr, ptr} %p0, ptr %lines_s12340
  store {ptr, ptr} %p1, ptr %name_s12341
  ; [sparrow-client.adb:100:7]
  ; VAR Start : i32
  %t6 = load {ptr, ptr}, ptr %lines_s12340
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12342
  ; [sparrow-client.adb:102:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t10 = load {ptr, ptr}, ptr %lines_s12340
  %a.bounds.11 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.12 = getelementptr inbounds i32, ptr %a.bounds.11, i32 0
  %a1.first.13 = load i32, ptr %a1.first.addr.12
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.11, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.13, %a1.last
  br i1 %Index.range.null, label %L215, label %L212, !prof !5  ; -> loop.exit / loop.init
L212:
  store i32 %a1.first.13, ptr %index_s12343
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L213
L213:
  %t18 = load i32, ptr %index_s12343
  ; [sparrow-client.adb:103:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Lines (symbol)
  %t19 = load {ptr, ptr}, ptr %lines_s12340
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds.21 = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr.22 = getelementptr inbounds i32, ptr %a.bounds.21, i32 0
  %a1.first.23 = load i32, ptr %a1.first.addr.22
  %a1.last.addr.24 = getelementptr inbounds i32, ptr %a.bounds.21, i32 1
  %a1.last.25 = load i32, ptr %a1.last.addr.24
  %t26 = load i32, ptr %index_s12343, !range !7
  %t27 = sext i32 %t26 to i64
  %t28 = sext i32 %a1.first.23 to i64
  %elt.offset = sub nsw i64 %t27, %t28  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t33 = icmp eq i8 %a.elt, 10
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L217, label %L218  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L217:
  ; [sparrow-client.adb:104:13]
  ; IF statement
  ; -- evaluate condition
  %t36 = load i32, ptr %index_s12343, !range !7
  %t37 = load i32, ptr %start_s12342, !range !7
  %t39 = sub nsw i32 %t36, %t37  ; wrapping here is erroneous or impossible
  %t41 = load {ptr, ptr}, ptr %name_s12341
  %a.bounds.42 = extractvalue {ptr, ptr} %t41, 1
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
  %t54 = sext i32 %t39 to i64
  %t53 = icmp sgt i64 %t54, %t52
  %t55 = zext i1 %t53 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_check222
Landthen_check222:
  br i1 %t56, label %Landthen_right220, label %Landthen_done221
Landthen_right220:
  ; apply Lines (symbol)
  %t57 = load {ptr, ptr}, ptr %lines_s12340
  %a.data.58 = extractvalue {ptr, ptr} %t57, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = load i32, ptr %start_s12342, !range !7
  %t66 = load {ptr, ptr}, ptr %name_s12341
  %a.bounds.67 = extractvalue {ptr, ptr} %t66, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = sext i32 %a1.first.69 to i64
  %t73 = sext i32 %a1.last.71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t79 = sext i32 %t64 to i64
  %t80 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t79, i64 %t77)
  %t81 = extractvalue {i64, i1} %t80, 0
  %t82 = extractvalue {i64, i1} %t80, 1
  br i1 %t82, label %L223, label %L224, !prof !0
L223:
  br label %L225
L225:
  %t83 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t83)  ; arithmetic overflow
  unreachable
L224:
  %t84 = trunc i64 %t81 to i32
  %a.last = sext i32 %t84 to i64
  %t86 = sext i32 %a1.first.61 to i64
  %t87 = sext i32 %a1.last.63 to i64
  %index.offset = sub i64 %a.last, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L226, label %L227, !prof !0
L226:
  br label %L225  ; index check failed
L227:
  %t94 = sext i32 %t84 to i64
  %t95 = sext i32 %a1.first.61 to i64
  %elt.offset.96 = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr.97 = getelementptr inbounds i8, ptr %a.data.58, i64 %elt.offset.96  ; &A (I)
  %a.elt.98 = load i8, ptr %a.elt.addr.97  ; A (I)
  %t99 = add i8 0, 58
  %t100 = icmp eq i8 %a.elt.98, %t99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Landthen_merge228
Landthen_merge228:
  br label %Landthen_done221
Landthen_done221:
  %t103 = phi i1 [ false, %Landthen_check222 ], [ %t102, %Landthen_merge228 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_check231
Landthen_check231:
  br i1 %t105, label %Landthen_right229, label %Landthen_done230
Landthen_right229:
  ; apply Equal_Ignoring_Case (function)
  ; apply Lines (symbol)
  %t106 = load {ptr, ptr}, ptr %lines_s12340
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = load i32, ptr %start_s12342, !range !7
  %t114 = load i32, ptr %start_s12342, !range !7
  %t116 = load {ptr, ptr}, ptr %name_s12341
  %a.bounds.117 = extractvalue {ptr, ptr} %t116, 1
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
  %t129 = sext i32 %t114 to i64
  %t130 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t129, i64 %t127)
  %t131 = extractvalue {i64, i1} %t130, 0
  %t132 = extractvalue {i64, i1} %t130, 1
  br i1 %t132, label %L232, label %L233, !prof !0
L232:
  br label %L225  ; arithmetic overflow
L233:
  %t133 = add i32 0, 1
  %t135 = sext i32 %t133 to i64
  %t136 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t131, i64 %t135)
  %t137 = extractvalue {i64, i1} %t136, 0
  %t138 = extractvalue {i64, i1} %t136, 1
  br i1 %t138, label %L234, label %L235, !prof !0
L234:
  br label %L225  ; arithmetic overflow
L235:
  %t139 = trunc i64 %t137 to i32
  %t140 = icmp slt i32 %t113, %a1.first.110
  %t141 = icmp sgt i32 %t113, %a1.last.112
  %t142 = or i1 %t140, %t141
  %t143 = icmp slt i32 %t139, %a1.first.110
  %t144 = or i1 %t142, %t143
  %t145 = icmp sgt i32 %t139, %a1.last.112
  %t146 = or i1 %t144, %t145
  %t147 = icmp sle i32 %t113, %t139
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L236, label %L237, !prof !0
L236:
  br label %L225  ; slice bound outside array
L237:
  %t149 = sub i32 %t113, %a1.first.110
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.107, i32 %t149  ; &A (slice'FIRST)
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t113, ptr %a1.first.addr.152
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t139, ptr %a1.last.addr.153
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t156 = load {ptr, ptr}, ptr %name_s12341
  %t157 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t156)
  %t158 = icmp ne i8 %t157, 0
  br label %Landthen_merge238
Landthen_merge238:
  br label %Landthen_done230
Landthen_done230:
  %t159 = phi i1 [ false, %Landthen_check231 ], [ %t158, %Landthen_merge238 ]
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L239, label %L240  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L239:
  ; [sparrow-client.adb:107:16]
  ; RETURN from Has_Header
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L240:
  br label %L219
  ; -- END IF
L219:
  ; [sparrow-client.adb:109:13]
  ; ASSIGN Start :=
  %t163 = load i32, ptr %index_s12343, !range !7
  %t164 = add i32 0, 1
  %t166 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t163, i32 %t164)
  %t167 = extractvalue {i32, i1} %t166, 0
  %t168 = extractvalue {i32, i1} %t166, 1
  br i1 %t168, label %L241, label %L242, !prof !0
L241:
  br label %L225  ; arithmetic overflow
L242:
  %t172 = icmp sge i32 %t167, 1
  %t173 = icmp sle i32 %t167, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L244, label %L243, !prof !1
L243:
  br label %L225  ; bound check
L244:
  store i32 %t167, ptr %start_s12342  ; assignment
  br label %L216
L218:
  br label %L216
  ; -- END IF
L216:
  br label %L214
L214:
  %Index.at.last = icmp eq i32 %t18, %a1.last
  br i1 %Index.at.last, label %L215, label %L245  ; -> loop.exit / loop.inc
L245:
  %t176 = add nsw i32 %t18, 1
  store i32 %t176, ptr %index_s12343
  br label %L213
L215:
  ; [sparrow-client.adb:112:7]
  ; RETURN from Has_Header
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; FUNCTION Image
  ; [sparrow-client.adb:115:4]
; ============================================================
define {ptr, ptr} @sparrow__client__image_s2923835748(i32 %p0) {
entry:
  %port_s12345 = alloca i32
  %text_s12346 = alloca {ptr, ptr}
  %t9 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  store i32 %p0, ptr %port_s12345
  ; [sparrow-client.adb:116:7]
  ; CONST Text : {ptr, ptr}
  %t5 = add i8 0, 32
  ; apply Image (function)
  ; apply Long (type conversion)
  %t6 = load i32, ptr %port_s12345, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t7 = sext i32 %t6 to i64
  %t8 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t7)
  store i8 %t5, ptr %t9
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %t8, 0
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %t30 = sext i32 %a1.first.20 to i64
  %t31 = sext i32 %a1.last.22 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = add i64 %t29, %t35
  %t38 = sext i32 1 to i64
  %t39 = add i64 %t38, %t36
  %t40 = sub i64 %t39, 1  ; low + total_len - 1
  %t41 = icmp ne i64 %t36, 0
  %t43 = sext i32 2147483647 to i64
  %t44 = icmp sgt i64 %t40, %t43
  %t45 = and i1 %t44, %t41  ; upper-bound check (non-null result)
  br i1 %t45, label %L248, label %L249, !prof !0
L248:
  br label %L250
L250:
  %t46 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t46)  ; catenation result upper bound exceeds index subtype
  unreachable
L249:
  %a.block.bytes = add i64 %t36, 8  ; bounds and elements together
  %stack.now.48 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.49 = ptrtoint ptr %stack.now.48 to i64
  %frame.reaches = sub i64 %stack.now.addr.49, %a.block.bytes  ; where this frame reaches
  %stack.floor.51 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.52 = icmp ugt i64 %frame.reaches, %stack.floor.51
  br i1 %stack.fits.52, label %L252, label %L251, !prof !1  ; stack extent probe
L251:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L252
L252:
  %t53 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t53)
  %a.data.54 = getelementptr i8, ptr %t53, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.54, ptr %a.data, i64 %t29, i1 false)
  %t55 = getelementptr i8, ptr %a.data.54, i64 %t29
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %a.data.23, i64 %t35, i1 false)
  %t56 = trunc i64 %t40 to i32
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %t53, i32 0
  store i32 1, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %t53, i32 1
  store i32 %t56, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %a.data.54, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %t53, 1
  store {ptr, ptr} %fat.60, ptr %text_s12346  ; the object IS the result
  ; [sparrow-client.adb:118:7]
  ; RETURN from Image
  ; apply Text (symbol)
  %t61 = load {ptr, ptr}, ptr %text_s12346
  %a.data.62 = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t69 = load {ptr, ptr}, ptr %text_s12346
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %t73 = add i32 0, 1
  %t75 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.72, i32 %t73)
  %t76 = extractvalue {i32, i1} %t75, 0
  %t77 = extractvalue {i32, i1} %t75, 1
  br i1 %t77, label %L253, label %L254, !prof !0
L253:
  br label %L250  ; arithmetic overflow
L254:
  %t79 = load {ptr, ptr}, ptr %text_s12346
  %a.bounds.80 = extractvalue {ptr, ptr} %t79, 1
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = icmp slt i32 %t76, %a1.first.65
  %t84 = icmp sgt i32 %t76, %a1.last.67
  %t85 = or i1 %t83, %t84
  %t86 = icmp slt i32 %a1.last.82, %a1.first.65
  %t87 = or i1 %t85, %t86
  %t88 = icmp sgt i32 %a1.last.82, %a1.last.67
  %t89 = or i1 %t87, %t88
  %t90 = icmp sle i32 %t76, %a1.last.82
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L255, label %L256, !prof !0
L255:
  br label %L250  ; slice bound outside array
L256:
  %t92 = sub i32 %t76, %a1.first.65
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.62, i32 %t92  ; &A (slice'FIRST)
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t76, ptr %a1.first.addr.95
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.82, ptr %a1.last.addr.96
  %fat.data.97 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.98 = insertvalue {ptr, ptr} %fat.data.97, ptr %a.bounds.slot, 1
  %a.data.99 = extractvalue {ptr, ptr} %fat.98, 0
  %a.bounds.100 = extractvalue {ptr, ptr} %fat.98, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.100, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t105 = sext i32 %a1.first.102 to i64
  %t106 = sext i32 %a1.last.104 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = mul i64 %t110, 1
  %a.block.bytes.112 = add i64 %t111, 8  ; bounds and elements together
  %a.bounds.113 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.112)
  %a.data.114 = getelementptr i8, ptr %a.bounds.113, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.113, ptr %a.bounds.100, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.114, ptr %a.data.99, i64 %t111, i1 false)
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %a.data.114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr %a.bounds.113, 1
  ret {ptr, ptr} %fat.116
}


; ============================================================
; FUNCTION Destination_Of
  ; [sparrow-client.adb:131:4]
; ============================================================
define ptr @sparrow__client__destination_of_s3850629911({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %url_s12349 = alloca {ptr, ptr}
  %text_s12350 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %parts_s12351 = alloca [23 x i8], align 8  ; record type
  %ss.mark = alloca { ptr, i64, i64 }
  %host_s12352 = alloca {ptr, ptr}
  %target_s12353 = alloca {ptr, ptr}
  %default_s12354 = alloca i32
  %shown_host_s12355 = alloca {ptr, ptr}
  %a.bounds.slot.296 = alloca [2 x i32]  ; bounds for 1 dims
  %host_header_s12356 = alloca {ptr, ptr}
  %t425 = alloca i32  ; finalization cursor
  %t427 = alloca ptr
  %t444 = alloca ptr  ; anonymous object
  store ptr null, ptr %t444
  %t567 = alloca ptr  ; anonymous object
  store ptr null, ptr %t567
  %t686 = alloca ptr  ; anonymous object
  store ptr null, ptr %t686
  %t690 = alloca ptr  ; anonymous object
  store ptr null, ptr %t690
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
  store {ptr, ptr} %p0, ptr %url_s12349
  ; [sparrow-client.adb:132:7]
  ; CONST Text : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %url_s12349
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
  br i1 %t26, label %L259, label %L260, !prof !0
L259:
  br label %L261
L261:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L260:
  %t28 = load {ptr, ptr}, ptr %url_s12349
  %t30 = trunc i64 %t17 to i32
  %t31 = sext i32 1 to i64
  %t32 = sext i32 %t30 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %a.bounds.37 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t42 = sext i32 %a1.first.39 to i64
  %t43 = sext i32 %a1.last.41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = sext i32 %a1.first.49 to i64
  %t53 = sext i32 %a1.last.51 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = sext i32 1 to i64
  %t59 = sext i32 %t30 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = icmp ne i64 %t57, 0
  %t65 = icmp ne i64 %t36, 0
  %t66 = or i1 %t64, %t65
  %t67 = icmp ne i64 %t47, %t63
  %t68 = and i1 %t67, %t66
  br i1 %t68, label %L262, label %L263, !prof !0
L262:
  br label %L261  ; length check failed
L263:
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t75 = sext i32 %a1.first.72 to i64
  %t76 = sext i32 %a1.last.74 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %stack.now.81 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.82 = ptrtoint ptr %stack.now.81 to i64
  %frame.reaches = sub i64 %stack.now.addr.82, %t80  ; where this frame reaches
  %stack.floor.84 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.85 = icmp ugt i64 %frame.reaches, %stack.floor.84
  br i1 %stack.fits.85, label %L265, label %L264, !prof !1  ; stack extent probe
L264:
  call void @__ada_stack_check(i64 %t80)  ; storage exhaustion check
  br label %L265
L265:
  %t86 = alloca i8, i64 %t80, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t86)
  call void @llvm.memcpy.p0.p0.i64(ptr %t86, ptr %a.data, i64 %t80, i1 false)
  %t88 = trunc i64 %t17 to i32
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.90
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t88, ptr %a1.last.addr.91
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %text_s12350
  ; [sparrow-client.adb:133:7]
  ; CONST Parts : ptr
  ; [sparrow-client.adb:134:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t96 = load {ptr, ptr}, ptr %text_s12350
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = add i32 0, 2147483647  ; Last'LAST
  %t101 = icmp slt i32 %a1.last.99, %t100
  %t102 = zext i1 %t101 to i8
  %t103 = icmp ne i8 %t102, 0
  br i1 %t103, label %L267, label %L268  ; IF expression condition
L267:
  ; apply Split_Url (function)
  %t104 = load {ptr, ptr}, ptr %text_s12350
  %t105 = call ptr @sparrow__client_wire__split_url_s2633336377({ptr, ptr} %t104)
  call void @llvm.memmove.p0.p0.i64(ptr %parts_s12351, ptr %t105, i64 23, i1 false)
  br label %L269
L269:
  br label %L266
L268:
  %t107 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  store i8 0, ptr %t107
  br label %L270
L270:
  br label %L266
L266:
  %t109 = phi ptr [ %parts_s12351, %L269 ], [ %parts_s12351, %L270 ]
  ; [sparrow-client.adb:136:7]
  ; IF statement
  ; -- evaluate condition
  %t111 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t112 = load i8, ptr %t111  ; .Valid
  %t114 = icmp ne i8 %t112, 0
  %t115 = xor i1 %t114, 1
  %t113 = zext i1 %t115 to i8
  %t116 = icmp ne i8 %t113, 0
  br i1 %t116, label %L272, label %L273  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L272:
  ; [sparrow-client.adb:137:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t117 = getelementptr [26 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd13, 1
  %t120 = load {ptr, ptr}, ptr %url_s12349
  %a.bounds.121 = extractvalue {ptr, ptr} %fat.119, 1
  %a1.first.addr.122 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  %a1.first.123 = load i32, ptr %a1.first.addr.122
  %a1.last.addr.124 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  %a1.last.125 = load i32, ptr %a1.last.addr.124
  %a.data.126 = extractvalue {ptr, ptr} %fat.119, 0
  %a.bounds.127 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 0
  %a1.first.129 = load i32, ptr %a1.first.addr.128
  %a1.last.addr.130 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.131 = load i32, ptr %a1.last.addr.130
  %a.data.132 = extractvalue {ptr, ptr} %t120, 0
  %t133 = sext i32 %a1.first.123 to i64
  %t134 = sext i32 %a1.last.125 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %t139 = sext i32 %a1.first.129 to i64
  %t140 = sext i32 %a1.last.131 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = add i64 %t138, %t144
  %t146 = icmp eq i64 %t138, 0
  %t147 = select i1 %t146, i32 %a1.first.129, i32 %a1.first.123  ; result low (null-left → right's low)
  %t148 = sext i32 %t147 to i64
  %t149 = add i64 %t148, %t145
  %t150 = sub i64 %t149, 1  ; low + total_len - 1
  %t151 = sext i32 %a1.last.131 to i64
  %t152 = select i1 %t146, i64 %t151, i64 %t150  ; result high (null-left → right's high)
  %t153 = icmp ne i64 %t145, 0
  %t155 = sext i32 2147483647 to i64
  %t156 = icmp sgt i64 %t152, %t155
  %t157 = and i1 %t156, %t153  ; upper-bound check (non-null result)
  br i1 %t157, label %L274, label %L275, !prof !0
L274:
  br label %L261  ; catenation result upper bound exceeds index subtype
L275:
  %a.block.bytes = add i64 %t145, 8  ; bounds and elements together
  %a.bounds.159 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.160 = getelementptr i8, ptr %a.bounds.159, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.160, ptr %a.data.126, i64 %t138, i1 false)
  %t161 = getelementptr i8, ptr %a.data.160, i64 %t138
  call void @llvm.memcpy.p0.p0.i64(ptr %t161, ptr %a.data.132, i64 %t144, i1 false)
  %t162 = trunc i64 %t152 to i32
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  store i32 %t147, ptr %a1.first.addr.163
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  store i32 %t162, ptr %a1.last.addr.164
  %fat.data.165 = insertvalue {ptr, ptr} undef, ptr %a.data.160, 0
  %fat.166 = insertvalue {ptr, ptr} %fat.data.165, ptr %a.bounds.159, 1
  %t167 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.166)
  call void @__ada_pend_message({ptr, ptr} %t167)
  %t168 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t168)  ; raise statement
  unreachable
L273:
  br label %L271
  ; -- END IF
L271:
  ; [sparrow-client.adb:139:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:140:10]
  ; CONST Host : {ptr, ptr}
  ; apply Slice (function)
  %t171 = load {ptr, ptr}, ptr %text_s12350
  %t173 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t174 = load i8, ptr %t173  ; .Valid
  %t176 = icmp eq i8 %t174, 1
  br i1 %t176, label %L277, label %L276, !prof !1
L276:
  br label %L261  ; discriminant check failed
L277:
  %t177 = getelementptr i8, ptr %parts_s12351, i64 2  ; field
  %t178 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t171, ptr %t177)
  store {ptr, ptr} %t178, ptr %host_s12352  ; the object IS the result
  ; [sparrow-client.adb:141:10]
  ; CONST Target : {ptr, ptr}
  ; apply Slice (function)
  %t179 = load {ptr, ptr}, ptr %text_s12350
  %t181 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t182 = load i8, ptr %t181  ; .Valid
  %t184 = icmp eq i8 %t182, 1
  br i1 %t184, label %L279, label %L278, !prof !1
L278:
  br label %L261  ; discriminant check failed
L279:
  %t185 = getelementptr i8, ptr %parts_s12351, i64 15  ; field
  %t186 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t179, ptr %t185)
  store {ptr, ptr} %t186, ptr %target_s12353  ; the object IS the result
  ; [sparrow-client.adb:142:10]
  ; CONST Default : i32
  ; [sparrow-client.adb:142:61]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t188 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t189 = load i8, ptr %t188  ; .Valid
  %t191 = icmp eq i8 %t189, 1
  br i1 %t191, label %L282, label %L281, !prof !1
L281:
  br label %L261  ; discriminant check failed
L282:
  %t192 = getelementptr i8, ptr %parts_s12351, i64 1  ; field
  %t193 = load i8, ptr %t192  ; .Secure
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L283, label %L284  ; IF expression condition
L283:
  %t195 = add i32 0, 443
  br label %L285
L285:
  br label %L280
L284:
  %t196 = add i32 0, 80
  br label %L286
L286:
  br label %L280
L280:
  %t197 = phi i32 [ %t195, %L285 ], [ %t196, %L286 ]
  store i32 %t197, ptr %default_s12354
  ; [sparrow-client.adb:143:10]
  ; CONST Shown_Host : {ptr, ptr}
  ; [sparrow-client.adb:143:41]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t199 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t200 = load i8, ptr %t199  ; .Valid
  %t202 = icmp eq i8 %t200, 1
  br i1 %t202, label %L289, label %L288, !prof !1
L288:
  br label %L261  ; discriminant check failed
L289:
  %t203 = getelementptr i8, ptr %parts_s12351, i64 10  ; field
  %t204 = load i8, ptr %t203  ; .Bracketed
  %t205 = icmp ne i8 %t204, 0
  br i1 %t205, label %L290, label %L291  ; IF expression condition
L290:
  %t206 = getelementptr [1 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr @.bnd14, 1
  %t209 = load {ptr, ptr}, ptr %host_s12352
  %t210 = getelementptr [1 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.211 = insertvalue {ptr, ptr} undef, ptr %t210, 0
  %fat.212 = insertvalue {ptr, ptr} %fat.data.211, ptr @.bnd15, 1
  %a.bounds.213 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.214 = getelementptr inbounds i32, ptr %a.bounds.213, i32 0
  %a1.first.215 = load i32, ptr %a1.first.addr.214
  %a1.last.addr.216 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  %a1.last.217 = load i32, ptr %a1.last.addr.216
  %a.data.218 = extractvalue {ptr, ptr} %fat.208, 0
  %a.bounds.219 = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %a.data.224 = extractvalue {ptr, ptr} %t209, 0
  %a.bounds.225 = extractvalue {ptr, ptr} %fat.212, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %a.data.230 = extractvalue {ptr, ptr} %fat.212, 0
  %t231 = sext i32 %a1.first.215 to i64
  %t232 = sext i32 %a1.last.217 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %t237 = sext i32 %a1.first.221 to i64
  %t238 = sext i32 %a1.last.223 to i64
  %t239 = sub i64 %t238, %t237
  %t240 = add i64 %t239, 1
  %t241 = icmp sgt i64 %t237, %t238
  %t242 = select i1 %t241, i64 0, i64 %t240
  %t243 = add i64 %t236, %t242
  %t244 = sext i32 %a1.first.227 to i64
  %t245 = sext i32 %a1.last.229 to i64
  %t246 = sub i64 %t245, %t244
  %t247 = add i64 %t246, 1
  %t248 = icmp sgt i64 %t244, %t245
  %t249 = select i1 %t248, i64 0, i64 %t247
  %t250 = add i64 %t243, %t249
  %t251 = icmp eq i64 %t236, 0
  %t252 = select i1 %t251, i32 %a1.first.221, i32 %a1.first.215  ; result low (null-left → right's low)
  %t253 = icmp eq i64 %t243, 0
  %t254 = select i1 %t253, i32 %a1.first.227, i32 %t252  ; result low (null-left → right's low)
  %t255 = sext i32 %t254 to i64
  %t256 = add i64 %t255, %t250
  %t257 = sub i64 %t256, 1  ; low + total_len - 1
  %t258 = sext i32 %a1.last.229 to i64
  %t259 = select i1 %t253, i64 %t258, i64 %t257  ; result high (null-left → right's high)
  %t260 = icmp ne i64 %t250, 0
  %t262 = sext i32 2147483647 to i64
  %t263 = icmp sgt i64 %t259, %t262
  %t264 = and i1 %t263, %t260  ; upper-bound check (non-null result)
  br i1 %t264, label %L292, label %L293, !prof !0
L292:
  br label %L261  ; catenation result upper bound exceeds index subtype
L293:
  %a.block.bytes.265 = add i64 %t250, 8  ; bounds and elements together
  %a.bounds.266 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.265)
  %a.data.267 = getelementptr i8, ptr %a.bounds.266, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.267, ptr %a.data.218, i64 %t236, i1 false)
  %t268 = getelementptr i8, ptr %a.data.267, i64 %t236
  call void @llvm.memcpy.p0.p0.i64(ptr %t268, ptr %a.data.224, i64 %t242, i1 false)
  %t269 = add i64 %t236, %t242  ; past operand 2
  %t270 = getelementptr i8, ptr %a.data.267, i64 %t269
  call void @llvm.memcpy.p0.p0.i64(ptr %t270, ptr %a.data.230, i64 %t249, i1 false)
  %t271 = trunc i64 %t259 to i32
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  store i32 %t254, ptr %a1.first.addr.272
  %a1.last.addr.273 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  store i32 %t271, ptr %a1.last.addr.273
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %a.data.267, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr %a.bounds.266, 1
  br label %L294
L294:
  br label %L287
L291:
  %t276 = load {ptr, ptr}, ptr %host_s12352
  br label %L295
L295:
  br label %L287
L287:
  %t277 = phi {ptr, ptr} [ %fat.275, %L294 ], [ %t276, %L295 ]
  %a.data.278 = extractvalue {ptr, ptr} %t277, 0
  %a.bounds.279 = extractvalue {ptr, ptr} %t277, 1
  %a1.first.addr.280 = getelementptr inbounds i32, ptr %a.bounds.279, i32 0
  %a1.first.281 = load i32, ptr %a1.first.addr.280
  %a1.last.addr.282 = getelementptr inbounds i32, ptr %a.bounds.279, i32 1
  %a1.last.283 = load i32, ptr %a1.last.addr.282
  %t284 = sext i32 %a1.first.281 to i64
  %t285 = sext i32 %a1.last.283 to i64
  %t286 = sub i64 %t285, %t284
  %t287 = add i64 %t286, 1
  %t288 = icmp sgt i64 %t284, %t285
  %t289 = select i1 %t288, i64 0, i64 %t287
  %stack.now.290 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.291 = ptrtoint ptr %stack.now.290 to i64
  %frame.reaches.292 = sub i64 %stack.now.addr.291, %t289  ; where this frame reaches
  %stack.floor.293 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.294 = icmp ugt i64 %frame.reaches.292, %stack.floor.293
  br i1 %stack.fits.294, label %L297, label %L296, !prof !1  ; stack extent probe
L296:
  call void @__ada_stack_check(i64 %t289)  ; storage exhaustion check
  br label %L297
L297:
  %t295 = alloca i8, i64 %t289, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t295)
  call void @llvm.memcpy.p0.p0.i64(ptr %t295, ptr %a.data.278, i64 %t289, i1 false)
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.slot.296, i32 0
  store i32 %a1.first.281, ptr %a1.first.addr.297
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.slot.296, i32 1
  store i32 %a1.last.283, ptr %a1.last.addr.298
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %t295, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr %a.bounds.slot.296, 1
  store {ptr, ptr} %fat.300, ptr %shown_host_s12355
  ; [sparrow-client.adb:144:10]
  ; CONST Host_Header : {ptr, ptr}
  %t301 = load {ptr, ptr}, ptr %shown_host_s12355
  ; [sparrow-client.adb:145:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t303 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t304 = load i8, ptr %t303  ; .Valid
  %t306 = icmp eq i8 %t304, 1
  br i1 %t306, label %L300, label %L299, !prof !1
L299:
  br label %L261  ; discriminant check failed
L300:
  %t307 = getelementptr i8, ptr %parts_s12351, i64 11  ; field
  %t308 = load i32, ptr %t307  ; .Port
  %t309 = load i32, ptr %default_s12354, !range !9
  %t310 = icmp eq i32 %t308, %t309
  %t311 = zext i1 %t310 to i8
  %t312 = icmp ne i8 %t311, 0
  br i1 %t312, label %L301, label %L302  ; IF expression condition
L301:
  %t313 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.314 = insertvalue {ptr, ptr} undef, ptr %t313, 0
  %fat.315 = insertvalue {ptr, ptr} %fat.data.314, ptr @.bnd16, 1
  br label %L303
L303:
  br label %L298
L302:
  %t316 = getelementptr [1 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.317 = insertvalue {ptr, ptr} undef, ptr %t316, 0
  %fat.318 = insertvalue {ptr, ptr} %fat.data.317, ptr @.bnd17, 1
  ; apply Image (function)
  %t320 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t321 = load i8, ptr %t320  ; .Valid
  %t323 = icmp eq i8 %t321, 1
  br i1 %t323, label %L305, label %L304, !prof !1
L304:
  br label %L261  ; discriminant check failed
L305:
  %t324 = getelementptr i8, ptr %parts_s12351, i64 11  ; field
  %t325 = load i32, ptr %t324  ; .Port
  %t326 = call {ptr, ptr} @sparrow__client__image_s2923835748(i32 %t325)
  %a.bounds.327 = extractvalue {ptr, ptr} %fat.318, 1
  %a1.first.addr.328 = getelementptr inbounds i32, ptr %a.bounds.327, i32 0
  %a1.first.329 = load i32, ptr %a1.first.addr.328
  %a1.last.addr.330 = getelementptr inbounds i32, ptr %a.bounds.327, i32 1
  %a1.last.331 = load i32, ptr %a1.last.addr.330
  %a.data.332 = extractvalue {ptr, ptr} %fat.318, 0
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
  br i1 %t363, label %L306, label %L307, !prof !0
L306:
  br label %L261  ; catenation result upper bound exceeds index subtype
L307:
  %a.block.bytes.364 = add i64 %t351, 8  ; bounds and elements together
  %a.bounds.365 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.364)
  %a.data.366 = getelementptr i8, ptr %a.bounds.365, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.366, ptr %a.data.332, i64 %t344, i1 false)
  %t367 = getelementptr i8, ptr %a.data.366, i64 %t344
  call void @llvm.memcpy.p0.p0.i64(ptr %t367, ptr %a.data.338, i64 %t350, i1 false)
  %t368 = trunc i64 %t358 to i32
  %a1.first.addr.369 = getelementptr inbounds i32, ptr %a.bounds.365, i32 0
  store i32 %t353, ptr %a1.first.addr.369
  %a1.last.addr.370 = getelementptr inbounds i32, ptr %a.bounds.365, i32 1
  store i32 %t368, ptr %a1.last.addr.370
  %fat.data.371 = insertvalue {ptr, ptr} undef, ptr %a.data.366, 0
  %fat.372 = insertvalue {ptr, ptr} %fat.data.371, ptr %a.bounds.365, 1
  br label %L308
L308:
  br label %L298
L298:
  %t373 = phi {ptr, ptr} [ %fat.315, %L303 ], [ %fat.372, %L308 ]
  %a.bounds.374 = extractvalue {ptr, ptr} %t301, 1
  %a1.first.addr.375 = getelementptr inbounds i32, ptr %a.bounds.374, i32 0
  %a1.first.376 = load i32, ptr %a1.first.addr.375
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.374, i32 1
  %a1.last.378 = load i32, ptr %a1.last.addr.377
  %a.data.379 = extractvalue {ptr, ptr} %t301, 0
  %a.bounds.380 = extractvalue {ptr, ptr} %t373, 1
  %a1.first.addr.381 = getelementptr inbounds i32, ptr %a.bounds.380, i32 0
  %a1.first.382 = load i32, ptr %a1.first.addr.381
  %a1.last.addr.383 = getelementptr inbounds i32, ptr %a.bounds.380, i32 1
  %a1.last.384 = load i32, ptr %a1.last.addr.383
  %a.data.385 = extractvalue {ptr, ptr} %t373, 0
  %t386 = sext i32 %a1.first.376 to i64
  %t387 = sext i32 %a1.last.378 to i64
  %t388 = sub i64 %t387, %t386
  %t389 = add i64 %t388, 1
  %t390 = icmp sgt i64 %t386, %t387
  %t391 = select i1 %t390, i64 0, i64 %t389
  %t392 = sext i32 %a1.first.382 to i64
  %t393 = sext i32 %a1.last.384 to i64
  %t394 = sub i64 %t393, %t392
  %t395 = add i64 %t394, 1
  %t396 = icmp sgt i64 %t392, %t393
  %t397 = select i1 %t396, i64 0, i64 %t395
  %t398 = add i64 %t391, %t397
  %t399 = icmp eq i64 %t391, 0
  %t400 = select i1 %t399, i32 %a1.first.382, i32 %a1.first.376  ; result low (null-left → right's low)
  %t401 = sext i32 %t400 to i64
  %t402 = add i64 %t401, %t398
  %t403 = sub i64 %t402, 1  ; low + total_len - 1
  %t404 = sext i32 %a1.last.384 to i64
  %t405 = select i1 %t399, i64 %t404, i64 %t403  ; result high (null-left → right's high)
  %t406 = icmp ne i64 %t398, 0
  %t408 = sext i32 2147483647 to i64
  %t409 = icmp sgt i64 %t405, %t408
  %t410 = and i1 %t409, %t406  ; upper-bound check (non-null result)
  br i1 %t410, label %L309, label %L310, !prof !0
L309:
  br label %L261  ; catenation result upper bound exceeds index subtype
L310:
  %a.block.bytes.411 = add i64 %t398, 8  ; bounds and elements together
  %stack.now.412 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.413 = ptrtoint ptr %stack.now.412 to i64
  %frame.reaches.414 = sub i64 %stack.now.addr.413, %a.block.bytes.411  ; where this frame reaches
  %stack.floor.415 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.416 = icmp ugt i64 %frame.reaches.414, %stack.floor.415
  br i1 %stack.fits.416, label %L312, label %L311, !prof !1  ; stack extent probe
L311:
  call void @__ada_stack_check(i64 %a.block.bytes.411)  ; storage exhaustion check
  br label %L312
L312:
  %t417 = alloca i8, i64 %a.block.bytes.411, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t417)
  %a.data.418 = getelementptr i8, ptr %t417, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.418, ptr %a.data.379, i64 %t391, i1 false)
  %t419 = getelementptr i8, ptr %a.data.418, i64 %t391
  call void @llvm.memcpy.p0.p0.i64(ptr %t419, ptr %a.data.385, i64 %t397, i1 false)
  %t420 = trunc i64 %t405 to i32
  %a1.first.addr.421 = getelementptr inbounds i32, ptr %t417, i32 0
  store i32 %t400, ptr %a1.first.addr.421
  %a1.last.addr.422 = getelementptr inbounds i32, ptr %t417, i32 1
  store i32 %t420, ptr %a1.last.addr.422
  %fat.data.423 = insertvalue {ptr, ptr} undef, ptr %a.data.418, 0
  %fat.424 = insertvalue {ptr, ptr} %fat.data.423, ptr %t417, 1
  store {ptr, ptr} %fat.424, ptr %host_header_s12356  ; the object IS the result
  store i32 0, ptr %t425
  %t426 = call ptr @__ada_master_current()
  store ptr %t426, ptr %t427
  br label %L313
L315:
  %t428 = load ptr, ptr %t427
  call void @__ada_master_unwind(ptr %t428)
  br label %L314
L313:
  ; [sparrow-client.adb:147:10]
  ; RETURN from Destination_Of
  %t429 = invoke ptr @__ada_sec_stack_alloc(i64 101)  ; the result, built where it is returned
          to label %L317 unwind label %L316
L317:
  %t430 = getelementptr i8, ptr %t429, i64 0  ; field
  %t432 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t433 = load i8, ptr %t432  ; .Valid
  %t435 = icmp eq i8 %t433, 1
  br i1 %t435, label %L319, label %L318, !prof !1
L318:
  %t436 = ptrtoint ptr @__exc.constraint_error to i64
  %t437 = inttoptr i64 %t436 to ptr
  store ptr %t437, ptr @__current_exception  ; discriminant check failed
  %t438 = load ptr, ptr @__pending_detail
  store ptr %t438, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L319:
  %t439 = getelementptr i8, ptr %parts_s12351, i64 1  ; field
  %t440 = load i8, ptr %t439  ; .Secure
  store i8 %t440, ptr %t430
  %t441 = getelementptr i8, ptr %t429, i64 1  ; field
  ; apply To_Str_Unbound (function)
  %t442 = load {ptr, ptr}, ptr %host_s12352
  %t443 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t442)
          to label %L320 unwind label %L316
L320:
  store ptr %t443, ptr %t444
  store i32 1, ptr %t425
  call void @llvm.memcpy.p0.p0.i64(ptr %t441, ptr %t443, i64 24, i1 false)
  store ptr null, ptr %t444
  store i32 0, ptr %t425
  %t445 = getelementptr i8, ptr %t429, i64 25  ; field
  %t447 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t448 = load i8, ptr %t447  ; .Valid
  %t450 = icmp eq i8 %t448, 1
  br i1 %t450, label %L322, label %L321, !prof !1
L321:
  %t451 = ptrtoint ptr @__exc.constraint_error to i64
  %t452 = inttoptr i64 %t451 to ptr
  store ptr %t452, ptr @__current_exception  ; discriminant check failed
  %t453 = load ptr, ptr @__pending_detail
  store ptr %t453, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L322:
  %t454 = getelementptr i8, ptr %parts_s12351, i64 11  ; field
  %t455 = load i32, ptr %t454  ; .Port
  store i32 %t455, ptr %t445
  %t456 = getelementptr i8, ptr %t429, i64 29  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-client.adb:151:31]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t458 = load {ptr, ptr}, ptr %target_s12353
  %a.bounds.459 = extractvalue {ptr, ptr} %t458, 1
  %a1.first.addr.460 = getelementptr inbounds i32, ptr %a.bounds.459, i32 0
  %a1.first.461 = load i32, ptr %a1.first.addr.460
  %a1.last.addr.462 = getelementptr inbounds i32, ptr %a.bounds.459, i32 1
  %a1.last.463 = load i32, ptr %a1.last.addr.462
  %t464 = sext i32 %a1.first.461 to i64
  %t465 = sext i32 %a1.last.463 to i64
  %t466 = sub i64 %t465, %t464
  %t467 = add i64 %t466, 1
  %t468 = icmp sgt i64 %t464, %t465
  %t469 = select i1 %t468, i64 0, i64 %t467
  %t470 = add i32 0, 0
  %t472 = sext i32 %t470 to i64
  %t471 = icmp eq i64 %t469, %t472
  %t473 = zext i1 %t471 to i8
  %t474 = icmp ne i8 %t473, 0
  br i1 %t474, label %L324, label %L325  ; IF expression condition
L324:
  %t475 = getelementptr [1 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.476 = insertvalue {ptr, ptr} undef, ptr %t475, 0
  %fat.477 = insertvalue {ptr, ptr} %fat.data.476, ptr @.bnd18, 1
  br label %L326
L326:
  br label %L323
L325:
  ; -- condition of arm #2
  ; apply Target (symbol)
  %t478 = load {ptr, ptr}, ptr %target_s12353
  %a.data.479 = extractvalue {ptr, ptr} %t478, 0
  %a.bounds.480 = extractvalue {ptr, ptr} %t478, 1
  %a1.first.addr.481 = getelementptr inbounds i32, ptr %a.bounds.480, i32 0
  %a1.first.482 = load i32, ptr %a1.first.addr.481
  %a1.last.addr.483 = getelementptr inbounds i32, ptr %a.bounds.480, i32 1
  %a1.last.484 = load i32, ptr %a1.last.addr.483
  %t486 = load {ptr, ptr}, ptr %target_s12353
  %a.bounds.487 = extractvalue {ptr, ptr} %t486, 1
  %a1.first.addr.488 = getelementptr inbounds i32, ptr %a.bounds.487, i32 0
  %a1.first.489 = load i32, ptr %a1.first.addr.488
  %a.last = sext i32 %a1.first.489 to i64
  %t491 = sext i32 %a1.first.482 to i64
  %t492 = sext i32 %a1.last.484 to i64
  %index.offset = sub i64 %a.last, %t491  ; index - first
  %t494 = sub i64 %t492, %t491
  %t495 = add i64 %t494, 1
  %t496 = icmp slt i64 %t495, 1
  %index.room = select i1 %t496, i64 0, i64 %t495  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L327, label %L328, !prof !0
L327:
  %t499 = ptrtoint ptr @__exc.constraint_error to i64
  %t500 = inttoptr i64 %t499 to ptr
  store ptr %t500, ptr @__current_exception  ; index check failed
  %t501 = load ptr, ptr @__pending_detail
  store ptr %t501, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L328:
  %t502 = sext i32 %a1.first.489 to i64
  %t503 = sext i32 %a1.first.482 to i64
  %elt.offset = sub nsw i64 %t502, %t503  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.479, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t507 = add i8 0, 47
  %t508 = icmp eq i8 %a.elt, %t507
  %t509 = zext i1 %t508 to i8
  %t510 = icmp ne i8 %t509, 0
  br i1 %t510, label %L329, label %L330  ; IF expression condition
L329:
  %t511 = load {ptr, ptr}, ptr %target_s12353
  br label %L331
L331:
  br label %L323
L330:
  %t512 = getelementptr [1 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.513 = insertvalue {ptr, ptr} undef, ptr %t512, 0
  %fat.514 = insertvalue {ptr, ptr} %fat.data.513, ptr @.bnd19, 1
  %t515 = load {ptr, ptr}, ptr %target_s12353
  %a.bounds.516 = extractvalue {ptr, ptr} %fat.514, 1
  %a1.first.addr.517 = getelementptr inbounds i32, ptr %a.bounds.516, i32 0
  %a1.first.518 = load i32, ptr %a1.first.addr.517
  %a1.last.addr.519 = getelementptr inbounds i32, ptr %a.bounds.516, i32 1
  %a1.last.520 = load i32, ptr %a1.last.addr.519
  %a.data.521 = extractvalue {ptr, ptr} %fat.514, 0
  %a.bounds.522 = extractvalue {ptr, ptr} %t515, 1
  %a1.first.addr.523 = getelementptr inbounds i32, ptr %a.bounds.522, i32 0
  %a1.first.524 = load i32, ptr %a1.first.addr.523
  %a1.last.addr.525 = getelementptr inbounds i32, ptr %a.bounds.522, i32 1
  %a1.last.526 = load i32, ptr %a1.last.addr.525
  %a.data.527 = extractvalue {ptr, ptr} %t515, 0
  %t528 = sext i32 %a1.first.518 to i64
  %t529 = sext i32 %a1.last.520 to i64
  %t530 = sub i64 %t529, %t528
  %t531 = add i64 %t530, 1
  %t532 = icmp sgt i64 %t528, %t529
  %t533 = select i1 %t532, i64 0, i64 %t531
  %t534 = sext i32 %a1.first.524 to i64
  %t535 = sext i32 %a1.last.526 to i64
  %t536 = sub i64 %t535, %t534
  %t537 = add i64 %t536, 1
  %t538 = icmp sgt i64 %t534, %t535
  %t539 = select i1 %t538, i64 0, i64 %t537
  %t540 = add i64 %t533, %t539
  %t541 = icmp eq i64 %t533, 0
  %t542 = select i1 %t541, i32 %a1.first.524, i32 %a1.first.518  ; result low (null-left → right's low)
  %t543 = sext i32 %t542 to i64
  %t544 = add i64 %t543, %t540
  %t545 = sub i64 %t544, 1  ; low + total_len - 1
  %t546 = sext i32 %a1.last.526 to i64
  %t547 = select i1 %t541, i64 %t546, i64 %t545  ; result high (null-left → right's high)
  %t548 = icmp ne i64 %t540, 0
  %t550 = sext i32 2147483647 to i64
  %t551 = icmp sgt i64 %t547, %t550
  %t552 = and i1 %t551, %t548  ; upper-bound check (non-null result)
  br i1 %t552, label %L332, label %L333, !prof !0
L332:
  %t553 = ptrtoint ptr @__exc.constraint_error to i64
  %t554 = inttoptr i64 %t553 to ptr
  store ptr %t554, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t555 = load ptr, ptr @__pending_detail
  store ptr %t555, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L333:
  %a.block.bytes.556 = add i64 %t540, 8  ; bounds and elements together
  %a.bounds.557 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.556)
          to label %L334 unwind label %L316
L334:
  %a.data.558 = getelementptr i8, ptr %a.bounds.557, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.558, ptr %a.data.521, i64 %t533, i1 false)
  %t559 = getelementptr i8, ptr %a.data.558, i64 %t533
  call void @llvm.memcpy.p0.p0.i64(ptr %t559, ptr %a.data.527, i64 %t539, i1 false)
  %t560 = trunc i64 %t547 to i32
  %a1.first.addr.561 = getelementptr inbounds i32, ptr %a.bounds.557, i32 0
  store i32 %t542, ptr %a1.first.addr.561
  %a1.last.addr.562 = getelementptr inbounds i32, ptr %a.bounds.557, i32 1
  store i32 %t560, ptr %a1.last.addr.562
  %fat.data.563 = insertvalue {ptr, ptr} undef, ptr %a.data.558, 0
  %fat.564 = insertvalue {ptr, ptr} %fat.data.563, ptr %a.bounds.557, 1
  br label %L335
L335:
  br label %L323
L323:
  %t565 = phi {ptr, ptr} [ %fat.477, %L326 ], [ %t511, %L331 ], [ %fat.564, %L335 ]
  %t566 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t565)
          to label %L336 unwind label %L316
L336:
  store ptr %t566, ptr %t567
  store i32 1, ptr %t425
  call void @llvm.memcpy.p0.p0.i64(ptr %t456, ptr %t566, i64 24, i1 false)
  store ptr null, ptr %t567
  store i32 0, ptr %t425
  %t568 = getelementptr i8, ptr %t429, i64 53  ; field
  ; apply To_Str_Unbound (function)
  ; [sparrow-client.adb:154:32]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t570 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t571 = load i8, ptr %t570  ; .Valid
  %t573 = icmp eq i8 %t571, 1
  br i1 %t573, label %L339, label %L338, !prof !1
L338:
  %t574 = ptrtoint ptr @__exc.constraint_error to i64
  %t575 = inttoptr i64 %t574 to ptr
  store ptr %t575, ptr @__current_exception  ; discriminant check failed
  %t576 = load ptr, ptr @__pending_detail
  store ptr %t576, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L339:
  %t577 = getelementptr i8, ptr %parts_s12351, i64 1  ; field
  %t578 = load i8, ptr %t577  ; .Secure
  %t579 = icmp ne i8 %t578, 0
  br i1 %t579, label %L340, label %L341  ; IF expression condition
L340:
  %t580 = getelementptr [8 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.581 = insertvalue {ptr, ptr} undef, ptr %t580, 0
  %fat.582 = insertvalue {ptr, ptr} %fat.data.581, ptr @.bnd20, 1
  br label %L342
L342:
  br label %L337
L341:
  %t583 = getelementptr [7 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.584 = insertvalue {ptr, ptr} undef, ptr %t583, 0
  %fat.585 = insertvalue {ptr, ptr} %fat.data.584, ptr @.bnd21, 1
  br label %L343
L343:
  br label %L337
L337:
  %t586 = phi {ptr, ptr} [ %fat.582, %L342 ], [ %fat.585, %L343 ]
  %t587 = load {ptr, ptr}, ptr %shown_host_s12355
  %t588 = getelementptr [1 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.589 = insertvalue {ptr, ptr} undef, ptr %t588, 0
  %fat.590 = insertvalue {ptr, ptr} %fat.data.589, ptr @.bnd22, 1
  ; apply Image (function)
  %t592 = getelementptr i8, ptr %parts_s12351, i64 0  ; field
  %t593 = load i8, ptr %t592  ; .Valid
  %t595 = icmp eq i8 %t593, 1
  br i1 %t595, label %L345, label %L344, !prof !1
L344:
  %t596 = ptrtoint ptr @__exc.constraint_error to i64
  %t597 = inttoptr i64 %t596 to ptr
  store ptr %t597, ptr @__current_exception  ; discriminant check failed
  %t598 = load ptr, ptr @__pending_detail
  store ptr %t598, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L345:
  %t599 = getelementptr i8, ptr %parts_s12351, i64 11  ; field
  %t600 = load i32, ptr %t599  ; .Port
  %t601 = invoke {ptr, ptr} @sparrow__client__image_s2923835748(i32 %t600)
          to label %L346 unwind label %L316
L346:
  %a.bounds.602 = extractvalue {ptr, ptr} %t586, 1
  %a1.first.addr.603 = getelementptr inbounds i32, ptr %a.bounds.602, i32 0
  %a1.first.604 = load i32, ptr %a1.first.addr.603
  %a1.last.addr.605 = getelementptr inbounds i32, ptr %a.bounds.602, i32 1
  %a1.last.606 = load i32, ptr %a1.last.addr.605
  %a.data.607 = extractvalue {ptr, ptr} %t586, 0
  %a.bounds.608 = extractvalue {ptr, ptr} %t587, 1
  %a1.first.addr.609 = getelementptr inbounds i32, ptr %a.bounds.608, i32 0
  %a1.first.610 = load i32, ptr %a1.first.addr.609
  %a1.last.addr.611 = getelementptr inbounds i32, ptr %a.bounds.608, i32 1
  %a1.last.612 = load i32, ptr %a1.last.addr.611
  %a.data.613 = extractvalue {ptr, ptr} %t587, 0
  %a.bounds.614 = extractvalue {ptr, ptr} %fat.590, 1
  %a1.first.addr.615 = getelementptr inbounds i32, ptr %a.bounds.614, i32 0
  %a1.first.616 = load i32, ptr %a1.first.addr.615
  %a1.last.addr.617 = getelementptr inbounds i32, ptr %a.bounds.614, i32 1
  %a1.last.618 = load i32, ptr %a1.last.addr.617
  %a.data.619 = extractvalue {ptr, ptr} %fat.590, 0
  %a.bounds.620 = extractvalue {ptr, ptr} %t601, 1
  %a1.first.addr.621 = getelementptr inbounds i32, ptr %a.bounds.620, i32 0
  %a1.first.622 = load i32, ptr %a1.first.addr.621
  %a1.last.addr.623 = getelementptr inbounds i32, ptr %a.bounds.620, i32 1
  %a1.last.624 = load i32, ptr %a1.last.addr.623
  %a.data.625 = extractvalue {ptr, ptr} %t601, 0
  %t626 = sext i32 %a1.first.604 to i64
  %t627 = sext i32 %a1.last.606 to i64
  %t628 = sub i64 %t627, %t626
  %t629 = add i64 %t628, 1
  %t630 = icmp sgt i64 %t626, %t627
  %t631 = select i1 %t630, i64 0, i64 %t629
  %t632 = sext i32 %a1.first.610 to i64
  %t633 = sext i32 %a1.last.612 to i64
  %t634 = sub i64 %t633, %t632
  %t635 = add i64 %t634, 1
  %t636 = icmp sgt i64 %t632, %t633
  %t637 = select i1 %t636, i64 0, i64 %t635
  %t638 = add i64 %t631, %t637
  %t639 = sext i32 %a1.first.616 to i64
  %t640 = sext i32 %a1.last.618 to i64
  %t641 = sub i64 %t640, %t639
  %t642 = add i64 %t641, 1
  %t643 = icmp sgt i64 %t639, %t640
  %t644 = select i1 %t643, i64 0, i64 %t642
  %t645 = add i64 %t638, %t644
  %t646 = sext i32 %a1.first.622 to i64
  %t647 = sext i32 %a1.last.624 to i64
  %t648 = sub i64 %t647, %t646
  %t649 = add i64 %t648, 1
  %t650 = icmp sgt i64 %t646, %t647
  %t651 = select i1 %t650, i64 0, i64 %t649
  %t652 = add i64 %t645, %t651
  %t653 = icmp eq i64 %t631, 0
  %t654 = select i1 %t653, i32 %a1.first.610, i32 %a1.first.604  ; result low (null-left → right's low)
  %t655 = icmp eq i64 %t638, 0
  %t656 = select i1 %t655, i32 %a1.first.616, i32 %t654  ; result low (null-left → right's low)
  %t657 = icmp eq i64 %t645, 0
  %t658 = select i1 %t657, i32 %a1.first.622, i32 %t656  ; result low (null-left → right's low)
  %t659 = sext i32 %t658 to i64
  %t660 = add i64 %t659, %t652
  %t661 = sub i64 %t660, 1  ; low + total_len - 1
  %t662 = sext i32 %a1.last.624 to i64
  %t663 = select i1 %t657, i64 %t662, i64 %t661  ; result high (null-left → right's high)
  %t664 = icmp ne i64 %t652, 0
  %t666 = sext i32 2147483647 to i64
  %t667 = icmp sgt i64 %t663, %t666
  %t668 = and i1 %t667, %t664  ; upper-bound check (non-null result)
  br i1 %t668, label %L347, label %L348, !prof !0
L347:
  %t669 = ptrtoint ptr @__exc.constraint_error to i64
  %t670 = inttoptr i64 %t669 to ptr
  store ptr %t670, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t671 = load ptr, ptr @__pending_detail
  store ptr %t671, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L348:
  %a.block.bytes.672 = add i64 %t652, 8  ; bounds and elements together
  %a.bounds.673 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.672)
          to label %L349 unwind label %L316
L349:
  %a.data.674 = getelementptr i8, ptr %a.bounds.673, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.674, ptr %a.data.607, i64 %t631, i1 false)
  %t675 = getelementptr i8, ptr %a.data.674, i64 %t631
  call void @llvm.memcpy.p0.p0.i64(ptr %t675, ptr %a.data.613, i64 %t637, i1 false)
  %t676 = add i64 %t631, %t637  ; past operand 2
  %t677 = getelementptr i8, ptr %a.data.674, i64 %t676
  call void @llvm.memcpy.p0.p0.i64(ptr %t677, ptr %a.data.619, i64 %t644, i1 false)
  %t678 = add i64 %t676, %t644  ; past operand 3
  %t679 = getelementptr i8, ptr %a.data.674, i64 %t678
  call void @llvm.memcpy.p0.p0.i64(ptr %t679, ptr %a.data.625, i64 %t651, i1 false)
  %t680 = trunc i64 %t663 to i32
  %a1.first.addr.681 = getelementptr inbounds i32, ptr %a.bounds.673, i32 0
  store i32 %t658, ptr %a1.first.addr.681
  %a1.last.addr.682 = getelementptr inbounds i32, ptr %a.bounds.673, i32 1
  store i32 %t680, ptr %a1.last.addr.682
  %fat.data.683 = insertvalue {ptr, ptr} undef, ptr %a.data.674, 0
  %fat.684 = insertvalue {ptr, ptr} %fat.data.683, ptr %a.bounds.673, 1
  %t685 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.684)
          to label %L350 unwind label %L316
L350:
  store ptr %t685, ptr %t686
  store i32 1, ptr %t425
  call void @llvm.memcpy.p0.p0.i64(ptr %t568, ptr %t685, i64 24, i1 false)
  store ptr null, ptr %t686
  store i32 0, ptr %t425
  %t687 = getelementptr i8, ptr %t429, i64 77  ; field
  ; apply To_Str_Unbound (function)
  %t688 = load {ptr, ptr}, ptr %host_header_s12356
  %t689 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t688)
          to label %L351 unwind label %L316
L351:
  store ptr %t689, ptr %t690
  store i32 1, ptr %t425
  call void @llvm.memcpy.p0.p0.i64(ptr %t687, ptr %t689, i64 24, i1 false)
  store ptr null, ptr %t690
  store i32 0, ptr %t425
  ret ptr %t429
L316:
  %t691 = landingpad { ptr, i32 }
          cleanup
  br label %L315
L314:
  call void @__ada_reraise()
  unreachable
L352:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L353
L353:
  %t693 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t693)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Resolve
  ; [sparrow-client.adb:161:4]
; ============================================================
define {ptr, ptr} @sparrow__client__resolve_s3608015767({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(101) %p1) {
entry:
  %location_s12358 = alloca {ptr, ptr}
  %scheme_s12360 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %origin_s12361 = alloca {ptr, ptr}
  %target_s12362 = alloca {ptr, ptr}
  %path_last_s12363 = alloca i32
  %slash_s12364 = alloca i32
  %colon_s12365 = alloca i32
  %index_s12366 = alloca i32  ; loop parameter
  %index_s12367 = alloca i32  ; loop parameter
  %index_s12368 = alloca i32  ; loop parameter
  %t223 = alloca i1  ; membership choices
  %a.bounds.slot.345 = alloca [2 x i32]  ; bounds for 1 dims
  %t381 = alloca i1  ; whether the elements agree
  %a.bounds.slot.614 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.708 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L355, label %L354, !prof !1  ; stack extent probe
L354:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L355
L355:
  store {ptr, ptr} %p0, ptr %location_s12358
  %base_s12359 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-client.adb:162:7]
  ; CONST Scheme : {ptr, ptr}
  ; [sparrow-client.adb:162:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %base_s12359, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Secure
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L357, label %L358  ; IF expression condition
L357:
  %t9 = getelementptr [6 x i8], ptr @.str20, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd23, 1
  br label %L359
L359:
  br label %L356
L358:
  %t12 = getelementptr [5 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd24, 1
  br label %L360
L360:
  br label %L356
L356:
  %t15 = phi {ptr, ptr} [ %fat, %L359 ], [ %fat.14, %L360 ]
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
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
  %stack.now.28 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.29 = ptrtoint ptr %stack.now.28 to i64
  %frame.reaches = sub i64 %stack.now.addr.29, %t27  ; where this frame reaches
  %stack.floor.31 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.32 = icmp ugt i64 %frame.reaches, %stack.floor.31
  br i1 %stack.fits.32, label %L362, label %L361, !prof !1  ; stack extent probe
L361:
  call void @__ada_stack_check(i64 %t27)  ; storage exhaustion check
  br label %L362
L362:
  %t33 = alloca i8, i64 %t27, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t33)
  call void @llvm.memcpy.p0.p0.i64(ptr %t33, ptr %a.data, i64 %t27, i1 false)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.36
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.38, ptr %scheme_s12360
  ; [sparrow-client.adb:163:7]
  ; CONST Origin : {ptr, ptr}
  %t39 = load {ptr, ptr}, ptr %scheme_s12360
  %t40 = getelementptr [2 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd25, 1
  ; apply To_Str (function)
  %t44 = getelementptr i8, ptr %base_s12359, i64 77  ; field
  %t45 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t44)
  %a.bounds.46 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %a.data.51 = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %fat.42, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %a.data.57 = extractvalue {ptr, ptr} %fat.42, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %a.data.63 = extractvalue {ptr, ptr} %t45, 0
  %t64 = sext i32 %a1.first.48 to i64
  %t65 = sext i32 %a1.last.50 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t70 = sext i32 %a1.first.54 to i64
  %t71 = sext i32 %a1.last.56 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = add i64 %t69, %t75
  %t77 = sext i32 %a1.first.60 to i64
  %t78 = sext i32 %a1.last.62 to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t83 = add i64 %t76, %t82
  %t84 = icmp eq i64 %t69, 0
  %t85 = select i1 %t84, i32 %a1.first.54, i32 %a1.first.48  ; result low (null-left → right's low)
  %t86 = icmp eq i64 %t76, 0
  %t87 = select i1 %t86, i32 %a1.first.60, i32 %t85  ; result low (null-left → right's low)
  %t88 = sext i32 %t87 to i64
  %t89 = add i64 %t88, %t83
  %t90 = sub i64 %t89, 1  ; low + total_len - 1
  %t91 = sext i32 %a1.last.62 to i64
  %t92 = select i1 %t86, i64 %t91, i64 %t90  ; result high (null-left → right's high)
  %t93 = icmp ne i64 %t83, 0
  %t95 = sext i32 2147483647 to i64
  %t96 = icmp sgt i64 %t92, %t95
  %t97 = and i1 %t96, %t93  ; upper-bound check (non-null result)
  br i1 %t97, label %L363, label %L364, !prof !0
L363:
  br label %L365
L365:
  %t98 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t98)  ; catenation result upper bound exceeds index subtype
  unreachable
L364:
  %a.block.bytes = add i64 %t83, 8  ; bounds and elements together
  %stack.now.100 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.101 = ptrtoint ptr %stack.now.100 to i64
  %frame.reaches.102 = sub i64 %stack.now.addr.101, %a.block.bytes  ; where this frame reaches
  %stack.floor.103 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.104 = icmp ugt i64 %frame.reaches.102, %stack.floor.103
  br i1 %stack.fits.104, label %L367, label %L366, !prof !1  ; stack extent probe
L366:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L367
L367:
  %t105 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t105)
  %a.data.106 = getelementptr i8, ptr %t105, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.106, ptr %a.data.51, i64 %t69, i1 false)
  %t107 = getelementptr i8, ptr %a.data.106, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t107, ptr %a.data.57, i64 %t75, i1 false)
  %t108 = add i64 %t69, %t75  ; past operand 2
  %t109 = getelementptr i8, ptr %a.data.106, i64 %t108
  call void @llvm.memcpy.p0.p0.i64(ptr %t109, ptr %a.data.63, i64 %t82, i1 false)
  %t110 = trunc i64 %t92 to i32
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %t105, i32 0
  store i32 %t87, ptr %a1.first.addr.111
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %t105, i32 1
  store i32 %t110, ptr %a1.last.addr.112
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %a.data.106, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr %t105, 1
  store {ptr, ptr} %fat.114, ptr %origin_s12361  ; the object IS the result
  ; [sparrow-client.adb:164:7]
  ; CONST Target : {ptr, ptr}
  ; apply To_Str (function)
  %t116 = getelementptr i8, ptr %base_s12359, i64 29  ; field
  %t117 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t116)
  store {ptr, ptr} %t117, ptr %target_s12362  ; the object IS the result
  ; [sparrow-client.adb:165:7]
  ; VAR Path_Last : i32
  %t119 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.120 = extractvalue {ptr, ptr} %t119, 1
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  store i32 %a1.last.122, ptr %path_last_s12363
  ; [sparrow-client.adb:166:7]
  ; VAR Slash : i32
  %t124 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.125 = extractvalue {ptr, ptr} %t124, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  store i32 %a1.first.127, ptr %slash_s12364
  ; [sparrow-client.adb:167:7]
  ; VAR Colon : i32
  %t128 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t128, ptr %colon_s12365
  ; [sparrow-client.adb:169:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t129 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.130 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.132, %a1.last.134
  br i1 %Index.range.null, label %L371, label %L368, !prof !5  ; -> loop.exit / loop.init
L368:
  store i32 %a1.first.132, ptr %index_s12366
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L369
L369:
  %t137 = load i32, ptr %index_s12366
  ; [sparrow-client.adb:170:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Target (symbol)
  %t138 = load {ptr, ptr}, ptr %target_s12362
  %a.data.139 = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.140 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = load i32, ptr %index_s12366, !range !7
  %t146 = sext i32 %t145 to i64
  %t147 = sext i32 %a1.first.142 to i64
  %elt.offset = sub nsw i64 %t146, %t147  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.139, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t151 = add i8 0, 63
  %t152 = icmp eq i8 %a.elt, %t151
  %t153 = zext i1 %t152 to i8
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L373, label %L374  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L373:
  ; [sparrow-client.adb:171:13]
  ; ASSIGN Path_Last :=
  %t155 = load i32, ptr %index_s12366, !range !7
  %t156 = add i32 0, 1
  %t158 = sub nsw i32 %t155, %t156  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t158, ptr %path_last_s12363  ; assignment
  ; [sparrow-client.adb:172:13]
  ; EXIT (innermost loop)
  br label %L371  ; unconditional exit
L374:
  br label %L372
  ; -- END IF
L372:
  br label %L370
L370:
  %Index.at.last = icmp eq i32 %t137, %a1.last.134
  br i1 %Index.at.last, label %L371, label %L375  ; -> loop.exit / loop.inc
L375:
  %t161 = add nsw i32 %t137, 1
  store i32 %t161, ptr %index_s12366
  br label %L369
L371:
  ; [sparrow-client.adb:175:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t163 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.164 = extractvalue {ptr, ptr} %t163, 1
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.164, i32 0
  %a1.first.166 = load i32, ptr %a1.first.addr.165
  %t167 = load i32, ptr %path_last_s12363, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.168 = icmp sgt i32 %a1.first.166, %t167
  br i1 %Index.range.null.168, label %L379, label %L376, !prof !5  ; -> loop.exit / loop.init
L376:
  store i32 %a1.first.166, ptr %index_s12367
  %iteration.mark.169 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L377
L377:
  %t170 = load i32, ptr %index_s12367
  ; [sparrow-client.adb:176:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Target (symbol)
  %t171 = load {ptr, ptr}, ptr %target_s12362
  %a.data.172 = extractvalue {ptr, ptr} %t171, 0
  %a.bounds.173 = extractvalue {ptr, ptr} %t171, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = load i32, ptr %index_s12367, !range !7
  %a.last = sext i32 %t178 to i64
  %t180 = sext i32 %a1.first.175 to i64
  %t181 = sext i32 %a1.last.177 to i64
  %index.offset = sub i64 %a.last, %t180  ; index - first
  %t183 = sub i64 %t181, %t180
  %t184 = add i64 %t183, 1
  %t185 = icmp slt i64 %t184, 1
  %index.room = select i1 %t185, i64 0, i64 %t184  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L381, label %L382, !prof !0
L381:
  br label %L365  ; index check failed
L382:
  %t188 = sext i32 %t178 to i64
  %t189 = sext i32 %a1.first.175 to i64
  %elt.offset.190 = sub nsw i64 %t188, %t189  ; index - A'FIRST
  %a.elt.addr.191 = getelementptr inbounds i8, ptr %a.data.172, i64 %elt.offset.190  ; &A (I)
  %a.elt.192 = load i8, ptr %a.elt.addr.191  ; A (I)
  %t193 = add i8 0, 47
  %t194 = icmp eq i8 %a.elt.192, %t193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br i1 %t196, label %L383, label %L384  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L383:
  ; [sparrow-client.adb:177:13]
  ; ASSIGN Slash :=
  %t197 = load i32, ptr %index_s12367, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t197, ptr %slash_s12364  ; assignment
  br label %L380
L384:
  br label %L380
  ; -- END IF
L380:
  br label %L378
L378:
  %Index.at.last.199 = icmp eq i32 %t170, %t167
  br i1 %Index.at.last.199, label %L379, label %L385  ; -> loop.exit / loop.inc
L385:
  %t200 = add nsw i32 %t170, 1
  store i32 %t200, ptr %index_s12367
  br label %L377
L379:
  ; [sparrow-client.adb:180:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t201 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.202 = extractvalue {ptr, ptr} %t201, 1
  %a1.first.addr.203 = getelementptr inbounds i32, ptr %a.bounds.202, i32 0
  %a1.first.204 = load i32, ptr %a1.first.addr.203
  %a1.last.addr.205 = getelementptr inbounds i32, ptr %a.bounds.202, i32 1
  %a1.last.206 = load i32, ptr %a1.last.addr.205
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.207 = icmp sgt i32 %a1.first.204, %a1.last.206
  br i1 %Index.range.null.207, label %L389, label %L386, !prof !5  ; -> loop.exit / loop.init
L386:
  store i32 %a1.first.204, ptr %index_s12368
  %iteration.mark.208 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L387
L387:
  %t209 = load i32, ptr %index_s12368
  ; [sparrow-client.adb:181:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  ; apply Location (symbol)
  %t210 = load {ptr, ptr}, ptr %location_s12358
  %a.data.211 = extractvalue {ptr, ptr} %t210, 0
  %a.bounds.212 = extractvalue {ptr, ptr} %t210, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %t217 = load i32, ptr %index_s12368, !range !7
  %t218 = sext i32 %t217 to i64
  %t219 = sext i32 %a1.first.214 to i64
  %elt.offset.220 = sub nsw i64 %t218, %t219  ; index - A'FIRST
  %a.elt.addr.221 = getelementptr inbounds i8, ptr %a.data.211, i64 %elt.offset.220  ; &A (I)
  %a.elt.222 = load i8, ptr %a.elt.addr.221  ; A (I)
  store i1 true, ptr %t223
  %t224 = add i8 0, 47
  %t225 = icmp eq i8 %a.elt.222, %t224
  %t226 = xor i1 %t225, 1
  %t227 = load i1, ptr %t223
  %t228 = and i1 %t227, %t226
  store i1 %t228, ptr %t223
  %t229 = load i1, ptr %t223
  br i1 %t229, label %L391, label %L390  ; try the next choice while none has matched
L391:
  %t230 = add i8 0, 63
  %t231 = icmp eq i8 %a.elt.222, %t230
  %t232 = xor i1 %t231, 1
  %t233 = load i1, ptr %t223
  %t234 = and i1 %t233, %t232
  store i1 %t234, ptr %t223
  %t235 = load i1, ptr %t223
  br i1 %t235, label %L392, label %L390  ; try the next choice while none has matched
L392:
  %t236 = add i8 0, 35
  %t237 = icmp eq i8 %a.elt.222, %t236
  %t238 = xor i1 %t237, 1
  %t239 = load i1, ptr %t223
  %t240 = and i1 %t239, %t238
  store i1 %t240, ptr %t223
  br label %L390
L390:
  %t241 = load i1, ptr %t223
  %t242 = xor i1 %t241, 1
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L389, label %L393
L393:
  ; [sparrow-client.adb:182:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Location (symbol)
  %t245 = load {ptr, ptr}, ptr %location_s12358
  %a.data.246 = extractvalue {ptr, ptr} %t245, 0
  %a.bounds.247 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.247, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.247, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %t252 = load i32, ptr %index_s12368, !range !7
  %t253 = sext i32 %t252 to i64
  %t254 = sext i32 %a1.first.249 to i64
  %elt.offset.255 = sub nsw i64 %t253, %t254  ; index - A'FIRST
  %a.elt.addr.256 = getelementptr inbounds i8, ptr %a.data.246, i64 %elt.offset.255  ; &A (I)
  %a.elt.257 = load i8, ptr %a.elt.addr.256  ; A (I)
  %t258 = add i8 0, 58
  %t259 = icmp eq i8 %a.elt.257, %t258
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br i1 %t261, label %L395, label %L396  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L395:
  ; [sparrow-client.adb:183:13]
  ; ASSIGN Colon :=
  %t262 = load i32, ptr %index_s12368, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t262, ptr %colon_s12365  ; assignment
  ; [sparrow-client.adb:184:13]
  ; EXIT (innermost loop)
  br label %L389  ; unconditional exit
L396:
  br label %L394
  ; -- END IF
L394:
  br label %L388
L388:
  %Index.at.last.264 = icmp eq i32 %t209, %a1.last.206
  br i1 %Index.at.last.264, label %L389, label %L397  ; -> loop.exit / loop.inc
L397:
  %t265 = add nsw i32 %t209, 1
  store i32 %t265, ptr %index_s12368
  br label %L387
L389:
  ; [sparrow-client.adb:188:7]
  ; IF statement
  ; -- evaluate condition
  %t266 = load i32, ptr %colon_s12365, !range !8
  %t268 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.269 = extractvalue {ptr, ptr} %t268, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %t272 = icmp sgt i32 %t266, %a1.first.271
  %t273 = zext i1 %t272 to i8
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L399, label %L400  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L399:
  ; [sparrow-client.adb:189:10]
  ; RETURN from Resolve
  %t275 = load {ptr, ptr}, ptr %location_s12358
  %a.data.276 = extractvalue {ptr, ptr} %t275, 0
  %a.bounds.277 = extractvalue {ptr, ptr} %t275, 1
  %a1.first.addr.278 = getelementptr inbounds i32, ptr %a.bounds.277, i32 0
  %a1.first.279 = load i32, ptr %a1.first.addr.278
  %a1.last.addr.280 = getelementptr inbounds i32, ptr %a.bounds.277, i32 1
  %a1.last.281 = load i32, ptr %a1.last.addr.280
  %t282 = sext i32 %a1.first.279 to i64
  %t283 = sext i32 %a1.last.281 to i64
  %t284 = sub i64 %t283, %t282
  %t285 = add i64 %t284, 1
  %t286 = icmp sgt i64 %t282, %t283
  %t287 = select i1 %t286, i64 0, i64 %t285
  %t288 = mul i64 %t287, 1
  %a.block.bytes.289 = add i64 %t288, 8  ; bounds and elements together
  %a.bounds.290 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.289)
  %a.data.291 = getelementptr i8, ptr %a.bounds.290, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.290, ptr %a.bounds.277, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.291, ptr %a.data.276, i64 %t288, i1 false)
  %fat.data.292 = insertvalue {ptr, ptr} undef, ptr %a.data.291, 0
  %fat.293 = insertvalue {ptr, ptr} %fat.data.292, ptr %a.bounds.290, 1
  ret {ptr, ptr} %fat.293

  ; -- ELSIF #1
  ; [sparrow-client.adb:190:7]
L400:
  %t295 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.296 = extractvalue {ptr, ptr} %t295, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %t301 = sext i32 %a1.first.298 to i64
  %t302 = sext i32 %a1.last.300 to i64
  %t303 = sub i64 %t302, %t301
  %t304 = add i64 %t303, 1
  %t305 = icmp sgt i64 %t301, %t302
  %t306 = select i1 %t305, i64 0, i64 %t304
  %t307 = add i32 0, 2
  %t309 = sext i32 %t307 to i64
  %t308 = icmp sge i64 %t306, %t309
  %t310 = zext i1 %t308 to i8
  %t311 = icmp ne i8 %t310, 0
  br label %Landthen_check403
Landthen_check403:
  br i1 %t311, label %Landthen_right401, label %Landthen_done402
Landthen_right401:
  ; apply Location (symbol)
  %t312 = load {ptr, ptr}, ptr %location_s12358
  %a.data.313 = extractvalue {ptr, ptr} %t312, 0
  %a.bounds.314 = extractvalue {ptr, ptr} %t312, 1
  %a1.first.addr.315 = getelementptr inbounds i32, ptr %a.bounds.314, i32 0
  %a1.first.316 = load i32, ptr %a1.first.addr.315
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.314, i32 1
  %a1.last.318 = load i32, ptr %a1.last.addr.317
  %t320 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.321 = extractvalue {ptr, ptr} %t320, 1
  %a1.first.addr.322 = getelementptr inbounds i32, ptr %a.bounds.321, i32 0
  %a1.first.323 = load i32, ptr %a1.first.addr.322
  %t325 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.326 = extractvalue {ptr, ptr} %t325, 1
  %a1.first.addr.327 = getelementptr inbounds i32, ptr %a.bounds.326, i32 0
  %a1.first.328 = load i32, ptr %a1.first.addr.327
  %t329 = add i32 0, 1
  %t331 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.328, i32 %t329)
  %t332 = extractvalue {i32, i1} %t331, 0
  %t333 = extractvalue {i32, i1} %t331, 1
  br i1 %t333, label %L404, label %L405, !prof !0
L404:
  br label %L365  ; arithmetic overflow
L405:
  %t334 = icmp slt i32 %a1.first.323, %a1.first.316
  %t335 = icmp sgt i32 %a1.first.323, %a1.last.318
  %t336 = or i1 %t334, %t335
  %t337 = icmp slt i32 %t332, %a1.first.316
  %t338 = or i1 %t336, %t337
  %t339 = icmp sgt i32 %t332, %a1.last.318
  %t340 = or i1 %t338, %t339
  %t341 = icmp sle i32 %a1.first.323, %t332
  %t342 = and i1 %t340, %t341
  br i1 %t342, label %L406, label %L407, !prof !0
L406:
  br label %L365  ; slice bound outside array
L407:
  %t343 = sub i32 %a1.first.323, %a1.first.316
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.313, i32 %t343  ; &A (slice'FIRST)
  %a1.first.addr.346 = getelementptr inbounds i32, ptr %a.bounds.slot.345, i32 0
  store i32 %a1.first.323, ptr %a1.first.addr.346
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.slot.345, i32 1
  store i32 %t332, ptr %a1.last.addr.347
  %fat.data.348 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.349 = insertvalue {ptr, ptr} %fat.data.348, ptr %a.bounds.slot.345, 1
  %t350 = getelementptr [2 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.351 = insertvalue {ptr, ptr} undef, ptr %t350, 0
  %fat.352 = insertvalue {ptr, ptr} %fat.data.351, ptr @.bnd26, 1
  %a.bounds.353 = extractvalue {ptr, ptr} %fat.349, 1
  %a1.first.addr.354 = getelementptr inbounds i32, ptr %a.bounds.353, i32 0
  %a1.first.355 = load i32, ptr %a1.first.addr.354
  %a1.last.addr.356 = getelementptr inbounds i32, ptr %a.bounds.353, i32 1
  %a1.last.357 = load i32, ptr %a1.last.addr.356
  %t358 = sext i32 %a1.first.355 to i64
  %t359 = sext i32 %a1.last.357 to i64
  %t360 = sub i64 %t359, %t358
  %t361 = add i64 %t360, 1
  %t362 = icmp sgt i64 %t358, %t359
  %t363 = select i1 %t362, i64 0, i64 %t361
  %a.bounds.364 = extractvalue {ptr, ptr} %fat.352, 1
  %a1.first.addr.365 = getelementptr inbounds i32, ptr %a.bounds.364, i32 0
  %a1.first.366 = load i32, ptr %a1.first.addr.365
  %a1.last.addr.367 = getelementptr inbounds i32, ptr %a.bounds.364, i32 1
  %a1.last.368 = load i32, ptr %a1.last.addr.367
  %t369 = sext i32 %a1.first.366 to i64
  %t370 = sext i32 %a1.last.368 to i64
  %t371 = sub i64 %t370, %t369
  %t372 = add i64 %t371, 1
  %t373 = icmp sgt i64 %t369, %t370
  %t374 = select i1 %t373, i64 0, i64 %t372
  %t375 = icmp eq i64 %t363, %t374
  %a.data.376 = extractvalue {ptr, ptr} %fat.349, 0
  %a.data.377 = extractvalue {ptr, ptr} %fat.352, 0
  %t378 = icmp eq i64 %t363, 0
  %t379 = icmp eq i64 %t374, 0
  %t380 = and i1 %t378, %t379
  store i1 %t375, ptr %t381
  br i1 %t375, label %L408, label %L409
L408:
  %t382 = call i32 @memcmp (ptr %a.data.376, ptr %a.data.377, i64 %t363)
  %t383 = icmp eq i32 %t382, 0
  store i1 %t383, ptr %t381
  br label %L409
L409:
  %t384 = load i1, ptr %t381
  %t385 = or i1 %t380, %t384
  %t386 = zext i1 %t385 to i8
  %t387 = icmp ne i8 %t386, 0
  br label %Landthen_merge410
Landthen_merge410:
  br label %Landthen_done402
Landthen_done402:
  %t388 = phi i1 [ false, %Landthen_check403 ], [ %t387, %Landthen_merge410 ]
  %t389 = zext i1 %t388 to i8
  %t390 = icmp ne i8 %t389, 0
  br i1 %t390, label %L411, label %L412  ; ELSIF cond
L411:
  ; [sparrow-client.adb:191:10]
  ; RETURN from Resolve
  %t391 = load {ptr, ptr}, ptr %scheme_s12360
  %t392 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.393 = extractvalue {ptr, ptr} %t391, 1
  %a1.first.addr.394 = getelementptr inbounds i32, ptr %a.bounds.393, i32 0
  %a1.first.395 = load i32, ptr %a1.first.addr.394
  %a1.last.addr.396 = getelementptr inbounds i32, ptr %a.bounds.393, i32 1
  %a1.last.397 = load i32, ptr %a1.last.addr.396
  %a.data.398 = extractvalue {ptr, ptr} %t391, 0
  %a.bounds.399 = extractvalue {ptr, ptr} %t392, 1
  %a1.first.addr.400 = getelementptr inbounds i32, ptr %a.bounds.399, i32 0
  %a1.first.401 = load i32, ptr %a1.first.addr.400
  %a1.last.addr.402 = getelementptr inbounds i32, ptr %a.bounds.399, i32 1
  %a1.last.403 = load i32, ptr %a1.last.addr.402
  %a.data.404 = extractvalue {ptr, ptr} %t392, 0
  %t405 = sext i32 %a1.first.395 to i64
  %t406 = sext i32 %a1.last.397 to i64
  %t407 = sub i64 %t406, %t405
  %t408 = add i64 %t407, 1
  %t409 = icmp sgt i64 %t405, %t406
  %t410 = select i1 %t409, i64 0, i64 %t408
  %t411 = sext i32 %a1.first.401 to i64
  %t412 = sext i32 %a1.last.403 to i64
  %t413 = sub i64 %t412, %t411
  %t414 = add i64 %t413, 1
  %t415 = icmp sgt i64 %t411, %t412
  %t416 = select i1 %t415, i64 0, i64 %t414
  %t417 = add i64 %t410, %t416
  %t418 = icmp eq i64 %t410, 0
  %t419 = select i1 %t418, i32 %a1.first.401, i32 %a1.first.395  ; result low (null-left → right's low)
  %t420 = sext i32 %t419 to i64
  %t421 = add i64 %t420, %t417
  %t422 = sub i64 %t421, 1  ; low + total_len - 1
  %t423 = sext i32 %a1.last.403 to i64
  %t424 = select i1 %t418, i64 %t423, i64 %t422  ; result high (null-left → right's high)
  %t425 = icmp ne i64 %t417, 0
  %t427 = sext i32 2147483647 to i64
  %t428 = icmp sgt i64 %t424, %t427
  %t429 = and i1 %t428, %t425  ; upper-bound check (non-null result)
  br i1 %t429, label %L413, label %L414, !prof !0
L413:
  br label %L365  ; catenation result upper bound exceeds index subtype
L414:
  %a.block.bytes.430 = add i64 %t417, 8  ; bounds and elements together
  %a.bounds.431 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.430)
  %a.data.432 = getelementptr i8, ptr %a.bounds.431, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.432, ptr %a.data.398, i64 %t410, i1 false)
  %t433 = getelementptr i8, ptr %a.data.432, i64 %t410
  call void @llvm.memcpy.p0.p0.i64(ptr %t433, ptr %a.data.404, i64 %t416, i1 false)
  %t434 = trunc i64 %t424 to i32
  %a1.first.addr.435 = getelementptr inbounds i32, ptr %a.bounds.431, i32 0
  store i32 %t419, ptr %a1.first.addr.435
  %a1.last.addr.436 = getelementptr inbounds i32, ptr %a.bounds.431, i32 1
  store i32 %t434, ptr %a1.last.addr.436
  %fat.data.437 = insertvalue {ptr, ptr} undef, ptr %a.data.432, 0
  %fat.438 = insertvalue {ptr, ptr} %fat.data.437, ptr %a.bounds.431, 1
  ret {ptr, ptr} %fat.438

  ; -- ELSIF #2
  ; [sparrow-client.adb:192:7]
L412:
  %t440 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.441 = extractvalue {ptr, ptr} %t440, 1
  %a1.first.addr.442 = getelementptr inbounds i32, ptr %a.bounds.441, i32 0
  %a1.first.443 = load i32, ptr %a1.first.addr.442
  %a1.last.addr.444 = getelementptr inbounds i32, ptr %a.bounds.441, i32 1
  %a1.last.445 = load i32, ptr %a1.last.addr.444
  %t446 = sext i32 %a1.first.443 to i64
  %t447 = sext i32 %a1.last.445 to i64
  %t448 = sub i64 %t447, %t446
  %t449 = add i64 %t448, 1
  %t450 = icmp sgt i64 %t446, %t447
  %t451 = select i1 %t450, i64 0, i64 %t449
  %t452 = add i32 0, 0
  %t454 = sext i32 %t452 to i64
  %t453 = icmp sgt i64 %t451, %t454
  %t455 = zext i1 %t453 to i8
  %t456 = icmp ne i8 %t455, 0
  br label %Landthen_check417
Landthen_check417:
  br i1 %t456, label %Landthen_right415, label %Landthen_done416
Landthen_right415:
  ; apply Location (symbol)
  %t457 = load {ptr, ptr}, ptr %location_s12358
  %a.data.458 = extractvalue {ptr, ptr} %t457, 0
  %a.bounds.459 = extractvalue {ptr, ptr} %t457, 1
  %a1.first.addr.460 = getelementptr inbounds i32, ptr %a.bounds.459, i32 0
  %a1.first.461 = load i32, ptr %a1.first.addr.460
  %a1.last.addr.462 = getelementptr inbounds i32, ptr %a.bounds.459, i32 1
  %a1.last.463 = load i32, ptr %a1.last.addr.462
  %t465 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.466 = extractvalue {ptr, ptr} %t465, 1
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.466, i32 0
  %a1.first.468 = load i32, ptr %a1.first.addr.467
  %a.last.469 = sext i32 %a1.first.468 to i64
  %t470 = sext i32 %a1.first.461 to i64
  %t471 = sext i32 %a1.last.463 to i64
  %index.offset.472 = sub i64 %a.last.469, %t470  ; index - first
  %t473 = sub i64 %t471, %t470
  %t474 = add i64 %t473, 1
  %t475 = icmp slt i64 %t474, 1
  %index.room.476 = select i1 %t475, i64 0, i64 %t474  ; the elements
  %index.outside.477 = icmp uge i64 %index.offset.472, %index.room.476
  br i1 %index.outside.477, label %L418, label %L419, !prof !0
L418:
  br label %L365  ; index check failed
L419:
  %t478 = sext i32 %a1.first.468 to i64
  %t479 = sext i32 %a1.first.461 to i64
  %elt.offset.480 = sub nsw i64 %t478, %t479  ; index - A'FIRST
  %a.elt.addr.481 = getelementptr inbounds i8, ptr %a.data.458, i64 %elt.offset.480  ; &A (I)
  %a.elt.482 = load i8, ptr %a.elt.addr.481  ; A (I)
  %t483 = add i8 0, 47
  %t484 = icmp eq i8 %a.elt.482, %t483
  %t485 = zext i1 %t484 to i8
  %t486 = icmp ne i8 %t485, 0
  br label %Landthen_merge420
Landthen_merge420:
  br label %Landthen_done416
Landthen_done416:
  %t487 = phi i1 [ false, %Landthen_check417 ], [ %t486, %Landthen_merge420 ]
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br i1 %t489, label %L421, label %L422  ; ELSIF cond
L421:
  ; [sparrow-client.adb:193:10]
  ; RETURN from Resolve
  %t490 = load {ptr, ptr}, ptr %origin_s12361
  %t491 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.492 = extractvalue {ptr, ptr} %t490, 1
  %a1.first.addr.493 = getelementptr inbounds i32, ptr %a.bounds.492, i32 0
  %a1.first.494 = load i32, ptr %a1.first.addr.493
  %a1.last.addr.495 = getelementptr inbounds i32, ptr %a.bounds.492, i32 1
  %a1.last.496 = load i32, ptr %a1.last.addr.495
  %a.data.497 = extractvalue {ptr, ptr} %t490, 0
  %a.bounds.498 = extractvalue {ptr, ptr} %t491, 1
  %a1.first.addr.499 = getelementptr inbounds i32, ptr %a.bounds.498, i32 0
  %a1.first.500 = load i32, ptr %a1.first.addr.499
  %a1.last.addr.501 = getelementptr inbounds i32, ptr %a.bounds.498, i32 1
  %a1.last.502 = load i32, ptr %a1.last.addr.501
  %a.data.503 = extractvalue {ptr, ptr} %t491, 0
  %t504 = sext i32 %a1.first.494 to i64
  %t505 = sext i32 %a1.last.496 to i64
  %t506 = sub i64 %t505, %t504
  %t507 = add i64 %t506, 1
  %t508 = icmp sgt i64 %t504, %t505
  %t509 = select i1 %t508, i64 0, i64 %t507
  %t510 = sext i32 %a1.first.500 to i64
  %t511 = sext i32 %a1.last.502 to i64
  %t512 = sub i64 %t511, %t510
  %t513 = add i64 %t512, 1
  %t514 = icmp sgt i64 %t510, %t511
  %t515 = select i1 %t514, i64 0, i64 %t513
  %t516 = add i64 %t509, %t515
  %t517 = icmp eq i64 %t509, 0
  %t518 = select i1 %t517, i32 %a1.first.500, i32 %a1.first.494  ; result low (null-left → right's low)
  %t519 = sext i32 %t518 to i64
  %t520 = add i64 %t519, %t516
  %t521 = sub i64 %t520, 1  ; low + total_len - 1
  %t522 = sext i32 %a1.last.502 to i64
  %t523 = select i1 %t517, i64 %t522, i64 %t521  ; result high (null-left → right's high)
  %t524 = icmp ne i64 %t516, 0
  %t526 = sext i32 2147483647 to i64
  %t527 = icmp sgt i64 %t523, %t526
  %t528 = and i1 %t527, %t524  ; upper-bound check (non-null result)
  br i1 %t528, label %L423, label %L424, !prof !0
L423:
  br label %L365  ; catenation result upper bound exceeds index subtype
L424:
  %a.block.bytes.529 = add i64 %t516, 8  ; bounds and elements together
  %a.bounds.530 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.529)
  %a.data.531 = getelementptr i8, ptr %a.bounds.530, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.531, ptr %a.data.497, i64 %t509, i1 false)
  %t532 = getelementptr i8, ptr %a.data.531, i64 %t509
  call void @llvm.memcpy.p0.p0.i64(ptr %t532, ptr %a.data.503, i64 %t515, i1 false)
  %t533 = trunc i64 %t523 to i32
  %a1.first.addr.534 = getelementptr inbounds i32, ptr %a.bounds.530, i32 0
  store i32 %t518, ptr %a1.first.addr.534
  %a1.last.addr.535 = getelementptr inbounds i32, ptr %a.bounds.530, i32 1
  store i32 %t533, ptr %a1.last.addr.535
  %fat.data.536 = insertvalue {ptr, ptr} undef, ptr %a.data.531, 0
  %fat.537 = insertvalue {ptr, ptr} %fat.data.536, ptr %a.bounds.530, 1
  ret {ptr, ptr} %fat.537

  ; -- ELSIF #3
  ; [sparrow-client.adb:194:7]
L422:
  %t539 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.540 = extractvalue {ptr, ptr} %t539, 1
  %a1.first.addr.541 = getelementptr inbounds i32, ptr %a.bounds.540, i32 0
  %a1.first.542 = load i32, ptr %a1.first.addr.541
  %a1.last.addr.543 = getelementptr inbounds i32, ptr %a.bounds.540, i32 1
  %a1.last.544 = load i32, ptr %a1.last.addr.543
  %t545 = sext i32 %a1.first.542 to i64
  %t546 = sext i32 %a1.last.544 to i64
  %t547 = sub i64 %t546, %t545
  %t548 = add i64 %t547, 1
  %t549 = icmp sgt i64 %t545, %t546
  %t550 = select i1 %t549, i64 0, i64 %t548
  %t551 = add i32 0, 0
  %t553 = sext i32 %t551 to i64
  %t552 = icmp sgt i64 %t550, %t553
  %t554 = zext i1 %t552 to i8
  %t555 = icmp ne i8 %t554, 0
  br label %Landthen_check427
Landthen_check427:
  br i1 %t555, label %Landthen_right425, label %Landthen_done426
Landthen_right425:
  ; apply Location (symbol)
  %t556 = load {ptr, ptr}, ptr %location_s12358
  %a.data.557 = extractvalue {ptr, ptr} %t556, 0
  %a.bounds.558 = extractvalue {ptr, ptr} %t556, 1
  %a1.first.addr.559 = getelementptr inbounds i32, ptr %a.bounds.558, i32 0
  %a1.first.560 = load i32, ptr %a1.first.addr.559
  %a1.last.addr.561 = getelementptr inbounds i32, ptr %a.bounds.558, i32 1
  %a1.last.562 = load i32, ptr %a1.last.addr.561
  %t564 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.565 = extractvalue {ptr, ptr} %t564, 1
  %a1.first.addr.566 = getelementptr inbounds i32, ptr %a.bounds.565, i32 0
  %a1.first.567 = load i32, ptr %a1.first.addr.566
  %a.last.568 = sext i32 %a1.first.567 to i64
  %t569 = sext i32 %a1.first.560 to i64
  %t570 = sext i32 %a1.last.562 to i64
  %index.offset.571 = sub i64 %a.last.568, %t569  ; index - first
  %t572 = sub i64 %t570, %t569
  %t573 = add i64 %t572, 1
  %t574 = icmp slt i64 %t573, 1
  %index.room.575 = select i1 %t574, i64 0, i64 %t573  ; the elements
  %index.outside.576 = icmp uge i64 %index.offset.571, %index.room.575
  br i1 %index.outside.576, label %L428, label %L429, !prof !0
L428:
  br label %L365  ; index check failed
L429:
  %t577 = sext i32 %a1.first.567 to i64
  %t578 = sext i32 %a1.first.560 to i64
  %elt.offset.579 = sub nsw i64 %t577, %t578  ; index - A'FIRST
  %a.elt.addr.580 = getelementptr inbounds i8, ptr %a.data.557, i64 %elt.offset.579  ; &A (I)
  %a.elt.581 = load i8, ptr %a.elt.addr.580  ; A (I)
  %t582 = add i8 0, 63
  %t583 = icmp eq i8 %a.elt.581, %t582
  %t584 = zext i1 %t583 to i8
  %t585 = icmp ne i8 %t584, 0
  br label %Landthen_merge430
Landthen_merge430:
  br label %Landthen_done426
Landthen_done426:
  %t586 = phi i1 [ false, %Landthen_check427 ], [ %t585, %Landthen_merge430 ]
  %t587 = zext i1 %t586 to i8
  %t588 = icmp ne i8 %t587, 0
  br i1 %t588, label %L431, label %L432  ; ELSIF cond
L431:
  ; [sparrow-client.adb:195:10]
  ; RETURN from Resolve
  %t589 = load {ptr, ptr}, ptr %origin_s12361
  ; apply Target (symbol)
  %t590 = load {ptr, ptr}, ptr %target_s12362
  %a.data.591 = extractvalue {ptr, ptr} %t590, 0
  %a.bounds.592 = extractvalue {ptr, ptr} %t590, 1
  %a1.first.addr.593 = getelementptr inbounds i32, ptr %a.bounds.592, i32 0
  %a1.first.594 = load i32, ptr %a1.first.addr.593
  %a1.last.addr.595 = getelementptr inbounds i32, ptr %a.bounds.592, i32 1
  %a1.last.596 = load i32, ptr %a1.last.addr.595
  %t598 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.599 = extractvalue {ptr, ptr} %t598, 1
  %a1.first.addr.600 = getelementptr inbounds i32, ptr %a.bounds.599, i32 0
  %a1.first.601 = load i32, ptr %a1.first.addr.600
  %t602 = load i32, ptr %path_last_s12363, !range !8
  %t603 = icmp slt i32 %a1.first.601, %a1.first.594
  %t604 = icmp sgt i32 %a1.first.601, %a1.last.596
  %t605 = or i1 %t603, %t604
  %t606 = icmp slt i32 %t602, %a1.first.594
  %t607 = or i1 %t605, %t606
  %t608 = icmp sgt i32 %t602, %a1.last.596
  %t609 = or i1 %t607, %t608
  %t610 = icmp sle i32 %a1.first.601, %t602
  %t611 = and i1 %t609, %t610
  br i1 %t611, label %L433, label %L434, !prof !0
L433:
  br label %L365  ; slice bound outside array
L434:
  %t612 = sub i32 %a1.first.601, %a1.first.594
  %slice.data.613 = getelementptr inbounds [1 x i8], ptr %a.data.591, i32 %t612  ; &A (slice'FIRST)
  %a1.first.addr.615 = getelementptr inbounds i32, ptr %a.bounds.slot.614, i32 0
  store i32 %a1.first.601, ptr %a1.first.addr.615
  %a1.last.addr.616 = getelementptr inbounds i32, ptr %a.bounds.slot.614, i32 1
  store i32 %t602, ptr %a1.last.addr.616
  %fat.data.617 = insertvalue {ptr, ptr} undef, ptr %slice.data.613, 0
  %fat.618 = insertvalue {ptr, ptr} %fat.data.617, ptr %a.bounds.slot.614, 1
  %t619 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.620 = extractvalue {ptr, ptr} %t589, 1
  %a1.first.addr.621 = getelementptr inbounds i32, ptr %a.bounds.620, i32 0
  %a1.first.622 = load i32, ptr %a1.first.addr.621
  %a1.last.addr.623 = getelementptr inbounds i32, ptr %a.bounds.620, i32 1
  %a1.last.624 = load i32, ptr %a1.last.addr.623
  %a.data.625 = extractvalue {ptr, ptr} %t589, 0
  %a.bounds.626 = extractvalue {ptr, ptr} %fat.618, 1
  %a1.first.addr.627 = getelementptr inbounds i32, ptr %a.bounds.626, i32 0
  %a1.first.628 = load i32, ptr %a1.first.addr.627
  %a1.last.addr.629 = getelementptr inbounds i32, ptr %a.bounds.626, i32 1
  %a1.last.630 = load i32, ptr %a1.last.addr.629
  %a.data.631 = extractvalue {ptr, ptr} %fat.618, 0
  %a.bounds.632 = extractvalue {ptr, ptr} %t619, 1
  %a1.first.addr.633 = getelementptr inbounds i32, ptr %a.bounds.632, i32 0
  %a1.first.634 = load i32, ptr %a1.first.addr.633
  %a1.last.addr.635 = getelementptr inbounds i32, ptr %a.bounds.632, i32 1
  %a1.last.636 = load i32, ptr %a1.last.addr.635
  %a.data.637 = extractvalue {ptr, ptr} %t619, 0
  %t638 = sext i32 %a1.first.622 to i64
  %t639 = sext i32 %a1.last.624 to i64
  %t640 = sub i64 %t639, %t638
  %t641 = add i64 %t640, 1
  %t642 = icmp sgt i64 %t638, %t639
  %t643 = select i1 %t642, i64 0, i64 %t641
  %t644 = sext i32 %a1.first.628 to i64
  %t645 = sext i32 %a1.last.630 to i64
  %t646 = sub i64 %t645, %t644
  %t647 = add i64 %t646, 1
  %t648 = icmp sgt i64 %t644, %t645
  %t649 = select i1 %t648, i64 0, i64 %t647
  %t650 = add i64 %t643, %t649
  %t651 = sext i32 %a1.first.634 to i64
  %t652 = sext i32 %a1.last.636 to i64
  %t653 = sub i64 %t652, %t651
  %t654 = add i64 %t653, 1
  %t655 = icmp sgt i64 %t651, %t652
  %t656 = select i1 %t655, i64 0, i64 %t654
  %t657 = add i64 %t650, %t656
  %t658 = icmp eq i64 %t643, 0
  %t659 = select i1 %t658, i32 %a1.first.628, i32 %a1.first.622  ; result low (null-left → right's low)
  %t660 = icmp eq i64 %t650, 0
  %t661 = select i1 %t660, i32 %a1.first.634, i32 %t659  ; result low (null-left → right's low)
  %t662 = sext i32 %t661 to i64
  %t663 = add i64 %t662, %t657
  %t664 = sub i64 %t663, 1  ; low + total_len - 1
  %t665 = sext i32 %a1.last.636 to i64
  %t666 = select i1 %t660, i64 %t665, i64 %t664  ; result high (null-left → right's high)
  %t667 = icmp ne i64 %t657, 0
  %t669 = sext i32 2147483647 to i64
  %t670 = icmp sgt i64 %t666, %t669
  %t671 = and i1 %t670, %t667  ; upper-bound check (non-null result)
  br i1 %t671, label %L435, label %L436, !prof !0
L435:
  br label %L365  ; catenation result upper bound exceeds index subtype
L436:
  %a.block.bytes.672 = add i64 %t657, 8  ; bounds and elements together
  %a.bounds.673 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.672)
  %a.data.674 = getelementptr i8, ptr %a.bounds.673, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.674, ptr %a.data.625, i64 %t643, i1 false)
  %t675 = getelementptr i8, ptr %a.data.674, i64 %t643
  call void @llvm.memcpy.p0.p0.i64(ptr %t675, ptr %a.data.631, i64 %t649, i1 false)
  %t676 = add i64 %t643, %t649  ; past operand 2
  %t677 = getelementptr i8, ptr %a.data.674, i64 %t676
  call void @llvm.memcpy.p0.p0.i64(ptr %t677, ptr %a.data.637, i64 %t656, i1 false)
  %t678 = trunc i64 %t666 to i32
  %a1.first.addr.679 = getelementptr inbounds i32, ptr %a.bounds.673, i32 0
  store i32 %t661, ptr %a1.first.addr.679
  %a1.last.addr.680 = getelementptr inbounds i32, ptr %a.bounds.673, i32 1
  store i32 %t678, ptr %a1.last.addr.680
  %fat.data.681 = insertvalue {ptr, ptr} undef, ptr %a.data.674, 0
  %fat.682 = insertvalue {ptr, ptr} %fat.data.681, ptr %a.bounds.673, 1
  ret {ptr, ptr} %fat.682
L432:
  ; -- ELSE branch
  ; [sparrow-client.adb:197:10]
  ; RETURN from Resolve
  %t683 = load {ptr, ptr}, ptr %origin_s12361
  ; apply Target (symbol)
  %t684 = load {ptr, ptr}, ptr %target_s12362
  %a.data.685 = extractvalue {ptr, ptr} %t684, 0
  %a.bounds.686 = extractvalue {ptr, ptr} %t684, 1
  %a1.first.addr.687 = getelementptr inbounds i32, ptr %a.bounds.686, i32 0
  %a1.first.688 = load i32, ptr %a1.first.addr.687
  %a1.last.addr.689 = getelementptr inbounds i32, ptr %a.bounds.686, i32 1
  %a1.last.690 = load i32, ptr %a1.last.addr.689
  %t692 = load {ptr, ptr}, ptr %target_s12362
  %a.bounds.693 = extractvalue {ptr, ptr} %t692, 1
  %a1.first.addr.694 = getelementptr inbounds i32, ptr %a.bounds.693, i32 0
  %a1.first.695 = load i32, ptr %a1.first.addr.694
  %t696 = load i32, ptr %slash_s12364, !range !8
  %t697 = icmp slt i32 %a1.first.695, %a1.first.688
  %t698 = icmp sgt i32 %a1.first.695, %a1.last.690
  %t699 = or i1 %t697, %t698
  %t700 = icmp slt i32 %t696, %a1.first.688
  %t701 = or i1 %t699, %t700
  %t702 = icmp sgt i32 %t696, %a1.last.690
  %t703 = or i1 %t701, %t702
  %t704 = icmp sle i32 %a1.first.695, %t696
  %t705 = and i1 %t703, %t704
  br i1 %t705, label %L437, label %L438, !prof !0
L437:
  br label %L365  ; slice bound outside array
L438:
  %t706 = sub i32 %a1.first.695, %a1.first.688
  %slice.data.707 = getelementptr inbounds [1 x i8], ptr %a.data.685, i32 %t706  ; &A (slice'FIRST)
  %a1.first.addr.709 = getelementptr inbounds i32, ptr %a.bounds.slot.708, i32 0
  store i32 %a1.first.695, ptr %a1.first.addr.709
  %a1.last.addr.710 = getelementptr inbounds i32, ptr %a.bounds.slot.708, i32 1
  store i32 %t696, ptr %a1.last.addr.710
  %fat.data.711 = insertvalue {ptr, ptr} undef, ptr %slice.data.707, 0
  %fat.712 = insertvalue {ptr, ptr} %fat.data.711, ptr %a.bounds.slot.708, 1
  %t713 = load {ptr, ptr}, ptr %location_s12358
  %a.bounds.714 = extractvalue {ptr, ptr} %t683, 1
  %a1.first.addr.715 = getelementptr inbounds i32, ptr %a.bounds.714, i32 0
  %a1.first.716 = load i32, ptr %a1.first.addr.715
  %a1.last.addr.717 = getelementptr inbounds i32, ptr %a.bounds.714, i32 1
  %a1.last.718 = load i32, ptr %a1.last.addr.717
  %a.data.719 = extractvalue {ptr, ptr} %t683, 0
  %a.bounds.720 = extractvalue {ptr, ptr} %fat.712, 1
  %a1.first.addr.721 = getelementptr inbounds i32, ptr %a.bounds.720, i32 0
  %a1.first.722 = load i32, ptr %a1.first.addr.721
  %a1.last.addr.723 = getelementptr inbounds i32, ptr %a.bounds.720, i32 1
  %a1.last.724 = load i32, ptr %a1.last.addr.723
  %a.data.725 = extractvalue {ptr, ptr} %fat.712, 0
  %a.bounds.726 = extractvalue {ptr, ptr} %t713, 1
  %a1.first.addr.727 = getelementptr inbounds i32, ptr %a.bounds.726, i32 0
  %a1.first.728 = load i32, ptr %a1.first.addr.727
  %a1.last.addr.729 = getelementptr inbounds i32, ptr %a.bounds.726, i32 1
  %a1.last.730 = load i32, ptr %a1.last.addr.729
  %a.data.731 = extractvalue {ptr, ptr} %t713, 0
  %t732 = sext i32 %a1.first.716 to i64
  %t733 = sext i32 %a1.last.718 to i64
  %t734 = sub i64 %t733, %t732
  %t735 = add i64 %t734, 1
  %t736 = icmp sgt i64 %t732, %t733
  %t737 = select i1 %t736, i64 0, i64 %t735
  %t738 = sext i32 %a1.first.722 to i64
  %t739 = sext i32 %a1.last.724 to i64
  %t740 = sub i64 %t739, %t738
  %t741 = add i64 %t740, 1
  %t742 = icmp sgt i64 %t738, %t739
  %t743 = select i1 %t742, i64 0, i64 %t741
  %t744 = add i64 %t737, %t743
  %t745 = sext i32 %a1.first.728 to i64
  %t746 = sext i32 %a1.last.730 to i64
  %t747 = sub i64 %t746, %t745
  %t748 = add i64 %t747, 1
  %t749 = icmp sgt i64 %t745, %t746
  %t750 = select i1 %t749, i64 0, i64 %t748
  %t751 = add i64 %t744, %t750
  %t752 = icmp eq i64 %t737, 0
  %t753 = select i1 %t752, i32 %a1.first.722, i32 %a1.first.716  ; result low (null-left → right's low)
  %t754 = icmp eq i64 %t744, 0
  %t755 = select i1 %t754, i32 %a1.first.728, i32 %t753  ; result low (null-left → right's low)
  %t756 = sext i32 %t755 to i64
  %t757 = add i64 %t756, %t751
  %t758 = sub i64 %t757, 1  ; low + total_len - 1
  %t759 = sext i32 %a1.last.730 to i64
  %t760 = select i1 %t754, i64 %t759, i64 %t758  ; result high (null-left → right's high)
  %t761 = icmp ne i64 %t751, 0
  %t763 = sext i32 2147483647 to i64
  %t764 = icmp sgt i64 %t760, %t763
  %t765 = and i1 %t764, %t761  ; upper-bound check (non-null result)
  br i1 %t765, label %L439, label %L440, !prof !0
L439:
  br label %L365  ; catenation result upper bound exceeds index subtype
L440:
  %a.block.bytes.766 = add i64 %t751, 8  ; bounds and elements together
  %a.bounds.767 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.766)
  %a.data.768 = getelementptr i8, ptr %a.bounds.767, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.768, ptr %a.data.719, i64 %t737, i1 false)
  %t769 = getelementptr i8, ptr %a.data.768, i64 %t737
  call void @llvm.memcpy.p0.p0.i64(ptr %t769, ptr %a.data.725, i64 %t743, i1 false)
  %t770 = add i64 %t737, %t743  ; past operand 2
  %t771 = getelementptr i8, ptr %a.data.768, i64 %t770
  call void @llvm.memcpy.p0.p0.i64(ptr %t771, ptr %a.data.731, i64 %t750, i1 false)
  %t772 = trunc i64 %t760 to i32
  %a1.first.addr.773 = getelementptr inbounds i32, ptr %a.bounds.767, i32 0
  store i32 %t755, ptr %a1.first.addr.773
  %a1.last.addr.774 = getelementptr inbounds i32, ptr %a.bounds.767, i32 1
  store i32 %t772, ptr %a1.last.addr.774
  %fat.data.775 = insertvalue {ptr, ptr} undef, ptr %a.data.768, 0
  %fat.776 = insertvalue {ptr, ptr} %fat.data.775, ptr %a.bounds.767, 1
  ret {ptr, ptr} %fat.776
  ; -- END IF
L398:
  br label %L441
L441:
  %t777 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t777)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Close
  ; [sparrow-client.adb:210:4]
; ============================================================
define void @sparrow__client__close_s3951794161(ptr nonnull noalias dereferenceable(221) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L443, label %L442, !prof !1  ; stack extent probe
L442:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L443
L443:
  %this_s12371 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:211:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Active (function)
  %t6 = getelementptr i8, ptr %this_s12371, i64 9  ; field
  %t7 = call i8 @sparrow__tls__is_active_s2251480440(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br i1 %t8, label %L445, label %L446  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L445:
  ; [sparrow-client.adb:212:10]
  ; CALL Free
  ; apply Free (procedure)
  %t10 = getelementptr i8, ptr %this_s12371, i64 9  ; field
  call void @sparrow__tls__free_s2356184169(ptr %t10)
  br label %L444
L446:
  br label %L444
  ; -- END IF
L444:
  ; [sparrow-client.adb:214:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = getelementptr i8, ptr %this_s12371, i64 0  ; field
  %t13 = load i64, ptr %t12  ; .Socket
  %t15 = icmp ne i64 %t13, -1
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L448, label %L449  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L448:
  ; [sparrow-client.adb:215:10]
  ; CALL Close
  ; apply Close (procedure)
  %t19 = getelementptr i8, ptr %this_s12371, i64 0  ; field
  %t20 = load i64, ptr %t19  ; .Socket
  call void @sparrow__io__close_s2769315645(i64 %t20)
  ; [sparrow-client.adb:216:10]
  ; ASSIGN .Socket :=
  %t22 = getelementptr i8, ptr %this_s12371, i64 0  ; field
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %t22  ; assignment
  br label %L447
L449:
  br label %L447
  ; -- END IF
L447:
  ret void
}


; ============================================================
; FUNCTION Time_Left
  ; [sparrow-client.adb:221:4]
; ============================================================
define i64 @sparrow__client__time_left_s3316217197(i64 %p0, {ptr, ptr} %p1) {
entry:
  %deadline_s12373 = alloca i64
  %what_s12374 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %now_s12375 = alloca i64
  %t8 = alloca i64  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L451, label %L450, !prof !1  ; stack extent probe
L450:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L451
L451:
  store i64 %p0, ptr %deadline_s12373
  store {ptr, ptr} %p1, ptr %what_s12374
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:222:7]
  ; VAR Now : i64
  ; [sparrow-client.adb:224:7]
  ; CALL Read_Monotonic
  ; apply Read_Monotonic (procedure)
  %t9 = load i64, ptr %now_s12375
  store i64 %t9, ptr %t8  ; copy-in
  call void @sparrow__io__process__read_monotonic_s2768053516(ptr %t8)
  %t10 = load i64, ptr %t8  ; copy-out
  store i64 %t10, ptr %now_s12375  ; OUT param copy-back
  ; [sparrow-client.adb:225:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i64, ptr %now_s12375
  %t12 = load i64, ptr %deadline_s12373
  %t13 = icmp sge i64 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L453, label %L454  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L453:
  ; [sparrow-client.adb:226:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t16 = load {ptr, ptr}, ptr %what_s12374
  %t17 = getelementptr [18 x i8], ptr @.str24, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd27, 1
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds.26 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data.31 = extractvalue {ptr, ptr} %fat, 0
  %t32 = sext i32 %a1.first to i64
  %t33 = sext i32 %a1.last to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = sext i32 %a1.first.28 to i64
  %t39 = sext i32 %a1.last.30 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i64 %t37, %t43
  %t45 = icmp eq i64 %t37, 0
  %t46 = select i1 %t45, i32 %a1.first.28, i32 %a1.first  ; result low (null-left → right's low)
  %t47 = sext i32 %t46 to i64
  %t48 = add i64 %t47, %t44
  %t49 = sub i64 %t48, 1  ; low + total_len - 1
  %t50 = sext i32 %a1.last.30 to i64
  %t51 = select i1 %t45, i64 %t50, i64 %t49  ; result high (null-left → right's high)
  %t52 = icmp ne i64 %t44, 0
  %t54 = sext i32 2147483647 to i64
  %t55 = icmp sgt i64 %t51, %t54
  %t56 = and i1 %t55, %t52  ; upper-bound check (non-null result)
  br i1 %t56, label %L455, label %L456, !prof !0
L455:
  br label %L457
L457:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t57)  ; catenation result upper bound exceeds index subtype
  unreachable
L456:
  %a.block.bytes = add i64 %t44, 8  ; bounds and elements together
  %a.bounds.59 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.60 = getelementptr i8, ptr %a.bounds.59, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.60, ptr %a.data, i64 %t37, i1 false)
  %t61 = getelementptr i8, ptr %a.data.60, i64 %t37
  call void @llvm.memcpy.p0.p0.i64(ptr %t61, ptr %a.data.31, i64 %t43, i1 false)
  %t62 = trunc i64 %t51 to i32
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  store i32 %t46, ptr %a1.first.addr.63
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  store i32 %t62, ptr %a1.last.addr.64
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %a.data.60, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr %a.bounds.59, 1
  %t67 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.66)
  call void @__ada_pend_message({ptr, ptr} %t67)
  %t68 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t68)  ; raise statement
  unreachable
L454:
  br label %L452
  ; -- END IF
L452:
  ; [sparrow-client.adb:228:7]
  ; RETURN from Time_Left
  %t70 = load i64, ptr %deadline_s12373
  %t71 = load i64, ptr %now_s12375
  %t73 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t70, i64 %t71)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L458, label %L459, !prof !0
L458:
  br label %L457  ; arithmetic overflow
L459:
  %t76 = add i32 0, 3600000
  %t77 = sext i32 %t76 to i64
  %t78 = icmp slt i64 %t74, %t77
  %t69 = select i1 %t78, i64 %t74, i64 %t77  ; 'MIN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t69
}


; ============================================================
; PROCEDURE Open
  ; [sparrow-client.adb:231:4]
; ============================================================
define void @sparrow__client__open_s2293735758(ptr nonnull noalias dereferenceable(221) %p0, ptr nonnull readonly dereferenceable(101) %p1, ptr nonnull readonly dereferenceable(213) %p2, ptr nonnull readonly nocapture dereferenceable(29) %p3, i64 %p4) {
entry:
  %deadline_s12381 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %host_s12382 = alloca {ptr, ptr}
  %addresses_s12383 = alloca [8 x [17 x i8]], align 4
  %t12 = alloca i64  ; element index
  %t21 = alloca [16 x i8]  ; array aggregate
  %found_s12384 = alloca i32
  %failure_s12385 = alloca [5 x i8], align 8  ; record type
  %ready_s12386 = alloca i8, align 4
  %limit_s12387 = alloca i64
  %result_s12388 = alloca i8
  %t44 = alloca i8  ; copy-in/copy-out temp
  %t64 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t66 = alloca i32  ; copy-in/copy-out temp
  %address__component_s12389 = alloca ptr  ; the component this iteration names
  %t131 = alloca i64  ; which component the iteration is at
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t177 = alloca i64  ; copy-in/copy-out temp
  %t357 = alloca i8  ; copy-in/copy-out temp
  %t378 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L461, label %L460, !prof !1  ; stack extent probe
L460:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L461
L461:
  %this_s12377 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %where_s12378 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %trust_s12379 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %using_s12380 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i64 %p4, ptr %deadline_s12381
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:238:7]
  ; CONST Host : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = getelementptr i8, ptr %where_s12378, i64 1  ; field
  %t9 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t8)
  store {ptr, ptr} %t9, ptr %host_s12382  ; the object IS the result
  ; [sparrow-client.adb:239:7]
  ; VAR Addresses : ptr
  %t10 = getelementptr i8, ptr %addresses_s12383, i64 0
  call void @llvm.memset.p0.i64(ptr %t10, i8 0, i64 136, i1 false)  ; defaults
  %t14 = icmp uge i64 0, 8
  br i1 %t14, label %L465, label %L462, !prof !5  ; -> loop.exit / loop.init
L462:
  store i64 0, ptr %t12
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L463
L463:
  %t16 = load i64, ptr %t12
  %t17 = mul i64 %t16, 17
  %t18 = getelementptr i8, ptr %t10, i64 %t17
  %t20 = getelementptr i8, ptr %t18, i64 0  ; Family default
  store i8 0, ptr %t20
  call void @llvm.memset.p0.i64(ptr %t21, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t24 = icmp ne i32 1, 1
  br i1 %t24, label %L466, label %L467, !prof !0
L466:
  br label %L468
L468:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; record component array default does not slide
  unreachable
L467:
  %t26 = getelementptr i8, ptr %t18, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t26, ptr %t21, i64 16, i1 false)  ; Raw default memcpy
  br label %L464
L464:
  %t29 = add nuw i64 %t16, 1
  store i64 %t29, ptr %t12
  %t30 = icmp ult i64 %t29, 8
  br i1 %t30, label %L463, label %L465
L465:
  ; [sparrow-client.adb:240:7]
  ; VAR Found : i32
  ; [sparrow-client.adb:241:7]
  ; VAR Failure : ptr
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12385, ptr @sparrow__io__no_error, i64 5, i1 false)
  ; [sparrow-client.adb:242:7]
  ; VAR Ready : i8
  ; [sparrow-client.adb:243:7]
  ; CONST Limit : i64
  ; apply Milliseconds (type conversion)
  %t36 = getelementptr i8, ptr %using_s12380, i64 4  ; field
  %t37 = load i32, ptr %t36  ; .Connect_Timeout
  ; bound check omitted: the operands confine the value to Milliseconds
  %t38 = sext i32 %t37 to i64
  ; apply Time_Left (function)
  %t39 = load i64, ptr %deadline_s12381
  %t40 = load {ptr, ptr}, ptr %host_s12382
  %t41 = call i64 @sparrow__client__time_left_s3316217197(i64 %t39, {ptr, ptr} %t40)
  %t42 = icmp slt i64 %t38, %t41
  %t34 = select i1 %t42, i64 %t38, i64 %t41  ; 'MIN
  store i64 %t34, ptr %limit_s12387
  ; [sparrow-client.adb:245:7]
  ; VAR Result : i8
  ; [sparrow-client.adb:247:7]
  ; CALL Prepare_Networking
  ; apply Prepare_Networking (procedure)
  %t45 = load i8, ptr %ready_s12386
  store i8 %t45, ptr %t44  ; copy-in
  call void @sparrow__io__process__prepare_networking_s4196202084(ptr %t44)
  %t46 = load i8, ptr %t44  ; copy-out
  %t49 = sext i8 %t46 to i32
  %t50 = icmp sge i32 %t49, 0
  %t51 = icmp sle i32 %t49, 1
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L470, label %L469, !prof !1
L469:
  br label %L468  ; bound check
L470:
  store i8 %t46, ptr %ready_s12386  ; OUT param copy-back
  ; [sparrow-client.adb:248:7]
  ; IF statement
  ; -- evaluate condition
  %t53 = load i8, ptr %ready_s12386
  %t55 = icmp ne i8 %t53, 0
  %t56 = xor i1 %t55, 1
  %t54 = zext i1 %t56 to i8
  %t57 = icmp ne i8 %t54, 0
  br i1 %t57, label %L472, label %L473  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L472:
  ; [sparrow-client.adb:249:10]
  ; RAISE sparrow__client__request_error
  %t58 = getelementptr [38 x i8], ptr @.str25, i64 0, i64 0
  store ptr %t58, ptr @__pending_detail  ; the next raise's message
  %t59 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t59)  ; raise statement
  unreachable
L473:
  br label %L471
  ; -- END IF
L471:
  ; [sparrow-client.adb:251:7]
  ; CALL Resolve_All
  ; apply Resolve_All (procedure)
  %t60 = load {ptr, ptr}, ptr %host_s12382
  %fat.data = insertvalue {ptr, ptr} undef, ptr %addresses_s12383, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd28, 1
  store {ptr, ptr} %fat, ptr %t64
  %t67 = load i32, ptr %found_s12384
  store i32 %t67, ptr %t66  ; copy-in
  call void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr} %t60, ptr %t64, ptr %t66)
  %t68 = load i32, ptr %t66  ; copy-out
  %t71 = icmp sge i32 %t68, 0
  %t72 = icmp sle i32 %t68, 2147483647
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L475, label %L474, !prof !1
L474:
  br label %L468  ; bound check
L475:
  store i32 %t68, ptr %found_s12384  ; OUT param copy-back
  ; [sparrow-client.adb:252:7]
  ; IF statement
  ; -- evaluate condition
  %t74 = load i32, ptr %found_s12384
  %t75 = add i32 0, 0
  %t76 = icmp eq i32 %t74, %t75
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br i1 %t78, label %L477, label %L478  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L477:
  ; [sparrow-client.adb:253:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t79 = load {ptr, ptr}, ptr %host_s12382
  %t80 = getelementptr [32 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t80, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr @.bnd29, 1
  %a.bounds = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.89 = extractvalue {ptr, ptr} %fat.82, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %a.data.94 = extractvalue {ptr, ptr} %fat.82, 0
  %t95 = sext i32 %a1.first to i64
  %t96 = sext i32 %a1.last to i64
  %t97 = sub i64 %t96, %t95
  %t98 = add i64 %t97, 1
  %t99 = icmp sgt i64 %t95, %t96
  %t100 = select i1 %t99, i64 0, i64 %t98
  %t101 = sext i32 %a1.first.91 to i64
  %t102 = sext i32 %a1.last.93 to i64
  %t103 = sub i64 %t102, %t101
  %t104 = add i64 %t103, 1
  %t105 = icmp sgt i64 %t101, %t102
  %t106 = select i1 %t105, i64 0, i64 %t104
  %t107 = add i64 %t100, %t106
  %t108 = icmp eq i64 %t100, 0
  %t109 = select i1 %t108, i32 %a1.first.91, i32 %a1.first  ; result low (null-left → right's low)
  %t110 = sext i32 %t109 to i64
  %t111 = add i64 %t110, %t107
  %t112 = sub i64 %t111, 1  ; low + total_len - 1
  %t113 = sext i32 %a1.last.93 to i64
  %t114 = select i1 %t108, i64 %t113, i64 %t112  ; result high (null-left → right's high)
  %t115 = icmp ne i64 %t107, 0
  %t117 = sext i32 2147483647 to i64
  %t118 = icmp sgt i64 %t114, %t117
  %t119 = and i1 %t118, %t115  ; upper-bound check (non-null result)
  br i1 %t119, label %L479, label %L480, !prof !0
L479:
  br label %L468  ; catenation result upper bound exceeds index subtype
L480:
  %a.block.bytes = add i64 %t107, 8  ; bounds and elements together
  %a.bounds.121 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.122 = getelementptr i8, ptr %a.bounds.121, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.122, ptr %a.data, i64 %t100, i1 false)
  %t123 = getelementptr i8, ptr %a.data.122, i64 %t100
  call void @llvm.memcpy.p0.p0.i64(ptr %t123, ptr %a.data.94, i64 %t106, i1 false)
  %t124 = trunc i64 %t114 to i32
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.121, i32 0
  store i32 %t109, ptr %a1.first.addr.125
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.121, i32 1
  store i32 %t124, ptr %a1.last.addr.126
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %a.data.122, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr %a.bounds.121, 1
  %t129 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.128)
  call void @__ada_pend_message({ptr, ptr} %t129)
  %t130 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t130)  ; raise statement
  unreachable
L478:
  br label %L476
  ; -- END IF
L476:
  ; [sparrow-client.adb:255:7]
  ; FOR Address OF  ... LOOP
  ; -- where the component Address names lives
  ; -- the array, evaluated once
  ; apply Addresses (symbol)
  %t133 = add i32 0, 1
  %t134 = load i32, ptr %found_s12384
  %t137 = icmp slt i32 %t133, 1
  %t138 = icmp sgt i32 %t133, 8
  %t139 = or i1 %t137, %t138
  %t140 = icmp slt i32 %t134, 1
  %t141 = or i1 %t139, %t140
  %t142 = icmp sgt i32 %t134, 8
  %t143 = or i1 %t141, %t142
  %t144 = icmp sle i32 %t133, %t134
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L481, label %L482, !prof !0
L481:
  br label %L468  ; slice bound outside array
L482:
  %t146 = sub i32 %t133, 1
  %slice.data = getelementptr inbounds [17 x i8], ptr %addresses_s12383, i32 %t146  ; &A (slice'FIRST)
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t133, ptr %a1.first.addr.149
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t134, ptr %a1.last.addr.150
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr %a.bounds.slot, 1
  %a.data.153 = extractvalue {ptr, ptr} %fat.152, 0
  %a.bounds.154 = extractvalue {ptr, ptr} %fat.152, 1
  %a1.first.addr.155 = getelementptr inbounds i32, ptr %a.bounds.154, i32 0
  %a1.first.156 = load i32, ptr %a1.first.addr.155
  %a1.last.addr.157 = getelementptr inbounds i32, ptr %a.bounds.154, i32 1
  %a1.last.158 = load i32, ptr %a1.last.addr.157
  %t159 = sext i32 %a1.first.156 to i64
  %t160 = sext i32 %a1.last.158 to i64
  %t161 = sub i64 %t160, %t159
  %t162 = add i64 %t161, 1
  %t163 = icmp sgt i64 %t159, %t160
  %t164 = select i1 %t163, i64 0, i64 %t162
  %Address.last = sub i64 %t164, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Address.none = icmp sle i64 %t164, 0
  br i1 %Address.none, label %L486, label %L483, !prof !5  ; -> loop.exit / loop.init
L483:
  store i64 0, ptr %t131
  %iteration.mark.168 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L484
L484:
  %t169 = load i64, ptr %t131
  %a.elt.addr = getelementptr inbounds [17 x i8], ptr %a.data.153, i64 %t169  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %address__component_s12389  ; the component this iteration names
  ; [sparrow-client.adb:256:10]
  ; CALL Connect
  ; apply Connect (procedure)
  %t171 = load ptr, ptr %address__component_s12389  ; renamed address
  ; apply Port_Number (type conversion)
  %t173 = getelementptr i8, ptr %where_s12378, i64 25  ; field
  %t174 = load i32, ptr %t173  ; .Port
  ; bound check omitted: the operands confine the value to Port_Number
  %t176 = getelementptr i8, ptr %this_s12377, i64 0  ; field
  %t178 = load i64, ptr %t176
  store i64 %t178, ptr %t177  ; copy-in
  %t180 = load i64, ptr %limit_s12387
  call void @sparrow__io__sockets__connect_s2480532474(ptr %t171, i32 %t174, ptr %t177, ptr %failure_s12385, i64 %t180)
  %t181 = load i64, ptr %t177  ; copy-out
  %t184 = sext i32 -1 to i64
  %t185 = icmp sge i64 %t181, %t184
  %t186 = icmp sle i64 %t181, 9223372036854775807
  %t187 = and i1 %t185, %t186
  br i1 %t187, label %L488, label %L487, !prof !1
L487:
  br label %L468  ; bound check
L488:
  store i64 %t181, ptr %t176  ; OUT param copy-back
  ; [sparrow-client.adb:257:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t189 = getelementptr i8, ptr %this_s12377, i64 0  ; field
  %t190 = load i64, ptr %t189  ; .Socket
  %t192 = icmp ne i64 %t190, -1
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L486, label %L489
L489:
  br label %L485
L485:
  %t195 = icmp eq i64 %t169, %Address.last
  br i1 %t195, label %L486, label %L490  ; -> loop.exit / loop.inc
L490:
  %t196 = add nsw i64 %t169, 1
  store i64 %t196, ptr %t131
  br label %L484
L486:
  ; [sparrow-client.adb:259:7]
  ; IF statement
  ; -- evaluate condition
  %t198 = getelementptr i8, ptr %this_s12377, i64 0  ; field
  %t199 = load i64, ptr %t198  ; .Socket
  %t201 = icmp eq i64 %t199, -1
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L492, label %L493  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L492:
  ; [sparrow-client.adb:260:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; apply To_Str (function)
  %t205 = getelementptr i8, ptr %where_s12378, i64 53  ; field
  %t206 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t205)
  %t207 = getelementptr [2 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr @.bnd30, 1
  ; apply Message (function)
  %t211 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12385)
  %a.bounds.212 = extractvalue {ptr, ptr} %t206, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %a.data.217 = extractvalue {ptr, ptr} %t206, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %fat.209, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %a.data.223 = extractvalue {ptr, ptr} %fat.209, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %t211, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %a.data.229 = extractvalue {ptr, ptr} %t211, 0
  %t230 = sext i32 %a1.first.214 to i64
  %t231 = sext i32 %a1.last.216 to i64
  %t232 = sub i64 %t231, %t230
  %t233 = add i64 %t232, 1
  %t234 = icmp sgt i64 %t230, %t231
  %t235 = select i1 %t234, i64 0, i64 %t233
  %t236 = sext i32 %a1.first.220 to i64
  %t237 = sext i32 %a1.last.222 to i64
  %t238 = sub i64 %t237, %t236
  %t239 = add i64 %t238, 1
  %t240 = icmp sgt i64 %t236, %t237
  %t241 = select i1 %t240, i64 0, i64 %t239
  %t242 = add i64 %t235, %t241
  %t243 = sext i32 %a1.first.226 to i64
  %t244 = sext i32 %a1.last.228 to i64
  %t245 = sub i64 %t244, %t243
  %t246 = add i64 %t245, 1
  %t247 = icmp sgt i64 %t243, %t244
  %t248 = select i1 %t247, i64 0, i64 %t246
  %t249 = add i64 %t242, %t248
  %t250 = icmp eq i64 %t235, 0
  %t251 = select i1 %t250, i32 %a1.first.220, i32 %a1.first.214  ; result low (null-left → right's low)
  %t252 = icmp eq i64 %t242, 0
  %t253 = select i1 %t252, i32 %a1.first.226, i32 %t251  ; result low (null-left → right's low)
  %t254 = sext i32 %t253 to i64
  %t255 = add i64 %t254, %t249
  %t256 = sub i64 %t255, 1  ; low + total_len - 1
  %t257 = sext i32 %a1.last.228 to i64
  %t258 = select i1 %t252, i64 %t257, i64 %t256  ; result high (null-left → right's high)
  %t259 = icmp ne i64 %t249, 0
  %t261 = sext i32 2147483647 to i64
  %t262 = icmp sgt i64 %t258, %t261
  %t263 = and i1 %t262, %t259  ; upper-bound check (non-null result)
  br i1 %t263, label %L494, label %L495, !prof !0
L494:
  br label %L468  ; catenation result upper bound exceeds index subtype
L495:
  %a.block.bytes.264 = add i64 %t249, 8  ; bounds and elements together
  %a.bounds.265 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.264)
  %a.data.266 = getelementptr i8, ptr %a.bounds.265, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.266, ptr %a.data.217, i64 %t235, i1 false)
  %t267 = getelementptr i8, ptr %a.data.266, i64 %t235
  call void @llvm.memcpy.p0.p0.i64(ptr %t267, ptr %a.data.223, i64 %t241, i1 false)
  %t268 = add i64 %t235, %t241  ; past operand 2
  %t269 = getelementptr i8, ptr %a.data.266, i64 %t268
  call void @llvm.memcpy.p0.p0.i64(ptr %t269, ptr %a.data.229, i64 %t248, i1 false)
  %t270 = trunc i64 %t258 to i32
  %a1.first.addr.271 = getelementptr inbounds i32, ptr %a.bounds.265, i32 0
  store i32 %t253, ptr %a1.first.addr.271
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.265, i32 1
  store i32 %t270, ptr %a1.last.addr.272
  %fat.data.273 = insertvalue {ptr, ptr} undef, ptr %a.data.266, 0
  %fat.274 = insertvalue {ptr, ptr} %fat.data.273, ptr %a.bounds.265, 1
  %t275 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.274)
  call void @__ada_pend_message({ptr, ptr} %t275)
  %t276 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t276)  ; raise statement
  unreachable
L493:
  br label %L491
  ; -- END IF
L491:
  ; [sparrow-client.adb:263:7]
  ; ASSIGN .Secure :=
  %t278 = getelementptr i8, ptr %this_s12377, i64 8  ; field
  %t280 = getelementptr i8, ptr %where_s12378, i64 0  ; field
  %t281 = load i8, ptr %t280  ; .Secure
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t281, ptr %t278  ; assignment
  ; [sparrow-client.adb:264:7]
  ; IF statement
  ; -- evaluate condition
  %t283 = getelementptr i8, ptr %where_s12378, i64 0  ; field
  %t284 = load i8, ptr %t283  ; .Secure
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L497, label %L498  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L497:
  ; [sparrow-client.adb:265:10]
  ; CALL Start_Client
  ; apply Start_Client (procedure)
  %t287 = getelementptr i8, ptr %this_s12377, i64 9  ; field
  ; apply Socket_Handle (type conversion)
  %t290 = getelementptr i8, ptr %this_s12377, i64 0  ; field
  %t291 = load i64, ptr %t290  ; .Socket
  ; bound check omitted: the operands confine the value to Socket_Handle
  %t292 = load {ptr, ptr}, ptr %host_s12382
  call void @sparrow__tls__start_client_s3993820098(ptr %t287, ptr %trust_s12379, i64 %t291, {ptr, ptr} %t292)
  ; [sparrow-client.adb:266:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Active (function)
  %t294 = getelementptr i8, ptr %this_s12377, i64 9  ; field
  %t295 = call i8 @sparrow__tls__is_active_s2251480440(ptr %t294)
  %t297 = icmp ne i8 %t295, 0
  %t298 = xor i1 %t297, 1
  %t296 = zext i1 %t298 to i8
  %t299 = icmp ne i8 %t296, 0
  br i1 %t299, label %L500, label %L501  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L500:
  ; [sparrow-client.adb:267:13]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; apply To_Str (function)
  %t301 = getelementptr i8, ptr %where_s12378, i64 53  ; field
  %t302 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t301)
  %t303 = getelementptr [19 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.304 = insertvalue {ptr, ptr} undef, ptr %t303, 0
  %fat.305 = insertvalue {ptr, ptr} %fat.data.304, ptr @.bnd31, 1
  %a.bounds.306 = extractvalue {ptr, ptr} %t302, 1
  %a1.first.addr.307 = getelementptr inbounds i32, ptr %a.bounds.306, i32 0
  %a1.first.308 = load i32, ptr %a1.first.addr.307
  %a1.last.addr.309 = getelementptr inbounds i32, ptr %a.bounds.306, i32 1
  %a1.last.310 = load i32, ptr %a1.last.addr.309
  %a.data.311 = extractvalue {ptr, ptr} %t302, 0
  %a.bounds.312 = extractvalue {ptr, ptr} %fat.305, 1
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.312, i32 0
  %a1.first.314 = load i32, ptr %a1.first.addr.313
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.312, i32 1
  %a1.last.316 = load i32, ptr %a1.last.addr.315
  %a.data.317 = extractvalue {ptr, ptr} %fat.305, 0
  %t318 = sext i32 %a1.first.308 to i64
  %t319 = sext i32 %a1.last.310 to i64
  %t320 = sub i64 %t319, %t318
  %t321 = add i64 %t320, 1
  %t322 = icmp sgt i64 %t318, %t319
  %t323 = select i1 %t322, i64 0, i64 %t321
  %t324 = sext i32 %a1.first.314 to i64
  %t325 = sext i32 %a1.last.316 to i64
  %t326 = sub i64 %t325, %t324
  %t327 = add i64 %t326, 1
  %t328 = icmp sgt i64 %t324, %t325
  %t329 = select i1 %t328, i64 0, i64 %t327
  %t330 = add i64 %t323, %t329
  %t331 = icmp eq i64 %t323, 0
  %t332 = select i1 %t331, i32 %a1.first.314, i32 %a1.first.308  ; result low (null-left → right's low)
  %t333 = sext i32 %t332 to i64
  %t334 = add i64 %t333, %t330
  %t335 = sub i64 %t334, 1  ; low + total_len - 1
  %t336 = sext i32 %a1.last.316 to i64
  %t337 = select i1 %t331, i64 %t336, i64 %t335  ; result high (null-left → right's high)
  %t338 = icmp ne i64 %t330, 0
  %t340 = sext i32 2147483647 to i64
  %t341 = icmp sgt i64 %t337, %t340
  %t342 = and i1 %t341, %t338  ; upper-bound check (non-null result)
  br i1 %t342, label %L502, label %L503, !prof !0
L502:
  br label %L468  ; catenation result upper bound exceeds index subtype
L503:
  %a.block.bytes.343 = add i64 %t330, 8  ; bounds and elements together
  %a.bounds.344 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.343)
  %a.data.345 = getelementptr i8, ptr %a.bounds.344, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.345, ptr %a.data.311, i64 %t323, i1 false)
  %t346 = getelementptr i8, ptr %a.data.345, i64 %t323
  call void @llvm.memcpy.p0.p0.i64(ptr %t346, ptr %a.data.317, i64 %t329, i1 false)
  %t347 = trunc i64 %t337 to i32
  %a1.first.addr.348 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  store i32 %t332, ptr %a1.first.addr.348
  %a1.last.addr.349 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  store i32 %t347, ptr %a1.last.addr.349
  %fat.data.350 = insertvalue {ptr, ptr} undef, ptr %a.data.345, 0
  %fat.351 = insertvalue {ptr, ptr} %fat.data.350, ptr %a.bounds.344, 1
  %t352 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.351)
  call void @__ada_pend_message({ptr, ptr} %t352)
  %t353 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t353)  ; raise statement
  unreachable
L501:
  br label %L499
  ; -- END IF
L499:
  ; [sparrow-client.adb:269:10]
  ; CALL Handshake
  ; apply Handshake (procedure)
  %t355 = getelementptr i8, ptr %this_s12377, i64 9  ; field
  %t358 = load i8, ptr %result_s12388
  store i8 %t358, ptr %t357  ; copy-in
  call void @sparrow__tls__handshake_s2909406275(ptr %t355, ptr %t357)
  %t359 = load i8, ptr %t357  ; copy-out
  %t362 = sext i8 %t359 to i32
  %t363 = icmp sge i32 %t362, 0
  %t364 = icmp sle i32 %t362, 4
  %t365 = and i1 %t363, %t364
  br i1 %t365, label %L505, label %L504, !prof !1
L504:
  br label %L468  ; bound check
L505:
  store i8 %t359, ptr %result_s12388  ; OUT param copy-back
  ; [sparrow-client.adb:270:10]
  ; IF statement
  ; -- evaluate condition
  %t366 = load i8, ptr %result_s12388
  %t368 = icmp ne i8 %t366, 0
  %t369 = zext i1 %t368 to i8
  %t370 = icmp ne i8 %t369, 0
  br i1 %t370, label %L507, label %L508  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L507:
  ; [sparrow-client.adb:271:13]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; apply To_Str (function)
  %t372 = getelementptr i8, ptr %where_s12378, i64 53  ; field
  %t373 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t372)
  %t374 = getelementptr [2 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %t374, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr @.bnd32, 1
  ; [sparrow-client.adb:272:18]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t377 = load i8, ptr %result_s12388
  store i1 true, ptr %t378
  %t380 = icmp eq i8 %t377, 1
  %t381 = xor i1 %t380, 1
  %t382 = load i1, ptr %t378
  %t383 = and i1 %t382, %t381
  store i1 %t383, ptr %t378
  %t384 = load i1, ptr %t378
  br i1 %t384, label %L511, label %L510  ; try the next choice while none has matched
L511:
  %t386 = icmp eq i8 %t377, 2
  %t387 = xor i1 %t386, 1
  %t388 = load i1, ptr %t378
  %t389 = and i1 %t388, %t387
  store i1 %t389, ptr %t378
  br label %L510
L510:
  %t390 = load i1, ptr %t378
  %t391 = xor i1 %t390, 1
  %t392 = zext i1 %t391 to i8
  %t393 = icmp ne i8 %t392, 0
  br i1 %t393, label %L512, label %L513  ; IF expression condition
L512:
  %t394 = getelementptr [27 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.395 = insertvalue {ptr, ptr} undef, ptr %t394, 0
  %fat.396 = insertvalue {ptr, ptr} %fat.data.395, ptr @.bnd33, 1
  br label %L514
L514:
  br label %L509
L513:
  %t397 = getelementptr [5 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.398 = insertvalue {ptr, ptr} undef, ptr %t397, 0
  %fat.399 = insertvalue {ptr, ptr} %fat.data.398, ptr @.bnd34, 1
  ; apply Last_Failure (function)
  %t401 = getelementptr i8, ptr %this_s12377, i64 9  ; field
  %t402 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t401)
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
  br i1 %t439, label %L515, label %L516, !prof !0
L515:
  br label %L468  ; catenation result upper bound exceeds index subtype
L516:
  %a.block.bytes.440 = add i64 %t427, 8  ; bounds and elements together
  %a.bounds.441 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.440)
  %a.data.442 = getelementptr i8, ptr %a.bounds.441, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.442, ptr %a.data.408, i64 %t420, i1 false)
  %t443 = getelementptr i8, ptr %a.data.442, i64 %t420
  call void @llvm.memcpy.p0.p0.i64(ptr %t443, ptr %a.data.414, i64 %t426, i1 false)
  %t444 = trunc i64 %t434 to i32
  %a1.first.addr.445 = getelementptr inbounds i32, ptr %a.bounds.441, i32 0
  store i32 %t429, ptr %a1.first.addr.445
  %a1.last.addr.446 = getelementptr inbounds i32, ptr %a.bounds.441, i32 1
  store i32 %t444, ptr %a1.last.addr.446
  %fat.data.447 = insertvalue {ptr, ptr} undef, ptr %a.data.442, 0
  %fat.448 = insertvalue {ptr, ptr} %fat.data.447, ptr %a.bounds.441, 1
  br label %L517
L517:
  br label %L509
L509:
  %t449 = phi {ptr, ptr} [ %fat.396, %L514 ], [ %fat.448, %L517 ]
  %a.bounds.450 = extractvalue {ptr, ptr} %t373, 1
  %a1.first.addr.451 = getelementptr inbounds i32, ptr %a.bounds.450, i32 0
  %a1.first.452 = load i32, ptr %a1.first.addr.451
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.450, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %a.data.455 = extractvalue {ptr, ptr} %t373, 0
  %a.bounds.456 = extractvalue {ptr, ptr} %fat.376, 1
  %a1.first.addr.457 = getelementptr inbounds i32, ptr %a.bounds.456, i32 0
  %a1.first.458 = load i32, ptr %a1.first.addr.457
  %a1.last.addr.459 = getelementptr inbounds i32, ptr %a.bounds.456, i32 1
  %a1.last.460 = load i32, ptr %a1.last.addr.459
  %a.data.461 = extractvalue {ptr, ptr} %fat.376, 0
  %a.bounds.462 = extractvalue {ptr, ptr} %t449, 1
  %a1.first.addr.463 = getelementptr inbounds i32, ptr %a.bounds.462, i32 0
  %a1.first.464 = load i32, ptr %a1.first.addr.463
  %a1.last.addr.465 = getelementptr inbounds i32, ptr %a.bounds.462, i32 1
  %a1.last.466 = load i32, ptr %a1.last.addr.465
  %a.data.467 = extractvalue {ptr, ptr} %t449, 0
  %t468 = sext i32 %a1.first.452 to i64
  %t469 = sext i32 %a1.last.454 to i64
  %t470 = sub i64 %t469, %t468
  %t471 = add i64 %t470, 1
  %t472 = icmp sgt i64 %t468, %t469
  %t473 = select i1 %t472, i64 0, i64 %t471
  %t474 = sext i32 %a1.first.458 to i64
  %t475 = sext i32 %a1.last.460 to i64
  %t476 = sub i64 %t475, %t474
  %t477 = add i64 %t476, 1
  %t478 = icmp sgt i64 %t474, %t475
  %t479 = select i1 %t478, i64 0, i64 %t477
  %t480 = add i64 %t473, %t479
  %t481 = sext i32 %a1.first.464 to i64
  %t482 = sext i32 %a1.last.466 to i64
  %t483 = sub i64 %t482, %t481
  %t484 = add i64 %t483, 1
  %t485 = icmp sgt i64 %t481, %t482
  %t486 = select i1 %t485, i64 0, i64 %t484
  %t487 = add i64 %t480, %t486
  %t488 = icmp eq i64 %t473, 0
  %t489 = select i1 %t488, i32 %a1.first.458, i32 %a1.first.452  ; result low (null-left → right's low)
  %t490 = icmp eq i64 %t480, 0
  %t491 = select i1 %t490, i32 %a1.first.464, i32 %t489  ; result low (null-left → right's low)
  %t492 = sext i32 %t491 to i64
  %t493 = add i64 %t492, %t487
  %t494 = sub i64 %t493, 1  ; low + total_len - 1
  %t495 = sext i32 %a1.last.466 to i64
  %t496 = select i1 %t490, i64 %t495, i64 %t494  ; result high (null-left → right's high)
  %t497 = icmp ne i64 %t487, 0
  %t499 = sext i32 2147483647 to i64
  %t500 = icmp sgt i64 %t496, %t499
  %t501 = and i1 %t500, %t497  ; upper-bound check (non-null result)
  br i1 %t501, label %L518, label %L519, !prof !0
L518:
  br label %L468  ; catenation result upper bound exceeds index subtype
L519:
  %a.block.bytes.502 = add i64 %t487, 8  ; bounds and elements together
  %a.bounds.503 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.502)
  %a.data.504 = getelementptr i8, ptr %a.bounds.503, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.504, ptr %a.data.455, i64 %t473, i1 false)
  %t505 = getelementptr i8, ptr %a.data.504, i64 %t473
  call void @llvm.memcpy.p0.p0.i64(ptr %t505, ptr %a.data.461, i64 %t479, i1 false)
  %t506 = add i64 %t473, %t479  ; past operand 2
  %t507 = getelementptr i8, ptr %a.data.504, i64 %t506
  call void @llvm.memcpy.p0.p0.i64(ptr %t507, ptr %a.data.467, i64 %t486, i1 false)
  %t508 = trunc i64 %t496 to i32
  %a1.first.addr.509 = getelementptr inbounds i32, ptr %a.bounds.503, i32 0
  store i32 %t491, ptr %a1.first.addr.509
  %a1.last.addr.510 = getelementptr inbounds i32, ptr %a.bounds.503, i32 1
  store i32 %t508, ptr %a1.last.addr.510
  %fat.data.511 = insertvalue {ptr, ptr} undef, ptr %a.data.504, 0
  %fat.512 = insertvalue {ptr, ptr} %fat.data.511, ptr %a.bounds.503, 1
  %t513 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.512)
  call void @__ada_pend_message({ptr, ptr} %t513)
  %t514 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t514)  ; raise statement
  unreachable
L508:
  br label %L506
  ; -- END IF
L506:
  br label %L496
L498:
  br label %L496
  ; -- END IF
L496:
  ; [sparrow-client.adb:276:7]
  ; CALL Set_Timeout
  ; apply Set_Timeout (procedure)
  %t516 = getelementptr i8, ptr %this_s12377, i64 0  ; field
  %t517 = load i64, ptr %t516  ; .Socket
  ; apply Time_Left (function)
  %t518 = load i64, ptr %deadline_s12381
  %t519 = load {ptr, ptr}, ptr %host_s12382
  %t520 = call i64 @sparrow__client__time_left_s3316217197(i64 %t518, {ptr, ptr} %t519)
  call void @sparrow__io__sockets__set_timeout_s3704239990(i64 %t517, i64 %t520)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Write
  ; [sparrow-client.adb:279:4]
; ============================================================
define void @sparrow__client__write_s2216806578(ptr nonnull noalias dereferenceable(221) %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %data_s12393 = alloca {ptr, ptr}
  %deadline_s12394 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %sent_s12395 = alloca i32
  %ss.mark.9 = alloca { ptr, i64, i64 }
  %ss.mark.29 = alloca { ptr, i64, i64 }
  %ss.mark.31 = alloca { ptr, i64, i64 }
  %rest__renamed_addr_s12396 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t72 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.77 = alloca { ptr, i64, i64 }
  %count_s12398 = alloca i32
  %result_s12399 = alloca i8
  %t84 = alloca i32  ; copy-in/copy-out temp
  %t87 = alloca i8  ; copy-in/copy-out temp
  %t108 = alloca i1  ; membership choices
  %ss.mark.195 = alloca { ptr, i64, i64 }
  %count_s12400 = alloca i32
  %failure_s12401 = alloca [5 x i8], align 8  ; record type
  %t209 = alloca i32  ; copy-in/copy-out temp
  %t231 = alloca i1  ; membership choices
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
  %this_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %data_s12393
  store i64 %p2, ptr %deadline_s12394
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:280:7]
  ; VAR Sent : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %sent_s12395
  ; [sparrow-client.adb:282:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L522
  ; -- loop header (L522)
L522:
  %ss.mark.entry.10 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.10, ptr %ss.mark.9
  ; -- WHILE condition
  %t11 = load i32, ptr %sent_s12395, !range !8
  %t13 = load {ptr, ptr}, ptr %data_s12393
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
  %t26 = sext i32 %t11 to i64
  %t25 = icmp slt i64 %t26, %t24
  %t27 = zext i1 %t25 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L523, label %L524  ; WHILE cond -> body/exit
  ; -- loop body (L523)
L523:
  %ss.mark.entry.30 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.30, ptr %ss.mark.29
  ; [sparrow-client.adb:283:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.32 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.32, ptr %ss.mark.31
  ; apply Data (symbol)
  %t33 = load {ptr, ptr}, ptr %data_s12393
  %a.data = extractvalue {ptr, ptr} %t33, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %t41 = load {ptr, ptr}, ptr %data_s12393
  %a.bounds.42 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %t45 = load i32, ptr %sent_s12395, !range !8
  %t47 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.44, i32 %t45)
  %t48 = extractvalue {i32, i1} %t47, 0
  %t49 = extractvalue {i32, i1} %t47, 1
  br i1 %t49, label %L525, label %L526, !prof !0
L525:
  br label %L527
L527:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; arithmetic overflow
  unreachable
L526:
  %t52 = load {ptr, ptr}, ptr %data_s12393
  %a.bounds.53 = extractvalue {ptr, ptr} %t52, 1
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.55 = load i32, ptr %a1.last.addr.54
  %t56 = icmp slt i32 %t48, %a1.first.37
  %t57 = icmp sgt i32 %t48, %a1.last.39
  %t58 = or i1 %t56, %t57
  %t59 = icmp slt i32 %a1.last.55, %a1.first.37
  %t60 = or i1 %t58, %t59
  %t61 = icmp sgt i32 %a1.last.55, %a1.last.39
  %t62 = or i1 %t60, %t61
  %t63 = icmp sle i32 %t48, %a1.last.55
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L528, label %L529, !prof !0
L528:
  br label %L527  ; slice bound outside array
L529:
  %t65 = sub i32 %t48, %a1.first.37
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t65  ; &A (slice'FIRST)
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t48, ptr %a1.first.addr.68
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.55, ptr %a1.last.addr.69
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %t72
  store ptr %t72, ptr %rest__renamed_addr_s12396
  ; [sparrow-client.adb:286:13]
  ; IF statement
  ; -- evaluate condition
  %t74 = getelementptr i8, ptr %this_s12392, i64 8  ; field
  %t75 = load i8, ptr %t74  ; .Secure
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L531, label %L532  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L531:
  ; [sparrow-client.adb:287:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.78 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.78, ptr %ss.mark.77
  ; [sparrow-client.adb:288:19]
  ; VAR Count : i32
  ; [sparrow-client.adb:289:19]
  ; VAR Result : i8
  ; [sparrow-client.adb:291:19]
  ; CALL Send
  ; apply Send (procedure)
  %t80 = getelementptr i8, ptr %this_s12392, i64 9  ; field
  %t81 = load ptr, ptr %rest__renamed_addr_s12396  ; renamed address
  %fat.82 = load {ptr, ptr}, ptr %t81
  %t85 = load i32, ptr %count_s12398
  store i32 %t85, ptr %t84  ; copy-in
  %t88 = load i8, ptr %result_s12399
  store i8 %t88, ptr %t87  ; copy-in
  call void @sparrow__tls__send_s4091191834(ptr %t80, {ptr, ptr} %fat.82, ptr %t84, ptr %t87)
  %t89 = load i32, ptr %t84  ; copy-out
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L534, label %L533, !prof !1
L533:
  br label %L527  ; bound check
L534:
  store i32 %t89, ptr %count_s12398  ; OUT param copy-back
  %t95 = load i8, ptr %t87  ; copy-out
  %t98 = sext i8 %t95 to i32
  %t99 = icmp sge i32 %t98, 0
  %t100 = icmp sle i32 %t98, 4
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L536, label %L535, !prof !1
L535:
  br label %L527  ; bound check
L536:
  store i8 %t95, ptr %result_s12399  ; OUT param copy-back
  ; [sparrow-client.adb:292:19]
  ; IF statement
  ; -- evaluate condition
  %t102 = load i8, ptr %result_s12399
  %t104 = icmp ne i8 %t102, 0
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br i1 %t106, label %L538, label %L539  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L538:
  ; [sparrow-client.adb:293:22]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; [sparrow-client.adb:294:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t107 = load i8, ptr %result_s12399
  store i1 true, ptr %t108
  %t110 = icmp eq i8 %t107, 1
  %t111 = xor i1 %t110, 1
  %t112 = load i1, ptr %t108
  %t113 = and i1 %t112, %t111
  store i1 %t113, ptr %t108
  %t114 = load i1, ptr %t108
  br i1 %t114, label %L542, label %L541  ; try the next choice while none has matched
L542:
  %t116 = icmp eq i8 %t107, 2
  %t117 = xor i1 %t116, 1
  %t118 = load i1, ptr %t108
  %t119 = and i1 %t118, %t117
  store i1 %t119, ptr %t108
  br label %L541
L541:
  %t120 = load i1, ptr %t108
  %t121 = xor i1 %t120, 1
  %t122 = zext i1 %t121 to i8
  %t123 = icmp ne i8 %t122, 0
  br i1 %t123, label %L543, label %L544  ; IF expression condition
L543:
  %t124 = getelementptr [17 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.125 = insertvalue {ptr, ptr} undef, ptr %t124, 0
  %fat.126 = insertvalue {ptr, ptr} %fat.data.125, ptr @.bnd35, 1
  br label %L545
L545:
  br label %L540
L544:
  %t127 = getelementptr [16 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.128 = insertvalue {ptr, ptr} undef, ptr %t127, 0
  %fat.129 = insertvalue {ptr, ptr} %fat.data.128, ptr @.bnd36, 1
  ; apply Last_Failure (function)
  %t131 = getelementptr i8, ptr %this_s12392, i64 9  ; field
  %t132 = call {ptr, ptr} @sparrow__tls__last_failure_s2996809841(ptr %t131)
  %a.bounds.133 = extractvalue {ptr, ptr} %fat.129, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %a.data.138 = extractvalue {ptr, ptr} %fat.129, 0
  %a.bounds.139 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %a.data.144 = extractvalue {ptr, ptr} %t132, 0
  %t145 = sext i32 %a1.first.135 to i64
  %t146 = sext i32 %a1.last.137 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = sext i32 %a1.first.141 to i64
  %t152 = sext i32 %a1.last.143 to i64
  %t153 = sub i64 %t152, %t151
  %t154 = add i64 %t153, 1
  %t155 = icmp sgt i64 %t151, %t152
  %t156 = select i1 %t155, i64 0, i64 %t154
  %t157 = add i64 %t150, %t156
  %t158 = icmp eq i64 %t150, 0
  %t159 = select i1 %t158, i32 %a1.first.141, i32 %a1.first.135  ; result low (null-left → right's low)
  %t160 = sext i32 %t159 to i64
  %t161 = add i64 %t160, %t157
  %t162 = sub i64 %t161, 1  ; low + total_len - 1
  %t163 = sext i32 %a1.last.143 to i64
  %t164 = select i1 %t158, i64 %t163, i64 %t162  ; result high (null-left → right's high)
  %t165 = icmp ne i64 %t157, 0
  %t167 = sext i32 2147483647 to i64
  %t168 = icmp sgt i64 %t164, %t167
  %t169 = and i1 %t168, %t165  ; upper-bound check (non-null result)
  br i1 %t169, label %L546, label %L547, !prof !0
L546:
  br label %L527  ; catenation result upper bound exceeds index subtype
L547:
  %a.block.bytes = add i64 %t157, 8  ; bounds and elements together
  %a.bounds.171 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.172 = getelementptr i8, ptr %a.bounds.171, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.172, ptr %a.data.138, i64 %t150, i1 false)
  %t173 = getelementptr i8, ptr %a.data.172, i64 %t150
  call void @llvm.memcpy.p0.p0.i64(ptr %t173, ptr %a.data.144, i64 %t156, i1 false)
  %t174 = trunc i64 %t164 to i32
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  store i32 %t159, ptr %a1.first.addr.175
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  store i32 %t174, ptr %a1.last.addr.176
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %a.data.172, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr %a.bounds.171, 1
  br label %L548
L548:
  br label %L540
L540:
  %t179 = phi {ptr, ptr} [ %fat.126, %L545 ], [ %fat.178, %L548 ]
  %t180 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t179)
  call void @__ada_pend_message({ptr, ptr} %t180)
  %t181 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t181)  ; raise statement
  unreachable
L539:
  br label %L537
  ; -- END IF
L537:
  ; [sparrow-client.adb:297:19]
  ; ASSIGN Sent :=
  %t182 = load i32, ptr %sent_s12395, !range !8
  %t183 = load i32, ptr %count_s12398
  %t185 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t182, i32 %t183)
  %t186 = extractvalue {i32, i1} %t185, 0
  %t187 = extractvalue {i32, i1} %t185, 1
  br i1 %t187, label %L549, label %L550, !prof !0
L549:
  br label %L527  ; arithmetic overflow
L550:
  %t191 = icmp sge i32 %t186, 0
  %t192 = icmp sle i32 %t186, 2147483647
  %t193 = and i1 %t191, %t192
  br i1 %t193, label %L552, label %L551, !prof !1
L551:
  br label %L527  ; bound check
L552:
  store i32 %t186, ptr %sent_s12395  ; assignment
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.77
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L530
L532:
  ; -- ELSE branch
  ; [sparrow-client.adb:300:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.196 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.196, ptr %ss.mark.195
  ; [sparrow-client.adb:301:19]
  ; VAR Count : i32
  ; [sparrow-client.adb:302:19]
  ; VAR Failure : ptr
  %t197 = getelementptr i8, ptr %failure_s12401, i64 0
  call void @llvm.memset.p0.i64(ptr %t197, i8 0, i64 5, i1 false)  ; cleared
  %t198 = getelementptr i8, ptr %failure_s12401, i64 0
  %t200 = getelementptr i8, ptr %t198, i64 0  ; Kind default
  store i8 0, ptr %t200
  %t201 = add i32 0, 0
  %t202 = getelementptr i8, ptr %t198, i64 1  ; Code default
  store i32 %t201, ptr %t202
  ; [sparrow-client.adb:304:19]
  ; CALL Send
  ; apply Send (procedure)
  %t204 = getelementptr i8, ptr %this_s12392, i64 0  ; field
  %t205 = load i64, ptr %t204  ; .Socket
  %t206 = load ptr, ptr %rest__renamed_addr_s12396  ; renamed address
  %fat.207 = load {ptr, ptr}, ptr %t206
  %t210 = load i32, ptr %count_s12400
  store i32 %t210, ptr %t209  ; copy-in
  call void @sparrow__io__sockets__send_s3252951851(i64 %t205, {ptr, ptr} %fat.207, ptr %t209, ptr %failure_s12401)
  %t212 = load i32, ptr %t209  ; copy-out
  store i32 %t212, ptr %count_s12400  ; OUT param copy-back
  ; [sparrow-client.adb:305:19]
  ; IF statement
  ; -- evaluate condition
  %t213 = load i32, ptr %count_s12400
  %t214 = add i32 0, 0
  %t215 = icmp slt i32 %t213, %t214
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br label %Landthen_check556
Landthen_check556:
  br i1 %t217, label %Landthen_right554, label %Landthen_done555
Landthen_right554:
  %t219 = getelementptr i8, ptr %failure_s12401, i64 0  ; field
  %t220 = load i8, ptr %t219  ; .Kind
  %t222 = icmp ne i8 %t220, 2
  %t223 = zext i1 %t222 to i8
  %t224 = icmp ne i8 %t223, 0
  br label %Landthen_merge557
Landthen_merge557:
  br label %Landthen_done555
Landthen_done555:
  %t225 = phi i1 [ false, %Landthen_check556 ], [ %t224, %Landthen_merge557 ]
  %t226 = zext i1 %t225 to i8
  %t227 = icmp ne i8 %t226, 0
  br i1 %t227, label %L558, label %L559  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L558:
  ; [sparrow-client.adb:306:22]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; [sparrow-client.adb:307:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t229 = getelementptr i8, ptr %failure_s12401, i64 0  ; field
  %t230 = load i8, ptr %t229  ; .Kind
  store i1 true, ptr %t231
  %t233 = icmp eq i8 %t230, 1
  %t234 = xor i1 %t233, 1
  %t235 = load i1, ptr %t231
  %t236 = and i1 %t235, %t234
  store i1 %t236, ptr %t231
  %t237 = load i1, ptr %t231
  br i1 %t237, label %L562, label %L561  ; try the next choice while none has matched
L562:
  %t239 = icmp eq i8 %t230, 5
  %t240 = xor i1 %t239, 1
  %t241 = load i1, ptr %t231
  %t242 = and i1 %t241, %t240
  store i1 %t242, ptr %t231
  br label %L561
L561:
  %t243 = load i1, ptr %t231
  %t244 = xor i1 %t243, 1
  %t245 = zext i1 %t244 to i8
  %t246 = icmp ne i8 %t245, 0
  br i1 %t246, label %L563, label %L564  ; IF expression condition
L563:
  %t247 = getelementptr [17 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.248 = insertvalue {ptr, ptr} undef, ptr %t247, 0
  %fat.249 = insertvalue {ptr, ptr} %fat.data.248, ptr @.bnd37, 1
  br label %L565
L565:
  br label %L560
L564:
  %t250 = getelementptr [16 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.251 = insertvalue {ptr, ptr} undef, ptr %t250, 0
  %fat.252 = insertvalue {ptr, ptr} %fat.data.251, ptr @.bnd38, 1
  ; apply Message (function)
  %t254 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12401)
  %a.bounds.255 = extractvalue {ptr, ptr} %fat.252, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %a.data.260 = extractvalue {ptr, ptr} %fat.252, 0
  %a.bounds.261 = extractvalue {ptr, ptr} %t254, 1
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  %a1.first.263 = load i32, ptr %a1.first.addr.262
  %a1.last.addr.264 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  %a1.last.265 = load i32, ptr %a1.last.addr.264
  %a.data.266 = extractvalue {ptr, ptr} %t254, 0
  %t267 = sext i32 %a1.first.257 to i64
  %t268 = sext i32 %a1.last.259 to i64
  %t269 = sub i64 %t268, %t267
  %t270 = add i64 %t269, 1
  %t271 = icmp sgt i64 %t267, %t268
  %t272 = select i1 %t271, i64 0, i64 %t270
  %t273 = sext i32 %a1.first.263 to i64
  %t274 = sext i32 %a1.last.265 to i64
  %t275 = sub i64 %t274, %t273
  %t276 = add i64 %t275, 1
  %t277 = icmp sgt i64 %t273, %t274
  %t278 = select i1 %t277, i64 0, i64 %t276
  %t279 = add i64 %t272, %t278
  %t280 = icmp eq i64 %t272, 0
  %t281 = select i1 %t280, i32 %a1.first.263, i32 %a1.first.257  ; result low (null-left → right's low)
  %t282 = sext i32 %t281 to i64
  %t283 = add i64 %t282, %t279
  %t284 = sub i64 %t283, 1  ; low + total_len - 1
  %t285 = sext i32 %a1.last.265 to i64
  %t286 = select i1 %t280, i64 %t285, i64 %t284  ; result high (null-left → right's high)
  %t287 = icmp ne i64 %t279, 0
  %t289 = sext i32 2147483647 to i64
  %t290 = icmp sgt i64 %t286, %t289
  %t291 = and i1 %t290, %t287  ; upper-bound check (non-null result)
  br i1 %t291, label %L566, label %L567, !prof !0
L566:
  br label %L527  ; catenation result upper bound exceeds index subtype
L567:
  %a.block.bytes.292 = add i64 %t279, 8  ; bounds and elements together
  %a.bounds.293 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.292)
  %a.data.294 = getelementptr i8, ptr %a.bounds.293, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.294, ptr %a.data.260, i64 %t272, i1 false)
  %t295 = getelementptr i8, ptr %a.data.294, i64 %t272
  call void @llvm.memcpy.p0.p0.i64(ptr %t295, ptr %a.data.266, i64 %t278, i1 false)
  %t296 = trunc i64 %t286 to i32
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  store i32 %t281, ptr %a1.first.addr.297
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  store i32 %t296, ptr %a1.last.addr.298
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %a.data.294, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr %a.bounds.293, 1
  br label %L568
L568:
  br label %L560
L560:
  %t301 = phi {ptr, ptr} [ %fat.249, %L565 ], [ %fat.300, %L568 ]
  %t302 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t301)
  call void @__ada_pend_message({ptr, ptr} %t302)
  %t303 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t303)  ; raise statement
  unreachable
L559:
  br label %L553
  ; -- END IF
L553:
  ; [sparrow-client.adb:310:19]
  ; ASSIGN Sent :=
  %t304 = load i32, ptr %sent_s12395, !range !8
  %t306 = load i32, ptr %count_s12400
  %t307 = add i32 0, 0
  %t308 = icmp sgt i32 %t306, %t307
  %t305 = select i1 %t308, i32 %t306, i32 %t307  ; 'MAX
  %t310 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t304, i32 %t305)
  %t311 = extractvalue {i32, i1} %t310, 0
  %t312 = extractvalue {i32, i1} %t310, 1
  br i1 %t312, label %L569, label %L570, !prof !0
L569:
  br label %L527  ; arithmetic overflow
L570:
  %t316 = icmp sge i32 %t311, 0
  %t317 = icmp sle i32 %t311, 2147483647
  %t318 = and i1 %t316, %t317
  br i1 %t318, label %L572, label %L571, !prof !1
L571:
  br label %L527  ; bound check
L572:
  store i32 %t311, ptr %sent_s12395  ; assignment
  %ss.mark.held.319 = load { ptr, i64, i64 }, ptr %ss.mark.195
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.319)  ; secondary stack master left
  br label %L530
  ; -- END IF
L530:
  %ss.mark.held.320 = load { ptr, i64, i64 }, ptr %ss.mark.31
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.320)  ; secondary stack master left
  ; [sparrow-client.adb:314:10]
  ; IF statement
  ; -- evaluate condition
  %t321 = load i32, ptr %sent_s12395, !range !8
  %t323 = load {ptr, ptr}, ptr %data_s12393
  %a.bounds.324 = extractvalue {ptr, ptr} %t323, 1
  %a1.first.addr.325 = getelementptr inbounds i32, ptr %a.bounds.324, i32 0
  %a1.first.326 = load i32, ptr %a1.first.addr.325
  %a1.last.addr.327 = getelementptr inbounds i32, ptr %a.bounds.324, i32 1
  %a1.last.328 = load i32, ptr %a1.last.addr.327
  %t329 = sext i32 %a1.first.326 to i64
  %t330 = sext i32 %a1.last.328 to i64
  %t331 = sub i64 %t330, %t329
  %t332 = add i64 %t331, 1
  %t333 = icmp sgt i64 %t329, %t330
  %t334 = select i1 %t333, i64 0, i64 %t332
  %t336 = sext i32 %t321 to i64
  %t335 = icmp slt i64 %t336, %t334
  %t337 = zext i1 %t335 to i8
  %t338 = icmp ne i8 %t337, 0
  br i1 %t338, label %L574, label %L575  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L574:
  ; [sparrow-client.adb:315:13]
  ; CALL Set_Timeout
  ; apply Set_Timeout (procedure)
  %t340 = getelementptr i8, ptr %this_s12392, i64 0  ; field
  %t341 = load i64, ptr %t340  ; .Socket
  ; apply Time_Left (function)
  %t342 = load i64, ptr %deadline_s12394
  %t343 = getelementptr [7 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr @.bnd39, 1
  %t346 = call i64 @sparrow__client__time_left_s3316217197(i64 %t342, {ptr, ptr} %fat.345)
  call void @sparrow__io__sockets__set_timeout_s3704239990(i64 %t341, i64 %t346)
  br label %L573
L575:
  br label %L573
  ; -- END IF
L573:
  %ss.mark.held.347 = load { ptr, i64, i64 }, ptr %ss.mark.29
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.347)  ; secondary stack master left
  %ss.mark.held.348 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.348)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L522
  ; -- END LOOP (L524)
L524:
  %ss.mark.held.349 = load { ptr, i64, i64 }, ptr %ss.mark.9
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.349)  ; secondary stack master left
  %ss.mark.held.350 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.350)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Read_More
  ; [sparrow-client.adb:321:4]
; ============================================================
define i8 @sparrow__client__read_more_s3263147991(ptr nonnull noalias dereferenceable(221) %p0, ptr nonnull noalias dereferenceable(21) %p1, i64 %p2) {
entry:
  %deadline_s12405 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.37 = alloca { ptr, i64, i64 }
  %ss.mark.39 = alloca { ptr, i64, i64 }
  %ss.mark.41 = alloca { ptr, i64, i64 }
  %room__renamed_addr_s12406 = alloca ptr  ; renamed address slot
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t79 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %ss.mark.84 = alloca { ptr, i64, i64 }
  %count_s12408 = alloca i32
  %result_s12409 = alloca i8
  %t90 = alloca i32  ; copy-in/copy-out temp
  %t93 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.172 = alloca { ptr, i64, i64 }
  %count_s12410 = alloca i32
  %failure_s12411 = alloca [5 x i8], align 8  ; record type
  %t185 = alloca i32  ; copy-in/copy-out temp
  %t220 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L577, label %L576, !prof !1  ; stack extent probe
L576:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L577
L577:
  %this_s12403 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %input_s12404 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %deadline_s12405
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:323:7]
  ; CALL Set_Timeout
  ; apply Set_Timeout (procedure)
  %t8 = getelementptr i8, ptr %this_s12403, i64 0  ; field
  %t9 = load i64, ptr %t8  ; .Socket
  ; apply Time_Left (function)
  %t10 = load i64, ptr %deadline_s12405
  %t11 = getelementptr [22 x i8], ptr @.str37, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd40, 1
  %t14 = call i64 @sparrow__client__time_left_s3316217197(i64 %t10, {ptr, ptr} %fat)
  call void @sparrow__io__sockets__set_timeout_s3704239990(i64 %t9, i64 %t14)
  ; [sparrow-client.adb:324:7]
  ; CALL Reserve
  ; apply Reserve (procedure)
  %t19 = icmp sge i32 16384, 0
  %t20 = icmp sle i32 16384, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L579, label %L578, !prof !1
L578:
  br label %L580
L580:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; bound check
  unreachable
L579:
  call void @sparrow__buffers__reserve_s2906297748(ptr %input_s12404, i32 16384)
  ; [sparrow-client.adb:325:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Capacity (function)
  %t24 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %input_s12404)
  %t26 = getelementptr i8, ptr %input_s12404, i64 16  ; field
  %t27 = load i32, ptr %t26  ; .Length
  %t29 = sub nsw i32 %t24, %t27  ; wrapping here is erroneous or impossible
  %t30 = add i32 0, 1
  %t31 = icmp slt i32 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L582, label %L583  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L582:
  ; [sparrow-client.adb:326:10]
  ; RAISE sparrow__client__request_error
  %t34 = getelementptr [47 x i8], ptr @.str38, i64 0, i64 0
  store ptr %t34, ptr @__pending_detail  ; the next raise's message
  %t35 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t35)  ; raise statement
  unreachable
L583:
  br label %L581
  ; -- END IF
L581:
  ; [sparrow-client.adb:328:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L584
  ; -- loop header (L584)
L584:
  %ss.mark.entry.38 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.38, ptr %ss.mark.37
  br label %L585
  ; -- loop body (L585)
L585:
  %ss.mark.entry.40 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.40, ptr %ss.mark.39
  ; [sparrow-client.adb:329:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.42 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.42, ptr %ss.mark.41
  %t44 = getelementptr i8, ptr %input_s12404, i64 0  ; field
  %t45 = load {ptr, ptr}, ptr %t44  ; .Data
  %a.data = extractvalue {ptr, ptr} %t45, 0
  %a.bounds = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t52 = icmp eq ptr %a.data, null
  br i1 %t52, label %L587, label %L588, !prof !0
L587:
  br label %L580  ; access check (null dereference)
L588:
  %t54 = getelementptr i8, ptr %input_s12404, i64 16  ; field
  %t55 = load i32, ptr %t54  ; .Length
  %t56 = add i32 0, 1
  %t58 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t55, i32 %t56)
  %t59 = extractvalue {i32, i1} %t58, 0
  %t60 = extractvalue {i32, i1} %t58, 1
  br i1 %t60, label %L589, label %L590, !prof !0
L589:
  br label %L580  ; arithmetic overflow
L590:
  ; apply Capacity (function)
  %t62 = call i32 @sparrow__buffers__capacity_s2381659130(ptr %input_s12404)
  %t63 = icmp slt i32 %t59, %a1.first
  %t64 = icmp sgt i32 %t59, %a1.last
  %t65 = or i1 %t63, %t64
  %t66 = icmp slt i32 %t62, %a1.first
  %t67 = or i1 %t65, %t66
  %t68 = icmp sgt i32 %t62, %a1.last
  %t69 = or i1 %t67, %t68
  %t70 = icmp sle i32 %t59, %t62
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L591, label %L592, !prof !0
L591:
  br label %L580  ; slice bound outside array
L592:
  %t72 = sub i32 %t59, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t72  ; &A (slice'FIRST)
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t59, ptr %a1.first.addr.75
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t62, ptr %a1.last.addr.76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.78, ptr %t79
  store ptr %t79, ptr %room__renamed_addr_s12406
  ; [sparrow-client.adb:332:13]
  ; IF statement
  ; -- evaluate condition
  %t81 = getelementptr i8, ptr %this_s12403, i64 8  ; field
  %t82 = load i8, ptr %t81  ; .Secure
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L594, label %L595  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L594:
  ; [sparrow-client.adb:333:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.85 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.85, ptr %ss.mark.84
  ; [sparrow-client.adb:334:19]
  ; VAR Count : i32
  ; [sparrow-client.adb:335:19]
  ; VAR Result : i8
  ; [sparrow-client.adb:337:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t87 = getelementptr i8, ptr %this_s12403, i64 9  ; field
  %t88 = load ptr, ptr %room__renamed_addr_s12406  ; renamed address
  %t91 = load i32, ptr %count_s12408
  store i32 %t91, ptr %t90  ; copy-in
  %t94 = load i8, ptr %result_s12409
  store i8 %t94, ptr %t93  ; copy-in
  call void @sparrow__tls__receive_s4091191834(ptr %t87, ptr %t88, ptr %t90, ptr %t93)
  %t95 = load i32, ptr %t90  ; copy-out
  %t98 = icmp sge i32 %t95, 0
  %t99 = icmp sle i32 %t95, 2147483647
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L597, label %L596, !prof !1
L596:
  br label %L580  ; bound check
L597:
  store i32 %t95, ptr %count_s12408  ; OUT param copy-back
  %t101 = load i8, ptr %t93  ; copy-out
  %t104 = sext i8 %t101 to i32
  %t105 = icmp sge i32 %t104, 0
  %t106 = icmp sle i32 %t104, 4
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L599, label %L598, !prof !1
L598:
  br label %L580  ; bound check
L599:
  store i8 %t101, ptr %result_s12409  ; OUT param copy-back
  ; [sparrow-client.adb:338:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t108 = load i8, ptr %result_s12409
  ; -- dispatch 4 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %t108, label %L600 [ i8 0, label %L601 i8 3, label %L602 i8 1, label %L603 i8 2, label %L603 i8 4, label %L604 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L601)
L601:
  ; [sparrow-client.adb:340:25]
  ; CALL Extend
  ; apply Extend (procedure)
  %t110 = load i32, ptr %count_s12408
  call void @sparrow__buffers__extend_s2906297748(ptr %input_s12404, i32 %t110)
  ; [sparrow-client.adb:341:25]
  ; RETURN from Read_More
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 1
  ; -- alternative #2 body (L602)
L602:
  ; [sparrow-client.adb:343:25]
  ; RETURN from Read_More
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.114 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.114)  ; leaving every secondary stack master
  ret i8 0
  ; -- alternative #3 body (L603)
L603:
  ; [sparrow-client.adb:345:25]
  ; RAISE sparrow__client__request_error
  %t115 = getelementptr [40 x i8], ptr @.str39, i64 0, i64 0
  store ptr %t115, ptr @__pending_detail  ; the next raise's message
  %t116 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t116)  ; raise statement
  unreachable
  ; -- alternative #4 body (L604)
L604:
  ; [sparrow-client.adb:347:25]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t117 = getelementptr [18 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd41, 1
  ; apply Last_Failure (function)
  %t121 = getelementptr i8, ptr %this_s12403, i64 9  ; field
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
  br i1 %t159, label %L605, label %L606, !prof !0
L605:
  br label %L580  ; catenation result upper bound exceeds index subtype
L606:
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
  %t169 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.168)
  call void @__ada_pend_message({ptr, ptr} %t169)
  %t170 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t170)  ; raise statement
  unreachable
  ; -- END CASE (L600)
L600:
  %ss.mark.held.171 = load { ptr, i64, i64 }, ptr %ss.mark.84
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.171)  ; secondary stack master left
  br label %L593
L595:
  ; -- ELSE branch
  ; [sparrow-client.adb:351:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.173 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.173, ptr %ss.mark.172
  ; [sparrow-client.adb:352:19]
  ; VAR Count : i32
  ; [sparrow-client.adb:353:19]
  ; VAR Failure : ptr
  %t174 = getelementptr i8, ptr %failure_s12411, i64 0
  call void @llvm.memset.p0.i64(ptr %t174, i8 0, i64 5, i1 false)  ; cleared
  %t175 = getelementptr i8, ptr %failure_s12411, i64 0
  %t177 = getelementptr i8, ptr %t175, i64 0  ; Kind default
  store i8 0, ptr %t177
  %t178 = add i32 0, 0
  %t179 = getelementptr i8, ptr %t175, i64 1  ; Code default
  store i32 %t178, ptr %t179
  ; [sparrow-client.adb:355:19]
  ; CALL Receive
  ; apply Receive (procedure)
  %t181 = getelementptr i8, ptr %this_s12403, i64 0  ; field
  %t182 = load i64, ptr %t181  ; .Socket
  %t183 = load ptr, ptr %room__renamed_addr_s12406  ; renamed address
  %t186 = load i32, ptr %count_s12410
  store i32 %t186, ptr %t185  ; copy-in
  call void @sparrow__io__sockets__receive_s3252951851(i64 %t182, ptr %t183, ptr %t185, ptr %failure_s12411)
  %t188 = load i32, ptr %t185  ; copy-out
  store i32 %t188, ptr %count_s12410  ; OUT param copy-back
  ; [sparrow-client.adb:356:19]
  ; IF statement
  ; -- evaluate condition
  %t189 = load i32, ptr %count_s12410
  %t190 = add i32 0, 0
  %t191 = icmp sgt i32 %t189, %t190
  %t192 = zext i1 %t191 to i8
  %t193 = icmp ne i8 %t192, 0
  br i1 %t193, label %L608, label %L609  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L608:
  ; [sparrow-client.adb:357:22]
  ; CALL Extend
  ; apply Extend (procedure)
  %t195 = load i32, ptr %count_s12410
  %t198 = icmp sge i32 %t195, 0
  %t199 = icmp sle i32 %t195, 2147483647
  %t200 = and i1 %t198, %t199
  br i1 %t200, label %L611, label %L610, !prof !1
L610:
  br label %L580  ; bound check
L611:
  call void @sparrow__buffers__extend_s2906297748(ptr %input_s12404, i32 %t195)
  ; [sparrow-client.adb:358:22]
  ; RETURN from Read_More
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.202 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.202)  ; leaving every secondary stack master
  ret i8 1

  ; -- ELSIF #1
  ; [sparrow-client.adb:359:19]
L609:
  %t203 = load i32, ptr %count_s12410
  %t204 = add i32 0, 0
  %t205 = icmp eq i32 %t203, %t204
  %t206 = zext i1 %t205 to i8
  %t207 = icmp ne i8 %t206, 0
  br i1 %t207, label %L612, label %L613  ; ELSIF cond
L612:
  ; [sparrow-client.adb:360:22]
  ; RETURN from Read_More
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.209 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.209)  ; leaving every secondary stack master
  ret i8 0

  ; -- ELSIF #2
  ; [sparrow-client.adb:361:19]
L613:
  %t211 = getelementptr i8, ptr %failure_s12411, i64 0  ; field
  %t212 = load i8, ptr %t211  ; .Kind
  %t214 = icmp ne i8 %t212, 2
  %t215 = zext i1 %t214 to i8
  %t216 = icmp ne i8 %t215, 0
  br i1 %t216, label %L614, label %L615  ; ELSIF cond
L614:
  ; [sparrow-client.adb:362:22]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; [sparrow-client.adb:363:36]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t218 = getelementptr i8, ptr %failure_s12411, i64 0  ; field
  %t219 = load i8, ptr %t218  ; .Kind
  store i1 true, ptr %t220
  %t222 = icmp eq i8 %t219, 1
  %t223 = xor i1 %t222, 1
  %t224 = load i1, ptr %t220
  %t225 = and i1 %t224, %t223
  store i1 %t225, ptr %t220
  %t226 = load i1, ptr %t220
  br i1 %t226, label %L618, label %L617  ; try the next choice while none has matched
L618:
  %t228 = icmp eq i8 %t219, 5
  %t229 = xor i1 %t228, 1
  %t230 = load i1, ptr %t220
  %t231 = and i1 %t230, %t229
  store i1 %t231, ptr %t220
  br label %L617
L617:
  %t232 = load i1, ptr %t220
  %t233 = xor i1 %t232, 1
  %t234 = zext i1 %t233 to i8
  %t235 = icmp ne i8 %t234, 0
  br i1 %t235, label %L619, label %L620  ; IF expression condition
L619:
  %t236 = getelementptr [39 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr @.bnd42, 1
  br label %L621
L621:
  br label %L616
L620:
  %t239 = getelementptr [18 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %t239, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr @.bnd43, 1
  ; apply Message (function)
  %t243 = call {ptr, ptr} @sparrow__io__message_s3648455260(ptr %failure_s12411)
  %a.bounds.244 = extractvalue {ptr, ptr} %fat.241, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %a.data.249 = extractvalue {ptr, ptr} %fat.241, 0
  %a.bounds.250 = extractvalue {ptr, ptr} %t243, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %a.data.255 = extractvalue {ptr, ptr} %t243, 0
  %t256 = sext i32 %a1.first.246 to i64
  %t257 = sext i32 %a1.last.248 to i64
  %t258 = sub i64 %t257, %t256
  %t259 = add i64 %t258, 1
  %t260 = icmp sgt i64 %t256, %t257
  %t261 = select i1 %t260, i64 0, i64 %t259
  %t262 = sext i32 %a1.first.252 to i64
  %t263 = sext i32 %a1.last.254 to i64
  %t264 = sub i64 %t263, %t262
  %t265 = add i64 %t264, 1
  %t266 = icmp sgt i64 %t262, %t263
  %t267 = select i1 %t266, i64 0, i64 %t265
  %t268 = add i64 %t261, %t267
  %t269 = icmp eq i64 %t261, 0
  %t270 = select i1 %t269, i32 %a1.first.252, i32 %a1.first.246  ; result low (null-left → right's low)
  %t271 = sext i32 %t270 to i64
  %t272 = add i64 %t271, %t268
  %t273 = sub i64 %t272, 1  ; low + total_len - 1
  %t274 = sext i32 %a1.last.254 to i64
  %t275 = select i1 %t269, i64 %t274, i64 %t273  ; result high (null-left → right's high)
  %t276 = icmp ne i64 %t268, 0
  %t278 = sext i32 2147483647 to i64
  %t279 = icmp sgt i64 %t275, %t278
  %t280 = and i1 %t279, %t276  ; upper-bound check (non-null result)
  br i1 %t280, label %L622, label %L623, !prof !0
L622:
  br label %L580  ; catenation result upper bound exceeds index subtype
L623:
  %a.block.bytes.281 = add i64 %t268, 8  ; bounds and elements together
  %a.bounds.282 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.281)
  %a.data.283 = getelementptr i8, ptr %a.bounds.282, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.283, ptr %a.data.249, i64 %t261, i1 false)
  %t284 = getelementptr i8, ptr %a.data.283, i64 %t261
  call void @llvm.memcpy.p0.p0.i64(ptr %t284, ptr %a.data.255, i64 %t267, i1 false)
  %t285 = trunc i64 %t275 to i32
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.282, i32 0
  store i32 %t270, ptr %a1.first.addr.286
  %a1.last.addr.287 = getelementptr inbounds i32, ptr %a.bounds.282, i32 1
  store i32 %t285, ptr %a1.last.addr.287
  %fat.data.288 = insertvalue {ptr, ptr} undef, ptr %a.data.283, 0
  %fat.289 = insertvalue {ptr, ptr} %fat.data.288, ptr %a.bounds.282, 1
  br label %L624
L624:
  br label %L616
L616:
  %t290 = phi {ptr, ptr} [ %fat.238, %L621 ], [ %fat.289, %L624 ]
  %t291 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t290)
  call void @__ada_pend_message({ptr, ptr} %t291)
  %t292 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t292)  ; raise statement
  unreachable
L615:
  br label %L607
  ; -- END IF
L607:
  %ss.mark.held.293 = load { ptr, i64, i64 }, ptr %ss.mark.172
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.293)  ; secondary stack master left
  br label %L593
  ; -- END IF
L593:
  %ss.mark.held.294 = load { ptr, i64, i64 }, ptr %ss.mark.41
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.294)  ; secondary stack master left
  %ss.mark.held.295 = load { ptr, i64, i64 }, ptr %ss.mark.39
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.295)  ; secondary stack master left
  %ss.mark.held.296 = load { ptr, i64, i64 }, ptr %ss.mark.37
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.296)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L584
  ; -- END LOOP (L586)
L586:
  %ss.mark.held.297 = load { ptr, i64, i64 }, ptr %ss.mark.37
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.297)  ; secondary stack master left
  %ss.mark.held.298 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.298)  ; secondary stack master left
  br label %L625
L625:
  %t299 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t299)  ; missing return
  unreachable
}


; ============================================================
; PROCEDURE Exchange
  ; [sparrow-client.adb:375:4]
; ============================================================
define void @sparrow__client__exchange_s2694916861({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(101) %p1, {ptr, ptr} %p2, ptr nonnull noalias dereferenceable(1677) %p3, ptr nonnull readonly dereferenceable(213) %p4, ptr nonnull readonly dereferenceable(29) %p5, i64 %p6) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 40, align 16
  %method_s12413 = alloca {ptr, ptr}
  %request_s12415 = alloca {ptr, ptr}
  %deadline_s12419 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %link_s12420 = alloca [221 x i8], align 8  ; record type
  %t17 = alloca [200 x i8]  ; array aggregate
  %input_s12421 = alloca [21 x i8], align 8  ; record type
  %head_s12422 = alloca [1623 x i8], align 8  ; record type
  %t67 = alloca i64  ; element index
  %t132 = alloca ptr
  %ss.mark.143 = alloca { ptr, i64, i64 }
  %ss.mark.145 = alloca { ptr, i64, i64 }
  %t182 = alloca i1  ; whether the elements agree
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.485 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.521 = alloca { ptr, i64, i64 }
  %framing_s12424 = alloca i32
  %chunks_s12425 = alloca [34 x i8], align 8  ; record type
  %t567 = alloca i272, align 8  ; the result came back as a value
  %consumed_s12426 = alloca i32
  %part_s12427 = alloca [8 x i8], align 8  ; record type
  %ss.mark.592 = alloca { ptr, i64, i64 }
  %ss.mark.594 = alloca { ptr, i64, i64 }
  %ss.mark.597 = alloca { ptr, i64, i64 }
  %t609 = alloca i1  ; membership choices
  %ss.mark.629 = alloca { ptr, i64, i64 }
  %a.bounds.slot.663 = alloca [2 x i32]  ; bounds for 1 dims
  %t669 = alloca i32  ; copy-in/copy-out temp
  %a.bounds.slot.714 = alloca [2 x i32]  ; bounds for 1 dims
  %t775 = alloca [220 x i8]  ; what a bare raise raises again
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L627, label %L626, !prof !1  ; stack extent probe
L626:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L627
L627:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %method_s12413
  %where_s12414 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %request_s12415
  %answer_s12416 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %trust_s12417 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %using_s12418 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p5, ptr %t5
  store i64 %p6, ptr %deadline_s12419
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:384:7]
  ; VAR Link : ptr
  %t8 = getelementptr i8, ptr %link_s12420, i64 0
  call void @llvm.memset.p0.i64(ptr %t8, i8 0, i64 221, i1 false)  ; cleared
  %t9 = getelementptr i8, ptr %link_s12420, i64 0
  %t11 = getelementptr i8, ptr %t9, i64 0  ; Socket default
  store i64 -1, ptr %t11
  %t13 = getelementptr i8, ptr %t9, i64 8  ; Secure default
  store i8 0, ptr %t13
  %t14 = getelementptr i8, ptr %t9, i64 9  ; Session
  %t16 = getelementptr i8, ptr %t14, i64 0  ; Handle default
  store i64 0, ptr %t16
  call void @llvm.memset.p0.i64(ptr %t17, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t20 = icmp ne i32 1, 1
  br i1 %t20, label %L628, label %L629, !prof !0
L628:
  br label %L630
L630:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; record component array default does not slide
  unreachable
L629:
  %t22 = getelementptr i8, ptr %t14, i64 8  ; Failure default
  call void @llvm.memcpy.p0.p0.i64(ptr %t22, ptr %t17, i64 200, i1 false)  ; Failure default memcpy
  %t23 = add i32 0, 0
  %t26 = icmp sge i32 %t23, 0
  %t27 = icmp sle i32 %t23, 200
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L632, label %L631, !prof !1
L631:
  br label %L630  ; bound check
L632:
  %t29 = getelementptr i8, ptr %t14, i64 208  ; Failure_Length default
  store i32 %t23, ptr %t29
  ; [sparrow-client.adb:385:7]
  ; VAR Input : ptr
  %t32 = getelementptr i8, ptr %input_s12421, i64 0
  call void @llvm.memset.p0.i64(ptr %t32, i8 0, i64 21, i1 false)  ; cleared
  %t33 = getelementptr i8, ptr %input_s12421, i64 0
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L634, label %L633, !prof !1
L633:
  br label %L630  ; bound check
L634:
  %t40 = getelementptr i8, ptr %t33, i64 16  ; Length default
  store i32 %t34, ptr %t40
  %t42 = getelementptr i8, ptr %t33, i64 20  ; Overflowed default
  store i8 0, ptr %t42
  %t43 = getelementptr i8, ptr %t33, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t43  ; access default = null
  ; [sparrow-client.adb:386:7]
  ; VAR Head : ptr
  %t44 = getelementptr i8, ptr %head_s12422, i64 0
  call void @llvm.memset.p0.i64(ptr %t44, i8 0, i64 1623, i1 false)  ; cleared
  %t45 = getelementptr i8, ptr %head_s12422, i64 0
  %t47 = getelementptr i8, ptr %t45, i64 0  ; Outcome
  store i8 1, ptr %t47
  %t50 = sext i8 1 to i32
  %t51 = icmp sge i32 %t50, 0
  %t52 = icmp sle i32 %t50, 2
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L636, label %L635, !prof !1
L635:
  br label %L630  ; bound check
L636:
  %t54 = getelementptr i8, ptr %t45, i64 0  ; field
  %t55 = load i8, ptr %t54  ; .Outcome
  %t56 = getelementptr i8, ptr %t45, i64 0  ; Outcome disc bind
  %t58 = icmp eq i8 %t55, 0
  br i1 %t58, label %L637, label %L638
L637:
  br label %L638
L638:
  %t60 = icmp eq i8 %t55, 0
  br i1 %t60, label %L639, label %L640
L639:
  br label %L640
L640:
  %t62 = icmp eq i8 %t55, 0
  br i1 %t62, label %L641, label %L642
L641:
  %t65 = getelementptr i8, ptr %t45, i64 9  ; Headers
  %t69 = icmp uge i64 0, 100
  br i1 %t69, label %L646, label %L643, !prof !5  ; -> loop.exit / loop.init
L643:
  store i64 0, ptr %t67
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L644
L644:
  %t71 = load i64, ptr %t67
  %t72 = mul i64 %t71, 16
  %t73 = getelementptr i8, ptr %t65, i64 %t72
  %t74 = getelementptr i8, ptr %t73, i64 0  ; Name
  %t75 = add i32 0, 1
  %t78 = icmp sge i32 %t75, 1
  %t79 = icmp sle i32 %t75, 2147483647
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L648, label %L647, !prof !1
L647:
  br label %L630  ; bound check
L648:
  %t81 = getelementptr i8, ptr %t74, i64 0  ; First default
  store i32 %t75, ptr %t81
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L650, label %L649, !prof !1
L649:
  br label %L630  ; bound check
L650:
  %t88 = getelementptr i8, ptr %t74, i64 4  ; Last default
  store i32 %t82, ptr %t88
  %t89 = getelementptr i8, ptr %t73, i64 8  ; Value
  %t90 = add i32 0, 1
  %t93 = icmp sge i32 %t90, 1
  %t94 = icmp sle i32 %t90, 2147483647
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L652, label %L651, !prof !1
L651:
  br label %L630  ; bound check
L652:
  %t96 = getelementptr i8, ptr %t89, i64 0  ; First default
  store i32 %t90, ptr %t96
  %t97 = add i32 0, 0
  %t100 = icmp sge i32 %t97, 0
  %t101 = icmp sle i32 %t97, 2147483647
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L654, label %L653, !prof !1
L653:
  br label %L630  ; bound check
L654:
  %t103 = getelementptr i8, ptr %t89, i64 4  ; Last default
  store i32 %t97, ptr %t103
  br label %L645
L645:
  %t104 = add nuw i64 %t71, 1
  store i64 %t104, ptr %t67
  %t105 = icmp ult i64 %t104, 100
  br i1 %t105, label %L644, label %L646
L646:
  br label %L642
L642:
  %t107 = icmp eq i8 %t55, 0
  br i1 %t107, label %L655, label %L656
L655:
  br label %L656
L656:
  %t109 = icmp eq i8 %t55, 0
  br i1 %t109, label %L657, label %L658
L657:
  br label %L658
L658:
  %t111 = icmp eq i8 %t55, 0
  br i1 %t111, label %L659, label %L660
L659:
  br label %L660
L660:
  %t113 = icmp eq i8 %t55, 0
  br i1 %t113, label %L661, label %L662
L661:
  br label %L662
L662:
  %t115 = icmp eq i8 %t55, 0
  br i1 %t115, label %L663, label %L664
L663:
  %t118 = icmp sgt i8 1, 100
  br i1 %t118, label %L665, label %L666
L666:
  %t121 = sext i8 1 to i32
  %t122 = icmp sge i32 %t121, 1
  %t123 = icmp sle i32 %t121, 100
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L668, label %L667, !prof !1
L667:
  br label %L630  ; bound check
L668:
  %t127 = sext i8 100 to i32
  %t128 = icmp sge i32 %t127, 1
  %t129 = icmp sle i32 %t127, 100
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L670, label %L669, !prof !1
L669:
  br label %L630  ; bound check
L670:
  br label %L665
L665:
  br label %L664
L664:
  store i1 true, ptr @too_large_s12423.elab  ; Too_Large body elaborated
  ; -- setup exception handler for statement part
  %t131 = call ptr @__ada_master_current()
  store ptr %t131, ptr %t132
  br label %L672
L674:
  %t133 = load ptr, ptr %t132
  call void @__ada_master_unwind(ptr %t133)
  br label %L673
L672:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-client.adb:392:7]
  ; CALL Open
  ; apply Open (procedure)
  %t138 = load i64, ptr %deadline_s12419
  invoke void @sparrow__client__open_s2293735758(ptr %link_s12420, ptr %where_s12414, ptr %trust_s12417, ptr %using_s12418, i64 %t138)
          to label %L676 unwind label %L675
L676:
  ; [sparrow-client.adb:393:7]
  ; CALL Write
  ; apply Write (procedure)
  %t140 = load {ptr, ptr}, ptr %request_s12415
  %t141 = load i64, ptr %deadline_s12419
  invoke void @sparrow__client__write_s2216806578(ptr %link_s12420, {ptr, ptr} %t140, i64 %t141)
          to label %L677 unwind label %L675
L677:
  ; [sparrow-client.adb:396:7]
  ; LOOP (anonymous)
  %iteration.mark.142 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L678
  ; -- loop header (L678)
L678:
  %ss.mark.entry.144 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.144, ptr %ss.mark.143
  br label %L679
  ; -- loop body (L679)
L679:
  %ss.mark.entry.146 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.146, ptr %ss.mark.145
  ; [sparrow-client.adb:397:10]
  ; ASSIGN Head :=
  ; apply Parse_Head (function)
  ; apply Content (function)
  %t149 = invoke {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %input_s12421)
          to label %L681 unwind label %L675
L681:
  %t150 = load {ptr, ptr}, ptr %method_s12413
  %t151 = getelementptr [4 x i8], ptr @.str43, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t151, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd44, 1
  %a.bounds = extractvalue {ptr, ptr} %t150, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t159 = sext i32 %a1.first to i64
  %t160 = sext i32 %a1.last to i64
  %t161 = sub i64 %t160, %t159
  %t162 = add i64 %t161, 1
  %t163 = icmp sgt i64 %t159, %t160
  %t164 = select i1 %t163, i64 0, i64 %t162
  %a.bounds.165 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = sext i32 %a1.first.167 to i64
  %t171 = sext i32 %a1.last.169 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = icmp eq i64 %t164, %t175
  %a.data = extractvalue {ptr, ptr} %t150, 0
  %a.data.178 = extractvalue {ptr, ptr} %fat, 0
  %t179 = icmp eq i64 %t164, 0
  %t180 = icmp eq i64 %t175, 0
  %t181 = and i1 %t179, %t180
  store i1 %t176, ptr %t182
  br i1 %t176, label %L682, label %L683
L682:
  %t183 = invoke i32 @memcmp (ptr %a.data, ptr %a.data.178, i64 %t164)
          to label %L684 unwind label %L675
L684:
  %t184 = icmp eq i32 %t183, 0
  store i1 %t184, ptr %t182
  br label %L683
L683:
  %t185 = load i1, ptr %t182
  %t186 = or i1 %t181, %t185
  %t187 = zext i1 %t186 to i8
  %t191 = icmp sge i32 65536, 1
  %t192 = icmp sle i32 65536, 2147483647
  %t193 = and i1 %t191, %t192
  br i1 %t193, label %L686, label %L685, !prof !1
L685:
  %t194 = ptrtoint ptr @__exc.constraint_error to i64
  %t195 = inttoptr i64 %t194 to ptr
  store ptr %t195, ptr @__current_exception  ; bound check
  %t196 = load ptr, ptr @__pending_detail
  store ptr %t196, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L686:
  %t197 = invoke ptr @sparrow__client_wire__parse_head_s4046340271({ptr, ptr} %t149, i8 %t187, i32 65536)
          to label %L687 unwind label %L675
L687:
  call void @llvm.memmove.p0.p0.i64(ptr %head_s12422, ptr %t197, i64 1623, i1 false)
  ; [sparrow-client.adb:398:10]
  ; CASE statement
  ; -- evaluate selector expression
  %t200 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t201 = load i8, ptr %t200  ; .Outcome
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t201, label %L688 [ i8 2, label %L689 i8 1, label %L690 i8 0, label %L691 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L689)
L689:
  ; [sparrow-client.adb:400:16]
  ; RAISE sparrow__client__request_error
  %t202 = getelementptr [27 x i8], ptr @.str44, i64 0, i64 0
  store ptr %t202, ptr @__pending_detail  ; the next raise's message
  %t203 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t204 = inttoptr i64 %t203 to ptr
  store ptr %t204, ptr @__current_exception  ; raise statement
  %t205 = load ptr, ptr @__pending_detail
  store ptr %t205, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
  ; -- alternative #2 body (L690)
L690:
  ; [sparrow-client.adb:402:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Read_More (function)
  %t208 = load i64, ptr %deadline_s12419
  %t209 = invoke i8 @sparrow__client__read_more_s3263147991(ptr %link_s12420, ptr %input_s12421, i64 %t208)
          to label %L693 unwind label %L675
L693:
  %t211 = icmp ne i8 %t209, 0
  %t212 = xor i1 %t211, 1
  %t210 = zext i1 %t212 to i8
  %t213 = icmp ne i8 %t210, 0
  br i1 %t213, label %L694, label %L695  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L694:
  ; [sparrow-client.adb:403:19]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  ; [sparrow-client.adb:404:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t215 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t216 = load i32, ptr %t215  ; .Length
  %t217 = add i32 0, 0
  %t218 = icmp eq i32 %t216, %t217
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L697, label %L698  ; IF expression condition
L697:
  %t221 = getelementptr [50 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.222 = insertvalue {ptr, ptr} undef, ptr %t221, 0
  %fat.223 = insertvalue {ptr, ptr} %fat.data.222, ptr @.bnd45, 1
  br label %L699
L699:
  br label %L696
L698:
  %t224 = getelementptr [30 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr %t224, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr @.bnd46, 1
  br label %L700
L700:
  br label %L696
L696:
  %t227 = phi {ptr, ptr} [ %fat.223, %L699 ], [ %fat.226, %L700 ]
  %t228 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %t227)
          to label %L701 unwind label %L675
L701:
  call void @__ada_pend_message({ptr, ptr} %t228)
  %t229 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t230 = inttoptr i64 %t229 to ptr
  store ptr %t230, ptr @__current_exception  ; raise statement
  %t231 = load ptr, ptr @__pending_detail
  store ptr %t231, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L695:
  br label %L692
  ; -- END IF
L692:
  br label %L688
  ; -- alternative #3 body (L691)
L691:
  ; [sparrow-client.adb:408:16]
  ; IF statement
  ; -- evaluate condition
  %t233 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t234 = load i8, ptr %t233  ; .Outcome
  %t236 = icmp eq i8 %t234, 0
  br i1 %t236, label %L704, label %L703, !prof !1
L703:
  %t237 = ptrtoint ptr @__exc.constraint_error to i64
  %t238 = inttoptr i64 %t237 to ptr
  store ptr %t238, ptr @__current_exception  ; discriminant check failed
  %t239 = load ptr, ptr @__pending_detail
  store ptr %t239, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L704:
  %t240 = getelementptr i8, ptr %head_s12422, i64 1  ; field
  %t241 = load i32, ptr %t240  ; .Status
  %t242 = add i32 0, 101
  %t243 = icmp eq i32 %t241, %t242
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L705, label %L706  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L705:
  ; [sparrow-client.adb:409:19]
  ; RAISE sparrow__client__request_error
  %t246 = getelementptr [30 x i8], ptr @.str47, i64 0, i64 0
  store ptr %t246, ptr @__pending_detail  ; the next raise's message
  %t247 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t248 = inttoptr i64 %t247 to ptr
  store ptr %t248, ptr @__current_exception  ; raise statement
  %t249 = load ptr, ptr @__pending_detail
  store ptr %t249, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L706:
  br label %L702
  ; -- END IF
L702:
  ; [sparrow-client.adb:411:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t251 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t252 = load i8, ptr %t251  ; .Outcome
  %t254 = icmp eq i8 %t252, 0
  br i1 %t254, label %L708, label %L707, !prof !1
L707:
  %t255 = ptrtoint ptr @__exc.constraint_error to i64
  %t256 = inttoptr i64 %t255 to ptr
  store ptr %t256, ptr @__current_exception  ; discriminant check failed
  %t257 = load ptr, ptr @__pending_detail
  store ptr %t257, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L708:
  %t258 = getelementptr i8, ptr %head_s12422, i64 1  ; field
  %t259 = load i32, ptr %t258  ; .Status
  %t260 = add i32 0, 200
  %t261 = icmp sge i32 %t259, %t260
  %t262 = zext i1 %t261 to i8
  %t263 = icmp ne i8 %t262, 0
  br i1 %t263, label %L680, label %L709
L709:
  ; [sparrow-client.adb:412:16]
  ; CALL Consume
  ; apply Consume (procedure)
  %t266 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t267 = load i8, ptr %t266  ; .Outcome
  %t269 = icmp eq i8 %t267, 0
  br i1 %t269, label %L711, label %L710, !prof !1
L710:
  %t270 = ptrtoint ptr @__exc.constraint_error to i64
  %t271 = inttoptr i64 %t270 to ptr
  store ptr %t271, ptr @__current_exception  ; discriminant check failed
  %t272 = load ptr, ptr @__pending_detail
  store ptr %t272, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L711:
  %t273 = getelementptr i8, ptr %head_s12422, i64 1610  ; field
  %t274 = load i32, ptr %t273  ; .Head_Length
  invoke void @sparrow__buffers__consume_s2906297748(ptr %input_s12421, i32 %t274)
          to label %L712 unwind label %L675
L712:
  br label %L688
  ; -- END CASE (L688)
L688:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.145
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.276 = load { ptr, i64, i64 }, ptr %ss.mark.143
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.276)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L678
  ; -- END LOOP (L680)
L680:
  %ss.mark.held.277 = load { ptr, i64, i64 }, ptr %ss.mark.143
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.277)  ; secondary stack master left
  ; [sparrow-client.adb:416:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t279 = getelementptr i8, ptr %answer_s12416, i64 12  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t279)
          to label %L713 unwind label %L675
L713:
  ; [sparrow-client.adb:417:7]
  ; CALL Append
  ; apply Append (procedure)
  %t281 = getelementptr i8, ptr %answer_s12416, i64 12  ; field
  %t283 = getelementptr i8, ptr %input_s12421, i64 0  ; field
  %t284 = load {ptr, ptr}, ptr %t283  ; .Data
  %a.data.285 = extractvalue {ptr, ptr} %t284, 0
  %a.bounds.286 = extractvalue {ptr, ptr} %t284, 1
  %a1.first.addr.287 = getelementptr inbounds i32, ptr %a.bounds.286, i32 0
  %a1.first.288 = load i32, ptr %a1.first.addr.287
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %a.bounds.286, i32 1
  %a1.last.290 = load i32, ptr %a1.last.addr.289
  %t291 = icmp eq ptr %a.data.285, null
  br i1 %t291, label %L714, label %L715, !prof !0
L714:
  %t292 = ptrtoint ptr @__exc.constraint_error to i64
  %t293 = inttoptr i64 %t292 to ptr
  store ptr %t293, ptr @__current_exception  ; access check (null dereference)
  %t294 = load ptr, ptr @__pending_detail
  store ptr %t294, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L715:
  %t295 = add i32 0, 1
  %t297 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t298 = load i8, ptr %t297  ; .Outcome
  %t300 = icmp eq i8 %t298, 0
  br i1 %t300, label %L717, label %L716, !prof !1
L716:
  %t301 = ptrtoint ptr @__exc.constraint_error to i64
  %t302 = inttoptr i64 %t301 to ptr
  store ptr %t302, ptr @__current_exception  ; discriminant check failed
  %t303 = load ptr, ptr @__pending_detail
  store ptr %t303, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L717:
  %t304 = getelementptr i8, ptr %head_s12422, i64 1610  ; field
  %t305 = load i32, ptr %t304  ; .Head_Length
  %t306 = icmp slt i32 %t295, %a1.first.288
  %t307 = icmp sgt i32 %t295, %a1.last.290
  %t308 = or i1 %t306, %t307
  %t309 = icmp slt i32 %t305, %a1.first.288
  %t310 = or i1 %t308, %t309
  %t311 = icmp sgt i32 %t305, %a1.last.290
  %t312 = or i1 %t310, %t311
  %t313 = icmp sle i32 %t295, %t305
  %t314 = and i1 %t312, %t313
  br i1 %t314, label %L718, label %L719, !prof !0
L718:
  %t315 = ptrtoint ptr @__exc.constraint_error to i64
  %t316 = inttoptr i64 %t315 to ptr
  store ptr %t316, ptr @__current_exception  ; slice bound outside array
  %t317 = load ptr, ptr @__pending_detail
  store ptr %t317, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L719:
  %t318 = sub i32 %t295, %a1.first.288
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.285, i32 %t318  ; &A (slice'FIRST)
  %a1.first.addr.321 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t295, ptr %a1.first.addr.321
  %a1.last.addr.322 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t305, ptr %a1.last.addr.322
  %fat.data.323 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.324 = insertvalue {ptr, ptr} %fat.data.323, ptr %a.bounds.slot, 1
  invoke void @sparrow__buffers__append_s3228682939(ptr %t281, {ptr, ptr} %fat.324)
          to label %L720 unwind label %L675
L720:
  ; [sparrow-client.adb:418:7]
  ; ASSIGN .Parsed :=
  %t326 = getelementptr i8, ptr %answer_s12416, i64 33  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t326, ptr %head_s12422, i64 1623, i1 false)
  ; [sparrow-client.adb:419:7]
  ; ASSIGN .Status :=
  %t330 = getelementptr i8, ptr %answer_s12416, i64 4  ; field
  %t332 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t333 = load i8, ptr %t332  ; .Outcome
  %t335 = icmp eq i8 %t333, 0
  br i1 %t335, label %L722, label %L721, !prof !1
L721:
  %t336 = ptrtoint ptr @__exc.constraint_error to i64
  %t337 = inttoptr i64 %t336 to ptr
  store ptr %t337, ptr @__current_exception  ; discriminant check failed
  %t338 = load ptr, ptr @__pending_detail
  store ptr %t338, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L722:
  %t339 = getelementptr i8, ptr %head_s12422, i64 1  ; field
  %t340 = load i32, ptr %t339  ; .Status
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t340, ptr %t330  ; assignment
  ; [sparrow-client.adb:420:7]
  ; ASSIGN .Version :=
  %t342 = getelementptr i8, ptr %answer_s12416, i64 8  ; field
  %t343 = add i32 0, 10
  %t345 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t346 = load i8, ptr %t345  ; .Outcome
  %t348 = icmp eq i8 %t346, 0
  br i1 %t348, label %L724, label %L723, !prof !1
L723:
  %t349 = ptrtoint ptr @__exc.constraint_error to i64
  %t350 = inttoptr i64 %t349 to ptr
  store ptr %t350, ptr @__current_exception  ; discriminant check failed
  %t351 = load ptr, ptr @__pending_detail
  store ptr %t351, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L724:
  %t352 = getelementptr i8, ptr %head_s12422, i64 5  ; field
  %t353 = load i32, ptr %t352  ; .Minor_Version
  %t355 = add nsw i32 %t343, %t353  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t355, ptr %t342  ; assignment
  ; [sparrow-client.adb:421:7]
  ; CALL Consume
  ; apply Consume (procedure)
  %t358 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t359 = load i8, ptr %t358  ; .Outcome
  %t361 = icmp eq i8 %t359, 0
  br i1 %t361, label %L726, label %L725, !prof !1
L725:
  %t362 = ptrtoint ptr @__exc.constraint_error to i64
  %t363 = inttoptr i64 %t362 to ptr
  store ptr %t363, ptr @__current_exception  ; discriminant check failed
  %t364 = load ptr, ptr @__pending_detail
  store ptr %t364, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L726:
  %t365 = getelementptr i8, ptr %head_s12422, i64 1610  ; field
  %t366 = load i32, ptr %t365  ; .Head_Length
  invoke void @sparrow__buffers__consume_s2906297748(ptr %input_s12421, i32 %t366)
          to label %L727 unwind label %L675
L727:
  ; [sparrow-client.adb:423:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t368 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t369 = load i8, ptr %t368  ; .Outcome
  %t371 = icmp eq i8 %t369, 0
  br i1 %t371, label %L729, label %L728, !prof !1
L728:
  %t372 = ptrtoint ptr @__exc.constraint_error to i64
  %t373 = inttoptr i64 %t372 to ptr
  store ptr %t373, ptr @__current_exception  ; discriminant check failed
  %t374 = load ptr, ptr @__pending_detail
  store ptr %t374, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L729:
  %t375 = getelementptr i8, ptr %head_s12422, i64 1614  ; field
  %t376 = load i8, ptr %t375  ; .Framing
  ; -- dispatch 4 alternative(s): 4 switch entry(s), 0 range compare(s)
  switch i8 %t376, label %L730 [ i8 0, label %L731 i8 1, label %L732 i8 3, label %L733 i8 2, label %L734 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L731)
L731:
  br label %L730
  ; -- alternative #2 body (L732)
L732:
  ; [sparrow-client.adb:428:13]
  ; IF statement
  ; -- evaluate condition
  %t378 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t379 = load i8, ptr %t378  ; .Outcome
  %t381 = icmp eq i8 %t379, 0
  br i1 %t381, label %L737, label %L736, !prof !1
L736:
  %t382 = ptrtoint ptr @__exc.constraint_error to i64
  %t383 = inttoptr i64 %t382 to ptr
  store ptr %t383, ptr @__current_exception  ; discriminant check failed
  %t384 = load ptr, ptr @__pending_detail
  store ptr %t384, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L737:
  %t385 = getelementptr i8, ptr %head_s12422, i64 1615  ; field
  %t386 = load i64, ptr %t385  ; .Body_Length
  ; apply Body_Size (type conversion)
  %t388 = getelementptr i8, ptr %using_s12418, i64 8  ; field
  %t389 = load i32, ptr %t388  ; .Max_Response
  ; bound check omitted: the operands confine the value to Long
  %t390 = sext i32 %t389 to i64
  %t391 = icmp sgt i64 %t386, %t390
  %t392 = zext i1 %t391 to i8
  %t393 = icmp ne i8 %t392, 0
  br i1 %t393, label %L738, label %L739  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L738:
  ; [sparrow-client.adb:429:16]
  ; CALL Too_Large
  ; apply Too_Large (procedure)
  invoke void @too_large_s12423(ptr %__frame_base)
          to label %L740 unwind label %L675
L740:
  br label %L735
L739:
  br label %L735
  ; -- END IF
L735:
  ; [sparrow-client.adb:431:13]
  ; LOOP (anonymous)
  %iteration.mark.394 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L741
  ; -- loop header (L741)
L741:
  ; -- WHILE condition
  %t396 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t397 = load i32, ptr %t396  ; .Length
  ; apply NATURAL (type conversion)
  %t399 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t400 = load i8, ptr %t399  ; .Outcome
  %t402 = icmp eq i8 %t400, 0
  br i1 %t402, label %L745, label %L744, !prof !1
L744:
  %t403 = ptrtoint ptr @__exc.constraint_error to i64
  %t404 = inttoptr i64 %t403 to ptr
  store ptr %t404, ptr @__current_exception  ; discriminant check failed
  %t405 = load ptr, ptr @__pending_detail
  store ptr %t405, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L745:
  %t406 = getelementptr i8, ptr %head_s12422, i64 1615  ; field
  %t407 = load i64, ptr %t406  ; .Body_Length
  %t410 = sext i32 0 to i64
  %t411 = sext i32 2147483647 to i64
  %t412 = icmp sge i64 %t407, %t410
  %t413 = icmp sle i64 %t407, %t411
  %t414 = and i1 %t412, %t413
  br i1 %t414, label %L747, label %L746, !prof !1
L746:
  %t415 = ptrtoint ptr @__exc.constraint_error to i64
  %t416 = inttoptr i64 %t415 to ptr
  store ptr %t416, ptr @__current_exception  ; bound check
  %t417 = load ptr, ptr @__pending_detail
  store ptr %t417, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L747:
  %t418 = trunc i64 %t407 to i32
  %t419 = icmp slt i32 %t397, %t418
  %t420 = zext i1 %t419 to i8
  %t421 = icmp ne i8 %t420, 0
  br i1 %t421, label %L742, label %L743  ; WHILE cond -> body/exit
  ; -- loop body (L742)
L742:
  ; [sparrow-client.adb:432:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Read_More (function)
  %t424 = load i64, ptr %deadline_s12419
  %t425 = invoke i8 @sparrow__client__read_more_s3263147991(ptr %link_s12420, ptr %input_s12421, i64 %t424)
          to label %L749 unwind label %L675
L749:
  %t427 = icmp ne i8 %t425, 0
  %t428 = xor i1 %t427, 1
  %t426 = zext i1 %t428 to i8
  %t429 = icmp ne i8 %t426, 0
  br i1 %t429, label %L750, label %L751  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L750:
  ; [sparrow-client.adb:433:19]
  ; RAISE sparrow__client__request_error
  %t430 = getelementptr [34 x i8], ptr @.str48, i64 0, i64 0
  store ptr %t430, ptr @__pending_detail  ; the next raise's message
  %t431 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t432 = inttoptr i64 %t431 to ptr
  store ptr %t432, ptr @__current_exception  ; raise statement
  %t433 = load ptr, ptr @__pending_detail
  store ptr %t433, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L751:
  br label %L748
  ; -- END IF
L748:
  ; -- back to loop header
  br label %L741
  ; -- END LOOP (L743)
L743:
  ; [sparrow-client.adb:436:13]
  ; CALL Append
  ; apply Append (procedure)
  %t435 = getelementptr i8, ptr %answer_s12416, i64 1656  ; field
  %t437 = getelementptr i8, ptr %input_s12421, i64 0  ; field
  %t438 = load {ptr, ptr}, ptr %t437  ; .Data
  %a.data.439 = extractvalue {ptr, ptr} %t438, 0
  %a.bounds.440 = extractvalue {ptr, ptr} %t438, 1
  %a1.first.addr.441 = getelementptr inbounds i32, ptr %a.bounds.440, i32 0
  %a1.first.442 = load i32, ptr %a1.first.addr.441
  %a1.last.addr.443 = getelementptr inbounds i32, ptr %a.bounds.440, i32 1
  %a1.last.444 = load i32, ptr %a1.last.addr.443
  %t445 = icmp eq ptr %a.data.439, null
  br i1 %t445, label %L752, label %L753, !prof !0
L752:
  %t446 = ptrtoint ptr @__exc.constraint_error to i64
  %t447 = inttoptr i64 %t446 to ptr
  store ptr %t447, ptr @__current_exception  ; access check (null dereference)
  %t448 = load ptr, ptr @__pending_detail
  store ptr %t448, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L753:
  %t449 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t451 = getelementptr i8, ptr %head_s12422, i64 0  ; field
  %t452 = load i8, ptr %t451  ; .Outcome
  %t454 = icmp eq i8 %t452, 0
  br i1 %t454, label %L755, label %L754, !prof !1
L754:
  %t455 = ptrtoint ptr @__exc.constraint_error to i64
  %t456 = inttoptr i64 %t455 to ptr
  store ptr %t456, ptr @__current_exception  ; discriminant check failed
  %t457 = load ptr, ptr @__pending_detail
  store ptr %t457, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L755:
  %t458 = getelementptr i8, ptr %head_s12422, i64 1615  ; field
  %t459 = load i64, ptr %t458  ; .Body_Length
  %t462 = sext i32 0 to i64
  %t463 = sext i32 2147483647 to i64
  %t464 = icmp sge i64 %t459, %t462
  %t465 = icmp sle i64 %t459, %t463
  %t466 = and i1 %t464, %t465
  br i1 %t466, label %L757, label %L756, !prof !1
L756:
  %t467 = ptrtoint ptr @__exc.constraint_error to i64
  %t468 = inttoptr i64 %t467 to ptr
  store ptr %t468, ptr @__current_exception  ; bound check
  %t469 = load ptr, ptr @__pending_detail
  store ptr %t469, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L757:
  %t470 = trunc i64 %t459 to i32
  %t471 = icmp slt i32 %t449, %a1.first.442
  %t472 = icmp sgt i32 %t449, %a1.last.444
  %t473 = or i1 %t471, %t472
  %t474 = icmp slt i32 %t470, %a1.first.442
  %t475 = or i1 %t473, %t474
  %t476 = icmp sgt i32 %t470, %a1.last.444
  %t477 = or i1 %t475, %t476
  %t478 = icmp sle i32 %t449, %t470
  %t479 = and i1 %t477, %t478
  br i1 %t479, label %L758, label %L759, !prof !0
L758:
  %t480 = ptrtoint ptr @__exc.constraint_error to i64
  %t481 = inttoptr i64 %t480 to ptr
  store ptr %t481, ptr @__current_exception  ; slice bound outside array
  %t482 = load ptr, ptr @__pending_detail
  store ptr %t482, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L759:
  %t483 = sub i32 %t449, %a1.first.442
  %slice.data.484 = getelementptr inbounds [1 x i8], ptr %a.data.439, i32 %t483  ; &A (slice'FIRST)
  %a1.first.addr.486 = getelementptr inbounds i32, ptr %a.bounds.slot.485, i32 0
  store i32 %t449, ptr %a1.first.addr.486
  %a1.last.addr.487 = getelementptr inbounds i32, ptr %a.bounds.slot.485, i32 1
  store i32 %t470, ptr %a1.last.addr.487
  %fat.data.488 = insertvalue {ptr, ptr} undef, ptr %slice.data.484, 0
  %fat.489 = insertvalue {ptr, ptr} %fat.data.488, ptr %a.bounds.slot.485, 1
  invoke void @sparrow__buffers__append_s3228682939(ptr %t435, {ptr, ptr} %fat.489)
          to label %L760 unwind label %L675
L760:
  br label %L730
  ; -- alternative #3 body (L733)
L733:
  ; [sparrow-client.adb:439:13]
  ; LOOP (anonymous)
  %iteration.mark.490 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L761
  ; -- loop header (L761)
L761:
  br label %L762
  ; -- loop body (L762)
L762:
  ; [sparrow-client.adb:440:16]
  ; IF statement
  ; -- evaluate condition
  %t492 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t493 = load i32, ptr %t492  ; .Length
  %t495 = getelementptr i8, ptr %using_s12418, i64 8  ; field
  %t496 = load i32, ptr %t495  ; .Max_Response
  %t497 = icmp sgt i32 %t493, %t496
  %t498 = zext i1 %t497 to i8
  %t499 = icmp ne i8 %t498, 0
  br i1 %t499, label %L765, label %L766  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L765:
  ; [sparrow-client.adb:441:19]
  ; CALL Too_Large
  ; apply Too_Large (procedure)
  invoke void @too_large_s12423(ptr %__frame_base)
          to label %L767 unwind label %L675
L767:
  br label %L764
L766:
  br label %L764
  ; -- END IF
L764:
  ; [sparrow-client.adb:443:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  ; apply Read_More (function)
  %t502 = load i64, ptr %deadline_s12419
  %t503 = invoke i8 @sparrow__client__read_more_s3263147991(ptr %link_s12420, ptr %input_s12421, i64 %t502)
          to label %L768 unwind label %L675
L768:
  %t505 = icmp ne i8 %t503, 0
  %t506 = xor i1 %t505, 1
  %t504 = zext i1 %t506 to i8
  %t507 = icmp ne i8 %t504, 0
  br i1 %t507, label %L763, label %L769
L769:
  ; -- back to loop header
  br label %L761
  ; -- END LOOP (L763)
L763:
  ; [sparrow-client.adb:445:13]
  ; IF statement
  ; -- evaluate condition
  %t509 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t510 = load i32, ptr %t509  ; .Length
  %t512 = getelementptr i8, ptr %using_s12418, i64 8  ; field
  %t513 = load i32, ptr %t512  ; .Max_Response
  %t514 = icmp sgt i32 %t510, %t513
  %t515 = zext i1 %t514 to i8
  %t516 = icmp ne i8 %t515, 0
  br i1 %t516, label %L771, label %L772  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L771:
  ; [sparrow-client.adb:446:16]
  ; CALL Too_Large
  ; apply Too_Large (procedure)
  invoke void @too_large_s12423(ptr %__frame_base)
          to label %L773 unwind label %L675
L773:
  br label %L770
L772:
  br label %L770
  ; -- END IF
L770:
  ; [sparrow-client.adb:448:13]
  ; CALL Append
  ; apply Append (procedure)
  %t518 = getelementptr i8, ptr %answer_s12416, i64 1656  ; field
  ; apply Content (function)
  %t520 = invoke {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %input_s12421)
          to label %L774 unwind label %L675
L774:
  invoke void @sparrow__buffers__append_s3228682939(ptr %t518, {ptr, ptr} %t520)
          to label %L775 unwind label %L675
L775:
  br label %L730
  ; -- alternative #4 body (L734)
L734:
  ; [sparrow-client.adb:451:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.522 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.522, ptr %ss.mark.521
  ; [sparrow-client.adb:453:16]
  ; CONST Framing : i32
  ; apply NATURAL (type conversion)
  %t524 = add i32 0, 8
  ; apply Long (type conversion)
  %t526 = getelementptr i8, ptr %using_s12418, i64 8  ; field
  %t527 = load i32, ptr %t526  ; .Max_Response
  ; bound check omitted: the operands confine the value to Long
  %t528 = sext i32 %t527 to i64
  %t530 = sext i32 %t524 to i64
  %t531 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t530, i64 %t528)
  %t532 = extractvalue {i64, i1} %t531, 0
  %t533 = extractvalue {i64, i1} %t531, 1
  br i1 %t533, label %L776, label %L777, !prof !0
L776:
  %t534 = ptrtoint ptr @__exc.constraint_error to i64
  %t535 = inttoptr i64 %t534 to ptr
  store ptr %t535, ptr @__current_exception  ; arithmetic overflow
  %t536 = load ptr, ptr @__pending_detail
  store ptr %t536, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L777:
  %t537 = add i32 0, 65536
  %t539 = sext i32 %t537 to i64
  %t540 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t532, i64 %t539)
  %t541 = extractvalue {i64, i1} %t540, 0
  %t542 = extractvalue {i64, i1} %t540, 1
  br i1 %t542, label %L778, label %L779, !prof !0
L778:
  %t543 = ptrtoint ptr @__exc.constraint_error to i64
  %t544 = inttoptr i64 %t543 to ptr
  store ptr %t544, ptr @__current_exception  ; arithmetic overflow
  %t545 = load ptr, ptr @__pending_detail
  store ptr %t545, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L779:
  ; apply Long (type conversion)
  %t546 = add i32 0, 2147483647  ; Last'LAST
  ; bound check omitted: the operands confine the value to Long
  %t547 = sext i32 %t546 to i64
  %t548 = icmp slt i64 %t541, %t547
  %t523 = select i1 %t548, i64 %t541, i64 %t547  ; 'MIN
  %t551 = sext i32 0 to i64
  %t552 = sext i32 2147483647 to i64
  %t553 = icmp sge i64 %t523, %t551
  %t554 = icmp sle i64 %t523, %t552
  %t555 = and i1 %t553, %t554
  br i1 %t555, label %L781, label %L780, !prof !1
L780:
  %t556 = ptrtoint ptr @__exc.constraint_error to i64
  %t557 = inttoptr i64 %t556 to ptr
  store ptr %t557, ptr @__current_exception  ; bound check
  %t558 = load ptr, ptr @__pending_detail
  store ptr %t558, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L781:
  %t559 = trunc i64 %t523 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t559, ptr %framing_s12424
  ; [sparrow-client.adb:456:16]
  ; VAR Chunks : ptr
  ; apply New_Decoder (function)
  ; apply Body_Size (type conversion)
  %t562 = getelementptr i8, ptr %using_s12418, i64 8  ; field
  %t563 = load i32, ptr %t562  ; .Max_Response
  ; bound check omitted: the operands confine the value to Long
  %t564 = sext i32 %t563 to i64
  %t565 = load i32, ptr %framing_s12424, !range !8
  %t566 = invoke i272 @sparrow__chunked__new_decoder_s4267621592(i64 %t564, i32 %t565)
          to label %L782 unwind label %L675
L782:
  store i272 %t566, ptr %t567, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %chunks_s12425, ptr %t567, i64 34, i1 false)
  ; [sparrow-client.adb:457:16]
  ; VAR Consumed : i32
  ; [sparrow-client.adb:458:16]
  ; VAR Part : ptr
  %t569 = getelementptr i8, ptr %part_s12427, i64 0
  call void @llvm.memset.p0.i64(ptr %t569, i8 0, i64 8, i1 false)  ; cleared
  %t570 = getelementptr i8, ptr %part_s12427, i64 0
  %t571 = add i32 0, 1
  %t574 = icmp sge i32 %t571, 1
  %t575 = icmp sle i32 %t571, 2147483647
  %t576 = and i1 %t574, %t575
  br i1 %t576, label %L784, label %L783, !prof !1
L783:
  %t577 = ptrtoint ptr @__exc.constraint_error to i64
  %t578 = inttoptr i64 %t577 to ptr
  store ptr %t578, ptr @__current_exception  ; bound check
  %t579 = load ptr, ptr @__pending_detail
  store ptr %t579, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L784:
  %t580 = getelementptr i8, ptr %t570, i64 0  ; First default
  store i32 %t571, ptr %t580
  %t581 = add i32 0, 0
  %t584 = icmp sge i32 %t581, 0
  %t585 = icmp sle i32 %t581, 2147483647
  %t586 = and i1 %t584, %t585
  br i1 %t586, label %L786, label %L785, !prof !1
L785:
  %t587 = ptrtoint ptr @__exc.constraint_error to i64
  %t588 = inttoptr i64 %t587 to ptr
  store ptr %t588, ptr @__current_exception  ; bound check
  %t589 = load ptr, ptr @__pending_detail
  store ptr %t589, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L786:
  %t590 = getelementptr i8, ptr %t570, i64 4  ; Last default
  store i32 %t581, ptr %t590
  ; [sparrow-client.adb:460:16]
  ; LOOP (anonymous)
  %iteration.mark.591 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L787
  ; -- loop header (L787)
L787:
  %ss.mark.entry.593 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.593, ptr %ss.mark.592
  br label %L788
  ; -- loop body (L788)
L788:
  %ss.mark.entry.595 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.595, ptr %ss.mark.594
  ; [sparrow-client.adb:461:19]
  ; LOOP (anonymous)
  %iteration.mark.596 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L790
  ; -- loop header (L790)
L790:
  %ss.mark.entry.598 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.598, ptr %ss.mark.597
  ; -- WHILE condition
  %t600 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t601 = load i32, ptr %t600  ; .Length
  %t602 = add i32 0, 0
  %t603 = icmp sgt i32 %t601, %t602
  %t604 = zext i1 %t603 to i8
  %t605 = icmp ne i8 %t604, 0
  br label %Landthen_check795
Landthen_check795:
  br i1 %t605, label %Landthen_right793, label %Landthen_done794
Landthen_right793:
  %t607 = getelementptr i8, ptr %chunks_s12425, i64 0  ; field
  %t608 = load i8, ptr %t607  ; .State
  store i1 true, ptr %t609
  %t611 = icmp eq i8 %t608, 11
  %t612 = xor i1 %t611, 1
  %t613 = load i1, ptr %t609
  %t614 = and i1 %t613, %t612
  store i1 %t614, ptr %t609
  %t615 = load i1, ptr %t609
  br i1 %t615, label %L797, label %L796  ; try the next choice while none has matched
L797:
  %t617 = icmp eq i8 %t608, 12
  %t618 = xor i1 %t617, 1
  %t619 = load i1, ptr %t609
  %t620 = and i1 %t619, %t618
  store i1 %t620, ptr %t609
  br label %L796
L796:
  %t621 = load i1, ptr %t609
  %t622 = xor i1 %t621, 1
  %t623 = xor i1 %t622, 1
  %t624 = zext i1 %t623 to i8
  %t625 = icmp ne i8 %t624, 0
  br label %Landthen_merge798
Landthen_merge798:
  br label %Landthen_done794
Landthen_done794:
  %t626 = phi i1 [ false, %Landthen_check795 ], [ %t625, %Landthen_merge798 ]
  %t627 = zext i1 %t626 to i8
  %t628 = icmp ne i8 %t627, 0
  br i1 %t628, label %L791, label %L792  ; WHILE cond -> body/exit
  ; -- loop body (L791)
L791:
  %ss.mark.entry.630 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.630, ptr %ss.mark.629
  ; [sparrow-client.adb:462:22]
  ; CALL Decode
  ; apply Decode (procedure)
  %t633 = getelementptr i8, ptr %input_s12421, i64 0  ; field
  %t634 = load {ptr, ptr}, ptr %t633  ; .Data
  %a.data.635 = extractvalue {ptr, ptr} %t634, 0
  %a.bounds.636 = extractvalue {ptr, ptr} %t634, 1
  %a1.first.addr.637 = getelementptr inbounds i32, ptr %a.bounds.636, i32 0
  %a1.first.638 = load i32, ptr %a1.first.addr.637
  %a1.last.addr.639 = getelementptr inbounds i32, ptr %a.bounds.636, i32 1
  %a1.last.640 = load i32, ptr %a1.last.addr.639
  %t641 = icmp eq ptr %a.data.635, null
  br i1 %t641, label %L799, label %L800, !prof !0
L799:
  %t642 = ptrtoint ptr @__exc.constraint_error to i64
  %t643 = inttoptr i64 %t642 to ptr
  store ptr %t643, ptr @__current_exception  ; access check (null dereference)
  %t644 = load ptr, ptr @__pending_detail
  store ptr %t644, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L800:
  %t645 = add i32 0, 1
  %t647 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t648 = load i32, ptr %t647  ; .Length
  %t649 = icmp slt i32 %t645, %a1.first.638
  %t650 = icmp sgt i32 %t645, %a1.last.640
  %t651 = or i1 %t649, %t650
  %t652 = icmp slt i32 %t648, %a1.first.638
  %t653 = or i1 %t651, %t652
  %t654 = icmp sgt i32 %t648, %a1.last.640
  %t655 = or i1 %t653, %t654
  %t656 = icmp sle i32 %t645, %t648
  %t657 = and i1 %t655, %t656
  br i1 %t657, label %L801, label %L802, !prof !0
L801:
  %t658 = ptrtoint ptr @__exc.constraint_error to i64
  %t659 = inttoptr i64 %t658 to ptr
  store ptr %t659, ptr @__current_exception  ; slice bound outside array
  %t660 = load ptr, ptr @__pending_detail
  store ptr %t660, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L802:
  %t661 = sub i32 %t645, %a1.first.638
  %slice.data.662 = getelementptr inbounds [1 x i8], ptr %a.data.635, i32 %t661  ; &A (slice'FIRST)
  %a1.first.addr.664 = getelementptr inbounds i32, ptr %a.bounds.slot.663, i32 0
  store i32 %t645, ptr %a1.first.addr.664
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.slot.663, i32 1
  store i32 %t648, ptr %a1.last.addr.665
  %fat.data.666 = insertvalue {ptr, ptr} undef, ptr %slice.data.662, 0
  %fat.667 = insertvalue {ptr, ptr} %fat.data.666, ptr %a.bounds.slot.663, 1
  %t670 = load i32, ptr %consumed_s12426
  store i32 %t670, ptr %t669  ; copy-in
  invoke void @sparrow__chunked__decode_s2643381909(ptr %chunks_s12425, {ptr, ptr} %fat.667, ptr %t669, ptr %part_s12427)
          to label %L803 unwind label %L675
L803:
  %t672 = load i32, ptr %t669  ; copy-out
  %t675 = icmp sge i32 %t672, 0
  %t676 = icmp sle i32 %t672, 2147483647
  %t677 = and i1 %t675, %t676
  br i1 %t677, label %L805, label %L804, !prof !1
L804:
  %t678 = ptrtoint ptr @__exc.constraint_error to i64
  %t679 = inttoptr i64 %t678 to ptr
  store ptr %t679, ptr @__current_exception  ; bound check
  %t680 = load ptr, ptr @__pending_detail
  store ptr %t680, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L805:
  store i32 %t672, ptr %consumed_s12426  ; OUT param copy-back
  ; [sparrow-client.adb:463:22]
  ; CALL Append
  ; apply Append (procedure)
  %t682 = getelementptr i8, ptr %answer_s12416, i64 1656  ; field
  ; apply Slice (function)
  %t684 = getelementptr i8, ptr %input_s12421, i64 0  ; field
  %t685 = load {ptr, ptr}, ptr %t684  ; .Data
  %a.data.686 = extractvalue {ptr, ptr} %t685, 0
  %a.bounds.687 = extractvalue {ptr, ptr} %t685, 1
  %a1.first.addr.688 = getelementptr inbounds i32, ptr %a.bounds.687, i32 0
  %a1.first.689 = load i32, ptr %a1.first.addr.688
  %a1.last.addr.690 = getelementptr inbounds i32, ptr %a.bounds.687, i32 1
  %a1.last.691 = load i32, ptr %a1.last.addr.690
  %t692 = icmp eq ptr %a.data.686, null
  br i1 %t692, label %L806, label %L807, !prof !0
L806:
  %t693 = ptrtoint ptr @__exc.constraint_error to i64
  %t694 = inttoptr i64 %t693 to ptr
  store ptr %t694, ptr @__current_exception  ; access check (null dereference)
  %t695 = load ptr, ptr @__pending_detail
  store ptr %t695, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L807:
  %t696 = add i32 0, 1
  %t698 = getelementptr i8, ptr %input_s12421, i64 16  ; field
  %t699 = load i32, ptr %t698  ; .Length
  %t700 = icmp slt i32 %t696, %a1.first.689
  %t701 = icmp sgt i32 %t696, %a1.last.691
  %t702 = or i1 %t700, %t701
  %t703 = icmp slt i32 %t699, %a1.first.689
  %t704 = or i1 %t702, %t703
  %t705 = icmp sgt i32 %t699, %a1.last.691
  %t706 = or i1 %t704, %t705
  %t707 = icmp sle i32 %t696, %t699
  %t708 = and i1 %t706, %t707
  br i1 %t708, label %L808, label %L809, !prof !0
L808:
  %t709 = ptrtoint ptr @__exc.constraint_error to i64
  %t710 = inttoptr i64 %t709 to ptr
  store ptr %t710, ptr @__current_exception  ; slice bound outside array
  %t711 = load ptr, ptr @__pending_detail
  store ptr %t711, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L809:
  %t712 = sub i32 %t696, %a1.first.689
  %slice.data.713 = getelementptr inbounds [1 x i8], ptr %a.data.686, i32 %t712  ; &A (slice'FIRST)
  %a1.first.addr.715 = getelementptr inbounds i32, ptr %a.bounds.slot.714, i32 0
  store i32 %t696, ptr %a1.first.addr.715
  %a1.last.addr.716 = getelementptr inbounds i32, ptr %a.bounds.slot.714, i32 1
  store i32 %t699, ptr %a1.last.addr.716
  %fat.data.717 = insertvalue {ptr, ptr} undef, ptr %slice.data.713, 0
  %fat.718 = insertvalue {ptr, ptr} %fat.data.717, ptr %a.bounds.slot.714, 1
  %t720 = invoke {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %fat.718, ptr %part_s12427)
          to label %L810 unwind label %L675
L810:
  invoke void @sparrow__buffers__append_s3228682939(ptr %t682, {ptr, ptr} %t720)
          to label %L811 unwind label %L675
L811:
  ; [sparrow-client.adb:464:22]
  ; CALL Consume
  ; apply Consume (procedure)
  %t722 = load i32, ptr %consumed_s12426
  invoke void @sparrow__buffers__consume_s2906297748(ptr %input_s12421, i32 %t722)
          to label %L812 unwind label %L675
L812:
  %ss.mark.held.723 = load { ptr, i64, i64 }, ptr %ss.mark.629
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.723)  ; secondary stack master left
  %ss.mark.held.724 = load { ptr, i64, i64 }, ptr %ss.mark.597
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.724)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L790
  ; -- END LOOP (L792)
L792:
  %ss.mark.held.725 = load { ptr, i64, i64 }, ptr %ss.mark.597
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.725)  ; secondary stack master left
  ; [sparrow-client.adb:466:19]
  ; IF statement
  ; -- evaluate condition
  %t727 = getelementptr i8, ptr %chunks_s12425, i64 0  ; field
  %t728 = load i8, ptr %t727  ; .State
  %t730 = icmp eq i8 %t728, 12
  %t731 = zext i1 %t730 to i8
  %t732 = icmp ne i8 %t731, 0
  br i1 %t732, label %L814, label %L815  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L814:
  ; [sparrow-client.adb:467:22]
  ; IF statement
  ; -- evaluate condition
  %t734 = getelementptr i8, ptr %chunks_s12425, i64 33  ; field
  %t735 = load i8, ptr %t734  ; .Too_Large
  %t736 = icmp ne i8 %t735, 0
  br i1 %t736, label %L817, label %L818  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L817:
  ; [sparrow-client.adb:468:25]
  ; CALL Too_Large
  ; apply Too_Large (procedure)
  invoke void @too_large_s12423(ptr %__frame_base)
          to label %L819 unwind label %L675
L819:
  br label %L816
L818:
  br label %L816
  ; -- END IF
L816:
  ; [sparrow-client.adb:470:22]
  ; RAISE sparrow__client__request_error
  %t737 = getelementptr [42 x i8], ptr @.str49, i64 0, i64 0
  store ptr %t737, ptr @__pending_detail  ; the next raise's message
  %t738 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t739 = inttoptr i64 %t738 to ptr
  store ptr %t739, ptr @__current_exception  ; raise statement
  %t740 = load ptr, ptr @__pending_detail
  store ptr %t740, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L815:
  br label %L813
  ; -- END IF
L813:
  ; [sparrow-client.adb:472:19]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t742 = getelementptr i8, ptr %chunks_s12425, i64 0  ; field
  %t743 = load i8, ptr %t742  ; .State
  %t745 = icmp eq i8 %t743, 11
  %t746 = zext i1 %t745 to i8
  %t747 = icmp ne i8 %t746, 0
  br i1 %t747, label %L789, label %L820
L820:
  ; [sparrow-client.adb:473:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Read_More (function)
  %t750 = load i64, ptr %deadline_s12419
  %t751 = invoke i8 @sparrow__client__read_more_s3263147991(ptr %link_s12420, ptr %input_s12421, i64 %t750)
          to label %L822 unwind label %L675
L822:
  %t753 = icmp ne i8 %t751, 0
  %t754 = xor i1 %t753, 1
  %t752 = zext i1 %t754 to i8
  %t755 = icmp ne i8 %t752, 0
  br i1 %t755, label %L823, label %L824  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L823:
  ; [sparrow-client.adb:474:22]
  ; RAISE sparrow__client__request_error
  %t756 = getelementptr [34 x i8], ptr @.str50, i64 0, i64 0
  store ptr %t756, ptr @__pending_detail  ; the next raise's message
  %t757 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t758 = inttoptr i64 %t757 to ptr
  store ptr %t758, ptr @__current_exception  ; raise statement
  %t759 = load ptr, ptr @__pending_detail
  store ptr %t759, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L674
L824:
  br label %L821
  ; -- END IF
L821:
  %ss.mark.held.760 = load { ptr, i64, i64 }, ptr %ss.mark.594
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.760)  ; secondary stack master left
  %ss.mark.held.761 = load { ptr, i64, i64 }, ptr %ss.mark.592
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.761)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L787
  ; -- END LOOP (L789)
L789:
  %ss.mark.held.762 = load { ptr, i64, i64 }, ptr %ss.mark.592
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.762)  ; secondary stack master left
  %ss.mark.held.763 = load { ptr, i64, i64 }, ptr %ss.mark.521
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.763)  ; secondary stack master left
  br label %L730
  ; -- END CASE (L730)
L730:
  ; [sparrow-client.adb:480:7]
  ; IF statement
  ; -- evaluate condition
  %t765 = getelementptr i8, ptr %answer_s12416, i64 1656  ; field
  %t766 = getelementptr i8, ptr %t765, i64 20  ; field
  %t767 = load i8, ptr %t766  ; .Overflowed
  %t768 = icmp ne i8 %t767, 0
  br i1 %t768, label %L826, label %L827  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L826:
  ; [sparrow-client.adb:481:10]
  ; CALL Too_Large
  ; apply Too_Large (procedure)
  invoke void @too_large_s12423(ptr %__frame_base)
          to label %L828 unwind label %L675
L828:
  br label %L825
L827:
  br label %L825
  ; -- END IF
L825:
  ; [sparrow-client.adb:483:7]
  ; CALL Free
  ; apply Free (procedure)
  invoke void @sparrow__buffers__free_s2642611327(ptr %input_s12421)
          to label %L829 unwind label %L675
L829:
  ; [sparrow-client.adb:484:7]
  ; CALL Close
  ; apply Close (procedure)
  invoke void @sparrow__client__close_s3951794161(ptr %link_s12420)
          to label %L830 unwind label %L675
L830:
  ; -- normal exit: leave the protected frame
  br label %L671
L675:
  %t771 = landingpad { ptr, i32 }
          cleanup
  br label %L674
L673:
  ; -- EXCEPTION handler entry (L673)
  %t772 = call i64 @__ada_current_exception()
  %t773 = ptrtoint ptr @__exc.abort to i64
  %t774 = icmp eq i64 %t772, %t773
  br i1 %t774, label %L831, label %L832, !prof !0
L832:
  call void @__ada_occurrence_capture(ptr %t775)  ; the occurrence this handler handles
  ; [sparrow-client.adb:487:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %input_s12421)
  ; [sparrow-client.adb:488:10]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__client__close_s3951794161(ptr %link_s12420)
  ; [sparrow-client.adb:489:10]
  call void @__ada_reraise_occurrence(ptr %t775)  ; the occurrence its handler handles
  unreachable
L831:
  call void @__ada_reraise()
  unreachable
L671:
  %ss.mark.held.778 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.778)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Too_Large (nested)
  ; [sparrow-client.adb:388:7]
; ============================================================
define internal void @too_large_s12423(ptr %__parent_frame) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L834, label %L833, !prof !1  ; stack extent probe
L833:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L834
L834:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.using_s12418 = load ptr, ptr %t5
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:389:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t8 = getelementptr [26 x i8], ptr @.str51, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd47, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t12 = getelementptr i8, ptr %__frame.using_s12418, i64 8  ; field
  %t13 = load i32, ptr %t12  ; .Max_Response
  ; bound check omitted: the operands confine the value to Long
  %t14 = sext i32 %t13 to i64
  %t15 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t14)
  %t16 = getelementptr [6 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd48, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %a.data.30 = extractvalue {ptr, ptr} %t15, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %fat.18, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %a.data.36 = extractvalue {ptr, ptr} %fat.18, 0
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = sext i32 %a1.first.27 to i64
  %t44 = sext i32 %a1.last.29 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = sext i32 %a1.first.33 to i64
  %t51 = sext i32 %a1.last.35 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = add i64 %t49, %t55
  %t57 = icmp eq i64 %t42, 0
  %t58 = select i1 %t57, i32 %a1.first.27, i32 %a1.first  ; result low (null-left → right's low)
  %t59 = icmp eq i64 %t49, 0
  %t60 = select i1 %t59, i32 %a1.first.33, i32 %t58  ; result low (null-left → right's low)
  %t61 = sext i32 %t60 to i64
  %t62 = add i64 %t61, %t56
  %t63 = sub i64 %t62, 1  ; low + total_len - 1
  %t64 = sext i32 %a1.last.35 to i64
  %t65 = select i1 %t59, i64 %t64, i64 %t63  ; result high (null-left → right's high)
  %t66 = icmp ne i64 %t56, 0
  %t68 = sext i32 2147483647 to i64
  %t69 = icmp sgt i64 %t65, %t68
  %t70 = and i1 %t69, %t66  ; upper-bound check (non-null result)
  br i1 %t70, label %L835, label %L836, !prof !0
L835:
  br label %L837
L837:
  %t71 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t71)  ; catenation result upper bound exceeds index subtype
  unreachable
L836:
  %a.block.bytes = add i64 %t56, 8  ; bounds and elements together
  %a.bounds.73 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.74 = getelementptr i8, ptr %a.bounds.73, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.74, ptr %a.data, i64 %t42, i1 false)
  %t75 = getelementptr i8, ptr %a.data.74, i64 %t42
  call void @llvm.memcpy.p0.p0.i64(ptr %t75, ptr %a.data.30, i64 %t48, i1 false)
  %t76 = add i64 %t42, %t48  ; past operand 2
  %t77 = getelementptr i8, ptr %a.data.74, i64 %t76
  call void @llvm.memcpy.p0.p0.i64(ptr %t77, ptr %a.data.36, i64 %t55, i1 false)
  %t78 = trunc i64 %t65 to i32
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  store i32 %t60, ptr %a1.first.addr.79
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  store i32 %t78, ptr %a1.last.addr.80
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %a.data.74, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr %a.bounds.73, 1
  %t83 = call {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.82)
  call void @__ada_pend_message({ptr, ptr} %t83)
  %t84 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  call void @__ada_raise(i64 %t84)  ; raise statement
  unreachable
}


; ============================================================
; FUNCTION Status
  ; [sparrow-client.adb:494:4]
; ============================================================
define i32 @sparrow__client__status_s3065937977(ptr nonnull readonly nocapture dereferenceable(1677) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12428 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:494:61]
  ; RETURN from Status
  %t6 = getelementptr i8, ptr %this_s12428, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Status
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t7
}


; ============================================================
; FUNCTION Version
  ; [sparrow-client.adb:495:4]
; ============================================================
define i32 @sparrow__client__version_s3065937977(ptr nonnull readonly nocapture dereferenceable(1677) %p0) inlinehint nounwind uwtable {
entry:
  %this_s12429 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:495:62]
  ; RETURN from Version
  %t6 = getelementptr i8, ptr %this_s12429, i64 8  ; field
  %t7 = load i32, ptr %t6  ; .Version
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t7
}


; ============================================================
; FUNCTION Content
  ; [sparrow-client.adb:496:4]
; ============================================================
define {ptr, ptr} @sparrow__client__content_s4030174306(ptr nonnull readonly dereferenceable(1677) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L843, label %L842, !prof !1  ; stack extent probe
L842:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L843
L843:
  %this_s12430 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:496:70]
  ; RETURN from Content
  ; apply Content (function)
  %t6 = getelementptr i8, ptr %this_s12430, i64 1656  ; field
  %t7 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t6)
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
; FUNCTION Header
  ; [sparrow-client.adb:498:4]
; ============================================================
define {ptr, ptr} @sparrow__client__header_s3097689088(ptr nonnull readonly dereferenceable(1677) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12432 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %head_s12433 = alloca {ptr, ptr}
  %value_s12434 = alloca [8 x i8], align 8  ; record type
  %t45 = alloca i64, align 8  ; the result came back as a value
  %found_s12435 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L845, label %L844, !prof !1  ; stack extent probe
L844:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L845
L845:
  %this_s12431 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12432
  ; [sparrow-client.adb:500:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12431, i64 33  ; field
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = load i8, ptr %t7  ; .Outcome
  %t10 = icmp ne i8 %t8, 0
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L847, label %L848  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L847:
  ; [sparrow-client.adb:501:10]
  ; RETURN from Header
  %t13 = getelementptr [0 x i8], ptr @.str53, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd49, 1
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
L848:
  br label %L846
  ; -- END IF
L846:
  ; [sparrow-client.adb:503:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:504:10]
  ; CONST Head : {ptr, ptr}
  ; apply Content (function)
  %t37 = getelementptr i8, ptr %this_s12431, i64 12  ; field
  %t38 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t37)
  store {ptr, ptr} %t38, ptr %head_s12433  ; the object IS the result
  ; [sparrow-client.adb:505:10]
  ; CONST Value : ptr
  ; apply Header_Value (function)
  %t40 = load {ptr, ptr}, ptr %head_s12433
  %t42 = getelementptr i8, ptr %this_s12431, i64 33  ; field
  %t43 = load {ptr, ptr}, ptr %name_s12432
  %t44 = call i64 @sparrow__client_wire__header_value_s2212060567({ptr, ptr} %t40, ptr %t42, {ptr, ptr} %t43)
  store i64 %t44, ptr %t45, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %value_s12434, ptr %t45, i64 8, i1 false)
  ; [sparrow-client.adb:506:10]
  ; CONST Found : {ptr, ptr}
  ; apply Length (function)
  %t48 = call i32 @sparrow__encoding__length_s3860430708(ptr %value_s12434)
  %t52 = icmp slt i32 1, 1
  %t53 = icmp sgt i32 %t48, 2147483647
  %t54 = or i1 %t52, %t53
  %t55 = icmp sle i32 1, %t48
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L849, label %L850, !prof !0
L849:
  br label %L851
L851:
  %t57 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t57)  ; index range not compatible with index subtype
  unreachable
L850:
  ; apply Slice (function)
  %t58 = load {ptr, ptr}, ptr %head_s12433
  %t60 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t58, ptr %value_s12434)
  %t62 = sext i32 1 to i64
  %t63 = sext i32 %t48 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %a.bounds.68 = extractvalue {ptr, ptr} %t60, 1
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
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = sext i32 1 to i64
  %t90 = sext i32 %t48 to i64
  %t91 = sub i64 %t90, %t89
  %t92 = add i64 %t91, 1
  %t93 = icmp sgt i64 %t89, %t90
  %t94 = select i1 %t93, i64 0, i64 %t92
  %t95 = icmp ne i64 %t88, 0
  %t96 = icmp ne i64 %t67, 0
  %t97 = or i1 %t95, %t96
  %t98 = icmp ne i64 %t78, %t94
  %t99 = and i1 %t98, %t97
  br i1 %t99, label %L852, label %L853, !prof !0
L852:
  br label %L851  ; length check failed
L853:
  %a.data.100 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.101 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.101, i32 0
  %a1.first.103 = load i32, ptr %a1.first.addr.102
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.101, i32 1
  %a1.last.105 = load i32, ptr %a1.last.addr.104
  %t106 = sext i32 %a1.first.103 to i64
  %t107 = sext i32 %a1.last.105 to i64
  %t108 = sub i64 %t107, %t106
  %t109 = add i64 %t108, 1
  %t110 = icmp sgt i64 %t106, %t107
  %t111 = select i1 %t110, i64 0, i64 %t109
  %stack.now.112 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.113 = ptrtoint ptr %stack.now.112 to i64
  %frame.reaches = sub i64 %stack.now.addr.113, %t111  ; where this frame reaches
  %stack.floor.115 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.116 = icmp ugt i64 %frame.reaches, %stack.floor.115
  br i1 %stack.fits.116, label %L855, label %L854, !prof !1  ; stack extent probe
L854:
  call void @__ada_stack_check(i64 %t111)  ; storage exhaustion check
  br label %L855
L855:
  %t117 = alloca i8, i64 %t111, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t117)
  call void @llvm.memcpy.p0.p0.i64(ptr %t117, ptr %a.data.100, i64 %t111, i1 false)
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.120
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t48, ptr %a1.last.addr.121
  %fat.data.122 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.123 = insertvalue {ptr, ptr} %fat.data.122, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.123, ptr %found_s12435
  ; [sparrow-client.adb:508:10]
  ; RETURN from Header
  %t124 = load {ptr, ptr}, ptr %found_s12435
  %a.data.125 = extractvalue {ptr, ptr} %t124, 0
  %a.bounds.126 = extractvalue {ptr, ptr} %t124, 1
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
  %t137 = mul i64 %t136, 1
  %a.block.bytes.138 = add i64 %t137, 8  ; bounds and elements together
  %a.bounds.139 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.138)
  %a.data.140 = getelementptr i8, ptr %a.bounds.139, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.139, ptr %a.bounds.126, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.140, ptr %a.data.125, i64 %t137, i1 false)
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %a.data.140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr %a.bounds.139, 1
  ret {ptr, ptr} %fat.142
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-client.adb:512:4]
; ============================================================
define void @sparrow__client__finalize_s2589919862(ptr nonnull noalias dereferenceable(1677) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L857, label %L856, !prof !1  ; stack extent probe
L856:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L857
L857:
  %this_s12436 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-client.adb:513:7]
  ; CALL Free
  ; apply Free (procedure)
  %t6 = getelementptr i8, ptr %this_s12436, i64 12  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t6)
  ; [sparrow-client.adb:514:7]
  ; CALL Free
  ; apply Free (procedure)
  %t8 = getelementptr i8, ptr %this_s12436, i64 1656  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t8)
  ret void
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-client.adb:517:4]
; ============================================================
define void @sparrow__client__send_s2754562025({ptr, ptr} %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(1677) %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, ptr nonnull readonly nocapture dereferenceable(29) %p6) personality ptr @__ada_personality {
entry:
  %__frame_base = alloca i8, i64 512, align 16
  %method_s12437 = alloca {ptr, ptr}
  %url_s12438 = alloca {ptr, ptr}
  %content_s12440 = alloca {ptr, ptr}
  %headers_s12442 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %started_s12444 = alloca i64
  %deadline_s12445 = alloca i64
  %own_trust_s12446 = getelementptr i8, ptr %__frame_base, i64 16  ; Own_Trust in the activation record
  %t16 = alloca [200 x i8]  ; array aggregate
  %lines_s12447 = getelementptr i8, ptr %__frame_base, i64 232  ; Lines in the activation record
  %t38 = alloca i32  ; finalization cursor
  %t40 = alloca ptr
  %verb_s12448 = getelementptr i8, ptr %__frame_base, i64 248  ; Verb in the activation record
  %t45 = alloca ptr  ; anonymous object
  store ptr null, ptr %t45
  %t48 = alloca i32  ; finalization cursor
  %t50 = alloca ptr
  %payload_s12449 = getelementptr i8, ptr %__frame_base, i64 272  ; Payload in the activation record
  %t55 = alloca ptr  ; anonymous object
  store ptr null, ptr %t55
  %t58 = alloca i32  ; finalization cursor
  %t60 = alloca ptr
  %where_s12450 = getelementptr i8, ptr %__frame_base, i64 296  ; Where in the activation record
  %t65 = alloca ptr  ; anonymous object
  store ptr null, ptr %t65
  %first_where_s12451 = getelementptr i8, ptr %__frame_base, i64 400  ; First_Where in the activation record
  %t72 = alloca ptr
  %t86 = alloca [1623 x i8]  ; record aggregate
  %t109 = alloca i8
  %symbol__component_s12484 = alloca ptr  ; the component this iteration names
  %t110 = alloca i64  ; which component the iteration is at
  %t221 = alloca i64  ; copy-in/copy-out temp
  %hop_s12460 = alloca i32  ; loop parameter
  %ss.mark.326 = alloca { ptr, i64, i64 }
  %ss.mark.343 = alloca { ptr, i64, i64 }
  %opened_s12461 = alloca i8, align 4
  %t346 = alloca i8  ; copy-in/copy-out temp
  %t356 = alloca ptr
  %t469 = alloca i1  ; membership choices
  %ss.mark.507 = alloca { ptr, i64, i64 }
  %location_s12462 = alloca {ptr, ptr}
  %t546 = alloca i1  ; whether the elements agree
  %t561 = alloca i32  ; finalization cursor
  %t563 = alloca ptr
  %t570 = alloca ptr  ; anonymous object
  store ptr null, ptr %t570
  %t573 = alloca ptr
  %t585 = alloca ptr
  %t599 = alloca ptr
  %t610 = alloca i32  ; finalization cursor
  %t612 = alloca ptr
  %t617 = alloca i1  ; membership choices
  %t672 = alloca i1  ; whether the elements agree
  %t683 = alloca i32  ; finalization cursor
  %t685 = alloca ptr
  %t692 = alloca ptr  ; anonymous object
  store ptr null, ptr %t692
  %t695 = alloca ptr
  %t707 = alloca ptr
  %t721 = alloca ptr
  %t736 = alloca ptr
  %t753 = alloca [220 x i8]  ; what a bare raise raises again
  %t758 = alloca ptr
  %t774 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L859, label %L858, !prof !1  ; stack extent probe
L858:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L859
L859:
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %method_s12437
  store {ptr, ptr} %p1, ptr %url_s12438
  %answer_s12439 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %content_s12440
  %media_type_s12441 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p4, ptr %media_type_s12441
  store {ptr, ptr} %p5, ptr %headers_s12442
  %using_s12443 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L860
L862:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L861
L860:
  ; [sparrow-client.adb:526:7]
  ; VAR Started : i64
  ; [sparrow-client.adb:527:7]
  ; VAR Deadline : i64
  ; [sparrow-client.adb:528:7]
  ; VAR Own_Trust : ptr
  %t11 = getelementptr i8, ptr %own_trust_s12446, i64 0
  %t13 = getelementptr i8, ptr %t11, i64 0  ; Handle default
  store i64 0, ptr %t13
  %t15 = getelementptr i8, ptr %t11, i64 8  ; Verify default
  store i8 0, ptr %t15
  call void @llvm.memset.p0.i64(ptr %t16, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t19 = icmp ne i32 1, 1
  br i1 %t19, label %L864, label %L865, !prof !0
L864:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  %t21 = inttoptr i64 %t20 to ptr
  store ptr %t21, ptr @__current_exception  ; record component array default does not slide
  %t22 = load ptr, ptr @__pending_detail
  store ptr %t22, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L862
L865:
  %t23 = getelementptr i8, ptr %t11, i64 9  ; Failure default
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %t16, i64 200, i1 false)  ; Failure default memcpy
  %t24 = add i32 0, 0
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 200
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L867, label %L866, !prof !1
L866:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  %t31 = inttoptr i64 %t30 to ptr
  store ptr %t31, ptr @__current_exception  ; bound check
  %t32 = load ptr, ptr @__pending_detail
  store ptr %t32, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L862
L867:
  %t33 = getelementptr i8, ptr %t11, i64 209  ; Failure_Length default
  store i32 %t24, ptr %t33
  ; [sparrow-client.adb:529:7]
  ; CONST Lines : {ptr, ptr}
  ; apply Checked_Headers (function)
  %t36 = load {ptr, ptr}, ptr %headers_s12442
  %t37 = invoke {ptr, ptr} @sparrow__client__checked_headers_s2511072277({ptr, ptr} %t36)
          to label %L868 unwind label %L863
L868:
  store {ptr, ptr} %t37, ptr %lines_s12447  ; the object IS the result
  store i32 0, ptr %t38
  %t39 = call ptr @__ada_master_current()
  store ptr %t39, ptr %t40
  br label %L869
L871:
  %t41 = load ptr, ptr %t40
  call void @__ada_master_unwind(ptr %t41)
  br label %L870
L869:
  ; [sparrow-client.adb:530:7]
  ; VAR Verb : ptr
  ; apply To_Str_Unbound (function)
  %t43 = load {ptr, ptr}, ptr %method_s12437
  %t44 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t43)
          to label %L873 unwind label %L872
L873:
  store ptr %t44, ptr %t45
  store i32 1, ptr %t38
  call void @llvm.memmove.p0.p0.i64(ptr %verb_s12448, ptr %t44, i64 24, i1 false)
  store ptr null, ptr %t45
  store i32 0, ptr %t38
  store i32 1, ptr %t7
  br label %L874
L872:
  %t47 = landingpad { ptr, i32 }
          cleanup
  br label %L871
L870:
  br label %L862  ; reraise into the enclosing frame
L874:
  store i32 0, ptr %t48
  %t49 = call ptr @__ada_master_current()
  store ptr %t49, ptr %t50
  br label %L875
L877:
  %t51 = load ptr, ptr %t50
  call void @__ada_master_unwind(ptr %t51)
  br label %L876
L875:
  ; [sparrow-client.adb:531:7]
  ; VAR Payload : ptr
  ; apply To_Str_Unbound (function)
  %t53 = load {ptr, ptr}, ptr %content_s12440
  %t54 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %t53)
          to label %L879 unwind label %L878
L879:
  store ptr %t54, ptr %t55
  store i32 1, ptr %t48
  call void @llvm.memmove.p0.p0.i64(ptr %payload_s12449, ptr %t54, i64 24, i1 false)
  store ptr null, ptr %t55
  store i32 0, ptr %t48
  store i32 2, ptr %t7
  br label %L880
L878:
  %t57 = landingpad { ptr, i32 }
          cleanup
  br label %L877
L876:
  br label %L862  ; reraise into the enclosing frame
L880:
  store i32 0, ptr %t58
  %t59 = call ptr @__ada_master_current()
  store ptr %t59, ptr %t60
  br label %L881
L883:
  %t61 = load ptr, ptr %t60
  call void @__ada_master_unwind(ptr %t61)
  br label %L882
L881:
  ; [sparrow-client.adb:532:7]
  ; VAR Where : ptr
  ; apply Destination_Of (function)
  %t63 = load {ptr, ptr}, ptr %url_s12438
  %t64 = invoke ptr @sparrow__client__destination_of_s3850629911({ptr, ptr} %t63)
          to label %L885 unwind label %L884
L885:
  store ptr %t64, ptr %t65
  store i32 1, ptr %t58
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12450, ptr %t64, i64 101, i1 false)
  store ptr null, ptr %t65
  store i32 0, ptr %t58
  store i32 3, ptr %t7
  br label %L886
L884:
  %t67 = landingpad { ptr, i32 }
          cleanup
  br label %L883
L882:
  br label %L862  ; reraise into the enclosing frame
L886:
  ; [sparrow-client.adb:533:7]
  ; CONST First_Where : ptr
  call void @llvm.memmove.p0.p0.i64(ptr %first_where_s12451, ptr %where_s12450, i64 101, i1 false)
  invoke void @sparrow__client__destination.adjust(ptr %first_where_s12451)
          to label %L887 unwind label %L863
L887:
  store i32 4, ptr %t7
  store i1 true, ptr @request_s12452.elab  ; Request body elaborated
  store i1 true, ptr @clean_up_s12457.elab  ; Clean_Up body elaborated
  ; -- setup exception handler for statement part
  %t71 = call ptr @__ada_master_current()
  store ptr %t71, ptr %t72
  br label %L889
L891:
  %t73 = load ptr, ptr %t72
  call void @__ada_master_unwind(ptr %t73)
  br label %L890
L889:
  ; -- BEGIN statements (covered by handler)
  ; [sparrow-client.adb:560:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t75 = getelementptr i8, ptr %answer_s12439, i64 12  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t75)
          to label %L893 unwind label %L892
L893:
  ; [sparrow-client.adb:561:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t77 = getelementptr i8, ptr %answer_s12439, i64 1656  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t77)
          to label %L894 unwind label %L892
L894:
  ; [sparrow-client.adb:562:7]
  ; ASSIGN .Status :=
  %t79 = getelementptr i8, ptr %answer_s12439, i64 4  ; field
  %t80 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t80, ptr %t79  ; assignment
  ; [sparrow-client.adb:563:7]
  ; ASSIGN .Version :=
  %t82 = getelementptr i8, ptr %answer_s12439, i64 8  ; field
  %t83 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t83, ptr %t82  ; assignment
  ; [sparrow-client.adb:564:7]
  ; ASSIGN .Parsed :=
  %t85 = getelementptr i8, ptr %answer_s12439, i64 33  ; field
  %t87 = getelementptr i8, ptr %t86, i64 0  ; field
  store i8 1, ptr %t87
  call void @llvm.memmove.p0.p0.i64(ptr %t85, ptr %t86, i64 1623, i1 false)
  ; [sparrow-client.adb:565:7]
  ; IF statement
  ; -- evaluate condition
  %t91 = load {ptr, ptr}, ptr %method_s12437
  %a.bounds = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t97 = sext i32 %a1.first to i64
  %t98 = sext i32 %a1.last to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i32 0, 0
  %t105 = sext i32 %t103 to i64
  %t104 = icmp eq i64 %t102, %t105
  %t106 = zext i1 %t104 to i8
  %t107 = icmp ne i8 %t106, 0
  br label %Lorelse_check898
Lorelse_check898:
  br i1 %t107, label %Lorelse_done897, label %Lorelse_right896
Lorelse_right896:
  ; [sparrow-client.adb:565:37]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t109
  ; [sparrow-client.adb:565:37]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t111 = load {ptr, ptr}, ptr %method_s12437
  %a.data = extractvalue {ptr, ptr} %t111, 0
  %a.bounds.113 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %t118 = sext i32 %a1.first.115 to i64
  %t119 = sext i32 %a1.last.117 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %Symbol.last = sub i64 %t123, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t123, 0
  br i1 %Symbol.none, label %L904, label %L901, !prof !5  ; -> loop.exit / loop.init
L901:
  store i64 0, ptr %t110
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L902
L902:
  %t128 = load i64, ptr %t110
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t128  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12484  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  ; apply Is_Token (function)
  %t131 = load ptr, ptr %symbol__component_s12484  ; renamed address
  %t130 = load i8, ptr %t131
  %t134 = zext i8 %t130 to i32
  %t135 = icmp sge i32 %t134, 0
  %t136 = icmp sle i32 %t134, 255
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L906, label %L905, !prof !1
L905:
  %t138 = ptrtoint ptr @__exc.constraint_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; bound check
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L906:
  %t141 = invoke i8 @sparrow__client__is_token_s3819386617(i8 %t130)
          to label %L907 unwind label %L892
L907:
  %t143 = icmp ne i8 %t141, 0
  %t144 = xor i1 %t143, 1
  %t142 = zext i1 %t144 to i8
  %t145 = icmp ne i8 %t142, 0
  br i1 %t145, label %L909, label %L908  ; the predicate decides / the domain goes on
L909:
  br label %L900
L908:
  br label %L903
L903:
  %t146 = icmp eq i64 %t128, %Symbol.last
  br i1 %t146, label %L904, label %L910  ; -> loop.exit / loop.inc
L910:
  %t147 = add nsw i64 %t128, 1
  store i64 %t147, ptr %t110
  br label %L902
L904:
  br label %L899
  ; -- the predicate decided the value before the domain ran out
L900:
  store i8 1, ptr %t109
  br label %L899
L899:
  %t148 = load i8, ptr %t109
  %t149 = icmp ne i8 %t148, 0
  br label %Lorelse_merge911
Lorelse_merge911:
  br label %Lorelse_done897
Lorelse_done897:
  %t150 = phi i1 [ true, %Lorelse_check898 ], [ %t149, %Lorelse_merge911 ]
  %t151 = zext i1 %t150 to i8
  %t152 = icmp ne i8 %t151, 0
  br i1 %t152, label %L912, label %L913  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L912:
  ; [sparrow-client.adb:566:10]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t153 = getelementptr [14 x i8], ptr @.str54, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd50, 1
  %t156 = load {ptr, ptr}, ptr %method_s12437
  %a.bounds.157 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %a.data.162 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %a.data.168 = extractvalue {ptr, ptr} %t156, 0
  %t169 = sext i32 %a1.first.159 to i64
  %t170 = sext i32 %a1.last.161 to i64
  %t171 = sub i64 %t170, %t169
  %t172 = add i64 %t171, 1
  %t173 = icmp sgt i64 %t169, %t170
  %t174 = select i1 %t173, i64 0, i64 %t172
  %t175 = sext i32 %a1.first.165 to i64
  %t176 = sext i32 %a1.last.167 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t181 = add i64 %t174, %t180
  %t182 = icmp eq i64 %t174, 0
  %t183 = select i1 %t182, i32 %a1.first.165, i32 %a1.first.159  ; result low (null-left → right's low)
  %t184 = sext i32 %t183 to i64
  %t185 = add i64 %t184, %t181
  %t186 = sub i64 %t185, 1  ; low + total_len - 1
  %t187 = sext i32 %a1.last.167 to i64
  %t188 = select i1 %t182, i64 %t187, i64 %t186  ; result high (null-left → right's high)
  %t189 = icmp ne i64 %t181, 0
  %t191 = sext i32 2147483647 to i64
  %t192 = icmp sgt i64 %t188, %t191
  %t193 = and i1 %t192, %t189  ; upper-bound check (non-null result)
  br i1 %t193, label %L914, label %L915, !prof !0
L914:
  %t194 = ptrtoint ptr @__exc.constraint_error to i64
  %t195 = inttoptr i64 %t194 to ptr
  store ptr %t195, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t196 = load ptr, ptr @__pending_detail
  store ptr %t196, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L915:
  %a.block.bytes = add i64 %t181, 8  ; bounds and elements together
  %a.bounds.198 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L916 unwind label %L892
L916:
  %a.data.199 = getelementptr i8, ptr %a.bounds.198, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.199, ptr %a.data.162, i64 %t174, i1 false)
  %t200 = getelementptr i8, ptr %a.data.199, i64 %t174
  call void @llvm.memcpy.p0.p0.i64(ptr %t200, ptr %a.data.168, i64 %t180, i1 false)
  %t201 = trunc i64 %t188 to i32
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  store i32 %t183, ptr %a1.first.addr.202
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  store i32 %t201, ptr %a1.last.addr.203
  %fat.data.204 = insertvalue {ptr, ptr} undef, ptr %a.data.199, 0
  %fat.205 = insertvalue {ptr, ptr} %fat.data.204, ptr %a.bounds.198, 1
  %t206 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.205)
          to label %L917 unwind label %L892
L917:
  call void @__ada_pend_message({ptr, ptr} %t206)
  %t207 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t208 = inttoptr i64 %t207 to ptr
  store ptr %t208, ptr @__current_exception  ; raise statement
  %t209 = load ptr, ptr @__pending_detail
  store ptr %t209, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891

  ; -- ELSIF #1
  ; [sparrow-client.adb:567:7]
L913:
  ; apply Is_Field_Text (function)
  %t210 = load {ptr, ptr}, ptr %media_type_s12441
  %t211 = invoke i8 @sparrow__client__is_field_text_s3862502820({ptr, ptr} %t210)
          to label %L918 unwind label %L892
L918:
  %t213 = icmp ne i8 %t211, 0
  %t214 = xor i1 %t213, 1
  %t212 = zext i1 %t214 to i8
  %t215 = icmp ne i8 %t212, 0
  br i1 %t215, label %L919, label %L920  ; ELSIF cond
L919:
  ; [sparrow-client.adb:568:10]
  ; RAISE sparrow__client__request_error
  %t216 = getelementptr [23 x i8], ptr @.str55, i64 0, i64 0
  store ptr %t216, ptr @__pending_detail  ; the next raise's message
  %t217 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t218 = inttoptr i64 %t217 to ptr
  store ptr %t218, ptr @__current_exception  ; raise statement
  %t219 = load ptr, ptr @__pending_detail
  store ptr %t219, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L920:
  br label %L895
  ; -- END IF
L895:
  ; [sparrow-client.adb:570:7]
  ; CALL Read_Monotonic
  ; apply Read_Monotonic (procedure)
  %t222 = load i64, ptr %started_s12444
  store i64 %t222, ptr %t221  ; copy-in
  invoke void @sparrow__io__process__read_monotonic_s2768053516(ptr %t221)
          to label %L921 unwind label %L892
L921:
  %t223 = load i64, ptr %t221  ; copy-out
  store i64 %t223, ptr %started_s12444  ; OUT param copy-back
  ; [sparrow-client.adb:571:7]
  ; ASSIGN Deadline :=
  %t224 = load i64, ptr %started_s12444
  ; apply Milliseconds (type conversion)
  %t226 = getelementptr i8, ptr %using_s12443, i64 0  ; field
  %t227 = load i32, ptr %t226  ; .Timeout
  ; bound check omitted: the operands confine the value to Milliseconds
  %t228 = sext i32 %t227 to i64
  %t230 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t224, i64 %t228)
  %t231 = extractvalue {i64, i1} %t230, 0
  %t232 = extractvalue {i64, i1} %t230, 1
  br i1 %t232, label %L922, label %L923, !prof !0
L922:
  %t233 = ptrtoint ptr @__exc.constraint_error to i64
  %t234 = inttoptr i64 %t233 to ptr
  store ptr %t234, ptr @__current_exception  ; arithmetic overflow
  %t235 = load ptr, ptr @__pending_detail
  store ptr %t235, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L923:
  store i64 %t231, ptr %deadline_s12445  ; assignment
  ; [sparrow-client.adb:572:7]
  ; IF statement
  ; -- evaluate condition
  %t238 = getelementptr i8, ptr %using_s12443, i64 13  ; field
  %t239 = load {ptr, ptr}, ptr %t238  ; .Trust_File
  %t240 = inttoptr i64 0 to ptr
  %t242 = extractvalue {ptr, ptr} %t239, 0
  %t241 = icmp ne ptr %t242, %t240
  %t243 = zext i1 %t241 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L925, label %L926  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L925:
  ; [sparrow-client.adb:573:10]
  ; CALL Open_Client
  ; apply Open_Client (procedure)
  %t247 = getelementptr i8, ptr %using_s12443, i64 13  ; field
  %t248 = load {ptr, ptr}, ptr %t247  ; .Trust_File
  %a.data.250 = extractvalue {ptr, ptr} %t248, 0
  %t251 = icmp eq ptr %a.data.250, null
  br i1 %t251, label %L927, label %L928, !prof !0
L927:
  %t252 = ptrtoint ptr @__exc.constraint_error to i64
  %t253 = inttoptr i64 %t252 to ptr
  store ptr %t253, ptr @__current_exception  ; access check (null dereference)
  %t254 = load ptr, ptr @__pending_detail
  store ptr %t254, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L928:
  invoke void @sparrow__tls__open_client_s2706797692(ptr %own_trust_s12446, i8 0, {ptr, ptr} %t248, i8 0)
          to label %L929 unwind label %L892
L929:
  ; [sparrow-client.adb:574:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t258 = invoke i8 @sparrow__tls__is_open_s3542379335(ptr %own_trust_s12446)
          to label %L931 unwind label %L892
L931:
  %t260 = icmp ne i8 %t258, 0
  %t261 = xor i1 %t260, 1
  %t259 = zext i1 %t261 to i8
  %t262 = icmp ne i8 %t259, 0
  br i1 %t262, label %L932, label %L933  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L932:
  ; [sparrow-client.adb:575:13]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t263 = getelementptr [5 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %t263, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr @.bnd51, 1
  ; apply Last_Failure (function)
  %t267 = invoke {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr %own_trust_s12446)
          to label %L934 unwind label %L892
L934:
  %a.bounds.268 = extractvalue {ptr, ptr} %fat.265, 1
  %a1.first.addr.269 = getelementptr inbounds i32, ptr %a.bounds.268, i32 0
  %a1.first.270 = load i32, ptr %a1.first.addr.269
  %a1.last.addr.271 = getelementptr inbounds i32, ptr %a.bounds.268, i32 1
  %a1.last.272 = load i32, ptr %a1.last.addr.271
  %a.data.273 = extractvalue {ptr, ptr} %fat.265, 0
  %a.bounds.274 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.274, i32 0
  %a1.first.276 = load i32, ptr %a1.first.addr.275
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %a.bounds.274, i32 1
  %a1.last.278 = load i32, ptr %a1.last.addr.277
  %a.data.279 = extractvalue {ptr, ptr} %t267, 0
  %t280 = sext i32 %a1.first.270 to i64
  %t281 = sext i32 %a1.last.272 to i64
  %t282 = sub i64 %t281, %t280
  %t283 = add i64 %t282, 1
  %t284 = icmp sgt i64 %t280, %t281
  %t285 = select i1 %t284, i64 0, i64 %t283
  %t286 = sext i32 %a1.first.276 to i64
  %t287 = sext i32 %a1.last.278 to i64
  %t288 = sub i64 %t287, %t286
  %t289 = add i64 %t288, 1
  %t290 = icmp sgt i64 %t286, %t287
  %t291 = select i1 %t290, i64 0, i64 %t289
  %t292 = add i64 %t285, %t291
  %t293 = icmp eq i64 %t285, 0
  %t294 = select i1 %t293, i32 %a1.first.276, i32 %a1.first.270  ; result low (null-left → right's low)
  %t295 = sext i32 %t294 to i64
  %t296 = add i64 %t295, %t292
  %t297 = sub i64 %t296, 1  ; low + total_len - 1
  %t298 = sext i32 %a1.last.278 to i64
  %t299 = select i1 %t293, i64 %t298, i64 %t297  ; result high (null-left → right's high)
  %t300 = icmp ne i64 %t292, 0
  %t302 = sext i32 2147483647 to i64
  %t303 = icmp sgt i64 %t299, %t302
  %t304 = and i1 %t303, %t300  ; upper-bound check (non-null result)
  br i1 %t304, label %L935, label %L936, !prof !0
L935:
  %t305 = ptrtoint ptr @__exc.constraint_error to i64
  %t306 = inttoptr i64 %t305 to ptr
  store ptr %t306, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t307 = load ptr, ptr @__pending_detail
  store ptr %t307, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L936:
  %a.block.bytes.308 = add i64 %t292, 8  ; bounds and elements together
  %a.bounds.309 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.308)
          to label %L937 unwind label %L892
L937:
  %a.data.310 = getelementptr i8, ptr %a.bounds.309, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.310, ptr %a.data.273, i64 %t285, i1 false)
  %t311 = getelementptr i8, ptr %a.data.310, i64 %t285
  call void @llvm.memcpy.p0.p0.i64(ptr %t311, ptr %a.data.279, i64 %t291, i1 false)
  %t312 = trunc i64 %t299 to i32
  %a1.first.addr.313 = getelementptr inbounds i32, ptr %a.bounds.309, i32 0
  store i32 %t294, ptr %a1.first.addr.313
  %a1.last.addr.314 = getelementptr inbounds i32, ptr %a.bounds.309, i32 1
  store i32 %t312, ptr %a1.last.addr.314
  %fat.data.315 = insertvalue {ptr, ptr} undef, ptr %a.data.310, 0
  %fat.316 = insertvalue {ptr, ptr} %fat.data.315, ptr %a.bounds.309, 1
  %t317 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.316)
          to label %L938 unwind label %L892
L938:
  call void @__ada_pend_message({ptr, ptr} %t317)
  %t318 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t319 = inttoptr i64 %t318 to ptr
  store ptr %t319, ptr @__current_exception  ; raise statement
  %t320 = load ptr, ptr @__pending_detail
  store ptr %t320, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L933:
  br label %L930
  ; -- END IF
L930:
  br label %L924
L926:
  br label %L924
  ; -- END IF
L924:
  ; [sparrow-client.adb:579:7]
  ; FOR Hop IN  ... LOOP
  ; -- storage for loop parameter Hop
  ; -- compute range bounds
  %t321 = add i32 0, 0
  ; -- loop.entry: no iteration at all if the range is null
  %Hop.range.null = icmp sgt i32 %t321, 5
  br i1 %Hop.range.null, label %L942, label %L939, !prof !5  ; -> loop.exit / loop.init
L939:
  store i32 %t321, ptr %hop_s12460
  %iteration.mark.324 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L940
L940:
  %t325 = load i32, ptr %hop_s12460
  %ss.mark.entry.327 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.327, ptr %ss.mark.326
  ; [sparrow-client.adb:580:10]
  ; IF statement
  ; -- evaluate condition
  %t329 = getelementptr i8, ptr %where_s12450, i64 0  ; field
  %t330 = load i8, ptr %t329  ; .Secure
  %t331 = icmp ne i8 %t330, 0
  br label %Landthen_check946
Landthen_check946:
  br i1 %t331, label %Landthen_right944, label %Landthen_done945
Landthen_right944:
  %t333 = getelementptr i8, ptr %using_s12443, i64 13  ; field
  %t334 = load {ptr, ptr}, ptr %t333  ; .Trust_File
  %t335 = inttoptr i64 0 to ptr
  %t337 = extractvalue {ptr, ptr} %t334, 0
  %t336 = icmp eq ptr %t337, %t335
  %t338 = zext i1 %t336 to i8
  %t339 = icmp ne i8 %t338, 0
  br label %Landthen_merge947
Landthen_merge947:
  br label %Landthen_done945
Landthen_done945:
  %t340 = phi i1 [ false, %Landthen_check946 ], [ %t339, %Landthen_merge947 ]
  %t341 = zext i1 %t340 to i8
  %t342 = icmp ne i8 %t341, 0
  br i1 %t342, label %L948, label %L949  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L948:
  ; [sparrow-client.adb:581:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.344 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.344, ptr %ss.mark.343
  ; [sparrow-client.adb:582:16]
  ; VAR Opened : i8
  ; [sparrow-client.adb:584:16]
  ; CALL Open
  ; apply Open (procedure)
  %t347 = load i8, ptr %opened_s12461
  store i8 %t347, ptr %t346  ; copy-in
  %t348 = load i1, ptr @sparrow__client__trust_opening__open_s4196202084.elab  ; access-before-elaboration flag of Open
  br i1 %t348, label %L951, label %L950, !prof !1
L950:
  %t349 = ptrtoint ptr @__exc.program_error to i64
  %t350 = inttoptr i64 %t349 to ptr
  store ptr %t350, ptr @__current_exception  ; subprogram body not yet elaborated
  %t351 = load ptr, ptr @__pending_detail
  store ptr %t351, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L951:
  %t353 = add i32 0, 0  ; static level
  %t354 = getelementptr i8, ptr @sparrow__client__trust_opening, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t353, ptr %t354 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @sparrow__client__trust_opening)
  %t355 = call ptr @__ada_master_current()
  store ptr %t355, ptr %t356
  br label %L953
L955:
  %t357 = load ptr, ptr %t356
  call void @__ada_master_unwind(ptr %t357)
  br label %L954
L953:
  invoke void @sparrow__client__trust_opening__open_s4196202084(ptr @sparrow__client__trust_opening, ptr %t346)
          to label %L957 unwind label %L956
L957:
  %t358 = load i8, ptr %t346  ; copy-out
  %t361 = sext i8 %t358 to i32
  %t362 = icmp sge i32 %t361, 0
  %t363 = icmp sle i32 %t361, 1
  %t364 = and i1 %t362, %t363
  br i1 %t364, label %L959, label %L958, !prof !1
L958:
  %t365 = ptrtoint ptr @__exc.constraint_error to i64
  %t366 = inttoptr i64 %t365 to ptr
  store ptr %t366, ptr @__current_exception  ; bound check
  %t367 = load ptr, ptr @__pending_detail
  store ptr %t367, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L955
L959:
  store i8 %t358, ptr %opened_s12461  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @sparrow__client__trust_opening)
  br label %L952
L956:
  %t368 = landingpad { ptr, i32 }
          cleanup
  br label %L955
L954:
  call void @__ada_prot_unlock(ptr @sparrow__client__trust_opening)
  br label %L891  ; reraise into the enclosing frame
L952:
  ; [sparrow-client.adb:585:16]
  ; IF statement
  ; -- evaluate condition
  %t369 = load i8, ptr %opened_s12461
  %t371 = icmp ne i8 %t369, 0
  %t372 = xor i1 %t371, 1
  %t370 = zext i1 %t372 to i8
  %t373 = icmp ne i8 %t370, 0
  br i1 %t373, label %L961, label %L962  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L961:
  ; [sparrow-client.adb:586:19]
  ; RAISE sparrow__client__request_error
  ; apply To_String (function)
  %t374 = getelementptr [5 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.375 = insertvalue {ptr, ptr} undef, ptr %t374, 0
  %fat.376 = insertvalue {ptr, ptr} %fat.data.375, ptr @.bnd52, 1
  ; apply Last_Failure (function)
  %t378 = invoke {ptr, ptr} @sparrow__tls__last_failure_s3926599230(ptr @sparrow__client__system_trust)
          to label %L963 unwind label %L892
L963:
  %a.bounds.379 = extractvalue {ptr, ptr} %fat.376, 1
  %a1.first.addr.380 = getelementptr inbounds i32, ptr %a.bounds.379, i32 0
  %a1.first.381 = load i32, ptr %a1.first.addr.380
  %a1.last.addr.382 = getelementptr inbounds i32, ptr %a.bounds.379, i32 1
  %a1.last.383 = load i32, ptr %a1.last.addr.382
  %a.data.384 = extractvalue {ptr, ptr} %fat.376, 0
  %a.bounds.385 = extractvalue {ptr, ptr} %t378, 1
  %a1.first.addr.386 = getelementptr inbounds i32, ptr %a.bounds.385, i32 0
  %a1.first.387 = load i32, ptr %a1.first.addr.386
  %a1.last.addr.388 = getelementptr inbounds i32, ptr %a.bounds.385, i32 1
  %a1.last.389 = load i32, ptr %a1.last.addr.388
  %a.data.390 = extractvalue {ptr, ptr} %t378, 0
  %t391 = sext i32 %a1.first.381 to i64
  %t392 = sext i32 %a1.last.383 to i64
  %t393 = sub i64 %t392, %t391
  %t394 = add i64 %t393, 1
  %t395 = icmp sgt i64 %t391, %t392
  %t396 = select i1 %t395, i64 0, i64 %t394
  %t397 = sext i32 %a1.first.387 to i64
  %t398 = sext i32 %a1.last.389 to i64
  %t399 = sub i64 %t398, %t397
  %t400 = add i64 %t399, 1
  %t401 = icmp sgt i64 %t397, %t398
  %t402 = select i1 %t401, i64 0, i64 %t400
  %t403 = add i64 %t396, %t402
  %t404 = icmp eq i64 %t396, 0
  %t405 = select i1 %t404, i32 %a1.first.387, i32 %a1.first.381  ; result low (null-left → right's low)
  %t406 = sext i32 %t405 to i64
  %t407 = add i64 %t406, %t403
  %t408 = sub i64 %t407, 1  ; low + total_len - 1
  %t409 = sext i32 %a1.last.389 to i64
  %t410 = select i1 %t404, i64 %t409, i64 %t408  ; result high (null-left → right's high)
  %t411 = icmp ne i64 %t403, 0
  %t413 = sext i32 2147483647 to i64
  %t414 = icmp sgt i64 %t410, %t413
  %t415 = and i1 %t414, %t411  ; upper-bound check (non-null result)
  br i1 %t415, label %L964, label %L965, !prof !0
L964:
  %t416 = ptrtoint ptr @__exc.constraint_error to i64
  %t417 = inttoptr i64 %t416 to ptr
  store ptr %t417, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t418 = load ptr, ptr @__pending_detail
  store ptr %t418, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L965:
  %a.block.bytes.419 = add i64 %t403, 8  ; bounds and elements together
  %a.bounds.420 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.419)
          to label %L966 unwind label %L892
L966:
  %a.data.421 = getelementptr i8, ptr %a.bounds.420, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.421, ptr %a.data.384, i64 %t396, i1 false)
  %t422 = getelementptr i8, ptr %a.data.421, i64 %t396
  call void @llvm.memcpy.p0.p0.i64(ptr %t422, ptr %a.data.390, i64 %t402, i1 false)
  %t423 = trunc i64 %t410 to i32
  %a1.first.addr.424 = getelementptr inbounds i32, ptr %a.bounds.420, i32 0
  store i32 %t405, ptr %a1.first.addr.424
  %a1.last.addr.425 = getelementptr inbounds i32, ptr %a.bounds.420, i32 1
  store i32 %t423, ptr %a1.last.addr.425
  %fat.data.426 = insertvalue {ptr, ptr} undef, ptr %a.data.421, 0
  %fat.427 = insertvalue {ptr, ptr} %fat.data.426, ptr %a.bounds.420, 1
  %t428 = invoke {ptr, ptr} @sparrow__strings__to_string_s3281039201({ptr, ptr} %fat.427)
          to label %L967 unwind label %L892
L967:
  call void @__ada_pend_message({ptr, ptr} %t428)
  %t429 = ptrtoint ptr @__exc.sparrow__client__request_error to i64
  %t430 = inttoptr i64 %t429 to ptr
  store ptr %t430, ptr @__current_exception  ; raise statement
  %t431 = load ptr, ptr @__pending_detail
  store ptr %t431, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L962:
  br label %L960
  ; -- END IF
L960:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.343
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L943
L949:
  br label %L943
  ; -- END IF
L943:
  ; [sparrow-client.adb:590:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t434 = getelementptr i8, ptr %answer_s12439, i64 1656  ; field
  invoke void @sparrow__buffers__clear_s2642611327(ptr %t434)
          to label %L968 unwind label %L892
L968:
  ; [sparrow-client.adb:591:10]
  ; IF statement
  ; -- evaluate condition
  %t436 = getelementptr i8, ptr %using_s12443, i64 13  ; field
  %t437 = load {ptr, ptr}, ptr %t436  ; .Trust_File
  %t438 = inttoptr i64 0 to ptr
  %t440 = extractvalue {ptr, ptr} %t437, 0
  %t439 = icmp eq ptr %t440, %t438
  %t441 = zext i1 %t439 to i8
  %t442 = icmp ne i8 %t441, 0
  br i1 %t442, label %L970, label %L971  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L970:
  ; [sparrow-client.adb:592:13]
  ; CALL Exchange
  ; apply Exchange (procedure)
  ; apply To_Str (function)
  %t444 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %verb_s12448)
          to label %L972 unwind label %L892
L972:
  %t446 = invoke {ptr, ptr} @request_s12452(ptr %__frame_base)
          to label %L973 unwind label %L892
L973:
  %t450 = load i64, ptr %deadline_s12445
  invoke void @sparrow__client__exchange_s2694916861({ptr, ptr} %t444, ptr %where_s12450, {ptr, ptr} %t446, ptr %answer_s12439, ptr @sparrow__client__system_trust, ptr %using_s12443, i64 %t450)
          to label %L974 unwind label %L892
L974:
  br label %L969
L971:
  ; -- ELSE branch
  ; [sparrow-client.adb:594:13]
  ; CALL Exchange
  ; apply Exchange (procedure)
  ; apply To_Str (function)
  %t452 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %verb_s12448)
          to label %L975 unwind label %L892
L975:
  %t454 = invoke {ptr, ptr} @request_s12452(ptr %__frame_base)
          to label %L976 unwind label %L892
L976:
  %t458 = load i64, ptr %deadline_s12445
  invoke void @sparrow__client__exchange_s2694916861({ptr, ptr} %t452, ptr %where_s12450, {ptr, ptr} %t454, ptr %answer_s12439, ptr %own_trust_s12446, ptr %using_s12443, i64 %t458)
          to label %L977 unwind label %L892
L977:
  br label %L969
  ; -- END IF
L969:
  ; [sparrow-client.adb:596:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t460 = getelementptr i8, ptr %using_s12443, i64 12  ; field
  %t461 = load i8, ptr %t460  ; .Follow_Redirects
  %t463 = icmp ne i8 %t461, 0
  %t464 = xor i1 %t463, 1
  %t462 = zext i1 %t464 to i8
  %t465 = icmp ne i8 %t462, 0
  br label %Lorelse_check980
Lorelse_check980:
  br i1 %t465, label %Lorelse_done979, label %Lorelse_right978
Lorelse_right978:
  %t467 = getelementptr i8, ptr %answer_s12439, i64 4  ; field
  %t468 = load i32, ptr %t467  ; .Status
  store i1 true, ptr %t469
  %t470 = add i32 0, 301
  %t471 = icmp eq i32 %t468, %t470
  %t472 = xor i1 %t471, 1
  %t473 = load i1, ptr %t469
  %t474 = and i1 %t473, %t472
  store i1 %t474, ptr %t469
  %t475 = load i1, ptr %t469
  br i1 %t475, label %L982, label %L981  ; try the next choice while none has matched
L982:
  %t476 = add i32 0, 302
  %t477 = icmp eq i32 %t468, %t476
  %t478 = xor i1 %t477, 1
  %t479 = load i1, ptr %t469
  %t480 = and i1 %t479, %t478
  store i1 %t480, ptr %t469
  %t481 = load i1, ptr %t469
  br i1 %t481, label %L983, label %L981  ; try the next choice while none has matched
L983:
  %t482 = add i32 0, 303
  %t483 = icmp eq i32 %t468, %t482
  %t484 = xor i1 %t483, 1
  %t485 = load i1, ptr %t469
  %t486 = and i1 %t485, %t484
  store i1 %t486, ptr %t469
  %t487 = load i1, ptr %t469
  br i1 %t487, label %L984, label %L981  ; try the next choice while none has matched
L984:
  %t488 = add i32 0, 307
  %t489 = icmp eq i32 %t468, %t488
  %t490 = xor i1 %t489, 1
  %t491 = load i1, ptr %t469
  %t492 = and i1 %t491, %t490
  store i1 %t492, ptr %t469
  %t493 = load i1, ptr %t469
  br i1 %t493, label %L985, label %L981  ; try the next choice while none has matched
L985:
  %t494 = add i32 0, 308
  %t495 = icmp eq i32 %t468, %t494
  %t496 = xor i1 %t495, 1
  %t497 = load i1, ptr %t469
  %t498 = and i1 %t497, %t496
  store i1 %t498, ptr %t469
  br label %L981
L981:
  %t499 = load i1, ptr %t469
  %t500 = xor i1 %t499, 1
  %t501 = xor i1 %t500, 1
  %t502 = zext i1 %t501 to i8
  %t503 = icmp ne i8 %t502, 0
  br label %Lorelse_merge986
Lorelse_merge986:
  br label %Lorelse_done979
Lorelse_done979:
  %t504 = phi i1 [ true, %Lorelse_check980 ], [ %t503, %Lorelse_merge986 ]
  %t505 = zext i1 %t504 to i8
  %t506 = icmp ne i8 %t505, 0
  br i1 %t506, label %L942, label %L987
L987:
  ; [sparrow-client.adb:597:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.508 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.508, ptr %ss.mark.507
  ; [sparrow-client.adb:598:13]
  ; CONST Location : {ptr, ptr}
  ; apply Header (function)
  %t510 = getelementptr [8 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.511 = insertvalue {ptr, ptr} undef, ptr %t510, 0
  %fat.512 = insertvalue {ptr, ptr} %fat.data.511, ptr @.bnd53, 1
  %t513 = invoke {ptr, ptr} @sparrow__client__header_s3097689088(ptr %answer_s12439, {ptr, ptr} %fat.512)
          to label %L988 unwind label %L892
L988:
  store {ptr, ptr} %t513, ptr %location_s12462  ; the object IS the result
  ; [sparrow-client.adb:600:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t514 = load {ptr, ptr}, ptr %location_s12462
  %t515 = getelementptr [0 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.516 = insertvalue {ptr, ptr} undef, ptr %t515, 0
  %fat.517 = insertvalue {ptr, ptr} %fat.data.516, ptr @.bnd54, 1
  %a.bounds.518 = extractvalue {ptr, ptr} %t514, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %a1.last.addr.521 = getelementptr inbounds i32, ptr %a.bounds.518, i32 1
  %a1.last.522 = load i32, ptr %a1.last.addr.521
  %t523 = sext i32 %a1.first.520 to i64
  %t524 = sext i32 %a1.last.522 to i64
  %t525 = sub i64 %t524, %t523
  %t526 = add i64 %t525, 1
  %t527 = icmp sgt i64 %t523, %t524
  %t528 = select i1 %t527, i64 0, i64 %t526
  %a.bounds.529 = extractvalue {ptr, ptr} %fat.517, 1
  %a1.first.addr.530 = getelementptr inbounds i32, ptr %a.bounds.529, i32 0
  %a1.first.531 = load i32, ptr %a1.first.addr.530
  %a1.last.addr.532 = getelementptr inbounds i32, ptr %a.bounds.529, i32 1
  %a1.last.533 = load i32, ptr %a1.last.addr.532
  %t534 = sext i32 %a1.first.531 to i64
  %t535 = sext i32 %a1.last.533 to i64
  %t536 = sub i64 %t535, %t534
  %t537 = add i64 %t536, 1
  %t538 = icmp sgt i64 %t534, %t535
  %t539 = select i1 %t538, i64 0, i64 %t537
  %t540 = icmp eq i64 %t528, %t539
  %a.data.541 = extractvalue {ptr, ptr} %t514, 0
  %a.data.542 = extractvalue {ptr, ptr} %fat.517, 0
  %t543 = icmp eq i64 %t528, 0
  %t544 = icmp eq i64 %t539, 0
  %t545 = and i1 %t543, %t544
  store i1 %t540, ptr %t546
  br i1 %t540, label %L989, label %L990
L989:
  %t547 = invoke i32 @memcmp (ptr %a.data.541, ptr %a.data.542, i64 %t528)
          to label %L991 unwind label %L892
L991:
  %t548 = icmp eq i32 %t547, 0
  store i1 %t548, ptr %t546
  br label %L990
L990:
  %t549 = load i1, ptr %t546
  %t550 = or i1 %t545, %t549
  %t551 = zext i1 %t550 to i8
  %t552 = icmp ne i8 %t551, 0
  br label %Lorelse_check994
Lorelse_check994:
  br i1 %t552, label %Lorelse_done993, label %Lorelse_right992
Lorelse_right992:
  %t553 = load i32, ptr %hop_s12460, !range !10
  %t555 = icmp eq i32 %t553, 5
  %t556 = zext i1 %t555 to i8
  %t557 = icmp ne i8 %t556, 0
  br label %Lorelse_merge995
Lorelse_merge995:
  br label %Lorelse_done993
Lorelse_done993:
  %t558 = phi i1 [ true, %Lorelse_check994 ], [ %t557, %Lorelse_merge995 ]
  %t559 = zext i1 %t558 to i8
  %t560 = icmp ne i8 %t559, 0
  br i1 %t560, label %L997, label %L996
L997:
  br label %L942
L996:
  store i32 0, ptr %t561
  %t562 = call ptr @__ada_master_current()
  store ptr %t562, ptr %t563
  br label %L998
L1000:
  %t564 = load ptr, ptr %t563
  call void @__ada_master_unwind(ptr %t564)
  br label %L999
L998:
  ; [sparrow-client.adb:601:13]
  ; ASSIGN Where :=
  ; apply Destination_Of (function)
  ; apply Resolve (function)
  %t566 = load {ptr, ptr}, ptr %location_s12462
  %t568 = invoke {ptr, ptr} @sparrow__client__resolve_s3608015767({ptr, ptr} %t566, ptr %where_s12450)
          to label %L1002 unwind label %L1001
L1002:
  %t569 = invoke ptr @sparrow__client__destination_of_s3850629911({ptr, ptr} %t568)
          to label %L1003 unwind label %L1001
L1003:
  store ptr %t569, ptr %t570
  store i32 1, ptr %t561
  %t572 = call ptr @__ada_master_current()
  store ptr %t572, ptr %t573
  br label %L1004
L1006:
  %t574 = load ptr, ptr %t573
  call void @__ada_master_unwind(ptr %t574)
  br label %L1005
L1004:
  invoke void @sparrow__client__destination.finalize(ptr %where_s12450)
          to label %L1008 unwind label %L1007
L1008:
  call void @llvm.memcpy.p0.p0.i64(ptr %where_s12450, ptr %t569, i64 101, i1 false)
  invoke void @sparrow__client__destination.adjust(ptr %where_s12450)
          to label %L1009 unwind label %L1007
L1009:
  br label %L1010
L1007:
  %t575 = landingpad { ptr, i32 }
          cleanup
  br label %L1006
L1005:
  store i8 1, ptr @__finalize_failed
  br label %L1010
L1010:
  %t576 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t577 = icmp ne i8 %t576, 0
  br i1 %t577, label %L1011, label %L1012, !prof !0
L1011:
  %t578 = ptrtoint ptr @__exc.program_error to i64
  %t579 = inttoptr i64 %t578 to ptr
  store ptr %t579, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t580 = load ptr, ptr @__pending_detail
  store ptr %t580, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1000
L1012:
  br label %L1013
L1001:
  %t581 = landingpad { ptr, i32 }
          cleanup
  br label %L1000
L999:
  %t582 = call i64 @__ada_current_exception()
  %t583 = load ptr, ptr @__reported_detail
  %t584 = call ptr @__ada_master_current()
  store ptr %t584, ptr %t585
  br label %L1014
L1016:
  %t586 = load ptr, ptr %t585
  call void @__ada_master_unwind(ptr %t586)
  br label %L1015
L1014:
  br label %L1018
L1018:
  %t587 = load i32, ptr %t561
  switch i32 %t587, label %L1019 [ i32 1, label %L1020 ]
L1020:
  store i32 0, ptr %t561
  %t588 = load ptr, ptr %t570
  %t589 = icmp ne ptr %t588, null
  br i1 %t589, label %L1021, label %L1018
L1021:
  store ptr null, ptr %t570
  invoke void @sparrow__client__destination.finalize(ptr %t588)
          to label %L1022 unwind label %L1017
L1022:
  br label %L1018
L1017:
  %t590 = landingpad { ptr, i32 }
          cleanup
  br label %L1016
L1015:
  store i8 1, ptr @__finalize_failed
  br label %L1018
L1019:
  %t591 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t592 = icmp ne i8 %t591, 0
  br i1 %t592, label %L1023, label %L1024, !prof !0
L1023:
  %t593 = ptrtoint ptr @__exc.program_error to i64
  %t594 = inttoptr i64 %t593 to ptr
  store ptr %t594, ptr @__current_exception  ; a Finalize propagated an exception
  %t595 = load ptr, ptr @__pending_detail
  store ptr %t595, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L1024:
  store ptr %t583, ptr @__pending_detail  ; its message goes on too
  %t596 = inttoptr i64 %t582 to ptr
  store ptr %t596, ptr @__current_exception  ; propagates after finalization
  %t597 = load ptr, ptr @__pending_detail
  store ptr %t597, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L1013:
  %t598 = call ptr @__ada_master_current()
  store ptr %t598, ptr %t599
  br label %L1025
L1027:
  %t600 = load ptr, ptr %t599
  call void @__ada_master_unwind(ptr %t600)
  br label %L1026
L1025:
  br label %L1029
L1029:
  %t601 = load i32, ptr %t561
  switch i32 %t601, label %L1030 [ i32 1, label %L1031 ]
L1031:
  store i32 0, ptr %t561
  %t602 = load ptr, ptr %t570
  %t603 = icmp ne ptr %t602, null
  br i1 %t603, label %L1032, label %L1029
L1032:
  store ptr null, ptr %t570
  invoke void @sparrow__client__destination.finalize(ptr %t602)
          to label %L1033 unwind label %L1028
L1033:
  br label %L1029
L1028:
  %t604 = landingpad { ptr, i32 }
          cleanup
  br label %L1027
L1026:
  store i8 1, ptr @__finalize_failed
  br label %L1029
L1030:
  %t605 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t606 = icmp ne i8 %t605, 0
  br i1 %t606, label %L1034, label %L1035, !prof !0
L1034:
  %t607 = ptrtoint ptr @__exc.program_error to i64
  %t608 = inttoptr i64 %t607 to ptr
  store ptr %t608, ptr @__current_exception  ; a Finalize propagated an exception
  %t609 = load ptr, ptr @__pending_detail
  store ptr %t609, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L891
L1035:
  store i32 0, ptr %t610
  %t611 = call ptr @__ada_master_current()
  store ptr %t611, ptr %t612
  br label %L1036
L1038:
  %t613 = load ptr, ptr %t612
  call void @__ada_master_unwind(ptr %t613)
  br label %L1037
L1036:
  ; [sparrow-client.adb:602:13]
  ; IF statement
  ; -- evaluate condition
  %t615 = getelementptr i8, ptr %answer_s12439, i64 4  ; field
  %t616 = load i32, ptr %t615  ; .Status
  store i1 true, ptr %t617
  %t618 = add i32 0, 301
  %t619 = icmp eq i32 %t616, %t618
  %t620 = xor i1 %t619, 1
  %t621 = load i1, ptr %t617
  %t622 = and i1 %t621, %t620
  store i1 %t622, ptr %t617
  %t623 = load i1, ptr %t617
  br i1 %t623, label %L1042, label %L1041  ; try the next choice while none has matched
L1042:
  %t624 = add i32 0, 302
  %t625 = icmp eq i32 %t616, %t624
  %t626 = xor i1 %t625, 1
  %t627 = load i1, ptr %t617
  %t628 = and i1 %t627, %t626
  store i1 %t628, ptr %t617
  %t629 = load i1, ptr %t617
  br i1 %t629, label %L1043, label %L1041  ; try the next choice while none has matched
L1043:
  %t630 = add i32 0, 303
  %t631 = icmp eq i32 %t616, %t630
  %t632 = xor i1 %t631, 1
  %t633 = load i1, ptr %t617
  %t634 = and i1 %t633, %t632
  store i1 %t634, ptr %t617
  br label %L1041
L1041:
  %t635 = load i1, ptr %t617
  %t636 = xor i1 %t635, 1
  %t637 = zext i1 %t636 to i8
  %t638 = icmp ne i8 %t637, 0
  br label %Landthen_check1046
Landthen_check1046:
  br i1 %t638, label %Landthen_right1044, label %Landthen_done1045
Landthen_right1044:
  ; apply To_Str (function)
  %t640 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %verb_s12448)
          to label %L1047 unwind label %L1039
L1047:
  %t641 = getelementptr [4 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.642 = insertvalue {ptr, ptr} undef, ptr %t641, 0
  %fat.643 = insertvalue {ptr, ptr} %fat.data.642, ptr @.bnd55, 1
  %a.bounds.644 = extractvalue {ptr, ptr} %t640, 1
  %a1.first.addr.645 = getelementptr inbounds i32, ptr %a.bounds.644, i32 0
  %a1.first.646 = load i32, ptr %a1.first.addr.645
  %a1.last.addr.647 = getelementptr inbounds i32, ptr %a.bounds.644, i32 1
  %a1.last.648 = load i32, ptr %a1.last.addr.647
  %t649 = sext i32 %a1.first.646 to i64
  %t650 = sext i32 %a1.last.648 to i64
  %t651 = sub i64 %t650, %t649
  %t652 = add i64 %t651, 1
  %t653 = icmp sgt i64 %t649, %t650
  %t654 = select i1 %t653, i64 0, i64 %t652
  %a.bounds.655 = extractvalue {ptr, ptr} %fat.643, 1
  %a1.first.addr.656 = getelementptr inbounds i32, ptr %a.bounds.655, i32 0
  %a1.first.657 = load i32, ptr %a1.first.addr.656
  %a1.last.addr.658 = getelementptr inbounds i32, ptr %a.bounds.655, i32 1
  %a1.last.659 = load i32, ptr %a1.last.addr.658
  %t660 = sext i32 %a1.first.657 to i64
  %t661 = sext i32 %a1.last.659 to i64
  %t662 = sub i64 %t661, %t660
  %t663 = add i64 %t662, 1
  %t664 = icmp sgt i64 %t660, %t661
  %t665 = select i1 %t664, i64 0, i64 %t663
  %t666 = icmp eq i64 %t654, %t665
  %a.data.667 = extractvalue {ptr, ptr} %t640, 0
  %a.data.668 = extractvalue {ptr, ptr} %fat.643, 0
  %t669 = icmp eq i64 %t654, 0
  %t670 = icmp eq i64 %t665, 0
  %t671 = and i1 %t669, %t670
  store i1 %t666, ptr %t672
  br i1 %t666, label %L1048, label %L1049
L1048:
  %t673 = invoke i32 @memcmp (ptr %a.data.667, ptr %a.data.668, i64 %t654)
          to label %L1050 unwind label %L1039
L1050:
  %t674 = icmp eq i32 %t673, 0
  store i1 %t674, ptr %t672
  br label %L1049
L1049:
  %t675 = load i1, ptr %t672
  %t676 = or i1 %t671, %t675
  %t677 = xor i1 %t676, 1
  %t678 = zext i1 %t677 to i8
  %t679 = icmp ne i8 %t678, 0
  br label %Landthen_merge1051
Landthen_merge1051:
  br label %Landthen_done1045
Landthen_done1045:
  %t680 = phi i1 [ false, %Landthen_check1046 ], [ %t679, %Landthen_merge1051 ]
  %t681 = zext i1 %t680 to i8
  %t682 = icmp ne i8 %t681, 0
  br i1 %t682, label %L1052, label %L1053  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1052:
  store i32 0, ptr %t683
  %t684 = call ptr @__ada_master_current()
  store ptr %t684, ptr %t685
  br label %L1054
L1056:
  %t686 = load ptr, ptr %t685
  call void @__ada_master_unwind(ptr %t686)
  br label %L1055
L1054:
  ; [sparrow-client.adb:603:16]
  ; ASSIGN Verb :=
  ; apply To_Str_Unbound (function)
  %t688 = getelementptr [3 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.689 = insertvalue {ptr, ptr} undef, ptr %t688, 0
  %fat.690 = insertvalue {ptr, ptr} %fat.data.689, ptr @.bnd56, 1
  %t691 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.690)
          to label %L1058 unwind label %L1057
L1058:
  store ptr %t691, ptr %t692
  store i32 1, ptr %t683
  %t694 = call ptr @__ada_master_current()
  store ptr %t694, ptr %t695
  br label %L1059
L1061:
  %t696 = load ptr, ptr %t695
  call void @__ada_master_unwind(ptr %t696)
  br label %L1060
L1059:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %verb_s12448)
          to label %L1063 unwind label %L1062
L1063:
  call void @llvm.memcpy.p0.p0.i64(ptr %verb_s12448, ptr %t691, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %verb_s12448)
          to label %L1064 unwind label %L1062
L1064:
  br label %L1065
L1062:
  %t697 = landingpad { ptr, i32 }
          cleanup
  br label %L1061
L1060:
  store i8 1, ptr @__finalize_failed
  br label %L1065
L1065:
  %t698 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t699 = icmp ne i8 %t698, 0
  br i1 %t699, label %L1066, label %L1067, !prof !0
L1066:
  %t700 = ptrtoint ptr @__exc.program_error to i64
  %t701 = inttoptr i64 %t700 to ptr
  store ptr %t701, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t702 = load ptr, ptr @__pending_detail
  store ptr %t702, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1056
L1067:
  br label %L1068
L1057:
  %t703 = landingpad { ptr, i32 }
          cleanup
  br label %L1056
L1055:
  %t704 = call i64 @__ada_current_exception()
  %t705 = load ptr, ptr @__reported_detail
  %t706 = call ptr @__ada_master_current()
  store ptr %t706, ptr %t707
  br label %L1069
L1071:
  %t708 = load ptr, ptr %t707
  call void @__ada_master_unwind(ptr %t708)
  br label %L1070
L1069:
  br label %L1073
L1073:
  %t709 = load i32, ptr %t683
  switch i32 %t709, label %L1074 [ i32 1, label %L1075 ]
L1075:
  store i32 0, ptr %t683
  %t710 = load ptr, ptr %t692
  %t711 = icmp ne ptr %t710, null
  br i1 %t711, label %L1076, label %L1073
L1076:
  store ptr null, ptr %t692
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t710)
          to label %L1077 unwind label %L1072
L1077:
  br label %L1073
L1072:
  %t712 = landingpad { ptr, i32 }
          cleanup
  br label %L1071
L1070:
  store i8 1, ptr @__finalize_failed
  br label %L1073
L1074:
  %t713 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t714 = icmp ne i8 %t713, 0
  br i1 %t714, label %L1078, label %L1079, !prof !0
L1078:
  %t715 = ptrtoint ptr @__exc.program_error to i64
  %t716 = inttoptr i64 %t715 to ptr
  store ptr %t716, ptr @__current_exception  ; a Finalize propagated an exception
  %t717 = load ptr, ptr @__pending_detail
  store ptr %t717, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1038
L1079:
  store ptr %t705, ptr @__pending_detail  ; its message goes on too
  %t718 = inttoptr i64 %t704 to ptr
  store ptr %t718, ptr @__current_exception  ; propagates after finalization
  %t719 = load ptr, ptr @__pending_detail
  store ptr %t719, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1038
L1068:
  %t720 = call ptr @__ada_master_current()
  store ptr %t720, ptr %t721
  br label %L1080
L1082:
  %t722 = load ptr, ptr %t721
  call void @__ada_master_unwind(ptr %t722)
  br label %L1081
L1080:
  br label %L1084
L1084:
  %t723 = load i32, ptr %t683
  switch i32 %t723, label %L1085 [ i32 1, label %L1086 ]
L1086:
  store i32 0, ptr %t683
  %t724 = load ptr, ptr %t692
  %t725 = icmp ne ptr %t724, null
  br i1 %t725, label %L1087, label %L1084
L1087:
  store ptr null, ptr %t692
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t724)
          to label %L1088 unwind label %L1083
L1088:
  br label %L1084
L1083:
  %t726 = landingpad { ptr, i32 }
          cleanup
  br label %L1082
L1081:
  store i8 1, ptr @__finalize_failed
  br label %L1084
L1085:
  %t727 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t728 = icmp ne i8 %t727, 0
  br i1 %t728, label %L1089, label %L1090, !prof !0
L1089:
  %t729 = ptrtoint ptr @__exc.program_error to i64
  %t730 = inttoptr i64 %t729 to ptr
  store ptr %t730, ptr @__current_exception  ; a Finalize propagated an exception
  %t731 = load ptr, ptr @__pending_detail
  store ptr %t731, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1038
L1090:
  ; [sparrow-client.adb:604:16]
  ; ASSIGN Payload :=
  %t735 = call ptr @__ada_master_current()
  store ptr %t735, ptr %t736
  br label %L1091
L1093:
  %t737 = load ptr, ptr %t736
  call void @__ada_master_unwind(ptr %t737)
  br label %L1092
L1091:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %payload_s12449)
          to label %L1095 unwind label %L1094
L1095:
  call void @llvm.memcpy.p0.p0.i64(ptr %payload_s12449, ptr @sparrow__strings__null_str_unbound, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %payload_s12449)
          to label %L1096 unwind label %L1094
L1096:
  br label %L1097
L1094:
  %t738 = landingpad { ptr, i32 }
          cleanup
  br label %L1093
L1092:
  store i8 1, ptr @__finalize_failed
  br label %L1097
L1097:
  %t739 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t740 = icmp ne i8 %t739, 0
  br i1 %t740, label %L1098, label %L1099, !prof !0
L1098:
  %t741 = ptrtoint ptr @__exc.program_error to i64
  %t742 = inttoptr i64 %t741 to ptr
  store ptr %t742, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t743 = load ptr, ptr @__pending_detail
  store ptr %t743, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L1038
L1099:
  br label %L1040
L1053:
  br label %L1040
  ; -- END IF
L1040:
  br label %L1100
L1039:
  %t744 = landingpad { ptr, i32 }
          cleanup
  br label %L1038
L1037:
  br label %L891  ; reraise into the enclosing frame
L1100:
  %ss.mark.held.745 = load { ptr, i64, i64 }, ptr %ss.mark.507
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.745)  ; secondary stack master left
  %ss.mark.held.746 = load { ptr, i64, i64 }, ptr %ss.mark.326
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.746)  ; secondary stack master left
  br label %L941
L941:
  %Hop.at.last = icmp eq i32 %t325, 5
  br i1 %Hop.at.last, label %L942, label %L1101  ; -> loop.exit / loop.inc
L1101:
  %t748 = add nsw i32 %t325, 1
  store i32 %t748, ptr %hop_s12460
  br label %L940
L942:
  ; [sparrow-client.adb:608:7]
  ; CALL Clean_Up
  ; apply Clean_Up (procedure)
  invoke void @clean_up_s12457(ptr %__frame_base)
          to label %L1102 unwind label %L892
L1102:
  ; -- normal exit: leave the protected frame
  br label %L888
L892:
  %t749 = landingpad { ptr, i32 }
          cleanup
  br label %L891
L890:
  ; -- EXCEPTION handler entry (L890)
  %t750 = call i64 @__ada_current_exception()
  %t751 = ptrtoint ptr @__exc.abort to i64
  %t752 = icmp eq i64 %t750, %t751
  br i1 %t752, label %L1103, label %L1104, !prof !0
L1104:
  call void @__ada_occurrence_capture(ptr %t753)  ; the occurrence this handler handles
  ; [sparrow-client.adb:611:10]
  ; CALL Clean_Up
  ; apply Clean_Up (procedure)
  invoke void @clean_up_s12457(ptr %__frame_base)
          to label %L1105 unwind label %L863
L1105:
  ; [sparrow-client.adb:612:10]
  invoke void @__ada_reraise_occurrence(ptr %t753)  ; the occurrence its handler handles
          to label %L1106 unwind label %L863
L1106:
  unreachable
L1103:
  br label %L862  ; reraise into the enclosing frame
L888:
  br label %L1107
L863:
  %t754 = landingpad { ptr, i32 }
          cleanup
  br label %L862
L861:
  %t755 = call i64 @__ada_current_exception()
  %t756 = load ptr, ptr @__reported_detail
  %t757 = call ptr @__ada_master_current()
  store ptr %t757, ptr %t758
  br label %L1108
L1110:
  %t759 = load ptr, ptr %t758
  call void @__ada_master_unwind(ptr %t759)
  br label %L1109
L1108:
  br label %L1112
L1112:
  %t760 = load i32, ptr %t7
  switch i32 %t760, label %L1113 [ i32 1, label %L1114 i32 2, label %L1115 i32 3, label %L1116 i32 4, label %L1117 ]
L1117:
  store i32 3, ptr %t7
  invoke void @sparrow__client__destination.finalize(ptr %first_where_s12451)
          to label %L1118 unwind label %L1111
L1118:
  br label %L1112
L1116:
  store i32 2, ptr %t7
  invoke void @sparrow__client__destination.finalize(ptr %where_s12450)
          to label %L1119 unwind label %L1111
L1119:
  br label %L1112
L1115:
  store i32 1, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %payload_s12449)
          to label %L1120 unwind label %L1111
L1120:
  br label %L1112
L1114:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %verb_s12448)
          to label %L1121 unwind label %L1111
L1121:
  br label %L1112
L1111:
  %t769 = landingpad { ptr, i32 }
          cleanup
  br label %L1110
L1109:
  store i8 1, ptr @__finalize_failed
  br label %L1112
L1113:
  %t770 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t771 = icmp ne i8 %t770, 0
  br i1 %t771, label %L1122, label %L1123, !prof !0
L1122:
  br label %L1124
L1124:
  %t772 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t772)  ; a Finalize propagated an exception
  unreachable
L1123:
  store ptr %t756, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t755)  ; propagates after finalization
  unreachable
L1107:
  %t773 = call ptr @__ada_master_current()
  store ptr %t773, ptr %t774
  br label %L1125
L1127:
  %t775 = load ptr, ptr %t774
  call void @__ada_master_unwind(ptr %t775)
  br label %L1126
L1125:
  br label %L1129
L1129:
  %t776 = load i32, ptr %t7
  switch i32 %t776, label %L1130 [ i32 1, label %L1131 i32 2, label %L1132 i32 3, label %L1133 i32 4, label %L1134 ]
L1134:
  store i32 3, ptr %t7
  invoke void @sparrow__client__destination.finalize(ptr %first_where_s12451)
          to label %L1135 unwind label %L1128
L1135:
  br label %L1129
L1133:
  store i32 2, ptr %t7
  invoke void @sparrow__client__destination.finalize(ptr %where_s12450)
          to label %L1136 unwind label %L1128
L1136:
  br label %L1129
L1132:
  store i32 1, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %payload_s12449)
          to label %L1137 unwind label %L1128
L1137:
  br label %L1129
L1131:
  store i32 0, ptr %t7
  invoke void @sparrow__strings__str_unbound.finalize(ptr %verb_s12448)
          to label %L1138 unwind label %L1128
L1138:
  br label %L1129
L1128:
  %t785 = landingpad { ptr, i32 }
          cleanup
  br label %L1127
L1126:
  store i8 1, ptr @__finalize_failed
  br label %L1129
L1130:
  %t786 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t787 = icmp ne i8 %t786, 0
  br i1 %t787, label %L1139, label %L1140, !prof !0
L1139:
  br label %L1124  ; a Finalize propagated an exception
L1140:
  %ss.mark.held.788 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.788)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Clean_Up (nested)
  ; [sparrow-client.adb:554:7]
; ============================================================
define internal void @clean_up_s12457(ptr %__parent_frame) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1142, label %L1141, !prof !1  ; stack extent probe
L1141:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1142
L1142:
  %__frame.own_trust_s12446 = getelementptr i8, ptr %__parent_frame, i64 16
  ; [sparrow-client.adb:555:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Open (function)
  %t6 = call i8 @sparrow__tls__is_open_s3542379335(ptr %__frame.own_trust_s12446)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L1144, label %L1145  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1144:
  ; [sparrow-client.adb:556:13]
  ; CALL Close
  ; apply Close (procedure)
  call void @sparrow__tls__close_s4137191494(ptr %__frame.own_trust_s12446)
  br label %L1143
L1145:
  br label %L1143
  ; -- END IF
L1143:
  ret void
}


; ============================================================
; FUNCTION Request (nested)
  ; [sparrow-client.adb:535:7]
; ============================================================
define internal {ptr, ptr} @request_s12452(ptr %__parent_frame) {
entry:
  %verb_text_s12453 = alloca {ptr, ptr}
  %content_text_s12454 = alloca {ptr, ptr}
  %same_origin_s12455 = alloca i8, align 4
  %own_lines_s12456 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t84 = alloca i8
  %t93 = alloca i8
  %t169 = alloca i8
  %t178 = alloca i8
  %t269 = alloca i8
  %t278 = alloca i8
  %t366 = alloca i1  ; membership choices
  %t398 = alloca i1  ; whether the elements agree
  %t438 = alloca i1  ; whether the elements agree
  %t478 = alloca i1  ; whether the elements agree
  %t524 = alloca i8
  %t533 = alloca i8
  %t635 = alloca i8
  %t644 = alloca i8
  %t665 = alloca i8
  %t674 = alloca i8
  %t713 = alloca i8
  %t722 = alloca i8
  %t737 = alloca i8
  %t746 = alloca i8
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
  %__frame.media_type_s12441 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.lines_s12447 = getelementptr i8, ptr %__parent_frame, i64 232
  %__frame.verb_s12448 = getelementptr i8, ptr %__parent_frame, i64 248
  %__frame.payload_s12449 = getelementptr i8, ptr %__parent_frame, i64 272
  %__frame.where_s12450 = getelementptr i8, ptr %__parent_frame, i64 296
  %__frame.first_where_s12451 = getelementptr i8, ptr %__parent_frame, i64 400
  ; [sparrow-client.adb:536:10]
  ; CONST Verb_Text : {ptr, ptr}
  ; apply To_Str (function)
  %t6 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %__frame.verb_s12448)
  store {ptr, ptr} %t6, ptr %verb_text_s12453  ; the object IS the result
  ; [sparrow-client.adb:537:10]
  ; CONST Content_Text : {ptr, ptr}
  ; apply To_Str (function)
  %t8 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %__frame.payload_s12449)
  store {ptr, ptr} %t8, ptr %content_text_s12454  ; the object IS the result
  ; [sparrow-client.adb:538:10]
  ; CONST Same_Origin : i8
  %t10 = getelementptr i8, ptr %__frame.where_s12450, i64 53  ; field
  %t12 = getelementptr i8, ptr %__frame.first_where_s12451, i64 53  ; field
  %t13 = call i8 @sparrow__strings___3d_s2478752434(ptr %t10, ptr %t12)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t13, ptr %same_origin_s12455
  ; [sparrow-client.adb:539:10]
  ; CONST Own_Lines : {ptr, ptr}
  ; [sparrow-client.adb:539:42]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t14 = load i8, ptr %same_origin_s12455, !range !11
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L1149, label %L1150  ; IF expression condition
L1149:
  %t16 = load {ptr, ptr}, ptr %__frame.lines_s12447
  br label %L1151
L1151:
  br label %L1148
L1150:
  %t17 = getelementptr [0 x i8], ptr @.str62, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd57, 1
  br label %L1152
L1152:
  br label %L1148
L1148:
  %t20 = phi {ptr, ptr} [ %t16, %L1151 ], [ %fat, %L1152 ]
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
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
  %stack.now.33 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.34 = ptrtoint ptr %stack.now.33 to i64
  %frame.reaches = sub i64 %stack.now.addr.34, %t32  ; where this frame reaches
  %stack.floor.36 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.37 = icmp ugt i64 %frame.reaches, %stack.floor.36
  br i1 %stack.fits.37, label %L1154, label %L1153, !prof !1  ; stack extent probe
L1153:
  call void @__ada_stack_check(i64 %t32)  ; storage exhaustion check
  br label %L1154
L1154:
  %t38 = alloca i8, i64 %t32, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t38)
  call void @llvm.memcpy.p0.p0.i64(ptr %t38, ptr %a.data, i64 %t32, i1 false)
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.40
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.41
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t38, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.43, ptr %own_lines_s12456
  ; [sparrow-client.adb:541:10]
  ; RETURN from Request
  %t44 = load {ptr, ptr}, ptr %verb_text_s12453
  %t45 = getelementptr [1 x i8], ptr @.str63, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd58, 1
  ; apply To_Str (function)
  %t49 = getelementptr i8, ptr %__frame.where_s12450, i64 29  ; field
  %t50 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t49)
  %t51 = getelementptr [9 x i8], ptr @.str64, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd59, 1
  %t56 = getelementptr [6 x i8], ptr @.str65, i64 0, i64 0
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %t56, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr @.bnd60, 1
  ; apply To_Str (function)
  %t60 = getelementptr i8, ptr %__frame.where_s12450, i64 77  ; field
  %t61 = call {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t60)
  ; [sparrow-client.adb:543:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Has_Header (function)
  %t64 = load {ptr, ptr}, ptr %own_lines_s12456
  %t65 = getelementptr [10 x i8], ptr @.str66, i64 0, i64 0
  %fat.data.66 = insertvalue {ptr, ptr} undef, ptr %t65, 0
  %fat.67 = insertvalue {ptr, ptr} %fat.data.66, ptr @.bnd61, 1
  %t68 = call i8 @sparrow__client__has_header_s3429916118({ptr, ptr} %t64, {ptr, ptr} %fat.67)
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L1156, label %L1157  ; IF expression condition
L1156:
  %t70 = getelementptr [0 x i8], ptr @.str67, i64 0, i64 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd62, 1
  br label %L1158
L1158:
  br label %L1155
L1157:
  %t73 = getelementptr [19 x i8], ptr @.str68, i64 0, i64 0
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %t73, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr @.bnd63, 1
  %a.bounds.78 = extractvalue {ptr, ptr} %fat.75, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %fat.75, 0
  store i8 13, ptr %t84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd64, 1
  %a.bounds.87 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %fat.86, 0
  store i8 10, ptr %t93
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %t93, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr @.bnd65, 1
  %a.bounds.96 = extractvalue {ptr, ptr} %fat.95, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %a.data.101 = extractvalue {ptr, ptr} %fat.95, 0
  %t102 = sext i32 %a1.first.80 to i64
  %t103 = sext i32 %a1.last.82 to i64
  %t104 = sub i64 %t103, %t102
  %t105 = add i64 %t104, 1
  %t106 = icmp sgt i64 %t102, %t103
  %t107 = select i1 %t106, i64 0, i64 %t105
  %t108 = sext i32 %a1.first.89 to i64
  %t109 = sext i32 %a1.last.91 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = add i64 %t107, %t113
  %t115 = sext i32 %a1.first.98 to i64
  %t116 = sext i32 %a1.last.100 to i64
  %t117 = sub i64 %t116, %t115
  %t118 = add i64 %t117, 1
  %t119 = icmp sgt i64 %t115, %t116
  %t120 = select i1 %t119, i64 0, i64 %t118
  %t121 = add i64 %t114, %t120
  %t122 = icmp eq i64 %t107, 0
  %t123 = select i1 %t122, i32 %a1.first.89, i32 %a1.first.80  ; result low (null-left → right's low)
  %t124 = icmp eq i64 %t114, 0
  %t125 = select i1 %t124, i32 %a1.first.98, i32 %t123  ; result low (null-left → right's low)
  %t126 = sext i32 %t125 to i64
  %t127 = add i64 %t126, %t121
  %t128 = sub i64 %t127, 1  ; low + total_len - 1
  %t129 = sext i32 %a1.last.100 to i64
  %t130 = select i1 %t124, i64 %t129, i64 %t128  ; result high (null-left → right's high)
  %t131 = icmp ne i64 %t121, 0
  %t133 = sext i32 2147483647 to i64
  %t134 = icmp sgt i64 %t130, %t133
  %t135 = and i1 %t134, %t131  ; upper-bound check (non-null result)
  br i1 %t135, label %L1159, label %L1160, !prof !0
L1159:
  br label %L1161
L1161:
  %t136 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t136)  ; catenation result upper bound exceeds index subtype
  unreachable
L1160:
  %a.block.bytes = add i64 %t121, 8  ; bounds and elements together
  %a.bounds.138 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data.83, i64 %t107, i1 false)
  %t140 = getelementptr i8, ptr %a.data.139, i64 %t107
  call void @llvm.memcpy.p0.p0.i64(ptr %t140, ptr %a.data.92, i64 %t113, i1 false)
  %t141 = add i64 %t107, %t113  ; past operand 2
  %t142 = getelementptr i8, ptr %a.data.139, i64 %t141
  call void @llvm.memcpy.p0.p0.i64(ptr %t142, ptr %a.data.101, i64 %t120, i1 false)
  %t143 = trunc i64 %t130 to i32
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  store i32 %t125, ptr %a1.first.addr.144
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  store i32 %t143, ptr %a1.last.addr.145
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr %a.bounds.138, 1
  br label %L1162
L1162:
  br label %L1155
L1155:
  %t148 = phi {ptr, ptr} [ %fat.72, %L1158 ], [ %fat.147, %L1162 ]
  ; [sparrow-client.adb:544:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Has_Header (function)
  %t149 = load {ptr, ptr}, ptr %own_lines_s12456
  %t150 = getelementptr [6 x i8], ptr @.str69, i64 0, i64 0
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %t150, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr @.bnd66, 1
  %t153 = call i8 @sparrow__client__has_header_s3429916118({ptr, ptr} %t149, {ptr, ptr} %fat.152)
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L1164, label %L1165  ; IF expression condition
L1164:
  %t155 = getelementptr [0 x i8], ptr @.str70, i64 0, i64 0
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr @.bnd67, 1
  br label %L1166
L1166:
  br label %L1163
L1165:
  %t158 = getelementptr [11 x i8], ptr @.str71, i64 0, i64 0
  %fat.data.159 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.160 = insertvalue {ptr, ptr} %fat.data.159, ptr @.bnd68, 1
  %a.bounds.163 = extractvalue {ptr, ptr} %fat.160, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %a.data.168 = extractvalue {ptr, ptr} %fat.160, 0
  store i8 13, ptr %t169
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %t169, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr @.bnd69, 1
  %a.bounds.172 = extractvalue {ptr, ptr} %fat.171, 1
  %a1.first.addr.173 = getelementptr inbounds i32, ptr %a.bounds.172, i32 0
  %a1.first.174 = load i32, ptr %a1.first.addr.173
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.172, i32 1
  %a1.last.176 = load i32, ptr %a1.last.addr.175
  %a.data.177 = extractvalue {ptr, ptr} %fat.171, 0
  store i8 10, ptr %t178
  %fat.data.179 = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat.180 = insertvalue {ptr, ptr} %fat.data.179, ptr @.bnd70, 1
  %a.bounds.181 = extractvalue {ptr, ptr} %fat.180, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.181, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %a.data.186 = extractvalue {ptr, ptr} %fat.180, 0
  %t187 = sext i32 %a1.first.165 to i64
  %t188 = sext i32 %a1.last.167 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = sext i32 %a1.first.174 to i64
  %t194 = sext i32 %a1.last.176 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %t199 = add i64 %t192, %t198
  %t200 = sext i32 %a1.first.183 to i64
  %t201 = sext i32 %a1.last.185 to i64
  %t202 = sub i64 %t201, %t200
  %t203 = add i64 %t202, 1
  %t204 = icmp sgt i64 %t200, %t201
  %t205 = select i1 %t204, i64 0, i64 %t203
  %t206 = add i64 %t199, %t205
  %t207 = icmp eq i64 %t192, 0
  %t208 = select i1 %t207, i32 %a1.first.174, i32 %a1.first.165  ; result low (null-left → right's low)
  %t209 = icmp eq i64 %t199, 0
  %t210 = select i1 %t209, i32 %a1.first.183, i32 %t208  ; result low (null-left → right's low)
  %t211 = sext i32 %t210 to i64
  %t212 = add i64 %t211, %t206
  %t213 = sub i64 %t212, 1  ; low + total_len - 1
  %t214 = sext i32 %a1.last.185 to i64
  %t215 = select i1 %t209, i64 %t214, i64 %t213  ; result high (null-left → right's high)
  %t216 = icmp ne i64 %t206, 0
  %t218 = sext i32 2147483647 to i64
  %t219 = icmp sgt i64 %t215, %t218
  %t220 = and i1 %t219, %t216  ; upper-bound check (non-null result)
  br i1 %t220, label %L1167, label %L1168, !prof !0
L1167:
  br label %L1161  ; catenation result upper bound exceeds index subtype
L1168:
  %a.block.bytes.221 = add i64 %t206, 8  ; bounds and elements together
  %a.bounds.222 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.221)
  %a.data.223 = getelementptr i8, ptr %a.bounds.222, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.223, ptr %a.data.168, i64 %t192, i1 false)
  %t224 = getelementptr i8, ptr %a.data.223, i64 %t192
  call void @llvm.memcpy.p0.p0.i64(ptr %t224, ptr %a.data.177, i64 %t198, i1 false)
  %t225 = add i64 %t192, %t198  ; past operand 2
  %t226 = getelementptr i8, ptr %a.data.223, i64 %t225
  call void @llvm.memcpy.p0.p0.i64(ptr %t226, ptr %a.data.186, i64 %t205, i1 false)
  %t227 = trunc i64 %t215 to i32
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  store i32 %t210, ptr %a1.first.addr.228
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  store i32 %t227, ptr %a1.last.addr.229
  %fat.data.230 = insertvalue {ptr, ptr} undef, ptr %a.data.223, 0
  %fat.231 = insertvalue {ptr, ptr} %fat.data.230, ptr %a.bounds.222, 1
  br label %L1169
L1169:
  br label %L1163
L1163:
  %t232 = phi {ptr, ptr} [ %fat.157, %L1166 ], [ %fat.231, %L1169 ]
  ; [sparrow-client.adb:545:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t234 = load {ptr, ptr}, ptr %content_text_s12454
  %a.bounds.235 = extractvalue {ptr, ptr} %t234, 1
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.235, i32 0
  %a1.first.237 = load i32, ptr %a1.first.addr.236
  %a1.last.addr.238 = getelementptr inbounds i32, ptr %a.bounds.235, i32 1
  %a1.last.239 = load i32, ptr %a1.last.addr.238
  %t240 = sext i32 %a1.first.237 to i64
  %t241 = sext i32 %a1.last.239 to i64
  %t242 = sub i64 %t241, %t240
  %t243 = add i64 %t242, 1
  %t244 = icmp sgt i64 %t240, %t241
  %t245 = select i1 %t244, i64 0, i64 %t243
  %t246 = add i32 0, 0
  %t248 = sext i32 %t246 to i64
  %t247 = icmp sgt i64 %t245, %t248
  %t249 = zext i1 %t247 to i8
  %t250 = icmp ne i8 %t249, 0
  br i1 %t250, label %L1171, label %L1172  ; IF expression condition
L1171:
  %t251 = getelementptr [14 x i8], ptr @.str72, i64 0, i64 0
  %fat.data.252 = insertvalue {ptr, ptr} undef, ptr %t251, 0
  %fat.253 = insertvalue {ptr, ptr} %fat.data.252, ptr @.bnd71, 1
  %t254 = load {ptr, ptr}, ptr %__frame.media_type_s12441
  %a.bounds.257 = extractvalue {ptr, ptr} %fat.253, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %a.data.262 = extractvalue {ptr, ptr} %fat.253, 0
  %a.bounds.263 = extractvalue {ptr, ptr} %t254, 1
  %a1.first.addr.264 = getelementptr inbounds i32, ptr %a.bounds.263, i32 0
  %a1.first.265 = load i32, ptr %a1.first.addr.264
  %a1.last.addr.266 = getelementptr inbounds i32, ptr %a.bounds.263, i32 1
  %a1.last.267 = load i32, ptr %a1.last.addr.266
  %a.data.268 = extractvalue {ptr, ptr} %t254, 0
  store i8 13, ptr %t269
  %fat.data.270 = insertvalue {ptr, ptr} undef, ptr %t269, 0
  %fat.271 = insertvalue {ptr, ptr} %fat.data.270, ptr @.bnd72, 1
  %a.bounds.272 = extractvalue {ptr, ptr} %fat.271, 1
  %a1.first.addr.273 = getelementptr inbounds i32, ptr %a.bounds.272, i32 0
  %a1.first.274 = load i32, ptr %a1.first.addr.273
  %a1.last.addr.275 = getelementptr inbounds i32, ptr %a.bounds.272, i32 1
  %a1.last.276 = load i32, ptr %a1.last.addr.275
  %a.data.277 = extractvalue {ptr, ptr} %fat.271, 0
  store i8 10, ptr %t278
  %fat.data.279 = insertvalue {ptr, ptr} undef, ptr %t278, 0
  %fat.280 = insertvalue {ptr, ptr} %fat.data.279, ptr @.bnd73, 1
  %a.bounds.281 = extractvalue {ptr, ptr} %fat.280, 1
  %a1.first.addr.282 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  %a1.first.283 = load i32, ptr %a1.first.addr.282
  %a1.last.addr.284 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  %a1.last.285 = load i32, ptr %a1.last.addr.284
  %a.data.286 = extractvalue {ptr, ptr} %fat.280, 0
  %t287 = sext i32 %a1.first.259 to i64
  %t288 = sext i32 %a1.last.261 to i64
  %t289 = sub i64 %t288, %t287
  %t290 = add i64 %t289, 1
  %t291 = icmp sgt i64 %t287, %t288
  %t292 = select i1 %t291, i64 0, i64 %t290
  %t293 = sext i32 %a1.first.265 to i64
  %t294 = sext i32 %a1.last.267 to i64
  %t295 = sub i64 %t294, %t293
  %t296 = add i64 %t295, 1
  %t297 = icmp sgt i64 %t293, %t294
  %t298 = select i1 %t297, i64 0, i64 %t296
  %t299 = add i64 %t292, %t298
  %t300 = sext i32 %a1.first.274 to i64
  %t301 = sext i32 %a1.last.276 to i64
  %t302 = sub i64 %t301, %t300
  %t303 = add i64 %t302, 1
  %t304 = icmp sgt i64 %t300, %t301
  %t305 = select i1 %t304, i64 0, i64 %t303
  %t306 = add i64 %t299, %t305
  %t307 = sext i32 %a1.first.283 to i64
  %t308 = sext i32 %a1.last.285 to i64
  %t309 = sub i64 %t308, %t307
  %t310 = add i64 %t309, 1
  %t311 = icmp sgt i64 %t307, %t308
  %t312 = select i1 %t311, i64 0, i64 %t310
  %t313 = add i64 %t306, %t312
  %t314 = icmp eq i64 %t292, 0
  %t315 = select i1 %t314, i32 %a1.first.265, i32 %a1.first.259  ; result low (null-left → right's low)
  %t316 = icmp eq i64 %t299, 0
  %t317 = select i1 %t316, i32 %a1.first.274, i32 %t315  ; result low (null-left → right's low)
  %t318 = icmp eq i64 %t306, 0
  %t319 = select i1 %t318, i32 %a1.first.283, i32 %t317  ; result low (null-left → right's low)
  %t320 = sext i32 %t319 to i64
  %t321 = add i64 %t320, %t313
  %t322 = sub i64 %t321, 1  ; low + total_len - 1
  %t323 = sext i32 %a1.last.285 to i64
  %t324 = select i1 %t318, i64 %t323, i64 %t322  ; result high (null-left → right's high)
  %t325 = icmp ne i64 %t313, 0
  %t327 = sext i32 2147483647 to i64
  %t328 = icmp sgt i64 %t324, %t327
  %t329 = and i1 %t328, %t325  ; upper-bound check (non-null result)
  br i1 %t329, label %L1173, label %L1174, !prof !0
L1173:
  br label %L1161  ; catenation result upper bound exceeds index subtype
L1174:
  %a.block.bytes.330 = add i64 %t313, 8  ; bounds and elements together
  %a.bounds.331 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.330)
  %a.data.332 = getelementptr i8, ptr %a.bounds.331, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.332, ptr %a.data.262, i64 %t292, i1 false)
  %t333 = getelementptr i8, ptr %a.data.332, i64 %t292
  call void @llvm.memcpy.p0.p0.i64(ptr %t333, ptr %a.data.268, i64 %t298, i1 false)
  %t334 = add i64 %t292, %t298  ; past operand 2
  %t335 = getelementptr i8, ptr %a.data.332, i64 %t334
  call void @llvm.memcpy.p0.p0.i64(ptr %t335, ptr %a.data.277, i64 %t305, i1 false)
  %t336 = add i64 %t334, %t305  ; past operand 3
  %t337 = getelementptr i8, ptr %a.data.332, i64 %t336
  call void @llvm.memcpy.p0.p0.i64(ptr %t337, ptr %a.data.286, i64 %t312, i1 false)
  %t338 = trunc i64 %t324 to i32
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.331, i32 0
  store i32 %t319, ptr %a1.first.addr.339
  %a1.last.addr.340 = getelementptr inbounds i32, ptr %a.bounds.331, i32 1
  store i32 %t338, ptr %a1.last.addr.340
  %fat.data.341 = insertvalue {ptr, ptr} undef, ptr %a.data.332, 0
  %fat.342 = insertvalue {ptr, ptr} %fat.data.341, ptr %a.bounds.331, 1
  br label %L1175
L1175:
  br label %L1170
L1172:
  %t343 = getelementptr [0 x i8], ptr @.str73, i64 0, i64 0
  %fat.data.344 = insertvalue {ptr, ptr} undef, ptr %t343, 0
  %fat.345 = insertvalue {ptr, ptr} %fat.data.344, ptr @.bnd74, 1
  br label %L1176
L1176:
  br label %L1170
L1170:
  %t346 = phi {ptr, ptr} [ %fat.342, %L1175 ], [ %fat.345, %L1176 ]
  ; [sparrow-client.adb:546:15]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t348 = load {ptr, ptr}, ptr %content_text_s12454
  %a.bounds.349 = extractvalue {ptr, ptr} %t348, 1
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
  %t360 = add i32 0, 0
  %t362 = sext i32 %t360 to i64
  %t361 = icmp sgt i64 %t359, %t362
  %t363 = zext i1 %t361 to i8
  %t364 = icmp ne i8 %t363, 0
  br label %Lorelse_check1180
Lorelse_check1180:
  br i1 %t364, label %Lorelse_done1179, label %Lorelse_right1178
Lorelse_right1178:
  %t365 = load {ptr, ptr}, ptr %verb_text_s12453
  store i1 true, ptr %t366
  %t367 = getelementptr [4 x i8], ptr @.str74, i64 0, i64 0
  %fat.data.368 = insertvalue {ptr, ptr} undef, ptr %t367, 0
  %fat.369 = insertvalue {ptr, ptr} %fat.data.368, ptr @.bnd75, 1
  %a.bounds.370 = extractvalue {ptr, ptr} %t365, 1
  %a1.first.addr.371 = getelementptr inbounds i32, ptr %a.bounds.370, i32 0
  %a1.first.372 = load i32, ptr %a1.first.addr.371
  %a1.last.addr.373 = getelementptr inbounds i32, ptr %a.bounds.370, i32 1
  %a1.last.374 = load i32, ptr %a1.last.addr.373
  %t375 = sext i32 %a1.first.372 to i64
  %t376 = sext i32 %a1.last.374 to i64
  %t377 = sub i64 %t376, %t375
  %t378 = add i64 %t377, 1
  %t379 = icmp sgt i64 %t375, %t376
  %t380 = select i1 %t379, i64 0, i64 %t378
  %a.bounds.381 = extractvalue {ptr, ptr} %fat.369, 1
  %a1.first.addr.382 = getelementptr inbounds i32, ptr %a.bounds.381, i32 0
  %a1.first.383 = load i32, ptr %a1.first.addr.382
  %a1.last.addr.384 = getelementptr inbounds i32, ptr %a.bounds.381, i32 1
  %a1.last.385 = load i32, ptr %a1.last.addr.384
  %t386 = sext i32 %a1.first.383 to i64
  %t387 = sext i32 %a1.last.385 to i64
  %t388 = sub i64 %t387, %t386
  %t389 = add i64 %t388, 1
  %t390 = icmp sgt i64 %t386, %t387
  %t391 = select i1 %t390, i64 0, i64 %t389
  %t392 = icmp eq i64 %t380, %t391
  %a.data.393 = extractvalue {ptr, ptr} %t365, 0
  %a.data.394 = extractvalue {ptr, ptr} %fat.369, 0
  %t395 = icmp eq i64 %t380, 0
  %t396 = icmp eq i64 %t391, 0
  %t397 = and i1 %t395, %t396
  store i1 %t392, ptr %t398
  br i1 %t392, label %L1182, label %L1183
L1182:
  %t399 = call i32 @memcmp (ptr %a.data.393, ptr %a.data.394, i64 %t380)
  %t400 = icmp eq i32 %t399, 0
  store i1 %t400, ptr %t398
  br label %L1183
L1183:
  %t401 = load i1, ptr %t398
  %t402 = or i1 %t397, %t401
  %t403 = xor i1 %t402, 1
  %t404 = load i1, ptr %t366
  %t405 = and i1 %t404, %t403
  store i1 %t405, ptr %t366
  %t406 = load i1, ptr %t366
  br i1 %t406, label %L1184, label %L1181  ; try the next choice while none has matched
L1184:
  %t407 = getelementptr [3 x i8], ptr @.str75, i64 0, i64 0
  %fat.data.408 = insertvalue {ptr, ptr} undef, ptr %t407, 0
  %fat.409 = insertvalue {ptr, ptr} %fat.data.408, ptr @.bnd76, 1
  %a.bounds.410 = extractvalue {ptr, ptr} %t365, 1
  %a1.first.addr.411 = getelementptr inbounds i32, ptr %a.bounds.410, i32 0
  %a1.first.412 = load i32, ptr %a1.first.addr.411
  %a1.last.addr.413 = getelementptr inbounds i32, ptr %a.bounds.410, i32 1
  %a1.last.414 = load i32, ptr %a1.last.addr.413
  %t415 = sext i32 %a1.first.412 to i64
  %t416 = sext i32 %a1.last.414 to i64
  %t417 = sub i64 %t416, %t415
  %t418 = add i64 %t417, 1
  %t419 = icmp sgt i64 %t415, %t416
  %t420 = select i1 %t419, i64 0, i64 %t418
  %a.bounds.421 = extractvalue {ptr, ptr} %fat.409, 1
  %a1.first.addr.422 = getelementptr inbounds i32, ptr %a.bounds.421, i32 0
  %a1.first.423 = load i32, ptr %a1.first.addr.422
  %a1.last.addr.424 = getelementptr inbounds i32, ptr %a.bounds.421, i32 1
  %a1.last.425 = load i32, ptr %a1.last.addr.424
  %t426 = sext i32 %a1.first.423 to i64
  %t427 = sext i32 %a1.last.425 to i64
  %t428 = sub i64 %t427, %t426
  %t429 = add i64 %t428, 1
  %t430 = icmp sgt i64 %t426, %t427
  %t431 = select i1 %t430, i64 0, i64 %t429
  %t432 = icmp eq i64 %t420, %t431
  %a.data.433 = extractvalue {ptr, ptr} %t365, 0
  %a.data.434 = extractvalue {ptr, ptr} %fat.409, 0
  %t435 = icmp eq i64 %t420, 0
  %t436 = icmp eq i64 %t431, 0
  %t437 = and i1 %t435, %t436
  store i1 %t432, ptr %t438
  br i1 %t432, label %L1185, label %L1186
L1185:
  %t439 = call i32 @memcmp (ptr %a.data.433, ptr %a.data.434, i64 %t420)
  %t440 = icmp eq i32 %t439, 0
  store i1 %t440, ptr %t438
  br label %L1186
L1186:
  %t441 = load i1, ptr %t438
  %t442 = or i1 %t437, %t441
  %t443 = xor i1 %t442, 1
  %t444 = load i1, ptr %t366
  %t445 = and i1 %t444, %t443
  store i1 %t445, ptr %t366
  %t446 = load i1, ptr %t366
  br i1 %t446, label %L1187, label %L1181  ; try the next choice while none has matched
L1187:
  %t447 = getelementptr [5 x i8], ptr @.str76, i64 0, i64 0
  %fat.data.448 = insertvalue {ptr, ptr} undef, ptr %t447, 0
  %fat.449 = insertvalue {ptr, ptr} %fat.data.448, ptr @.bnd77, 1
  %a.bounds.450 = extractvalue {ptr, ptr} %t365, 1
  %a1.first.addr.451 = getelementptr inbounds i32, ptr %a.bounds.450, i32 0
  %a1.first.452 = load i32, ptr %a1.first.addr.451
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.450, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %t455 = sext i32 %a1.first.452 to i64
  %t456 = sext i32 %a1.last.454 to i64
  %t457 = sub i64 %t456, %t455
  %t458 = add i64 %t457, 1
  %t459 = icmp sgt i64 %t455, %t456
  %t460 = select i1 %t459, i64 0, i64 %t458
  %a.bounds.461 = extractvalue {ptr, ptr} %fat.449, 1
  %a1.first.addr.462 = getelementptr inbounds i32, ptr %a.bounds.461, i32 0
  %a1.first.463 = load i32, ptr %a1.first.addr.462
  %a1.last.addr.464 = getelementptr inbounds i32, ptr %a.bounds.461, i32 1
  %a1.last.465 = load i32, ptr %a1.last.addr.464
  %t466 = sext i32 %a1.first.463 to i64
  %t467 = sext i32 %a1.last.465 to i64
  %t468 = sub i64 %t467, %t466
  %t469 = add i64 %t468, 1
  %t470 = icmp sgt i64 %t466, %t467
  %t471 = select i1 %t470, i64 0, i64 %t469
  %t472 = icmp eq i64 %t460, %t471
  %a.data.473 = extractvalue {ptr, ptr} %t365, 0
  %a.data.474 = extractvalue {ptr, ptr} %fat.449, 0
  %t475 = icmp eq i64 %t460, 0
  %t476 = icmp eq i64 %t471, 0
  %t477 = and i1 %t475, %t476
  store i1 %t472, ptr %t478
  br i1 %t472, label %L1188, label %L1189
L1188:
  %t479 = call i32 @memcmp (ptr %a.data.473, ptr %a.data.474, i64 %t460)
  %t480 = icmp eq i32 %t479, 0
  store i1 %t480, ptr %t478
  br label %L1189
L1189:
  %t481 = load i1, ptr %t478
  %t482 = or i1 %t477, %t481
  %t483 = xor i1 %t482, 1
  %t484 = load i1, ptr %t366
  %t485 = and i1 %t484, %t483
  store i1 %t485, ptr %t366
  br label %L1181
L1181:
  %t486 = load i1, ptr %t366
  %t487 = xor i1 %t486, 1
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Lorelse_merge1190
Lorelse_merge1190:
  br label %Lorelse_done1179
Lorelse_done1179:
  %t490 = phi i1 [ true, %Lorelse_check1180 ], [ %t489, %Lorelse_merge1190 ]
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br i1 %t492, label %L1191, label %L1192  ; IF expression condition
L1191:
  %t493 = getelementptr [16 x i8], ptr @.str77, i64 0, i64 0
  %fat.data.494 = insertvalue {ptr, ptr} undef, ptr %t493, 0
  %fat.495 = insertvalue {ptr, ptr} %fat.data.494, ptr @.bnd78, 1
  ; apply Image (function)
  ; apply Long (type conversion)
  %t497 = load {ptr, ptr}, ptr %content_text_s12454
  %a.bounds.498 = extractvalue {ptr, ptr} %t497, 1
  %a1.first.addr.499 = getelementptr inbounds i32, ptr %a.bounds.498, i32 0
  %a1.first.500 = load i32, ptr %a1.first.addr.499
  %a1.last.addr.501 = getelementptr inbounds i32, ptr %a.bounds.498, i32 1
  %a1.last.502 = load i32, ptr %a1.last.addr.501
  %t503 = sext i32 %a1.first.500 to i64
  %t504 = sext i32 %a1.last.502 to i64
  %t505 = sub i64 %t504, %t503
  %t506 = add i64 %t505, 1
  %t507 = icmp sgt i64 %t503, %t504
  %t508 = select i1 %t507, i64 0, i64 %t506
  %t509 = call {ptr, ptr} @sparrow__strings__image_s3903280918(i64 %t508)
  %a.bounds.512 = extractvalue {ptr, ptr} %fat.495, 1
  %a1.first.addr.513 = getelementptr inbounds i32, ptr %a.bounds.512, i32 0
  %a1.first.514 = load i32, ptr %a1.first.addr.513
  %a1.last.addr.515 = getelementptr inbounds i32, ptr %a.bounds.512, i32 1
  %a1.last.516 = load i32, ptr %a1.last.addr.515
  %a.data.517 = extractvalue {ptr, ptr} %fat.495, 0
  %a.bounds.518 = extractvalue {ptr, ptr} %t509, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %a1.last.addr.521 = getelementptr inbounds i32, ptr %a.bounds.518, i32 1
  %a1.last.522 = load i32, ptr %a1.last.addr.521
  %a.data.523 = extractvalue {ptr, ptr} %t509, 0
  store i8 13, ptr %t524
  %fat.data.525 = insertvalue {ptr, ptr} undef, ptr %t524, 0
  %fat.526 = insertvalue {ptr, ptr} %fat.data.525, ptr @.bnd79, 1
  %a.bounds.527 = extractvalue {ptr, ptr} %fat.526, 1
  %a1.first.addr.528 = getelementptr inbounds i32, ptr %a.bounds.527, i32 0
  %a1.first.529 = load i32, ptr %a1.first.addr.528
  %a1.last.addr.530 = getelementptr inbounds i32, ptr %a.bounds.527, i32 1
  %a1.last.531 = load i32, ptr %a1.last.addr.530
  %a.data.532 = extractvalue {ptr, ptr} %fat.526, 0
  store i8 10, ptr %t533
  %fat.data.534 = insertvalue {ptr, ptr} undef, ptr %t533, 0
  %fat.535 = insertvalue {ptr, ptr} %fat.data.534, ptr @.bnd80, 1
  %a.bounds.536 = extractvalue {ptr, ptr} %fat.535, 1
  %a1.first.addr.537 = getelementptr inbounds i32, ptr %a.bounds.536, i32 0
  %a1.first.538 = load i32, ptr %a1.first.addr.537
  %a1.last.addr.539 = getelementptr inbounds i32, ptr %a.bounds.536, i32 1
  %a1.last.540 = load i32, ptr %a1.last.addr.539
  %a.data.541 = extractvalue {ptr, ptr} %fat.535, 0
  %t542 = sext i32 %a1.first.514 to i64
  %t543 = sext i32 %a1.last.516 to i64
  %t544 = sub i64 %t543, %t542
  %t545 = add i64 %t544, 1
  %t546 = icmp sgt i64 %t542, %t543
  %t547 = select i1 %t546, i64 0, i64 %t545
  %t548 = sext i32 %a1.first.520 to i64
  %t549 = sext i32 %a1.last.522 to i64
  %t550 = sub i64 %t549, %t548
  %t551 = add i64 %t550, 1
  %t552 = icmp sgt i64 %t548, %t549
  %t553 = select i1 %t552, i64 0, i64 %t551
  %t554 = add i64 %t547, %t553
  %t555 = sext i32 %a1.first.529 to i64
  %t556 = sext i32 %a1.last.531 to i64
  %t557 = sub i64 %t556, %t555
  %t558 = add i64 %t557, 1
  %t559 = icmp sgt i64 %t555, %t556
  %t560 = select i1 %t559, i64 0, i64 %t558
  %t561 = add i64 %t554, %t560
  %t562 = sext i32 %a1.first.538 to i64
  %t563 = sext i32 %a1.last.540 to i64
  %t564 = sub i64 %t563, %t562
  %t565 = add i64 %t564, 1
  %t566 = icmp sgt i64 %t562, %t563
  %t567 = select i1 %t566, i64 0, i64 %t565
  %t568 = add i64 %t561, %t567
  %t569 = icmp eq i64 %t547, 0
  %t570 = select i1 %t569, i32 %a1.first.520, i32 %a1.first.514  ; result low (null-left → right's low)
  %t571 = icmp eq i64 %t554, 0
  %t572 = select i1 %t571, i32 %a1.first.529, i32 %t570  ; result low (null-left → right's low)
  %t573 = icmp eq i64 %t561, 0
  %t574 = select i1 %t573, i32 %a1.first.538, i32 %t572  ; result low (null-left → right's low)
  %t575 = sext i32 %t574 to i64
  %t576 = add i64 %t575, %t568
  %t577 = sub i64 %t576, 1  ; low + total_len - 1
  %t578 = sext i32 %a1.last.540 to i64
  %t579 = select i1 %t573, i64 %t578, i64 %t577  ; result high (null-left → right's high)
  %t580 = icmp ne i64 %t568, 0
  %t582 = sext i32 2147483647 to i64
  %t583 = icmp sgt i64 %t579, %t582
  %t584 = and i1 %t583, %t580  ; upper-bound check (non-null result)
  br i1 %t584, label %L1193, label %L1194, !prof !0
L1193:
  br label %L1161  ; catenation result upper bound exceeds index subtype
L1194:
  %a.block.bytes.585 = add i64 %t568, 8  ; bounds and elements together
  %a.bounds.586 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.585)
  %a.data.587 = getelementptr i8, ptr %a.bounds.586, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.587, ptr %a.data.517, i64 %t547, i1 false)
  %t588 = getelementptr i8, ptr %a.data.587, i64 %t547
  call void @llvm.memcpy.p0.p0.i64(ptr %t588, ptr %a.data.523, i64 %t553, i1 false)
  %t589 = add i64 %t547, %t553  ; past operand 2
  %t590 = getelementptr i8, ptr %a.data.587, i64 %t589
  call void @llvm.memcpy.p0.p0.i64(ptr %t590, ptr %a.data.532, i64 %t560, i1 false)
  %t591 = add i64 %t589, %t560  ; past operand 3
  %t592 = getelementptr i8, ptr %a.data.587, i64 %t591
  call void @llvm.memcpy.p0.p0.i64(ptr %t592, ptr %a.data.541, i64 %t567, i1 false)
  %t593 = trunc i64 %t579 to i32
  %a1.first.addr.594 = getelementptr inbounds i32, ptr %a.bounds.586, i32 0
  store i32 %t574, ptr %a1.first.addr.594
  %a1.last.addr.595 = getelementptr inbounds i32, ptr %a.bounds.586, i32 1
  store i32 %t593, ptr %a1.last.addr.595
  %fat.data.596 = insertvalue {ptr, ptr} undef, ptr %a.data.587, 0
  %fat.597 = insertvalue {ptr, ptr} %fat.data.596, ptr %a.bounds.586, 1
  br label %L1195
L1195:
  br label %L1177
L1192:
  %t598 = getelementptr [0 x i8], ptr @.str78, i64 0, i64 0
  %fat.data.599 = insertvalue {ptr, ptr} undef, ptr %t598, 0
  %fat.600 = insertvalue {ptr, ptr} %fat.data.599, ptr @.bnd81, 1
  br label %L1196
L1196:
  br label %L1177
L1177:
  %t601 = phi {ptr, ptr} [ %fat.597, %L1195 ], [ %fat.600, %L1196 ]
  %t602 = getelementptr [17 x i8], ptr @.str79, i64 0, i64 0
  %fat.data.603 = insertvalue {ptr, ptr} undef, ptr %t602, 0
  %fat.604 = insertvalue {ptr, ptr} %fat.data.603, ptr @.bnd82, 1
  %t607 = load {ptr, ptr}, ptr %own_lines_s12456
  %t610 = load {ptr, ptr}, ptr %content_text_s12454
  %a.bounds.611 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.612 = getelementptr inbounds i32, ptr %a.bounds.611, i32 0
  %a1.first.613 = load i32, ptr %a1.first.addr.612
  %a1.last.addr.614 = getelementptr inbounds i32, ptr %a.bounds.611, i32 1
  %a1.last.615 = load i32, ptr %a1.last.addr.614
  %a.data.616 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.617 = extractvalue {ptr, ptr} %fat.47, 1
  %a1.first.addr.618 = getelementptr inbounds i32, ptr %a.bounds.617, i32 0
  %a1.first.619 = load i32, ptr %a1.first.addr.618
  %a1.last.addr.620 = getelementptr inbounds i32, ptr %a.bounds.617, i32 1
  %a1.last.621 = load i32, ptr %a1.last.addr.620
  %a.data.622 = extractvalue {ptr, ptr} %fat.47, 0
  %a.bounds.623 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.624 = getelementptr inbounds i32, ptr %a.bounds.623, i32 0
  %a1.first.625 = load i32, ptr %a1.first.addr.624
  %a1.last.addr.626 = getelementptr inbounds i32, ptr %a.bounds.623, i32 1
  %a1.last.627 = load i32, ptr %a1.last.addr.626
  %a.data.628 = extractvalue {ptr, ptr} %t50, 0
  %a.bounds.629 = extractvalue {ptr, ptr} %fat.53, 1
  %a1.first.addr.630 = getelementptr inbounds i32, ptr %a.bounds.629, i32 0
  %a1.first.631 = load i32, ptr %a1.first.addr.630
  %a1.last.addr.632 = getelementptr inbounds i32, ptr %a.bounds.629, i32 1
  %a1.last.633 = load i32, ptr %a1.last.addr.632
  %a.data.634 = extractvalue {ptr, ptr} %fat.53, 0
  store i8 13, ptr %t635
  %fat.data.636 = insertvalue {ptr, ptr} undef, ptr %t635, 0
  %fat.637 = insertvalue {ptr, ptr} %fat.data.636, ptr @.bnd83, 1
  %a.bounds.638 = extractvalue {ptr, ptr} %fat.637, 1
  %a1.first.addr.639 = getelementptr inbounds i32, ptr %a.bounds.638, i32 0
  %a1.first.640 = load i32, ptr %a1.first.addr.639
  %a1.last.addr.641 = getelementptr inbounds i32, ptr %a.bounds.638, i32 1
  %a1.last.642 = load i32, ptr %a1.last.addr.641
  %a.data.643 = extractvalue {ptr, ptr} %fat.637, 0
  store i8 10, ptr %t644
  %fat.data.645 = insertvalue {ptr, ptr} undef, ptr %t644, 0
  %fat.646 = insertvalue {ptr, ptr} %fat.data.645, ptr @.bnd84, 1
  %a.bounds.647 = extractvalue {ptr, ptr} %fat.646, 1
  %a1.first.addr.648 = getelementptr inbounds i32, ptr %a.bounds.647, i32 0
  %a1.first.649 = load i32, ptr %a1.first.addr.648
  %a1.last.addr.650 = getelementptr inbounds i32, ptr %a.bounds.647, i32 1
  %a1.last.651 = load i32, ptr %a1.last.addr.650
  %a.data.652 = extractvalue {ptr, ptr} %fat.646, 0
  %a.bounds.653 = extractvalue {ptr, ptr} %fat.58, 1
  %a1.first.addr.654 = getelementptr inbounds i32, ptr %a.bounds.653, i32 0
  %a1.first.655 = load i32, ptr %a1.first.addr.654
  %a1.last.addr.656 = getelementptr inbounds i32, ptr %a.bounds.653, i32 1
  %a1.last.657 = load i32, ptr %a1.last.addr.656
  %a.data.658 = extractvalue {ptr, ptr} %fat.58, 0
  %a.bounds.659 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.660 = getelementptr inbounds i32, ptr %a.bounds.659, i32 0
  %a1.first.661 = load i32, ptr %a1.first.addr.660
  %a1.last.addr.662 = getelementptr inbounds i32, ptr %a.bounds.659, i32 1
  %a1.last.663 = load i32, ptr %a1.last.addr.662
  %a.data.664 = extractvalue {ptr, ptr} %t61, 0
  store i8 13, ptr %t665
  %fat.data.666 = insertvalue {ptr, ptr} undef, ptr %t665, 0
  %fat.667 = insertvalue {ptr, ptr} %fat.data.666, ptr @.bnd85, 1
  %a.bounds.668 = extractvalue {ptr, ptr} %fat.667, 1
  %a1.first.addr.669 = getelementptr inbounds i32, ptr %a.bounds.668, i32 0
  %a1.first.670 = load i32, ptr %a1.first.addr.669
  %a1.last.addr.671 = getelementptr inbounds i32, ptr %a.bounds.668, i32 1
  %a1.last.672 = load i32, ptr %a1.last.addr.671
  %a.data.673 = extractvalue {ptr, ptr} %fat.667, 0
  store i8 10, ptr %t674
  %fat.data.675 = insertvalue {ptr, ptr} undef, ptr %t674, 0
  %fat.676 = insertvalue {ptr, ptr} %fat.data.675, ptr @.bnd86, 1
  %a.bounds.677 = extractvalue {ptr, ptr} %fat.676, 1
  %a1.first.addr.678 = getelementptr inbounds i32, ptr %a.bounds.677, i32 0
  %a1.first.679 = load i32, ptr %a1.first.addr.678
  %a1.last.addr.680 = getelementptr inbounds i32, ptr %a.bounds.677, i32 1
  %a1.last.681 = load i32, ptr %a1.last.addr.680
  %a.data.682 = extractvalue {ptr, ptr} %fat.676, 0
  %a.bounds.683 = extractvalue {ptr, ptr} %t148, 1
  %a1.first.addr.684 = getelementptr inbounds i32, ptr %a.bounds.683, i32 0
  %a1.first.685 = load i32, ptr %a1.first.addr.684
  %a1.last.addr.686 = getelementptr inbounds i32, ptr %a.bounds.683, i32 1
  %a1.last.687 = load i32, ptr %a1.last.addr.686
  %a.data.688 = extractvalue {ptr, ptr} %t148, 0
  %a.bounds.689 = extractvalue {ptr, ptr} %t232, 1
  %a1.first.addr.690 = getelementptr inbounds i32, ptr %a.bounds.689, i32 0
  %a1.first.691 = load i32, ptr %a1.first.addr.690
  %a1.last.addr.692 = getelementptr inbounds i32, ptr %a.bounds.689, i32 1
  %a1.last.693 = load i32, ptr %a1.last.addr.692
  %a.data.694 = extractvalue {ptr, ptr} %t232, 0
  %a.bounds.695 = extractvalue {ptr, ptr} %t346, 1
  %a1.first.addr.696 = getelementptr inbounds i32, ptr %a.bounds.695, i32 0
  %a1.first.697 = load i32, ptr %a1.first.addr.696
  %a1.last.addr.698 = getelementptr inbounds i32, ptr %a.bounds.695, i32 1
  %a1.last.699 = load i32, ptr %a1.last.addr.698
  %a.data.700 = extractvalue {ptr, ptr} %t346, 0
  %a.bounds.701 = extractvalue {ptr, ptr} %t601, 1
  %a1.first.addr.702 = getelementptr inbounds i32, ptr %a.bounds.701, i32 0
  %a1.first.703 = load i32, ptr %a1.first.addr.702
  %a1.last.addr.704 = getelementptr inbounds i32, ptr %a.bounds.701, i32 1
  %a1.last.705 = load i32, ptr %a1.last.addr.704
  %a.data.706 = extractvalue {ptr, ptr} %t601, 0
  %a.bounds.707 = extractvalue {ptr, ptr} %fat.604, 1
  %a1.first.addr.708 = getelementptr inbounds i32, ptr %a.bounds.707, i32 0
  %a1.first.709 = load i32, ptr %a1.first.addr.708
  %a1.last.addr.710 = getelementptr inbounds i32, ptr %a.bounds.707, i32 1
  %a1.last.711 = load i32, ptr %a1.last.addr.710
  %a.data.712 = extractvalue {ptr, ptr} %fat.604, 0
  store i8 13, ptr %t713
  %fat.data.714 = insertvalue {ptr, ptr} undef, ptr %t713, 0
  %fat.715 = insertvalue {ptr, ptr} %fat.data.714, ptr @.bnd87, 1
  %a.bounds.716 = extractvalue {ptr, ptr} %fat.715, 1
  %a1.first.addr.717 = getelementptr inbounds i32, ptr %a.bounds.716, i32 0
  %a1.first.718 = load i32, ptr %a1.first.addr.717
  %a1.last.addr.719 = getelementptr inbounds i32, ptr %a.bounds.716, i32 1
  %a1.last.720 = load i32, ptr %a1.last.addr.719
  %a.data.721 = extractvalue {ptr, ptr} %fat.715, 0
  store i8 10, ptr %t722
  %fat.data.723 = insertvalue {ptr, ptr} undef, ptr %t722, 0
  %fat.724 = insertvalue {ptr, ptr} %fat.data.723, ptr @.bnd88, 1
  %a.bounds.725 = extractvalue {ptr, ptr} %fat.724, 1
  %a1.first.addr.726 = getelementptr inbounds i32, ptr %a.bounds.725, i32 0
  %a1.first.727 = load i32, ptr %a1.first.addr.726
  %a1.last.addr.728 = getelementptr inbounds i32, ptr %a.bounds.725, i32 1
  %a1.last.729 = load i32, ptr %a1.last.addr.728
  %a.data.730 = extractvalue {ptr, ptr} %fat.724, 0
  %a.bounds.731 = extractvalue {ptr, ptr} %t607, 1
  %a1.first.addr.732 = getelementptr inbounds i32, ptr %a.bounds.731, i32 0
  %a1.first.733 = load i32, ptr %a1.first.addr.732
  %a1.last.addr.734 = getelementptr inbounds i32, ptr %a.bounds.731, i32 1
  %a1.last.735 = load i32, ptr %a1.last.addr.734
  %a.data.736 = extractvalue {ptr, ptr} %t607, 0
  store i8 13, ptr %t737
  %fat.data.738 = insertvalue {ptr, ptr} undef, ptr %t737, 0
  %fat.739 = insertvalue {ptr, ptr} %fat.data.738, ptr @.bnd89, 1
  %a.bounds.740 = extractvalue {ptr, ptr} %fat.739, 1
  %a1.first.addr.741 = getelementptr inbounds i32, ptr %a.bounds.740, i32 0
  %a1.first.742 = load i32, ptr %a1.first.addr.741
  %a1.last.addr.743 = getelementptr inbounds i32, ptr %a.bounds.740, i32 1
  %a1.last.744 = load i32, ptr %a1.last.addr.743
  %a.data.745 = extractvalue {ptr, ptr} %fat.739, 0
  store i8 10, ptr %t746
  %fat.data.747 = insertvalue {ptr, ptr} undef, ptr %t746, 0
  %fat.748 = insertvalue {ptr, ptr} %fat.data.747, ptr @.bnd90, 1
  %a.bounds.749 = extractvalue {ptr, ptr} %fat.748, 1
  %a1.first.addr.750 = getelementptr inbounds i32, ptr %a.bounds.749, i32 0
  %a1.first.751 = load i32, ptr %a1.first.addr.750
  %a1.last.addr.752 = getelementptr inbounds i32, ptr %a.bounds.749, i32 1
  %a1.last.753 = load i32, ptr %a1.last.addr.752
  %a.data.754 = extractvalue {ptr, ptr} %fat.748, 0
  %a.bounds.755 = extractvalue {ptr, ptr} %t610, 1
  %a1.first.addr.756 = getelementptr inbounds i32, ptr %a.bounds.755, i32 0
  %a1.first.757 = load i32, ptr %a1.first.addr.756
  %a1.last.addr.758 = getelementptr inbounds i32, ptr %a.bounds.755, i32 1
  %a1.last.759 = load i32, ptr %a1.last.addr.758
  %a.data.760 = extractvalue {ptr, ptr} %t610, 0
  %t761 = sext i32 %a1.first.613 to i64
  %t762 = sext i32 %a1.last.615 to i64
  %t763 = sub i64 %t762, %t761
  %t764 = add i64 %t763, 1
  %t765 = icmp sgt i64 %t761, %t762
  %t766 = select i1 %t765, i64 0, i64 %t764
  %t767 = sext i32 %a1.first.619 to i64
  %t768 = sext i32 %a1.last.621 to i64
  %t769 = sub i64 %t768, %t767
  %t770 = add i64 %t769, 1
  %t771 = icmp sgt i64 %t767, %t768
  %t772 = select i1 %t771, i64 0, i64 %t770
  %t773 = add i64 %t766, %t772
  %t774 = sext i32 %a1.first.625 to i64
  %t775 = sext i32 %a1.last.627 to i64
  %t776 = sub i64 %t775, %t774
  %t777 = add i64 %t776, 1
  %t778 = icmp sgt i64 %t774, %t775
  %t779 = select i1 %t778, i64 0, i64 %t777
  %t780 = add i64 %t773, %t779
  %t781 = sext i32 %a1.first.631 to i64
  %t782 = sext i32 %a1.last.633 to i64
  %t783 = sub i64 %t782, %t781
  %t784 = add i64 %t783, 1
  %t785 = icmp sgt i64 %t781, %t782
  %t786 = select i1 %t785, i64 0, i64 %t784
  %t787 = add i64 %t780, %t786
  %t788 = sext i32 %a1.first.640 to i64
  %t789 = sext i32 %a1.last.642 to i64
  %t790 = sub i64 %t789, %t788
  %t791 = add i64 %t790, 1
  %t792 = icmp sgt i64 %t788, %t789
  %t793 = select i1 %t792, i64 0, i64 %t791
  %t794 = add i64 %t787, %t793
  %t795 = sext i32 %a1.first.649 to i64
  %t796 = sext i32 %a1.last.651 to i64
  %t797 = sub i64 %t796, %t795
  %t798 = add i64 %t797, 1
  %t799 = icmp sgt i64 %t795, %t796
  %t800 = select i1 %t799, i64 0, i64 %t798
  %t801 = add i64 %t794, %t800
  %t802 = sext i32 %a1.first.655 to i64
  %t803 = sext i32 %a1.last.657 to i64
  %t804 = sub i64 %t803, %t802
  %t805 = add i64 %t804, 1
  %t806 = icmp sgt i64 %t802, %t803
  %t807 = select i1 %t806, i64 0, i64 %t805
  %t808 = add i64 %t801, %t807
  %t809 = sext i32 %a1.first.661 to i64
  %t810 = sext i32 %a1.last.663 to i64
  %t811 = sub i64 %t810, %t809
  %t812 = add i64 %t811, 1
  %t813 = icmp sgt i64 %t809, %t810
  %t814 = select i1 %t813, i64 0, i64 %t812
  %t815 = add i64 %t808, %t814
  %t816 = sext i32 %a1.first.670 to i64
  %t817 = sext i32 %a1.last.672 to i64
  %t818 = sub i64 %t817, %t816
  %t819 = add i64 %t818, 1
  %t820 = icmp sgt i64 %t816, %t817
  %t821 = select i1 %t820, i64 0, i64 %t819
  %t822 = add i64 %t815, %t821
  %t823 = sext i32 %a1.first.679 to i64
  %t824 = sext i32 %a1.last.681 to i64
  %t825 = sub i64 %t824, %t823
  %t826 = add i64 %t825, 1
  %t827 = icmp sgt i64 %t823, %t824
  %t828 = select i1 %t827, i64 0, i64 %t826
  %t829 = add i64 %t822, %t828
  %t830 = sext i32 %a1.first.685 to i64
  %t831 = sext i32 %a1.last.687 to i64
  %t832 = sub i64 %t831, %t830
  %t833 = add i64 %t832, 1
  %t834 = icmp sgt i64 %t830, %t831
  %t835 = select i1 %t834, i64 0, i64 %t833
  %t836 = add i64 %t829, %t835
  %t837 = sext i32 %a1.first.691 to i64
  %t838 = sext i32 %a1.last.693 to i64
  %t839 = sub i64 %t838, %t837
  %t840 = add i64 %t839, 1
  %t841 = icmp sgt i64 %t837, %t838
  %t842 = select i1 %t841, i64 0, i64 %t840
  %t843 = add i64 %t836, %t842
  %t844 = sext i32 %a1.first.697 to i64
  %t845 = sext i32 %a1.last.699 to i64
  %t846 = sub i64 %t845, %t844
  %t847 = add i64 %t846, 1
  %t848 = icmp sgt i64 %t844, %t845
  %t849 = select i1 %t848, i64 0, i64 %t847
  %t850 = add i64 %t843, %t849
  %t851 = sext i32 %a1.first.703 to i64
  %t852 = sext i32 %a1.last.705 to i64
  %t853 = sub i64 %t852, %t851
  %t854 = add i64 %t853, 1
  %t855 = icmp sgt i64 %t851, %t852
  %t856 = select i1 %t855, i64 0, i64 %t854
  %t857 = add i64 %t850, %t856
  %t858 = sext i32 %a1.first.709 to i64
  %t859 = sext i32 %a1.last.711 to i64
  %t860 = sub i64 %t859, %t858
  %t861 = add i64 %t860, 1
  %t862 = icmp sgt i64 %t858, %t859
  %t863 = select i1 %t862, i64 0, i64 %t861
  %t864 = add i64 %t857, %t863
  %t865 = sext i32 %a1.first.718 to i64
  %t866 = sext i32 %a1.last.720 to i64
  %t867 = sub i64 %t866, %t865
  %t868 = add i64 %t867, 1
  %t869 = icmp sgt i64 %t865, %t866
  %t870 = select i1 %t869, i64 0, i64 %t868
  %t871 = add i64 %t864, %t870
  %t872 = sext i32 %a1.first.727 to i64
  %t873 = sext i32 %a1.last.729 to i64
  %t874 = sub i64 %t873, %t872
  %t875 = add i64 %t874, 1
  %t876 = icmp sgt i64 %t872, %t873
  %t877 = select i1 %t876, i64 0, i64 %t875
  %t878 = add i64 %t871, %t877
  %t879 = sext i32 %a1.first.733 to i64
  %t880 = sext i32 %a1.last.735 to i64
  %t881 = sub i64 %t880, %t879
  %t882 = add i64 %t881, 1
  %t883 = icmp sgt i64 %t879, %t880
  %t884 = select i1 %t883, i64 0, i64 %t882
  %t885 = add i64 %t878, %t884
  %t886 = sext i32 %a1.first.742 to i64
  %t887 = sext i32 %a1.last.744 to i64
  %t888 = sub i64 %t887, %t886
  %t889 = add i64 %t888, 1
  %t890 = icmp sgt i64 %t886, %t887
  %t891 = select i1 %t890, i64 0, i64 %t889
  %t892 = add i64 %t885, %t891
  %t893 = sext i32 %a1.first.751 to i64
  %t894 = sext i32 %a1.last.753 to i64
  %t895 = sub i64 %t894, %t893
  %t896 = add i64 %t895, 1
  %t897 = icmp sgt i64 %t893, %t894
  %t898 = select i1 %t897, i64 0, i64 %t896
  %t899 = add i64 %t892, %t898
  %t900 = sext i32 %a1.first.757 to i64
  %t901 = sext i32 %a1.last.759 to i64
  %t902 = sub i64 %t901, %t900
  %t903 = add i64 %t902, 1
  %t904 = icmp sgt i64 %t900, %t901
  %t905 = select i1 %t904, i64 0, i64 %t903
  %t906 = add i64 %t899, %t905
  %t907 = icmp eq i64 %t766, 0
  %t908 = select i1 %t907, i32 %a1.first.619, i32 %a1.first.613  ; result low (null-left → right's low)
  %t909 = icmp eq i64 %t773, 0
  %t910 = select i1 %t909, i32 %a1.first.625, i32 %t908  ; result low (null-left → right's low)
  %t911 = icmp eq i64 %t780, 0
  %t912 = select i1 %t911, i32 %a1.first.631, i32 %t910  ; result low (null-left → right's low)
  %t913 = icmp eq i64 %t787, 0
  %t914 = select i1 %t913, i32 %a1.first.640, i32 %t912  ; result low (null-left → right's low)
  %t915 = icmp eq i64 %t794, 0
  %t916 = select i1 %t915, i32 %a1.first.649, i32 %t914  ; result low (null-left → right's low)
  %t917 = icmp eq i64 %t801, 0
  %t918 = select i1 %t917, i32 %a1.first.655, i32 %t916  ; result low (null-left → right's low)
  %t919 = icmp eq i64 %t808, 0
  %t920 = select i1 %t919, i32 %a1.first.661, i32 %t918  ; result low (null-left → right's low)
  %t921 = icmp eq i64 %t815, 0
  %t922 = select i1 %t921, i32 %a1.first.670, i32 %t920  ; result low (null-left → right's low)
  %t923 = icmp eq i64 %t822, 0
  %t924 = select i1 %t923, i32 %a1.first.679, i32 %t922  ; result low (null-left → right's low)
  %t925 = icmp eq i64 %t829, 0
  %t926 = select i1 %t925, i32 %a1.first.685, i32 %t924  ; result low (null-left → right's low)
  %t927 = icmp eq i64 %t836, 0
  %t928 = select i1 %t927, i32 %a1.first.691, i32 %t926  ; result low (null-left → right's low)
  %t929 = icmp eq i64 %t843, 0
  %t930 = select i1 %t929, i32 %a1.first.697, i32 %t928  ; result low (null-left → right's low)
  %t931 = icmp eq i64 %t850, 0
  %t932 = select i1 %t931, i32 %a1.first.703, i32 %t930  ; result low (null-left → right's low)
  %t933 = icmp eq i64 %t857, 0
  %t934 = select i1 %t933, i32 %a1.first.709, i32 %t932  ; result low (null-left → right's low)
  %t935 = icmp eq i64 %t864, 0
  %t936 = select i1 %t935, i32 %a1.first.718, i32 %t934  ; result low (null-left → right's low)
  %t937 = icmp eq i64 %t871, 0
  %t938 = select i1 %t937, i32 %a1.first.727, i32 %t936  ; result low (null-left → right's low)
  %t939 = icmp eq i64 %t878, 0
  %t940 = select i1 %t939, i32 %a1.first.733, i32 %t938  ; result low (null-left → right's low)
  %t941 = icmp eq i64 %t885, 0
  %t942 = select i1 %t941, i32 %a1.first.742, i32 %t940  ; result low (null-left → right's low)
  %t943 = icmp eq i64 %t892, 0
  %t944 = select i1 %t943, i32 %a1.first.751, i32 %t942  ; result low (null-left → right's low)
  %t945 = icmp eq i64 %t899, 0
  %t946 = select i1 %t945, i32 %a1.first.757, i32 %t944  ; result low (null-left → right's low)
  %t947 = sext i32 %t946 to i64
  %t948 = add i64 %t947, %t906
  %t949 = sub i64 %t948, 1  ; low + total_len - 1
  %t950 = sext i32 %a1.last.759 to i64
  %t951 = select i1 %t945, i64 %t950, i64 %t949  ; result high (null-left → right's high)
  %t952 = icmp ne i64 %t906, 0
  %t954 = sext i32 2147483647 to i64
  %t955 = icmp sgt i64 %t951, %t954
  %t956 = and i1 %t955, %t952  ; upper-bound check (non-null result)
  br i1 %t956, label %L1197, label %L1198, !prof !0
L1197:
  br label %L1161  ; catenation result upper bound exceeds index subtype
L1198:
  %a.block.bytes.957 = add i64 %t906, 8  ; bounds and elements together
  %a.bounds.958 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.957)
  %a.data.959 = getelementptr i8, ptr %a.bounds.958, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.959, ptr %a.data.616, i64 %t766, i1 false)
  %t960 = getelementptr i8, ptr %a.data.959, i64 %t766
  call void @llvm.memcpy.p0.p0.i64(ptr %t960, ptr %a.data.622, i64 %t772, i1 false)
  %t961 = add i64 %t766, %t772  ; past operand 2
  %t962 = getelementptr i8, ptr %a.data.959, i64 %t961
  call void @llvm.memcpy.p0.p0.i64(ptr %t962, ptr %a.data.628, i64 %t779, i1 false)
  %t963 = add i64 %t961, %t779  ; past operand 3
  %t964 = getelementptr i8, ptr %a.data.959, i64 %t963
  call void @llvm.memcpy.p0.p0.i64(ptr %t964, ptr %a.data.634, i64 %t786, i1 false)
  %t965 = add i64 %t963, %t786  ; past operand 4
  %t966 = getelementptr i8, ptr %a.data.959, i64 %t965
  call void @llvm.memcpy.p0.p0.i64(ptr %t966, ptr %a.data.643, i64 %t793, i1 false)
  %t967 = add i64 %t965, %t793  ; past operand 5
  %t968 = getelementptr i8, ptr %a.data.959, i64 %t967
  call void @llvm.memcpy.p0.p0.i64(ptr %t968, ptr %a.data.652, i64 %t800, i1 false)
  %t969 = add i64 %t967, %t800  ; past operand 6
  %t970 = getelementptr i8, ptr %a.data.959, i64 %t969
  call void @llvm.memcpy.p0.p0.i64(ptr %t970, ptr %a.data.658, i64 %t807, i1 false)
  %t971 = add i64 %t969, %t807  ; past operand 7
  %t972 = getelementptr i8, ptr %a.data.959, i64 %t971
  call void @llvm.memcpy.p0.p0.i64(ptr %t972, ptr %a.data.664, i64 %t814, i1 false)
  %t973 = add i64 %t971, %t814  ; past operand 8
  %t974 = getelementptr i8, ptr %a.data.959, i64 %t973
  call void @llvm.memcpy.p0.p0.i64(ptr %t974, ptr %a.data.673, i64 %t821, i1 false)
  %t975 = add i64 %t973, %t821  ; past operand 9
  %t976 = getelementptr i8, ptr %a.data.959, i64 %t975
  call void @llvm.memcpy.p0.p0.i64(ptr %t976, ptr %a.data.682, i64 %t828, i1 false)
  %t977 = add i64 %t975, %t828  ; past operand 10
  %t978 = getelementptr i8, ptr %a.data.959, i64 %t977
  call void @llvm.memcpy.p0.p0.i64(ptr %t978, ptr %a.data.688, i64 %t835, i1 false)
  %t979 = add i64 %t977, %t835  ; past operand 11
  %t980 = getelementptr i8, ptr %a.data.959, i64 %t979
  call void @llvm.memcpy.p0.p0.i64(ptr %t980, ptr %a.data.694, i64 %t842, i1 false)
  %t981 = add i64 %t979, %t842  ; past operand 12
  %t982 = getelementptr i8, ptr %a.data.959, i64 %t981
  call void @llvm.memcpy.p0.p0.i64(ptr %t982, ptr %a.data.700, i64 %t849, i1 false)
  %t983 = add i64 %t981, %t849  ; past operand 13
  %t984 = getelementptr i8, ptr %a.data.959, i64 %t983
  call void @llvm.memcpy.p0.p0.i64(ptr %t984, ptr %a.data.706, i64 %t856, i1 false)
  %t985 = add i64 %t983, %t856  ; past operand 14
  %t986 = getelementptr i8, ptr %a.data.959, i64 %t985
  call void @llvm.memcpy.p0.p0.i64(ptr %t986, ptr %a.data.712, i64 %t863, i1 false)
  %t987 = add i64 %t985, %t863  ; past operand 15
  %t988 = getelementptr i8, ptr %a.data.959, i64 %t987
  call void @llvm.memcpy.p0.p0.i64(ptr %t988, ptr %a.data.721, i64 %t870, i1 false)
  %t989 = add i64 %t987, %t870  ; past operand 16
  %t990 = getelementptr i8, ptr %a.data.959, i64 %t989
  call void @llvm.memcpy.p0.p0.i64(ptr %t990, ptr %a.data.730, i64 %t877, i1 false)
  %t991 = add i64 %t989, %t877  ; past operand 17
  %t992 = getelementptr i8, ptr %a.data.959, i64 %t991
  call void @llvm.memcpy.p0.p0.i64(ptr %t992, ptr %a.data.736, i64 %t884, i1 false)
  %t993 = add i64 %t991, %t884  ; past operand 18
  %t994 = getelementptr i8, ptr %a.data.959, i64 %t993
  call void @llvm.memcpy.p0.p0.i64(ptr %t994, ptr %a.data.745, i64 %t891, i1 false)
  %t995 = add i64 %t993, %t891  ; past operand 19
  %t996 = getelementptr i8, ptr %a.data.959, i64 %t995
  call void @llvm.memcpy.p0.p0.i64(ptr %t996, ptr %a.data.754, i64 %t898, i1 false)
  %t997 = add i64 %t995, %t898  ; past operand 20
  %t998 = getelementptr i8, ptr %a.data.959, i64 %t997
  call void @llvm.memcpy.p0.p0.i64(ptr %t998, ptr %a.data.760, i64 %t905, i1 false)
  %t999 = trunc i64 %t951 to i32
  %a1.first.addr.1000 = getelementptr inbounds i32, ptr %a.bounds.958, i32 0
  store i32 %t946, ptr %a1.first.addr.1000
  %a1.last.addr.1001 = getelementptr inbounds i32, ptr %a.bounds.958, i32 1
  store i32 %t999, ptr %a1.last.addr.1001
  %fat.data.1002 = insertvalue {ptr, ptr} undef, ptr %a.data.959, 0
  %fat.1003 = insertvalue {ptr, ptr} %fat.data.1002, ptr %a.bounds.958, 1
  ret {ptr, ptr} %fat.1003
}


; ============================================================
; PROCEDURE Get
  ; [sparrow-client.adb:615:4]
; ============================================================
define void @sparrow__client__get_s3337539119({ptr, ptr} %p0, ptr nonnull noalias dereferenceable(1677) %p1, {ptr, ptr} %p2, ptr nonnull readonly nocapture dereferenceable(29) %p3) {
entry:
  %url_s12463 = alloca {ptr, ptr}
  %headers_s12465 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %url_s12463
  %answer_s12464 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %headers_s12465
  %using_s12466 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-client.adb:621:7]
  ; CALL Send
  ; apply Send (procedure)
  %t5 = getelementptr [3 x i8], ptr @.str80, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd91, 1
  %t8 = load {ptr, ptr}, ptr %url_s12463
  %t10 = load {ptr, ptr}, ptr %headers_s12465
  %t12 = getelementptr [0 x i8], ptr @.str81, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd92, 1
  %t15 = getelementptr [16 x i8], ptr @.str82, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd93, 1
  call void @sparrow__client__send_s2754562025({ptr, ptr} %fat, {ptr, ptr} %t8, ptr %answer_s12464, {ptr, ptr} %fat.14, {ptr, ptr} %fat.17, {ptr, ptr} %t10, ptr %using_s12466)
  ret void
}


; ============================================================
; PROCEDURE Post
  ; [sparrow-client.adb:624:4]
; ============================================================
define void @sparrow__client__post_s3974973117({ptr, ptr} %p0, {ptr, ptr} %p1, ptr nonnull noalias dereferenceable(1677) %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, ptr nonnull readonly nocapture dereferenceable(29) %p5) {
entry:
  %url_s12467 = alloca {ptr, ptr}
  %content_s12468 = alloca {ptr, ptr}
  %media_type_s12470 = alloca {ptr, ptr}
  %headers_s12471 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1202, label %L1201, !prof !1  ; stack extent probe
L1201:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1202
L1202:
  store {ptr, ptr} %p0, ptr %url_s12467
  store {ptr, ptr} %p1, ptr %content_s12468
  %answer_s12469 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  store {ptr, ptr} %p3, ptr %media_type_s12470
  store {ptr, ptr} %p4, ptr %headers_s12471
  %using_s12472 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  ; [sparrow-client.adb:632:7]
  ; CALL Send
  ; apply Send (procedure)
  %t5 = getelementptr [4 x i8], ptr @.str83, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd94, 1
  %t8 = load {ptr, ptr}, ptr %url_s12467
  %t10 = load {ptr, ptr}, ptr %content_s12468
  %t11 = load {ptr, ptr}, ptr %media_type_s12470
  %t12 = load {ptr, ptr}, ptr %headers_s12471
  call void @sparrow__client__send_s2754562025({ptr, ptr} %fat, {ptr, ptr} %t8, ptr %answer_s12469, {ptr, ptr} %t10, {ptr, ptr} %t11, {ptr, ptr} %t12, ptr %using_s12472)
  ret void
}


; ============================================================
; FUNCTION Url_Encode
  ; [sparrow-client.adb:635:4]
; ============================================================
define {ptr, ptr} @sparrow__client__url_encode_s2511072277({ptr, ptr} %p0) {
entry:
  %text_s12473 = alloca {ptr, ptr}
  %hex_s12474 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12475 = alloca {ptr, ptr}
  %a.bounds.slot.77 = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12476 = alloca i32
  %symbol__component_s12477 = alloca ptr  ; the component this iteration names
  %t83 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %t107 = alloca i1  ; membership choices
  %t246 = alloca [3 x i8]  ; array aggregate
  %a.bounds.slot.381 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12473
  ; [sparrow-client.adb:636:7]
  ; CONST Hex : {ptr, ptr}
  %t5 = getelementptr [16 x i8], ptr @.str84, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd95, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.20 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.21 = ptrtoint ptr %stack.now.20 to i64
  %frame.reaches = sub i64 %stack.now.addr.21, %t19  ; where this frame reaches
  %stack.floor.23 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.24 = icmp ugt i64 %frame.reaches, %stack.floor.23
  br i1 %stack.fits.24, label %L1206, label %L1205, !prof !1  ; stack extent probe
L1205:
  call void @__ada_stack_check(i64 %t19)  ; storage exhaustion check
  br label %L1206
L1206:
  %t25 = alloca i8, i64 %t19, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t25)
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr %a.data, i64 %t19, i1 false)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.28
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.30, ptr %hex_s12474
  ; [sparrow-client.adb:637:7]
  ; VAR Result : {ptr, ptr}
  %t32 = load {ptr, ptr}, ptr %text_s12473
  %a.bounds.33 = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = sext i32 %a1.first.35 to i64
  %t39 = sext i32 %a1.last.37 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i32 0, 3
  %t46 = sext i32 %t44 to i64
  %t47 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t43, i64 %t46)
  %t48 = extractvalue {i64, i1} %t47, 0
  %t49 = extractvalue {i64, i1} %t47, 1
  br i1 %t49, label %L1207, label %L1208, !prof !0
L1207:
  br label %L1209
L1209:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; arithmetic overflow
  unreachable
L1208:
  %t52 = trunc i64 %t48 to i32
  %t55 = icmp slt i32 1, 1
  %t56 = icmp sgt i32 %t52, 2147483647
  %t57 = or i1 %t55, %t56
  %t58 = icmp sle i32 1, %t52
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L1210, label %L1211, !prof !0
L1210:
  br label %L1209  ; index range not compatible with index subtype
L1211:
  %t61 = trunc i64 %t48 to i32
  %t62 = sext i32 1 to i64
  %t63 = sext i32 %t61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = mul i64 %t67, 1
  %t69 = icmp ugt i64 %t68, 2147483647
  br i1 %t69, label %L1212, label %L1213, !prof !0
L1212:
  br label %L1214
L1214:
  %t70 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t70)  ; array object size exceeds INTEGER range
  unreachable
L1213:
  %stack.now.71 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.72 = ptrtoint ptr %stack.now.71 to i64
  %frame.reaches.73 = sub i64 %stack.now.addr.72, %t68  ; where this frame reaches
  %stack.floor.74 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.75 = icmp ugt i64 %frame.reaches.73, %stack.floor.74
  br i1 %stack.fits.75, label %L1216, label %L1215, !prof !1  ; stack extent probe
L1215:
  call void @__ada_stack_check(i64 %t68)  ; storage exhaustion check
  br label %L1216
L1216:
  %t76 = alloca i8, i64 %t68, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t76)
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot.77, i32 0
  store i32 1, ptr %a1.first.addr.78
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.slot.77, i32 1
  store i32 %t61, ptr %a1.last.addr.79
  %fat.data.80 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.81 = insertvalue {ptr, ptr} %fat.data.80, ptr %a.bounds.slot.77, 1
  store {ptr, ptr} %fat.81, ptr %result_s12475
  ; [sparrow-client.adb:638:7]
  ; VAR Last : i32
  %t82 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t82, ptr %last_s12476
  ; [sparrow-client.adb:640:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t84 = load {ptr, ptr}, ptr %text_s12473
  %a.data.85 = extractvalue {ptr, ptr} %t84, 0
  %a.bounds.86 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = sext i32 %a1.first.88 to i64
  %t92 = sext i32 %a1.last.90 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %Symbol.last = sub i64 %t96, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t96, 0
  br i1 %Symbol.none, label %L1220, label %L1217, !prof !5  ; -> loop.exit / loop.init
L1217:
  store i64 0, ptr %t83
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L1218
L1218:
  %t101 = load i64, ptr %t83
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.85, i64 %t101  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12477  ; the component this iteration names
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client.adb:641:10]
  ; IF statement
  ; -- evaluate condition
  %t106 = load ptr, ptr %symbol__component_s12477  ; renamed address
  %t105 = load i8, ptr %t106
  store i1 true, ptr %t107
  %t108 = add i8 0, 65
  %t109 = add i8 0, 90
  %t110 = zext i8 %t105 to i32
  %t111 = zext i8 %t108 to i32
  %t112 = zext i8 %t109 to i32
  %t113 = icmp sge i32 %t110, %t111
  %t114 = icmp sle i32 %t110, %t112
  %t115 = and i1 %t113, %t114
  %t116 = xor i1 %t115, 1
  %t117 = load i1, ptr %t107
  %t118 = and i1 %t117, %t116
  store i1 %t118, ptr %t107
  %t119 = load i1, ptr %t107
  br i1 %t119, label %L1223, label %L1222  ; try the next choice while none has matched
L1223:
  %t120 = add i8 0, 97
  %t121 = add i8 0, 122
  %t122 = zext i8 %t105 to i32
  %t123 = zext i8 %t120 to i32
  %t124 = zext i8 %t121 to i32
  %t125 = icmp sge i32 %t122, %t123
  %t126 = icmp sle i32 %t122, %t124
  %t127 = and i1 %t125, %t126
  %t128 = xor i1 %t127, 1
  %t129 = load i1, ptr %t107
  %t130 = and i1 %t129, %t128
  store i1 %t130, ptr %t107
  %t131 = load i1, ptr %t107
  br i1 %t131, label %L1224, label %L1222  ; try the next choice while none has matched
L1224:
  %t132 = add i8 0, 48
  %t133 = add i8 0, 57
  %t134 = zext i8 %t105 to i32
  %t135 = zext i8 %t132 to i32
  %t136 = zext i8 %t133 to i32
  %t137 = icmp sge i32 %t134, %t135
  %t138 = icmp sle i32 %t134, %t136
  %t139 = and i1 %t137, %t138
  %t140 = xor i1 %t139, 1
  %t141 = load i1, ptr %t107
  %t142 = and i1 %t141, %t140
  store i1 %t142, ptr %t107
  %t143 = load i1, ptr %t107
  br i1 %t143, label %L1225, label %L1222  ; try the next choice while none has matched
L1225:
  %t144 = add i8 0, 45
  %t145 = icmp eq i8 %t105, %t144
  %t146 = xor i1 %t145, 1
  %t147 = load i1, ptr %t107
  %t148 = and i1 %t147, %t146
  store i1 %t148, ptr %t107
  %t149 = load i1, ptr %t107
  br i1 %t149, label %L1226, label %L1222  ; try the next choice while none has matched
L1226:
  %t150 = add i8 0, 46
  %t151 = icmp eq i8 %t105, %t150
  %t152 = xor i1 %t151, 1
  %t153 = load i1, ptr %t107
  %t154 = and i1 %t153, %t152
  store i1 %t154, ptr %t107
  %t155 = load i1, ptr %t107
  br i1 %t155, label %L1227, label %L1222  ; try the next choice while none has matched
L1227:
  %t156 = add i8 0, 95
  %t157 = icmp eq i8 %t105, %t156
  %t158 = xor i1 %t157, 1
  %t159 = load i1, ptr %t107
  %t160 = and i1 %t159, %t158
  store i1 %t160, ptr %t107
  %t161 = load i1, ptr %t107
  br i1 %t161, label %L1228, label %L1222  ; try the next choice while none has matched
L1228:
  %t162 = add i8 0, 126
  %t163 = icmp eq i8 %t105, %t162
  %t164 = xor i1 %t163, 1
  %t165 = load i1, ptr %t107
  %t166 = and i1 %t165, %t164
  store i1 %t166, ptr %t107
  br label %L1222
L1222:
  %t167 = load i1, ptr %t107
  %t168 = xor i1 %t167, 1
  %t169 = zext i1 %t168 to i8
  %t170 = icmp ne i8 %t169, 0
  br i1 %t170, label %L1229, label %L1230  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1229:
  ; [sparrow-client.adb:642:13]
  ; ASSIGN Last :=
  %t171 = load i32, ptr %last_s12476, !range !8
  %t172 = add i32 0, 1
  %t174 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t171, i32 %t172)
  %t175 = extractvalue {i32, i1} %t174, 0
  %t176 = extractvalue {i32, i1} %t174, 1
  br i1 %t176, label %L1231, label %L1232, !prof !0
L1231:
  br label %L1209  ; arithmetic overflow
L1232:
  %t180 = icmp sge i32 %t175, 0
  %t181 = icmp sle i32 %t175, 2147483647
  %t182 = and i1 %t180, %t181
  br i1 %t182, label %L1234, label %L1233, !prof !1
L1233:
  br label %L1209  ; bound check
L1234:
  store i32 %t175, ptr %last_s12476  ; assignment
  ; [sparrow-client.adb:643:13]
  ; ASSIGN indexed/slice :=
  %t183 = load {ptr, ptr}, ptr %result_s12475
  %a.data.184 = extractvalue {ptr, ptr} %t183, 0
  %a.bounds.185 = extractvalue {ptr, ptr} %t183, 1
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.185, i32 0
  %a1.first.187 = load i32, ptr %a1.first.addr.186
  %a1.last.addr.188 = getelementptr inbounds i32, ptr %a.bounds.185, i32 1
  %a1.last.189 = load i32, ptr %a1.last.addr.188
  %t190 = load i32, ptr %last_s12476, !range !8
  %a.last = sext i32 %t190 to i64
  %t192 = sext i32 %a1.first.187 to i64
  %t193 = sext i32 %a1.last.189 to i64
  %index.offset = sub i64 %a.last, %t192  ; index - first
  %t195 = sub i64 %t193, %t192
  %t196 = add i64 %t195, 1
  %t197 = icmp slt i64 %t196, 1
  %index.room = select i1 %t197, i64 0, i64 %t196  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1235, label %L1236, !prof !0
L1235:
  br label %L1209  ; index check failed
L1236:
  %t200 = sext i32 %t190 to i64
  %t201 = sext i32 %a1.first.187 to i64
  %elt.offset = sub nsw i64 %t200, %t201  ; index - A'FIRST
  %a.elt.addr.203 = getelementptr inbounds i8, ptr %a.data.184, i64 %elt.offset  ; &A (I)
  %t205 = load ptr, ptr %symbol__component_s12477  ; renamed address
  %t204 = load i8, ptr %t205
  ; bound check omitted: the operands confine the value to Char
  store i8 %t204, ptr %a.elt.addr.203  ; assignment
  br label %L1221
L1230:
  ; -- ELSE branch
  ; [sparrow-client.adb:645:13]
  ; ASSIGN indexed/slice :=
  %t206 = load {ptr, ptr}, ptr %result_s12475
  %a.data.207 = extractvalue {ptr, ptr} %t206, 0
  %a.bounds.208 = extractvalue {ptr, ptr} %t206, 1
  %a1.first.addr.209 = getelementptr inbounds i32, ptr %a.bounds.208, i32 0
  %a1.first.210 = load i32, ptr %a1.first.addr.209
  %a1.last.addr.211 = getelementptr inbounds i32, ptr %a.bounds.208, i32 1
  %a1.last.212 = load i32, ptr %a1.last.addr.211
  %t213 = load i32, ptr %last_s12476, !range !8
  %t214 = add i32 0, 1
  %t216 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t213, i32 %t214)
  %t217 = extractvalue {i32, i1} %t216, 0
  %t218 = extractvalue {i32, i1} %t216, 1
  br i1 %t218, label %L1237, label %L1238, !prof !0
L1237:
  br label %L1209  ; arithmetic overflow
L1238:
  %t219 = load i32, ptr %last_s12476, !range !8
  %t220 = add i32 0, 3
  %t222 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t219, i32 %t220)
  %t223 = extractvalue {i32, i1} %t222, 0
  %t224 = extractvalue {i32, i1} %t222, 1
  br i1 %t224, label %L1239, label %L1240, !prof !0
L1239:
  br label %L1209  ; arithmetic overflow
L1240:
  %t225 = sext i32 %t217 to i64
  %t226 = sext i32 %t223 to i64
  %t227 = sext i32 %a1.first.210 to i64
  %t228 = sext i32 %a1.last.212 to i64
  %t229 = icmp slt i64 %t225, %t227
  %t230 = icmp sgt i64 %t225, %t228
  %t231 = or i1 %t229, %t230
  %t232 = icmp slt i64 %t226, %t227
  %t233 = or i1 %t231, %t232
  %t234 = icmp sgt i64 %t226, %t228
  %t235 = or i1 %t233, %t234
  %t236 = icmp sle i64 %t225, %t226
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L1241, label %L1242, !prof !0
L1241:
  br label %L1209  ; slice bound outside array
L1242:
  %t238 = sub i64 %t225, %t227  ; slice start - array low
  %t239 = sext i64 %t225 to i128
  %t240 = sext i64 %t226 to i128
  %t241 = sub i128 %t240, %t239
  %t242 = add i128 %t241, 1
  %t243 = icmp sgt i128 %t239, %t240
  %t244 = select i1 %t243, i128 0, i128 %t242
  %t245 = trunc i128 %t244 to i64
  %t247 = add i8 0, 37
  %t250 = zext i8 %t247 to i32
  %t251 = icmp sge i32 %t250, 0
  %t252 = icmp sle i32 %t250, 255
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L1244, label %L1243, !prof !1
L1243:
  br label %L1209  ; bound check
L1244:
  %t254 = getelementptr i8, ptr %t246, i32 0
  store i8 %t247, ptr %t254
  ; apply Hex (symbol)
  %t255 = load {ptr, ptr}, ptr %hex_s12474
  %a.data.256 = extractvalue {ptr, ptr} %t255, 0
  %a.bounds.257 = extractvalue {ptr, ptr} %t255, 1
  %a1.first.addr.258 = getelementptr inbounds i32, ptr %a.bounds.257, i32 0
  %a1.first.259 = load i32, ptr %a1.first.addr.258
  %a1.last.addr.260 = getelementptr inbounds i32, ptr %a.bounds.257, i32 1
  %a1.last.261 = load i32, ptr %a1.last.addr.260
  %t264 = load ptr, ptr %symbol__component_s12477  ; renamed address
  %t263 = load i8, ptr %t264
  %t265 = zext i8 %t263 to i32
  %t266 = add i32 0, 16
  %t267 = sdiv i32 %t265, %t266
  %t268 = add i32 0, 1
  %t270 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t267, i32 %t268)
  %t271 = extractvalue {i32, i1} %t270, 0
  %t272 = extractvalue {i32, i1} %t270, 1
  br i1 %t272, label %L1245, label %L1246, !prof !0
L1245:
  br label %L1209  ; arithmetic overflow
L1246:
  %a.last.273 = sext i32 %t271 to i64
  %t274 = sext i32 %a1.first.259 to i64
  %t275 = sext i32 %a1.last.261 to i64
  %index.offset.276 = sub i64 %a.last.273, %t274  ; index - first
  %t277 = sub i64 %t275, %t274
  %t278 = add i64 %t277, 1
  %t279 = icmp slt i64 %t278, 1
  %index.room.280 = select i1 %t279, i64 0, i64 %t278  ; the elements
  %index.outside.281 = icmp uge i64 %index.offset.276, %index.room.280
  br i1 %index.outside.281, label %L1247, label %L1248, !prof !0
L1247:
  br label %L1209  ; index check failed
L1248:
  %t282 = sext i32 %t271 to i64
  %t283 = sext i32 %a1.first.259 to i64
  %elt.offset.284 = sub nsw i64 %t282, %t283  ; index - A'FIRST
  %a.elt.addr.285 = getelementptr inbounds i8, ptr %a.data.256, i64 %elt.offset.284  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.285  ; A (I)
  %t289 = zext i8 %a.elt to i32
  %t290 = icmp sge i32 %t289, 0
  %t291 = icmp sle i32 %t289, 255
  %t292 = and i1 %t290, %t291
  br i1 %t292, label %L1250, label %L1249, !prof !1
L1249:
  br label %L1209  ; bound check
L1250:
  %t293 = getelementptr i8, ptr %t246, i32 1
  store i8 %a.elt, ptr %t293
  ; apply Hex (symbol)
  %t294 = load {ptr, ptr}, ptr %hex_s12474
  %a.data.295 = extractvalue {ptr, ptr} %t294, 0
  %a.bounds.296 = extractvalue {ptr, ptr} %t294, 1
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.296, i32 0
  %a1.first.298 = load i32, ptr %a1.first.addr.297
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.296, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %t303 = load ptr, ptr %symbol__component_s12477  ; renamed address
  %t302 = load i8, ptr %t303
  %t304 = zext i8 %t302 to i32
  %t305 = add i32 0, 16
  %t306 = and i32 %t304, 15  ; mod a power of two
  %t307 = add i32 0, 1
  %t309 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t306, i32 %t307)
  %t310 = extractvalue {i32, i1} %t309, 0
  %t311 = extractvalue {i32, i1} %t309, 1
  br i1 %t311, label %L1251, label %L1252, !prof !0
L1251:
  br label %L1209  ; arithmetic overflow
L1252:
  %a.last.312 = sext i32 %t310 to i64
  %t313 = sext i32 %a1.first.298 to i64
  %t314 = sext i32 %a1.last.300 to i64
  %index.offset.315 = sub i64 %a.last.312, %t313  ; index - first
  %t316 = sub i64 %t314, %t313
  %t317 = add i64 %t316, 1
  %t318 = icmp slt i64 %t317, 1
  %index.room.319 = select i1 %t318, i64 0, i64 %t317  ; the elements
  %index.outside.320 = icmp uge i64 %index.offset.315, %index.room.319
  br i1 %index.outside.320, label %L1253, label %L1254, !prof !0
L1253:
  br label %L1209  ; index check failed
L1254:
  %t321 = sext i32 %t310 to i64
  %t322 = sext i32 %a1.first.298 to i64
  %elt.offset.323 = sub nsw i64 %t321, %t322  ; index - A'FIRST
  %a.elt.addr.324 = getelementptr inbounds i8, ptr %a.data.295, i64 %elt.offset.323  ; &A (I)
  %a.elt.325 = load i8, ptr %a.elt.addr.324  ; A (I)
  %t328 = zext i8 %a.elt.325 to i32
  %t329 = icmp sge i32 %t328, 0
  %t330 = icmp sle i32 %t328, 255
  %t331 = and i1 %t329, %t330
  br i1 %t331, label %L1256, label %L1255, !prof !1
L1255:
  br label %L1209  ; bound check
L1256:
  %t332 = getelementptr i8, ptr %t246, i32 2
  store i8 %a.elt.325, ptr %t332
  %t336 = sext i64 1 to i128
  %t337 = sext i64 3 to i128
  %t338 = sub i128 %t337, %t336
  %t339 = add i128 %t338, 1
  %t340 = icmp sgt i128 %t336, %t337
  %t341 = select i1 %t340, i128 0, i128 %t339
  %t342 = trunc i128 %t341 to i64
  %t343 = icmp ne i64 %t342, %t245
  br i1 %t343, label %L1257, label %L1258, !prof !0
L1257:
  br label %L1209  ; length check failed
L1258:
  %a.elt.addr.344 = getelementptr inbounds [1 x i8], ptr %a.data.207, i64 %t238  ; &A (component)
  %a.elt.addr.345 = getelementptr inbounds [1 x i8], ptr %t246, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.344, ptr %a.elt.addr.345, i64 %t245, i1 false)
  ; [sparrow-client.adb:647:13]
  ; ASSIGN Last :=
  %t346 = load i32, ptr %last_s12476, !range !8
  %t347 = add i32 0, 3
  %t349 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t346, i32 %t347)
  %t350 = extractvalue {i32, i1} %t349, 0
  %t351 = extractvalue {i32, i1} %t349, 1
  br i1 %t351, label %L1259, label %L1260, !prof !0
L1259:
  br label %L1209  ; arithmetic overflow
L1260:
  %t355 = icmp sge i32 %t350, 0
  %t356 = icmp sle i32 %t350, 2147483647
  %t357 = and i1 %t355, %t356
  br i1 %t357, label %L1262, label %L1261, !prof !1
L1261:
  br label %L1209  ; bound check
L1262:
  store i32 %t350, ptr %last_s12476  ; assignment
  br label %L1221
  ; -- END IF
L1221:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L1219
L1219:
  %t359 = icmp eq i64 %t101, %Symbol.last
  br i1 %t359, label %L1220, label %L1263  ; -> loop.exit / loop.inc
L1263:
  %t360 = add nsw i64 %t101, 1
  store i64 %t360, ptr %t83
  br label %L1218
L1220:
  ; [sparrow-client.adb:650:7]
  ; RETURN from Url_Encode
  ; apply Result (symbol)
  %t361 = load {ptr, ptr}, ptr %result_s12475
  %a.data.362 = extractvalue {ptr, ptr} %t361, 0
  %a.bounds.363 = extractvalue {ptr, ptr} %t361, 1
  %a1.first.addr.364 = getelementptr inbounds i32, ptr %a.bounds.363, i32 0
  %a1.first.365 = load i32, ptr %a1.first.addr.364
  %a1.last.addr.366 = getelementptr inbounds i32, ptr %a.bounds.363, i32 1
  %a1.last.367 = load i32, ptr %a1.last.addr.366
  %t368 = add i32 0, 1
  %t369 = load i32, ptr %last_s12476, !range !8
  %t370 = icmp slt i32 %t368, %a1.first.365
  %t371 = icmp sgt i32 %t368, %a1.last.367
  %t372 = or i1 %t370, %t371
  %t373 = icmp slt i32 %t369, %a1.first.365
  %t374 = or i1 %t372, %t373
  %t375 = icmp sgt i32 %t369, %a1.last.367
  %t376 = or i1 %t374, %t375
  %t377 = icmp sle i32 %t368, %t369
  %t378 = and i1 %t376, %t377
  br i1 %t378, label %L1264, label %L1265, !prof !0
L1264:
  br label %L1209  ; slice bound outside array
L1265:
  %t379 = sub i32 %t368, %a1.first.365
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.362, i32 %t379  ; &A (slice'FIRST)
  %a1.first.addr.382 = getelementptr inbounds i32, ptr %a.bounds.slot.381, i32 0
  store i32 %t368, ptr %a1.first.addr.382
  %a1.last.addr.383 = getelementptr inbounds i32, ptr %a.bounds.slot.381, i32 1
  store i32 %t369, ptr %a1.last.addr.383
  %fat.data.384 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.385 = insertvalue {ptr, ptr} %fat.data.384, ptr %a.bounds.slot.381, 1
  %a.data.386 = extractvalue {ptr, ptr} %fat.385, 0
  %a.bounds.387 = extractvalue {ptr, ptr} %fat.385, 1
  %a1.first.addr.388 = getelementptr inbounds i32, ptr %a.bounds.387, i32 0
  %a1.first.389 = load i32, ptr %a1.first.addr.388
  %a1.last.addr.390 = getelementptr inbounds i32, ptr %a.bounds.387, i32 1
  %a1.last.391 = load i32, ptr %a1.last.addr.390
  %t392 = sext i32 %a1.first.389 to i64
  %t393 = sext i32 %a1.last.391 to i64
  %t394 = sub i64 %t393, %t392
  %t395 = add i64 %t394, 1
  %t396 = icmp sgt i64 %t392, %t393
  %t397 = select i1 %t396, i64 0, i64 %t395
  %t398 = mul i64 %t397, 1
  %a.block.bytes = add i64 %t398, 8  ; bounds and elements together
  %a.bounds.400 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.401 = getelementptr i8, ptr %a.bounds.400, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.400, ptr %a.bounds.387, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.401, ptr %a.data.386, i64 %t398, i1 false)
  %fat.data.402 = insertvalue {ptr, ptr} undef, ptr %a.data.401, 0
  %fat.403 = insertvalue {ptr, ptr} %fat.data.402, ptr %a.bounds.400, 1
  ret {ptr, ptr} %fat.403
}


; Package body elaboration
define void @sparrow__client___elab() {
entry:
  %t41 = alloca [200 x i8]  ; array aggregate
  ; elaborate Default_Settings
  %t6 = getelementptr i8, ptr @sparrow__client__default_settings, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 30000
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L1269, label %L1268, !prof !1
L1268:
  br label %L1270
L1270:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L1269:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t16 = add i32 0, 10000
  %t19 = icmp sge i32 %t16, 1
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L1272, label %L1271, !prof !1
L1271:
  br label %L1270  ; bound check
L1272:
  store i32 %t16, ptr %t15
  %t22 = getelementptr i8, ptr %t6, i64 8  ; field
  %t23 = add i32 0, 16
  %t24 = add i32 0, 1048576
  %t26 = mul nsw i32 %t23, %t24  ; wrapping here is erroneous or impossible
  %t29 = icmp sge i32 %t26, 1
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L1274, label %L1273, !prof !1
L1273:
  br label %L1270  ; bound check
L1274:
  store i32 %t26, ptr %t22
  %t32 = getelementptr i8, ptr %t6, i64 12  ; field
  store i8 0, ptr %t32
  %t34 = getelementptr i8, ptr %t6, i64 13  ; field
  %t35 = insertvalue {ptr, ptr} zeroinitializer, ptr null, 0  ; null
  store {ptr, ptr} %t35, ptr %t34
  ; elaborate System_Trust
  %t36 = getelementptr i8, ptr @sparrow__client__system_trust, i64 0
  %t38 = getelementptr i8, ptr %t36, i64 0  ; Handle default
  store i64 0, ptr %t38
  %t40 = getelementptr i8, ptr %t36, i64 8  ; Verify default
  store i8 0, ptr %t40
  call void @llvm.memset.p0.i64(ptr %t41, i8 32, i64 200, i1 false)  ; aggregate components 0 .. 199
  %t44 = icmp ne i32 1, 1
  br i1 %t44, label %L1275, label %L1276, !prof !0
L1275:
  br label %L1270  ; record component array default does not slide
L1276:
  %t45 = getelementptr i8, ptr %t36, i64 9  ; Failure default
  call void @llvm.memcpy.p0.p0.i64(ptr %t45, ptr %t41, i64 200, i1 false)  ; Failure default memcpy
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 200
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L1278, label %L1277, !prof !1
L1277:
  br label %L1270  ; bound check
L1278:
  %t52 = getelementptr i8, ptr %t36, i64 209  ; Failure_Length default
  store i32 %t46, ptr %t52
  ; elaborate Trust_Opening
  %t55 = getelementptr i8, ptr @sparrow__client__trust_opening, i64 0
  call void @__ada_prot_init(ptr %t55, ptr null, ptr null)
  store i1 true, ptr @sparrow__client__trust_opening__open_s4196202084.elab  ; Open body elaborated
  store i1 true, ptr @sparrow__client__status_s3065937977.elab  ; Status body elaborated
  store i1 true, ptr @sparrow__client__version_s3065937977.elab  ; Version body elaborated
  store i1 true, ptr @sparrow__client__content_s4030174306.elab  ; Content body elaborated
  store i1 true, ptr @sparrow__client__header_s3097689088.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__client__finalize_s2589919862.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__client__send_s2754562025.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__client__get_s3337539119.elab  ; Get body elaborated
  store i1 true, ptr @sparrow__client__post_s3974973117.elab  ; Post body elaborated
  store i1 true, ptr @sparrow__client__url_encode_s2511072277.elab  ; Url_Encode body elaborated
  store i1 true, ptr @sparrow__client.elab  ; Client body elaborated
  ret void
}


; String constants
@sparrow__client.elab = linkonce_odr global i1 false
@sparrow__client__status_s3065937977.elab = linkonce_odr global i1 false
@sparrow__client__version_s3065937977.elab = linkonce_odr global i1 false
@sparrow__client__content_s4030174306.elab = linkonce_odr global i1 false
@sparrow__client__header_s3097689088.elab = linkonce_odr global i1 false
@sparrow__client__get_s3337539119.elab = linkonce_odr global i1 false
@sparrow__client__post_s3974973117.elab = linkonce_odr global i1 false
@sparrow__client__send_s2754562025.elab = linkonce_odr global i1 false
@sparrow__client__url_encode_s2511072277.elab = linkonce_odr global i1 false
@sparrow__client__form_pair_s2676459095.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__client__finalize_s2589919862.elab = linkonce_odr global i1 false
@sparrow__client__trust_opening__open_s4196202084.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@sparrow__client__is_token_s3819386617.elab = linkonce_odr global i1 false
@sparrow__client__is_field_text_s3862502820.elab = linkonce_odr global i1 false
@sparrow__client__checked_headers_s2511072277.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [25 x i8] c"a malformed header line: ", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 25]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [4 x i8] c"host", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [14 x i8] c"content-length", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [17 x i8] c"transfer-encoding", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [10 x i8] c"connection", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [22 x i8] c"the client writes the ", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [14 x i8] c" header itself", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__client__has_header_s3429916118.elab = linkonce_odr global i1 false
@sparrow__client__image_s2923835748.elab = linkonce_odr global i1 false
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__client__destination_of_s3850629911.elab = linkonce_odr global i1 false
@.str10 = private unnamed_addr constant [26 x i8] c"not an http or https URL: ", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [1 x i8] c"[", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [1 x i8] c"]", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__client__resolve_s3608015767.elab = linkonce_odr global i1 false
@.str20 = private unnamed_addr constant [6 x i8] c"https:", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [5 x i8] c"http:", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [2 x i8] c"//", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [2 x i8] c"//", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__client__close_s3951794161.elab = linkonce_odr global i1 false
@sparrow__client__time_left_s3316217197.elab = linkonce_odr global i1 false
@.str24 = private unnamed_addr constant [18 x i8] c": the time ran out", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@sparrow__client__open_s2293735758.elab = linkonce_odr global i1 false
@.str25 = private unnamed_addr constant [38 x i8] c"the system's networking did not start\00", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [32 x i8] c": the host name does not resolve", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [19 x i8] c": TLS did not start", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [27 x i8] c"the TLS handshake timed out", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__client__write_s2216806578.elab = linkonce_odr global i1 false
@.str32 = private unnamed_addr constant [17 x i8] c"sending timed out", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [17 x i8] c"sending timed out", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [16 x i8] c"sending failed: ", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [7 x i8] c"sending", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@sparrow__client__read_more_s3263147991.elab = linkonce_odr global i1 false
@.str37 = private unnamed_addr constant [22 x i8] c"waiting for the answer", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [47 x i8] c"the answer is larger than this client can hold\00", align 2
@.str39 = private unnamed_addr constant [40 x i8] c"the time ran out waiting for the answer\00", align 2
@.str40 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [39 x i8] c"the time ran out waiting for the answer", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 39]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [18 x i8] c"receiving failed: ", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@sparrow__client__exchange_s2694916861.elab = linkonce_odr global i1 false
@too_large_s12423.elab = linkonce_odr global i1 false
@.str43 = private unnamed_addr constant [4 x i8] c"HEAD", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [27 x i8] c"the answer is not HTTP/1.1\00", align 2
@.str45 = private unnamed_addr constant [50 x i8] c"the server closed the connection without answering", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 50]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [30 x i8] c"the answer's head is cut short", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 30]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [30 x i8] c"the server switched protocols\00", align 2
@.str48 = private unnamed_addr constant [34 x i8] c"the answer's content is cut short\00", align 2
@.str49 = private unnamed_addr constant [42 x i8] c"the answer's chunked content is malformed\00", align 2
@.str50 = private unnamed_addr constant [34 x i8] c"the answer's content is cut short\00", align 2
@.str51 = private unnamed_addr constant [26 x i8] c"the answer is larger than ", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [6 x i8] c" bytes", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@request_s12452.elab = linkonce_odr global i1 false
@clean_up_s12457.elab = linkonce_odr global i1 false
@.str54 = private unnamed_addr constant [14 x i8] c"not a method: ", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [23 x i8] c"a malformed media type\00", align 2
@.str56 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [5 x i8] c"TLS: ", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [8 x i8] c"Location", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [4 x i8] c"HEAD", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str63 = private unnamed_addr constant [1 x i8] c" ", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str64 = private unnamed_addr constant [9 x i8] c" HTTP/1.1", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str65 = private unnamed_addr constant [6 x i8] c"Host: ", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str66 = private unnamed_addr constant [10 x i8] c"user-agent", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str67 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str68 = private unnamed_addr constant [19 x i8] c"User-Agent: Sparrow", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str69 = private unnamed_addr constant [6 x i8] c"accept", align 2
@.bnd66 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str70 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd67 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str71 = private unnamed_addr constant [11 x i8] c"Accept: */*", align 2
@.bnd68 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.bnd69 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd70 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str72 = private unnamed_addr constant [14 x i8] c"Content-Type: ", align 2
@.bnd71 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.bnd72 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd73 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str73 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd74 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str74 = private unnamed_addr constant [4 x i8] c"POST", align 2
@.bnd75 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str75 = private unnamed_addr constant [3 x i8] c"PUT", align 2
@.bnd76 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str76 = private unnamed_addr constant [5 x i8] c"PATCH", align 2
@.bnd77 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str77 = private unnamed_addr constant [16 x i8] c"Content-Length: ", align 2
@.bnd78 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd79 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd80 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str78 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd81 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str79 = private unnamed_addr constant [17 x i8] c"Connection: close", align 2
@.bnd82 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.bnd83 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd84 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd85 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd86 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd87 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd88 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd89 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd90 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str80 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd91 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str81 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd92 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str82 = private unnamed_addr constant [16 x i8] c"application/json", align 2
@.bnd93 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str83 = private unnamed_addr constant [4 x i8] c"POST", align 2
@.bnd94 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str84 = private unnamed_addr constant [16 x i8] c"0123456789ABCDEF", align 2
@.bnd95 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1672, label %L1671, !prof !1  ; stack extent probe
L1671:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1672
L1672:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1674, label %L1673, !prof !1
L1673:
  br label %L1675
L1675:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1674:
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
  br label %L1868
L1870:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1869
L1868:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1872 unwind label %L1871
L1872:
  br label %L1873
L1871:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1870
L1869:
  store i8 1, ptr @__finalize_failed
  br label %L1873
L1873:
  ret void
}

define linkonce_odr void @sparrow__client__destination.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 1  ; Host
  call void @sparrow__strings__str_unbound.adjust(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 29  ; Target
  call void @sparrow__strings__str_unbound.adjust(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 53  ; Origin
  call void @sparrow__strings__str_unbound.adjust(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 77  ; Header
  call void @sparrow__strings__str_unbound.adjust(ptr %t5)
  ret void
}

define linkonce_odr void @sparrow__client__destination.finalize(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 77  ; Header
  call void @sparrow__strings__str_unbound.finalize(ptr %t2)
  %t3 = getelementptr i8, ptr %t1, i64 53  ; Origin
  call void @sparrow__strings__str_unbound.finalize(ptr %t3)
  %t4 = getelementptr i8, ptr %t1, i64 29  ; Target
  call void @sparrow__strings__str_unbound.finalize(ptr %t4)
  %t5 = getelementptr i8, ptr %t1, i64 1  ; Host
  call void @sparrow__strings__str_unbound.finalize(ptr %t5)
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

declare ptr @sparrow__client_wire__split_url_s2633336377({ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__reserve_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__buffers__capacity_s2381659130(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__extend_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare ptr @sparrow__client_wire__parse_head_s4046340271({ptr, ptr}, i8, i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__consume_s2906297748(ptr nonnull dereferenceable(21), i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare i272 @sparrow__chunked__new_decoder_s4267621592(i64, i32)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare i64 @sparrow__client_wire__header_value_s2212060567({ptr, ptr}, ptr nonnull readonly dereferenceable(1623), {ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__encoding__length_s3860430708(ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 0, i32 65536}
!10 = !{i32 0, i32 6}
!11 = !{i8 0, i8 2}
!12 = !{i8 0, i8 3}
