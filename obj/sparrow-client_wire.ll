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

  ; [sparrow-client_wire.ads:17:4]
  ; CONST Max_Host_Length : i32

; ============================================================
; FUNCTION Consistent
  ; [sparrow-client_wire.ads:32:4]
; ============================================================
define i8 @sparrow__client_wire__consistent_s2992907458(ptr nonnull readonly dereferenceable(23) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %url_s11931 = alloca {ptr, ptr}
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
  %parts_s11930 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %url_s11931
  ; [sparrow-client_wire.ads:34:7]
  ; RETURN from Consistent
  %t6 = getelementptr i8, ptr %parts_s11930, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Valid
  %t9 = icmp ne i8 %t7, 0
  %t10 = xor i1 %t9, 1
  %t8 = zext i1 %t10 to i8
  %t11 = icmp ne i8 %t8, 0
  br label %Lorelse_check5
Lorelse_check5:
  br i1 %t11, label %Lorelse_done4, label %Lorelse_right3
Lorelse_right3:
  ; apply Length (function)
  %t13 = getelementptr i8, ptr %parts_s11930, i64 0  ; field
  %t14 = load i8, ptr %t13  ; .Valid
  %t16 = icmp eq i8 %t14, 1
  br i1 %t16, label %L7, label %L6, !prof !1
L6:
  br label %L8
L8:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; discriminant check failed
  unreachable
L7:
  %t18 = getelementptr i8, ptr %parts_s11930, i64 2  ; field
  %t19 = call i32 @sparrow__encoding__length_s3860430708(ptr %t18)
  %t20 = add i32 0, 1
  %t22 = icmp sge i32 %t19, %t20
  %t23 = icmp sle i32 %t19, 255
  %t24 = and i1 %t22, %t23
  %t25 = zext i1 %t24 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check11
Landthen_check11:
  br i1 %t26, label %Landthen_right9, label %Landthen_done10
Landthen_right9:
  ; apply Within (function)
  %t28 = getelementptr i8, ptr %parts_s11930, i64 0  ; field
  %t29 = load i8, ptr %t28  ; .Valid
  %t31 = icmp eq i8 %t29, 1
  br i1 %t31, label %L13, label %L12, !prof !1
L12:
  br label %L8  ; discriminant check failed
L13:
  %t32 = getelementptr i8, ptr %parts_s11930, i64 2  ; field
  %t33 = load {ptr, ptr}, ptr %url_s11931
  %t34 = call i8 @sparrow__encoding__within_s3296041068(ptr %t32, {ptr, ptr} %t33)
  %t35 = icmp ne i8 %t34, 0
  br label %Landthen_merge14
Landthen_merge14:
  br label %Landthen_done10
Landthen_done10:
  %t36 = phi i1 [ false, %Landthen_check11 ], [ %t35, %Landthen_merge14 ]
  %t37 = zext i1 %t36 to i8
  %t38 = icmp ne i8 %t37, 0
  br label %Landthen_check17
Landthen_check17:
  br i1 %t38, label %Landthen_right15, label %Landthen_done16
Landthen_right15:
  ; apply Within (function)
  %t40 = getelementptr i8, ptr %parts_s11930, i64 0  ; field
  %t41 = load i8, ptr %t40  ; .Valid
  %t43 = icmp eq i8 %t41, 1
  br i1 %t43, label %L19, label %L18, !prof !1
L18:
  br label %L8  ; discriminant check failed
L19:
  %t44 = getelementptr i8, ptr %parts_s11930, i64 15  ; field
  %t45 = load {ptr, ptr}, ptr %url_s11931
  %t46 = call i8 @sparrow__encoding__within_s3296041068(ptr %t44, {ptr, ptr} %t45)
  %t47 = icmp ne i8 %t46, 0
  br label %Landthen_merge20
Landthen_merge20:
  br label %Landthen_done16
Landthen_done16:
  %t48 = phi i1 [ false, %Landthen_check17 ], [ %t47, %Landthen_merge20 ]
  %t49 = zext i1 %t48 to i8
  %t50 = icmp ne i8 %t49, 0
  br label %Lorelse_merge21
Lorelse_merge21:
  br label %Lorelse_done4
Lorelse_done4:
  %t51 = phi i1 [ true, %Lorelse_check5 ], [ %t50, %Lorelse_merge21 ]
  %t52 = zext i1 %t51 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t52
}

  ; [sparrow-client_wire.ads:46:4]
  ; CONST Max_Headers : i32

; ============================================================
; FUNCTION Consistent
  ; [sparrow-client_wire.ads:86:4]
; ============================================================
define i8 @sparrow__client_wire__consistent_s2664180412(ptr nonnull readonly dereferenceable(1623) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %answer_s11953 = alloca {ptr, ptr}
  %t38 = alloca i8
  %index_s12031 = alloca i8  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L23, label %L22, !prof !1  ; stack extent probe
L22:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L23
L23:
  %head_s11952 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %answer_s11953
  ; [sparrow-client_wire.ads:88:7]
  ; RETURN from Consistent
  %t6 = getelementptr i8, ptr %head_s11952, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Outcome
  %t9 = icmp ne i8 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Lorelse_check26
Lorelse_check26:
  br i1 %t11, label %Lorelse_done25, label %Lorelse_right24
Lorelse_right24:
  %t13 = getelementptr i8, ptr %head_s11952, i64 0  ; field
  %t14 = load i8, ptr %t13  ; .Outcome
  %t16 = icmp eq i8 %t14, 0
  br i1 %t16, label %L28, label %L27, !prof !1
L27:
  br label %L29
L29:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; discriminant check failed
  unreachable
L28:
  %t18 = getelementptr i8, ptr %head_s11952, i64 1610  ; field
  %t19 = load i32, ptr %t18  ; .Head_Length
  %t21 = load {ptr, ptr}, ptr %answer_s11953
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
  br label %Landthen_check32
Landthen_check32:
  br i1 %t36, label %Landthen_right30, label %Landthen_done31
Landthen_right30:
  ; [sparrow-client_wire.ads:89:26]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t38
  ; [sparrow-client_wire.ads:89:26]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t39 = add i32 0, 1
  %t41 = getelementptr i8, ptr %head_s11952, i64 0  ; field
  %t42 = load i8, ptr %t41  ; .Outcome
  %t44 = icmp eq i8 %t42, 0
  br i1 %t44, label %L36, label %L35, !prof !1
L35:
  br label %L29  ; discriminant check failed
L36:
  %t45 = getelementptr i8, ptr %head_s11952, i64 1609  ; field
  %t46 = load i8, ptr %t45  ; .Header_Total
  %t47 = sext i8 %t46 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = trunc i32 %t39 to i8
  %t49 = trunc i32 %t47 to i8
  %t50 = icmp sgt i32 %t39, %t47
  br i1 %t50, label %L40, label %L37, !prof !5  ; -> loop.exit / loop.init
L37:
  store i8 %Index.range.null, ptr %index_s12031
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L38
L38:
  %t52 = load i8, ptr %index_s12031
  ; -- the predicate, for this value of the loop parameter
  ; apply Within (function)
  %t54 = getelementptr i8, ptr %head_s11952, i64 0  ; field
  %t55 = load i8, ptr %t54  ; .Outcome
  %t57 = icmp eq i8 %t55, 0
  br i1 %t57, label %L42, label %L41, !prof !1
L41:
  br label %L29  ; discriminant check failed
L42:
  %t58 = getelementptr i8, ptr %head_s11952, i64 9  ; field
  %t59 = load i8, ptr %index_s12031, !range !7
  %t60 = sext i8 %t59 to i32
  %index.below.first = icmp slt i32 %t60, 1
  %index.above.last = icmp sgt i32 %t60, 100
  %t63 = or i1 %index.below.first, %index.above.last
  br i1 %t63, label %L43, label %L44, !prof !0
L43:
  br label %L29  ; index check failed
L44:
  %t64 = zext i32 %t60 to i64
  %elt.offset = sub nsw i64 %t64, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %t58, i64 %elt.offset  ; &A (I) (composite component)
  %t67 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t68 = load {ptr, ptr}, ptr %answer_s11953
  %t69 = call i8 @sparrow__encoding__within_s3296041068(ptr %t67, {ptr, ptr} %t68)
  %t70 = icmp ne i8 %t69, 0
  br label %Landthen_check47
Landthen_check47:
  br i1 %t70, label %Landthen_right45, label %Landthen_done46
Landthen_right45:
  ; apply Within (function)
  %t72 = getelementptr i8, ptr %head_s11952, i64 0  ; field
  %t73 = load i8, ptr %t72  ; .Outcome
  %t75 = icmp eq i8 %t73, 0
  br i1 %t75, label %L49, label %L48, !prof !1
L48:
  br label %L29  ; discriminant check failed
L49:
  %t76 = getelementptr i8, ptr %head_s11952, i64 9  ; field
  %t77 = load i8, ptr %index_s12031, !range !7
  %t78 = sext i8 %t77 to i32
  %index.below.first.79 = icmp slt i32 %t78, 1
  %index.above.last.80 = icmp sgt i32 %t78, 100
  %t81 = or i1 %index.below.first.79, %index.above.last.80
  br i1 %t81, label %L50, label %L51, !prof !0
L50:
  br label %L29  ; index check failed
L51:
  %t82 = zext i32 %t78 to i64
  %elt.offset.83 = sub nsw i64 %t82, 1  ; index - A'FIRST
  %a.elt.addr.84 = getelementptr inbounds [16 x i8], ptr %t76, i64 %elt.offset.83  ; &A (I) (composite component)
  %t85 = getelementptr i8, ptr %a.elt.addr.84, i64 8  ; field
  %t86 = load {ptr, ptr}, ptr %answer_s11953
  %t87 = call i8 @sparrow__encoding__within_s3296041068(ptr %t85, {ptr, ptr} %t86)
  %t88 = icmp ne i8 %t87, 0
  br label %Landthen_merge52
Landthen_merge52:
  br label %Landthen_done46
Landthen_done46:
  %t89 = phi i1 [ false, %Landthen_check47 ], [ %t88, %Landthen_merge52 ]
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br i1 %t91, label %L53, label %L54  ; the predicate decides / the domain goes on
L54:
  br label %L34
L53:
  br label %L39
L39:
  %Index.at.last = icmp eq i8 %t52, %t49
  br i1 %Index.at.last, label %L40, label %L55  ; -> loop.exit / loop.inc
L55:
  %t93 = add nsw i8 %t52, 1
  store i8 %t93, ptr %index_s12031
  br label %L38
L40:
  br label %L33
  ; -- the predicate decided the value before the domain ran out
L34:
  store i8 0, ptr %t38
  br label %L33
L33:
  %t94 = load i8, ptr %t38
  %t95 = icmp ne i8 %t94, 0
  br label %Landthen_merge56
Landthen_merge56:
  br label %Landthen_done31
Landthen_done31:
  %t96 = phi i1 [ false, %Landthen_check32 ], [ %t95, %Landthen_merge56 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_merge57
Lorelse_merge57:
  br label %Lorelse_done25
Lorelse_done25:
  %t99 = phi i1 [ true, %Lorelse_check26 ], [ %t98, %Lorelse_merge57 ]
  %t100 = zext i1 %t99 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t100
}


; ============================================================
; FUNCTION Lower
  ; [sparrow-client_wire.adb:5:4]
; ============================================================
define i8 @sparrow__client_wire__lower_s3252237061(i8 %p0) inlinehint {
entry:
  %symbol_s11958 = alloca i8
  store i8 %p0, ptr %symbol_s11958
  ; [sparrow-client_wire.adb:6:7]
  ; RETURN from Lower
  ; [sparrow-client_wire.adb:6:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %symbol_s11958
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
  br i1 %t15, label %L61, label %L62  ; IF expression condition
L61:
  %t18 = load i8, ptr %symbol_s11958
  %t19 = zext i8 %t18 to i32
  %t20 = add i32 0, 32
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L63, label %L64, !prof !0
L63:
  br label %L65
L65:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L64:
  %t26 = icmp slt i32 %t23, 0
  br i1 %t26, label %L68, label %L66, !prof !0
L66:
  %t27 = icmp sgt i32 %t23, 255
  br i1 %t27, label %L68, label %L67, !prof !0
L68:
  br label %L65  ; 'VAL
L67:
  %t28 = trunc i32 %t23 to i8
  br label %L69
L69:
  br label %L60
L62:
  %t29 = load i8, ptr %symbol_s11958
  br label %L70
L70:
  br label %L60
L60:
  %t30 = phi i8 [ %t28, %L69 ], [ %t29, %L70 ]
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L72, label %L71, !prof !1
L71:
  br label %L65  ; bound check
L72:
  ret i8 %t30
}


; ============================================================
; FUNCTION Same_Text
  ; [sparrow-client_wire.adb:8:4]
; ============================================================
define i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %text_s11960 = alloca {ptr, ptr}
  %name_s11961 = alloca {ptr, ptr}
  %t35 = alloca i8
  %offset_s12032 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s11960
  store {ptr, ptr} %p1, ptr %name_s11961
  ; [sparrow-client_wire.adb:10:7]
  ; RETURN from Same_Text
  %t6 = load {ptr, ptr}, ptr %text_s11960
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
  %t19 = load {ptr, ptr}, ptr %name_s11961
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
  br label %Landthen_check77
Landthen_check77:
  br i1 %t33, label %Landthen_right75, label %Landthen_done76
Landthen_right75:
  ; [sparrow-client_wire.adb:10:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t35
  ; [sparrow-client_wire.adb:10:17]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t36 = add i32 0, 0
  %t38 = load {ptr, ptr}, ptr %text_s11960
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
  br i1 %t55, label %L80, label %L81, !prof !0
L80:
  br label %L82
L82:
  %t56 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t56)  ; arithmetic overflow
  unreachable
L81:
  %t59 = sext i32 -2147483648 to i64
  %t60 = sext i32 2147483647 to i64
  %t61 = icmp sge i64 %t54, %t59
  %t62 = icmp sle i64 %t54, %t60
  %t63 = and i1 %t61, %t62
  br i1 %t63, label %L84, label %L83, !prof !1
L83:
  br label %L82  ; bound check
L84:
  %t64 = trunc i64 %t54 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t36, %t64
  br i1 %Offset.range.null, label %L88, label %L85, !prof !5  ; -> loop.exit / loop.init
L85:
  store i32 %t36, ptr %offset_s12032
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L86
L86:
  %t67 = load i32, ptr %offset_s12032
  ; -- the predicate, for this value of the loop parameter
  ; apply Lower (function)
  ; apply Text (symbol)
  %t68 = load {ptr, ptr}, ptr %text_s11960
  %a.data = extractvalue {ptr, ptr} %t68, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t68, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t76 = load {ptr, ptr}, ptr %text_s11960
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %t80 = load i32, ptr %offset_s12032
  %t82 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L89, label %L90, !prof !0
L89:
  br label %L82  ; arithmetic overflow
L90:
  %a.last = sext i32 %t83 to i64
  %t86 = sext i32 %a1.first.72 to i64
  %t87 = sext i32 %a1.last.74 to i64
  %index.offset = sub i64 %a.last, %t86  ; index - first
  %t89 = sub i64 %t87, %t86
  %t90 = add i64 %t89, 1
  %t91 = icmp slt i64 %t90, 1
  %index.room = select i1 %t91, i64 0, i64 %t90  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L91, label %L92, !prof !0
L91:
  br label %L82  ; index check failed
L92:
  %t94 = sext i32 %t83 to i64
  %t95 = sext i32 %a1.first.72 to i64
  %elt.offset = sub nsw i64 %t94, %t95  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t101 = zext i8 %a.elt to i32
  %t102 = icmp sge i32 %t101, 0
  %t103 = icmp sle i32 %t101, 255
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L94, label %L93, !prof !1
L93:
  br label %L82  ; bound check
L94:
  %t105 = call i8 @sparrow__client_wire__lower_s3252237061(i8 %a.elt)
  ; apply Lower (function)
  ; apply Name (symbol)
  %t106 = load {ptr, ptr}, ptr %name_s11961
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t114 = load {ptr, ptr}, ptr %name_s11961
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t118 = load i32, ptr %offset_s12032
  %t120 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.117, i32 %t118)
  %t121 = extractvalue {i32, i1} %t120, 0
  %t122 = extractvalue {i32, i1} %t120, 1
  br i1 %t122, label %L95, label %L96, !prof !0
L95:
  br label %L82  ; arithmetic overflow
L96:
  %a.last.123 = sext i32 %t121 to i64
  %t124 = sext i32 %a1.first.110 to i64
  %t125 = sext i32 %a1.last.112 to i64
  %index.offset.126 = sub i64 %a.last.123, %t124  ; index - first
  %t127 = sub i64 %t125, %t124
  %t128 = add i64 %t127, 1
  %t129 = icmp slt i64 %t128, 1
  %index.room.130 = select i1 %t129, i64 0, i64 %t128  ; the elements
  %index.outside.131 = icmp uge i64 %index.offset.126, %index.room.130
  br i1 %index.outside.131, label %L97, label %L98, !prof !0
L97:
  br label %L82  ; index check failed
L98:
  %t132 = sext i32 %t121 to i64
  %t133 = sext i32 %a1.first.110 to i64
  %elt.offset.134 = sub nsw i64 %t132, %t133  ; index - A'FIRST
  %a.elt.addr.135 = getelementptr inbounds i8, ptr %a.data.107, i64 %elt.offset.134  ; &A (I)
  %a.elt.136 = load i8, ptr %a.elt.addr.135  ; A (I)
  %t139 = zext i8 %a.elt.136 to i32
  %t140 = icmp sge i32 %t139, 0
  %t141 = icmp sle i32 %t139, 255
  %t142 = and i1 %t140, %t141
  br i1 %t142, label %L100, label %L99, !prof !1
L99:
  br label %L82  ; bound check
L100:
  %t143 = call i8 @sparrow__client_wire__lower_s3252237061(i8 %a.elt.136)
  %t144 = icmp eq i8 %t105, %t143
  %t145 = zext i1 %t144 to i8
  %t146 = icmp ne i8 %t145, 0
  br i1 %t146, label %L101, label %L102  ; the predicate decides / the domain goes on
L102:
  br label %L79
L101:
  br label %L87
L87:
  %Offset.at.last = icmp eq i32 %t67, %t64
  br i1 %Offset.at.last, label %L88, label %L103  ; -> loop.exit / loop.inc
L103:
  %t148 = add nsw i32 %t67, 1
  store i32 %t148, ptr %offset_s12032
  br label %L86
L88:
  br label %L78
  ; -- the predicate decided the value before the domain ran out
L79:
  store i8 0, ptr %t35
  br label %L78
L78:
  %t149 = load i8, ptr %t35
  %t150 = icmp ne i8 %t149, 0
  br label %Landthen_merge104
Landthen_merge104:
  br label %Landthen_done76
Landthen_done76:
  %t151 = phi i1 [ false, %Landthen_check77 ], [ %t150, %Landthen_merge104 ]
  %t152 = zext i1 %t151 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t152
}


; ============================================================
; FUNCTION Is_Token
  ; [sparrow-client_wire.adb:14:4]
; ============================================================
define i8 @sparrow__client_wire__is_token_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s11964 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %symbol_s11964
  ; [sparrow-client_wire.adb:15:14]
  ; RETURN from Is_Token
  %t5 = load i8, ptr %symbol_s11964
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
  br i1 %t18, label %L108, label %L107  ; try the next choice while none has matched
L108:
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
  br i1 %t30, label %L109, label %L107  ; try the next choice while none has matched
L109:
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
  br i1 %t42, label %L110, label %L107  ; try the next choice while none has matched
L110:
  %t43 = add i8 0, 33
  %t44 = icmp eq i8 %t5, %t43
  %t45 = xor i1 %t44, 1
  %t46 = load i1, ptr %t6
  %t47 = and i1 %t46, %t45
  store i1 %t47, ptr %t6
  %t48 = load i1, ptr %t6
  br i1 %t48, label %L111, label %L107  ; try the next choice while none has matched
L111:
  %t49 = add i8 0, 35
  %t50 = icmp eq i8 %t5, %t49
  %t51 = xor i1 %t50, 1
  %t52 = load i1, ptr %t6
  %t53 = and i1 %t52, %t51
  store i1 %t53, ptr %t6
  %t54 = load i1, ptr %t6
  br i1 %t54, label %L112, label %L107  ; try the next choice while none has matched
L112:
  %t55 = add i8 0, 36
  %t56 = icmp eq i8 %t5, %t55
  %t57 = xor i1 %t56, 1
  %t58 = load i1, ptr %t6
  %t59 = and i1 %t58, %t57
  store i1 %t59, ptr %t6
  %t60 = load i1, ptr %t6
  br i1 %t60, label %L113, label %L107  ; try the next choice while none has matched
L113:
  %t61 = add i8 0, 37
  %t62 = icmp eq i8 %t5, %t61
  %t63 = xor i1 %t62, 1
  %t64 = load i1, ptr %t6
  %t65 = and i1 %t64, %t63
  store i1 %t65, ptr %t6
  %t66 = load i1, ptr %t6
  br i1 %t66, label %L114, label %L107  ; try the next choice while none has matched
L114:
  %t67 = add i8 0, 38
  %t68 = icmp eq i8 %t5, %t67
  %t69 = xor i1 %t68, 1
  %t70 = load i1, ptr %t6
  %t71 = and i1 %t70, %t69
  store i1 %t71, ptr %t6
  %t72 = load i1, ptr %t6
  br i1 %t72, label %L115, label %L107  ; try the next choice while none has matched
L115:
  %t73 = add i8 0, 39
  %t74 = icmp eq i8 %t5, %t73
  %t75 = xor i1 %t74, 1
  %t76 = load i1, ptr %t6
  %t77 = and i1 %t76, %t75
  store i1 %t77, ptr %t6
  %t78 = load i1, ptr %t6
  br i1 %t78, label %L116, label %L107  ; try the next choice while none has matched
L116:
  %t79 = add i8 0, 42
  %t80 = icmp eq i8 %t5, %t79
  %t81 = xor i1 %t80, 1
  %t82 = load i1, ptr %t6
  %t83 = and i1 %t82, %t81
  store i1 %t83, ptr %t6
  %t84 = load i1, ptr %t6
  br i1 %t84, label %L117, label %L107  ; try the next choice while none has matched
L117:
  %t85 = add i8 0, 43
  %t86 = icmp eq i8 %t5, %t85
  %t87 = xor i1 %t86, 1
  %t88 = load i1, ptr %t6
  %t89 = and i1 %t88, %t87
  store i1 %t89, ptr %t6
  %t90 = load i1, ptr %t6
  br i1 %t90, label %L118, label %L107  ; try the next choice while none has matched
L118:
  %t91 = add i8 0, 45
  %t92 = icmp eq i8 %t5, %t91
  %t93 = xor i1 %t92, 1
  %t94 = load i1, ptr %t6
  %t95 = and i1 %t94, %t93
  store i1 %t95, ptr %t6
  %t96 = load i1, ptr %t6
  br i1 %t96, label %L119, label %L107  ; try the next choice while none has matched
L119:
  %t97 = add i8 0, 46
  %t98 = icmp eq i8 %t5, %t97
  %t99 = xor i1 %t98, 1
  %t100 = load i1, ptr %t6
  %t101 = and i1 %t100, %t99
  store i1 %t101, ptr %t6
  %t102 = load i1, ptr %t6
  br i1 %t102, label %L120, label %L107  ; try the next choice while none has matched
L120:
  %t103 = add i8 0, 94
  %t104 = icmp eq i8 %t5, %t103
  %t105 = xor i1 %t104, 1
  %t106 = load i1, ptr %t6
  %t107 = and i1 %t106, %t105
  store i1 %t107, ptr %t6
  %t108 = load i1, ptr %t6
  br i1 %t108, label %L121, label %L107  ; try the next choice while none has matched
L121:
  %t109 = add i8 0, 95
  %t110 = icmp eq i8 %t5, %t109
  %t111 = xor i1 %t110, 1
  %t112 = load i1, ptr %t6
  %t113 = and i1 %t112, %t111
  store i1 %t113, ptr %t6
  %t114 = load i1, ptr %t6
  br i1 %t114, label %L122, label %L107  ; try the next choice while none has matched
L122:
  %t115 = add i8 0, 96
  %t116 = icmp eq i8 %t5, %t115
  %t117 = xor i1 %t116, 1
  %t118 = load i1, ptr %t6
  %t119 = and i1 %t118, %t117
  store i1 %t119, ptr %t6
  %t120 = load i1, ptr %t6
  br i1 %t120, label %L123, label %L107  ; try the next choice while none has matched
L123:
  %t121 = add i8 0, 124
  %t122 = icmp eq i8 %t5, %t121
  %t123 = xor i1 %t122, 1
  %t124 = load i1, ptr %t6
  %t125 = and i1 %t124, %t123
  store i1 %t125, ptr %t6
  %t126 = load i1, ptr %t6
  br i1 %t126, label %L124, label %L107  ; try the next choice while none has matched
L124:
  %t127 = add i8 0, 126
  %t128 = icmp eq i8 %t5, %t127
  %t129 = xor i1 %t128, 1
  %t130 = load i1, ptr %t6
  %t131 = and i1 %t130, %t129
  store i1 %t131, ptr %t6
  br label %L107
L107:
  %t132 = load i1, ptr %t6
  %t133 = xor i1 %t132, 1
  %t134 = zext i1 %t133 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t134
}


; ============================================================
; FUNCTION Is_Digit
  ; [sparrow-client_wire.adb:18:4]
; ============================================================
define i8 @sparrow__client_wire__is_digit_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s11966 = alloca i8
  store i8 %p0, ptr %symbol_s11966
  ; [sparrow-client_wire.adb:18:64]
  ; RETURN from Is_Digit
  %t5 = load i8, ptr %symbol_s11966
  %t6 = add i8 0, 48
  %t7 = add i8 0, 57
  %t8 = zext i8 %t5 to i32
  %t9 = zext i8 %t6 to i32
  %t10 = zext i8 %t7 to i32
  %t11 = icmp sge i32 %t8, %t9
  %t12 = icmp sle i32 %t8, %t10
  %t13 = and i1 %t11, %t12
  %t14 = zext i1 %t13 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t14
}


; ============================================================
; FUNCTION Digit
  ; [sparrow-client_wire.adb:20:4]
; ============================================================
define i32 @sparrow__client_wire__digit_s3615789739(i8 %p0) inlinehint {
entry:
  %symbol_s11968 = alloca i8
  store i8 %p0, ptr %symbol_s11968
  ; [sparrow-client_wire.adb:20:72]
  ; RETURN from Digit
  %t6 = load i8, ptr %symbol_s11968
  %t7 = zext i8 %t6 to i32
  %t9 = add i8 0, 48
  %t10 = zext i8 %t9 to i32
  %t12 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t7, i32 %t10)
  %t13 = extractvalue {i32, i1} %t12, 0
  %t14 = extractvalue {i32, i1} %t12, 1
  br i1 %t14, label %L129, label %L130, !prof !0
L129:
  br label %L131
L131:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; arithmetic overflow
  unreachable
L130:
  %t18 = icmp sge i32 %t13, 0
  %t19 = icmp sle i32 %t13, 2147483647
  %t20 = and i1 %t18, %t19
  br i1 %t20, label %L133, label %L132, !prof !1
L132:
  br label %L131  ; bound check
L133:
  ret i32 %t13
}


; ============================================================
; FUNCTION Split_Url
  ; [sparrow-client_wire.adb:26:4]
; ============================================================
define ptr @sparrow__client_wire__split_url_s2633336377({ptr, ptr} %p0) {
entry:
  %url_s11969 = alloca {ptr, ptr}
  %rejected_s11970 = alloca [23 x i8], align 8  ; record type
  %secure_s11971 = alloca i8, align 4
  %rest_s11972 = alloca i32
  %authority_last_s11973 = alloca i32
  %host_first_s11974 = alloca i32
  %host_last_s11975 = alloca i32
  %bracketed_s11976 = alloca i8, align 4
  %position_s11977 = alloca i32
  %port_s11978 = alloca i32
  %target_last_s11979 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.143 = alloca [2 x i32]  ; bounds for 1 dims
  %t231 = alloca i1  ; membership choices
  %t406 = alloca i1  ; membership choices
  %t585 = alloca i1  ; membership choices
  %value_s11980 = alloca i32
  %index_s11981 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %url_s11969
  ; [sparrow-client_wire.adb:27:7]
  ; CONST Rejected : ptr
  %t6 = getelementptr i8, ptr %rejected_s11970, i64 0  ; field
  store i8 0, ptr %t6
  ; [sparrow-client_wire.adb:28:7]
  ; VAR Secure : i8
  ; [sparrow-client_wire.adb:29:7]
  ; VAR Rest : i32
  ; [sparrow-client_wire.adb:30:7]
  ; VAR Authority_Last : i32
  ; [sparrow-client_wire.adb:31:7]
  ; VAR Host_First : i32
  ; [sparrow-client_wire.adb:32:7]
  ; VAR Host_Last : i32
  ; [sparrow-client_wire.adb:33:7]
  ; VAR Bracketed : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %bracketed_s11976
  ; [sparrow-client_wire.adb:34:7]
  ; VAR Position : i32
  ; [sparrow-client_wire.adb:35:7]
  ; VAR Port : i32
  ; [sparrow-client_wire.adb:36:7]
  ; VAR Target_Last : i32
  ; [sparrow-client_wire.adb:38:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = sext i32 %a1.first to i64
  %t17 = sext i32 %a1.last to i64
  %t18 = sub i64 %t17, %t16
  %t19 = add i64 %t18, 1
  %t20 = icmp sgt i64 %t16, %t17
  %t21 = select i1 %t20, i64 0, i64 %t19
  %t22 = add i32 0, 7
  %t24 = sext i32 %t22 to i64
  %t23 = icmp sge i64 %t21, %t24
  %t25 = zext i1 %t23 to i8
  %t26 = icmp ne i8 %t25, 0
  br label %Landthen_check139
Landthen_check139:
  br i1 %t26, label %Landthen_right137, label %Landthen_done138
Landthen_right137:
  ; apply Same_Text (function)
  ; apply Url (symbol)
  %t27 = load {ptr, ptr}, ptr %url_s11969
  %a.data = extractvalue {ptr, ptr} %t27, 0
  %a.bounds.29 = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr.30 = getelementptr inbounds i32, ptr %a.bounds.29, i32 0
  %a1.first.31 = load i32, ptr %a1.first.addr.30
  %a1.last.addr.32 = getelementptr inbounds i32, ptr %a.bounds.29, i32 1
  %a1.last.33 = load i32, ptr %a1.last.addr.32
  %t35 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.36 = extractvalue {ptr, ptr} %t35, 1
  %a1.first.addr.37 = getelementptr inbounds i32, ptr %a.bounds.36, i32 0
  %a1.first.38 = load i32, ptr %a1.first.addr.37
  %t40 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.41 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %t44 = add i32 0, 6
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.43, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L140, label %L141, !prof !0
L140:
  br label %L142
L142:
  %t49 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t49)  ; arithmetic overflow
  unreachable
L141:
  %t50 = icmp slt i32 %a1.first.38, %a1.first.31
  %t51 = icmp sgt i32 %a1.first.38, %a1.last.33
  %t52 = or i1 %t50, %t51
  %t53 = icmp slt i32 %t47, %a1.first.31
  %t54 = or i1 %t52, %t53
  %t55 = icmp sgt i32 %t47, %a1.last.33
  %t56 = or i1 %t54, %t55
  %t57 = icmp sle i32 %a1.first.38, %t47
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L143, label %L144, !prof !0
L143:
  br label %L142  ; slice bound outside array
L144:
  %t59 = sub i32 %a1.first.38, %a1.first.31
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t59  ; &A (slice'FIRST)
  %a1.first.addr.62 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.38, ptr %a1.first.addr.62
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t47, ptr %a1.last.addr.63
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t66 = getelementptr [7 x i8], ptr @.str1, i64 0, i64 0
  %fat.data.67 = insertvalue {ptr, ptr} undef, ptr %t66, 0
  %fat.68 = insertvalue {ptr, ptr} %fat.data.67, ptr @.bnd1, 1
  %t69 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %fat, {ptr, ptr} %fat.68)
  %t70 = icmp ne i8 %t69, 0
  br label %Landthen_merge145
Landthen_merge145:
  br label %Landthen_done138
Landthen_done138:
  %t71 = phi i1 [ false, %Landthen_check139 ], [ %t70, %Landthen_merge145 ]
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br i1 %t73, label %L146, label %L147  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L146:
  ; [sparrow-client_wire.adb:39:10]
  ; ASSIGN Secure :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %secure_s11971  ; assignment
  ; [sparrow-client_wire.adb:40:10]
  ; ASSIGN Rest :=
  %t77 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %t81 = add i32 0, 7
  %t83 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.80, i32 %t81)
  %t84 = extractvalue {i32, i1} %t83, 0
  %t85 = extractvalue {i32, i1} %t83, 1
  br i1 %t85, label %L148, label %L149, !prof !0
L148:
  br label %L142  ; arithmetic overflow
L149:
  %t89 = icmp sge i32 %t84, 1
  %t90 = icmp sle i32 %t84, 2147483647
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L151, label %L150, !prof !1
L150:
  br label %L142  ; bound check
L151:
  store i32 %t84, ptr %rest_s11972  ; assignment
  br label %L136

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:41:7]
L147:
  %t93 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.94 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = sext i32 %a1.first.96 to i64
  %t100 = sext i32 %a1.last.98 to i64
  %t101 = sub i64 %t100, %t99
  %t102 = add i64 %t101, 1
  %t103 = icmp sgt i64 %t99, %t100
  %t104 = select i1 %t103, i64 0, i64 %t102
  %t105 = add i32 0, 8
  %t107 = sext i32 %t105 to i64
  %t106 = icmp sge i64 %t104, %t107
  %t108 = zext i1 %t106 to i8
  %t109 = icmp ne i8 %t108, 0
  br label %Landthen_check154
Landthen_check154:
  br i1 %t109, label %Landthen_right152, label %Landthen_done153
Landthen_right152:
  ; apply Same_Text (function)
  ; apply Url (symbol)
  %t110 = load {ptr, ptr}, ptr %url_s11969
  %a.data.111 = extractvalue {ptr, ptr} %t110, 0
  %a.bounds.112 = extractvalue {ptr, ptr} %t110, 1
  %a1.first.addr.113 = getelementptr inbounds i32, ptr %a.bounds.112, i32 0
  %a1.first.114 = load i32, ptr %a1.first.addr.113
  %a1.last.addr.115 = getelementptr inbounds i32, ptr %a.bounds.112, i32 1
  %a1.last.116 = load i32, ptr %a1.last.addr.115
  %t118 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.119 = extractvalue {ptr, ptr} %t118, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %t123 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.124 = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %t127 = add i32 0, 7
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L155, label %L156, !prof !0
L155:
  br label %L142  ; arithmetic overflow
L156:
  %t132 = icmp slt i32 %a1.first.121, %a1.first.114
  %t133 = icmp sgt i32 %a1.first.121, %a1.last.116
  %t134 = or i1 %t132, %t133
  %t135 = icmp slt i32 %t130, %a1.first.114
  %t136 = or i1 %t134, %t135
  %t137 = icmp sgt i32 %t130, %a1.last.116
  %t138 = or i1 %t136, %t137
  %t139 = icmp sle i32 %a1.first.121, %t130
  %t140 = and i1 %t138, %t139
  br i1 %t140, label %L157, label %L158, !prof !0
L157:
  br label %L142  ; slice bound outside array
L158:
  %t141 = sub i32 %a1.first.121, %a1.first.114
  %slice.data.142 = getelementptr inbounds [1 x i8], ptr %a.data.111, i32 %t141  ; &A (slice'FIRST)
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 0
  store i32 %a1.first.121, ptr %a1.first.addr.144
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 1
  store i32 %t130, ptr %a1.last.addr.145
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %slice.data.142, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr %a.bounds.slot.143, 1
  %t148 = getelementptr [8 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.149 = insertvalue {ptr, ptr} undef, ptr %t148, 0
  %fat.150 = insertvalue {ptr, ptr} %fat.data.149, ptr @.bnd2, 1
  %t151 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %fat.147, {ptr, ptr} %fat.150)
  %t152 = icmp ne i8 %t151, 0
  br label %Landthen_merge159
Landthen_merge159:
  br label %Landthen_done153
Landthen_done153:
  %t153 = phi i1 [ false, %Landthen_check154 ], [ %t152, %Landthen_merge159 ]
  %t154 = zext i1 %t153 to i8
  %t155 = icmp ne i8 %t154, 0
  br i1 %t155, label %L160, label %L161  ; ELSIF cond
L160:
  ; [sparrow-client_wire.adb:42:10]
  ; ASSIGN Secure :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %secure_s11971  ; assignment
  ; [sparrow-client_wire.adb:43:10]
  ; ASSIGN Rest :=
  %t159 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.160 = extractvalue {ptr, ptr} %t159, 1
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.160, i32 0
  %a1.first.162 = load i32, ptr %a1.first.addr.161
  %t163 = add i32 0, 8
  %t165 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.162, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L162, label %L163, !prof !0
L162:
  br label %L142  ; arithmetic overflow
L163:
  %t171 = icmp sge i32 %t166, 1
  %t172 = icmp sle i32 %t166, 2147483647
  %t173 = and i1 %t171, %t172
  br i1 %t173, label %L165, label %L164, !prof !1
L164:
  br label %L142  ; bound check
L165:
  store i32 %t166, ptr %rest_s11972  ; assignment
  br label %L136
L161:
  ; -- ELSE branch
  ; [sparrow-client_wire.adb:45:10]
  ; RETURN from Split_Url
  %t174 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t174, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t174
  ; -- END IF
L136:
  ; [sparrow-client_wire.adb:47:7]
  ; IF statement
  ; -- evaluate condition
  %t177 = load i32, ptr %rest_s11972
  %t179 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.180 = extractvalue {ptr, ptr} %t179, 1
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  %t183 = icmp sgt i32 %t177, %a1.last.182
  %t184 = zext i1 %t183 to i8
  %t185 = icmp ne i8 %t184, 0
  br i1 %t185, label %L167, label %L168  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L167:
  ; [sparrow-client_wire.adb:48:10]
  ; RETURN from Split_Url
  %t186 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t186, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t186
L168:
  br label %L166
  ; -- END IF
L166:
  ; [sparrow-client_wire.adb:51:7]
  ; ASSIGN Authority_Last :=
  %t189 = load i32, ptr %rest_s11972
  %t190 = add i32 0, 1
  %t192 = sub nsw i32 %t189, %t190  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t192, ptr %authority_last_s11973  ; assignment
  ; [sparrow-client_wire.adb:52:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L169
  ; -- loop header (L169)
L169:
  ; -- WHILE condition
  %t195 = load i32, ptr %authority_last_s11973, !range !8
  %t197 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.198 = extractvalue {ptr, ptr} %t197, 1
  %a1.last.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.200 = load i32, ptr %a1.last.addr.199
  %t201 = icmp slt i32 %t195, %a1.last.200
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br label %Landthen_check174
Landthen_check174:
  br i1 %t203, label %Landthen_right172, label %Landthen_done173
Landthen_right172:
  ; apply Url (symbol)
  %t204 = load {ptr, ptr}, ptr %url_s11969
  %a.data.205 = extractvalue {ptr, ptr} %t204, 0
  %a.bounds.206 = extractvalue {ptr, ptr} %t204, 1
  %a1.first.addr.207 = getelementptr inbounds i32, ptr %a.bounds.206, i32 0
  %a1.first.208 = load i32, ptr %a1.first.addr.207
  %a1.last.addr.209 = getelementptr inbounds i32, ptr %a.bounds.206, i32 1
  %a1.last.210 = load i32, ptr %a1.last.addr.209
  %t211 = load i32, ptr %authority_last_s11973, !range !8
  %t212 = add i32 0, 1
  %t214 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t211, i32 %t212)
  %t215 = extractvalue {i32, i1} %t214, 0
  %t216 = extractvalue {i32, i1} %t214, 1
  br i1 %t216, label %L175, label %L176, !prof !0
L175:
  br label %L142  ; arithmetic overflow
L176:
  %a.last = sext i32 %t215 to i64
  %t218 = sext i32 %a1.first.208 to i64
  %t219 = sext i32 %a1.last.210 to i64
  %index.offset = sub i64 %a.last, %t218  ; index - first
  %t221 = sub i64 %t219, %t218
  %t222 = add i64 %t221, 1
  %t223 = icmp slt i64 %t222, 1
  %index.room = select i1 %t223, i64 0, i64 %t222  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L177, label %L178, !prof !0
L177:
  br label %L142  ; index check failed
L178:
  %t226 = sext i32 %t215 to i64
  %t227 = sext i32 %a1.first.208 to i64
  %elt.offset = sub nsw i64 %t226, %t227  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.205, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t231
  %t232 = add i8 0, 47
  %t233 = icmp eq i8 %a.elt, %t232
  %t234 = xor i1 %t233, 1
  %t235 = load i1, ptr %t231
  %t236 = and i1 %t235, %t234
  store i1 %t236, ptr %t231
  %t237 = load i1, ptr %t231
  br i1 %t237, label %L180, label %L179  ; try the next choice while none has matched
L180:
  %t238 = add i8 0, 63
  %t239 = icmp eq i8 %a.elt, %t238
  %t240 = xor i1 %t239, 1
  %t241 = load i1, ptr %t231
  %t242 = and i1 %t241, %t240
  store i1 %t242, ptr %t231
  %t243 = load i1, ptr %t231
  br i1 %t243, label %L181, label %L179  ; try the next choice while none has matched
L181:
  %t244 = add i8 0, 35
  %t245 = icmp eq i8 %a.elt, %t244
  %t246 = xor i1 %t245, 1
  %t247 = load i1, ptr %t231
  %t248 = and i1 %t247, %t246
  store i1 %t248, ptr %t231
  br label %L179
L179:
  %t249 = load i1, ptr %t231
  %t250 = xor i1 %t249, 1
  %t251 = xor i1 %t250, 1
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br label %Landthen_merge182
Landthen_merge182:
  br label %Landthen_done173
Landthen_done173:
  %t254 = phi i1 [ false, %Landthen_check174 ], [ %t253, %Landthen_merge182 ]
  %t255 = zext i1 %t254 to i8
  %t256 = icmp ne i8 %t255, 0
  br i1 %t256, label %L170, label %L171  ; WHILE cond -> body/exit
  ; -- loop body (L170)
L170:
  ; [sparrow-client_wire.adb:53:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t257 = load {ptr, ptr}, ptr %url_s11969
  %a.data.258 = extractvalue {ptr, ptr} %t257, 0
  %a.bounds.259 = extractvalue {ptr, ptr} %t257, 1
  %a1.first.addr.260 = getelementptr inbounds i32, ptr %a.bounds.259, i32 0
  %a1.first.261 = load i32, ptr %a1.first.addr.260
  %a1.last.addr.262 = getelementptr inbounds i32, ptr %a.bounds.259, i32 1
  %a1.last.263 = load i32, ptr %a1.last.addr.262
  %t264 = load i32, ptr %authority_last_s11973, !range !8
  %t265 = add i32 0, 1
  %t267 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t264, i32 %t265)
  %t268 = extractvalue {i32, i1} %t267, 0
  %t269 = extractvalue {i32, i1} %t267, 1
  br i1 %t269, label %L184, label %L185, !prof !0
L184:
  br label %L142  ; arithmetic overflow
L185:
  %a.last.270 = sext i32 %t268 to i64
  %t271 = sext i32 %a1.first.261 to i64
  %t272 = sext i32 %a1.last.263 to i64
  %index.offset.273 = sub i64 %a.last.270, %t271  ; index - first
  %t274 = sub i64 %t272, %t271
  %t275 = add i64 %t274, 1
  %t276 = icmp slt i64 %t275, 1
  %index.room.277 = select i1 %t276, i64 0, i64 %t275  ; the elements
  %index.outside.278 = icmp uge i64 %index.offset.273, %index.room.277
  br i1 %index.outside.278, label %L186, label %L187, !prof !0
L186:
  br label %L142  ; index check failed
L187:
  %t279 = sext i32 %t268 to i64
  %t280 = sext i32 %a1.first.261 to i64
  %elt.offset.281 = sub nsw i64 %t279, %t280  ; index - A'FIRST
  %a.elt.addr.282 = getelementptr inbounds i8, ptr %a.data.258, i64 %elt.offset.281  ; &A (I)
  %a.elt.283 = load i8, ptr %a.elt.addr.282  ; A (I)
  %t284 = add i8 0, 64
  %t285 = icmp eq i8 %a.elt.283, %t284
  %t286 = zext i1 %t285 to i8
  %t287 = icmp ne i8 %t286, 0
  br i1 %t287, label %L188, label %L189  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L188:
  ; [sparrow-client_wire.adb:54:13]
  ; RETURN from Split_Url
  %t288 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t288, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t288
L189:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-client_wire.adb:56:10]
  ; ASSIGN Authority_Last :=
  %t291 = load i32, ptr %authority_last_s11973, !range !8
  %t292 = add i32 0, 1
  %t294 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t291, i32 %t292)
  %t295 = extractvalue {i32, i1} %t294, 0
  %t296 = extractvalue {i32, i1} %t294, 1
  br i1 %t296, label %L190, label %L191, !prof !0
L190:
  br label %L142  ; arithmetic overflow
L191:
  %t300 = icmp sge i32 %t295, 0
  %t301 = icmp sle i32 %t295, 2147483647
  %t302 = and i1 %t300, %t301
  br i1 %t302, label %L193, label %L192, !prof !1
L192:
  br label %L142  ; bound check
L193:
  store i32 %t295, ptr %authority_last_s11973  ; assignment
  ; -- back to loop header
  br label %L169
  ; -- END LOOP (L171)
L171:
  ; [sparrow-client_wire.adb:58:7]
  ; IF statement
  ; -- evaluate condition
  %t303 = load i32, ptr %authority_last_s11973, !range !8
  %t304 = load i32, ptr %rest_s11972
  %t305 = icmp slt i32 %t303, %t304
  %t306 = zext i1 %t305 to i8
  %t307 = icmp ne i8 %t306, 0
  br i1 %t307, label %L195, label %L196  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L195:
  ; [sparrow-client_wire.adb:59:10]
  ; RETURN from Split_Url
  %t308 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t308, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t308
L196:
  br label %L194
  ; -- END IF
L194:
  ; [sparrow-client_wire.adb:62:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t311 = load {ptr, ptr}, ptr %url_s11969
  %a.data.312 = extractvalue {ptr, ptr} %t311, 0
  %a.bounds.313 = extractvalue {ptr, ptr} %t311, 1
  %a1.first.addr.314 = getelementptr inbounds i32, ptr %a.bounds.313, i32 0
  %a1.first.315 = load i32, ptr %a1.first.addr.314
  %a1.last.addr.316 = getelementptr inbounds i32, ptr %a.bounds.313, i32 1
  %a1.last.317 = load i32, ptr %a1.last.addr.316
  %t318 = load i32, ptr %rest_s11972
  %a.last.319 = sext i32 %t318 to i64
  %t320 = sext i32 %a1.first.315 to i64
  %t321 = sext i32 %a1.last.317 to i64
  %index.offset.322 = sub i64 %a.last.319, %t320  ; index - first
  %t323 = sub i64 %t321, %t320
  %t324 = add i64 %t323, 1
  %t325 = icmp slt i64 %t324, 1
  %index.room.326 = select i1 %t325, i64 0, i64 %t324  ; the elements
  %index.outside.327 = icmp uge i64 %index.offset.322, %index.room.326
  br i1 %index.outside.327, label %L198, label %L199, !prof !0
L198:
  br label %L142  ; index check failed
L199:
  %t328 = sext i32 %t318 to i64
  %t329 = sext i32 %a1.first.315 to i64
  %elt.offset.330 = sub nsw i64 %t328, %t329  ; index - A'FIRST
  %a.elt.addr.331 = getelementptr inbounds i8, ptr %a.data.312, i64 %elt.offset.330  ; &A (I)
  %a.elt.332 = load i8, ptr %a.elt.addr.331  ; A (I)
  %t333 = add i8 0, 91
  %t334 = icmp eq i8 %a.elt.332, %t333
  %t335 = zext i1 %t334 to i8
  %t336 = icmp ne i8 %t335, 0
  br i1 %t336, label %L200, label %L201  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L200:
  ; [sparrow-client_wire.adb:63:10]
  ; ASSIGN Position :=
  %t337 = load i32, ptr %rest_s11972
  %t338 = add i32 0, 1
  %t340 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t337, i32 %t338)
  %t341 = extractvalue {i32, i1} %t340, 0
  %t342 = extractvalue {i32, i1} %t340, 1
  br i1 %t342, label %L202, label %L203, !prof !0
L202:
  br label %L142  ; arithmetic overflow
L203:
  %t346 = icmp sge i32 %t341, 1
  %t347 = icmp sle i32 %t341, 2147483647
  %t348 = and i1 %t346, %t347
  br i1 %t348, label %L205, label %L204, !prof !1
L204:
  br label %L142  ; bound check
L205:
  store i32 %t341, ptr %position_s11977  ; assignment
  ; [sparrow-client_wire.adb:64:10]
  ; LOOP (anonymous)
  %iteration.mark.349 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L206
  ; -- loop header (L206)
L206:
  ; -- WHILE condition
  %t350 = load i32, ptr %position_s11977, !range !9
  %t351 = load i32, ptr %authority_last_s11973, !range !8
  %t352 = icmp sle i32 %t350, %t351
  %t353 = zext i1 %t352 to i8
  %t354 = icmp ne i8 %t353, 0
  br label %Landthen_check211
Landthen_check211:
  br i1 %t354, label %Landthen_right209, label %Landthen_done210
Landthen_right209:
  ; apply Url (symbol)
  %t355 = load {ptr, ptr}, ptr %url_s11969
  %a.data.356 = extractvalue {ptr, ptr} %t355, 0
  %a.bounds.357 = extractvalue {ptr, ptr} %t355, 1
  %a1.first.addr.358 = getelementptr inbounds i32, ptr %a.bounds.357, i32 0
  %a1.first.359 = load i32, ptr %a1.first.addr.358
  %a1.last.addr.360 = getelementptr inbounds i32, ptr %a.bounds.357, i32 1
  %a1.last.361 = load i32, ptr %a1.last.addr.360
  %t362 = load i32, ptr %position_s11977, !range !9
  %a.last.363 = sext i32 %t362 to i64
  %t364 = sext i32 %a1.first.359 to i64
  %t365 = sext i32 %a1.last.361 to i64
  %index.offset.366 = sub i64 %a.last.363, %t364  ; index - first
  %t367 = sub i64 %t365, %t364
  %t368 = add i64 %t367, 1
  %t369 = icmp slt i64 %t368, 1
  %index.room.370 = select i1 %t369, i64 0, i64 %t368  ; the elements
  %index.outside.371 = icmp uge i64 %index.offset.366, %index.room.370
  br i1 %index.outside.371, label %L212, label %L213, !prof !0
L212:
  br label %L142  ; index check failed
L213:
  %t372 = sext i32 %t362 to i64
  %t373 = sext i32 %a1.first.359 to i64
  %elt.offset.374 = sub nsw i64 %t372, %t373  ; index - A'FIRST
  %a.elt.addr.375 = getelementptr inbounds i8, ptr %a.data.356, i64 %elt.offset.374  ; &A (I)
  %a.elt.376 = load i8, ptr %a.elt.addr.375  ; A (I)
  %t377 = add i8 0, 93
  %t378 = icmp ne i8 %a.elt.376, %t377
  %t379 = zext i1 %t378 to i8
  %t380 = icmp ne i8 %t379, 0
  br label %Landthen_merge214
Landthen_merge214:
  br label %Landthen_done210
Landthen_done210:
  %t381 = phi i1 [ false, %Landthen_check211 ], [ %t380, %Landthen_merge214 ]
  %t382 = zext i1 %t381 to i8
  %t383 = icmp ne i8 %t382, 0
  br i1 %t383, label %L207, label %L208  ; WHILE cond -> body/exit
  ; -- loop body (L207)
L207:
  ; [sparrow-client_wire.adb:65:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t384 = load {ptr, ptr}, ptr %url_s11969
  %a.data.385 = extractvalue {ptr, ptr} %t384, 0
  %a.bounds.386 = extractvalue {ptr, ptr} %t384, 1
  %a1.first.addr.387 = getelementptr inbounds i32, ptr %a.bounds.386, i32 0
  %a1.first.388 = load i32, ptr %a1.first.addr.387
  %a1.last.addr.389 = getelementptr inbounds i32, ptr %a.bounds.386, i32 1
  %a1.last.390 = load i32, ptr %a1.last.addr.389
  %t391 = load i32, ptr %position_s11977, !range !9
  %a.last.392 = sext i32 %t391 to i64
  %t393 = sext i32 %a1.first.388 to i64
  %t394 = sext i32 %a1.last.390 to i64
  %index.offset.395 = sub i64 %a.last.392, %t393  ; index - first
  %t396 = sub i64 %t394, %t393
  %t397 = add i64 %t396, 1
  %t398 = icmp slt i64 %t397, 1
  %index.room.399 = select i1 %t398, i64 0, i64 %t397  ; the elements
  %index.outside.400 = icmp uge i64 %index.offset.395, %index.room.399
  br i1 %index.outside.400, label %L216, label %L217, !prof !0
L216:
  br label %L142  ; index check failed
L217:
  %t401 = sext i32 %t391 to i64
  %t402 = sext i32 %a1.first.388 to i64
  %elt.offset.403 = sub nsw i64 %t401, %t402  ; index - A'FIRST
  %a.elt.addr.404 = getelementptr inbounds i8, ptr %a.data.385, i64 %elt.offset.403  ; &A (I)
  %a.elt.405 = load i8, ptr %a.elt.addr.404  ; A (I)
  store i1 true, ptr %t406
  %t407 = add i8 0, 48
  %t408 = add i8 0, 57
  %t409 = zext i8 %a.elt.405 to i32
  %t410 = zext i8 %t407 to i32
  %t411 = zext i8 %t408 to i32
  %t412 = icmp sge i32 %t409, %t410
  %t413 = icmp sle i32 %t409, %t411
  %t414 = and i1 %t412, %t413
  %t415 = xor i1 %t414, 1
  %t416 = load i1, ptr %t406
  %t417 = and i1 %t416, %t415
  store i1 %t417, ptr %t406
  %t418 = load i1, ptr %t406
  br i1 %t418, label %L219, label %L218  ; try the next choice while none has matched
L219:
  %t419 = add i8 0, 97
  %t420 = add i8 0, 102
  %t421 = zext i8 %a.elt.405 to i32
  %t422 = zext i8 %t419 to i32
  %t423 = zext i8 %t420 to i32
  %t424 = icmp sge i32 %t421, %t422
  %t425 = icmp sle i32 %t421, %t423
  %t426 = and i1 %t424, %t425
  %t427 = xor i1 %t426, 1
  %t428 = load i1, ptr %t406
  %t429 = and i1 %t428, %t427
  store i1 %t429, ptr %t406
  %t430 = load i1, ptr %t406
  br i1 %t430, label %L220, label %L218  ; try the next choice while none has matched
L220:
  %t431 = add i8 0, 65
  %t432 = add i8 0, 70
  %t433 = zext i8 %a.elt.405 to i32
  %t434 = zext i8 %t431 to i32
  %t435 = zext i8 %t432 to i32
  %t436 = icmp sge i32 %t433, %t434
  %t437 = icmp sle i32 %t433, %t435
  %t438 = and i1 %t436, %t437
  %t439 = xor i1 %t438, 1
  %t440 = load i1, ptr %t406
  %t441 = and i1 %t440, %t439
  store i1 %t441, ptr %t406
  %t442 = load i1, ptr %t406
  br i1 %t442, label %L221, label %L218  ; try the next choice while none has matched
L221:
  %t443 = add i8 0, 58
  %t444 = icmp eq i8 %a.elt.405, %t443
  %t445 = xor i1 %t444, 1
  %t446 = load i1, ptr %t406
  %t447 = and i1 %t446, %t445
  store i1 %t447, ptr %t406
  %t448 = load i1, ptr %t406
  br i1 %t448, label %L222, label %L218  ; try the next choice while none has matched
L222:
  %t449 = add i8 0, 46
  %t450 = icmp eq i8 %a.elt.405, %t449
  %t451 = xor i1 %t450, 1
  %t452 = load i1, ptr %t406
  %t453 = and i1 %t452, %t451
  store i1 %t453, ptr %t406
  br label %L218
L218:
  %t454 = load i1, ptr %t406
  %t455 = xor i1 %t454, 1
  %t456 = xor i1 %t455, 1
  %t457 = zext i1 %t456 to i8
  %t458 = icmp ne i8 %t457, 0
  br i1 %t458, label %L223, label %L224  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L223:
  ; [sparrow-client_wire.adb:66:16]
  ; RETURN from Split_Url
  %t459 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t459, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t459
L224:
  br label %L215
  ; -- END IF
L215:
  ; [sparrow-client_wire.adb:68:13]
  ; ASSIGN Position :=
  %t462 = load i32, ptr %position_s11977, !range !9
  %t463 = add i32 0, 1
  %t465 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t462, i32 %t463)
  %t466 = extractvalue {i32, i1} %t465, 0
  %t467 = extractvalue {i32, i1} %t465, 1
  br i1 %t467, label %L225, label %L226, !prof !0
L225:
  br label %L142  ; arithmetic overflow
L226:
  %t471 = icmp sge i32 %t466, 1
  %t472 = icmp sle i32 %t466, 2147483647
  %t473 = and i1 %t471, %t472
  br i1 %t473, label %L228, label %L227, !prof !1
L227:
  br label %L142  ; bound check
L228:
  store i32 %t466, ptr %position_s11977  ; assignment
  ; -- back to loop header
  br label %L206
  ; -- END LOOP (L208)
L208:
  ; [sparrow-client_wire.adb:70:10]
  ; IF statement
  ; -- evaluate condition
  %t474 = load i32, ptr %position_s11977, !range !9
  %t475 = load i32, ptr %authority_last_s11973, !range !8
  %t476 = icmp sgt i32 %t474, %t475
  %t477 = zext i1 %t476 to i8
  %t478 = icmp ne i8 %t477, 0
  br label %Lorelse_check232
Lorelse_check232:
  br i1 %t478, label %Lorelse_done231, label %Lorelse_right230
Lorelse_right230:
  %t479 = load i32, ptr %position_s11977, !range !9
  %t480 = load i32, ptr %rest_s11972
  %t481 = add i32 0, 1
  %t483 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t480, i32 %t481)
  %t484 = extractvalue {i32, i1} %t483, 0
  %t485 = extractvalue {i32, i1} %t483, 1
  br i1 %t485, label %L233, label %L234, !prof !0
L233:
  br label %L142  ; arithmetic overflow
L234:
  %t486 = icmp eq i32 %t479, %t484
  %t487 = zext i1 %t486 to i8
  %t488 = icmp ne i8 %t487, 0
  br label %Lorelse_merge235
Lorelse_merge235:
  br label %Lorelse_done231
Lorelse_done231:
  %t489 = phi i1 [ true, %Lorelse_check232 ], [ %t488, %Lorelse_merge235 ]
  %t490 = zext i1 %t489 to i8
  %t491 = icmp ne i8 %t490, 0
  br i1 %t491, label %L236, label %L237  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L236:
  ; [sparrow-client_wire.adb:71:13]
  ; RETURN from Split_Url
  %t492 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t492, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t492
L237:
  br label %L229
  ; -- END IF
L229:
  ; [sparrow-client_wire.adb:73:10]
  ; ASSIGN Host_First :=
  %t495 = load i32, ptr %rest_s11972
  %t496 = add i32 0, 1
  %t498 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t495, i32 %t496)
  %t499 = extractvalue {i32, i1} %t498, 0
  %t500 = extractvalue {i32, i1} %t498, 1
  br i1 %t500, label %L238, label %L239, !prof !0
L238:
  br label %L142  ; arithmetic overflow
L239:
  %t504 = icmp sge i32 %t499, 1
  %t505 = icmp sle i32 %t499, 2147483647
  %t506 = and i1 %t504, %t505
  br i1 %t506, label %L241, label %L240, !prof !1
L240:
  br label %L142  ; bound check
L241:
  store i32 %t499, ptr %host_first_s11974  ; assignment
  ; [sparrow-client_wire.adb:74:10]
  ; ASSIGN Host_Last :=
  %t507 = load i32, ptr %position_s11977, !range !9
  %t508 = add i32 0, 1
  %t510 = sub nsw i32 %t507, %t508  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t510, ptr %host_last_s11975  ; assignment
  ; [sparrow-client_wire.adb:75:10]
  ; ASSIGN Bracketed :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %bracketed_s11976  ; assignment
  ; [sparrow-client_wire.adb:76:10]
  ; ASSIGN Position :=
  %t514 = load i32, ptr %position_s11977, !range !9
  %t515 = add i32 0, 1
  %t517 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t514, i32 %t515)
  %t518 = extractvalue {i32, i1} %t517, 0
  %t519 = extractvalue {i32, i1} %t517, 1
  br i1 %t519, label %L242, label %L243, !prof !0
L242:
  br label %L142  ; arithmetic overflow
L243:
  %t523 = icmp sge i32 %t518, 1
  %t524 = icmp sle i32 %t518, 2147483647
  %t525 = and i1 %t523, %t524
  br i1 %t525, label %L245, label %L244, !prof !1
L244:
  br label %L142  ; bound check
L245:
  store i32 %t518, ptr %position_s11977  ; assignment
  br label %L197
L201:
  ; -- ELSE branch
  ; [sparrow-client_wire.adb:78:10]
  ; ASSIGN Position :=
  %t526 = load i32, ptr %rest_s11972
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t526, ptr %position_s11977  ; assignment
  ; [sparrow-client_wire.adb:79:10]
  ; LOOP (anonymous)
  %iteration.mark.528 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L246
  ; -- loop header (L246)
L246:
  ; -- WHILE condition
  %t529 = load i32, ptr %position_s11977, !range !9
  %t530 = load i32, ptr %authority_last_s11973, !range !8
  %t531 = icmp sle i32 %t529, %t530
  %t532 = zext i1 %t531 to i8
  %t533 = icmp ne i8 %t532, 0
  br label %Landthen_check251
Landthen_check251:
  br i1 %t533, label %Landthen_right249, label %Landthen_done250
Landthen_right249:
  ; apply Url (symbol)
  %t534 = load {ptr, ptr}, ptr %url_s11969
  %a.data.535 = extractvalue {ptr, ptr} %t534, 0
  %a.bounds.536 = extractvalue {ptr, ptr} %t534, 1
  %a1.first.addr.537 = getelementptr inbounds i32, ptr %a.bounds.536, i32 0
  %a1.first.538 = load i32, ptr %a1.first.addr.537
  %a1.last.addr.539 = getelementptr inbounds i32, ptr %a.bounds.536, i32 1
  %a1.last.540 = load i32, ptr %a1.last.addr.539
  %t541 = load i32, ptr %position_s11977, !range !9
  %a.last.542 = sext i32 %t541 to i64
  %t543 = sext i32 %a1.first.538 to i64
  %t544 = sext i32 %a1.last.540 to i64
  %index.offset.545 = sub i64 %a.last.542, %t543  ; index - first
  %t546 = sub i64 %t544, %t543
  %t547 = add i64 %t546, 1
  %t548 = icmp slt i64 %t547, 1
  %index.room.549 = select i1 %t548, i64 0, i64 %t547  ; the elements
  %index.outside.550 = icmp uge i64 %index.offset.545, %index.room.549
  br i1 %index.outside.550, label %L252, label %L253, !prof !0
L252:
  br label %L142  ; index check failed
L253:
  %t551 = sext i32 %t541 to i64
  %t552 = sext i32 %a1.first.538 to i64
  %elt.offset.553 = sub nsw i64 %t551, %t552  ; index - A'FIRST
  %a.elt.addr.554 = getelementptr inbounds i8, ptr %a.data.535, i64 %elt.offset.553  ; &A (I)
  %a.elt.555 = load i8, ptr %a.elt.addr.554  ; A (I)
  %t556 = add i8 0, 58
  %t557 = icmp ne i8 %a.elt.555, %t556
  %t558 = zext i1 %t557 to i8
  %t559 = icmp ne i8 %t558, 0
  br label %Landthen_merge254
Landthen_merge254:
  br label %Landthen_done250
Landthen_done250:
  %t560 = phi i1 [ false, %Landthen_check251 ], [ %t559, %Landthen_merge254 ]
  %t561 = zext i1 %t560 to i8
  %t562 = icmp ne i8 %t561, 0
  br i1 %t562, label %L247, label %L248  ; WHILE cond -> body/exit
  ; -- loop body (L247)
L247:
  ; [sparrow-client_wire.adb:80:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t563 = load {ptr, ptr}, ptr %url_s11969
  %a.data.564 = extractvalue {ptr, ptr} %t563, 0
  %a.bounds.565 = extractvalue {ptr, ptr} %t563, 1
  %a1.first.addr.566 = getelementptr inbounds i32, ptr %a.bounds.565, i32 0
  %a1.first.567 = load i32, ptr %a1.first.addr.566
  %a1.last.addr.568 = getelementptr inbounds i32, ptr %a.bounds.565, i32 1
  %a1.last.569 = load i32, ptr %a1.last.addr.568
  %t570 = load i32, ptr %position_s11977, !range !9
  %a.last.571 = sext i32 %t570 to i64
  %t572 = sext i32 %a1.first.567 to i64
  %t573 = sext i32 %a1.last.569 to i64
  %index.offset.574 = sub i64 %a.last.571, %t572  ; index - first
  %t575 = sub i64 %t573, %t572
  %t576 = add i64 %t575, 1
  %t577 = icmp slt i64 %t576, 1
  %index.room.578 = select i1 %t577, i64 0, i64 %t576  ; the elements
  %index.outside.579 = icmp uge i64 %index.offset.574, %index.room.578
  br i1 %index.outside.579, label %L256, label %L257, !prof !0
L256:
  br label %L142  ; index check failed
L257:
  %t580 = sext i32 %t570 to i64
  %t581 = sext i32 %a1.first.567 to i64
  %elt.offset.582 = sub nsw i64 %t580, %t581  ; index - A'FIRST
  %a.elt.addr.583 = getelementptr inbounds i8, ptr %a.data.564, i64 %elt.offset.582  ; &A (I)
  %a.elt.584 = load i8, ptr %a.elt.addr.583  ; A (I)
  store i1 true, ptr %t585
  %t586 = add i8 0, 97
  %t587 = add i8 0, 122
  %t588 = zext i8 %a.elt.584 to i32
  %t589 = zext i8 %t586 to i32
  %t590 = zext i8 %t587 to i32
  %t591 = icmp sge i32 %t588, %t589
  %t592 = icmp sle i32 %t588, %t590
  %t593 = and i1 %t591, %t592
  %t594 = xor i1 %t593, 1
  %t595 = load i1, ptr %t585
  %t596 = and i1 %t595, %t594
  store i1 %t596, ptr %t585
  %t597 = load i1, ptr %t585
  br i1 %t597, label %L259, label %L258  ; try the next choice while none has matched
L259:
  %t598 = add i8 0, 65
  %t599 = add i8 0, 90
  %t600 = zext i8 %a.elt.584 to i32
  %t601 = zext i8 %t598 to i32
  %t602 = zext i8 %t599 to i32
  %t603 = icmp sge i32 %t600, %t601
  %t604 = icmp sle i32 %t600, %t602
  %t605 = and i1 %t603, %t604
  %t606 = xor i1 %t605, 1
  %t607 = load i1, ptr %t585
  %t608 = and i1 %t607, %t606
  store i1 %t608, ptr %t585
  %t609 = load i1, ptr %t585
  br i1 %t609, label %L260, label %L258  ; try the next choice while none has matched
L260:
  %t610 = add i8 0, 48
  %t611 = add i8 0, 57
  %t612 = zext i8 %a.elt.584 to i32
  %t613 = zext i8 %t610 to i32
  %t614 = zext i8 %t611 to i32
  %t615 = icmp sge i32 %t612, %t613
  %t616 = icmp sle i32 %t612, %t614
  %t617 = and i1 %t615, %t616
  %t618 = xor i1 %t617, 1
  %t619 = load i1, ptr %t585
  %t620 = and i1 %t619, %t618
  store i1 %t620, ptr %t585
  %t621 = load i1, ptr %t585
  br i1 %t621, label %L261, label %L258  ; try the next choice while none has matched
L261:
  %t622 = add i8 0, 45
  %t623 = icmp eq i8 %a.elt.584, %t622
  %t624 = xor i1 %t623, 1
  %t625 = load i1, ptr %t585
  %t626 = and i1 %t625, %t624
  store i1 %t626, ptr %t585
  %t627 = load i1, ptr %t585
  br i1 %t627, label %L262, label %L258  ; try the next choice while none has matched
L262:
  %t628 = add i8 0, 46
  %t629 = icmp eq i8 %a.elt.584, %t628
  %t630 = xor i1 %t629, 1
  %t631 = load i1, ptr %t585
  %t632 = and i1 %t631, %t630
  store i1 %t632, ptr %t585
  %t633 = load i1, ptr %t585
  br i1 %t633, label %L263, label %L258  ; try the next choice while none has matched
L263:
  %t634 = add i8 0, 95
  %t635 = icmp eq i8 %a.elt.584, %t634
  %t636 = xor i1 %t635, 1
  %t637 = load i1, ptr %t585
  %t638 = and i1 %t637, %t636
  store i1 %t638, ptr %t585
  br label %L258
L258:
  %t639 = load i1, ptr %t585
  %t640 = xor i1 %t639, 1
  %t641 = xor i1 %t640, 1
  %t642 = zext i1 %t641 to i8
  %t643 = icmp ne i8 %t642, 0
  br i1 %t643, label %L264, label %L265  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L264:
  ; [sparrow-client_wire.adb:81:16]
  ; RETURN from Split_Url
  %t644 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t644, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t644
L265:
  br label %L255
  ; -- END IF
L255:
  ; [sparrow-client_wire.adb:83:13]
  ; ASSIGN Position :=
  %t647 = load i32, ptr %position_s11977, !range !9
  %t648 = add i32 0, 1
  %t650 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t647, i32 %t648)
  %t651 = extractvalue {i32, i1} %t650, 0
  %t652 = extractvalue {i32, i1} %t650, 1
  br i1 %t652, label %L266, label %L267, !prof !0
L266:
  br label %L142  ; arithmetic overflow
L267:
  %t656 = icmp sge i32 %t651, 1
  %t657 = icmp sle i32 %t651, 2147483647
  %t658 = and i1 %t656, %t657
  br i1 %t658, label %L269, label %L268, !prof !1
L268:
  br label %L142  ; bound check
L269:
  store i32 %t651, ptr %position_s11977  ; assignment
  ; -- back to loop header
  br label %L246
  ; -- END LOOP (L248)
L248:
  ; [sparrow-client_wire.adb:85:10]
  ; IF statement
  ; -- evaluate condition
  %t659 = load i32, ptr %position_s11977, !range !9
  %t660 = load i32, ptr %rest_s11972
  %t661 = icmp eq i32 %t659, %t660
  %t662 = zext i1 %t661 to i8
  %t663 = icmp ne i8 %t662, 0
  br i1 %t663, label %L271, label %L272  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L271:
  ; [sparrow-client_wire.adb:86:13]
  ; RETURN from Split_Url
  %t664 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t664, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t664
L272:
  br label %L270
  ; -- END IF
L270:
  ; [sparrow-client_wire.adb:88:10]
  ; ASSIGN Host_First :=
  %t667 = load i32, ptr %rest_s11972
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t667, ptr %host_first_s11974  ; assignment
  ; [sparrow-client_wire.adb:89:10]
  ; ASSIGN Host_Last :=
  %t669 = load i32, ptr %position_s11977, !range !9
  %t670 = add i32 0, 1
  %t672 = sub nsw i32 %t669, %t670  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t672, ptr %host_last_s11975  ; assignment
  br label %L197
  ; -- END IF
L197:
  ; [sparrow-client_wire.adb:91:7]
  ; IF statement
  ; -- evaluate condition
  %t674 = load i32, ptr %host_last_s11975
  %t675 = load i32, ptr %host_first_s11974
  %t677 = sub nsw i32 %t674, %t675  ; wrapping here is erroneous or impossible
  %t678 = add i32 0, 1
  %t680 = add nsw i32 %t677, %t678  ; wrapping here is erroneous or impossible
  %t682 = icmp sgt i32 %t680, 255
  %t683 = zext i1 %t682 to i8
  %t684 = icmp ne i8 %t683, 0
  br i1 %t684, label %L274, label %L275  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L274:
  ; [sparrow-client_wire.adb:92:10]
  ; RETURN from Split_Url
  %t685 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t685, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t685
L275:
  br label %L273
  ; -- END IF
L273:
  ; [sparrow-client_wire.adb:95:7]
  ; ASSIGN Port :=
  ; [sparrow-client_wire.adb:95:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t688 = load i8, ptr %secure_s11971
  %t689 = icmp ne i8 %t688, 0
  br i1 %t689, label %L277, label %L278  ; IF expression condition
L277:
  %t690 = add i32 0, 443
  br label %L279
L279:
  br label %L276
L278:
  %t691 = add i32 0, 80
  br label %L280
L280:
  br label %L276
L276:
  %t692 = phi i32 [ %t690, %L279 ], [ %t691, %L280 ]
  store i32 %t692, ptr %port_s11978  ; assignment
  ; [sparrow-client_wire.adb:96:7]
  ; IF statement
  ; -- evaluate condition
  %t694 = load i32, ptr %position_s11977
  %t695 = load i32, ptr %authority_last_s11973, !range !8
  %t696 = icmp sle i32 %t694, %t695
  %t697 = zext i1 %t696 to i8
  %t698 = icmp ne i8 %t697, 0
  br i1 %t698, label %L282, label %L283  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L282:
  ; [sparrow-client_wire.adb:97:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t699 = load {ptr, ptr}, ptr %url_s11969
  %a.data.700 = extractvalue {ptr, ptr} %t699, 0
  %a.bounds.701 = extractvalue {ptr, ptr} %t699, 1
  %a1.first.addr.702 = getelementptr inbounds i32, ptr %a.bounds.701, i32 0
  %a1.first.703 = load i32, ptr %a1.first.addr.702
  %a1.last.addr.704 = getelementptr inbounds i32, ptr %a.bounds.701, i32 1
  %a1.last.705 = load i32, ptr %a1.last.addr.704
  %t706 = load i32, ptr %position_s11977
  %a.last.707 = sext i32 %t706 to i64
  %t708 = sext i32 %a1.first.703 to i64
  %t709 = sext i32 %a1.last.705 to i64
  %index.offset.710 = sub i64 %a.last.707, %t708  ; index - first
  %t711 = sub i64 %t709, %t708
  %t712 = add i64 %t711, 1
  %t713 = icmp slt i64 %t712, 1
  %index.room.714 = select i1 %t713, i64 0, i64 %t712  ; the elements
  %index.outside.715 = icmp uge i64 %index.offset.710, %index.room.714
  br i1 %index.outside.715, label %L285, label %L286, !prof !0
L285:
  br label %L142  ; index check failed
L286:
  %t716 = sext i32 %t706 to i64
  %t717 = sext i32 %a1.first.703 to i64
  %elt.offset.718 = sub nsw i64 %t716, %t717  ; index - A'FIRST
  %a.elt.addr.719 = getelementptr inbounds i8, ptr %a.data.700, i64 %elt.offset.718  ; &A (I)
  %a.elt.720 = load i8, ptr %a.elt.addr.719  ; A (I)
  %t721 = add i8 0, 58
  %t722 = icmp ne i8 %a.elt.720, %t721
  %t723 = zext i1 %t722 to i8
  %t724 = icmp ne i8 %t723, 0
  br i1 %t724, label %L287, label %L288  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L287:
  ; [sparrow-client_wire.adb:98:13]
  ; RETURN from Split_Url
  %t725 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t725, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t725

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:99:10]
L288:
  %t728 = load i32, ptr %position_s11977
  %t729 = load i32, ptr %authority_last_s11973, !range !8
  %t730 = icmp slt i32 %t728, %t729
  %t731 = zext i1 %t730 to i8
  %t732 = icmp ne i8 %t731, 0
  br i1 %t732, label %L289, label %L290  ; ELSIF cond
L289:
  ; [sparrow-client_wire.adb:100:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-client_wire.adb:101:16]
  ; VAR Value : i32
  %t733 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t733, ptr %value_s11980
  ; [sparrow-client_wire.adb:103:16]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t734 = load i32, ptr %position_s11977
  %t735 = add i32 0, 1
  %t737 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t734, i32 %t735)
  %t738 = extractvalue {i32, i1} %t737, 0
  %t739 = extractvalue {i32, i1} %t737, 1
  br i1 %t739, label %L291, label %L292, !prof !0
L291:
  br label %L142  ; arithmetic overflow
L292:
  %t740 = load i32, ptr %authority_last_s11973, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t738, %t740
  br i1 %Index.range.null, label %L296, label %L293, !prof !5  ; -> loop.exit / loop.init
L293:
  store i32 %t738, ptr %index_s11981
  %iteration.mark.742 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L294
L294:
  %t743 = load i32, ptr %index_s11981
  ; [sparrow-client_wire.adb:104:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Digit (function)
  ; apply Url (symbol)
  %t744 = load {ptr, ptr}, ptr %url_s11969
  %a.data.745 = extractvalue {ptr, ptr} %t744, 0
  %a.bounds.746 = extractvalue {ptr, ptr} %t744, 1
  %a1.first.addr.747 = getelementptr inbounds i32, ptr %a.bounds.746, i32 0
  %a1.first.748 = load i32, ptr %a1.first.addr.747
  %a1.last.addr.749 = getelementptr inbounds i32, ptr %a.bounds.746, i32 1
  %a1.last.750 = load i32, ptr %a1.last.addr.749
  %t751 = load i32, ptr %index_s11981, !range !9
  %a.last.752 = sext i32 %t751 to i64
  %t753 = sext i32 %a1.first.748 to i64
  %t754 = sext i32 %a1.last.750 to i64
  %index.offset.755 = sub i64 %a.last.752, %t753  ; index - first
  %t756 = sub i64 %t754, %t753
  %t757 = add i64 %t756, 1
  %t758 = icmp slt i64 %t757, 1
  %index.room.759 = select i1 %t758, i64 0, i64 %t757  ; the elements
  %index.outside.760 = icmp uge i64 %index.offset.755, %index.room.759
  br i1 %index.outside.760, label %L298, label %L299, !prof !0
L298:
  br label %L142  ; index check failed
L299:
  %t761 = sext i32 %t751 to i64
  %t762 = sext i32 %a1.first.748 to i64
  %elt.offset.763 = sub nsw i64 %t761, %t762  ; index - A'FIRST
  %a.elt.addr.764 = getelementptr inbounds i8, ptr %a.data.745, i64 %elt.offset.763  ; &A (I)
  %a.elt.765 = load i8, ptr %a.elt.addr.764  ; A (I)
  %t768 = zext i8 %a.elt.765 to i32
  %t769 = icmp sge i32 %t768, 0
  %t770 = icmp sle i32 %t768, 255
  %t771 = and i1 %t769, %t770
  br i1 %t771, label %L301, label %L300, !prof !1
L300:
  br label %L142  ; bound check
L301:
  %t772 = call i8 @sparrow__client_wire__is_digit_s3819386617(i8 %a.elt.765)
  %t774 = icmp ne i8 %t772, 0
  %t775 = xor i1 %t774, 1
  %t773 = zext i1 %t775 to i8
  %t776 = icmp ne i8 %t773, 0
  br i1 %t776, label %L302, label %L303  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L302:
  ; [sparrow-client_wire.adb:105:22]
  ; RETURN from Split_Url
  %t777 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t777, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t777
L303:
  br label %L297
  ; -- END IF
L297:
  ; [sparrow-client_wire.adb:107:19]
  ; ASSIGN Value :=
  %t780 = load i32, ptr %value_s11980, !range !8
  %t781 = add i32 0, 10
  %t783 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t780, i32 %t781)
  %t784 = extractvalue {i32, i1} %t783, 0
  %t785 = extractvalue {i32, i1} %t783, 1
  br i1 %t785, label %L304, label %L305, !prof !0
L304:
  br label %L142  ; arithmetic overflow
L305:
  ; apply Digit (function)
  ; apply Url (symbol)
  %t786 = load {ptr, ptr}, ptr %url_s11969
  %a.data.787 = extractvalue {ptr, ptr} %t786, 0
  %a.bounds.788 = extractvalue {ptr, ptr} %t786, 1
  %a1.first.addr.789 = getelementptr inbounds i32, ptr %a.bounds.788, i32 0
  %a1.first.790 = load i32, ptr %a1.first.addr.789
  %a1.last.addr.791 = getelementptr inbounds i32, ptr %a.bounds.788, i32 1
  %a1.last.792 = load i32, ptr %a1.last.addr.791
  %t793 = load i32, ptr %index_s11981, !range !9
  %a.last.794 = sext i32 %t793 to i64
  %t795 = sext i32 %a1.first.790 to i64
  %t796 = sext i32 %a1.last.792 to i64
  %index.offset.797 = sub i64 %a.last.794, %t795  ; index - first
  %t798 = sub i64 %t796, %t795
  %t799 = add i64 %t798, 1
  %t800 = icmp slt i64 %t799, 1
  %index.room.801 = select i1 %t800, i64 0, i64 %t799  ; the elements
  %index.outside.802 = icmp uge i64 %index.offset.797, %index.room.801
  br i1 %index.outside.802, label %L306, label %L307, !prof !0
L306:
  br label %L142  ; index check failed
L307:
  %t803 = sext i32 %t793 to i64
  %t804 = sext i32 %a1.first.790 to i64
  %elt.offset.805 = sub nsw i64 %t803, %t804  ; index - A'FIRST
  %a.elt.addr.806 = getelementptr inbounds i8, ptr %a.data.787, i64 %elt.offset.805  ; &A (I)
  %a.elt.807 = load i8, ptr %a.elt.addr.806  ; A (I)
  %t810 = zext i8 %a.elt.807 to i32
  %t811 = icmp sge i32 %t810, 0
  %t812 = icmp sle i32 %t810, 255
  %t813 = and i1 %t811, %t812
  br i1 %t813, label %L309, label %L308, !prof !1
L308:
  br label %L142  ; bound check
L309:
  %t814 = call i32 @sparrow__client_wire__digit_s3615789739(i8 %a.elt.807)
  %t816 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t784, i32 %t814)
  %t817 = extractvalue {i32, i1} %t816, 0
  %t818 = extractvalue {i32, i1} %t816, 1
  br i1 %t818, label %L310, label %L311, !prof !0
L310:
  br label %L142  ; arithmetic overflow
L311:
  %t822 = icmp sge i32 %t817, 0
  %t823 = icmp sle i32 %t817, 2147483647
  %t824 = and i1 %t822, %t823
  br i1 %t824, label %L313, label %L312, !prof !1
L312:
  br label %L142  ; bound check
L313:
  store i32 %t817, ptr %value_s11980  ; assignment
  ; [sparrow-client_wire.adb:108:19]
  ; IF statement
  ; -- evaluate condition
  %t825 = load i32, ptr %value_s11980, !range !8
  %t826 = add i32 0, 65535
  %t827 = icmp sgt i32 %t825, %t826
  %t828 = zext i1 %t827 to i8
  %t829 = icmp ne i8 %t828, 0
  br i1 %t829, label %L315, label %L316  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L315:
  ; [sparrow-client_wire.adb:109:22]
  ; RETURN from Split_Url
  %t830 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t830, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t830
L316:
  br label %L314
  ; -- END IF
L314:
  br label %L295
L295:
  %Index.at.last = icmp eq i32 %t743, %t740
  br i1 %Index.at.last, label %L296, label %L317  ; -> loop.exit / loop.inc
L317:
  %t834 = add nsw i32 %t743, 1
  store i32 %t834, ptr %index_s11981
  br label %L294
L296:
  ; [sparrow-client_wire.adb:112:16]
  ; IF statement
  ; -- evaluate condition
  %t835 = load i32, ptr %value_s11980, !range !8
  %t836 = add i32 0, 0
  %t837 = icmp eq i32 %t835, %t836
  %t838 = zext i1 %t837 to i8
  %t839 = icmp ne i8 %t838, 0
  br i1 %t839, label %L319, label %L320  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L319:
  ; [sparrow-client_wire.adb:113:19]
  ; RETURN from Split_Url
  %t840 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t840, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t840
L320:
  br label %L318
  ; -- END IF
L318:
  ; [sparrow-client_wire.adb:115:16]
  ; ASSIGN Port :=
  ; apply Port_Number (type conversion)
  %t843 = load i32, ptr %value_s11980, !range !8
  %t846 = icmp sge i32 %t843, 0
  %t847 = icmp sle i32 %t843, 65535
  %t848 = and i1 %t846, %t847
  br i1 %t848, label %L322, label %L321, !prof !1
L321:
  br label %L142  ; bound check
L322:
  ; bound check omitted: the operands confine the value to Port_Number
  store i32 %t843, ptr %port_s11978  ; assignment
  br label %L284
L290:
  br label %L284
  ; -- END IF
L284:
  br label %L281
L283:
  br label %L281
  ; -- END IF
L281:
  ; [sparrow-client_wire.adb:120:7]
  ; ASSIGN Target_Last :=
  %t850 = load i32, ptr %authority_last_s11973, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t850, ptr %target_last_s11979  ; assignment
  ; [sparrow-client_wire.adb:121:7]
  ; LOOP (anonymous)
  %iteration.mark.852 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L323
  ; -- loop header (L323)
L323:
  ; -- WHILE condition
  %t853 = load i32, ptr %target_last_s11979, !range !8
  %t855 = load {ptr, ptr}, ptr %url_s11969
  %a.bounds.856 = extractvalue {ptr, ptr} %t855, 1
  %a1.last.addr.857 = getelementptr inbounds i32, ptr %a.bounds.856, i32 1
  %a1.last.858 = load i32, ptr %a1.last.addr.857
  %t859 = icmp slt i32 %t853, %a1.last.858
  %t860 = zext i1 %t859 to i8
  %t861 = icmp ne i8 %t860, 0
  br label %Landthen_check328
Landthen_check328:
  br i1 %t861, label %Landthen_right326, label %Landthen_done327
Landthen_right326:
  ; apply Url (symbol)
  %t862 = load {ptr, ptr}, ptr %url_s11969
  %a.data.863 = extractvalue {ptr, ptr} %t862, 0
  %a.bounds.864 = extractvalue {ptr, ptr} %t862, 1
  %a1.first.addr.865 = getelementptr inbounds i32, ptr %a.bounds.864, i32 0
  %a1.first.866 = load i32, ptr %a1.first.addr.865
  %a1.last.addr.867 = getelementptr inbounds i32, ptr %a.bounds.864, i32 1
  %a1.last.868 = load i32, ptr %a1.last.addr.867
  %t869 = load i32, ptr %target_last_s11979, !range !8
  %t870 = add i32 0, 1
  %t872 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t869, i32 %t870)
  %t873 = extractvalue {i32, i1} %t872, 0
  %t874 = extractvalue {i32, i1} %t872, 1
  br i1 %t874, label %L329, label %L330, !prof !0
L329:
  br label %L142  ; arithmetic overflow
L330:
  %a.last.875 = sext i32 %t873 to i64
  %t876 = sext i32 %a1.first.866 to i64
  %t877 = sext i32 %a1.last.868 to i64
  %index.offset.878 = sub i64 %a.last.875, %t876  ; index - first
  %t879 = sub i64 %t877, %t876
  %t880 = add i64 %t879, 1
  %t881 = icmp slt i64 %t880, 1
  %index.room.882 = select i1 %t881, i64 0, i64 %t880  ; the elements
  %index.outside.883 = icmp uge i64 %index.offset.878, %index.room.882
  br i1 %index.outside.883, label %L331, label %L332, !prof !0
L331:
  br label %L142  ; index check failed
L332:
  %t884 = sext i32 %t873 to i64
  %t885 = sext i32 %a1.first.866 to i64
  %elt.offset.886 = sub nsw i64 %t884, %t885  ; index - A'FIRST
  %a.elt.addr.887 = getelementptr inbounds i8, ptr %a.data.863, i64 %elt.offset.886  ; &A (I)
  %a.elt.888 = load i8, ptr %a.elt.addr.887  ; A (I)
  %t889 = add i8 0, 35
  %t890 = icmp ne i8 %a.elt.888, %t889
  %t891 = zext i1 %t890 to i8
  %t892 = icmp ne i8 %t891, 0
  br label %Landthen_merge333
Landthen_merge333:
  br label %Landthen_done327
Landthen_done327:
  %t893 = phi i1 [ false, %Landthen_check328 ], [ %t892, %Landthen_merge333 ]
  %t894 = zext i1 %t893 to i8
  %t895 = icmp ne i8 %t894, 0
  br i1 %t895, label %L324, label %L325  ; WHILE cond -> body/exit
  ; -- loop body (L324)
L324:
  ; [sparrow-client_wire.adb:122:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Url (symbol)
  %t896 = load {ptr, ptr}, ptr %url_s11969
  %a.data.897 = extractvalue {ptr, ptr} %t896, 0
  %a.bounds.898 = extractvalue {ptr, ptr} %t896, 1
  %a1.first.addr.899 = getelementptr inbounds i32, ptr %a.bounds.898, i32 0
  %a1.first.900 = load i32, ptr %a1.first.addr.899
  %a1.last.addr.901 = getelementptr inbounds i32, ptr %a.bounds.898, i32 1
  %a1.last.902 = load i32, ptr %a1.last.addr.901
  %t903 = load i32, ptr %target_last_s11979, !range !8
  %t904 = add i32 0, 1
  %t906 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t903, i32 %t904)
  %t907 = extractvalue {i32, i1} %t906, 0
  %t908 = extractvalue {i32, i1} %t906, 1
  br i1 %t908, label %L335, label %L336, !prof !0
L335:
  br label %L142  ; arithmetic overflow
L336:
  %a.last.909 = sext i32 %t907 to i64
  %t910 = sext i32 %a1.first.900 to i64
  %t911 = sext i32 %a1.last.902 to i64
  %index.offset.912 = sub i64 %a.last.909, %t910  ; index - first
  %t913 = sub i64 %t911, %t910
  %t914 = add i64 %t913, 1
  %t915 = icmp slt i64 %t914, 1
  %index.room.916 = select i1 %t915, i64 0, i64 %t914  ; the elements
  %index.outside.917 = icmp uge i64 %index.offset.912, %index.room.916
  br i1 %index.outside.917, label %L337, label %L338, !prof !0
L337:
  br label %L142  ; index check failed
L338:
  %t918 = sext i32 %t907 to i64
  %t919 = sext i32 %a1.first.900 to i64
  %elt.offset.920 = sub nsw i64 %t918, %t919  ; index - A'FIRST
  %a.elt.addr.921 = getelementptr inbounds i8, ptr %a.data.897, i64 %elt.offset.920  ; &A (I)
  %a.elt.922 = load i8, ptr %a.elt.addr.921  ; A (I)
  %t923 = add i8 0, 32
  %t924 = icmp ule i8 %a.elt.922, %t923
  %t925 = zext i1 %t924 to i8
  %t926 = icmp ne i8 %t925, 0
  br label %Lorelse_check341
Lorelse_check341:
  br i1 %t926, label %Lorelse_done340, label %Lorelse_right339
Lorelse_right339:
  ; apply Url (symbol)
  %t927 = load {ptr, ptr}, ptr %url_s11969
  %a.data.928 = extractvalue {ptr, ptr} %t927, 0
  %a.bounds.929 = extractvalue {ptr, ptr} %t927, 1
  %a1.first.addr.930 = getelementptr inbounds i32, ptr %a.bounds.929, i32 0
  %a1.first.931 = load i32, ptr %a1.first.addr.930
  %a1.last.addr.932 = getelementptr inbounds i32, ptr %a.bounds.929, i32 1
  %a1.last.933 = load i32, ptr %a1.last.addr.932
  %t934 = load i32, ptr %target_last_s11979, !range !8
  %t935 = add i32 0, 1
  %t937 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t934, i32 %t935)
  %t938 = extractvalue {i32, i1} %t937, 0
  %t939 = extractvalue {i32, i1} %t937, 1
  br i1 %t939, label %L342, label %L343, !prof !0
L342:
  br label %L142  ; arithmetic overflow
L343:
  %a.last.940 = sext i32 %t938 to i64
  %t941 = sext i32 %a1.first.931 to i64
  %t942 = sext i32 %a1.last.933 to i64
  %index.offset.943 = sub i64 %a.last.940, %t941  ; index - first
  %t944 = sub i64 %t942, %t941
  %t945 = add i64 %t944, 1
  %t946 = icmp slt i64 %t945, 1
  %index.room.947 = select i1 %t946, i64 0, i64 %t945  ; the elements
  %index.outside.948 = icmp uge i64 %index.offset.943, %index.room.947
  br i1 %index.outside.948, label %L344, label %L345, !prof !0
L344:
  br label %L142  ; index check failed
L345:
  %t949 = sext i32 %t938 to i64
  %t950 = sext i32 %a1.first.931 to i64
  %elt.offset.951 = sub nsw i64 %t949, %t950  ; index - A'FIRST
  %a.elt.addr.952 = getelementptr inbounds i8, ptr %a.data.928, i64 %elt.offset.951  ; &A (I)
  %a.elt.953 = load i8, ptr %a.elt.addr.952  ; A (I)
  %t955 = add i32 0, 127
  %t956 = icmp slt i32 %t955, 0
  br i1 %t956, label %L348, label %L346, !prof !0
L346:
  %t957 = icmp sgt i32 %t955, 255
  br i1 %t957, label %L348, label %L347, !prof !0
L348:
  br label %L142  ; 'VAL
L347:
  %t958 = trunc i32 %t955 to i8
  %t959 = icmp eq i8 %a.elt.953, %t958
  %t960 = zext i1 %t959 to i8
  %t961 = icmp ne i8 %t960, 0
  br label %Lorelse_merge349
Lorelse_merge349:
  br label %Lorelse_done340
Lorelse_done340:
  %t962 = phi i1 [ true, %Lorelse_check341 ], [ %t961, %Lorelse_merge349 ]
  %t963 = zext i1 %t962 to i8
  %t964 = icmp ne i8 %t963, 0
  br i1 %t964, label %L350, label %L351  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L350:
  ; [sparrow-client_wire.adb:123:13]
  ; RETURN from Split_Url
  %t965 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t965, ptr %rejected_s11970, i64 23, i1 false)  ; record return copy
  ret ptr %t965
L351:
  br label %L334
  ; -- END IF
L334:
  ; [sparrow-client_wire.adb:125:10]
  ; ASSIGN Target_Last :=
  %t968 = load i32, ptr %target_last_s11979, !range !8
  %t969 = add i32 0, 1
  %t971 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t968, i32 %t969)
  %t972 = extractvalue {i32, i1} %t971, 0
  %t973 = extractvalue {i32, i1} %t971, 1
  br i1 %t973, label %L352, label %L353, !prof !0
L352:
  br label %L142  ; arithmetic overflow
L353:
  %t977 = icmp sge i32 %t972, 0
  %t978 = icmp sle i32 %t972, 2147483647
  %t979 = and i1 %t977, %t978
  br i1 %t979, label %L355, label %L354, !prof !1
L354:
  br label %L142  ; bound check
L355:
  store i32 %t972, ptr %target_last_s11979  ; assignment
  ; -- back to loop header
  br label %L323
  ; -- END LOOP (L325)
L325:
  ; [sparrow-client_wire.adb:128:7]
  ; RETURN from Split_Url
  %t980 = call ptr @__ada_sec_stack_alloc(i64 23)  ; the result, built where it is returned
  %t981 = getelementptr i8, ptr %t980, i64 0  ; field
  store i8 1, ptr %t981
  %t983 = getelementptr i8, ptr %t980, i64 1  ; field
  %t984 = load i8, ptr %secure_s11971
  store i8 %t984, ptr %t983
  %t985 = getelementptr i8, ptr %t980, i64 2  ; field
  %t986 = getelementptr i8, ptr %t985, i64 0  ; field
  %t987 = load i32, ptr %host_first_s11974
  store i32 %t987, ptr %t986
  %t988 = getelementptr i8, ptr %t985, i64 4  ; field
  %t989 = load i32, ptr %host_last_s11975
  store i32 %t989, ptr %t988
  %t990 = getelementptr i8, ptr %t980, i64 10  ; field
  %t991 = load i8, ptr %bracketed_s11976, !range !10
  store i8 %t991, ptr %t990
  %t992 = getelementptr i8, ptr %t980, i64 11  ; field
  %t993 = load i32, ptr %port_s11978, !range !11
  store i32 %t993, ptr %t992
  %t994 = getelementptr i8, ptr %t980, i64 15  ; field
  ; [sparrow-client_wire.adb:133:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t995 = load i32, ptr %target_last_s11979, !range !8
  %t996 = load i32, ptr %authority_last_s11973, !range !8
  %t997 = icmp sgt i32 %t995, %t996
  %t998 = zext i1 %t997 to i8
  %t999 = icmp ne i8 %t998, 0
  br i1 %t999, label %L357, label %L358  ; IF expression condition
L357:
  %t1000 = getelementptr i8, ptr %t994, i64 0  ; field
  %t1001 = load i32, ptr %authority_last_s11973, !range !8
  %t1002 = add i32 0, 1
  %t1004 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1001, i32 %t1002)
  %t1005 = extractvalue {i32, i1} %t1004, 0
  %t1006 = extractvalue {i32, i1} %t1004, 1
  br i1 %t1006, label %L359, label %L360, !prof !0
L359:
  br label %L142  ; arithmetic overflow
L360:
  %t1009 = icmp sge i32 %t1005, 1
  %t1010 = icmp sle i32 %t1005, 2147483647
  %t1011 = and i1 %t1009, %t1010
  br i1 %t1011, label %L362, label %L361, !prof !1
L361:
  br label %L142  ; bound check
L362:
  store i32 %t1005, ptr %t1000
  %t1012 = getelementptr i8, ptr %t994, i64 4  ; field
  %t1013 = load i32, ptr %target_last_s11979, !range !8
  store i32 %t1013, ptr %t1012
  br label %L363
L363:
  br label %L356
L358:
  call void @llvm.memmove.p0.p0.i64(ptr %t994, ptr @sparrow__encoding__empty, i64 8, i1 false)
  br label %L364
L364:
  br label %L356
L356:
  %t1016 = phi ptr [ %t994, %L363 ], [ %t994, %L364 ]
  ret ptr %t980
}


; ============================================================
; FUNCTION Head_End
  ; [sparrow-client_wire.adb:142:4]
; ============================================================
define i32 @sparrow__client_wire__head_end_s3343499586({ptr, ptr} %p0) {
entry:
  %answer_s11983 = alloca {ptr, ptr}
  %index_s11984 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %answer_s11983
  ; [sparrow-client_wire.adb:145:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = load {ptr, ptr}, ptr %answer_s11983
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first, %a1.last
  br i1 %Index.range.null, label %L370, label %L367, !prof !5  ; -> loop.exit / loop.init
L367:
  store i32 %a1.first, ptr %index_s11984
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L368
L368:
  %t13 = load i32, ptr %index_s11984
  ; [sparrow-client_wire.adb:146:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t14 = load {ptr, ptr}, ptr %answer_s11983
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds.16 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %t21 = load i32, ptr %index_s11984, !range !9
  %t22 = sext i32 %t21 to i64
  %t23 = sext i32 %a1.first.18 to i64
  %elt.offset = sub nsw i64 %t22, %t23  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t28 = icmp eq i8 %a.elt, 10
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br label %Landthen_check374
Landthen_check374:
  br i1 %t30, label %Landthen_right372, label %Landthen_done373
Landthen_right372:
  %t31 = load i32, ptr %index_s11984, !range !9
  %t33 = load {ptr, ptr}, ptr %answer_s11983
  %a.bounds.34 = extractvalue {ptr, ptr} %t33, 1
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.34, i32 0
  %a1.first.36 = load i32, ptr %a1.first.addr.35
  %t37 = icmp sgt i32 %t31, %a1.first.36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_merge375
Landthen_merge375:
  br label %Landthen_done373
Landthen_done373:
  %t40 = phi i1 [ false, %Landthen_check374 ], [ %t39, %Landthen_merge375 ]
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br i1 %t42, label %L376, label %L377  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L376:
  ; [sparrow-client_wire.adb:147:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t43 = load {ptr, ptr}, ptr %answer_s11983
  %a.data.44 = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = load i32, ptr %index_s11984, !range !9
  %t51 = add i32 0, 1
  %t53 = sub nsw i32 %t50, %t51  ; wrapping here is erroneous or impossible
  %a.last = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first.47 to i64
  %t56 = sext i32 %a1.last.49 to i64
  %index.offset = sub i64 %a.last, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L379, label %L380, !prof !0
L379:
  br label %L381
L381:
  %t63 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t63)  ; index check failed
  unreachable
L380:
  %t64 = sext i32 %t53 to i64
  %t65 = sext i32 %a1.first.47 to i64
  %elt.offset.66 = sub nsw i64 %t64, %t65  ; index - A'FIRST
  %a.elt.addr.67 = getelementptr inbounds i8, ptr %a.data.44, i64 %elt.offset.66  ; &A (I)
  %a.elt.68 = load i8, ptr %a.elt.addr.67  ; A (I)
  %t70 = icmp eq i8 %a.elt.68, 10
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Lorelse_check384
Lorelse_check384:
  br i1 %t72, label %Lorelse_done383, label %Lorelse_right382
Lorelse_right382:
  ; apply Answer (symbol)
  %t73 = load {ptr, ptr}, ptr %answer_s11983
  %a.data.74 = extractvalue {ptr, ptr} %t73, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t73, 1
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = load i32, ptr %index_s11984, !range !9
  %t81 = add i32 0, 1
  %t83 = sub nsw i32 %t80, %t81  ; wrapping here is erroneous or impossible
  %a.last.84 = sext i32 %t83 to i64
  %t85 = sext i32 %a1.first.77 to i64
  %t86 = sext i32 %a1.last.79 to i64
  %index.offset.87 = sub i64 %a.last.84, %t85  ; index - first
  %t88 = sub i64 %t86, %t85
  %t89 = add i64 %t88, 1
  %t90 = icmp slt i64 %t89, 1
  %index.room.91 = select i1 %t90, i64 0, i64 %t89  ; the elements
  %index.outside.92 = icmp uge i64 %index.offset.87, %index.room.91
  br i1 %index.outside.92, label %L385, label %L386, !prof !0
L385:
  br label %L381  ; index check failed
L386:
  %t93 = sext i32 %t83 to i64
  %t94 = sext i32 %a1.first.77 to i64
  %elt.offset.95 = sub nsw i64 %t93, %t94  ; index - A'FIRST
  %a.elt.addr.96 = getelementptr inbounds i8, ptr %a.data.74, i64 %elt.offset.95  ; &A (I)
  %a.elt.97 = load i8, ptr %a.elt.addr.96  ; A (I)
  %t99 = icmp eq i8 %a.elt.97, 13
  %t100 = zext i1 %t99 to i8
  %t101 = icmp ne i8 %t100, 0
  br label %Landthen_check389
Landthen_check389:
  br i1 %t101, label %Landthen_right387, label %Landthen_done388
Landthen_right387:
  %t102 = load i32, ptr %index_s11984, !range !9
  %t103 = add i32 0, 1
  %t105 = sub nsw i32 %t102, %t103  ; wrapping here is erroneous or impossible
  %t107 = load {ptr, ptr}, ptr %answer_s11983
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %t111 = icmp sgt i32 %t105, %a1.first.110
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_merge390
Landthen_merge390:
  br label %Landthen_done388
Landthen_done388:
  %t114 = phi i1 [ false, %Landthen_check389 ], [ %t113, %Landthen_merge390 ]
  %t115 = zext i1 %t114 to i8
  %t116 = icmp ne i8 %t115, 0
  br label %Landthen_check393
Landthen_check393:
  br i1 %t116, label %Landthen_right391, label %Landthen_done392
Landthen_right391:
  ; apply Answer (symbol)
  %t117 = load {ptr, ptr}, ptr %answer_s11983
  %a.data.118 = extractvalue {ptr, ptr} %t117, 0
  %a.bounds.119 = extractvalue {ptr, ptr} %t117, 1
  %a1.first.addr.120 = getelementptr inbounds i32, ptr %a.bounds.119, i32 0
  %a1.first.121 = load i32, ptr %a1.first.addr.120
  %a1.last.addr.122 = getelementptr inbounds i32, ptr %a.bounds.119, i32 1
  %a1.last.123 = load i32, ptr %a1.last.addr.122
  %t124 = load i32, ptr %index_s11984, !range !9
  %t125 = add i32 0, 2
  %t127 = sub nsw i32 %t124, %t125  ; wrapping here is erroneous or impossible
  %a.last.128 = sext i32 %t127 to i64
  %t129 = sext i32 %a1.first.121 to i64
  %t130 = sext i32 %a1.last.123 to i64
  %index.offset.131 = sub i64 %a.last.128, %t129  ; index - first
  %t132 = sub i64 %t130, %t129
  %t133 = add i64 %t132, 1
  %t134 = icmp slt i64 %t133, 1
  %index.room.135 = select i1 %t134, i64 0, i64 %t133  ; the elements
  %index.outside.136 = icmp uge i64 %index.offset.131, %index.room.135
  br i1 %index.outside.136, label %L394, label %L395, !prof !0
L394:
  br label %L381  ; index check failed
L395:
  %t137 = sext i32 %t127 to i64
  %t138 = sext i32 %a1.first.121 to i64
  %elt.offset.139 = sub nsw i64 %t137, %t138  ; index - A'FIRST
  %a.elt.addr.140 = getelementptr inbounds i8, ptr %a.data.118, i64 %elt.offset.139  ; &A (I)
  %a.elt.141 = load i8, ptr %a.elt.addr.140  ; A (I)
  %t143 = icmp eq i8 %a.elt.141, 10
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br label %Landthen_merge396
Landthen_merge396:
  br label %Landthen_done392
Landthen_done392:
  %t146 = phi i1 [ false, %Landthen_check393 ], [ %t145, %Landthen_merge396 ]
  %t147 = zext i1 %t146 to i8
  %t148 = icmp ne i8 %t147, 0
  br label %Lorelse_merge397
Lorelse_merge397:
  br label %Lorelse_done383
Lorelse_done383:
  %t149 = phi i1 [ true, %Lorelse_check384 ], [ %t148, %Lorelse_merge397 ]
  %t150 = zext i1 %t149 to i8
  %t151 = icmp ne i8 %t150, 0
  br i1 %t151, label %L398, label %L399  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L398:
  ; [sparrow-client_wire.adb:151:16]
  ; RETURN from Head_End
  %t152 = load i32, ptr %index_s11984, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t152
L399:
  br label %L378
  ; -- END IF
L378:
  br label %L371
L377:
  br label %L371
  ; -- END IF
L371:
  br label %L369
L369:
  %Index.at.last = icmp eq i32 %t13, %a1.last
  br i1 %Index.at.last, label %L370, label %L400  ; -> loop.exit / loop.inc
L400:
  %t154 = add nsw i32 %t13, 1
  store i32 %t154, ptr %index_s11984
  br label %L368
L370:
  ; [sparrow-client_wire.adb:155:7]
  ; RETURN from Head_End
  %t155 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t155
}


; ============================================================
; FUNCTION Next_Line_Feed
  ; [sparrow-client_wire.adb:159:4]
; ============================================================
define i32 @sparrow__client_wire__next_line_feed_s2205203288({ptr, ptr} %p0, i32 %p1, i32 %p2) {
entry:
  %answer_s11986 = alloca {ptr, ptr}
  %from_s11987 = alloca i32
  %last_s11988 = alloca i32
  %index_s11989 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %answer_s11986
  store i32 %p1, ptr %from_s11987
  store i32 %p2, ptr %last_s11988
  ; [sparrow-client_wire.adb:162:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t5 = load i32, ptr %from_s11987, !range !9
  %t6 = load i32, ptr %last_s11988, !range !9
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t5, %t6
  br i1 %Index.range.null, label %L406, label %L403, !prof !5  ; -> loop.exit / loop.init
L403:
  store i32 %t5, ptr %index_s11989
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L404
L404:
  %t9 = load i32, ptr %index_s11989
  ; [sparrow-client_wire.adb:163:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t10 = load {ptr, ptr}, ptr %answer_s11986
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load i32, ptr %index_s11989, !range !9
  %a.last = sext i32 %t17 to i64
  %t19 = sext i32 %a1.first to i64
  %t20 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t19  ; index - first
  %t22 = sub i64 %t20, %t19
  %t23 = add i64 %t22, 1
  %t24 = icmp slt i64 %t23, 1
  %index.room = select i1 %t24, i64 0, i64 %t23  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L408, label %L409, !prof !0
L408:
  br label %L410
L410:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index check failed
  unreachable
L409:
  %t28 = sext i32 %t17 to i64
  %t29 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t28, %t29  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t34 = icmp eq i8 %a.elt, 10
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br i1 %t36, label %L411, label %L412  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L411:
  ; [sparrow-client_wire.adb:164:13]
  ; RETURN from Next_Line_Feed
  %t37 = load i32, ptr %index_s11989, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t37
L412:
  br label %L407
  ; -- END IF
L407:
  br label %L405
L405:
  %Index.at.last = icmp eq i32 %t9, %t6
  br i1 %Index.at.last, label %L406, label %L413  ; -> loop.exit / loop.inc
L413:
  %t39 = add nsw i32 %t9, 1
  store i32 %t39, ptr %index_s11989
  br label %L404
L406:
  ; [sparrow-client_wire.adb:167:7]
  ; RETURN from Next_Line_Feed
  %t40 = load i32, ptr %last_s11988, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  ret i32 %t40
}


; ============================================================
; PROCEDURE Parse_Length
  ; [sparrow-client_wire.adb:171:4]
; ============================================================
define void @sparrow__client_wire__parse_length_s3268550621({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %answer_s11991 = alloca {ptr, ptr}
  %index_s11995 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L415, label %L414, !prof !1  ; stack extent probe
L414:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L415
L415:
  store {ptr, ptr} %p0, ptr %answer_s11991
  %item_s11992 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %value_s11993 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s11994 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-client_wire.adb:174:7]
  ; ASSIGN Value :=
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t7 = sext i32 %t5 to i64
  store i64 %t7, ptr %value_s11993  ; assignment
  ; [sparrow-client_wire.adb:175:7]
  ; ASSIGN Valid :=
  ; apply Length (function)
  %t9 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s11992)
  %t10 = add i32 0, 0
  %t11 = icmp sgt i32 %t9, %t10
  %t12 = zext i1 %t11 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t12, ptr %valid_s11994  ; assignment
  ; [sparrow-client_wire.adb:176:7]
  ; IF statement
  ; -- evaluate condition
  %t14 = load i8, ptr %valid_s11994, !range !10
  %t16 = icmp ne i8 %t14, 0
  %t17 = xor i1 %t16, 1
  %t15 = zext i1 %t17 to i8
  %t18 = icmp ne i8 %t15, 0
  br i1 %t18, label %L417, label %L418  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L417:
  ; [sparrow-client_wire.adb:177:10]
  ; RETURN from Parse_Length
  ret void
L418:
  br label %L416
  ; -- END IF
L416:
  ; [sparrow-client_wire.adb:179:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t20 = getelementptr i8, ptr %item_s11992, i64 0  ; field
  %t21 = load i32, ptr %t20  ; .First
  %t23 = getelementptr i8, ptr %item_s11992, i64 4  ; field
  %t24 = load i32, ptr %t23  ; .Last
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t21, %t24
  br i1 %Index.range.null, label %L422, label %L419, !prof !5  ; -> loop.exit / loop.init
L419:
  store i32 %t21, ptr %index_s11995
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L420
L420:
  %t27 = load i32, ptr %index_s11995
  ; [sparrow-client_wire.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Digit (function)
  ; apply Answer (symbol)
  %t28 = load {ptr, ptr}, ptr %answer_s11991
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t35 = load i32, ptr %index_s11995, !range !9
  %a.last = sext i32 %t35 to i64
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t37  ; index - first
  %t40 = sub i64 %t38, %t37
  %t41 = add i64 %t40, 1
  %t42 = icmp slt i64 %t41, 1
  %index.room = select i1 %t42, i64 0, i64 %t41  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L424, label %L425, !prof !0
L424:
  br label %L426
L426:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; index check failed
  unreachable
L425:
  %t46 = sext i32 %t35 to i64
  %t47 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t46, %t47  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t53 = zext i8 %a.elt to i32
  %t54 = icmp sge i32 %t53, 0
  %t55 = icmp sle i32 %t53, 255
  %t56 = and i1 %t54, %t55
  br i1 %t56, label %L428, label %L427, !prof !1
L427:
  br label %L426  ; bound check
L428:
  %t57 = call i8 @sparrow__client_wire__is_digit_s3819386617(i8 %a.elt)
  %t59 = icmp ne i8 %t57, 0
  %t60 = xor i1 %t59, 1
  %t58 = zext i1 %t60 to i8
  %t61 = icmp ne i8 %t58, 0
  br label %Lorelse_check431
Lorelse_check431:
  br i1 %t61, label %Lorelse_done430, label %Lorelse_right429
Lorelse_right429:
  %t62 = load i64, ptr %value_s11993, !range !12
  %t63 = add i64 0, 4611686018427387904  ; Last'LAST
  %t64 = add i32 0, 9
  %t66 = sext i32 %t64 to i64
  %t67 = sub nsw i64 %t63, %t66  ; wrapping here is erroneous or impossible
  %t68 = add i32 0, 10
  %t70 = sext i32 %t68 to i64
  %t69 = udiv i64 %t67, %t70
  %t71 = icmp sgt i64 %t62, %t69
  %t72 = zext i1 %t71 to i8
  %t73 = icmp ne i8 %t72, 0
  br label %Lorelse_merge432
Lorelse_merge432:
  br label %Lorelse_done430
Lorelse_done430:
  %t74 = phi i1 [ true, %Lorelse_check431 ], [ %t73, %Lorelse_merge432 ]
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L433, label %L434  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L433:
  ; [sparrow-client_wire.adb:181:13]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11994  ; assignment
  ; [sparrow-client_wire.adb:182:13]
  ; ASSIGN Value :=
  %t79 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t81 = sext i32 %t79 to i64
  store i64 %t81, ptr %value_s11993  ; assignment
  ; [sparrow-client_wire.adb:183:13]
  ; RETURN from Parse_Length
  ret void
L434:
  br label %L423
  ; -- END IF
L423:
  ; [sparrow-client_wire.adb:185:10]
  ; ASSIGN Value :=
  %t82 = load i64, ptr %value_s11993, !range !12
  %t83 = add i32 0, 10
  %t85 = sext i32 %t83 to i64
  %t86 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t82, i64 %t85)
  %t87 = extractvalue {i64, i1} %t86, 0
  %t88 = extractvalue {i64, i1} %t86, 1
  br i1 %t88, label %L435, label %L436, !prof !0
L435:
  br label %L426  ; arithmetic overflow
L436:
  ; apply Body_Size (type conversion)
  ; apply Digit (function)
  ; apply Answer (symbol)
  %t89 = load {ptr, ptr}, ptr %answer_s11991
  %a.data.90 = extractvalue {ptr, ptr} %t89, 0
  %a.bounds.91 = extractvalue {ptr, ptr} %t89, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t96 = load i32, ptr %index_s11995, !range !9
  %a.last.97 = sext i32 %t96 to i64
  %t98 = sext i32 %a1.first.93 to i64
  %t99 = sext i32 %a1.last.95 to i64
  %index.offset.100 = sub i64 %a.last.97, %t98  ; index - first
  %t101 = sub i64 %t99, %t98
  %t102 = add i64 %t101, 1
  %t103 = icmp slt i64 %t102, 1
  %index.room.104 = select i1 %t103, i64 0, i64 %t102  ; the elements
  %index.outside.105 = icmp uge i64 %index.offset.100, %index.room.104
  br i1 %index.outside.105, label %L437, label %L438, !prof !0
L437:
  br label %L426  ; index check failed
L438:
  %t106 = sext i32 %t96 to i64
  %t107 = sext i32 %a1.first.93 to i64
  %elt.offset.108 = sub nsw i64 %t106, %t107  ; index - A'FIRST
  %a.elt.addr.109 = getelementptr inbounds i8, ptr %a.data.90, i64 %elt.offset.108  ; &A (I)
  %a.elt.110 = load i8, ptr %a.elt.addr.109  ; A (I)
  %t113 = zext i8 %a.elt.110 to i32
  %t114 = icmp sge i32 %t113, 0
  %t115 = icmp sle i32 %t113, 255
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L440, label %L439, !prof !1
L439:
  br label %L426  ; bound check
L440:
  %t117 = call i32 @sparrow__client_wire__digit_s3615789739(i8 %a.elt.110)
  ; bound check omitted: the operands confine the value to Long
  %t118 = sext i32 %t117 to i64
  %t120 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t87, i64 %t118)
  %t121 = extractvalue {i64, i1} %t120, 0
  %t122 = extractvalue {i64, i1} %t120, 1
  br i1 %t122, label %L441, label %L442, !prof !0
L441:
  br label %L426  ; arithmetic overflow
L442:
  %t126 = sext i32 0 to i64
  %t127 = icmp sge i64 %t121, %t126
  %t128 = icmp sle i64 %t121, 4611686018427387904
  %t129 = and i1 %t127, %t128
  br i1 %t129, label %L444, label %L443, !prof !1
L443:
  br label %L426  ; bound check
L444:
  store i64 %t121, ptr %value_s11993  ; assignment
  br label %L421
L421:
  %Index.at.last = icmp eq i32 %t27, %t24
  br i1 %Index.at.last, label %L422, label %L445  ; -> loop.exit / loop.inc
L445:
  %t131 = add nsw i32 %t27, 1
  store i32 %t131, ptr %index_s11995
  br label %L420
L422:
  ret void
}


; ============================================================
; FUNCTION Ends_Chunked
  ; [sparrow-client_wire.adb:190:4]
; ============================================================
define i8 @sparrow__client_wire__ends_chunked_s4004151220({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) {
entry:
  %answer_s11997 = alloca {ptr, ptr}
  %first_s11999 = alloca i32
  %index_s12000 = alloca i32  ; loop parameter
  %t106 = alloca i1  ; membership choices
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L447, label %L446, !prof !1  ; stack extent probe
L446:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L447
L447:
  store {ptr, ptr} %p0, ptr %answer_s11997
  %item_s11998 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-client_wire.adb:192:7]
  ; VAR First : i32
  ; [sparrow-client_wire.adb:194:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Length (function)
  %t6 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s11998)
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L449, label %L450  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L449:
  ; [sparrow-client_wire.adb:195:10]
  ; RETURN from Ends_Chunked
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L450:
  br label %L448
  ; -- END IF
L448:
  ; [sparrow-client_wire.adb:197:7]
  ; ASSIGN First :=
  %t13 = getelementptr i8, ptr %item_s11998, i64 0  ; field
  %t14 = load i32, ptr %t13  ; .First
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t14, ptr %first_s11999  ; assignment
  ; [sparrow-client_wire.adb:198:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t17 = getelementptr i8, ptr %item_s11998, i64 0  ; field
  %t18 = load i32, ptr %t17  ; .First
  %t20 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t21 = load i32, ptr %t20  ; .Last
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t18, %t21
  br i1 %Index.range.null, label %L454, label %L451, !prof !5  ; -> loop.exit / loop.init
L451:
  store i32 %t18, ptr %index_s12000
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L452
L452:
  %t24 = load i32, ptr %index_s12000
  ; [sparrow-client_wire.adb:199:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t25 = load {ptr, ptr}, ptr %answer_s11997
  %a.data = extractvalue {ptr, ptr} %t25, 0
  %a.bounds = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t32 = load i32, ptr %index_s12000, !range !9
  %a.last = sext i32 %t32 to i64
  %t34 = sext i32 %a1.first to i64
  %t35 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t34  ; index - first
  %t37 = sub i64 %t35, %t34
  %t38 = add i64 %t37, 1
  %t39 = icmp slt i64 %t38, 1
  %index.room = select i1 %t39, i64 0, i64 %t38  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L456, label %L457, !prof !0
L456:
  br label %L458
L458:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; index check failed
  unreachable
L457:
  %t43 = sext i32 %t32 to i64
  %t44 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t43, %t44  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t48 = add i8 0, 44
  %t49 = icmp eq i8 %a.elt, %t48
  %t50 = zext i1 %t49 to i8
  %t51 = icmp ne i8 %t50, 0
  br label %Landthen_check461
Landthen_check461:
  br i1 %t51, label %Landthen_right459, label %Landthen_done460
Landthen_right459:
  %t52 = load i32, ptr %index_s12000, !range !9
  %t54 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t55 = load i32, ptr %t54  ; .Last
  %t56 = icmp slt i32 %t52, %t55
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Landthen_merge462
Landthen_merge462:
  br label %Landthen_done460
Landthen_done460:
  %t59 = phi i1 [ false, %Landthen_check461 ], [ %t58, %Landthen_merge462 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L463, label %L464  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L463:
  ; [sparrow-client_wire.adb:200:13]
  ; ASSIGN First :=
  %t62 = load i32, ptr %index_s12000, !range !9
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L465, label %L466, !prof !0
L465:
  br label %L458  ; arithmetic overflow
L466:
  %t71 = icmp sge i32 %t66, 1
  %t72 = icmp sle i32 %t66, 2147483647
  %t73 = and i1 %t71, %t72
  br i1 %t73, label %L468, label %L467, !prof !1
L467:
  br label %L458  ; bound check
L468:
  store i32 %t66, ptr %first_s11999  ; assignment
  br label %L455
L464:
  br label %L455
  ; -- END IF
L455:
  br label %L453
L453:
  %Index.at.last = icmp eq i32 %t24, %t21
  br i1 %Index.at.last, label %L454, label %L469  ; -> loop.exit / loop.inc
L469:
  %t75 = add nsw i32 %t24, 1
  store i32 %t75, ptr %index_s12000
  br label %L452
L454:
  ; [sparrow-client_wire.adb:203:7]
  ; LOOP (anonymous)
  %iteration.mark.76 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L470
  ; -- loop header (L470)
L470:
  ; -- WHILE condition
  %t77 = load i32, ptr %first_s11999, !range !9
  %t79 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t80 = load i32, ptr %t79  ; .Last
  %t81 = icmp sle i32 %t77, %t80
  %t82 = zext i1 %t81 to i8
  %t83 = icmp ne i8 %t82, 0
  br label %Landthen_check475
Landthen_check475:
  br i1 %t83, label %Landthen_right473, label %Landthen_done474
Landthen_right473:
  ; apply Answer (symbol)
  %t84 = load {ptr, ptr}, ptr %answer_s11997
  %a.data.85 = extractvalue {ptr, ptr} %t84, 0
  %a.bounds.86 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.87 = getelementptr inbounds i32, ptr %a.bounds.86, i32 0
  %a1.first.88 = load i32, ptr %a1.first.addr.87
  %a1.last.addr.89 = getelementptr inbounds i32, ptr %a.bounds.86, i32 1
  %a1.last.90 = load i32, ptr %a1.last.addr.89
  %t91 = load i32, ptr %first_s11999, !range !9
  %a.last.92 = sext i32 %t91 to i64
  %t93 = sext i32 %a1.first.88 to i64
  %t94 = sext i32 %a1.last.90 to i64
  %index.offset.95 = sub i64 %a.last.92, %t93  ; index - first
  %t96 = sub i64 %t94, %t93
  %t97 = add i64 %t96, 1
  %t98 = icmp slt i64 %t97, 1
  %index.room.99 = select i1 %t98, i64 0, i64 %t97  ; the elements
  %index.outside.100 = icmp uge i64 %index.offset.95, %index.room.99
  br i1 %index.outside.100, label %L476, label %L477, !prof !0
L476:
  br label %L458  ; index check failed
L477:
  %t101 = sext i32 %t91 to i64
  %t102 = sext i32 %a1.first.88 to i64
  %elt.offset.103 = sub nsw i64 %t101, %t102  ; index - A'FIRST
  %a.elt.addr.104 = getelementptr inbounds i8, ptr %a.data.85, i64 %elt.offset.103  ; &A (I)
  %a.elt.105 = load i8, ptr %a.elt.addr.104  ; A (I)
  store i1 true, ptr %t106
  %t107 = add i8 0, 32
  %t108 = icmp eq i8 %a.elt.105, %t107
  %t109 = xor i1 %t108, 1
  %t110 = load i1, ptr %t106
  %t111 = and i1 %t110, %t109
  store i1 %t111, ptr %t106
  %t112 = load i1, ptr %t106
  br i1 %t112, label %L479, label %L478  ; try the next choice while none has matched
L479:
  %t114 = icmp eq i8 %a.elt.105, 9
  %t115 = xor i1 %t114, 1
  %t116 = load i1, ptr %t106
  %t117 = and i1 %t116, %t115
  store i1 %t117, ptr %t106
  br label %L478
L478:
  %t118 = load i1, ptr %t106
  %t119 = xor i1 %t118, 1
  %t120 = zext i1 %t119 to i8
  %t121 = icmp ne i8 %t120, 0
  br label %Landthen_merge480
Landthen_merge480:
  br label %Landthen_done474
Landthen_done474:
  %t122 = phi i1 [ false, %Landthen_check475 ], [ %t121, %Landthen_merge480 ]
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br i1 %t124, label %L471, label %L472  ; WHILE cond -> body/exit
  ; -- loop body (L471)
L471:
  ; [sparrow-client_wire.adb:204:10]
  ; ASSIGN First :=
  %t125 = load i32, ptr %first_s11999, !range !9
  %t126 = add i32 0, 1
  %t128 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t125, i32 %t126)
  %t129 = extractvalue {i32, i1} %t128, 0
  %t130 = extractvalue {i32, i1} %t128, 1
  br i1 %t130, label %L481, label %L482, !prof !0
L481:
  br label %L458  ; arithmetic overflow
L482:
  %t134 = icmp sge i32 %t129, 1
  %t135 = icmp sle i32 %t129, 2147483647
  %t136 = and i1 %t134, %t135
  br i1 %t136, label %L484, label %L483, !prof !1
L483:
  br label %L458  ; bound check
L484:
  store i32 %t129, ptr %first_s11999  ; assignment
  ; -- back to loop header
  br label %L470
  ; -- END LOOP (L472)
L472:
  ; [sparrow-client_wire.adb:206:7]
  ; RETURN from Ends_Chunked
  %t137 = load i32, ptr %first_s11999, !range !9
  %t139 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t140 = load i32, ptr %t139  ; .Last
  %t141 = icmp sle i32 %t137, %t140
  %t142 = zext i1 %t141 to i8
  %t143 = icmp ne i8 %t142, 0
  br label %Landthen_check487
Landthen_check487:
  br i1 %t143, label %Landthen_right485, label %Landthen_done486
Landthen_right485:
  ; apply Same_Text (function)
  ; apply Answer (symbol)
  %t144 = load {ptr, ptr}, ptr %answer_s11997
  %a.data.145 = extractvalue {ptr, ptr} %t144, 0
  %a.bounds.146 = extractvalue {ptr, ptr} %t144, 1
  %a1.first.addr.147 = getelementptr inbounds i32, ptr %a.bounds.146, i32 0
  %a1.first.148 = load i32, ptr %a1.first.addr.147
  %a1.last.addr.149 = getelementptr inbounds i32, ptr %a.bounds.146, i32 1
  %a1.last.150 = load i32, ptr %a1.last.addr.149
  %t151 = load i32, ptr %first_s11999, !range !9
  %t153 = getelementptr i8, ptr %item_s11998, i64 4  ; field
  %t154 = load i32, ptr %t153  ; .Last
  %t155 = icmp slt i32 %t151, %a1.first.148
  %t156 = icmp sgt i32 %t151, %a1.last.150
  %t157 = or i1 %t155, %t156
  %t158 = icmp slt i32 %t154, %a1.first.148
  %t159 = or i1 %t157, %t158
  %t160 = icmp sgt i32 %t154, %a1.last.150
  %t161 = or i1 %t159, %t160
  %t162 = icmp sle i32 %t151, %t154
  %t163 = and i1 %t161, %t162
  br i1 %t163, label %L488, label %L489, !prof !0
L488:
  br label %L458  ; slice bound outside array
L489:
  %t164 = sub i32 %t151, %a1.first.148
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.145, i32 %t164  ; &A (slice'FIRST)
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t151, ptr %a1.first.addr.167
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t154, ptr %a1.last.addr.168
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t171 = getelementptr [7 x i8], ptr @.str3, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd3, 1
  %t174 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %fat, {ptr, ptr} %fat.173)
  %t175 = icmp ne i8 %t174, 0
  br label %Landthen_merge490
Landthen_merge490:
  br label %Landthen_done486
Landthen_done486:
  %t176 = phi i1 [ false, %Landthen_check487 ], [ %t175, %Landthen_merge490 ]
  %t177 = zext i1 %t176 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t177
}


; ============================================================
; FUNCTION Parse_Head
  ; [sparrow-client_wire.adb:209:4]
; ============================================================
define ptr @sparrow__client_wire__parse_head_s4046340271({ptr, ptr} %p0, i8 %p1, i32 %p2) {
entry:
  %answer_s12001 = alloca {ptr, ptr}
  %asked_head_s12002 = alloca i8
  %max_head_length_s12003 = alloca i32
  %last_feed_s12004 = alloca i32
  %headers_s12005 = alloca [100 x [16 x i8]], align 4
  %t10 = alloca i32
  %t16 = alloca [16 x i8]  ; record aggregate
  %header_total_s12006 = alloca i8
  %status_s12007 = alloca i32
  %minor_s12008 = alloca i32
  %position_s12009 = alloca i32
  %feed_s12010 = alloca i32
  %line_last_s12011 = alloca i32
  %status_seen_s12012 = alloca i8, align 4
  %blank_feed_s12013 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t221 = alloca i1  ; whether the elements agree
  %t259 = alloca i1  ; membership choices
  %t676 = alloca i1  ; membership choices
  %colon_s12014 = alloca i32
  %first_s12015 = alloca i32
  %last_s12016 = alloca i32
  %t845 = alloca i1  ; membership choices
  %t904 = alloca i1  ; membership choices
  %index_s12017 = alloca i32  ; loop parameter
  %t1052 = alloca [16 x i8]  ; record aggregate
  %ss.mark = alloca { ptr, i64, i64 }
  %framing_s12018 = alloca i8
  %body_length_s12019 = alloca i64
  %has_length_s12020 = alloca i8, align 4
  %coding_s12021 = alloca [8 x i8], align 8  ; record type
  %has_coding_s12022 = alloca i8, align 4
  %value_s12023 = alloca i64
  %valid_s12024 = alloca i8, align 4
  %index_s12025 = alloca i8  ; loop parameter
  %ss.mark.1113 = alloca { ptr, i64, i64 }
  %ss.mark.1115 = alloca { ptr, i64, i64 }
  %name_s12026 = alloca {ptr, ptr}
  %t1167 = alloca i64  ; copy-in/copy-out temp
  %t1170 = alloca i8  ; copy-in/copy-out temp
  %t1226 = alloca i1  ; membership choices
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L492, label %L491, !prof !1  ; stack extent probe
L491:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L492
L492:
  store {ptr, ptr} %p0, ptr %answer_s12001
  store i8 %p1, ptr %asked_head_s12002
  store i32 %p2, ptr %max_head_length_s12003
  ; [sparrow-client_wire.adb:210:7]
  ; CONST Last_Feed : i32
  ; apply Head_End (function)
  %t5 = load {ptr, ptr}, ptr %answer_s12001
  %t6 = call i32 @sparrow__client_wire__head_end_s3343499586({ptr, ptr} %t5)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %last_feed_s12004
  ; [sparrow-client_wire.adb:211:7]
  ; VAR Headers : ptr
  %t11 = icmp sgt i32 1, 100
  br i1 %t11, label %L496, label %L493, !prof !5  ; -> loop.exit / loop.init
L493:
  store i32 1, ptr %t10
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L494
L494:
  %t13 = load i32, ptr %t10
  %t15 = sub i32 %t13, 1
  %t17 = getelementptr i8, ptr %t16, i64 0  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t17, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t19 = getelementptr i8, ptr %t16, i64 8  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t19, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t21 = sext i32 %t15 to i64
  %t22 = mul i64 %t21, 16
  %t23 = getelementptr i8, ptr %headers_s12005, i64 %t22
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %t16, i64 16, i1 false)
  br label %L495
L495:
  %t24 = icmp eq i32 %t13, 100
  br i1 %t24, label %L496, label %L497  ; -> loop.exit / loop.inc
L497:
  %t25 = add nsw i32 %t13, 1
  store i32 %t25, ptr %t10
  br label %L494
L496:
  ; [sparrow-client_wire.adb:212:7]
  ; VAR Header_Total : i8
  %t26 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Header_Count
  %t27 = trunc i32 %t26 to i8
  store i8 %t27, ptr %header_total_s12006
  ; [sparrow-client_wire.adb:213:7]
  ; VAR Status : i32
  %t28 = add i32 0, 200
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t28, ptr %status_s12007
  ; [sparrow-client_wire.adb:214:7]
  ; VAR Minor : i32
  %t29 = add i32 0, 1
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t29, ptr %minor_s12008
  ; [sparrow-client_wire.adb:215:7]
  ; VAR Position : i32
  ; [sparrow-client_wire.adb:216:7]
  ; VAR Feed : i32
  ; [sparrow-client_wire.adb:217:7]
  ; VAR Line_Last : i32
  ; [sparrow-client_wire.adb:218:7]
  ; VAR Status_Seen : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %status_seen_s12012
  ; [sparrow-client_wire.adb:219:7]
  ; VAR Blank_Feed : i32
  ; [sparrow-client_wire.adb:221:7]
  ; IF statement
  ; -- evaluate condition
  %t31 = load i32, ptr %last_feed_s12004, !range !8
  %t32 = add i32 0, 0
  %t33 = icmp eq i32 %t31, %t32
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br i1 %t35, label %L499, label %L500  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L499:
  ; [sparrow-client_wire.adb:222:10]
  ; RETURN from Parse_Head
  %t36 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  ; [sparrow-client_wire.adb:222:18]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t38 = load {ptr, ptr}, ptr %answer_s12001
  %a.bounds = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t44 = sext i32 %a1.first to i64
  %t45 = sext i32 %a1.last to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = load i32, ptr %max_head_length_s12003, !range !9
  %t52 = sext i32 %t50 to i64
  %t51 = icmp sge i64 %t49, %t52
  %t53 = zext i1 %t51 to i8
  %t54 = icmp ne i8 %t53, 0
  br i1 %t54, label %L502, label %L503  ; IF expression condition
L502:
  %t55 = getelementptr i8, ptr %t36, i64 0  ; field
  store i8 2, ptr %t55
  br label %L504
L504:
  br label %L501
L503:
  %t57 = getelementptr i8, ptr %t36, i64 0  ; field
  store i8 1, ptr %t57
  br label %L505
L505:
  br label %L501
L501:
  %t59 = phi ptr [ %t36, %L504 ], [ %t36, %L505 ]
  ret ptr %t36

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:223:7]
L500:
  %t60 = load i32, ptr %last_feed_s12004, !range !8
  %t62 = load {ptr, ptr}, ptr %answer_s12001
  %a.bounds.63 = extractvalue {ptr, ptr} %t62, 1
  %a1.first.addr.64 = getelementptr inbounds i32, ptr %a.bounds.63, i32 0
  %a1.first.65 = load i32, ptr %a1.first.addr.64
  %t67 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t60, i32 %a1.first.65)
  %t68 = extractvalue {i32, i1} %t67, 0
  %t69 = extractvalue {i32, i1} %t67, 1
  br i1 %t69, label %L506, label %L507, !prof !0
L506:
  br label %L508
L508:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t70)  ; arithmetic overflow
  unreachable
L507:
  %t71 = add i32 0, 1
  %t73 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t68, i32 %t71)
  %t74 = extractvalue {i32, i1} %t73, 0
  %t75 = extractvalue {i32, i1} %t73, 1
  br i1 %t75, label %L509, label %L510, !prof !0
L509:
  br label %L508  ; arithmetic overflow
L510:
  %t76 = load i32, ptr %max_head_length_s12003, !range !9
  %t77 = icmp sgt i32 %t74, %t76
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br i1 %t79, label %L511, label %L512  ; ELSIF cond
L511:
  ; [sparrow-client_wire.adb:224:10]
  ; RETURN from Parse_Head
  %t80 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t81 = getelementptr i8, ptr %t80, i64 0  ; field
  store i8 2, ptr %t81
  ret ptr %t80
L512:
  br label %L498
  ; -- END IF
L498:
  ; [sparrow-client_wire.adb:227:7]
  ; ASSIGN Position :=
  %t84 = load {ptr, ptr}, ptr %answer_s12001
  %a.bounds.85 = extractvalue {ptr, ptr} %t84, 1
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.85, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  store i32 %a1.first.87, ptr %position_s12009  ; assignment
  ; [sparrow-client_wire.adb:228:7]
  ; LOOP (anonymous)
  %iteration.mark.89 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L513
  ; -- loop header (L513)
L513:
  br label %L514
  ; -- loop body (L514)
L514:
  ; [sparrow-client_wire.adb:230:10]
  ; ASSIGN Feed :=
  ; apply Next_Line_Feed (function)
  %t90 = load {ptr, ptr}, ptr %answer_s12001
  %t91 = load i32, ptr %position_s12009, !range !9
  %t92 = load i32, ptr %last_feed_s12004, !range !8
  %t95 = icmp sge i32 %t92, 1
  %t96 = icmp sle i32 %t92, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L517, label %L516, !prof !1
L516:
  br label %L508  ; bound check
L517:
  %t98 = call i32 @sparrow__client_wire__next_line_feed_s2205203288({ptr, ptr} %t90, i32 %t91, i32 %t92)
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t98, ptr %feed_s12010  ; assignment
  ; [sparrow-client_wire.adb:231:10]
  ; ASSIGN Line_Last :=
  ; [sparrow-client_wire.adb:231:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t100 = load i32, ptr %feed_s12010, !range !9
  %t101 = load i32, ptr %position_s12009, !range !9
  %t102 = icmp sgt i32 %t100, %t101
  %t103 = zext i1 %t102 to i8
  %t104 = icmp ne i8 %t103, 0
  br label %Landthen_check521
Landthen_check521:
  br i1 %t104, label %Landthen_right519, label %Landthen_done520
Landthen_right519:
  ; apply Answer (symbol)
  %t105 = load {ptr, ptr}, ptr %answer_s12001
  %a.data = extractvalue {ptr, ptr} %t105, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %t105, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = load i32, ptr %feed_s12010, !range !9
  %t113 = add i32 0, 1
  %t115 = sub nsw i32 %t112, %t113  ; wrapping here is erroneous or impossible
  %a.last = sext i32 %t115 to i64
  %t117 = sext i32 %a1.first.109 to i64
  %t118 = sext i32 %a1.last.111 to i64
  %index.offset = sub i64 %a.last, %t117  ; index - first
  %t120 = sub i64 %t118, %t117
  %t121 = add i64 %t120, 1
  %t122 = icmp slt i64 %t121, 1
  %index.room = select i1 %t122, i64 0, i64 %t121  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L522, label %L523, !prof !0
L522:
  br label %L508  ; index check failed
L523:
  %t125 = sext i32 %t115 to i64
  %t126 = sext i32 %a1.first.109 to i64
  %elt.offset = sub nsw i64 %t125, %t126  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t131 = icmp eq i8 %a.elt, 13
  %t132 = zext i1 %t131 to i8
  %t133 = icmp ne i8 %t132, 0
  br label %Landthen_merge524
Landthen_merge524:
  br label %Landthen_done520
Landthen_done520:
  %t134 = phi i1 [ false, %Landthen_check521 ], [ %t133, %Landthen_merge524 ]
  %t135 = zext i1 %t134 to i8
  %t136 = icmp ne i8 %t135, 0
  br i1 %t136, label %L525, label %L526  ; IF expression condition
L525:
  %t137 = load i32, ptr %feed_s12010, !range !9
  %t138 = add i32 0, 2
  %t140 = sub nsw i32 %t137, %t138  ; wrapping here is erroneous or impossible
  br label %L527
L527:
  br label %L518
L526:
  %t141 = load i32, ptr %feed_s12010, !range !9
  %t142 = add i32 0, 1
  %t144 = sub nsw i32 %t141, %t142  ; wrapping here is erroneous or impossible
  br label %L528
L528:
  br label %L518
L518:
  %t145 = phi i32 [ %t140, %L527 ], [ %t144, %L528 ]
  store i32 %t145, ptr %line_last_s12011  ; assignment
  ; [sparrow-client_wire.adb:233:10]
  ; IF statement
  ; -- evaluate condition
  %t147 = load i8, ptr %status_seen_s12012, !range !10
  %t149 = icmp ne i8 %t147, 0
  %t150 = xor i1 %t149, 1
  %t148 = zext i1 %t150 to i8
  %t151 = icmp ne i8 %t148, 0
  br i1 %t151, label %L530, label %L531  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L530:
  ; [sparrow-client_wire.adb:235:13]
  ; IF statement
  ; -- evaluate condition
  %t152 = load i32, ptr %line_last_s12011, !range !8
  %t153 = load i32, ptr %position_s12009, !range !9
  %t155 = sub nsw i32 %t152, %t153  ; wrapping here is erroneous or impossible
  %t156 = add i32 0, 11
  %t157 = icmp slt i32 %t155, %t156
  %t158 = zext i1 %t157 to i8
  %t159 = icmp ne i8 %t158, 0
  br label %Lorelse_check535
Lorelse_check535:
  br i1 %t159, label %Lorelse_done534, label %Lorelse_right533
Lorelse_right533:
  ; apply Answer (symbol)
  %t160 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.161 = extractvalue {ptr, ptr} %t160, 0
  %a.bounds.162 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.163 = getelementptr inbounds i32, ptr %a.bounds.162, i32 0
  %a1.first.164 = load i32, ptr %a1.first.addr.163
  %a1.last.addr.165 = getelementptr inbounds i32, ptr %a.bounds.162, i32 1
  %a1.last.166 = load i32, ptr %a1.last.addr.165
  %t167 = load i32, ptr %position_s12009, !range !9
  %t168 = load i32, ptr %position_s12009, !range !9
  %t169 = add i32 0, 6
  %t171 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t168, i32 %t169)
  %t172 = extractvalue {i32, i1} %t171, 0
  %t173 = extractvalue {i32, i1} %t171, 1
  br i1 %t173, label %L536, label %L537, !prof !0
L536:
  br label %L508  ; arithmetic overflow
L537:
  %t174 = icmp slt i32 %t167, %a1.first.164
  %t175 = icmp sgt i32 %t167, %a1.last.166
  %t176 = or i1 %t174, %t175
  %t177 = icmp slt i32 %t172, %a1.first.164
  %t178 = or i1 %t176, %t177
  %t179 = icmp sgt i32 %t172, %a1.last.166
  %t180 = or i1 %t178, %t179
  %t181 = icmp sle i32 %t167, %t172
  %t182 = and i1 %t180, %t181
  br i1 %t182, label %L538, label %L539, !prof !0
L538:
  br label %L508  ; slice bound outside array
L539:
  %t183 = sub i32 %t167, %a1.first.164
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.161, i32 %t183  ; &A (slice'FIRST)
  %a1.first.addr.186 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t167, ptr %a1.first.addr.186
  %a1.last.addr.187 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t172, ptr %a1.last.addr.187
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t190 = getelementptr [7 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.191 = insertvalue {ptr, ptr} undef, ptr %t190, 0
  %fat.192 = insertvalue {ptr, ptr} %fat.data.191, ptr @.bnd4, 1
  %a.bounds.193 = extractvalue {ptr, ptr} %fat, 1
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
  %a.bounds.204 = extractvalue {ptr, ptr} %fat.192, 1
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
  %t215 = icmp eq i64 %t203, %t214
  %a.data.216 = extractvalue {ptr, ptr} %fat, 0
  %a.data.217 = extractvalue {ptr, ptr} %fat.192, 0
  %t218 = icmp eq i64 %t203, 0
  %t219 = icmp eq i64 %t214, 0
  %t220 = and i1 %t218, %t219
  store i1 %t215, ptr %t221
  br i1 %t215, label %L540, label %L541
L540:
  %t222 = call i32 @memcmp (ptr %a.data.216, ptr %a.data.217, i64 %t203)
  %t223 = icmp eq i32 %t222, 0
  store i1 %t223, ptr %t221
  br label %L541
L541:
  %t224 = load i1, ptr %t221
  %t225 = or i1 %t220, %t224
  %t226 = xor i1 %t225, 1
  %t227 = zext i1 %t226 to i8
  %t228 = icmp ne i8 %t227, 0
  br label %Lorelse_merge542
Lorelse_merge542:
  br label %Lorelse_done534
Lorelse_done534:
  %t229 = phi i1 [ true, %Lorelse_check535 ], [ %t228, %Lorelse_merge542 ]
  %t230 = zext i1 %t229 to i8
  %t231 = icmp ne i8 %t230, 0
  br label %Lorelse_check545
Lorelse_check545:
  br i1 %t231, label %Lorelse_done544, label %Lorelse_right543
Lorelse_right543:
  ; apply Answer (symbol)
  %t232 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.233 = extractvalue {ptr, ptr} %t232, 0
  %a.bounds.234 = extractvalue {ptr, ptr} %t232, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %t239 = load i32, ptr %position_s12009, !range !9
  %t240 = add i32 0, 7
  %t242 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t239, i32 %t240)
  %t243 = extractvalue {i32, i1} %t242, 0
  %t244 = extractvalue {i32, i1} %t242, 1
  br i1 %t244, label %L546, label %L547, !prof !0
L546:
  br label %L508  ; arithmetic overflow
L547:
  %a.last.245 = sext i32 %t243 to i64
  %t246 = sext i32 %a1.first.236 to i64
  %t247 = sext i32 %a1.last.238 to i64
  %index.offset.248 = sub i64 %a.last.245, %t246  ; index - first
  %t249 = sub i64 %t247, %t246
  %t250 = add i64 %t249, 1
  %t251 = icmp slt i64 %t250, 1
  %index.room.252 = select i1 %t251, i64 0, i64 %t250  ; the elements
  %index.outside.253 = icmp uge i64 %index.offset.248, %index.room.252
  br i1 %index.outside.253, label %L548, label %L549, !prof !0
L548:
  br label %L508  ; index check failed
L549:
  %t254 = sext i32 %t243 to i64
  %t255 = sext i32 %a1.first.236 to i64
  %elt.offset.256 = sub nsw i64 %t254, %t255  ; index - A'FIRST
  %a.elt.addr.257 = getelementptr inbounds i8, ptr %a.data.233, i64 %elt.offset.256  ; &A (I)
  %a.elt.258 = load i8, ptr %a.elt.addr.257  ; A (I)
  store i1 true, ptr %t259
  %t260 = add i8 0, 48
  %t261 = icmp eq i8 %a.elt.258, %t260
  %t262 = xor i1 %t261, 1
  %t263 = load i1, ptr %t259
  %t264 = and i1 %t263, %t262
  store i1 %t264, ptr %t259
  %t265 = load i1, ptr %t259
  br i1 %t265, label %L551, label %L550  ; try the next choice while none has matched
L551:
  %t266 = add i8 0, 49
  %t267 = icmp eq i8 %a.elt.258, %t266
  %t268 = xor i1 %t267, 1
  %t269 = load i1, ptr %t259
  %t270 = and i1 %t269, %t268
  store i1 %t270, ptr %t259
  br label %L550
L550:
  %t271 = load i1, ptr %t259
  %t272 = xor i1 %t271, 1
  %t273 = xor i1 %t272, 1
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br label %Lorelse_merge552
Lorelse_merge552:
  br label %Lorelse_done544
Lorelse_done544:
  %t276 = phi i1 [ true, %Lorelse_check545 ], [ %t275, %Lorelse_merge552 ]
  %t277 = zext i1 %t276 to i8
  %t278 = icmp ne i8 %t277, 0
  br label %Lorelse_check555
Lorelse_check555:
  br i1 %t278, label %Lorelse_done554, label %Lorelse_right553
Lorelse_right553:
  ; apply Answer (symbol)
  %t279 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.280 = extractvalue {ptr, ptr} %t279, 0
  %a.bounds.281 = extractvalue {ptr, ptr} %t279, 1
  %a1.first.addr.282 = getelementptr inbounds i32, ptr %a.bounds.281, i32 0
  %a1.first.283 = load i32, ptr %a1.first.addr.282
  %a1.last.addr.284 = getelementptr inbounds i32, ptr %a.bounds.281, i32 1
  %a1.last.285 = load i32, ptr %a1.last.addr.284
  %t286 = load i32, ptr %position_s12009, !range !9
  %t287 = add i32 0, 8
  %t289 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t286, i32 %t287)
  %t290 = extractvalue {i32, i1} %t289, 0
  %t291 = extractvalue {i32, i1} %t289, 1
  br i1 %t291, label %L556, label %L557, !prof !0
L556:
  br label %L508  ; arithmetic overflow
L557:
  %a.last.292 = sext i32 %t290 to i64
  %t293 = sext i32 %a1.first.283 to i64
  %t294 = sext i32 %a1.last.285 to i64
  %index.offset.295 = sub i64 %a.last.292, %t293  ; index - first
  %t296 = sub i64 %t294, %t293
  %t297 = add i64 %t296, 1
  %t298 = icmp slt i64 %t297, 1
  %index.room.299 = select i1 %t298, i64 0, i64 %t297  ; the elements
  %index.outside.300 = icmp uge i64 %index.offset.295, %index.room.299
  br i1 %index.outside.300, label %L558, label %L559, !prof !0
L558:
  br label %L508  ; index check failed
L559:
  %t301 = sext i32 %t290 to i64
  %t302 = sext i32 %a1.first.283 to i64
  %elt.offset.303 = sub nsw i64 %t301, %t302  ; index - A'FIRST
  %a.elt.addr.304 = getelementptr inbounds i8, ptr %a.data.280, i64 %elt.offset.303  ; &A (I)
  %a.elt.305 = load i8, ptr %a.elt.addr.304  ; A (I)
  %t306 = add i8 0, 32
  %t307 = icmp ne i8 %a.elt.305, %t306
  %t308 = zext i1 %t307 to i8
  %t309 = icmp ne i8 %t308, 0
  br label %Lorelse_merge560
Lorelse_merge560:
  br label %Lorelse_done554
Lorelse_done554:
  %t310 = phi i1 [ true, %Lorelse_check555 ], [ %t309, %Lorelse_merge560 ]
  %t311 = zext i1 %t310 to i8
  %t312 = icmp ne i8 %t311, 0
  br label %Lorelse_check563
Lorelse_check563:
  br i1 %t312, label %Lorelse_done562, label %Lorelse_right561
Lorelse_right561:
  ; apply Answer (symbol)
  %t313 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.314 = extractvalue {ptr, ptr} %t313, 0
  %a.bounds.315 = extractvalue {ptr, ptr} %t313, 1
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.315, i32 0
  %a1.first.317 = load i32, ptr %a1.first.addr.316
  %a1.last.addr.318 = getelementptr inbounds i32, ptr %a.bounds.315, i32 1
  %a1.last.319 = load i32, ptr %a1.last.addr.318
  %t320 = load i32, ptr %position_s12009, !range !9
  %t321 = add i32 0, 9
  %t323 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t320, i32 %t321)
  %t324 = extractvalue {i32, i1} %t323, 0
  %t325 = extractvalue {i32, i1} %t323, 1
  br i1 %t325, label %L564, label %L565, !prof !0
L564:
  br label %L508  ; arithmetic overflow
L565:
  %a.last.326 = sext i32 %t324 to i64
  %t327 = sext i32 %a1.first.317 to i64
  %t328 = sext i32 %a1.last.319 to i64
  %index.offset.329 = sub i64 %a.last.326, %t327  ; index - first
  %t330 = sub i64 %t328, %t327
  %t331 = add i64 %t330, 1
  %t332 = icmp slt i64 %t331, 1
  %index.room.333 = select i1 %t332, i64 0, i64 %t331  ; the elements
  %index.outside.334 = icmp uge i64 %index.offset.329, %index.room.333
  br i1 %index.outside.334, label %L566, label %L567, !prof !0
L566:
  br label %L508  ; index check failed
L567:
  %t335 = sext i32 %t324 to i64
  %t336 = sext i32 %a1.first.317 to i64
  %elt.offset.337 = sub nsw i64 %t335, %t336  ; index - A'FIRST
  %a.elt.addr.338 = getelementptr inbounds i8, ptr %a.data.314, i64 %elt.offset.337  ; &A (I)
  %a.elt.339 = load i8, ptr %a.elt.addr.338  ; A (I)
  %t340 = add i8 0, 49
  %t341 = add i8 0, 57
  %t342 = zext i8 %a.elt.339 to i32
  %t343 = zext i8 %t340 to i32
  %t344 = zext i8 %t341 to i32
  %t345 = icmp sge i32 %t342, %t343
  %t346 = icmp sle i32 %t342, %t344
  %t347 = and i1 %t345, %t346
  %t348 = xor i1 %t347, 1
  %t349 = zext i1 %t348 to i8
  %t350 = icmp ne i8 %t349, 0
  br label %Lorelse_merge568
Lorelse_merge568:
  br label %Lorelse_done562
Lorelse_done562:
  %t351 = phi i1 [ true, %Lorelse_check563 ], [ %t350, %Lorelse_merge568 ]
  %t352 = zext i1 %t351 to i8
  %t353 = icmp ne i8 %t352, 0
  br label %Lorelse_check571
Lorelse_check571:
  br i1 %t353, label %Lorelse_done570, label %Lorelse_right569
Lorelse_right569:
  ; apply Is_Digit (function)
  ; apply Answer (symbol)
  %t354 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.355 = extractvalue {ptr, ptr} %t354, 0
  %a.bounds.356 = extractvalue {ptr, ptr} %t354, 1
  %a1.first.addr.357 = getelementptr inbounds i32, ptr %a.bounds.356, i32 0
  %a1.first.358 = load i32, ptr %a1.first.addr.357
  %a1.last.addr.359 = getelementptr inbounds i32, ptr %a.bounds.356, i32 1
  %a1.last.360 = load i32, ptr %a1.last.addr.359
  %t361 = load i32, ptr %position_s12009, !range !9
  %t362 = add i32 0, 10
  %t364 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t361, i32 %t362)
  %t365 = extractvalue {i32, i1} %t364, 0
  %t366 = extractvalue {i32, i1} %t364, 1
  br i1 %t366, label %L572, label %L573, !prof !0
L572:
  br label %L508  ; arithmetic overflow
L573:
  %a.last.367 = sext i32 %t365 to i64
  %t368 = sext i32 %a1.first.358 to i64
  %t369 = sext i32 %a1.last.360 to i64
  %index.offset.370 = sub i64 %a.last.367, %t368  ; index - first
  %t371 = sub i64 %t369, %t368
  %t372 = add i64 %t371, 1
  %t373 = icmp slt i64 %t372, 1
  %index.room.374 = select i1 %t373, i64 0, i64 %t372  ; the elements
  %index.outside.375 = icmp uge i64 %index.offset.370, %index.room.374
  br i1 %index.outside.375, label %L574, label %L575, !prof !0
L574:
  br label %L508  ; index check failed
L575:
  %t376 = sext i32 %t365 to i64
  %t377 = sext i32 %a1.first.358 to i64
  %elt.offset.378 = sub nsw i64 %t376, %t377  ; index - A'FIRST
  %a.elt.addr.379 = getelementptr inbounds i8, ptr %a.data.355, i64 %elt.offset.378  ; &A (I)
  %a.elt.380 = load i8, ptr %a.elt.addr.379  ; A (I)
  %t383 = zext i8 %a.elt.380 to i32
  %t384 = icmp sge i32 %t383, 0
  %t385 = icmp sle i32 %t383, 255
  %t386 = and i1 %t384, %t385
  br i1 %t386, label %L577, label %L576, !prof !1
L576:
  br label %L508  ; bound check
L577:
  %t387 = call i8 @sparrow__client_wire__is_digit_s3819386617(i8 %a.elt.380)
  %t389 = icmp ne i8 %t387, 0
  %t390 = xor i1 %t389, 1
  %t388 = zext i1 %t390 to i8
  %t391 = icmp ne i8 %t388, 0
  br label %Lorelse_merge578
Lorelse_merge578:
  br label %Lorelse_done570
Lorelse_done570:
  %t392 = phi i1 [ true, %Lorelse_check571 ], [ %t391, %Lorelse_merge578 ]
  %t393 = zext i1 %t392 to i8
  %t394 = icmp ne i8 %t393, 0
  br label %Lorelse_check581
Lorelse_check581:
  br i1 %t394, label %Lorelse_done580, label %Lorelse_right579
Lorelse_right579:
  ; apply Is_Digit (function)
  ; apply Answer (symbol)
  %t395 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.396 = extractvalue {ptr, ptr} %t395, 0
  %a.bounds.397 = extractvalue {ptr, ptr} %t395, 1
  %a1.first.addr.398 = getelementptr inbounds i32, ptr %a.bounds.397, i32 0
  %a1.first.399 = load i32, ptr %a1.first.addr.398
  %a1.last.addr.400 = getelementptr inbounds i32, ptr %a.bounds.397, i32 1
  %a1.last.401 = load i32, ptr %a1.last.addr.400
  %t402 = load i32, ptr %position_s12009, !range !9
  %t403 = add i32 0, 11
  %t405 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t402, i32 %t403)
  %t406 = extractvalue {i32, i1} %t405, 0
  %t407 = extractvalue {i32, i1} %t405, 1
  br i1 %t407, label %L582, label %L583, !prof !0
L582:
  br label %L508  ; arithmetic overflow
L583:
  %a.last.408 = sext i32 %t406 to i64
  %t409 = sext i32 %a1.first.399 to i64
  %t410 = sext i32 %a1.last.401 to i64
  %index.offset.411 = sub i64 %a.last.408, %t409  ; index - first
  %t412 = sub i64 %t410, %t409
  %t413 = add i64 %t412, 1
  %t414 = icmp slt i64 %t413, 1
  %index.room.415 = select i1 %t414, i64 0, i64 %t413  ; the elements
  %index.outside.416 = icmp uge i64 %index.offset.411, %index.room.415
  br i1 %index.outside.416, label %L584, label %L585, !prof !0
L584:
  br label %L508  ; index check failed
L585:
  %t417 = sext i32 %t406 to i64
  %t418 = sext i32 %a1.first.399 to i64
  %elt.offset.419 = sub nsw i64 %t417, %t418  ; index - A'FIRST
  %a.elt.addr.420 = getelementptr inbounds i8, ptr %a.data.396, i64 %elt.offset.419  ; &A (I)
  %a.elt.421 = load i8, ptr %a.elt.addr.420  ; A (I)
  %t424 = zext i8 %a.elt.421 to i32
  %t425 = icmp sge i32 %t424, 0
  %t426 = icmp sle i32 %t424, 255
  %t427 = and i1 %t425, %t426
  br i1 %t427, label %L587, label %L586, !prof !1
L586:
  br label %L508  ; bound check
L587:
  %t428 = call i8 @sparrow__client_wire__is_digit_s3819386617(i8 %a.elt.421)
  %t430 = icmp ne i8 %t428, 0
  %t431 = xor i1 %t430, 1
  %t429 = zext i1 %t431 to i8
  %t432 = icmp ne i8 %t429, 0
  br label %Lorelse_merge588
Lorelse_merge588:
  br label %Lorelse_done580
Lorelse_done580:
  %t433 = phi i1 [ true, %Lorelse_check581 ], [ %t432, %Lorelse_merge588 ]
  %t434 = zext i1 %t433 to i8
  %t435 = icmp ne i8 %t434, 0
  br label %Lorelse_check591
Lorelse_check591:
  br i1 %t435, label %Lorelse_done590, label %Lorelse_right589
Lorelse_right589:
  %t436 = load i32, ptr %line_last_s12011, !range !8
  %t437 = load i32, ptr %position_s12009, !range !9
  %t439 = sub nsw i32 %t436, %t437  ; wrapping here is erroneous or impossible
  %t440 = add i32 0, 11
  %t441 = icmp sgt i32 %t439, %t440
  %t442 = zext i1 %t441 to i8
  %t443 = icmp ne i8 %t442, 0
  br label %Landthen_check594
Landthen_check594:
  br i1 %t443, label %Landthen_right592, label %Landthen_done593
Landthen_right592:
  ; apply Answer (symbol)
  %t444 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.445 = extractvalue {ptr, ptr} %t444, 0
  %a.bounds.446 = extractvalue {ptr, ptr} %t444, 1
  %a1.first.addr.447 = getelementptr inbounds i32, ptr %a.bounds.446, i32 0
  %a1.first.448 = load i32, ptr %a1.first.addr.447
  %a1.last.addr.449 = getelementptr inbounds i32, ptr %a.bounds.446, i32 1
  %a1.last.450 = load i32, ptr %a1.last.addr.449
  %t451 = load i32, ptr %position_s12009, !range !9
  %t452 = add i32 0, 12
  %t454 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t451, i32 %t452)
  %t455 = extractvalue {i32, i1} %t454, 0
  %t456 = extractvalue {i32, i1} %t454, 1
  br i1 %t456, label %L595, label %L596, !prof !0
L595:
  br label %L508  ; arithmetic overflow
L596:
  %a.last.457 = sext i32 %t455 to i64
  %t458 = sext i32 %a1.first.448 to i64
  %t459 = sext i32 %a1.last.450 to i64
  %index.offset.460 = sub i64 %a.last.457, %t458  ; index - first
  %t461 = sub i64 %t459, %t458
  %t462 = add i64 %t461, 1
  %t463 = icmp slt i64 %t462, 1
  %index.room.464 = select i1 %t463, i64 0, i64 %t462  ; the elements
  %index.outside.465 = icmp uge i64 %index.offset.460, %index.room.464
  br i1 %index.outside.465, label %L597, label %L598, !prof !0
L597:
  br label %L508  ; index check failed
L598:
  %t466 = sext i32 %t455 to i64
  %t467 = sext i32 %a1.first.448 to i64
  %elt.offset.468 = sub nsw i64 %t466, %t467  ; index - A'FIRST
  %a.elt.addr.469 = getelementptr inbounds i8, ptr %a.data.445, i64 %elt.offset.468  ; &A (I)
  %a.elt.470 = load i8, ptr %a.elt.addr.469  ; A (I)
  %t471 = add i8 0, 32
  %t472 = icmp ne i8 %a.elt.470, %t471
  %t473 = zext i1 %t472 to i8
  %t474 = icmp ne i8 %t473, 0
  br label %Landthen_merge599
Landthen_merge599:
  br label %Landthen_done593
Landthen_done593:
  %t475 = phi i1 [ false, %Landthen_check594 ], [ %t474, %Landthen_merge599 ]
  %t476 = zext i1 %t475 to i8
  %t477 = icmp ne i8 %t476, 0
  br label %Lorelse_merge600
Lorelse_merge600:
  br label %Lorelse_done590
Lorelse_done590:
  %t478 = phi i1 [ true, %Lorelse_check591 ], [ %t477, %Lorelse_merge600 ]
  %t479 = zext i1 %t478 to i8
  %t480 = icmp ne i8 %t479, 0
  br i1 %t480, label %L601, label %L602  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L601:
  ; [sparrow-client_wire.adb:244:16]
  ; RETURN from Parse_Head
  %t481 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t482 = getelementptr i8, ptr %t481, i64 0  ; field
  store i8 2, ptr %t482
  ret ptr %t481
L602:
  br label %L532
  ; -- END IF
L532:
  ; [sparrow-client_wire.adb:246:13]
  ; ASSIGN Minor :=
  ; [sparrow-client_wire.adb:246:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Answer (symbol)
  %t484 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.485 = extractvalue {ptr, ptr} %t484, 0
  %a.bounds.486 = extractvalue {ptr, ptr} %t484, 1
  %a1.first.addr.487 = getelementptr inbounds i32, ptr %a.bounds.486, i32 0
  %a1.first.488 = load i32, ptr %a1.first.addr.487
  %a1.last.addr.489 = getelementptr inbounds i32, ptr %a.bounds.486, i32 1
  %a1.last.490 = load i32, ptr %a1.last.addr.489
  %t491 = load i32, ptr %position_s12009, !range !9
  %t492 = add i32 0, 7
  %t494 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t491, i32 %t492)
  %t495 = extractvalue {i32, i1} %t494, 0
  %t496 = extractvalue {i32, i1} %t494, 1
  br i1 %t496, label %L604, label %L605, !prof !0
L604:
  br label %L508  ; arithmetic overflow
L605:
  %a.last.497 = sext i32 %t495 to i64
  %t498 = sext i32 %a1.first.488 to i64
  %t499 = sext i32 %a1.last.490 to i64
  %index.offset.500 = sub i64 %a.last.497, %t498  ; index - first
  %t501 = sub i64 %t499, %t498
  %t502 = add i64 %t501, 1
  %t503 = icmp slt i64 %t502, 1
  %index.room.504 = select i1 %t503, i64 0, i64 %t502  ; the elements
  %index.outside.505 = icmp uge i64 %index.offset.500, %index.room.504
  br i1 %index.outside.505, label %L606, label %L607, !prof !0
L606:
  br label %L508  ; index check failed
L607:
  %t506 = sext i32 %t495 to i64
  %t507 = sext i32 %a1.first.488 to i64
  %elt.offset.508 = sub nsw i64 %t506, %t507  ; index - A'FIRST
  %a.elt.addr.509 = getelementptr inbounds i8, ptr %a.data.485, i64 %elt.offset.508  ; &A (I)
  %a.elt.510 = load i8, ptr %a.elt.addr.509  ; A (I)
  %t511 = add i8 0, 49
  %t512 = icmp eq i8 %a.elt.510, %t511
  %t513 = zext i1 %t512 to i8
  %t514 = icmp ne i8 %t513, 0
  br i1 %t514, label %L608, label %L609  ; IF expression condition
L608:
  %t515 = add i32 0, 1
  br label %L610
L610:
  br label %L603
L609:
  %t516 = add i32 0, 0
  br label %L611
L611:
  br label %L603
L603:
  %t517 = phi i32 [ %t515, %L610 ], [ %t516, %L611 ]
  store i32 %t517, ptr %minor_s12008  ; assignment
  ; [sparrow-client_wire.adb:247:13]
  ; ASSIGN Status :=
  ; apply Digit (function)
  ; apply Answer (symbol)
  %t519 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.520 = extractvalue {ptr, ptr} %t519, 0
  %a.bounds.521 = extractvalue {ptr, ptr} %t519, 1
  %a1.first.addr.522 = getelementptr inbounds i32, ptr %a.bounds.521, i32 0
  %a1.first.523 = load i32, ptr %a1.first.addr.522
  %a1.last.addr.524 = getelementptr inbounds i32, ptr %a.bounds.521, i32 1
  %a1.last.525 = load i32, ptr %a1.last.addr.524
  %t526 = load i32, ptr %position_s12009, !range !9
  %t527 = add i32 0, 9
  %t529 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t526, i32 %t527)
  %t530 = extractvalue {i32, i1} %t529, 0
  %t531 = extractvalue {i32, i1} %t529, 1
  br i1 %t531, label %L612, label %L613, !prof !0
L612:
  br label %L508  ; arithmetic overflow
L613:
  %a.last.532 = sext i32 %t530 to i64
  %t533 = sext i32 %a1.first.523 to i64
  %t534 = sext i32 %a1.last.525 to i64
  %index.offset.535 = sub i64 %a.last.532, %t533  ; index - first
  %t536 = sub i64 %t534, %t533
  %t537 = add i64 %t536, 1
  %t538 = icmp slt i64 %t537, 1
  %index.room.539 = select i1 %t538, i64 0, i64 %t537  ; the elements
  %index.outside.540 = icmp uge i64 %index.offset.535, %index.room.539
  br i1 %index.outside.540, label %L614, label %L615, !prof !0
L614:
  br label %L508  ; index check failed
L615:
  %t541 = sext i32 %t530 to i64
  %t542 = sext i32 %a1.first.523 to i64
  %elt.offset.543 = sub nsw i64 %t541, %t542  ; index - A'FIRST
  %a.elt.addr.544 = getelementptr inbounds i8, ptr %a.data.520, i64 %elt.offset.543  ; &A (I)
  %a.elt.545 = load i8, ptr %a.elt.addr.544  ; A (I)
  %t548 = zext i8 %a.elt.545 to i32
  %t549 = icmp sge i32 %t548, 0
  %t550 = icmp sle i32 %t548, 255
  %t551 = and i1 %t549, %t550
  br i1 %t551, label %L617, label %L616, !prof !1
L616:
  br label %L508  ; bound check
L617:
  %t552 = call i32 @sparrow__client_wire__digit_s3615789739(i8 %a.elt.545)
  %t553 = add i32 0, 100
  %t555 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t552, i32 %t553)
  %t556 = extractvalue {i32, i1} %t555, 0
  %t557 = extractvalue {i32, i1} %t555, 1
  br i1 %t557, label %L618, label %L619, !prof !0
L618:
  br label %L508  ; arithmetic overflow
L619:
  ; apply Digit (function)
  ; apply Answer (symbol)
  %t558 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.559 = extractvalue {ptr, ptr} %t558, 0
  %a.bounds.560 = extractvalue {ptr, ptr} %t558, 1
  %a1.first.addr.561 = getelementptr inbounds i32, ptr %a.bounds.560, i32 0
  %a1.first.562 = load i32, ptr %a1.first.addr.561
  %a1.last.addr.563 = getelementptr inbounds i32, ptr %a.bounds.560, i32 1
  %a1.last.564 = load i32, ptr %a1.last.addr.563
  %t565 = load i32, ptr %position_s12009, !range !9
  %t566 = add i32 0, 10
  %t568 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t565, i32 %t566)
  %t569 = extractvalue {i32, i1} %t568, 0
  %t570 = extractvalue {i32, i1} %t568, 1
  br i1 %t570, label %L620, label %L621, !prof !0
L620:
  br label %L508  ; arithmetic overflow
L621:
  %a.last.571 = sext i32 %t569 to i64
  %t572 = sext i32 %a1.first.562 to i64
  %t573 = sext i32 %a1.last.564 to i64
  %index.offset.574 = sub i64 %a.last.571, %t572  ; index - first
  %t575 = sub i64 %t573, %t572
  %t576 = add i64 %t575, 1
  %t577 = icmp slt i64 %t576, 1
  %index.room.578 = select i1 %t577, i64 0, i64 %t576  ; the elements
  %index.outside.579 = icmp uge i64 %index.offset.574, %index.room.578
  br i1 %index.outside.579, label %L622, label %L623, !prof !0
L622:
  br label %L508  ; index check failed
L623:
  %t580 = sext i32 %t569 to i64
  %t581 = sext i32 %a1.first.562 to i64
  %elt.offset.582 = sub nsw i64 %t580, %t581  ; index - A'FIRST
  %a.elt.addr.583 = getelementptr inbounds i8, ptr %a.data.559, i64 %elt.offset.582  ; &A (I)
  %a.elt.584 = load i8, ptr %a.elt.addr.583  ; A (I)
  %t587 = zext i8 %a.elt.584 to i32
  %t588 = icmp sge i32 %t587, 0
  %t589 = icmp sle i32 %t587, 255
  %t590 = and i1 %t588, %t589
  br i1 %t590, label %L625, label %L624, !prof !1
L624:
  br label %L508  ; bound check
L625:
  %t591 = call i32 @sparrow__client_wire__digit_s3615789739(i8 %a.elt.584)
  %t592 = add i32 0, 10
  %t594 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t591, i32 %t592)
  %t595 = extractvalue {i32, i1} %t594, 0
  %t596 = extractvalue {i32, i1} %t594, 1
  br i1 %t596, label %L626, label %L627, !prof !0
L626:
  br label %L508  ; arithmetic overflow
L627:
  %t598 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t556, i32 %t595)
  %t599 = extractvalue {i32, i1} %t598, 0
  %t600 = extractvalue {i32, i1} %t598, 1
  br i1 %t600, label %L628, label %L629, !prof !0
L628:
  br label %L508  ; arithmetic overflow
L629:
  ; apply Digit (function)
  ; apply Answer (symbol)
  %t601 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.602 = extractvalue {ptr, ptr} %t601, 0
  %a.bounds.603 = extractvalue {ptr, ptr} %t601, 1
  %a1.first.addr.604 = getelementptr inbounds i32, ptr %a.bounds.603, i32 0
  %a1.first.605 = load i32, ptr %a1.first.addr.604
  %a1.last.addr.606 = getelementptr inbounds i32, ptr %a.bounds.603, i32 1
  %a1.last.607 = load i32, ptr %a1.last.addr.606
  %t608 = load i32, ptr %position_s12009, !range !9
  %t609 = add i32 0, 11
  %t611 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t608, i32 %t609)
  %t612 = extractvalue {i32, i1} %t611, 0
  %t613 = extractvalue {i32, i1} %t611, 1
  br i1 %t613, label %L630, label %L631, !prof !0
L630:
  br label %L508  ; arithmetic overflow
L631:
  %a.last.614 = sext i32 %t612 to i64
  %t615 = sext i32 %a1.first.605 to i64
  %t616 = sext i32 %a1.last.607 to i64
  %index.offset.617 = sub i64 %a.last.614, %t615  ; index - first
  %t618 = sub i64 %t616, %t615
  %t619 = add i64 %t618, 1
  %t620 = icmp slt i64 %t619, 1
  %index.room.621 = select i1 %t620, i64 0, i64 %t619  ; the elements
  %index.outside.622 = icmp uge i64 %index.offset.617, %index.room.621
  br i1 %index.outside.622, label %L632, label %L633, !prof !0
L632:
  br label %L508  ; index check failed
L633:
  %t623 = sext i32 %t612 to i64
  %t624 = sext i32 %a1.first.605 to i64
  %elt.offset.625 = sub nsw i64 %t623, %t624  ; index - A'FIRST
  %a.elt.addr.626 = getelementptr inbounds i8, ptr %a.data.602, i64 %elt.offset.625  ; &A (I)
  %a.elt.627 = load i8, ptr %a.elt.addr.626  ; A (I)
  %t630 = zext i8 %a.elt.627 to i32
  %t631 = icmp sge i32 %t630, 0
  %t632 = icmp sle i32 %t630, 255
  %t633 = and i1 %t631, %t632
  br i1 %t633, label %L635, label %L634, !prof !1
L634:
  br label %L508  ; bound check
L635:
  %t634 = call i32 @sparrow__client_wire__digit_s3615789739(i8 %a.elt.627)
  %t636 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t599, i32 %t634)
  %t637 = extractvalue {i32, i1} %t636, 0
  %t638 = extractvalue {i32, i1} %t636, 1
  br i1 %t638, label %L636, label %L637, !prof !0
L636:
  br label %L508  ; arithmetic overflow
L637:
  %t642 = icmp sge i32 %t637, 100
  %t643 = icmp sle i32 %t637, 999
  %t644 = and i1 %t642, %t643
  br i1 %t644, label %L639, label %L638, !prof !1
L638:
  br label %L508  ; bound check
L639:
  store i32 %t637, ptr %status_s12007  ; assignment
  ; [sparrow-client_wire.adb:249:13]
  ; ASSIGN Status_Seen :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %status_seen_s12012  ; assignment
  br label %L529

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:251:10]
L531:
  %t647 = load i32, ptr %line_last_s12011, !range !8
  %t648 = load i32, ptr %position_s12009, !range !9
  %t649 = icmp slt i32 %t647, %t648
  %t650 = zext i1 %t649 to i8
  %t651 = icmp ne i8 %t650, 0
  br i1 %t651, label %L640, label %L641  ; ELSIF cond
L640:
  ; [sparrow-client_wire.adb:252:13]
  ; ASSIGN Blank_Feed :=
  %t652 = load i32, ptr %feed_s12010, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t652, ptr %blank_feed_s12013  ; assignment
  ; [sparrow-client_wire.adb:253:13]
  ; EXIT (innermost loop)
  br label %L515  ; unconditional exit
L641:
  ; -- ELSE branch
  ; [sparrow-client_wire.adb:256:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t654 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.655 = extractvalue {ptr, ptr} %t654, 0
  %a.bounds.656 = extractvalue {ptr, ptr} %t654, 1
  %a1.first.addr.657 = getelementptr inbounds i32, ptr %a.bounds.656, i32 0
  %a1.first.658 = load i32, ptr %a1.first.addr.657
  %a1.last.addr.659 = getelementptr inbounds i32, ptr %a.bounds.656, i32 1
  %a1.last.660 = load i32, ptr %a1.last.addr.659
  %t661 = load i32, ptr %position_s12009, !range !9
  %a.last.662 = sext i32 %t661 to i64
  %t663 = sext i32 %a1.first.658 to i64
  %t664 = sext i32 %a1.last.660 to i64
  %index.offset.665 = sub i64 %a.last.662, %t663  ; index - first
  %t666 = sub i64 %t664, %t663
  %t667 = add i64 %t666, 1
  %t668 = icmp slt i64 %t667, 1
  %index.room.669 = select i1 %t668, i64 0, i64 %t667  ; the elements
  %index.outside.670 = icmp uge i64 %index.offset.665, %index.room.669
  br i1 %index.outside.670, label %L643, label %L644, !prof !0
L643:
  br label %L508  ; index check failed
L644:
  %t671 = sext i32 %t661 to i64
  %t672 = sext i32 %a1.first.658 to i64
  %elt.offset.673 = sub nsw i64 %t671, %t672  ; index - A'FIRST
  %a.elt.addr.674 = getelementptr inbounds i8, ptr %a.data.655, i64 %elt.offset.673  ; &A (I)
  %a.elt.675 = load i8, ptr %a.elt.addr.674  ; A (I)
  store i1 true, ptr %t676
  %t677 = add i8 0, 32
  %t678 = icmp eq i8 %a.elt.675, %t677
  %t679 = xor i1 %t678, 1
  %t680 = load i1, ptr %t676
  %t681 = and i1 %t680, %t679
  store i1 %t681, ptr %t676
  %t682 = load i1, ptr %t676
  br i1 %t682, label %L646, label %L645  ; try the next choice while none has matched
L646:
  %t684 = icmp eq i8 %a.elt.675, 9
  %t685 = xor i1 %t684, 1
  %t686 = load i1, ptr %t676
  %t687 = and i1 %t686, %t685
  store i1 %t687, ptr %t676
  br label %L645
L645:
  %t688 = load i1, ptr %t676
  %t689 = xor i1 %t688, 1
  %t690 = zext i1 %t689 to i8
  %t691 = icmp ne i8 %t690, 0
  br label %Lorelse_check649
Lorelse_check649:
  br i1 %t691, label %Lorelse_done648, label %Lorelse_right647
Lorelse_right647:
  %t692 = load i8, ptr %header_total_s12006, !range !7
  %t695 = sext i8 %t692 to i32
  %t694 = icmp eq i32 %t695, 100
  %t696 = zext i1 %t694 to i8
  %t697 = icmp ne i8 %t696, 0
  br label %Lorelse_merge650
Lorelse_merge650:
  br label %Lorelse_done648
Lorelse_done648:
  %t698 = phi i1 [ true, %Lorelse_check649 ], [ %t697, %Lorelse_merge650 ]
  %t699 = zext i1 %t698 to i8
  %t700 = icmp ne i8 %t699, 0
  br i1 %t700, label %L651, label %L652  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L651:
  ; [sparrow-client_wire.adb:257:16]
  ; RETURN from Parse_Head
  %t701 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t702 = getelementptr i8, ptr %t701, i64 0  ; field
  store i8 2, ptr %t702
  ret ptr %t701
L652:
  br label %L642
  ; -- END IF
L642:
  ; [sparrow-client_wire.adb:259:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-client_wire.adb:260:16]
  ; VAR Colon : i32
  %t704 = load i32, ptr %position_s12009, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t704, ptr %colon_s12014
  ; [sparrow-client_wire.adb:261:16]
  ; VAR First : i32
  ; [sparrow-client_wire.adb:262:16]
  ; VAR Last : i32
  %t705 = load i32, ptr %line_last_s12011, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t705, ptr %last_s12016
  ; [sparrow-client_wire.adb:264:16]
  ; LOOP (anonymous)
  %iteration.mark.706 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L653
  ; -- loop header (L653)
L653:
  ; -- WHILE condition
  %t707 = load i32, ptr %colon_s12014, !range !9
  %t708 = load i32, ptr %line_last_s12011, !range !8
  %t709 = icmp sle i32 %t707, %t708
  %t710 = zext i1 %t709 to i8
  %t711 = icmp ne i8 %t710, 0
  br label %Landthen_check658
Landthen_check658:
  br i1 %t711, label %Landthen_right656, label %Landthen_done657
Landthen_right656:
  ; apply Answer (symbol)
  %t712 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.713 = extractvalue {ptr, ptr} %t712, 0
  %a.bounds.714 = extractvalue {ptr, ptr} %t712, 1
  %a1.first.addr.715 = getelementptr inbounds i32, ptr %a.bounds.714, i32 0
  %a1.first.716 = load i32, ptr %a1.first.addr.715
  %a1.last.addr.717 = getelementptr inbounds i32, ptr %a.bounds.714, i32 1
  %a1.last.718 = load i32, ptr %a1.last.addr.717
  %t719 = load i32, ptr %colon_s12014, !range !9
  %a.last.720 = sext i32 %t719 to i64
  %t721 = sext i32 %a1.first.716 to i64
  %t722 = sext i32 %a1.last.718 to i64
  %index.offset.723 = sub i64 %a.last.720, %t721  ; index - first
  %t724 = sub i64 %t722, %t721
  %t725 = add i64 %t724, 1
  %t726 = icmp slt i64 %t725, 1
  %index.room.727 = select i1 %t726, i64 0, i64 %t725  ; the elements
  %index.outside.728 = icmp uge i64 %index.offset.723, %index.room.727
  br i1 %index.outside.728, label %L659, label %L660, !prof !0
L659:
  br label %L508  ; index check failed
L660:
  %t729 = sext i32 %t719 to i64
  %t730 = sext i32 %a1.first.716 to i64
  %elt.offset.731 = sub nsw i64 %t729, %t730  ; index - A'FIRST
  %a.elt.addr.732 = getelementptr inbounds i8, ptr %a.data.713, i64 %elt.offset.731  ; &A (I)
  %a.elt.733 = load i8, ptr %a.elt.addr.732  ; A (I)
  %t734 = add i8 0, 58
  %t735 = icmp ne i8 %a.elt.733, %t734
  %t736 = zext i1 %t735 to i8
  %t737 = icmp ne i8 %t736, 0
  br label %Landthen_merge661
Landthen_merge661:
  br label %Landthen_done657
Landthen_done657:
  %t738 = phi i1 [ false, %Landthen_check658 ], [ %t737, %Landthen_merge661 ]
  %t739 = zext i1 %t738 to i8
  %t740 = icmp ne i8 %t739, 0
  br i1 %t740, label %L654, label %L655  ; WHILE cond -> body/exit
  ; -- loop body (L654)
L654:
  ; [sparrow-client_wire.adb:265:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Token (function)
  ; apply Answer (symbol)
  %t741 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.742 = extractvalue {ptr, ptr} %t741, 0
  %a.bounds.743 = extractvalue {ptr, ptr} %t741, 1
  %a1.first.addr.744 = getelementptr inbounds i32, ptr %a.bounds.743, i32 0
  %a1.first.745 = load i32, ptr %a1.first.addr.744
  %a1.last.addr.746 = getelementptr inbounds i32, ptr %a.bounds.743, i32 1
  %a1.last.747 = load i32, ptr %a1.last.addr.746
  %t748 = load i32, ptr %colon_s12014, !range !9
  %a.last.749 = sext i32 %t748 to i64
  %t750 = sext i32 %a1.first.745 to i64
  %t751 = sext i32 %a1.last.747 to i64
  %index.offset.752 = sub i64 %a.last.749, %t750  ; index - first
  %t753 = sub i64 %t751, %t750
  %t754 = add i64 %t753, 1
  %t755 = icmp slt i64 %t754, 1
  %index.room.756 = select i1 %t755, i64 0, i64 %t754  ; the elements
  %index.outside.757 = icmp uge i64 %index.offset.752, %index.room.756
  br i1 %index.outside.757, label %L663, label %L664, !prof !0
L663:
  br label %L508  ; index check failed
L664:
  %t758 = sext i32 %t748 to i64
  %t759 = sext i32 %a1.first.745 to i64
  %elt.offset.760 = sub nsw i64 %t758, %t759  ; index - A'FIRST
  %a.elt.addr.761 = getelementptr inbounds i8, ptr %a.data.742, i64 %elt.offset.760  ; &A (I)
  %a.elt.762 = load i8, ptr %a.elt.addr.761  ; A (I)
  %t765 = zext i8 %a.elt.762 to i32
  %t766 = icmp sge i32 %t765, 0
  %t767 = icmp sle i32 %t765, 255
  %t768 = and i1 %t766, %t767
  br i1 %t768, label %L666, label %L665, !prof !1
L665:
  br label %L508  ; bound check
L666:
  %t769 = call i8 @sparrow__client_wire__is_token_s3819386617(i8 %a.elt.762)
  %t771 = icmp ne i8 %t769, 0
  %t772 = xor i1 %t771, 1
  %t770 = zext i1 %t772 to i8
  %t773 = icmp ne i8 %t770, 0
  br i1 %t773, label %L667, label %L668  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L667:
  ; [sparrow-client_wire.adb:266:22]
  ; RETURN from Parse_Head
  %t774 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t775 = getelementptr i8, ptr %t774, i64 0  ; field
  store i8 2, ptr %t775
  ret ptr %t774
L668:
  br label %L662
  ; -- END IF
L662:
  ; [sparrow-client_wire.adb:268:19]
  ; ASSIGN Colon :=
  %t777 = load i32, ptr %colon_s12014, !range !9
  %t778 = add i32 0, 1
  %t780 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t777, i32 %t778)
  %t781 = extractvalue {i32, i1} %t780, 0
  %t782 = extractvalue {i32, i1} %t780, 1
  br i1 %t782, label %L669, label %L670, !prof !0
L669:
  br label %L508  ; arithmetic overflow
L670:
  %t786 = icmp sge i32 %t781, 1
  %t787 = icmp sle i32 %t781, 2147483647
  %t788 = and i1 %t786, %t787
  br i1 %t788, label %L672, label %L671, !prof !1
L671:
  br label %L508  ; bound check
L672:
  store i32 %t781, ptr %colon_s12014  ; assignment
  ; -- back to loop header
  br label %L653
  ; -- END LOOP (L655)
L655:
  ; [sparrow-client_wire.adb:270:16]
  ; IF statement
  ; -- evaluate condition
  %t789 = load i32, ptr %colon_s12014, !range !9
  %t790 = load i32, ptr %line_last_s12011, !range !8
  %t791 = icmp sgt i32 %t789, %t790
  %t792 = zext i1 %t791 to i8
  %t793 = icmp ne i8 %t792, 0
  br label %Lorelse_check676
Lorelse_check676:
  br i1 %t793, label %Lorelse_done675, label %Lorelse_right674
Lorelse_right674:
  %t794 = load i32, ptr %colon_s12014, !range !9
  %t795 = load i32, ptr %position_s12009, !range !9
  %t796 = icmp eq i32 %t794, %t795
  %t797 = zext i1 %t796 to i8
  %t798 = icmp ne i8 %t797, 0
  br label %Lorelse_merge677
Lorelse_merge677:
  br label %Lorelse_done675
Lorelse_done675:
  %t799 = phi i1 [ true, %Lorelse_check676 ], [ %t798, %Lorelse_merge677 ]
  %t800 = zext i1 %t799 to i8
  %t801 = icmp ne i8 %t800, 0
  br i1 %t801, label %L678, label %L679  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L678:
  ; [sparrow-client_wire.adb:271:19]
  ; RETURN from Parse_Head
  %t802 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t803 = getelementptr i8, ptr %t802, i64 0  ; field
  store i8 2, ptr %t803
  ret ptr %t802
L679:
  br label %L673
  ; -- END IF
L673:
  ; [sparrow-client_wire.adb:273:16]
  ; ASSIGN First :=
  %t805 = load i32, ptr %colon_s12014, !range !9
  %t806 = add i32 0, 1
  %t808 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t805, i32 %t806)
  %t809 = extractvalue {i32, i1} %t808, 0
  %t810 = extractvalue {i32, i1} %t808, 1
  br i1 %t810, label %L680, label %L681, !prof !0
L680:
  br label %L508  ; arithmetic overflow
L681:
  %t814 = icmp sge i32 %t809, 1
  %t815 = icmp sle i32 %t809, 2147483647
  %t816 = and i1 %t814, %t815
  br i1 %t816, label %L683, label %L682, !prof !1
L682:
  br label %L508  ; bound check
L683:
  store i32 %t809, ptr %first_s12015  ; assignment
  ; [sparrow-client_wire.adb:274:16]
  ; LOOP (anonymous)
  %iteration.mark.817 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L684
  ; -- loop header (L684)
L684:
  ; -- WHILE condition
  %t818 = load i32, ptr %first_s12015, !range !9
  %t819 = load i32, ptr %last_s12016, !range !8
  %t820 = icmp sle i32 %t818, %t819
  %t821 = zext i1 %t820 to i8
  %t822 = icmp ne i8 %t821, 0
  br label %Landthen_check689
Landthen_check689:
  br i1 %t822, label %Landthen_right687, label %Landthen_done688
Landthen_right687:
  ; apply Answer (symbol)
  %t823 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.824 = extractvalue {ptr, ptr} %t823, 0
  %a.bounds.825 = extractvalue {ptr, ptr} %t823, 1
  %a1.first.addr.826 = getelementptr inbounds i32, ptr %a.bounds.825, i32 0
  %a1.first.827 = load i32, ptr %a1.first.addr.826
  %a1.last.addr.828 = getelementptr inbounds i32, ptr %a.bounds.825, i32 1
  %a1.last.829 = load i32, ptr %a1.last.addr.828
  %t830 = load i32, ptr %first_s12015, !range !9
  %a.last.831 = sext i32 %t830 to i64
  %t832 = sext i32 %a1.first.827 to i64
  %t833 = sext i32 %a1.last.829 to i64
  %index.offset.834 = sub i64 %a.last.831, %t832  ; index - first
  %t835 = sub i64 %t833, %t832
  %t836 = add i64 %t835, 1
  %t837 = icmp slt i64 %t836, 1
  %index.room.838 = select i1 %t837, i64 0, i64 %t836  ; the elements
  %index.outside.839 = icmp uge i64 %index.offset.834, %index.room.838
  br i1 %index.outside.839, label %L690, label %L691, !prof !0
L690:
  br label %L508  ; index check failed
L691:
  %t840 = sext i32 %t830 to i64
  %t841 = sext i32 %a1.first.827 to i64
  %elt.offset.842 = sub nsw i64 %t840, %t841  ; index - A'FIRST
  %a.elt.addr.843 = getelementptr inbounds i8, ptr %a.data.824, i64 %elt.offset.842  ; &A (I)
  %a.elt.844 = load i8, ptr %a.elt.addr.843  ; A (I)
  store i1 true, ptr %t845
  %t846 = add i8 0, 32
  %t847 = icmp eq i8 %a.elt.844, %t846
  %t848 = xor i1 %t847, 1
  %t849 = load i1, ptr %t845
  %t850 = and i1 %t849, %t848
  store i1 %t850, ptr %t845
  %t851 = load i1, ptr %t845
  br i1 %t851, label %L693, label %L692  ; try the next choice while none has matched
L693:
  %t853 = icmp eq i8 %a.elt.844, 9
  %t854 = xor i1 %t853, 1
  %t855 = load i1, ptr %t845
  %t856 = and i1 %t855, %t854
  store i1 %t856, ptr %t845
  br label %L692
L692:
  %t857 = load i1, ptr %t845
  %t858 = xor i1 %t857, 1
  %t859 = zext i1 %t858 to i8
  %t860 = icmp ne i8 %t859, 0
  br label %Landthen_merge694
Landthen_merge694:
  br label %Landthen_done688
Landthen_done688:
  %t861 = phi i1 [ false, %Landthen_check689 ], [ %t860, %Landthen_merge694 ]
  %t862 = zext i1 %t861 to i8
  %t863 = icmp ne i8 %t862, 0
  br i1 %t863, label %L685, label %L686  ; WHILE cond -> body/exit
  ; -- loop body (L685)
L685:
  ; [sparrow-client_wire.adb:275:19]
  ; ASSIGN First :=
  %t864 = load i32, ptr %first_s12015, !range !9
  %t865 = add i32 0, 1
  %t867 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t864, i32 %t865)
  %t868 = extractvalue {i32, i1} %t867, 0
  %t869 = extractvalue {i32, i1} %t867, 1
  br i1 %t869, label %L695, label %L696, !prof !0
L695:
  br label %L508  ; arithmetic overflow
L696:
  %t873 = icmp sge i32 %t868, 1
  %t874 = icmp sle i32 %t868, 2147483647
  %t875 = and i1 %t873, %t874
  br i1 %t875, label %L698, label %L697, !prof !1
L697:
  br label %L508  ; bound check
L698:
  store i32 %t868, ptr %first_s12015  ; assignment
  ; -- back to loop header
  br label %L684
  ; -- END LOOP (L686)
L686:
  ; [sparrow-client_wire.adb:277:16]
  ; LOOP (anonymous)
  %iteration.mark.876 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L699
  ; -- loop header (L699)
L699:
  ; -- WHILE condition
  %t877 = load i32, ptr %last_s12016, !range !8
  %t878 = load i32, ptr %first_s12015, !range !9
  %t879 = icmp sge i32 %t877, %t878
  %t880 = zext i1 %t879 to i8
  %t881 = icmp ne i8 %t880, 0
  br label %Landthen_check704
Landthen_check704:
  br i1 %t881, label %Landthen_right702, label %Landthen_done703
Landthen_right702:
  ; apply Answer (symbol)
  %t882 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.883 = extractvalue {ptr, ptr} %t882, 0
  %a.bounds.884 = extractvalue {ptr, ptr} %t882, 1
  %a1.first.addr.885 = getelementptr inbounds i32, ptr %a.bounds.884, i32 0
  %a1.first.886 = load i32, ptr %a1.first.addr.885
  %a1.last.addr.887 = getelementptr inbounds i32, ptr %a.bounds.884, i32 1
  %a1.last.888 = load i32, ptr %a1.last.addr.887
  %t889 = load i32, ptr %last_s12016, !range !8
  %a.last.890 = sext i32 %t889 to i64
  %t891 = sext i32 %a1.first.886 to i64
  %t892 = sext i32 %a1.last.888 to i64
  %index.offset.893 = sub i64 %a.last.890, %t891  ; index - first
  %t894 = sub i64 %t892, %t891
  %t895 = add i64 %t894, 1
  %t896 = icmp slt i64 %t895, 1
  %index.room.897 = select i1 %t896, i64 0, i64 %t895  ; the elements
  %index.outside.898 = icmp uge i64 %index.offset.893, %index.room.897
  br i1 %index.outside.898, label %L705, label %L706, !prof !0
L705:
  br label %L508  ; index check failed
L706:
  %t899 = sext i32 %t889 to i64
  %t900 = sext i32 %a1.first.886 to i64
  %elt.offset.901 = sub nsw i64 %t899, %t900  ; index - A'FIRST
  %a.elt.addr.902 = getelementptr inbounds i8, ptr %a.data.883, i64 %elt.offset.901  ; &A (I)
  %a.elt.903 = load i8, ptr %a.elt.addr.902  ; A (I)
  store i1 true, ptr %t904
  %t905 = add i8 0, 32
  %t906 = icmp eq i8 %a.elt.903, %t905
  %t907 = xor i1 %t906, 1
  %t908 = load i1, ptr %t904
  %t909 = and i1 %t908, %t907
  store i1 %t909, ptr %t904
  %t910 = load i1, ptr %t904
  br i1 %t910, label %L708, label %L707  ; try the next choice while none has matched
L708:
  %t912 = icmp eq i8 %a.elt.903, 9
  %t913 = xor i1 %t912, 1
  %t914 = load i1, ptr %t904
  %t915 = and i1 %t914, %t913
  store i1 %t915, ptr %t904
  br label %L707
L707:
  %t916 = load i1, ptr %t904
  %t917 = xor i1 %t916, 1
  %t918 = zext i1 %t917 to i8
  %t919 = icmp ne i8 %t918, 0
  br label %Landthen_merge709
Landthen_merge709:
  br label %Landthen_done703
Landthen_done703:
  %t920 = phi i1 [ false, %Landthen_check704 ], [ %t919, %Landthen_merge709 ]
  %t921 = zext i1 %t920 to i8
  %t922 = icmp ne i8 %t921, 0
  br i1 %t922, label %L700, label %L701  ; WHILE cond -> body/exit
  ; -- loop body (L700)
L700:
  ; [sparrow-client_wire.adb:278:19]
  ; ASSIGN Last :=
  %t923 = load i32, ptr %last_s12016, !range !8
  %t924 = add i32 0, 1
  %t926 = sub nsw i32 %t923, %t924  ; wrapping here is erroneous or impossible
  %t930 = icmp sge i32 %t926, 0
  %t931 = icmp sle i32 %t926, 2147483647
  %t932 = and i1 %t930, %t931
  br i1 %t932, label %L711, label %L710, !prof !1
L710:
  br label %L508  ; bound check
L711:
  store i32 %t926, ptr %last_s12016  ; assignment
  ; -- back to loop header
  br label %L699
  ; -- END LOOP (L701)
L701:
  ; [sparrow-client_wire.adb:280:16]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t933 = load i32, ptr %first_s12015, !range !9
  %t934 = load i32, ptr %last_s12016, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t933, %t934
  br i1 %Index.range.null, label %L715, label %L712, !prof !5  ; -> loop.exit / loop.init
L712:
  store i32 %t933, ptr %index_s12017
  %iteration.mark.936 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L713
L713:
  %t937 = load i32, ptr %index_s12017
  ; [sparrow-client_wire.adb:281:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Answer (symbol)
  %t938 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.939 = extractvalue {ptr, ptr} %t938, 0
  %a.bounds.940 = extractvalue {ptr, ptr} %t938, 1
  %a1.first.addr.941 = getelementptr inbounds i32, ptr %a.bounds.940, i32 0
  %a1.first.942 = load i32, ptr %a1.first.addr.941
  %a1.last.addr.943 = getelementptr inbounds i32, ptr %a.bounds.940, i32 1
  %a1.last.944 = load i32, ptr %a1.last.addr.943
  %t945 = load i32, ptr %index_s12017, !range !9
  %a.last.946 = sext i32 %t945 to i64
  %t947 = sext i32 %a1.first.942 to i64
  %t948 = sext i32 %a1.last.944 to i64
  %index.offset.949 = sub i64 %a.last.946, %t947  ; index - first
  %t950 = sub i64 %t948, %t947
  %t951 = add i64 %t950, 1
  %t952 = icmp slt i64 %t951, 1
  %index.room.953 = select i1 %t952, i64 0, i64 %t951  ; the elements
  %index.outside.954 = icmp uge i64 %index.offset.949, %index.room.953
  br i1 %index.outside.954, label %L717, label %L718, !prof !0
L717:
  br label %L508  ; index check failed
L718:
  %t955 = sext i32 %t945 to i64
  %t956 = sext i32 %a1.first.942 to i64
  %elt.offset.957 = sub nsw i64 %t955, %t956  ; index - A'FIRST
  %a.elt.addr.958 = getelementptr inbounds i8, ptr %a.data.939, i64 %elt.offset.957  ; &A (I)
  %a.elt.959 = load i8, ptr %a.elt.addr.958  ; A (I)
  %t960 = add i8 0, 32
  %t961 = icmp ult i8 %a.elt.959, %t960
  %t962 = zext i1 %t961 to i8
  %t963 = icmp ne i8 %t962, 0
  br label %Landthen_check721
Landthen_check721:
  br i1 %t963, label %Landthen_right719, label %Landthen_done720
Landthen_right719:
  ; apply Answer (symbol)
  %t964 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.965 = extractvalue {ptr, ptr} %t964, 0
  %a.bounds.966 = extractvalue {ptr, ptr} %t964, 1
  %a1.first.addr.967 = getelementptr inbounds i32, ptr %a.bounds.966, i32 0
  %a1.first.968 = load i32, ptr %a1.first.addr.967
  %a1.last.addr.969 = getelementptr inbounds i32, ptr %a.bounds.966, i32 1
  %a1.last.970 = load i32, ptr %a1.last.addr.969
  %t971 = load i32, ptr %index_s12017, !range !9
  %a.last.972 = sext i32 %t971 to i64
  %t973 = sext i32 %a1.first.968 to i64
  %t974 = sext i32 %a1.last.970 to i64
  %index.offset.975 = sub i64 %a.last.972, %t973  ; index - first
  %t976 = sub i64 %t974, %t973
  %t977 = add i64 %t976, 1
  %t978 = icmp slt i64 %t977, 1
  %index.room.979 = select i1 %t978, i64 0, i64 %t977  ; the elements
  %index.outside.980 = icmp uge i64 %index.offset.975, %index.room.979
  br i1 %index.outside.980, label %L722, label %L723, !prof !0
L722:
  br label %L508  ; index check failed
L723:
  %t981 = sext i32 %t971 to i64
  %t982 = sext i32 %a1.first.968 to i64
  %elt.offset.983 = sub nsw i64 %t981, %t982  ; index - A'FIRST
  %a.elt.addr.984 = getelementptr inbounds i8, ptr %a.data.965, i64 %elt.offset.983  ; &A (I)
  %a.elt.985 = load i8, ptr %a.elt.addr.984  ; A (I)
  %t987 = icmp ne i8 %a.elt.985, 9
  %t988 = zext i1 %t987 to i8
  %t989 = icmp ne i8 %t988, 0
  br label %Landthen_merge724
Landthen_merge724:
  br label %Landthen_done720
Landthen_done720:
  %t990 = phi i1 [ false, %Landthen_check721 ], [ %t989, %Landthen_merge724 ]
  %t991 = zext i1 %t990 to i8
  %t992 = icmp ne i8 %t991, 0
  br label %Lorelse_check727
Lorelse_check727:
  br i1 %t992, label %Lorelse_done726, label %Lorelse_right725
Lorelse_right725:
  ; apply Answer (symbol)
  %t993 = load {ptr, ptr}, ptr %answer_s12001
  %a.data.994 = extractvalue {ptr, ptr} %t993, 0
  %a.bounds.995 = extractvalue {ptr, ptr} %t993, 1
  %a1.first.addr.996 = getelementptr inbounds i32, ptr %a.bounds.995, i32 0
  %a1.first.997 = load i32, ptr %a1.first.addr.996
  %a1.last.addr.998 = getelementptr inbounds i32, ptr %a.bounds.995, i32 1
  %a1.last.999 = load i32, ptr %a1.last.addr.998
  %t1000 = load i32, ptr %index_s12017, !range !9
  %a.last.1001 = sext i32 %t1000 to i64
  %t1002 = sext i32 %a1.first.997 to i64
  %t1003 = sext i32 %a1.last.999 to i64
  %index.offset.1004 = sub i64 %a.last.1001, %t1002  ; index - first
  %t1005 = sub i64 %t1003, %t1002
  %t1006 = add i64 %t1005, 1
  %t1007 = icmp slt i64 %t1006, 1
  %index.room.1008 = select i1 %t1007, i64 0, i64 %t1006  ; the elements
  %index.outside.1009 = icmp uge i64 %index.offset.1004, %index.room.1008
  br i1 %index.outside.1009, label %L728, label %L729, !prof !0
L728:
  br label %L508  ; index check failed
L729:
  %t1010 = sext i32 %t1000 to i64
  %t1011 = sext i32 %a1.first.997 to i64
  %elt.offset.1012 = sub nsw i64 %t1010, %t1011  ; index - A'FIRST
  %a.elt.addr.1013 = getelementptr inbounds i8, ptr %a.data.994, i64 %elt.offset.1012  ; &A (I)
  %a.elt.1014 = load i8, ptr %a.elt.addr.1013  ; A (I)
  %t1016 = add i32 0, 127
  %t1017 = icmp slt i32 %t1016, 0
  br i1 %t1017, label %L732, label %L730, !prof !0
L730:
  %t1018 = icmp sgt i32 %t1016, 255
  br i1 %t1018, label %L732, label %L731, !prof !0
L732:
  br label %L508  ; 'VAL
L731:
  %t1019 = trunc i32 %t1016 to i8
  %t1020 = icmp eq i8 %a.elt.1014, %t1019
  %t1021 = zext i1 %t1020 to i8
  %t1022 = icmp ne i8 %t1021, 0
  br label %Lorelse_merge733
Lorelse_merge733:
  br label %Lorelse_done726
Lorelse_done726:
  %t1023 = phi i1 [ true, %Lorelse_check727 ], [ %t1022, %Lorelse_merge733 ]
  %t1024 = zext i1 %t1023 to i8
  %t1025 = icmp ne i8 %t1024, 0
  br i1 %t1025, label %L734, label %L735  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L734:
  ; [sparrow-client_wire.adb:284:22]
  ; RETURN from Parse_Head
  %t1026 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t1027 = getelementptr i8, ptr %t1026, i64 0  ; field
  store i8 2, ptr %t1027
  ret ptr %t1026
L735:
  br label %L716
  ; -- END IF
L716:
  br label %L714
L714:
  %Index.at.last = icmp eq i32 %t937, %t934
  br i1 %Index.at.last, label %L715, label %L736  ; -> loop.exit / loop.inc
L736:
  %t1030 = add nsw i32 %t937, 1
  store i32 %t1030, ptr %index_s12017
  br label %L713
L715:
  ; [sparrow-client_wire.adb:287:16]
  ; ASSIGN Header_Total :=
  %t1031 = load i8, ptr %header_total_s12006, !range !7
  %t1032 = add i32 0, 1
  %t1034 = sext i8 %t1031 to i32
  %t1035 = add nsw i32 %t1034, %t1032  ; wrapping here is erroneous or impossible
  %t1039 = icmp sge i32 %t1035, 0
  %t1040 = icmp sle i32 %t1035, 100
  %t1041 = and i1 %t1039, %t1040
  br i1 %t1041, label %L738, label %L737, !prof !1
L737:
  br label %L508  ; bound check
L738:
  %t1042 = trunc i32 %t1035 to i8
  store i8 %t1042, ptr %header_total_s12006  ; assignment
  ; [sparrow-client_wire.adb:288:16]
  ; ASSIGN indexed/slice :=
  %t1044 = load i8, ptr %header_total_s12006, !range !7
  %t1045 = sext i8 %t1044 to i32
  %index.below.first = icmp slt i32 %t1045, 1
  %index.above.last = icmp sgt i32 %t1045, 100
  %t1048 = or i1 %index.below.first, %index.above.last
  br i1 %t1048, label %L739, label %L740, !prof !0
L739:
  br label %L508  ; index check failed
L740:
  %t1049 = zext i32 %t1045 to i64
  %elt.offset.1050 = sub nsw i64 %t1049, 1  ; index - A'FIRST
  %a.elt.addr.1051 = getelementptr inbounds [16 x i8], ptr %headers_s12005, i64 %elt.offset.1050  ; &A (I) (composite component)
  %t1053 = getelementptr i8, ptr %t1052, i64 0  ; field
  %t1054 = getelementptr i8, ptr %t1053, i64 0  ; field
  %t1055 = load i32, ptr %position_s12009, !range !9
  store i32 %t1055, ptr %t1054
  %t1056 = getelementptr i8, ptr %t1053, i64 4  ; field
  %t1057 = load i32, ptr %colon_s12014, !range !9
  %t1058 = add i32 0, 1
  %t1060 = sub nsw i32 %t1057, %t1058  ; wrapping here is erroneous or impossible
  store i32 %t1060, ptr %t1056
  %t1061 = getelementptr i8, ptr %t1052, i64 8  ; field
  ; [sparrow-client_wire.adb:290:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t1062 = load i32, ptr %last_s12016, !range !8
  %t1063 = load i32, ptr %first_s12015, !range !9
  %t1064 = icmp sge i32 %t1062, %t1063
  %t1065 = zext i1 %t1064 to i8
  %t1066 = icmp ne i8 %t1065, 0
  br i1 %t1066, label %L742, label %L743  ; IF expression condition
L742:
  %t1067 = getelementptr i8, ptr %t1061, i64 0  ; field
  %t1068 = load i32, ptr %first_s12015, !range !9
  store i32 %t1068, ptr %t1067
  %t1069 = getelementptr i8, ptr %t1061, i64 4  ; field
  %t1070 = load i32, ptr %last_s12016, !range !8
  store i32 %t1070, ptr %t1069
  br label %L744
L744:
  br label %L741
L743:
  call void @llvm.memmove.p0.p0.i64(ptr %t1061, ptr @sparrow__encoding__empty, i64 8, i1 false)
  br label %L745
L745:
  br label %L741
L741:
  %t1073 = phi ptr [ %t1061, %L744 ], [ %t1061, %L745 ]
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.1051, ptr %t1052, i64 16, i1 false)
  br label %L529
  ; -- END IF
L529:
  ; [sparrow-client_wire.adb:294:10]
  ; IF statement
  ; -- evaluate condition
  %t1075 = load i32, ptr %feed_s12010, !range !9
  %t1076 = load i32, ptr %last_feed_s12004, !range !8
  %t1077 = icmp eq i32 %t1075, %t1076
  %t1078 = zext i1 %t1077 to i8
  %t1079 = icmp ne i8 %t1078, 0
  br i1 %t1079, label %L747, label %L748  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L747:
  ; [sparrow-client_wire.adb:295:13]
  ; RETURN from Parse_Head
  %t1080 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t1081 = getelementptr i8, ptr %t1080, i64 0  ; field
  store i8 2, ptr %t1081
  ret ptr %t1080
L748:
  br label %L746
  ; -- END IF
L746:
  ; [sparrow-client_wire.adb:297:10]
  ; ASSIGN Position :=
  %t1083 = load i32, ptr %feed_s12010, !range !9
  %t1084 = add i32 0, 1
  %t1086 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1083, i32 %t1084)
  %t1087 = extractvalue {i32, i1} %t1086, 0
  %t1088 = extractvalue {i32, i1} %t1086, 1
  br i1 %t1088, label %L749, label %L750, !prof !0
L749:
  br label %L508  ; arithmetic overflow
L750:
  %t1092 = icmp sge i32 %t1087, 1
  %t1093 = icmp sle i32 %t1087, 2147483647
  %t1094 = and i1 %t1092, %t1093
  br i1 %t1094, label %L752, label %L751, !prof !1
L751:
  br label %L508  ; bound check
L752:
  store i32 %t1087, ptr %position_s12009  ; assignment
  ; -- back to loop header
  br label %L513
  ; -- END LOOP (L515)
L515:
  ; [sparrow-client_wire.adb:300:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client_wire.adb:301:10]
  ; VAR Framing : i8
  ; bound check omitted: the operands confine the value to Body_Framing
  store i8 3, ptr %framing_s12018
  ; [sparrow-client_wire.adb:302:10]
  ; VAR Body_Length : i64
  %t1098 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t1099 = sext i32 %t1098 to i64
  store i64 %t1099, ptr %body_length_s12019
  ; [sparrow-client_wire.adb:303:10]
  ; VAR Has_Length : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_length_s12020
  ; [sparrow-client_wire.adb:304:10]
  ; VAR Coding : ptr
  call void @llvm.memmove.p0.p0.i64(ptr %coding_s12021, ptr @sparrow__encoding__empty, i64 8, i1 false)
  ; [sparrow-client_wire.adb:305:10]
  ; VAR Has_Coding : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_coding_s12022
  ; [sparrow-client_wire.adb:306:10]
  ; VAR Value : i64
  ; [sparrow-client_wire.adb:307:10]
  ; VAR Valid : i8
  ; [sparrow-client_wire.adb:309:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t1105 = add i32 0, 1
  %t1106 = load i8, ptr %header_total_s12006, !range !7
  %t1107 = sext i8 %t1106 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.1108 = trunc i32 %t1105 to i8
  %t1109 = trunc i32 %t1107 to i8
  %t1110 = icmp sgt i32 %t1105, %t1107
  br i1 %t1110, label %L756, label %L753, !prof !5  ; -> loop.exit / loop.init
L753:
  store i8 %Index.range.null.1108, ptr %index_s12025
  %iteration.mark.1111 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L754
L754:
  %t1112 = load i8, ptr %index_s12025
  %ss.mark.entry.1114 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1114, ptr %ss.mark.1113
  ; [sparrow-client_wire.adb:310:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.1116 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.1116, ptr %ss.mark.1115
  ; [sparrow-client_wire.adb:311:16]
  ; CONST Name : {ptr, ptr}
  ; apply Slice (function)
  %t1117 = load {ptr, ptr}, ptr %answer_s12001
  %t1119 = load i8, ptr %index_s12025, !range !7
  %t1120 = sext i8 %t1119 to i32
  %index.below.first.1121 = icmp slt i32 %t1120, 1
  %index.above.last.1122 = icmp sgt i32 %t1120, 100
  %t1123 = or i1 %index.below.first.1121, %index.above.last.1122
  br i1 %t1123, label %L757, label %L758, !prof !0
L757:
  br label %L508  ; index check failed
L758:
  %t1124 = zext i32 %t1120 to i64
  %elt.offset.1125 = sub nsw i64 %t1124, 1  ; index - A'FIRST
  %a.elt.addr.1126 = getelementptr inbounds [16 x i8], ptr %headers_s12005, i64 %elt.offset.1125  ; &A (I) (composite component)
  %t1127 = getelementptr i8, ptr %a.elt.addr.1126, i64 0  ; field
  %t1128 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t1117, ptr %t1127)
  store {ptr, ptr} %t1128, ptr %name_s12026  ; the object IS the result
  ; [sparrow-client_wire.adb:313:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Text (function)
  %t1129 = load {ptr, ptr}, ptr %name_s12026
  %t1130 = getelementptr [17 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.1131 = insertvalue {ptr, ptr} undef, ptr %t1130, 0
  %fat.1132 = insertvalue {ptr, ptr} %fat.data.1131, ptr @.bnd5, 1
  %t1133 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %t1129, {ptr, ptr} %fat.1132)
  %t1134 = icmp ne i8 %t1133, 0
  br i1 %t1134, label %L760, label %L761  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L760:
  ; [sparrow-client_wire.adb:314:19]
  ; ASSIGN Has_Coding :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_coding_s12022  ; assignment
  ; [sparrow-client_wire.adb:315:19]
  ; ASSIGN Coding :=
  %t1139 = load i8, ptr %index_s12025, !range !7
  %t1140 = sext i8 %t1139 to i32
  %index.below.first.1141 = icmp slt i32 %t1140, 1
  %index.above.last.1142 = icmp sgt i32 %t1140, 100
  %t1143 = or i1 %index.below.first.1141, %index.above.last.1142
  br i1 %t1143, label %L762, label %L763, !prof !0
L762:
  br label %L508  ; index check failed
L763:
  %t1144 = zext i32 %t1140 to i64
  %elt.offset.1145 = sub nsw i64 %t1144, 1  ; index - A'FIRST
  %a.elt.addr.1146 = getelementptr inbounds [16 x i8], ptr %headers_s12005, i64 %elt.offset.1145  ; &A (I) (composite component)
  %t1147 = getelementptr i8, ptr %a.elt.addr.1146, i64 8  ; field
  call void @llvm.memmove.p0.p0.i64(ptr %coding_s12021, ptr %t1147, i64 8, i1 false)
  br label %L759

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:316:16]
L761:
  ; apply Same_Text (function)
  %t1149 = load {ptr, ptr}, ptr %name_s12026
  %t1150 = getelementptr [14 x i8], ptr @.str6, i64 0, i64 0
  %fat.data.1151 = insertvalue {ptr, ptr} undef, ptr %t1150, 0
  %fat.1152 = insertvalue {ptr, ptr} %fat.data.1151, ptr @.bnd6, 1
  %t1153 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %t1149, {ptr, ptr} %fat.1152)
  %t1154 = icmp ne i8 %t1153, 0
  br i1 %t1154, label %L764, label %L765  ; ELSIF cond
L764:
  ; [sparrow-client_wire.adb:317:19]
  ; CALL Parse_Length
  ; apply Parse_Length (procedure)
  %t1155 = load {ptr, ptr}, ptr %answer_s12001
  %t1157 = load i8, ptr %index_s12025, !range !7
  %t1158 = sext i8 %t1157 to i32
  %index.below.first.1159 = icmp slt i32 %t1158, 1
  %index.above.last.1160 = icmp sgt i32 %t1158, 100
  %t1161 = or i1 %index.below.first.1159, %index.above.last.1160
  br i1 %t1161, label %L766, label %L767, !prof !0
L766:
  br label %L508  ; index check failed
L767:
  %t1162 = zext i32 %t1158 to i64
  %elt.offset.1163 = sub nsw i64 %t1162, 1  ; index - A'FIRST
  %a.elt.addr.1164 = getelementptr inbounds [16 x i8], ptr %headers_s12005, i64 %elt.offset.1163  ; &A (I) (composite component)
  %t1165 = getelementptr i8, ptr %a.elt.addr.1164, i64 8  ; field
  %t1168 = load i64, ptr %value_s12023
  store i64 %t1168, ptr %t1167  ; copy-in
  %t1171 = load i8, ptr %valid_s12024
  store i8 %t1171, ptr %t1170  ; copy-in
  call void @sparrow__client_wire__parse_length_s3268550621({ptr, ptr} %t1155, ptr %t1165, ptr %t1167, ptr %t1170)
  %t1172 = load i64, ptr %t1167  ; copy-out
  %t1175 = sext i32 0 to i64
  %t1176 = icmp sge i64 %t1172, %t1175
  %t1177 = icmp sle i64 %t1172, 4611686018427387904
  %t1178 = and i1 %t1176, %t1177
  br i1 %t1178, label %L769, label %L768, !prof !1
L768:
  br label %L508  ; bound check
L769:
  store i64 %t1172, ptr %value_s12023  ; OUT param copy-back
  %t1179 = load i8, ptr %t1170  ; copy-out
  %t1182 = sext i8 %t1179 to i32
  %t1183 = icmp sge i32 %t1182, 0
  %t1184 = icmp sle i32 %t1182, 1
  %t1185 = and i1 %t1183, %t1184
  br i1 %t1185, label %L771, label %L770, !prof !1
L770:
  br label %L508  ; bound check
L771:
  store i8 %t1179, ptr %valid_s12024  ; OUT param copy-back
  ; [sparrow-client_wire.adb:318:19]
  ; IF statement
  ; -- evaluate condition
  %t1186 = load i8, ptr %valid_s12024
  %t1188 = icmp ne i8 %t1186, 0
  %t1189 = xor i1 %t1188, 1
  %t1187 = zext i1 %t1189 to i8
  %t1190 = icmp ne i8 %t1187, 0
  br label %Lorelse_check775
Lorelse_check775:
  br i1 %t1190, label %Lorelse_done774, label %Lorelse_right773
Lorelse_right773:
  %t1191 = load i8, ptr %has_length_s12020, !range !10
  %t1192 = icmp ne i8 %t1191, 0
  br label %Landthen_check778
Landthen_check778:
  br i1 %t1192, label %Landthen_right776, label %Landthen_done777
Landthen_right776:
  %t1193 = load i64, ptr %value_s12023
  %t1194 = load i64, ptr %body_length_s12019, !range !12
  %t1195 = icmp ne i64 %t1193, %t1194
  %t1196 = zext i1 %t1195 to i8
  %t1197 = icmp ne i8 %t1196, 0
  br label %Landthen_merge779
Landthen_merge779:
  br label %Landthen_done777
Landthen_done777:
  %t1198 = phi i1 [ false, %Landthen_check778 ], [ %t1197, %Landthen_merge779 ]
  %t1199 = zext i1 %t1198 to i8
  %t1200 = icmp ne i8 %t1199, 0
  br label %Lorelse_merge780
Lorelse_merge780:
  br label %Lorelse_done774
Lorelse_done774:
  %t1201 = phi i1 [ true, %Lorelse_check775 ], [ %t1200, %Lorelse_merge780 ]
  %t1202 = zext i1 %t1201 to i8
  %t1203 = icmp ne i8 %t1202, 0
  br i1 %t1203, label %L781, label %L782  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L781:
  ; [sparrow-client_wire.adb:319:22]
  ; RETURN from Parse_Head
  %t1204 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t1205 = getelementptr i8, ptr %t1204, i64 0  ; field
  store i8 2, ptr %t1205
  ret ptr %t1204
L782:
  br label %L772
  ; -- END IF
L772:
  ; [sparrow-client_wire.adb:321:19]
  ; ASSIGN Has_Length :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_length_s12020  ; assignment
  ; [sparrow-client_wire.adb:322:19]
  ; ASSIGN Body_Length :=
  %t1209 = load i64, ptr %value_s12023
  ; bound check omitted: the operands confine the value to Long
  store i64 %t1209, ptr %body_length_s12019  ; assignment
  br label %L759
L765:
  br label %L759
  ; -- END IF
L759:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.1115
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.1212 = load { ptr, i64, i64 }, ptr %ss.mark.1113
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.1212)  ; secondary stack master left
  br label %L755
L755:
  %Index.at.last.1213 = icmp eq i8 %t1112, %t1109
  br i1 %Index.at.last.1213, label %L756, label %L783  ; -> loop.exit / loop.inc
L783:
  %t1214 = add nsw i8 %t1112, 1
  store i8 %t1214, ptr %index_s12025
  br label %L754
L756:
  ; [sparrow-client_wire.adb:327:10]
  ; IF statement
  ; -- evaluate condition
  %t1215 = load i8, ptr %asked_head_s12002, !range !10
  %t1216 = icmp ne i8 %t1215, 0
  br label %Lorelse_check787
Lorelse_check787:
  br i1 %t1216, label %Lorelse_done786, label %Lorelse_right785
Lorelse_right785:
  %t1217 = load i32, ptr %status_s12007, !range !13
  %t1218 = add i32 0, 200
  %t1219 = icmp slt i32 %t1217, %t1218
  %t1220 = zext i1 %t1219 to i8
  %t1221 = icmp ne i8 %t1220, 0
  br label %Lorelse_merge788
Lorelse_merge788:
  br label %Lorelse_done786
Lorelse_done786:
  %t1222 = phi i1 [ true, %Lorelse_check787 ], [ %t1221, %Lorelse_merge788 ]
  %t1223 = zext i1 %t1222 to i8
  %t1224 = icmp ne i8 %t1223, 0
  br label %Lorelse_check791
Lorelse_check791:
  br i1 %t1224, label %Lorelse_done790, label %Lorelse_right789
Lorelse_right789:
  %t1225 = load i32, ptr %status_s12007, !range !13
  store i1 true, ptr %t1226
  %t1227 = add i32 0, 204
  %t1228 = icmp eq i32 %t1225, %t1227
  %t1229 = xor i1 %t1228, 1
  %t1230 = load i1, ptr %t1226
  %t1231 = and i1 %t1230, %t1229
  store i1 %t1231, ptr %t1226
  %t1232 = load i1, ptr %t1226
  br i1 %t1232, label %L793, label %L792  ; try the next choice while none has matched
L793:
  %t1233 = add i32 0, 304
  %t1234 = icmp eq i32 %t1225, %t1233
  %t1235 = xor i1 %t1234, 1
  %t1236 = load i1, ptr %t1226
  %t1237 = and i1 %t1236, %t1235
  store i1 %t1237, ptr %t1226
  br label %L792
L792:
  %t1238 = load i1, ptr %t1226
  %t1239 = xor i1 %t1238, 1
  %t1240 = zext i1 %t1239 to i8
  %t1241 = icmp ne i8 %t1240, 0
  br label %Lorelse_merge794
Lorelse_merge794:
  br label %Lorelse_done790
Lorelse_done790:
  %t1242 = phi i1 [ true, %Lorelse_check791 ], [ %t1241, %Lorelse_merge794 ]
  %t1243 = zext i1 %t1242 to i8
  %t1244 = icmp ne i8 %t1243, 0
  br i1 %t1244, label %L795, label %L796  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L795:
  ; [sparrow-client_wire.adb:328:13]
  ; ASSIGN Framing :=
  ; bound check omitted: the operands confine the value to Body_Framing
  store i8 0, ptr %framing_s12018  ; assignment
  ; [sparrow-client_wire.adb:329:13]
  ; ASSIGN Body_Length :=
  %t1247 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t1249 = sext i32 %t1247 to i64
  store i64 %t1249, ptr %body_length_s12019  ; assignment
  br label %L784

  ; -- ELSIF #1
  ; [sparrow-client_wire.adb:330:10]
L796:
  %t1250 = load i8, ptr %has_coding_s12022, !range !10
  %t1251 = icmp ne i8 %t1250, 0
  br i1 %t1251, label %L797, label %L798  ; ELSIF cond
L797:
  ; [sparrow-client_wire.adb:331:13]
  ; ASSIGN Framing :=
  ; [sparrow-client_wire.adb:331:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Ends_Chunked (function)
  %t1252 = load {ptr, ptr}, ptr %answer_s12001
  %t1254 = call i8 @sparrow__client_wire__ends_chunked_s4004151220({ptr, ptr} %t1252, ptr %coding_s12021)
  %t1255 = icmp ne i8 %t1254, 0
  br i1 %t1255, label %L800, label %L801  ; IF expression condition
L800:
  br label %L802
L802:
  br label %L799
L801:
  br label %L803
L803:
  br label %L799
L799:
  %t1258 = phi i8 [ 2, %L802 ], [ 3, %L803 ]
  store i8 %t1258, ptr %framing_s12018  ; assignment
  ; [sparrow-client_wire.adb:332:13]
  ; ASSIGN Body_Length :=
  %t1260 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t1262 = sext i32 %t1260 to i64
  store i64 %t1262, ptr %body_length_s12019  ; assignment
  br label %L784

  ; -- ELSIF #2
  ; [sparrow-client_wire.adb:333:10]
L798:
  %t1263 = load i8, ptr %has_length_s12020, !range !10
  %t1264 = icmp ne i8 %t1263, 0
  br i1 %t1264, label %L804, label %L805  ; ELSIF cond
L804:
  ; [sparrow-client_wire.adb:334:13]
  ; ASSIGN Framing :=
  ; bound check omitted: the operands confine the value to Body_Framing
  store i8 1, ptr %framing_s12018  ; assignment
  br label %L784
L805:
  br label %L784
  ; -- END IF
L784:
  ; [sparrow-client_wire.adb:337:10]
  ; RETURN from Parse_Head
  %t1267 = call ptr @__ada_sec_stack_alloc(i64 1623)  ; the result, built where it is returned
  %t1268 = getelementptr i8, ptr %t1267, i64 0  ; field
  store i8 0, ptr %t1268
  %t1270 = getelementptr i8, ptr %t1267, i64 1  ; field
  %t1271 = load i32, ptr %status_s12007, !range !13
  store i32 %t1271, ptr %t1270
  %t1272 = getelementptr i8, ptr %t1267, i64 5  ; field
  %t1273 = load i32, ptr %minor_s12008, !range !14
  store i32 %t1273, ptr %t1272
  %t1274 = getelementptr i8, ptr %t1267, i64 9  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t1274, ptr %headers_s12005, i64 1600, i1 false)
  %t1276 = getelementptr i8, ptr %t1267, i64 1609  ; field
  %t1277 = load i8, ptr %header_total_s12006, !range !7
  store i8 %t1277, ptr %t1276
  %t1278 = getelementptr i8, ptr %t1267, i64 1610  ; field
  %t1279 = load i32, ptr %blank_feed_s12013
  %t1281 = load {ptr, ptr}, ptr %answer_s12001
  %a.bounds.1282 = extractvalue {ptr, ptr} %t1281, 1
  %a1.first.addr.1283 = getelementptr inbounds i32, ptr %a.bounds.1282, i32 0
  %a1.first.1284 = load i32, ptr %a1.first.addr.1283
  %t1286 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t1279, i32 %a1.first.1284)
  %t1287 = extractvalue {i32, i1} %t1286, 0
  %t1288 = extractvalue {i32, i1} %t1286, 1
  br i1 %t1288, label %L806, label %L807, !prof !0
L806:
  br label %L508  ; arithmetic overflow
L807:
  %t1289 = add i32 0, 1
  %t1291 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t1287, i32 %t1289)
  %t1292 = extractvalue {i32, i1} %t1291, 0
  %t1293 = extractvalue {i32, i1} %t1291, 1
  br i1 %t1293, label %L808, label %L809, !prof !0
L808:
  br label %L508  ; arithmetic overflow
L809:
  store i32 %t1292, ptr %t1278
  %t1294 = getelementptr i8, ptr %t1267, i64 1614  ; field
  %t1295 = load i8, ptr %framing_s12018, !range !15
  store i8 %t1295, ptr %t1294
  %t1296 = getelementptr i8, ptr %t1267, i64 1615  ; field
  %t1297 = load i64, ptr %body_length_s12019, !range !12
  store i64 %t1297, ptr %t1296
  ret ptr %t1267
}


; ============================================================
; FUNCTION Header_Value
  ; [sparrow-client_wire.adb:352:4]
; ============================================================
define i64 @sparrow__client_wire__header_value_s2212060567({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(1623) %p1, {ptr, ptr} %p2) {
entry:
  %answer_s12027 = alloca {ptr, ptr}
  %name_s12029 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %index_s12030 = alloca i8  ; loop parameter
  %ss.mark.22 = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L811, label %L810, !prof !1  ; stack extent probe
L810:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L811
L811:
  store {ptr, ptr} %p0, ptr %answer_s12027
  %head_s12028 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %name_s12029
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-client_wire.adb:354:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t7 = add i32 0, 1
  %t9 = getelementptr i8, ptr %head_s12028, i64 0  ; field
  %t10 = load i8, ptr %t9  ; .Outcome
  %t12 = icmp eq i8 %t10, 0
  br i1 %t12, label %L813, label %L812, !prof !1
L812:
  br label %L814
L814:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; discriminant check failed
  unreachable
L813:
  %t14 = getelementptr i8, ptr %head_s12028, i64 1609  ; field
  %t15 = load i8, ptr %t14  ; .Header_Total
  %t16 = sext i8 %t15 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = trunc i32 %t7 to i8
  %t18 = trunc i32 %t16 to i8
  %t19 = icmp sgt i32 %t7, %t16
  br i1 %t19, label %L818, label %L815, !prof !5  ; -> loop.exit / loop.init
L815:
  store i8 %Index.range.null, ptr %index_s12030
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L816
L816:
  %t21 = load i8, ptr %index_s12030
  %ss.mark.entry.23 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.23, ptr %ss.mark.22
  ; [sparrow-client_wire.adb:355:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Same_Text (function)
  ; apply Slice (function)
  %t24 = load {ptr, ptr}, ptr %answer_s12027
  %t26 = getelementptr i8, ptr %head_s12028, i64 0  ; field
  %t27 = load i8, ptr %t26  ; .Outcome
  %t29 = icmp eq i8 %t27, 0
  br i1 %t29, label %L821, label %L820, !prof !1
L820:
  br label %L814  ; discriminant check failed
L821:
  %t30 = getelementptr i8, ptr %head_s12028, i64 9  ; field
  %t31 = load i8, ptr %index_s12030, !range !7
  %t32 = sext i8 %t31 to i32
  %index.below.first = icmp slt i32 %t32, 1
  %index.above.last = icmp sgt i32 %t32, 100
  %t35 = or i1 %index.below.first, %index.above.last
  br i1 %t35, label %L822, label %L823, !prof !0
L822:
  br label %L814  ; index check failed
L823:
  %t36 = zext i32 %t32 to i64
  %elt.offset = sub nsw i64 %t36, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [16 x i8], ptr %t30, i64 %elt.offset  ; &A (I) (composite component)
  %t39 = getelementptr i8, ptr %a.elt.addr, i64 0  ; field
  %t40 = call {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %t24, ptr %t39)
  %t41 = load {ptr, ptr}, ptr %name_s12029
  %t42 = call i8 @sparrow__client_wire__same_text_s3429916118({ptr, ptr} %t40, {ptr, ptr} %t41)
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L824, label %L825  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L824:
  ; [sparrow-client_wire.adb:356:13]
  ; RETURN from Header_Value
  %t45 = getelementptr i8, ptr %head_s12028, i64 0  ; field
  %t46 = load i8, ptr %t45  ; .Outcome
  %t48 = icmp eq i8 %t46, 0
  br i1 %t48, label %L827, label %L826, !prof !1
L826:
  br label %L814  ; discriminant check failed
L827:
  %t49 = getelementptr i8, ptr %head_s12028, i64 9  ; field
  %t50 = load i8, ptr %index_s12030, !range !7
  %t51 = sext i8 %t50 to i32
  %index.below.first.52 = icmp slt i32 %t51, 1
  %index.above.last.53 = icmp sgt i32 %t51, 100
  %t54 = or i1 %index.below.first.52, %index.above.last.53
  br i1 %t54, label %L828, label %L829, !prof !0
L828:
  br label %L814  ; index check failed
L829:
  %t55 = zext i32 %t51 to i64
  %elt.offset.56 = sub nsw i64 %t55, 1  ; index - A'FIRST
  %a.elt.addr.57 = getelementptr inbounds [16 x i8], ptr %t49, i64 %elt.offset.56  ; &A (I) (composite component)
  %t58 = getelementptr i8, ptr %a.elt.addr.57, i64 8  ; field
  %t59 = load i64, ptr %t58, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i64 %t59
L825:
  br label %L819
  ; -- END IF
L819:
  %ss.mark.held.61 = load { ptr, i64, i64 }, ptr %ss.mark.22
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.61)  ; secondary stack master left
  br label %L817
L817:
  %Index.at.last = icmp eq i8 %t21, %t18
  br i1 %Index.at.last, label %L818, label %L830  ; -> loop.exit / loop.inc
L830:
  %t63 = add nsw i8 %t21, 1
  store i8 %t63, ptr %index_s12030
  br label %L816
L818:
  ; [sparrow-client_wire.adb:359:7]
  ; RETURN from Header_Value
  %t65 = load i64, ptr @sparrow__encoding__empty, align 1  ; the result travels in registers
  %ss.mark.held.66 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.66)  ; leaving every secondary stack master
  ret i64 %t65
}


; Package body elaboration
define void @sparrow__client_wire___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__client_wire__split_url_s2633336377.elab  ; Split_Url body elaborated
  store i1 true, ptr @sparrow__client_wire__parse_head_s4046340271.elab  ; Parse_Head body elaborated
  store i1 true, ptr @sparrow__client_wire__header_value_s2212060567.elab  ; Header_Value body elaborated
  store i1 true, ptr @sparrow__client_wire.elab  ; Client_Wire body elaborated
  ret void
}


; String constants
@sparrow__client_wire.elab = linkonce_odr global i1 false
@sparrow__client_wire__consistent_s2992907458.elab = linkonce_odr global i1 false
@sparrow__client_wire__split_url_s2633336377.elab = linkonce_odr global i1 false
@sparrow__client_wire__consistent_s2664180412.elab = linkonce_odr global i1 false
@sparrow__client_wire__parse_head_s4046340271.elab = linkonce_odr global i1 false
@sparrow__client_wire__header_value_s2212060567.elab = linkonce_odr global i1 false
@sparrow__client_wire__lower_s3252237061.elab = linkonce_odr global i1 false
@sparrow__client_wire__same_text_s3429916118.elab = linkonce_odr global i1 false
@sparrow__client_wire__is_token_s3819386617.elab = linkonce_odr global i1 false
@sparrow__client_wire__is_digit_s3819386617.elab = linkonce_odr global i1 false
@sparrow__client_wire__digit_s3615789739.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [7 x i8] c"http://", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [8 x i8] c"https://", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 8]  ; static bounds for 1 dims
@sparrow__client_wire__head_end_s3343499586.elab = linkonce_odr global i1 false
@sparrow__client_wire__next_line_feed_s2205203288.elab = linkonce_odr global i1 false
@sparrow__client_wire__parse_length_s3268550621.elab = linkonce_odr global i1 false
@sparrow__client_wire__ends_chunked_s4004151220.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [7 x i8] c"chunked", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [7 x i8] c"HTTP/1.", align 2
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [17 x i8] c"transfer-encoding", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 17]  ; static bounds for 1 dims
@.str6 = private unnamed_addr constant [14 x i8] c"content-length", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 14]  ; static bounds for 1 dims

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
declare i32 @sparrow__encoding__length_s3860430708(ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
declare i8 @sparrow__encoding__within_s3296041068(ptr nonnull readonly dereferenceable(8), {ptr, ptr})  ; SEPARATE-boundary callee
@sparrow__encoding__empty = external global [8 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr}, ptr nonnull readonly dereferenceable(8))  ; SEPARATE-boundary callee
!7 = !{i8 0, i8 101}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i32 0, i32 65536}
!12 = !{i64 0, i64 4611686018427387905}
!13 = !{i32 100, i32 1000}
!14 = !{i32 0, i32 2}
!15 = !{i8 0, i8 4}
!16 = !{i8 0, i8 3}
