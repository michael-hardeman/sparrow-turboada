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

  ; [sparrow-http-hpack_tables.ads:10:4]
  ; CONST Static_Text : {ptr, ptr}
@sparrow__http__hpack_tables__static_text = global {ptr, ptr} zeroinitializer, align 4
  ; [sparrow-http-hpack_tables.ads:24:4]
  ; CONST Static_Size : i32
  ; [sparrow-http-hpack_tables.ads:27:4]
  ; CONST Static_Entries : ptr
@sparrow__http__hpack_tables__static_entries = global [61 x [16 x i8]] zeroinitializer, align 4
  ; [sparrow-http-hpack_tables.ads:49:4]
  ; CONST End_Of_String : i32
@sparrow__http__hpack_tables__end_of_string = linkonce_odr constant i32 256
  ; [sparrow-http-hpack_tables.ads:51:4]
  ; CONST First_Code : ptr
@sparrow__http__hpack_tables__first_code = global [26 x i32] zeroinitializer, align 4
  ; [sparrow-http-hpack_tables.ads:54:4]
  ; CONST Code_Count : ptr
@sparrow__http__hpack_tables__code_count = global [26 x i32] zeroinitializer, align 4
  ; [sparrow-http-hpack_tables.ads:56:4]
  ; CONST First_Symbol : ptr
@sparrow__http__hpack_tables__first_symbol = global [26 x i32] zeroinitializer, align 4
  ; [sparrow-http-hpack_tables.ads:58:4]
  ; CONST By_Code : ptr
@sparrow__http__hpack_tables__by_code = global [257 x i32] zeroinitializer, align 4

; Spec-only package elaboration
define void @sparrow__http__hpack_tables___elab() {
entry:
  %t202 = alloca [16 x i8]  ; record aggregate
  %t232 = alloca [16 x i8]  ; record aggregate
  %t262 = alloca [16 x i8]  ; record aggregate
  %t292 = alloca [16 x i8]  ; record aggregate
  %t322 = alloca [16 x i8]  ; record aggregate
  %t352 = alloca [16 x i8]  ; record aggregate
  %t382 = alloca [16 x i8]  ; record aggregate
  %t412 = alloca [16 x i8]  ; record aggregate
  %t442 = alloca [16 x i8]  ; record aggregate
  %t472 = alloca [16 x i8]  ; record aggregate
  %t502 = alloca [16 x i8]  ; record aggregate
  %t532 = alloca [16 x i8]  ; record aggregate
  %t562 = alloca [16 x i8]  ; record aggregate
  %t592 = alloca [16 x i8]  ; record aggregate
  %t622 = alloca [16 x i8]  ; record aggregate
  %t652 = alloca [16 x i8]  ; record aggregate
  %t682 = alloca [16 x i8]  ; record aggregate
  %t712 = alloca [16 x i8]  ; record aggregate
  %t742 = alloca [16 x i8]  ; record aggregate
  %t772 = alloca [16 x i8]  ; record aggregate
  %t802 = alloca [16 x i8]  ; record aggregate
  %t832 = alloca [16 x i8]  ; record aggregate
  %t862 = alloca [16 x i8]  ; record aggregate
  %t892 = alloca [16 x i8]  ; record aggregate
  %t922 = alloca [16 x i8]  ; record aggregate
  %t952 = alloca [16 x i8]  ; record aggregate
  %t982 = alloca [16 x i8]  ; record aggregate
  %t1012 = alloca [16 x i8]  ; record aggregate
  %t1042 = alloca [16 x i8]  ; record aggregate
  %t1072 = alloca [16 x i8]  ; record aggregate
  %t1102 = alloca [16 x i8]  ; record aggregate
  %t1132 = alloca [16 x i8]  ; record aggregate
  %t1162 = alloca [16 x i8]  ; record aggregate
  %t1192 = alloca [16 x i8]  ; record aggregate
  %t1222 = alloca [16 x i8]  ; record aggregate
  %t1252 = alloca [16 x i8]  ; record aggregate
  %t1282 = alloca [16 x i8]  ; record aggregate
  %t1312 = alloca [16 x i8]  ; record aggregate
  %t1342 = alloca [16 x i8]  ; record aggregate
  %t1372 = alloca [16 x i8]  ; record aggregate
  %t1402 = alloca [16 x i8]  ; record aggregate
  %t1432 = alloca [16 x i8]  ; record aggregate
  %t1462 = alloca [16 x i8]  ; record aggregate
  %t1492 = alloca [16 x i8]  ; record aggregate
  %t1522 = alloca [16 x i8]  ; record aggregate
  %t1552 = alloca [16 x i8]  ; record aggregate
  %t1582 = alloca [16 x i8]  ; record aggregate
  %t1612 = alloca [16 x i8]  ; record aggregate
  %t1642 = alloca [16 x i8]  ; record aggregate
  %t1672 = alloca [16 x i8]  ; record aggregate
  %t1702 = alloca [16 x i8]  ; record aggregate
  %t1732 = alloca [16 x i8]  ; record aggregate
  %t1762 = alloca [16 x i8]  ; record aggregate
  %t1792 = alloca [16 x i8]  ; record aggregate
  %t1822 = alloca [16 x i8]  ; record aggregate
  %t1852 = alloca [16 x i8]  ; record aggregate
  %t1882 = alloca [16 x i8]  ; record aggregate
  %t1912 = alloca [16 x i8]  ; record aggregate
  %t1942 = alloca [16 x i8]  ; record aggregate
  %t1972 = alloca [16 x i8]  ; record aggregate
  %t2002 = alloca [16 x i8]  ; record aggregate
  ; elaborate Static_Text
  %t5 = getelementptr [90 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t8 = getelementptr [90 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.9 = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat.10 = insertvalue {ptr, ptr} %fat.data.9, ptr @.bnd2, 1
  %t11 = getelementptr [90 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.12 = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat.13 = insertvalue {ptr, ptr} %fat.data.12, ptr @.bnd3, 1
  %t14 = getelementptr [90 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.15 = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat.16 = insertvalue {ptr, ptr} %fat.data.15, ptr @.bnd4, 1
  %t17 = getelementptr [90 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.18 = insertvalue {ptr, ptr} undef, ptr %t17, 0
  %fat.19 = insertvalue {ptr, ptr} %fat.data.18, ptr @.bnd5, 1
  %t20 = getelementptr [90 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.21 = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat.22 = insertvalue {ptr, ptr} %fat.data.21, ptr @.bnd6, 1
  %t23 = getelementptr [90 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.24 = insertvalue {ptr, ptr} undef, ptr %t23, 0
  %fat.25 = insertvalue {ptr, ptr} %fat.data.24, ptr @.bnd7, 1
  %t26 = getelementptr [54 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.27 = insertvalue {ptr, ptr} undef, ptr %t26, 0
  %fat.28 = insertvalue {ptr, ptr} %fat.data.27, ptr @.bnd8, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %fat.10, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %a.data.40 = extractvalue {ptr, ptr} %fat.10, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %fat.13, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %a.data.46 = extractvalue {ptr, ptr} %fat.13, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %fat.16, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %a.data.52 = extractvalue {ptr, ptr} %fat.16, 0
  %a.bounds.53 = extractvalue {ptr, ptr} %fat.19, 1
  %a1.first.addr.54 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  %a1.first.55 = load i32, ptr %a1.first.addr.54
  %a1.last.addr.56 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  %a1.last.57 = load i32, ptr %a1.last.addr.56
  %a.data.58 = extractvalue {ptr, ptr} %fat.19, 0
  %a.bounds.59 = extractvalue {ptr, ptr} %fat.22, 1
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.59, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.59, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %a.data.64 = extractvalue {ptr, ptr} %fat.22, 0
  %a.bounds.65 = extractvalue {ptr, ptr} %fat.25, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %a.data.70 = extractvalue {ptr, ptr} %fat.25, 0
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.28, 1
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i32, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i32, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i32, ptr %a1.last.addr.74
  %a.data.76 = extractvalue {ptr, ptr} %fat.28, 0
  %t77 = sext i32 %a1.first to i64
  %t78 = sext i32 %a1.last to i64
  %t79 = sub i64 %t78, %t77
  %t80 = add i64 %t79, 1
  %t81 = icmp sgt i64 %t77, %t78
  %t82 = select i1 %t81, i64 0, i64 %t80
  %t83 = sext i32 %a1.first.37 to i64
  %t84 = sext i32 %a1.last.39 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = add i64 %t82, %t88
  %t90 = sext i32 %a1.first.43 to i64
  %t91 = sext i32 %a1.last.45 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = add i64 %t89, %t95
  %t97 = sext i32 %a1.first.49 to i64
  %t98 = sext i32 %a1.last.51 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i64 %t96, %t102
  %t104 = sext i32 %a1.first.55 to i64
  %t105 = sext i32 %a1.last.57 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = add i64 %t103, %t109
  %t111 = sext i32 %a1.first.61 to i64
  %t112 = sext i32 %a1.last.63 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = add i64 %t110, %t116
  %t118 = sext i32 %a1.first.67 to i64
  %t119 = sext i32 %a1.last.69 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i64 %t117, %t123
  %t125 = sext i32 %a1.first.73 to i64
  %t126 = sext i32 %a1.last.75 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = add i64 %t124, %t130
  %t132 = icmp eq i64 %t82, 0
  %t133 = select i1 %t132, i32 %a1.first.37, i32 %a1.first  ; result low (null-left → right's low)
  %t134 = icmp eq i64 %t89, 0
  %t135 = select i1 %t134, i32 %a1.first.43, i32 %t133  ; result low (null-left → right's low)
  %t136 = icmp eq i64 %t96, 0
  %t137 = select i1 %t136, i32 %a1.first.49, i32 %t135  ; result low (null-left → right's low)
  %t138 = icmp eq i64 %t103, 0
  %t139 = select i1 %t138, i32 %a1.first.55, i32 %t137  ; result low (null-left → right's low)
  %t140 = icmp eq i64 %t110, 0
  %t141 = select i1 %t140, i32 %a1.first.61, i32 %t139  ; result low (null-left → right's low)
  %t142 = icmp eq i64 %t117, 0
  %t143 = select i1 %t142, i32 %a1.first.67, i32 %t141  ; result low (null-left → right's low)
  %t144 = icmp eq i64 %t124, 0
  %t145 = select i1 %t144, i32 %a1.first.73, i32 %t143  ; result low (null-left → right's low)
  %t146 = sext i32 %t145 to i64
  %t147 = add i64 %t146, %t131
  %t148 = sub i64 %t147, 1  ; low + total_len - 1
  %t149 = sext i32 %a1.last.75 to i64
  %t150 = select i1 %t144, i64 %t149, i64 %t148  ; result high (null-left → right's high)
  %t151 = icmp ne i64 %t131, 0
  %t153 = sext i32 2147483647 to i64
  %t154 = icmp sgt i64 %t150, %t153
  %t155 = and i1 %t154, %t151  ; upper-bound check (non-null result)
  br i1 %t155, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t156 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t156)  ; catenation result upper bound exceeds index subtype
  unreachable
L4:
  %a.block.bytes = add i64 %t131, 8  ; bounds and elements together
  %a.bounds.158 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.159 = getelementptr i8, ptr %a.bounds.158, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.159, ptr %a.data, i64 %t82, i1 false)
  %t160 = getelementptr i8, ptr %a.data.159, i64 %t82
  call void @llvm.memcpy.p0.p0.i64(ptr %t160, ptr %a.data.40, i64 %t88, i1 false)
  %t161 = add i64 %t82, %t88  ; past operand 2
  %t162 = getelementptr i8, ptr %a.data.159, i64 %t161
  call void @llvm.memcpy.p0.p0.i64(ptr %t162, ptr %a.data.46, i64 %t95, i1 false)
  %t163 = add i64 %t161, %t95  ; past operand 3
  %t164 = getelementptr i8, ptr %a.data.159, i64 %t163
  call void @llvm.memcpy.p0.p0.i64(ptr %t164, ptr %a.data.52, i64 %t102, i1 false)
  %t165 = add i64 %t163, %t102  ; past operand 4
  %t166 = getelementptr i8, ptr %a.data.159, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t166, ptr %a.data.58, i64 %t109, i1 false)
  %t167 = add i64 %t165, %t109  ; past operand 5
  %t168 = getelementptr i8, ptr %a.data.159, i64 %t167
  call void @llvm.memcpy.p0.p0.i64(ptr %t168, ptr %a.data.64, i64 %t116, i1 false)
  %t169 = add i64 %t167, %t116  ; past operand 6
  %t170 = getelementptr i8, ptr %a.data.159, i64 %t169
  call void @llvm.memcpy.p0.p0.i64(ptr %t170, ptr %a.data.70, i64 %t123, i1 false)
  %t171 = add i64 %t169, %t123  ; past operand 7
  %t172 = getelementptr i8, ptr %a.data.159, i64 %t171
  call void @llvm.memcpy.p0.p0.i64(ptr %t172, ptr %a.data.76, i64 %t130, i1 false)
  %t173 = trunc i64 %t150 to i32
  %a1.first.addr.174 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  store i32 %t145, ptr %a1.first.addr.174
  %a1.last.addr.175 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  store i32 %t173, ptr %a1.last.addr.175
  %fat.data.176 = insertvalue {ptr, ptr} undef, ptr %a.data.159, 0
  %fat.177 = insertvalue {ptr, ptr} %fat.data.176, ptr %a.bounds.158, 1
  %a.bounds.178 = extractvalue {ptr, ptr} %fat.177, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %a1.first.addr.183 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.184 = load i32, ptr %a1.first.addr.183
  %a1.last.addr.185 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.186 = load i32, ptr %a1.last.addr.185
  %t187 = sext i32 %a1.first.184 to i64
  %t188 = sext i32 %a1.last.186 to i64
  %t189 = sub i64 %t188, %t187
  %t190 = add i64 %t189, 1
  %t191 = icmp sgt i64 %t187, %t188
  %t192 = select i1 %t191, i64 0, i64 %t190
  %t193 = call ptr @__ada_allocate (i64 %t192)
  %a.data.194 = extractvalue {ptr, ptr} %fat.177, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t193, ptr %a.data.194, i64 %t192, i1 false)
  %t195 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.196 = getelementptr inbounds i32, ptr %t195, i32 0
  store i32 %a1.first.180, ptr %a1.first.addr.196
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %t195, i32 1
  store i32 %a1.last.182, ptr %a1.last.addr.197
  %fat.data.198 = insertvalue {ptr, ptr} undef, ptr %t193, 0
  %fat.199 = insertvalue {ptr, ptr} %fat.data.198, ptr %t195, 1
  store {ptr, ptr} %fat.199, ptr @sparrow__http__hpack_tables__static_text
  ; elaborate Static_Entries
  %t201 = getelementptr i8, ptr @sparrow__http__hpack_tables__static_entries, i64 0
  %t203 = getelementptr i8, ptr %t202, i64 0  ; field
  %t204 = add i32 0, 1
  %t207 = icmp sge i32 %t204, 0
  %t208 = icmp sle i32 %t204, 2147483647
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L7, label %L6, !prof !1
L6:
  br label %L5  ; bound check
L7:
  store i32 %t204, ptr %t203
  %t210 = getelementptr i8, ptr %t202, i64 4  ; field
  %t211 = add i32 0, 10
  %t214 = icmp sge i32 %t211, 0
  %t215 = icmp sle i32 %t211, 2147483647
  %t216 = and i1 %t214, %t215
  br i1 %t216, label %L9, label %L8, !prof !1
L8:
  br label %L5  ; bound check
L9:
  store i32 %t211, ptr %t210
  %t217 = getelementptr i8, ptr %t202, i64 8  ; field
  %t218 = add i32 0, 11
  %t221 = icmp sge i32 %t218, 0
  %t222 = icmp sle i32 %t218, 2147483647
  %t223 = and i1 %t221, %t222
  br i1 %t223, label %L11, label %L10, !prof !1
L10:
  br label %L5  ; bound check
L11:
  store i32 %t218, ptr %t217
  %t224 = getelementptr i8, ptr %t202, i64 12  ; field
  %t225 = add i32 0, 10
  %t228 = icmp sge i32 %t225, 0
  %t229 = icmp sle i32 %t225, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L13, label %L12, !prof !1
L12:
  br label %L5  ; bound check
L13:
  store i32 %t225, ptr %t224
  %t231 = getelementptr i8, ptr %t201, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t231, ptr %t202, i64 16, i1 false)
  %t233 = getelementptr i8, ptr %t232, i64 0  ; field
  %t234 = add i32 0, 11
  %t237 = icmp sge i32 %t234, 0
  %t238 = icmp sle i32 %t234, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L15, label %L14, !prof !1
L14:
  br label %L5  ; bound check
L15:
  store i32 %t234, ptr %t233
  %t240 = getelementptr i8, ptr %t232, i64 4  ; field
  %t241 = add i32 0, 17
  %t244 = icmp sge i32 %t241, 0
  %t245 = icmp sle i32 %t241, 2147483647
  %t246 = and i1 %t244, %t245
  br i1 %t246, label %L17, label %L16, !prof !1
L16:
  br label %L5  ; bound check
L17:
  store i32 %t241, ptr %t240
  %t247 = getelementptr i8, ptr %t232, i64 8  ; field
  %t248 = add i32 0, 18
  %t251 = icmp sge i32 %t248, 0
  %t252 = icmp sle i32 %t248, 2147483647
  %t253 = and i1 %t251, %t252
  br i1 %t253, label %L19, label %L18, !prof !1
L18:
  br label %L5  ; bound check
L19:
  store i32 %t248, ptr %t247
  %t254 = getelementptr i8, ptr %t232, i64 12  ; field
  %t255 = add i32 0, 20
  %t258 = icmp sge i32 %t255, 0
  %t259 = icmp sle i32 %t255, 2147483647
  %t260 = and i1 %t258, %t259
  br i1 %t260, label %L21, label %L20, !prof !1
L20:
  br label %L5  ; bound check
L21:
  store i32 %t255, ptr %t254
  %t261 = getelementptr i8, ptr %t201, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t261, ptr %t232, i64 16, i1 false)
  %t263 = getelementptr i8, ptr %t262, i64 0  ; field
  %t264 = add i32 0, 21
  %t267 = icmp sge i32 %t264, 0
  %t268 = icmp sle i32 %t264, 2147483647
  %t269 = and i1 %t267, %t268
  br i1 %t269, label %L23, label %L22, !prof !1
L22:
  br label %L5  ; bound check
L23:
  store i32 %t264, ptr %t263
  %t270 = getelementptr i8, ptr %t262, i64 4  ; field
  %t271 = add i32 0, 27
  %t274 = icmp sge i32 %t271, 0
  %t275 = icmp sle i32 %t271, 2147483647
  %t276 = and i1 %t274, %t275
  br i1 %t276, label %L25, label %L24, !prof !1
L24:
  br label %L5  ; bound check
L25:
  store i32 %t271, ptr %t270
  %t277 = getelementptr i8, ptr %t262, i64 8  ; field
  %t278 = add i32 0, 28
  %t281 = icmp sge i32 %t278, 0
  %t282 = icmp sle i32 %t278, 2147483647
  %t283 = and i1 %t281, %t282
  br i1 %t283, label %L27, label %L26, !prof !1
L26:
  br label %L5  ; bound check
L27:
  store i32 %t278, ptr %t277
  %t284 = getelementptr i8, ptr %t262, i64 12  ; field
  %t285 = add i32 0, 31
  %t288 = icmp sge i32 %t285, 0
  %t289 = icmp sle i32 %t285, 2147483647
  %t290 = and i1 %t288, %t289
  br i1 %t290, label %L29, label %L28, !prof !1
L28:
  br label %L5  ; bound check
L29:
  store i32 %t285, ptr %t284
  %t291 = getelementptr i8, ptr %t201, i64 32
  call void @llvm.memcpy.p0.p0.i64(ptr %t291, ptr %t262, i64 16, i1 false)
  %t293 = getelementptr i8, ptr %t292, i64 0  ; field
  %t294 = add i32 0, 32
  %t297 = icmp sge i32 %t294, 0
  %t298 = icmp sle i32 %t294, 2147483647
  %t299 = and i1 %t297, %t298
  br i1 %t299, label %L31, label %L30, !prof !1
L30:
  br label %L5  ; bound check
L31:
  store i32 %t294, ptr %t293
  %t300 = getelementptr i8, ptr %t292, i64 4  ; field
  %t301 = add i32 0, 36
  %t304 = icmp sge i32 %t301, 0
  %t305 = icmp sle i32 %t301, 2147483647
  %t306 = and i1 %t304, %t305
  br i1 %t306, label %L33, label %L32, !prof !1
L32:
  br label %L5  ; bound check
L33:
  store i32 %t301, ptr %t300
  %t307 = getelementptr i8, ptr %t292, i64 8  ; field
  %t308 = add i32 0, 37
  %t311 = icmp sge i32 %t308, 0
  %t312 = icmp sle i32 %t308, 2147483647
  %t313 = and i1 %t311, %t312
  br i1 %t313, label %L35, label %L34, !prof !1
L34:
  br label %L5  ; bound check
L35:
  store i32 %t308, ptr %t307
  %t314 = getelementptr i8, ptr %t292, i64 12  ; field
  %t315 = add i32 0, 37
  %t318 = icmp sge i32 %t315, 0
  %t319 = icmp sle i32 %t315, 2147483647
  %t320 = and i1 %t318, %t319
  br i1 %t320, label %L37, label %L36, !prof !1
L36:
  br label %L5  ; bound check
L37:
  store i32 %t315, ptr %t314
  %t321 = getelementptr i8, ptr %t201, i64 48
  call void @llvm.memcpy.p0.p0.i64(ptr %t321, ptr %t292, i64 16, i1 false)
  %t323 = getelementptr i8, ptr %t322, i64 0  ; field
  %t324 = add i32 0, 38
  %t327 = icmp sge i32 %t324, 0
  %t328 = icmp sle i32 %t324, 2147483647
  %t329 = and i1 %t327, %t328
  br i1 %t329, label %L39, label %L38, !prof !1
L38:
  br label %L5  ; bound check
L39:
  store i32 %t324, ptr %t323
  %t330 = getelementptr i8, ptr %t322, i64 4  ; field
  %t331 = add i32 0, 42
  %t334 = icmp sge i32 %t331, 0
  %t335 = icmp sle i32 %t331, 2147483647
  %t336 = and i1 %t334, %t335
  br i1 %t336, label %L41, label %L40, !prof !1
L40:
  br label %L5  ; bound check
L41:
  store i32 %t331, ptr %t330
  %t337 = getelementptr i8, ptr %t322, i64 8  ; field
  %t338 = add i32 0, 43
  %t341 = icmp sge i32 %t338, 0
  %t342 = icmp sle i32 %t338, 2147483647
  %t343 = and i1 %t341, %t342
  br i1 %t343, label %L43, label %L42, !prof !1
L42:
  br label %L5  ; bound check
L43:
  store i32 %t338, ptr %t337
  %t344 = getelementptr i8, ptr %t322, i64 12  ; field
  %t345 = add i32 0, 53
  %t348 = icmp sge i32 %t345, 0
  %t349 = icmp sle i32 %t345, 2147483647
  %t350 = and i1 %t348, %t349
  br i1 %t350, label %L45, label %L44, !prof !1
L44:
  br label %L5  ; bound check
L45:
  store i32 %t345, ptr %t344
  %t351 = getelementptr i8, ptr %t201, i64 64
  call void @llvm.memcpy.p0.p0.i64(ptr %t351, ptr %t322, i64 16, i1 false)
  %t353 = getelementptr i8, ptr %t352, i64 0  ; field
  %t354 = add i32 0, 54
  %t357 = icmp sge i32 %t354, 0
  %t358 = icmp sle i32 %t354, 2147483647
  %t359 = and i1 %t357, %t358
  br i1 %t359, label %L47, label %L46, !prof !1
L46:
  br label %L5  ; bound check
L47:
  store i32 %t354, ptr %t353
  %t360 = getelementptr i8, ptr %t352, i64 4  ; field
  %t361 = add i32 0, 60
  %t364 = icmp sge i32 %t361, 0
  %t365 = icmp sle i32 %t361, 2147483647
  %t366 = and i1 %t364, %t365
  br i1 %t366, label %L49, label %L48, !prof !1
L48:
  br label %L5  ; bound check
L49:
  store i32 %t361, ptr %t360
  %t367 = getelementptr i8, ptr %t352, i64 8  ; field
  %t368 = add i32 0, 61
  %t371 = icmp sge i32 %t368, 0
  %t372 = icmp sle i32 %t368, 2147483647
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L51, label %L50, !prof !1
L50:
  br label %L5  ; bound check
L51:
  store i32 %t368, ptr %t367
  %t374 = getelementptr i8, ptr %t352, i64 12  ; field
  %t375 = add i32 0, 64
  %t378 = icmp sge i32 %t375, 0
  %t379 = icmp sle i32 %t375, 2147483647
  %t380 = and i1 %t378, %t379
  br i1 %t380, label %L53, label %L52, !prof !1
L52:
  br label %L5  ; bound check
L53:
  store i32 %t375, ptr %t374
  %t381 = getelementptr i8, ptr %t201, i64 80
  call void @llvm.memcpy.p0.p0.i64(ptr %t381, ptr %t352, i64 16, i1 false)
  %t383 = getelementptr i8, ptr %t382, i64 0  ; field
  %t384 = add i32 0, 65
  %t387 = icmp sge i32 %t384, 0
  %t388 = icmp sle i32 %t384, 2147483647
  %t389 = and i1 %t387, %t388
  br i1 %t389, label %L55, label %L54, !prof !1
L54:
  br label %L5  ; bound check
L55:
  store i32 %t384, ptr %t383
  %t390 = getelementptr i8, ptr %t382, i64 4  ; field
  %t391 = add i32 0, 71
  %t394 = icmp sge i32 %t391, 0
  %t395 = icmp sle i32 %t391, 2147483647
  %t396 = and i1 %t394, %t395
  br i1 %t396, label %L57, label %L56, !prof !1
L56:
  br label %L5  ; bound check
L57:
  store i32 %t391, ptr %t390
  %t397 = getelementptr i8, ptr %t382, i64 8  ; field
  %t398 = add i32 0, 72
  %t401 = icmp sge i32 %t398, 0
  %t402 = icmp sle i32 %t398, 2147483647
  %t403 = and i1 %t401, %t402
  br i1 %t403, label %L59, label %L58, !prof !1
L58:
  br label %L5  ; bound check
L59:
  store i32 %t398, ptr %t397
  %t404 = getelementptr i8, ptr %t382, i64 12  ; field
  %t405 = add i32 0, 76
  %t408 = icmp sge i32 %t405, 0
  %t409 = icmp sle i32 %t405, 2147483647
  %t410 = and i1 %t408, %t409
  br i1 %t410, label %L61, label %L60, !prof !1
L60:
  br label %L5  ; bound check
L61:
  store i32 %t405, ptr %t404
  %t411 = getelementptr i8, ptr %t201, i64 96
  call void @llvm.memcpy.p0.p0.i64(ptr %t411, ptr %t382, i64 16, i1 false)
  %t413 = getelementptr i8, ptr %t412, i64 0  ; field
  %t414 = add i32 0, 77
  %t417 = icmp sge i32 %t414, 0
  %t418 = icmp sle i32 %t414, 2147483647
  %t419 = and i1 %t417, %t418
  br i1 %t419, label %L63, label %L62, !prof !1
L62:
  br label %L5  ; bound check
L63:
  store i32 %t414, ptr %t413
  %t420 = getelementptr i8, ptr %t412, i64 4  ; field
  %t421 = add i32 0, 83
  %t424 = icmp sge i32 %t421, 0
  %t425 = icmp sle i32 %t421, 2147483647
  %t426 = and i1 %t424, %t425
  br i1 %t426, label %L65, label %L64, !prof !1
L64:
  br label %L5  ; bound check
L65:
  store i32 %t421, ptr %t420
  %t427 = getelementptr i8, ptr %t412, i64 8  ; field
  %t428 = add i32 0, 84
  %t431 = icmp sge i32 %t428, 0
  %t432 = icmp sle i32 %t428, 2147483647
  %t433 = and i1 %t431, %t432
  br i1 %t433, label %L67, label %L66, !prof !1
L66:
  br label %L5  ; bound check
L67:
  store i32 %t428, ptr %t427
  %t434 = getelementptr i8, ptr %t412, i64 12  ; field
  %t435 = add i32 0, 86
  %t438 = icmp sge i32 %t435, 0
  %t439 = icmp sle i32 %t435, 2147483647
  %t440 = and i1 %t438, %t439
  br i1 %t440, label %L69, label %L68, !prof !1
L68:
  br label %L5  ; bound check
L69:
  store i32 %t435, ptr %t434
  %t441 = getelementptr i8, ptr %t201, i64 112
  call void @llvm.memcpy.p0.p0.i64(ptr %t441, ptr %t412, i64 16, i1 false)
  %t443 = getelementptr i8, ptr %t442, i64 0  ; field
  %t444 = add i32 0, 87
  %t447 = icmp sge i32 %t444, 0
  %t448 = icmp sle i32 %t444, 2147483647
  %t449 = and i1 %t447, %t448
  br i1 %t449, label %L71, label %L70, !prof !1
L70:
  br label %L5  ; bound check
L71:
  store i32 %t444, ptr %t443
  %t450 = getelementptr i8, ptr %t442, i64 4  ; field
  %t451 = add i32 0, 93
  %t454 = icmp sge i32 %t451, 0
  %t455 = icmp sle i32 %t451, 2147483647
  %t456 = and i1 %t454, %t455
  br i1 %t456, label %L73, label %L72, !prof !1
L72:
  br label %L5  ; bound check
L73:
  store i32 %t451, ptr %t450
  %t457 = getelementptr i8, ptr %t442, i64 8  ; field
  %t458 = add i32 0, 94
  %t461 = icmp sge i32 %t458, 0
  %t462 = icmp sle i32 %t458, 2147483647
  %t463 = and i1 %t461, %t462
  br i1 %t463, label %L75, label %L74, !prof !1
L74:
  br label %L5  ; bound check
L75:
  store i32 %t458, ptr %t457
  %t464 = getelementptr i8, ptr %t442, i64 12  ; field
  %t465 = add i32 0, 96
  %t468 = icmp sge i32 %t465, 0
  %t469 = icmp sle i32 %t465, 2147483647
  %t470 = and i1 %t468, %t469
  br i1 %t470, label %L77, label %L76, !prof !1
L76:
  br label %L5  ; bound check
L77:
  store i32 %t465, ptr %t464
  %t471 = getelementptr i8, ptr %t201, i64 128
  call void @llvm.memcpy.p0.p0.i64(ptr %t471, ptr %t442, i64 16, i1 false)
  %t473 = getelementptr i8, ptr %t472, i64 0  ; field
  %t474 = add i32 0, 97
  %t477 = icmp sge i32 %t474, 0
  %t478 = icmp sle i32 %t474, 2147483647
  %t479 = and i1 %t477, %t478
  br i1 %t479, label %L79, label %L78, !prof !1
L78:
  br label %L5  ; bound check
L79:
  store i32 %t474, ptr %t473
  %t480 = getelementptr i8, ptr %t472, i64 4  ; field
  %t481 = add i32 0, 103
  %t484 = icmp sge i32 %t481, 0
  %t485 = icmp sle i32 %t481, 2147483647
  %t486 = and i1 %t484, %t485
  br i1 %t486, label %L81, label %L80, !prof !1
L80:
  br label %L5  ; bound check
L81:
  store i32 %t481, ptr %t480
  %t487 = getelementptr i8, ptr %t472, i64 8  ; field
  %t488 = add i32 0, 104
  %t491 = icmp sge i32 %t488, 0
  %t492 = icmp sle i32 %t488, 2147483647
  %t493 = and i1 %t491, %t492
  br i1 %t493, label %L83, label %L82, !prof !1
L82:
  br label %L5  ; bound check
L83:
  store i32 %t488, ptr %t487
  %t494 = getelementptr i8, ptr %t472, i64 12  ; field
  %t495 = add i32 0, 106
  %t498 = icmp sge i32 %t495, 0
  %t499 = icmp sle i32 %t495, 2147483647
  %t500 = and i1 %t498, %t499
  br i1 %t500, label %L85, label %L84, !prof !1
L84:
  br label %L5  ; bound check
L85:
  store i32 %t495, ptr %t494
  %t501 = getelementptr i8, ptr %t201, i64 144
  call void @llvm.memcpy.p0.p0.i64(ptr %t501, ptr %t472, i64 16, i1 false)
  %t503 = getelementptr i8, ptr %t502, i64 0  ; field
  %t504 = add i32 0, 107
  %t507 = icmp sge i32 %t504, 0
  %t508 = icmp sle i32 %t504, 2147483647
  %t509 = and i1 %t507, %t508
  br i1 %t509, label %L87, label %L86, !prof !1
L86:
  br label %L5  ; bound check
L87:
  store i32 %t504, ptr %t503
  %t510 = getelementptr i8, ptr %t502, i64 4  ; field
  %t511 = add i32 0, 113
  %t514 = icmp sge i32 %t511, 0
  %t515 = icmp sle i32 %t511, 2147483647
  %t516 = and i1 %t514, %t515
  br i1 %t516, label %L89, label %L88, !prof !1
L88:
  br label %L5  ; bound check
L89:
  store i32 %t511, ptr %t510
  %t517 = getelementptr i8, ptr %t502, i64 8  ; field
  %t518 = add i32 0, 114
  %t521 = icmp sge i32 %t518, 0
  %t522 = icmp sle i32 %t518, 2147483647
  %t523 = and i1 %t521, %t522
  br i1 %t523, label %L91, label %L90, !prof !1
L90:
  br label %L5  ; bound check
L91:
  store i32 %t518, ptr %t517
  %t524 = getelementptr i8, ptr %t502, i64 12  ; field
  %t525 = add i32 0, 116
  %t528 = icmp sge i32 %t525, 0
  %t529 = icmp sle i32 %t525, 2147483647
  %t530 = and i1 %t528, %t529
  br i1 %t530, label %L93, label %L92, !prof !1
L92:
  br label %L5  ; bound check
L93:
  store i32 %t525, ptr %t524
  %t531 = getelementptr i8, ptr %t201, i64 160
  call void @llvm.memcpy.p0.p0.i64(ptr %t531, ptr %t502, i64 16, i1 false)
  %t533 = getelementptr i8, ptr %t532, i64 0  ; field
  %t534 = add i32 0, 117
  %t537 = icmp sge i32 %t534, 0
  %t538 = icmp sle i32 %t534, 2147483647
  %t539 = and i1 %t537, %t538
  br i1 %t539, label %L95, label %L94, !prof !1
L94:
  br label %L5  ; bound check
L95:
  store i32 %t534, ptr %t533
  %t540 = getelementptr i8, ptr %t532, i64 4  ; field
  %t541 = add i32 0, 123
  %t544 = icmp sge i32 %t541, 0
  %t545 = icmp sle i32 %t541, 2147483647
  %t546 = and i1 %t544, %t545
  br i1 %t546, label %L97, label %L96, !prof !1
L96:
  br label %L5  ; bound check
L97:
  store i32 %t541, ptr %t540
  %t547 = getelementptr i8, ptr %t532, i64 8  ; field
  %t548 = add i32 0, 124
  %t551 = icmp sge i32 %t548, 0
  %t552 = icmp sle i32 %t548, 2147483647
  %t553 = and i1 %t551, %t552
  br i1 %t553, label %L99, label %L98, !prof !1
L98:
  br label %L5  ; bound check
L99:
  store i32 %t548, ptr %t547
  %t554 = getelementptr i8, ptr %t532, i64 12  ; field
  %t555 = add i32 0, 126
  %t558 = icmp sge i32 %t555, 0
  %t559 = icmp sle i32 %t555, 2147483647
  %t560 = and i1 %t558, %t559
  br i1 %t560, label %L101, label %L100, !prof !1
L100:
  br label %L5  ; bound check
L101:
  store i32 %t555, ptr %t554
  %t561 = getelementptr i8, ptr %t201, i64 176
  call void @llvm.memcpy.p0.p0.i64(ptr %t561, ptr %t532, i64 16, i1 false)
  %t563 = getelementptr i8, ptr %t562, i64 0  ; field
  %t564 = add i32 0, 127
  %t567 = icmp sge i32 %t564, 0
  %t568 = icmp sle i32 %t564, 2147483647
  %t569 = and i1 %t567, %t568
  br i1 %t569, label %L103, label %L102, !prof !1
L102:
  br label %L5  ; bound check
L103:
  store i32 %t564, ptr %t563
  %t570 = getelementptr i8, ptr %t562, i64 4  ; field
  %t571 = add i32 0, 133
  %t574 = icmp sge i32 %t571, 0
  %t575 = icmp sle i32 %t571, 2147483647
  %t576 = and i1 %t574, %t575
  br i1 %t576, label %L105, label %L104, !prof !1
L104:
  br label %L5  ; bound check
L105:
  store i32 %t571, ptr %t570
  %t577 = getelementptr i8, ptr %t562, i64 8  ; field
  %t578 = add i32 0, 134
  %t581 = icmp sge i32 %t578, 0
  %t582 = icmp sle i32 %t578, 2147483647
  %t583 = and i1 %t581, %t582
  br i1 %t583, label %L107, label %L106, !prof !1
L106:
  br label %L5  ; bound check
L107:
  store i32 %t578, ptr %t577
  %t584 = getelementptr i8, ptr %t562, i64 12  ; field
  %t585 = add i32 0, 136
  %t588 = icmp sge i32 %t585, 0
  %t589 = icmp sle i32 %t585, 2147483647
  %t590 = and i1 %t588, %t589
  br i1 %t590, label %L109, label %L108, !prof !1
L108:
  br label %L5  ; bound check
L109:
  store i32 %t585, ptr %t584
  %t591 = getelementptr i8, ptr %t201, i64 192
  call void @llvm.memcpy.p0.p0.i64(ptr %t591, ptr %t562, i64 16, i1 false)
  %t593 = getelementptr i8, ptr %t592, i64 0  ; field
  %t594 = add i32 0, 137
  %t597 = icmp sge i32 %t594, 0
  %t598 = icmp sle i32 %t594, 2147483647
  %t599 = and i1 %t597, %t598
  br i1 %t599, label %L111, label %L110, !prof !1
L110:
  br label %L5  ; bound check
L111:
  store i32 %t594, ptr %t593
  %t600 = getelementptr i8, ptr %t592, i64 4  ; field
  %t601 = add i32 0, 143
  %t604 = icmp sge i32 %t601, 0
  %t605 = icmp sle i32 %t601, 2147483647
  %t606 = and i1 %t604, %t605
  br i1 %t606, label %L113, label %L112, !prof !1
L112:
  br label %L5  ; bound check
L113:
  store i32 %t601, ptr %t600
  %t607 = getelementptr i8, ptr %t592, i64 8  ; field
  %t608 = add i32 0, 144
  %t611 = icmp sge i32 %t608, 0
  %t612 = icmp sle i32 %t608, 2147483647
  %t613 = and i1 %t611, %t612
  br i1 %t613, label %L115, label %L114, !prof !1
L114:
  br label %L5  ; bound check
L115:
  store i32 %t608, ptr %t607
  %t614 = getelementptr i8, ptr %t592, i64 12  ; field
  %t615 = add i32 0, 146
  %t618 = icmp sge i32 %t615, 0
  %t619 = icmp sle i32 %t615, 2147483647
  %t620 = and i1 %t618, %t619
  br i1 %t620, label %L117, label %L116, !prof !1
L116:
  br label %L5  ; bound check
L117:
  store i32 %t615, ptr %t614
  %t621 = getelementptr i8, ptr %t201, i64 208
  call void @llvm.memcpy.p0.p0.i64(ptr %t621, ptr %t592, i64 16, i1 false)
  %t623 = getelementptr i8, ptr %t622, i64 0  ; field
  %t624 = add i32 0, 147
  %t627 = icmp sge i32 %t624, 0
  %t628 = icmp sle i32 %t624, 2147483647
  %t629 = and i1 %t627, %t628
  br i1 %t629, label %L119, label %L118, !prof !1
L118:
  br label %L5  ; bound check
L119:
  store i32 %t624, ptr %t623
  %t630 = getelementptr i8, ptr %t622, i64 4  ; field
  %t631 = add i32 0, 160
  %t634 = icmp sge i32 %t631, 0
  %t635 = icmp sle i32 %t631, 2147483647
  %t636 = and i1 %t634, %t635
  br i1 %t636, label %L121, label %L120, !prof !1
L120:
  br label %L5  ; bound check
L121:
  store i32 %t631, ptr %t630
  %t637 = getelementptr i8, ptr %t622, i64 8  ; field
  %t638 = add i32 0, 161
  %t641 = icmp sge i32 %t638, 0
  %t642 = icmp sle i32 %t638, 2147483647
  %t643 = and i1 %t641, %t642
  br i1 %t643, label %L123, label %L122, !prof !1
L122:
  br label %L5  ; bound check
L123:
  store i32 %t638, ptr %t637
  %t644 = getelementptr i8, ptr %t622, i64 12  ; field
  %t645 = add i32 0, 160
  %t648 = icmp sge i32 %t645, 0
  %t649 = icmp sle i32 %t645, 2147483647
  %t650 = and i1 %t648, %t649
  br i1 %t650, label %L125, label %L124, !prof !1
L124:
  br label %L5  ; bound check
L125:
  store i32 %t645, ptr %t644
  %t651 = getelementptr i8, ptr %t201, i64 224
  call void @llvm.memcpy.p0.p0.i64(ptr %t651, ptr %t622, i64 16, i1 false)
  %t653 = getelementptr i8, ptr %t652, i64 0  ; field
  %t654 = add i32 0, 161
  %t657 = icmp sge i32 %t654, 0
  %t658 = icmp sle i32 %t654, 2147483647
  %t659 = and i1 %t657, %t658
  br i1 %t659, label %L127, label %L126, !prof !1
L126:
  br label %L5  ; bound check
L127:
  store i32 %t654, ptr %t653
  %t660 = getelementptr i8, ptr %t652, i64 4  ; field
  %t661 = add i32 0, 175
  %t664 = icmp sge i32 %t661, 0
  %t665 = icmp sle i32 %t661, 2147483647
  %t666 = and i1 %t664, %t665
  br i1 %t666, label %L129, label %L128, !prof !1
L128:
  br label %L5  ; bound check
L129:
  store i32 %t661, ptr %t660
  %t667 = getelementptr i8, ptr %t652, i64 8  ; field
  %t668 = add i32 0, 176
  %t671 = icmp sge i32 %t668, 0
  %t672 = icmp sle i32 %t668, 2147483647
  %t673 = and i1 %t671, %t672
  br i1 %t673, label %L131, label %L130, !prof !1
L130:
  br label %L5  ; bound check
L131:
  store i32 %t668, ptr %t667
  %t674 = getelementptr i8, ptr %t652, i64 12  ; field
  %t675 = add i32 0, 188
  %t678 = icmp sge i32 %t675, 0
  %t679 = icmp sle i32 %t675, 2147483647
  %t680 = and i1 %t678, %t679
  br i1 %t680, label %L133, label %L132, !prof !1
L132:
  br label %L5  ; bound check
L133:
  store i32 %t675, ptr %t674
  %t681 = getelementptr i8, ptr %t201, i64 240
  call void @llvm.memcpy.p0.p0.i64(ptr %t681, ptr %t652, i64 16, i1 false)
  %t683 = getelementptr i8, ptr %t682, i64 0  ; field
  %t684 = add i32 0, 189
  %t687 = icmp sge i32 %t684, 0
  %t688 = icmp sle i32 %t684, 2147483647
  %t689 = and i1 %t687, %t688
  br i1 %t689, label %L135, label %L134, !prof !1
L134:
  br label %L5  ; bound check
L135:
  store i32 %t684, ptr %t683
  %t690 = getelementptr i8, ptr %t682, i64 4  ; field
  %t691 = add i32 0, 203
  %t694 = icmp sge i32 %t691, 0
  %t695 = icmp sle i32 %t691, 2147483647
  %t696 = and i1 %t694, %t695
  br i1 %t696, label %L137, label %L136, !prof !1
L136:
  br label %L5  ; bound check
L137:
  store i32 %t691, ptr %t690
  %t697 = getelementptr i8, ptr %t682, i64 8  ; field
  %t698 = add i32 0, 204
  %t701 = icmp sge i32 %t698, 0
  %t702 = icmp sle i32 %t698, 2147483647
  %t703 = and i1 %t701, %t702
  br i1 %t703, label %L139, label %L138, !prof !1
L138:
  br label %L5  ; bound check
L139:
  store i32 %t698, ptr %t697
  %t704 = getelementptr i8, ptr %t682, i64 12  ; field
  %t705 = add i32 0, 203
  %t708 = icmp sge i32 %t705, 0
  %t709 = icmp sle i32 %t705, 2147483647
  %t710 = and i1 %t708, %t709
  br i1 %t710, label %L141, label %L140, !prof !1
L140:
  br label %L5  ; bound check
L141:
  store i32 %t705, ptr %t704
  %t711 = getelementptr i8, ptr %t201, i64 256
  call void @llvm.memcpy.p0.p0.i64(ptr %t711, ptr %t682, i64 16, i1 false)
  %t713 = getelementptr i8, ptr %t712, i64 0  ; field
  %t714 = add i32 0, 204
  %t717 = icmp sge i32 %t714, 0
  %t718 = icmp sle i32 %t714, 2147483647
  %t719 = and i1 %t717, %t718
  br i1 %t719, label %L143, label %L142, !prof !1
L142:
  br label %L5  ; bound check
L143:
  store i32 %t714, ptr %t713
  %t720 = getelementptr i8, ptr %t712, i64 4  ; field
  %t721 = add i32 0, 216
  %t724 = icmp sge i32 %t721, 0
  %t725 = icmp sle i32 %t721, 2147483647
  %t726 = and i1 %t724, %t725
  br i1 %t726, label %L145, label %L144, !prof !1
L144:
  br label %L5  ; bound check
L145:
  store i32 %t721, ptr %t720
  %t727 = getelementptr i8, ptr %t712, i64 8  ; field
  %t728 = add i32 0, 217
  %t731 = icmp sge i32 %t728, 0
  %t732 = icmp sle i32 %t728, 2147483647
  %t733 = and i1 %t731, %t732
  br i1 %t733, label %L147, label %L146, !prof !1
L146:
  br label %L5  ; bound check
L147:
  store i32 %t728, ptr %t727
  %t734 = getelementptr i8, ptr %t712, i64 12  ; field
  %t735 = add i32 0, 216
  %t738 = icmp sge i32 %t735, 0
  %t739 = icmp sle i32 %t735, 2147483647
  %t740 = and i1 %t738, %t739
  br i1 %t740, label %L149, label %L148, !prof !1
L148:
  br label %L5  ; bound check
L149:
  store i32 %t735, ptr %t734
  %t741 = getelementptr i8, ptr %t201, i64 272
  call void @llvm.memcpy.p0.p0.i64(ptr %t741, ptr %t712, i64 16, i1 false)
  %t743 = getelementptr i8, ptr %t742, i64 0  ; field
  %t744 = add i32 0, 217
  %t747 = icmp sge i32 %t744, 0
  %t748 = icmp sle i32 %t744, 2147483647
  %t749 = and i1 %t747, %t748
  br i1 %t749, label %L151, label %L150, !prof !1
L150:
  br label %L5  ; bound check
L151:
  store i32 %t744, ptr %t743
  %t750 = getelementptr i8, ptr %t742, i64 4  ; field
  %t751 = add i32 0, 222
  %t754 = icmp sge i32 %t751, 0
  %t755 = icmp sle i32 %t751, 2147483647
  %t756 = and i1 %t754, %t755
  br i1 %t756, label %L153, label %L152, !prof !1
L152:
  br label %L5  ; bound check
L153:
  store i32 %t751, ptr %t750
  %t757 = getelementptr i8, ptr %t742, i64 8  ; field
  %t758 = add i32 0, 223
  %t761 = icmp sge i32 %t758, 0
  %t762 = icmp sle i32 %t758, 2147483647
  %t763 = and i1 %t761, %t762
  br i1 %t763, label %L155, label %L154, !prof !1
L154:
  br label %L5  ; bound check
L155:
  store i32 %t758, ptr %t757
  %t764 = getelementptr i8, ptr %t742, i64 12  ; field
  %t765 = add i32 0, 222
  %t768 = icmp sge i32 %t765, 0
  %t769 = icmp sle i32 %t765, 2147483647
  %t770 = and i1 %t768, %t769
  br i1 %t770, label %L157, label %L156, !prof !1
L156:
  br label %L5  ; bound check
L157:
  store i32 %t765, ptr %t764
  %t771 = getelementptr i8, ptr %t201, i64 288
  call void @llvm.memcpy.p0.p0.i64(ptr %t771, ptr %t742, i64 16, i1 false)
  %t773 = getelementptr i8, ptr %t772, i64 0  ; field
  %t774 = add i32 0, 223
  %t777 = icmp sge i32 %t774, 0
  %t778 = icmp sle i32 %t774, 2147483647
  %t779 = and i1 %t777, %t778
  br i1 %t779, label %L159, label %L158, !prof !1
L158:
  br label %L5  ; bound check
L159:
  store i32 %t774, ptr %t773
  %t780 = getelementptr i8, ptr %t772, i64 4  ; field
  %t781 = add i32 0, 249
  %t784 = icmp sge i32 %t781, 0
  %t785 = icmp sle i32 %t781, 2147483647
  %t786 = and i1 %t784, %t785
  br i1 %t786, label %L161, label %L160, !prof !1
L160:
  br label %L5  ; bound check
L161:
  store i32 %t781, ptr %t780
  %t787 = getelementptr i8, ptr %t772, i64 8  ; field
  %t788 = add i32 0, 250
  %t791 = icmp sge i32 %t788, 0
  %t792 = icmp sle i32 %t788, 2147483647
  %t793 = and i1 %t791, %t792
  br i1 %t793, label %L163, label %L162, !prof !1
L162:
  br label %L5  ; bound check
L163:
  store i32 %t788, ptr %t787
  %t794 = getelementptr i8, ptr %t772, i64 12  ; field
  %t795 = add i32 0, 249
  %t798 = icmp sge i32 %t795, 0
  %t799 = icmp sle i32 %t795, 2147483647
  %t800 = and i1 %t798, %t799
  br i1 %t800, label %L165, label %L164, !prof !1
L164:
  br label %L5  ; bound check
L165:
  store i32 %t795, ptr %t794
  %t801 = getelementptr i8, ptr %t201, i64 304
  call void @llvm.memcpy.p0.p0.i64(ptr %t801, ptr %t772, i64 16, i1 false)
  %t803 = getelementptr i8, ptr %t802, i64 0  ; field
  %t804 = add i32 0, 250
  %t807 = icmp sge i32 %t804, 0
  %t808 = icmp sle i32 %t804, 2147483647
  %t809 = and i1 %t807, %t808
  br i1 %t809, label %L167, label %L166, !prof !1
L166:
  br label %L5  ; bound check
L167:
  store i32 %t804, ptr %t803
  %t810 = getelementptr i8, ptr %t802, i64 4  ; field
  %t811 = add i32 0, 252
  %t814 = icmp sge i32 %t811, 0
  %t815 = icmp sle i32 %t811, 2147483647
  %t816 = and i1 %t814, %t815
  br i1 %t816, label %L169, label %L168, !prof !1
L168:
  br label %L5  ; bound check
L169:
  store i32 %t811, ptr %t810
  %t817 = getelementptr i8, ptr %t802, i64 8  ; field
  %t818 = add i32 0, 253
  %t821 = icmp sge i32 %t818, 0
  %t822 = icmp sle i32 %t818, 2147483647
  %t823 = and i1 %t821, %t822
  br i1 %t823, label %L171, label %L170, !prof !1
L170:
  br label %L5  ; bound check
L171:
  store i32 %t818, ptr %t817
  %t824 = getelementptr i8, ptr %t802, i64 12  ; field
  %t825 = add i32 0, 252
  %t828 = icmp sge i32 %t825, 0
  %t829 = icmp sle i32 %t825, 2147483647
  %t830 = and i1 %t828, %t829
  br i1 %t830, label %L173, label %L172, !prof !1
L172:
  br label %L5  ; bound check
L173:
  store i32 %t825, ptr %t824
  %t831 = getelementptr i8, ptr %t201, i64 320
  call void @llvm.memcpy.p0.p0.i64(ptr %t831, ptr %t802, i64 16, i1 false)
  %t833 = getelementptr i8, ptr %t832, i64 0  ; field
  %t834 = add i32 0, 253
  %t837 = icmp sge i32 %t834, 0
  %t838 = icmp sle i32 %t834, 2147483647
  %t839 = and i1 %t837, %t838
  br i1 %t839, label %L175, label %L174, !prof !1
L174:
  br label %L5  ; bound check
L175:
  store i32 %t834, ptr %t833
  %t840 = getelementptr i8, ptr %t832, i64 4  ; field
  %t841 = add i32 0, 257
  %t844 = icmp sge i32 %t841, 0
  %t845 = icmp sle i32 %t841, 2147483647
  %t846 = and i1 %t844, %t845
  br i1 %t846, label %L177, label %L176, !prof !1
L176:
  br label %L5  ; bound check
L177:
  store i32 %t841, ptr %t840
  %t847 = getelementptr i8, ptr %t832, i64 8  ; field
  %t848 = add i32 0, 258
  %t851 = icmp sge i32 %t848, 0
  %t852 = icmp sle i32 %t848, 2147483647
  %t853 = and i1 %t851, %t852
  br i1 %t853, label %L179, label %L178, !prof !1
L178:
  br label %L5  ; bound check
L179:
  store i32 %t848, ptr %t847
  %t854 = getelementptr i8, ptr %t832, i64 12  ; field
  %t855 = add i32 0, 257
  %t858 = icmp sge i32 %t855, 0
  %t859 = icmp sle i32 %t855, 2147483647
  %t860 = and i1 %t858, %t859
  br i1 %t860, label %L181, label %L180, !prof !1
L180:
  br label %L5  ; bound check
L181:
  store i32 %t855, ptr %t854
  %t861 = getelementptr i8, ptr %t201, i64 336
  call void @llvm.memcpy.p0.p0.i64(ptr %t861, ptr %t832, i64 16, i1 false)
  %t863 = getelementptr i8, ptr %t862, i64 0  ; field
  %t864 = add i32 0, 258
  %t867 = icmp sge i32 %t864, 0
  %t868 = icmp sle i32 %t864, 2147483647
  %t869 = and i1 %t867, %t868
  br i1 %t869, label %L183, label %L182, !prof !1
L182:
  br label %L5  ; bound check
L183:
  store i32 %t864, ptr %t863
  %t870 = getelementptr i8, ptr %t862, i64 4  ; field
  %t871 = add i32 0, 270
  %t874 = icmp sge i32 %t871, 0
  %t875 = icmp sle i32 %t871, 2147483647
  %t876 = and i1 %t874, %t875
  br i1 %t876, label %L185, label %L184, !prof !1
L184:
  br label %L5  ; bound check
L185:
  store i32 %t871, ptr %t870
  %t877 = getelementptr i8, ptr %t862, i64 8  ; field
  %t878 = add i32 0, 271
  %t881 = icmp sge i32 %t878, 0
  %t882 = icmp sle i32 %t878, 2147483647
  %t883 = and i1 %t881, %t882
  br i1 %t883, label %L187, label %L186, !prof !1
L186:
  br label %L5  ; bound check
L187:
  store i32 %t878, ptr %t877
  %t884 = getelementptr i8, ptr %t862, i64 12  ; field
  %t885 = add i32 0, 270
  %t888 = icmp sge i32 %t885, 0
  %t889 = icmp sle i32 %t885, 2147483647
  %t890 = and i1 %t888, %t889
  br i1 %t890, label %L189, label %L188, !prof !1
L188:
  br label %L5  ; bound check
L189:
  store i32 %t885, ptr %t884
  %t891 = getelementptr i8, ptr %t201, i64 352
  call void @llvm.memcpy.p0.p0.i64(ptr %t891, ptr %t862, i64 16, i1 false)
  %t893 = getelementptr i8, ptr %t892, i64 0  ; field
  %t894 = add i32 0, 271
  %t897 = icmp sge i32 %t894, 0
  %t898 = icmp sle i32 %t894, 2147483647
  %t899 = and i1 %t897, %t898
  br i1 %t899, label %L191, label %L190, !prof !1
L190:
  br label %L5  ; bound check
L191:
  store i32 %t894, ptr %t893
  %t900 = getelementptr i8, ptr %t892, i64 4  ; field
  %t901 = add i32 0, 283
  %t904 = icmp sge i32 %t901, 0
  %t905 = icmp sle i32 %t901, 2147483647
  %t906 = and i1 %t904, %t905
  br i1 %t906, label %L193, label %L192, !prof !1
L192:
  br label %L5  ; bound check
L193:
  store i32 %t901, ptr %t900
  %t907 = getelementptr i8, ptr %t892, i64 8  ; field
  %t908 = add i32 0, 284
  %t911 = icmp sge i32 %t908, 0
  %t912 = icmp sle i32 %t908, 2147483647
  %t913 = and i1 %t911, %t912
  br i1 %t913, label %L195, label %L194, !prof !1
L194:
  br label %L5  ; bound check
L195:
  store i32 %t908, ptr %t907
  %t914 = getelementptr i8, ptr %t892, i64 12  ; field
  %t915 = add i32 0, 283
  %t918 = icmp sge i32 %t915, 0
  %t919 = icmp sle i32 %t915, 2147483647
  %t920 = and i1 %t918, %t919
  br i1 %t920, label %L197, label %L196, !prof !1
L196:
  br label %L5  ; bound check
L197:
  store i32 %t915, ptr %t914
  %t921 = getelementptr i8, ptr %t201, i64 368
  call void @llvm.memcpy.p0.p0.i64(ptr %t921, ptr %t892, i64 16, i1 false)
  %t923 = getelementptr i8, ptr %t922, i64 0  ; field
  %t924 = add i32 0, 284
  %t927 = icmp sge i32 %t924, 0
  %t928 = icmp sle i32 %t924, 2147483647
  %t929 = and i1 %t927, %t928
  br i1 %t929, label %L199, label %L198, !prof !1
L198:
  br label %L5  ; bound check
L199:
  store i32 %t924, ptr %t923
  %t930 = getelementptr i8, ptr %t922, i64 4  ; field
  %t931 = add i32 0, 302
  %t934 = icmp sge i32 %t931, 0
  %t935 = icmp sle i32 %t931, 2147483647
  %t936 = and i1 %t934, %t935
  br i1 %t936, label %L201, label %L200, !prof !1
L200:
  br label %L5  ; bound check
L201:
  store i32 %t931, ptr %t930
  %t937 = getelementptr i8, ptr %t922, i64 8  ; field
  %t938 = add i32 0, 303
  %t941 = icmp sge i32 %t938, 0
  %t942 = icmp sle i32 %t938, 2147483647
  %t943 = and i1 %t941, %t942
  br i1 %t943, label %L203, label %L202, !prof !1
L202:
  br label %L5  ; bound check
L203:
  store i32 %t938, ptr %t937
  %t944 = getelementptr i8, ptr %t922, i64 12  ; field
  %t945 = add i32 0, 302
  %t948 = icmp sge i32 %t945, 0
  %t949 = icmp sle i32 %t945, 2147483647
  %t950 = and i1 %t948, %t949
  br i1 %t950, label %L205, label %L204, !prof !1
L204:
  br label %L5  ; bound check
L205:
  store i32 %t945, ptr %t944
  %t951 = getelementptr i8, ptr %t201, i64 384
  call void @llvm.memcpy.p0.p0.i64(ptr %t951, ptr %t922, i64 16, i1 false)
  %t953 = getelementptr i8, ptr %t952, i64 0  ; field
  %t954 = add i32 0, 303
  %t957 = icmp sge i32 %t954, 0
  %t958 = icmp sle i32 %t954, 2147483647
  %t959 = and i1 %t957, %t958
  br i1 %t959, label %L207, label %L206, !prof !1
L206:
  br label %L5  ; bound check
L207:
  store i32 %t954, ptr %t953
  %t960 = getelementptr i8, ptr %t952, i64 4  ; field
  %t961 = add i32 0, 318
  %t964 = icmp sge i32 %t961, 0
  %t965 = icmp sle i32 %t961, 2147483647
  %t966 = and i1 %t964, %t965
  br i1 %t966, label %L209, label %L208, !prof !1
L208:
  br label %L5  ; bound check
L209:
  store i32 %t961, ptr %t960
  %t967 = getelementptr i8, ptr %t952, i64 8  ; field
  %t968 = add i32 0, 319
  %t971 = icmp sge i32 %t968, 0
  %t972 = icmp sle i32 %t968, 2147483647
  %t973 = and i1 %t971, %t972
  br i1 %t973, label %L211, label %L210, !prof !1
L210:
  br label %L5  ; bound check
L211:
  store i32 %t968, ptr %t967
  %t974 = getelementptr i8, ptr %t952, i64 12  ; field
  %t975 = add i32 0, 318
  %t978 = icmp sge i32 %t975, 0
  %t979 = icmp sle i32 %t975, 2147483647
  %t980 = and i1 %t978, %t979
  br i1 %t980, label %L213, label %L212, !prof !1
L212:
  br label %L5  ; bound check
L213:
  store i32 %t975, ptr %t974
  %t981 = getelementptr i8, ptr %t201, i64 400
  call void @llvm.memcpy.p0.p0.i64(ptr %t981, ptr %t952, i64 16, i1 false)
  %t983 = getelementptr i8, ptr %t982, i64 0  ; field
  %t984 = add i32 0, 319
  %t987 = icmp sge i32 %t984, 0
  %t988 = icmp sle i32 %t984, 2147483647
  %t989 = and i1 %t987, %t988
  br i1 %t989, label %L215, label %L214, !prof !1
L214:
  br label %L5  ; bound check
L215:
  store i32 %t984, ptr %t983
  %t990 = getelementptr i8, ptr %t982, i64 4  ; field
  %t991 = add i32 0, 334
  %t994 = icmp sge i32 %t991, 0
  %t995 = icmp sle i32 %t991, 2147483647
  %t996 = and i1 %t994, %t995
  br i1 %t996, label %L217, label %L216, !prof !1
L216:
  br label %L5  ; bound check
L217:
  store i32 %t991, ptr %t990
  %t997 = getelementptr i8, ptr %t982, i64 8  ; field
  %t998 = add i32 0, 335
  %t1001 = icmp sge i32 %t998, 0
  %t1002 = icmp sle i32 %t998, 2147483647
  %t1003 = and i1 %t1001, %t1002
  br i1 %t1003, label %L219, label %L218, !prof !1
L218:
  br label %L5  ; bound check
L219:
  store i32 %t998, ptr %t997
  %t1004 = getelementptr i8, ptr %t982, i64 12  ; field
  %t1005 = add i32 0, 334
  %t1008 = icmp sge i32 %t1005, 0
  %t1009 = icmp sle i32 %t1005, 2147483647
  %t1010 = and i1 %t1008, %t1009
  br i1 %t1010, label %L221, label %L220, !prof !1
L220:
  br label %L5  ; bound check
L221:
  store i32 %t1005, ptr %t1004
  %t1011 = getelementptr i8, ptr %t201, i64 416
  call void @llvm.memcpy.p0.p0.i64(ptr %t1011, ptr %t982, i64 16, i1 false)
  %t1013 = getelementptr i8, ptr %t1012, i64 0  ; field
  %t1014 = add i32 0, 335
  %t1017 = icmp sge i32 %t1014, 0
  %t1018 = icmp sle i32 %t1014, 2147483647
  %t1019 = and i1 %t1017, %t1018
  br i1 %t1019, label %L223, label %L222, !prof !1
L222:
  br label %L5  ; bound check
L223:
  store i32 %t1014, ptr %t1013
  %t1020 = getelementptr i8, ptr %t1012, i64 4  ; field
  %t1021 = add i32 0, 348
  %t1024 = icmp sge i32 %t1021, 0
  %t1025 = icmp sle i32 %t1021, 2147483647
  %t1026 = and i1 %t1024, %t1025
  br i1 %t1026, label %L225, label %L224, !prof !1
L224:
  br label %L5  ; bound check
L225:
  store i32 %t1021, ptr %t1020
  %t1027 = getelementptr i8, ptr %t1012, i64 8  ; field
  %t1028 = add i32 0, 349
  %t1031 = icmp sge i32 %t1028, 0
  %t1032 = icmp sle i32 %t1028, 2147483647
  %t1033 = and i1 %t1031, %t1032
  br i1 %t1033, label %L227, label %L226, !prof !1
L226:
  br label %L5  ; bound check
L227:
  store i32 %t1028, ptr %t1027
  %t1034 = getelementptr i8, ptr %t1012, i64 12  ; field
  %t1035 = add i32 0, 348
  %t1038 = icmp sge i32 %t1035, 0
  %t1039 = icmp sle i32 %t1035, 2147483647
  %t1040 = and i1 %t1038, %t1039
  br i1 %t1040, label %L229, label %L228, !prof !1
L228:
  br label %L5  ; bound check
L229:
  store i32 %t1035, ptr %t1034
  %t1041 = getelementptr i8, ptr %t201, i64 432
  call void @llvm.memcpy.p0.p0.i64(ptr %t1041, ptr %t1012, i64 16, i1 false)
  %t1043 = getelementptr i8, ptr %t1042, i64 0  ; field
  %t1044 = add i32 0, 349
  %t1047 = icmp sge i32 %t1044, 0
  %t1048 = icmp sle i32 %t1044, 2147483647
  %t1049 = and i1 %t1047, %t1048
  br i1 %t1049, label %L231, label %L230, !prof !1
L230:
  br label %L5  ; bound check
L231:
  store i32 %t1044, ptr %t1043
  %t1050 = getelementptr i8, ptr %t1042, i64 4  ; field
  %t1051 = add i32 0, 364
  %t1054 = icmp sge i32 %t1051, 0
  %t1055 = icmp sle i32 %t1051, 2147483647
  %t1056 = and i1 %t1054, %t1055
  br i1 %t1056, label %L233, label %L232, !prof !1
L232:
  br label %L5  ; bound check
L233:
  store i32 %t1051, ptr %t1050
  %t1057 = getelementptr i8, ptr %t1042, i64 8  ; field
  %t1058 = add i32 0, 365
  %t1061 = icmp sge i32 %t1058, 0
  %t1062 = icmp sle i32 %t1058, 2147483647
  %t1063 = and i1 %t1061, %t1062
  br i1 %t1063, label %L235, label %L234, !prof !1
L234:
  br label %L5  ; bound check
L235:
  store i32 %t1058, ptr %t1057
  %t1064 = getelementptr i8, ptr %t1042, i64 12  ; field
  %t1065 = add i32 0, 364
  %t1068 = icmp sge i32 %t1065, 0
  %t1069 = icmp sle i32 %t1065, 2147483647
  %t1070 = and i1 %t1068, %t1069
  br i1 %t1070, label %L237, label %L236, !prof !1
L236:
  br label %L5  ; bound check
L237:
  store i32 %t1065, ptr %t1064
  %t1071 = getelementptr i8, ptr %t201, i64 448
  call void @llvm.memcpy.p0.p0.i64(ptr %t1071, ptr %t1042, i64 16, i1 false)
  %t1073 = getelementptr i8, ptr %t1072, i64 0  ; field
  %t1074 = add i32 0, 365
  %t1077 = icmp sge i32 %t1074, 0
  %t1078 = icmp sle i32 %t1074, 2147483647
  %t1079 = and i1 %t1077, %t1078
  br i1 %t1079, label %L239, label %L238, !prof !1
L238:
  br label %L5  ; bound check
L239:
  store i32 %t1074, ptr %t1073
  %t1080 = getelementptr i8, ptr %t1072, i64 4  ; field
  %t1081 = add i32 0, 377
  %t1084 = icmp sge i32 %t1081, 0
  %t1085 = icmp sle i32 %t1081, 2147483647
  %t1086 = and i1 %t1084, %t1085
  br i1 %t1086, label %L241, label %L240, !prof !1
L240:
  br label %L5  ; bound check
L241:
  store i32 %t1081, ptr %t1080
  %t1087 = getelementptr i8, ptr %t1072, i64 8  ; field
  %t1088 = add i32 0, 378
  %t1091 = icmp sge i32 %t1088, 0
  %t1092 = icmp sle i32 %t1088, 2147483647
  %t1093 = and i1 %t1091, %t1092
  br i1 %t1093, label %L243, label %L242, !prof !1
L242:
  br label %L5  ; bound check
L243:
  store i32 %t1088, ptr %t1087
  %t1094 = getelementptr i8, ptr %t1072, i64 12  ; field
  %t1095 = add i32 0, 377
  %t1098 = icmp sge i32 %t1095, 0
  %t1099 = icmp sle i32 %t1095, 2147483647
  %t1100 = and i1 %t1098, %t1099
  br i1 %t1100, label %L245, label %L244, !prof !1
L244:
  br label %L5  ; bound check
L245:
  store i32 %t1095, ptr %t1094
  %t1101 = getelementptr i8, ptr %t201, i64 464
  call void @llvm.memcpy.p0.p0.i64(ptr %t1101, ptr %t1072, i64 16, i1 false)
  %t1103 = getelementptr i8, ptr %t1102, i64 0  ; field
  %t1104 = add i32 0, 378
  %t1107 = icmp sge i32 %t1104, 0
  %t1108 = icmp sle i32 %t1104, 2147483647
  %t1109 = and i1 %t1107, %t1108
  br i1 %t1109, label %L247, label %L246, !prof !1
L246:
  br label %L5  ; bound check
L247:
  store i32 %t1104, ptr %t1103
  %t1110 = getelementptr i8, ptr %t1102, i64 4  ; field
  %t1111 = add i32 0, 389
  %t1114 = icmp sge i32 %t1111, 0
  %t1115 = icmp sle i32 %t1111, 2147483647
  %t1116 = and i1 %t1114, %t1115
  br i1 %t1116, label %L249, label %L248, !prof !1
L248:
  br label %L5  ; bound check
L249:
  store i32 %t1111, ptr %t1110
  %t1117 = getelementptr i8, ptr %t1102, i64 8  ; field
  %t1118 = add i32 0, 390
  %t1121 = icmp sge i32 %t1118, 0
  %t1122 = icmp sle i32 %t1118, 2147483647
  %t1123 = and i1 %t1121, %t1122
  br i1 %t1123, label %L251, label %L250, !prof !1
L250:
  br label %L5  ; bound check
L251:
  store i32 %t1118, ptr %t1117
  %t1124 = getelementptr i8, ptr %t1102, i64 12  ; field
  %t1125 = add i32 0, 389
  %t1128 = icmp sge i32 %t1125, 0
  %t1129 = icmp sle i32 %t1125, 2147483647
  %t1130 = and i1 %t1128, %t1129
  br i1 %t1130, label %L253, label %L252, !prof !1
L252:
  br label %L5  ; bound check
L253:
  store i32 %t1125, ptr %t1124
  %t1131 = getelementptr i8, ptr %t201, i64 480
  call void @llvm.memcpy.p0.p0.i64(ptr %t1131, ptr %t1102, i64 16, i1 false)
  %t1133 = getelementptr i8, ptr %t1132, i64 0  ; field
  %t1134 = add i32 0, 390
  %t1137 = icmp sge i32 %t1134, 0
  %t1138 = icmp sle i32 %t1134, 2147483647
  %t1139 = and i1 %t1137, %t1138
  br i1 %t1139, label %L255, label %L254, !prof !1
L254:
  br label %L5  ; bound check
L255:
  store i32 %t1134, ptr %t1133
  %t1140 = getelementptr i8, ptr %t1132, i64 4  ; field
  %t1141 = add i32 0, 395
  %t1144 = icmp sge i32 %t1141, 0
  %t1145 = icmp sle i32 %t1141, 2147483647
  %t1146 = and i1 %t1144, %t1145
  br i1 %t1146, label %L257, label %L256, !prof !1
L256:
  br label %L5  ; bound check
L257:
  store i32 %t1141, ptr %t1140
  %t1147 = getelementptr i8, ptr %t1132, i64 8  ; field
  %t1148 = add i32 0, 396
  %t1151 = icmp sge i32 %t1148, 0
  %t1152 = icmp sle i32 %t1148, 2147483647
  %t1153 = and i1 %t1151, %t1152
  br i1 %t1153, label %L259, label %L258, !prof !1
L258:
  br label %L5  ; bound check
L259:
  store i32 %t1148, ptr %t1147
  %t1154 = getelementptr i8, ptr %t1132, i64 12  ; field
  %t1155 = add i32 0, 395
  %t1158 = icmp sge i32 %t1155, 0
  %t1159 = icmp sle i32 %t1155, 2147483647
  %t1160 = and i1 %t1158, %t1159
  br i1 %t1160, label %L261, label %L260, !prof !1
L260:
  br label %L5  ; bound check
L261:
  store i32 %t1155, ptr %t1154
  %t1161 = getelementptr i8, ptr %t201, i64 496
  call void @llvm.memcpy.p0.p0.i64(ptr %t1161, ptr %t1132, i64 16, i1 false)
  %t1163 = getelementptr i8, ptr %t1162, i64 0  ; field
  %t1164 = add i32 0, 396
  %t1167 = icmp sge i32 %t1164, 0
  %t1168 = icmp sle i32 %t1164, 2147483647
  %t1169 = and i1 %t1167, %t1168
  br i1 %t1169, label %L263, label %L262, !prof !1
L262:
  br label %L5  ; bound check
L263:
  store i32 %t1164, ptr %t1163
  %t1170 = getelementptr i8, ptr %t1162, i64 4  ; field
  %t1171 = add i32 0, 399
  %t1174 = icmp sge i32 %t1171, 0
  %t1175 = icmp sle i32 %t1171, 2147483647
  %t1176 = and i1 %t1174, %t1175
  br i1 %t1176, label %L265, label %L264, !prof !1
L264:
  br label %L5  ; bound check
L265:
  store i32 %t1171, ptr %t1170
  %t1177 = getelementptr i8, ptr %t1162, i64 8  ; field
  %t1178 = add i32 0, 400
  %t1181 = icmp sge i32 %t1178, 0
  %t1182 = icmp sle i32 %t1178, 2147483647
  %t1183 = and i1 %t1181, %t1182
  br i1 %t1183, label %L267, label %L266, !prof !1
L266:
  br label %L5  ; bound check
L267:
  store i32 %t1178, ptr %t1177
  %t1184 = getelementptr i8, ptr %t1162, i64 12  ; field
  %t1185 = add i32 0, 399
  %t1188 = icmp sge i32 %t1185, 0
  %t1189 = icmp sle i32 %t1185, 2147483647
  %t1190 = and i1 %t1188, %t1189
  br i1 %t1190, label %L269, label %L268, !prof !1
L268:
  br label %L5  ; bound check
L269:
  store i32 %t1185, ptr %t1184
  %t1191 = getelementptr i8, ptr %t201, i64 512
  call void @llvm.memcpy.p0.p0.i64(ptr %t1191, ptr %t1162, i64 16, i1 false)
  %t1193 = getelementptr i8, ptr %t1192, i64 0  ; field
  %t1194 = add i32 0, 400
  %t1197 = icmp sge i32 %t1194, 0
  %t1198 = icmp sle i32 %t1194, 2147483647
  %t1199 = and i1 %t1197, %t1198
  br i1 %t1199, label %L271, label %L270, !prof !1
L270:
  br label %L5  ; bound check
L271:
  store i32 %t1194, ptr %t1193
  %t1200 = getelementptr i8, ptr %t1192, i64 4  ; field
  %t1201 = add i32 0, 403
  %t1204 = icmp sge i32 %t1201, 0
  %t1205 = icmp sle i32 %t1201, 2147483647
  %t1206 = and i1 %t1204, %t1205
  br i1 %t1206, label %L273, label %L272, !prof !1
L272:
  br label %L5  ; bound check
L273:
  store i32 %t1201, ptr %t1200
  %t1207 = getelementptr i8, ptr %t1192, i64 8  ; field
  %t1208 = add i32 0, 404
  %t1211 = icmp sge i32 %t1208, 0
  %t1212 = icmp sle i32 %t1208, 2147483647
  %t1213 = and i1 %t1211, %t1212
  br i1 %t1213, label %L275, label %L274, !prof !1
L274:
  br label %L5  ; bound check
L275:
  store i32 %t1208, ptr %t1207
  %t1214 = getelementptr i8, ptr %t1192, i64 12  ; field
  %t1215 = add i32 0, 403
  %t1218 = icmp sge i32 %t1215, 0
  %t1219 = icmp sle i32 %t1215, 2147483647
  %t1220 = and i1 %t1218, %t1219
  br i1 %t1220, label %L277, label %L276, !prof !1
L276:
  br label %L5  ; bound check
L277:
  store i32 %t1215, ptr %t1214
  %t1221 = getelementptr i8, ptr %t201, i64 528
  call void @llvm.memcpy.p0.p0.i64(ptr %t1221, ptr %t1192, i64 16, i1 false)
  %t1223 = getelementptr i8, ptr %t1222, i64 0  ; field
  %t1224 = add i32 0, 404
  %t1227 = icmp sge i32 %t1224, 0
  %t1228 = icmp sle i32 %t1224, 2147483647
  %t1229 = and i1 %t1227, %t1228
  br i1 %t1229, label %L279, label %L278, !prof !1
L278:
  br label %L5  ; bound check
L279:
  store i32 %t1224, ptr %t1223
  %t1230 = getelementptr i8, ptr %t1222, i64 4  ; field
  %t1231 = add i32 0, 409
  %t1234 = icmp sge i32 %t1231, 0
  %t1235 = icmp sle i32 %t1231, 2147483647
  %t1236 = and i1 %t1234, %t1235
  br i1 %t1236, label %L281, label %L280, !prof !1
L280:
  br label %L5  ; bound check
L281:
  store i32 %t1231, ptr %t1230
  %t1237 = getelementptr i8, ptr %t1222, i64 8  ; field
  %t1238 = add i32 0, 410
  %t1241 = icmp sge i32 %t1238, 0
  %t1242 = icmp sle i32 %t1238, 2147483647
  %t1243 = and i1 %t1241, %t1242
  br i1 %t1243, label %L283, label %L282, !prof !1
L282:
  br label %L5  ; bound check
L283:
  store i32 %t1238, ptr %t1237
  %t1244 = getelementptr i8, ptr %t1222, i64 12  ; field
  %t1245 = add i32 0, 409
  %t1248 = icmp sge i32 %t1245, 0
  %t1249 = icmp sle i32 %t1245, 2147483647
  %t1250 = and i1 %t1248, %t1249
  br i1 %t1250, label %L285, label %L284, !prof !1
L284:
  br label %L5  ; bound check
L285:
  store i32 %t1245, ptr %t1244
  %t1251 = getelementptr i8, ptr %t201, i64 544
  call void @llvm.memcpy.p0.p0.i64(ptr %t1251, ptr %t1222, i64 16, i1 false)
  %t1253 = getelementptr i8, ptr %t1252, i64 0  ; field
  %t1254 = add i32 0, 410
  %t1257 = icmp sge i32 %t1254, 0
  %t1258 = icmp sle i32 %t1254, 2147483647
  %t1259 = and i1 %t1257, %t1258
  br i1 %t1259, label %L287, label %L286, !prof !1
L286:
  br label %L5  ; bound check
L287:
  store i32 %t1254, ptr %t1253
  %t1260 = getelementptr i8, ptr %t1252, i64 4  ; field
  %t1261 = add i32 0, 416
  %t1264 = icmp sge i32 %t1261, 0
  %t1265 = icmp sle i32 %t1261, 2147483647
  %t1266 = and i1 %t1264, %t1265
  br i1 %t1266, label %L289, label %L288, !prof !1
L288:
  br label %L5  ; bound check
L289:
  store i32 %t1261, ptr %t1260
  %t1267 = getelementptr i8, ptr %t1252, i64 8  ; field
  %t1268 = add i32 0, 417
  %t1271 = icmp sge i32 %t1268, 0
  %t1272 = icmp sle i32 %t1268, 2147483647
  %t1273 = and i1 %t1271, %t1272
  br i1 %t1273, label %L291, label %L290, !prof !1
L290:
  br label %L5  ; bound check
L291:
  store i32 %t1268, ptr %t1267
  %t1274 = getelementptr i8, ptr %t1252, i64 12  ; field
  %t1275 = add i32 0, 416
  %t1278 = icmp sge i32 %t1275, 0
  %t1279 = icmp sle i32 %t1275, 2147483647
  %t1280 = and i1 %t1278, %t1279
  br i1 %t1280, label %L293, label %L292, !prof !1
L292:
  br label %L5  ; bound check
L293:
  store i32 %t1275, ptr %t1274
  %t1281 = getelementptr i8, ptr %t201, i64 560
  call void @llvm.memcpy.p0.p0.i64(ptr %t1281, ptr %t1252, i64 16, i1 false)
  %t1283 = getelementptr i8, ptr %t1282, i64 0  ; field
  %t1284 = add i32 0, 417
  %t1287 = icmp sge i32 %t1284, 0
  %t1288 = icmp sle i32 %t1284, 2147483647
  %t1289 = and i1 %t1287, %t1288
  br i1 %t1289, label %L295, label %L294, !prof !1
L294:
  br label %L5  ; bound check
L295:
  store i32 %t1284, ptr %t1283
  %t1290 = getelementptr i8, ptr %t1282, i64 4  ; field
  %t1291 = add i32 0, 420
  %t1294 = icmp sge i32 %t1291, 0
  %t1295 = icmp sle i32 %t1291, 2147483647
  %t1296 = and i1 %t1294, %t1295
  br i1 %t1296, label %L297, label %L296, !prof !1
L296:
  br label %L5  ; bound check
L297:
  store i32 %t1291, ptr %t1290
  %t1297 = getelementptr i8, ptr %t1282, i64 8  ; field
  %t1298 = add i32 0, 421
  %t1301 = icmp sge i32 %t1298, 0
  %t1302 = icmp sle i32 %t1298, 2147483647
  %t1303 = and i1 %t1301, %t1302
  br i1 %t1303, label %L299, label %L298, !prof !1
L298:
  br label %L5  ; bound check
L299:
  store i32 %t1298, ptr %t1297
  %t1304 = getelementptr i8, ptr %t1282, i64 12  ; field
  %t1305 = add i32 0, 420
  %t1308 = icmp sge i32 %t1305, 0
  %t1309 = icmp sle i32 %t1305, 2147483647
  %t1310 = and i1 %t1308, %t1309
  br i1 %t1310, label %L301, label %L300, !prof !1
L300:
  br label %L5  ; bound check
L301:
  store i32 %t1305, ptr %t1304
  %t1311 = getelementptr i8, ptr %t201, i64 576
  call void @llvm.memcpy.p0.p0.i64(ptr %t1311, ptr %t1282, i64 16, i1 false)
  %t1313 = getelementptr i8, ptr %t1312, i64 0  ; field
  %t1314 = add i32 0, 421
  %t1317 = icmp sge i32 %t1314, 0
  %t1318 = icmp sle i32 %t1314, 2147483647
  %t1319 = and i1 %t1317, %t1318
  br i1 %t1319, label %L303, label %L302, !prof !1
L302:
  br label %L5  ; bound check
L303:
  store i32 %t1314, ptr %t1313
  %t1320 = getelementptr i8, ptr %t1312, i64 4  ; field
  %t1321 = add i32 0, 424
  %t1324 = icmp sge i32 %t1321, 0
  %t1325 = icmp sle i32 %t1321, 2147483647
  %t1326 = and i1 %t1324, %t1325
  br i1 %t1326, label %L305, label %L304, !prof !1
L304:
  br label %L5  ; bound check
L305:
  store i32 %t1321, ptr %t1320
  %t1327 = getelementptr i8, ptr %t1312, i64 8  ; field
  %t1328 = add i32 0, 425
  %t1331 = icmp sge i32 %t1328, 0
  %t1332 = icmp sle i32 %t1328, 2147483647
  %t1333 = and i1 %t1331, %t1332
  br i1 %t1333, label %L307, label %L306, !prof !1
L306:
  br label %L5  ; bound check
L307:
  store i32 %t1328, ptr %t1327
  %t1334 = getelementptr i8, ptr %t1312, i64 12  ; field
  %t1335 = add i32 0, 424
  %t1338 = icmp sge i32 %t1335, 0
  %t1339 = icmp sle i32 %t1335, 2147483647
  %t1340 = and i1 %t1338, %t1339
  br i1 %t1340, label %L309, label %L308, !prof !1
L308:
  br label %L5  ; bound check
L309:
  store i32 %t1335, ptr %t1334
  %t1341 = getelementptr i8, ptr %t201, i64 592
  call void @llvm.memcpy.p0.p0.i64(ptr %t1341, ptr %t1312, i64 16, i1 false)
  %t1343 = getelementptr i8, ptr %t1342, i64 0  ; field
  %t1344 = add i32 0, 425
  %t1347 = icmp sge i32 %t1344, 0
  %t1348 = icmp sle i32 %t1344, 2147483647
  %t1349 = and i1 %t1347, %t1348
  br i1 %t1349, label %L311, label %L310, !prof !1
L310:
  br label %L5  ; bound check
L311:
  store i32 %t1344, ptr %t1343
  %t1350 = getelementptr i8, ptr %t1342, i64 4  ; field
  %t1351 = add i32 0, 432
  %t1354 = icmp sge i32 %t1351, 0
  %t1355 = icmp sle i32 %t1351, 2147483647
  %t1356 = and i1 %t1354, %t1355
  br i1 %t1356, label %L313, label %L312, !prof !1
L312:
  br label %L5  ; bound check
L313:
  store i32 %t1351, ptr %t1350
  %t1357 = getelementptr i8, ptr %t1342, i64 8  ; field
  %t1358 = add i32 0, 433
  %t1361 = icmp sge i32 %t1358, 0
  %t1362 = icmp sle i32 %t1358, 2147483647
  %t1363 = and i1 %t1361, %t1362
  br i1 %t1363, label %L315, label %L314, !prof !1
L314:
  br label %L5  ; bound check
L315:
  store i32 %t1358, ptr %t1357
  %t1364 = getelementptr i8, ptr %t1342, i64 12  ; field
  %t1365 = add i32 0, 432
  %t1368 = icmp sge i32 %t1365, 0
  %t1369 = icmp sle i32 %t1365, 2147483647
  %t1370 = and i1 %t1368, %t1369
  br i1 %t1370, label %L317, label %L316, !prof !1
L316:
  br label %L5  ; bound check
L317:
  store i32 %t1365, ptr %t1364
  %t1371 = getelementptr i8, ptr %t201, i64 608
  call void @llvm.memcpy.p0.p0.i64(ptr %t1371, ptr %t1342, i64 16, i1 false)
  %t1373 = getelementptr i8, ptr %t1372, i64 0  ; field
  %t1374 = add i32 0, 433
  %t1377 = icmp sge i32 %t1374, 0
  %t1378 = icmp sle i32 %t1374, 2147483647
  %t1379 = and i1 %t1377, %t1378
  br i1 %t1379, label %L319, label %L318, !prof !1
L318:
  br label %L5  ; bound check
L319:
  store i32 %t1374, ptr %t1373
  %t1380 = getelementptr i8, ptr %t1372, i64 4  ; field
  %t1381 = add i32 0, 449
  %t1384 = icmp sge i32 %t1381, 0
  %t1385 = icmp sle i32 %t1381, 2147483647
  %t1386 = and i1 %t1384, %t1385
  br i1 %t1386, label %L321, label %L320, !prof !1
L320:
  br label %L5  ; bound check
L321:
  store i32 %t1381, ptr %t1380
  %t1387 = getelementptr i8, ptr %t1372, i64 8  ; field
  %t1388 = add i32 0, 450
  %t1391 = icmp sge i32 %t1388, 0
  %t1392 = icmp sle i32 %t1388, 2147483647
  %t1393 = and i1 %t1391, %t1392
  br i1 %t1393, label %L323, label %L322, !prof !1
L322:
  br label %L5  ; bound check
L323:
  store i32 %t1388, ptr %t1387
  %t1394 = getelementptr i8, ptr %t1372, i64 12  ; field
  %t1395 = add i32 0, 449
  %t1398 = icmp sge i32 %t1395, 0
  %t1399 = icmp sle i32 %t1395, 2147483647
  %t1400 = and i1 %t1398, %t1399
  br i1 %t1400, label %L325, label %L324, !prof !1
L324:
  br label %L5  ; bound check
L325:
  store i32 %t1395, ptr %t1394
  %t1401 = getelementptr i8, ptr %t201, i64 624
  call void @llvm.memcpy.p0.p0.i64(ptr %t1401, ptr %t1372, i64 16, i1 false)
  %t1403 = getelementptr i8, ptr %t1402, i64 0  ; field
  %t1404 = add i32 0, 450
  %t1407 = icmp sge i32 %t1404, 0
  %t1408 = icmp sle i32 %t1404, 2147483647
  %t1409 = and i1 %t1407, %t1408
  br i1 %t1409, label %L327, label %L326, !prof !1
L326:
  br label %L5  ; bound check
L327:
  store i32 %t1404, ptr %t1403
  %t1410 = getelementptr i8, ptr %t1402, i64 4  ; field
  %t1411 = add i32 0, 462
  %t1414 = icmp sge i32 %t1411, 0
  %t1415 = icmp sle i32 %t1411, 2147483647
  %t1416 = and i1 %t1414, %t1415
  br i1 %t1416, label %L329, label %L328, !prof !1
L328:
  br label %L5  ; bound check
L329:
  store i32 %t1411, ptr %t1410
  %t1417 = getelementptr i8, ptr %t1402, i64 8  ; field
  %t1418 = add i32 0, 463
  %t1421 = icmp sge i32 %t1418, 0
  %t1422 = icmp sle i32 %t1418, 2147483647
  %t1423 = and i1 %t1421, %t1422
  br i1 %t1423, label %L331, label %L330, !prof !1
L330:
  br label %L5  ; bound check
L331:
  store i32 %t1418, ptr %t1417
  %t1424 = getelementptr i8, ptr %t1402, i64 12  ; field
  %t1425 = add i32 0, 462
  %t1428 = icmp sge i32 %t1425, 0
  %t1429 = icmp sle i32 %t1425, 2147483647
  %t1430 = and i1 %t1428, %t1429
  br i1 %t1430, label %L333, label %L332, !prof !1
L332:
  br label %L5  ; bound check
L333:
  store i32 %t1425, ptr %t1424
  %t1431 = getelementptr i8, ptr %t201, i64 640
  call void @llvm.memcpy.p0.p0.i64(ptr %t1431, ptr %t1402, i64 16, i1 false)
  %t1433 = getelementptr i8, ptr %t1432, i64 0  ; field
  %t1434 = add i32 0, 463
  %t1437 = icmp sge i32 %t1434, 0
  %t1438 = icmp sle i32 %t1434, 2147483647
  %t1439 = and i1 %t1437, %t1438
  br i1 %t1439, label %L335, label %L334, !prof !1
L334:
  br label %L5  ; bound check
L335:
  store i32 %t1434, ptr %t1433
  %t1440 = getelementptr i8, ptr %t1432, i64 4  ; field
  %t1441 = add i32 0, 470
  %t1444 = icmp sge i32 %t1441, 0
  %t1445 = icmp sle i32 %t1441, 2147483647
  %t1446 = and i1 %t1444, %t1445
  br i1 %t1446, label %L337, label %L336, !prof !1
L336:
  br label %L5  ; bound check
L337:
  store i32 %t1441, ptr %t1440
  %t1447 = getelementptr i8, ptr %t1432, i64 8  ; field
  %t1448 = add i32 0, 471
  %t1451 = icmp sge i32 %t1448, 0
  %t1452 = icmp sle i32 %t1448, 2147483647
  %t1453 = and i1 %t1451, %t1452
  br i1 %t1453, label %L339, label %L338, !prof !1
L338:
  br label %L5  ; bound check
L339:
  store i32 %t1448, ptr %t1447
  %t1454 = getelementptr i8, ptr %t1432, i64 12  ; field
  %t1455 = add i32 0, 470
  %t1458 = icmp sge i32 %t1455, 0
  %t1459 = icmp sle i32 %t1455, 2147483647
  %t1460 = and i1 %t1458, %t1459
  br i1 %t1460, label %L341, label %L340, !prof !1
L340:
  br label %L5  ; bound check
L341:
  store i32 %t1455, ptr %t1454
  %t1461 = getelementptr i8, ptr %t201, i64 656
  call void @llvm.memcpy.p0.p0.i64(ptr %t1461, ptr %t1432, i64 16, i1 false)
  %t1463 = getelementptr i8, ptr %t1462, i64 0  ; field
  %t1464 = add i32 0, 471
  %t1467 = icmp sge i32 %t1464, 0
  %t1468 = icmp sle i32 %t1464, 2147483647
  %t1469 = and i1 %t1467, %t1468
  br i1 %t1469, label %L343, label %L342, !prof !1
L342:
  br label %L5  ; bound check
L343:
  store i32 %t1464, ptr %t1463
  %t1470 = getelementptr i8, ptr %t1462, i64 4  ; field
  %t1471 = add i32 0, 489
  %t1474 = icmp sge i32 %t1471, 0
  %t1475 = icmp sle i32 %t1471, 2147483647
  %t1476 = and i1 %t1474, %t1475
  br i1 %t1476, label %L345, label %L344, !prof !1
L344:
  br label %L5  ; bound check
L345:
  store i32 %t1471, ptr %t1470
  %t1477 = getelementptr i8, ptr %t1462, i64 8  ; field
  %t1478 = add i32 0, 490
  %t1481 = icmp sge i32 %t1478, 0
  %t1482 = icmp sle i32 %t1478, 2147483647
  %t1483 = and i1 %t1481, %t1482
  br i1 %t1483, label %L347, label %L346, !prof !1
L346:
  br label %L5  ; bound check
L347:
  store i32 %t1478, ptr %t1477
  %t1484 = getelementptr i8, ptr %t1462, i64 12  ; field
  %t1485 = add i32 0, 489
  %t1488 = icmp sge i32 %t1485, 0
  %t1489 = icmp sle i32 %t1485, 2147483647
  %t1490 = and i1 %t1488, %t1489
  br i1 %t1490, label %L349, label %L348, !prof !1
L348:
  br label %L5  ; bound check
L349:
  store i32 %t1485, ptr %t1484
  %t1491 = getelementptr i8, ptr %t201, i64 672
  call void @llvm.memcpy.p0.p0.i64(ptr %t1491, ptr %t1462, i64 16, i1 false)
  %t1493 = getelementptr i8, ptr %t1492, i64 0  ; field
  %t1494 = add i32 0, 490
  %t1497 = icmp sge i32 %t1494, 0
  %t1498 = icmp sle i32 %t1494, 2147483647
  %t1499 = and i1 %t1497, %t1498
  br i1 %t1499, label %L351, label %L350, !prof !1
L350:
  br label %L5  ; bound check
L351:
  store i32 %t1494, ptr %t1493
  %t1500 = getelementptr i8, ptr %t1492, i64 4  ; field
  %t1501 = add i32 0, 502
  %t1504 = icmp sge i32 %t1501, 0
  %t1505 = icmp sle i32 %t1501, 2147483647
  %t1506 = and i1 %t1504, %t1505
  br i1 %t1506, label %L353, label %L352, !prof !1
L352:
  br label %L5  ; bound check
L353:
  store i32 %t1501, ptr %t1500
  %t1507 = getelementptr i8, ptr %t1492, i64 8  ; field
  %t1508 = add i32 0, 503
  %t1511 = icmp sge i32 %t1508, 0
  %t1512 = icmp sle i32 %t1508, 2147483647
  %t1513 = and i1 %t1511, %t1512
  br i1 %t1513, label %L355, label %L354, !prof !1
L354:
  br label %L5  ; bound check
L355:
  store i32 %t1508, ptr %t1507
  %t1514 = getelementptr i8, ptr %t1492, i64 12  ; field
  %t1515 = add i32 0, 502
  %t1518 = icmp sge i32 %t1515, 0
  %t1519 = icmp sle i32 %t1515, 2147483647
  %t1520 = and i1 %t1518, %t1519
  br i1 %t1520, label %L357, label %L356, !prof !1
L356:
  br label %L5  ; bound check
L357:
  store i32 %t1515, ptr %t1514
  %t1521 = getelementptr i8, ptr %t201, i64 688
  call void @llvm.memcpy.p0.p0.i64(ptr %t1521, ptr %t1492, i64 16, i1 false)
  %t1523 = getelementptr i8, ptr %t1522, i64 0  ; field
  %t1524 = add i32 0, 503
  %t1527 = icmp sge i32 %t1524, 0
  %t1528 = icmp sle i32 %t1524, 2147483647
  %t1529 = and i1 %t1527, %t1528
  br i1 %t1529, label %L359, label %L358, !prof !1
L358:
  br label %L5  ; bound check
L359:
  store i32 %t1524, ptr %t1523
  %t1530 = getelementptr i8, ptr %t1522, i64 4  ; field
  %t1531 = add i32 0, 506
  %t1534 = icmp sge i32 %t1531, 0
  %t1535 = icmp sle i32 %t1531, 2147483647
  %t1536 = and i1 %t1534, %t1535
  br i1 %t1536, label %L361, label %L360, !prof !1
L360:
  br label %L5  ; bound check
L361:
  store i32 %t1531, ptr %t1530
  %t1537 = getelementptr i8, ptr %t1522, i64 8  ; field
  %t1538 = add i32 0, 507
  %t1541 = icmp sge i32 %t1538, 0
  %t1542 = icmp sle i32 %t1538, 2147483647
  %t1543 = and i1 %t1541, %t1542
  br i1 %t1543, label %L363, label %L362, !prof !1
L362:
  br label %L5  ; bound check
L363:
  store i32 %t1538, ptr %t1537
  %t1544 = getelementptr i8, ptr %t1522, i64 12  ; field
  %t1545 = add i32 0, 506
  %t1548 = icmp sge i32 %t1545, 0
  %t1549 = icmp sle i32 %t1545, 2147483647
  %t1550 = and i1 %t1548, %t1549
  br i1 %t1550, label %L365, label %L364, !prof !1
L364:
  br label %L5  ; bound check
L365:
  store i32 %t1545, ptr %t1544
  %t1551 = getelementptr i8, ptr %t201, i64 704
  call void @llvm.memcpy.p0.p0.i64(ptr %t1551, ptr %t1522, i64 16, i1 false)
  %t1553 = getelementptr i8, ptr %t1552, i64 0  ; field
  %t1554 = add i32 0, 507
  %t1557 = icmp sge i32 %t1554, 0
  %t1558 = icmp sle i32 %t1554, 2147483647
  %t1559 = and i1 %t1557, %t1558
  br i1 %t1559, label %L367, label %L366, !prof !1
L366:
  br label %L5  ; bound check
L367:
  store i32 %t1554, ptr %t1553
  %t1560 = getelementptr i8, ptr %t1552, i64 4  ; field
  %t1561 = add i32 0, 514
  %t1564 = icmp sge i32 %t1561, 0
  %t1565 = icmp sle i32 %t1561, 2147483647
  %t1566 = and i1 %t1564, %t1565
  br i1 %t1566, label %L369, label %L368, !prof !1
L368:
  br label %L5  ; bound check
L369:
  store i32 %t1561, ptr %t1560
  %t1567 = getelementptr i8, ptr %t1552, i64 8  ; field
  %t1568 = add i32 0, 515
  %t1571 = icmp sge i32 %t1568, 0
  %t1572 = icmp sle i32 %t1568, 2147483647
  %t1573 = and i1 %t1571, %t1572
  br i1 %t1573, label %L371, label %L370, !prof !1
L370:
  br label %L5  ; bound check
L371:
  store i32 %t1568, ptr %t1567
  %t1574 = getelementptr i8, ptr %t1552, i64 12  ; field
  %t1575 = add i32 0, 514
  %t1578 = icmp sge i32 %t1575, 0
  %t1579 = icmp sle i32 %t1575, 2147483647
  %t1580 = and i1 %t1578, %t1579
  br i1 %t1580, label %L373, label %L372, !prof !1
L372:
  br label %L5  ; bound check
L373:
  store i32 %t1575, ptr %t1574
  %t1581 = getelementptr i8, ptr %t201, i64 720
  call void @llvm.memcpy.p0.p0.i64(ptr %t1581, ptr %t1552, i64 16, i1 false)
  %t1583 = getelementptr i8, ptr %t1582, i64 0  ; field
  %t1584 = add i32 0, 515
  %t1587 = icmp sge i32 %t1584, 0
  %t1588 = icmp sle i32 %t1584, 2147483647
  %t1589 = and i1 %t1587, %t1588
  br i1 %t1589, label %L375, label %L374, !prof !1
L374:
  br label %L5  ; bound check
L375:
  store i32 %t1584, ptr %t1583
  %t1590 = getelementptr i8, ptr %t1582, i64 4  ; field
  %t1591 = add i32 0, 526
  %t1594 = icmp sge i32 %t1591, 0
  %t1595 = icmp sle i32 %t1591, 2147483647
  %t1596 = and i1 %t1594, %t1595
  br i1 %t1596, label %L377, label %L376, !prof !1
L376:
  br label %L5  ; bound check
L377:
  store i32 %t1591, ptr %t1590
  %t1597 = getelementptr i8, ptr %t1582, i64 8  ; field
  %t1598 = add i32 0, 527
  %t1601 = icmp sge i32 %t1598, 0
  %t1602 = icmp sle i32 %t1598, 2147483647
  %t1603 = and i1 %t1601, %t1602
  br i1 %t1603, label %L379, label %L378, !prof !1
L378:
  br label %L5  ; bound check
L379:
  store i32 %t1598, ptr %t1597
  %t1604 = getelementptr i8, ptr %t1582, i64 12  ; field
  %t1605 = add i32 0, 526
  %t1608 = icmp sge i32 %t1605, 0
  %t1609 = icmp sle i32 %t1605, 2147483647
  %t1610 = and i1 %t1608, %t1609
  br i1 %t1610, label %L381, label %L380, !prof !1
L380:
  br label %L5  ; bound check
L381:
  store i32 %t1605, ptr %t1604
  %t1611 = getelementptr i8, ptr %t201, i64 736
  call void @llvm.memcpy.p0.p0.i64(ptr %t1611, ptr %t1582, i64 16, i1 false)
  %t1613 = getelementptr i8, ptr %t1612, i64 0  ; field
  %t1614 = add i32 0, 527
  %t1617 = icmp sge i32 %t1614, 0
  %t1618 = icmp sle i32 %t1614, 2147483647
  %t1619 = and i1 %t1617, %t1618
  br i1 %t1619, label %L383, label %L382, !prof !1
L382:
  br label %L5  ; bound check
L383:
  store i32 %t1614, ptr %t1613
  %t1620 = getelementptr i8, ptr %t1612, i64 4  ; field
  %t1621 = add i32 0, 544
  %t1624 = icmp sge i32 %t1621, 0
  %t1625 = icmp sle i32 %t1621, 2147483647
  %t1626 = and i1 %t1624, %t1625
  br i1 %t1626, label %L385, label %L384, !prof !1
L384:
  br label %L5  ; bound check
L385:
  store i32 %t1621, ptr %t1620
  %t1627 = getelementptr i8, ptr %t1612, i64 8  ; field
  %t1628 = add i32 0, 545
  %t1631 = icmp sge i32 %t1628, 0
  %t1632 = icmp sle i32 %t1628, 2147483647
  %t1633 = and i1 %t1631, %t1632
  br i1 %t1633, label %L387, label %L386, !prof !1
L386:
  br label %L5  ; bound check
L387:
  store i32 %t1628, ptr %t1627
  %t1634 = getelementptr i8, ptr %t1612, i64 12  ; field
  %t1635 = add i32 0, 544
  %t1638 = icmp sge i32 %t1635, 0
  %t1639 = icmp sle i32 %t1635, 2147483647
  %t1640 = and i1 %t1638, %t1639
  br i1 %t1640, label %L389, label %L388, !prof !1
L388:
  br label %L5  ; bound check
L389:
  store i32 %t1635, ptr %t1634
  %t1641 = getelementptr i8, ptr %t201, i64 752
  call void @llvm.memcpy.p0.p0.i64(ptr %t1641, ptr %t1612, i64 16, i1 false)
  %t1643 = getelementptr i8, ptr %t1642, i64 0  ; field
  %t1644 = add i32 0, 545
  %t1647 = icmp sge i32 %t1644, 0
  %t1648 = icmp sle i32 %t1644, 2147483647
  %t1649 = and i1 %t1647, %t1648
  br i1 %t1649, label %L391, label %L390, !prof !1
L390:
  br label %L5  ; bound check
L391:
  store i32 %t1644, ptr %t1643
  %t1650 = getelementptr i8, ptr %t1642, i64 4  ; field
  %t1651 = add i32 0, 563
  %t1654 = icmp sge i32 %t1651, 0
  %t1655 = icmp sle i32 %t1651, 2147483647
  %t1656 = and i1 %t1654, %t1655
  br i1 %t1656, label %L393, label %L392, !prof !1
L392:
  br label %L5  ; bound check
L393:
  store i32 %t1651, ptr %t1650
  %t1657 = getelementptr i8, ptr %t1642, i64 8  ; field
  %t1658 = add i32 0, 564
  %t1661 = icmp sge i32 %t1658, 0
  %t1662 = icmp sle i32 %t1658, 2147483647
  %t1663 = and i1 %t1661, %t1662
  br i1 %t1663, label %L395, label %L394, !prof !1
L394:
  br label %L5  ; bound check
L395:
  store i32 %t1658, ptr %t1657
  %t1664 = getelementptr i8, ptr %t1642, i64 12  ; field
  %t1665 = add i32 0, 563
  %t1668 = icmp sge i32 %t1665, 0
  %t1669 = icmp sle i32 %t1665, 2147483647
  %t1670 = and i1 %t1668, %t1669
  br i1 %t1670, label %L397, label %L396, !prof !1
L396:
  br label %L5  ; bound check
L397:
  store i32 %t1665, ptr %t1664
  %t1671 = getelementptr i8, ptr %t201, i64 768
  call void @llvm.memcpy.p0.p0.i64(ptr %t1671, ptr %t1642, i64 16, i1 false)
  %t1673 = getelementptr i8, ptr %t1672, i64 0  ; field
  %t1674 = add i32 0, 564
  %t1677 = icmp sge i32 %t1674, 0
  %t1678 = icmp sle i32 %t1674, 2147483647
  %t1679 = and i1 %t1677, %t1678
  br i1 %t1679, label %L399, label %L398, !prof !1
L398:
  br label %L5  ; bound check
L399:
  store i32 %t1674, ptr %t1673
  %t1680 = getelementptr i8, ptr %t1672, i64 4  ; field
  %t1681 = add i32 0, 568
  %t1684 = icmp sge i32 %t1681, 0
  %t1685 = icmp sle i32 %t1681, 2147483647
  %t1686 = and i1 %t1684, %t1685
  br i1 %t1686, label %L401, label %L400, !prof !1
L400:
  br label %L5  ; bound check
L401:
  store i32 %t1681, ptr %t1680
  %t1687 = getelementptr i8, ptr %t1672, i64 8  ; field
  %t1688 = add i32 0, 569
  %t1691 = icmp sge i32 %t1688, 0
  %t1692 = icmp sle i32 %t1688, 2147483647
  %t1693 = and i1 %t1691, %t1692
  br i1 %t1693, label %L403, label %L402, !prof !1
L402:
  br label %L5  ; bound check
L403:
  store i32 %t1688, ptr %t1687
  %t1694 = getelementptr i8, ptr %t1672, i64 12  ; field
  %t1695 = add i32 0, 568
  %t1698 = icmp sge i32 %t1695, 0
  %t1699 = icmp sle i32 %t1695, 2147483647
  %t1700 = and i1 %t1698, %t1699
  br i1 %t1700, label %L405, label %L404, !prof !1
L404:
  br label %L5  ; bound check
L405:
  store i32 %t1695, ptr %t1694
  %t1701 = getelementptr i8, ptr %t201, i64 784
  call void @llvm.memcpy.p0.p0.i64(ptr %t1701, ptr %t1672, i64 16, i1 false)
  %t1703 = getelementptr i8, ptr %t1702, i64 0  ; field
  %t1704 = add i32 0, 569
  %t1707 = icmp sge i32 %t1704, 0
  %t1708 = icmp sle i32 %t1704, 2147483647
  %t1709 = and i1 %t1707, %t1708
  br i1 %t1709, label %L407, label %L406, !prof !1
L406:
  br label %L5  ; bound check
L407:
  store i32 %t1704, ptr %t1703
  %t1710 = getelementptr i8, ptr %t1702, i64 4  ; field
  %t1711 = add i32 0, 575
  %t1714 = icmp sge i32 %t1711, 0
  %t1715 = icmp sle i32 %t1711, 2147483647
  %t1716 = and i1 %t1714, %t1715
  br i1 %t1716, label %L409, label %L408, !prof !1
L408:
  br label %L5  ; bound check
L409:
  store i32 %t1711, ptr %t1710
  %t1717 = getelementptr i8, ptr %t1702, i64 8  ; field
  %t1718 = add i32 0, 576
  %t1721 = icmp sge i32 %t1718, 0
  %t1722 = icmp sle i32 %t1718, 2147483647
  %t1723 = and i1 %t1721, %t1722
  br i1 %t1723, label %L411, label %L410, !prof !1
L410:
  br label %L5  ; bound check
L411:
  store i32 %t1718, ptr %t1717
  %t1724 = getelementptr i8, ptr %t1702, i64 12  ; field
  %t1725 = add i32 0, 575
  %t1728 = icmp sge i32 %t1725, 0
  %t1729 = icmp sle i32 %t1725, 2147483647
  %t1730 = and i1 %t1728, %t1729
  br i1 %t1730, label %L413, label %L412, !prof !1
L412:
  br label %L5  ; bound check
L413:
  store i32 %t1725, ptr %t1724
  %t1731 = getelementptr i8, ptr %t201, i64 800
  call void @llvm.memcpy.p0.p0.i64(ptr %t1731, ptr %t1702, i64 16, i1 false)
  %t1733 = getelementptr i8, ptr %t1732, i64 0  ; field
  %t1734 = add i32 0, 576
  %t1737 = icmp sge i32 %t1734, 0
  %t1738 = icmp sle i32 %t1734, 2147483647
  %t1739 = and i1 %t1737, %t1738
  br i1 %t1739, label %L415, label %L414, !prof !1
L414:
  br label %L5  ; bound check
L415:
  store i32 %t1734, ptr %t1733
  %t1740 = getelementptr i8, ptr %t1732, i64 4  ; field
  %t1741 = add i32 0, 582
  %t1744 = icmp sge i32 %t1741, 0
  %t1745 = icmp sle i32 %t1741, 2147483647
  %t1746 = and i1 %t1744, %t1745
  br i1 %t1746, label %L417, label %L416, !prof !1
L416:
  br label %L5  ; bound check
L417:
  store i32 %t1741, ptr %t1740
  %t1747 = getelementptr i8, ptr %t1732, i64 8  ; field
  %t1748 = add i32 0, 583
  %t1751 = icmp sge i32 %t1748, 0
  %t1752 = icmp sle i32 %t1748, 2147483647
  %t1753 = and i1 %t1751, %t1752
  br i1 %t1753, label %L419, label %L418, !prof !1
L418:
  br label %L5  ; bound check
L419:
  store i32 %t1748, ptr %t1747
  %t1754 = getelementptr i8, ptr %t1732, i64 12  ; field
  %t1755 = add i32 0, 582
  %t1758 = icmp sge i32 %t1755, 0
  %t1759 = icmp sle i32 %t1755, 2147483647
  %t1760 = and i1 %t1758, %t1759
  br i1 %t1760, label %L421, label %L420, !prof !1
L420:
  br label %L5  ; bound check
L421:
  store i32 %t1755, ptr %t1754
  %t1761 = getelementptr i8, ptr %t201, i64 816
  call void @llvm.memcpy.p0.p0.i64(ptr %t1761, ptr %t1732, i64 16, i1 false)
  %t1763 = getelementptr i8, ptr %t1762, i64 0  ; field
  %t1764 = add i32 0, 583
  %t1767 = icmp sge i32 %t1764, 0
  %t1768 = icmp sle i32 %t1764, 2147483647
  %t1769 = and i1 %t1767, %t1768
  br i1 %t1769, label %L423, label %L422, !prof !1
L422:
  br label %L5  ; bound check
L423:
  store i32 %t1764, ptr %t1763
  %t1770 = getelementptr i8, ptr %t1762, i64 4  ; field
  %t1771 = add i32 0, 593
  %t1774 = icmp sge i32 %t1771, 0
  %t1775 = icmp sle i32 %t1771, 2147483647
  %t1776 = and i1 %t1774, %t1775
  br i1 %t1776, label %L425, label %L424, !prof !1
L424:
  br label %L5  ; bound check
L425:
  store i32 %t1771, ptr %t1770
  %t1777 = getelementptr i8, ptr %t1762, i64 8  ; field
  %t1778 = add i32 0, 594
  %t1781 = icmp sge i32 %t1778, 0
  %t1782 = icmp sle i32 %t1778, 2147483647
  %t1783 = and i1 %t1781, %t1782
  br i1 %t1783, label %L427, label %L426, !prof !1
L426:
  br label %L5  ; bound check
L427:
  store i32 %t1778, ptr %t1777
  %t1784 = getelementptr i8, ptr %t1762, i64 12  ; field
  %t1785 = add i32 0, 593
  %t1788 = icmp sge i32 %t1785, 0
  %t1789 = icmp sle i32 %t1785, 2147483647
  %t1790 = and i1 %t1788, %t1789
  br i1 %t1790, label %L429, label %L428, !prof !1
L428:
  br label %L5  ; bound check
L429:
  store i32 %t1785, ptr %t1784
  %t1791 = getelementptr i8, ptr %t201, i64 832
  call void @llvm.memcpy.p0.p0.i64(ptr %t1791, ptr %t1762, i64 16, i1 false)
  %t1793 = getelementptr i8, ptr %t1792, i64 0  ; field
  %t1794 = add i32 0, 594
  %t1797 = icmp sge i32 %t1794, 0
  %t1798 = icmp sle i32 %t1794, 2147483647
  %t1799 = and i1 %t1797, %t1798
  br i1 %t1799, label %L431, label %L430, !prof !1
L430:
  br label %L5  ; bound check
L431:
  store i32 %t1794, ptr %t1793
  %t1800 = getelementptr i8, ptr %t1792, i64 4  ; field
  %t1801 = add i32 0, 599
  %t1804 = icmp sge i32 %t1801, 0
  %t1805 = icmp sle i32 %t1801, 2147483647
  %t1806 = and i1 %t1804, %t1805
  br i1 %t1806, label %L433, label %L432, !prof !1
L432:
  br label %L5  ; bound check
L433:
  store i32 %t1801, ptr %t1800
  %t1807 = getelementptr i8, ptr %t1792, i64 8  ; field
  %t1808 = add i32 0, 600
  %t1811 = icmp sge i32 %t1808, 0
  %t1812 = icmp sle i32 %t1808, 2147483647
  %t1813 = and i1 %t1811, %t1812
  br i1 %t1813, label %L435, label %L434, !prof !1
L434:
  br label %L5  ; bound check
L435:
  store i32 %t1808, ptr %t1807
  %t1814 = getelementptr i8, ptr %t1792, i64 12  ; field
  %t1815 = add i32 0, 599
  %t1818 = icmp sge i32 %t1815, 0
  %t1819 = icmp sle i32 %t1815, 2147483647
  %t1820 = and i1 %t1818, %t1819
  br i1 %t1820, label %L437, label %L436, !prof !1
L436:
  br label %L5  ; bound check
L437:
  store i32 %t1815, ptr %t1814
  %t1821 = getelementptr i8, ptr %t201, i64 848
  call void @llvm.memcpy.p0.p0.i64(ptr %t1821, ptr %t1792, i64 16, i1 false)
  %t1823 = getelementptr i8, ptr %t1822, i64 0  ; field
  %t1824 = add i32 0, 600
  %t1827 = icmp sge i32 %t1824, 0
  %t1828 = icmp sle i32 %t1824, 2147483647
  %t1829 = and i1 %t1827, %t1828
  br i1 %t1829, label %L439, label %L438, !prof !1
L438:
  br label %L5  ; bound check
L439:
  store i32 %t1824, ptr %t1823
  %t1830 = getelementptr i8, ptr %t1822, i64 4  ; field
  %t1831 = add i32 0, 609
  %t1834 = icmp sge i32 %t1831, 0
  %t1835 = icmp sle i32 %t1831, 2147483647
  %t1836 = and i1 %t1834, %t1835
  br i1 %t1836, label %L441, label %L440, !prof !1
L440:
  br label %L5  ; bound check
L441:
  store i32 %t1831, ptr %t1830
  %t1837 = getelementptr i8, ptr %t1822, i64 8  ; field
  %t1838 = add i32 0, 610
  %t1841 = icmp sge i32 %t1838, 0
  %t1842 = icmp sle i32 %t1838, 2147483647
  %t1843 = and i1 %t1841, %t1842
  br i1 %t1843, label %L443, label %L442, !prof !1
L442:
  br label %L5  ; bound check
L443:
  store i32 %t1838, ptr %t1837
  %t1844 = getelementptr i8, ptr %t1822, i64 12  ; field
  %t1845 = add i32 0, 609
  %t1848 = icmp sge i32 %t1845, 0
  %t1849 = icmp sle i32 %t1845, 2147483647
  %t1850 = and i1 %t1848, %t1849
  br i1 %t1850, label %L445, label %L444, !prof !1
L444:
  br label %L5  ; bound check
L445:
  store i32 %t1845, ptr %t1844
  %t1851 = getelementptr i8, ptr %t201, i64 864
  call void @llvm.memcpy.p0.p0.i64(ptr %t1851, ptr %t1822, i64 16, i1 false)
  %t1853 = getelementptr i8, ptr %t1852, i64 0  ; field
  %t1854 = add i32 0, 610
  %t1857 = icmp sge i32 %t1854, 0
  %t1858 = icmp sle i32 %t1854, 2147483647
  %t1859 = and i1 %t1857, %t1858
  br i1 %t1859, label %L447, label %L446, !prof !1
L446:
  br label %L5  ; bound check
L447:
  store i32 %t1854, ptr %t1853
  %t1860 = getelementptr i8, ptr %t1852, i64 4  ; field
  %t1861 = add i32 0, 634
  %t1864 = icmp sge i32 %t1861, 0
  %t1865 = icmp sle i32 %t1861, 2147483647
  %t1866 = and i1 %t1864, %t1865
  br i1 %t1866, label %L449, label %L448, !prof !1
L448:
  br label %L5  ; bound check
L449:
  store i32 %t1861, ptr %t1860
  %t1867 = getelementptr i8, ptr %t1852, i64 8  ; field
  %t1868 = add i32 0, 635
  %t1871 = icmp sge i32 %t1868, 0
  %t1872 = icmp sle i32 %t1868, 2147483647
  %t1873 = and i1 %t1871, %t1872
  br i1 %t1873, label %L451, label %L450, !prof !1
L450:
  br label %L5  ; bound check
L451:
  store i32 %t1868, ptr %t1867
  %t1874 = getelementptr i8, ptr %t1852, i64 12  ; field
  %t1875 = add i32 0, 634
  %t1878 = icmp sge i32 %t1875, 0
  %t1879 = icmp sle i32 %t1875, 2147483647
  %t1880 = and i1 %t1878, %t1879
  br i1 %t1880, label %L453, label %L452, !prof !1
L452:
  br label %L5  ; bound check
L453:
  store i32 %t1875, ptr %t1874
  %t1881 = getelementptr i8, ptr %t201, i64 880
  call void @llvm.memcpy.p0.p0.i64(ptr %t1881, ptr %t1852, i64 16, i1 false)
  %t1883 = getelementptr i8, ptr %t1882, i64 0  ; field
  %t1884 = add i32 0, 635
  %t1887 = icmp sge i32 %t1884, 0
  %t1888 = icmp sle i32 %t1884, 2147483647
  %t1889 = and i1 %t1887, %t1888
  br i1 %t1889, label %L455, label %L454, !prof !1
L454:
  br label %L5  ; bound check
L455:
  store i32 %t1884, ptr %t1883
  %t1890 = getelementptr i8, ptr %t1882, i64 4  ; field
  %t1891 = add i32 0, 651
  %t1894 = icmp sge i32 %t1891, 0
  %t1895 = icmp sle i32 %t1891, 2147483647
  %t1896 = and i1 %t1894, %t1895
  br i1 %t1896, label %L457, label %L456, !prof !1
L456:
  br label %L5  ; bound check
L457:
  store i32 %t1891, ptr %t1890
  %t1897 = getelementptr i8, ptr %t1882, i64 8  ; field
  %t1898 = add i32 0, 652
  %t1901 = icmp sge i32 %t1898, 0
  %t1902 = icmp sle i32 %t1898, 2147483647
  %t1903 = and i1 %t1901, %t1902
  br i1 %t1903, label %L459, label %L458, !prof !1
L458:
  br label %L5  ; bound check
L459:
  store i32 %t1898, ptr %t1897
  %t1904 = getelementptr i8, ptr %t1882, i64 12  ; field
  %t1905 = add i32 0, 651
  %t1908 = icmp sge i32 %t1905, 0
  %t1909 = icmp sle i32 %t1905, 2147483647
  %t1910 = and i1 %t1908, %t1909
  br i1 %t1910, label %L461, label %L460, !prof !1
L460:
  br label %L5  ; bound check
L461:
  store i32 %t1905, ptr %t1904
  %t1911 = getelementptr i8, ptr %t201, i64 896
  call void @llvm.memcpy.p0.p0.i64(ptr %t1911, ptr %t1882, i64 16, i1 false)
  %t1913 = getelementptr i8, ptr %t1912, i64 0  ; field
  %t1914 = add i32 0, 652
  %t1917 = icmp sge i32 %t1914, 0
  %t1918 = icmp sle i32 %t1914, 2147483647
  %t1919 = and i1 %t1917, %t1918
  br i1 %t1919, label %L463, label %L462, !prof !1
L462:
  br label %L5  ; bound check
L463:
  store i32 %t1914, ptr %t1913
  %t1920 = getelementptr i8, ptr %t1912, i64 4  ; field
  %t1921 = add i32 0, 661
  %t1924 = icmp sge i32 %t1921, 0
  %t1925 = icmp sle i32 %t1921, 2147483647
  %t1926 = and i1 %t1924, %t1925
  br i1 %t1926, label %L465, label %L464, !prof !1
L464:
  br label %L5  ; bound check
L465:
  store i32 %t1921, ptr %t1920
  %t1927 = getelementptr i8, ptr %t1912, i64 8  ; field
  %t1928 = add i32 0, 662
  %t1931 = icmp sge i32 %t1928, 0
  %t1932 = icmp sle i32 %t1928, 2147483647
  %t1933 = and i1 %t1931, %t1932
  br i1 %t1933, label %L467, label %L466, !prof !1
L466:
  br label %L5  ; bound check
L467:
  store i32 %t1928, ptr %t1927
  %t1934 = getelementptr i8, ptr %t1912, i64 12  ; field
  %t1935 = add i32 0, 661
  %t1938 = icmp sge i32 %t1935, 0
  %t1939 = icmp sle i32 %t1935, 2147483647
  %t1940 = and i1 %t1938, %t1939
  br i1 %t1940, label %L469, label %L468, !prof !1
L468:
  br label %L5  ; bound check
L469:
  store i32 %t1935, ptr %t1934
  %t1941 = getelementptr i8, ptr %t201, i64 912
  call void @llvm.memcpy.p0.p0.i64(ptr %t1941, ptr %t1912, i64 16, i1 false)
  %t1943 = getelementptr i8, ptr %t1942, i64 0  ; field
  %t1944 = add i32 0, 662
  %t1947 = icmp sge i32 %t1944, 0
  %t1948 = icmp sle i32 %t1944, 2147483647
  %t1949 = and i1 %t1947, %t1948
  br i1 %t1949, label %L471, label %L470, !prof !1
L470:
  br label %L5  ; bound check
L471:
  store i32 %t1944, ptr %t1943
  %t1950 = getelementptr i8, ptr %t1942, i64 4  ; field
  %t1951 = add i32 0, 665
  %t1954 = icmp sge i32 %t1951, 0
  %t1955 = icmp sle i32 %t1951, 2147483647
  %t1956 = and i1 %t1954, %t1955
  br i1 %t1956, label %L473, label %L472, !prof !1
L472:
  br label %L5  ; bound check
L473:
  store i32 %t1951, ptr %t1950
  %t1957 = getelementptr i8, ptr %t1942, i64 8  ; field
  %t1958 = add i32 0, 666
  %t1961 = icmp sge i32 %t1958, 0
  %t1962 = icmp sle i32 %t1958, 2147483647
  %t1963 = and i1 %t1961, %t1962
  br i1 %t1963, label %L475, label %L474, !prof !1
L474:
  br label %L5  ; bound check
L475:
  store i32 %t1958, ptr %t1957
  %t1964 = getelementptr i8, ptr %t1942, i64 12  ; field
  %t1965 = add i32 0, 665
  %t1968 = icmp sge i32 %t1965, 0
  %t1969 = icmp sle i32 %t1965, 2147483647
  %t1970 = and i1 %t1968, %t1969
  br i1 %t1970, label %L477, label %L476, !prof !1
L476:
  br label %L5  ; bound check
L477:
  store i32 %t1965, ptr %t1964
  %t1971 = getelementptr i8, ptr %t201, i64 928
  call void @llvm.memcpy.p0.p0.i64(ptr %t1971, ptr %t1942, i64 16, i1 false)
  %t1973 = getelementptr i8, ptr %t1972, i64 0  ; field
  %t1974 = add i32 0, 666
  %t1977 = icmp sge i32 %t1974, 0
  %t1978 = icmp sle i32 %t1974, 2147483647
  %t1979 = and i1 %t1977, %t1978
  br i1 %t1979, label %L479, label %L478, !prof !1
L478:
  br label %L5  ; bound check
L479:
  store i32 %t1974, ptr %t1973
  %t1980 = getelementptr i8, ptr %t1972, i64 4  ; field
  %t1981 = add i32 0, 668
  %t1984 = icmp sge i32 %t1981, 0
  %t1985 = icmp sle i32 %t1981, 2147483647
  %t1986 = and i1 %t1984, %t1985
  br i1 %t1986, label %L481, label %L480, !prof !1
L480:
  br label %L5  ; bound check
L481:
  store i32 %t1981, ptr %t1980
  %t1987 = getelementptr i8, ptr %t1972, i64 8  ; field
  %t1988 = add i32 0, 669
  %t1991 = icmp sge i32 %t1988, 0
  %t1992 = icmp sle i32 %t1988, 2147483647
  %t1993 = and i1 %t1991, %t1992
  br i1 %t1993, label %L483, label %L482, !prof !1
L482:
  br label %L5  ; bound check
L483:
  store i32 %t1988, ptr %t1987
  %t1994 = getelementptr i8, ptr %t1972, i64 12  ; field
  %t1995 = add i32 0, 668
  %t1998 = icmp sge i32 %t1995, 0
  %t1999 = icmp sle i32 %t1995, 2147483647
  %t2000 = and i1 %t1998, %t1999
  br i1 %t2000, label %L485, label %L484, !prof !1
L484:
  br label %L5  ; bound check
L485:
  store i32 %t1995, ptr %t1994
  %t2001 = getelementptr i8, ptr %t201, i64 944
  call void @llvm.memcpy.p0.p0.i64(ptr %t2001, ptr %t1972, i64 16, i1 false)
  %t2003 = getelementptr i8, ptr %t2002, i64 0  ; field
  %t2004 = add i32 0, 669
  %t2007 = icmp sge i32 %t2004, 0
  %t2008 = icmp sle i32 %t2004, 2147483647
  %t2009 = and i1 %t2007, %t2008
  br i1 %t2009, label %L487, label %L486, !prof !1
L486:
  br label %L5  ; bound check
L487:
  store i32 %t2004, ptr %t2003
  %t2010 = getelementptr i8, ptr %t2002, i64 4  ; field
  %t2011 = add i32 0, 684
  %t2014 = icmp sge i32 %t2011, 0
  %t2015 = icmp sle i32 %t2011, 2147483647
  %t2016 = and i1 %t2014, %t2015
  br i1 %t2016, label %L489, label %L488, !prof !1
L488:
  br label %L5  ; bound check
L489:
  store i32 %t2011, ptr %t2010
  %t2017 = getelementptr i8, ptr %t2002, i64 8  ; field
  %t2018 = add i32 0, 685
  %t2021 = icmp sge i32 %t2018, 0
  %t2022 = icmp sle i32 %t2018, 2147483647
  %t2023 = and i1 %t2021, %t2022
  br i1 %t2023, label %L491, label %L490, !prof !1
L490:
  br label %L5  ; bound check
L491:
  store i32 %t2018, ptr %t2017
  %t2024 = getelementptr i8, ptr %t2002, i64 12  ; field
  %t2025 = add i32 0, 684
  %t2028 = icmp sge i32 %t2025, 0
  %t2029 = icmp sle i32 %t2025, 2147483647
  %t2030 = and i1 %t2028, %t2029
  br i1 %t2030, label %L493, label %L492, !prof !1
L492:
  br label %L5  ; bound check
L493:
  store i32 %t2025, ptr %t2024
  %t2031 = getelementptr i8, ptr %t201, i64 960
  call void @llvm.memcpy.p0.p0.i64(ptr %t2031, ptr %t2002, i64 16, i1 false)
  ; elaborate First_Code
  %t2033 = getelementptr i8, ptr @sparrow__http__hpack_tables__first_code, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t2033, ptr @__agg1, i64 104, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Code_Count
  %t2035 = getelementptr i8, ptr @sparrow__http__hpack_tables__code_count, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t2035, ptr @__agg2, i64 104, i1 false)  ; the aggregate's components, as a constant
  ; elaborate First_Symbol
  %t2037 = getelementptr i8, ptr @sparrow__http__hpack_tables__first_symbol, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t2037, ptr @__agg3, i64 104, i1 false)  ; the aggregate's components, as a constant
  ; elaborate By_Code
  %t2039 = getelementptr i8, ptr @sparrow__http__hpack_tables__by_code, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t2039, ptr @__agg4, i64 1028, i1 false)  ; the aggregate's components, as a constant
  ret void
}


; String constants
@.str1 = private unnamed_addr constant [90 x i8] c":authority:methodGET:methodPOST:path/:path/index.html:schemehttp:schemehttps:status200:sta", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [90 x i8] c"tus204:status206:status304:status400:status404:status500accept-charsetaccept-encodinggzip,", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [90 x i8] c" deflateaccept-languageaccept-rangesacceptaccess-control-allow-originageallowauthorization", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [90 x i8] c"cache-controlcontent-dispositioncontent-encodingcontent-languagecontent-lengthcontent-loca", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [90 x i8] c"tioncontent-rangecontent-typecookiedateetagexpectexpiresfromhostif-matchif-modified-sincei", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [90 x i8] c"f-none-matchif-rangeif-unmodified-sincelast-modifiedlinklocationmax-forwardsproxy-authenti", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [90 x i8] c"cateproxy-authorizationrangerefererrefreshretry-afterserverset-cookiestrict-transport-secu", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 90]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [54 x i8] c"ritytransfer-encodinguser-agentvaryviawww-authenticate", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 54]  ; static bounds for 1 dims
@__agg1 = private unnamed_addr constant [26 x i32] [i32 0, i32 20, i32 92, i32 248, i32 0, i32 1016, i32 2042, i32 4090, i32 8184, i32 16380, i32 32764, i32 0, i32 0, i32 0, i32 524272, i32 1048550, i32 2097116, i32 4194258, i32 8388568, i32 16777194, i32 33554412, i32 67108832, i32 134217694, i32 268435426, i32 0, i32 1073741820]
@__agg2 = private unnamed_addr constant [26 x i32] [i32 10, i32 26, i32 32, i32 6, i32 0, i32 5, i32 3, i32 2, i32 6, i32 2, i32 3, i32 0, i32 0, i32 0, i32 3, i32 8, i32 13, i32 26, i32 29, i32 12, i32 4, i32 15, i32 19, i32 29, i32 0, i32 4]
@__agg3 = private unnamed_addr constant [26 x i32] [i32 0, i32 10, i32 36, i32 68, i32 0, i32 74, i32 79, i32 82, i32 84, i32 90, i32 92, i32 0, i32 0, i32 0, i32 95, i32 98, i32 106, i32 119, i32 145, i32 174, i32 186, i32 190, i32 205, i32 224, i32 0, i32 253]
@__agg4 = private unnamed_addr constant [257 x i32] [i32 48, i32 49, i32 50, i32 97, i32 99, i32 101, i32 105, i32 111, i32 115, i32 116, i32 32, i32 37, i32 45, i32 46, i32 47, i32 51, i32 52, i32 53, i32 54, i32 55, i32 56, i32 57, i32 61, i32 65, i32 95, i32 98, i32 100, i32 102, i32 103, i32 104, i32 108, i32 109, i32 110, i32 112, i32 114, i32 117, i32 58, i32 66, i32 67, i32 68, i32 69, i32 70, i32 71, i32 72, i32 73, i32 74, i32 75, i32 76, i32 77, i32 78, i32 79, i32 80, i32 81, i32 82, i32 83, i32 84, i32 85, i32 86, i32 87, i32 89, i32 106, i32 107, i32 113, i32 118, i32 119, i32 120, i32 121, i32 122, i32 38, i32 42, i32 44, i32 59, i32 88, i32 90, i32 33, i32 34, i32 40, i32 41, i32 63, i32 39, i32 43, i32 124, i32 35, i32 62, i32 0, i32 36, i32 64, i32 91, i32 93, i32 126, i32 94, i32 125, i32 60, i32 96, i32 123, i32 92, i32 195, i32 208, i32 128, i32 130, i32 131, i32 162, i32 184, i32 194, i32 224, i32 226, i32 153, i32 161, i32 167, i32 172, i32 176, i32 177, i32 179, i32 209, i32 216, i32 217, i32 227, i32 229, i32 230, i32 129, i32 132, i32 133, i32 134, i32 136, i32 146, i32 154, i32 156, i32 160, i32 163, i32 164, i32 169, i32 170, i32 173, i32 178, i32 181, i32 185, i32 186, i32 187, i32 189, i32 190, i32 196, i32 198, i32 228, i32 232, i32 233, i32 1, i32 135, i32 137, i32 138, i32 139, i32 140, i32 141, i32 143, i32 147, i32 149, i32 150, i32 151, i32 152, i32 155, i32 157, i32 158, i32 165, i32 166, i32 168, i32 174, i32 175, i32 180, i32 182, i32 183, i32 188, i32 191, i32 197, i32 231, i32 239, i32 9, i32 142, i32 144, i32 145, i32 148, i32 159, i32 171, i32 206, i32 215, i32 225, i32 236, i32 237, i32 199, i32 207, i32 234, i32 235, i32 192, i32 193, i32 200, i32 201, i32 202, i32 205, i32 210, i32 213, i32 218, i32 219, i32 238, i32 240, i32 242, i32 243, i32 255, i32 203, i32 204, i32 211, i32 212, i32 214, i32 221, i32 222, i32 223, i32 241, i32 244, i32 245, i32 246, i32 247, i32 248, i32 250, i32 251, i32 252, i32 253, i32 254, i32 2, i32 3, i32 4, i32 5, i32 6, i32 7, i32 8, i32 11, i32 12, i32 14, i32 15, i32 16, i32 17, i32 18, i32 19, i32 20, i32 21, i32 23, i32 24, i32 25, i32 26, i32 27, i32 28, i32 29, i32 30, i32 31, i32 127, i32 220, i32 249, i32 10, i32 13, i32 22, i32 256]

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
  br i1 %stack.fits, label %L915, label %L914, !prof !1  ; stack extent probe
L914:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L915
L915:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L917, label %L916, !prof !1
L916:
  br label %L918
L918:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L917:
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
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd48, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd49, 1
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
  br i1 %t46, label %L1002, label %L1003, !prof !0
L1002:
  br label %L1004
L1004:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L1003:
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
  br i1 %t87, label %L1006, label %L1005, !prof !1
L1005:
  br label %L1004  ; bound check
L1006:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L1008, label %L1007, !prof !1
L1007:
  br label %L1004  ; bound check
L1008:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L1010, label %L1009, !prof !1
L1009:
  br label %L1004  ; bound check
L1010:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L1012, label %L1011, !prof !1
L1011:
  br label %L1004  ; bound check
L1012:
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
  br i1 %t139, label %L1014, label %L1013, !prof !1
L1013:
  br label %L1004  ; bound check
L1014:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


!7 = !{i8 0, i8 2}
!8 = !{i8 0, i8 3}
!9 = !{i16 100, i16 600}
