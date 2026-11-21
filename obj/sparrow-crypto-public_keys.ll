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

@sparrow__crypto.dl.file.0 = linkonce_odr constant [15 x i8] c"libcrypto.so.3\00"
@sparrow__crypto.dl.file.1 = linkonce_odr constant [13 x i8] c"libcrypto.so\00"
@sparrow__crypto.dl.file.2 = linkonce_odr constant [20 x i8] c"libcrypto-3-x64.dll\00"
@sparrow__crypto.dl.file.3 = linkonce_odr constant [18 x i8] c"libcrypto.3.dylib\00"
@sparrow__crypto.dl.spelled = linkonce_odr constant [69 x i8] c"libcrypto.so.3, libcrypto.so, libcrypto-3-x64.dll, libcrypto.3.dylib\00"
@sparrow__crypto.dl.files = linkonce_odr constant [4 x ptr] [ptr @sparrow__crypto.dl.file.0, ptr @sparrow__crypto.dl.file.1, ptr @sparrow__crypto.dl.file.2, ptr @sparrow__crypto.dl.file.3]
@sparrow__crypto.dl.handles = linkonce_odr global [4 x ptr] zeroinitializer, align 8
@sparrow__crypto.dl = linkonce_odr global { ptr, ptr, ptr, ptr, i64, i64, i32 } { ptr @sparrow__crypto.dl.files, ptr @sparrow__crypto.dl.handles, ptr null, ptr @sparrow__crypto.dl.spelled, i64 4, i64 0, i32 0 }, align 8
@sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603.name = linkonce_odr constant [15 x i8] c"EVP_MD_CTX_new\00"
@sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603.name, ptr @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171.name = linkonce_odr constant [16 x i8] c"EVP_MD_CTX_free\00"
@sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171.name, ptr @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727.name = linkonce_odr constant [27 x i8] c"EVP_PKEY_CTX_new_from_name\00"
@sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727.name, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i64 %p2)
  ret i64 %result
}

@sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462.name = linkonce_odr constant [31 x i8] c"EVP_PKEY_get_utf8_string_param\00"
@sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462(i64 %p0, i64 %p1, i64 %p2, i64 %p3, ptr %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462.name, ptr @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, ptr %p4)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664.name = linkonce_odr constant [16 x i8] c"EVP_PKEY_up_ref\00"
@sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664.name, ptr @sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_free_s3976579171.name = linkonce_odr constant [14 x i8] c"EVP_PKEY_free\00"
@sparrow__crypto__public_keys__evp_pkey_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__public_keys__evp_pkey_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_free_s3976579171.name, ptr @sparrow__crypto__public_keys__evp_pkey_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664.name = linkonce_odr constant [16 x i8] c"EVP_PKEY_get_id\00"
@sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664.name, ptr @sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664.name = linkonce_odr constant [18 x i8] c"EVP_PKEY_get_bits\00"
@sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664.name, ptr @sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664.name = linkonce_odr constant [23 x i8] c"EVP_PKEY_fromdata_init\00"
@sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664.name, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207.name = linkonce_odr constant [18 x i8] c"EVP_PKEY_fromdata\00"
@sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207(i64 %p0, ptr %p1, i32 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207.name, ptr @sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, ptr %p1, i32 %p2, i64 %p3)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171.name = linkonce_odr constant [18 x i8] c"EVP_PKEY_CTX_free\00"
@sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171.name, ptr @sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138.name = linkonce_odr constant [28 x i8] c"EVP_PKEY_new_raw_public_key\00"
@sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138(i32 %p0, i64 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138.name, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i32 %p0, i64 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

@sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774.name = linkonce_odr constant [16 x i8] c"BIO_new_mem_buf\00"
@sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774(i64 %p0, i32 %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774.name, ptr @sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1)
  ret i64 %result
}

@sparrow__crypto__public_keys__bio_free_s2296585664.name = linkonce_odr constant [9 x i8] c"BIO_free\00"
@sparrow__crypto__public_keys__bio_free_s2296585664.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__bio_free_s2296585664(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__bio_free_s2296585664.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__bio_free_s2296585664.name, ptr @sparrow__crypto__public_keys__bio_free_s2296585664.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138.name = linkonce_odr constant [29 x i8] c"EVP_PKEY_new_raw_private_key\00"
@sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138(i32 %p0, i64 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138.name, ptr @sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i32 %p0, i64 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

@sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603.name = linkonce_odr constant [14 x i8] c"ECDSA_SIG_new\00"
@sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603.name, ptr @sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__public_keys__bn_bin2bn_s2632871872.name = linkonce_odr constant [10 x i8] c"BN_bin2bn\00"
@sparrow__crypto__public_keys__bn_bin2bn_s2632871872.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__bn_bin2bn_s2632871872(i64 %p0, i32 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__bn_bin2bn_s2632871872.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__bn_bin2bn_s2632871872.name, ptr @sparrow__crypto__public_keys__bn_bin2bn_s2632871872.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i32 %p1, i64 %p2)
  ret i64 %result
}

@sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636.name = linkonce_odr constant [15 x i8] c"ECDSA_SIG_set0\00"
@sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636(i64 %p0, i64 %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636.name, ptr @sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2)
  ret i32 %result
}

@sparrow__crypto__public_keys__bn_free_s3976579171.name = linkonce_odr constant [8 x i8] c"BN_free\00"
@sparrow__crypto__public_keys__bn_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__public_keys__bn_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__bn_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__bn_free_s3976579171.name, ptr @sparrow__crypto__public_keys__bn_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171.name = linkonce_odr constant [15 x i8] c"ECDSA_SIG_free\00"
@sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171.entry = linkonce_odr global ptr null, align 8
define linkonce_odr void @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171.name, ptr @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  call void %target(i64 %p0)
  ret void
}

@sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216.name = linkonce_odr constant [14 x i8] c"i2d_ECDSA_SIG\00"
@sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216(i64 %p0, ptr %p1) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216.name, ptr @sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, ptr %p1)
  ret i32 %result
}

@sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154.name = linkonce_odr constant [14 x i8] c"d2i_ECDSA_SIG\00"
@sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154(i64 %p0, ptr %p1, i64 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154.name, ptr @sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, ptr %p1, i64 %p2)
  ret i64 %result
}

@sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939.name = linkonce_odr constant [17 x i8] c"ECDSA_SIG_get0_r\00"
@sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939.name, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__crypto__public_keys__bn_bn2binpad_s4115845245.name = linkonce_odr constant [13 x i8] c"BN_bn2binpad\00"
@sparrow__crypto__public_keys__bn_bn2binpad_s4115845245.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245(i64 %p0, i64 %p1, i32 %p2) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245.name, ptr @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i32 %p2)
  ret i32 %result
}

@sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939.name = linkonce_odr constant [17 x i8] c"ECDSA_SIG_get0_s\00"
@sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939(i64 %p0) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939.name, ptr @sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0)
  ret i64 %result
}

@sparrow__crypto__public_keys__evp_sha256_s2588993603.name = linkonce_odr constant [11 x i8] c"EVP_sha256\00"
@sparrow__crypto__public_keys__evp_sha256_s2588993603.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__evp_sha256_s2588993603() uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_sha256_s2588993603.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_sha256_s2588993603.name, ptr @sparrow__crypto__public_keys__evp_sha256_s2588993603.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target()
  ret i64 %result
}

@sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032.name = linkonce_odr constant [21 x i8] c"EVP_DigestVerifyInit\00"
@sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032.name, ptr @sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_digestverify_s2445244728.name = linkonce_odr constant [17 x i8] c"EVP_DigestVerify\00"
@sparrow__crypto__public_keys__evp_digestverify_s2445244728.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_digestverify_s2445244728(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_digestverify_s2445244728.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_digestverify_s2445244728.name, ptr @sparrow__crypto__public_keys__evp_digestverify_s2445244728.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_digestsigninit_s4085335032.name = linkonce_odr constant [19 x i8] c"EVP_DigestSignInit\00"
@sparrow__crypto__public_keys__evp_digestsigninit_s4085335032.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_digestsigninit_s4085335032(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_digestsigninit_s4085335032.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_digestsigninit_s4085335032.name, ptr @sparrow__crypto__public_keys__evp_digestsigninit_s4085335032.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3, i64 %p4)
  ret i32 %result
}

@sparrow__crypto__public_keys__evp_digestsign_s4044211160.name = linkonce_odr constant [15 x i8] c"EVP_DigestSign\00"
@sparrow__crypto__public_keys__evp_digestsign_s4044211160.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i32 @sparrow__crypto__public_keys__evp_digestsign_s4044211160(i64 %p0, i64 %p1, ptr %p2, i64 %p3, i64 %p4) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__evp_digestsign_s4044211160.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__evp_digestsign_s4044211160.name, ptr @sparrow__crypto__public_keys__evp_digestsign_s4044211160.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i32 %target(i64 %p0, i64 %p1, ptr %p2, i64 %p3, i64 %p4)
  ret i32 %result
}

@sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435.name = linkonce_odr constant [20 x i8] c"PEM_read_bio_PUBKEY\00"
@sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435(i64 %p0, i64 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435.name, ptr @sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

@sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435.name = linkonce_odr constant [24 x i8] c"PEM_read_bio_PrivateKey\00"
@sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435.entry = linkonce_odr global ptr null, align 8
define linkonce_odr i64 @sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435(i64 %p0, i64 %p1, i64 %p2, i64 %p3) uwtable {
entry:
  %cached = load atomic ptr, ptr @sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435.entry acquire, align 8
  %bound = icmp ne ptr %cached, null
  br i1 %bound, label %call, label %bind
bind:
  %found = call ptr @__ada_dynamic_bind(ptr @sparrow__crypto.dl, ptr @sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435.name, ptr @sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435.entry)
  br label %call
call:
  %target = phi ptr [ %cached, %entry ], [ %found, %bind ]
  %result = call i64 %target(i64 %p0, i64 %p1, i64 %p2, i64 %p3)
  ret i64 %result
}

; Exception identity globals
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"



; External Ada subprogram declarations
declare i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr})
declare void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr})
declare void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
declare i64 @sparrow__crypto__libcrypto__digest_of_s2582526351(i8)
declare {ptr, ptr} @sparrow__crypto__libcrypto__name_of_s2201832625(i8)
declare i8 @sparrow__crypto__libcrypto__has_kdf_s3862502820({ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__libcrypto__derive_s3889367366({ptr, ptr}, {ptr, ptr}, i32)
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

  ; [sparrow-crypto-public_keys.ads:23:4]

; ============================================================
; FUNCTION Is_Valid
  ; [sparrow-crypto-public_keys.ads:26:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__is_valid_s2280032799(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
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
  %key_s12128 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.ads:26:71]
  ; RETURN from Is_Valid
  ; apply Kind (function)
  %t6 = call i8 @sparrow__crypto__public_keys__kind_s4177502218(ptr %key_s12128)
  %t8 = icmp ne i8 %t6, 0
  %t9 = zext i1 %t8 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t9
}


; ============================================================
; FUNCTION Is_Valid
  ; [sparrow-crypto-public_keys.ads:47:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__is_valid_s3095539029(ptr nonnull readonly dereferenceable(13) %p0) inlinehint {
entry:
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
  %key_s12137 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.ads:47:72]
  ; RETURN from Is_Valid
  ; apply Kind (function)
  %t6 = call i8 @sparrow__crypto__public_keys__kind_s3009508704(ptr %key_s12137)
  %t8 = icmp ne i8 %t6, 0
  %t9 = zext i1 %t8 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t9
}

  ; [sparrow-crypto-public_keys.ads:71:4]
  ; CONST No_Reference : ptr
@sparrow__crypto__public_keys__no_reference = global [13 x i8] zeroinitializer, align 8
  ; [sparrow-crypto-public_keys.ads:82:4]
  ; CONST No_Public_Key : ptr
@sparrow__crypto__public_keys__no_public_key = global [13 x i8] zeroinitializer, align 8
  ; [sparrow-crypto-public_keys.adb:10:4]
  ; CONST EVP_PKEY_RSA : i32
  ; [sparrow-crypto-public_keys.adb:11:4]
  ; CONST EVP_PKEY_EC : i32
  ; [sparrow-crypto-public_keys.adb:12:4]
  ; CONST EVP_PKEY_ED25519 : i32
  ; [sparrow-crypto-public_keys.adb:13:4]
  ; CONST EVP_PKEY_PUBLIC_KEY : i32
  ; [sparrow-crypto-public_keys.adb:15:4]
  ; CONST Minimum_Rsa_Bits : i32

; ============================================================
; FUNCTION EVP_PKEY_CTX_new_from_name
  ; [sparrow-crypto-public_keys.adb:20:4]
; ============================================================
define i64 @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_s3380409645(i64 %p0, {ptr, ptr} %p1, i64 %p2) {
entry:
  %library_s12185 = alloca i64
  %name_s12186 = alloca {ptr, ptr}
  %properties_s12187 = alloca i64
  %name_bytes_s12188 = alloca {ptr, ptr}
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
  store i64 %p0, ptr %library_s12185
  store {ptr, ptr} %p1, ptr %name_s12186
  store i64 %p2, ptr %properties_s12187
  ; [sparrow-crypto-public_keys.adb:21:7]
  ; CONST Name_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %name_s12186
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
  store {ptr, ptr} %fat, ptr %name_bytes_s12188
  ; [sparrow-crypto-public_keys.adb:23:7]
  ; RETURN from EVP_PKEY_CTX_new_from_name
  ; apply EVP_PKEY_CTX_new_from_name_Raw (function)
  %t29 = load i64, ptr %library_s12185
  %t31 = load {ptr, ptr}, ptr %name_bytes_s12188
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = load i64, ptr %properties_s12187
  %t34 = call i64 @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_raw_s4028079727(i64 %t29, i64 %t30, i64 %t33)
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 %t34
}


; ============================================================
; FUNCTION EVP_PKEY_get_utf8_string_param
  ; [sparrow-crypto-public_keys.adb:47:4]
; ============================================================
define i32 @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_s3743736528(i64 %p0, {ptr, ptr} %p1, i64 %p2, i64 %p3, ptr %p4, i32 %__level, i32 %__level_p4) {
entry:
  %key_s12200 = alloca i64
  %name_s12201 = alloca {ptr, ptr}
  %into_s12202 = alloca i64
  %size_s12203 = alloca i64
  %length_s12204.level = alloca i32  ; the actual's accessibility level
  %length_s12204 = alloca ptr
  %name_bytes_s12205 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L10, label %L9, !prof !1  ; stack extent probe
L9:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L10
L10:
  store i64 %p0, ptr %key_s12200
  store {ptr, ptr} %p1, ptr %name_s12201
  store i64 %p2, ptr %into_s12202
  store i64 %p3, ptr %size_s12203
  store i32 %__level_p4, ptr %length_s12204.level  ; the level the caller passed
  store ptr %p4, ptr %length_s12204
  ; [sparrow-crypto-public_keys.adb:48:7]
  ; CONST Name_Bytes : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr %name_s12201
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
  br i1 %stack.fits.22, label %L12, label %L11, !prof !1  ; stack extent probe
L11:
  call void @__ada_stack_check(i64 %t17)  ; storage exhaustion check
  br label %L12
L12:
  %t23 = alloca i8, i64 %t17, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t23)
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %a.data, i64 %t17, i1 false)
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.25
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.26
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %name_bytes_s12205
  ; [sparrow-crypto-public_keys.adb:50:7]
  ; RETURN from EVP_PKEY_get_utf8_string_param
  ; apply EVP_PKEY_get_utf8_string_param_Raw (function)
  %t29 = load i64, ptr %key_s12200
  %t31 = load {ptr, ptr}, ptr %name_bytes_s12205
  %a.data.32 = extractvalue {ptr, ptr} %t31, 0
  %t30 = ptrtoint ptr %a.data.32 to i64  ; 'ADDRESS (array data)
  %t33 = load i64, ptr %into_s12202
  %t34 = load i64, ptr %size_s12203
  %t35 = load ptr, ptr %length_s12204
  %t36 = call i32 @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_raw_s3802885462(i64 %t29, i64 %t30, i64 %t33, i64 %t34, ptr %t35)
  ; bound check omitted: the operands confine the value to int
  ret i32 %t36
}


; ============================================================
; PROCEDURE Adjust
  ; [sparrow-crypto-public_keys.adb:96:4]
; ============================================================
define void @sparrow__crypto__public_keys__adjust_s4059083040(ptr nonnull noalias dereferenceable(13) %p0) {
entry:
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
  %this_s12225 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.adb:98:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12225, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check18
Landthen_check18:
  br i1 %t11, label %Landthen_right16, label %Landthen_done17
Landthen_right16:
  ; apply EVP_PKEY_up_ref (function)
  %t13 = getelementptr i8, ptr %this_s12225, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  %t15 = call i32 @sparrow__crypto__public_keys__evp_pkey_up_ref_s2296585664(i64 %t14)
  %t16 = add i32 0, 1
  %t17 = icmp ne i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br label %Landthen_merge19
Landthen_merge19:
  br label %Landthen_done17
Landthen_done17:
  %t20 = phi i1 [ false, %Landthen_check18 ], [ %t19, %Landthen_merge19 ]
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L20, label %L21  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L20:
  ; [sparrow-crypto-public_keys.adb:99:10]
  ; ASSIGN .Handle :=
  %t24 = getelementptr i8, ptr %this_s12225, i64 4  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t24  ; assignment
  ; [sparrow-crypto-public_keys.adb:100:10]
  ; ASSIGN .Kind :=
  %t27 = getelementptr i8, ptr %this_s12225, i64 12  ; field
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 0, ptr %t27  ; assignment
  br label %L15
L21:
  br label %L15
  ; -- END IF
L15:
  ret void
}


; ============================================================
; PROCEDURE Finalize
  ; [sparrow-crypto-public_keys.adb:104:4]
; ============================================================
define void @sparrow__crypto__public_keys__finalize_s4059083040(ptr nonnull noalias dereferenceable(13) %p0) {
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
  %this_s12226 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.adb:106:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %this_s12226, i64 4  ; field
  %t7 = load i64, ptr %t6  ; .Handle
  %t9 = icmp ne i64 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [sparrow-crypto-public_keys.adb:107:10]
  ; CALL EVP_PKEY_free
  ; apply EVP_PKEY_free (procedure)
  %t13 = getelementptr i8, ptr %this_s12226, i64 4  ; field
  %t14 = load i64, ptr %t13  ; .Handle
  call void @sparrow__crypto__public_keys__evp_pkey_free_s3976579171(i64 %t14)
  ; [sparrow-crypto-public_keys.adb:108:10]
  ; ASSIGN .Handle :=
  %t16 = getelementptr i8, ptr %this_s12226, i64 4  ; field
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %t16  ; assignment
  ; [sparrow-crypto-public_keys.adb:109:10]
  ; ASSIGN .Kind :=
  %t19 = getelementptr i8, ptr %this_s12226, i64 12  ; field
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 0, ptr %t19  ; assignment
  br label %L24
L26:
  br label %L24
  ; -- END IF
L24:
  ret void
}


; ============================================================
; FUNCTION Kind
  ; [sparrow-crypto-public_keys.adb:113:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__kind_s4177502218(ptr nonnull readonly nocapture dereferenceable(13) %p0) inlinehint nounwind uwtable {
entry:
  %key_s12227 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.adb:113:70]
  ; RETURN from Kind
  %t6 = getelementptr i8, ptr %key_s12227, i64 0  ; field
  %t7 = getelementptr i8, ptr %t6, i64 12  ; field
  %t8 = load i8, ptr %t7  ; .Kind
  ; bound check omitted: the operands confine the value to Key_Kind
  ret i8 %t8
}


; ============================================================
; FUNCTION Kind
  ; [sparrow-crypto-public_keys.adb:114:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__kind_s3009508704(ptr nonnull readonly nocapture dereferenceable(13) %p0) inlinehint nounwind uwtable {
entry:
  %key_s12228 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-crypto-public_keys.adb:114:71]
  ; RETURN from Kind
  %t6 = getelementptr i8, ptr %key_s12228, i64 0  ; field
  %t7 = getelementptr i8, ptr %t6, i64 12  ; field
  %t8 = load i8, ptr %t7  ; .Kind
  ; bound check omitted: the operands confine the value to Key_Kind
  ret i8 %t8
}


; ============================================================
; FUNCTION Kind_Of
  ; [sparrow-crypto-public_keys.adb:117:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__kind_of_s3909606425(i64 %p0) {
entry:
  %handle_s12230 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %result_s12231 = alloca i8
  %ss.mark.25 = alloca { ptr, i64, i64 }
  %group_s12232 = alloca [32 x i8], align 4
  %length_s12233 = alloca i64
  %t88 = alloca i1  ; whether the elements agree
  %t128 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L32, label %L31, !prof !1  ; stack extent probe
L31:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L32
L32:
  store i64 %p0, ptr %handle_s12230
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-public_keys.adb:118:7]
  ; VAR Result : i8
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 0, ptr %result_s12231
  ; [sparrow-crypto-public_keys.adb:120:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i64, ptr %handle_s12230
  %t10 = icmp eq i64 %t8, 0
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L34, label %L35  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L34:
  ; [sparrow-crypto-public_keys.adb:121:10]
  ; CALL Clear_Errors
  ; apply Clear_Errors (procedure)
  call void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
  ; [sparrow-crypto-public_keys.adb:122:10]
  ; RETURN from Kind_Of
  ; bound check omitted: the operands confine the value to Key_Kind
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L35:
  br label %L33
  ; -- END IF
L33:
  ; [sparrow-crypto-public_keys.adb:124:7]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply EVP_PKEY_get_id (function)
  %t15 = load i64, ptr %handle_s12230
  %t16 = call i32 @sparrow__crypto__public_keys__evp_pkey_get_id_s2296585664(i64 %t15)
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i32 %t16, label %L40 [ i32 6, label %L37 i32 408, label %L38 i32 1087, label %L39 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L37)
L37:
  ; [sparrow-crypto-public_keys.adb:126:13]
  ; IF statement
  ; -- evaluate condition
  ; apply EVP_PKEY_get_bits (function)
  %t17 = load i64, ptr %handle_s12230
  %t18 = call i32 @sparrow__crypto__public_keys__evp_pkey_get_bits_s2296585664(i64 %t17)
  %t20 = icmp sge i32 %t18, 2048
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L42, label %L43  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L42:
  ; [sparrow-crypto-public_keys.adb:127:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 1, ptr %result_s12231  ; assignment
  br label %L41
L43:
  br label %L41
  ; -- END IF
L41:
  br label %L36
  ; -- alternative #2 body (L38)
L38:
  ; [sparrow-crypto-public_keys.adb:130:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.26 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.26, ptr %ss.mark.25
  ; [sparrow-crypto-public_keys.adb:131:16]
  ; VAR Group : ptr
  call void @llvm.memset.p0.i64(ptr %group_s12232, i8 0, i64 32, i1 false)  ; aggregate components 0 .. 31
  ; [sparrow-crypto-public_keys.adb:132:16]
  ; VAR Length : i64
  %t28 = add i32 0, 0
  ; bound check omitted: the operands confine the value to size_t
  %t29 = sext i32 %t28 to i64
  store i64 %t29, ptr %length_s12233
  ; [sparrow-crypto-public_keys.adb:134:16]
  ; IF statement
  ; -- evaluate condition
  ; apply EVP_PKEY_get_utf8_string_param (function)
  %t30 = load i64, ptr %handle_s12230
  ; apply To_C (function)
  %t31 = getelementptr [5 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t31, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t34 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat)
  %t35 = ptrtoint ptr %group_s12232 to i64  ; 'ADDRESS
  %t36 = add i64 0, 32  ; 'LENGTH (1)
  %t39 = icmp uge i64 %t36, 0
  %t40 = icmp sge i64 %t36, 0
  %t41 = and i1 %t40, %t39
  %t42 = icmp ule i64 %t36, 18446744073709551615
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L46, label %L45, !prof !1
L45:
  br label %L47
L47:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; bound check
  unreachable
L46:
  %t45 = getelementptr i8, ptr %length_s12233, i64 0  ; 'Access
  %t47 = add i32 2, 0  ; static level of the master in hand
  %t48 = add i32 %t47, 1  ; the callee's activation level
  %t49 = add i32 3, 0  ; static level
  %t50 = call i32 @sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_s3743736528(i64 %t30, {ptr, ptr} %t34, i64 %t35, i64 %t36, ptr %t45, i32 %t48, i32 %t49)
  %t51 = add i32 0, 1
  %t52 = icmp eq i32 %t50, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Landthen_check50
Landthen_check50:
  br i1 %t54, label %Landthen_right48, label %Landthen_done49
Landthen_right48:
  ; apply From_C (function)
  %t55 = ptrtoint ptr %group_s12232 to i64  ; 'ADDRESS
  %t56 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t55)
  %t57 = getelementptr [10 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr @.bnd2, 1
  %a.bounds = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t65 = sext i32 %a1.first to i64
  %t66 = sext i32 %a1.last to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.59, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %t76 = sext i32 %a1.first.73 to i64
  %t77 = sext i32 %a1.last.75 to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %t82 = icmp eq i64 %t70, %t81
  %a.data = extractvalue {ptr, ptr} %t56, 0
  %a.data.84 = extractvalue {ptr, ptr} %fat.59, 0
  %t85 = icmp eq i64 %t70, 0
  %t86 = icmp eq i64 %t81, 0
  %t87 = and i1 %t85, %t86
  store i1 %t82, ptr %t88
  br i1 %t82, label %L51, label %L52
L51:
  %t89 = call i32 @memcmp (ptr %a.data, ptr %a.data.84, i64 %t70)
  %t90 = icmp eq i32 %t89, 0
  store i1 %t90, ptr %t88
  br label %L52
L52:
  %t91 = load i1, ptr %t88
  %t92 = or i1 %t87, %t91
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br label %Lorelse_check55
Lorelse_check55:
  br i1 %t94, label %Lorelse_done54, label %Lorelse_right53
Lorelse_right53:
  ; apply From_C (function)
  %t95 = ptrtoint ptr %group_s12232 to i64  ; 'ADDRESS
  %t96 = call {ptr, ptr} @sparrow__strings__from_c_s3378204429(i64 %t95)
  %t97 = getelementptr [5 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.98 = insertvalue {ptr, ptr} undef, ptr %t97, 0
  %fat.99 = insertvalue {ptr, ptr} %fat.data.98, ptr @.bnd3, 1
  %a.bounds.100 = extractvalue {ptr, ptr} %t96, 1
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
  %a.bounds.111 = extractvalue {ptr, ptr} %fat.99, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %t116 = sext i32 %a1.first.113 to i64
  %t117 = sext i32 %a1.last.115 to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = icmp eq i64 %t110, %t121
  %a.data.123 = extractvalue {ptr, ptr} %t96, 0
  %a.data.124 = extractvalue {ptr, ptr} %fat.99, 0
  %t125 = icmp eq i64 %t110, 0
  %t126 = icmp eq i64 %t121, 0
  %t127 = and i1 %t125, %t126
  store i1 %t122, ptr %t128
  br i1 %t122, label %L56, label %L57
L56:
  %t129 = call i32 @memcmp (ptr %a.data.123, ptr %a.data.124, i64 %t110)
  %t130 = icmp eq i32 %t129, 0
  store i1 %t130, ptr %t128
  br label %L57
L57:
  %t131 = load i1, ptr %t128
  %t132 = or i1 %t127, %t131
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br label %Lorelse_merge58
Lorelse_merge58:
  br label %Lorelse_done54
Lorelse_done54:
  %t135 = phi i1 [ true, %Lorelse_check55 ], [ %t134, %Lorelse_merge58 ]
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br label %Landthen_merge59
Landthen_merge59:
  br label %Landthen_done49
Landthen_done49:
  %t138 = phi i1 [ false, %Landthen_check50 ], [ %t137, %Landthen_merge59 ]
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br i1 %t140, label %L60, label %L61  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L60:
  ; [sparrow-crypto-public_keys.adb:138:19]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 2, ptr %result_s12231  ; assignment
  br label %L44
L61:
  br label %L44
  ; -- END IF
L44:
  %ss.mark.held.143 = load { ptr, i64, i64 }, ptr %ss.mark.25
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.143)  ; secondary stack master left
  br label %L36
  ; -- alternative #3 body (L39)
L39:
  ; [sparrow-crypto-public_keys.adb:142:13]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 3, ptr %result_s12231  ; assignment
  br label %L36
  ; -- alternative #4 body (L40)
L40:
  br label %L36
  ; -- END CASE (L36)
L36:
  ; [sparrow-crypto-public_keys.adb:146:7]
  ; IF statement
  ; -- evaluate condition
  %t146 = load i8, ptr %result_s12231, !range !7
  %t148 = icmp eq i8 %t146, 0
  %t149 = zext i1 %t148 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L63, label %L64  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L63:
  ; [sparrow-crypto-public_keys.adb:147:10]
  ; CALL EVP_PKEY_free
  ; apply EVP_PKEY_free (procedure)
  %t151 = load i64, ptr %handle_s12230
  call void @sparrow__crypto__public_keys__evp_pkey_free_s3976579171(i64 %t151)
  ; [sparrow-crypto-public_keys.adb:148:10]
  ; CALL Clear_Errors
  ; apply Clear_Errors (procedure)
  call void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
  br label %L62
L64:
  br label %L62
  ; -- END IF
L62:
  ; [sparrow-crypto-public_keys.adb:150:7]
  ; RETURN from Kind_Of
  %t152 = load i8, ptr %result_s12231, !range !7
  ; bound check omitted: the operands confine the value to Key_Kind
  %ss.mark.held.153 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.153)  ; leaving every secondary stack master
  ret i8 %t152
}


; ============================================================
; FUNCTION Public_From
  ; [sparrow-crypto-public_keys.adb:153:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__public_from_s2739396382(i64 %p0) personality ptr @__ada_personality {
entry:
  %handle_s12235 = alloca i64
  %found_s12236 = alloca i8
  %t15 = alloca i32  ; finalization cursor
  %t17 = alloca ptr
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
  store i64 %p0, ptr %handle_s12235
  ; [sparrow-crypto-public_keys.adb:154:7]
  ; CONST Found : i8
  ; apply Kind_Of (function)
  %t5 = load i64, ptr %handle_s12235
  %t6 = call i8 @sparrow__crypto__public_keys__kind_of_s3909606425(i64 %t5)
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 %t6, ptr %found_s12236
  ; [sparrow-crypto-public_keys.adb:156:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load i8, ptr %found_s12236, !range !7
  %t9 = icmp eq i8 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L68, label %L69  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L68:
  ; [sparrow-crypto-public_keys.adb:157:10]
  ; RETURN from Public_From
  %t12 = call ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr @sparrow__crypto__public_keys__no_public_key, i64 13, i1 false)  ; record return copy
  call void @sparrow__crypto__public_keys__public_key.adjust(ptr %t12)
  ret ptr %t12
L69:
  br label %L67
  ; -- END IF
L67:
  store i32 0, ptr %t15
  %t16 = call ptr @__ada_master_current()
  store ptr %t16, ptr %t17
  br label %L70
L72:
  %t18 = load ptr, ptr %t17
  call void @__ada_master_unwind(ptr %t18)
  br label %L71
L70:
  ; [sparrow-crypto-public_keys.adb:159:7]
  ; RETURN from Public_From
  %t19 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L74 unwind label %L73
L74:
  %t20 = getelementptr i8, ptr %t19, i64 0  ; field
  ; -- the ancestor part, initialized by default
  %t21 = getelementptr i8, ptr %t20, i64 4  ; field
  %t22 = load i64, ptr %handle_s12235
  store i64 %t22, ptr %t21
  %t23 = getelementptr i8, ptr %t20, i64 12  ; field
  %t24 = load i8, ptr %found_s12236, !range !7
  store i8 %t24, ptr %t23
  ret ptr %t19
L73:
  %t25 = landingpad { ptr, i32 }
          cleanup
  br label %L72
L71:
  call void @__ada_reraise()
  unreachable
L75:
  br label %L76
L76:
  %t26 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t26)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Private_From
  ; [sparrow-crypto-public_keys.adb:162:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__private_from_s2195056926(i64 %p0) personality ptr @__ada_personality {
entry:
  %handle_s12238 = alloca i64
  %found_s12239 = alloca i8
  %t7 = alloca i32  ; finalization cursor
  %t9 = alloca ptr
  %t16 = alloca i32  ; finalization cursor
  %t18 = alloca ptr
  %t24 = alloca i32  ; finalization cursor
  %t26 = alloca ptr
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
  store i64 %p0, ptr %handle_s12238
  ; [sparrow-crypto-public_keys.adb:163:7]
  ; CONST Found : i8
  ; apply Kind_Of (function)
  %t5 = load i64, ptr %handle_s12238
  %t6 = call i8 @sparrow__crypto__public_keys__kind_of_s3909606425(i64 %t5)
  ; bound check omitted: the operands confine the value to Key_Kind
  store i8 %t6, ptr %found_s12239
  store i32 0, ptr %t7
  %t8 = call ptr @__ada_master_current()
  store ptr %t8, ptr %t9
  br label %L79
L81:
  %t10 = load ptr, ptr %t9
  call void @__ada_master_unwind(ptr %t10)
  br label %L80
L79:
  ; [sparrow-crypto-public_keys.adb:165:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load i8, ptr %found_s12239, !range !7
  %t13 = icmp eq i8 %t11, 0
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L84, label %L85  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L84:
  store i32 0, ptr %t16
  %t17 = call ptr @__ada_master_current()
  store ptr %t17, ptr %t18
  br label %L86
L88:
  %t19 = load ptr, ptr %t18
  call void @__ada_master_unwind(ptr %t19)
  br label %L87
L86:
  ; [sparrow-crypto-public_keys.adb:166:10]
  ; RETURN from Private_From
  %t20 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L90 unwind label %L89
L90:
  %t21 = getelementptr i8, ptr %t20, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr @sparrow__crypto__public_keys__no_reference, i64 13, i1 false)
  invoke void @sparrow__crypto__public_keys__key_reference.adjust(ptr %t21)
          to label %L91 unwind label %L89
L91:
  ret ptr %t20
L89:
  %t23 = landingpad { ptr, i32 }
          cleanup
  br label %L88
L87:
  br label %L81  ; reraise into the enclosing frame
L92:
  br label %L83
L85:
  br label %L83
  ; -- END IF
L83:
  br label %L93
L80:
  call void @__ada_reraise()
  unreachable
L93:
  store i32 0, ptr %t24
  %t25 = call ptr @__ada_master_current()
  store ptr %t25, ptr %t26
  br label %L94
L96:
  %t27 = load ptr, ptr %t26
  call void @__ada_master_unwind(ptr %t27)
  br label %L95
L94:
  ; [sparrow-crypto-public_keys.adb:168:7]
  ; RETURN from Private_From
  %t28 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L98 unwind label %L97
L98:
  %t29 = getelementptr i8, ptr %t28, i64 0  ; field
  ; -- the ancestor part, initialized by default
  %t30 = getelementptr i8, ptr %t29, i64 4  ; field
  %t31 = load i64, ptr %handle_s12238
  store i64 %t31, ptr %t30
  %t32 = getelementptr i8, ptr %t29, i64 12  ; field
  %t33 = load i8, ptr %found_s12239, !range !7
  store i8 %t33, ptr %t32
  ret ptr %t28
L97:
  %t34 = landingpad { ptr, i32 }
          cleanup
  br label %L96
L95:
  call void @__ada_reraise()
  unreachable
L99:
  br label %L100
L100:
  %t35 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t35)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION From_Data
  ; [sparrow-crypto-public_keys.adb:172:4]
; ============================================================
define i64 @sparrow__crypto__public_keys__from_data_s3944790431({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %name_s12241 = alloca {ptr, ptr}
  %parameters_s12242 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %context_s12243 = alloca i64
  %result_s12244 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L102, label %L101, !prof !1  ; stack extent probe
L101:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L102
L102:
  store {ptr, ptr} %p0, ptr %name_s12241
  store {ptr, ptr} %p1, ptr %parameters_s12242
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-public_keys.adb:173:7]
  ; CONST Context : i64
  ; apply EVP_PKEY_CTX_new_from_name (function)
  ; apply To_C (function)
  %t8 = load {ptr, ptr}, ptr %name_s12241
  %t9 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t8)
  %t11 = call i64 @sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_s3380409645(i64 0, {ptr, ptr} %t9, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t11, ptr %context_s12243
  ; [sparrow-crypto-public_keys.adb:174:7]
  ; VAR Result : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %result_s12244
  ; [sparrow-crypto-public_keys.adb:176:7]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i64, ptr %context_s12243
  %t15 = icmp ne i64 %t13, 0
  %t16 = zext i1 %t15 to i8
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L104, label %L105  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L104:
  ; [sparrow-crypto-public_keys.adb:177:10]
  ; IF statement
  ; -- evaluate condition
  ; apply EVP_PKEY_fromdata_init (function)
  %t18 = load i64, ptr %context_s12243
  %t19 = call i32 @sparrow__crypto__public_keys__evp_pkey_fromdata_init_s2296585664(i64 %t18)
  %t20 = add i32 0, 1
  %t21 = icmp ne i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Lorelse_check109
Lorelse_check109:
  br i1 %t23, label %Lorelse_done108, label %Lorelse_right107
Lorelse_right107:
  ; apply EVP_PKEY_fromdata (function)
  %t24 = load i64, ptr %context_s12243
  %t25 = getelementptr i8, ptr %result_s12244, i64 0  ; 'Access
  %t29 = load {ptr, ptr}, ptr %parameters_s12242
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %t28 = ptrtoint ptr %a.data to i64  ; 'ADDRESS (array data)
  %t31 = call i32 @sparrow__crypto__public_keys__evp_pkey_fromdata_s3805691207(i64 %t24, ptr %t25, i32 134, i64 %t28)
  %t32 = add i32 0, 1
  %t33 = icmp ne i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge110
Lorelse_merge110:
  br label %Lorelse_done108
Lorelse_done108:
  %t36 = phi i1 [ true, %Lorelse_check109 ], [ %t35, %Lorelse_merge110 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [sparrow-crypto-public_keys.adb:180:13]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %result_s12244  ; assignment
  br label %L106
L112:
  br label %L106
  ; -- END IF
L106:
  ; [sparrow-crypto-public_keys.adb:182:10]
  ; CALL EVP_PKEY_CTX_free
  ; apply EVP_PKEY_CTX_free (procedure)
  %t41 = load i64, ptr %context_s12243
  call void @sparrow__crypto__public_keys__evp_pkey_ctx_free_s3976579171(i64 %t41)
  br label %L103
L105:
  br label %L103
  ; -- END IF
L103:
  ; [sparrow-crypto-public_keys.adb:184:7]
  ; RETURN from From_Data
  %t42 = load i64, ptr %result_s12244
  ; bound check omitted: the operands confine the value to ADDRESS
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t42
}


; ============================================================
; FUNCTION Native_Order
  ; [sparrow-crypto-public_keys.adb:188:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__public_keys__native_order_s2511072277({ptr, ptr} %p0) {
entry:
  %number_s12246 = alloca {ptr, ptr}
  %result_s12247 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12248 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %number_s12246
  ; [sparrow-crypto-public_keys.adb:189:7]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %number_s12246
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
  br i1 %t26, label %L115, label %L116, !prof !0
L115:
  br label %L117
L117:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L116:
  %t29 = trunc i64 %t17 to i32
  %t30 = sext i32 1 to i64
  %t31 = sext i32 %t29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = mul i64 %t35, 1
  %t37 = icmp ugt i64 %t36, 2147483647
  br i1 %t37, label %L118, label %L119, !prof !0
L118:
  br label %L120
L120:
  %t38 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t38)  ; array object size exceeds INTEGER range
  unreachable
L119:
  %stack.now.39 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.40 = ptrtoint ptr %stack.now.39 to i64
  %frame.reaches = sub i64 %stack.now.addr.40, %t36  ; where this frame reaches
  %stack.floor.42 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.43 = icmp ugt i64 %frame.reaches, %stack.floor.42
  br i1 %stack.fits.43, label %L122, label %L121, !prof !1  ; stack extent probe
L121:
  call void @__ada_stack_check(i64 %t36)  ; storage exhaustion check
  br label %L122
L122:
  %t44 = alloca i8, i64 %t36, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t44)
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.46
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t29, ptr %a1.last.addr.47
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12247
  ; [sparrow-crypto-public_keys.adb:191:7]
  ; IF statement
  ; -- evaluate condition
  %t51 = icmp ne i8 0, 0
  br i1 %t51, label %L124, label %L125  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L124:
  ; [sparrow-crypto-public_keys.adb:192:10]
  ; ASSIGN Result :=
  %t52 = load {ptr, ptr}, ptr %number_s12246
  %t53 = load {ptr, ptr}, ptr %result_s12247
  %a.data = extractvalue {ptr, ptr} %t53, 0
  %a.bounds.55 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %t60 = sext i32 %a1.first.57 to i64
  %t61 = sext i32 %a1.last.59 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = icmp slt i64 %t65, 0
  %t67 = select i1 %t66, i64 0, i64 %t65
  %a.bounds.68 = extractvalue {ptr, ptr} %t52, 1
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
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %t103 = sext i32 %a1.first.100 to i64
  %t104 = sext i32 %a1.last.102 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = icmp ne i64 %t88, 0
  %t110 = icmp ne i64 %t108, 0
  %t111 = or i1 %t109, %t110
  %t112 = icmp ne i64 %t78, %t98
  %t113 = and i1 %t112, %t111
  br i1 %t113, label %L126, label %L127, !prof !0
L126:
  br label %L117  ; length check failed
L127:
  %a.data.114 = extractvalue {ptr, ptr} %t52, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.114, i64 %t67, i1 false)
  br label %L123
L125:
  ; -- ELSE branch
  ; [sparrow-crypto-public_keys.adb:194:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t115 = load {ptr, ptr}, ptr %result_s12247
  %a.bounds.116 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.118, %a1.last.120
  br i1 %Index.range.null, label %L131, label %L128, !prof !5  ; -> loop.exit / loop.init
L128:
  store i32 %a1.first.118, ptr %index_s12248
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L129
L129:
  %t123 = load i32, ptr %index_s12248
  ; [sparrow-crypto-public_keys.adb:195:13]
  ; ASSIGN indexed/slice :=
  %t124 = load {ptr, ptr}, ptr %result_s12247
  %a.data.125 = extractvalue {ptr, ptr} %t124, 0
  %a.bounds.126 = extractvalue {ptr, ptr} %t124, 1
  %a1.first.addr.127 = getelementptr inbounds i32, ptr %a.bounds.126, i32 0
  %a1.first.128 = load i32, ptr %a1.first.addr.127
  %a1.last.addr.129 = getelementptr inbounds i32, ptr %a.bounds.126, i32 1
  %a1.last.130 = load i32, ptr %a1.last.addr.129
  %t131 = load i32, ptr %index_s12248, !range !8
  %t132 = sext i32 %t131 to i64
  %t133 = sext i32 %a1.first.128 to i64
  %elt.offset = sub nsw i64 %t132, %t133  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.125, i64 %elt.offset  ; &A (I)
  ; apply Number (symbol)
  %t136 = load {ptr, ptr}, ptr %number_s12246
  %a.data.137 = extractvalue {ptr, ptr} %t136, 0
  %a.bounds.138 = extractvalue {ptr, ptr} %t136, 1
  %a1.first.addr.139 = getelementptr inbounds i32, ptr %a.bounds.138, i32 0
  %a1.first.140 = load i32, ptr %a1.first.addr.139
  %a1.last.addr.141 = getelementptr inbounds i32, ptr %a.bounds.138, i32 1
  %a1.last.142 = load i32, ptr %a1.last.addr.141
  %t144 = load {ptr, ptr}, ptr %number_s12246
  %a.bounds.145 = extractvalue {ptr, ptr} %t144, 1
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = load i32, ptr %index_s12248, !range !8
  %t149 = add i32 0, 1
  %t151 = sub nsw i32 %t148, %t149  ; wrapping here is erroneous or impossible
  %t153 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.147, i32 %t151)
  %t154 = extractvalue {i32, i1} %t153, 0
  %t155 = extractvalue {i32, i1} %t153, 1
  br i1 %t155, label %L132, label %L133, !prof !0
L132:
  br label %L117  ; arithmetic overflow
L133:
  %a.last = sext i32 %t154 to i64
  %t157 = sext i32 %a1.first.140 to i64
  %t158 = sext i32 %a1.last.142 to i64
  %index.offset = sub i64 %a.last, %t157  ; index - first
  %t160 = sub i64 %t158, %t157
  %t161 = add i64 %t160, 1
  %t162 = icmp slt i64 %t161, 1
  %index.room = select i1 %t162, i64 0, i64 %t161  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L134, label %L135, !prof !0
L134:
  br label %L117  ; index check failed
L135:
  %t165 = sext i32 %t154 to i64
  %t166 = sext i32 %a1.first.140 to i64
  %elt.offset.167 = sub nsw i64 %t165, %t166  ; index - A'FIRST
  %a.elt.addr.168 = getelementptr inbounds i8, ptr %a.data.137, i64 %elt.offset.167  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.168  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %a.elt.addr  ; assignment
  br label %L130
L130:
  %Index.at.last = icmp eq i32 %t123, %a1.last.120
  br i1 %Index.at.last, label %L131, label %L136  ; -> loop.exit / loop.inc
L136:
  %t171 = add nsw i32 %t123, 1
  store i32 %t171, ptr %index_s12248
  br label %L129
L131:
  br label %L123
  ; -- END IF
L123:
  ; [sparrow-crypto-public_keys.adb:198:7]
  ; RETURN from Native_Order
  %t172 = load {ptr, ptr}, ptr %result_s12247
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
  %a.block.bytes = add i64 %t185, 8  ; bounds and elements together
  %a.bounds.187 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.188 = getelementptr i8, ptr %a.bounds.187, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.187, ptr %a.bounds.174, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.188, ptr %a.data.173, i64 %t185, i1 false)
  %fat.data.189 = insertvalue {ptr, ptr} undef, ptr %a.data.188, 0
  %fat.190 = insertvalue {ptr, ptr} %fat.data.189, ptr %a.bounds.187, 1
  ret {ptr, ptr} %fat.190
}


; ============================================================
; FUNCTION Rsa_Key
  ; [sparrow-crypto-public_keys.adb:201:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__rsa_key_s3216207632({ptr, ptr} %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %modulus_s12249 = alloca {ptr, ptr}
  %exponent_s12250 = alloca {ptr, ptr}
  %n_name_s12251 = alloca {ptr, ptr}
  %e_name_s12252 = alloca {ptr, ptr}
  %n_s12253 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %e_s12254 = alloca {ptr, ptr}
  %a.bounds.slot.58 = alloca [2 x i32]  ; bounds for 1 dims
  %t147 = alloca i32  ; finalization cursor
  %t149 = alloca ptr
  %t155 = alloca [120 x i8]  ; array aggregate (composite elems)
  %t156 = alloca [40 x i8]  ; record aggregate
  %t184 = alloca [40 x i8]  ; record aggregate
  %t212 = alloca [40 x i8]  ; record aggregate
  %a.bounds.slot.226 = alloca [2 x i32]  ; bounds for 1 dims
  %t233 = alloca ptr  ; anonymous object
  store ptr null, ptr %t233
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L138, label %L137, !prof !1  ; stack extent probe
L137:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L138
L138:
  store {ptr, ptr} %p0, ptr %modulus_s12249
  store {ptr, ptr} %p1, ptr %exponent_s12250
  ; [sparrow-crypto-public_keys.adb:202:7]
  ; CONST N_Name : {ptr, ptr}
  ; apply To_C (function)
  %t5 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %t8 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat)
  store {ptr, ptr} %t8, ptr %n_name_s12251  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:203:7]
  ; CONST E_Name : {ptr, ptr}
  ; apply To_C (function)
  %t9 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd5, 1
  %t12 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat.11)
  store {ptr, ptr} %t12, ptr %e_name_s12252  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:204:7]
  ; VAR N : {ptr, ptr}
  ; apply Native_Order (function)
  %t13 = load {ptr, ptr}, ptr %modulus_s12249
  %t14 = call {ptr, ptr} @sparrow__crypto__public_keys__native_order_s2511072277({ptr, ptr} %t13)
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
  %stack.now.27 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.28 = ptrtoint ptr %stack.now.27 to i64
  %frame.reaches = sub i64 %stack.now.addr.28, %t26  ; where this frame reaches
  %stack.floor.30 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.31 = icmp ugt i64 %frame.reaches, %stack.floor.30
  br i1 %stack.fits.31, label %L140, label %L139, !prof !1  ; stack extent probe
L139:
  call void @__ada_stack_check(i64 %t26)  ; storage exhaustion check
  br label %L140
L140:
  %t32 = alloca i8, i64 %t26, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t32)
  call void @llvm.memcpy.p0.p0.i64(ptr %t32, ptr %a.data, i64 %t26, i1 false)
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.34
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.35
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.37, ptr %n_s12253
  ; [sparrow-crypto-public_keys.adb:205:7]
  ; VAR E : {ptr, ptr}
  ; apply Native_Order (function)
  %t38 = load {ptr, ptr}, ptr %exponent_s12250
  %t39 = call {ptr, ptr} @sparrow__crypto__public_keys__native_order_s2511072277({ptr, ptr} %t38)
  %a.data.40 = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first.43 to i64
  %t47 = sext i32 %a1.last.45 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %stack.now.52 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.53 = ptrtoint ptr %stack.now.52 to i64
  %frame.reaches.54 = sub i64 %stack.now.addr.53, %t51  ; where this frame reaches
  %stack.floor.55 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.56 = icmp ugt i64 %frame.reaches.54, %stack.floor.55
  br i1 %stack.fits.56, label %L142, label %L141, !prof !1  ; stack extent probe
L141:
  call void @__ada_stack_check(i64 %t51)  ; storage exhaustion check
  br label %L142
L142:
  %t57 = alloca i8, i64 %t51, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t57)
  call void @llvm.memcpy.p0.p0.i64(ptr %t57, ptr %a.data.40, i64 %t51, i1 false)
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.slot.58, i32 0
  store i32 %a1.first.43, ptr %a1.first.addr.59
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.slot.58, i32 1
  store i32 %a1.last.45, ptr %a1.last.addr.60
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr %a.bounds.slot.58, 1
  store {ptr, ptr} %fat.62, ptr %e_s12254
  ; [sparrow-crypto-public_keys.adb:207:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = load {ptr, ptr}, ptr %modulus_s12249
  %a.bounds.65 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t70 = sext i32 %a1.first.67 to i64
  %t71 = sext i32 %a1.last.69 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = add i32 0, 0
  %t78 = sext i32 %t76 to i64
  %t77 = icmp eq i64 %t75, %t78
  %t79 = zext i1 %t77 to i8
  %t80 = icmp ne i8 %t79, 0
  br label %Lorelse_check146
Lorelse_check146:
  br i1 %t80, label %Lorelse_done145, label %Lorelse_right144
Lorelse_right144:
  %t82 = load {ptr, ptr}, ptr %exponent_s12250
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = sext i32 %a1.first.85 to i64
  %t89 = sext i32 %a1.last.87 to i64
  %t90 = sub i64 %t89, %t88
  %t91 = add i64 %t90, 1
  %t92 = icmp sgt i64 %t88, %t89
  %t93 = select i1 %t92, i64 0, i64 %t91
  %t94 = add i32 0, 0
  %t96 = sext i32 %t94 to i64
  %t95 = icmp eq i64 %t93, %t96
  %t97 = zext i1 %t95 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_merge147
Lorelse_merge147:
  br label %Lorelse_done145
Lorelse_done145:
  %t99 = phi i1 [ true, %Lorelse_check146 ], [ %t98, %Lorelse_merge147 ]
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Lorelse_check150
Lorelse_check150:
  br i1 %t101, label %Lorelse_done149, label %Lorelse_right148
Lorelse_right148:
  %t103 = load {ptr, ptr}, ptr %modulus_s12249
  %a.bounds.104 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = sext i32 %a1.first.106 to i64
  %t110 = sext i32 %a1.last.108 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %t115 = add i32 0, 2048
  %t117 = sext i32 %t115 to i64
  %t116 = icmp sgt i64 %t114, %t117
  %t118 = zext i1 %t116 to i8
  %t119 = icmp ne i8 %t118, 0
  br label %Lorelse_merge151
Lorelse_merge151:
  br label %Lorelse_done149
Lorelse_done149:
  %t120 = phi i1 [ true, %Lorelse_check150 ], [ %t119, %Lorelse_merge151 ]
  %t121 = zext i1 %t120 to i8
  %t122 = icmp ne i8 %t121, 0
  br label %Lorelse_check154
Lorelse_check154:
  br i1 %t122, label %Lorelse_done153, label %Lorelse_right152
Lorelse_right152:
  %t124 = load {ptr, ptr}, ptr %exponent_s12250
  %a.bounds.125 = extractvalue {ptr, ptr} %t124, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = sext i32 %a1.first.127 to i64
  %t131 = sext i32 %a1.last.129 to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = add i32 0, 8
  %t138 = sext i32 %t136 to i64
  %t137 = icmp sgt i64 %t135, %t138
  %t139 = zext i1 %t137 to i8
  %t140 = icmp ne i8 %t139, 0
  br label %Lorelse_merge155
Lorelse_merge155:
  br label %Lorelse_done153
Lorelse_done153:
  %t141 = phi i1 [ true, %Lorelse_check154 ], [ %t140, %Lorelse_merge155 ]
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br i1 %t143, label %L156, label %L157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L156:
  ; [sparrow-crypto-public_keys.adb:209:10]
  ; RETURN from Rsa_Key
  %t144 = call ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t144, ptr @sparrow__crypto__public_keys__no_public_key, i64 13, i1 false)  ; record return copy
  call void @sparrow__crypto__public_keys__public_key.adjust(ptr %t144)
  ret ptr %t144
L157:
  br label %L143
  ; -- END IF
L143:
  store i32 0, ptr %t147
  %t148 = call ptr @__ada_master_current()
  store ptr %t148, ptr %t149
  br label %L158
L160:
  %t150 = load ptr, ptr %t149
  call void @__ada_master_unwind(ptr %t150)
  br label %L159
L158:
  ; [sparrow-crypto-public_keys.adb:211:7]
  ; RETURN from Rsa_Key
  %t151 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L162 unwind label %L161
L162:
  ; apply Public_From (function)
  ; apply From_Data (function)
  %t152 = getelementptr [3 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.153 = insertvalue {ptr, ptr} undef, ptr %t152, 0
  %fat.154 = insertvalue {ptr, ptr} %fat.data.153, ptr @.bnd6, 1
  %t157 = getelementptr i8, ptr %t156, i64 0  ; field
  %t159 = load {ptr, ptr}, ptr %n_name_s12251
  %a.data.160 = extractvalue {ptr, ptr} %t159, 0
  %t158 = ptrtoint ptr %a.data.160 to i64  ; 'ADDRESS (array data)
  store i64 %t158, ptr %t157
  %t161 = getelementptr i8, ptr %t156, i64 8  ; field
  store i32 2, ptr %t161
  %t163 = getelementptr i8, ptr %t156, i64 16  ; field
  %t165 = load {ptr, ptr}, ptr %n_s12253
  %a.data.166 = extractvalue {ptr, ptr} %t165, 0
  %t164 = ptrtoint ptr %a.data.166 to i64  ; 'ADDRESS (array data)
  store i64 %t164, ptr %t163
  %t167 = getelementptr i8, ptr %t156, i64 24  ; field
  %t169 = load {ptr, ptr}, ptr %n_s12253
  %a.bounds.170 = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %a.bounds.170, i32 0
  %a1.first.172 = load i32, ptr %a1.first.addr.171
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.170, i32 1
  %a1.last.174 = load i32, ptr %a1.last.addr.173
  %t175 = sext i32 %a1.first.172 to i64
  %t176 = sext i32 %a1.last.174 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  store i64 %t180, ptr %t167
  %t181 = getelementptr i8, ptr %t156, i64 32  ; field
  %t182 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t182, ptr %t181
  %t183 = getelementptr i8, ptr %t155, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t183, ptr %t156, i64 40, i1 false)
  %t185 = getelementptr i8, ptr %t184, i64 0  ; field
  %t187 = load {ptr, ptr}, ptr %e_name_s12252
  %a.data.188 = extractvalue {ptr, ptr} %t187, 0
  %t186 = ptrtoint ptr %a.data.188 to i64  ; 'ADDRESS (array data)
  store i64 %t186, ptr %t185
  %t189 = getelementptr i8, ptr %t184, i64 8  ; field
  store i32 2, ptr %t189
  %t191 = getelementptr i8, ptr %t184, i64 16  ; field
  %t193 = load {ptr, ptr}, ptr %e_s12254
  %a.data.194 = extractvalue {ptr, ptr} %t193, 0
  %t192 = ptrtoint ptr %a.data.194 to i64  ; 'ADDRESS (array data)
  store i64 %t192, ptr %t191
  %t195 = getelementptr i8, ptr %t184, i64 24  ; field
  %t197 = load {ptr, ptr}, ptr %e_s12254
  %a.bounds.198 = extractvalue {ptr, ptr} %t197, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = sext i32 %a1.first.200 to i64
  %t204 = sext i32 %a1.last.202 to i64
  %t205 = sub i64 %t204, %t203
  %t206 = add i64 %t205, 1
  %t207 = icmp sgt i64 %t203, %t204
  %t208 = select i1 %t207, i64 0, i64 %t206
  store i64 %t208, ptr %t195
  %t209 = getelementptr i8, ptr %t184, i64 32  ; field
  %t210 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t210, ptr %t209
  %t211 = getelementptr i8, ptr %t155, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t211, ptr %t184, i64 40, i1 false)
  %t213 = getelementptr i8, ptr %t212, i64 0  ; field
  store i64 0, ptr %t213
  %t215 = getelementptr i8, ptr %t212, i64 8  ; field
  %t216 = add i32 0, 0
  store i32 %t216, ptr %t215
  %t217 = getelementptr i8, ptr %t212, i64 16  ; field
  store i64 0, ptr %t217
  %t219 = getelementptr i8, ptr %t212, i64 24  ; field
  %t220 = add i64 0, 0
  store i64 %t220, ptr %t219
  %t221 = getelementptr i8, ptr %t212, i64 32  ; field
  %t222 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t222, ptr %t221
  %t223 = getelementptr i8, ptr %t155, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t223, ptr %t212, i64 40, i1 false)
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 0
  store i32 1, ptr %a1.first.addr.227
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.slot.226, i32 1
  store i32 3, ptr %a1.last.addr.228
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %t155, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr %a.bounds.slot.226, 1
  %t231 = invoke i64 @sparrow__crypto__public_keys__from_data_s3944790431({ptr, ptr} %fat.154, {ptr, ptr} %fat.230)
          to label %L163 unwind label %L161
L163:
  %t232 = invoke ptr @sparrow__crypto__public_keys__public_from_s2739396382(i64 %t231)
          to label %L164 unwind label %L161
L164:
  store ptr %t232, ptr %t233
  store i32 1, ptr %t147
  call void @llvm.memcpy.p0.p0.i64(ptr %t151, ptr %t232, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t233
  store i32 0, ptr %t147
  ret ptr %t151
L161:
  %t235 = landingpad { ptr, i32 }
          cleanup
  br label %L160
L159:
  call void @__ada_reraise()
  unreachable
L165:
  br label %L166
L166:
  %t236 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t236)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Ec_P256_Key
  ; [sparrow-crypto-public_keys.adb:220:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__ec_p256_key_s3216207632({ptr, ptr} %p0, {ptr, ptr} %p1) personality ptr @__ada_personality {
entry:
  %x_s12255 = alloca {ptr, ptr}
  %y_s12256 = alloca {ptr, ptr}
  %group_name_s12257 = alloca {ptr, ptr}
  %point_name_s12258 = alloca {ptr, ptr}
  %group_s12259 = alloca {ptr, ptr}
  %point_s12260 = alloca {ptr, ptr}
  %t25 = alloca i8
  %t133 = alloca i32  ; finalization cursor
  %t135 = alloca ptr
  %t141 = alloca [120 x i8]  ; array aggregate (composite elems)
  %t142 = alloca [40 x i8]  ; record aggregate
  %t174 = alloca [40 x i8]  ; record aggregate
  %t202 = alloca [40 x i8]  ; record aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t223 = alloca ptr  ; anonymous object
  store ptr null, ptr %t223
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
  store {ptr, ptr} %p0, ptr %x_s12255
  store {ptr, ptr} %p1, ptr %y_s12256
  ; [sparrow-crypto-public_keys.adb:221:7]
  ; CONST Group_Name : {ptr, ptr}
  ; apply To_C (function)
  %t5 = getelementptr [5 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %t8 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat)
  store {ptr, ptr} %t8, ptr %group_name_s12257  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:222:7]
  ; CONST Point_Name : {ptr, ptr}
  ; apply To_C (function)
  %t9 = getelementptr [3 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd8, 1
  %t12 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat.11)
  store {ptr, ptr} %t12, ptr %point_name_s12258  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:223:7]
  ; CONST Group : {ptr, ptr}
  ; apply To_C (function)
  %t13 = getelementptr [5 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.14 = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat.15 = insertvalue {ptr, ptr} %fat.data.14, ptr @.bnd9, 1
  %t16 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %fat.15)
  store {ptr, ptr} %t16, ptr %group_s12259  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:224:7]
  ; CONST Point : {ptr, ptr}
  %t18 = add i32 0, 4
  %t19 = icmp slt i32 %t18, 0
  br i1 %t19, label %L171, label %L169, !prof !0
L169:
  %t20 = icmp sgt i32 %t18, 255
  br i1 %t20, label %L171, label %L170, !prof !0
L171:
  br label %L172
L172:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; 'VAL
  unreachable
L170:
  %t22 = trunc i32 %t18 to i8
  %t23 = load {ptr, ptr}, ptr %x_s12255
  %t24 = load {ptr, ptr}, ptr %y_s12256
  store i8 %t22, ptr %t25
  %fat.data.26 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.27 = insertvalue {ptr, ptr} %fat.data.26, ptr @.bnd10, 1
  %a.bounds = extractvalue {ptr, ptr} %fat.27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.27, 0
  %a.bounds.34 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %a1.last.addr.37 = getelementptr inbounds i32, ptr %a.bounds.34, i32 1
  %a1.last.38 = load i32, ptr %a1.last.addr.37
  %a.data.39 = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %a.data.45 = extractvalue {ptr, ptr} %t24, 0
  %t46 = sext i32 %a1.first to i64
  %t47 = sext i32 %a1.last to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = sext i32 %a1.first.36 to i64
  %t53 = sext i32 %a1.last.38 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = add i64 %t51, %t57
  %t59 = sext i32 %a1.first.42 to i64
  %t60 = sext i32 %a1.last.44 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = add i64 %t58, %t64
  %t67 = sext i32 1 to i64
  %t68 = add i64 %t67, %t65
  %t69 = sub i64 %t68, 1  ; low + total_len - 1
  %t70 = icmp ne i64 %t65, 0
  %t72 = sext i32 2147483647 to i64
  %t73 = icmp sgt i64 %t69, %t72
  %t74 = and i1 %t73, %t70  ; upper-bound check (non-null result)
  br i1 %t74, label %L173, label %L174, !prof !0
L173:
  br label %L172  ; catenation result upper bound exceeds index subtype
L174:
  %a.block.bytes = add i64 %t65, 8  ; bounds and elements together
  %stack.now.76 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.77 = ptrtoint ptr %stack.now.76 to i64
  %frame.reaches = sub i64 %stack.now.addr.77, %a.block.bytes  ; where this frame reaches
  %stack.floor.79 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.80 = icmp ugt i64 %frame.reaches, %stack.floor.79
  br i1 %stack.fits.80, label %L176, label %L175, !prof !1  ; stack extent probe
L175:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L176
L176:
  %t81 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t81)
  %a.data.82 = getelementptr i8, ptr %t81, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.82, ptr %a.data, i64 %t51, i1 false)
  %t83 = getelementptr i8, ptr %a.data.82, i64 %t51
  call void @llvm.memcpy.p0.p0.i64(ptr %t83, ptr %a.data.39, i64 %t57, i1 false)
  %t84 = add i64 %t51, %t57  ; past operand 2
  %t85 = getelementptr i8, ptr %a.data.82, i64 %t84
  call void @llvm.memcpy.p0.p0.i64(ptr %t85, ptr %a.data.45, i64 %t64, i1 false)
  %t86 = trunc i64 %t69 to i32
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %t81, i32 0
  store i32 1, ptr %a1.first.addr.87
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %t81, i32 1
  store i32 %t86, ptr %a1.last.addr.88
  %fat.data.89 = insertvalue {ptr, ptr} undef, ptr %a.data.82, 0
  %fat.90 = insertvalue {ptr, ptr} %fat.data.89, ptr %t81, 1
  store {ptr, ptr} %fat.90, ptr %point_s12260  ; the object IS the result
  ; [sparrow-crypto-public_keys.adb:226:7]
  ; IF statement
  ; -- evaluate condition
  %t92 = load {ptr, ptr}, ptr %x_s12255
  %a.bounds.93 = extractvalue {ptr, ptr} %t92, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = sext i32 %a1.first.95 to i64
  %t99 = sext i32 %a1.last.97 to i64
  %t100 = sub i64 %t99, %t98
  %t101 = add i64 %t100, 1
  %t102 = icmp sgt i64 %t98, %t99
  %t103 = select i1 %t102, i64 0, i64 %t101
  %t104 = add i32 0, 32
  %t106 = sext i32 %t104 to i64
  %t105 = icmp ne i64 %t103, %t106
  %t107 = zext i1 %t105 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_check180
Lorelse_check180:
  br i1 %t108, label %Lorelse_done179, label %Lorelse_right178
Lorelse_right178:
  %t110 = load {ptr, ptr}, ptr %y_s12256
  %a.bounds.111 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.111, i32 0
  %a1.first.113 = load i32, ptr %a1.first.addr.112
  %a1.last.addr.114 = getelementptr inbounds i32, ptr %a.bounds.111, i32 1
  %a1.last.115 = load i32, ptr %a1.last.addr.114
  %t116 = sext i32 %a1.first.113 to i64
  %t117 = sext i32 %a1.last.115 to i64
  %t118 = sub i64 %t117, %t116
  %t119 = add i64 %t118, 1
  %t120 = icmp sgt i64 %t116, %t117
  %t121 = select i1 %t120, i64 0, i64 %t119
  %t122 = add i32 0, 32
  %t124 = sext i32 %t122 to i64
  %t123 = icmp ne i64 %t121, %t124
  %t125 = zext i1 %t123 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Lorelse_merge181
Lorelse_merge181:
  br label %Lorelse_done179
Lorelse_done179:
  %t127 = phi i1 [ true, %Lorelse_check180 ], [ %t126, %Lorelse_merge181 ]
  %t128 = zext i1 %t127 to i8
  %t129 = icmp ne i8 %t128, 0
  br i1 %t129, label %L182, label %L183  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L182:
  ; [sparrow-crypto-public_keys.adb:227:10]
  ; RETURN from Ec_P256_Key
  %t130 = call ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t130, ptr @sparrow__crypto__public_keys__no_public_key, i64 13, i1 false)  ; record return copy
  call void @sparrow__crypto__public_keys__public_key.adjust(ptr %t130)
  ret ptr %t130
L183:
  br label %L177
  ; -- END IF
L177:
  store i32 0, ptr %t133
  %t134 = call ptr @__ada_master_current()
  store ptr %t134, ptr %t135
  br label %L184
L186:
  %t136 = load ptr, ptr %t135
  call void @__ada_master_unwind(ptr %t136)
  br label %L185
L184:
  ; [sparrow-crypto-public_keys.adb:229:7]
  ; RETURN from Ec_P256_Key
  %t137 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L188 unwind label %L187
L188:
  ; apply Public_From (function)
  ; apply From_Data (function)
  %t138 = getelementptr [2 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.139 = insertvalue {ptr, ptr} undef, ptr %t138, 0
  %fat.140 = insertvalue {ptr, ptr} %fat.data.139, ptr @.bnd11, 1
  %t143 = getelementptr i8, ptr %t142, i64 0  ; field
  %t145 = load {ptr, ptr}, ptr %group_name_s12257
  %a.data.146 = extractvalue {ptr, ptr} %t145, 0
  %t144 = ptrtoint ptr %a.data.146 to i64  ; 'ADDRESS (array data)
  store i64 %t144, ptr %t143
  %t147 = getelementptr i8, ptr %t142, i64 8  ; field
  store i32 4, ptr %t147
  %t149 = getelementptr i8, ptr %t142, i64 16  ; field
  %t151 = load {ptr, ptr}, ptr %group_s12259
  %a.data.152 = extractvalue {ptr, ptr} %t151, 0
  %t150 = ptrtoint ptr %a.data.152 to i64  ; 'ADDRESS (array data)
  store i64 %t150, ptr %t149
  %t153 = getelementptr i8, ptr %t142, i64 24  ; field
  %t155 = load {ptr, ptr}, ptr %group_s12259
  %a.bounds.156 = extractvalue {ptr, ptr} %t155, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %t161 = sext i32 %a1.first.158 to i64
  %t162 = sext i32 %a1.last.160 to i64
  %t163 = sub i64 %t162, %t161
  %t164 = add i64 %t163, 1
  %t165 = icmp sgt i64 %t161, %t162
  %t166 = select i1 %t165, i64 0, i64 %t164
  %t167 = add i32 0, 1
  %t169 = sext i32 %t167 to i64
  %t170 = sub i64 %t166, %t169
  store i64 %t170, ptr %t153
  %t171 = getelementptr i8, ptr %t142, i64 32  ; field
  %t172 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t172, ptr %t171
  %t173 = getelementptr i8, ptr %t141, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t173, ptr %t142, i64 40, i1 false)
  %t175 = getelementptr i8, ptr %t174, i64 0  ; field
  %t177 = load {ptr, ptr}, ptr %point_name_s12258
  %a.data.178 = extractvalue {ptr, ptr} %t177, 0
  %t176 = ptrtoint ptr %a.data.178 to i64  ; 'ADDRESS (array data)
  store i64 %t176, ptr %t175
  %t179 = getelementptr i8, ptr %t174, i64 8  ; field
  store i32 5, ptr %t179
  %t181 = getelementptr i8, ptr %t174, i64 16  ; field
  %t183 = load {ptr, ptr}, ptr %point_s12260
  %a.data.184 = extractvalue {ptr, ptr} %t183, 0
  %t182 = ptrtoint ptr %a.data.184 to i64  ; 'ADDRESS (array data)
  store i64 %t182, ptr %t181
  %t185 = getelementptr i8, ptr %t174, i64 24  ; field
  %t187 = load {ptr, ptr}, ptr %point_s12260
  %a.bounds.188 = extractvalue {ptr, ptr} %t187, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = sext i32 %a1.first.190 to i64
  %t194 = sext i32 %a1.last.192 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  store i64 %t198, ptr %t185
  %t199 = getelementptr i8, ptr %t174, i64 32  ; field
  %t200 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t200, ptr %t199
  %t201 = getelementptr i8, ptr %t141, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t201, ptr %t174, i64 40, i1 false)
  %t203 = getelementptr i8, ptr %t202, i64 0  ; field
  store i64 0, ptr %t203
  %t205 = getelementptr i8, ptr %t202, i64 8  ; field
  %t206 = add i32 0, 0
  store i32 %t206, ptr %t205
  %t207 = getelementptr i8, ptr %t202, i64 16  ; field
  store i64 0, ptr %t207
  %t209 = getelementptr i8, ptr %t202, i64 24  ; field
  %t210 = add i64 0, 0
  store i64 %t210, ptr %t209
  %t211 = getelementptr i8, ptr %t202, i64 32  ; field
  %t212 = add i64 0, 18446744073709551615  ; Last'LAST
  store i64 %t212, ptr %t211
  %t213 = getelementptr i8, ptr %t141, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t213, ptr %t202, i64 40, i1 false)
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 3, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %t141, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.slot, 1
  %t221 = invoke i64 @sparrow__crypto__public_keys__from_data_s3944790431({ptr, ptr} %fat.140, {ptr, ptr} %fat.220)
          to label %L189 unwind label %L187
L189:
  %t222 = invoke ptr @sparrow__crypto__public_keys__public_from_s2739396382(i64 %t221)
          to label %L190 unwind label %L187
L190:
  store ptr %t222, ptr %t223
  store i32 1, ptr %t133
  call void @llvm.memcpy.p0.p0.i64(ptr %t137, ptr %t222, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t223
  store i32 0, ptr %t133
  ret ptr %t137
L187:
  %t225 = landingpad { ptr, i32 }
          cleanup
  br label %L186
L185:
  call void @__ada_reraise()
  unreachable
L191:
  br label %L192
L192:
  %t226 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t226)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Ed25519_Key
  ; [sparrow-crypto-public_keys.adb:238:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__ed25519_key_s2352694566({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %x_s12261 = alloca {ptr, ptr}
  %t26 = alloca i32  ; finalization cursor
  %t28 = alloca ptr
  %t50 = alloca ptr  ; anonymous object
  store ptr null, ptr %t50
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L194, label %L193, !prof !1  ; stack extent probe
L193:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L194
L194:
  store {ptr, ptr} %p0, ptr %x_s12261
  ; [sparrow-crypto-public_keys.adb:240:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %x_s12261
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
  %t18 = add i32 0, 32
  %t20 = sext i32 %t18 to i64
  %t19 = icmp ne i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L196, label %L197  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L196:
  ; [sparrow-crypto-public_keys.adb:241:10]
  ; RETURN from Ed25519_Key
  %t23 = call ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr @sparrow__crypto__public_keys__no_public_key, i64 13, i1 false)  ; record return copy
  call void @sparrow__crypto__public_keys__public_key.adjust(ptr %t23)
  ret ptr %t23
L197:
  br label %L195
  ; -- END IF
L195:
  store i32 0, ptr %t26
  %t27 = call ptr @__ada_master_current()
  store ptr %t27, ptr %t28
  br label %L198
L200:
  %t29 = load ptr, ptr %t28
  call void @__ada_master_unwind(ptr %t29)
  br label %L199
L198:
  ; [sparrow-crypto-public_keys.adb:243:7]
  ; RETURN from Ed25519_Key
  %t30 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L202 unwind label %L201
L202:
  ; apply Public_From (function)
  ; apply EVP_PKEY_new_raw_public_key (function)
  ; apply Start_Of (function)
  %t33 = load {ptr, ptr}, ptr %x_s12261
  %t34 = invoke i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t33)
          to label %L203 unwind label %L201
L203:
  %t35 = add i32 0, 32
  %t38 = zext i32 %t35 to i64
  %t39 = icmp uge i64 %t38, 0
  %t40 = icmp sge i32 %t35, 0
  %t41 = and i1 %t40, %t39
  %t42 = icmp ule i64 %t38, 18446744073709551615
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L205, label %L204, !prof !1
L204:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  %t45 = inttoptr i64 %t44 to ptr
  store ptr %t45, ptr @__current_exception  ; bound check
  %t46 = load ptr, ptr @__pending_detail
  store ptr %t46, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L200
L205:
  %t47 = sext i32 %t35 to i64
  %t48 = invoke i64 @sparrow__crypto__public_keys__evp_pkey_new_raw_public_key_s2181750138(i32 1087, i64 0, i64 %t34, i64 %t47)
          to label %L206 unwind label %L201
L206:
  %t49 = invoke ptr @sparrow__crypto__public_keys__public_from_s2739396382(i64 %t48)
          to label %L207 unwind label %L201
L207:
  store ptr %t49, ptr %t50
  store i32 1, ptr %t26
  call void @llvm.memcpy.p0.p0.i64(ptr %t30, ptr %t49, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t50
  store i32 0, ptr %t26
  ret ptr %t30
L201:
  %t52 = landingpad { ptr, i32 }
          cleanup
  br label %L200
L199:
  call void @__ada_reraise()
  unreachable
L208:
  br label %L209
L209:
  %t53 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t53)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Read_Pem
  ; [sparrow-crypto-public_keys.adb:250:4]
; ============================================================
define i64 @sparrow__crypto__public_keys__read_pem_s2536337395({ptr, ptr} %p0, ptr %p1) {
entry:
  %text_s12264 = alloca {ptr, ptr}
  %reader_s12265 = alloca ptr
  %bio_s12266 = alloca i64
  %result_s12267 = alloca i64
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
  store {ptr, ptr} %p0, ptr %text_s12264
  store ptr %p1, ptr %reader_s12265
  ; [sparrow-crypto-public_keys.adb:252:7]
  ; VAR Bio : i64
  ; [sparrow-crypto-public_keys.adb:253:7]
  ; VAR Result : i64
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 0, ptr %result_s12267
  ; [sparrow-crypto-public_keys.adb:255:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %text_s12264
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
  %t19 = add i32 0, 0
  %t21 = sext i32 %t19 to i64
  %t20 = icmp eq i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Lorelse_check215
Lorelse_check215:
  br i1 %t23, label %Lorelse_done214, label %Lorelse_right213
Lorelse_right213:
  %t25 = load {ptr, ptr}, ptr %text_s12264
  %a.bounds.26 = extractvalue {ptr, ptr} %t25, 1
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
  %t37 = add i32 0, 1000000
  %t39 = sext i32 %t37 to i64
  %t38 = icmp sgt i64 %t36, %t39
  %t40 = zext i1 %t38 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Lorelse_merge216
Lorelse_merge216:
  br label %Lorelse_done214
Lorelse_done214:
  %t42 = phi i1 [ true, %Lorelse_check215 ], [ %t41, %Lorelse_merge216 ]
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L217, label %L218  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L217:
  ; [sparrow-crypto-public_keys.adb:256:10]
  ; RETURN from Read_Pem
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 0
L218:
  br label %L212
  ; -- END IF
L212:
  ; [sparrow-crypto-public_keys.adb:258:7]
  ; ASSIGN Bio :=
  ; apply BIO_new_mem_buf (function)
  ; apply Start_Of (function)
  %t46 = load {ptr, ptr}, ptr %text_s12264
  %t47 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t46)
  ; apply int (type conversion)
  %t49 = load {ptr, ptr}, ptr %text_s12264
  %a.bounds.50 = extractvalue {ptr, ptr} %t49, 1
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
  %t63 = sext i32 -2147483648 to i64
  %t64 = sext i32 2147483647 to i64
  %t65 = icmp sge i64 %t60, %t63
  %t66 = icmp sle i64 %t60, %t64
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L220, label %L219, !prof !1
L219:
  br label %L221
L221:
  %t68 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t68)  ; bound check
  unreachable
L220:
  %t69 = trunc i64 %t60 to i32
  %t70 = call i64 @sparrow__crypto__public_keys__bio_new_mem_buf_s3292390774(i64 %t47, i32 %t69)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t70, ptr %bio_s12266  ; assignment
  ; [sparrow-crypto-public_keys.adb:259:7]
  ; IF statement
  ; -- evaluate condition
  %t72 = load i64, ptr %bio_s12266
  %t74 = icmp ne i64 %t72, 0
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L223, label %L224  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L223:
  ; [sparrow-crypto-public_keys.adb:260:10]
  ; ASSIGN Result :=
  ; apply Reader (symbol)
  %t77 = load ptr, ptr %reader_s12265
  %t78 = icmp eq ptr %t77, null
  br i1 %t78, label %L225, label %L226, !prof !0
L225:
  br label %L221  ; access check (null dereference)
L226:
  %t79 = load i64, ptr %bio_s12266
  %t83 = call i64 %t77(i64 %t79, i64 0, i64 0, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t83, ptr %result_s12267  ; assignment
  ; [sparrow-crypto-public_keys.adb:261:10]
  ; IF statement
  ; -- evaluate condition
  ; apply BIO_free (function)
  %t85 = load i64, ptr %bio_s12266
  %t86 = call i32 @sparrow__crypto__public_keys__bio_free_s2296585664(i64 %t85)
  %t87 = add i32 0, 1
  %t88 = icmp ne i32 %t86, %t87
  %t89 = zext i1 %t88 to i8
  %t90 = icmp ne i8 %t89, 0
  br i1 %t90, label %L228, label %L229  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L228:
  br label %L227
L229:
  br label %L227
  ; -- END IF
L227:
  br label %L222
L224:
  br label %L222
  ; -- END IF
L222:
  ; [sparrow-crypto-public_keys.adb:265:7]
  ; RETURN from Read_Pem
  %t91 = load i64, ptr %result_s12267
  ; bound check omitted: the operands confine the value to ADDRESS
  ret i64 %t91
}


; ============================================================
; FUNCTION From_Pem
  ; [sparrow-crypto-public_keys.adb:268:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__from_pem_s2352694566({ptr, ptr} %p0) inlinehint personality ptr @__ada_personality {
entry:
  %text_s12268 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t14 = alloca ptr  ; anonymous object
  store ptr null, ptr %t14
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L231, label %L230, !prof !1  ; stack extent probe
L230:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L231
L231:
  store {ptr, ptr} %p0, ptr %text_s12268
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L232
L234:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L233
L232:
  ; [sparrow-crypto-public_keys.adb:269:19]
  ; RETURN from From_Pem
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L236 unwind label %L235
L236:
  ; apply Public_From (function)
  ; apply Read_Pem (function)
  %t10 = load {ptr, ptr}, ptr %text_s12268
  %t11 = getelementptr i8, ptr @sparrow__crypto__public_keys__pem_read_bio_pubkey_s4265458435, i64 0  ; 'Access
  %t12 = invoke i64 @sparrow__crypto__public_keys__read_pem_s2536337395({ptr, ptr} %t10, ptr %t11)
          to label %L237 unwind label %L235
L237:
  %t13 = invoke ptr @sparrow__crypto__public_keys__public_from_s2739396382(i64 %t12)
          to label %L238 unwind label %L235
L238:
  store ptr %t13, ptr %t14
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t13, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t14
  store i32 0, ptr %t5
  ret ptr %t9
L235:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L234
L233:
  call void @__ada_reraise()
  unreachable
L239:
  br label %L240
L240:
  %t17 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t17)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Private_From_Pem
  ; [sparrow-crypto-public_keys.adb:271:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__private_from_pem_s3413633030({ptr, ptr} %p0) inlinehint personality ptr @__ada_personality {
entry:
  %text_s12269 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t14 = alloca ptr  ; anonymous object
  store ptr null, ptr %t14
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L242, label %L241, !prof !1  ; stack extent probe
L241:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L242
L242:
  store {ptr, ptr} %p0, ptr %text_s12269
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L243
L245:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L244
L243:
  ; [sparrow-crypto-public_keys.adb:272:20]
  ; RETURN from Private_From_Pem
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L247 unwind label %L246
L247:
  ; apply Private_From (function)
  ; apply Read_Pem (function)
  %t10 = load {ptr, ptr}, ptr %text_s12269
  %t11 = getelementptr i8, ptr @sparrow__crypto__public_keys__pem_read_bio_privatekey_s4265458435, i64 0  ; 'Access
  %t12 = invoke i64 @sparrow__crypto__public_keys__read_pem_s2536337395({ptr, ptr} %t10, ptr %t11)
          to label %L248 unwind label %L246
L248:
  %t13 = invoke ptr @sparrow__crypto__public_keys__private_from_s2195056926(i64 %t12)
          to label %L249 unwind label %L246
L249:
  store ptr %t13, ptr %t14
  store i32 1, ptr %t5
  call void @llvm.memcpy.p0.p0.i64(ptr %t9, ptr %t13, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t14
  store i32 0, ptr %t5
  ret ptr %t9
L246:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L245
L244:
  call void @__ada_reraise()
  unreachable
L250:
  br label %L251
L251:
  %t17 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t17)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Ed25519_Private
  ; [sparrow-crypto-public_keys.adb:274:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__ed25519_private_s3413633030({ptr, ptr} %p0) personality ptr @__ada_personality {
entry:
  %seed_s12270 = alloca {ptr, ptr}
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t27 = alloca i32  ; finalization cursor
  %t29 = alloca ptr
  %t35 = alloca i32  ; finalization cursor
  %t37 = alloca ptr
  %t59 = alloca ptr  ; anonymous object
  store ptr null, ptr %t59
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L253, label %L252, !prof !1  ; stack extent probe
L252:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L253
L253:
  store {ptr, ptr} %p0, ptr %seed_s12270
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L254
L256:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L255
L254:
  ; [sparrow-crypto-public_keys.adb:276:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %seed_s12270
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
  %t22 = add i32 0, 32
  %t24 = sext i32 %t22 to i64
  %t23 = icmp ne i64 %t21, %t24
  %t25 = zext i1 %t23 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L259, label %L260  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L259:
  store i32 0, ptr %t27
  %t28 = call ptr @__ada_master_current()
  store ptr %t28, ptr %t29
  br label %L261
L263:
  %t30 = load ptr, ptr %t29
  call void @__ada_master_unwind(ptr %t30)
  br label %L262
L261:
  ; [sparrow-crypto-public_keys.adb:277:10]
  ; RETURN from Ed25519_Private
  %t31 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L265 unwind label %L264
L265:
  %t32 = getelementptr i8, ptr %t31, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t32, ptr @sparrow__crypto__public_keys__no_reference, i64 13, i1 false)
  invoke void @sparrow__crypto__public_keys__key_reference.adjust(ptr %t32)
          to label %L266 unwind label %L264
L266:
  ret ptr %t31
L264:
  %t34 = landingpad { ptr, i32 }
          cleanup
  br label %L263
L262:
  br label %L256  ; reraise into the enclosing frame
L267:
  br label %L258
L260:
  br label %L258
  ; -- END IF
L258:
  br label %L268
L255:
  call void @__ada_reraise()
  unreachable
L268:
  store i32 0, ptr %t35
  %t36 = call ptr @__ada_master_current()
  store ptr %t36, ptr %t37
  br label %L269
L271:
  %t38 = load ptr, ptr %t37
  call void @__ada_master_unwind(ptr %t38)
  br label %L270
L269:
  ; [sparrow-crypto-public_keys.adb:279:7]
  ; RETURN from Ed25519_Private
  %t39 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L273 unwind label %L272
L273:
  ; apply Private_From (function)
  ; apply EVP_PKEY_new_raw_private_key (function)
  ; apply Start_Of (function)
  %t42 = load {ptr, ptr}, ptr %seed_s12270
  %t43 = invoke i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t42)
          to label %L274 unwind label %L272
L274:
  %t44 = add i32 0, 32
  %t47 = zext i32 %t44 to i64
  %t48 = icmp uge i64 %t47, 0
  %t49 = icmp sge i32 %t44, 0
  %t50 = and i1 %t49, %t48
  %t51 = icmp ule i64 %t47, 18446744073709551615
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L276, label %L275, !prof !1
L275:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; bound check
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L271
L276:
  %t56 = sext i32 %t44 to i64
  %t57 = invoke i64 @sparrow__crypto__public_keys__evp_pkey_new_raw_private_key_s2181750138(i32 1087, i64 0, i64 %t43, i64 %t56)
          to label %L277 unwind label %L272
L277:
  %t58 = invoke ptr @sparrow__crypto__public_keys__private_from_s2195056926(i64 %t57)
          to label %L278 unwind label %L272
L278:
  store ptr %t58, ptr %t59
  store i32 1, ptr %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t39, ptr %t58, i64 13, i1 false)  ; record return copy
  store ptr null, ptr %t59
  store i32 0, ptr %t35
  ret ptr %t39
L272:
  %t61 = landingpad { ptr, i32 }
          cleanup
  br label %L271
L270:
  call void @__ada_reraise()
  unreachable
L279:
  br label %L280
L280:
  %t62 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t62)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Public_Of
  ; [sparrow-crypto-public_keys.adb:282:4]
; ============================================================
define ptr @sparrow__crypto__public_keys__public_of_s2157902583(ptr nonnull readonly nocapture dereferenceable(13) %p0) personality ptr @__ada_personality {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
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
  %key_s12271 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L283
L285:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L284
L283:
  ; [sparrow-crypto-public_keys.adb:284:7]
  ; RETURN from Public_Of
  %t9 = invoke ptr @__ada_sec_stack_alloc(i64 13)  ; the result, built where it is returned
          to label %L287 unwind label %L286
L287:
  %t10 = getelementptr i8, ptr %t9, i64 0  ; field
  %t12 = getelementptr i8, ptr %key_s12271, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t10, ptr %t12, i64 13, i1 false)
  invoke void @sparrow__crypto__public_keys__key_reference.adjust(ptr %t10)
          to label %L288 unwind label %L286
L288:
  ret ptr %t9
L286:
  %t13 = landingpad { ptr, i32 }
          cleanup
  br label %L285
L284:
  call void @__ada_reraise()
  unreachable
L289:
  br label %L290
L290:
  %t14 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t14)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Der_Of
  ; [sparrow-crypto-public_keys.adb:290:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__public_keys__der_of_s2511072277({ptr, ptr} %p0) {
entry:
  %raw_s12273 = alloca {ptr, ptr}
  %signature_s12274 = alloca i64
  %r_s12275 = alloca i64
  %s_s12276 = alloca i64
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12277 = alloca [80 x i8], align 4
  %cursor_s12278 = alloca i64
  %length_s12279 = alloca i32
  %a.bounds.slot.135 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L292, label %L291, !prof !1  ; stack extent probe
L291:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L292
L292:
  store {ptr, ptr} %p0, ptr %raw_s12273
  ; [sparrow-crypto-public_keys.adb:291:7]
  ; CONST Signature : i64
  %t5 = call i64 @sparrow__crypto__public_keys__ecdsa_sig_new_s2588993603()
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t5, ptr %signature_s12274
  ; [sparrow-crypto-public_keys.adb:292:7]
  ; VAR R : i64
  ; VAR S : i64
  ; [sparrow-crypto-public_keys.adb:294:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load i64, ptr %signature_s12274
  %t8 = icmp eq i64 %t6, 0
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L294, label %L295  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L294:
  ; [sparrow-crypto-public_keys.adb:295:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t11 = getelementptr [13 x i8], ptr @.str11, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd12, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat)
  br label %L293
L295:
  br label %L293
  ; -- END IF
L293:
  ; [sparrow-crypto-public_keys.adb:297:7]
  ; ASSIGN R :=
  ; apply BN_bin2bn (function)
  ; apply Start_Of (function)
  %t14 = load {ptr, ptr}, ptr %raw_s12273
  %t15 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t14)
  %t16 = add i32 0, 32
  %t18 = call i64 @sparrow__crypto__public_keys__bn_bin2bn_s2632871872(i64 %t15, i32 %t16, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t18, ptr %r_s12275  ; assignment
  ; [sparrow-crypto-public_keys.adb:298:7]
  ; ASSIGN S :=
  ; apply BN_bin2bn (function)
  ; apply Start_Of (function)
  ; apply Raw (symbol)
  %t20 = load {ptr, ptr}, ptr %raw_s12273
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t28 = load {ptr, ptr}, ptr %raw_s12273
  %a.bounds.29 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %t32 = add i32 0, 32
  %t34 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.31, i32 %t32)
  %t35 = extractvalue {i32, i1} %t34, 0
  %t36 = extractvalue {i32, i1} %t34, 1
  br i1 %t36, label %L296, label %L297, !prof !0
L296:
  br label %L298
L298:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; arithmetic overflow
  unreachable
L297:
  %t39 = load {ptr, ptr}, ptr %raw_s12273
  %a.bounds.40 = extractvalue {ptr, ptr} %t39, 1
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = icmp slt i32 %t35, %a1.first
  %t44 = icmp sgt i32 %t35, %a1.last
  %t45 = or i1 %t43, %t44
  %t46 = icmp slt i32 %a1.last.42, %a1.first
  %t47 = or i1 %t45, %t46
  %t48 = icmp sgt i32 %a1.last.42, %a1.last
  %t49 = or i1 %t47, %t48
  %t50 = icmp sle i32 %t35, %a1.last.42
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L299, label %L300, !prof !0
L299:
  br label %L298  ; slice bound outside array
L300:
  %t52 = sub i32 %t35, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t52  ; &A (slice'FIRST)
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t35, ptr %a1.first.addr.55
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.42, ptr %a1.last.addr.56
  %fat.data.57 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.58 = insertvalue {ptr, ptr} %fat.data.57, ptr %a.bounds.slot, 1
  %t59 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %fat.58)
  %t60 = add i32 0, 32
  %t62 = call i64 @sparrow__crypto__public_keys__bn_bin2bn_s2632871872(i64 %t59, i32 %t60, i64 0)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t62, ptr %s_s12276  ; assignment
  ; [sparrow-crypto-public_keys.adb:299:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = load i64, ptr %r_s12275
  %t66 = icmp eq i64 %t64, 0
  %t67 = zext i1 %t66 to i8
  %t68 = icmp ne i8 %t67, 0
  br label %Lorelse_check304
Lorelse_check304:
  br i1 %t68, label %Lorelse_done303, label %Lorelse_right302
Lorelse_right302:
  %t69 = load i64, ptr %s_s12276
  %t71 = icmp eq i64 %t69, 0
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br label %Lorelse_merge305
Lorelse_merge305:
  br label %Lorelse_done303
Lorelse_done303:
  %t74 = phi i1 [ true, %Lorelse_check304 ], [ %t73, %Lorelse_merge305 ]
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br label %Lorelse_check308
Lorelse_check308:
  br i1 %t76, label %Lorelse_done307, label %Lorelse_right306
Lorelse_right306:
  ; apply ECDSA_SIG_set0 (function)
  %t77 = load i64, ptr %signature_s12274
  %t78 = load i64, ptr %r_s12275
  %t79 = load i64, ptr %s_s12276
  %t80 = call i32 @sparrow__crypto__public_keys__ecdsa_sig_set0_s2395515636(i64 %t77, i64 %t78, i64 %t79)
  %t81 = add i32 0, 1
  %t82 = icmp ne i32 %t80, %t81
  %t83 = zext i1 %t82 to i8
  %t84 = icmp ne i8 %t83, 0
  br label %Lorelse_merge309
Lorelse_merge309:
  br label %Lorelse_done307
Lorelse_done307:
  %t85 = phi i1 [ true, %Lorelse_check308 ], [ %t84, %Lorelse_merge309 ]
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br i1 %t87, label %L310, label %L311  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L310:
  ; [sparrow-crypto-public_keys.adb:300:10]
  ; CALL BN_free
  ; apply BN_free (procedure)
  %t88 = load i64, ptr %r_s12275
  call void @sparrow__crypto__public_keys__bn_free_s3976579171(i64 %t88)
  ; [sparrow-crypto-public_keys.adb:301:10]
  ; CALL BN_free
  ; apply BN_free (procedure)
  %t89 = load i64, ptr %s_s12276
  call void @sparrow__crypto__public_keys__bn_free_s3976579171(i64 %t89)
  ; [sparrow-crypto-public_keys.adb:302:10]
  ; CALL ECDSA_SIG_free
  ; apply ECDSA_SIG_free (procedure)
  %t90 = load i64, ptr %signature_s12274
  call void @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171(i64 %t90)
  ; [sparrow-crypto-public_keys.adb:303:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t91 = getelementptr [14 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %t91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr @.bnd13, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.93)
  br label %L301
L311:
  br label %L301
  ; -- END IF
L301:
  ; [sparrow-crypto-public_keys.adb:305:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-crypto-public_keys.adb:306:10]
  ; VAR Result : ptr
  ; [sparrow-crypto-public_keys.adb:307:10]
  ; VAR Cursor : i64
  %t94 = ptrtoint ptr %result_s12277 to i64  ; 'ADDRESS
  store i64 %t94, ptr %cursor_s12278
  ; [sparrow-crypto-public_keys.adb:308:10]
  ; CONST Length : i32
  ; apply i2d_ECDSA_SIG (function)
  %t95 = load i64, ptr %signature_s12274
  %t96 = getelementptr i8, ptr %cursor_s12278, i64 0  ; 'Access
  %t98 = call i32 @sparrow__crypto__public_keys__i2d_ecdsa_sig_s3584644216(i64 %t95, ptr %t96)
  ; bound check omitted: the operands confine the value to int
  store i32 %t98, ptr %length_s12279
  ; [sparrow-crypto-public_keys.adb:310:10]
  ; CALL ECDSA_SIG_free
  ; apply ECDSA_SIG_free (procedure)
  %t99 = load i64, ptr %signature_s12274
  call void @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171(i64 %t99)
  ; [sparrow-crypto-public_keys.adb:311:10]
  ; IF statement
  ; -- evaluate condition
  %t100 = load i32, ptr %length_s12279
  %t101 = add i32 0, 1
  %t102 = add i64 0, 80  ; 'LENGTH (1)
  %t103 = sext i32 %t100 to i64
  %t104 = sext i32 %t101 to i64
  %t105 = icmp sge i64 %t103, %t104
  %t106 = icmp sle i64 %t103, %t102
  %t107 = and i1 %t105, %t106
  %t108 = xor i1 %t107, 1
  %t109 = zext i1 %t108 to i8
  %t110 = icmp ne i8 %t109, 0
  br i1 %t110, label %L313, label %L314  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L313:
  ; [sparrow-crypto-public_keys.adb:312:13]
  ; CALL Fail
  ; apply Fail (procedure)
  %t111 = getelementptr [13 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd14, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.113)
  br label %L312
L314:
  br label %L312
  ; -- END IF
L312:
  ; [sparrow-crypto-public_keys.adb:314:10]
  ; RETURN from Der_Of
  ; apply Result (symbol)
  %t115 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t116 = load i32, ptr %length_s12279
  %t119 = icmp sge i32 %t116, 0
  %t120 = icmp sle i32 %t116, 2147483647
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L316, label %L315, !prof !1
L315:
  br label %L298  ; bound check
L316:
  %t124 = icmp slt i32 %t115, 1
  %t125 = icmp sgt i32 %t115, 80
  %t126 = or i1 %t124, %t125
  %t127 = icmp slt i32 %t116, 1
  %t128 = or i1 %t126, %t127
  %t129 = icmp sgt i32 %t116, 80
  %t130 = or i1 %t128, %t129
  %t131 = icmp sle i32 %t115, %t116
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L317, label %L318, !prof !0
L317:
  br label %L298  ; slice bound outside array
L318:
  %t133 = sub i32 %t115, 1
  %slice.data.134 = getelementptr inbounds [1 x i8], ptr %result_s12277, i32 %t133  ; &A (slice'FIRST)
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.slot.135, i32 0
  store i32 %t115, ptr %a1.first.addr.136
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.slot.135, i32 1
  store i32 %t116, ptr %a1.last.addr.137
  %fat.data.138 = insertvalue {ptr, ptr} undef, ptr %slice.data.134, 0
  %fat.139 = insertvalue {ptr, ptr} %fat.data.138, ptr %a.bounds.slot.135, 1
  %a.data.140 = extractvalue {ptr, ptr} %fat.139, 0
  %a.bounds.141 = extractvalue {ptr, ptr} %fat.139, 1
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 0
  %a1.first.143 = load i32, ptr %a1.first.addr.142
  %a1.last.addr.144 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.145 = load i32, ptr %a1.last.addr.144
  %t146 = sext i32 %a1.first.143 to i64
  %t147 = sext i32 %a1.last.145 to i64
  %t148 = sub i64 %t147, %t146
  %t149 = add i64 %t148, 1
  %t150 = icmp sgt i64 %t146, %t147
  %t151 = select i1 %t150, i64 0, i64 %t149
  %t152 = mul i64 %t151, 1
  %a.block.bytes = add i64 %t152, 8  ; bounds and elements together
  %a.bounds.154 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.155 = getelementptr i8, ptr %a.bounds.154, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.154, ptr %a.bounds.141, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.155, ptr %a.data.140, i64 %t152, i1 false)
  %fat.data.156 = insertvalue {ptr, ptr} undef, ptr %a.data.155, 0
  %fat.157 = insertvalue {ptr, ptr} %fat.data.156, ptr %a.bounds.154, 1
  ret {ptr, ptr} %fat.157
}


; ============================================================
; FUNCTION Raw_Of
  ; [sparrow-crypto-public_keys.adb:318:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__public_keys__raw_of_s2511072277({ptr, ptr} %p0) {
entry:
  %der_s12281 = alloca {ptr, ptr}
  %cursor_s12282 = alloca i64
  %signature_s12283 = alloca i64
  %result_s12284 = alloca [64 x i8], align 4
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
  store {ptr, ptr} %p0, ptr %der_s12281
  ; [sparrow-crypto-public_keys.adb:319:7]
  ; VAR Cursor : i64
  ; apply Start_Of (function)
  %t5 = load {ptr, ptr}, ptr %der_s12281
  %t6 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t5)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t6, ptr %cursor_s12282
  ; [sparrow-crypto-public_keys.adb:320:7]
  ; CONST Signature : i64
  ; apply d2i_ECDSA_SIG (function)
  %t8 = getelementptr i8, ptr %cursor_s12282, i64 0  ; 'Access
  ; apply Long (type conversion)
  %t11 = load {ptr, ptr}, ptr %der_s12281
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %t19 = sub i64 %t18, %t17
  %t20 = add i64 %t19, 1
  %t21 = icmp sgt i64 %t17, %t18
  %t22 = select i1 %t21, i64 0, i64 %t20
  %t23 = call i64 @sparrow__crypto__public_keys__d2i_ecdsa_sig_s3024327154(i64 0, ptr %t8, i64 %t22)
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t23, ptr %signature_s12283
  ; [sparrow-crypto-public_keys.adb:321:7]
  ; VAR Result : ptr
  ; [sparrow-crypto-public_keys.adb:323:7]
  ; IF statement
  ; -- evaluate condition
  %t24 = load i64, ptr %signature_s12283
  %t26 = icmp eq i64 %t24, 0
  %t27 = zext i1 %t26 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L322, label %L323  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L322:
  ; [sparrow-crypto-public_keys.adb:324:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t29 = getelementptr [13 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat)
  br label %L321
L323:
  br label %L321
  ; -- END IF
L321:
  ; [sparrow-crypto-public_keys.adb:326:7]
  ; IF statement
  ; -- evaluate condition
  ; apply BN_bn2binpad (function)
  ; apply ECDSA_SIG_get0_r (function)
  %t32 = load i64, ptr %signature_s12283
  %t33 = call i64 @sparrow__crypto__public_keys__ecdsa_sig_get0_r_s2657558939(i64 %t32)
  %t36 = add i32 0, 1
  %t37 = zext i32 %t36 to i64
  %elt.offset = sub nsw i64 %t37, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %result_s12284, i64 %elt.offset  ; &A (I)
  %t34 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  %t40 = add i32 0, 32
  %t41 = call i32 @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245(i64 %t33, i64 %t34, i32 %t40)
  %t42 = add i32 0, 32
  %t43 = icmp ne i32 %t41, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Lorelse_check327
Lorelse_check327:
  br i1 %t45, label %Lorelse_done326, label %Lorelse_right325
Lorelse_right325:
  ; apply BN_bn2binpad (function)
  ; apply ECDSA_SIG_get0_s (function)
  %t46 = load i64, ptr %signature_s12283
  %t47 = call i64 @sparrow__crypto__public_keys__ecdsa_sig_get0_s_s2657558939(i64 %t46)
  %t50 = add i32 0, 33
  %t51 = zext i32 %t50 to i64
  %elt.offset.52 = sub nsw i64 %t51, 1  ; index - A'FIRST
  %a.elt.addr.53 = getelementptr inbounds i8, ptr %result_s12284, i64 %elt.offset.52  ; &A (I)
  %t48 = ptrtoint ptr %a.elt.addr.53 to i64  ; 'ADDRESS (component)
  %t54 = add i32 0, 32
  %t55 = call i32 @sparrow__crypto__public_keys__bn_bn2binpad_s4115845245(i64 %t47, i64 %t48, i32 %t54)
  %t56 = add i32 0, 32
  %t57 = icmp ne i32 %t55, %t56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br label %Lorelse_merge328
Lorelse_merge328:
  br label %Lorelse_done326
Lorelse_done326:
  %t60 = phi i1 [ true, %Lorelse_check327 ], [ %t59, %Lorelse_merge328 ]
  %t61 = zext i1 %t60 to i8
  %t62 = icmp ne i8 %t61, 0
  br i1 %t62, label %L329, label %L330  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L329:
  ; [sparrow-crypto-public_keys.adb:329:10]
  ; CALL ECDSA_SIG_free
  ; apply ECDSA_SIG_free (procedure)
  %t63 = load i64, ptr %signature_s12283
  call void @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171(i64 %t63)
  ; [sparrow-crypto-public_keys.adb:330:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t64 = getelementptr [12 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.65 = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat.66 = insertvalue {ptr, ptr} %fat.data.65, ptr @.bnd16, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat.66)
  br label %L324
L330:
  br label %L324
  ; -- END IF
L324:
  ; [sparrow-crypto-public_keys.adb:332:7]
  ; CALL ECDSA_SIG_free
  ; apply ECDSA_SIG_free (procedure)
  %t67 = load i64, ptr %signature_s12283
  call void @sparrow__crypto__public_keys__ecdsa_sig_free_s3976579171(i64 %t67)
  ; [sparrow-crypto-public_keys.adb:333:7]
  ; RETURN from Raw_Of
  %fat.data.69 = insertvalue {ptr, ptr} undef, ptr %result_s12284, 0
  %fat.70 = insertvalue {ptr, ptr} %fat.data.69, ptr @.bnd17, 1
  %a.data = extractvalue {ptr, ptr} %fat.70, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.70, 1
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
  %a.block.bytes = add i64 %t83, 8  ; bounds and elements together
  %a.bounds.85 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.86 = getelementptr i8, ptr %a.bounds.85, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.85, ptr %a.bounds.72, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.86, ptr %a.data, i64 %t83, i1 false)
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %a.data.86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr %a.bounds.85, 1
  ret {ptr, ptr} %fat.88
}


; ============================================================
; FUNCTION Digest_For
  ; [sparrow-crypto-public_keys.adb:339:4]
; ============================================================
define i64 @sparrow__crypto__public_keys__digest_for_s3417486911(i8 %p0) inlinehint {
entry:
  %kind_s12286 = alloca i8
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L332, label %L331, !prof !1  ; stack extent probe
L331:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L332
L332:
  store i8 %p0, ptr %kind_s12286
  ; [sparrow-crypto-public_keys.adb:340:7]
  ; RETURN from Digest_For
  ; [sparrow-crypto-public_keys.adb:340:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %kind_s12286, !range !7
  %t7 = icmp eq i8 %t5, 3
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L334, label %L335  ; IF expression condition
L334:
  br label %L336
L336:
  br label %L333
L335:
  %t11 = call i64 @sparrow__crypto__public_keys__evp_sha256_s2588993603()
  br label %L337
L337:
  br label %L333
L333:
  %t12 = phi i64 [ 0, %L336 ], [ %t11, %L337 ]
  ret i64 %t12
}


; ============================================================
; FUNCTION Verify
  ; [sparrow-crypto-public_keys.adb:342:4]
; ============================================================
define i8 @sparrow__crypto__public_keys__verify_s4133295541(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %message_s12288 = alloca {ptr, ptr}
  %signed_s12289 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %context_s12290 = alloca i64
  %status_s12291 = alloca i32
  %t41 = alloca i1  ; membership choices
  %ss.mark.83 = alloca { ptr, i64, i64 }
  %checked_s12292 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L339, label %L338, !prof !1  ; stack extent probe
L338:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L339
L339:
  %key_s12287 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12288
  store {ptr, ptr} %p2, ptr %signed_s12289
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-crypto-public_keys.adb:343:7]
  ; VAR Context : i64
  ; [sparrow-crypto-public_keys.adb:344:7]
  ; VAR Status : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t7, ptr %status_s12291
  ; [sparrow-crypto-public_keys.adb:346:7]
  ; IF statement
  ; -- evaluate condition
  %t9 = getelementptr i8, ptr %key_s12287, i64 0  ; field
  %t10 = getelementptr i8, ptr %t9, i64 12  ; field
  %t11 = load i8, ptr %t10  ; .Kind
  %t13 = icmp eq i8 %t11, 0
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br label %Lorelse_check343
Lorelse_check343:
  br i1 %t15, label %Lorelse_done342, label %Lorelse_right341
Lorelse_right341:
  %t17 = load {ptr, ptr}, ptr %signed_s12289
  %a.bounds = extractvalue {ptr, ptr} %t17, 1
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
  %t29 = add i32 0, 0
  %t31 = sext i32 %t29 to i64
  %t30 = icmp eq i64 %t28, %t31
  %t32 = zext i1 %t30 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Lorelse_merge344
Lorelse_merge344:
  br label %Lorelse_done342
Lorelse_done342:
  %t34 = phi i1 [ true, %Lorelse_check343 ], [ %t33, %Lorelse_merge344 ]
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Lorelse_check347
Lorelse_check347:
  br i1 %t36, label %Lorelse_done346, label %Lorelse_right345
Lorelse_right345:
  %t38 = getelementptr i8, ptr %key_s12287, i64 0  ; field
  %t39 = getelementptr i8, ptr %t38, i64 12  ; field
  %t40 = load i8, ptr %t39  ; .Kind
  store i1 true, ptr %t41
  %t43 = icmp eq i8 %t40, 2
  %t44 = xor i1 %t43, 1
  %t45 = load i1, ptr %t41
  %t46 = and i1 %t45, %t44
  store i1 %t46, ptr %t41
  %t47 = load i1, ptr %t41
  br i1 %t47, label %L349, label %L348  ; try the next choice while none has matched
L349:
  %t49 = icmp eq i8 %t40, 3
  %t50 = xor i1 %t49, 1
  %t51 = load i1, ptr %t41
  %t52 = and i1 %t51, %t50
  store i1 %t52, ptr %t41
  br label %L348
L348:
  %t53 = load i1, ptr %t41
  %t54 = xor i1 %t53, 1
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_check352
Landthen_check352:
  br i1 %t56, label %Landthen_right350, label %Landthen_done351
Landthen_right350:
  %t58 = load {ptr, ptr}, ptr %signed_s12289
  %a.bounds.59 = extractvalue {ptr, ptr} %t58, 1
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
  %t70 = add i32 0, 64
  %t72 = sext i32 %t70 to i64
  %t71 = icmp ne i64 %t69, %t72
  %t73 = zext i1 %t71 to i8
  %t74 = icmp ne i8 %t73, 0
  br label %Landthen_merge353
Landthen_merge353:
  br label %Landthen_done351
Landthen_done351:
  %t75 = phi i1 [ false, %Landthen_check352 ], [ %t74, %Landthen_merge353 ]
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br label %Lorelse_merge354
Lorelse_merge354:
  br label %Lorelse_done346
Lorelse_done346:
  %t78 = phi i1 [ true, %Lorelse_check347 ], [ %t77, %Lorelse_merge354 ]
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L355, label %L356  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L355:
  ; [sparrow-crypto-public_keys.adb:349:10]
  ; RETURN from Verify
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L356:
  br label %L340
  ; -- END IF
L340:
  ; [sparrow-crypto-public_keys.adb:351:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.84 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.84, ptr %ss.mark.83
  ; [sparrow-crypto-public_keys.adb:352:10]
  ; CONST Checked : {ptr, ptr}
  ; [sparrow-crypto-public_keys.adb:352:37]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t86 = getelementptr i8, ptr %key_s12287, i64 0  ; field
  %t87 = getelementptr i8, ptr %t86, i64 12  ; field
  %t88 = load i8, ptr %t87  ; .Kind
  %t90 = icmp eq i8 %t88, 2
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br i1 %t92, label %L358, label %L359  ; IF expression condition
L358:
  ; apply Der_Of (function)
  %t93 = load {ptr, ptr}, ptr %signed_s12289
  %t94 = call {ptr, ptr} @sparrow__crypto__public_keys__der_of_s2511072277({ptr, ptr} %t93)
  br label %L360
L360:
  br label %L357
L359:
  %t95 = load {ptr, ptr}, ptr %signed_s12289
  br label %L361
L361:
  br label %L357
L357:
  %t96 = phi {ptr, ptr} [ %t94, %L360 ], [ %t95, %L361 ]
  %a.data = extractvalue {ptr, ptr} %t96, 0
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
  %stack.now.109 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.110 = ptrtoint ptr %stack.now.109 to i64
  %frame.reaches = sub i64 %stack.now.addr.110, %t108  ; where this frame reaches
  %stack.floor.112 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.113 = icmp ugt i64 %frame.reaches, %stack.floor.112
  br i1 %stack.fits.113, label %L363, label %L362, !prof !1  ; stack extent probe
L362:
  call void @__ada_stack_check(i64 %t108)  ; storage exhaustion check
  br label %L363
L363:
  %t114 = alloca i8, i64 %t108, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t114)
  call void @llvm.memcpy.p0.p0.i64(ptr %t114, ptr %a.data, i64 %t108, i1 false)
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.100, ptr %a1.first.addr.116
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.102, ptr %a1.last.addr.117
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %checked_s12292
  ; [sparrow-crypto-public_keys.adb:354:10]
  ; ASSIGN Context :=
  %t120 = call i64 @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603()
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t120, ptr %context_s12290  ; assignment
  ; [sparrow-crypto-public_keys.adb:355:10]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i64, ptr %context_s12290
  %t124 = icmp ne i64 %t122, 0
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Landthen_check367
Landthen_check367:
  br i1 %t126, label %Landthen_right365, label %Landthen_done366
Landthen_right365:
  ; apply EVP_DigestVerifyInit (function)
  %t127 = load i64, ptr %context_s12290
  ; apply Digest_For (function)
  %t130 = getelementptr i8, ptr %key_s12287, i64 0  ; field
  %t131 = getelementptr i8, ptr %t130, i64 12  ; field
  %t132 = load i8, ptr %t131  ; .Kind
  %t133 = call i64 @sparrow__crypto__public_keys__digest_for_s3417486911(i8 %t132)
  %t136 = getelementptr i8, ptr %key_s12287, i64 0  ; field
  %t137 = getelementptr i8, ptr %t136, i64 4  ; field
  %t138 = load i64, ptr %t137  ; .Handle
  %t139 = call i32 @sparrow__crypto__public_keys__evp_digestverifyinit_s4085335032(i64 %t127, i64 0, i64 %t133, i64 0, i64 %t138)
  %t140 = add i32 0, 1
  %t141 = icmp eq i32 %t139, %t140
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_merge368
Landthen_merge368:
  br label %Landthen_done366
Landthen_done366:
  %t144 = phi i1 [ false, %Landthen_check367 ], [ %t143, %Landthen_merge368 ]
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L369, label %L370  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L369:
  ; [sparrow-crypto-public_keys.adb:359:13]
  ; ASSIGN Status :=
  ; apply EVP_DigestVerify (function)
  %t147 = load i64, ptr %context_s12290
  ; apply Start_Of (function)
  %t148 = load {ptr, ptr}, ptr %checked_s12292
  %t149 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t148)
  %t151 = load {ptr, ptr}, ptr %checked_s12292
  %a.bounds.152 = extractvalue {ptr, ptr} %t151, 1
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
  %t165 = icmp uge i64 %t162, 0
  %t166 = icmp sge i64 %t162, 0
  %t167 = and i1 %t166, %t165
  %t168 = icmp ule i64 %t162, 18446744073709551615
  %t169 = and i1 %t167, %t168
  br i1 %t169, label %L372, label %L371, !prof !1
L371:
  br label %L373
L373:
  %t170 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t170)  ; bound check
  unreachable
L372:
  ; apply Start_Of (function)
  %t171 = load {ptr, ptr}, ptr %message_s12288
  %t172 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t171)
  %t174 = load {ptr, ptr}, ptr %message_s12288
  %a.bounds.175 = extractvalue {ptr, ptr} %t174, 1
  %a1.first.addr.176 = getelementptr inbounds i32, ptr %a.bounds.175, i32 0
  %a1.first.177 = load i32, ptr %a1.first.addr.176
  %a1.last.addr.178 = getelementptr inbounds i32, ptr %a.bounds.175, i32 1
  %a1.last.179 = load i32, ptr %a1.last.addr.178
  %t180 = sext i32 %a1.first.177 to i64
  %t181 = sext i32 %a1.last.179 to i64
  %t182 = sub i64 %t181, %t180
  %t183 = add i64 %t182, 1
  %t184 = icmp sgt i64 %t180, %t181
  %t185 = select i1 %t184, i64 0, i64 %t183
  %t188 = icmp uge i64 %t185, 0
  %t189 = icmp sge i64 %t185, 0
  %t190 = and i1 %t189, %t188
  %t191 = icmp ule i64 %t185, 18446744073709551615
  %t192 = and i1 %t190, %t191
  br i1 %t192, label %L375, label %L374, !prof !1
L374:
  br label %L373  ; bound check
L375:
  %t193 = call i32 @sparrow__crypto__public_keys__evp_digestverify_s2445244728(i64 %t147, i64 %t149, i64 %t162, i64 %t172, i64 %t185)
  ; bound check omitted: the operands confine the value to int
  store i32 %t193, ptr %status_s12291  ; assignment
  br label %L364
L370:
  br label %L364
  ; -- END IF
L364:
  ; [sparrow-crypto-public_keys.adb:362:10]
  ; CALL EVP_MD_CTX_free
  ; apply EVP_MD_CTX_free (procedure)
  %t195 = load i64, ptr %context_s12290
  call void @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171(i64 %t195)
  %ss.mark.held.196 = load { ptr, i64, i64 }, ptr %ss.mark.83
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.196)  ; secondary stack master left
  ; [sparrow-crypto-public_keys.adb:364:7]
  ; IF statement
  ; -- evaluate condition
  %t197 = load i32, ptr %status_s12291
  %t198 = add i32 0, 1
  %t199 = icmp ne i32 %t197, %t198
  %t200 = zext i1 %t199 to i8
  %t201 = icmp ne i8 %t200, 0
  br i1 %t201, label %L377, label %L378  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L377:
  ; [sparrow-crypto-public_keys.adb:365:10]
  ; CALL Clear_Errors
  ; apply Clear_Errors (procedure)
  call void @sparrow__crypto__libcrypto__clear_errors_s3825267641()
  br label %L376
L378:
  br label %L376
  ; -- END IF
L376:
  ; [sparrow-crypto-public_keys.adb:367:7]
  ; RETURN from Verify
  %t202 = load i32, ptr %status_s12291
  %t203 = add i32 0, 1
  %t204 = icmp eq i32 %t202, %t203
  %t205 = zext i1 %t204 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.206 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.206)  ; leaving every secondary stack master
  ret i8 %t205
}


; ============================================================
; FUNCTION Sign
  ; [sparrow-crypto-public_keys.adb:370:4]
; ============================================================
define {ptr, ptr} @sparrow__crypto__public_keys__sign_s2749283100(ptr nonnull readonly dereferenceable(13) %p0, {ptr, ptr} %p1) {
entry:
  %message_s12294 = alloca {ptr, ptr}
  %context_s12295 = alloca i64
  %result_s12296 = alloca [1024 x i8], align 4
  %length_s12297 = alloca i64
  %status_s12298 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.160 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L380, label %L379, !prof !1  ; stack extent probe
L379:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L380
L380:
  %key_s12293 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12294
  ; [sparrow-crypto-public_keys.adb:371:7]
  ; CONST Context : i64
  %t5 = call i64 @sparrow__crypto__libcrypto__evp_md_ctx_new_s2588993603()
  ; bound check omitted: the operands confine the value to ADDRESS
  store i64 %t5, ptr %context_s12295
  ; [sparrow-crypto-public_keys.adb:372:7]
  ; VAR Result : ptr
  ; [sparrow-crypto-public_keys.adb:373:7]
  ; VAR Length : i64
  %t6 = add i64 0, 1024  ; 'LENGTH (1)
  %t9 = icmp uge i64 %t6, 0
  %t10 = icmp sge i64 %t6, 0
  %t11 = and i1 %t10, %t9
  %t12 = icmp ule i64 %t6, 18446744073709551615
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L382, label %L381, !prof !1
L381:
  br label %L383
L383:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L382:
  store i64 %t6, ptr %length_s12297
  ; [sparrow-crypto-public_keys.adb:374:7]
  ; VAR Status : i32
  %t15 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t15, ptr %status_s12298
  ; [sparrow-crypto-public_keys.adb:376:7]
  ; IF statement
  ; -- evaluate condition
  %t16 = load i64, ptr %context_s12295
  %t18 = icmp ne i64 %t16, 0
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Landthen_check387
Landthen_check387:
  br i1 %t20, label %Landthen_right385, label %Landthen_done386
Landthen_right385:
  ; apply EVP_DigestSignInit (function)
  %t21 = load i64, ptr %context_s12295
  ; apply Digest_For (function)
  %t24 = getelementptr i8, ptr %key_s12293, i64 0  ; field
  %t25 = getelementptr i8, ptr %t24, i64 12  ; field
  %t26 = load i8, ptr %t25  ; .Kind
  %t27 = call i64 @sparrow__crypto__public_keys__digest_for_s3417486911(i8 %t26)
  %t30 = getelementptr i8, ptr %key_s12293, i64 0  ; field
  %t31 = getelementptr i8, ptr %t30, i64 4  ; field
  %t32 = load i64, ptr %t31  ; .Handle
  %t33 = call i32 @sparrow__crypto__public_keys__evp_digestsigninit_s4085335032(i64 %t21, i64 0, i64 %t27, i64 0, i64 %t32)
  %t34 = add i32 0, 1
  %t35 = icmp eq i32 %t33, %t34
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_merge388
Landthen_merge388:
  br label %Landthen_done386
Landthen_done386:
  %t38 = phi i1 [ false, %Landthen_check387 ], [ %t37, %Landthen_merge388 ]
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L389, label %L390  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L389:
  ; [sparrow-crypto-public_keys.adb:380:10]
  ; ASSIGN Status :=
  ; apply EVP_DigestSign (function)
  %t41 = load i64, ptr %context_s12295
  %t42 = ptrtoint ptr %result_s12296 to i64  ; 'ADDRESS
  %t43 = getelementptr i8, ptr %length_s12297, i64 0  ; 'Access
  ; apply Start_Of (function)
  %t45 = load {ptr, ptr}, ptr %message_s12294
  %t46 = call i64 @sparrow__crypto__libcrypto__start_of_s3915647011({ptr, ptr} %t45)
  %t48 = load {ptr, ptr}, ptr %message_s12294
  %a.bounds = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t54 = sext i32 %a1.first to i64
  %t55 = sext i32 %a1.last to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t62 = icmp uge i64 %t59, 0
  %t63 = icmp sge i64 %t59, 0
  %t64 = and i1 %t63, %t62
  %t65 = icmp ule i64 %t59, 18446744073709551615
  %t66 = and i1 %t64, %t65
  br i1 %t66, label %L392, label %L391, !prof !1
L391:
  br label %L383  ; bound check
L392:
  %t67 = call i32 @sparrow__crypto__public_keys__evp_digestsign_s4044211160(i64 %t41, i64 %t42, ptr %t43, i64 %t46, i64 %t59)
  ; bound check omitted: the operands confine the value to int
  store i32 %t67, ptr %status_s12298  ; assignment
  br label %L384
L390:
  br label %L384
  ; -- END IF
L384:
  ; [sparrow-crypto-public_keys.adb:382:7]
  ; CALL EVP_MD_CTX_free
  ; apply EVP_MD_CTX_free (procedure)
  %t69 = load i64, ptr %context_s12295
  call void @sparrow__crypto__libcrypto__evp_md_ctx_free_s3976579171(i64 %t69)
  ; [sparrow-crypto-public_keys.adb:383:7]
  ; IF statement
  ; -- evaluate condition
  %t70 = load i32, ptr %status_s12298
  %t71 = add i32 0, 1
  %t72 = icmp ne i32 %t70, %t71
  %t73 = zext i1 %t72 to i8
  %t74 = icmp ne i8 %t73, 0
  br i1 %t74, label %L394, label %L395  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L394:
  ; [sparrow-crypto-public_keys.adb:384:10]
  ; CALL Fail
  ; apply Fail (procedure)
  %t75 = getelementptr [14 x i8], ptr @.str16, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  call void @sparrow__crypto__libcrypto__fail_s2428157781({ptr, ptr} %fat)
  br label %L393
L395:
  br label %L393
  ; -- END IF
L393:
  ; [sparrow-crypto-public_keys.adb:386:7]
  ; IF statement
  ; -- evaluate condition
  %t79 = getelementptr i8, ptr %key_s12293, i64 0  ; field
  %t80 = getelementptr i8, ptr %t79, i64 12  ; field
  %t81 = load i8, ptr %t80  ; .Kind
  %t83 = icmp eq i8 %t81, 2
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br i1 %t85, label %L397, label %L398  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L397:
  ; [sparrow-crypto-public_keys.adb:387:10]
  ; RETURN from Sign
  ; apply Raw_Of (function)
  ; apply Result (symbol)
  %t87 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t88 = load i64, ptr %length_s12297
  %t91 = zext i64 %t88 to i128
  %t92 = sext i32 0 to i128
  %t93 = sext i32 2147483647 to i128
  %t94 = icmp sge i128 %t91, %t92
  %t95 = icmp sle i128 %t91, %t93
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L400, label %L399, !prof !1
L399:
  br label %L383  ; bound check
L400:
  %t97 = trunc i64 %t88 to i32
  %t100 = icmp slt i32 %t87, 1
  %t101 = icmp sgt i32 %t87, 1024
  %t102 = or i1 %t100, %t101
  %t103 = icmp slt i32 %t97, 1
  %t104 = or i1 %t102, %t103
  %t105 = icmp sgt i32 %t97, 1024
  %t106 = or i1 %t104, %t105
  %t107 = icmp sle i32 %t87, %t97
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L401, label %L402, !prof !0
L401:
  br label %L383  ; slice bound outside array
L402:
  %t109 = sub i32 %t87, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %result_s12296, i32 %t109  ; &A (slice'FIRST)
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t87, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t97, ptr %a1.last.addr.113
  %fat.data.114 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.115 = insertvalue {ptr, ptr} %fat.data.114, ptr %a.bounds.slot, 1
  %t116 = call {ptr, ptr} @sparrow__crypto__public_keys__raw_of_s2511072277({ptr, ptr} %fat.115)
  %a.data = extractvalue {ptr, ptr} %t116, 0
  %a.bounds.118 = extractvalue {ptr, ptr} %t116, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.118, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %t123 = sext i32 %a1.first.120 to i64
  %t124 = sext i32 %a1.last.122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = mul i64 %t128, 1
  %a.block.bytes = add i64 %t129, 8  ; bounds and elements together
  %a.bounds.131 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.132 = getelementptr i8, ptr %a.bounds.131, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.131, ptr %a.bounds.118, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.132, ptr %a.data, i64 %t129, i1 false)
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %a.data.132, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr %a.bounds.131, 1
  ret {ptr, ptr} %fat.134
L398:
  br label %L396
  ; -- END IF
L396:
  ; [sparrow-crypto-public_keys.adb:389:7]
  ; RETURN from Sign
  ; apply Result (symbol)
  %t136 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t137 = load i64, ptr %length_s12297
  %t140 = zext i64 %t137 to i128
  %t141 = sext i32 0 to i128
  %t142 = sext i32 2147483647 to i128
  %t143 = icmp sge i128 %t140, %t141
  %t144 = icmp sle i128 %t140, %t142
  %t145 = and i1 %t143, %t144
  br i1 %t145, label %L404, label %L403, !prof !1
L403:
  br label %L383  ; bound check
L404:
  %t146 = trunc i64 %t137 to i32
  %t149 = icmp slt i32 %t136, 1
  %t150 = icmp sgt i32 %t136, 1024
  %t151 = or i1 %t149, %t150
  %t152 = icmp slt i32 %t146, 1
  %t153 = or i1 %t151, %t152
  %t154 = icmp sgt i32 %t146, 1024
  %t155 = or i1 %t153, %t154
  %t156 = icmp sle i32 %t136, %t146
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L405, label %L406, !prof !0
L405:
  br label %L383  ; slice bound outside array
L406:
  %t158 = sub i32 %t136, 1
  %slice.data.159 = getelementptr inbounds [1 x i8], ptr %result_s12296, i32 %t158  ; &A (slice'FIRST)
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.slot.160, i32 0
  store i32 %t136, ptr %a1.first.addr.161
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.slot.160, i32 1
  store i32 %t146, ptr %a1.last.addr.162
  %fat.data.163 = insertvalue {ptr, ptr} undef, ptr %slice.data.159, 0
  %fat.164 = insertvalue {ptr, ptr} %fat.data.163, ptr %a.bounds.slot.160, 1
  %a.data.165 = extractvalue {ptr, ptr} %fat.164, 0
  %a.bounds.166 = extractvalue {ptr, ptr} %fat.164, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.166, i32 1
  %a1.last.170 = load i32, ptr %a1.last.addr.169
  %t171 = sext i32 %a1.first.168 to i64
  %t172 = sext i32 %a1.last.170 to i64
  %t173 = sub i64 %t172, %t171
  %t174 = add i64 %t173, 1
  %t175 = icmp sgt i64 %t171, %t172
  %t176 = select i1 %t175, i64 0, i64 %t174
  %t177 = mul i64 %t176, 1
  %a.block.bytes.178 = add i64 %t177, 8  ; bounds and elements together
  %a.bounds.179 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.178)
  %a.data.180 = getelementptr i8, ptr %a.bounds.179, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.179, ptr %a.bounds.166, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.180, ptr %a.data.165, i64 %t177, i1 false)
  %fat.data.181 = insertvalue {ptr, ptr} undef, ptr %a.data.180, 0
  %fat.182 = insertvalue {ptr, ptr} %fat.data.181, ptr %a.bounds.179, 1
  ret {ptr, ptr} %fat.182
}


; Package body elaboration
define void @sparrow__crypto__public_keys___elab() {
entry:
  %t5 = alloca i32  ; finalization cursor
  %t7 = alloca ptr
  %t15 = alloca i32  ; finalization cursor
  %t17 = alloca ptr
  %t19 = alloca i32  ; finalization cursor
  %t21 = alloca ptr
  %t30 = alloca i32  ; finalization cursor
  %t32 = alloca ptr
  store i32 0, ptr %t5
  %t6 = call ptr @__ada_master_current()
  store ptr %t6, ptr %t7
  br label %L409
L411:
  %t8 = load ptr, ptr %t7
  call void @__ada_master_unwind(ptr %t8)
  br label %L410
L409:
  ; elaborate No_Reference
  %t10 = getelementptr i8, ptr @sparrow__crypto__public_keys__no_reference, i64 0
  ; -- the ancestor part, initialized by default
  %t11 = getelementptr i8, ptr %t10, i64 4  ; field
  store i64 0, ptr %t11
  %t13 = getelementptr i8, ptr %t10, i64 12  ; field
  store i8 0, ptr %t13
  br label %L413
L410:
  call void @__ada_reraise()
  unreachable
L413:
  store i32 0, ptr %t15
  %t16 = call ptr @__ada_master_current()
  store ptr %t16, ptr %t17
  br label %L414
L416:
  %t18 = load ptr, ptr %t17
  call void @__ada_master_unwind(ptr %t18)
  br label %L415
L414:
  ; controlled No_Reference
  br label %L418
L415:
  call void @__ada_reraise()
  unreachable
L418:
  store i32 0, ptr %t19
  %t20 = call ptr @__ada_master_current()
  store ptr %t20, ptr %t21
  br label %L419
L421:
  %t22 = load ptr, ptr %t21
  call void @__ada_master_unwind(ptr %t22)
  br label %L420
L419:
  ; elaborate No_Public_Key
  %t24 = getelementptr i8, ptr @sparrow__crypto__public_keys__no_public_key, i64 0
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  ; -- the ancestor part, initialized by default
  %t26 = getelementptr i8, ptr %t25, i64 4  ; field
  store i64 0, ptr %t26
  %t28 = getelementptr i8, ptr %t25, i64 12  ; field
  store i8 0, ptr %t28
  br label %L423
L420:
  call void @__ada_reraise()
  unreachable
L423:
  store i32 0, ptr %t30
  %t31 = call ptr @__ada_master_current()
  store ptr %t31, ptr %t32
  br label %L424
L426:
  %t33 = load ptr, ptr %t32
  call void @__ada_master_unwind(ptr %t33)
  br label %L425
L424:
  ; controlled No_Public_Key
  br label %L428
L425:
  call void @__ada_reraise()
  unreachable
L428:
  store i1 true, ptr @sparrow__crypto__public_keys__adjust_s4059083040.elab  ; Adjust body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__finalize_s4059083040.elab  ; Finalize body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__kind_s4177502218.elab  ; Kind body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__kind_s3009508704.elab  ; Kind body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__rsa_key_s3216207632.elab  ; Rsa_Key body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__ec_p256_key_s3216207632.elab  ; Ec_P256_Key body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__ed25519_key_s2352694566.elab  ; Ed25519_Key body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__from_pem_s2352694566.elab  ; From_Pem body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__private_from_pem_s3413633030.elab  ; Private_From_Pem body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__ed25519_private_s3413633030.elab  ; Ed25519_Private body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__public_of_s2157902583.elab  ; Public_Of body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__verify_s4133295541.elab  ; Verify body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys__sign_s2749283100.elab  ; Sign body elaborated
  store i1 true, ptr @sparrow__crypto__public_keys.elab  ; Public_Keys body elaborated
  ret void
}


define void @sparrow__crypto__public_keys___fin() personality ptr @__ada_personality {
entry:
  %t1 = alloca i32  ; finalization cursor
  %t3 = alloca ptr
  store i32 2, ptr %t1
  %t2 = call ptr @__ada_master_current()
  store ptr %t2, ptr %t3
  br label %L429
L431:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L430
L429:
  br label %L433
L433:
  %t5 = load i32, ptr %t1
  switch i32 %t5, label %L434 [ i32 1, label %L435 i32 2, label %L436 ]
L436:
  store i32 1, ptr %t1
  invoke void @sparrow__crypto__public_keys__public_key.finalize(ptr @sparrow__crypto__public_keys__no_public_key)
          to label %L437 unwind label %L432
L437:
  br label %L433
L435:
  store i32 0, ptr %t1
  invoke void @sparrow__crypto__public_keys__key_reference.finalize(ptr @sparrow__crypto__public_keys__no_reference)
          to label %L438 unwind label %L432
L438:
  br label %L433
L432:
  %t10 = landingpad { ptr, i32 }
          cleanup
  br label %L431
L430:
  store i8 1, ptr @__finalize_failed
  br label %L433
L434:
  %t11 = load i8, ptr @__finalize_failed
  store i8 0, ptr @__finalize_failed
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L439, label %L440, !prof !0
L439:
  br label %L441
L441:
  %t13 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t13)  ; a Finalize propagated an exception
  unreachable
L440:
  ret void
}

; String constants
@sparrow__crypto__public_keys.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__kind_s4177502218.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__is_valid_s2280032799.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__rsa_key_s3216207632.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__ec_p256_key_s3216207632.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__ed25519_key_s2352694566.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__from_pem_s2352694566.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__verify_s4133295541.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__kind_s3009508704.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__is_valid_s3095539029.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__private_from_pem_s3413633030.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__ed25519_private_s3413633030.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__public_of_s2157902583.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__sign_s2749283100.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__adjust_s4059083040.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__finalize_s4059083040.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__evp_pkey_ctx_new_from_name_s3380409645.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__evp_pkey_get_utf8_string_param_s3743736528.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__kind_of_s3909606425.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [5 x i8] c"group", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [10 x i8] c"prime256v1", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [5 x i8] c"P-256", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@sparrow__crypto__public_keys__public_from_s2739396382.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__private_from_s2195056926.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__from_data_s3944790431.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__native_order_s2511072277.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [1 x i8] c"n", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [1 x i8] c"e", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [3 x i8] c"RSA", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [5 x i8] c"group", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [3 x i8] c"pub", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [5 x i8] c"P-256", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [2 x i8] c"EC", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@sparrow__crypto__public_keys__read_pem_s2536337395.elab = linkonce_odr global i1 false
@sparrow__crypto__public_keys__der_of_s2511072277.elab = linkonce_odr global i1 false
@.str11 = private unnamed_addr constant [13 x i8] c"ECDSA_SIG_new", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [14 x i8] c"ECDSA_SIG_set0", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [13 x i8] c"i2d_ECDSA_SIG", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@sparrow__crypto__public_keys__raw_of_s2511072277.elab = linkonce_odr global i1 false
@.str14 = private unnamed_addr constant [13 x i8] c"d2i_ECDSA_SIG", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 13]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [12 x i8] c"BN_bn2binpad", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 64]  ; static bounds for 1 dims
@sparrow__crypto__public_keys__digest_for_s3417486911.elab = linkonce_odr global i1 false
@.str16 = private unnamed_addr constant [14 x i8] c"EVP_DigestSign", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L1144, label %L1143, !prof !1  ; stack extent probe
L1143:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1144
L1144:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1146, label %L1145, !prof !1
L1145:
  br label %L1147
L1147:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1146:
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
define linkonce_odr void @sparrow__crypto__public_keys__public_key.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  %t2 = getelementptr i8, ptr %t1, i64 0  ; Reference
  call void @sparrow__crypto__public_keys__key_reference.adjust(ptr %t2)
  ret void
}

define linkonce_odr void @sparrow__crypto__public_keys__key_reference.adjust(ptr %0) {
entry:
  %t1 = getelementptr i8, ptr %0, i64 0
  call void @sparrow__crypto__public_keys__adjust_s4059083040(ptr %t1)
  ret void
}

define linkonce_odr void @sparrow__crypto__public_keys__public_key.finalize(ptr %0) {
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
  br label %L1166
L1168:
  %t4 = load ptr, ptr %t3
  call void @__ada_master_unwind(ptr %t4)
  br label %L1167
L1166:
  invoke void @sparrow__crypto__public_keys__finalize_s4059083040(ptr %t1)
          to label %L1170 unwind label %L1169
L1170:
  br label %L1171
L1169:
  %t5 = landingpad { ptr, i32 }
          cleanup
  br label %L1168
L1167:
  store i8 1, ptr @__finalize_failed
  br label %L1171
L1171:
  ret void
}

!7 = !{i8 0, i8 4}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 -128}
!11 = !{i8 0, i8 2}
!12 = !{i8 0, i8 3}
