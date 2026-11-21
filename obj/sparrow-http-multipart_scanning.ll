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

  ; [sparrow-http-multipart_scanning.ads:12:4]
  ; CONST Max_Index : i32
@sparrow__http__multipart_scanning__max_index = global i32 0
  ; [sparrow-http-multipart_scanning.adb:5:4]
  ; CONST CRLF : {ptr, ptr}
@sparrow__http__multipart_scanning__crlf = global {ptr, ptr} zeroinitializer, align 4

; ============================================================
; FUNCTION Find
  ; [sparrow-http-multipart_scanning.adb:7:4]
; ============================================================
define i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %text_s11980 = alloca {ptr, ptr}
  %pattern_s11981 = alloca {ptr, ptr}
  %start_s11982 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t211 = alloca i1  ; whether the elements agree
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
  store {ptr, ptr} %p0, ptr %text_s11980
  store {ptr, ptr} %p1, ptr %pattern_s11981
  ; [sparrow-http-multipart_scanning.adb:9:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %text_s11980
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
  %t19 = load {ptr, ptr}, ptr %pattern_s11981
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
  %t31 = icmp slt i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-http-multipart_scanning.adb:10:10]
  ; RETURN from Find
  %t34 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t34
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-http-multipart_scanning.adb:12:7]
  ; FOR Start IN  ... LOOP
  ; -- storage for loop parameter Start
  ; -- compute range bounds
  %t36 = load {ptr, ptr}, ptr %text_s11980
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %t41 = load {ptr, ptr}, ptr %text_s11980
  %a.bounds.42 = extractvalue {ptr, ptr} %t41, 1
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t46 = load {ptr, ptr}, ptr %pattern_s11981
  %a.bounds.47 = extractvalue {ptr, ptr} %t46, 1
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = sext i32 %a1.first.49 to i64
  %t53 = sext i32 %a1.last.51 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t59 = sext i32 %a1.last.44 to i64
  %t60 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t59, i64 %t57)
  %t61 = extractvalue {i64, i1} %t60, 0
  %t62 = extractvalue {i64, i1} %t60, 1
  br i1 %t62, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t63 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t63)  ; arithmetic overflow
  unreachable
L7:
  %t64 = add i32 0, 1
  %t66 = sext i32 %t64 to i64
  %t67 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t61, i64 %t66)
  %t68 = extractvalue {i64, i1} %t67, 0
  %t69 = extractvalue {i64, i1} %t67, 1
  br i1 %t69, label %L9, label %L10, !prof !0
L9:
  br label %L8  ; arithmetic overflow
L10:
  %t72 = sext i32 -2147483648 to i64
  %t73 = sext i32 2147483647 to i64
  %t74 = icmp sge i64 %t68, %t72
  %t75 = icmp sle i64 %t68, %t73
  %t76 = and i1 %t74, %t75
  br i1 %t76, label %L12, label %L11, !prof !1
L11:
  br label %L8  ; bound check
L12:
  %t77 = trunc i64 %t68 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Start.range.null = icmp sgt i32 %a1.first.39, %t77
  br i1 %Start.range.null, label %L16, label %L13, !prof !5  ; -> loop.exit / loop.init
L13:
  store i32 %a1.first.39, ptr %start_s11982
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L14
L14:
  %t80 = load i32, ptr %start_s11982
  ; [sparrow-http-multipart_scanning.adb:13:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t81 = load {ptr, ptr}, ptr %text_s11980
  %a.data = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %start_s11982, !range !7
  %a.last = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first.85 to i64
  %t91 = sext i32 %a1.last.87 to i64
  %index.offset = sub i64 %a.last, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L18, label %L19, !prof !0
L18:
  br label %L8  ; index check failed
L19:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first.85 to i64
  %elt.offset = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; apply Pattern (symbol)
  %t103 = load {ptr, ptr}, ptr %pattern_s11981
  %a.data.104 = extractvalue {ptr, ptr} %t103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t111 = load {ptr, ptr}, ptr %pattern_s11981
  %a.bounds.112 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a.last.115 = sext i32 %a1.first.114 to i64
  %t116 = sext i32 %a1.first.107 to i64
  %t117 = sext i32 %a1.last.109 to i64
  %index.offset.118 = sub i64 %a.last.115, %t116  ; index - first
  %t119 = sub i64 %t117, %t116
  %t120 = add i64 %t119, 1
  %t121 = icmp slt i64 %t120, 1
  %index.room.122 = select i1 %t121, i64 0, i64 %t120  ; the elements
  %index.outside.123 = icmp uge i64 %index.offset.118, %index.room.122
  br i1 %index.outside.123, label %L20, label %L21, !prof !0
L20:
  br label %L8  ; index check failed
L21:
  %t124 = sext i32 %a1.first.114 to i64
  %t125 = sext i32 %a1.first.107 to i64
  %elt.offset.126 = sub nsw i64 %t124, %t125  ; index - A'FIRST
  %a.elt.addr.127 = getelementptr inbounds i8, ptr %a.data.104, i64 %elt.offset.126  ; &A (I)
  %a.elt.128 = load i8, ptr %a.elt.addr.127  ; A (I)
  %t129 = icmp eq i8 %a.elt, %a.elt.128
  %t130 = zext i1 %t129 to i8
  %t131 = icmp ne i8 %t130, 0
  br label %Landthen_check24
Landthen_check24:
  br i1 %t131, label %Landthen_right22, label %Landthen_done23
Landthen_right22:
  ; apply Text (symbol)
  %t132 = load {ptr, ptr}, ptr %text_s11980
  %a.data.133 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = load i32, ptr %start_s11982, !range !7
  %t140 = load i32, ptr %start_s11982, !range !7
  %t142 = load {ptr, ptr}, ptr %pattern_s11981
  %a.bounds.143 = extractvalue {ptr, ptr} %t142, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t148 = sext i32 %a1.first.145 to i64
  %t149 = sext i32 %a1.last.147 to i64
  %t150 = sub i64 %t149, %t148
  %t151 = add i64 %t150, 1
  %t152 = icmp sgt i64 %t148, %t149
  %t153 = select i1 %t152, i64 0, i64 %t151
  %t155 = sext i32 %t140 to i64
  %t156 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t155, i64 %t153)
  %t157 = extractvalue {i64, i1} %t156, 0
  %t158 = extractvalue {i64, i1} %t156, 1
  br i1 %t158, label %L25, label %L26, !prof !0
L25:
  br label %L8  ; arithmetic overflow
L26:
  %t159 = add i32 0, 1
  %t161 = sext i32 %t159 to i64
  %t162 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t157, i64 %t161)
  %t163 = extractvalue {i64, i1} %t162, 0
  %t164 = extractvalue {i64, i1} %t162, 1
  br i1 %t164, label %L27, label %L28, !prof !0
L27:
  br label %L8  ; arithmetic overflow
L28:
  %t165 = trunc i64 %t163 to i32
  %t166 = icmp slt i32 %t139, %a1.first.136
  %t167 = icmp sgt i32 %t139, %a1.last.138
  %t168 = or i1 %t166, %t167
  %t169 = icmp slt i32 %t165, %a1.first.136
  %t170 = or i1 %t168, %t169
  %t171 = icmp sgt i32 %t165, %a1.last.138
  %t172 = or i1 %t170, %t171
  %t173 = icmp sle i32 %t139, %t165
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L29, label %L30, !prof !0
L29:
  br label %L8  ; slice bound outside array
L30:
  %t175 = sub i32 %t139, %a1.first.136
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.133, i32 %t175  ; &A (slice'FIRST)
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t139, ptr %a1.first.addr.178
  %a1.last.addr.179 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t165, ptr %a1.last.addr.179
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t182 = load {ptr, ptr}, ptr %pattern_s11981
  %a.bounds.183 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.184 = getelementptr inbounds i32, ptr %a.bounds.183, i32 0
  %a1.first.185 = load i32, ptr %a1.first.addr.184
  %a1.last.addr.186 = getelementptr inbounds i32, ptr %a.bounds.183, i32 1
  %a1.last.187 = load i32, ptr %a1.last.addr.186
  %t188 = sext i32 %a1.first.185 to i64
  %t189 = sext i32 %a1.last.187 to i64
  %t190 = sub i64 %t189, %t188
  %t191 = add i64 %t190, 1
  %t192 = icmp sgt i64 %t188, %t189
  %t193 = select i1 %t192, i64 0, i64 %t191
  %a.bounds.194 = extractvalue {ptr, ptr} %t182, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t199 = sext i32 %a1.first.196 to i64
  %t200 = sext i32 %a1.last.198 to i64
  %t201 = sub i64 %t200, %t199
  %t202 = add i64 %t201, 1
  %t203 = icmp sgt i64 %t199, %t200
  %t204 = select i1 %t203, i64 0, i64 %t202
  %t205 = icmp eq i64 %t193, %t204
  %a.data.206 = extractvalue {ptr, ptr} %fat, 0
  %a.data.207 = extractvalue {ptr, ptr} %t182, 0
  %t208 = icmp eq i64 %t193, 0
  %t209 = icmp eq i64 %t204, 0
  %t210 = and i1 %t208, %t209
  store i1 %t205, ptr %t211
  br i1 %t205, label %L31, label %L32
L31:
  %t212 = call i32 @memcmp (ptr %a.data.206, ptr %a.data.207, i64 %t193)
  %t213 = icmp eq i32 %t212, 0
  store i1 %t213, ptr %t211
  br label %L32
L32:
  %t214 = load i1, ptr %t211
  %t215 = or i1 %t210, %t214
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br label %Landthen_merge33
Landthen_merge33:
  br label %Landthen_done23
Landthen_done23:
  %t218 = phi i1 [ false, %Landthen_check24 ], [ %t217, %Landthen_merge33 ]
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L34, label %L35  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L34:
  ; [sparrow-http-multipart_scanning.adb:16:13]
  ; RETURN from Find
  %t221 = load i32, ptr %start_s11982, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t221
L35:
  br label %L17
  ; -- END IF
L17:
  br label %L15
L15:
  %Start.at.last = icmp eq i32 %t80, %t77
  br i1 %Start.at.last, label %L16, label %L36  ; -> loop.exit / loop.inc
L36:
  %t223 = add nsw i32 %t80, 1
  store i32 %t223, ptr %start_s11982
  br label %L14
L16:
  ; [sparrow-http-multipart_scanning.adb:19:7]
  ; RETURN from Find
  %t224 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t224
}


; ============================================================
; FUNCTION Lower
  ; [sparrow-http-multipart_scanning.adb:22:4]
; ============================================================
define i8 @sparrow__http__multipart_scanning__lower_s3252237061(i8 %p0) inlinehint {
entry:
  %item_s11984 = alloca i8
  store i8 %p0, ptr %item_s11984
  ; [sparrow-http-multipart_scanning.adb:23:7]
  ; RETURN from Lower
  ; [sparrow-http-multipart_scanning.adb:23:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %item_s11984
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
  br i1 %t15, label %L40, label %L41  ; IF expression condition
L40:
  %t18 = load i8, ptr %item_s11984
  %t19 = zext i8 %t18 to i32
  %t20 = add i32 0, 32
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L42, label %L43, !prof !0
L42:
  br label %L44
L44:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L43:
  %t26 = icmp slt i32 %t23, 0
  br i1 %t26, label %L47, label %L45, !prof !0
L45:
  %t27 = icmp sgt i32 %t23, 255
  br i1 %t27, label %L47, label %L46, !prof !0
L47:
  br label %L44  ; 'VAL
L46:
  %t28 = trunc i32 %t23 to i8
  br label %L48
L48:
  br label %L39
L41:
  %t29 = load i8, ptr %item_s11984
  br label %L49
L49:
  br label %L39
L39:
  %t30 = phi i8 [ %t28, %L48 ], [ %t29, %L49 ]
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L51, label %L50, !prof !1
L50:
  br label %L44  ; bound check
L51:
  ret i8 %t30
}


; ============================================================
; FUNCTION Same_Folded
  ; [sparrow-http-multipart_scanning.adb:26:4]
; ============================================================
define i8 @sparrow__http__multipart_scanning__same_folded_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %text_s11986 = alloca {ptr, ptr}
  %key_s11987 = alloca {ptr, ptr}
  %t35 = alloca i8
  %offset_s12024 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s11986
  store {ptr, ptr} %p1, ptr %key_s11987
  ; [sparrow-http-multipart_scanning.adb:28:7]
  ; RETURN from Same_Folded
  %t6 = load {ptr, ptr}, ptr %text_s11986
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
  %t19 = load {ptr, ptr}, ptr %key_s11987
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
  br label %Landthen_check56
Landthen_check56:
  br i1 %t33, label %Landthen_right54, label %Landthen_done55
Landthen_right54:
  ; [sparrow-http-multipart_scanning.adb:28:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t35
  ; [sparrow-http-multipart_scanning.adb:28:17]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t36 = add i32 0, 0
  %t38 = load {ptr, ptr}, ptr %text_s11986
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
  br i1 %t55, label %L59, label %L60, !prof !0
L59:
  br label %L61
L61:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; arithmetic overflow
  unreachable
L60:
  %t59 = sext i32 -2147483648 to i64
  %t60 = sext i32 2147483647 to i64
  %t61 = icmp sge i64 %t54, %t59
  %t62 = icmp sle i64 %t54, %t60
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L63, label %L62, !prof !1
L62:
  br label %L61  ; bound check
L63:
  %t64 = trunc i64 %t54 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t36, %t64
  br i1 %Offset.range.null, label %L67, label %L64, !prof !5  ; -> loop.exit / loop.init
L64:
  store i32 %t36, ptr %offset_s12024
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L65
L65:
  %t67 = load i32, ptr %offset_s12024
  ; -- the predicate, for this value of the loop parameter
  ; apply Lower (function)
  ; apply Text (symbol)
  %t68 = load {ptr, ptr}, ptr %text_s11986
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t76 = load {ptr, ptr}, ptr %text_s11986
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %t80 = load i32, ptr %offset_s12024
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L68, label %L69, !prof !0
L68:
  br label %L61  ; arithmetic overflow
L69:
  %a.last = sext i32 %t83 to i64
  %t86 = sext i32 %a1.first.72 to i64
  %t87 = sext i32 %a1.last.74 to i64
  %index.offset = sub i64 %a.last, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L70, label %L71, !prof !0
L70:
  br label %L61  ; index check failed
L71:
  %t94 = sext i32 %t83 to i64
  %t95 = sext i32 %a1.first.72 to i64
  %elt.offset = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t101 = zext i8 %a.elt to i32
  %t102 = icmp sge i32 %t101, 0
  %t103 = icmp sle i32 %t101, 255
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L73, label %L72, !prof !1
L72:
  br label %L61  ; bound check
L73:
  %t105 = call i8 @sparrow__http__multipart_scanning__lower_s3252237061(i8 %a.elt)
  ; apply Key (symbol)
  %t106 = load {ptr, ptr}, ptr %key_s11987
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t114 = load {ptr, ptr}, ptr %key_s11987
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t118 = load i32, ptr %offset_s12024
  %t120 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.117, i32 %t118)
  %t121 = extractvalue {i32, i1} %t120, 0
  %t122 = extractvalue {i32, i1} %t120, 1
  br i1 %t122, label %L74, label %L75, !prof !0
L74:
  br label %L61  ; arithmetic overflow
L75:
  %a.last.123 = sext i32 %t121 to i64
  %t124 = sext i32 %a1.first.110 to i64
  %t125 = sext i32 %a1.last.112 to i64
  %index.offset.126 = sub i64 %a.last.123, %t124  ; index - first
  %t127 = sub i64 %t125, %t124
  %t128 = add i64 %t127, 1
  %t129 = icmp slt i64 %t128, 1
  %index.room.130 = select i1 %t129, i64 0, i64 %t128  ; the elements
  %index.outside.131 = icmp uge i64 %index.offset.126, %index.room.130
  br i1 %index.outside.131, label %L76, label %L77, !prof !0
L76:
  br label %L61  ; index check failed
L77:
  %t132 = sext i32 %t121 to i64
  %t133 = sext i32 %a1.first.110 to i64
  %elt.offset.134 = sub nsw i64 %t132, %t133  ; index - A'FIRST
  %a.elt.addr.135 = getelementptr inbounds i8, ptr %a.data.107, i64 %elt.offset.134  ; &A (I)
  %a.elt.136 = load i8, ptr %a.elt.addr.135  ; A (I)
  %t137 = icmp eq i8 %t105, %a.elt.136
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L78, label %L79  ; the predicate decides / the domain goes on
L79:
  br label %L58
L78:
  br label %L66
L66:
  %Offset.at.last = icmp eq i32 %t67, %t64
  br i1 %Offset.at.last, label %L67, label %L80  ; -> loop.exit / loop.inc
L80:
  %t141 = add nsw i32 %t67, 1
  store i32 %t141, ptr %offset_s12024
  br label %L65
L67:
  br label %L57
  ; -- the predicate decided the value before the domain ran out
L58:
  store i8 0, ptr %t35
  br label %L57
L57:
  %t142 = load i8, ptr %t35
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_merge81
Landthen_merge81:
  br label %Landthen_done55
Landthen_done55:
  %t144 = phi i1 [ false, %Landthen_check56 ], [ %t143, %Landthen_merge81 ]
  %t145 = zext i1 %t144 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t145
}


; ============================================================
; FUNCTION Trimmed
  ; [sparrow-http-multipart_scanning.adb:32:4]
; ============================================================
define i64 @sparrow__http__multipart_scanning__trimmed_s2446884453({ptr, ptr} %p0, i32 %p1, i32 %p2) {
entry:
  %text_s11990 = alloca {ptr, ptr}
  %first_s11991 = alloca i32
  %last_s11992 = alloca i32
  %low_s11993 = alloca i32
  %high_s11994 = alloca i32
  %t100 = alloca [8 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %text_s11990
  store i32 %p1, ptr %first_s11991
  store i32 %p2, ptr %last_s11992
  ; [sparrow-http-multipart_scanning.adb:34:7]
  ; VAR Low : i32
  %t5 = load i32, ptr %first_s11991, !range !7
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %low_s11993
  ; [sparrow-http-multipart_scanning.adb:35:7]
  ; VAR High : i32
  %t6 = load i32, ptr %last_s11992, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %high_s11994
  ; [sparrow-http-multipart_scanning.adb:37:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L84
  ; -- loop header (L84)
L84:
  ; -- WHILE condition
  %t8 = load i32, ptr %low_s11993, !range !7
  %t9 = load i32, ptr %high_s11994, !range !8
  %t10 = icmp sle i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br label %Landthen_check89
Landthen_check89:
  br i1 %t12, label %Landthen_right87, label %Landthen_done88
Landthen_right87:
  ; apply Text (symbol)
  %t13 = load {ptr, ptr}, ptr %text_s11990
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = load i32, ptr %low_s11993, !range !7
  %a.last = sext i32 %t20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L90, label %L91, !prof !0
L90:
  br label %L92
L92:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; index check failed
  unreachable
L91:
  %t31 = sext i32 %t20 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t36 = add i8 0, 32
  %t37 = icmp eq i8 %a.elt, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge93
Landthen_merge93:
  br label %Landthen_done88
Landthen_done88:
  %t40 = phi i1 [ false, %Landthen_check89 ], [ %t39, %Landthen_merge93 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L85, label %L86  ; WHILE cond -> body/exit
  ; -- loop body (L85)
L85:
  ; [sparrow-http-multipart_scanning.adb:38:10]
  ; ASSIGN Low :=
  %t43 = load i32, ptr %low_s11993, !range !7
  %t44 = add i32 0, 1
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L94, label %L95, !prof !0
L94:
  br label %L92  ; arithmetic overflow
L95:
  %t52 = icmp sge i32 %t47, 1
  %t53 = icmp sle i32 %t47, 2147483647
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L97, label %L96, !prof !1
L96:
  br label %L92  ; bound check
L97:
  store i32 %t47, ptr %low_s11993  ; assignment
  ; -- back to loop header
  br label %L84
  ; -- END LOOP (L86)
L86:
  ; [sparrow-http-multipart_scanning.adb:40:7]
  ; LOOP (anonymous)
  %iteration.mark.55 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L98
  ; -- loop header (L98)
L98:
  ; -- WHILE condition
  %t56 = load i32, ptr %high_s11994, !range !8
  %t57 = load i32, ptr %low_s11993, !range !7
  %t58 = icmp sge i32 %t56, %t57
  %t59 = zext i1 %t58 to i8
  %t60 = icmp ne i8 %t59, 0
  br label %Landthen_check103
Landthen_check103:
  br i1 %t60, label %Landthen_right101, label %Landthen_done102
Landthen_right101:
  ; apply Text (symbol)
  %t61 = load {ptr, ptr}, ptr %text_s11990
  %a.data.62 = extractvalue {ptr, ptr} %t61, 0
  %a.bounds.63 = extractvalue {ptr, ptr} %t61, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %a1.last.addr.66 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.67 = load i32, ptr %a1.last.addr.66
  %t68 = load i32, ptr %high_s11994, !range !8
  %a.last.69 = sext i32 %t68 to i64
  %t70 = sext i32 %a1.first.65 to i64
  %t71 = sext i32 %a1.last.67 to i64
  %index.offset.72 = sub i64 %a.last.69, %t70  ; index - first
  %t73 = sub i64 %t71, %t70
  %t74 = add i64 %t73, 1
  %t75 = icmp slt i64 %t74, 1
  %index.room.76 = select i1 %t75, i64 0, i64 %t74  ; the elements
  %index.outside.77 = icmp uge i64 %index.offset.72, %index.room.76
  br i1 %index.outside.77, label %L104, label %L105, !prof !0
L104:
  br label %L92  ; index check failed
L105:
  %t78 = sext i32 %t68 to i64
  %t79 = sext i32 %a1.first.65 to i64
  %elt.offset.80 = sub nsw i64 %t78, %t79  ; index - A'FIRST
  %a.elt.addr.81 = getelementptr inbounds i8, ptr %a.data.62, i64 %elt.offset.80  ; &A (I)
  %a.elt.82 = load i8, ptr %a.elt.addr.81  ; A (I)
  %t83 = add i8 0, 32
  %t84 = icmp eq i8 %a.elt.82, %t83
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge106
Landthen_merge106:
  br label %Landthen_done102
Landthen_done102:
  %t87 = phi i1 [ false, %Landthen_check103 ], [ %t86, %Landthen_merge106 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L99, label %L100  ; WHILE cond -> body/exit
  ; -- loop body (L99)
L99:
  ; [sparrow-http-multipart_scanning.adb:41:10]
  ; ASSIGN High :=
  %t90 = load i32, ptr %high_s11994, !range !8
  %t91 = add i32 0, 1
  %t93 = sub nsw i32 %t90, %t91  ; wrapping here is erroneous or impossible
  %t97 = icmp sge i32 %t93, 0
  %t98 = icmp sle i32 %t93, 2147483647
  %t99 = and i1 %t97, %t98
  br i1 %t99, label %L108, label %L107, !prof !1
L107:
  br label %L92  ; bound check
L108:
  store i32 %t93, ptr %high_s11994  ; assignment
  ; -- back to loop header
  br label %L98
  ; -- END LOOP (L100)
L100:
  ; [sparrow-http-multipart_scanning.adb:43:7]
  ; RETURN from Trimmed
  %t101 = getelementptr i8, ptr %t100, i64 0  ; field
  %t102 = load i32, ptr %low_s11993, !range !7
  store i32 %t102, ptr %t101
  %t103 = getelementptr i8, ptr %t100, i64 4  ; field
  %t104 = load i32, ptr %high_s11994, !range !8
  store i32 %t104, ptr %t103
  %t105 = load i64, ptr %t100, align 1  ; the result travels in registers
  ret i64 %t105
}


; ============================================================
; FUNCTION Parameter
  ; [sparrow-http-multipart_scanning.adb:46:4]
; ============================================================
define i64 @sparrow__http__multipart_scanning__parameter_s3594794341({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %value_s11995 = alloca {ptr, ptr}
  %key_s11996 = alloca {ptr, ptr}
  %position_s11997 = alloca i32
  %semicolon_s11998 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %first_s11999 = alloca i32
  %equals_s12000 = alloca i32
  %a.bounds.slot.167 = alloca [2 x i32]  ; bounds for 1 dims
  %name_s12001 = alloca [8 x i8], align 8  ; record type
  %t190 = alloca i64, align 8  ; the result came back as a value
  %a.bounds.slot.216 = alloca [2 x i32]  ; bounds for 1 dims
  %closing_s12002 = alloca i32
  %a.bounds.slot.296 = alloca [2 x i32]  ; bounds for 1 dims
  %t311 = alloca [8 x i8]  ; record aggregate
  %next_s12003 = alloca i32
  %a.bounds.slot.360 = alloca [2 x i32]  ; bounds for 1 dims
  %t402 = alloca i64, align 8  ; the result came back as a value
  store {ptr, ptr} %p0, ptr %value_s11995
  store {ptr, ptr} %p1, ptr %key_s11996
  ; [sparrow-http-multipart_scanning.adb:47:7]
  ; VAR Position : i32
  ; [sparrow-http-multipart_scanning.adb:49:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %value_s11995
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
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br i1 %t22, label %L112, label %L113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L112:
  ; [sparrow-http-multipart_scanning.adb:50:10]
  ; RETURN from Parameter
  %t24 = load i64, ptr @sparrow__encoding__empty, align 1  ; the result travels in registers
  ret i64 %t24
L113:
  br label %L111
  ; -- END IF
L111:
  ; [sparrow-http-multipart_scanning.adb:52:7]
  ; ASSIGN Position :=
  %t26 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.27 = extractvalue {ptr, ptr} %t26, 1
  %a1.first.addr.28 = getelementptr inbounds i32, ptr %a.bounds.27, i32 0
  %a1.first.29 = load i32, ptr %a1.first.addr.28
  store i32 %a1.first.29, ptr %position_s11997  ; assignment
  ; [sparrow-http-multipart_scanning.adb:53:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L114
  ; -- loop header (L114)
L114:
  ; -- WHILE condition
  %t32 = load i32, ptr %position_s11997, !range !7
  %t34 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.35 = extractvalue {ptr, ptr} %t34, 1
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.35, i32 1
  %a1.last.37 = load i32, ptr %a1.last.addr.36
  %t38 = icmp sle i32 %t32, %a1.last.37
  %t39 = zext i1 %t38 to i8
  %t40 = icmp ne i8 %t39, 0
  br i1 %t40, label %L115, label %L116  ; WHILE cond -> body/exit
  ; -- loop body (L115)
L115:
  ; [sparrow-http-multipart_scanning.adb:54:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-multipart_scanning.adb:55:13]
  ; CONST Semicolon : i32
  ; apply Find (function)
  ; apply Value (symbol)
  %t41 = load {ptr, ptr}, ptr %value_s11995
  %a.data = extractvalue {ptr, ptr} %t41, 0
  %a.bounds.43 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = load i32, ptr %position_s11997, !range !7
  %t50 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.last.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 1
  %a1.last.53 = load i32, ptr %a1.last.addr.52
  %t54 = icmp slt i32 %t48, %a1.first.45
  %t55 = icmp sgt i32 %t48, %a1.last.47
  %t56 = or i1 %t54, %t55
  %t57 = icmp slt i32 %a1.last.53, %a1.first.45
  %t58 = or i1 %t56, %t57
  %t59 = icmp sgt i32 %a1.last.53, %a1.last.47
  %t60 = or i1 %t58, %t59
  %t61 = icmp sle i32 %t48, %a1.last.53
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L117, label %L118, !prof !0
L117:
  br label %L119
L119:
  %t63 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t63)  ; slice bound outside array
  unreachable
L118:
  %t64 = sub i32 %t48, %a1.first.45
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t64  ; &A (slice'FIRST)
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t48, ptr %a1.first.addr.67
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.53, ptr %a1.last.addr.68
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t71 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.72 = insertvalue {ptr, ptr} undef, ptr %t71, 0
  %fat.73 = insertvalue {ptr, ptr} %fat.data.72, ptr @.bnd1, 1
  %t74 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat, {ptr, ptr} %fat.73)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t74, ptr %semicolon_s11998
  ; [sparrow-http-multipart_scanning.adb:56:13]
  ; VAR First : i32
  ; [sparrow-http-multipart_scanning.adb:57:13]
  ; VAR Equals : i32
  ; [sparrow-http-multipart_scanning.adb:59:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t75 = load i32, ptr %semicolon_s11998, !range !8
  %t76 = add i32 0, 0
  %t77 = icmp eq i32 %t75, %t76
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L121, label %L120
L121:
  br label %L116
L120:
  ; [sparrow-http-multipart_scanning.adb:60:13]
  ; ASSIGN First :=
  %t80 = load i32, ptr %semicolon_s11998, !range !8
  %t81 = add i32 0, 1
  %t83 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t80, i32 %t81)
  %t84 = extractvalue {i32, i1} %t83, 0
  %t85 = extractvalue {i32, i1} %t83, 1
  br i1 %t85, label %L122, label %L123, !prof !0
L122:
  br label %L119  ; arithmetic overflow
L123:
  %t89 = icmp sge i32 %t84, 1
  %t90 = icmp sle i32 %t84, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L125, label %L124, !prof !1
L124:
  br label %L119  ; bound check
L125:
  store i32 %t84, ptr %first_s11999  ; assignment
  ; [sparrow-http-multipart_scanning.adb:61:13]
  ; LOOP (anonymous)
  %iteration.mark.92 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L126
  ; -- loop header (L126)
L126:
  ; -- WHILE condition
  %t93 = load i32, ptr %first_s11999, !range !7
  %t95 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.96 = extractvalue {ptr, ptr} %t95, 1
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = icmp sle i32 %t93, %a1.last.98
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_check131
Landthen_check131:
  br i1 %t101, label %Landthen_right129, label %Landthen_done130
Landthen_right129:
  ; apply Value (symbol)
  %t102 = load {ptr, ptr}, ptr %value_s11995
  %a.data.103 = extractvalue {ptr, ptr} %t102, 0
  %a.bounds.104 = extractvalue {ptr, ptr} %t102, 1
  %a1.first.addr.105 = getelementptr inbounds i32, ptr %a.bounds.104, i32 0
  %a1.first.106 = load i32, ptr %a1.first.addr.105
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.104, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  %t109 = load i32, ptr %first_s11999, !range !7
  %a.last = sext i32 %t109 to i64
  %t111 = sext i32 %a1.first.106 to i64
  %t112 = sext i32 %a1.last.108 to i64
  %index.offset = sub i64 %a.last, %t111  ; index - first
  %t114 = sub i64 %t112, %t111
  %t115 = add i64 %t114, 1
  %t116 = icmp slt i64 %t115, 1
  %index.room = select i1 %t116, i64 0, i64 %t115  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L132, label %L133, !prof !0
L132:
  br label %L119  ; index check failed
L133:
  %t119 = sext i32 %t109 to i64
  %t120 = sext i32 %a1.first.106 to i64
  %elt.offset = sub nsw i64 %t119, %t120  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.103, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t124 = add i8 0, 32
  %t125 = icmp eq i8 %a.elt, %t124
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br label %Landthen_merge134
Landthen_merge134:
  br label %Landthen_done130
Landthen_done130:
  %t128 = phi i1 [ false, %Landthen_check131 ], [ %t127, %Landthen_merge134 ]
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L127, label %L128  ; WHILE cond -> body/exit
  ; -- loop body (L127)
L127:
  ; [sparrow-http-multipart_scanning.adb:62:16]
  ; ASSIGN First :=
  %t131 = load i32, ptr %first_s11999, !range !7
  %t132 = add i32 0, 1
  %t134 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t131, i32 %t132)
  %t135 = extractvalue {i32, i1} %t134, 0
  %t136 = extractvalue {i32, i1} %t134, 1
  br i1 %t136, label %L135, label %L136, !prof !0
L135:
  br label %L119  ; arithmetic overflow
L136:
  %t140 = icmp sge i32 %t135, 1
  %t141 = icmp sle i32 %t135, 2147483647
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L138, label %L137, !prof !1
L137:
  br label %L119  ; bound check
L138:
  store i32 %t135, ptr %first_s11999  ; assignment
  ; -- back to loop header
  br label %L126
  ; -- END LOOP (L128)
L128:
  ; [sparrow-http-multipart_scanning.adb:64:13]
  ; ASSIGN Equals :=
  ; apply Find (function)
  ; apply Value (symbol)
  %t143 = load {ptr, ptr}, ptr %value_s11995
  %a.data.144 = extractvalue {ptr, ptr} %t143, 0
  %a.bounds.145 = extractvalue {ptr, ptr} %t143, 1
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.145, i32 0
  %a1.first.147 = load i32, ptr %a1.first.addr.146
  %a1.last.addr.148 = getelementptr inbounds i32, ptr %a.bounds.145, i32 1
  %a1.last.149 = load i32, ptr %a1.last.addr.148
  %t150 = load i32, ptr %first_s11999, !range !7
  %t152 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp slt i32 %t150, %a1.first.147
  %t157 = icmp sgt i32 %t150, %a1.last.149
  %t158 = or i1 %t156, %t157
  %t159 = icmp slt i32 %a1.last.155, %a1.first.147
  %t160 = or i1 %t158, %t159
  %t161 = icmp sgt i32 %a1.last.155, %a1.last.149
  %t162 = or i1 %t160, %t161
  %t163 = icmp sle i32 %t150, %a1.last.155
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L139, label %L140, !prof !0
L139:
  br label %L119  ; slice bound outside array
L140:
  %t165 = sub i32 %t150, %a1.first.147
  %slice.data.166 = getelementptr inbounds [1 x i8], ptr %a.data.144, i32 %t165  ; &A (slice'FIRST)
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.slot.167, i32 0
  store i32 %t150, ptr %a1.first.addr.168
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.slot.167, i32 1
  store i32 %a1.last.155, ptr %a1.last.addr.169
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %slice.data.166, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr %a.bounds.slot.167, 1
  %t172 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %t172, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr @.bnd2, 1
  %t175 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.171, {ptr, ptr} %fat.174)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t175, ptr %equals_s12000  ; assignment
  ; [sparrow-http-multipart_scanning.adb:65:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t177 = load i32, ptr %equals_s12000, !range !8
  %t178 = add i32 0, 0
  %t179 = icmp eq i32 %t177, %t178
  %t180 = zext i1 %t179 to i8
  %t181 = icmp ne i8 %t180, 0
  br i1 %t181, label %L142, label %L141
L142:
  br label %L116
L141:
  ; [sparrow-http-multipart_scanning.adb:66:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-multipart_scanning.adb:67:16]
  ; CONST Name : ptr
  ; apply Trimmed (function)
  %t183 = load {ptr, ptr}, ptr %value_s11995
  %t184 = load i32, ptr %first_s11999, !range !7
  %t185 = load i32, ptr %equals_s12000, !range !8
  %t186 = add i32 0, 1
  %t188 = sub nsw i32 %t185, %t186  ; wrapping here is erroneous or impossible
  %t189 = call i64 @sparrow__http__multipart_scanning__trimmed_s2446884453({ptr, ptr} %t183, i32 %t184, i32 %t188)
  store i64 %t189, ptr %t190, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %name_s12001, ptr %t190, i64 8, i1 false)
  ; [sparrow-http-multipart_scanning.adb:69:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Folded (function)
  ; apply Value (symbol)
  %t192 = load {ptr, ptr}, ptr %value_s11995
  %a.data.193 = extractvalue {ptr, ptr} %t192, 0
  %a.bounds.194 = extractvalue {ptr, ptr} %t192, 1
  %a1.first.addr.195 = getelementptr inbounds i32, ptr %a.bounds.194, i32 0
  %a1.first.196 = load i32, ptr %a1.first.addr.195
  %a1.last.addr.197 = getelementptr inbounds i32, ptr %a.bounds.194, i32 1
  %a1.last.198 = load i32, ptr %a1.last.addr.197
  %t200 = getelementptr i8, ptr %name_s12001, i64 0  ; field
  %t201 = load i32, ptr %t200  ; .First
  %t203 = getelementptr i8, ptr %name_s12001, i64 4  ; field
  %t204 = load i32, ptr %t203  ; .Last
  %t205 = icmp slt i32 %t201, %a1.first.196
  %t206 = icmp sgt i32 %t201, %a1.last.198
  %t207 = or i1 %t205, %t206
  %t208 = icmp slt i32 %t204, %a1.first.196
  %t209 = or i1 %t207, %t208
  %t210 = icmp sgt i32 %t204, %a1.last.198
  %t211 = or i1 %t209, %t210
  %t212 = icmp sle i32 %t201, %t204
  %t213 = and i1 %t211, %t212
  br i1 %t213, label %L144, label %L145, !prof !0
L144:
  br label %L119  ; slice bound outside array
L145:
  %t214 = sub i32 %t201, %a1.first.196
  %slice.data.215 = getelementptr inbounds [1 x i8], ptr %a.data.193, i32 %t214  ; &A (slice'FIRST)
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 0
  store i32 %t201, ptr %a1.first.addr.217
  %a1.last.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.216, i32 1
  store i32 %t204, ptr %a1.last.addr.218
  %fat.data.219 = insertvalue {ptr, ptr} undef, ptr %slice.data.215, 0
  %fat.220 = insertvalue {ptr, ptr} %fat.data.219, ptr %a.bounds.slot.216, 1
  %t221 = load {ptr, ptr}, ptr %key_s11996
  %t222 = call i8 @sparrow__http__multipart_scanning__same_folded_s3429916118({ptr, ptr} %fat.220, {ptr, ptr} %t221)
  %t223 = icmp ne i8 %t222, 0
  br i1 %t223, label %L146, label %L147  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L146:
  ; [sparrow-http-multipart_scanning.adb:70:19]
  ; IF statement
  ; -- evaluate condition
  %t224 = load i32, ptr %equals_s12000, !range !8
  %t226 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.227 = extractvalue {ptr, ptr} %t226, 1
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %t230 = icmp slt i32 %t224, %a1.last.229
  %t231 = zext i1 %t230 to i8
  %t232 = icmp ne i8 %t231, 0
  br label %Landthen_check151
Landthen_check151:
  br i1 %t232, label %Landthen_right149, label %Landthen_done150
Landthen_right149:
  ; apply Value (symbol)
  %t233 = load {ptr, ptr}, ptr %value_s11995
  %a.data.234 = extractvalue {ptr, ptr} %t233, 0
  %a.bounds.235 = extractvalue {ptr, ptr} %t233, 1
  %a1.first.addr.236 = getelementptr inbounds i32, ptr %a.bounds.235, i32 0
  %a1.first.237 = load i32, ptr %a1.first.addr.236
  %a1.last.addr.238 = getelementptr inbounds i32, ptr %a.bounds.235, i32 1
  %a1.last.239 = load i32, ptr %a1.last.addr.238
  %t240 = load i32, ptr %equals_s12000, !range !8
  %t241 = add i32 0, 1
  %t243 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t240, i32 %t241)
  %t244 = extractvalue {i32, i1} %t243, 0
  %t245 = extractvalue {i32, i1} %t243, 1
  br i1 %t245, label %L152, label %L153, !prof !0
L152:
  br label %L119  ; arithmetic overflow
L153:
  %a.last.246 = sext i32 %t244 to i64
  %t247 = sext i32 %a1.first.237 to i64
  %t248 = sext i32 %a1.last.239 to i64
  %index.offset.249 = sub i64 %a.last.246, %t247  ; index - first
  %t250 = sub i64 %t248, %t247
  %t251 = add i64 %t250, 1
  %t252 = icmp slt i64 %t251, 1
  %index.room.253 = select i1 %t252, i64 0, i64 %t251  ; the elements
  %index.outside.254 = icmp uge i64 %index.offset.249, %index.room.253
  br i1 %index.outside.254, label %L154, label %L155, !prof !0
L154:
  br label %L119  ; index check failed
L155:
  %t255 = sext i32 %t244 to i64
  %t256 = sext i32 %a1.first.237 to i64
  %elt.offset.257 = sub nsw i64 %t255, %t256  ; index - A'FIRST
  %a.elt.addr.258 = getelementptr inbounds i8, ptr %a.data.234, i64 %elt.offset.257  ; &A (I)
  %a.elt.259 = load i8, ptr %a.elt.addr.258  ; A (I)
  %t260 = add i8 0, 34
  %t261 = icmp eq i8 %a.elt.259, %t260
  %t262 = zext i1 %t261 to i8
  %t263 = icmp ne i8 %t262, 0
  br label %Landthen_merge156
Landthen_merge156:
  br label %Landthen_done150
Landthen_done150:
  %t264 = phi i1 [ false, %Landthen_check151 ], [ %t263, %Landthen_merge156 ]
  %t265 = zext i1 %t264 to i8
  %t266 = icmp ne i8 %t265, 0
  br i1 %t266, label %L157, label %L158  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L157:
  ; [sparrow-http-multipart_scanning.adb:71:22]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-multipart_scanning.adb:72:25]
  ; CONST Closing : i32
  ; apply Find (function)
  ; apply Value (symbol)
  %t267 = load {ptr, ptr}, ptr %value_s11995
  %a.data.268 = extractvalue {ptr, ptr} %t267, 0
  %a.bounds.269 = extractvalue {ptr, ptr} %t267, 1
  %a1.first.addr.270 = getelementptr inbounds i32, ptr %a.bounds.269, i32 0
  %a1.first.271 = load i32, ptr %a1.first.addr.270
  %a1.last.addr.272 = getelementptr inbounds i32, ptr %a.bounds.269, i32 1
  %a1.last.273 = load i32, ptr %a1.last.addr.272
  %t274 = load i32, ptr %equals_s12000, !range !8
  %t275 = add i32 0, 2
  %t277 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t274, i32 %t275)
  %t278 = extractvalue {i32, i1} %t277, 0
  %t279 = extractvalue {i32, i1} %t277, 1
  br i1 %t279, label %L159, label %L160, !prof !0
L159:
  br label %L119  ; arithmetic overflow
L160:
  %t281 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.282 = extractvalue {ptr, ptr} %t281, 1
  %a1.last.addr.283 = getelementptr inbounds i32, ptr %a.bounds.282, i32 1
  %a1.last.284 = load i32, ptr %a1.last.addr.283
  %t285 = icmp slt i32 %t278, %a1.first.271
  %t286 = icmp sgt i32 %t278, %a1.last.273
  %t287 = or i1 %t285, %t286
  %t288 = icmp slt i32 %a1.last.284, %a1.first.271
  %t289 = or i1 %t287, %t288
  %t290 = icmp sgt i32 %a1.last.284, %a1.last.273
  %t291 = or i1 %t289, %t290
  %t292 = icmp sle i32 %t278, %a1.last.284
  %t293 = and i1 %t291, %t292
  br i1 %t293, label %L161, label %L162, !prof !0
L161:
  br label %L119  ; slice bound outside array
L162:
  %t294 = sub i32 %t278, %a1.first.271
  %slice.data.295 = getelementptr inbounds [1 x i8], ptr %a.data.268, i32 %t294  ; &A (slice'FIRST)
  %a1.first.addr.297 = getelementptr inbounds i32, ptr %a.bounds.slot.296, i32 0
  store i32 %t278, ptr %a1.first.addr.297
  %a1.last.addr.298 = getelementptr inbounds i32, ptr %a.bounds.slot.296, i32 1
  store i32 %a1.last.284, ptr %a1.last.addr.298
  %fat.data.299 = insertvalue {ptr, ptr} undef, ptr %slice.data.295, 0
  %fat.300 = insertvalue {ptr, ptr} %fat.data.299, ptr %a.bounds.slot.296, 1
  %t301 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.302 = insertvalue {ptr, ptr} undef, ptr %t301, 0
  %fat.303 = insertvalue {ptr, ptr} %fat.data.302, ptr @.bnd3, 1
  %t304 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.300, {ptr, ptr} %fat.303)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t304, ptr %closing_s12002
  ; [sparrow-http-multipart_scanning.adb:74:25]
  ; RETURN from Parameter
  ; [sparrow-http-multipart_scanning.adb:74:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t305 = load i32, ptr %closing_s12002, !range !8
  %t306 = add i32 0, 0
  %t307 = icmp eq i32 %t305, %t306
  %t308 = zext i1 %t307 to i8
  %t309 = icmp ne i8 %t308, 0
  br i1 %t309, label %L164, label %L165  ; IF expression condition
L164:
  br label %L166
L166:
  br label %L163
L165:
  %t312 = getelementptr i8, ptr %t311, i64 0  ; field
  %t313 = load i32, ptr %equals_s12000, !range !8
  %t314 = add i32 0, 2
  %t316 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t313, i32 %t314)
  %t317 = extractvalue {i32, i1} %t316, 0
  %t318 = extractvalue {i32, i1} %t316, 1
  br i1 %t318, label %L167, label %L168, !prof !0
L167:
  br label %L119  ; arithmetic overflow
L168:
  %t321 = icmp sge i32 %t317, 1
  %t322 = icmp sle i32 %t317, 2147483647
  %t323 = and i1 %t321, %t322
  br i1 %t323, label %L170, label %L169, !prof !1
L169:
  br label %L119  ; bound check
L170:
  store i32 %t317, ptr %t312
  %t324 = getelementptr i8, ptr %t311, i64 4  ; field
  %t325 = load i32, ptr %closing_s12002, !range !8
  %t326 = add i32 0, 1
  %t328 = sub nsw i32 %t325, %t326  ; wrapping here is erroneous or impossible
  store i32 %t328, ptr %t324
  br label %L171
L171:
  br label %L163
L163:
  %t329 = phi ptr [ @sparrow__encoding__empty, %L166 ], [ %t311, %L171 ]
  %t330 = load i64, ptr %t329, align 1  ; the result travels in registers
  ret i64 %t330
L158:
  ; -- ELSE branch
  ; [sparrow-http-multipart_scanning.adb:77:22]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-multipart_scanning.adb:78:25]
  ; CONST Next : i32
  ; apply Find (function)
  ; apply Value (symbol)
  %t331 = load {ptr, ptr}, ptr %value_s11995
  %a.data.332 = extractvalue {ptr, ptr} %t331, 0
  %a.bounds.333 = extractvalue {ptr, ptr} %t331, 1
  %a1.first.addr.334 = getelementptr inbounds i32, ptr %a.bounds.333, i32 0
  %a1.first.335 = load i32, ptr %a1.first.addr.334
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.333, i32 1
  %a1.last.337 = load i32, ptr %a1.last.addr.336
  %t338 = load i32, ptr %equals_s12000, !range !8
  %t339 = add i32 0, 1
  %t341 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t338, i32 %t339)
  %t342 = extractvalue {i32, i1} %t341, 0
  %t343 = extractvalue {i32, i1} %t341, 1
  br i1 %t343, label %L172, label %L173, !prof !0
L172:
  br label %L119  ; arithmetic overflow
L173:
  %t345 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.346 = extractvalue {ptr, ptr} %t345, 1
  %a1.last.addr.347 = getelementptr inbounds i32, ptr %a.bounds.346, i32 1
  %a1.last.348 = load i32, ptr %a1.last.addr.347
  %t349 = icmp slt i32 %t342, %a1.first.335
  %t350 = icmp sgt i32 %t342, %a1.last.337
  %t351 = or i1 %t349, %t350
  %t352 = icmp slt i32 %a1.last.348, %a1.first.335
  %t353 = or i1 %t351, %t352
  %t354 = icmp sgt i32 %a1.last.348, %a1.last.337
  %t355 = or i1 %t353, %t354
  %t356 = icmp sle i32 %t342, %a1.last.348
  %t357 = and i1 %t355, %t356
  br i1 %t357, label %L174, label %L175, !prof !0
L174:
  br label %L119  ; slice bound outside array
L175:
  %t358 = sub i32 %t342, %a1.first.335
  %slice.data.359 = getelementptr inbounds [1 x i8], ptr %a.data.332, i32 %t358  ; &A (slice'FIRST)
  %a1.first.addr.361 = getelementptr inbounds i32, ptr %a.bounds.slot.360, i32 0
  store i32 %t342, ptr %a1.first.addr.361
  %a1.last.addr.362 = getelementptr inbounds i32, ptr %a.bounds.slot.360, i32 1
  store i32 %a1.last.348, ptr %a1.last.addr.362
  %fat.data.363 = insertvalue {ptr, ptr} undef, ptr %slice.data.359, 0
  %fat.364 = insertvalue {ptr, ptr} %fat.data.363, ptr %a.bounds.slot.360, 1
  %t365 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.366 = insertvalue {ptr, ptr} undef, ptr %t365, 0
  %fat.367 = insertvalue {ptr, ptr} %fat.data.366, ptr @.bnd4, 1
  %t368 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.364, {ptr, ptr} %fat.367)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t368, ptr %next_s12003
  ; [sparrow-http-multipart_scanning.adb:80:25]
  ; RETURN from Parameter
  ; apply Trimmed (function)
  %t369 = load {ptr, ptr}, ptr %value_s11995
  %t370 = load i32, ptr %equals_s12000, !range !8
  %t371 = add i32 0, 1
  %t373 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t370, i32 %t371)
  %t374 = extractvalue {i32, i1} %t373, 0
  %t375 = extractvalue {i32, i1} %t373, 1
  br i1 %t375, label %L176, label %L177, !prof !0
L176:
  br label %L119  ; arithmetic overflow
L177:
  %t378 = icmp sge i32 %t374, 1
  %t379 = icmp sle i32 %t374, 2147483647
  %t380 = and i1 %t378, %t379
  br i1 %t380, label %L179, label %L178, !prof !1
L178:
  br label %L119  ; bound check
L179:
  ; [sparrow-http-multipart_scanning.adb:80:61]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t381 = load i32, ptr %next_s12003, !range !8
  %t382 = add i32 0, 0
  %t383 = icmp eq i32 %t381, %t382
  %t384 = zext i1 %t383 to i8
  %t385 = icmp ne i8 %t384, 0
  br i1 %t385, label %L181, label %L182  ; IF expression condition
L181:
  %t387 = load {ptr, ptr}, ptr %value_s11995
  %a.bounds.388 = extractvalue {ptr, ptr} %t387, 1
  %a1.last.addr.389 = getelementptr inbounds i32, ptr %a.bounds.388, i32 1
  %a1.last.390 = load i32, ptr %a1.last.addr.389
  br label %L183
L183:
  br label %L180
L182:
  %t391 = load i32, ptr %next_s12003, !range !8
  %t392 = add i32 0, 1
  %t394 = sub nsw i32 %t391, %t392  ; wrapping here is erroneous or impossible
  br label %L184
L184:
  br label %L180
L180:
  %t395 = phi i32 [ %a1.last.390, %L183 ], [ %t394, %L184 ]
  %t398 = icmp sge i32 %t395, 0
  %t399 = icmp sle i32 %t395, 2147483647
  %t400 = and i1 %t398, %t399
  br i1 %t400, label %L186, label %L185, !prof !1
L185:
  br label %L119  ; bound check
L186:
  %t401 = call i64 @sparrow__http__multipart_scanning__trimmed_s2446884453({ptr, ptr} %t369, i32 %t374, i32 %t395)
  store i64 %t401, ptr %t402, align 8
  %t403 = load i64, ptr %t402, align 1  ; the result travels in registers
  ret i64 %t403
  ; -- END IF
L148:
  br label %L143
L147:
  br label %L143
  ; -- END IF
L143:
  ; [sparrow-http-multipart_scanning.adb:85:13]
  ; ASSIGN Position :=
  %t404 = load i32, ptr %equals_s12000, !range !8
  %t405 = add i32 0, 1
  %t407 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t404, i32 %t405)
  %t408 = extractvalue {i32, i1} %t407, 0
  %t409 = extractvalue {i32, i1} %t407, 1
  br i1 %t409, label %L187, label %L188, !prof !0
L187:
  br label %L119  ; arithmetic overflow
L188:
  %t413 = icmp sge i32 %t408, 1
  %t414 = icmp sle i32 %t408, 2147483647
  %t415 = and i1 %t413, %t414
  br i1 %t415, label %L190, label %L189, !prof !1
L189:
  br label %L119  ; bound check
L190:
  store i32 %t408, ptr %position_s11997  ; assignment
  ; -- back to loop header
  br label %L114
  ; -- END LOOP (L116)
L116:
  ; [sparrow-http-multipart_scanning.adb:88:7]
  ; RETURN from Parameter
  %t417 = load i64, ptr @sparrow__encoding__empty, align 1  ; the result travels in registers
  ret i64 %t417
}


; ============================================================
; FUNCTION Base_Name
  ; [sparrow-http-multipart_scanning.adb:92:4]
; ============================================================
define i64 @sparrow__http__multipart_scanning__base_name_s4272250883({ptr, ptr} %p0, ptr nonnull readonly nocapture dereferenceable(8) %p1) {
entry:
  %text_s12005 = alloca {ptr, ptr}
  %index_s12007 = alloca i32  ; loop parameter
  %t37 = alloca i1  ; membership choices
  %t53 = alloca [8 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %text_s12005
  %item_s12006 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-http-multipart_scanning.adb:95:7]
  ; FOR Index IN REVERSE ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t6 = getelementptr i8, ptr %item_s12006, i64 0  ; field
  %t7 = load i32, ptr %t6  ; .First
  %t9 = getelementptr i8, ptr %item_s12006, i64 4  ; field
  %t10 = load i32, ptr %t9  ; .Last
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t7, %t10
  br i1 %Index.range.null, label %L196, label %L193, !prof !5  ; -> loop.exit / loop.init
L193:
  store i32 %t10, ptr %index_s12007
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L194
L194:
  %t13 = load i32, ptr %index_s12007
  ; [sparrow-http-multipart_scanning.adb:96:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t14 = load {ptr, ptr}, ptr %text_s12005
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = load i32, ptr %index_s12007, !range !7
  %a.last = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t23  ; index - first
  %t26 = sub i64 %t24, %t23
  %t27 = add i64 %t26, 1
  %t28 = icmp slt i64 %t27, 1
  %index.room = select i1 %t28, i64 0, i64 %t27  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L198, label %L199, !prof !0
L198:
  br label %L200
L200:
  %t31 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t31)  ; index check failed
  unreachable
L199:
  %t32 = sext i32 %t21 to i64
  %t33 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t32, %t33  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t37
  %t38 = add i8 0, 47
  %t39 = icmp eq i8 %a.elt, %t38
  %t40 = xor i1 %t39, 1
  %t41 = load i1, ptr %t37
  %t42 = and i1 %t41, %t40
  store i1 %t42, ptr %t37
  %t43 = load i1, ptr %t37
  br i1 %t43, label %L202, label %L201  ; try the next choice while none has matched
L202:
  %t44 = add i8 0, 92
  %t45 = icmp eq i8 %a.elt, %t44
  %t46 = xor i1 %t45, 1
  %t47 = load i1, ptr %t37
  %t48 = and i1 %t47, %t46
  store i1 %t48, ptr %t37
  br label %L201
L201:
  %t49 = load i1, ptr %t37
  %t50 = xor i1 %t49, 1
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L203, label %L204  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L203:
  ; [sparrow-http-multipart_scanning.adb:97:13]
  ; RETURN from Base_Name
  %t54 = getelementptr i8, ptr %t53, i64 0  ; field
  %t55 = load i32, ptr %index_s12007, !range !7
  %t56 = add i32 0, 1
  %t58 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t55, i32 %t56)
  %t59 = extractvalue {i32, i1} %t58, 0
  %t60 = extractvalue {i32, i1} %t58, 1
  br i1 %t60, label %L205, label %L206, !prof !0
L205:
  br label %L200  ; arithmetic overflow
L206:
  store i32 %t59, ptr %t54
  %t61 = getelementptr i8, ptr %t53, i64 4  ; field
  %t63 = getelementptr i8, ptr %item_s12006, i64 4  ; field
  %t64 = load i32, ptr %t63  ; .Last
  store i32 %t64, ptr %t61
  %t65 = load i64, ptr %t53, align 1  ; the result travels in registers
  ret i64 %t65
L204:
  br label %L197
  ; -- END IF
L197:
  br label %L195
L195:
  %Index.at.last = icmp eq i32 %t13, %t7
  br i1 %Index.at.last, label %L196, label %L207  ; -> loop.exit / loop.inc
L207:
  %t67 = sub nsw i32 %t13, 1
  store i32 %t67, ptr %index_s12007
  br label %L194
L196:
  ; [sparrow-http-multipart_scanning.adb:100:7]
  ; RETURN from Base_Name
  %t69 = load i64, ptr %item_s12006, align 1  ; the result travels in registers
  ret i64 %t69
}


; ============================================================
; FUNCTION Read_Head
  ; [sparrow-http-multipart_scanning.adb:103:4]
; ============================================================
define i192 @sparrow__http__multipart_scanning__read_head_s3105636144({ptr, ptr} %p0) {
entry:
  %head_s12008 = alloca {ptr, ptr}
  %disposition_s12009 = alloca [8 x i8], align 8  ; record type
  %has_disposition_s12010 = alloca i8, align 4
  %result_s12011 = alloca [24 x i8], align 8  ; record type
  %line_start_s12012 = alloca i32
  %break_s12013 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %line_end_s12014 = alloca i32
  %colon_s12015 = alloca i32
  %a.bounds.slot.130 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.167 = alloca [2 x i32]  ; bounds for 1 dims
  %t195 = alloca i64, align 8  ; the result came back as a value
  %a.bounds.slot.222 = alloca [2 x i32]  ; bounds for 1 dims
  %t251 = alloca i64, align 8  ; the result came back as a value
  %a.bounds.slot.305 = alloca [2 x i32]  ; bounds for 1 dims
  %t314 = alloca i64, align 8  ; the result came back as a value
  %a.bounds.slot.343 = alloca [2 x i32]  ; bounds for 1 dims
  %t352 = alloca i64, align 8  ; the result came back as a value
  %t354 = alloca i64, align 8  ; the result came back as a value
  store {ptr, ptr} %p0, ptr %head_s12008
  ; [sparrow-http-multipart_scanning.adb:104:7]
  ; VAR Disposition : ptr
  call void @llvm.memmove.p0.p0.i64(ptr %disposition_s12009, ptr @sparrow__encoding__empty, i64 8, i1 false)
  ; [sparrow-http-multipart_scanning.adb:105:7]
  ; VAR Has_Disposition : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_disposition_s12010
  ; [sparrow-http-multipart_scanning.adb:106:7]
  ; VAR Result : ptr
  %t9 = getelementptr i8, ptr %result_s12011, i64 0
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 24, i1 false)  ; cleared
  %t10 = getelementptr i8, ptr %result_s12011, i64 0
  %t12 = getelementptr i8, ptr %t10, i64 0  ; Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr @sparrow__encoding__empty, i64 8, i1 false)  ; Name default memcpy
  %t14 = getelementptr i8, ptr %t10, i64 8  ; File_Name default
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr @sparrow__encoding__empty, i64 8, i1 false)  ; File_Name default memcpy
  %t16 = getelementptr i8, ptr %t10, i64 16  ; Kind default
  call void @llvm.memcpy.p0.p0.i64(ptr %t16, ptr @sparrow__encoding__empty, i64 8, i1 false)  ; Kind default memcpy
  ; [sparrow-http-multipart_scanning.adb:107:7]
  ; VAR Line_Start : i32
  ; [sparrow-http-multipart_scanning.adb:109:7]
  ; IF statement
  ; -- evaluate condition
  %t18 = load {ptr, ptr}, ptr %head_s12008
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = sext i32 %a1.first to i64
  %t25 = sext i32 %a1.last to i64
  %t26 = sub i64 %t25, %t24
  %t27 = add i64 %t26, 1
  %t28 = icmp sgt i64 %t24, %t25
  %t29 = select i1 %t28, i64 0, i64 %t27
  %t30 = add i32 0, 0
  %t32 = sext i32 %t30 to i64
  %t31 = icmp eq i64 %t29, %t32
  %t33 = zext i1 %t31 to i8
  %t34 = icmp ne i8 %t33, 0
  br i1 %t34, label %L211, label %L212  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L211:
  ; [sparrow-http-multipart_scanning.adb:110:10]
  ; RETURN from Read_Head
  %t36 = load i192, ptr %result_s12011, align 1  ; the result travels in registers
  ret i192 %t36
L212:
  br label %L210
  ; -- END IF
L210:
  ; [sparrow-http-multipart_scanning.adb:112:7]
  ; ASSIGN Line_Start :=
  %t38 = load {ptr, ptr}, ptr %head_s12008
  %a.bounds.39 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.39, i32 0
  %a1.first.41 = load i32, ptr %a1.first.addr.40
  store i32 %a1.first.41, ptr %line_start_s12012  ; assignment
  ; [sparrow-http-multipart_scanning.adb:113:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L213
  ; -- loop header (L213)
L213:
  ; -- WHILE condition
  %t44 = load i32, ptr %line_start_s12012, !range !7
  %t46 = load {ptr, ptr}, ptr %head_s12008
  %a.bounds.47 = extractvalue {ptr, ptr} %t46, 1
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.47, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = icmp sle i32 %t44, %a1.last.49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L214, label %L215  ; WHILE cond -> body/exit
  ; -- loop body (L214)
L214:
  ; [sparrow-http-multipart_scanning.adb:114:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-http-multipart_scanning.adb:115:13]
  ; CONST Break : i32
  ; apply Find (function)
  ; apply Head (symbol)
  %t53 = load {ptr, ptr}, ptr %head_s12008
  %a.data = extractvalue {ptr, ptr} %t53, 0
  %a.bounds.55 = extractvalue {ptr, ptr} %t53, 1
  %a1.first.addr.56 = getelementptr inbounds i32, ptr %a.bounds.55, i32 0
  %a1.first.57 = load i32, ptr %a1.first.addr.56
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.55, i32 1
  %a1.last.59 = load i32, ptr %a1.last.addr.58
  %t60 = load i32, ptr %line_start_s12012, !range !7
  %t62 = load {ptr, ptr}, ptr %head_s12008
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %t66 = icmp slt i32 %t60, %a1.first.57
  %t67 = icmp sgt i32 %t60, %a1.last.59
  %t68 = or i1 %t66, %t67
  %t69 = icmp slt i32 %a1.last.65, %a1.first.57
  %t70 = or i1 %t68, %t69
  %t71 = icmp sgt i32 %a1.last.65, %a1.last.59
  %t72 = or i1 %t70, %t71
  %t73 = icmp sle i32 %t60, %a1.last.65
  %t74 = and i1 %t72, %t73
  br i1 %t74, label %L216, label %L217, !prof !0
L216:
  br label %L218
L218:
  %t75 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t75)  ; slice bound outside array
  unreachable
L217:
  %t76 = sub i32 %t60, %a1.first.57
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t76  ; &A (slice'FIRST)
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t60, ptr %a1.first.addr.79
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.65, ptr %a1.last.addr.80
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t83 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %t84 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat, {ptr, ptr} %t83)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t84, ptr %break_s12013
  ; [sparrow-http-multipart_scanning.adb:116:13]
  ; CONST Line_End : i32
  ; [sparrow-http-multipart_scanning.adb:116:46]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t85 = load i32, ptr %break_s12013, !range !8
  %t86 = add i32 0, 0
  %t87 = icmp eq i32 %t85, %t86
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L220, label %L221  ; IF expression condition
L220:
  %t91 = load {ptr, ptr}, ptr %head_s12008
  %a.bounds.92 = extractvalue {ptr, ptr} %t91, 1
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  %t95 = add i32 0, 1
  %t97 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.94, i32 %t95)
  %t98 = extractvalue {i32, i1} %t97, 0
  %t99 = extractvalue {i32, i1} %t97, 1
  br i1 %t99, label %L222, label %L223, !prof !0
L222:
  br label %L218  ; arithmetic overflow
L223:
  br label %L224
L224:
  br label %L219
L221:
  %t100 = load i32, ptr %break_s12013, !range !8
  br label %L225
L225:
  br label %L219
L219:
  %t101 = phi i32 [ %t98, %L224 ], [ %t100, %L225 ]
  %t104 = icmp sge i32 %t101, 1
  %t105 = icmp sle i32 %t101, 2147483647
  %t106 = and i1 %t104, %t105
  br i1 %t106, label %L227, label %L226, !prof !1
L226:
  br label %L218  ; bound check
L227:
  store i32 %t101, ptr %line_end_s12014
  ; [sparrow-http-multipart_scanning.adb:117:13]
  ; CONST Colon : i32
  ; apply Find (function)
  ; apply Head (symbol)
  %t107 = load {ptr, ptr}, ptr %head_s12008
  %a.data.108 = extractvalue {ptr, ptr} %t107, 0
  %a.bounds.109 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.110 = getelementptr inbounds i32, ptr %a.bounds.109, i32 0
  %a1.first.111 = load i32, ptr %a1.first.addr.110
  %a1.last.addr.112 = getelementptr inbounds i32, ptr %a.bounds.109, i32 1
  %a1.last.113 = load i32, ptr %a1.last.addr.112
  %t114 = load i32, ptr %line_start_s12012, !range !7
  %t115 = load i32, ptr %line_end_s12014, !range !7
  %t116 = add i32 0, 1
  %t118 = sub nsw i32 %t115, %t116  ; wrapping here is erroneous or impossible
  %t119 = icmp slt i32 %t114, %a1.first.111
  %t120 = icmp sgt i32 %t114, %a1.last.113
  %t121 = or i1 %t119, %t120
  %t122 = icmp slt i32 %t118, %a1.first.111
  %t123 = or i1 %t121, %t122
  %t124 = icmp sgt i32 %t118, %a1.last.113
  %t125 = or i1 %t123, %t124
  %t126 = icmp sle i32 %t114, %t118
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L228, label %L229, !prof !0
L228:
  br label %L218  ; slice bound outside array
L229:
  %t128 = sub i32 %t114, %a1.first.111
  %slice.data.129 = getelementptr inbounds [1 x i8], ptr %a.data.108, i32 %t128  ; &A (slice'FIRST)
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.slot.130, i32 0
  store i32 %t114, ptr %a1.first.addr.131
  %a1.last.addr.132 = getelementptr inbounds i32, ptr %a.bounds.slot.130, i32 1
  store i32 %t118, ptr %a1.last.addr.132
  %fat.data.133 = insertvalue {ptr, ptr} undef, ptr %slice.data.129, 0
  %fat.134 = insertvalue {ptr, ptr} %fat.data.133, ptr %a.bounds.slot.130, 1
  %t135 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.136 = insertvalue {ptr, ptr} undef, ptr %t135, 0
  %fat.137 = insertvalue {ptr, ptr} %fat.data.136, ptr @.bnd5, 1
  %t138 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.134, {ptr, ptr} %fat.137)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t138, ptr %colon_s12015
  ; [sparrow-http-multipart_scanning.adb:119:13]
  ; IF statement
  ; -- evaluate condition
  %t139 = load i32, ptr %colon_s12015, !range !8
  %t140 = add i32 0, 0
  %t141 = icmp sgt i32 %t139, %t140
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br i1 %t143, label %L231, label %L232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L231:
  ; [sparrow-http-multipart_scanning.adb:120:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Folded (function)
  ; apply Head (symbol)
  %t144 = load {ptr, ptr}, ptr %head_s12008
  %a.data.145 = extractvalue {ptr, ptr} %t144, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %t144, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %t151 = load i32, ptr %line_start_s12012, !range !7
  %t152 = load i32, ptr %colon_s12015, !range !8
  %t153 = add i32 0, 1
  %t155 = sub nsw i32 %t152, %t153  ; wrapping here is erroneous or impossible
  %t156 = icmp slt i32 %t151, %a1.first.148
  %t157 = icmp sgt i32 %t151, %a1.last.150
  %t158 = or i1 %t156, %t157
  %t159 = icmp slt i32 %t155, %a1.first.148
  %t160 = or i1 %t158, %t159
  %t161 = icmp sgt i32 %t155, %a1.last.150
  %t162 = or i1 %t160, %t161
  %t163 = icmp sle i32 %t151, %t155
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L234, label %L235, !prof !0
L234:
  br label %L218  ; slice bound outside array
L235:
  %t165 = sub i32 %t151, %a1.first.148
  %slice.data.166 = getelementptr inbounds [1 x i8], ptr %a.data.145, i32 %t165  ; &A (slice'FIRST)
  %a1.first.addr.168 = getelementptr inbounds i32, ptr %a.bounds.slot.167, i32 0
  store i32 %t151, ptr %a1.first.addr.168
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.slot.167, i32 1
  store i32 %t155, ptr %a1.last.addr.169
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %slice.data.166, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr %a.bounds.slot.167, 1
  %t172 = getelementptr [19 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.173 = insertvalue {ptr, ptr} undef, ptr %t172, 0
  %fat.174 = insertvalue {ptr, ptr} %fat.data.173, ptr @.bnd6, 1
  %t175 = call i8 @sparrow__http__multipart_scanning__same_folded_s3429916118({ptr, ptr} %fat.171, {ptr, ptr} %fat.174)
  %t176 = icmp ne i8 %t175, 0
  br i1 %t176, label %L236, label %L237  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L236:
  ; [sparrow-http-multipart_scanning.adb:121:19]
  ; ASSIGN Disposition :=
  ; apply Trimmed (function)
  %t178 = load {ptr, ptr}, ptr %head_s12008
  %t179 = load i32, ptr %colon_s12015, !range !8
  %t180 = add i32 0, 1
  %t182 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t179, i32 %t180)
  %t183 = extractvalue {i32, i1} %t182, 0
  %t184 = extractvalue {i32, i1} %t182, 1
  br i1 %t184, label %L238, label %L239, !prof !0
L238:
  br label %L218  ; arithmetic overflow
L239:
  %t187 = icmp sge i32 %t183, 1
  %t188 = icmp sle i32 %t183, 2147483647
  %t189 = and i1 %t187, %t188
  br i1 %t189, label %L241, label %L240, !prof !1
L240:
  br label %L218  ; bound check
L241:
  %t190 = load i32, ptr %line_end_s12014, !range !7
  %t191 = add i32 0, 1
  %t193 = sub nsw i32 %t190, %t191  ; wrapping here is erroneous or impossible
  %t194 = call i64 @sparrow__http__multipart_scanning__trimmed_s2446884453({ptr, ptr} %t178, i32 %t183, i32 %t193)
  store i64 %t194, ptr %t195, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %disposition_s12009, ptr %t195, i64 8, i1 false)
  ; [sparrow-http-multipart_scanning.adb:122:19]
  ; ASSIGN Has_Disposition :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_disposition_s12010  ; assignment
  br label %L233

  ; -- ELSIF #1
  ; [sparrow-http-multipart_scanning.adb:123:16]
L237:
  ; apply Same_Folded (function)
  ; apply Head (symbol)
  %t199 = load {ptr, ptr}, ptr %head_s12008
  %a.data.200 = extractvalue {ptr, ptr} %t199, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = load i32, ptr %line_start_s12012, !range !7
  %t207 = load i32, ptr %colon_s12015, !range !8
  %t208 = add i32 0, 1
  %t210 = sub nsw i32 %t207, %t208  ; wrapping here is erroneous or impossible
  %t211 = icmp slt i32 %t206, %a1.first.203
  %t212 = icmp sgt i32 %t206, %a1.last.205
  %t213 = or i1 %t211, %t212
  %t214 = icmp slt i32 %t210, %a1.first.203
  %t215 = or i1 %t213, %t214
  %t216 = icmp sgt i32 %t210, %a1.last.205
  %t217 = or i1 %t215, %t216
  %t218 = icmp sle i32 %t206, %t210
  %t219 = and i1 %t217, %t218
  br i1 %t219, label %L242, label %L243, !prof !0
L242:
  br label %L218  ; slice bound outside array
L243:
  %t220 = sub i32 %t206, %a1.first.203
  %slice.data.221 = getelementptr inbounds [1 x i8], ptr %a.data.200, i32 %t220  ; &A (slice'FIRST)
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.slot.222, i32 0
  store i32 %t206, ptr %a1.first.addr.223
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.slot.222, i32 1
  store i32 %t210, ptr %a1.last.addr.224
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr %slice.data.221, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr %a.bounds.slot.222, 1
  %t227 = getelementptr [12 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.228 = insertvalue {ptr, ptr} undef, ptr %t227, 0
  %fat.229 = insertvalue {ptr, ptr} %fat.data.228, ptr @.bnd7, 1
  %t230 = call i8 @sparrow__http__multipart_scanning__same_folded_s3429916118({ptr, ptr} %fat.226, {ptr, ptr} %fat.229)
  %t231 = icmp ne i8 %t230, 0
  br i1 %t231, label %L244, label %L245  ; ELSIF cond
L244:
  ; [sparrow-http-multipart_scanning.adb:124:19]
  ; ASSIGN .Kind :=
  %t233 = getelementptr i8, ptr %result_s12011, i64 16  ; field
  ; apply Trimmed (function)
  %t234 = load {ptr, ptr}, ptr %head_s12008
  %t235 = load i32, ptr %colon_s12015, !range !8
  %t236 = add i32 0, 1
  %t238 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t235, i32 %t236)
  %t239 = extractvalue {i32, i1} %t238, 0
  %t240 = extractvalue {i32, i1} %t238, 1
  br i1 %t240, label %L246, label %L247, !prof !0
L246:
  br label %L218  ; arithmetic overflow
L247:
  %t243 = icmp sge i32 %t239, 1
  %t244 = icmp sle i32 %t239, 2147483647
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L249, label %L248, !prof !1
L248:
  br label %L218  ; bound check
L249:
  %t246 = load i32, ptr %line_end_s12014, !range !7
  %t247 = add i32 0, 1
  %t249 = sub nsw i32 %t246, %t247  ; wrapping here is erroneous or impossible
  %t250 = call i64 @sparrow__http__multipart_scanning__trimmed_s2446884453({ptr, ptr} %t234, i32 %t239, i32 %t249)
  store i64 %t250, ptr %t251, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t233, ptr %t251, i64 8, i1 false)
  br label %L233
L245:
  br label %L233
  ; -- END IF
L233:
  br label %L230
L232:
  br label %L230
  ; -- END IF
L230:
  ; [sparrow-http-multipart_scanning.adb:127:13]
  ; ASSIGN Line_Start :=
  %t253 = load i32, ptr %line_end_s12014, !range !7
  %t254 = add i32 0, 2
  %t256 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t253, i32 %t254)
  %t257 = extractvalue {i32, i1} %t256, 0
  %t258 = extractvalue {i32, i1} %t256, 1
  br i1 %t258, label %L250, label %L251, !prof !0
L250:
  br label %L218  ; arithmetic overflow
L251:
  %t262 = icmp sge i32 %t257, 1
  %t263 = icmp sle i32 %t257, 2147483647
  %t264 = and i1 %t262, %t263
  br i1 %t264, label %L253, label %L252, !prof !1
L252:
  br label %L218  ; bound check
L253:
  store i32 %t257, ptr %line_start_s12012  ; assignment
  ; -- back to loop header
  br label %L213
  ; -- END LOOP (L215)
L215:
  ; [sparrow-http-multipart_scanning.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  %t265 = load i8, ptr %has_disposition_s12010, !range !9
  %t266 = icmp ne i8 %t265, 0
  br label %Landthen_check257
Landthen_check257:
  br i1 %t266, label %Landthen_right255, label %Landthen_done256
Landthen_right255:
  %t268 = getelementptr i8, ptr %disposition_s12009, i64 0  ; field
  %t269 = load i32, ptr %t268  ; .First
  %t271 = getelementptr i8, ptr %disposition_s12009, i64 4  ; field
  %t272 = load i32, ptr %t271  ; .Last
  %t273 = icmp sle i32 %t269, %t272
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br label %Landthen_merge258
Landthen_merge258:
  br label %Landthen_done256
Landthen_done256:
  %t276 = phi i1 [ false, %Landthen_check257 ], [ %t275, %Landthen_merge258 ]
  %t277 = zext i1 %t276 to i8
  %t278 = icmp ne i8 %t277, 0
  br i1 %t278, label %L259, label %L260  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L259:
  ; [sparrow-http-multipart_scanning.adb:131:10]
  ; ASSIGN .Name :=
  %t280 = getelementptr i8, ptr %result_s12011, i64 0  ; field
  ; apply Parameter (function)
  ; apply Head (symbol)
  %t281 = load {ptr, ptr}, ptr %head_s12008
  %a.data.282 = extractvalue {ptr, ptr} %t281, 0
  %a.bounds.283 = extractvalue {ptr, ptr} %t281, 1
  %a1.first.addr.284 = getelementptr inbounds i32, ptr %a.bounds.283, i32 0
  %a1.first.285 = load i32, ptr %a1.first.addr.284
  %a1.last.addr.286 = getelementptr inbounds i32, ptr %a.bounds.283, i32 1
  %a1.last.287 = load i32, ptr %a1.last.addr.286
  %t289 = getelementptr i8, ptr %disposition_s12009, i64 0  ; field
  %t290 = load i32, ptr %t289  ; .First
  %t292 = getelementptr i8, ptr %disposition_s12009, i64 4  ; field
  %t293 = load i32, ptr %t292  ; .Last
  %t294 = icmp slt i32 %t290, %a1.first.285
  %t295 = icmp sgt i32 %t290, %a1.last.287
  %t296 = or i1 %t294, %t295
  %t297 = icmp slt i32 %t293, %a1.first.285
  %t298 = or i1 %t296, %t297
  %t299 = icmp sgt i32 %t293, %a1.last.287
  %t300 = or i1 %t298, %t299
  %t301 = icmp sle i32 %t290, %t293
  %t302 = and i1 %t300, %t301
  br i1 %t302, label %L261, label %L262, !prof !0
L261:
  br label %L218  ; slice bound outside array
L262:
  %t303 = sub i32 %t290, %a1.first.285
  %slice.data.304 = getelementptr inbounds [1 x i8], ptr %a.data.282, i32 %t303  ; &A (slice'FIRST)
  %a1.first.addr.306 = getelementptr inbounds i32, ptr %a.bounds.slot.305, i32 0
  store i32 %t290, ptr %a1.first.addr.306
  %a1.last.addr.307 = getelementptr inbounds i32, ptr %a.bounds.slot.305, i32 1
  store i32 %t293, ptr %a1.last.addr.307
  %fat.data.308 = insertvalue {ptr, ptr} undef, ptr %slice.data.304, 0
  %fat.309 = insertvalue {ptr, ptr} %fat.data.308, ptr %a.bounds.slot.305, 1
  %t310 = getelementptr [4 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.311 = insertvalue {ptr, ptr} undef, ptr %t310, 0
  %fat.312 = insertvalue {ptr, ptr} %fat.data.311, ptr @.bnd8, 1
  %t313 = call i64 @sparrow__http__multipart_scanning__parameter_s3594794341({ptr, ptr} %fat.309, {ptr, ptr} %fat.312)
  store i64 %t313, ptr %t314, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t280, ptr %t314, i64 8, i1 false)
  ; [sparrow-http-multipart_scanning.adb:132:10]
  ; ASSIGN .File_Name :=
  %t317 = getelementptr i8, ptr %result_s12011, i64 8  ; field
  ; apply Base_Name (function)
  %t318 = load {ptr, ptr}, ptr %head_s12008
  ; apply Parameter (function)
  ; apply Head (symbol)
  %t319 = load {ptr, ptr}, ptr %head_s12008
  %a.data.320 = extractvalue {ptr, ptr} %t319, 0
  %a.bounds.321 = extractvalue {ptr, ptr} %t319, 1
  %a1.first.addr.322 = getelementptr inbounds i32, ptr %a.bounds.321, i32 0
  %a1.first.323 = load i32, ptr %a1.first.addr.322
  %a1.last.addr.324 = getelementptr inbounds i32, ptr %a.bounds.321, i32 1
  %a1.last.325 = load i32, ptr %a1.last.addr.324
  %t327 = getelementptr i8, ptr %disposition_s12009, i64 0  ; field
  %t328 = load i32, ptr %t327  ; .First
  %t330 = getelementptr i8, ptr %disposition_s12009, i64 4  ; field
  %t331 = load i32, ptr %t330  ; .Last
  %t332 = icmp slt i32 %t328, %a1.first.323
  %t333 = icmp sgt i32 %t328, %a1.last.325
  %t334 = or i1 %t332, %t333
  %t335 = icmp slt i32 %t331, %a1.first.323
  %t336 = or i1 %t334, %t335
  %t337 = icmp sgt i32 %t331, %a1.last.325
  %t338 = or i1 %t336, %t337
  %t339 = icmp sle i32 %t328, %t331
  %t340 = and i1 %t338, %t339
  br i1 %t340, label %L263, label %L264, !prof !0
L263:
  br label %L218  ; slice bound outside array
L264:
  %t341 = sub i32 %t328, %a1.first.323
  %slice.data.342 = getelementptr inbounds [1 x i8], ptr %a.data.320, i32 %t341  ; &A (slice'FIRST)
  %a1.first.addr.344 = getelementptr inbounds i32, ptr %a.bounds.slot.343, i32 0
  store i32 %t328, ptr %a1.first.addr.344
  %a1.last.addr.345 = getelementptr inbounds i32, ptr %a.bounds.slot.343, i32 1
  store i32 %t331, ptr %a1.last.addr.345
  %fat.data.346 = insertvalue {ptr, ptr} undef, ptr %slice.data.342, 0
  %fat.347 = insertvalue {ptr, ptr} %fat.data.346, ptr %a.bounds.slot.343, 1
  %t348 = getelementptr [8 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.349 = insertvalue {ptr, ptr} undef, ptr %t348, 0
  %fat.350 = insertvalue {ptr, ptr} %fat.data.349, ptr @.bnd9, 1
  %t351 = call i64 @sparrow__http__multipart_scanning__parameter_s3594794341({ptr, ptr} %fat.347, {ptr, ptr} %fat.350)
  store i64 %t351, ptr %t352, align 8
  %t353 = call i64 @sparrow__http__multipart_scanning__base_name_s4272250883({ptr, ptr} %t318, ptr %t352)
  store i64 %t353, ptr %t354, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %t317, ptr %t354, i64 8, i1 false)
  br label %L254
L260:
  br label %L254
  ; -- END IF
L254:
  ; [sparrow-http-multipart_scanning.adb:135:7]
  ; RETURN from Read_Head
  %t357 = load i192, ptr %result_s12011, align 1  ; the result travels in registers
  ret i192 %t357
}


; ============================================================
; FUNCTION Next_Part
  ; [sparrow-http-multipart_scanning.adb:138:4]
; ============================================================
define i168 @sparrow__http__multipart_scanning__next_part_s3059102857({ptr, ptr} %p0, {ptr, ptr} %p1, i32 %p2) {
entry:
  %data_s12016 = alloca {ptr, ptr}
  %marker_s12017 = alloca {ptr, ptr}
  %position_s12018 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %place_s12019 = alloca i32
  %content_from_s12020 = alloca i32
  %head_s12021 = alloca [8 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t121 = alloca i1  ; whether the elements agree
  %t131 = alloca [21 x i8]  ; record aggregate
  %t179 = alloca i1  ; membership choices
  %a.bounds.slot.244 = alloca [2 x i32]  ; bounds for 1 dims
  %t278 = alloca i1  ; whether the elements agree
  %t289 = alloca [21 x i8]  ; record aggregate
  %a.bounds.slot.351 = alloca [2 x i32]  ; bounds for 1 dims
  %t385 = alloca i1  ; whether the elements agree
  %t408 = alloca [8 x i8]  ; record aggregate
  %ss.mark.417 = alloca { ptr, i64, i64 }
  %head_end_s12022 = alloca i32
  %a.bounds.slot.443 = alloca [2 x i32]  ; bounds for 1 dims
  %t502 = alloca [21 x i8]  ; record aggregate
  %t531 = alloca [8 x i8]  ; record aggregate
  %ss.mark.541 = alloca { ptr, i64, i64 }
  %content_end_s12023 = alloca i32
  %a.bounds.slot.567 = alloca [2 x i32]  ; bounds for 1 dims
  %t626 = alloca [21 x i8]  ; record aggregate
  %t642 = alloca [21 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %data_s12016
  store {ptr, ptr} %p1, ptr %marker_s12017
  store i32 %p2, ptr %position_s12018
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-multipart_scanning.adb:139:7]
  ; VAR Place : i32
  %t7 = load i32, ptr %position_s12018, !range !7
  %t9 = load {ptr, ptr}, ptr %marker_s12017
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
  %t22 = sext i32 %t7 to i64
  %t23 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t22, i64 %t20)
  %t24 = extractvalue {i64, i1} %t23, 0
  %t25 = extractvalue {i64, i1} %t23, 1
  br i1 %t25, label %L267, label %L268, !prof !0
L267:
  br label %L269
L269:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L268:
  %t29 = sext i32 1 to i64
  %t30 = sext i32 2147483647 to i64
  %t31 = icmp sge i64 %t24, %t29
  %t32 = icmp sle i64 %t24, %t30
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L271, label %L270, !prof !1
L270:
  br label %L269  ; bound check
L271:
  %t34 = trunc i64 %t24 to i32
  store i32 %t34, ptr %place_s12019
  ; [sparrow-http-multipart_scanning.adb:140:7]
  ; VAR Content_From : i32
  ; [sparrow-http-multipart_scanning.adb:141:7]
  ; VAR Head : ptr
  %t35 = getelementptr i8, ptr %head_s12021, i64 0
  call void @llvm.memset.p0.i64(ptr %t35, i8 0, i64 8, i1 false)  ; cleared
  %t36 = getelementptr i8, ptr %head_s12021, i64 0
  %t37 = add i32 0, 1
  %t40 = icmp sge i32 %t37, 1
  %t41 = icmp sle i32 %t37, 2147483647
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L273, label %L272, !prof !1
L272:
  br label %L269  ; bound check
L273:
  %t43 = getelementptr i8, ptr %t36, i64 0  ; First default
  store i32 %t37, ptr %t43
  %t44 = add i32 0, 0
  %t47 = icmp sge i32 %t44, 0
  %t48 = icmp sle i32 %t44, 2147483647
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L275, label %L274, !prof !1
L274:
  br label %L269  ; bound check
L275:
  %t50 = getelementptr i8, ptr %t36, i64 4  ; Last default
  store i32 %t44, ptr %t50
  ; [sparrow-http-multipart_scanning.adb:143:7]
  ; IF statement
  ; -- evaluate condition
  %t51 = load i32, ptr %place_s12019, !range !7
  %t53 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.54 = extractvalue {ptr, ptr} %t53, 1
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = icmp slt i32 %t51, %a1.last.56
  %t58 = zext i1 %t57 to i8
  %t59 = icmp ne i8 %t58, 0
  br label %Landthen_check279
Landthen_check279:
  br i1 %t59, label %Landthen_right277, label %Landthen_done278
Landthen_right277:
  ; apply Data (symbol)
  %t60 = load {ptr, ptr}, ptr %data_s12016
  %a.data = extractvalue {ptr, ptr} %t60, 0
  %a.bounds.62 = extractvalue {ptr, ptr} %t60, 1
  %a1.first.addr.63 = getelementptr inbounds i32, ptr %a.bounds.62, i32 0
  %a1.first.64 = load i32, ptr %a1.first.addr.63
  %a1.last.addr.65 = getelementptr inbounds i32, ptr %a.bounds.62, i32 1
  %a1.last.66 = load i32, ptr %a1.last.addr.65
  %t67 = load i32, ptr %place_s12019, !range !7
  %t68 = load i32, ptr %place_s12019, !range !7
  %t69 = add i32 0, 1
  %t71 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t69)
  %t72 = extractvalue {i32, i1} %t71, 0
  %t73 = extractvalue {i32, i1} %t71, 1
  br i1 %t73, label %L280, label %L281, !prof !0
L280:
  br label %L269  ; arithmetic overflow
L281:
  %t74 = icmp slt i32 %t67, %a1.first.64
  %t75 = icmp sgt i32 %t67, %a1.last.66
  %t76 = or i1 %t74, %t75
  %t77 = icmp slt i32 %t72, %a1.first.64
  %t78 = or i1 %t76, %t77
  %t79 = icmp sgt i32 %t72, %a1.last.66
  %t80 = or i1 %t78, %t79
  %t81 = icmp sle i32 %t67, %t72
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L282, label %L283, !prof !0
L282:
  br label %L269  ; slice bound outside array
L283:
  %t83 = sub i32 %t67, %a1.first.64
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t83  ; &A (slice'FIRST)
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t67, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t72, ptr %a1.last.addr.87
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t90 = getelementptr [2 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.91 = insertvalue {ptr, ptr} undef, ptr %t90, 0
  %fat.92 = insertvalue {ptr, ptr} %fat.data.91, ptr @.bnd10, 1
  %a.bounds.93 = extractvalue {ptr, ptr} %fat, 1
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
  %a.bounds.104 = extractvalue {ptr, ptr} %fat.92, 1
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
  %t115 = icmp eq i64 %t103, %t114
  %a.data.116 = extractvalue {ptr, ptr} %fat, 0
  %a.data.117 = extractvalue {ptr, ptr} %fat.92, 0
  %t118 = icmp eq i64 %t103, 0
  %t119 = icmp eq i64 %t114, 0
  %t120 = and i1 %t118, %t119
  store i1 %t115, ptr %t121
  br i1 %t115, label %L284, label %L285
L284:
  %t122 = call i32 @memcmp (ptr %a.data.116, ptr %a.data.117, i64 %t103)
  %t123 = icmp eq i32 %t122, 0
  store i1 %t123, ptr %t121
  br label %L285
L285:
  %t124 = load i1, ptr %t121
  %t125 = or i1 %t120, %t124
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br label %Landthen_merge286
Landthen_merge286:
  br label %Landthen_done278
Landthen_done278:
  %t128 = phi i1 [ false, %Landthen_check279 ], [ %t127, %Landthen_merge286 ]
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L287, label %L288  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L287:
  ; [sparrow-http-multipart_scanning.adb:144:10]
  ; RETURN from Next_Part
  %t132 = getelementptr i8, ptr %t131, i64 0  ; field
  store i8 1, ptr %t132
  %t134 = getelementptr i8, ptr %t131, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t134, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t136 = getelementptr i8, ptr %t131, i64 9  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t136, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t138 = getelementptr i8, ptr %t131, i64 17  ; field
  %t139 = add i32 0, 1
  %t142 = icmp sge i32 %t139, 1
  %t143 = icmp sle i32 %t139, 2147483647
  %t144 = and i1 %t142, %t143
  br i1 %t144, label %L290, label %L289, !prof !1
L289:
  br label %L269  ; bound check
L290:
  store i32 %t139, ptr %t138
  %t145 = load i168, ptr %t131, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i168 %t145
L288:
  br label %L276
  ; -- END IF
L276:
  ; [sparrow-http-multipart_scanning.adb:147:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L291
  ; -- loop header (L291)
L291:
  ; -- WHILE condition
  %t148 = load i32, ptr %place_s12019, !range !7
  %t150 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.151 = extractvalue {ptr, ptr} %t150, 1
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = icmp sle i32 %t148, %a1.last.153
  %t155 = zext i1 %t154 to i8
  %t156 = icmp ne i8 %t155, 0
  br label %Landthen_check296
Landthen_check296:
  br i1 %t156, label %Landthen_right294, label %Landthen_done295
Landthen_right294:
  ; apply Data (symbol)
  %t157 = load {ptr, ptr}, ptr %data_s12016
  %a.data.158 = extractvalue {ptr, ptr} %t157, 0
  %a.bounds.159 = extractvalue {ptr, ptr} %t157, 1
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first.161 = load i32, ptr %a1.first.addr.160
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.159, i32 1
  %a1.last.163 = load i32, ptr %a1.last.addr.162
  %t164 = load i32, ptr %place_s12019, !range !7
  %a.last = sext i32 %t164 to i64
  %t166 = sext i32 %a1.first.161 to i64
  %t167 = sext i32 %a1.last.163 to i64
  %index.offset = sub i64 %a.last, %t166  ; index - first
  %t169 = sub i64 %t167, %t166
  %t170 = add i64 %t169, 1
  %t171 = icmp slt i64 %t170, 1
  %index.room = select i1 %t171, i64 0, i64 %t170  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L297, label %L298, !prof !0
L297:
  br label %L269  ; index check failed
L298:
  %t174 = sext i32 %t164 to i64
  %t175 = sext i32 %a1.first.161 to i64
  %elt.offset = sub nsw i64 %t174, %t175  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.158, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t179
  %t180 = add i8 0, 32
  %t181 = icmp eq i8 %a.elt, %t180
  %t182 = xor i1 %t181, 1
  %t183 = load i1, ptr %t179
  %t184 = and i1 %t183, %t182
  store i1 %t184, ptr %t179
  %t185 = load i1, ptr %t179
  br i1 %t185, label %L300, label %L299  ; try the next choice while none has matched
L300:
  %t187 = icmp eq i8 %a.elt, 9
  %t188 = xor i1 %t187, 1
  %t189 = load i1, ptr %t179
  %t190 = and i1 %t189, %t188
  store i1 %t190, ptr %t179
  br label %L299
L299:
  %t191 = load i1, ptr %t179
  %t192 = xor i1 %t191, 1
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br label %Landthen_merge301
Landthen_merge301:
  br label %Landthen_done295
Landthen_done295:
  %t195 = phi i1 [ false, %Landthen_check296 ], [ %t194, %Landthen_merge301 ]
  %t196 = zext i1 %t195 to i8
  %t197 = icmp ne i8 %t196, 0
  br i1 %t197, label %L292, label %L293  ; WHILE cond -> body/exit
  ; -- loop body (L292)
L292:
  ; [sparrow-http-multipart_scanning.adb:148:10]
  ; ASSIGN Place :=
  %t198 = load i32, ptr %place_s12019, !range !7
  %t199 = add i32 0, 1
  %t201 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t198, i32 %t199)
  %t202 = extractvalue {i32, i1} %t201, 0
  %t203 = extractvalue {i32, i1} %t201, 1
  br i1 %t203, label %L302, label %L303, !prof !0
L302:
  br label %L269  ; arithmetic overflow
L303:
  %t207 = icmp sge i32 %t202, 1
  %t208 = icmp sle i32 %t202, 2147483647
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L305, label %L304, !prof !1
L304:
  br label %L269  ; bound check
L305:
  store i32 %t202, ptr %place_s12019  ; assignment
  ; -- back to loop header
  br label %L291
  ; -- END LOOP (L293)
L293:
  ; [sparrow-http-multipart_scanning.adb:150:7]
  ; IF statement
  ; -- evaluate condition
  %t210 = load i32, ptr %place_s12019, !range !7
  %t212 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.213 = extractvalue {ptr, ptr} %t212, 1
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.213, i32 1
  %a1.last.215 = load i32, ptr %a1.last.addr.214
  %t216 = icmp sge i32 %t210, %a1.last.215
  %t217 = zext i1 %t216 to i8
  %t218 = icmp ne i8 %t217, 0
  br label %Lorelse_check309
Lorelse_check309:
  br i1 %t218, label %Lorelse_done308, label %Lorelse_right307
Lorelse_right307:
  ; apply Data (symbol)
  %t219 = load {ptr, ptr}, ptr %data_s12016
  %a.data.220 = extractvalue {ptr, ptr} %t219, 0
  %a.bounds.221 = extractvalue {ptr, ptr} %t219, 1
  %a1.first.addr.222 = getelementptr inbounds i32, ptr %a.bounds.221, i32 0
  %a1.first.223 = load i32, ptr %a1.first.addr.222
  %a1.last.addr.224 = getelementptr inbounds i32, ptr %a.bounds.221, i32 1
  %a1.last.225 = load i32, ptr %a1.last.addr.224
  %t226 = load i32, ptr %place_s12019, !range !7
  %t227 = load i32, ptr %place_s12019, !range !7
  %t228 = add i32 0, 1
  %t230 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t227, i32 %t228)
  %t231 = extractvalue {i32, i1} %t230, 0
  %t232 = extractvalue {i32, i1} %t230, 1
  br i1 %t232, label %L310, label %L311, !prof !0
L310:
  br label %L269  ; arithmetic overflow
L311:
  %t233 = icmp slt i32 %t226, %a1.first.223
  %t234 = icmp sgt i32 %t226, %a1.last.225
  %t235 = or i1 %t233, %t234
  %t236 = icmp slt i32 %t231, %a1.first.223
  %t237 = or i1 %t235, %t236
  %t238 = icmp sgt i32 %t231, %a1.last.225
  %t239 = or i1 %t237, %t238
  %t240 = icmp sle i32 %t226, %t231
  %t241 = and i1 %t239, %t240
  br i1 %t241, label %L312, label %L313, !prof !0
L312:
  br label %L269  ; slice bound outside array
L313:
  %t242 = sub i32 %t226, %a1.first.223
  %slice.data.243 = getelementptr inbounds [1 x i8], ptr %a.data.220, i32 %t242  ; &A (slice'FIRST)
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 0
  store i32 %t226, ptr %a1.first.addr.245
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.slot.244, i32 1
  store i32 %t231, ptr %a1.last.addr.246
  %fat.data.247 = insertvalue {ptr, ptr} undef, ptr %slice.data.243, 0
  %fat.248 = insertvalue {ptr, ptr} %fat.data.247, ptr %a.bounds.slot.244, 1
  %t249 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %a.bounds.250 = extractvalue {ptr, ptr} %fat.248, 1
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.250, i32 0
  %a1.first.252 = load i32, ptr %a1.first.addr.251
  %a1.last.addr.253 = getelementptr inbounds i32, ptr %a.bounds.250, i32 1
  %a1.last.254 = load i32, ptr %a1.last.addr.253
  %t255 = sext i32 %a1.first.252 to i64
  %t256 = sext i32 %a1.last.254 to i64
  %t257 = sub i64 %t256, %t255
  %t258 = add i64 %t257, 1
  %t259 = icmp sgt i64 %t255, %t256
  %t260 = select i1 %t259, i64 0, i64 %t258
  %a.bounds.261 = extractvalue {ptr, ptr} %t249, 1
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  %a1.first.263 = load i32, ptr %a1.first.addr.262
  %a1.last.addr.264 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  %a1.last.265 = load i32, ptr %a1.last.addr.264
  %t266 = sext i32 %a1.first.263 to i64
  %t267 = sext i32 %a1.last.265 to i64
  %t268 = sub i64 %t267, %t266
  %t269 = add i64 %t268, 1
  %t270 = icmp sgt i64 %t266, %t267
  %t271 = select i1 %t270, i64 0, i64 %t269
  %t272 = icmp eq i64 %t260, %t271
  %a.data.273 = extractvalue {ptr, ptr} %fat.248, 0
  %a.data.274 = extractvalue {ptr, ptr} %t249, 0
  %t275 = icmp eq i64 %t260, 0
  %t276 = icmp eq i64 %t271, 0
  %t277 = and i1 %t275, %t276
  store i1 %t272, ptr %t278
  br i1 %t272, label %L314, label %L315
L314:
  %t279 = call i32 @memcmp (ptr %a.data.273, ptr %a.data.274, i64 %t260)
  %t280 = icmp eq i32 %t279, 0
  store i1 %t280, ptr %t278
  br label %L315
L315:
  %t281 = load i1, ptr %t278
  %t282 = or i1 %t277, %t281
  %t283 = xor i1 %t282, 1
  %t284 = zext i1 %t283 to i8
  %t285 = icmp ne i8 %t284, 0
  br label %Lorelse_merge316
Lorelse_merge316:
  br label %Lorelse_done308
Lorelse_done308:
  %t286 = phi i1 [ true, %Lorelse_check309 ], [ %t285, %Lorelse_merge316 ]
  %t287 = zext i1 %t286 to i8
  %t288 = icmp ne i8 %t287, 0
  br i1 %t288, label %L317, label %L318  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L317:
  ; [sparrow-http-multipart_scanning.adb:151:10]
  ; RETURN from Next_Part
  %t290 = getelementptr i8, ptr %t289, i64 0  ; field
  store i8 2, ptr %t290
  %t292 = getelementptr i8, ptr %t289, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t292, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t294 = getelementptr i8, ptr %t289, i64 9  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t294, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t296 = getelementptr i8, ptr %t289, i64 17  ; field
  %t297 = add i32 0, 1
  %t300 = icmp sge i32 %t297, 1
  %t301 = icmp sle i32 %t297, 2147483647
  %t302 = and i1 %t300, %t301
  br i1 %t302, label %L320, label %L319, !prof !1
L319:
  br label %L269  ; bound check
L320:
  store i32 %t297, ptr %t296
  %t303 = load i168, ptr %t289, align 1  ; the result travels in registers
  %ss.mark.held.304 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.304)  ; leaving every secondary stack master
  ret i168 %t303
L318:
  br label %L306
  ; -- END IF
L306:
  ; [sparrow-http-multipart_scanning.adb:153:7]
  ; ASSIGN Place :=
  %t305 = load i32, ptr %place_s12019, !range !7
  %t306 = add i32 0, 2
  %t308 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t305, i32 %t306)
  %t309 = extractvalue {i32, i1} %t308, 0
  %t310 = extractvalue {i32, i1} %t308, 1
  br i1 %t310, label %L321, label %L322, !prof !0
L321:
  br label %L269  ; arithmetic overflow
L322:
  %t314 = icmp sge i32 %t309, 1
  %t315 = icmp sle i32 %t309, 2147483647
  %t316 = and i1 %t314, %t315
  br i1 %t316, label %L324, label %L323, !prof !1
L323:
  br label %L269  ; bound check
L324:
  store i32 %t309, ptr %place_s12019  ; assignment
  ; [sparrow-http-multipart_scanning.adb:154:7]
  ; IF statement
  ; -- evaluate condition
  %t317 = load i32, ptr %place_s12019, !range !7
  %t319 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.320 = extractvalue {ptr, ptr} %t319, 1
  %a1.last.addr.321 = getelementptr inbounds i32, ptr %a.bounds.320, i32 1
  %a1.last.322 = load i32, ptr %a1.last.addr.321
  %t323 = icmp slt i32 %t317, %a1.last.322
  %t324 = zext i1 %t323 to i8
  %t325 = icmp ne i8 %t324, 0
  br label %Landthen_check328
Landthen_check328:
  br i1 %t325, label %Landthen_right326, label %Landthen_done327
Landthen_right326:
  ; apply Data (symbol)
  %t326 = load {ptr, ptr}, ptr %data_s12016
  %a.data.327 = extractvalue {ptr, ptr} %t326, 0
  %a.bounds.328 = extractvalue {ptr, ptr} %t326, 1
  %a1.first.addr.329 = getelementptr inbounds i32, ptr %a.bounds.328, i32 0
  %a1.first.330 = load i32, ptr %a1.first.addr.329
  %a1.last.addr.331 = getelementptr inbounds i32, ptr %a.bounds.328, i32 1
  %a1.last.332 = load i32, ptr %a1.last.addr.331
  %t333 = load i32, ptr %place_s12019, !range !7
  %t334 = load i32, ptr %place_s12019, !range !7
  %t335 = add i32 0, 1
  %t337 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t334, i32 %t335)
  %t338 = extractvalue {i32, i1} %t337, 0
  %t339 = extractvalue {i32, i1} %t337, 1
  br i1 %t339, label %L329, label %L330, !prof !0
L329:
  br label %L269  ; arithmetic overflow
L330:
  %t340 = icmp slt i32 %t333, %a1.first.330
  %t341 = icmp sgt i32 %t333, %a1.last.332
  %t342 = or i1 %t340, %t341
  %t343 = icmp slt i32 %t338, %a1.first.330
  %t344 = or i1 %t342, %t343
  %t345 = icmp sgt i32 %t338, %a1.last.332
  %t346 = or i1 %t344, %t345
  %t347 = icmp sle i32 %t333, %t338
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L331, label %L332, !prof !0
L331:
  br label %L269  ; slice bound outside array
L332:
  %t349 = sub i32 %t333, %a1.first.330
  %slice.data.350 = getelementptr inbounds [1 x i8], ptr %a.data.327, i32 %t349  ; &A (slice'FIRST)
  %a1.first.addr.352 = getelementptr inbounds i32, ptr %a.bounds.slot.351, i32 0
  store i32 %t333, ptr %a1.first.addr.352
  %a1.last.addr.353 = getelementptr inbounds i32, ptr %a.bounds.slot.351, i32 1
  store i32 %t338, ptr %a1.last.addr.353
  %fat.data.354 = insertvalue {ptr, ptr} undef, ptr %slice.data.350, 0
  %fat.355 = insertvalue {ptr, ptr} %fat.data.354, ptr %a.bounds.slot.351, 1
  %t356 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %a.bounds.357 = extractvalue {ptr, ptr} %fat.355, 1
  %a1.first.addr.358 = getelementptr inbounds i32, ptr %a.bounds.357, i32 0
  %a1.first.359 = load i32, ptr %a1.first.addr.358
  %a1.last.addr.360 = getelementptr inbounds i32, ptr %a.bounds.357, i32 1
  %a1.last.361 = load i32, ptr %a1.last.addr.360
  %t362 = sext i32 %a1.first.359 to i64
  %t363 = sext i32 %a1.last.361 to i64
  %t364 = sub i64 %t363, %t362
  %t365 = add i64 %t364, 1
  %t366 = icmp sgt i64 %t362, %t363
  %t367 = select i1 %t366, i64 0, i64 %t365
  %a.bounds.368 = extractvalue {ptr, ptr} %t356, 1
  %a1.first.addr.369 = getelementptr inbounds i32, ptr %a.bounds.368, i32 0
  %a1.first.370 = load i32, ptr %a1.first.addr.369
  %a1.last.addr.371 = getelementptr inbounds i32, ptr %a.bounds.368, i32 1
  %a1.last.372 = load i32, ptr %a1.last.addr.371
  %t373 = sext i32 %a1.first.370 to i64
  %t374 = sext i32 %a1.last.372 to i64
  %t375 = sub i64 %t374, %t373
  %t376 = add i64 %t375, 1
  %t377 = icmp sgt i64 %t373, %t374
  %t378 = select i1 %t377, i64 0, i64 %t376
  %t379 = icmp eq i64 %t367, %t378
  %a.data.380 = extractvalue {ptr, ptr} %fat.355, 0
  %a.data.381 = extractvalue {ptr, ptr} %t356, 0
  %t382 = icmp eq i64 %t367, 0
  %t383 = icmp eq i64 %t378, 0
  %t384 = and i1 %t382, %t383
  store i1 %t379, ptr %t385
  br i1 %t379, label %L333, label %L334
L333:
  %t386 = call i32 @memcmp (ptr %a.data.380, ptr %a.data.381, i64 %t367)
  %t387 = icmp eq i32 %t386, 0
  store i1 %t387, ptr %t385
  br label %L334
L334:
  %t388 = load i1, ptr %t385
  %t389 = or i1 %t384, %t388
  %t390 = zext i1 %t389 to i8
  %t391 = icmp ne i8 %t390, 0
  br label %Landthen_merge335
Landthen_merge335:
  br label %Landthen_done327
Landthen_done327:
  %t392 = phi i1 [ false, %Landthen_check328 ], [ %t391, %Landthen_merge335 ]
  %t393 = zext i1 %t392 to i8
  %t394 = icmp ne i8 %t393, 0
  br i1 %t394, label %L336, label %L337  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L336:
  ; [sparrow-http-multipart_scanning.adb:155:10]
  ; ASSIGN Content_From :=
  %t395 = load i32, ptr %place_s12019, !range !7
  %t396 = add i32 0, 2
  %t398 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t395, i32 %t396)
  %t399 = extractvalue {i32, i1} %t398, 0
  %t400 = extractvalue {i32, i1} %t398, 1
  br i1 %t400, label %L338, label %L339, !prof !0
L338:
  br label %L269  ; arithmetic overflow
L339:
  %t404 = icmp sge i32 %t399, 1
  %t405 = icmp sle i32 %t399, 2147483647
  %t406 = and i1 %t404, %t405
  br i1 %t406, label %L341, label %L340, !prof !1
L340:
  br label %L269  ; bound check
L341:
  store i32 %t399, ptr %content_from_s12020  ; assignment
  ; [sparrow-http-multipart_scanning.adb:156:10]
  ; ASSIGN Head :=
  %t409 = getelementptr i8, ptr %t408, i64 0  ; field
  %t410 = load i32, ptr %place_s12019, !range !7
  store i32 %t410, ptr %t409
  %t411 = getelementptr i8, ptr %t408, i64 4  ; field
  %t412 = load i32, ptr %place_s12019, !range !7
  %t413 = add i32 0, 1
  %t415 = sub nsw i32 %t412, %t413  ; wrapping here is erroneous or impossible
  store i32 %t415, ptr %t411
  call void @llvm.memmove.p0.p0.i64(ptr %head_s12021, ptr %t408, i64 8, i1 false)
  br label %L325
L337:
  ; -- ELSE branch
  ; [sparrow-http-multipart_scanning.adb:158:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.418 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.418, ptr %ss.mark.417
  ; [sparrow-http-multipart_scanning.adb:159:13]
  ; CONST Head_End : i32
  ; apply Find (function)
  ; apply Data (symbol)
  %t419 = load {ptr, ptr}, ptr %data_s12016
  %a.data.420 = extractvalue {ptr, ptr} %t419, 0
  %a.bounds.421 = extractvalue {ptr, ptr} %t419, 1
  %a1.first.addr.422 = getelementptr inbounds i32, ptr %a.bounds.421, i32 0
  %a1.first.423 = load i32, ptr %a1.first.addr.422
  %a1.last.addr.424 = getelementptr inbounds i32, ptr %a.bounds.421, i32 1
  %a1.last.425 = load i32, ptr %a1.last.addr.424
  %t426 = load i32, ptr %place_s12019, !range !7
  %t428 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.429 = extractvalue {ptr, ptr} %t428, 1
  %a1.last.addr.430 = getelementptr inbounds i32, ptr %a.bounds.429, i32 1
  %a1.last.431 = load i32, ptr %a1.last.addr.430
  %t432 = icmp slt i32 %t426, %a1.first.423
  %t433 = icmp sgt i32 %t426, %a1.last.425
  %t434 = or i1 %t432, %t433
  %t435 = icmp slt i32 %a1.last.431, %a1.first.423
  %t436 = or i1 %t434, %t435
  %t437 = icmp sgt i32 %a1.last.431, %a1.last.425
  %t438 = or i1 %t436, %t437
  %t439 = icmp sle i32 %t426, %a1.last.431
  %t440 = and i1 %t438, %t439
  br i1 %t440, label %L342, label %L343, !prof !0
L342:
  br label %L269  ; slice bound outside array
L343:
  %t441 = sub i32 %t426, %a1.first.423
  %slice.data.442 = getelementptr inbounds [1 x i8], ptr %a.data.420, i32 %t441  ; &A (slice'FIRST)
  %a1.first.addr.444 = getelementptr inbounds i32, ptr %a.bounds.slot.443, i32 0
  store i32 %t426, ptr %a1.first.addr.444
  %a1.last.addr.445 = getelementptr inbounds i32, ptr %a.bounds.slot.443, i32 1
  store i32 %a1.last.431, ptr %a1.last.addr.445
  %fat.data.446 = insertvalue {ptr, ptr} undef, ptr %slice.data.442, 0
  %fat.447 = insertvalue {ptr, ptr} %fat.data.446, ptr %a.bounds.slot.443, 1
  %t448 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %t449 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %a.bounds.450 = extractvalue {ptr, ptr} %t448, 1
  %a1.first.addr.451 = getelementptr inbounds i32, ptr %a.bounds.450, i32 0
  %a1.first.452 = load i32, ptr %a1.first.addr.451
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.450, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %a.data.455 = extractvalue {ptr, ptr} %t448, 0
  %a.bounds.456 = extractvalue {ptr, ptr} %t449, 1
  %a1.first.addr.457 = getelementptr inbounds i32, ptr %a.bounds.456, i32 0
  %a1.first.458 = load i32, ptr %a1.first.addr.457
  %a1.last.addr.459 = getelementptr inbounds i32, ptr %a.bounds.456, i32 1
  %a1.last.460 = load i32, ptr %a1.last.addr.459
  %a.data.461 = extractvalue {ptr, ptr} %t449, 0
  %t462 = sext i32 %a1.first.452 to i64
  %t463 = sext i32 %a1.last.454 to i64
  %t464 = sub i64 %t463, %t462
  %t465 = add i64 %t464, 1
  %t466 = icmp sgt i64 %t462, %t463
  %t467 = select i1 %t466, i64 0, i64 %t465
  %t468 = sext i32 %a1.first.458 to i64
  %t469 = sext i32 %a1.last.460 to i64
  %t470 = sub i64 %t469, %t468
  %t471 = add i64 %t470, 1
  %t472 = icmp sgt i64 %t468, %t469
  %t473 = select i1 %t472, i64 0, i64 %t471
  %t474 = add i64 %t467, %t473
  %t475 = icmp eq i64 %t467, 0
  %t476 = select i1 %t475, i32 %a1.first.458, i32 %a1.first.452  ; result low (null-left → right's low)
  %t477 = sext i32 %t476 to i64
  %t478 = add i64 %t477, %t474
  %t479 = sub i64 %t478, 1  ; low + total_len - 1
  %t480 = sext i32 %a1.last.460 to i64
  %t481 = select i1 %t475, i64 %t480, i64 %t479  ; result high (null-left → right's high)
  %t482 = icmp ne i64 %t474, 0
  %t484 = sext i32 2147483647 to i64
  %t485 = icmp sgt i64 %t481, %t484
  %t486 = and i1 %t485, %t482  ; upper-bound check (non-null result)
  br i1 %t486, label %L344, label %L345, !prof !0
L344:
  br label %L269  ; catenation result upper bound exceeds index subtype
L345:
  %a.block.bytes = add i64 %t474, 8  ; bounds and elements together
  %a.bounds.488 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.489 = getelementptr i8, ptr %a.bounds.488, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.489, ptr %a.data.455, i64 %t467, i1 false)
  %t490 = getelementptr i8, ptr %a.data.489, i64 %t467
  call void @llvm.memcpy.p0.p0.i64(ptr %t490, ptr %a.data.461, i64 %t473, i1 false)
  %t491 = trunc i64 %t481 to i32
  %a1.first.addr.492 = getelementptr inbounds i32, ptr %a.bounds.488, i32 0
  store i32 %t476, ptr %a1.first.addr.492
  %a1.last.addr.493 = getelementptr inbounds i32, ptr %a.bounds.488, i32 1
  store i32 %t491, ptr %a1.last.addr.493
  %fat.data.494 = insertvalue {ptr, ptr} undef, ptr %a.data.489, 0
  %fat.495 = insertvalue {ptr, ptr} %fat.data.494, ptr %a.bounds.488, 1
  %t496 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.447, {ptr, ptr} %fat.495)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t496, ptr %head_end_s12022
  ; [sparrow-http-multipart_scanning.adb:161:13]
  ; IF statement
  ; -- evaluate condition
  %t497 = load i32, ptr %head_end_s12022, !range !8
  %t498 = add i32 0, 0
  %t499 = icmp eq i32 %t497, %t498
  %t500 = zext i1 %t499 to i8
  %t501 = icmp ne i8 %t500, 0
  br i1 %t501, label %L347, label %L348  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L347:
  ; [sparrow-http-multipart_scanning.adb:162:16]
  ; RETURN from Next_Part
  %t503 = getelementptr i8, ptr %t502, i64 0  ; field
  store i8 2, ptr %t503
  %t505 = getelementptr i8, ptr %t502, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t505, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t507 = getelementptr i8, ptr %t502, i64 9  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t507, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t509 = getelementptr i8, ptr %t502, i64 17  ; field
  %t510 = add i32 0, 1
  %t513 = icmp sge i32 %t510, 1
  %t514 = icmp sle i32 %t510, 2147483647
  %t515 = and i1 %t513, %t514
  br i1 %t515, label %L350, label %L349, !prof !1
L349:
  br label %L269  ; bound check
L350:
  store i32 %t510, ptr %t509
  %t516 = load i168, ptr %t502, align 1  ; the result travels in registers
  %ss.mark.held.517 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.517)  ; leaving every secondary stack master
  ret i168 %t516
L348:
  br label %L346
  ; -- END IF
L346:
  ; [sparrow-http-multipart_scanning.adb:164:13]
  ; ASSIGN Content_From :=
  %t518 = load i32, ptr %head_end_s12022, !range !8
  %t519 = add i32 0, 4
  %t521 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t518, i32 %t519)
  %t522 = extractvalue {i32, i1} %t521, 0
  %t523 = extractvalue {i32, i1} %t521, 1
  br i1 %t523, label %L351, label %L352, !prof !0
L351:
  br label %L269  ; arithmetic overflow
L352:
  %t527 = icmp sge i32 %t522, 1
  %t528 = icmp sle i32 %t522, 2147483647
  %t529 = and i1 %t527, %t528
  br i1 %t529, label %L354, label %L353, !prof !1
L353:
  br label %L269  ; bound check
L354:
  store i32 %t522, ptr %content_from_s12020  ; assignment
  ; [sparrow-http-multipart_scanning.adb:165:13]
  ; ASSIGN Head :=
  %t532 = getelementptr i8, ptr %t531, i64 0  ; field
  %t533 = load i32, ptr %place_s12019, !range !7
  store i32 %t533, ptr %t532
  %t534 = getelementptr i8, ptr %t531, i64 4  ; field
  %t535 = load i32, ptr %head_end_s12022, !range !8
  %t536 = add i32 0, 1
  %t538 = sub nsw i32 %t535, %t536  ; wrapping here is erroneous or impossible
  store i32 %t538, ptr %t534
  call void @llvm.memmove.p0.p0.i64(ptr %head_s12021, ptr %t531, i64 8, i1 false)
  %ss.mark.held.540 = load { ptr, i64, i64 }, ptr %ss.mark.417
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.540)  ; secondary stack master left
  br label %L325
  ; -- END IF
L325:
  ; [sparrow-http-multipart_scanning.adb:168:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.542 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.542, ptr %ss.mark.541
  ; [sparrow-http-multipart_scanning.adb:169:10]
  ; CONST Content_End : i32
  ; apply Find (function)
  ; apply Data (symbol)
  %t543 = load {ptr, ptr}, ptr %data_s12016
  %a.data.544 = extractvalue {ptr, ptr} %t543, 0
  %a.bounds.545 = extractvalue {ptr, ptr} %t543, 1
  %a1.first.addr.546 = getelementptr inbounds i32, ptr %a.bounds.545, i32 0
  %a1.first.547 = load i32, ptr %a1.first.addr.546
  %a1.last.addr.548 = getelementptr inbounds i32, ptr %a.bounds.545, i32 1
  %a1.last.549 = load i32, ptr %a1.last.addr.548
  %t550 = load i32, ptr %content_from_s12020
  %t552 = load {ptr, ptr}, ptr %data_s12016
  %a.bounds.553 = extractvalue {ptr, ptr} %t552, 1
  %a1.last.addr.554 = getelementptr inbounds i32, ptr %a.bounds.553, i32 1
  %a1.last.555 = load i32, ptr %a1.last.addr.554
  %t556 = icmp slt i32 %t550, %a1.first.547
  %t557 = icmp sgt i32 %t550, %a1.last.549
  %t558 = or i1 %t556, %t557
  %t559 = icmp slt i32 %a1.last.555, %a1.first.547
  %t560 = or i1 %t558, %t559
  %t561 = icmp sgt i32 %a1.last.555, %a1.last.549
  %t562 = or i1 %t560, %t561
  %t563 = icmp sle i32 %t550, %a1.last.555
  %t564 = and i1 %t562, %t563
  br i1 %t564, label %L355, label %L356, !prof !0
L355:
  br label %L269  ; slice bound outside array
L356:
  %t565 = sub i32 %t550, %a1.first.547
  %slice.data.566 = getelementptr inbounds [1 x i8], ptr %a.data.544, i32 %t565  ; &A (slice'FIRST)
  %a1.first.addr.568 = getelementptr inbounds i32, ptr %a.bounds.slot.567, i32 0
  store i32 %t550, ptr %a1.first.addr.568
  %a1.last.addr.569 = getelementptr inbounds i32, ptr %a.bounds.slot.567, i32 1
  store i32 %a1.last.555, ptr %a1.last.addr.569
  %fat.data.570 = insertvalue {ptr, ptr} undef, ptr %slice.data.566, 0
  %fat.571 = insertvalue {ptr, ptr} %fat.data.570, ptr %a.bounds.slot.567, 1
  %t572 = load {ptr, ptr}, ptr @sparrow__http__multipart_scanning__crlf
  %t573 = load {ptr, ptr}, ptr %marker_s12017
  %a.bounds.574 = extractvalue {ptr, ptr} %t572, 1
  %a1.first.addr.575 = getelementptr inbounds i32, ptr %a.bounds.574, i32 0
  %a1.first.576 = load i32, ptr %a1.first.addr.575
  %a1.last.addr.577 = getelementptr inbounds i32, ptr %a.bounds.574, i32 1
  %a1.last.578 = load i32, ptr %a1.last.addr.577
  %a.data.579 = extractvalue {ptr, ptr} %t572, 0
  %a.bounds.580 = extractvalue {ptr, ptr} %t573, 1
  %a1.first.addr.581 = getelementptr inbounds i32, ptr %a.bounds.580, i32 0
  %a1.first.582 = load i32, ptr %a1.first.addr.581
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %a.bounds.580, i32 1
  %a1.last.584 = load i32, ptr %a1.last.addr.583
  %a.data.585 = extractvalue {ptr, ptr} %t573, 0
  %t586 = sext i32 %a1.first.576 to i64
  %t587 = sext i32 %a1.last.578 to i64
  %t588 = sub i64 %t587, %t586
  %t589 = add i64 %t588, 1
  %t590 = icmp sgt i64 %t586, %t587
  %t591 = select i1 %t590, i64 0, i64 %t589
  %t592 = sext i32 %a1.first.582 to i64
  %t593 = sext i32 %a1.last.584 to i64
  %t594 = sub i64 %t593, %t592
  %t595 = add i64 %t594, 1
  %t596 = icmp sgt i64 %t592, %t593
  %t597 = select i1 %t596, i64 0, i64 %t595
  %t598 = add i64 %t591, %t597
  %t599 = icmp eq i64 %t591, 0
  %t600 = select i1 %t599, i32 %a1.first.582, i32 %a1.first.576  ; result low (null-left → right's low)
  %t601 = sext i32 %t600 to i64
  %t602 = add i64 %t601, %t598
  %t603 = sub i64 %t602, 1  ; low + total_len - 1
  %t604 = sext i32 %a1.last.584 to i64
  %t605 = select i1 %t599, i64 %t604, i64 %t603  ; result high (null-left → right's high)
  %t606 = icmp ne i64 %t598, 0
  %t608 = sext i32 2147483647 to i64
  %t609 = icmp sgt i64 %t605, %t608
  %t610 = and i1 %t609, %t606  ; upper-bound check (non-null result)
  br i1 %t610, label %L357, label %L358, !prof !0
L357:
  br label %L269  ; catenation result upper bound exceeds index subtype
L358:
  %a.block.bytes.611 = add i64 %t598, 8  ; bounds and elements together
  %a.bounds.612 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.611)
  %a.data.613 = getelementptr i8, ptr %a.bounds.612, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.613, ptr %a.data.579, i64 %t591, i1 false)
  %t614 = getelementptr i8, ptr %a.data.613, i64 %t591
  call void @llvm.memcpy.p0.p0.i64(ptr %t614, ptr %a.data.585, i64 %t597, i1 false)
  %t615 = trunc i64 %t605 to i32
  %a1.first.addr.616 = getelementptr inbounds i32, ptr %a.bounds.612, i32 0
  store i32 %t600, ptr %a1.first.addr.616
  %a1.last.addr.617 = getelementptr inbounds i32, ptr %a.bounds.612, i32 1
  store i32 %t615, ptr %a1.last.addr.617
  %fat.data.618 = insertvalue {ptr, ptr} undef, ptr %a.data.613, 0
  %fat.619 = insertvalue {ptr, ptr} %fat.data.618, ptr %a.bounds.612, 1
  %t620 = call i32 @sparrow__http__multipart_scanning__find_s3374516824({ptr, ptr} %fat.571, {ptr, ptr} %fat.619)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t620, ptr %content_end_s12023
  ; [sparrow-http-multipart_scanning.adb:171:10]
  ; IF statement
  ; -- evaluate condition
  %t621 = load i32, ptr %content_end_s12023, !range !8
  %t622 = add i32 0, 0
  %t623 = icmp eq i32 %t621, %t622
  %t624 = zext i1 %t623 to i8
  %t625 = icmp ne i8 %t624, 0
  br i1 %t625, label %L360, label %L361  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L360:
  ; [sparrow-http-multipart_scanning.adb:172:13]
  ; RETURN from Next_Part
  %t627 = getelementptr i8, ptr %t626, i64 0  ; field
  store i8 2, ptr %t627
  %t629 = getelementptr i8, ptr %t626, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t629, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t631 = getelementptr i8, ptr %t626, i64 9  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t631, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t633 = getelementptr i8, ptr %t626, i64 17  ; field
  %t634 = add i32 0, 1
  %t637 = icmp sge i32 %t634, 1
  %t638 = icmp sle i32 %t634, 2147483647
  %t639 = and i1 %t637, %t638
  br i1 %t639, label %L363, label %L362, !prof !1
L362:
  br label %L269  ; bound check
L363:
  store i32 %t634, ptr %t633
  %t640 = load i168, ptr %t626, align 1  ; the result travels in registers
  %ss.mark.held.641 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.641)  ; leaving every secondary stack master
  ret i168 %t640
L361:
  br label %L359
  ; -- END IF
L359:
  ; [sparrow-http-multipart_scanning.adb:174:10]
  ; RETURN from Next_Part
  %t643 = getelementptr i8, ptr %t642, i64 0  ; field
  store i8 0, ptr %t643
  %t645 = getelementptr i8, ptr %t642, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t645, ptr %head_s12021, i64 8, i1 false)
  %t647 = getelementptr i8, ptr %t642, i64 9  ; field
  %t648 = getelementptr i8, ptr %t647, i64 0  ; field
  %t649 = load i32, ptr %content_from_s12020
  store i32 %t649, ptr %t648
  %t650 = getelementptr i8, ptr %t647, i64 4  ; field
  %t651 = load i32, ptr %content_end_s12023, !range !8
  %t652 = add i32 0, 1
  %t654 = sub nsw i32 %t651, %t652  ; wrapping here is erroneous or impossible
  store i32 %t654, ptr %t650
  %t655 = getelementptr i8, ptr %t642, i64 17  ; field
  %t656 = load i32, ptr %content_end_s12023, !range !8
  %t657 = add i32 0, 2
  %t659 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t656, i32 %t657)
  %t660 = extractvalue {i32, i1} %t659, 0
  %t661 = extractvalue {i32, i1} %t659, 1
  br i1 %t661, label %L364, label %L365, !prof !0
L364:
  br label %L269  ; arithmetic overflow
L365:
  %t664 = icmp sge i32 %t660, 1
  %t665 = icmp sle i32 %t660, 2147483647
  %t666 = and i1 %t664, %t665
  br i1 %t666, label %L367, label %L366, !prof !1
L366:
  br label %L269  ; bound check
L367:
  store i32 %t660, ptr %t655
  %t667 = load i168, ptr %t642, align 1  ; the result travels in registers
  %ss.mark.held.668 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.668)  ; leaving every secondary stack master
  ret i168 %t667
}


; Package body elaboration
define void @sparrow__http__multipart_scanning___elab() {
entry:
  %t11 = alloca i8
  %t20 = alloca i8
  ; elaborate Max_Index
  %t5 = add i32 0, 2147483647  ; Last'LAST
  %t6 = add i32 0, 8
  %t8 = sub nsw i32 %t5, %t6  ; wrapping here is erroneous or impossible
  store i32 %t8, ptr @sparrow__http__multipart_scanning__max_index
  ; elaborate CRLF
  store i8 13, ptr %t11
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd11, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t20
  %fat.data.21 = insertvalue {ptr, ptr} undef, ptr %t20, 0
  %fat.22 = insertvalue {ptr, ptr} %fat.data.21, ptr @.bnd12, 1
  %a.bounds.23 = extractvalue {ptr, ptr} %fat.22, 1
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %a.bounds.23, i32 0
  %a1.first.25 = load i32, ptr %a1.first.addr.24
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.23, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %a.data.28 = extractvalue {ptr, ptr} %fat.22, 0
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = sext i32 %a1.first.25 to i64
  %t36 = sext i32 %a1.last.27 to i64
  %t37 = sub i64 %t36, %t35
  %t38 = add i64 %t37, 1
  %t39 = icmp sgt i64 %t35, %t36
  %t40 = select i1 %t39, i64 0, i64 %t38
  %t41 = add i64 %t34, %t40
  %t43 = sext i32 1 to i64
  %t44 = add i64 %t43, %t41
  %t45 = sub i64 %t44, 1  ; low + total_len - 1
  %t46 = icmp ne i64 %t41, 0
  %t48 = sext i32 2147483647 to i64
  %t49 = icmp sgt i64 %t45, %t48
  %t50 = and i1 %t49, %t46  ; upper-bound check (non-null result)
  br i1 %t50, label %L370, label %L371, !prof !0
L370:
  br label %L372
L372:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t51)  ; catenation result upper bound exceeds index subtype
  unreachable
L371:
  %a.block.bytes = add i64 %t41, 8  ; bounds and elements together
  %a.bounds.53 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.54 = getelementptr i8, ptr %a.bounds.53, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.54, ptr %a.data, i64 %t34, i1 false)
  %t55 = getelementptr i8, ptr %a.data.54, i64 %t34
  call void @llvm.memcpy.p0.p0.i64(ptr %t55, ptr %a.data.28, i64 %t40, i1 false)
  %t56 = trunc i64 %t45 to i32
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.53, i32 0
  store i32 1, ptr %a1.first.addr.57
  %a1.last.addr.58 = getelementptr inbounds i32, ptr %a.bounds.53, i32 1
  store i32 %t56, ptr %a1.last.addr.58
  %fat.data.59 = insertvalue {ptr, ptr} undef, ptr %a.data.54, 0
  %fat.60 = insertvalue {ptr, ptr} %fat.data.59, ptr %a.bounds.53, 1
  %a.bounds.61 = extractvalue {ptr, ptr} %fat.60, 1
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.63 = load i32, ptr %a1.first.addr.62
  %a1.last.addr.64 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.65 = load i32, ptr %a1.last.addr.64
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.61, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.61, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t70 = sext i32 %a1.first.67 to i64
  %t71 = sext i32 %a1.last.69 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %t76 = call ptr @__ada_allocate (i64 %t75)
  %a.data.77 = extractvalue {ptr, ptr} %fat.60, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t76, ptr %a.data.77, i64 %t75, i1 false)
  %t78 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %t78, i32 0
  store i32 %a1.first.63, ptr %a1.first.addr.79
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %t78, i32 1
  store i32 %a1.last.65, ptr %a1.last.addr.80
  %fat.data.81 = insertvalue {ptr, ptr} undef, ptr %t76, 0
  %fat.82 = insertvalue {ptr, ptr} %fat.data.81, ptr %t78, 1
  store {ptr, ptr} %fat.82, ptr @sparrow__http__multipart_scanning__crlf
  store i1 true, ptr @sparrow__http__multipart_scanning__find_s3374516824.elab  ; Find body elaborated
  store i1 true, ptr @sparrow__http__multipart_scanning__parameter_s3594794341.elab  ; Parameter body elaborated
  store i1 true, ptr @sparrow__http__multipart_scanning__read_head_s3105636144.elab  ; Read_Head body elaborated
  store i1 true, ptr @sparrow__http__multipart_scanning__next_part_s3059102857.elab  ; Next_Part body elaborated
  store i1 true, ptr @sparrow__http__multipart_scanning.elab  ; Multipart_Scanning body elaborated
  ret void
}


; String constants
@sparrow__http__multipart_scanning.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__find_s3374516824.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__parameter_s3594794341.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__read_head_s3105636144.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__next_part_s3059102857.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__lower_s3252237061.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__same_folded_s3429916118.elab = linkonce_odr global i1 false
@sparrow__http__multipart_scanning__trimmed_s2446884453.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c";", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"=", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [1 x i8] c"\22", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [1 x i8] c";", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__http__multipart_scanning__base_name_s4272250883.elab = linkonce_odr global i1 false
@.str5 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [19 x i8] c"content-disposition", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 19]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [12 x i8] c"content-type", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 12]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [4 x i8] c"name", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [8 x i8] c"filename", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [2 x i8] c"--", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L794, label %L793, !prof !1  ; stack extent probe
L793:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L794
L794:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L796, label %L795, !prof !1
L795:
  br label %L797
L797:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L796:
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
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd52, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  store i8 10, ptr %t16
  %fat.data.17 = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat.18 = insertvalue {ptr, ptr} %fat.data.17, ptr @.bnd53, 1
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
  br i1 %t46, label %L881, label %L882, !prof !0
L881:
  br label %L883
L883:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; catenation result upper bound exceeds index subtype
  unreachable
L882:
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
  br i1 %t87, label %L885, label %L884, !prof !1
L884:
  br label %L883  ; bound check
L885:
  store i32 %t82, ptr %t81
  %t88 = getelementptr i8, ptr %t80, i64 4  ; field
  %t89 = add i32 0, 0
  %t92 = icmp sge i32 %t89, 0
  %t93 = icmp sle i32 %t89, 2147483647
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L887, label %L886, !prof !1
L886:
  br label %L883  ; bound check
L887:
  store i32 %t89, ptr %t88
  %t95 = getelementptr i8, ptr %t80, i64 8  ; field
  %t96 = add i32 0, 0
  %t99 = icmp sge i32 %t96, 0
  %t100 = icmp sle i32 %t96, 2147483647
  %t101 = and i1 %t99, %t100
  br i1 %t101, label %L889, label %L888, !prof !1
L888:
  br label %L883  ; bound check
L889:
  store i32 %t96, ptr %t95
  %t102 = getelementptr i8, ptr %t80, i64 12  ; field
  %t103 = add i32 0, 0
  %t106 = icmp sge i32 %t103, 0
  %t107 = icmp sle i32 %t103, 2147483647
  %t108 = and i1 %t106, %t107
  br i1 %t108, label %L891, label %L890, !prof !1
L890:
  br label %L883  ; bound check
L891:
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
  br i1 %t139, label %L893, label %L892, !prof !1
L892:
  br label %L883  ; bound check
L893:
  store i32 %t134, ptr %t133
  store i1 true, ptr @sparrow__http__reason_phrase_s2642498028.elab  ; Reason_Phrase body elaborated
  store i1 true, ptr @sparrow__http.elab  ; Http body elaborated
  ret void
}


; String constants
@sparrow__http.elab = linkonce_odr global i1 false
@sparrow__http__reason_phrase_s2642498028.elab = linkonce_odr global i1 false
@.bnd52 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd53 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


@sparrow__encoding__empty = external global [8 x i8]  ; SEPARATE-boundary data
!7 = !{i32 1, i32 -2147483648}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i8 0, i8 2}
!10 = !{i8 0, i8 3}
!11 = !{i16 100, i16 600}
