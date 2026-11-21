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
declare i32 @printf (ptr, ...)
declare i64 @strlen (ptr nocapture)
declare i32 @__gcc_personality_v0 (i32, i32, i64, ptr, ptr)
declare i32 @_Unwind_ForcedUnwind (ptr, ptr, ptr)
declare i64 @_Unwind_GetIPInfo (ptr, ptr)
declare i64 @_Unwind_GetIP (ptr)
declare ptr @_Unwind_Find_FDE (ptr, ptr)
declare void @_Unwind_SetGR (ptr, i32, i64)
declare void @_Unwind_SetIP (ptr, i64)
declare i32 @getrlimit (i32, ptr)
declare ptr @llvm.returnaddress (i32)
declare ptr @llvm.addressofreturnaddress.p0 ()
declare ptr @llvm.stacksave.p0 ()
declare void @llvm.memcpy.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.smul.with.overflow.i64 (i64, i64)
; per-task: current exception, master chain, own control block
@__current_exception = linkonce_odr thread_local(initialexec) global ptr null
; a check that knows why it failed leaves its wording in the pending
; slot; every raise drains that slot into the reported one, so a raise
; from anywhere else clears it rather than inheriting it
@__pending_detail = linkonce_odr thread_local(initialexec) global ptr null
@__reported_detail = linkonce_odr thread_local(initialexec) global ptr null
; stack floor per task; -1 until __ada_stack_check sets it
@__stack_floor = linkonce_odr thread_local(localexec) global i64 -1
; Standard exception identities
@__exc.constraint_error = linkonce_odr constant [17 x i8] c"CONSTRAINT_ERROR\00"
@__exc.storage_error    = linkonce_odr constant [14 x i8] c"STORAGE_ERROR\00"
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
; PROCEDURE Read_Number
  ; [sparrow-http-ranges.adb:7:4]
; ============================================================
define void @sparrow__http__ranges__read_number_s3059434953({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %text_s11959 = alloca {ptr, ptr}
  %symbol__component_s11962 = alloca ptr  ; the component this iteration names
  %t26 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s11959
  %value_s11960 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s11961 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-ranges.adb:9:7]
  ; ASSIGN Value :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t7 = sext i32 %t5 to i64
  store i64 %t7, ptr %value_s11960  ; assignment
  ; [sparrow-http-ranges.adb:10:7]
  ; ASSIGN Valid :=
  %t9 = load {ptr, ptr}, ptr %text_s11959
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
  %t21 = add i32 0, 0
  %t23 = sext i32 %t21 to i64
  %t22 = icmp sgt i64 %t20, %t23
  %t24 = zext i1 %t22 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t24, ptr %valid_s11961  ; assignment
  ; [sparrow-http-ranges.adb:11:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t27 = load {ptr, ptr}, ptr %text_s11959
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t34 = sext i32 %a1.first.31 to i64
  %t35 = sext i32 %a1.last.33 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %Symbol.last = sub i64 %t39, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t39, 0
  br i1 %Symbol.none, label %L6, label %L3, !prof !5  ; -> loop.exit / loop.init
L3:
  store i64 0, ptr %t26
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L4
L4:
  %t44 = load i64, ptr %t26
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t44  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s11962  ; the component this iteration names
  ; [sparrow-http-ranges.adb:12:10]
  ; IF statement
  ; -- evaluate condition
  %t47 = load ptr, ptr %symbol__component_s11962  ; renamed address
  %t46 = load i8, ptr %t47
  %t48 = add i8 0, 48
  %t49 = add i8 0, 57
  %t50 = zext i8 %t46 to i32
  %t51 = zext i8 %t48 to i32
  %t52 = zext i8 %t49 to i32
  %t53 = icmp sge i32 %t50, %t51
  %t54 = icmp sle i32 %t50, %t52
  %t55 = and i1 %t53, %t54
  %t56 = xor i1 %t55, 1
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L8, label %L9  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L8:
  ; [sparrow-http-ranges.adb:13:13]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11961  ; assignment
  ; [sparrow-http-ranges.adb:14:13]
  ; ASSIGN Value :=
  %t61 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t63 = sext i32 %t61 to i64
  store i64 %t63, ptr %value_s11960  ; assignment
  ; [sparrow-http-ranges.adb:15:13]
  ; RETURN from Read_Number
  ret void
L9:
  br label %L7
  ; -- END IF
L7:
  ; [sparrow-http-ranges.adb:17:10]
  ; ASSIGN Value :=
  ; [sparrow-http-ranges.adb:17:20]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t64 = load i64, ptr %value_s11960, !range !7
  %t65 = add i64 0, 4611686018427387904  ; Last'LAST
  %t66 = add i32 0, 9
  %t68 = sext i32 %t66 to i64
  %t69 = sub nsw i64 %t65, %t68  ; wrapping here is erroneous or impossible
  %t70 = add i32 0, 10
  %t72 = sext i32 %t70 to i64
  %t71 = udiv i64 %t69, %t72
  %t73 = icmp sgt i64 %t64, %t71
  %t74 = zext i1 %t73 to i8
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L11, label %L12  ; IF expression condition
L11:
  %t76 = add i64 0, 4611686018427387904  ; Last'LAST
  br label %L13
L13:
  br label %L10
L12:
  %t77 = load i64, ptr %value_s11960, !range !7
  %t78 = add i32 0, 10
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t77, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L14, label %L15, !prof !0
L14:
  br label %L16
L16:
  %t84 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t84)  ; arithmetic overflow
  unreachable
L15:
  %t87 = load ptr, ptr %symbol__component_s11962  ; renamed address
  %t86 = load i8, ptr %t87
  %t88 = zext i8 %t86 to i32
  %t90 = add i8 0, 48
  %t91 = zext i8 %t90 to i32
  %t93 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t88, i32 %t91)
  %t94 = extractvalue {i32, i1} %t93, 0
  %t95 = extractvalue {i32, i1} %t93, 1
  br i1 %t95, label %L17, label %L18, !prof !0
L17:
  br label %L16  ; arithmetic overflow
L18:
  %t97 = sext i32 %t94 to i64
  %t98 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t82, i64 %t97)
  %t99 = extractvalue {i64, i1} %t98, 0
  %t100 = extractvalue {i64, i1} %t98, 1
  br i1 %t100, label %L19, label %L20, !prof !0
L19:
  br label %L16  ; arithmetic overflow
L20:
  br label %L21
L21:
  br label %L10
L10:
  %t101 = phi i64 [ %t76, %L13 ], [ %t99, %L21 ]
  store i64 %t101, ptr %value_s11960  ; assignment
  br label %L5
L5:
  %t103 = icmp eq i64 %t44, %Symbol.last
  br i1 %t103, label %L6, label %L22  ; -> loop.exit / loop.inc
L22:
  %t104 = add nsw i64 %t44, 1
  store i64 %t104, ptr %t26
  br label %L4
L6:
  ret void
}


; ============================================================
; FUNCTION Parse
  ; [sparrow-http-ranges.adb:22:4]
; ============================================================
define i136 @sparrow__http__ranges__parse_s2438834151({ptr, ptr} %p0, i64 %p1) {
entry:
  %header_s11964 = alloca {ptr, ptr}
  %size_s11965 = alloca i64
  %unit_s11966 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %first_s11967 = alloca i32
  %last_s11968 = alloca i32
  %t61 = alloca [17 x i8]  ; record aggregate
  %a.bounds.slot.261 = alloca [2 x i32]  ; bounds for 1 dims
  %t275 = alloca [17 x i8]  ; record aggregate
  %spec_s11969 = alloca {ptr, ptr}
  %a.bounds.slot.334 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.357 = alloca [2 x i32]  ; bounds for 1 dims
  %dash_s11970 = alloca i32
  %index_s11971 = alloca i32  ; loop parameter
  %t389 = alloca [17 x i8]  ; record aggregate
  %t443 = alloca [17 x i8]  ; record aggregate
  %start_text_s11972 = alloca {ptr, ptr}
  %a.bounds.slot.490 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.513 = alloca [2 x i32]  ; bounds for 1 dims
  %end_text_s11973 = alloca {ptr, ptr}
  %a.bounds.slot.547 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.570 = alloca [2 x i32]  ; bounds for 1 dims
  %start_s11974 = alloca i64
  %stop_s11975 = alloca i64
  %start_valid_s11976 = alloca i8, align 4
  %stop_valid_s11977 = alloca i8, align 4
  %t577 = alloca i64  ; copy-in/copy-out temp
  %t580 = alloca i8  ; copy-in/copy-out temp
  %t598 = alloca i64  ; copy-in/copy-out temp
  %t601 = alloca i8  ; copy-in/copy-out temp
  %t640 = alloca [17 x i8]  ; record aggregate
  %t675 = alloca [17 x i8]  ; record aggregate
  %from_s11978 = alloca i64
  %t707 = alloca [17 x i8]  ; record aggregate
  %t761 = alloca [17 x i8]  ; record aggregate
  %t786 = alloca [17 x i8]  ; record aggregate
  %to_s11979 = alloca i64
  %t839 = alloca [17 x i8]  ; record aggregate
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
  store {ptr, ptr} %p0, ptr %header_s11964
  store i64 %p1, ptr %size_s11965
  ; [sparrow-http-ranges.adb:23:7]
  ; CONST Unit : {ptr, ptr}
  %t5 = getelementptr [6 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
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
  br i1 %stack.fits.24, label %L26, label %L25, !prof !1  ; stack extent probe
L25:
  call void @__ada_stack_check(i64 %t19)  ; storage exhaustion check
  br label %L26
L26:
  %t25 = alloca i8, i64 %t19, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t25)
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr %a.data, i64 %t19, i1 false)
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.27
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.28
  %fat.data.29 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.30 = insertvalue {ptr, ptr} %fat.data.29, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat.30, ptr %unit_s11966
  ; [sparrow-http-ranges.adb:24:7]
  ; VAR First : i32
  ; [sparrow-http-ranges.adb:25:7]
  ; VAR Last : i32
  ; [sparrow-http-ranges.adb:27:7]
  ; IF statement
  ; -- evaluate condition
  %t32 = load {ptr, ptr}, ptr %header_s11964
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
  %t44 = add i32 0, 0
  %t46 = sext i32 %t44 to i64
  %t45 = icmp eq i64 %t43, %t46
  %t47 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Lorelse_check30
Lorelse_check30:
  br i1 %t48, label %Lorelse_done29, label %Lorelse_right28
Lorelse_right28:
  %t50 = load {ptr, ptr}, ptr %header_s11964
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = add i32 0, 2147483647  ; Last'LAST
  %t55 = icmp eq i32 %a1.last.53, %t54
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Lorelse_merge31
Lorelse_merge31:
  br label %Lorelse_done29
Lorelse_done29:
  %t58 = phi i1 [ true, %Lorelse_check30 ], [ %t57, %Lorelse_merge31 ]
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L32, label %L33  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L32:
  ; [sparrow-http-ranges.adb:28:10]
  ; RETURN from Parse
  %t62 = getelementptr i8, ptr %t61, i64 0  ; field
  store i8 0, ptr %t62
  %t64 = getelementptr i8, ptr %t61, i64 1  ; field
  %t65 = add i64 0, 0
  %t68 = sext i32 0 to i64
  %t69 = icmp sge i64 %t65, %t68
  %t70 = icmp sle i64 %t65, 4611686018427387904
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L35, label %L34, !prof !1
L34:
  br label %L36
L36:
  %t72 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t72)  ; bound check
  unreachable
L35:
  store i64 %t65, ptr %t64
  %t73 = getelementptr i8, ptr %t61, i64 9  ; field
  %t74 = add i64 0, 0
  %t77 = sext i32 0 to i64
  %t78 = icmp sge i64 %t74, %t77
  %t79 = icmp sle i64 %t74, 4611686018427387904
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L38, label %L37, !prof !1
L37:
  br label %L36  ; bound check
L38:
  store i64 %t74, ptr %t73
  %t81 = load i136, ptr %t61, align 1  ; the result travels in registers
  ret i136 %t81
L33:
  br label %L27
  ; -- END IF
L27:
  ; [sparrow-http-ranges.adb:30:7]
  ; ASSIGN First :=
  %t83 = load {ptr, ptr}, ptr %header_s11964
  %a.bounds.84 = extractvalue {ptr, ptr} %t83, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  store i32 %a1.first.86, ptr %first_s11967  ; assignment
  ; [sparrow-http-ranges.adb:31:7]
  ; ASSIGN Last :=
  %t89 = load {ptr, ptr}, ptr %header_s11964
  %a.bounds.90 = extractvalue {ptr, ptr} %t89, 1
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  store i32 %a1.last.92, ptr %last_s11968  ; assignment
  ; [sparrow-http-ranges.adb:32:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L39
  ; -- loop header (L39)
L39:
  ; -- WHILE condition
  %t95 = load i32, ptr %first_s11967, !range !8
  %t96 = load i32, ptr %last_s11968, !range !9
  %t97 = icmp sle i32 %t95, %t96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br label %Landthen_check44
Landthen_check44:
  br i1 %t99, label %Landthen_right42, label %Landthen_done43
Landthen_right42:
  ; apply Header (symbol)
  %t100 = load {ptr, ptr}, ptr %header_s11964
  %a.data.101 = extractvalue {ptr, ptr} %t100, 0
  %a.bounds.102 = extractvalue {ptr, ptr} %t100, 1
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.102, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.102, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = load i32, ptr %first_s11967, !range !8
  %a.last = sext i32 %t107 to i64
  %t109 = sext i32 %a1.first.104 to i64
  %t110 = sext i32 %a1.last.106 to i64
  %index.offset = sub i64 %a.last, %t109  ; index - first
  %t112 = sub i64 %t110, %t109
  %t113 = add i64 %t112, 1
  %t114 = icmp slt i64 %t113, 1
  %index.room = select i1 %t114, i64 0, i64 %t113  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L45, label %L46, !prof !0
L45:
  br label %L36  ; index check failed
L46:
  %t117 = sext i32 %t107 to i64
  %t118 = sext i32 %a1.first.104 to i64
  %elt.offset = sub nsw i64 %t117, %t118  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.101, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t122 = add i8 0, 32
  %t123 = icmp eq i8 %a.elt, %t122
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br label %Landthen_merge47
Landthen_merge47:
  br label %Landthen_done43
Landthen_done43:
  %t126 = phi i1 [ false, %Landthen_check44 ], [ %t125, %Landthen_merge47 ]
  %t127 = zext i1 %t126 to i8
  %t128 = icmp ne i8 %t127, 0
  br i1 %t128, label %L40, label %L41  ; WHILE cond -> body/exit
  ; -- loop body (L40)
L40:
  ; [sparrow-http-ranges.adb:33:10]
  ; ASSIGN First :=
  %t129 = load i32, ptr %first_s11967, !range !8
  %t130 = add i32 0, 1
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t129, i32 %t130)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L48, label %L49, !prof !0
L48:
  br label %L36  ; arithmetic overflow
L49:
  %t138 = icmp sge i32 %t133, 1
  %t139 = icmp sle i32 %t133, 2147483647
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L51, label %L50, !prof !1
L50:
  br label %L36  ; bound check
L51:
  store i32 %t133, ptr %first_s11967  ; assignment
  ; -- back to loop header
  br label %L39
  ; -- END LOOP (L41)
L41:
  ; [sparrow-http-ranges.adb:35:7]
  ; LOOP (anonymous)
  %iteration.mark.141 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L52
  ; -- loop header (L52)
L52:
  ; -- WHILE condition
  %t142 = load i32, ptr %last_s11968, !range !9
  %t143 = load i32, ptr %first_s11967, !range !8
  %t144 = icmp sge i32 %t142, %t143
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br label %Landthen_check57
Landthen_check57:
  br i1 %t146, label %Landthen_right55, label %Landthen_done56
Landthen_right55:
  ; apply Header (symbol)
  %t147 = load {ptr, ptr}, ptr %header_s11964
  %a.data.148 = extractvalue {ptr, ptr} %t147, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = load i32, ptr %last_s11968, !range !9
  %a.last.155 = sext i32 %t154 to i64
  %t156 = sext i32 %a1.first.151 to i64
  %t157 = sext i32 %a1.last.153 to i64
  %index.offset.158 = sub i64 %a.last.155, %t156  ; index - first
  %t159 = sub i64 %t157, %t156
  %t160 = add i64 %t159, 1
  %t161 = icmp slt i64 %t160, 1
  %index.room.162 = select i1 %t161, i64 0, i64 %t160  ; the elements
  %index.outside.163 = icmp uge i64 %index.offset.158, %index.room.162
  br i1 %index.outside.163, label %L58, label %L59, !prof !0
L58:
  br label %L36  ; index check failed
L59:
  %t164 = sext i32 %t154 to i64
  %t165 = sext i32 %a1.first.151 to i64
  %elt.offset.166 = sub nsw i64 %t164, %t165  ; index - A'FIRST
  %a.elt.addr.167 = getelementptr inbounds i8, ptr %a.data.148, i64 %elt.offset.166  ; &A (I)
  %a.elt.168 = load i8, ptr %a.elt.addr.167  ; A (I)
  %t169 = add i8 0, 32
  %t170 = icmp eq i8 %a.elt.168, %t169
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Landthen_merge60
Landthen_merge60:
  br label %Landthen_done56
Landthen_done56:
  %t173 = phi i1 [ false, %Landthen_check57 ], [ %t172, %Landthen_merge60 ]
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br i1 %t175, label %L53, label %L54  ; WHILE cond -> body/exit
  ; -- loop body (L53)
L53:
  ; [sparrow-http-ranges.adb:36:10]
  ; ASSIGN Last :=
  %t176 = load i32, ptr %last_s11968, !range !9
  %t177 = add i32 0, 1
  %t179 = sub nsw i32 %t176, %t177  ; wrapping here is erroneous or impossible
  %t183 = icmp sge i32 %t179, 0
  %t184 = icmp sle i32 %t179, 2147483647
  %t185 = and i1 %t183, %t184
  br i1 %t185, label %L62, label %L61, !prof !1
L61:
  br label %L36  ; bound check
L62:
  store i32 %t179, ptr %last_s11968  ; assignment
  ; -- back to loop header
  br label %L52
  ; -- END LOOP (L54)
L54:
  ; [sparrow-http-ranges.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  %t186 = load i32, ptr %last_s11968, !range !9
  %t187 = load i32, ptr %first_s11967, !range !8
  %t189 = sub nsw i32 %t186, %t187  ; wrapping here is erroneous or impossible
  %t190 = add i32 0, 1
  %t192 = add nsw i32 %t189, %t190  ; wrapping here is erroneous or impossible
  %t194 = load {ptr, ptr}, ptr %unit_s11966
  %a.bounds.195 = extractvalue {ptr, ptr} %t194, 1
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
  %t206 = add i32 0, 1
  %t208 = sext i32 %t206 to i64
  %t209 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t205, i64 %t208)
  %t210 = extractvalue {i64, i1} %t209, 0
  %t211 = extractvalue {i64, i1} %t209, 1
  br i1 %t211, label %L64, label %L65, !prof !0
L64:
  br label %L36  ; arithmetic overflow
L65:
  %t213 = sext i32 %t192 to i64
  %t212 = icmp slt i64 %t213, %t210
  %t214 = zext i1 %t212 to i8
  %t215 = icmp ne i8 %t214, 0
  br label %Lorelse_check68
Lorelse_check68:
  br i1 %t215, label %Lorelse_done67, label %Lorelse_right66
Lorelse_right66:
  ; apply Equal_Ignoring_Case (function)
  ; apply Header (symbol)
  %t216 = load {ptr, ptr}, ptr %header_s11964
  %a.data.217 = extractvalue {ptr, ptr} %t216, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %t216, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = load i32, ptr %first_s11967, !range !8
  %t224 = load i32, ptr %first_s11967, !range !8
  %t226 = load {ptr, ptr}, ptr %unit_s11966
  %a.bounds.227 = extractvalue {ptr, ptr} %t226, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t232 = sext i32 %a1.first.229 to i64
  %t233 = sext i32 %a1.last.231 to i64
  %t234 = sub i64 %t233, %t232
  %t235 = add i64 %t234, 1
  %t236 = icmp sgt i64 %t232, %t233
  %t237 = select i1 %t236, i64 0, i64 %t235
  %t239 = sext i32 %t224 to i64
  %t240 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t239, i64 %t237)
  %t241 = extractvalue {i64, i1} %t240, 0
  %t242 = extractvalue {i64, i1} %t240, 1
  br i1 %t242, label %L69, label %L70, !prof !0
L69:
  br label %L36  ; arithmetic overflow
L70:
  %t243 = add i32 0, 1
  %t245 = sext i32 %t243 to i64
  %t246 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t241, i64 %t245)
  %t247 = extractvalue {i64, i1} %t246, 0
  %t248 = extractvalue {i64, i1} %t246, 1
  br i1 %t248, label %L71, label %L72, !prof !0
L71:
  br label %L36  ; arithmetic overflow
L72:
  %t249 = trunc i64 %t247 to i32
  %t250 = icmp slt i32 %t223, %a1.first.220
  %t251 = icmp sgt i32 %t223, %a1.last.222
  %t252 = or i1 %t250, %t251
  %t253 = icmp slt i32 %t249, %a1.first.220
  %t254 = or i1 %t252, %t253
  %t255 = icmp sgt i32 %t249, %a1.last.222
  %t256 = or i1 %t254, %t255
  %t257 = icmp sle i32 %t223, %t249
  %t258 = and i1 %t256, %t257
  br i1 %t258, label %L73, label %L74, !prof !0
L73:
  br label %L36  ; slice bound outside array
L74:
  %t259 = sub i32 %t223, %a1.first.220
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.217, i32 %t259  ; &A (slice'FIRST)
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.slot.261, i32 0
  store i32 %t223, ptr %a1.first.addr.262
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.slot.261, i32 1
  store i32 %t249, ptr %a1.last.addr.263
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr %a.bounds.slot.261, 1
  %t266 = load {ptr, ptr}, ptr %unit_s11966
  %t267 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.265, {ptr, ptr} %t266)
  %t269 = icmp ne i8 %t267, 0
  %t270 = xor i1 %t269, 1
  %t268 = zext i1 %t270 to i8
  %t271 = icmp ne i8 %t268, 0
  br label %Lorelse_merge75
Lorelse_merge75:
  br label %Lorelse_done67
Lorelse_done67:
  %t272 = phi i1 [ true, %Lorelse_check68 ], [ %t271, %Lorelse_merge75 ]
  %t273 = zext i1 %t272 to i8
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L76, label %L77  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L76:
  ; [sparrow-http-ranges.adb:41:10]
  ; RETURN from Parse
  %t276 = getelementptr i8, ptr %t275, i64 0  ; field
  store i8 0, ptr %t276
  %t278 = getelementptr i8, ptr %t275, i64 1  ; field
  %t279 = add i64 0, 0
  %t282 = sext i32 0 to i64
  %t283 = icmp sge i64 %t279, %t282
  %t284 = icmp sle i64 %t279, 4611686018427387904
  %t285 = and i1 %t283, %t284
  br i1 %t285, label %L79, label %L78, !prof !1
L78:
  br label %L36  ; bound check
L79:
  store i64 %t279, ptr %t278
  %t286 = getelementptr i8, ptr %t275, i64 9  ; field
  %t287 = add i64 0, 0
  %t290 = sext i32 0 to i64
  %t291 = icmp sge i64 %t287, %t290
  %t292 = icmp sle i64 %t287, 4611686018427387904
  %t293 = and i1 %t291, %t292
  br i1 %t293, label %L81, label %L80, !prof !1
L80:
  br label %L36  ; bound check
L81:
  store i64 %t287, ptr %t286
  %t294 = load i136, ptr %t275, align 1  ; the result travels in registers
  ret i136 %t294
L77:
  br label %L63
  ; -- END IF
L63:
  ; [sparrow-http-ranges.adb:44:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-ranges.adb:45:10]
  ; CONST Spec : {ptr, ptr}
  ; apply Header (symbol)
  %t295 = load {ptr, ptr}, ptr %header_s11964
  %a.data.296 = extractvalue {ptr, ptr} %t295, 0
  %a.bounds.297 = extractvalue {ptr, ptr} %t295, 1
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.297, i32 0
  %a1.first.299 = load i32, ptr %a1.first.addr.298
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.297, i32 1
  %a1.last.301 = load i32, ptr %a1.last.addr.300
  %t302 = load i32, ptr %first_s11967, !range !8
  %t304 = load {ptr, ptr}, ptr %unit_s11966
  %a.bounds.305 = extractvalue {ptr, ptr} %t304, 1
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
  %t317 = sext i32 %t302 to i64
  %t318 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t317, i64 %t315)
  %t319 = extractvalue {i64, i1} %t318, 0
  %t320 = extractvalue {i64, i1} %t318, 1
  br i1 %t320, label %L82, label %L83, !prof !0
L82:
  br label %L36  ; arithmetic overflow
L83:
  %t321 = load i32, ptr %last_s11968, !range !9
  %t322 = trunc i64 %t319 to i32
  %t323 = icmp slt i32 %t322, %a1.first.299
  %t324 = icmp sgt i32 %t322, %a1.last.301
  %t325 = or i1 %t323, %t324
  %t326 = icmp slt i32 %t321, %a1.first.299
  %t327 = or i1 %t325, %t326
  %t328 = icmp sgt i32 %t321, %a1.last.301
  %t329 = or i1 %t327, %t328
  %t330 = icmp sle i32 %t322, %t321
  %t331 = and i1 %t329, %t330
  br i1 %t331, label %L84, label %L85, !prof !0
L84:
  br label %L36  ; slice bound outside array
L85:
  %t332 = sub i32 %t322, %a1.first.299
  %slice.data.333 = getelementptr inbounds [1 x i8], ptr %a.data.296, i32 %t332  ; &A (slice'FIRST)
  %a1.first.addr.335 = getelementptr inbounds i32, ptr %a.bounds.slot.334, i32 0
  store i32 %t322, ptr %a1.first.addr.335
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.slot.334, i32 1
  store i32 %t321, ptr %a1.last.addr.336
  %fat.data.337 = insertvalue {ptr, ptr} undef, ptr %slice.data.333, 0
  %fat.338 = insertvalue {ptr, ptr} %fat.data.337, ptr %a.bounds.slot.334, 1
  %a.data.339 = extractvalue {ptr, ptr} %fat.338, 0
  %a.bounds.340 = extractvalue {ptr, ptr} %fat.338, 1
  %a1.first.addr.341 = getelementptr inbounds i32, ptr %a.bounds.340, i32 0
  %a1.first.342 = load i32, ptr %a1.first.addr.341
  %a1.last.addr.343 = getelementptr inbounds i32, ptr %a.bounds.340, i32 1
  %a1.last.344 = load i32, ptr %a1.last.addr.343
  %t345 = sext i32 %a1.first.342 to i64
  %t346 = sext i32 %a1.last.344 to i64
  %t347 = sub i64 %t346, %t345
  %t348 = add i64 %t347, 1
  %t349 = icmp sgt i64 %t345, %t346
  %t350 = select i1 %t349, i64 0, i64 %t348
  %stack.now.351 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.352 = ptrtoint ptr %stack.now.351 to i64
  %frame.reaches.353 = sub i64 %stack.now.addr.352, %t350  ; where this frame reaches
  %stack.floor.354 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.355 = icmp ugt i64 %frame.reaches.353, %stack.floor.354
  br i1 %stack.fits.355, label %L87, label %L86, !prof !1  ; stack extent probe
L86:
  call void @__ada_stack_check(i64 %t350)  ; storage exhaustion check
  br label %L87
L87:
  %t356 = alloca i8, i64 %t350, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t356)
  call void @llvm.memcpy.p0.p0.i64(ptr %t356, ptr %a.data.339, i64 %t350, i1 false)
  %a1.first.addr.358 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 0
  store i32 %a1.first.342, ptr %a1.first.addr.358
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.slot.357, i32 1
  store i32 %a1.last.344, ptr %a1.last.addr.359
  %fat.data.360 = insertvalue {ptr, ptr} undef, ptr %t356, 0
  %fat.361 = insertvalue {ptr, ptr} %fat.data.360, ptr %a.bounds.slot.357, 1
  store {ptr, ptr} %fat.361, ptr %spec_s11969
  ; [sparrow-http-ranges.adb:46:10]
  ; VAR Dash : i32
  %t362 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t362, ptr %dash_s11970
  ; [sparrow-http-ranges.adb:48:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t363 = load {ptr, ptr}, ptr %spec_s11969
  %a.bounds.364 = extractvalue {ptr, ptr} %t363, 1
  %a1.first.addr.365 = getelementptr inbounds i32, ptr %a.bounds.364, i32 0
  %a1.first.366 = load i32, ptr %a1.first.addr.365
  %a1.last.addr.367 = getelementptr inbounds i32, ptr %a.bounds.364, i32 1
  %a1.last.368 = load i32, ptr %a1.last.addr.367
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.366, %a1.last.368
  br i1 %Index.range.null, label %L91, label %L88, !prof !5  ; -> loop.exit / loop.init
L88:
  store i32 %a1.first.366, ptr %index_s11971
  %iteration.mark.370 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L89
L89:
  %t371 = load i32, ptr %index_s11971
  ; [sparrow-http-ranges.adb:49:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Spec (symbol)
  %t372 = load {ptr, ptr}, ptr %spec_s11969
  %a.data.373 = extractvalue {ptr, ptr} %t372, 0
  %a.bounds.374 = extractvalue {ptr, ptr} %t372, 1
  %a1.first.addr.375 = getelementptr inbounds i32, ptr %a.bounds.374, i32 0
  %a1.first.376 = load i32, ptr %a1.first.addr.375
  %a1.last.addr.377 = getelementptr inbounds i32, ptr %a.bounds.374, i32 1
  %a1.last.378 = load i32, ptr %a1.last.addr.377
  %t379 = load i32, ptr %index_s11971, !range !8
  %t380 = sext i32 %t379 to i64
  %t381 = sext i32 %a1.first.376 to i64
  %elt.offset.382 = sub nsw i64 %t380, %t381  ; index - A'FIRST
  %a.elt.addr.383 = getelementptr inbounds i8, ptr %a.data.373, i64 %elt.offset.382  ; &A (I)
  %a.elt.384 = load i8, ptr %a.elt.addr.383  ; A (I)
  %t385 = add i8 0, 44
  %t386 = icmp eq i8 %a.elt.384, %t385
  %t387 = zext i1 %t386 to i8
  %t388 = icmp ne i8 %t387, 0
  br i1 %t388, label %L93, label %L94  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L93:
  ; [sparrow-http-ranges.adb:50:16]
  ; RETURN from Parse
  %t390 = getelementptr i8, ptr %t389, i64 0  ; field
  store i8 0, ptr %t390
  %t392 = getelementptr i8, ptr %t389, i64 1  ; field
  %t393 = add i64 0, 0
  %t396 = sext i32 0 to i64
  %t397 = icmp sge i64 %t393, %t396
  %t398 = icmp sle i64 %t393, 4611686018427387904
  %t399 = and i1 %t397, %t398
  br i1 %t399, label %L96, label %L95, !prof !1
L95:
  br label %L36  ; bound check
L96:
  store i64 %t393, ptr %t392
  %t400 = getelementptr i8, ptr %t389, i64 9  ; field
  %t401 = add i64 0, 0
  %t404 = sext i32 0 to i64
  %t405 = icmp sge i64 %t401, %t404
  %t406 = icmp sle i64 %t401, 4611686018427387904
  %t407 = and i1 %t405, %t406
  br i1 %t407, label %L98, label %L97, !prof !1
L97:
  br label %L36  ; bound check
L98:
  store i64 %t401, ptr %t400
  %t408 = load i136, ptr %t389, align 1  ; the result travels in registers
  ret i136 %t408

  ; -- ELSIF #1
  ; [sparrow-http-ranges.adb:51:13]
L94:
  ; apply Spec (symbol)
  %t409 = load {ptr, ptr}, ptr %spec_s11969
  %a.data.410 = extractvalue {ptr, ptr} %t409, 0
  %a.bounds.411 = extractvalue {ptr, ptr} %t409, 1
  %a1.first.addr.412 = getelementptr inbounds i32, ptr %a.bounds.411, i32 0
  %a1.first.413 = load i32, ptr %a1.first.addr.412
  %a1.last.addr.414 = getelementptr inbounds i32, ptr %a.bounds.411, i32 1
  %a1.last.415 = load i32, ptr %a1.last.addr.414
  %t416 = load i32, ptr %index_s11971, !range !8
  %t417 = sext i32 %t416 to i64
  %t418 = sext i32 %a1.first.413 to i64
  %elt.offset.419 = sub nsw i64 %t417, %t418  ; index - A'FIRST
  %a.elt.addr.420 = getelementptr inbounds i8, ptr %a.data.410, i64 %elt.offset.419  ; &A (I)
  %a.elt.421 = load i8, ptr %a.elt.addr.420  ; A (I)
  %t422 = add i8 0, 45
  %t423 = icmp eq i8 %a.elt.421, %t422
  %t424 = zext i1 %t423 to i8
  %t425 = icmp ne i8 %t424, 0
  br label %Landthen_check101
Landthen_check101:
  br i1 %t425, label %Landthen_right99, label %Landthen_done100
Landthen_right99:
  %t426 = load i32, ptr %dash_s11970, !range !9
  %t427 = add i32 0, 0
  %t428 = icmp eq i32 %t426, %t427
  %t429 = zext i1 %t428 to i8
  %t430 = icmp ne i8 %t429, 0
  br label %Landthen_merge102
Landthen_merge102:
  br label %Landthen_done100
Landthen_done100:
  %t431 = phi i1 [ false, %Landthen_check101 ], [ %t430, %Landthen_merge102 ]
  %t432 = zext i1 %t431 to i8
  %t433 = icmp ne i8 %t432, 0
  br i1 %t433, label %L103, label %L104  ; ELSIF cond
L103:
  ; [sparrow-http-ranges.adb:52:16]
  ; ASSIGN Dash :=
  %t434 = load i32, ptr %index_s11971, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t434, ptr %dash_s11970  ; assignment
  br label %L92
L104:
  br label %L92
  ; -- END IF
L92:
  br label %L90
L90:
  %Index.at.last = icmp eq i32 %t371, %a1.last.368
  br i1 %Index.at.last, label %L91, label %L105  ; -> loop.exit / loop.inc
L105:
  %t437 = add nsw i32 %t371, 1
  store i32 %t437, ptr %index_s11971
  br label %L89
L91:
  ; [sparrow-http-ranges.adb:55:10]
  ; IF statement
  ; -- evaluate condition
  %t438 = load i32, ptr %dash_s11970, !range !9
  %t439 = add i32 0, 0
  %t440 = icmp eq i32 %t438, %t439
  %t441 = zext i1 %t440 to i8
  %t442 = icmp ne i8 %t441, 0
  br i1 %t442, label %L107, label %L108  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L107:
  ; [sparrow-http-ranges.adb:56:13]
  ; RETURN from Parse
  %t444 = getelementptr i8, ptr %t443, i64 0  ; field
  store i8 0, ptr %t444
  %t446 = getelementptr i8, ptr %t443, i64 1  ; field
  %t447 = add i64 0, 0
  %t450 = sext i32 0 to i64
  %t451 = icmp sge i64 %t447, %t450
  %t452 = icmp sle i64 %t447, 4611686018427387904
  %t453 = and i1 %t451, %t452
  br i1 %t453, label %L110, label %L109, !prof !1
L109:
  br label %L36  ; bound check
L110:
  store i64 %t447, ptr %t446
  %t454 = getelementptr i8, ptr %t443, i64 9  ; field
  %t455 = add i64 0, 0
  %t458 = sext i32 0 to i64
  %t459 = icmp sge i64 %t455, %t458
  %t460 = icmp sle i64 %t455, 4611686018427387904
  %t461 = and i1 %t459, %t460
  br i1 %t461, label %L112, label %L111, !prof !1
L111:
  br label %L36  ; bound check
L112:
  store i64 %t455, ptr %t454
  %t462 = load i136, ptr %t443, align 1  ; the result travels in registers
  ret i136 %t462
L108:
  br label %L106
  ; -- END IF
L106:
  ; [sparrow-http-ranges.adb:59:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-ranges.adb:60:13]
  ; CONST Start_Text : {ptr, ptr}
  ; apply Spec (symbol)
  %t463 = load {ptr, ptr}, ptr %spec_s11969
  %a.data.464 = extractvalue {ptr, ptr} %t463, 0
  %a.bounds.465 = extractvalue {ptr, ptr} %t463, 1
  %a1.first.addr.466 = getelementptr inbounds i32, ptr %a.bounds.465, i32 0
  %a1.first.467 = load i32, ptr %a1.first.addr.466
  %a1.last.addr.468 = getelementptr inbounds i32, ptr %a.bounds.465, i32 1
  %a1.last.469 = load i32, ptr %a1.last.addr.468
  %t471 = load {ptr, ptr}, ptr %spec_s11969
  %a.bounds.472 = extractvalue {ptr, ptr} %t471, 1
  %a1.first.addr.473 = getelementptr inbounds i32, ptr %a.bounds.472, i32 0
  %a1.first.474 = load i32, ptr %a1.first.addr.473
  %t475 = load i32, ptr %dash_s11970, !range !9
  %t476 = add i32 0, 1
  %t478 = sub nsw i32 %t475, %t476  ; wrapping here is erroneous or impossible
  %t479 = icmp slt i32 %a1.first.474, %a1.first.467
  %t480 = icmp sgt i32 %a1.first.474, %a1.last.469
  %t481 = or i1 %t479, %t480
  %t482 = icmp slt i32 %t478, %a1.first.467
  %t483 = or i1 %t481, %t482
  %t484 = icmp sgt i32 %t478, %a1.last.469
  %t485 = or i1 %t483, %t484
  %t486 = icmp sle i32 %a1.first.474, %t478
  %t487 = and i1 %t485, %t486
  br i1 %t487, label %L113, label %L114, !prof !0
L113:
  br label %L36  ; slice bound outside array
L114:
  %t488 = sub i32 %a1.first.474, %a1.first.467
  %slice.data.489 = getelementptr inbounds [1 x i8], ptr %a.data.464, i32 %t488  ; &A (slice'FIRST)
  %a1.first.addr.491 = getelementptr inbounds i32, ptr %a.bounds.slot.490, i32 0
  store i32 %a1.first.474, ptr %a1.first.addr.491
  %a1.last.addr.492 = getelementptr inbounds i32, ptr %a.bounds.slot.490, i32 1
  store i32 %t478, ptr %a1.last.addr.492
  %fat.data.493 = insertvalue {ptr, ptr} undef, ptr %slice.data.489, 0
  %fat.494 = insertvalue {ptr, ptr} %fat.data.493, ptr %a.bounds.slot.490, 1
  %a.data.495 = extractvalue {ptr, ptr} %fat.494, 0
  %a.bounds.496 = extractvalue {ptr, ptr} %fat.494, 1
  %a1.first.addr.497 = getelementptr inbounds i32, ptr %a.bounds.496, i32 0
  %a1.first.498 = load i32, ptr %a1.first.addr.497
  %a1.last.addr.499 = getelementptr inbounds i32, ptr %a.bounds.496, i32 1
  %a1.last.500 = load i32, ptr %a1.last.addr.499
  %t501 = sext i32 %a1.first.498 to i64
  %t502 = sext i32 %a1.last.500 to i64
  %t503 = sub i64 %t502, %t501
  %t504 = add i64 %t503, 1
  %t505 = icmp sgt i64 %t501, %t502
  %t506 = select i1 %t505, i64 0, i64 %t504
  %stack.now.507 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.508 = ptrtoint ptr %stack.now.507 to i64
  %frame.reaches.509 = sub i64 %stack.now.addr.508, %t506  ; where this frame reaches
  %stack.floor.510 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.511 = icmp ugt i64 %frame.reaches.509, %stack.floor.510
  br i1 %stack.fits.511, label %L116, label %L115, !prof !1  ; stack extent probe
L115:
  call void @__ada_stack_check(i64 %t506)  ; storage exhaustion check
  br label %L116
L116:
  %t512 = alloca i8, i64 %t506, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t512)
  call void @llvm.memcpy.p0.p0.i64(ptr %t512, ptr %a.data.495, i64 %t506, i1 false)
  %a1.first.addr.514 = getelementptr inbounds i32, ptr %a.bounds.slot.513, i32 0
  store i32 %a1.first.498, ptr %a1.first.addr.514
  %a1.last.addr.515 = getelementptr inbounds i32, ptr %a.bounds.slot.513, i32 1
  store i32 %a1.last.500, ptr %a1.last.addr.515
  %fat.data.516 = insertvalue {ptr, ptr} undef, ptr %t512, 0
  %fat.517 = insertvalue {ptr, ptr} %fat.data.516, ptr %a.bounds.slot.513, 1
  store {ptr, ptr} %fat.517, ptr %start_text_s11972
  ; [sparrow-http-ranges.adb:61:13]
  ; CONST End_Text : {ptr, ptr}
  ; apply Spec (symbol)
  %t518 = load {ptr, ptr}, ptr %spec_s11969
  %a.data.519 = extractvalue {ptr, ptr} %t518, 0
  %a.bounds.520 = extractvalue {ptr, ptr} %t518, 1
  %a1.first.addr.521 = getelementptr inbounds i32, ptr %a.bounds.520, i32 0
  %a1.first.522 = load i32, ptr %a1.first.addr.521
  %a1.last.addr.523 = getelementptr inbounds i32, ptr %a.bounds.520, i32 1
  %a1.last.524 = load i32, ptr %a1.last.addr.523
  %t525 = load i32, ptr %dash_s11970, !range !9
  %t526 = add i32 0, 1
  %t528 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t525, i32 %t526)
  %t529 = extractvalue {i32, i1} %t528, 0
  %t530 = extractvalue {i32, i1} %t528, 1
  br i1 %t530, label %L117, label %L118, !prof !0
L117:
  br label %L36  ; arithmetic overflow
L118:
  %t532 = load {ptr, ptr}, ptr %spec_s11969
  %a.bounds.533 = extractvalue {ptr, ptr} %t532, 1
  %a1.last.addr.534 = getelementptr inbounds i32, ptr %a.bounds.533, i32 1
  %a1.last.535 = load i32, ptr %a1.last.addr.534
  %t536 = icmp slt i32 %t529, %a1.first.522
  %t537 = icmp sgt i32 %t529, %a1.last.524
  %t538 = or i1 %t536, %t537
  %t539 = icmp slt i32 %a1.last.535, %a1.first.522
  %t540 = or i1 %t538, %t539
  %t541 = icmp sgt i32 %a1.last.535, %a1.last.524
  %t542 = or i1 %t540, %t541
  %t543 = icmp sle i32 %t529, %a1.last.535
  %t544 = and i1 %t542, %t543
  br i1 %t544, label %L119, label %L120, !prof !0
L119:
  br label %L36  ; slice bound outside array
L120:
  %t545 = sub i32 %t529, %a1.first.522
  %slice.data.546 = getelementptr inbounds [1 x i8], ptr %a.data.519, i32 %t545  ; &A (slice'FIRST)
  %a1.first.addr.548 = getelementptr inbounds i32, ptr %a.bounds.slot.547, i32 0
  store i32 %t529, ptr %a1.first.addr.548
  %a1.last.addr.549 = getelementptr inbounds i32, ptr %a.bounds.slot.547, i32 1
  store i32 %a1.last.535, ptr %a1.last.addr.549
  %fat.data.550 = insertvalue {ptr, ptr} undef, ptr %slice.data.546, 0
  %fat.551 = insertvalue {ptr, ptr} %fat.data.550, ptr %a.bounds.slot.547, 1
  %a.data.552 = extractvalue {ptr, ptr} %fat.551, 0
  %a.bounds.553 = extractvalue {ptr, ptr} %fat.551, 1
  %a1.first.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 0
  %a1.first.555 = load i32, ptr %a1.first.addr.554
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.557 = load i32, ptr %a1.last.addr.556
  %t558 = sext i32 %a1.first.555 to i64
  %t559 = sext i32 %a1.last.557 to i64
  %t560 = sub i64 %t559, %t558
  %t561 = add i64 %t560, 1
  %t562 = icmp sgt i64 %t558, %t559
  %t563 = select i1 %t562, i64 0, i64 %t561
  %stack.now.564 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.565 = ptrtoint ptr %stack.now.564 to i64
  %frame.reaches.566 = sub i64 %stack.now.addr.565, %t563  ; where this frame reaches
  %stack.floor.567 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.568 = icmp ugt i64 %frame.reaches.566, %stack.floor.567
  br i1 %stack.fits.568, label %L122, label %L121, !prof !1  ; stack extent probe
L121:
  call void @__ada_stack_check(i64 %t563)  ; storage exhaustion check
  br label %L122
L122:
  %t569 = alloca i8, i64 %t563, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t569)
  call void @llvm.memcpy.p0.p0.i64(ptr %t569, ptr %a.data.552, i64 %t563, i1 false)
  %a1.first.addr.571 = getelementptr inbounds i32, ptr %a.bounds.slot.570, i32 0
  store i32 %a1.first.555, ptr %a1.first.addr.571
  %a1.last.addr.572 = getelementptr inbounds i32, ptr %a.bounds.slot.570, i32 1
  store i32 %a1.last.557, ptr %a1.last.addr.572
  %fat.data.573 = insertvalue {ptr, ptr} undef, ptr %t569, 0
  %fat.574 = insertvalue {ptr, ptr} %fat.data.573, ptr %a.bounds.slot.570, 1
  store {ptr, ptr} %fat.574, ptr %end_text_s11973
  ; [sparrow-http-ranges.adb:62:13]
  ; VAR Start : i64
  ; VAR Stop : i64
  ; [sparrow-http-ranges.adb:63:13]
  ; VAR Start_Valid : i8
  ; VAR Stop_Valid : i8
  ; [sparrow-http-ranges.adb:65:13]
  ; CALL Read_Number
  ; apply Read_Number (procedure)
  %t575 = load {ptr, ptr}, ptr %start_text_s11972
  %t578 = load i64, ptr %start_s11974
  store i64 %t578, ptr %t577  ; copy-in
  %t581 = load i8, ptr %start_valid_s11976
  store i8 %t581, ptr %t580  ; copy-in
  call void @sparrow__http__ranges__read_number_s3059434953({ptr, ptr} %t575, ptr %t577, ptr %t580)
  %t582 = load i64, ptr %t577  ; copy-out
  %t585 = sext i32 0 to i64
  %t586 = icmp sge i64 %t582, %t585
  %t587 = icmp sle i64 %t582, 4611686018427387904
  %t588 = and i1 %t586, %t587
  br i1 %t588, label %L124, label %L123, !prof !1
L123:
  br label %L36  ; bound check
L124:
  store i64 %t582, ptr %start_s11974  ; OUT param copy-back
  %t589 = load i8, ptr %t580  ; copy-out
  %t592 = sext i8 %t589 to i32
  %t593 = icmp sge i32 %t592, 0
  %t594 = icmp sle i32 %t592, 1
  %t595 = and i1 %t593, %t594
  br i1 %t595, label %L126, label %L125, !prof !1
L125:
  br label %L36  ; bound check
L126:
  store i8 %t589, ptr %start_valid_s11976  ; OUT param copy-back
  ; [sparrow-http-ranges.adb:66:13]
  ; CALL Read_Number
  ; apply Read_Number (procedure)
  %t596 = load {ptr, ptr}, ptr %end_text_s11973
  %t599 = load i64, ptr %stop_s11975
  store i64 %t599, ptr %t598  ; copy-in
  %t602 = load i8, ptr %stop_valid_s11977
  store i8 %t602, ptr %t601  ; copy-in
  call void @sparrow__http__ranges__read_number_s3059434953({ptr, ptr} %t596, ptr %t598, ptr %t601)
  %t603 = load i64, ptr %t598  ; copy-out
  %t606 = sext i32 0 to i64
  %t607 = icmp sge i64 %t603, %t606
  %t608 = icmp sle i64 %t603, 4611686018427387904
  %t609 = and i1 %t607, %t608
  br i1 %t609, label %L128, label %L127, !prof !1
L127:
  br label %L36  ; bound check
L128:
  store i64 %t603, ptr %stop_s11975  ; OUT param copy-back
  %t610 = load i8, ptr %t601  ; copy-out
  %t613 = sext i8 %t610 to i32
  %t614 = icmp sge i32 %t613, 0
  %t615 = icmp sle i32 %t613, 1
  %t616 = and i1 %t614, %t615
  br i1 %t616, label %L130, label %L129, !prof !1
L129:
  br label %L36  ; bound check
L130:
  store i8 %t610, ptr %stop_valid_s11977  ; OUT param copy-back
  ; [sparrow-http-ranges.adb:67:13]
  ; IF statement
  ; -- evaluate condition
  %t618 = load {ptr, ptr}, ptr %start_text_s11972
  %a.bounds.619 = extractvalue {ptr, ptr} %t618, 1
  %a1.first.addr.620 = getelementptr inbounds i32, ptr %a.bounds.619, i32 0
  %a1.first.621 = load i32, ptr %a1.first.addr.620
  %a1.last.addr.622 = getelementptr inbounds i32, ptr %a.bounds.619, i32 1
  %a1.last.623 = load i32, ptr %a1.last.addr.622
  %t624 = sext i32 %a1.first.621 to i64
  %t625 = sext i32 %a1.last.623 to i64
  %t626 = sub i64 %t625, %t624
  %t627 = add i64 %t626, 1
  %t628 = icmp sgt i64 %t624, %t625
  %t629 = select i1 %t628, i64 0, i64 %t627
  %t630 = add i32 0, 0
  %t632 = sext i32 %t630 to i64
  %t631 = icmp eq i64 %t629, %t632
  %t633 = zext i1 %t631 to i8
  %t634 = icmp ne i8 %t633, 0
  br i1 %t634, label %L132, label %L133  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L132:
  ; [sparrow-http-ranges.adb:69:16]
  ; IF statement
  ; -- evaluate condition
  %t635 = load i8, ptr %stop_valid_s11977
  %t637 = icmp ne i8 %t635, 0
  %t638 = xor i1 %t637, 1
  %t636 = zext i1 %t638 to i8
  %t639 = icmp ne i8 %t636, 0
  br i1 %t639, label %L135, label %L136  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L135:
  ; [sparrow-http-ranges.adb:70:19]
  ; RETURN from Parse
  %t641 = getelementptr i8, ptr %t640, i64 0  ; field
  store i8 0, ptr %t641
  %t643 = getelementptr i8, ptr %t640, i64 1  ; field
  %t644 = add i64 0, 0
  %t647 = sext i32 0 to i64
  %t648 = icmp sge i64 %t644, %t647
  %t649 = icmp sle i64 %t644, 4611686018427387904
  %t650 = and i1 %t648, %t649
  br i1 %t650, label %L138, label %L137, !prof !1
L137:
  br label %L36  ; bound check
L138:
  store i64 %t644, ptr %t643
  %t651 = getelementptr i8, ptr %t640, i64 9  ; field
  %t652 = add i64 0, 0
  %t655 = sext i32 0 to i64
  %t656 = icmp sge i64 %t652, %t655
  %t657 = icmp sle i64 %t652, 4611686018427387904
  %t658 = and i1 %t656, %t657
  br i1 %t658, label %L140, label %L139, !prof !1
L139:
  br label %L36  ; bound check
L140:
  store i64 %t652, ptr %t651
  %t659 = load i136, ptr %t640, align 1  ; the result travels in registers
  ret i136 %t659

  ; -- ELSIF #1
  ; [sparrow-http-ranges.adb:71:16]
L136:
  %t660 = load i64, ptr %stop_s11975
  %t661 = add i32 0, 0
  %t663 = sext i32 %t661 to i64
  %t662 = icmp eq i64 %t660, %t663
  %t664 = zext i1 %t662 to i8
  %t665 = icmp ne i8 %t664, 0
  br label %Lorelse_check143
Lorelse_check143:
  br i1 %t665, label %Lorelse_done142, label %Lorelse_right141
Lorelse_right141:
  %t666 = load i64, ptr %size_s11965, !range !7
  %t667 = add i32 0, 0
  %t669 = sext i32 %t667 to i64
  %t668 = icmp eq i64 %t666, %t669
  %t670 = zext i1 %t668 to i8
  %t671 = icmp ne i8 %t670, 0
  br label %Lorelse_merge144
Lorelse_merge144:
  br label %Lorelse_done142
Lorelse_done142:
  %t672 = phi i1 [ true, %Lorelse_check143 ], [ %t671, %Lorelse_merge144 ]
  %t673 = zext i1 %t672 to i8
  %t674 = icmp ne i8 %t673, 0
  br i1 %t674, label %L145, label %L146  ; ELSIF cond
L145:
  ; [sparrow-http-ranges.adb:72:19]
  ; RETURN from Parse
  %t676 = getelementptr i8, ptr %t675, i64 0  ; field
  store i8 2, ptr %t676
  %t678 = getelementptr i8, ptr %t675, i64 1  ; field
  %t679 = add i64 0, 0
  %t682 = sext i32 0 to i64
  %t683 = icmp sge i64 %t679, %t682
  %t684 = icmp sle i64 %t679, 4611686018427387904
  %t685 = and i1 %t683, %t684
  br i1 %t685, label %L148, label %L147, !prof !1
L147:
  br label %L36  ; bound check
L148:
  store i64 %t679, ptr %t678
  %t686 = getelementptr i8, ptr %t675, i64 9  ; field
  %t687 = add i64 0, 0
  %t690 = sext i32 0 to i64
  %t691 = icmp sge i64 %t687, %t690
  %t692 = icmp sle i64 %t687, 4611686018427387904
  %t693 = and i1 %t691, %t692
  br i1 %t693, label %L150, label %L149, !prof !1
L149:
  br label %L36  ; bound check
L150:
  store i64 %t687, ptr %t686
  %t694 = load i136, ptr %t675, align 1  ; the result travels in registers
  ret i136 %t694
L146:
  br label %L134
  ; -- END IF
L134:
  ; [sparrow-http-ranges.adb:74:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-ranges.adb:75:19]
  ; CONST From : i64
  ; [sparrow-http-ranges.adb:75:50]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t695 = load i64, ptr %stop_s11975
  %t696 = load i64, ptr %size_s11965, !range !7
  %t697 = icmp sge i64 %t695, %t696
  %t698 = zext i1 %t697 to i8
  %t699 = icmp ne i8 %t698, 0
  br i1 %t699, label %L152, label %L153  ; IF expression condition
L152:
  %t700 = add i32 0, 0
  %t701 = sext i32 %t700 to i64
  br label %L154
L154:
  br label %L151
L153:
  %t702 = load i64, ptr %size_s11965, !range !7
  %t703 = load i64, ptr %stop_s11975
  %t705 = sub nsw i64 %t702, %t703  ; wrapping here is erroneous or impossible
  br label %L155
L155:
  br label %L151
L151:
  %t706 = phi i64 [ %t701, %L154 ], [ %t705, %L155 ]
  store i64 %t706, ptr %from_s11978
  ; [sparrow-http-ranges.adb:77:19]
  ; RETURN from Parse
  %t708 = getelementptr i8, ptr %t707, i64 0  ; field
  store i8 1, ptr %t708
  %t710 = getelementptr i8, ptr %t707, i64 1  ; field
  %t711 = load i64, ptr %from_s11978, !range !7
  store i64 %t711, ptr %t710
  %t712 = getelementptr i8, ptr %t707, i64 9  ; field
  %t713 = load i64, ptr %size_s11965, !range !7
  %t714 = add i32 0, 1
  %t716 = sext i32 %t714 to i64
  %t717 = sub nsw i64 %t713, %t716  ; wrapping here is erroneous or impossible
  store i64 %t717, ptr %t712
  %t718 = load i136, ptr %t707, align 1  ; the result travels in registers
  ret i136 %t718

  ; -- ELSIF #1
  ; [sparrow-http-ranges.adb:79:13]
L133:
  %t719 = load i8, ptr %start_valid_s11976
  %t721 = icmp ne i8 %t719, 0
  %t722 = xor i1 %t721, 1
  %t720 = zext i1 %t722 to i8
  %t723 = icmp ne i8 %t720, 0
  br label %Lorelse_check158
Lorelse_check158:
  br i1 %t723, label %Lorelse_done157, label %Lorelse_right156
Lorelse_right156:
  %t725 = load {ptr, ptr}, ptr %end_text_s11973
  %a.bounds.726 = extractvalue {ptr, ptr} %t725, 1
  %a1.first.addr.727 = getelementptr inbounds i32, ptr %a.bounds.726, i32 0
  %a1.first.728 = load i32, ptr %a1.first.addr.727
  %a1.last.addr.729 = getelementptr inbounds i32, ptr %a.bounds.726, i32 1
  %a1.last.730 = load i32, ptr %a1.last.addr.729
  %t731 = sext i32 %a1.first.728 to i64
  %t732 = sext i32 %a1.last.730 to i64
  %t733 = sub i64 %t732, %t731
  %t734 = add i64 %t733, 1
  %t735 = icmp sgt i64 %t731, %t732
  %t736 = select i1 %t735, i64 0, i64 %t734
  %t737 = add i32 0, 0
  %t739 = sext i32 %t737 to i64
  %t738 = icmp sgt i64 %t736, %t739
  %t740 = zext i1 %t738 to i8
  %t741 = icmp ne i8 %t740, 0
  br label %Landthen_check161
Landthen_check161:
  br i1 %t741, label %Landthen_right159, label %Landthen_done160
Landthen_right159:
  %t742 = load i8, ptr %stop_valid_s11977
  %t744 = icmp ne i8 %t742, 0
  %t745 = xor i1 %t744, 1
  %t743 = zext i1 %t745 to i8
  %t746 = icmp ne i8 %t743, 0
  br label %Lorelse_check164
Lorelse_check164:
  br i1 %t746, label %Lorelse_done163, label %Lorelse_right162
Lorelse_right162:
  %t747 = load i64, ptr %stop_s11975
  %t748 = load i64, ptr %start_s11974
  %t749 = icmp slt i64 %t747, %t748
  %t750 = zext i1 %t749 to i8
  %t751 = icmp ne i8 %t750, 0
  br label %Lorelse_merge165
Lorelse_merge165:
  br label %Lorelse_done163
Lorelse_done163:
  %t752 = phi i1 [ true, %Lorelse_check164 ], [ %t751, %Lorelse_merge165 ]
  %t753 = zext i1 %t752 to i8
  %t754 = icmp ne i8 %t753, 0
  br label %Landthen_merge166
Landthen_merge166:
  br label %Landthen_done160
Landthen_done160:
  %t755 = phi i1 [ false, %Landthen_check161 ], [ %t754, %Landthen_merge166 ]
  %t756 = zext i1 %t755 to i8
  %t757 = icmp ne i8 %t756, 0
  br label %Lorelse_merge167
Lorelse_merge167:
  br label %Lorelse_done157
Lorelse_done157:
  %t758 = phi i1 [ true, %Lorelse_check158 ], [ %t757, %Lorelse_merge167 ]
  %t759 = zext i1 %t758 to i8
  %t760 = icmp ne i8 %t759, 0
  br i1 %t760, label %L168, label %L169  ; ELSIF cond
L168:
  ; [sparrow-http-ranges.adb:80:16]
  ; RETURN from Parse
  %t762 = getelementptr i8, ptr %t761, i64 0  ; field
  store i8 0, ptr %t762
  %t764 = getelementptr i8, ptr %t761, i64 1  ; field
  %t765 = add i64 0, 0
  %t768 = sext i32 0 to i64
  %t769 = icmp sge i64 %t765, %t768
  %t770 = icmp sle i64 %t765, 4611686018427387904
  %t771 = and i1 %t769, %t770
  br i1 %t771, label %L171, label %L170, !prof !1
L170:
  br label %L36  ; bound check
L171:
  store i64 %t765, ptr %t764
  %t772 = getelementptr i8, ptr %t761, i64 9  ; field
  %t773 = add i64 0, 0
  %t776 = sext i32 0 to i64
  %t777 = icmp sge i64 %t773, %t776
  %t778 = icmp sle i64 %t773, 4611686018427387904
  %t779 = and i1 %t777, %t778
  br i1 %t779, label %L173, label %L172, !prof !1
L172:
  br label %L36  ; bound check
L173:
  store i64 %t773, ptr %t772
  %t780 = load i136, ptr %t761, align 1  ; the result travels in registers
  ret i136 %t780

  ; -- ELSIF #2
  ; [sparrow-http-ranges.adb:81:13]
L169:
  %t781 = load i64, ptr %start_s11974
  %t782 = load i64, ptr %size_s11965, !range !7
  %t783 = icmp sge i64 %t781, %t782
  %t784 = zext i1 %t783 to i8
  %t785 = icmp ne i8 %t784, 0
  br i1 %t785, label %L174, label %L175  ; ELSIF cond
L174:
  ; [sparrow-http-ranges.adb:82:16]
  ; RETURN from Parse
  %t787 = getelementptr i8, ptr %t786, i64 0  ; field
  store i8 2, ptr %t787
  %t789 = getelementptr i8, ptr %t786, i64 1  ; field
  %t790 = add i64 0, 0
  %t793 = sext i32 0 to i64
  %t794 = icmp sge i64 %t790, %t793
  %t795 = icmp sle i64 %t790, 4611686018427387904
  %t796 = and i1 %t794, %t795
  br i1 %t796, label %L177, label %L176, !prof !1
L176:
  br label %L36  ; bound check
L177:
  store i64 %t790, ptr %t789
  %t797 = getelementptr i8, ptr %t786, i64 9  ; field
  %t798 = add i64 0, 0
  %t801 = sext i32 0 to i64
  %t802 = icmp sge i64 %t798, %t801
  %t803 = icmp sle i64 %t798, 4611686018427387904
  %t804 = and i1 %t802, %t803
  br i1 %t804, label %L179, label %L178, !prof !1
L178:
  br label %L36  ; bound check
L179:
  store i64 %t798, ptr %t797
  %t805 = load i136, ptr %t786, align 1  ; the result travels in registers
  ret i136 %t805
L175:
  br label %L131
  ; -- END IF
L131:
  ; [sparrow-http-ranges.adb:84:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-ranges.adb:85:16]
  ; CONST To : i64
  ; [sparrow-http-ranges.adb:85:45]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t807 = load {ptr, ptr}, ptr %end_text_s11973
  %a.bounds.808 = extractvalue {ptr, ptr} %t807, 1
  %a1.first.addr.809 = getelementptr inbounds i32, ptr %a.bounds.808, i32 0
  %a1.first.810 = load i32, ptr %a1.first.addr.809
  %a1.last.addr.811 = getelementptr inbounds i32, ptr %a.bounds.808, i32 1
  %a1.last.812 = load i32, ptr %a1.last.addr.811
  %t813 = sext i32 %a1.first.810 to i64
  %t814 = sext i32 %a1.last.812 to i64
  %t815 = sub i64 %t814, %t813
  %t816 = add i64 %t815, 1
  %t817 = icmp sgt i64 %t813, %t814
  %t818 = select i1 %t817, i64 0, i64 %t816
  %t819 = add i32 0, 0
  %t821 = sext i32 %t819 to i64
  %t820 = icmp eq i64 %t818, %t821
  %t822 = zext i1 %t820 to i8
  %t823 = icmp ne i8 %t822, 0
  br label %Lorelse_check183
Lorelse_check183:
  br i1 %t823, label %Lorelse_done182, label %Lorelse_right181
Lorelse_right181:
  %t824 = load i64, ptr %stop_s11975
  %t825 = load i64, ptr %size_s11965, !range !7
  %t826 = icmp sge i64 %t824, %t825
  %t827 = zext i1 %t826 to i8
  %t828 = icmp ne i8 %t827, 0
  br label %Lorelse_merge184
Lorelse_merge184:
  br label %Lorelse_done182
Lorelse_done182:
  %t829 = phi i1 [ true, %Lorelse_check183 ], [ %t828, %Lorelse_merge184 ]
  %t830 = zext i1 %t829 to i8
  %t831 = icmp ne i8 %t830, 0
  br i1 %t831, label %L185, label %L186  ; IF expression condition
L185:
  %t832 = load i64, ptr %size_s11965, !range !7
  %t833 = add i32 0, 1
  %t835 = sext i32 %t833 to i64
  %t836 = sub nsw i64 %t832, %t835  ; wrapping here is erroneous or impossible
  br label %L187
L187:
  br label %L180
L186:
  %t837 = load i64, ptr %stop_s11975
  br label %L188
L188:
  br label %L180
L180:
  %t838 = phi i64 [ %t836, %L187 ], [ %t837, %L188 ]
  store i64 %t838, ptr %to_s11979
  ; [sparrow-http-ranges.adb:87:16]
  ; RETURN from Parse
  %t840 = getelementptr i8, ptr %t839, i64 0  ; field
  store i8 1, ptr %t840
  %t842 = getelementptr i8, ptr %t839, i64 1  ; field
  %t843 = load i64, ptr %start_s11974
  store i64 %t843, ptr %t842
  %t844 = getelementptr i8, ptr %t839, i64 9  ; field
  %t845 = load i64, ptr %to_s11979, !range !7
  store i64 %t845, ptr %t844
  %t846 = load i136, ptr %t839, align 1  ; the result travels in registers
  ret i136 %t846
}


; Package body elaboration
define void @sparrow__http__ranges___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__ranges__parse_s2438834151.elab  ; Parse body elaborated
  store i1 true, ptr @sparrow__http__ranges.elab  ; Ranges body elaborated
  ret void
}


; String constants
@sparrow__http__ranges.elab = linkonce_odr global i1 false
@sparrow__http__ranges__parse_s2438834151.elab = linkonce_odr global i1 false
@sparrow__http__ranges__read_number_s3059434953.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [6 x i8] c"bytes=", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims

  ; [sparrow.ads:54:3]
  ; CONST Version : {ptr, ptr}

; ============================================================
; FUNCTION Truncation
  ; [sparrow.adb:10:3]
; ============================================================
; FUNCTION Floor
  ; [sparrow.adb:24:3]
; ============================================================
; FUNCTION Ceiling
  ; [sparrow.adb:34:3]
; Package body elaboration
define linkonce_odr void @sparrow___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__truncation_s2973613743.elab  ; Truncation body elaborated
  store i1 true, ptr @sparrow__floor_s2973613743.elab  ; Floor body elaborated
  store i1 true, ptr @sparrow__ceiling_s2973613743.elab  ; Ceiling body elaborated
  store i1 true, ptr @sparrow.elab  ; Sparrow body elaborated
  ret void
}


; String constants
@sparrow.elab = linkonce_odr global i1 false
@sparrow__floor_s2973613743.elab = linkonce_odr global i1 false
@sparrow__ceiling_s2973613743.elab = linkonce_odr global i1 false
@sparrow__truncation_s2973613743.elab = linkonce_odr global i1 false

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
  br i1 %stack.fits, label %L612, label %L611, !prof !1  ; stack extent probe
L611:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L612
L612:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L614, label %L613, !prof !1
L613:
  br label %L615
L615:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L614:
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
; External Ada subprogram declarations

  ; [sparrow-http.ads:16:4]
  ; CONST Switching_Protocols : i16
@sparrow__http__crlf = linkonce_odr global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-http.ads:55:4]
  ; CONST Text_Plain : {ptr, ptr}
@sparrow__http__no_connection = linkonce_odr global [16 x i8] zeroinitializer, align 8
  ; [sparrow-http.ads:110:4]
  ; CONST No_Trace : ptr
@sparrow__http__no_trace = linkonce_odr global [133 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Reason_Phrase
  ; [sparrow-http.adb:5:4]
; Package body elaboration
define linkonce_odr void @sparrow__http___elab() {
entry:
  %t7 = alloca i8
  %t16 = alloca i8
  ; elaborate CRLF
  store i8 13, ptr %t7
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd41, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd42, 1
  %a.bounds.19 = extractvalue {ptr, ptr} %fat.18, 1
  %a1.first.addr.20 = getelementptr inbounds i32, ptr %a.bounds.19, i32 0
  %a1.first.21 = load i32, ptr %a1.first.addr.20
  %a1.last.addr.22 = getelementptr inbounds i32, ptr %a.bounds.19, i32 1
  %a1.last.23 = load i32, ptr %a1.last.addr.22
  %a.data.24 = extractvalue {ptr, ptr} %fat.18, 0
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t31 = sext i32 %a1.first.21 to i64
  %t32 = sext i32 %a1.last.23 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %t37 = add i64 %t30, %t36
  %t39 = sext i32 1 to i64
  %t40 = add i64 %t39, %t37
  %t41 = sub i64 %t40, 1  ; low + total_len - 1
  %t42 = icmp ne i64 %t37, 0
  %t44 = sext i32 2147483647 to i64
  %t45 = icmp sgt i64 %t41, %t44
  %t46 = and i1 %t45, %t42  ; upper-bound check (non-null result)
  br i1 %t46, label %L699, label %L700, !prof !0
L699:
  br label %L701
L701:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L700:
  %a.block.bytes = add i64 %t37, 8  ; bounds and elements together
  %a.bounds.49 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.50 = getelementptr i8, ptr %a.bounds.49, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.50, ptr %a.data, i64 %t30, i1 false)
  %t51 = getelementptr i8, ptr %a.data.50, i64 %t30
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.24, i64 %t36, i1 false)
  %t52 = trunc i64 %t41 to i32
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  store i32 1, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  store i32 %t52, ptr %a1.last.addr.54
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %a.data.50, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.49, 1
  %a.bounds.57 = extractvalue {ptr, ptr} %fat.56, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = sext i32 %a1.first.63 to i64
  %t67 = sext i32 %a1.last.65 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = call ptr @__ada_allocate (i64 %t71)
  %a.data.73 = extractvalue {ptr, ptr} %fat.56, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t72, ptr %a.data.73, i64 %t71, i1 false)
  %t74 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %t74, i32 0
  store i32 %a1.first.59, ptr %a1.first.addr.75
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %t74, i32 1
  store i32 %a1.last.61, ptr %a1.last.addr.76
  %fat.data.77 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.78 = insertvalue {ptr, ptr} %fat.data.77, ptr %t74, 1
  store {ptr, ptr} %fat.78, ptr @sparrow__http__crlf
  ; elaborate No_Connection
  %t80 = getelementptr i8, ptr @sparrow__http__no_connection, i64 0
  %t81 = getelementptr i8, ptr %t80, i64 0  ; field
  %t82 = add i32 0, 0
  %t85 = icmp sge i32 %t82, 0
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L703, label %L702, !prof !1
L702:
  br label %L701  ; bound check
L703:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L705, label %L704, !prof !1
L704:
  br label %L701  ; bound check
L705:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L707, label %L706, !prof !1
L706:
  br label %L701  ; bound check
L707:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L709, label %L708, !prof !1
L708:
  br label %L701  ; bound check
L709:
  store i32 %t103, ptr %t102
  ; elaborate No_Trace
  %t110 = getelementptr i8, ptr @sparrow__http__no_trace, i64 0
  %t111 = getelementptr i8, ptr %t110, i64 0  ; field
  call void @llvm.memset.p0.i64(ptr %t111, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t116 = getelementptr i8, ptr %t110, i64 32  ; field
  call void @llvm.memset.p0.i64(ptr %t116, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t121 = getelementptr i8, ptr %t110, i64 48  ; field
  call void @llvm.memset.p0.i64(ptr %t121, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t126 = getelementptr i8, ptr %t110, i64 64  ; field
  store i8 0, ptr %t126
  %t128 = getelementptr i8, ptr %t110, i64 65  ; field
  call void @llvm.memset.p0.i64(ptr %t128, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t133 = getelementptr i8, ptr %t110, i64 129  ; field
  %t134 = add i32 0, 0
  %t137 = icmp sge i32 %t134, 0
  %t138 = icmp sle i32 %t134, 64
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L711, label %L710, !prof !1
L710:
  br label %L701  ; bound check
L711:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


!7 = !{i64 0, i64 4611686018427387905}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
!12 = !{i16 100, i16 600}
