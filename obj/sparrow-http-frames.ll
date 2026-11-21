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
declare void @llvm.memmove.p0.p0.i64 (ptr, ptr, i64, i1)
declare void @llvm.memset.p0.i64 (ptr, i8, i64, i1)
declare {i32, i1} @llvm.sadd.with.overflow.i32 (i32, i32)
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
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

  ; [sparrow-http-frames.ads:10:4]
  ; CONST Continuation : i32
@sparrow__http__frames__continuation = linkonce_odr constant i32 0
  ; [sparrow-http-frames.ads:11:4]
  ; CONST Text : i32
@sparrow__http__frames__text = linkonce_odr constant i32 1
  ; [sparrow-http-frames.ads:12:4]
  ; CONST Binary : i32
@sparrow__http__frames__binary = linkonce_odr constant i32 2
  ; [sparrow-http-frames.ads:13:4]
  ; CONST Close : i32
@sparrow__http__frames__close = linkonce_odr constant i32 8
  ; [sparrow-http-frames.ads:14:4]
  ; CONST Ping : i32
@sparrow__http__frames__ping = linkonce_odr constant i32 9
  ; [sparrow-http-frames.ads:15:4]
  ; CONST Pong : i32
@sparrow__http__frames__pong = linkonce_odr constant i32 10
  ; [sparrow-http-frames.ads:17:4]
  ; CONST Max_Head_Length : i32

; ============================================================
; FUNCTION Total_Length
  ; [sparrow-http-frames.ads:36:4]
; ============================================================
define i32 @sparrow__http__frames__total_length_s4204331509(ptr nonnull readonly dereferenceable(14) %p0) inlinehint {
entry:
  %head_s12046 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-frames.ads:36:89]
  ; RETURN from Total_Length
  %t6 = getelementptr i8, ptr %head_s12046, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Outcome
  %t9 = icmp eq i8 %t7, 0
  br i1 %t9, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; discriminant check failed
  unreachable
L4:
  %t11 = getelementptr i8, ptr %head_s12046, i64 6  ; field
  %t12 = load i32, ptr %t11  ; .Payload_First
  %t13 = add i32 0, 1
  %t15 = sub nsw i32 %t12, %t13  ; wrapping here is erroneous or impossible
  %t17 = getelementptr i8, ptr %head_s12046, i64 0  ; field
  %t18 = load i8, ptr %t17  ; .Outcome
  %t20 = icmp eq i8 %t18, 0
  br i1 %t20, label %L7, label %L6, !prof !1
L6:
  br label %L5  ; discriminant check failed
L7:
  %t21 = getelementptr i8, ptr %head_s12046, i64 10  ; field
  %t22 = load i32, ptr %t21  ; .Payload_Length
  %t24 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L8, label %L9, !prof !0
L8:
  br label %L5  ; arithmetic overflow
L9:
  ret i32 %t25
}


; ============================================================
; FUNCTION Read_Head
  ; [sparrow-http-frames.adb:6:4]
; ============================================================
define ptr @sparrow__http__frames__read_head_s2190695975({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12049 = alloca {ptr, ptr}
  %largest_s12050 = alloca i32
  %first_s12051 = alloca i32
  %second_s12052 = alloca i32
  %final_s12053 = alloca i8, align 4
  %kind_s12054 = alloca i32
  %header_s12055 = alloca i32
  %length_s12056 = alloca i32
  %wide_s12057 = alloca i64
  %index_s12058 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %data_s12049
  store i32 %p1, ptr %largest_s12050
  ; [sparrow-http-frames.adb:7:7]
  ; VAR First : i32
  ; [sparrow-http-frames.adb:8:7]
  ; VAR Second : i32
  ; [sparrow-http-frames.adb:9:7]
  ; VAR Final : i8
  ; [sparrow-http-frames.adb:10:7]
  ; VAR Kind : i32
  ; [sparrow-http-frames.adb:11:7]
  ; VAR Header : i32
  %t5 = add i32 0, 2
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %header_s12055
  ; [sparrow-http-frames.adb:12:7]
  ; VAR Length : i32
  ; [sparrow-http-frames.adb:14:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load {ptr, ptr}, ptr %data_s12049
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
  %t19 = add i32 0, 2
  %t21 = sext i32 %t19 to i64
  %t20 = icmp slt i64 %t18, %t21
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L13, label %L14  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L13:
  ; [sparrow-http-frames.adb:15:10]
  ; RETURN from Read_Head
  %t24 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  store i8 1, ptr %t25
  ret ptr %t24
L14:
  br label %L12
  ; -- END IF
L12:
  ; [sparrow-http-frames.adb:17:7]
  ; ASSIGN First :=
  ; apply Data (symbol)
  %t28 = load {ptr, ptr}, ptr %data_s12049
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = add i32 0, 1
  %a.last = sext i32 %t35 to i64
  %t37 = sext i32 %a1.first.32 to i64
  %t38 = sext i32 %a1.last.34 to i64
  %index.offset = sub i64 %a.last, %t37  ; index - first
  %t40 = sub i64 %t38, %t37
  %t41 = add i64 %t40, 1
  %t42 = icmp slt i64 %t41, 1
  %index.room = select i1 %t42, i64 0, i64 %t41  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L15, label %L16, !prof !0
L15:
  br label %L17
L17:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; index check failed
  unreachable
L16:
  %t46 = sext i32 %t35 to i64
  %t47 = sext i32 %a1.first.32 to i64
  %elt.offset = sub nsw i64 %t46, %t47  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t51 = zext i8 %a.elt to i32
  %t55 = icmp sge i32 %t51, 0
  %t56 = icmp sle i32 %t51, 2147483647
  %t57 = and i1 %t55, %t56
  br i1 %t57, label %L19, label %L18, !prof !1
L18:
  br label %L17  ; bound check
L19:
  store i32 %t51, ptr %first_s12051  ; assignment
  ; [sparrow-http-frames.adb:18:7]
  ; ASSIGN Second :=
  ; apply Data (symbol)
  %t59 = load {ptr, ptr}, ptr %data_s12049
  %a.data.60 = extractvalue {ptr, ptr} %t59, 0
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = add i32 0, 2
  %a.last.67 = sext i32 %t66 to i64
  %t68 = sext i32 %a1.first.63 to i64
  %t69 = sext i32 %a1.last.65 to i64
  %index.offset.70 = sub i64 %a.last.67, %t68  ; index - first
  %t71 = sub i64 %t69, %t68
  %t72 = add i64 %t71, 1
  %t73 = icmp slt i64 %t72, 1
  %index.room.74 = select i1 %t73, i64 0, i64 %t72  ; the elements
  %index.outside.75 = icmp uge i64 %index.offset.70, %index.room.74
  br i1 %index.outside.75, label %L20, label %L21, !prof !0
L20:
  br label %L17  ; index check failed
L21:
  %t76 = sext i32 %t66 to i64
  %t77 = sext i32 %a1.first.63 to i64
  %elt.offset.78 = sub nsw i64 %t76, %t77  ; index - A'FIRST
  %a.elt.addr.79 = getelementptr inbounds i8, ptr %a.data.60, i64 %elt.offset.78  ; &A (I)
  %a.elt.80 = load i8, ptr %a.elt.addr.79  ; A (I)
  %t81 = zext i8 %a.elt.80 to i32
  %t85 = icmp sge i32 %t81, 0
  %t86 = icmp sle i32 %t81, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L23, label %L22, !prof !1
L22:
  br label %L17  ; bound check
L23:
  store i32 %t81, ptr %second_s12052  ; assignment
  ; [sparrow-http-frames.adb:19:7]
  ; ASSIGN Final :=
  %t88 = load i32, ptr %first_s12051, !range !7
  %t89 = add i32 0, 128
  %t90 = icmp sge i32 %t88, %t89
  %t91 = zext i1 %t90 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t91, ptr %final_s12053  ; assignment
  ; [sparrow-http-frames.adb:20:7]
  ; ASSIGN Kind :=
  %t93 = load i32, ptr %first_s12051, !range !7
  %t94 = add i32 0, 16
  %t95 = and i32 %t93, 15  ; mod a power of two
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t95, ptr %kind_s12054  ; assignment
  ; [sparrow-http-frames.adb:21:7]
  ; IF statement
  ; -- evaluate condition
  %t97 = load i32, ptr %first_s12051, !range !7
  %t98 = add i32 0, 16
  %t99 = udiv i32 %t97, %t98
  %t100 = add i32 0, 8
  %t101 = and i32 %t99, 7  ; mod a power of two
  %t102 = add i32 0, 0
  %t103 = icmp ne i32 %t101, %t102
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_check27
Lorelse_check27:
  br i1 %t105, label %Lorelse_done26, label %Lorelse_right25
Lorelse_right25:
  %t106 = load i32, ptr %second_s12052, !range !7
  %t107 = add i32 0, 128
  %t108 = icmp slt i32 %t106, %t107
  %t109 = zext i1 %t108 to i8
  %t110 = icmp ne i8 %t109, 0
  br label %Lorelse_merge28
Lorelse_merge28:
  br label %Lorelse_done26
Lorelse_done26:
  %t111 = phi i1 [ true, %Lorelse_check27 ], [ %t110, %Lorelse_merge28 ]
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L29, label %L30  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L29:
  ; [sparrow-http-frames.adb:22:10]
  ; RETURN from Read_Head
  %t114 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t115 = getelementptr i8, ptr %t114, i64 0  ; field
  store i8 2, ptr %t115
  %t117 = getelementptr i8, ptr %t114, i64 1  ; field
  %t118 = add i32 0, 1002
  %t121 = icmp sge i32 %t118, 0
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L32, label %L31, !prof !1
L31:
  br label %L17  ; bound check
L32:
  store i32 %t118, ptr %t117
  ret ptr %t114
L30:
  br label %L24
  ; -- END IF
L24:
  ; [sparrow-http-frames.adb:25:7]
  ; ASSIGN Length :=
  %t124 = load i32, ptr %second_s12052, !range !7
  %t125 = add i32 0, 128
  %t126 = and i32 %t124, 127  ; mod a power of two
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t126, ptr %length_s12056  ; assignment
  ; [sparrow-http-frames.adb:26:7]
  ; IF statement
  ; -- evaluate condition
  %t128 = load i32, ptr %length_s12056, !range !7
  %t129 = add i32 0, 126
  %t130 = icmp eq i32 %t128, %t129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L34, label %L35  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L34:
  ; [sparrow-http-frames.adb:27:10]
  ; IF statement
  ; -- evaluate condition
  %t134 = load {ptr, ptr}, ptr %data_s12049
  %a.bounds.135 = extractvalue {ptr, ptr} %t134, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = sext i32 %a1.first.137 to i64
  %t141 = sext i32 %a1.last.139 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = add i32 0, 4
  %t148 = sext i32 %t146 to i64
  %t147 = icmp slt i64 %t145, %t148
  %t149 = zext i1 %t147 to i8
  %t150 = icmp ne i8 %t149, 0
  br i1 %t150, label %L37, label %L38  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L37:
  ; [sparrow-http-frames.adb:28:13]
  ; RETURN from Read_Head
  %t151 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t152 = getelementptr i8, ptr %t151, i64 0  ; field
  store i8 1, ptr %t152
  ret ptr %t151
L38:
  br label %L36
  ; -- END IF
L36:
  ; [sparrow-http-frames.adb:30:10]
  ; ASSIGN Length :=
  ; apply Data (symbol)
  %t155 = load {ptr, ptr}, ptr %data_s12049
  %a.data.156 = extractvalue {ptr, ptr} %t155, 0
  %a.bounds.157 = extractvalue {ptr, ptr} %t155, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %t162 = add i32 0, 3
  %a.last.163 = sext i32 %t162 to i64
  %t164 = sext i32 %a1.first.159 to i64
  %t165 = sext i32 %a1.last.161 to i64
  %index.offset.166 = sub i64 %a.last.163, %t164  ; index - first
  %t167 = sub i64 %t165, %t164
  %t168 = add i64 %t167, 1
  %t169 = icmp slt i64 %t168, 1
  %index.room.170 = select i1 %t169, i64 0, i64 %t168  ; the elements
  %index.outside.171 = icmp uge i64 %index.offset.166, %index.room.170
  br i1 %index.outside.171, label %L39, label %L40, !prof !0
L39:
  br label %L17  ; index check failed
L40:
  %t172 = sext i32 %t162 to i64
  %t173 = sext i32 %a1.first.159 to i64
  %elt.offset.174 = sub nsw i64 %t172, %t173  ; index - A'FIRST
  %a.elt.addr.175 = getelementptr inbounds i8, ptr %a.data.156, i64 %elt.offset.174  ; &A (I)
  %a.elt.176 = load i8, ptr %a.elt.addr.175  ; A (I)
  %t177 = zext i8 %a.elt.176 to i32
  %t178 = add i32 0, 256
  %t180 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t177, i32 %t178)
  %t181 = extractvalue {i32, i1} %t180, 0
  %t182 = extractvalue {i32, i1} %t180, 1
  br i1 %t182, label %L41, label %L42, !prof !0
L41:
  br label %L17  ; arithmetic overflow
L42:
  ; apply Data (symbol)
  %t184 = load {ptr, ptr}, ptr %data_s12049
  %a.data.185 = extractvalue {ptr, ptr} %t184, 0
  %a.bounds.186 = extractvalue {ptr, ptr} %t184, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = add i32 0, 4
  %a.last.192 = sext i32 %t191 to i64
  %t193 = sext i32 %a1.first.188 to i64
  %t194 = sext i32 %a1.last.190 to i64
  %index.offset.195 = sub i64 %a.last.192, %t193  ; index - first
  %t196 = sub i64 %t194, %t193
  %t197 = add i64 %t196, 1
  %t198 = icmp slt i64 %t197, 1
  %index.room.199 = select i1 %t198, i64 0, i64 %t197  ; the elements
  %index.outside.200 = icmp uge i64 %index.offset.195, %index.room.199
  br i1 %index.outside.200, label %L43, label %L44, !prof !0
L43:
  br label %L17  ; index check failed
L44:
  %t201 = sext i32 %t191 to i64
  %t202 = sext i32 %a1.first.188 to i64
  %elt.offset.203 = sub nsw i64 %t201, %t202  ; index - A'FIRST
  %a.elt.addr.204 = getelementptr inbounds i8, ptr %a.data.185, i64 %elt.offset.203  ; &A (I)
  %a.elt.205 = load i8, ptr %a.elt.addr.204  ; A (I)
  %t206 = zext i8 %a.elt.205 to i32
  %t208 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t181, i32 %t206)
  %t209 = extractvalue {i32, i1} %t208, 0
  %t210 = extractvalue {i32, i1} %t208, 1
  br i1 %t210, label %L45, label %L46, !prof !0
L45:
  br label %L17  ; arithmetic overflow
L46:
  %t214 = icmp sge i32 %t209, 0
  %t215 = icmp sle i32 %t209, 2147483647
  %t216 = and i1 %t214, %t215
  br i1 %t216, label %L48, label %L47, !prof !1
L47:
  br label %L17  ; bound check
L48:
  store i32 %t209, ptr %length_s12056  ; assignment
  ; [sparrow-http-frames.adb:31:10]
  ; ASSIGN Header :=
  %t217 = add i32 0, 4
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t217, ptr %header_s12055  ; assignment
  br label %L33

  ; -- ELSIF #1
  ; [sparrow-http-frames.adb:32:7]
L35:
  %t219 = load i32, ptr %length_s12056, !range !7
  %t220 = add i32 0, 127
  %t221 = icmp eq i32 %t219, %t220
  %t222 = zext i1 %t221 to i8
  %t223 = icmp ne i8 %t222, 0
  br i1 %t223, label %L49, label %L50  ; ELSIF cond
L49:
  ; [sparrow-http-frames.adb:33:10]
  ; IF statement
  ; -- evaluate condition
  %t225 = load {ptr, ptr}, ptr %data_s12049
  %a.bounds.226 = extractvalue {ptr, ptr} %t225, 1
  %a1.first.addr.227 = getelementptr inbounds i32, ptr %a.bounds.226, i32 0
  %a1.first.228 = load i32, ptr %a1.first.addr.227
  %a1.last.addr.229 = getelementptr inbounds i32, ptr %a.bounds.226, i32 1
  %a1.last.230 = load i32, ptr %a1.last.addr.229
  %t231 = sext i32 %a1.first.228 to i64
  %t232 = sext i32 %a1.last.230 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %t237 = add i32 0, 10
  %t239 = sext i32 %t237 to i64
  %t238 = icmp slt i64 %t236, %t239
  %t240 = zext i1 %t238 to i8
  %t241 = icmp ne i8 %t240, 0
  br i1 %t241, label %L52, label %L53  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L52:
  ; [sparrow-http-frames.adb:34:13]
  ; RETURN from Read_Head
  %t242 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t243 = getelementptr i8, ptr %t242, i64 0  ; field
  store i8 1, ptr %t243
  ret ptr %t242
L53:
  br label %L51
  ; -- END IF
L51:
  ; [sparrow-http-frames.adb:36:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-frames.adb:37:13]
  ; VAR Wide : i64
  %t245 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t246 = sext i32 %t245 to i64
  store i64 %t246, ptr %wide_s12057
  ; [sparrow-http-frames.adb:39:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t247 = add i32 0, 3
  %t248 = add i32 0, 10
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t247, %t248
  br i1 %Index.range.null, label %L57, label %L54, !prof !5  ; -> loop.exit / loop.init
L54:
  store i32 %t247, ptr %index_s12058
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L55
L55:
  %t251 = load i32, ptr %index_s12058
  ; [sparrow-http-frames.adb:40:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t252 = load i64, ptr %wide_s12057
  ; apply Unsigned_64 (type conversion)
  %t253 = load i32, ptr %largest_s12050, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t254 = zext i32 %t253 to i64
  %t255 = icmp ugt i64 %t252, %t254
  %t256 = zext i1 %t255 to i8
  %t257 = icmp ne i8 %t256, 0
  br i1 %t257, label %L57, label %L58
L58:
  ; [sparrow-http-frames.adb:41:16]
  ; ASSIGN Wide :=
  %t258 = load i64, ptr %wide_s12057
  %t259 = add i32 0, 256
  %t261 = sext i32 %t259 to i64
  %t262 = mul i64 %t258, %t261
  ; apply Unsigned_64 (type conversion)
  ; apply Data (symbol)
  %t264 = load {ptr, ptr}, ptr %data_s12049
  %a.data.265 = extractvalue {ptr, ptr} %t264, 0
  %a.bounds.266 = extractvalue {ptr, ptr} %t264, 1
  %a1.first.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 0
  %a1.first.268 = load i32, ptr %a1.first.addr.267
  %a1.last.addr.269 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.270 = load i32, ptr %a1.last.addr.269
  %t271 = load i32, ptr %index_s12058, !range !8
  %a.last.272 = sext i32 %t271 to i64
  %t273 = sext i32 %a1.first.268 to i64
  %t274 = sext i32 %a1.last.270 to i64
  %index.offset.275 = sub i64 %a.last.272, %t273  ; index - first
  %t276 = sub i64 %t274, %t273
  %t277 = add i64 %t276, 1
  %t278 = icmp slt i64 %t277, 1
  %index.room.279 = select i1 %t278, i64 0, i64 %t277  ; the elements
  %index.outside.280 = icmp uge i64 %index.offset.275, %index.room.279
  br i1 %index.outside.280, label %L59, label %L60, !prof !0
L59:
  br label %L17  ; index check failed
L60:
  %t281 = sext i32 %t271 to i64
  %t282 = sext i32 %a1.first.268 to i64
  %elt.offset.283 = sub nsw i64 %t281, %t282  ; index - A'FIRST
  %a.elt.addr.284 = getelementptr inbounds i8, ptr %a.data.265, i64 %elt.offset.283  ; &A (I)
  %a.elt.285 = load i8, ptr %a.elt.addr.284  ; A (I)
  %t286 = zext i8 %a.elt.285 to i32
  %t289 = zext i32 %t286 to i64
  %t290 = icmp uge i64 %t289, 0
  %t291 = icmp sge i32 %t286, 0
  %t292 = and i1 %t291, %t290
  %t293 = icmp ule i64 %t289, 18446744073709551615
  %t294 = and i1 %t292, %t293
  br i1 %t294, label %L62, label %L61, !prof !1
L61:
  br label %L17  ; bound check
L62:
  %t295 = zext i32 %t286 to i64
  %t297 = add i64 %t262, %t295
  store i64 %t297, ptr %wide_s12057  ; assignment
  br label %L56
L56:
  %Index.at.last = icmp eq i32 %t251, %t248
  br i1 %Index.at.last, label %L57, label %L63  ; -> loop.exit / loop.inc
L63:
  %t300 = add nsw i32 %t251, 1
  store i32 %t300, ptr %index_s12058
  br label %L55
L57:
  ; [sparrow-http-frames.adb:43:13]
  ; IF statement
  ; -- evaluate condition
  %t301 = load i64, ptr %wide_s12057
  ; apply Unsigned_64 (type conversion)
  %t302 = load i32, ptr %largest_s12050, !range !7
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t303 = zext i32 %t302 to i64
  %t304 = icmp ugt i64 %t301, %t303
  %t305 = zext i1 %t304 to i8
  %t306 = icmp ne i8 %t305, 0
  br i1 %t306, label %L65, label %L66  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L65:
  ; [sparrow-http-frames.adb:44:16]
  ; RETURN from Read_Head
  %t307 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t308 = getelementptr i8, ptr %t307, i64 0  ; field
  store i8 2, ptr %t308
  %t310 = getelementptr i8, ptr %t307, i64 1  ; field
  %t311 = add i32 0, 1009
  %t314 = icmp sge i32 %t311, 0
  %t315 = icmp sle i32 %t311, 2147483647
  %t316 = and i1 %t314, %t315
  br i1 %t316, label %L68, label %L67, !prof !1
L67:
  br label %L17  ; bound check
L68:
  store i32 %t311, ptr %t310
  ret ptr %t307
L66:
  br label %L64
  ; -- END IF
L64:
  ; [sparrow-http-frames.adb:46:13]
  ; ASSIGN Length :=
  ; apply NATURAL (type conversion)
  %t317 = load i64, ptr %wide_s12057
  %t320 = zext i64 %t317 to i128
  %t321 = sext i32 0 to i128
  %t322 = sext i32 2147483647 to i128
  %t323 = icmp sge i128 %t320, %t321
  %t324 = icmp sle i128 %t320, %t322
  %t325 = and i1 %t323, %t324
  br i1 %t325, label %L70, label %L69, !prof !1
L69:
  br label %L17  ; bound check
L70:
  %t326 = trunc i64 %t317 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t326, ptr %length_s12056  ; assignment
  ; [sparrow-http-frames.adb:48:10]
  ; ASSIGN Header :=
  %t328 = add i32 0, 10
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t328, ptr %header_s12055  ; assignment
  br label %L33
L50:
  br label %L33
  ; -- END IF
L33:
  ; [sparrow-http-frames.adb:51:7]
  ; IF statement
  ; -- evaluate condition
  %t330 = load i32, ptr %length_s12056, !range !7
  %t331 = load i32, ptr %largest_s12050, !range !7
  %t332 = icmp sgt i32 %t330, %t331
  %t333 = zext i1 %t332 to i8
  %t334 = icmp ne i8 %t333, 0
  br i1 %t334, label %L72, label %L73  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L72:
  ; [sparrow-http-frames.adb:52:10]
  ; RETURN from Read_Head
  %t335 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t336 = getelementptr i8, ptr %t335, i64 0  ; field
  store i8 2, ptr %t336
  %t338 = getelementptr i8, ptr %t335, i64 1  ; field
  %t339 = add i32 0, 1009
  %t342 = icmp sge i32 %t339, 0
  %t343 = icmp sle i32 %t339, 2147483647
  %t344 = and i1 %t342, %t343
  br i1 %t344, label %L75, label %L74, !prof !1
L74:
  br label %L17  ; bound check
L75:
  store i32 %t339, ptr %t338
  ret ptr %t335

  ; -- ELSIF #1
  ; [sparrow-http-frames.adb:53:7]
L73:
  %t345 = load i32, ptr %kind_s12054, !range !9
  %t347 = icmp sge i32 %t345, 8
  %t348 = zext i1 %t347 to i8
  %t349 = icmp ne i8 %t348, 0
  br label %Landthen_check78
Landthen_check78:
  br i1 %t349, label %Landthen_right76, label %Landthen_done77
Landthen_right76:
  %t350 = load i32, ptr %length_s12056, !range !7
  %t351 = add i32 0, 125
  %t352 = icmp sgt i32 %t350, %t351
  %t353 = zext i1 %t352 to i8
  %t354 = icmp ne i8 %t353, 0
  br label %Lorelse_check81
Lorelse_check81:
  br i1 %t354, label %Lorelse_done80, label %Lorelse_right79
Lorelse_right79:
  %t355 = load i8, ptr %final_s12053, !range !10
  %t357 = icmp ne i8 %t355, 0
  %t358 = xor i1 %t357, 1
  %t356 = zext i1 %t358 to i8
  %t359 = icmp ne i8 %t356, 0
  br label %Lorelse_merge82
Lorelse_merge82:
  br label %Lorelse_done80
Lorelse_done80:
  %t360 = phi i1 [ true, %Lorelse_check81 ], [ %t359, %Lorelse_merge82 ]
  %t361 = zext i1 %t360 to i8
  %t362 = icmp ne i8 %t361, 0
  br label %Landthen_merge83
Landthen_merge83:
  br label %Landthen_done77
Landthen_done77:
  %t363 = phi i1 [ false, %Landthen_check78 ], [ %t362, %Landthen_merge83 ]
  %t364 = zext i1 %t363 to i8
  %t365 = icmp ne i8 %t364, 0
  br i1 %t365, label %L84, label %L85  ; ELSIF cond
L84:
  ; [sparrow-http-frames.adb:54:10]
  ; RETURN from Read_Head
  %t366 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t367 = getelementptr i8, ptr %t366, i64 0  ; field
  store i8 2, ptr %t367
  %t369 = getelementptr i8, ptr %t366, i64 1  ; field
  %t370 = add i32 0, 1002
  %t373 = icmp sge i32 %t370, 0
  %t374 = icmp sle i32 %t370, 2147483647
  %t375 = and i1 %t373, %t374
  br i1 %t375, label %L87, label %L86, !prof !1
L86:
  br label %L17  ; bound check
L87:
  store i32 %t370, ptr %t369
  ret ptr %t366
L85:
  br label %L71
  ; -- END IF
L71:
  ; [sparrow-http-frames.adb:56:7]
  ; RETURN from Read_Head
  %t376 = call ptr @__ada_sec_stack_alloc(i64 14)  ; the result, built where it is returned
  %t377 = getelementptr i8, ptr %t376, i64 0  ; field
  store i8 0, ptr %t377
  %t379 = getelementptr i8, ptr %t376, i64 1  ; field
  %t380 = load i8, ptr %final_s12053, !range !10
  store i8 %t380, ptr %t379
  %t381 = getelementptr i8, ptr %t376, i64 2  ; field
  %t382 = load i32, ptr %kind_s12054, !range !9
  store i32 %t382, ptr %t381
  %t383 = getelementptr i8, ptr %t376, i64 6  ; field
  %t384 = load i32, ptr %header_s12055, !range !11
  %t385 = add i32 0, 5
  %t387 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t384, i32 %t385)
  %t388 = extractvalue {i32, i1} %t387, 0
  %t389 = extractvalue {i32, i1} %t387, 1
  br i1 %t389, label %L88, label %L89, !prof !0
L88:
  br label %L17  ; arithmetic overflow
L89:
  store i32 %t388, ptr %t383
  %t390 = getelementptr i8, ptr %t376, i64 10  ; field
  %t391 = load i32, ptr %length_s12056, !range !7
  store i32 %t391, ptr %t390
  ret ptr %t376
}


; ============================================================
; FUNCTION Unmasked
  ; [sparrow-http-frames.adb:63:4]
; ============================================================
define {ptr, ptr} @sparrow__http__frames__unmasked_s2636778092({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(14) %p1) {
entry:
  %data_s12059 = alloca {ptr, ptr}
  %mask_s12061 = alloca i32
  %result_s12062 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %index_s12063 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %data_s12059
  %head_s12060 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-frames.adb:64:7]
  ; CONST Mask : i32
  %t6 = getelementptr i8, ptr %head_s12060, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Outcome
  %t9 = icmp eq i8 %t7, 0
  br i1 %t9, label %L93, label %L92, !prof !1
L92:
  br label %L94
L94:
  %t10 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t10)  ; discriminant check failed
  unreachable
L93:
  %t11 = getelementptr i8, ptr %head_s12060, i64 6  ; field
  %t12 = load i32, ptr %t11  ; .Payload_First
  %t13 = add i32 0, 4
  %t15 = sub nsw i32 %t12, %t13  ; wrapping here is erroneous or impossible
  store i32 %t15, ptr %mask_s12061
  ; [sparrow-http-frames.adb:65:7]
  ; VAR Result : {ptr, ptr}
  %t17 = getelementptr i8, ptr %head_s12060, i64 0  ; field
  %t18 = load i8, ptr %t17  ; .Outcome
  %t20 = icmp eq i8 %t18, 0
  br i1 %t20, label %L96, label %L95, !prof !1
L95:
  br label %L94  ; discriminant check failed
L96:
  %t21 = getelementptr i8, ptr %head_s12060, i64 10  ; field
  %t22 = load i32, ptr %t21  ; .Payload_Length
  %t26 = icmp slt i32 1, 1
  %t27 = icmp sgt i32 %t22, 2147483647
  %t28 = or i1 %t26, %t27
  %t29 = icmp sle i32 1, %t22
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L97, label %L98, !prof !0
L97:
  br label %L94  ; index range not compatible with index subtype
L98:
  %t32 = sext i32 1 to i64
  %t33 = sext i32 %t22 to i64
  %t34 = sub i64 %t33, %t32
  %t35 = add i64 %t34, 1
  %t36 = icmp sgt i64 %t32, %t33
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = mul i64 %t37, 1
  %t39 = icmp ugt i64 %t38, 2147483647
  br i1 %t39, label %L99, label %L100, !prof !0
L99:
  br label %L101
L101:
  %t40 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t40)  ; array object size exceeds INTEGER range
  unreachable
L100:
  %stack.now.41 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.42 = ptrtoint ptr %stack.now.41 to i64
  %frame.reaches = sub i64 %stack.now.addr.42, %t38  ; where this frame reaches
  %stack.floor.44 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.45 = icmp ugt i64 %frame.reaches, %stack.floor.44
  br i1 %stack.fits.45, label %L103, label %L102, !prof !1  ; stack extent probe
L102:
  call void @__ada_stack_check(i64 %t38)  ; storage exhaustion check
  br label %L103
L103:
  %t46 = alloca i8, i64 %t38, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t46)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t22, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12062
  ; [sparrow-http-frames.adb:67:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t52 = load {ptr, ptr}, ptr %result_s12062
  %a.bounds = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.56
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L107, label %L104, !prof !5  ; -> loop.exit / loop.init
L104:
  store i32 %a1.first, ptr %index_s12063
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L105
L105:
  %t60 = load i32, ptr %index_s12063
  ; [sparrow-http-frames.adb:68:10]
  ; ASSIGN indexed/slice :=
  %t61 = load {ptr, ptr}, ptr %result_s12062
  %a.data = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = load i32, ptr %index_s12063, !range !11
  %t69 = sext i32 %t68 to i64
  %t70 = sext i32 %a1.first.65 to i64
  %elt.offset = sub nsw i64 %t69, %t70  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  ; apply Unsigned_8 (type conversion)
  ; apply Data (symbol)
  %t75 = load {ptr, ptr}, ptr %data_s12059
  %a.data.76 = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t83 = getelementptr i8, ptr %head_s12060, i64 0  ; field
  %t84 = load i8, ptr %t83  ; .Outcome
  %t86 = icmp eq i8 %t84, 0
  br i1 %t86, label %L109, label %L108, !prof !1
L108:
  br label %L94  ; discriminant check failed
L109:
  %t87 = getelementptr i8, ptr %head_s12060, i64 6  ; field
  %t88 = load i32, ptr %t87  ; .Payload_First
  %t89 = add i32 0, 1
  %t91 = sub nsw i32 %t88, %t89  ; wrapping here is erroneous or impossible
  %t92 = load i32, ptr %index_s12063, !range !11
  %t94 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t91, i32 %t92)
  %t95 = extractvalue {i32, i1} %t94, 0
  %t96 = extractvalue {i32, i1} %t94, 1
  br i1 %t96, label %L110, label %L111, !prof !0
L110:
  br label %L94  ; arithmetic overflow
L111:
  %a.last = sext i32 %t95 to i64
  %t98 = sext i32 %a1.first.79 to i64
  %t99 = sext i32 %a1.last.81 to i64
  %index.offset = sub i64 %a.last, %t98  ; index - first
  %t101 = sub i64 %t99, %t98
  %t102 = add i64 %t101, 1
  %t103 = icmp slt i64 %t102, 1
  %index.room = select i1 %t103, i64 0, i64 %t102  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L112, label %L113, !prof !0
L112:
  br label %L94  ; index check failed
L113:
  %t106 = sext i32 %t95 to i64
  %t107 = sext i32 %a1.first.79 to i64
  %elt.offset.108 = sub nsw i64 %t106, %t107  ; index - A'FIRST
  %a.elt.addr.109 = getelementptr inbounds i8, ptr %a.data.76, i64 %elt.offset.108  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.109  ; A (I)
  %t111 = zext i8 %a.elt to i32
  %t114 = zext i8 0 to i32
  %t115 = zext i8 255 to i32
  %t116 = icmp uge i32 %t111, %t114
  %t117 = icmp sge i32 %t111, 0
  %t118 = and i1 %t117, %t116
  %t119 = icmp ule i32 %t111, %t115
  %t120 = and i1 %t118, %t119
  br i1 %t120, label %L115, label %L114, !prof !1
L114:
  br label %L94  ; bound check
L115:
  %t121 = trunc i32 %t111 to i8
  ; apply Unsigned_8 (type conversion)
  ; apply Data (symbol)
  %t123 = load {ptr, ptr}, ptr %data_s12059
  %a.data.124 = extractvalue {ptr, ptr} %t123, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = load i32, ptr %mask_s12061, !range !11
  %t131 = load i32, ptr %index_s12063, !range !11
  %t132 = add i32 0, 1
  %t134 = sub nsw i32 %t131, %t132  ; wrapping here is erroneous or impossible
  %t135 = add i32 0, 4
  %t136 = and i32 %t134, 3  ; mod a power of two
  %t138 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t130, i32 %t136)
  %t139 = extractvalue {i32, i1} %t138, 0
  %t140 = extractvalue {i32, i1} %t138, 1
  br i1 %t140, label %L116, label %L117, !prof !0
L116:
  br label %L94  ; arithmetic overflow
L117:
  %a.last.141 = sext i32 %t139 to i64
  %t142 = sext i32 %a1.first.127 to i64
  %t143 = sext i32 %a1.last.129 to i64
  %index.offset.144 = sub i64 %a.last.141, %t142  ; index - first
  %t145 = sub i64 %t143, %t142
  %t146 = add i64 %t145, 1
  %t147 = icmp slt i64 %t146, 1
  %index.room.148 = select i1 %t147, i64 0, i64 %t146  ; the elements
  %index.outside.149 = icmp uge i64 %index.offset.144, %index.room.148
  br i1 %index.outside.149, label %L118, label %L119, !prof !0
L118:
  br label %L94  ; index check failed
L119:
  %t150 = sext i32 %t139 to i64
  %t151 = sext i32 %a1.first.127 to i64
  %elt.offset.152 = sub nsw i64 %t150, %t151  ; index - A'FIRST
  %a.elt.addr.153 = getelementptr inbounds i8, ptr %a.data.124, i64 %elt.offset.152  ; &A (I)
  %a.elt.154 = load i8, ptr %a.elt.addr.153  ; A (I)
  %t155 = zext i8 %a.elt.154 to i32
  %t158 = zext i8 0 to i32
  %t159 = zext i8 255 to i32
  %t160 = icmp uge i32 %t155, %t158
  %t161 = icmp sge i32 %t155, 0
  %t162 = and i1 %t161, %t160
  %t163 = icmp ule i32 %t155, %t159
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L121, label %L120, !prof !1
L120:
  br label %L94  ; bound check
L121:
  %t165 = trunc i32 %t155 to i8
  %t166 = xor i8 %t121, %t165
  %t167 = zext i8 %t166 to i32
  %t168 = icmp slt i32 %t167, 0
  br i1 %t168, label %L124, label %L122, !prof !0
L122:
  %t169 = icmp sgt i32 %t167, 255
  br i1 %t169, label %L124, label %L123, !prof !0
L124:
  br label %L94  ; 'VAL
L123:
  %t172 = zext i8 %t166 to i32
  %t173 = icmp sge i32 %t172, 0
  %t174 = icmp sle i32 %t172, 255
  %t175 = and i1 %t173, %t174
  br i1 %t175, label %L126, label %L125, !prof !1
L125:
  br label %L94  ; bound check
L126:
  store i8 %t166, ptr %a.elt.addr  ; assignment
  br label %L106
L106:
  %Index.at.last = icmp eq i32 %t60, %a1.last
  br i1 %Index.at.last, label %L107, label %L127  ; -> loop.exit / loop.inc
L127:
  %t177 = add nsw i32 %t60, 1
  store i32 %t177, ptr %index_s12063
  br label %L105
L107:
  ; [sparrow-http-frames.adb:72:7]
  ; RETURN from Unmasked
  %t178 = load {ptr, ptr}, ptr %result_s12062
  %a.data.179 = extractvalue {ptr, ptr} %t178, 0
  %a.bounds.180 = extractvalue {ptr, ptr} %t178, 1
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 0
  %a1.first.182 = load i32, ptr %a1.first.addr.181
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.184 = load i32, ptr %a1.last.addr.183
  %t185 = sext i32 %a1.first.182 to i64
  %t186 = sext i32 %a1.last.184 to i64
  %t187 = sub i64 %t186, %t185
  %t188 = add i64 %t187, 1
  %t189 = icmp sgt i64 %t185, %t186
  %t190 = select i1 %t189, i64 0, i64 %t188
  %t191 = mul i64 %t190, 1
  %a.block.bytes = add i64 %t191, 8  ; bounds and elements together
  %a.bounds.193 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.194 = getelementptr i8, ptr %a.bounds.193, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.193, ptr %a.bounds.180, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.194, ptr %a.data.179, i64 %t191, i1 false)
  %fat.data.195 = insertvalue {ptr, ptr} undef, ptr %a.data.194, 0
  %fat.196 = insertvalue {ptr, ptr} %fat.data.195, ptr %a.bounds.193, 1
  ret {ptr, ptr} %fat.196
}


; Package body elaboration
define void @sparrow__http__frames___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__frames__read_head_s2190695975.elab  ; Read_Head body elaborated
  store i1 true, ptr @sparrow__http__frames__unmasked_s2636778092.elab  ; Unmasked body elaborated
  store i1 true, ptr @sparrow__http__frames.elab  ; Frames body elaborated
  ret void
}


; String constants
@sparrow__http__frames.elab = linkonce_odr global i1 false
@sparrow__http__frames__total_length_s4204331509.elab = linkonce_odr global i1 false
@sparrow__http__frames__read_head_s2190695975.elab = linkonce_odr global i1 false
@sparrow__http__frames__unmasked_s2636778092.elab = linkonce_odr global i1 false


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
  br i1 %stack.fits, label %L697, label %L696, !prof !1  ; stack extent probe
L696:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L697
L697:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L699, label %L698, !prof !1
L698:
  br label %L700
L700:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L699:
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
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd40, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd41, 1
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
  br i1 %t46, label %L784, label %L785, !prof !0
L784:
  br label %L786
L786:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L785:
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
  br i1 %t87, label %L788, label %L787, !prof !1
L787:
  br label %L786  ; bound check
L788:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L790, label %L789, !prof !1
L789:
  br label %L786  ; bound check
L790:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L792, label %L791, !prof !1
L791:
  br label %L786  ; bound check
L792:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L794, label %L793, !prof !1
L793:
  br label %L786  ; bound check
L794:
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
  br i1 %t139, label %L796, label %L795, !prof !1
L795:
  br label %L786  ; bound check
L796:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 3, i32 11}
!9 = !{i32 0, i32 16}
!10 = !{i8 0, i8 2}
!11 = !{i32 1, i32 -2147483648}
!12 = !{i8 0, i8 3}
!13 = !{i16 100, i16 600}
