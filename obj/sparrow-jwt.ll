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
@__exc.program_error    = linkonce_odr constant [14 x i8] c"PROGRAM_ERROR\00"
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
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"



; External Ada subprogram declarations
declare {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr}, i8)
declare void @sparrow__base64__decode_s4034653504({ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1), i8)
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
declare i8 @sparrow__json__writers__well_formed_s3085649630(ptr nonnull readonly dereferenceable(195))
declare i8 @sparrow__json__writers__complete_s3085649630(ptr nonnull readonly dereferenceable(195))
declare void @sparrow__json__writers__begin_object_s4102714495(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21))
declare void @sparrow__json__writers__end_object_s4102714495(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21))
declare void @sparrow__json__writers__begin_array_s4102714495(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21))
declare void @sparrow__json__writers__end_array_s4102714495(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21))
declare void @sparrow__json__writers__key_s2606961745(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__json__writers__value_s2606961745(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__json__writers__value_s2663366660(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), i64)
declare void @sparrow__json__writers__value_s2254890311(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), double)
declare void @sparrow__json__writers__value_s2426169516(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), i8)
declare void @sparrow__json__writers__null_value_s4102714495(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21))
declare void @sparrow__json__writers__raw_value_s2606961745(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr})
declare void @sparrow__json__writers__member_s2224467975(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr}, {ptr, ptr})
declare void @sparrow__json__writers__member_s3532921198(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr}, i64)
declare void @sparrow__json__writers__member_s2858400478(ptr nonnull dereferenceable(195), ptr nonnull dereferenceable(21), {ptr, ptr}, i8)
declare void @sparrow__json__writers__append_string_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})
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

  ; [sparrow-jwt.ads:12:4]
  ; CONST Max_Token_Length : i32
  ; [sparrow-jwt.adb:11:4]
  ; CONST Encoded_Header : {ptr, ptr}
@sparrow__jwt__encoded_header = global {ptr, ptr} zeroinitializer, align 4

; ============================================================
; FUNCTION To_Key
  ; [sparrow-jwt.adb:17:4]
; ============================================================
define ptr @sparrow__jwt__to_key_s3015147798({ptr, ptr} %p0) inlinehint {
entry:
  %secret_s12244 = alloca {ptr, ptr}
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
  store {ptr, ptr} %p0, ptr %secret_s12244
  ; [sparrow-jwt.adb:17:49]
  ; RETURN from To_Key
  %t5 = call ptr @__ada_sec_stack_alloc(i64 149)  ; the result, built where it is returned
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  ; apply To_Hmac_Key (function)
  %t8 = load {ptr, ptr}, ptr %secret_s12244
  %t9 = call ptr @sparrow__crypto__macs__to_hmac_key_s3692073962(i8 0, {ptr, ptr} %t8)
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr %t9, i64 149, i1 false)
  ret ptr %t5
}


; ============================================================
; FUNCTION Sign
  ; [sparrow-jwt.adb:23:4]
; ============================================================
define {ptr, ptr} @sparrow__jwt__sign_s2615897632(ptr nonnull readonly dereferenceable(149) %p0, {ptr, ptr} %p1) {
entry:
  %__type_state = alloca [32 x i8], align 16  ; the state of the types this activation elaborates
  %claims_s12246 = alloca {ptr, ptr}
  %signed_s12247 = alloca {ptr, ptr}
  %result_s12248 = alloca {ptr, ptr}
  %t190 = getelementptr i8, ptr %__type_state, i64 0  ; this activation's __rt_cbnd_1
  %t191 = load i64, ptr @__rt_cbnd_1
  store i64 %t191, ptr %t190
  %t194 = getelementptr i8, ptr %__type_state, i64 8  ; this activation's __rt_type_2_lo0
  %t195 = load i64, ptr @__rt_type_2_lo0
  store i64 %t195, ptr %t194
  %t196 = getelementptr i8, ptr %__type_state, i64 16  ; this activation's __rt_type_2_hi0
  %t197 = load i64, ptr @__rt_type_2_hi0
  store i64 %t197, ptr %t196
  %t202 = getelementptr i8, ptr %__type_state, i64 24  ; this activation's __rt_type_2_size
  %t203 = load i64, ptr @__rt_type_2_size
  store i64 %t203, ptr %t202
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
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
  %using_s12245 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %claims_s12246
  ; [sparrow-jwt.adb:24:7]
  ; CONST Signed : {ptr, ptr}
  %t5 = load {ptr, ptr}, ptr @sparrow__jwt__encoded_header
  %t6 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  ; apply Encode (function)
  ; apply Str (type conversion)
  %t9 = load {ptr, ptr}, ptr %claims_s12246
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp sle i32 %a1.first, %a1.last
  %t18 = icmp slt i32 %a1.first, 1
  %t19 = icmp sgt i32 %a1.first, 2147483647
  %t20 = or i1 %t18, %t19  ; low bound outside index subtype
  %t21 = icmp slt i32 %a1.last, 1
  %t22 = icmp sgt i32 %a1.last, 2147483647
  %t23 = or i1 %t21, %t22  ; high bound outside index subtype
  %t24 = or i1 %t20, %t23
  %t25 = and i1 %t17, %t24  ; non-null dim bound outside index subtype
  br i1 %t25, label %L5, label %L6, !prof !0
L5:
  br label %L7
L7:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; array bound outside target index subtype
  unreachable
L6:
  %t28 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %t9, i8 1)
  %a.bounds.29 = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds.35 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 0
  %a1.first.37 = load i32, ptr %a1.first.addr.36
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %a.data.40 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %a.data.46 = extractvalue {ptr, ptr} %t28, 0
  %t47 = sext i32 %a1.first.31 to i64
  %t48 = sext i32 %a1.last.33 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = sext i32 %a1.first.37 to i64
  %t54 = sext i32 %a1.last.39 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = add i64 %t52, %t58
  %t60 = sext i32 %a1.first.43 to i64
  %t61 = sext i32 %a1.last.45 to i64
  %t62 = sub i64 %t61, %t60
  %t63 = add i64 %t62, 1
  %t64 = icmp sgt i64 %t60, %t61
  %t65 = select i1 %t64, i64 0, i64 %t63
  %t66 = add i64 %t59, %t65
  %t67 = icmp eq i64 %t52, 0
  %t68 = select i1 %t67, i32 %a1.first.37, i32 %a1.first.31  ; result low (null-left → right's low)
  %t69 = icmp eq i64 %t59, 0
  %t70 = select i1 %t69, i32 %a1.first.43, i32 %t68  ; result low (null-left → right's low)
  %t71 = sext i32 %t70 to i64
  %t72 = add i64 %t71, %t66
  %t73 = sub i64 %t72, 1  ; low + total_len - 1
  %t74 = sext i32 %a1.last.45 to i64
  %t75 = select i1 %t69, i64 %t74, i64 %t73  ; result high (null-left → right's high)
  %t76 = icmp ne i64 %t66, 0
  %t78 = sext i32 2147483647 to i64
  %t79 = icmp sgt i64 %t75, %t78
  %t80 = and i1 %t79, %t76  ; upper-bound check (non-null result)
  br i1 %t80, label %L8, label %L9, !prof !0
L8:
  br label %L7  ; catenation result upper bound exceeds index subtype
L9:
  %a.block.bytes = add i64 %t66, 8  ; bounds and elements together
  %stack.now.82 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.83 = ptrtoint ptr %stack.now.82 to i64
  %frame.reaches = sub i64 %stack.now.addr.83, %a.block.bytes  ; where this frame reaches
  %stack.floor.85 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.86 = icmp ugt i64 %frame.reaches, %stack.floor.85
  br i1 %stack.fits.86, label %L11, label %L10, !prof !1  ; stack extent probe
L10:
  call void @__ada_stack_check(i64 %a.block.bytes)  ; storage exhaustion check
  br label %L11
L11:
  %t87 = alloca i8, i64 %a.block.bytes, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t87)
  %a.data.88 = getelementptr i8, ptr %t87, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.88, ptr %a.data, i64 %t52, i1 false)
  %t89 = getelementptr i8, ptr %a.data.88, i64 %t52
  call void @llvm.memcpy.p0.p0.i64(ptr %t89, ptr %a.data.40, i64 %t58, i1 false)
  %t90 = add i64 %t52, %t58  ; past operand 2
  %t91 = getelementptr i8, ptr %a.data.88, i64 %t90
  call void @llvm.memcpy.p0.p0.i64(ptr %t91, ptr %a.data.46, i64 %t65, i1 false)
  %t92 = trunc i64 %t75 to i32
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %t87, i32 0
  store i32 %t70, ptr %a1.first.addr.93
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %t87, i32 1
  store i32 %t92, ptr %a1.last.addr.94
  %fat.data.95 = insertvalue {ptr, ptr} undef, ptr %a.data.88, 0
  %fat.96 = insertvalue {ptr, ptr} %fat.data.95, ptr %t87, 1
  store {ptr, ptr} %fat.96, ptr %signed_s12247  ; the object IS the result
  ; [sparrow-jwt.adb:25:7]
  ; CONST Result : {ptr, ptr}
  %t97 = load {ptr, ptr}, ptr %signed_s12247
  %t98 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.99 = insertvalue {ptr, ptr} undef, ptr %t98, 0
  %fat.100 = insertvalue {ptr, ptr} %fat.data.99, ptr @.bnd2, 1
  ; apply Encode (function)
  ; apply Hmac (function)
  %t102 = getelementptr i8, ptr %using_s12245, i64 0  ; field
  %t103 = load {ptr, ptr}, ptr %signed_s12247
  %t104 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s3207821366(ptr %t102, {ptr, ptr} %t103)
  %t106 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %t104, i8 1)
  %a.bounds.107 = extractvalue {ptr, ptr} %t97, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %a.data.112 = extractvalue {ptr, ptr} %t97, 0
  %a.bounds.113 = extractvalue {ptr, ptr} %fat.100, 1
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.113, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.113, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %a.data.118 = extractvalue {ptr, ptr} %fat.100, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %a.data.124 = extractvalue {ptr, ptr} %t106, 0
  %t125 = sext i32 %a1.first.109 to i64
  %t126 = sext i32 %a1.last.111 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = sext i32 %a1.first.115 to i64
  %t132 = sext i32 %a1.last.117 to i64
  %t133 = sub i64 %t132, %t131
  %t134 = add i64 %t133, 1
  %t135 = icmp sgt i64 %t131, %t132
  %t136 = select i1 %t135, i64 0, i64 %t134
  %t137 = add i64 %t130, %t136
  %t138 = sext i32 %a1.first.121 to i64
  %t139 = sext i32 %a1.last.123 to i64
  %t140 = sub i64 %t139, %t138
  %t141 = add i64 %t140, 1
  %t142 = icmp sgt i64 %t138, %t139
  %t143 = select i1 %t142, i64 0, i64 %t141
  %t144 = add i64 %t137, %t143
  %t145 = icmp eq i64 %t130, 0
  %t146 = select i1 %t145, i32 %a1.first.115, i32 %a1.first.109  ; result low (null-left → right's low)
  %t147 = icmp eq i64 %t137, 0
  %t148 = select i1 %t147, i32 %a1.first.121, i32 %t146  ; result low (null-left → right's low)
  %t149 = sext i32 %t148 to i64
  %t150 = add i64 %t149, %t144
  %t151 = sub i64 %t150, 1  ; low + total_len - 1
  %t152 = sext i32 %a1.last.123 to i64
  %t153 = select i1 %t147, i64 %t152, i64 %t151  ; result high (null-left → right's high)
  %t154 = icmp ne i64 %t144, 0
  %t156 = sext i32 2147483647 to i64
  %t157 = icmp sgt i64 %t153, %t156
  %t158 = and i1 %t157, %t154  ; upper-bound check (non-null result)
  br i1 %t158, label %L12, label %L13, !prof !0
L12:
  br label %L7  ; catenation result upper bound exceeds index subtype
L13:
  %a.block.bytes.159 = add i64 %t144, 8  ; bounds and elements together
  %stack.now.160 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.161 = ptrtoint ptr %stack.now.160 to i64
  %frame.reaches.162 = sub i64 %stack.now.addr.161, %a.block.bytes.159  ; where this frame reaches
  %stack.floor.163 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.164 = icmp ugt i64 %frame.reaches.162, %stack.floor.163
  br i1 %stack.fits.164, label %L15, label %L14, !prof !1  ; stack extent probe
L14:
  call void @__ada_stack_check(i64 %a.block.bytes.159)  ; storage exhaustion check
  br label %L15
L15:
  %t165 = alloca i8, i64 %a.block.bytes.159, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t165)
  %a.data.166 = getelementptr i8, ptr %t165, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.166, ptr %a.data.112, i64 %t130, i1 false)
  %t167 = getelementptr i8, ptr %a.data.166, i64 %t130
  call void @llvm.memcpy.p0.p0.i64(ptr %t167, ptr %a.data.118, i64 %t136, i1 false)
  %t168 = add i64 %t130, %t136  ; past operand 2
  %t169 = getelementptr i8, ptr %a.data.166, i64 %t168
  call void @llvm.memcpy.p0.p0.i64(ptr %t169, ptr %a.data.124, i64 %t143, i1 false)
  %t170 = trunc i64 %t153 to i32
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %t165, i32 0
  store i32 %t148, ptr %a1.first.addr.171
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %t165, i32 1
  store i32 %t170, ptr %a1.last.addr.172
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %a.data.166, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr %t165, 1
  store {ptr, ptr} %fat.174, ptr %result_s12248  ; the object IS the result
  %t176 = load {ptr, ptr}, ptr %result_s12248
  %a.bounds.177 = extractvalue {ptr, ptr} %t176, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = sext i32 %a1.first.179 to i64
  %t183 = sext i32 %a1.last.181 to i64
  %t184 = sub i64 %t183, %t182
  %t185 = add i64 %t184, 1
  %t186 = icmp sgt i64 %t182, %t183
  %t187 = select i1 %t186, i64 0, i64 %t185
  %t188 = trunc i64 %t187 to i32
  %t189 = sext i32 %t188 to i64
  store i64 %t189, ptr @__rt_cbnd_1
  store i64 %t189, ptr %t190
  %t192 = load i64, ptr %t190
  store i64 1, ptr @__rt_type_2_lo0
  store i64 1, ptr %t194
  store i64 %t192, ptr @__rt_type_2_hi0
  store i64 %t192, ptr %t196
  %t198 = sub i64 %t192, 1
  %t199 = add i64 %t198, 1
  %t200 = icmp slt i64 %t199, 0
  %t201 = select i1 %t200, i64 0, i64 %t199
  store i64 %t201, ptr @__rt_type_2_size
  store i64 %t201, ptr %t202
  %t204 = load i64, ptr %t194
  %t205 = load i64, ptr %t196
  %t208 = trunc i64 %t204 to i32
  %t209 = trunc i64 %t205 to i32
  %t210 = icmp slt i32 %t208, 1
  %t211 = icmp sgt i32 %t209, 2147483647
  %t212 = or i1 %t210, %t211
  %t213 = icmp sle i32 %t208, %t209
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L16, label %L17, !prof !0
L16:
  br label %L7  ; subtype bound outside type mark
L17:
  ; [sparrow-jwt.adb:28:7]
  ; RETURN from Sign
  ; apply From_One (type conversion)
  %t215 = load {ptr, ptr}, ptr %result_s12248
  %t216 = trunc i64 1 to i32
  %t217 = trunc i64 %t192 to i32
  %t218 = sext i32 %t216 to i64
  %t219 = sext i32 %t217 to i64
  %t220 = sub i64 %t219, %t218
  %t221 = add i64 %t220, 1
  %t222 = icmp sgt i64 %t218, %t219
  %t223 = select i1 %t222, i64 0, i64 %t221
  %a.bounds.224 = extractvalue {ptr, ptr} %t215, 1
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
  %t235 = icmp ne i64 %t234, %t223
  br i1 %t235, label %L18, label %L19, !prof !0
L18:
  br label %L7  ; length check failed
L19:
  %a.data.236 = extractvalue {ptr, ptr} %t215, 0
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t216, ptr %a1.first.addr.238
  %a1.last.addr.239 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t217, ptr %a1.last.addr.239
  %fat.data.240 = insertvalue {ptr, ptr} undef, ptr %a.data.236, 0
  %fat.241 = insertvalue {ptr, ptr} %fat.data.240, ptr %a.bounds.slot, 1
  %a.data.242 = extractvalue {ptr, ptr} %fat.241, 0
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.241, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %t248 = sext i32 %a1.first.245 to i64
  %t249 = sext i32 %a1.last.247 to i64
  %t250 = sub i64 %t249, %t248
  %t251 = add i64 %t250, 1
  %t252 = icmp sgt i64 %t248, %t249
  %t253 = select i1 %t252, i64 0, i64 %t251
  %t254 = mul i64 %t253, 1
  %a.block.bytes.255 = add i64 %t254, 8  ; bounds and elements together
  %a.bounds.256 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.255)
  %a.data.257 = getelementptr i8, ptr %a.bounds.256, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.256, ptr %a.bounds.243, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.257, ptr %a.data.242, i64 %t254, i1 false)
  %fat.data.258 = insertvalue {ptr, ptr} undef, ptr %a.data.257, 0
  %fat.259 = insertvalue {ptr, ptr} %fat.data.258, ptr %a.bounds.256, 1
  ret {ptr, ptr} %fat.259
}


; ============================================================
; FUNCTION Sign_Subject
  ; [sparrow-jwt.adb:35:4]
; ============================================================
define {ptr, ptr} @sparrow__jwt__sign_subject_s3678209258(ptr nonnull readonly dereferenceable(149) %p0, {ptr, ptr} %p1, i64 %p2, i64 %p3) {
entry:
  %subject_s12251 = alloca {ptr, ptr}
  %now_s12252 = alloca i64
  %lifetime_s12253 = alloca i64
  %quoted_s12279 = alloca [21 x i8], align 8  ; record type
  %subject_text_s12280 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark = alloca { ptr, i64, i64 }
  %claims_s12281 = alloca {ptr, ptr}
  %a.bounds.slot.298 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L21, label %L20, !prof !1  ; stack extent probe
L20:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L21
L21:
  %using_s12250 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %subject_s12251
  store i64 %p2, ptr %now_s12252
  store i64 %p3, ptr %lifetime_s12253
  ; [sparrow-jwt.adb:39:7]
  ; VAR Quoted : ptr
  %t5 = getelementptr i8, ptr %quoted_s12279, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 21, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %quoted_s12279, i64 0
  %t7 = add i32 0, 0
  %t10 = icmp sge i32 %t7, 0
  %t11 = icmp sle i32 %t7, 2147483647
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L23, label %L22, !prof !1
L22:
  br label %L24
L24:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L23:
  %t14 = getelementptr i8, ptr %t6, i64 16  ; Length default
  store i32 %t7, ptr %t14
  %t16 = getelementptr i8, ptr %t6, i64 20  ; Overflowed default
  store i8 0, ptr %t16
  %t17 = getelementptr i8, ptr %t6, i64 0  ; Data
  store {ptr, ptr} zeroinitializer, ptr %t17  ; access default = null
  ; [sparrow-jwt.adb:40:7]
  ; CONST Subject_Text : {ptr, ptr}
  %t19 = load {ptr, ptr}, ptr %subject_s12251
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %t27 = sub i64 %t26, %t25
  %t28 = add i64 %t27, 1
  %t29 = icmp sgt i64 %t25, %t26
  %t30 = select i1 %t29, i64 0, i64 %t28
  %t32 = trunc i64 %t30 to i32
  %t35 = icmp slt i32 1, 1
  %t36 = icmp sgt i32 %t32, 2147483647
  %t37 = or i1 %t35, %t36
  %t38 = icmp sle i32 1, %t32
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L25, label %L26, !prof !0
L25:
  br label %L24  ; index range not compatible with index subtype
L26:
  %t40 = load {ptr, ptr}, ptr %subject_s12251
  %t42 = trunc i64 %t30 to i32
  %t43 = sext i32 1 to i64
  %t44 = sext i32 %t42 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %a.bounds.49 = extractvalue {ptr, ptr} %t40, 1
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
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.61 = load i32, ptr %a1.first.addr.60
  %a1.last.addr.62 = getelementptr inbounds i32, ptr %a.bounds.49, i32 1
  %a1.last.63 = load i32, ptr %a1.last.addr.62
  %t64 = sext i32 %a1.first.61 to i64
  %t65 = sext i32 %a1.last.63 to i64
  %t66 = sub i64 %t65, %t64
  %t67 = add i64 %t66, 1
  %t68 = icmp sgt i64 %t64, %t65
  %t69 = select i1 %t68, i64 0, i64 %t67
  %t70 = sext i32 1 to i64
  %t71 = sext i32 %t42 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = icmp ne i64 %t69, 0
  %t77 = icmp ne i64 %t48, 0
  %t78 = or i1 %t76, %t77
  %t79 = icmp ne i64 %t59, %t75
  %t80 = and i1 %t79, %t78
  br i1 %t80, label %L27, label %L28, !prof !0
L27:
  br label %L24  ; length check failed
L28:
  %a.data = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.82 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = sext i32 %a1.first.84 to i64
  %t88 = sext i32 %a1.last.86 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %stack.now.93 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.94 = ptrtoint ptr %stack.now.93 to i64
  %frame.reaches = sub i64 %stack.now.addr.94, %t92  ; where this frame reaches
  %stack.floor.96 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.97 = icmp ugt i64 %frame.reaches, %stack.floor.96
  br i1 %stack.fits.97, label %L30, label %L29, !prof !1  ; stack extent probe
L29:
  call void @__ada_stack_check(i64 %t92)  ; storage exhaustion check
  br label %L30
L30:
  %t98 = alloca i8, i64 %t92, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t98)
  call void @llvm.memcpy.p0.p0.i64(ptr %t98, ptr %a.data, i64 %t92, i1 false)
  %t100 = trunc i64 %t30 to i32
  %a1.first.addr.102 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.102
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t100, ptr %a1.last.addr.103
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t98, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %subject_text_s12280
  ; [sparrow-jwt.adb:42:7]
  ; CALL Append_String
  ; apply Append_String (procedure)
  %t107 = load {ptr, ptr}, ptr %subject_text_s12280
  call void @sparrow__json__writers__append_string_s3049062459(ptr %quoted_s12279, {ptr, ptr} %t107)
  ; [sparrow-jwt.adb:43:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-jwt.adb:45:10]
  ; CONST Claims : {ptr, ptr}
  ; apply Str_UTF8 (type conversion)
  %t110 = getelementptr [7 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %t110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr @.bnd3, 1
  ; apply Content (function)
  %t114 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %quoted_s12279)
  %t115 = getelementptr [7 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.116 = insertvalue {ptr, ptr} undef, ptr %t115, 0
  %fat.117 = insertvalue {ptr, ptr} %fat.data.116, ptr @.bnd4, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t118 = load i64, ptr %now_s12252
  ; bound check omitted: the operands confine the value to Long
  %t119 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t118)
  %t120 = getelementptr [7 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr @.bnd5, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t123 = load i64, ptr %now_s12252
  ; bound check omitted: the operands confine the value to Long
  ; apply Long (type conversion)
  %t124 = load i64, ptr %lifetime_s12253
  ; bound check omitted: the operands confine the value to Long
  %t126 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t123, i64 %t124)
  %t127 = extractvalue {i64, i1} %t126, 0
  %t128 = extractvalue {i64, i1} %t126, 1
  br i1 %t128, label %L31, label %L32, !prof !0
L31:
  br label %L24  ; arithmetic overflow
L32:
  %t129 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t127)
  %t130 = getelementptr [1 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.131 = insertvalue {ptr, ptr} undef, ptr %t130, 0
  %fat.132 = insertvalue {ptr, ptr} %fat.data.131, ptr @.bnd6, 1
  %a.bounds.133 = extractvalue {ptr, ptr} %fat.112, 1
  %a1.first.addr.134 = getelementptr inbounds i32, ptr %a.bounds.133, i32 0
  %a1.first.135 = load i32, ptr %a1.first.addr.134
  %a1.last.addr.136 = getelementptr inbounds i32, ptr %a.bounds.133, i32 1
  %a1.last.137 = load i32, ptr %a1.last.addr.136
  %a.data.138 = extractvalue {ptr, ptr} %fat.112, 0
  %a.bounds.139 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %a.data.144 = extractvalue {ptr, ptr} %t114, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %fat.117, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %a.data.150 = extractvalue {ptr, ptr} %fat.117, 0
  %a.bounds.151 = extractvalue {ptr, ptr} %t119, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %a.data.156 = extractvalue {ptr, ptr} %t119, 0
  %a.bounds.157 = extractvalue {ptr, ptr} %fat.122, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %a.data.162 = extractvalue {ptr, ptr} %fat.122, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %a.data.168 = extractvalue {ptr, ptr} %t129, 0
  %a.bounds.169 = extractvalue {ptr, ptr} %fat.132, 1
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.169, i32 0
  %a1.first.171 = load i32, ptr %a1.first.addr.170
  %a1.last.addr.172 = getelementptr inbounds i32, ptr %a.bounds.169, i32 1
  %a1.last.173 = load i32, ptr %a1.last.addr.172
  %a.data.174 = extractvalue {ptr, ptr} %fat.132, 0
  %t175 = sext i32 %a1.first.135 to i64
  %t176 = sext i32 %a1.last.137 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t181 = sext i32 %a1.first.141 to i64
  %t182 = sext i32 %a1.last.143 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %t187 = add i64 %t180, %t186
  %t188 = sext i32 %a1.first.147 to i64
  %t189 = sext i32 %a1.last.149 to i64
  %t190 = sub i64 %t189, %t188
  %t191 = add i64 %t190, 1
  %t192 = icmp sgt i64 %t188, %t189
  %t193 = select i1 %t192, i64 0, i64 %t191
  %t194 = add i64 %t187, %t193
  %t195 = sext i32 %a1.first.153 to i64
  %t196 = sext i32 %a1.last.155 to i64
  %t197 = sub i64 %t196, %t195
  %t198 = add i64 %t197, 1
  %t199 = icmp sgt i64 %t195, %t196
  %t200 = select i1 %t199, i64 0, i64 %t198
  %t201 = add i64 %t194, %t200
  %t202 = sext i32 %a1.first.159 to i64
  %t203 = sext i32 %a1.last.161 to i64
  %t204 = sub i64 %t203, %t202
  %t205 = add i64 %t204, 1
  %t206 = icmp sgt i64 %t202, %t203
  %t207 = select i1 %t206, i64 0, i64 %t205
  %t208 = add i64 %t201, %t207
  %t209 = sext i32 %a1.first.165 to i64
  %t210 = sext i32 %a1.last.167 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = add i64 %t208, %t214
  %t216 = sext i32 %a1.first.171 to i64
  %t217 = sext i32 %a1.last.173 to i64
  %t218 = sub i64 %t217, %t216
  %t219 = add i64 %t218, 1
  %t220 = icmp sgt i64 %t216, %t217
  %t221 = select i1 %t220, i64 0, i64 %t219
  %t222 = add i64 %t215, %t221
  %t223 = icmp eq i64 %t180, 0
  %t224 = select i1 %t223, i32 %a1.first.141, i32 %a1.first.135  ; result low (null-left → right's low)
  %t225 = icmp eq i64 %t187, 0
  %t226 = select i1 %t225, i32 %a1.first.147, i32 %t224  ; result low (null-left → right's low)
  %t227 = icmp eq i64 %t194, 0
  %t228 = select i1 %t227, i32 %a1.first.153, i32 %t226  ; result low (null-left → right's low)
  %t229 = icmp eq i64 %t201, 0
  %t230 = select i1 %t229, i32 %a1.first.159, i32 %t228  ; result low (null-left → right's low)
  %t231 = icmp eq i64 %t208, 0
  %t232 = select i1 %t231, i32 %a1.first.165, i32 %t230  ; result low (null-left → right's low)
  %t233 = icmp eq i64 %t215, 0
  %t234 = select i1 %t233, i32 %a1.first.171, i32 %t232  ; result low (null-left → right's low)
  %t235 = sext i32 %t234 to i64
  %t236 = add i64 %t235, %t222
  %t237 = sub i64 %t236, 1  ; low + total_len - 1
  %t238 = sext i32 %a1.last.173 to i64
  %t239 = select i1 %t233, i64 %t238, i64 %t237  ; result high (null-left → right's high)
  %t240 = icmp ne i64 %t222, 0
  %t242 = sext i32 2147483647 to i64
  %t243 = icmp sgt i64 %t239, %t242
  %t244 = and i1 %t243, %t240  ; upper-bound check (non-null result)
  br i1 %t244, label %L33, label %L34, !prof !0
L33:
  br label %L24  ; catenation result upper bound exceeds index subtype
L34:
  %a.block.bytes = add i64 %t222, 8  ; bounds and elements together
  %a.bounds.246 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.247 = getelementptr i8, ptr %a.bounds.246, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.247, ptr %a.data.138, i64 %t180, i1 false)
  %t248 = getelementptr i8, ptr %a.data.247, i64 %t180
  call void @llvm.memcpy.p0.p0.i64(ptr %t248, ptr %a.data.144, i64 %t186, i1 false)
  %t249 = add i64 %t180, %t186  ; past operand 2
  %t250 = getelementptr i8, ptr %a.data.247, i64 %t249
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.150, i64 %t193, i1 false)
  %t251 = add i64 %t249, %t193  ; past operand 3
  %t252 = getelementptr i8, ptr %a.data.247, i64 %t251
  call void @llvm.memcpy.p0.p0.i64(ptr %t252, ptr %a.data.156, i64 %t200, i1 false)
  %t253 = add i64 %t251, %t200  ; past operand 4
  %t254 = getelementptr i8, ptr %a.data.247, i64 %t253
  call void @llvm.memcpy.p0.p0.i64(ptr %t254, ptr %a.data.162, i64 %t207, i1 false)
  %t255 = add i64 %t253, %t207  ; past operand 5
  %t256 = getelementptr i8, ptr %a.data.247, i64 %t255
  call void @llvm.memcpy.p0.p0.i64(ptr %t256, ptr %a.data.168, i64 %t214, i1 false)
  %t257 = add i64 %t255, %t214  ; past operand 6
  %t258 = getelementptr i8, ptr %a.data.247, i64 %t257
  call void @llvm.memcpy.p0.p0.i64(ptr %t258, ptr %a.data.174, i64 %t221, i1 false)
  %t259 = trunc i64 %t239 to i32
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.246, i32 0
  store i32 %t234, ptr %a1.first.addr.260
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.246, i32 1
  store i32 %t259, ptr %a1.last.addr.261
  %fat.data.262 = insertvalue {ptr, ptr} undef, ptr %a.data.247, 0
  %fat.263 = insertvalue {ptr, ptr} %fat.data.262, ptr %a.bounds.246, 1
  %a.bounds.264 = extractvalue {ptr, ptr} %fat.263, 1
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %a.bounds.264, i32 0
  %a1.first.266 = load i32, ptr %a1.first.addr.265
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.264, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %t271 = icmp sle i32 %a1.first.266, %a1.last.268
  %t272 = icmp slt i32 %a1.first.266, 1
  %t273 = icmp sgt i32 %a1.first.266, 2147483647
  %t274 = or i1 %t272, %t273  ; low bound outside index subtype
  %t275 = icmp slt i32 %a1.last.268, 1
  %t276 = icmp sgt i32 %a1.last.268, 2147483647
  %t277 = or i1 %t275, %t276  ; high bound outside index subtype
  %t278 = or i1 %t274, %t277
  %t279 = and i1 %t271, %t278  ; non-null dim bound outside index subtype
  br i1 %t279, label %L35, label %L36, !prof !0
L35:
  br label %L24  ; array bound outside target index subtype
L36:
  %a.data.280 = extractvalue {ptr, ptr} %fat.263, 0
  %a.bounds.281 = extractvalue {ptr, ptr} %fat.263, 1
  %a1.first.addr.282 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  %a1.first.283 = load i32, ptr %a1.first.addr.282
  %a1.last.addr.284 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  %a1.last.285 = load i32, ptr %a1.last.addr.284
  %t286 = sext i32 %a1.first.283 to i64
  %t287 = sext i32 %a1.last.285 to i64
  %t288 = sub i64 %t287, %t286
  %t289 = add i64 %t288, 1
  %t290 = icmp sgt i64 %t286, %t287
  %t291 = select i1 %t290, i64 0, i64 %t289
  %stack.now.292 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.293 = ptrtoint ptr %stack.now.292 to i64
  %frame.reaches.294 = sub i64 %stack.now.addr.293, %t291  ; where this frame reaches
  %stack.floor.295 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.296 = icmp ugt i64 %frame.reaches.294, %stack.floor.295
  br i1 %stack.fits.296, label %L38, label %L37, !prof !1  ; stack extent probe
L37:
  call void @__ada_stack_check(i64 %t291)  ; storage exhaustion check
  br label %L38
L38:
  %t297 = alloca i8, i64 %t291, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t297)
  call void @llvm.memcpy.p0.p0.i64(ptr %t297, ptr %a.data.280, i64 %t291, i1 false)
  %a1.first.addr.299 = getelementptr inbounds i32, ptr %a.bounds.slot.298, i32 0
  store i32 %a1.first.283, ptr %a1.first.addr.299
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.slot.298, i32 1
  store i32 %a1.last.285, ptr %a1.last.addr.300
  %fat.data.301 = insertvalue {ptr, ptr} undef, ptr %t297, 0
  %fat.302 = insertvalue {ptr, ptr} %fat.data.301, ptr %a.bounds.slot.298, 1
  store {ptr, ptr} %fat.302, ptr %claims_s12281
  ; [sparrow-jwt.adb:50:10]
  ; CALL Free
  ; apply Free (procedure)
  call void @sparrow__buffers__free_s2642611327(ptr %quoted_s12279)
  ; [sparrow-jwt.adb:51:10]
  ; RETURN from Sign_Subject
  ; apply Sign (function)
  %t305 = load {ptr, ptr}, ptr %claims_s12281
  %t306 = call {ptr, ptr} @sparrow__jwt__sign_s2615897632(ptr %using_s12250, {ptr, ptr} %t305)
  %a.data.307 = extractvalue {ptr, ptr} %t306, 0
  %a.bounds.308 = extractvalue {ptr, ptr} %t306, 1
  %a1.first.addr.309 = getelementptr inbounds i32, ptr %a.bounds.308, i32 0
  %a1.first.310 = load i32, ptr %a1.first.addr.309
  %a1.last.addr.311 = getelementptr inbounds i32, ptr %a.bounds.308, i32 1
  %a1.last.312 = load i32, ptr %a1.last.addr.311
  %t313 = sext i32 %a1.first.310 to i64
  %t314 = sext i32 %a1.last.312 to i64
  %t315 = sub i64 %t314, %t313
  %t316 = add i64 %t315, 1
  %t317 = icmp sgt i64 %t313, %t314
  %t318 = select i1 %t317, i64 0, i64 %t316
  %t319 = mul i64 %t318, 1
  %a.block.bytes.320 = add i64 %t319, 8  ; bounds and elements together
  %a.bounds.321 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.320)
  %a.data.322 = getelementptr i8, ptr %a.bounds.321, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.321, ptr %a.bounds.308, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.322, ptr %a.data.307, i64 %t319, i1 false)
  %fat.data.323 = insertvalue {ptr, ptr} undef, ptr %a.data.322, 0
  %fat.324 = insertvalue {ptr, ptr} %fat.data.323, ptr %a.bounds.321, 1
  ret {ptr, ptr} %fat.324
}

  ; [sparrow-jwt.adb:63:4]
  ; CONST Limit : i32

; ============================================================
; FUNCTION Seconds_Of
  ; [sparrow-jwt.adb:69:4]
; ============================================================
define ptr @sparrow__jwt__seconds_of_s2246764923({ptr, ptr} %p0) {
entry:
  %__frame_base = alloca i8, i64 32, align 16
  %position_s12289 = getelementptr i8, ptr %__frame_base, i64 16  ; Position in the activation record
  %negative_s12290 = alloca i8, align 4
  %significand_s12291 = alloca i64
  %scale_s12292 = alloca i32
  %exponent_s12293 = alloca i32
  %inexact_s12294 = alloca i8, align 4
  %seen_s12295 = alloca i8, align 4
  %magnitude_s12296 = alloca i64
  %below_s12303 = alloca i8, align 4
  %step_s12304 = alloca i32  ; loop parameter
  %step_s12305 = alloca i32  ; loop parameter
  ; Frame for nested function access
  %text_s12286 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %text_s12286
  ; [sparrow-jwt.adb:70:7]
  ; CONST Precision : i32
  ; [sparrow-jwt.adb:71:7]
  ; CONST Max_Scale : i32
  ; [sparrow-jwt.adb:72:7]
  ; VAR Position : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %position_s12289
  ; [sparrow-jwt.adb:73:7]
  ; VAR Negative : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %negative_s12290
  ; [sparrow-jwt.adb:74:7]
  ; VAR Significand : i64
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t8 = sext i32 %t7 to i64
  store i64 %t8, ptr %significand_s12291
  ; [sparrow-jwt.adb:75:7]
  ; VAR Scale : i32
  %t9 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t9, ptr %scale_s12292
  ; [sparrow-jwt.adb:76:7]
  ; VAR Exponent : i32
  %t10 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %exponent_s12293
  ; [sparrow-jwt.adb:77:7]
  ; VAR Inexact : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %inexact_s12294
  ; [sparrow-jwt.adb:78:7]
  ; VAR Seen : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %seen_s12295
  ; [sparrow-jwt.adb:79:7]
  ; VAR Magnitude : i64
  store i1 true, ptr @next_is_s12297.elab  ; Next_Is body elaborated
  store i1 true, ptr @digit_s12301.elab  ; Digit body elaborated
  store i1 true, ptr @is_digit_s12302.elab  ; Is_Digit body elaborated
  ; [sparrow-jwt.adb:100:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Is (function)
  %t13 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd7, 1
  %t16 = call i8 @next_is_s12297(ptr %__frame_base, {ptr, ptr} %fat)
  %t17 = icmp ne i8 %t16, 0
  br i1 %t17, label %L42, label %L43  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L42:
  ; [sparrow-jwt.adb:101:10]
  ; ASSIGN Negative :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %negative_s12290  ; assignment
  ; [sparrow-jwt.adb:102:10]
  ; ASSIGN Position :=
  %t20 = load i32, ptr %position_s12289
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L44, label %L45, !prof !0
L44:
  br label %L46
L46:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L45:
  %t30 = icmp sge i32 %t24, 0
  %t31 = icmp sle i32 %t24, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L48, label %L47, !prof !1
L47:
  br label %L46  ; bound check
L48:
  store i32 %t24, ptr %position_s12289  ; assignment
  br label %L41
L43:
  br label %L41
  ; -- END IF
L41:
  ; [sparrow-jwt.adb:105:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L49
  ; -- loop header (L49)
L49:
  ; -- WHILE condition
  %t34 = call i8 @is_digit_s12302(ptr %__frame_base)
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L50, label %L51  ; WHILE cond -> body/exit
  ; -- loop body (L50)
L50:
  ; [sparrow-jwt.adb:106:10]
  ; ASSIGN Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %seen_s12295  ; assignment
  ; [sparrow-jwt.adb:107:10]
  ; IF statement
  ; -- evaluate condition
  %t38 = load i64, ptr %significand_s12291
  %t40 = icmp slt i64 %t38, 100000000000000000
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L53, label %L54  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L53:
  ; [sparrow-jwt.adb:108:13]
  ; ASSIGN Significand :=
  %t43 = load i64, ptr %significand_s12291
  %t44 = add i32 0, 10
  %t46 = sext i32 %t44 to i64
  %t47 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t43, i64 %t46)
  %t48 = extractvalue {i64, i1} %t47, 0
  %t49 = extractvalue {i64, i1} %t47, 1
  br i1 %t49, label %L55, label %L56, !prof !0
L55:
  br label %L46  ; arithmetic overflow
L56:
  ; apply Long (type conversion)
  %t50 = call i32 @digit_s12301(ptr %__frame_base)
  ; bound check omitted: the operands confine the value to Long
  %t51 = sext i32 %t50 to i64
  %t53 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t48, i64 %t51)
  %t54 = extractvalue {i64, i1} %t53, 0
  %t55 = extractvalue {i64, i1} %t53, 1
  br i1 %t55, label %L57, label %L58, !prof !0
L57:
  br label %L46  ; arithmetic overflow
L58:
  store i64 %t54, ptr %significand_s12291  ; assignment
  br label %L52
L54:
  ; -- ELSE branch
  ; [sparrow-jwt.adb:110:13]
  ; ASSIGN Scale :=
  %t58 = load i32, ptr %scale_s12292, !range !7
  %t59 = add i32 0, 1
  %t61 = add nsw i32 %t58, %t59  ; wrapping here is erroneous or impossible
  %t63 = icmp slt i32 %t61, 100000
  %t57 = select i1 %t63, i32 %t61, i32 100000  ; 'MIN
  %t67 = icmp sge i32 %t57, -200000
  %t68 = icmp sle i32 %t57, 200000
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L60, label %L59, !prof !1
L59:
  br label %L46  ; bound check
L60:
  store i32 %t57, ptr %scale_s12292  ; assignment
  ; [sparrow-jwt.adb:111:13]
  ; ASSIGN Inexact :=
  %t70 = load i8, ptr %inexact_s12294, !range !8
  %t71 = icmp ne i8 %t70, 0
  br label %Lorelse_check63
Lorelse_check63:
  br i1 %t71, label %Lorelse_done62, label %Lorelse_right61
Lorelse_right61:
  %t72 = call i32 @digit_s12301(ptr %__frame_base)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br label %Lorelse_merge64
Lorelse_merge64:
  br label %Lorelse_done62
Lorelse_done62:
  %t77 = phi i1 [ true, %Lorelse_check63 ], [ %t76, %Lorelse_merge64 ]
  %t78 = zext i1 %t77 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t78, ptr %inexact_s12294  ; assignment
  br label %L52
  ; -- END IF
L52:
  ; [sparrow-jwt.adb:113:10]
  ; ASSIGN Position :=
  %t80 = load i32, ptr %position_s12289
  %t81 = add i32 0, 1
  %t83 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t80, i32 %t81)
  %t84 = extractvalue {i32, i1} %t83, 0
  %t85 = extractvalue {i32, i1} %t83, 1
  br i1 %t85, label %L65, label %L66, !prof !0
L65:
  br label %L46  ; arithmetic overflow
L66:
  %t89 = icmp sge i32 %t84, 0
  %t90 = icmp sle i32 %t84, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L68, label %L67, !prof !1
L67:
  br label %L46  ; bound check
L68:
  store i32 %t84, ptr %position_s12289  ; assignment
  ; -- back to loop header
  br label %L49
  ; -- END LOOP (L51)
L51:
  ; [sparrow-jwt.adb:116:7]
  ; IF statement
  ; -- evaluate condition
  %t92 = load i8, ptr %seen_s12295, !range !8
  %t94 = icmp ne i8 %t92, 0
  %t95 = xor i1 %t94, 1
  %t93 = zext i1 %t95 to i8
  %t96 = icmp ne i8 %t93, 0
  br i1 %t96, label %L70, label %L71  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L70:
  ; [sparrow-jwt.adb:117:10]
  ; RETURN from Seconds_Of
  %t97 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t98 = getelementptr i8, ptr %t97, i64 0  ; field
  store i8 0, ptr %t98
  ret ptr %t97
L71:
  br label %L69
  ; -- END IF
L69:
  ; [sparrow-jwt.adb:120:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Is (function)
  %t100 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.101 = insertvalue {ptr, ptr} undef, ptr %t100, 0
  %fat.102 = insertvalue {ptr, ptr} %fat.data.101, ptr @.bnd8, 1
  %t103 = call i8 @next_is_s12297(ptr %__frame_base, {ptr, ptr} %fat.102)
  %t104 = icmp ne i8 %t103, 0
  br i1 %t104, label %L73, label %L74  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L73:
  ; [sparrow-jwt.adb:121:10]
  ; ASSIGN Position :=
  %t105 = load i32, ptr %position_s12289
  %t106 = add i32 0, 1
  %t108 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t105, i32 %t106)
  %t109 = extractvalue {i32, i1} %t108, 0
  %t110 = extractvalue {i32, i1} %t108, 1
  br i1 %t110, label %L75, label %L76, !prof !0
L75:
  br label %L46  ; arithmetic overflow
L76:
  %t114 = icmp sge i32 %t109, 0
  %t115 = icmp sle i32 %t109, 2147483647
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L78, label %L77, !prof !1
L77:
  br label %L46  ; bound check
L78:
  store i32 %t109, ptr %position_s12289  ; assignment
  ; [sparrow-jwt.adb:122:10]
  ; IF statement
  ; -- evaluate condition
  %t117 = call i8 @is_digit_s12302(ptr %__frame_base)
  %t119 = icmp ne i8 %t117, 0
  %t120 = xor i1 %t119, 1
  %t118 = zext i1 %t120 to i8
  %t121 = icmp ne i8 %t118, 0
  br i1 %t121, label %L80, label %L81  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L80:
  ; [sparrow-jwt.adb:123:13]
  ; RETURN from Seconds_Of
  %t122 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t123 = getelementptr i8, ptr %t122, i64 0  ; field
  store i8 0, ptr %t123
  ret ptr %t122
L81:
  br label %L79
  ; -- END IF
L79:
  ; [sparrow-jwt.adb:125:10]
  ; LOOP (anonymous)
  %iteration.mark.125 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L82
  ; -- loop header (L82)
L82:
  ; -- WHILE condition
  %t126 = call i8 @is_digit_s12302(ptr %__frame_base)
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L83, label %L84  ; WHILE cond -> body/exit
  ; -- loop body (L83)
L83:
  ; [sparrow-jwt.adb:126:13]
  ; IF statement
  ; -- evaluate condition
  %t128 = load i64, ptr %significand_s12291
  %t130 = icmp slt i64 %t128, 100000000000000000
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br label %Landthen_check88
Landthen_check88:
  br i1 %t132, label %Landthen_right86, label %Landthen_done87
Landthen_right86:
  %t133 = load i32, ptr %scale_s12292, !range !7
  %t137 = sub nsw i32 0, 100000  ; wrapping here is erroneous or impossible
  %t138 = icmp sgt i32 %t133, %t137
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br label %Landthen_merge89
Landthen_merge89:
  br label %Landthen_done87
Landthen_done87:
  %t141 = phi i1 [ false, %Landthen_check88 ], [ %t140, %Landthen_merge89 ]
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br i1 %t143, label %L90, label %L91  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L90:
  ; [sparrow-jwt.adb:127:16]
  ; ASSIGN Significand :=
  %t144 = load i64, ptr %significand_s12291
  %t145 = add i32 0, 10
  %t147 = sext i32 %t145 to i64
  %t148 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t144, i64 %t147)
  %t149 = extractvalue {i64, i1} %t148, 0
  %t150 = extractvalue {i64, i1} %t148, 1
  br i1 %t150, label %L92, label %L93, !prof !0
L92:
  br label %L46  ; arithmetic overflow
L93:
  ; apply Long (type conversion)
  %t151 = call i32 @digit_s12301(ptr %__frame_base)
  ; bound check omitted: the operands confine the value to Long
  %t152 = sext i32 %t151 to i64
  %t154 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t149, i64 %t152)
  %t155 = extractvalue {i64, i1} %t154, 0
  %t156 = extractvalue {i64, i1} %t154, 1
  br i1 %t156, label %L94, label %L95, !prof !0
L94:
  br label %L46  ; arithmetic overflow
L95:
  store i64 %t155, ptr %significand_s12291  ; assignment
  ; [sparrow-jwt.adb:128:16]
  ; ASSIGN Scale :=
  %t158 = load i32, ptr %scale_s12292, !range !7
  %t159 = add i32 0, 1
  %t161 = sub nsw i32 %t158, %t159  ; wrapping here is erroneous or impossible
  %t165 = icmp sge i32 %t161, -200000
  %t166 = icmp sle i32 %t161, 200000
  %t167 = and i1 %t165, %t166
  br i1 %t167, label %L97, label %L96, !prof !1
L96:
  br label %L46  ; bound check
L97:
  store i32 %t161, ptr %scale_s12292  ; assignment
  br label %L85
L91:
  ; -- ELSE branch
  ; [sparrow-jwt.adb:130:16]
  ; ASSIGN Inexact :=
  %t168 = load i8, ptr %inexact_s12294, !range !8
  %t169 = icmp ne i8 %t168, 0
  br label %Lorelse_check100
Lorelse_check100:
  br i1 %t169, label %Lorelse_done99, label %Lorelse_right98
Lorelse_right98:
  %t170 = call i32 @digit_s12301(ptr %__frame_base)
  %t171 = add i32 0, 0
  %t172 = icmp ne i32 %t170, %t171
  %t173 = zext i1 %t172 to i8
  %t174 = icmp ne i8 %t173, 0
  br label %Lorelse_merge101
Lorelse_merge101:
  br label %Lorelse_done99
Lorelse_done99:
  %t175 = phi i1 [ true, %Lorelse_check100 ], [ %t174, %Lorelse_merge101 ]
  %t176 = zext i1 %t175 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t176, ptr %inexact_s12294  ; assignment
  br label %L85
  ; -- END IF
L85:
  ; [sparrow-jwt.adb:132:13]
  ; ASSIGN Position :=
  %t178 = load i32, ptr %position_s12289
  %t179 = add i32 0, 1
  %t181 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t178, i32 %t179)
  %t182 = extractvalue {i32, i1} %t181, 0
  %t183 = extractvalue {i32, i1} %t181, 1
  br i1 %t183, label %L102, label %L103, !prof !0
L102:
  br label %L46  ; arithmetic overflow
L103:
  %t187 = icmp sge i32 %t182, 0
  %t188 = icmp sle i32 %t182, 2147483647
  %t189 = and i1 %t187, %t188
  br i1 %t189, label %L105, label %L104, !prof !1
L104:
  br label %L46  ; bound check
L105:
  store i32 %t182, ptr %position_s12289  ; assignment
  ; -- back to loop header
  br label %L82
  ; -- END LOOP (L84)
L84:
  br label %L72
L74:
  br label %L72
  ; -- END IF
L72:
  ; [sparrow-jwt.adb:136:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Next_Is (function)
  %t190 = getelementptr [2 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd9, 1
  %t193 = call i8 @next_is_s12297(ptr %__frame_base, {ptr, ptr} %fat.192)
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L107, label %L108  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L107:
  ; [sparrow-jwt.adb:137:10]
  ; ASSIGN Position :=
  %t195 = load i32, ptr %position_s12289
  %t196 = add i32 0, 1
  %t198 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t195, i32 %t196)
  %t199 = extractvalue {i32, i1} %t198, 0
  %t200 = extractvalue {i32, i1} %t198, 1
  br i1 %t200, label %L109, label %L110, !prof !0
L109:
  br label %L46  ; arithmetic overflow
L110:
  %t204 = icmp sge i32 %t199, 0
  %t205 = icmp sle i32 %t199, 2147483647
  %t206 = and i1 %t204, %t205
  br i1 %t206, label %L112, label %L111, !prof !1
L111:
  br label %L46  ; bound check
L112:
  store i32 %t199, ptr %position_s12289  ; assignment
  ; [sparrow-jwt.adb:138:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-jwt.adb:139:13]
  ; CONST Below : i8
  ; apply Next_Is (function)
  %t207 = getelementptr [1 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %t207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr @.bnd10, 1
  %t210 = call i8 @next_is_s12297(ptr %__frame_base, {ptr, ptr} %fat.209)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t210, ptr %below_s12303
  ; [sparrow-jwt.adb:141:13]
  ; IF statement
  ; -- evaluate condition
  %t211 = load i8, ptr %below_s12303, !range !8
  %t212 = icmp ne i8 %t211, 0
  br label %Lorelse_check116
Lorelse_check116:
  br i1 %t212, label %Lorelse_done115, label %Lorelse_right114
Lorelse_right114:
  ; apply Next_Is (function)
  %t213 = getelementptr [1 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd11, 1
  %t216 = call i8 @next_is_s12297(ptr %__frame_base, {ptr, ptr} %fat.215)
  %t217 = icmp ne i8 %t216, 0
  br label %Lorelse_merge117
Lorelse_merge117:
  br label %Lorelse_done115
Lorelse_done115:
  %t218 = phi i1 [ true, %Lorelse_check116 ], [ %t217, %Lorelse_merge117 ]
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L118, label %L119  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L118:
  ; [sparrow-jwt.adb:142:16]
  ; ASSIGN Position :=
  %t221 = load i32, ptr %position_s12289
  %t222 = add i32 0, 1
  %t224 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t221, i32 %t222)
  %t225 = extractvalue {i32, i1} %t224, 0
  %t226 = extractvalue {i32, i1} %t224, 1
  br i1 %t226, label %L120, label %L121, !prof !0
L120:
  br label %L46  ; arithmetic overflow
L121:
  %t230 = icmp sge i32 %t225, 0
  %t231 = icmp sle i32 %t225, 2147483647
  %t232 = and i1 %t230, %t231
  br i1 %t232, label %L123, label %L122, !prof !1
L122:
  br label %L46  ; bound check
L123:
  store i32 %t225, ptr %position_s12289  ; assignment
  br label %L113
L119:
  br label %L113
  ; -- END IF
L113:
  ; [sparrow-jwt.adb:144:13]
  ; IF statement
  ; -- evaluate condition
  %t233 = call i8 @is_digit_s12302(ptr %__frame_base)
  %t235 = icmp ne i8 %t233, 0
  %t236 = xor i1 %t235, 1
  %t234 = zext i1 %t236 to i8
  %t237 = icmp ne i8 %t234, 0
  br i1 %t237, label %L125, label %L126  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L125:
  ; [sparrow-jwt.adb:145:16]
  ; RETURN from Seconds_Of
  %t238 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t239 = getelementptr i8, ptr %t238, i64 0  ; field
  store i8 0, ptr %t239
  ret ptr %t238
L126:
  br label %L124
  ; -- END IF
L124:
  ; [sparrow-jwt.adb:147:13]
  ; LOOP (anonymous)
  %iteration.mark.241 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L127
  ; -- loop header (L127)
L127:
  ; -- WHILE condition
  %t242 = call i8 @is_digit_s12302(ptr %__frame_base)
  %t243 = icmp ne i8 %t242, 0
  br i1 %t243, label %L128, label %L129  ; WHILE cond -> body/exit
  ; -- loop body (L128)
L128:
  ; [sparrow-jwt.adb:148:16]
  ; ASSIGN Exponent :=
  %t245 = load i32, ptr %exponent_s12293, !range !9
  %t246 = add i32 0, 10
  %t248 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t245, i32 %t246)
  %t249 = extractvalue {i32, i1} %t248, 0
  %t250 = extractvalue {i32, i1} %t248, 1
  br i1 %t250, label %L130, label %L131, !prof !0
L130:
  br label %L46  ; arithmetic overflow
L131:
  %t251 = call i32 @digit_s12301(ptr %__frame_base)
  %t253 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t249, i32 %t251)
  %t254 = extractvalue {i32, i1} %t253, 0
  %t255 = extractvalue {i32, i1} %t253, 1
  br i1 %t255, label %L132, label %L133, !prof !0
L132:
  br label %L46  ; arithmetic overflow
L133:
  %t257 = icmp slt i32 %t254, 100000
  %t244 = select i1 %t257, i32 %t254, i32 100000  ; 'MIN
  %t261 = icmp sge i32 %t244, 0
  %t262 = icmp sle i32 %t244, 2147483647
  %t263 = and i1 %t261, %t262
  br i1 %t263, label %L135, label %L134, !prof !1
L134:
  br label %L46  ; bound check
L135:
  store i32 %t244, ptr %exponent_s12293  ; assignment
  ; [sparrow-jwt.adb:149:16]
  ; ASSIGN Position :=
  %t264 = load i32, ptr %position_s12289
  %t265 = add i32 0, 1
  %t267 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t264, i32 %t265)
  %t268 = extractvalue {i32, i1} %t267, 0
  %t269 = extractvalue {i32, i1} %t267, 1
  br i1 %t269, label %L136, label %L137, !prof !0
L136:
  br label %L46  ; arithmetic overflow
L137:
  %t273 = icmp sge i32 %t268, 0
  %t274 = icmp sle i32 %t268, 2147483647
  %t275 = and i1 %t273, %t274
  br i1 %t275, label %L139, label %L138, !prof !1
L138:
  br label %L46  ; bound check
L139:
  store i32 %t268, ptr %position_s12289  ; assignment
  ; -- back to loop header
  br label %L127
  ; -- END LOOP (L129)
L129:
  ; [sparrow-jwt.adb:151:13]
  ; ASSIGN Scale :=
  ; [sparrow-jwt.adb:151:23]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t276 = load i8, ptr %below_s12303, !range !8
  %t277 = icmp ne i8 %t276, 0
  br i1 %t277, label %L141, label %L142  ; IF expression condition
L141:
  %t278 = load i32, ptr %scale_s12292, !range !7
  %t279 = load i32, ptr %exponent_s12293, !range !9
  %t281 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t278, i32 %t279)
  %t282 = extractvalue {i32, i1} %t281, 0
  %t283 = extractvalue {i32, i1} %t281, 1
  br i1 %t283, label %L143, label %L144, !prof !0
L143:
  br label %L46  ; arithmetic overflow
L144:
  br label %L145
L145:
  br label %L140
L142:
  %t284 = load i32, ptr %scale_s12292, !range !7
  %t285 = load i32, ptr %exponent_s12293, !range !9
  %t287 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t284, i32 %t285)
  %t288 = extractvalue {i32, i1} %t287, 0
  %t289 = extractvalue {i32, i1} %t287, 1
  br i1 %t289, label %L146, label %L147, !prof !0
L146:
  br label %L46  ; arithmetic overflow
L147:
  br label %L148
L148:
  br label %L140
L140:
  %t290 = phi i32 [ %t282, %L145 ], [ %t288, %L148 ]
  store i32 %t290, ptr %scale_s12292  ; assignment
  br label %L106
L108:
  br label %L106
  ; -- END IF
L106:
  ; [sparrow-jwt.adb:155:7]
  ; IF statement
  ; -- evaluate condition
  %t292 = load i32, ptr %position_s12289
  %t294 = load {ptr, ptr}, ptr %text_s12286
  %a.bounds = extractvalue {ptr, ptr} %t294, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t300 = sext i32 %a1.first to i64
  %t301 = sext i32 %a1.last to i64
  %t302 = sub i64 %t301, %t300
  %t303 = add i64 %t302, 1
  %t304 = icmp sgt i64 %t300, %t301
  %t305 = select i1 %t304, i64 0, i64 %t303
  %t307 = sext i32 %t292 to i64
  %t306 = icmp ne i64 %t307, %t305
  %t308 = zext i1 %t306 to i8
  %t309 = icmp ne i8 %t308, 0
  br i1 %t309, label %L150, label %L151  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L150:
  ; [sparrow-jwt.adb:156:10]
  ; RETURN from Seconds_Of
  %t310 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t311 = getelementptr i8, ptr %t310, i64 0  ; field
  store i8 0, ptr %t311
  ret ptr %t310
L151:
  br label %L149
  ; -- END IF
L149:
  ; [sparrow-jwt.adb:159:7]
  ; ASSIGN Magnitude :=
  %t313 = load i64, ptr %significand_s12291
  ; bound check omitted: the operands confine the value to Long
  store i64 %t313, ptr %magnitude_s12296  ; assignment
  ; [sparrow-jwt.adb:160:7]
  ; IF statement
  ; -- evaluate condition
  %t315 = load i32, ptr %scale_s12292, !range !7
  %t316 = add i32 0, 0
  %t317 = icmp sgt i32 %t315, %t316
  %t318 = zext i1 %t317 to i8
  %t319 = icmp ne i8 %t318, 0
  br i1 %t319, label %L153, label %L154  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L153:
  ; [sparrow-jwt.adb:161:10]
  ; FOR Step IN  ... LOOP
  ; -- storage for loop parameter Step
  ; -- compute range bounds
  %t320 = add i32 0, 1
  %t321 = load i32, ptr %scale_s12292, !range !7
  ; -- loop.entry: no iteration at all if the range is null
  %Step.range.null = icmp sgt i32 %t320, %t321
  br i1 %Step.range.null, label %L158, label %L155, !prof !5  ; -> loop.exit / loop.init
L155:
  store i32 %t320, ptr %step_s12304
  %iteration.mark.323 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L156
L156:
  %t324 = load i32, ptr %step_s12304
  ; [sparrow-jwt.adb:162:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t325 = load i64, ptr %magnitude_s12296
  %t326 = add i32 0, 0
  %t328 = sext i32 %t326 to i64
  %t327 = icmp eq i64 %t325, %t328
  %t329 = zext i1 %t327 to i8
  %t330 = icmp ne i8 %t329, 0
  br label %Lorelse_check161
Lorelse_check161:
  br i1 %t330, label %Lorelse_done160, label %Lorelse_right159
Lorelse_right159:
  %t331 = load i64, ptr %magnitude_s12296
  %t333 = icmp sgt i64 %t331, 1000000000000000
  %t334 = zext i1 %t333 to i8
  %t335 = icmp ne i8 %t334, 0
  br label %Lorelse_merge162
Lorelse_merge162:
  br label %Lorelse_done160
Lorelse_done160:
  %t336 = phi i1 [ true, %Lorelse_check161 ], [ %t335, %Lorelse_merge162 ]
  %t337 = zext i1 %t336 to i8
  %t338 = icmp ne i8 %t337, 0
  br i1 %t338, label %L158, label %L163
L163:
  ; [sparrow-jwt.adb:163:13]
  ; ASSIGN Magnitude :=
  %t339 = load i64, ptr %magnitude_s12296
  %t340 = add i32 0, 10
  %t342 = sext i32 %t340 to i64
  %t343 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t339, i64 %t342)
  %t344 = extractvalue {i64, i1} %t343, 0
  %t345 = extractvalue {i64, i1} %t343, 1
  br i1 %t345, label %L164, label %L165, !prof !0
L164:
  br label %L46  ; arithmetic overflow
L165:
  store i64 %t344, ptr %magnitude_s12296  ; assignment
  br label %L157
L157:
  %Step.at.last = icmp eq i32 %t324, %t321
  br i1 %Step.at.last, label %L158, label %L166  ; -> loop.exit / loop.inc
L166:
  %t348 = add nsw i32 %t324, 1
  store i32 %t348, ptr %step_s12304
  br label %L156
L158:
  br label %L152
L154:
  ; -- ELSE branch
  ; [sparrow-jwt.adb:166:10]
  ; FOR Step IN  ... LOOP
  ; -- storage for loop parameter Step
  ; -- compute range bounds
  %t349 = add i32 0, 1
  %t350 = load i32, ptr %scale_s12292, !range !7
  %t353 = sub nsw i32 0, %t350  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Step.range.null.354 = icmp sgt i32 %t349, %t353
  br i1 %Step.range.null.354, label %L170, label %L167, !prof !5  ; -> loop.exit / loop.init
L167:
  store i32 %t349, ptr %step_s12305
  %iteration.mark.355 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L168
L168:
  %t356 = load i32, ptr %step_s12305
  ; [sparrow-jwt.adb:167:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t357 = load i64, ptr %magnitude_s12296
  %t358 = add i32 0, 0
  %t360 = sext i32 %t358 to i64
  %t359 = icmp eq i64 %t357, %t360
  %t361 = zext i1 %t359 to i8
  %t362 = icmp ne i8 %t361, 0
  br i1 %t362, label %L170, label %L171
L171:
  ; [sparrow-jwt.adb:168:13]
  ; ASSIGN Inexact :=
  %t363 = load i8, ptr %inexact_s12294, !range !8
  %t364 = icmp ne i8 %t363, 0
  br label %Lorelse_check174
Lorelse_check174:
  br i1 %t364, label %Lorelse_done173, label %Lorelse_right172
Lorelse_right172:
  %t365 = load i64, ptr %magnitude_s12296
  %t366 = add i32 0, 10
  %t368 = sext i32 %t366 to i64
  %t369 = ashr i64 %t365, 63  ; all ones when the dividend is negative
  %t370 = xor i64 %t365, %t369  ; reflect a negative dividend
  %t371 = udiv i64 %t370, 10
  %t372 = xor i64 %t371, %t369  ; floor quotient
  %t373 = mul i64 %t372, 10
  %t367 = sub i64 %t365, %t373
  %t374 = add i32 0, 0
  %t376 = sext i32 %t374 to i64
  %t375 = icmp ne i64 %t367, %t376
  %t377 = zext i1 %t375 to i8
  %t378 = icmp ne i8 %t377, 0
  br label %Lorelse_merge175
Lorelse_merge175:
  br label %Lorelse_done173
Lorelse_done173:
  %t379 = phi i1 [ true, %Lorelse_check174 ], [ %t378, %Lorelse_merge175 ]
  %t380 = zext i1 %t379 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t380, ptr %inexact_s12294  ; assignment
  ; [sparrow-jwt.adb:169:13]
  ; ASSIGN Magnitude :=
  %t382 = load i64, ptr %magnitude_s12296
  %t383 = add i32 0, 10
  %t385 = sext i32 %t383 to i64
  %t384 = sdiv i64 %t382, %t385
  ; bound check omitted: the operands confine the value to Long
  store i64 %t384, ptr %magnitude_s12296  ; assignment
  br label %L169
L169:
  %Step.at.last.387 = icmp eq i32 %t356, %t353
  br i1 %Step.at.last.387, label %L170, label %L176  ; -> loop.exit / loop.inc
L176:
  %t388 = add nsw i32 %t356, 1
  store i32 %t388, ptr %step_s12305
  br label %L168
L170:
  br label %L152
  ; -- END IF
L152:
  ; [sparrow-jwt.adb:173:7]
  ; IF statement
  ; -- evaluate condition
  %t389 = load i64, ptr %magnitude_s12296
  %t391 = icmp sge i64 %t389, 1000000000000000
  %t392 = zext i1 %t391 to i8
  %t393 = icmp ne i8 %t392, 0
  br i1 %t393, label %L178, label %L179  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L178:
  ; [sparrow-jwt.adb:174:10]
  ; RETURN from Seconds_Of
  %t394 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t395 = getelementptr i8, ptr %t394, i64 0  ; field
  store i8 1, ptr %t395
  %t397 = getelementptr i8, ptr %t394, i64 1  ; field
  ; [sparrow-jwt.adb:174:45]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t398 = load i8, ptr %negative_s12290, !range !8
  %t399 = icmp ne i8 %t398, 0
  br i1 %t399, label %L181, label %L182  ; IF expression condition
L181:
  %t403 = sub nsw i64 0, 1000000000000000  ; wrapping here is erroneous or impossible
  br label %L183
L183:
  br label %L180
L182:
  br label %L184
L184:
  br label %L180
L180:
  %t405 = phi i64 [ %t403, %L183 ], [ 1000000000000000, %L184 ]
  store i64 %t405, ptr %t397
  ret ptr %t394

  ; -- ELSIF #1
  ; [sparrow-jwt.adb:175:7]
L179:
  %t406 = load i8, ptr %negative_s12290, !range !8
  %t407 = icmp ne i8 %t406, 0
  br i1 %t407, label %L185, label %L186  ; ELSIF cond
L185:
  ; [sparrow-jwt.adb:176:10]
  ; RETURN from Seconds_Of
  %t408 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t409 = getelementptr i8, ptr %t408, i64 0  ; field
  store i8 1, ptr %t409
  %t411 = getelementptr i8, ptr %t408, i64 1  ; field
  ; apply Unix_Seconds (type conversion)
  %t412 = load i64, ptr %magnitude_s12296
  %t415 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t412)
  %t416 = extractvalue {i64, i1} %t415, 0
  %t417 = extractvalue {i64, i1} %t415, 1
  br i1 %t417, label %L187, label %L188, !prof !0
L187:
  br label %L46  ; arithmetic overflow
L188:
  ; [sparrow-jwt.adb:176:72]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t418 = load i8, ptr %inexact_s12294, !range !8
  %t419 = icmp ne i8 %t418, 0
  br i1 %t419, label %L190, label %L191  ; IF expression condition
L190:
  %t420 = add i32 0, 1
  br label %L192
L192:
  br label %L189
L191:
  %t421 = add i32 0, 0
  br label %L193
L193:
  br label %L189
L189:
  %t422 = phi i32 [ %t420, %L192 ], [ %t421, %L193 ]
  %t424 = sext i32 %t422 to i64
  %t425 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t416, i64 %t424)
  %t426 = extractvalue {i64, i1} %t425, 0
  %t427 = extractvalue {i64, i1} %t425, 1
  br i1 %t427, label %L194, label %L195, !prof !0
L194:
  br label %L46  ; arithmetic overflow
L195:
  store i64 %t426, ptr %t411
  ret ptr %t408
L186:
  ; -- ELSE branch
  ; [sparrow-jwt.adb:178:10]
  ; RETURN from Seconds_Of
  %t428 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t429 = getelementptr i8, ptr %t428, i64 0  ; field
  store i8 1, ptr %t429
  %t431 = getelementptr i8, ptr %t428, i64 1  ; field
  ; apply Unix_Seconds (type conversion)
  %t432 = load i64, ptr %magnitude_s12296
  ; bound check omitted: the operands confine the value to Unix_Seconds
  store i64 %t432, ptr %t431
  ret ptr %t428
  ; -- END IF
L177:
  br label %L196
L196:
  %t433 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t433)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Is_Digit (nested)
  ; [sparrow-jwt.adb:98:7]
; ============================================================
define internal i8 @is_digit_s12302(ptr %__parent_frame) inlinehint {
entry:
  %__frame.text_s12286 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.position_s12289 = getelementptr i8, ptr %__parent_frame, i64 16
  ; [sparrow-jwt.adb:98:67]
  ; RETURN from Is_Digit
  %t5 = load i32, ptr %__frame.position_s12289
  %t7 = load {ptr, ptr}, ptr %__frame.text_s12286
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
  %t20 = sext i32 %t5 to i64
  %t19 = icmp slt i64 %t20, %t18
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check201
Landthen_check201:
  br i1 %t22, label %Landthen_right199, label %Landthen_done200
Landthen_right199:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %t35 = load i32, ptr %__frame.position_s12289
  %t37 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.34, i32 %t35)
  %t38 = extractvalue {i32, i1} %t37, 0
  %t39 = extractvalue {i32, i1} %t37, 1
  br i1 %t39, label %L202, label %L203, !prof !0
L202:
  br label %L204
L204:
  %t40 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t40)  ; arithmetic overflow
  unreachable
L203:
  %a.last = sext i32 %t38 to i64
  %t42 = sext i32 %a1.first.27 to i64
  %t43 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t42  ; index - first
  %t45 = sub i64 %t43, %t42
  %t46 = add i64 %t45, 1
  %t47 = icmp slt i64 %t46, 1
  %index.room = select i1 %t47, i64 0, i64 %t46  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L205, label %L206, !prof !0
L205:
  br label %L204  ; index check failed
L206:
  %t50 = sext i32 %t38 to i64
  %t51 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t50, %t51  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t55 = add i8 0, 48
  %t56 = add i8 0, 57
  %t57 = zext i8 %a.elt to i32
  %t58 = zext i8 %t55 to i32
  %t59 = zext i8 %t56 to i32
  %t60 = icmp sge i32 %t57, %t58
  %t61 = icmp sle i32 %t57, %t59
  %t62 = and i1 %t60, %t61
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Landthen_merge207
Landthen_merge207:
  br label %Landthen_done200
Landthen_done200:
  %t65 = phi i1 [ false, %Landthen_check201 ], [ %t64, %Landthen_merge207 ]
  %t66 = zext i1 %t65 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t66
}


; ============================================================
; FUNCTION Digit (nested)
  ; [sparrow-jwt.adb:92:7]
; ============================================================
define internal i32 @digit_s12301(ptr %__parent_frame) inlinehint {
entry:
  %__frame.text_s12286 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.position_s12289 = getelementptr i8, ptr %__parent_frame, i64 16
  ; [sparrow-jwt.adb:92:81]
  ; RETURN from Digit
  ; apply Text (symbol)
  %t6 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.bounds.15 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.16 = getelementptr inbounds i32, ptr %a.bounds.15, i32 0
  %a1.first.17 = load i32, ptr %a1.first.addr.16
  %t18 = load i32, ptr %__frame.position_s12289
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.17, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L210, label %L211, !prof !0
L210:
  br label %L212
L212:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; arithmetic overflow
  unreachable
L211:
  %a.last = sext i32 %t21 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L213, label %L214, !prof !0
L213:
  br label %L212  ; index check failed
L214:
  %t33 = sext i32 %t21 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t38 = zext i8 %a.elt to i32
  %t40 = add i8 0, 48
  %t41 = zext i8 %t40 to i32
  %t43 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t38, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L215, label %L216, !prof !0
L215:
  br label %L212  ; arithmetic overflow
L216:
  %t48 = icmp sge i32 %t44, 0
  %t49 = icmp sle i32 %t44, 2147483647
  %t50 = and i1 %t48, %t49
  br i1 %t50, label %L218, label %L217, !prof !1
L217:
  br label %L212  ; bound check
L218:
  ret i32 %t44
}


; ============================================================
; FUNCTION Next_Is (nested)
  ; [sparrow-jwt.adb:85:7]
; ============================================================
define internal i8 @next_is_s12297(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %symbols_s12298 = alloca {ptr, ptr}
  %t24 = alloca i8
  %symbol__component_s12341 = alloca ptr  ; the component this iteration names
  %t25 = alloca i64  ; which component the iteration is at
  %__frame.text_s12286 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.position_s12289 = getelementptr i8, ptr %__parent_frame, i64 16
  store {ptr, ptr} %p0, ptr %symbols_s12298
  ; [sparrow-jwt.adb:86:33]
  ; RETURN from Next_Is
  %t5 = load i32, ptr %__frame.position_s12289
  %t7 = load {ptr, ptr}, ptr %__frame.text_s12286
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
  %t20 = sext i32 %t5 to i64
  %t19 = icmp slt i64 %t20, %t18
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check223
Landthen_check223:
  br i1 %t22, label %Landthen_right221, label %Landthen_done222
Landthen_right221:
  ; [sparrow-jwt.adb:86:43]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t24
  ; [sparrow-jwt.adb:86:43]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t26 = load {ptr, ptr}, ptr %symbols_s12298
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
  br i1 %Symbol.none, label %L229, label %L226, !prof !5  ; -> loop.exit / loop.init
L226:
  store i64 0, ptr %t25
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L227
L227:
  %t43 = load i64, ptr %t25
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t43  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12341  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  ; apply Text (symbol)
  %t45 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.data.46 = extractvalue {ptr, ptr} %t45, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t53 = load {ptr, ptr}, ptr %__frame.text_s12286
  %a.bounds.54 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %t57 = load i32, ptr %__frame.position_s12289
  %t59 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.56, i32 %t57)
  %t60 = extractvalue {i32, i1} %t59, 0
  %t61 = extractvalue {i32, i1} %t59, 1
  br i1 %t61, label %L230, label %L231, !prof !0
L230:
  br label %L232
L232:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; arithmetic overflow
  unreachable
L231:
  %a.last = sext i32 %t60 to i64
  %t64 = sext i32 %a1.first.49 to i64
  %t65 = sext i32 %a1.last.51 to i64
  %index.offset = sub i64 %a.last, %t64  ; index - first
  %t67 = sub i64 %t65, %t64
  %t68 = add i64 %t67, 1
  %t69 = icmp slt i64 %t68, 1
  %index.room = select i1 %t69, i64 0, i64 %t68  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L233, label %L234, !prof !0
L233:
  br label %L232  ; index check failed
L234:
  %t72 = sext i32 %t60 to i64
  %t73 = sext i32 %a1.first.49 to i64
  %elt.offset = sub nsw i64 %t72, %t73  ; index - A'FIRST
  %a.elt.addr.75 = getelementptr inbounds i8, ptr %a.data.46, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.75  ; A (I)
  %t78 = load ptr, ptr %symbol__component_s12341  ; renamed address
  %t77 = load i8, ptr %t78
  %t79 = icmp eq i8 %a.elt, %t77
  %t80 = zext i1 %t79 to i8
  %t81 = icmp ne i8 %t80, 0
  br i1 %t81, label %L236, label %L235  ; the predicate decides / the domain goes on
L236:
  br label %L225
L235:
  br label %L228
L228:
  %t82 = icmp eq i64 %t43, %Symbol.last
  br i1 %t82, label %L229, label %L237  ; -> loop.exit / loop.inc
L237:
  %t83 = add nsw i64 %t43, 1
  store i64 %t83, ptr %t25
  br label %L227
L229:
  br label %L224
  ; -- the predicate decided the value before the domain ran out
L225:
  store i8 1, ptr %t24
  br label %L224
L224:
  %t84 = load i8, ptr %t24
  %t85 = icmp ne i8 %t84, 0
  br label %Landthen_merge238
Landthen_merge238:
  br label %Landthen_done222
Landthen_done222:
  %t86 = phi i1 [ false, %Landthen_check223 ], [ %t85, %Landthen_merge238 ]
  %t87 = zext i1 %t86 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t87
}


; ============================================================
; PROCEDURE Check_Signed
  ; [sparrow-jwt.adb:186:4]
; ============================================================
define void @sparrow__jwt__check_signed_s3969510714({ptr, ptr} %p0, i32 %p1, i32 %p2, {ptr, ptr} %p3, i64 %p4, ptr nonnull %p5, ptr nonnull noalias nocapture dereferenceable(1) %p6, i8 %p7) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %first_dot_s12307 = alloca i32
  %second_dot_s12308 = alloca i32
  %algorithm_s12309 = alloca {ptr, ptr}
  %now_s12310 = alloca i64
  %require_expiry_s12313 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.10 = alloca { ptr, i64, i64 }
  %segment_s12314 = getelementptr i8, ptr %__frame_base, i64 32  ; Segment in the activation record
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %parsed_s12321 = alloca i8, align 4
  %a.bounds.slot.91 = alloca [2 x i32]  ; bounds for 1 dims
  %t97 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.112 = alloca { ptr, i64, i64 }
  %algorithm_node_s12322 = alloca i32
  %t175 = alloca i1  ; whether the elements agree
  %a.bounds.slot.216 = alloca [2 x i32]  ; bounds for 1 dims
  %t222 = alloca i8  ; copy-in/copy-out temp
  %ss.mark.257 = alloca { ptr, i64, i64 }
  %expires_s12323 = alloca [9 x i8], align 8  ; record type
  %ss.mark.301 = alloca { ptr, i64, i64 }
  %not_before_s12324 = alloca [9 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L240, label %L239, !prof !1  ; stack extent probe
L239:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L240
L240:
  ; Frame for nested function access
  %token_s12306 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %token_s12306
  store i32 %p1, ptr %first_dot_s12307
  store i32 %p2, ptr %second_dot_s12308
  store {ptr, ptr} %p3, ptr %algorithm_s12309
  store i64 %p4, ptr %now_s12310
  %claims_s12311 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 16
  store ptr %p5, ptr %t5
  %valid_s12312 = getelementptr i8, ptr %p6, i64 0  ; by-ref param
  store i8 %p7, ptr %require_expiry_s12313
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-jwt.adb:197:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12312  ; assignment
  ; [sparrow-jwt.adb:198:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.11 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.11, ptr %ss.mark.10
  ; [sparrow-jwt.adb:199:10]
  ; VAR Segment : {ptr, ptr}
  ; apply Decoded_Length (function)
  %t13 = load {ptr, ptr}, ptr %token_s12306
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
  %t27 = sext i32 0 to i64
  %t28 = sext i32 2147483647 to i64
  %t29 = icmp sge i64 %t24, %t27
  %t30 = icmp sle i64 %t24, %t28
  %t31 = and i1 %t29, %t30
  br i1 %t31, label %L242, label %L241, !prof !1
L241:
  br label %L243
L243:
  %t32 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t32)  ; bound check
  unreachable
L242:
  %t33 = trunc i64 %t24 to i32
  %t34 = call i32 @sparrow__base64__decoded_length_s2598070833(i32 %t33)
  %t38 = icmp slt i32 1, 1
  %t39 = icmp sgt i32 %t34, 2147483647
  %t40 = or i1 %t38, %t39
  %t41 = icmp sle i32 1, %t34
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L244, label %L245, !prof !0
L244:
  br label %L243  ; index range not compatible with index subtype
L245:
  %t44 = sext i32 1 to i64
  %t45 = sext i32 %t34 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = mul i64 %t49, 1
  %t51 = icmp ugt i64 %t50, 2147483647
  br i1 %t51, label %L246, label %L247, !prof !0
L246:
  br label %L248
L248:
  %t52 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t52)  ; array object size exceeds INTEGER range
  unreachable
L247:
  %stack.now.53 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.54 = ptrtoint ptr %stack.now.53 to i64
  %frame.reaches = sub i64 %stack.now.addr.54, %t50  ; where this frame reaches
  %stack.floor.56 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.57 = icmp ugt i64 %frame.reaches, %stack.floor.56
  br i1 %stack.fits.57, label %L250, label %L249, !prof !1  ; stack extent probe
L249:
  call void @__ada_stack_check(i64 %t50)  ; storage exhaustion check
  br label %L250
L250:
  %t58 = alloca i8, i64 %t50, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t58)
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t34, ptr %a1.last.addr.61
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t58, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %segment_s12314
  store i1 true, ptr @parse_segment_s12315.elab  ; Parse_Segment body elaborated
  store i1 true, ptr @seconds_s12319.elab  ; Seconds body elaborated
  ; [sparrow-jwt.adb:216:10]
  ; VAR Parsed : i8
  ; [sparrow-jwt.adb:218:10]
  ; CALL Parse_Segment
  ; apply Parse_Segment (procedure)
  ; apply Token (symbol)
  %t64 = load {ptr, ptr}, ptr %token_s12306
  %a.data = extractvalue {ptr, ptr} %t64, 0
  %a.bounds.66 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %t72 = load {ptr, ptr}, ptr %token_s12306
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %t76 = load i32, ptr %first_dot_s12307, !range !10
  %t77 = add i32 0, 1
  %t79 = sub nsw i32 %t76, %t77  ; wrapping here is erroneous or impossible
  %t80 = icmp slt i32 %a1.first.75, %a1.first.68
  %t81 = icmp sgt i32 %a1.first.75, %a1.last.70
  %t82 = or i1 %t80, %t81
  %t83 = icmp slt i32 %t79, %a1.first.68
  %t84 = or i1 %t82, %t83
  %t85 = icmp sgt i32 %t79, %a1.last.70
  %t86 = or i1 %t84, %t85
  %t87 = icmp sle i32 %a1.first.75, %t79
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L251, label %L252, !prof !0
L251:
  br label %L243  ; slice bound outside array
L252:
  %t89 = sub i32 %a1.first.75, %a1.first.68
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t89  ; &A (slice'FIRST)
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.slot.91, i32 0
  store i32 %a1.first.75, ptr %a1.first.addr.92
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.slot.91, i32 1
  store i32 %t79, ptr %a1.last.addr.93
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr %a.bounds.slot.91, 1
  %t98 = load i8, ptr %parsed_s12321
  store i8 %t98, ptr %t97  ; copy-in
  call void @parse_segment_s12315(ptr %__frame_base, {ptr, ptr} %fat.95, ptr %t97)
  %t99 = load i8, ptr %t97  ; copy-out
  %t102 = sext i8 %t99 to i32
  %t103 = icmp sge i32 %t102, 0
  %t104 = icmp sle i32 %t102, 1
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L254, label %L253, !prof !1
L253:
  br label %L243  ; bound check
L254:
  store i8 %t99, ptr %parsed_s12321  ; OUT param copy-back
  ; [sparrow-jwt.adb:219:10]
  ; IF statement
  ; -- evaluate condition
  %t106 = load i8, ptr %parsed_s12321
  %t108 = icmp ne i8 %t106, 0
  %t109 = xor i1 %t108, 1
  %t107 = zext i1 %t109 to i8
  %t110 = icmp ne i8 %t107, 0
  br i1 %t110, label %L256, label %L257  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L256:
  ; [sparrow-jwt.adb:220:13]
  ; RETURN from Check_Signed
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L257:
  br label %L255
  ; -- END IF
L255:
  ; [sparrow-jwt.adb:223:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.113 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.113, ptr %ss.mark.112
  ; [sparrow-jwt.adb:224:13]
  ; CONST Algorithm_Node : i32
  ; apply Member (function)
  %t116 = getelementptr [3 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %t116, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd12, 1
  %t119 = call i32 @sparrow__json__member_s4135874505(ptr %claims_s12311, i32 1, {ptr, ptr} %fat.118)
  ; bound check omitted: the operands confine the value to Node_Count
  store i32 %t119, ptr %algorithm_node_s12322
  ; [sparrow-jwt.adb:226:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Kind_Of (function)
  %t121 = load i32, ptr %algorithm_node_s12322, !range !11
  %t122 = call i8 @sparrow__json__kind_of_s2843593631(ptr %claims_s12311, i32 %t121)
  %t124 = icmp ne i8 %t122, 4
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br label %Lorelse_check261
Lorelse_check261:
  br i1 %t126, label %Lorelse_done260, label %Lorelse_right259
Lorelse_right259:
  ; apply Str (type conversion)
  ; apply Value (function)
  %t128 = load i32, ptr %algorithm_node_s12322, !range !11
  %t129 = call {ptr, ptr} @sparrow__json__value_s3969430348(ptr %claims_s12311, i32 %t128)
  %a.bounds.130 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t137 = icmp sle i32 %a1.first.132, %a1.last.134
  %t138 = icmp slt i32 %a1.first.132, 1
  %t139 = icmp sgt i32 %a1.first.132, 2147483647
  %t140 = or i1 %t138, %t139  ; low bound outside index subtype
  %t141 = icmp slt i32 %a1.last.134, 1
  %t142 = icmp sgt i32 %a1.last.134, 2147483647
  %t143 = or i1 %t141, %t142  ; high bound outside index subtype
  %t144 = or i1 %t140, %t143
  %t145 = and i1 %t137, %t144  ; non-null dim bound outside index subtype
  br i1 %t145, label %L262, label %L263, !prof !0
L262:
  br label %L243  ; array bound outside target index subtype
L263:
  %t146 = load {ptr, ptr}, ptr %algorithm_s12309
  %a.bounds.147 = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr.148 = getelementptr inbounds i32, ptr %a.bounds.147, i32 0
  %a1.first.149 = load i32, ptr %a1.first.addr.148
  %a1.last.addr.150 = getelementptr inbounds i32, ptr %a.bounds.147, i32 1
  %a1.last.151 = load i32, ptr %a1.last.addr.150
  %t152 = sext i32 %a1.first.149 to i64
  %t153 = sext i32 %a1.last.151 to i64
  %t154 = sub i64 %t153, %t152
  %t155 = add i64 %t154, 1
  %t156 = icmp sgt i64 %t152, %t153
  %t157 = select i1 %t156, i64 0, i64 %t155
  %a.bounds.158 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.159 = getelementptr inbounds i32, ptr %a.bounds.158, i32 0
  %a1.first.160 = load i32, ptr %a1.first.addr.159
  %a1.last.addr.161 = getelementptr inbounds i32, ptr %a.bounds.158, i32 1
  %a1.last.162 = load i32, ptr %a1.last.addr.161
  %t163 = sext i32 %a1.first.160 to i64
  %t164 = sext i32 %a1.last.162 to i64
  %t165 = sub i64 %t164, %t163
  %t166 = add i64 %t165, 1
  %t167 = icmp sgt i64 %t163, %t164
  %t168 = select i1 %t167, i64 0, i64 %t166
  %t169 = icmp eq i64 %t157, %t168
  %a.data.170 = extractvalue {ptr, ptr} %t129, 0
  %a.data.171 = extractvalue {ptr, ptr} %t146, 0
  %t172 = icmp eq i64 %t157, 0
  %t173 = icmp eq i64 %t168, 0
  %t174 = and i1 %t172, %t173
  store i1 %t169, ptr %t175
  br i1 %t169, label %L264, label %L265
L264:
  %t176 = call i32 @memcmp (ptr %a.data.170, ptr %a.data.171, i64 %t157)
  %t177 = icmp eq i32 %t176, 0
  store i1 %t177, ptr %t175
  br label %L265
L265:
  %t178 = load i1, ptr %t175
  %t179 = or i1 %t174, %t178
  %t180 = xor i1 %t179, 1
  %t181 = zext i1 %t180 to i8
  %t182 = icmp ne i8 %t181, 0
  br label %Lorelse_merge266
Lorelse_merge266:
  br label %Lorelse_done260
Lorelse_done260:
  %t183 = phi i1 [ true, %Lorelse_check261 ], [ %t182, %Lorelse_merge266 ]
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br i1 %t185, label %L267, label %L268  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L267:
  ; [sparrow-jwt.adb:229:16]
  ; RETURN from Check_Signed
  %ss.mark.held.186 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.186)  ; leaving every secondary stack master
  ret void
L268:
  br label %L258
  ; -- END IF
L258:
  %ss.mark.held.187 = load { ptr, i64, i64 }, ptr %ss.mark.112
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.187)  ; secondary stack master left
  ; [sparrow-jwt.adb:233:10]
  ; CALL Parse_Segment
  ; apply Parse_Segment (procedure)
  ; apply Token (symbol)
  %t188 = load {ptr, ptr}, ptr %token_s12306
  %a.data.189 = extractvalue {ptr, ptr} %t188, 0
  %a.bounds.190 = extractvalue {ptr, ptr} %t188, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 0
  %a1.first.192 = load i32, ptr %a1.first.addr.191
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.190, i32 1
  %a1.last.194 = load i32, ptr %a1.last.addr.193
  %t195 = load i32, ptr %first_dot_s12307, !range !10
  %t196 = add i32 0, 1
  %t198 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t195, i32 %t196)
  %t199 = extractvalue {i32, i1} %t198, 0
  %t200 = extractvalue {i32, i1} %t198, 1
  br i1 %t200, label %L269, label %L270, !prof !0
L269:
  br label %L243  ; arithmetic overflow
L270:
  %t201 = load i32, ptr %second_dot_s12308, !range !10
  %t202 = add i32 0, 1
  %t204 = sub nsw i32 %t201, %t202  ; wrapping here is erroneous or impossible
  %t205 = icmp slt i32 %t199, %a1.first.192
  %t206 = icmp sgt i32 %t199, %a1.last.194
  %t207 = or i1 %t205, %t206
  %t208 = icmp slt i32 %t204, %a1.first.192
  %t209 = or i1 %t207, %t208
  %t210 = icmp sgt i32 %t204, %a1.last.194
  %t211 = or i1 %t209, %t210
  %t212 = icmp sle i32 %t199, %t204
  %t213 = and i1 %t211, %t212
  br i1 %t213, label %L271, label %L272, !prof !0
L271:
  br label %L243  ; slice bound outside array
L272:
  %t214 = sub i32 %t199, %a1.first.192
  %slice.data.215 = getelementptr inbounds [1 x i8], ptr %a.data.189, i32 %t214  ; &A (slice'FIRST)
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 0
  store i32 %t199, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 1
  store i32 %t204, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %slice.data.215, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.slot.216, 1
  %t223 = load i8, ptr %parsed_s12321
  store i8 %t223, ptr %t222  ; copy-in
  call void @parse_segment_s12315(ptr %__frame_base, {ptr, ptr} %fat.220, ptr %t222)
  %t224 = load i8, ptr %t222  ; copy-out
  %t227 = sext i8 %t224 to i32
  %t228 = icmp sge i32 %t227, 0
  %t229 = icmp sle i32 %t227, 1
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L274, label %L273, !prof !1
L273:
  br label %L243  ; bound check
L274:
  store i8 %t224, ptr %parsed_s12321  ; OUT param copy-back
  ; [sparrow-jwt.adb:234:10]
  ; IF statement
  ; -- evaluate condition
  %t231 = load i8, ptr %parsed_s12321
  %t233 = icmp ne i8 %t231, 0
  %t234 = xor i1 %t233, 1
  %t232 = zext i1 %t234 to i8
  %t235 = icmp ne i8 %t232, 0
  br label %Lorelse_check278
Lorelse_check278:
  br i1 %t235, label %Lorelse_done277, label %Lorelse_right276
Lorelse_right276:
  ; apply Kind_Of (function)
  %t238 = call i8 @sparrow__json__kind_of_s2843593631(ptr %claims_s12311, i32 1)
  %t240 = icmp ne i8 %t238, 6
  %t241 = zext i1 %t240 to i8
  %t242 = icmp ne i8 %t241, 0
  br label %Lorelse_merge279
Lorelse_merge279:
  br label %Lorelse_done277
Lorelse_done277:
  %t243 = phi i1 [ true, %Lorelse_check278 ], [ %t242, %Lorelse_merge279 ]
  %t244 = zext i1 %t243 to i8
  %t245 = icmp ne i8 %t244, 0
  br i1 %t245, label %L280, label %L281  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L280:
  ; [sparrow-jwt.adb:235:13]
  ; RETURN from Check_Signed
  %ss.mark.held.246 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.246)  ; leaving every secondary stack master
  ret void
L281:
  br label %L275
  ; -- END IF
L275:
  ; [sparrow-jwt.adb:238:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Member (function)
  %t249 = getelementptr [3 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.250 = insertvalue {ptr, ptr} undef, ptr %t249, 0
  %fat.251 = insertvalue {ptr, ptr} %fat.data.250, ptr @.bnd13, 1
  %t252 = call i32 @sparrow__json__member_s4135874505(ptr %claims_s12311, i32 1, {ptr, ptr} %fat.251)
  %t254 = icmp ne i32 %t252, 0
  %t255 = zext i1 %t254 to i8
  %t256 = icmp ne i8 %t255, 0
  br i1 %t256, label %L283, label %L284  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L283:
  ; [sparrow-jwt.adb:239:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.258 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.258, ptr %ss.mark.257
  ; [sparrow-jwt.adb:240:16]
  ; CONST Expires : ptr
  ; apply Seconds (function)
  %t260 = getelementptr [3 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.261 = insertvalue {ptr, ptr} undef, ptr %t260, 0
  %fat.262 = insertvalue {ptr, ptr} %fat.data.261, ptr @.bnd14, 1
  %t263 = call ptr @seconds_s12319(ptr %__frame_base, {ptr, ptr} %fat.262)
  call void @llvm.memmove.p0.p0.i64(ptr %expires_s12323, ptr %t263, i64 9, i1 false)
  ; [sparrow-jwt.adb:242:16]
  ; IF statement
  ; -- evaluate condition
  %t266 = getelementptr i8, ptr %expires_s12323, i64 0  ; field
  %t267 = load i8, ptr %t266  ; .Valid
  %t269 = icmp ne i8 %t267, 0
  %t270 = xor i1 %t269, 1
  %t268 = zext i1 %t270 to i8
  %t271 = icmp ne i8 %t268, 0
  br label %Lorelse_check288
Lorelse_check288:
  br i1 %t271, label %Lorelse_done287, label %Lorelse_right286
Lorelse_right286:
  %t273 = getelementptr i8, ptr %expires_s12323, i64 0  ; field
  %t274 = load i8, ptr %t273  ; .Valid
  %t276 = icmp eq i8 %t274, 1
  br i1 %t276, label %L290, label %L289, !prof !1
L289:
  br label %L243  ; discriminant check failed
L290:
  %t277 = getelementptr i8, ptr %expires_s12323, i64 1  ; field
  %t278 = load i64, ptr %t277  ; .Seconds
  %t279 = load i64, ptr %now_s12310
  %t280 = icmp sle i64 %t278, %t279
  %t281 = zext i1 %t280 to i8
  %t282 = icmp ne i8 %t281, 0
  br label %Lorelse_merge291
Lorelse_merge291:
  br label %Lorelse_done287
Lorelse_done287:
  %t283 = phi i1 [ true, %Lorelse_check288 ], [ %t282, %Lorelse_merge291 ]
  %t284 = zext i1 %t283 to i8
  %t285 = icmp ne i8 %t284, 0
  br i1 %t285, label %L292, label %L293  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L292:
  ; [sparrow-jwt.adb:243:19]
  ; RETURN from Check_Signed
  %ss.mark.held.286 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.286)  ; leaving every secondary stack master
  ret void
L293:
  br label %L285
  ; -- END IF
L285:
  %ss.mark.held.287 = load { ptr, i64, i64 }, ptr %ss.mark.257
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.287)  ; secondary stack master left
  br label %L282

  ; -- ELSIF #1
  ; [sparrow-jwt.adb:246:10]
L284:
  %t288 = load i8, ptr %require_expiry_s12313, !range !8
  %t289 = icmp ne i8 %t288, 0
  br i1 %t289, label %L294, label %L295  ; ELSIF cond
L294:
  ; [sparrow-jwt.adb:247:13]
  ; RETURN from Check_Signed
  %ss.mark.held.290 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.290)  ; leaving every secondary stack master
  ret void
L295:
  br label %L282
  ; -- END IF
L282:
  ; [sparrow-jwt.adb:250:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Member (function)
  %t293 = getelementptr [3 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.294 = insertvalue {ptr, ptr} undef, ptr %t293, 0
  %fat.295 = insertvalue {ptr, ptr} %fat.data.294, ptr @.bnd15, 1
  %t296 = call i32 @sparrow__json__member_s4135874505(ptr %claims_s12311, i32 1, {ptr, ptr} %fat.295)
  %t298 = icmp ne i32 %t296, 0
  %t299 = zext i1 %t298 to i8
  %t300 = icmp ne i8 %t299, 0
  br i1 %t300, label %L297, label %L298  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L297:
  ; [sparrow-jwt.adb:251:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.302 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.302, ptr %ss.mark.301
  ; [sparrow-jwt.adb:252:16]
  ; CONST Not_Before : ptr
  ; apply Seconds (function)
  %t304 = getelementptr [3 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.305 = insertvalue {ptr, ptr} undef, ptr %t304, 0
  %fat.306 = insertvalue {ptr, ptr} %fat.data.305, ptr @.bnd16, 1
  %t307 = call ptr @seconds_s12319(ptr %__frame_base, {ptr, ptr} %fat.306)
  call void @llvm.memmove.p0.p0.i64(ptr %not_before_s12324, ptr %t307, i64 9, i1 false)
  ; [sparrow-jwt.adb:254:16]
  ; IF statement
  ; -- evaluate condition
  %t310 = getelementptr i8, ptr %not_before_s12324, i64 0  ; field
  %t311 = load i8, ptr %t310  ; .Valid
  %t313 = icmp ne i8 %t311, 0
  %t314 = xor i1 %t313, 1
  %t312 = zext i1 %t314 to i8
  %t315 = icmp ne i8 %t312, 0
  br label %Lorelse_check302
Lorelse_check302:
  br i1 %t315, label %Lorelse_done301, label %Lorelse_right300
Lorelse_right300:
  %t317 = getelementptr i8, ptr %not_before_s12324, i64 0  ; field
  %t318 = load i8, ptr %t317  ; .Valid
  %t320 = icmp eq i8 %t318, 1
  br i1 %t320, label %L304, label %L303, !prof !1
L303:
  br label %L243  ; discriminant check failed
L304:
  %t321 = getelementptr i8, ptr %not_before_s12324, i64 1  ; field
  %t322 = load i64, ptr %t321  ; .Seconds
  %t323 = load i64, ptr %now_s12310
  %t324 = icmp sgt i64 %t322, %t323
  %t325 = zext i1 %t324 to i8
  %t326 = icmp ne i8 %t325, 0
  br label %Lorelse_merge305
Lorelse_merge305:
  br label %Lorelse_done301
Lorelse_done301:
  %t327 = phi i1 [ true, %Lorelse_check302 ], [ %t326, %Lorelse_merge305 ]
  %t328 = zext i1 %t327 to i8
  %t329 = icmp ne i8 %t328, 0
  br i1 %t329, label %L306, label %L307  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L306:
  ; [sparrow-jwt.adb:255:19]
  ; RETURN from Check_Signed
  %ss.mark.held.330 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.330)  ; leaving every secondary stack master
  ret void
L307:
  br label %L299
  ; -- END IF
L299:
  %ss.mark.held.331 = load { ptr, i64, i64 }, ptr %ss.mark.301
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.331)  ; secondary stack master left
  br label %L296
L298:
  br label %L296
  ; -- END IF
L296:
  ; [sparrow-jwt.adb:260:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12312  ; assignment
  %ss.mark.held.334 = load { ptr, i64, i64 }, ptr %ss.mark.10
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.334)  ; secondary stack master left
  %ss.mark.held.335 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.335)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Seconds (nested)
  ; [sparrow-jwt.adb:211:10]
; ============================================================
define internal ptr @seconds_s12319(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint {
entry:
  %name_s12320 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L309, label %L308, !prof !1  ; stack extent probe
L308:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L309
L309:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.claims_s12311 = load ptr, ptr %t5
  store {ptr, ptr} %p0, ptr %name_s12320
  ; [sparrow-jwt.adb:212:13]
  ; RETURN from Seconds
  %t6 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  ; [sparrow-jwt.adb:212:13]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Kind_Of (function)
  ; apply Member (function)
  %t10 = load {ptr, ptr}, ptr %name_s12320
  %t11 = call i32 @sparrow__json__member_s4135874505(ptr %__frame.claims_s12311, i32 1, {ptr, ptr} %t10)
  %t12 = call i8 @sparrow__json__kind_of_s2843593631(ptr %__frame.claims_s12311, i32 %t11)
  %t14 = icmp eq i8 %t12, 3
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L311, label %L312  ; IF expression condition
L311:
  ; apply Seconds_Of (function)
  ; apply Str (type conversion)
  ; apply Value (function)
  ; apply Member (function)
  %t20 = load {ptr, ptr}, ptr %name_s12320
  %t21 = call i32 @sparrow__json__member_s4135874505(ptr %__frame.claims_s12311, i32 1, {ptr, ptr} %t20)
  %t22 = call {ptr, ptr} @sparrow__json__value_s3969430348(ptr %__frame.claims_s12311, i32 %t21)
  %a.bounds = extractvalue {ptr, ptr} %t22, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = icmp sle i32 %a1.first, %a1.last
  %t31 = icmp slt i32 %a1.first, 1
  %t32 = icmp sgt i32 %a1.first, 2147483647
  %t33 = or i1 %t31, %t32  ; low bound outside index subtype
  %t34 = icmp slt i32 %a1.last, 1
  %t35 = icmp sgt i32 %a1.last, 2147483647
  %t36 = or i1 %t34, %t35  ; high bound outside index subtype
  %t37 = or i1 %t33, %t36
  %t38 = and i1 %t30, %t37  ; non-null dim bound outside index subtype
  br i1 %t38, label %L313, label %L314, !prof !0
L313:
  br label %L315
L315:
  %t39 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t39)  ; array bound outside target index subtype
  unreachable
L314:
  %t40 = call ptr @sparrow__jwt__seconds_of_s2246764923({ptr, ptr} %t22)
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t40, i64 9, i1 false)
  br label %L316
L316:
  br label %L310
L312:
  %t42 = getelementptr i8, ptr %t6, i64 0  ; field
  store i8 0, ptr %t42
  br label %L317
L317:
  br label %L310
L310:
  %t44 = phi ptr [ %t6, %L316 ], [ %t6, %L317 ]
  ret ptr %t6
}


; ============================================================
; PROCEDURE Parse_Segment (nested)
  ; [sparrow-jwt.adb:202:10]
; ============================================================
define internal void @parse_segment_s12315(ptr %__parent_frame, {ptr, ptr} %p0, ptr nonnull noalias dereferenceable(1) %p1) {
entry:
  %encoded_s12316 = alloca {ptr, ptr}
  %last_s12318 = alloca i32
  %t9 = alloca i32  ; copy-in/copy-out temp
  %t12 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t58 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L319, label %L318, !prof !1  ; stack extent probe
L318:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L319
L319:
  %__frame.token_s12306 = getelementptr i8, ptr %__parent_frame, i64 0
  %t5 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.claims_s12311 = load ptr, ptr %t5
  %__frame.segment_s12314 = getelementptr i8, ptr %__parent_frame, i64 32
  store {ptr, ptr} %p0, ptr %encoded_s12316
  %parsed_s12317 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-jwt.adb:203:13]
  ; VAR Last : i32
  ; [sparrow-jwt.adb:205:13]
  ; CALL Decode
  ; apply Decode (procedure)
  %t6 = load {ptr, ptr}, ptr %encoded_s12316
  %t10 = load i32, ptr %last_s12318
  store i32 %t10, ptr %t9  ; copy-in
  %t13 = load i8, ptr %parsed_s12317
  store i8 %t13, ptr %t12  ; copy-in
  call void @sparrow__base64__decode_s4034653504({ptr, ptr} %t6, ptr %__frame.segment_s12314, ptr %t9, ptr %t12, i8 1)
  %t15 = load i32, ptr %t9  ; copy-out
  %t18 = icmp sge i32 %t15, 0
  %t19 = icmp sle i32 %t15, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L321, label %L320, !prof !1
L320:
  br label %L322
L322:
  %t21 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t21)  ; bound check
  unreachable
L321:
  store i32 %t15, ptr %last_s12318  ; OUT param copy-back
  %t22 = load i8, ptr %t12  ; copy-out
  %t25 = sext i8 %t22 to i32
  %t26 = icmp sge i32 %t25, 0
  %t27 = icmp sle i32 %t25, 1
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L324, label %L323, !prof !1
L323:
  br label %L322  ; bound check
L324:
  store i8 %t22, ptr %parsed_s12317  ; OUT param copy-back
  ; [sparrow-jwt.adb:206:13]
  ; IF statement
  ; -- evaluate condition
  %t29 = load i8, ptr %parsed_s12317
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L326, label %L327  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L326:
  ; [sparrow-jwt.adb:207:16]
  ; CALL Parse
  ; apply Parse (procedure)
  ; apply Segment (symbol)
  %t32 = load {ptr, ptr}, ptr %__frame.segment_s12314
  %a.data = extractvalue {ptr, ptr} %t32, 0
  %a.bounds = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t39 = add i32 0, 1
  %t40 = load i32, ptr %last_s12318
  %t41 = icmp slt i32 %t39, %a1.first
  %t42 = icmp sgt i32 %t39, %a1.last
  %t43 = or i1 %t41, %t42
  %t44 = icmp slt i32 %t40, %a1.first
  %t45 = or i1 %t43, %t44
  %t46 = icmp sgt i32 %t40, %a1.last
  %t47 = or i1 %t45, %t46
  %t48 = icmp sle i32 %t39, %t40
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L328, label %L329, !prof !0
L328:
  br label %L322  ; slice bound outside array
L329:
  %t50 = sub i32 %t39, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t50  ; &A (slice'FIRST)
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t39, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t40, ptr %a1.last.addr.54
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t59 = load i8, ptr %parsed_s12317
  store i8 %t59, ptr %t58  ; copy-in
  call void @sparrow__json__parse_s2921517333(ptr %__frame.claims_s12311, {ptr, ptr} %fat, ptr %t58, ptr @sparrow__json__default_options)
  %t61 = load i8, ptr %t58  ; copy-out
  %t64 = sext i8 %t61 to i32
  %t65 = icmp sge i32 %t64, 0
  %t66 = icmp sle i32 %t64, 1
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L331, label %L330, !prof !1
L330:
  br label %L322  ; bound check
L331:
  store i8 %t61, ptr %parsed_s12317  ; OUT param copy-back
  br label %L325
L327:
  br label %L325
  ; -- END IF
L325:
  ret void
}


; ============================================================
; PROCEDURE Verify
  ; [sparrow-jwt.adb:268:4]
; ============================================================
define void @sparrow__jwt__verify_s3987756841(ptr nonnull readonly dereferenceable(149) %p0, {ptr, ptr} %p1, i64 %p2, ptr nonnull noalias %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4, i8 %p5) {
entry:
  %token_s12326 = alloca {ptr, ptr}
  %now_s12327 = alloca i64
  %require_expiry_s12330 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %first_dot_s12331 = alloca i32
  %second_dot_s12332 = alloca i32
  %position_s12333 = alloca i32  ; loop parameter
  %ss.mark.79 = alloca { ptr, i64, i64 }
  %signature_s12334 = alloca [48 x i8], align 4
  %last_s12335 = alloca i32
  %decoded_s12336 = alloca i8, align 4
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t119 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t121 = alloca i32  ; copy-in/copy-out temp
  %t124 = alloca i8  ; copy-in/copy-out temp
  %a.bounds.slot.174 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.208 = alloca [2 x i32]  ; bounds for 1 dims
  %t243 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L333, label %L332, !prof !1  ; stack extent probe
L332:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L333
L333:
  %using_s12325 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %token_s12326
  store i64 %p2, ptr %now_s12327
  %claims_s12328 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %valid_s12329 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  store i8 %p5, ptr %require_expiry_s12330
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-jwt.adb:276:7]
  ; VAR First_Dot : i32
  %t7 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t7, ptr %first_dot_s12331
  ; VAR Second_Dot : i32
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %second_dot_s12332
  ; [sparrow-jwt.adb:278:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12329  ; assignment
  ; [sparrow-jwt.adb:279:7]
  ; IF statement
  ; -- evaluate condition
  %t12 = load {ptr, ptr}, ptr %token_s12326
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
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
  %t26 = sext i32 4096 to i64
  %t25 = icmp sgt i64 %t23, %t26
  %t27 = zext i1 %t25 to i8
  %t28 = icmp ne i8 %t27, 0
  br i1 %t28, label %L335, label %L336  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L335:
  ; [sparrow-jwt.adb:280:10]
  ; RETURN from Verify
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L336:
  br label %L334
  ; -- END IF
L334:
  ; [sparrow-jwt.adb:283:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t30 = load {ptr, ptr}, ptr %token_s12326
  %a.bounds.31 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.33, %a1.last.35
  br i1 %Position.range.null, label %L340, label %L337, !prof !5  ; -> loop.exit / loop.init
L337:
  store i32 %a1.first.33, ptr %position_s12333
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L338
L338:
  %t38 = load i32, ptr %position_s12333
  ; [sparrow-jwt.adb:284:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Token (symbol)
  %t39 = load {ptr, ptr}, ptr %token_s12326
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds.41 = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = load i32, ptr %position_s12333, !range !10
  %t47 = sext i32 %t46 to i64
  %t48 = sext i32 %a1.first.43 to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t52 = add i8 0, 46
  %t53 = icmp eq i8 %a.elt, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br i1 %t55, label %L342, label %L343  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L342:
  ; [sparrow-jwt.adb:285:13]
  ; IF statement
  ; -- evaluate condition
  %t56 = load i32, ptr %first_dot_s12331, !range !9
  %t57 = add i32 0, 0
  %t58 = icmp eq i32 %t56, %t57
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br i1 %t60, label %L345, label %L346  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L345:
  ; [sparrow-jwt.adb:286:16]
  ; ASSIGN First_Dot :=
  %t61 = load i32, ptr %position_s12333, !range !10
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t61, ptr %first_dot_s12331  ; assignment
  br label %L344

  ; -- ELSIF #1
  ; [sparrow-jwt.adb:287:13]
L346:
  %t63 = load i32, ptr %second_dot_s12332, !range !9
  %t64 = add i32 0, 0
  %t65 = icmp eq i32 %t63, %t64
  %t66 = zext i1 %t65 to i8
  %t67 = icmp ne i8 %t66, 0
  br i1 %t67, label %L347, label %L348  ; ELSIF cond
L347:
  ; [sparrow-jwt.adb:288:16]
  ; ASSIGN Second_Dot :=
  %t68 = load i32, ptr %position_s12333, !range !10
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t68, ptr %second_dot_s12332  ; assignment
  br label %L344
L348:
  ; -- ELSE branch
  ; [sparrow-jwt.adb:290:16]
  ; RETURN from Verify
  %ss.mark.held.70 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.70)  ; leaving every secondary stack master
  ret void
  ; -- END IF
L344:
  br label %L341
L343:
  br label %L341
  ; -- END IF
L341:
  br label %L339
L339:
  %Position.at.last = icmp eq i32 %t38, %a1.last.35
  br i1 %Position.at.last, label %L340, label %L349  ; -> loop.exit / loop.inc
L349:
  %t72 = add nsw i32 %t38, 1
  store i32 %t72, ptr %position_s12333
  br label %L338
L340:
  ; [sparrow-jwt.adb:295:7]
  ; IF statement
  ; -- evaluate condition
  %t73 = load i32, ptr %second_dot_s12332, !range !9
  %t74 = add i32 0, 0
  %t75 = icmp eq i32 %t73, %t74
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br i1 %t77, label %L351, label %L352  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L351:
  ; [sparrow-jwt.adb:296:10]
  ; RETURN from Verify
  %ss.mark.held.78 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.78)  ; leaving every secondary stack master
  ret void
L352:
  br label %L350
  ; -- END IF
L350:
  ; [sparrow-jwt.adb:300:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.80 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.80, ptr %ss.mark.79
  ; [sparrow-jwt.adb:301:10]
  ; VAR Signature : ptr
  ; [sparrow-jwt.adb:302:10]
  ; VAR Last : i32
  ; [sparrow-jwt.adb:303:10]
  ; VAR Decoded : i8
  ; [sparrow-jwt.adb:305:10]
  ; CALL Decode
  ; apply Decode (procedure)
  ; apply Token (symbol)
  %t81 = load {ptr, ptr}, ptr %token_s12326
  %a.data.82 = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %second_dot_s12332, !range !9
  %t89 = add i32 0, 1
  %t91 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t88, i32 %t89)
  %t92 = extractvalue {i32, i1} %t91, 0
  %t93 = extractvalue {i32, i1} %t91, 1
  br i1 %t93, label %L353, label %L354, !prof !0
L353:
  br label %L355
L355:
  %t94 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t94)  ; arithmetic overflow
  unreachable
L354:
  %t96 = load {ptr, ptr}, ptr %token_s12326
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp slt i32 %t92, %a1.first.85
  %t101 = icmp sgt i32 %t92, %a1.last.87
  %t102 = or i1 %t100, %t101
  %t103 = icmp slt i32 %a1.last.99, %a1.first.85
  %t104 = or i1 %t102, %t103
  %t105 = icmp sgt i32 %a1.last.99, %a1.last.87
  %t106 = or i1 %t104, %t105
  %t107 = icmp sle i32 %t92, %a1.last.99
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L356, label %L357, !prof !0
L356:
  br label %L355  ; slice bound outside array
L357:
  %t109 = sub i32 %t92, %a1.first.85
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.82, i32 %t109  ; &A (slice'FIRST)
  %a1.first.addr.112 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t92, ptr %a1.first.addr.112
  %a1.last.addr.113 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.99, ptr %a1.last.addr.113
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %fat.data.117 = insertvalue {ptr, ptr} undef, ptr %signature_s12334, 0
  %fat.118 = insertvalue {ptr, ptr} %fat.data.117, ptr @.bnd17, 1
  store {ptr, ptr} %fat.118, ptr %t119
  %t122 = load i32, ptr %last_s12335
  store i32 %t122, ptr %t121  ; copy-in
  %t125 = load i8, ptr %decoded_s12336
  store i8 %t125, ptr %t124  ; copy-in
  call void @sparrow__base64__decode_s4034653504({ptr, ptr} %fat, ptr %t119, ptr %t121, ptr %t124, i8 1)
  %t127 = load i32, ptr %t121  ; copy-out
  %t130 = icmp sge i32 %t127, 0
  %t131 = icmp sle i32 %t127, 2147483647
  %t132 = and i1 %t130, %t131
  br i1 %t132, label %L359, label %L358, !prof !1
L358:
  br label %L355  ; bound check
L359:
  store i32 %t127, ptr %last_s12335  ; OUT param copy-back
  %t133 = load i8, ptr %t124  ; copy-out
  %t136 = sext i8 %t133 to i32
  %t137 = icmp sge i32 %t136, 0
  %t138 = icmp sle i32 %t136, 1
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L361, label %L360, !prof !1
L360:
  br label %L355  ; bound check
L361:
  store i8 %t133, ptr %decoded_s12336  ; OUT param copy-back
  ; [sparrow-jwt.adb:306:10]
  ; IF statement
  ; -- evaluate condition
  %t140 = load i8, ptr %decoded_s12336
  %t142 = icmp ne i8 %t140, 0
  %t143 = xor i1 %t142, 1
  %t141 = zext i1 %t143 to i8
  %t144 = icmp ne i8 %t141, 0
  br label %Lorelse_check365
Lorelse_check365:
  br i1 %t144, label %Lorelse_done364, label %Lorelse_right363
Lorelse_right363:
  %t145 = load i32, ptr %last_s12335
  %t146 = add i32 0, 32
  %t147 = icmp ne i32 %t145, %t146
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br label %Lorelse_merge366
Lorelse_merge366:
  br label %Lorelse_done364
Lorelse_done364:
  %t150 = phi i1 [ true, %Lorelse_check365 ], [ %t149, %Lorelse_merge366 ]
  %t151 = zext i1 %t150 to i8
  %t152 = icmp ne i8 %t151, 0
  br label %Lorelse_check369
Lorelse_check369:
  br i1 %t152, label %Lorelse_done368, label %Lorelse_right367
Lorelse_right367:
  ; apply Constant_Time_Equal (function)
  ; apply Signature (symbol)
  %t154 = add i32 0, 1  ; First'FIRST(1)
  %t155 = add i32 0, 1  ; First'FIRST(1)
  %t156 = add i32 0, 31
  %t158 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t155, i32 %t156)
  %t159 = extractvalue {i32, i1} %t158, 0
  %t160 = extractvalue {i32, i1} %t158, 1
  br i1 %t160, label %L370, label %L371, !prof !0
L370:
  br label %L355  ; arithmetic overflow
L371:
  %t163 = icmp slt i32 %t154, 1
  %t164 = icmp sgt i32 %t154, 48
  %t165 = or i1 %t163, %t164
  %t166 = icmp slt i32 %t159, 1
  %t167 = or i1 %t165, %t166
  %t168 = icmp sgt i32 %t159, 48
  %t169 = or i1 %t167, %t168
  %t170 = icmp sle i32 %t154, %t159
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L372, label %L373, !prof !0
L372:
  br label %L355  ; slice bound outside array
L373:
  %t172 = sub i32 %t154, 1
  %slice.data.173 = getelementptr inbounds [1 x i8], ptr %signature_s12334, i32 %t172  ; &A (slice'FIRST)
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.slot.174, i32 0
  store i32 %t154, ptr %a1.first.addr.175
  %a1.last.addr.176 = getelementptr inbounds i32, ptr %a.bounds.slot.174, i32 1
  store i32 %t159, ptr %a1.last.addr.176
  %fat.data.177 = insertvalue {ptr, ptr} undef, ptr %slice.data.173, 0
  %fat.178 = insertvalue {ptr, ptr} %fat.data.177, ptr %a.bounds.slot.174, 1
  ; apply Hmac (function)
  %t180 = getelementptr i8, ptr %using_s12325, i64 0  ; field
  ; apply Token (symbol)
  %t181 = load {ptr, ptr}, ptr %token_s12326
  %a.data.182 = extractvalue {ptr, ptr} %t181, 0
  %a.bounds.183 = extractvalue {ptr, ptr} %t181, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t189 = load {ptr, ptr}, ptr %token_s12326
  %a.bounds.190 = extractvalue {ptr, ptr} %t189, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds.190, i32 0
  %a1.first.192 = load i32, ptr %a1.first.addr.191
  %t193 = load i32, ptr %second_dot_s12332, !range !9
  %t194 = add i32 0, 1
  %t196 = sub nsw i32 %t193, %t194  ; wrapping here is erroneous or impossible
  %t197 = icmp slt i32 %a1.first.192, %a1.first.185
  %t198 = icmp sgt i32 %a1.first.192, %a1.last.187
  %t199 = or i1 %t197, %t198
  %t200 = icmp slt i32 %t196, %a1.first.185
  %t201 = or i1 %t199, %t200
  %t202 = icmp sgt i32 %t196, %a1.last.187
  %t203 = or i1 %t201, %t202
  %t204 = icmp sle i32 %a1.first.192, %t196
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L374, label %L375, !prof !0
L374:
  br label %L355  ; slice bound outside array
L375:
  %t206 = sub i32 %a1.first.192, %a1.first.185
  %slice.data.207 = getelementptr inbounds [1 x i8], ptr %a.data.182, i32 %t206  ; &A (slice'FIRST)
  %a1.first.addr.209 = getelementptr inbounds i32, ptr %a.bounds.slot.208, i32 0
  store i32 %a1.first.192, ptr %a1.first.addr.209
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.slot.208, i32 1
  store i32 %t196, ptr %a1.last.addr.210
  %fat.data.211 = insertvalue {ptr, ptr} undef, ptr %slice.data.207, 0
  %fat.212 = insertvalue {ptr, ptr} %fat.data.211, ptr %a.bounds.slot.208, 1
  %t213 = call {ptr, ptr} @sparrow__crypto__macs__hmac_s3207821366(ptr %t180, {ptr, ptr} %fat.212)
  %t214 = call i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr} %fat.178, {ptr, ptr} %t213)
  %t216 = icmp ne i8 %t214, 0
  %t217 = xor i1 %t216, 1
  %t215 = zext i1 %t217 to i8
  %t218 = icmp ne i8 %t215, 0
  br label %Lorelse_merge376
Lorelse_merge376:
  br label %Lorelse_done368
Lorelse_done368:
  %t219 = phi i1 [ true, %Lorelse_check369 ], [ %t218, %Lorelse_merge376 ]
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br i1 %t221, label %L377, label %L378  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L377:
  ; [sparrow-jwt.adb:311:13]
  ; RETURN from Verify
  %ss.mark.held.222 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.222)  ; leaving every secondary stack master
  ret void
L378:
  br label %L362
  ; -- END IF
L362:
  %ss.mark.held.223 = load { ptr, i64, i64 }, ptr %ss.mark.79
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.223)  ; secondary stack master left
  ; [sparrow-jwt.adb:315:7]
  ; CALL Check_Signed
  ; apply Check_Signed (procedure)
  %t224 = load {ptr, ptr}, ptr %token_s12326
  %t225 = load i32, ptr %first_dot_s12331, !range !9
  %t228 = icmp sge i32 %t225, 1
  %t229 = icmp sle i32 %t225, 2147483647
  %t230 = and i1 %t228, %t229
  br i1 %t230, label %L380, label %L379, !prof !1
L379:
  br label %L355  ; bound check
L380:
  %t231 = load i32, ptr %second_dot_s12332, !range !9
  %t234 = icmp sge i32 %t231, 1
  %t235 = icmp sle i32 %t231, 2147483647
  %t236 = and i1 %t234, %t235
  br i1 %t236, label %L382, label %L381, !prof !1
L381:
  br label %L355  ; bound check
L382:
  %t237 = getelementptr [5 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %t237, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr @.bnd18, 1
  %t240 = load i64, ptr %now_s12327
  %t244 = load i8, ptr %valid_s12329
  store i8 %t244, ptr %t243  ; copy-in
  %t245 = load i8, ptr %require_expiry_s12330, !range !8
  call void @sparrow__jwt__check_signed_s3969510714({ptr, ptr} %t224, i32 %t225, i32 %t231, {ptr, ptr} %fat.239, i64 %t240, ptr %claims_s12328, ptr %t243, i8 %t245)
  %t246 = load i8, ptr %t243  ; copy-out
  %t249 = sext i8 %t246 to i32
  %t250 = icmp sge i32 %t249, 0
  %t251 = icmp sle i32 %t249, 1
  %t252 = and i1 %t250, %t251
  br i1 %t252, label %L384, label %L383, !prof !1
L383:
  br label %L355  ; bound check
L384:
  store i8 %t246, ptr %valid_s12329  ; OUT param copy-back
  %ss.mark.held.253 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.253)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Bearer_Token
  ; [sparrow-jwt.adb:322:4]
; ============================================================
define {ptr, ptr} @sparrow__jwt__bearer_token_s2511072277({ptr, ptr} %p0) {
entry:
  %authorization_s12337 = alloca {ptr, ptr}
  %space_s12338 = alloca i32
  %index_s12339 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.118 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.187 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L386, label %L385, !prof !1  ; stack extent probe
L385:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L386
L386:
  store {ptr, ptr} %p0, ptr %authorization_s12337
  ; [sparrow-jwt.adb:323:7]
  ; VAR Space : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %space_s12338
  ; [sparrow-jwt.adb:325:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = load {ptr, ptr}, ptr %authorization_s12337
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L390, label %L387, !prof !5  ; -> loop.exit / loop.init
L387:
  store i32 %a1.first, ptr %index_s12339
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L388
L388:
  %t14 = load i32, ptr %index_s12339
  ; [sparrow-jwt.adb:326:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Authorization (symbol)
  %t15 = load {ptr, ptr}, ptr %authorization_s12337
  %a.data = extractvalue {ptr, ptr} %t15, 0
  %a.bounds.17 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.18 = getelementptr inbounds i32, ptr %a.bounds.17, i32 0
  %a1.first.19 = load i32, ptr %a1.first.addr.18
  %a1.last.addr.20 = getelementptr inbounds i32, ptr %a.bounds.17, i32 1
  %a1.last.21 = load i32, ptr %a1.last.addr.20
  %t22 = load i32, ptr %index_s12339, !range !10
  %t23 = sext i32 %t22 to i64
  %t24 = sext i32 %a1.first.19 to i64
  %elt.offset = sub nsw i64 %t23, %t24  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t28 = add i8 0, 32
  %t29 = icmp eq i8 %a.elt, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L392, label %L393  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L392:
  ; [sparrow-jwt.adb:327:13]
  ; ASSIGN Space :=
  %t32 = load i32, ptr %index_s12339, !range !10
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t32, ptr %space_s12338  ; assignment
  ; [sparrow-jwt.adb:328:13]
  ; EXIT (innermost loop)
  br label %L390  ; unconditional exit
L393:
  br label %L391
  ; -- END IF
L391:
  br label %L389
L389:
  %Index.at.last = icmp eq i32 %t14, %a1.last
  br i1 %Index.at.last, label %L390, label %L394  ; -> loop.exit / loop.inc
L394:
  %t35 = add nsw i32 %t14, 1
  store i32 %t35, ptr %index_s12339
  br label %L388
L390:
  ; [sparrow-jwt.adb:332:7]
  ; IF statement
  ; -- evaluate condition
  %t36 = load i32, ptr %space_s12338, !range !9
  %t37 = add i32 0, 0
  %t38 = icmp eq i32 %t36, %t37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br label %Lorelse_check398
Lorelse_check398:
  br i1 %t40, label %Lorelse_done397, label %Lorelse_right396
Lorelse_right396:
  %t41 = load i32, ptr %space_s12338, !range !9
  %t43 = load {ptr, ptr}, ptr %authorization_s12337
  %a.bounds.44 = extractvalue {ptr, ptr} %t43, 1
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = icmp eq i32 %t41, %a1.last.46
  %t48 = zext i1 %t47 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Lorelse_merge399
Lorelse_merge399:
  br label %Lorelse_done397
Lorelse_done397:
  %t50 = phi i1 [ true, %Lorelse_check398 ], [ %t49, %Lorelse_merge399 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Lorelse_check402
Lorelse_check402:
  br i1 %t52, label %Lorelse_done401, label %Lorelse_right400
Lorelse_right400:
  ; apply Equal_Ignoring_Case (function)
  ; apply Authorization (symbol)
  %t53 = load {ptr, ptr}, ptr %authorization_s12337
  %a.data.54 = extractvalue {ptr, ptr} %t53, 0
  %a.bounds.55 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %t61 = load {ptr, ptr}, ptr %authorization_s12337
  %a.bounds.62 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %t65 = load i32, ptr %space_s12338, !range !9
  %t66 = add i32 0, 1
  %t68 = sub nsw i32 %t65, %t66  ; wrapping here is erroneous or impossible
  %t69 = icmp slt i32 %a1.first.64, %a1.first.57
  %t70 = icmp sgt i32 %a1.first.64, %a1.last.59
  %t71 = or i1 %t69, %t70
  %t72 = icmp slt i32 %t68, %a1.first.57
  %t73 = or i1 %t71, %t72
  %t74 = icmp sgt i32 %t68, %a1.last.59
  %t75 = or i1 %t73, %t74
  %t76 = icmp sle i32 %a1.first.64, %t68
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L403, label %L404, !prof !0
L403:
  br label %L405
L405:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; slice bound outside array
  unreachable
L404:
  %t79 = sub i32 %a1.first.64, %a1.first.57
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.54, i32 %t79  ; &A (slice'FIRST)
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.64, ptr %a1.first.addr.82
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t68, ptr %a1.last.addr.83
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t86 = getelementptr [6 x i8], ptr @.str18, i64 0, i64 0
  %fat.data.87 = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat.88 = insertvalue {ptr, ptr} %fat.data.87, ptr @.bnd19, 1
  %t89 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %fat.88)
  %t90 = icmp ne i8 %t89, 0
  br label %Lorelse_check408
Lorelse_check408:
  br i1 %t90, label %Lorelse_done407, label %Lorelse_right406
Lorelse_right406:
  ; apply Equal_Ignoring_Case (function)
  ; apply Authorization (symbol)
  %t91 = load {ptr, ptr}, ptr %authorization_s12337
  %a.data.92 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t99 = load {ptr, ptr}, ptr %authorization_s12337
  %a.bounds.100 = extractvalue {ptr, ptr} %t99, 1
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.100, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %t103 = load i32, ptr %space_s12338, !range !9
  %t104 = add i32 0, 1
  %t106 = sub nsw i32 %t103, %t104  ; wrapping here is erroneous or impossible
  %t107 = icmp slt i32 %a1.first.102, %a1.first.95
  %t108 = icmp sgt i32 %a1.first.102, %a1.last.97
  %t109 = or i1 %t107, %t108
  %t110 = icmp slt i32 %t106, %a1.first.95
  %t111 = or i1 %t109, %t110
  %t112 = icmp sgt i32 %t106, %a1.last.97
  %t113 = or i1 %t111, %t112
  %t114 = icmp sle i32 %a1.first.102, %t106
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L409, label %L410, !prof !0
L409:
  br label %L405  ; slice bound outside array
L410:
  %t116 = sub i32 %a1.first.102, %a1.first.95
  %slice.data.117 = getelementptr inbounds [1 x i8], ptr %a.data.92, i32 %t116  ; &A (slice'FIRST)
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 0
  store i32 %a1.first.102, ptr %a1.first.addr.119
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.slot.118, i32 1
  store i32 %t106, ptr %a1.last.addr.120
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %slice.data.117, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr %a.bounds.slot.118, 1
  %t123 = getelementptr [5 x i8], ptr @.str19, i64 0, i64 0
  %fat.data.124 = insertvalue {ptr, ptr} undef, ptr %t123, 0
  %fat.125 = insertvalue {ptr, ptr} %fat.data.124, ptr @.bnd20, 1
  %t126 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat.122, {ptr, ptr} %fat.125)
  %t127 = icmp ne i8 %t126, 0
  br label %Lorelse_merge411
Lorelse_merge411:
  br label %Lorelse_done407
Lorelse_done407:
  %t128 = phi i1 [ true, %Lorelse_check408 ], [ %t127, %Lorelse_merge411 ]
  %t129 = zext i1 %t128 to i8
  %t131 = icmp ne i8 %t129, 0
  %t132 = xor i1 %t131, 1
  %t130 = zext i1 %t132 to i8
  %t133 = icmp ne i8 %t130, 0
  br label %Lorelse_merge412
Lorelse_merge412:
  br label %Lorelse_done401
Lorelse_done401:
  %t134 = phi i1 [ true, %Lorelse_check402 ], [ %t133, %Lorelse_merge412 ]
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L413, label %L414  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L413:
  ; [sparrow-jwt.adb:337:10]
  ; RETURN from Bearer_Token
  %t137 = getelementptr [0 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.138 = insertvalue {ptr, ptr} undef, ptr %t137, 0
  %fat.139 = insertvalue {ptr, ptr} %fat.data.138, ptr @.bnd21, 1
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
L414:
  br label %L395
  ; -- END IF
L395:
  ; [sparrow-jwt.adb:340:7]
  ; RETURN from Bearer_Token
  ; apply Authorization (symbol)
  %t158 = load {ptr, ptr}, ptr %authorization_s12337
  %a.data.159 = extractvalue {ptr, ptr} %t158, 0
  %a.bounds.160 = extractvalue {ptr, ptr} %t158, 1
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.160, i32 0
  %a1.first.162 = load i32, ptr %a1.first.addr.161
  %a1.last.addr.163 = getelementptr inbounds i32, ptr %a.bounds.160, i32 1
  %a1.last.164 = load i32, ptr %a1.last.addr.163
  %t165 = load i32, ptr %space_s12338, !range !9
  %t166 = add i32 0, 1
  %t168 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t165, i32 %t166)
  %t169 = extractvalue {i32, i1} %t168, 0
  %t170 = extractvalue {i32, i1} %t168, 1
  br i1 %t170, label %L415, label %L416, !prof !0
L415:
  br label %L405  ; arithmetic overflow
L416:
  %t172 = load {ptr, ptr}, ptr %authorization_s12337
  %a.bounds.173 = extractvalue {ptr, ptr} %t172, 1
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds.173, i32 1
  %a1.last.175 = load i32, ptr %a1.last.addr.174
  %t176 = icmp slt i32 %t169, %a1.first.162
  %t177 = icmp sgt i32 %t169, %a1.last.164
  %t178 = or i1 %t176, %t177
  %t179 = icmp slt i32 %a1.last.175, %a1.first.162
  %t180 = or i1 %t178, %t179
  %t181 = icmp sgt i32 %a1.last.175, %a1.last.164
  %t182 = or i1 %t180, %t181
  %t183 = icmp sle i32 %t169, %a1.last.175
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L417, label %L418, !prof !0
L417:
  br label %L405  ; slice bound outside array
L418:
  %t185 = sub i32 %t169, %a1.first.162
  %slice.data.186 = getelementptr inbounds [1 x i8], ptr %a.data.159, i32 %t185  ; &A (slice'FIRST)
  %a1.first.addr.188 = getelementptr inbounds i32, ptr %a.bounds.slot.187, i32 0
  store i32 %t169, ptr %a1.first.addr.188
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.slot.187, i32 1
  store i32 %a1.last.175, ptr %a1.last.addr.189
  %fat.data.190 = insertvalue {ptr, ptr} undef, ptr %slice.data.186, 0
  %fat.191 = insertvalue {ptr, ptr} %fat.data.190, ptr %a.bounds.slot.187, 1
  %a.data.192 = extractvalue {ptr, ptr} %fat.191, 0
  %a.bounds.193 = extractvalue {ptr, ptr} %fat.191, 1
  %a1.first.addr.194 = getelementptr inbounds i32, ptr %a.bounds.193, i32 0
  %a1.first.195 = load i32, ptr %a1.first.addr.194
  %a1.last.addr.196 = getelementptr inbounds i32, ptr %a.bounds.193, i32 1
  %a1.last.197 = load i32, ptr %a1.last.addr.196
  %t198 = sext i32 %a1.first.195 to i64
  %t199 = sext i32 %a1.last.197 to i64
  %t200 = sub i64 %t199, %t198
  %t201 = add i64 %t200, 1
  %t202 = icmp sgt i64 %t198, %t199
  %t203 = select i1 %t202, i64 0, i64 %t201
  %t204 = mul i64 %t203, 1
  %a.block.bytes.205 = add i64 %t204, 8  ; bounds and elements together
  %a.bounds.206 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.205)
  %a.data.207 = getelementptr i8, ptr %a.bounds.206, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.206, ptr %a.bounds.193, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.207, ptr %a.data.192, i64 %t204, i1 false)
  %fat.data.208 = insertvalue {ptr, ptr} undef, ptr %a.data.207, 0
  %fat.209 = insertvalue {ptr, ptr} %fat.data.208, ptr %a.bounds.206, 1
  ret {ptr, ptr} %fat.209
}


; Package body elaboration
define void @sparrow__jwt___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L420, label %L419, !prof !1  ; stack extent probe
L419:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L420
L420:
  ; elaborate Encoded_Header
  ; apply Encode (function)
  %t5 = getelementptr [27 x i8], ptr @.str21, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd22, 1
  %t9 = call {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %fat, i8 1)
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a1.first.addr.15 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.16 = load i32, ptr %a1.first.addr.15
  %a1.last.addr.17 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.18 = load i32, ptr %a1.last.addr.17
  %t19 = sext i32 %a1.first.16 to i64
  %t20 = sext i32 %a1.last.18 to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = call ptr @__ada_allocate (i64 %t24)
  %a.data = extractvalue {ptr, ptr} %t9, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t25, ptr %a.data, i64 %t24, i1 false)
  %t27 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %t27, i32 0
  store i32 %a1.first, ptr %a1.first.addr.28
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %t27, i32 1
  store i32 %a1.last, ptr %a1.last.addr.29
  %fat.data.30 = insertvalue {ptr, ptr} undef, ptr %t25, 0
  %fat.31 = insertvalue {ptr, ptr} %fat.data.30, ptr %t27, 1
  store {ptr, ptr} %fat.31, ptr @sparrow__jwt__encoded_header
  store i1 true, ptr @sparrow__jwt__to_key_s3015147798.elab  ; To_Key body elaborated
  store i1 true, ptr @sparrow__jwt__sign_s2615897632.elab  ; Sign body elaborated
  store i1 true, ptr @sparrow__jwt__sign_subject_s3678209258.elab  ; Sign_Subject body elaborated
  store i1 true, ptr @sparrow__jwt__check_signed_s3969510714.elab  ; Check_Signed body elaborated
  store i1 true, ptr @sparrow__jwt__verify_s3987756841.elab  ; Verify body elaborated
  store i1 true, ptr @sparrow__jwt__bearer_token_s2511072277.elab  ; Bearer_Token body elaborated
  store i1 true, ptr @sparrow__jwt.elab  ; Jwt body elaborated
  ret void
}


; String constants
@sparrow__jwt.elab = linkonce_odr global i1 false
@sparrow__jwt__to_key_s3015147798.elab = linkonce_odr global i1 false
@sparrow__jwt__sign_s2615897632.elab = linkonce_odr global i1 false
@sparrow__jwt__sign_subject_s3678209258.elab = linkonce_odr global i1 false
@sparrow__jwt__verify_s3987756841.elab = linkonce_odr global i1 false
@sparrow__jwt__bearer_token_s2511072277.elab = linkonce_odr global i1 false
@sparrow__jwt__check_signed_s3969510714.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@__rt_cbnd_1 = internal global i64 zeroinitializer
@__rt_type_2_size = internal global i64 0
@__rt_type_2_lo0 = internal global i64 0
@__rt_type_2_hi0 = internal global i64 0
@.str3 = private unnamed_addr constant [7 x i8] c"{\22sub\22:", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [7 x i8] c",\22iat\22:", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [7 x i8] c",\22exp\22:", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [1 x i8] c"}", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__jwt__seconds_of_s2246764923.elab = linkonce_odr global i1 false
@next_is_s12297.elab = linkonce_odr global i1 false
@digit_s12301.elab = linkonce_odr global i1 false
@is_digit_s12302.elab = linkonce_odr global i1 false
@.str7 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [2 x i8] c"eE", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [1 x i8] c"+", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@parse_segment_s12315.elab = linkonce_odr global i1 false
@seconds_s12319.elab = linkonce_odr global i1 false
@.str12 = private unnamed_addr constant [3 x i8] c"alg", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [3 x i8] c"exp", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [3 x i8] c"exp", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [3 x i8] c"nbf", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [3 x i8] c"nbf", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 48]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [5 x i8] c"HS256", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [6 x i8] c"Bearer", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [5 x i8] c"Token", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [27 x i8] c"{\22alg\22:\22HS256\22,\22typ\22:\22JWT\22}", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 27]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L814, label %L813, !prof !1  ; stack extent probe
L813:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L814
L814:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L816, label %L815, !prof !1
L815:
  br label %L817
L817:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L816:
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
declare ptr @sparrow__crypto__macs__to_hmac_key_s3692073962(i8, {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__crypto__macs__hmac_s3207821366(ptr nonnull readonly dereferenceable(149), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare i32 @sparrow__base64__decoded_length_s2598070833(i32)  ; SEPARATE-boundary callee
declare i32 @sparrow__json__member_s4135874505(ptr nonnull readonly, i32, {ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__json__kind_of_s2843593631(ptr nonnull readonly, i32)  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__json__value_s3969430348(ptr nonnull readonly, i32)  ; SEPARATE-boundary callee
declare void @sparrow__json__parse_s2921517333(ptr nonnull, {ptr, ptr}, ptr nonnull dereferenceable(1), ptr nonnull readonly dereferenceable(1))  ; SEPARATE-boundary callee
@sparrow__json__default_options = external global [1 x i8]  ; SEPARATE-boundary data
declare i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 -200000, i32 200001}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i32 0, i32 1048577}
!12 = !{i8 0, i8 3}
