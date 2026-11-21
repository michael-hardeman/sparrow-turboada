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
declare i32 @pthread_join (ptr, ptr)
declare i32 @pthread_mutex_init (ptr, ptr)
declare i32 @pthread_mutex_lock (ptr)
declare i32 @pthread_mutex_trylock (ptr)
declare i32 @pthread_mutex_unlock (ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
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
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
define linkonce_odr void @__ada_rt_thread_join(ptr %tid) {
  %_j = call i32 @pthread_join(ptr %tid, ptr null)
  ret void
}
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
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
define linkonce_odr void @__ada_tasking_init() {
  %_m = call i32 @pthread_mutex_init(ptr @__rv_mutex, ptr null)
  %wide = call i64 @sysconf(i32 84)  ; _SC_NPROCESSORS_ONLN
  %cores = trunc i64 %wide to i32
  %counted = icmp sgt i32 %cores, 0
  %online = select i1 %counted, i32 %cores, i32 0
  store atomic i32 %online, ptr @__ada_spin_cores monotonic, align 4
  ret void
}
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

define linkonce_odr void @__ada_join_all() {
entry:
  call void @__ada_rt_lock()
  store i8 1, ptr @__master_done  ; the terminate alternatives may die
  %all = load atomic ptr, ptr @__all_tasks acquire, align 8
  br label %tell
tell:
  %each = phi ptr [ %all, %entry ], [ %after, %told ]
  %none = icmp eq ptr %each, null
  br i1 %none, label %unlock, label %told
told:
  call void @__ada_task_signal(ptr %each)
  %eap = getelementptr i8, ptr %each, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %after = load ptr, ptr %eap
  br label %tell
unlock:
  call void @__ada_rt_unlock()
  br label %loop
loop:
  call void @__ada_rt_lock()
  br label %pop
pop:
  %tcb = load atomic ptr, ptr @__all_tasks acquire, align 8
  %done = icmp eq ptr %tcb, null
  br i1 %done, label %exit, label %take
take:
  %next_p = getelementptr i8, ptr %tcb, i64 96  ; Task_Control_Block.ALL_TASKS_NEXT
  %next = load ptr, ptr %next_p
  %swap = cmpxchg ptr @__all_tasks, ptr %tcb, ptr %next acq_rel monotonic
  %won = extractvalue { ptr, i1 } %swap, 1
  br i1 %won, label %claim, label %pop  ; lost only to a fresh push
claim:
  %tid_slot = getelementptr i8, ptr %tcb, i64 16  ; Task_Control_Block.THREAD_IDENTIFIER
  %tid = load ptr, ptr %tid_slot
  store ptr null, ptr %tid_slot  ; claimed
  call void @__ada_rt_unlock()
  %unact = icmp eq ptr %tid, null
  br i1 %unact, label %loop, label %joinit
joinit:
  %_thall = atomicrmw sub ptr @__ada_task_threads, i32 1 monotonic
  call void @__ada_rt_thread_join(ptr %tid)
  br label %loop
exit:
  call void @__ada_rt_unlock()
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

; ---- EXTENSION_COMMAND_LINE: argc/argv captured by main ----
@__ada_argc_value = linkonce_odr global i32 0
@__ada_argv_value = linkonce_odr global ptr null

; Exception identity globals
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__servers__start_error = linkonce_odr constant [33 x i8] c"SPARROW.HTTP.SERVERS.START_ERROR\00"



; External Ada subprogram declarations
declare void @bookmark_api__set_secret_s2428157781({ptr, ptr})
declare {ptr, ptr} @bookmark_api__demo_token_s2392387959({ptr, ptr})
declare void @bookmark_api__open_connection_s2335419486(i16)
declare void @bookmark_api__close_connection_s2335419486(i16)
declare void @bookmark_api__list_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @bookmark_api__show_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @bookmark_api__create_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @bookmark_api__replace_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @bookmark_api__remove_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare i8 @bookmark_api__database_ready_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare ptr @example_tls__security_s3888532455(i32, ptr)
declare void @sparrow__crypto__random__fill_s2428157781(ptr nonnull)
declare void @sparrow__crypto__random__token_s2159667787(i32, ptr nonnull, ptr nonnull dereferenceable(4))
@sparrow__http__switching_protocols = external global i16
@sparrow__http__ok = external global i16
@sparrow__http__created = external global i16
@sparrow__http__accepted = external global i16
@sparrow__http__no_content = external global i16
@sparrow__http__partial_content = external global i16
@sparrow__http__moved_permanently = external global i16
@sparrow__http__found = external global i16
@sparrow__http__see_other = external global i16
@sparrow__http__not_modified = external global i16
@sparrow__http__temporary_redirect = external global i16
@sparrow__http__permanent_redirect = external global i16
@sparrow__http__bad_request = external global i16
@sparrow__http__unauthorized = external global i16
@sparrow__http__forbidden = external global i16
@sparrow__http__not_found = external global i16
@sparrow__http__method_not_allowed = external global i16
@sparrow__http__request_timeout = external global i16
@sparrow__http__conflict = external global i16
@sparrow__http__length_required = external global i16
@sparrow__http__payload_too_large = external global i16
@sparrow__http__unsupported_media_type = external global i16
@sparrow__http__range_not_satisfiable = external global i16
@sparrow__http__unprocessable_content = external global i16
@sparrow__http__upgrade_required = external global i16
@sparrow__http__too_many_requests = external global i16
@sparrow__http__header_fields_too_large = external global i16
@sparrow__http__internal_server_error = external global i16
@sparrow__http__not_implemented = external global i16
@sparrow__http__service_unavailable = external global i16
declare {ptr, ptr} @sparrow__http__reason_phrase_s2642498028(i16)
@sparrow__http__crlf = external global {ptr, ptr}
@sparrow__http__text_plain = external global {ptr, ptr}
@sparrow__http__text_html = external global {ptr, ptr}
@sparrow__http__application_json = external global {ptr, ptr}
@sparrow__http__reactor_task = external global i16
@sparrow__http__no_connection = external global ptr
@sparrow__http__no_trace = external global ptr
declare void @sparrow__http__health__live_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @sparrow__http__health__metrics_s2983952399(ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare i320 @sparrow__http__health__readiness_s3446846232({ptr, ptr})
declare void @sparrow__http__health__add_s4207052497(ptr nonnull, {ptr, ptr})
declare void @sparrow__http__routers__handle_s4241686456(ptr nonnull readonly dereferenceable(40), ptr nonnull readonly dereferenceable(1651), ptr nonnull dereferenceable(51))
declare void @sparrow__http__routers__add_s2938068683(ptr nonnull, i8, {ptr, ptr}, {ptr, ptr}, i8, i8)
declare void @sparrow__http__routers__add_s2339947881(ptr nonnull, i8, {ptr, ptr}, ptr nonnull readonly dereferenceable(40), i8, i8)
declare void @sparrow__http__routers__set_fallback_s4262140548(ptr nonnull, {ptr, ptr}, i8)
declare void @sparrow__http__routers__set_fallback_s3014145126(ptr nonnull, ptr nonnull readonly dereferenceable(40), i8)
declare void @sparrow__http__routers__find_s3136807877(ptr nonnull readonly, ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(15))
declare i32 @sparrow__http__routers__route_count_s3933725122(ptr nonnull readonly)
declare i8 @sparrow__http__routers__has_streamed_body_s2305244708(ptr nonnull readonly)
declare {ptr, ptr} @sparrow__http__routers__pattern_s3390576884(ptr nonnull readonly, i32)
declare i8 @sparrow__http__routers__verb_s2360999472(ptr nonnull readonly, i32)
declare void @sparrow__http__routers__free_s3336129581(ptr nonnull)
@sparrow__http__servers__no_hooks = external global ptr
declare void @sparrow__http__servers__run_s2342632780(ptr nonnull readonly dereferenceable(73), ptr nonnull readonly, ptr nonnull readonly dereferenceable(32), ptr, i32, i32)
declare void @sparrow__http__servers__stop_s3825267641()
declare i8 @sparrow__http__servers__is_stopping_s2215151940()
declare ptr @sparrow__http__servers__from_environment_s3164488601(ptr nonnull readonly dereferenceable(73))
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
@sparrow__open_telemetry__default_endpoint = external global {ptr, ptr}
declare void @sparrow__open_telemetry__start_s2379651875({ptr, ptr}, {ptr, ptr}, double, {ptr, ptr}, i32, i32)
declare void @sparrow__open_telemetry__start_from_environment_s3462114318({ptr, ptr}, ptr nonnull dereferenceable(1))
declare void @sparrow__open_telemetry__flush_s3825267641()
declare void @sparrow__open_telemetry__stop_s3825267641()
declare i8 @sparrow__open_telemetry__is_running_s2215151940()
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


; ============================================================
; PROCEDURE Rest_Service
  ; [rest_service.adb:26:1]
; ============================================================
define void @_ada_rest_service() {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %routes_s13043 = alloca [234 x i8], align 8  ; record type
  %t32 = alloca i32
  %t137 = alloca i64  ; element index
  %secret_s13044 = alloca [32 x i8], align 4
  %tracing_s13045 = alloca i8, align 4
  %t203 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t315 = alloca i8  ; copy-in/copy-out temp
  %t324 = alloca [73 x i8]  ; record aggregate
  %t383 = alloca [32 x i8]  ; record aggregate
  %t393 = alloca { i32, i64 }  ; the call's master, then what it hands over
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
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [rest_service.adb:27:4]
  ; VAR Routes : ptr
  %t7 = getelementptr i8, ptr %routes_s13043, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 234, i1 false)  ; cleared
  %t8 = getelementptr i8, ptr %routes_s13043, i64 0
  %t12 = icmp sge i32 8, 1
  %t13 = icmp sle i32 8, 2147483647
  %t14 = and i1 %t12, %t13
  br i1 %t14, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; bound check
  unreachable
L4:
  %t16 = getelementptr i8, ptr %t8, i64 0  ; field
  store i32 8, ptr %t16  ; .Capacity
  %t19 = icmp sgt i32 1, 8
  br i1 %t19, label %L6, label %L7
L7:
  %t22 = icmp sge i32 1, 1
  %t23 = icmp sle i32 1, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L9, label %L8, !prof !1
L8:
  br label %L5  ; bound check
L9:
  %t27 = icmp sge i32 8, 1
  %t28 = icmp sle i32 8, 2147483647
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L11, label %L10, !prof !1
L10:
  br label %L5  ; bound check
L11:
  br label %L6
L6:
  %t30 = getelementptr i8, ptr %t8, i64 0  ; field
  %t31 = load i32, ptr %t30  ; .Capacity
  store i32 %t31, ptr %t32
  %t33 = getelementptr i8, ptr %t8, i64 0  ; Capacity disc bind
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L13, label %L12, !prof !1
L12:
  br label %L5  ; bound check
L13:
  %t40 = getelementptr i8, ptr %t8, i64 0
  %t41 = load i32, ptr %t40  ; instance discriminant
  %t42 = sext i32 %t41 to i64
  %t45 = add i64 0, 4
  %t48 = sext i64 1 to i128
  %t49 = sext i64 %t42 to i128
  %t50 = sub i128 %t49, %t48
  %t51 = add i128 %t50, 1
  %t52 = icmp sgt i128 %t48, %t49
  %t53 = select i1 %t52, i128 0, i128 %t51
  %t54 = trunc i128 %t53 to i64
  %t55 = mul i64 1, %t54
  %t56 = mul i64 %t55, 27  ; * element size
  %t57 = add i64 %t45, %t56
  %t58 = getelementptr i8, ptr %t8, i64 %t57  ; Route_Total rt default
  store i32 %t34, ptr %t58
  %t60 = getelementptr i8, ptr %t8, i64 0
  %t61 = load i32, ptr %t60  ; instance discriminant
  %t62 = sext i32 %t61 to i64
  %t65 = add i64 0, 4
  %t68 = sext i64 1 to i128
  %t69 = sext i64 %t62 to i128
  %t70 = sub i128 %t69, %t68
  %t71 = add i128 %t70, 1
  %t72 = icmp sgt i128 %t68, %t69
  %t73 = select i1 %t72, i128 0, i128 %t71
  %t74 = trunc i128 %t73 to i64
  %t75 = mul i64 1, %t74
  %t76 = mul i64 %t75, 27  ; * element size
  %t77 = add i64 %t65, %t76
  %t79 = add i64 %t77, 4
  %t81 = add i64 %t79, 8
  %t82 = getelementptr i8, ptr %t8, i64 %t81  ; Fallback_Run rt default
  store i8 0, ptr %t82
  %t84 = getelementptr i8, ptr %t8, i64 0
  %t85 = load i32, ptr %t84  ; instance discriminant
  %t86 = sext i32 %t85 to i64
  %t89 = add i64 0, 4
  %t92 = sext i64 1 to i128
  %t93 = sext i64 %t86 to i128
  %t94 = sub i128 %t93, %t92
  %t95 = add i128 %t94, 1
  %t96 = icmp sgt i128 %t92, %t93
  %t97 = select i1 %t96, i128 0, i128 %t95
  %t98 = trunc i128 %t97 to i64
  %t99 = mul i64 1, %t98
  %t100 = mul i64 %t99, 27  ; * element size
  %t101 = add i64 %t89, %t100
  %t103 = add i64 %t101, 4
  %t105 = add i64 %t103, 8
  %t107 = add i64 %t105, 1
  %t108 = getelementptr i8, ptr %t8, i64 %t107  ; Any_Streamed rt default
  store i8 0, ptr %t108
  %t110 = getelementptr i8, ptr %t8, i64 0  ; field
  %t111 = load i32, ptr %t110  ; .Capacity
  %t112 = icmp sgt i32 1, %t111
  br i1 %t112, label %L14, label %L15
L15:
  %t115 = icmp sge i32 1, 1
  %t116 = icmp sle i32 1, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L17, label %L16, !prof !1
L16:
  br label %L5  ; bound check
L17:
  %t120 = icmp sge i32 %t111, 1
  %t121 = icmp sle i32 %t111, 2147483647
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L19, label %L18, !prof !1
L18:
  br label %L5  ; bound check
L19:
  br label %L14
L14:
  %t123 = getelementptr i8, ptr %t8, i64 0
  %t124 = load i32, ptr %t123  ; instance discriminant
  %t125 = sext i32 %t124 to i64
  %t128 = sext i64 1 to i128
  %t129 = sext i64 %t125 to i128
  %t130 = sub i128 %t129, %t128
  %t131 = add i128 %t130, 1
  %t132 = icmp sgt i128 %t128, %t129
  %t133 = select i1 %t132, i128 0, i128 %t131
  %t134 = trunc i128 %t133 to i64
  %t135 = mul i64 1, %t134
  %t136 = getelementptr i8, ptr %t8, i64 4  ; Routes
  %t139 = icmp uge i64 0, %t135
  br i1 %t139, label %L23, label %L20, !prof !5  ; -> loop.exit / loop.init
L20:
  store i64 0, ptr %t137
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L21
L21:
  %t141 = load i64, ptr %t137
  %t142 = mul i64 %t141, 27
  %t143 = getelementptr i8, ptr %t136, i64 %t142
  %t145 = getelementptr i8, ptr %t143, i64 0  ; Verb default
  store i8 0, ptr %t145
  %t147 = getelementptr i8, ptr %t143, i64 25  ; Run default
  store i8 1, ptr %t147
  %t149 = getelementptr i8, ptr %t143, i64 26  ; Mode default
  store i8 0, ptr %t149
  %t150 = getelementptr i8, ptr %t143, i64 1  ; Pattern
  store {ptr, ptr} zeroinitializer, ptr %t150  ; access default = null
  %t151 = getelementptr i8, ptr %t143, i64 17  ; Action
  store ptr null, ptr %t151  ; access default = null
  br label %L22
L22:
  %t152 = add nuw i64 %t141, 1
  store i64 %t152, ptr %t137
  %t153 = icmp ult i64 %t152, %t135
  br i1 %t153, label %L21, label %L23
L23:
  %t154 = getelementptr i8, ptr %t8, i64 0
  %t155 = load i32, ptr %t154  ; instance discriminant
  %t156 = sext i32 %t155 to i64
  %t159 = add i64 0, 4
  %t162 = sext i64 1 to i128
  %t163 = sext i64 %t156 to i128
  %t164 = sub i128 %t163, %t162
  %t165 = add i128 %t164, 1
  %t166 = icmp sgt i128 %t162, %t163
  %t167 = select i1 %t166, i128 0, i128 %t165
  %t168 = trunc i128 %t167 to i64
  %t169 = mul i64 1, %t168
  %t170 = mul i64 %t169, 27  ; * element size
  %t171 = add i64 %t159, %t170
  %t173 = add i64 %t171, 4
  %t174 = getelementptr i8, ptr %t8, i64 %t173  ; Fallback
  store ptr null, ptr %t174  ; access default = null
  ; [rest_service.adb:28:4]
  ; VAR Secret : ptr
  ; [rest_service.adb:29:4]
  ; VAR Tracing : i8
  ; [rest_service.adb:31:4]
  ; IF statement
  ; -- evaluate condition
  ; apply Environment (function)
  %t176 = getelementptr [10 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t176, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t179 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat)
  %a.bounds = extractvalue {ptr, ptr} %t179, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t185 = sext i32 %a1.first to i64
  %t186 = sext i32 %a1.last to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = add i32 0, 32
  %t193 = sext i32 %t191 to i64
  %t192 = icmp sge i64 %t190, %t193
  %t194 = zext i1 %t192 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L25, label %L26  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L25:
  ; [rest_service.adb:32:7]
  ; CALL Set_Secret
  ; apply Set_Secret (procedure)
  ; apply Environment (function)
  %t196 = getelementptr [10 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.197 = insertvalue {ptr, ptr} undef, ptr %t196, 0
  %fat.198 = insertvalue {ptr, ptr} %fat.data.197, ptr @.bnd2, 1
  %t199 = call {ptr, ptr} @sparrow__io__process__environment_s2511072277({ptr, ptr} %fat.198)
  call void @bookmark_api__set_secret_s2428157781({ptr, ptr} %t199)
  br label %L24
L26:
  ; -- ELSE branch
  ; [rest_service.adb:34:7]
  ; CALL Fill
  ; apply Fill (procedure)
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %secret_s13044, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr @.bnd3, 1
  store {ptr, ptr} %fat.202, ptr %t203
  call void @sparrow__crypto__random__fill_s2428157781(ptr %t203)
  ; [rest_service.adb:35:7]
  ; CALL Set_Secret
  ; apply Set_Secret (procedure)
  %fat.data.205 = insertvalue {ptr, ptr} undef, ptr %secret_s13044, 0
  %fat.206 = insertvalue {ptr, ptr} %fat.data.205, ptr @.bnd4, 1
  call void @bookmark_api__set_secret_s2428157781({ptr, ptr} %fat.206)
  br label %L24
  ; -- END IF
L24:
  ; [rest_service.adb:38:4]
  ; CALL Add
  ; apply Add (procedure)
  %t208 = getelementptr i8, ptr @bookmark_api__database_ready_s3092824268.link, i64 0  ; 'Access
  %fat.data.209 = insertvalue {ptr, ptr} undef, ptr %t208, 0
  %fat.210 = insertvalue {ptr, ptr} %fat.data.209, ptr null, 1
  call void @sparrow__http__health__add_s4207052497(ptr %routes_s13043, {ptr, ptr} %fat.210)
  %t212 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t213 = load i32, ptr %t212  ; .Capacity
  %t214 = icmp eq i32 %t213, 8
  br i1 %t214, label %L28, label %L27, !prof !1
L27:
  br label %L5  ; discriminant check failed
L28:
  ; [rest_service.adb:39:4]
  ; CALL Add
  ; apply Add (procedure)
  %t217 = getelementptr [14 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.218 = insertvalue {ptr, ptr} undef, ptr %t217, 0
  %fat.219 = insertvalue {ptr, ptr} %fat.data.218, ptr @.bnd5, 1
  %t220 = getelementptr i8, ptr @bookmark_api__list_s2983952399.link, i64 0  ; 'Access
  %fat.data.221 = insertvalue {ptr, ptr} undef, ptr %t220, 0
  %fat.222 = insertvalue {ptr, ptr} %fat.data.221, ptr null, 1
  %a.data = extractvalue {ptr, ptr} %fat.222, 0
  %t224 = icmp eq ptr %a.data, null
  br i1 %t224, label %L29, label %L30, !prof !0
L29:
  br label %L5  ; access check (null exclusion)
L30:
  call void @sparrow__http__routers__add_s2938068683(ptr %routes_s13043, i8 0, {ptr, ptr} %fat.219, {ptr, ptr} %fat.222, i8 1, i8 0)
  %t228 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t229 = load i32, ptr %t228  ; .Capacity
  %t230 = icmp eq i32 %t229, 8
  br i1 %t230, label %L32, label %L31, !prof !1
L31:
  br label %L5  ; discriminant check failed
L32:
  ; [rest_service.adb:40:4]
  ; CALL Add
  ; apply Add (procedure)
  %t233 = getelementptr [14 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.234 = insertvalue {ptr, ptr} undef, ptr %t233, 0
  %fat.235 = insertvalue {ptr, ptr} %fat.data.234, ptr @.bnd6, 1
  %t236 = getelementptr i8, ptr @bookmark_api__create_s2983952399.link, i64 0  ; 'Access
  %fat.data.237 = insertvalue {ptr, ptr} undef, ptr %t236, 0
  %fat.238 = insertvalue {ptr, ptr} %fat.data.237, ptr null, 1
  %a.data.239 = extractvalue {ptr, ptr} %fat.238, 0
  %t240 = icmp eq ptr %a.data.239, null
  br i1 %t240, label %L33, label %L34, !prof !0
L33:
  br label %L5  ; access check (null exclusion)
L34:
  call void @sparrow__http__routers__add_s2938068683(ptr %routes_s13043, i8 2, {ptr, ptr} %fat.235, {ptr, ptr} %fat.238, i8 1, i8 0)
  %t244 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t245 = load i32, ptr %t244  ; .Capacity
  %t246 = icmp eq i32 %t245, 8
  br i1 %t246, label %L36, label %L35, !prof !1
L35:
  br label %L5  ; discriminant check failed
L36:
  ; [rest_service.adb:41:4]
  ; CALL Add
  ; apply Add (procedure)
  %t249 = getelementptr [18 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.250 = insertvalue {ptr, ptr} undef, ptr %t249, 0
  %fat.251 = insertvalue {ptr, ptr} %fat.data.250, ptr @.bnd7, 1
  %t252 = getelementptr i8, ptr @bookmark_api__show_s2983952399.link, i64 0  ; 'Access
  %fat.data.253 = insertvalue {ptr, ptr} undef, ptr %t252, 0
  %fat.254 = insertvalue {ptr, ptr} %fat.data.253, ptr null, 1
  %a.data.255 = extractvalue {ptr, ptr} %fat.254, 0
  %t256 = icmp eq ptr %a.data.255, null
  br i1 %t256, label %L37, label %L38, !prof !0
L37:
  br label %L5  ; access check (null exclusion)
L38:
  call void @sparrow__http__routers__add_s2938068683(ptr %routes_s13043, i8 0, {ptr, ptr} %fat.251, {ptr, ptr} %fat.254, i8 1, i8 0)
  %t260 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t261 = load i32, ptr %t260  ; .Capacity
  %t262 = icmp eq i32 %t261, 8
  br i1 %t262, label %L40, label %L39, !prof !1
L39:
  br label %L5  ; discriminant check failed
L40:
  ; [rest_service.adb:42:4]
  ; CALL Add
  ; apply Add (procedure)
  %t265 = getelementptr [18 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.266 = insertvalue {ptr, ptr} undef, ptr %t265, 0
  %fat.267 = insertvalue {ptr, ptr} %fat.data.266, ptr @.bnd8, 1
  %t268 = getelementptr i8, ptr @bookmark_api__replace_s2983952399.link, i64 0  ; 'Access
  %fat.data.269 = insertvalue {ptr, ptr} undef, ptr %t268, 0
  %fat.270 = insertvalue {ptr, ptr} %fat.data.269, ptr null, 1
  %a.data.271 = extractvalue {ptr, ptr} %fat.270, 0
  %t272 = icmp eq ptr %a.data.271, null
  br i1 %t272, label %L41, label %L42, !prof !0
L41:
  br label %L5  ; access check (null exclusion)
L42:
  call void @sparrow__http__routers__add_s2938068683(ptr %routes_s13043, i8 3, {ptr, ptr} %fat.267, {ptr, ptr} %fat.270, i8 1, i8 0)
  %t276 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t277 = load i32, ptr %t276  ; .Capacity
  %t278 = icmp eq i32 %t277, 8
  br i1 %t278, label %L44, label %L43, !prof !1
L43:
  br label %L5  ; discriminant check failed
L44:
  ; [rest_service.adb:43:4]
  ; CALL Add
  ; apply Add (procedure)
  %t281 = getelementptr [18 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.282 = insertvalue {ptr, ptr} undef, ptr %t281, 0
  %fat.283 = insertvalue {ptr, ptr} %fat.data.282, ptr @.bnd9, 1
  %t284 = getelementptr i8, ptr @bookmark_api__remove_s2983952399.link, i64 0  ; 'Access
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %t284, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr null, 1
  %a.data.287 = extractvalue {ptr, ptr} %fat.286, 0
  %t288 = icmp eq ptr %a.data.287, null
  br i1 %t288, label %L45, label %L46, !prof !0
L45:
  br label %L5  ; access check (null exclusion)
L46:
  call void @sparrow__http__routers__add_s2938068683(ptr %routes_s13043, i8 5, {ptr, ptr} %fat.283, {ptr, ptr} %fat.286, i8 1, i8 0)
  %t292 = getelementptr i8, ptr %routes_s13043, i64 0  ; field
  %t293 = load i32, ptr %t292  ; .Capacity
  %t294 = icmp eq i32 %t293, 8
  br i1 %t294, label %L48, label %L47, !prof !1
L47:
  br label %L5  ; discriminant check failed
L48:
  ; [rest_service.adb:45:4]
  ; CALL Info
  ; apply Info (procedure)
  %t295 = getelementptr [18 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.296 = insertvalue {ptr, ptr} undef, ptr %t295, 0
  %fat.297 = insertvalue {ptr, ptr} %fat.data.296, ptr @.bnd10, 1
  ; apply Field (function)
  %t298 = getelementptr [5 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %t298, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr @.bnd11, 1
  ; apply Demo_Token (function)
  %t301 = getelementptr [4 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.302 = insertvalue {ptr, ptr} undef, ptr %t301, 0
  %fat.303 = insertvalue {ptr, ptr} %fat.data.302, ptr @.bnd12, 1
  %t304 = call {ptr, ptr} @bookmark_api__demo_token_s2392387959({ptr, ptr} %fat.303)
  %t305 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.300, {ptr, ptr} %t304)
  %t306 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t307 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t308 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t309 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %t310 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  call void @sparrow__logs__info_s3689801159({ptr, ptr} %fat.297, {ptr, ptr} %t305, {ptr, ptr} %t306, {ptr, ptr} %t307, {ptr, ptr} %t308, {ptr, ptr} %t309, {ptr, ptr} %t310)
  ; [rest_service.adb:46:4]
  ; CALL Start_From_Environment
  ; apply Start_From_Environment (procedure)
  %t311 = getelementptr [9 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.312 = insertvalue {ptr, ptr} undef, ptr %t311, 0
  %fat.313 = insertvalue {ptr, ptr} %fat.data.312, ptr @.bnd13, 1
  %t316 = load i8, ptr %tracing_s13045
  store i8 %t316, ptr %t315  ; copy-in
  call void @sparrow__open_telemetry__start_from_environment_s3462114318({ptr, ptr} %fat.313, ptr %t315)
  %t317 = load i8, ptr %t315  ; copy-out
  %t320 = sext i8 %t317 to i32
  %t321 = icmp sge i32 %t320, 0
  %t322 = icmp sle i32 %t320, 1
  %t323 = and i1 %t321, %t322
  br i1 %t323, label %L50, label %L49, !prof !1
L49:
  br label %L5  ; bound check
L50:
  store i8 %t317, ptr %tracing_s13045  ; OUT param copy-back
  ; [rest_service.adb:47:4]
  ; CALL Run
  ; apply Run (procedure)
  %t325 = getelementptr i8, ptr %t324, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t325, ptr @sparrow__io__sockets__loopback, i64 17, i1 false)
  %t327 = getelementptr i8, ptr %t324, i64 17  ; field
  %t328 = add i32 0, 8080
  %t331 = icmp sge i32 %t328, 0
  %t332 = icmp sle i32 %t328, 65535
  %t333 = and i1 %t331, %t332
  br i1 %t333, label %L52, label %L51, !prof !1
L51:
  br label %L5  ; bound check
L52:
  store i32 %t328, ptr %t327
  %t334 = getelementptr i8, ptr %t324, i64 21  ; field
  %t335 = add i32 0, 0
  %t338 = icmp sge i32 %t335, 0
  %t339 = icmp sle i32 %t335, 2147483647
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L54, label %L53, !prof !1
L53:
  br label %L5  ; bound check
L54:
  store i32 %t335, ptr %t334
  %t341 = getelementptr i8, ptr %t324, i64 25  ; field
  %t342 = add i16 0, 8
  %t345 = sext i16 %t342 to i32
  %t346 = icmp sge i32 %t345, 1
  %t347 = icmp sle i32 %t345, 1024
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L56, label %L55, !prof !1
L55:
  br label %L5  ; bound check
L56:
  store i16 %t342, ptr %t341
  %t349 = getelementptr i8, ptr %t324, i64 27  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t349, ptr @sparrow__http__parser__default_limits, i64 16, i1 false)
  %t351 = getelementptr i8, ptr %t324, i64 43  ; field
  %t352 = add i32 0, 16384
  %t355 = icmp sge i32 %t352, 1
  %t356 = icmp sle i32 %t352, 2147483647
  %t357 = and i1 %t355, %t356
  br i1 %t357, label %L58, label %L57, !prof !1
L57:
  br label %L5  ; bound check
L58:
  store i32 %t352, ptr %t351
  %t358 = getelementptr i8, ptr %t324, i64 47  ; field
  %t359 = add i64 0, 60000
  store i64 %t359, ptr %t358
  %t360 = getelementptr i8, ptr %t324, i64 55  ; field
  %t361 = add i64 0, 10000
  store i64 %t361, ptr %t360
  %t362 = getelementptr i8, ptr %t324, i64 63  ; field
  %t363 = add i32 0, 10000
  %t366 = icmp sge i32 %t363, 1
  %t367 = icmp sle i32 %t363, 2147483647
  %t368 = and i1 %t366, %t367
  br i1 %t368, label %L60, label %L59, !prof !1
L59:
  br label %L5  ; bound check
L60:
  store i32 %t363, ptr %t362
  %t369 = getelementptr i8, ptr %t324, i64 67  ; field
  store i8 1, ptr %t369
  %t371 = getelementptr i8, ptr %t324, i64 68  ; field
  store i8 1, ptr %t371
  %t373 = getelementptr i8, ptr %t324, i64 69  ; field
  store i8 1, ptr %t373
  %t375 = getelementptr i8, ptr %t324, i64 70  ; field
  store i8 0, ptr %t375
  %t377 = getelementptr i8, ptr %t324, i64 71  ; field
  store i8 1, ptr %t377
  %t379 = getelementptr i8, ptr %t324, i64 72  ; field
  store i8 1, ptr %t379
  %t381 = call ptr @sparrow__http__servers__from_environment_s3164488601(ptr %t324)
  %t384 = getelementptr i8, ptr %t383, i64 0  ; field
  %t385 = getelementptr i8, ptr @bookmark_api__open_connection_s2335419486.link, i64 0  ; 'Access
  %fat.data.386 = insertvalue {ptr, ptr} undef, ptr %t385, 0
  %fat.387 = insertvalue {ptr, ptr} %fat.data.386, ptr null, 1
  store {ptr, ptr} %fat.387, ptr %t384
  %t388 = getelementptr i8, ptr %t383, i64 16  ; field
  %t389 = getelementptr i8, ptr @bookmark_api__close_connection_s2335419486.link, i64 0  ; 'Access
  %fat.data.390 = insertvalue {ptr, ptr} undef, ptr %t389, 0
  %fat.391 = insertvalue {ptr, ptr} %fat.data.390, ptr null, 1
  store {ptr, ptr} %fat.391, ptr %t388
  %t392 = add i32 1, 0  ; static level of the master in hand
  store i32 %t392, ptr %t393
  %t394 = getelementptr i8, ptr %t393, i64 8  ; the coextensions a result hands over
  store i64 0, ptr %t394  ; nothing handed over yet
  %t395 = add i32 1, 0  ; static level of the master in hand
  %t396 = add i32 %t395, 1  ; the callee's activation level
  %t397 = call ptr @example_tls__security_s3888532455(i32 %t396, ptr %t393)
  %t398 = load i32, ptr %t393  ; the level of the value it returned
  %t399 = add i32 1, 0  ; static level of the master in hand
  %t400 = add i32 %t399, 1  ; the callee's activation level
  call void @sparrow__http__servers__run_s2342632780(ptr %t381, ptr %routes_s13043, ptr %t383, ptr %t397, i32 %t400, i32 %t398)
  ; [rest_service.adb:51:4]
  ; CALL Stop
  ; apply Stop (procedure)
  call void @sparrow__open_telemetry__stop_s3825267641()
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; String constants
@_ada_rest_service.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [10 x i8] c"API_SECRET", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [10 x i8] c"API_SECRET", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [14 x i8] c"/api/bookmarks", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [14 x i8] c"/api/bookmarks", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [18 x i8] c"/api/bookmarks/:id", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [18 x i8] c"/api/bookmarks/:id", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [18 x i8] c"/api/bookmarks/:id", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [18 x i8] c"a token for writes", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [5 x i8] c"token", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [4 x i8] c"demo", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [9 x i8] c"bookmarks", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L454, label %L453, !prof !1  ; stack extent probe
L453:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L454
L454:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L456, label %L455, !prof !1
L455:
  br label %L457
L457:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L456:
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
@ada__containers__balanced_trees__cursors_prohibited_s3050149006.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__elements_prohibited_s3050149006.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_cursors_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__check_elements_s4070302389.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__serials__next_s2701081346.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__fresh_serial_s2162345698.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__admit_s3825267641.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__object_lock__release_s4196202084.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__guards.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__new_lock_s3148830975.elab = linkonce_odr global i1 false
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
@ada__containers__lower_s2746216273.elab = linkonce_odr global i1 false
@ada__containers__upper_s2746216273.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__take_s3467021900.elab = linkonce_odr global i1 false
@ada__containers__balanced_trees__drop_s3467021900.elab = linkonce_odr global i1 false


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
; Package body elaboration
define linkonce_odr void @interfaces___elab() nounwind uwtable {
entry:
  store i1 true, ptr @interfaces__shift_left_s3154891956.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s3154891956.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s3154891956.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s3154891956.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s3154891956.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s2323338738.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s2323338738.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s2323338738.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s2323338738.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s2323338738.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s3803206274.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s3803206274.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s3803206274.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s3803206274.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s3803206274.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s2218569712.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s2218569712.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s2218569712.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s2218569712.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s2218569712.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces.elab  ; Interfaces body elaborated
  ret void
}


; String constants
@interfaces.elab = linkonce_odr global i1 false
@interfaces__shift_left_s3154891956.elab = linkonce_odr global i1 false
@interfaces__shift_right_s3154891956.elab = linkonce_odr global i1 false
@interfaces__shift_right_arithmetic_s3154891956.elab = linkonce_odr global i1 false
@interfaces__rotate_left_s3154891956.elab = linkonce_odr global i1 false
@interfaces__rotate_right_s3154891956.elab = linkonce_odr global i1 false
@interfaces__shift_left_s2323338738.elab = linkonce_odr global i1 false
@interfaces__shift_right_s2323338738.elab = linkonce_odr global i1 false
@interfaces__shift_right_arithmetic_s2323338738.elab = linkonce_odr global i1 false
@interfaces__rotate_left_s2323338738.elab = linkonce_odr global i1 false
@interfaces__rotate_right_s2323338738.elab = linkonce_odr global i1 false
@interfaces__shift_left_s3803206274.elab = linkonce_odr global i1 false
@interfaces__shift_right_s3803206274.elab = linkonce_odr global i1 false
@interfaces__shift_right_arithmetic_s3803206274.elab = linkonce_odr global i1 false
@interfaces__rotate_left_s3803206274.elab = linkonce_odr global i1 false
@interfaces__rotate_right_s3803206274.elab = linkonce_odr global i1 false
@interfaces__shift_left_s2218569712.elab = linkonce_odr global i1 false
@interfaces__shift_right_s2218569712.elab = linkonce_odr global i1 false
@interfaces__shift_right_arithmetic_s2218569712.elab = linkonce_odr global i1 false
@interfaces__rotate_left_s2218569712.elab = linkonce_odr global i1 false
@interfaces__rotate_right_s2218569712.elab = linkonce_odr global i1 false


@sparrow__io__sockets__loopback = external global [17 x i8]  ; SEPARATE-boundary data
@sparrow__http__parser__default_limits = external global [16 x i8]  ; SEPARATE-boundary data
define linkonce_odr i8 @bookmark_api__database_ready_s3092824268.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0) {
  %__r = tail call i8 @bookmark_api__database_ready_s3092824268(ptr nonnull readonly dereferenceable(1651) %p0)
  ret i8 %__r
}
define linkonce_odr void @bookmark_api__list_s2983952399.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1) {
  tail call void @bookmark_api__list_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1)
  ret void
}
define linkonce_odr void @bookmark_api__create_s2983952399.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1) {
  tail call void @bookmark_api__create_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1)
  ret void
}
define linkonce_odr void @bookmark_api__show_s2983952399.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1) {
  tail call void @bookmark_api__show_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1)
  ret void
}
define linkonce_odr void @bookmark_api__replace_s2983952399.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1) {
  tail call void @bookmark_api__replace_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1)
  ret void
}
define linkonce_odr void @bookmark_api__remove_s2983952399.link(ptr %__parent_frame, ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1) {
  tail call void @bookmark_api__remove_s2983952399(ptr nonnull readonly dereferenceable(1651) %p0, ptr nonnull dereferenceable(51) %p1)
  ret void
}
define linkonce_odr void @bookmark_api__open_connection_s2335419486.link(ptr %__parent_frame, i16 %p0) {
  tail call void @bookmark_api__open_connection_s2335419486(i16 %p0)
  ret void
}
define linkonce_odr void @bookmark_api__close_connection_s2335419486.link(ptr %__parent_frame, i16 %p0) {
  tail call void @bookmark_api__close_connection_s2335419486(i16 %p0)
  ret void
}

; C main entry point
; Elaboration order computed by Standard-style algorithm (S15.7)
declare void @interfaces__c___elab()
declare void @sparrow___elab()
declare void @interfaces__c__strings___elab()
declare void @text_io___elab()
declare void @sparrow__strings___elab()
declare void @sparrow__base64___elab()
declare void @sparrow__crypto___elab()
declare void @sparrow__crypto__libcrypto___elab()
declare void @sparrow__crypto__hashes___elab()
declare void @sparrow__crypto__macs___elab()
declare void @sparrow__crypto__random___elab()
declare void @sparrow__deflate___elab()
declare void @sparrow__encoding___elab()
declare void @sparrow__buffers___elab()
declare void @sparrow__chunked___elab()
declare void @sparrow__client_wire___elab()
declare void @sparrow__gzip___elab()
declare void @sparrow__io__addresses___elab()
declare void @sparrow__io___elab()
declare void @sparrow__io__socket_storage___elab()
declare void @sparrow__io__platform___elab()
declare void @sparrow__io__posix___elab()
declare void @sparrow__json___elab()
declare void @sparrow__json__writers___elab()
declare void @sparrow__json__builders___elab()
declare void @sparrow__metrics___elab()
declare void @sparrow__migrations___elab()
declare void @sparrow__os___elab()
declare void @sparrow__times___elab()
declare void @sparrow__http___elab()
declare void @sparrow__http__frames___elab()
declare void @sparrow__http__hpack_tables___elab()
declare void @sparrow__http__hpack___elab()
declare void @sparrow__http__parser___elab()
declare void @sparrow__http__http_2___elab()
declare void @sparrow__http__requests___elab()
declare void @sparrow__http__responses___elab()
declare void @sparrow__http__compression__pool___elab()
declare void @sparrow__http__compression___elab()
declare void @sparrow__http__route_patterns___elab()
declare void @sparrow__http__routers___elab()
declare void @sparrow__http__spans___elab()
declare void @sparrow__http__log___elab()
declare void @sparrow__io__events___elab()
declare void @sparrow__http__delivery___elab()
declare void @sparrow__io__process___elab()
declare void @sparrow__io__sockets___elab()
declare void @sparrow__jwt___elab()
declare void @sparrow__logs___elab()
declare void @sparrow__open_telemetry___elab()
declare void @sparrow__sqlite___elab()
declare void @sparrow__sqlite__migrations___elab()
declare void @bookmark_api___elab()
declare void @sparrow__tls___elab()
declare void @example_tls___elab()
declare void @sparrow__client___elab()
declare void @sparrow__http__servers___elab()
declare void @sparrow__http__health___elab()
@__library_anchors = private global i64 0
define i32 @main(i32 %argc, ptr %argv) {
  store i32 %argc, ptr @__ada_argc_value
  store ptr %argv, ptr @__ada_argv_value
  call void @__ada_tasking_init()
  store i1 true, ptr @interfaces.elab  ; Interfaces body elaborated
  call void @system___elab()
  store i1 true, ptr @system.elab  ; SYSTEM body elaborated
  call void @interfaces__c___elab()  ; body compiled elsewhere
  store i1 true, ptr @interfaces__c.elab  ; Interfaces.C body elaborated
  call void @ada___elab()
  store i1 true, ptr @ada.elab  ; Ada body elaborated
  call void @sparrow___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  call void @interfaces__c__strings___elab()  ; body compiled elsewhere
  store i1 true, ptr @interfaces__c__strings.elab  ; Interfaces.C.Strings body elaborated
  store i1 true, ptr @sparrow__sqlite__per_worker.elab  ; Sparrow.Sqlite.Per_Worker body elaborated
  call void @text_io___elab()  ; body compiled elsewhere
  store i1 true, ptr @text_io.elab  ; Text_IO body elaborated
  call void @ada__containers___elab()
  store i1 true, ptr @ada__containers.elab  ; Containers body elaborated
  call void @sparrow__strings___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__strings.elab  ; Sparrow.Strings body elaborated
  call void @sparrow__base64___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__base64.elab  ; Sparrow.Base64 body elaborated
  call void @sparrow__crypto___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__crypto.elab  ; Sparrow.Crypto body elaborated
  call void @sparrow__crypto__libcrypto___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__crypto__libcrypto.elab  ; Sparrow.Crypto.Libcrypto body elaborated
  call void @sparrow__crypto__hashes___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__crypto__hashes.elab  ; Sparrow.Crypto.Hashes body elaborated
  call void @sparrow__crypto__macs___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__crypto__macs.elab  ; Sparrow.Crypto.Macs body elaborated
  call void @sparrow__crypto__random___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__crypto__random.elab  ; Sparrow.Crypto.Random body elaborated
  call void @sparrow__deflate___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__deflate.elab  ; Sparrow.Deflate body elaborated
  call void @sparrow__encoding___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__encoding.elab  ; Sparrow.Encoding body elaborated
  call void @sparrow__buffers___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__buffers.elab  ; Sparrow.Buffers body elaborated
  call void @sparrow__chunked___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__chunked.elab  ; Sparrow.Chunked body elaborated
  call void @sparrow__client_wire___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__client_wire.elab  ; Sparrow.Client_Wire body elaborated
  call void @sparrow__gzip___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__gzip.elab  ; Sparrow.Gzip body elaborated
  call void @sparrow__io__addresses___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__addresses.elab  ; Sparrow.IO.Addresses body elaborated
  call void @sparrow__io___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io.elab  ; Sparrow.IO body elaborated
  call void @sparrow__io__socket_storage___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__socket_storage.elab  ; Sparrow.IO.Socket_Storage body elaborated
  call void @sparrow__io__platform___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__platform.elab  ; Sparrow.IO.Platform body elaborated
  call void @sparrow__io__posix___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__posix.elab  ; Sparrow.IO.Posix body elaborated
  call void @sparrow__json___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__json.elab  ; Sparrow.Json body elaborated
  call void @sparrow__json__writers___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__json__writers.elab  ; Sparrow.Json.Writers body elaborated
  call void @sparrow__json__builders___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__json__builders.elab  ; Sparrow.Json.Builders body elaborated
  call void @sparrow__metrics___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__metrics.elab  ; Sparrow.Metrics body elaborated
  call void @sparrow__migrations___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__migrations.elab  ; Sparrow.Migrations body elaborated
  call void @sparrow__os___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__os.elab  ; Sparrow.OS body elaborated
  call void @sparrow__times___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__times.elab  ; Sparrow.Times body elaborated
  call void @sparrow__http___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http.elab  ; Sparrow.Http body elaborated
  call void @sparrow__http__frames___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__frames.elab  ; Sparrow.Http.Frames body elaborated
  call void @sparrow__http__hpack_tables___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__hpack_tables.elab  ; Sparrow.Http.Hpack_Tables body elaborated
  call void @sparrow__http__hpack___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__hpack.elab  ; Sparrow.Http.Hpack body elaborated
  call void @sparrow__http__parser___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__parser.elab  ; Sparrow.Http.Parser body elaborated
  call void @sparrow__http__http_2___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__http_2.elab  ; Sparrow.Http.Http_2 body elaborated
  call void @sparrow__http__requests___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__requests.elab  ; Sparrow.Http.Requests body elaborated
  call void @sparrow__http__responses___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__responses.elab  ; Sparrow.Http.Responses body elaborated
  call void @sparrow__http__compression__pool___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__compression__pool.elab  ; Sparrow.Http.Compression.Pool body elaborated
  call void @sparrow__http__compression___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__compression.elab  ; Sparrow.Http.Compression body elaborated
  call void @sparrow__http__route_patterns___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__route_patterns.elab  ; Sparrow.Http.Route_Patterns body elaborated
  call void @sparrow__http__routers___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__routers.elab  ; Sparrow.Http.Routers body elaborated
  call void @sparrow__http__spans___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__spans.elab  ; Sparrow.Http.Spans body elaborated
  call void @sparrow__http__log___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__log.elab  ; Sparrow.Http.Log body elaborated
  call void @sparrow__io__events___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__events.elab  ; Sparrow.IO.Events body elaborated
  call void @sparrow__http__delivery___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__delivery.elab  ; Sparrow.Http.Delivery body elaborated
  call void @sparrow__io__process___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__process.elab  ; Sparrow.IO.Process body elaborated
  call void @sparrow__io__sockets___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__io__sockets.elab  ; Sparrow.IO.Sockets body elaborated
  call void @sparrow__jwt___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__jwt.elab  ; Sparrow.Jwt body elaborated
  call void @sparrow__logs___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__logs.elab  ; Sparrow.Logs body elaborated
  call void @sparrow__open_telemetry___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__open_telemetry.elab  ; Sparrow.Open_Telemetry body elaborated
  call void @sparrow__sqlite___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__sqlite.elab  ; Sparrow.Sqlite body elaborated
  call void @sparrow__sqlite__migrations___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__sqlite__migrations.elab  ; Sparrow.Sqlite.Migrations body elaborated
  call void @bookmark_api___elab()  ; body compiled elsewhere
  store i1 true, ptr @bookmark_api.elab  ; Bookmark_Api body elaborated
  call void @sparrow__tls___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__tls.elab  ; Sparrow.Tls body elaborated
  call void @example_tls___elab()  ; body compiled elsewhere
  store i1 true, ptr @example_tls.elab  ; Example_Tls body elaborated
  call void @sparrow__client___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__client.elab  ; Sparrow.Client body elaborated
  call void @sparrow__http__servers___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__servers.elab  ; Sparrow.Http.Servers body elaborated
  store i1 true, ptr @rest_service.elab  ; Rest_Service body elaborated
  call void @sparrow__http__health___elab()  ; body compiled elsewhere
  store i1 true, ptr @sparrow__http__health.elab  ; Sparrow.Http.Health body elaborated
  call void @interfaces___elab()
  store i1 true, ptr @_ada_rest_service.elab  ; Rest_Service body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__cursors_prohibited_s3050149006.elab  ; Cursors_Prohibited body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__elements_prohibited_s3050149006.elab  ; Elements_Prohibited body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__new_lock_s3148830975.elab  ; New_Lock body elaborated
  store i1 true, ptr @ada__containers__lower_s2746216273.elab  ; Lower body elaborated
  store i1 true, ptr @ada__containers__upper_s2746216273.elab  ; Upper body elaborated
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
  store i1 true, ptr @ada__containers__balanced_trees.elab  ; Balanced_Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__initialize_s2860078277.elab  ; Initialize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__finalize_s2860078277.elab  ; Finalize body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_cursors_s4070302389.elab  ; Check_Cursors body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__check_elements_s4070302389.elab  ; Check_Elements body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__serials__next_s2701081346.elab  ; Next body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__fresh_serial_s2162345698.elab  ; Fresh_Serial body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__admit_s3825267641.elab  ; Admit body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__object_lock__release_s4196202084.elab  ; Release body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__take_s3467021900.elab  ; Take body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__drop_s3467021900.elab  ; Drop body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__guards.elab  ; Guards body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__indefinite.elab  ; Indefinite body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__trees.elab  ; Trees body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__tables.elab  ; Tables body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__maps.elab  ; Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__sets.elab  ; Sets body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_maps.elab  ; Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__balanced_trees__hashed_sets.elab  ; Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_maps.elab  ; Bounded_Hashed_Maps body elaborated
  store i1 true, ptr @ada__containers__bounded_hashed_sets.elab  ; Bounded_Hashed_Sets body elaborated
  store i1 true, ptr @ada__containers__vector_core.elab  ; Vector_Core body elaborated
  store i1 true, ptr @ada__containers__list_core.elab  ; List_Core body elaborated
  store i1 true, ptr @ada__containers__holder_core.elab  ; Holder_Core body elaborated
  store i1 true, ptr @interfaces__shift_left_s3154891956.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s3154891956.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s3154891956.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s3154891956.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s3154891956.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s2323338738.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s2323338738.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s2323338738.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s2323338738.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s2323338738.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s3803206274.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s3803206274.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s3803206274.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s3803206274.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s3803206274.elab  ; Rotate_Right body elaborated
  store i1 true, ptr @interfaces__shift_left_s2218569712.elab  ; Shift_Left body elaborated
  store i1 true, ptr @interfaces__shift_right_s2218569712.elab  ; Shift_Right body elaborated
  store i1 true, ptr @interfaces__shift_right_arithmetic_s2218569712.elab  ; Shift_Right_Arithmetic body elaborated
  store i1 true, ptr @interfaces__rotate_left_s2218569712.elab  ; Rotate_Left body elaborated
  store i1 true, ptr @interfaces__rotate_right_s2218569712.elab  ; Rotate_Right body elaborated
  call void @_ada_rest_service()
  call void @__ada_join_all()
  %t19 = load i1, ptr @sparrow__http__health.elab
  br i1 %t19, label %L645, label %L646
L645:
  call void @sparrow__http__health___fin()
  br label %L646
L646:
  %t20 = load i1, ptr @sparrow__http__servers.elab
  br i1 %t20, label %L647, label %L648
L647:
  call void @sparrow__http__servers___fin()
  br label %L648
L648:
  %t21 = load i1, ptr @sparrow__client.elab
  br i1 %t21, label %L649, label %L650
L649:
  call void @sparrow__client___fin()
  br label %L650
L650:
  %t22 = load i1, ptr @example_tls.elab
  br i1 %t22, label %L651, label %L652
L651:
  call void @example_tls___fin()
  br label %L652
L652:
  %t23 = load i1, ptr @sparrow__tls.elab
  br i1 %t23, label %L653, label %L654
L653:
  call void @sparrow__tls___fin()
  br label %L654
L654:
  %t24 = load i1, ptr @bookmark_api.elab
  br i1 %t24, label %L655, label %L656
L655:
  call void @bookmark_api___fin()
  br label %L656
L656:
  %t25 = load i1, ptr @sparrow__sqlite__migrations.elab
  br i1 %t25, label %L657, label %L658
L657:
  call void @sparrow__sqlite__migrations___fin()
  br label %L658
L658:
  %t26 = load i1, ptr @sparrow__sqlite.elab
  br i1 %t26, label %L659, label %L660
L659:
  call void @sparrow__sqlite___fin()
  br label %L660
L660:
  %t27 = load i1, ptr @sparrow__open_telemetry.elab
  br i1 %t27, label %L661, label %L662
L661:
  call void @sparrow__open_telemetry___fin()
  br label %L662
L662:
  %t28 = load i1, ptr @sparrow__logs.elab
  br i1 %t28, label %L663, label %L664
L663:
  call void @sparrow__logs___fin()
  br label %L664
L664:
  %t29 = load i1, ptr @sparrow__jwt.elab
  br i1 %t29, label %L665, label %L666
L665:
  call void @sparrow__jwt___fin()
  br label %L666
L666:
  %t30 = load i1, ptr @sparrow__io__sockets.elab
  br i1 %t30, label %L667, label %L668
L667:
  call void @sparrow__io__sockets___fin()
  br label %L668
L668:
  %t31 = load i1, ptr @sparrow__io__process.elab
  br i1 %t31, label %L669, label %L670
L669:
  call void @sparrow__io__process___fin()
  br label %L670
L670:
  %t32 = load i1, ptr @sparrow__http__delivery.elab
  br i1 %t32, label %L671, label %L672
L671:
  call void @sparrow__http__delivery___fin()
  br label %L672
L672:
  %t33 = load i1, ptr @sparrow__io__events.elab
  br i1 %t33, label %L673, label %L674
L673:
  call void @sparrow__io__events___fin()
  br label %L674
L674:
  %t34 = load i1, ptr @sparrow__http__log.elab
  br i1 %t34, label %L675, label %L676
L675:
  call void @sparrow__http__log___fin()
  br label %L676
L676:
  %t35 = load i1, ptr @sparrow__http__spans.elab
  br i1 %t35, label %L677, label %L678
L677:
  call void @sparrow__http__spans___fin()
  br label %L678
L678:
  %t36 = load i1, ptr @sparrow__http__routers.elab
  br i1 %t36, label %L679, label %L680
L679:
  call void @sparrow__http__routers___fin()
  br label %L680
L680:
  %t37 = load i1, ptr @sparrow__http__route_patterns.elab
  br i1 %t37, label %L681, label %L682
L681:
  call void @sparrow__http__route_patterns___fin()
  br label %L682
L682:
  %t38 = load i1, ptr @sparrow__http__compression.elab
  br i1 %t38, label %L683, label %L684
L683:
  call void @sparrow__http__compression___fin()
  br label %L684
L684:
  %t39 = load i1, ptr @sparrow__http__compression__pool.elab
  br i1 %t39, label %L685, label %L686
L685:
  call void @sparrow__http__compression__pool___fin()
  br label %L686
L686:
  %t40 = load i1, ptr @sparrow__http__responses.elab
  br i1 %t40, label %L687, label %L688
L687:
  call void @sparrow__http__responses___fin()
  br label %L688
L688:
  %t41 = load i1, ptr @sparrow__http__requests.elab
  br i1 %t41, label %L689, label %L690
L689:
  call void @sparrow__http__requests___fin()
  br label %L690
L690:
  %t42 = load i1, ptr @sparrow__http__http_2.elab
  br i1 %t42, label %L691, label %L692
L691:
  call void @sparrow__http__http_2___fin()
  br label %L692
L692:
  %t43 = load i1, ptr @sparrow__http__parser.elab
  br i1 %t43, label %L693, label %L694
L693:
  call void @sparrow__http__parser___fin()
  br label %L694
L694:
  %t44 = load i1, ptr @sparrow__http__hpack.elab
  br i1 %t44, label %L695, label %L696
L695:
  call void @sparrow__http__hpack___fin()
  br label %L696
L696:
  %t45 = load i1, ptr @sparrow__http__hpack_tables.elab
  br i1 %t45, label %L697, label %L698
L697:
  call void @sparrow__http__hpack_tables___fin()
  br label %L698
L698:
  %t46 = load i1, ptr @sparrow__http__frames.elab
  br i1 %t46, label %L699, label %L700
L699:
  call void @sparrow__http__frames___fin()
  br label %L700
L700:
  %t47 = load i1, ptr @sparrow__http.elab
  br i1 %t47, label %L701, label %L702
L701:
  call void @sparrow__http___fin()
  br label %L702
L702:
  %t48 = load i1, ptr @sparrow__times.elab
  br i1 %t48, label %L703, label %L704
L703:
  call void @sparrow__times___fin()
  br label %L704
L704:
  %t49 = load i1, ptr @sparrow__os.elab
  br i1 %t49, label %L705, label %L706
L705:
  call void @sparrow__os___fin()
  br label %L706
L706:
  %t50 = load i1, ptr @sparrow__migrations.elab
  br i1 %t50, label %L707, label %L708
L707:
  call void @sparrow__migrations___fin()
  br label %L708
L708:
  %t51 = load i1, ptr @sparrow__metrics.elab
  br i1 %t51, label %L709, label %L710
L709:
  call void @sparrow__metrics___fin()
  br label %L710
L710:
  %t52 = load i1, ptr @sparrow__json__builders.elab
  br i1 %t52, label %L711, label %L712
L711:
  call void @sparrow__json__builders___fin()
  br label %L712
L712:
  %t53 = load i1, ptr @sparrow__json__writers.elab
  br i1 %t53, label %L713, label %L714
L713:
  call void @sparrow__json__writers___fin()
  br label %L714
L714:
  %t54 = load i1, ptr @sparrow__json.elab
  br i1 %t54, label %L715, label %L716
L715:
  call void @sparrow__json___fin()
  br label %L716
L716:
  %t55 = load i1, ptr @sparrow__io__posix.elab
  br i1 %t55, label %L717, label %L718
L717:
  call void @sparrow__io__posix___fin()
  br label %L718
L718:
  %t56 = load i1, ptr @sparrow__io__platform.elab
  br i1 %t56, label %L719, label %L720
L719:
  call void @sparrow__io__platform___fin()
  br label %L720
L720:
  %t57 = load i1, ptr @sparrow__io__socket_storage.elab
  br i1 %t57, label %L721, label %L722
L721:
  call void @sparrow__io__socket_storage___fin()
  br label %L722
L722:
  %t58 = load i1, ptr @sparrow__io.elab
  br i1 %t58, label %L723, label %L724
L723:
  call void @sparrow__io___fin()
  br label %L724
L724:
  %t59 = load i1, ptr @sparrow__io__addresses.elab
  br i1 %t59, label %L725, label %L726
L725:
  call void @sparrow__io__addresses___fin()
  br label %L726
L726:
  %t60 = load i1, ptr @sparrow__gzip.elab
  br i1 %t60, label %L727, label %L728
L727:
  call void @sparrow__gzip___fin()
  br label %L728
L728:
  %t61 = load i1, ptr @sparrow__client_wire.elab
  br i1 %t61, label %L729, label %L730
L729:
  call void @sparrow__client_wire___fin()
  br label %L730
L730:
  %t62 = load i1, ptr @sparrow__chunked.elab
  br i1 %t62, label %L731, label %L732
L731:
  call void @sparrow__chunked___fin()
  br label %L732
L732:
  %t63 = load i1, ptr @sparrow__buffers.elab
  br i1 %t63, label %L733, label %L734
L733:
  call void @sparrow__buffers___fin()
  br label %L734
L734:
  %t64 = load i1, ptr @sparrow__encoding.elab
  br i1 %t64, label %L735, label %L736
L735:
  call void @sparrow__encoding___fin()
  br label %L736
L736:
  %t65 = load i1, ptr @sparrow__deflate.elab
  br i1 %t65, label %L737, label %L738
L737:
  call void @sparrow__deflate___fin()
  br label %L738
L738:
  %t66 = load i1, ptr @sparrow__crypto__random.elab
  br i1 %t66, label %L739, label %L740
L739:
  call void @sparrow__crypto__random___fin()
  br label %L740
L740:
  %t67 = load i1, ptr @sparrow__crypto__macs.elab
  br i1 %t67, label %L741, label %L742
L741:
  call void @sparrow__crypto__macs___fin()
  br label %L742
L742:
  %t68 = load i1, ptr @sparrow__crypto__hashes.elab
  br i1 %t68, label %L743, label %L744
L743:
  call void @sparrow__crypto__hashes___fin()
  br label %L744
L744:
  %t69 = load i1, ptr @sparrow__crypto__libcrypto.elab
  br i1 %t69, label %L745, label %L746
L745:
  call void @sparrow__crypto__libcrypto___fin()
  br label %L746
L746:
  %t70 = load i1, ptr @sparrow__crypto.elab
  br i1 %t70, label %L747, label %L748
L747:
  call void @sparrow__crypto___fin()
  br label %L748
L748:
  %t71 = load i1, ptr @sparrow__base64.elab
  br i1 %t71, label %L749, label %L750
L749:
  call void @sparrow__base64___fin()
  br label %L750
L750:
  %t72 = load i1, ptr @sparrow__strings.elab
  br i1 %t72, label %L751, label %L752
L751:
  call void @sparrow__strings___fin()
  br label %L752
L752:
  %t73 = load i1, ptr @text_io.elab
  br i1 %t73, label %L753, label %L754
L753:
  call void @text_io___fin()
  br label %L754
L754:
  %t74 = load i1, ptr @interfaces__c__strings.elab
  br i1 %t74, label %L755, label %L756
L755:
  call void @interfaces__c__strings___fin()
  br label %L756
L756:
  %t75 = load i1, ptr @sparrow.elab
  br i1 %t75, label %L757, label %L758
L757:
  call void @sparrow___fin()
  br label %L758
L758:
  %t76 = load i1, ptr @interfaces__c.elab
  br i1 %t76, label %L759, label %L760
L759:
  call void @interfaces__c___fin()
  br label %L760
L760:
  call void @__ada_sec_stack_drop()
  call void @exit (i32 0)
  ret i32 0
}
define linkonce_odr void @sparrow__http__health___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__servers___fin() {
  ret void
}
define linkonce_odr void @sparrow__client___fin() {
  ret void
}
define linkonce_odr void @example_tls___fin() {
  ret void
}
define linkonce_odr void @sparrow__tls___fin() {
  ret void
}
define linkonce_odr void @bookmark_api___fin() {
  ret void
}
define linkonce_odr void @sparrow__sqlite__migrations___fin() {
  ret void
}
define linkonce_odr void @sparrow__sqlite___fin() {
  ret void
}
define linkonce_odr void @sparrow__open_telemetry___fin() {
  ret void
}
define linkonce_odr void @sparrow__logs___fin() {
  ret void
}
define linkonce_odr void @sparrow__jwt___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__sockets___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__process___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__delivery___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__events___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__log___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__spans___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__routers___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__route_patterns___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__compression___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__compression__pool___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__responses___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__requests___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__http_2___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__parser___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__hpack___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__hpack_tables___fin() {
  ret void
}
define linkonce_odr void @sparrow__http__frames___fin() {
  ret void
}
define linkonce_odr void @sparrow__http___fin() {
  ret void
}
define linkonce_odr void @sparrow__times___fin() {
  ret void
}
define linkonce_odr void @sparrow__os___fin() {
  ret void
}
define linkonce_odr void @sparrow__migrations___fin() {
  ret void
}
define linkonce_odr void @sparrow__metrics___fin() {
  ret void
}
define linkonce_odr void @sparrow__json__builders___fin() {
  ret void
}
define linkonce_odr void @sparrow__json__writers___fin() {
  ret void
}
define linkonce_odr void @sparrow__json___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__posix___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__platform___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__socket_storage___fin() {
  ret void
}
define linkonce_odr void @sparrow__io___fin() {
  ret void
}
define linkonce_odr void @sparrow__io__addresses___fin() {
  ret void
}
define linkonce_odr void @sparrow__gzip___fin() {
  ret void
}
define linkonce_odr void @sparrow__client_wire___fin() {
  ret void
}
define linkonce_odr void @sparrow__chunked___fin() {
  ret void
}
define linkonce_odr void @sparrow__buffers___fin() {
  ret void
}
define linkonce_odr void @sparrow__encoding___fin() {
  ret void
}
define linkonce_odr void @sparrow__deflate___fin() {
  ret void
}
define linkonce_odr void @sparrow__crypto__random___fin() {
  ret void
}
define linkonce_odr void @sparrow__crypto__macs___fin() {
  ret void
}
define linkonce_odr void @sparrow__crypto__hashes___fin() {
  ret void
}
define linkonce_odr void @sparrow__crypto__libcrypto___fin() {
  ret void
}
define linkonce_odr void @sparrow__crypto___fin() {
  ret void
}
define linkonce_odr void @sparrow__base64___fin() {
  ret void
}
define linkonce_odr void @sparrow__strings___fin() {
  ret void
}
define linkonce_odr void @text_io___fin() {
  ret void
}
define linkonce_odr void @interfaces__c__strings___fin() {
  ret void
}
define linkonce_odr void @sparrow___fin() {
  ret void
}
define linkonce_odr void @interfaces__c___fin() {
  ret void
}
@system.elab = linkonce_odr global i1 false
@interfaces__c.elab = linkonce_odr global i1 false
@ada.elab = linkonce_odr global i1 false
@sparrow.elab = linkonce_odr global i1 false
@interfaces__c__strings.elab = linkonce_odr global i1 false
@sparrow__sqlite__per_worker.elab = linkonce_odr global i1 false
@text_io.elab = linkonce_odr global i1 false
@sparrow__strings.elab = linkonce_odr global i1 false
@sparrow__base64.elab = linkonce_odr global i1 false
@sparrow__crypto.elab = linkonce_odr global i1 false
@sparrow__crypto__libcrypto.elab = linkonce_odr global i1 false
@sparrow__crypto__hashes.elab = linkonce_odr global i1 false
@sparrow__crypto__macs.elab = linkonce_odr global i1 false
@sparrow__crypto__random.elab = linkonce_odr global i1 false
@sparrow__deflate.elab = linkonce_odr global i1 false
@sparrow__encoding.elab = linkonce_odr global i1 false
@sparrow__buffers.elab = linkonce_odr global i1 false
@sparrow__chunked.elab = linkonce_odr global i1 false
@sparrow__client_wire.elab = linkonce_odr global i1 false
@sparrow__gzip.elab = linkonce_odr global i1 false
@sparrow__io__addresses.elab = linkonce_odr global i1 false
@sparrow__io.elab = linkonce_odr global i1 false
@sparrow__io__socket_storage.elab = linkonce_odr global i1 false
@sparrow__io__platform.elab = linkonce_odr global i1 false
@sparrow__io__posix.elab = linkonce_odr global i1 false
@sparrow__json.elab = linkonce_odr global i1 false
@sparrow__json__writers.elab = linkonce_odr global i1 false
@sparrow__json__builders.elab = linkonce_odr global i1 false
@sparrow__metrics.elab = linkonce_odr global i1 false
@sparrow__migrations.elab = linkonce_odr global i1 false
@sparrow__os.elab = linkonce_odr global i1 false
@sparrow__times.elab = linkonce_odr global i1 false
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__frames.elab = linkonce_odr global i1 false
@sparrow__http__hpack_tables.elab = linkonce_odr global i1 false
@sparrow__http__hpack.elab = linkonce_odr global i1 false
@sparrow__http__parser.elab = linkonce_odr global i1 false
@sparrow__http__http_2.elab = linkonce_odr global i1 false
@sparrow__http__requests.elab = linkonce_odr global i1 false
@sparrow__http__responses.elab = linkonce_odr global i1 false
@sparrow__http__compression__pool.elab = linkonce_odr global i1 false
@sparrow__http__compression.elab = linkonce_odr global i1 false
@sparrow__http__route_patterns.elab = linkonce_odr global i1 false
@sparrow__http__routers.elab = linkonce_odr global i1 false
@sparrow__http__spans.elab = linkonce_odr global i1 false
@sparrow__http__log.elab = linkonce_odr global i1 false
@sparrow__io__events.elab = linkonce_odr global i1 false
@sparrow__http__delivery.elab = linkonce_odr global i1 false
@sparrow__io__process.elab = linkonce_odr global i1 false
@sparrow__io__sockets.elab = linkonce_odr global i1 false
@sparrow__jwt.elab = linkonce_odr global i1 false
@sparrow__logs.elab = linkonce_odr global i1 false
@sparrow__open_telemetry.elab = linkonce_odr global i1 false
@sparrow__sqlite.elab = linkonce_odr global i1 false
@sparrow__sqlite__migrations.elab = linkonce_odr global i1 false
@bookmark_api.elab = linkonce_odr global i1 false
@sparrow__tls.elab = linkonce_odr global i1 false
@example_tls.elab = linkonce_odr global i1 false
@sparrow__client.elab = linkonce_odr global i1 false
@sparrow__http__servers.elab = linkonce_odr global i1 false
@rest_service.elab = linkonce_odr global i1 false
@sparrow__http__health.elab = linkonce_odr global i1 false
!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 3}
!9 = !{i32 0, i32 -2147483648}
