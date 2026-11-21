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
declare ptr @aligned_alloc (i64, i64)
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i64 @pthread_self ()
declare i32 @pthread_setname_np (i64, ptr)
declare i64 @syscall (i64, ...)
declare i32 @getrlimit (i32, ptr)
declare i32 @sched_yield ()
declare i32 @clock_gettime (i32, ptr)
declare i32 @pthread_create (ptr, ptr, ptr, ptr)
declare i32 @pthread_attr_init (ptr)
declare i32 @pthread_attr_setstacksize (ptr, i64)
declare i32 @pthread_attr_destroy (ptr)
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
declare i64 @llvm.fptosi.sat.i64.f64 (double)
declare double @llvm.pow.f64 (double, double)
declare double @llvm.round.f64 (double)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
; Runtime globals; no thread-local here is general-dynamic, so none
; of them costs a __tls_get_addr call
@__all_tasks = linkonce_odr global ptr null
@__master_done = linkonce_odr global i8 0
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
; a task's STORAGE_SIZE is its thread's stack, asked for exactly.
; Zero asks for the host's own default; a size the host refuses --
; one below its own floor -- leaves that default standing, since a
; stack larger than the one asked for is always sound, and nothing
; here invents a floor of its own
define linkonce_odr i32 @__ada_rt_thread_spawn(ptr %slot, ptr %arg, i64 %stack) {
entry:
  %attr = alloca [64 x i8], align 16  ; the largest host pthread_attr_t (macOS: 64)
  %sized = icmp ne i64 %stack, 0
  br i1 %sized, label %ask, label %spawn
ask:
  %_i = call i32 @pthread_attr_init(ptr %attr)
  %_s = call i32 @pthread_attr_setstacksize(ptr %attr, i64 %stack)
  br label %spawn
spawn:
  %use = phi ptr [ null, %entry ], [ %attr, %ask ]
  %rc = call i32 @pthread_create(ptr %slot, ptr %use, ptr @__ada_task_wrapper, ptr %arg)
  br i1 %sized, label %drop, label %done
drop:
  %_d = call i32 @pthread_attr_destroy(ptr %attr)
  br label %done
done:
  ret i32 %rc
}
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
define linkonce_odr void @__ada_rt_yield() {
  %_y = call i32 @sched_yield()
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

; a task's secondary stack dies with the task: the body has returned,
; so no frame of it is left to hold a pointer into a chunk, and no
; other task can -- the four words are thread-local.  The head is
; cleared first, so a thread the host hands back starts empty.
define linkonce_odr void @__ada_sec_stack_drop() nounwind {
entry:
  %head = load ptr, ptr @__ss_first
  store ptr null, ptr @__ss_first
  store ptr null, ptr @__ss_chunk
  store i64 0, ptr @__ss_top
  store i64 0, ptr @__ss_limit
  br label %walk
walk:
  %chunk = phi ptr [ %head, %entry ], [ %next, %drop ]
  %spent = icmp eq ptr %chunk, null
  br i1 %spent, label %out, label %drop
drop:
  %next = load ptr, ptr %chunk  ; the link, before the chunk goes
  call void @free (ptr %chunk)
  br label %walk
out:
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

define linkonce_odr void @__ada_rv_init(ptr %rv, ptr %task, i64 %entry_idx, ptr %params) nounwind {
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  store ptr %task, ptr %tp
  %ip = getelementptr i8, ptr %rv, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  store i64 %entry_idx, ptr %ip
  %pp = getelementptr i8, ptr %rv, i64 16  ; Rendezvous_Record.PARAMETER_BLOCK
  store ptr %params, ptr %pp
  %cfp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  store i32 0, ptr %cfp
  %wpp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store i32 0, ptr %wpp
  %nxp = getelementptr i8, ptr %rv, i64 32  ; Rendezvous_Record.NEXT
  store ptr null, ptr %nxp
  %exp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 0, ptr %exp
  %emp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr null, ptr %emp
; a call starts on the server it names, may be withdrawn while it is
;   queued, and has no deadline until its caller gives it one
  %dlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 9223372036854775807, ptr %dlp
  %callerp = getelementptr i8, ptr %rv, i64 64  ; Rendezvous_Record.CALLER
  %caller = call ptr @__ada_self()
  store ptr %caller, ptr %callerp
  %tkp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  store i8 0, ptr %tkp
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  store i8 1, ptr %canp
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  store i8 0, ptr %rqp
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

; a call joins its queue at the tail, in arrival order, under the lock
; of whatever owns the queue -- a task's, or a protected object's
define linkonce_odr void @__ada_queue_append(ptr %qhp, ptr %rv) {
entry:
  br label %walk
walk:
  %linkp = phi ptr [ %qhp, %entry ], [ %nxp, %adv ]
  %cur = load ptr, ptr %linkp
  %tail = icmp eq ptr %cur, null
  br i1 %tail, label %append, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  br label %walk
append:
  store atomic ptr %rv, ptr %linkp seq_cst, align 8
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

define linkonce_odr void @__ada_spin_for_call(ptr %self) {
entry:
  %qhp = getelementptr i8, ptr %self, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  br label %peek
peek:
  %i = phi i32 [ 0, %entry ], [ %i2, %next ]
  %h = load atomic ptr, ptr %qhp monotonic, align 8
  %hit = icmp ne ptr %h, null
  br i1 %hit, label %out, label %chk
chk:
  %ab = load atomic i8, ptr %apf monotonic, align 1
  %abt = icmp ne i8 %ab, 0
  br i1 %abt, label %out, label %next
next:
  call void @__ada_cpu_relax()
  %i2 = add i32 %i, 1
  %more = icmp ult i32 %i2, 64
  br i1 %more, label %peek, label %out
out:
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

define linkonce_odr ptr @__ada_message_export() nounwind {
entry:
  %detail = load ptr, ptr @__reported_detail
  %owned = icmp eq ptr %detail, @__exception_message
  br i1 %owned, label %copy, label %shared
shared:
  ret ptr %detail
copy:
  %length = call i64 @strlen(ptr %detail)
  %room = add i64 %length, 1
  %block = call ptr @malloc(i64 %room)
  %lost = icmp eq ptr %block, null
  br i1 %lost, label %none, label %fill
none:
  ret ptr null
fill:
  call void @llvm.memcpy.p0.p0.i64(ptr %block, ptr %detail, i64 %room, i1 false)
  %address = ptrtoint ptr %block to i64
  %marked = or i64 %address, 1
  %handle = inttoptr i64 %marked to ptr
  ret ptr %handle
}

define linkonce_odr void @__ada_message_import(ptr %handle) nounwind {
entry:
  %address = ptrtoint ptr %handle to i64
  %mark = and i64 %address, 1
  %copied = icmp ne i64 %mark, 0
  br i1 %copied, label %adopt, label %share
share:
  store ptr %handle, ptr @__pending_detail
  ret void
adopt:
  %cleared = and i64 %address, -2
  %block = inttoptr i64 %cleared to ptr
  %length = call i64 @strlen(ptr %block)
  call void @__ada_pend_text(ptr %block, i64 %length)
  call void @free(ptr %block)
  ret void
}

; an aborter reads the queue before the record, and this writes them
; the other way about, so a record it reads is one whose queue it has
; already read -- and a record is only ever dereferenced after the
; unlink below finds it still queued, which is to say still alive
define linkonce_odr void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 %protected) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %done, label %record
record:
  %prvp = getelementptr i8, ptr %self, i64 72  ; Task_Control_Block.PENDING_RENDEZVOUS
  %ptp = getelementptr i8, ptr %self, i64 136  ; Task_Control_Block.PENDING_TARGET
  %dropping = icmp eq ptr %rv, null
  br i1 %dropping, label %clear, label %fill
fill:
  %pkp = getelementptr i8, ptr %self, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  store atomic i8 %protected, ptr %pkp seq_cst, align 1
  store atomic ptr %task, ptr %ptp seq_cst, align 8
  store atomic ptr %rv, ptr %prvp seq_cst, align 8
  br label %done
clear:
  store atomic ptr null, ptr %prvp seq_cst, align 8
  store atomic ptr null, ptr %ptp seq_cst, align 8
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_abort_release_call(ptr %t) {
entry:
  %tgta = getelementptr i8, ptr %t, i64 136  ; Task_Control_Block.PENDING_TARGET
  %prva = getelementptr i8, ptr %t, i64 72  ; Task_Control_Block.PENDING_RENDEZVOUS
  %pkp = getelementptr i8, ptr %t, i64 63  ; Task_Control_Block.PENDING_PROTECTED
  br label %read
read:
  %tgt = load atomic ptr, ptr %tgta seq_cst, align 8
  %noq = icmp eq ptr %tgt, null
  br i1 %noq, label %done, label %chk
; a requeue moves the call and rewrites the target and its kind, the
;   target last: a target read the same on both sides of the kind
;   belongs with it
chk:
  %pk = load atomic i8, ptr %pkp seq_cst, align 1
  %tgt_again = load atomic ptr, ptr %tgta seq_cst, align 8
  %stable = icmp eq ptr %tgt_again, %tgt
  br i1 %stable, label %kinded, label %read
kinded:
  %on_object = icmp ne i8 %pk, 0
  br i1 %on_object, label %object, label %task
task:
  call void @__ada_task_lock(ptr %tgt)
  %tqhp = getelementptr i8, ptr %tgt, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  br label %pull
object:
  call void @__ada_prot_lock(ptr %tgt)
  %pqhp = getelementptr i8, ptr %tgt, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %pull
; a call that moved, or was requeued without abort, while the lock was
;   being taken is looked for again where it is now
pull:
  %qhp = phi ptr [ %tqhp, %task ], [ %pqhp, %object ]
  %tgt_held = load atomic ptr, ptr %tgta seq_cst, align 8
  %kept = icmp eq ptr %tgt_held, %tgt
  %prv = load atomic ptr, ptr %prva seq_cst, align 8
  %null = icmp eq ptr %prv, null
  %moved = xor i1 %kept, true
  %pass = or i1 %null, %moved
  br i1 %pass, label %let_go, label %unlink
unlink:
  %rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %prv)
  br label %let_go
let_go:
  %found = phi i8 [ 0, %pull ], [ %rm, %unlink ]
  br i1 %on_object, label %drop_object, label %drop_task
drop_object:
  call void @__ada_prot_unlock(ptr %tgt)
  br label %judge
drop_task:
  call void @__ada_task_unlock(ptr %tgt)
; a caller awaiting the target's teardown is parked on the target's
;   word, so the target is roused for it to re-test
  call void @__ada_task_signal(ptr %tgt)
  br label %judge
judge:
  %was = icmp ne i8 %found, 0
  br i1 %was, label %release, label %again
again:
  br i1 %kept, label %done, label %read
; the record is marked withdrawn, not complete, so the caller can
;   tell an aborter's recall from a body that ran
release:
  %cf = getelementptr i8, ptr %prv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %cwp = getelementptr i8, ptr %prv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 2, ptr %cf seq_cst, align 4  ; releases the blocked caller
  call void @__ada_wake_word(ptr %cf, ptr %cwp)
  br label %done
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

define linkonce_odr i32 @__ada_partner_spin(ptr %tcb) nounwind {
entry:
  %none = icmp eq ptr %tcb, null
  br i1 %none, label %cold, label %ask
ask:
  %pp = getelementptr i8, ptr %tcb, i64 28  ; Task_Control_Block.WAKE_PARKED
  %asleep = load atomic i32, ptr %pp monotonic, align 4
  %running = icmp eq i32 %asleep, 0
  br i1 %running, label %hot, label %cold
hot:
  %hot_budget = call i32 @__ada_spin_budget()
  ret i32 %hot_budget
cold:
  ret i32 0
}

define linkonce_odr ptr @__ada_task_wrapper(ptr %tcb) {
entry:
  store ptr %tcb, ptr @__self_task
  %namep = getelementptr i8, ptr %tcb, i64 112  ; Task_Control_Block.NAME
  %name = load ptr, ptr %namep
  %unnamed = icmp eq ptr %name, null
  br i1 %unnamed, label %run, label %setname
setname:
  %len = call i64 @strlen(ptr %name)
  %long = icmp ugt i64 %len, 15
  %cut = sub i64 %len, 15
  %skip = select i1 %long, i64 %cut, i64 0
  %tail = getelementptr i8, ptr %name, i64 %skip
  %self = call i64 @pthread_self()
  %_sn = call i32 @pthread_setname_np(i64 %self, ptr %tail)
  br label %run
run:
  %fp = getelementptr i8, ptr %tcb, i64 0  ; Task_Control_Block.BODY_FUNCTION
  %func = load ptr, ptr %fp
  %1 = getelementptr i8, ptr %tcb, i64 8  ; Task_Control_Block.PARENT_FRAME
  %frame = load ptr, ptr %1
  %_r = call ptr %func(ptr %frame, ptr %tcb)
  call void @__ada_sec_stack_drop()
  call void @__ada_rt_lock()
  call void @__ada_task_complete(ptr %tcb, i8 1)  ; dependents already awaited
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %waspassive = icmp ne i8 %p, 0
  br i1 %waspassive, label %out, label %dec
dec:
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  call void @__ada_awake_dec(ptr %mrec)
  br label %out
out:
  call void @__ada_rt_unlock()
  ret ptr null
}

define linkonce_odr ptr @__ada_task_create(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name) {
entry:
  %cand = load ptr, ptr @__tcb_free
  %fresh = icmp eq ptr %cand, null
  br i1 %fresh, label %alloc, label %reuse
alloc:
  %new = call ptr @aligned_alloc (i64 64, i64 192)
  br label %init
reuse:
  %tfl = getelementptr i8, ptr %cand, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %tfn = load ptr, ptr %tfl  ; freelist threads the all-tasks link
  store ptr %tfn, ptr @__tcb_free
  br label %init
init:
  %tcb = phi ptr [ %new, %alloc ], [ %cand, %reuse ]
  call void @llvm.memset.p0.i64(ptr align 64 %tcb, i8 0, i64 192, i1 false)
  %fp = getelementptr i8, ptr %tcb, i64 0  ; Task_Control_Block.BODY_FUNCTION
  store ptr %task_func, ptr %fp
  %1 = getelementptr i8, ptr %tcb, i64 8  ; Task_Control_Block.PARENT_FRAME
  store ptr %parent_frame, ptr %1
  %wep = getelementptr i8, ptr %tcb, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  store i64 -1, ptr %wep
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  store ptr %master, ptr %mp
  %nmp = getelementptr i8, ptr %tcb, i64 112  ; Task_Control_Block.NAME
  store ptr %name, ptr %nmp
  %reg_next = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  br label %reg
reg:
  %reg_head = load atomic ptr, ptr @__all_tasks acquire, align 8
  store ptr %reg_head, ptr %reg_next
  %reg_swap = cmpxchg ptr @__all_tasks, ptr %reg_head, ptr %tcb release monotonic
  %reg_won = extractvalue { ptr, i1 } %reg_swap, 1
  br i1 %reg_won, label %chkmaster, label %reg
chkmaster:
  %nomaster = icmp eq ptr %master, null
  br i1 %nomaster, label %out, label %depreg
depreg:
  %dep_next = getelementptr i8, ptr %tcb, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %mdhp = getelementptr i8, ptr %master, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  br label %dep
dep:
  %dep_head = load atomic ptr, ptr %mdhp acquire, align 8
  store ptr %dep_head, ptr %dep_next
  %dep_swap = cmpxchg ptr %mdhp, ptr %dep_head, ptr %tcb release monotonic
  %dep_won = extractvalue { ptr, i1 } %dep_swap, 1
  br i1 %dep_won, label %out, label %dep
out:
  ret ptr %tcb
}

define linkonce_odr void @__ada_task_activate(ptr %tcb, i64 %stack) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %done, label %chk
chk:
  %tid0_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %tid0 = load ptr, ptr %tid0_slot
  %already = icmp ne ptr %tid0, null
  br i1 %already, label %done, label %cmpchk
cmpchk:
  %cmp0_slot = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cmp0 = load i8, ptr %cmp0_slot
  %wascmp = icmp ne i8 %cmp0, 0
  br i1 %wascmp, label %done, label %go
go:
  %abort_slot = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %abort_flag = load atomic i8, ptr %abort_slot monotonic, align 1
  %was_aborted = icmp ne i8 %abort_flag, 0
  br i1 %was_aborted, label %aborted, label %live
aborted:
  call void @__ada_rt_lock()
  %aborted_state = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 1, ptr %aborted_state release, align 1
  call void @__ada_task_complete(ptr %tcb, i8 1)
  call void @__ada_rt_unlock()
  br label %done
live:
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %spawn, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  br label %spawn
spawn:
  store atomic i8 1, ptr @__ada_tasks_started release, align 1
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %rc = call i32 @__ada_rt_thread_spawn(ptr %tid_slot, ptr %tcb, i64 %stack)
  %failed = icmp ne i32 %rc, 0
  br i1 %failed, label %nothread, label %ran
ran:
  %_thup = atomicrmw add ptr @__ada_task_threads, i32 1 monotonic
  br label %done
nothread:
  call void @__ada_rt_lock()
  %as_slot = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 2, ptr %as_slot release, align 1
  call void @__ada_task_complete(ptr %tcb, i8 1)
  call void @__ada_awake_dec(ptr %mrec)
  call void @__ada_rt_unlock()
  br label %done
done:
  ret void
}

define linkonce_odr i8 @__ada_activation_wait(ptr %tcb) {
entry:
  %n = icmp eq ptr %tcb, null
  br i1 %n, label %null_tcb, label %loop
null_tcb:
  ret i8 1
loop:
  %seq = call i32 @__ada_task_wake_seq(ptr %tcb)
  %as_slot = getelementptr i8, ptr %tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  %st = load atomic i8, ptr %as_slot acquire, align 1
  %pending = icmp eq i8 %st, 0
  br i1 %pending, label %wait, label %ready
wait:
  %_w = call i32 @__ada_task_park(ptr %tcb, i32 %seq, i32 64, i64 9223372036854775807)  ; no spin preceded this wait
; a woken activator would otherwise preempt the task that woke it and
;   run ahead of a body that has not had a single instruction yet
  call void @__ada_rt_yield()
  br label %loop
ready:
  ret i8 %st
}

define linkonce_odr ptr @__ada_self() nounwind willreturn {
entry:
  %tcb = load ptr, ptr @__self_task
  ret ptr %tcb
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

; the owned masters are listed newest first, so the walk covers those
; entered since %stop was, which is every master an abortable part holds
; when its select's trigger completes, and every master of the task
; when %stop is null
define linkonce_odr void @__ada_abort_subtree(ptr %tcb, ptr %stop) {
entry:
  %ohp = getelementptr i8, ptr %tcb, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  %ohead = load ptr, ptr %ohp
  br label %mloop
mloop:
  %mrec = phi ptr [ %ohead, %entry ], [ %mnext, %mstep ]
  %mnone = icmp eq ptr %mrec, null
  %mstop = icmp eq ptr %mrec, %stop
  %mend = or i1 %mnone, %mstop
  br i1 %mend, label %out, label %mbody
mbody:
  %dheadp = getelementptr i8, ptr %mrec, i64 0  ; Master_Record.DEPENDENT_LIST_HEAD
  %dhead = load ptr, ptr %dheadp
  br label %dloop
dloop:
  %dep = phi ptr [ %dhead, %mbody ], [ %dnext, %dstep ]
  %dend = icmp eq ptr %dep, null
  br i1 %dend, label %mstep, label %dbody
dbody:
  %dtf = getelementptr i8, ptr %dep, i64 58  ; Task_Control_Block.TERMINATED
  %dterm = load i8, ptr %dtf
  %dapf = getelementptr i8, ptr %dep, i64 61  ; Task_Control_Block.ABORT_PENDING
  %dap = load i8, ptr %dapf
  %dgone = icmp ne i8 %dterm, 0
  %dmarked = icmp eq i8 %dap, 1
  %dskip = or i1 %dgone, %dmarked
  br i1 %dskip, label %dstep, label %dmark
dmark:
  store i8 1, ptr %dapf  ; abort pending (abnormal)
  call void @__ada_task_signal(ptr %dep)
  call void @__ada_abort_release_call(ptr %dep)
  call void @__ada_abort_subtree(ptr %dep, ptr null)
  br label %dstep
dstep:
  %dnp = getelementptr i8, ptr %dep, i64 104  ; Task_Control_Block.DEPENDENT_NEXT
  %dnext = load ptr, ptr %dnp
  br label %dloop
mstep:
  %mnp = getelementptr i8, ptr %mrec, i64 40  ; Master_Record.OWNER_NEXT
  %mnext = load ptr, ptr %mnp
  br label %mloop
out:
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

define linkonce_odr void @__ada_awake_dec(ptr %rec) {
entry:
  %n = icmp eq ptr %rec, null
  br i1 %n, label %done, label %dec
dec:
  %ap = getelementptr i8, ptr %rec, i64 24  ; Master_Record.AWAKE_COUNT
  %a = atomicrmw sub ptr %ap, i64 1 monotonic
  %a1 = sub i64 %a, 1
  %zero = icmp sle i64 %a1, 0
  br i1 %zero, label %casc, label %done
casc:
  call void @__ada_master_signal_dependents(ptr %rec)
  %op = getelementptr i8, ptr %rec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %try
try:
  call void @__ada_try_passify(ptr %owner)
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_try_passify(ptr %tcb) {
entry:
  %atp = getelementptr i8, ptr %tcb, i64 59  ; Task_Control_Block.AWAITING_TERMINATE_ALTERNATIVE
  %at = load i8, ptr %atp
  %notat = icmp eq i8 %at, 0
  br i1 %notat, label %done, label %chkp
chkp:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %already = icmp ne i8 %p, 0
  br i1 %already, label %done, label %chkq
chkq:
  %qp = getelementptr i8, ptr %tcb, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %q = load atomic ptr, ptr %qp seq_cst, align 8
  %hascall = icmp ne ptr %q, null
  br i1 %hascall, label %done, label %chkown
chkown:
  %ohp = getelementptr i8, ptr %tcb, i64 64  ; Task_Control_Block.OWNED_MASTER_RECORDS
  %ohead = load ptr, ptr %ohp
  br label %oloop
oloop:
  %orec = phi ptr [ %ohead, %chkown ], [ %onext, %ostep ]
  %oend = icmp eq ptr %orec, null
  br i1 %oend, label %passify, label %obody
obody:
  %oap = getelementptr i8, ptr %orec, i64 24  ; Master_Record.AWAKE_COUNT
  %oa = load atomic i64, ptr %oap monotonic, align 8
  %busy = icmp sgt i64 %oa, 0
  br i1 %busy, label %done, label %ostep
ostep:
  %onp = getelementptr i8, ptr %orec, i64 40  ; Master_Record.OWNER_NEXT
  %onext = load ptr, ptr %onp
  br label %oloop
passify:
  store atomic i8 1, ptr %pp seq_cst, align 1  ; passive
  call void @__ada_task_signal(ptr %tcb)
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  call void @__ada_awake_dec(ptr %mrec)
  br label %done
done:
  ret void
}

define linkonce_odr void @__ada_unpassify(ptr %tcb) {
entry:
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  %p = load i8, ptr %pp
  %notp = icmp eq i8 %p, 0
  br i1 %notp, label %done, label %wake
wake:
  store i8 0, ptr %pp  ; awake again
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %done, label %inc
inc:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %_a = atomicrmw add ptr %ap, i64 1 monotonic
  %op = getelementptr i8, ptr %mrec, i64 16  ; Master_Record.OWNER_TASK_CONTROL_BLOCK
  %owner = load ptr, ptr %op
  %noown = icmp eq ptr %owner, null
  br i1 %noown, label %done, label %up
up:
  call void @__ada_unpassify(ptr %owner)
  br label %done
done:
  ret void
}

; RM 9.4: a task at an open terminate alternative serves a call that
; arrives, and dies when its master is complete and every other
; dependent of that master is passive or dead.  The conditions are
; read under the runtime lock and re-read whenever this task's word is
; signalled: by a caller, by its master completing, by a sibling
; going passive, and by the end of the program
define linkonce_odr i8 @__ada_term_wait(ptr %tcb) {
entry:
  %mp = getelementptr i8, ptr %tcb, i64 32  ; Task_Control_Block.MASTER_RECORD
  %pp = getelementptr i8, ptr %tcb, i64 60  ; Task_Control_Block.PASSIVE
  br label %loop
loop:
  %seq = call i32 @__ada_task_wake_seq(ptr %tcb)
  call void @__ada_rt_lock()
  %gone = call i1 @__ada_task_dead(ptr %tcb)
  br i1 %gone, label %die, label %qchk
qchk:
  call void @__ada_task_lock(ptr %tcb)
  %hc = call i8 @__ada_queue_has_open(ptr %tcb)
  call void @__ada_task_unlock(ptr %tcb)
  %hascall = icmp ne i8 %hc, 0
  br i1 %hascall, label %serve, label %passchk
passchk:
  call void @__ada_try_passify(ptr %tcb)
  %g = load i8, ptr @__master_done
  %gset = icmp ne i8 %g, 0
  br i1 %gset, label %die, label %chkrec
chkrec:
  %mrec = load ptr, ptr %mp
  %nom = icmp eq ptr %mrec, null
  br i1 %nom, label %sleep, label %chkdone
chkdone:
  %fp = getelementptr i8, ptr %mrec, i64 48  ; Master_Record.DONE
  %f = load i8, ptr %fp
  %fset = icmp ne i8 %f, 0
  br i1 %fset, label %chkawake, label %sleep
chkawake:
  %ap = getelementptr i8, ptr %mrec, i64 24  ; Master_Record.AWAKE_COUNT
  %a = load atomic i64, ptr %ap monotonic, align 8
  %quiet = icmp sle i64 %a, 0
  br i1 %quiet, label %chkpass, label %sleep
chkpass:
  %p = load i8, ptr %pp
  %pset = icmp ne i8 %p, 0
  br i1 %pset, label %die, label %sleep
sleep:
  call void @__ada_rt_unlock()
  %_w = call i32 @__ada_task_park(ptr %tcb, i32 %seq, i32 0, i64 9223372036854775807)
  br label %loop
serve:
  call void @__ada_unpassify(ptr %tcb)
  call void @__ada_rt_unlock()
  ret i8 0
die:
  call void @__ada_rt_unlock()
  ret i8 1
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

define linkonce_odr ptr @__ada_task_start(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name, i64 %stack, ptr %object) {
entry:
  %tcb = call ptr @__ada_task_create(ptr %task_func, ptr %parent_frame, ptr %master, ptr %name)
  %object_slot = getelementptr i8, ptr %tcb, i64 152  ; Task_Control_Block.OBJECT
  store ptr %object, ptr %object_slot  ; the object the task belongs to
  call void @__ada_task_activate(ptr %tcb, i64 %stack)
  %st = call i8 @__ada_activation_wait(ptr %tcb)
  %failed = icmp eq i8 %st, 2
  br i1 %failed, label %raise, label %done
raise:
  %exc = ptrtoint ptr @__exc.tasking_error to i64
  call void @__ada_raise(i64 %exc)
  unreachable
done:
  ret ptr %tcb
}

define linkonce_odr i8 @__ada_queue_unlink(ptr %qhp, ptr %rv) {
entry:
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %prev = phi ptr [ null, %entry ], [ %cur, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %notfound, label %chk
chk:
  %ismatch = icmp eq ptr %cur, %rv
  br i1 %ismatch, label %remove, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
remove:
  %curnxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %curnx = load ptr, ptr %curnxp
  %ph = icmp eq ptr %prev, null
  br i1 %ph, label %rmhead, label %rmmid
rmhead:
  store atomic ptr %curnx, ptr %qhp monotonic, align 8
  br label %found
rmmid:
  %prevnxp = getelementptr i8, ptr %prev, i64 32  ; Rendezvous_Record.NEXT
  store ptr %curnx, ptr %prevnxp
  br label %found
found:
  ret i8 1
notfound:
  ret i8 0
}

define linkonce_odr i1 @__ada_caller_abandoned(ptr %self) {
entry:
  %anonymous = icmp eq ptr %self, null
  br i1 %anonymous, label %no, label %ask
ask:
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %ap = load i8, ptr %apf
  %ab = icmp ne i8 %ap, 0
  ret i1 %ab
no:
  ret i1 false
}

define linkonce_odr i1 @__ada_task_dead(ptr %tcb) {
entry:
  %c = getelementptr i8, ptr %tcb, i64 56  ; Task_Control_Block.COMPLETED
  %cv = load i8, ptr %c
  %t = getelementptr i8, ptr %tcb, i64 58  ; Task_Control_Block.TERMINATED
  %tv = load i8, ptr %t
  %a = getelementptr i8, ptr %tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %av = load i8, ptr %a
  %o1 = or i8 %cv, %tv
  %over = icmp ne i8 %o1, 0
  %abnormal = icmp eq i8 %av, 1
  %r = or i1 %over, %abnormal
  ret i1 %r
}

define linkonce_odr void @__ada_await_abnormal_teardown(ptr %task, ptr %self) {
entry:
  %tp = getelementptr i8, ptr %task, i64 58  ; Task_Control_Block.TERMINATED
  %ap = getelementptr i8, ptr %task, i64 61  ; Task_Control_Block.ABORT_PENDING
  br label %loop
loop:
  %seq = call i32 @__ada_task_wake_seq(ptr %task)
  %term = load atomic i8, ptr %tp acquire, align 1
  %isterm = icmp ne i8 %term, 0
  br i1 %isterm, label %done, label %chk_abnormal
chk_abnormal:
  %apv = load atomic i8, ptr %ap monotonic, align 1
  %isab = icmp eq i8 %apv, 1
  br i1 %isab, label %chk_self, label %done
chk_self:
  %selfnull = icmp eq ptr %self, null
  br i1 %selfnull, label %wait, label %chk_self_ab
chk_self_ab:
  %sap = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %sapv = load atomic i8, ptr %sap monotonic, align 1
  %sab = icmp ne i8 %sapv, 0
  br i1 %sab, label %done, label %wait
wait:
  %_w = call i32 @__ada_task_park(ptr %task, i32 %seq, i32 0, i64 9223372036854775807)
  br label %loop
done:
  ret void
}

; one entry call for the three forms RM 9.5, 9.7.2 and 9.7.3 name: the
; deadline is 0 for a conditional call, never for a plain one, and the
; moment a timed call gives up otherwise.  The result is 1 when the
; rendezvous took place and 0 when the call was withdrawn
define linkonce_odr i8 @__ada_entry_call(ptr %task, i64 %entry_idx, ptr %params, i64 %deadline) {
entry:
  %rv = alloca i8, i64 80, align 8
  call void @__ada_rv_init(ptr %rv, ptr %task, i64 %entry_idx, ptr %params)
  %rdlp = getelementptr i8, ptr %rv, i64 56  ; Rendezvous_Record.DEADLINE
  store i64 %deadline, ptr %rdlp
  %cfp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %cwp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  %exp = getelementptr i8, ptr %rv, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  %qhp = getelementptr i8, ptr %task, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %wep = getelementptr i8, ptr %task, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  %conditional = icmp eq i64 %deadline, 0
  %plain = icmp eq i64 %deadline, 9223372036854775807
  %self = call ptr @__ada_self()
  %tnull = icmp eq ptr %task, null
  br i1 %tnull, label %raise_te, label %lock_it
raise_te:
  %teid = ptrtoint ptr @__exc.tasking_error to i64
  call void @__ada_raise(i64 %teid)
  unreachable
lock_it:
  call void @__ada_task_lock(ptr %task)
  %gone = call i1 @__ada_caller_abandoned(ptr %self)
  br i1 %gone, label %abandoned, label %alive
abandoned:
  call void @__ada_task_unlock(ptr %task)
  ret i8 0  ; RM 9.7.2/9.7.3: the call is cancelled, and the abort check
            ; after it completes this task before any alternative runs
alive:
; the queue is read and written under the called task's own lock, so a
;   completion seen here cannot be followed by an append the dying
;   task's release pass has already walked past
  %d0 = call i1 @__ada_task_dead(ptr %task)
  br i1 %d0, label %raise_te_locked, label %readychk
readychk:
  br i1 %conditional, label %polled, label %monchk
; RM 9.7.2: a conditional call is withdrawn unless the server offers
;   this entry now
polled:
  %we = load i64, ptr %wep
  %r1 = icmp eq i64 %we, %entry_idx
  br i1 %r1, label %monchk, label %selchk
selchk:
  %r2 = icmp eq i64 %we, -2
  br i1 %r2, label %openchk, label %notready
openchk:
  %oc = call i8 @__ada_open_entry(ptr %task, i64 %entry_idx)
  %copen = icmp ne i8 %oc, 0
  br i1 %copen, label %monchk, label %notready
notready:
  call void @__ada_task_unlock(ptr %task)
  ret i8 0
; ---- Habermann-Nassi fast path: the server is parked offering this
;      entry, nobody is queued ahead, and the accept body is a proven
;      monitor -- so the caller runs the body itself under the task's
;      lock and the server never wakes
monchk:
  %retry = phi i1 [ 0, %readychk ], [ 0, %polled ], [ 0, %openchk ], [ 1, %pslocked ]
  %mbp = getelementptr i8, ptr %task, i64 120  ; Task_Control_Block.MONITOR_BODY
  %mon = load ptr, ptr %mbp
  %nomon = icmp eq ptr %mon, null
  br i1 %nomon, label %enq, label %monq
monq:
  %mq = load ptr, ptr %qhp
  %queued = icmp ne ptr %mq, null
  br i1 %queued, label %enq, label %monwe
monwe:
  %mwe = load i64, ptr %wep
  %msel = icmp eq i64 %mwe, -2
  br i1 %msel, label %monsel, label %monbare
monsel:
  %moc = call i8 @__ada_open_entry(ptr %task, i64 %entry_idx)
  %mopen = icmp ne i8 %moc, 0
  br i1 %mopen, label %fastgo, label %pubwait
monbare:
  %mbare = icmp eq i64 %mwe, %entry_idx
  br i1 %mbare, label %fastgo, label %pubwait
; the slow protocol leaves the server one republication behind a
; sequential caller; a plain call spins for the publication once
; before it queues, since that beats waking the server
pubwait:
  %hurried = xor i1 %plain, true
  %queue_now = or i1 %retry, %hurried
  br i1 %queue_now, label %enq, label %pubspin
pubspin:
  call void @__ada_task_unlock(ptr %task)
  %pbudget = call i32 @__ada_spin_budget()
  br label %psl
psl:
  %pi = phi i32 [ 0, %pubspin ], [ %pi1, %psagain ]
  %pwe = load atomic i64, ptr %wep monotonic, align 8
  %ppub = icmp ne i64 %pwe, -1
  br i1 %ppub, label %pslock, label %psmore
psmore:
  %pi1 = add i32 %pi, 1
  %pkeep = icmp ult i32 %pi1, %pbudget
  br i1 %pkeep, label %psagain, label %pslock
psagain:
  call void @__ada_cpu_relax()
  br label %psl
pslock:
  call void @__ada_task_lock(ptr %task)
  %pdead = call i1 @__ada_task_dead(ptr %task)
  br i1 %pdead, label %raise_te_locked, label %pslocked
pslocked:
  br label %monchk
fastgo:
  %pfp = getelementptr i8, ptr %task, i64 8  ; Task_Control_Block.PARENT_FRAME
  %pf = load ptr, ptr %pfp
  %_mr = call ptr %mon(ptr %pf, ptr %task, ptr %rv)
  call void @__ada_task_unlock(ptr %task)
  %fx = load i64, ptr %exp
  %fraised = icmp ne i64 %fx, 0
  br i1 %fraised, label %poison, label %fok
;   RM 11.5: the exception ends the server too -- the body it never ran
;   would have propagated straight out of its accept loop
poison:
  call void @__ada_rt_lock()
  %papf = getelementptr i8, ptr %task, i64 61  ; Task_Control_Block.ABORT_PENDING
  store atomic i8 1, ptr %papf seq_cst, align 1
  call void @__ada_task_signal(ptr %task)
  call void @__ada_abort_release_call(ptr %task)
  call void @__ada_abort_subtree(ptr %task, ptr null)
  call void @__ada_rt_unlock()
  %fx_mp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  %fx_m = load ptr, ptr %fx_mp
  call void @__ada_message_import(ptr %fx_m)
  call void @__ada_raise(i64 %fx)
  unreachable
fok:
  ret i8 1
enq:
; RM 9.7.3: a timed call finding the server already offering this
;   entry is immediately possible, so it is performed however short
;   the delay -- even an expired one must not withdraw it before the
;   server has woken to take it
  br i1 %plain, label %eset, label %eprobe
eprobe:
  %ewe = load i64, ptr %wep
  %ebare = icmp eq i64 %ewe, %entry_idx
  %esel = icmp eq i64 %ewe, -2
  br i1 %esel, label %eopen, label %eset
eopen:
  %eoc = call i8 @__ada_open_entry(ptr %task, i64 %entry_idx)
  %eo = icmp ne i8 %eoc, 0
  br label %eset
eset:
  %offered = phi i1 [ 0, %enq ], [ %ebare, %eprobe ], [ %eo, %eopen ]
  call void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 0)
  call void @__ada_queue_append(ptr %qhp, ptr %rv)
  %budget = call i32 @__ada_partner_spin(ptr %task)
  call void @__ada_task_unlock(ptr %task)
; RM 9.4: a passive server is awake again.  The flag is read after the
;   queue head is published and the passifier reads that head before
;   it writes the flag, so one of the two always sees the other
  %pasp = getelementptr i8, ptr %task, i64 60  ; Task_Control_Block.PASSIVE
  %pas = load atomic i8, ptr %pasp seq_cst, align 1
  %dozing = icmp ne i8 %pas, 0
  br i1 %dozing, label %rouse, label %sent
rouse:
  call void @__ada_rt_lock()
  call void @__ada_unpassify(ptr %task)
  call void @__ada_rt_unlock()
  br label %sent
sent:
; the server is roused outside every lock: its first act on waking is
;   to take its own, and the call is already queued for it to find
  call void @__ada_task_signal(ptr %task)
; an abort marked after the record was published is answered here: the
;   aborter stores the flag before it reads the pending slot this call
;   filled, so whichever of the two misses, the other withdraws it
  %spurned = call i1 @__ada_caller_abandoned(ptr %self)
  br i1 %spurned, label %recall, label %stay
recall:
  %pulled = call i8 @__ada_rv_withdraw(ptr %rv)
  %mine = icmp ne i8 %pulled, 0
  br i1 %mine, label %withdrawn, label %stay
; a conditional call queues only on a server offering the entry, so it
;   waits as a plain one does, and so does a timed call that found one
stay:
  %until = select i1 %conditional, i64 9223372036854775807, i64 %deadline
  %expired = call i32 @__ada_wait_word(ptr %cfp, i32 0, ptr %cwp, i32 %budget, i64 %until)
  %late = icmp ne i32 %expired, 0
  br i1 %late, label %texp, label %finish
; RM 9.7.3: at the deadline the call is withdrawn if it is still
;   queued; one already in rendezvous is completed by the server
; a timed call that found the server offering its entry is performed
;   however short the delay, so its deadline withdraws it only once a
;   requeue with abort has moved it on
texp:
  %rqp = getelementptr i8, ptr %rv, i64 74  ; Rendezvous_Record.REQUEUED
  %moved = load atomic i8, ptr %rqp seq_cst, align 1
  %unmoved = icmp eq i8 %moved, 0
  %kept = and i1 %offered, %unmoved
  br i1 %kept, label %served, label %pull
pull:
  %removed = call i8 @__ada_rv_withdraw(ptr %rv)
  %cancelled = icmp ne i8 %removed, 0
  br i1 %cancelled, label %withdrawn, label %served
served:
  %_w = call i32 @__ada_wait_word(ptr %cfp, i32 0, ptr %cwp, i32 0, i64 9223372036854775807)
  br label %finish
withdrawn:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %task, i8 0)
  ret i8 0
; a call on an abnormal task raises TASKING_ERROR once that task has
;   torn down; until then it is pending on it, so its own aborter can
;   rouse it through the pending target
raise_te_locked:
  call void @__ada_task_unlock(ptr %task)
  call void @__ada_set_pending_rendezvous(ptr %self, ptr %rv, ptr %task, i8 0)
  call void @__ada_await_abnormal_teardown(ptr %task, ptr %self)
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %task, i8 0)
  %teid3 = ptrtoint ptr @__exc.tasking_error to i64
  call void @__ada_raise(i64 %teid3)
  unreachable
finish:
  call void @__ada_set_pending_rendezvous(ptr %self, ptr null, ptr %task, i8 0)
  %outcome = load atomic i32, ptr %cfp acquire, align 4
  %recalled = icmp eq i32 %outcome, 2
  br i1 %recalled, label %spurned_out, label %complete
spurned_out:
  ret i8 0
complete:
  %eid = load i64, ptr %exp
  %hase = icmp ne i64 %eid, 0
  br i1 %hase, label %raise_c, label %ok
raise_c:
  %eid_mp = getelementptr i8, ptr %rv, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  %eid_m = load ptr, ptr %eid_mp
  call void @__ada_message_import(ptr %eid_m)
  call void @__ada_raise(i64 %eid)
  unreachable
ok:
  ret i8 1
}

define linkonce_odr ptr @__ada_queue_take(ptr %self, i64 %entry_idx) {
entry:
  %qhp = getelementptr i8, ptr %self, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %prev = phi ptr [ null, %entry ], [ %cur, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %none, label %chk
chk:
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %iv = load i64, ptr %ip
  %m = icmp eq i64 %iv, %entry_idx
  br i1 %m, label %remove, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
remove:
  %curnxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %curnx = load ptr, ptr %curnxp
  %ph = icmp eq ptr %prev, null
  br i1 %ph, label %rmhead, label %rmmid
rmhead:
  store atomic ptr %curnx, ptr %qhp monotonic, align 8
  br label %rmdone
rmmid:
  %prevnxp = getelementptr i8, ptr %prev, i64 32  ; Rendezvous_Record.NEXT
  store ptr %curnx, ptr %prevnxp
  br label %rmdone
rmdone:
  %svp = getelementptr i8, ptr %self, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  %sh = load ptr, ptr %svp
  %curnxp2 = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  store ptr %sh, ptr %curnxp2
  store ptr %cur, ptr %svp
  ret ptr %cur
none:
  ret ptr null
}

define linkonce_odr void @__ada_select_publish(ptr %self, ptr %list, i8 %terminate, ptr %monitor) {
entry:
  call void @__ada_task_lock(ptr %self)
  %mbp = getelementptr i8, ptr %self, i64 120  ; Task_Control_Block.MONITOR_BODY
  store ptr %monitor, ptr %mbp
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  store ptr %list, ptr %olp
  %atp = getelementptr i8, ptr %self, i64 59  ; Task_Control_Block.AWAITING_TERMINATE_ALTERNATIVE
  store i8 %terminate, ptr %atp  ; at terminate alternative (iff open)
  %wep = getelementptr i8, ptr %self, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  store i64 -2, ptr %wep
  call void @__ada_task_unlock(ptr %self)
  ret void
}

define linkonce_odr i8 @__ada_select_expire(ptr %self) {
entry:
  call void @__ada_task_lock(ptr %self)
  %has = call i8 @__ada_queue_has_open(ptr %self)
  %srv = icmp ne i8 %has, 0
  br i1 %srv, label %refuse, label %expire
expire:
  %wep = getelementptr i8, ptr %self, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  store i64 -1, ptr %wep  ; no longer in a selective wait
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  store ptr null, ptr %olp
  %atp = getelementptr i8, ptr %self, i64 59  ; Task_Control_Block.AWAITING_TERMINATE_ALTERNATIVE
  store i8 0, ptr %atp
  call void @__ada_task_unlock(ptr %self)
  ret i8 1
refuse:
  call void @__ada_task_unlock(ptr %self)
  ret i8 0
}

define linkonce_odr ptr @__ada_accept_try(ptr %self, i64 %entry_idx) {
entry:
  %qhp = getelementptr i8, ptr %self, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %peek = load atomic ptr, ptr %qhp monotonic, align 8
  %bare = icmp eq ptr %peek, null
  br i1 %bare, label %none, label %take
take:
  call void @__ada_task_lock(ptr %self)
  %rv = call ptr @__ada_queue_take(ptr %self, i64 %entry_idx)
  %got = icmp ne ptr %rv, null
  br i1 %got, label %chosen, label %unlock
chosen:
  %wep = getelementptr i8, ptr %self, i64 48  ; Task_Control_Block.ACCEPTING_ENTRY_INDEX
  store i64 -1, ptr %wep  ; no longer in a selective wait
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  store ptr null, ptr %olp
  %atp = getelementptr i8, ptr %self, i64 59  ; Task_Control_Block.AWAITING_TERMINATE_ALTERNATIVE
  store i8 0, ptr %atp
  br label %unlock
unlock:
  call void @__ada_task_unlock(ptr %self)
  ret ptr %rv
none:
  ret ptr null
}

define linkonce_odr i8 @__ada_open_entry(ptr %self, i64 %entry_idx) {
entry:
  %olp = getelementptr i8, ptr %self, i64 80  ; Task_Control_Block.OPEN_ENTRY_LIST
  %ol = load ptr, ptr %olp
  %noset = icmp eq ptr %ol, null
  br i1 %noset, label %none, label %init
init:
  %cnt = load i64, ptr %ol  ; the open-entry list counts itself first
  br label %wl
wl:
  %i = phi i64 [ 0, %init ], [ %i1, %adv ]
  %more = icmp slt i64 %i, %cnt
  br i1 %more, label %chk, label %none
chk:
  %i1 = add i64 %i, 1
  %ep = getelementptr i64, ptr %ol, i64 %i1
  %ev = load i64, ptr %ep
  %m = icmp eq i64 %ev, %entry_idx
  br i1 %m, label %found, label %adv
adv:
  br label %wl
found:
  ret i8 1
none:
  ret i8 0
}

define linkonce_odr i8 @__ada_queue_has_open(ptr %self) {
entry:
  %qhp = getelementptr i8, ptr %self, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  %head0 = load ptr, ptr %qhp
  br label %wl
wl:
  %cur = phi ptr [ %head0, %entry ], [ %nx, %adv ]
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %none, label %chk
chk:
  %ip = getelementptr i8, ptr %cur, i64 8  ; Rendezvous_Record.ENTRY_INDEX
  %iv = load i64, ptr %ip
  %open = call i8 @__ada_open_entry(ptr %self, i64 %iv)
  %isopen = icmp ne i8 %open, 0
  br i1 %isopen, label %found, label %adv
adv:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %nx = load ptr, ptr %nxp
  br label %wl
found:
  ret i8 1
none:
  ret i8 0
}

; a selective wait with nothing to serve parks on the task's own word
; until a caller signals it or the deadline of its delay alternative
; passes, which is the 1 it returns
define linkonce_odr i8 @__ada_select_block(ptr %self, i64 %deadline) {
entry:
  call void @__ada_spin_for_call(ptr %self)
  call void @__ada_task_lock(ptr %self)
  %apf = getelementptr i8, ptr %self, i64 61  ; Task_Control_Block.ABORT_PENDING
  %ap = load atomic i8, ptr %apf seq_cst, align 1
  %abrt = icmp ne i8 %ap, 0
  br i1 %abrt, label %wake, label %qchk
qchk:
  %has = call i8 @__ada_queue_has_open(ptr %self)
  %srv = icmp ne i8 %has, 0
  br i1 %srv, label %wake, label %dowait
dowait:
  %seq = call i32 @__ada_task_wake_seq(ptr %self)
  call void @__ada_task_unlock(ptr %self)
  %expired = call i32 @__ada_task_park(ptr %self, i32 %seq, i32 0, i64 %deadline)  ; spin_for_call already spent the spin
  %x = trunc i32 %expired to i8
  ret i8 %x
wake:
  call void @__ada_task_unlock(ptr %self)
  ret i8 0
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

; the served list belongs to the server and is walked on its own
; thread, so the completion needs the server's lock and no other
define linkonce_odr void @__ada_accept_complete(ptr %rv) {
entry:
  call void @__ada_served_unlink(ptr %rv)
  %cp = getelementptr i8, ptr %rv, i64 24  ; Rendezvous_Record.COMPLETION_WORD
  %wp = getelementptr i8, ptr %rv, i64 28  ; Rendezvous_Record.WAITER_PARKED
  store atomic i32 1, ptr %cp seq_cst, align 4
  call void @__ada_wake_word(ptr %cp, ptr %wp)
  ret void
}

; a call the server is done with leaves its served list, whether it is
; completed or handed on by a requeue
define linkonce_odr void @__ada_served_unlink(ptr %rv) {
entry:
  %tgtp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %tgt = load ptr, ptr %tgtp
  %svp = getelementptr i8, ptr %tgt, i64 88  ; Task_Control_Block.SERVED_RENDEZVOUS_LIST
  call void @__ada_task_lock(ptr %tgt)
  br label %wl
wl:
  %linkp = phi ptr [ %svp, %entry ], [ %nxp, %adv ]
  %cur = load ptr, ptr %linkp
  %isnull = icmp eq ptr %cur, null
  br i1 %isnull, label %pub, label %chk
chk:
  %nxp = getelementptr i8, ptr %cur, i64 32  ; Rendezvous_Record.NEXT
  %ism = icmp eq ptr %cur, %rv
  br i1 %ism, label %unlink, label %adv
adv:
  br label %wl
unlink:
  %nx = load ptr, ptr %nxp
  store ptr %nx, ptr %linkp
  br label %pub
pub:
  call void @__ada_task_unlock(ptr %tgt)
  ret void
}

; a caller withdraws its call from wherever the call is queued now:
; it locks the server the record names and reads the record again,
; and when a requeue moved the call meanwhile it follows it.  A call
; requeued without abort, or one being served, stays
define linkonce_odr i8 @__ada_rv_withdraw(ptr %rv) {
entry:
  %canp = getelementptr i8, ptr %rv, i64 73  ; Rendezvous_Record.CANCELLABLE
  %tp = getelementptr i8, ptr %rv, i64 0  ; Rendezvous_Record.TARGET_TASK
  %kp = getelementptr i8, ptr %rv, i64 72  ; Rendezvous_Record.TARGET_KIND
  br label %look
look:
  %can = load atomic i8, ptr %canp seq_cst, align 1
  %settled = icmp eq i8 %can, 0
  br i1 %settled, label %kept, label %where
where:
  %tgt = load atomic ptr, ptr %tp seq_cst, align 8
  %kind = load atomic i8, ptr %kp seq_cst, align 1
  %object = icmp ne i8 %kind, 0
  br i1 %object, label %lock_object, label %lock_task
lock_task:
  call void @__ada_task_lock(ptr %tgt)
  %tqhp = getelementptr i8, ptr %tgt, i64 40  ; Task_Control_Block.RENDEZVOUS_QUEUE_HEAD
  br label %held
lock_object:
  call void @__ada_prot_lock(ptr %tgt)
  %pqhp = getelementptr i8, ptr %tgt, i64 32  ; Protected_Header.QUEUE_HEAD
  br label %held
held:
  %qhp = phi ptr [ %tqhp, %lock_task ], [ %pqhp, %lock_object ]
  %tgt2 = load atomic ptr, ptr %tp seq_cst, align 8
  %kind2 = load atomic i8, ptr %kp seq_cst, align 1
  %can2 = load atomic i8, ptr %canp seq_cst, align 1
  %same_target = icmp eq ptr %tgt2, %tgt
  %same_kind = icmp eq i8 %kind2, %kind
  %same = and i1 %same_target, %same_kind
  %still = icmp ne i8 %can2, 0
  %pullable = and i1 %same, %still
  br i1 %pullable, label %pull, label %let_go
pull:
  %rm = call i8 @__ada_queue_unlink(ptr %qhp, ptr %rv)
  br label %let_go
let_go:
  %found = phi i8 [ 0, %held ], [ %rm, %pull ]
  br i1 %object, label %unlock_object, label %unlock_task
unlock_object:
  call void @__ada_prot_unlock(ptr %tgt)
  br label %judge
unlock_task:
  call void @__ada_task_unlock(ptr %tgt)
  br label %judge
judge:
  br i1 %same, label %answer, label %look
answer:
  ret i8 %found
kept:
  ret i8 0
}

; Exception identity globals
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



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
declare void @sparrow__http__streams__send_s4037670866(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare void @sparrow__http__streams__send_bytes_s2175346872(ptr nonnull readonly dereferenceable(16), {ptr, ptr})
declare void @sparrow__http__streams__close_s3100738348(ptr nonnull readonly dereferenceable(16))
declare i8 @sparrow__http__streams__is_open_s3565073231(ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__add_s3832205082(ptr nonnull, ptr nonnull readonly dereferenceable(16), ptr nonnull dereferenceable(1))
declare void @sparrow__http__streams__add_s2742914731(ptr nonnull, ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__remove_s2742914731(ptr nonnull, ptr nonnull readonly dereferenceable(16))
declare void @sparrow__http__streams__send_s3371722426(ptr nonnull, {ptr, ptr})
declare void @sparrow__http__streams__send_bytes_s4245842320(ptr nonnull, {ptr, ptr})
declare i32 @sparrow__http__streams__count_s2995968945(ptr nonnull readonly)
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

  ; [arena.ads:15:4]
  ; CONST Max_Players : i32
  ; [arena.ads:16:4]
  ; CONST Bot_Count : i32
  ; [arena.adb:16:4]
  ; CONST World_Size : double
  ; [arena.adb:17:4]
  ; CONST Pellet_Count : i32
  ; [arena.adb:18:4]
  ; CONST Start_Mass : double
  ; [arena.adb:19:4]
  ; CONST Pellet_Mass : double
  ; [arena.adb:20:4]
  ; CONST Eat_Ratio : double
  ; [arena.adb:29:4]
  ; CONST Tick : i64
@arena__tick = global i64 3300
  ; [arena.adb:30:4]
  ; CONST Tick_Seconds : double
@arena__tick_seconds = global double 0x3FA0E5604189374B
  ; [arena.adb:31:4]
  ; CONST Bot_Respawn : i64
@arena__bot_respawn = global i64 300000
  ; [arena.adb:32:4]
  ; CONST Bot_Thinking : i64
@arena__bot_thinking = global i64 30000
  ; [arena.adb:36:4]
  ; CONST Bot_Names : ptr
@arena__bot_names = global [12 x [8 x i8]] zeroinitializer, align 4
  ; [arena.adb:65:4]
  ; VAR Dice : i64
@arena__dice = global i64 -7046029254386353131

; ============================================================
; FUNCTION Random
  ; [arena.adb:67:4]
; ============================================================
define double @arena__random_s3647675302(i64 %p0) {
entry:
  %unused_s12625 = alloca i64
  store i64 %p0, ptr %unused_s12625
  ; [arena.adb:69:7]
  ; ASSIGN Dice :=
  %t5 = load i64, ptr @arena__dice
  ; apply Shift_Left (function)
  %t6 = load i64, ptr @arena__dice
  %t7 = add i32 0, 13
  %t10 = icmp sge i32 %t7, 0
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L4:
  %t14 = call i64 @interfaces__shift_left_s2218569712(i64 %t6, i32 %t7)
  %t15 = xor i64 %t5, %t14
  store i64 %t15, ptr @arena__dice  ; assignment
  ; [arena.adb:70:7]
  ; ASSIGN Dice :=
  %t17 = load i64, ptr @arena__dice
  ; apply Shift_Right (function)
  %t18 = load i64, ptr @arena__dice
  %t19 = add i32 0, 7
  %t22 = icmp sge i32 %t19, 0
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L7, label %L6, !prof !1
L6:
  br label %L5  ; bound check
L7:
  %t25 = call i64 @interfaces__shift_right_s2218569712(i64 %t18, i32 %t19)
  %t26 = xor i64 %t17, %t25
  store i64 %t26, ptr @arena__dice  ; assignment
  ; [arena.adb:71:7]
  ; ASSIGN Dice :=
  %t28 = load i64, ptr @arena__dice
  ; apply Shift_Left (function)
  %t29 = load i64, ptr @arena__dice
  %t30 = add i32 0, 17
  %t33 = icmp sge i32 %t30, 0
  %t34 = icmp sle i32 %t30, 2147483647
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L9, label %L8, !prof !1
L8:
  br label %L5  ; bound check
L9:
  %t36 = call i64 @interfaces__shift_left_s2218569712(i64 %t29, i32 %t30)
  %t37 = xor i64 %t28, %t36
  store i64 %t37, ptr @arena__dice  ; assignment
  ; [arena.adb:72:7]
  ; RETURN from Random
  ; apply LONG_FLOAT (type conversion)
  ; apply Shift_Right (function)
  %t39 = load i64, ptr @arena__dice
  %t40 = add i32 0, 11
  %t43 = icmp sge i32 %t40, 0
  %t44 = icmp sle i32 %t40, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L11, label %L10, !prof !1
L10:
  br label %L5  ; bound check
L11:
  %t46 = call i64 @interfaces__shift_right_s2218569712(i64 %t39, i32 %t40)
  %t47 = uitofp i64 %t46 to double
  %t49 = add i32 0, 53
  %t51 = fcmp oeq double 0x4000000000000000, 0.0
  %t52 = icmp slt i32 %t49, 0
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L13, label %L12, !prof !0
L13:
  br label %L5  ; 0.0 ** negative
L12:
  %t54 = sitofp i32 %t49 to double
  %t55 = call double @llvm.pow.f64(double 0x4000000000000000, double %t54)
  %t57 = fcmp oeq double %t55, 0.0
  br i1 %t57, label %L14, label %L15, !prof !0
L14:
  br label %L5  ; float division by zero
L15:
  %t56 = fdiv double %t47, %t55
  ret double %t56
}


; ============================================================
; PROCEDURE Reset
  ; [arena.adb:75:4]
; ============================================================
define void @arena__reset_s2626388080(i64 %p0) {
entry:
  %unused_s12627 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L17, label %L16, !prof !1  ; stack extent probe
L16:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L17
L17:
  store i64 %p0, ptr %unused_s12627
  ; [arena.adb:77:7]
  ; ASSIGN Dice :=
  %t5 = load i64, ptr @arena__dice
  ; apply Unsigned_64 (type conversion)
  %t6 = call i64 @sparrow__os__unix_nanoseconds_s2187272380()
  %t9 = icmp uge i64 %t6, 0
  %t10 = icmp sge i64 %t6, 0
  %t11 = and i1 %t10, %t9
  %t12 = icmp ule i64 %t6, 18446744073709551615
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L19, label %L18, !prof !1
L18:
  br label %L20
L20:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L19:
  %t15 = xor i64 %t5, %t6
  store i64 %t15, ptr @arena__dice  ; assignment
  ; [arena.adb:78:7]
  ; IF statement
  ; -- evaluate condition
  %t17 = load i64, ptr @arena__dice
  %t18 = add i32 0, 0
  %t20 = zext i32 %t18 to i64
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L22, label %L23  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L22:
  ; [arena.adb:79:10]
  ; ASSIGN Dice :=
  %t23 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t25 = sext i32 %t23 to i64
  store i64 %t25, ptr @arena__dice  ; assignment
  br label %L21
L23:
  br label %L21
  ; -- END IF
L21:
  ret void
}


; ============================================================
; FUNCTION Random
  ; [arena.adb:83:4]
; ============================================================
define double @arena__random_s2393640751(double %p0, double %p1) inlinehint {
entry:
  %low_s12629 = alloca double
  %high_s12630 = alloca double
  store double %p0, ptr %low_s12629
  store double %p1, ptr %high_s12630
  ; [arena.adb:83:71]
  ; RETURN from Random
  %t5 = load double, ptr %low_s12629
  %t6 = load double, ptr %high_s12630
  %t7 = load double, ptr %low_s12629
  %t8 = fsub double %t6, %t7
  ; apply LONG_FLOAT (type conversion)
  ; apply Random (function)
  %t9 = load i64, ptr @arena__dice
  %t10 = call double @arena__random_s3647675302(i64 %t9)
  %t11 = fmul double %t8, %t10
  %t12 = fadd double %t5, %t11
  ret double %t12
}


; ============================================================
; FUNCTION Random_Hue
  ; [arena.adb:84:4]
; ============================================================
define i32 @arena__random_hue_s2162345698() inlinehint {
entry:
  ; [arena.adb:84:51]
  ; RETURN from Random_Hue
  ; apply NATURAL (type conversion)
  ; apply Random (function)
  %t7 = call double @arena__random_s2393640751(double 0x0000000000000000, double 0x4076700000000000)
  %t8 = call double @llvm.round.f64(double %t7)
  %t9 = fcmp oge double %t8, 0xC1E0000000000000
  %t10 = fcmp olt double %t8, 0x41E0000000000000
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L29, label %L28, !prof !1
L28:
  br label %L30
L30:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; real value outside the integer target's representation
  unreachable
L29:
  %t13 = fptosi double %t8 to i32
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L32, label %L31, !prof !1
L31:
  br label %L30  ; bound check
L32:
  ret i32 %t13
}


; ============================================================
; FUNCTION Radius
  ; [arena.adb:86:4]
; ============================================================
define double @arena__radius_s2973613743(double %p0) inlinehint {
entry:
  %mass_s12633 = alloca double
  store double %p0, ptr %mass_s12633
  ; [arena.adb:86:66]
  ; RETURN from Radius
  ; apply Sqrt (function)
  %t6 = load double, ptr %mass_s12633
  %t7 = call double @sqrt(double %t6)
  %t8 = fmul double 0x4018000000000000, %t7
  ret double %t8
}


; ============================================================
; FUNCTION Speed
  ; [arena.adb:87:4]
; ============================================================
define double @arena__speed_s2973613743(double %p0) inlinehint {
entry:
  %mass_s12635 = alloca double
  store double %p0, ptr %mass_s12635
  ; [arena.adb:87:67]
  ; RETURN from Speed
  ; apply Power (function)
  %t6 = load double, ptr %mass_s12635
  %t8 = fsub double 0.0, 0x3FC999999999999A
  %t9 = call double @pow(double %t6, double %t8)
  %t10 = fmul double 0x4071800000000000, %t9
  ret double %t10
}


; ============================================================
; FUNCTION Distance
  ; [arena.adb:88:4]
; ============================================================
define double @arena__distance_s2202744007(double %p0, double %p1, double %p2, double %p3) inlinehint {
entry:
  %a_x_s12637 = alloca double
  %a_y_s12638 = alloca double
  %b_x_s12639 = alloca double
  %b_y_s12640 = alloca double
  store double %p0, ptr %a_x_s12637
  store double %p1, ptr %a_y_s12638
  store double %p2, ptr %b_x_s12639
  store double %p3, ptr %b_y_s12640
  ; [arena.adb:89:12]
  ; RETURN from Distance
  ; apply Sqrt (function)
  %t5 = load double, ptr %a_x_s12637
  %t6 = load double, ptr %b_x_s12639
  %t7 = fsub double %t5, %t6
  %t8 = add i32 0, 2
  %t10 = fcmp oeq double %t7, 0.0
  %t11 = icmp slt i32 %t8, 0
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L40, label %L39, !prof !0
L40:
  br label %L41
L41:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; 0.0 ** negative
  unreachable
L39:
  %t14 = sitofp i32 %t8 to double
  %t15 = call double @llvm.pow.f64(double %t7, double %t14)
  %t16 = load double, ptr %a_y_s12638
  %t17 = load double, ptr %b_y_s12640
  %t18 = fsub double %t16, %t17
  %t19 = add i32 0, 2
  %t21 = fcmp oeq double %t18, 0.0
  %t22 = icmp slt i32 %t19, 0
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L43, label %L42, !prof !0
L43:
  br label %L41  ; 0.0 ** negative
L42:
  %t24 = sitofp i32 %t19 to double
  %t25 = call double @llvm.pow.f64(double %t18, double %t24)
  %t26 = fadd double %t15, %t25
  %t27 = call double @sqrt(double %t26)
  ret double %t27
}


; ============================================================
; FUNCTION Clamp
  ; [arena.adb:90:4]
; ============================================================
define double @arena__clamp_s2973613743(double %p0) inlinehint nounwind uwtable {
entry:
  %value_s12642 = alloca double
  store double %p0, ptr %value_s12642
  ; [arena.adb:90:72]
  ; RETURN from Clamp
  %t9 = load double, ptr %value_s12642
  %t10 = fcmp olt double 0x40A7700000000000, %t9
  %t7 = select i1 %t10, double 0x40A7700000000000, double %t9  ; 'MIN
  %t11 = fcmp ogt double 0x0000000000000000, %t7
  %t5 = select i1 %t11, double 0x0000000000000000, double %t7  ; 'MAX
  ret double %t5
}


; ============================================================
; FUNCTION View_Half
  ; [arena.adb:94:4]
; ============================================================
define double @arena__view_half_s2973613743(double %p0) inlinehint {
entry:
  %mass_s12644 = alloca double
  store double %p0, ptr %mass_s12644
  ; [arena.adb:94:72]
  ; RETURN from View_Half
  ; apply Power (function)
  ; apply Radius (function)
  %t6 = load double, ptr %mass_s12644
  %t7 = call double @arena__radius_s2973613743(double %t6)
  ; apply Radius (function)
  %t9 = call double @arena__radius_s2973613743(double 0x4024000000000000)
  %t11 = fcmp oeq double %t9, 0.0
  br i1 %t11, label %L48, label %L49, !prof !0
L48:
  br label %L50
L50:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; float division by zero
  unreachable
L49:
  %t10 = fdiv double %t7, %t9
  %t14 = call double @pow(double %t10, double 0x3FD6666666666666)
  %t15 = fmul double 0x4095E00000000000, %t14
  ret double %t15
}


; ============================================================
; FUNCTION Rounded
  ; [arena.adb:96:4]
; ============================================================
define i64 @arena__rounded_s3490727036(double %p0) inlinehint {
entry:
  %value_s12646 = alloca double
  store double %p0, ptr %value_s12646
  ; [arena.adb:96:63]
  ; RETURN from Rounded
  ; apply Long (type conversion)
  %t5 = load double, ptr %value_s12646
  %t6 = call double @llvm.round.f64(double %t5)
  %t7 = fcmp oge double %t6, 0xC3E0000000000000
  %t8 = fcmp olt double %t6, 0x43E0000000000000
  %t9 = and i1 %t7, %t8
  br i1 %t9, label %L54, label %L53, !prof !1
L53:
  br label %L55
L55:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; real value outside the integer target's representation
  unreachable
L54:
  %t11 = fptosi double %t6 to i64
  ; bound check omitted: the operands confine the value to Long
  ret i64 %t11
}

; Protected object: World
@arena__world = global [20416 x i8] zeroinitializer, align 8  ; protected object

; Protected body: World

; ============================================================
; PROCEDURE Place
  ; [arena.adb:113:7]
; ============================================================
define void @arena__world__place_s3092386869(ptr %__po, ptr nonnull noalias nocapture dereferenceable(20) %p0) {
entry:
  %t7 = alloca [20 x i8]  ; record aggregate
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %item_s12656 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:114:10]
  ; ASSIGN Item :=
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  ; apply Random (function)
  %t11 = call double @arena__random_s2393640751(double 0x0000000000000000, double 0x40A7700000000000)
  store double %t11, ptr %t8
  %t12 = getelementptr i8, ptr %t7, i64 8  ; field
  ; apply Random (function)
  %t15 = call double @arena__random_s2393640751(double 0x0000000000000000, double 0x40A7700000000000)
  store double %t15, ptr %t12
  %t16 = getelementptr i8, ptr %t7, i64 16  ; field
  %t17 = call i32 @arena__random_hue_s2162345698()
  store i32 %t17, ptr %t16
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12656, ptr %t7, i64 20, i1 false)
  ret void
}


; ============================================================
; PROCEDURE Spawn
  ; [arena.adb:118:7]
; ============================================================
define void @arena__world__spawn_s3635550644(ptr %__po, i8 %p0) {
entry:
  %id_s12658 = alloca i8
  %best_x_s12659 = alloca double
  %best_y_s12660 = alloca double
  %best_room_s12661 = alloca double
  %attempt_s12662 = alloca i32  ; loop parameter
  %x_s12663 = alloca double
  %y_s12664 = alloca double
  %room_s12665 = alloca double
  %other__component_s12666 = alloca ptr  ; the component this iteration names
  %t22 = alloca i64  ; which component the iteration is at
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  store i8 %p0, ptr %id_s12658
  ; [arena.adb:119:10]
  ; VAR Best_X : double
  %t6 = fadd double 0.0, 0x4097700000000000  ; folded static universal_real
  store double %t6, ptr %best_x_s12659
  ; VAR Best_Y : double
  %t7 = fadd double 0.0, 0x4097700000000000  ; folded static universal_real
  store double %t7, ptr %best_y_s12660
  ; [arena.adb:120:10]
  ; VAR Best_Room : double
  %t9 = fsub double 0.0, 0x3FF0000000000000
  store double %t9, ptr %best_room_s12661
  ; [arena.adb:122:10]
  ; FOR Attempt IN  ... LOOP
  ; -- storage for loop parameter Attempt
  ; -- compute range bounds
  %t10 = add i32 0, 1
  %t11 = add i32 0, 8
  ; -- loop.entry: no iteration at all if the range is null
  %Attempt.range.null = icmp sgt i32 %t10, %t11
  br i1 %Attempt.range.null, label %L63, label %L60, !prof !5  ; -> loop.exit / loop.init
L60:
  store i32 %t10, ptr %attempt_s12662
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L61
L61:
  %t14 = load i32, ptr %attempt_s12662
  ; [arena.adb:123:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [arena.adb:124:16]
  ; CONST X : double
  ; apply Random (function)
  %t16 = fadd double 0.0, 0x40A6A80000000000  ; folded static universal_real
  %t17 = call double @arena__random_s2393640751(double 0x4059000000000000, double %t16)
  store double %t17, ptr %x_s12663
  ; [arena.adb:125:16]
  ; CONST Y : double
  ; apply Random (function)
  %t19 = fadd double 0.0, 0x40A6A80000000000  ; folded static universal_real
  %t20 = call double @arena__random_s2393640751(double 0x4059000000000000, double %t19)
  store double %t20, ptr %y_s12664
  ; [arena.adb:126:16]
  ; VAR Room : double
  store double 0x40A7700000000000, ptr %room_s12665
  ; [arena.adb:128:16]
  ; FOR Other OF  ... LOOP
  ; -- where the component Other names lives
  ; -- the array, evaluated once
  %Other.last = sub i64 76, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Other.none = icmp sle i64 76, 0
  br i1 %Other.none, label %L67, label %L64, !prof !5  ; -> loop.exit / loop.init
L64:
  store i64 0, ptr %t22
  %iteration.mark.28 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L65
L65:
  %t29 = load i64, ptr %t22
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %t29  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %other__component_s12666  ; the component this iteration names
  ; [arena.adb:129:19]
  ; IF statement
  ; -- evaluate condition
  %t31 = load ptr, ptr %other__component_s12666  ; renamed address
  %t32 = getelementptr i8, ptr %t31, i64 0  ; field
  %t33 = load i8, ptr %t32  ; .Active
  %t34 = icmp ne i8 %t33, 0
  br label %Landthen_check71
Landthen_check71:
  br i1 %t34, label %Landthen_right69, label %Landthen_done70
Landthen_right69:
  %t35 = load ptr, ptr %other__component_s12666  ; renamed address
  %t36 = getelementptr i8, ptr %t35, i64 1  ; field
  %t37 = load i8, ptr %t36  ; .Alive
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge72
Landthen_merge72:
  br label %Landthen_done70
Landthen_done70:
  %t39 = phi i1 [ false, %Landthen_check71 ], [ %t38, %Landthen_merge72 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Landthen_check75
Landthen_check75:
  br i1 %t41, label %Landthen_right73, label %Landthen_done74
Landthen_right73:
  %t42 = load ptr, ptr %other__component_s12666  ; renamed address
  %t43 = getelementptr i8, ptr %t42, i64 58  ; field
  %t44 = load double, ptr %t43  ; .Mass
  %t46 = fcmp ogt double %t44, 0x4024000000000000
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_merge76
Landthen_merge76:
  br label %Landthen_done74
Landthen_done74:
  %t49 = phi i1 [ false, %Landthen_check75 ], [ %t48, %Landthen_merge76 ]
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L77, label %L78  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L77:
  ; [arena.adb:130:22]
  ; ASSIGN Room :=
  %t53 = load double, ptr %room_s12665
  ; apply Distance (function)
  %t54 = load double, ptr %x_s12663
  %t55 = load double, ptr %y_s12664
  %t56 = load ptr, ptr %other__component_s12666  ; renamed address
  %t57 = getelementptr i8, ptr %t56, i64 42  ; field
  %t58 = load double, ptr %t57  ; .X
  %t59 = load ptr, ptr %other__component_s12666  ; renamed address
  %t60 = getelementptr i8, ptr %t59, i64 50  ; field
  %t61 = load double, ptr %t60  ; .Y
  %t62 = call double @arena__distance_s2202744007(double %t54, double %t55, double %t58, double %t61)
  ; apply Radius (function)
  %t63 = load ptr, ptr %other__component_s12666  ; renamed address
  %t64 = getelementptr i8, ptr %t63, i64 58  ; field
  %t65 = load double, ptr %t64  ; .Mass
  %t66 = call double @arena__radius_s2973613743(double %t65)
  %t67 = fsub double %t62, %t66
  %t68 = fcmp olt double %t53, %t67
  %t52 = select i1 %t68, double %t53, double %t67  ; 'MIN
  store double %t52, ptr %room_s12665  ; assignment
  br label %L68
L78:
  br label %L68
  ; -- END IF
L68:
  br label %L66
L66:
  %t70 = icmp eq i64 %t29, %Other.last
  br i1 %t70, label %L67, label %L79  ; -> loop.exit / loop.inc
L79:
  %t71 = add nsw i64 %t29, 1
  store i64 %t71, ptr %t22
  br label %L65
L67:
  ; [arena.adb:133:16]
  ; IF statement
  ; -- evaluate condition
  %t72 = load double, ptr %room_s12665
  %t73 = load double, ptr %best_room_s12661
  %t74 = fcmp ogt double %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L81, label %L82  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L81:
  ; [arena.adb:134:19]
  ; ASSIGN Best_X :=
  %t77 = load double, ptr %x_s12663
  store double %t77, ptr %best_x_s12659  ; assignment
  ; [arena.adb:135:19]
  ; ASSIGN Best_Y :=
  %t79 = load double, ptr %y_s12664
  store double %t79, ptr %best_y_s12660  ; assignment
  ; [arena.adb:136:19]
  ; ASSIGN Best_Room :=
  %t81 = load double, ptr %room_s12665
  store double %t81, ptr %best_room_s12661  ; assignment
  br label %L80
L82:
  br label %L80
  ; -- END IF
L80:
  br label %L62
L62:
  %Attempt.at.last = icmp eq i32 %t14, %t11
  br i1 %Attempt.at.last, label %L63, label %L83  ; -> loop.exit / loop.inc
L83:
  %t84 = add nsw i32 %t14, 1
  store i32 %t84, ptr %attempt_s12662
  br label %L61
L63:
  ; [arena.adb:140:10]
  ; ASSIGN .Alive :=
  %t86 = load i8, ptr %id_s12658, !range !7
  %t87 = sext i8 %t86 to i32
  %t88 = zext i32 %t87 to i64
  %elt.offset = sub nsw i64 %t88, 1  ; index - A'FIRST
  %a.elt.addr.90 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t91 = getelementptr i8, ptr %a.elt.addr.90, i64 1  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t91  ; assignment
  ; [arena.adb:142:10]
  ; ASSIGN .Mass :=
  %t94 = load i8, ptr %id_s12658, !range !7
  %t95 = sext i8 %t94 to i32
  %t96 = zext i32 %t95 to i64
  %elt.offset.97 = sub nsw i64 %t96, 1  ; index - A'FIRST
  %a.elt.addr.98 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.97  ; &A (I) (composite component)
  %t99 = getelementptr i8, ptr %a.elt.addr.98, i64 58  ; field
  ; [arena.adb:142:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t100 = load i8, ptr %id_s12658, !range !7
  %t103 = sext i8 %t100 to i32
  %t104 = icmp sge i32 %t103, 65
  %t105 = icmp sle i32 %t103, 76
  %t106 = and i1 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br i1 %t108, label %L85, label %L86  ; IF expression condition
L85:
  ; apply Random (function)
  %t112 = call double @arena__random_s2393640751(double 0x3FE999999999999A, double 0x4018000000000000)
  %t113 = fmul double 0x4024000000000000, %t112
  br label %L87
L87:
  br label %L84
L86:
  br label %L88
L88:
  br label %L84
L84:
  %t115 = phi double [ %t113, %L87 ], [ 0x4024000000000000, %L88 ]
  store double %t115, ptr %t99  ; assignment
  ; [arena.adb:143:10]
  ; ASSIGN .X :=
  %t117 = load i8, ptr %id_s12658, !range !7
  %t118 = sext i8 %t117 to i32
  %t119 = zext i32 %t118 to i64
  %elt.offset.120 = sub nsw i64 %t119, 1  ; index - A'FIRST
  %a.elt.addr.121 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.120  ; &A (I) (composite component)
  %t122 = getelementptr i8, ptr %a.elt.addr.121, i64 42  ; field
  %t123 = load double, ptr %best_x_s12659
  store double %t123, ptr %t122  ; assignment
  ; [arena.adb:144:10]
  ; ASSIGN .Y :=
  %t125 = load i8, ptr %id_s12658, !range !7
  %t126 = sext i8 %t125 to i32
  %t127 = zext i32 %t126 to i64
  %elt.offset.128 = sub nsw i64 %t127, 1  ; index - A'FIRST
  %a.elt.addr.129 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.128  ; &A (I) (composite component)
  %t130 = getelementptr i8, ptr %a.elt.addr.129, i64 50  ; field
  %t131 = load double, ptr %best_y_s12660
  store double %t131, ptr %t130  ; assignment
  ; [arena.adb:145:10]
  ; ASSIGN .Aim_X :=
  %t133 = load i8, ptr %id_s12658, !range !7
  %t134 = sext i8 %t133 to i32
  %t135 = zext i32 %t134 to i64
  %elt.offset.136 = sub nsw i64 %t135, 1  ; index - A'FIRST
  %a.elt.addr.137 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.136  ; &A (I) (composite component)
  %t138 = getelementptr i8, ptr %a.elt.addr.137, i64 66  ; field
  %t139 = load double, ptr %best_x_s12659
  store double %t139, ptr %t138  ; assignment
  ; [arena.adb:146:10]
  ; ASSIGN .Aim_Y :=
  %t141 = load i8, ptr %id_s12658, !range !7
  %t142 = sext i8 %t141 to i32
  %t143 = zext i32 %t142 to i64
  %elt.offset.144 = sub nsw i64 %t143, 1  ; index - A'FIRST
  %a.elt.addr.145 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.144  ; &A (I) (composite component)
  %t146 = getelementptr i8, ptr %a.elt.addr.145, i64 74  ; field
  %t147 = load double, ptr %best_y_s12660
  store double %t147, ptr %t146  ; assignment
  ; [arena.adb:147:10]
  ; ASSIGN .Eaten_By :=
  %t149 = load i8, ptr %id_s12658, !range !7
  %t150 = sext i8 %t149 to i32
  %t151 = zext i32 %t150 to i64
  %elt.offset.152 = sub nsw i64 %t151, 1  ; index - A'FIRST
  %a.elt.addr.153 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.152  ; &A (I) (composite component)
  %t154 = getelementptr i8, ptr %a.elt.addr.153, i64 106  ; field
  %t155 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t155, ptr %t154  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Prepare
  ; [arena.adb:150:7]
; ============================================================
define void @arena__world__prepare_s3825267641(ptr %__po) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %item__component_s12669 = alloca ptr  ; the component this iteration names
  %t9 = alloca i64  ; which component the iteration is at
  %id_s12671 = alloca i8  ; loop parameter
  %ss.mark.29 = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L90, label %L89, !prof !1  ; stack extent probe
L89:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L90
L90:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [arena.adb:151:10]
  ; CALL Reset
  ; apply Reset (procedure)
  %t8 = load i64, ptr @arena__dice
  call void @arena__reset_s2626388080(i64 %t8)
  ; [arena.adb:152:10]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %Item.last = sub i64 600, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 600, 0
  br i1 %Item.none, label %L94, label %L91, !prof !5  ; -> loop.exit / loop.init
L91:
  store i64 0, ptr %t9
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L92
L92:
  %t16 = load i64, ptr %t9
  %a.elt.addr = getelementptr inbounds [20 x i8], ptr %arena__world__pellets_s0, i64 %t16  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %item__component_s12669  ; the component this iteration names
  ; [arena.adb:153:13]
  ; CALL Place
  ; apply Place (procedure)
  %t18 = load ptr, ptr %item__component_s12669  ; renamed address
  call void @arena__world__place_s3092386869(ptr %__po, ptr %t18)
  br label %L93
L93:
  %t20 = icmp eq i64 %t16, %Item.last
  br i1 %t20, label %L94, label %L95  ; -> loop.exit / loop.inc
L95:
  %t21 = add nsw i64 %t16, 1
  store i64 %t21, ptr %t9
  br label %L92
L94:
  ; [arena.adb:155:10]
  ; FOR Id IN  ... LOOP
  ; -- storage for loop parameter Id
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Id.range.null = trunc i32 65 to i8
  %t25 = trunc i32 76 to i8
  %t26 = icmp sgt i32 65, 76
  br i1 %t26, label %L99, label %L96, !prof !5  ; -> loop.exit / loop.init
L96:
  store i8 %Id.range.null, ptr %id_s12671
  %iteration.mark.27 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L97
L97:
  %t28 = load i8, ptr %id_s12671
  %ss.mark.entry.30 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.30, ptr %ss.mark.29
  ; [arena.adb:156:13]
  ; ASSIGN .Active :=
  %t32 = load i8, ptr %id_s12671, !range !8
  %t33 = sext i8 %t32 to i32
  %t34 = zext i32 %t33 to i64
  %elt.offset = sub nsw i64 %t34, 1  ; index - A'FIRST
  %a.elt.addr.36 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t37 = getelementptr i8, ptr %a.elt.addr.36, i64 0  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t37  ; assignment
  ; [arena.adb:157:13]
  ; ASSIGN indexed/slice :=
  %t40 = load i8, ptr %id_s12671, !range !8
  %t41 = sext i8 %t40 to i32
  %t42 = zext i32 %t41 to i64
  %elt.offset.43 = sub nsw i64 %t42, 1  ; index - A'FIRST
  %a.elt.addr.44 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.43  ; &A (I) (composite component)
  %t45 = getelementptr i8, ptr %a.elt.addr.44, i64 2  ; field
  %t46 = add i32 0, 1
  %t47 = add i32 0, 8
  %t48 = sext i32 %t46 to i64
  %t49 = sext i32 %t47 to i64
  %t52 = icmp slt i64 %t48, 1
  %t53 = icmp sgt i64 %t48, 32
  %t54 = or i1 %t52, %t53
  %t55 = icmp slt i64 %t49, 1
  %t56 = or i1 %t54, %t55
  %t57 = icmp sgt i64 %t49, 32
  %t58 = or i1 %t56, %t57
  %t59 = icmp sle i64 %t48, %t49
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L100, label %L101, !prof !0
L100:
  br label %L102
L102:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; slice bound outside array
  unreachable
L101:
  %t62 = sub i64 %t48, 1  ; slice start - array low
  %t63 = sext i64 %t48 to i128
  %t64 = sext i64 %t49 to i128
  %t65 = sub i128 %t64, %t63
  %t66 = add i128 %t65, 1
  %t67 = icmp sgt i128 %t63, %t64
  %t68 = select i1 %t67, i128 0, i128 %t66
  %t69 = trunc i128 %t68 to i64
  ; apply Bot_Names (symbol)
  %t71 = load i8, ptr %id_s12671, !range !8
  %t72 = sext i8 %t71 to i32
  %t73 = zext i32 %t72 to i64
  %elt.offset.74 = sub nsw i64 %t73, 65  ; index - A'FIRST
  %a.elt.addr.75 = getelementptr inbounds [8 x i8], ptr @arena__bot_names, i64 %elt.offset.74  ; &A (I) (composite component)
  %t79 = sext i64 1 to i128
  %t80 = sext i64 8 to i128
  %t81 = sub i128 %t80, %t79
  %t82 = add i128 %t81, 1
  %t83 = icmp sgt i128 %t79, %t80
  %t84 = select i1 %t83, i128 0, i128 %t82
  %t85 = trunc i128 %t84 to i64
  %t86 = icmp ne i64 %t85, %t69
  br i1 %t86, label %L103, label %L104, !prof !0
L103:
  br label %L102  ; length check failed
L104:
  %a.elt.addr.87 = getelementptr inbounds [1 x i8], ptr %t45, i64 %t62  ; &A (component)
  %a.elt.addr.88 = getelementptr inbounds [1 x i8], ptr %a.elt.addr.75, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.87, ptr %a.elt.addr.88, i64 %t69, i1 false)
  ; [arena.adb:158:13]
  ; ASSIGN .Name_Length :=
  %t90 = load i8, ptr %id_s12671, !range !8
  %t91 = sext i8 %t90 to i32
  %t92 = zext i32 %t91 to i64
  %elt.offset.93 = sub nsw i64 %t92, 1  ; index - A'FIRST
  %a.elt.addr.94 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.93  ; &A (I) (composite component)
  %t95 = getelementptr i8, ptr %a.elt.addr.94, i64 34  ; field
  ; apply Trim (function)
  ; apply Bot_Names (symbol)
  %t98 = load i8, ptr %id_s12671, !range !8
  %t99 = sext i8 %t98 to i32
  %t100 = zext i32 %t99 to i64
  %elt.offset.101 = sub nsw i64 %t100, 65  ; index - A'FIRST
  %a.elt.addr.102 = getelementptr inbounds [8 x i8], ptr @arena__bot_names, i64 %elt.offset.101  ; &A (I) (composite component)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.elt.addr.102, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t106 = call {ptr, ptr} @sparrow__strings__trim_s2586365899({ptr, ptr} %fat, i8 1)
  %a.bounds = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t112 = sext i32 %a1.first to i64
  %t113 = sext i32 %a1.last to i64
  %t114 = sub i64 %t113, %t112
  %t115 = add i64 %t114, 1
  %t116 = icmp sgt i64 %t112, %t113
  %t117 = select i1 %t116, i64 0, i64 %t115
  %t120 = sext i32 0 to i64
  %t121 = sext i32 2147483647 to i64
  %t122 = icmp sge i64 %t117, %t120
  %t123 = icmp sle i64 %t117, %t121
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L106, label %L105, !prof !1
L105:
  br label %L102  ; bound check
L106:
  %t125 = trunc i64 %t117 to i32
  store i32 %t125, ptr %t95  ; assignment
  ; [arena.adb:159:13]
  ; ASSIGN .Hue :=
  %t127 = load i8, ptr %id_s12671, !range !8
  %t128 = sext i8 %t127 to i32
  %t129 = zext i32 %t128 to i64
  %elt.offset.130 = sub nsw i64 %t129, 1  ; index - A'FIRST
  %a.elt.addr.131 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.130  ; &A (I) (composite component)
  %t132 = getelementptr i8, ptr %a.elt.addr.131, i64 38  ; field
  %t133 = call i32 @arena__random_hue_s2162345698()
  store i32 %t133, ptr %t132  ; assignment
  ; [arena.adb:160:13]
  ; CALL Spawn
  ; apply Spawn (procedure)
  %t134 = load i8, ptr %id_s12671, !range !8
  call void @arena__world__spawn_s3635550644(ptr %__po, i8 %t134)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.29
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L98
L98:
  %Id.at.last = icmp eq i8 %t28, %t25
  br i1 %Id.at.last, label %L99, label %L107  ; -> loop.exit / loop.inc
L107:
  %t138 = add nsw i8 %t28, 1
  store i8 %t138, ptr %id_s12671
  br label %L97
L99:
  ; [arena.adb:162:10]
  ; ASSIGN Ready :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %arena__world__ready_s0  ; assignment
  %ss.mark.held.141 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.141)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Add
  ; [arena.adb:165:7]
; ============================================================
define void @arena__world__add_s3253801521(ptr %__po, {ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(16) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %name_s12672 = alloca {ptr, ptr}
  %slot_s12675 = alloca i8  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L109, label %L108, !prof !1  ; stack extent probe
L108:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L109
L109:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  store {ptr, ptr} %p0, ptr %name_s12672
  %socket_s12673 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %added_s12674 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [arena.adb:166:10]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %added_s12674  ; assignment
  ; [arena.adb:167:10]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i8, ptr %arena__world__ready_s0
  %t10 = icmp ne i8 %t8, 0
  %t11 = xor i1 %t10, 1
  %t9 = zext i1 %t11 to i8
  %t12 = icmp ne i8 %t9, 0
  br i1 %t12, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [arena.adb:168:13]
  ; CALL Prepare
  ; apply Prepare (procedure)
  call void @arena__world__prepare_s3825267641(ptr %__po)
  br label %L110
L112:
  br label %L110
  ; -- END IF
L110:
  ; [arena.adb:170:10]
  ; FOR Slot IN  ... LOOP
  ; -- storage for loop parameter Slot
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Slot.range.null = trunc i32 1 to i8
  %t17 = trunc i32 64 to i8
  %t18 = icmp sgt i32 1, 64
  br i1 %t18, label %L116, label %L113, !prof !5  ; -> loop.exit / loop.init
L113:
  store i8 %Slot.range.null, ptr %slot_s12675
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L114
L114:
  %t20 = load i8, ptr %slot_s12675
  ; [arena.adb:171:13]
  ; IF statement
  ; -- evaluate condition
  %t22 = load i8, ptr %slot_s12675, !range !9
  %t23 = sext i8 %t22 to i32
  %t24 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t28 = load i8, ptr %t27  ; .Active
  %t30 = icmp ne i8 %t28, 0
  %t31 = xor i1 %t30, 1
  %t29 = zext i1 %t31 to i8
  %t32 = icmp ne i8 %t29, 0
  br i1 %t32, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [arena.adb:172:16]
  ; ASSIGN .Active :=
  %t34 = load i8, ptr %slot_s12675, !range !9
  %t35 = sext i8 %t34 to i32
  %t36 = zext i32 %t35 to i64
  %elt.offset.37 = sub nsw i64 %t36, 1  ; index - A'FIRST
  %a.elt.addr.38 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.37  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr.38, i64 0  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t39  ; assignment
  ; [arena.adb:173:16]
  ; ASSIGN indexed/slice :=
  %t42 = load i8, ptr %slot_s12675, !range !9
  %t43 = sext i8 %t42 to i32
  %t44 = zext i32 %t43 to i64
  %elt.offset.45 = sub nsw i64 %t44, 1  ; index - A'FIRST
  %a.elt.addr.46 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.45  ; &A (I) (composite component)
  %t47 = getelementptr i8, ptr %a.elt.addr.46, i64 2  ; field
  %t48 = add i32 0, 1
  %t50 = load {ptr, ptr}, ptr %name_s12672
  %a.bounds = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t56 = sext i32 %a1.first to i64
  %t57 = sext i32 %a1.last to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = sext i32 %t48 to i64
  %t65 = icmp slt i64 %t62, 1
  %t66 = icmp sgt i64 %t62, 32
  %t67 = or i1 %t65, %t66
  %t68 = icmp slt i64 %t61, 1
  %t69 = or i1 %t67, %t68
  %t70 = icmp sgt i64 %t61, 32
  %t71 = or i1 %t69, %t70
  %t72 = icmp sle i64 %t62, %t61
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L120, label %L121, !prof !0
L120:
  br label %L122
L122:
  %t74 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t74)  ; slice bound outside array
  unreachable
L121:
  %t75 = sub i64 %t62, 1  ; slice start - array low
  %t76 = sext i64 %t62 to i128
  %t77 = sext i64 %t61 to i128
  %t78 = sub i128 %t77, %t76
  %t79 = add i128 %t78, 1
  %t80 = icmp sgt i128 %t76, %t77
  %t81 = select i1 %t80, i128 0, i128 %t79
  %t82 = trunc i128 %t81 to i64
  ; apply Str (type conversion)
  %t83 = load {ptr, ptr}, ptr %name_s12672
  %a.bounds.84 = extractvalue {ptr, ptr} %t83, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t91 = icmp sle i32 %a1.first.86, %a1.last.88
  %t92 = icmp slt i32 %a1.first.86, 1
  %t93 = icmp sgt i32 %a1.first.86, 2147483647
  %t94 = or i1 %t92, %t93  ; low bound outside index subtype
  %t95 = icmp slt i32 %a1.last.88, 1
  %t96 = icmp sgt i32 %a1.last.88, 2147483647
  %t97 = or i1 %t95, %t96  ; high bound outside index subtype
  %t98 = or i1 %t94, %t97
  %t99 = and i1 %t91, %t98  ; non-null dim bound outside index subtype
  br i1 %t99, label %L123, label %L124, !prof !0
L123:
  br label %L122  ; array bound outside target index subtype
L124:
  %a.data = extractvalue {ptr, ptr} %t83, 0
  %a.bounds.103 = extractvalue {ptr, ptr} %t83, 1
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.103, i32 0
  %a1.first.105 = load i32, ptr %a1.first.addr.104
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.103, i32 1
  %a1.last.107 = load i32, ptr %a1.last.addr.106
  %t108 = sext i32 %a1.first.105 to i64
  %t109 = sext i32 %a1.last.107 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %t114 = icmp ne i64 %t113, %t82
  br i1 %t114, label %L125, label %L126, !prof !0
L125:
  br label %L122  ; length check failed
L126:
  %a.elt.addr.115 = getelementptr inbounds [1 x i8], ptr %t47, i64 %t75  ; &A (component)
  %a.elt.addr.116 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.115, ptr %a.elt.addr.116, i64 %t82, i1 false)
  ; [arena.adb:174:16]
  ; ASSIGN .Name_Length :=
  %t118 = load i8, ptr %slot_s12675, !range !9
  %t119 = sext i8 %t118 to i32
  %t120 = zext i32 %t119 to i64
  %elt.offset.121 = sub nsw i64 %t120, 1  ; index - A'FIRST
  %a.elt.addr.122 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.121  ; &A (I) (composite component)
  %t123 = getelementptr i8, ptr %a.elt.addr.122, i64 34  ; field
  %t125 = load {ptr, ptr}, ptr %name_s12672
  %a.bounds.126 = extractvalue {ptr, ptr} %t125, 1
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
  %t139 = sext i32 0 to i64
  %t140 = sext i32 2147483647 to i64
  %t141 = icmp sge i64 %t136, %t139
  %t142 = icmp sle i64 %t136, %t140
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L128, label %L127, !prof !1
L127:
  br label %L122  ; bound check
L128:
  %t144 = trunc i64 %t136 to i32
  store i32 %t144, ptr %t123  ; assignment
  ; [arena.adb:175:16]
  ; ASSIGN .Hue :=
  %t146 = load i8, ptr %slot_s12675, !range !9
  %t147 = sext i8 %t146 to i32
  %t148 = zext i32 %t147 to i64
  %elt.offset.149 = sub nsw i64 %t148, 1  ; index - A'FIRST
  %a.elt.addr.150 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.149  ; &A (I) (composite component)
  %t151 = getelementptr i8, ptr %a.elt.addr.150, i64 38  ; field
  %t152 = call i32 @arena__random_hue_s2162345698()
  store i32 %t152, ptr %t151  ; assignment
  ; [arena.adb:176:16]
  ; ASSIGN .Socket :=
  %t154 = load i8, ptr %slot_s12675, !range !9
  %t155 = sext i8 %t154 to i32
  %t156 = zext i32 %t155 to i64
  %elt.offset.157 = sub nsw i64 %t156, 1  ; index - A'FIRST
  %a.elt.addr.158 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.157  ; &A (I) (composite component)
  %t159 = getelementptr i8, ptr %a.elt.addr.158, i64 82  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t159, ptr %socket_s12673, i64 16, i1 false)
  ; [arena.adb:177:16]
  ; CALL Spawn
  ; apply Spawn (procedure)
  %t162 = load i8, ptr %slot_s12675, !range !9
  call void @arena__world__spawn_s3635550644(ptr %__po, i8 %t162)
  ; [arena.adb:178:16]
  ; ASSIGN Added :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %added_s12674  ; assignment
  ; [arena.adb:179:16]
  ; RETURN from Add
  ret void
L119:
  br label %L117
  ; -- END IF
L117:
  br label %L115
L115:
  %Slot.at.last = icmp eq i8 %t20, %t17
  br i1 %Slot.at.last, label %L116, label %L129  ; -> loop.exit / loop.inc
L129:
  %t167 = add nsw i8 %t20, 1
  store i8 %t167, ptr %slot_s12675
  br label %L114
L116:
  ret void
}


; ============================================================
; FUNCTION Player_Of
  ; [arena.adb:185:7]
; ============================================================
define i32 @arena__world__player_of_s3523142677(ptr %__po, ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %id_s12678 = alloca i8  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L131, label %L130, !prof !1  ; stack extent probe
L130:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L131
L131:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %socket_s12677 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:186:10]
  ; FOR Id IN  ... LOOP
  ; -- storage for loop parameter Id
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Id.range.null = trunc i32 1 to i8
  %t9 = trunc i32 64 to i8
  %t10 = icmp sgt i32 1, 64
  br i1 %t10, label %L135, label %L132, !prof !5  ; -> loop.exit / loop.init
L132:
  store i8 %Id.range.null, ptr %id_s12678
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L133
L133:
  %t12 = load i8, ptr %id_s12678
  ; [arena.adb:187:13]
  ; IF statement
  ; -- evaluate condition
  %t14 = load i8, ptr %id_s12678, !range !9
  %t15 = sext i8 %t14 to i32
  %t16 = zext i32 %t15 to i64
  %elt.offset = sub nsw i64 %t16, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t19 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t20 = load i8, ptr %t19  ; .Active
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_check139
Landthen_check139:
  br i1 %t21, label %Landthen_right137, label %Landthen_done138
Landthen_right137:
  %t23 = load i8, ptr %id_s12678, !range !9
  %t24 = sext i8 %t23 to i32
  %t25 = zext i32 %t24 to i64
  %elt.offset.26 = sub nsw i64 %t25, 1  ; index - A'FIRST
  %a.elt.addr.27 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.26  ; &A (I) (composite component)
  %t28 = getelementptr i8, ptr %a.elt.addr.27, i64 82  ; field
  %t30 = call i1 @_ada_eq_Connection_Id_459(ptr %t28, ptr %socket_s12677)
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_merge140
Landthen_merge140:
  br label %Landthen_done138
Landthen_done138:
  %t33 = phi i1 [ false, %Landthen_check139 ], [ %t32, %Landthen_merge140 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L141, label %L142  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L141:
  ; [arena.adb:188:16]
  ; RETURN from Player_Of
  ; apply NATURAL (type conversion)
  %t36 = load i8, ptr %id_s12678, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  %t37 = sext i8 %t36 to i32
  ret i32 %t37
L142:
  br label %L136
  ; -- END IF
L136:
  br label %L134
L134:
  %Id.at.last = icmp eq i8 %t12, %t9
  br i1 %Id.at.last, label %L135, label %L143  ; -> loop.exit / loop.inc
L143:
  %t39 = add nsw i8 %t12, 1
  store i8 %t39, ptr %id_s12678
  br label %L133
L135:
  ; [arena.adb:191:10]
  ; RETURN from Player_Of
  %t40 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t40
}


; ============================================================
; PROCEDURE Steer
  ; [arena.adb:194:7]
; ============================================================
define void @arena__world__steer_s2377521312(ptr %__po, ptr nonnull readonly dereferenceable(16) %p0, double %p1, double %p2) {
entry:
  %x_s12680 = alloca double
  %y_s12681 = alloca double
  %id_s12682 = alloca i32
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
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %socket_s12679 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %x_s12680
  store double %p2, ptr %y_s12681
  ; [arena.adb:195:10]
  ; CONST Id : i32
  ; apply Player_Of (function)
  %t8 = call i32 @arena__world__player_of_s3523142677(ptr %__po, ptr %socket_s12679)
  store i32 %t8, ptr %id_s12682
  ; [arena.adb:197:10]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %id_s12682
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L147, label %L148  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L147:
  ; [arena.adb:198:13]
  ; ASSIGN .Aim_X :=
  ; apply Blob_Id (type conversion)
  %t15 = load i32, ptr %id_s12682
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 76
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L150, label %L149, !prof !1
L149:
  br label %L151
L151:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L150:
  %t22 = trunc i32 %t15 to i8
  %t23 = sext i8 %t22 to i32
  %t24 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr, i64 66  ; field
  ; apply Clamp (function)
  %t28 = load double, ptr %x_s12680
  %t29 = call double @arena__clamp_s2973613743(double %t28)
  store double %t29, ptr %t27  ; assignment
  ; [arena.adb:199:13]
  ; ASSIGN .Aim_Y :=
  ; apply Blob_Id (type conversion)
  %t31 = load i32, ptr %id_s12682
  %t34 = icmp sge i32 %t31, 1
  %t35 = icmp sle i32 %t31, 76
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L153, label %L152, !prof !1
L152:
  br label %L151  ; bound check
L153:
  %t37 = trunc i32 %t31 to i8
  %t38 = sext i8 %t37 to i32
  %t39 = zext i32 %t38 to i64
  %elt.offset.40 = sub nsw i64 %t39, 1  ; index - A'FIRST
  %a.elt.addr.41 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.40  ; &A (I) (composite component)
  %t42 = getelementptr i8, ptr %a.elt.addr.41, i64 74  ; field
  ; apply Clamp (function)
  %t43 = load double, ptr %y_s12681
  %t44 = call double @arena__clamp_s2973613743(double %t43)
  store double %t44, ptr %t42  ; assignment
  br label %L146
L148:
  br label %L146
  ; -- END IF
L146:
  ret void
}


; ============================================================
; PROCEDURE Respawn
  ; [arena.adb:203:7]
; ============================================================
define void @arena__world__respawn_s3100738348(ptr %__po, ptr nonnull readonly dereferenceable(16) %p0) {
entry:
  %id_s12684 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L155, label %L154, !prof !1  ; stack extent probe
L154:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L155
L155:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %socket_s12683 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:204:10]
  ; CONST Id : i32
  ; apply Player_Of (function)
  %t8 = call i32 @arena__world__player_of_s3523142677(ptr %__po, ptr %socket_s12683)
  store i32 %t8, ptr %id_s12684
  ; [arena.adb:206:10]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %id_s12684
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br label %Landthen_check159
Landthen_check159:
  br i1 %t13, label %Landthen_right157, label %Landthen_done158
Landthen_right157:
  ; apply Blob_Id (type conversion)
  %t15 = load i32, ptr %id_s12684
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 76
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L161, label %L160, !prof !1
L160:
  br label %L162
L162:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L161:
  %t22 = trunc i32 %t15 to i8
  %t23 = sext i8 %t22 to i32
  %t24 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr, i64 1  ; field
  %t28 = load i8, ptr %t27  ; .Alive
  %t30 = icmp ne i8 %t28, 0
  %t31 = xor i1 %t30, 1
  %t29 = zext i1 %t31 to i8
  %t32 = icmp ne i8 %t29, 0
  br label %Landthen_merge163
Landthen_merge163:
  br label %Landthen_done158
Landthen_done158:
  %t33 = phi i1 [ false, %Landthen_check159 ], [ %t32, %Landthen_merge163 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L164, label %L165  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L164:
  ; [arena.adb:207:13]
  ; CALL Spawn
  ; apply Spawn (procedure)
  ; apply Blob_Id (type conversion)
  %t36 = load i32, ptr %id_s12684
  %t39 = icmp sge i32 %t36, 1
  %t40 = icmp sle i32 %t36, 76
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L167, label %L166, !prof !1
L166:
  br label %L162  ; bound check
L167:
  %t42 = trunc i32 %t36 to i8
  call void @arena__world__spawn_s3635550644(ptr %__po, i8 %t42)
  br label %L156
L165:
  br label %L156
  ; -- END IF
L156:
  ret void
}


; ============================================================
; PROCEDURE Remove
  ; [arena.adb:211:7]
; ============================================================
define void @arena__world__remove_s3100738348(ptr %__po, ptr nonnull readonly dereferenceable(16) %p0) {
entry:
  %id_s12686 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L169, label %L168, !prof !1  ; stack extent probe
L168:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L169
L169:
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %socket_s12685 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:212:10]
  ; CONST Id : i32
  ; apply Player_Of (function)
  %t8 = call i32 @arena__world__player_of_s3523142677(ptr %__po, ptr %socket_s12685)
  store i32 %t8, ptr %id_s12686
  ; [arena.adb:214:10]
  ; IF statement
  ; -- evaluate condition
  %t9 = load i32, ptr %id_s12686
  %t10 = add i32 0, 0
  %t11 = icmp ne i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [arena.adb:215:13]
  ; ASSIGN .Active :=
  ; apply Blob_Id (type conversion)
  %t15 = load i32, ptr %id_s12686
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 76
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L174:
  %t22 = trunc i32 %t15 to i8
  %t23 = sext i8 %t22 to i32
  %t24 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  %t27 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t27  ; assignment
  ; [arena.adb:216:13]
  ; ASSIGN .Alive :=
  ; apply Blob_Id (type conversion)
  %t30 = load i32, ptr %id_s12686
  %t33 = icmp sge i32 %t30, 1
  %t34 = icmp sle i32 %t30, 76
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L177, label %L176, !prof !1
L176:
  br label %L175  ; bound check
L177:
  %t36 = trunc i32 %t30 to i8
  %t37 = sext i8 %t36 to i32
  %t38 = zext i32 %t37 to i64
  %elt.offset.39 = sub nsw i64 %t38, 1  ; index - A'FIRST
  %a.elt.addr.40 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.39  ; &A (I) (composite component)
  %t41 = getelementptr i8, ptr %a.elt.addr.40, i64 1  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t41  ; assignment
  ; [arena.adb:217:13]
  ; ASSIGN .Socket :=
  ; apply Blob_Id (type conversion)
  %t44 = load i32, ptr %id_s12686
  %t47 = icmp sge i32 %t44, 1
  %t48 = icmp sle i32 %t44, 76
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L179, label %L178, !prof !1
L178:
  br label %L175  ; bound check
L179:
  %t50 = trunc i32 %t44 to i8
  %t51 = sext i8 %t50 to i32
  %t52 = zext i32 %t51 to i64
  %elt.offset.53 = sub nsw i64 %t52, 1  ; index - A'FIRST
  %a.elt.addr.54 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.53  ; &A (I) (composite component)
  %t55 = getelementptr i8, ptr %a.elt.addr.54, i64 82  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %t55, ptr @sparrow__http__no_connection, i64 16, i1 false)
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ret void
}


; ============================================================
; PROCEDURE Think
  ; [arena.adb:222:7]
; ============================================================
define void @arena__world__think_s3635550644(ptr %__po, i8 %p0) {
entry:
  %id_s12688 = alloca i8
  %self__renamed_addr_s12689 = alloca ptr  ; renamed address slot
  %threat_s12691 = alloca i32
  %prey_s12692 = alloca i32
  %threat_near_s12693 = alloca double
  %prey_near_s12694 = alloca double
  %pellet_near_s12695 = alloca double
  %other_s12696 = alloca i8  ; loop parameter
  %apart_s12697 = alloca double
  %away_x_s12698 = alloca double
  %away_y_s12699 = alloca double
  %length_s12700 = alloca double
  %item__component_s12701 = alloca ptr  ; the component this iteration names
  %t277 = alloca i64  ; which component the iteration is at
  %apart_s12703 = alloca double
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  store i8 %p0, ptr %id_s12688
  %t7 = load i8, ptr %id_s12688, !range !8
  %t8 = sext i8 %t7 to i32
  %t9 = zext i32 %t8 to i64
  %elt.offset = sub nsw i64 %t9, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %self__renamed_addr_s12689
  ; [arena.adb:224:10]
  ; VAR Threat : i32
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t12, ptr %threat_s12691
  ; [arena.adb:225:10]
  ; VAR Prey : i32
  %t13 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t13, ptr %prey_s12692
  ; [arena.adb:226:10]
  ; VAR Threat_Near : double
  ; apply Radius (function)
  %t15 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t16 = getelementptr i8, ptr %t15, i64 58  ; field
  %t17 = load double, ptr %t16  ; .Mass
  %t18 = call double @arena__radius_s2973613743(double %t17)
  %t19 = fadd double 0x4072C00000000000, %t18
  store double %t19, ptr %threat_near_s12693
  ; [arena.adb:227:10]
  ; VAR Prey_Near : double
  store double 0x407C200000000000, ptr %prey_near_s12694
  ; [arena.adb:228:10]
  ; VAR Pellet_Near : double
  %t21 = fadd double 0.0, 0x7FEFFFFFFFFFFFFF  ; Last'LAST (unconstrained)
  store double %t21, ptr %pellet_near_s12695
  ; [arena.adb:230:10]
  ; FOR Other IN  ... LOOP
  ; -- storage for loop parameter Other
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Other.range.null = trunc i32 1 to i8
  %t25 = trunc i32 76 to i8
  %t26 = icmp sgt i32 1, 76
  br i1 %t26, label %L185, label %L182, !prof !5  ; -> loop.exit / loop.init
L182:
  store i8 %Other.range.null, ptr %other_s12696
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L183
L183:
  %t28 = load i8, ptr %other_s12696
  ; [arena.adb:231:13]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i8, ptr %other_s12696, !range !7
  %t30 = load i8, ptr %id_s12688, !range !8
  %t31 = icmp ne i8 %t29, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check189
Landthen_check189:
  br i1 %t33, label %Landthen_right187, label %Landthen_done188
Landthen_right187:
  %t35 = load i8, ptr %other_s12696, !range !7
  %t36 = sext i8 %t35 to i32
  %t37 = zext i32 %t36 to i64
  %elt.offset.38 = sub nsw i64 %t37, 1  ; index - A'FIRST
  %a.elt.addr.39 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.38  ; &A (I) (composite component)
  %t40 = getelementptr i8, ptr %a.elt.addr.39, i64 0  ; field
  %t41 = load i8, ptr %t40  ; .Active
  %t42 = icmp ne i8 %t41, 0
  br label %Landthen_merge190
Landthen_merge190:
  br label %Landthen_done188
Landthen_done188:
  %t43 = phi i1 [ false, %Landthen_check189 ], [ %t42, %Landthen_merge190 ]
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_check193
Landthen_check193:
  br i1 %t45, label %Landthen_right191, label %Landthen_done192
Landthen_right191:
  %t47 = load i8, ptr %other_s12696, !range !7
  %t48 = sext i8 %t47 to i32
  %t49 = zext i32 %t48 to i64
  %elt.offset.50 = sub nsw i64 %t49, 1  ; index - A'FIRST
  %a.elt.addr.51 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.50  ; &A (I) (composite component)
  %t52 = getelementptr i8, ptr %a.elt.addr.51, i64 1  ; field
  %t53 = load i8, ptr %t52  ; .Alive
  %t54 = icmp ne i8 %t53, 0
  br label %Landthen_merge194
Landthen_merge194:
  br label %Landthen_done192
Landthen_done192:
  %t55 = phi i1 [ false, %Landthen_check193 ], [ %t54, %Landthen_merge194 ]
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L195, label %L196  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L195:
  ; [arena.adb:232:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [arena.adb:233:19]
  ; CONST Apart : double
  ; apply Distance (function)
  %t58 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t59 = getelementptr i8, ptr %t58, i64 42  ; field
  %t60 = load double, ptr %t59  ; .X
  %t61 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t62 = getelementptr i8, ptr %t61, i64 50  ; field
  %t63 = load double, ptr %t62  ; .Y
  %t65 = load i8, ptr %other_s12696, !range !7
  %t66 = sext i8 %t65 to i32
  %t67 = zext i32 %t66 to i64
  %elt.offset.68 = sub nsw i64 %t67, 1  ; index - A'FIRST
  %a.elt.addr.69 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.68  ; &A (I) (composite component)
  %t70 = getelementptr i8, ptr %a.elt.addr.69, i64 42  ; field
  %t71 = load double, ptr %t70  ; .X
  %t73 = load i8, ptr %other_s12696, !range !7
  %t74 = sext i8 %t73 to i32
  %t75 = zext i32 %t74 to i64
  %elt.offset.76 = sub nsw i64 %t75, 1  ; index - A'FIRST
  %a.elt.addr.77 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.76  ; &A (I) (composite component)
  %t78 = getelementptr i8, ptr %a.elt.addr.77, i64 50  ; field
  %t79 = load double, ptr %t78  ; .Y
  %t80 = call double @arena__distance_s2202744007(double %t60, double %t63, double %t71, double %t79)
  store double %t80, ptr %apart_s12697
  ; [arena.adb:235:19]
  ; IF statement
  ; -- evaluate condition
  %t82 = load i8, ptr %other_s12696, !range !7
  %t83 = sext i8 %t82 to i32
  %t84 = zext i32 %t83 to i64
  %elt.offset.85 = sub nsw i64 %t84, 1  ; index - A'FIRST
  %a.elt.addr.86 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.85  ; &A (I) (composite component)
  %t87 = getelementptr i8, ptr %a.elt.addr.86, i64 58  ; field
  %t88 = load double, ptr %t87  ; .Mass
  %t90 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t91 = getelementptr i8, ptr %t90, i64 58  ; field
  %t92 = load double, ptr %t91  ; .Mass
  %t93 = fmul double 0x3FF4000000000000, %t92
  %t94 = fcmp ogt double %t88, %t93
  %t95 = zext i1 %t94 to i8
  %t96 = icmp ne i8 %t95, 0
  br label %Landthen_check200
Landthen_check200:
  br i1 %t96, label %Landthen_right198, label %Landthen_done199
Landthen_right198:
  %t97 = load double, ptr %apart_s12697
  %t98 = load double, ptr %threat_near_s12693
  %t99 = fcmp olt double %t97, %t98
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_merge201
Landthen_merge201:
  br label %Landthen_done199
Landthen_done199:
  %t102 = phi i1 [ false, %Landthen_check200 ], [ %t101, %Landthen_merge201 ]
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L202, label %L203  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L202:
  ; [arena.adb:236:22]
  ; ASSIGN Threat :=
  ; apply NATURAL (type conversion)
  %t105 = load i8, ptr %other_s12696, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %t106 = sext i8 %t105 to i32
  store i32 %t106, ptr %threat_s12691  ; assignment
  ; [arena.adb:237:22]
  ; ASSIGN Threat_Near :=
  %t108 = load double, ptr %apart_s12697
  store double %t108, ptr %threat_near_s12693  ; assignment
  br label %L197

  ; -- ELSIF #1
  ; [arena.adb:238:19]
L203:
  %t110 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t111 = getelementptr i8, ptr %t110, i64 58  ; field
  %t112 = load double, ptr %t111  ; .Mass
  %t115 = load i8, ptr %other_s12696, !range !7
  %t116 = sext i8 %t115 to i32
  %t117 = zext i32 %t116 to i64
  %elt.offset.118 = sub nsw i64 %t117, 1  ; index - A'FIRST
  %a.elt.addr.119 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.118  ; &A (I) (composite component)
  %t120 = getelementptr i8, ptr %a.elt.addr.119, i64 58  ; field
  %t121 = load double, ptr %t120  ; .Mass
  %t122 = fmul double 0x3FF4000000000000, %t121
  %t123 = fcmp ogt double %t112, %t122
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br label %Landthen_check206
Landthen_check206:
  br i1 %t125, label %Landthen_right204, label %Landthen_done205
Landthen_right204:
  %t126 = load double, ptr %apart_s12697
  %t127 = load double, ptr %prey_near_s12694
  %t128 = fcmp olt double %t126, %t127
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br label %Landthen_merge207
Landthen_merge207:
  br label %Landthen_done205
Landthen_done205:
  %t131 = phi i1 [ false, %Landthen_check206 ], [ %t130, %Landthen_merge207 ]
  %t132 = zext i1 %t131 to i8
  %t133 = icmp ne i8 %t132, 0
  br i1 %t133, label %L208, label %L209  ; ELSIF cond
L208:
  ; [arena.adb:239:22]
  ; ASSIGN Prey :=
  ; apply NATURAL (type conversion)
  %t134 = load i8, ptr %other_s12696, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %t135 = sext i8 %t134 to i32
  store i32 %t135, ptr %prey_s12692  ; assignment
  ; [arena.adb:240:22]
  ; ASSIGN Prey_Near :=
  %t137 = load double, ptr %apart_s12697
  store double %t137, ptr %prey_near_s12694  ; assignment
  br label %L197
L209:
  br label %L197
  ; -- END IF
L197:
  br label %L186
L196:
  br label %L186
  ; -- END IF
L186:
  br label %L184
L184:
  %Other.at.last = icmp eq i8 %t28, %t25
  br i1 %Other.at.last, label %L185, label %L210  ; -> loop.exit / loop.inc
L210:
  %t140 = add nsw i8 %t28, 1
  store i8 %t140, ptr %other_s12696
  br label %L183
L185:
  ; [arena.adb:246:10]
  ; IF statement
  ; -- evaluate condition
  %t141 = load i32, ptr %threat_s12691
  %t142 = add i32 0, 0
  %t143 = icmp ne i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L212, label %L213  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L212:
  ; [arena.adb:247:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [arena.adb:248:16]
  ; CONST Away_X : double
  %t146 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t147 = getelementptr i8, ptr %t146, i64 42  ; field
  %t148 = load double, ptr %t147  ; .X
  ; apply Blob_Id (type conversion)
  %t150 = load i32, ptr %threat_s12691
  %t153 = icmp sge i32 %t150, 1
  %t154 = icmp sle i32 %t150, 76
  %t155 = and i1 %t153, %t154
  br i1 %t155, label %L215, label %L214, !prof !1
L214:
  br label %L216
L216:
  %t156 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t156)  ; bound check
  unreachable
L215:
  %t157 = trunc i32 %t150 to i8
  %t158 = sext i8 %t157 to i32
  %t159 = zext i32 %t158 to i64
  %elt.offset.160 = sub nsw i64 %t159, 1  ; index - A'FIRST
  %a.elt.addr.161 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.160  ; &A (I) (composite component)
  %t162 = getelementptr i8, ptr %a.elt.addr.161, i64 42  ; field
  %t163 = load double, ptr %t162  ; .X
  %t164 = fsub double %t148, %t163
  store double %t164, ptr %away_x_s12698
  ; [arena.adb:249:16]
  ; CONST Away_Y : double
  %t165 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t166 = getelementptr i8, ptr %t165, i64 50  ; field
  %t167 = load double, ptr %t166  ; .Y
  ; apply Blob_Id (type conversion)
  %t169 = load i32, ptr %threat_s12691
  %t172 = icmp sge i32 %t169, 1
  %t173 = icmp sle i32 %t169, 76
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L218, label %L217, !prof !1
L217:
  br label %L216  ; bound check
L218:
  %t175 = trunc i32 %t169 to i8
  %t176 = sext i8 %t175 to i32
  %t177 = zext i32 %t176 to i64
  %elt.offset.178 = sub nsw i64 %t177, 1  ; index - A'FIRST
  %a.elt.addr.179 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.178  ; &A (I) (composite component)
  %t180 = getelementptr i8, ptr %a.elt.addr.179, i64 50  ; field
  %t181 = load double, ptr %t180  ; .Y
  %t182 = fsub double %t167, %t181
  store double %t182, ptr %away_y_s12699
  ; [arena.adb:250:16]
  ; CONST Length : double
  ; apply Sqrt (function)
  %t185 = load double, ptr %away_x_s12698
  %t186 = add i32 0, 2
  %t188 = fcmp oeq double %t185, 0.0
  %t189 = icmp slt i32 %t186, 0
  %t190 = and i1 %t188, %t189
  br i1 %t190, label %L220, label %L219, !prof !0
L220:
  br label %L216  ; 0.0 ** negative
L219:
  %t191 = sitofp i32 %t186 to double
  %t192 = call double @llvm.pow.f64(double %t185, double %t191)
  %t193 = load double, ptr %away_y_s12699
  %t194 = add i32 0, 2
  %t196 = fcmp oeq double %t193, 0.0
  %t197 = icmp slt i32 %t194, 0
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L222, label %L221, !prof !0
L222:
  br label %L216  ; 0.0 ** negative
L221:
  %t199 = sitofp i32 %t194 to double
  %t200 = call double @llvm.pow.f64(double %t193, double %t199)
  %t201 = fadd double %t192, %t200
  %t202 = call double @sqrt(double %t201)
  %t203 = fcmp ogt double 0x3FF0000000000000, %t202
  %t183 = select i1 %t203, double 0x3FF0000000000000, double %t202  ; 'MAX
  store double %t183, ptr %length_s12700
  ; [arena.adb:252:16]
  ; ASSIGN .Aim_X :=
  %t204 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t205 = getelementptr i8, ptr %t204, i64 66  ; field
  ; apply Clamp (function)
  %t206 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t207 = getelementptr i8, ptr %t206, i64 42  ; field
  %t208 = load double, ptr %t207  ; .X
  %t210 = load double, ptr %away_x_s12698
  %t211 = fmul double 0x4079000000000000, %t210
  %t212 = load double, ptr %length_s12700
  %t214 = fcmp oeq double %t212, 0.0
  br i1 %t214, label %L223, label %L224, !prof !0
L223:
  br label %L216  ; float division by zero
L224:
  %t213 = fdiv double %t211, %t212
  %t215 = fadd double %t208, %t213
  ; apply Random (function)
  %t217 = fsub double 0.0, 0x4054000000000000
  %t219 = call double @arena__random_s2393640751(double %t217, double 0x4054000000000000)
  %t220 = fadd double %t215, %t219
  %t221 = call double @arena__clamp_s2973613743(double %t220)
  store double %t221, ptr %t205  ; assignment
  ; [arena.adb:253:16]
  ; ASSIGN .Aim_Y :=
  %t222 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t223 = getelementptr i8, ptr %t222, i64 74  ; field
  ; apply Clamp (function)
  %t224 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t225 = getelementptr i8, ptr %t224, i64 50  ; field
  %t226 = load double, ptr %t225  ; .Y
  %t228 = load double, ptr %away_y_s12699
  %t229 = fmul double 0x4079000000000000, %t228
  %t230 = load double, ptr %length_s12700
  %t232 = fcmp oeq double %t230, 0.0
  br i1 %t232, label %L225, label %L226, !prof !0
L225:
  br label %L216  ; float division by zero
L226:
  %t231 = fdiv double %t229, %t230
  %t233 = fadd double %t226, %t231
  ; apply Random (function)
  %t235 = fsub double 0.0, 0x4054000000000000
  %t237 = call double @arena__random_s2393640751(double %t235, double 0x4054000000000000)
  %t238 = fadd double %t233, %t237
  %t239 = call double @arena__clamp_s2973613743(double %t238)
  store double %t239, ptr %t223  ; assignment
  br label %L211

  ; -- ELSIF #1
  ; [arena.adb:255:10]
L213:
  %t240 = load i32, ptr %prey_s12692
  %t241 = add i32 0, 0
  %t242 = icmp ne i32 %t240, %t241
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L227, label %L228  ; ELSIF cond
L227:
  ; [arena.adb:256:13]
  ; ASSIGN .Aim_X :=
  %t245 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t246 = getelementptr i8, ptr %t245, i64 66  ; field
  ; apply Blob_Id (type conversion)
  %t248 = load i32, ptr %prey_s12692
  %t251 = icmp sge i32 %t248, 1
  %t252 = icmp sle i32 %t248, 76
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L230, label %L229, !prof !1
L229:
  br label %L216  ; bound check
L230:
  %t254 = trunc i32 %t248 to i8
  %t255 = sext i8 %t254 to i32
  %t256 = zext i32 %t255 to i64
  %elt.offset.257 = sub nsw i64 %t256, 1  ; index - A'FIRST
  %a.elt.addr.258 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.257  ; &A (I) (composite component)
  %t259 = getelementptr i8, ptr %a.elt.addr.258, i64 42  ; field
  %t260 = load double, ptr %t259  ; .X
  store double %t260, ptr %t246  ; assignment
  ; [arena.adb:257:13]
  ; ASSIGN .Aim_Y :=
  %t261 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t262 = getelementptr i8, ptr %t261, i64 74  ; field
  ; apply Blob_Id (type conversion)
  %t264 = load i32, ptr %prey_s12692
  %t267 = icmp sge i32 %t264, 1
  %t268 = icmp sle i32 %t264, 76
  %t269 = and i1 %t267, %t268
  br i1 %t269, label %L232, label %L231, !prof !1
L231:
  br label %L216  ; bound check
L232:
  %t270 = trunc i32 %t264 to i8
  %t271 = sext i8 %t270 to i32
  %t272 = zext i32 %t271 to i64
  %elt.offset.273 = sub nsw i64 %t272, 1  ; index - A'FIRST
  %a.elt.addr.274 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.273  ; &A (I) (composite component)
  %t275 = getelementptr i8, ptr %a.elt.addr.274, i64 50  ; field
  %t276 = load double, ptr %t275  ; .Y
  store double %t276, ptr %t262  ; assignment
  br label %L211
L228:
  ; -- ELSE branch
  ; [arena.adb:259:13]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %Item.last = sub i64 600, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 600, 0
  br i1 %Item.none, label %L236, label %L233, !prof !5  ; -> loop.exit / loop.init
L233:
  store i64 0, ptr %t277
  %iteration.mark.283 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L234
L234:
  %t284 = load i64, ptr %t277
  %a.elt.addr.285 = getelementptr inbounds [20 x i8], ptr %arena__world__pellets_s0, i64 %t284  ; &A (I) (composite component)
  store ptr %a.elt.addr.285, ptr %item__component_s12701  ; the component this iteration names
  ; [arena.adb:260:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [arena.adb:261:19]
  ; CONST Apart : double
  ; apply Distance (function)
  %t286 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t287 = getelementptr i8, ptr %t286, i64 42  ; field
  %t288 = load double, ptr %t287  ; .X
  %t289 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t290 = getelementptr i8, ptr %t289, i64 50  ; field
  %t291 = load double, ptr %t290  ; .Y
  %t292 = load ptr, ptr %item__component_s12701  ; renamed address
  %t293 = getelementptr i8, ptr %t292, i64 0  ; field
  %t294 = load double, ptr %t293  ; .X
  %t295 = load ptr, ptr %item__component_s12701  ; renamed address
  %t296 = getelementptr i8, ptr %t295, i64 8  ; field
  %t297 = load double, ptr %t296  ; .Y
  %t298 = call double @arena__distance_s2202744007(double %t288, double %t291, double %t294, double %t297)
  store double %t298, ptr %apart_s12703
  ; [arena.adb:263:19]
  ; IF statement
  ; -- evaluate condition
  %t299 = load double, ptr %apart_s12703
  %t300 = load double, ptr %pellet_near_s12695
  %t301 = fcmp olt double %t299, %t300
  %t302 = zext i1 %t301 to i8
  %t303 = icmp ne i8 %t302, 0
  br i1 %t303, label %L238, label %L239  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L238:
  ; [arena.adb:264:22]
  ; ASSIGN Pellet_Near :=
  %t304 = load double, ptr %apart_s12703
  store double %t304, ptr %pellet_near_s12695  ; assignment
  ; [arena.adb:265:22]
  ; ASSIGN .Aim_X :=
  %t306 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t307 = getelementptr i8, ptr %t306, i64 66  ; field
  %t308 = load ptr, ptr %item__component_s12701  ; renamed address
  %t309 = getelementptr i8, ptr %t308, i64 0  ; field
  %t310 = load double, ptr %t309  ; .X
  store double %t310, ptr %t307  ; assignment
  ; [arena.adb:266:22]
  ; ASSIGN .Aim_Y :=
  %t311 = load ptr, ptr %self__renamed_addr_s12689  ; renamed address
  %t312 = getelementptr i8, ptr %t311, i64 74  ; field
  %t313 = load ptr, ptr %item__component_s12701  ; renamed address
  %t314 = getelementptr i8, ptr %t313, i64 8  ; field
  %t315 = load double, ptr %t314  ; .Y
  store double %t315, ptr %t312  ; assignment
  br label %L237
L239:
  br label %L237
  ; -- END IF
L237:
  br label %L235
L235:
  %t316 = icmp eq i64 %t284, %Item.last
  br i1 %t316, label %L236, label %L240  ; -> loop.exit / loop.inc
L240:
  %t317 = add nsw i64 %t284, 1
  store i64 %t317, ptr %t277
  br label %L234
L236:
  br label %L211
  ; -- END IF
L211:
  ret void
}


; ============================================================
; PROCEDURE Move
  ; [arena.adb:273:7]
; ============================================================
define void @arena__world__move_s3833774144(ptr %__po, ptr nonnull noalias nocapture dereferenceable(110) %p0, double %p1) {
entry:
  %seconds_s12706 = alloca double
  %to_x_s12707 = alloca double
  %to_y_s12708 = alloca double
  %apart_s12709 = alloca double
  %step_s12710 = alloca double
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %self_s12705 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %seconds_s12706
  ; [arena.adb:274:10]
  ; CONST To_X : double
  %t7 = getelementptr i8, ptr %self_s12705, i64 66  ; field
  %t8 = load double, ptr %t7  ; .Aim_X
  %t10 = getelementptr i8, ptr %self_s12705, i64 42  ; field
  %t11 = load double, ptr %t10  ; .X
  %t12 = fsub double %t8, %t11
  store double %t12, ptr %to_x_s12707
  ; [arena.adb:275:10]
  ; CONST To_Y : double
  %t14 = getelementptr i8, ptr %self_s12705, i64 74  ; field
  %t15 = load double, ptr %t14  ; .Aim_Y
  %t17 = getelementptr i8, ptr %self_s12705, i64 50  ; field
  %t18 = load double, ptr %t17  ; .Y
  %t19 = fsub double %t15, %t18
  store double %t19, ptr %to_y_s12708
  ; [arena.adb:276:10]
  ; CONST Apart : double
  ; apply Sqrt (function)
  %t20 = load double, ptr %to_x_s12707
  %t21 = add i32 0, 2
  %t23 = fcmp oeq double %t20, 0.0
  %t24 = icmp slt i32 %t21, 0
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L244, label %L243, !prof !0
L244:
  br label %L245
L245:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; 0.0 ** negative
  unreachable
L243:
  %t27 = sitofp i32 %t21 to double
  %t28 = call double @llvm.pow.f64(double %t20, double %t27)
  %t29 = load double, ptr %to_y_s12708
  %t30 = add i32 0, 2
  %t32 = fcmp oeq double %t29, 0.0
  %t33 = icmp slt i32 %t30, 0
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L247, label %L246, !prof !0
L247:
  br label %L245  ; 0.0 ** negative
L246:
  %t35 = sitofp i32 %t30 to double
  %t36 = call double @llvm.pow.f64(double %t29, double %t35)
  %t37 = fadd double %t28, %t36
  %t38 = call double @sqrt(double %t37)
  store double %t38, ptr %apart_s12709
  ; [arena.adb:277:10]
  ; VAR Step : double
  ; [arena.adb:279:10]
  ; IF statement
  ; -- evaluate condition
  %t39 = load double, ptr %apart_s12709
  %t41 = fcmp ogt double %t39, 0x3FE0000000000000
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L249, label %L250  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L249:
  ; [arena.adb:281:13]
  ; ASSIGN Step :=
  %t45 = load double, ptr %apart_s12709
  ; apply Speed (function)
  %t47 = getelementptr i8, ptr %self_s12705, i64 58  ; field
  %t48 = load double, ptr %t47  ; .Mass
  %t49 = call double @arena__speed_s2973613743(double %t48)
  %t50 = load double, ptr %seconds_s12706
  %t51 = fmul double %t49, %t50
  %t54 = load double, ptr %apart_s12709
  %t57 = fcmp oeq double 0x4054000000000000, 0.0
  br i1 %t57, label %L251, label %L252, !prof !0
L251:
  br label %L245  ; float division by zero
L252:
  %t56 = fdiv double %t54, 0x4054000000000000
  %t58 = fcmp olt double 0x3FF0000000000000, %t56
  %t52 = select i1 %t58, double 0x3FF0000000000000, double %t56  ; 'MIN
  %t59 = fmul double %t51, %t52
  %t60 = fcmp olt double %t45, %t59
  %t44 = select i1 %t60, double %t45, double %t59  ; 'MIN
  store double %t44, ptr %step_s12710  ; assignment
  ; [arena.adb:282:13]
  ; ASSIGN .X :=
  %t63 = getelementptr i8, ptr %self_s12705, i64 42  ; field
  ; apply Clamp (function)
  %t65 = getelementptr i8, ptr %self_s12705, i64 42  ; field
  %t66 = load double, ptr %t65  ; .X
  %t67 = load double, ptr %step_s12710
  %t68 = load double, ptr %to_x_s12707
  %t69 = fmul double %t67, %t68
  %t70 = load double, ptr %apart_s12709
  %t72 = fcmp oeq double %t70, 0.0
  br i1 %t72, label %L253, label %L254, !prof !0
L253:
  br label %L245  ; float division by zero
L254:
  %t71 = fdiv double %t69, %t70
  %t73 = fadd double %t66, %t71
  %t74 = call double @arena__clamp_s2973613743(double %t73)
  store double %t74, ptr %t63  ; assignment
  ; [arena.adb:283:13]
  ; ASSIGN .Y :=
  %t76 = getelementptr i8, ptr %self_s12705, i64 50  ; field
  ; apply Clamp (function)
  %t78 = getelementptr i8, ptr %self_s12705, i64 50  ; field
  %t79 = load double, ptr %t78  ; .Y
  %t80 = load double, ptr %step_s12710
  %t81 = load double, ptr %to_y_s12708
  %t82 = fmul double %t80, %t81
  %t83 = load double, ptr %apart_s12709
  %t85 = fcmp oeq double %t83, 0.0
  br i1 %t85, label %L255, label %L256, !prof !0
L255:
  br label %L245  ; float division by zero
L256:
  %t84 = fdiv double %t82, %t83
  %t86 = fadd double %t79, %t84
  %t87 = call double @arena__clamp_s2973613743(double %t86)
  store double %t87, ptr %t76  ; assignment
  br label %L248
L250:
  br label %L248
  ; -- END IF
L248:
  ret void
}


; ============================================================
; PROCEDURE Step
  ; [arena.adb:287:7]
; ============================================================
define void @arena__world__step_s2582602191(ptr %__po, double %p0) {
entry:
  %seconds_s12711 = alloca double
  %now_s12712 = alloca i64
  %id_s12713 = alloca i8  ; loop parameter
  %self__renamed_addr_s12714 = alloca ptr  ; renamed address slot
  %reach_s12716 = alloca double
  %item__component_s12717 = alloca ptr  ; the component this iteration names
  %t146 = alloca i64  ; which component the iteration is at
  %eater_s12719 = alloca i8  ; loop parameter
  %eaten_s12720 = alloca i8  ; loop parameter
  %a__renamed_addr_s12721 = alloca ptr  ; renamed address slot
  %b__renamed_addr_s12723 = alloca ptr  ; renamed address slot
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
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  store double %p0, ptr %seconds_s12711
  ; [arena.adb:288:10]
  ; CONST Now : i64
  %t6 = call i64 @sparrow__os__monotonic_s2385909576()
  %t7 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t8 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t9 = icmp sge i64 %t6, %t7
  %t10 = icmp sle i64 %t6, %t8
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L260, label %L259, !prof !1
L259:
  br label %L261
L261:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L260:
  store i64 %t6, ptr %now_s12712
  ; [arena.adb:290:10]
  ; IF statement
  ; -- evaluate condition
  %t13 = load i8, ptr %arena__world__ready_s0
  %t15 = icmp ne i8 %t13, 0
  %t16 = xor i1 %t15, 1
  %t14 = zext i1 %t16 to i8
  %t17 = icmp ne i8 %t14, 0
  br i1 %t17, label %L263, label %L264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L263:
  ; [arena.adb:291:13]
  ; CALL Prepare
  ; apply Prepare (procedure)
  call void @arena__world__prepare_s3825267641(ptr %__po)
  br label %L262
L264:
  br label %L262
  ; -- END IF
L262:
  ; [arena.adb:294:10]
  ; FOR Id IN  ... LOOP
  ; -- storage for loop parameter Id
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Id.range.null = trunc i32 1 to i8
  %t22 = trunc i32 76 to i8
  %t23 = icmp sgt i32 1, 76
  br i1 %t23, label %L268, label %L265, !prof !5  ; -> loop.exit / loop.init
L265:
  store i8 %Id.range.null, ptr %id_s12713
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L266
L266:
  %t25 = load i8, ptr %id_s12713
  ; [arena.adb:295:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t27 = load i8, ptr %id_s12713, !range !7
  %t28 = sext i8 %t27 to i32
  %t29 = zext i32 %t28 to i64
  %elt.offset = sub nsw i64 %t29, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %self__renamed_addr_s12714
  ; [arena.adb:298:16]
  ; IF statement
  ; -- evaluate condition
  %t32 = load i8, ptr %id_s12713, !range !7
  %t35 = sext i8 %t32 to i32
  %t36 = icmp sge i32 %t35, 65
  %t37 = icmp sle i32 %t35, 76
  %t38 = and i1 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Landthen_check272
Landthen_check272:
  br i1 %t40, label %Landthen_right270, label %Landthen_done271
Landthen_right270:
  %t41 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t42 = getelementptr i8, ptr %t41, i64 1  ; field
  %t43 = load i8, ptr %t42  ; .Alive
  %t45 = icmp ne i8 %t43, 0
  %t46 = xor i1 %t45, 1
  %t44 = zext i1 %t46 to i8
  %t47 = icmp ne i8 %t44, 0
  br label %Landthen_merge273
Landthen_merge273:
  br label %Landthen_done271
Landthen_done271:
  %t48 = phi i1 [ false, %Landthen_check272 ], [ %t47, %Landthen_merge273 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Landthen_check276
Landthen_check276:
  br i1 %t50, label %Landthen_right274, label %Landthen_done275
Landthen_right274:
  %t51 = load i64, ptr %now_s12712
  %t52 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t53 = getelementptr i8, ptr %t52, i64 98  ; field
  %t54 = load i64, ptr %t53  ; .Seen
  %t55 = icmp sge i64 %t51, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_merge277
Landthen_merge277:
  br label %Landthen_done275
Landthen_done275:
  %t58 = phi i1 [ false, %Landthen_check276 ], [ %t57, %Landthen_merge277 ]
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L278, label %L279  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L278:
  ; [arena.adb:299:19]
  ; CALL Spawn
  ; apply Spawn (procedure)
  %t61 = load i8, ptr %id_s12713, !range !7
  call void @arena__world__spawn_s3635550644(ptr %__po, i8 %t61)
  br label %L269

  ; -- ELSIF #1
  ; [arena.adb:300:16]
L279:
  %t63 = load i8, ptr %id_s12713, !range !7
  %t66 = sext i8 %t63 to i32
  %t67 = icmp sge i32 %t66, 65
  %t68 = icmp sle i32 %t66, 76
  %t69 = and i1 %t67, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Landthen_check282
Landthen_check282:
  br i1 %t71, label %Landthen_right280, label %Landthen_done281
Landthen_right280:
  %t72 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t73 = getelementptr i8, ptr %t72, i64 1  ; field
  %t74 = load i8, ptr %t73  ; .Alive
  %t75 = icmp ne i8 %t74, 0
  br label %Landthen_merge283
Landthen_merge283:
  br label %Landthen_done281
Landthen_done281:
  %t76 = phi i1 [ false, %Landthen_check282 ], [ %t75, %Landthen_merge283 ]
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br label %Landthen_check286
Landthen_check286:
  br i1 %t78, label %Landthen_right284, label %Landthen_done285
Landthen_right284:
  %t79 = load i64, ptr %now_s12712
  %t80 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t81 = getelementptr i8, ptr %t80, i64 98  ; field
  %t82 = load i64, ptr %t81  ; .Seen
  %t83 = icmp sge i64 %t79, %t82
  %t84 = zext i1 %t83 to i8
  %t85 = icmp ne i8 %t84, 0
  br label %Landthen_merge287
Landthen_merge287:
  br label %Landthen_done285
Landthen_done285:
  %t86 = phi i1 [ false, %Landthen_check286 ], [ %t85, %Landthen_merge287 ]
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L288, label %L289  ; ELSIF cond
L288:
  ; [arena.adb:301:19]
  ; CALL Think
  ; apply Think (procedure)
  %t89 = load i8, ptr %id_s12713, !range !7
  %t92 = sext i8 %t89 to i32
  %t93 = icmp sge i32 %t92, 65
  %t94 = icmp sle i32 %t92, 76
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L291, label %L290, !prof !1
L290:
  br label %L261  ; bound check
L291:
  call void @arena__world__think_s3635550644(ptr %__po, i8 %t89)
  ; [arena.adb:302:19]
  ; ASSIGN .Seen :=
  %t97 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t98 = getelementptr i8, ptr %t97, i64 98  ; field
  %t99 = load i64, ptr %now_s12712
  %t102 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t99, i64 30000)
  %t103 = extractvalue {i64, i1} %t102, 0
  %t104 = extractvalue {i64, i1} %t102, 1
  br i1 %t104, label %L292, label %L293, !prof !0
L292:
  br label %L261  ; arithmetic overflow
L293:
  %t105 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t106 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t107 = icmp sge i64 %t103, %t105
  %t108 = icmp sle i64 %t103, %t106
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L295, label %L294, !prof !1
L294:
  br label %L261  ; bound check
L295:
  store i64 %t103, ptr %t98  ; assignment
  br label %L269
L289:
  br label %L269
  ; -- END IF
L269:
  ; [arena.adb:305:16]
  ; IF statement
  ; -- evaluate condition
  %t110 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t111 = getelementptr i8, ptr %t110, i64 0  ; field
  %t112 = load i8, ptr %t111  ; .Active
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_check299
Landthen_check299:
  br i1 %t113, label %Landthen_right297, label %Landthen_done298
Landthen_right297:
  %t114 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t115 = getelementptr i8, ptr %t114, i64 1  ; field
  %t116 = load i8, ptr %t115  ; .Alive
  %t117 = icmp ne i8 %t116, 0
  br label %Landthen_merge300
Landthen_merge300:
  br label %Landthen_done298
Landthen_done298:
  %t118 = phi i1 [ false, %Landthen_check299 ], [ %t117, %Landthen_merge300 ]
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L301, label %L302  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L301:
  ; [arena.adb:306:19]
  ; CALL Move
  ; apply Move (procedure)
  %t121 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t122 = load double, ptr %seconds_s12711
  call void @arena__world__move_s3833774144(ptr %__po, ptr %t121, double %t122)
  ; [arena.adb:307:19]
  ; IF statement
  ; -- evaluate condition
  %t124 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t125 = getelementptr i8, ptr %t124, i64 58  ; field
  %t126 = load double, ptr %t125  ; .Mass
  %t128 = fcmp ogt double %t126, 0x4044000000000000
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L304, label %L305  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L304:
  ; [arena.adb:308:22]
  ; ASSIGN .Mass :=
  %t131 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t132 = getelementptr i8, ptr %t131, i64 58  ; field
  %t133 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t134 = getelementptr i8, ptr %t133, i64 58  ; field
  %t135 = load double, ptr %t134  ; .Mass
  %t138 = load double, ptr %seconds_s12711
  %t139 = fmul double 0x3F70624DD2F1A9FC, %t138
  %t140 = fsub double 0x3FF0000000000000, %t139
  %t141 = fmul double %t135, %t140
  store double %t141, ptr %t132  ; assignment
  br label %L303
L305:
  br label %L303
  ; -- END IF
L303:
  ; [arena.adb:310:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [arena.adb:311:22]
  ; CONST Reach : double
  ; apply Radius (function)
  %t142 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t143 = getelementptr i8, ptr %t142, i64 58  ; field
  %t144 = load double, ptr %t143  ; .Mass
  %t145 = call double @arena__radius_s2973613743(double %t144)
  store double %t145, ptr %reach_s12716
  ; [arena.adb:313:22]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %Item.last = sub i64 600, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 600, 0
  br i1 %Item.none, label %L309, label %L306, !prof !5  ; -> loop.exit / loop.init
L306:
  store i64 0, ptr %t146
  %iteration.mark.152 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L307
L307:
  %t153 = load i64, ptr %t146
  %a.elt.addr.154 = getelementptr inbounds [20 x i8], ptr %arena__world__pellets_s0, i64 %t153  ; &A (I) (composite component)
  store ptr %a.elt.addr.154, ptr %item__component_s12717  ; the component this iteration names
  ; [arena.adb:314:25]
  ; IF statement
  ; -- evaluate condition
  %t155 = load ptr, ptr %item__component_s12717  ; renamed address
  %t156 = getelementptr i8, ptr %t155, i64 0  ; field
  %t157 = load double, ptr %t156  ; .X
  %t158 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t159 = getelementptr i8, ptr %t158, i64 42  ; field
  %t160 = load double, ptr %t159  ; .X
  %t161 = fsub double %t157, %t160
  %t162 = add i32 0, 2
  %t164 = fcmp oeq double %t161, 0.0
  %t165 = icmp slt i32 %t162, 0
  %t166 = and i1 %t164, %t165
  br i1 %t166, label %L312, label %L311, !prof !0
L312:
  br label %L261  ; 0.0 ** negative
L311:
  %t167 = sitofp i32 %t162 to double
  %t168 = call double @llvm.pow.f64(double %t161, double %t167)
  %t169 = load ptr, ptr %item__component_s12717  ; renamed address
  %t170 = getelementptr i8, ptr %t169, i64 8  ; field
  %t171 = load double, ptr %t170  ; .Y
  %t172 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t173 = getelementptr i8, ptr %t172, i64 50  ; field
  %t174 = load double, ptr %t173  ; .Y
  %t175 = fsub double %t171, %t174
  %t176 = add i32 0, 2
  %t178 = fcmp oeq double %t175, 0.0
  %t179 = icmp slt i32 %t176, 0
  %t180 = and i1 %t178, %t179
  br i1 %t180, label %L314, label %L313, !prof !0
L314:
  br label %L261  ; 0.0 ** negative
L313:
  %t181 = sitofp i32 %t176 to double
  %t182 = call double @llvm.pow.f64(double %t175, double %t181)
  %t183 = fadd double %t168, %t182
  %t184 = load double, ptr %reach_s12716
  %t185 = add i32 0, 2
  %t187 = fcmp oeq double %t184, 0.0
  %t188 = icmp slt i32 %t185, 0
  %t189 = and i1 %t187, %t188
  br i1 %t189, label %L316, label %L315, !prof !0
L316:
  br label %L261  ; 0.0 ** negative
L315:
  %t190 = sitofp i32 %t185 to double
  %t191 = call double @llvm.pow.f64(double %t184, double %t190)
  %t192 = fcmp olt double %t183, %t191
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L317, label %L318  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L317:
  ; [arena.adb:315:28]
  ; ASSIGN .Mass :=
  %t195 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t196 = getelementptr i8, ptr %t195, i64 58  ; field
  %t197 = load ptr, ptr %self__renamed_addr_s12714  ; renamed address
  %t198 = getelementptr i8, ptr %t197, i64 58  ; field
  %t199 = load double, ptr %t198  ; .Mass
  %t201 = fadd double %t199, 0x3FF0000000000000
  store double %t201, ptr %t196  ; assignment
  ; [arena.adb:316:28]
  ; CALL Place
  ; apply Place (procedure)
  %t202 = load ptr, ptr %item__component_s12717  ; renamed address
  call void @arena__world__place_s3092386869(ptr %__po, ptr %t202)
  br label %L310
L318:
  br label %L310
  ; -- END IF
L310:
  br label %L308
L308:
  %t204 = icmp eq i64 %t153, %Item.last
  br i1 %t204, label %L309, label %L319  ; -> loop.exit / loop.inc
L319:
  %t205 = add nsw i64 %t153, 1
  store i64 %t205, ptr %t146
  br label %L307
L309:
  br label %L296
L302:
  br label %L296
  ; -- END IF
L296:
  br label %L267
L267:
  %Id.at.last = icmp eq i8 %t25, %t22
  br i1 %Id.at.last, label %L268, label %L320  ; -> loop.exit / loop.inc
L320:
  %t207 = add nsw i8 %t25, 1
  store i8 %t207, ptr %id_s12713
  br label %L266
L268:
  ; [arena.adb:324:10]
  ; FOR Eater IN  ... LOOP
  ; -- storage for loop parameter Eater
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Eater.range.null = trunc i32 1 to i8
  %t211 = trunc i32 76 to i8
  %t212 = icmp sgt i32 1, 76
  br i1 %t212, label %L324, label %L321, !prof !5  ; -> loop.exit / loop.init
L321:
  store i8 %Eater.range.null, ptr %eater_s12719
  %iteration.mark.213 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L322
L322:
  %t214 = load i8, ptr %eater_s12719
  ; [arena.adb:325:13]
  ; FOR Eaten IN  ... LOOP
  ; -- storage for loop parameter Eaten
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Eaten.range.null = trunc i32 1 to i8
  %t218 = trunc i32 76 to i8
  %t219 = icmp sgt i32 1, 76
  br i1 %t219, label %L328, label %L325, !prof !5  ; -> loop.exit / loop.init
L325:
  store i8 %Eaten.range.null, ptr %eaten_s12720
  %iteration.mark.220 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L326
L326:
  %t221 = load i8, ptr %eaten_s12720
  ; [arena.adb:326:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t223 = load i8, ptr %eater_s12719, !range !7
  %t224 = sext i8 %t223 to i32
  %t225 = zext i32 %t224 to i64
  %elt.offset.226 = sub nsw i64 %t225, 1  ; index - A'FIRST
  %a.elt.addr.227 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.226  ; &A (I) (composite component)
  store ptr %a.elt.addr.227, ptr %a__renamed_addr_s12721
  %t229 = load i8, ptr %eaten_s12720, !range !7
  %t230 = sext i8 %t229 to i32
  %t231 = zext i32 %t230 to i64
  %elt.offset.232 = sub nsw i64 %t231, 1  ; index - A'FIRST
  %a.elt.addr.233 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.232  ; &A (I) (composite component)
  store ptr %a.elt.addr.233, ptr %b__renamed_addr_s12723
  ; [arena.adb:330:19]
  ; IF statement
  ; -- evaluate condition
  %t234 = load i8, ptr %eater_s12719, !range !7
  %t235 = load i8, ptr %eaten_s12720, !range !7
  %t236 = icmp ne i8 %t234, %t235
  %t237 = zext i1 %t236 to i8
  %t238 = icmp ne i8 %t237, 0
  br label %Landthen_check332
Landthen_check332:
  br i1 %t238, label %Landthen_right330, label %Landthen_done331
Landthen_right330:
  %t239 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t240 = getelementptr i8, ptr %t239, i64 0  ; field
  %t241 = load i8, ptr %t240  ; .Active
  %t242 = icmp ne i8 %t241, 0
  br label %Landthen_merge333
Landthen_merge333:
  br label %Landthen_done331
Landthen_done331:
  %t243 = phi i1 [ false, %Landthen_check332 ], [ %t242, %Landthen_merge333 ]
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br label %Landthen_check336
Landthen_check336:
  br i1 %t245, label %Landthen_right334, label %Landthen_done335
Landthen_right334:
  %t246 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t247 = getelementptr i8, ptr %t246, i64 1  ; field
  %t248 = load i8, ptr %t247  ; .Alive
  %t249 = icmp ne i8 %t248, 0
  br label %Landthen_merge337
Landthen_merge337:
  br label %Landthen_done335
Landthen_done335:
  %t250 = phi i1 [ false, %Landthen_check336 ], [ %t249, %Landthen_merge337 ]
  %t251 = zext i1 %t250 to i8
  %t252 = icmp ne i8 %t251, 0
  br label %Landthen_check340
Landthen_check340:
  br i1 %t252, label %Landthen_right338, label %Landthen_done339
Landthen_right338:
  %t253 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t254 = getelementptr i8, ptr %t253, i64 0  ; field
  %t255 = load i8, ptr %t254  ; .Active
  %t256 = icmp ne i8 %t255, 0
  br label %Landthen_merge341
Landthen_merge341:
  br label %Landthen_done339
Landthen_done339:
  %t257 = phi i1 [ false, %Landthen_check340 ], [ %t256, %Landthen_merge341 ]
  %t258 = zext i1 %t257 to i8
  %t259 = icmp ne i8 %t258, 0
  br label %Landthen_check344
Landthen_check344:
  br i1 %t259, label %Landthen_right342, label %Landthen_done343
Landthen_right342:
  %t260 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t261 = getelementptr i8, ptr %t260, i64 1  ; field
  %t262 = load i8, ptr %t261  ; .Alive
  %t263 = icmp ne i8 %t262, 0
  br label %Landthen_merge345
Landthen_merge345:
  br label %Landthen_done343
Landthen_done343:
  %t264 = phi i1 [ false, %Landthen_check344 ], [ %t263, %Landthen_merge345 ]
  %t265 = zext i1 %t264 to i8
  %t266 = icmp ne i8 %t265, 0
  br label %Landthen_check348
Landthen_check348:
  br i1 %t266, label %Landthen_right346, label %Landthen_done347
Landthen_right346:
  %t267 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t268 = getelementptr i8, ptr %t267, i64 58  ; field
  %t269 = load double, ptr %t268  ; .Mass
  %t271 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t272 = getelementptr i8, ptr %t271, i64 58  ; field
  %t273 = load double, ptr %t272  ; .Mass
  %t274 = fmul double 0x3FF4000000000000, %t273
  %t275 = fcmp ogt double %t269, %t274
  %t276 = zext i1 %t275 to i8
  %t277 = icmp ne i8 %t276, 0
  br label %Landthen_merge349
Landthen_merge349:
  br label %Landthen_done347
Landthen_done347:
  %t278 = phi i1 [ false, %Landthen_check348 ], [ %t277, %Landthen_merge349 ]
  %t279 = zext i1 %t278 to i8
  %t280 = icmp ne i8 %t279, 0
  br label %Landthen_check352
Landthen_check352:
  br i1 %t280, label %Landthen_right350, label %Landthen_done351
Landthen_right350:
  ; apply Distance (function)
  %t281 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t282 = getelementptr i8, ptr %t281, i64 42  ; field
  %t283 = load double, ptr %t282  ; .X
  %t284 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t285 = getelementptr i8, ptr %t284, i64 50  ; field
  %t286 = load double, ptr %t285  ; .Y
  %t287 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t288 = getelementptr i8, ptr %t287, i64 42  ; field
  %t289 = load double, ptr %t288  ; .X
  %t290 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t291 = getelementptr i8, ptr %t290, i64 50  ; field
  %t292 = load double, ptr %t291  ; .Y
  %t293 = call double @arena__distance_s2202744007(double %t283, double %t286, double %t289, double %t292)
  ; apply Radius (function)
  %t294 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t295 = getelementptr i8, ptr %t294, i64 58  ; field
  %t296 = load double, ptr %t295  ; .Mass
  %t297 = call double @arena__radius_s2973613743(double %t296)
  ; apply Radius (function)
  %t299 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t300 = getelementptr i8, ptr %t299, i64 58  ; field
  %t301 = load double, ptr %t300  ; .Mass
  %t302 = call double @arena__radius_s2973613743(double %t301)
  %t303 = fmul double 0x3FD999999999999A, %t302
  %t304 = fsub double %t297, %t303
  %t305 = fcmp olt double %t293, %t304
  %t306 = zext i1 %t305 to i8
  %t307 = icmp ne i8 %t306, 0
  br label %Landthen_merge353
Landthen_merge353:
  br label %Landthen_done351
Landthen_done351:
  %t308 = phi i1 [ false, %Landthen_check352 ], [ %t307, %Landthen_merge353 ]
  %t309 = zext i1 %t308 to i8
  %t310 = icmp ne i8 %t309, 0
  br i1 %t310, label %L354, label %L355  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L354:
  ; [arena.adb:334:22]
  ; ASSIGN .Mass :=
  %t311 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t312 = getelementptr i8, ptr %t311, i64 58  ; field
  %t313 = load ptr, ptr %a__renamed_addr_s12721  ; renamed address
  %t314 = getelementptr i8, ptr %t313, i64 58  ; field
  %t315 = load double, ptr %t314  ; .Mass
  %t316 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t317 = getelementptr i8, ptr %t316, i64 58  ; field
  %t318 = load double, ptr %t317  ; .Mass
  %t319 = fadd double %t315, %t318
  store double %t319, ptr %t312  ; assignment
  ; [arena.adb:335:22]
  ; ASSIGN .Alive :=
  %t320 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t321 = getelementptr i8, ptr %t320, i64 1  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t321  ; assignment
  ; [arena.adb:336:22]
  ; ASSIGN .Eaten_By :=
  %t323 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t324 = getelementptr i8, ptr %t323, i64 106  ; field
  ; apply NATURAL (type conversion)
  %t325 = load i8, ptr %eater_s12719, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %t326 = sext i8 %t325 to i32
  store i32 %t326, ptr %t324  ; assignment
  ; [arena.adb:337:22]
  ; IF statement
  ; -- evaluate condition
  %t327 = load i8, ptr %eaten_s12720, !range !7
  %t330 = sext i8 %t327 to i32
  %t331 = icmp sge i32 %t330, 65
  %t332 = icmp sle i32 %t330, 76
  %t333 = and i1 %t331, %t332
  %t334 = zext i1 %t333 to i8
  %t335 = icmp ne i8 %t334, 0
  br i1 %t335, label %L357, label %L358  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L357:
  ; [arena.adb:338:25]
  ; ASSIGN .Seen :=
  %t336 = load ptr, ptr %b__renamed_addr_s12723  ; renamed address
  %t337 = getelementptr i8, ptr %t336, i64 98  ; field
  %t338 = load i64, ptr %now_s12712
  %t341 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t338, i64 300000)
  %t342 = extractvalue {i64, i1} %t341, 0
  %t343 = extractvalue {i64, i1} %t341, 1
  br i1 %t343, label %L359, label %L360, !prof !0
L359:
  br label %L261  ; arithmetic overflow
L360:
  %t344 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t345 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t346 = icmp sge i64 %t342, %t344
  %t347 = icmp sle i64 %t342, %t345
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L362, label %L361, !prof !1
L361:
  br label %L261  ; bound check
L362:
  store i64 %t342, ptr %t337  ; assignment
  br label %L356
L358:
  br label %L356
  ; -- END IF
L356:
  br label %L329
L355:
  br label %L329
  ; -- END IF
L329:
  br label %L327
L327:
  %Eaten.at.last = icmp eq i8 %t221, %t218
  br i1 %Eaten.at.last, label %L328, label %L363  ; -> loop.exit / loop.inc
L363:
  %t350 = add nsw i8 %t221, 1
  store i8 %t350, ptr %eaten_s12720
  br label %L326
L328:
  br label %L323
L323:
  %Eater.at.last = icmp eq i8 %t214, %t211
  br i1 %Eater.at.last, label %L324, label %L364  ; -> loop.exit / loop.inc
L364:
  %t352 = add nsw i8 %t214, 1
  store i8 %t352, ptr %eater_s12719
  br label %L322
L324:
  ret void
}


; ============================================================
; FUNCTION View
  ; [arena.adb:346:7]
; ============================================================
define i8 @arena__world__view_s2611892990(ptr %__po, i8 %p0, ptr nonnull noalias dereferenceable(21) %p1, ptr nonnull noalias nocapture dereferenceable(16) %p2) {
entry:
  %__type_state = alloca [8 x i8], align 16  ; the state of the types this activation elaborates
  %__frame_base = alloca i8, i64 160, align 16
  %ss.mark = alloca { ptr, i64, i64 }
  %half_s12730 = getelementptr i8, ptr %__frame_base, i64 128  ; Half in the activation record
  %t21 = alloca [8 x i8]  ; UNCHECKED_CONVERSION buffer
  %t24 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t25 = load i64, ptr @__rt_cbnd_1
  store i64 %t25, ptr %t24
  %json_s12731 = alloca [203 x i8], align 8  ; record type
  %t35 = alloca ptr
  %t54 = alloca i64  ; element index
  %shown_s12732 = alloca [76 x i8], align 4
  %other_s12739 = alloca i8  ; loop parameter
  %ss.mark.230 = alloca { ptr, i64, i64 }
  %ss.mark.232 = alloca { ptr, i64, i64 }
  %item__renamed_addr_s12740 = alloca ptr  ; renamed address slot
  %item__component_s12742 = alloca ptr  ; the component this iteration names
  %t338 = alloca i64  ; which component the iteration is at
  %place_s12744 = alloca i32  ; loop parameter
  %ss.mark.410 = alloca { ptr, i64, i64 }
  %ss.mark.412 = alloca { ptr, i64, i64 }
  %heaviest_s12745 = alloca i32
  %other_s12746 = alloca i8  ; loop parameter
  %__type_state.link = getelementptr i8, ptr %__frame_base, i64 152
  store ptr %__type_state, ptr %__type_state.link
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L366, label %L365, !prof !1  ; stack extent probe
L365:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L366
L366:
  ; Frame for nested function access
  %t5 = getelementptr i8, ptr %__po, i64 44  ; Protected_Header.LEVEL
  %__po_level = load atomic i32, ptr %t5 monotonic, align 4  ; the level its callers stored
  %t6 = getelementptr i8, ptr %__frame_base, i64 136  ; the protected object, for nested bodies
  store ptr %__po, ptr %t6
  %t7 = getelementptr i8, ptr %__frame_base, i64 144
  store i32 %__po_level, ptr %t7
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %id_s12725 = getelementptr i8, ptr %__frame_base, i64 0
  store i8 %p0, ptr %id_s12725
  %into_s12726 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %socket_s12727 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %self__renamed_addr_s12728 = getelementptr i8, ptr %__frame_base, i64 8  ; renamed address slot in frame
  %t11 = load i8, ptr %id_s12725
  %t12 = sext i8 %t11 to i32
  %t13 = zext i32 %t12 to i64
  %elt.offset = sub nsw i64 %t13, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %self__renamed_addr_s12728
  ; [arena.adb:348:10]
  ; CONST Half : double
  ; apply View_Half (function)
  %t16 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t17 = getelementptr i8, ptr %t16, i64 58  ; field
  %t18 = load double, ptr %t17  ; .Mass
  %t19 = call double @arena__view_half_s2973613743(double %t18)
  store double %t19, ptr %half_s12730
  ; [arena.adb:349:10]
  ; VAR Json : ptr
  ; apply To_Buffer (function)
  %t20 = ptrtoint ptr %into_s12726 to i64  ; 'ADDRESS
  store i64 %t20, ptr %t21  ; UC src
  %t22 = load ptr, ptr %t21  ; UC dst
  %t23 = ptrtoint ptr %t22 to i64
  store i64 %t23, ptr @__rt_cbnd_1
  store i64 %t23, ptr %t24
  %t26 = getelementptr i8, ptr %json_s12731, i64 0
  call void @llvm.memset.p0.i64(ptr %t26, i8 0, i64 203, i1 false)  ; cleared
  %t27 = getelementptr i8, ptr %json_s12731, i64 0
  %t28 = load i64, ptr %t24
  %t29 = inttoptr i64 %t28 to ptr
  %t30 = icmp eq ptr %t29, null
  br i1 %t30, label %L367, label %L368, !prof !0
L367:
  br label %L369
L369:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; access check (null exclusion)
  unreachable
L368:
  %t32 = getelementptr i8, ptr %t27, i64 0  ; field
  store ptr %t29, ptr %t32  ; .Into
  %t33 = getelementptr i8, ptr %t27, i64 0  ; field
  %t34 = load ptr, ptr %t33  ; .Into
  store ptr %t34, ptr %t35
  %t36 = getelementptr i8, ptr %t27, i64 0  ; Into disc bind
  %t37 = getelementptr i8, ptr %t27, i64 8  ; State
  %t38 = add i32 0, 0
  %t41 = icmp sge i32 %t38, 0
  %t42 = icmp sle i32 %t38, 64
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L371, label %L370, !prof !1
L370:
  br label %L369  ; bound check
L371:
  %t44 = getelementptr i8, ptr %t37, i64 192  ; Current default
  %t45 = trunc i32 %t38 to i8
  store i8 %t45, ptr %t44
  %t47 = getelementptr i8, ptr %t37, i64 193  ; Done default
  store i8 0, ptr %t47
  %t49 = getelementptr i8, ptr %t37, i64 194  ; Sound default
  store i8 1, ptr %t49
  %t52 = getelementptr i8, ptr %t37, i64 0  ; Levels
  %t56 = icmp uge i64 0, 64
  br i1 %t56, label %L375, label %L372, !prof !5  ; -> loop.exit / loop.init
L372:
  store i64 0, ptr %t54
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L373
L373:
  %t58 = load i64, ptr %t54
  %t59 = mul i64 %t58, 3
  %t60 = getelementptr i8, ptr %t52, i64 %t59
  %t62 = getelementptr i8, ptr %t60, i64 0  ; In_Object default
  store i8 0, ptr %t62
  %t64 = getelementptr i8, ptr %t60, i64 1  ; Has_Items default
  store i8 0, ptr %t64
  %t66 = getelementptr i8, ptr %t60, i64 2  ; After_Key default
  store i8 0, ptr %t66
  br label %L374
L374:
  %t67 = add nuw i64 %t58, 1
  store i64 %t67, ptr %t54
  %t68 = icmp ult i64 %t67, 64
  br i1 %t68, label %L373, label %L375
L375:
  ; [arena.adb:350:10]
  ; VAR Shown : ptr
  call void @llvm.memset.p0.i64(ptr %shown_s12732, i8 0, i64 76, i1 false)  ; aggregate components 0 .. 75
  store i1 true, ptr @name_of_s12733.elab  ; Name_Of body elaborated
  store i1 true, ptr @in_view_s12735.elab  ; In_View body elaborated
  ; [arena.adb:357:10]
  ; ASSIGN Socket :=
  %t71 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t72 = getelementptr i8, ptr %t71, i64 82  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %socket_s12727, ptr %t72, i64 16, i1 false)
  ; [arena.adb:358:10]
  ; IF statement
  ; -- evaluate condition
  %t74 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t75 = getelementptr i8, ptr %t74, i64 0  ; field
  %t76 = load i8, ptr %t75  ; .Active
  %t78 = icmp ne i8 %t76, 0
  %t79 = xor i1 %t78, 1
  %t77 = zext i1 %t79 to i8
  %t80 = icmp ne i8 %t77, 0
  br i1 %t80, label %L377, label %L378  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L377:
  ; [arena.adb:359:13]
  ; RETURN from View
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i8 0
L378:
  br label %L376
  ; -- END IF
L376:
  ; [arena.adb:362:10]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t84 = add i32 1, 0  ; static level of the master in hand
  %t85 = add i32 %t84, 1  ; the callee's activation level
  %t86 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12731, i32 %t85, i32 %t86)
  ; [arena.adb:363:10]
  ; CALL Key
  ; apply Key (procedure)
  %t88 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t88, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t91 = add i32 1, 0  ; static level of the master in hand
  %t92 = add i32 %t91, 1  ; the callee's activation level
  %t93 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12731, {ptr, ptr} %fat, i32 %t92, i32 %t93)
  ; [arena.adb:364:10]
  ; CALL Begin_Object
  ; apply Begin_Object (procedure)
  %t95 = add i32 1, 0  ; static level of the master in hand
  %t96 = add i32 %t95, 1  ; the callee's activation level
  %t97 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_object_s2799492887(ptr %json_s12731, i32 %t96, i32 %t97)
  ; [arena.adb:365:10]
  ; CALL Member
  ; apply Member (procedure)
  %t99 = getelementptr [2 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd3, 1
  ; apply Long (type conversion)
  %t102 = load i8, ptr %id_s12725
  ; bound check omitted: the operands confine the value to Long
  %t103 = sext i8 %t102 to i64
  %t104 = add i32 1, 0  ; static level of the master in hand
  %t105 = add i32 %t104, 1  ; the callee's activation level
  %t106 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.101, i64 %t103, i32 %t105, i32 %t106)
  ; [arena.adb:366:10]
  ; CALL Member
  ; apply Member (procedure)
  %t108 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %t108, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr @.bnd4, 1
  ; apply Rounded (function)
  %t111 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t112 = getelementptr i8, ptr %t111, i64 42  ; field
  %t113 = load double, ptr %t112  ; .X
  %t114 = call i64 @arena__rounded_s3490727036(double %t113)
  %t115 = add i32 1, 0  ; static level of the master in hand
  %t116 = add i32 %t115, 1  ; the callee's activation level
  %t117 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.110, i64 %t114, i32 %t116, i32 %t117)
  ; [arena.adb:367:10]
  ; CALL Member
  ; apply Member (procedure)
  %t119 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.120 = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat.121 = insertvalue {ptr, ptr} %fat.data.120, ptr @.bnd5, 1
  ; apply Rounded (function)
  %t122 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t123 = getelementptr i8, ptr %t122, i64 50  ; field
  %t124 = load double, ptr %t123  ; .Y
  %t125 = call i64 @arena__rounded_s3490727036(double %t124)
  %t126 = add i32 1, 0  ; static level of the master in hand
  %t127 = add i32 %t126, 1  ; the callee's activation level
  %t128 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.121, i64 %t125, i32 %t127, i32 %t128)
  ; [arena.adb:368:10]
  ; CALL Member
  ; apply Member (procedure)
  %t130 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd6, 1
  ; apply Rounded (function)
  ; apply Radius (function)
  %t133 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t134 = getelementptr i8, ptr %t133, i64 58  ; field
  %t135 = load double, ptr %t134  ; .Mass
  %t136 = call double @arena__radius_s2973613743(double %t135)
  %t137 = call i64 @arena__rounded_s3490727036(double %t136)
  %t138 = add i32 1, 0  ; static level of the master in hand
  %t139 = add i32 %t138, 1  ; the callee's activation level
  %t140 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.132, i64 %t137, i32 %t139, i32 %t140)
  ; [arena.adb:369:10]
  ; CALL Member
  ; apply Member (procedure)
  %t142 = getelementptr [4 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.143 = insertvalue {ptr, ptr} undef, ptr %t142, 0
  %fat.144 = insertvalue {ptr, ptr} %fat.data.143, ptr @.bnd7, 1
  ; apply Rounded (function)
  %t145 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t146 = getelementptr i8, ptr %t145, i64 58  ; field
  %t147 = load double, ptr %t146  ; .Mass
  %t148 = call i64 @arena__rounded_s3490727036(double %t147)
  %t149 = add i32 1, 0  ; static level of the master in hand
  %t150 = add i32 %t149, 1  ; the callee's activation level
  %t151 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.144, i64 %t148, i32 %t150, i32 %t151)
  ; [arena.adb:370:10]
  ; CALL Member
  ; apply Member (procedure)
  %t153 = getelementptr [5 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd8, 1
  %t156 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t157 = getelementptr i8, ptr %t156, i64 1  ; field
  %t158 = load i8, ptr %t157  ; .Alive
  %t159 = add i32 1, 0  ; static level of the master in hand
  %t160 = add i32 %t159, 1  ; the callee's activation level
  %t161 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2771679190(ptr %json_s12731, {ptr, ptr} %fat.155, i8 %t158, i32 %t160, i32 %t161)
  ; [arena.adb:371:10]
  ; CALL Member
  ; apply Member (procedure)
  %t163 = getelementptr [8 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %t163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr @.bnd9, 1
  ; [arena.adb:372:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t166 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t167 = getelementptr i8, ptr %t166, i64 106  ; field
  %t168 = load i32, ptr %t167  ; .Eaten_By
  %t169 = add i32 0, 0
  %t170 = icmp eq i32 %t168, %t169
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br i1 %t172, label %L380, label %L381  ; IF expression condition
L380:
  %t173 = getelementptr [0 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.174 = insertvalue {ptr, ptr} undef, ptr %t173, 0
  %fat.175 = insertvalue {ptr, ptr} %fat.data.174, ptr @.bnd10, 1
  br label %L382
L382:
  br label %L379
L381:
  ; apply Name_Of (function)
  ; apply Blobs (symbol)
  ; apply Blob_Id (type conversion)
  %t177 = load ptr, ptr %self__renamed_addr_s12728  ; renamed address
  %t178 = getelementptr i8, ptr %t177, i64 106  ; field
  %t179 = load i32, ptr %t178  ; .Eaten_By
  %t182 = icmp sge i32 %t179, 1
  %t183 = icmp sle i32 %t179, 76
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L384, label %L383, !prof !1
L383:
  br label %L369  ; bound check
L384:
  %t185 = trunc i32 %t179 to i8
  %t186 = sext i8 %t185 to i32
  %t187 = zext i32 %t186 to i64
  %elt.offset.188 = sub nsw i64 %t187, 1  ; index - A'FIRST
  %a.elt.addr.189 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.188  ; &A (I) (composite component)
  %t190 = call {ptr, ptr} @name_of_s12733(ptr %__frame_base, ptr %a.elt.addr.189)
  br label %L385
L385:
  br label %L379
L379:
  %t191 = phi {ptr, ptr} [ %fat.175, %L382 ], [ %t190, %L385 ]
  %t192 = add i32 1, 0  ; static level of the master in hand
  %t193 = add i32 %t192, 1  ; the callee's activation level
  %t194 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s3056702607(ptr %json_s12731, {ptr, ptr} %fat.165, {ptr, ptr} %t191, i32 %t193, i32 %t194)
  ; [arena.adb:373:10]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t196 = add i32 1, 0  ; static level of the master in hand
  %t197 = add i32 %t196, 1  ; the callee's activation level
  %t198 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12731, i32 %t197, i32 %t198)
  ; [arena.adb:374:10]
  ; CALL Member
  ; apply Member (procedure)
  %t200 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %t200, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr @.bnd11, 1
  ; apply Long (type conversion)
  %t204 = call double @llvm.round.f64(double 0x40A7700000000000)
  %t205 = fcmp oge double %t204, 0xC3E0000000000000
  %t206 = fcmp olt double %t204, 0x43E0000000000000
  %t207 = and i1 %t205, %t206
  br i1 %t207, label %L387, label %L386, !prof !1
L386:
  br label %L369  ; real value outside the integer target's representation
L387:
  %t208 = fptosi double %t204 to i64
  %t209 = add i32 1, 0  ; static level of the master in hand
  %t210 = add i32 %t209, 1  ; the callee's activation level
  %t211 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__member_s2845580134(ptr %json_s12731, {ptr, ptr} %fat.202, i64 %t208, i32 %t210, i32 %t211)
  ; [arena.adb:376:10]
  ; CALL Key
  ; apply Key (procedure)
  %t213 = getelementptr [5 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd12, 1
  %t216 = add i32 1, 0  ; static level of the master in hand
  %t217 = add i32 %t216, 1  ; the callee's activation level
  %t218 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12731, {ptr, ptr} %fat.215, i32 %t217, i32 %t218)
  ; [arena.adb:377:10]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t220 = add i32 1, 0  ; static level of the master in hand
  %t221 = add i32 %t220, 1  ; the callee's activation level
  %t222 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t221, i32 %t222)
  ; [arena.adb:378:10]
  ; FOR Other IN  ... LOOP
  ; -- storage for loop parameter Other
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Other.range.null = trunc i32 1 to i8
  %t226 = trunc i32 76 to i8
  %t227 = icmp sgt i32 1, 76
  br i1 %t227, label %L391, label %L388, !prof !5  ; -> loop.exit / loop.init
L388:
  store i8 %Other.range.null, ptr %other_s12739
  %iteration.mark.228 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L389
L389:
  %t229 = load i8, ptr %other_s12739
  %ss.mark.entry.231 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.231, ptr %ss.mark.230
  ; [arena.adb:379:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.233 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.233, ptr %ss.mark.232
  %t235 = load i8, ptr %other_s12739, !range !7
  %t236 = sext i8 %t235 to i32
  %t237 = zext i32 %t236 to i64
  %elt.offset.238 = sub nsw i64 %t237, 1  ; index - A'FIRST
  %a.elt.addr.239 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.238  ; &A (I) (composite component)
  store ptr %a.elt.addr.239, ptr %item__renamed_addr_s12740
  ; [arena.adb:382:16]
  ; IF statement
  ; -- evaluate condition
  %t240 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t241 = getelementptr i8, ptr %t240, i64 0  ; field
  %t242 = load i8, ptr %t241  ; .Active
  %t243 = icmp ne i8 %t242, 0
  br label %Landthen_check395
Landthen_check395:
  br i1 %t243, label %Landthen_right393, label %Landthen_done394
Landthen_right393:
  %t244 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t245 = getelementptr i8, ptr %t244, i64 1  ; field
  %t246 = load i8, ptr %t245  ; .Alive
  %t247 = icmp ne i8 %t246, 0
  br label %Landthen_merge396
Landthen_merge396:
  br label %Landthen_done394
Landthen_done394:
  %t248 = phi i1 [ false, %Landthen_check395 ], [ %t247, %Landthen_merge396 ]
  %t249 = zext i1 %t248 to i8
  %t250 = icmp ne i8 %t249, 0
  br label %Landthen_check399
Landthen_check399:
  br i1 %t250, label %Landthen_right397, label %Landthen_done398
Landthen_right397:
  ; apply In_View (function)
  %t251 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t252 = getelementptr i8, ptr %t251, i64 42  ; field
  %t253 = load double, ptr %t252  ; .X
  %t254 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t255 = getelementptr i8, ptr %t254, i64 50  ; field
  %t256 = load double, ptr %t255  ; .Y
  ; apply Radius (function)
  %t257 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t258 = getelementptr i8, ptr %t257, i64 58  ; field
  %t259 = load double, ptr %t258  ; .Mass
  %t260 = call double @arena__radius_s2973613743(double %t259)
  %t261 = call i8 @in_view_s12735(ptr %__frame_base, double %t253, double %t256, double %t260)
  %t262 = icmp ne i8 %t261, 0
  br label %Landthen_merge400
Landthen_merge400:
  br label %Landthen_done398
Landthen_done398:
  %t263 = phi i1 [ false, %Landthen_check399 ], [ %t262, %Landthen_merge400 ]
  %t264 = zext i1 %t263 to i8
  %t265 = icmp ne i8 %t264, 0
  br i1 %t265, label %L401, label %L402  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L401:
  ; [arena.adb:383:19]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t267 = add i32 2, 0  ; static level of the master in hand
  %t268 = add i32 %t267, 1  ; the callee's activation level
  %t269 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t268, i32 %t269)
  ; [arena.adb:384:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Long (type conversion)
  %t271 = load i8, ptr %other_s12739, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t272 = sext i8 %t271 to i64
  %t273 = add i32 2, 0  ; static level of the master in hand
  %t274 = add i32 %t273, 1  ; the callee's activation level
  %t275 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t272, i32 %t274, i32 %t275)
  ; [arena.adb:385:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  %t277 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t278 = getelementptr i8, ptr %t277, i64 42  ; field
  %t279 = load double, ptr %t278  ; .X
  %t280 = call i64 @arena__rounded_s3490727036(double %t279)
  %t281 = add i32 2, 0  ; static level of the master in hand
  %t282 = add i32 %t281, 1  ; the callee's activation level
  %t283 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t280, i32 %t282, i32 %t283)
  ; [arena.adb:386:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  %t285 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t286 = getelementptr i8, ptr %t285, i64 50  ; field
  %t287 = load double, ptr %t286  ; .Y
  %t288 = call i64 @arena__rounded_s3490727036(double %t287)
  %t289 = add i32 2, 0  ; static level of the master in hand
  %t290 = add i32 %t289, 1  ; the callee's activation level
  %t291 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t288, i32 %t290, i32 %t291)
  ; [arena.adb:387:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  ; apply Radius (function)
  %t293 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t294 = getelementptr i8, ptr %t293, i64 58  ; field
  %t295 = load double, ptr %t294  ; .Mass
  %t296 = call double @arena__radius_s2973613743(double %t295)
  %t297 = call i64 @arena__rounded_s3490727036(double %t296)
  %t298 = add i32 2, 0  ; static level of the master in hand
  %t299 = add i32 %t298, 1  ; the callee's activation level
  %t300 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t297, i32 %t299, i32 %t300)
  ; [arena.adb:388:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Long (type conversion)
  %t302 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t303 = getelementptr i8, ptr %t302, i64 38  ; field
  %t304 = load i32, ptr %t303  ; .Hue
  %t305 = sext i32 %t304 to i64
  %t306 = add i32 2, 0  ; static level of the master in hand
  %t307 = add i32 %t306, 1  ; the callee's activation level
  %t308 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t305, i32 %t307, i32 %t308)
  ; [arena.adb:389:19]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Name_Of (function)
  %t310 = load ptr, ptr %item__renamed_addr_s12740  ; renamed address
  %t311 = call {ptr, ptr} @name_of_s12733(ptr %__frame_base, ptr %t310)
  %t312 = add i32 2, 0  ; static level of the master in hand
  %t313 = add i32 %t312, 1  ; the callee's activation level
  %t314 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s2976672881(ptr %json_s12731, {ptr, ptr} %t311, i32 %t313, i32 %t314)
  ; [arena.adb:390:19]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t316 = add i32 2, 0  ; static level of the master in hand
  %t317 = add i32 %t316, 1  ; the callee's activation level
  %t318 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t317, i32 %t318)
  br label %L392
L402:
  br label %L392
  ; -- END IF
L392:
  %ss.mark.held.319 = load { ptr, i64, i64 }, ptr %ss.mark.232
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.319)  ; secondary stack master left
  %ss.mark.held.320 = load { ptr, i64, i64 }, ptr %ss.mark.230
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.320)  ; secondary stack master left
  br label %L390
L390:
  %Other.at.last = icmp eq i8 %t229, %t226
  br i1 %Other.at.last, label %L391, label %L403  ; -> loop.exit / loop.inc
L403:
  %t322 = add nsw i8 %t229, 1
  store i8 %t322, ptr %other_s12739
  br label %L389
L391:
  ; [arena.adb:394:10]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t324 = add i32 1, 0  ; static level of the master in hand
  %t325 = add i32 %t324, 1  ; the callee's activation level
  %t326 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t325, i32 %t326)
  ; [arena.adb:396:10]
  ; CALL Key
  ; apply Key (procedure)
  %t328 = getelementptr [7 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.329 = insertvalue {ptr, ptr} undef, ptr %t328, 0
  %fat.330 = insertvalue {ptr, ptr} %fat.data.329, ptr @.bnd13, 1
  %t331 = add i32 1, 0  ; static level of the master in hand
  %t332 = add i32 %t331, 1  ; the callee's activation level
  %t333 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12731, {ptr, ptr} %fat.330, i32 %t332, i32 %t333)
  ; [arena.adb:397:10]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t335 = add i32 1, 0  ; static level of the master in hand
  %t336 = add i32 %t335, 1  ; the callee's activation level
  %t337 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t336, i32 %t337)
  ; [arena.adb:398:10]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %Item.last = sub i64 600, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 600, 0
  br i1 %Item.none, label %L407, label %L404, !prof !5  ; -> loop.exit / loop.init
L404:
  store i64 0, ptr %t338
  %iteration.mark.344 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L405
L405:
  %t345 = load i64, ptr %t338
  %a.elt.addr.346 = getelementptr inbounds [20 x i8], ptr %arena__world__pellets_s0, i64 %t345  ; &A (I) (composite component)
  store ptr %a.elt.addr.346, ptr %item__component_s12742  ; the component this iteration names
  ; [arena.adb:399:13]
  ; IF statement
  ; -- evaluate condition
  ; apply In_View (function)
  %t347 = load ptr, ptr %item__component_s12742  ; renamed address
  %t348 = getelementptr i8, ptr %t347, i64 0  ; field
  %t349 = load double, ptr %t348  ; .X
  %t350 = load ptr, ptr %item__component_s12742  ; renamed address
  %t351 = getelementptr i8, ptr %t350, i64 8  ; field
  %t352 = load double, ptr %t351  ; .Y
  %t354 = call i8 @in_view_s12735(ptr %__frame_base, double %t349, double %t352, double 0x4024000000000000)
  %t355 = icmp ne i8 %t354, 0
  br i1 %t355, label %L409, label %L410  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L409:
  ; [arena.adb:400:16]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t357 = add i32 1, 0  ; static level of the master in hand
  %t358 = add i32 %t357, 1  ; the callee's activation level
  %t359 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t358, i32 %t359)
  ; [arena.adb:401:16]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  %t361 = load ptr, ptr %item__component_s12742  ; renamed address
  %t362 = getelementptr i8, ptr %t361, i64 0  ; field
  %t363 = load double, ptr %t362  ; .X
  %t364 = call i64 @arena__rounded_s3490727036(double %t363)
  %t365 = add i32 1, 0  ; static level of the master in hand
  %t366 = add i32 %t365, 1  ; the callee's activation level
  %t367 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t364, i32 %t366, i32 %t367)
  ; [arena.adb:402:16]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  %t369 = load ptr, ptr %item__component_s12742  ; renamed address
  %t370 = getelementptr i8, ptr %t369, i64 8  ; field
  %t371 = load double, ptr %t370  ; .Y
  %t372 = call i64 @arena__rounded_s3490727036(double %t371)
  %t373 = add i32 1, 0  ; static level of the master in hand
  %t374 = add i32 %t373, 1  ; the callee's activation level
  %t375 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t372, i32 %t374, i32 %t375)
  ; [arena.adb:403:16]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Long (type conversion)
  %t377 = load ptr, ptr %item__component_s12742  ; renamed address
  %t378 = getelementptr i8, ptr %t377, i64 16  ; field
  %t379 = load i32, ptr %t378  ; .Hue
  %t380 = sext i32 %t379 to i64
  %t381 = add i32 1, 0  ; static level of the master in hand
  %t382 = add i32 %t381, 1  ; the callee's activation level
  %t383 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t380, i32 %t382, i32 %t383)
  ; [arena.adb:404:16]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t385 = add i32 1, 0  ; static level of the master in hand
  %t386 = add i32 %t385, 1  ; the callee's activation level
  %t387 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t386, i32 %t387)
  br label %L408
L410:
  br label %L408
  ; -- END IF
L408:
  br label %L406
L406:
  %t388 = icmp eq i64 %t345, %Item.last
  br i1 %t388, label %L407, label %L411  ; -> loop.exit / loop.inc
L411:
  %t389 = add nsw i64 %t345, 1
  store i64 %t389, ptr %t338
  br label %L405
L407:
  ; [arena.adb:407:10]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t391 = add i32 1, 0  ; static level of the master in hand
  %t392 = add i32 %t391, 1  ; the callee's activation level
  %t393 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t392, i32 %t393)
  ; [arena.adb:410:10]
  ; CALL Key
  ; apply Key (procedure)
  %t395 = getelementptr [3 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.396 = insertvalue {ptr, ptr} undef, ptr %t395, 0
  %fat.397 = insertvalue {ptr, ptr} %fat.data.396, ptr @.bnd14, 1
  %t398 = add i32 1, 0  ; static level of the master in hand
  %t399 = add i32 %t398, 1  ; the callee's activation level
  %t400 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__key_s2976672881(ptr %json_s12731, {ptr, ptr} %fat.397, i32 %t399, i32 %t400)
  ; [arena.adb:411:10]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t402 = add i32 1, 0  ; static level of the master in hand
  %t403 = add i32 %t402, 1  ; the callee's activation level
  %t404 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t403, i32 %t404)
  ; [arena.adb:412:10]
  ; FOR Place IN  ... LOOP
  ; -- storage for loop parameter Place
  ; -- compute range bounds
  %t405 = add i32 0, 1
  %t406 = add i32 0, 5
  ; -- loop.entry: no iteration at all if the range is null
  %Place.range.null = icmp sgt i32 %t405, %t406
  br i1 %Place.range.null, label %L415, label %L412, !prof !5  ; -> loop.exit / loop.init
L412:
  store i32 %t405, ptr %place_s12744
  %iteration.mark.408 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L413
L413:
  %t409 = load i32, ptr %place_s12744
  %ss.mark.entry.411 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.411, ptr %ss.mark.410
  ; [arena.adb:413:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.413 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.413, ptr %ss.mark.412
  ; [arena.adb:414:16]
  ; VAR Heaviest : i32
  %t414 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t414, ptr %heaviest_s12745
  ; [arena.adb:416:16]
  ; FOR Other IN  ... LOOP
  ; -- storage for loop parameter Other
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Other.range.null.417 = trunc i32 1 to i8
  %t418 = trunc i32 76 to i8
  %t419 = icmp sgt i32 1, 76
  br i1 %t419, label %L419, label %L416, !prof !5  ; -> loop.exit / loop.init
L416:
  store i8 %Other.range.null.417, ptr %other_s12746
  %iteration.mark.420 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L417
L417:
  %t421 = load i8, ptr %other_s12746
  ; [arena.adb:417:19]
  ; IF statement
  ; -- evaluate condition
  %t423 = load i8, ptr %other_s12746, !range !7
  %t424 = sext i8 %t423 to i32
  %t425 = zext i32 %t424 to i64
  %elt.offset.426 = sub nsw i64 %t425, 1  ; index - A'FIRST
  %a.elt.addr.427 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.426  ; &A (I) (composite component)
  %t428 = getelementptr i8, ptr %a.elt.addr.427, i64 0  ; field
  %t429 = load i8, ptr %t428  ; .Active
  %t430 = icmp ne i8 %t429, 0
  br label %Landthen_check423
Landthen_check423:
  br i1 %t430, label %Landthen_right421, label %Landthen_done422
Landthen_right421:
  %t432 = load i8, ptr %other_s12746, !range !7
  %t433 = sext i8 %t432 to i32
  %t434 = zext i32 %t433 to i64
  %elt.offset.435 = sub nsw i64 %t434, 1  ; index - A'FIRST
  %a.elt.addr.436 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.435  ; &A (I) (composite component)
  %t437 = getelementptr i8, ptr %a.elt.addr.436, i64 1  ; field
  %t438 = load i8, ptr %t437  ; .Alive
  %t439 = icmp ne i8 %t438, 0
  br label %Landthen_merge424
Landthen_merge424:
  br label %Landthen_done422
Landthen_done422:
  %t440 = phi i1 [ false, %Landthen_check423 ], [ %t439, %Landthen_merge424 ]
  %t441 = zext i1 %t440 to i8
  %t442 = icmp ne i8 %t441, 0
  br label %Landthen_check427
Landthen_check427:
  br i1 %t442, label %Landthen_right425, label %Landthen_done426
Landthen_right425:
  ; apply Shown (symbol)
  %t444 = load i8, ptr %other_s12746, !range !7
  %t445 = sext i8 %t444 to i32
  %t446 = zext i32 %t445 to i64
  %elt.offset.447 = sub nsw i64 %t446, 1  ; index - A'FIRST
  %a.elt.addr.448 = getelementptr inbounds i8, ptr %shown_s12732, i64 %elt.offset.447  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.448  ; A (I)
  %t451 = icmp ne i8 %a.elt, 0
  %t452 = xor i1 %t451, 1
  %t450 = zext i1 %t452 to i8
  %t453 = icmp ne i8 %t450, 0
  br label %Landthen_merge428
Landthen_merge428:
  br label %Landthen_done426
Landthen_done426:
  %t454 = phi i1 [ false, %Landthen_check427 ], [ %t453, %Landthen_merge428 ]
  %t455 = zext i1 %t454 to i8
  %t456 = icmp ne i8 %t455, 0
  br label %Landthen_check431
Landthen_check431:
  br i1 %t456, label %Landthen_right429, label %Landthen_done430
Landthen_right429:
  %t457 = load i32, ptr %heaviest_s12745
  %t458 = add i32 0, 0
  %t459 = icmp eq i32 %t457, %t458
  %t460 = zext i1 %t459 to i8
  %t461 = icmp ne i8 %t460, 0
  br label %Lorelse_check434
Lorelse_check434:
  br i1 %t461, label %Lorelse_done433, label %Lorelse_right432
Lorelse_right432:
  %t463 = load i8, ptr %other_s12746, !range !7
  %t464 = sext i8 %t463 to i32
  %t465 = zext i32 %t464 to i64
  %elt.offset.466 = sub nsw i64 %t465, 1  ; index - A'FIRST
  %a.elt.addr.467 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.466  ; &A (I) (composite component)
  %t468 = getelementptr i8, ptr %a.elt.addr.467, i64 58  ; field
  %t469 = load double, ptr %t468  ; .Mass
  ; apply Blob_Id (type conversion)
  %t471 = load i32, ptr %heaviest_s12745
  %t474 = icmp sge i32 %t471, 1
  %t475 = icmp sle i32 %t471, 76
  %t476 = and i1 %t474, %t475
  br i1 %t476, label %L436, label %L435, !prof !1
L435:
  br label %L369  ; bound check
L436:
  %t477 = trunc i32 %t471 to i8
  %t478 = sext i8 %t477 to i32
  %t479 = zext i32 %t478 to i64
  %elt.offset.480 = sub nsw i64 %t479, 1  ; index - A'FIRST
  %a.elt.addr.481 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.480  ; &A (I) (composite component)
  %t482 = getelementptr i8, ptr %a.elt.addr.481, i64 58  ; field
  %t483 = load double, ptr %t482  ; .Mass
  %t484 = fcmp ogt double %t469, %t483
  %t485 = zext i1 %t484 to i8
  %t486 = icmp ne i8 %t485, 0
  br label %Lorelse_merge437
Lorelse_merge437:
  br label %Lorelse_done433
Lorelse_done433:
  %t487 = phi i1 [ true, %Lorelse_check434 ], [ %t486, %Lorelse_merge437 ]
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Landthen_merge438
Landthen_merge438:
  br label %Landthen_done430
Landthen_done430:
  %t490 = phi i1 [ false, %Landthen_check431 ], [ %t489, %Landthen_merge438 ]
  %t491 = zext i1 %t490 to i8
  %t492 = icmp ne i8 %t491, 0
  br i1 %t492, label %L439, label %L440  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L439:
  ; [arena.adb:420:22]
  ; ASSIGN Heaviest :=
  ; apply NATURAL (type conversion)
  %t493 = load i8, ptr %other_s12746, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  %t494 = sext i8 %t493 to i32
  store i32 %t494, ptr %heaviest_s12745  ; assignment
  br label %L420
L440:
  br label %L420
  ; -- END IF
L420:
  br label %L418
L418:
  %Other.at.last.496 = icmp eq i8 %t421, %t418
  br i1 %Other.at.last.496, label %L419, label %L441  ; -> loop.exit / loop.inc
L441:
  %t497 = add nsw i8 %t421, 1
  store i8 %t497, ptr %other_s12746
  br label %L417
L419:
  ; [arena.adb:423:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t498 = load i32, ptr %heaviest_s12745
  %t499 = add i32 0, 0
  %t500 = icmp eq i32 %t498, %t499
  %t501 = zext i1 %t500 to i8
  %t502 = icmp ne i8 %t501, 0
  br i1 %t502, label %L443, label %L442
L443:
  br label %L415
L442:
  ; [arena.adb:424:16]
  ; ASSIGN indexed/slice :=
  ; apply Blob_Id (type conversion)
  %t504 = load i32, ptr %heaviest_s12745
  %t507 = icmp sge i32 %t504, 1
  %t508 = icmp sle i32 %t504, 76
  %t509 = and i1 %t507, %t508
  br i1 %t509, label %L445, label %L444, !prof !1
L444:
  br label %L369  ; bound check
L445:
  %t510 = trunc i32 %t504 to i8
  %t511 = sext i8 %t510 to i32
  %t512 = zext i32 %t511 to i64
  %elt.offset.513 = sub nsw i64 %t512, 1  ; index - A'FIRST
  %a.elt.addr.514 = getelementptr inbounds i8, ptr %shown_s12732, i64 %elt.offset.513  ; &A (I)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %a.elt.addr.514  ; assignment
  ; [arena.adb:425:16]
  ; CALL Begin_Array
  ; apply Begin_Array (procedure)
  %t517 = add i32 2, 0  ; static level of the master in hand
  %t518 = add i32 %t517, 1  ; the callee's activation level
  %t519 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__begin_array_s2799492887(ptr %json_s12731, i32 %t518, i32 %t519)
  ; [arena.adb:426:16]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Name_Of (function)
  ; apply Blobs (symbol)
  ; apply Blob_Id (type conversion)
  %t522 = load i32, ptr %heaviest_s12745
  %t525 = icmp sge i32 %t522, 1
  %t526 = icmp sle i32 %t522, 76
  %t527 = and i1 %t525, %t526
  br i1 %t527, label %L447, label %L446, !prof !1
L446:
  br label %L369  ; bound check
L447:
  %t528 = trunc i32 %t522 to i8
  %t529 = sext i8 %t528 to i32
  %t530 = zext i32 %t529 to i64
  %elt.offset.531 = sub nsw i64 %t530, 1  ; index - A'FIRST
  %a.elt.addr.532 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.531  ; &A (I) (composite component)
  %t533 = call {ptr, ptr} @name_of_s12733(ptr %__frame_base, ptr %a.elt.addr.532)
  %t534 = add i32 2, 0  ; static level of the master in hand
  %t535 = add i32 %t534, 1  ; the callee's activation level
  %t536 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s2976672881(ptr %json_s12731, {ptr, ptr} %t533, i32 %t535, i32 %t536)
  ; [arena.adb:427:16]
  ; CALL Value
  ; apply Value (procedure)
  ; apply Rounded (function)
  ; apply Blob_Id (type conversion)
  %t539 = load i32, ptr %heaviest_s12745
  %t542 = icmp sge i32 %t539, 1
  %t543 = icmp sle i32 %t539, 76
  %t544 = and i1 %t542, %t543
  br i1 %t544, label %L449, label %L448, !prof !1
L448:
  br label %L369  ; bound check
L449:
  %t545 = trunc i32 %t539 to i8
  %t546 = sext i8 %t545 to i32
  %t547 = zext i32 %t546 to i64
  %elt.offset.548 = sub nsw i64 %t547, 1  ; index - A'FIRST
  %a.elt.addr.549 = getelementptr inbounds [110 x i8], ptr %arena__world__blobs_s0, i64 %elt.offset.548  ; &A (I) (composite component)
  %t550 = getelementptr i8, ptr %a.elt.addr.549, i64 58  ; field
  %t551 = load double, ptr %t550  ; .Mass
  %t552 = call i64 @arena__rounded_s3490727036(double %t551)
  %t553 = add i32 2, 0  ; static level of the master in hand
  %t554 = add i32 %t553, 1  ; the callee's activation level
  %t555 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s3767192164(ptr %json_s12731, i64 %t552, i32 %t554, i32 %t555)
  ; [arena.adb:428:16]
  ; CALL Value
  ; apply Value (procedure)
  %t557 = load i32, ptr %heaviest_s12745
  ; apply NATURAL (type conversion)
  %t558 = load i8, ptr %id_s12725
  ; bound check omitted: the operands confine the value to NATURAL
  %t559 = sext i8 %t558 to i32
  %t560 = icmp eq i32 %t557, %t559
  %t561 = zext i1 %t560 to i8
  %t562 = add i32 2, 0  ; static level of the master in hand
  %t563 = add i32 %t562, 1  ; the callee's activation level
  %t564 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__value_s4063040908(ptr %json_s12731, i8 %t561, i32 %t563, i32 %t564)
  ; [arena.adb:429:16]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t566 = add i32 2, 0  ; static level of the master in hand
  %t567 = add i32 %t566, 1  ; the callee's activation level
  %t568 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t567, i32 %t568)
  %ss.mark.held.569 = load { ptr, i64, i64 }, ptr %ss.mark.412
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.569)  ; secondary stack master left
  %ss.mark.held.570 = load { ptr, i64, i64 }, ptr %ss.mark.410
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.570)  ; secondary stack master left
  br label %L414
L414:
  %Place.at.last = icmp eq i32 %t409, %t406
  br i1 %Place.at.last, label %L415, label %L450  ; -> loop.exit / loop.inc
L450:
  %t572 = add nsw i32 %t409, 1
  store i32 %t572, ptr %place_s12744
  br label %L413
L415:
  ; [arena.adb:432:10]
  ; CALL End_Array
  ; apply End_Array (procedure)
  %t574 = add i32 1, 0  ; static level of the master in hand
  %t575 = add i32 %t574, 1  ; the callee's activation level
  %t576 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_array_s2799492887(ptr %json_s12731, i32 %t575, i32 %t576)
  ; [arena.adb:433:10]
  ; CALL End_Object
  ; apply End_Object (procedure)
  %t578 = add i32 1, 0  ; static level of the master in hand
  %t579 = add i32 %t578, 1  ; the callee's activation level
  %t580 = add i32 1, 0  ; static level
  call void @sparrow__json__builders__end_object_s2799492887(ptr %json_s12731, i32 %t579, i32 %t580)
  ; [arena.adb:434:10]
  ; RETURN from View
  ; bound check omitted: the operands confine the value to BOOLEAN
  %ss.mark.held.582 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.582)  ; leaving every secondary stack master
  ret i8 1
}


; ============================================================
; FUNCTION In_View (nested)
  ; [arena.adb:354:10]
; ============================================================
define internal i8 @in_view_s12735(ptr %__parent_frame, double %p0, double %p1, double %p2) inlinehint nounwind uwtable {
entry:
  %x_s12736 = alloca double
  %y_s12737 = alloca double
  %margin_s12738 = alloca double
  %__frame.id_s12725 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.self__renamed_addr_s12728 = getelementptr i8, ptr %__parent_frame, i64 8
  %__frame.self_s12729 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.half_s12730 = getelementptr i8, ptr %__parent_frame, i64 128
  %t5 = getelementptr i8, ptr %__parent_frame, i64 136  ; the protected object
  %__po = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 144
  %__po_level = load i32, ptr %t6
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  store double %p0, ptr %x_s12736
  store double %p1, ptr %y_s12737
  store double %p2, ptr %margin_s12738
  ; [arena.adb:355:46]
  ; RETURN from In_View
  %t7 = load double, ptr %x_s12736
  %t8 = load ptr, ptr %__frame.self__renamed_addr_s12728  ; renamed address
  %t9 = getelementptr i8, ptr %t8, i64 42  ; field
  %t10 = load double, ptr %t9  ; .X
  %t11 = fsub double %t7, %t10
  %t13 = fsub double 0.0, %t11
  %t14 = fcmp olt double %t11, 0.0
  %t12 = select i1 %t14, double %t13, double %t11
  %t15 = load double, ptr %__frame.half_s12730
  %t16 = load double, ptr %margin_s12738
  %t17 = fadd double %t15, %t16
  %t18 = fcmp olt double %t12, %t17
  %t19 = zext i1 %t18 to i8
  %t20 = icmp ne i8 %t19, 0
  br label %Landthen_check455
Landthen_check455:
  br i1 %t20, label %Landthen_right453, label %Landthen_done454
Landthen_right453:
  %t21 = load double, ptr %y_s12737
  %t22 = load ptr, ptr %__frame.self__renamed_addr_s12728  ; renamed address
  %t23 = getelementptr i8, ptr %t22, i64 50  ; field
  %t24 = load double, ptr %t23  ; .Y
  %t25 = fsub double %t21, %t24
  %t27 = fsub double 0.0, %t25
  %t28 = fcmp olt double %t25, 0.0
  %t26 = select i1 %t28, double %t27, double %t25
  %t29 = load double, ptr %__frame.half_s12730
  %t30 = load double, ptr %margin_s12738
  %t31 = fadd double %t29, %t30
  %t32 = fcmp olt double %t26, %t31
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br label %Landthen_merge456
Landthen_merge456:
  br label %Landthen_done454
Landthen_done454:
  %t35 = phi i1 [ false, %Landthen_check455 ], [ %t34, %Landthen_merge456 ]
  %t36 = zext i1 %t35 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t36
}


; ============================================================
; FUNCTION Name_Of (nested)
  ; [arena.adb:352:10]
; ============================================================
define internal {ptr, ptr} @name_of_s12733(ptr %__parent_frame, ptr nonnull readonly dereferenceable(110) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t5 = getelementptr i8, ptr %__parent_frame, i64 136  ; the protected object
  %__po = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 144
  %__po_level = load i32, ptr %t6
  %arena__world__blobs_s0 = getelementptr i8, ptr %__po, i64 48  ; protected component
  %arena__world__pellets_s0 = getelementptr i8, ptr %__po, i64 8408  ; protected component
  %arena__world__ready_s0 = getelementptr i8, ptr %__po, i64 20408  ; protected component
  %item_s12734 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:352:70]
  ; RETURN from Name_Of
  ; apply Str_UTF8 (type conversion)
  %t8 = getelementptr i8, ptr %item_s12734, i64 2  ; field
  %t9 = add i32 0, 1
  %t11 = getelementptr i8, ptr %item_s12734, i64 34  ; field
  %t12 = load i32, ptr %t11  ; .Name_Length
  %t15 = icmp slt i32 %t9, 1
  %t16 = icmp sgt i32 %t9, 32
  %t17 = or i1 %t15, %t16
  %t18 = icmp slt i32 %t12, 1
  %t19 = or i1 %t17, %t18
  %t20 = icmp sgt i32 %t12, 32
  %t21 = or i1 %t19, %t20
  %t22 = icmp sle i32 %t9, %t12
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L459, label %L460, !prof !0
L459:
  br label %L461
L461:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; slice bound outside array
  unreachable
L460:
  %t25 = sub i32 %t9, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t8, i32 %t25  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t9, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t12, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.35
  %t39 = icmp sle i32 %a1.first, %a1.last
  %t40 = icmp slt i32 %a1.first, 1
  %t41 = icmp sgt i32 %a1.first, 2147483647
  %t42 = or i1 %t40, %t41  ; low bound outside index subtype
  %t43 = icmp slt i32 %a1.last, 1
  %t44 = icmp sgt i32 %a1.last, 2147483647
  %t45 = or i1 %t43, %t44  ; high bound outside index subtype
  %t46 = or i1 %t42, %t45
  %t47 = and i1 %t39, %t46  ; non-null dim bound outside index subtype
  br i1 %t47, label %L462, label %L463, !prof !0
L462:
  br label %L461  ; array bound outside target index subtype
L463:
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.49 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = sext i32 %a1.first.51 to i64
  %t55 = sext i32 %a1.last.53 to i64
  %t56 = sub i64 %t55, %t54
  %t57 = add i64 %t56, 1
  %t58 = icmp sgt i64 %t54, %t55
  %t59 = select i1 %t58, i64 0, i64 %t57
  %t60 = mul i64 %t59, 1
  %a.block.bytes = add i64 %t60, 8  ; bounds and elements together
  %a.bounds.62 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.63 = getelementptr i8, ptr %a.bounds.62, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.62, ptr %a.bounds.49, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.63, ptr %a.data, i64 %t60, i1 false)
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %a.data.63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr %a.bounds.62, 1
  ret {ptr, ptr} %fat.65
}


; ============================================================
; PROCEDURE Join
  ; [arena.adb:441:4]
; ============================================================
define void @arena__join_s3253801521({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(16) %p1, ptr nonnull noalias dereferenceable(1) %p2) personality ptr @__ada_personality {
entry:
  %name_s12747 = alloca {ptr, ptr}
  %t8 = alloca i8  ; copy-in/copy-out temp
  %t16 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L465, label %L464, !prof !1  ; stack extent probe
L464:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L465
L465:
  store {ptr, ptr} %p0, ptr %name_s12747
  %socket_s12748 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %joined_s12749 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [arena.adb:442:7]
  ; CALL Add
  ; apply Add (procedure)
  %t5 = load {ptr, ptr}, ptr %name_s12747
  %t9 = load i8, ptr %joined_s12749
  store i8 %t9, ptr %t8  ; copy-in
  %t10 = load i1, ptr @arena__world__add_s3253801521.elab  ; access-before-elaboration flag of Add
  br i1 %t10, label %L467, label %L466, !prof !1
L466:
  br label %L468
L468:
  %t11 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t11)  ; subprogram body not yet elaborated
  unreachable
L467:
  %t13 = add i32 0, 0  ; static level
  %t14 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t13, ptr %t14 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @arena__world)
  %t15 = call ptr @__ada_master_current()
  store ptr %t15, ptr %t16
  br label %L470
L472:
  %t17 = load ptr, ptr %t16
  call void @__ada_master_unwind(ptr %t17)
  br label %L471
L470:
  invoke void @arena__world__add_s3253801521(ptr @arena__world, {ptr, ptr} %t5, ptr %socket_s12748, ptr %t8)
          to label %L474 unwind label %L473
L474:
  %t18 = load i8, ptr %t8  ; copy-out
  %t21 = sext i8 %t18 to i32
  %t22 = icmp sge i32 %t21, 0
  %t23 = icmp sle i32 %t21, 1
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L476, label %L475, !prof !1
L475:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  %t26 = inttoptr i64 %t25 to ptr
  store ptr %t26, ptr @__current_exception  ; bound check
  %t27 = load ptr, ptr @__pending_detail
  store ptr %t27, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L472
L476:
  store i8 %t18, ptr %joined_s12749  ; OUT param copy-back
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L469
L473:
  %t28 = landingpad { ptr, i32 }
          cleanup
  br label %L472
L471:
  call void @__ada_prot_unlock(ptr @arena__world)
  call void @__ada_reraise()
  unreachable
L469:
  ret void
}


; ============================================================
; PROCEDURE Steer
  ; [arena.adb:445:4]
; ============================================================
define void @arena__steer_s2377521312(ptr nonnull readonly dereferenceable(16) %p0, double %p1, double %p2) personality ptr @__ada_personality {
entry:
  %x_s12751 = alloca double
  %y_s12752 = alloca double
  %t14 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L478, label %L477, !prof !1  ; stack extent probe
L477:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L478
L478:
  %socket_s12750 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store double %p1, ptr %x_s12751
  store double %p2, ptr %y_s12752
  ; [arena.adb:446:7]
  ; CALL Steer
  ; apply Steer (procedure)
  %t6 = load double, ptr %x_s12751
  %t7 = load double, ptr %y_s12752
  %t8 = load i1, ptr @arena__world__steer_s2377521312.elab  ; access-before-elaboration flag of Steer
  br i1 %t8, label %L480, label %L479, !prof !1
L479:
  br label %L481
L481:
  %t9 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t9)  ; subprogram body not yet elaborated
  unreachable
L480:
  %t11 = add i32 0, 0  ; static level
  %t12 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t11, ptr %t12 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @arena__world)
  %t13 = call ptr @__ada_master_current()
  store ptr %t13, ptr %t14
  br label %L483
L485:
  %t15 = load ptr, ptr %t14
  call void @__ada_master_unwind(ptr %t15)
  br label %L484
L483:
  invoke void @arena__world__steer_s2377521312(ptr @arena__world, ptr %socket_s12750, double %t6, double %t7)
          to label %L487 unwind label %L486
L487:
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L482
L486:
  %t16 = landingpad { ptr, i32 }
          cleanup
  br label %L485
L484:
  call void @__ada_prot_unlock(ptr @arena__world)
  call void @__ada_reraise()
  unreachable
L482:
  ret void
}


; ============================================================
; PROCEDURE Respawn
  ; [arena.adb:449:4]
; ============================================================
define void @arena__respawn_s3100738348(ptr nonnull readonly dereferenceable(16) %p0) personality ptr @__ada_personality {
entry:
  %t12 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L489, label %L488, !prof !1  ; stack extent probe
L488:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L489
L489:
  %socket_s12753 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:450:7]
  ; CALL Respawn
  ; apply Respawn (procedure)
  %t6 = load i1, ptr @arena__world__respawn_s3100738348.elab  ; access-before-elaboration flag of Respawn
  br i1 %t6, label %L491, label %L490, !prof !1
L490:
  br label %L492
L492:
  %t7 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t7)  ; subprogram body not yet elaborated
  unreachable
L491:
  %t9 = add i32 0, 0  ; static level
  %t10 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t9, ptr %t10 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @arena__world)
  %t11 = call ptr @__ada_master_current()
  store ptr %t11, ptr %t12
  br label %L494
L496:
  %t13 = load ptr, ptr %t12
  call void @__ada_master_unwind(ptr %t13)
  br label %L495
L494:
  invoke void @arena__world__respawn_s3100738348(ptr @arena__world, ptr %socket_s12753)
          to label %L498 unwind label %L497
L498:
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L493
L497:
  %t14 = landingpad { ptr, i32 }
          cleanup
  br label %L496
L495:
  call void @__ada_prot_unlock(ptr @arena__world)
  call void @__ada_reraise()
  unreachable
L493:
  ret void
}


; ============================================================
; PROCEDURE Leave
  ; [arena.adb:453:4]
; ============================================================
define void @arena__leave_s3100738348(ptr nonnull readonly dereferenceable(16) %p0) personality ptr @__ada_personality {
entry:
  %t12 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L500, label %L499, !prof !1  ; stack extent probe
L499:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L500
L500:
  %socket_s12754 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [arena.adb:454:7]
  ; CALL Remove
  ; apply Remove (procedure)
  %t6 = load i1, ptr @arena__world__remove_s3100738348.elab  ; access-before-elaboration flag of Remove
  br i1 %t6, label %L502, label %L501, !prof !1
L501:
  br label %L503
L503:
  %t7 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t7)  ; subprogram body not yet elaborated
  unreachable
L502:
  %t9 = add i32 0, 0  ; static level
  %t10 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t9, ptr %t10 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @arena__world)
  %t11 = call ptr @__ada_master_current()
  store ptr %t11, ptr %t12
  br label %L505
L507:
  %t13 = load ptr, ptr %t12
  call void @__ada_master_unwind(ptr %t13)
  br label %L506
L505:
  invoke void @arena__world__remove_s3100738348(ptr @arena__world, ptr %socket_s12754)
          to label %L509 unwind label %L508
L509:
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L504
L508:
  %t14 = landingpad { ptr, i32 }
          cleanup
  br label %L507
L506:
  call void @__ada_prot_unlock(ptr @arena__world)
  call void @__ada_reraise()
  unreachable
L504:
  ret void
}


; ============================================================
; PROCEDURE Broadcast
  ; [arena.adb:458:4]
; ============================================================
define void @arena__broadcast_s2642611327(ptr nonnull noalias dereferenceable(21) %p0) personality ptr @__ada_personality {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12757 = alloca [16 x i8], align 8  ; record type
  %id_s12758 = alloca i8  ; loop parameter
  %ss.mark.45 = alloca { ptr, i64, i64 }
  %t57 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L511, label %L510, !prof !1  ; stack extent probe
L510:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L511
L511:
  %scratch_s12756 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [arena.adb:459:7]
  ; VAR Socket : ptr
  %t7 = getelementptr i8, ptr %socket_s12757, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 16, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %socket_s12757, i64 0
  %t9 = add i32 0, 0
  %t12 = icmp sge i32 %t9, 0
  %t13 = icmp sle i32 %t9, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L513, label %L512, !prof !1
L512:
  br label %L514
L514:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L513:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; Reactor default
  store i32 %t9, ptr %t16
  %t17 = add i32 0, 0
  %t20 = icmp sge i32 %t17, 0
  %t21 = icmp sle i32 %t17, 2147483647
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L516, label %L515, !prof !1
L515:
  br label %L514  ; bound check
L516:
  %t23 = getelementptr i8, ptr %t8, i64 4  ; Slot default
  store i32 %t17, ptr %t23
  %t24 = add i32 0, 0
  %t27 = icmp sge i32 %t24, 0
  %t28 = icmp sle i32 %t24, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L518, label %L517, !prof !1
L517:
  br label %L514  ; bound check
L518:
  %t30 = getelementptr i8, ptr %t8, i64 8  ; Generation default
  store i32 %t24, ptr %t30
  %t31 = add i32 0, 0
  %t34 = icmp sge i32 %t31, 0
  %t35 = icmp sle i32 %t31, 2147483647
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L520, label %L519, !prof !1
L519:
  br label %L514  ; bound check
L520:
  %t37 = getelementptr i8, ptr %t8, i64 12  ; Stream default
  store i32 %t31, ptr %t37
  ; [arena.adb:461:7]
  ; FOR Id IN  ... LOOP
  ; -- storage for loop parameter Id
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Id.range.null = trunc i32 1 to i8
  %t41 = trunc i32 64 to i8
  %t42 = icmp sgt i32 1, 64
  br i1 %t42, label %L524, label %L521, !prof !5  ; -> loop.exit / loop.init
L521:
  store i8 %Id.range.null, ptr %id_s12758
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L522
L522:
  %t44 = load i8, ptr %id_s12758
  %ss.mark.entry.46 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.46, ptr %ss.mark.45
  ; [arena.adb:462:10]
  ; CALL Clear
  ; apply Clear (procedure)
  call void @sparrow__buffers__clear_s2642611327(ptr %scratch_s12756)
  ; [arena.adb:463:10]
  ; IF statement
  ; -- evaluate condition
  ; apply View (function)
  %t48 = load i8, ptr %id_s12758, !range !9
  %t51 = load i1, ptr @arena__world__view_s2611892990.elab  ; access-before-elaboration flag of View
  br i1 %t51, label %L527, label %L526, !prof !1
L526:
  br label %L528
L528:
  %t52 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t52)  ; subprogram body not yet elaborated
  unreachable
L527:
  %t54 = add i32 0, 0  ; static level
  %t55 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t54, ptr %t55 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock_shared(ptr @arena__world)
  %t56 = call ptr @__ada_master_current()
  store ptr %t56, ptr %t57
  br label %L530
L532:
  %t58 = load ptr, ptr %t57
  call void @__ada_master_unwind(ptr %t58)
  br label %L531
L530:
  %t59 = invoke i8 @arena__world__view_s2611892990(ptr @arena__world, i8 %t48, ptr %scratch_s12756, ptr %socket_s12757)
          to label %L534 unwind label %L533
L534:
  call void @__ada_prot_unlock_shared(ptr @arena__world)
  br label %L529
L533:
  %t60 = landingpad { ptr, i32 }
          cleanup
  br label %L532
L531:
  call void @__ada_prot_unlock_shared(ptr @arena__world)
  call void @__ada_reraise()
  unreachable
L529:
  %t61 = icmp ne i8 %t59, 0
  br i1 %t61, label %L535, label %L536  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L535:
  ; [arena.adb:464:13]
  ; CALL Send
  ; apply Send (procedure)
  ; apply Str_UTF8 (type conversion)
  ; apply Content (function)
  %t64 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %scratch_s12756)
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t72 = icmp sle i32 %a1.first, %a1.last
  %t73 = icmp slt i32 %a1.first, 1
  %t74 = icmp sgt i32 %a1.first, 2147483647
  %t75 = or i1 %t73, %t74  ; low bound outside index subtype
  %t76 = icmp slt i32 %a1.last, 1
  %t77 = icmp sgt i32 %a1.last, 2147483647
  %t78 = or i1 %t76, %t77  ; high bound outside index subtype
  %t79 = or i1 %t75, %t78
  %t80 = and i1 %t72, %t79  ; non-null dim bound outside index subtype
  br i1 %t80, label %L537, label %L538, !prof !0
L537:
  br label %L514  ; array bound outside target index subtype
L538:
  call void @sparrow__http__streams__send_s4037670866(ptr %socket_s12757, {ptr, ptr} %t64)
  br label %L525
L536:
  br label %L525
  ; -- END IF
L525:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.45
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L523
L523:
  %Id.at.last = icmp eq i8 %t44, %t41
  br i1 %Id.at.last, label %L524, label %L539  ; -> loop.exit / loop.inc
L539:
  %t83 = add nsw i8 %t44, 1
  store i8 %t83, ptr %id_s12758
  br label %L522
L524:
  %ss.mark.held.84 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.84)  ; secondary stack master left
  ret void
}

; Task spec: Ticker (entries registered at runtime)
@arena__ticker = global ptr null  ; package-level task object

; Task body: Ticker
define ptr @task_arena__ticker(ptr %__parent_frame, ptr %__self_tcb) personality ptr @__ada_personality {
entry:
  %t6 = alloca ptr
  %next_s12763 = alloca i64
  %scratch_s12764 = alloca [21 x i8], align 8  ; record type
  %t24 = alloca ptr
  %t27 = alloca [2 x i64]  ; open-entry list
  %t36 = alloca ptr
  %t58 = alloca i64  ; selective wait deadline
  %t76 = alloca [2 x i64]  ; open-entry list
  %t85 = alloca ptr
  %t106 = alloca ptr
  %t130 = alloca ptr
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L541, label %L540, !prof !1  ; stack extent probe
L540:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L541
L541:
  %t5 = call ptr @__ada_master_current()
  store ptr %t5, ptr %t6
  br label %L542
L544:
  %t7 = load ptr, ptr %t6
  call void @__ada_master_unwind(ptr %t7)
  br label %L543
L542:
  ; [arena.adb:475:7]
  ; VAR Next : i64
  ; [arena.adb:476:7]
  ; VAR Scratch : ptr
  %t8 = getelementptr i8, ptr %scratch_s12764, i64 0
  call void @llvm.memset.p0.i64(ptr %t8, i8 0, i64 21, i1 false)  ; cleared
  %t9 = getelementptr i8, ptr %scratch_s12764, i64 0
  %t10 = add i32 0, 0
  %t13 = icmp sge i32 %t10, 0
  %t14 = icmp sle i32 %t10, 2147483647
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L547, label %L546, !prof !1
L546:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  %t17 = inttoptr i64 %t16 to ptr
  store ptr %t17, ptr @__current_exception  ; bound check
  %t18 = load ptr, ptr @__pending_detail
  store ptr %t18, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L544
L547:
  %t19 = getelementptr i8, ptr %t9, i64 16  ; Length default
  store i32 %t10, ptr %t19
  %t21 = getelementptr i8, ptr %t9, i64 20  ; Overflowed default
  store i8 0, ptr %t21
  %t22 = getelementptr i8, ptr %t9, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t22  ; access default = null
  %__as_slot = getelementptr i8, ptr %__self_tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  store atomic i8 1, ptr %__as_slot release, align 1
  call void @__ada_task_signal(ptr %__self_tcb)
  %t23 = call ptr @__ada_master_current()
  store ptr %t23, ptr %t24
  br label %L549
L551:
  %t25 = load ptr, ptr %t24
  call void @__ada_master_unwind(ptr %t25)
  br label %L550
L549:
  %t26 = call ptr @llvm.stacksave.p0()
  store i64 1, ptr %t27  ; the list counts itself first
  %t28 = add i32 0, 0  ; entry index (simple entry)
  %t29 = sext i32 %t28 to i64
  %t30 = getelementptr i64, ptr %t27, i64 1
  store i64 %t29, ptr %t30
  invoke void @__ada_select_publish(ptr %__self_tcb, ptr %t27, i8 1, ptr null)
          to label %L554 unwind label %L552
L554:
  br label %L555
L555:
  ; accept alternative: Start
  %t31 = add i32 0, 0  ; entry index (simple entry)
  %t32 = sext i32 %t31 to i64
  %t33 = call ptr @__ada_accept_try(ptr %__self_tcb, i64 %t32)
  %t34 = icmp ne ptr %t33, null
  br i1 %t34, label %L557, label %L556
L557:
  %t35 = call ptr @__ada_master_current()
  store ptr %t35, ptr %t36
  br label %L559
L561:
  %t37 = load ptr, ptr %t36
  call void @__ada_master_unwind(ptr %t37)
  br label %L560
L559:
  call void @__ada_accept_complete(ptr %t33)
  br label %L558
L560:
  %t38 = call i64 @__ada_current_exception()
  %t38_ep = getelementptr i8, ptr %t33, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t38, ptr %t38_ep  ; bridge exception to caller
  %t39 = call ptr @__ada_message_export()
  %t39_mp = getelementptr i8, ptr %t33, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t39, ptr %t39_mp  ; and its message
  call void @__ada_accept_complete(ptr %t33)
  br label %L551  ; reraise into the enclosing frame
L558:
  br label %L553
L556:
  ; terminate alternative - park until consensus or call
  %t40 = call i8 @__ada_term_wait(ptr %__self_tcb)
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L564, label %L565
L564:
  call void @__ada_rt_lock()
  call void @__ada_task_complete(ptr %__self_tcb, i8 0)  ; completed (terminate)
  call void @__ada_rt_unlock()
  ret ptr null
L565:
  br label %L555
L563:
  %t42 = invoke i8 @__ada_select_block(ptr %__self_tcb, i64 9223372036854775807)
          to label %L566 unwind label %L552
L566:
  %t43 = getelementptr i8, ptr %__self_tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t44 = load atomic i8, ptr %t43 monotonic, align 1
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L548, label %L567, !prof !0
L567:
  br label %L555
L553:
  call void @llvm.stackrestore.p0(ptr %t26)
  ; [arena.adb:483:7]
  ; ASSIGN Next :=
  %t46 = invoke i64 @sparrow__os__monotonic_s2385909576()
          to label %L568 unwind label %L552
L568:
  %t48 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t49 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t50 = icmp sge i64 %t46, %t48
  %t51 = icmp sle i64 %t46, %t49
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L570, label %L569, !prof !1
L569:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  %t54 = inttoptr i64 %t53 to ptr
  store ptr %t54, ptr @__current_exception  ; bound check
  %t55 = load ptr, ptr @__pending_detail
  store ptr %t55, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L551
L570:
  store i64 %t46, ptr %next_s12763  ; assignment
  ; [arena.adb:484:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L571
  ; -- loop header (L571)
L571:
  br label %L572
  ; -- loop body (L572)
L572:
  %t57 = call ptr @llvm.stacksave.p0()
  store i64 9223372036854775807, ptr %t58
  %t59 = load i64, ptr %next_s12763
  %t60 = invoke i64 @sparrow__os__monotonic_s2385909576()
          to label %L576 unwind label %L552
L576:
  %t62 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t59, i64 %t60)
  %t63 = extractvalue {i64, i1} %t62, 0
  %t64 = extractvalue {i64, i1} %t62, 1
  br i1 %t64, label %L577, label %L578, !prof !0
L577:
  %t65 = ptrtoint ptr @__exc.constraint_error to i64
  %t66 = inttoptr i64 %t65 to ptr
  store ptr %t66, ptr @__current_exception  ; arithmetic overflow
  %t67 = load ptr, ptr @__pending_detail
  store ptr %t67, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L551
L578:
  %t68 = sitofp i64 %t63 to double
  %t69 = fmul double %t68, 0x3EE4F8B588E368F1
  %t70 = fmul double %t69, 1.0e6
  %t71 = call i64 @llvm.fptosi.sat.i64.f64(double %t70)
  %t72 = call i64 @__ada_deadline(i64 %t71)
  %t73 = load i64, ptr %t58
  %t74 = icmp slt i64 %t72, %t73
  %t75 = select i1 %t74, i64 %t72, i64 %t73
  store i64 %t75, ptr %t58
  store i64 1, ptr %t76  ; the list counts itself first
  %t77 = add i32 0, 1000  ; entry index (simple entry)
  %t78 = sext i32 %t77 to i64
  %t79 = getelementptr i64, ptr %t76, i64 1
  store i64 %t78, ptr %t79
  invoke void @__ada_select_publish(ptr %__self_tcb, ptr %t76, i8 0, ptr null)
          to label %L579 unwind label %L552
L579:
  br label %L580
L580:
  ; accept alternative: Stop
  %t80 = add i32 0, 1000  ; entry index (simple entry)
  %t81 = sext i32 %t80 to i64
  %t82 = call ptr @__ada_accept_try(ptr %__self_tcb, i64 %t81)
  %t83 = icmp ne ptr %t82, null
  br i1 %t83, label %L582, label %L581
L582:
  %t84 = call ptr @__ada_master_current()
  store ptr %t84, ptr %t85
  br label %L584
L586:
  %t86 = load ptr, ptr %t85
  call void @__ada_master_unwind(ptr %t86)
  br label %L585
L584:
  call void @__ada_accept_complete(ptr %t82)
  br label %L583
L585:
  %t87 = call i64 @__ada_current_exception()
  %t87_ep = getelementptr i8, ptr %t82, i64 40  ; Rendezvous_Record.EXCEPTION_IDENTITY
  store i64 %t87, ptr %t87_ep  ; bridge exception to caller
  %t88 = call ptr @__ada_message_export()
  %t88_mp = getelementptr i8, ptr %t82, i64 48  ; Rendezvous_Record.EXCEPTION_MESSAGE
  store ptr %t88, ptr %t88_mp  ; and its message
  call void @__ada_accept_complete(ptr %t82)
  br label %L551  ; reraise into the enclosing frame
L583:
  ; [arena.adb:487:13]
  ; EXIT (innermost loop)
  br label %L573  ; unconditional exit
L581:
  %t89 = load i64, ptr %t58
  %t90 = invoke i8 @__ada_select_block(ptr %__self_tcb, i64 %t89)
          to label %L589 unwind label %L552
L589:
  %t91 = getelementptr i8, ptr %__self_tcb, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t92 = load atomic i8, ptr %t91 monotonic, align 1
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L548, label %L590, !prof !0
L590:
  %t94 = icmp ne i8 %t90, 0
  br i1 %t94, label %L588, label %L580
L588:
  %t95 = invoke i8 @__ada_select_expire(ptr %__self_tcb)
          to label %L591 unwind label %L552
L591:
  %t96 = icmp ne i8 %t95, 0
  br i1 %t96, label %L575, label %L580
L575:
  ; [arena.adb:490:13]
  ; CALL Step
  ; apply Step (procedure)
  %t98 = load i1, ptr @arena__world__step_s2582602191.elab  ; access-before-elaboration flag of Step
  br i1 %t98, label %L593, label %L592, !prof !1
L592:
  %t99 = ptrtoint ptr @__exc.program_error to i64
  %t100 = inttoptr i64 %t99 to ptr
  store ptr %t100, ptr @__current_exception  ; subprogram body not yet elaborated
  %t101 = load ptr, ptr @__pending_detail
  store ptr %t101, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L551
L593:
  %t103 = add i32 0, 0  ; static level
  %t104 = getelementptr i8, ptr @arena__world, i64 44  ; Protected_Header.LEVEL
  store atomic i32 %t103, ptr %t104 monotonic, align 4  ; the level its bodies read
  call void @__ada_prot_lock(ptr @arena__world)
  %t105 = call ptr @__ada_master_current()
  store ptr %t105, ptr %t106
  br label %L595
L597:
  %t107 = load ptr, ptr %t106
  call void @__ada_master_unwind(ptr %t107)
  br label %L596
L595:
  invoke void @arena__world__step_s2582602191(ptr @arena__world, double 0x3FA0E5604189374B)
          to label %L599 unwind label %L598
L599:
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L594
L598:
  %t108 = landingpad { ptr, i32 }
          cleanup
  br label %L597
L596:
  call void @__ada_prot_unlock(ptr @arena__world)
  br label %L551  ; reraise into the enclosing frame
L594:
  ; [arena.adb:491:13]
  ; CALL Broadcast
  ; apply Broadcast (procedure)
  invoke void @arena__broadcast_s2642611327(ptr %scratch_s12764)
          to label %L600 unwind label %L552
L600:
  ; [arena.adb:492:13]
  ; ASSIGN Next :=
  %t110 = load i64, ptr %next_s12763
  %t113 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t110, i64 3300)
  %t114 = extractvalue {i64, i1} %t113, 0
  %t115 = extractvalue {i64, i1} %t113, 1
  br i1 %t115, label %L601, label %L602, !prof !0
L601:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  %t117 = inttoptr i64 %t116 to ptr
  store ptr %t117, ptr @__current_exception  ; arithmetic overflow
  %t118 = load ptr, ptr @__pending_detail
  store ptr %t118, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L551
L602:
  %t120 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t121 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t122 = icmp sge i64 %t114, %t120
  %t123 = icmp sle i64 %t114, %t121
  %t124 = and i1 %t122, %t123
  br i1 %t124, label %L604, label %L603, !prof !1
L603:
  %t125 = ptrtoint ptr @__exc.constraint_error to i64
  %t126 = inttoptr i64 %t125 to ptr
  store ptr %t126, ptr @__current_exception  ; bound check
  %t127 = load ptr, ptr @__pending_detail
  store ptr %t127, ptr @__reported_detail
  store ptr null, ptr @__pending_detail
  br label %L551
L604:
  store i64 %t114, ptr %next_s12763  ; assignment
  br label %L574
L574:
  call void @llvm.stackrestore.p0(ptr %t57)
  ; -- back to loop header
  br label %L571
  ; -- END LOOP (L573)
L573:
  br label %L548
L552:
  %t128 = landingpad { ptr, i32 }
          cleanup
  br label %L551
L550:
  br label %L548
L548:
  call void @__ada_rt_lock()
  call void @__ada_task_complete(ptr %__self_tcb, i8 0)
  call void @__ada_rt_unlock()
  %t129 = call ptr @__ada_master_current()
  store ptr %t129, ptr %t130
  br label %L605
L607:
  %t131 = load ptr, ptr %t130
  call void @__ada_master_unwind(ptr %t131)
  br label %L606
L605:
  br label %L609
L606:
  br label %L609
L609:
  ret ptr null
L543:
  %__as_slot.h = getelementptr i8, ptr %__self_tcb, i64 57  ; Task_Control_Block.ACTIVATION_STATE
  %__as_cur = load atomic i8, ptr %__as_slot.h acquire, align 1
  %__as_unset = icmp eq i8 %__as_cur, 0
  %__as_new = select i1 %__as_unset, i8 2, i8 %__as_cur
  store atomic i8 %__as_new, ptr %__as_slot.h release, align 1
  call void @__ada_task_signal(ptr %__self_tcb)
  ret ptr null
}


; ============================================================
; PROCEDURE Start
  ; [arena.adb:497:4]
; ============================================================
define void @arena__start_s3825267641() {
entry:
  ; [arena.adb:498:7]
  ; CALL Start
  ; apply Start (symbol)
  ; Entry call: Start
  %t5 = load ptr, ptr @arena__ticker
  %t6 = call ptr @llvm.stacksave.p0()
  %t7 = inttoptr i64 0 to ptr  ; no parameters
  %t8 = add i32 0, 0  ; entry index (simple entry)
  %t9 = sext i32 %t8 to i64
  %t10 = add i64 0, 9223372036854775807  ; no deadline
  %t11 = call i8 @__ada_entry_call(ptr %t5, i64 %t9, ptr %t7, i64 %t10)
  %t12 = load ptr, ptr @__self_task
  %t13 = icmp ne ptr %t12, null
  br i1 %t13, label %L613, label %L612
L613:
  %t14 = getelementptr i8, ptr %t12, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t15 = load atomic i8, ptr %t14 monotonic, align 1
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L614, label %L612, !prof !0
L614:
  br label %L615
L615:
  %t17 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t17)  ; an aborted task completes here, unwinding to its body
  unreachable
L612:
  call void @llvm.stackrestore.p0(ptr %t6)
  ret void
}


; ============================================================
; PROCEDURE Stop
  ; [arena.adb:501:4]
; ============================================================
define void @arena__stop_s3825267641() {
entry:
  ; [arena.adb:502:7]
  ; CALL Stop
  ; apply Stop (symbol)
  ; Entry call: Stop
  %t5 = load ptr, ptr @arena__ticker
  %t6 = call ptr @llvm.stacksave.p0()
  %t7 = inttoptr i64 0 to ptr  ; no parameters
  %t8 = add i32 0, 1000  ; entry index (simple entry)
  %t9 = sext i32 %t8 to i64
  %t10 = add i64 0, 9223372036854775807  ; no deadline
  %t11 = call i8 @__ada_entry_call(ptr %t5, i64 %t9, ptr %t7, i64 %t10)
  %t12 = load ptr, ptr @__self_task
  %t13 = icmp ne ptr %t12, null
  br i1 %t13, label %L619, label %L618
L619:
  %t14 = getelementptr i8, ptr %t12, i64 61  ; Task_Control_Block.ABORT_PENDING
  %t15 = load atomic i8, ptr %t14 monotonic, align 1
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L620, label %L618, !prof !0
L620:
  br label %L621
L621:
  %t17 = ptrtoint ptr @__exc.abort to i64
  call void @__ada_raise(i64 %t17)  ; an aborted task completes here, unwinding to its body
  unreachable
L618:
  call void @llvm.stackrestore.p0(ptr %t6)
  ret void
}


; Package body elaboration
define void @arena___elab() {
entry:
  %t279 = alloca i64  ; element index
  %t290 = alloca [32 x i8]  ; array aggregate
  %t354 = alloca i64  ; element index
  ; elaborate Bot_Names
  %t6 = getelementptr i8, ptr @arena__bot_names, i64 0
  %t7 = getelementptr [8 x i8], ptr @.str14, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd15, 1
  %t14 = icmp sle i32 1, 8
  %t15 = icmp slt i32 1, 1
  %t16 = icmp sgt i32 8, 2147483647
  %t17 = or i1 %t15, %t16  ; component bounds vs index subtype
  %t18 = and i1 %t14, %t17
  br i1 %t18, label %L624, label %L625, !prof !0
L624:
  br label %L626
L626:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; aggregate component bounds exceed the component index subtype
  unreachable
L625:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp ne i32 %a1.first, 1
  %t26 = icmp ne i32 %a1.last, 8
  %t27 = or i1 %t25, %t26
  br i1 %t27, label %L627, label %L628, !prof !0
L627:
  br label %L626  ; aggregate component bounds do not equal component subtype
L628:
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t29 = getelementptr i8, ptr %t6, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %a.data, i64 8, i1 false)
  %t30 = getelementptr [8 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd16, 1
  %t37 = icmp sle i32 1, 8
  %t38 = icmp slt i32 1, 1
  %t39 = icmp sgt i32 8, 2147483647
  %t40 = or i1 %t38, %t39  ; component bounds vs index subtype
  %t41 = and i1 %t37, %t40
  br i1 %t41, label %L629, label %L630, !prof !0
L629:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L630:
  %a.bounds.42 = extractvalue {ptr, ptr} %fat.32, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = icmp ne i32 %a1.first.44, 1
  %t48 = icmp ne i32 %a1.last.46, 8
  %t49 = or i1 %t47, %t48
  br i1 %t49, label %L631, label %L632, !prof !0
L631:
  br label %L626  ; aggregate component bounds do not equal component subtype
L632:
  %a.data.50 = extractvalue {ptr, ptr} %fat.32, 0
  %t51 = getelementptr i8, ptr %t6, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.50, i64 8, i1 false)
  %t52 = getelementptr [8 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd17, 1
  %t59 = icmp sle i32 1, 8
  %t60 = icmp slt i32 1, 1
  %t61 = icmp sgt i32 8, 2147483647
  %t62 = or i1 %t60, %t61  ; component bounds vs index subtype
  %t63 = and i1 %t59, %t62
  br i1 %t63, label %L633, label %L634, !prof !0
L633:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L634:
  %a.bounds.64 = extractvalue {ptr, ptr} %fat.54, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  %a1.first.66 = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  %a1.last.68 = load i32, ptr %a1.last.addr.67
  %t69 = icmp ne i32 %a1.first.66, 1
  %t70 = icmp ne i32 %a1.last.68, 8
  %t71 = or i1 %t69, %t70
  br i1 %t71, label %L635, label %L636, !prof !0
L635:
  br label %L626  ; aggregate component bounds do not equal component subtype
L636:
  %a.data.72 = extractvalue {ptr, ptr} %fat.54, 0
  %t73 = getelementptr i8, ptr %t6, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t73, ptr %a.data.72, i64 8, i1 false)
  %t74 = getelementptr [8 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.75 = insertvalue {ptr, ptr} undef, ptr %t74, 0
  %fat.76 = insertvalue {ptr, ptr} %fat.data.75, ptr @.bnd18, 1
  %t81 = icmp sle i32 1, 8
  %t82 = icmp slt i32 1, 1
  %t83 = icmp sgt i32 8, 2147483647
  %t84 = or i1 %t82, %t83  ; component bounds vs index subtype
  %t85 = and i1 %t81, %t84
  br i1 %t85, label %L637, label %L638, !prof !0
L637:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L638:
  %a.bounds.86 = extractvalue {ptr, ptr} %fat.76, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = icmp ne i32 %a1.first.88, 1
  %t92 = icmp ne i32 %a1.last.90, 8
  %t93 = or i1 %t91, %t92
  br i1 %t93, label %L639, label %L640, !prof !0
L639:
  br label %L626  ; aggregate component bounds do not equal component subtype
L640:
  %a.data.94 = extractvalue {ptr, ptr} %fat.76, 0
  %t95 = getelementptr i8, ptr %t6, i64 24
  call void @llvm.memcpy.p0.p0.i64(ptr %t95, ptr %a.data.94, i64 8, i1 false)
  %t96 = getelementptr [8 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.97 = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat.98 = insertvalue {ptr, ptr} %fat.data.97, ptr @.bnd19, 1
  %t103 = icmp sle i32 1, 8
  %t104 = icmp slt i32 1, 1
  %t105 = icmp sgt i32 8, 2147483647
  %t106 = or i1 %t104, %t105  ; component bounds vs index subtype
  %t107 = and i1 %t103, %t106
  br i1 %t107, label %L641, label %L642, !prof !0
L641:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L642:
  %a.bounds.108 = extractvalue {ptr, ptr} %fat.98, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = icmp ne i32 %a1.first.110, 1
  %t114 = icmp ne i32 %a1.last.112, 8
  %t115 = or i1 %t113, %t114
  br i1 %t115, label %L643, label %L644, !prof !0
L643:
  br label %L626  ; aggregate component bounds do not equal component subtype
L644:
  %a.data.116 = extractvalue {ptr, ptr} %fat.98, 0
  %t117 = getelementptr i8, ptr %t6, i64 32
  call void @llvm.memcpy.p0.p0.i64(ptr %t117, ptr %a.data.116, i64 8, i1 false)
  %t118 = getelementptr [8 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.119 = insertvalue {ptr, ptr} undef, ptr %t118, 0
  %fat.120 = insertvalue {ptr, ptr} %fat.data.119, ptr @.bnd20, 1
  %t125 = icmp sle i32 1, 8
  %t126 = icmp slt i32 1, 1
  %t127 = icmp sgt i32 8, 2147483647
  %t128 = or i1 %t126, %t127  ; component bounds vs index subtype
  %t129 = and i1 %t125, %t128
  br i1 %t129, label %L645, label %L646, !prof !0
L645:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L646:
  %a.bounds.130 = extractvalue {ptr, ptr} %fat.120, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = icmp ne i32 %a1.first.132, 1
  %t136 = icmp ne i32 %a1.last.134, 8
  %t137 = or i1 %t135, %t136
  br i1 %t137, label %L647, label %L648, !prof !0
L647:
  br label %L626  ; aggregate component bounds do not equal component subtype
L648:
  %a.data.138 = extractvalue {ptr, ptr} %fat.120, 0
  %t139 = getelementptr i8, ptr %t6, i64 40
  call void @llvm.memcpy.p0.p0.i64(ptr %t139, ptr %a.data.138, i64 8, i1 false)
  %t140 = getelementptr [8 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr @.bnd21, 1
  %t147 = icmp sle i32 1, 8
  %t148 = icmp slt i32 1, 1
  %t149 = icmp sgt i32 8, 2147483647
  %t150 = or i1 %t148, %t149  ; component bounds vs index subtype
  %t151 = and i1 %t147, %t150
  br i1 %t151, label %L649, label %L650, !prof !0
L649:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L650:
  %a.bounds.152 = extractvalue {ptr, ptr} %fat.142, 1
  %a1.first.addr.153 = getelementptr inbounds i32, ptr %a.bounds.152, i32 0
  %a1.first.154 = load i32, ptr %a1.first.addr.153
  %a1.last.addr.155 = getelementptr inbounds i32, ptr %a.bounds.152, i32 1
  %a1.last.156 = load i32, ptr %a1.last.addr.155
  %t157 = icmp ne i32 %a1.first.154, 1
  %t158 = icmp ne i32 %a1.last.156, 8
  %t159 = or i1 %t157, %t158
  br i1 %t159, label %L651, label %L652, !prof !0
L651:
  br label %L626  ; aggregate component bounds do not equal component subtype
L652:
  %a.data.160 = extractvalue {ptr, ptr} %fat.142, 0
  %t161 = getelementptr i8, ptr %t6, i64 48
  call void @llvm.memcpy.p0.p0.i64(ptr %t161, ptr %a.data.160, i64 8, i1 false)
  %t162 = getelementptr [8 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.163 = insertvalue {ptr, ptr} undef, ptr %t162, 0
  %fat.164 = insertvalue {ptr, ptr} %fat.data.163, ptr @.bnd22, 1
  %t169 = icmp sle i32 1, 8
  %t170 = icmp slt i32 1, 1
  %t171 = icmp sgt i32 8, 2147483647
  %t172 = or i1 %t170, %t171  ; component bounds vs index subtype
  %t173 = and i1 %t169, %t172
  br i1 %t173, label %L653, label %L654, !prof !0
L653:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L654:
  %a.bounds.174 = extractvalue {ptr, ptr} %fat.164, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %t179 = icmp ne i32 %a1.first.176, 1
  %t180 = icmp ne i32 %a1.last.178, 8
  %t181 = or i1 %t179, %t180
  br i1 %t181, label %L655, label %L656, !prof !0
L655:
  br label %L626  ; aggregate component bounds do not equal component subtype
L656:
  %a.data.182 = extractvalue {ptr, ptr} %fat.164, 0
  %t183 = getelementptr i8, ptr %t6, i64 56
  call void @llvm.memcpy.p0.p0.i64(ptr %t183, ptr %a.data.182, i64 8, i1 false)
  %t184 = getelementptr [8 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.185 = insertvalue {ptr, ptr} undef, ptr %t184, 0
  %fat.186 = insertvalue {ptr, ptr} %fat.data.185, ptr @.bnd23, 1
  %t191 = icmp sle i32 1, 8
  %t192 = icmp slt i32 1, 1
  %t193 = icmp sgt i32 8, 2147483647
  %t194 = or i1 %t192, %t193  ; component bounds vs index subtype
  %t195 = and i1 %t191, %t194
  br i1 %t195, label %L657, label %L658, !prof !0
L657:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L658:
  %a.bounds.196 = extractvalue {ptr, ptr} %fat.186, 1
  %a1.first.addr.197 = getelementptr inbounds i32, ptr %a.bounds.196, i32 0
  %a1.first.198 = load i32, ptr %a1.first.addr.197
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.196, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t201 = icmp ne i32 %a1.first.198, 1
  %t202 = icmp ne i32 %a1.last.200, 8
  %t203 = or i1 %t201, %t202
  br i1 %t203, label %L659, label %L660, !prof !0
L659:
  br label %L626  ; aggregate component bounds do not equal component subtype
L660:
  %a.data.204 = extractvalue {ptr, ptr} %fat.186, 0
  %t205 = getelementptr i8, ptr %t6, i64 64
  call void @llvm.memcpy.p0.p0.i64(ptr %t205, ptr %a.data.204, i64 8, i1 false)
  %t206 = getelementptr [8 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr @.bnd24, 1
  %t213 = icmp sle i32 1, 8
  %t214 = icmp slt i32 1, 1
  %t215 = icmp sgt i32 8, 2147483647
  %t216 = or i1 %t214, %t215  ; component bounds vs index subtype
  %t217 = and i1 %t213, %t216
  br i1 %t217, label %L661, label %L662, !prof !0
L661:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L662:
  %a.bounds.218 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = icmp ne i32 %a1.first.220, 1
  %t224 = icmp ne i32 %a1.last.222, 8
  %t225 = or i1 %t223, %t224
  br i1 %t225, label %L663, label %L664, !prof !0
L663:
  br label %L626  ; aggregate component bounds do not equal component subtype
L664:
  %a.data.226 = extractvalue {ptr, ptr} %fat.208, 0
  %t227 = getelementptr i8, ptr %t6, i64 72
  call void @llvm.memcpy.p0.p0.i64(ptr %t227, ptr %a.data.226, i64 8, i1 false)
  %t228 = getelementptr [8 x i8], ptr @.str24, i64 0, i64 0
  %fat.data.229 = insertvalue {ptr, ptr} undef, ptr %t228, 0
  %fat.230 = insertvalue {ptr, ptr} %fat.data.229, ptr @.bnd25, 1
  %t235 = icmp sle i32 1, 8
  %t236 = icmp slt i32 1, 1
  %t237 = icmp sgt i32 8, 2147483647
  %t238 = or i1 %t236, %t237  ; component bounds vs index subtype
  %t239 = and i1 %t235, %t238
  br i1 %t239, label %L665, label %L666, !prof !0
L665:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L666:
  %a.bounds.240 = extractvalue {ptr, ptr} %fat.230, 1
  %a1.first.addr.241 = getelementptr inbounds i32, ptr %a.bounds.240, i32 0
  %a1.first.242 = load i32, ptr %a1.first.addr.241
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.240, i32 1
  %a1.last.244 = load i32, ptr %a1.last.addr.243
  %t245 = icmp ne i32 %a1.first.242, 1
  %t246 = icmp ne i32 %a1.last.244, 8
  %t247 = or i1 %t245, %t246
  br i1 %t247, label %L667, label %L668, !prof !0
L667:
  br label %L626  ; aggregate component bounds do not equal component subtype
L668:
  %a.data.248 = extractvalue {ptr, ptr} %fat.230, 0
  %t249 = getelementptr i8, ptr %t6, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t249, ptr %a.data.248, i64 8, i1 false)
  %t250 = getelementptr [8 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.251 = insertvalue {ptr, ptr} undef, ptr %t250, 0
  %fat.252 = insertvalue {ptr, ptr} %fat.data.251, ptr @.bnd26, 1
  %t257 = icmp sle i32 1, 8
  %t258 = icmp slt i32 1, 1
  %t259 = icmp sgt i32 8, 2147483647
  %t260 = or i1 %t258, %t259  ; component bounds vs index subtype
  %t261 = and i1 %t257, %t260
  br i1 %t261, label %L669, label %L670, !prof !0
L669:
  br label %L626  ; aggregate component bounds exceed the component index subtype
L670:
  %a.bounds.262 = extractvalue {ptr, ptr} %fat.252, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t267 = icmp ne i32 %a1.first.264, 1
  %t268 = icmp ne i32 %a1.last.266, 8
  %t269 = or i1 %t267, %t268
  br i1 %t269, label %L671, label %L672, !prof !0
L671:
  br label %L626  ; aggregate component bounds do not equal component subtype
L672:
  %a.data.270 = extractvalue {ptr, ptr} %fat.252, 0
  %t271 = getelementptr i8, ptr %t6, i64 88
  call void @llvm.memcpy.p0.p0.i64(ptr %t271, ptr %a.data.270, i64 8, i1 false)
  ; elaborate World
  %t272 = getelementptr i8, ptr @arena__world, i64 0
  call void @__ada_prot_init(ptr %t272, ptr null, ptr null)
  %t274 = getelementptr i8, ptr %t272, i64 20408  ; Ready default
  store i8 0, ptr %t274
  %t277 = getelementptr i8, ptr %t272, i64 48  ; Blobs
  %t281 = icmp uge i64 0, 76
  br i1 %t281, label %L676, label %L673, !prof !5  ; -> loop.exit / loop.init
L673:
  store i64 0, ptr %t279
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L674
L674:
  %t283 = load i64, ptr %t279
  %t284 = mul i64 %t283, 110
  %t285 = getelementptr i8, ptr %t277, i64 %t284
  %t287 = getelementptr i8, ptr %t285, i64 0  ; Active default
  store i8 0, ptr %t287
  %t289 = getelementptr i8, ptr %t285, i64 1  ; Alive default
  store i8 0, ptr %t289
  call void @llvm.memset.p0.i64(ptr %t290, i8 32, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t293 = icmp ne i32 1, 1
  br i1 %t293, label %L677, label %L678, !prof !0
L677:
  br label %L626  ; record component array default does not slide
L678:
  %t294 = getelementptr i8, ptr %t285, i64 2  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t294, ptr %t290, i64 32, i1 false)  ; Name default memcpy
  %t295 = add i32 0, 0
  %t298 = icmp sge i32 %t295, 0
  %t299 = icmp sle i32 %t295, 2147483647
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L680, label %L679, !prof !1
L679:
  br label %L626  ; bound check
L680:
  %t301 = getelementptr i8, ptr %t285, i64 34  ; Name_Length default
  store i32 %t295, ptr %t301
  %t302 = add i32 0, 0
  %t305 = icmp sge i32 %t302, 0
  %t306 = icmp sle i32 %t302, 2147483647
  %t307 = and i1 %t305, %t306
  br i1 %t307, label %L682, label %L681, !prof !1
L681:
  br label %L626  ; bound check
L682:
  %t308 = getelementptr i8, ptr %t285, i64 38  ; Hue default
  store i32 %t302, ptr %t308
  %t310 = getelementptr i8, ptr %t285, i64 42  ; X default
  store double 0x0000000000000000, ptr %t310
  %t312 = getelementptr i8, ptr %t285, i64 50  ; Y default
  store double 0x0000000000000000, ptr %t312
  %t314 = getelementptr i8, ptr %t285, i64 58  ; Mass default
  store double 0x4024000000000000, ptr %t314
  %t316 = getelementptr i8, ptr %t285, i64 66  ; Aim_X default
  store double 0x0000000000000000, ptr %t316
  %t318 = getelementptr i8, ptr %t285, i64 74  ; Aim_Y default
  store double 0x0000000000000000, ptr %t318
  %t320 = getelementptr i8, ptr %t285, i64 82  ; Socket default
  call void @llvm.memcpy.p0.p0.i64(ptr %t320, ptr @sparrow__http__no_connection, i64 16, i1 false)  ; Socket default memcpy
  %t322 = add i64 0, -4503599627370495  ; fixed bound (-4.5036e+10/small)
  %t323 = add i64 0, 4503599627370495  ; fixed bound (4.5036e+10/small)
  %t324 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t325 = fdiv double 0x0000000000000000, %t324  ; value/ SMALL
  %t326 = call double @llvm.round.f64(double %t325)
  %t327 = fcmp oge double %t326, 0xC3E0000000000000
  %t328 = fcmp olt double %t326, 0x43E0000000000000
  %t329 = and i1 %t327, %t328
  br i1 %t329, label %L684, label %L683, !prof !1
L683:
  br label %L626  ; real value outside fixed representation
L684:
  %t330 = fptosi double %t326 to i64
  %t331 = icmp sge i64 %t330, %t322
  %t332 = icmp sle i64 %t330, %t323
  %t333 = and i1 %t331, %t332
  br i1 %t333, label %L686, label %L685, !prof !1
L685:
  br label %L626  ; bound check
L686:
  %t334 = getelementptr i8, ptr %t285, i64 98  ; Seen default
  %t335 = fadd double 0.0, 0x3EE4F8B588E368F1  ; SMALL=1e-05
  %t336 = fdiv double 0x0000000000000000, %t335  ; value/ SMALL
  %t338 = call double @llvm.round.f64(double %t336)
  %t337 = fptosi double %t338 to i64
  store i64 %t337, ptr %t334
  %t339 = add i32 0, 0
  %t342 = icmp sge i32 %t339, 0
  %t343 = icmp sle i32 %t339, 2147483647
  %t344 = and i1 %t342, %t343
  br i1 %t344, label %L688, label %L687, !prof !1
L687:
  br label %L626  ; bound check
L688:
  %t345 = getelementptr i8, ptr %t285, i64 106  ; Eaten_By default
  store i32 %t339, ptr %t345
  br label %L675
L675:
  %t348 = add nuw i64 %t283, 1
  store i64 %t348, ptr %t279
  %t349 = icmp ult i64 %t348, 76
  br i1 %t349, label %L674, label %L676
L676:
  %t352 = getelementptr i8, ptr %t272, i64 8408  ; Pellets
  %t356 = icmp uge i64 0, 600
  br i1 %t356, label %L692, label %L689, !prof !5  ; -> loop.exit / loop.init
L689:
  store i64 0, ptr %t354
  %iteration.mark.357 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L690
L690:
  %t358 = load i64, ptr %t354
  %t359 = mul i64 %t358, 20
  %t360 = getelementptr i8, ptr %t352, i64 %t359
  %t362 = getelementptr i8, ptr %t360, i64 0  ; X default
  store double 0x0000000000000000, ptr %t362
  %t364 = getelementptr i8, ptr %t360, i64 8  ; Y default
  store double 0x0000000000000000, ptr %t364
  %t365 = add i32 0, 0
  %t368 = icmp sge i32 %t365, 0
  %t369 = icmp sle i32 %t365, 2147483647
  %t370 = and i1 %t368, %t369
  br i1 %t370, label %L694, label %L693, !prof !1
L693:
  br label %L626  ; bound check
L694:
  %t371 = getelementptr i8, ptr %t360, i64 16  ; Hue default
  store i32 %t365, ptr %t371
  br label %L691
L691:
  %t372 = add nuw i64 %t358, 1
  store i64 %t372, ptr %t354
  %t373 = icmp ult i64 %t372, 600
  br i1 %t373, label %L690, label %L692
L692:
  store i1 true, ptr @arena__world__add_s3253801521.elab  ; Add body elaborated
  store i1 true, ptr @arena__world__steer_s2377521312.elab  ; Steer body elaborated
  store i1 true, ptr @arena__world__respawn_s3100738348.elab  ; Respawn body elaborated
  store i1 true, ptr @arena__world__remove_s3100738348.elab  ; Remove body elaborated
  store i1 true, ptr @arena__world__step_s2582602191.elab  ; Step body elaborated
  store i1 true, ptr @arena__world__view_s2611892990.elab  ; View body elaborated
  store i1 true, ptr @arena__join_s3253801521.elab  ; Join body elaborated
  store i1 true, ptr @arena__steer_s2377521312.elab  ; Steer body elaborated
  store i1 true, ptr @arena__respawn_s3100738348.elab  ; Respawn body elaborated
  store i1 true, ptr @arena__leave_s3100738348.elab  ; Leave body elaborated
  store i1 true, ptr @arena__start_s3825267641.elab  ; Start body elaborated
  store i1 true, ptr @arena__stop_s3825267641.elab  ; Stop body elaborated
  %t375 = call ptr @__ada_task_start(ptr @task_arena__ticker, ptr null, ptr null, ptr @__task_name.1, i64 0, ptr @arena__ticker)
  store ptr %t375, ptr @arena__ticker
  store i1 true, ptr @arena.elab  ; Arena body elaborated
  ret void
}

declare double @sqrt(double)
declare double @pow(double, double)

; String constants
@arena.elab = linkonce_odr global i1 false
@arena__join_s3253801521.elab = linkonce_odr global i1 false
@arena__steer_s2377521312.elab = linkonce_odr global i1 false
@arena__respawn_s3100738348.elab = linkonce_odr global i1 false
@arena__leave_s3100738348.elab = linkonce_odr global i1 false
@arena__start_s3825267641.elab = linkonce_odr global i1 false
@arena__stop_s3825267641.elab = linkonce_odr global i1 false
@arena__random_s3647675302.elab = linkonce_odr global i1 false
@arena__reset_s2626388080.elab = linkonce_odr global i1 false
@arena__random_s2393640751.elab = linkonce_odr global i1 false
@arena__random_hue_s2162345698.elab = linkonce_odr global i1 false
@arena__radius_s2973613743.elab = linkonce_odr global i1 false
@arena__speed_s2973613743.elab = linkonce_odr global i1 false
@arena__distance_s2202744007.elab = linkonce_odr global i1 false
@arena__clamp_s2973613743.elab = linkonce_odr global i1 false
@arena__view_half_s2973613743.elab = linkonce_odr global i1 false
@arena__rounded_s3490727036.elab = linkonce_odr global i1 false
@arena__world__add_s3253801521.elab = linkonce_odr global i1 false
@arena__world__steer_s2377521312.elab = linkonce_odr global i1 false
@arena__world__respawn_s3100738348.elab = linkonce_odr global i1 false
@arena__world__remove_s3100738348.elab = linkonce_odr global i1 false
@arena__world__view_s2611892990.elab = linkonce_odr global i1 false
@arena__world__step_s2582602191.elab = linkonce_odr global i1 false
@arena__world__place_s3092386869.elab = linkonce_odr global i1 false
@arena__world__spawn_s3635550644.elab = linkonce_odr global i1 false
@arena__world__prepare_s3825267641.elab = linkonce_odr global i1 false
@arena__world__player_of_s3523142677.elab = linkonce_odr global i1 false
@arena__world__think_s3635550644.elab = linkonce_odr global i1 false
@arena__world__move_s3833774144.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@__rt_cbnd_1 = internal global i64 zeroinitializer
@name_of_s12733.elab = linkonce_odr global i1 false
@in_view_s12735.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"you", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [2 x i8] c"id", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [1 x i8] c"x", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [1 x i8] c"y", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [1 x i8] c"r", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [4 x i8] c"mass", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [5 x i8] c"alive", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [8 x i8] c"eaten_by", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"size", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [5 x i8] c"blobs", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [7 x i8] c"pellets", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [3 x i8] c"top", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@arena__broadcast_s2642611327.elab = linkonce_odr global i1 false
@arena__ticker.elab = linkonce_odr global i1 false
@.str14 = private unnamed_addr constant [8 x i8] c"Gloop   ", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [8 x i8] c"Mochi   ", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [8 x i8] c"Blorb   ", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [8 x i8] c"Pudding ", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [8 x i8] c"Wobble  ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [8 x i8] c"Nugget  ", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [8 x i8] c"Bean    ", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [8 x i8] c"Dumpling", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [8 x i8] c"Jelly   ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [8 x i8] c"Tofu    ", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str24 = private unnamed_addr constant [8 x i8] c"Squish  ", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [8 x i8] c"Bubbles ", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@__task_name.1 = private unnamed_addr constant [13 x i8] c"arena.ticker\00"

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
define linkonce_odr i64 @interfaces__shift_left_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s166 = alloca i64
  %amount_s167 = alloca i32
  store i64 %p0, ptr %value_s166
  store i32 %p1, ptr %amount_s167
  ; [turboada-runtime-legacy.ada:77:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:77:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s167
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L808, label %L809  ; IF expression condition
L808:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L810
L810:
  br label %L807
L809:
  %t12 = load i64, ptr %value_s166
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s167
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L812, label %L811, !prof !0
L812:
  br label %L813
L813:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L811:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = mul i64 %t12, %t22
  br label %L814
L814:
  br label %L807
L807:
  %t25 = phi i64 [ %t11, %L810 ], [ %t24, %L814 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
define linkonce_odr i64 @interfaces__shift_right_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s168 = alloca i64
  %amount_s169 = alloca i32
  store i64 %p0, ptr %value_s168
  store i32 %p1, ptr %amount_s169
  ; [turboada-runtime-legacy.ada:79:6]
  ; RETURN from Shift_Right
  ; [turboada-runtime-legacy.ada:79:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s169
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L818, label %L819  ; IF expression condition
L818:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L820
L820:
  br label %L817
L819:
  %t12 = load i64, ptr %value_s168
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s169
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L822, label %L821, !prof !0
L822:
  br label %L823
L823:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L821:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = icmp eq i64 %t22, 0
  br i1 %t24, label %L824, label %L825, !prof !0
L824:
  br label %L823  ; division by zero
L825:
  %t23 = udiv i64 %t12, %t22
  br label %L826
L826:
  br label %L817
L817:
  %t25 = phi i64 [ %t11, %L820 ], [ %t23, %L826 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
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
  br i1 %stack.fits, label %L1240, label %L1239, !prof !1  ; stack extent probe
L1239:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1240
L1240:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1242, label %L1241, !prof !1
L1241:
  br label %L1243
L1243:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1242:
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
; Implicit equality for type Connection_Id
define internal i1 @_ada_eq_Connection_Id_459(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 16)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

@sparrow__http__no_connection = external global [16 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
!7 = !{i8 1, i8 77}
!8 = !{i8 65, i8 77}
!9 = !{i8 1, i8 65}
!10 = !{i8 0, i8 3}
