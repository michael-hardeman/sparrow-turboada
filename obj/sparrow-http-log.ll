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
@__exc.sparrow__crypto__crypto_error = linkonce_odr constant [28 x i8] c"SPARROW.CRYPTO.CRYPTO_ERROR\00"
@__exc.sparrow__http__routers__too_many_routes = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.TOO_MANY_ROUTES\00"
@__exc.sparrow__http__routers__invalid_pattern = linkonce_odr constant [37 x i8] c"SPARROW.HTTP.ROUTERS.INVALID_PATTERN\00"



; External Ada subprogram declarations
declare i8 @sparrow__crypto__constant_time_equal_s3429916118({ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr})
declare void @sparrow__crypto__random__fill_s2428157781(ptr nonnull)
declare void @sparrow__crypto__random__token_s2159667787(i32, ptr nonnull, ptr nonnull dereferenceable(4))
declare i8 @sparrow__http__requests__verb_s3552537293(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__path_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__query_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__header_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_header_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_content_type_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__content_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__body_streamed_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_nodes_s2351373030(ptr nonnull readonly dereferenceable(1651))
declare i32 @sparrow__http__requests__json_text_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__parse_json_s2794339464(ptr nonnull readonly dereferenceable(1651), ptr nonnull, ptr nonnull readonly dereferenceable(1))
declare {ptr, ptr} @sparrow__http__requests__parameter_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare i8 @sparrow__http__requests__has_query_value_s3153714850(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_value_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__cookie_s3369096171(ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__parameter_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__query_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare {ptr, ptr} @sparrow__http__requests__form_text_s3093971737(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, {ptr, ptr})
declare i64 @sparrow__http__requests__integer_parameter_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare i64 @sparrow__http__requests__integer_query_s3061895435(ptr nonnull readonly dereferenceable(1651), {ptr, ptr}, i64)
declare ptr @sparrow__http__requests__context_s4248556584(ptr nonnull readonly dereferenceable(1651))
declare i16 @sparrow__http__requests__worker_s3755308694(ptr nonnull readonly dereferenceable(1651))
declare i64 @sparrow__http__requests__now_s2724145426(ptr nonnull readonly dereferenceable(1651))
declare i128 @sparrow__http__requests__connection_s3804695972(ptr nonnull readonly dereferenceable(1651))
declare ptr @sparrow__http__requests__trace_s2548968521(ptr nonnull readonly dereferenceable(1651))
declare {ptr, ptr} @sparrow__http__requests__client_address_s3234271069(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__set_context_s2828936454(ptr nonnull dereferenceable(1651), ptr nonnull readonly dereferenceable(159))
declare void @sparrow__http__requests__load_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__load_head_s3113256782(ptr nonnull dereferenceable(1651), ptr nonnull dereferenceable(21), ptr nonnull dereferenceable(1))
declare void @sparrow__http__requests__set_client_address_s4140445691(ptr nonnull dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__requests__set_streamed_s3796603901(ptr nonnull dereferenceable(1651))
declare void @sparrow__http__requests__add_parameter_s3052421905(ptr nonnull dereferenceable(1651), {ptr, ptr}, ptr nonnull readonly dereferenceable(8))
declare i32 @sparrow__http__requests__path_first_s4013837098(ptr nonnull readonly dereferenceable(1651))
declare i8 @sparrow__http__requests__is_empty_s3092824268(ptr nonnull readonly dereferenceable(1651))
declare void @sparrow__http__requests__free_s3796603901(ptr nonnull dereferenceable(1651))
declare i64 @sparrow__http__spans__now_s2894663203()
declare void @sparrow__http__spans__set_exporter_s2775160702({ptr, ptr}, double)
declare i8 @sparrow__http__spans__recording_s3439844926(ptr nonnull readonly dereferenceable(133))
declare void @sparrow__http__spans__start_s3539067599(i32, ptr, ptr nonnull readonly dereferenceable(1651), {ptr, ptr})
declare void @sparrow__http__spans__start_s2430184330(i32, ptr, ptr nonnull readonly dereferenceable(159), {ptr, ptr})
declare void @sparrow__http__spans__fail_s3272316229(ptr nonnull dereferenceable(932))
declare ptr @sparrow__http__spans__context_s4276835208(ptr nonnull readonly dereferenceable(932))
declare i8 @sparrow__http__spans__sampled_by_ratio_s3862502820({ptr, ptr})
declare void @sparrow__http__spans__finish_s3734746384(ptr nonnull readonly dereferenceable(768))
declare void @sparrow__http__spans__put_s4114229120(ptr nonnull, ptr nonnull dereferenceable(4), {ptr, ptr})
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

  ; [sparrow-http-log.ads:23:4]
  ; CONST No_Fields : {ptr, ptr}
@sparrow__http__log__no_fields = global {ptr, ptr} zeroinitializer, align 4

; ============================================================
; FUNCTION Request_Id
  ; [sparrow-http-log.adb:10:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr nonnull readonly dereferenceable(133) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %trace_s12581 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:10:72]
  ; RETURN from Request_Id
  %t6 = getelementptr i8, ptr %trace_s12581, i64 65  ; field
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %trace_s12581, i64 129  ; field
  %t10 = load i32, ptr %t9  ; .Id_Length
  %t13 = icmp slt i32 %t7, 1
  %t14 = icmp sgt i32 %t7, 64
  %t15 = or i1 %t13, %t14
  %t16 = icmp slt i32 %t10, 1
  %t17 = or i1 %t15, %t16
  %t18 = icmp sgt i32 %t10, 64
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %t7, %t10
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; slice bound outside array
  unreachable
L4:
  %t23 = sub i32 %t7, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t6, i32 %t23  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t7, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t10, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.34
  %t36 = sext i32 %a1.first to i64
  %t37 = sext i32 %a1.last to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %a.block.bytes = add i64 %t42, 8  ; bounds and elements together
  %a.bounds.44 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.45 = getelementptr i8, ptr %a.bounds.44, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.44, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.45, ptr %a.data, i64 %t42, i1 false)
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %a.data.45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr %a.bounds.44, 1
  ret {ptr, ptr} %fat.47
}


; ============================================================
; FUNCTION Request_Id
  ; [sparrow-http-log.adb:11:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__request_id_s3418849640(ptr nonnull readonly dereferenceable(159) %p0) inlinehint {
entry:
  %context_s12582 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:11:78]
  ; RETURN from Request_Id
  ; apply Request_Id (function)
  %t6 = getelementptr i8, ptr %context_s12582, i64 26  ; field
  %t7 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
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
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Request_Id
  ; [sparrow-http-log.adb:12:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__request_id_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L9, label %L8, !prof !1  ; stack extent probe
L8:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L9
L9:
  %request_s12583 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:12:75]
  ; RETURN from Request_Id
  ; apply Request_Id (function)
  ; apply Trace (function)
  %t6 = call ptr @sparrow__http__requests__trace_s2548968521(ptr %request_s12583)
  %t7 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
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
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Trace_Id
  ; [sparrow-http-log.adb:13:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__trace_id_s2508887327(ptr nonnull readonly dereferenceable(133) %p0) inlinehint {
entry:
  %trace_s12584 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:13:66]
  ; RETURN from Trace_Id
  %t6 = getelementptr i8, ptr %trace_s12584, i64 0  ; field
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %t21 = mul i64 %t20, 1
  %a.block.bytes = add i64 %t21, 8  ; bounds and elements together
  %a.bounds.23 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.24 = getelementptr i8, ptr %a.bounds.23, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.23, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.24, ptr %a.data, i64 %t21, i1 false)
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %a.data.24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr %a.bounds.23, 1
  ret {ptr, ptr} %fat.26
}


; ============================================================
; FUNCTION Span_Id
  ; [sparrow-http-log.adb:14:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__span_id_s2508887327(ptr nonnull readonly dereferenceable(133) %p0) inlinehint {
entry:
  %trace_s12585 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:14:65]
  ; RETURN from Span_Id
  %t6 = getelementptr i8, ptr %trace_s12585, i64 32  ; field
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %t21 = mul i64 %t20, 1
  %a.block.bytes = add i64 %t21, 8  ; bounds and elements together
  %a.bounds.23 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.24 = getelementptr i8, ptr %a.bounds.23, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.23, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.24, ptr %a.data, i64 %t21, i1 false)
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %a.data.24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr %a.bounds.23, 1
  ret {ptr, ptr} %fat.26
}


; ============================================================
; FUNCTION Parent_Id
  ; [sparrow-http-log.adb:15:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__parent_id_s2508887327(ptr nonnull readonly dereferenceable(133) %p0) inlinehint {
entry:
  %trace_s12586 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:15:67]
  ; RETURN from Parent_Id
  %t6 = getelementptr i8, ptr %trace_s12586, i64 48  ; field
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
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
  %t21 = mul i64 %t20, 1
  %a.block.bytes = add i64 %t21, 8  ; bounds and elements together
  %a.bounds.23 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.24 = getelementptr i8, ptr %a.bounds.23, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.23, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.24, ptr %a.data, i64 %t21, i1 false)
  %fat.data.25 = insertvalue {ptr, ptr} undef, ptr %a.data.24, 0
  %fat.26 = insertvalue {ptr, ptr} %fat.data.25, ptr %a.bounds.23, 1
  ret {ptr, ptr} %fat.26
}


; ============================================================
; FUNCTION Trace_Fields
  ; [sparrow-http-log.adb:17:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr nonnull readonly dereferenceable(133) %p0) inlinehint {
entry:
  %t47 = alloca i1  ; whether the elements agree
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
  %trace_s12587 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:18:7]
  ; RETURN from Trace_Fields
  ; [sparrow-http-log.adb:18:7]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %trace_s12587, i64 129  ; field
  %t7 = load i32, ptr %t6  ; .Id_Length
  %t8 = add i32 0, 0
  %t9 = icmp eq i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L19, label %L20  ; IF expression condition
L19:
  %t12 = load {ptr, ptr}, ptr @sparrow__http__log__no_fields
  br label %L21
L21:
  br label %L18
L20:
  ; -- condition of arm #2
  ; apply Request_Id (function)
  %t14 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %trace_s12587)
  %t16 = getelementptr i8, ptr %trace_s12587, i64 0  ; field
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t16, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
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
  %a.bounds.30 = extractvalue {ptr, ptr} %fat, 1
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
  %t41 = icmp eq i64 %t29, %t40
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.data.43 = extractvalue {ptr, ptr} %fat, 0
  %t44 = icmp eq i64 %t29, 0
  %t45 = icmp eq i64 %t40, 0
  %t46 = and i1 %t44, %t45
  store i1 %t41, ptr %t47
  br i1 %t41, label %L22, label %L23
L22:
  %t48 = call i32 @memcmp (ptr %a.data, ptr %a.data.43, i64 %t29)
  %t49 = icmp eq i32 %t48, 0
  store i1 %t49, ptr %t47
  br label %L23
L23:
  %t50 = load i1, ptr %t47
  %t51 = or i1 %t46, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br i1 %t53, label %L24, label %L25  ; IF expression condition
L24:
  ; apply Field (function)
  %t54 = getelementptr [10 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %t54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr @.bnd5, 1
  ; apply Request_Id (function)
  %t58 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %trace_s12587)
  %t59 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.56, {ptr, ptr} %t58)
  br label %L26
L26:
  br label %L18
L25:
  ; apply Field (function)
  %t60 = getelementptr [10 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd6, 1
  ; apply Request_Id (function)
  %t64 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %trace_s12587)
  %t65 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.62, {ptr, ptr} %t64)
  ; apply Field (function)
  %t66 = getelementptr [8 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd7, 1
  %t70 = getelementptr i8, ptr %trace_s12587, i64 0  ; field
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t70, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd8, 1
  %t73 = call {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr} %fat.68, {ptr, ptr} %fat.72)
  %t74 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t65, {ptr, ptr} %t73)
  br label %L27
L27:
  br label %L18
L18:
  %t75 = phi {ptr, ptr} [ %t12, %L21 ], [ %t59, %L26 ], [ %t74, %L27 ]
  %a.data.76 = extractvalue {ptr, ptr} %t75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %t75, 1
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
  %t88 = mul i64 %t87, 1
  %a.block.bytes = add i64 %t88, 8  ; bounds and elements together
  %a.bounds.90 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.91 = getelementptr i8, ptr %a.bounds.90, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.90, ptr %a.bounds.77, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.91, ptr %a.data.76, i64 %t88, i1 false)
  %fat.data.92 = insertvalue {ptr, ptr} undef, ptr %a.data.91, 0
  %fat.93 = insertvalue {ptr, ptr} %fat.data.92, ptr %a.bounds.90, 1
  ret {ptr, ptr} %fat.93
}


; ============================================================
; PROCEDURE Debug
  ; [sparrow-http-log.adb:22:4]
; ============================================================
define void @sparrow__http__log__debug_s4110951024(ptr nonnull readonly dereferenceable(159) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12589 = alloca {ptr, ptr}
  %first_s12590 = alloca {ptr, ptr}
  %second_s12591 = alloca {ptr, ptr}
  %third_s12592 = alloca {ptr, ptr}
  %fourth_s12593 = alloca {ptr, ptr}
  %fifth_s12594 = alloca {ptr, ptr}
  %sixth_s12595 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L29, label %L28, !prof !1  ; stack extent probe
L28:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L29
L29:
  %context_s12588 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12589
  store {ptr, ptr} %p2, ptr %first_s12590
  store {ptr, ptr} %p3, ptr %second_s12591
  store {ptr, ptr} %p4, ptr %third_s12592
  store {ptr, ptr} %p5, ptr %fourth_s12593
  store {ptr, ptr} %p6, ptr %fifth_s12594
  store {ptr, ptr} %p7, ptr %sixth_s12595
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:27:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 0)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L31, label %L32  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L31:
  ; [sparrow-http-log.adb:28:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12589
  ; apply Trace_Fields (function)
  %t13 = getelementptr i8, ptr %context_s12588, i64 26  ; field
  %t14 = call {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr %t13)
  %t15 = load {ptr, ptr}, ptr %first_s12590
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %second_s12591
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %third_s12592
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %fourth_s12593
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  %t23 = load {ptr, ptr}, ptr %fifth_s12594
  %t24 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t22, {ptr, ptr} %t23)
  %t25 = load {ptr, ptr}, ptr %sixth_s12595
  %t26 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t24, {ptr, ptr} %t25)
  call void @sparrow__logs__log_s2918265702(i8 0, {ptr, ptr} %t11, {ptr, ptr} %t26)
  br label %L30
L32:
  br label %L30
  ; -- END IF
L30:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Info
  ; [sparrow-http-log.adb:33:4]
; ============================================================
define void @sparrow__http__log__info_s4110951024(ptr nonnull readonly dereferenceable(159) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12597 = alloca {ptr, ptr}
  %first_s12598 = alloca {ptr, ptr}
  %second_s12599 = alloca {ptr, ptr}
  %third_s12600 = alloca {ptr, ptr}
  %fourth_s12601 = alloca {ptr, ptr}
  %fifth_s12602 = alloca {ptr, ptr}
  %sixth_s12603 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L34, label %L33, !prof !1  ; stack extent probe
L33:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L34
L34:
  %context_s12596 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12597
  store {ptr, ptr} %p2, ptr %first_s12598
  store {ptr, ptr} %p3, ptr %second_s12599
  store {ptr, ptr} %p4, ptr %third_s12600
  store {ptr, ptr} %p5, ptr %fourth_s12601
  store {ptr, ptr} %p6, ptr %fifth_s12602
  store {ptr, ptr} %p7, ptr %sixth_s12603
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 1)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L36, label %L37  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L36:
  ; [sparrow-http-log.adb:39:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12597
  ; apply Trace_Fields (function)
  %t13 = getelementptr i8, ptr %context_s12596, i64 26  ; field
  %t14 = call {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr %t13)
  %t15 = load {ptr, ptr}, ptr %first_s12598
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %second_s12599
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %third_s12600
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %fourth_s12601
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  %t23 = load {ptr, ptr}, ptr %fifth_s12602
  %t24 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t22, {ptr, ptr} %t23)
  %t25 = load {ptr, ptr}, ptr %sixth_s12603
  %t26 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t24, {ptr, ptr} %t25)
  call void @sparrow__logs__log_s2918265702(i8 1, {ptr, ptr} %t11, {ptr, ptr} %t26)
  br label %L35
L37:
  br label %L35
  ; -- END IF
L35:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Warning
  ; [sparrow-http-log.adb:44:4]
; ============================================================
define void @sparrow__http__log__warning_s4110951024(ptr nonnull readonly dereferenceable(159) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12605 = alloca {ptr, ptr}
  %first_s12606 = alloca {ptr, ptr}
  %second_s12607 = alloca {ptr, ptr}
  %third_s12608 = alloca {ptr, ptr}
  %fourth_s12609 = alloca {ptr, ptr}
  %fifth_s12610 = alloca {ptr, ptr}
  %sixth_s12611 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L39, label %L38, !prof !1  ; stack extent probe
L38:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L39
L39:
  %context_s12604 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12605
  store {ptr, ptr} %p2, ptr %first_s12606
  store {ptr, ptr} %p3, ptr %second_s12607
  store {ptr, ptr} %p4, ptr %third_s12608
  store {ptr, ptr} %p5, ptr %fourth_s12609
  store {ptr, ptr} %p6, ptr %fifth_s12610
  store {ptr, ptr} %p7, ptr %sixth_s12611
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:49:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 2)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L41, label %L42  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L41:
  ; [sparrow-http-log.adb:50:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12605
  ; apply Trace_Fields (function)
  %t13 = getelementptr i8, ptr %context_s12604, i64 26  ; field
  %t14 = call {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr %t13)
  %t15 = load {ptr, ptr}, ptr %first_s12606
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %second_s12607
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %third_s12608
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %fourth_s12609
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  %t23 = load {ptr, ptr}, ptr %fifth_s12610
  %t24 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t22, {ptr, ptr} %t23)
  %t25 = load {ptr, ptr}, ptr %sixth_s12611
  %t26 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t24, {ptr, ptr} %t25)
  call void @sparrow__logs__log_s2918265702(i8 2, {ptr, ptr} %t11, {ptr, ptr} %t26)
  br label %L40
L42:
  br label %L40
  ; -- END IF
L40:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Error
  ; [sparrow-http-log.adb:55:4]
; ============================================================
define void @sparrow__http__log__error_s4110951024(ptr nonnull readonly dereferenceable(159) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12613 = alloca {ptr, ptr}
  %first_s12614 = alloca {ptr, ptr}
  %second_s12615 = alloca {ptr, ptr}
  %third_s12616 = alloca {ptr, ptr}
  %fourth_s12617 = alloca {ptr, ptr}
  %fifth_s12618 = alloca {ptr, ptr}
  %sixth_s12619 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L44, label %L43, !prof !1  ; stack extent probe
L43:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L44
L44:
  %context_s12612 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12613
  store {ptr, ptr} %p2, ptr %first_s12614
  store {ptr, ptr} %p3, ptr %second_s12615
  store {ptr, ptr} %p4, ptr %third_s12616
  store {ptr, ptr} %p5, ptr %fourth_s12617
  store {ptr, ptr} %p6, ptr %fifth_s12618
  store {ptr, ptr} %p7, ptr %sixth_s12619
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:60:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Enabled (function)
  %t8 = call i8 @sparrow__logs__enabled_s2965963150(i8 3)
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L46, label %L47  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L46:
  ; [sparrow-http-log.adb:61:10]
  ; CALL Log
  ; apply Log (procedure)
  %t11 = load {ptr, ptr}, ptr %message_s12613
  ; apply Trace_Fields (function)
  %t13 = getelementptr i8, ptr %context_s12612, i64 26  ; field
  %t14 = call {ptr, ptr} @sparrow__http__log__trace_fields_s3377647774(ptr %t13)
  %t15 = load {ptr, ptr}, ptr %first_s12614
  %t16 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t14, {ptr, ptr} %t15)
  %t17 = load {ptr, ptr}, ptr %second_s12615
  %t18 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t16, {ptr, ptr} %t17)
  %t19 = load {ptr, ptr}, ptr %third_s12616
  %t20 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t18, {ptr, ptr} %t19)
  %t21 = load {ptr, ptr}, ptr %fourth_s12617
  %t22 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t20, {ptr, ptr} %t21)
  %t23 = load {ptr, ptr}, ptr %fifth_s12618
  %t24 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t22, {ptr, ptr} %t23)
  %t25 = load {ptr, ptr}, ptr %sixth_s12619
  %t26 = call {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr} %t24, {ptr, ptr} %t25)
  call void @sparrow__logs__log_s2918265702(i8 3, {ptr, ptr} %t11, {ptr, ptr} %t26)
  br label %L45
L47:
  br label %L45
  ; -- END IF
L45:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Debug
  ; [sparrow-http-log.adb:66:4]
; ============================================================
define void @sparrow__http__log__debug_s2184953789(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12621 = alloca {ptr, ptr}
  %first_s12622 = alloca {ptr, ptr}
  %second_s12623 = alloca {ptr, ptr}
  %third_s12624 = alloca {ptr, ptr}
  %fourth_s12625 = alloca {ptr, ptr}
  %fifth_s12626 = alloca {ptr, ptr}
  %sixth_s12627 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L49, label %L48, !prof !1  ; stack extent probe
L48:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L49
L49:
  %request_s12620 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12621
  store {ptr, ptr} %p2, ptr %first_s12622
  store {ptr, ptr} %p3, ptr %second_s12623
  store {ptr, ptr} %p4, ptr %third_s12624
  store {ptr, ptr} %p5, ptr %fourth_s12625
  store {ptr, ptr} %p6, ptr %fifth_s12626
  store {ptr, ptr} %p7, ptr %sixth_s12627
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:71:7]
  ; CALL Debug
  ; apply Debug (procedure)
  ; apply Context (function)
  %t8 = call ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12620)
  %t9 = load {ptr, ptr}, ptr %message_s12621
  %t10 = load {ptr, ptr}, ptr %first_s12622
  %t11 = load {ptr, ptr}, ptr %second_s12623
  %t12 = load {ptr, ptr}, ptr %third_s12624
  %t13 = load {ptr, ptr}, ptr %fourth_s12625
  %t14 = load {ptr, ptr}, ptr %fifth_s12626
  %t15 = load {ptr, ptr}, ptr %sixth_s12627
  call void @sparrow__http__log__debug_s4110951024(ptr %t8, {ptr, ptr} %t9, {ptr, ptr} %t10, {ptr, ptr} %t11, {ptr, ptr} %t12, {ptr, ptr} %t13, {ptr, ptr} %t14, {ptr, ptr} %t15)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Info
  ; [sparrow-http-log.adb:74:4]
; ============================================================
define void @sparrow__http__log__info_s2184953789(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12629 = alloca {ptr, ptr}
  %first_s12630 = alloca {ptr, ptr}
  %second_s12631 = alloca {ptr, ptr}
  %third_s12632 = alloca {ptr, ptr}
  %fourth_s12633 = alloca {ptr, ptr}
  %fifth_s12634 = alloca {ptr, ptr}
  %sixth_s12635 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L51, label %L50, !prof !1  ; stack extent probe
L50:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L51
L51:
  %request_s12628 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12629
  store {ptr, ptr} %p2, ptr %first_s12630
  store {ptr, ptr} %p3, ptr %second_s12631
  store {ptr, ptr} %p4, ptr %third_s12632
  store {ptr, ptr} %p5, ptr %fourth_s12633
  store {ptr, ptr} %p6, ptr %fifth_s12634
  store {ptr, ptr} %p7, ptr %sixth_s12635
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:79:7]
  ; CALL Info
  ; apply Info (procedure)
  ; apply Context (function)
  %t8 = call ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12628)
  %t9 = load {ptr, ptr}, ptr %message_s12629
  %t10 = load {ptr, ptr}, ptr %first_s12630
  %t11 = load {ptr, ptr}, ptr %second_s12631
  %t12 = load {ptr, ptr}, ptr %third_s12632
  %t13 = load {ptr, ptr}, ptr %fourth_s12633
  %t14 = load {ptr, ptr}, ptr %fifth_s12634
  %t15 = load {ptr, ptr}, ptr %sixth_s12635
  call void @sparrow__http__log__info_s4110951024(ptr %t8, {ptr, ptr} %t9, {ptr, ptr} %t10, {ptr, ptr} %t11, {ptr, ptr} %t12, {ptr, ptr} %t13, {ptr, ptr} %t14, {ptr, ptr} %t15)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Warning
  ; [sparrow-http-log.adb:82:4]
; ============================================================
define void @sparrow__http__log__warning_s2184953789(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12637 = alloca {ptr, ptr}
  %first_s12638 = alloca {ptr, ptr}
  %second_s12639 = alloca {ptr, ptr}
  %third_s12640 = alloca {ptr, ptr}
  %fourth_s12641 = alloca {ptr, ptr}
  %fifth_s12642 = alloca {ptr, ptr}
  %sixth_s12643 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L53, label %L52, !prof !1  ; stack extent probe
L52:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L53
L53:
  %request_s12636 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12637
  store {ptr, ptr} %p2, ptr %first_s12638
  store {ptr, ptr} %p3, ptr %second_s12639
  store {ptr, ptr} %p4, ptr %third_s12640
  store {ptr, ptr} %p5, ptr %fourth_s12641
  store {ptr, ptr} %p6, ptr %fifth_s12642
  store {ptr, ptr} %p7, ptr %sixth_s12643
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:87:7]
  ; CALL Warning
  ; apply Warning (procedure)
  ; apply Context (function)
  %t8 = call ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12636)
  %t9 = load {ptr, ptr}, ptr %message_s12637
  %t10 = load {ptr, ptr}, ptr %first_s12638
  %t11 = load {ptr, ptr}, ptr %second_s12639
  %t12 = load {ptr, ptr}, ptr %third_s12640
  %t13 = load {ptr, ptr}, ptr %fourth_s12641
  %t14 = load {ptr, ptr}, ptr %fifth_s12642
  %t15 = load {ptr, ptr}, ptr %sixth_s12643
  call void @sparrow__http__log__warning_s4110951024(ptr %t8, {ptr, ptr} %t9, {ptr, ptr} %t10, {ptr, ptr} %t11, {ptr, ptr} %t12, {ptr, ptr} %t13, {ptr, ptr} %t14, {ptr, ptr} %t15)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Error
  ; [sparrow-http-log.adb:90:4]
; ============================================================
define void @sparrow__http__log__error_s2184953789(ptr nonnull readonly dereferenceable(1651) %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3, {ptr, ptr} %p4, {ptr, ptr} %p5, {ptr, ptr} %p6, {ptr, ptr} %p7) {
entry:
  %message_s12645 = alloca {ptr, ptr}
  %first_s12646 = alloca {ptr, ptr}
  %second_s12647 = alloca {ptr, ptr}
  %third_s12648 = alloca {ptr, ptr}
  %fourth_s12649 = alloca {ptr, ptr}
  %fifth_s12650 = alloca {ptr, ptr}
  %sixth_s12651 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L55, label %L54, !prof !1  ; stack extent probe
L54:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L55
L55:
  %request_s12644 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %message_s12645
  store {ptr, ptr} %p2, ptr %first_s12646
  store {ptr, ptr} %p3, ptr %second_s12647
  store {ptr, ptr} %p4, ptr %third_s12648
  store {ptr, ptr} %p5, ptr %fourth_s12649
  store {ptr, ptr} %p6, ptr %fifth_s12650
  store {ptr, ptr} %p7, ptr %sixth_s12651
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-http-log.adb:95:7]
  ; CALL Error
  ; apply Error (procedure)
  ; apply Context (function)
  %t8 = call ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12644)
  %t9 = load {ptr, ptr}, ptr %message_s12645
  %t10 = load {ptr, ptr}, ptr %first_s12646
  %t11 = load {ptr, ptr}, ptr %second_s12647
  %t12 = load {ptr, ptr}, ptr %third_s12648
  %t13 = load {ptr, ptr}, ptr %fourth_s12649
  %t14 = load {ptr, ptr}, ptr %fifth_s12650
  %t15 = load {ptr, ptr}, ptr %sixth_s12651
  call void @sparrow__http__log__error_s4110951024(ptr %t8, {ptr, ptr} %t9, {ptr, ptr} %t10, {ptr, ptr} %t11, {ptr, ptr} %t12, {ptr, ptr} %t13, {ptr, ptr} %t14, {ptr, ptr} %t15)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Is_Hex
  ; [sparrow-http-log.adb:98:4]
; ============================================================
define i8 @sparrow__http__log__is_hex_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12653 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12679 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %t29 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12653
  ; [sparrow-http-log.adb:98:52]
  ; RETURN from Is_Hex
  ; [sparrow-http-log.adb:98:52]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-log.adb:98:52]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12653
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
  br i1 %Symbol.none, label %L63, label %L60, !prof !5  ; -> loop.exit / loop.init
L60:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L61
L61:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12679  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12679  ; renamed address
  %t27 = load i8, ptr %t28
  store i1 true, ptr %t29
  %t30 = add i8 0, 48
  %t31 = add i8 0, 57
  %t32 = zext i8 %t27 to i32
  %t33 = zext i8 %t30 to i32
  %t34 = zext i8 %t31 to i32
  %t35 = icmp sge i32 %t32, %t33
  %t36 = icmp sle i32 %t32, %t34
  %t37 = and i1 %t35, %t36
  %t38 = xor i1 %t37, 1
  %t39 = load i1, ptr %t29
  %t40 = and i1 %t39, %t38
  store i1 %t40, ptr %t29
  %t41 = load i1, ptr %t29
  br i1 %t41, label %L65, label %L64  ; try the next choice while none has matched
L65:
  %t42 = add i8 0, 97
  %t43 = add i8 0, 102
  %t44 = zext i8 %t27 to i32
  %t45 = zext i8 %t42 to i32
  %t46 = zext i8 %t43 to i32
  %t47 = icmp sge i32 %t44, %t45
  %t48 = icmp sle i32 %t44, %t46
  %t49 = and i1 %t47, %t48
  %t50 = xor i1 %t49, 1
  %t51 = load i1, ptr %t29
  %t52 = and i1 %t51, %t50
  store i1 %t52, ptr %t29
  br label %L64
L64:
  %t53 = load i1, ptr %t29
  %t54 = xor i1 %t53, 1
  %t55 = zext i1 %t54 to i8
  %t56 = icmp ne i8 %t55, 0
  br i1 %t56, label %L66, label %L67  ; the predicate decides / the domain goes on
L67:
  br label %L59
L66:
  br label %L62
L62:
  %t57 = icmp eq i64 %t25, %Symbol.last
  br i1 %t57, label %L63, label %L68  ; -> loop.exit / loop.inc
L68:
  %t58 = add nsw i64 %t25, 1
  store i64 %t58, ptr %t7
  br label %L61
L63:
  br label %L58
  ; -- the predicate decided the value before the domain ran out
L59:
  store i8 0, ptr %t6
  br label %L58
L58:
  %t59 = load i8, ptr %t6
  ret i8 %t59
}


; ============================================================
; FUNCTION All_Zeros
  ; [sparrow-http-log.adb:99:4]
; ============================================================
define i8 @sparrow__http__log__all_zeros_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12657 = alloca {ptr, ptr}
  %t6 = alloca i8
  %symbol__component_s12681 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12657
  ; [sparrow-http-log.adb:99:55]
  ; RETURN from All_Zeros
  ; [sparrow-http-log.adb:99:55]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-http-log.adb:99:55]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %text_s12657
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
  br i1 %Symbol.none, label %L76, label %L73, !prof !5  ; -> loop.exit / loop.init
L73:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L74
L74:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12681  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t28 = load ptr, ptr %symbol__component_s12681  ; renamed address
  %t27 = load i8, ptr %t28
  %t29 = add i8 0, 48
  %t30 = icmp eq i8 %t27, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L77, label %L78  ; the predicate decides / the domain goes on
L78:
  br label %L72
L77:
  br label %L75
L75:
  %t33 = icmp eq i64 %t25, %Symbol.last
  br i1 %t33, label %L76, label %L79  ; -> loop.exit / loop.inc
L79:
  %t34 = add nsw i64 %t25, 1
  store i64 %t34, ptr %t7
  br label %L74
L76:
  br label %L71
  ; -- the predicate decided the value before the domain ran out
L72:
  store i8 0, ptr %t6
  br label %L71
L71:
  %t35 = load i8, ptr %t6
  ret i8 %t35
}


; ============================================================
; FUNCTION Valid_Traceparent
  ; [sparrow-http-log.adb:102:4]
; ============================================================
define i8 @sparrow__http__log__valid_traceparent_s3862502820({ptr, ptr} %p0) inlinehint {
entry:
  %text_s12660 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t93 = alloca i1  ; whether the elements agree
  %a.bounds.slot.217 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.265 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.313 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.361 = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.412 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %text_s12660
  ; [sparrow-http-log.adb:110:7]
  ; RETURN from Valid_Traceparent
  %t6 = load {ptr, ptr}, ptr %text_s12660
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
  %t18 = add i32 0, 55
  %t20 = sext i32 %t18 to i64
  %t19 = icmp eq i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check84
Landthen_check84:
  br i1 %t22, label %Landthen_right82, label %Landthen_done83
Landthen_right82:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s12660
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %t36 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %t40 = add i32 0, 2
  %t42 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.39, i32 %t40)
  %t43 = extractvalue {i32, i1} %t42, 0
  %t44 = extractvalue {i32, i1} %t42, 1
  br i1 %t44, label %L85, label %L86, !prof !0
L85:
  br label %L87
L87:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; arithmetic overflow
  unreachable
L86:
  %t46 = icmp slt i32 %a1.first.34, %a1.first.27
  %t47 = icmp sgt i32 %a1.first.34, %a1.last.29
  %t48 = or i1 %t46, %t47
  %t49 = icmp slt i32 %t43, %a1.first.27
  %t50 = or i1 %t48, %t49
  %t51 = icmp sgt i32 %t43, %a1.last.29
  %t52 = or i1 %t50, %t51
  %t53 = icmp sle i32 %a1.first.34, %t43
  %t54 = and i1 %t52, %t53
  br i1 %t54, label %L88, label %L89, !prof !0
L88:
  br label %L87  ; slice bound outside array
L89:
  %t55 = sub i32 %a1.first.34, %a1.first.27
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t55  ; &A (slice'FIRST)
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.34, ptr %a1.first.addr.58
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t43, ptr %a1.last.addr.59
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t62 = getelementptr [3 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.63 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.64 = insertvalue {ptr, ptr} %fat.data.63, ptr @.bnd9, 1
  %a.bounds.65 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %t70 = sext i32 %a1.first.67 to i64
  %t71 = sext i32 %a1.last.69 to i64
  %t72 = sub i64 %t71, %t70
  %t73 = add i64 %t72, 1
  %t74 = icmp sgt i64 %t70, %t71
  %t75 = select i1 %t74, i64 0, i64 %t73
  %a.bounds.76 = extractvalue {ptr, ptr} %fat.64, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %a1.last.addr.79 = getelementptr inbounds i32, ptr %a.bounds.76, i32 1
  %a1.last.80 = load i32, ptr %a1.last.addr.79
  %t81 = sext i32 %a1.first.78 to i64
  %t82 = sext i32 %a1.last.80 to i64
  %t83 = sub i64 %t82, %t81
  %t84 = add i64 %t83, 1
  %t85 = icmp sgt i64 %t81, %t82
  %t86 = select i1 %t85, i64 0, i64 %t84
  %t87 = icmp eq i64 %t75, %t86
  %a.data.88 = extractvalue {ptr, ptr} %fat, 0
  %a.data.89 = extractvalue {ptr, ptr} %fat.64, 0
  %t90 = icmp eq i64 %t75, 0
  %t91 = icmp eq i64 %t86, 0
  %t92 = and i1 %t90, %t91
  store i1 %t87, ptr %t93
  br i1 %t87, label %L90, label %L91
L90:
  %t94 = call i32 @memcmp (ptr %a.data.88, ptr %a.data.89, i64 %t75)
  %t95 = icmp eq i32 %t94, 0
  store i1 %t95, ptr %t93
  br label %L91
L91:
  %t96 = load i1, ptr %t93
  %t97 = or i1 %t92, %t96
  %t98 = zext i1 %t97 to i8
  %t99 = icmp ne i8 %t98, 0
  br label %Landthen_merge92
Landthen_merge92:
  br label %Landthen_done83
Landthen_done83:
  %t100 = phi i1 [ false, %Landthen_check84 ], [ %t99, %Landthen_merge92 ]
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Landthen_check95
Landthen_check95:
  br i1 %t102, label %Landthen_right93, label %Landthen_done94
Landthen_right93:
  ; apply Text (symbol)
  %t103 = load {ptr, ptr}, ptr %text_s12660
  %a.data.104 = extractvalue {ptr, ptr} %t103, 0
  %a.bounds.105 = extractvalue {ptr, ptr} %t103, 1
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.105, i32 0
  %a1.first.107 = load i32, ptr %a1.first.addr.106
  %a1.last.addr.108 = getelementptr inbounds i32, ptr %a.bounds.105, i32 1
  %a1.last.109 = load i32, ptr %a1.last.addr.108
  %t111 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.112 = extractvalue {ptr, ptr} %t111, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %t115 = add i32 0, 35
  %t117 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.114, i32 %t115)
  %t118 = extractvalue {i32, i1} %t117, 0
  %t119 = extractvalue {i32, i1} %t117, 1
  br i1 %t119, label %L96, label %L97, !prof !0
L96:
  br label %L87  ; arithmetic overflow
L97:
  %a.last = sext i32 %t118 to i64
  %t121 = sext i32 %a1.first.107 to i64
  %t122 = sext i32 %a1.last.109 to i64
  %index.offset = sub i64 %a.last, %t121  ; index - first
  %t124 = sub i64 %t122, %t121
  %t125 = add i64 %t124, 1
  %t126 = icmp slt i64 %t125, 1
  %index.room = select i1 %t126, i64 0, i64 %t125  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L98, label %L99, !prof !0
L98:
  br label %L87  ; index check failed
L99:
  %t129 = sext i32 %t118 to i64
  %t130 = sext i32 %a1.first.107 to i64
  %elt.offset = sub nsw i64 %t129, %t130  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.104, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t134 = add i8 0, 45
  %t135 = icmp eq i8 %a.elt, %t134
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br label %Landthen_merge100
Landthen_merge100:
  br label %Landthen_done94
Landthen_done94:
  %t138 = phi i1 [ false, %Landthen_check95 ], [ %t137, %Landthen_merge100 ]
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br label %Landthen_check103
Landthen_check103:
  br i1 %t140, label %Landthen_right101, label %Landthen_done102
Landthen_right101:
  ; apply Text (symbol)
  %t141 = load {ptr, ptr}, ptr %text_s12660
  %a.data.142 = extractvalue {ptr, ptr} %t141, 0
  %a.bounds.143 = extractvalue {ptr, ptr} %t141, 1
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.143, i32 0
  %a1.first.145 = load i32, ptr %a1.first.addr.144
  %a1.last.addr.146 = getelementptr inbounds i32, ptr %a.bounds.143, i32 1
  %a1.last.147 = load i32, ptr %a1.last.addr.146
  %t149 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.150 = extractvalue {ptr, ptr} %t149, 1
  %a1.first.addr.151 = getelementptr inbounds i32, ptr %a.bounds.150, i32 0
  %a1.first.152 = load i32, ptr %a1.first.addr.151
  %t153 = add i32 0, 52
  %t155 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.152, i32 %t153)
  %t156 = extractvalue {i32, i1} %t155, 0
  %t157 = extractvalue {i32, i1} %t155, 1
  br i1 %t157, label %L104, label %L105, !prof !0
L104:
  br label %L87  ; arithmetic overflow
L105:
  %a.last.158 = sext i32 %t156 to i64
  %t159 = sext i32 %a1.first.145 to i64
  %t160 = sext i32 %a1.last.147 to i64
  %index.offset.161 = sub i64 %a.last.158, %t159  ; index - first
  %t162 = sub i64 %t160, %t159
  %t163 = add i64 %t162, 1
  %t164 = icmp slt i64 %t163, 1
  %index.room.165 = select i1 %t164, i64 0, i64 %t163  ; the elements
  %index.outside.166 = icmp uge i64 %index.offset.161, %index.room.165
  br i1 %index.outside.166, label %L106, label %L107, !prof !0
L106:
  br label %L87  ; index check failed
L107:
  %t167 = sext i32 %t156 to i64
  %t168 = sext i32 %a1.first.145 to i64
  %elt.offset.169 = sub nsw i64 %t167, %t168  ; index - A'FIRST
  %a.elt.addr.170 = getelementptr inbounds i8, ptr %a.data.142, i64 %elt.offset.169  ; &A (I)
  %a.elt.171 = load i8, ptr %a.elt.addr.170  ; A (I)
  %t172 = add i8 0, 45
  %t173 = icmp eq i8 %a.elt.171, %t172
  %t174 = zext i1 %t173 to i8
  %t175 = icmp ne i8 %t174, 0
  br label %Landthen_merge108
Landthen_merge108:
  br label %Landthen_done102
Landthen_done102:
  %t176 = phi i1 [ false, %Landthen_check103 ], [ %t175, %Landthen_merge108 ]
  %t177 = zext i1 %t176 to i8
  %t178 = icmp ne i8 %t177, 0
  br label %Landthen_check111
Landthen_check111:
  br i1 %t178, label %Landthen_right109, label %Landthen_done110
Landthen_right109:
  ; apply Is_Hex (function)
  ; apply Text (symbol)
  %t179 = load {ptr, ptr}, ptr %text_s12660
  %a.data.180 = extractvalue {ptr, ptr} %t179, 0
  %a.bounds.181 = extractvalue {ptr, ptr} %t179, 1
  %a1.first.addr.182 = getelementptr inbounds i32, ptr %a.bounds.181, i32 0
  %a1.first.183 = load i32, ptr %a1.first.addr.182
  %a1.last.addr.184 = getelementptr inbounds i32, ptr %a.bounds.181, i32 1
  %a1.last.185 = load i32, ptr %a1.last.addr.184
  %t187 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.188 = extractvalue {ptr, ptr} %t187, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %t191 = add i32 0, 3
  %t193 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.190, i32 %t191)
  %t194 = extractvalue {i32, i1} %t193, 0
  %t195 = extractvalue {i32, i1} %t193, 1
  br i1 %t195, label %L112, label %L113, !prof !0
L112:
  br label %L87  ; arithmetic overflow
L113:
  %t197 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.198 = extractvalue {ptr, ptr} %t197, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %t201 = add i32 0, 34
  %t203 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.200, i32 %t201)
  %t204 = extractvalue {i32, i1} %t203, 0
  %t205 = extractvalue {i32, i1} %t203, 1
  br i1 %t205, label %L114, label %L115, !prof !0
L114:
  br label %L87  ; arithmetic overflow
L115:
  %t206 = icmp slt i32 %t194, %a1.first.183
  %t207 = icmp sgt i32 %t194, %a1.last.185
  %t208 = or i1 %t206, %t207
  %t209 = icmp slt i32 %t204, %a1.first.183
  %t210 = or i1 %t208, %t209
  %t211 = icmp sgt i32 %t204, %a1.last.185
  %t212 = or i1 %t210, %t211
  %t213 = icmp sle i32 %t194, %t204
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L116, label %L117, !prof !0
L116:
  br label %L87  ; slice bound outside array
L117:
  %t215 = sub i32 %t194, %a1.first.183
  %slice.data.216 = getelementptr inbounds [1 x i8], ptr %a.data.180, i32 %t215  ; &A (slice'FIRST)
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 0
  store i32 %t194, ptr %a1.first.addr.218
  %a1.last.addr.219 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 1
  store i32 %t204, ptr %a1.last.addr.219
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %slice.data.216, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr %a.bounds.slot.217, 1
  %t222 = call i8 @sparrow__http__log__is_hex_s3862502820({ptr, ptr} %fat.221)
  %t223 = icmp ne i8 %t222, 0
  br label %Landthen_merge118
Landthen_merge118:
  br label %Landthen_done110
Landthen_done110:
  %t224 = phi i1 [ false, %Landthen_check111 ], [ %t223, %Landthen_merge118 ]
  %t225 = zext i1 %t224 to i8
  %t226 = icmp ne i8 %t225, 0
  br label %Landthen_check121
Landthen_check121:
  br i1 %t226, label %Landthen_right119, label %Landthen_done120
Landthen_right119:
  ; apply Is_Hex (function)
  ; apply Text (symbol)
  %t227 = load {ptr, ptr}, ptr %text_s12660
  %a.data.228 = extractvalue {ptr, ptr} %t227, 0
  %a.bounds.229 = extractvalue {ptr, ptr} %t227, 1
  %a1.first.addr.230 = getelementptr inbounds i32, ptr %a.bounds.229, i32 0
  %a1.first.231 = load i32, ptr %a1.first.addr.230
  %a1.last.addr.232 = getelementptr inbounds i32, ptr %a.bounds.229, i32 1
  %a1.last.233 = load i32, ptr %a1.last.addr.232
  %t235 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.236 = extractvalue {ptr, ptr} %t235, 1
  %a1.first.addr.237 = getelementptr inbounds i32, ptr %a.bounds.236, i32 0
  %a1.first.238 = load i32, ptr %a1.first.addr.237
  %t239 = add i32 0, 36
  %t241 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.238, i32 %t239)
  %t242 = extractvalue {i32, i1} %t241, 0
  %t243 = extractvalue {i32, i1} %t241, 1
  br i1 %t243, label %L122, label %L123, !prof !0
L122:
  br label %L87  ; arithmetic overflow
L123:
  %t245 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.246 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.247 = getelementptr inbounds i32, ptr %a.bounds.246, i32 0
  %a1.first.248 = load i32, ptr %a1.first.addr.247
  %t249 = add i32 0, 51
  %t251 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.248, i32 %t249)
  %t252 = extractvalue {i32, i1} %t251, 0
  %t253 = extractvalue {i32, i1} %t251, 1
  br i1 %t253, label %L124, label %L125, !prof !0
L124:
  br label %L87  ; arithmetic overflow
L125:
  %t254 = icmp slt i32 %t242, %a1.first.231
  %t255 = icmp sgt i32 %t242, %a1.last.233
  %t256 = or i1 %t254, %t255
  %t257 = icmp slt i32 %t252, %a1.first.231
  %t258 = or i1 %t256, %t257
  %t259 = icmp sgt i32 %t252, %a1.last.233
  %t260 = or i1 %t258, %t259
  %t261 = icmp sle i32 %t242, %t252
  %t262 = and i1 %t260, %t261
  br i1 %t262, label %L126, label %L127, !prof !0
L126:
  br label %L87  ; slice bound outside array
L127:
  %t263 = sub i32 %t242, %a1.first.231
  %slice.data.264 = getelementptr inbounds [1 x i8], ptr %a.data.228, i32 %t263  ; &A (slice'FIRST)
  %a1.first.addr.266 = getelementptr inbounds i32, ptr %a.bounds.slot.265, i32 0
  store i32 %t242, ptr %a1.first.addr.266
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.slot.265, i32 1
  store i32 %t252, ptr %a1.last.addr.267
  %fat.data.268 = insertvalue {ptr, ptr} undef, ptr %slice.data.264, 0
  %fat.269 = insertvalue {ptr, ptr} %fat.data.268, ptr %a.bounds.slot.265, 1
  %t270 = call i8 @sparrow__http__log__is_hex_s3862502820({ptr, ptr} %fat.269)
  %t271 = icmp ne i8 %t270, 0
  br label %Landthen_merge128
Landthen_merge128:
  br label %Landthen_done120
Landthen_done120:
  %t272 = phi i1 [ false, %Landthen_check121 ], [ %t271, %Landthen_merge128 ]
  %t273 = zext i1 %t272 to i8
  %t274 = icmp ne i8 %t273, 0
  br label %Landthen_check131
Landthen_check131:
  br i1 %t274, label %Landthen_right129, label %Landthen_done130
Landthen_right129:
  ; apply Is_Hex (function)
  ; apply Text (symbol)
  %t275 = load {ptr, ptr}, ptr %text_s12660
  %a.data.276 = extractvalue {ptr, ptr} %t275, 0
  %a.bounds.277 = extractvalue {ptr, ptr} %t275, 1
  %a1.first.addr.278 = getelementptr inbounds i32, ptr %a.bounds.277, i32 0
  %a1.first.279 = load i32, ptr %a1.first.addr.278
  %a1.last.addr.280 = getelementptr inbounds i32, ptr %a.bounds.277, i32 1
  %a1.last.281 = load i32, ptr %a1.last.addr.280
  %t283 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.284 = extractvalue {ptr, ptr} %t283, 1
  %a1.first.addr.285 = getelementptr inbounds i32, ptr %a.bounds.284, i32 0
  %a1.first.286 = load i32, ptr %a1.first.addr.285
  %t287 = add i32 0, 53
  %t289 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.286, i32 %t287)
  %t290 = extractvalue {i32, i1} %t289, 0
  %t291 = extractvalue {i32, i1} %t289, 1
  br i1 %t291, label %L132, label %L133, !prof !0
L132:
  br label %L87  ; arithmetic overflow
L133:
  %t293 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.294 = extractvalue {ptr, ptr} %t293, 1
  %a1.first.addr.295 = getelementptr inbounds i32, ptr %a.bounds.294, i32 0
  %a1.first.296 = load i32, ptr %a1.first.addr.295
  %t297 = add i32 0, 54
  %t299 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.296, i32 %t297)
  %t300 = extractvalue {i32, i1} %t299, 0
  %t301 = extractvalue {i32, i1} %t299, 1
  br i1 %t301, label %L134, label %L135, !prof !0
L134:
  br label %L87  ; arithmetic overflow
L135:
  %t302 = icmp slt i32 %t290, %a1.first.279
  %t303 = icmp sgt i32 %t290, %a1.last.281
  %t304 = or i1 %t302, %t303
  %t305 = icmp slt i32 %t300, %a1.first.279
  %t306 = or i1 %t304, %t305
  %t307 = icmp sgt i32 %t300, %a1.last.281
  %t308 = or i1 %t306, %t307
  %t309 = icmp sle i32 %t290, %t300
  %t310 = and i1 %t308, %t309
  br i1 %t310, label %L136, label %L137, !prof !0
L136:
  br label %L87  ; slice bound outside array
L137:
  %t311 = sub i32 %t290, %a1.first.279
  %slice.data.312 = getelementptr inbounds [1 x i8], ptr %a.data.276, i32 %t311  ; &A (slice'FIRST)
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.slot.313, i32 0
  store i32 %t290, ptr %a1.first.addr.314
  %a1.last.addr.315 = getelementptr inbounds i32, ptr %a.bounds.slot.313, i32 1
  store i32 %t300, ptr %a1.last.addr.315
  %fat.data.316 = insertvalue {ptr, ptr} undef, ptr %slice.data.312, 0
  %fat.317 = insertvalue {ptr, ptr} %fat.data.316, ptr %a.bounds.slot.313, 1
  %t318 = call i8 @sparrow__http__log__is_hex_s3862502820({ptr, ptr} %fat.317)
  %t319 = icmp ne i8 %t318, 0
  br label %Landthen_merge138
Landthen_merge138:
  br label %Landthen_done130
Landthen_done130:
  %t320 = phi i1 [ false, %Landthen_check131 ], [ %t319, %Landthen_merge138 ]
  %t321 = zext i1 %t320 to i8
  %t322 = icmp ne i8 %t321, 0
  br label %Landthen_check141
Landthen_check141:
  br i1 %t322, label %Landthen_right139, label %Landthen_done140
Landthen_right139:
  ; apply All_Zeros (function)
  ; apply Text (symbol)
  %t323 = load {ptr, ptr}, ptr %text_s12660
  %a.data.324 = extractvalue {ptr, ptr} %t323, 0
  %a.bounds.325 = extractvalue {ptr, ptr} %t323, 1
  %a1.first.addr.326 = getelementptr inbounds i32, ptr %a.bounds.325, i32 0
  %a1.first.327 = load i32, ptr %a1.first.addr.326
  %a1.last.addr.328 = getelementptr inbounds i32, ptr %a.bounds.325, i32 1
  %a1.last.329 = load i32, ptr %a1.last.addr.328
  %t331 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.332 = extractvalue {ptr, ptr} %t331, 1
  %a1.first.addr.333 = getelementptr inbounds i32, ptr %a.bounds.332, i32 0
  %a1.first.334 = load i32, ptr %a1.first.addr.333
  %t335 = add i32 0, 3
  %t337 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.334, i32 %t335)
  %t338 = extractvalue {i32, i1} %t337, 0
  %t339 = extractvalue {i32, i1} %t337, 1
  br i1 %t339, label %L142, label %L143, !prof !0
L142:
  br label %L87  ; arithmetic overflow
L143:
  %t341 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.342 = extractvalue {ptr, ptr} %t341, 1
  %a1.first.addr.343 = getelementptr inbounds i32, ptr %a.bounds.342, i32 0
  %a1.first.344 = load i32, ptr %a1.first.addr.343
  %t345 = add i32 0, 34
  %t347 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.344, i32 %t345)
  %t348 = extractvalue {i32, i1} %t347, 0
  %t349 = extractvalue {i32, i1} %t347, 1
  br i1 %t349, label %L144, label %L145, !prof !0
L144:
  br label %L87  ; arithmetic overflow
L145:
  %t350 = icmp slt i32 %t338, %a1.first.327
  %t351 = icmp sgt i32 %t338, %a1.last.329
  %t352 = or i1 %t350, %t351
  %t353 = icmp slt i32 %t348, %a1.first.327
  %t354 = or i1 %t352, %t353
  %t355 = icmp sgt i32 %t348, %a1.last.329
  %t356 = or i1 %t354, %t355
  %t357 = icmp sle i32 %t338, %t348
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L146, label %L147, !prof !0
L146:
  br label %L87  ; slice bound outside array
L147:
  %t359 = sub i32 %t338, %a1.first.327
  %slice.data.360 = getelementptr inbounds [1 x i8], ptr %a.data.324, i32 %t359  ; &A (slice'FIRST)
  %a1.first.addr.362 = getelementptr inbounds i32, ptr %a.bounds.slot.361, i32 0
  store i32 %t338, ptr %a1.first.addr.362
  %a1.last.addr.363 = getelementptr inbounds i32, ptr %a.bounds.slot.361, i32 1
  store i32 %t348, ptr %a1.last.addr.363
  %fat.data.364 = insertvalue {ptr, ptr} undef, ptr %slice.data.360, 0
  %fat.365 = insertvalue {ptr, ptr} %fat.data.364, ptr %a.bounds.slot.361, 1
  %t366 = call i8 @sparrow__http__log__all_zeros_s3862502820({ptr, ptr} %fat.365)
  %t368 = icmp ne i8 %t366, 0
  %t369 = xor i1 %t368, 1
  %t367 = zext i1 %t369 to i8
  %t370 = icmp ne i8 %t367, 0
  br label %Landthen_merge148
Landthen_merge148:
  br label %Landthen_done140
Landthen_done140:
  %t371 = phi i1 [ false, %Landthen_check141 ], [ %t370, %Landthen_merge148 ]
  %t372 = zext i1 %t371 to i8
  %t373 = icmp ne i8 %t372, 0
  br label %Landthen_check151
Landthen_check151:
  br i1 %t373, label %Landthen_right149, label %Landthen_done150
Landthen_right149:
  ; apply All_Zeros (function)
  ; apply Text (symbol)
  %t374 = load {ptr, ptr}, ptr %text_s12660
  %a.data.375 = extractvalue {ptr, ptr} %t374, 0
  %a.bounds.376 = extractvalue {ptr, ptr} %t374, 1
  %a1.first.addr.377 = getelementptr inbounds i32, ptr %a.bounds.376, i32 0
  %a1.first.378 = load i32, ptr %a1.first.addr.377
  %a1.last.addr.379 = getelementptr inbounds i32, ptr %a.bounds.376, i32 1
  %a1.last.380 = load i32, ptr %a1.last.addr.379
  %t382 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.383 = extractvalue {ptr, ptr} %t382, 1
  %a1.first.addr.384 = getelementptr inbounds i32, ptr %a.bounds.383, i32 0
  %a1.first.385 = load i32, ptr %a1.first.addr.384
  %t386 = add i32 0, 36
  %t388 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.385, i32 %t386)
  %t389 = extractvalue {i32, i1} %t388, 0
  %t390 = extractvalue {i32, i1} %t388, 1
  br i1 %t390, label %L152, label %L153, !prof !0
L152:
  br label %L87  ; arithmetic overflow
L153:
  %t392 = load {ptr, ptr}, ptr %text_s12660
  %a.bounds.393 = extractvalue {ptr, ptr} %t392, 1
  %a1.first.addr.394 = getelementptr inbounds i32, ptr %a.bounds.393, i32 0
  %a1.first.395 = load i32, ptr %a1.first.addr.394
  %t396 = add i32 0, 51
  %t398 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.395, i32 %t396)
  %t399 = extractvalue {i32, i1} %t398, 0
  %t400 = extractvalue {i32, i1} %t398, 1
  br i1 %t400, label %L154, label %L155, !prof !0
L154:
  br label %L87  ; arithmetic overflow
L155:
  %t401 = icmp slt i32 %t389, %a1.first.378
  %t402 = icmp sgt i32 %t389, %a1.last.380
  %t403 = or i1 %t401, %t402
  %t404 = icmp slt i32 %t399, %a1.first.378
  %t405 = or i1 %t403, %t404
  %t406 = icmp sgt i32 %t399, %a1.last.380
  %t407 = or i1 %t405, %t406
  %t408 = icmp sle i32 %t389, %t399
  %t409 = and i1 %t407, %t408
  br i1 %t409, label %L156, label %L157, !prof !0
L156:
  br label %L87  ; slice bound outside array
L157:
  %t410 = sub i32 %t389, %a1.first.378
  %slice.data.411 = getelementptr inbounds [1 x i8], ptr %a.data.375, i32 %t410  ; &A (slice'FIRST)
  %a1.first.addr.413 = getelementptr inbounds i32, ptr %a.bounds.slot.412, i32 0
  store i32 %t389, ptr %a1.first.addr.413
  %a1.last.addr.414 = getelementptr inbounds i32, ptr %a.bounds.slot.412, i32 1
  store i32 %t399, ptr %a1.last.addr.414
  %fat.data.415 = insertvalue {ptr, ptr} undef, ptr %slice.data.411, 0
  %fat.416 = insertvalue {ptr, ptr} %fat.data.415, ptr %a.bounds.slot.412, 1
  %t417 = call i8 @sparrow__http__log__all_zeros_s3862502820({ptr, ptr} %fat.416)
  %t419 = icmp ne i8 %t417, 0
  %t420 = xor i1 %t419, 1
  %t418 = zext i1 %t420 to i8
  %t421 = icmp ne i8 %t418, 0
  br label %Landthen_merge158
Landthen_merge158:
  br label %Landthen_done150
Landthen_done150:
  %t422 = phi i1 [ false, %Landthen_check151 ], [ %t421, %Landthen_merge158 ]
  %t423 = zext i1 %t422 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t423
}


; ============================================================
; FUNCTION Valid_Request_Id
  ; [sparrow-http-log.adb:112:4]
; ============================================================
define i8 @sparrow__http__log__valid_request_id_s3862502820({ptr, ptr} %p0) inlinehint nounwind uwtable {
entry:
  %text_s12661 = alloca {ptr, ptr}
  %t27 = alloca i8
  %symbol__component_s12683 = alloca ptr  ; the component this iteration names
  %t28 = alloca i64  ; which component the iteration is at
  %t50 = alloca i1  ; membership choices
  store {ptr, ptr} %p0, ptr %text_s12661
  ; [sparrow-http-log.adb:114:7]
  ; RETURN from Valid_Request_Id
  %t6 = load {ptr, ptr}, ptr %text_s12661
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
  %t18 = add i32 0, 1
  %t19 = add i64 0, 64  ; 'LENGTH (1)
  %t20 = sext i32 %t18 to i64
  %t21 = icmp sge i64 %t17, %t20
  %t22 = icmp sle i64 %t17, %t19
  %t23 = and i1 %t21, %t22
  %t24 = zext i1 %t23 to i8
  %t25 = icmp ne i8 %t24, 0
  br label %Landthen_check163
Landthen_check163:
  br i1 %t25, label %Landthen_right161, label %Landthen_done162
Landthen_right161:
  ; [sparrow-http-log.adb:114:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t27
  ; [sparrow-http-log.adb:114:17]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t29 = load {ptr, ptr}, ptr %text_s12661
  %a.data = extractvalue {ptr, ptr} %t29, 0
  %a.bounds.31 = extractvalue {ptr, ptr} %t29, 1
  %a1.first.addr.32 = getelementptr inbounds i32, ptr %a.bounds.31, i32 0
  %a1.first.33 = load i32, ptr %a1.first.addr.32
  %a1.last.addr.34 = getelementptr inbounds i32, ptr %a.bounds.31, i32 1
  %a1.last.35 = load i32, ptr %a1.last.addr.34
  %t36 = sext i32 %a1.first.33 to i64
  %t37 = sext i32 %a1.last.35 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %Symbol.last = sub i64 %t41, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t41, 0
  br i1 %Symbol.none, label %L169, label %L166, !prof !5  ; -> loop.exit / loop.init
L166:
  store i64 0, ptr %t28
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L167
L167:
  %t46 = load i64, ptr %t28
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t46  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12683  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t49 = load ptr, ptr %symbol__component_s12683  ; renamed address
  %t48 = load i8, ptr %t49
  store i1 true, ptr %t50
  %t51 = add i8 0, 97
  %t52 = add i8 0, 122
  %t53 = zext i8 %t48 to i32
  %t54 = zext i8 %t51 to i32
  %t55 = zext i8 %t52 to i32
  %t56 = icmp sge i32 %t53, %t54
  %t57 = icmp sle i32 %t53, %t55
  %t58 = and i1 %t56, %t57
  %t59 = xor i1 %t58, 1
  %t60 = load i1, ptr %t50
  %t61 = and i1 %t60, %t59
  store i1 %t61, ptr %t50
  %t62 = load i1, ptr %t50
  br i1 %t62, label %L171, label %L170  ; try the next choice while none has matched
L171:
  %t63 = add i8 0, 65
  %t64 = add i8 0, 90
  %t65 = zext i8 %t48 to i32
  %t66 = zext i8 %t63 to i32
  %t67 = zext i8 %t64 to i32
  %t68 = icmp sge i32 %t65, %t66
  %t69 = icmp sle i32 %t65, %t67
  %t70 = and i1 %t68, %t69
  %t71 = xor i1 %t70, 1
  %t72 = load i1, ptr %t50
  %t73 = and i1 %t72, %t71
  store i1 %t73, ptr %t50
  %t74 = load i1, ptr %t50
  br i1 %t74, label %L172, label %L170  ; try the next choice while none has matched
L172:
  %t75 = add i8 0, 48
  %t76 = add i8 0, 57
  %t77 = zext i8 %t48 to i32
  %t78 = zext i8 %t75 to i32
  %t79 = zext i8 %t76 to i32
  %t80 = icmp sge i32 %t77, %t78
  %t81 = icmp sle i32 %t77, %t79
  %t82 = and i1 %t80, %t81
  %t83 = xor i1 %t82, 1
  %t84 = load i1, ptr %t50
  %t85 = and i1 %t84, %t83
  store i1 %t85, ptr %t50
  %t86 = load i1, ptr %t50
  br i1 %t86, label %L173, label %L170  ; try the next choice while none has matched
L173:
  %t87 = add i8 0, 45
  %t88 = icmp eq i8 %t48, %t87
  %t89 = xor i1 %t88, 1
  %t90 = load i1, ptr %t50
  %t91 = and i1 %t90, %t89
  store i1 %t91, ptr %t50
  %t92 = load i1, ptr %t50
  br i1 %t92, label %L174, label %L170  ; try the next choice while none has matched
L174:
  %t93 = add i8 0, 95
  %t94 = icmp eq i8 %t48, %t93
  %t95 = xor i1 %t94, 1
  %t96 = load i1, ptr %t50
  %t97 = and i1 %t96, %t95
  store i1 %t97, ptr %t50
  %t98 = load i1, ptr %t50
  br i1 %t98, label %L175, label %L170  ; try the next choice while none has matched
L175:
  %t99 = add i8 0, 46
  %t100 = icmp eq i8 %t48, %t99
  %t101 = xor i1 %t100, 1
  %t102 = load i1, ptr %t50
  %t103 = and i1 %t102, %t101
  store i1 %t103, ptr %t50
  %t104 = load i1, ptr %t50
  br i1 %t104, label %L176, label %L170  ; try the next choice while none has matched
L176:
  %t105 = add i8 0, 58
  %t106 = icmp eq i8 %t48, %t105
  %t107 = xor i1 %t106, 1
  %t108 = load i1, ptr %t50
  %t109 = and i1 %t108, %t107
  store i1 %t109, ptr %t50
  %t110 = load i1, ptr %t50
  br i1 %t110, label %L177, label %L170  ; try the next choice while none has matched
L177:
  %t111 = add i8 0, 64
  %t112 = icmp eq i8 %t48, %t111
  %t113 = xor i1 %t112, 1
  %t114 = load i1, ptr %t50
  %t115 = and i1 %t114, %t113
  store i1 %t115, ptr %t50
  %t116 = load i1, ptr %t50
  br i1 %t116, label %L178, label %L170  ; try the next choice while none has matched
L178:
  %t117 = add i8 0, 47
  %t118 = icmp eq i8 %t48, %t117
  %t119 = xor i1 %t118, 1
  %t120 = load i1, ptr %t50
  %t121 = and i1 %t120, %t119
  store i1 %t121, ptr %t50
  br label %L170
L170:
  %t122 = load i1, ptr %t50
  %t123 = xor i1 %t122, 1
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br i1 %t125, label %L179, label %L180  ; the predicate decides / the domain goes on
L180:
  br label %L165
L179:
  br label %L168
L168:
  %t126 = icmp eq i64 %t46, %Symbol.last
  br i1 %t126, label %L169, label %L181  ; -> loop.exit / loop.inc
L181:
  %t127 = add nsw i64 %t46, 1
  store i64 %t127, ptr %t28
  br label %L167
L169:
  br label %L164
  ; -- the predicate decided the value before the domain ran out
L165:
  store i8 0, ptr %t27
  br label %L164
L164:
  %t128 = load i8, ptr %t27
  %t129 = icmp ne i8 %t128, 0
  br label %Landthen_merge182
Landthen_merge182:
  br label %Landthen_done162
Landthen_done162:
  %t130 = phi i1 [ false, %Landthen_check163 ], [ %t129, %Landthen_merge182 ]
  %t131 = zext i1 %t130 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t131
}


; ============================================================
; FUNCTION Random_Hex
  ; [sparrow-http-log.adb:117:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__random_hex_s4000210170(i32 %p0) {
entry:
  %byte_count_s12665 = alloca i32
  %bytes_s12666 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L184, label %L183, !prof !1  ; stack extent probe
L183:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L184
L184:
  store i32 %p0, ptr %byte_count_s12665
  ; [sparrow-http-log.adb:118:7]
  ; VAR Bytes : {ptr, ptr}
  %t5 = load i32, ptr %byte_count_s12665, !range !7
  %t9 = icmp slt i32 1, 1
  %t10 = icmp sgt i32 %t5, 2147483647
  %t11 = or i1 %t9, %t10
  %t12 = icmp sle i32 1, %t5
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L185, label %L186, !prof !0
L185:
  br label %L187
L187:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; index range not compatible with index subtype
  unreachable
L186:
  %t16 = sext i32 1 to i64
  %t17 = sext i32 %t5 to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = mul i64 %t21, 1
  %t23 = icmp ugt i64 %t22, 2147483647
  br i1 %t23, label %L188, label %L189, !prof !0
L188:
  br label %L190
L190:
  %t24 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t24)  ; array object size exceeds INTEGER range
  unreachable
L189:
  %stack.now.25 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.26 = ptrtoint ptr %stack.now.25 to i64
  %frame.reaches = sub i64 %stack.now.addr.26, %t22  ; where this frame reaches
  %stack.floor.28 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.29 = icmp ugt i64 %frame.reaches, %stack.floor.28
  br i1 %stack.fits.29, label %L192, label %L191, !prof !1  ; stack extent probe
L191:
  call void @__ada_stack_check(i64 %t22)  ; storage exhaustion check
  br label %L192
L192:
  %t30 = alloca i8, i64 %t22, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t30)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t5, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %bytes_s12666
  ; [sparrow-http-log.adb:120:7]
  ; CALL Fill
  ; apply Fill (procedure)
  call void @sparrow__crypto__random__fill_s2428157781(ptr %bytes_s12666)
  ; [sparrow-http-log.adb:121:7]
  ; RETURN from Random_Hex
  ; apply To_Hex (function)
  %t37 = load {ptr, ptr}, ptr %bytes_s12666
  %t38 = call {ptr, ptr} @sparrow__crypto__to_hex_s2511072277({ptr, ptr} %t37)
  %a.data = extractvalue {ptr, ptr} %t38, 0
  %a.bounds = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.43
  %t45 = sext i32 %a1.first to i64
  %t46 = sext i32 %a1.last to i64
  %t47 = sub i64 %t46, %t45
  %t48 = add i64 %t47, 1
  %t49 = icmp sgt i64 %t45, %t46
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = mul i64 %t50, 1
  %a.block.bytes = add i64 %t51, 8  ; bounds and elements together
  %a.bounds.53 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.54 = getelementptr i8, ptr %a.bounds.53, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.53, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.54, ptr %a.data, i64 %t51, i1 false)
  %fat.data.55 = insertvalue {ptr, ptr} undef, ptr %a.data.54, 0
  %fat.56 = insertvalue {ptr, ptr} %fat.data.55, ptr %a.bounds.53, 1
  ret {ptr, ptr} %fat.56
}


; ============================================================
; FUNCTION Start_Trace
  ; [sparrow-http-log.adb:124:4]
; ============================================================
define ptr @sparrow__http__log__start_trace_s2968638132({ptr, ptr} %p0, {ptr, ptr} %p1, i8 %p2) {
entry:
  %request_id_header_s12667 = alloca {ptr, ptr}
  %traceparent_header_s12668 = alloca {ptr, ptr}
  %trust_callers_s12669 = alloca i8
  %result_s12670 = alloca [133 x i8], align 8  ; record type
  %t7 = alloca [32 x i8]  ; array aggregate
  %t13 = alloca [16 x i8]  ; array aggregate
  %t18 = alloca [16 x i8]  ; array aggregate
  %t25 = alloca [64 x i8]  ; array aggregate
  %header__renamed_addr_s12671 = alloca ptr  ; renamed address slot
  %t65 = alloca {ptr, ptr}  ; by-ref fat ptr for a renaming's snapshot
  %first_s12673 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.145 = alloca [2 x i32]  ; bounds for 1 dims
  %t182 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L194, label %L193, !prof !1  ; stack extent probe
L193:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L194
L194:
  store {ptr, ptr} %p0, ptr %request_id_header_s12667
  store {ptr, ptr} %p1, ptr %traceparent_header_s12668
  store i8 %p2, ptr %trust_callers_s12669
  ; [sparrow-http-log.adb:127:7]
  ; VAR Result : ptr
  %t5 = getelementptr i8, ptr %result_s12670, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 133, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %result_s12670, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 48, i64 32, i1 false)  ; aggregate components 0 .. 31
  %t10 = icmp ne i32 1, 1
  br i1 %t10, label %L195, label %L196, !prof !0
L195:
  br label %L197
L197:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; record component array default does not slide
  unreachable
L196:
  %t12 = getelementptr i8, ptr %t6, i64 0  ; Trace_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr %t7, i64 32, i1 false)  ; Trace_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t13, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t16 = icmp ne i32 1, 1
  br i1 %t16, label %L198, label %L199, !prof !0
L198:
  br label %L197  ; record component array default does not slide
L199:
  %t17 = getelementptr i8, ptr %t6, i64 32  ; Span_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t17, ptr %t13, i64 16, i1 false)  ; Span_Id default memcpy
  call void @llvm.memset.p0.i64(ptr %t18, i8 48, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t21 = icmp ne i32 1, 1
  br i1 %t21, label %L200, label %L201, !prof !0
L200:
  br label %L197  ; record component array default does not slide
L201:
  %t22 = getelementptr i8, ptr %t6, i64 48  ; Parent_Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t22, ptr %t18, i64 16, i1 false)  ; Parent_Id default memcpy
  %t24 = getelementptr i8, ptr %t6, i64 64  ; Sampled default
  store i8 0, ptr %t24
  call void @llvm.memset.p0.i64(ptr %t25, i8 32, i64 64, i1 false)  ; aggregate components 0 .. 63
  %t28 = icmp ne i32 1, 1
  br i1 %t28, label %L202, label %L203, !prof !0
L202:
  br label %L197  ; record component array default does not slide
L203:
  %t29 = getelementptr i8, ptr %t6, i64 65  ; Id default
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %t25, i64 64, i1 false)  ; Id default memcpy
  %t30 = add i32 0, 0
  %t33 = icmp sge i32 %t30, 0
  %t34 = icmp sle i32 %t30, 64
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L205, label %L204, !prof !1
L204:
  br label %L197  ; bound check
L205:
  %t36 = getelementptr i8, ptr %t6, i64 129  ; Id_Length default
  store i32 %t30, ptr %t36
  ; [sparrow-http-log.adb:129:7]
  ; ASSIGN .Span_Id :=
  %t46 = getelementptr i8, ptr %result_s12670, i64 32  ; field
  ; apply Random_Hex (function)
  %t47 = add i32 0, 8
  %t50 = icmp sge i32 %t47, 1
  %t51 = icmp sle i32 %t47, 2147483647
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L207, label %L206, !prof !1
L206:
  br label %L197  ; bound check
L207:
  %t53 = call {ptr, ptr} @sparrow__http__log__random_hex_s4000210170(i32 %t47)
  %a.data = extractvalue {ptr, ptr} %t53, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t46, ptr %a.data, i64 16, i1 false)
  ; [sparrow-http-log.adb:130:7]
  ; IF statement
  ; -- evaluate condition
  %t56 = load i8, ptr %trust_callers_s12669, !range !8
  %t57 = icmp ne i8 %t56, 0
  br label %Landthen_check211
Landthen_check211:
  br i1 %t57, label %Landthen_right209, label %Landthen_done210
Landthen_right209:
  ; apply Valid_Traceparent (function)
  %t58 = load {ptr, ptr}, ptr %traceparent_header_s12668
  %t59 = call i8 @sparrow__http__log__valid_traceparent_s3862502820({ptr, ptr} %t58)
  %t60 = icmp ne i8 %t59, 0
  br label %Landthen_merge212
Landthen_merge212:
  br label %Landthen_done210
Landthen_done210:
  %t61 = phi i1 [ false, %Landthen_check211 ], [ %t60, %Landthen_merge212 ]
  %t62 = zext i1 %t61 to i8
  %t63 = icmp ne i8 %t62, 0
  br i1 %t63, label %L213, label %L214  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L213:
  ; [sparrow-http-log.adb:131:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %t64 = load {ptr, ptr}, ptr %traceparent_header_s12668
  store {ptr, ptr} %t64, ptr %t65
  store ptr %t65, ptr %header__renamed_addr_s12671
  ; [sparrow-http-log.adb:133:13]
  ; CONST First : i32
  %t67 = load ptr, ptr %header__renamed_addr_s12671  ; renamed address
  %fat = load {ptr, ptr}, ptr %t67
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %first_s12673
  ; [sparrow-http-log.adb:135:13]
  ; ASSIGN .Trace_Id :=
  %t73 = getelementptr i8, ptr %result_s12670, i64 0  ; field
  ; apply Header (symbol)
  %t74 = load ptr, ptr %header__renamed_addr_s12671  ; renamed address
  %fat.75 = load {ptr, ptr}, ptr %t74
  %a.data.76 = extractvalue {ptr, ptr} %fat.75, 0
  %a.bounds.77 = extractvalue {ptr, ptr} %fat.75, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t82 = load i32, ptr %first_s12673, !range !7
  %t83 = add i32 0, 3
  %t85 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t82, i32 %t83)
  %t86 = extractvalue {i32, i1} %t85, 0
  %t87 = extractvalue {i32, i1} %t85, 1
  br i1 %t87, label %L215, label %L216, !prof !0
L215:
  br label %L197  ; arithmetic overflow
L216:
  %t88 = load i32, ptr %first_s12673, !range !7
  %t89 = add i32 0, 34
  %t91 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t88, i32 %t89)
  %t92 = extractvalue {i32, i1} %t91, 0
  %t93 = extractvalue {i32, i1} %t91, 1
  br i1 %t93, label %L217, label %L218, !prof !0
L217:
  br label %L197  ; arithmetic overflow
L218:
  %t94 = icmp slt i32 %t86, %a1.first.79
  %t95 = icmp sgt i32 %t86, %a1.last
  %t96 = or i1 %t94, %t95
  %t97 = icmp slt i32 %t92, %a1.first.79
  %t98 = or i1 %t96, %t97
  %t99 = icmp sgt i32 %t92, %a1.last
  %t100 = or i1 %t98, %t99
  %t101 = icmp sle i32 %t86, %t92
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L219, label %L220, !prof !0
L219:
  br label %L197  ; slice bound outside array
L220:
  %t103 = sub i32 %t86, %a1.first.79
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.76, i32 %t103  ; &A (slice'FIRST)
  %a1.first.addr.106 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t86, ptr %a1.first.addr.106
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t92, ptr %a1.last.addr.107
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.109 = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data.110 = extractvalue {ptr, ptr} %fat.109, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t73, ptr %a.data.110, i64 32, i1 false)
  ; [sparrow-http-log.adb:136:13]
  ; ASSIGN .Parent_Id :=
  %t113 = getelementptr i8, ptr %result_s12670, i64 48  ; field
  ; apply Header (symbol)
  %t114 = load ptr, ptr %header__renamed_addr_s12671  ; renamed address
  %fat.115 = load {ptr, ptr}, ptr %t114
  %a.data.116 = extractvalue {ptr, ptr} %fat.115, 0
  %a.bounds.117 = extractvalue {ptr, ptr} %fat.115, 1
  %a1.first.addr.118 = getelementptr inbounds i32, ptr %a.bounds.117, i32 0
  %a1.first.119 = load i32, ptr %a1.first.addr.118
  %a1.last.addr.120 = getelementptr inbounds i32, ptr %a.bounds.117, i32 1
  %a1.last.121 = load i32, ptr %a1.last.addr.120
  %t122 = load i32, ptr %first_s12673, !range !7
  %t123 = add i32 0, 36
  %t125 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t122, i32 %t123)
  %t126 = extractvalue {i32, i1} %t125, 0
  %t127 = extractvalue {i32, i1} %t125, 1
  br i1 %t127, label %L221, label %L222, !prof !0
L221:
  br label %L197  ; arithmetic overflow
L222:
  %t128 = load i32, ptr %first_s12673, !range !7
  %t129 = add i32 0, 51
  %t131 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t128, i32 %t129)
  %t132 = extractvalue {i32, i1} %t131, 0
  %t133 = extractvalue {i32, i1} %t131, 1
  br i1 %t133, label %L223, label %L224, !prof !0
L223:
  br label %L197  ; arithmetic overflow
L224:
  %t134 = icmp slt i32 %t126, %a1.first.119
  %t135 = icmp sgt i32 %t126, %a1.last.121
  %t136 = or i1 %t134, %t135
  %t137 = icmp slt i32 %t132, %a1.first.119
  %t138 = or i1 %t136, %t137
  %t139 = icmp sgt i32 %t132, %a1.last.121
  %t140 = or i1 %t138, %t139
  %t141 = icmp sle i32 %t126, %t132
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L225, label %L226, !prof !0
L225:
  br label %L197  ; slice bound outside array
L226:
  %t143 = sub i32 %t126, %a1.first.119
  %slice.data.144 = getelementptr inbounds [1 x i8], ptr %a.data.116, i32 %t143  ; &A (slice'FIRST)
  %a1.first.addr.146 = getelementptr inbounds i32, ptr %a.bounds.slot.145, i32 0
  store i32 %t126, ptr %a1.first.addr.146
  %a1.last.addr.147 = getelementptr inbounds i32, ptr %a.bounds.slot.145, i32 1
  store i32 %t132, ptr %a1.last.addr.147
  %fat.data.148 = insertvalue {ptr, ptr} undef, ptr %slice.data.144, 0
  %fat.149 = insertvalue {ptr, ptr} %fat.data.148, ptr %a.bounds.slot.145, 1
  %a.data.150 = extractvalue {ptr, ptr} %fat.149, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t113, ptr %a.data.150, i64 16, i1 false)
  ; [sparrow-http-log.adb:137:13]
  ; ASSIGN .Sampled :=
  %t153 = getelementptr i8, ptr %result_s12670, i64 64  ; field
  ; apply Header (symbol)
  %t154 = load ptr, ptr %header__renamed_addr_s12671  ; renamed address
  %fat.155 = load {ptr, ptr}, ptr %t154
  %a.data.156 = extractvalue {ptr, ptr} %fat.155, 0
  %a.bounds.157 = extractvalue {ptr, ptr} %fat.155, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %t162 = load i32, ptr %first_s12673, !range !7
  %t163 = add i32 0, 54
  %t165 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t162, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L227, label %L228, !prof !0
L227:
  br label %L197  ; arithmetic overflow
L228:
  %a.last = sext i32 %t166 to i64
  %t169 = sext i32 %a1.first.159 to i64
  %t170 = sext i32 %a1.last.161 to i64
  %index.offset = sub i64 %a.last, %t169  ; index - first
  %t172 = sub i64 %t170, %t169
  %t173 = add i64 %t172, 1
  %t174 = icmp slt i64 %t173, 1
  %index.room = select i1 %t174, i64 0, i64 %t173  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L229, label %L230, !prof !0
L229:
  br label %L197  ; index check failed
L230:
  %t177 = sext i32 %t166 to i64
  %t178 = sext i32 %a1.first.159 to i64
  %elt.offset = sub nsw i64 %t177, %t178  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.156, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t182
  %t183 = add i8 0, 49
  %t184 = icmp eq i8 %a.elt, %t183
  %t185 = xor i1 %t184, 1
  %t186 = load i1, ptr %t182
  %t187 = and i1 %t186, %t185
  store i1 %t187, ptr %t182
  %t188 = load i1, ptr %t182
  br i1 %t188, label %L232, label %L231  ; try the next choice while none has matched
L232:
  %t189 = add i8 0, 51
  %t190 = icmp eq i8 %a.elt, %t189
  %t191 = xor i1 %t190, 1
  %t192 = load i1, ptr %t182
  %t193 = and i1 %t192, %t191
  store i1 %t193, ptr %t182
  %t194 = load i1, ptr %t182
  br i1 %t194, label %L233, label %L231  ; try the next choice while none has matched
L233:
  %t195 = add i8 0, 53
  %t196 = icmp eq i8 %a.elt, %t195
  %t197 = xor i1 %t196, 1
  %t198 = load i1, ptr %t182
  %t199 = and i1 %t198, %t197
  store i1 %t199, ptr %t182
  %t200 = load i1, ptr %t182
  br i1 %t200, label %L234, label %L231  ; try the next choice while none has matched
L234:
  %t201 = add i8 0, 55
  %t202 = icmp eq i8 %a.elt, %t201
  %t203 = xor i1 %t202, 1
  %t204 = load i1, ptr %t182
  %t205 = and i1 %t204, %t203
  store i1 %t205, ptr %t182
  %t206 = load i1, ptr %t182
  br i1 %t206, label %L235, label %L231  ; try the next choice while none has matched
L235:
  %t207 = add i8 0, 57
  %t208 = icmp eq i8 %a.elt, %t207
  %t209 = xor i1 %t208, 1
  %t210 = load i1, ptr %t182
  %t211 = and i1 %t210, %t209
  store i1 %t211, ptr %t182
  %t212 = load i1, ptr %t182
  br i1 %t212, label %L236, label %L231  ; try the next choice while none has matched
L236:
  %t213 = add i8 0, 98
  %t214 = icmp eq i8 %a.elt, %t213
  %t215 = xor i1 %t214, 1
  %t216 = load i1, ptr %t182
  %t217 = and i1 %t216, %t215
  store i1 %t217, ptr %t182
  %t218 = load i1, ptr %t182
  br i1 %t218, label %L237, label %L231  ; try the next choice while none has matched
L237:
  %t219 = add i8 0, 100
  %t220 = icmp eq i8 %a.elt, %t219
  %t221 = xor i1 %t220, 1
  %t222 = load i1, ptr %t182
  %t223 = and i1 %t222, %t221
  store i1 %t223, ptr %t182
  %t224 = load i1, ptr %t182
  br i1 %t224, label %L238, label %L231  ; try the next choice while none has matched
L238:
  %t225 = add i8 0, 102
  %t226 = icmp eq i8 %a.elt, %t225
  %t227 = xor i1 %t226, 1
  %t228 = load i1, ptr %t182
  %t229 = and i1 %t228, %t227
  store i1 %t229, ptr %t182
  br label %L231
L231:
  %t230 = load i1, ptr %t182
  %t231 = xor i1 %t230, 1
  %t232 = zext i1 %t231 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t232, ptr %t153  ; assignment
  br label %L208
L214:
  ; -- ELSE branch
  ; [sparrow-http-log.adb:140:10]
  ; ASSIGN .Trace_Id :=
  %t234 = getelementptr i8, ptr %result_s12670, i64 0  ; field
  ; apply Random_Hex (function)
  %t235 = add i32 0, 16
  %t238 = icmp sge i32 %t235, 1
  %t239 = icmp sle i32 %t235, 2147483647
  %t240 = and i1 %t238, %t239
  br i1 %t240, label %L240, label %L239, !prof !1
L239:
  br label %L197  ; bound check
L240:
  %t241 = call {ptr, ptr} @sparrow__http__log__random_hex_s4000210170(i32 %t235)
  %a.data.242 = extractvalue {ptr, ptr} %t241, 0
  call void @llvm.memmove.p0.p0.i64(ptr %t234, ptr %a.data.242, i64 32, i1 false)
  ; [sparrow-http-log.adb:141:10]
  ; ASSIGN .Sampled :=
  %t245 = getelementptr i8, ptr %result_s12670, i64 64  ; field
  ; apply Sampled_By_Ratio (function)
  %t247 = getelementptr i8, ptr %result_s12670, i64 0  ; field
  %fat.data.248 = insertvalue {ptr, ptr} undef, ptr %t247, 0
  %fat.249 = insertvalue {ptr, ptr} %fat.data.248, ptr @.bnd10, 1
  %t250 = call i8 @sparrow__http__spans__sampled_by_ratio_s3862502820({ptr, ptr} %fat.249)
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t250, ptr %t245  ; assignment
  br label %L208
  ; -- END IF
L208:
  ; [sparrow-http-log.adb:143:7]
  ; IF statement
  ; -- evaluate condition
  %t251 = load i8, ptr %trust_callers_s12669, !range !8
  %t252 = icmp ne i8 %t251, 0
  br label %Landthen_check244
Landthen_check244:
  br i1 %t252, label %Landthen_right242, label %Landthen_done243
Landthen_right242:
  ; apply Valid_Request_Id (function)
  %t253 = load {ptr, ptr}, ptr %request_id_header_s12667
  %t254 = call i8 @sparrow__http__log__valid_request_id_s3862502820({ptr, ptr} %t253)
  %t255 = icmp ne i8 %t254, 0
  br label %Landthen_merge245
Landthen_merge245:
  br label %Landthen_done243
Landthen_done243:
  %t256 = phi i1 [ false, %Landthen_check244 ], [ %t255, %Landthen_merge245 ]
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br i1 %t258, label %L246, label %L247  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L246:
  ; [sparrow-http-log.adb:144:10]
  ; ASSIGN .Id_Length :=
  %t260 = getelementptr i8, ptr %result_s12670, i64 129  ; field
  %t262 = load {ptr, ptr}, ptr %request_id_header_s12667
  %a.bounds.263 = extractvalue {ptr, ptr} %t262, 1
  %a1.first.addr.264 = getelementptr inbounds i32, ptr %a.bounds.263, i32 0
  %a1.first.265 = load i32, ptr %a1.first.addr.264
  %a1.last.addr.266 = getelementptr inbounds i32, ptr %a.bounds.263, i32 1
  %a1.last.267 = load i32, ptr %a1.last.addr.266
  %t268 = sext i32 %a1.first.265 to i64
  %t269 = sext i32 %a1.last.267 to i64
  %t270 = sub i64 %t269, %t268
  %t271 = add i64 %t270, 1
  %t272 = icmp sgt i64 %t268, %t269
  %t273 = select i1 %t272, i64 0, i64 %t271
  %t276 = sext i32 0 to i64
  %t277 = sext i32 64 to i64
  %t278 = icmp sge i64 %t273, %t276
  %t279 = icmp sle i64 %t273, %t277
  %t280 = and i1 %t278, %t279
  br i1 %t280, label %L249, label %L248, !prof !1
L248:
  br label %L197  ; bound check
L249:
  %t281 = trunc i64 %t273 to i32
  store i32 %t281, ptr %t260  ; assignment
  ; [sparrow-http-log.adb:145:10]
  ; ASSIGN indexed/slice :=
  %t283 = getelementptr i8, ptr %result_s12670, i64 65  ; field
  %t284 = add i32 0, 1
  %t286 = getelementptr i8, ptr %result_s12670, i64 129  ; field
  %t287 = load i32, ptr %t286  ; .Id_Length
  %t288 = sext i32 %t284 to i64
  %t289 = sext i32 %t287 to i64
  %t292 = icmp slt i64 %t288, 1
  %t293 = icmp sgt i64 %t288, 64
  %t294 = or i1 %t292, %t293
  %t295 = icmp slt i64 %t289, 1
  %t296 = or i1 %t294, %t295
  %t297 = icmp sgt i64 %t289, 64
  %t298 = or i1 %t296, %t297
  %t299 = icmp sle i64 %t288, %t289
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L250, label %L251, !prof !0
L250:
  br label %L197  ; slice bound outside array
L251:
  %t301 = sub i64 %t288, 1  ; slice start - array low
  %t302 = sext i64 %t288 to i128
  %t303 = sext i64 %t289 to i128
  %t304 = sub i128 %t303, %t302
  %t305 = add i128 %t304, 1
  %t306 = icmp sgt i128 %t302, %t303
  %t307 = select i1 %t306, i128 0, i128 %t305
  %t308 = trunc i128 %t307 to i64
  %t309 = load {ptr, ptr}, ptr %request_id_header_s12667
  %a.data.311 = extractvalue {ptr, ptr} %t309, 0
  %a.bounds.313 = extractvalue {ptr, ptr} %t309, 1
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.313, i32 0
  %a1.first.315 = load i32, ptr %a1.first.addr.314
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.313, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %t318 = sext i32 %a1.first.315 to i64
  %t319 = sext i32 %a1.last.317 to i64
  %t320 = sub i64 %t319, %t318
  %t321 = add i64 %t320, 1
  %t322 = icmp sgt i64 %t318, %t319
  %t323 = select i1 %t322, i64 0, i64 %t321
  %t324 = icmp ne i64 %t323, %t308
  br i1 %t324, label %L252, label %L253, !prof !0
L252:
  br label %L197  ; length check failed
L253:
  %a.elt.addr.325 = getelementptr inbounds [1 x i8], ptr %t283, i64 %t301  ; &A (component)
  %a.elt.addr.326 = getelementptr inbounds [1 x i8], ptr %a.data.311, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.325, ptr %a.elt.addr.326, i64 %t308, i1 false)
  br label %L241
L247:
  ; -- ELSE branch
  ; [sparrow-http-log.adb:147:10]
  ; ASSIGN .Id_Length :=
  %t328 = getelementptr i8, ptr %result_s12670, i64 129  ; field
  %t331 = getelementptr i8, ptr %result_s12670, i64 0  ; field
  %t329 = add i64 0, 32  ; 'LENGTH (1)
  %t334 = sext i32 0 to i64
  %t335 = sext i32 64 to i64
  %t336 = icmp sge i64 %t329, %t334
  %t337 = icmp sle i64 %t329, %t335
  %t338 = and i1 %t336, %t337
  br i1 %t338, label %L255, label %L254, !prof !1
L254:
  br label %L197  ; bound check
L255:
  %t339 = trunc i64 %t329 to i32
  store i32 %t339, ptr %t328  ; assignment
  ; [sparrow-http-log.adb:148:10]
  ; ASSIGN indexed/slice :=
  %t341 = getelementptr i8, ptr %result_s12670, i64 65  ; field
  %t342 = add i32 0, 1
  %t344 = getelementptr i8, ptr %result_s12670, i64 129  ; field
  %t345 = load i32, ptr %t344  ; .Id_Length
  %t346 = sext i32 %t342 to i64
  %t347 = sext i32 %t345 to i64
  %t350 = icmp slt i64 %t346, 1
  %t351 = icmp sgt i64 %t346, 64
  %t352 = or i1 %t350, %t351
  %t353 = icmp slt i64 %t347, 1
  %t354 = or i1 %t352, %t353
  %t355 = icmp sgt i64 %t347, 64
  %t356 = or i1 %t354, %t355
  %t357 = icmp sle i64 %t346, %t347
  %t358 = and i1 %t356, %t357
  br i1 %t358, label %L256, label %L257, !prof !0
L256:
  br label %L197  ; slice bound outside array
L257:
  %t359 = sub i64 %t346, 1  ; slice start - array low
  %t360 = sext i64 %t346 to i128
  %t361 = sext i64 %t347 to i128
  %t362 = sub i128 %t361, %t360
  %t363 = add i128 %t362, 1
  %t364 = icmp sgt i128 %t360, %t361
  %t365 = select i1 %t364, i128 0, i128 %t363
  %t366 = trunc i128 %t365 to i64
  %t368 = getelementptr i8, ptr %result_s12670, i64 0  ; field
  %t372 = sext i64 1 to i128
  %t373 = sext i64 32 to i128
  %t374 = sub i128 %t373, %t372
  %t375 = add i128 %t374, 1
  %t376 = icmp sgt i128 %t372, %t373
  %t377 = select i1 %t376, i128 0, i128 %t375
  %t378 = trunc i128 %t377 to i64
  %t379 = icmp ne i64 %t378, %t366
  br i1 %t379, label %L258, label %L259, !prof !0
L258:
  br label %L197  ; length check failed
L259:
  %a.elt.addr.380 = getelementptr inbounds [1 x i8], ptr %t341, i64 %t359  ; &A (component)
  %a.elt.addr.381 = getelementptr inbounds [1 x i8], ptr %t368, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.380, ptr %a.elt.addr.381, i64 %t366, i1 false)
  br label %L241
  ; -- END IF
L241:
  ; [sparrow-http-log.adb:150:7]
  ; RETURN from Start_Trace
  %t382 = call ptr @__ada_sec_stack_alloc(i64 133)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t382, ptr %result_s12670, i64 133, i1 false)  ; record return copy
  ret ptr %t382
}


; ============================================================
; FUNCTION Trace_Headers
  ; [sparrow-http-log.adb:153:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__trace_headers_s3234271069(ptr nonnull readonly dereferenceable(1651) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L261, label %L260, !prof !1  ; stack extent probe
L260:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L261
L261:
  %request_s12674 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-http-log.adb:153:81]
  ; RETURN from Trace_Headers
  ; apply Trace_Headers (function)
  ; apply Context (function)
  %t6 = call ptr @sparrow__http__requests__context_s4248556584(ptr %request_s12674)
  %t7 = call {ptr, ptr} @sparrow__http__log__trace_headers_s3418849640(ptr %t6)
  %a.data = extractvalue {ptr, ptr} %t7, 0
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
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
  %t20 = mul i64 %t19, 1
  %a.block.bytes = add i64 %t20, 8  ; bounds and elements together
  %a.bounds.22 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.23 = getelementptr i8, ptr %a.bounds.22, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.22, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.23, ptr %a.data, i64 %t20, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.23, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.22, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Trace_Headers
  ; [sparrow-http-log.adb:155:4]
; ============================================================
define {ptr, ptr} @sparrow__http__log__trace_headers_s3418849640(ptr nonnull readonly dereferenceable(159) %p0) {
entry:
  %trace__renamed_addr_s12676 = alloca ptr  ; renamed address slot
  %t105 = alloca i8
  %context_s12675 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %context_s12675, i64 26  ; field
  store ptr %t6, ptr %trace__renamed_addr_s12676
  ; [sparrow-http-log.adb:158:7]
  ; IF statement
  ; -- evaluate condition
  %t7 = load ptr, ptr %trace__renamed_addr_s12676  ; renamed address
  %t8 = getelementptr i8, ptr %t7, i64 129  ; field
  %t9 = load i32, ptr %t8  ; .Id_Length
  %t10 = add i32 0, 0
  %t11 = icmp eq i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L265, label %L266  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L265:
  ; [sparrow-http-log.adb:159:10]
  ; RETURN from Trace_Headers
  %t14 = getelementptr [0 x i8], ptr @.str5, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t14, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd11, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 1
  %a.block.bytes = add i64 %t29, 8  ; bounds and elements together
  %a.bounds.31 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.32 = getelementptr i8, ptr %a.bounds.31, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.31, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.32, ptr %a.data, i64 %t29, i1 false)
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %a.data.32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr %a.bounds.31, 1
  ret {ptr, ptr} %fat.34
L266:
  br label %L264
  ; -- END IF
L264:
  ; [sparrow-http-log.adb:161:7]
  ; RETURN from Trace_Headers
  %t35 = getelementptr [16 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.36 = insertvalue {ptr, ptr} undef, ptr %t35, 0
  %fat.37 = insertvalue {ptr, ptr} %fat.data.36, ptr @.bnd12, 1
  %t38 = load ptr, ptr %trace__renamed_addr_s12676  ; renamed address
  %t39 = getelementptr i8, ptr %t38, i64 0  ; field
  %t40 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.41 = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat.42 = insertvalue {ptr, ptr} %fat.data.41, ptr @.bnd13, 1
  %t43 = load ptr, ptr %trace__renamed_addr_s12676  ; renamed address
  %t44 = getelementptr i8, ptr %t43, i64 32  ; field
  %t45 = getelementptr [1 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.46 = insertvalue {ptr, ptr} undef, ptr %t45, 0
  %fat.47 = insertvalue {ptr, ptr} %fat.data.46, ptr @.bnd14, 1
  ; [sparrow-http-log.adb:161:81]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t48 = load ptr, ptr %trace__renamed_addr_s12676  ; renamed address
  %t49 = getelementptr i8, ptr %t48, i64 64  ; field
  %t50 = load i8, ptr %t49  ; .Sampled
  %t51 = icmp ne i8 %t50, 0
  br i1 %t51, label %L268, label %L269  ; IF expression condition
L268:
  %t52 = getelementptr [2 x i8], ptr @.str9, i64 0, i64 0
  %fat.data.53 = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat.54 = insertvalue {ptr, ptr} %fat.data.53, ptr @.bnd15, 1
  br label %L270
L270:
  br label %L267
L269:
  %t55 = getelementptr [2 x i8], ptr @.str10, i64 0, i64 0
  %fat.data.56 = insertvalue {ptr, ptr} undef, ptr %t55, 0
  %fat.57 = insertvalue {ptr, ptr} %fat.data.56, ptr @.bnd16, 1
  br label %L271
L271:
  br label %L267
L267:
  %t58 = phi {ptr, ptr} [ %fat.54, %L270 ], [ %fat.57, %L271 ]
  %t60 = getelementptr [14 x i8], ptr @.str11, i64 0, i64 0
  %fat.data.61 = insertvalue {ptr, ptr} undef, ptr %t60, 0
  %fat.62 = insertvalue {ptr, ptr} %fat.data.61, ptr @.bnd17, 1
  ; apply Request_Id (function)
  %t63 = load ptr, ptr %trace__renamed_addr_s12676  ; renamed address
  %t64 = call {ptr, ptr} @sparrow__http__log__request_id_s2508887327(ptr %t63)
  %a.bounds.65 = extractvalue {ptr, ptr} %fat.37, 1
  %a1.first.addr.66 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.67 = load i32, ptr %a1.first.addr.66
  %a1.last.addr.68 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.69 = load i32, ptr %a1.last.addr.68
  %a.data.70 = extractvalue {ptr, ptr} %fat.37, 0
  %fat.data.71 = insertvalue {ptr, ptr} undef, ptr %t39, 0
  %fat.72 = insertvalue {ptr, ptr} %fat.data.71, ptr @.bnd18, 1
  %a.bounds.73 = extractvalue {ptr, ptr} %fat.72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %a.data.78 = extractvalue {ptr, ptr} %fat.72, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %fat.42, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %a.data.84 = extractvalue {ptr, ptr} %fat.42, 0
  %fat.data.85 = insertvalue {ptr, ptr} undef, ptr %t44, 0
  %fat.86 = insertvalue {ptr, ptr} %fat.data.85, ptr @.bnd19, 1
  %a.bounds.87 = extractvalue {ptr, ptr} %fat.86, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %a.data.92 = extractvalue {ptr, ptr} %fat.86, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %fat.47, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %a.data.98 = extractvalue {ptr, ptr} %fat.47, 0
  %a.bounds.99 = extractvalue {ptr, ptr} %t58, 1
  %a1.first.addr.100 = getelementptr inbounds i32, ptr %a.bounds.99, i32 0
  %a1.first.101 = load i32, ptr %a1.first.addr.100
  %a1.last.addr.102 = getelementptr inbounds i32, ptr %a.bounds.99, i32 1
  %a1.last.103 = load i32, ptr %a1.last.addr.102
  %a.data.104 = extractvalue {ptr, ptr} %t58, 0
  store i8 10, ptr %t105
  %fat.data.106 = insertvalue {ptr, ptr} undef, ptr %t105, 0
  %fat.107 = insertvalue {ptr, ptr} %fat.data.106, ptr @.bnd20, 1
  %a.bounds.108 = extractvalue {ptr, ptr} %fat.107, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %a.data.113 = extractvalue {ptr, ptr} %fat.107, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %fat.62, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %a.data.119 = extractvalue {ptr, ptr} %fat.62, 0
  %a.bounds.120 = extractvalue {ptr, ptr} %t64, 1
  %a1.first.addr.121 = getelementptr inbounds i32, ptr %a.bounds.120, i32 0
  %a1.first.122 = load i32, ptr %a1.first.addr.121
  %a1.last.addr.123 = getelementptr inbounds i32, ptr %a.bounds.120, i32 1
  %a1.last.124 = load i32, ptr %a1.last.addr.123
  %a.data.125 = extractvalue {ptr, ptr} %t64, 0
  %t126 = sext i32 %a1.first.67 to i64
  %t127 = sext i32 %a1.last.69 to i64
  %t128 = sub i64 %t127, %t126
  %t129 = add i64 %t128, 1
  %t130 = icmp sgt i64 %t126, %t127
  %t131 = select i1 %t130, i64 0, i64 %t129
  %t132 = sext i32 %a1.first.75 to i64
  %t133 = sext i32 %a1.last.77 to i64
  %t134 = sub i64 %t133, %t132
  %t135 = add i64 %t134, 1
  %t136 = icmp sgt i64 %t132, %t133
  %t137 = select i1 %t136, i64 0, i64 %t135
  %t138 = add i64 %t131, %t137
  %t139 = sext i32 %a1.first.81 to i64
  %t140 = sext i32 %a1.last.83 to i64
  %t141 = sub i64 %t140, %t139
  %t142 = add i64 %t141, 1
  %t143 = icmp sgt i64 %t139, %t140
  %t144 = select i1 %t143, i64 0, i64 %t142
  %t145 = add i64 %t138, %t144
  %t146 = sext i32 %a1.first.89 to i64
  %t147 = sext i32 %a1.last.91 to i64
  %t148 = sub i64 %t147, %t146
  %t149 = add i64 %t148, 1
  %t150 = icmp sgt i64 %t146, %t147
  %t151 = select i1 %t150, i64 0, i64 %t149
  %t152 = add i64 %t145, %t151
  %t153 = sext i32 %a1.first.95 to i64
  %t154 = sext i32 %a1.last.97 to i64
  %t155 = sub i64 %t154, %t153
  %t156 = add i64 %t155, 1
  %t157 = icmp sgt i64 %t153, %t154
  %t158 = select i1 %t157, i64 0, i64 %t156
  %t159 = add i64 %t152, %t158
  %t160 = sext i32 %a1.first.101 to i64
  %t161 = sext i32 %a1.last.103 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = add i64 %t159, %t165
  %t167 = sext i32 %a1.first.110 to i64
  %t168 = sext i32 %a1.last.112 to i64
  %t169 = sub i64 %t168, %t167
  %t170 = add i64 %t169, 1
  %t171 = icmp sgt i64 %t167, %t168
  %t172 = select i1 %t171, i64 0, i64 %t170
  %t173 = add i64 %t166, %t172
  %t174 = sext i32 %a1.first.116 to i64
  %t175 = sext i32 %a1.last.118 to i64
  %t176 = sub i64 %t175, %t174
  %t177 = add i64 %t176, 1
  %t178 = icmp sgt i64 %t174, %t175
  %t179 = select i1 %t178, i64 0, i64 %t177
  %t180 = add i64 %t173, %t179
  %t181 = sext i32 %a1.first.122 to i64
  %t182 = sext i32 %a1.last.124 to i64
  %t183 = sub i64 %t182, %t181
  %t184 = add i64 %t183, 1
  %t185 = icmp sgt i64 %t181, %t182
  %t186 = select i1 %t185, i64 0, i64 %t184
  %t187 = add i64 %t180, %t186
  %t188 = icmp eq i64 %t131, 0
  %t189 = select i1 %t188, i32 %a1.first.75, i32 %a1.first.67  ; result low (null-left → right's low)
  %t190 = icmp eq i64 %t138, 0
  %t191 = select i1 %t190, i32 %a1.first.81, i32 %t189  ; result low (null-left → right's low)
  %t192 = icmp eq i64 %t145, 0
  %t193 = select i1 %t192, i32 %a1.first.89, i32 %t191  ; result low (null-left → right's low)
  %t194 = icmp eq i64 %t152, 0
  %t195 = select i1 %t194, i32 %a1.first.95, i32 %t193  ; result low (null-left → right's low)
  %t196 = icmp eq i64 %t159, 0
  %t197 = select i1 %t196, i32 %a1.first.101, i32 %t195  ; result low (null-left → right's low)
  %t198 = icmp eq i64 %t166, 0
  %t199 = select i1 %t198, i32 %a1.first.110, i32 %t197  ; result low (null-left → right's low)
  %t200 = icmp eq i64 %t173, 0
  %t201 = select i1 %t200, i32 %a1.first.116, i32 %t199  ; result low (null-left → right's low)
  %t202 = icmp eq i64 %t180, 0
  %t203 = select i1 %t202, i32 %a1.first.122, i32 %t201  ; result low (null-left → right's low)
  %t204 = sext i32 %t203 to i64
  %t205 = add i64 %t204, %t187
  %t206 = sub i64 %t205, 1  ; low + total_len - 1
  %t207 = sext i32 %a1.last.124 to i64
  %t208 = select i1 %t202, i64 %t207, i64 %t206  ; result high (null-left → right's high)
  %t209 = icmp ne i64 %t187, 0
  %t211 = sext i32 2147483647 to i64
  %t212 = icmp sgt i64 %t208, %t211
  %t213 = and i1 %t212, %t209  ; upper-bound check (non-null result)
  br i1 %t213, label %L272, label %L273, !prof !0
L272:
  br label %L274
L274:
  %t214 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t214)  ; catenation result upper bound exceeds index subtype
  unreachable
L273:
  %a.block.bytes.215 = add i64 %t187, 8  ; bounds and elements together
  %a.bounds.216 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.215)
  %a.data.217 = getelementptr i8, ptr %a.bounds.216, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.217, ptr %a.data.70, i64 %t131, i1 false)
  %t218 = getelementptr i8, ptr %a.data.217, i64 %t131
  call void @llvm.memcpy.p0.p0.i64(ptr %t218, ptr %a.data.78, i64 %t137, i1 false)
  %t219 = add i64 %t131, %t137  ; past operand 2
  %t220 = getelementptr i8, ptr %a.data.217, i64 %t219
  call void @llvm.memcpy.p0.p0.i64(ptr %t220, ptr %a.data.84, i64 %t144, i1 false)
  %t221 = add i64 %t219, %t144  ; past operand 3
  %t222 = getelementptr i8, ptr %a.data.217, i64 %t221
  call void @llvm.memcpy.p0.p0.i64(ptr %t222, ptr %a.data.92, i64 %t151, i1 false)
  %t223 = add i64 %t221, %t151  ; past operand 4
  %t224 = getelementptr i8, ptr %a.data.217, i64 %t223
  call void @llvm.memcpy.p0.p0.i64(ptr %t224, ptr %a.data.98, i64 %t158, i1 false)
  %t225 = add i64 %t223, %t158  ; past operand 5
  %t226 = getelementptr i8, ptr %a.data.217, i64 %t225
  call void @llvm.memcpy.p0.p0.i64(ptr %t226, ptr %a.data.104, i64 %t165, i1 false)
  %t227 = add i64 %t225, %t165  ; past operand 6
  %t228 = getelementptr i8, ptr %a.data.217, i64 %t227
  call void @llvm.memcpy.p0.p0.i64(ptr %t228, ptr %a.data.113, i64 %t172, i1 false)
  %t229 = add i64 %t227, %t172  ; past operand 7
  %t230 = getelementptr i8, ptr %a.data.217, i64 %t229
  call void @llvm.memcpy.p0.p0.i64(ptr %t230, ptr %a.data.119, i64 %t179, i1 false)
  %t231 = add i64 %t229, %t179  ; past operand 8
  %t232 = getelementptr i8, ptr %a.data.217, i64 %t231
  call void @llvm.memcpy.p0.p0.i64(ptr %t232, ptr %a.data.125, i64 %t186, i1 false)
  %t233 = trunc i64 %t208 to i32
  %a1.first.addr.234 = getelementptr inbounds i32, ptr %a.bounds.216, i32 0
  store i32 %t203, ptr %a1.first.addr.234
  %a1.last.addr.235 = getelementptr inbounds i32, ptr %a.bounds.216, i32 1
  store i32 %t233, ptr %a1.last.addr.235
  %fat.data.236 = insertvalue {ptr, ptr} undef, ptr %a.data.217, 0
  %fat.237 = insertvalue {ptr, ptr} %fat.data.236, ptr %a.bounds.216, 1
  ret {ptr, ptr} %fat.237
}


; Package body elaboration
define void @sparrow__http__log___elab() {
entry:
  ; elaborate No_Fields
  %t5 = load {ptr, ptr}, ptr @sparrow__logs__no_fields
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a1.first.addr.11 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.12 = load i32, ptr %a1.first.addr.11
  %a1.last.addr.13 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.14 = load i32, ptr %a1.last.addr.13
  %t15 = sext i32 %a1.first.12 to i64
  %t16 = sext i32 %a1.last.14 to i64
  %t17 = sub i64 %t16, %t15
  %t18 = add i64 %t17, 1
  %t19 = icmp sgt i64 %t15, %t16
  %t20 = select i1 %t19, i64 0, i64 %t18
  %t21 = call ptr @__ada_allocate (i64 %t20)
  %a.data = extractvalue {ptr, ptr} %t5, 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr %a.data, i64 %t20, i1 false)
  %t23 = call ptr @__ada_allocate (i64 8)  ; bounds for 1 dims
  %a1.first.addr.24 = getelementptr inbounds i32, ptr %t23, i32 0
  store i32 %a1.first, ptr %a1.first.addr.24
  %a1.last.addr.25 = getelementptr inbounds i32, ptr %t23, i32 1
  store i32 %a1.last, ptr %a1.last.addr.25
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t21, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %t23, 1
  store {ptr, ptr} %fat, ptr @sparrow__http__log__no_fields
  store i1 true, ptr @sparrow__http__log__request_id_s2508887327.elab  ; Request_Id body elaborated
  store i1 true, ptr @sparrow__http__log__request_id_s3418849640.elab  ; Request_Id body elaborated
  store i1 true, ptr @sparrow__http__log__request_id_s3234271069.elab  ; Request_Id body elaborated
  store i1 true, ptr @sparrow__http__log__trace_id_s2508887327.elab  ; Trace_Id body elaborated
  store i1 true, ptr @sparrow__http__log__span_id_s2508887327.elab  ; Span_Id body elaborated
  store i1 true, ptr @sparrow__http__log__parent_id_s2508887327.elab  ; Parent_Id body elaborated
  store i1 true, ptr @sparrow__http__log__trace_fields_s3377647774.elab  ; Trace_Fields body elaborated
  store i1 true, ptr @sparrow__http__log__debug_s4110951024.elab  ; Debug body elaborated
  store i1 true, ptr @sparrow__http__log__info_s4110951024.elab  ; Info body elaborated
  store i1 true, ptr @sparrow__http__log__warning_s4110951024.elab  ; Warning body elaborated
  store i1 true, ptr @sparrow__http__log__error_s4110951024.elab  ; Error body elaborated
  store i1 true, ptr @sparrow__http__log__debug_s2184953789.elab  ; Debug body elaborated
  store i1 true, ptr @sparrow__http__log__info_s2184953789.elab  ; Info body elaborated
  store i1 true, ptr @sparrow__http__log__warning_s2184953789.elab  ; Warning body elaborated
  store i1 true, ptr @sparrow__http__log__error_s2184953789.elab  ; Error body elaborated
  store i1 true, ptr @sparrow__http__log__valid_traceparent_s3862502820.elab  ; Valid_Traceparent body elaborated
  store i1 true, ptr @sparrow__http__log__valid_request_id_s3862502820.elab  ; Valid_Request_Id body elaborated
  store i1 true, ptr @sparrow__http__log__start_trace_s2968638132.elab  ; Start_Trace body elaborated
  store i1 true, ptr @sparrow__http__log__trace_headers_s3234271069.elab  ; Trace_Headers body elaborated
  store i1 true, ptr @sparrow__http__log__trace_headers_s3418849640.elab  ; Trace_Headers body elaborated
  store i1 true, ptr @sparrow__http__log.elab  ; Log body elaborated
  ret void
}


; String constants
@sparrow__http__log.elab = linkonce_odr global i1 false
@sparrow__http__log__debug_s2184953789.elab = linkonce_odr global i1 false
@sparrow__http__log__info_s2184953789.elab = linkonce_odr global i1 false
@sparrow__http__log__warning_s2184953789.elab = linkonce_odr global i1 false
@sparrow__http__log__error_s2184953789.elab = linkonce_odr global i1 false
@sparrow__http__log__debug_s4110951024.elab = linkonce_odr global i1 false
@sparrow__http__log__info_s4110951024.elab = linkonce_odr global i1 false
@sparrow__http__log__warning_s4110951024.elab = linkonce_odr global i1 false
@sparrow__http__log__error_s4110951024.elab = linkonce_odr global i1 false
@sparrow__http__log__trace_fields_s3377647774.elab = linkonce_odr global i1 false
@sparrow__http__log__request_id_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__log__request_id_s3418849640.elab = linkonce_odr global i1 false
@sparrow__http__log__request_id_s2508887327.elab = linkonce_odr global i1 false
@sparrow__http__log__trace_id_s2508887327.elab = linkonce_odr global i1 false
@sparrow__http__log__span_id_s2508887327.elab = linkonce_odr global i1 false
@sparrow__http__log__parent_id_s2508887327.elab = linkonce_odr global i1 false
@sparrow__http__log__trace_headers_s3234271069.elab = linkonce_odr global i1 false
@sparrow__http__log__trace_headers_s3418849640.elab = linkonce_odr global i1 false
@sparrow__http__log__start_trace_s2968638132.elab = linkonce_odr global i1 false
@sparrow__http__log__valid_traceparent_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__log__valid_request_id_s3862502820.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str1 = private unnamed_addr constant [10 x i8] c"request_id", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [10 x i8] c"request_id", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 10]  ; static bounds for 1 dims
@.str3 = private unnamed_addr constant [8 x i8] c"trace_id", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@sparrow__http__log__is_hex_s3862502820.elab = linkonce_odr global i1 false
@sparrow__http__log__all_zeros_s3862502820.elab = linkonce_odr global i1 false
@.str4 = private unnamed_addr constant [3 x i8] c"00-", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 3]  ; static bounds for 1 dims
@sparrow__http__log__random_hex_s4000210170.elab = linkonce_odr global i1 false
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [16 x i8] c"traceparent: 00-", align 2
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [1 x i8] c"-", align 2
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [2 x i8] c"01", align 2
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str10 = private unnamed_addr constant [2 x i8] c"00", align 2
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str11 = private unnamed_addr constant [14 x i8] c"X-Request-Id: ", align 2
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 1, i32 32]  ; static bounds for 1 dims
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims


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
  br i1 %stack.fits, label %L670, label %L669, !prof !1  ; stack extent probe
L669:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L670
L670:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L672, label %L671, !prof !1
L671:
  br label %L673
L673:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L672:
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
declare {ptr, ptr} @sparrow__http__log__field_s3890918758({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__logs__field_s3890918758({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare {ptr, ptr} @sparrow__logs___26_s4088468338({ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
declare i8 @sparrow__logs__enabled_s2965963150(i8)  ; SEPARATE-boundary callee
declare void @sparrow__logs__log_s2918265702(i8, {ptr, ptr}, {ptr, ptr})  ; SEPARATE-boundary callee
@sparrow__logs__no_fields = external global {ptr, ptr}  ; SEPARATE-boundary data
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i8 0, i8 3}
!10 = !{i32 0, i32 -2147483648}
