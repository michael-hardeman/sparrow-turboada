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

  ; [sparrow-http-parser.ads:11:4]
  ; CONST Max_Headers : i32
  ; [sparrow-http-parser.ads:32:4]
  ; CONST Default_Limits : ptr
@sparrow__http__parser__default_limits = global [16 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Consistent
  ; [sparrow-http-parser.ads:57:4]
; ============================================================
define i8 @sparrow__http__parser__consistent_s3528442904(ptr nonnull readonly dereferenceable(1065) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %request_s12008 = alloca {ptr, ptr}
  %t74 = alloca i8
  %index_s12086 = alloca i8  ; loop parameter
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
  %head_s12007 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %request_s12008
  ; [sparrow-http-parser.ads:59:7]
  ; RETURN from Consistent
  %t6 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Outcome
  %t9 = icmp ne i8 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check5
Lorelse_check5:
  br i1 %t11, label %Lorelse_done4, label %Lorelse_right3
Lorelse_right3:
  %t13 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t14 = load i8, ptr %t13  ; .Outcome
  %t16 = icmp eq i8 %t14, 0
  br i1 %t16, label %L7, label %L6, !prof !1
L6:
  br label %L8
L8:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; discriminant check failed
  unreachable
L7:
  %t18 = getelementptr i8, ptr %head_s12007, i64 1051  ; field
  %t19 = load i32, ptr %t18  ; .Head_Length
  %t21 = load {ptr, ptr}, ptr %request_s12008
  %a.bounds = extractvalue {ptr, ptr} %t21, 1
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
  %t34 = sext i32 %t19 to i64
  %t33 = icmp sle i64 %t34, %t32
  %t35 = zext i1 %t33 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Landthen_check11
Landthen_check11:
  br i1 %t36, label %Landthen_right9, label %Landthen_done10
Landthen_right9:
  ; apply Within (function)
  %t38 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t39 = load i8, ptr %t38  ; .Outcome
  %t41 = icmp eq i8 %t39, 0
  br i1 %t41, label %L13, label %L12, !prof !1
L12:
  br label %L8  ; discriminant check failed
L13:
  %t42 = getelementptr i8, ptr %head_s12007, i64 2  ; field
  %t43 = load {ptr, ptr}, ptr %request_s12008
  %t44 = call i8 @sparrow__encoding__within_s3296041068(ptr %t42, {ptr, ptr} %t43)
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_merge14
Landthen_merge14:
  br label %Landthen_done10
Landthen_done10:
  %t46 = phi i1 [ false, %Landthen_check11 ], [ %t45, %Landthen_merge14 ]
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_check17
Landthen_check17:
  br i1 %t48, label %Landthen_right15, label %Landthen_done16
Landthen_right15:
  ; apply Within (function)
  %t50 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t51 = load i8, ptr %t50  ; .Outcome
  %t53 = icmp eq i8 %t51, 0
  br i1 %t53, label %L19, label %L18, !prof !1
L18:
  br label %L8  ; discriminant check failed
L19:
  %t54 = getelementptr i8, ptr %head_s12007, i64 10  ; field
  %t55 = load {ptr, ptr}, ptr %request_s12008
  %t56 = call i8 @sparrow__encoding__within_s3296041068(ptr %t54, {ptr, ptr} %t55)
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_merge20
Landthen_merge20:
  br label %Landthen_done16
Landthen_done16:
  %t58 = phi i1 [ false, %Landthen_check17 ], [ %t57, %Landthen_merge20 ]
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br label %Landthen_check23
Landthen_check23:
  br i1 %t60, label %Landthen_right21, label %Landthen_done22
Landthen_right21:
  ; apply Within (function)
  %t62 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t63 = load i8, ptr %t62  ; .Outcome
  %t65 = icmp eq i8 %t63, 0
  br i1 %t65, label %L25, label %L24, !prof !1
L24:
  br label %L8  ; discriminant check failed
L25:
  %t66 = getelementptr i8, ptr %head_s12007, i64 18  ; field
  %t67 = load {ptr, ptr}, ptr %request_s12008
  %t68 = call i8 @sparrow__encoding__within_s3296041068(ptr %t66, {ptr, ptr} %t67)
  %t69 = icmp ne i8 %t68, 0
  br label %Landthen_merge26
Landthen_merge26:
  br label %Landthen_done22
Landthen_done22:
  %t70 = phi i1 [ false, %Landthen_check23 ], [ %t69, %Landthen_merge26 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check29
Landthen_check29:
  br i1 %t72, label %Landthen_right27, label %Landthen_done28
Landthen_right27:
  ; [sparrow-http-parser.ads:63:26]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t74
  ; [sparrow-http-parser.ads:63:26]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t75 = add i32 0, 1
  %t77 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t78 = load i8, ptr %t77  ; .Outcome
  %t80 = icmp eq i8 %t78, 0
  br i1 %t80, label %L33, label %L32, !prof !1
L32:
  br label %L8  ; discriminant check failed
L33:
  %t81 = getelementptr i8, ptr %head_s12007, i64 1050  ; field
  %t82 = load i8, ptr %t81  ; .Header_Total
  %t83 = sext i8 %t82 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = trunc i32 %t75 to i8
  %t85 = trunc i32 %t83 to i8
  %t86 = icmp sgt i32 %t75, %t83
  br i1 %t86, label %L37, label %L34, !prof !5  ; -> loop.exit / loop.init
L34:
  store i8 %Index.range.null, ptr %index_s12086
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L35
L35:
  %t88 = load i8, ptr %index_s12086
  ; -- the predicate, for this value of the loop parameter
  ; apply Within (function)
  %t90 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t91 = load i8, ptr %t90  ; .Outcome
  %t93 = icmp eq i8 %t91, 0
  br i1 %t93, label %L39, label %L38, !prof !1
L38:
  br label %L8  ; discriminant check failed
L39:
  %t94 = getelementptr i8, ptr %head_s12007, i64 26  ; field
  %t95 = load i8, ptr %index_s12086, !range !7
  %t96 = sext i8 %t95 to i32
  %index.below.first = icmp slt i32 %t96, 1
  %index.above.last = icmp sgt i32 %t96, 64
  %t99 = or i1 %index.below.first, %index.above.last
  br i1 %t99, label %L40, label %L41, !prof !0
L40:
  br label %L8  ; index check failed
L41:
  %t100 = zext i32 %t96 to i64
  %elt.offset = sub nsw i64 %t100, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %t94, i64 %elt.offset  ; &A (I) (composite component)
  %t103 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t104 = load {ptr, ptr}, ptr %request_s12008
  %t105 = call i8 @sparrow__encoding__within_s3296041068(ptr %t103, {ptr, ptr} %t104)
  %t106 = icmp ne i8 %t105, 0
  br label %Landthen_check44
Landthen_check44:
  br i1 %t106, label %Landthen_right42, label %Landthen_done43
Landthen_right42:
  ; apply Within (function)
  %t108 = getelementptr i8, ptr %head_s12007, i64 0  ; field
  %t109 = load i8, ptr %t108  ; .Outcome
  %t111 = icmp eq i8 %t109, 0
  br i1 %t111, label %L46, label %L45, !prof !1
L45:
  br label %L8  ; discriminant check failed
L46:
  %t112 = getelementptr i8, ptr %head_s12007, i64 26  ; field
  %t113 = load i8, ptr %index_s12086, !range !7
  %t114 = sext i8 %t113 to i32
  %index.below.first.115 = icmp slt i32 %t114, 1
  %index.above.last.116 = icmp sgt i32 %t114, 64
  %t117 = or i1 %index.below.first.115, %index.above.last.116
  br i1 %t117, label %L47, label %L48, !prof !0
L47:
  br label %L8  ; index check failed
L48:
  %t118 = zext i32 %t114 to i64
  %elt.offset.119 = sub nsw i64 %t118, 1  ; index - A'FIRST
  %a.elt.addr.120 = getelementptr inbounds [16 x i8], ptr %t112, i64 %elt.offset.119  ; &A (I) (composite component)
  %t121 = getelementptr i8, ptr %a.elt.addr.120, i64 8  ; field
  %t122 = load {ptr, ptr}, ptr %request_s12008
  %t123 = call i8 @sparrow__encoding__within_s3296041068(ptr %t121, {ptr, ptr} %t122)
  %t124 = icmp ne i8 %t123, 0
  br label %Landthen_merge49
Landthen_merge49:
  br label %Landthen_done43
Landthen_done43:
  %t125 = phi i1 [ false, %Landthen_check44 ], [ %t124, %Landthen_merge49 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L50, label %L51  ; the predicate decides / the domain goes on
L51:
  br label %L31
L50:
  br label %L36
L36:
  %Index.at.last = icmp eq i8 %t88, %t85
  br i1 %Index.at.last, label %L37, label %L52  ; -> loop.exit / loop.inc
L52:
  %t129 = add nsw i8 %t88, 1
  store i8 %t129, ptr %index_s12086
  br label %L35
L37:
  br label %L30
  ; -- the predicate decided the value before the domain ran out
L31:
  store i8 0, ptr %t74
  br label %L30
L30:
  %t130 = load i8, ptr %t74
  %t131 = icmp ne i8 %t130, 0
  br label %Landthen_merge53
Landthen_merge53:
  br label %Landthen_done28
Landthen_done28:
  %t132 = phi i1 [ false, %Landthen_check29 ], [ %t131, %Landthen_merge53 ]
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br label %Lorelse_merge54
Lorelse_merge54:
  br label %Lorelse_done4
Lorelse_done4:
  %t135 = phi i1 [ true, %Lorelse_check5 ], [ %t134, %Lorelse_merge54 ]
  %t136 = zext i1 %t135 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t136
}


; ============================================================
; FUNCTION Lower
  ; [sparrow-http-parser.adb:5:4]
; ============================================================
define i8 @sparrow__http__parser__lower_s3252237061(i8 %p0) inlinehint {
entry:
  %symbol_s12013 = alloca i8
  store i8 %p0, ptr %symbol_s12013
  ; [sparrow-http-parser.adb:6:7]
  ; RETURN from Lower
  ; [sparrow-http-parser.adb:6:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %symbol_s12013
  %t6 = add i8 0, 65
  %t7 = add i8 0, 90
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L58, label %L59  ; IF expression condition
L58:
  %t18 = load i8, ptr %symbol_s12013
  %t19 = zext i8 %t18 to i32
  %t20 = add i32 0, 32
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L60, label %L61, !prof !0
L60:
  br label %L62
L62:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L61:
  %t26 = icmp slt i32 %t23, 0
  br i1 %t26, label %L65, label %L63, !prof !0
L63:
  %t27 = icmp sgt i32 %t23, 255
  br i1 %t27, label %L65, label %L64, !prof !0
L65:
  br label %L62  ; 'VAL
L64:
  %t28 = trunc i32 %t23 to i8
  br label %L66
L66:
  br label %L57
L59:
  %t29 = load i8, ptr %symbol_s12013
  br label %L67
L67:
  br label %L57
L57:
  %t30 = phi i8 [ %t28, %L66 ], [ %t29, %L67 ]
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L69, label %L68, !prof !1
L68:
  br label %L62  ; bound check
L69:
  ret i8 %t30
}


; ============================================================
; FUNCTION Same_Name
  ; [sparrow-http-parser.adb:9:4]
; ============================================================
define i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %text_s12015 = alloca {ptr, ptr}
  %name_s12016 = alloca {ptr, ptr}
  %t35 = alloca i8
  %offset_s12087 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12015
  store {ptr, ptr} %p1, ptr %name_s12016
  ; [sparrow-http-parser.adb:11:7]
  ; RETURN from Same_Name
  %t6 = load {ptr, ptr}, ptr %text_s12015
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
  %t19 = load {ptr, ptr}, ptr %name_s12016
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
  %t31 = icmp eq i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br label %Landthen_check74
Landthen_check74:
  br i1 %t33, label %Landthen_right72, label %Landthen_done73
Landthen_right72:
  ; [sparrow-http-parser.adb:11:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t35
  ; [sparrow-http-parser.adb:11:17]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t36 = add i32 0, 0
  %t38 = load {ptr, ptr}, ptr %text_s12015
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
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
  %t50 = add i32 0, 1
  %t52 = sext i32 %t50 to i64
  %t53 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t49, i64 %t52)
  %t54 = extractvalue {i64, i1} %t53, 0
  %t55 = extractvalue {i64, i1} %t53, 1
  br i1 %t55, label %L77, label %L78, !prof !0
L77:
  br label %L79
L79:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; arithmetic overflow
  unreachable
L78:
  %t59 = sext i32 -2147483648 to i64
  %t60 = sext i32 2147483647 to i64
  %t61 = icmp sge i64 %t54, %t59
  %t62 = icmp sle i64 %t54, %t60
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L81, label %L80, !prof !1
L80:
  br label %L79  ; bound check
L81:
  %t64 = trunc i64 %t54 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t36, %t64
  br i1 %Offset.range.null, label %L85, label %L82, !prof !5  ; -> loop.exit / loop.init
L82:
  store i32 %t36, ptr %offset_s12087
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L83
L83:
  %t67 = load i32, ptr %offset_s12087
  ; -- the predicate, for this value of the loop parameter
  ; apply Lower (function)
  ; apply Text (symbol)
  %t68 = load {ptr, ptr}, ptr %text_s12015
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t76 = load {ptr, ptr}, ptr %text_s12015
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %t80 = load i32, ptr %offset_s12087
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L86, label %L87, !prof !0
L86:
  br label %L79  ; arithmetic overflow
L87:
  %a.last = sext i32 %t83 to i64
  %t86 = sext i32 %a1.first.72 to i64
  %t87 = sext i32 %a1.last.74 to i64
  %index.offset = sub i64 %a.last, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L88, label %L89, !prof !0
L88:
  br label %L79  ; index check failed
L89:
  %t94 = sext i32 %t83 to i64
  %t95 = sext i32 %a1.first.72 to i64
  %elt.offset = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t101 = zext i8 %a.elt to i32
  %t102 = icmp sge i32 %t101, 0
  %t103 = icmp sle i32 %t101, 255
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L91, label %L90, !prof !1
L90:
  br label %L79  ; bound check
L91:
  %t105 = call i8 @sparrow__http__parser__lower_s3252237061(i8 %a.elt)
  ; apply Name (symbol)
  %t106 = load {ptr, ptr}, ptr %name_s12016
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t114 = load {ptr, ptr}, ptr %name_s12016
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t118 = load i32, ptr %offset_s12087
  %t120 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.117, i32 %t118)
  %t121 = extractvalue {i32, i1} %t120, 0
  %t122 = extractvalue {i32, i1} %t120, 1
  br i1 %t122, label %L92, label %L93, !prof !0
L92:
  br label %L79  ; arithmetic overflow
L93:
  %a.last.123 = sext i32 %t121 to i64
  %t124 = sext i32 %a1.first.110 to i64
  %t125 = sext i32 %a1.last.112 to i64
  %index.offset.126 = sub i64 %a.last.123, %t124  ; index - first
  %t127 = sub i64 %t125, %t124
  %t128 = add i64 %t127, 1
  %t129 = icmp slt i64 %t128, 1
  %index.room.130 = select i1 %t129, i64 0, i64 %t128  ; the elements
  %index.outside.131 = icmp uge i64 %index.offset.126, %index.room.130
  br i1 %index.outside.131, label %L94, label %L95, !prof !0
L94:
  br label %L79  ; index check failed
L95:
  %t132 = sext i32 %t121 to i64
  %t133 = sext i32 %a1.first.110 to i64
  %elt.offset.134 = sub nsw i64 %t132, %t133  ; index - A'FIRST
  %a.elt.addr.135 = getelementptr inbounds i8, ptr %a.data.107, i64 %elt.offset.134  ; &A (I)
  %a.elt.136 = load i8, ptr %a.elt.addr.135  ; A (I)
  %t137 = icmp eq i8 %t105, %a.elt.136
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L96, label %L97  ; the predicate decides / the domain goes on
L97:
  br label %L76
L96:
  br label %L84
L84:
  %Offset.at.last = icmp eq i32 %t67, %t64
  br i1 %Offset.at.last, label %L85, label %L98  ; -> loop.exit / loop.inc
L98:
  %t141 = add nsw i32 %t67, 1
  store i32 %t141, ptr %offset_s12087
  br label %L83
L85:
  br label %L75
  ; -- the predicate decided the value before the domain ran out
L76:
  store i8 0, ptr %t35
  br label %L75
L75:
  %t142 = load i8, ptr %t35
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_merge99
Landthen_merge99:
  br label %Landthen_done73
Landthen_done73:
  %t144 = phi i1 [ false, %Landthen_check74 ], [ %t143, %Landthen_merge99 ]
  %t145 = zext i1 %t144 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t145
}


; ============================================================
; FUNCTION Contains_Token
  ; [sparrow-http-parser.adb:15:4]
; ============================================================
define i8 @sparrow__http__parser__contains_token_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %text_s12019 = alloca {ptr, ptr}
  %token_s12020 = alloca {ptr, ptr}
  %first_s12021 = alloca i32
  %last_s12022 = alloca i32
  %element_first_s12023 = alloca i32
  %element_last_s12024 = alloca i32
  %t117 = alloca i1  ; membership choices
  %t176 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12019
  store {ptr, ptr} %p1, ptr %token_s12020
  ; [sparrow-http-parser.adb:17:7]
  ; VAR First : i32
  %t6 = load {ptr, ptr}, ptr %text_s12019
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12021
  ; [sparrow-http-parser.adb:18:7]
  ; VAR Last : i32
  ; [sparrow-http-parser.adb:20:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L102
  ; -- loop header (L102)
L102:
  ; -- WHILE condition
  %t11 = load i32, ptr %first_s12021
  %t13 = load {ptr, ptr}, ptr %text_s12019
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp sle i32 %t11, %a1.last
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L103, label %L104  ; WHILE cond -> body/exit
  ; -- loop body (L103)
L103:
  ; [sparrow-http-parser.adb:21:10]
  ; ASSIGN Last :=
  %t20 = load i32, ptr %first_s12021
  %t24 = icmp sge i32 %t20, 0
  %t25 = icmp sle i32 %t20, 2147483647
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L106, label %L105, !prof !1
L105:
  br label %L107
L107:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; bound check
  unreachable
L106:
  store i32 %t20, ptr %last_s12022  ; assignment
  ; [sparrow-http-parser.adb:22:10]
  ; LOOP (anonymous)
  %iteration.mark.28 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L108
  ; -- loop header (L108)
L108:
  ; -- WHILE condition
  %t29 = load i32, ptr %last_s12022, !range !8
  %t31 = load {ptr, ptr}, ptr %text_s12019
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = icmp sle i32 %t29, %a1.last.34
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_check113
Landthen_check113:
  br i1 %t37, label %Landthen_right111, label %Landthen_done112
Landthen_right111:
  ; apply Text (symbol)
  %t38 = load {ptr, ptr}, ptr %text_s12019
  %a.data = extractvalue {ptr, ptr} %t38, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t45 = load i32, ptr %last_s12022, !range !8
  %a.last = sext i32 %t45 to i64
  %t47 = sext i32 %a1.first.42 to i64
  %t48 = sext i32 %a1.last.44 to i64
  %index.offset = sub i64 %a.last, %t47  ; index - first
  %t50 = sub i64 %t48, %t47
  %t51 = add i64 %t50, 1
  %t52 = icmp slt i64 %t51, 1
  %index.room = select i1 %t52, i64 0, i64 %t51  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L114, label %L115, !prof !0
L114:
  br label %L107  ; index check failed
L115:
  %t55 = sext i32 %t45 to i64
  %t56 = sext i32 %a1.first.42 to i64
  %elt.offset = sub nsw i64 %t55, %t56  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t60 = add i8 0, 44
  %t61 = icmp ne i8 %a.elt, %t60
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br label %Landthen_merge116
Landthen_merge116:
  br label %Landthen_done112
Landthen_done112:
  %t64 = phi i1 [ false, %Landthen_check113 ], [ %t63, %Landthen_merge116 ]
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L109, label %L110  ; WHILE cond -> body/exit
  ; -- loop body (L109)
L109:
  ; [sparrow-http-parser.adb:23:13]
  ; ASSIGN Last :=
  %t67 = load i32, ptr %last_s12022, !range !8
  %t68 = add i32 0, 1
  %t70 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t67, i32 %t68)
  %t71 = extractvalue {i32, i1} %t70, 0
  %t72 = extractvalue {i32, i1} %t70, 1
  br i1 %t72, label %L117, label %L118, !prof !0
L117:
  br label %L107  ; arithmetic overflow
L118:
  %t76 = icmp sge i32 %t71, 0
  %t77 = icmp sle i32 %t71, 2147483647
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L120, label %L119, !prof !1
L119:
  br label %L107  ; bound check
L120:
  store i32 %t71, ptr %last_s12022  ; assignment
  ; -- back to loop header
  br label %L108
  ; -- END LOOP (L110)
L110:
  ; [sparrow-http-parser.adb:26:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-parser.adb:27:13]
  ; VAR Element_First : i32
  %t79 = load i32, ptr %first_s12021
  %t82 = icmp sge i32 %t79, 1
  %t83 = icmp sle i32 %t79, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L122, label %L121, !prof !1
L121:
  br label %L107  ; bound check
L122:
  store i32 %t79, ptr %element_first_s12023
  ; [sparrow-http-parser.adb:28:13]
  ; VAR Element_Last : i32
  %t85 = load i32, ptr %last_s12022, !range !8
  %t86 = add i32 0, 1
  %t88 = sub nsw i32 %t85, %t86  ; wrapping here is erroneous or impossible
  store i32 %t88, ptr %element_last_s12024
  ; [sparrow-http-parser.adb:30:13]
  ; LOOP (anonymous)
  %iteration.mark.89 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L123
  ; -- loop header (L123)
L123:
  ; -- WHILE condition
  %t90 = load i32, ptr %element_first_s12023, !range !9
  %t91 = load i32, ptr %element_last_s12024, !range !8
  %t92 = icmp sle i32 %t90, %t91
  %t93 = zext i1 %t92 to i8
  %t94 = icmp ne i8 %t93, 0
  br label %Landthen_check128
Landthen_check128:
  br i1 %t94, label %Landthen_right126, label %Landthen_done127
Landthen_right126:
  ; apply Text (symbol)
  %t95 = load {ptr, ptr}, ptr %text_s12019
  %a.data.96 = extractvalue {ptr, ptr} %t95, 0
  %a.bounds.97 = extractvalue {ptr, ptr} %t95, 1
  %a1.first.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i32, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i32, ptr %a1.last.addr.100
  %t102 = load i32, ptr %element_first_s12023, !range !9
  %a.last.103 = sext i32 %t102 to i64
  %t104 = sext i32 %a1.first.99 to i64
  %t105 = sext i32 %a1.last.101 to i64
  %index.offset.106 = sub i64 %a.last.103, %t104  ; index - first
  %t107 = sub i64 %t105, %t104
  %t108 = add i64 %t107, 1
  %t109 = icmp slt i64 %t108, 1
  %index.room.110 = select i1 %t109, i64 0, i64 %t108  ; the elements
  %index.outside.111 = icmp uge i64 %index.offset.106, %index.room.110
  br i1 %index.outside.111, label %L129, label %L130, !prof !0
L129:
  br label %L107  ; index check failed
L130:
  %t112 = sext i32 %t102 to i64
  %t113 = sext i32 %a1.first.99 to i64
  %elt.offset.114 = sub nsw i64 %t112, %t113  ; index - A'FIRST
  %a.elt.addr.115 = getelementptr inbounds i8, ptr %a.data.96, i64 %elt.offset.114  ; &A (I)
  %a.elt.116 = load i8, ptr %a.elt.addr.115  ; A (I)
  store i1 true, ptr %t117
  %t118 = add i8 0, 32
  %t119 = icmp eq i8 %a.elt.116, %t118
  %t120 = xor i1 %t119, 1
  %t121 = load i1, ptr %t117
  %t122 = and i1 %t121, %t120
  store i1 %t122, ptr %t117
  %t123 = load i1, ptr %t117
  br i1 %t123, label %L132, label %L131  ; try the next choice while none has matched
L132:
  %t125 = icmp eq i8 %a.elt.116, 9
  %t126 = xor i1 %t125, 1
  %t127 = load i1, ptr %t117
  %t128 = and i1 %t127, %t126
  store i1 %t128, ptr %t117
  br label %L131
L131:
  %t129 = load i1, ptr %t117
  %t130 = xor i1 %t129, 1
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br label %Landthen_merge133
Landthen_merge133:
  br label %Landthen_done127
Landthen_done127:
  %t133 = phi i1 [ false, %Landthen_check128 ], [ %t132, %Landthen_merge133 ]
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br i1 %t135, label %L124, label %L125  ; WHILE cond -> body/exit
  ; -- loop body (L124)
L124:
  ; [sparrow-http-parser.adb:31:16]
  ; ASSIGN Element_First :=
  %t136 = load i32, ptr %element_first_s12023, !range !9
  %t137 = add i32 0, 1
  %t139 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t136, i32 %t137)
  %t140 = extractvalue {i32, i1} %t139, 0
  %t141 = extractvalue {i32, i1} %t139, 1
  br i1 %t141, label %L134, label %L135, !prof !0
L134:
  br label %L107  ; arithmetic overflow
L135:
  %t145 = icmp sge i32 %t140, 1
  %t146 = icmp sle i32 %t140, 2147483647
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L137, label %L136, !prof !1
L136:
  br label %L107  ; bound check
L137:
  store i32 %t140, ptr %element_first_s12023  ; assignment
  ; -- back to loop header
  br label %L123
  ; -- END LOOP (L125)
L125:
  ; [sparrow-http-parser.adb:33:13]
  ; LOOP (anonymous)
  %iteration.mark.148 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L138
  ; -- loop header (L138)
L138:
  ; -- WHILE condition
  %t149 = load i32, ptr %element_last_s12024, !range !8
  %t150 = load i32, ptr %element_first_s12023, !range !9
  %t151 = icmp sge i32 %t149, %t150
  %t152 = zext i1 %t151 to i8
  %t153 = icmp ne i8 %t152, 0
  br label %Landthen_check143
Landthen_check143:
  br i1 %t153, label %Landthen_right141, label %Landthen_done142
Landthen_right141:
  ; apply Text (symbol)
  %t154 = load {ptr, ptr}, ptr %text_s12019
  %a.data.155 = extractvalue {ptr, ptr} %t154, 0
  %a.bounds.156 = extractvalue {ptr, ptr} %t154, 1
  %a1.first.addr.157 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  %a1.first.158 = load i32, ptr %a1.first.addr.157
  %a1.last.addr.159 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  %a1.last.160 = load i32, ptr %a1.last.addr.159
  %t161 = load i32, ptr %element_last_s12024, !range !8
  %a.last.162 = sext i32 %t161 to i64
  %t163 = sext i32 %a1.first.158 to i64
  %t164 = sext i32 %a1.last.160 to i64
  %index.offset.165 = sub i64 %a.last.162, %t163  ; index - first
  %t166 = sub i64 %t164, %t163
  %t167 = add i64 %t166, 1
  %t168 = icmp slt i64 %t167, 1
  %index.room.169 = select i1 %t168, i64 0, i64 %t167  ; the elements
  %index.outside.170 = icmp uge i64 %index.offset.165, %index.room.169
  br i1 %index.outside.170, label %L144, label %L145, !prof !0
L144:
  br label %L107  ; index check failed
L145:
  %t171 = sext i32 %t161 to i64
  %t172 = sext i32 %a1.first.158 to i64
  %elt.offset.173 = sub nsw i64 %t171, %t172  ; index - A'FIRST
  %a.elt.addr.174 = getelementptr inbounds i8, ptr %a.data.155, i64 %elt.offset.173  ; &A (I)
  %a.elt.175 = load i8, ptr %a.elt.addr.174  ; A (I)
  store i1 true, ptr %t176
  %t177 = add i8 0, 32
  %t178 = icmp eq i8 %a.elt.175, %t177
  %t179 = xor i1 %t178, 1
  %t180 = load i1, ptr %t176
  %t181 = and i1 %t180, %t179
  store i1 %t181, ptr %t176
  %t182 = load i1, ptr %t176
  br i1 %t182, label %L147, label %L146  ; try the next choice while none has matched
L147:
  %t184 = icmp eq i8 %a.elt.175, 9
  %t185 = xor i1 %t184, 1
  %t186 = load i1, ptr %t176
  %t187 = and i1 %t186, %t185
  store i1 %t187, ptr %t176
  br label %L146
L146:
  %t188 = load i1, ptr %t176
  %t189 = xor i1 %t188, 1
  %t190 = zext i1 %t189 to i8
  %t191 = icmp ne i8 %t190, 0
  br label %Landthen_merge148
Landthen_merge148:
  br label %Landthen_done142
Landthen_done142:
  %t192 = phi i1 [ false, %Landthen_check143 ], [ %t191, %Landthen_merge148 ]
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L139, label %L140  ; WHILE cond -> body/exit
  ; -- loop body (L139)
L139:
  ; [sparrow-http-parser.adb:34:16]
  ; ASSIGN Element_Last :=
  %t195 = load i32, ptr %element_last_s12024, !range !8
  %t196 = add i32 0, 1
  %t198 = sub nsw i32 %t195, %t196  ; wrapping here is erroneous or impossible
  %t202 = icmp sge i32 %t198, 0
  %t203 = icmp sle i32 %t198, 2147483647
  %t204 = and i1 %t202, %t203
  br i1 %t204, label %L150, label %L149, !prof !1
L149:
  br label %L107  ; bound check
L150:
  store i32 %t198, ptr %element_last_s12024  ; assignment
  ; -- back to loop header
  br label %L138
  ; -- END LOOP (L140)
L140:
  ; [sparrow-http-parser.adb:36:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Name (function)
  ; apply Text (symbol)
  %t205 = load {ptr, ptr}, ptr %text_s12019
  %a.data.206 = extractvalue {ptr, ptr} %t205, 0
  %a.bounds.207 = extractvalue {ptr, ptr} %t205, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %t212 = load i32, ptr %element_first_s12023, !range !9
  %t213 = load i32, ptr %element_last_s12024, !range !8
  %t214 = icmp slt i32 %t212, %a1.first.209
  %t215 = icmp sgt i32 %t212, %a1.last.211
  %t216 = or i1 %t214, %t215
  %t217 = icmp slt i32 %t213, %a1.first.209
  %t218 = or i1 %t216, %t217
  %t219 = icmp sgt i32 %t213, %a1.last.211
  %t220 = or i1 %t218, %t219
  %t221 = icmp sle i32 %t212, %t213
  %t222 = and i1 %t220, %t221
  br i1 %t222, label %L152, label %L153, !prof !0
L152:
  br label %L107  ; slice bound outside array
L153:
  %t223 = sub i32 %t212, %a1.first.209
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.206, i32 %t223  ; &A (slice'FIRST)
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t212, ptr %a1.first.addr.226
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t213, ptr %a1.last.addr.227
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t230 = load {ptr, ptr}, ptr %token_s12020
  %t231 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t230)
  %t232 = icmp ne i8 %t231, 0
  br i1 %t232, label %L154, label %L155  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L154:
  ; [sparrow-http-parser.adb:37:16]
  ; RETURN from Contains_Token
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
L155:
  br label %L151
  ; -- END IF
L151:
  ; [sparrow-http-parser.adb:40:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t234 = load i32, ptr %last_s12022, !range !8
  %t236 = load {ptr, ptr}, ptr %text_s12019
  %a.bounds.237 = extractvalue {ptr, ptr} %t236, 1
  %a1.last.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.239 = load i32, ptr %a1.last.addr.238
  %t240 = icmp sge i32 %t234, %a1.last.239
  %t241 = zext i1 %t240 to i8
  %t242 = icmp ne i8 %t241, 0
  br i1 %t242, label %L104, label %L156
L156:
  ; [sparrow-http-parser.adb:41:10]
  ; ASSIGN First :=
  %t243 = load i32, ptr %last_s12022, !range !8
  %t244 = add i32 0, 1
  %t246 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t243, i32 %t244)
  %t247 = extractvalue {i32, i1} %t246, 0
  %t248 = extractvalue {i32, i1} %t246, 1
  br i1 %t248, label %L157, label %L158, !prof !0
L157:
  br label %L107  ; arithmetic overflow
L158:
  store i32 %t247, ptr %first_s12021  ; assignment
  ; -- back to loop header
  br label %L102
  ; -- END LOOP (L104)
L104:
  ; [sparrow-http-parser.adb:43:7]
  ; RETURN from Contains_Token
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
}


; ============================================================
; FUNCTION Find
  ; [sparrow-http-parser.adb:47:4]
; ============================================================
define i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %p0, i8 %p1, i32 %p2, i32 %p3) {
entry:
  %text_s12026 = alloca {ptr, ptr}
  %symbol_s12027 = alloca i8
  %from_s12028 = alloca i32
  %before_s12029 = alloca i32
  %position_s12030 = alloca i32
  store {ptr, ptr} %p0, ptr %text_s12026
  store i8 %p1, ptr %symbol_s12027
  store i32 %p2, ptr %from_s12028
  store i32 %p3, ptr %before_s12029
  ; [sparrow-http-parser.adb:49:7]
  ; VAR Position : i32
  %t5 = load i32, ptr %from_s12028, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %position_s12030
  ; [sparrow-http-parser.adb:51:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L161
  ; -- loop header (L161)
L161:
  ; -- WHILE condition
  %t7 = load i32, ptr %position_s12030, !range !9
  %t8 = load i32, ptr %before_s12029, !range !9
  %t9 = icmp slt i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check166
Landthen_check166:
  br i1 %t11, label %Landthen_right164, label %Landthen_done165
Landthen_right164:
  ; apply Text (symbol)
  %t12 = load {ptr, ptr}, ptr %text_s12026
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t19 = load i32, ptr %position_s12030, !range !9
  %a.last = sext i32 %t19 to i64
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t21  ; index - first
  %t24 = sub i64 %t22, %t21
  %t25 = add i64 %t24, 1
  %t26 = icmp slt i64 %t25, 1
  %index.room = select i1 %t26, i64 0, i64 %t25  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L167, label %L168, !prof !0
L167:
  br label %L169
L169:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; index check failed
  unreachable
L168:
  %t30 = sext i32 %t19 to i64
  %t31 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t30, %t31  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t35 = load i8, ptr %symbol_s12027
  %t36 = icmp ne i8 %a.elt, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge170
Landthen_merge170:
  br label %Landthen_done165
Landthen_done165:
  %t39 = phi i1 [ false, %Landthen_check166 ], [ %t38, %Landthen_merge170 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br i1 %t41, label %L162, label %L163  ; WHILE cond -> body/exit
  ; -- loop body (L162)
L162:
  ; [sparrow-http-parser.adb:52:10]
  ; ASSIGN Position :=
  %t42 = load i32, ptr %position_s12030, !range !9
  %t43 = add i32 0, 1
  %t45 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t42, i32 %t43)
  %t46 = extractvalue {i32, i1} %t45, 0
  %t47 = extractvalue {i32, i1} %t45, 1
  br i1 %t47, label %L171, label %L172, !prof !0
L171:
  br label %L169  ; arithmetic overflow
L172:
  %t51 = icmp sge i32 %t46, 1
  %t52 = icmp sle i32 %t46, 2147483647
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L174, label %L173, !prof !1
L173:
  br label %L169  ; bound check
L174:
  store i32 %t46, ptr %position_s12030  ; assignment
  ; -- back to loop header
  br label %L161
  ; -- END LOOP (L163)
L163:
  ; [sparrow-http-parser.adb:54:7]
  ; RETURN from Find
  %t54 = load i32, ptr %position_s12030, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t54
}


; ============================================================
; FUNCTION Is_Token_Character
  ; [sparrow-http-parser.adb:58:4]
; ============================================================
define i8 @sparrow__http__parser__is_token_character_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s12032 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %symbol_s12032
  ; [sparrow-http-parser.adb:59:14]
  ; RETURN from Is_Token_Character
  %t5 = load i8, ptr %symbol_s12032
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
  br i1 %t18, label %L178, label %L177  ; try the next choice while none has matched
L178:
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
  br i1 %t30, label %L179, label %L177  ; try the next choice while none has matched
L179:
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
  br i1 %t42, label %L180, label %L177  ; try the next choice while none has matched
L180:
  %t43 = add i8 0, 33
  %t44 = icmp eq i8 %t5, %t43
  %t45 = xor i1 %t44, 1
  %t46 = load i1, ptr %t6
  %t47 = and i1 %t46, %t45
  store i1 %t47, ptr %t6
  %t48 = load i1, ptr %t6
  br i1 %t48, label %L181, label %L177  ; try the next choice while none has matched
L181:
  %t49 = add i8 0, 35
  %t50 = icmp eq i8 %t5, %t49
  %t51 = xor i1 %t50, 1
  %t52 = load i1, ptr %t6
  %t53 = and i1 %t52, %t51
  store i1 %t53, ptr %t6
  %t54 = load i1, ptr %t6
  br i1 %t54, label %L182, label %L177  ; try the next choice while none has matched
L182:
  %t55 = add i8 0, 36
  %t56 = icmp eq i8 %t5, %t55
  %t57 = xor i1 %t56, 1
  %t58 = load i1, ptr %t6
  %t59 = and i1 %t58, %t57
  store i1 %t59, ptr %t6
  %t60 = load i1, ptr %t6
  br i1 %t60, label %L183, label %L177  ; try the next choice while none has matched
L183:
  %t61 = add i8 0, 37
  %t62 = icmp eq i8 %t5, %t61
  %t63 = xor i1 %t62, 1
  %t64 = load i1, ptr %t6
  %t65 = and i1 %t64, %t63
  store i1 %t65, ptr %t6
  %t66 = load i1, ptr %t6
  br i1 %t66, label %L184, label %L177  ; try the next choice while none has matched
L184:
  %t67 = add i8 0, 38
  %t68 = icmp eq i8 %t5, %t67
  %t69 = xor i1 %t68, 1
  %t70 = load i1, ptr %t6
  %t71 = and i1 %t70, %t69
  store i1 %t71, ptr %t6
  %t72 = load i1, ptr %t6
  br i1 %t72, label %L185, label %L177  ; try the next choice while none has matched
L185:
  %t73 = add i8 0, 39
  %t74 = icmp eq i8 %t5, %t73
  %t75 = xor i1 %t74, 1
  %t76 = load i1, ptr %t6
  %t77 = and i1 %t76, %t75
  store i1 %t77, ptr %t6
  %t78 = load i1, ptr %t6
  br i1 %t78, label %L186, label %L177  ; try the next choice while none has matched
L186:
  %t79 = add i8 0, 42
  %t80 = icmp eq i8 %t5, %t79
  %t81 = xor i1 %t80, 1
  %t82 = load i1, ptr %t6
  %t83 = and i1 %t82, %t81
  store i1 %t83, ptr %t6
  %t84 = load i1, ptr %t6
  br i1 %t84, label %L187, label %L177  ; try the next choice while none has matched
L187:
  %t85 = add i8 0, 43
  %t86 = icmp eq i8 %t5, %t85
  %t87 = xor i1 %t86, 1
  %t88 = load i1, ptr %t6
  %t89 = and i1 %t88, %t87
  store i1 %t89, ptr %t6
  %t90 = load i1, ptr %t6
  br i1 %t90, label %L188, label %L177  ; try the next choice while none has matched
L188:
  %t91 = add i8 0, 45
  %t92 = icmp eq i8 %t5, %t91
  %t93 = xor i1 %t92, 1
  %t94 = load i1, ptr %t6
  %t95 = and i1 %t94, %t93
  store i1 %t95, ptr %t6
  %t96 = load i1, ptr %t6
  br i1 %t96, label %L189, label %L177  ; try the next choice while none has matched
L189:
  %t97 = add i8 0, 46
  %t98 = icmp eq i8 %t5, %t97
  %t99 = xor i1 %t98, 1
  %t100 = load i1, ptr %t6
  %t101 = and i1 %t100, %t99
  store i1 %t101, ptr %t6
  %t102 = load i1, ptr %t6
  br i1 %t102, label %L190, label %L177  ; try the next choice while none has matched
L190:
  %t103 = add i8 0, 94
  %t104 = icmp eq i8 %t5, %t103
  %t105 = xor i1 %t104, 1
  %t106 = load i1, ptr %t6
  %t107 = and i1 %t106, %t105
  store i1 %t107, ptr %t6
  %t108 = load i1, ptr %t6
  br i1 %t108, label %L191, label %L177  ; try the next choice while none has matched
L191:
  %t109 = add i8 0, 95
  %t110 = icmp eq i8 %t5, %t109
  %t111 = xor i1 %t110, 1
  %t112 = load i1, ptr %t6
  %t113 = and i1 %t112, %t111
  store i1 %t113, ptr %t6
  %t114 = load i1, ptr %t6
  br i1 %t114, label %L192, label %L177  ; try the next choice while none has matched
L192:
  %t115 = add i8 0, 96
  %t116 = icmp eq i8 %t5, %t115
  %t117 = xor i1 %t116, 1
  %t118 = load i1, ptr %t6
  %t119 = and i1 %t118, %t117
  store i1 %t119, ptr %t6
  %t120 = load i1, ptr %t6
  br i1 %t120, label %L193, label %L177  ; try the next choice while none has matched
L193:
  %t121 = add i8 0, 124
  %t122 = icmp eq i8 %t5, %t121
  %t123 = xor i1 %t122, 1
  %t124 = load i1, ptr %t6
  %t125 = and i1 %t124, %t123
  store i1 %t125, ptr %t6
  %t126 = load i1, ptr %t6
  br i1 %t126, label %L194, label %L177  ; try the next choice while none has matched
L194:
  %t127 = add i8 0, 126
  %t128 = icmp eq i8 %t5, %t127
  %t129 = xor i1 %t128, 1
  %t130 = load i1, ptr %t6
  %t131 = and i1 %t130, %t129
  store i1 %t131, ptr %t6
  br label %L177
L177:
  %t132 = load i1, ptr %t6
  %t133 = xor i1 %t132, 1
  %t134 = zext i1 %t133 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t134
}


; ============================================================
; FUNCTION Is_Token
  ; [sparrow-http-parser.adb:62:4]
; ============================================================
define i8 @sparrow__http__parser__is_token_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12034 = alloca {ptr, ptr}
  %t24 = alloca i8
  %symbol__component_s12089 = alloca ptr  ; the component this iteration names
  %t25 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12034
  ; [sparrow-http-parser.adb:63:23]
  ; RETURN from Is_Token
  %t6 = load {ptr, ptr}, ptr %text_s12034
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check199
Landthen_check199:
  br i1 %t22, label %Landthen_right197, label %Landthen_done198
Landthen_right197:
  ; [sparrow-http-parser.adb:63:33]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t24
  ; [sparrow-http-parser.adb:63:33]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t26 = load {ptr, ptr}, ptr %text_s12034
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = sext i32 %a1.first.30 to i64
  %t34 = sext i32 %a1.last.32 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %Symbol.last = sub i64 %t38, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t38, 0
  br i1 %Symbol.none, label %L205, label %L202, !prof !5  ; -> loop.exit / loop.init
L202:
  store i64 0, ptr %t25
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L203
L203:
  %t43 = load i64, ptr %t25
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t43  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12089  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  ; apply Is_Token_Character (function)
  %t46 = load ptr, ptr %symbol__component_s12089  ; renamed address
  %t45 = load i8, ptr %t46
  %t49 = zext i8 %t45 to i32
  %t50 = icmp sge i32 %t49, 0
  %t51 = icmp sle i32 %t49, 255
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L207, label %L206, !prof !1
L206:
  br label %L208
L208:
  %t53 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t53)  ; bound check
  unreachable
L207:
  %t54 = call i8 @sparrow__http__parser__is_token_character_s3819386617(i8 %t45)
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L209, label %L210  ; the predicate decides / the domain goes on
L210:
  br label %L201
L209:
  br label %L204
L204:
  %t56 = icmp eq i64 %t43, %Symbol.last
  br i1 %t56, label %L205, label %L211  ; -> loop.exit / loop.inc
L211:
  %t57 = add nsw i64 %t43, 1
  store i64 %t57, ptr %t25
  br label %L203
L205:
  br label %L200
  ; -- the predicate decided the value before the domain ran out
L201:
  store i8 0, ptr %t24
  br label %L200
L200:
  %t58 = load i8, ptr %t24
  %t59 = icmp ne i8 %t58, 0
  br label %Landthen_merge212
Landthen_merge212:
  br label %Landthen_done198
Landthen_done198:
  %t60 = phi i1 [ false, %Landthen_check199 ], [ %t59, %Landthen_merge212 ]
  %t61 = zext i1 %t60 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t61
}


; ============================================================
; FUNCTION Is_Target
  ; [sparrow-http-parser.adb:66:4]
; ============================================================
define i8 @sparrow__http__parser__is_target_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12038 = alloca {ptr, ptr}
  %t24 = alloca i8
  %symbol__component_s12091 = alloca ptr  ; the component this iteration names
  %t25 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12038
  ; [sparrow-http-parser.adb:67:23]
  ; RETURN from Is_Target
  %t6 = load {ptr, ptr}, ptr %text_s12038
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
  %t18 = add i32 0, 0
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check217
Landthen_check217:
  br i1 %t22, label %Landthen_right215, label %Landthen_done216
Landthen_right215:
  ; [sparrow-http-parser.adb:67:33]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t24
  ; [sparrow-http-parser.adb:67:33]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t26 = load {ptr, ptr}, ptr %text_s12038
  %a.data = extractvalue {ptr, ptr} %t26, 0
  %a.bounds.28 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds.28, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.28, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = sext i32 %a1.first.30 to i64
  %t34 = sext i32 %a1.last.32 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %Symbol.last = sub i64 %t38, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t38, 0
  br i1 %Symbol.none, label %L223, label %L220, !prof !5  ; -> loop.exit / loop.init
L220:
  store i64 0, ptr %t25
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L221
L221:
  %t43 = load i64, ptr %t25
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t43  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12091  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t46 = load ptr, ptr %symbol__component_s12091  ; renamed address
  %t45 = load i8, ptr %t46
  %t47 = add i8 0, 33
  %t48 = add i8 0, 126
  %t49 = zext i8 %t45 to i32
  %t50 = zext i8 %t47 to i32
  %t51 = zext i8 %t48 to i32
  %t52 = icmp sge i32 %t49, %t50
  %t53 = icmp sle i32 %t49, %t51
  %t54 = and i1 %t52, %t53
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L224, label %L225  ; the predicate decides / the domain goes on
L225:
  br label %L219
L224:
  br label %L222
L222:
  %t57 = icmp eq i64 %t43, %Symbol.last
  br i1 %t57, label %L223, label %L226  ; -> loop.exit / loop.inc
L226:
  %t58 = add nsw i64 %t43, 1
  store i64 %t58, ptr %t25
  br label %L221
L223:
  br label %L218
  ; -- the predicate decided the value before the domain ran out
L219:
  store i8 0, ptr %t24
  br label %L218
L218:
  %t59 = load i8, ptr %t24
  %t60 = icmp ne i8 %t59, 0
  br label %Landthen_merge227
Landthen_merge227:
  br label %Landthen_done216
Landthen_done216:
  %t61 = phi i1 [ false, %Landthen_check217 ], [ %t60, %Landthen_merge227 ]
  %t62 = zext i1 %t61 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t62
}


; ============================================================
; FUNCTION Is_Field_Value
  ; [sparrow-http-parser.adb:70:4]
; ============================================================
define i8 @sparrow__http__parser__is_field_value_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12042 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12093 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12042
  ; [sparrow-http-parser.adb:71:7]
  ; RETURN from Is_Field_Value
  ; [sparrow-http-parser.adb:71:7]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-parser.adb:71:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12042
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
  br i1 %Symbol.none, label %L235, label %L232, !prof !5  ; -> loop.exit / loop.init
L232:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L233
L233:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12093  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12093  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 9
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check238
Lorelse_check238:
  br i1 %t32, label %Lorelse_done237, label %Lorelse_right236
Lorelse_right236:
  %t34 = load ptr, ptr %symbol__component_s12093  ; renamed address
  %t33 = load i8, ptr %t34
  %t35 = add i8 0, 32
  %t36 = icmp uge i8 %t33, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_check241
Landthen_check241:
  br i1 %t38, label %Landthen_right239, label %Landthen_done240
Landthen_right239:
  %t40 = load ptr, ptr %symbol__component_s12093  ; renamed address
  %t39 = load i8, ptr %t40
  %t42 = icmp ne i8 %t39, 127
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Landthen_merge242
Landthen_merge242:
  br label %Landthen_done240
Landthen_done240:
  %t45 = phi i1 [ false, %Landthen_check241 ], [ %t44, %Landthen_merge242 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Lorelse_merge243
Lorelse_merge243:
  br label %Lorelse_done237
Lorelse_done237:
  %t48 = phi i1 [ true, %Lorelse_check238 ], [ %t47, %Lorelse_merge243 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L244, label %L245  ; the predicate decides / the domain goes on
L245:
  br label %L231
L244:
  br label %L234
L234:
  %t51 = icmp eq i64 %t25, %Symbol.last
  br i1 %t51, label %L235, label %L246  ; -> loop.exit / loop.inc
L246:
  %t52 = add nsw i64 %t25, 1
  store i64 %t52, ptr %t7
  br label %L233
L235:
  br label %L230
  ; -- the predicate decided the value before the domain ran out
L231:
  store i8 0, ptr %t6
  br label %L230
L230:
  %t53 = load i8, ptr %t6
  ret i8 %t53
}


; ============================================================
; FUNCTION Body_Length_Of
  ; [sparrow-http-parser.adb:81:4]
; ============================================================
define ptr @sparrow__http__parser__body_length_of_s2513504123({ptr, ptr} %p0, i64 %p1) {
entry:
  %text_s12048 = alloca {ptr, ptr}
  %limit_s12049 = alloca i64
  %value_s12050 = alloca i64
  %t26 = alloca i8
  %symbol__component_s12095 = alloca ptr  ; the component this iteration names
  %t27 = alloca i64  ; which component the iteration is at
  %symbol__component_s12053 = alloca ptr  ; the component this iteration names
  %t72 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12048
  store i64 %p1, ptr %limit_s12049
  ; [sparrow-http-parser.adb:82:7]
  ; VAR Value : i64
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %value_s12050
  ; [sparrow-http-parser.adb:84:7]
  ; IF statement
  ; -- evaluate condition
  %t8 = load {ptr, ptr}, ptr %text_s12048
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t20 = add i32 0, 0
  %t22 = sext i32 %t20 to i64
  %t21 = icmp eq i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br label %Lorelse_check252
Lorelse_check252:
  br i1 %t24, label %Lorelse_done251, label %Lorelse_right250
Lorelse_right250:
  ; [sparrow-http-parser.adb:84:35]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t26
  ; [sparrow-http-parser.adb:84:35]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t28 = load {ptr, ptr}, ptr %text_s12048
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.30 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 0
  %a1.first.32 = load i32, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.34 = load i32, ptr %a1.last.addr.33
  %t35 = sext i32 %a1.first.32 to i64
  %t36 = sext i32 %a1.last.34 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %Symbol.last = sub i64 %t40, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t40, 0
  br i1 %Symbol.none, label %L258, label %L255, !prof !5  ; -> loop.exit / loop.init
L255:
  store i64 0, ptr %t27
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L256
L256:
  %t45 = load i64, ptr %t27
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t45  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12095  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t48 = load ptr, ptr %symbol__component_s12095  ; renamed address
  %t47 = load i8, ptr %t48
  %t49 = add i8 0, 48
  %t50 = add i8 0, 57
  %t51 = zext i8 %t47 to i32
  %t52 = zext i8 %t49 to i32
  %t53 = zext i8 %t50 to i32
  %t54 = icmp sge i32 %t51, %t52
  %t55 = icmp sle i32 %t51, %t53
  %t56 = and i1 %t54, %t55
  %t57 = xor i1 %t56, 1
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L260, label %L259  ; the predicate decides / the domain goes on
L260:
  br label %L254
L259:
  br label %L257
L257:
  %t60 = icmp eq i64 %t45, %Symbol.last
  br i1 %t60, label %L258, label %L261  ; -> loop.exit / loop.inc
L261:
  %t61 = add nsw i64 %t45, 1
  store i64 %t61, ptr %t27
  br label %L256
L258:
  br label %L253
  ; -- the predicate decided the value before the domain ran out
L254:
  store i8 1, ptr %t26
  br label %L253
L253:
  %t62 = load i8, ptr %t26
  %t63 = icmp ne i8 %t62, 0
  br label %Lorelse_merge262
Lorelse_merge262:
  br label %Lorelse_done251
Lorelse_done251:
  %t64 = phi i1 [ true, %Lorelse_check252 ], [ %t63, %Lorelse_merge262 ]
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L263, label %L264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L263:
  ; [sparrow-http-parser.adb:85:10]
  ; RETURN from Body_Length_Of
  %t67 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t68 = getelementptr i8, ptr %t67, i64 0  ; field
  store i8 0, ptr %t68
  %t70 = getelementptr i8, ptr %t67, i64 1  ; field
  store i16 400, ptr %t70
  ret ptr %t67
L264:
  br label %L249
  ; -- END IF
L249:
  ; [sparrow-http-parser.adb:88:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t73 = load {ptr, ptr}, ptr %text_s12048
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %Symbol.last.86 = sub i64 %t85, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none.88 = icmp sle i64 %t85, 0
  br i1 %Symbol.none.88, label %L268, label %L265, !prof !5  ; -> loop.exit / loop.init
L265:
  store i64 0, ptr %t72
  %iteration.mark.89 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L266
L266:
  %t90 = load i64, ptr %t72
  %a.elt.addr.91 = getelementptr inbounds i8, ptr %a.data.74, i64 %t90  ; &A (I)
  store ptr %a.elt.addr.91, ptr %symbol__component_s12053  ; the component this iteration names
  ; [sparrow-http-parser.adb:89:10]
  ; IF statement
  ; -- evaluate condition
  %t92 = load i64, ptr %value_s12050, !range !10
  %t93 = add i64 0, 4611686018427387904  ; Last'LAST
  %t94 = add i32 0, 9
  %t96 = sext i32 %t94 to i64
  %t97 = sub nsw i64 %t93, %t96  ; wrapping here is erroneous or impossible
  %t98 = add i32 0, 10
  %t100 = sext i32 %t98 to i64
  %t99 = udiv i64 %t97, %t100
  %t101 = icmp sgt i64 %t92, %t99
  %t102 = zext i1 %t101 to i8
  %t103 = icmp ne i8 %t102, 0
  br i1 %t103, label %L270, label %L271  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L270:
  ; [sparrow-http-parser.adb:90:13]
  ; RETURN from Body_Length_Of
  %t104 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t105 = getelementptr i8, ptr %t104, i64 0  ; field
  store i8 0, ptr %t105
  %t107 = getelementptr i8, ptr %t104, i64 1  ; field
  store i16 413, ptr %t107
  ret ptr %t104
L271:
  br label %L269
  ; -- END IF
L269:
  ; [sparrow-http-parser.adb:92:10]
  ; ASSIGN Value :=
  %t109 = load i64, ptr %value_s12050, !range !10
  %t110 = add i32 0, 10
  %t112 = sext i32 %t110 to i64
  %t113 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t109, i64 %t112)
  %t114 = extractvalue {i64, i1} %t113, 0
  %t115 = extractvalue {i64, i1} %t113, 1
  br i1 %t115, label %L272, label %L273, !prof !0
L272:
  br label %L274
L274:
  %t116 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t116)  ; arithmetic overflow
  unreachable
L273:
  %t119 = load ptr, ptr %symbol__component_s12053  ; renamed address
  %t118 = load i8, ptr %t119
  %t120 = zext i8 %t118 to i32
  %t122 = add i8 0, 48
  %t123 = zext i8 %t122 to i32
  %t125 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t120, i32 %t123)
  %t126 = extractvalue {i32, i1} %t125, 0
  %t127 = extractvalue {i32, i1} %t125, 1
  br i1 %t127, label %L275, label %L276, !prof !0
L275:
  br label %L274  ; arithmetic overflow
L276:
  %t129 = sext i32 %t126 to i64
  %t130 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t114, i64 %t129)
  %t131 = extractvalue {i64, i1} %t130, 0
  %t132 = extractvalue {i64, i1} %t130, 1
  br i1 %t132, label %L277, label %L278, !prof !0
L277:
  br label %L274  ; arithmetic overflow
L278:
  %t136 = sext i32 0 to i64
  %t137 = icmp sge i64 %t131, %t136
  %t138 = icmp sle i64 %t131, 4611686018427387904
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L280, label %L279, !prof !1
L279:
  br label %L274  ; bound check
L280:
  store i64 %t131, ptr %value_s12050  ; assignment
  ; [sparrow-http-parser.adb:93:10]
  ; IF statement
  ; -- evaluate condition
  %t140 = load i64, ptr %value_s12050, !range !10
  %t141 = load i64, ptr %limit_s12049, !range !10
  %t142 = icmp sgt i64 %t140, %t141
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L282, label %L283  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L282:
  ; [sparrow-http-parser.adb:94:13]
  ; RETURN from Body_Length_Of
  %t145 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t146 = getelementptr i8, ptr %t145, i64 0  ; field
  store i8 0, ptr %t146
  %t148 = getelementptr i8, ptr %t145, i64 1  ; field
  store i16 413, ptr %t148
  ret ptr %t145
L283:
  br label %L281
  ; -- END IF
L281:
  br label %L267
L267:
  %t150 = icmp eq i64 %t90, %Symbol.last.86
  br i1 %t150, label %L268, label %L284  ; -> loop.exit / loop.inc
L284:
  %t151 = add nsw i64 %t90, 1
  store i64 %t151, ptr %t72
  br label %L266
L268:
  ; [sparrow-http-parser.adb:97:7]
  ; RETURN from Body_Length_Of
  %t152 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t153 = getelementptr i8, ptr %t152, i64 0  ; field
  store i8 1, ptr %t153
  %t155 = getelementptr i8, ptr %t152, i64 1  ; field
  %t156 = load i64, ptr %value_s12050, !range !10
  store i64 %t156, ptr %t155
  ret ptr %t152
}


; ============================================================
; FUNCTION Verb_Of
  ; [sparrow-http-parser.adb:100:4]
; ============================================================
define i8 @sparrow__http__parser__verb_of_s2338118613({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12056 = alloca {ptr, ptr}
  %t37 = alloca i1  ; whether the elements agree
  %t77 = alloca i1  ; whether the elements agree
  %t117 = alloca i1  ; whether the elements agree
  %t157 = alloca i1  ; whether the elements agree
  %t197 = alloca i1  ; whether the elements agree
  %t237 = alloca i1  ; whether the elements agree
  %t277 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L286, label %L285, !prof !1  ; stack extent probe
L285:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L286
L286:
  store {ptr, ptr} %p0, ptr %text_s12056
  ; [sparrow-http-parser.adb:101:7]
  ; RETURN from Verb_Of
  ; [sparrow-http-parser.adb:101:7]
  ; IF expression (8 arm(s))
  ; -- condition of arm #1
  %t5 = load {ptr, ptr}, ptr %text_s12056
  %t6 = getelementptr [3 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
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
  %a.bounds.20 = extractvalue {ptr, ptr} %fat, 1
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
  %t31 = icmp eq i64 %t19, %t30
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.data.33 = extractvalue {ptr, ptr} %fat, 0
  %t34 = icmp eq i64 %t19, 0
  %t35 = icmp eq i64 %t30, 0
  %t36 = and i1 %t34, %t35
  store i1 %t31, ptr %t37
  br i1 %t31, label %L288, label %L289
L288:
  %t38 = call i32 @memcmp (ptr %a.data, ptr %a.data.33, i64 %t19)
  %t39 = icmp eq i32 %t38, 0
  store i1 %t39, ptr %t37
  br label %L289
L289:
  %t40 = load i1, ptr %t37
  %t41 = or i1 %t36, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L290, label %L291  ; IF expression condition
L290:
  br label %L292
L292:
  br label %L287
L291:
  ; -- condition of arm #2
  %t45 = load {ptr, ptr}, ptr %text_s12056
  %t46 = getelementptr [4 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.47 = insertvalue {ptr, ptr} undef, ptr %t46, 0
  %fat.48 = insertvalue {ptr, ptr} %fat.data.47, ptr @.bnd2, 1
  %a.bounds.49 = extractvalue {ptr, ptr} %t45, 1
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
  %a.bounds.60 = extractvalue {ptr, ptr} %fat.48, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %t65 = sext i32 %a1.first.62 to i64
  %t66 = sext i32 %a1.last.64 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = icmp eq i64 %t59, %t70
  %a.data.72 = extractvalue {ptr, ptr} %t45, 0
  %a.data.73 = extractvalue {ptr, ptr} %fat.48, 0
  %t74 = icmp eq i64 %t59, 0
  %t75 = icmp eq i64 %t70, 0
  %t76 = and i1 %t74, %t75
  store i1 %t71, ptr %t77
  br i1 %t71, label %L293, label %L294
L293:
  %t78 = call i32 @memcmp (ptr %a.data.72, ptr %a.data.73, i64 %t59)
  %t79 = icmp eq i32 %t78, 0
  store i1 %t79, ptr %t77
  br label %L294
L294:
  %t80 = load i1, ptr %t77
  %t81 = or i1 %t76, %t80
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br i1 %t83, label %L295, label %L296  ; IF expression condition
L295:
  br label %L297
L297:
  br label %L287
L296:
  ; -- condition of arm #3
  %t85 = load {ptr, ptr}, ptr %text_s12056
  %t86 = getelementptr [4 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr @.bnd3, 1
  %a.bounds.89 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = sext i32 %a1.first.91 to i64
  %t95 = sext i32 %a1.last.93 to i64
  %t96 = sub i64 %t95, %t94
  %t97 = add i64 %t96, 1
  %t98 = icmp sgt i64 %t94, %t95
  %t99 = select i1 %t98, i64 0, i64 %t97
  %a.bounds.100 = extractvalue {ptr, ptr} %fat.88, 1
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
  %t111 = icmp eq i64 %t99, %t110
  %a.data.112 = extractvalue {ptr, ptr} %t85, 0
  %a.data.113 = extractvalue {ptr, ptr} %fat.88, 0
  %t114 = icmp eq i64 %t99, 0
  %t115 = icmp eq i64 %t110, 0
  %t116 = and i1 %t114, %t115
  store i1 %t111, ptr %t117
  br i1 %t111, label %L298, label %L299
L298:
  %t118 = call i32 @memcmp (ptr %a.data.112, ptr %a.data.113, i64 %t99)
  %t119 = icmp eq i32 %t118, 0
  store i1 %t119, ptr %t117
  br label %L299
L299:
  %t120 = load i1, ptr %t117
  %t121 = or i1 %t116, %t120
  %t122 = zext i1 %t121 to i8
  %t123 = icmp ne i8 %t122, 0
  br i1 %t123, label %L300, label %L301  ; IF expression condition
L300:
  br label %L302
L302:
  br label %L287
L301:
  ; -- condition of arm #4
  %t125 = load {ptr, ptr}, ptr %text_s12056
  %t126 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.127 = insertvalue {ptr, ptr} undef, ptr %t126, 0
  %fat.128 = insertvalue {ptr, ptr} %fat.data.127, ptr @.bnd4, 1
  %a.bounds.129 = extractvalue {ptr, ptr} %t125, 1
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = sext i32 %a1.first.131 to i64
  %t135 = sext i32 %a1.last.133 to i64
  %t136 = sub i64 %t135, %t134
  %t137 = add i64 %t136, 1
  %t138 = icmp sgt i64 %t134, %t135
  %t139 = select i1 %t138, i64 0, i64 %t137
  %a.bounds.140 = extractvalue {ptr, ptr} %fat.128, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = sext i32 %a1.first.142 to i64
  %t146 = sext i32 %a1.last.144 to i64
  %t147 = sub i64 %t146, %t145
  %t148 = add i64 %t147, 1
  %t149 = icmp sgt i64 %t145, %t146
  %t150 = select i1 %t149, i64 0, i64 %t148
  %t151 = icmp eq i64 %t139, %t150
  %a.data.152 = extractvalue {ptr, ptr} %t125, 0
  %a.data.153 = extractvalue {ptr, ptr} %fat.128, 0
  %t154 = icmp eq i64 %t139, 0
  %t155 = icmp eq i64 %t150, 0
  %t156 = and i1 %t154, %t155
  store i1 %t151, ptr %t157
  br i1 %t151, label %L303, label %L304
L303:
  %t158 = call i32 @memcmp (ptr %a.data.152, ptr %a.data.153, i64 %t139)
  %t159 = icmp eq i32 %t158, 0
  store i1 %t159, ptr %t157
  br label %L304
L304:
  %t160 = load i1, ptr %t157
  %t161 = or i1 %t156, %t160
  %t162 = zext i1 %t161 to i8
  %t163 = icmp ne i8 %t162, 0
  br i1 %t163, label %L305, label %L306  ; IF expression condition
L305:
  br label %L307
L307:
  br label %L287
L306:
  ; -- condition of arm #5
  %t165 = load {ptr, ptr}, ptr %text_s12056
  %t166 = getelementptr [5 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.167 = insertvalue {ptr, ptr} undef, ptr %t166, 0
  %fat.168 = insertvalue {ptr, ptr} %fat.data.167, ptr @.bnd5, 1
  %a.bounds.169 = extractvalue {ptr, ptr} %t165, 1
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
  %a.bounds.180 = extractvalue {ptr, ptr} %fat.168, 1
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
  %t191 = icmp eq i64 %t179, %t190
  %a.data.192 = extractvalue {ptr, ptr} %t165, 0
  %a.data.193 = extractvalue {ptr, ptr} %fat.168, 0
  %t194 = icmp eq i64 %t179, 0
  %t195 = icmp eq i64 %t190, 0
  %t196 = and i1 %t194, %t195
  store i1 %t191, ptr %t197
  br i1 %t191, label %L308, label %L309
L308:
  %t198 = call i32 @memcmp (ptr %a.data.192, ptr %a.data.193, i64 %t179)
  %t199 = icmp eq i32 %t198, 0
  store i1 %t199, ptr %t197
  br label %L309
L309:
  %t200 = load i1, ptr %t197
  %t201 = or i1 %t196, %t200
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L310, label %L311  ; IF expression condition
L310:
  br label %L312
L312:
  br label %L287
L311:
  ; -- condition of arm #6
  %t205 = load {ptr, ptr}, ptr %text_s12056
  %t206 = getelementptr [6 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t206, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr @.bnd6, 1
  %a.bounds.209 = extractvalue {ptr, ptr} %t205, 1
  %a1.first.addr.210 = getelementptr inbounds i32, ptr %a.bounds.209, i32 0
  %a1.first.211 = load i32, ptr %a1.first.addr.210
  %a1.last.addr.212 = getelementptr inbounds i32, ptr %a.bounds.209, i32 1
  %a1.last.213 = load i32, ptr %a1.last.addr.212
  %t214 = sext i32 %a1.first.211 to i64
  %t215 = sext i32 %a1.last.213 to i64
  %t216 = sub i64 %t215, %t214
  %t217 = add i64 %t216, 1
  %t218 = icmp sgt i64 %t214, %t215
  %t219 = select i1 %t218, i64 0, i64 %t217
  %a.bounds.220 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = sext i32 %a1.first.222 to i64
  %t226 = sext i32 %a1.last.224 to i64
  %t227 = sub i64 %t226, %t225
  %t228 = add i64 %t227, 1
  %t229 = icmp sgt i64 %t225, %t226
  %t230 = select i1 %t229, i64 0, i64 %t228
  %t231 = icmp eq i64 %t219, %t230
  %a.data.232 = extractvalue {ptr, ptr} %t205, 0
  %a.data.233 = extractvalue {ptr, ptr} %fat.208, 0
  %t234 = icmp eq i64 %t219, 0
  %t235 = icmp eq i64 %t230, 0
  %t236 = and i1 %t234, %t235
  store i1 %t231, ptr %t237
  br i1 %t231, label %L313, label %L314
L313:
  %t238 = call i32 @memcmp (ptr %a.data.232, ptr %a.data.233, i64 %t219)
  %t239 = icmp eq i32 %t238, 0
  store i1 %t239, ptr %t237
  br label %L314
L314:
  %t240 = load i1, ptr %t237
  %t241 = or i1 %t236, %t240
  %t242 = zext i1 %t241 to i8
  %t243 = icmp ne i8 %t242, 0
  br i1 %t243, label %L315, label %L316  ; IF expression condition
L315:
  br label %L317
L317:
  br label %L287
L316:
  ; -- condition of arm #7
  %t245 = load {ptr, ptr}, ptr %text_s12056
  %t246 = getelementptr [7 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %t246, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr @.bnd7, 1
  %a.bounds.249 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = sext i32 %a1.first.251 to i64
  %t255 = sext i32 %a1.last.253 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %a.bounds.260 = extractvalue {ptr, ptr} %fat.248, 1
  %a1.first.addr.261 = getelementptr inbounds i32, ptr %a.bounds.260, i32 0
  %a1.first.262 = load i32, ptr %a1.first.addr.261
  %a1.last.addr.263 = getelementptr inbounds i32, ptr %a.bounds.260, i32 1
  %a1.last.264 = load i32, ptr %a1.last.addr.263
  %t265 = sext i32 %a1.first.262 to i64
  %t266 = sext i32 %a1.last.264 to i64
  %t267 = sub i64 %t266, %t265
  %t268 = add i64 %t267, 1
  %t269 = icmp sgt i64 %t265, %t266
  %t270 = select i1 %t269, i64 0, i64 %t268
  %t271 = icmp eq i64 %t259, %t270
  %a.data.272 = extractvalue {ptr, ptr} %t245, 0
  %a.data.273 = extractvalue {ptr, ptr} %fat.248, 0
  %t274 = icmp eq i64 %t259, 0
  %t275 = icmp eq i64 %t270, 0
  %t276 = and i1 %t274, %t275
  store i1 %t271, ptr %t277
  br i1 %t271, label %L318, label %L319
L318:
  %t278 = call i32 @memcmp (ptr %a.data.272, ptr %a.data.273, i64 %t259)
  %t279 = icmp eq i32 %t278, 0
  store i1 %t279, ptr %t277
  br label %L319
L319:
  %t280 = load i1, ptr %t277
  %t281 = or i1 %t276, %t280
  %t282 = zext i1 %t281 to i8
  %t283 = icmp ne i8 %t282, 0
  br i1 %t283, label %L320, label %L321  ; IF expression condition
L320:
  br label %L322
L322:
  br label %L287
L321:
  br label %L323
L323:
  br label %L287
L287:
  %t286 = phi i8 [ 0, %L292 ], [ 1, %L297 ], [ 2, %L302 ], [ 3, %L307 ], [ 4, %L312 ], [ 5, %L317 ], [ 6, %L322 ], [ 7, %L323 ]
  ret i8 %t286
}


; ============================================================
; FUNCTION Invalid
  ; [sparrow-http-parser.adb:105:4]
; ============================================================
define ptr @sparrow__http__parser__invalid_s4239908480(i16 %p0) inlinehint {
entry:
  %status_s12058 = alloca i16
  store i16 %p0, ptr %status_s12058
  ; [sparrow-http-parser.adb:105:67]
  ; RETURN from Invalid
  %t5 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  store i8 2, ptr %t6
  %t8 = getelementptr i8, ptr %t5, i64 1  ; field
  %t9 = load i16, ptr %status_s12058, !range !11
  store i16 %t9, ptr %t8
  ret ptr %t5
}


; ============================================================
; FUNCTION Parse_Head
  ; [sparrow-http-parser.adb:111:4]
; ============================================================
define ptr @sparrow__http__parser__parse_head_s3343478225({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(16) %p1) {
entry:
  %request_s12059 = alloca {ptr, ptr}
  %head_end_s12061 = alloca i32
  %line_end_s12062 = alloca i32
  %first_space_s12063 = alloca i32
  %second_space_s12064 = alloca i32
  %question_s12065 = alloca i32
  %query_s12066 = alloca [8 x i8], align 8  ; record type
  %line_first_s12067 = alloca i32
  %http_1_0_s12068 = alloca i8, align 4
  %has_host_s12069 = alloca i8, align 4
  %has_length_s12070 = alloca i8, align 4
  %wants_alive_s12071 = alloca i8, align 4
  %result_s12072 = alloca [1065 x i8], align 8  ; record type
  %t52 = alloca i8
  %t103 = alloca i64  ; element index
  %search_last_s12073 = alloca i32
  %position_s12074 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t359 = alloca i1  ; whether the elements agree
  %position_s12075 = alloca i32  ; loop parameter
  %ss.mark.422 = alloca { ptr, i64, i64 }
  %a.bounds.slot.626 = alloca [2 x i32]  ; bounds for 1 dims
  %t662 = alloca i1  ; whether the elements agree
  %a.bounds.slot.699 = alloca [2 x i32]  ; bounds for 1 dims
  %t735 = alloca i1  ; whether the elements agree
  %a.bounds.slot.775 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.813 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.885 = alloca [2 x i32]  ; bounds for 1 dims
  %t921 = alloca i1  ; whether the elements agree
  %a.bounds.slot.955 = alloca [2 x i32]  ; bounds for 1 dims
  %t991 = alloca i1  ; whether the elements agree
  %t1037 = alloca [8 x i8]  ; record aggregate
  %t1052 = alloca [1065 x i8]  ; record aggregate
  %a.bounds.slot.1086 = alloca [2 x i32]  ; bounds for 1 dims
  %t1124 = alloca i32
  %t1130 = alloca [16 x i8]  ; record aggregate
  %ss.mark.1237 = alloca { ptr, i64, i64 }
  %ss.mark.1247 = alloca { ptr, i64, i64 }
  %ss.mark.1249 = alloca { ptr, i64, i64 }
  %next_line_end_s12076 = alloca i32
  %colon_s12077 = alloca i32
  %value_first_s12078 = alloca i32
  %value_last_s12079 = alloca i32
  %a.bounds.slot.1306 = alloca [2 x i32]  ; bounds for 1 dims
  %t1384 = alloca i1  ; membership choices
  %t1443 = alloca i1  ; membership choices
  %ss.mark.1472 = alloca { ptr, i64, i64 }
  %a.bounds.slot.1494 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1531 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.1541 = alloca { ptr, i64, i64 }
  %field_s12080 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot.1564 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1676 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1706 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1766 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1807 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1837 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.1874 = alloca [2 x i32]  ; bounds for 1 dims
  %t1928 = alloca [16 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %request_s12059
  %within_limits_s12060 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-parser.adb:112:7]
  ; VAR Head_End : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %head_end_s12061
  ; [sparrow-http-parser.adb:113:7]
  ; VAR Line_End : i32
  ; [sparrow-http-parser.adb:114:7]
  ; VAR First_Space : i32
  ; [sparrow-http-parser.adb:115:7]
  ; VAR Second_Space : i32
  ; [sparrow-http-parser.adb:116:7]
  ; VAR Question : i32
  ; [sparrow-http-parser.adb:117:7]
  ; VAR Query : ptr
  %t7 = getelementptr i8, ptr %query_s12066, i64 0  ; field
  %t8 = add i32 0, 1
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L329, label %L328, !prof !1
L328:
  br label %L330
L330:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L329:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %query_s12066, i64 4  ; field
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L332, label %L331, !prof !1
L331:
  br label %L330  ; bound check
L332:
  store i32 %t16, ptr %t15
  ; [sparrow-http-parser.adb:118:7]
  ; VAR Line_First : i32
  ; [sparrow-http-parser.adb:119:7]
  ; VAR Http_1_0 : i8
  ; [sparrow-http-parser.adb:120:7]
  ; VAR Has_Host : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_host_s12069
  ; [sparrow-http-parser.adb:121:7]
  ; VAR Has_Length : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_length_s12070
  ; [sparrow-http-parser.adb:122:7]
  ; VAR Wants_Alive : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %wants_alive_s12071
  ; [sparrow-http-parser.adb:123:7]
  ; VAR Result : ptr
  %t25 = getelementptr i8, ptr %result_s12072, i64 0
  call void @llvm.memset.p0.i64(ptr %t25, i8 0, i64 1065, i1 false)  ; cleared
  %t26 = getelementptr i8, ptr %result_s12072, i64 0
  %t30 = sext i8 0 to i32
  %t31 = icmp sge i32 %t30, 0
  %t32 = icmp sle i32 %t30, 2
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L334, label %L333, !prof !1
L333:
  br label %L330  ; bound check
L334:
  %t34 = getelementptr i8, ptr %t26, i64 0  ; field
  store i8 0, ptr %t34  ; .Outcome
  %t37 = icmp sgt i8 1, 64
  br i1 %t37, label %L335, label %L336
L336:
  %t40 = sext i8 1 to i32
  %t41 = icmp sge i32 %t40, 1
  %t42 = icmp sle i32 %t40, 64
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L338, label %L337, !prof !1
L337:
  br label %L330  ; bound check
L338:
  %t46 = sext i8 64 to i32
  %t47 = icmp sge i32 %t46, 1
  %t48 = icmp sle i32 %t46, 64
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L340, label %L339, !prof !1
L339:
  br label %L330  ; bound check
L340:
  br label %L335
L335:
  %t50 = getelementptr i8, ptr %t26, i64 0  ; field
  %t51 = load i8, ptr %t50  ; .Outcome
  store i8 %t51, ptr %t52
  %t53 = getelementptr i8, ptr %t26, i64 0  ; Outcome disc bind
  %t54 = getelementptr i8, ptr %t26, i64 2  ; Verb_Text
  %t55 = add i32 0, 1
  %t58 = icmp sge i32 %t55, 1
  %t59 = icmp sle i32 %t55, 2147483647
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L342, label %L341, !prof !1
L341:
  br label %L330  ; bound check
L342:
  %t61 = getelementptr i8, ptr %t54, i64 0  ; First default
  store i32 %t55, ptr %t61
  %t62 = add i32 0, 0
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L344, label %L343, !prof !1
L343:
  br label %L330  ; bound check
L344:
  %t68 = getelementptr i8, ptr %t54, i64 4  ; Last default
  store i32 %t62, ptr %t68
  %t69 = getelementptr i8, ptr %t26, i64 10  ; Path
  %t70 = add i32 0, 1
  %t73 = icmp sge i32 %t70, 1
  %t74 = icmp sle i32 %t70, 2147483647
  %t75 = and i1 %t73, %t74
  br i1 %t75, label %L346, label %L345, !prof !1
L345:
  br label %L330  ; bound check
L346:
  %t76 = getelementptr i8, ptr %t69, i64 0  ; First default
  store i32 %t70, ptr %t76
  %t77 = add i32 0, 0
  %t80 = icmp sge i32 %t77, 0
  %t81 = icmp sle i32 %t77, 2147483647
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L348, label %L347, !prof !1
L347:
  br label %L330  ; bound check
L348:
  %t83 = getelementptr i8, ptr %t69, i64 4  ; Last default
  store i32 %t77, ptr %t83
  %t84 = getelementptr i8, ptr %t26, i64 18  ; Query
  %t85 = add i32 0, 1
  %t88 = icmp sge i32 %t85, 1
  %t89 = icmp sle i32 %t85, 2147483647
  %t90 = and i1 %t88, %t89
  br i1 %t90, label %L350, label %L349, !prof !1
L349:
  br label %L330  ; bound check
L350:
  %t91 = getelementptr i8, ptr %t84, i64 0  ; First default
  store i32 %t85, ptr %t91
  %t92 = add i32 0, 0
  %t95 = icmp sge i32 %t92, 0
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L352, label %L351, !prof !1
L351:
  br label %L330  ; bound check
L352:
  %t98 = getelementptr i8, ptr %t84, i64 4  ; Last default
  store i32 %t92, ptr %t98
  %t101 = getelementptr i8, ptr %t26, i64 26  ; Headers
  %t105 = icmp uge i64 0, 64
  br i1 %t105, label %L356, label %L353, !prof !5  ; -> loop.exit / loop.init
L353:
  store i64 0, ptr %t103
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L354
L354:
  %t107 = load i64, ptr %t103
  %t108 = mul i64 %t107, 16
  %t109 = getelementptr i8, ptr %t101, i64 %t108
  %t110 = getelementptr i8, ptr %t109, i64 0  ; Name
  %t111 = add i32 0, 1
  %t114 = icmp sge i32 %t111, 1
  %t115 = icmp sle i32 %t111, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L358, label %L357, !prof !1
L357:
  br label %L330  ; bound check
L358:
  %t117 = getelementptr i8, ptr %t110, i64 0  ; First default
  store i32 %t111, ptr %t117
  %t118 = add i32 0, 0
  %t121 = icmp sge i32 %t118, 0
  %t122 = icmp sle i32 %t118, 2147483647
  %t123 = and i1 %t121, %t122
  br i1 %t123, label %L360, label %L359, !prof !1
L359:
  br label %L330  ; bound check
L360:
  %t124 = getelementptr i8, ptr %t110, i64 4  ; Last default
  store i32 %t118, ptr %t124
  %t125 = getelementptr i8, ptr %t109, i64 8  ; Value
  %t126 = add i32 0, 1
  %t129 = icmp sge i32 %t126, 1
  %t130 = icmp sle i32 %t126, 2147483647
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L362, label %L361, !prof !1
L361:
  br label %L330  ; bound check
L362:
  %t132 = getelementptr i8, ptr %t125, i64 0  ; First default
  store i32 %t126, ptr %t132
  %t133 = add i32 0, 0
  %t136 = icmp sge i32 %t133, 0
  %t137 = icmp sle i32 %t133, 2147483647
  %t138 = and i1 %t136, %t137
  br i1 %t138, label %L364, label %L363, !prof !1
L363:
  br label %L330  ; bound check
L364:
  %t139 = getelementptr i8, ptr %t125, i64 4  ; Last default
  store i32 %t133, ptr %t139
  br label %L355
L355:
  %t140 = add nuw i64 %t107, 1
  store i64 %t140, ptr %t103
  %t141 = icmp ult i64 %t140, 64
  br i1 %t141, label %L354, label %L356
L356:
  %t142 = getelementptr i8, ptr %t26, i64 0  ; field
  %t143 = load i8, ptr %t142  ; .Outcome
  %t146 = icmp sgt i8 1, 64
  br i1 %t146, label %L365, label %L366
L366:
  %t149 = sext i8 1 to i32
  %t150 = icmp sge i32 %t149, 1
  %t151 = icmp sle i32 %t149, 64
  %t152 = and i1 %t150, %t151
  br i1 %t152, label %L368, label %L367, !prof !1
L367:
  br label %L330  ; bound check
L368:
  %t155 = sext i8 64 to i32
  %t156 = icmp sge i32 %t155, 1
  %t157 = icmp sle i32 %t155, 64
  %t158 = and i1 %t156, %t157
  br i1 %t158, label %L370, label %L369, !prof !1
L369:
  br label %L330  ; bound check
L370:
  br label %L365
L365:
  ; [sparrow-http-parser.adb:124:7]
  ; CONST Search_Last : i32
  ; [sparrow-http-parser.adb:125:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t160 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t166 = sext i32 %a1.first to i64
  %t167 = sext i32 %a1.last to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %t173 = getelementptr i8, ptr %within_limits_s12060, i64 0  ; field
  %t174 = load i32, ptr %t173  ; .Max_Head_Length
  %t176 = sext i32 %t174 to i64
  %t175 = icmp sgt i64 %t171, %t176
  %t177 = zext i1 %t175 to i8
  %t178 = icmp ne i8 %t177, 0
  br i1 %t178, label %L372, label %L373  ; IF expression condition
L372:
  %t180 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.181 = extractvalue {ptr, ptr} %t180, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %t185 = getelementptr i8, ptr %within_limits_s12060, i64 0  ; field
  %t186 = load i32, ptr %t185  ; .Max_Head_Length
  %t188 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.183, i32 %t186)
  %t189 = extractvalue {i32, i1} %t188, 0
  %t190 = extractvalue {i32, i1} %t188, 1
  br i1 %t190, label %L374, label %L375, !prof !0
L374:
  br label %L330  ; arithmetic overflow
L375:
  %t191 = add i32 0, 1
  %t193 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t189, i32 %t191)
  %t194 = extractvalue {i32, i1} %t193, 0
  %t195 = extractvalue {i32, i1} %t193, 1
  br i1 %t195, label %L376, label %L377, !prof !0
L376:
  br label %L330  ; arithmetic overflow
L377:
  br label %L378
L378:
  br label %L371
L373:
  %t197 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.198 = extractvalue {ptr, ptr} %t197, 1
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  br label %L379
L379:
  br label %L371
L371:
  %t201 = phi i32 [ %t194, %L378 ], [ %a1.last.200, %L379 ]
  store i32 %t201, ptr %search_last_s12073
  ; [sparrow-http-parser.adb:128:7]
  ; IF statement
  ; -- evaluate condition
  %t203 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.204 = extractvalue {ptr, ptr} %t203, 1
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.204, i32 0
  %a1.first.206 = load i32, ptr %a1.first.addr.205
  %a1.last.addr.207 = getelementptr inbounds i32, ptr %a.bounds.204, i32 1
  %a1.last.208 = load i32, ptr %a1.last.addr.207
  %t209 = sext i32 %a1.first.206 to i64
  %t210 = sext i32 %a1.last.208 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = add i32 0, 4
  %t217 = sext i32 %t215 to i64
  %t216 = icmp sge i64 %t214, %t217
  %t218 = zext i1 %t216 to i8
  %t219 = icmp ne i8 %t218, 0
  br label %Landthen_check383
Landthen_check383:
  br i1 %t219, label %Landthen_right381, label %Landthen_done382
Landthen_right381:
  %t220 = load i32, ptr %search_last_s12073
  %t222 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.223 = extractvalue {ptr, ptr} %t222, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %t226 = add i32 0, 3
  %t228 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.225, i32 %t226)
  %t229 = extractvalue {i32, i1} %t228, 0
  %t230 = extractvalue {i32, i1} %t228, 1
  br i1 %t230, label %L384, label %L385, !prof !0
L384:
  br label %L330  ; arithmetic overflow
L385:
  %t231 = icmp sge i32 %t220, %t229
  %t232 = zext i1 %t231 to i8
  %t233 = icmp ne i8 %t232, 0
  br label %Landthen_merge386
Landthen_merge386:
  br label %Landthen_done382
Landthen_done382:
  %t234 = phi i1 [ false, %Landthen_check383 ], [ %t233, %Landthen_merge386 ]
  %t235 = zext i1 %t234 to i8
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L387, label %L388  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L387:
  ; [sparrow-http-parser.adb:129:10]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t238 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.239 = extractvalue {ptr, ptr} %t238, 1
  %a1.first.addr.240 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.241 = load i32, ptr %a1.first.addr.240
  %t242 = load i32, ptr %search_last_s12073
  %t243 = add i32 0, 3
  %t245 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t242, i32 %t243)
  %t246 = extractvalue {i32, i1} %t245, 0
  %t247 = extractvalue {i32, i1} %t245, 1
  br i1 %t247, label %L389, label %L390, !prof !0
L389:
  br label %L330  ; arithmetic overflow
L390:
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.241, %t246
  br i1 %Position.range.null, label %L394, label %L391, !prof !5  ; -> loop.exit / loop.init
L391:
  store i32 %a1.first.241, ptr %position_s12074
  %iteration.mark.249 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L392
L392:
  %t250 = load i32, ptr %position_s12074
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-parser.adb:130:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Request (symbol)
  %t253 = load {ptr, ptr}, ptr %request_s12059
  %a.data = extractvalue {ptr, ptr} %t253, 0
  %a.bounds.255 = extractvalue {ptr, ptr} %t253, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %t260 = load i32, ptr %position_s12074, !range !9
  %t261 = load i32, ptr %position_s12074, !range !9
  %t262 = add i32 0, 3
  %t264 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t261, i32 %t262)
  %t265 = extractvalue {i32, i1} %t264, 0
  %t266 = extractvalue {i32, i1} %t264, 1
  br i1 %t266, label %L396, label %L397, !prof !0
L396:
  br label %L330  ; arithmetic overflow
L397:
  %t267 = icmp slt i32 %t260, %a1.first.257
  %t268 = icmp sgt i32 %t260, %a1.last.259
  %t269 = or i1 %t267, %t268
  %t270 = icmp slt i32 %t265, %a1.first.257
  %t271 = or i1 %t269, %t270
  %t272 = icmp sgt i32 %t265, %a1.last.259
  %t273 = or i1 %t271, %t272
  %t274 = icmp sle i32 %t260, %t265
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L398, label %L399, !prof !0
L398:
  br label %L330  ; slice bound outside array
L399:
  %t276 = sub i32 %t260, %a1.first.257
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t276  ; &A (slice'FIRST)
  %a1.first.addr.279 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t260, ptr %a1.first.addr.279
  %a1.last.addr.280 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t265, ptr %a1.last.addr.280
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t283 = load {ptr, ptr}, ptr @sparrow__http__crlf
  %t284 = load {ptr, ptr}, ptr @sparrow__http__crlf
  %a.bounds.285 = extractvalue {ptr, ptr} %t283, 1
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.285, i32 0
  %a1.first.287 = load i32, ptr %a1.first.addr.286
  %a1.last.addr.288 = getelementptr inbounds i32, ptr %a.bounds.285, i32 1
  %a1.last.289 = load i32, ptr %a1.last.addr.288
  %a.data.290 = extractvalue {ptr, ptr} %t283, 0
  %a.bounds.291 = extractvalue {ptr, ptr} %t284, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  %a.data.296 = extractvalue {ptr, ptr} %t284, 0
  %t297 = sext i32 %a1.first.287 to i64
  %t298 = sext i32 %a1.last.289 to i64
  %t299 = sub i64 %t298, %t297
  %t300 = add i64 %t299, 1
  %t301 = icmp sgt i64 %t297, %t298
  %t302 = select i1 %t301, i64 0, i64 %t300
  %t303 = sext i32 %a1.first.293 to i64
  %t304 = sext i32 %a1.last.295 to i64
  %t305 = sub i64 %t304, %t303
  %t306 = add i64 %t305, 1
  %t307 = icmp sgt i64 %t303, %t304
  %t308 = select i1 %t307, i64 0, i64 %t306
  %t309 = add i64 %t302, %t308
  %t310 = icmp eq i64 %t302, 0
  %t311 = select i1 %t310, i32 %a1.first.293, i32 %a1.first.287  ; result low (null-left → right's low)
  %t312 = sext i32 %t311 to i64
  %t313 = add i64 %t312, %t309
  %t314 = sub i64 %t313, 1  ; low + total_len - 1
  %t315 = sext i32 %a1.last.295 to i64
  %t316 = select i1 %t310, i64 %t315, i64 %t314  ; result high (null-left → right's high)
  %t317 = icmp ne i64 %t309, 0
  %t319 = sext i32 2147483647 to i64
  %t320 = icmp sgt i64 %t316, %t319
  %t321 = and i1 %t320, %t317  ; upper-bound check (non-null result)
  br i1 %t321, label %L400, label %L401, !prof !0
L400:
  br label %L330  ; catenation result upper bound exceeds index subtype
L401:
  %a.block.bytes = add i64 %t309, 8  ; bounds and elements together
  %a.bounds.323 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.324 = getelementptr i8, ptr %a.bounds.323, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.324, ptr %a.data.290, i64 %t302, i1 false)
  %t325 = getelementptr i8, ptr %a.data.324, i64 %t302
  call void @llvm.memcpy.p0.p0.i64(ptr %t325, ptr %a.data.296, i64 %t308, i1 false)
  %t326 = trunc i64 %t316 to i32
  %a1.first.addr.327 = getelementptr inbounds i32, ptr %a.bounds.323, i32 0
  store i32 %t311, ptr %a1.first.addr.327
  %a1.last.addr.328 = getelementptr inbounds i32, ptr %a.bounds.323, i32 1
  store i32 %t326, ptr %a1.last.addr.328
  %fat.data.329 = insertvalue {ptr, ptr} undef, ptr %a.data.324, 0
  %fat.330 = insertvalue {ptr, ptr} %fat.data.329, ptr %a.bounds.323, 1
  %a.bounds.331 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.332 = getelementptr inbounds i32, ptr %a.bounds.331, i32 0
  %a1.first.333 = load i32, ptr %a1.first.addr.332
  %a1.last.addr.334 = getelementptr inbounds i32, ptr %a.bounds.331, i32 1
  %a1.last.335 = load i32, ptr %a1.last.addr.334
  %t336 = sext i32 %a1.first.333 to i64
  %t337 = sext i32 %a1.last.335 to i64
  %t338 = sub i64 %t337, %t336
  %t339 = add i64 %t338, 1
  %t340 = icmp sgt i64 %t336, %t337
  %t341 = select i1 %t340, i64 0, i64 %t339
  %a.bounds.342 = extractvalue {ptr, ptr} %fat.330, 1
  %a1.first.addr.343 = getelementptr inbounds i32, ptr %a.bounds.342, i32 0
  %a1.first.344 = load i32, ptr %a1.first.addr.343
  %a1.last.addr.345 = getelementptr inbounds i32, ptr %a.bounds.342, i32 1
  %a1.last.346 = load i32, ptr %a1.last.addr.345
  %t347 = sext i32 %a1.first.344 to i64
  %t348 = sext i32 %a1.last.346 to i64
  %t349 = sub i64 %t348, %t347
  %t350 = add i64 %t349, 1
  %t351 = icmp sgt i64 %t347, %t348
  %t352 = select i1 %t351, i64 0, i64 %t350
  %t353 = icmp eq i64 %t341, %t352
  %a.data.354 = extractvalue {ptr, ptr} %fat, 0
  %a.data.355 = extractvalue {ptr, ptr} %fat.330, 0
  %t356 = icmp eq i64 %t341, 0
  %t357 = icmp eq i64 %t352, 0
  %t358 = and i1 %t356, %t357
  store i1 %t353, ptr %t359
  br i1 %t353, label %L402, label %L403
L402:
  %t360 = call i32 @memcmp (ptr %a.data.354, ptr %a.data.355, i64 %t341)
  %t361 = icmp eq i32 %t360, 0
  store i1 %t361, ptr %t359
  br label %L403
L403:
  %t362 = load i1, ptr %t359
  %t363 = or i1 %t358, %t362
  %t364 = zext i1 %t363 to i8
  %t365 = icmp ne i8 %t364, 0
  br i1 %t365, label %L404, label %L405  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L404:
  ; [sparrow-http-parser.adb:131:16]
  ; ASSIGN Head_End :=
  %t366 = load i32, ptr %position_s12074, !range !9
  %t367 = add i32 0, 3
  %t369 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t366, i32 %t367)
  %t370 = extractvalue {i32, i1} %t369, 0
  %t371 = extractvalue {i32, i1} %t369, 1
  br i1 %t371, label %L406, label %L407, !prof !0
L406:
  br label %L330  ; arithmetic overflow
L407:
  %t375 = icmp sge i32 %t370, 0
  %t376 = icmp sle i32 %t370, 2147483647
  %t377 = and i1 %t375, %t376
  br i1 %t377, label %L409, label %L408, !prof !1
L408:
  br label %L330  ; bound check
L409:
  store i32 %t370, ptr %head_end_s12061  ; assignment
  ; [sparrow-http-parser.adb:132:16]
  ; EXIT (innermost loop)
  br label %L394  ; unconditional exit
L405:
  br label %L395
  ; -- END IF
L395:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L393
L393:
  %Position.at.last = icmp eq i32 %t250, %t246
  br i1 %Position.at.last, label %L394, label %L410  ; -> loop.exit / loop.inc
L410:
  %t380 = add nsw i32 %t250, 1
  store i32 %t380, ptr %position_s12074
  br label %L392
L394:
  br label %L380
L388:
  br label %L380
  ; -- END IF
L380:
  ; [sparrow-http-parser.adb:137:7]
  ; IF statement
  ; -- evaluate condition
  %t381 = load i32, ptr %head_end_s12061, !range !8
  %t382 = add i32 0, 0
  %t383 = icmp eq i32 %t381, %t382
  %t384 = zext i1 %t383 to i8
  %t385 = icmp ne i8 %t384, 0
  br i1 %t385, label %L412, label %L413  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L412:
  ; [sparrow-http-parser.adb:138:10]
  ; RETURN from Parse_Head
  %t386 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; [sparrow-http-parser.adb:138:18]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t388 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.389 = extractvalue {ptr, ptr} %t388, 1
  %a1.first.addr.390 = getelementptr inbounds i32, ptr %a.bounds.389, i32 0
  %a1.first.391 = load i32, ptr %a1.first.addr.390
  %a1.last.addr.392 = getelementptr inbounds i32, ptr %a.bounds.389, i32 1
  %a1.last.393 = load i32, ptr %a1.last.addr.392
  %t394 = sext i32 %a1.first.391 to i64
  %t395 = sext i32 %a1.last.393 to i64
  %t396 = sub i64 %t395, %t394
  %t397 = add i64 %t396, 1
  %t398 = icmp sgt i64 %t394, %t395
  %t399 = select i1 %t398, i64 0, i64 %t397
  %t401 = getelementptr i8, ptr %within_limits_s12060, i64 0  ; field
  %t402 = load i32, ptr %t401  ; .Max_Head_Length
  %t404 = sext i32 %t402 to i64
  %t403 = icmp sge i64 %t399, %t404
  %t405 = zext i1 %t403 to i8
  %t406 = icmp ne i8 %t405, 0
  br i1 %t406, label %L415, label %L416  ; IF expression condition
L415:
  ; apply Invalid (function)
  %t408 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 431)
  call void @llvm.memmove.p0.p0.i64(ptr %t386, ptr %t408, i64 1065, i1 false)
  br label %L417
L417:
  br label %L414
L416:
  %t410 = getelementptr i8, ptr %t386, i64 0  ; field
  store i8 1, ptr %t410
  br label %L418
L418:
  br label %L414
L414:
  %t412 = phi ptr [ %t386, %L417 ], [ %t386, %L418 ]
  ret ptr %t386
L413:
  br label %L411
  ; -- END IF
L411:
  ; [sparrow-http-parser.adb:143:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t414 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.415 = extractvalue {ptr, ptr} %t414, 1
  %a1.first.addr.416 = getelementptr inbounds i32, ptr %a.bounds.415, i32 0
  %a1.first.417 = load i32, ptr %a1.first.addr.416
  %t418 = load i32, ptr %head_end_s12061, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null.419 = icmp sgt i32 %a1.first.417, %t418
  br i1 %Position.range.null.419, label %L422, label %L419, !prof !5  ; -> loop.exit / loop.init
L419:
  store i32 %a1.first.417, ptr %position_s12075
  %iteration.mark.420 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L420
L420:
  %t421 = load i32, ptr %position_s12075
  %ss.mark.entry.423 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.423, ptr %ss.mark.422
  ; [sparrow-http-parser.adb:144:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Request (symbol)
  %t424 = load {ptr, ptr}, ptr %request_s12059
  %a.data.425 = extractvalue {ptr, ptr} %t424, 0
  %a.bounds.426 = extractvalue {ptr, ptr} %t424, 1
  %a1.first.addr.427 = getelementptr inbounds i32, ptr %a.bounds.426, i32 0
  %a1.first.428 = load i32, ptr %a1.first.addr.427
  %a1.last.addr.429 = getelementptr inbounds i32, ptr %a.bounds.426, i32 1
  %a1.last.430 = load i32, ptr %a1.last.addr.429
  %t431 = load i32, ptr %position_s12075, !range !9
  %a.last = sext i32 %t431 to i64
  %t433 = sext i32 %a1.first.428 to i64
  %t434 = sext i32 %a1.last.430 to i64
  %index.offset = sub i64 %a.last, %t433  ; index - first
  %t436 = sub i64 %t434, %t433
  %t437 = add i64 %t436, 1
  %t438 = icmp slt i64 %t437, 1
  %index.room = select i1 %t438, i64 0, i64 %t437  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L424, label %L425, !prof !0
L424:
  br label %L330  ; index check failed
L425:
  %t441 = sext i32 %t431 to i64
  %t442 = sext i32 %a1.first.428 to i64
  %elt.offset = sub nsw i64 %t441, %t442  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.425, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t447 = icmp eq i8 %a.elt, 10
  %t448 = zext i1 %t447 to i8
  %t449 = icmp ne i8 %t448, 0
  br label %Landthen_check428
Landthen_check428:
  br i1 %t449, label %Landthen_right426, label %Landthen_done427
Landthen_right426:
  %t450 = load i32, ptr %position_s12075, !range !9
  %t452 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.453 = extractvalue {ptr, ptr} %t452, 1
  %a1.first.addr.454 = getelementptr inbounds i32, ptr %a.bounds.453, i32 0
  %a1.first.455 = load i32, ptr %a1.first.addr.454
  %t456 = icmp eq i32 %t450, %a1.first.455
  %t457 = zext i1 %t456 to i8
  %t458 = icmp ne i8 %t457, 0
  br label %Lorelse_check431
Lorelse_check431:
  br i1 %t458, label %Lorelse_done430, label %Lorelse_right429
Lorelse_right429:
  ; apply Request (symbol)
  %t459 = load {ptr, ptr}, ptr %request_s12059
  %a.data.460 = extractvalue {ptr, ptr} %t459, 0
  %a.bounds.461 = extractvalue {ptr, ptr} %t459, 1
  %a1.first.addr.462 = getelementptr inbounds i32, ptr %a.bounds.461, i32 0
  %a1.first.463 = load i32, ptr %a1.first.addr.462
  %a1.last.addr.464 = getelementptr inbounds i32, ptr %a.bounds.461, i32 1
  %a1.last.465 = load i32, ptr %a1.last.addr.464
  %t466 = load i32, ptr %position_s12075, !range !9
  %t467 = add i32 0, 1
  %t469 = sub nsw i32 %t466, %t467  ; wrapping here is erroneous or impossible
  %a.last.470 = sext i32 %t469 to i64
  %t471 = sext i32 %a1.first.463 to i64
  %t472 = sext i32 %a1.last.465 to i64
  %index.offset.473 = sub i64 %a.last.470, %t471  ; index - first
  %t474 = sub i64 %t472, %t471
  %t475 = add i64 %t474, 1
  %t476 = icmp slt i64 %t475, 1
  %index.room.477 = select i1 %t476, i64 0, i64 %t475  ; the elements
  %index.outside.478 = icmp uge i64 %index.offset.473, %index.room.477
  br i1 %index.outside.478, label %L432, label %L433, !prof !0
L432:
  br label %L330  ; index check failed
L433:
  %t479 = sext i32 %t469 to i64
  %t480 = sext i32 %a1.first.463 to i64
  %elt.offset.481 = sub nsw i64 %t479, %t480  ; index - A'FIRST
  %a.elt.addr.482 = getelementptr inbounds i8, ptr %a.data.460, i64 %elt.offset.481  ; &A (I)
  %a.elt.483 = load i8, ptr %a.elt.addr.482  ; A (I)
  %t485 = icmp ne i8 %a.elt.483, 13
  %t486 = zext i1 %t485 to i8
  %t487 = icmp ne i8 %t486, 0
  br label %Lorelse_merge434
Lorelse_merge434:
  br label %Lorelse_done430
Lorelse_done430:
  %t488 = phi i1 [ true, %Lorelse_check431 ], [ %t487, %Lorelse_merge434 ]
  %t489 = zext i1 %t488 to i8
  %t490 = icmp ne i8 %t489, 0
  br label %Landthen_merge435
Landthen_merge435:
  br label %Landthen_done427
Landthen_done427:
  %t491 = phi i1 [ false, %Landthen_check428 ], [ %t490, %Landthen_merge435 ]
  %t492 = zext i1 %t491 to i8
  %t493 = icmp ne i8 %t492, 0
  br i1 %t493, label %L436, label %L437  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L436:
  ; [sparrow-http-parser.adb:147:13]
  ; RETURN from Parse_Head
  %t494 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t496 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t494, ptr %t496, i64 1065, i1 false)  ; record return copy
  ret ptr %t494
L437:
  br label %L423
  ; -- END IF
L423:
  %ss.mark.held.498 = load { ptr, i64, i64 }, ptr %ss.mark.422
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.498)  ; secondary stack master left
  br label %L421
L421:
  %Position.at.last.499 = icmp eq i32 %t421, %t418
  br i1 %Position.at.last.499, label %L422, label %L438  ; -> loop.exit / loop.inc
L438:
  %t500 = add nsw i32 %t421, 1
  store i32 %t500, ptr %position_s12075
  br label %L420
L422:
  ; [sparrow-http-parser.adb:152:7]
  ; ASSIGN Line_End :=
  ; apply Find (function)
  %t501 = load {ptr, ptr}, ptr %request_s12059
  %t505 = zext i8 13 to i32
  %t506 = icmp sge i32 %t505, 0
  %t507 = icmp sle i32 %t505, 255
  %t508 = and i1 %t506, %t507
  br i1 %t508, label %L440, label %L439, !prof !1
L439:
  br label %L330  ; bound check
L440:
  %t510 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.511 = extractvalue {ptr, ptr} %t510, 1
  %a1.first.addr.512 = getelementptr inbounds i32, ptr %a.bounds.511, i32 0
  %a1.first.513 = load i32, ptr %a1.first.addr.512
  %t514 = load i32, ptr %head_end_s12061, !range !8
  %t517 = icmp sge i32 %t514, 1
  %t518 = icmp sle i32 %t514, 2147483647
  %t519 = and i1 %t517, %t518
  br i1 %t519, label %L442, label %L441, !prof !1
L441:
  br label %L330  ; bound check
L442:
  %t520 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t501, i8 13, i32 %a1.first.513, i32 %t514)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t520, ptr %line_end_s12062  ; assignment
  ; [sparrow-http-parser.adb:153:7]
  ; ASSIGN First_Space :=
  ; apply Find (function)
  %t522 = load {ptr, ptr}, ptr %request_s12059
  %t523 = add i8 0, 32
  %t526 = zext i8 %t523 to i32
  %t527 = icmp sge i32 %t526, 0
  %t528 = icmp sle i32 %t526, 255
  %t529 = and i1 %t527, %t528
  br i1 %t529, label %L444, label %L443, !prof !1
L443:
  br label %L330  ; bound check
L444:
  %t531 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.532 = extractvalue {ptr, ptr} %t531, 1
  %a1.first.addr.533 = getelementptr inbounds i32, ptr %a.bounds.532, i32 0
  %a1.first.534 = load i32, ptr %a1.first.addr.533
  %t535 = load i32, ptr %line_end_s12062, !range !9
  %t536 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t522, i8 %t523, i32 %a1.first.534, i32 %t535)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t536, ptr %first_space_s12063  ; assignment
  ; [sparrow-http-parser.adb:154:7]
  ; IF statement
  ; -- evaluate condition
  %t538 = load i32, ptr %first_space_s12063, !range !9
  %t539 = load i32, ptr %line_end_s12062, !range !9
  %t540 = icmp sge i32 %t538, %t539
  %t541 = zext i1 %t540 to i8
  %t542 = icmp ne i8 %t541, 0
  br label %Lorelse_check448
Lorelse_check448:
  br i1 %t542, label %Lorelse_done447, label %Lorelse_right446
Lorelse_right446:
  %t543 = load i32, ptr %first_space_s12063, !range !9
  %t545 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.546 = extractvalue {ptr, ptr} %t545, 1
  %a1.first.addr.547 = getelementptr inbounds i32, ptr %a.bounds.546, i32 0
  %a1.first.548 = load i32, ptr %a1.first.addr.547
  %t549 = icmp eq i32 %t543, %a1.first.548
  %t550 = zext i1 %t549 to i8
  %t551 = icmp ne i8 %t550, 0
  br label %Lorelse_merge449
Lorelse_merge449:
  br label %Lorelse_done447
Lorelse_done447:
  %t552 = phi i1 [ true, %Lorelse_check448 ], [ %t551, %Lorelse_merge449 ]
  %t553 = zext i1 %t552 to i8
  %t554 = icmp ne i8 %t553, 0
  br i1 %t554, label %L450, label %L451  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L450:
  ; [sparrow-http-parser.adb:155:10]
  ; RETURN from Parse_Head
  %t555 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t557 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t555, ptr %t557, i64 1065, i1 false)  ; record return copy
  ret ptr %t555
L451:
  br label %L445
  ; -- END IF
L445:
  ; [sparrow-http-parser.adb:158:7]
  ; ASSIGN Second_Space :=
  ; apply Find (function)
  %t559 = load {ptr, ptr}, ptr %request_s12059
  %t560 = add i8 0, 32
  %t563 = zext i8 %t560 to i32
  %t564 = icmp sge i32 %t563, 0
  %t565 = icmp sle i32 %t563, 255
  %t566 = and i1 %t564, %t565
  br i1 %t566, label %L453, label %L452, !prof !1
L452:
  br label %L330  ; bound check
L453:
  %t567 = load i32, ptr %first_space_s12063, !range !9
  %t568 = add i32 0, 1
  %t570 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t567, i32 %t568)
  %t571 = extractvalue {i32, i1} %t570, 0
  %t572 = extractvalue {i32, i1} %t570, 1
  br i1 %t572, label %L454, label %L455, !prof !0
L454:
  br label %L330  ; arithmetic overflow
L455:
  %t573 = load i32, ptr %line_end_s12062, !range !9
  %t574 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t559, i8 %t560, i32 %t571, i32 %t573)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t574, ptr %second_space_s12064  ; assignment
  ; [sparrow-http-parser.adb:159:7]
  ; IF statement
  ; -- evaluate condition
  %t576 = load i32, ptr %second_space_s12064, !range !9
  %t577 = load i32, ptr %line_end_s12062, !range !9
  %t578 = icmp sge i32 %t576, %t577
  %t579 = zext i1 %t578 to i8
  %t580 = icmp ne i8 %t579, 0
  br label %Lorelse_check459
Lorelse_check459:
  br i1 %t580, label %Lorelse_done458, label %Lorelse_right457
Lorelse_right457:
  %t581 = load i32, ptr %second_space_s12064, !range !9
  %t582 = load i32, ptr %first_space_s12063, !range !9
  %t583 = add i32 0, 1
  %t585 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t582, i32 %t583)
  %t586 = extractvalue {i32, i1} %t585, 0
  %t587 = extractvalue {i32, i1} %t585, 1
  br i1 %t587, label %L460, label %L461, !prof !0
L460:
  br label %L330  ; arithmetic overflow
L461:
  %t588 = icmp eq i32 %t581, %t586
  %t589 = zext i1 %t588 to i8
  %t590 = icmp ne i8 %t589, 0
  br label %Lorelse_merge462
Lorelse_merge462:
  br label %Lorelse_done458
Lorelse_done458:
  %t591 = phi i1 [ true, %Lorelse_check459 ], [ %t590, %Lorelse_merge462 ]
  %t592 = zext i1 %t591 to i8
  %t593 = icmp ne i8 %t592, 0
  br i1 %t593, label %L463, label %L464  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L463:
  ; [sparrow-http-parser.adb:160:10]
  ; RETURN from Parse_Head
  %t594 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t596 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t594, ptr %t596, i64 1065, i1 false)  ; record return copy
  ret ptr %t594
L464:
  br label %L456
  ; -- END IF
L456:
  ; [sparrow-http-parser.adb:164:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Request (symbol)
  %t598 = load {ptr, ptr}, ptr %request_s12059
  %a.data.599 = extractvalue {ptr, ptr} %t598, 0
  %a.bounds.600 = extractvalue {ptr, ptr} %t598, 1
  %a1.first.addr.601 = getelementptr inbounds i32, ptr %a.bounds.600, i32 0
  %a1.first.602 = load i32, ptr %a1.first.addr.601
  %a1.last.addr.603 = getelementptr inbounds i32, ptr %a.bounds.600, i32 1
  %a1.last.604 = load i32, ptr %a1.last.addr.603
  %t605 = load i32, ptr %second_space_s12064, !range !9
  %t606 = add i32 0, 1
  %t608 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t605, i32 %t606)
  %t609 = extractvalue {i32, i1} %t608, 0
  %t610 = extractvalue {i32, i1} %t608, 1
  br i1 %t610, label %L466, label %L467, !prof !0
L466:
  br label %L330  ; arithmetic overflow
L467:
  %t611 = load i32, ptr %line_end_s12062, !range !9
  %t612 = add i32 0, 1
  %t614 = sub nsw i32 %t611, %t612  ; wrapping here is erroneous or impossible
  %t615 = icmp slt i32 %t609, %a1.first.602
  %t616 = icmp sgt i32 %t609, %a1.last.604
  %t617 = or i1 %t615, %t616
  %t618 = icmp slt i32 %t614, %a1.first.602
  %t619 = or i1 %t617, %t618
  %t620 = icmp sgt i32 %t614, %a1.last.604
  %t621 = or i1 %t619, %t620
  %t622 = icmp sle i32 %t609, %t614
  %t623 = and i1 %t621, %t622
  br i1 %t623, label %L468, label %L469, !prof !0
L468:
  br label %L330  ; slice bound outside array
L469:
  %t624 = sub i32 %t609, %a1.first.602
  %slice.data.625 = getelementptr inbounds [1 x i8], ptr %a.data.599, i32 %t624  ; &A (slice'FIRST)
  %a1.first.addr.627 = getelementptr inbounds i32, ptr %a.bounds.slot.626, i32 0
  store i32 %t609, ptr %a1.first.addr.627
  %a1.last.addr.628 = getelementptr inbounds i32, ptr %a.bounds.slot.626, i32 1
  store i32 %t614, ptr %a1.last.addr.628
  %fat.data.629 = insertvalue {ptr, ptr} undef, ptr %slice.data.625, 0
  %fat.630 = insertvalue {ptr, ptr} %fat.data.629, ptr %a.bounds.slot.626, 1
  %t631 = getelementptr [8 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.632 = insertvalue {ptr, ptr} undef, ptr %t631, 0
  %fat.633 = insertvalue {ptr, ptr} %fat.data.632, ptr @.bnd8, 1
  %a.bounds.634 = extractvalue {ptr, ptr} %fat.630, 1
  %a1.first.addr.635 = getelementptr inbounds i32, ptr %a.bounds.634, i32 0
  %a1.first.636 = load i32, ptr %a1.first.addr.635
  %a1.last.addr.637 = getelementptr inbounds i32, ptr %a.bounds.634, i32 1
  %a1.last.638 = load i32, ptr %a1.last.addr.637
  %t639 = sext i32 %a1.first.636 to i64
  %t640 = sext i32 %a1.last.638 to i64
  %t641 = sub i64 %t640, %t639
  %t642 = add i64 %t641, 1
  %t643 = icmp sgt i64 %t639, %t640
  %t644 = select i1 %t643, i64 0, i64 %t642
  %a.bounds.645 = extractvalue {ptr, ptr} %fat.633, 1
  %a1.first.addr.646 = getelementptr inbounds i32, ptr %a.bounds.645, i32 0
  %a1.first.647 = load i32, ptr %a1.first.addr.646
  %a1.last.addr.648 = getelementptr inbounds i32, ptr %a.bounds.645, i32 1
  %a1.last.649 = load i32, ptr %a1.last.addr.648
  %t650 = sext i32 %a1.first.647 to i64
  %t651 = sext i32 %a1.last.649 to i64
  %t652 = sub i64 %t651, %t650
  %t653 = add i64 %t652, 1
  %t654 = icmp sgt i64 %t650, %t651
  %t655 = select i1 %t654, i64 0, i64 %t653
  %t656 = icmp eq i64 %t644, %t655
  %a.data.657 = extractvalue {ptr, ptr} %fat.630, 0
  %a.data.658 = extractvalue {ptr, ptr} %fat.633, 0
  %t659 = icmp eq i64 %t644, 0
  %t660 = icmp eq i64 %t655, 0
  %t661 = and i1 %t659, %t660
  store i1 %t656, ptr %t662
  br i1 %t656, label %L470, label %L471
L470:
  %t663 = call i32 @memcmp (ptr %a.data.657, ptr %a.data.658, i64 %t644)
  %t664 = icmp eq i32 %t663, 0
  store i1 %t664, ptr %t662
  br label %L471
L471:
  %t665 = load i1, ptr %t662
  %t666 = or i1 %t661, %t665
  %t667 = zext i1 %t666 to i8
  %t668 = icmp ne i8 %t667, 0
  br i1 %t668, label %L472, label %L473  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L472:
  ; [sparrow-http-parser.adb:165:10]
  ; ASSIGN Http_1_0 :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %http_1_0_s12068  ; assignment
  br label %L465

  ; -- ELSIF #1
  ; [sparrow-http-parser.adb:166:7]
L473:
  ; apply Request (symbol)
  %t671 = load {ptr, ptr}, ptr %request_s12059
  %a.data.672 = extractvalue {ptr, ptr} %t671, 0
  %a.bounds.673 = extractvalue {ptr, ptr} %t671, 1
  %a1.first.addr.674 = getelementptr inbounds i32, ptr %a.bounds.673, i32 0
  %a1.first.675 = load i32, ptr %a1.first.addr.674
  %a1.last.addr.676 = getelementptr inbounds i32, ptr %a.bounds.673, i32 1
  %a1.last.677 = load i32, ptr %a1.last.addr.676
  %t678 = load i32, ptr %second_space_s12064, !range !9
  %t679 = add i32 0, 1
  %t681 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t678, i32 %t679)
  %t682 = extractvalue {i32, i1} %t681, 0
  %t683 = extractvalue {i32, i1} %t681, 1
  br i1 %t683, label %L474, label %L475, !prof !0
L474:
  br label %L330  ; arithmetic overflow
L475:
  %t684 = load i32, ptr %line_end_s12062, !range !9
  %t685 = add i32 0, 1
  %t687 = sub nsw i32 %t684, %t685  ; wrapping here is erroneous or impossible
  %t688 = icmp slt i32 %t682, %a1.first.675
  %t689 = icmp sgt i32 %t682, %a1.last.677
  %t690 = or i1 %t688, %t689
  %t691 = icmp slt i32 %t687, %a1.first.675
  %t692 = or i1 %t690, %t691
  %t693 = icmp sgt i32 %t687, %a1.last.677
  %t694 = or i1 %t692, %t693
  %t695 = icmp sle i32 %t682, %t687
  %t696 = and i1 %t694, %t695
  br i1 %t696, label %L476, label %L477, !prof !0
L476:
  br label %L330  ; slice bound outside array
L477:
  %t697 = sub i32 %t682, %a1.first.675
  %slice.data.698 = getelementptr inbounds [1 x i8], ptr %a.data.672, i32 %t697  ; &A (slice'FIRST)
  %a1.first.addr.700 = getelementptr inbounds i32, ptr %a.bounds.slot.699, i32 0
  store i32 %t682, ptr %a1.first.addr.700
  %a1.last.addr.701 = getelementptr inbounds i32, ptr %a.bounds.slot.699, i32 1
  store i32 %t687, ptr %a1.last.addr.701
  %fat.data.702 = insertvalue {ptr, ptr} undef, ptr %slice.data.698, 0
  %fat.703 = insertvalue {ptr, ptr} %fat.data.702, ptr %a.bounds.slot.699, 1
  %t704 = getelementptr [8 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.705 = insertvalue {ptr, ptr} undef, ptr %t704, 0
  %fat.706 = insertvalue {ptr, ptr} %fat.data.705, ptr @.bnd9, 1
  %a.bounds.707 = extractvalue {ptr, ptr} %fat.703, 1
  %a1.first.addr.708 = getelementptr inbounds i32, ptr %a.bounds.707, i32 0
  %a1.first.709 = load i32, ptr %a1.first.addr.708
  %a1.last.addr.710 = getelementptr inbounds i32, ptr %a.bounds.707, i32 1
  %a1.last.711 = load i32, ptr %a1.last.addr.710
  %t712 = sext i32 %a1.first.709 to i64
  %t713 = sext i32 %a1.last.711 to i64
  %t714 = sub i64 %t713, %t712
  %t715 = add i64 %t714, 1
  %t716 = icmp sgt i64 %t712, %t713
  %t717 = select i1 %t716, i64 0, i64 %t715
  %a.bounds.718 = extractvalue {ptr, ptr} %fat.706, 1
  %a1.first.addr.719 = getelementptr inbounds i32, ptr %a.bounds.718, i32 0
  %a1.first.720 = load i32, ptr %a1.first.addr.719
  %a1.last.addr.721 = getelementptr inbounds i32, ptr %a.bounds.718, i32 1
  %a1.last.722 = load i32, ptr %a1.last.addr.721
  %t723 = sext i32 %a1.first.720 to i64
  %t724 = sext i32 %a1.last.722 to i64
  %t725 = sub i64 %t724, %t723
  %t726 = add i64 %t725, 1
  %t727 = icmp sgt i64 %t723, %t724
  %t728 = select i1 %t727, i64 0, i64 %t726
  %t729 = icmp eq i64 %t717, %t728
  %a.data.730 = extractvalue {ptr, ptr} %fat.703, 0
  %a.data.731 = extractvalue {ptr, ptr} %fat.706, 0
  %t732 = icmp eq i64 %t717, 0
  %t733 = icmp eq i64 %t728, 0
  %t734 = and i1 %t732, %t733
  store i1 %t729, ptr %t735
  br i1 %t729, label %L478, label %L479
L478:
  %t736 = call i32 @memcmp (ptr %a.data.730, ptr %a.data.731, i64 %t717)
  %t737 = icmp eq i32 %t736, 0
  store i1 %t737, ptr %t735
  br label %L479
L479:
  %t738 = load i1, ptr %t735
  %t739 = or i1 %t734, %t738
  %t740 = zext i1 %t739 to i8
  %t741 = icmp ne i8 %t740, 0
  br i1 %t741, label %L480, label %L481  ; ELSIF cond
L480:
  ; [sparrow-http-parser.adb:167:10]
  ; ASSIGN Http_1_0 :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %http_1_0_s12068  ; assignment
  br label %L465
L481:
  ; -- ELSE branch
  ; [sparrow-http-parser.adb:169:10]
  ; RETURN from Parse_Head
  %t744 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t746 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t744, ptr %t746, i64 1065, i1 false)  ; record return copy
  ret ptr %t744
  ; -- END IF
L465:
  ; [sparrow-http-parser.adb:172:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Token (function)
  ; apply Request (symbol)
  %t748 = load {ptr, ptr}, ptr %request_s12059
  %a.data.749 = extractvalue {ptr, ptr} %t748, 0
  %a.bounds.750 = extractvalue {ptr, ptr} %t748, 1
  %a1.first.addr.751 = getelementptr inbounds i32, ptr %a.bounds.750, i32 0
  %a1.first.752 = load i32, ptr %a1.first.addr.751
  %a1.last.addr.753 = getelementptr inbounds i32, ptr %a.bounds.750, i32 1
  %a1.last.754 = load i32, ptr %a1.last.addr.753
  %t756 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.757 = extractvalue {ptr, ptr} %t756, 1
  %a1.first.addr.758 = getelementptr inbounds i32, ptr %a.bounds.757, i32 0
  %a1.first.759 = load i32, ptr %a1.first.addr.758
  %t760 = load i32, ptr %first_space_s12063, !range !9
  %t761 = add i32 0, 1
  %t763 = sub nsw i32 %t760, %t761  ; wrapping here is erroneous or impossible
  %t764 = icmp slt i32 %a1.first.759, %a1.first.752
  %t765 = icmp sgt i32 %a1.first.759, %a1.last.754
  %t766 = or i1 %t764, %t765
  %t767 = icmp slt i32 %t763, %a1.first.752
  %t768 = or i1 %t766, %t767
  %t769 = icmp sgt i32 %t763, %a1.last.754
  %t770 = or i1 %t768, %t769
  %t771 = icmp sle i32 %a1.first.759, %t763
  %t772 = and i1 %t770, %t771
  br i1 %t772, label %L483, label %L484, !prof !0
L483:
  br label %L330  ; slice bound outside array
L484:
  %t773 = sub i32 %a1.first.759, %a1.first.752
  %slice.data.774 = getelementptr inbounds [1 x i8], ptr %a.data.749, i32 %t773  ; &A (slice'FIRST)
  %a1.first.addr.776 = getelementptr inbounds i32, ptr %a.bounds.slot.775, i32 0
  store i32 %a1.first.759, ptr %a1.first.addr.776
  %a1.last.addr.777 = getelementptr inbounds i32, ptr %a.bounds.slot.775, i32 1
  store i32 %t763, ptr %a1.last.addr.777
  %fat.data.778 = insertvalue {ptr, ptr} undef, ptr %slice.data.774, 0
  %fat.779 = insertvalue {ptr, ptr} %fat.data.778, ptr %a.bounds.slot.775, 1
  %t780 = call i8 @sparrow__http__parser__is_token_s3862502820({ptr, ptr} %fat.779)
  %t782 = icmp ne i8 %t780, 0
  %t783 = xor i1 %t782, 1
  %t781 = zext i1 %t783 to i8
  %t784 = icmp ne i8 %t781, 0
  br label %Lorelse_check487
Lorelse_check487:
  br i1 %t784, label %Lorelse_done486, label %Lorelse_right485
Lorelse_right485:
  ; apply Is_Target (function)
  ; apply Request (symbol)
  %t785 = load {ptr, ptr}, ptr %request_s12059
  %a.data.786 = extractvalue {ptr, ptr} %t785, 0
  %a.bounds.787 = extractvalue {ptr, ptr} %t785, 1
  %a1.first.addr.788 = getelementptr inbounds i32, ptr %a.bounds.787, i32 0
  %a1.first.789 = load i32, ptr %a1.first.addr.788
  %a1.last.addr.790 = getelementptr inbounds i32, ptr %a.bounds.787, i32 1
  %a1.last.791 = load i32, ptr %a1.last.addr.790
  %t792 = load i32, ptr %first_space_s12063, !range !9
  %t793 = add i32 0, 1
  %t795 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t792, i32 %t793)
  %t796 = extractvalue {i32, i1} %t795, 0
  %t797 = extractvalue {i32, i1} %t795, 1
  br i1 %t797, label %L488, label %L489, !prof !0
L488:
  br label %L330  ; arithmetic overflow
L489:
  %t798 = load i32, ptr %second_space_s12064, !range !9
  %t799 = add i32 0, 1
  %t801 = sub nsw i32 %t798, %t799  ; wrapping here is erroneous or impossible
  %t802 = icmp slt i32 %t796, %a1.first.789
  %t803 = icmp sgt i32 %t796, %a1.last.791
  %t804 = or i1 %t802, %t803
  %t805 = icmp slt i32 %t801, %a1.first.789
  %t806 = or i1 %t804, %t805
  %t807 = icmp sgt i32 %t801, %a1.last.791
  %t808 = or i1 %t806, %t807
  %t809 = icmp sle i32 %t796, %t801
  %t810 = and i1 %t808, %t809
  br i1 %t810, label %L490, label %L491, !prof !0
L490:
  br label %L330  ; slice bound outside array
L491:
  %t811 = sub i32 %t796, %a1.first.789
  %slice.data.812 = getelementptr inbounds [1 x i8], ptr %a.data.786, i32 %t811  ; &A (slice'FIRST)
  %a1.first.addr.814 = getelementptr inbounds i32, ptr %a.bounds.slot.813, i32 0
  store i32 %t796, ptr %a1.first.addr.814
  %a1.last.addr.815 = getelementptr inbounds i32, ptr %a.bounds.slot.813, i32 1
  store i32 %t801, ptr %a1.last.addr.815
  %fat.data.816 = insertvalue {ptr, ptr} undef, ptr %slice.data.812, 0
  %fat.817 = insertvalue {ptr, ptr} %fat.data.816, ptr %a.bounds.slot.813, 1
  %t818 = call i8 @sparrow__http__parser__is_target_s3862502820({ptr, ptr} %fat.817)
  %t820 = icmp ne i8 %t818, 0
  %t821 = xor i1 %t820, 1
  %t819 = zext i1 %t821 to i8
  %t822 = icmp ne i8 %t819, 0
  br label %Lorelse_merge492
Lorelse_merge492:
  br label %Lorelse_done486
Lorelse_done486:
  %t823 = phi i1 [ true, %Lorelse_check487 ], [ %t822, %Lorelse_merge492 ]
  %t824 = zext i1 %t823 to i8
  %t825 = icmp ne i8 %t824, 0
  br label %Lorelse_check495
Lorelse_check495:
  br i1 %t825, label %Lorelse_done494, label %Lorelse_right493
Lorelse_right493:
  ; apply Request (symbol)
  %t826 = load {ptr, ptr}, ptr %request_s12059
  %a.data.827 = extractvalue {ptr, ptr} %t826, 0
  %a.bounds.828 = extractvalue {ptr, ptr} %t826, 1
  %a1.first.addr.829 = getelementptr inbounds i32, ptr %a.bounds.828, i32 0
  %a1.first.830 = load i32, ptr %a1.first.addr.829
  %a1.last.addr.831 = getelementptr inbounds i32, ptr %a.bounds.828, i32 1
  %a1.last.832 = load i32, ptr %a1.last.addr.831
  %t833 = load i32, ptr %first_space_s12063, !range !9
  %t834 = add i32 0, 1
  %t836 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t833, i32 %t834)
  %t837 = extractvalue {i32, i1} %t836, 0
  %t838 = extractvalue {i32, i1} %t836, 1
  br i1 %t838, label %L496, label %L497, !prof !0
L496:
  br label %L330  ; arithmetic overflow
L497:
  %a.last.839 = sext i32 %t837 to i64
  %t840 = sext i32 %a1.first.830 to i64
  %t841 = sext i32 %a1.last.832 to i64
  %index.offset.842 = sub i64 %a.last.839, %t840  ; index - first
  %t843 = sub i64 %t841, %t840
  %t844 = add i64 %t843, 1
  %t845 = icmp slt i64 %t844, 1
  %index.room.846 = select i1 %t845, i64 0, i64 %t844  ; the elements
  %index.outside.847 = icmp uge i64 %index.offset.842, %index.room.846
  br i1 %index.outside.847, label %L498, label %L499, !prof !0
L498:
  br label %L330  ; index check failed
L499:
  %t848 = sext i32 %t837 to i64
  %t849 = sext i32 %a1.first.830 to i64
  %elt.offset.850 = sub nsw i64 %t848, %t849  ; index - A'FIRST
  %a.elt.addr.851 = getelementptr inbounds i8, ptr %a.data.827, i64 %elt.offset.850  ; &A (I)
  %a.elt.852 = load i8, ptr %a.elt.addr.851  ; A (I)
  %t853 = add i8 0, 47
  %t854 = icmp ne i8 %a.elt.852, %t853
  %t855 = zext i1 %t854 to i8
  %t856 = icmp ne i8 %t855, 0
  br label %Landthen_check502
Landthen_check502:
  br i1 %t856, label %Landthen_right500, label %Landthen_done501
Landthen_right500:
  ; apply Request (symbol)
  %t857 = load {ptr, ptr}, ptr %request_s12059
  %a.data.858 = extractvalue {ptr, ptr} %t857, 0
  %a.bounds.859 = extractvalue {ptr, ptr} %t857, 1
  %a1.first.addr.860 = getelementptr inbounds i32, ptr %a.bounds.859, i32 0
  %a1.first.861 = load i32, ptr %a1.first.addr.860
  %a1.last.addr.862 = getelementptr inbounds i32, ptr %a.bounds.859, i32 1
  %a1.last.863 = load i32, ptr %a1.last.addr.862
  %t864 = load i32, ptr %first_space_s12063, !range !9
  %t865 = add i32 0, 1
  %t867 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t864, i32 %t865)
  %t868 = extractvalue {i32, i1} %t867, 0
  %t869 = extractvalue {i32, i1} %t867, 1
  br i1 %t869, label %L503, label %L504, !prof !0
L503:
  br label %L330  ; arithmetic overflow
L504:
  %t870 = load i32, ptr %second_space_s12064, !range !9
  %t871 = add i32 0, 1
  %t873 = sub nsw i32 %t870, %t871  ; wrapping here is erroneous or impossible
  %t874 = icmp slt i32 %t868, %a1.first.861
  %t875 = icmp sgt i32 %t868, %a1.last.863
  %t876 = or i1 %t874, %t875
  %t877 = icmp slt i32 %t873, %a1.first.861
  %t878 = or i1 %t876, %t877
  %t879 = icmp sgt i32 %t873, %a1.last.863
  %t880 = or i1 %t878, %t879
  %t881 = icmp sle i32 %t868, %t873
  %t882 = and i1 %t880, %t881
  br i1 %t882, label %L505, label %L506, !prof !0
L505:
  br label %L330  ; slice bound outside array
L506:
  %t883 = sub i32 %t868, %a1.first.861
  %slice.data.884 = getelementptr inbounds [1 x i8], ptr %a.data.858, i32 %t883  ; &A (slice'FIRST)
  %a1.first.addr.886 = getelementptr inbounds i32, ptr %a.bounds.slot.885, i32 0
  store i32 %t868, ptr %a1.first.addr.886
  %a1.last.addr.887 = getelementptr inbounds i32, ptr %a.bounds.slot.885, i32 1
  store i32 %t873, ptr %a1.last.addr.887
  %fat.data.888 = insertvalue {ptr, ptr} undef, ptr %slice.data.884, 0
  %fat.889 = insertvalue {ptr, ptr} %fat.data.888, ptr %a.bounds.slot.885, 1
  %t890 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.891 = insertvalue {ptr, ptr} undef, ptr %t890, 0
  %fat.892 = insertvalue {ptr, ptr} %fat.data.891, ptr @.bnd10, 1
  %a.bounds.893 = extractvalue {ptr, ptr} %fat.889, 1
  %a1.first.addr.894 = getelementptr inbounds i32, ptr %a.bounds.893, i32 0
  %a1.first.895 = load i32, ptr %a1.first.addr.894
  %a1.last.addr.896 = getelementptr inbounds i32, ptr %a.bounds.893, i32 1
  %a1.last.897 = load i32, ptr %a1.last.addr.896
  %t898 = sext i32 %a1.first.895 to i64
  %t899 = sext i32 %a1.last.897 to i64
  %t900 = sub i64 %t899, %t898
  %t901 = add i64 %t900, 1
  %t902 = icmp sgt i64 %t898, %t899
  %t903 = select i1 %t902, i64 0, i64 %t901
  %a.bounds.904 = extractvalue {ptr, ptr} %fat.892, 1
  %a1.first.addr.905 = getelementptr inbounds i32, ptr %a.bounds.904, i32 0
  %a1.first.906 = load i32, ptr %a1.first.addr.905
  %a1.last.addr.907 = getelementptr inbounds i32, ptr %a.bounds.904, i32 1
  %a1.last.908 = load i32, ptr %a1.last.addr.907
  %t909 = sext i32 %a1.first.906 to i64
  %t910 = sext i32 %a1.last.908 to i64
  %t911 = sub i64 %t910, %t909
  %t912 = add i64 %t911, 1
  %t913 = icmp sgt i64 %t909, %t910
  %t914 = select i1 %t913, i64 0, i64 %t912
  %t915 = icmp eq i64 %t903, %t914
  %a.data.916 = extractvalue {ptr, ptr} %fat.889, 0
  %a.data.917 = extractvalue {ptr, ptr} %fat.892, 0
  %t918 = icmp eq i64 %t903, 0
  %t919 = icmp eq i64 %t914, 0
  %t920 = and i1 %t918, %t919
  store i1 %t915, ptr %t921
  br i1 %t915, label %L507, label %L508
L507:
  %t922 = call i32 @memcmp (ptr %a.data.916, ptr %a.data.917, i64 %t903)
  %t923 = icmp eq i32 %t922, 0
  store i1 %t923, ptr %t921
  br label %L508
L508:
  %t924 = load i1, ptr %t921
  %t925 = or i1 %t920, %t924
  %t926 = zext i1 %t925 to i8
  %t927 = icmp ne i8 %t926, 0
  br label %Landthen_check511
Landthen_check511:
  br i1 %t927, label %Landthen_right509, label %Landthen_done510
Landthen_right509:
  ; apply Request (symbol)
  %t928 = load {ptr, ptr}, ptr %request_s12059
  %a.data.929 = extractvalue {ptr, ptr} %t928, 0
  %a.bounds.930 = extractvalue {ptr, ptr} %t928, 1
  %a1.first.addr.931 = getelementptr inbounds i32, ptr %a.bounds.930, i32 0
  %a1.first.932 = load i32, ptr %a1.first.addr.931
  %a1.last.addr.933 = getelementptr inbounds i32, ptr %a.bounds.930, i32 1
  %a1.last.934 = load i32, ptr %a1.last.addr.933
  %t936 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.937 = extractvalue {ptr, ptr} %t936, 1
  %a1.first.addr.938 = getelementptr inbounds i32, ptr %a.bounds.937, i32 0
  %a1.first.939 = load i32, ptr %a1.first.addr.938
  %t940 = load i32, ptr %first_space_s12063, !range !9
  %t941 = add i32 0, 1
  %t943 = sub nsw i32 %t940, %t941  ; wrapping here is erroneous or impossible
  %t944 = icmp slt i32 %a1.first.939, %a1.first.932
  %t945 = icmp sgt i32 %a1.first.939, %a1.last.934
  %t946 = or i1 %t944, %t945
  %t947 = icmp slt i32 %t943, %a1.first.932
  %t948 = or i1 %t946, %t947
  %t949 = icmp sgt i32 %t943, %a1.last.934
  %t950 = or i1 %t948, %t949
  %t951 = icmp sle i32 %a1.first.939, %t943
  %t952 = and i1 %t950, %t951
  br i1 %t952, label %L512, label %L513, !prof !0
L512:
  br label %L330  ; slice bound outside array
L513:
  %t953 = sub i32 %a1.first.939, %a1.first.932
  %slice.data.954 = getelementptr inbounds [1 x i8], ptr %a.data.929, i32 %t953  ; &A (slice'FIRST)
  %a1.first.addr.956 = getelementptr inbounds i32, ptr %a.bounds.slot.955, i32 0
  store i32 %a1.first.939, ptr %a1.first.addr.956
  %a1.last.addr.957 = getelementptr inbounds i32, ptr %a.bounds.slot.955, i32 1
  store i32 %t943, ptr %a1.last.addr.957
  %fat.data.958 = insertvalue {ptr, ptr} undef, ptr %slice.data.954, 0
  %fat.959 = insertvalue {ptr, ptr} %fat.data.958, ptr %a.bounds.slot.955, 1
  %t960 = getelementptr [7 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.961 = insertvalue {ptr, ptr} undef, ptr %t960, 0
  %fat.962 = insertvalue {ptr, ptr} %fat.data.961, ptr @.bnd11, 1
  %a.bounds.963 = extractvalue {ptr, ptr} %fat.959, 1
  %a1.first.addr.964 = getelementptr inbounds i32, ptr %a.bounds.963, i32 0
  %a1.first.965 = load i32, ptr %a1.first.addr.964
  %a1.last.addr.966 = getelementptr inbounds i32, ptr %a.bounds.963, i32 1
  %a1.last.967 = load i32, ptr %a1.last.addr.966
  %t968 = sext i32 %a1.first.965 to i64
  %t969 = sext i32 %a1.last.967 to i64
  %t970 = sub i64 %t969, %t968
  %t971 = add i64 %t970, 1
  %t972 = icmp sgt i64 %t968, %t969
  %t973 = select i1 %t972, i64 0, i64 %t971
  %a.bounds.974 = extractvalue {ptr, ptr} %fat.962, 1
  %a1.first.addr.975 = getelementptr inbounds i32, ptr %a.bounds.974, i32 0
  %a1.first.976 = load i32, ptr %a1.first.addr.975
  %a1.last.addr.977 = getelementptr inbounds i32, ptr %a.bounds.974, i32 1
  %a1.last.978 = load i32, ptr %a1.last.addr.977
  %t979 = sext i32 %a1.first.976 to i64
  %t980 = sext i32 %a1.last.978 to i64
  %t981 = sub i64 %t980, %t979
  %t982 = add i64 %t981, 1
  %t983 = icmp sgt i64 %t979, %t980
  %t984 = select i1 %t983, i64 0, i64 %t982
  %t985 = icmp eq i64 %t973, %t984
  %a.data.986 = extractvalue {ptr, ptr} %fat.959, 0
  %a.data.987 = extractvalue {ptr, ptr} %fat.962, 0
  %t988 = icmp eq i64 %t973, 0
  %t989 = icmp eq i64 %t984, 0
  %t990 = and i1 %t988, %t989
  store i1 %t985, ptr %t991
  br i1 %t985, label %L514, label %L515
L514:
  %t992 = call i32 @memcmp (ptr %a.data.986, ptr %a.data.987, i64 %t973)
  %t993 = icmp eq i32 %t992, 0
  store i1 %t993, ptr %t991
  br label %L515
L515:
  %t994 = load i1, ptr %t991
  %t995 = or i1 %t990, %t994
  %t996 = zext i1 %t995 to i8
  %t997 = icmp ne i8 %t996, 0
  br label %Landthen_merge516
Landthen_merge516:
  br label %Landthen_done510
Landthen_done510:
  %t998 = phi i1 [ false, %Landthen_check511 ], [ %t997, %Landthen_merge516 ]
  %t999 = zext i1 %t998 to i8
  %t1001 = icmp ne i8 %t999, 0
  %t1002 = xor i1 %t1001, 1
  %t1000 = zext i1 %t1002 to i8
  %t1003 = icmp ne i8 %t1000, 0
  br label %Landthen_merge517
Landthen_merge517:
  br label %Landthen_done501
Landthen_done501:
  %t1004 = phi i1 [ false, %Landthen_check502 ], [ %t1003, %Landthen_merge517 ]
  %t1005 = zext i1 %t1004 to i8
  %t1006 = icmp ne i8 %t1005, 0
  br label %Lorelse_merge518
Lorelse_merge518:
  br label %Lorelse_done494
Lorelse_done494:
  %t1007 = phi i1 [ true, %Lorelse_check495 ], [ %t1006, %Lorelse_merge518 ]
  %t1008 = zext i1 %t1007 to i8
  %t1009 = icmp ne i8 %t1008, 0
  br i1 %t1009, label %L519, label %L520  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L519:
  ; [sparrow-http-parser.adb:178:10]
  ; RETURN from Parse_Head
  %t1010 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1012 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1010, ptr %t1012, i64 1065, i1 false)  ; record return copy
  ret ptr %t1010
L520:
  br label %L482
  ; -- END IF
L482:
  ; [sparrow-http-parser.adb:181:7]
  ; ASSIGN Question :=
  ; apply Find (function)
  %t1014 = load {ptr, ptr}, ptr %request_s12059
  %t1015 = add i8 0, 63
  %t1018 = zext i8 %t1015 to i32
  %t1019 = icmp sge i32 %t1018, 0
  %t1020 = icmp sle i32 %t1018, 255
  %t1021 = and i1 %t1019, %t1020
  br i1 %t1021, label %L522, label %L521, !prof !1
L521:
  br label %L330  ; bound check
L522:
  %t1022 = load i32, ptr %first_space_s12063, !range !9
  %t1023 = add i32 0, 1
  %t1025 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1022, i32 %t1023)
  %t1026 = extractvalue {i32, i1} %t1025, 0
  %t1027 = extractvalue {i32, i1} %t1025, 1
  br i1 %t1027, label %L523, label %L524, !prof !0
L523:
  br label %L330  ; arithmetic overflow
L524:
  %t1028 = load i32, ptr %second_space_s12064, !range !9
  %t1029 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t1014, i8 %t1015, i32 %t1026, i32 %t1028)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t1029, ptr %question_s12065  ; assignment
  ; [sparrow-http-parser.adb:182:7]
  ; IF statement
  ; -- evaluate condition
  %t1031 = load i32, ptr %question_s12065, !range !9
  %t1032 = load i32, ptr %second_space_s12064, !range !9
  %t1033 = icmp slt i32 %t1031, %t1032
  %t1034 = zext i1 %t1033 to i8
  %t1035 = icmp ne i8 %t1034, 0
  br i1 %t1035, label %L526, label %L527  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L526:
  ; [sparrow-http-parser.adb:183:10]
  ; ASSIGN Query :=
  %t1038 = getelementptr i8, ptr %t1037, i64 0  ; field
  %t1039 = load i32, ptr %question_s12065, !range !9
  %t1040 = add i32 0, 1
  %t1042 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1039, i32 %t1040)
  %t1043 = extractvalue {i32, i1} %t1042, 0
  %t1044 = extractvalue {i32, i1} %t1042, 1
  br i1 %t1044, label %L528, label %L529, !prof !0
L528:
  br label %L330  ; arithmetic overflow
L529:
  store i32 %t1043, ptr %t1038
  %t1045 = getelementptr i8, ptr %t1037, i64 4  ; field
  %t1046 = load i32, ptr %second_space_s12064, !range !9
  %t1047 = add i32 0, 1
  %t1049 = sub nsw i32 %t1046, %t1047  ; wrapping here is erroneous or impossible
  store i32 %t1049, ptr %t1045
  call void @llvm.memmove.p0.p0.i64(ptr %query_s12066, ptr %t1037, i64 8, i1 false)
  br label %L525
L527:
  br label %L525
  ; -- END IF
L525:
  ; [sparrow-http-parser.adb:186:7]
  ; ASSIGN Result :=
  %t1053 = getelementptr i8, ptr %t1052, i64 0  ; field
  store i8 0, ptr %t1053
  %t1056 = icmp eq i8 0, 0
  %t1057 = xor i1 %t1056, 1
  br i1 %t1057, label %L531, label %L530, !prof !0
L531:
  br label %L330  ; discriminant value vs constraint
L530:
  %t1058 = getelementptr i8, ptr %t1052, i64 1  ; field
  ; apply Verb_Of (function)
  ; apply Request (symbol)
  %t1059 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1060 = extractvalue {ptr, ptr} %t1059, 0
  %a.bounds.1061 = extractvalue {ptr, ptr} %t1059, 1
  %a1.first.addr.1062 = getelementptr inbounds i32, ptr %a.bounds.1061, i32 0
  %a1.first.1063 = load i32, ptr %a1.first.addr.1062
  %a1.last.addr.1064 = getelementptr inbounds i32, ptr %a.bounds.1061, i32 1
  %a1.last.1065 = load i32, ptr %a1.last.addr.1064
  %t1067 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.1068 = extractvalue {ptr, ptr} %t1067, 1
  %a1.first.addr.1069 = getelementptr inbounds i32, ptr %a.bounds.1068, i32 0
  %a1.first.1070 = load i32, ptr %a1.first.addr.1069
  %t1071 = load i32, ptr %first_space_s12063, !range !9
  %t1072 = add i32 0, 1
  %t1074 = sub nsw i32 %t1071, %t1072  ; wrapping here is erroneous or impossible
  %t1075 = icmp slt i32 %a1.first.1070, %a1.first.1063
  %t1076 = icmp sgt i32 %a1.first.1070, %a1.last.1065
  %t1077 = or i1 %t1075, %t1076
  %t1078 = icmp slt i32 %t1074, %a1.first.1063
  %t1079 = or i1 %t1077, %t1078
  %t1080 = icmp sgt i32 %t1074, %a1.last.1065
  %t1081 = or i1 %t1079, %t1080
  %t1082 = icmp sle i32 %a1.first.1070, %t1074
  %t1083 = and i1 %t1081, %t1082
  br i1 %t1083, label %L532, label %L533, !prof !0
L532:
  br label %L330  ; slice bound outside array
L533:
  %t1084 = sub i32 %a1.first.1070, %a1.first.1063
  %slice.data.1085 = getelementptr inbounds [1 x i8], ptr %a.data.1060, i32 %t1084  ; &A (slice'FIRST)
  %a1.first.addr.1087 = getelementptr inbounds i32, ptr %a.bounds.slot.1086, i32 0
  store i32 %a1.first.1070, ptr %a1.first.addr.1087
  %a1.last.addr.1088 = getelementptr inbounds i32, ptr %a.bounds.slot.1086, i32 1
  store i32 %t1074, ptr %a1.last.addr.1088
  %fat.data.1089 = insertvalue {ptr, ptr} undef, ptr %slice.data.1085, 0
  %fat.1090 = insertvalue {ptr, ptr} %fat.data.1089, ptr %a.bounds.slot.1086, 1
  %t1091 = call i8 @sparrow__http__parser__verb_of_s2338118613({ptr, ptr} %fat.1090)
  store i8 %t1091, ptr %t1058
  %t1092 = getelementptr i8, ptr %t1052, i64 2  ; field
  %t1093 = getelementptr i8, ptr %t1092, i64 0  ; field
  %t1095 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.1096 = extractvalue {ptr, ptr} %t1095, 1
  %a1.first.addr.1097 = getelementptr inbounds i32, ptr %a.bounds.1096, i32 0
  %a1.first.1098 = load i32, ptr %a1.first.addr.1097
  store i32 %a1.first.1098, ptr %t1093
  %t1099 = getelementptr i8, ptr %t1092, i64 4  ; field
  %t1100 = load i32, ptr %first_space_s12063, !range !9
  %t1101 = add i32 0, 1
  %t1103 = sub nsw i32 %t1100, %t1101  ; wrapping here is erroneous or impossible
  store i32 %t1103, ptr %t1099
  %t1104 = getelementptr i8, ptr %t1052, i64 10  ; field
  %t1105 = getelementptr i8, ptr %t1104, i64 0  ; field
  %t1106 = load i32, ptr %first_space_s12063, !range !9
  %t1107 = add i32 0, 1
  %t1109 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1106, i32 %t1107)
  %t1110 = extractvalue {i32, i1} %t1109, 0
  %t1111 = extractvalue {i32, i1} %t1109, 1
  br i1 %t1111, label %L534, label %L535, !prof !0
L534:
  br label %L330  ; arithmetic overflow
L535:
  store i32 %t1110, ptr %t1105
  %t1112 = getelementptr i8, ptr %t1104, i64 4  ; field
  %t1113 = load i32, ptr %question_s12065, !range !9
  %t1114 = add i32 0, 1
  %t1116 = sub nsw i32 %t1113, %t1114  ; wrapping here is erroneous or impossible
  store i32 %t1116, ptr %t1112
  %t1117 = getelementptr i8, ptr %t1052, i64 18  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t1117, ptr %query_s12066, i64 8, i1 false)
  %t1119 = getelementptr i8, ptr %t1052, i64 26  ; field
  %t1125 = icmp sgt i32 1, 64
  br i1 %t1125, label %L539, label %L536, !prof !5  ; -> loop.exit / loop.init
L536:
  store i32 1, ptr %t1124
  %iteration.mark.1126 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L537
L537:
  %t1127 = load i32, ptr %t1124
  %t1129 = sub i32 %t1127, 1
  %t1131 = getelementptr i8, ptr %t1130, i64 0  ; field
  %t1132 = getelementptr i8, ptr %t1131, i64 0  ; field
  %t1133 = add i32 0, 1
  %t1136 = icmp sge i32 %t1133, 1
  %t1137 = icmp sle i32 %t1133, 2147483647
  %t1138 = and i1 %t1136, %t1137
  br i1 %t1138, label %L541, label %L540, !prof !1
L540:
  br label %L330  ; bound check
L541:
  store i32 %t1133, ptr %t1132
  %t1139 = getelementptr i8, ptr %t1131, i64 4  ; field
  %t1140 = add i32 0, 0
  %t1143 = icmp sge i32 %t1140, 0
  %t1144 = icmp sle i32 %t1140, 2147483647
  %t1145 = and i1 %t1143, %t1144
  br i1 %t1145, label %L543, label %L542, !prof !1
L542:
  br label %L330  ; bound check
L543:
  store i32 %t1140, ptr %t1139
  %t1146 = getelementptr i8, ptr %t1130, i64 8  ; field
  %t1147 = getelementptr i8, ptr %t1146, i64 0  ; field
  %t1148 = add i32 0, 1
  %t1151 = icmp sge i32 %t1148, 1
  %t1152 = icmp sle i32 %t1148, 2147483647
  %t1153 = and i1 %t1151, %t1152
  br i1 %t1153, label %L545, label %L544, !prof !1
L544:
  br label %L330  ; bound check
L545:
  store i32 %t1148, ptr %t1147
  %t1154 = getelementptr i8, ptr %t1146, i64 4  ; field
  %t1155 = add i32 0, 0
  %t1158 = icmp sge i32 %t1155, 0
  %t1159 = icmp sle i32 %t1155, 2147483647
  %t1160 = and i1 %t1158, %t1159
  br i1 %t1160, label %L547, label %L546, !prof !1
L546:
  br label %L330  ; bound check
L547:
  store i32 %t1155, ptr %t1154
  %t1161 = sext i32 %t1129 to i64
  %t1162 = mul i64 %t1161, 16
  %t1163 = getelementptr i8, ptr %t1119, i64 %t1162
  call void @llvm.memcpy.p0.p0.i64(ptr %t1163, ptr %t1130, i64 16, i1 false)
  br label %L538
L538:
  %t1164 = icmp eq i32 %t1127, 64
  br i1 %t1164, label %L539, label %L548  ; -> loop.exit / loop.inc
L548:
  %t1165 = add nsw i32 %t1127, 1
  store i32 %t1165, ptr %t1124
  br label %L537
L539:
  %t1168 = getelementptr i8, ptr %t1052, i64 1050  ; field
  %t1169 = add i8 0, 0
  %t1172 = sext i8 %t1169 to i32
  %t1173 = icmp sge i32 %t1172, 0
  %t1174 = icmp sle i32 %t1172, 64
  %t1175 = and i1 %t1173, %t1174
  br i1 %t1175, label %L550, label %L549, !prof !1
L549:
  br label %L330  ; bound check
L550:
  store i8 %t1169, ptr %t1168
  %t1176 = getelementptr i8, ptr %t1052, i64 1051  ; field
  %t1177 = load i32, ptr %head_end_s12061, !range !8
  %t1179 = load {ptr, ptr}, ptr %request_s12059
  %a.bounds.1180 = extractvalue {ptr, ptr} %t1179, 1
  %a1.first.addr.1181 = getelementptr inbounds i32, ptr %a.bounds.1180, i32 0
  %a1.first.1182 = load i32, ptr %a1.first.addr.1181
  %t1184 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1177, i32 %a1.first.1182)
  %t1185 = extractvalue {i32, i1} %t1184, 0
  %t1186 = extractvalue {i32, i1} %t1184, 1
  br i1 %t1186, label %L551, label %L552, !prof !0
L551:
  br label %L330  ; arithmetic overflow
L552:
  %t1187 = add i32 0, 1
  %t1189 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1185, i32 %t1187)
  %t1190 = extractvalue {i32, i1} %t1189, 0
  %t1191 = extractvalue {i32, i1} %t1189, 1
  br i1 %t1191, label %L553, label %L554, !prof !0
L553:
  br label %L330  ; arithmetic overflow
L554:
  %t1194 = icmp sge i32 %t1190, 1
  %t1195 = icmp sle i32 %t1190, 2147483647
  %t1196 = and i1 %t1194, %t1195
  br i1 %t1196, label %L556, label %L555, !prof !1
L555:
  br label %L330  ; bound check
L556:
  store i32 %t1190, ptr %t1176
  %t1197 = getelementptr i8, ptr %t1052, i64 1055  ; field
  %t1198 = add i64 0, 0
  %t1201 = sext i32 0 to i64
  %t1202 = icmp sge i64 %t1198, %t1201
  %t1203 = icmp sle i64 %t1198, 4611686018427387904
  %t1204 = and i1 %t1202, %t1203
  br i1 %t1204, label %L558, label %L557, !prof !1
L557:
  br label %L330  ; bound check
L558:
  store i64 %t1198, ptr %t1197
  %t1205 = getelementptr i8, ptr %t1052, i64 1063  ; field
  store i8 0, ptr %t1205
  %t1207 = getelementptr i8, ptr %t1052, i64 1064  ; field
  %t1208 = load i8, ptr %http_1_0_s12068
  %t1210 = icmp ne i8 %t1208, 0
  %t1211 = xor i1 %t1210, 1
  %t1209 = zext i1 %t1211 to i8
  store i8 %t1209, ptr %t1207
  %t1213 = getelementptr i8, ptr %t1052, i64 0  ; field
  %t1214 = load i8, ptr %t1213  ; .Outcome
  %t1215 = icmp ne i8 %t1214, 0
  br i1 %t1215, label %L559, label %L560, !prof !0
L559:
  br label %L330  ; component disc value vs constraint
L560:
  %t1216 = getelementptr i8, ptr %t1052, i64 0  ; field
  %t1217 = load i8, ptr %t1216  ; .Outcome
  %t1218 = sext i8 %t1217 to i32
  %t1219 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1220 = load i8, ptr %t1219  ; .Outcome
  %t1221 = sext i8 %t1220 to i32
  %t1222 = icmp eq i32 %t1218, %t1221
  br i1 %t1222, label %L562, label %L561, !prof !1
L561:
  br label %L330  ; discriminant mismatch in assignment
L562:
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12072, ptr %t1052, i64 1065, i1 false)
  ; [sparrow-http-parser.adb:199:7]
  ; ASSIGN Line_First :=
  %t1224 = load i32, ptr %line_end_s12062, !range !9
  %t1225 = add i32 0, 2
  %t1227 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1224, i32 %t1225)
  %t1228 = extractvalue {i32, i1} %t1227, 0
  %t1229 = extractvalue {i32, i1} %t1227, 1
  br i1 %t1229, label %L563, label %L564, !prof !0
L563:
  br label %L330  ; arithmetic overflow
L564:
  %t1233 = icmp sge i32 %t1228, 1
  %t1234 = icmp sle i32 %t1228, 2147483647
  %t1235 = and i1 %t1233, %t1234
  br i1 %t1235, label %L566, label %L565, !prof !1
L565:
  br label %L330  ; bound check
L566:
  store i32 %t1228, ptr %line_first_s12067  ; assignment
  ; [sparrow-http-parser.adb:200:7]
  ; LOOP (anonymous)
  %iteration.mark.1236 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L567
  ; -- loop header (L567)
L567:
  %ss.mark.entry.1238 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1238, ptr %ss.mark.1237
  ; -- WHILE condition
  %t1239 = load i32, ptr %line_first_s12067, !range !9
  %t1240 = load i32, ptr %head_end_s12061, !range !8
  %t1241 = add i32 0, 1
  %t1243 = sub nsw i32 %t1240, %t1241  ; wrapping here is erroneous or impossible
  %t1244 = icmp slt i32 %t1239, %t1243
  %t1245 = zext i1 %t1244 to i8
  %t1246 = icmp ne i8 %t1245, 0
  br i1 %t1246, label %L568, label %L569  ; WHILE cond -> body/exit
  ; -- loop body (L568)
L568:
  %ss.mark.entry.1248 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1248, ptr %ss.mark.1247
  ; [sparrow-http-parser.adb:202:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.1250 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1250, ptr %ss.mark.1249
  ; [sparrow-http-parser.adb:203:13]
  ; CONST Next_Line_End : i32
  ; apply Find (function)
  %t1251 = load {ptr, ptr}, ptr %request_s12059
  %t1255 = zext i8 13 to i32
  %t1256 = icmp sge i32 %t1255, 0
  %t1257 = icmp sle i32 %t1255, 255
  %t1258 = and i1 %t1256, %t1257
  br i1 %t1258, label %L571, label %L570, !prof !1
L570:
  br label %L330  ; bound check
L571:
  %t1259 = load i32, ptr %line_first_s12067, !range !9
  %t1260 = load i32, ptr %head_end_s12061, !range !8
  %t1263 = icmp sge i32 %t1260, 1
  %t1264 = icmp sle i32 %t1260, 2147483647
  %t1265 = and i1 %t1263, %t1264
  br i1 %t1265, label %L573, label %L572, !prof !1
L572:
  br label %L330  ; bound check
L573:
  %t1266 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t1251, i8 13, i32 %t1259, i32 %t1260)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t1266, ptr %next_line_end_s12076
  ; [sparrow-http-parser.adb:204:13]
  ; CONST Colon : i32
  ; apply Find (function)
  %t1267 = load {ptr, ptr}, ptr %request_s12059
  %t1268 = add i8 0, 58
  %t1271 = zext i8 %t1268 to i32
  %t1272 = icmp sge i32 %t1271, 0
  %t1273 = icmp sle i32 %t1271, 255
  %t1274 = and i1 %t1272, %t1273
  br i1 %t1274, label %L575, label %L574, !prof !1
L574:
  br label %L330  ; bound check
L575:
  %t1275 = load i32, ptr %line_first_s12067, !range !9
  %t1276 = load i32, ptr %next_line_end_s12076, !range !9
  %t1277 = call i32 @sparrow__http__parser__find_s3978668435({ptr, ptr} %t1267, i8 %t1268, i32 %t1275, i32 %t1276)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t1277, ptr %colon_s12077
  ; [sparrow-http-parser.adb:205:13]
  ; VAR Value_First : i32
  ; [sparrow-http-parser.adb:206:13]
  ; VAR Value_Last : i32
  ; [sparrow-http-parser.adb:209:13]
  ; IF statement
  ; -- evaluate condition
  %t1278 = load i32, ptr %colon_s12077, !range !9
  %t1279 = load i32, ptr %next_line_end_s12076, !range !9
  %t1280 = icmp sge i32 %t1278, %t1279
  %t1281 = zext i1 %t1280 to i8
  %t1282 = icmp ne i8 %t1281, 0
  br label %Lorelse_check579
Lorelse_check579:
  br i1 %t1282, label %Lorelse_done578, label %Lorelse_right577
Lorelse_right577:
  ; apply Is_Token (function)
  ; apply Request (symbol)
  %t1283 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1284 = extractvalue {ptr, ptr} %t1283, 0
  %a.bounds.1285 = extractvalue {ptr, ptr} %t1283, 1
  %a1.first.addr.1286 = getelementptr inbounds i32, ptr %a.bounds.1285, i32 0
  %a1.first.1287 = load i32, ptr %a1.first.addr.1286
  %a1.last.addr.1288 = getelementptr inbounds i32, ptr %a.bounds.1285, i32 1
  %a1.last.1289 = load i32, ptr %a1.last.addr.1288
  %t1290 = load i32, ptr %line_first_s12067, !range !9
  %t1291 = load i32, ptr %colon_s12077, !range !9
  %t1292 = add i32 0, 1
  %t1294 = sub nsw i32 %t1291, %t1292  ; wrapping here is erroneous or impossible
  %t1295 = icmp slt i32 %t1290, %a1.first.1287
  %t1296 = icmp sgt i32 %t1290, %a1.last.1289
  %t1297 = or i1 %t1295, %t1296
  %t1298 = icmp slt i32 %t1294, %a1.first.1287
  %t1299 = or i1 %t1297, %t1298
  %t1300 = icmp sgt i32 %t1294, %a1.last.1289
  %t1301 = or i1 %t1299, %t1300
  %t1302 = icmp sle i32 %t1290, %t1294
  %t1303 = and i1 %t1301, %t1302
  br i1 %t1303, label %L580, label %L581, !prof !0
L580:
  br label %L330  ; slice bound outside array
L581:
  %t1304 = sub i32 %t1290, %a1.first.1287
  %slice.data.1305 = getelementptr inbounds [1 x i8], ptr %a.data.1284, i32 %t1304  ; &A (slice'FIRST)
  %a1.first.addr.1307 = getelementptr inbounds i32, ptr %a.bounds.slot.1306, i32 0
  store i32 %t1290, ptr %a1.first.addr.1307
  %a1.last.addr.1308 = getelementptr inbounds i32, ptr %a.bounds.slot.1306, i32 1
  store i32 %t1294, ptr %a1.last.addr.1308
  %fat.data.1309 = insertvalue {ptr, ptr} undef, ptr %slice.data.1305, 0
  %fat.1310 = insertvalue {ptr, ptr} %fat.data.1309, ptr %a.bounds.slot.1306, 1
  %t1311 = call i8 @sparrow__http__parser__is_token_s3862502820({ptr, ptr} %fat.1310)
  %t1313 = icmp ne i8 %t1311, 0
  %t1314 = xor i1 %t1313, 1
  %t1312 = zext i1 %t1314 to i8
  %t1315 = icmp ne i8 %t1312, 0
  br label %Lorelse_merge582
Lorelse_merge582:
  br label %Lorelse_done578
Lorelse_done578:
  %t1316 = phi i1 [ true, %Lorelse_check579 ], [ %t1315, %Lorelse_merge582 ]
  %t1317 = zext i1 %t1316 to i8
  %t1318 = icmp ne i8 %t1317, 0
  br i1 %t1318, label %L583, label %L584  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L583:
  ; [sparrow-http-parser.adb:210:16]
  ; RETURN from Parse_Head
  %t1319 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1321 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1319, ptr %t1321, i64 1065, i1 false)  ; record return copy
  ret ptr %t1319
L584:
  br label %L576
  ; -- END IF
L576:
  ; [sparrow-http-parser.adb:212:13]
  ; IF statement
  ; -- evaluate condition
  %t1324 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1325 = load i8, ptr %t1324  ; .Outcome
  %t1327 = icmp eq i8 %t1325, 0
  br i1 %t1327, label %L587, label %L586, !prof !1
L586:
  br label %L330  ; discriminant check failed
L587:
  %t1328 = getelementptr i8, ptr %result_s12072, i64 1050  ; field
  %t1329 = load i8, ptr %t1328  ; .Header_Total
  %t1332 = sext i8 %t1329 to i32
  %t1331 = icmp eq i32 %t1332, 64
  %t1333 = zext i1 %t1331 to i8
  %t1334 = icmp ne i8 %t1333, 0
  br i1 %t1334, label %L588, label %L589  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L588:
  ; [sparrow-http-parser.adb:213:16]
  ; RETURN from Parse_Head
  %t1335 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1337 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 431)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1335, ptr %t1337, i64 1065, i1 false)  ; record return copy
  ret ptr %t1335
L589:
  br label %L585
  ; -- END IF
L585:
  ; [sparrow-http-parser.adb:216:13]
  ; ASSIGN Value_First :=
  %t1339 = load i32, ptr %colon_s12077, !range !9
  %t1340 = add i32 0, 1
  %t1342 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1339, i32 %t1340)
  %t1343 = extractvalue {i32, i1} %t1342, 0
  %t1344 = extractvalue {i32, i1} %t1342, 1
  br i1 %t1344, label %L590, label %L591, !prof !0
L590:
  br label %L330  ; arithmetic overflow
L591:
  %t1348 = icmp sge i32 %t1343, 1
  %t1349 = icmp sle i32 %t1343, 2147483647
  %t1350 = and i1 %t1348, %t1349
  br i1 %t1350, label %L593, label %L592, !prof !1
L592:
  br label %L330  ; bound check
L593:
  store i32 %t1343, ptr %value_first_s12078  ; assignment
  ; [sparrow-http-parser.adb:217:13]
  ; ASSIGN Value_Last :=
  %t1351 = load i32, ptr %next_line_end_s12076, !range !9
  %t1352 = add i32 0, 1
  %t1354 = sub nsw i32 %t1351, %t1352  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t1354, ptr %value_last_s12079  ; assignment
  ; [sparrow-http-parser.adb:218:13]
  ; LOOP (anonymous)
  %iteration.mark.1356 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L594
  ; -- loop header (L594)
L594:
  ; -- WHILE condition
  %t1357 = load i32, ptr %value_first_s12078, !range !9
  %t1358 = load i32, ptr %value_last_s12079, !range !8
  %t1359 = icmp sle i32 %t1357, %t1358
  %t1360 = zext i1 %t1359 to i8
  %t1361 = icmp ne i8 %t1360, 0
  br label %Landthen_check599
Landthen_check599:
  br i1 %t1361, label %Landthen_right597, label %Landthen_done598
Landthen_right597:
  ; apply Request (symbol)
  %t1362 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1363 = extractvalue {ptr, ptr} %t1362, 0
  %a.bounds.1364 = extractvalue {ptr, ptr} %t1362, 1
  %a1.first.addr.1365 = getelementptr inbounds i32, ptr %a.bounds.1364, i32 0
  %a1.first.1366 = load i32, ptr %a1.first.addr.1365
  %a1.last.addr.1367 = getelementptr inbounds i32, ptr %a.bounds.1364, i32 1
  %a1.last.1368 = load i32, ptr %a1.last.addr.1367
  %t1369 = load i32, ptr %value_first_s12078, !range !9
  %a.last.1370 = sext i32 %t1369 to i64
  %t1371 = sext i32 %a1.first.1366 to i64
  %t1372 = sext i32 %a1.last.1368 to i64
  %index.offset.1373 = sub i64 %a.last.1370, %t1371  ; index - first
  %t1374 = sub i64 %t1372, %t1371
  %t1375 = add i64 %t1374, 1
  %t1376 = icmp slt i64 %t1375, 1
  %index.room.1377 = select i1 %t1376, i64 0, i64 %t1375  ; the elements
  %index.outside.1378 = icmp uge i64 %index.offset.1373, %index.room.1377
  br i1 %index.outside.1378, label %L600, label %L601, !prof !0
L600:
  br label %L330  ; index check failed
L601:
  %t1379 = sext i32 %t1369 to i64
  %t1380 = sext i32 %a1.first.1366 to i64
  %elt.offset.1381 = sub nsw i64 %t1379, %t1380  ; index - A'FIRST
  %a.elt.addr.1382 = getelementptr inbounds i8, ptr %a.data.1363, i64 %elt.offset.1381  ; &A (I)
  %a.elt.1383 = load i8, ptr %a.elt.addr.1382  ; A (I)
  store i1 true, ptr %t1384
  %t1385 = add i8 0, 32
  %t1386 = icmp eq i8 %a.elt.1383, %t1385
  %t1387 = xor i1 %t1386, 1
  %t1388 = load i1, ptr %t1384
  %t1389 = and i1 %t1388, %t1387
  store i1 %t1389, ptr %t1384
  %t1390 = load i1, ptr %t1384
  br i1 %t1390, label %L603, label %L602  ; try the next choice while none has matched
L603:
  %t1392 = icmp eq i8 %a.elt.1383, 9
  %t1393 = xor i1 %t1392, 1
  %t1394 = load i1, ptr %t1384
  %t1395 = and i1 %t1394, %t1393
  store i1 %t1395, ptr %t1384
  br label %L602
L602:
  %t1396 = load i1, ptr %t1384
  %t1397 = xor i1 %t1396, 1
  %t1398 = zext i1 %t1397 to i8
  %t1399 = icmp ne i8 %t1398, 0
  br label %Landthen_merge604
Landthen_merge604:
  br label %Landthen_done598
Landthen_done598:
  %t1400 = phi i1 [ false, %Landthen_check599 ], [ %t1399, %Landthen_merge604 ]
  %t1401 = zext i1 %t1400 to i8
  %t1402 = icmp ne i8 %t1401, 0
  br i1 %t1402, label %L595, label %L596  ; WHILE cond -> body/exit
  ; -- loop body (L595)
L595:
  ; [sparrow-http-parser.adb:219:16]
  ; ASSIGN Value_First :=
  %t1403 = load i32, ptr %value_first_s12078, !range !9
  %t1404 = add i32 0, 1
  %t1406 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1403, i32 %t1404)
  %t1407 = extractvalue {i32, i1} %t1406, 0
  %t1408 = extractvalue {i32, i1} %t1406, 1
  br i1 %t1408, label %L605, label %L606, !prof !0
L605:
  br label %L330  ; arithmetic overflow
L606:
  %t1412 = icmp sge i32 %t1407, 1
  %t1413 = icmp sle i32 %t1407, 2147483647
  %t1414 = and i1 %t1412, %t1413
  br i1 %t1414, label %L608, label %L607, !prof !1
L607:
  br label %L330  ; bound check
L608:
  store i32 %t1407, ptr %value_first_s12078  ; assignment
  ; -- back to loop header
  br label %L594
  ; -- END LOOP (L596)
L596:
  ; [sparrow-http-parser.adb:221:13]
  ; LOOP (anonymous)
  %iteration.mark.1415 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L609
  ; -- loop header (L609)
L609:
  ; -- WHILE condition
  %t1416 = load i32, ptr %value_last_s12079, !range !8
  %t1417 = load i32, ptr %value_first_s12078, !range !9
  %t1418 = icmp sge i32 %t1416, %t1417
  %t1419 = zext i1 %t1418 to i8
  %t1420 = icmp ne i8 %t1419, 0
  br label %Landthen_check614
Landthen_check614:
  br i1 %t1420, label %Landthen_right612, label %Landthen_done613
Landthen_right612:
  ; apply Request (symbol)
  %t1421 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1422 = extractvalue {ptr, ptr} %t1421, 0
  %a.bounds.1423 = extractvalue {ptr, ptr} %t1421, 1
  %a1.first.addr.1424 = getelementptr inbounds i32, ptr %a.bounds.1423, i32 0
  %a1.first.1425 = load i32, ptr %a1.first.addr.1424
  %a1.last.addr.1426 = getelementptr inbounds i32, ptr %a.bounds.1423, i32 1
  %a1.last.1427 = load i32, ptr %a1.last.addr.1426
  %t1428 = load i32, ptr %value_last_s12079, !range !8
  %a.last.1429 = sext i32 %t1428 to i64
  %t1430 = sext i32 %a1.first.1425 to i64
  %t1431 = sext i32 %a1.last.1427 to i64
  %index.offset.1432 = sub i64 %a.last.1429, %t1430  ; index - first
  %t1433 = sub i64 %t1431, %t1430
  %t1434 = add i64 %t1433, 1
  %t1435 = icmp slt i64 %t1434, 1
  %index.room.1436 = select i1 %t1435, i64 0, i64 %t1434  ; the elements
  %index.outside.1437 = icmp uge i64 %index.offset.1432, %index.room.1436
  br i1 %index.outside.1437, label %L615, label %L616, !prof !0
L615:
  br label %L330  ; index check failed
L616:
  %t1438 = sext i32 %t1428 to i64
  %t1439 = sext i32 %a1.first.1425 to i64
  %elt.offset.1440 = sub nsw i64 %t1438, %t1439  ; index - A'FIRST
  %a.elt.addr.1441 = getelementptr inbounds i8, ptr %a.data.1422, i64 %elt.offset.1440  ; &A (I)
  %a.elt.1442 = load i8, ptr %a.elt.addr.1441  ; A (I)
  store i1 true, ptr %t1443
  %t1444 = add i8 0, 32
  %t1445 = icmp eq i8 %a.elt.1442, %t1444
  %t1446 = xor i1 %t1445, 1
  %t1447 = load i1, ptr %t1443
  %t1448 = and i1 %t1447, %t1446
  store i1 %t1448, ptr %t1443
  %t1449 = load i1, ptr %t1443
  br i1 %t1449, label %L618, label %L617  ; try the next choice while none has matched
L618:
  %t1451 = icmp eq i8 %a.elt.1442, 9
  %t1452 = xor i1 %t1451, 1
  %t1453 = load i1, ptr %t1443
  %t1454 = and i1 %t1453, %t1452
  store i1 %t1454, ptr %t1443
  br label %L617
L617:
  %t1455 = load i1, ptr %t1443
  %t1456 = xor i1 %t1455, 1
  %t1457 = zext i1 %t1456 to i8
  %t1458 = icmp ne i8 %t1457, 0
  br label %Landthen_merge619
Landthen_merge619:
  br label %Landthen_done613
Landthen_done613:
  %t1459 = phi i1 [ false, %Landthen_check614 ], [ %t1458, %Landthen_merge619 ]
  %t1460 = zext i1 %t1459 to i8
  %t1461 = icmp ne i8 %t1460, 0
  br i1 %t1461, label %L610, label %L611  ; WHILE cond -> body/exit
  ; -- loop body (L610)
L610:
  ; [sparrow-http-parser.adb:222:16]
  ; ASSIGN Value_Last :=
  %t1462 = load i32, ptr %value_last_s12079, !range !8
  %t1463 = add i32 0, 1
  %t1465 = sub nsw i32 %t1462, %t1463  ; wrapping here is erroneous or impossible
  %t1469 = icmp sge i32 %t1465, 0
  %t1470 = icmp sle i32 %t1465, 2147483647
  %t1471 = and i1 %t1469, %t1470
  br i1 %t1471, label %L621, label %L620, !prof !1
L620:
  br label %L330  ; bound check
L621:
  store i32 %t1465, ptr %value_last_s12079  ; assignment
  ; -- back to loop header
  br label %L609
  ; -- END LOOP (L611)
L611:
  ; [sparrow-http-parser.adb:226:13]
  ; BLOCK (anonymous)
  %ss.mark.entry.1473 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1473, ptr %ss.mark.1472
  ; [sparrow-http-parser.adb:227:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Field_Value (function)
  ; apply Request (symbol)
  %t1474 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1475 = extractvalue {ptr, ptr} %t1474, 0
  %a.bounds.1476 = extractvalue {ptr, ptr} %t1474, 1
  %a1.first.addr.1477 = getelementptr inbounds i32, ptr %a.bounds.1476, i32 0
  %a1.first.1478 = load i32, ptr %a1.first.addr.1477
  %a1.last.addr.1479 = getelementptr inbounds i32, ptr %a.bounds.1476, i32 1
  %a1.last.1480 = load i32, ptr %a1.last.addr.1479
  %t1481 = load i32, ptr %value_first_s12078, !range !9
  %t1482 = load i32, ptr %value_last_s12079, !range !8
  %t1483 = icmp slt i32 %t1481, %a1.first.1478
  %t1484 = icmp sgt i32 %t1481, %a1.last.1480
  %t1485 = or i1 %t1483, %t1484
  %t1486 = icmp slt i32 %t1482, %a1.first.1478
  %t1487 = or i1 %t1485, %t1486
  %t1488 = icmp sgt i32 %t1482, %a1.last.1480
  %t1489 = or i1 %t1487, %t1488
  %t1490 = icmp sle i32 %t1481, %t1482
  %t1491 = and i1 %t1489, %t1490
  br i1 %t1491, label %L623, label %L624, !prof !0
L623:
  br label %L330  ; slice bound outside array
L624:
  %t1492 = sub i32 %t1481, %a1.first.1478
  %slice.data.1493 = getelementptr inbounds [1 x i8], ptr %a.data.1475, i32 %t1492  ; &A (slice'FIRST)
  %a1.first.addr.1495 = getelementptr inbounds i32, ptr %a.bounds.slot.1494, i32 0
  store i32 %t1481, ptr %a1.first.addr.1495
  %a1.last.addr.1496 = getelementptr inbounds i32, ptr %a.bounds.slot.1494, i32 1
  store i32 %t1482, ptr %a1.last.addr.1496
  %fat.data.1497 = insertvalue {ptr, ptr} undef, ptr %slice.data.1493, 0
  %fat.1498 = insertvalue {ptr, ptr} %fat.data.1497, ptr %a.bounds.slot.1494, 1
  %t1499 = call i8 @sparrow__http__parser__is_field_value_s3862502820({ptr, ptr} %fat.1498)
  %t1501 = icmp ne i8 %t1499, 0
  %t1502 = xor i1 %t1501, 1
  %t1500 = zext i1 %t1502 to i8
  %t1503 = icmp ne i8 %t1500, 0
  br i1 %t1503, label %L625, label %L626  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L625:
  ; [sparrow-http-parser.adb:228:19]
  ; RETURN from Parse_Head
  %t1504 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1506 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1504, ptr %t1506, i64 1065, i1 false)  ; record return copy
  ret ptr %t1504
L626:
  br label %L622
  ; -- END IF
L622:
  ; [sparrow-http-parser.adb:231:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Name (function)
  ; apply Request (symbol)
  %t1508 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1509 = extractvalue {ptr, ptr} %t1508, 0
  %a.bounds.1510 = extractvalue {ptr, ptr} %t1508, 1
  %a1.first.addr.1511 = getelementptr inbounds i32, ptr %a.bounds.1510, i32 0
  %a1.first.1512 = load i32, ptr %a1.first.addr.1511
  %a1.last.addr.1513 = getelementptr inbounds i32, ptr %a.bounds.1510, i32 1
  %a1.last.1514 = load i32, ptr %a1.last.addr.1513
  %t1515 = load i32, ptr %line_first_s12067, !range !9
  %t1516 = load i32, ptr %colon_s12077, !range !9
  %t1517 = add i32 0, 1
  %t1519 = sub nsw i32 %t1516, %t1517  ; wrapping here is erroneous or impossible
  %t1520 = icmp slt i32 %t1515, %a1.first.1512
  %t1521 = icmp sgt i32 %t1515, %a1.last.1514
  %t1522 = or i1 %t1520, %t1521
  %t1523 = icmp slt i32 %t1519, %a1.first.1512
  %t1524 = or i1 %t1522, %t1523
  %t1525 = icmp sgt i32 %t1519, %a1.last.1514
  %t1526 = or i1 %t1524, %t1525
  %t1527 = icmp sle i32 %t1515, %t1519
  %t1528 = and i1 %t1526, %t1527
  br i1 %t1528, label %L628, label %L629, !prof !0
L628:
  br label %L330  ; slice bound outside array
L629:
  %t1529 = sub i32 %t1515, %a1.first.1512
  %slice.data.1530 = getelementptr inbounds [1 x i8], ptr %a.data.1509, i32 %t1529  ; &A (slice'FIRST)
  %a1.first.addr.1532 = getelementptr inbounds i32, ptr %a.bounds.slot.1531, i32 0
  store i32 %t1515, ptr %a1.first.addr.1532
  %a1.last.addr.1533 = getelementptr inbounds i32, ptr %a.bounds.slot.1531, i32 1
  store i32 %t1519, ptr %a1.last.addr.1533
  %fat.data.1534 = insertvalue {ptr, ptr} undef, ptr %slice.data.1530, 0
  %fat.1535 = insertvalue {ptr, ptr} %fat.data.1534, ptr %a.bounds.slot.1531, 1
  %t1536 = getelementptr [14 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.1537 = insertvalue {ptr, ptr} undef, ptr %t1536, 0
  %fat.1538 = insertvalue {ptr, ptr} %fat.data.1537, ptr @.bnd12, 1
  %t1539 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat.1535, {ptr, ptr} %fat.1538)
  %t1540 = icmp ne i8 %t1539, 0
  br i1 %t1540, label %L630, label %L631  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L630:
  ; [sparrow-http-parser.adb:232:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.1542 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1542, ptr %ss.mark.1541
  ; [sparrow-http-parser.adb:233:22]
  ; CONST Field : ptr
  ; apply Body_Length_Of (function)
  ; apply Request (symbol)
  %t1544 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1545 = extractvalue {ptr, ptr} %t1544, 0
  %a.bounds.1546 = extractvalue {ptr, ptr} %t1544, 1
  %a1.first.addr.1547 = getelementptr inbounds i32, ptr %a.bounds.1546, i32 0
  %a1.first.1548 = load i32, ptr %a1.first.addr.1547
  %a1.last.addr.1549 = getelementptr inbounds i32, ptr %a.bounds.1546, i32 1
  %a1.last.1550 = load i32, ptr %a1.last.addr.1549
  %t1551 = load i32, ptr %value_first_s12078, !range !9
  %t1552 = load i32, ptr %value_last_s12079, !range !8
  %t1553 = icmp slt i32 %t1551, %a1.first.1548
  %t1554 = icmp sgt i32 %t1551, %a1.last.1550
  %t1555 = or i1 %t1553, %t1554
  %t1556 = icmp slt i32 %t1552, %a1.first.1548
  %t1557 = or i1 %t1555, %t1556
  %t1558 = icmp sgt i32 %t1552, %a1.last.1550
  %t1559 = or i1 %t1557, %t1558
  %t1560 = icmp sle i32 %t1551, %t1552
  %t1561 = and i1 %t1559, %t1560
  br i1 %t1561, label %L632, label %L633, !prof !0
L632:
  br label %L330  ; slice bound outside array
L633:
  %t1562 = sub i32 %t1551, %a1.first.1548
  %slice.data.1563 = getelementptr inbounds [1 x i8], ptr %a.data.1545, i32 %t1562  ; &A (slice'FIRST)
  %a1.first.addr.1565 = getelementptr inbounds i32, ptr %a.bounds.slot.1564, i32 0
  store i32 %t1551, ptr %a1.first.addr.1565
  %a1.last.addr.1566 = getelementptr inbounds i32, ptr %a.bounds.slot.1564, i32 1
  store i32 %t1552, ptr %a1.last.addr.1566
  %fat.data.1567 = insertvalue {ptr, ptr} undef, ptr %slice.data.1563, 0
  %fat.1568 = insertvalue {ptr, ptr} %fat.data.1567, ptr %a.bounds.slot.1564, 1
  ; apply Body_Size (type conversion)
  %t1571 = getelementptr i8, ptr %within_limits_s12060, i64 4  ; field
  %t1572 = load i32, ptr %t1571  ; .Max_Body_Length
  ; bound check omitted: the operands confine the value to Long
  %t1573 = sext i32 %t1572 to i64
  %t1575 = getelementptr i8, ptr %within_limits_s12060, i64 8  ; field
  %t1576 = load i64, ptr %t1575  ; .Max_Streamed_Length
  %t1577 = icmp sgt i64 %t1573, %t1576
  %t1569 = select i1 %t1577, i64 %t1573, i64 %t1576  ; 'MAX
  %t1580 = sext i32 0 to i64
  %t1581 = icmp sge i64 %t1569, %t1580
  %t1582 = icmp sle i64 %t1569, 4611686018427387904
  %t1583 = and i1 %t1581, %t1582
  br i1 %t1583, label %L635, label %L634, !prof !1
L634:
  br label %L330  ; bound check
L635:
  %t1584 = call ptr @sparrow__http__parser__body_length_of_s2513504123({ptr, ptr} %fat.1568, i64 %t1569)
  call void @llvm.memmove.p0.p0.i64(ptr %field_s12080, ptr %t1584, i64 9, i1 false)
  ; [sparrow-http-parser.adb:238:22]
  ; IF statement
  ; -- evaluate condition
  %t1587 = getelementptr i8, ptr %field_s12080, i64 0  ; field
  %t1588 = load i8, ptr %t1587  ; .Valid
  %t1590 = icmp ne i8 %t1588, 0
  %t1591 = xor i1 %t1590, 1
  %t1589 = zext i1 %t1591 to i8
  %t1592 = icmp ne i8 %t1589, 0
  br i1 %t1592, label %L637, label %L638  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L637:
  ; [sparrow-http-parser.adb:239:25]
  ; RETURN from Parse_Head
  %t1593 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1595 = getelementptr i8, ptr %field_s12080, i64 0  ; field
  %t1596 = load i8, ptr %t1595  ; .Valid
  %t1598 = icmp eq i8 %t1596, 0
  br i1 %t1598, label %L640, label %L639, !prof !1
L639:
  br label %L330  ; discriminant check failed
L640:
  %t1599 = getelementptr i8, ptr %field_s12080, i64 1  ; field
  %t1600 = load i16, ptr %t1599  ; .Status
  %t1601 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 %t1600)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1593, ptr %t1601, i64 1065, i1 false)  ; record return copy
  ret ptr %t1593

  ; -- ELSIF #1
  ; [sparrow-http-parser.adb:240:22]
L638:
  %t1604 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1605 = load i8, ptr %t1604  ; .Outcome
  %t1607 = icmp eq i8 %t1605, 0
  br i1 %t1607, label %L642, label %L641, !prof !1
L641:
  br label %L330  ; discriminant check failed
L642:
  %t1608 = getelementptr i8, ptr %result_s12072, i64 1063  ; field
  %t1609 = load i8, ptr %t1608  ; .Chunked
  %t1610 = icmp ne i8 %t1609, 0
  br i1 %t1610, label %L643, label %L644  ; ELSIF cond
L643:
  ; [sparrow-http-parser.adb:241:25]
  ; RETURN from Parse_Head
  %t1611 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1613 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1611, ptr %t1613, i64 1065, i1 false)  ; record return copy
  ret ptr %t1611

  ; -- ELSIF #2
  ; [sparrow-http-parser.adb:242:22]
L644:
  %t1615 = load i8, ptr %has_length_s12070, !range !12
  %t1616 = icmp ne i8 %t1615, 0
  br label %Landthen_check647
Landthen_check647:
  br i1 %t1616, label %Landthen_right645, label %Landthen_done646
Landthen_right645:
  %t1618 = getelementptr i8, ptr %field_s12080, i64 0  ; field
  %t1619 = load i8, ptr %t1618  ; .Valid
  %t1621 = icmp eq i8 %t1619, 1
  br i1 %t1621, label %L649, label %L648, !prof !1
L648:
  br label %L330  ; discriminant check failed
L649:
  %t1622 = getelementptr i8, ptr %field_s12080, i64 1  ; field
  %t1623 = load i64, ptr %t1622  ; .Value
  %t1625 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1626 = load i8, ptr %t1625  ; .Outcome
  %t1628 = icmp eq i8 %t1626, 0
  br i1 %t1628, label %L651, label %L650, !prof !1
L650:
  br label %L330  ; discriminant check failed
L651:
  %t1629 = getelementptr i8, ptr %result_s12072, i64 1055  ; field
  %t1630 = load i64, ptr %t1629  ; .Body_Length
  %t1631 = icmp ne i64 %t1623, %t1630
  %t1632 = zext i1 %t1631 to i8
  %t1633 = icmp ne i8 %t1632, 0
  br label %Landthen_merge652
Landthen_merge652:
  br label %Landthen_done646
Landthen_done646:
  %t1634 = phi i1 [ false, %Landthen_check647 ], [ %t1633, %Landthen_merge652 ]
  %t1635 = zext i1 %t1634 to i8
  %t1636 = icmp ne i8 %t1635, 0
  br i1 %t1636, label %L653, label %L654  ; ELSIF cond
L653:
  ; [sparrow-http-parser.adb:243:25]
  ; RETURN from Parse_Head
  %t1637 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1639 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1637, ptr %t1639, i64 1065, i1 false)  ; record return copy
  ret ptr %t1637
L654:
  br label %L636
  ; -- END IF
L636:
  ; [sparrow-http-parser.adb:245:22]
  ; ASSIGN Has_Length :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_length_s12070  ; assignment
  ; [sparrow-http-parser.adb:246:22]
  ; ASSIGN .Body_Length :=
  %t1644 = getelementptr i8, ptr %result_s12072, i64 1055  ; field
  %t1646 = getelementptr i8, ptr %field_s12080, i64 0  ; field
  %t1647 = load i8, ptr %t1646  ; .Valid
  %t1649 = icmp eq i8 %t1647, 1
  br i1 %t1649, label %L656, label %L655, !prof !1
L655:
  br label %L330  ; discriminant check failed
L656:
  %t1650 = getelementptr i8, ptr %field_s12080, i64 1  ; field
  %t1651 = load i64, ptr %t1650  ; .Value
  ; bound check omitted: the operands confine the value to Long
  store i64 %t1651, ptr %t1644  ; assignment
  %ss.mark.held.1652 = load { ptr, i64, i64 }, ptr %ss.mark.1541
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1652)  ; secondary stack master left
  br label %L627

  ; -- ELSIF #1
  ; [sparrow-http-parser.adb:248:16]
L631:
  ; apply Same_Name (function)
  ; apply Request (symbol)
  %t1653 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1654 = extractvalue {ptr, ptr} %t1653, 0
  %a.bounds.1655 = extractvalue {ptr, ptr} %t1653, 1
  %a1.first.addr.1656 = getelementptr inbounds i32, ptr %a.bounds.1655, i32 0
  %a1.first.1657 = load i32, ptr %a1.first.addr.1656
  %a1.last.addr.1658 = getelementptr inbounds i32, ptr %a.bounds.1655, i32 1
  %a1.last.1659 = load i32, ptr %a1.last.addr.1658
  %t1660 = load i32, ptr %line_first_s12067, !range !9
  %t1661 = load i32, ptr %colon_s12077, !range !9
  %t1662 = add i32 0, 1
  %t1664 = sub nsw i32 %t1661, %t1662  ; wrapping here is erroneous or impossible
  %t1665 = icmp slt i32 %t1660, %a1.first.1657
  %t1666 = icmp sgt i32 %t1660, %a1.last.1659
  %t1667 = or i1 %t1665, %t1666
  %t1668 = icmp slt i32 %t1664, %a1.first.1657
  %t1669 = or i1 %t1667, %t1668
  %t1670 = icmp sgt i32 %t1664, %a1.last.1659
  %t1671 = or i1 %t1669, %t1670
  %t1672 = icmp sle i32 %t1660, %t1664
  %t1673 = and i1 %t1671, %t1672
  br i1 %t1673, label %L657, label %L658, !prof !0
L657:
  br label %L330  ; slice bound outside array
L658:
  %t1674 = sub i32 %t1660, %a1.first.1657
  %slice.data.1675 = getelementptr inbounds [1 x i8], ptr %a.data.1654, i32 %t1674  ; &A (slice'FIRST)
  %a1.first.addr.1677 = getelementptr inbounds i32, ptr %a.bounds.slot.1676, i32 0
  store i32 %t1660, ptr %a1.first.addr.1677
  %a1.last.addr.1678 = getelementptr inbounds i32, ptr %a.bounds.slot.1676, i32 1
  store i32 %t1664, ptr %a1.last.addr.1678
  %fat.data.1679 = insertvalue {ptr, ptr} undef, ptr %slice.data.1675, 0
  %fat.1680 = insertvalue {ptr, ptr} %fat.data.1679, ptr %a.bounds.slot.1676, 1
  %t1681 = getelementptr [17 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.1682 = insertvalue {ptr, ptr} undef, ptr %t1681, 0
  %fat.1683 = insertvalue {ptr, ptr} %fat.data.1682, ptr @.bnd13, 1
  %t1684 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat.1680, {ptr, ptr} %fat.1683)
  %t1685 = icmp ne i8 %t1684, 0
  br i1 %t1685, label %L659, label %L660  ; ELSIF cond
L659:
  ; [sparrow-http-parser.adb:249:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Name (function)
  ; apply Request (symbol)
  %t1686 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1687 = extractvalue {ptr, ptr} %t1686, 0
  %a.bounds.1688 = extractvalue {ptr, ptr} %t1686, 1
  %a1.first.addr.1689 = getelementptr inbounds i32, ptr %a.bounds.1688, i32 0
  %a1.first.1690 = load i32, ptr %a1.first.addr.1689
  %a1.last.addr.1691 = getelementptr inbounds i32, ptr %a.bounds.1688, i32 1
  %a1.last.1692 = load i32, ptr %a1.last.addr.1691
  %t1693 = load i32, ptr %value_first_s12078, !range !9
  %t1694 = load i32, ptr %value_last_s12079, !range !8
  %t1695 = icmp slt i32 %t1693, %a1.first.1690
  %t1696 = icmp sgt i32 %t1693, %a1.last.1692
  %t1697 = or i1 %t1695, %t1696
  %t1698 = icmp slt i32 %t1694, %a1.first.1690
  %t1699 = or i1 %t1697, %t1698
  %t1700 = icmp sgt i32 %t1694, %a1.last.1692
  %t1701 = or i1 %t1699, %t1700
  %t1702 = icmp sle i32 %t1693, %t1694
  %t1703 = and i1 %t1701, %t1702
  br i1 %t1703, label %L662, label %L663, !prof !0
L662:
  br label %L330  ; slice bound outside array
L663:
  %t1704 = sub i32 %t1693, %a1.first.1690
  %slice.data.1705 = getelementptr inbounds [1 x i8], ptr %a.data.1687, i32 %t1704  ; &A (slice'FIRST)
  %a1.first.addr.1707 = getelementptr inbounds i32, ptr %a.bounds.slot.1706, i32 0
  store i32 %t1693, ptr %a1.first.addr.1707
  %a1.last.addr.1708 = getelementptr inbounds i32, ptr %a.bounds.slot.1706, i32 1
  store i32 %t1694, ptr %a1.last.addr.1708
  %fat.data.1709 = insertvalue {ptr, ptr} undef, ptr %slice.data.1705, 0
  %fat.1710 = insertvalue {ptr, ptr} %fat.data.1709, ptr %a.bounds.slot.1706, 1
  %t1711 = getelementptr [7 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.1712 = insertvalue {ptr, ptr} undef, ptr %t1711, 0
  %fat.1713 = insertvalue {ptr, ptr} %fat.data.1712, ptr @.bnd14, 1
  %t1714 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat.1710, {ptr, ptr} %fat.1713)
  %t1716 = icmp ne i8 %t1714, 0
  %t1717 = xor i1 %t1716, 1
  %t1715 = zext i1 %t1717 to i8
  %t1718 = icmp ne i8 %t1715, 0
  br i1 %t1718, label %L664, label %L665  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L664:
  ; [sparrow-http-parser.adb:250:22]
  ; RETURN from Parse_Head
  %t1719 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1721 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 501)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1719, ptr %t1721, i64 1065, i1 false)  ; record return copy
  ret ptr %t1719

  ; -- ELSIF #1
  ; [sparrow-http-parser.adb:251:19]
L665:
  %t1723 = load i8, ptr %has_length_s12070, !range !12
  %t1724 = icmp ne i8 %t1723, 0
  br label %Lorelse_check668
Lorelse_check668:
  br i1 %t1724, label %Lorelse_done667, label %Lorelse_right666
Lorelse_right666:
  %t1726 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1727 = load i8, ptr %t1726  ; .Outcome
  %t1729 = icmp eq i8 %t1727, 0
  br i1 %t1729, label %L670, label %L669, !prof !1
L669:
  br label %L330  ; discriminant check failed
L670:
  %t1730 = getelementptr i8, ptr %result_s12072, i64 1063  ; field
  %t1731 = load i8, ptr %t1730  ; .Chunked
  %t1732 = icmp ne i8 %t1731, 0
  br label %Lorelse_merge671
Lorelse_merge671:
  br label %Lorelse_done667
Lorelse_done667:
  %t1733 = phi i1 [ true, %Lorelse_check668 ], [ %t1732, %Lorelse_merge671 ]
  %t1734 = zext i1 %t1733 to i8
  %t1735 = icmp ne i8 %t1734, 0
  br i1 %t1735, label %L672, label %L673  ; ELSIF cond
L672:
  ; [sparrow-http-parser.adb:252:22]
  ; RETURN from Parse_Head
  %t1736 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1738 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1736, ptr %t1738, i64 1065, i1 false)  ; record return copy
  ret ptr %t1736
L673:
  br label %L661
  ; -- END IF
L661:
  ; [sparrow-http-parser.adb:254:19]
  ; ASSIGN .Chunked :=
  %t1741 = getelementptr i8, ptr %result_s12072, i64 1063  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t1741  ; assignment
  br label %L627

  ; -- ELSIF #2
  ; [sparrow-http-parser.adb:255:16]
L660:
  ; apply Same_Name (function)
  ; apply Request (symbol)
  %t1743 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1744 = extractvalue {ptr, ptr} %t1743, 0
  %a.bounds.1745 = extractvalue {ptr, ptr} %t1743, 1
  %a1.first.addr.1746 = getelementptr inbounds i32, ptr %a.bounds.1745, i32 0
  %a1.first.1747 = load i32, ptr %a1.first.addr.1746
  %a1.last.addr.1748 = getelementptr inbounds i32, ptr %a.bounds.1745, i32 1
  %a1.last.1749 = load i32, ptr %a1.last.addr.1748
  %t1750 = load i32, ptr %line_first_s12067, !range !9
  %t1751 = load i32, ptr %colon_s12077, !range !9
  %t1752 = add i32 0, 1
  %t1754 = sub nsw i32 %t1751, %t1752  ; wrapping here is erroneous or impossible
  %t1755 = icmp slt i32 %t1750, %a1.first.1747
  %t1756 = icmp sgt i32 %t1750, %a1.last.1749
  %t1757 = or i1 %t1755, %t1756
  %t1758 = icmp slt i32 %t1754, %a1.first.1747
  %t1759 = or i1 %t1757, %t1758
  %t1760 = icmp sgt i32 %t1754, %a1.last.1749
  %t1761 = or i1 %t1759, %t1760
  %t1762 = icmp sle i32 %t1750, %t1754
  %t1763 = and i1 %t1761, %t1762
  br i1 %t1763, label %L674, label %L675, !prof !0
L674:
  br label %L330  ; slice bound outside array
L675:
  %t1764 = sub i32 %t1750, %a1.first.1747
  %slice.data.1765 = getelementptr inbounds [1 x i8], ptr %a.data.1744, i32 %t1764  ; &A (slice'FIRST)
  %a1.first.addr.1767 = getelementptr inbounds i32, ptr %a.bounds.slot.1766, i32 0
  store i32 %t1750, ptr %a1.first.addr.1767
  %a1.last.addr.1768 = getelementptr inbounds i32, ptr %a.bounds.slot.1766, i32 1
  store i32 %t1754, ptr %a1.last.addr.1768
  %fat.data.1769 = insertvalue {ptr, ptr} undef, ptr %slice.data.1765, 0
  %fat.1770 = insertvalue {ptr, ptr} %fat.data.1769, ptr %a.bounds.slot.1766, 1
  %t1771 = getelementptr [4 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.1772 = insertvalue {ptr, ptr} undef, ptr %t1771, 0
  %fat.1773 = insertvalue {ptr, ptr} %fat.data.1772, ptr @.bnd15, 1
  %t1774 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat.1770, {ptr, ptr} %fat.1773)
  %t1775 = icmp ne i8 %t1774, 0
  br i1 %t1775, label %L676, label %L677  ; ELSIF cond
L676:
  ; [sparrow-http-parser.adb:256:19]
  ; IF statement
  ; -- evaluate condition
  %t1776 = load i8, ptr %has_host_s12069, !range !12
  %t1777 = icmp ne i8 %t1776, 0
  br i1 %t1777, label %L679, label %L680  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L679:
  ; [sparrow-http-parser.adb:257:22]
  ; RETURN from Parse_Head
  %t1778 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1780 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1778, ptr %t1780, i64 1065, i1 false)  ; record return copy
  ret ptr %t1778
L680:
  br label %L678
  ; -- END IF
L678:
  ; [sparrow-http-parser.adb:259:19]
  ; ASSIGN Has_Host :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_host_s12069  ; assignment
  br label %L627

  ; -- ELSIF #3
  ; [sparrow-http-parser.adb:260:16]
L677:
  ; apply Same_Name (function)
  ; apply Request (symbol)
  %t1784 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1785 = extractvalue {ptr, ptr} %t1784, 0
  %a.bounds.1786 = extractvalue {ptr, ptr} %t1784, 1
  %a1.first.addr.1787 = getelementptr inbounds i32, ptr %a.bounds.1786, i32 0
  %a1.first.1788 = load i32, ptr %a1.first.addr.1787
  %a1.last.addr.1789 = getelementptr inbounds i32, ptr %a.bounds.1786, i32 1
  %a1.last.1790 = load i32, ptr %a1.last.addr.1789
  %t1791 = load i32, ptr %line_first_s12067, !range !9
  %t1792 = load i32, ptr %colon_s12077, !range !9
  %t1793 = add i32 0, 1
  %t1795 = sub nsw i32 %t1792, %t1793  ; wrapping here is erroneous or impossible
  %t1796 = icmp slt i32 %t1791, %a1.first.1788
  %t1797 = icmp sgt i32 %t1791, %a1.last.1790
  %t1798 = or i1 %t1796, %t1797
  %t1799 = icmp slt i32 %t1795, %a1.first.1788
  %t1800 = or i1 %t1798, %t1799
  %t1801 = icmp sgt i32 %t1795, %a1.last.1790
  %t1802 = or i1 %t1800, %t1801
  %t1803 = icmp sle i32 %t1791, %t1795
  %t1804 = and i1 %t1802, %t1803
  br i1 %t1804, label %L681, label %L682, !prof !0
L681:
  br label %L330  ; slice bound outside array
L682:
  %t1805 = sub i32 %t1791, %a1.first.1788
  %slice.data.1806 = getelementptr inbounds [1 x i8], ptr %a.data.1785, i32 %t1805  ; &A (slice'FIRST)
  %a1.first.addr.1808 = getelementptr inbounds i32, ptr %a.bounds.slot.1807, i32 0
  store i32 %t1791, ptr %a1.first.addr.1808
  %a1.last.addr.1809 = getelementptr inbounds i32, ptr %a.bounds.slot.1807, i32 1
  store i32 %t1795, ptr %a1.last.addr.1809
  %fat.data.1810 = insertvalue {ptr, ptr} undef, ptr %slice.data.1806, 0
  %fat.1811 = insertvalue {ptr, ptr} %fat.data.1810, ptr %a.bounds.slot.1807, 1
  %t1812 = getelementptr [10 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.1813 = insertvalue {ptr, ptr} undef, ptr %t1812, 0
  %fat.1814 = insertvalue {ptr, ptr} %fat.data.1813, ptr @.bnd16, 1
  %t1815 = call i8 @sparrow__http__parser__same_name_s3429916118({ptr, ptr} %fat.1811, {ptr, ptr} %fat.1814)
  %t1816 = icmp ne i8 %t1815, 0
  br i1 %t1816, label %L683, label %L684  ; ELSIF cond
L683:
  ; [sparrow-http-parser.adb:261:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Contains_Token (function)
  ; apply Request (symbol)
  %t1817 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1818 = extractvalue {ptr, ptr} %t1817, 0
  %a.bounds.1819 = extractvalue {ptr, ptr} %t1817, 1
  %a1.first.addr.1820 = getelementptr inbounds i32, ptr %a.bounds.1819, i32 0
  %a1.first.1821 = load i32, ptr %a1.first.addr.1820
  %a1.last.addr.1822 = getelementptr inbounds i32, ptr %a.bounds.1819, i32 1
  %a1.last.1823 = load i32, ptr %a1.last.addr.1822
  %t1824 = load i32, ptr %value_first_s12078, !range !9
  %t1825 = load i32, ptr %value_last_s12079, !range !8
  %t1826 = icmp slt i32 %t1824, %a1.first.1821
  %t1827 = icmp sgt i32 %t1824, %a1.last.1823
  %t1828 = or i1 %t1826, %t1827
  %t1829 = icmp slt i32 %t1825, %a1.first.1821
  %t1830 = or i1 %t1828, %t1829
  %t1831 = icmp sgt i32 %t1825, %a1.last.1823
  %t1832 = or i1 %t1830, %t1831
  %t1833 = icmp sle i32 %t1824, %t1825
  %t1834 = and i1 %t1832, %t1833
  br i1 %t1834, label %L686, label %L687, !prof !0
L686:
  br label %L330  ; slice bound outside array
L687:
  %t1835 = sub i32 %t1824, %a1.first.1821
  %slice.data.1836 = getelementptr inbounds [1 x i8], ptr %a.data.1818, i32 %t1835  ; &A (slice'FIRST)
  %a1.first.addr.1838 = getelementptr inbounds i32, ptr %a.bounds.slot.1837, i32 0
  store i32 %t1824, ptr %a1.first.addr.1838
  %a1.last.addr.1839 = getelementptr inbounds i32, ptr %a.bounds.slot.1837, i32 1
  store i32 %t1825, ptr %a1.last.addr.1839
  %fat.data.1840 = insertvalue {ptr, ptr} undef, ptr %slice.data.1836, 0
  %fat.1841 = insertvalue {ptr, ptr} %fat.data.1840, ptr %a.bounds.slot.1837, 1
  %t1842 = getelementptr [5 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.1843 = insertvalue {ptr, ptr} undef, ptr %t1842, 0
  %fat.1844 = insertvalue {ptr, ptr} %fat.data.1843, ptr @.bnd17, 1
  %t1845 = call i8 @sparrow__http__parser__contains_token_s3429916118({ptr, ptr} %fat.1841, {ptr, ptr} %fat.1844)
  %t1846 = icmp ne i8 %t1845, 0
  br i1 %t1846, label %L688, label %L689  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L688:
  ; [sparrow-http-parser.adb:262:22]
  ; ASSIGN .Keep_Alive :=
  %t1848 = getelementptr i8, ptr %result_s12072, i64 1064  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t1848  ; assignment
  ; [sparrow-http-parser.adb:263:22]
  ; ASSIGN Wants_Alive :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %wants_alive_s12071  ; assignment
  br label %L685

  ; -- ELSIF #1
  ; [sparrow-http-parser.adb:264:19]
L689:
  %t1852 = load i8, ptr %http_1_0_s12068
  %t1853 = icmp ne i8 %t1852, 0
  br label %Landthen_check692
Landthen_check692:
  br i1 %t1853, label %Landthen_right690, label %Landthen_done691
Landthen_right690:
  ; apply Contains_Token (function)
  ; apply Request (symbol)
  %t1854 = load {ptr, ptr}, ptr %request_s12059
  %a.data.1855 = extractvalue {ptr, ptr} %t1854, 0
  %a.bounds.1856 = extractvalue {ptr, ptr} %t1854, 1
  %a1.first.addr.1857 = getelementptr inbounds i32, ptr %a.bounds.1856, i32 0
  %a1.first.1858 = load i32, ptr %a1.first.addr.1857
  %a1.last.addr.1859 = getelementptr inbounds i32, ptr %a.bounds.1856, i32 1
  %a1.last.1860 = load i32, ptr %a1.last.addr.1859
  %t1861 = load i32, ptr %value_first_s12078, !range !9
  %t1862 = load i32, ptr %value_last_s12079, !range !8
  %t1863 = icmp slt i32 %t1861, %a1.first.1858
  %t1864 = icmp sgt i32 %t1861, %a1.last.1860
  %t1865 = or i1 %t1863, %t1864
  %t1866 = icmp slt i32 %t1862, %a1.first.1858
  %t1867 = or i1 %t1865, %t1866
  %t1868 = icmp sgt i32 %t1862, %a1.last.1860
  %t1869 = or i1 %t1867, %t1868
  %t1870 = icmp sle i32 %t1861, %t1862
  %t1871 = and i1 %t1869, %t1870
  br i1 %t1871, label %L693, label %L694, !prof !0
L693:
  br label %L330  ; slice bound outside array
L694:
  %t1872 = sub i32 %t1861, %a1.first.1858
  %slice.data.1873 = getelementptr inbounds [1 x i8], ptr %a.data.1855, i32 %t1872  ; &A (slice'FIRST)
  %a1.first.addr.1875 = getelementptr inbounds i32, ptr %a.bounds.slot.1874, i32 0
  store i32 %t1861, ptr %a1.first.addr.1875
  %a1.last.addr.1876 = getelementptr inbounds i32, ptr %a.bounds.slot.1874, i32 1
  store i32 %t1862, ptr %a1.last.addr.1876
  %fat.data.1877 = insertvalue {ptr, ptr} undef, ptr %slice.data.1873, 0
  %fat.1878 = insertvalue {ptr, ptr} %fat.data.1877, ptr %a.bounds.slot.1874, 1
  %t1879 = getelementptr [10 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.1880 = insertvalue {ptr, ptr} undef, ptr %t1879, 0
  %fat.1881 = insertvalue {ptr, ptr} %fat.data.1880, ptr @.bnd18, 1
  %t1882 = call i8 @sparrow__http__parser__contains_token_s3429916118({ptr, ptr} %fat.1878, {ptr, ptr} %fat.1881)
  %t1883 = icmp ne i8 %t1882, 0
  br label %Landthen_merge695
Landthen_merge695:
  br label %Landthen_done691
Landthen_done691:
  %t1884 = phi i1 [ false, %Landthen_check692 ], [ %t1883, %Landthen_merge695 ]
  %t1885 = zext i1 %t1884 to i8
  %t1886 = icmp ne i8 %t1885, 0
  br i1 %t1886, label %L696, label %L697  ; ELSIF cond
L696:
  ; [sparrow-http-parser.adb:265:22]
  ; ASSIGN Wants_Alive :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %wants_alive_s12071  ; assignment
  br label %L685
L697:
  br label %L685
  ; -- END IF
L685:
  br label %L627
L684:
  br label %L627
  ; -- END IF
L627:
  ; [sparrow-http-parser.adb:269:16]
  ; ASSIGN .Header_Total :=
  %t1890 = getelementptr i8, ptr %result_s12072, i64 1050  ; field
  %t1892 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1893 = load i8, ptr %t1892  ; .Outcome
  %t1895 = icmp eq i8 %t1893, 0
  br i1 %t1895, label %L699, label %L698, !prof !1
L698:
  br label %L330  ; discriminant check failed
L699:
  %t1896 = getelementptr i8, ptr %result_s12072, i64 1050  ; field
  %t1897 = load i8, ptr %t1896  ; .Header_Total
  %t1898 = add i32 0, 1
  %t1900 = sext i8 %t1897 to i32
  %t1901 = add nsw i32 %t1900, %t1898  ; wrapping here is erroneous or impossible
  %t1904 = icmp sge i32 %t1901, 0
  %t1905 = icmp sle i32 %t1901, 64
  %t1906 = and i1 %t1904, %t1905
  br i1 %t1906, label %L701, label %L700, !prof !1
L700:
  br label %L330  ; bound check
L701:
  %t1907 = trunc i32 %t1901 to i8
  store i8 %t1907, ptr %t1890  ; assignment
  ; [sparrow-http-parser.adb:270:16]
  ; ASSIGN indexed/slice :=
  %t1909 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1910 = load i8, ptr %t1909  ; .Outcome
  %t1912 = icmp eq i8 %t1910, 0
  br i1 %t1912, label %L703, label %L702, !prof !1
L702:
  br label %L330  ; discriminant check failed
L703:
  %t1913 = getelementptr i8, ptr %result_s12072, i64 26  ; field
  %t1915 = getelementptr i8, ptr %result_s12072, i64 0  ; field
  %t1916 = load i8, ptr %t1915  ; .Outcome
  %t1918 = icmp eq i8 %t1916, 0
  br i1 %t1918, label %L705, label %L704, !prof !1
L704:
  br label %L330  ; discriminant check failed
L705:
  %t1919 = getelementptr i8, ptr %result_s12072, i64 1050  ; field
  %t1920 = load i8, ptr %t1919  ; .Header_Total
  %t1921 = sext i8 %t1920 to i32
  %index.below.first = icmp slt i32 %t1921, 1
  %index.above.last = icmp sgt i32 %t1921, 64
  %t1924 = or i1 %index.below.first, %index.above.last
  br i1 %t1924, label %L706, label %L707, !prof !0
L706:
  br label %L330  ; index check failed
L707:
  %t1925 = zext i32 %t1921 to i64
  %elt.offset.1926 = sub nsw i64 %t1925, 1  ; index - A'FIRST
  %a.elt.addr.1927 = getelementptr inbounds [16 x i8], ptr %t1913, i64 %elt.offset.1926  ; &A (I) (composite component)
  %t1929 = getelementptr i8, ptr %t1928, i64 0  ; field
  %t1930 = getelementptr i8, ptr %t1929, i64 0  ; field
  %t1931 = load i32, ptr %line_first_s12067, !range !9
  store i32 %t1931, ptr %t1930
  %t1932 = getelementptr i8, ptr %t1929, i64 4  ; field
  %t1933 = load i32, ptr %colon_s12077, !range !9
  %t1934 = add i32 0, 1
  %t1936 = sub nsw i32 %t1933, %t1934  ; wrapping here is erroneous or impossible
  store i32 %t1936, ptr %t1932
  %t1937 = getelementptr i8, ptr %t1928, i64 8  ; field
  %t1938 = getelementptr i8, ptr %t1937, i64 0  ; field
  %t1939 = load i32, ptr %value_first_s12078, !range !9
  store i32 %t1939, ptr %t1938
  %t1940 = getelementptr i8, ptr %t1937, i64 4  ; field
  %t1941 = load i32, ptr %value_last_s12079, !range !8
  store i32 %t1941, ptr %t1940
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.1927, ptr %t1928, i64 16, i1 false)
  %ss.mark.held.1943 = load { ptr, i64, i64 }, ptr %ss.mark.1472
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1943)  ; secondary stack master left
  ; [sparrow-http-parser.adb:273:13]
  ; ASSIGN Line_First :=
  %t1944 = load i32, ptr %next_line_end_s12076, !range !9
  %t1945 = add i32 0, 2
  %t1947 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1944, i32 %t1945)
  %t1948 = extractvalue {i32, i1} %t1947, 0
  %t1949 = extractvalue {i32, i1} %t1947, 1
  br i1 %t1949, label %L708, label %L709, !prof !0
L708:
  br label %L330  ; arithmetic overflow
L709:
  %t1953 = icmp sge i32 %t1948, 1
  %t1954 = icmp sle i32 %t1948, 2147483647
  %t1955 = and i1 %t1953, %t1954
  br i1 %t1955, label %L711, label %L710, !prof !1
L710:
  br label %L330  ; bound check
L711:
  store i32 %t1948, ptr %line_first_s12067  ; assignment
  %ss.mark.held.1956 = load { ptr, i64, i64 }, ptr %ss.mark.1249
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1956)  ; secondary stack master left
  %ss.mark.held.1957 = load { ptr, i64, i64 }, ptr %ss.mark.1247
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1957)  ; secondary stack master left
  %ss.mark.held.1958 = load { ptr, i64, i64 }, ptr %ss.mark.1237
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1958)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L567
  ; -- END LOOP (L569)
L569:
  %ss.mark.held.1959 = load { ptr, i64, i64 }, ptr %ss.mark.1237
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1959)  ; secondary stack master left
  ; [sparrow-http-parser.adb:277:7]
  ; IF statement
  ; -- evaluate condition
  %t1960 = load i8, ptr %has_host_s12069, !range !12
  %t1962 = icmp ne i8 %t1960, 0
  %t1963 = xor i1 %t1962, 1
  %t1961 = zext i1 %t1963 to i8
  %t1964 = icmp ne i8 %t1961, 0
  br label %Landthen_check715
Landthen_check715:
  br i1 %t1964, label %Landthen_right713, label %Landthen_done714
Landthen_right713:
  %t1965 = load i8, ptr %http_1_0_s12068
  %t1967 = icmp ne i8 %t1965, 0
  %t1968 = xor i1 %t1967, 1
  %t1966 = zext i1 %t1968 to i8
  %t1969 = icmp ne i8 %t1966, 0
  br label %Landthen_merge716
Landthen_merge716:
  br label %Landthen_done714
Landthen_done714:
  %t1970 = phi i1 [ false, %Landthen_check715 ], [ %t1969, %Landthen_merge716 ]
  %t1971 = zext i1 %t1970 to i8
  %t1972 = icmp ne i8 %t1971, 0
  br i1 %t1972, label %L717, label %L718  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L717:
  ; [sparrow-http-parser.adb:278:10]
  ; RETURN from Parse_Head
  %t1973 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  ; apply Invalid (function)
  %t1975 = call ptr @sparrow__http__parser__invalid_s4239908480(i16 400)
  call void @llvm.memcpy.p0.p0.i64(ptr %t1973, ptr %t1975, i64 1065, i1 false)  ; record return copy
  ret ptr %t1973
L718:
  br label %L712
  ; -- END IF
L712:
  ; [sparrow-http-parser.adb:280:7]
  ; IF statement
  ; -- evaluate condition
  %t1977 = load i8, ptr %http_1_0_s12068
  %t1978 = icmp ne i8 %t1977, 0
  br label %Landthen_check722
Landthen_check722:
  br i1 %t1978, label %Landthen_right720, label %Landthen_done721
Landthen_right720:
  %t1979 = load i8, ptr %wants_alive_s12071, !range !12
  %t1980 = icmp ne i8 %t1979, 0
  br label %Landthen_merge723
Landthen_merge723:
  br label %Landthen_done721
Landthen_done721:
  %t1981 = phi i1 [ false, %Landthen_check722 ], [ %t1980, %Landthen_merge723 ]
  %t1982 = zext i1 %t1981 to i8
  %t1983 = icmp ne i8 %t1982, 0
  br i1 %t1983, label %L724, label %L725  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L724:
  ; [sparrow-http-parser.adb:281:10]
  ; ASSIGN .Keep_Alive :=
  %t1985 = getelementptr i8, ptr %result_s12072, i64 1064  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t1985  ; assignment
  br label %L719
L725:
  br label %L719
  ; -- END IF
L719:
  ; [sparrow-http-parser.adb:283:7]
  ; RETURN from Parse_Head
  %t1987 = call ptr @__ada_sec_stack_alloc(i64 1065)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t1987, ptr %result_s12072, i64 1065, i1 false)  ; record return copy
  ret ptr %t1987
}


; ============================================================
; FUNCTION Header_Value
  ; [sparrow-http-parser.adb:290:4]
; ============================================================
define i64 @sparrow__http__parser__header_value_s2194119923({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(1065) %p1, {ptr, ptr} %p2) {
entry:
  %request_s12081 = alloca {ptr, ptr}
  %name_s12083 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %index_s12084 = alloca i8  ; loop parameter
  %ss.mark.22 = alloca { ptr, i64, i64 }
  %ss.mark.24 = alloca { ptr, i64, i64 }
  %item_s12085 = alloca [16 x i8], align 8  ; record type
  %t80 = alloca [8 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L727, label %L726, !prof !1  ; stack extent probe
L726:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L727
L727:
  store {ptr, ptr} %p0, ptr %request_s12081
  %head_s12082 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12083
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-parser.adb:291:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %head_s12082, i64 0  ; field
  %t10 = load i8, ptr %t9  ; .Outcome
  %t12 = icmp eq i8 %t10, 0
  br i1 %t12, label %L729, label %L728, !prof !1
L728:
  br label %L730
L730:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; discriminant check failed
  unreachable
L729:
  %t14 = getelementptr i8, ptr %head_s12082, i64 1050  ; field
  %t15 = load i8, ptr %t14  ; .Header_Total
  %t16 = sext i8 %t15 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = trunc i32 %t7 to i8
  %t18 = trunc i32 %t16 to i8
  %t19 = icmp sgt i32 %t7, %t16
  br i1 %t19, label %L734, label %L731, !prof !5  ; -> loop.exit / loop.init
L731:
  store i8 %Index.range.null, ptr %index_s12084
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L732
L732:
  %t21 = load i8, ptr %index_s12084
  %ss.mark.entry.23 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.23, ptr %ss.mark.22
  ; [sparrow-http-parser.adb:292:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.25 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.25, ptr %ss.mark.24
  ; [sparrow-http-parser.adb:293:13]
  ; CONST Item : ptr
  %t28 = getelementptr i8, ptr %head_s12082, i64 0  ; field
  %t29 = load i8, ptr %t28  ; .Outcome
  %t31 = icmp eq i8 %t29, 0
  br i1 %t31, label %L736, label %L735, !prof !1
L735:
  br label %L730  ; discriminant check failed
L736:
  %t32 = getelementptr i8, ptr %head_s12082, i64 26  ; field
  %t33 = load i8, ptr %index_s12084, !range !7
  %t34 = sext i8 %t33 to i32
  %index.below.first = icmp slt i32 %t34, 1
  %index.above.last = icmp sgt i32 %t34, 64
  %t37 = or i1 %index.below.first, %index.above.last
  br i1 %t37, label %L737, label %L738, !prof !0
L737:
  br label %L730  ; index check failed
L738:
  %t38 = zext i32 %t34 to i64
  %elt.offset = sub nsw i64 %t38, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %t32, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12085, ptr %a.elt.addr, i64 16, i1 false)
  ; [sparrow-http-parser.adb:295:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t43 = getelementptr i8, ptr %item_s12085, i64 0  ; field
  %t44 = call i32 @sparrow__encoding__length_s3860430708(ptr %t43)
  %t46 = load {ptr, ptr}, ptr %name_s12083
  %a.bounds = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t52 = sext i32 %a1.first to i64
  %t53 = sext i32 %a1.last to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t59 = sext i32 %t44 to i64
  %t58 = icmp eq i64 %t59, %t57
  %t60 = zext i1 %t58 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Landthen_check742
Landthen_check742:
  br i1 %t61, label %Landthen_right740, label %Landthen_done741
Landthen_right740:
  ; apply Equal_Ignoring_Case (function)
  ; apply Slice (function)
  %t62 = load {ptr, ptr}, ptr %request_s12081
  %t64 = getelementptr i8, ptr %item_s12085, i64 0  ; field
  %t65 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t62, ptr %t64)
  %t66 = load {ptr, ptr}, ptr %name_s12083
  %t67 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %t65, {ptr, ptr} %t66)
  %t68 = icmp ne i8 %t67, 0
  br label %Landthen_merge743
Landthen_merge743:
  br label %Landthen_done741
Landthen_done741:
  %t69 = phi i1 [ false, %Landthen_check742 ], [ %t68, %Landthen_merge743 ]
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br i1 %t71, label %L744, label %L745  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L744:
  ; [sparrow-http-parser.adb:298:16]
  ; RETURN from Header_Value
  %t73 = getelementptr i8, ptr %item_s12085, i64 8  ; field
  %t74 = load i64, ptr %t73, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t74
L745:
  br label %L739
  ; -- END IF
L739:
  %ss.mark.held.76 = load { ptr, i64, i64 }, ptr %ss.mark.24
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.76)  ; secondary stack master left
  %ss.mark.held.77 = load { ptr, i64, i64 }, ptr %ss.mark.22
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.77)  ; secondary stack master left
  br label %L733
L733:
  %Index.at.last = icmp eq i8 %t21, %t18
  br i1 %Index.at.last, label %L734, label %L746  ; -> loop.exit / loop.inc
L746:
  %t79 = add nsw i8 %t21, 1
  store i8 %t79, ptr %index_s12084
  br label %L732
L734:
  ; [sparrow-http-parser.adb:302:7]
  ; RETURN from Header_Value
  %t81 = getelementptr i8, ptr %t80, i64 0  ; field
  %t82 = add i32 0, 1
  %t85 = icmp sge i32 %t82, 1
  %t86 = icmp sle i32 %t82, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L748, label %L747, !prof !1
L747:
  br label %L730  ; bound check
L748:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L750, label %L749, !prof !1
L749:
  br label %L730  ; bound check
L750:
  store i32 %t89, ptr %t88
  %t95 = load i64, ptr %t80, align 1  ; the result travels in registers
  %ss.mark.held.96 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.96)  ; leaving every secondary stack master
  ret i64 %t95
}


; Package body elaboration
define void @sparrow__http__parser___elab() {
entry:
  ; elaborate Default_Limits
  %t6 = getelementptr i8, ptr @sparrow__http__parser__default_limits, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 16384
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L754, label %L753, !prof !1
L753:
  br label %L755
L755:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L754:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t16 = add i32 0, 1048576
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L757, label %L756, !prof !1
L756:
  br label %L755  ; bound check
L757:
  store i32 %t16, ptr %t15
  %t22 = getelementptr i8, ptr %t6, i64 8  ; field
  %t23 = add i32 0, 2
  %t24 = add i32 0, 34
  %t26 = sext i32 %t23 to i64
  %t27 = sext i32 %t24 to i64
  %t28 = icmp slt i64 %t27, 0
  br i1 %t28, label %L759, label %L758, !prof !0
L759:
  br label %L755  ; negative exponent
L758:
  %t29 = icmp sgt i64 %t27, 62
  br i1 %t29, label %L760, label %L761, !prof !0
L760:
  br label %L755  ; exponentiation overflow
L761:
  %t30 = icmp ult i64 %t27, 64
  %t31 = shl i64 1, %t27  ; 2 ** N
  %t32 = select i1 %t30, i64 %t31, i64 0
  store i64 %t32, ptr %t22
  store i1 true, ptr @sparrow__http__parser__parse_head_s3343478225.elab  ; Parse_Head body elaborated
  store i1 true, ptr @sparrow__http__parser__header_value_s2194119923.elab  ; Header_Value body elaborated
  store i1 true, ptr @sparrow__http__parser.elab  ; Parser body elaborated
  ret void
}


; String constants
@sparrow__http__parser.elab = linkonce_odr global i1 false
@sparrow__http__parser__consistent_s3528442904.elab = linkonce_odr global i1 false
@sparrow__http__parser__parse_head_s3343478225.elab = linkonce_odr global i1 false
@sparrow__http__parser__header_value_s2194119923.elab = linkonce_odr global i1 false
@sparrow__http__parser__lower_s3252237061.elab = linkonce_odr global i1 false
@sparrow__http__parser__same_name_s3429916118.elab = linkonce_odr global i1 false
@sparrow__http__parser__contains_token_s3429916118.elab = linkonce_odr global i1 false
@sparrow__http__parser__find_s3978668435.elab = linkonce_odr global i1 false
@sparrow__http__parser__is_token_character_s3819386617.elab = linkonce_odr global i1 false
@sparrow__http__parser__is_token_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__parser__is_target_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__parser__is_field_value_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__parser__body_length_of_s2513504123.elab = linkonce_odr global i1 false
@sparrow__http__parser__verb_of_s2338118613.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [3 x i8] c"GET", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [4 x i8] c"HEAD", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [4 x i8] c"POST", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [3 x i8] c"PUT", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [5 x i8] c"PATCH", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [6 x i8] c"DELETE", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [7 x i8] c"OPTIONS", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@sparrow__http__parser__invalid_s4239908480.elab = linkonce_odr global i1 false
@.str8 = private unnamed_addr constant [8 x i8] c"HTTP/1.1", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [8 x i8] c"HTTP/1.0", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [7 x i8] c"OPTIONS", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [14 x i8] c"content-length", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [17 x i8] c"transfer-encoding", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [7 x i8] c"chunked", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [4 x i8] c"host", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [10 x i8] c"connection", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [5 x i8] c"close", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [10 x i8] c"keep-alive", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1183, label %L1182, !prof !1  ; stack extent probe
L1182:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1183
L1183:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1185, label %L1184, !prof !1
L1184:
  br label %L1186
L1186:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1185:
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
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd58, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd59, 1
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
  br i1 %t46, label %L1270, label %L1271, !prof !0
L1270:
  br label %L1272
L1272:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L1271:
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
  br i1 %t87, label %L1274, label %L1273, !prof !1
L1273:
  br label %L1272  ; bound check
L1274:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L1276, label %L1275, !prof !1
L1275:
  br label %L1272  ; bound check
L1276:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L1278, label %L1277, !prof !1
L1277:
  br label %L1272  ; bound check
L1278:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L1280, label %L1279, !prof !1
L1279:
  br label %L1272  ; bound check
L1280:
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
  br i1 %t139, label %L1282, label %L1281, !prof !1
L1281:
  br label %L1272  ; bound check
L1282:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


declare i8 @sparrow__encoding__within_s3296041068(ptr nonnull readonly dereferenceable(8), {ptr, ptr})  ; SEPARATE-boundary callee
declare i32 @sparrow__encoding__length_s3860430708(ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 65}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i64 0, i64 4611686018427387905}
!11 = !{i16 100, i16 600}
!12 = !{i8 0, i8 2}
!13 = !{i8 0, i8 3}
