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
declare {i32, i1} @llvm.ssub.with.overflow.i32 (i32, i32)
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
; FUNCTION Valid
  ; [sparrow-http-responses.ads:26:4]
; ============================================================
define i8 @sparrow__http__responses__valid_s3826106252(ptr nonnull readonly dereferenceable(51) %p0) inlinehint {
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
  %this_s12112 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-responses.ads:26:77]
  ; RETURN from Valid
  ; apply Valid (function)
  %t6 = getelementptr i8, ptr %this_s12112, i64 2  ; field
  %t7 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t6)
  %t8 = icmp ne i8 %t7, 0
  br label %Landthen_check5
Landthen_check5:
  br i1 %t8, label %Landthen_right3, label %Landthen_done4
Landthen_right3:
  ; apply Valid (function)
  %t10 = getelementptr i8, ptr %this_s12112, i64 23  ; field
  %t11 = call i8 @sparrow__buffers__valid_s2718500060(ptr %t10)
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_merge6
Landthen_merge6:
  br label %Landthen_done4
Landthen_done4:
  %t13 = phi i1 [ false, %Landthen_check5 ], [ %t12, %Landthen_merge6 ]
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; FUNCTION Fits_Line
  ; [sparrow-http-responses.adb:8:4]
; ============================================================
define i8 @sparrow__http__responses__fits_line_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12132 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12207 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12132
  ; [sparrow-http-responses.adb:9:7]
  ; RETURN from Fits_Line
  ; [sparrow-http-responses.adb:9:7]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-responses.adb:9:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12132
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
  br i1 %Symbol.none, label %L14, label %L11, !prof !5  ; -> loop.exit / loop.init
L11:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L12
L12:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12207  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12207  ; renamed address
  %t27 = load i8, ptr %t28
  %t30 = icmp eq i8 %t27, 9
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Lorelse_check17
Lorelse_check17:
  br i1 %t32, label %Lorelse_done16, label %Lorelse_right15
Lorelse_right15:
  %t34 = load ptr, ptr %symbol__component_s12207  ; renamed address
  %t33 = load i8, ptr %t34
  %t35 = add i8 0, 32
  %t36 = icmp uge i8 %t33, %t35
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_check20
Landthen_check20:
  br i1 %t38, label %Landthen_right18, label %Landthen_done19
Landthen_right18:
  %t40 = load ptr, ptr %symbol__component_s12207  ; renamed address
  %t39 = load i8, ptr %t40
  %t42 = icmp ne i8 %t39, 127
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Landthen_merge21
Landthen_merge21:
  br label %Landthen_done19
Landthen_done19:
  %t45 = phi i1 [ false, %Landthen_check20 ], [ %t44, %Landthen_merge21 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Lorelse_merge22
Lorelse_merge22:
  br label %Lorelse_done16
Lorelse_done16:
  %t48 = phi i1 [ true, %Lorelse_check17 ], [ %t47, %Lorelse_merge22 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br i1 %t50, label %L23, label %L24  ; the predicate decides / the domain goes on
L24:
  br label %L10
L23:
  br label %L13
L13:
  %t51 = icmp eq i64 %t25, %Symbol.last
  br i1 %t51, label %L14, label %L25  ; -> loop.exit / loop.inc
L25:
  %t52 = add nsw i64 %t25, 1
  store i64 %t52, ptr %t7
  br label %L12
L14:
  br label %L9
  ; -- the predicate decided the value before the domain ran out
L10:
  store i8 0, ptr %t6
  br label %L9
L9:
  %t53 = load i8, ptr %t6
  ret i8 %t53
}


; ============================================================
; FUNCTION Is_Name
  ; [sparrow-http-responses.adb:11:4]
; ============================================================
define i8 @sparrow__http__responses__is_name_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12136 = alloca {ptr, ptr}
  %t24 = alloca i8
  %symbol__component_s12209 = alloca ptr  ; the component this iteration names
  %t25 = alloca i64  ; which component the iteration is at
  %t47 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12136
  ; [sparrow-http-responses.adb:13:7]
  ; RETURN from Is_Name
  %t6 = load {ptr, ptr}, ptr %text_s12136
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
  br label %Landthen_check30
Landthen_check30:
  br i1 %t22, label %Landthen_right28, label %Landthen_done29
Landthen_right28:
  ; [sparrow-http-responses.adb:13:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t24
  ; [sparrow-http-responses.adb:13:17]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t26 = load {ptr, ptr}, ptr %text_s12136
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
  br i1 %Symbol.none, label %L36, label %L33, !prof !5  ; -> loop.exit / loop.init
L33:
  store i64 0, ptr %t25
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L34
L34:
  %t43 = load i64, ptr %t25
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t43  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12209  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t46 = load ptr, ptr %symbol__component_s12209  ; renamed address
  %t45 = load i8, ptr %t46
  store i1 true, ptr %t47
  %t48 = add i8 0, 97
  %t49 = add i8 0, 122
  %t50 = zext i8 %t45 to i32
  %t51 = zext i8 %t48 to i32
  %t52 = zext i8 %t49 to i32
  %t53 = icmp sge i32 %t50, %t51
  %t54 = icmp sle i32 %t50, %t52
  %t55 = and i1 %t53, %t54
  %t56 = xor i1 %t55, 1
  %t57 = load i1, ptr %t47
  %t58 = and i1 %t57, %t56
  store i1 %t58, ptr %t47
  %t59 = load i1, ptr %t47
  br i1 %t59, label %L38, label %L37  ; try the next choice while none has matched
L38:
  %t60 = add i8 0, 65
  %t61 = add i8 0, 90
  %t62 = zext i8 %t45 to i32
  %t63 = zext i8 %t60 to i32
  %t64 = zext i8 %t61 to i32
  %t65 = icmp sge i32 %t62, %t63
  %t66 = icmp sle i32 %t62, %t64
  %t67 = and i1 %t65, %t66
  %t68 = xor i1 %t67, 1
  %t69 = load i1, ptr %t47
  %t70 = and i1 %t69, %t68
  store i1 %t70, ptr %t47
  %t71 = load i1, ptr %t47
  br i1 %t71, label %L39, label %L37  ; try the next choice while none has matched
L39:
  %t72 = add i8 0, 48
  %t73 = add i8 0, 57
  %t74 = zext i8 %t45 to i32
  %t75 = zext i8 %t72 to i32
  %t76 = zext i8 %t73 to i32
  %t77 = icmp sge i32 %t74, %t75
  %t78 = icmp sle i32 %t74, %t76
  %t79 = and i1 %t77, %t78
  %t80 = xor i1 %t79, 1
  %t81 = load i1, ptr %t47
  %t82 = and i1 %t81, %t80
  store i1 %t82, ptr %t47
  %t83 = load i1, ptr %t47
  br i1 %t83, label %L40, label %L37  ; try the next choice while none has matched
L40:
  %t84 = add i8 0, 45
  %t85 = icmp eq i8 %t45, %t84
  %t86 = xor i1 %t85, 1
  %t87 = load i1, ptr %t47
  %t88 = and i1 %t87, %t86
  store i1 %t88, ptr %t47
  %t89 = load i1, ptr %t47
  br i1 %t89, label %L41, label %L37  ; try the next choice while none has matched
L41:
  %t90 = add i8 0, 95
  %t91 = icmp eq i8 %t45, %t90
  %t92 = xor i1 %t91, 1
  %t93 = load i1, ptr %t47
  %t94 = and i1 %t93, %t92
  store i1 %t94, ptr %t47
  %t95 = load i1, ptr %t47
  br i1 %t95, label %L42, label %L37  ; try the next choice while none has matched
L42:
  %t96 = add i8 0, 46
  %t97 = icmp eq i8 %t45, %t96
  %t98 = xor i1 %t97, 1
  %t99 = load i1, ptr %t47
  %t100 = and i1 %t99, %t98
  store i1 %t100, ptr %t47
  %t101 = load i1, ptr %t47
  br i1 %t101, label %L43, label %L37  ; try the next choice while none has matched
L43:
  %t102 = add i8 0, 33
  %t103 = icmp eq i8 %t45, %t102
  %t104 = xor i1 %t103, 1
  %t105 = load i1, ptr %t47
  %t106 = and i1 %t105, %t104
  store i1 %t106, ptr %t47
  %t107 = load i1, ptr %t47
  br i1 %t107, label %L44, label %L37  ; try the next choice while none has matched
L44:
  %t108 = add i8 0, 35
  %t109 = icmp eq i8 %t45, %t108
  %t110 = xor i1 %t109, 1
  %t111 = load i1, ptr %t47
  %t112 = and i1 %t111, %t110
  store i1 %t112, ptr %t47
  %t113 = load i1, ptr %t47
  br i1 %t113, label %L45, label %L37  ; try the next choice while none has matched
L45:
  %t114 = add i8 0, 36
  %t115 = icmp eq i8 %t45, %t114
  %t116 = xor i1 %t115, 1
  %t117 = load i1, ptr %t47
  %t118 = and i1 %t117, %t116
  store i1 %t118, ptr %t47
  %t119 = load i1, ptr %t47
  br i1 %t119, label %L46, label %L37  ; try the next choice while none has matched
L46:
  %t120 = add i8 0, 37
  %t121 = icmp eq i8 %t45, %t120
  %t122 = xor i1 %t121, 1
  %t123 = load i1, ptr %t47
  %t124 = and i1 %t123, %t122
  store i1 %t124, ptr %t47
  %t125 = load i1, ptr %t47
  br i1 %t125, label %L47, label %L37  ; try the next choice while none has matched
L47:
  %t126 = add i8 0, 38
  %t127 = icmp eq i8 %t45, %t126
  %t128 = xor i1 %t127, 1
  %t129 = load i1, ptr %t47
  %t130 = and i1 %t129, %t128
  store i1 %t130, ptr %t47
  %t131 = load i1, ptr %t47
  br i1 %t131, label %L48, label %L37  ; try the next choice while none has matched
L48:
  %t132 = add i8 0, 39
  %t133 = icmp eq i8 %t45, %t132
  %t134 = xor i1 %t133, 1
  %t135 = load i1, ptr %t47
  %t136 = and i1 %t135, %t134
  store i1 %t136, ptr %t47
  %t137 = load i1, ptr %t47
  br i1 %t137, label %L49, label %L37  ; try the next choice while none has matched
L49:
  %t138 = add i8 0, 42
  %t139 = icmp eq i8 %t45, %t138
  %t140 = xor i1 %t139, 1
  %t141 = load i1, ptr %t47
  %t142 = and i1 %t141, %t140
  store i1 %t142, ptr %t47
  %t143 = load i1, ptr %t47
  br i1 %t143, label %L50, label %L37  ; try the next choice while none has matched
L50:
  %t144 = add i8 0, 43
  %t145 = icmp eq i8 %t45, %t144
  %t146 = xor i1 %t145, 1
  %t147 = load i1, ptr %t47
  %t148 = and i1 %t147, %t146
  store i1 %t148, ptr %t47
  %t149 = load i1, ptr %t47
  br i1 %t149, label %L51, label %L37  ; try the next choice while none has matched
L51:
  %t150 = add i8 0, 94
  %t151 = icmp eq i8 %t45, %t150
  %t152 = xor i1 %t151, 1
  %t153 = load i1, ptr %t47
  %t154 = and i1 %t153, %t152
  store i1 %t154, ptr %t47
  %t155 = load i1, ptr %t47
  br i1 %t155, label %L52, label %L37  ; try the next choice while none has matched
L52:
  %t156 = add i8 0, 96
  %t157 = icmp eq i8 %t45, %t156
  %t158 = xor i1 %t157, 1
  %t159 = load i1, ptr %t47
  %t160 = and i1 %t159, %t158
  store i1 %t160, ptr %t47
  %t161 = load i1, ptr %t47
  br i1 %t161, label %L53, label %L37  ; try the next choice while none has matched
L53:
  %t162 = add i8 0, 124
  %t163 = icmp eq i8 %t45, %t162
  %t164 = xor i1 %t163, 1
  %t165 = load i1, ptr %t47
  %t166 = and i1 %t165, %t164
  store i1 %t166, ptr %t47
  %t167 = load i1, ptr %t47
  br i1 %t167, label %L54, label %L37  ; try the next choice while none has matched
L54:
  %t168 = add i8 0, 126
  %t169 = icmp eq i8 %t45, %t168
  %t170 = xor i1 %t169, 1
  %t171 = load i1, ptr %t47
  %t172 = and i1 %t171, %t170
  store i1 %t172, ptr %t47
  br label %L37
L37:
  %t173 = load i1, ptr %t47
  %t174 = xor i1 %t173, 1
  %t175 = zext i1 %t174 to i8
  %t176 = icmp ne i8 %t175, 0
  br i1 %t176, label %L55, label %L56  ; the predicate decides / the domain goes on
L56:
  br label %L32
L55:
  br label %L35
L35:
  %t177 = icmp eq i64 %t43, %Symbol.last
  br i1 %t177, label %L36, label %L57  ; -> loop.exit / loop.inc
L57:
  %t178 = add nsw i64 %t43, 1
  store i64 %t178, ptr %t25
  br label %L34
L36:
  br label %L31
  ; -- the predicate decided the value before the domain ran out
L32:
  store i8 0, ptr %t24
  br label %L31
L31:
  %t179 = load i8, ptr %t24
  %t180 = icmp ne i8 %t179, 0
  br label %Landthen_merge58
Landthen_merge58:
  br label %Landthen_done29
Landthen_done29:
  %t181 = phi i1 [ false, %Landthen_check30 ], [ %t180, %Landthen_merge58 ]
  %t182 = zext i1 %t181 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t182
}


; ============================================================
; PROCEDURE Set_Header
  ; [sparrow-http-responses.adb:21:4]
; ============================================================
define void @sparrow__http__responses__set_header_s3016099915(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2) {
entry:
  %name_s12140 = alloca {ptr, ptr}
  %value_s12141 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L60, label %L59, !prof !1  ; stack extent probe
L59:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L60
L60:
  %this_s12139 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12140
  store {ptr, ptr} %p2, ptr %value_s12141
  ; [sparrow-http-responses.adb:22:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Name (function)
  %t5 = load {ptr, ptr}, ptr %name_s12140
  %t6 = call i8 @sparrow__http__responses__is_name_s3862502820({ptr, ptr} %t5)
  %t7 = icmp ne i8 %t6, 0
  br label %Landthen_check64
Landthen_check64:
  br i1 %t7, label %Landthen_right62, label %Landthen_done63
Landthen_right62:
  ; apply Fits_Line (function)
  %t8 = load {ptr, ptr}, ptr %value_s12141
  %t9 = call i8 @sparrow__http__responses__fits_line_s3862502820({ptr, ptr} %t8)
  %t10 = icmp ne i8 %t9, 0
  br label %Landthen_merge65
Landthen_merge65:
  br label %Landthen_done63
Landthen_done63:
  %t11 = phi i1 [ false, %Landthen_check64 ], [ %t10, %Landthen_merge65 ]
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L66, label %L67  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L66:
  ; [sparrow-http-responses.adb:23:10]
  ; CALL Append
  ; apply Append (procedure)
  %t15 = getelementptr i8, ptr %this_s12139, i64 2  ; field
  %t16 = load {ptr, ptr}, ptr %name_s12140
  call void @sparrow__buffers__append_s3228682939(ptr %t15, {ptr, ptr} %t16)
  ; [sparrow-http-responses.adb:24:10]
  ; CALL Append
  ; apply Append (procedure)
  %t18 = getelementptr i8, ptr %this_s12139, i64 2  ; field
  %t19 = getelementptr [2 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t19, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t18, {ptr, ptr} %fat)
  ; [sparrow-http-responses.adb:25:10]
  ; CALL Append
  ; apply Append (procedure)
  %t23 = getelementptr i8, ptr %this_s12139, i64 2  ; field
  %t24 = load {ptr, ptr}, ptr %value_s12141
  call void @sparrow__buffers__append_s3228682939(ptr %t23, {ptr, ptr} %t24)
  ; [sparrow-http-responses.adb:26:10]
  ; CALL Append
  ; apply Append (procedure)
  %t26 = getelementptr i8, ptr %this_s12139, i64 2  ; field
  %t27 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %t26, {ptr, ptr} %t27)
  br label %L61
L67:
  br label %L61
  ; -- END IF
L61:
  ret void
}


; ============================================================
; PROCEDURE Set_Content_Type
  ; [sparrow-http-responses.adb:30:4]
; ============================================================
define void @sparrow__http__responses__set_content_type_s2600652651(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1) {
entry:
  %media_type_s12143 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L69, label %L68, !prof !1  ; stack extent probe
L68:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L69
L69:
  %this_s12142 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %media_type_s12143
  ; [sparrow-http-responses.adb:31:7]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t6 = getelementptr [12 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %t9 = load {ptr, ptr}, ptr %media_type_s12143
  call void @sparrow__http__responses__set_header_s3016099915(ptr %this_s12142, {ptr, ptr} %fat, {ptr, ptr} %t9)
  ret void
}


; ============================================================
; FUNCTION Line_End
  ; [sparrow-http-responses.adb:39:4]
; ============================================================
define i32 @sparrow__http__responses__line_end_s2920819091({ptr, ptr} %p0, i32 %p1) {
entry:
  %text_s12145 = alloca {ptr, ptr}
  %start_s12146 = alloca i32
  %index_s12147 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12145
  store i32 %p1, ptr %start_s12146
  ; [sparrow-http-responses.adb:42:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = load i32, ptr %start_s12146, !range !7
  %t7 = load {ptr, ptr}, ptr %text_s12145
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = add i32 0, 1
  %t13 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L72, label %L73, !prof !0
L72:
  br label %L74
L74:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L73:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t14
  br i1 %Index.range.null, label %L78, label %L75, !prof !5  ; -> loop.exit / loop.init
L75:
  store i32 %t5, ptr %index_s12147
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L76
L76:
  %t19 = load i32, ptr %index_s12147
  ; [sparrow-http-responses.adb:43:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t20 = load {ptr, ptr}, ptr %text_s12145
  %a.data = extractvalue {ptr, ptr} %t20, 0
  %a.bounds.22 = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.22, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %a.bounds.22, i32 1
  %a1.last.26 = load i32, ptr %a1.last.addr.25
  %t27 = load i32, ptr %index_s12147, !range !7
  %a.last = sext i32 %t27 to i64
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last.26 to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L80, label %L81, !prof !0
L80:
  br label %L74  ; index check failed
L81:
  %t37 = sext i32 %t27 to i64
  %t38 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t37, %t38  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t43 = icmp eq i8 %a.elt, 13
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br label %Landthen_check84
Landthen_check84:
  br i1 %t45, label %Landthen_right82, label %Landthen_done83
Landthen_right82:
  ; apply Text (symbol)
  %t46 = load {ptr, ptr}, ptr %text_s12145
  %a.data.47 = extractvalue {ptr, ptr} %t46, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %t53 = load i32, ptr %index_s12147, !range !7
  %t54 = add i32 0, 1
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L85, label %L86, !prof !0
L85:
  br label %L74  ; arithmetic overflow
L86:
  %a.last.59 = sext i32 %t57 to i64
  %t60 = sext i32 %a1.first.50 to i64
  %t61 = sext i32 %a1.last.52 to i64
  %index.offset.62 = sub i64 %a.last.59, %t60  ; index - first
  %t63 = sub i64 %t61, %t60
  %t64 = add i64 %t63, 1
  %t65 = icmp slt i64 %t64, 1
  %index.room.66 = select i1 %t65, i64 0, i64 %t64  ; the elements
  %index.outside.67 = icmp uge i64 %index.offset.62, %index.room.66
  br i1 %index.outside.67, label %L87, label %L88, !prof !0
L87:
  br label %L74  ; index check failed
L88:
  %t68 = sext i32 %t57 to i64
  %t69 = sext i32 %a1.first.50 to i64
  %elt.offset.70 = sub nsw i64 %t68, %t69  ; index - A'FIRST
  %a.elt.addr.71 = getelementptr inbounds i8, ptr %a.data.47, i64 %elt.offset.70  ; &A (I)
  %a.elt.72 = load i8, ptr %a.elt.addr.71  ; A (I)
  %t74 = icmp eq i8 %a.elt.72, 10
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br label %Landthen_merge89
Landthen_merge89:
  br label %Landthen_done83
Landthen_done83:
  %t77 = phi i1 [ false, %Landthen_check84 ], [ %t76, %Landthen_merge89 ]
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L90, label %L91  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L90:
  ; [sparrow-http-responses.adb:44:13]
  ; RETURN from Line_End
  %t80 = load i32, ptr %index_s12147, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t80
L91:
  br label %L79
  ; -- END IF
L79:
  br label %L77
L77:
  %Index.at.last = icmp eq i32 %t19, %t14
  br i1 %Index.at.last, label %L78, label %L92  ; -> loop.exit / loop.inc
L92:
  %t82 = add nsw i32 %t19, 1
  store i32 %t82, ptr %index_s12147
  br label %L76
L78:
  ; [sparrow-http-responses.adb:47:7]
  ; RETURN from Line_End
  %t84 = load {ptr, ptr}, ptr %text_s12145
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = add i32 0, 1
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.87, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L93, label %L94, !prof !0
L93:
  br label %L74  ; arithmetic overflow
L94:
  ret i32 %t91
}


; ============================================================
; FUNCTION Colon_Of
  ; [sparrow-http-responses.adb:51:4]
; ============================================================
define i32 @sparrow__http__responses__colon_of_s2205203288({ptr, ptr} %p0, i32 %p1, i32 %p2) {
entry:
  %text_s12149 = alloca {ptr, ptr}
  %start_s12150 = alloca i32
  %stop_s12151 = alloca i32
  %index_s12152 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12149
  store i32 %p1, ptr %start_s12150
  store i32 %p2, ptr %stop_s12151
  ; [sparrow-http-responses.adb:54:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = load i32, ptr %start_s12150, !range !7
  %t6 = load i32, ptr %stop_s12151, !range !7
  %t7 = add i32 0, 1
  %t9 = sub nsw i32 %t6, %t7  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t9
  br i1 %Index.range.null, label %L100, label %L97, !prof !5  ; -> loop.exit / loop.init
L97:
  store i32 %t5, ptr %index_s12152
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
L98:
  %t12 = load i32, ptr %index_s12152
  ; [sparrow-http-responses.adb:55:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t13 = load {ptr, ptr}, ptr %text_s12149
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = load i32, ptr %index_s12152, !range !7
  %a.last = sext i32 %t20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L102, label %L103, !prof !0
L102:
  br label %L104
L104:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; index check failed
  unreachable
L103:
  %t31 = sext i32 %t20 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t36 = add i8 0, 58
  %t37 = icmp eq i8 %a.elt, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L105, label %L106  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L105:
  ; [sparrow-http-responses.adb:56:13]
  ; RETURN from Colon_Of
  %t40 = load i32, ptr %index_s12152, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t40
L106:
  br label %L101
  ; -- END IF
L101:
  br label %L99
L99:
  %Index.at.last = icmp eq i32 %t12, %t9
  br i1 %Index.at.last, label %L100, label %L107  ; -> loop.exit / loop.inc
L107:
  %t42 = add nsw i32 %t12, 1
  store i32 %t42, ptr %index_s12152
  br label %L98
L100:
  ; [sparrow-http-responses.adb:59:7]
  ; RETURN from Colon_Of
  %t43 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t43
}


; ============================================================
; FUNCTION Header
  ; [sparrow-http-responses.adb:62:4]
; ============================================================
define {ptr, ptr} @sparrow__http__responses__header_s3897041323(ptr nonnull readonly dereferenceable(51) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12154 = alloca {ptr, ptr}
  %text_s12155 = alloca {ptr, ptr}
  %start_s12156 = alloca i32
  %stop_s12157 = alloca i32
  %colon_s12158 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %first_s12159 = alloca i32
  %last_s12160 = alloca i32
  %t109 = alloca i1  ; membership choices
  %t168 = alloca i1  ; membership choices
  %a.bounds.slot.217 = alloca [2 x i32]  ; bounds for 1 dims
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
  %this_s12153 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12154
  ; [sparrow-http-responses.adb:63:7]
  ; CONST Text : {ptr, ptr}
  ; apply Content (function)
  %t6 = getelementptr i8, ptr %this_s12153, i64 2  ; field
  %t7 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t6)
  store {ptr, ptr} %t7, ptr %text_s12155  ; the object IS the result
  ; [sparrow-http-responses.adb:64:7]
  ; VAR Start : i32
  %t8 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t8, ptr %start_s12156
  ; [sparrow-http-responses.adb:66:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L110
  ; -- loop header (L110)
L110:
  ; -- WHILE condition
  %t10 = load i32, ptr %start_s12156, !range !7
  %t12 = load {ptr, ptr}, ptr %text_s12155
  %a.bounds = extractvalue {ptr, ptr} %t12, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = icmp sle i32 %t10, %a1.last
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L111, label %L112  ; WHILE cond -> body/exit
  ; -- loop body (L111)
L111:
  ; [sparrow-http-responses.adb:67:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-responses.adb:68:13]
  ; CONST Stop : i32
  ; apply Line_End (function)
  %t19 = load {ptr, ptr}, ptr %text_s12155
  %t20 = load i32, ptr %start_s12156, !range !7
  %t21 = call i32 @sparrow__http__responses__line_end_s2920819091({ptr, ptr} %t19, i32 %t20)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t21, ptr %stop_s12157
  ; [sparrow-http-responses.adb:69:13]
  ; CONST Colon : i32
  ; apply Colon_Of (function)
  %t22 = load {ptr, ptr}, ptr %text_s12155
  %t23 = load i32, ptr %start_s12156, !range !7
  %t24 = load i32, ptr %stop_s12157, !range !7
  %t25 = call i32 @sparrow__http__responses__colon_of_s2205203288({ptr, ptr} %t22, i32 %t23, i32 %t24)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t25, ptr %colon_s12158
  ; [sparrow-http-responses.adb:71:13]
  ; IF statement
  ; -- evaluate condition
  %t26 = load i32, ptr %colon_s12158, !range !8
  %t27 = add i32 0, 0
  %t28 = icmp sgt i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Landthen_check116
Landthen_check116:
  br i1 %t30, label %Landthen_right114, label %Landthen_done115
Landthen_right114:
  ; apply Equal_Ignoring_Case (function)
  ; apply Text (symbol)
  %t31 = load {ptr, ptr}, ptr %text_s12155
  %a.data = extractvalue {ptr, ptr} %t31, 0
  %a.bounds.33 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.33, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.33, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = load i32, ptr %start_s12156, !range !7
  %t39 = load i32, ptr %colon_s12158, !range !8
  %t40 = add i32 0, 1
  %t42 = sub nsw i32 %t39, %t40  ; wrapping here is erroneous or impossible
  %t43 = icmp slt i32 %t38, %a1.first
  %t44 = icmp sgt i32 %t38, %a1.last.37
  %t45 = or i1 %t43, %t44
  %t46 = icmp slt i32 %t42, %a1.first
  %t47 = or i1 %t45, %t46
  %t48 = icmp sgt i32 %t42, %a1.last.37
  %t49 = or i1 %t47, %t48
  %t50 = icmp sle i32 %t38, %t42
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L117, label %L118, !prof !0
L117:
  br label %L119
L119:
  %t52 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t52)  ; slice bound outside array
  unreachable
L118:
  %t53 = sub i32 %t38, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t53  ; &A (slice'FIRST)
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t38, ptr %a1.first.addr.56
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t42, ptr %a1.last.addr.57
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t60 = load {ptr, ptr}, ptr %name_s12154
  %t61 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t60)
  %t62 = icmp ne i8 %t61, 0
  br label %Landthen_merge120
Landthen_merge120:
  br label %Landthen_done115
Landthen_done115:
  %t63 = phi i1 [ false, %Landthen_check116 ], [ %t62, %Landthen_merge120 ]
  %t64 = zext i1 %t63 to i8
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L121, label %L122  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L121:
  ; [sparrow-http-responses.adb:72:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-responses.adb:73:19]
  ; VAR First : i32
  %t66 = load i32, ptr %colon_s12158, !range !8
  %t67 = add i32 0, 1
  %t69 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t66, i32 %t67)
  %t70 = extractvalue {i32, i1} %t69, 0
  %t71 = extractvalue {i32, i1} %t69, 1
  br i1 %t71, label %L123, label %L124, !prof !0
L123:
  br label %L119  ; arithmetic overflow
L124:
  %t74 = icmp sge i32 %t70, 1
  %t75 = icmp sle i32 %t70, 2147483647
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L126, label %L125, !prof !1
L125:
  br label %L119  ; bound check
L126:
  store i32 %t70, ptr %first_s12159
  ; [sparrow-http-responses.adb:74:19]
  ; VAR Last : i32
  %t77 = load i32, ptr %stop_s12157, !range !7
  %t78 = add i32 0, 1
  %t80 = sub nsw i32 %t77, %t78  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t80, ptr %last_s12160
  ; [sparrow-http-responses.adb:76:19]
  ; LOOP (anonymous)
  %iteration.mark.81 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L127
  ; -- loop header (L127)
L127:
  ; -- WHILE condition
  %t82 = load i32, ptr %first_s12159, !range !7
  %t83 = load i32, ptr %last_s12160, !range !8
  %t84 = icmp sle i32 %t82, %t83
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_check132
Landthen_check132:
  br i1 %t86, label %Landthen_right130, label %Landthen_done131
Landthen_right130:
  ; apply Text (symbol)
  %t87 = load {ptr, ptr}, ptr %text_s12155
  %a.data.88 = extractvalue {ptr, ptr} %t87, 0
  %a.bounds.89 = extractvalue {ptr, ptr} %t87, 1
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.89, i32 0
  %a1.first.91 = load i32, ptr %a1.first.addr.90
  %a1.last.addr.92 = getelementptr inbounds i32, ptr %a.bounds.89, i32 1
  %a1.last.93 = load i32, ptr %a1.last.addr.92
  %t94 = load i32, ptr %first_s12159, !range !7
  %a.last = sext i32 %t94 to i64
  %t96 = sext i32 %a1.first.91 to i64
  %t97 = sext i32 %a1.last.93 to i64
  %index.offset = sub i64 %a.last, %t96  ; index - first
  %t99 = sub i64 %t97, %t96
  %t100 = add i64 %t99, 1
  %t101 = icmp slt i64 %t100, 1
  %index.room = select i1 %t101, i64 0, i64 %t100  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L133, label %L134, !prof !0
L133:
  br label %L119  ; index check failed
L134:
  %t104 = sext i32 %t94 to i64
  %t105 = sext i32 %a1.first.91 to i64
  %elt.offset = sub nsw i64 %t104, %t105  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.88, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t109
  %t110 = add i8 0, 32
  %t111 = icmp eq i8 %a.elt, %t110
  %t112 = xor i1 %t111, 1
  %t113 = load i1, ptr %t109
  %t114 = and i1 %t113, %t112
  store i1 %t114, ptr %t109
  %t115 = load i1, ptr %t109
  br i1 %t115, label %L136, label %L135  ; try the next choice while none has matched
L136:
  %t117 = icmp eq i8 %a.elt, 9
  %t118 = xor i1 %t117, 1
  %t119 = load i1, ptr %t109
  %t120 = and i1 %t119, %t118
  store i1 %t120, ptr %t109
  br label %L135
L135:
  %t121 = load i1, ptr %t109
  %t122 = xor i1 %t121, 1
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Landthen_merge137
Landthen_merge137:
  br label %Landthen_done131
Landthen_done131:
  %t125 = phi i1 [ false, %Landthen_check132 ], [ %t124, %Landthen_merge137 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L128, label %L129  ; WHILE cond -> body/exit
  ; -- loop body (L128)
L128:
  ; [sparrow-http-responses.adb:77:22]
  ; ASSIGN First :=
  %t128 = load i32, ptr %first_s12159, !range !7
  %t129 = add i32 0, 1
  %t131 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t128, i32 %t129)
  %t132 = extractvalue {i32, i1} %t131, 0
  %t133 = extractvalue {i32, i1} %t131, 1
  br i1 %t133, label %L138, label %L139, !prof !0
L138:
  br label %L119  ; arithmetic overflow
L139:
  %t137 = icmp sge i32 %t132, 1
  %t138 = icmp sle i32 %t132, 2147483647
  %t139 = and i1 %t137, %t138
  br i1 %t139, label %L141, label %L140, !prof !1
L140:
  br label %L119  ; bound check
L141:
  store i32 %t132, ptr %first_s12159  ; assignment
  ; -- back to loop header
  br label %L127
  ; -- END LOOP (L129)
L129:
  ; [sparrow-http-responses.adb:79:19]
  ; LOOP (anonymous)
  %iteration.mark.140 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L142
  ; -- loop header (L142)
L142:
  ; -- WHILE condition
  %t141 = load i32, ptr %last_s12160, !range !8
  %t142 = load i32, ptr %first_s12159, !range !7
  %t143 = icmp sge i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br label %Landthen_check147
Landthen_check147:
  br i1 %t145, label %Landthen_right145, label %Landthen_done146
Landthen_right145:
  ; apply Text (symbol)
  %t146 = load {ptr, ptr}, ptr %text_s12155
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = load i32, ptr %last_s12160, !range !8
  %a.last.154 = sext i32 %t153 to i64
  %t155 = sext i32 %a1.first.150 to i64
  %t156 = sext i32 %a1.last.152 to i64
  %index.offset.157 = sub i64 %a.last.154, %t155  ; index - first
  %t158 = sub i64 %t156, %t155
  %t159 = add i64 %t158, 1
  %t160 = icmp slt i64 %t159, 1
  %index.room.161 = select i1 %t160, i64 0, i64 %t159  ; the elements
  %index.outside.162 = icmp uge i64 %index.offset.157, %index.room.161
  br i1 %index.outside.162, label %L148, label %L149, !prof !0
L148:
  br label %L119  ; index check failed
L149:
  %t163 = sext i32 %t153 to i64
  %t164 = sext i32 %a1.first.150 to i64
  %elt.offset.165 = sub nsw i64 %t163, %t164  ; index - A'FIRST
  %a.elt.addr.166 = getelementptr inbounds i8, ptr %a.data.147, i64 %elt.offset.165  ; &A (I)
  %a.elt.167 = load i8, ptr %a.elt.addr.166  ; A (I)
  store i1 true, ptr %t168
  %t169 = add i8 0, 32
  %t170 = icmp eq i8 %a.elt.167, %t169
  %t171 = xor i1 %t170, 1
  %t172 = load i1, ptr %t168
  %t173 = and i1 %t172, %t171
  store i1 %t173, ptr %t168
  %t174 = load i1, ptr %t168
  br i1 %t174, label %L151, label %L150  ; try the next choice while none has matched
L151:
  %t176 = icmp eq i8 %a.elt.167, 9
  %t177 = xor i1 %t176, 1
  %t178 = load i1, ptr %t168
  %t179 = and i1 %t178, %t177
  store i1 %t179, ptr %t168
  br label %L150
L150:
  %t180 = load i1, ptr %t168
  %t181 = xor i1 %t180, 1
  %t182 = zext i1 %t181 to i8
  %t183 = icmp ne i8 %t182, 0
  br label %Landthen_merge152
Landthen_merge152:
  br label %Landthen_done146
Landthen_done146:
  %t184 = phi i1 [ false, %Landthen_check147 ], [ %t183, %Landthen_merge152 ]
  %t185 = zext i1 %t184 to i8
  %t186 = icmp ne i8 %t185, 0
  br i1 %t186, label %L143, label %L144  ; WHILE cond -> body/exit
  ; -- loop body (L143)
L143:
  ; [sparrow-http-responses.adb:80:22]
  ; ASSIGN Last :=
  %t187 = load i32, ptr %last_s12160, !range !8
  %t188 = add i32 0, 1
  %t190 = sub nsw i32 %t187, %t188  ; wrapping here is erroneous or impossible
  %t194 = icmp sge i32 %t190, 0
  %t195 = icmp sle i32 %t190, 2147483647
  %t196 = and i1 %t194, %t195
  br i1 %t196, label %L154, label %L153, !prof !1
L153:
  br label %L119  ; bound check
L154:
  store i32 %t190, ptr %last_s12160  ; assignment
  ; -- back to loop header
  br label %L142
  ; -- END LOOP (L144)
L144:
  ; [sparrow-http-responses.adb:82:19]
  ; RETURN from Header
  ; apply Text (symbol)
  %t197 = load {ptr, ptr}, ptr %text_s12155
  %a.data.198 = extractvalue {ptr, ptr} %t197, 0
  %a.bounds.199 = extractvalue {ptr, ptr} %t197, 1
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.199, i32 0
  %a1.first.201 = load i32, ptr %a1.first.addr.200
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.199, i32 1
  %a1.last.203 = load i32, ptr %a1.last.addr.202
  %t204 = load i32, ptr %first_s12159, !range !7
  %t205 = load i32, ptr %last_s12160, !range !8
  %t206 = icmp slt i32 %t204, %a1.first.201
  %t207 = icmp sgt i32 %t204, %a1.last.203
  %t208 = or i1 %t206, %t207
  %t209 = icmp slt i32 %t205, %a1.first.201
  %t210 = or i1 %t208, %t209
  %t211 = icmp sgt i32 %t205, %a1.last.203
  %t212 = or i1 %t210, %t211
  %t213 = icmp sle i32 %t204, %t205
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L155, label %L156, !prof !0
L155:
  br label %L119  ; slice bound outside array
L156:
  %t215 = sub i32 %t204, %a1.first.201
  %slice.data.216 = getelementptr inbounds [1 x i8], ptr %a.data.198, i32 %t215  ; &A (slice'FIRST)
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 0
  store i32 %t204, ptr %a1.first.addr.218
  %a1.last.addr.219 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 1
  store i32 %t205, ptr %a1.last.addr.219
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %slice.data.216, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr %a.bounds.slot.217, 1
  %a.data.222 = extractvalue {ptr, ptr} %fat.221, 0
  %a.bounds.223 = extractvalue {ptr, ptr} %fat.221, 1
  %a1.first.addr.224 = getelementptr inbounds i32, ptr %a.bounds.223, i32 0
  %a1.first.225 = load i32, ptr %a1.first.addr.224
  %a1.last.addr.226 = getelementptr inbounds i32, ptr %a.bounds.223, i32 1
  %a1.last.227 = load i32, ptr %a1.last.addr.226
  %t228 = sext i32 %a1.first.225 to i64
  %t229 = sext i32 %a1.last.227 to i64
  %t230 = sub i64 %t229, %t228
  %t231 = add i64 %t230, 1
  %t232 = icmp sgt i64 %t228, %t229
  %t233 = select i1 %t232, i64 0, i64 %t231
  %t234 = mul i64 %t233, 1
  %a.block.bytes = add i64 %t234, 8  ; bounds and elements together
  %a.bounds.236 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.237 = getelementptr i8, ptr %a.bounds.236, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.236, ptr %a.bounds.223, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.237, ptr %a.data.222, i64 %t234, i1 false)
  %fat.data.238 = insertvalue {ptr, ptr} undef, ptr %a.data.237, 0
  %fat.239 = insertvalue {ptr, ptr} %fat.data.238, ptr %a.bounds.236, 1
  ret {ptr, ptr} %fat.239
L122:
  br label %L113
  ; -- END IF
L113:
  ; [sparrow-http-responses.adb:85:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t240 = load i32, ptr %stop_s12157, !range !7
  %t242 = load {ptr, ptr}, ptr %text_s12155
  %a.bounds.243 = extractvalue {ptr, ptr} %t242, 1
  %a1.last.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.245 = load i32, ptr %a1.last.addr.244
  %t246 = add i32 0, 2
  %t248 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.245, i32 %t246)
  %t249 = extractvalue {i32, i1} %t248, 0
  %t250 = extractvalue {i32, i1} %t248, 1
  br i1 %t250, label %L157, label %L158, !prof !0
L157:
  br label %L119  ; arithmetic overflow
L158:
  %t251 = icmp sgt i32 %t240, %t249
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br i1 %t253, label %L160, label %L159
L160:
  br label %L112
L159:
  ; [sparrow-http-responses.adb:86:13]
  ; ASSIGN Start :=
  %t254 = load i32, ptr %stop_s12157, !range !7
  %t255 = add i32 0, 2
  %t257 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t254, i32 %t255)
  %t258 = extractvalue {i32, i1} %t257, 0
  %t259 = extractvalue {i32, i1} %t257, 1
  br i1 %t259, label %L161, label %L162, !prof !0
L161:
  br label %L119  ; arithmetic overflow
L162:
  %t263 = icmp sge i32 %t258, 1
  %t264 = icmp sle i32 %t258, 2147483647
  %t265 = and i1 %t263, %t264
  br i1 %t265, label %L164, label %L163, !prof !1
L163:
  br label %L119  ; bound check
L164:
  store i32 %t258, ptr %start_s12156  ; assignment
  ; -- back to loop header
  br label %L110
  ; -- END LOOP (L112)
L112:
  ; [sparrow-http-responses.adb:89:7]
  ; RETURN from Header
  %t266 = getelementptr [0 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.267 = insertvalue {ptr, ptr} undef, ptr %t266, 0
  %fat.268 = insertvalue {ptr, ptr} %fat.data.267, ptr @.bnd3, 1
  %a.data.269 = extractvalue {ptr, ptr} %fat.268, 0
  %a.bounds.270 = extractvalue {ptr, ptr} %fat.268, 1
  %a1.first.addr.271 = getelementptr inbounds i32, ptr %a.bounds.270, i32 0
  %a1.first.272 = load i32, ptr %a1.first.addr.271
  %a1.last.addr.273 = getelementptr inbounds i32, ptr %a.bounds.270, i32 1
  %a1.last.274 = load i32, ptr %a1.last.addr.273
  %t275 = sext i32 %a1.first.272 to i64
  %t276 = sext i32 %a1.last.274 to i64
  %t277 = sub i64 %t276, %t275
  %t278 = add i64 %t277, 1
  %t279 = icmp sgt i64 %t275, %t276
  %t280 = select i1 %t279, i64 0, i64 %t278
  %t281 = mul i64 %t280, 1
  %a.block.bytes.282 = add i64 %t281, 8  ; bounds and elements together
  %a.bounds.283 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.282)
  %a.data.284 = getelementptr i8, ptr %a.bounds.283, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.283, ptr %a.bounds.270, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.284, ptr %a.data.269, i64 %t281, i1 false)
  %fat.data.285 = insertvalue {ptr, ptr} undef, ptr %a.data.284, 0
  %fat.286 = insertvalue {ptr, ptr} %fat.data.285, ptr %a.bounds.283, 1
  ret {ptr, ptr} %fat.286
}


; ============================================================
; PROCEDURE Remove_Header
  ; [sparrow-http-responses.adb:92:4]
; ============================================================
define void @sparrow__http__responses__remove_header_s2600652651(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1) {
entry:
  %name_s12162 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s12163 = alloca {ptr, ptr}
  %start_s12164 = alloca i32
  %stop_s12165 = alloca i32
  %colon_s12166 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.98 = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L166, label %L165, !prof !1  ; stack extent probe
L165:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L166
L166:
  %this_s12161 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12162
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-responses.adb:93:7]
  ; CONST Text : {ptr, ptr}
  ; apply Content (function)
  %t8 = getelementptr i8, ptr %this_s12161, i64 2  ; field
  %t9 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t8)
  store {ptr, ptr} %t9, ptr %text_s12163  ; the object IS the result
  ; [sparrow-http-responses.adb:94:7]
  ; VAR Start : i32
  %t10 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t10, ptr %start_s12164
  ; [sparrow-http-responses.adb:96:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t12 = getelementptr i8, ptr %this_s12161, i64 2  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t12)
  ; [sparrow-http-responses.adb:97:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L167
  ; -- loop header (L167)
L167:
  ; -- WHILE condition
  %t14 = load i32, ptr %start_s12164, !range !7
  %t16 = load {ptr, ptr}, ptr %text_s12163
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = icmp sle i32 %t14, %a1.last
  %t21 = zext i1 %t20 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L168, label %L169  ; WHILE cond -> body/exit
  ; -- loop body (L168)
L168:
  ; [sparrow-http-responses.adb:98:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-responses.adb:99:13]
  ; CONST Stop : i32
  ; apply Line_End (function)
  %t23 = load {ptr, ptr}, ptr %text_s12163
  %t24 = load i32, ptr %start_s12164, !range !7
  %t25 = call i32 @sparrow__http__responses__line_end_s2920819091({ptr, ptr} %t23, i32 %t24)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t25, ptr %stop_s12165
  ; [sparrow-http-responses.adb:100:13]
  ; CONST Colon : i32
  ; apply Colon_Of (function)
  %t26 = load {ptr, ptr}, ptr %text_s12163
  %t27 = load i32, ptr %start_s12164, !range !7
  %t28 = load i32, ptr %stop_s12165, !range !7
  %t29 = call i32 @sparrow__http__responses__colon_of_s2205203288({ptr, ptr} %t26, i32 %t27, i32 %t28)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t29, ptr %colon_s12166
  ; [sparrow-http-responses.adb:102:13]
  ; IF statement
  ; -- evaluate condition
  %t30 = load i32, ptr %colon_s12166, !range !8
  %t31 = add i32 0, 0
  %t32 = icmp eq i32 %t30, %t31
  %t33 = zext i1 %t32 to i8
  %t34 = icmp ne i8 %t33, 0
  br label %Lorelse_check173
Lorelse_check173:
  br i1 %t34, label %Lorelse_done172, label %Lorelse_right171
Lorelse_right171:
  ; apply Equal_Ignoring_Case (function)
  ; apply Text (symbol)
  %t35 = load {ptr, ptr}, ptr %text_s12163
  %a.data = extractvalue {ptr, ptr} %t35, 0
  %a.bounds.37 = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t42 = load i32, ptr %start_s12164, !range !7
  %t43 = load i32, ptr %colon_s12166, !range !8
  %t44 = add i32 0, 1
  %t46 = sub nsw i32 %t43, %t44  ; wrapping here is erroneous or impossible
  %t47 = icmp slt i32 %t42, %a1.first
  %t48 = icmp sgt i32 %t42, %a1.last.41
  %t49 = or i1 %t47, %t48
  %t50 = icmp slt i32 %t46, %a1.first
  %t51 = or i1 %t49, %t50
  %t52 = icmp sgt i32 %t46, %a1.last.41
  %t53 = or i1 %t51, %t52
  %t54 = icmp sle i32 %t42, %t46
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L174, label %L175, !prof !0
L174:
  br label %L176
L176:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; slice bound outside array
  unreachable
L175:
  %t57 = sub i32 %t42, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t57  ; &A (slice'FIRST)
  %a1.first.addr.60 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t42, ptr %a1.first.addr.60
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t46, ptr %a1.last.addr.61
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t64 = load {ptr, ptr}, ptr %name_s12162
  %t65 = call i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %fat, {ptr, ptr} %t64)
  %t67 = icmp ne i8 %t65, 0
  %t68 = xor i1 %t67, 1
  %t66 = zext i1 %t68 to i8
  %t69 = icmp ne i8 %t66, 0
  br label %Lorelse_merge177
Lorelse_merge177:
  br label %Lorelse_done172
Lorelse_done172:
  %t70 = phi i1 [ true, %Lorelse_check173 ], [ %t69, %Lorelse_merge177 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L178, label %L179  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L178:
  ; [sparrow-http-responses.adb:103:16]
  ; CALL Append
  ; apply Append (procedure)
  %t74 = getelementptr i8, ptr %this_s12161, i64 2  ; field
  ; apply Text (symbol)
  %t75 = load {ptr, ptr}, ptr %text_s12163
  %a.data.76 = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = load i32, ptr %start_s12164, !range !7
  %t83 = load i32, ptr %stop_s12165, !range !7
  %t84 = add i32 0, 1
  %t86 = sub nsw i32 %t83, %t84  ; wrapping here is erroneous or impossible
  %t87 = icmp slt i32 %t82, %a1.first.79
  %t88 = icmp sgt i32 %t82, %a1.last.81
  %t89 = or i1 %t87, %t88
  %t90 = icmp slt i32 %t86, %a1.first.79
  %t91 = or i1 %t89, %t90
  %t92 = icmp sgt i32 %t86, %a1.last.81
  %t93 = or i1 %t91, %t92
  %t94 = icmp sle i32 %t82, %t86
  %t95 = and i1 %t93, %t94
  br i1 %t95, label %L180, label %L181, !prof !0
L180:
  br label %L176  ; slice bound outside array
L181:
  %t96 = sub i32 %t82, %a1.first.79
  %slice.data.97 = getelementptr inbounds [1 x i8], ptr %a.data.76, i32 %t96  ; &A (slice'FIRST)
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.slot.98, i32 0
  store i32 %t82, ptr %a1.first.addr.99
  %a1.last.addr.100 = getelementptr inbounds i32, ptr %a.bounds.slot.98, i32 1
  store i32 %t86, ptr %a1.last.addr.100
  %fat.data.101 = insertvalue {ptr, ptr} undef, ptr %slice.data.97, 0
  %fat.102 = insertvalue {ptr, ptr} %fat.data.101, ptr %a.bounds.slot.98, 1
  call void @sparrow__buffers__append_s3228682939(ptr %t74, {ptr, ptr} %fat.102)
  ; [sparrow-http-responses.adb:104:16]
  ; CALL Append
  ; apply Append (procedure)
  %t104 = getelementptr i8, ptr %this_s12161, i64 2  ; field
  %t105 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %t104, {ptr, ptr} %t105)
  br label %L170
L179:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-http-responses.adb:106:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t106 = load i32, ptr %stop_s12165, !range !7
  %t108 = load {ptr, ptr}, ptr %text_s12163
  %a.bounds.109 = extractvalue {ptr, ptr} %t108, 1
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = add i32 0, 2
  %t114 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.111, i32 %t112)
  %t115 = extractvalue {i32, i1} %t114, 0
  %t116 = extractvalue {i32, i1} %t114, 1
  br i1 %t116, label %L182, label %L183, !prof !0
L182:
  br label %L176  ; arithmetic overflow
L183:
  %t117 = icmp sgt i32 %t106, %t115
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L185, label %L184
L185:
  br label %L169
L184:
  ; [sparrow-http-responses.adb:107:13]
  ; ASSIGN Start :=
  %t120 = load i32, ptr %stop_s12165, !range !7
  %t121 = add i32 0, 2
  %t123 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t120, i32 %t121)
  %t124 = extractvalue {i32, i1} %t123, 0
  %t125 = extractvalue {i32, i1} %t123, 1
  br i1 %t125, label %L186, label %L187, !prof !0
L186:
  br label %L176  ; arithmetic overflow
L187:
  %t129 = icmp sge i32 %t124, 1
  %t130 = icmp sle i32 %t124, 2147483647
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L189, label %L188, !prof !1
L188:
  br label %L176  ; bound check
L189:
  store i32 %t124, ptr %start_s12164  ; assignment
  ; -- back to loop header
  br label %L167
  ; -- END LOOP (L169)
L169:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Set_Cookie
  ; [sparrow-http-responses.adb:116:4]
; ============================================================
define void @sparrow__http__responses__set_cookie_s2218535062(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, i32 %p3, {ptr, ptr} %p4, i8 %p5, i8 %p6, i8 %p7) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %name_s12168 = alloca {ptr, ptr}
  %value_s12169 = alloca {ptr, ptr}
  %max_age_s12170 = alloca i32
  %path_s12171 = alloca {ptr, ptr}
  %http_only_s12172 = alloca i8
  %secure_s12173 = alloca i8
  %same_site_s12174 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.95 = alloca { ptr, i64, i64 }
  %cookie_name_s12179 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L191, label %L190, !prof !1  ; stack extent probe
L190:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L191
L191:
  ; Frame for nested function access
  %this_s12167 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %name_s12168
  store {ptr, ptr} %p2, ptr %value_s12169
  store i32 %p3, ptr %max_age_s12170
  store {ptr, ptr} %p4, ptr %path_s12171
  store i8 %p5, ptr %http_only_s12172
  store i8 %p6, ptr %secure_s12173
  store i8 %p7, ptr %same_site_s12174
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  store i1 true, ptr @cookie_safe_s12175.elab  ; Cookie_Safe body elaborated
  ; [sparrow-http-responses.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Name (function)
  %t7 = load {ptr, ptr}, ptr %name_s12168
  %t8 = call i8 @sparrow__http__responses__is_name_s3862502820({ptr, ptr} %t7)
  %t10 = icmp ne i8 %t8, 0
  %t11 = xor i1 %t10, 1
  %t9 = zext i1 %t11 to i8
  %t12 = icmp ne i8 %t9, 0
  br label %Lorelse_check195
Lorelse_check195:
  br i1 %t12, label %Lorelse_done194, label %Lorelse_right193
Lorelse_right193:
  ; apply Cookie_Safe (function)
  %t13 = load {ptr, ptr}, ptr %value_s12169
  %t14 = call i8 @cookie_safe_s12175(ptr %__frame_base, {ptr, ptr} %t13)
  %t16 = icmp ne i8 %t14, 0
  %t17 = xor i1 %t16, 1
  %t15 = zext i1 %t17 to i8
  %t18 = icmp ne i8 %t15, 0
  br label %Lorelse_merge196
Lorelse_merge196:
  br label %Lorelse_done194
Lorelse_done194:
  %t19 = phi i1 [ true, %Lorelse_check195 ], [ %t18, %Lorelse_merge196 ]
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Lorelse_check199
Lorelse_check199:
  br i1 %t21, label %Lorelse_done198, label %Lorelse_right197
Lorelse_right197:
  ; apply Cookie_Safe (function)
  %t22 = load {ptr, ptr}, ptr %path_s12171
  %t23 = call i8 @cookie_safe_s12175(ptr %__frame_base, {ptr, ptr} %t22)
  %t25 = icmp ne i8 %t23, 0
  %t26 = xor i1 %t25, 1
  %t24 = zext i1 %t26 to i8
  %t27 = icmp ne i8 %t24, 0
  br label %Lorelse_merge200
Lorelse_merge200:
  br label %Lorelse_done198
Lorelse_done198:
  %t28 = phi i1 [ true, %Lorelse_check199 ], [ %t27, %Lorelse_merge200 ]
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Lorelse_check203
Lorelse_check203:
  br i1 %t30, label %Lorelse_done202, label %Lorelse_right201
Lorelse_right201:
  %t32 = load {ptr, ptr}, ptr %name_s12168
  %a.bounds = extractvalue {ptr, ptr} %t32, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t38 = sext i32 %a1.first to i64
  %t39 = sext i32 %a1.last to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t44 = add i32 0, 4096
  %t46 = sext i32 %t44 to i64
  %t45 = icmp sgt i64 %t43, %t46
  %t47 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t47, 0
  br label %Lorelse_merge204
Lorelse_merge204:
  br label %Lorelse_done202
Lorelse_done202:
  %t49 = phi i1 [ true, %Lorelse_check203 ], [ %t48, %Lorelse_merge204 ]
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br label %Lorelse_check207
Lorelse_check207:
  br i1 %t51, label %Lorelse_done206, label %Lorelse_right205
Lorelse_right205:
  %t53 = load {ptr, ptr}, ptr %value_s12169
  %a.bounds.54 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %t59 = sext i32 %a1.first.56 to i64
  %t60 = sext i32 %a1.last.58 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = add i32 0, 4096
  %t67 = sext i32 %t65 to i64
  %t66 = icmp sgt i64 %t64, %t67
  %t68 = zext i1 %t66 to i8
  %t69 = icmp ne i8 %t68, 0
  br label %Lorelse_merge208
Lorelse_merge208:
  br label %Lorelse_done206
Lorelse_done206:
  %t70 = phi i1 [ true, %Lorelse_check207 ], [ %t69, %Lorelse_merge208 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Lorelse_check211
Lorelse_check211:
  br i1 %t72, label %Lorelse_done210, label %Lorelse_right209
Lorelse_right209:
  %t74 = load {ptr, ptr}, ptr %path_s12171
  %a.bounds.75 = extractvalue {ptr, ptr} %t74, 1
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
  %t86 = add i32 0, 4096
  %t88 = sext i32 %t86 to i64
  %t87 = icmp sgt i64 %t85, %t88
  %t89 = zext i1 %t87 to i8
  %t90 = icmp ne i8 %t89, 0
  br label %Lorelse_merge212
Lorelse_merge212:
  br label %Lorelse_done210
Lorelse_done210:
  %t91 = phi i1 [ true, %Lorelse_check211 ], [ %t90, %Lorelse_merge212 ]
  %t92 = zext i1 %t91 to i8
  %t93 = icmp ne i8 %t92, 0
  br i1 %t93, label %L213, label %L214  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L213:
  ; [sparrow-http-responses.adb:133:10]
  ; RETURN from Set_Cookie
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L214:
  br label %L192
  ; -- END IF
L192:
  ; [sparrow-http-responses.adb:136:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.96 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.96, ptr %ss.mark.95
  ; [sparrow-http-responses.adb:137:10]
  ; CONST Cookie_Name : {ptr, ptr}
  %t98 = load {ptr, ptr}, ptr %name_s12168
  %a.bounds.99 = extractvalue {ptr, ptr} %t98, 1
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
  %t111 = trunc i64 %t109 to i32
  %t114 = icmp slt i32 1, 1
  %t115 = icmp sgt i32 %t111, 2147483647
  %t116 = or i1 %t114, %t115
  %t117 = icmp sle i32 1, %t111
  %t118 = and i1 %t116, %t117
  br i1 %t118, label %L215, label %L216, !prof !0
L215:
  br label %L217
L217:
  %t119 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t119)  ; index range not compatible with index subtype
  unreachable
L216:
  %t120 = load {ptr, ptr}, ptr %name_s12168
  %t122 = trunc i64 %t109 to i32
  %t123 = sext i32 1 to i64
  %t124 = sext i32 %t122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %a.bounds.129 = extractvalue {ptr, ptr} %t120, 1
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
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.129, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.129, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = sext i32 %a1.first.141 to i64
  %t145 = sext i32 %a1.last.143 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = sext i32 1 to i64
  %t151 = sext i32 %t122 to i64
  %t152 = sub i64 %t151, %t150
  %t153 = add i64 %t152, 1
  %t154 = icmp sgt i64 %t150, %t151
  %t155 = select i1 %t154, i64 0, i64 %t153
  %t156 = icmp ne i64 %t149, 0
  %t157 = icmp ne i64 %t128, 0
  %t158 = or i1 %t156, %t157
  %t159 = icmp ne i64 %t139, %t155
  %t160 = and i1 %t159, %t158
  br i1 %t160, label %L218, label %L219, !prof !0
L218:
  br label %L217  ; length check failed
L219:
  %a.data = extractvalue {ptr, ptr} %t120, 0
  %a.bounds.162 = extractvalue {ptr, ptr} %t120, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %t167 = sext i32 %a1.first.164 to i64
  %t168 = sext i32 %a1.last.166 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %stack.now.173 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.174 = ptrtoint ptr %stack.now.173 to i64
  %frame.reaches = sub i64 %stack.now.addr.174, %t172  ; where this frame reaches
  %stack.floor.176 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.177 = icmp ugt i64 %frame.reaches, %stack.floor.176
  br i1 %stack.fits.177, label %L221, label %L220, !prof !1  ; stack extent probe
L220:
  call void @__ada_stack_check(i64 %t172)  ; storage exhaustion check
  br label %L221
L221:
  %t178 = alloca i8, i64 %t172, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t178)
  call void @llvm.memcpy.p0.p0.i64(ptr %t178, ptr %a.data, i64 %t172, i1 false)
  %t180 = trunc i64 %t109 to i32
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.182
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t180, ptr %a1.last.addr.183
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t178, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %cookie_name_s12179
  ; [sparrow-http-responses.adb:139:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t187 = getelementptr [10 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.188 = insertvalue {ptr, ptr} undef, ptr %t187, 0
  %fat.189 = insertvalue {ptr, ptr} %fat.data.188, ptr @.bnd4, 1
  %t190 = load {ptr, ptr}, ptr %cookie_name_s12179
  %t191 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.192 = insertvalue {ptr, ptr} undef, ptr %t191, 0
  %fat.193 = insertvalue {ptr, ptr} %fat.data.192, ptr @.bnd5, 1
  %t194 = load {ptr, ptr}, ptr %value_s12169
  %t195 = getelementptr [7 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %t195, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr @.bnd6, 1
  %t198 = load {ptr, ptr}, ptr %path_s12171
  ; [sparrow-http-responses.adb:142:16]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t199 = load i32, ptr %max_age_s12170
  %t200 = add i32 0, 0
  %t201 = icmp sgt i32 %t199, %t200
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br i1 %t203, label %L223, label %L224  ; IF expression condition
L223:
  %t204 = getelementptr [10 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.205 = insertvalue {ptr, ptr} undef, ptr %t204, 0
  %fat.206 = insertvalue {ptr, ptr} %fat.data.205, ptr @.bnd7, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t207 = load i32, ptr %max_age_s12170
  ; bound check omitted: the operands confine the value to Long
  %t208 = sext i32 %t207 to i64
  %t209 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t208)
  %a.bounds.210 = extractvalue {ptr, ptr} %fat.206, 1
  %a1.first.addr.211 = getelementptr inbounds i32, ptr %a.bounds.210, i32 0
  %a1.first.212 = load i32, ptr %a1.first.addr.211
  %a1.last.addr.213 = getelementptr inbounds i32, ptr %a.bounds.210, i32 1
  %a1.last.214 = load i32, ptr %a1.last.addr.213
  %a.data.215 = extractvalue {ptr, ptr} %fat.206, 0
  %a.bounds.216 = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.216, i32 0
  %a1.first.218 = load i32, ptr %a1.first.addr.217
  %a1.last.addr.219 = getelementptr inbounds i32, ptr %a.bounds.216, i32 1
  %a1.last.220 = load i32, ptr %a1.last.addr.219
  %a.data.221 = extractvalue {ptr, ptr} %t209, 0
  %t222 = sext i32 %a1.first.212 to i64
  %t223 = sext i32 %a1.last.214 to i64
  %t224 = sub i64 %t223, %t222
  %t225 = add i64 %t224, 1
  %t226 = icmp sgt i64 %t222, %t223
  %t227 = select i1 %t226, i64 0, i64 %t225
  %t228 = sext i32 %a1.first.218 to i64
  %t229 = sext i32 %a1.last.220 to i64
  %t230 = sub i64 %t229, %t228
  %t231 = add i64 %t230, 1
  %t232 = icmp sgt i64 %t228, %t229
  %t233 = select i1 %t232, i64 0, i64 %t231
  %t234 = add i64 %t227, %t233
  %t235 = icmp eq i64 %t227, 0
  %t236 = select i1 %t235, i32 %a1.first.218, i32 %a1.first.212  ; result low (null-left → right's low)
  %t237 = sext i32 %t236 to i64
  %t238 = add i64 %t237, %t234
  %t239 = sub i64 %t238, 1  ; low + total_len - 1
  %t240 = sext i32 %a1.last.220 to i64
  %t241 = select i1 %t235, i64 %t240, i64 %t239  ; result high (null-left → right's high)
  %t242 = icmp ne i64 %t234, 0
  %t244 = sext i32 2147483647 to i64
  %t245 = icmp sgt i64 %t241, %t244
  %t246 = and i1 %t245, %t242  ; upper-bound check (non-null result)
  br i1 %t246, label %L225, label %L226, !prof !0
L225:
  br label %L217  ; catenation result upper bound exceeds index subtype
L226:
  %a.block.bytes = add i64 %t234, 8  ; bounds and elements together
  %a.bounds.248 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.249 = getelementptr i8, ptr %a.bounds.248, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.249, ptr %a.data.215, i64 %t227, i1 false)
  %t250 = getelementptr i8, ptr %a.data.249, i64 %t227
  call void @llvm.memcpy.p0.p0.i64(ptr %t250, ptr %a.data.221, i64 %t233, i1 false)
  %t251 = trunc i64 %t241 to i32
  %a1.first.addr.252 = getelementptr inbounds i32, ptr %a.bounds.248, i32 0
  store i32 %t236, ptr %a1.first.addr.252
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.248, i32 1
  store i32 %t251, ptr %a1.last.addr.253
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %a.data.249, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr %a.bounds.248, 1
  br label %L227
L227:
  br label %L222
L224:
  ; -- condition of arm #2
  %t256 = load i32, ptr %max_age_s12170
  %t257 = add i32 0, 0
  %t258 = icmp slt i32 %t256, %t257
  %t259 = zext i1 %t258 to i8
  %t260 = icmp ne i8 %t259, 0
  br i1 %t260, label %L228, label %L229  ; IF expression condition
L228:
  %t261 = getelementptr [11 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.262 = insertvalue {ptr, ptr} undef, ptr %t261, 0
  %fat.263 = insertvalue {ptr, ptr} %fat.data.262, ptr @.bnd8, 1
  br label %L230
L230:
  br label %L222
L229:
  %t264 = getelementptr [0 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.265 = insertvalue {ptr, ptr} undef, ptr %t264, 0
  %fat.266 = insertvalue {ptr, ptr} %fat.data.265, ptr @.bnd9, 1
  br label %L231
L231:
  br label %L222
L222:
  %t267 = phi {ptr, ptr} [ %fat.255, %L227 ], [ %fat.263, %L230 ], [ %fat.266, %L231 ]
  ; [sparrow-http-responses.adb:145:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t268 = load i8, ptr %http_only_s12172, !range !9
  %t269 = icmp ne i8 %t268, 0
  br i1 %t269, label %L233, label %L234  ; IF expression condition
L233:
  %t270 = getelementptr [10 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.271 = insertvalue {ptr, ptr} undef, ptr %t270, 0
  %fat.272 = insertvalue {ptr, ptr} %fat.data.271, ptr @.bnd10, 1
  br label %L235
L235:
  br label %L232
L234:
  %t273 = getelementptr [0 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.274 = insertvalue {ptr, ptr} undef, ptr %t273, 0
  %fat.275 = insertvalue {ptr, ptr} %fat.data.274, ptr @.bnd11, 1
  br label %L236
L236:
  br label %L232
L232:
  %t276 = phi {ptr, ptr} [ %fat.272, %L235 ], [ %fat.275, %L236 ]
  ; [sparrow-http-responses.adb:146:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t277 = load i8, ptr %secure_s12173, !range !9
  %t278 = icmp ne i8 %t277, 0
  br label %Lorelse_check240
Lorelse_check240:
  br i1 %t278, label %Lorelse_done239, label %Lorelse_right238
Lorelse_right238:
  %t279 = load i8, ptr %same_site_s12174, !range !10
  %t281 = icmp eq i8 %t279, 2
  %t282 = zext i1 %t281 to i8
  %t283 = icmp ne i8 %t282, 0
  br label %Lorelse_merge241
Lorelse_merge241:
  br label %Lorelse_done239
Lorelse_done239:
  %t284 = phi i1 [ true, %Lorelse_check240 ], [ %t283, %Lorelse_merge241 ]
  %t285 = zext i1 %t284 to i8
  %t286 = icmp ne i8 %t285, 0
  br i1 %t286, label %L242, label %L243  ; IF expression condition
L242:
  %t287 = getelementptr [8 x i8], ptr @.str12, i64 0, i64 0
  %fat.data.288 = insertvalue {ptr, ptr} undef, ptr %t287, 0
  %fat.289 = insertvalue {ptr, ptr} %fat.data.288, ptr @.bnd12, 1
  br label %L244
L244:
  br label %L237
L243:
  %t290 = getelementptr [0 x i8], ptr @.str13, i64 0, i64 0
  %fat.data.291 = insertvalue {ptr, ptr} undef, ptr %t290, 0
  %fat.292 = insertvalue {ptr, ptr} %fat.data.291, ptr @.bnd13, 1
  br label %L245
L245:
  br label %L237
L237:
  %t293 = phi {ptr, ptr} [ %fat.289, %L244 ], [ %fat.292, %L245 ]
  %t294 = getelementptr [11 x i8], ptr @.str14, i64 0, i64 0
  %fat.data.295 = insertvalue {ptr, ptr} undef, ptr %t294, 0
  %fat.296 = insertvalue {ptr, ptr} %fat.data.295, ptr @.bnd14, 1
  ; [sparrow-http-responses.adb:147:32]
  ; CASE expression
  ; -- evaluate selecting expression
  %t297 = load i8, ptr %same_site_s12174, !range !10
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t297, label %L247 [ i8 0, label %L248 i8 1, label %L249 i8 2, label %L250 ]
  ; -- CASE expression alternatives
L248:
  %t298 = getelementptr [6 x i8], ptr @.str15, i64 0, i64 0
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %t298, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr @.bnd15, 1
  br label %L251
L251:
  br label %L246
L249:
  %t301 = getelementptr [3 x i8], ptr @.str16, i64 0, i64 0
  %fat.data.302 = insertvalue {ptr, ptr} undef, ptr %t301, 0
  %fat.303 = insertvalue {ptr, ptr} %fat.data.302, ptr @.bnd16, 1
  br label %L252
L252:
  br label %L246
L250:
  %t304 = getelementptr [4 x i8], ptr @.str17, i64 0, i64 0
  %fat.data.305 = insertvalue {ptr, ptr} undef, ptr %t304, 0
  %fat.306 = insertvalue {ptr, ptr} %fat.data.305, ptr @.bnd17, 1
  br label %L253
L253:
  br label %L246
L247:
  br label %L217  ; case expression: no alternative covers the selecting expression
L246:
  %t307 = phi {ptr, ptr} [ %fat.300, %L251 ], [ %fat.303, %L252 ], [ %fat.306, %L253 ]
  %a.bounds.308 = extractvalue {ptr, ptr} %t190, 1
  %a1.first.addr.309 = getelementptr inbounds i32, ptr %a.bounds.308, i32 0
  %a1.first.310 = load i32, ptr %a1.first.addr.309
  %a1.last.addr.311 = getelementptr inbounds i32, ptr %a.bounds.308, i32 1
  %a1.last.312 = load i32, ptr %a1.last.addr.311
  %a.data.313 = extractvalue {ptr, ptr} %t190, 0
  %a.bounds.314 = extractvalue {ptr, ptr} %fat.193, 1
  %a1.first.addr.315 = getelementptr inbounds i32, ptr %a.bounds.314, i32 0
  %a1.first.316 = load i32, ptr %a1.first.addr.315
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.314, i32 1
  %a1.last.318 = load i32, ptr %a1.last.addr.317
  %a.data.319 = extractvalue {ptr, ptr} %fat.193, 0
  %a.bounds.320 = extractvalue {ptr, ptr} %t194, 1
  %a1.first.addr.321 = getelementptr inbounds i32, ptr %a.bounds.320, i32 0
  %a1.first.322 = load i32, ptr %a1.first.addr.321
  %a1.last.addr.323 = getelementptr inbounds i32, ptr %a.bounds.320, i32 1
  %a1.last.324 = load i32, ptr %a1.last.addr.323
  %a.data.325 = extractvalue {ptr, ptr} %t194, 0
  %a.bounds.326 = extractvalue {ptr, ptr} %fat.197, 1
  %a1.first.addr.327 = getelementptr inbounds i32, ptr %a.bounds.326, i32 0
  %a1.first.328 = load i32, ptr %a1.first.addr.327
  %a1.last.addr.329 = getelementptr inbounds i32, ptr %a.bounds.326, i32 1
  %a1.last.330 = load i32, ptr %a1.last.addr.329
  %a.data.331 = extractvalue {ptr, ptr} %fat.197, 0
  %a.bounds.332 = extractvalue {ptr, ptr} %t198, 1
  %a1.first.addr.333 = getelementptr inbounds i32, ptr %a.bounds.332, i32 0
  %a1.first.334 = load i32, ptr %a1.first.addr.333
  %a1.last.addr.335 = getelementptr inbounds i32, ptr %a.bounds.332, i32 1
  %a1.last.336 = load i32, ptr %a1.last.addr.335
  %a.data.337 = extractvalue {ptr, ptr} %t198, 0
  %a.bounds.338 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.339 = getelementptr inbounds i32, ptr %a.bounds.338, i32 0
  %a1.first.340 = load i32, ptr %a1.first.addr.339
  %a1.last.addr.341 = getelementptr inbounds i32, ptr %a.bounds.338, i32 1
  %a1.last.342 = load i32, ptr %a1.last.addr.341
  %a.data.343 = extractvalue {ptr, ptr} %t267, 0
  %a.bounds.344 = extractvalue {ptr, ptr} %t276, 1
  %a1.first.addr.345 = getelementptr inbounds i32, ptr %a.bounds.344, i32 0
  %a1.first.346 = load i32, ptr %a1.first.addr.345
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.344, i32 1
  %a1.last.348 = load i32, ptr %a1.last.addr.347
  %a.data.349 = extractvalue {ptr, ptr} %t276, 0
  %a.bounds.350 = extractvalue {ptr, ptr} %t293, 1
  %a1.first.addr.351 = getelementptr inbounds i32, ptr %a.bounds.350, i32 0
  %a1.first.352 = load i32, ptr %a1.first.addr.351
  %a1.last.addr.353 = getelementptr inbounds i32, ptr %a.bounds.350, i32 1
  %a1.last.354 = load i32, ptr %a1.last.addr.353
  %a.data.355 = extractvalue {ptr, ptr} %t293, 0
  %a.bounds.356 = extractvalue {ptr, ptr} %fat.296, 1
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.356, i32 0
  %a1.first.358 = load i32, ptr %a1.first.addr.357
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.356, i32 1
  %a1.last.360 = load i32, ptr %a1.last.addr.359
  %a.data.361 = extractvalue {ptr, ptr} %fat.296, 0
  %a.bounds.362 = extractvalue {ptr, ptr} %t307, 1
  %a1.first.addr.363 = getelementptr inbounds i32, ptr %a.bounds.362, i32 0
  %a1.first.364 = load i32, ptr %a1.first.addr.363
  %a1.last.addr.365 = getelementptr inbounds i32, ptr %a.bounds.362, i32 1
  %a1.last.366 = load i32, ptr %a1.last.addr.365
  %a.data.367 = extractvalue {ptr, ptr} %t307, 0
  %t368 = sext i32 %a1.first.310 to i64
  %t369 = sext i32 %a1.last.312 to i64
  %t370 = sub i64 %t369, %t368
  %t371 = add i64 %t370, 1
  %t372 = icmp sgt i64 %t368, %t369
  %t373 = select i1 %t372, i64 0, i64 %t371
  %t374 = sext i32 %a1.first.316 to i64
  %t375 = sext i32 %a1.last.318 to i64
  %t376 = sub i64 %t375, %t374
  %t377 = add i64 %t376, 1
  %t378 = icmp sgt i64 %t374, %t375
  %t379 = select i1 %t378, i64 0, i64 %t377
  %t380 = add i64 %t373, %t379
  %t381 = sext i32 %a1.first.322 to i64
  %t382 = sext i32 %a1.last.324 to i64
  %t383 = sub i64 %t382, %t381
  %t384 = add i64 %t383, 1
  %t385 = icmp sgt i64 %t381, %t382
  %t386 = select i1 %t385, i64 0, i64 %t384
  %t387 = add i64 %t380, %t386
  %t388 = sext i32 %a1.first.328 to i64
  %t389 = sext i32 %a1.last.330 to i64
  %t390 = sub i64 %t389, %t388
  %t391 = add i64 %t390, 1
  %t392 = icmp sgt i64 %t388, %t389
  %t393 = select i1 %t392, i64 0, i64 %t391
  %t394 = add i64 %t387, %t393
  %t395 = sext i32 %a1.first.334 to i64
  %t396 = sext i32 %a1.last.336 to i64
  %t397 = sub i64 %t396, %t395
  %t398 = add i64 %t397, 1
  %t399 = icmp sgt i64 %t395, %t396
  %t400 = select i1 %t399, i64 0, i64 %t398
  %t401 = add i64 %t394, %t400
  %t402 = sext i32 %a1.first.340 to i64
  %t403 = sext i32 %a1.last.342 to i64
  %t404 = sub i64 %t403, %t402
  %t405 = add i64 %t404, 1
  %t406 = icmp sgt i64 %t402, %t403
  %t407 = select i1 %t406, i64 0, i64 %t405
  %t408 = add i64 %t401, %t407
  %t409 = sext i32 %a1.first.346 to i64
  %t410 = sext i32 %a1.last.348 to i64
  %t411 = sub i64 %t410, %t409
  %t412 = add i64 %t411, 1
  %t413 = icmp sgt i64 %t409, %t410
  %t414 = select i1 %t413, i64 0, i64 %t412
  %t415 = add i64 %t408, %t414
  %t416 = sext i32 %a1.first.352 to i64
  %t417 = sext i32 %a1.last.354 to i64
  %t418 = sub i64 %t417, %t416
  %t419 = add i64 %t418, 1
  %t420 = icmp sgt i64 %t416, %t417
  %t421 = select i1 %t420, i64 0, i64 %t419
  %t422 = add i64 %t415, %t421
  %t423 = sext i32 %a1.first.358 to i64
  %t424 = sext i32 %a1.last.360 to i64
  %t425 = sub i64 %t424, %t423
  %t426 = add i64 %t425, 1
  %t427 = icmp sgt i64 %t423, %t424
  %t428 = select i1 %t427, i64 0, i64 %t426
  %t429 = add i64 %t422, %t428
  %t430 = sext i32 %a1.first.364 to i64
  %t431 = sext i32 %a1.last.366 to i64
  %t432 = sub i64 %t431, %t430
  %t433 = add i64 %t432, 1
  %t434 = icmp sgt i64 %t430, %t431
  %t435 = select i1 %t434, i64 0, i64 %t433
  %t436 = add i64 %t429, %t435
  %t437 = icmp eq i64 %t373, 0
  %t438 = select i1 %t437, i32 %a1.first.316, i32 %a1.first.310  ; result low (null-left → right's low)
  %t439 = icmp eq i64 %t380, 0
  %t440 = select i1 %t439, i32 %a1.first.322, i32 %t438  ; result low (null-left → right's low)
  %t441 = icmp eq i64 %t387, 0
  %t442 = select i1 %t441, i32 %a1.first.328, i32 %t440  ; result low (null-left → right's low)
  %t443 = icmp eq i64 %t394, 0
  %t444 = select i1 %t443, i32 %a1.first.334, i32 %t442  ; result low (null-left → right's low)
  %t445 = icmp eq i64 %t401, 0
  %t446 = select i1 %t445, i32 %a1.first.340, i32 %t444  ; result low (null-left → right's low)
  %t447 = icmp eq i64 %t408, 0
  %t448 = select i1 %t447, i32 %a1.first.346, i32 %t446  ; result low (null-left → right's low)
  %t449 = icmp eq i64 %t415, 0
  %t450 = select i1 %t449, i32 %a1.first.352, i32 %t448  ; result low (null-left → right's low)
  %t451 = icmp eq i64 %t422, 0
  %t452 = select i1 %t451, i32 %a1.first.358, i32 %t450  ; result low (null-left → right's low)
  %t453 = icmp eq i64 %t429, 0
  %t454 = select i1 %t453, i32 %a1.first.364, i32 %t452  ; result low (null-left → right's low)
  %t455 = sext i32 %t454 to i64
  %t456 = add i64 %t455, %t436
  %t457 = sub i64 %t456, 1  ; low + total_len - 1
  %t458 = sext i32 %a1.last.366 to i64
  %t459 = select i1 %t453, i64 %t458, i64 %t457  ; result high (null-left → right's high)
  %t460 = icmp ne i64 %t436, 0
  %t462 = sext i32 2147483647 to i64
  %t463 = icmp sgt i64 %t459, %t462
  %t464 = and i1 %t463, %t460  ; upper-bound check (non-null result)
  br i1 %t464, label %L254, label %L255, !prof !0
L254:
  br label %L217  ; catenation result upper bound exceeds index subtype
L255:
  %a.block.bytes.465 = add i64 %t436, 8  ; bounds and elements together
  %a.bounds.466 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.465)
  %a.data.467 = getelementptr i8, ptr %a.bounds.466, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.467, ptr %a.data.313, i64 %t373, i1 false)
  %t468 = getelementptr i8, ptr %a.data.467, i64 %t373
  call void @llvm.memcpy.p0.p0.i64(ptr %t468, ptr %a.data.319, i64 %t379, i1 false)
  %t469 = add i64 %t373, %t379  ; past operand 2
  %t470 = getelementptr i8, ptr %a.data.467, i64 %t469
  call void @llvm.memcpy.p0.p0.i64(ptr %t470, ptr %a.data.325, i64 %t386, i1 false)
  %t471 = add i64 %t469, %t386  ; past operand 3
  %t472 = getelementptr i8, ptr %a.data.467, i64 %t471
  call void @llvm.memcpy.p0.p0.i64(ptr %t472, ptr %a.data.331, i64 %t393, i1 false)
  %t473 = add i64 %t471, %t393  ; past operand 4
  %t474 = getelementptr i8, ptr %a.data.467, i64 %t473
  call void @llvm.memcpy.p0.p0.i64(ptr %t474, ptr %a.data.337, i64 %t400, i1 false)
  %t475 = add i64 %t473, %t400  ; past operand 5
  %t476 = getelementptr i8, ptr %a.data.467, i64 %t475
  call void @llvm.memcpy.p0.p0.i64(ptr %t476, ptr %a.data.343, i64 %t407, i1 false)
  %t477 = add i64 %t475, %t407  ; past operand 6
  %t478 = getelementptr i8, ptr %a.data.467, i64 %t477
  call void @llvm.memcpy.p0.p0.i64(ptr %t478, ptr %a.data.349, i64 %t414, i1 false)
  %t479 = add i64 %t477, %t414  ; past operand 7
  %t480 = getelementptr i8, ptr %a.data.467, i64 %t479
  call void @llvm.memcpy.p0.p0.i64(ptr %t480, ptr %a.data.355, i64 %t421, i1 false)
  %t481 = add i64 %t479, %t421  ; past operand 8
  %t482 = getelementptr i8, ptr %a.data.467, i64 %t481
  call void @llvm.memcpy.p0.p0.i64(ptr %t482, ptr %a.data.361, i64 %t428, i1 false)
  %t483 = add i64 %t481, %t428  ; past operand 9
  %t484 = getelementptr i8, ptr %a.data.467, i64 %t483
  call void @llvm.memcpy.p0.p0.i64(ptr %t484, ptr %a.data.367, i64 %t435, i1 false)
  %t485 = trunc i64 %t459 to i32
  %a1.first.addr.486 = getelementptr inbounds i32, ptr %a.bounds.466, i32 0
  store i32 %t454, ptr %a1.first.addr.486
  %a1.last.addr.487 = getelementptr inbounds i32, ptr %a.bounds.466, i32 1
  store i32 %t485, ptr %a1.last.addr.487
  %fat.data.488 = insertvalue {ptr, ptr} undef, ptr %a.data.467, 0
  %fat.489 = insertvalue {ptr, ptr} %fat.data.488, ptr %a.bounds.466, 1
  call void @sparrow__http__responses__set_header_s3016099915(ptr %this_s12167, {ptr, ptr} %fat.189, {ptr, ptr} %fat.489)
  %ss.mark.held.490 = load { ptr, i64, i64 }, ptr %ss.mark.95
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.490)  ; secondary stack master left
  %ss.mark.held.491 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.491)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Cookie_Safe (nested)
  ; [sparrow-http-responses.adb:127:7]
; ============================================================
define internal i8 @cookie_safe_s12175(ptr %__parent_frame, {ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12176 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12211 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %t29 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12176
  ; [sparrow-http-responses.adb:128:10]
  ; RETURN from Cookie_Safe
  ; [sparrow-http-responses.adb:128:10]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-responses.adb:128:10]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12176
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
  br i1 %Symbol.none, label %L263, label %L260, !prof !5  ; -> loop.exit / loop.init
L260:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L261
L261:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12211  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12211  ; renamed address
  %t27 = load i8, ptr %t28
  store i1 true, ptr %t29
  %t30 = add i8 0, 33
  %t31 = icmp eq i8 %t27, %t30
  %t32 = xor i1 %t31, 1
  %t33 = load i1, ptr %t29
  %t34 = and i1 %t33, %t32
  store i1 %t34, ptr %t29
  %t35 = load i1, ptr %t29
  br i1 %t35, label %L265, label %L264  ; try the next choice while none has matched
L265:
  %t36 = add i8 0, 35
  %t37 = add i8 0, 43
  %t38 = zext i8 %t27 to i32
  %t39 = zext i8 %t36 to i32
  %t40 = zext i8 %t37 to i32
  %t41 = icmp sge i32 %t38, %t39
  %t42 = icmp sle i32 %t38, %t40
  %t43 = and i1 %t41, %t42
  %t44 = xor i1 %t43, 1
  %t45 = load i1, ptr %t29
  %t46 = and i1 %t45, %t44
  store i1 %t46, ptr %t29
  %t47 = load i1, ptr %t29
  br i1 %t47, label %L266, label %L264  ; try the next choice while none has matched
L266:
  %t48 = add i8 0, 45
  %t49 = add i8 0, 58
  %t50 = zext i8 %t27 to i32
  %t51 = zext i8 %t48 to i32
  %t52 = zext i8 %t49 to i32
  %t53 = icmp sge i32 %t50, %t51
  %t54 = icmp sle i32 %t50, %t52
  %t55 = and i1 %t53, %t54
  %t56 = xor i1 %t55, 1
  %t57 = load i1, ptr %t29
  %t58 = and i1 %t57, %t56
  store i1 %t58, ptr %t29
  %t59 = load i1, ptr %t29
  br i1 %t59, label %L267, label %L264  ; try the next choice while none has matched
L267:
  %t60 = add i8 0, 60
  %t61 = add i8 0, 91
  %t62 = zext i8 %t27 to i32
  %t63 = zext i8 %t60 to i32
  %t64 = zext i8 %t61 to i32
  %t65 = icmp sge i32 %t62, %t63
  %t66 = icmp sle i32 %t62, %t64
  %t67 = and i1 %t65, %t66
  %t68 = xor i1 %t67, 1
  %t69 = load i1, ptr %t29
  %t70 = and i1 %t69, %t68
  store i1 %t70, ptr %t29
  %t71 = load i1, ptr %t29
  br i1 %t71, label %L268, label %L264  ; try the next choice while none has matched
L268:
  %t72 = add i8 0, 93
  %t73 = add i8 0, 126
  %t74 = zext i8 %t27 to i32
  %t75 = zext i8 %t72 to i32
  %t76 = zext i8 %t73 to i32
  %t77 = icmp sge i32 %t74, %t75
  %t78 = icmp sle i32 %t74, %t76
  %t79 = and i1 %t77, %t78
  %t80 = xor i1 %t79, 1
  %t81 = load i1, ptr %t29
  %t82 = and i1 %t81, %t80
  store i1 %t82, ptr %t29
  br label %L264
L264:
  %t83 = load i1, ptr %t29
  %t84 = xor i1 %t83, 1
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br i1 %t86, label %L269, label %L270  ; the predicate decides / the domain goes on
L270:
  br label %L259
L269:
  br label %L262
L262:
  %t87 = icmp eq i64 %t25, %Symbol.last
  br i1 %t87, label %L263, label %L271  ; -> loop.exit / loop.inc
L271:
  %t88 = add nsw i64 %t25, 1
  store i64 %t88, ptr %t7
  br label %L261
L263:
  br label %L258
  ; -- the predicate decided the value before the domain ran out
L259:
  store i8 0, ptr %t6
  br label %L258
L258:
  %t89 = load i8, ptr %t6
  ret i8 %t89
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-http-responses.adb:155:4]
; ============================================================
define void @sparrow__http__responses__send_s3223637838(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %status_s12181 = alloca i16
  %text_s12182 = alloca {ptr, ptr}
  %media_type_s12183 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L273, label %L272, !prof !1  ; stack extent probe
L272:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L273
L273:
  %this_s12180 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s12181
  store {ptr, ptr} %p2, ptr %text_s12182
  store {ptr, ptr} %p3, ptr %media_type_s12183
  ; [sparrow-http-responses.adb:161:7]
  ; ASSIGN .Status :=
  %t6 = getelementptr i8, ptr %this_s12180, i64 0  ; field
  %t7 = load i16, ptr %status_s12181, !range !11
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t7, ptr %t6  ; assignment
  ; [sparrow-http-responses.adb:162:7]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t9 = load {ptr, ptr}, ptr %media_type_s12183
  call void @sparrow__http__responses__set_content_type_s2600652651(ptr %this_s12180, {ptr, ptr} %t9)
  ; [sparrow-http-responses.adb:163:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t11 = getelementptr i8, ptr %this_s12180, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t11)
  ; [sparrow-http-responses.adb:164:7]
  ; CALL Append_Text
  ; apply Append_Text (procedure)
  %t13 = getelementptr i8, ptr %this_s12180, i64 23  ; field
  %t14 = load {ptr, ptr}, ptr %text_s12182
  call void @sparrow__buffers__append_text_s3049062459(ptr %t13, {ptr, ptr} %t14)
  ret void
}


; ============================================================
; PROCEDURE Begin_Content
  ; [sparrow-http-responses.adb:167:4]
; ============================================================
define void @sparrow__http__responses__begin_content_s3038229358(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1, {ptr, ptr} %p2) {
entry:
  %status_s12185 = alloca i16
  %media_type_s12186 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L275, label %L274, !prof !1  ; stack extent probe
L274:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L275
L275:
  %this_s12184 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s12185
  store {ptr, ptr} %p2, ptr %media_type_s12186
  ; [sparrow-http-responses.adb:168:7]
  ; ASSIGN .Status :=
  %t6 = getelementptr i8, ptr %this_s12184, i64 0  ; field
  %t7 = load i16, ptr %status_s12185, !range !11
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t7, ptr %t6  ; assignment
  ; [sparrow-http-responses.adb:169:7]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t9 = load {ptr, ptr}, ptr %media_type_s12186
  call void @sparrow__http__responses__set_content_type_s2600652651(ptr %this_s12184, {ptr, ptr} %t9)
  ; [sparrow-http-responses.adb:170:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t11 = getelementptr i8, ptr %this_s12184, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t11)
  ret void
}


; ============================================================
; PROCEDURE Send_Bytes
  ; [sparrow-http-responses.adb:173:4]
; ============================================================
define void @sparrow__http__responses__send_bytes_s2501522866(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %status_s12188 = alloca i16
  %content_s12189 = alloca {ptr, ptr}
  %media_type_s12190 = alloca {ptr, ptr}
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L277, label %L276, !prof !1  ; stack extent probe
L276:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L277
L277:
  %this_s12187 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s12188
  store {ptr, ptr} %p2, ptr %content_s12189
  store {ptr, ptr} %p3, ptr %media_type_s12190
  ; [sparrow-http-responses.adb:179:7]
  ; ASSIGN .Status :=
  %t6 = getelementptr i8, ptr %this_s12187, i64 0  ; field
  %t7 = load i16, ptr %status_s12188, !range !11
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t7, ptr %t6  ; assignment
  ; [sparrow-http-responses.adb:180:7]
  ; CALL Set_Content_Type
  ; apply Set_Content_Type (procedure)
  %t9 = load {ptr, ptr}, ptr %media_type_s12190
  call void @sparrow__http__responses__set_content_type_s2600652651(ptr %this_s12187, {ptr, ptr} %t9)
  ; [sparrow-http-responses.adb:181:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t11 = getelementptr i8, ptr %this_s12187, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t11)
  ; [sparrow-http-responses.adb:182:7]
  ; CALL Append
  ; apply Append (procedure)
  %t13 = getelementptr i8, ptr %this_s12187, i64 23  ; field
  %t14 = load {ptr, ptr}, ptr %content_s12189
  call void @sparrow__buffers__append_s3228682939(ptr %t13, {ptr, ptr} %t14)
  ret void
}


; ============================================================
; PROCEDURE Fail
  ; [sparrow-http-responses.adb:185:4]
; ============================================================
define void @sparrow__http__responses__fail_s3285478788(ptr nonnull noalias dereferenceable(51) %p0, i16 %p1) {
entry:
  %status_s12192 = alloca i16
  %ss.mark = alloca { ptr, i64, i64 }
  %t28 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L279, label %L278, !prof !1  ; stack extent probe
L278:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L279
L279:
  %this_s12191 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i16 %p1, ptr %status_s12192
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-responses.adb:187:7]
  ; CALL Send
  ; apply Send (procedure)
  %t8 = load i16, ptr %status_s12192, !range !11
  ; apply Str_UTF8 (type conversion)
  ; apply Reason_Phrase (function)
  %t9 = load i16, ptr %status_s12192, !range !11
  %t10 = call {ptr, ptr} @sparrow__http__reason_phrase_s2642498028(i16 %t9)
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = icmp sle i32 %a1.first, %a1.last
  %t19 = icmp slt i32 %a1.first, 1
  %t20 = icmp sgt i32 %a1.first, 2147483647
  %t21 = or i1 %t19, %t20  ; low bound outside index subtype
  %t22 = icmp slt i32 %a1.last, 1
  %t23 = icmp sgt i32 %a1.last, 2147483647
  %t24 = or i1 %t22, %t23  ; high bound outside index subtype
  %t25 = or i1 %t21, %t24
  %t26 = and i1 %t18, %t25  ; non-null dim bound outside index subtype
  br i1 %t26, label %L280, label %L281, !prof !0
L280:
  br label %L282
L282:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; array bound outside target index subtype
  unreachable
L281:
  %t32 = zext i8 10 to i32
  %t33 = icmp sge i32 %t32, 0
  %t34 = icmp sle i32 %t32, 255
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L284, label %L283, !prof !1
L283:
  br label %L282  ; bound check
L284:
  %t36 = getelementptr i8, ptr %t28, i32 0
  store i8 10, ptr %t36
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.40
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 1, ptr %a1.last.addr.41
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t28, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds.44 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.45 = getelementptr inbounds i32, ptr %a.bounds.44, i32 0
  %a1.first.46 = load i32, ptr %a1.first.addr.45
  %a1.last.addr.47 = getelementptr inbounds i32, ptr %a.bounds.44, i32 1
  %a1.last.48 = load i32, ptr %a1.last.addr.47
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.50 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.51 = getelementptr inbounds i32, ptr %a.bounds.50, i32 0
  %a1.first.52 = load i32, ptr %a1.first.addr.51
  %a1.last.addr.53 = getelementptr inbounds i32, ptr %a.bounds.50, i32 1
  %a1.last.54 = load i32, ptr %a1.last.addr.53
  %a.data.55 = extractvalue {ptr, ptr} %fat, 0
  %t56 = sext i32 %a1.first.46 to i64
  %t57 = sext i32 %a1.last.48 to i64
  %t58 = sub i64 %t57, %t56
  %t59 = add i64 %t58, 1
  %t60 = icmp sgt i64 %t56, %t57
  %t61 = select i1 %t60, i64 0, i64 %t59
  %t62 = sext i32 %a1.first.52 to i64
  %t63 = sext i32 %a1.last.54 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %t68 = add i64 %t61, %t67
  %t69 = icmp eq i64 %t61, 0
  %t70 = select i1 %t69, i32 %a1.first.52, i32 %a1.first.46  ; result low (null-left → right's low)
  %t71 = sext i32 %t70 to i64
  %t72 = add i64 %t71, %t68
  %t73 = sub i64 %t72, 1  ; low + total_len - 1
  %t74 = sext i32 %a1.last.54 to i64
  %t75 = select i1 %t69, i64 %t74, i64 %t73  ; result high (null-left → right's high)
  %t76 = icmp ne i64 %t68, 0
  %t78 = sext i32 2147483647 to i64
  %t79 = icmp sgt i64 %t75, %t78
  %t80 = and i1 %t79, %t76  ; upper-bound check (non-null result)
  br i1 %t80, label %L285, label %L286, !prof !0
L285:
  br label %L282  ; catenation result upper bound exceeds index subtype
L286:
  %a.block.bytes = add i64 %t68, 8  ; bounds and elements together
  %a.bounds.82 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.83 = getelementptr i8, ptr %a.bounds.82, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.83, ptr %a.data, i64 %t61, i1 false)
  %t84 = getelementptr i8, ptr %a.data.83, i64 %t61
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr %a.data.55, i64 %t67, i1 false)
  %t85 = trunc i64 %t75 to i32
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.82, i32 0
  store i32 %t70, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.82, i32 1
  store i32 %t85, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %a.data.83, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.82, 1
  %t90 = load {ptr, ptr}, ptr @sparrow__http__text_plain
  call void @sparrow__http__responses__send_s3223637838(ptr %this_s12191, i16 %t8, {ptr, ptr} %fat.89, {ptr, ptr} %t90)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Redirect
  ; [sparrow-http-responses.adb:190:4]
; ============================================================
define void @sparrow__http__responses__redirect_s2174453284(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1, i16 %p2) {
entry:
  %location_s12194 = alloca {ptr, ptr}
  %status_s12195 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L288, label %L287, !prof !1  ; stack extent probe
L287:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L288
L288:
  %this_s12193 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %location_s12194
  store i16 %p2, ptr %status_s12195
  ; [sparrow-http-responses.adb:191:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Fits_Line (function)
  %t5 = load {ptr, ptr}, ptr %location_s12194
  %t6 = call i8 @sparrow__http__responses__fits_line_s3862502820({ptr, ptr} %t5)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L290, label %L291  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L290:
  ; [sparrow-http-responses.adb:192:10]
  ; ASSIGN .Status :=
  %t9 = getelementptr i8, ptr %this_s12193, i64 0  ; field
  %t10 = load i16, ptr %status_s12195, !range !11
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 %t10, ptr %t9  ; assignment
  ; [sparrow-http-responses.adb:193:10]
  ; CALL Set_Header
  ; apply Set_Header (procedure)
  %t12 = getelementptr [8 x i8], ptr @.str18, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd18, 1
  %t15 = load {ptr, ptr}, ptr %location_s12194
  call void @sparrow__http__responses__set_header_s3016099915(ptr %this_s12193, {ptr, ptr} %fat, {ptr, ptr} %t15)
  ; [sparrow-http-responses.adb:194:10]
  ; CALL Clear
  ; apply Clear (procedure)
  %t17 = getelementptr i8, ptr %this_s12193, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t17)
  br label %L289
L291:
  ; -- ELSE branch
  ; [sparrow-http-responses.adb:196:10]
  ; CALL Fail
  ; apply Fail (procedure)
  call void @sparrow__http__responses__fail_s3285478788(ptr %this_s12193, i16 500)
  br label %L289
  ; -- END IF
L289:
  ret void
}


; ============================================================
; PROCEDURE Begin_Stream
  ; [sparrow-http-responses.adb:200:4]
; ============================================================
define void @sparrow__http__responses__begin_stream_s2174453284(ptr nonnull noalias dereferenceable(51) %p0, {ptr, ptr} %p1, i16 %p2) {
entry:
  %media_type_s12197 = alloca {ptr, ptr}
  %status_s12198 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L293, label %L292, !prof !1  ; stack extent probe
L292:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L293
L293:
  %this_s12196 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %media_type_s12197
  store i16 %p2, ptr %status_s12198
  ; [sparrow-http-responses.adb:201:7]
  ; CALL Begin_Content
  ; apply Begin_Content (procedure)
  %t6 = load i16, ptr %status_s12198, !range !11
  %t7 = load {ptr, ptr}, ptr %media_type_s12197
  call void @sparrow__http__responses__begin_content_s3038229358(ptr %this_s12196, i16 %t6, {ptr, ptr} %t7)
  ; [sparrow-http-responses.adb:202:7]
  ; ASSIGN .Mode :=
  %t9 = getelementptr i8, ptr %this_s12196, i64 45  ; field
  ; bound check omitted: the operands confine the value to Response_Mode
  store i8 1, ptr %t9  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Clear
  ; [sparrow-http-responses.adb:205:4]
; ============================================================
define void @sparrow__http__responses__clear_s4078500789(ptr nonnull noalias dereferenceable(51) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L295, label %L294, !prof !1  ; stack extent probe
L294:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L295
L295:
  %this_s12199 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-responses.adb:206:7]
  ; ASSIGN .Status :=
  %t6 = getelementptr i8, ptr %this_s12199, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 200, ptr %t6  ; assignment
  ; [sparrow-http-responses.adb:207:7]
  ; ASSIGN .Close :=
  %t9 = getelementptr i8, ptr %this_s12199, i64 44  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t9  ; assignment
  ; [sparrow-http-responses.adb:208:7]
  ; ASSIGN .Mode :=
  %t12 = getelementptr i8, ptr %this_s12199, i64 45  ; field
  ; bound check omitted: the operands confine the value to Response_Mode
  store i8 0, ptr %t12  ; assignment
  ; [sparrow-http-responses.adb:209:7]
  ; ASSIGN .Heartbeat :=
  %t15 = getelementptr i8, ptr %this_s12199, i64 46  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t15  ; assignment
  ; [sparrow-http-responses.adb:210:7]
  ; ASSIGN .Endpoint :=
  %t18 = getelementptr i8, ptr %this_s12199, i64 47  ; field
  %t19 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t19, ptr %t18  ; assignment
  ; [sparrow-http-responses.adb:211:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t21 = getelementptr i8, ptr %this_s12199, i64 2  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t21)
  ; [sparrow-http-responses.adb:212:7]
  ; CALL Clear
  ; apply Clear (procedure)
  %t23 = getelementptr i8, ptr %this_s12199, i64 23  ; field
  call void @sparrow__buffers__clear_s2642611327(ptr %t23)
  ret void
}


; ============================================================
; PROCEDURE Free
  ; [sparrow-http-responses.adb:215:4]
; ============================================================
define void @sparrow__http__responses__free_s4078500789(ptr nonnull noalias dereferenceable(51) %p0) {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L297, label %L296, !prof !1  ; stack extent probe
L296:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L297
L297:
  %this_s12200 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-responses.adb:216:7]
  ; ASSIGN .Status :=
  %t6 = getelementptr i8, ptr %this_s12200, i64 0  ; field
  ; bound check omitted: the operands confine the value to Status_Code
  store i16 200, ptr %t6  ; assignment
  ; [sparrow-http-responses.adb:217:7]
  ; ASSIGN .Close :=
  %t9 = getelementptr i8, ptr %this_s12200, i64 44  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t9  ; assignment
  ; [sparrow-http-responses.adb:218:7]
  ; ASSIGN .Mode :=
  %t12 = getelementptr i8, ptr %this_s12200, i64 45  ; field
  ; bound check omitted: the operands confine the value to Response_Mode
  store i8 0, ptr %t12  ; assignment
  ; [sparrow-http-responses.adb:219:7]
  ; ASSIGN .Heartbeat :=
  %t15 = getelementptr i8, ptr %this_s12200, i64 46  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %t15  ; assignment
  ; [sparrow-http-responses.adb:220:7]
  ; ASSIGN .Endpoint :=
  %t18 = getelementptr i8, ptr %this_s12200, i64 47  ; field
  %t19 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t19, ptr %t18  ; assignment
  ; [sparrow-http-responses.adb:221:7]
  ; CALL Free
  ; apply Free (procedure)
  %t21 = getelementptr i8, ptr %this_s12200, i64 2  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t21)
  ; [sparrow-http-responses.adb:222:7]
  ; CALL Free
  ; apply Free (procedure)
  %t23 = getelementptr i8, ptr %this_s12200, i64 23  ; field
  call void @sparrow__buffers__free_s2642611327(ptr %t23)
  ret void
}


; ============================================================
; PROCEDURE Write_Head
  ; [sparrow-http-responses.adb:229:4]
; ============================================================
define void @sparrow__http__responses__write_head_s4104401671(ptr nonnull readonly dereferenceable(51) %p0, ptr nonnull noalias dereferenceable(21) %p1, i64 %p2, i8 %p3) {
entry:
  %now_s12203 = alloca i64
  %keep_alive_s12204 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %code_s12205 = alloca {ptr, ptr}
  %t41 = alloca i232, align 8  ; the result came back as a value
  %t115 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L299, label %L298, !prof !1  ; stack extent probe
L298:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L299
L299:
  %this_s12201 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %into_s12202 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i64 %p2, ptr %now_s12203
  store i8 %p3, ptr %keep_alive_s12204
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-responses.adb:235:7]
  ; CONST Code : {ptr, ptr}
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t8 = getelementptr i8, ptr %this_s12201, i64 0  ; field
  %t9 = load i16, ptr %t8  ; .Status
  ; bound check omitted: the operands confine the value to Long
  %t10 = sext i16 %t9 to i64
  %t11 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t10)
  store {ptr, ptr} %t11, ptr %code_s12205  ; the object IS the result
  ; [sparrow-http-responses.adb:237:7]
  ; CALL Append
  ; apply Append (procedure)
  %t13 = getelementptr [9 x i8], ptr @.str19, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t13, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd19, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat)
  ; [sparrow-http-responses.adb:238:7]
  ; CALL Append
  ; apply Append (procedure)
  %t17 = load {ptr, ptr}, ptr %code_s12205
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t17)
  ; [sparrow-http-responses.adb:239:7]
  ; CALL Append
  ; apply Append (procedure)
  %t19 = add i8 0, 32
  %t22 = zext i8 %t19 to i32
  %t23 = icmp sge i32 %t22, 0
  %t24 = icmp sle i32 %t22, 255
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L301, label %L300, !prof !1
L300:
  br label %L302
L302:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; bound check
  unreachable
L301:
  call void @sparrow__buffers__append_s2228589080(ptr %into_s12202, i8 %t19)
  ; [sparrow-http-responses.adb:240:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Reason_Phrase (function)
  %t29 = getelementptr i8, ptr %this_s12201, i64 0  ; field
  %t30 = load i16, ptr %t29  ; .Status
  %t31 = call {ptr, ptr} @sparrow__http__reason_phrase_s2642498028(i16 %t30)
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t31)
  ; [sparrow-http-responses.adb:241:7]
  ; CALL Append
  ; apply Append (procedure)
  %t33 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t33)
  ; [sparrow-http-responses.adb:242:7]
  ; CALL Append
  ; apply Append (procedure)
  %t35 = getelementptr [6 x i8], ptr @.str20, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd20, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat.37)
  ; [sparrow-http-responses.adb:243:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Http_Date (function)
  %t39 = load i64, ptr %now_s12203
  %t40 = call i232 @sparrow__times__http_date_s3849867844(i64 %t39)
  store i232 %t40, ptr %t41, align 8
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %t41, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr @.bnd21, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat.43)
  ; [sparrow-http-responses.adb:244:7]
  ; CALL Append
  ; apply Append (procedure)
  %t45 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t45)
  ; [sparrow-http-responses.adb:246:7]
  ; IF statement
  ; -- evaluate condition
  %t47 = getelementptr i8, ptr %this_s12201, i64 45  ; field
  %t48 = load i8, ptr %t47  ; .Mode
  %t50 = icmp eq i8 %t48, 1
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L304, label %L305  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L304:
  ; [sparrow-http-responses.adb:247:10]
  ; CALL Append
  ; apply Append (procedure)
  %t54 = getelementptr [26 x i8], ptr @.str21, i64 0, i64 0
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr @.bnd22, 1
  %t57 = load {ptr, ptr}, ptr @sparrow__http__crlf
  %a.bounds = extractvalue {ptr, ptr} %fat.56, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat.56, 0
  %a.bounds.64 = extractvalue {ptr, ptr} %t57, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  %a1.first.66 = load i32, ptr %a1.first.addr.65
  %a1.last.addr.67 = getelementptr inbounds i32, ptr %a.bounds.64, i32 1
  %a1.last.68 = load i32, ptr %a1.last.addr.67
  %a.data.69 = extractvalue {ptr, ptr} %t57, 0
  %t70 = sext i32 %a1.first to i64
  %t71 = sext i32 %a1.last to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = sext i32 %a1.first.66 to i64
  %t77 = sext i32 %a1.last.68 to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %t82 = add i64 %t75, %t81
  %t83 = icmp eq i64 %t75, 0
  %t84 = select i1 %t83, i32 %a1.first.66, i32 %a1.first  ; result low (null-left → right's low)
  %t85 = sext i32 %t84 to i64
  %t86 = add i64 %t85, %t82
  %t87 = sub i64 %t86, 1  ; low + total_len - 1
  %t88 = sext i32 %a1.last.68 to i64
  %t89 = select i1 %t83, i64 %t88, i64 %t87  ; result high (null-left → right's high)
  %t90 = icmp ne i64 %t82, 0
  %t92 = sext i32 2147483647 to i64
  %t93 = icmp sgt i64 %t89, %t92
  %t94 = and i1 %t93, %t90  ; upper-bound check (non-null result)
  br i1 %t94, label %L306, label %L307, !prof !0
L306:
  br label %L302  ; catenation result upper bound exceeds index subtype
L307:
  %a.block.bytes = add i64 %t82, 8  ; bounds and elements together
  %a.bounds.96 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.97 = getelementptr i8, ptr %a.bounds.96, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.97, ptr %a.data, i64 %t75, i1 false)
  %t98 = getelementptr i8, ptr %a.data.97, i64 %t75
  call void @llvm.memcpy.p0.p0.i64(ptr %t98, ptr %a.data.69, i64 %t81, i1 false)
  %t99 = trunc i64 %t89 to i32
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  store i32 %t84, ptr %a1.first.addr.100
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  store i32 %t99, ptr %a1.last.addr.101
  %fat.data.102 = insertvalue {ptr, ptr} undef, ptr %a.data.97, 0
  %fat.103 = insertvalue {ptr, ptr} %fat.data.102, ptr %a.bounds.96, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat.103)
  br label %L303

  ; -- ELSIF #1
  ; [sparrow-http-responses.adb:248:7]
L305:
  %t105 = getelementptr i8, ptr %this_s12201, i64 0  ; field
  %t106 = load i16, ptr %t105  ; .Status
  %t107 = add i32 0, 200
  %t109 = sext i16 %t106 to i32
  %t108 = icmp sge i32 %t109, %t107
  %t110 = zext i1 %t108 to i8
  %t111 = icmp ne i8 %t110, 0
  br label %Landthen_check310
Landthen_check310:
  br i1 %t111, label %Landthen_right308, label %Landthen_done309
Landthen_right308:
  %t113 = getelementptr i8, ptr %this_s12201, i64 0  ; field
  %t114 = load i16, ptr %t113  ; .Status
  store i1 true, ptr %t115
  %t117 = icmp eq i16 %t114, 204
  %t118 = xor i1 %t117, 1
  %t119 = load i1, ptr %t115
  %t120 = and i1 %t119, %t118
  store i1 %t120, ptr %t115
  %t121 = load i1, ptr %t115
  br i1 %t121, label %L312, label %L311  ; try the next choice while none has matched
L312:
  %t123 = icmp eq i16 %t114, 304
  %t124 = xor i1 %t123, 1
  %t125 = load i1, ptr %t115
  %t126 = and i1 %t125, %t124
  store i1 %t126, ptr %t115
  br label %L311
L311:
  %t127 = load i1, ptr %t115
  %t128 = xor i1 %t127, 1
  %t129 = xor i1 %t128, 1
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br label %Landthen_merge313
Landthen_merge313:
  br label %Landthen_done309
Landthen_done309:
  %t132 = phi i1 [ false, %Landthen_check310 ], [ %t131, %Landthen_merge313 ]
  %t133 = zext i1 %t132 to i8
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L314, label %L315  ; ELSIF cond
L314:
  ; [sparrow-http-responses.adb:249:10]
  ; CALL Append
  ; apply Append (procedure)
  %t136 = getelementptr [16 x i8], ptr @.str22, i64 0, i64 0
  %fat.data.137 = insertvalue {ptr, ptr} undef, ptr %t136, 0
  %fat.138 = insertvalue {ptr, ptr} %fat.data.137, ptr @.bnd23, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat.138)
  ; [sparrow-http-responses.adb:250:10]
  ; CALL Append_Integer
  ; apply Append_Integer (procedure)
  ; apply Long (type conversion)
  %t141 = getelementptr i8, ptr %this_s12201, i64 23  ; field
  %t142 = getelementptr i8, ptr %t141, i64 16  ; field
  %t143 = load i32, ptr %t142  ; .Length
  ; bound check omitted: the operands confine the value to Long
  %t144 = sext i32 %t143 to i64
  call void @sparrow__buffers__append_integer_s3022890010(ptr %into_s12202, i64 %t144)
  ; [sparrow-http-responses.adb:251:10]
  ; CALL Append
  ; apply Append (procedure)
  %t146 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t146)
  br label %L303
L315:
  br label %L303
  ; -- END IF
L303:
  ; [sparrow-http-responses.adb:253:7]
  ; IF statement
  ; -- evaluate condition
  %t147 = load i8, ptr %keep_alive_s12204, !range !9
  %t149 = icmp ne i8 %t147, 0
  %t150 = xor i1 %t149, 1
  %t148 = zext i1 %t150 to i8
  %t151 = icmp ne i8 %t148, 0
  br i1 %t151, label %L317, label %L318  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L317:
  ; [sparrow-http-responses.adb:254:10]
  ; CALL Append
  ; apply Append (procedure)
  %t153 = getelementptr [17 x i8], ptr @.str23, i64 0, i64 0
  %fat.data.154 = insertvalue {ptr, ptr} undef, ptr %t153, 0
  %fat.155 = insertvalue {ptr, ptr} %fat.data.154, ptr @.bnd24, 1
  %t156 = load {ptr, ptr}, ptr @sparrow__http__crlf
  %a.bounds.157 = extractvalue {ptr, ptr} %fat.155, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %a.data.162 = extractvalue {ptr, ptr} %fat.155, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %a.data.168 = extractvalue {ptr, ptr} %t156, 0
  %t169 = sext i32 %a1.first.159 to i64
  %t170 = sext i32 %a1.last.161 to i64
  %t171 = sub i64 %t170, %t169
  %t172 = add i64 %t171, 1
  %t173 = icmp sgt i64 %t169, %t170
  %t174 = select i1 %t173, i64 0, i64 %t172
  %t175 = sext i32 %a1.first.165 to i64
  %t176 = sext i32 %a1.last.167 to i64
  %t177 = sub i64 %t176, %t175
  %t178 = add i64 %t177, 1
  %t179 = icmp sgt i64 %t175, %t176
  %t180 = select i1 %t179, i64 0, i64 %t178
  %t181 = add i64 %t174, %t180
  %t182 = icmp eq i64 %t174, 0
  %t183 = select i1 %t182, i32 %a1.first.165, i32 %a1.first.159  ; result low (null-left → right's low)
  %t184 = sext i32 %t183 to i64
  %t185 = add i64 %t184, %t181
  %t186 = sub i64 %t185, 1  ; low + total_len - 1
  %t187 = sext i32 %a1.last.167 to i64
  %t188 = select i1 %t182, i64 %t187, i64 %t186  ; result high (null-left → right's high)
  %t189 = icmp ne i64 %t181, 0
  %t191 = sext i32 2147483647 to i64
  %t192 = icmp sgt i64 %t188, %t191
  %t193 = and i1 %t192, %t189  ; upper-bound check (non-null result)
  br i1 %t193, label %L319, label %L320, !prof !0
L319:
  br label %L302  ; catenation result upper bound exceeds index subtype
L320:
  %a.block.bytes.194 = add i64 %t181, 8  ; bounds and elements together
  %a.bounds.195 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.194)
  %a.data.196 = getelementptr i8, ptr %a.bounds.195, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.196, ptr %a.data.162, i64 %t174, i1 false)
  %t197 = getelementptr i8, ptr %a.data.196, i64 %t174
  call void @llvm.memcpy.p0.p0.i64(ptr %t197, ptr %a.data.168, i64 %t180, i1 false)
  %t198 = trunc i64 %t188 to i32
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.195, i32 0
  store i32 %t183, ptr %a1.first.addr.199
  %a1.last.addr.200 = getelementptr inbounds i32, ptr %a.bounds.195, i32 1
  store i32 %t198, ptr %a1.last.addr.200
  %fat.data.201 = insertvalue {ptr, ptr} undef, ptr %a.data.196, 0
  %fat.202 = insertvalue {ptr, ptr} %fat.data.201, ptr %a.bounds.195, 1
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %fat.202)
  br label %L316
L318:
  br label %L316
  ; -- END IF
L316:
  ; [sparrow-http-responses.adb:256:7]
  ; CALL Append
  ; apply Append (procedure)
  ; apply Content (function)
  %t205 = getelementptr i8, ptr %this_s12201, i64 2  ; field
  %t206 = call {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr %t205)
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t206)
  ; [sparrow-http-responses.adb:257:7]
  ; CALL Append
  ; apply Append (procedure)
  %t208 = load {ptr, ptr}, ptr @sparrow__http__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %into_s12202, {ptr, ptr} %t208)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__http__responses___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__http__responses__set_header_s3016099915.elab  ; Set_Header body elaborated
  store i1 true, ptr @sparrow__http__responses__set_content_type_s2600652651.elab  ; Set_Content_Type body elaborated
  store i1 true, ptr @sparrow__http__responses__header_s3897041323.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__http__responses__remove_header_s2600652651.elab  ; Remove_Header body elaborated
  store i1 true, ptr @sparrow__http__responses__set_cookie_s2218535062.elab  ; Set_Cookie body elaborated
  store i1 true, ptr @sparrow__http__responses__send_s3223637838.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__http__responses__begin_content_s3038229358.elab  ; Begin_Content body elaborated
  store i1 true, ptr @sparrow__http__responses__send_bytes_s2501522866.elab  ; Send_Bytes body elaborated
  store i1 true, ptr @sparrow__http__responses__fail_s3285478788.elab  ; Fail body elaborated
  store i1 true, ptr @sparrow__http__responses__redirect_s2174453284.elab  ; Redirect body elaborated
  store i1 true, ptr @sparrow__http__responses__begin_stream_s2174453284.elab  ; Begin_Stream body elaborated
  store i1 true, ptr @sparrow__http__responses__clear_s4078500789.elab  ; Clear body elaborated
  store i1 true, ptr @sparrow__http__responses__free_s4078500789.elab  ; Free body elaborated
  store i1 true, ptr @sparrow__http__responses__write_head_s4104401671.elab  ; Write_Head body elaborated
  store i1 true, ptr @sparrow__http__responses.elab  ; Responses body elaborated
  ret void
}


; String constants
@sparrow__http__responses.elab = linkonce_odr global i1 false
@sparrow__http__responses__valid_s3826106252.elab = linkonce_odr global i1 false
@sparrow__http__responses__set_header_s3016099915.elab = linkonce_odr global i1 false
@sparrow__http__responses__set_content_type_s2600652651.elab = linkonce_odr global i1 false
@sparrow__http__responses__header_s3897041323.elab = linkonce_odr global i1 false
@sparrow__http__responses__remove_header_s2600652651.elab = linkonce_odr global i1 false
@sparrow__http__responses__set_cookie_s2218535062.elab = linkonce_odr global i1 false
@sparrow__http__responses__send_s3223637838.elab = linkonce_odr global i1 false
@sparrow__http__responses__begin_content_s3038229358.elab = linkonce_odr global i1 false
@sparrow__http__responses__begin_stream_s2174453284.elab = linkonce_odr global i1 false
@sparrow__http__responses__send_bytes_s2501522866.elab = linkonce_odr global i1 false
@sparrow__http__responses__fail_s3285478788.elab = linkonce_odr global i1 false
@sparrow__http__responses__redirect_s2174453284.elab = linkonce_odr global i1 false
@sparrow__http__responses__clear_s4078500789.elab = linkonce_odr global i1 false
@sparrow__http__responses__free_s4078500789.elab = linkonce_odr global i1 false
@sparrow__http__responses__write_head_s4104401671.elab = linkonce_odr global i1 false
@sparrow__http__responses__fits_line_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__responses__is_name_s3862502820.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [2 x i8] c": ", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [12 x i8] c"Content-Type", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@sparrow__http__responses__line_end_s2920819091.elab = linkonce_odr global i1 false
@sparrow__http__responses__colon_of_s2205203288.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@cookie_safe_s12175.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [10 x i8] c"Set-Cookie", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [7 x i8] c"; Path=", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [10 x i8] c"; Max-Age=", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [11 x i8] c"; Max-Age=0", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [10 x i8] c"; HttpOnly", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str12 = private unnamed_addr constant [8 x i8] c"; Secure", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str13 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str14 = private unnamed_addr constant [11 x i8] c"; SameSite=", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str15 = private unnamed_addr constant [6 x i8] c"Strict", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.str16 = private unnamed_addr constant [3 x i8] c"Lax", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@.str17 = private unnamed_addr constant [4 x i8] c"None", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str18 = private unnamed_addr constant [8 x i8] c"Location", align 2
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str19 = private unnamed_addr constant [9 x i8] c"HTTP/1.1 ", align 2
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str20 = private unnamed_addr constant [6 x i8] c"Date: ", align 2
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 6]  ; static bounds for 1 dims
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 1, i32 29]  ; static bounds for 1 dims
@.str21 = private unnamed_addr constant [26 x i8] c"Transfer-Encoding: chunked", align 2
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 1, i32 26]  ; static bounds for 1 dims
@.str22 = private unnamed_addr constant [16 x i8] c"Content-Length: ", align 2
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str23 = private unnamed_addr constant [17 x i8] c"Connection: close", align 2
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L744, label %L743, !prof !1  ; stack extent probe
L743:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L744
L744:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L746, label %L745, !prof !1
L745:
  br label %L747
L747:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L746:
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
@sparrow__http__text_plain.data = linkonce_odr constant [25 x i8] c"text/plain; charset=utf-8"
@sparrow__http__text_plain.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 25 }
@sparrow__http__text_plain = linkonce_odr constant {ptr, ptr} { ptr @sparrow__http__text_plain.data, ptr @sparrow__http__text_plain.bounds }
  ; [sparrow-http.ads:56:4]
  ; CONST Text_Html : {ptr, ptr}
@sparrow__http__no_connection = linkonce_odr global [16 x i8] zeroinitializer, align 8
  ; [sparrow-http.ads:110:4]
  ; CONST No_Trace : ptr
@sparrow__http__no_trace = linkonce_odr global [133 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Reason_Phrase
  ; [sparrow-http.adb:5:4]
; ============================================================
define linkonce_odr {ptr, ptr} @sparrow__http__reason_phrase_s2642498028(i16 %p0) inlinehint {
entry:
  %status_s11949 = alloca i16
  store i16 %p0, ptr %status_s11949
  ; [sparrow-http.adb:6:7]
  ; RETURN from Reason_Phrase
  ; [sparrow-http.adb:6:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i16, ptr %status_s11949, !range !11
  ; -- dispatch 39 alternative(s): 38 switch entry(s), 0 range compare(s)
  switch i16 %t5, label %L789 [ i16 100, label %L751 i16 101, label %L752 i16 200, label %L753 i16 201, label %L754 i16 202, label %L755 i16 204, label %L756 i16 206, label %L757 i16 301, label %L758 i16 302, label %L759 i16 303, label %L760 i16 304, label %L761 i16 307, label %L762 i16 308, label %L763 i16 400, label %L764 i16 401, label %L765 i16 403, label %L766 i16 404, label %L767 i16 405, label %L768 i16 406, label %L769 i16 408, label %L770 i16 409, label %L771 i16 410, label %L772 i16 411, label %L773 i16 412, label %L774 i16 413, label %L775 i16 414, label %L776 i16 415, label %L777 i16 416, label %L778 i16 422, label %L779 i16 426, label %L780 i16 428, label %L781 i16 429, label %L782 i16 431, label %L783 i16 500, label %L784 i16 501, label %L785 i16 502, label %L786 i16 503, label %L787 i16 504, label %L788 ]
  ; -- CASE expression alternatives
L751:
  %t6 = getelementptr [8 x i8], ptr @.str24, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  br label %L790
L790:
  br label %L750
L752:
  %t9 = getelementptr [19 x i8], ptr @.str25, i64 0, i64 0
  %fat.data.10 = insertvalue {ptr, ptr} undef, ptr %t9, 0
  %fat.11 = insertvalue {ptr, ptr} %fat.data.10, ptr @.bnd26, 1
  br label %L791
L791:
  br label %L750
L753:
  %t12 = getelementptr [2 x i8], ptr @.str26, i64 0, i64 0
  %fat.data.13 = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat.14 = insertvalue {ptr, ptr} %fat.data.13, ptr @.bnd27, 1
  br label %L792
L792:
  br label %L750
L754:
  %t15 = getelementptr [7 x i8], ptr @.str27, i64 0, i64 0
  %fat.data.16 = insertvalue {ptr, ptr} undef, ptr %t15, 0
  %fat.17 = insertvalue {ptr, ptr} %fat.data.16, ptr @.bnd28, 1
  br label %L793
L793:
  br label %L750
L755:
  %t18 = getelementptr [8 x i8], ptr @.str28, i64 0, i64 0
  %fat.data.19 = insertvalue {ptr, ptr} undef, ptr %t18, 0
  %fat.20 = insertvalue {ptr, ptr} %fat.data.19, ptr @.bnd29, 1
  br label %L794
L794:
  br label %L750
L756:
  %t21 = getelementptr [10 x i8], ptr @.str29, i64 0, i64 0
  %fat.data.22 = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat.23 = insertvalue {ptr, ptr} %fat.data.22, ptr @.bnd30, 1
  br label %L795
L795:
  br label %L750
L757:
  %t24 = getelementptr [15 x i8], ptr @.str30, i64 0, i64 0
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %t24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr @.bnd31, 1
  br label %L796
L796:
  br label %L750
L758:
  %t27 = getelementptr [17 x i8], ptr @.str31, i64 0, i64 0
  %fat.data.28 = insertvalue {ptr, ptr} undef, ptr %t27, 0
  %fat.29 = insertvalue {ptr, ptr} %fat.data.28, ptr @.bnd32, 1
  br label %L797
L797:
  br label %L750
L759:
  %t30 = getelementptr [5 x i8], ptr @.str32, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd33, 1
  br label %L798
L798:
  br label %L750
L760:
  %t33 = getelementptr [9 x i8], ptr @.str33, i64 0, i64 0
  %fat.data.34 = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat.35 = insertvalue {ptr, ptr} %fat.data.34, ptr @.bnd34, 1
  br label %L799
L799:
  br label %L750
L761:
  %t36 = getelementptr [12 x i8], ptr @.str34, i64 0, i64 0
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr @.bnd35, 1
  br label %L800
L800:
  br label %L750
L762:
  %t39 = getelementptr [18 x i8], ptr @.str35, i64 0, i64 0
  %fat.data.40 = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat.41 = insertvalue {ptr, ptr} %fat.data.40, ptr @.bnd36, 1
  br label %L801
L801:
  br label %L750
L763:
  %t42 = getelementptr [18 x i8], ptr @.str36, i64 0, i64 0
  %fat.data.43 = insertvalue {ptr, ptr} undef, ptr %t42, 0
  %fat.44 = insertvalue {ptr, ptr} %fat.data.43, ptr @.bnd37, 1
  br label %L802
L802:
  br label %L750
L764:
  %t45 = getelementptr [11 x i8], ptr @.str37, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd38, 1
  br label %L803
L803:
  br label %L750
L765:
  %t48 = getelementptr [12 x i8], ptr @.str38, i64 0, i64 0
  %fat.data.49 = insertvalue {ptr, ptr} undef, ptr %t48, 0
  %fat.50 = insertvalue {ptr, ptr} %fat.data.49, ptr @.bnd39, 1
  br label %L804
L804:
  br label %L750
L766:
  %t51 = getelementptr [9 x i8], ptr @.str39, i64 0, i64 0
  %fat.data.52 = insertvalue {ptr, ptr} undef, ptr %t51, 0
  %fat.53 = insertvalue {ptr, ptr} %fat.data.52, ptr @.bnd40, 1
  br label %L805
L805:
  br label %L750
L767:
  %t54 = getelementptr [9 x i8], ptr @.str40, i64 0, i64 0
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr @.bnd41, 1
  br label %L806
L806:
  br label %L750
L768:
  %t57 = getelementptr [18 x i8], ptr @.str41, i64 0, i64 0
  %fat.data.58 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.59 = insertvalue {ptr, ptr} %fat.data.58, ptr @.bnd42, 1
  br label %L807
L807:
  br label %L750
L769:
  %t60 = getelementptr [14 x i8], ptr @.str42, i64 0, i64 0
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd43, 1
  br label %L808
L808:
  br label %L750
L770:
  %t63 = getelementptr [15 x i8], ptr @.str43, i64 0, i64 0
  %fat.data.64 = insertvalue {ptr, ptr} undef, ptr %t63, 0
  %fat.65 = insertvalue {ptr, ptr} %fat.data.64, ptr @.bnd44, 1
  br label %L809
L809:
  br label %L750
L771:
  %t66 = getelementptr [8 x i8], ptr @.str44, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd45, 1
  br label %L810
L810:
  br label %L750
L772:
  %t69 = getelementptr [4 x i8], ptr @.str45, i64 0, i64 0
  %fat.data.70 = insertvalue {ptr, ptr} undef, ptr %t69, 0
  %fat.71 = insertvalue {ptr, ptr} %fat.data.70, ptr @.bnd46, 1
  br label %L811
L811:
  br label %L750
L773:
  %t72 = getelementptr [15 x i8], ptr @.str46, i64 0, i64 0
  %fat.data.73 = insertvalue {ptr, ptr} undef, ptr %t72, 0
  %fat.74 = insertvalue {ptr, ptr} %fat.data.73, ptr @.bnd47, 1
  br label %L812
L812:
  br label %L750
L774:
  %t75 = getelementptr [19 x i8], ptr @.str47, i64 0, i64 0
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t75, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr @.bnd48, 1
  br label %L813
L813:
  br label %L750
L775:
  %t78 = getelementptr [17 x i8], ptr @.str48, i64 0, i64 0
  %fat.data.79 = insertvalue {ptr, ptr} undef, ptr %t78, 0
  %fat.80 = insertvalue {ptr, ptr} %fat.data.79, ptr @.bnd49, 1
  br label %L814
L814:
  br label %L750
L776:
  %t81 = getelementptr [12 x i8], ptr @.str49, i64 0, i64 0
  %fat.data.82 = insertvalue {ptr, ptr} undef, ptr %t81, 0
  %fat.83 = insertvalue {ptr, ptr} %fat.data.82, ptr @.bnd50, 1
  br label %L815
L815:
  br label %L750
L777:
  %t84 = getelementptr [22 x i8], ptr @.str50, i64 0, i64 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t84, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd51, 1
  br label %L816
L816:
  br label %L750
L778:
  %t87 = getelementptr [21 x i8], ptr @.str51, i64 0, i64 0
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %t87, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr @.bnd52, 1
  br label %L817
L817:
  br label %L750
L779:
  %t90 = getelementptr [21 x i8], ptr @.str52, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd53, 1
  br label %L818
L818:
  br label %L750
L780:
  %t93 = getelementptr [16 x i8], ptr @.str53, i64 0, i64 0
  %fat.data.94 = insertvalue {ptr, ptr} undef, ptr %t93, 0
  %fat.95 = insertvalue {ptr, ptr} %fat.data.94, ptr @.bnd54, 1
  br label %L819
L819:
  br label %L750
L781:
  %t96 = getelementptr [21 x i8], ptr @.str54, i64 0, i64 0
  %fat.data.97 = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat.98 = insertvalue {ptr, ptr} %fat.data.97, ptr @.bnd55, 1
  br label %L820
L820:
  br label %L750
L782:
  %t99 = getelementptr [17 x i8], ptr @.str55, i64 0, i64 0
  %fat.data.100 = insertvalue {ptr, ptr} undef, ptr %t99, 0
  %fat.101 = insertvalue {ptr, ptr} %fat.data.100, ptr @.bnd56, 1
  br label %L821
L821:
  br label %L750
L783:
  %t102 = getelementptr [31 x i8], ptr @.str56, i64 0, i64 0
  %fat.data.103 = insertvalue {ptr, ptr} undef, ptr %t102, 0
  %fat.104 = insertvalue {ptr, ptr} %fat.data.103, ptr @.bnd57, 1
  br label %L822
L822:
  br label %L750
L784:
  %t105 = getelementptr [21 x i8], ptr @.str57, i64 0, i64 0
  %fat.data.106 = insertvalue {ptr, ptr} undef, ptr %t105, 0
  %fat.107 = insertvalue {ptr, ptr} %fat.data.106, ptr @.bnd58, 1
  br label %L823
L823:
  br label %L750
L785:
  %t108 = getelementptr [15 x i8], ptr @.str58, i64 0, i64 0
  %fat.data.109 = insertvalue {ptr, ptr} undef, ptr %t108, 0
  %fat.110 = insertvalue {ptr, ptr} %fat.data.109, ptr @.bnd59, 1
  br label %L824
L824:
  br label %L750
L786:
  %t111 = getelementptr [11 x i8], ptr @.str59, i64 0, i64 0
  %fat.data.112 = insertvalue {ptr, ptr} undef, ptr %t111, 0
  %fat.113 = insertvalue {ptr, ptr} %fat.data.112, ptr @.bnd60, 1
  br label %L825
L825:
  br label %L750
L787:
  %t114 = getelementptr [19 x i8], ptr @.str60, i64 0, i64 0
  %fat.data.115 = insertvalue {ptr, ptr} undef, ptr %t114, 0
  %fat.116 = insertvalue {ptr, ptr} %fat.data.115, ptr @.bnd61, 1
  br label %L826
L826:
  br label %L750
L788:
  %t117 = getelementptr [15 x i8], ptr @.str61, i64 0, i64 0
  %fat.data.118 = insertvalue {ptr, ptr} undef, ptr %t117, 0
  %fat.119 = insertvalue {ptr, ptr} %fat.data.118, ptr @.bnd62, 1
  br label %L827
L827:
  br label %L750
L789:
  %t120 = getelementptr [7 x i8], ptr @.str62, i64 0, i64 0
  %fat.data.121 = insertvalue {ptr, ptr} undef, ptr %t120, 0
  %fat.122 = insertvalue {ptr, ptr} %fat.data.121, ptr @.bnd63, 1
  br label %L828
L828:
  br label %L750
L750:
  %t123 = phi {ptr, ptr} [ %fat, %L790 ], [ %fat.11, %L791 ], [ %fat.14, %L792 ], [ %fat.17, %L793 ], [ %fat.20, %L794 ], [ %fat.23, %L795 ], [ %fat.26, %L796 ], [ %fat.29, %L797 ], [ %fat.32, %L798 ], [ %fat.35, %L799 ], [ %fat.38, %L800 ], [ %fat.41, %L801 ], [ %fat.44, %L802 ], [ %fat.47, %L803 ], [ %fat.50, %L804 ], [ %fat.53, %L805 ], [ %fat.56, %L806 ], [ %fat.59, %L807 ], [ %fat.62, %L808 ], [ %fat.65, %L809 ], [ %fat.68, %L810 ], [ %fat.71, %L811 ], [ %fat.74, %L812 ], [ %fat.77, %L813 ], [ %fat.80, %L814 ], [ %fat.83, %L815 ], [ %fat.86, %L816 ], [ %fat.89, %L817 ], [ %fat.92, %L818 ], [ %fat.95, %L819 ], [ %fat.98, %L820 ], [ %fat.101, %L821 ], [ %fat.104, %L822 ], [ %fat.107, %L823 ], [ %fat.110, %L824 ], [ %fat.113, %L825 ], [ %fat.116, %L826 ], [ %fat.119, %L827 ], [ %fat.122, %L828 ]
  %a.data = extractvalue {ptr, ptr} %t123, 0
  %a.bounds = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t130 = sext i32 %a1.first to i64
  %t131 = sext i32 %a1.last to i64
  %t132 = sub i64 %t131, %t130
  %t133 = add i64 %t132, 1
  %t134 = icmp sgt i64 %t130, %t131
  %t135 = select i1 %t134, i64 0, i64 %t133
  %t136 = mul i64 %t135, 1
  %a.block.bytes = add i64 %t136, 8  ; bounds and elements together
  %a.bounds.138 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.139 = getelementptr i8, ptr %a.bounds.138, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.138, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.139, ptr %a.data, i64 %t136, i1 false)
  %fat.data.140 = insertvalue {ptr, ptr} undef, ptr %a.data.139, 0
  %fat.141 = insertvalue {ptr, ptr} %fat.data.140, ptr %a.bounds.138, 1
  ret {ptr, ptr} %fat.141
}


; Package body elaboration
define linkonce_odr void @sparrow__http___elab() {
entry:
  %t7 = alloca i8
  %t16 = alloca i8
  ; elaborate CRLF
  store i8 13, ptr %t7
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd64, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd65, 1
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
  br i1 %t46, label %L831, label %L832, !prof !0
L831:
  br label %L833
L833:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L832:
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
  br i1 %t87, label %L835, label %L834, !prof !1
L834:
  br label %L833  ; bound check
L835:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L837, label %L836, !prof !1
L836:
  br label %L833  ; bound check
L837:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L839, label %L838, !prof !1
L838:
  br label %L833  ; bound check
L839:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L841, label %L840, !prof !1
L840:
  br label %L833  ; bound check
L841:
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
  br i1 %t139, label %L843, label %L842, !prof !1
L842:
  br label %L833  ; bound check
L843:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.str24 = private unnamed_addr constant [8 x i8] c"Continue", align 2
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str25 = private unnamed_addr constant [19 x i8] c"Switching Protocols", align 2
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str26 = private unnamed_addr constant [2 x i8] c"OK", align 2
@.bnd27 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str27 = private unnamed_addr constant [7 x i8] c"Created", align 2
@.bnd28 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str28 = private unnamed_addr constant [8 x i8] c"Accepted", align 2
@.bnd29 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str29 = private unnamed_addr constant [10 x i8] c"No Content", align 2
@.bnd30 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str30 = private unnamed_addr constant [15 x i8] c"Partial Content", align 2
@.bnd31 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str31 = private unnamed_addr constant [17 x i8] c"Moved Permanently", align 2
@.bnd32 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str32 = private unnamed_addr constant [5 x i8] c"Found", align 2
@.bnd33 = private unnamed_addr constant [2 x i32] [i32 1, i32 5]  ; static bounds for 1 dims
@.str33 = private unnamed_addr constant [9 x i8] c"See Other", align 2
@.bnd34 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str34 = private unnamed_addr constant [12 x i8] c"Not Modified", align 2
@.bnd35 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str35 = private unnamed_addr constant [18 x i8] c"Temporary Redirect", align 2
@.bnd36 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str36 = private unnamed_addr constant [18 x i8] c"Permanent Redirect", align 2
@.bnd37 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str37 = private unnamed_addr constant [11 x i8] c"Bad Request", align 2
@.bnd38 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str38 = private unnamed_addr constant [12 x i8] c"Unauthorized", align 2
@.bnd39 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str39 = private unnamed_addr constant [9 x i8] c"Forbidden", align 2
@.bnd40 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str40 = private unnamed_addr constant [9 x i8] c"Not Found", align 2
@.bnd41 = private unnamed_addr constant [2 x i32] [i32 1, i32 9]  ; static bounds for 1 dims
@.str41 = private unnamed_addr constant [18 x i8] c"Method Not Allowed", align 2
@.bnd42 = private unnamed_addr constant [2 x i32] [i32 1, i32 18]  ; static bounds for 1 dims
@.str42 = private unnamed_addr constant [14 x i8] c"Not Acceptable", align 2
@.bnd43 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.str43 = private unnamed_addr constant [15 x i8] c"Request Timeout", align 2
@.bnd44 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str44 = private unnamed_addr constant [8 x i8] c"Conflict", align 2
@.bnd45 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str45 = private unnamed_addr constant [4 x i8] c"Gone", align 2
@.bnd46 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str46 = private unnamed_addr constant [15 x i8] c"Length Required", align 2
@.bnd47 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str47 = private unnamed_addr constant [19 x i8] c"Precondition Failed", align 2
@.bnd48 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str48 = private unnamed_addr constant [17 x i8] c"Content Too Large", align 2
@.bnd49 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str49 = private unnamed_addr constant [12 x i8] c"URI Too Long", align 2
@.bnd50 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str50 = private unnamed_addr constant [22 x i8] c"Unsupported Media Type", align 2
@.bnd51 = private unnamed_addr constant [2 x i32] [i32 1, i32 22]  ; static bounds for 1 dims
@.str51 = private unnamed_addr constant [21 x i8] c"Range Not Satisfiable", align 2
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str52 = private unnamed_addr constant [21 x i8] c"Unprocessable Content", align 2
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str53 = private unnamed_addr constant [16 x i8] c"Upgrade Required", align 2
@.bnd54 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str54 = private unnamed_addr constant [21 x i8] c"Precondition Required", align 2
@.bnd55 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str55 = private unnamed_addr constant [17 x i8] c"Too Many Requests", align 2
@.bnd56 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str56 = private unnamed_addr constant [31 x i8] c"Request Header Fields Too Large", align 2
@.bnd57 = private unnamed_addr constant [2 x i32] [i32 1, i32 31]  ; static bounds for 1 dims
@.str57 = private unnamed_addr constant [21 x i8] c"Internal Server Error", align 2
@.bnd58 = private unnamed_addr constant [2 x i32] [i32 1, i32 21]  ; static bounds for 1 dims
@.str58 = private unnamed_addr constant [15 x i8] c"Not Implemented", align 2
@.bnd59 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str59 = private unnamed_addr constant [11 x i8] c"Bad Gateway", align 2
@.bnd60 = private unnamed_addr constant [2 x i32] [i32 1, i32 11]  ; static bounds for 1 dims
@.str60 = private unnamed_addr constant [19 x i8] c"Service Unavailable", align 2
@.bnd61 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str61 = private unnamed_addr constant [15 x i8] c"Gateway Timeout", align 2
@.bnd62 = private unnamed_addr constant [2 x i32] [i32 1, i32 15]  ; static bounds for 1 dims
@.str62 = private unnamed_addr constant [7 x i8] c"Unknown", align 2
@.bnd63 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.bnd64 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd65 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
declare i8 @sparrow__buffers__valid_s2718500060(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__buffers__content_s3334636461(ptr nonnull readonly dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__clear_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_text_s3049062459(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
declare void @sparrow__buffers__free_s2642611327(ptr nonnull dereferenceable(21))  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s2228589080(ptr nonnull dereferenceable(21), i8)  ; SEPARATE-boundary callee
declare i232 @sparrow__times__http_date_s3849867844(i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_integer_s3022890010(ptr nonnull dereferenceable(21), i64)  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
!11 = !{i16 100, i16 600}
