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
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
declare {i64, i1} @llvm.ssub.with.overflow.i64 (i64, i64)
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


@sparrow__http__hpack_tables__static_text = external global {ptr, ptr}
@sparrow__http__hpack_tables__static_entries = external global ptr
@sparrow__http__hpack_tables__end_of_string = external global i32
@sparrow__http__hpack_tables__first_code = external global ptr
@sparrow__http__hpack_tables__code_count = external global ptr
@sparrow__http__hpack_tables__first_symbol = external global ptr
@sparrow__http__hpack_tables__by_code = external global ptr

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

  ; [sparrow-http-hpack.ads:16:4]
  ; CONST Table_Capacity : i32

; ============================================================
; FUNCTION Within
  ; [sparrow-http-hpack.ads:40:4]
; ============================================================
define i8 @sparrow__http__hpack__within_s2404738395(ptr nonnull readonly dereferenceable(16) %p0, i32 %p1) inlinehint nounwind uwtable {
entry:
  %last_s12121 = alloca i32
  %item_s12120 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %last_s12121
  ; [sparrow-http-hpack.ads:42:56]
  ; RETURN from Within
  %t6 = getelementptr i8, ptr %item_s12120, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .Name_First
  %t8 = add i32 0, 1
  %t10 = sub nsw i32 %t7, %t8  ; wrapping here is erroneous or impossible
  %t12 = getelementptr i8, ptr %item_s12120, i64 4  ; field
  %t13 = load i32, ptr %t12  ; .Name_Last
  %t14 = icmp sle i32 %t10, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Landthen_check5
Landthen_check5:
  br i1 %t16, label %Landthen_right3, label %Landthen_done4
Landthen_right3:
  %t18 = getelementptr i8, ptr %item_s12120, i64 4  ; field
  %t19 = load i32, ptr %t18  ; .Name_Last
  %t20 = load i32, ptr %last_s12121, !range !7
  %t21 = icmp sle i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br label %Landthen_merge6
Landthen_merge6:
  br label %Landthen_done4
Landthen_done4:
  %t24 = phi i1 [ false, %Landthen_check5 ], [ %t23, %Landthen_merge6 ]
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check9
Landthen_check9:
  br i1 %t26, label %Landthen_right7, label %Landthen_done8
Landthen_right7:
  %t28 = getelementptr i8, ptr %item_s12120, i64 8  ; field
  %t29 = load i32, ptr %t28  ; .Value_First
  %t30 = add i32 0, 1
  %t32 = sub nsw i32 %t29, %t30  ; wrapping here is erroneous or impossible
  %t34 = getelementptr i8, ptr %item_s12120, i64 12  ; field
  %t35 = load i32, ptr %t34  ; .Value_Last
  %t36 = icmp sle i32 %t32, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_merge10
Landthen_merge10:
  br label %Landthen_done8
Landthen_done8:
  %t39 = phi i1 [ false, %Landthen_check9 ], [ %t38, %Landthen_merge10 ]
  %t40 = zext i1 %t39 to i8
  %t41 = icmp ne i8 %t40, 0
  br label %Landthen_check13
Landthen_check13:
  br i1 %t41, label %Landthen_right11, label %Landthen_done12
Landthen_right11:
  %t43 = getelementptr i8, ptr %item_s12120, i64 12  ; field
  %t44 = load i32, ptr %t43  ; .Value_Last
  %t45 = load i32, ptr %last_s12121, !range !7
  %t46 = icmp sle i32 %t44, %t45
  %t47 = zext i1 %t46 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Landthen_merge14
Landthen_merge14:
  br label %Landthen_done12
Landthen_done12:
  %t49 = phi i1 [ false, %Landthen_check13 ], [ %t48, %Landthen_merge14 ]
  %t50 = zext i1 %t49 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t50
}

  ; [sparrow-http-hpack.ads:70:4]
  ; CONST Max_Entries : i32

; ============================================================
; FUNCTION New_Decoder
  ; [sparrow-http-hpack.ads:96:4]
; ============================================================
define ptr @sparrow__http__hpack__new_decoder_s4155983819() inlinehint {
entry:
  %t24 = alloca i64  ; element index
  ; [sparrow-http-hpack.ads:96:44]
  ; RETURN from New_Decoder
  %t5 = call ptr @__ada_sec_stack_alloc(i64 5391)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  call void @llvm.memset.p0.i64(ptr %t6, i8 32, i64 4096, i1 false)  ; aggregate components 0 .. 4095
  %t11 = getelementptr i8, ptr %t5, i64 4096  ; field
  %t12 = add i16 0, 0
  %t15 = zext i16 %t12 to i32
  %t16 = zext i16 0 to i32
  %t17 = zext i16 4095 to i32
  %t18 = icmp uge i32 %t15, %t16
  %t19 = icmp ule i32 %t15, %t17
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L18, label %L17, !prof !1
L17:
  br label %L19
L19:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L18:
  store i16 %t12, ptr %t11
  %t22 = getelementptr i8, ptr %t5, i64 4098  ; Entries
  %t26 = icmp uge i64 0, 128
  br i1 %t26, label %L23, label %L20, !prof !5  ; -> loop.exit / loop.init
L20:
  store i64 0, ptr %t24
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L21
L21:
  %t28 = load i64, ptr %t24
  %t29 = mul i64 %t28, 10
  %t30 = getelementptr i8, ptr %t22, i64 %t29
  %t31 = add i32 0, 0
  %t34 = zext i16 0 to i32
  %t35 = zext i16 4095 to i32
  %t36 = icmp uge i32 %t31, %t34
  %t37 = icmp sge i32 %t31, 0
  %t38 = and i1 %t37, %t36
  %t39 = icmp ule i32 %t31, %t35
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L25, label %L24, !prof !1
L24:
  br label %L19  ; bound check
L25:
  %t41 = getelementptr i8, ptr %t30, i64 0  ; Start default
  %t42 = trunc i32 %t31 to i16
  store i16 %t42, ptr %t41
  %t43 = add i32 0, 0
  %t46 = icmp sge i32 %t43, 0
  %t47 = icmp sle i32 %t43, 4096
  %t48 = and i1 %t46, %t47
  br i1 %t48, label %L27, label %L26, !prof !1
L26:
  br label %L19  ; bound check
L27:
  %t49 = getelementptr i8, ptr %t30, i64 2  ; Name_Length default
  store i32 %t43, ptr %t49
  %t50 = add i32 0, 0
  %t53 = icmp sge i32 %t50, 0
  %t54 = icmp sle i32 %t50, 4096
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L29, label %L28, !prof !1
L28:
  br label %L19  ; bound check
L29:
  %t56 = getelementptr i8, ptr %t30, i64 6  ; Value_Length default
  store i32 %t50, ptr %t56
  br label %L22
L22:
  %t57 = add nuw i64 %t28, 1
  store i64 %t57, ptr %t24
  %t58 = icmp ult i64 %t57, 128
  br i1 %t58, label %L21, label %L23
L23:
  %t59 = getelementptr i8, ptr %t5, i64 5378  ; field
  %t60 = add i8 0, 127  ; Last'LAST
  store i8 %t60, ptr %t59
  %t61 = getelementptr i8, ptr %t5, i64 5379  ; field
  %t62 = add i32 0, 0
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 128
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L31, label %L30, !prof !1
L30:
  br label %L19  ; bound check
L31:
  store i32 %t62, ptr %t61
  %t68 = getelementptr i8, ptr %t5, i64 5383  ; field
  %t69 = add i32 0, 0
  %t72 = icmp sge i32 %t69, 0
  %t73 = icmp sle i32 %t69, 4096
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L33, label %L32, !prof !1
L32:
  br label %L19  ; bound check
L33:
  store i32 %t69, ptr %t68
  %t75 = getelementptr i8, ptr %t5, i64 5387  ; field
  %t79 = icmp sge i32 4096, 0
  %t80 = icmp sle i32 4096, 4096
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L35, label %L34, !prof !1
L34:
  br label %L19  ; bound check
L35:
  store i32 4096, ptr %t75
  ret ptr %t5
}

  ; [sparrow-http-hpack.adb:7:4]
  ; CONST Largest_Integer : i32

; ============================================================
; FUNCTION Entry_At
  ; [sparrow-http-hpack.adb:13:4]
; ============================================================
define i80 @sparrow__http__hpack__entry_at_s2773588981(ptr nonnull readonly nocapture dereferenceable(5391) %p0, i32 %p1) inlinehint {
entry:
  %offset_s12137 = alloca i32
  %this_s12136 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %offset_s12137
  ; [sparrow-http-hpack.adb:14:20]
  ; RETURN from Entry_At
  %t6 = getelementptr i8, ptr %this_s12136, i64 4098  ; field
  %t8 = getelementptr i8, ptr %this_s12136, i64 5378  ; field
  %t9 = load i8, ptr %t8  ; .Newest
  %t11 = load i32, ptr %offset_s12137, !range !7
  %t12 = sext i32 %t11 to i128
  %t13 = and i128 %t12, 127  ; 'MOD of a power of two
  %t14 = trunc i128 %t13 to i8
  %t16 = sub i8 %t9, %t14
  %t17 = and i8 %t16, 127  ; wrap at the modulus
  %t18 = zext i8 %t17 to i32
  %index.below.first = icmp slt i32 %t18, 0
  %index.above.last = icmp sgt i32 %t18, 127
  %t21 = or i1 %index.below.first, %index.above.last
  br i1 %t21, label %L38, label %L39, !prof !0
L38:
  br label %L40
L40:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index check failed
  unreachable
L39:
  %t23 = zext i32 %t18 to i64
  %a.elt.addr = getelementptr inbounds [10 x i8], ptr %t6, i64 %t23  ; &A (I) (composite component)
  %t25 = load i80, ptr %a.elt.addr, align 1  ; the result travels in registers
  ret i80 %t25
}


; ============================================================
; PROCEDURE Evict_Oldest
  ; [sparrow-http-hpack.adb:16:4]
; ============================================================
define void @sparrow__http__hpack__evict_oldest_s3457774187(ptr nonnull noalias nocapture dereferenceable(5391) %p0) {
entry:
  %oldest_s12140 = alloca [10 x i8], align 8  ; record type
  %t14 = alloca i80, align 8  ; the result came back as a value
  %freed_s12141 = alloca i32
  %this_s12139 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-hpack.adb:18:7]
  ; CONST Oldest : ptr
  ; apply Entry_At (function)
  %t8 = getelementptr i8, ptr %this_s12139, i64 5379  ; field
  %t9 = load i32, ptr %t8  ; .Count
  %t10 = add i32 0, 1
  %t12 = sub nsw i32 %t9, %t10  ; wrapping here is erroneous or impossible
  %t13 = call i80 @sparrow__http__hpack__entry_at_s2773588981(ptr %this_s12139, i32 %t12)
  store i80 %t13, ptr %t14, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %oldest_s12140, ptr %t14, i64 10, i1 false)
  ; [sparrow-http-hpack.adb:19:7]
  ; CONST Freed : i32
  %t17 = getelementptr i8, ptr %oldest_s12140, i64 2  ; field
  %t18 = load i32, ptr %t17  ; .Name_Length
  %t20 = getelementptr i8, ptr %oldest_s12140, i64 6  ; field
  %t21 = load i32, ptr %t20  ; .Value_Length
  %t23 = add nsw i32 %t18, %t21  ; wrapping here is erroneous or impossible
  %t24 = add i32 0, 32
  %t26 = add nsw i32 %t23, %t24  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t26, ptr %freed_s12141
  ; [sparrow-http-hpack.adb:21:7]
  ; ASSIGN .Count :=
  %t28 = getelementptr i8, ptr %this_s12139, i64 5379  ; field
  %t30 = getelementptr i8, ptr %this_s12139, i64 5379  ; field
  %t31 = load i32, ptr %t30  ; .Count
  %t32 = add i32 0, 1
  %t34 = sub nsw i32 %t31, %t32  ; wrapping here is erroneous or impossible
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 128
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L44, label %L43, !prof !1
L43:
  br label %L45
L45:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; bound check
  unreachable
L44:
  store i32 %t34, ptr %t28  ; assignment
  ; [sparrow-http-hpack.adb:22:7]
  ; ASSIGN .Size :=
  %t42 = getelementptr i8, ptr %this_s12139, i64 5383  ; field
  ; [sparrow-http-hpack.adb:22:22]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t44 = getelementptr i8, ptr %this_s12139, i64 5379  ; field
  %t45 = load i32, ptr %t44  ; .Count
  %t46 = add i32 0, 0
  %t47 = icmp eq i32 %t45, %t46
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Lorelse_check49
Lorelse_check49:
  br i1 %t49, label %Lorelse_done48, label %Lorelse_right47
Lorelse_right47:
  %t51 = getelementptr i8, ptr %this_s12139, i64 5383  ; field
  %t52 = load i32, ptr %t51  ; .Size
  %t53 = load i32, ptr %freed_s12141, !range !7
  %t54 = icmp slt i32 %t52, %t53
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br label %Lorelse_merge50
Lorelse_merge50:
  br label %Lorelse_done48
Lorelse_done48:
  %t57 = phi i1 [ true, %Lorelse_check49 ], [ %t56, %Lorelse_merge50 ]
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br i1 %t59, label %L51, label %L52  ; IF expression condition
L51:
  %t60 = add i32 0, 0
  br label %L53
L53:
  br label %L46
L52:
  %t62 = getelementptr i8, ptr %this_s12139, i64 5383  ; field
  %t63 = load i32, ptr %t62  ; .Size
  %t64 = load i32, ptr %freed_s12141, !range !7
  %t66 = sub nsw i32 %t63, %t64  ; wrapping here is erroneous or impossible
  br label %L54
L54:
  br label %L46
L46:
  %t67 = phi i32 [ %t60, %L53 ], [ %t66, %L54 ]
  store i32 %t67, ptr %t42  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Make_Room
  ; [sparrow-http-hpack.adb:26:4]
; ============================================================
define void @sparrow__http__hpack__make_room_s3077699712(ptr nonnull noalias nocapture dereferenceable(5391) %p0, i32 %p1) {
entry:
  %needed_s12144 = alloca i32
  %this_s12143 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %needed_s12144
  ; [sparrow-http-hpack.adb:28:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L57
  ; -- loop header (L57)
L57:
  ; -- WHILE condition
  %t7 = getelementptr i8, ptr %this_s12143, i64 5379  ; field
  %t8 = load i32, ptr %t7  ; .Count
  %t9 = add i32 0, 0
  %t10 = icmp sgt i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check62
Landthen_check62:
  br i1 %t12, label %Landthen_right60, label %Landthen_done61
Landthen_right60:
  %t14 = getelementptr i8, ptr %this_s12143, i64 5383  ; field
  %t15 = load i32, ptr %t14  ; .Size
  %t17 = getelementptr i8, ptr %this_s12143, i64 5387  ; field
  %t18 = load i32, ptr %t17  ; .Max_Size
  %t20 = load i32, ptr %needed_s12144, !range !7
  %t22 = getelementptr i8, ptr %this_s12143, i64 5387  ; field
  %t23 = load i32, ptr %t22  ; .Max_Size
  %t24 = icmp slt i32 %t20, %t23
  %t19 = select i1 %t24, i32 %t20, i32 %t23  ; 'MIN
  %t26 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t18, i32 %t19)
  %t27 = extractvalue {i32, i1} %t26, 0
  %t28 = extractvalue {i32, i1} %t26, 1
  br i1 %t28, label %L63, label %L64, !prof !0
L63:
  br label %L65
L65:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; arithmetic overflow
  unreachable
L64:
  %t30 = icmp sgt i32 %t15, %t27
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_merge66
Landthen_merge66:
  br label %Landthen_done61
Landthen_done61:
  %t33 = phi i1 [ false, %Landthen_check62 ], [ %t32, %Landthen_merge66 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L58, label %L59  ; WHILE cond -> body/exit
  ; -- loop body (L58)
L58:
  ; [sparrow-http-hpack.adb:29:10]
  ; CALL Evict_Oldest
  ; apply Evict_Oldest (procedure)
  call void @sparrow__http__hpack__evict_oldest_s3457774187(ptr %this_s12143)
  ; -- back to loop header
  br label %L57
  ; -- END LOOP (L59)
L59:
  ; [sparrow-http-hpack.adb:31:7]
  ; IF statement
  ; -- evaluate condition
  %t38 = getelementptr i8, ptr %this_s12143, i64 5379  ; field
  %t39 = load i32, ptr %t38  ; .Count
  %t40 = add i32 0, 0
  %t41 = icmp eq i32 %t39, %t40
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L68, label %L69  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L68:
  ; [sparrow-http-hpack.adb:32:10]
  ; ASSIGN .Size :=
  %t45 = getelementptr i8, ptr %this_s12143, i64 5383  ; field
  %t46 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t46, ptr %t45  ; assignment
  br label %L67
L69:
  br label %L67
  ; -- END IF
L67:
  ret void
}


; ============================================================
; PROCEDURE Insert
  ; [sparrow-http-hpack.adb:37:4]
; ============================================================
define void @sparrow__http__hpack__insert_s3912082117(ptr nonnull noalias nocapture dereferenceable(5391) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %name_s12147 = alloca {ptr, ptr}
  %value_s12148 = alloca {ptr, ptr}
  %needed_s12149 = alloca i32
  %t187 = alloca [10 x i8]  ; record aggregate
  %item__component_s12150 = alloca ptr  ; the component this iteration names
  %t233 = alloca i64  ; which component the iteration is at
  %item__component_s12152 = alloca ptr  ; the component this iteration names
  %t276 = alloca i64  ; which component the iteration is at
  %this_s12146 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12147
  store {ptr, ptr} %p2, ptr %value_s12148
  ; [sparrow-http-hpack.adb:39:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %name_s12147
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
  %t20 = sext i32 4096 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Lorelse_check75
Lorelse_check75:
  br i1 %t22, label %Lorelse_done74, label %Lorelse_right73
Lorelse_right73:
  %t24 = load {ptr, ptr}, ptr %value_s12148
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t30 = sext i32 %a1.first.27 to i64
  %t31 = sext i32 %a1.last.29 to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t38 = load {ptr, ptr}, ptr %name_s12147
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
  %t51 = sext i32 4096 to i64
  %t52 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t51, i64 %t49)
  %t53 = extractvalue {i64, i1} %t52, 0
  %t54 = extractvalue {i64, i1} %t52, 1
  br i1 %t54, label %L76, label %L77, !prof !0
L76:
  br label %L78
L78:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; arithmetic overflow
  unreachable
L77:
  %t56 = icmp sgt i64 %t35, %t53
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Lorelse_merge79
Lorelse_merge79:
  br label %Lorelse_done74
Lorelse_done74:
  %t59 = phi i1 [ true, %Lorelse_check75 ], [ %t58, %Lorelse_merge79 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Lorelse_check82
Lorelse_check82:
  br i1 %t61, label %Lorelse_done81, label %Lorelse_right80
Lorelse_right80:
  %t63 = load {ptr, ptr}, ptr %name_s12147
  %a.bounds.64 = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  %a1.first.66 = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  %a1.last.68 = load i32, ptr %a1.last.addr.67
  %t69 = sext i32 %a1.first.66 to i64
  %t70 = sext i32 %a1.last.68 to i64
  %t71 = sub i64 %t70, %t69
  %t72 = add i64 %t71, 1
  %t73 = icmp sgt i64 %t69, %t70
  %t74 = select i1 %t73, i64 0, i64 %t72
  %t76 = load {ptr, ptr}, ptr %value_s12148
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = sext i32 %a1.first.79 to i64
  %t83 = sext i32 %a1.last.81 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %t89 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t74, i64 %t87)
  %t90 = extractvalue {i64, i1} %t89, 0
  %t91 = extractvalue {i64, i1} %t89, 1
  br i1 %t91, label %L83, label %L84, !prof !0
L83:
  br label %L78  ; arithmetic overflow
L84:
  %t92 = add i32 0, 32
  %t94 = sext i32 %t92 to i64
  %t95 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t90, i64 %t94)
  %t96 = extractvalue {i64, i1} %t95, 0
  %t97 = extractvalue {i64, i1} %t95, 1
  br i1 %t97, label %L85, label %L86, !prof !0
L85:
  br label %L78  ; arithmetic overflow
L86:
  %t99 = getelementptr i8, ptr %this_s12146, i64 5387  ; field
  %t100 = load i32, ptr %t99  ; .Max_Size
  %t102 = sext i32 %t100 to i64
  %t101 = icmp sgt i64 %t96, %t102
  %t103 = zext i1 %t101 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Lorelse_merge87
Lorelse_merge87:
  br label %Lorelse_done81
Lorelse_done81:
  %t105 = phi i1 [ true, %Lorelse_check82 ], [ %t104, %Lorelse_merge87 ]
  %t106 = zext i1 %t105 to i8
  %t107 = icmp ne i8 %t106, 0
  br i1 %t107, label %L88, label %L89  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L88:
  ; [sparrow-http-hpack.adb:42:10]
  ; ASSIGN .Count :=
  %t109 = getelementptr i8, ptr %this_s12146, i64 5379  ; field
  %t110 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t110, ptr %t109  ; assignment
  ; [sparrow-http-hpack.adb:43:10]
  ; ASSIGN .Size :=
  %t112 = getelementptr i8, ptr %this_s12146, i64 5383  ; field
  %t113 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t113, ptr %t112  ; assignment
  ; [sparrow-http-hpack.adb:44:10]
  ; RETURN from Insert
  ret void
L89:
  br label %L72
  ; -- END IF
L72:
  ; [sparrow-http-hpack.adb:46:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-hpack.adb:47:10]
  ; CONST Needed : i32
  %t115 = load {ptr, ptr}, ptr %name_s12147
  %a.bounds.116 = extractvalue {ptr, ptr} %t115, 1
  %a1.first.addr.117 = getelementptr inbounds i32, ptr %a.bounds.116, i32 0
  %a1.first.118 = load i32, ptr %a1.first.addr.117
  %a1.last.addr.119 = getelementptr inbounds i32, ptr %a.bounds.116, i32 1
  %a1.last.120 = load i32, ptr %a1.last.addr.119
  %t121 = sext i32 %a1.first.118 to i64
  %t122 = sext i32 %a1.last.120 to i64
  %t123 = sub i64 %t122, %t121
  %t124 = add i64 %t123, 1
  %t125 = icmp sgt i64 %t121, %t122
  %t126 = select i1 %t125, i64 0, i64 %t124
  %t128 = load {ptr, ptr}, ptr %value_s12148
  %a.bounds.129 = extractvalue {ptr, ptr} %t128, 1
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
  %t141 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t126, i64 %t139)
  %t142 = extractvalue {i64, i1} %t141, 0
  %t143 = extractvalue {i64, i1} %t141, 1
  br i1 %t143, label %L90, label %L91, !prof !0
L90:
  br label %L78  ; arithmetic overflow
L91:
  %t144 = add i32 0, 32
  %t146 = sext i32 %t144 to i64
  %t147 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t142, i64 %t146)
  %t148 = extractvalue {i64, i1} %t147, 0
  %t149 = extractvalue {i64, i1} %t147, 1
  br i1 %t149, label %L92, label %L93, !prof !0
L92:
  br label %L78  ; arithmetic overflow
L93:
  %t152 = sext i32 0 to i64
  %t153 = sext i32 4096 to i64
  %t154 = icmp sge i64 %t148, %t152
  %t155 = icmp sle i64 %t148, %t153
  %t156 = and i1 %t154, %t155
  br i1 %t156, label %L95, label %L94, !prof !1
L94:
  br label %L78  ; bound check
L95:
  %t157 = trunc i64 %t148 to i32
  store i32 %t157, ptr %needed_s12149
  ; [sparrow-http-hpack.adb:49:10]
  ; CALL Make_Room
  ; apply Make_Room (procedure)
  %t159 = load i32, ptr %needed_s12149, !range !8
  call void @sparrow__http__hpack__make_room_s3077699712(ptr %this_s12146, i32 %t159)
  ; [sparrow-http-hpack.adb:50:10]
  ; IF statement
  ; -- evaluate condition
  %t161 = getelementptr i8, ptr %this_s12146, i64 5379  ; field
  %t162 = load i32, ptr %t161  ; .Count
  %t164 = icmp eq i32 %t162, 128
  %t165 = zext i1 %t164 to i8
  %t166 = icmp ne i8 %t165, 0
  br i1 %t166, label %L97, label %L98  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L97:
  ; [sparrow-http-hpack.adb:51:13]
  ; CALL Evict_Oldest
  ; apply Evict_Oldest (procedure)
  call void @sparrow__http__hpack__evict_oldest_s3457774187(ptr %this_s12146)
  br label %L96
L98:
  br label %L96
  ; -- END IF
L96:
  ; [sparrow-http-hpack.adb:53:10]
  ; ASSIGN .Newest :=
  %t169 = getelementptr i8, ptr %this_s12146, i64 5378  ; field
  %t171 = getelementptr i8, ptr %this_s12146, i64 5378  ; field
  %t172 = load i8, ptr %t171  ; .Newest
  %t173 = add i32 0, 1
  %t175 = zext i8 %t172 to i32
  %t176 = add i32 %t175, %t173
  %t177 = and i32 %t176, 127  ; wrap at the modulus
  %t178 = trunc i32 %t177 to i8
  store i8 %t178, ptr %t169  ; assignment
  ; [sparrow-http-hpack.adb:54:10]
  ; ASSIGN indexed/slice :=
  %t180 = getelementptr i8, ptr %this_s12146, i64 4098  ; field
  %t182 = getelementptr i8, ptr %this_s12146, i64 5378  ; field
  %t183 = load i8, ptr %t182  ; .Newest
  %t184 = zext i8 %t183 to i32
  %t185 = zext i32 %t184 to i64
  %a.elt.addr = getelementptr inbounds [10 x i8], ptr %t180, i64 %t185  ; &A (I) (composite component)
  %t188 = getelementptr i8, ptr %t187, i64 0  ; field
  %t190 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t191 = load i16, ptr %t190  ; .Next_Byte
  store i16 %t191, ptr %t188
  %t192 = getelementptr i8, ptr %t187, i64 2  ; field
  %t194 = load {ptr, ptr}, ptr %name_s12147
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
  %t206 = trunc i64 %t205 to i32
  %t209 = icmp sge i32 %t206, 0
  %t210 = icmp sle i32 %t206, 4096
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L100, label %L99, !prof !1
L99:
  br label %L78  ; bound check
L100:
  store i32 %t206, ptr %t192
  %t212 = getelementptr i8, ptr %t187, i64 6  ; field
  %t214 = load {ptr, ptr}, ptr %value_s12148
  %a.bounds.215 = extractvalue {ptr, ptr} %t214, 1
  %a1.first.addr.216 = getelementptr inbounds i32, ptr %a.bounds.215, i32 0
  %a1.first.217 = load i32, ptr %a1.first.addr.216
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.215, i32 1
  %a1.last.219 = load i32, ptr %a1.last.addr.218
  %t220 = sext i32 %a1.first.217 to i64
  %t221 = sext i32 %a1.last.219 to i64
  %t222 = sub i64 %t221, %t220
  %t223 = add i64 %t222, 1
  %t224 = icmp sgt i64 %t220, %t221
  %t225 = select i1 %t224, i64 0, i64 %t223
  %t226 = trunc i64 %t225 to i32
  %t229 = icmp sge i32 %t226, 0
  %t230 = icmp sle i32 %t226, 4096
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L102, label %L101, !prof !1
L101:
  br label %L78  ; bound check
L102:
  store i32 %t226, ptr %t212
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %t187, i64 10, i1 false)
  ; [sparrow-http-hpack.adb:56:10]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t234 = load {ptr, ptr}, ptr %name_s12147
  %a.data = extractvalue {ptr, ptr} %t234, 0
  %a.bounds.236 = extractvalue {ptr, ptr} %t234, 1
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 0
  %a1.first.238 = load i32, ptr %a1.first.addr.237
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.236, i32 1
  %a1.last.240 = load i32, ptr %a1.last.addr.239
  %t241 = sext i32 %a1.first.238 to i64
  %t242 = sext i32 %a1.last.240 to i64
  %t243 = sub i64 %t242, %t241
  %t244 = add i64 %t243, 1
  %t245 = icmp sgt i64 %t241, %t242
  %t246 = select i1 %t245, i64 0, i64 %t244
  %Item.last = sub i64 %t246, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t246, 0
  br i1 %Item.none, label %L106, label %L103, !prof !5  ; -> loop.exit / loop.init
L103:
  store i64 0, ptr %t233
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L104
L104:
  %t251 = load i64, ptr %t233
  %a.elt.addr.252 = getelementptr inbounds i8, ptr %a.data, i64 %t251  ; &A (I)
  store ptr %a.elt.addr.252, ptr %item__component_s12150  ; the component this iteration names
  ; [sparrow-http-hpack.adb:57:13]
  ; ASSIGN indexed/slice :=
  %t254 = getelementptr i8, ptr %this_s12146, i64 0  ; field
  %t256 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t257 = load i16, ptr %t256  ; .Next_Byte
  %t258 = zext i16 %t257 to i32
  %t259 = zext i32 %t258 to i64
  %a.elt.addr.260 = getelementptr inbounds i8, ptr %t254, i64 %t259  ; &A (I)
  %t262 = load ptr, ptr %item__component_s12150  ; renamed address
  %t261 = load i8, ptr %t262
  ; bound check omitted: the operands confine the value to Char
  store i8 %t261, ptr %a.elt.addr.260  ; assignment
  ; [sparrow-http-hpack.adb:58:13]
  ; ASSIGN .Next_Byte :=
  %t264 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t266 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t267 = load i16, ptr %t266  ; .Next_Byte
  %t268 = add i32 0, 1
  %t270 = zext i16 %t267 to i32
  %t271 = add i32 %t270, %t268
  %t272 = and i32 %t271, 4095  ; wrap at the modulus
  %t273 = trunc i32 %t272 to i16
  store i16 %t273, ptr %t264  ; assignment
  br label %L105
L105:
  %t274 = icmp eq i64 %t251, %Item.last
  br i1 %t274, label %L106, label %L107  ; -> loop.exit / loop.inc
L107:
  %t275 = add nsw i64 %t251, 1
  store i64 %t275, ptr %t233
  br label %L104
L106:
  ; [sparrow-http-hpack.adb:60:10]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t277 = load {ptr, ptr}, ptr %value_s12148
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
  %Item.last.290 = sub i64 %t289, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none.292 = icmp sle i64 %t289, 0
  br i1 %Item.none.292, label %L111, label %L108, !prof !5  ; -> loop.exit / loop.init
L108:
  store i64 0, ptr %t276
  %iteration.mark.293 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L109
L109:
  %t294 = load i64, ptr %t276
  %a.elt.addr.295 = getelementptr inbounds i8, ptr %a.data.278, i64 %t294  ; &A (I)
  store ptr %a.elt.addr.295, ptr %item__component_s12152  ; the component this iteration names
  ; [sparrow-http-hpack.adb:61:13]
  ; ASSIGN indexed/slice :=
  %t297 = getelementptr i8, ptr %this_s12146, i64 0  ; field
  %t299 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t300 = load i16, ptr %t299  ; .Next_Byte
  %t301 = zext i16 %t300 to i32
  %t302 = zext i32 %t301 to i64
  %a.elt.addr.303 = getelementptr inbounds i8, ptr %t297, i64 %t302  ; &A (I)
  %t305 = load ptr, ptr %item__component_s12152  ; renamed address
  %t304 = load i8, ptr %t305
  ; bound check omitted: the operands confine the value to Char
  store i8 %t304, ptr %a.elt.addr.303  ; assignment
  ; [sparrow-http-hpack.adb:62:13]
  ; ASSIGN .Next_Byte :=
  %t307 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t309 = getelementptr i8, ptr %this_s12146, i64 4096  ; field
  %t310 = load i16, ptr %t309  ; .Next_Byte
  %t311 = add i32 0, 1
  %t313 = zext i16 %t310 to i32
  %t314 = add i32 %t313, %t311
  %t315 = and i32 %t314, 4095  ; wrap at the modulus
  %t316 = trunc i32 %t315 to i16
  store i16 %t316, ptr %t307  ; assignment
  br label %L110
L110:
  %t317 = icmp eq i64 %t294, %Item.last.290
  br i1 %t317, label %L111, label %L112  ; -> loop.exit / loop.inc
L112:
  %t318 = add nsw i64 %t294, 1
  store i64 %t318, ptr %t276
  br label %L109
L111:
  ; [sparrow-http-hpack.adb:64:10]
  ; ASSIGN .Count :=
  %t320 = getelementptr i8, ptr %this_s12146, i64 5379  ; field
  %t322 = getelementptr i8, ptr %this_s12146, i64 5379  ; field
  %t323 = load i32, ptr %t322  ; .Count
  %t324 = add i32 0, 1
  %t326 = add nsw i32 %t323, %t324  ; wrapping here is erroneous or impossible
  %t329 = icmp sge i32 %t326, 0
  %t330 = icmp sle i32 %t326, 128
  %t331 = and i1 %t329, %t330
  br i1 %t331, label %L114, label %L113, !prof !1
L113:
  br label %L78  ; bound check
L114:
  store i32 %t326, ptr %t320  ; assignment
  ; [sparrow-http-hpack.adb:65:10]
  ; ASSIGN .Size :=
  %t333 = getelementptr i8, ptr %this_s12146, i64 5383  ; field
  %t336 = getelementptr i8, ptr %this_s12146, i64 5383  ; field
  %t337 = load i32, ptr %t336  ; .Size
  %t339 = load i32, ptr %needed_s12149, !range !8
  %t342 = getelementptr i8, ptr %this_s12146, i64 5383  ; field
  %t343 = load i32, ptr %t342  ; .Size
  %t345 = sub nsw i32 4096, %t343  ; wrapping here is erroneous or impossible
  %t346 = icmp slt i32 %t339, %t345
  %t338 = select i1 %t346, i32 %t339, i32 %t345  ; 'MIN
  %t348 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t337, i32 %t338)
  %t349 = extractvalue {i32, i1} %t348, 0
  %t350 = extractvalue {i32, i1} %t348, 1
  br i1 %t350, label %L115, label %L116, !prof !0
L115:
  br label %L78  ; arithmetic overflow
L116:
  %t352 = icmp slt i32 %t349, 4096
  %t334 = select i1 %t352, i32 %t349, i32 4096  ; 'MIN
  %t355 = icmp sge i32 %t334, 0
  %t356 = icmp sle i32 %t334, 4096
  %t357 = and i1 %t355, %t356
  br i1 %t357, label %L118, label %L117, !prof !1
L117:
  br label %L78  ; bound check
L118:
  store i32 %t334, ptr %t333  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Encode_Integer
  ; [sparrow-http-hpack.adb:72:4]
; ============================================================
define void @sparrow__http__hpack__encode_integer_s3249665182(ptr nonnull noalias dereferenceable(21) %p0, i32 %p1, i32 %p2, i32 %p3) {
entry:
  %value_s12155 = alloca i32
  %prefix_bits_s12156 = alloca i32
  %flags_s12157 = alloca i32
  %limit_s12158 = alloca i32
  %rest_s12159 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L120, label %L119, !prof !1  ; stack extent probe
L119:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L120
L120:
  %into_s12154 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %value_s12155
  store i32 %p2, ptr %prefix_bits_s12156
  store i32 %p3, ptr %flags_s12157
  ; [sparrow-http-hpack.adb:73:7]
  ; CONST Limit : i32
  %t5 = add i32 0, 2
  %t6 = load i32, ptr %prefix_bits_s12156, !range !9
  %t8 = sext i32 %t5 to i64
  %t9 = sext i32 %t6 to i64
  %t10 = icmp slt i64 %t9, 0
  br i1 %t10, label %L122, label %L121, !prof !0
L122:
  br label %L123
L123:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; negative exponent
  unreachable
L121:
  %t12 = icmp sgt i64 %t9, 30
  br i1 %t12, label %L124, label %L125, !prof !0
L124:
  br label %L123  ; exponentiation overflow
L125:
  %t13 = icmp ult i64 %t9, 64
  %t14 = shl i64 1, %t9  ; 2 ** N
  %t15 = select i1 %t13, i64 %t14, i64 0
  %t16 = trunc i64 %t15 to i32
  %t17 = add i32 0, 1
  %t19 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t16, i32 %t17)
  %t20 = extractvalue {i32, i1} %t19, 0
  %t21 = extractvalue {i32, i1} %t19, 1
  br i1 %t21, label %L126, label %L127, !prof !0
L126:
  br label %L123  ; arithmetic overflow
L127:
  store i32 %t20, ptr %limit_s12158
  ; [sparrow-http-hpack.adb:74:7]
  ; VAR Rest : i32
  ; [sparrow-http-hpack.adb:76:7]
  ; IF statement
  ; -- evaluate condition
  %t22 = load i32, ptr %value_s12155, !range !7
  %t23 = load i32, ptr %limit_s12158, !range !7
  %t24 = icmp slt i32 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br i1 %t26, label %L129, label %L130  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L129:
  ; [sparrow-http-hpack.adb:77:10]
  ; CALL Append
  ; apply Append (procedure)
  %t29 = load i32, ptr %flags_s12157, !range !7
  %t30 = load i32, ptr %value_s12155, !range !7
  %t32 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t29, i32 %t30)
  %t33 = extractvalue {i32, i1} %t32, 0
  %t34 = extractvalue {i32, i1} %t32, 1
  br i1 %t34, label %L131, label %L132, !prof !0
L131:
  br label %L123  ; arithmetic overflow
L132:
  %t35 = add i32 0, 256
  %t36 = and i32 %t33, 255  ; mod a power of two
  %t37 = icmp slt i32 %t36, 0
  br i1 %t37, label %L135, label %L133, !prof !0
L133:
  %t38 = icmp sgt i32 %t36, 255
  br i1 %t38, label %L135, label %L134, !prof !0
L135:
  br label %L123  ; 'VAL
L134:
  %t39 = trunc i32 %t36 to i8
  %t42 = zext i8 %t39 to i32
  %t43 = icmp sge i32 %t42, 0
  %t44 = icmp sle i32 %t42, 255
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L137, label %L136, !prof !1
L136:
  br label %L123  ; bound check
L137:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12154, i8 %t39)
  ; [sparrow-http-hpack.adb:78:10]
  ; RETURN from Encode_Integer
  ret void
L130:
  br label %L128
  ; -- END IF
L128:
  ; [sparrow-http-hpack.adb:80:7]
  ; CALL Append
  ; apply Append (procedure)
  %t48 = load i32, ptr %flags_s12157, !range !7
  %t49 = load i32, ptr %limit_s12158, !range !7
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L138, label %L139, !prof !0
L138:
  br label %L123  ; arithmetic overflow
L139:
  %t54 = add i32 0, 256
  %t55 = and i32 %t52, 255  ; mod a power of two
  %t56 = icmp slt i32 %t55, 0
  br i1 %t56, label %L142, label %L140, !prof !0
L140:
  %t57 = icmp sgt i32 %t55, 255
  br i1 %t57, label %L142, label %L141, !prof !0
L142:
  br label %L123  ; 'VAL
L141:
  %t58 = trunc i32 %t55 to i8
  %t61 = zext i8 %t58 to i32
  %t62 = icmp sge i32 %t61, 0
  %t63 = icmp sle i32 %t61, 255
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L144, label %L143, !prof !1
L143:
  br label %L123  ; bound check
L144:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12154, i8 %t58)
  ; [sparrow-http-hpack.adb:81:7]
  ; ASSIGN Rest :=
  %t65 = load i32, ptr %value_s12155, !range !7
  %t66 = load i32, ptr %limit_s12158, !range !7
  %t68 = sub nsw i32 %t65, %t66  ; wrapping here is erroneous or impossible
  %t72 = icmp sge i32 %t68, 0
  %t73 = icmp sle i32 %t68, 2147483647
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L146, label %L145, !prof !1
L145:
  br label %L123  ; bound check
L146:
  store i32 %t68, ptr %rest_s12159  ; assignment
  ; [sparrow-http-hpack.adb:82:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L147
  ; -- loop header (L147)
L147:
  ; -- WHILE condition
  %t76 = load i32, ptr %rest_s12159, !range !7
  %t77 = add i32 0, 128
  %t78 = icmp sge i32 %t76, %t77
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L148, label %L149  ; WHILE cond -> body/exit
  ; -- loop body (L148)
L148:
  ; [sparrow-http-hpack.adb:83:10]
  ; CALL Append
  ; apply Append (procedure)
  %t83 = load i32, ptr %rest_s12159, !range !7
  %t84 = add i32 0, 128
  %t85 = and i32 %t83, 127  ; mod a power of two
  %t86 = add i32 0, 128
  %t88 = add nsw i32 %t85, %t86  ; wrapping here is erroneous or impossible
  %t89 = icmp slt i32 %t88, 0
  br i1 %t89, label %L152, label %L150, !prof !0
L150:
  %t90 = icmp sgt i32 %t88, 255
  br i1 %t90, label %L152, label %L151, !prof !0
L152:
  br label %L123  ; 'VAL
L151:
  %t91 = trunc i32 %t88 to i8
  %t94 = zext i8 %t91 to i32
  %t95 = icmp sge i32 %t94, 0
  %t96 = icmp sle i32 %t94, 255
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L154, label %L153, !prof !1
L153:
  br label %L123  ; bound check
L154:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12154, i8 %t91)
  ; [sparrow-http-hpack.adb:84:10]
  ; ASSIGN Rest :=
  %t98 = load i32, ptr %rest_s12159, !range !7
  %t99 = add i32 0, 128
  %t100 = udiv i32 %t98, %t99
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t100, ptr %rest_s12159  ; assignment
  ; -- back to loop header
  br label %L147
  ; -- END LOOP (L149)
L149:
  ; [sparrow-http-hpack.adb:86:7]
  ; CALL Append
  ; apply Append (procedure)
  %t104 = load i32, ptr %rest_s12159, !range !7
  %t105 = icmp slt i32 %t104, 0
  br i1 %t105, label %L157, label %L155, !prof !0
L155:
  %t106 = icmp sgt i32 %t104, 255
  br i1 %t106, label %L157, label %L156, !prof !0
L157:
  br label %L123  ; 'VAL
L156:
  %t107 = trunc i32 %t104 to i8
  %t110 = zext i8 %t107 to i32
  %t111 = icmp sge i32 %t110, 0
  %t112 = icmp sle i32 %t110, 255
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L159, label %L158, !prof !1
L158:
  br label %L123  ; bound check
L159:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12154, i8 %t107)
  ret void
}


; ============================================================
; PROCEDURE Encode_String
  ; [sparrow-http-hpack.adb:89:4]
; ============================================================
define void @sparrow__http__hpack__encode_string_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %text_s12162 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L161, label %L160, !prof !1  ; stack extent probe
L160:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L161
L161:
  %into_s12161 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %text_s12162
  ; [sparrow-http-hpack.adb:91:7]
  ; CALL Encode_Integer
  ; apply Encode_Integer (procedure)
  %t7 = load {ptr, ptr}, ptr %text_s12162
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
  %t21 = sext i32 0 to i64
  %t22 = sext i32 2147483647 to i64
  %t23 = icmp sge i64 %t18, %t21
  %t24 = icmp sle i64 %t18, %t22
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L163, label %L162, !prof !1
L162:
  br label %L164
L164:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L163:
  %t27 = trunc i64 %t18 to i32
  %t28 = add i32 0, 7
  %t31 = icmp sge i32 %t28, 1
  %t32 = icmp sle i32 %t28, 2147483647
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L166, label %L165, !prof !1
L165:
  br label %L164  ; bound check
L166:
  %t34 = add i32 0, 0
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L168, label %L167, !prof !1
L167:
  br label %L164  ; bound check
L168:
  call void @sparrow__http__hpack__encode_integer_s3249665182(ptr %into_s12161, i32 %t27, i32 %t28, i32 %t34)
  ; [sparrow-http-hpack.adb:92:7]
  ; CALL Append
  ; apply Append (procedure)
  %t41 = load {ptr, ptr}, ptr %text_s12162
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12161, {ptr, ptr} %t41)
  ret void
}


; ============================================================
; FUNCTION Static_Name
  ; [sparrow-http-hpack.adb:95:4]
; ============================================================
define {ptr, ptr} @sparrow__http__hpack__static_name_s2539229204(i8 %p0) inlinehint {
entry:
  %index_s12164 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i8 %p0, ptr %index_s12164
  ; [sparrow-http-hpack.adb:96:19]
  ; RETURN from Static_Name
  ; apply Static_Text (symbol)
  %t5 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i8, ptr %index_s12164, !range !10
  %t14 = sext i8 %t13 to i32
  %t15 = zext i32 %t14 to i64
  %elt.offset = sub nsw i64 %t15, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr @sparrow__http__hpack_tables__static_entries, i64 %elt.offset  ; &A (I) (composite component)
  %t18 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t19 = load i32, ptr %t18  ; .Name_First
  %t21 = load i8, ptr %index_s12164, !range !10
  %t22 = sext i8 %t21 to i32
  %t23 = zext i32 %t22 to i64
  %elt.offset.24 = sub nsw i64 %t23, 1  ; index - A'FIRST
  %a.elt.addr.25 = getelementptr inbounds [16 x i8], ptr @sparrow__http__hpack_tables__static_entries, i64 %elt.offset.24  ; &A (I) (composite component)
  %t26 = getelementptr i8, ptr %a.elt.addr.25, i64 4  ; field
  %t27 = load i32, ptr %t26  ; .Name_Last
  %t28 = icmp slt i32 %t19, %a1.first
  %t29 = icmp sgt i32 %t19, %a1.last
  %t30 = or i1 %t28, %t29
  %t31 = icmp slt i32 %t27, %a1.first
  %t32 = or i1 %t30, %t31
  %t33 = icmp sgt i32 %t27, %a1.last
  %t34 = or i1 %t32, %t33
  %t35 = icmp sle i32 %t19, %t27
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L171, label %L172, !prof !0
L171:
  br label %L173
L173:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; slice bound outside array
  unreachable
L172:
  %t38 = sub i32 %t19, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t38  ; &A (slice'FIRST)
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t19, ptr %a1.first.addr.41
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t27, ptr %a1.last.addr.42
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.45 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t51 = sext i32 %a1.first.48 to i64
  %t52 = sext i32 %a1.last.50 to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = mul i64 %t56, 1
  %a.block.bytes = add i64 %t57, 8  ; bounds and elements together
  %a.bounds.59 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.60 = getelementptr i8, ptr %a.bounds.59, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.59, ptr %a.bounds.46, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.60, ptr %a.data.45, i64 %t57, i1 false)
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %a.data.60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr %a.bounds.59, 1
  ret {ptr, ptr} %fat.62
}


; ============================================================
; PROCEDURE Encode_Status
  ; [sparrow-http-hpack.adb:98:4]
; ============================================================
define void @sparrow__http__hpack__encode_status_s3242111476(ptr nonnull noalias dereferenceable(21) %p0, i16 %p1) {
entry:
  %status_s12166 = alloca i16
  %index_s12167 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L175, label %L174, !prof !1  ; stack extent probe
L174:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L175
L175:
  %into_s12165 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s12166
  ; [sparrow-http-hpack.adb:99:7]
  ; CONST Index : i32
  ; [sparrow-http-hpack.adb:100:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i16, ptr %status_s12166, !range !11
  ; -- dispatch 8 alternative(s): 7 switch entry(s), 0 range compare(s)
  switch i16 %t5, label %L184 [ i16 200, label %L177 i16 204, label %L178 i16 206, label %L179 i16 304, label %L180 i16 400, label %L181 i16 404, label %L182 i16 500, label %L183 ]
  ; -- CASE expression alternatives
L177:
  %t6 = add i32 0, 8
  br label %L185
L185:
  br label %L176
L178:
  %t7 = add i32 0, 9
  br label %L186
L186:
  br label %L176
L179:
  %t8 = add i32 0, 10
  br label %L187
L187:
  br label %L176
L180:
  %t9 = add i32 0, 11
  br label %L188
L188:
  br label %L176
L181:
  %t10 = add i32 0, 12
  br label %L189
L189:
  br label %L176
L182:
  %t11 = add i32 0, 13
  br label %L190
L190:
  br label %L176
L183:
  %t12 = add i32 0, 14
  br label %L191
L191:
  br label %L176
L184:
  %t13 = add i32 0, 0
  br label %L192
L192:
  br label %L176
L176:
  %t14 = phi i32 [ %t6, %L185 ], [ %t7, %L186 ], [ %t8, %L187 ], [ %t9, %L188 ], [ %t10, %L189 ], [ %t11, %L190 ], [ %t12, %L191 ], [ %t13, %L192 ]
  store i32 %t14, ptr %index_s12167
  ; [sparrow-http-hpack.adb:104:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load i32, ptr %index_s12167, !range !7
  %t16 = add i32 0, 0
  %t17 = icmp sgt i32 %t15, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L194, label %L195  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L194:
  ; [sparrow-http-hpack.adb:105:10]
  ; CALL Encode_Integer
  ; apply Encode_Integer (procedure)
  %t21 = load i32, ptr %index_s12167, !range !7
  %t22 = add i32 0, 7
  %t25 = icmp sge i32 %t22, 1
  %t26 = icmp sle i32 %t22, 2147483647
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L197, label %L196, !prof !1
L196:
  br label %L198
L198:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; bound check
  unreachable
L197:
  %t29 = add i32 0, 128
  %t32 = icmp sge i32 %t29, 0
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L200, label %L199, !prof !1
L199:
  br label %L198  ; bound check
L200:
  call void @sparrow__http__hpack__encode_integer_s3249665182(ptr %into_s12165, i32 %t21, i32 %t22, i32 %t29)
  br label %L193
L195:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:107:10]
  ; CALL Encode_Integer
  ; apply Encode_Integer (procedure)
  %t36 = add i32 0, 8
  %t39 = icmp sge i32 %t36, 0
  %t40 = icmp sle i32 %t36, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L202, label %L201, !prof !1
L201:
  br label %L198  ; bound check
L202:
  %t42 = add i32 0, 4
  %t45 = icmp sge i32 %t42, 1
  %t46 = icmp sle i32 %t42, 2147483647
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L204, label %L203, !prof !1
L203:
  br label %L198  ; bound check
L204:
  %t48 = add i32 0, 0
  %t51 = icmp sge i32 %t48, 0
  %t52 = icmp sle i32 %t48, 2147483647
  %t53 = and i1 %t51, %t52
  br i1 %t53, label %L206, label %L205, !prof !1
L205:
  br label %L198  ; bound check
L206:
  call void @sparrow__http__hpack__encode_integer_s3249665182(ptr %into_s12165, i32 %t36, i32 %t42, i32 %t48)
  ; [sparrow-http-hpack.adb:108:10]
  ; CALL Append
  ; apply Append (procedure)
  %t56 = add i32 0, 3
  %t57 = icmp slt i32 %t56, 0
  br i1 %t57, label %L209, label %L207, !prof !0
L207:
  %t58 = icmp sgt i32 %t56, 255
  br i1 %t58, label %L209, label %L208, !prof !0
L209:
  br label %L198  ; 'VAL
L208:
  %t59 = trunc i32 %t56 to i8
  %t62 = zext i8 %t59 to i32
  %t63 = icmp sge i32 %t62, 0
  %t64 = icmp sle i32 %t62, 255
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L211, label %L210, !prof !1
L210:
  br label %L198  ; bound check
L211:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12165, i8 %t59)
  ; [sparrow-http-hpack.adb:109:10]
  ; CALL Append
  ; apply Append (procedure)
  %t69 = add i8 0, 48
  %t70 = zext i8 %t69 to i32
  ; apply NATURAL (type conversion)
  %t71 = load i16, ptr %status_s12166, !range !11
  ; bound check omitted: the operands confine the value to NATURAL
  %t72 = sext i16 %t71 to i32
  %t73 = add i32 0, 100
  %t74 = udiv i32 %t72, %t73
  %t75 = add i32 0, 10
  %t76 = urem i32 %t74, %t75
  %t77 = icmp ne i32 %t76, 0
  %t78 = xor i32 %t76, %t75
  %t79 = icmp slt i32 %t78, 0
  %t80 = and i1 %t77, %t79
  %t81 = add i32 %t76, %t75
  %t82 = select i1 %t80, i32 %t81, i32 %t76
  %t84 = add nsw i32 %t70, %t82  ; wrapping here is erroneous or impossible
  %t85 = icmp slt i32 %t84, 0
  br i1 %t85, label %L214, label %L212, !prof !0
L212:
  %t86 = icmp sgt i32 %t84, 255
  br i1 %t86, label %L214, label %L213, !prof !0
L214:
  br label %L198  ; 'VAL
L213:
  %t87 = trunc i32 %t84 to i8
  %t90 = zext i8 %t87 to i32
  %t91 = icmp sge i32 %t90, 0
  %t92 = icmp sle i32 %t90, 255
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L216, label %L215, !prof !1
L215:
  br label %L198  ; bound check
L216:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12165, i8 %t87)
  ; [sparrow-http-hpack.adb:110:10]
  ; CALL Append
  ; apply Append (procedure)
  %t97 = add i8 0, 48
  %t98 = zext i8 %t97 to i32
  ; apply NATURAL (type conversion)
  %t99 = load i16, ptr %status_s12166, !range !11
  ; bound check omitted: the operands confine the value to NATURAL
  %t100 = sext i16 %t99 to i32
  %t101 = add i32 0, 10
  %t102 = udiv i32 %t100, %t101
  %t103 = add i32 0, 10
  %t104 = urem i32 %t102, %t103
  %t105 = icmp ne i32 %t104, 0
  %t106 = xor i32 %t104, %t103
  %t107 = icmp slt i32 %t106, 0
  %t108 = and i1 %t105, %t107
  %t109 = add i32 %t104, %t103
  %t110 = select i1 %t108, i32 %t109, i32 %t104
  %t112 = add nsw i32 %t98, %t110  ; wrapping here is erroneous or impossible
  %t113 = icmp slt i32 %t112, 0
  br i1 %t113, label %L219, label %L217, !prof !0
L217:
  %t114 = icmp sgt i32 %t112, 255
  br i1 %t114, label %L219, label %L218, !prof !0
L219:
  br label %L198  ; 'VAL
L218:
  %t115 = trunc i32 %t112 to i8
  %t118 = zext i8 %t115 to i32
  %t119 = icmp sge i32 %t118, 0
  %t120 = icmp sle i32 %t118, 255
  %t121 = and i1 %t119, %t120
  br i1 %t121, label %L221, label %L220, !prof !1
L220:
  br label %L198  ; bound check
L221:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12165, i8 %t115)
  ; [sparrow-http-hpack.adb:111:10]
  ; CALL Append
  ; apply Append (procedure)
  %t125 = add i8 0, 48
  %t126 = zext i8 %t125 to i32
  ; apply NATURAL (type conversion)
  %t127 = load i16, ptr %status_s12166, !range !11
  ; bound check omitted: the operands confine the value to NATURAL
  %t128 = sext i16 %t127 to i32
  %t129 = add i32 0, 10
  %t130 = urem i32 %t128, %t129
  %t131 = icmp ne i32 %t130, 0
  %t132 = xor i32 %t130, %t129
  %t133 = icmp slt i32 %t132, 0
  %t134 = and i1 %t131, %t133
  %t135 = add i32 %t130, %t129
  %t136 = select i1 %t134, i32 %t135, i32 %t130
  %t138 = add nsw i32 %t126, %t136  ; wrapping here is erroneous or impossible
  %t139 = icmp slt i32 %t138, 0
  br i1 %t139, label %L224, label %L222, !prof !0
L222:
  %t140 = icmp sgt i32 %t138, 255
  br i1 %t140, label %L224, label %L223, !prof !0
L224:
  br label %L198  ; 'VAL
L223:
  %t141 = trunc i32 %t138 to i8
  %t144 = zext i8 %t141 to i32
  %t145 = icmp sge i32 %t144, 0
  %t146 = icmp sle i32 %t144, 255
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L226, label %L225, !prof !1
L225:
  br label %L198  ; bound check
L226:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12165, i8 %t141)
  br label %L193
  ; -- END IF
L193:
  ret void
}


; ============================================================
; PROCEDURE Encode_Field
  ; [sparrow-http-hpack.adb:115:4]
; ============================================================
define void @sparrow__http__hpack__encode_field_s2995909397(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %name_s12169 = alloca {ptr, ptr}
  %value_s12170 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %index_s12171 = alloca i32
  %candidate_s12172 = alloca i8  ; loop parameter
  %ss.mark.15 = alloca { ptr, i64, i64 }
  %t89 = alloca i1  ; whether the elements agree
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L228, label %L227, !prof !1  ; stack extent probe
L227:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L228
L228:
  %into_s12168 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12169
  store {ptr, ptr} %p2, ptr %value_s12170
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-hpack.adb:116:7]
  ; VAR Index : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %index_s12171
  ; [sparrow-http-hpack.adb:118:7]
  ; FOR Candidate IN  ... LOOP
  ; -- storage for loop parameter Candidate
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Candidate.range.null = trunc i32 1 to i8
  %t11 = trunc i32 61 to i8
  %t12 = icmp sgt i32 1, 61
  br i1 %t12, label %L232, label %L229, !prof !5  ; -> loop.exit / loop.init
L229:
  store i8 %Candidate.range.null, ptr %candidate_s12172
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L230
L230:
  %t14 = load i8, ptr %candidate_s12172
  %ss.mark.entry.16 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.16, ptr %ss.mark.15
  ; [sparrow-http-hpack.adb:119:10]
  ; IF statement
  ; -- evaluate condition
  %t18 = load i8, ptr %candidate_s12172, !range !10
  %t19 = sext i8 %t18 to i32
  %t20 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t20, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr @sparrow__http__hpack_tables__static_entries, i64 %elt.offset  ; &A (I) (composite component)
  %t23 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t24 = load i32, ptr %t23  ; .Name_First
  %t25 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t31 = icmp sge i32 %t24, %a1.first
  %t32 = icmp sle i32 %t24, %a1.last
  %t33 = and i1 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Landthen_check236
Landthen_check236:
  br i1 %t35, label %Landthen_right234, label %Landthen_done235
Landthen_right234:
  %t37 = load i8, ptr %candidate_s12172, !range !10
  %t38 = sext i8 %t37 to i32
  %t39 = zext i32 %t38 to i64
  %elt.offset.40 = sub nsw i64 %t39, 1  ; index - A'FIRST
  %a.elt.addr.41 = getelementptr inbounds [16 x i8], ptr @sparrow__http__hpack_tables__static_entries, i64 %elt.offset.40  ; &A (I) (composite component)
  %t42 = getelementptr i8, ptr %a.elt.addr.41, i64 4  ; field
  %t43 = load i32, ptr %t42  ; .Name_Last
  %t44 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.bounds.45 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp sge i32 %t43, %a1.first.47
  %t51 = icmp sle i32 %t43, %a1.last.49
  %t52 = and i1 %t50, %t51
  %t53 = zext i1 %t52 to i8
  %t54 = icmp ne i8 %t53, 0
  br label %Landthen_merge237
Landthen_merge237:
  br label %Landthen_done235
Landthen_done235:
  %t55 = phi i1 [ false, %Landthen_check236 ], [ %t54, %Landthen_merge237 ]
  %t56 = zext i1 %t55 to i8
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_check240
Landthen_check240:
  br i1 %t57, label %Landthen_right238, label %Landthen_done239
Landthen_right238:
  ; apply Static_Name (function)
  %t58 = load i8, ptr %candidate_s12172, !range !10
  %t59 = call {ptr, ptr} @sparrow__http__hpack__static_name_s2539229204(i8 %t58)
  %t60 = load {ptr, ptr}, ptr %name_s12169
  %a.bounds.61 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = sext i32 %a1.first.63 to i64
  %t67 = sext i32 %a1.last.65 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %a.bounds.72 = extractvalue {ptr, ptr} %t60, 1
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
  %t83 = icmp eq i64 %t71, %t82
  %a.data = extractvalue {ptr, ptr} %t59, 0
  %a.data.85 = extractvalue {ptr, ptr} %t60, 0
  %t86 = icmp eq i64 %t71, 0
  %t87 = icmp eq i64 %t82, 0
  %t88 = and i1 %t86, %t87
  store i1 %t83, ptr %t89
  br i1 %t83, label %L241, label %L242
L241:
  %t90 = call i32 @memcmp (ptr %a.data, ptr %a.data.85, i64 %t71)
  %t91 = icmp eq i32 %t90, 0
  store i1 %t91, ptr %t89
  br label %L242
L242:
  %t92 = load i1, ptr %t89
  %t93 = or i1 %t88, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Landthen_merge243
Landthen_merge243:
  br label %Landthen_done239
Landthen_done239:
  %t96 = phi i1 [ false, %Landthen_check240 ], [ %t95, %Landthen_merge243 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br i1 %t98, label %L244, label %L245  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L244:
  ; [sparrow-http-hpack.adb:123:13]
  ; ASSIGN Index :=
  ; apply NATURAL (type conversion)
  %t99 = load i8, ptr %candidate_s12172, !range !10
  ; bound check omitted: the operands confine the value to NATURAL
  %t100 = sext i8 %t99 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t100, ptr %index_s12171  ; assignment
  ; [sparrow-http-hpack.adb:124:13]
  ; EXIT (innermost loop)
  br label %L232  ; unconditional exit
L245:
  br label %L233
  ; -- END IF
L233:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.15
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  br label %L231
L231:
  %Candidate.at.last = icmp eq i8 %t14, %t11
  br i1 %Candidate.at.last, label %L232, label %L246  ; -> loop.exit / loop.inc
L246:
  %t104 = add nsw i8 %t14, 1
  store i8 %t104, ptr %candidate_s12172
  br label %L230
L232:
  ; [sparrow-http-hpack.adb:127:7]
  ; CALL Encode_Integer
  ; apply Encode_Integer (procedure)
  %t106 = load i32, ptr %index_s12171, !range !7
  %t107 = add i32 0, 4
  %t110 = icmp sge i32 %t107, 1
  %t111 = icmp sle i32 %t107, 2147483647
  %t112 = and i1 %t110, %t111
  br i1 %t112, label %L248, label %L247, !prof !1
L247:
  br label %L249
L249:
  %t113 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t113)  ; bound check
  unreachable
L248:
  %t114 = add i32 0, 0
  %t117 = icmp sge i32 %t114, 0
  %t118 = icmp sle i32 %t114, 2147483647
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L251, label %L250, !prof !1
L250:
  br label %L249  ; bound check
L251:
  call void @sparrow__http__hpack__encode_integer_s3249665182(ptr %into_s12168, i32 %t106, i32 %t107, i32 %t114)
  ; [sparrow-http-hpack.adb:128:7]
  ; IF statement
  ; -- evaluate condition
  %t120 = load i32, ptr %index_s12171, !range !7
  %t121 = add i32 0, 0
  %t122 = icmp eq i32 %t120, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br i1 %t124, label %L253, label %L254  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L253:
  ; [sparrow-http-hpack.adb:129:10]
  ; CALL Encode_String
  ; apply Encode_String (procedure)
  %t126 = load {ptr, ptr}, ptr %name_s12169
  call void @sparrow__http__hpack__encode_string_s3228682939(ptr %into_s12168, {ptr, ptr} %t126)
  br label %L252
L254:
  br label %L252
  ; -- END IF
L252:
  ; [sparrow-http-hpack.adb:131:7]
  ; CALL Encode_String
  ; apply Encode_String (procedure)
  %t128 = load {ptr, ptr}, ptr %value_s12170
  call void @sparrow__http__hpack__encode_string_s3228682939(ptr %into_s12168, {ptr, ptr} %t128)
  %ss.mark.held.129 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.129)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Decode_Huffman
  ; [sparrow-http-hpack.adb:137:4]
; ============================================================
define void @sparrow__http__hpack__decode_huffman_s3532080046({ptr, ptr} %p0, ptr nonnull noalias nocapture %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %source_s12173 = alloca {ptr, ptr}
  %code_s12177 = alloca i32
  %length_s12178 = alloca i32
  %byte__component_s12179 = alloca ptr  ; the component this iteration names
  %t9 = alloca i64  ; which component the iteration is at
  %bit_s12181 = alloca i32  ; loop parameter
  %position_s12182 = alloca i32
  store {ptr, ptr} %p0, ptr %source_s12173
  %text_s12174 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12175 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %result_s12176 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-http-hpack.adb:138:7]
  ; VAR Code : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t5, ptr %code_s12177
  ; [sparrow-http-hpack.adb:139:7]
  ; VAR Length : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %length_s12178
  ; [sparrow-http-hpack.adb:141:7]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12176  ; assignment
  ; [sparrow-http-hpack.adb:142:7]
  ; FOR Byte OF  ... LOOP
  ; -- where the component Byte names lives
  ; -- the array, evaluated once
  %t10 = load {ptr, ptr}, ptr %source_s12173
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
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
  %Byte.last = sub i64 %t22, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Byte.none = icmp sle i64 %t22, 0
  br i1 %Byte.none, label %L260, label %L257, !prof !5  ; -> loop.exit / loop.init
L257:
  store i64 0, ptr %t9
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L258
L258:
  %t27 = load i64, ptr %t9
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t27  ; &A (I)
  store ptr %a.elt.addr, ptr %byte__component_s12179  ; the component this iteration names
  ; [sparrow-http-hpack.adb:143:10]
  ; FOR Bit IN REVERSE ... LOOP
  ; -- storage for loop parameter Bit
  ; -- compute range bounds
  %t29 = add i32 0, 0
  %t30 = add i32 0, 7
  ; -- loop.entry: no iteration at all if the range is null
  %Bit.range.null = icmp sgt i32 %t29, %t30
  br i1 %Bit.range.null, label %L264, label %L261, !prof !5  ; -> loop.exit / loop.init
L261:
  store i32 %t30, ptr %bit_s12181
  %iteration.mark.32 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L262
L262:
  %t33 = load i32, ptr %bit_s12181
  ; [sparrow-http-hpack.adb:144:13]
  ; ASSIGN Code :=
  %t34 = load i32, ptr %code_s12177
  %t35 = add i32 0, 2
  %t37 = mul i32 %t34, %t35
  ; apply Unsigned_32 (type conversion)
  %t40 = load ptr, ptr %byte__component_s12179  ; renamed address
  %t39 = load i8, ptr %t40
  %t41 = zext i8 %t39 to i32
  %t42 = add i32 0, 2
  %t43 = load i32, ptr %bit_s12181, !range !12
  %t45 = sext i32 %t42 to i64
  %t46 = sext i32 %t43 to i64
  %t47 = icmp slt i64 %t46, 0
  br i1 %t47, label %L266, label %L265, !prof !0
L266:
  br label %L267
L267:
  %t48 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t48)  ; negative exponent
  unreachable
L265:
  %t49 = icmp sgt i64 %t46, 30
  br i1 %t49, label %L268, label %L269, !prof !0
L268:
  br label %L267  ; exponentiation overflow
L269:
  %t50 = icmp ult i64 %t46, 64
  %t51 = shl i64 1, %t46  ; 2 ** N
  %t52 = select i1 %t50, i64 %t51, i64 0
  %t53 = trunc i64 %t52 to i32
  %t55 = icmp eq i32 %t53, 0
  br i1 %t55, label %L270, label %L271, !prof !0
L270:
  br label %L267  ; division by zero
L271:
  %t56 = icmp eq i32 %t53, -1
  %t57 = shl i32 1, 31  ; type min magnitude
  %t58 = sub i32 0, %t57  ; negate to get actual min
  %t59 = icmp eq i32 %t41, %t58
  %t60 = and i1 %t56, %t59
  br i1 %t60, label %L272, label %L273, !prof !0
L272:
  br label %L267  ; division overflow (T'FIRST / -1)
L273:
  %t54 = sdiv i32 %t41, %t53
  %t61 = add i32 0, 2
  %t62 = and i32 %t54, 1  ; mod a power of two
  %t65 = icmp uge i32 %t62, 0
  %t66 = icmp sge i32 %t62, 0
  %t67 = and i1 %t66, %t65
  %t68 = icmp ule i32 %t62, 4294967295
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L275, label %L274, !prof !1
L274:
  br label %L267  ; bound check
L275:
  %t71 = add i32 %t37, %t62
  store i32 %t71, ptr %code_s12177  ; assignment
  ; [sparrow-http-hpack.adb:145:13]
  ; ASSIGN Length :=
  %t73 = load i32, ptr %length_s12178, !range !7
  %t74 = add i32 0, 1
  %t76 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t73, i32 %t74)
  %t77 = extractvalue {i32, i1} %t76, 0
  %t78 = extractvalue {i32, i1} %t76, 1
  br i1 %t78, label %L276, label %L277, !prof !0
L276:
  br label %L267  ; arithmetic overflow
L277:
  %t82 = icmp sge i32 %t77, 0
  %t83 = icmp sle i32 %t77, 2147483647
  %t84 = and i1 %t82, %t83
  br i1 %t84, label %L279, label %L278, !prof !1
L278:
  br label %L267  ; bound check
L279:
  store i32 %t77, ptr %length_s12178  ; assignment
  ; [sparrow-http-hpack.adb:146:13]
  ; IF statement
  ; -- evaluate condition
  %t85 = load i32, ptr %length_s12178, !range !7
  %t86 = add i32 0, 5  ; First'FIRST
  %t87 = icmp sge i32 %t85, %t86
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br label %Landthen_check283
Landthen_check283:
  br i1 %t89, label %Landthen_right281, label %Landthen_done282
Landthen_right281:
  %t90 = load i32, ptr %code_s12177
  ; apply Unsigned_32 (type conversion)
  ; apply First_Code (symbol)
  %t92 = load i32, ptr %length_s12178, !range !7
  %index.below.first = icmp slt i32 %t92, 5
  %index.above.last = icmp sgt i32 %t92, 30
  %t95 = or i1 %index.below.first, %index.above.last
  br i1 %t95, label %L284, label %L285, !prof !0
L284:
  br label %L267  ; index check failed
L285:
  %t96 = zext i32 %t92 to i64
  %elt.offset = sub nsw i64 %t96, 5  ; index - A'FIRST
  %a.elt.addr.98 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__first_code, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.98  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t100 = icmp uge i32 %t90, %a.elt
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Landthen_merge286
Landthen_merge286:
  br label %Landthen_done282
Landthen_done282:
  %t103 = phi i1 [ false, %Landthen_check283 ], [ %t102, %Landthen_merge286 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Landthen_check289
Landthen_check289:
  br i1 %t105, label %Landthen_right287, label %Landthen_done288
Landthen_right287:
  %t106 = load i32, ptr %code_s12177
  ; apply Unsigned_32 (type conversion)
  ; apply First_Code (symbol)
  %t108 = load i32, ptr %length_s12178, !range !7
  %index.below.first.109 = icmp slt i32 %t108, 5
  %index.above.last.110 = icmp sgt i32 %t108, 30
  %t111 = or i1 %index.below.first.109, %index.above.last.110
  br i1 %t111, label %L290, label %L291, !prof !0
L290:
  br label %L267  ; index check failed
L291:
  %t112 = zext i32 %t108 to i64
  %elt.offset.113 = sub nsw i64 %t112, 5  ; index - A'FIRST
  %a.elt.addr.114 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__first_code, i64 %elt.offset.113  ; &A (I)
  %a.elt.115 = load i32, ptr %a.elt.addr.114  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t117 = sub i32 %t106, %a.elt.115
  ; apply Unsigned_32 (type conversion)
  ; apply Code_Count (symbol)
  %t119 = load i32, ptr %length_s12178, !range !7
  %index.below.first.120 = icmp slt i32 %t119, 5
  %index.above.last.121 = icmp sgt i32 %t119, 30
  %t122 = or i1 %index.below.first.120, %index.above.last.121
  br i1 %t122, label %L292, label %L293, !prof !0
L292:
  br label %L267  ; index check failed
L293:
  %t123 = zext i32 %t119 to i64
  %elt.offset.124 = sub nsw i64 %t123, 5  ; index - A'FIRST
  %a.elt.addr.125 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__code_count, i64 %elt.offset.124  ; &A (I)
  %a.elt.126 = load i32, ptr %a.elt.addr.125  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t127 = icmp ult i32 %t117, %a.elt.126
  %t128 = zext i1 %t127 to i8
  %t129 = icmp ne i8 %t128, 0
  br label %Landthen_merge294
Landthen_merge294:
  br label %Landthen_done288
Landthen_done288:
  %t130 = phi i1 [ false, %Landthen_check289 ], [ %t129, %Landthen_merge294 ]
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L295, label %L296  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L295:
  ; [sparrow-http-hpack.adb:150:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-hpack.adb:151:19]
  ; CONST Position : i32
  ; apply First_Symbol (symbol)
  %t134 = load i32, ptr %length_s12178, !range !7
  %index.below.first.135 = icmp slt i32 %t134, 5
  %index.above.last.136 = icmp sgt i32 %t134, 30
  %t137 = or i1 %index.below.first.135, %index.above.last.136
  br i1 %t137, label %L297, label %L298, !prof !0
L297:
  br label %L267  ; index check failed
L298:
  %t138 = zext i32 %t134 to i64
  %elt.offset.139 = sub nsw i64 %t138, 5  ; index - A'FIRST
  %a.elt.addr.140 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__first_symbol, i64 %elt.offset.139  ; &A (I)
  %a.elt.141 = load i32, ptr %a.elt.addr.140  ; A (I)
  ; apply NATURAL (type conversion)
  %t142 = load i32, ptr %code_s12177
  ; apply Unsigned_32 (type conversion)
  ; apply First_Code (symbol)
  %t144 = load i32, ptr %length_s12178, !range !7
  %index.below.first.145 = icmp slt i32 %t144, 5
  %index.above.last.146 = icmp sgt i32 %t144, 30
  %t147 = or i1 %index.below.first.145, %index.above.last.146
  br i1 %t147, label %L299, label %L300, !prof !0
L299:
  br label %L267  ; index check failed
L300:
  %t148 = zext i32 %t144 to i64
  %elt.offset.149 = sub nsw i64 %t148, 5  ; index - A'FIRST
  %a.elt.addr.150 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__first_code, i64 %elt.offset.149  ; &A (I)
  %a.elt.151 = load i32, ptr %a.elt.addr.150  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t153 = sub i32 %t142, %a.elt.151
  %t156 = zext i32 %t153 to i64
  %t157 = sext i32 0 to i64
  %t158 = sext i32 2147483647 to i64
  %t159 = icmp sge i64 %t156, %t157
  %t160 = icmp sle i64 %t156, %t158
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L302, label %L301, !prof !1
L301:
  br label %L267  ; bound check
L302:
  %t163 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a.elt.141, i32 %t153)
  %t164 = extractvalue {i32, i1} %t163, 0
  %t165 = extractvalue {i32, i1} %t163, 1
  br i1 %t165, label %L303, label %L304, !prof !0
L303:
  br label %L267  ; arithmetic overflow
L304:
  store i32 %t164, ptr %position_s12182
  ; [sparrow-http-hpack.adb:154:19]
  ; IF statement
  ; -- evaluate condition
  %t166 = load i32, ptr %position_s12182, !range !7
  %t167 = add i32 0, 256  ; Last'LAST
  %t168 = icmp sgt i32 %t166, %t167
  %t169 = zext i1 %t168 to i8
  %t170 = icmp ne i8 %t169, 0
  br label %Lorelse_check308
Lorelse_check308:
  br i1 %t170, label %Lorelse_done307, label %Lorelse_right306
Lorelse_right306:
  ; apply By_Code (symbol)
  %t172 = load i32, ptr %position_s12182, !range !7
  %index.below.first.173 = icmp slt i32 %t172, 0
  %index.above.last.174 = icmp sgt i32 %t172, 256
  %t175 = or i1 %index.below.first.173, %index.above.last.174
  br i1 %t175, label %L309, label %L310, !prof !0
L309:
  br label %L267  ; index check failed
L310:
  %t176 = zext i32 %t172 to i64
  %a.elt.addr.177 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__by_code, i64 %t176  ; &A (I)
  %a.elt.178 = load i32, ptr %a.elt.addr.177  ; A (I)
  %t180 = icmp eq i32 %a.elt.178, 256
  %t181 = zext i1 %t180 to i8
  %t182 = icmp ne i8 %t181, 0
  br label %Lorelse_merge311
Lorelse_merge311:
  br label %Lorelse_done307
Lorelse_done307:
  %t183 = phi i1 [ true, %Lorelse_check308 ], [ %t182, %Lorelse_merge311 ]
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br i1 %t185, label %L312, label %L313  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L312:
  ; [sparrow-http-hpack.adb:155:22]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12176  ; assignment
  ; [sparrow-http-hpack.adb:156:22]
  ; RETURN from Decode_Huffman
  ret void

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:157:19]
L313:
  %t188 = load i32, ptr %last_s12175, !range !7
  %t190 = load {ptr, ptr}, ptr %text_s12174
  %a.bounds.191 = extractvalue {ptr, ptr} %t190, 1
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.191, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %t194 = icmp eq i32 %t188, %a1.last.193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br i1 %t196, label %L314, label %L315  ; ELSIF cond
L314:
  ; [sparrow-http-hpack.adb:158:22]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %result_s12176  ; assignment
  ; [sparrow-http-hpack.adb:159:22]
  ; RETURN from Decode_Huffman
  ret void
L315:
  br label %L305
  ; -- END IF
L305:
  ; [sparrow-http-hpack.adb:161:19]
  ; ASSIGN Last :=
  %t199 = load i32, ptr %last_s12175, !range !7
  %t200 = add i32 0, 1
  %t202 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t199, i32 %t200)
  %t203 = extractvalue {i32, i1} %t202, 0
  %t204 = extractvalue {i32, i1} %t202, 1
  br i1 %t204, label %L316, label %L317, !prof !0
L316:
  br label %L267  ; arithmetic overflow
L317:
  %t208 = icmp sge i32 %t203, 0
  %t209 = icmp sle i32 %t203, 2147483647
  %t210 = and i1 %t208, %t209
  br i1 %t210, label %L319, label %L318, !prof !1
L318:
  br label %L267  ; bound check
L319:
  store i32 %t203, ptr %last_s12175  ; assignment
  ; [sparrow-http-hpack.adb:162:19]
  ; ASSIGN indexed/slice :=
  %t211 = load {ptr, ptr}, ptr %text_s12174
  %a.data.212 = extractvalue {ptr, ptr} %t211, 0
  %a.bounds.213 = extractvalue {ptr, ptr} %t211, 1
  %a1.first.addr.214 = getelementptr inbounds i32, ptr %a.bounds.213, i32 0
  %a1.first.215 = load i32, ptr %a1.first.addr.214
  %a1.last.addr.216 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  %a1.last.217 = load i32, ptr %a1.last.addr.216
  %t218 = load i32, ptr %last_s12175, !range !7
  %a.last = sext i32 %t218 to i64
  %t220 = sext i32 %a1.first.215 to i64
  %t221 = sext i32 %a1.last.217 to i64
  %index.offset = sub i64 %a.last, %t220  ; index - first
  %t223 = sub i64 %t221, %t220
  %t224 = add i64 %t223, 1
  %t225 = icmp slt i64 %t224, 1
  %index.room = select i1 %t225, i64 0, i64 %t224  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L320, label %L321, !prof !0
L320:
  br label %L267  ; index check failed
L321:
  %t228 = sext i32 %t218 to i64
  %t229 = sext i32 %a1.first.215 to i64
  %elt.offset.230 = sub nsw i64 %t228, %t229  ; index - A'FIRST
  %a.elt.addr.231 = getelementptr inbounds i8, ptr %a.data.212, i64 %elt.offset.230  ; &A (I)
  ; apply By_Code (symbol)
  %t234 = load i32, ptr %position_s12182, !range !7
  %index.below.first.235 = icmp slt i32 %t234, 0
  %index.above.last.236 = icmp sgt i32 %t234, 256
  %t237 = or i1 %index.below.first.235, %index.above.last.236
  br i1 %t237, label %L322, label %L323, !prof !0
L322:
  br label %L267  ; index check failed
L323:
  %t238 = zext i32 %t234 to i64
  %a.elt.addr.239 = getelementptr inbounds i32, ptr @sparrow__http__hpack_tables__by_code, i64 %t238  ; &A (I)
  %a.elt.240 = load i32, ptr %a.elt.addr.239  ; A (I)
  %t241 = icmp slt i32 %a.elt.240, 0
  br i1 %t241, label %L326, label %L324, !prof !0
L324:
  %t242 = icmp sgt i32 %a.elt.240, 255
  br i1 %t242, label %L326, label %L325, !prof !0
L326:
  br label %L267  ; 'VAL
L325:
  %t243 = trunc i32 %a.elt.240 to i8
  %t246 = zext i8 %t243 to i32
  %t247 = icmp sge i32 %t246, 0
  %t248 = icmp sle i32 %t246, 255
  %t249 = and i1 %t247, %t248
  br i1 %t249, label %L328, label %L327, !prof !1
L327:
  br label %L267  ; bound check
L328:
  store i8 %t243, ptr %a.elt.addr.231  ; assignment
  ; [sparrow-http-hpack.adb:163:19]
  ; ASSIGN Code :=
  %t250 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t250, ptr %code_s12177  ; assignment
  ; [sparrow-http-hpack.adb:164:19]
  ; ASSIGN Length :=
  %t252 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t252, ptr %length_s12178  ; assignment
  br label %L280

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:166:13]
L296:
  %t254 = load i32, ptr %length_s12178, !range !7
  %t255 = add i32 0, 30
  %t256 = icmp eq i32 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L329, label %L330  ; ELSIF cond
L329:
  ; [sparrow-http-hpack.adb:167:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12176  ; assignment
  ; [sparrow-http-hpack.adb:168:16]
  ; RETURN from Decode_Huffman
  ret void
L330:
  br label %L280
  ; -- END IF
L280:
  br label %L263
L263:
  %Bit.at.last = icmp eq i32 %t33, %t29
  br i1 %Bit.at.last, label %L264, label %L331  ; -> loop.exit / loop.inc
L331:
  %t262 = sub nsw i32 %t33, 1
  store i32 %t262, ptr %bit_s12181
  br label %L262
L264:
  br label %L259
L259:
  %t263 = icmp eq i64 %t27, %Byte.last
  br i1 %t263, label %L260, label %L332  ; -> loop.exit / loop.inc
L332:
  %t264 = add nsw i64 %t27, 1
  store i64 %t264, ptr %t9
  br label %L258
L260:
  ; [sparrow-http-hpack.adb:173:7]
  ; IF statement
  ; -- evaluate condition
  %t265 = load i32, ptr %length_s12178, !range !7
  %t266 = add i32 0, 7
  %t267 = icmp sgt i32 %t265, %t266
  %t268 = zext i1 %t267 to i8
  %t269 = icmp ne i8 %t268, 0
  br label %Lorelse_check336
Lorelse_check336:
  br i1 %t269, label %Lorelse_done335, label %Lorelse_right334
Lorelse_right334:
  %t270 = load i32, ptr %code_s12177
  ; apply Shift_Left (function)
  %t271 = add i32 0, 1
  %t274 = icmp uge i32 %t271, 0
  %t275 = icmp sge i32 %t271, 0
  %t276 = and i1 %t275, %t274
  %t277 = icmp ule i32 %t271, 4294967295
  %t278 = and i1 %t276, %t277
  br i1 %t278, label %L338, label %L337, !prof !1
L337:
  br label %L267  ; bound check
L338:
  %t279 = load i32, ptr %length_s12178, !range !7
  %t280 = call i32 @interfaces__shift_left_s3803206274(i32 %t271, i32 %t279)
  %t281 = add i32 0, 1
  %t283 = sub i32 %t280, %t281
  %t284 = icmp ne i32 %t270, %t283
  %t285 = zext i1 %t284 to i8
  %t286 = icmp ne i8 %t285, 0
  br label %Lorelse_merge339
Lorelse_merge339:
  br label %Lorelse_done335
Lorelse_done335:
  %t287 = phi i1 [ true, %Lorelse_check336 ], [ %t286, %Lorelse_merge339 ]
  %t288 = zext i1 %t287 to i8
  %t289 = icmp ne i8 %t288, 0
  br i1 %t289, label %L340, label %L341  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L340:
  ; [sparrow-http-hpack.adb:174:10]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12176  ; assignment
  br label %L333
L341:
  br label %L333
  ; -- END IF
L333:
  ret void
}


; ============================================================
; PROCEDURE Decode
  ; [sparrow-http-hpack.adb:178:4]
; ============================================================
define void @sparrow__http__hpack__decode_s2291932449(ptr nonnull dereferenceable(5391) %p0, {ptr, ptr} %p1, ptr nonnull %p2, ptr nonnull dereferenceable(4) %p3, ptr nonnull noalias nocapture %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5, ptr nonnull noalias nocapture dereferenceable(1) %p6) {
entry:
  %__frame_base = alloca i8, i64 5448, align 16
  %ss.mark = alloca { ptr, i64, i64 }
  %position_s12190 = getelementptr i8, ptr %__frame_base, i64 5432  ; Position in the activation record
  %seen_s12191 = alloca i8, align 4
  %prefix_s12218 = alloca i32
  %index_s12219 = alloca i32
  %valid_s12220 = alloca i8, align 4
  %current_s12221 = alloca [16 x i8], align 8  ; record type
  %t65 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t165 = alloca i32
  %t170 = alloca [16 x i8]  ; record aggregate
  %a.bounds.slot.204 = alloca [2 x i32]  ; bounds for 1 dims
  %t333 = alloca i32  ; copy-in/copy-out temp
  %t336 = alloca i8  ; copy-in/copy-out temp
  %t421 = alloca i32  ; copy-in/copy-out temp
  %t424 = alloca i8  ; copy-in/copy-out temp
  %t489 = alloca i8  ; copy-in/copy-out temp
  %t510 = alloca i8  ; copy-in/copy-out temp
  %t554 = alloca i8  ; copy-in/copy-out temp
  %t575 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.661 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.690 = alloca [2 x i32]  ; bounds for 1 dims
  ; Frame for nested function access
  %this_s12183 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %block_s12184 = getelementptr i8, ptr %__frame_base, i64 5392
  store {ptr, ptr} %p1, ptr %block_s12184
  %text_s12185 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 5408
  store ptr %p2, ptr %t6
  %text_last_s12186 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %t7 = getelementptr i8, ptr %__frame_base, i64 5424
  store ptr %p3, ptr %t7
  %fields_s12187 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %count_s12188 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %result_s12189 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-hpack.adb:187:7]
  ; VAR Position : i32
  %t11 = load {ptr, ptr}, ptr %block_s12184
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %position_s12190
  ; [sparrow-http-hpack.adb:188:7]
  ; VAR Seen : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %seen_s12191
  store i1 true, ptr @read_integer_s12192.elab  ; Read_Integer body elaborated
  store i1 true, ptr @read_string_s12200.elab  ; Read_String body elaborated
  store i1 true, ptr @copy_entry_s12207.elab  ; Copy_Entry body elaborated
  ; [sparrow-http-hpack.adb:298:7]
  ; VAR Prefix : i32
  ; [sparrow-http-hpack.adb:299:7]
  ; VAR Index : i32
  ; [sparrow-http-hpack.adb:300:7]
  ; VAR Valid : i8
  ; [sparrow-http-hpack.adb:301:7]
  ; VAR Current : ptr
  %t16 = getelementptr i8, ptr %current_s12221, i64 0
  call void @llvm.memset.p0.i64(ptr %t16, i8 0, i64 16, i1 false)  ; cleared
  %t17 = getelementptr i8, ptr %current_s12221, i64 0
  %t18 = add i32 0, 1
  %t21 = icmp sge i32 %t18, 1
  %t22 = icmp sle i32 %t18, 2147483647
  %t23 = and i1 %t21, %t22
  br i1 %t23, label %L345, label %L344, !prof !1
L344:
  br label %L346
L346:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; bound check
  unreachable
L345:
  %t25 = getelementptr i8, ptr %t17, i64 0  ; Name_First default
  store i32 %t18, ptr %t25
  %t26 = add i32 0, 0
  %t29 = icmp sge i32 %t26, 0
  %t30 = icmp sle i32 %t26, 2147483647
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L348, label %L347, !prof !1
L347:
  br label %L346  ; bound check
L348:
  %t32 = getelementptr i8, ptr %t17, i64 4  ; Name_Last default
  store i32 %t26, ptr %t32
  %t33 = add i32 0, 1
  %t36 = icmp sge i32 %t33, 1
  %t37 = icmp sle i32 %t33, 2147483647
  %t38 = and i1 %t36, %t37
  br i1 %t38, label %L350, label %L349, !prof !1
L349:
  br label %L346  ; bound check
L350:
  %t39 = getelementptr i8, ptr %t17, i64 8  ; Value_First default
  store i32 %t33, ptr %t39
  %t40 = add i32 0, 0
  %t43 = icmp sge i32 %t40, 0
  %t44 = icmp sle i32 %t40, 2147483647
  %t45 = and i1 %t43, %t44
  br i1 %t45, label %L352, label %L351, !prof !1
L351:
  br label %L346  ; bound check
L352:
  %t46 = getelementptr i8, ptr %t17, i64 12  ; Value_Last default
  store i32 %t40, ptr %t46
  ; [sparrow-http-hpack.adb:303:7]
  ; ASSIGN Text :=
  %t47 = load {ptr, ptr}, ptr %text_s12185
  %a.bounds.48 = extractvalue {ptr, ptr} %t47, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t53 = sext i32 %a1.first.50 to i64
  %t54 = sext i32 %a1.last to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = mul i64 %t58, 1
  %t60 = icmp slt i64 %t59, 0
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = icmp ugt i64 %t61, 2147483647
  br i1 %t62, label %L353, label %L354, !prof !0
L353:
  br label %L355
L355:
  %t63 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t63)  ; aggregate size exceeds INTEGER range
  unreachable
L354:
  %t64 = call ptr @__ada_sec_stack_alloc(i64 %t61)  ; an actual too large to trust to the stack
  %t66 = icmp sgt i32 %a1.first.50, %a1.last
  br i1 %t66, label %L359, label %L356, !prof !5  ; -> loop.exit / loop.init
L356:
  store i32 %a1.first.50, ptr %t65
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L357
L357:
  %t68 = load i32, ptr %t65
  %t69 = sub i32 %t68, %a1.first.50
  %t70 = add i8 0, 32
  %t73 = zext i8 %t70 to i32
  %t74 = icmp sge i32 %t73, 0
  %t75 = icmp sle i32 %t73, 255
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L361, label %L360, !prof !1
L360:
  br label %L346  ; bound check
L361:
  %t77 = getelementptr i8, ptr %t64, i32 %t69
  store i8 %t70, ptr %t77
  br label %L358
L358:
  %t78 = icmp eq i32 %t68, %a1.last
  br i1 %t78, label %L359, label %L362  ; -> loop.exit / loop.inc
L362:
  %t79 = add nsw i32 %t68, 1
  store i32 %t79, ptr %t65
  br label %L357
L359:
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.50, ptr %a1.first.addr.81
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.82
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t64, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t47, 0
  %a.bounds.86 = extractvalue {ptr, ptr} %t47, 1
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
  %t97 = icmp slt i64 %t96, 0
  %t98 = select i1 %t97, i64 0, i64 %t96
  %a.bounds.99 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %t104 = sext i32 %a1.first.101 to i64
  %t105 = sext i32 %a1.last.103 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = sext i32 %a1.first.111 to i64
  %t115 = sext i32 %a1.last.113 to i64
  %t116 = sub i64 %t115, %t114
  %t117 = add i64 %t116, 1
  %t118 = icmp sgt i64 %t114, %t115
  %t119 = select i1 %t118, i64 0, i64 %t117
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = sext i32 %a1.first.121 to i64
  %t125 = sext i32 %a1.last.123 to i64
  %t126 = sub i64 %t125, %t124
  %t127 = add i64 %t126, 1
  %t128 = icmp sgt i64 %t124, %t125
  %t129 = select i1 %t128, i64 0, i64 %t127
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.131 = load i32, ptr %a1.first.addr.130
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.133 = load i32, ptr %a1.last.addr.132
  %t134 = sext i32 %a1.first.131 to i64
  %t135 = sext i32 %a1.last.133 to i64
  %t136 = sub i64 %t135, %t134
  %t137 = add i64 %t136, 1
  %t138 = icmp sgt i64 %t134, %t135
  %t139 = select i1 %t138, i64 0, i64 %t137
  %t140 = icmp ne i64 %t119, 0
  %t141 = icmp ne i64 %t139, 0
  %t142 = or i1 %t140, %t141
  %t143 = icmp ne i64 %t109, %t129
  %t144 = and i1 %t143, %t142
  br i1 %t144, label %L363, label %L364, !prof !0
L363:
  br label %L346  ; length check failed
L364:
  %a.data.145 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.145, i64 %t98, i1 false)
  ; [sparrow-http-hpack.adb:304:7]
  ; ASSIGN Text_Last :=
  %t146 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t146, ptr %text_last_s12186  ; assignment
  ; [sparrow-http-hpack.adb:305:7]
  ; ASSIGN Fields :=
  %t148 = load {ptr, ptr}, ptr %fields_s12187
  %a.bounds.149 = extractvalue {ptr, ptr} %t148, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = sext i32 %a1.first.151 to i64
  %t155 = sext i32 %a1.last.153 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = mul i64 %t159, 16
  %t161 = icmp slt i64 %t160, 0
  %t162 = select i1 %t161, i64 0, i64 %t160
  %t163 = icmp ugt i64 %t162, 2147483647
  br i1 %t163, label %L365, label %L366, !prof !0
L365:
  br label %L355  ; aggregate size exceeds INTEGER range
L366:
  %t164 = call ptr @__ada_sec_stack_alloc(i64 %t162)  ; an actual too large to trust to the stack
  %t166 = icmp sgt i32 %a1.first.151, %a1.last.153
  br i1 %t166, label %L370, label %L367, !prof !5  ; -> loop.exit / loop.init
L367:
  store i32 %a1.first.151, ptr %t165
  %iteration.mark.167 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L368
L368:
  %t168 = load i32, ptr %t165
  %t169 = sub i32 %t168, %a1.first.151
  %t171 = getelementptr i8, ptr %t170, i64 0  ; field
  %t172 = add i32 0, 1
  %t175 = icmp sge i32 %t172, 1
  %t176 = icmp sle i32 %t172, 2147483647
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L372, label %L371, !prof !1
L371:
  br label %L346  ; bound check
L372:
  store i32 %t172, ptr %t171
  %t178 = getelementptr i8, ptr %t170, i64 4  ; field
  %t179 = add i32 0, 0
  %t182 = icmp sge i32 %t179, 0
  %t183 = icmp sle i32 %t179, 2147483647
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L374, label %L373, !prof !1
L373:
  br label %L346  ; bound check
L374:
  store i32 %t179, ptr %t178
  %t185 = getelementptr i8, ptr %t170, i64 8  ; field
  %t186 = add i32 0, 1
  %t189 = icmp sge i32 %t186, 1
  %t190 = icmp sle i32 %t186, 2147483647
  %t191 = and i1 %t189, %t190
  br i1 %t191, label %L376, label %L375, !prof !1
L375:
  br label %L346  ; bound check
L376:
  store i32 %t186, ptr %t185
  %t192 = getelementptr i8, ptr %t170, i64 12  ; field
  %t193 = add i32 0, 0
  %t196 = icmp sge i32 %t193, 0
  %t197 = icmp sle i32 %t193, 2147483647
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L378, label %L377, !prof !1
L377:
  br label %L346  ; bound check
L378:
  store i32 %t193, ptr %t192
  %t199 = sext i32 %t169 to i64
  %t200 = mul i64 %t199, 16
  %t201 = getelementptr i8, ptr %t164, i64 %t200
  call void @llvm.memcpy.p0.p0.i64(ptr %t201, ptr %t170, i64 16, i1 false)
  br label %L369
L369:
  %t202 = icmp eq i32 %t168, %a1.last.153
  br i1 %t202, label %L370, label %L379  ; -> loop.exit / loop.inc
L379:
  %t203 = add nsw i32 %t168, 1
  store i32 %t203, ptr %t165
  br label %L368
L370:
  %a1.first.addr.205 = getelementptr inbounds i32, ptr %a.bounds.slot.204, i32 0
  store i32 %a1.first.151, ptr %a1.first.addr.205
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.slot.204, i32 1
  store i32 %a1.last.153, ptr %a1.last.addr.206
  %fat.data.207 = insertvalue {ptr, ptr} undef, ptr %t164, 0
  %fat.208 = insertvalue {ptr, ptr} %fat.data.207, ptr %a.bounds.slot.204, 1
  %a.data.209 = extractvalue {ptr, ptr} %t148, 0
  %a.bounds.210 = extractvalue {ptr, ptr} %t148, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %t215 = sext i32 %a1.first.212 to i64
  %t216 = sext i32 %a1.last.214 to i64
  %t217 = sub i64 %t216, %t215
  %t218 = add i64 %t217, 1
  %t219 = icmp sgt i64 %t215, %t216
  %t220 = select i1 %t219, i64 0, i64 %t218
  %t221 = icmp slt i64 %t220, 0
  %t222 = select i1 %t221, i64 0, i64 %t220
  %t223 = mul i64 %t222, 16  ; * element size
  %a.bounds.224 = extractvalue {ptr, ptr} %fat.208, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %t229 = sext i32 %a1.first.226 to i64
  %t230 = sext i32 %a1.last.228 to i64
  %t231 = sub i64 %t230, %t229
  %t232 = add i64 %t231, 1
  %t233 = icmp sgt i64 %t229, %t230
  %t234 = select i1 %t233, i64 0, i64 %t232
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = sext i32 %a1.first.236 to i64
  %t240 = sext i32 %a1.last.238 to i64
  %t241 = sub i64 %t240, %t239
  %t242 = add i64 %t241, 1
  %t243 = icmp sgt i64 %t239, %t240
  %t244 = select i1 %t243, i64 0, i64 %t242
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %t249 = sext i32 %a1.first.246 to i64
  %t250 = sext i32 %a1.last.248 to i64
  %t251 = sub i64 %t250, %t249
  %t252 = add i64 %t251, 1
  %t253 = icmp sgt i64 %t249, %t250
  %t254 = select i1 %t253, i64 0, i64 %t252
  %a1.first.addr.255 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.256 = load i32, ptr %a1.first.addr.255
  %a1.last.addr.257 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.258 = load i32, ptr %a1.last.addr.257
  %t259 = sext i32 %a1.first.256 to i64
  %t260 = sext i32 %a1.last.258 to i64
  %t261 = sub i64 %t260, %t259
  %t262 = add i64 %t261, 1
  %t263 = icmp sgt i64 %t259, %t260
  %t264 = select i1 %t263, i64 0, i64 %t262
  %t265 = icmp ne i64 %t244, 0
  %t266 = icmp ne i64 %t264, 0
  %t267 = or i1 %t265, %t266
  %t268 = icmp ne i64 %t234, %t254
  %t269 = and i1 %t268, %t267
  br i1 %t269, label %L380, label %L381, !prof !0
L380:
  br label %L346  ; length check failed
L381:
  %a.data.270 = extractvalue {ptr, ptr} %fat.208, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data.209, ptr %a.data.270, i64 %t223, i1 false)
  ; [sparrow-http-hpack.adb:306:7]
  ; ASSIGN Count :=
  %t271 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t271, ptr %count_s12188  ; assignment
  ; [sparrow-http-hpack.adb:307:7]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %result_s12189  ; assignment
  ; [sparrow-http-hpack.adb:308:7]
  ; LOOP (anonymous)
  %iteration.mark.275 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L382
  ; -- loop header (L382)
L382:
  ; -- WHILE condition
  %t276 = load i32, ptr %position_s12190
  %t277 = load {ptr, ptr}, ptr %block_s12184
  %a.bounds.278 = extractvalue {ptr, ptr} %t277, 1
  %a1.first.addr.279 = getelementptr inbounds i32, ptr %a.bounds.278, i32 0
  %a1.first.280 = load i32, ptr %a1.first.addr.279
  %a1.last.addr.281 = getelementptr inbounds i32, ptr %a.bounds.278, i32 1
  %a1.last.282 = load i32, ptr %a1.last.addr.281
  %t283 = icmp sge i32 %t276, %a1.first.280
  %t284 = icmp sle i32 %t276, %a1.last.282
  %t285 = and i1 %t283, %t284
  %t286 = zext i1 %t285 to i8
  %t287 = icmp ne i8 %t286, 0
  br i1 %t287, label %L383, label %L384  ; WHILE cond -> body/exit
  ; -- loop body (L383)
L383:
  ; [sparrow-http-hpack.adb:309:10]
  ; ASSIGN Prefix :=
  ; apply Block (symbol)
  %t289 = load {ptr, ptr}, ptr %block_s12184
  %a.data.290 = extractvalue {ptr, ptr} %t289, 0
  %a.bounds.291 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  %t296 = load i32, ptr %position_s12190
  %a.last = sext i32 %t296 to i64
  %t298 = sext i32 %a1.first.293 to i64
  %t299 = sext i32 %a1.last.295 to i64
  %index.offset = sub i64 %a.last, %t298  ; index - first
  %t301 = sub i64 %t299, %t298
  %t302 = add i64 %t301, 1
  %t303 = icmp slt i64 %t302, 1
  %index.room = select i1 %t303, i64 0, i64 %t302  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L385, label %L386, !prof !0
L385:
  br label %L346  ; index check failed
L386:
  %t306 = sext i32 %t296 to i64
  %t307 = sext i32 %a1.first.293 to i64
  %elt.offset = sub nsw i64 %t306, %t307  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.290, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t311 = zext i8 %a.elt to i32
  %t315 = icmp sge i32 %t311, 0
  %t316 = icmp sle i32 %t311, 2147483647
  %t317 = and i1 %t315, %t316
  br i1 %t317, label %L388, label %L387, !prof !1
L387:
  br label %L346  ; bound check
L388:
  store i32 %t311, ptr %prefix_s12218  ; assignment
  ; [sparrow-http-hpack.adb:311:10]
  ; IF statement
  ; -- evaluate condition
  %t318 = load i32, ptr %prefix_s12218, !range !7
  %t319 = add i32 0, 32
  %t320 = add i32 0, 63
  %t321 = icmp sge i32 %t318, %t319
  %t322 = icmp sle i32 %t318, %t320
  %t323 = and i1 %t321, %t322
  %t324 = zext i1 %t323 to i8
  %t325 = icmp ne i8 %t324, 0
  br i1 %t325, label %L390, label %L391  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L390:
  ; [sparrow-http-hpack.adb:312:13]
  ; CALL Read_Integer
  ; apply Read_Integer (procedure)
  %t326 = add i32 0, 5
  %t329 = icmp sge i32 %t326, 1
  %t330 = icmp sle i32 %t326, 2147483647
  %t331 = and i1 %t329, %t330
  br i1 %t331, label %L393, label %L392, !prof !1
L392:
  br label %L346  ; bound check
L393:
  %t334 = load i32, ptr %index_s12219
  store i32 %t334, ptr %t333  ; copy-in
  %t337 = load i8, ptr %valid_s12220
  store i8 %t337, ptr %t336  ; copy-in
  call void @read_integer_s12192(ptr %__frame_base, i32 %t326, ptr %t333, ptr %t336)
  %t338 = load i32, ptr %t333  ; copy-out
  %t341 = icmp sge i32 %t338, 0
  %t342 = icmp sle i32 %t338, 2147483647
  %t343 = and i1 %t341, %t342
  br i1 %t343, label %L395, label %L394, !prof !1
L394:
  br label %L346  ; bound check
L395:
  store i32 %t338, ptr %index_s12219  ; OUT param copy-back
  %t344 = load i8, ptr %t336  ; copy-out
  %t347 = sext i8 %t344 to i32
  %t348 = icmp sge i32 %t347, 0
  %t349 = icmp sle i32 %t347, 1
  %t350 = and i1 %t348, %t349
  br i1 %t350, label %L397, label %L396, !prof !1
L396:
  br label %L346  ; bound check
L397:
  store i8 %t344, ptr %valid_s12220  ; OUT param copy-back
  ; [sparrow-http-hpack.adb:313:13]
  ; IF statement
  ; -- evaluate condition
  %t351 = load i8, ptr %seen_s12191, !range !13
  %t352 = icmp ne i8 %t351, 0
  br label %Lorelse_check401
Lorelse_check401:
  br i1 %t352, label %Lorelse_done400, label %Lorelse_right399
Lorelse_right399:
  %t353 = load i8, ptr %valid_s12220
  %t355 = icmp ne i8 %t353, 0
  %t356 = xor i1 %t355, 1
  %t354 = zext i1 %t356 to i8
  %t357 = icmp ne i8 %t354, 0
  br label %Lorelse_merge402
Lorelse_merge402:
  br label %Lorelse_done400
Lorelse_done400:
  %t358 = phi i1 [ true, %Lorelse_check401 ], [ %t357, %Lorelse_merge402 ]
  %t359 = zext i1 %t358 to i8
  %t360 = icmp ne i8 %t359, 0
  br label %Lorelse_check405
Lorelse_check405:
  br i1 %t360, label %Lorelse_done404, label %Lorelse_right403
Lorelse_right403:
  %t361 = load i32, ptr %index_s12219
  %t363 = icmp sgt i32 %t361, 4096
  %t364 = zext i1 %t363 to i8
  %t365 = icmp ne i8 %t364, 0
  br label %Lorelse_merge406
Lorelse_merge406:
  br label %Lorelse_done404
Lorelse_done404:
  %t366 = phi i1 [ true, %Lorelse_check405 ], [ %t365, %Lorelse_merge406 ]
  %t367 = zext i1 %t366 to i8
  %t368 = icmp ne i8 %t367, 0
  br i1 %t368, label %L407, label %L408  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L407:
  ; [sparrow-http-hpack.adb:314:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12189  ; assignment
  ; [sparrow-http-hpack.adb:315:16]
  ; RETURN from Decode
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L408:
  br label %L398
  ; -- END IF
L398:
  ; [sparrow-http-hpack.adb:317:13]
  ; ASSIGN .Max_Size :=
  %t373 = getelementptr i8, ptr %this_s12183, i64 5387  ; field
  %t374 = load i32, ptr %index_s12219
  %t377 = icmp sge i32 %t374, 0
  %t378 = icmp sle i32 %t374, 4096
  %t379 = and i1 %t377, %t378
  br i1 %t379, label %L410, label %L409, !prof !1
L409:
  br label %L346  ; bound check
L410:
  store i32 %t374, ptr %t373  ; assignment
  ; [sparrow-http-hpack.adb:318:13]
  ; CALL Make_Room
  ; apply Make_Room (procedure)
  %t381 = add i32 0, 0
  %t384 = icmp sge i32 %t381, 0
  %t385 = icmp sle i32 %t381, 2147483647
  %t386 = and i1 %t384, %t385
  br i1 %t386, label %L412, label %L411, !prof !1
L411:
  br label %L346  ; bound check
L412:
  call void @sparrow__http__hpack__make_room_s3077699712(ptr %this_s12183, i32 %t381)
  br label %L389
L391:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:320:13]
  ; IF statement
  ; -- evaluate condition
  %t387 = load i32, ptr %count_s12188, !range !7
  %t389 = load {ptr, ptr}, ptr %fields_s12187
  %a.bounds.390 = extractvalue {ptr, ptr} %t389, 1
  %a1.last.addr.391 = getelementptr inbounds i32, ptr %a.bounds.390, i32 1
  %a1.last.392 = load i32, ptr %a1.last.addr.391
  %t393 = icmp eq i32 %t387, %a1.last.392
  %t394 = zext i1 %t393 to i8
  %t395 = icmp ne i8 %t394, 0
  br i1 %t395, label %L414, label %L415  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L414:
  ; [sparrow-http-hpack.adb:321:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %result_s12189  ; assignment
  ; [sparrow-http-hpack.adb:322:16]
  ; RETURN from Decode
  %ss.mark.held.398 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.398)  ; leaving every secondary stack master
  ret void
L415:
  br label %L413
  ; -- END IF
L413:
  ; [sparrow-http-hpack.adb:324:13]
  ; ASSIGN Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %seen_s12191  ; assignment
  ; [sparrow-http-hpack.adb:325:13]
  ; CALL Read_Integer
  ; apply Read_Integer (procedure)
  ; [sparrow-http-hpack.adb:325:28]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t401 = load i32, ptr %prefix_s12218, !range !7
  %t402 = add i32 0, 128
  %t403 = icmp sge i32 %t401, %t402
  %t404 = zext i1 %t403 to i8
  %t405 = icmp ne i8 %t404, 0
  br i1 %t405, label %L417, label %L418  ; IF expression condition
L417:
  %t406 = add i32 0, 7
  br label %L419
L419:
  br label %L416
L418:
  ; -- condition of arm #2
  %t407 = load i32, ptr %prefix_s12218, !range !7
  %t408 = add i32 0, 64
  %t409 = icmp sge i32 %t407, %t408
  %t410 = zext i1 %t409 to i8
  %t411 = icmp ne i8 %t410, 0
  br i1 %t411, label %L420, label %L421  ; IF expression condition
L420:
  %t412 = add i32 0, 6
  br label %L422
L422:
  br label %L416
L421:
  %t413 = add i32 0, 4
  br label %L423
L423:
  br label %L416
L416:
  %t414 = phi i32 [ %t406, %L419 ], [ %t412, %L422 ], [ %t413, %L423 ]
  %t417 = icmp sge i32 %t414, 1
  %t418 = icmp sle i32 %t414, 2147483647
  %t419 = and i1 %t417, %t418
  br i1 %t419, label %L425, label %L424, !prof !1
L424:
  br label %L346  ; bound check
L425:
  %t422 = load i32, ptr %index_s12219
  store i32 %t422, ptr %t421  ; copy-in
  %t425 = load i8, ptr %valid_s12220
  store i8 %t425, ptr %t424  ; copy-in
  call void @read_integer_s12192(ptr %__frame_base, i32 %t414, ptr %t421, ptr %t424)
  %t426 = load i32, ptr %t421  ; copy-out
  %t429 = icmp sge i32 %t426, 0
  %t430 = icmp sle i32 %t426, 2147483647
  %t431 = and i1 %t429, %t430
  br i1 %t431, label %L427, label %L426, !prof !1
L426:
  br label %L346  ; bound check
L427:
  store i32 %t426, ptr %index_s12219  ; OUT param copy-back
  %t432 = load i8, ptr %t424  ; copy-out
  %t435 = sext i8 %t432 to i32
  %t436 = icmp sge i32 %t435, 0
  %t437 = icmp sle i32 %t435, 1
  %t438 = and i1 %t436, %t437
  br i1 %t438, label %L429, label %L428, !prof !1
L428:
  br label %L346  ; bound check
L429:
  store i8 %t432, ptr %valid_s12220  ; OUT param copy-back
  ; [sparrow-http-hpack.adb:326:13]
  ; IF statement
  ; -- evaluate condition
  %t439 = load i8, ptr %valid_s12220
  %t441 = icmp ne i8 %t439, 0
  %t442 = xor i1 %t441, 1
  %t440 = zext i1 %t442 to i8
  %t443 = icmp ne i8 %t440, 0
  br label %Lorelse_check433
Lorelse_check433:
  br i1 %t443, label %Lorelse_done432, label %Lorelse_right431
Lorelse_right431:
  %t444 = load i32, ptr %prefix_s12218, !range !7
  %t445 = add i32 0, 128
  %t446 = icmp sge i32 %t444, %t445
  %t447 = zext i1 %t446 to i8
  %t448 = icmp ne i8 %t447, 0
  br label %Landthen_check436
Landthen_check436:
  br i1 %t448, label %Landthen_right434, label %Landthen_done435
Landthen_right434:
  %t449 = load i32, ptr %index_s12219
  %t450 = add i32 0, 0
  %t451 = icmp eq i32 %t449, %t450
  %t452 = zext i1 %t451 to i8
  %t453 = icmp ne i8 %t452, 0
  br label %Landthen_merge437
Landthen_merge437:
  br label %Landthen_done435
Landthen_done435:
  %t454 = phi i1 [ false, %Landthen_check436 ], [ %t453, %Landthen_merge437 ]
  %t455 = zext i1 %t454 to i8
  %t456 = icmp ne i8 %t455, 0
  br label %Lorelse_merge438
Lorelse_merge438:
  br label %Lorelse_done432
Lorelse_done432:
  %t457 = phi i1 [ true, %Lorelse_check433 ], [ %t456, %Lorelse_merge438 ]
  %t458 = zext i1 %t457 to i8
  %t459 = icmp ne i8 %t458, 0
  br i1 %t459, label %L439, label %L440  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L439:
  ; [sparrow-http-hpack.adb:327:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12189  ; assignment
  ; [sparrow-http-hpack.adb:328:16]
  ; RETURN from Decode
  %ss.mark.held.462 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.462)  ; leaving every secondary stack master
  ret void
L440:
  br label %L430
  ; -- END IF
L430:
  ; [sparrow-http-hpack.adb:332:13]
  ; ASSIGN .Name_First :=
  %t464 = getelementptr i8, ptr %current_s12221, i64 0  ; field
  %t465 = load i32, ptr %text_last_s12186
  %t466 = add i32 0, 1
  %t468 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t465, i32 %t466)
  %t469 = extractvalue {i32, i1} %t468, 0
  %t470 = extractvalue {i32, i1} %t468, 1
  br i1 %t470, label %L441, label %L442, !prof !0
L441:
  br label %L346  ; arithmetic overflow
L442:
  %t473 = icmp sge i32 %t469, 1
  %t474 = icmp sle i32 %t469, 2147483647
  %t475 = and i1 %t473, %t474
  br i1 %t475, label %L444, label %L443, !prof !1
L443:
  br label %L346  ; bound check
L444:
  store i32 %t469, ptr %t464  ; assignment
  ; [sparrow-http-hpack.adb:333:13]
  ; IF statement
  ; -- evaluate condition
  %t476 = load i32, ptr %index_s12219
  %t477 = add i32 0, 0
  %t478 = icmp sgt i32 %t476, %t477
  %t479 = zext i1 %t478 to i8
  %t480 = icmp ne i8 %t479, 0
  br i1 %t480, label %L446, label %L447  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L446:
  ; [sparrow-http-hpack.adb:334:16]
  ; CALL Copy_Entry
  ; apply Copy_Entry (procedure)
  %t481 = load i32, ptr %index_s12219
  %t484 = icmp sge i32 %t481, 1
  %t485 = icmp sle i32 %t481, 2147483647
  %t486 = and i1 %t484, %t485
  br i1 %t486, label %L449, label %L448, !prof !1
L448:
  br label %L346  ; bound check
L449:
  %t490 = load i8, ptr %result_s12189
  store i8 %t490, ptr %t489  ; copy-in
  call void @copy_entry_s12207(ptr %__frame_base, i32 %t481, i8 0, ptr %t489)
  %t491 = load i8, ptr %t489  ; copy-out
  %t494 = sext i8 %t491 to i32
  %t495 = icmp sge i32 %t494, 0
  %t496 = icmp sle i32 %t494, 2
  %t497 = and i1 %t495, %t496
  br i1 %t497, label %L451, label %L450, !prof !1
L450:
  br label %L346  ; bound check
L451:
  store i8 %t491, ptr %result_s12189  ; OUT param copy-back
  br label %L445

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:335:13]
L447:
  %t498 = load i32, ptr %position_s12190
  %t500 = load {ptr, ptr}, ptr %block_s12184
  %a.bounds.501 = extractvalue {ptr, ptr} %t500, 1
  %a1.last.addr.502 = getelementptr inbounds i32, ptr %a.bounds.501, i32 1
  %a1.last.503 = load i32, ptr %a1.last.addr.502
  %t504 = icmp sgt i32 %t498, %a1.last.503
  %t505 = zext i1 %t504 to i8
  %t506 = icmp ne i8 %t505, 0
  br i1 %t506, label %L452, label %L453  ; ELSIF cond
L452:
  ; [sparrow-http-hpack.adb:336:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12189  ; assignment
  br label %L445
L453:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:338:16]
  ; CALL Read_String
  ; apply Read_String (procedure)
  %t511 = load i8, ptr %result_s12189
  store i8 %t511, ptr %t510  ; copy-in
  call void @read_string_s12200(ptr %__frame_base, ptr %t510)
  %t512 = load i8, ptr %t510  ; copy-out
  %t515 = sext i8 %t512 to i32
  %t516 = icmp sge i32 %t515, 0
  %t517 = icmp sle i32 %t515, 2
  %t518 = and i1 %t516, %t517
  br i1 %t518, label %L455, label %L454, !prof !1
L454:
  br label %L346  ; bound check
L455:
  store i8 %t512, ptr %result_s12189  ; OUT param copy-back
  br label %L445
  ; -- END IF
L445:
  ; [sparrow-http-hpack.adb:340:13]
  ; IF statement
  ; -- evaluate condition
  %t519 = load i8, ptr %result_s12189
  %t521 = icmp ne i8 %t519, 0
  %t522 = zext i1 %t521 to i8
  %t523 = icmp ne i8 %t522, 0
  br i1 %t523, label %L457, label %L458  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L457:
  ; [sparrow-http-hpack.adb:341:16]
  ; RETURN from Decode
  %ss.mark.held.524 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.524)  ; leaving every secondary stack master
  ret void
L458:
  br label %L456
  ; -- END IF
L456:
  ; [sparrow-http-hpack.adb:343:13]
  ; ASSIGN .Name_Last :=
  %t526 = getelementptr i8, ptr %current_s12221, i64 4  ; field
  %t527 = load i32, ptr %text_last_s12186
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t527, ptr %t526  ; assignment
  ; [sparrow-http-hpack.adb:346:13]
  ; ASSIGN .Value_First :=
  %t529 = getelementptr i8, ptr %current_s12221, i64 8  ; field
  %t530 = load i32, ptr %text_last_s12186
  %t531 = add i32 0, 1
  %t533 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t530, i32 %t531)
  %t534 = extractvalue {i32, i1} %t533, 0
  %t535 = extractvalue {i32, i1} %t533, 1
  br i1 %t535, label %L459, label %L460, !prof !0
L459:
  br label %L346  ; arithmetic overflow
L460:
  %t538 = icmp sge i32 %t534, 1
  %t539 = icmp sle i32 %t534, 2147483647
  %t540 = and i1 %t538, %t539
  br i1 %t540, label %L462, label %L461, !prof !1
L461:
  br label %L346  ; bound check
L462:
  store i32 %t534, ptr %t529  ; assignment
  ; [sparrow-http-hpack.adb:347:13]
  ; IF statement
  ; -- evaluate condition
  %t541 = load i32, ptr %prefix_s12218, !range !7
  %t542 = add i32 0, 128
  %t543 = icmp sge i32 %t541, %t542
  %t544 = zext i1 %t543 to i8
  %t545 = icmp ne i8 %t544, 0
  br i1 %t545, label %L464, label %L465  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L464:
  ; [sparrow-http-hpack.adb:348:16]
  ; CALL Copy_Entry
  ; apply Copy_Entry (procedure)
  %t546 = load i32, ptr %index_s12219
  %t549 = icmp sge i32 %t546, 1
  %t550 = icmp sle i32 %t546, 2147483647
  %t551 = and i1 %t549, %t550
  br i1 %t551, label %L467, label %L466, !prof !1
L466:
  br label %L346  ; bound check
L467:
  %t555 = load i8, ptr %result_s12189
  store i8 %t555, ptr %t554  ; copy-in
  call void @copy_entry_s12207(ptr %__frame_base, i32 %t546, i8 1, ptr %t554)
  %t556 = load i8, ptr %t554  ; copy-out
  %t559 = sext i8 %t556 to i32
  %t560 = icmp sge i32 %t559, 0
  %t561 = icmp sle i32 %t559, 2
  %t562 = and i1 %t560, %t561
  br i1 %t562, label %L469, label %L468, !prof !1
L468:
  br label %L346  ; bound check
L469:
  store i8 %t556, ptr %result_s12189  ; OUT param copy-back
  br label %L463

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:349:13]
L465:
  %t563 = load i32, ptr %position_s12190
  %t565 = load {ptr, ptr}, ptr %block_s12184
  %a.bounds.566 = extractvalue {ptr, ptr} %t565, 1
  %a1.last.addr.567 = getelementptr inbounds i32, ptr %a.bounds.566, i32 1
  %a1.last.568 = load i32, ptr %a1.last.addr.567
  %t569 = icmp sgt i32 %t563, %a1.last.568
  %t570 = zext i1 %t569 to i8
  %t571 = icmp ne i8 %t570, 0
  br i1 %t571, label %L470, label %L471  ; ELSIF cond
L470:
  ; [sparrow-http-hpack.adb:350:16]
  ; ASSIGN Result :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %result_s12189  ; assignment
  br label %L463
L471:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:352:16]
  ; CALL Read_String
  ; apply Read_String (procedure)
  %t576 = load i8, ptr %result_s12189
  store i8 %t576, ptr %t575  ; copy-in
  call void @read_string_s12200(ptr %__frame_base, ptr %t575)
  %t577 = load i8, ptr %t575  ; copy-out
  %t580 = sext i8 %t577 to i32
  %t581 = icmp sge i32 %t580, 0
  %t582 = icmp sle i32 %t580, 2
  %t583 = and i1 %t581, %t582
  br i1 %t583, label %L473, label %L472, !prof !1
L472:
  br label %L346  ; bound check
L473:
  store i8 %t577, ptr %result_s12189  ; OUT param copy-back
  br label %L463
  ; -- END IF
L463:
  ; [sparrow-http-hpack.adb:354:13]
  ; IF statement
  ; -- evaluate condition
  %t584 = load i8, ptr %result_s12189
  %t586 = icmp ne i8 %t584, 0
  %t587 = zext i1 %t586 to i8
  %t588 = icmp ne i8 %t587, 0
  br i1 %t588, label %L475, label %L476  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L475:
  ; [sparrow-http-hpack.adb:355:16]
  ; RETURN from Decode
  %ss.mark.held.589 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.589)  ; leaving every secondary stack master
  ret void
L476:
  br label %L474
  ; -- END IF
L474:
  ; [sparrow-http-hpack.adb:357:13]
  ; ASSIGN .Value_Last :=
  %t591 = getelementptr i8, ptr %current_s12221, i64 12  ; field
  %t592 = load i32, ptr %text_last_s12186
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t592, ptr %t591  ; assignment
  ; [sparrow-http-hpack.adb:359:13]
  ; ASSIGN Count :=
  %t593 = load i32, ptr %count_s12188, !range !7
  %t594 = add i32 0, 1
  %t596 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t593, i32 %t594)
  %t597 = extractvalue {i32, i1} %t596, 0
  %t598 = extractvalue {i32, i1} %t596, 1
  br i1 %t598, label %L477, label %L478, !prof !0
L477:
  br label %L346  ; arithmetic overflow
L478:
  %t602 = icmp sge i32 %t597, 0
  %t603 = icmp sle i32 %t597, 2147483647
  %t604 = and i1 %t602, %t603
  br i1 %t604, label %L480, label %L479, !prof !1
L479:
  br label %L346  ; bound check
L480:
  store i32 %t597, ptr %count_s12188  ; assignment
  ; [sparrow-http-hpack.adb:360:13]
  ; ASSIGN indexed/slice :=
  %t605 = load {ptr, ptr}, ptr %fields_s12187
  %a.data.606 = extractvalue {ptr, ptr} %t605, 0
  %a.bounds.607 = extractvalue {ptr, ptr} %t605, 1
  %a1.first.addr.608 = getelementptr inbounds i32, ptr %a.bounds.607, i32 0
  %a1.first.609 = load i32, ptr %a1.first.addr.608
  %a1.last.addr.610 = getelementptr inbounds i32, ptr %a.bounds.607, i32 1
  %a1.last.611 = load i32, ptr %a1.last.addr.610
  %t612 = load i32, ptr %count_s12188, !range !7
  %a.last.613 = sext i32 %t612 to i64
  %t614 = sext i32 %a1.first.609 to i64
  %t615 = sext i32 %a1.last.611 to i64
  %index.offset.616 = sub i64 %a.last.613, %t614  ; index - first
  %t617 = sub i64 %t615, %t614
  %t618 = add i64 %t617, 1
  %t619 = icmp slt i64 %t618, 1
  %index.room.620 = select i1 %t619, i64 0, i64 %t618  ; the elements
  %index.outside.621 = icmp uge i64 %index.offset.616, %index.room.620
  br i1 %index.outside.621, label %L481, label %L482, !prof !0
L481:
  br label %L346  ; index check failed
L482:
  %t622 = sext i32 %t612 to i64
  %t623 = sext i32 %a1.first.609 to i64
  %elt.offset.624 = sub nsw i64 %t622, %t623  ; index - A'FIRST
  %a.elt.addr.625 = getelementptr inbounds [16 x i8], ptr %a.data.606, i64 %elt.offset.624  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.625, ptr %current_s12221, i64 16, i1 false)
  ; [sparrow-http-hpack.adb:361:13]
  ; IF statement
  ; -- evaluate condition
  %t628 = load i32, ptr %prefix_s12218, !range !7
  %t629 = add i32 0, 64
  %t630 = add i32 0, 127
  %t631 = icmp sge i32 %t628, %t629
  %t632 = icmp sle i32 %t628, %t630
  %t633 = and i1 %t631, %t632
  %t634 = zext i1 %t633 to i8
  %t635 = icmp ne i8 %t634, 0
  br i1 %t635, label %L484, label %L485  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L484:
  ; [sparrow-http-hpack.adb:362:16]
  ; CALL Insert
  ; apply Insert (procedure)
  ; apply Text (symbol)
  %t637 = load {ptr, ptr}, ptr %text_s12185
  %a.data.638 = extractvalue {ptr, ptr} %t637, 0
  %a.bounds.639 = extractvalue {ptr, ptr} %t637, 1
  %a1.first.addr.640 = getelementptr inbounds i32, ptr %a.bounds.639, i32 0
  %a1.first.641 = load i32, ptr %a1.first.addr.640
  %a1.last.addr.642 = getelementptr inbounds i32, ptr %a.bounds.639, i32 1
  %a1.last.643 = load i32, ptr %a1.last.addr.642
  %t645 = getelementptr i8, ptr %current_s12221, i64 0  ; field
  %t646 = load i32, ptr %t645  ; .Name_First
  %t648 = getelementptr i8, ptr %current_s12221, i64 4  ; field
  %t649 = load i32, ptr %t648  ; .Name_Last
  %t650 = icmp slt i32 %t646, %a1.first.641
  %t651 = icmp sgt i32 %t646, %a1.last.643
  %t652 = or i1 %t650, %t651
  %t653 = icmp slt i32 %t649, %a1.first.641
  %t654 = or i1 %t652, %t653
  %t655 = icmp sgt i32 %t649, %a1.last.643
  %t656 = or i1 %t654, %t655
  %t657 = icmp sle i32 %t646, %t649
  %t658 = and i1 %t656, %t657
  br i1 %t658, label %L486, label %L487, !prof !0
L486:
  br label %L346  ; slice bound outside array
L487:
  %t659 = sub i32 %t646, %a1.first.641
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.638, i32 %t659  ; &A (slice'FIRST)
  %a1.first.addr.662 = getelementptr inbounds i32, ptr %a.bounds.slot.661, i32 0
  store i32 %t646, ptr %a1.first.addr.662
  %a1.last.addr.663 = getelementptr inbounds i32, ptr %a.bounds.slot.661, i32 1
  store i32 %t649, ptr %a1.last.addr.663
  %fat.data.664 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.665 = insertvalue {ptr, ptr} %fat.data.664, ptr %a.bounds.slot.661, 1
  ; apply Text (symbol)
  %t666 = load {ptr, ptr}, ptr %text_s12185
  %a.data.667 = extractvalue {ptr, ptr} %t666, 0
  %a.bounds.668 = extractvalue {ptr, ptr} %t666, 1
  %a1.first.addr.669 = getelementptr inbounds i32, ptr %a.bounds.668, i32 0
  %a1.first.670 = load i32, ptr %a1.first.addr.669
  %a1.last.addr.671 = getelementptr inbounds i32, ptr %a.bounds.668, i32 1
  %a1.last.672 = load i32, ptr %a1.last.addr.671
  %t674 = getelementptr i8, ptr %current_s12221, i64 8  ; field
  %t675 = load i32, ptr %t674  ; .Value_First
  %t677 = getelementptr i8, ptr %current_s12221, i64 12  ; field
  %t678 = load i32, ptr %t677  ; .Value_Last
  %t679 = icmp slt i32 %t675, %a1.first.670
  %t680 = icmp sgt i32 %t675, %a1.last.672
  %t681 = or i1 %t679, %t680
  %t682 = icmp slt i32 %t678, %a1.first.670
  %t683 = or i1 %t681, %t682
  %t684 = icmp sgt i32 %t678, %a1.last.672
  %t685 = or i1 %t683, %t684
  %t686 = icmp sle i32 %t675, %t678
  %t687 = and i1 %t685, %t686
  br i1 %t687, label %L488, label %L489, !prof !0
L488:
  br label %L346  ; slice bound outside array
L489:
  %t688 = sub i32 %t675, %a1.first.670
  %slice.data.689 = getelementptr inbounds [1 x i8], ptr %a.data.667, i32 %t688  ; &A (slice'FIRST)
  %a1.first.addr.691 = getelementptr inbounds i32, ptr %a.bounds.slot.690, i32 0
  store i32 %t675, ptr %a1.first.addr.691
  %a1.last.addr.692 = getelementptr inbounds i32, ptr %a.bounds.slot.690, i32 1
  store i32 %t678, ptr %a1.last.addr.692
  %fat.data.693 = insertvalue {ptr, ptr} undef, ptr %slice.data.689, 0
  %fat.694 = insertvalue {ptr, ptr} %fat.data.693, ptr %a.bounds.slot.690, 1
  call void @sparrow__http__hpack__insert_s3912082117(ptr %this_s12183, {ptr, ptr} %fat.665, {ptr, ptr} %fat.694)
  br label %L483
L485:
  br label %L483
  ; -- END IF
L483:
  br label %L389
  ; -- END IF
L389:
  ; -- back to loop header
  br label %L382
  ; -- END LOOP (L384)
L384:
  %ss.mark.held.695 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.695)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Copy_Entry (nested)
  ; [sparrow-http-hpack.adb:255:7]
; ============================================================
define internal void @copy_entry_s12207(ptr %__parent_frame, i32 %p0, i8 %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %index_s12208 = alloca i32
  %value_part_s12209 = alloca i8
  %item_s12211 = alloca [16 x i8], align 8  ; record type
  %first_s12212 = alloca i32
  %last_s12213 = alloca i32
  %item_s12214 = alloca [10 x i8], align 8  ; record type
  %t233 = alloca i80, align 8  ; the result came back as a value
  %start_s12215 = alloca i16
  %length_s12216 = alloca i32
  %offset_s12217 = alloca i32  ; loop parameter
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.this_s12183 = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 5408
  %__frame.text_s12185 = load ptr, ptr %t6
  %t7 = getelementptr i8, ptr %__parent_frame, i64 5424
  %__frame.text_last_s12186 = load ptr, ptr %t7
  store i32 %p0, ptr %index_s12208
  store i8 %p1, ptr %value_part_s12209
  %status_s12210 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-hpack.adb:258:10]
  ; IF statement
  ; -- evaluate condition
  %t8 = load i32, ptr %index_s12208, !range !9
  %t10 = icmp sle i32 %t8, 61
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L493, label %L494  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L493:
  ; [sparrow-http-hpack.adb:259:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-hpack.adb:260:16]
  ; CONST Item : ptr
  ; apply Static_Entries (symbol)
  ; apply Static_Index (type conversion)
  %t15 = load i32, ptr %index_s12208, !range !9
  %t18 = icmp sge i32 %t15, 1
  %t19 = icmp sle i32 %t15, 61
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L496, label %L495, !prof !1
L495:
  br label %L497
L497:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L496:
  %t22 = trunc i32 %t15 to i8
  %t23 = sext i8 %t22 to i32
  %t24 = zext i32 %t23 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr @sparrow__http__hpack_tables__static_entries, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12211, ptr %a.elt.addr, i64 16, i1 false)
  ; [sparrow-http-hpack.adb:261:16]
  ; CONST First : i32
  ; [sparrow-http-hpack.adb:261:45]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t28 = load i8, ptr %value_part_s12209, !range !13
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L499, label %L500  ; IF expression condition
L499:
  %t31 = getelementptr i8, ptr %item_s12211, i64 8  ; field
  %t32 = load i32, ptr %t31  ; .Value_First
  br label %L501
L501:
  br label %L498
L500:
  %t34 = getelementptr i8, ptr %item_s12211, i64 0  ; field
  %t35 = load i32, ptr %t34  ; .Name_First
  br label %L502
L502:
  br label %L498
L498:
  %t36 = phi i32 [ %t32, %L501 ], [ %t35, %L502 ]
  store i32 %t36, ptr %first_s12212
  ; [sparrow-http-hpack.adb:262:16]
  ; CONST Last : i32
  ; [sparrow-http-hpack.adb:262:45]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t37 = load i8, ptr %value_part_s12209, !range !13
  %t38 = icmp ne i8 %t37, 0
  br i1 %t38, label %L504, label %L505  ; IF expression condition
L504:
  %t40 = getelementptr i8, ptr %item_s12211, i64 12  ; field
  %t41 = load i32, ptr %t40  ; .Value_Last
  br label %L506
L506:
  br label %L503
L505:
  %t43 = getelementptr i8, ptr %item_s12211, i64 4  ; field
  %t44 = load i32, ptr %t43  ; .Name_Last
  br label %L507
L507:
  br label %L503
L503:
  %t45 = phi i32 [ %t41, %L506 ], [ %t44, %L507 ]
  store i32 %t45, ptr %last_s12213
  ; [sparrow-http-hpack.adb:264:16]
  ; IF statement
  ; -- evaluate condition
  %t46 = load i32, ptr %last_s12213, !range !7
  %t47 = load i32, ptr %first_s12212, !range !7
  %t48 = icmp slt i32 %t46, %t47
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L509, label %L510  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L509:
  ; [sparrow-http-hpack.adb:265:19]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %status_s12210  ; assignment
  br label %L508

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:266:16]
L510:
  %t53 = load i32, ptr %first_s12212, !range !7
  %t54 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.bounds = extractvalue {ptr, ptr} %t54, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t60 = icmp sge i32 %t53, %a1.first
  %t61 = icmp sle i32 %t53, %a1.last
  %t62 = and i1 %t60, %t61
  %t63 = xor i1 %t62, 1
  %t64 = zext i1 %t63 to i8
  %t65 = icmp ne i8 %t64, 0
  br label %Lorelse_check513
Lorelse_check513:
  br i1 %t65, label %Lorelse_done512, label %Lorelse_right511
Lorelse_right511:
  %t66 = load i32, ptr %last_s12213, !range !7
  %t67 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.bounds.68 = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 0
  %a1.first.70 = load i32, ptr %a1.first.addr.69
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.72 = load i32, ptr %a1.last.addr.71
  %t73 = icmp sge i32 %t66, %a1.first.70
  %t74 = icmp sle i32 %t66, %a1.last.72
  %t75 = and i1 %t73, %t74
  %t76 = xor i1 %t75, 1
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br label %Lorelse_merge514
Lorelse_merge514:
  br label %Lorelse_done512
Lorelse_done512:
  %t79 = phi i1 [ true, %Lorelse_check513 ], [ %t78, %Lorelse_merge514 ]
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L515, label %L516  ; ELSIF cond
L515:
  ; [sparrow-http-hpack.adb:267:19]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %status_s12210  ; assignment
  br label %L508

  ; -- ELSIF #2
  ; [sparrow-http-hpack.adb:268:16]
L516:
  %t84 = load i32, ptr %last_s12213, !range !7
  %t85 = load i32, ptr %first_s12212, !range !7
  %t87 = sub nsw i32 %t84, %t85  ; wrapping here is erroneous or impossible
  %t88 = add i32 0, 1
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t87, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L517, label %L518, !prof !0
L517:
  br label %L497  ; arithmetic overflow
L518:
  %t94 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.bounds.95 = extractvalue {ptr, ptr} %t94, 1
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.95, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = load i32, ptr %__frame.text_last_s12186
  %t100 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.97, i32 %t98)
  %t101 = extractvalue {i32, i1} %t100, 0
  %t102 = extractvalue {i32, i1} %t100, 1
  br i1 %t102, label %L519, label %L520, !prof !0
L519:
  br label %L497  ; arithmetic overflow
L520:
  %t103 = icmp sgt i32 %t91, %t101
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L521, label %L522  ; ELSIF cond
L521:
  ; [sparrow-http-hpack.adb:269:19]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %status_s12210  ; assignment
  br label %L508
L522:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:271:19]
  ; ASSIGN indexed/slice :=
  %t108 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.data = extractvalue {ptr, ptr} %t108, 0
  %a.bounds.110 = extractvalue {ptr, ptr} %t108, 1
  %a1.first.addr.111 = getelementptr inbounds i32, ptr %a.bounds.110, i32 0
  %a1.first.112 = load i32, ptr %a1.first.addr.111
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.110, i32 1
  %a1.last.114 = load i32, ptr %a1.last.addr.113
  %t115 = load i32, ptr %__frame.text_last_s12186
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t115, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L523, label %L524, !prof !0
L523:
  br label %L497  ; arithmetic overflow
L524:
  %t121 = load i32, ptr %__frame.text_last_s12186
  %t122 = load i32, ptr %last_s12213, !range !7
  %t123 = load i32, ptr %first_s12212, !range !7
  %t125 = sub nsw i32 %t122, %t123  ; wrapping here is erroneous or impossible
  %t126 = add i32 0, 1
  %t128 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t125, i32 %t126)
  %t129 = extractvalue {i32, i1} %t128, 0
  %t130 = extractvalue {i32, i1} %t128, 1
  br i1 %t130, label %L525, label %L526, !prof !0
L525:
  br label %L497  ; arithmetic overflow
L526:
  %t132 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t121, i32 %t129)
  %t133 = extractvalue {i32, i1} %t132, 0
  %t134 = extractvalue {i32, i1} %t132, 1
  br i1 %t134, label %L527, label %L528, !prof !0
L527:
  br label %L497  ; arithmetic overflow
L528:
  %t135 = sext i32 %t119 to i64
  %t136 = sext i32 %t133 to i64
  %t137 = sext i32 %a1.first.112 to i64
  %t138 = sext i32 %a1.last.114 to i64
  %t139 = icmp slt i64 %t135, %t137
  %t140 = icmp sgt i64 %t135, %t138
  %t141 = or i1 %t139, %t140
  %t142 = icmp slt i64 %t136, %t137
  %t143 = or i1 %t141, %t142
  %t144 = icmp sgt i64 %t136, %t138
  %t145 = or i1 %t143, %t144
  %t146 = icmp sle i64 %t135, %t136
  %t147 = and i1 %t145, %t146
  br i1 %t147, label %L529, label %L530, !prof !0
L529:
  br label %L497  ; slice bound outside array
L530:
  %t148 = sub i64 %t135, %t137  ; slice start - array low
  %t149 = sext i64 %t135 to i128
  %t150 = sext i64 %t136 to i128
  %t151 = sub i128 %t150, %t149
  %t152 = add i128 %t151, 1
  %t153 = icmp sgt i128 %t149, %t150
  %t154 = select i1 %t153, i128 0, i128 %t152
  %t155 = trunc i128 %t154 to i64
  %t156 = load {ptr, ptr}, ptr @sparrow__http__hpack_tables__static_text
  %a.data.157 = extractvalue {ptr, ptr} %t156, 0
  %a.bounds.158 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = load i32, ptr %first_s12212, !range !7
  %t164 = load i32, ptr %last_s12213, !range !7
  %t165 = sext i32 %t163 to i64
  %t166 = sext i32 %t164 to i64
  %t167 = sext i32 %a1.first.160 to i64
  %t168 = sext i32 %a1.last.162 to i64
  %t169 = icmp slt i64 %t165, %t167
  %t170 = icmp sgt i64 %t165, %t168
  %t171 = or i1 %t169, %t170
  %t172 = icmp slt i64 %t166, %t167
  %t173 = or i1 %t171, %t172
  %t174 = icmp sgt i64 %t166, %t168
  %t175 = or i1 %t173, %t174
  %t176 = icmp sle i64 %t165, %t166
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L531, label %L532, !prof !0
L531:
  br label %L497  ; slice bound outside array
L532:
  %t178 = sub i64 %t165, %t167  ; slice start - array low
  %t179 = sext i64 %t165 to i128
  %t180 = sext i64 %t166 to i128
  %t181 = sub i128 %t180, %t179
  %t182 = add i128 %t181, 1
  %t183 = icmp sgt i128 %t179, %t180
  %t184 = select i1 %t183, i128 0, i128 %t182
  %t185 = trunc i128 %t184 to i64
  %t186 = icmp ne i64 %t185, %t155
  br i1 %t186, label %L533, label %L534, !prof !0
L533:
  br label %L497  ; length check failed
L534:
  %a.elt.addr.187 = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t148  ; &A (component)
  %a.elt.addr.188 = getelementptr inbounds [1 x i8], ptr %a.data.157, i64 %t178  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.187, ptr %a.elt.addr.188, i64 %t155, i1 false)
  ; [sparrow-http-hpack.adb:272:19]
  ; ASSIGN Text_Last :=
  %t189 = load i32, ptr %__frame.text_last_s12186
  %t190 = load i32, ptr %last_s12213, !range !7
  %t191 = load i32, ptr %first_s12212, !range !7
  %t193 = sub nsw i32 %t190, %t191  ; wrapping here is erroneous or impossible
  %t194 = add i32 0, 1
  %t196 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t193, i32 %t194)
  %t197 = extractvalue {i32, i1} %t196, 0
  %t198 = extractvalue {i32, i1} %t196, 1
  br i1 %t198, label %L535, label %L536, !prof !0
L535:
  br label %L497  ; arithmetic overflow
L536:
  %t200 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t189, i32 %t197)
  %t201 = extractvalue {i32, i1} %t200, 0
  %t202 = extractvalue {i32, i1} %t200, 1
  br i1 %t202, label %L537, label %L538, !prof !0
L537:
  br label %L497  ; arithmetic overflow
L538:
  %t206 = icmp sge i32 %t201, 0
  %t207 = icmp sle i32 %t201, 2147483647
  %t208 = and i1 %t206, %t207
  br i1 %t208, label %L540, label %L539, !prof !1
L539:
  br label %L497  ; bound check
L540:
  store i32 %t201, ptr %__frame.text_last_s12186  ; assignment
  ; [sparrow-http-hpack.adb:273:19]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %status_s12210  ; assignment
  br label %L508
  ; -- END IF
L508:
  br label %L492

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:276:10]
L494:
  %t211 = load i32, ptr %index_s12208, !range !9
  %t214 = sub nsw i32 %t211, 61  ; wrapping here is erroneous or impossible
  %t216 = getelementptr i8, ptr %__frame.this_s12183, i64 5379  ; field
  %t217 = load i32, ptr %t216  ; .Count
  %t218 = icmp sgt i32 %t214, %t217
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L541, label %L542  ; ELSIF cond
L541:
  ; [sparrow-http-hpack.adb:277:13]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %status_s12210  ; assignment
  br label %L492
L542:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:279:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-hpack.adb:280:16]
  ; CONST Item : ptr
  ; apply Entry_At (function)
  %t225 = load i32, ptr %index_s12208, !range !9
  %t228 = sub nsw i32 %t225, 61  ; wrapping here is erroneous or impossible
  %t229 = add i32 0, 1
  %t231 = sub nsw i32 %t228, %t229  ; wrapping here is erroneous or impossible
  %t232 = call i80 @sparrow__http__hpack__entry_at_s2773588981(ptr %__frame.this_s12183, i32 %t231)
  store i80 %t232, ptr %t233, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12214, ptr %t233, i64 10, i1 false)
  ; [sparrow-http-hpack.adb:281:16]
  ; CONST Start : i16
  ; [sparrow-http-hpack.adb:282:19]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t235 = load i8, ptr %value_part_s12209, !range !13
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L544, label %L545  ; IF expression condition
L544:
  %t238 = getelementptr i8, ptr %item_s12214, i64 0  ; field
  %t239 = load i16, ptr %t238  ; .Start
  %t242 = getelementptr i8, ptr %item_s12214, i64 2  ; field
  %t243 = load i32, ptr %t242  ; .Name_Length
  %t244 = sext i32 %t243 to i128
  %t245 = and i128 %t244, 4095  ; 'MOD of a power of two
  %t246 = trunc i128 %t245 to i16
  %t248 = add i16 %t239, %t246
  %t249 = and i16 %t248, 4095  ; wrap at the modulus
  br label %L546
L546:
  br label %L543
L545:
  %t251 = getelementptr i8, ptr %item_s12214, i64 0  ; field
  %t252 = load i16, ptr %t251  ; .Start
  br label %L547
L547:
  br label %L543
L543:
  %t253 = phi i16 [ %t249, %L546 ], [ %t252, %L547 ]
  store i16 %t253, ptr %start_s12215
  ; [sparrow-http-hpack.adb:283:16]
  ; CONST Length : i32
  ; [sparrow-http-hpack.adb:283:49]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t254 = load i8, ptr %value_part_s12209, !range !13
  %t255 = icmp ne i8 %t254, 0
  br i1 %t255, label %L549, label %L550  ; IF expression condition
L549:
  %t257 = getelementptr i8, ptr %item_s12214, i64 6  ; field
  %t258 = load i32, ptr %t257  ; .Value_Length
  br label %L551
L551:
  br label %L548
L550:
  %t260 = getelementptr i8, ptr %item_s12214, i64 2  ; field
  %t261 = load i32, ptr %t260  ; .Name_Length
  br label %L552
L552:
  br label %L548
L548:
  %t262 = phi i32 [ %t258, %L551 ], [ %t261, %L552 ]
  store i32 %t262, ptr %length_s12216
  ; [sparrow-http-hpack.adb:285:16]
  ; IF statement
  ; -- evaluate condition
  %t263 = load i32, ptr %length_s12216, !range !8
  %t265 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.bounds.266 = extractvalue {ptr, ptr} %t265, 1
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.266, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %t269 = load i32, ptr %__frame.text_last_s12186
  %t271 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.268, i32 %t269)
  %t272 = extractvalue {i32, i1} %t271, 0
  %t273 = extractvalue {i32, i1} %t271, 1
  br i1 %t273, label %L554, label %L555, !prof !0
L554:
  br label %L497  ; arithmetic overflow
L555:
  %t274 = icmp sgt i32 %t263, %t272
  %t275 = zext i1 %t274 to i8
  %t276 = icmp ne i8 %t275, 0
  br i1 %t276, label %L556, label %L557  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L556:
  ; [sparrow-http-hpack.adb:286:19]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %status_s12210  ; assignment
  ; [sparrow-http-hpack.adb:287:19]
  ; RETURN from Copy_Entry
  ret void
L557:
  br label %L553
  ; -- END IF
L553:
  ; [sparrow-http-hpack.adb:289:16]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t279 = add i32 0, 0
  %t280 = load i32, ptr %length_s12216, !range !8
  %t281 = add i32 0, 1
  %t283 = sub nsw i32 %t280, %t281  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t279, %t283
  br i1 %Offset.range.null, label %L561, label %L558, !prof !5  ; -> loop.exit / loop.init
L558:
  store i32 %t279, ptr %offset_s12217
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L559
L559:
  %t286 = load i32, ptr %offset_s12217
  ; [sparrow-http-hpack.adb:290:19]
  ; ASSIGN Text_Last :=
  %t287 = load i32, ptr %__frame.text_last_s12186
  %t288 = add i32 0, 1
  %t290 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t287, i32 %t288)
  %t291 = extractvalue {i32, i1} %t290, 0
  %t292 = extractvalue {i32, i1} %t290, 1
  br i1 %t292, label %L562, label %L563, !prof !0
L562:
  br label %L497  ; arithmetic overflow
L563:
  %t296 = icmp sge i32 %t291, 0
  %t297 = icmp sle i32 %t291, 2147483647
  %t298 = and i1 %t296, %t297
  br i1 %t298, label %L565, label %L564, !prof !1
L564:
  br label %L497  ; bound check
L565:
  store i32 %t291, ptr %__frame.text_last_s12186  ; assignment
  ; [sparrow-http-hpack.adb:291:19]
  ; ASSIGN indexed/slice :=
  %t299 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.data.300 = extractvalue {ptr, ptr} %t299, 0
  %a.bounds.301 = extractvalue {ptr, ptr} %t299, 1
  %a1.first.addr.302 = getelementptr inbounds i32, ptr %a.bounds.301, i32 0
  %a1.first.303 = load i32, ptr %a1.first.addr.302
  %a1.last.addr.304 = getelementptr inbounds i32, ptr %a.bounds.301, i32 1
  %a1.last.305 = load i32, ptr %a1.last.addr.304
  %t306 = load i32, ptr %__frame.text_last_s12186
  %a.last = sext i32 %t306 to i64
  %t308 = sext i32 %a1.first.303 to i64
  %t309 = sext i32 %a1.last.305 to i64
  %index.offset = sub i64 %a.last, %t308  ; index - first
  %t311 = sub i64 %t309, %t308
  %t312 = add i64 %t311, 1
  %t313 = icmp slt i64 %t312, 1
  %index.room = select i1 %t313, i64 0, i64 %t312  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L566, label %L567, !prof !0
L566:
  br label %L497  ; index check failed
L567:
  %t316 = sext i32 %t306 to i64
  %t317 = sext i32 %a1.first.303 to i64
  %elt.offset.318 = sub nsw i64 %t316, %t317  ; index - A'FIRST
  %a.elt.addr.319 = getelementptr inbounds i8, ptr %a.data.300, i64 %elt.offset.318  ; &A (I)
  %t321 = getelementptr i8, ptr %__frame.this_s12183, i64 0  ; field
  %t322 = load i16, ptr %start_s12215, !range !14
  %t324 = load i32, ptr %offset_s12217, !range !8
  %t325 = sext i32 %t324 to i128
  %t326 = and i128 %t325, 4095  ; 'MOD of a power of two
  %t327 = trunc i128 %t326 to i16
  %t329 = add i16 %t322, %t327
  %t330 = and i16 %t329, 4095  ; wrap at the modulus
  %t331 = zext i16 %t330 to i32
  %index.below.first = icmp slt i32 %t331, 0
  %index.above.last = icmp sgt i32 %t331, 4095
  %t334 = or i1 %index.below.first, %index.above.last
  br i1 %t334, label %L568, label %L569, !prof !0
L568:
  br label %L497  ; index check failed
L569:
  %t335 = zext i32 %t331 to i64
  %a.elt.addr.336 = getelementptr inbounds i8, ptr %t321, i64 %t335  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.336  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %a.elt.addr.319  ; assignment
  br label %L560
L560:
  %Offset.at.last = icmp eq i32 %t286, %t283
  br i1 %Offset.at.last, label %L561, label %L570  ; -> loop.exit / loop.inc
L570:
  %t339 = add nsw i32 %t286, 1
  store i32 %t339, ptr %offset_s12217
  br label %L559
L561:
  ; [sparrow-http-hpack.adb:293:16]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %status_s12210  ; assignment
  br label %L492
  ; -- END IF
L492:
  ret void
}


; ============================================================
; PROCEDURE Read_String (nested)
  ; [sparrow-http-hpack.adb:226:7]
; ============================================================
define internal void @read_string_s12200(ptr %__parent_frame, ptr nonnull noalias nocapture dereferenceable(1) %p0) {
entry:
  %huffman_s12202 = alloca i8, align 4
  %length_s12203 = alloca i32
  %valid_s12204 = alloca i8, align 4
  %t42 = alloca i32  ; copy-in/copy-out temp
  %t45 = alloca i8  ; copy-in/copy-out temp
  %first_s12205 = alloca i32
  %last_s12206 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t147 = alloca i32  ; copy-in/copy-out temp
  %t150 = alloca i8  ; copy-in/copy-out temp
  %__frame.block_s12184 = getelementptr i8, ptr %__parent_frame, i64 5392
  %t5 = getelementptr i8, ptr %__parent_frame, i64 5408
  %__frame.text_s12185 = load ptr, ptr %t5
  %t6 = getelementptr i8, ptr %__parent_frame, i64 5424
  %__frame.text_last_s12186 = load ptr, ptr %t6
  %__frame.position_s12190 = getelementptr i8, ptr %__parent_frame, i64 5432
  %status_s12201 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-hpack.adb:228:10]
  ; CONST Huffman : i8
  ; apply Block (symbol)
  %t8 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.data = extractvalue {ptr, ptr} %t8, 0
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = load i32, ptr %__frame.position_s12190
  %a.last = sext i32 %t15 to i64
  %t17 = sext i32 %a1.first to i64
  %t18 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t17  ; index - first
  %t20 = sub i64 %t18, %t17
  %t21 = add i64 %t20, 1
  %t22 = icmp slt i64 %t21, 1
  %index.room = select i1 %t22, i64 0, i64 %t21  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L573, label %L574, !prof !0
L573:
  br label %L575
L575:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; index check failed
  unreachable
L574:
  %t26 = sext i32 %t15 to i64
  %t27 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t26, %t27  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t31 = zext i8 %a.elt to i32
  %t32 = add i32 0, 128
  %t33 = icmp sge i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t34, ptr %huffman_s12202
  ; [sparrow-http-hpack.adb:229:10]
  ; VAR Length : i32
  ; [sparrow-http-hpack.adb:230:10]
  ; VAR Valid : i8
  ; [sparrow-http-hpack.adb:232:10]
  ; CALL Read_Integer
  ; apply Read_Integer (procedure)
  %t35 = add i32 0, 7
  %t38 = icmp sge i32 %t35, 1
  %t39 = icmp sle i32 %t35, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L577, label %L576, !prof !1
L576:
  br label %L575  ; bound check
L577:
  %t43 = load i32, ptr %length_s12203
  store i32 %t43, ptr %t42  ; copy-in
  %t46 = load i8, ptr %valid_s12204
  store i8 %t46, ptr %t45  ; copy-in
  call void @read_integer_s12192(ptr %__parent_frame, i32 %t35, ptr %t42, ptr %t45)
  %t47 = load i32, ptr %t42  ; copy-out
  %t50 = icmp sge i32 %t47, 0
  %t51 = icmp sle i32 %t47, 2147483647
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L579, label %L578, !prof !1
L578:
  br label %L575  ; bound check
L579:
  store i32 %t47, ptr %length_s12203  ; OUT param copy-back
  %t53 = load i8, ptr %t45  ; copy-out
  %t56 = sext i8 %t53 to i32
  %t57 = icmp sge i32 %t56, 0
  %t58 = icmp sle i32 %t56, 1
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L581, label %L580, !prof !1
L580:
  br label %L575  ; bound check
L581:
  store i8 %t53, ptr %valid_s12204  ; OUT param copy-back
  ; [sparrow-http-hpack.adb:233:10]
  ; IF statement
  ; -- evaluate condition
  %t60 = load i8, ptr %valid_s12204
  %t62 = icmp ne i8 %t60, 0
  %t63 = xor i1 %t62, 1
  %t61 = zext i1 %t63 to i8
  %t64 = icmp ne i8 %t61, 0
  br label %Lorelse_check585
Lorelse_check585:
  br i1 %t64, label %Lorelse_done584, label %Lorelse_right583
Lorelse_right583:
  %t65 = load i32, ptr %length_s12203
  %t67 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.bounds.68 = extractvalue {ptr, ptr} %t67, 1
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.68, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L586, label %L587, !prof !0
L586:
  br label %L575  ; arithmetic overflow
L587:
  %t76 = load i32, ptr %__frame.position_s12190
  %t78 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t74, i32 %t76)
  %t79 = extractvalue {i32, i1} %t78, 0
  %t80 = extractvalue {i32, i1} %t78, 1
  br i1 %t80, label %L588, label %L589, !prof !0
L588:
  br label %L575  ; arithmetic overflow
L589:
  %t81 = icmp sgt i32 %t65, %t79
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br label %Lorelse_merge590
Lorelse_merge590:
  br label %Lorelse_done584
Lorelse_done584:
  %t84 = phi i1 [ true, %Lorelse_check585 ], [ %t83, %Lorelse_merge590 ]
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L591, label %L592  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L591:
  ; [sparrow-http-hpack.adb:234:13]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 1, ptr %status_s12201  ; assignment
  ; [sparrow-http-hpack.adb:235:13]
  ; RETURN from Read_String
  ret void
L592:
  br label %L582
  ; -- END IF
L582:
  ; [sparrow-http-hpack.adb:237:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-hpack.adb:238:13]
  ; CONST First : i32
  %t89 = load i32, ptr %__frame.position_s12190
  %t92 = icmp sge i32 %t89, 1
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L594, label %L593, !prof !1
L593:
  br label %L575  ; bound check
L594:
  store i32 %t89, ptr %first_s12205
  ; [sparrow-http-hpack.adb:239:13]
  ; CONST Last : i32
  %t95 = load i32, ptr %__frame.position_s12190
  %t96 = load i32, ptr %length_s12203
  %t98 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t95, i32 %t96)
  %t99 = extractvalue {i32, i1} %t98, 0
  %t100 = extractvalue {i32, i1} %t98, 1
  br i1 %t100, label %L595, label %L596, !prof !0
L595:
  br label %L575  ; arithmetic overflow
L596:
  %t101 = add i32 0, 1
  %t103 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t99, i32 %t101)
  %t104 = extractvalue {i32, i1} %t103, 0
  %t105 = extractvalue {i32, i1} %t103, 1
  br i1 %t105, label %L597, label %L598, !prof !0
L597:
  br label %L575  ; arithmetic overflow
L598:
  store i32 %t104, ptr %last_s12206
  ; [sparrow-http-hpack.adb:241:13]
  ; ASSIGN Position :=
  %t106 = load i32, ptr %__frame.position_s12190
  %t107 = load i32, ptr %length_s12203
  %t109 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t106, i32 %t107)
  %t110 = extractvalue {i32, i1} %t109, 0
  %t111 = extractvalue {i32, i1} %t109, 1
  br i1 %t111, label %L599, label %L600, !prof !0
L599:
  br label %L575  ; arithmetic overflow
L600:
  %t115 = icmp sge i32 %t110, 0
  %t116 = icmp sle i32 %t110, 2147483647
  %t117 = and i1 %t115, %t116
  br i1 %t117, label %L602, label %L601, !prof !1
L601:
  br label %L575  ; bound check
L602:
  store i32 %t110, ptr %__frame.position_s12190  ; assignment
  ; [sparrow-http-hpack.adb:242:13]
  ; IF statement
  ; -- evaluate condition
  %t118 = load i8, ptr %huffman_s12202, !range !13
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L604, label %L605  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L604:
  ; [sparrow-http-hpack.adb:243:16]
  ; CALL Decode_Huffman
  ; apply Decode_Huffman (procedure)
  ; apply Block (symbol)
  %t120 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.data.121 = extractvalue {ptr, ptr} %t120, 0
  %a.bounds.122 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.123 = getelementptr inbounds i32, ptr %a.bounds.122, i32 0
  %a1.first.124 = load i32, ptr %a1.first.addr.123
  %a1.last.addr.125 = getelementptr inbounds i32, ptr %a.bounds.122, i32 1
  %a1.last.126 = load i32, ptr %a1.last.addr.125
  %t127 = load i32, ptr %first_s12205, !range !9
  %t128 = load i32, ptr %last_s12206, !range !7
  %t129 = icmp slt i32 %t127, %a1.first.124
  %t130 = icmp sgt i32 %t127, %a1.last.126
  %t131 = or i1 %t129, %t130
  %t132 = icmp slt i32 %t128, %a1.first.124
  %t133 = or i1 %t131, %t132
  %t134 = icmp sgt i32 %t128, %a1.last.126
  %t135 = or i1 %t133, %t134
  %t136 = icmp sle i32 %t127, %t128
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L606, label %L607, !prof !0
L606:
  br label %L575  ; slice bound outside array
L607:
  %t138 = sub i32 %t127, %a1.first.124
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.121, i32 %t138  ; &A (slice'FIRST)
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t127, ptr %a1.first.addr.141
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t128, ptr %a1.last.addr.142
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t148 = load i32, ptr %__frame.text_last_s12186
  store i32 %t148, ptr %t147  ; copy-in
  %t151 = load i8, ptr %status_s12201
  store i8 %t151, ptr %t150  ; copy-in
  call void @sparrow__http__hpack__decode_huffman_s3532080046({ptr, ptr} %fat, ptr %__frame.text_s12185, ptr %t147, ptr %t150)
  %t152 = load i32, ptr %t147  ; copy-out
  %t155 = icmp sge i32 %t152, 0
  %t156 = icmp sle i32 %t152, 2147483647
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L609, label %L608, !prof !1
L608:
  br label %L575  ; bound check
L609:
  store i32 %t152, ptr %__frame.text_last_s12186  ; OUT param copy-back
  %t158 = load i8, ptr %t150  ; copy-out
  %t161 = sext i8 %t158 to i32
  %t162 = icmp sge i32 %t161, 0
  %t163 = icmp sle i32 %t161, 2
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L611, label %L610, !prof !1
L610:
  br label %L575  ; bound check
L611:
  store i8 %t158, ptr %status_s12201  ; OUT param copy-back
  br label %L603

  ; -- ELSIF #1
  ; [sparrow-http-hpack.adb:244:13]
L605:
  %t165 = load i32, ptr %length_s12203
  %t167 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.bounds.168 = extractvalue {ptr, ptr} %t167, 1
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.170 = load i32, ptr %a1.last.addr.169
  %t171 = load i32, ptr %__frame.text_last_s12186
  %t173 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.170, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L612, label %L613, !prof !0
L612:
  br label %L575  ; arithmetic overflow
L613:
  %t176 = icmp sgt i32 %t165, %t174
  %t177 = zext i1 %t176 to i8
  %t178 = icmp ne i8 %t177, 0
  br i1 %t178, label %L614, label %L615  ; ELSIF cond
L614:
  ; [sparrow-http-hpack.adb:245:16]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 2, ptr %status_s12201  ; assignment
  br label %L603
L615:
  ; -- ELSE branch
  ; [sparrow-http-hpack.adb:247:16]
  ; ASSIGN indexed/slice :=
  %t181 = load {ptr, ptr}, ptr %__frame.text_s12185
  %a.data.182 = extractvalue {ptr, ptr} %t181, 0
  %a.bounds.183 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = load i32, ptr %__frame.text_last_s12186
  %t189 = add i32 0, 1
  %t191 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t188, i32 %t189)
  %t192 = extractvalue {i32, i1} %t191, 0
  %t193 = extractvalue {i32, i1} %t191, 1
  br i1 %t193, label %L616, label %L617, !prof !0
L616:
  br label %L575  ; arithmetic overflow
L617:
  %t194 = load i32, ptr %__frame.text_last_s12186
  %t195 = load i32, ptr %length_s12203
  %t197 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t194, i32 %t195)
  %t198 = extractvalue {i32, i1} %t197, 0
  %t199 = extractvalue {i32, i1} %t197, 1
  br i1 %t199, label %L618, label %L619, !prof !0
L618:
  br label %L575  ; arithmetic overflow
L619:
  %t200 = sext i32 %t192 to i64
  %t201 = sext i32 %t198 to i64
  %t202 = sext i32 %a1.first.185 to i64
  %t203 = sext i32 %a1.last.187 to i64
  %t204 = icmp slt i64 %t200, %t202
  %t205 = icmp sgt i64 %t200, %t203
  %t206 = or i1 %t204, %t205
  %t207 = icmp slt i64 %t201, %t202
  %t208 = or i1 %t206, %t207
  %t209 = icmp sgt i64 %t201, %t203
  %t210 = or i1 %t208, %t209
  %t211 = icmp sle i64 %t200, %t201
  %t212 = and i1 %t210, %t211
  br i1 %t212, label %L620, label %L621, !prof !0
L620:
  br label %L575  ; slice bound outside array
L621:
  %t213 = sub i64 %t200, %t202  ; slice start - array low
  %t214 = sext i64 %t200 to i128
  %t215 = sext i64 %t201 to i128
  %t216 = sub i128 %t215, %t214
  %t217 = add i128 %t216, 1
  %t218 = icmp sgt i128 %t214, %t215
  %t219 = select i1 %t218, i128 0, i128 %t217
  %t220 = trunc i128 %t219 to i64
  %t221 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.data.222 = extractvalue {ptr, ptr} %t221, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %t221, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %t228 = load i32, ptr %first_s12205, !range !9
  %t229 = load i32, ptr %last_s12206, !range !7
  %t230 = sext i32 %t228 to i64
  %t231 = sext i32 %t229 to i64
  %t232 = sext i32 %a1.first.225 to i64
  %t233 = sext i32 %a1.last.227 to i64
  %t234 = icmp slt i64 %t230, %t232
  %t235 = icmp sgt i64 %t230, %t233
  %t236 = or i1 %t234, %t235
  %t237 = icmp slt i64 %t231, %t232
  %t238 = or i1 %t236, %t237
  %t239 = icmp sgt i64 %t231, %t233
  %t240 = or i1 %t238, %t239
  %t241 = icmp sle i64 %t230, %t231
  %t242 = and i1 %t240, %t241
  br i1 %t242, label %L622, label %L623, !prof !0
L622:
  br label %L575  ; slice bound outside array
L623:
  %t243 = sub i64 %t230, %t232  ; slice start - array low
  %t244 = sext i64 %t230 to i128
  %t245 = sext i64 %t231 to i128
  %t246 = sub i128 %t245, %t244
  %t247 = add i128 %t246, 1
  %t248 = icmp sgt i128 %t244, %t245
  %t249 = select i1 %t248, i128 0, i128 %t247
  %t250 = trunc i128 %t249 to i64
  %t251 = icmp ne i64 %t250, %t220
  br i1 %t251, label %L624, label %L625, !prof !0
L624:
  br label %L575  ; length check failed
L625:
  %a.elt.addr.252 = getelementptr inbounds [1 x i8], ptr %a.data.182, i64 %t213  ; &A (component)
  %a.elt.addr.253 = getelementptr inbounds [1 x i8], ptr %a.data.222, i64 %t243  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.252, ptr %a.elt.addr.253, i64 %t220, i1 false)
  ; [sparrow-http-hpack.adb:248:16]
  ; ASSIGN Text_Last :=
  %t254 = load i32, ptr %__frame.text_last_s12186
  %t255 = load i32, ptr %length_s12203
  %t257 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t254, i32 %t255)
  %t258 = extractvalue {i32, i1} %t257, 0
  %t259 = extractvalue {i32, i1} %t257, 1
  br i1 %t259, label %L626, label %L627, !prof !0
L626:
  br label %L575  ; arithmetic overflow
L627:
  %t263 = icmp sge i32 %t258, 0
  %t264 = icmp sle i32 %t258, 2147483647
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L629, label %L628, !prof !1
L628:
  br label %L575  ; bound check
L629:
  store i32 %t258, ptr %__frame.text_last_s12186  ; assignment
  ; [sparrow-http-hpack.adb:249:16]
  ; ASSIGN Status :=
  ; bound check omitted: the operands confine the value to Outcome
  store i8 0, ptr %status_s12201  ; assignment
  br label %L603
  ; -- END IF
L603:
  ret void
}


; ============================================================
; PROCEDURE Read_Integer (nested)
  ; [sparrow-http-hpack.adb:191:7]
; ============================================================
define internal void @read_integer_s12192(ptr %__parent_frame, i32 %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %prefix_bits_s12193 = alloca i32
  %limit_s12196 = alloca i32
  %scale_s12197 = alloca [4 x i32]
  %step_s12198 = alloca i32
  %byte_s12199 = alloca i32
  %__frame.block_s12184 = getelementptr i8, ptr %__parent_frame, i64 5392
  %__frame.position_s12190 = getelementptr i8, ptr %__parent_frame, i64 5432
  store i32 %p0, ptr %prefix_bits_s12193
  %value_s12194 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12195 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-http-hpack.adb:193:10]
  ; CONST Limit : i32
  %t5 = add i32 0, 2
  %t6 = load i32, ptr %prefix_bits_s12193, !range !9
  %t8 = sext i32 %t5 to i64
  %t9 = sext i32 %t6 to i64
  %t10 = icmp slt i64 %t9, 0
  br i1 %t10, label %L633, label %L632, !prof !0
L633:
  br label %L634
L634:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; negative exponent
  unreachable
L632:
  %t12 = icmp sgt i64 %t9, 30
  br i1 %t12, label %L635, label %L636, !prof !0
L635:
  br label %L634  ; exponentiation overflow
L636:
  %t13 = icmp ult i64 %t9, 64
  %t14 = shl i64 1, %t9  ; 2 ** N
  %t15 = select i1 %t13, i64 %t14, i64 0
  %t16 = trunc i64 %t15 to i32
  %t17 = add i32 0, 1
  %t19 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t16, i32 %t17)
  %t20 = extractvalue {i32, i1} %t19, 0
  %t21 = extractvalue {i32, i1} %t19, 1
  br i1 %t21, label %L637, label %L638, !prof !0
L637:
  br label %L634  ; arithmetic overflow
L638:
  store i32 %t20, ptr %limit_s12196
  ; [sparrow-http-hpack.adb:194:10]
  ; CONST Scale : ptr
  call void @llvm.memcpy.p0.p0.i64(ptr %scale_s12197, ptr @__agg1, i64 16, i1 false)  ; the aggregate's components, as a constant
  ; [sparrow-http-hpack.adb:195:10]
  ; VAR Step : i32
  %t23 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t23, ptr %step_s12198
  ; [sparrow-http-hpack.adb:196:10]
  ; VAR Byte : i32
  ; [sparrow-http-hpack.adb:198:10]
  ; ASSIGN Value :=
  ; apply Block (symbol)
  %t25 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t32 = load i32, ptr %__frame.position_s12190
  %a.last = sext i32 %t32 to i64
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t34  ; index - first
  %t37 = sub i64 %t35, %t34
  %t38 = add i64 %t37, 1
  %t39 = icmp slt i64 %t38, 1
  %index.room = select i1 %t39, i64 0, i64 %t38  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L639, label %L640, !prof !0
L639:
  br label %L634  ; index check failed
L640:
  %t42 = sext i32 %t32 to i64
  %t43 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t42, %t43  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t47 = zext i8 %a.elt to i32
  %t48 = load i32, ptr %limit_s12196, !range !7
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L641, label %L642, !prof !0
L641:
  br label %L634  ; arithmetic overflow
L642:
  %t55 = icmp eq i32 %t52, 0
  br i1 %t55, label %L643, label %L644, !prof !0
L643:
  br label %L634  ; division by zero
L644:
  %t56 = icmp eq i32 %t52, -1
  %t57 = select i1 %t56, i32 1, i32 %t52
  %t54 = srem i32 %t47, %t57
  %t58 = icmp ne i32 %t54, 0
  %t59 = xor i32 %t54, %t57
  %t60 = icmp slt i32 %t59, 0
  %t61 = and i1 %t58, %t60
  %t62 = add i32 %t54, %t57
  %t63 = select i1 %t61, i32 %t62, i32 %t54
  %t67 = icmp sge i32 %t63, 0
  %t68 = icmp sle i32 %t63, 2147483647
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L646, label %L645, !prof !1
L645:
  br label %L634  ; bound check
L646:
  store i32 %t63, ptr %value_s12194  ; assignment
  ; [sparrow-http-hpack.adb:199:10]
  ; ASSIGN Position :=
  %t70 = load i32, ptr %__frame.position_s12190
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t70, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L647, label %L648, !prof !0
L647:
  br label %L634  ; arithmetic overflow
L648:
  %t79 = icmp sge i32 %t74, 0
  %t80 = icmp sle i32 %t74, 2147483647
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L650, label %L649, !prof !1
L649:
  br label %L634  ; bound check
L650:
  store i32 %t74, ptr %__frame.position_s12190  ; assignment
  ; [sparrow-http-hpack.adb:200:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12195  ; assignment
  ; [sparrow-http-hpack.adb:201:10]
  ; IF statement
  ; -- evaluate condition
  %t84 = load i32, ptr %value_s12194, !range !7
  %t85 = load i32, ptr %limit_s12196, !range !7
  %t86 = icmp slt i32 %t84, %t85
  %t87 = zext i1 %t86 to i8
  %t88 = icmp ne i8 %t87, 0
  br i1 %t88, label %L652, label %L653  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L652:
  ; [sparrow-http-hpack.adb:202:13]
  ; RETURN from Read_Integer
  ret void
L653:
  br label %L651
  ; -- END IF
L651:
  ; [sparrow-http-hpack.adb:204:10]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L654
  ; -- loop header (L654)
L654:
  br label %L655
  ; -- loop body (L655)
L655:
  ; [sparrow-http-hpack.adb:205:13]
  ; IF statement
  ; -- evaluate condition
  %t90 = load i32, ptr %__frame.position_s12190
  %t92 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.bounds.93 = extractvalue {ptr, ptr} %t92, 1
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t96 = icmp sgt i32 %t90, %a1.last.95
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br i1 %t98, label %L658, label %L659  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L658:
  ; [sparrow-http-hpack.adb:206:16]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12195  ; assignment
  ; [sparrow-http-hpack.adb:207:16]
  ; RETURN from Read_Integer
  ret void
L659:
  br label %L657
  ; -- END IF
L657:
  ; [sparrow-http-hpack.adb:209:13]
  ; ASSIGN Byte :=
  ; apply Block (symbol)
  %t102 = load {ptr, ptr}, ptr %__frame.block_s12184
  %a.data.103 = extractvalue {ptr, ptr} %t102, 0
  %a.bounds.104 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = load i32, ptr %__frame.position_s12190
  %a.last.110 = sext i32 %t109 to i64
  %t111 = sext i32 %a1.first.106 to i64
  %t112 = sext i32 %a1.last.108 to i64
  %index.offset.113 = sub i64 %a.last.110, %t111  ; index - first
  %t114 = sub i64 %t112, %t111
  %t115 = add i64 %t114, 1
  %t116 = icmp slt i64 %t115, 1
  %index.room.117 = select i1 %t116, i64 0, i64 %t115  ; the elements
  %index.outside.118 = icmp uge i64 %index.offset.113, %index.room.117
  br i1 %index.outside.118, label %L660, label %L661, !prof !0
L660:
  br label %L634  ; index check failed
L661:
  %t119 = sext i32 %t109 to i64
  %t120 = sext i32 %a1.first.106 to i64
  %elt.offset.121 = sub nsw i64 %t119, %t120  ; index - A'FIRST
  %a.elt.addr.122 = getelementptr inbounds i8, ptr %a.data.103, i64 %elt.offset.121  ; &A (I)
  %a.elt.123 = load i8, ptr %a.elt.addr.122  ; A (I)
  %t124 = zext i8 %a.elt.123 to i32
  %t128 = icmp sge i32 %t124, 0
  %t129 = icmp sle i32 %t124, 2147483647
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L663, label %L662, !prof !1
L662:
  br label %L634  ; bound check
L663:
  store i32 %t124, ptr %byte_s12199  ; assignment
  ; [sparrow-http-hpack.adb:210:13]
  ; ASSIGN Position :=
  %t131 = load i32, ptr %__frame.position_s12190
  %t132 = add i32 0, 1
  %t134 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t131, i32 %t132)
  %t135 = extractvalue {i32, i1} %t134, 0
  %t136 = extractvalue {i32, i1} %t134, 1
  br i1 %t136, label %L664, label %L665, !prof !0
L664:
  br label %L634  ; arithmetic overflow
L665:
  %t140 = icmp sge i32 %t135, 0
  %t141 = icmp sle i32 %t135, 2147483647
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L667, label %L666, !prof !1
L666:
  br label %L634  ; bound check
L667:
  store i32 %t135, ptr %__frame.position_s12190  ; assignment
  ; [sparrow-http-hpack.adb:211:13]
  ; IF statement
  ; -- evaluate condition
  %t143 = load i32, ptr %byte_s12199, !range !7
  %t144 = add i32 0, 128
  %t145 = and i32 %t143, 127  ; mod a power of two
  ; apply Scale (symbol)
  %t147 = load i32, ptr %step_s12198, !range !15
  %t148 = zext i32 %t147 to i64
  %a.elt.addr.149 = getelementptr inbounds i32, ptr %scale_s12197, i64 %t148  ; &A (I)
  %a.elt.150 = load i32, ptr %a.elt.addr.149  ; A (I)
  %t152 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t145, i32 %a.elt.150)
  %t153 = extractvalue {i32, i1} %t152, 0
  %t154 = extractvalue {i32, i1} %t152, 1
  br i1 %t154, label %L669, label %L670, !prof !0
L669:
  br label %L634  ; arithmetic overflow
L670:
  %t156 = load i32, ptr %value_s12194, !range !7
  %t158 = sub nsw i32 268435456, %t156  ; wrapping here is erroneous or impossible
  %t159 = icmp sgt i32 %t153, %t158
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L671, label %L672  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L671:
  ; [sparrow-http-hpack.adb:212:16]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12195  ; assignment
  ; [sparrow-http-hpack.adb:213:16]
  ; RETURN from Read_Integer
  ret void
L672:
  br label %L668
  ; -- END IF
L668:
  ; [sparrow-http-hpack.adb:215:13]
  ; ASSIGN Value :=
  %t164 = load i32, ptr %value_s12194, !range !7
  %t165 = load i32, ptr %byte_s12199, !range !7
  %t166 = add i32 0, 128
  %t167 = and i32 %t165, 127  ; mod a power of two
  ; apply Scale (symbol)
  %t169 = load i32, ptr %step_s12198, !range !15
  %t170 = zext i32 %t169 to i64
  %a.elt.addr.171 = getelementptr inbounds i32, ptr %scale_s12197, i64 %t170  ; &A (I)
  %a.elt.172 = load i32, ptr %a.elt.addr.171  ; A (I)
  %t174 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t167, i32 %a.elt.172)
  %t175 = extractvalue {i32, i1} %t174, 0
  %t176 = extractvalue {i32, i1} %t174, 1
  br i1 %t176, label %L673, label %L674, !prof !0
L673:
  br label %L634  ; arithmetic overflow
L674:
  %t178 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t164, i32 %t175)
  %t179 = extractvalue {i32, i1} %t178, 0
  %t180 = extractvalue {i32, i1} %t178, 1
  br i1 %t180, label %L675, label %L676, !prof !0
L675:
  br label %L634  ; arithmetic overflow
L676:
  %t184 = icmp sge i32 %t179, 0
  %t185 = icmp sle i32 %t179, 2147483647
  %t186 = and i1 %t184, %t185
  br i1 %t186, label %L678, label %L677, !prof !1
L677:
  br label %L634  ; bound check
L678:
  store i32 %t179, ptr %value_s12194  ; assignment
  ; [sparrow-http-hpack.adb:216:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t187 = load i32, ptr %byte_s12199, !range !7
  %t188 = add i32 0, 128
  %t189 = icmp slt i32 %t187, %t188
  %t190 = zext i1 %t189 to i8
  %t191 = icmp ne i8 %t190, 0
  br i1 %t191, label %L656, label %L679
L679:
  ; [sparrow-http-hpack.adb:217:13]
  ; IF statement
  ; -- evaluate condition
  %t192 = load i32, ptr %step_s12198, !range !15
  %t193 = add i32 0, 3
  %t194 = icmp eq i32 %t192, %t193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br i1 %t196, label %L681, label %L682  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L681:
  ; [sparrow-http-hpack.adb:218:16]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12195  ; assignment
  ; [sparrow-http-hpack.adb:219:16]
  ; RETURN from Read_Integer
  ret void
L682:
  br label %L680
  ; -- END IF
L680:
  ; [sparrow-http-hpack.adb:221:13]
  ; ASSIGN Step :=
  %t199 = load i32, ptr %step_s12198, !range !15
  %t200 = add i32 0, 1
  %t202 = add nsw i32 %t199, %t200  ; wrapping here is erroneous or impossible
  %t206 = icmp sge i32 %t202, 0
  %t207 = icmp sle i32 %t202, 3
  %t208 = and i1 %t206, %t207
  br i1 %t208, label %L684, label %L683, !prof !1
L683:
  br label %L634  ; bound check
L684:
  store i32 %t202, ptr %step_s12198  ; assignment
  ; -- back to loop header
  br label %L654
  ; -- END LOOP (L656)
L656:
  ret void
}


; Package body elaboration
define void @sparrow__http__hpack___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__hpack__new_decoder_s4155983819.elab  ; New_Decoder body elaborated
  store i1 true, ptr @sparrow__http__hpack__encode_integer_s3249665182.elab  ; Encode_Integer body elaborated
  store i1 true, ptr @sparrow__http__hpack__encode_status_s3242111476.elab  ; Encode_Status body elaborated
  store i1 true, ptr @sparrow__http__hpack__encode_field_s2995909397.elab  ; Encode_Field body elaborated
  store i1 true, ptr @sparrow__http__hpack__decode_huffman_s3532080046.elab  ; Decode_Huffman body elaborated
  store i1 true, ptr @sparrow__http__hpack__decode_s2291932449.elab  ; Decode body elaborated
  store i1 true, ptr @sparrow__http__hpack.elab  ; Hpack body elaborated
  ret void
}


; String constants
@sparrow__http__hpack.elab = linkonce_odr global i1 false
@sparrow__http__hpack__new_decoder_s4155983819.elab = linkonce_odr global i1 false
@sparrow__http__hpack__within_s2404738395.elab = linkonce_odr global i1 false
@sparrow__http__hpack__decode_s2291932449.elab = linkonce_odr global i1 false
@sparrow__http__hpack__encode_status_s3242111476.elab = linkonce_odr global i1 false
@sparrow__http__hpack__encode_field_s2995909397.elab = linkonce_odr global i1 false
@sparrow__http__hpack__encode_integer_s3249665182.elab = linkonce_odr global i1 false
@sparrow__http__hpack__decode_huffman_s3532080046.elab = linkonce_odr global i1 false
@sparrow__http__hpack__entry_at_s2773588981.elab = linkonce_odr global i1 false
@sparrow__http__hpack__evict_oldest_s3457774187.elab = linkonce_odr global i1 false
@sparrow__http__hpack__make_room_s3077699712.elab = linkonce_odr global i1 false
@sparrow__http__hpack__insert_s3912082117.elab = linkonce_odr global i1 false
@sparrow__http__hpack__encode_string_s3228682939.elab = linkonce_odr global i1 false
@sparrow__http__hpack__static_name_s2539229204.elab = linkonce_odr global i1 false
@read_integer_s12192.elab = linkonce_odr global i1 false
@read_string_s12200.elab = linkonce_odr global i1 false
@copy_entry_s12207.elab = linkonce_odr global i1 false
@__agg1 = private unnamed_addr constant [4 x i32] [i32 1, i32 128, i32 16384, i32 2097152]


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
define linkonce_odr i32 @interfaces__shift_left_s3803206274(i32 %p0, i32 %p1) inlinehint {
entry:
  %value_s136 = alloca i32
  %amount_s137 = alloca i32
  store i32 %p0, ptr %value_s136
  store i32 %p1, ptr %amount_s137
  ; [turboada-runtime-legacy.ada:66:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:66:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s137, !range !7
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L762, label %L763  ; IF expression condition
L762:
  %t10 = add i32 0, 0
  br label %L764
L764:
  br label %L761
L763:
  %t11 = load i32, ptr %value_s136
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s137, !range !7
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L766, label %L765, !prof !0
L766:
  br label %L767
L767:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L765:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = mul i32 %t11, %t23
  br label %L768
L768:
  br label %L761
L761:
  %t26 = phi i32 [ %t10, %L764 ], [ %t25, %L768 ]
  ret i32 %t26
}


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
  br i1 %stack.fits, label %L1254, label %L1253, !prof !1  ; stack extent probe
L1253:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1254
L1254:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1256, label %L1255, !prof !1
L1255:
  br label %L1257
L1257:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1256:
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
  br i1 %t46, label %L1341, label %L1342, !prof !0
L1341:
  br label %L1343
L1343:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L1342:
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
  br i1 %t87, label %L1345, label %L1344, !prof !1
L1344:
  br label %L1343  ; bound check
L1345:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L1347, label %L1346, !prof !1
L1346:
  br label %L1343  ; bound check
L1347:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L1349, label %L1348, !prof !1
L1348:
  br label %L1343  ; bound check
L1349:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L1351, label %L1350, !prof !1
L1350:
  br label %L1343  ; bound check
L1351:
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
  br i1 %t139, label %L1353, label %L1352, !prof !1
L1352:
  br label %L1343  ; bound check
L1353:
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


declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 0, i32 4097}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 1, i8 62}
!11 = !{i16 100, i16 600}
!12 = !{i32 0, i32 8}
!13 = !{i8 0, i8 2}
!14 = !{i16 0, i16 4096}
!15 = !{i32 0, i32 4}
!16 = !{i8 0, i8 3}
