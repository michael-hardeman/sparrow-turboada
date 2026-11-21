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
@__exc.sparrow__client__request_error = linkonce_odr constant [29 x i8] c"SPARROW.CLIENT.REQUEST_ERROR\00"
@__exc.sparrow__s3__s3_error = linkonce_odr constant [20 x i8] c"SPARROW.S3.S3_ERROR\00"



; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8, {ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8, {ptr, ptr}, {ptr, ptr})
declare ptr @sparrow__crypto__macs__to_hmac_key_s3692073962(i8, {ptr, ptr})
declare i8 @sparrow__crypto__macs__algorithm_of_s3996487306(ptr nonnull readonly dereferenceable(149))
declare {ptr, ptr} @sparrow__crypto__macs__hmac_s3207821366(ptr nonnull readonly dereferenceable(149), {ptr, ptr})
declare i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr})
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
; FUNCTION Uri_Encode
  ; [sparrow-s3-signatures.adb:11:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__uri_encode_s2889411810({ptr, ptr} %p0, i8 %p1) personality ptr @__ada_personality {
entry:
  %text_s12237 = alloca {ptr, ptr}
  %keep_slash_s12238 = alloca i8
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %digits_of_s12239 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12240 = alloca [24 x i8], align 8  ; record type
  %item__component_s12241 = alloca ptr  ; the component this iteration names
  %t53 = alloca i64  ; which component the iteration is at
  %t75 = alloca i1  ; membership choices
  %t296 = alloca ptr
  %t311 = alloca ptr
  %t321 = alloca ptr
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
  store {ptr, ptr} %p0, ptr %text_s12237
  store i8 %p1, ptr %keep_slash_s12238
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L3
L5:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L4
L3:
  ; [sparrow-s3-signatures.adb:12:7]
  ; CONST Digits_Of : {ptr, ptr}
  %t9 = getelementptr [16 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %stack.now.24 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.25 = ptrtoint ptr %stack.now.24 to i64
  %frame.reaches = sub i64 %stack.now.addr.25, %t23  ; where this frame reaches
  %stack.floor.27 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.28 = icmp ugt i64 %frame.reaches, %stack.floor.27
  br i1 %stack.fits.28, label %L8, label %L7, !prof !1  ; stack extent probe
L7:
  invoke void @__ada_stack_check(i64 %t23)  ; storage exhaustion check
          to label %L9 unwind label %L6
L9:
  br label %L8
L8:
  %t29 = alloca i8, i64 %t23, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t29)
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %a.data, i64 %t23, i1 false)
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.31
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.32
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.34, ptr %digits_of_s12239
  ; [sparrow-s3-signatures.adb:13:7]
  ; VAR Result : ptr
  %t35 = getelementptr i8, ptr %result_s12240, i64 0
  call void @llvm.memset.p0.i64(ptr %t35, i8 0, i64 24, i1 false)  ; cleared
  %t36 = getelementptr i8, ptr %result_s12240, i64 0
  %t37 = inttoptr i64 0 to ptr
  %t38 = getelementptr i8, ptr %t36, i64 4  ; Data default
  %t40 = icmp eq ptr %t37, null
  br i1 %t40, label %L11, label %L10
L10:
  %t41 = load {ptr, ptr}, ptr %t37
  br label %L12
L11:
  br label %L12
L12:
  %t39 = phi {ptr, ptr} [ %t41, %L10 ], [ zeroinitializer, %L11 ]
  store {ptr, ptr} %t39, ptr %t38
  %t42 = add i32 0, 0
  %t45 = icmp sge i32 %t42, 0
  %t46 = icmp sle i32 %t42, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L14, label %L13, !prof !1
L13:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  %t49 = inttoptr i64 %t48 to ptr
  store ptr %t49, ptr @__current_exception  ; bound check
  %t50 = load ptr, ptr @__pending_detail
  store ptr %t50, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L14:
  %t51 = getelementptr i8, ptr %t36, i64 20  ; Last default
  store i32 %t42, ptr %t51
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12240)
          to label %L15 unwind label %L6
L15:
  store i32 1, ptr %t5
  ; [sparrow-s3-signatures.adb:15:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t54 = load {ptr, ptr}, ptr %text_s12237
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
  %Item.last = sub i64 %t66, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t66, 0
  br i1 %Item.none, label %L19, label %L16, !prof !5  ; -> loop.exit / loop.init
L16:
  store i64 0, ptr %t53
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L17
L17:
  %t71 = load i64, ptr %t53
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.55, i64 %t71  ; &A (I)
  store ptr %a.elt.addr, ptr %item__component_s12241  ; the component this iteration names
  ; [sparrow-s3-signatures.adb:16:10]
  ; IF statement
  ; -- evaluate condition
  %t74 = load ptr, ptr %item__component_s12241  ; renamed address
  %t73 = load i8, ptr %t74
  store i1 true, ptr %t75
  %t76 = add i8 0, 65
  %t77 = add i8 0, 90
  %t78 = zext i8 %t73 to i32
  %t79 = zext i8 %t76 to i32
  %t80 = zext i8 %t77 to i32
  %t81 = icmp sge i32 %t78, %t79
  %t82 = icmp sle i32 %t78, %t80
  %t83 = and i1 %t81, %t82
  %t84 = xor i1 %t83, 1
  %t85 = load i1, ptr %t75
  %t86 = and i1 %t85, %t84
  store i1 %t86, ptr %t75
  %t87 = load i1, ptr %t75
  br i1 %t87, label %L22, label %L21  ; try the next choice while none has matched
L22:
  %t88 = add i8 0, 97
  %t89 = add i8 0, 122
  %t90 = zext i8 %t73 to i32
  %t91 = zext i8 %t88 to i32
  %t92 = zext i8 %t89 to i32
  %t93 = icmp sge i32 %t90, %t91
  %t94 = icmp sle i32 %t90, %t92
  %t95 = and i1 %t93, %t94
  %t96 = xor i1 %t95, 1
  %t97 = load i1, ptr %t75
  %t98 = and i1 %t97, %t96
  store i1 %t98, ptr %t75
  %t99 = load i1, ptr %t75
  br i1 %t99, label %L23, label %L21  ; try the next choice while none has matched
L23:
  %t100 = add i8 0, 48
  %t101 = add i8 0, 57
  %t102 = zext i8 %t73 to i32
  %t103 = zext i8 %t100 to i32
  %t104 = zext i8 %t101 to i32
  %t105 = icmp sge i32 %t102, %t103
  %t106 = icmp sle i32 %t102, %t104
  %t107 = and i1 %t105, %t106
  %t108 = xor i1 %t107, 1
  %t109 = load i1, ptr %t75
  %t110 = and i1 %t109, %t108
  store i1 %t110, ptr %t75
  %t111 = load i1, ptr %t75
  br i1 %t111, label %L24, label %L21  ; try the next choice while none has matched
L24:
  %t112 = add i8 0, 45
  %t113 = icmp eq i8 %t73, %t112
  %t114 = xor i1 %t113, 1
  %t115 = load i1, ptr %t75
  %t116 = and i1 %t115, %t114
  store i1 %t116, ptr %t75
  %t117 = load i1, ptr %t75
  br i1 %t117, label %L25, label %L21  ; try the next choice while none has matched
L25:
  %t118 = add i8 0, 46
  %t119 = icmp eq i8 %t73, %t118
  %t120 = xor i1 %t119, 1
  %t121 = load i1, ptr %t75
  %t122 = and i1 %t121, %t120
  store i1 %t122, ptr %t75
  %t123 = load i1, ptr %t75
  br i1 %t123, label %L26, label %L21  ; try the next choice while none has matched
L26:
  %t124 = add i8 0, 95
  %t125 = icmp eq i8 %t73, %t124
  %t126 = xor i1 %t125, 1
  %t127 = load i1, ptr %t75
  %t128 = and i1 %t127, %t126
  store i1 %t128, ptr %t75
  %t129 = load i1, ptr %t75
  br i1 %t129, label %L27, label %L21  ; try the next choice while none has matched
L27:
  %t130 = add i8 0, 126
  %t131 = icmp eq i8 %t73, %t130
  %t132 = xor i1 %t131, 1
  %t133 = load i1, ptr %t75
  %t134 = and i1 %t133, %t132
  store i1 %t134, ptr %t75
  br label %L21
L21:
  %t135 = load i1, ptr %t75
  %t136 = xor i1 %t135, 1
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br label %Lorelse_check30
Lorelse_check30:
  br i1 %t138, label %Lorelse_done29, label %Lorelse_right28
Lorelse_right28:
  %t139 = load i8, ptr %keep_slash_s12238, !range !7
  %t140 = icmp ne i8 %t139, 0
  br label %Landthen_check33
Landthen_check33:
  br i1 %t140, label %Landthen_right31, label %Landthen_done32
Landthen_right31:
  %t142 = load ptr, ptr %item__component_s12241  ; renamed address
  %t141 = load i8, ptr %t142
  %t143 = add i8 0, 47
  %t144 = icmp eq i8 %t141, %t143
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br label %Landthen_merge34
Landthen_merge34:
  br label %Landthen_done32
Landthen_done32:
  %t147 = phi i1 [ false, %Landthen_check33 ], [ %t146, %Landthen_merge34 ]
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br label %Lorelse_merge35
Lorelse_merge35:
  br label %Lorelse_done29
Lorelse_done29:
  %t150 = phi i1 [ true, %Lorelse_check30 ], [ %t149, %Lorelse_merge35 ]
  %t151 = zext i1 %t150 to i8
  %t152 = icmp ne i8 %t151, 0
  br i1 %t152, label %L36, label %L37  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L36:
  ; [sparrow-s3-signatures.adb:19:13]
  ; CALL Append
  ; apply Append (procedure)
  %t155 = load ptr, ptr %item__component_s12241  ; renamed address
  %t154 = load i8, ptr %t155
  %t158 = zext i8 %t154 to i32
  %t159 = icmp sge i32 %t158, 0
  %t160 = icmp sle i32 %t158, 255
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L39, label %L38, !prof !1
L38:
  %t162 = ptrtoint ptr @__exc.constraint_error to i64
  %t163 = inttoptr i64 %t162 to ptr
  store ptr %t163, ptr @__current_exception  ; bound check
  %t164 = load ptr, ptr @__pending_detail
  store ptr %t164, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L39:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12240, i8 %t154)
          to label %L40 unwind label %L6
L40:
  br label %L20
L37:
  ; -- ELSE branch
  ; [sparrow-s3-signatures.adb:21:13]
  ; CALL Append
  ; apply Append (procedure)
  %t166 = add i8 0, 37
  %t169 = zext i8 %t166 to i32
  %t170 = icmp sge i32 %t169, 0
  %t171 = icmp sle i32 %t169, 255
  %t172 = and i1 %t170, %t171
  br i1 %t172, label %L42, label %L41, !prof !1
L41:
  %t173 = ptrtoint ptr @__exc.constraint_error to i64
  %t174 = inttoptr i64 %t173 to ptr
  store ptr %t174, ptr @__current_exception  ; bound check
  %t175 = load ptr, ptr @__pending_detail
  store ptr %t175, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L42:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12240, i8 %t166)
          to label %L43 unwind label %L6
L43:
  ; [sparrow-s3-signatures.adb:22:13]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Digits_Of (symbol)
  %t177 = load {ptr, ptr}, ptr %digits_of_s12239
  %a.data.178 = extractvalue {ptr, ptr} %t177, 0
  %a.bounds.179 = extractvalue {ptr, ptr} %t177, 1
  %a1.first.addr.180 = getelementptr inbounds i32, ptr %a.bounds.179, i32 0
  %a1.first.181 = load i32, ptr %a1.first.addr.180
  %a1.last.addr.182 = getelementptr inbounds i32, ptr %a.bounds.179, i32 1
  %a1.last.183 = load i32, ptr %a1.last.addr.182
  %t186 = load ptr, ptr %item__component_s12241  ; renamed address
  %t185 = load i8, ptr %t186
  %t187 = zext i8 %t185 to i32
  %t188 = add i32 0, 16
  %t189 = sdiv i32 %t187, %t188
  %t190 = add i32 0, 1
  %t192 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t189, i32 %t190)
  %t193 = extractvalue {i32, i1} %t192, 0
  %t194 = extractvalue {i32, i1} %t192, 1
  br i1 %t194, label %L44, label %L45, !prof !0
L44:
  %t195 = ptrtoint ptr @__exc.constraint_error to i64
  %t196 = inttoptr i64 %t195 to ptr
  store ptr %t196, ptr @__current_exception  ; arithmetic overflow
  %t197 = load ptr, ptr @__pending_detail
  store ptr %t197, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L45:
  %a.last = sext i32 %t193 to i64
  %t199 = sext i32 %a1.first.181 to i64
  %t200 = sext i32 %a1.last.183 to i64
  %index.offset = sub i64 %a.last, %t199  ; index - first
  %t202 = sub i64 %t200, %t199
  %t203 = add i64 %t202, 1
  %t204 = icmp slt i64 %t203, 1
  %index.room = select i1 %t204, i64 0, i64 %t203  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L46, label %L47, !prof !0
L46:
  %t207 = ptrtoint ptr @__exc.constraint_error to i64
  %t208 = inttoptr i64 %t207 to ptr
  store ptr %t208, ptr @__current_exception  ; index check failed
  %t209 = load ptr, ptr @__pending_detail
  store ptr %t209, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L47:
  %t210 = sext i32 %t193 to i64
  %t211 = sext i32 %a1.first.181 to i64
  %elt.offset = sub nsw i64 %t210, %t211  ; index - A'FIRST
  %a.elt.addr.213 = getelementptr inbounds i8, ptr %a.data.178, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.213  ; A (I)
  %t217 = zext i8 %a.elt to i32
  %t218 = icmp sge i32 %t217, 0
  %t219 = icmp sle i32 %t217, 255
  %t220 = and i1 %t218, %t219
  br i1 %t220, label %L49, label %L48, !prof !1
L48:
  %t221 = ptrtoint ptr @__exc.constraint_error to i64
  %t222 = inttoptr i64 %t221 to ptr
  store ptr %t222, ptr @__current_exception  ; bound check
  %t223 = load ptr, ptr @__pending_detail
  store ptr %t223, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L49:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12240, i8 %a.elt)
          to label %L50 unwind label %L6
L50:
  ; [sparrow-s3-signatures.adb:23:13]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Digits_Of (symbol)
  %t225 = load {ptr, ptr}, ptr %digits_of_s12239
  %a.data.226 = extractvalue {ptr, ptr} %t225, 0
  %a.bounds.227 = extractvalue {ptr, ptr} %t225, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t234 = load ptr, ptr %item__component_s12241  ; renamed address
  %t233 = load i8, ptr %t234
  %t235 = zext i8 %t233 to i32
  %t236 = add i32 0, 16
  %t237 = and i32 %t235, 15  ; mod a power of two
  %t238 = add i32 0, 1
  %t240 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t237, i32 %t238)
  %t241 = extractvalue {i32, i1} %t240, 0
  %t242 = extractvalue {i32, i1} %t240, 1
  br i1 %t242, label %L51, label %L52, !prof !0
L51:
  %t243 = ptrtoint ptr @__exc.constraint_error to i64
  %t244 = inttoptr i64 %t243 to ptr
  store ptr %t244, ptr @__current_exception  ; arithmetic overflow
  %t245 = load ptr, ptr @__pending_detail
  store ptr %t245, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L52:
  %a.last.246 = sext i32 %t241 to i64
  %t247 = sext i32 %a1.first.229 to i64
  %t248 = sext i32 %a1.last.231 to i64
  %index.offset.249 = sub i64 %a.last.246, %t247  ; index - first
  %t250 = sub i64 %t248, %t247
  %t251 = add i64 %t250, 1
  %t252 = icmp slt i64 %t251, 1
  %index.room.253 = select i1 %t252, i64 0, i64 %t251  ; the elements
  %index.outside.254 = icmp uge i64 %index.offset.249, %index.room.253
  br i1 %index.outside.254, label %L53, label %L54, !prof !0
L53:
  %t255 = ptrtoint ptr @__exc.constraint_error to i64
  %t256 = inttoptr i64 %t255 to ptr
  store ptr %t256, ptr @__current_exception  ; index check failed
  %t257 = load ptr, ptr @__pending_detail
  store ptr %t257, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L54:
  %t258 = sext i32 %t241 to i64
  %t259 = sext i32 %a1.first.229 to i64
  %elt.offset.260 = sub nsw i64 %t258, %t259  ; index - A'FIRST
  %a.elt.addr.261 = getelementptr inbounds i8, ptr %a.data.226, i64 %elt.offset.260  ; &A (I)
  %a.elt.262 = load i8, ptr %a.elt.addr.261  ; A (I)
  %t265 = zext i8 %a.elt.262 to i32
  %t266 = icmp sge i32 %t265, 0
  %t267 = icmp sle i32 %t265, 255
  %t268 = and i1 %t266, %t267
  br i1 %t268, label %L56, label %L55, !prof !1
L55:
  %t269 = ptrtoint ptr @__exc.constraint_error to i64
  %t270 = inttoptr i64 %t269 to ptr
  store ptr %t270, ptr @__current_exception  ; bound check
  %t271 = load ptr, ptr @__pending_detail
  store ptr %t271, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L56:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12240, i8 %a.elt.262)
          to label %L57 unwind label %L6
L57:
  br label %L20
  ; -- END IF
L20:
  br label %L18
L18:
  %t272 = icmp eq i64 %t71, %Item.last
  br i1 %t272, label %L19, label %L58  ; -> loop.exit / loop.inc
L58:
  %t273 = add nsw i64 %t71, 1
  store i64 %t273, ptr %t53
  br label %L17
L19:
  ; [sparrow-s3-signatures.adb:26:7]
  ; RETURN from Uri_Encode
  ; apply To_Str (function)
  %t275 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12240)
          to label %L59 unwind label %L6
L59:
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
  %a.block.bytes = add i64 %t288, 8  ; bounds and elements together
  %a.bounds.290 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L60 unwind label %L6
L60:
  %a.data.291 = getelementptr i8, ptr %a.bounds.290, i64 8
  %a.bounds.292 = extractvalue {ptr, ptr} %t275, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.290, ptr %a.bounds.292, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.291, ptr %a.data.276, i64 %t288, i1 false)
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %a.data.291, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr %a.bounds.290, 1
  %t295 = call ptr @__ada_master_current()
  store ptr %t295, ptr %t296
  br label %L61
L63:
  %t297 = load ptr, ptr %t296
  call void @__ada_master_unwind(ptr %t297)
  br label %L62
L61:
  br label %L65
L65:
  %t298 = load i32, ptr %t5
  switch i32 %t298, label %L66 [ i32 1, label %L67 ]
L67:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12240)
          to label %L68 unwind label %L64
L68:
  br label %L65
L64:
  %t301 = landingpad { ptr, i32 }
          cleanup
  br label %L63
L62:
  store i8 1, ptr @__finalize_failed
  br label %L65
L66:
  %t302 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t303 = icmp ne i8 %t302, 0
  br i1 %t303, label %L69, label %L70, !prof !0
L69:
  %t304 = ptrtoint ptr @__exc.program_error to i64
  %t305 = inttoptr i64 %t304 to ptr
  store ptr %t305, ptr @__current_exception  ; a Finalize propagated an exception
  %t306 = load ptr, ptr @__pending_detail
  store ptr %t306, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L5
L70:
  ret {ptr, ptr} %fat.294
L6:
  %t307 = landingpad { ptr, i32 }
          cleanup
  br label %L5
L4:
  %t308 = call i64 @__ada_current_exception()
  %t309 = load ptr, ptr @__reported_detail
  %t310 = call ptr @__ada_master_current()
  store ptr %t310, ptr %t311
  br label %L72
L74:
  %t312 = load ptr, ptr %t311
  call void @__ada_master_unwind(ptr %t312)
  br label %L73
L72:
  br label %L76
L76:
  %t313 = load i32, ptr %t5
  switch i32 %t313, label %L77 [ i32 1, label %L78 ]
L78:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12240)
          to label %L79 unwind label %L75
L79:
  br label %L76
L75:
  %t316 = landingpad { ptr, i32 }
          cleanup
  br label %L74
L73:
  store i8 1, ptr @__finalize_failed
  br label %L76
L77:
  %t317 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t318 = icmp ne i8 %t317, 0
  br i1 %t318, label %L80, label %L81, !prof !0
L80:
  br label %L82
L82:
  %t319 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t319)  ; a Finalize propagated an exception
  unreachable
L81:
  store ptr %t309, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t308)  ; propagates after finalization
  unreachable
L71:
  %t320 = call ptr @__ada_master_current()
  store ptr %t320, ptr %t321
  br label %L83
L85:
  %t322 = load ptr, ptr %t321
  call void @__ada_master_unwind(ptr %t322)
  br label %L84
L83:
  br label %L87
L87:
  %t323 = load i32, ptr %t5
  switch i32 %t323, label %L88 [ i32 1, label %L89 ]
L89:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12240)
          to label %L90 unwind label %L86
L90:
  br label %L87
L86:
  %t326 = landingpad { ptr, i32 }
          cleanup
  br label %L85
L84:
  store i8 1, ptr @__finalize_failed
  br label %L87
L88:
  %t327 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t328 = icmp ne i8 %t327, 0
  br i1 %t328, label %L91, label %L92, !prof !0
L91:
  br label %L82  ; a Finalize propagated an exception
L92:
  br label %L82  ; missing return
}


; ============================================================
; FUNCTION Amz_Date
  ; [sparrow-s3-signatures.adb:29:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__amz_date_s3849867844(i64 %p0) {
entry:
  %time_s12243 = alloca i64
  %text_s12244 = alloca [24 x i8], align 4
  %t9 = alloca i192, align 8  ; the result came back as a value
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.82 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.103 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.127 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.148 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.169 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L94, label %L93, !prof !1  ; stack extent probe
L93:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L94
L94:
  store i64 %p0, ptr %time_s12243
  ; [sparrow-s3-signatures.adb:30:7]
  ; CONST Text : ptr
  ; apply Rfc3339 (function)
  ; apply To_Microseconds (function)
  %t6 = load i64, ptr %time_s12243
  %t7 = call i64 @sparrow__times__to_microseconds_s2798457269(i64 %t6)
  %t8 = call i192 @sparrow__times__rfc3339_s3411323312(i64 %t7)
  store i192 %t8, ptr %t9, align 8
  %t12 = sext i32 1 to i64
  %t13 = sext i32 24 to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t20 = sext i32 1 to i64
  %t21 = sext i32 24 to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = sext i32 1 to i64
  %t27 = sext i32 24 to i64
  %t28 = sub i64 %t27, %t26
  %t29 = add i64 %t28, 1
  %t30 = icmp sgt i64 %t26, %t27
  %t31 = select i1 %t30, i64 0, i64 %t29
  %t32 = sext i32 1 to i64
  %t33 = sext i32 24 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = icmp ne i64 %t31, 0
  %t39 = icmp ne i64 %t17, 0
  %t40 = or i1 %t38, %t39
  %t41 = icmp ne i64 %t25, %t37
  %t42 = and i1 %t41, %t40
  br i1 %t42, label %L95, label %L96, !prof !0
L95:
  br label %L97
L97:
  %t43 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t43)  ; length check failed
  unreachable
L96:
  call void @llvm.memmove.p0.p0.i64(ptr %text_s12244, ptr %t9, i64 24, i1 false)
  ; [sparrow-s3-signatures.adb:32:7]
  ; RETURN from Amz_Date
  ; apply Text (symbol)
  %t46 = add i32 0, 1
  %t47 = add i32 0, 4
  %t50 = icmp slt i32 %t46, 1
  %t51 = icmp sgt i32 %t46, 24
  %t52 = or i1 %t50, %t51
  %t53 = icmp slt i32 %t47, 1
  %t54 = or i1 %t52, %t53
  %t55 = icmp sgt i32 %t47, 24
  %t56 = or i1 %t54, %t55
  %t57 = icmp sle i32 %t46, %t47
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L98, label %L99, !prof !0
L98:
  br label %L97  ; slice bound outside array
L99:
  %t59 = sub i32 %t46, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t59  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t46, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t47, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  ; apply Text (symbol)
  %t67 = add i32 0, 6
  %t68 = add i32 0, 7
  %t71 = icmp slt i32 %t67, 1
  %t72 = icmp sgt i32 %t67, 24
  %t73 = or i1 %t71, %t72
  %t74 = icmp slt i32 %t68, 1
  %t75 = or i1 %t73, %t74
  %t76 = icmp sgt i32 %t68, 24
  %t77 = or i1 %t75, %t76
  %t78 = icmp sle i32 %t67, %t68
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L100, label %L101, !prof !0
L100:
  br label %L97  ; slice bound outside array
L101:
  %t80 = sub i32 %t67, 1
  %slice.data.81 = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t80  ; &A (slice'FIRST)
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.slot.82, i32 0
  store i32 %t67, ptr %a1.first.addr.83
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.slot.82, i32 1
  store i32 %t68, ptr %a1.last.addr.84
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %slice.data.81, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr %a.bounds.slot.82, 1
  ; apply Text (symbol)
  %t88 = add i32 0, 9
  %t89 = add i32 0, 10
  %t92 = icmp slt i32 %t88, 1
  %t93 = icmp sgt i32 %t88, 24
  %t94 = or i1 %t92, %t93
  %t95 = icmp slt i32 %t89, 1
  %t96 = or i1 %t94, %t95
  %t97 = icmp sgt i32 %t89, 24
  %t98 = or i1 %t96, %t97
  %t99 = icmp sle i32 %t88, %t89
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L102, label %L103, !prof !0
L102:
  br label %L97  ; slice bound outside array
L103:
  %t101 = sub i32 %t88, 1
  %slice.data.102 = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t101  ; &A (slice'FIRST)
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.slot.103, i32 0
  store i32 %t88, ptr %a1.first.addr.104
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.slot.103, i32 1
  store i32 %t89, ptr %a1.last.addr.105
  %fat.data.106 = insertvalue {ptr, ptr} undef, ptr %slice.data.102, 0
  %fat.107 = insertvalue {ptr, ptr} %fat.data.106, ptr %a.bounds.slot.103, 1
  %t108 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %t108, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr @.bnd2, 1
  ; apply Text (symbol)
  %t112 = add i32 0, 12
  %t113 = add i32 0, 13
  %t116 = icmp slt i32 %t112, 1
  %t117 = icmp sgt i32 %t112, 24
  %t118 = or i1 %t116, %t117
  %t119 = icmp slt i32 %t113, 1
  %t120 = or i1 %t118, %t119
  %t121 = icmp sgt i32 %t113, 24
  %t122 = or i1 %t120, %t121
  %t123 = icmp sle i32 %t112, %t113
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L104, label %L105, !prof !0
L104:
  br label %L97  ; slice bound outside array
L105:
  %t125 = sub i32 %t112, 1
  %slice.data.126 = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t125  ; &A (slice'FIRST)
  %a1.first.addr.128 = getelementptr inbounds i32, ptr %a.bounds.slot.127, i32 0
  store i32 %t112, ptr %a1.first.addr.128
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.slot.127, i32 1
  store i32 %t113, ptr %a1.last.addr.129
  %fat.data.130 = insertvalue {ptr, ptr} undef, ptr %slice.data.126, 0
  %fat.131 = insertvalue {ptr, ptr} %fat.data.130, ptr %a.bounds.slot.127, 1
  ; apply Text (symbol)
  %t133 = add i32 0, 15
  %t134 = add i32 0, 16
  %t137 = icmp slt i32 %t133, 1
  %t138 = icmp sgt i32 %t133, 24
  %t139 = or i1 %t137, %t138
  %t140 = icmp slt i32 %t134, 1
  %t141 = or i1 %t139, %t140
  %t142 = icmp sgt i32 %t134, 24
  %t143 = or i1 %t141, %t142
  %t144 = icmp sle i32 %t133, %t134
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L106, label %L107, !prof !0
L106:
  br label %L97  ; slice bound outside array
L107:
  %t146 = sub i32 %t133, 1
  %slice.data.147 = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t146  ; &A (slice'FIRST)
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.slot.148, i32 0
  store i32 %t133, ptr %a1.first.addr.149
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.slot.148, i32 1
  store i32 %t134, ptr %a1.last.addr.150
  %fat.data.151 = insertvalue {ptr, ptr} undef, ptr %slice.data.147, 0
  %fat.152 = insertvalue {ptr, ptr} %fat.data.151, ptr %a.bounds.slot.148, 1
  ; apply Text (symbol)
  %t154 = add i32 0, 18
  %t155 = add i32 0, 19
  %t158 = icmp slt i32 %t154, 1
  %t159 = icmp sgt i32 %t154, 24
  %t160 = or i1 %t158, %t159
  %t161 = icmp slt i32 %t155, 1
  %t162 = or i1 %t160, %t161
  %t163 = icmp sgt i32 %t155, 24
  %t164 = or i1 %t162, %t163
  %t165 = icmp sle i32 %t154, %t155
  %t166 = and i1 %t164, %t165
  br i1 %t166, label %L108, label %L109, !prof !0
L108:
  br label %L97  ; slice bound outside array
L109:
  %t167 = sub i32 %t154, 1
  %slice.data.168 = getelementptr inbounds [1 x i8], ptr %text_s12244, i32 %t167  ; &A (slice'FIRST)
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.slot.169, i32 0
  store i32 %t154, ptr %a1.first.addr.170
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.slot.169, i32 1
  store i32 %t155, ptr %a1.last.addr.171
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %slice.data.168, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr %a.bounds.slot.169, 1
  %t174 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.175 = insertvalue {ptr, ptr} undef, ptr %t174, 0
  %fat.176 = insertvalue {ptr, ptr} %fat.data.175, ptr @.bnd3, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.180
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.183 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %a.data.188 = extractvalue {ptr, ptr} %fat.86, 0
  %a.bounds.189 = extractvalue {ptr, ptr} %fat.107, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.191 = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %a.data.194 = extractvalue {ptr, ptr} %fat.107, 0
  %a.bounds.195 = extractvalue {ptr, ptr} %fat.110, 1
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  %a1.first.197 = load i32, ptr %a1.first.addr.196
  %a1.last.addr.198 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  %a1.last.199 = load i32, ptr %a1.last.addr.198
  %a.data.200 = extractvalue {ptr, ptr} %fat.110, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %fat.131, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %a.data.206 = extractvalue {ptr, ptr} %fat.131, 0
  %a.bounds.207 = extractvalue {ptr, ptr} %fat.152, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %a.data.212 = extractvalue {ptr, ptr} %fat.152, 0
  %a.bounds.213 = extractvalue {ptr, ptr} %fat.173, 1
  %a1.first.addr.214 = getelementptr inbounds i32, ptr %a.bounds.213, i32 0
  %a1.first.215 = load i32, ptr %a1.first.addr.214
  %a1.last.addr.216 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  %a1.last.217 = load i32, ptr %a1.last.addr.216
  %a.data.218 = extractvalue {ptr, ptr} %fat.173, 0
  %a.bounds.219 = extractvalue {ptr, ptr} %fat.176, 1
  %a1.first.addr.220 = getelementptr inbounds i32, ptr %a.bounds.219, i32 0
  %a1.first.221 = load i32, ptr %a1.first.addr.220
  %a1.last.addr.222 = getelementptr inbounds i32, ptr %a.bounds.219, i32 1
  %a1.last.223 = load i32, ptr %a1.last.addr.222
  %a.data.224 = extractvalue {ptr, ptr} %fat.176, 0
  %t225 = sext i32 %a1.first to i64
  %t226 = sext i32 %a1.last to i64
  %t227 = sub i64 %t226, %t225
  %t228 = add i64 %t227, 1
  %t229 = icmp sgt i64 %t225, %t226
  %t230 = select i1 %t229, i64 0, i64 %t228
  %t231 = sext i32 %a1.first.185 to i64
  %t232 = sext i32 %a1.last.187 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %t237 = add i64 %t230, %t236
  %t238 = sext i32 %a1.first.191 to i64
  %t239 = sext i32 %a1.last.193 to i64
  %t240 = sub i64 %t239, %t238
  %t241 = add i64 %t240, 1
  %t242 = icmp sgt i64 %t238, %t239
  %t243 = select i1 %t242, i64 0, i64 %t241
  %t244 = add i64 %t237, %t243
  %t245 = sext i32 %a1.first.197 to i64
  %t246 = sext i32 %a1.last.199 to i64
  %t247 = sub i64 %t246, %t245
  %t248 = add i64 %t247, 1
  %t249 = icmp sgt i64 %t245, %t246
  %t250 = select i1 %t249, i64 0, i64 %t248
  %t251 = add i64 %t244, %t250
  %t252 = sext i32 %a1.first.203 to i64
  %t253 = sext i32 %a1.last.205 to i64
  %t254 = sub i64 %t253, %t252
  %t255 = add i64 %t254, 1
  %t256 = icmp sgt i64 %t252, %t253
  %t257 = select i1 %t256, i64 0, i64 %t255
  %t258 = add i64 %t251, %t257
  %t259 = sext i32 %a1.first.209 to i64
  %t260 = sext i32 %a1.last.211 to i64
  %t261 = sub i64 %t260, %t259
  %t262 = add i64 %t261, 1
  %t263 = icmp sgt i64 %t259, %t260
  %t264 = select i1 %t263, i64 0, i64 %t262
  %t265 = add i64 %t258, %t264
  %t266 = sext i32 %a1.first.215 to i64
  %t267 = sext i32 %a1.last.217 to i64
  %t268 = sub i64 %t267, %t266
  %t269 = add i64 %t268, 1
  %t270 = icmp sgt i64 %t266, %t267
  %t271 = select i1 %t270, i64 0, i64 %t269
  %t272 = add i64 %t265, %t271
  %t273 = sext i32 %a1.first.221 to i64
  %t274 = sext i32 %a1.last.223 to i64
  %t275 = sub i64 %t274, %t273
  %t276 = add i64 %t275, 1
  %t277 = icmp sgt i64 %t273, %t274
  %t278 = select i1 %t277, i64 0, i64 %t276
  %t279 = add i64 %t272, %t278
  %t280 = icmp eq i64 %t230, 0
  %t281 = select i1 %t280, i32 %a1.first.185, i32 %a1.first  ; result low (null-left → right's low)
  %t282 = icmp eq i64 %t237, 0
  %t283 = select i1 %t282, i32 %a1.first.191, i32 %t281  ; result low (null-left → right's low)
  %t284 = icmp eq i64 %t244, 0
  %t285 = select i1 %t284, i32 %a1.first.197, i32 %t283  ; result low (null-left → right's low)
  %t286 = icmp eq i64 %t251, 0
  %t287 = select i1 %t286, i32 %a1.first.203, i32 %t285  ; result low (null-left → right's low)
  %t288 = icmp eq i64 %t258, 0
  %t289 = select i1 %t288, i32 %a1.first.209, i32 %t287  ; result low (null-left → right's low)
  %t290 = icmp eq i64 %t265, 0
  %t291 = select i1 %t290, i32 %a1.first.215, i32 %t289  ; result low (null-left → right's low)
  %t292 = icmp eq i64 %t272, 0
  %t293 = select i1 %t292, i32 %a1.first.221, i32 %t291  ; result low (null-left → right's low)
  %t294 = sext i32 %t293 to i64
  %t295 = add i64 %t294, %t279
  %t296 = sub i64 %t295, 1  ; low + total_len - 1
  %t297 = sext i32 %a1.last.223 to i64
  %t298 = select i1 %t292, i64 %t297, i64 %t296  ; result high (null-left → right's high)
  %t299 = icmp ne i64 %t279, 0
  %t301 = sext i32 2147483647 to i64
  %t302 = icmp sgt i64 %t298, %t301
  %t303 = and i1 %t302, %t299  ; upper-bound check (non-null result)
  br i1 %t303, label %L110, label %L111, !prof !0
L110:
  br label %L97  ; catenation result upper bound exceeds index subtype
L111:
  %a.block.bytes = add i64 %t279, 8  ; bounds and elements together
  %a.bounds.305 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.306 = getelementptr i8, ptr %a.bounds.305, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.306, ptr %a.data, i64 %t230, i1 false)
  %t307 = getelementptr i8, ptr %a.data.306, i64 %t230
  call void @llvm.memcpy.p0.p0.i64(ptr %t307, ptr %a.data.188, i64 %t236, i1 false)
  %t308 = add i64 %t230, %t236  ; past operand 2
  %t309 = getelementptr i8, ptr %a.data.306, i64 %t308
  call void @llvm.memcpy.p0.p0.i64(ptr %t309, ptr %a.data.194, i64 %t243, i1 false)
  %t310 = add i64 %t308, %t243  ; past operand 3
  %t311 = getelementptr i8, ptr %a.data.306, i64 %t310
  call void @llvm.memcpy.p0.p0.i64(ptr %t311, ptr %a.data.200, i64 %t250, i1 false)
  %t312 = add i64 %t310, %t250  ; past operand 4
  %t313 = getelementptr i8, ptr %a.data.306, i64 %t312
  call void @llvm.memcpy.p0.p0.i64(ptr %t313, ptr %a.data.206, i64 %t257, i1 false)
  %t314 = add i64 %t312, %t257  ; past operand 5
  %t315 = getelementptr i8, ptr %a.data.306, i64 %t314
  call void @llvm.memcpy.p0.p0.i64(ptr %t315, ptr %a.data.212, i64 %t264, i1 false)
  %t316 = add i64 %t314, %t264  ; past operand 6
  %t317 = getelementptr i8, ptr %a.data.306, i64 %t316
  call void @llvm.memcpy.p0.p0.i64(ptr %t317, ptr %a.data.218, i64 %t271, i1 false)
  %t318 = add i64 %t316, %t271  ; past operand 7
  %t319 = getelementptr i8, ptr %a.data.306, i64 %t318
  call void @llvm.memcpy.p0.p0.i64(ptr %t319, ptr %a.data.224, i64 %t278, i1 false)
  %t320 = trunc i64 %t298 to i32
  %a1.first.addr.321 = getelementptr inbounds i32, ptr %a.bounds.305, i32 0
  store i32 %t293, ptr %a1.first.addr.321
  %a1.last.addr.322 = getelementptr inbounds i32, ptr %a.bounds.305, i32 1
  store i32 %t320, ptr %a1.last.addr.322
  %fat.data.323 = insertvalue {ptr, ptr} undef, ptr %a.data.306, 0
  %fat.324 = insertvalue {ptr, ptr} %fat.data.323, ptr %a.bounds.305, 1
  ret {ptr, ptr} %fat.324
}


; ============================================================
; FUNCTION Payload_Hash
  ; [sparrow-s3-signatures.adb:36:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__payload_hash_s2511072277({ptr, ptr} %p0) inlinehint {
entry:
  %content_s12245 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L113, label %L112, !prof !1  ; stack extent probe
L112:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L113
L113:
  store {ptr, ptr} %p0, ptr %content_s12245
  ; [sparrow-s3-signatures.adb:37:14]
  ; RETURN from Payload_Hash
  ; apply To_Hex (function)
  ; apply Hash (function)
  %t6 = load {ptr, ptr}, ptr %content_s12245
  %t7 = call {ptr, ptr} @sparrow__crypto__hashes__hash_s2613452515(i8 0, {ptr, ptr} %t6)
  %t8 = call {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr} %t7)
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
  %t21 = mul i64 %t20, 1
  %a.block.bytes = add i64 %t21, 8  ; bounds and elements together
  %a.bounds.23 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.24 = getelementptr i8, ptr %a.bounds.23, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.23, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.24, ptr %a.data, i64 %t21, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.23, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; PROCEDURE Sort
  ; [turboada-runtime-legacy.ada:4837:3]
; ============================================================
define void @sparrow__s3__signatures__sort_s2708223816(ptr nonnull %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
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
  ; Frame for nested function access
  %container_s12251 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  store i1 true, ptr @precedes_s12253.elab  ; Precedes body elaborated
  store i1 true, ptr @exchange_s12256.elab  ; Exchange body elaborated
  ; [turboada-runtime-legacy.ada:4847:7]
  ; CALL Sort
  ; apply Sort (procedure)
  %t7 = load {ptr, ptr}, ptr %container_s12251
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t12 = load {ptr, ptr}, ptr %container_s12251
  %a.bounds.13 = extractvalue {ptr, ptr} %t12, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.13, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  call void @sort_s12276(ptr %__frame_base, i32 %a1.first, i32 %a1.last)
  ret void
}


; ============================================================
; PROCEDURE Sort (nested)
  ; [turboada-runtime-legacy.ada:4812:3]
; ============================================================
define internal void @sort_s12276(ptr %__parent_frame, i32 %p0, i32 %p1) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %last_s12264 = alloca i32
  %count_s12266 = alloca i32
  %root_s12274 = alloca i32  ; loop parameter
  %size_s12275 = alloca i32  ; loop parameter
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
  ; Frame for nested function access
  %t5 = getelementptr i8, ptr %__frame_base, i64 8
  store ptr %__parent_frame, ptr %t5
  %first_s12263 = getelementptr i8, ptr %__frame_base, i64 0
  store i32 %p0, ptr %first_s12263
  store i32 %p1, ptr %last_s12264
  ; [turboada-runtime-legacy.ada:4813:5]
  ; CONST Count : i32
  ; [turboada-runtime-legacy.ada:4813:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load i32, ptr %last_s12264
  %t7 = load i32, ptr %first_s12263
  %t8 = icmp slt i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L119, label %L120  ; IF expression condition
L119:
  %t11 = add i32 0, 0
  br label %L121
L121:
  br label %L118
L120:
  %t13 = load i32, ptr %last_s12264
  %t15 = load i32, ptr %first_s12263
  %t17 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t13, i32 %t15)
  %t18 = extractvalue {i32, i1} %t17, 0
  %t19 = extractvalue {i32, i1} %t17, 1
  br i1 %t19, label %L122, label %L123, !prof !0
L122:
  br label %L124
L124:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; arithmetic overflow
  unreachable
L123:
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t18, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L125, label %L126, !prof !0
L125:
  br label %L124  ; arithmetic overflow
L126:
  br label %L127
L127:
  br label %L118
L118:
  %t26 = phi i32 [ %t11, %L121 ], [ %t24, %L127 ]
  store i32 %t26, ptr %count_s12266
  store i1 true, ptr @at_position_s12267.elab  ; At_Position body elaborated
  store i1 true, ptr @sift_s12269.elab  ; Sift body elaborated
  ; [turboada-runtime-legacy.ada:4829:7]
  ; FOR Root IN REVERSE ... LOOP
  ; -- storage for loop parameter Root
  ; -- compute range bounds
  %t27 = add i32 0, 1
  %t28 = load i32, ptr %count_s12266
  %t29 = add i32 0, 2
  %t30 = sdiv i32 %t28, %t29
  ; -- loop.entry: no iteration at all if the range is null
  %Root.range.null = icmp sgt i32 %t27, %t30
  br i1 %Root.range.null, label %L131, label %L128, !prof !5  ; -> loop.exit / loop.init
L128:
  store i32 %t30, ptr %root_s12274
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L129
L129:
  %t33 = load i32, ptr %root_s12274
  ; [turboada-runtime-legacy.ada:4830:9]
  ; CALL Sift
  ; apply Sift (procedure)
  %t34 = load i32, ptr %root_s12274
  %t35 = load i32, ptr %count_s12266
  call void @sift_s12269(ptr %__frame_base, i32 %t34, i32 %t35)
  br label %L130
L130:
  %Root.at.last = icmp eq i32 %t33, %t27
  br i1 %Root.at.last, label %L131, label %L132  ; -> loop.exit / loop.inc
L132:
  %t37 = sub nsw i32 %t33, 1
  store i32 %t37, ptr %root_s12274
  br label %L129
L131:
  ; [turboada-runtime-legacy.ada:4832:7]
  ; FOR Size IN REVERSE ... LOOP
  ; -- storage for loop parameter Size
  ; -- compute range bounds
  %t38 = add i32 0, 2
  %t39 = load i32, ptr %count_s12266
  ; -- loop.entry: no iteration at all if the range is null
  %Size.range.null = icmp sgt i32 %t38, %t39
  br i1 %Size.range.null, label %L136, label %L133, !prof !5  ; -> loop.exit / loop.init
L133:
  store i32 %t39, ptr %size_s12275
  %iteration.mark.41 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L134
L134:
  %t42 = load i32, ptr %size_s12275
  ; [turboada-runtime-legacy.ada:4833:9]
  ; CALL Swap
  ; apply Swap (procedure)
  ; apply At_Position (function)
  %t43 = add i32 0, 1
  %t44 = call i32 @at_position_s12267(ptr %__frame_base, i32 %t43)
  ; apply At_Position (function)
  %t45 = load i32, ptr %size_s12275
  %t46 = call i32 @at_position_s12267(ptr %__frame_base, i32 %t45)
  call void @exchange_s12256(ptr %__parent_frame, i32 %t44, i32 %t46)
  ; [turboada-runtime-legacy.ada:4834:9]
  ; CALL Sift
  ; apply Sift (procedure)
  %t47 = add i32 0, 1
  %t48 = load i32, ptr %size_s12275
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L137, label %L138, !prof !0
L137:
  br label %L124  ; arithmetic overflow
L138:
  call void @sift_s12269(ptr %__frame_base, i32 %t47, i32 %t52)
  br label %L135
L135:
  %Size.at.last = icmp eq i32 %t42, %t38
  br i1 %Size.at.last, label %L136, label %L139  ; -> loop.exit / loop.inc
L139:
  %t55 = sub nsw i32 %t42, 1
  store i32 %t55, ptr %size_s12275
  br label %L134
L136:
  ret void
}


; ============================================================
; PROCEDURE Sift (nested)
  ; [turboada-runtime-legacy.ada:4815:5]
; ============================================================
define internal void @sift_s12269(ptr %__parent_frame, i32 %p0, i32 %p1) {
entry:
  %root_s12270 = alloca i32
  %size_s12271 = alloca i32
  %parent_s12272 = alloca i32
  %child_s12273 = alloca i32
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
  store i32 %p0, ptr %root_s12270
  store i32 %p1, ptr %size_s12271
  ; [turboada-runtime-legacy.ada:4816:7]
  ; VAR Parent : i32
  %t5 = load i32, ptr %root_s12270
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t5, ptr %parent_s12272
  ; [turboada-runtime-legacy.ada:4817:7]
  ; VAR Child : i32
  ; [turboada-runtime-legacy.ada:4819:9]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L142
  ; -- loop header (L142)
L142:
  br label %L143
  ; -- loop body (L143)
L143:
  ; [turboada-runtime-legacy.ada:4820:11]
  ; ASSIGN Child :=
  %t7 = add i32 0, 2
  %t8 = load i32, ptr %parent_s12272
  %t10 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t7, i32 %t8)
  %t11 = extractvalue {i32, i1} %t10, 0
  %t12 = extractvalue {i32, i1} %t10, 1
  br i1 %t12, label %L145, label %L146, !prof !0
L145:
  br label %L147
L147:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; arithmetic overflow
  unreachable
L146:
  store i32 %t11, ptr %child_s12273  ; assignment
  ; [turboada-runtime-legacy.ada:4821:11]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t15 = load i32, ptr %child_s12273
  %t16 = load i32, ptr %size_s12271
  %t17 = icmp sgt i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L144, label %L148
L148:
  ; [turboada-runtime-legacy.ada:4822:11]
  ; IF statement
  ; -- evaluate condition
  %t20 = load i32, ptr %child_s12273
  %t21 = load i32, ptr %size_s12271
  %t22 = icmp slt i32 %t20, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Landthen_check152
Landthen_check152:
  br i1 %t24, label %Landthen_right150, label %Landthen_done151
Landthen_right150:
  ; apply Before (function)
  ; apply At_Position (function)
  %t25 = load i32, ptr %child_s12273
  %t26 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t25)
  ; apply At_Position (function)
  %t27 = load i32, ptr %child_s12273
  %t28 = add i32 0, 1
  %t30 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t27, i32 %t28)
  %t31 = extractvalue {i32, i1} %t30, 0
  %t32 = extractvalue {i32, i1} %t30, 1
  br i1 %t32, label %L153, label %L154, !prof !0
L153:
  br label %L147  ; arithmetic overflow
L154:
  %t33 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t31)
  %t34 = getelementptr i8, ptr %__parent_frame, i64 8
  %t35 = load ptr, ptr %t34
  %t36 = call i8 @precedes_s12253(ptr %t35, i32 %t26, i32 %t33)
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_merge155
Landthen_merge155:
  br label %Landthen_done151
Landthen_done151:
  %t38 = phi i1 [ false, %Landthen_check152 ], [ %t37, %Landthen_merge155 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L156, label %L157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L156:
  ; [turboada-runtime-legacy.ada:4822:95]
  ; ASSIGN Child :=
  %t41 = load i32, ptr %child_s12273
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t41, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L158, label %L159, !prof !0
L158:
  br label %L147  ; arithmetic overflow
L159:
  store i32 %t45, ptr %child_s12273  ; assignment
  br label %L149
L157:
  br label %L149
  ; -- END IF
L149:
  ; [turboada-runtime-legacy.ada:4823:11]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  ; apply Before (function)
  ; apply At_Position (function)
  %t48 = load i32, ptr %parent_s12272
  %t49 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t48)
  ; apply At_Position (function)
  %t50 = load i32, ptr %child_s12273
  %t51 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t50)
  %t52 = getelementptr i8, ptr %__parent_frame, i64 8
  %t53 = load ptr, ptr %t52
  %t54 = call i8 @precedes_s12253(ptr %t53, i32 %t49, i32 %t51)
  %t56 = icmp ne i8 %t54, 0
  %t57 = xor i1 %t56, 1
  %t55 = zext i1 %t57 to i8
  %t58 = icmp ne i8 %t55, 0
  br i1 %t58, label %L144, label %L160
L160:
  ; [turboada-runtime-legacy.ada:4824:11]
  ; CALL Swap
  ; apply Swap (procedure)
  ; apply At_Position (function)
  %t59 = load i32, ptr %parent_s12272
  %t60 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t59)
  ; apply At_Position (function)
  %t61 = load i32, ptr %child_s12273
  %t62 = call i32 @at_position_s12267(ptr %__parent_frame, i32 %t61)
  %t63 = getelementptr i8, ptr %__parent_frame, i64 8
  %t64 = load ptr, ptr %t63
  call void @exchange_s12256(ptr %t64, i32 %t60, i32 %t62)
  ; [turboada-runtime-legacy.ada:4825:11]
  ; ASSIGN Parent :=
  %t65 = load i32, ptr %child_s12273
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t65, ptr %parent_s12272  ; assignment
  ; -- back to loop header
  br label %L142
  ; -- END LOOP (L144)
L144:
  ret void
}


; ============================================================
; FUNCTION At_Position (nested)
  ; [turboada-runtime-legacy.ada:4814:5]
; ============================================================
define internal i32 @at_position_s12267(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %position_s12268 = alloca i32
  %__frame.first_s12263 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %position_s12268
  ; [turboada-runtime-legacy.ada:4814:79]
  ; RETURN from At_Position
  %t7 = load i32, ptr %__frame.first_s12263
  %t8 = load i32, ptr %position_s12268
  %t10 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t8)
  %t11 = extractvalue {i32, i1} %t10, 0
  %t12 = extractvalue {i32, i1} %t10, 1
  br i1 %t12, label %L163, label %L164, !prof !0
L163:
  br label %L165
L165:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; arithmetic overflow
  unreachable
L164:
  %t14 = add i32 0, 1
  %t16 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t11, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L166, label %L167, !prof !0
L166:
  br label %L165  ; arithmetic overflow
L167:
  %t19 = icmp slt i32 %t17, -2147483648
  br i1 %t19, label %L170, label %L168, !prof !0
L168:
  %t20 = icmp sgt i32 %t17, 2147483647
  br i1 %t20, label %L170, label %L169, !prof !0
L170:
  br label %L165  ; 'VAL
L169:
  %t23 = icmp sge i32 %t17, 1
  %t24 = icmp sle i32 %t17, 2147483647
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L172, label %L171, !prof !1
L171:
  br label %L165  ; bound check
L172:
  ret i32 %t17
}


; ============================================================
; PROCEDURE Exchange (nested)
  ; [turboada-runtime-legacy.ada:4839:5]
; ============================================================
define internal void @exchange_s12256(ptr %__parent_frame, i32 %p0, i32 %p1) personality ptr @__ada_personality {
entry:
  %left_s12257 = alloca i32
  %right_s12258 = alloca i32
  %t6 = alloca i32  ; finalization cursor
  %t8 = alloca ptr
  %held_s12259 = alloca [24 x i8], align 8  ; record type
  %t92 = alloca ptr
  %t133 = alloca ptr
  %t145 = alloca ptr
  %t155 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L174, label %L173, !prof !1  ; stack extent probe
L173:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L174
L174:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.container_s12251 = load ptr, ptr %t5
  store i32 %p0, ptr %left_s12257
  store i32 %p1, ptr %right_s12258
  store i32 0, ptr %t6
  %t7 = call ptr @__ada_master_current()
  store ptr %t7, ptr %t8
  br label %L175
L177:
  %t9 = load ptr, ptr %t8
  call void @__ada_master_unwind(ptr %t9)
  br label %L176
L175:
  ; [turboada-runtime-legacy.ada:4840:7]
  ; CONST Held : ptr
  ; apply Container (symbol)
  %t11 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = load i32, ptr %left_s12257, !range !8
  %a.last = sext i32 %t18 to i64
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t20  ; index - first
  %t23 = sub i64 %t21, %t20
  %t24 = add i64 %t23, 1
  %t25 = icmp slt i64 %t24, 1
  %index.room = select i1 %t25, i64 0, i64 %t24  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L179, label %L180, !prof !0
L179:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  %t29 = inttoptr i64 %t28 to ptr
  store ptr %t29, ptr @__current_exception  ; index check failed
  %t30 = load ptr, ptr @__pending_detail
  store ptr %t30, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L180:
  %t31 = sext i32 %t18 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %held_s12259, ptr %a.elt.addr, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %held_s12259)
          to label %L181 unwind label %L178
L181:
  store i32 1, ptr %t6
  ; [turboada-runtime-legacy.ada:4842:9]
  ; ASSIGN indexed/slice :=
  %t36 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data.37 = extractvalue {ptr, ptr} %t36, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = load i32, ptr %left_s12257, !range !8
  %a.last.44 = sext i32 %t43 to i64
  %t45 = sext i32 %a1.first.40 to i64
  %t46 = sext i32 %a1.last.42 to i64
  %index.offset.47 = sub i64 %a.last.44, %t45  ; index - first
  %t48 = sub i64 %t46, %t45
  %t49 = add i64 %t48, 1
  %t50 = icmp slt i64 %t49, 1
  %index.room.51 = select i1 %t50, i64 0, i64 %t49  ; the elements
  %index.outside.52 = icmp uge i64 %index.offset.47, %index.room.51
  br i1 %index.outside.52, label %L182, label %L183, !prof !0
L182:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; index check failed
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L183:
  %t56 = sext i32 %t43 to i64
  %t57 = sext i32 %a1.first.40 to i64
  %elt.offset.58 = sub nsw i64 %t56, %t57  ; index - A'FIRST
  %a.elt.addr.59 = getelementptr inbounds [24 x i8], ptr %a.data.37, i64 %elt.offset.58  ; &A (I) (composite component)
  ; apply Container (symbol)
  %t60 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data.61 = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = load i32, ptr %right_s12258, !range !8
  %a.last.68 = sext i32 %t67 to i64
  %t69 = sext i32 %a1.first.64 to i64
  %t70 = sext i32 %a1.last.66 to i64
  %index.offset.71 = sub i64 %a.last.68, %t69  ; index - first
  %t72 = sub i64 %t70, %t69
  %t73 = add i64 %t72, 1
  %t74 = icmp slt i64 %t73, 1
  %index.room.75 = select i1 %t74, i64 0, i64 %t73  ; the elements
  %index.outside.76 = icmp uge i64 %index.offset.71, %index.room.75
  br i1 %index.outside.76, label %L184, label %L185, !prof !0
L184:
  %t77 = ptrtoint ptr @__exc.constraint_error to i64
  %t78 = inttoptr i64 %t77 to ptr
  store ptr %t78, ptr @__current_exception  ; index check failed
  %t79 = load ptr, ptr @__pending_detail
  store ptr %t79, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L185:
  %t80 = sext i32 %t67 to i64
  %t81 = sext i32 %a1.first.64 to i64
  %elt.offset.82 = sub nsw i64 %t80, %t81  ; index - A'FIRST
  %a.elt.addr.83 = getelementptr inbounds [24 x i8], ptr %a.data.61, i64 %elt.offset.82  ; &A (I) (composite component)
  %stack.now.85 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.86 = ptrtoint ptr %stack.now.85 to i64
  %frame.reaches = sub i64 %stack.now.addr.86, 24  ; where this frame reaches
  %stack.floor.88 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.89 = icmp ugt i64 %frame.reaches, %stack.floor.88
  br i1 %stack.fits.89, label %L187, label %L186, !prof !1  ; stack extent probe
L186:
  invoke void @__ada_stack_check(i64 24)  ; storage exhaustion check
          to label %L188 unwind label %L178
L188:
  br label %L187
L187:
  %t90 = alloca i8, i64 24, align 16  ; anonymous object of an assignment
  call void asm sideeffect "", "r"(ptr %t90)
  call void @llvm.memcpy.p0.p0.i64(ptr %t90, ptr %a.elt.addr.83, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t90)
          to label %L189 unwind label %L178
L189:
  %t91 = call ptr @__ada_master_current()
  store ptr %t91, ptr %t92
  br label %L190
L192:
  %t93 = load ptr, ptr %t92
  call void @__ada_master_unwind(ptr %t93)
  br label %L191
L190:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %a.elt.addr.59)
          to label %L194 unwind label %L193
L194:
  call void @llvm.memcpy.p0.p0.i64(ptr %a.elt.addr.59, ptr %t90, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %a.elt.addr.59)
          to label %L195 unwind label %L193
L195:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t90)
          to label %L196 unwind label %L193
L196:
  br label %L197
L193:
  %t94 = landingpad { ptr, i32 }
          cleanup
  br label %L192
L191:
  store i8 1, ptr @__finalize_failed
  br label %L197
L197:
  %t95 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L198, label %L199, !prof !0
L198:
  %t97 = ptrtoint ptr @__exc.program_error to i64
  %t98 = inttoptr i64 %t97 to ptr
  store ptr %t98, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t99 = load ptr, ptr @__pending_detail
  store ptr %t99, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L199:
  ; [turboada-runtime-legacy.ada:4843:9]
  ; ASSIGN indexed/slice :=
  %t100 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data.101 = extractvalue {ptr, ptr} %t100, 0
  %a.bounds.102 = extractvalue {ptr, ptr} %t100, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = load i32, ptr %right_s12258, !range !8
  %a.last.108 = sext i32 %t107 to i64
  %t109 = sext i32 %a1.first.104 to i64
  %t110 = sext i32 %a1.last.106 to i64
  %index.offset.111 = sub i64 %a.last.108, %t109  ; index - first
  %t112 = sub i64 %t110, %t109
  %t113 = add i64 %t112, 1
  %t114 = icmp slt i64 %t113, 1
  %index.room.115 = select i1 %t114, i64 0, i64 %t113  ; the elements
  %index.outside.116 = icmp uge i64 %index.offset.111, %index.room.115
  br i1 %index.outside.116, label %L200, label %L201, !prof !0
L200:
  %t117 = ptrtoint ptr @__exc.constraint_error to i64
  %t118 = inttoptr i64 %t117 to ptr
  store ptr %t118, ptr @__current_exception  ; index check failed
  %t119 = load ptr, ptr @__pending_detail
  store ptr %t119, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L201:
  %t120 = sext i32 %t107 to i64
  %t121 = sext i32 %a1.first.104 to i64
  %elt.offset.122 = sub nsw i64 %t120, %t121  ; index - A'FIRST
  %a.elt.addr.123 = getelementptr inbounds [24 x i8], ptr %a.data.101, i64 %elt.offset.122  ; &A (I) (composite component)
  %stack.now.126 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.127 = ptrtoint ptr %stack.now.126 to i64
  %frame.reaches.128 = sub i64 %stack.now.addr.127, 24  ; where this frame reaches
  %stack.floor.129 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.130 = icmp ugt i64 %frame.reaches.128, %stack.floor.129
  br i1 %stack.fits.130, label %L203, label %L202, !prof !1  ; stack extent probe
L202:
  invoke void @__ada_stack_check(i64 24)  ; storage exhaustion check
          to label %L204 unwind label %L178
L204:
  br label %L203
L203:
  %t131 = alloca i8, i64 24, align 16  ; anonymous object of an assignment
  call void asm sideeffect "", "r"(ptr %t131)
  call void @llvm.memcpy.p0.p0.i64(ptr %t131, ptr %held_s12259, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t131)
          to label %L205 unwind label %L178
L205:
  %t132 = call ptr @__ada_master_current()
  store ptr %t132, ptr %t133
  br label %L206
L208:
  %t134 = load ptr, ptr %t133
  call void @__ada_master_unwind(ptr %t134)
  br label %L207
L206:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %a.elt.addr.123)
          to label %L210 unwind label %L209
L210:
  call void @llvm.memcpy.p0.p0.i64(ptr %a.elt.addr.123, ptr %t131, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %a.elt.addr.123)
          to label %L211 unwind label %L209
L211:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t131)
          to label %L212 unwind label %L209
L212:
  br label %L213
L209:
  %t135 = landingpad { ptr, i32 }
          cleanup
  br label %L208
L207:
  store i8 1, ptr @__finalize_failed
  br label %L213
L213:
  %t136 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t137 = icmp ne i8 %t136, 0
  br i1 %t137, label %L214, label %L215, !prof !0
L214:
  %t138 = ptrtoint ptr @__exc.program_error to i64
  %t139 = inttoptr i64 %t138 to ptr
  store ptr %t139, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L177
L215:
  br label %L216
L178:
  %t141 = landingpad { ptr, i32 }
          cleanup
  br label %L177
L176:
  %t142 = call i64 @__ada_current_exception()
  %t143 = load ptr, ptr @__reported_detail
  %t144 = call ptr @__ada_master_current()
  store ptr %t144, ptr %t145
  br label %L217
L219:
  %t146 = load ptr, ptr %t145
  call void @__ada_master_unwind(ptr %t146)
  br label %L218
L217:
  br label %L221
L221:
  %t147 = load i32, ptr %t6
  switch i32 %t147, label %L222 [ i32 1, label %L223 ]
L223:
  store i32 0, ptr %t6
  invoke void @sparrow__strings__str_unbound.finalize(ptr %held_s12259)
          to label %L224 unwind label %L220
L224:
  br label %L221
L220:
  %t150 = landingpad { ptr, i32 }
          cleanup
  br label %L219
L218:
  store i8 1, ptr @__finalize_failed
  br label %L221
L222:
  %t151 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t152 = icmp ne i8 %t151, 0
  br i1 %t152, label %L225, label %L226, !prof !0
L225:
  br label %L227
L227:
  %t153 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t153)  ; a Finalize propagated an exception
  unreachable
L226:
  store ptr %t143, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t142)  ; propagates after finalization
  unreachable
L216:
  %t154 = call ptr @__ada_master_current()
  store ptr %t154, ptr %t155
  br label %L228
L230:
  %t156 = load ptr, ptr %t155
  call void @__ada_master_unwind(ptr %t156)
  br label %L229
L228:
  br label %L232
L232:
  %t157 = load i32, ptr %t6
  switch i32 %t157, label %L233 [ i32 1, label %L234 ]
L234:
  store i32 0, ptr %t6
  invoke void @sparrow__strings__str_unbound.finalize(ptr %held_s12259)
          to label %L235 unwind label %L231
L235:
  br label %L232
L231:
  %t160 = landingpad { ptr, i32 }
          cleanup
  br label %L230
L229:
  store i8 1, ptr @__finalize_failed
  br label %L232
L233:
  %t161 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t162 = icmp ne i8 %t161, 0
  br i1 %t162, label %L236, label %L237, !prof !0
L236:
  br label %L227  ; a Finalize propagated an exception
L237:
  ret void
}


; ============================================================
; FUNCTION Precedes (nested)
  ; [turboada-runtime-legacy.ada:4838:5]
; ============================================================
define internal i8 @precedes_s12253(ptr %__parent_frame, i32 %p0, i32 %p1) inlinehint {
entry:
  %left_s12254 = alloca i32
  %right_s12255 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L239, label %L238, !prof !1  ; stack extent probe
L238:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L239
L239:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.container_s12251 = load ptr, ptr %t5
  store i32 %p0, ptr %left_s12254
  store i32 %p1, ptr %right_s12255
  ; [turboada-runtime-legacy.ada:4838:86]
  ; RETURN from Precedes
  ; apply Container (symbol)
  %t6 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i32, ptr %left_s12254, !range !8
  %a.last = sext i32 %t13 to i64
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t15  ; index - first
  %t18 = sub i64 %t16, %t15
  %t19 = add i64 %t18, 1
  %t20 = icmp slt i64 %t19, 1
  %index.room = select i1 %t20, i64 0, i64 %t19  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L240, label %L241, !prof !0
L240:
  br label %L242
L242:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L241:
  %t24 = sext i32 %t13 to i64
  %t25 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t24, %t25  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %elt.offset  ; &A (I) (composite component)
  ; apply Container (symbol)
  %t28 = load {ptr, ptr}, ptr %__frame.container_s12251
  %a.data.29 = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = load i32, ptr %right_s12255, !range !8
  %a.last.36 = sext i32 %t35 to i64
  %t37 = sext i32 %a1.first.32 to i64
  %t38 = sext i32 %a1.last.34 to i64
  %index.offset.39 = sub i64 %a.last.36, %t37  ; index - first
  %t40 = sub i64 %t38, %t37
  %t41 = add i64 %t40, 1
  %t42 = icmp slt i64 %t41, 1
  %index.room.43 = select i1 %t42, i64 0, i64 %t41  ; the elements
  %index.outside.44 = icmp uge i64 %index.offset.39, %index.room.43
  br i1 %index.outside.44, label %L243, label %L244, !prof !0
L243:
  br label %L242  ; index check failed
L244:
  %t45 = sext i32 %t35 to i64
  %t46 = sext i32 %a1.first.32 to i64
  %elt.offset.47 = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr.48 = getelementptr inbounds [24 x i8], ptr %a.data.29, i64 %elt.offset.47  ; &A (I) (composite component)
  %t49 = call i8 @sparrow__strings___3c_s2478752434(ptr %a.elt.addr, ptr %a.elt.addr.48)
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t49
}


; ============================================================
; FUNCTION Split
  ; [sparrow-s3-signatures.adb:43:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__split_s2816586381({ptr, ptr} %p0, i8 %p1) personality ptr @__ada_personality {
entry:
  %text_s12279 = alloca {ptr, ptr}
  %separator_s12280 = alloca i8
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %total_s12281 = alloca i32
  %t10 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %parts_s12282 = alloca {ptr, ptr}
  %t68 = alloca i64  ; element index
  %a.bounds.slot.92 = alloca [2 x i32]  ; bounds for 1 dims
  %t110 = alloca i64  ; elements this build has already initialized
  %t111 = alloca i32  ; finalization cursor
  %t112 = alloca ptr  ; elements this build has already initialized
  store ptr null, ptr %t112
  %t114 = alloca ptr
  %t118 = alloca i64  ; element index
  %t131 = alloca ptr
  %t139 = alloca i64  ; element index
  %first_s12283 = alloca i32
  %index_s12284 = alloca i32
  %t162 = alloca i32  ; finalization cursor
  %t164 = alloca ptr
  %position_s12285 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %t177 = alloca i32  ; finalization cursor
  %t179 = alloca ptr
  %t198 = alloca i32  ; finalization cursor
  %t200 = alloca ptr
  %a.bounds.slot.252 = alloca [2 x i32]  ; bounds for 1 dims
  %t258 = alloca ptr  ; anonymous object
  store ptr null, ptr %t258
  %t261 = alloca ptr
  %t273 = alloca ptr
  %t287 = alloca ptr
  %t337 = alloca i32  ; finalization cursor
  %t339 = alloca ptr
  %a.bounds.slot.392 = alloca [2 x i32]  ; bounds for 1 dims
  %t398 = alloca ptr  ; anonymous object
  store ptr null, ptr %t398
  %t401 = alloca ptr
  %t413 = alloca ptr
  %t427 = alloca ptr
  %t459 = alloca ptr
  %t471 = alloca ptr
  %t490 = alloca i64  ; element index
  %t504 = alloca ptr
  %t523 = alloca i64  ; element index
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
  store {ptr, ptr} %p0, ptr %text_s12279
  store i8 %p1, ptr %separator_s12280
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L247
L249:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L248
L247:
  ; [sparrow-s3-signatures.adb:44:7]
  ; CONST Total : i32
  ; apply Count (function)
  %t9 = load {ptr, ptr}, ptr %text_s12279
  %t11 = load i8, ptr %separator_s12280
  %t14 = zext i8 %t11 to i32
  %t15 = icmp sge i32 %t14, 0
  %t16 = icmp sle i32 %t14, 255
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L252, label %L251, !prof !1
L251:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  %t19 = inttoptr i64 %t18 to ptr
  store ptr %t19, ptr @__current_exception  ; bound check
  %t20 = load ptr, ptr @__pending_detail
  store ptr %t20, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L252:
  %t21 = getelementptr i8, ptr %t10, i32 0
  store i8 %t11, ptr %t21
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t10, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t29 = invoke i32 @sparrow__strings__count_s3374516824({ptr, ptr} %t9, {ptr, ptr} %fat)
          to label %L253 unwind label %L250
L253:
  %t30 = add i32 0, 1
  %t32 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t29, i32 %t30)
  %t33 = extractvalue {i32, i1} %t32, 0
  %t34 = extractvalue {i32, i1} %t32, 1
  br i1 %t34, label %L254, label %L255, !prof !0
L254:
  %t35 = ptrtoint ptr @__exc.constraint_error to i64
  %t36 = inttoptr i64 %t35 to ptr
  store ptr %t36, ptr @__current_exception  ; arithmetic overflow
  %t37 = load ptr, ptr @__pending_detail
  store ptr %t37, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L255:
  store i32 %t33, ptr %total_s12281
  ; [sparrow-s3-signatures.adb:45:7]
  ; VAR Parts : {ptr, ptr}
  %t38 = load i32, ptr %total_s12281, !range !9
  %t42 = icmp slt i32 1, 1
  %t43 = icmp sgt i32 %t38, 2147483647
  %t44 = or i1 %t42, %t43
  %t45 = icmp sle i32 1, %t38
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L256, label %L257, !prof !0
L256:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  %t48 = inttoptr i64 %t47 to ptr
  store ptr %t48, ptr @__current_exception  ; index range not compatible with index subtype
  %t49 = load ptr, ptr @__pending_detail
  store ptr %t49, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L257:
  %t51 = sext i32 1 to i64
  %t52 = sext i32 %t38 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = mul i64 %t56, 24
  %t58 = icmp ugt i64 %t57, 2147483647
  br i1 %t58, label %L258, label %L259, !prof !0
L258:
  %t59 = ptrtoint ptr @__exc.storage_error to i64
  %t60 = inttoptr i64 %t59 to ptr
  store ptr %t60, ptr @__current_exception  ; array object size exceeds INTEGER range
  %t61 = load ptr, ptr @__pending_detail
  store ptr %t61, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L259:
  %stack.now.62 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.63 = ptrtoint ptr %stack.now.62 to i64
  %frame.reaches = sub i64 %stack.now.addr.63, %t57  ; where this frame reaches
  %stack.floor.65 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.66 = icmp ugt i64 %frame.reaches, %stack.floor.65
  br i1 %stack.fits.66, label %L261, label %L260, !prof !1  ; stack extent probe
L260:
  invoke void @__ada_stack_check(i64 %t57)  ; storage exhaustion check
          to label %L262 unwind label %L250
L262:
  br label %L261
L261:
  %t67 = alloca i8, i64 %t57, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t67)
  call void @llvm.memset.p0.i64(ptr %t67, i8 0, i64 %t57, i1 false)  ; access NULL
  %t70 = icmp uge i64 0, %t56
  br i1 %t70, label %L266, label %L263, !prof !5  ; -> loop.exit / loop.init
L263:
  store i64 0, ptr %t68
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L264
L264:
  %t72 = load i64, ptr %t68
  %t73 = mul i64 %t72, 24
  %t74 = getelementptr i8, ptr %t67, i64 %t73
  %t75 = inttoptr i64 0 to ptr
  %t76 = getelementptr i8, ptr %t74, i64 4  ; Data default
  %t78 = icmp eq ptr %t75, null
  br i1 %t78, label %L268, label %L267
L267:
  %t79 = load {ptr, ptr}, ptr %t75
  br label %L269
L268:
  br label %L269
L269:
  %t77 = phi {ptr, ptr} [ %t79, %L267 ], [ zeroinitializer, %L268 ]
  store {ptr, ptr} %t77, ptr %t76
  %t80 = add i32 0, 0
  %t83 = icmp sge i32 %t80, 0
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
  br label %L249
L271:
  %t89 = getelementptr i8, ptr %t74, i64 20  ; Last default
  store i32 %t80, ptr %t89
  br label %L265
L265:
  %t90 = add nuw i64 %t72, 1
  store i64 %t90, ptr %t68
  %t91 = icmp ult i64 %t90, %t56
  br i1 %t91, label %L264, label %L266
L266:
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.slot.92, i32 0
  store i32 1, ptr %a1.first.addr.93
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.slot.92, i32 1
  store i32 %t38, ptr %a1.last.addr.94
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %t67, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr %a.bounds.slot.92, 1
  store {ptr, ptr} %fat.96, ptr %parts_s12282
  %t97 = load {ptr, ptr}, ptr %parts_s12282
  %a.data = extractvalue {ptr, ptr} %t97, 0
  %a.bounds = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first to i64
  %t105 = sext i32 %a1.last to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  store i64 0, ptr %t110
  store i32 1, ptr %t111
  store ptr %a.data, ptr %t112
  %t113 = call ptr @__ada_master_current()
  store ptr %t113, ptr %t114
  br label %L272
L274:
  %t115 = load ptr, ptr %t114
  call void @__ada_master_unwind(ptr %t115)
  br label %L273
L272:
  %t119 = icmp uge i64 0, %t109
  br i1 %t119, label %L279, label %L276, !prof !5  ; -> loop.exit / loop.init
L276:
  store i64 0, ptr %t118
  %iteration.mark.120 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L277
L277:
  %t121 = load i64, ptr %t118
  %t122 = mul i64 %t121, 24
  %t123 = getelementptr i8, ptr %a.data, i64 %t122
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t123)
          to label %L280 unwind label %L275
L280:
  %t124 = add i64 %t121, 1
  store i64 %t124, ptr %t110
  br label %L278
L278:
  %t125 = add nuw i64 %t121, 1
  store i64 %t125, ptr %t118
  %t126 = icmp ult i64 %t125, %t109
  br i1 %t126, label %L277, label %L279
L279:
  br label %L281
L275:
  %t127 = landingpad { ptr, i32 }
          cleanup
  br label %L274
L273:
  %t128 = call i64 @__ada_current_exception()
  %t129 = load ptr, ptr @__reported_detail
  %t130 = call ptr @__ada_master_current()
  store ptr %t130, ptr %t131
  br label %L282
L284:
  %t132 = load ptr, ptr %t131
  call void @__ada_master_unwind(ptr %t132)
  br label %L283
L282:
  br label %L286
L286:
  %t133 = load i32, ptr %t111
  switch i32 %t133, label %L287 [ i32 1, label %L288 ]
L288:
  store i32 0, ptr %t111
  %t134 = load ptr, ptr %t112
  %t135 = icmp ne ptr %t134, null
  br i1 %t135, label %L289, label %L286
L289:
  store ptr null, ptr %t112
  %t136 = load i64, ptr %t110
  %t140 = sub i64 %t136, 1
  %t141 = icmp eq i64 %t136, 0
  br i1 %t141, label %L293, label %L290, !prof !5  ; -> loop.exit / loop.init
L290:
  store i64 %t140, ptr %t139
  %iteration.mark.142 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L291
L291:
  %t143 = load i64, ptr %t139
  %t144 = mul i64 %t143, 24
  %t145 = getelementptr i8, ptr %t134, i64 %t144
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t145)
          to label %L294 unwind label %L285
L294:
  br label %L292
L292:
  %t146 = icmp eq i64 %t143, 0
  br i1 %t146, label %L293, label %L295  ; -> loop.exit / loop.inc
L295:
  %t147 = sub nuw i64 %t143, 1
  store i64 %t147, ptr %t139
  br label %L291
L293:
  br label %L286
L285:
  %t148 = landingpad { ptr, i32 }
          cleanup
  br label %L284
L283:
  store i8 1, ptr @__finalize_failed
  br label %L286
L287:
  %t149 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L296, label %L297, !prof !0
L296:
  %t151 = ptrtoint ptr @__exc.program_error to i64
  %t152 = inttoptr i64 %t151 to ptr
  store ptr %t152, ptr @__current_exception  ; a Finalize propagated an exception
  %t153 = load ptr, ptr @__pending_detail
  store ptr %t153, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L297:
  store ptr %t129, ptr @__pending_detail  ; its message goes on too
  %t154 = inttoptr i64 %t128 to ptr
  store ptr %t154, ptr @__current_exception  ; propagates after finalization
  %t155 = load ptr, ptr @__pending_detail
  store ptr %t155, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L281:
  store i32 1, ptr %t5
  ; [sparrow-s3-signatures.adb:46:7]
  ; VAR First : i32
  %t157 = load {ptr, ptr}, ptr %text_s12279
  %a.bounds.158 = extractvalue {ptr, ptr} %t157, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  store i32 %a1.first.160, ptr %first_s12283
  ; [sparrow-s3-signatures.adb:47:7]
  ; VAR Index : i32
  %t161 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t161, ptr %index_s12284
  store i32 0, ptr %t162
  %t163 = call ptr @__ada_master_current()
  store ptr %t163, ptr %t164
  br label %L298
L300:
  %t165 = load ptr, ptr %t164
  call void @__ada_master_unwind(ptr %t165)
  br label %L299
L298:
  ; [sparrow-s3-signatures.adb:49:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t166 = load {ptr, ptr}, ptr %text_s12279
  %a.bounds.167 = extractvalue {ptr, ptr} %t166, 1
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.167, i32 0
  %a1.first.169 = load i32, ptr %a1.first.addr.168
  %a1.last.addr.170 = getelementptr inbounds i32, ptr %a.bounds.167, i32 1
  %a1.last.171 = load i32, ptr %a1.last.addr.170
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.169, %a1.last.171
  br i1 %Position.range.null, label %L305, label %L302, !prof !5  ; -> loop.exit / loop.init
L302:
  store i32 %a1.first.169, ptr %position_s12285
  %iteration.mark.173 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L303
L303:
  %t174 = load i32, ptr %position_s12285
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t177
  %t178 = call ptr @__ada_master_current()
  store ptr %t178, ptr %t179
  br label %L306
L308:
  %t180 = load ptr, ptr %t179
  call void @__ada_master_unwind(ptr %t180)
  br label %L307
L306:
  ; [sparrow-s3-signatures.adb:50:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t181 = load {ptr, ptr}, ptr %text_s12279
  %a.data.182 = extractvalue {ptr, ptr} %t181, 0
  %a.bounds.183 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = load i32, ptr %position_s12285, !range !8
  %t189 = sext i32 %t188 to i64
  %t190 = sext i32 %a1.first.185 to i64
  %elt.offset = sub nsw i64 %t189, %t190  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.182, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t194 = load i8, ptr %separator_s12280
  %t195 = icmp eq i8 %a.elt, %t194
  %t196 = zext i1 %t195 to i8
  %t197 = icmp ne i8 %t196, 0
  br i1 %t197, label %L311, label %L312  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L311:
  store i32 0, ptr %t198
  %t199 = call ptr @__ada_master_current()
  store ptr %t199, ptr %t200
  br label %L313
L315:
  %t201 = load ptr, ptr %t200
  call void @__ada_master_unwind(ptr %t201)
  br label %L314
L313:
  ; [sparrow-s3-signatures.adb:51:13]
  ; ASSIGN indexed/slice :=
  %t202 = load {ptr, ptr}, ptr %parts_s12282
  %a.data.203 = extractvalue {ptr, ptr} %t202, 0
  %a.bounds.204 = extractvalue {ptr, ptr} %t202, 1
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.204, i32 0
  %a1.first.206 = load i32, ptr %a1.first.addr.205
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.204, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %t209 = load i32, ptr %index_s12284, !range !8
  %a.last = sext i32 %t209 to i64
  %t211 = sext i32 %a1.first.206 to i64
  %t212 = sext i32 %a1.last.208 to i64
  %index.offset = sub i64 %a.last, %t211  ; index - first
  %t214 = sub i64 %t212, %t211
  %t215 = add i64 %t214, 1
  %t216 = icmp slt i64 %t215, 1
  %index.room = select i1 %t216, i64 0, i64 %t215  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L317, label %L318, !prof !0
L317:
  %t219 = ptrtoint ptr @__exc.constraint_error to i64
  %t220 = inttoptr i64 %t219 to ptr
  store ptr %t220, ptr @__current_exception  ; index check failed
  %t221 = load ptr, ptr @__pending_detail
  store ptr %t221, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L318:
  %t222 = sext i32 %t209 to i64
  %t223 = sext i32 %a1.first.206 to i64
  %elt.offset.224 = sub nsw i64 %t222, %t223  ; index - A'FIRST
  %a.elt.addr.225 = getelementptr inbounds [24 x i8], ptr %a.data.203, i64 %elt.offset.224  ; &A (I) (composite component)
  ; apply To_Str_Unbound (function)
  ; apply Text (symbol)
  %t226 = load {ptr, ptr}, ptr %text_s12279
  %a.data.227 = extractvalue {ptr, ptr} %t226, 0
  %a.bounds.228 = extractvalue {ptr, ptr} %t226, 1
  %a1.first.addr.229 = getelementptr inbounds i32, ptr %a.bounds.228, i32 0
  %a1.first.230 = load i32, ptr %a1.first.addr.229
  %a1.last.addr.231 = getelementptr inbounds i32, ptr %a.bounds.228, i32 1
  %a1.last.232 = load i32, ptr %a1.last.addr.231
  %t233 = load i32, ptr %first_s12283, !range !8
  %t234 = load i32, ptr %position_s12285, !range !8
  %t235 = add i32 0, 1
  %t237 = sub nsw i32 %t234, %t235  ; wrapping here is erroneous or impossible
  %t238 = icmp slt i32 %t233, %a1.first.230
  %t239 = icmp sgt i32 %t233, %a1.last.232
  %t240 = or i1 %t238, %t239
  %t241 = icmp slt i32 %t237, %a1.first.230
  %t242 = or i1 %t240, %t241
  %t243 = icmp sgt i32 %t237, %a1.last.232
  %t244 = or i1 %t242, %t243
  %t245 = icmp sle i32 %t233, %t237
  %t246 = and i1 %t244, %t245
  br i1 %t246, label %L319, label %L320, !prof !0
L319:
  %t247 = ptrtoint ptr @__exc.constraint_error to i64
  %t248 = inttoptr i64 %t247 to ptr
  store ptr %t248, ptr @__current_exception  ; slice bound outside array
  %t249 = load ptr, ptr @__pending_detail
  store ptr %t249, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L320:
  %t250 = sub i32 %t233, %a1.first.230
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.227, i32 %t250  ; &A (slice'FIRST)
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %a.bounds.slot.252, i32 0
  store i32 %t233, ptr %a1.first.addr.253
  %a1.last.addr.254 = getelementptr inbounds i32, ptr %a.bounds.slot.252, i32 1
  store i32 %t237, ptr %a1.last.addr.254
  %fat.data.255 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.256 = insertvalue {ptr, ptr} %fat.data.255, ptr %a.bounds.slot.252, 1
  %t257 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.256)
          to label %L321 unwind label %L316
L321:
  store ptr %t257, ptr %t258
  store i32 1, ptr %t198
  %t260 = call ptr @__ada_master_current()
  store ptr %t260, ptr %t261
  br label %L322
L324:
  %t262 = load ptr, ptr %t261
  call void @__ada_master_unwind(ptr %t262)
  br label %L323
L322:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %a.elt.addr.225)
          to label %L326 unwind label %L325
L326:
  call void @llvm.memcpy.p0.p0.i64(ptr %a.elt.addr.225, ptr %t257, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %a.elt.addr.225)
          to label %L327 unwind label %L325
L327:
  br label %L328
L325:
  %t263 = landingpad { ptr, i32 }
          cleanup
  br label %L324
L323:
  store i8 1, ptr @__finalize_failed
  br label %L328
L328:
  %t264 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t265 = icmp ne i8 %t264, 0
  br i1 %t265, label %L329, label %L330, !prof !0
L329:
  %t266 = ptrtoint ptr @__exc.program_error to i64
  %t267 = inttoptr i64 %t266 to ptr
  store ptr %t267, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t268 = load ptr, ptr @__pending_detail
  store ptr %t268, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L315
L330:
  br label %L331
L316:
  %t269 = landingpad { ptr, i32 }
          cleanup
  br label %L315
L314:
  %t270 = call i64 @__ada_current_exception()
  %t271 = load ptr, ptr @__reported_detail
  %t272 = call ptr @__ada_master_current()
  store ptr %t272, ptr %t273
  br label %L332
L334:
  %t274 = load ptr, ptr %t273
  call void @__ada_master_unwind(ptr %t274)
  br label %L333
L332:
  br label %L336
L336:
  %t275 = load i32, ptr %t198
  switch i32 %t275, label %L337 [ i32 1, label %L338 ]
L338:
  store i32 0, ptr %t198
  %t276 = load ptr, ptr %t258
  %t277 = icmp ne ptr %t276, null
  br i1 %t277, label %L339, label %L336
L339:
  store ptr null, ptr %t258
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t276)
          to label %L340 unwind label %L335
L340:
  br label %L336
L335:
  %t278 = landingpad { ptr, i32 }
          cleanup
  br label %L334
L333:
  store i8 1, ptr @__finalize_failed
  br label %L336
L337:
  %t279 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t280 = icmp ne i8 %t279, 0
  br i1 %t280, label %L341, label %L342, !prof !0
L341:
  %t281 = ptrtoint ptr @__exc.program_error to i64
  %t282 = inttoptr i64 %t281 to ptr
  store ptr %t282, ptr @__current_exception  ; a Finalize propagated an exception
  %t283 = load ptr, ptr @__pending_detail
  store ptr %t283, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L342:
  store ptr %t271, ptr @__pending_detail  ; its message goes on too
  %t284 = inttoptr i64 %t270 to ptr
  store ptr %t284, ptr @__current_exception  ; propagates after finalization
  %t285 = load ptr, ptr @__pending_detail
  store ptr %t285, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L331:
  %t286 = call ptr @__ada_master_current()
  store ptr %t286, ptr %t287
  br label %L343
L345:
  %t288 = load ptr, ptr %t287
  call void @__ada_master_unwind(ptr %t288)
  br label %L344
L343:
  br label %L347
L347:
  %t289 = load i32, ptr %t198
  switch i32 %t289, label %L348 [ i32 1, label %L349 ]
L349:
  store i32 0, ptr %t198
  %t290 = load ptr, ptr %t258
  %t291 = icmp ne ptr %t290, null
  br i1 %t291, label %L350, label %L347
L350:
  store ptr null, ptr %t258
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t290)
          to label %L351 unwind label %L346
L351:
  br label %L347
L346:
  %t292 = landingpad { ptr, i32 }
          cleanup
  br label %L345
L344:
  store i8 1, ptr @__finalize_failed
  br label %L347
L348:
  %t293 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t294 = icmp ne i8 %t293, 0
  br i1 %t294, label %L352, label %L353, !prof !0
L352:
  %t295 = ptrtoint ptr @__exc.program_error to i64
  %t296 = inttoptr i64 %t295 to ptr
  store ptr %t296, ptr @__current_exception  ; a Finalize propagated an exception
  %t297 = load ptr, ptr @__pending_detail
  store ptr %t297, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L353:
  ; [sparrow-s3-signatures.adb:52:13]
  ; ASSIGN Index :=
  %t298 = load i32, ptr %index_s12284, !range !8
  %t299 = add i32 0, 1
  %t301 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t298, i32 %t299)
  %t302 = extractvalue {i32, i1} %t301, 0
  %t303 = extractvalue {i32, i1} %t301, 1
  br i1 %t303, label %L354, label %L355, !prof !0
L354:
  %t304 = ptrtoint ptr @__exc.constraint_error to i64
  %t305 = inttoptr i64 %t304 to ptr
  store ptr %t305, ptr @__current_exception  ; arithmetic overflow
  %t306 = load ptr, ptr @__pending_detail
  store ptr %t306, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L355:
  %t310 = icmp sge i32 %t302, 1
  %t311 = icmp sle i32 %t302, 2147483647
  %t312 = and i1 %t310, %t311
  br i1 %t312, label %L357, label %L356, !prof !1
L356:
  %t313 = ptrtoint ptr @__exc.constraint_error to i64
  %t314 = inttoptr i64 %t313 to ptr
  store ptr %t314, ptr @__current_exception  ; bound check
  %t315 = load ptr, ptr @__pending_detail
  store ptr %t315, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L357:
  store i32 %t302, ptr %index_s12284  ; assignment
  ; [sparrow-s3-signatures.adb:53:13]
  ; ASSIGN First :=
  %t316 = load i32, ptr %position_s12285, !range !8
  %t317 = add i32 0, 1
  %t319 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t316, i32 %t317)
  %t320 = extractvalue {i32, i1} %t319, 0
  %t321 = extractvalue {i32, i1} %t319, 1
  br i1 %t321, label %L358, label %L359, !prof !0
L358:
  %t322 = ptrtoint ptr @__exc.constraint_error to i64
  %t323 = inttoptr i64 %t322 to ptr
  store ptr %t323, ptr @__current_exception  ; arithmetic overflow
  %t324 = load ptr, ptr @__pending_detail
  store ptr %t324, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L359:
  %t328 = icmp sge i32 %t320, 1
  %t329 = icmp sle i32 %t320, 2147483647
  %t330 = and i1 %t328, %t329
  br i1 %t330, label %L361, label %L360, !prof !1
L360:
  %t331 = ptrtoint ptr @__exc.constraint_error to i64
  %t332 = inttoptr i64 %t331 to ptr
  store ptr %t332, ptr @__current_exception  ; bound check
  %t333 = load ptr, ptr @__pending_detail
  store ptr %t333, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L308
L361:
  store i32 %t320, ptr %first_s12283  ; assignment
  br label %L310
L312:
  br label %L310
  ; -- END IF
L310:
  br label %L362
L307:
  br label %L300  ; reraise into the enclosing frame
L362:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L304
L304:
  %Position.at.last = icmp eq i32 %t174, %a1.last.171
  br i1 %Position.at.last, label %L305, label %L363  ; -> loop.exit / loop.inc
L363:
  %t336 = add nsw i32 %t174, 1
  store i32 %t336, ptr %position_s12285
  br label %L303
L305:
  br label %L364
L299:
  br label %L249  ; reraise into the enclosing frame
L364:
  store i32 0, ptr %t337
  %t338 = call ptr @__ada_master_current()
  store ptr %t338, ptr %t339
  br label %L365
L367:
  %t340 = load ptr, ptr %t339
  call void @__ada_master_unwind(ptr %t340)
  br label %L366
L365:
  ; [sparrow-s3-signatures.adb:56:7]
  ; ASSIGN indexed/slice :=
  %t341 = load {ptr, ptr}, ptr %parts_s12282
  %a.data.342 = extractvalue {ptr, ptr} %t341, 0
  %a.bounds.343 = extractvalue {ptr, ptr} %t341, 1
  %a1.first.addr.344 = getelementptr inbounds i32, ptr %a.bounds.343, i32 0
  %a1.first.345 = load i32, ptr %a1.first.addr.344
  %a1.last.addr.346 = getelementptr inbounds i32, ptr %a.bounds.343, i32 1
  %a1.last.347 = load i32, ptr %a1.last.addr.346
  %t348 = load i32, ptr %index_s12284, !range !8
  %a.last.349 = sext i32 %t348 to i64
  %t350 = sext i32 %a1.first.345 to i64
  %t351 = sext i32 %a1.last.347 to i64
  %index.offset.352 = sub i64 %a.last.349, %t350  ; index - first
  %t353 = sub i64 %t351, %t350
  %t354 = add i64 %t353, 1
  %t355 = icmp slt i64 %t354, 1
  %index.room.356 = select i1 %t355, i64 0, i64 %t354  ; the elements
  %index.outside.357 = icmp uge i64 %index.offset.352, %index.room.356
  br i1 %index.outside.357, label %L369, label %L370, !prof !0
L369:
  %t358 = ptrtoint ptr @__exc.constraint_error to i64
  %t359 = inttoptr i64 %t358 to ptr
  store ptr %t359, ptr @__current_exception  ; index check failed
  %t360 = load ptr, ptr @__pending_detail
  store ptr %t360, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L367
L370:
  %t361 = sext i32 %t348 to i64
  %t362 = sext i32 %a1.first.345 to i64
  %elt.offset.363 = sub nsw i64 %t361, %t362  ; index - A'FIRST
  %a.elt.addr.364 = getelementptr inbounds [24 x i8], ptr %a.data.342, i64 %elt.offset.363  ; &A (I) (composite component)
  ; apply To_Str_Unbound (function)
  ; apply Text (symbol)
  %t365 = load {ptr, ptr}, ptr %text_s12279
  %a.data.366 = extractvalue {ptr, ptr} %t365, 0
  %a.bounds.367 = extractvalue {ptr, ptr} %t365, 1
  %a1.first.addr.368 = getelementptr inbounds i32, ptr %a.bounds.367, i32 0
  %a1.first.369 = load i32, ptr %a1.first.addr.368
  %a1.last.addr.370 = getelementptr inbounds i32, ptr %a.bounds.367, i32 1
  %a1.last.371 = load i32, ptr %a1.last.addr.370
  %t372 = load i32, ptr %first_s12283, !range !8
  %t374 = load {ptr, ptr}, ptr %text_s12279
  %a.bounds.375 = extractvalue {ptr, ptr} %t374, 1
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.375, i32 1
  %a1.last.377 = load i32, ptr %a1.last.addr.376
  %t378 = icmp slt i32 %t372, %a1.first.369
  %t379 = icmp sgt i32 %t372, %a1.last.371
  %t380 = or i1 %t378, %t379
  %t381 = icmp slt i32 %a1.last.377, %a1.first.369
  %t382 = or i1 %t380, %t381
  %t383 = icmp sgt i32 %a1.last.377, %a1.last.371
  %t384 = or i1 %t382, %t383
  %t385 = icmp sle i32 %t372, %a1.last.377
  %t386 = and i1 %t384, %t385
  br i1 %t386, label %L371, label %L372, !prof !0
L371:
  %t387 = ptrtoint ptr @__exc.constraint_error to i64
  %t388 = inttoptr i64 %t387 to ptr
  store ptr %t388, ptr @__current_exception  ; slice bound outside array
  %t389 = load ptr, ptr @__pending_detail
  store ptr %t389, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L367
L372:
  %t390 = sub i32 %t372, %a1.first.369
  %slice.data.391 = getelementptr inbounds [1 x i8], ptr %a.data.366, i32 %t390  ; &A (slice'FIRST)
  %a1.first.addr.393 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 0
  store i32 %t372, ptr %a1.first.addr.393
  %a1.last.addr.394 = getelementptr inbounds i32, ptr %a.bounds.slot.392, i32 1
  store i32 %a1.last.377, ptr %a1.last.addr.394
  %fat.data.395 = insertvalue {ptr, ptr} undef, ptr %slice.data.391, 0
  %fat.396 = insertvalue {ptr, ptr} %fat.data.395, ptr %a.bounds.slot.392, 1
  %t397 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.396)
          to label %L373 unwind label %L368
L373:
  store ptr %t397, ptr %t398
  store i32 1, ptr %t337
  %t400 = call ptr @__ada_master_current()
  store ptr %t400, ptr %t401
  br label %L374
L376:
  %t402 = load ptr, ptr %t401
  call void @__ada_master_unwind(ptr %t402)
  br label %L375
L374:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %a.elt.addr.364)
          to label %L378 unwind label %L377
L378:
  call void @llvm.memcpy.p0.p0.i64(ptr %a.elt.addr.364, ptr %t397, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %a.elt.addr.364)
          to label %L379 unwind label %L377
L379:
  br label %L380
L377:
  %t403 = landingpad { ptr, i32 }
          cleanup
  br label %L376
L375:
  store i8 1, ptr @__finalize_failed
  br label %L380
L380:
  %t404 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t405 = icmp ne i8 %t404, 0
  br i1 %t405, label %L381, label %L382, !prof !0
L381:
  %t406 = ptrtoint ptr @__exc.program_error to i64
  %t407 = inttoptr i64 %t406 to ptr
  store ptr %t407, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t408 = load ptr, ptr @__pending_detail
  store ptr %t408, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L367
L382:
  br label %L383
L368:
  %t409 = landingpad { ptr, i32 }
          cleanup
  br label %L367
L366:
  %t410 = call i64 @__ada_current_exception()
  %t411 = load ptr, ptr @__reported_detail
  %t412 = call ptr @__ada_master_current()
  store ptr %t412, ptr %t413
  br label %L384
L386:
  %t414 = load ptr, ptr %t413
  call void @__ada_master_unwind(ptr %t414)
  br label %L385
L384:
  br label %L388
L388:
  %t415 = load i32, ptr %t337
  switch i32 %t415, label %L389 [ i32 1, label %L390 ]
L390:
  store i32 0, ptr %t337
  %t416 = load ptr, ptr %t398
  %t417 = icmp ne ptr %t416, null
  br i1 %t417, label %L391, label %L388
L391:
  store ptr null, ptr %t398
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t416)
          to label %L392 unwind label %L387
L392:
  br label %L388
L387:
  %t418 = landingpad { ptr, i32 }
          cleanup
  br label %L386
L385:
  store i8 1, ptr @__finalize_failed
  br label %L388
L389:
  %t419 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t420 = icmp ne i8 %t419, 0
  br i1 %t420, label %L393, label %L394, !prof !0
L393:
  %t421 = ptrtoint ptr @__exc.program_error to i64
  %t422 = inttoptr i64 %t421 to ptr
  store ptr %t422, ptr @__current_exception  ; a Finalize propagated an exception
  %t423 = load ptr, ptr @__pending_detail
  store ptr %t423, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L394:
  store ptr %t411, ptr @__pending_detail  ; its message goes on too
  %t424 = inttoptr i64 %t410 to ptr
  store ptr %t424, ptr @__current_exception  ; propagates after finalization
  %t425 = load ptr, ptr @__pending_detail
  store ptr %t425, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L383:
  %t426 = call ptr @__ada_master_current()
  store ptr %t426, ptr %t427
  br label %L395
L397:
  %t428 = load ptr, ptr %t427
  call void @__ada_master_unwind(ptr %t428)
  br label %L396
L395:
  br label %L399
L399:
  %t429 = load i32, ptr %t337
  switch i32 %t429, label %L400 [ i32 1, label %L401 ]
L401:
  store i32 0, ptr %t337
  %t430 = load ptr, ptr %t398
  %t431 = icmp ne ptr %t430, null
  br i1 %t431, label %L402, label %L399
L402:
  store ptr null, ptr %t398
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t430)
          to label %L403 unwind label %L398
L403:
  br label %L399
L398:
  %t432 = landingpad { ptr, i32 }
          cleanup
  br label %L397
L396:
  store i8 1, ptr @__finalize_failed
  br label %L399
L400:
  %t433 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t434 = icmp ne i8 %t433, 0
  br i1 %t434, label %L404, label %L405, !prof !0
L404:
  %t435 = ptrtoint ptr @__exc.program_error to i64
  %t436 = inttoptr i64 %t435 to ptr
  store ptr %t436, ptr @__current_exception  ; a Finalize propagated an exception
  %t437 = load ptr, ptr @__pending_detail
  store ptr %t437, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L405:
  ; [sparrow-s3-signatures.adb:57:7]
  ; RETURN from Split
  %t438 = load {ptr, ptr}, ptr %parts_s12282
  %a.data.439 = extractvalue {ptr, ptr} %t438, 0
  %a.bounds.440 = extractvalue {ptr, ptr} %t438, 1
  %a1.first.addr.441 = getelementptr inbounds i32, ptr %a.bounds.440, i32 0
  %a1.first.442 = load i32, ptr %a1.first.addr.441
  %a1.last.addr.443 = getelementptr inbounds i32, ptr %a.bounds.440, i32 1
  %a1.last.444 = load i32, ptr %a1.last.addr.443
  %t445 = sext i32 %a1.first.442 to i64
  %t446 = sext i32 %a1.last.444 to i64
  %t447 = sub i64 %t446, %t445
  %t448 = add i64 %t447, 1
  %t449 = icmp sgt i64 %t445, %t446
  %t450 = select i1 %t449, i64 0, i64 %t448
  %t451 = mul i64 %t450, 24
  %a.block.bytes = add i64 %t451, 8  ; bounds and elements together
  %a.bounds.453 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L406 unwind label %L250
L406:
  %a.data.454 = getelementptr i8, ptr %a.bounds.453, i64 8
  %a.bounds.455 = extractvalue {ptr, ptr} %t438, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.453, ptr %a.bounds.455, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.454, ptr %a.data.439, i64 %t451, i1 false)
  %fat.data.456 = insertvalue {ptr, ptr} undef, ptr %a.data.454, 0
  %fat.457 = insertvalue {ptr, ptr} %fat.data.456, ptr %a.bounds.453, 1
  %t458 = call ptr @__ada_master_current()
  store ptr %t458, ptr %t459
  br label %L407
L409:
  %t460 = load ptr, ptr %t459
  call void @__ada_master_unwind(ptr %t460)
  br label %L408
L407:
  br label %L411
L411:
  %t461 = load i32, ptr %t5
  switch i32 %t461, label %L412 [ i32 1, label %L413 ]
L413:
  store i32 0, ptr %t5
  br label %L411
L408:
  store i8 1, ptr @__finalize_failed
  br label %L411
L412:
  %t462 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t463 = icmp ne i8 %t462, 0
  br i1 %t463, label %L414, label %L415, !prof !0
L414:
  %t464 = ptrtoint ptr @__exc.program_error to i64
  %t465 = inttoptr i64 %t464 to ptr
  store ptr %t465, ptr @__current_exception  ; a Finalize propagated an exception
  %t466 = load ptr, ptr @__pending_detail
  store ptr %t466, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L249
L415:
  ret {ptr, ptr} %fat.457
L250:
  %t467 = landingpad { ptr, i32 }
          cleanup
  br label %L249
L248:
  %t468 = call i64 @__ada_current_exception()
  %t469 = load ptr, ptr @__reported_detail
  %t470 = call ptr @__ada_master_current()
  store ptr %t470, ptr %t471
  br label %L417
L419:
  %t472 = load ptr, ptr %t471
  call void @__ada_master_unwind(ptr %t472)
  br label %L418
L417:
  br label %L421
L421:
  %t473 = load i32, ptr %t5
  switch i32 %t473, label %L422 [ i32 1, label %L423 ]
L423:
  store i32 0, ptr %t5
  %t475 = load {ptr, ptr}, ptr %parts_s12282
  %a.data.476 = extractvalue {ptr, ptr} %t475, 0
  %a.bounds.477 = extractvalue {ptr, ptr} %t475, 1
  %a1.first.addr.478 = getelementptr inbounds i32, ptr %a.bounds.477, i32 0
  %a1.first.479 = load i32, ptr %a1.first.addr.478
  %a1.last.addr.480 = getelementptr inbounds i32, ptr %a.bounds.477, i32 1
  %a1.last.481 = load i32, ptr %a1.last.addr.480
  %t482 = sext i32 %a1.first.479 to i64
  %t483 = sext i32 %a1.last.481 to i64
  %t484 = sub i64 %t483, %t482
  %t485 = add i64 %t484, 1
  %t486 = icmp sgt i64 %t482, %t483
  %t487 = select i1 %t486, i64 0, i64 %t485
  %t491 = sub i64 %t487, 1
  %t492 = icmp eq i64 %t487, 0
  br i1 %t492, label %L427, label %L424, !prof !5  ; -> loop.exit / loop.init
L424:
  store i64 %t491, ptr %t490
  %iteration.mark.493 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L425
L425:
  %t494 = load i64, ptr %t490
  %t495 = mul i64 %t494, 24
  %t496 = getelementptr i8, ptr %a.data.476, i64 %t495
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t496)
          to label %L428 unwind label %L420
L428:
  br label %L426
L426:
  %t497 = icmp eq i64 %t494, 0
  br i1 %t497, label %L427, label %L429  ; -> loop.exit / loop.inc
L429:
  %t498 = sub nuw i64 %t494, 1
  store i64 %t498, ptr %t490
  br label %L425
L427:
  br label %L421
L420:
  %t499 = landingpad { ptr, i32 }
          cleanup
  br label %L419
L418:
  store i8 1, ptr @__finalize_failed
  br label %L421
L422:
  %t500 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t501 = icmp ne i8 %t500, 0
  br i1 %t501, label %L430, label %L431, !prof !0
L430:
  br label %L432
L432:
  %t502 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t502)  ; a Finalize propagated an exception
  unreachable
L431:
  store ptr %t469, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t468)  ; propagates after finalization
  unreachable
L416:
  %t503 = call ptr @__ada_master_current()
  store ptr %t503, ptr %t504
  br label %L433
L435:
  %t505 = load ptr, ptr %t504
  call void @__ada_master_unwind(ptr %t505)
  br label %L434
L433:
  br label %L437
L437:
  %t506 = load i32, ptr %t5
  switch i32 %t506, label %L438 [ i32 1, label %L439 ]
L439:
  store i32 0, ptr %t5
  %t508 = load {ptr, ptr}, ptr %parts_s12282
  %a.data.509 = extractvalue {ptr, ptr} %t508, 0
  %a.bounds.510 = extractvalue {ptr, ptr} %t508, 1
  %a1.first.addr.511 = getelementptr inbounds i32, ptr %a.bounds.510, i32 0
  %a1.first.512 = load i32, ptr %a1.first.addr.511
  %a1.last.addr.513 = getelementptr inbounds i32, ptr %a.bounds.510, i32 1
  %a1.last.514 = load i32, ptr %a1.last.addr.513
  %t515 = sext i32 %a1.first.512 to i64
  %t516 = sext i32 %a1.last.514 to i64
  %t517 = sub i64 %t516, %t515
  %t518 = add i64 %t517, 1
  %t519 = icmp sgt i64 %t515, %t516
  %t520 = select i1 %t519, i64 0, i64 %t518
  %t524 = sub i64 %t520, 1
  %t525 = icmp eq i64 %t520, 0
  br i1 %t525, label %L443, label %L440, !prof !5  ; -> loop.exit / loop.init
L440:
  store i64 %t524, ptr %t523
  %iteration.mark.526 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L441
L441:
  %t527 = load i64, ptr %t523
  %t528 = mul i64 %t527, 24
  %t529 = getelementptr i8, ptr %a.data.509, i64 %t528
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t529)
          to label %L444 unwind label %L436
L444:
  br label %L442
L442:
  %t530 = icmp eq i64 %t527, 0
  br i1 %t530, label %L443, label %L445  ; -> loop.exit / loop.inc
L445:
  %t531 = sub nuw i64 %t527, 1
  store i64 %t531, ptr %t523
  br label %L441
L443:
  br label %L437
L436:
  %t532 = landingpad { ptr, i32 }
          cleanup
  br label %L435
L434:
  store i8 1, ptr @__finalize_failed
  br label %L437
L438:
  %t533 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t534 = icmp ne i8 %t533, 0
  br i1 %t534, label %L446, label %L447, !prof !0
L446:
  br label %L432  ; a Finalize propagated an exception
L447:
  br label %L432  ; missing return
}


; ============================================================
; FUNCTION Canonical_Headers
  ; [sparrow-s3-signatures.adb:61:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__canonical_headers_s4293091720({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %headers_s12287 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t9 = alloca i32  ; finalization cursor
  %t11 = alloca ptr
  %lines_s12288 = alloca {ptr, ptr}
  %t37 = alloca ptr  ; anonymous object
  store ptr null, ptr %t37
  %t38 = alloca i64  ; anonymous element count
  %result_s12289 = alloca {ptr, ptr}
  %t84 = alloca i64  ; element index
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t126 = alloca i64  ; elements this build has already initialized
  %t127 = alloca i32  ; finalization cursor
  %t128 = alloca ptr  ; elements this build has already initialized
  store ptr null, ptr %t128
  %t130 = alloca ptr
  %t134 = alloca i64  ; element index
  %t147 = alloca ptr
  %t155 = alloca i64  ; element index
  %last_s12290 = alloca i32
  %line__component_s12291 = alloca ptr  ; the component this iteration names
  %t173 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.195 = alloca { ptr, i64, i64 }
  %text_s12293 = alloca {ptr, ptr}
  %colon_s12294 = alloca i32
  %t205 = alloca i32  ; finalization cursor
  %t207 = alloca ptr
  %t232 = alloca i32  ; finalization cursor
  %t234 = alloca ptr
  %a.bounds.slot.290 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.336 = alloca [2 x i32]  ; bounds for 1 dims
  %t410 = alloca ptr  ; anonymous object
  store ptr null, ptr %t410
  %t413 = alloca ptr
  %t425 = alloca ptr
  %t439 = alloca ptr
  %a.bounds.slot.478 = alloca [2 x i32]  ; bounds for 1 dims
  %t483 = alloca {ptr, ptr}  ; by-ref fat ptr for slice actual
  %a.bounds.slot.507 = alloca [2 x i32]  ; bounds for 1 dims
  %t531 = alloca i64  ; element index
  %t542 = alloca ptr
  %t561 = alloca i64  ; element index
  %t586 = alloca i64  ; element index
  %t605 = alloca ptr
  %t624 = alloca i64  ; element index
  %t649 = alloca i64  ; element index
  %t663 = alloca ptr
  %t682 = alloca i64  ; element index
  %t707 = alloca i64  ; element index
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L449, label %L448, !prof !1  ; stack extent probe
L448:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L449
L449:
  store {ptr, ptr} %p0, ptr %headers_s12287
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L450
L452:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L451
L450:
  store i32 0, ptr %t9
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L454
L456:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L455
L454:
  ; [sparrow-s3-signatures.adb:62:7]
  ; CONST Lines : {ptr, ptr}
  ; apply Split (function)
  %t13 = load {ptr, ptr}, ptr %headers_s12287
  %t17 = zext i8 10 to i32
  %t18 = icmp sge i32 %t17, 0
  %t19 = icmp sle i32 %t17, 255
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L459, label %L458, !prof !1
L458:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  %t22 = inttoptr i64 %t21 to ptr
  store ptr %t22, ptr @__current_exception  ; bound check
  %t23 = load ptr, ptr @__pending_detail
  store ptr %t23, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L456
L459:
  %t24 = invoke {ptr, ptr} @sparrow__s3__signatures__split_s2816586381({ptr, ptr} %t13, i8 10)
          to label %L460 unwind label %L457
L460:
  %a.bounds = extractvalue {ptr, ptr} %t24, 1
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
  %a.data = extractvalue {ptr, ptr} %t24, 0
  store ptr %a.data, ptr %t37
  store i64 %t35, ptr %t38
  store i32 1, ptr %t9
  store ptr null, ptr %t37
  store i32 0, ptr %t9
  store {ptr, ptr} %t24, ptr %lines_s12288  ; the object IS the result
  store i32 1, ptr %t5
  br label %L461
L457:
  %t39 = landingpad { ptr, i32 }
          cleanup
  br label %L456
L455:
  br label %L452  ; reraise into the enclosing frame
L461:
  ; [sparrow-s3-signatures.adb:63:7]
  ; VAR Result : {ptr, ptr}
  %t41 = load {ptr, ptr}, ptr %lines_s12288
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
  %t54 = trunc i64 %t52 to i32
  %t57 = icmp slt i32 1, 1
  %t58 = icmp sgt i32 %t54, 2147483647
  %t59 = or i1 %t57, %t58
  %t60 = icmp sle i32 1, %t54
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L462, label %L463, !prof !0
L462:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  %t63 = inttoptr i64 %t62 to ptr
  store ptr %t63, ptr @__current_exception  ; index range not compatible with index subtype
  %t64 = load ptr, ptr @__pending_detail
  store ptr %t64, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L463:
  %t66 = trunc i64 %t52 to i32
  %t67 = sext i32 1 to i64
  %t68 = sext i32 %t66 to i64
  %t69 = sub i64 %t68, %t67
  %t70 = add i64 %t69, 1
  %t71 = icmp sgt i64 %t67, %t68
  %t72 = select i1 %t71, i64 0, i64 %t70
  %t73 = mul i64 %t72, 24
  %t74 = icmp ugt i64 %t73, 2147483647
  br i1 %t74, label %L464, label %L465, !prof !0
L464:
  %t75 = ptrtoint ptr @__exc.storage_error to i64
  %t76 = inttoptr i64 %t75 to ptr
  store ptr %t76, ptr @__current_exception  ; array object size exceeds INTEGER range
  %t77 = load ptr, ptr @__pending_detail
  store ptr %t77, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L465:
  %stack.now.78 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.79 = ptrtoint ptr %stack.now.78 to i64
  %frame.reaches = sub i64 %stack.now.addr.79, %t73  ; where this frame reaches
  %stack.floor.81 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.82 = icmp ugt i64 %frame.reaches, %stack.floor.81
  br i1 %stack.fits.82, label %L467, label %L466, !prof !1  ; stack extent probe
L466:
  invoke void @__ada_stack_check(i64 %t73)  ; storage exhaustion check
          to label %L468 unwind label %L453
L468:
  br label %L467
L467:
  %t83 = alloca i8, i64 %t73, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t83)
  call void @llvm.memset.p0.i64(ptr %t83, i8 0, i64 %t73, i1 false)  ; access NULL
  %t86 = icmp uge i64 0, %t72
  br i1 %t86, label %L472, label %L469, !prof !5  ; -> loop.exit / loop.init
L469:
  store i64 0, ptr %t84
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L470
L470:
  %t88 = load i64, ptr %t84
  %t89 = mul i64 %t88, 24
  %t90 = getelementptr i8, ptr %t83, i64 %t89
  %t91 = inttoptr i64 0 to ptr
  %t92 = getelementptr i8, ptr %t90, i64 4  ; Data default
  %t94 = icmp eq ptr %t91, null
  br i1 %t94, label %L474, label %L473
L473:
  %t95 = load {ptr, ptr}, ptr %t91
  br label %L475
L474:
  br label %L475
L475:
  %t93 = phi {ptr, ptr} [ %t95, %L473 ], [ zeroinitializer, %L474 ]
  store {ptr, ptr} %t93, ptr %t92
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L477, label %L476, !prof !1
L476:
  %t102 = ptrtoint ptr @__exc.constraint_error to i64
  %t103 = inttoptr i64 %t102 to ptr
  store ptr %t103, ptr @__current_exception  ; bound check
  %t104 = load ptr, ptr @__pending_detail
  store ptr %t104, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L477:
  %t105 = getelementptr i8, ptr %t90, i64 20  ; Last default
  store i32 %t96, ptr %t105
  br label %L471
L471:
  %t106 = add nuw i64 %t88, 1
  store i64 %t106, ptr %t84
  %t107 = icmp ult i64 %t106, %t72
  br i1 %t107, label %L470, label %L472
L472:
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.109
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t66, ptr %a1.last.addr.110
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t83, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12289
  %t113 = load {ptr, ptr}, ptr %result_s12289
  %a.data.114 = extractvalue {ptr, ptr} %t113, 0
  %a.bounds.115 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %t120 = sext i32 %a1.first.117 to i64
  %t121 = sext i32 %a1.last.119 to i64
  %t122 = sub i64 %t121, %t120
  %t123 = add i64 %t122, 1
  %t124 = icmp sgt i64 %t120, %t121
  %t125 = select i1 %t124, i64 0, i64 %t123
  store i64 0, ptr %t126
  store i32 1, ptr %t127
  store ptr %a.data.114, ptr %t128
  %t129 = call ptr @__ada_master_current()
  store ptr %t129, ptr %t130
  br label %L478
L480:
  %t131 = load ptr, ptr %t130
  call void @__ada_master_unwind(ptr %t131)
  br label %L479
L478:
  %t135 = icmp uge i64 0, %t125
  br i1 %t135, label %L485, label %L482, !prof !5  ; -> loop.exit / loop.init
L482:
  store i64 0, ptr %t134
  %iteration.mark.136 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L483
L483:
  %t137 = load i64, ptr %t134
  %t138 = mul i64 %t137, 24
  %t139 = getelementptr i8, ptr %a.data.114, i64 %t138
  invoke void @sparrow__strings__str_unbound.initialize(ptr %t139)
          to label %L486 unwind label %L481
L486:
  %t140 = add i64 %t137, 1
  store i64 %t140, ptr %t126
  br label %L484
L484:
  %t141 = add nuw i64 %t137, 1
  store i64 %t141, ptr %t134
  %t142 = icmp ult i64 %t141, %t125
  br i1 %t142, label %L483, label %L485
L485:
  br label %L487
L481:
  %t143 = landingpad { ptr, i32 }
          cleanup
  br label %L480
L479:
  %t144 = call i64 @__ada_current_exception()
  %t145 = load ptr, ptr @__reported_detail
  %t146 = call ptr @__ada_master_current()
  store ptr %t146, ptr %t147
  br label %L488
L490:
  %t148 = load ptr, ptr %t147
  call void @__ada_master_unwind(ptr %t148)
  br label %L489
L488:
  br label %L492
L492:
  %t149 = load i32, ptr %t127
  switch i32 %t149, label %L493 [ i32 1, label %L494 ]
L494:
  store i32 0, ptr %t127
  %t150 = load ptr, ptr %t128
  %t151 = icmp ne ptr %t150, null
  br i1 %t151, label %L495, label %L492
L495:
  store ptr null, ptr %t128
  %t152 = load i64, ptr %t126
  %t156 = sub i64 %t152, 1
  %t157 = icmp eq i64 %t152, 0
  br i1 %t157, label %L499, label %L496, !prof !5  ; -> loop.exit / loop.init
L496:
  store i64 %t156, ptr %t155
  %iteration.mark.158 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L497
L497:
  %t159 = load i64, ptr %t155
  %t160 = mul i64 %t159, 24
  %t161 = getelementptr i8, ptr %t150, i64 %t160
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t161)
          to label %L500 unwind label %L491
L500:
  br label %L498
L498:
  %t162 = icmp eq i64 %t159, 0
  br i1 %t162, label %L499, label %L501  ; -> loop.exit / loop.inc
L501:
  %t163 = sub nuw i64 %t159, 1
  store i64 %t163, ptr %t155
  br label %L497
L499:
  br label %L492
L491:
  %t164 = landingpad { ptr, i32 }
          cleanup
  br label %L490
L489:
  store i8 1, ptr @__finalize_failed
  br label %L492
L493:
  %t165 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t166 = icmp ne i8 %t165, 0
  br i1 %t166, label %L502, label %L503, !prof !0
L502:
  %t167 = ptrtoint ptr @__exc.program_error to i64
  %t168 = inttoptr i64 %t167 to ptr
  store ptr %t168, ptr @__current_exception  ; a Finalize propagated an exception
  %t169 = load ptr, ptr @__pending_detail
  store ptr %t169, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L503:
  store ptr %t145, ptr @__pending_detail  ; its message goes on too
  %t170 = inttoptr i64 %t144 to ptr
  store ptr %t170, ptr @__current_exception  ; propagates after finalization
  %t171 = load ptr, ptr @__pending_detail
  store ptr %t171, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L487:
  store i32 2, ptr %t5
  ; [sparrow-s3-signatures.adb:64:7]
  ; VAR Last : i32
  %t172 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t172, ptr %last_s12290
  ; [sparrow-s3-signatures.adb:66:7]
  ; FOR Line OF  ... LOOP
  ; -- where the component Line names lives
  ; -- the array, evaluated once
  %t174 = load {ptr, ptr}, ptr %lines_s12288
  %a.data.175 = extractvalue {ptr, ptr} %t174, 0
  %a.bounds.176 = extractvalue {ptr, ptr} %t174, 1
  %a1.first.addr.177 = getelementptr inbounds i32, ptr %a.bounds.176, i32 0
  %a1.first.178 = load i32, ptr %a1.first.addr.177
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.176, i32 1
  %a1.last.180 = load i32, ptr %a1.last.addr.179
  %t181 = sext i32 %a1.first.178 to i64
  %t182 = sext i32 %a1.last.180 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %Line.last = sub i64 %t186, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Line.none = icmp sle i64 %t186, 0
  br i1 %Line.none, label %L507, label %L504, !prof !5  ; -> loop.exit / loop.init
L504:
  store i64 0, ptr %t173
  %iteration.mark.190 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L505
L505:
  %t191 = load i64, ptr %t173
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data.175, i64 %t191  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %line__component_s12291  ; the component this iteration names
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-s3-signatures.adb:67:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.196 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.196, ptr %ss.mark.195
  ; [sparrow-s3-signatures.adb:68:13]
  ; CONST Text : {ptr, ptr}
  ; apply To_Str (function)
  %t197 = load ptr, ptr %line__component_s12291  ; renamed address
  %t198 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t197)
          to label %L508 unwind label %L453
L508:
  store {ptr, ptr} %t198, ptr %text_s12293  ; the object IS the result
  ; [sparrow-s3-signatures.adb:69:13]
  ; CONST Colon : i32
  ; apply Index (function)
  %t199 = load {ptr, ptr}, ptr %text_s12293
  %t200 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %t200, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr @.bnd4, 1
  %t204 = invoke i32 @sparrow__strings__index_s3792999481({ptr, ptr} %t199, {ptr, ptr} %fat.202, i8 0)
          to label %L509 unwind label %L453
L509:
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t204, ptr %colon_s12294
  store i32 0, ptr %t205
  %t206 = call ptr @__ada_master_current()
  store ptr %t206, ptr %t207
  br label %L510
L512:
  %t208 = load ptr, ptr %t207
  call void @__ada_master_unwind(ptr %t208)
  br label %L511
L510:
  ; [sparrow-s3-signatures.adb:71:13]
  ; IF statement
  ; -- evaluate condition
  %t209 = load i32, ptr %colon_s12294, !range !9
  %t210 = add i32 0, 0
  %t211 = icmp sgt i32 %t209, %t210
  %t212 = zext i1 %t211 to i8
  %t213 = icmp ne i8 %t212, 0
  br i1 %t213, label %L515, label %L516  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L515:
  ; [sparrow-s3-signatures.adb:72:16]
  ; ASSIGN Last :=
  %t214 = load i32, ptr %last_s12290, !range !9
  %t215 = add i32 0, 1
  %t217 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t214, i32 %t215)
  %t218 = extractvalue {i32, i1} %t217, 0
  %t219 = extractvalue {i32, i1} %t217, 1
  br i1 %t219, label %L517, label %L518, !prof !0
L517:
  %t220 = ptrtoint ptr @__exc.constraint_error to i64
  %t221 = inttoptr i64 %t220 to ptr
  store ptr %t221, ptr @__current_exception  ; arithmetic overflow
  %t222 = load ptr, ptr @__pending_detail
  store ptr %t222, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L512
L518:
  %t226 = icmp sge i32 %t218, 0
  %t227 = icmp sle i32 %t218, 2147483647
  %t228 = and i1 %t226, %t227
  br i1 %t228, label %L520, label %L519, !prof !1
L519:
  %t229 = ptrtoint ptr @__exc.constraint_error to i64
  %t230 = inttoptr i64 %t229 to ptr
  store ptr %t230, ptr @__current_exception  ; bound check
  %t231 = load ptr, ptr @__pending_detail
  store ptr %t231, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L512
L520:
  store i32 %t218, ptr %last_s12290  ; assignment
  store i32 0, ptr %t232
  %t233 = call ptr @__ada_master_current()
  store ptr %t233, ptr %t234
  br label %L521
L523:
  %t235 = load ptr, ptr %t234
  call void @__ada_master_unwind(ptr %t235)
  br label %L522
L521:
  ; [sparrow-s3-signatures.adb:73:16]
  ; ASSIGN indexed/slice :=
  %t236 = load {ptr, ptr}, ptr %result_s12289
  %a.data.237 = extractvalue {ptr, ptr} %t236, 0
  %a.bounds.238 = extractvalue {ptr, ptr} %t236, 1
  %a1.first.addr.239 = getelementptr inbounds i32, ptr %a.bounds.238, i32 0
  %a1.first.240 = load i32, ptr %a1.first.addr.239
  %a1.last.addr.241 = getelementptr inbounds i32, ptr %a.bounds.238, i32 1
  %a1.last.242 = load i32, ptr %a1.last.addr.241
  %t243 = load i32, ptr %last_s12290, !range !9
  %a.last = sext i32 %t243 to i64
  %t245 = sext i32 %a1.first.240 to i64
  %t246 = sext i32 %a1.last.242 to i64
  %index.offset = sub i64 %a.last, %t245  ; index - first
  %t248 = sub i64 %t246, %t245
  %t249 = add i64 %t248, 1
  %t250 = icmp slt i64 %t249, 1
  %index.room = select i1 %t250, i64 0, i64 %t249  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L525, label %L526, !prof !0
L525:
  %t253 = ptrtoint ptr @__exc.constraint_error to i64
  %t254 = inttoptr i64 %t253 to ptr
  store ptr %t254, ptr @__current_exception  ; index check failed
  %t255 = load ptr, ptr @__pending_detail
  store ptr %t255, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L526:
  %t256 = sext i32 %t243 to i64
  %t257 = sext i32 %a1.first.240 to i64
  %elt.offset = sub nsw i64 %t256, %t257  ; index - A'FIRST
  %a.elt.addr.259 = getelementptr inbounds [24 x i8], ptr %a.data.237, i64 %elt.offset  ; &A (I) (composite component)
  ; apply To_Str_Unbound (function)
  ; apply To_Lower (function)
  ; apply Trim (function)
  ; apply Text (symbol)
  %t260 = load {ptr, ptr}, ptr %text_s12293
  %a.data.261 = extractvalue {ptr, ptr} %t260, 0
  %a.bounds.262 = extractvalue {ptr, ptr} %t260, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t268 = load {ptr, ptr}, ptr %text_s12293
  %a.bounds.269 = extractvalue {ptr, ptr} %t268, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %t272 = load i32, ptr %colon_s12294, !range !9
  %t273 = add i32 0, 1
  %t275 = sub nsw i32 %t272, %t273  ; wrapping here is erroneous or impossible
  %t276 = icmp slt i32 %a1.first.271, %a1.first.264
  %t277 = icmp sgt i32 %a1.first.271, %a1.last.266
  %t278 = or i1 %t276, %t277
  %t279 = icmp slt i32 %t275, %a1.first.264
  %t280 = or i1 %t278, %t279
  %t281 = icmp sgt i32 %t275, %a1.last.266
  %t282 = or i1 %t280, %t281
  %t283 = icmp sle i32 %a1.first.271, %t275
  %t284 = and i1 %t282, %t283
  br i1 %t284, label %L527, label %L528, !prof !0
L527:
  %t285 = ptrtoint ptr @__exc.constraint_error to i64
  %t286 = inttoptr i64 %t285 to ptr
  store ptr %t286, ptr @__current_exception  ; slice bound outside array
  %t287 = load ptr, ptr @__pending_detail
  store ptr %t287, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L528:
  %t288 = sub i32 %a1.first.271, %a1.first.264
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.261, i32 %t288  ; &A (slice'FIRST)
  %a1.first.addr.291 = getelementptr inbounds i32, ptr %a.bounds.slot.290, i32 0
  store i32 %a1.first.271, ptr %a1.first.addr.291
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.slot.290, i32 1
  store i32 %t275, ptr %a1.last.addr.292
  %fat.data.293 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.294 = insertvalue {ptr, ptr} %fat.data.293, ptr %a.bounds.slot.290, 1
  %t296 = invoke {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat.294, i8 2)
          to label %L529 unwind label %L524
L529:
  %t297 = invoke {ptr, ptr} @sparrow__strings__to_lower_s2511072277({ptr, ptr} %t296)
          to label %L530 unwind label %L524
L530:
  %t298 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %t298, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr @.bnd5, 1
  ; apply Trim (function)
  ; apply Text (symbol)
  %t301 = load {ptr, ptr}, ptr %text_s12293
  %a.data.302 = extractvalue {ptr, ptr} %t301, 0
  %a.bounds.303 = extractvalue {ptr, ptr} %t301, 1
  %a1.first.addr.304 = getelementptr inbounds i32, ptr %a.bounds.303, i32 0
  %a1.first.305 = load i32, ptr %a1.first.addr.304
  %a1.last.addr.306 = getelementptr inbounds i32, ptr %a.bounds.303, i32 1
  %a1.last.307 = load i32, ptr %a1.last.addr.306
  %t308 = load i32, ptr %colon_s12294, !range !9
  %t309 = add i32 0, 1
  %t311 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t308, i32 %t309)
  %t312 = extractvalue {i32, i1} %t311, 0
  %t313 = extractvalue {i32, i1} %t311, 1
  br i1 %t313, label %L531, label %L532, !prof !0
L531:
  %t314 = ptrtoint ptr @__exc.constraint_error to i64
  %t315 = inttoptr i64 %t314 to ptr
  store ptr %t315, ptr @__current_exception  ; arithmetic overflow
  %t316 = load ptr, ptr @__pending_detail
  store ptr %t316, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L532:
  %t318 = load {ptr, ptr}, ptr %text_s12293
  %a.bounds.319 = extractvalue {ptr, ptr} %t318, 1
  %a1.last.addr.320 = getelementptr inbounds i32, ptr %a.bounds.319, i32 1
  %a1.last.321 = load i32, ptr %a1.last.addr.320
  %t322 = icmp slt i32 %t312, %a1.first.305
  %t323 = icmp sgt i32 %t312, %a1.last.307
  %t324 = or i1 %t322, %t323
  %t325 = icmp slt i32 %a1.last.321, %a1.first.305
  %t326 = or i1 %t324, %t325
  %t327 = icmp sgt i32 %a1.last.321, %a1.last.307
  %t328 = or i1 %t326, %t327
  %t329 = icmp sle i32 %t312, %a1.last.321
  %t330 = and i1 %t328, %t329
  br i1 %t330, label %L533, label %L534, !prof !0
L533:
  %t331 = ptrtoint ptr @__exc.constraint_error to i64
  %t332 = inttoptr i64 %t331 to ptr
  store ptr %t332, ptr @__current_exception  ; slice bound outside array
  %t333 = load ptr, ptr @__pending_detail
  store ptr %t333, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L534:
  %t334 = sub i32 %t312, %a1.first.305
  %slice.data.335 = getelementptr inbounds [1 x i8], ptr %a.data.302, i32 %t334  ; &A (slice'FIRST)
  %a1.first.addr.337 = getelementptr inbounds i32, ptr %a.bounds.slot.336, i32 0
  store i32 %t312, ptr %a1.first.addr.337
  %a1.last.addr.338 = getelementptr inbounds i32, ptr %a.bounds.slot.336, i32 1
  store i32 %a1.last.321, ptr %a1.last.addr.338
  %fat.data.339 = insertvalue {ptr, ptr} undef, ptr %slice.data.335, 0
  %fat.340 = insertvalue {ptr, ptr} %fat.data.339, ptr %a.bounds.slot.336, 1
  %t342 = invoke {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat.340, i8 2)
          to label %L535 unwind label %L524
L535:
  %a.bounds.343 = extractvalue {ptr, ptr} %t297, 1
  %a1.first.addr.344 = getelementptr inbounds i32, ptr %a.bounds.343, i32 0
  %a1.first.345 = load i32, ptr %a1.first.addr.344
  %a1.last.addr.346 = getelementptr inbounds i32, ptr %a.bounds.343, i32 1
  %a1.last.347 = load i32, ptr %a1.last.addr.346
  %a.data.348 = extractvalue {ptr, ptr} %t297, 0
  %a.bounds.349 = extractvalue {ptr, ptr} %fat.300, 1
  %a1.first.addr.350 = getelementptr inbounds i32, ptr %a.bounds.349, i32 0
  %a1.first.351 = load i32, ptr %a1.first.addr.350
  %a1.last.addr.352 = getelementptr inbounds i32, ptr %a.bounds.349, i32 1
  %a1.last.353 = load i32, ptr %a1.last.addr.352
  %a.data.354 = extractvalue {ptr, ptr} %fat.300, 0
  %a.bounds.355 = extractvalue {ptr, ptr} %t342, 1
  %a1.first.addr.356 = getelementptr inbounds i32, ptr %a.bounds.355, i32 0
  %a1.first.357 = load i32, ptr %a1.first.addr.356
  %a1.last.addr.358 = getelementptr inbounds i32, ptr %a.bounds.355, i32 1
  %a1.last.359 = load i32, ptr %a1.last.addr.358
  %a.data.360 = extractvalue {ptr, ptr} %t342, 0
  %t361 = sext i32 %a1.first.345 to i64
  %t362 = sext i32 %a1.last.347 to i64
  %t363 = sub i64 %t362, %t361
  %t364 = add i64 %t363, 1
  %t365 = icmp sgt i64 %t361, %t362
  %t366 = select i1 %t365, i64 0, i64 %t364
  %t367 = sext i32 %a1.first.351 to i64
  %t368 = sext i32 %a1.last.353 to i64
  %t369 = sub i64 %t368, %t367
  %t370 = add i64 %t369, 1
  %t371 = icmp sgt i64 %t367, %t368
  %t372 = select i1 %t371, i64 0, i64 %t370
  %t373 = add i64 %t366, %t372
  %t374 = sext i32 %a1.first.357 to i64
  %t375 = sext i32 %a1.last.359 to i64
  %t376 = sub i64 %t375, %t374
  %t377 = add i64 %t376, 1
  %t378 = icmp sgt i64 %t374, %t375
  %t379 = select i1 %t378, i64 0, i64 %t377
  %t380 = add i64 %t373, %t379
  %t381 = icmp eq i64 %t366, 0
  %t382 = select i1 %t381, i32 %a1.first.351, i32 %a1.first.345  ; result low (null-left → right's low)
  %t383 = icmp eq i64 %t373, 0
  %t384 = select i1 %t383, i32 %a1.first.357, i32 %t382  ; result low (null-left → right's low)
  %t385 = sext i32 %t384 to i64
  %t386 = add i64 %t385, %t380
  %t387 = sub i64 %t386, 1  ; low + total_len - 1
  %t388 = sext i32 %a1.last.359 to i64
  %t389 = select i1 %t383, i64 %t388, i64 %t387  ; result high (null-left → right's high)
  %t390 = icmp ne i64 %t380, 0
  %t392 = sext i32 2147483647 to i64
  %t393 = icmp sgt i64 %t389, %t392
  %t394 = and i1 %t393, %t390  ; upper-bound check (non-null result)
  br i1 %t394, label %L536, label %L537, !prof !0
L536:
  %t395 = ptrtoint ptr @__exc.constraint_error to i64
  %t396 = inttoptr i64 %t395 to ptr
  store ptr %t396, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t397 = load ptr, ptr @__pending_detail
  store ptr %t397, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L537:
  %a.block.bytes = add i64 %t380, 8  ; bounds and elements together
  %a.bounds.399 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L538 unwind label %L524
L538:
  %a.data.400 = getelementptr i8, ptr %a.bounds.399, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.400, ptr %a.data.348, i64 %t366, i1 false)
  %t401 = getelementptr i8, ptr %a.data.400, i64 %t366
  call void @llvm.memcpy.p0.p0.i64(ptr %t401, ptr %a.data.354, i64 %t372, i1 false)
  %t402 = add i64 %t366, %t372  ; past operand 2
  %t403 = getelementptr i8, ptr %a.data.400, i64 %t402
  call void @llvm.memcpy.p0.p0.i64(ptr %t403, ptr %a.data.360, i64 %t379, i1 false)
  %t404 = trunc i64 %t389 to i32
  %a1.first.addr.405 = getelementptr inbounds i32, ptr %a.bounds.399, i32 0
  store i32 %t384, ptr %a1.first.addr.405
  %a1.last.addr.406 = getelementptr inbounds i32, ptr %a.bounds.399, i32 1
  store i32 %t404, ptr %a1.last.addr.406
  %fat.data.407 = insertvalue {ptr, ptr} undef, ptr %a.data.400, 0
  %fat.408 = insertvalue {ptr, ptr} %fat.data.407, ptr %a.bounds.399, 1
  %t409 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.408)
          to label %L539 unwind label %L524
L539:
  store ptr %t409, ptr %t410
  store i32 1, ptr %t232
  %t412 = call ptr @__ada_master_current()
  store ptr %t412, ptr %t413
  br label %L540
L542:
  %t414 = load ptr, ptr %t413
  call void @__ada_master_unwind(ptr %t414)
  br label %L541
L540:
  invoke void @sparrow__strings__str_unbound.finalize(ptr %a.elt.addr.259)
          to label %L544 unwind label %L543
L544:
  call void @llvm.memcpy.p0.p0.i64(ptr %a.elt.addr.259, ptr %t409, i64 24, i1 false)
  invoke void @sparrow__strings__str_unbound.adjust(ptr %a.elt.addr.259)
          to label %L545 unwind label %L543
L545:
  br label %L546
L543:
  %t415 = landingpad { ptr, i32 }
          cleanup
  br label %L542
L541:
  store i8 1, ptr @__finalize_failed
  br label %L546
L546:
  %t416 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t417 = icmp ne i8 %t416, 0
  br i1 %t417, label %L547, label %L548, !prof !0
L547:
  %t418 = ptrtoint ptr @__exc.program_error to i64
  %t419 = inttoptr i64 %t418 to ptr
  store ptr %t419, ptr @__current_exception  ; Finalize or Adjust propagated an exception in an assignment
  %t420 = load ptr, ptr @__pending_detail
  store ptr %t420, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L523
L548:
  br label %L549
L524:
  %t421 = landingpad { ptr, i32 }
          cleanup
  br label %L523
L522:
  %t422 = call i64 @__ada_current_exception()
  %t423 = load ptr, ptr @__reported_detail
  %t424 = call ptr @__ada_master_current()
  store ptr %t424, ptr %t425
  br label %L550
L552:
  %t426 = load ptr, ptr %t425
  call void @__ada_master_unwind(ptr %t426)
  br label %L551
L550:
  br label %L554
L554:
  %t427 = load i32, ptr %t232
  switch i32 %t427, label %L555 [ i32 1, label %L556 ]
L556:
  store i32 0, ptr %t232
  %t428 = load ptr, ptr %t410
  %t429 = icmp ne ptr %t428, null
  br i1 %t429, label %L557, label %L554
L557:
  store ptr null, ptr %t410
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t428)
          to label %L558 unwind label %L553
L558:
  br label %L554
L553:
  %t430 = landingpad { ptr, i32 }
          cleanup
  br label %L552
L551:
  store i8 1, ptr @__finalize_failed
  br label %L554
L555:
  %t431 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t432 = icmp ne i8 %t431, 0
  br i1 %t432, label %L559, label %L560, !prof !0
L559:
  %t433 = ptrtoint ptr @__exc.program_error to i64
  %t434 = inttoptr i64 %t433 to ptr
  store ptr %t434, ptr @__current_exception  ; a Finalize propagated an exception
  %t435 = load ptr, ptr @__pending_detail
  store ptr %t435, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L512
L560:
  store ptr %t423, ptr @__pending_detail  ; its message goes on too
  %t436 = inttoptr i64 %t422 to ptr
  store ptr %t436, ptr @__current_exception  ; propagates after finalization
  %t437 = load ptr, ptr @__pending_detail
  store ptr %t437, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L512
L549:
  %t438 = call ptr @__ada_master_current()
  store ptr %t438, ptr %t439
  br label %L561
L563:
  %t440 = load ptr, ptr %t439
  call void @__ada_master_unwind(ptr %t440)
  br label %L562
L561:
  br label %L565
L565:
  %t441 = load i32, ptr %t232
  switch i32 %t441, label %L566 [ i32 1, label %L567 ]
L567:
  store i32 0, ptr %t232
  %t442 = load ptr, ptr %t410
  %t443 = icmp ne ptr %t442, null
  br i1 %t443, label %L568, label %L565
L568:
  store ptr null, ptr %t410
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t442)
          to label %L569 unwind label %L564
L569:
  br label %L565
L564:
  %t444 = landingpad { ptr, i32 }
          cleanup
  br label %L563
L562:
  store i8 1, ptr @__finalize_failed
  br label %L565
L566:
  %t445 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t446 = icmp ne i8 %t445, 0
  br i1 %t446, label %L570, label %L571, !prof !0
L570:
  %t447 = ptrtoint ptr @__exc.program_error to i64
  %t448 = inttoptr i64 %t447 to ptr
  store ptr %t448, ptr @__current_exception  ; a Finalize propagated an exception
  %t449 = load ptr, ptr @__pending_detail
  store ptr %t449, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L512
L571:
  br label %L514
L516:
  br label %L514
  ; -- END IF
L514:
  br label %L572
L511:
  br label %L452  ; reraise into the enclosing frame
L572:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.195
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.451 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.451)  ; secondary stack master left
  br label %L506
L506:
  %t452 = icmp eq i64 %t191, %Line.last
  br i1 %t452, label %L507, label %L573  ; -> loop.exit / loop.inc
L573:
  %t453 = add nsw i64 %t191, 1
  store i64 %t453, ptr %t173
  br label %L505
L507:
  ; [sparrow-s3-signatures.adb:80:7]
  ; CALL Sort
  ; apply Sort (procedure)
  %t454 = load {ptr, ptr}, ptr %result_s12289
  %a.data.455 = extractvalue {ptr, ptr} %t454, 0
  %a.bounds.456 = extractvalue {ptr, ptr} %t454, 1
  %a1.first.addr.457 = getelementptr inbounds i32, ptr %a.bounds.456, i32 0
  %a1.first.458 = load i32, ptr %a1.first.addr.457
  %a1.last.addr.459 = getelementptr inbounds i32, ptr %a.bounds.456, i32 1
  %a1.last.460 = load i32, ptr %a1.last.addr.459
  %t461 = add i32 0, 1
  %t462 = load i32, ptr %last_s12290, !range !9
  %t463 = icmp slt i32 %t461, %a1.first.458
  %t464 = icmp sgt i32 %t461, %a1.last.460
  %t465 = or i1 %t463, %t464
  %t466 = icmp slt i32 %t462, %a1.first.458
  %t467 = or i1 %t465, %t466
  %t468 = icmp sgt i32 %t462, %a1.last.460
  %t469 = or i1 %t467, %t468
  %t470 = icmp sle i32 %t461, %t462
  %t471 = and i1 %t469, %t470
  br i1 %t471, label %L574, label %L575, !prof !0
L574:
  %t472 = ptrtoint ptr @__exc.constraint_error to i64
  %t473 = inttoptr i64 %t472 to ptr
  store ptr %t473, ptr @__current_exception  ; slice bound outside array
  %t474 = load ptr, ptr @__pending_detail
  store ptr %t474, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L575:
  %t475 = sub i32 %t461, %a1.first.458  ; slice offset from base
  %t476 = mul i32 %t475, 24
  %slice.data.477 = getelementptr inbounds i8, ptr %a.data.455, i32 %t476  ; &A (slice'FIRST)
  %a1.first.addr.479 = getelementptr inbounds i32, ptr %a.bounds.slot.478, i32 0
  store i32 %t461, ptr %a1.first.addr.479
  %a1.last.addr.480 = getelementptr inbounds i32, ptr %a.bounds.slot.478, i32 1
  store i32 %t462, ptr %a1.last.addr.480
  %fat.data.481 = insertvalue {ptr, ptr} undef, ptr %slice.data.477, 0
  %fat.482 = insertvalue {ptr, ptr} %fat.data.481, ptr %a.bounds.slot.478, 1
  store {ptr, ptr} %fat.482, ptr %t483
  invoke void @sparrow__s3__signatures__sort_s2708223816(ptr %t483)
          to label %L576 unwind label %L453
L576:
  ; [sparrow-s3-signatures.adb:81:7]
  ; RETURN from Canonical_Headers
  ; apply Result (symbol)
  %t484 = load {ptr, ptr}, ptr %result_s12289
  %a.data.485 = extractvalue {ptr, ptr} %t484, 0
  %a.bounds.486 = extractvalue {ptr, ptr} %t484, 1
  %a1.first.addr.487 = getelementptr inbounds i32, ptr %a.bounds.486, i32 0
  %a1.first.488 = load i32, ptr %a1.first.addr.487
  %a1.last.addr.489 = getelementptr inbounds i32, ptr %a.bounds.486, i32 1
  %a1.last.490 = load i32, ptr %a1.last.addr.489
  %t491 = add i32 0, 1
  %t492 = load i32, ptr %last_s12290, !range !9
  %t493 = icmp slt i32 %t491, %a1.first.488
  %t494 = icmp sgt i32 %t491, %a1.last.490
  %t495 = or i1 %t493, %t494
  %t496 = icmp slt i32 %t492, %a1.first.488
  %t497 = or i1 %t495, %t496
  %t498 = icmp sgt i32 %t492, %a1.last.490
  %t499 = or i1 %t497, %t498
  %t500 = icmp sle i32 %t491, %t492
  %t501 = and i1 %t499, %t500
  br i1 %t501, label %L577, label %L578, !prof !0
L577:
  %t502 = ptrtoint ptr @__exc.constraint_error to i64
  %t503 = inttoptr i64 %t502 to ptr
  store ptr %t503, ptr @__current_exception  ; slice bound outside array
  %t504 = load ptr, ptr @__pending_detail
  store ptr %t504, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L578:
  %t505 = sub i32 %t491, %a1.first.488
  %slice.data.506 = getelementptr inbounds [24 x i8], ptr %a.data.485, i32 %t505  ; &A (slice'FIRST)
  %a1.first.addr.508 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 0
  store i32 %t491, ptr %a1.first.addr.508
  %a1.last.addr.509 = getelementptr inbounds i32, ptr %a.bounds.slot.507, i32 1
  store i32 %t492, ptr %a1.last.addr.509
  %fat.data.510 = insertvalue {ptr, ptr} undef, ptr %slice.data.506, 0
  %fat.511 = insertvalue {ptr, ptr} %fat.data.510, ptr %a.bounds.slot.507, 1
  %a.data.512 = extractvalue {ptr, ptr} %fat.511, 0
  %a.bounds.513 = extractvalue {ptr, ptr} %fat.511, 1
  %a1.first.addr.514 = getelementptr inbounds i32, ptr %a.bounds.513, i32 0
  %a1.first.515 = load i32, ptr %a1.first.addr.514
  %a1.last.addr.516 = getelementptr inbounds i32, ptr %a.bounds.513, i32 1
  %a1.last.517 = load i32, ptr %a1.last.addr.516
  %t518 = sext i32 %a1.first.515 to i64
  %t519 = sext i32 %a1.last.517 to i64
  %t520 = sub i64 %t519, %t518
  %t521 = add i64 %t520, 1
  %t522 = icmp sgt i64 %t518, %t519
  %t523 = select i1 %t522, i64 0, i64 %t521
  %t524 = mul i64 %t523, 24
  %a.block.bytes.525 = add i64 %t524, 8  ; bounds and elements together
  %a.bounds.526 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.525)
          to label %L579 unwind label %L453
L579:
  %a.data.527 = getelementptr i8, ptr %a.bounds.526, i64 8
  %a.bounds.528 = extractvalue {ptr, ptr} %fat.511, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.526, ptr %a.bounds.528, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.527, ptr %a.data.512, i64 %t524, i1 false)
  %t532 = icmp uge i64 0, %t523
  br i1 %t532, label %L583, label %L580, !prof !5  ; -> loop.exit / loop.init
L580:
  store i64 0, ptr %t531
  %iteration.mark.533 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L581
L581:
  %t534 = load i64, ptr %t531
  %t535 = mul i64 %t534, 24
  %t536 = getelementptr i8, ptr %a.data.527, i64 %t535
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t536)
          to label %L584 unwind label %L453
L584:
  br label %L582
L582:
  %t537 = add nuw i64 %t534, 1
  store i64 %t537, ptr %t531
  %t538 = icmp ult i64 %t537, %t523
  br i1 %t538, label %L581, label %L583
L583:
  %fat.data.539 = insertvalue {ptr, ptr} undef, ptr %a.data.527, 0
  %fat.540 = insertvalue {ptr, ptr} %fat.data.539, ptr %a.bounds.526, 1
  %t541 = call ptr @__ada_master_current()
  store ptr %t541, ptr %t542
  br label %L585
L587:
  %t543 = load ptr, ptr %t542
  call void @__ada_master_unwind(ptr %t543)
  br label %L586
L585:
  br label %L589
L589:
  %t544 = load i32, ptr %t5
  switch i32 %t544, label %L590 [ i32 1, label %L591 i32 2, label %L592 ]
L592:
  store i32 1, ptr %t5
  %t546 = load {ptr, ptr}, ptr %result_s12289
  %a.data.547 = extractvalue {ptr, ptr} %t546, 0
  %a.bounds.548 = extractvalue {ptr, ptr} %t546, 1
  %a1.first.addr.549 = getelementptr inbounds i32, ptr %a.bounds.548, i32 0
  %a1.first.550 = load i32, ptr %a1.first.addr.549
  %a1.last.addr.551 = getelementptr inbounds i32, ptr %a.bounds.548, i32 1
  %a1.last.552 = load i32, ptr %a1.last.addr.551
  %t553 = sext i32 %a1.first.550 to i64
  %t554 = sext i32 %a1.last.552 to i64
  %t555 = sub i64 %t554, %t553
  %t556 = add i64 %t555, 1
  %t557 = icmp sgt i64 %t553, %t554
  %t558 = select i1 %t557, i64 0, i64 %t556
  %t562 = sub i64 %t558, 1
  %t563 = icmp eq i64 %t558, 0
  br i1 %t563, label %L596, label %L593, !prof !5  ; -> loop.exit / loop.init
L593:
  store i64 %t562, ptr %t561
  %iteration.mark.564 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L594
L594:
  %t565 = load i64, ptr %t561
  %t566 = mul i64 %t565, 24
  %t567 = getelementptr i8, ptr %a.data.547, i64 %t566
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t567)
          to label %L597 unwind label %L588
L597:
  br label %L595
L595:
  %t568 = icmp eq i64 %t565, 0
  br i1 %t568, label %L596, label %L598  ; -> loop.exit / loop.inc
L598:
  %t569 = sub nuw i64 %t565, 1
  store i64 %t569, ptr %t561
  br label %L594
L596:
  br label %L589
L591:
  store i32 0, ptr %t5
  %t571 = load {ptr, ptr}, ptr %lines_s12288
  %a.data.572 = extractvalue {ptr, ptr} %t571, 0
  %a.bounds.573 = extractvalue {ptr, ptr} %t571, 1
  %a1.first.addr.574 = getelementptr inbounds i32, ptr %a.bounds.573, i32 0
  %a1.first.575 = load i32, ptr %a1.first.addr.574
  %a1.last.addr.576 = getelementptr inbounds i32, ptr %a.bounds.573, i32 1
  %a1.last.577 = load i32, ptr %a1.last.addr.576
  %t578 = sext i32 %a1.first.575 to i64
  %t579 = sext i32 %a1.last.577 to i64
  %t580 = sub i64 %t579, %t578
  %t581 = add i64 %t580, 1
  %t582 = icmp sgt i64 %t578, %t579
  %t583 = select i1 %t582, i64 0, i64 %t581
  %t587 = sub i64 %t583, 1
  %t588 = icmp eq i64 %t583, 0
  br i1 %t588, label %L602, label %L599, !prof !5  ; -> loop.exit / loop.init
L599:
  store i64 %t587, ptr %t586
  %iteration.mark.589 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L600
L600:
  %t590 = load i64, ptr %t586
  %t591 = mul i64 %t590, 24
  %t592 = getelementptr i8, ptr %a.data.572, i64 %t591
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t592)
          to label %L603 unwind label %L588
L603:
  br label %L601
L601:
  %t593 = icmp eq i64 %t590, 0
  br i1 %t593, label %L602, label %L604  ; -> loop.exit / loop.inc
L604:
  %t594 = sub nuw i64 %t590, 1
  store i64 %t594, ptr %t586
  br label %L600
L602:
  br label %L589
L588:
  %t595 = landingpad { ptr, i32 }
          cleanup
  br label %L587
L586:
  store i8 1, ptr @__finalize_failed
  br label %L589
L590:
  %t596 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t597 = icmp ne i8 %t596, 0
  br i1 %t597, label %L605, label %L606, !prof !0
L605:
  %t598 = ptrtoint ptr @__exc.program_error to i64
  %t599 = inttoptr i64 %t598 to ptr
  store ptr %t599, ptr @__current_exception  ; a Finalize propagated an exception
  %t600 = load ptr, ptr @__pending_detail
  store ptr %t600, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L452
L606:
  ret {ptr, ptr} %fat.540
L453:
  %t601 = landingpad { ptr, i32 }
          cleanup
  br label %L452
L451:
  %t602 = call i64 @__ada_current_exception()
  %t603 = load ptr, ptr @__reported_detail
  %t604 = call ptr @__ada_master_current()
  store ptr %t604, ptr %t605
  br label %L608
L610:
  %t606 = load ptr, ptr %t605
  call void @__ada_master_unwind(ptr %t606)
  br label %L609
L608:
  br label %L612
L612:
  %t607 = load i32, ptr %t5
  switch i32 %t607, label %L613 [ i32 1, label %L614 i32 2, label %L615 ]
L615:
  store i32 1, ptr %t5
  %t609 = load {ptr, ptr}, ptr %result_s12289
  %a.data.610 = extractvalue {ptr, ptr} %t609, 0
  %a.bounds.611 = extractvalue {ptr, ptr} %t609, 1
  %a1.first.addr.612 = getelementptr inbounds i32, ptr %a.bounds.611, i32 0
  %a1.first.613 = load i32, ptr %a1.first.addr.612
  %a1.last.addr.614 = getelementptr inbounds i32, ptr %a.bounds.611, i32 1
  %a1.last.615 = load i32, ptr %a1.last.addr.614
  %t616 = sext i32 %a1.first.613 to i64
  %t617 = sext i32 %a1.last.615 to i64
  %t618 = sub i64 %t617, %t616
  %t619 = add i64 %t618, 1
  %t620 = icmp sgt i64 %t616, %t617
  %t621 = select i1 %t620, i64 0, i64 %t619
  %t625 = sub i64 %t621, 1
  %t626 = icmp eq i64 %t621, 0
  br i1 %t626, label %L619, label %L616, !prof !5  ; -> loop.exit / loop.init
L616:
  store i64 %t625, ptr %t624
  %iteration.mark.627 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L617
L617:
  %t628 = load i64, ptr %t624
  %t629 = mul i64 %t628, 24
  %t630 = getelementptr i8, ptr %a.data.610, i64 %t629
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t630)
          to label %L620 unwind label %L611
L620:
  br label %L618
L618:
  %t631 = icmp eq i64 %t628, 0
  br i1 %t631, label %L619, label %L621  ; -> loop.exit / loop.inc
L621:
  %t632 = sub nuw i64 %t628, 1
  store i64 %t632, ptr %t624
  br label %L617
L619:
  br label %L612
L614:
  store i32 0, ptr %t5
  %t634 = load {ptr, ptr}, ptr %lines_s12288
  %a.data.635 = extractvalue {ptr, ptr} %t634, 0
  %a.bounds.636 = extractvalue {ptr, ptr} %t634, 1
  %a1.first.addr.637 = getelementptr inbounds i32, ptr %a.bounds.636, i32 0
  %a1.first.638 = load i32, ptr %a1.first.addr.637
  %a1.last.addr.639 = getelementptr inbounds i32, ptr %a.bounds.636, i32 1
  %a1.last.640 = load i32, ptr %a1.last.addr.639
  %t641 = sext i32 %a1.first.638 to i64
  %t642 = sext i32 %a1.last.640 to i64
  %t643 = sub i64 %t642, %t641
  %t644 = add i64 %t643, 1
  %t645 = icmp sgt i64 %t641, %t642
  %t646 = select i1 %t645, i64 0, i64 %t644
  %t650 = sub i64 %t646, 1
  %t651 = icmp eq i64 %t646, 0
  br i1 %t651, label %L625, label %L622, !prof !5  ; -> loop.exit / loop.init
L622:
  store i64 %t650, ptr %t649
  %iteration.mark.652 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L623
L623:
  %t653 = load i64, ptr %t649
  %t654 = mul i64 %t653, 24
  %t655 = getelementptr i8, ptr %a.data.635, i64 %t654
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t655)
          to label %L626 unwind label %L611
L626:
  br label %L624
L624:
  %t656 = icmp eq i64 %t653, 0
  br i1 %t656, label %L625, label %L627  ; -> loop.exit / loop.inc
L627:
  %t657 = sub nuw i64 %t653, 1
  store i64 %t657, ptr %t649
  br label %L623
L625:
  br label %L612
L611:
  %t658 = landingpad { ptr, i32 }
          cleanup
  br label %L610
L609:
  store i8 1, ptr @__finalize_failed
  br label %L612
L613:
  %t659 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t660 = icmp ne i8 %t659, 0
  br i1 %t660, label %L628, label %L629, !prof !0
L628:
  br label %L630
L630:
  %t661 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t661)  ; a Finalize propagated an exception
  unreachable
L629:
  store ptr %t603, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t602)  ; propagates after finalization
  unreachable
L607:
  %t662 = call ptr @__ada_master_current()
  store ptr %t662, ptr %t663
  br label %L631
L633:
  %t664 = load ptr, ptr %t663
  call void @__ada_master_unwind(ptr %t664)
  br label %L632
L631:
  br label %L635
L635:
  %t665 = load i32, ptr %t5
  switch i32 %t665, label %L636 [ i32 1, label %L637 i32 2, label %L638 ]
L638:
  store i32 1, ptr %t5
  %t667 = load {ptr, ptr}, ptr %result_s12289
  %a.data.668 = extractvalue {ptr, ptr} %t667, 0
  %a.bounds.669 = extractvalue {ptr, ptr} %t667, 1
  %a1.first.addr.670 = getelementptr inbounds i32, ptr %a.bounds.669, i32 0
  %a1.first.671 = load i32, ptr %a1.first.addr.670
  %a1.last.addr.672 = getelementptr inbounds i32, ptr %a.bounds.669, i32 1
  %a1.last.673 = load i32, ptr %a1.last.addr.672
  %t674 = sext i32 %a1.first.671 to i64
  %t675 = sext i32 %a1.last.673 to i64
  %t676 = sub i64 %t675, %t674
  %t677 = add i64 %t676, 1
  %t678 = icmp sgt i64 %t674, %t675
  %t679 = select i1 %t678, i64 0, i64 %t677
  %t683 = sub i64 %t679, 1
  %t684 = icmp eq i64 %t679, 0
  br i1 %t684, label %L642, label %L639, !prof !5  ; -> loop.exit / loop.init
L639:
  store i64 %t683, ptr %t682
  %iteration.mark.685 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L640
L640:
  %t686 = load i64, ptr %t682
  %t687 = mul i64 %t686, 24
  %t688 = getelementptr i8, ptr %a.data.668, i64 %t687
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t688)
          to label %L643 unwind label %L634
L643:
  br label %L641
L641:
  %t689 = icmp eq i64 %t686, 0
  br i1 %t689, label %L642, label %L644  ; -> loop.exit / loop.inc
L644:
  %t690 = sub nuw i64 %t686, 1
  store i64 %t690, ptr %t682
  br label %L640
L642:
  br label %L635
L637:
  store i32 0, ptr %t5
  %t692 = load {ptr, ptr}, ptr %lines_s12288
  %a.data.693 = extractvalue {ptr, ptr} %t692, 0
  %a.bounds.694 = extractvalue {ptr, ptr} %t692, 1
  %a1.first.addr.695 = getelementptr inbounds i32, ptr %a.bounds.694, i32 0
  %a1.first.696 = load i32, ptr %a1.first.addr.695
  %a1.last.addr.697 = getelementptr inbounds i32, ptr %a.bounds.694, i32 1
  %a1.last.698 = load i32, ptr %a1.last.addr.697
  %t699 = sext i32 %a1.first.696 to i64
  %t700 = sext i32 %a1.last.698 to i64
  %t701 = sub i64 %t700, %t699
  %t702 = add i64 %t701, 1
  %t703 = icmp sgt i64 %t699, %t700
  %t704 = select i1 %t703, i64 0, i64 %t702
  %t708 = sub i64 %t704, 1
  %t709 = icmp eq i64 %t704, 0
  br i1 %t709, label %L648, label %L645, !prof !5  ; -> loop.exit / loop.init
L645:
  store i64 %t708, ptr %t707
  %iteration.mark.710 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L646
L646:
  %t711 = load i64, ptr %t707
  %t712 = mul i64 %t711, 24
  %t713 = getelementptr i8, ptr %a.data.693, i64 %t712
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t713)
          to label %L649 unwind label %L634
L649:
  br label %L647
L647:
  %t714 = icmp eq i64 %t711, 0
  br i1 %t714, label %L648, label %L650  ; -> loop.exit / loop.inc
L650:
  %t715 = sub nuw i64 %t711, 1
  store i64 %t715, ptr %t707
  br label %L646
L648:
  br label %L635
L634:
  %t716 = landingpad { ptr, i32 }
          cleanup
  br label %L633
L632:
  store i8 1, ptr @__finalize_failed
  br label %L635
L636:
  %t717 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t718 = icmp ne i8 %t717, 0
  br i1 %t718, label %L651, label %L652, !prof !0
L651:
  br label %L630  ; a Finalize propagated an exception
L652:
  br label %L630  ; missing return
}


; ============================================================
; FUNCTION Signed_Headers
  ; [sparrow-s3-signatures.adb:84:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__signed_headers_s2511072277({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %headers_s12295 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %result_s12296 = alloca [24 x i8], align 8  ; record type
  %t27 = alloca i32  ; finalization cursor
  %t29 = alloca ptr
  %line__component_s12297 = alloca ptr  ; the component this iteration names
  %t31 = alloca i64  ; which component the iteration is at
  %ss.mark = alloca { ptr, i64, i64 }
  %t48 = alloca ptr  ; anonymous object
  store ptr null, ptr %t48
  %t49 = alloca i64  ; anonymous element count
  %ss.mark.66 = alloca { ptr, i64, i64 }
  %t116 = alloca ptr
  %t124 = alloca i64  ; element index
  %t142 = alloca ptr
  %t150 = alloca i64  ; element index
  %t187 = alloca ptr
  %t202 = alloca ptr
  %t212 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L654, label %L653, !prof !1  ; stack extent probe
L653:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L654
L654:
  store {ptr, ptr} %p0, ptr %headers_s12295
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L655
L657:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L656
L655:
  ; [sparrow-s3-signatures.adb:85:7]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12296, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12296, i64 0
  %t11 = inttoptr i64 0 to ptr
  %t12 = getelementptr i8, ptr %t10, i64 4  ; Data default
  %t14 = icmp eq ptr %t11, null
  br i1 %t14, label %L660, label %L659
L659:
  %t15 = load {ptr, ptr}, ptr %t11
  br label %L661
L660:
  br label %L661
L661:
  %t13 = phi {ptr, ptr} [ %t15, %L659 ], [ zeroinitializer, %L660 ]
  store {ptr, ptr} %t13, ptr %t12
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L663, label %L662, !prof !1
L662:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  %t23 = inttoptr i64 %t22 to ptr
  store ptr %t23, ptr @__current_exception  ; bound check
  %t24 = load ptr, ptr @__pending_detail
  store ptr %t24, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L657
L663:
  %t25 = getelementptr i8, ptr %t10, i64 20  ; Last default
  store i32 %t16, ptr %t25
  invoke void @sparrow__strings__str_unbound.initialize(ptr %result_s12296)
          to label %L664 unwind label %L658
L664:
  store i32 1, ptr %t5
  store i32 0, ptr %t27
  %t28 = call ptr @__ada_master_current()
  store ptr %t28, ptr %t29
  br label %L665
L667:
  %t30 = load ptr, ptr %t29
  call void @__ada_master_unwind(ptr %t30)
  br label %L666
L665:
  ; [sparrow-s3-signatures.adb:87:7]
  ; FOR Line OF  ... LOOP
  ; -- where the component Line names lives
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; -- the array, evaluated once
  ; apply Canonical_Headers (function)
  %t34 = load {ptr, ptr}, ptr %headers_s12295
  %t35 = invoke {ptr, ptr} @sparrow__s3__signatures__canonical_headers_s4293091720({ptr, ptr} %t34)
          to label %L669 unwind label %L668
L669:
  %a.bounds = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = sext i32 %a1.first to i64
  %t42 = sext i32 %a1.last to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %a.data = extractvalue {ptr, ptr} %t35, 0
  store ptr %a.data, ptr %t48
  store i64 %t46, ptr %t49
  store i32 1, ptr %t27
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %Line.last = sub i64 %t59, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Line.none = icmp sle i64 %t59, 0
  br i1 %Line.none, label %L673, label %L670, !prof !5  ; -> loop.exit / loop.init
L670:
  store i64 0, ptr %t31
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L671
L671:
  %t64 = load i64, ptr %t31
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data, i64 %t64  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %line__component_s12297  ; the component this iteration names
  %ss.mark.entry.67 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.67, ptr %ss.mark.66
  ; [sparrow-s3-signatures.adb:88:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t69 = invoke i32 @sparrow__strings__length_s4131204560(ptr %result_s12296)
          to label %L675 unwind label %L668
L675:
  %t70 = add i32 0, 0
  %t71 = icmp sgt i32 %t69, %t70
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L676, label %L677  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L676:
  ; [sparrow-s3-signatures.adb:89:13]
  ; CALL Append
  ; apply Append (procedure)
  %t75 = add i8 0, 59
  %t78 = zext i8 %t75 to i32
  %t79 = icmp sge i32 %t78, 0
  %t80 = icmp sle i32 %t78, 255
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L679, label %L678, !prof !1
L678:
  %t82 = ptrtoint ptr @__exc.constraint_error to i64
  %t83 = inttoptr i64 %t82 to ptr
  store ptr %t83, ptr @__current_exception  ; bound check
  %t84 = load ptr, ptr @__pending_detail
  store ptr %t84, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L667
L679:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12296, i8 %t75)
          to label %L680 unwind label %L668
L680:
  br label %L674
L677:
  br label %L674
  ; -- END IF
L674:
  ; [sparrow-s3-signatures.adb:91:10]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Head (function)
  ; apply To_Str (function)
  %t86 = load ptr, ptr %line__component_s12297  ; renamed address
  %t87 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %t86)
          to label %L681 unwind label %L668
L681:
  ; apply Index (function)
  %t88 = load ptr, ptr %line__component_s12297  ; renamed address
  %t89 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t89, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd6, 1
  %t92 = add i32 0, 1
  %t93 = invoke i32 @sparrow__strings__index_s3788277989(ptr %t88, {ptr, ptr} %fat, i32 %t92)
          to label %L682 unwind label %L668
L682:
  %t94 = add i32 0, 1
  %t96 = sub nsw i32 %t93, %t94  ; wrapping here is erroneous or impossible
  %t97 = add i8 0, 32
  %t100 = zext i8 %t97 to i32
  %t101 = icmp sge i32 %t100, 0
  %t102 = icmp sle i32 %t100, 255
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L684, label %L683, !prof !1
L683:
  %t104 = ptrtoint ptr @__exc.constraint_error to i64
  %t105 = inttoptr i64 %t104 to ptr
  store ptr %t105, ptr @__current_exception  ; bound check
  %t106 = load ptr, ptr @__pending_detail
  store ptr %t106, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L667
L684:
  %t107 = invoke {ptr, ptr} @sparrow__strings__head_s2408407475({ptr, ptr} %t87, i32 %t96, i8 %t97)
          to label %L685 unwind label %L668
L685:
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12296, {ptr, ptr} %t107)
          to label %L686 unwind label %L668
L686:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.66
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L672
L672:
  %t109 = icmp eq i64 %t64, %Line.last
  br i1 %t109, label %L673, label %L687  ; -> loop.exit / loop.inc
L687:
  %t110 = add nsw i64 %t64, 1
  store i64 %t110, ptr %t31
  br label %L671
L673:
  %ss.mark.held.111 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.111)  ; secondary stack master left
  br label %L688
L668:
  %t112 = landingpad { ptr, i32 }
          cleanup
  br label %L667
L666:
  %t113 = call i64 @__ada_current_exception()
  %t114 = load ptr, ptr @__reported_detail
  %t115 = call ptr @__ada_master_current()
  store ptr %t115, ptr %t116
  br label %L689
L691:
  %t117 = load ptr, ptr %t116
  call void @__ada_master_unwind(ptr %t117)
  br label %L690
L689:
  br label %L693
L693:
  %t118 = load i32, ptr %t27
  switch i32 %t118, label %L694 [ i32 1, label %L695 ]
L695:
  store i32 0, ptr %t27
  %t119 = load ptr, ptr %t48
  %t120 = icmp ne ptr %t119, null
  br i1 %t120, label %L696, label %L693
L696:
  store ptr null, ptr %t48
  %t121 = load i64, ptr %t49
  %t125 = sub i64 %t121, 1
  %t126 = icmp eq i64 %t121, 0
  br i1 %t126, label %L700, label %L697, !prof !5  ; -> loop.exit / loop.init
L697:
  store i64 %t125, ptr %t124
  %iteration.mark.127 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L698
L698:
  %t128 = load i64, ptr %t124
  %t129 = mul i64 %t128, 24
  %t130 = getelementptr i8, ptr %t119, i64 %t129
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t130)
          to label %L701 unwind label %L692
L701:
  br label %L699
L699:
  %t131 = icmp eq i64 %t128, 0
  br i1 %t131, label %L700, label %L702  ; -> loop.exit / loop.inc
L702:
  %t132 = sub nuw i64 %t128, 1
  store i64 %t132, ptr %t124
  br label %L698
L700:
  br label %L693
L692:
  %t133 = landingpad { ptr, i32 }
          cleanup
  br label %L691
L690:
  store i8 1, ptr @__finalize_failed
  br label %L693
L694:
  %t134 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t135 = icmp ne i8 %t134, 0
  br i1 %t135, label %L703, label %L704, !prof !0
L703:
  %t136 = ptrtoint ptr @__exc.program_error to i64
  %t137 = inttoptr i64 %t136 to ptr
  store ptr %t137, ptr @__current_exception  ; a Finalize propagated an exception
  %t138 = load ptr, ptr @__pending_detail
  store ptr %t138, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L657
L704:
  store ptr %t114, ptr @__pending_detail  ; its message goes on too
  %t139 = inttoptr i64 %t113 to ptr
  store ptr %t139, ptr @__current_exception  ; propagates after finalization
  %t140 = load ptr, ptr @__pending_detail
  store ptr %t140, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L657
L688:
  %t141 = call ptr @__ada_master_current()
  store ptr %t141, ptr %t142
  br label %L705
L707:
  %t143 = load ptr, ptr %t142
  call void @__ada_master_unwind(ptr %t143)
  br label %L706
L705:
  br label %L709
L709:
  %t144 = load i32, ptr %t27
  switch i32 %t144, label %L710 [ i32 1, label %L711 ]
L711:
  store i32 0, ptr %t27
  %t145 = load ptr, ptr %t48
  %t146 = icmp ne ptr %t145, null
  br i1 %t146, label %L712, label %L709
L712:
  store ptr null, ptr %t48
  %t147 = load i64, ptr %t49
  %t151 = sub i64 %t147, 1
  %t152 = icmp eq i64 %t147, 0
  br i1 %t152, label %L716, label %L713, !prof !5  ; -> loop.exit / loop.init
L713:
  store i64 %t151, ptr %t150
  %iteration.mark.153 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L714
L714:
  %t154 = load i64, ptr %t150
  %t155 = mul i64 %t154, 24
  %t156 = getelementptr i8, ptr %t145, i64 %t155
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t156)
          to label %L717 unwind label %L708
L717:
  br label %L715
L715:
  %t157 = icmp eq i64 %t154, 0
  br i1 %t157, label %L716, label %L718  ; -> loop.exit / loop.inc
L718:
  %t158 = sub nuw i64 %t154, 1
  store i64 %t158, ptr %t150
  br label %L714
L716:
  br label %L709
L708:
  %t159 = landingpad { ptr, i32 }
          cleanup
  br label %L707
L706:
  store i8 1, ptr @__finalize_failed
  br label %L709
L710:
  %t160 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L719, label %L720, !prof !0
L719:
  %t162 = ptrtoint ptr @__exc.program_error to i64
  %t163 = inttoptr i64 %t162 to ptr
  store ptr %t163, ptr @__current_exception  ; a Finalize propagated an exception
  %t164 = load ptr, ptr @__pending_detail
  store ptr %t164, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L657
L720:
  ; [sparrow-s3-signatures.adb:93:7]
  ; RETURN from Signed_Headers
  ; apply To_Str (function)
  %t166 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12296)
          to label %L721 unwind label %L658
L721:
  %a.data.167 = extractvalue {ptr, ptr} %t166, 0
  %a.bounds.168 = extractvalue {ptr, ptr} %t166, 1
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
  %t179 = mul i64 %t178, 1
  %a.block.bytes = add i64 %t179, 8  ; bounds and elements together
  %a.bounds.181 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L722 unwind label %L658
L722:
  %a.data.182 = getelementptr i8, ptr %a.bounds.181, i64 8
  %a.bounds.183 = extractvalue {ptr, ptr} %t166, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.181, ptr %a.bounds.183, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.182, ptr %a.data.167, i64 %t179, i1 false)
  %fat.data.184 = insertvalue {ptr, ptr} undef, ptr %a.data.182, 0
  %fat.185 = insertvalue {ptr, ptr} %fat.data.184, ptr %a.bounds.181, 1
  %t186 = call ptr @__ada_master_current()
  store ptr %t186, ptr %t187
  br label %L723
L725:
  %t188 = load ptr, ptr %t187
  call void @__ada_master_unwind(ptr %t188)
  br label %L724
L723:
  br label %L727
L727:
  %t189 = load i32, ptr %t5
  switch i32 %t189, label %L728 [ i32 1, label %L729 ]
L729:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12296)
          to label %L730 unwind label %L726
L730:
  br label %L727
L726:
  %t192 = landingpad { ptr, i32 }
          cleanup
  br label %L725
L724:
  store i8 1, ptr @__finalize_failed
  br label %L727
L728:
  %t193 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L731, label %L732, !prof !0
L731:
  %t195 = ptrtoint ptr @__exc.program_error to i64
  %t196 = inttoptr i64 %t195 to ptr
  store ptr %t196, ptr @__current_exception  ; a Finalize propagated an exception
  %t197 = load ptr, ptr @__pending_detail
  store ptr %t197, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L657
L732:
  ret {ptr, ptr} %fat.185
L658:
  %t198 = landingpad { ptr, i32 }
          cleanup
  br label %L657
L656:
  %t199 = call i64 @__ada_current_exception()
  %t200 = load ptr, ptr @__reported_detail
  %t201 = call ptr @__ada_master_current()
  store ptr %t201, ptr %t202
  br label %L734
L736:
  %t203 = load ptr, ptr %t202
  call void @__ada_master_unwind(ptr %t203)
  br label %L735
L734:
  br label %L738
L738:
  %t204 = load i32, ptr %t5
  switch i32 %t204, label %L739 [ i32 1, label %L740 ]
L740:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12296)
          to label %L741 unwind label %L737
L741:
  br label %L738
L737:
  %t207 = landingpad { ptr, i32 }
          cleanup
  br label %L736
L735:
  store i8 1, ptr @__finalize_failed
  br label %L738
L739:
  %t208 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t209 = icmp ne i8 %t208, 0
  br i1 %t209, label %L742, label %L743, !prof !0
L742:
  br label %L744
L744:
  %t210 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t210)  ; a Finalize propagated an exception
  unreachable
L743:
  store ptr %t200, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t199)  ; propagates after finalization
  unreachable
L733:
  %t211 = call ptr @__ada_master_current()
  store ptr %t211, ptr %t212
  br label %L745
L747:
  %t213 = load ptr, ptr %t212
  call void @__ada_master_unwind(ptr %t213)
  br label %L746
L745:
  br label %L749
L749:
  %t214 = load i32, ptr %t5
  switch i32 %t214, label %L750 [ i32 1, label %L751 ]
L751:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12296)
          to label %L752 unwind label %L748
L752:
  br label %L749
L748:
  %t217 = landingpad { ptr, i32 }
          cleanup
  br label %L747
L746:
  store i8 1, ptr @__finalize_failed
  br label %L749
L750:
  %t218 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t219 = icmp ne i8 %t218, 0
  br i1 %t219, label %L753, label %L754, !prof !0
L753:
  br label %L744  ; a Finalize propagated an exception
L754:
  br label %L744  ; missing return
}


; ============================================================
; FUNCTION Canonical_Request
  ; [sparrow-s3-signatures.adb:96:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__canonical_request_s3907317785({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) personality ptr @__ada_personality {
entry:
  %method_s12299 = alloca {ptr, ptr}
  %path_s12300 = alloca {ptr, ptr}
  %query_s12301 = alloca {ptr, ptr}
  %headers_s12302 = alloca {ptr, ptr}
  %payload_hash_s12303 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t9 = alloca i32  ; finalization cursor
  %t11 = alloca ptr
  %result_s12304 = alloca [24 x i8], align 8  ; record type
  %t24 = alloca i8
  %t39 = alloca i8
  %t108 = alloca ptr  ; anonymous object
  store ptr null, ptr %t108
  %t143 = alloca i1  ; whether the elements agree
  %ss.mark = alloca { ptr, i64, i64 }
  %t153 = alloca i32  ; finalization cursor
  %t155 = alloca ptr
  %t157 = alloca i32  ; finalization cursor
  %t159 = alloca ptr
  %pairs_s12305 = alloca {ptr, ptr}
  %t185 = alloca ptr  ; anonymous object
  store ptr null, ptr %t185
  %t186 = alloca i64  ; anonymous element count
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t225 = alloca i64  ; element index
  %t237 = alloca ptr
  %t245 = alloca i64  ; element index
  %t263 = alloca ptr
  %t271 = alloca i64  ; element index
  %each_s12306 = alloca i32  ; loop parameter
  %index_s12307 = alloca i32  ; loop parameter
  %t389 = alloca ptr
  %t408 = alloca i64  ; element index
  %t426 = alloca ptr
  %t445 = alloca i64  ; element index
  %t472 = alloca i32  ; finalization cursor
  %t474 = alloca ptr
  %line__component_s12308 = alloca ptr  ; the component this iteration names
  %t476 = alloca i64  ; which component the iteration is at
  %ss.mark.477 = alloca { ptr, i64, i64 }
  %t493 = alloca ptr  ; anonymous object
  store ptr null, ptr %t493
  %t494 = alloca i64  ; anonymous element count
  %t531 = alloca ptr
  %t539 = alloca i64  ; element index
  %t557 = alloca ptr
  %t565 = alloca i64  ; element index
  %t586 = alloca i8
  %t601 = alloca i8
  %t690 = alloca ptr
  %t705 = alloca ptr
  %t715 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L756, label %L755, !prof !1  ; stack extent probe
L755:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L756
L756:
  store {ptr, ptr} %p0, ptr %method_s12299
  store {ptr, ptr} %p1, ptr %path_s12300
  store {ptr, ptr} %p2, ptr %query_s12301
  store {ptr, ptr} %p3, ptr %headers_s12302
  store {ptr, ptr} %p4, ptr %payload_hash_s12303
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L757
L759:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L758
L757:
  store i32 0, ptr %t9
  %t10 = call ptr @__ada_master_current()
  store ptr %t10, ptr %t11
  br label %L761
L763:
  %t12 = load ptr, ptr %t11
  call void @__ada_master_unwind(ptr %t12)
  br label %L762
L761:
  ; [sparrow-s3-signatures.adb:103:7]
  ; VAR Result : ptr
  ; apply To_Str_Unbound (function)
  %t14 = load {ptr, ptr}, ptr %method_s12299
  %t16 = load {ptr, ptr}, ptr %path_s12300
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t14, 0
  store i8 10, ptr %t24
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %a.bounds.27 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  %a1.last.addr.30 = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last.31 = load i32, ptr %a1.last.addr.30
  %a.data.32 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.33 = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first.35 = load i32, ptr %a1.first.addr.34
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %a.data.38 = extractvalue {ptr, ptr} %t16, 0
  store i8 10, ptr %t39
  %fat.data.40 = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat.41 = insertvalue {ptr, ptr} %fat.data.40, ptr @.bnd8, 1
  %a.bounds.42 = extractvalue {ptr, ptr} %fat.41, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %a.data.47 = extractvalue {ptr, ptr} %fat.41, 0
  %t48 = sext i32 %a1.first to i64
  %t49 = sext i32 %a1.last to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = sext i32 %a1.first.29 to i64
  %t55 = sext i32 %a1.last.31 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = add i64 %t53, %t59
  %t61 = sext i32 %a1.first.35 to i64
  %t62 = sext i32 %a1.last.37 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = add i64 %t60, %t66
  %t68 = sext i32 %a1.first.44 to i64
  %t69 = sext i32 %a1.last.46 to i64
  %t70 = sub i64 %t69, %t68
  %t71 = add i64 %t70, 1
  %t72 = icmp sgt i64 %t68, %t69
  %t73 = select i1 %t72, i64 0, i64 %t71
  %t74 = add i64 %t67, %t73
  %t75 = icmp eq i64 %t53, 0
  %t76 = select i1 %t75, i32 %a1.first.29, i32 %a1.first  ; result low (null-left → right's low)
  %t77 = icmp eq i64 %t60, 0
  %t78 = select i1 %t77, i32 %a1.first.35, i32 %t76  ; result low (null-left → right's low)
  %t79 = icmp eq i64 %t67, 0
  %t80 = select i1 %t79, i32 %a1.first.44, i32 %t78  ; result low (null-left → right's low)
  %t81 = sext i32 %t80 to i64
  %t82 = add i64 %t81, %t74
  %t83 = sub i64 %t82, 1  ; low + total_len - 1
  %t84 = sext i32 %a1.last.46 to i64
  %t85 = select i1 %t79, i64 %t84, i64 %t83  ; result high (null-left → right's high)
  %t86 = icmp ne i64 %t74, 0
  %t88 = sext i32 2147483647 to i64
  %t89 = icmp sgt i64 %t85, %t88
  %t90 = and i1 %t89, %t86  ; upper-bound check (non-null result)
  br i1 %t90, label %L765, label %L766, !prof !0
L765:
  %t91 = ptrtoint ptr @__exc.constraint_error to i64
  %t92 = inttoptr i64 %t91 to ptr
  store ptr %t92, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t93 = load ptr, ptr @__pending_detail
  store ptr %t93, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L763
L766:
  %a.block.bytes = add i64 %t74, 8  ; bounds and elements together
  %a.bounds.95 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
          to label %L767 unwind label %L764
L767:
  %a.data.96 = getelementptr i8, ptr %a.bounds.95, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.96, ptr %a.data, i64 %t53, i1 false)
  %t97 = getelementptr i8, ptr %a.data.96, i64 %t53
  call void @llvm.memcpy.p0.p0.i64(ptr %t97, ptr %a.data.32, i64 %t59, i1 false)
  %t98 = add i64 %t53, %t59  ; past operand 2
  %t99 = getelementptr i8, ptr %a.data.96, i64 %t98
  call void @llvm.memcpy.p0.p0.i64(ptr %t99, ptr %a.data.38, i64 %t66, i1 false)
  %t100 = add i64 %t98, %t66  ; past operand 3
  %t101 = getelementptr i8, ptr %a.data.96, i64 %t100
  call void @llvm.memcpy.p0.p0.i64(ptr %t101, ptr %a.data.47, i64 %t73, i1 false)
  %t102 = trunc i64 %t85 to i32
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.95, i32 0
  store i32 %t80, ptr %a1.first.addr.103
  %a1.last.addr.104 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  store i32 %t102, ptr %a1.last.addr.104
  %fat.data.105 = insertvalue {ptr, ptr} undef, ptr %a.data.96, 0
  %fat.106 = insertvalue {ptr, ptr} %fat.data.105, ptr %a.bounds.95, 1
  %t107 = invoke ptr @sparrow__strings__to_str_unbound_s3064125571({ptr, ptr} %fat.106)
          to label %L768 unwind label %L764
L768:
  store ptr %t107, ptr %t108
  store i32 1, ptr %t9
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12304, ptr %t107, i64 24, i1 false)
  store ptr null, ptr %t108
  store i32 0, ptr %t9
  store i32 1, ptr %t5
  br label %L769
L764:
  %t110 = landingpad { ptr, i32 }
          cleanup
  br label %L763
L762:
  br label %L759  ; reraise into the enclosing frame
L769:
  ; [sparrow-s3-signatures.adb:105:7]
  ; IF statement
  ; -- evaluate condition
  %t111 = load {ptr, ptr}, ptr %query_s12301
  %t112 = getelementptr [0 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.113 = insertvalue {ptr, ptr} undef, ptr %t112, 0
  %fat.114 = insertvalue {ptr, ptr} %fat.data.113, ptr @.bnd9, 1
  %a.bounds.115 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %a1.last.addr.118 = getelementptr inbounds i32, ptr %a.bounds.115, i32 1
  %a1.last.119 = load i32, ptr %a1.last.addr.118
  %t120 = sext i32 %a1.first.117 to i64
  %t121 = sext i32 %a1.last.119 to i64
  %t122 = sub i64 %t121, %t120
  %t123 = add i64 %t122, 1
  %t124 = icmp sgt i64 %t120, %t121
  %t125 = select i1 %t124, i64 0, i64 %t123
  %a.bounds.126 = extractvalue {ptr, ptr} %fat.114, 1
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
  %t137 = icmp eq i64 %t125, %t136
  %a.data.138 = extractvalue {ptr, ptr} %t111, 0
  %a.data.139 = extractvalue {ptr, ptr} %fat.114, 0
  %t140 = icmp eq i64 %t125, 0
  %t141 = icmp eq i64 %t136, 0
  %t142 = and i1 %t140, %t141
  store i1 %t137, ptr %t143
  br i1 %t137, label %L771, label %L772
L771:
  %t144 = invoke i32 @memcmp (ptr %a.data.138, ptr %a.data.139, i64 %t125)
          to label %L773 unwind label %L760
L773:
  %t145 = icmp eq i32 %t144, 0
  store i1 %t145, ptr %t143
  br label %L772
L772:
  %t146 = load i1, ptr %t143
  %t147 = or i1 %t142, %t146
  %t148 = xor i1 %t147, 1
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L774, label %L775  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L774:
  ; [sparrow-s3-signatures.adb:106:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i32 0, ptr %t153
  %t154 = call ptr @__ada_master_current()
  store ptr %t154, ptr %t155
  br label %L776
L778:
  %t156 = load ptr, ptr %t155
  call void @__ada_master_unwind(ptr %t156)
  br label %L777
L776:
  store i32 0, ptr %t157
  %t158 = call ptr @__ada_master_current()
  store ptr %t158, ptr %t159
  br label %L780
L782:
  %t160 = load ptr, ptr %t159
  call void @__ada_master_unwind(ptr %t160)
  br label %L781
L780:
  ; [sparrow-s3-signatures.adb:107:13]
  ; VAR Pairs : {ptr, ptr}
  ; apply Split (function)
  %t161 = load {ptr, ptr}, ptr %query_s12301
  %t162 = add i8 0, 38
  %t165 = zext i8 %t162 to i32
  %t166 = icmp sge i32 %t165, 0
  %t167 = icmp sle i32 %t165, 255
  %t168 = and i1 %t166, %t167
  br i1 %t168, label %L785, label %L784, !prof !1
L784:
  %t169 = ptrtoint ptr @__exc.constraint_error to i64
  %t170 = inttoptr i64 %t169 to ptr
  store ptr %t170, ptr @__current_exception  ; bound check
  %t171 = load ptr, ptr @__pending_detail
  store ptr %t171, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L782
L785:
  %t172 = invoke {ptr, ptr} @sparrow__s3__signatures__split_s2816586381({ptr, ptr} %t161, i8 %t162)
          to label %L786 unwind label %L783
L786:
  %a.bounds.173 = extractvalue {ptr, ptr} %t172, 1
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.175 = load i32, ptr %a1.first.addr.174
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.177 = load i32, ptr %a1.last.addr.176
  %t178 = sext i32 %a1.first.175 to i64
  %t179 = sext i32 %a1.last.177 to i64
  %t180 = sub i64 %t179, %t178
  %t181 = add i64 %t180, 1
  %t182 = icmp sgt i64 %t178, %t179
  %t183 = select i1 %t182, i64 0, i64 %t181
  %a.data.184 = extractvalue {ptr, ptr} %t172, 0
  store ptr %a.data.184, ptr %t185
  store i64 %t183, ptr %t186
  store i32 1, ptr %t157
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.173, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = sext i32 %a1.first.188 to i64
  %t192 = sext i32 %a1.last.190 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %t197 = mul i64 %t196, 24  ; * element size
  %t198 = mul i64 %t196, 24  ; * element size
  %stack.now.199 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.200 = ptrtoint ptr %stack.now.199 to i64
  %frame.reaches = sub i64 %stack.now.addr.200, %t198  ; where this frame reaches
  %stack.floor.202 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.203 = icmp ugt i64 %frame.reaches, %stack.floor.202
  br i1 %stack.fits.203, label %L788, label %L787, !prof !1  ; stack extent probe
L787:
  invoke void @__ada_stack_check(i64 %t198)  ; storage exhaustion check
          to label %L789 unwind label %L783
L789:
  br label %L788
L788:
  %t204 = alloca i8, i64 %t198, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t204)
  call void @llvm.memcpy.p0.p0.i64(ptr %t204, ptr %a.data.184, i64 %t197, i1 false)
  %a1.first.addr.206 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.188, ptr %a1.first.addr.206
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.190, ptr %a1.last.addr.207
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t204, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.209, ptr %pairs_s12305
  %t210 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.211 = extractvalue {ptr, ptr} %t210, 0
  %a.bounds.212 = extractvalue {ptr, ptr} %t210, 1
  %a1.first.addr.213 = getelementptr inbounds i32, ptr %a.bounds.212, i32 0
  %a1.first.214 = load i32, ptr %a1.first.addr.213
  %a1.last.addr.215 = getelementptr inbounds i32, ptr %a.bounds.212, i32 1
  %a1.last.216 = load i32, ptr %a1.last.addr.215
  %t217 = sext i32 %a1.first.214 to i64
  %t218 = sext i32 %a1.last.216 to i64
  %t219 = sub i64 %t218, %t217
  %t220 = add i64 %t219, 1
  %t221 = icmp sgt i64 %t217, %t218
  %t222 = select i1 %t221, i64 0, i64 %t220
  %t226 = icmp uge i64 0, %t222
  br i1 %t226, label %L793, label %L790, !prof !5  ; -> loop.exit / loop.init
L790:
  store i64 0, ptr %t225
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L791
L791:
  %t228 = load i64, ptr %t225
  %t229 = mul i64 %t228, 24
  %t230 = getelementptr i8, ptr %a.data.211, i64 %t229
  invoke void @sparrow__strings__str_unbound.adjust(ptr %t230)
          to label %L794 unwind label %L783
L794:
  br label %L792
L792:
  %t231 = add nuw i64 %t228, 1
  store i64 %t231, ptr %t225
  %t232 = icmp ult i64 %t231, %t222
  br i1 %t232, label %L791, label %L793
L793:
  store i32 1, ptr %t153
  br label %L795
L783:
  %t233 = landingpad { ptr, i32 }
          cleanup
  br label %L782
L781:
  %t234 = call i64 @__ada_current_exception()
  %t235 = load ptr, ptr @__reported_detail
  %t236 = call ptr @__ada_master_current()
  store ptr %t236, ptr %t237
  br label %L796
L798:
  %t238 = load ptr, ptr %t237
  call void @__ada_master_unwind(ptr %t238)
  br label %L797
L796:
  br label %L800
L800:
  %t239 = load i32, ptr %t157
  switch i32 %t239, label %L801 [ i32 1, label %L802 ]
L802:
  store i32 0, ptr %t157
  %t240 = load ptr, ptr %t185
  %t241 = icmp ne ptr %t240, null
  br i1 %t241, label %L803, label %L800
L803:
  store ptr null, ptr %t185
  %t242 = load i64, ptr %t186
  %t246 = sub i64 %t242, 1
  %t247 = icmp eq i64 %t242, 0
  br i1 %t247, label %L807, label %L804, !prof !5  ; -> loop.exit / loop.init
L804:
  store i64 %t246, ptr %t245
  %iteration.mark.248 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L805
L805:
  %t249 = load i64, ptr %t245
  %t250 = mul i64 %t249, 24
  %t251 = getelementptr i8, ptr %t240, i64 %t250
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t251)
          to label %L808 unwind label %L799
L808:
  br label %L806
L806:
  %t252 = icmp eq i64 %t249, 0
  br i1 %t252, label %L807, label %L809  ; -> loop.exit / loop.inc
L809:
  %t253 = sub nuw i64 %t249, 1
  store i64 %t253, ptr %t245
  br label %L805
L807:
  br label %L800
L799:
  %t254 = landingpad { ptr, i32 }
          cleanup
  br label %L798
L797:
  store i8 1, ptr @__finalize_failed
  br label %L800
L801:
  %t255 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t256 = icmp ne i8 %t255, 0
  br i1 %t256, label %L810, label %L811, !prof !0
L810:
  %t257 = ptrtoint ptr @__exc.program_error to i64
  %t258 = inttoptr i64 %t257 to ptr
  store ptr %t258, ptr @__current_exception  ; a Finalize propagated an exception
  %t259 = load ptr, ptr @__pending_detail
  store ptr %t259, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L778
L811:
  store ptr %t235, ptr @__pending_detail  ; its message goes on too
  %t260 = inttoptr i64 %t234 to ptr
  store ptr %t260, ptr @__current_exception  ; propagates after finalization
  %t261 = load ptr, ptr @__pending_detail
  store ptr %t261, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L778
L795:
  %t262 = call ptr @__ada_master_current()
  store ptr %t262, ptr %t263
  br label %L812
L814:
  %t264 = load ptr, ptr %t263
  call void @__ada_master_unwind(ptr %t264)
  br label %L813
L812:
  br label %L816
L816:
  %t265 = load i32, ptr %t157
  switch i32 %t265, label %L817 [ i32 1, label %L818 ]
L818:
  store i32 0, ptr %t157
  %t266 = load ptr, ptr %t185
  %t267 = icmp ne ptr %t266, null
  br i1 %t267, label %L819, label %L816
L819:
  store ptr null, ptr %t185
  %t268 = load i64, ptr %t186
  %t272 = sub i64 %t268, 1
  %t273 = icmp eq i64 %t268, 0
  br i1 %t273, label %L823, label %L820, !prof !5  ; -> loop.exit / loop.init
L820:
  store i64 %t272, ptr %t271
  %iteration.mark.274 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L821
L821:
  %t275 = load i64, ptr %t271
  %t276 = mul i64 %t275, 24
  %t277 = getelementptr i8, ptr %t266, i64 %t276
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t277)
          to label %L824 unwind label %L815
L824:
  br label %L822
L822:
  %t278 = icmp eq i64 %t275, 0
  br i1 %t278, label %L823, label %L825  ; -> loop.exit / loop.inc
L825:
  %t279 = sub nuw i64 %t275, 1
  store i64 %t279, ptr %t271
  br label %L821
L823:
  br label %L816
L815:
  %t280 = landingpad { ptr, i32 }
          cleanup
  br label %L814
L813:
  store i8 1, ptr @__finalize_failed
  br label %L816
L817:
  %t281 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t282 = icmp ne i8 %t281, 0
  br i1 %t282, label %L826, label %L827, !prof !0
L826:
  %t283 = ptrtoint ptr @__exc.program_error to i64
  %t284 = inttoptr i64 %t283 to ptr
  store ptr %t284, ptr @__current_exception  ; a Finalize propagated an exception
  %t285 = load ptr, ptr @__pending_detail
  store ptr %t285, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L778
L827:
  ; [sparrow-s3-signatures.adb:109:13]
  ; FOR Each IN  ... LOOP
  ; -- storage for loop parameter Each
  ; -- compute range bounds
  %t286 = load {ptr, ptr}, ptr %pairs_s12305
  %a.bounds.287 = extractvalue {ptr, ptr} %t286, 1
  %a1.first.addr.288 = getelementptr inbounds i32, ptr %a.bounds.287, i32 0
  %a1.first.289 = load i32, ptr %a1.first.addr.288
  %a1.last.addr.290 = getelementptr inbounds i32, ptr %a.bounds.287, i32 1
  %a1.last.291 = load i32, ptr %a1.last.addr.290
  ; -- loop.entry: no iteration at all if the range is null
  %Each.range.null = icmp sgt i32 %a1.first.289, %a1.last.291
  br i1 %Each.range.null, label %L831, label %L828, !prof !5  ; -> loop.exit / loop.init
L828:
  store i32 %a1.first.289, ptr %each_s12306
  %iteration.mark.293 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L829
L829:
  %t294 = load i32, ptr %each_s12306
  ; [sparrow-s3-signatures.adb:110:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Index (function)
  ; apply Pairs (symbol)
  %t295 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.296 = extractvalue {ptr, ptr} %t295, 0
  %a.bounds.297 = extractvalue {ptr, ptr} %t295, 1
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.297, i32 0
  %a1.first.299 = load i32, ptr %a1.first.addr.298
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.297, i32 1
  %a1.last.301 = load i32, ptr %a1.last.addr.300
  %t302 = load i32, ptr %each_s12306, !range !8
  %t303 = sext i32 %t302 to i64
  %t304 = sext i32 %a1.first.299 to i64
  %elt.offset = sub nsw i64 %t303, %t304  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [24 x i8], ptr %a.data.296, i64 %elt.offset  ; &A (I) (composite component)
  %t307 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.308 = insertvalue {ptr, ptr} undef, ptr %t307, 0
  %fat.309 = insertvalue {ptr, ptr} %fat.data.308, ptr @.bnd10, 1
  %t310 = add i32 0, 1
  %t311 = invoke i32 @sparrow__strings__index_s3788277989(ptr %a.elt.addr, {ptr, ptr} %fat.309, i32 %t310)
          to label %L833 unwind label %L779
L833:
  %t312 = add i32 0, 0
  %t313 = icmp eq i32 %t311, %t312
  %t314 = zext i1 %t313 to i8
  %t315 = icmp ne i8 %t314, 0
  br i1 %t315, label %L834, label %L835  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L834:
  ; [sparrow-s3-signatures.adb:111:19]
  ; CALL Append
  ; apply Append (procedure)
  %t316 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.317 = extractvalue {ptr, ptr} %t316, 0
  %a.bounds.318 = extractvalue {ptr, ptr} %t316, 1
  %a1.first.addr.319 = getelementptr inbounds i32, ptr %a.bounds.318, i32 0
  %a1.first.320 = load i32, ptr %a1.first.addr.319
  %a1.last.addr.321 = getelementptr inbounds i32, ptr %a.bounds.318, i32 1
  %a1.last.322 = load i32, ptr %a1.last.addr.321
  %t323 = load i32, ptr %each_s12306, !range !8
  %t324 = sext i32 %t323 to i64
  %t325 = sext i32 %a1.first.320 to i64
  %elt.offset.326 = sub nsw i64 %t324, %t325  ; index - A'FIRST
  %a.elt.addr.327 = getelementptr inbounds [24 x i8], ptr %a.data.317, i64 %elt.offset.326  ; &A (I) (composite component)
  %t328 = add i8 0, 61
  %t331 = zext i8 %t328 to i32
  %t332 = icmp sge i32 %t331, 0
  %t333 = icmp sle i32 %t331, 255
  %t334 = and i1 %t332, %t333
  br i1 %t334, label %L837, label %L836, !prof !1
L836:
  %t335 = ptrtoint ptr @__exc.constraint_error to i64
  %t336 = inttoptr i64 %t335 to ptr
  store ptr %t336, ptr @__current_exception  ; bound check
  %t337 = load ptr, ptr @__pending_detail
  store ptr %t337, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L778
L837:
  invoke void @sparrow__strings__append_s3950783022(ptr %a.elt.addr.327, i8 %t328)
          to label %L838 unwind label %L779
L838:
  br label %L832
L835:
  br label %L832
  ; -- END IF
L832:
  br label %L830
L830:
  %Each.at.last = icmp eq i32 %t294, %a1.last.291
  br i1 %Each.at.last, label %L831, label %L839  ; -> loop.exit / loop.inc
L839:
  %t339 = add nsw i32 %t294, 1
  store i32 %t339, ptr %each_s12306
  br label %L829
L831:
  ; [sparrow-s3-signatures.adb:114:13]
  ; CALL Sort
  ; apply Sort (procedure)
  invoke void @sparrow__s3__signatures__sort_s2708223816(ptr %pairs_s12305)
          to label %L840 unwind label %L779
L840:
  ; [sparrow-s3-signatures.adb:115:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t341 = load {ptr, ptr}, ptr %pairs_s12305
  %a.bounds.342 = extractvalue {ptr, ptr} %t341, 1
  %a1.first.addr.343 = getelementptr inbounds i32, ptr %a.bounds.342, i32 0
  %a1.first.344 = load i32, ptr %a1.first.addr.343
  %a1.last.addr.345 = getelementptr inbounds i32, ptr %a.bounds.342, i32 1
  %a1.last.346 = load i32, ptr %a1.last.addr.345
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.344, %a1.last.346
  br i1 %Index.range.null, label %L844, label %L841, !prof !5  ; -> loop.exit / loop.init
L841:
  store i32 %a1.first.344, ptr %index_s12307
  %iteration.mark.348 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L842
L842:
  %t349 = load i32, ptr %index_s12307
  ; [sparrow-s3-signatures.adb:116:16]
  ; IF statement
  ; -- evaluate condition
  %t350 = load i32, ptr %index_s12307, !range !8
  %t352 = load {ptr, ptr}, ptr %pairs_s12305
  %a.bounds.353 = extractvalue {ptr, ptr} %t352, 1
  %a1.first.addr.354 = getelementptr inbounds i32, ptr %a.bounds.353, i32 0
  %a1.first.355 = load i32, ptr %a1.first.addr.354
  %t356 = icmp sgt i32 %t350, %a1.first.355
  %t357 = zext i1 %t356 to i8
  %t358 = icmp ne i8 %t357, 0
  br i1 %t358, label %L846, label %L847  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L846:
  ; [sparrow-s3-signatures.adb:117:19]
  ; CALL Append
  ; apply Append (procedure)
  %t360 = add i8 0, 38
  %t363 = zext i8 %t360 to i32
  %t364 = icmp sge i32 %t363, 0
  %t365 = icmp sle i32 %t363, 255
  %t366 = and i1 %t364, %t365
  br i1 %t366, label %L849, label %L848, !prof !1
L848:
  %t367 = ptrtoint ptr @__exc.constraint_error to i64
  %t368 = inttoptr i64 %t367 to ptr
  store ptr %t368, ptr @__current_exception  ; bound check
  %t369 = load ptr, ptr @__pending_detail
  store ptr %t369, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L778
L849:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12304, i8 %t360)
          to label %L850 unwind label %L779
L850:
  br label %L845
L847:
  br label %L845
  ; -- END IF
L845:
  ; [sparrow-s3-signatures.adb:119:16]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Pairs (symbol)
  %t371 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.372 = extractvalue {ptr, ptr} %t371, 0
  %a.bounds.373 = extractvalue {ptr, ptr} %t371, 1
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.373, i32 0
  %a1.first.375 = load i32, ptr %a1.first.addr.374
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.373, i32 1
  %a1.last.377 = load i32, ptr %a1.last.addr.376
  %t378 = load i32, ptr %index_s12307, !range !8
  %t379 = sext i32 %t378 to i64
  %t380 = sext i32 %a1.first.375 to i64
  %elt.offset.381 = sub nsw i64 %t379, %t380  ; index - A'FIRST
  %a.elt.addr.382 = getelementptr inbounds [24 x i8], ptr %a.data.372, i64 %elt.offset.381  ; &A (I) (composite component)
  invoke void @sparrow__strings__append_s2483277851(ptr %result_s12304, ptr %a.elt.addr.382)
          to label %L851 unwind label %L779
L851:
  br label %L843
L843:
  %Index.at.last = icmp eq i32 %t349, %a1.last.346
  br i1 %Index.at.last, label %L844, label %L852  ; -> loop.exit / loop.inc
L852:
  %t384 = add nsw i32 %t349, 1
  store i32 %t384, ptr %index_s12307
  br label %L842
L844:
  br label %L853
L779:
  %t385 = landingpad { ptr, i32 }
          cleanup
  br label %L778
L777:
  %t386 = call i64 @__ada_current_exception()
  %t387 = load ptr, ptr @__reported_detail
  %t388 = call ptr @__ada_master_current()
  store ptr %t388, ptr %t389
  br label %L854
L856:
  %t390 = load ptr, ptr %t389
  call void @__ada_master_unwind(ptr %t390)
  br label %L855
L854:
  br label %L858
L858:
  %t391 = load i32, ptr %t153
  switch i32 %t391, label %L859 [ i32 1, label %L860 ]
L860:
  store i32 0, ptr %t153
  %t393 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.394 = extractvalue {ptr, ptr} %t393, 0
  %a.bounds.395 = extractvalue {ptr, ptr} %t393, 1
  %a1.first.addr.396 = getelementptr inbounds i32, ptr %a.bounds.395, i32 0
  %a1.first.397 = load i32, ptr %a1.first.addr.396
  %a1.last.addr.398 = getelementptr inbounds i32, ptr %a.bounds.395, i32 1
  %a1.last.399 = load i32, ptr %a1.last.addr.398
  %t400 = sext i32 %a1.first.397 to i64
  %t401 = sext i32 %a1.last.399 to i64
  %t402 = sub i64 %t401, %t400
  %t403 = add i64 %t402, 1
  %t404 = icmp sgt i64 %t400, %t401
  %t405 = select i1 %t404, i64 0, i64 %t403
  %t409 = sub i64 %t405, 1
  %t410 = icmp eq i64 %t405, 0
  br i1 %t410, label %L864, label %L861, !prof !5  ; -> loop.exit / loop.init
L861:
  store i64 %t409, ptr %t408
  %iteration.mark.411 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L862
L862:
  %t412 = load i64, ptr %t408
  %t413 = mul i64 %t412, 24
  %t414 = getelementptr i8, ptr %a.data.394, i64 %t413
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t414)
          to label %L865 unwind label %L857
L865:
  br label %L863
L863:
  %t415 = icmp eq i64 %t412, 0
  br i1 %t415, label %L864, label %L866  ; -> loop.exit / loop.inc
L866:
  %t416 = sub nuw i64 %t412, 1
  store i64 %t416, ptr %t408
  br label %L862
L864:
  br label %L858
L857:
  %t417 = landingpad { ptr, i32 }
          cleanup
  br label %L856
L855:
  store i8 1, ptr @__finalize_failed
  br label %L858
L859:
  %t418 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t419 = icmp ne i8 %t418, 0
  br i1 %t419, label %L867, label %L868, !prof !0
L867:
  %t420 = ptrtoint ptr @__exc.program_error to i64
  %t421 = inttoptr i64 %t420 to ptr
  store ptr %t421, ptr @__current_exception  ; a Finalize propagated an exception
  %t422 = load ptr, ptr @__pending_detail
  store ptr %t422, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L868:
  store ptr %t387, ptr @__pending_detail  ; its message goes on too
  %t423 = inttoptr i64 %t386 to ptr
  store ptr %t423, ptr @__current_exception  ; propagates after finalization
  %t424 = load ptr, ptr @__pending_detail
  store ptr %t424, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L853:
  %t425 = call ptr @__ada_master_current()
  store ptr %t425, ptr %t426
  br label %L869
L871:
  %t427 = load ptr, ptr %t426
  call void @__ada_master_unwind(ptr %t427)
  br label %L870
L869:
  br label %L873
L873:
  %t428 = load i32, ptr %t153
  switch i32 %t428, label %L874 [ i32 1, label %L875 ]
L875:
  store i32 0, ptr %t153
  %t430 = load {ptr, ptr}, ptr %pairs_s12305
  %a.data.431 = extractvalue {ptr, ptr} %t430, 0
  %a.bounds.432 = extractvalue {ptr, ptr} %t430, 1
  %a1.first.addr.433 = getelementptr inbounds i32, ptr %a.bounds.432, i32 0
  %a1.first.434 = load i32, ptr %a1.first.addr.433
  %a1.last.addr.435 = getelementptr inbounds i32, ptr %a.bounds.432, i32 1
  %a1.last.436 = load i32, ptr %a1.last.addr.435
  %t437 = sext i32 %a1.first.434 to i64
  %t438 = sext i32 %a1.last.436 to i64
  %t439 = sub i64 %t438, %t437
  %t440 = add i64 %t439, 1
  %t441 = icmp sgt i64 %t437, %t438
  %t442 = select i1 %t441, i64 0, i64 %t440
  %t446 = sub i64 %t442, 1
  %t447 = icmp eq i64 %t442, 0
  br i1 %t447, label %L879, label %L876, !prof !5  ; -> loop.exit / loop.init
L876:
  store i64 %t446, ptr %t445
  %iteration.mark.448 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L877
L877:
  %t449 = load i64, ptr %t445
  %t450 = mul i64 %t449, 24
  %t451 = getelementptr i8, ptr %a.data.431, i64 %t450
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t451)
          to label %L880 unwind label %L872
L880:
  br label %L878
L878:
  %t452 = icmp eq i64 %t449, 0
  br i1 %t452, label %L879, label %L881  ; -> loop.exit / loop.inc
L881:
  %t453 = sub nuw i64 %t449, 1
  store i64 %t453, ptr %t445
  br label %L877
L879:
  br label %L873
L872:
  %t454 = landingpad { ptr, i32 }
          cleanup
  br label %L871
L870:
  store i8 1, ptr @__finalize_failed
  br label %L873
L874:
  %t455 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t456 = icmp ne i8 %t455, 0
  br i1 %t456, label %L882, label %L883, !prof !0
L882:
  %t457 = ptrtoint ptr @__exc.program_error to i64
  %t458 = inttoptr i64 %t457 to ptr
  store ptr %t458, ptr @__current_exception  ; a Finalize propagated an exception
  %t459 = load ptr, ptr @__pending_detail
  store ptr %t459, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L883:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L770
L775:
  br label %L770
  ; -- END IF
L770:
  ; [sparrow-s3-signatures.adb:123:7]
  ; CALL Append
  ; apply Append (procedure)
  %t465 = zext i8 10 to i32
  %t466 = icmp sge i32 %t465, 0
  %t467 = icmp sle i32 %t465, 255
  %t468 = and i1 %t466, %t467
  br i1 %t468, label %L885, label %L884, !prof !1
L884:
  %t469 = ptrtoint ptr @__exc.constraint_error to i64
  %t470 = inttoptr i64 %t469 to ptr
  store ptr %t470, ptr @__current_exception  ; bound check
  %t471 = load ptr, ptr @__pending_detail
  store ptr %t471, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L885:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12304, i8 10)
          to label %L886 unwind label %L760
L886:
  store i32 0, ptr %t472
  %t473 = call ptr @__ada_master_current()
  store ptr %t473, ptr %t474
  br label %L887
L889:
  %t475 = load ptr, ptr %t474
  call void @__ada_master_unwind(ptr %t475)
  br label %L888
L887:
  ; [sparrow-s3-signatures.adb:124:7]
  ; FOR Line OF  ... LOOP
  ; -- where the component Line names lives
  %ss.mark.entry.478 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.478, ptr %ss.mark.477
  ; -- the array, evaluated once
  ; apply Canonical_Headers (function)
  %t479 = load {ptr, ptr}, ptr %headers_s12302
  %t480 = invoke {ptr, ptr} @sparrow__s3__signatures__canonical_headers_s4293091720({ptr, ptr} %t479)
          to label %L891 unwind label %L890
L891:
  %a.bounds.481 = extractvalue {ptr, ptr} %t480, 1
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
  %a.data.492 = extractvalue {ptr, ptr} %t480, 0
  store ptr %a.data.492, ptr %t493
  store i64 %t491, ptr %t494
  store i32 1, ptr %t472
  %a1.first.addr.495 = getelementptr inbounds i32, ptr %a.bounds.481, i32 0
  %a1.first.496 = load i32, ptr %a1.first.addr.495
  %a1.last.addr.497 = getelementptr inbounds i32, ptr %a.bounds.481, i32 1
  %a1.last.498 = load i32, ptr %a1.last.addr.497
  %t499 = sext i32 %a1.first.496 to i64
  %t500 = sext i32 %a1.last.498 to i64
  %t501 = sub i64 %t500, %t499
  %t502 = add i64 %t501, 1
  %t503 = icmp sgt i64 %t499, %t500
  %t504 = select i1 %t503, i64 0, i64 %t502
  %Line.last = sub i64 %t504, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Line.none = icmp sle i64 %t504, 0
  br i1 %Line.none, label %L895, label %L892, !prof !5  ; -> loop.exit / loop.init
L892:
  store i64 0, ptr %t476
  %iteration.mark.508 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L893
L893:
  %t509 = load i64, ptr %t476
  %a.elt.addr.510 = getelementptr inbounds [24 x i8], ptr %a.data.492, i64 %t509  ; &A (I) (composite component)
  store ptr %a.elt.addr.510, ptr %line__component_s12308  ; the component this iteration names
  ; [sparrow-s3-signatures.adb:125:10]
  ; CALL Append
  ; apply Append (procedure)
  %t512 = load ptr, ptr %line__component_s12308  ; renamed address
  invoke void @sparrow__strings__append_s2483277851(ptr %result_s12304, ptr %t512)
          to label %L896 unwind label %L890
L896:
  ; [sparrow-s3-signatures.adb:126:10]
  ; CALL Append
  ; apply Append (procedure)
  %t517 = zext i8 10 to i32
  %t518 = icmp sge i32 %t517, 0
  %t519 = icmp sle i32 %t517, 255
  %t520 = and i1 %t518, %t519
  br i1 %t520, label %L898, label %L897, !prof !1
L897:
  %t521 = ptrtoint ptr @__exc.constraint_error to i64
  %t522 = inttoptr i64 %t521 to ptr
  store ptr %t522, ptr @__current_exception  ; bound check
  %t523 = load ptr, ptr @__pending_detail
  store ptr %t523, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L889
L898:
  invoke void @sparrow__strings__append_s3950783022(ptr %result_s12304, i8 10)
          to label %L899 unwind label %L890
L899:
  br label %L894
L894:
  %t524 = icmp eq i64 %t509, %Line.last
  br i1 %t524, label %L895, label %L900  ; -> loop.exit / loop.inc
L900:
  %t525 = add nsw i64 %t509, 1
  store i64 %t525, ptr %t476
  br label %L893
L895:
  %ss.mark.held.526 = load { ptr, i64, i64 }, ptr %ss.mark.477
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.526)  ; secondary stack master left
  br label %L901
L890:
  %t527 = landingpad { ptr, i32 }
          cleanup
  br label %L889
L888:
  %t528 = call i64 @__ada_current_exception()
  %t529 = load ptr, ptr @__reported_detail
  %t530 = call ptr @__ada_master_current()
  store ptr %t530, ptr %t531
  br label %L902
L904:
  %t532 = load ptr, ptr %t531
  call void @__ada_master_unwind(ptr %t532)
  br label %L903
L902:
  br label %L906
L906:
  %t533 = load i32, ptr %t472
  switch i32 %t533, label %L907 [ i32 1, label %L908 ]
L908:
  store i32 0, ptr %t472
  %t534 = load ptr, ptr %t493
  %t535 = icmp ne ptr %t534, null
  br i1 %t535, label %L909, label %L906
L909:
  store ptr null, ptr %t493
  %t536 = load i64, ptr %t494
  %t540 = sub i64 %t536, 1
  %t541 = icmp eq i64 %t536, 0
  br i1 %t541, label %L913, label %L910, !prof !5  ; -> loop.exit / loop.init
L910:
  store i64 %t540, ptr %t539
  %iteration.mark.542 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L911
L911:
  %t543 = load i64, ptr %t539
  %t544 = mul i64 %t543, 24
  %t545 = getelementptr i8, ptr %t534, i64 %t544
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t545)
          to label %L914 unwind label %L905
L914:
  br label %L912
L912:
  %t546 = icmp eq i64 %t543, 0
  br i1 %t546, label %L913, label %L915  ; -> loop.exit / loop.inc
L915:
  %t547 = sub nuw i64 %t543, 1
  store i64 %t547, ptr %t539
  br label %L911
L913:
  br label %L906
L905:
  %t548 = landingpad { ptr, i32 }
          cleanup
  br label %L904
L903:
  store i8 1, ptr @__finalize_failed
  br label %L906
L907:
  %t549 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t550 = icmp ne i8 %t549, 0
  br i1 %t550, label %L916, label %L917, !prof !0
L916:
  %t551 = ptrtoint ptr @__exc.program_error to i64
  %t552 = inttoptr i64 %t551 to ptr
  store ptr %t552, ptr @__current_exception  ; a Finalize propagated an exception
  %t553 = load ptr, ptr @__pending_detail
  store ptr %t553, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L917:
  store ptr %t529, ptr @__pending_detail  ; its message goes on too
  %t554 = inttoptr i64 %t528 to ptr
  store ptr %t554, ptr @__current_exception  ; propagates after finalization
  %t555 = load ptr, ptr @__pending_detail
  store ptr %t555, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L901:
  %t556 = call ptr @__ada_master_current()
  store ptr %t556, ptr %t557
  br label %L918
L920:
  %t558 = load ptr, ptr %t557
  call void @__ada_master_unwind(ptr %t558)
  br label %L919
L918:
  br label %L922
L922:
  %t559 = load i32, ptr %t472
  switch i32 %t559, label %L923 [ i32 1, label %L924 ]
L924:
  store i32 0, ptr %t472
  %t560 = load ptr, ptr %t493
  %t561 = icmp ne ptr %t560, null
  br i1 %t561, label %L925, label %L922
L925:
  store ptr null, ptr %t493
  %t562 = load i64, ptr %t494
  %t566 = sub i64 %t562, 1
  %t567 = icmp eq i64 %t562, 0
  br i1 %t567, label %L929, label %L926, !prof !5  ; -> loop.exit / loop.init
L926:
  store i64 %t566, ptr %t565
  %iteration.mark.568 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L927
L927:
  %t569 = load i64, ptr %t565
  %t570 = mul i64 %t569, 24
  %t571 = getelementptr i8, ptr %t560, i64 %t570
  invoke void @sparrow__strings__str_unbound.finalize(ptr %t571)
          to label %L930 unwind label %L921
L930:
  br label %L928
L928:
  %t572 = icmp eq i64 %t569, 0
  br i1 %t572, label %L929, label %L931  ; -> loop.exit / loop.inc
L931:
  %t573 = sub nuw i64 %t569, 1
  store i64 %t573, ptr %t565
  br label %L927
L929:
  br label %L922
L921:
  %t574 = landingpad { ptr, i32 }
          cleanup
  br label %L920
L919:
  store i8 1, ptr @__finalize_failed
  br label %L922
L923:
  %t575 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t576 = icmp ne i8 %t575, 0
  br i1 %t576, label %L932, label %L933, !prof !0
L932:
  %t577 = ptrtoint ptr @__exc.program_error to i64
  %t578 = inttoptr i64 %t577 to ptr
  store ptr %t578, ptr @__current_exception  ; a Finalize propagated an exception
  %t579 = load ptr, ptr @__pending_detail
  store ptr %t579, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L933:
  ; [sparrow-s3-signatures.adb:128:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Signed_Headers (function)
  %t582 = load {ptr, ptr}, ptr %headers_s12302
  %t583 = invoke {ptr, ptr} @sparrow__s3__signatures__signed_headers_s2511072277({ptr, ptr} %t582)
          to label %L934 unwind label %L760
L934:
  %t585 = load {ptr, ptr}, ptr %payload_hash_s12303
  store i8 10, ptr %t586
  %fat.data.587 = insertvalue {ptr, ptr} undef, ptr %t586, 0
  %fat.588 = insertvalue {ptr, ptr} %fat.data.587, ptr @.bnd11, 1
  %a.bounds.589 = extractvalue {ptr, ptr} %fat.588, 1
  %a1.first.addr.590 = getelementptr inbounds i32, ptr %a.bounds.589, i32 0
  %a1.first.591 = load i32, ptr %a1.first.addr.590
  %a1.last.addr.592 = getelementptr inbounds i32, ptr %a.bounds.589, i32 1
  %a1.last.593 = load i32, ptr %a1.last.addr.592
  %a.data.594 = extractvalue {ptr, ptr} %fat.588, 0
  %a.bounds.595 = extractvalue {ptr, ptr} %t583, 1
  %a1.first.addr.596 = getelementptr inbounds i32, ptr %a.bounds.595, i32 0
  %a1.first.597 = load i32, ptr %a1.first.addr.596
  %a1.last.addr.598 = getelementptr inbounds i32, ptr %a.bounds.595, i32 1
  %a1.last.599 = load i32, ptr %a1.last.addr.598
  %a.data.600 = extractvalue {ptr, ptr} %t583, 0
  store i8 10, ptr %t601
  %fat.data.602 = insertvalue {ptr, ptr} undef, ptr %t601, 0
  %fat.603 = insertvalue {ptr, ptr} %fat.data.602, ptr @.bnd12, 1
  %a.bounds.604 = extractvalue {ptr, ptr} %fat.603, 1
  %a1.first.addr.605 = getelementptr inbounds i32, ptr %a.bounds.604, i32 0
  %a1.first.606 = load i32, ptr %a1.first.addr.605
  %a1.last.addr.607 = getelementptr inbounds i32, ptr %a.bounds.604, i32 1
  %a1.last.608 = load i32, ptr %a1.last.addr.607
  %a.data.609 = extractvalue {ptr, ptr} %fat.603, 0
  %a.bounds.610 = extractvalue {ptr, ptr} %t585, 1
  %a1.first.addr.611 = getelementptr inbounds i32, ptr %a.bounds.610, i32 0
  %a1.first.612 = load i32, ptr %a1.first.addr.611
  %a1.last.addr.613 = getelementptr inbounds i32, ptr %a.bounds.610, i32 1
  %a1.last.614 = load i32, ptr %a1.last.addr.613
  %a.data.615 = extractvalue {ptr, ptr} %t585, 0
  %t616 = sext i32 %a1.first.591 to i64
  %t617 = sext i32 %a1.last.593 to i64
  %t618 = sub i64 %t617, %t616
  %t619 = add i64 %t618, 1
  %t620 = icmp sgt i64 %t616, %t617
  %t621 = select i1 %t620, i64 0, i64 %t619
  %t622 = sext i32 %a1.first.597 to i64
  %t623 = sext i32 %a1.last.599 to i64
  %t624 = sub i64 %t623, %t622
  %t625 = add i64 %t624, 1
  %t626 = icmp sgt i64 %t622, %t623
  %t627 = select i1 %t626, i64 0, i64 %t625
  %t628 = add i64 %t621, %t627
  %t629 = sext i32 %a1.first.606 to i64
  %t630 = sext i32 %a1.last.608 to i64
  %t631 = sub i64 %t630, %t629
  %t632 = add i64 %t631, 1
  %t633 = icmp sgt i64 %t629, %t630
  %t634 = select i1 %t633, i64 0, i64 %t632
  %t635 = add i64 %t628, %t634
  %t636 = sext i32 %a1.first.612 to i64
  %t637 = sext i32 %a1.last.614 to i64
  %t638 = sub i64 %t637, %t636
  %t639 = add i64 %t638, 1
  %t640 = icmp sgt i64 %t636, %t637
  %t641 = select i1 %t640, i64 0, i64 %t639
  %t642 = add i64 %t635, %t641
  %t644 = sext i32 1 to i64
  %t645 = add i64 %t644, %t642
  %t646 = sub i64 %t645, 1  ; low + total_len - 1
  %t647 = icmp ne i64 %t642, 0
  %t649 = sext i32 2147483647 to i64
  %t650 = icmp sgt i64 %t646, %t649
  %t651 = and i1 %t650, %t647  ; upper-bound check (non-null result)
  br i1 %t651, label %L935, label %L936, !prof !0
L935:
  %t652 = ptrtoint ptr @__exc.constraint_error to i64
  %t653 = inttoptr i64 %t652 to ptr
  store ptr %t653, ptr @__current_exception  ; catenation result upper bound exceeds index subtype
  %t654 = load ptr, ptr @__pending_detail
  store ptr %t654, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L936:
  %a.block.bytes.655 = add i64 %t642, 8  ; bounds and elements together
  %a.bounds.656 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.655)
          to label %L937 unwind label %L760
L937:
  %a.data.657 = getelementptr i8, ptr %a.bounds.656, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.657, ptr %a.data.594, i64 %t621, i1 false)
  %t658 = getelementptr i8, ptr %a.data.657, i64 %t621
  call void @llvm.memcpy.p0.p0.i64(ptr %t658, ptr %a.data.600, i64 %t627, i1 false)
  %t659 = add i64 %t621, %t627  ; past operand 2
  %t660 = getelementptr i8, ptr %a.data.657, i64 %t659
  call void @llvm.memcpy.p0.p0.i64(ptr %t660, ptr %a.data.609, i64 %t634, i1 false)
  %t661 = add i64 %t659, %t634  ; past operand 3
  %t662 = getelementptr i8, ptr %a.data.657, i64 %t661
  call void @llvm.memcpy.p0.p0.i64(ptr %t662, ptr %a.data.615, i64 %t641, i1 false)
  %t663 = trunc i64 %t646 to i32
  %a1.first.addr.664 = getelementptr inbounds i32, ptr %a.bounds.656, i32 0
  store i32 1, ptr %a1.first.addr.664
  %a1.last.addr.665 = getelementptr inbounds i32, ptr %a.bounds.656, i32 1
  store i32 %t663, ptr %a1.last.addr.665
  %fat.data.666 = insertvalue {ptr, ptr} undef, ptr %a.data.657, 0
  %fat.667 = insertvalue {ptr, ptr} %fat.data.666, ptr %a.bounds.656, 1
  invoke void @sparrow__strings__append_s2452381181(ptr %result_s12304, {ptr, ptr} %fat.667)
          to label %L938 unwind label %L760
L938:
  ; [sparrow-s3-signatures.adb:129:7]
  ; RETURN from Canonical_Request
  ; apply To_Str (function)
  %t669 = invoke {ptr, ptr} @sparrow__strings__to_str_s3324130991(ptr %result_s12304)
          to label %L939 unwind label %L760
L939:
  %a.data.670 = extractvalue {ptr, ptr} %t669, 0
  %a.bounds.671 = extractvalue {ptr, ptr} %t669, 1
  %a1.first.addr.672 = getelementptr inbounds i32, ptr %a.bounds.671, i32 0
  %a1.first.673 = load i32, ptr %a1.first.addr.672
  %a1.last.addr.674 = getelementptr inbounds i32, ptr %a.bounds.671, i32 1
  %a1.last.675 = load i32, ptr %a1.last.addr.674
  %t676 = sext i32 %a1.first.673 to i64
  %t677 = sext i32 %a1.last.675 to i64
  %t678 = sub i64 %t677, %t676
  %t679 = add i64 %t678, 1
  %t680 = icmp sgt i64 %t676, %t677
  %t681 = select i1 %t680, i64 0, i64 %t679
  %t682 = mul i64 %t681, 1
  %a.block.bytes.683 = add i64 %t682, 8  ; bounds and elements together
  %a.bounds.684 = invoke ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.683)
          to label %L940 unwind label %L760
L940:
  %a.data.685 = getelementptr i8, ptr %a.bounds.684, i64 8
  %a.bounds.686 = extractvalue {ptr, ptr} %t669, 1
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.684, ptr %a.bounds.686, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.685, ptr %a.data.670, i64 %t682, i1 false)
  %fat.data.687 = insertvalue {ptr, ptr} undef, ptr %a.data.685, 0
  %fat.688 = insertvalue {ptr, ptr} %fat.data.687, ptr %a.bounds.684, 1
  %t689 = call ptr @__ada_master_current()
  store ptr %t689, ptr %t690
  br label %L941
L943:
  %t691 = load ptr, ptr %t690
  call void @__ada_master_unwind(ptr %t691)
  br label %L942
L941:
  br label %L945
L945:
  %t692 = load i32, ptr %t5
  switch i32 %t692, label %L946 [ i32 1, label %L947 ]
L947:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12304)
          to label %L948 unwind label %L944
L948:
  br label %L945
L944:
  %t695 = landingpad { ptr, i32 }
          cleanup
  br label %L943
L942:
  store i8 1, ptr @__finalize_failed
  br label %L945
L946:
  %t696 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t697 = icmp ne i8 %t696, 0
  br i1 %t697, label %L949, label %L950, !prof !0
L949:
  %t698 = ptrtoint ptr @__exc.program_error to i64
  %t699 = inttoptr i64 %t698 to ptr
  store ptr %t699, ptr @__current_exception  ; a Finalize propagated an exception
  %t700 = load ptr, ptr @__pending_detail
  store ptr %t700, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L759
L950:
  ret {ptr, ptr} %fat.688
L760:
  %t701 = landingpad { ptr, i32 }
          cleanup
  br label %L759
L758:
  %t702 = call i64 @__ada_current_exception()
  %t703 = load ptr, ptr @__reported_detail
  %t704 = call ptr @__ada_master_current()
  store ptr %t704, ptr %t705
  br label %L952
L954:
  %t706 = load ptr, ptr %t705
  call void @__ada_master_unwind(ptr %t706)
  br label %L953
L952:
  br label %L956
L956:
  %t707 = load i32, ptr %t5
  switch i32 %t707, label %L957 [ i32 1, label %L958 ]
L958:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12304)
          to label %L959 unwind label %L955
L959:
  br label %L956
L955:
  %t710 = landingpad { ptr, i32 }
          cleanup
  br label %L954
L953:
  store i8 1, ptr @__finalize_failed
  br label %L956
L957:
  %t711 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t712 = icmp ne i8 %t711, 0
  br i1 %t712, label %L960, label %L961, !prof !0
L960:
  br label %L962
L962:
  %t713 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t713)  ; a Finalize propagated an exception
  unreachable
L961:
  store ptr %t703, ptr @__pending_detail  ; its message goes on too
  call void @__ada_raise(i64 %t702)  ; propagates after finalization
  unreachable
L951:
  %t714 = call ptr @__ada_master_current()
  store ptr %t714, ptr %t715
  br label %L963
L965:
  %t716 = load ptr, ptr %t715
  call void @__ada_master_unwind(ptr %t716)
  br label %L964
L963:
  br label %L967
L967:
  %t717 = load i32, ptr %t5
  switch i32 %t717, label %L968 [ i32 1, label %L969 ]
L969:
  store i32 0, ptr %t5
  invoke void @sparrow__strings__str_unbound.finalize(ptr %result_s12304)
          to label %L970 unwind label %L966
L970:
  br label %L967
L966:
  %t720 = landingpad { ptr, i32 }
          cleanup
  br label %L965
L964:
  store i8 1, ptr @__finalize_failed
  br label %L967
L968:
  %t721 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t722 = icmp ne i8 %t721, 0
  br i1 %t722, label %L971, label %L972, !prof !0
L971:
  br label %L962  ; a Finalize propagated an exception
L972:
  br label %L962  ; missing return
}


; ============================================================
; FUNCTION Scope
  ; [sparrow-s3-signatures.adb:132:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__scope_s3081327883({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) inlinehint {
entry:
  %stamp_s12310 = alloca {ptr, ptr}
  %region_s12311 = alloca {ptr, ptr}
  %service_s12312 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %stamp_s12310
  store {ptr, ptr} %p1, ptr %region_s12311
  store {ptr, ptr} %p2, ptr %service_s12312
  ; [sparrow-s3-signatures.adb:133:77]
  ; RETURN from Scope
  ; apply Stamp (symbol)
  %t5 = load {ptr, ptr}, ptr %stamp_s12310
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load {ptr, ptr}, ptr %stamp_s12310
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.15 = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first.16 = load i32, ptr %a1.first.addr.15
  %t18 = load {ptr, ptr}, ptr %stamp_s12310
  %a.bounds.19 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %t22 = add i32 0, 7
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L975, label %L976, !prof !0
L975:
  br label %L977
L977:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L976:
  %t28 = icmp slt i32 %a1.first.16, %a1.first
  %t29 = icmp sgt i32 %a1.first.16, %a1.last
  %t30 = or i1 %t28, %t29
  %t31 = icmp slt i32 %t25, %a1.first
  %t32 = or i1 %t30, %t31
  %t33 = icmp sgt i32 %t25, %a1.last
  %t34 = or i1 %t32, %t33
  %t35 = icmp sle i32 %a1.first.16, %t25
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L978, label %L979, !prof !0
L978:
  br label %L977  ; slice bound outside array
L979:
  %t37 = sub i32 %a1.first.16, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t37  ; &A (slice'FIRST)
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.16, ptr %a1.first.addr.40
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t25, ptr %a1.last.addr.41
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t44 = getelementptr [1 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.45 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.46 = insertvalue {ptr, ptr} %fat.data.45, ptr @.bnd13, 1
  %t47 = load {ptr, ptr}, ptr %region_s12311
  %t48 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd14, 1
  %t51 = load {ptr, ptr}, ptr %service_s12312
  %t52 = getelementptr [13 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd15, 1
  %a.bounds.55 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %a.data.60 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.46, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %a.data.66 = extractvalue {ptr, ptr} %fat.46, 0
  %a.bounds.67 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.67, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.67, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %a.data.72 = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.73 = extractvalue {ptr, ptr} %fat.50, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %a.data.78 = extractvalue {ptr, ptr} %fat.50, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %t51, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %t51, 0
  %a.bounds.85 = extractvalue {ptr, ptr} %fat.54, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %a.data.90 = extractvalue {ptr, ptr} %fat.54, 0
  %t91 = sext i32 %a1.first.57 to i64
  %t92 = sext i32 %a1.last.59 to i64
  %t93 = sub i64 %t92, %t91
  %t94 = add i64 %t93, 1
  %t95 = icmp sgt i64 %t91, %t92
  %t96 = select i1 %t95, i64 0, i64 %t94
  %t97 = sext i32 %a1.first.63 to i64
  %t98 = sext i32 %a1.last.65 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i64 %t96, %t102
  %t104 = sext i32 %a1.first.69 to i64
  %t105 = sext i32 %a1.last.71 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = add i64 %t103, %t109
  %t111 = sext i32 %a1.first.75 to i64
  %t112 = sext i32 %a1.last.77 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = add i64 %t110, %t116
  %t118 = sext i32 %a1.first.81 to i64
  %t119 = sext i32 %a1.last.83 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i64 %t117, %t123
  %t125 = sext i32 %a1.first.87 to i64
  %t126 = sext i32 %a1.last.89 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = add i64 %t124, %t130
  %t132 = icmp eq i64 %t96, 0
  %t133 = select i1 %t132, i32 %a1.first.63, i32 %a1.first.57  ; result low (null-left → right's low)
  %t134 = icmp eq i64 %t103, 0
  %t135 = select i1 %t134, i32 %a1.first.69, i32 %t133  ; result low (null-left → right's low)
  %t136 = icmp eq i64 %t110, 0
  %t137 = select i1 %t136, i32 %a1.first.75, i32 %t135  ; result low (null-left → right's low)
  %t138 = icmp eq i64 %t117, 0
  %t139 = select i1 %t138, i32 %a1.first.81, i32 %t137  ; result low (null-left → right's low)
  %t140 = icmp eq i64 %t124, 0
  %t141 = select i1 %t140, i32 %a1.first.87, i32 %t139  ; result low (null-left → right's low)
  %t142 = sext i32 %t141 to i64
  %t143 = add i64 %t142, %t131
  %t144 = sub i64 %t143, 1  ; low + total_len - 1
  %t145 = sext i32 %a1.last.89 to i64
  %t146 = select i1 %t140, i64 %t145, i64 %t144  ; result high (null-left → right's high)
  %t147 = icmp ne i64 %t131, 0
  %t149 = sext i32 2147483647 to i64
  %t150 = icmp sgt i64 %t146, %t149
  %t151 = and i1 %t150, %t147  ; upper-bound check (non-null result)
  br i1 %t151, label %L980, label %L981, !prof !0
L980:
  br label %L977  ; catenation result upper bound exceeds index subtype
L981:
  %a.block.bytes = add i64 %t131, 8  ; bounds and elements together
  %a.bounds.153 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.154 = getelementptr i8, ptr %a.bounds.153, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.154, ptr %a.data.60, i64 %t96, i1 false)
  %t155 = getelementptr i8, ptr %a.data.154, i64 %t96
  call void @llvm.memcpy.p0.p0.i64(ptr %t155, ptr %a.data.66, i64 %t102, i1 false)
  %t156 = add i64 %t96, %t102  ; past operand 2
  %t157 = getelementptr i8, ptr %a.data.154, i64 %t156
  call void @llvm.memcpy.p0.p0.i64(ptr %t157, ptr %a.data.72, i64 %t109, i1 false)
  %t158 = add i64 %t156, %t109  ; past operand 3
  %t159 = getelementptr i8, ptr %a.data.154, i64 %t158
  call void @llvm.memcpy.p0.p0.i64(ptr %t159, ptr %a.data.78, i64 %t116, i1 false)
  %t160 = add i64 %t158, %t116  ; past operand 4
  %t161 = getelementptr i8, ptr %a.data.154, i64 %t160
  call void @llvm.memcpy.p0.p0.i64(ptr %t161, ptr %a.data.84, i64 %t123, i1 false)
  %t162 = add i64 %t160, %t123  ; past operand 5
  %t163 = getelementptr i8, ptr %a.data.154, i64 %t162
  call void @llvm.memcpy.p0.p0.i64(ptr %t163, ptr %a.data.90, i64 %t130, i1 false)
  %t164 = trunc i64 %t146 to i32
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.153, i32 0
  store i32 %t141, ptr %a1.first.addr.165
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  store i32 %t164, ptr %a1.last.addr.166
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %a.data.154, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr %a.bounds.153, 1
  ret {ptr, ptr} %fat.168
}


; ============================================================
; FUNCTION Signature
  ; [sparrow-s3-signatures.adb:135:4]
; ============================================================
define {ptr, ptr} @sparrow__s3__signatures__signature_s3907317785({ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4) {
entry:
  %secret_key_s12313 = alloca {ptr, ptr}
  %region_s12314 = alloca {ptr, ptr}
  %service_s12315 = alloca {ptr, ptr}
  %stamp_s12316 = alloca {ptr, ptr}
  %canonical_s12317 = alloca {ptr, ptr}
  %day_s12318 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.62 = alloca [2 x i32]  ; bounds for 1 dims
  %day_key_s12319 = alloca {ptr, ptr}
  %region_key_s12320 = alloca {ptr, ptr}
  %service_key_s12321 = alloca {ptr, ptr}
  %signing_key_s12322 = alloca {ptr, ptr}
  %to_sign_s12323 = alloca {ptr, ptr}
  %t153 = alloca i8
  %t168 = alloca i8
  %t183 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L983, label %L982, !prof !1  ; stack extent probe
L982:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L983
L983:
  store {ptr, ptr} %p0, ptr %secret_key_s12313
  store {ptr, ptr} %p1, ptr %region_s12314
  store {ptr, ptr} %p2, ptr %service_s12315
  store {ptr, ptr} %p3, ptr %stamp_s12316
  store {ptr, ptr} %p4, ptr %canonical_s12317
  ; [sparrow-s3-signatures.adb:142:7]
  ; CONST Day : {ptr, ptr}
  ; apply Stamp (symbol)
  %t5 = load {ptr, ptr}, ptr %stamp_s12316
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load {ptr, ptr}, ptr %stamp_s12316
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr.15 = getelementptr inbounds i32, ptr %a.bounds.14, i32 0
  %a1.first.16 = load i32, ptr %a1.first.addr.15
  %t18 = load {ptr, ptr}, ptr %stamp_s12316
  %a.bounds.19 = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %t22 = add i32 0, 7
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.21, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L984, label %L985, !prof !0
L984:
  br label %L986
L986:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; arithmetic overflow
  unreachable
L985:
  %t28 = icmp slt i32 %a1.first.16, %a1.first
  %t29 = icmp sgt i32 %a1.first.16, %a1.last
  %t30 = or i1 %t28, %t29
  %t31 = icmp slt i32 %t25, %a1.first
  %t32 = or i1 %t30, %t31
  %t33 = icmp sgt i32 %t25, %a1.last
  %t34 = or i1 %t32, %t33
  %t35 = icmp sle i32 %a1.first.16, %t25
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L987, label %L988, !prof !0
L987:
  br label %L986  ; slice bound outside array
L988:
  %t37 = sub i32 %a1.first.16, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t37  ; &A (slice'FIRST)
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.16, ptr %a1.first.addr.40
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t25, ptr %a1.last.addr.41
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.44 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = sext i32 %a1.first.47 to i64
  %t51 = sext i32 %a1.last.49 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %stack.now.56 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.57 = ptrtoint ptr %stack.now.56 to i64
  %frame.reaches = sub i64 %stack.now.addr.57, %t55  ; where this frame reaches
  %stack.floor.59 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.60 = icmp ugt i64 %frame.reaches, %stack.floor.59
  br i1 %stack.fits.60, label %L990, label %L989, !prof !1  ; stack extent probe
L989:
  call void @__ada_stack_check(i64 %t55)  ; storage exhaustion check
  br label %L990
L990:
  %t61 = alloca i8, i64 %t55, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t61)
  call void @llvm.memcpy.p0.p0.i64(ptr %t61, ptr %a.data.44, i64 %t55, i1 false)
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.slot.62, i32 0
  store i32 %a1.first.47, ptr %a1.first.addr.63
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.slot.62, i32 1
  store i32 %a1.last.49, ptr %a1.last.addr.64
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t61, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr %a.bounds.slot.62, 1
  store {ptr, ptr} %fat.66, ptr %day_s12318
  ; [sparrow-s3-signatures.adb:143:7]
  ; CONST Day_Key : {ptr, ptr}
  ; apply Hmac (function)
  %t68 = getelementptr [4 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %t68, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr @.bnd16, 1
  %t71 = load {ptr, ptr}, ptr %secret_key_s12313
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.70, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %a.data.77 = extractvalue {ptr, ptr} %fat.70, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %t71, 0
  %t84 = sext i32 %a1.first.74 to i64
  %t85 = sext i32 %a1.last.76 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t90 = sext i32 %a1.first.80 to i64
  %t91 = sext i32 %a1.last.82 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = add i64 %t89, %t95
  %t97 = icmp eq i64 %t89, 0
  %t98 = select i1 %t97, i32 %a1.first.80, i32 %a1.first.74  ; result low (null-left → right's low)
  %t99 = sext i32 %t98 to i64
  %t100 = add i64 %t99, %t96
  %t101 = sub i64 %t100, 1  ; low + total_len - 1
  %t102 = sext i32 %a1.last.82 to i64
  %t103 = select i1 %t97, i64 %t102, i64 %t101  ; result high (null-left → right's high)
  %t104 = icmp ne i64 %t96, 0
  %t106 = sext i32 2147483647 to i64
  %t107 = icmp sgt i64 %t103, %t106
  %t108 = and i1 %t107, %t104  ; upper-bound check (non-null result)
  br i1 %t108, label %L991, label %L992, !prof !0
L991:
  br label %L986  ; catenation result upper bound exceeds index subtype
L992:
  %a.block.bytes = add i64 %t96, 8  ; bounds and elements together
  %a.bounds.110 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.111 = getelementptr i8, ptr %a.bounds.110, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.111, ptr %a.data.77, i64 %t89, i1 false)
  %t112 = getelementptr i8, ptr %a.data.111, i64 %t89
  call void @llvm.memcpy.p0.p0.i64(ptr %t112, ptr %a.data.83, i64 %t95, i1 false)
  %t113 = trunc i64 %t103 to i32
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  store i32 %t98, ptr %a1.first.addr.114
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  store i32 %t113, ptr %a1.last.addr.115
  %fat.data.116 = insertvalue {ptr, ptr} undef, ptr %a.data.111, 0
  %fat.117 = insertvalue {ptr, ptr} %fat.data.116, ptr %a.bounds.110, 1
  %t118 = load {ptr, ptr}, ptr %day_s12318
  %t119 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 0, {ptr, ptr} %fat.117, {ptr, ptr} %t118)
  store {ptr, ptr} %t119, ptr %day_key_s12319  ; the object IS the result
  ; [sparrow-s3-signatures.adb:144:7]
  ; CONST Region_Key : {ptr, ptr}
  ; apply Hmac (function)
  %t121 = load {ptr, ptr}, ptr %day_key_s12319
  %t122 = load {ptr, ptr}, ptr %region_s12314
  %t123 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 0, {ptr, ptr} %t121, {ptr, ptr} %t122)
  store {ptr, ptr} %t123, ptr %region_key_s12320  ; the object IS the result
  ; [sparrow-s3-signatures.adb:145:7]
  ; CONST Service_Key : {ptr, ptr}
  ; apply Hmac (function)
  %t125 = load {ptr, ptr}, ptr %region_key_s12320
  %t126 = load {ptr, ptr}, ptr %service_s12315
  %t127 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 0, {ptr, ptr} %t125, {ptr, ptr} %t126)
  store {ptr, ptr} %t127, ptr %service_key_s12321  ; the object IS the result
  ; [sparrow-s3-signatures.adb:146:7]
  ; CONST Signing_Key : {ptr, ptr}
  ; apply Hmac (function)
  %t129 = load {ptr, ptr}, ptr %service_key_s12321
  %t130 = getelementptr [12 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd17, 1
  %t133 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 0, {ptr, ptr} %t129, {ptr, ptr} %fat.132)
  store {ptr, ptr} %t133, ptr %signing_key_s12322  ; the object IS the result
  ; [sparrow-s3-signatures.adb:147:7]
  ; CONST To_Sign : {ptr, ptr}
  %t134 = getelementptr [16 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.135 = insertvalue {ptr, ptr} undef, ptr %t134, 0
  %fat.136 = insertvalue {ptr, ptr} %fat.data.135, ptr @.bnd18, 1
  %t138 = load {ptr, ptr}, ptr %stamp_s12316
  ; apply Scope (function)
  %t140 = load {ptr, ptr}, ptr %stamp_s12316
  %t141 = load {ptr, ptr}, ptr %region_s12314
  %t142 = load {ptr, ptr}, ptr %service_s12315
  %t143 = call {ptr, ptr} @sparrow__s3__signatures__scope_s3081327883({ptr, ptr} %t140, {ptr, ptr} %t141, {ptr, ptr} %t142)
  ; apply Payload_Hash (function)
  %t145 = load {ptr, ptr}, ptr %canonical_s12317
  %t146 = call {ptr, ptr} @sparrow__s3__signatures__payload_hash_s2511072277({ptr, ptr} %t145)
  %a.bounds.147 = extractvalue {ptr, ptr} %fat.136, 1
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.147, i32 0
  %a1.first.149 = load i32, ptr %a1.first.addr.148
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  %a1.last.151 = load i32, ptr %a1.last.addr.150
  %a.data.152 = extractvalue {ptr, ptr} %fat.136, 0
  store i8 10, ptr %t153
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd19, 1
  %a.bounds.156 = extractvalue {ptr, ptr} %fat.155, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %a.data.161 = extractvalue {ptr, ptr} %fat.155, 0
  %a.bounds.162 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %a.data.167 = extractvalue {ptr, ptr} %t138, 0
  store i8 10, ptr %t168
  %fat.data.169 = insertvalue {ptr, ptr} undef, ptr %t168, 0
  %fat.170 = insertvalue {ptr, ptr} %fat.data.169, ptr @.bnd20, 1
  %a.bounds.171 = extractvalue {ptr, ptr} %fat.170, 1
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds.171, i32 0
  %a1.first.173 = load i32, ptr %a1.first.addr.172
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.171, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %a.data.176 = extractvalue {ptr, ptr} %fat.170, 0
  %a.bounds.177 = extractvalue {ptr, ptr} %t143, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %a.data.182 = extractvalue {ptr, ptr} %t143, 0
  store i8 10, ptr %t183
  %fat.data.184 = insertvalue {ptr, ptr} undef, ptr %t183, 0
  %fat.185 = insertvalue {ptr, ptr} %fat.data.184, ptr @.bnd21, 1
  %a.bounds.186 = extractvalue {ptr, ptr} %fat.185, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %a.data.191 = extractvalue {ptr, ptr} %fat.185, 0
  %a.bounds.192 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.193 = getelementptr inbounds i32, ptr %a.bounds.192, i32 0
  %a1.first.194 = load i32, ptr %a1.first.addr.193
  %a1.last.addr.195 = getelementptr inbounds i32, ptr %a.bounds.192, i32 1
  %a1.last.196 = load i32, ptr %a1.last.addr.195
  %a.data.197 = extractvalue {ptr, ptr} %t146, 0
  %t198 = sext i32 %a1.first.149 to i64
  %t199 = sext i32 %a1.last.151 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = sext i32 %a1.first.158 to i64
  %t205 = sext i32 %a1.last.160 to i64
  %t206 = sub i64 %t205, %t204
  %t207 = add i64 %t206, 1
  %t208 = icmp sgt i64 %t204, %t205
  %t209 = select i1 %t208, i64 0, i64 %t207
  %t210 = add i64 %t203, %t209
  %t211 = sext i32 %a1.first.164 to i64
  %t212 = sext i32 %a1.last.166 to i64
  %t213 = sub i64 %t212, %t211
  %t214 = add i64 %t213, 1
  %t215 = icmp sgt i64 %t211, %t212
  %t216 = select i1 %t215, i64 0, i64 %t214
  %t217 = add i64 %t210, %t216
  %t218 = sext i32 %a1.first.173 to i64
  %t219 = sext i32 %a1.last.175 to i64
  %t220 = sub i64 %t219, %t218
  %t221 = add i64 %t220, 1
  %t222 = icmp sgt i64 %t218, %t219
  %t223 = select i1 %t222, i64 0, i64 %t221
  %t224 = add i64 %t217, %t223
  %t225 = sext i32 %a1.first.179 to i64
  %t226 = sext i32 %a1.last.181 to i64
  %t227 = sub i64 %t226, %t225
  %t228 = add i64 %t227, 1
  %t229 = icmp sgt i64 %t225, %t226
  %t230 = select i1 %t229, i64 0, i64 %t228
  %t231 = add i64 %t224, %t230
  %t232 = sext i32 %a1.first.188 to i64
  %t233 = sext i32 %a1.last.190 to i64
  %t234 = sub i64 %t233, %t232
  %t235 = add i64 %t234, 1
  %t236 = icmp sgt i64 %t232, %t233
  %t237 = select i1 %t236, i64 0, i64 %t235
  %t238 = add i64 %t231, %t237
  %t239 = sext i32 %a1.first.194 to i64
  %t240 = sext i32 %a1.last.196 to i64
  %t241 = sub i64 %t240, %t239
  %t242 = add i64 %t241, 1
  %t243 = icmp sgt i64 %t239, %t240
  %t244 = select i1 %t243, i64 0, i64 %t242
  %t245 = add i64 %t238, %t244
  %t246 = icmp eq i64 %t203, 0
  %t247 = select i1 %t246, i32 %a1.first.158, i32 %a1.first.149  ; result low (null-left → right's low)
  %t248 = icmp eq i64 %t210, 0
  %t249 = select i1 %t248, i32 %a1.first.164, i32 %t247  ; result low (null-left → right's low)
  %t250 = icmp eq i64 %t217, 0
  %t251 = select i1 %t250, i32 %a1.first.173, i32 %t249  ; result low (null-left → right's low)
  %t252 = icmp eq i64 %t224, 0
  %t253 = select i1 %t252, i32 %a1.first.179, i32 %t251  ; result low (null-left → right's low)
  %t254 = icmp eq i64 %t231, 0
  %t255 = select i1 %t254, i32 %a1.first.188, i32 %t253  ; result low (null-left → right's low)
  %t256 = icmp eq i64 %t238, 0
  %t257 = select i1 %t256, i32 %a1.first.194, i32 %t255  ; result low (null-left → right's low)
  %t258 = sext i32 %t257 to i64
  %t259 = add i64 %t258, %t245
  %t260 = sub i64 %t259, 1  ; low + total_len - 1
  %t261 = sext i32 %a1.last.196 to i64
  %t262 = select i1 %t256, i64 %t261, i64 %t260  ; result high (null-left → right's high)
  %t263 = icmp ne i64 %t245, 0
  %t265 = sext i32 2147483647 to i64
  %t266 = icmp sgt i64 %t262, %t265
  %t267 = and i1 %t266, %t263  ; upper-bound check (non-null result)
  br i1 %t267, label %L993, label %L994, !prof !0
L993:
  br label %L986  ; catenation result upper bound exceeds index subtype
L994:
  %a.block.bytes.268 = add i64 %t245, 8  ; bounds and elements together
  %stack.now.269 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.270 = ptrtoint ptr %stack.now.269 to i64
  %frame.reaches.271 = sub i64 %stack.now.addr.270, %a.block.bytes.268  ; where this frame reaches
  %stack.floor.272 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.273 = icmp ugt i64 %frame.reaches.271, %stack.floor.272
  br i1 %stack.fits.273, label %L996, label %L995, !prof !1  ; stack extent probe
L995:
  call void @__ada_stack_check(i64 %a.block.bytes.268)  ; storage exhaustion check
  br label %L996
L996:
  %t274 = alloca i8, i64 %a.block.bytes.268, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t274)
  %a.data.275 = getelementptr i8, ptr %t274, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.275, ptr %a.data.152, i64 %t203, i1 false)
  %t276 = getelementptr i8, ptr %a.data.275, i64 %t203
  call void @llvm.memcpy.p0.p0.i64(ptr %t276, ptr %a.data.161, i64 %t209, i1 false)
  %t277 = add i64 %t203, %t209  ; past operand 2
  %t278 = getelementptr i8, ptr %a.data.275, i64 %t277
  call void @llvm.memcpy.p0.p0.i64(ptr %t278, ptr %a.data.167, i64 %t216, i1 false)
  %t279 = add i64 %t277, %t216  ; past operand 3
  %t280 = getelementptr i8, ptr %a.data.275, i64 %t279
  call void @llvm.memcpy.p0.p0.i64(ptr %t280, ptr %a.data.176, i64 %t223, i1 false)
  %t281 = add i64 %t279, %t223  ; past operand 4
  %t282 = getelementptr i8, ptr %a.data.275, i64 %t281
  call void @llvm.memcpy.p0.p0.i64(ptr %t282, ptr %a.data.182, i64 %t230, i1 false)
  %t283 = add i64 %t281, %t230  ; past operand 5
  %t284 = getelementptr i8, ptr %a.data.275, i64 %t283
  call void @llvm.memcpy.p0.p0.i64(ptr %t284, ptr %a.data.191, i64 %t237, i1 false)
  %t285 = add i64 %t283, %t237  ; past operand 6
  %t286 = getelementptr i8, ptr %a.data.275, i64 %t285
  call void @llvm.memcpy.p0.p0.i64(ptr %t286, ptr %a.data.197, i64 %t244, i1 false)
  %t287 = trunc i64 %t262 to i32
  %a1.first.addr.288 = getelementptr inbounds i32, ptr %t274, i32 0
  store i32 %t257, ptr %a1.first.addr.288
  %a1.last.addr.289 = getelementptr inbounds i32, ptr %t274, i32 1
  store i32 %t287, ptr %a1.last.addr.289
  %fat.data.290 = insertvalue {ptr, ptr} undef, ptr %a.data.275, 0
  %fat.291 = insertvalue {ptr, ptr} %fat.data.290, ptr %t274, 1
  store {ptr, ptr} %fat.291, ptr %to_sign_s12323  ; the object IS the result
  ; [sparrow-s3-signatures.adb:151:7]
  ; RETURN from Signature
  ; apply To_Hex (function)
  ; apply Hmac (function)
  %t293 = load {ptr, ptr}, ptr %signing_key_s12322
  %t294 = load {ptr, ptr}, ptr %to_sign_s12323
  %t295 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s4182252511(i8 0, {ptr, ptr} %t293, {ptr, ptr} %t294)
  %t296 = call {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr} %t295)
  %a.data.297 = extractvalue {ptr, ptr} %t296, 0
  %a.bounds.298 = extractvalue {ptr, ptr} %t296, 1
  %a1.first.addr.299 = getelementptr inbounds i32, ptr %a.bounds.298, i32 0
  %a1.first.300 = load i32, ptr %a1.first.addr.299
  %a1.last.addr.301 = getelementptr inbounds i32, ptr %a.bounds.298, i32 1
  %a1.last.302 = load i32, ptr %a1.last.addr.301
  %t303 = sext i32 %a1.first.300 to i64
  %t304 = sext i32 %a1.last.302 to i64
  %t305 = sub i64 %t304, %t303
  %t306 = add i64 %t305, 1
  %t307 = icmp sgt i64 %t303, %t304
  %t308 = select i1 %t307, i64 0, i64 %t306
  %t309 = mul i64 %t308, 1
  %a.block.bytes.310 = add i64 %t309, 8  ; bounds and elements together
  %a.bounds.311 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.310)
  %a.data.312 = getelementptr i8, ptr %a.bounds.311, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.311, ptr %a.bounds.298, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.312, ptr %a.data.297, i64 %t309, i1 false)
  %fat.data.313 = insertvalue {ptr, ptr} undef, ptr %a.data.312, 0
  %fat.314 = insertvalue {ptr, ptr} %fat.data.313, ptr %a.bounds.311, 1
  ret {ptr, ptr} %fat.314
}


; Package body elaboration
define void @sparrow__s3__signatures___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__s3__signatures__uri_encode_s2889411810.elab  ; Uri_Encode body elaborated
  store i1 true, ptr @sparrow__s3__signatures__amz_date_s3849867844.elab  ; Amz_Date body elaborated
  store i1 true, ptr @sparrow__s3__signatures__payload_hash_s2511072277.elab  ; Payload_Hash body elaborated
  store i1 true, ptr @sparrow__s3__signatures__signed_headers_s2511072277.elab  ; Signed_Headers body elaborated
  store i1 true, ptr @sparrow__s3__signatures__canonical_request_s3907317785.elab  ; Canonical_Request body elaborated
  store i1 true, ptr @sparrow__s3__signatures__scope_s3081327883.elab  ; Scope body elaborated
  store i1 true, ptr @sparrow__s3__signatures__signature_s3907317785.elab  ; Signature body elaborated
  store i1 true, ptr @sparrow__s3__signatures.elab  ; Signatures body elaborated
  ret void
}


; String constants
@sparrow__s3__signatures.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__uri_encode_s2889411810.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__amz_date_s3849867844.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__payload_hash_s2511072277.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__signed_headers_s2511072277.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__canonical_request_s3907317785.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__signature_s3907317785.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__scope_s3081327883.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [16 x i8] c"0123456789ABCDEF", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"T", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [1 x i8] c"Z", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@precedes_s12253.elab = linkonce_odr global i1 false
@exchange_s12256.elab = linkonce_odr global i1 false
@at_position_s12267.elab = linkonce_odr global i1 false
@sift_s12269.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__split_s2816586381.elab = linkonce_odr global i1 false
@sparrow__s3__signatures__canonical_headers_s4293091720.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [1 x i8] c"/", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [13 x i8] c"/aws4_request", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [4 x i8] c"AWS4", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [12 x i8] c"aws4_request", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [16 x i8] c"AWS4-HMAC-SHA256", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1392, label %L1391, !prof !1  ; stack extent probe
L1391:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1392
L1392:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1394, label %L1393, !prof !1
L1393:
  br label %L1395
L1395:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1394:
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
  br label %L1566
L1568:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1567
L1566:
  invoke void @sparrow__strings__finalize_s3860621379(ptr %t1)
          to label %L1570 unwind label %L1569
L1570:
  br label %L1571
L1569:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1568
L1567:
  store i8 1, ptr @__finalize_failed
  br label %L1571
L1571:
  ret void
}

define linkonce_odr void @sparrow__strings__str_unbound.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__strings__adjust_s3860621379(ptr %t1)
  ret void
}

declare i192 @sparrow__times__rfc3339_s3411323312(i64)  ; SEPARATE-boundary callee
declare i64 @sparrow__times__to_microseconds_s2798457269(i64)  ; SEPARATE-boundary callee
declare void @sparrow__strings__finalize_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
declare void @sparrow__strings__adjust_s3860621379(ptr nonnull dereferenceable(24))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 2}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 3}
