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

  ; [sparrow-encoding.ads:13:4]
  ; CONST Empty : ptr
@sparrow__encoding__empty = global [8 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Length
  ; [sparrow-encoding.ads:15:4]
; ============================================================
define i32 @sparrow__encoding__length_s3860430708(ptr nonnull readonly dereferenceable(8) %p0) inlinehint nounwind uwtable {
entry:
  %item_s11967 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-encoding.ads:15:53]
  ; RETURN from Length
  ; [sparrow-encoding.ads:15:53]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %item_s11967, i64 4  ; field
  %t7 = load i32, ptr %t6  ; .Last
  %t9 = getelementptr i8, ptr %item_s11967, i64 0  ; field
  %t10 = load i32, ptr %t9  ; .First
  %t11 = icmp slt i32 %t7, %t10
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L4, label %L5  ; IF expression condition
L4:
  %t14 = add i32 0, 0
  br label %L6
L6:
  br label %L3
L5:
  %t16 = getelementptr i8, ptr %item_s11967, i64 4  ; field
  %t17 = load i32, ptr %t16  ; .Last
  %t19 = getelementptr i8, ptr %item_s11967, i64 0  ; field
  %t20 = load i32, ptr %t19  ; .First
  %t22 = sub nsw i32 %t17, %t20  ; wrapping here is erroneous or impossible
  %t23 = add i32 0, 1
  %t25 = add nsw i32 %t22, %t23  ; wrapping here is erroneous or impossible
  br label %L7
L7:
  br label %L3
L3:
  %t26 = phi i32 [ %t14, %L6 ], [ %t25, %L7 ]
  ret i32 %t26
}


; ============================================================
; FUNCTION Within
  ; [sparrow-encoding.ads:18:4]
; ============================================================
define i8 @sparrow__encoding__within_s3296041068(ptr nonnull readonly dereferenceable(8) %p0, {ptr, ptr} %p1) inlinehint {
entry:
  %source_s11970 = alloca {ptr, ptr}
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
  %item_s11969 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %source_s11970
  ; [sparrow-encoding.ads:19:25]
  ; RETURN from Within
  ; apply Length (function)
  %t6 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s11969)
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check12
Lorelse_check12:
  br i1 %t10, label %Lorelse_done11, label %Lorelse_right10
Lorelse_right10:
  %t12 = getelementptr i8, ptr %item_s11969, i64 0  ; field
  %t13 = load i32, ptr %t12  ; .First
  %t15 = load {ptr, ptr}, ptr %source_s11970
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t19 = icmp sge i32 %t13, %a1.first
  %t20 = zext i1 %t19 to i8
  %t21 = icmp ne i8 %t20, 0
  br label %Landthen_check15
Landthen_check15:
  br i1 %t21, label %Landthen_right13, label %Landthen_done14
Landthen_right13:
  %t23 = getelementptr i8, ptr %item_s11969, i64 4  ; field
  %t24 = load i32, ptr %t23  ; .Last
  %t26 = load {ptr, ptr}, ptr %source_s11970
  %a.bounds.27 = extractvalue {ptr, ptr} %t26, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.27, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t30 = icmp sle i32 %t24, %a1.last
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br label %Landthen_merge16
Landthen_merge16:
  br label %Landthen_done14
Landthen_done14:
  %t33 = phi i1 [ false, %Landthen_check15 ], [ %t32, %Landthen_merge16 ]
  %t34 = zext i1 %t33 to i8
  %t35 = icmp ne i8 %t34, 0
  br label %Lorelse_merge17
Lorelse_merge17:
  br label %Lorelse_done11
Lorelse_done11:
  %t36 = phi i1 [ true, %Lorelse_check12 ], [ %t35, %Lorelse_merge17 ]
  %t37 = zext i1 %t36 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t37
}


; ============================================================
; FUNCTION Slice
  ; [sparrow-encoding.adb:10:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__slice_s3375788965({ptr, ptr} %p0, ptr nonnull readonly dereferenceable(8) %p1) inlinehint {
entry:
  %source_s11984 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L19, label %L18, !prof !1  ; stack extent probe
L18:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L19
L19:
  store {ptr, ptr} %p0, ptr %source_s11984
  %item_s11985 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-encoding.adb:11:7]
  ; RETURN from Slice
  ; [sparrow-encoding.adb:11:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Length (function)
  %t6 = call i32 @sparrow__encoding__length_s3860430708(ptr %item_s11985)
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L21, label %L22  ; IF expression condition
L21:
  %t11 = getelementptr [0 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t11, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  br label %L23
L23:
  br label %L20
L22:
  ; apply Source (symbol)
  %t14 = load {ptr, ptr}, ptr %source_s11984
  %a.data = extractvalue {ptr, ptr} %t14, 0
  %a.bounds = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t22 = getelementptr i8, ptr %item_s11985, i64 0  ; field
  %t23 = load i32, ptr %t22  ; .First
  %t25 = getelementptr i8, ptr %item_s11985, i64 4  ; field
  %t26 = load i32, ptr %t25  ; .Last
  %t27 = icmp slt i32 %t23, %a1.first
  %t28 = icmp sgt i32 %t23, %a1.last
  %t29 = or i1 %t27, %t28
  %t30 = icmp slt i32 %t26, %a1.first
  %t31 = or i1 %t29, %t30
  %t32 = icmp sgt i32 %t26, %a1.last
  %t33 = or i1 %t31, %t32
  %t34 = icmp sle i32 %t23, %t26
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L24, label %L25, !prof !0
L24:
  br label %L26
L26:
  %t36 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t36)  ; slice bound outside array
  unreachable
L25:
  %t37 = sub i32 %t23, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t37  ; &A (slice'FIRST)
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t23, ptr %a1.first.addr.40
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t26, ptr %a1.last.addr.41
  %fat.data.42 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.43 = insertvalue {ptr, ptr} %fat.data.42, ptr %a.bounds.slot, 1
  br label %L27
L27:
  br label %L20
L20:
  %t44 = phi {ptr, ptr} [ %fat, %L23 ], [ %fat.43, %L27 ]
  %a.data.45 = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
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
; FUNCTION Valid_Utf8
  ; [sparrow-encoding.adb:17:4]
; ============================================================
define i8 @sparrow__encoding__valid_utf8_s3862502820({ptr, ptr} %p0) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %next_s11987 = alloca i32
  %lead_s11992 = alloca i32
  ; Frame for nested function access
  %source_s11986 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %source_s11986
  ; [sparrow-encoding.adb:18:7]
  ; VAR Next : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %next_s11987
  store i1 true, ptr @byte_s11988.elab  ; Byte body elaborated
  store i1 true, ptr @continues_s11990.elab  ; Continues body elaborated
  ; [sparrow-encoding.adb:26:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L30
  ; -- loop header (L30)
L30:
  ; -- WHILE condition
  %t7 = load i32, ptr %next_s11987, !range !7
  %t9 = load {ptr, ptr}, ptr %source_s11986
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
  %t21 = icmp slt i64 %t22, %t20
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L31, label %L32  ; WHILE cond -> body/exit
  ; -- loop body (L31)
L31:
  ; [sparrow-encoding.adb:28:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:29:13]
  ; CONST Lead : i32
  ; apply Byte (function)
  %t25 = load i32, ptr %next_s11987, !range !7
  %t26 = call i32 @byte_s11988(ptr %__frame_base, i32 %t25)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t26, ptr %lead_s11992
  ; [sparrow-encoding.adb:31:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t27 = load i32, ptr %lead_s11992, !range !7
  ; -- dispatch 5 alternative(s): 179 switch entry(s), 0 range compare(s)
  switch i32 %t27, label %L38 [ i32 0, label %L34 i32 1, label %L34 i32 2, label %L34 i32 3, label %L34 i32 4, label %L34 i32 5, label %L34 i32 6, label %L34 i32 7, label %L34 i32 8, label %L34 i32 9, label %L34 i32 10, label %L34 i32 11, label %L34 i32 12, label %L34 i32 13, label %L34 i32 14, label %L34 i32 15, label %L34 i32 16, label %L34 i32 17, label %L34 i32 18, label %L34 i32 19, label %L34 i32 20, label %L34 i32 21, label %L34 i32 22, label %L34 i32 23, label %L34 i32 24, label %L34 i32 25, label %L34 i32 26, label %L34 i32 27, label %L34 i32 28, label %L34 i32 29, label %L34 i32 30, label %L34 i32 31, label %L34 i32 32, label %L34 i32 33, label %L34 i32 34, label %L34 i32 35, label %L34 i32 36, label %L34 i32 37, label %L34 i32 38, label %L34 i32 39, label %L34 i32 40, label %L34 i32 41, label %L34 i32 42, label %L34 i32 43, label %L34 i32 44, label %L34 i32 45, label %L34 i32 46, label %L34 i32 47, label %L34 i32 48, label %L34 i32 49, label %L34 i32 50, label %L34 i32 51, label %L34 i32 52, label %L34 i32 53, label %L34 i32 54, label %L34 i32 55, label %L34 i32 56, label %L34 i32 57, label %L34 i32 58, label %L34 i32 59, label %L34 i32 60, label %L34 i32 61, label %L34 i32 62, label %L34 i32 63, label %L34 i32 64, label %L34 i32 65, label %L34 i32 66, label %L34 i32 67, label %L34 i32 68, label %L34 i32 69, label %L34 i32 70, label %L34 i32 71, label %L34 i32 72, label %L34 i32 73, label %L34 i32 74, label %L34 i32 75, label %L34 i32 76, label %L34 i32 77, label %L34 i32 78, label %L34 i32 79, label %L34 i32 80, label %L34 i32 81, label %L34 i32 82, label %L34 i32 83, label %L34 i32 84, label %L34 i32 85, label %L34 i32 86, label %L34 i32 87, label %L34 i32 88, label %L34 i32 89, label %L34 i32 90, label %L34 i32 91, label %L34 i32 92, label %L34 i32 93, label %L34 i32 94, label %L34 i32 95, label %L34 i32 96, label %L34 i32 97, label %L34 i32 98, label %L34 i32 99, label %L34 i32 100, label %L34 i32 101, label %L34 i32 102, label %L34 i32 103, label %L34 i32 104, label %L34 i32 105, label %L34 i32 106, label %L34 i32 107, label %L34 i32 108, label %L34 i32 109, label %L34 i32 110, label %L34 i32 111, label %L34 i32 112, label %L34 i32 113, label %L34 i32 114, label %L34 i32 115, label %L34 i32 116, label %L34 i32 117, label %L34 i32 118, label %L34 i32 119, label %L34 i32 120, label %L34 i32 121, label %L34 i32 122, label %L34 i32 123, label %L34 i32 124, label %L34 i32 125, label %L34 i32 126, label %L34 i32 127, label %L34 i32 194, label %L35 i32 195, label %L35 i32 196, label %L35 i32 197, label %L35 i32 198, label %L35 i32 199, label %L35 i32 200, label %L35 i32 201, label %L35 i32 202, label %L35 i32 203, label %L35 i32 204, label %L35 i32 205, label %L35 i32 206, label %L35 i32 207, label %L35 i32 208, label %L35 i32 209, label %L35 i32 210, label %L35 i32 211, label %L35 i32 212, label %L35 i32 213, label %L35 i32 214, label %L35 i32 215, label %L35 i32 216, label %L35 i32 217, label %L35 i32 218, label %L35 i32 219, label %L35 i32 220, label %L35 i32 221, label %L35 i32 222, label %L35 i32 223, label %L35 i32 224, label %L36 i32 225, label %L36 i32 226, label %L36 i32 227, label %L36 i32 228, label %L36 i32 229, label %L36 i32 230, label %L36 i32 231, label %L36 i32 232, label %L36 i32 233, label %L36 i32 234, label %L36 i32 235, label %L36 i32 236, label %L36 i32 237, label %L36 i32 238, label %L36 i32 239, label %L36 i32 240, label %L37 i32 241, label %L37 i32 242, label %L37 i32 243, label %L37 i32 244, label %L37 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L34)
L34:
  ; [sparrow-encoding.adb:33:19]
  ; ASSIGN Next :=
  %t28 = load i32, ptr %next_s11987, !range !7
  %t29 = add i32 0, 1
  %t31 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L39, label %L40, !prof !0
L39:
  br label %L41
L41:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; arithmetic overflow
  unreachable
L40:
  %t38 = icmp sge i32 %t32, 0
  %t39 = icmp sle i32 %t32, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L43, label %L42, !prof !1
L42:
  br label %L41  ; bound check
L43:
  store i32 %t32, ptr %next_s11987  ; assignment
  br label %L33
  ; -- alternative #2 body (L35)
L35:
  ; [sparrow-encoding.adb:35:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Continues (function)
  %t41 = load i32, ptr %next_s11987, !range !7
  %t42 = add i32 0, 1
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t41, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L45, label %L46, !prof !0
L45:
  br label %L41  ; arithmetic overflow
L46:
  %t47 = call i8 @continues_s11990(ptr %__frame_base, i32 %t45)
  %t49 = icmp ne i8 %t47, 0
  %t50 = xor i1 %t49, 1
  %t48 = zext i1 %t50 to i8
  %t51 = icmp ne i8 %t48, 0
  br i1 %t51, label %L47, label %L48  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L47:
  ; [sparrow-encoding.adb:36:22]
  ; RETURN from Valid_Utf8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L48:
  br label %L44
  ; -- END IF
L44:
  ; [sparrow-encoding.adb:38:19]
  ; ASSIGN Next :=
  %t53 = load i32, ptr %next_s11987, !range !7
  %t54 = add i32 0, 2
  %t56 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t53, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L49, label %L50, !prof !0
L49:
  br label %L41  ; arithmetic overflow
L50:
  %t62 = icmp sge i32 %t57, 0
  %t63 = icmp sle i32 %t57, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L52, label %L51, !prof !1
L51:
  br label %L41  ; bound check
L52:
  store i32 %t57, ptr %next_s11987  ; assignment
  br label %L33
  ; -- alternative #3 body (L36)
L36:
  ; [sparrow-encoding.adb:40:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Continues (function)
  %t65 = load i32, ptr %next_s11987, !range !7
  %t66 = add i32 0, 1
  %t68 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t65, i32 %t66)
  %t69 = extractvalue {i32, i1} %t68, 0
  %t70 = extractvalue {i32, i1} %t68, 1
  br i1 %t70, label %L54, label %L55, !prof !0
L54:
  br label %L41  ; arithmetic overflow
L55:
  %t71 = call i8 @continues_s11990(ptr %__frame_base, i32 %t69)
  %t72 = icmp ne i8 %t71, 0
  br label %Landthen_check58
Landthen_check58:
  br i1 %t72, label %Landthen_right56, label %Landthen_done57
Landthen_right56:
  ; apply Continues (function)
  %t73 = load i32, ptr %next_s11987, !range !7
  %t74 = add i32 0, 2
  %t76 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t73, i32 %t74)
  %t77 = extractvalue {i32, i1} %t76, 0
  %t78 = extractvalue {i32, i1} %t76, 1
  br i1 %t78, label %L59, label %L60, !prof !0
L59:
  br label %L41  ; arithmetic overflow
L60:
  %t79 = call i8 @continues_s11990(ptr %__frame_base, i32 %t77)
  %t80 = icmp ne i8 %t79, 0
  br label %Landthen_merge61
Landthen_merge61:
  br label %Landthen_done57
Landthen_done57:
  %t81 = phi i1 [ false, %Landthen_check58 ], [ %t80, %Landthen_merge61 ]
  %t82 = zext i1 %t81 to i8
  %t84 = icmp ne i8 %t82, 0
  %t85 = xor i1 %t84, 1
  %t83 = zext i1 %t85 to i8
  %t86 = icmp ne i8 %t83, 0
  br label %Lorelse_check64
Lorelse_check64:
  br i1 %t86, label %Lorelse_done63, label %Lorelse_right62
Lorelse_right62:
  %t87 = load i32, ptr %lead_s11992, !range !7
  %t88 = add i32 0, 224
  %t89 = icmp eq i32 %t87, %t88
  %t90 = zext i1 %t89 to i8
  %t91 = icmp ne i8 %t90, 0
  br label %Landthen_check67
Landthen_check67:
  br i1 %t91, label %Landthen_right65, label %Landthen_done66
Landthen_right65:
  ; apply Byte (function)
  %t92 = load i32, ptr %next_s11987, !range !7
  %t93 = add i32 0, 1
  %t95 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t92, i32 %t93)
  %t96 = extractvalue {i32, i1} %t95, 0
  %t97 = extractvalue {i32, i1} %t95, 1
  br i1 %t97, label %L68, label %L69, !prof !0
L68:
  br label %L41  ; arithmetic overflow
L69:
  %t98 = call i32 @byte_s11988(ptr %__frame_base, i32 %t96)
  %t99 = add i32 0, 160
  %t100 = icmp slt i32 %t98, %t99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Landthen_merge70
Landthen_merge70:
  br label %Landthen_done66
Landthen_done66:
  %t103 = phi i1 [ false, %Landthen_check67 ], [ %t102, %Landthen_merge70 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_merge71
Lorelse_merge71:
  br label %Lorelse_done63
Lorelse_done63:
  %t106 = phi i1 [ true, %Lorelse_check64 ], [ %t105, %Lorelse_merge71 ]
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_check74
Lorelse_check74:
  br i1 %t108, label %Lorelse_done73, label %Lorelse_right72
Lorelse_right72:
  %t109 = load i32, ptr %lead_s11992, !range !7
  %t110 = add i32 0, 237
  %t111 = icmp eq i32 %t109, %t110
  %t112 = zext i1 %t111 to i8
  %t113 = icmp ne i8 %t112, 0
  br label %Landthen_check77
Landthen_check77:
  br i1 %t113, label %Landthen_right75, label %Landthen_done76
Landthen_right75:
  ; apply Byte (function)
  %t114 = load i32, ptr %next_s11987, !range !7
  %t115 = add i32 0, 1
  %t117 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t114, i32 %t115)
  %t118 = extractvalue {i32, i1} %t117, 0
  %t119 = extractvalue {i32, i1} %t117, 1
  br i1 %t119, label %L78, label %L79, !prof !0
L78:
  br label %L41  ; arithmetic overflow
L79:
  %t120 = call i32 @byte_s11988(ptr %__frame_base, i32 %t118)
  %t121 = add i32 0, 159
  %t122 = icmp sgt i32 %t120, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Landthen_merge80
Landthen_merge80:
  br label %Landthen_done76
Landthen_done76:
  %t125 = phi i1 [ false, %Landthen_check77 ], [ %t124, %Landthen_merge80 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br label %Lorelse_merge81
Lorelse_merge81:
  br label %Lorelse_done73
Lorelse_done73:
  %t128 = phi i1 [ true, %Lorelse_check74 ], [ %t127, %Lorelse_merge81 ]
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br i1 %t130, label %L82, label %L83  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L82:
  ; [sparrow-encoding.adb:44:22]
  ; RETURN from Valid_Utf8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L83:
  br label %L53
  ; -- END IF
L53:
  ; [sparrow-encoding.adb:46:19]
  ; ASSIGN Next :=
  %t132 = load i32, ptr %next_s11987, !range !7
  %t133 = add i32 0, 3
  %t135 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t132, i32 %t133)
  %t136 = extractvalue {i32, i1} %t135, 0
  %t137 = extractvalue {i32, i1} %t135, 1
  br i1 %t137, label %L84, label %L85, !prof !0
L84:
  br label %L41  ; arithmetic overflow
L85:
  %t141 = icmp sge i32 %t136, 0
  %t142 = icmp sle i32 %t136, 2147483647
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L87, label %L86, !prof !1
L86:
  br label %L41  ; bound check
L87:
  store i32 %t136, ptr %next_s11987  ; assignment
  br label %L33
  ; -- alternative #4 body (L37)
L37:
  ; [sparrow-encoding.adb:48:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Continues (function)
  %t144 = load i32, ptr %next_s11987, !range !7
  %t145 = add i32 0, 1
  %t147 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t144, i32 %t145)
  %t148 = extractvalue {i32, i1} %t147, 0
  %t149 = extractvalue {i32, i1} %t147, 1
  br i1 %t149, label %L89, label %L90, !prof !0
L89:
  br label %L41  ; arithmetic overflow
L90:
  %t150 = call i8 @continues_s11990(ptr %__frame_base, i32 %t148)
  %t151 = icmp ne i8 %t150, 0
  br label %Landthen_check93
Landthen_check93:
  br i1 %t151, label %Landthen_right91, label %Landthen_done92
Landthen_right91:
  ; apply Continues (function)
  %t152 = load i32, ptr %next_s11987, !range !7
  %t153 = add i32 0, 2
  %t155 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t152, i32 %t153)
  %t156 = extractvalue {i32, i1} %t155, 0
  %t157 = extractvalue {i32, i1} %t155, 1
  br i1 %t157, label %L94, label %L95, !prof !0
L94:
  br label %L41  ; arithmetic overflow
L95:
  %t158 = call i8 @continues_s11990(ptr %__frame_base, i32 %t156)
  %t159 = icmp ne i8 %t158, 0
  br label %Landthen_merge96
Landthen_merge96:
  br label %Landthen_done92
Landthen_done92:
  %t160 = phi i1 [ false, %Landthen_check93 ], [ %t159, %Landthen_merge96 ]
  %t161 = zext i1 %t160 to i8
  %t162 = icmp ne i8 %t161, 0
  br label %Landthen_check99
Landthen_check99:
  br i1 %t162, label %Landthen_right97, label %Landthen_done98
Landthen_right97:
  ; apply Continues (function)
  %t163 = load i32, ptr %next_s11987, !range !7
  %t164 = add i32 0, 3
  %t166 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t163, i32 %t164)
  %t167 = extractvalue {i32, i1} %t166, 0
  %t168 = extractvalue {i32, i1} %t166, 1
  br i1 %t168, label %L100, label %L101, !prof !0
L100:
  br label %L41  ; arithmetic overflow
L101:
  %t169 = call i8 @continues_s11990(ptr %__frame_base, i32 %t167)
  %t170 = icmp ne i8 %t169, 0
  br label %Landthen_merge102
Landthen_merge102:
  br label %Landthen_done98
Landthen_done98:
  %t171 = phi i1 [ false, %Landthen_check99 ], [ %t170, %Landthen_merge102 ]
  %t172 = zext i1 %t171 to i8
  %t174 = icmp ne i8 %t172, 0
  %t175 = xor i1 %t174, 1
  %t173 = zext i1 %t175 to i8
  %t176 = icmp ne i8 %t173, 0
  br label %Lorelse_check105
Lorelse_check105:
  br i1 %t176, label %Lorelse_done104, label %Lorelse_right103
Lorelse_right103:
  %t177 = load i32, ptr %lead_s11992, !range !7
  %t178 = add i32 0, 240
  %t179 = icmp eq i32 %t177, %t178
  %t180 = zext i1 %t179 to i8
  %t181 = icmp ne i8 %t180, 0
  br label %Landthen_check108
Landthen_check108:
  br i1 %t181, label %Landthen_right106, label %Landthen_done107
Landthen_right106:
  ; apply Byte (function)
  %t182 = load i32, ptr %next_s11987, !range !7
  %t183 = add i32 0, 1
  %t185 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t182, i32 %t183)
  %t186 = extractvalue {i32, i1} %t185, 0
  %t187 = extractvalue {i32, i1} %t185, 1
  br i1 %t187, label %L109, label %L110, !prof !0
L109:
  br label %L41  ; arithmetic overflow
L110:
  %t188 = call i32 @byte_s11988(ptr %__frame_base, i32 %t186)
  %t189 = add i32 0, 144
  %t190 = icmp slt i32 %t188, %t189
  %t191 = zext i1 %t190 to i8
  %t192 = icmp ne i8 %t191, 0
  br label %Landthen_merge111
Landthen_merge111:
  br label %Landthen_done107
Landthen_done107:
  %t193 = phi i1 [ false, %Landthen_check108 ], [ %t192, %Landthen_merge111 ]
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br label %Lorelse_merge112
Lorelse_merge112:
  br label %Lorelse_done104
Lorelse_done104:
  %t196 = phi i1 [ true, %Lorelse_check105 ], [ %t195, %Lorelse_merge112 ]
  %t197 = zext i1 %t196 to i8
  %t198 = icmp ne i8 %t197, 0
  br label %Lorelse_check115
Lorelse_check115:
  br i1 %t198, label %Lorelse_done114, label %Lorelse_right113
Lorelse_right113:
  %t199 = load i32, ptr %lead_s11992, !range !7
  %t200 = add i32 0, 244
  %t201 = icmp eq i32 %t199, %t200
  %t202 = zext i1 %t201 to i8
  %t203 = icmp ne i8 %t202, 0
  br label %Landthen_check118
Landthen_check118:
  br i1 %t203, label %Landthen_right116, label %Landthen_done117
Landthen_right116:
  ; apply Byte (function)
  %t204 = load i32, ptr %next_s11987, !range !7
  %t205 = add i32 0, 1
  %t207 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t204, i32 %t205)
  %t208 = extractvalue {i32, i1} %t207, 0
  %t209 = extractvalue {i32, i1} %t207, 1
  br i1 %t209, label %L119, label %L120, !prof !0
L119:
  br label %L41  ; arithmetic overflow
L120:
  %t210 = call i32 @byte_s11988(ptr %__frame_base, i32 %t208)
  %t211 = add i32 0, 143
  %t212 = icmp sgt i32 %t210, %t211
  %t213 = zext i1 %t212 to i8
  %t214 = icmp ne i8 %t213, 0
  br label %Landthen_merge121
Landthen_merge121:
  br label %Landthen_done117
Landthen_done117:
  %t215 = phi i1 [ false, %Landthen_check118 ], [ %t214, %Landthen_merge121 ]
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br label %Lorelse_merge122
Lorelse_merge122:
  br label %Lorelse_done114
Lorelse_done114:
  %t218 = phi i1 [ true, %Lorelse_check115 ], [ %t217, %Lorelse_merge122 ]
  %t219 = zext i1 %t218 to i8
  %t220 = icmp ne i8 %t219, 0
  br i1 %t220, label %L123, label %L124  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L123:
  ; [sparrow-encoding.adb:52:22]
  ; RETURN from Valid_Utf8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L124:
  br label %L88
  ; -- END IF
L88:
  ; [sparrow-encoding.adb:54:19]
  ; ASSIGN Next :=
  %t222 = load i32, ptr %next_s11987, !range !7
  %t223 = add i32 0, 4
  %t225 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t222, i32 %t223)
  %t226 = extractvalue {i32, i1} %t225, 0
  %t227 = extractvalue {i32, i1} %t225, 1
  br i1 %t227, label %L125, label %L126, !prof !0
L125:
  br label %L41  ; arithmetic overflow
L126:
  %t231 = icmp sge i32 %t226, 0
  %t232 = icmp sle i32 %t226, 2147483647
  %t233 = and i1 %t231, %t232
  br i1 %t233, label %L128, label %L127, !prof !1
L127:
  br label %L41  ; bound check
L128:
  store i32 %t226, ptr %next_s11987  ; assignment
  br label %L33
  ; -- alternative #5 body (L38)
L38:
  ; [sparrow-encoding.adb:56:19]
  ; RETURN from Valid_Utf8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
  ; -- END CASE (L33)
L33:
  ; -- back to loop header
  br label %L30
  ; -- END LOOP (L32)
L32:
  ; [sparrow-encoding.adb:61:7]
  ; RETURN from Valid_Utf8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; FUNCTION Continues (nested)
  ; [sparrow-encoding.adb:23:7]
; ============================================================
define internal i8 @continues_s11990(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %offset_s11991 = alloca i32
  %__frame.source_s11986 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %offset_s11991
  ; [sparrow-encoding.adb:24:33]
  ; RETURN from Continues
  %t5 = load i32, ptr %offset_s11991, !range !7
  %t7 = load {ptr, ptr}, ptr %__frame.source_s11986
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
  br label %Landthen_check133
Landthen_check133:
  br i1 %t22, label %Landthen_right131, label %Landthen_done132
Landthen_right131:
  ; apply Byte (function)
  %t23 = load i32, ptr %offset_s11991, !range !7
  %t24 = call i32 @byte_s11988(ptr %__parent_frame, i32 %t23)
  %t25 = add i32 0, 128
  %t26 = add i32 0, 191
  %t27 = icmp sge i32 %t24, %t25
  %t28 = icmp sle i32 %t24, %t26
  %t29 = and i1 %t27, %t28
  %t30 = zext i1 %t29 to i8
  %t31 = icmp ne i8 %t30, 0
  br label %Landthen_merge134
Landthen_merge134:
  br label %Landthen_done132
Landthen_done132:
  %t32 = phi i1 [ false, %Landthen_check133 ], [ %t31, %Landthen_merge134 ]
  %t33 = zext i1 %t32 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t33
}


; ============================================================
; FUNCTION Byte (nested)
  ; [sparrow-encoding.adb:20:7]
; ============================================================
define internal i32 @byte_s11988(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %offset_s11989 = alloca i32
  %__frame.source_s11986 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %offset_s11989
  ; [sparrow-encoding.adb:20:63]
  ; RETURN from Byte
  ; apply Source (symbol)
  %t6 = load {ptr, ptr}, ptr %__frame.source_s11986
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t14 = load {ptr, ptr}, ptr %__frame.source_s11986
  %a.bounds.15 = extractvalue {ptr, ptr} %t14, 1
  %a1.first.addr.16 = getelementptr inbounds i32, ptr %a.bounds.15, i32 0
  %a1.first.17 = load i32, ptr %a1.first.addr.16
  %t18 = load i32, ptr %offset_s11989, !range !7
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.17, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L137, label %L138, !prof !0
L137:
  br label %L139
L139:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; arithmetic overflow
  unreachable
L138:
  %a.last = sext i32 %t21 to i64
  %t25 = sext i32 %a1.first to i64
  %t26 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t25  ; index - first
  %t28 = sub i64 %t26, %t25
  %t29 = add i64 %t28, 1
  %t30 = icmp slt i64 %t29, 1
  %index.room = select i1 %t30, i64 0, i64 %t29  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L140, label %L141, !prof !0
L140:
  br label %L139  ; index check failed
L141:
  %t33 = sext i32 %t21 to i64
  %t34 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t33, %t34  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t38 = zext i8 %a.elt to i32
  %t41 = icmp sge i32 %t38, 0
  %t42 = icmp sle i32 %t38, 2147483647
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L143, label %L142, !prof !1
L142:
  br label %L139  ; bound check
L143:
  ret i32 %t38
}


; ============================================================
; FUNCTION To_UTF8
  ; [sparrow-encoding.adb:69:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__to_utf8_s2709313561({ptr, ptr} %p0) inlinehint {
entry:
  %source_s11993 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %source_s11993
  ; [sparrow-encoding.adb:69:65]
  ; RETURN from To_UTF8
  ; apply Str_UTF8 (type conversion)
  %t5 = load {ptr, ptr}, ptr %source_s11993
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sle i32 %a1.first, %a1.last
  %t14 = icmp slt i32 %a1.first, 1
  %t15 = icmp sgt i32 %a1.first, 2147483647
  %t16 = or i1 %t14, %t15  ; low bound outside index subtype
  %t17 = icmp slt i32 %a1.last, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18  ; high bound outside index subtype
  %t20 = or i1 %t16, %t19
  %t21 = and i1 %t13, %t20  ; non-null dim bound outside index subtype
  br i1 %t21, label %L146, label %L147, !prof !0
L146:
  br label %L148
L148:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; array bound outside target index subtype
  unreachable
L147:
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = sext i32 %a1.first.26 to i64
  %t30 = sext i32 %a1.last.28 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = mul i64 %t34, 1
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %a.bounds.37 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.38 = getelementptr i8, ptr %a.bounds.37, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.37, ptr %a.bounds.24, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.38, ptr %a.data, i64 %t35, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.37, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION To_Bytes
  ; [sparrow-encoding.adb:75:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__to_bytes_s2392387959({ptr, ptr} %p0) inlinehint {
entry:
  %source_s11994 = alloca {ptr, ptr}
  store {ptr, ptr} %p0, ptr %source_s11994
  ; [sparrow-encoding.adb:75:61]
  ; RETURN from To_Bytes
  ; apply Str (type conversion)
  %t5 = load {ptr, ptr}, ptr %source_s11994
  %a.bounds = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = icmp sle i32 %a1.first, %a1.last
  %t14 = icmp slt i32 %a1.first, 1
  %t15 = icmp sgt i32 %a1.first, 2147483647
  %t16 = or i1 %t14, %t15  ; low bound outside index subtype
  %t17 = icmp slt i32 %a1.last, 1
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18  ; high bound outside index subtype
  %t20 = or i1 %t16, %t19
  %t21 = and i1 %t13, %t20  ; non-null dim bound outside index subtype
  br i1 %t21, label %L151, label %L152, !prof !0
L151:
  br label %L153
L153:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; array bound outside target index subtype
  unreachable
L152:
  %a.data = extractvalue {ptr, ptr} %t5, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t5, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %t29 = sext i32 %a1.first.26 to i64
  %t30 = sext i32 %a1.last.28 to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = mul i64 %t34, 1
  %a.block.bytes = add i64 %t35, 8  ; bounds and elements together
  %a.bounds.37 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.38 = getelementptr i8, ptr %a.bounds.37, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.37, ptr %a.bounds.24, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.38, ptr %a.data, i64 %t35, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.38, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.37, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION From_Unicode
  ; [sparrow-encoding.adb:81:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__from_unicode_s3598436260({ptr, ptr} %p0) {
entry:
  %__frame_base = alloca i8, i64 48, align 16
  %result_s11996 = getelementptr i8, ptr %__frame_base, i64 16  ; Result in the activation record
  %t53 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.76 = alloca [2 x i32]  ; bounds for 1 dims
  %last_s11997 = getelementptr i8, ptr %__frame_base, i64 32  ; Last in the activation record
  %index_s12000 = alloca i32  ; loop parameter
  %raw_s12001 = alloca i32
  %point_s12002 = alloca i32
  %a.bounds.slot.217 = alloca [2 x i32]  ; bounds for 1 dims
  ; Frame for nested function access
  %source_s11995 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %source_s11995
  ; [sparrow-encoding.adb:82:7]
  ; VAR Result : {ptr, ptr}
  %t5 = add i32 0, 4
  %t7 = load {ptr, ptr}, ptr %source_s11995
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
  %t21 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t20, i64 %t18)
  %t22 = extractvalue {i64, i1} %t21, 0
  %t23 = extractvalue {i64, i1} %t21, 1
  br i1 %t23, label %L156, label %L157, !prof !0
L156:
  br label %L158
L158:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L157:
  %t26 = trunc i64 %t22 to i32
  %t29 = icmp slt i32 1, 1
  %t30 = icmp sgt i32 %t26, 2147483647
  %t31 = or i1 %t29, %t30
  %t32 = icmp sle i32 1, %t26
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L159, label %L160, !prof !0
L159:
  br label %L158  ; index range not compatible with index subtype
L160:
  %t35 = trunc i64 %t22 to i32
  %t36 = sext i32 1 to i64
  %t37 = sext i32 %t35 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %t43 = icmp slt i64 %t42, 0
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = icmp ugt i64 %t44, 2147483647
  br i1 %t45, label %L161, label %L162, !prof !0
L161:
  br label %L163
L163:
  %t46 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t46)  ; aggregate size exceeds INTEGER range
  unreachable
L162:
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %t44  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L165, label %L164, !prof !1  ; stack extent probe
L164:
  call void @__ada_stack_check(i64 %t44)  ; storage exhaustion check
  br label %L165
L165:
  %t52 = alloca i8, i64 %t44, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t52)
  %t54 = icmp sgt i32 1, %t35
  br i1 %t54, label %L169, label %L166, !prof !5  ; -> loop.exit / loop.init
L166:
  store i32 1, ptr %t53
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L167
L167:
  %t56 = load i32, ptr %t53
  %t57 = sub i32 %t56, 1
  %t58 = add i8 0, 32
  %t61 = zext i8 %t58 to i32
  %t62 = icmp sge i32 %t61, 0
  %t63 = icmp sle i32 %t61, 255
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L171, label %L170, !prof !1
L170:
  br label %L158  ; bound check
L171:
  %t65 = getelementptr i8, ptr %t52, i32 %t57
  store i8 %t58, ptr %t65
  br label %L168
L168:
  %t66 = icmp eq i32 %t56, %t35
  br i1 %t66, label %L169, label %L172  ; -> loop.exit / loop.inc
L172:
  %t67 = add nsw i32 %t56, 1
  store i32 %t67, ptr %t53
  br label %L167
L169:
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.69
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t35, ptr %a1.last.addr.70
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t75 = trunc i64 %t22 to i32
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot.76, i32 0
  store i32 1, ptr %a1.first.addr.77
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot.76, i32 1
  store i32 %t75, ptr %a1.last.addr.78
  %fat.data.79 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.80 = insertvalue {ptr, ptr} %fat.data.79, ptr %a.bounds.slot.76, 1
  store {ptr, ptr} %fat.80, ptr %result_s11996
  ; [sparrow-encoding.adb:83:7]
  ; VAR Last : i32
  %t81 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t81, ptr %last_s11997
  store i1 true, ptr @put_s11998.elab  ; Put body elaborated
  ; [sparrow-encoding.adb:91:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t82 = load {ptr, ptr}, ptr %source_s11995
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.85, %a1.last.87
  br i1 %Index.range.null, label %L176, label %L173, !prof !5  ; -> loop.exit / loop.init
L173:
  store i32 %a1.first.85, ptr %index_s12000
  %iteration.mark.89 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L174
L174:
  %t90 = load i32, ptr %index_s12000
  ; [sparrow-encoding.adb:92:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:93:13]
  ; CONST Raw : i32
  ; apply Source (symbol)
  %t91 = load {ptr, ptr}, ptr %source_s11995
  %a.data.92 = extractvalue {ptr, ptr} %t91, 0
  %a.bounds.93 = extractvalue {ptr, ptr} %t91, 1
  %a1.first.addr.94 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.95 = load i32, ptr %a1.first.addr.94
  %a1.last.addr.96 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.97 = load i32, ptr %a1.last.addr.96
  %t98 = load i32, ptr %index_s12000, !range !8
  %t99 = sext i32 %t98 to i64
  %t100 = sext i32 %a1.first.95 to i64
  %elt.offset = sub nsw i64 %t99, %t100  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data.92, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %a.elt, ptr %raw_s12001
  ; [sparrow-encoding.adb:94:13]
  ; CONST Point : i32
  ; [sparrow-encoding.adb:95:16]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t104 = load i32, ptr %raw_s12001, !range !7
  %t105 = add i32 0, 55296
  %t106 = add i32 0, 57343
  %t107 = icmp sge i32 %t104, %t105
  %t108 = icmp sle i32 %t104, %t106
  %t109 = and i1 %t107, %t108
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br label %Lorelse_check180
Lorelse_check180:
  br i1 %t111, label %Lorelse_done179, label %Lorelse_right178
Lorelse_right178:
  %t112 = load i32, ptr %raw_s12001, !range !7
  %t113 = add i32 0, 1114111
  %t114 = icmp sgt i32 %t112, %t113
  %t115 = zext i1 %t114 to i8
  %t116 = icmp ne i8 %t115, 0
  br label %Lorelse_merge181
Lorelse_merge181:
  br label %Lorelse_done179
Lorelse_done179:
  %t117 = phi i1 [ true, %Lorelse_check180 ], [ %t116, %Lorelse_merge181 ]
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L182, label %L183  ; IF expression condition
L182:
  %t120 = add i32 0, 65533
  br label %L184
L184:
  br label %L177
L183:
  %t121 = load i32, ptr %raw_s12001, !range !7
  br label %L185
L185:
  br label %L177
L177:
  %t122 = phi i32 [ %t120, %L184 ], [ %t121, %L185 ]
  store i32 %t122, ptr %point_s12002
  ; [sparrow-encoding.adb:97:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t123 = load i32, ptr %point_s12002, !range !7
  ; -- dispatch 4 alternative(s): 128 switch entry(s), 2 range compare(s)
  %t126 = icmp sge i32 %t123, 128
  %t127 = icmp sle i32 %t123, 2047
  %t128 = and i1 %t126, %t127
  br i1 %t128, label %L188, label %L191
L191:
  %t131 = icmp sge i32 %t123, 2048
  %t132 = icmp sle i32 %t123, 65535
  %t133 = and i1 %t131, %t132
  br i1 %t133, label %L189, label %L192
L192:
  switch i32 %t123, label %L190 [ i32 0, label %L187 i32 1, label %L187 i32 2, label %L187 i32 3, label %L187 i32 4, label %L187 i32 5, label %L187 i32 6, label %L187 i32 7, label %L187 i32 8, label %L187 i32 9, label %L187 i32 10, label %L187 i32 11, label %L187 i32 12, label %L187 i32 13, label %L187 i32 14, label %L187 i32 15, label %L187 i32 16, label %L187 i32 17, label %L187 i32 18, label %L187 i32 19, label %L187 i32 20, label %L187 i32 21, label %L187 i32 22, label %L187 i32 23, label %L187 i32 24, label %L187 i32 25, label %L187 i32 26, label %L187 i32 27, label %L187 i32 28, label %L187 i32 29, label %L187 i32 30, label %L187 i32 31, label %L187 i32 32, label %L187 i32 33, label %L187 i32 34, label %L187 i32 35, label %L187 i32 36, label %L187 i32 37, label %L187 i32 38, label %L187 i32 39, label %L187 i32 40, label %L187 i32 41, label %L187 i32 42, label %L187 i32 43, label %L187 i32 44, label %L187 i32 45, label %L187 i32 46, label %L187 i32 47, label %L187 i32 48, label %L187 i32 49, label %L187 i32 50, label %L187 i32 51, label %L187 i32 52, label %L187 i32 53, label %L187 i32 54, label %L187 i32 55, label %L187 i32 56, label %L187 i32 57, label %L187 i32 58, label %L187 i32 59, label %L187 i32 60, label %L187 i32 61, label %L187 i32 62, label %L187 i32 63, label %L187 i32 64, label %L187 i32 65, label %L187 i32 66, label %L187 i32 67, label %L187 i32 68, label %L187 i32 69, label %L187 i32 70, label %L187 i32 71, label %L187 i32 72, label %L187 i32 73, label %L187 i32 74, label %L187 i32 75, label %L187 i32 76, label %L187 i32 77, label %L187 i32 78, label %L187 i32 79, label %L187 i32 80, label %L187 i32 81, label %L187 i32 82, label %L187 i32 83, label %L187 i32 84, label %L187 i32 85, label %L187 i32 86, label %L187 i32 87, label %L187 i32 88, label %L187 i32 89, label %L187 i32 90, label %L187 i32 91, label %L187 i32 92, label %L187 i32 93, label %L187 i32 94, label %L187 i32 95, label %L187 i32 96, label %L187 i32 97, label %L187 i32 98, label %L187 i32 99, label %L187 i32 100, label %L187 i32 101, label %L187 i32 102, label %L187 i32 103, label %L187 i32 104, label %L187 i32 105, label %L187 i32 106, label %L187 i32 107, label %L187 i32 108, label %L187 i32 109, label %L187 i32 110, label %L187 i32 111, label %L187 i32 112, label %L187 i32 113, label %L187 i32 114, label %L187 i32 115, label %L187 i32 116, label %L187 i32 117, label %L187 i32 118, label %L187 i32 119, label %L187 i32 120, label %L187 i32 121, label %L187 i32 122, label %L187 i32 123, label %L187 i32 124, label %L187 i32 125, label %L187 i32 126, label %L187 i32 127, label %L187 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L187)
L187:
  ; [sparrow-encoding.adb:99:19]
  ; CALL Put
  ; apply Put (procedure)
  %t134 = load i32, ptr %point_s12002, !range !7
  call void @put_s11998(ptr %__frame_base, i32 %t134)
  br label %L186
  ; -- alternative #2 body (L188)
L188:
  ; [sparrow-encoding.adb:101:19]
  ; CALL Put
  ; apply Put (procedure)
  %t135 = add i32 0, 192
  %t136 = load i32, ptr %point_s12002, !range !7
  %t137 = add i32 0, 64
  %t138 = udiv i32 %t136, %t137
  %t140 = add nsw i32 %t135, %t138  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t140)
  ; [sparrow-encoding.adb:102:19]
  ; CALL Put
  ; apply Put (procedure)
  %t141 = add i32 0, 128
  %t142 = load i32, ptr %point_s12002, !range !7
  %t143 = add i32 0, 64
  %t144 = and i32 %t142, 63  ; mod a power of two
  %t146 = add nsw i32 %t141, %t144  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t146)
  br label %L186
  ; -- alternative #3 body (L189)
L189:
  ; [sparrow-encoding.adb:104:19]
  ; CALL Put
  ; apply Put (procedure)
  %t147 = add i32 0, 224
  %t148 = load i32, ptr %point_s12002, !range !7
  %t149 = add i32 0, 4096
  %t150 = udiv i32 %t148, %t149
  %t152 = add nsw i32 %t147, %t150  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t152)
  ; [sparrow-encoding.adb:105:19]
  ; CALL Put
  ; apply Put (procedure)
  %t153 = add i32 0, 128
  %t154 = load i32, ptr %point_s12002, !range !7
  %t155 = add i32 0, 64
  %t156 = udiv i32 %t154, %t155
  %t157 = add i32 0, 64
  %t158 = and i32 %t156, 63  ; mod a power of two
  %t160 = add nsw i32 %t153, %t158  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t160)
  ; [sparrow-encoding.adb:106:19]
  ; CALL Put
  ; apply Put (procedure)
  %t161 = add i32 0, 128
  %t162 = load i32, ptr %point_s12002, !range !7
  %t163 = add i32 0, 64
  %t164 = and i32 %t162, 63  ; mod a power of two
  %t166 = add nsw i32 %t161, %t164  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t166)
  br label %L186
  ; -- alternative #4 body (L190)
L190:
  ; [sparrow-encoding.adb:108:19]
  ; CALL Put
  ; apply Put (procedure)
  %t167 = add i32 0, 240
  %t168 = load i32, ptr %point_s12002, !range !7
  %t169 = add i32 0, 262144
  %t170 = udiv i32 %t168, %t169
  %t172 = add nsw i32 %t167, %t170  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t172)
  ; [sparrow-encoding.adb:109:19]
  ; CALL Put
  ; apply Put (procedure)
  %t173 = add i32 0, 128
  %t174 = load i32, ptr %point_s12002, !range !7
  %t175 = add i32 0, 4096
  %t176 = udiv i32 %t174, %t175
  %t177 = add i32 0, 64
  %t178 = and i32 %t176, 63  ; mod a power of two
  %t180 = add nsw i32 %t173, %t178  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t180)
  ; [sparrow-encoding.adb:110:19]
  ; CALL Put
  ; apply Put (procedure)
  %t181 = add i32 0, 128
  %t182 = load i32, ptr %point_s12002, !range !7
  %t183 = add i32 0, 64
  %t184 = udiv i32 %t182, %t183
  %t185 = add i32 0, 64
  %t186 = and i32 %t184, 63  ; mod a power of two
  %t188 = add nsw i32 %t181, %t186  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t188)
  ; [sparrow-encoding.adb:111:19]
  ; CALL Put
  ; apply Put (procedure)
  %t189 = add i32 0, 128
  %t190 = load i32, ptr %point_s12002, !range !7
  %t191 = add i32 0, 64
  %t192 = and i32 %t190, 63  ; mod a power of two
  %t194 = add nsw i32 %t189, %t192  ; wrapping here is erroneous or impossible
  call void @put_s11998(ptr %__frame_base, i32 %t194)
  br label %L186
  ; -- END CASE (L186)
L186:
  br label %L175
L175:
  %Index.at.last = icmp eq i32 %t90, %a1.last.87
  br i1 %Index.at.last, label %L176, label %L193  ; -> loop.exit / loop.inc
L193:
  %t196 = add nsw i32 %t90, 1
  store i32 %t196, ptr %index_s12000
  br label %L174
L176:
  ; [sparrow-encoding.adb:117:7]
  ; RETURN from From_Unicode
  ; apply Str_UTF8 (type conversion)
  ; apply Result (symbol)
  %t197 = load {ptr, ptr}, ptr %result_s11996
  %a.data.198 = extractvalue {ptr, ptr} %t197, 0
  %a.bounds.199 = extractvalue {ptr, ptr} %t197, 1
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.199, i32 0
  %a1.first.201 = load i32, ptr %a1.first.addr.200
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.199, i32 1
  %a1.last.203 = load i32, ptr %a1.last.addr.202
  %t204 = add i32 0, 1
  %t205 = load i32, ptr %last_s11997
  %t206 = icmp slt i32 %t204, %a1.first.201
  %t207 = icmp sgt i32 %t204, %a1.last.203
  %t208 = or i1 %t206, %t207
  %t209 = icmp slt i32 %t205, %a1.first.201
  %t210 = or i1 %t208, %t209
  %t211 = icmp sgt i32 %t205, %a1.last.203
  %t212 = or i1 %t210, %t211
  %t213 = icmp sle i32 %t204, %t205
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L194, label %L195, !prof !0
L194:
  br label %L158  ; slice bound outside array
L195:
  %t215 = sub i32 %t204, %a1.first.201
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.198, i32 %t215  ; &A (slice'FIRST)
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 0
  store i32 %t204, ptr %a1.first.addr.218
  %a1.last.addr.219 = getelementptr inbounds i32, ptr %a.bounds.slot.217, i32 1
  store i32 %t205, ptr %a1.last.addr.219
  %fat.data.220 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.221 = insertvalue {ptr, ptr} %fat.data.220, ptr %a.bounds.slot.217, 1
  %a.bounds.222 = extractvalue {ptr, ptr} %fat.221, 1
  %a1.first.addr.223 = getelementptr inbounds i32, ptr %a.bounds.222, i32 0
  %a1.first.224 = load i32, ptr %a1.first.addr.223
  %a1.last.addr.225 = getelementptr inbounds i32, ptr %a.bounds.222, i32 1
  %a1.last.226 = load i32, ptr %a1.last.addr.225
  %t229 = icmp sle i32 %a1.first.224, %a1.last.226
  %t230 = icmp slt i32 %a1.first.224, 1
  %t231 = icmp sgt i32 %a1.first.224, 2147483647
  %t232 = or i1 %t230, %t231  ; low bound outside index subtype
  %t233 = icmp slt i32 %a1.last.226, 1
  %t234 = icmp sgt i32 %a1.last.226, 2147483647
  %t235 = or i1 %t233, %t234  ; high bound outside index subtype
  %t236 = or i1 %t232, %t235
  %t237 = and i1 %t229, %t236  ; non-null dim bound outside index subtype
  br i1 %t237, label %L196, label %L197, !prof !0
L196:
  br label %L158  ; array bound outside target index subtype
L197:
  %a.data.238 = extractvalue {ptr, ptr} %fat.221, 0
  %a.bounds.239 = extractvalue {ptr, ptr} %fat.221, 1
  %a1.first.addr.240 = getelementptr inbounds i32, ptr %a.bounds.239, i32 0
  %a1.first.241 = load i32, ptr %a1.first.addr.240
  %a1.last.addr.242 = getelementptr inbounds i32, ptr %a.bounds.239, i32 1
  %a1.last.243 = load i32, ptr %a1.last.addr.242
  %t244 = sext i32 %a1.first.241 to i64
  %t245 = sext i32 %a1.last.243 to i64
  %t246 = sub i64 %t245, %t244
  %t247 = add i64 %t246, 1
  %t248 = icmp sgt i64 %t244, %t245
  %t249 = select i1 %t248, i64 0, i64 %t247
  %t250 = mul i64 %t249, 1
  %a.block.bytes = add i64 %t250, 8  ; bounds and elements together
  %a.bounds.252 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.253 = getelementptr i8, ptr %a.bounds.252, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.252, ptr %a.bounds.239, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.253, ptr %a.data.238, i64 %t250, i1 false)
  %fat.data.254 = insertvalue {ptr, ptr} undef, ptr %a.data.253, 0
  %fat.255 = insertvalue {ptr, ptr} %fat.data.254, ptr %a.bounds.252, 1
  ret {ptr, ptr} %fat.255
}


; ============================================================
; PROCEDURE Put (nested)
  ; [sparrow-encoding.adb:85:7]
; ============================================================
define internal void @put_s11998(ptr %__parent_frame, i32 %p0) {
entry:
  %code_s11999 = alloca i32
  %__frame.source_s11995 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.result_s11996 = getelementptr i8, ptr %__parent_frame, i64 16
  %__frame.last_s11997 = getelementptr i8, ptr %__parent_frame, i64 32
  store i32 %p0, ptr %code_s11999
  ; [sparrow-encoding.adb:87:10]
  ; ASSIGN Last :=
  %t5 = load i32, ptr %__frame.last_s11997
  %t6 = add i32 0, 1
  %t8 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t5, i32 %t6)
  %t9 = extractvalue {i32, i1} %t8, 0
  %t10 = extractvalue {i32, i1} %t8, 1
  br i1 %t10, label %L200, label %L201, !prof !0
L200:
  br label %L202
L202:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; arithmetic overflow
  unreachable
L201:
  %t15 = icmp sge i32 %t9, 0
  %t16 = icmp sle i32 %t9, 2147483647
  %t17 = and i1 %t15, %t16
  br i1 %t17, label %L204, label %L203, !prof !1
L203:
  br label %L202  ; bound check
L204:
  store i32 %t9, ptr %__frame.last_s11997  ; assignment
  ; [sparrow-encoding.adb:88:10]
  ; ASSIGN indexed/slice :=
  %t18 = load {ptr, ptr}, ptr %__frame.result_s11996
  %a.data = extractvalue {ptr, ptr} %t18, 0
  %a.bounds = extractvalue {ptr, ptr} %t18, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = load i32, ptr %__frame.last_s11997
  %a.last = sext i32 %t25 to i64
  %t27 = sext i32 %a1.first to i64
  %t28 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t27  ; index - first
  %t30 = sub i64 %t28, %t27
  %t31 = add i64 %t30, 1
  %t32 = icmp slt i64 %t31, 1
  %index.room = select i1 %t32, i64 0, i64 %t31  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L205, label %L206, !prof !0
L205:
  br label %L202  ; index check failed
L206:
  %t35 = sext i32 %t25 to i64
  %t36 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t35, %t36  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t40 = load i32, ptr %code_s11999, !range !7
  %t41 = icmp slt i32 %t40, 0
  br i1 %t41, label %L209, label %L207, !prof !0
L207:
  %t42 = icmp sgt i32 %t40, 255
  br i1 %t42, label %L209, label %L208, !prof !0
L209:
  br label %L202  ; 'VAL
L208:
  %t43 = trunc i32 %t40 to i8
  %t46 = zext i8 %t43 to i32
  %t47 = icmp sge i32 %t46, 0
  %t48 = icmp sle i32 %t46, 255
  %t49 = and i1 %t47, %t48
  br i1 %t49, label %L211, label %L210, !prof !1
L210:
  br label %L202  ; bound check
L211:
  store i8 %t43, ptr %a.elt.addr  ; assignment
  ret void
}


; ============================================================
; FUNCTION Encode_Latin_1
  ; [sparrow-encoding.adb:124:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__encode_latin_1_s2709313561({ptr, ptr} %p0) {
entry:
  %source_s12003 = alloca {ptr, ptr}
  %result_s12004 = alloca {ptr, ptr}
  %t53 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.76 = alloca [2 x i32]  ; bounds for 1 dims
  %last_s12005 = alloca i32
  %index_s12006 = alloca i32  ; loop parameter
  %code_s12007 = alloca i32
  %a.bounds.slot.280 = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %source_s12003
  ; [sparrow-encoding.adb:125:7]
  ; VAR Result : {ptr, ptr}
  %t5 = add i32 0, 2
  %t7 = load {ptr, ptr}, ptr %source_s12003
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
  %t21 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t20, i64 %t18)
  %t22 = extractvalue {i64, i1} %t21, 0
  %t23 = extractvalue {i64, i1} %t21, 1
  br i1 %t23, label %L214, label %L215, !prof !0
L214:
  br label %L216
L216:
  %t24 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t24)  ; arithmetic overflow
  unreachable
L215:
  %t26 = trunc i64 %t22 to i32
  %t29 = icmp slt i32 1, 1
  %t30 = icmp sgt i32 %t26, 2147483647
  %t31 = or i1 %t29, %t30
  %t32 = icmp sle i32 1, %t26
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L217, label %L218, !prof !0
L217:
  br label %L216  ; index range not compatible with index subtype
L218:
  %t35 = trunc i64 %t22 to i32
  %t36 = sext i32 1 to i64
  %t37 = sext i32 %t35 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = mul i64 %t41, 1
  %t43 = icmp slt i64 %t42, 0
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = icmp ugt i64 %t44, 2147483647
  br i1 %t45, label %L219, label %L220, !prof !0
L219:
  br label %L221
L221:
  %t46 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t46)  ; aggregate size exceeds INTEGER range
  unreachable
L220:
  %stack.now.47 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.48 = ptrtoint ptr %stack.now.47 to i64
  %frame.reaches = sub i64 %stack.now.addr.48, %t44  ; where this frame reaches
  %stack.floor.50 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.51 = icmp ugt i64 %frame.reaches, %stack.floor.50
  br i1 %stack.fits.51, label %L223, label %L222, !prof !1  ; stack extent probe
L222:
  call void @__ada_stack_check(i64 %t44)  ; storage exhaustion check
  br label %L223
L223:
  %t52 = alloca i8, i64 %t44, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t52)
  %t54 = icmp sgt i32 1, %t35
  br i1 %t54, label %L227, label %L224, !prof !5  ; -> loop.exit / loop.init
L224:
  store i32 1, ptr %t53
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L225
L225:
  %t56 = load i32, ptr %t53
  %t57 = sub i32 %t56, 1
  %t58 = add i8 0, 32
  %t61 = zext i8 %t58 to i32
  %t62 = icmp sge i32 %t61, 0
  %t63 = icmp sle i32 %t61, 255
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L229, label %L228, !prof !1
L228:
  br label %L216  ; bound check
L229:
  %t65 = getelementptr i8, ptr %t52, i32 %t57
  store i8 %t58, ptr %t65
  br label %L226
L226:
  %t66 = icmp eq i32 %t56, %t35
  br i1 %t66, label %L227, label %L230  ; -> loop.exit / loop.inc
L230:
  %t67 = add nsw i32 %t56, 1
  store i32 %t67, ptr %t53
  br label %L225
L227:
  %a1.first.addr.69 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.69
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t35, ptr %a1.last.addr.70
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t52, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t75 = trunc i64 %t22 to i32
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.slot.76, i32 0
  store i32 1, ptr %a1.first.addr.77
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.slot.76, i32 1
  store i32 %t75, ptr %a1.last.addr.78
  %fat.data.79 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.80 = insertvalue {ptr, ptr} %fat.data.79, ptr %a.bounds.slot.76, 1
  store {ptr, ptr} %fat.80, ptr %result_s12004
  ; [sparrow-encoding.adb:126:7]
  ; VAR Last : i32
  %t81 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t81, ptr %last_s12005
  ; [sparrow-encoding.adb:128:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t82 = load {ptr, ptr}, ptr %source_s12003
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %a1.first.85, %a1.last.87
  br i1 %Index.range.null, label %L234, label %L231, !prof !5  ; -> loop.exit / loop.init
L231:
  store i32 %a1.first.85, ptr %index_s12006
  %iteration.mark.89 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L232
L232:
  %t90 = load i32, ptr %index_s12006
  ; [sparrow-encoding.adb:129:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:130:13]
  ; CONST Code : i32
  ; apply Source (symbol)
  %t92 = load {ptr, ptr}, ptr %source_s12003
  %a.data.93 = extractvalue {ptr, ptr} %t92, 0
  %a.bounds.94 = extractvalue {ptr, ptr} %t92, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %a1.last.addr.97 = getelementptr inbounds i32, ptr %a.bounds.94, i32 1
  %a1.last.98 = load i32, ptr %a1.last.addr.97
  %t99 = load i32, ptr %index_s12006, !range !8
  %t100 = sext i32 %t99 to i64
  %t101 = sext i32 %a1.first.96 to i64
  %elt.offset = sub nsw i64 %t100, %t101  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.93, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t105 = zext i8 %a.elt to i32
  %t108 = icmp sge i32 %t105, 0
  %t109 = icmp sle i32 %t105, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L236, label %L235, !prof !1
L235:
  br label %L216  ; bound check
L236:
  store i32 %t105, ptr %code_s12007
  ; [sparrow-encoding.adb:132:13]
  ; IF statement
  ; -- evaluate condition
  %t111 = load i32, ptr %code_s12007, !range !7
  %t112 = add i32 0, 128
  %t113 = icmp slt i32 %t111, %t112
  %t114 = zext i1 %t113 to i8
  %t115 = icmp ne i8 %t114, 0
  br i1 %t115, label %L238, label %L239  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L238:
  ; [sparrow-encoding.adb:133:16]
  ; ASSIGN Last :=
  %t116 = load i32, ptr %last_s12005, !range !7
  %t117 = add i32 0, 1
  %t119 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t116, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L240, label %L241, !prof !0
L240:
  br label %L216  ; arithmetic overflow
L241:
  %t125 = icmp sge i32 %t120, 0
  %t126 = icmp sle i32 %t120, 2147483647
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L243, label %L242, !prof !1
L242:
  br label %L216  ; bound check
L243:
  store i32 %t120, ptr %last_s12005  ; assignment
  ; [sparrow-encoding.adb:134:16]
  ; ASSIGN indexed/slice :=
  %t128 = load {ptr, ptr}, ptr %result_s12004
  %a.data.129 = extractvalue {ptr, ptr} %t128, 0
  %a.bounds.130 = extractvalue {ptr, ptr} %t128, 1
  %a1.first.addr.131 = getelementptr inbounds i32, ptr %a.bounds.130, i32 0
  %a1.first.132 = load i32, ptr %a1.first.addr.131
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.130, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = load i32, ptr %last_s12005, !range !7
  %a.last = sext i32 %t135 to i64
  %t137 = sext i32 %a1.first.132 to i64
  %t138 = sext i32 %a1.last.134 to i64
  %index.offset = sub i64 %a.last, %t137  ; index - first
  %t140 = sub i64 %t138, %t137
  %t141 = add i64 %t140, 1
  %t142 = icmp slt i64 %t141, 1
  %index.room = select i1 %t142, i64 0, i64 %t141  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L244, label %L245, !prof !0
L244:
  br label %L216  ; index check failed
L245:
  %t145 = sext i32 %t135 to i64
  %t146 = sext i32 %a1.first.132 to i64
  %elt.offset.147 = sub nsw i64 %t145, %t146  ; index - A'FIRST
  %a.elt.addr.148 = getelementptr inbounds i8, ptr %a.data.129, i64 %elt.offset.147  ; &A (I)
  ; apply Source (symbol)
  %t149 = load {ptr, ptr}, ptr %source_s12003
  %a.data.150 = extractvalue {ptr, ptr} %t149, 0
  %a.bounds.151 = extractvalue {ptr, ptr} %t149, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = load i32, ptr %index_s12006, !range !8
  %t157 = sext i32 %t156 to i64
  %t158 = sext i32 %a1.first.153 to i64
  %elt.offset.159 = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr.160 = getelementptr inbounds i8, ptr %a.data.150, i64 %elt.offset.159  ; &A (I)
  %a.elt.161 = load i8, ptr %a.elt.addr.160  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.161, ptr %a.elt.addr.148  ; assignment
  br label %L237
L239:
  ; -- ELSE branch
  ; [sparrow-encoding.adb:136:16]
  ; ASSIGN indexed/slice :=
  %t162 = load {ptr, ptr}, ptr %result_s12004
  %a.data.163 = extractvalue {ptr, ptr} %t162, 0
  %a.bounds.164 = extractvalue {ptr, ptr} %t162, 1
  %a1.first.addr.165 = getelementptr inbounds i32, ptr %a.bounds.164, i32 0
  %a1.first.166 = load i32, ptr %a1.first.addr.165
  %a1.last.addr.167 = getelementptr inbounds i32, ptr %a.bounds.164, i32 1
  %a1.last.168 = load i32, ptr %a1.last.addr.167
  %t169 = load i32, ptr %last_s12005, !range !7
  %t170 = add i32 0, 1
  %t172 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t169, i32 %t170)
  %t173 = extractvalue {i32, i1} %t172, 0
  %t174 = extractvalue {i32, i1} %t172, 1
  br i1 %t174, label %L246, label %L247, !prof !0
L246:
  br label %L216  ; arithmetic overflow
L247:
  %a.last.175 = sext i32 %t173 to i64
  %t176 = sext i32 %a1.first.166 to i64
  %t177 = sext i32 %a1.last.168 to i64
  %index.offset.178 = sub i64 %a.last.175, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room.182 = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside.183 = icmp uge i64 %index.offset.178, %index.room.182
  br i1 %index.outside.183, label %L248, label %L249, !prof !0
L248:
  br label %L216  ; index check failed
L249:
  %t184 = sext i32 %t173 to i64
  %t185 = sext i32 %a1.first.166 to i64
  %elt.offset.186 = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr.187 = getelementptr inbounds i8, ptr %a.data.163, i64 %elt.offset.186  ; &A (I)
  %t189 = add i32 0, 192
  %t190 = load i32, ptr %code_s12007, !range !7
  %t191 = add i32 0, 64
  %t192 = udiv i32 %t190, %t191
  %t194 = add nsw i32 %t189, %t192  ; wrapping here is erroneous or impossible
  %t195 = icmp slt i32 %t194, 0
  br i1 %t195, label %L252, label %L250, !prof !0
L250:
  %t196 = icmp sgt i32 %t194, 255
  br i1 %t196, label %L252, label %L251, !prof !0
L252:
  br label %L216  ; 'VAL
L251:
  %t197 = trunc i32 %t194 to i8
  %t200 = zext i8 %t197 to i32
  %t201 = icmp sge i32 %t200, 0
  %t202 = icmp sle i32 %t200, 255
  %t203 = and i1 %t201, %t202
  br i1 %t203, label %L254, label %L253, !prof !1
L253:
  br label %L216  ; bound check
L254:
  store i8 %t197, ptr %a.elt.addr.187  ; assignment
  ; [sparrow-encoding.adb:137:16]
  ; ASSIGN indexed/slice :=
  %t204 = load {ptr, ptr}, ptr %result_s12004
  %a.data.205 = extractvalue {ptr, ptr} %t204, 0
  %a.bounds.206 = extractvalue {ptr, ptr} %t204, 1
  %a1.first.addr.207 = getelementptr inbounds i32, ptr %a.bounds.206, i32 0
  %a1.first.208 = load i32, ptr %a1.first.addr.207
  %a1.last.addr.209 = getelementptr inbounds i32, ptr %a.bounds.206, i32 1
  %a1.last.210 = load i32, ptr %a1.last.addr.209
  %t211 = load i32, ptr %last_s12005, !range !7
  %t212 = add i32 0, 2
  %t214 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t211, i32 %t212)
  %t215 = extractvalue {i32, i1} %t214, 0
  %t216 = extractvalue {i32, i1} %t214, 1
  br i1 %t216, label %L255, label %L256, !prof !0
L255:
  br label %L216  ; arithmetic overflow
L256:
  %a.last.217 = sext i32 %t215 to i64
  %t218 = sext i32 %a1.first.208 to i64
  %t219 = sext i32 %a1.last.210 to i64
  %index.offset.220 = sub i64 %a.last.217, %t218  ; index - first
  %t221 = sub i64 %t219, %t218
  %t222 = add i64 %t221, 1
  %t223 = icmp slt i64 %t222, 1
  %index.room.224 = select i1 %t223, i64 0, i64 %t222  ; the elements
  %index.outside.225 = icmp uge i64 %index.offset.220, %index.room.224
  br i1 %index.outside.225, label %L257, label %L258, !prof !0
L257:
  br label %L216  ; index check failed
L258:
  %t226 = sext i32 %t215 to i64
  %t227 = sext i32 %a1.first.208 to i64
  %elt.offset.228 = sub nsw i64 %t226, %t227  ; index - A'FIRST
  %a.elt.addr.229 = getelementptr inbounds i8, ptr %a.data.205, i64 %elt.offset.228  ; &A (I)
  %t231 = add i32 0, 128
  %t232 = load i32, ptr %code_s12007, !range !7
  %t233 = add i32 0, 64
  %t234 = and i32 %t232, 63  ; mod a power of two
  %t236 = add nsw i32 %t231, %t234  ; wrapping here is erroneous or impossible
  %t237 = icmp slt i32 %t236, 0
  br i1 %t237, label %L261, label %L259, !prof !0
L259:
  %t238 = icmp sgt i32 %t236, 255
  br i1 %t238, label %L261, label %L260, !prof !0
L261:
  br label %L216  ; 'VAL
L260:
  %t239 = trunc i32 %t236 to i8
  %t242 = zext i8 %t239 to i32
  %t243 = icmp sge i32 %t242, 0
  %t244 = icmp sle i32 %t242, 255
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L263, label %L262, !prof !1
L262:
  br label %L216  ; bound check
L263:
  store i8 %t239, ptr %a.elt.addr.229  ; assignment
  ; [sparrow-encoding.adb:138:16]
  ; ASSIGN Last :=
  %t246 = load i32, ptr %last_s12005, !range !7
  %t247 = add i32 0, 2
  %t249 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t246, i32 %t247)
  %t250 = extractvalue {i32, i1} %t249, 0
  %t251 = extractvalue {i32, i1} %t249, 1
  br i1 %t251, label %L264, label %L265, !prof !0
L264:
  br label %L216  ; arithmetic overflow
L265:
  %t255 = icmp sge i32 %t250, 0
  %t256 = icmp sle i32 %t250, 2147483647
  %t257 = and i1 %t255, %t256
  br i1 %t257, label %L267, label %L266, !prof !1
L266:
  br label %L216  ; bound check
L267:
  store i32 %t250, ptr %last_s12005  ; assignment
  br label %L237
  ; -- END IF
L237:
  br label %L233
L233:
  %Index.at.last = icmp eq i32 %t90, %a1.last.87
  br i1 %Index.at.last, label %L234, label %L268  ; -> loop.exit / loop.inc
L268:
  %t259 = add nsw i32 %t90, 1
  store i32 %t259, ptr %index_s12006
  br label %L232
L234:
  ; [sparrow-encoding.adb:144:7]
  ; RETURN from Encode_Latin_1
  ; apply Str_UTF8 (type conversion)
  ; apply Result (symbol)
  %t260 = load {ptr, ptr}, ptr %result_s12004
  %a.data.261 = extractvalue {ptr, ptr} %t260, 0
  %a.bounds.262 = extractvalue {ptr, ptr} %t260, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t267 = add i32 0, 1
  %t268 = load i32, ptr %last_s12005, !range !7
  %t269 = icmp slt i32 %t267, %a1.first.264
  %t270 = icmp sgt i32 %t267, %a1.last.266
  %t271 = or i1 %t269, %t270
  %t272 = icmp slt i32 %t268, %a1.first.264
  %t273 = or i1 %t271, %t272
  %t274 = icmp sgt i32 %t268, %a1.last.266
  %t275 = or i1 %t273, %t274
  %t276 = icmp sle i32 %t267, %t268
  %t277 = and i1 %t275, %t276
  br i1 %t277, label %L269, label %L270, !prof !0
L269:
  br label %L216  ; slice bound outside array
L270:
  %t278 = sub i32 %t267, %a1.first.264
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.261, i32 %t278  ; &A (slice'FIRST)
  %a1.first.addr.281 = getelementptr inbounds i32, ptr %a.bounds.slot.280, i32 0
  store i32 %t267, ptr %a1.first.addr.281
  %a1.last.addr.282 = getelementptr inbounds i32, ptr %a.bounds.slot.280, i32 1
  store i32 %t268, ptr %a1.last.addr.282
  %fat.data.283 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.284 = insertvalue {ptr, ptr} %fat.data.283, ptr %a.bounds.slot.280, 1
  %a.bounds.285 = extractvalue {ptr, ptr} %fat.284, 1
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.285, i32 0
  %a1.first.287 = load i32, ptr %a1.first.addr.286
  %a1.last.addr.288 = getelementptr inbounds i32, ptr %a.bounds.285, i32 1
  %a1.last.289 = load i32, ptr %a1.last.addr.288
  %t292 = icmp sle i32 %a1.first.287, %a1.last.289
  %t293 = icmp slt i32 %a1.first.287, 1
  %t294 = icmp sgt i32 %a1.first.287, 2147483647
  %t295 = or i1 %t293, %t294  ; low bound outside index subtype
  %t296 = icmp slt i32 %a1.last.289, 1
  %t297 = icmp sgt i32 %a1.last.289, 2147483647
  %t298 = or i1 %t296, %t297  ; high bound outside index subtype
  %t299 = or i1 %t295, %t298
  %t300 = and i1 %t292, %t299  ; non-null dim bound outside index subtype
  br i1 %t300, label %L271, label %L272, !prof !0
L271:
  br label %L216  ; array bound outside target index subtype
L272:
  %a.data.301 = extractvalue {ptr, ptr} %fat.284, 0
  %a.bounds.302 = extractvalue {ptr, ptr} %fat.284, 1
  %a1.first.addr.303 = getelementptr inbounds i32, ptr %a.bounds.302, i32 0
  %a1.first.304 = load i32, ptr %a1.first.addr.303
  %a1.last.addr.305 = getelementptr inbounds i32, ptr %a.bounds.302, i32 1
  %a1.last.306 = load i32, ptr %a1.last.addr.305
  %t307 = sext i32 %a1.first.304 to i64
  %t308 = sext i32 %a1.last.306 to i64
  %t309 = sub i64 %t308, %t307
  %t310 = add i64 %t309, 1
  %t311 = icmp sgt i64 %t307, %t308
  %t312 = select i1 %t311, i64 0, i64 %t310
  %t313 = mul i64 %t312, 1
  %a.block.bytes = add i64 %t313, 8  ; bounds and elements together
  %a.bounds.315 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.316 = getelementptr i8, ptr %a.bounds.315, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.315, ptr %a.bounds.302, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.316, ptr %a.data.301, i64 %t313, i1 false)
  %fat.data.317 = insertvalue {ptr, ptr} undef, ptr %a.data.316, 0
  %fat.318 = insertvalue {ptr, ptr} %fat.data.317, ptr %a.bounds.315, 1
  ret {ptr, ptr} %fat.318
}


; ============================================================
; PROCEDURE Decode_Latin_1
  ; [sparrow-encoding.adb:151:4]
; ============================================================
define void @sparrow__encoding__decode_latin_1_s4118059809({ptr, ptr} %p0, ptr nonnull noalias nocapture %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3) {
entry:
  %source_s12008 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %next_s12012 = alloca i32
  %t30 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %lead_s12013 = alloca i32
  store {ptr, ptr} %p0, ptr %source_s12008
  %into_s12009 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12010 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s12011 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-encoding.adb:152:7]
  ; VAR Next : i32
  %t8 = load {ptr, ptr}, ptr %source_s12008
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %next_s12012
  ; [sparrow-encoding.adb:154:7]
  ; ASSIGN Into :=
  %t12 = load {ptr, ptr}, ptr %into_s12009
  %a.bounds.13 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.14 = getelementptr inbounds i32, ptr %a.bounds.13, i32 0
  %a1.first.15 = load i32, ptr %a1.first.addr.14
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.13, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first.15 to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = mul i64 %t23, 1
  %t25 = icmp slt i64 %t24, 0
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = icmp ugt i64 %t26, 2147483647
  br i1 %t27, label %L275, label %L276, !prof !0
L275:
  br label %L277
L277:
  %t28 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t28)  ; aggregate size exceeds INTEGER range
  unreachable
L276:
  %t29 = call ptr @__ada_sec_stack_alloc(i64 %t26)  ; an actual too large to trust to the stack
  %t31 = icmp sgt i32 %a1.first.15, %a1.last
  br i1 %t31, label %L281, label %L278, !prof !5  ; -> loop.exit / loop.init
L278:
  store i32 %a1.first.15, ptr %t30
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L279
L279:
  %t33 = load i32, ptr %t30
  %t34 = sub i32 %t33, %a1.first.15
  %t35 = add i8 0, 32
  %t38 = zext i8 %t35 to i32
  %t39 = icmp sge i32 %t38, 0
  %t40 = icmp sle i32 %t38, 255
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L283, label %L282, !prof !1
L282:
  br label %L284
L284:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; bound check
  unreachable
L283:
  %t43 = getelementptr i8, ptr %t29, i32 %t34
  store i8 %t35, ptr %t43
  br label %L280
L280:
  %t44 = icmp eq i32 %t33, %a1.last
  br i1 %t44, label %L281, label %L285  ; -> loop.exit / loop.inc
L285:
  %t45 = add nsw i32 %t33, 1
  store i32 %t45, ptr %t30
  br label %L279
L281:
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.15, ptr %a1.first.addr.47
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.48
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = sext i32 %a1.first.54 to i64
  %t58 = sext i32 %a1.last.56 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = icmp slt i64 %t62, 0
  %t64 = select i1 %t63, i64 0, i64 %t62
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
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t90 = sext i32 %a1.first.87 to i64
  %t91 = sext i32 %a1.last.89 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = icmp ne i64 %t85, 0
  %t107 = icmp ne i64 %t105, 0
  %t108 = or i1 %t106, %t107
  %t109 = icmp ne i64 %t75, %t95
  %t110 = and i1 %t109, %t108
  br i1 %t110, label %L286, label %L287, !prof !0
L286:
  br label %L284  ; length check failed
L287:
  %a.data.111 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.111, i64 %t64, i1 false)
  ; [sparrow-encoding.adb:155:7]
  ; ASSIGN Last :=
  %t113 = load {ptr, ptr}, ptr %into_s12009
  %a.bounds.114 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %t117 = add i32 0, 1
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.116, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L288, label %L289, !prof !0
L288:
  br label %L284  ; arithmetic overflow
L289:
  %t125 = icmp sge i32 %t120, 0
  %t126 = icmp sle i32 %t120, 2147483647
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L291, label %L290, !prof !1
L290:
  br label %L284  ; bound check
L291:
  store i32 %t120, ptr %last_s12010  ; assignment
  ; [sparrow-encoding.adb:156:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12011  ; assignment
  ; [sparrow-encoding.adb:157:7]
  ; IF statement
  ; -- evaluate condition
  %t131 = load {ptr, ptr}, ptr %source_s12008
  %a.bounds.132 = extractvalue {ptr, ptr} %t131, 1
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = add i32 0, 2147483647  ; Last'LAST
  %t136 = icmp eq i32 %a1.last.134, %t135
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L293, label %L294  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L293:
  ; [sparrow-encoding.adb:158:10]
  ; RETURN from Decode_Latin_1
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L294:
  br label %L292
  ; -- END IF
L292:
  ; [sparrow-encoding.adb:161:7]
  ; LOOP (anonymous)
  %iteration.mark.140 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L295
  ; -- loop header (L295)
L295:
  ; -- WHILE condition
  %t141 = load i32, ptr %next_s12012
  %t143 = load {ptr, ptr}, ptr %source_s12008
  %a.bounds.144 = extractvalue {ptr, ptr} %t143, 1
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = icmp sle i32 %t141, %a1.last.146
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br i1 %t149, label %L296, label %L297  ; WHILE cond -> body/exit
  ; -- loop body (L296)
L296:
  ; [sparrow-encoding.adb:163:10]
  ; IF statement
  ; -- evaluate condition
  %t150 = load i32, ptr %last_s12010, !range !7
  %t152 = load {ptr, ptr}, ptr %into_s12009
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp sge i32 %t150, %a1.last.155
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L299, label %L300  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L299:
  ; [sparrow-encoding.adb:164:13]
  ; RETURN from Decode_Latin_1
  %ss.mark.held.159 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.159)  ; leaving every secondary stack master
  ret void
L300:
  br label %L298
  ; -- END IF
L298:
  ; [sparrow-encoding.adb:167:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:168:13]
  ; CONST Lead : i32
  ; apply Source (symbol)
  %t161 = load {ptr, ptr}, ptr %source_s12008
  %a.data.162 = extractvalue {ptr, ptr} %t161, 0
  %a.bounds.163 = extractvalue {ptr, ptr} %t161, 1
  %a1.first.addr.164 = getelementptr inbounds i32, ptr %a.bounds.163, i32 0
  %a1.first.165 = load i32, ptr %a1.first.addr.164
  %a1.last.addr.166 = getelementptr inbounds i32, ptr %a.bounds.163, i32 1
  %a1.last.167 = load i32, ptr %a1.last.addr.166
  %t168 = load i32, ptr %next_s12012
  %a.last = sext i32 %t168 to i64
  %t170 = sext i32 %a1.first.165 to i64
  %t171 = sext i32 %a1.last.167 to i64
  %index.offset = sub i64 %a.last, %t170  ; index - first
  %t173 = sub i64 %t171, %t170
  %t174 = add i64 %t173, 1
  %t175 = icmp slt i64 %t174, 1
  %index.room = select i1 %t175, i64 0, i64 %t174  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L301, label %L302, !prof !0
L301:
  br label %L284  ; index check failed
L302:
  %t178 = sext i32 %t168 to i64
  %t179 = sext i32 %a1.first.165 to i64
  %elt.offset = sub nsw i64 %t178, %t179  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.162, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t183 = zext i8 %a.elt to i32
  %t186 = icmp sge i32 %t183, 0
  %t187 = icmp sle i32 %t183, 2147483647
  %t188 = and i1 %t186, %t187
  br i1 %t188, label %L304, label %L303, !prof !1
L303:
  br label %L284  ; bound check
L304:
  store i32 %t183, ptr %lead_s12013
  ; [sparrow-encoding.adb:170:13]
  ; IF statement
  ; -- evaluate condition
  %t189 = load i32, ptr %lead_s12013, !range !7
  %t190 = add i32 0, 128
  %t191 = icmp slt i32 %t189, %t190
  %t192 = zext i1 %t191 to i8
  %t193 = icmp ne i8 %t192, 0
  br i1 %t193, label %L306, label %L307  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L306:
  ; [sparrow-encoding.adb:171:16]
  ; ASSIGN Last :=
  %t194 = load i32, ptr %last_s12010, !range !7
  %t195 = add i32 0, 1
  %t197 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t194, i32 %t195)
  %t198 = extractvalue {i32, i1} %t197, 0
  %t199 = extractvalue {i32, i1} %t197, 1
  br i1 %t199, label %L308, label %L309, !prof !0
L308:
  br label %L284  ; arithmetic overflow
L309:
  %t203 = icmp sge i32 %t198, 0
  %t204 = icmp sle i32 %t198, 2147483647
  %t205 = and i1 %t203, %t204
  br i1 %t205, label %L311, label %L310, !prof !1
L310:
  br label %L284  ; bound check
L311:
  store i32 %t198, ptr %last_s12010  ; assignment
  ; [sparrow-encoding.adb:172:16]
  ; ASSIGN indexed/slice :=
  %t206 = load {ptr, ptr}, ptr %into_s12009
  %a.data.207 = extractvalue {ptr, ptr} %t206, 0
  %a.bounds.208 = extractvalue {ptr, ptr} %t206, 1
  %a1.first.addr.209 = getelementptr inbounds i32, ptr %a.bounds.208, i32 0
  %a1.first.210 = load i32, ptr %a1.first.addr.209
  %a1.last.addr.211 = getelementptr inbounds i32, ptr %a.bounds.208, i32 1
  %a1.last.212 = load i32, ptr %a1.last.addr.211
  %t213 = load i32, ptr %last_s12010, !range !7
  %a.last.214 = sext i32 %t213 to i64
  %t215 = sext i32 %a1.first.210 to i64
  %t216 = sext i32 %a1.last.212 to i64
  %index.offset.217 = sub i64 %a.last.214, %t215  ; index - first
  %t218 = sub i64 %t216, %t215
  %t219 = add i64 %t218, 1
  %t220 = icmp slt i64 %t219, 1
  %index.room.221 = select i1 %t220, i64 0, i64 %t219  ; the elements
  %index.outside.222 = icmp uge i64 %index.offset.217, %index.room.221
  br i1 %index.outside.222, label %L312, label %L313, !prof !0
L312:
  br label %L284  ; index check failed
L313:
  %t223 = sext i32 %t213 to i64
  %t224 = sext i32 %a1.first.210 to i64
  %elt.offset.225 = sub nsw i64 %t223, %t224  ; index - A'FIRST
  %a.elt.addr.226 = getelementptr inbounds i8, ptr %a.data.207, i64 %elt.offset.225  ; &A (I)
  %t228 = load i32, ptr %lead_s12013, !range !7
  %t229 = icmp slt i32 %t228, 0
  br i1 %t229, label %L316, label %L314, !prof !0
L314:
  %t230 = icmp sgt i32 %t228, 255
  br i1 %t230, label %L316, label %L315, !prof !0
L316:
  br label %L284  ; 'VAL
L315:
  %t231 = trunc i32 %t228 to i8
  %t234 = zext i8 %t231 to i32
  %t235 = icmp sge i32 %t234, 0
  %t236 = icmp sle i32 %t234, 255
  %t237 = and i1 %t235, %t236
  br i1 %t237, label %L318, label %L317, !prof !1
L317:
  br label %L284  ; bound check
L318:
  store i8 %t231, ptr %a.elt.addr.226  ; assignment
  ; [sparrow-encoding.adb:173:16]
  ; ASSIGN Next :=
  %t238 = load i32, ptr %next_s12012
  %t239 = add i32 0, 1
  %t241 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t238, i32 %t239)
  %t242 = extractvalue {i32, i1} %t241, 0
  %t243 = extractvalue {i32, i1} %t241, 1
  br i1 %t243, label %L319, label %L320, !prof !0
L319:
  br label %L284  ; arithmetic overflow
L320:
  store i32 %t242, ptr %next_s12012  ; assignment
  br label %L305

  ; -- ELSIF #1
  ; [sparrow-encoding.adb:174:13]
L307:
  %t245 = load i32, ptr %lead_s12013, !range !7
  %t246 = add i32 0, 194
  %t247 = add i32 0, 195
  %t248 = icmp sge i32 %t245, %t246
  %t249 = icmp sle i32 %t245, %t247
  %t250 = and i1 %t248, %t249
  %t251 = zext i1 %t250 to i8
  %t252 = icmp ne i8 %t251, 0
  br label %Landthen_check323
Landthen_check323:
  br i1 %t252, label %Landthen_right321, label %Landthen_done322
Landthen_right321:
  %t253 = load i32, ptr %next_s12012
  %t255 = load {ptr, ptr}, ptr %source_s12008
  %a.bounds.256 = extractvalue {ptr, ptr} %t255, 1
  %a1.last.addr.257 = getelementptr inbounds i32, ptr %a.bounds.256, i32 1
  %a1.last.258 = load i32, ptr %a1.last.addr.257
  %t259 = icmp slt i32 %t253, %a1.last.258
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br label %Landthen_merge324
Landthen_merge324:
  br label %Landthen_done322
Landthen_done322:
  %t262 = phi i1 [ false, %Landthen_check323 ], [ %t261, %Landthen_merge324 ]
  %t263 = zext i1 %t262 to i8
  %t264 = icmp ne i8 %t263, 0
  br label %Landthen_check327
Landthen_check327:
  br i1 %t264, label %Landthen_right325, label %Landthen_done326
Landthen_right325:
  ; apply Source (symbol)
  %t266 = load {ptr, ptr}, ptr %source_s12008
  %a.data.267 = extractvalue {ptr, ptr} %t266, 0
  %a.bounds.268 = extractvalue {ptr, ptr} %t266, 1
  %a1.first.addr.269 = getelementptr inbounds i32, ptr %a.bounds.268, i32 0
  %a1.first.270 = load i32, ptr %a1.first.addr.269
  %a1.last.addr.271 = getelementptr inbounds i32, ptr %a.bounds.268, i32 1
  %a1.last.272 = load i32, ptr %a1.last.addr.271
  %t273 = load i32, ptr %next_s12012
  %t274 = add i32 0, 1
  %t276 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t273, i32 %t274)
  %t277 = extractvalue {i32, i1} %t276, 0
  %t278 = extractvalue {i32, i1} %t276, 1
  br i1 %t278, label %L328, label %L329, !prof !0
L328:
  br label %L284  ; arithmetic overflow
L329:
  %a.last.279 = sext i32 %t277 to i64
  %t280 = sext i32 %a1.first.270 to i64
  %t281 = sext i32 %a1.last.272 to i64
  %index.offset.282 = sub i64 %a.last.279, %t280  ; index - first
  %t283 = sub i64 %t281, %t280
  %t284 = add i64 %t283, 1
  %t285 = icmp slt i64 %t284, 1
  %index.room.286 = select i1 %t285, i64 0, i64 %t284  ; the elements
  %index.outside.287 = icmp uge i64 %index.offset.282, %index.room.286
  br i1 %index.outside.287, label %L330, label %L331, !prof !0
L330:
  br label %L284  ; index check failed
L331:
  %t288 = sext i32 %t277 to i64
  %t289 = sext i32 %a1.first.270 to i64
  %elt.offset.290 = sub nsw i64 %t288, %t289  ; index - A'FIRST
  %a.elt.addr.291 = getelementptr inbounds i8, ptr %a.data.267, i64 %elt.offset.290  ; &A (I)
  %a.elt.292 = load i8, ptr %a.elt.addr.291  ; A (I)
  %t293 = zext i8 %a.elt.292 to i32
  %t294 = add i32 0, 128
  %t295 = add i32 0, 191
  %t296 = icmp sge i32 %t293, %t294
  %t297 = icmp sle i32 %t293, %t295
  %t298 = and i1 %t296, %t297
  %t299 = zext i1 %t298 to i8
  %t300 = icmp ne i8 %t299, 0
  br label %Landthen_merge332
Landthen_merge332:
  br label %Landthen_done326
Landthen_done326:
  %t301 = phi i1 [ false, %Landthen_check327 ], [ %t300, %Landthen_merge332 ]
  %t302 = zext i1 %t301 to i8
  %t303 = icmp ne i8 %t302, 0
  br i1 %t303, label %L333, label %L334  ; ELSIF cond
L333:
  ; [sparrow-encoding.adb:178:16]
  ; ASSIGN Last :=
  %t304 = load i32, ptr %last_s12010, !range !7
  %t305 = add i32 0, 1
  %t307 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t304, i32 %t305)
  %t308 = extractvalue {i32, i1} %t307, 0
  %t309 = extractvalue {i32, i1} %t307, 1
  br i1 %t309, label %L335, label %L336, !prof !0
L335:
  br label %L284  ; arithmetic overflow
L336:
  %t313 = icmp sge i32 %t308, 0
  %t314 = icmp sle i32 %t308, 2147483647
  %t315 = and i1 %t313, %t314
  br i1 %t315, label %L338, label %L337, !prof !1
L337:
  br label %L284  ; bound check
L338:
  store i32 %t308, ptr %last_s12010  ; assignment
  ; [sparrow-encoding.adb:179:16]
  ; ASSIGN indexed/slice :=
  %t316 = load {ptr, ptr}, ptr %into_s12009
  %a.data.317 = extractvalue {ptr, ptr} %t316, 0
  %a.bounds.318 = extractvalue {ptr, ptr} %t316, 1
  %a1.first.addr.319 = getelementptr inbounds i32, ptr %a.bounds.318, i32 0
  %a1.first.320 = load i32, ptr %a1.first.addr.319
  %a1.last.addr.321 = getelementptr inbounds i32, ptr %a.bounds.318, i32 1
  %a1.last.322 = load i32, ptr %a1.last.addr.321
  %t323 = load i32, ptr %last_s12010, !range !7
  %a.last.324 = sext i32 %t323 to i64
  %t325 = sext i32 %a1.first.320 to i64
  %t326 = sext i32 %a1.last.322 to i64
  %index.offset.327 = sub i64 %a.last.324, %t325  ; index - first
  %t328 = sub i64 %t326, %t325
  %t329 = add i64 %t328, 1
  %t330 = icmp slt i64 %t329, 1
  %index.room.331 = select i1 %t330, i64 0, i64 %t329  ; the elements
  %index.outside.332 = icmp uge i64 %index.offset.327, %index.room.331
  br i1 %index.outside.332, label %L339, label %L340, !prof !0
L339:
  br label %L284  ; index check failed
L340:
  %t333 = sext i32 %t323 to i64
  %t334 = sext i32 %a1.first.320 to i64
  %elt.offset.335 = sub nsw i64 %t333, %t334  ; index - A'FIRST
  %a.elt.addr.336 = getelementptr inbounds i8, ptr %a.data.317, i64 %elt.offset.335  ; &A (I)
  %t338 = load i32, ptr %lead_s12013, !range !7
  %t339 = add i32 0, 192
  %t341 = sub nsw i32 %t338, %t339  ; wrapping here is erroneous or impossible
  %t342 = add i32 0, 64
  %t344 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t341, i32 %t342)
  %t345 = extractvalue {i32, i1} %t344, 0
  %t346 = extractvalue {i32, i1} %t344, 1
  br i1 %t346, label %L341, label %L342, !prof !0
L341:
  br label %L284  ; arithmetic overflow
L342:
  ; apply Source (symbol)
  %t348 = load {ptr, ptr}, ptr %source_s12008
  %a.data.349 = extractvalue {ptr, ptr} %t348, 0
  %a.bounds.350 = extractvalue {ptr, ptr} %t348, 1
  %a1.first.addr.351 = getelementptr inbounds i32, ptr %a.bounds.350, i32 0
  %a1.first.352 = load i32, ptr %a1.first.addr.351
  %a1.last.addr.353 = getelementptr inbounds i32, ptr %a.bounds.350, i32 1
  %a1.last.354 = load i32, ptr %a1.last.addr.353
  %t355 = load i32, ptr %next_s12012
  %t356 = add i32 0, 1
  %t358 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t355, i32 %t356)
  %t359 = extractvalue {i32, i1} %t358, 0
  %t360 = extractvalue {i32, i1} %t358, 1
  br i1 %t360, label %L343, label %L344, !prof !0
L343:
  br label %L284  ; arithmetic overflow
L344:
  %a.last.361 = sext i32 %t359 to i64
  %t362 = sext i32 %a1.first.352 to i64
  %t363 = sext i32 %a1.last.354 to i64
  %index.offset.364 = sub i64 %a.last.361, %t362  ; index - first
  %t365 = sub i64 %t363, %t362
  %t366 = add i64 %t365, 1
  %t367 = icmp slt i64 %t366, 1
  %index.room.368 = select i1 %t367, i64 0, i64 %t366  ; the elements
  %index.outside.369 = icmp uge i64 %index.offset.364, %index.room.368
  br i1 %index.outside.369, label %L345, label %L346, !prof !0
L345:
  br label %L284  ; index check failed
L346:
  %t370 = sext i32 %t359 to i64
  %t371 = sext i32 %a1.first.352 to i64
  %elt.offset.372 = sub nsw i64 %t370, %t371  ; index - A'FIRST
  %a.elt.addr.373 = getelementptr inbounds i8, ptr %a.data.349, i64 %elt.offset.372  ; &A (I)
  %a.elt.374 = load i8, ptr %a.elt.addr.373  ; A (I)
  %t375 = zext i8 %a.elt.374 to i32
  %t377 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t345, i32 %t375)
  %t378 = extractvalue {i32, i1} %t377, 0
  %t379 = extractvalue {i32, i1} %t377, 1
  br i1 %t379, label %L347, label %L348, !prof !0
L347:
  br label %L284  ; arithmetic overflow
L348:
  %t380 = add i32 0, 128
  %t382 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t378, i32 %t380)
  %t383 = extractvalue {i32, i1} %t382, 0
  %t384 = extractvalue {i32, i1} %t382, 1
  br i1 %t384, label %L349, label %L350, !prof !0
L349:
  br label %L284  ; arithmetic overflow
L350:
  %t385 = icmp slt i32 %t383, 0
  br i1 %t385, label %L353, label %L351, !prof !0
L351:
  %t386 = icmp sgt i32 %t383, 255
  br i1 %t386, label %L353, label %L352, !prof !0
L353:
  br label %L284  ; 'VAL
L352:
  %t387 = trunc i32 %t383 to i8
  %t390 = zext i8 %t387 to i32
  %t391 = icmp sge i32 %t390, 0
  %t392 = icmp sle i32 %t390, 255
  %t393 = and i1 %t391, %t392
  br i1 %t393, label %L355, label %L354, !prof !1
L354:
  br label %L284  ; bound check
L355:
  store i8 %t387, ptr %a.elt.addr.336  ; assignment
  ; [sparrow-encoding.adb:180:16]
  ; ASSIGN Next :=
  %t394 = load i32, ptr %next_s12012
  %t395 = add i32 0, 2
  %t397 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t394, i32 %t395)
  %t398 = extractvalue {i32, i1} %t397, 0
  %t399 = extractvalue {i32, i1} %t397, 1
  br i1 %t399, label %L356, label %L357, !prof !0
L356:
  br label %L284  ; arithmetic overflow
L357:
  store i32 %t398, ptr %next_s12012  ; assignment
  br label %L305
L334:
  ; -- ELSE branch
  ; [sparrow-encoding.adb:182:16]
  ; RETURN from Decode_Latin_1
  %ss.mark.held.401 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.401)  ; leaving every secondary stack master
  ret void
  ; -- END IF
L305:
  ; -- back to loop header
  br label %L295
  ; -- END LOOP (L297)
L297:
  ; [sparrow-encoding.adb:187:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12011  ; assignment
  %ss.mark.held.404 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.404)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION From_One
  ; [sparrow-encoding.adb:195:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__from_one_s2511072277({ptr, ptr} %p0) {
entry:
  %item_s12015 = alloca {ptr, ptr}
  %result_s12016 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %item_s12015
  ; [sparrow-encoding.adb:197:7]
  ; CONST Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %item_s12015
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
  %t19 = trunc i64 %t17 to i32
  %t22 = icmp slt i32 1, 1
  %t23 = icmp sgt i32 %t19, 2147483647
  %t24 = or i1 %t22, %t23
  %t25 = icmp sle i32 1, %t19
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L360, label %L361, !prof !0
L360:
  br label %L362
L362:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; index range not compatible with index subtype
  unreachable
L361:
  %t28 = load {ptr, ptr}, ptr %item_s12015
  %t30 = trunc i64 %t17 to i32
  %t31 = sext i32 1 to i64
  %t32 = sext i32 %t30 to i64
  %t33 = sub i64 %t32, %t31
  %t34 = add i64 %t33, 1
  %t35 = icmp sgt i64 %t31, %t32
  %t36 = select i1 %t35, i64 0, i64 %t34
  %a.bounds.37 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.39 = load i32, ptr %a1.first.addr.38
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.41 = load i32, ptr %a1.last.addr.40
  %t42 = sext i32 %a1.first.39 to i64
  %t43 = sext i32 %a1.last.41 to i64
  %t44 = sub i64 %t43, %t42
  %t45 = add i64 %t44, 1
  %t46 = icmp sgt i64 %t42, %t43
  %t47 = select i1 %t46, i64 0, i64 %t45
  %a1.first.addr.48 = getelementptr inbounds i32, ptr %a.bounds.37, i32 0
  %a1.first.49 = load i32, ptr %a1.first.addr.48
  %a1.last.addr.50 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.51 = load i32, ptr %a1.last.addr.50
  %t52 = sext i32 %a1.first.49 to i64
  %t53 = sext i32 %a1.last.51 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = sext i32 1 to i64
  %t59 = sext i32 %t30 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = icmp ne i64 %t57, 0
  %t65 = icmp ne i64 %t36, 0
  %t66 = or i1 %t64, %t65
  %t67 = icmp ne i64 %t47, %t63
  %t68 = and i1 %t67, %t66
  br i1 %t68, label %L363, label %L364, !prof !0
L363:
  br label %L362  ; length check failed
L364:
  %a.data = extractvalue {ptr, ptr} %t28, 0
  %a.bounds.70 = extractvalue {ptr, ptr} %t28, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.70, i32 1
  %a1.last.74 = load i32, ptr %a1.last.addr.73
  %t75 = sext i32 %a1.first.72 to i64
  %t76 = sext i32 %a1.last.74 to i64
  %t77 = sub i64 %t76, %t75
  %t78 = add i64 %t77, 1
  %t79 = icmp sgt i64 %t75, %t76
  %t80 = select i1 %t79, i64 0, i64 %t78
  %stack.now.81 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.82 = ptrtoint ptr %stack.now.81 to i64
  %frame.reaches = sub i64 %stack.now.addr.82, %t80  ; where this frame reaches
  %stack.floor.84 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.85 = icmp ugt i64 %frame.reaches, %stack.floor.84
  br i1 %stack.fits.85, label %L366, label %L365, !prof !1  ; stack extent probe
L365:
  call void @__ada_stack_check(i64 %t80)  ; storage exhaustion check
  br label %L366
L366:
  %t86 = alloca i8, i64 %t80, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t86)
  call void @llvm.memcpy.p0.p0.i64(ptr %t86, ptr %a.data, i64 %t80, i1 false)
  %t88 = trunc i64 %t17 to i32
  %a1.first.addr.90 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.90
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t88, ptr %a1.last.addr.91
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t86, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12016
  ; [sparrow-encoding.adb:199:7]
  ; RETURN from From_One
  %t94 = load {ptr, ptr}, ptr %result_s12016
  %a.data.95 = extractvalue {ptr, ptr} %t94, 0
  %a.bounds.96 = extractvalue {ptr, ptr} %t94, 1
  %a1.first.addr.97 = getelementptr inbounds i32, ptr %a.bounds.96, i32 0
  %a1.first.98 = load i32, ptr %a1.first.addr.97
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.96, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %t101 = sext i32 %a1.first.98 to i64
  %t102 = sext i32 %a1.last.100 to i64
  %t103 = sub i64 %t102, %t101
  %t104 = add i64 %t103, 1
  %t105 = icmp sgt i64 %t101, %t102
  %t106 = select i1 %t105, i64 0, i64 %t104
  %t107 = mul i64 %t106, 1
  %a.block.bytes = add i64 %t107, 8  ; bounds and elements together
  %a.bounds.109 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.110 = getelementptr i8, ptr %a.bounds.109, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.109, ptr %a.bounds.96, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.110, ptr %a.data.95, i64 %t107, i1 false)
  %fat.data.111 = insertvalue {ptr, ptr} undef, ptr %a.data.110, 0
  %fat.112 = insertvalue {ptr, ptr} %fat.data.111, ptr %a.bounds.109, 1
  ret {ptr, ptr} %fat.112
}


; ============================================================
; FUNCTION Decimal_Image
  ; [sparrow-encoding.adb:202:4]
; ============================================================
define {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %p0) {
entry:
  %value_s12017 = alloca i64
  %text_s12018 = alloca [20 x i8], align 4
  %first_s12019 = alloca i32
  %magnitude_s12020 = alloca i64
  %count_s12021 = alloca i32  ; loop parameter
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i64 %p0, ptr %value_s12017
  ; [sparrow-encoding.adb:203:7]
  ; VAR Text : ptr
  call void @llvm.memset.p0.i64(ptr %text_s12018, i8 48, i64 20, i1 false)  ; aggregate components 0 .. 19
  ; [sparrow-encoding.adb:204:7]
  ; VAR First : i32
  ; [sparrow-encoding.adb:205:7]
  ; VAR Magnitude : i64
  ; [sparrow-encoding.adb:205:35]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = load i64, ptr %value_s12017
  %t7 = add i32 0, 0
  %t9 = sext i32 %t7 to i64
  %t8 = icmp slt i64 %t6, %t9
  %t10 = zext i1 %t8 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L370, label %L371  ; IF expression condition
L370:
  ; apply Unsigned_64 (type conversion)
  %t12 = load i64, ptr %value_s12017
  %t13 = add i32 0, 1
  %t15 = sext i32 %t13 to i64
  %t16 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t12, i64 %t15)
  %t17 = extractvalue {i64, i1} %t16, 0
  %t18 = extractvalue {i64, i1} %t16, 1
  br i1 %t18, label %L372, label %L373, !prof !0
L372:
  br label %L374
L374:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L373:
  %t22 = sub nsw i64 0, %t17  ; wrapping here is erroneous or impossible
  %t25 = icmp uge i64 %t22, 0
  %t26 = icmp sge i64 %t22, 0
  %t27 = and i1 %t26, %t25
  %t28 = icmp ule i64 %t22, 18446744073709551615
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L376, label %L375, !prof !1
L375:
  br label %L374  ; bound check
L376:
  %t30 = add i32 0, 1
  %t32 = sext i32 %t30 to i64
  %t33 = add i64 %t22, %t32
  br label %L377
L377:
  br label %L369
L371:
  ; apply Unsigned_64 (type conversion)
  %t34 = load i64, ptr %value_s12017
  %t37 = icmp uge i64 %t34, 0
  %t38 = icmp sge i64 %t34, 0
  %t39 = and i1 %t38, %t37
  %t40 = icmp ule i64 %t34, 18446744073709551615
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L379, label %L378, !prof !1
L378:
  br label %L374  ; bound check
L379:
  br label %L380
L380:
  br label %L369
L369:
  %t42 = phi i64 [ %t33, %L377 ], [ %t34, %L380 ]
  store i64 %t42, ptr %magnitude_s12020
  ; [sparrow-encoding.adb:207:7]
  ; FOR Count IN  ... LOOP
  ; -- storage for loop parameter Count
  ; -- compute range bounds
  %t43 = add i32 0, 1
  %t44 = add i32 0, 20
  ; -- loop.entry: no iteration at all if the range is null
  %Count.range.null = icmp sgt i32 %t43, %t44
  br i1 %Count.range.null, label %L384, label %L381, !prof !5  ; -> loop.exit / loop.init
L381:
  store i32 %t43, ptr %count_s12021
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L382
L382:
  %t47 = load i32, ptr %count_s12021
  ; [sparrow-encoding.adb:208:10]
  ; ASSIGN First :=
  %t48 = add i32 0, 20  ; Last'LAST(1)
  %t49 = add i32 0, 1
  %t51 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t48, i32 %t49)
  %t52 = extractvalue {i32, i1} %t51, 0
  %t53 = extractvalue {i32, i1} %t51, 1
  br i1 %t53, label %L385, label %L386, !prof !0
L385:
  br label %L374  ; arithmetic overflow
L386:
  %t54 = load i32, ptr %count_s12021, !range !9
  %t56 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t52, i32 %t54)
  %t57 = extractvalue {i32, i1} %t56, 0
  %t58 = extractvalue {i32, i1} %t56, 1
  br i1 %t58, label %L387, label %L388, !prof !0
L387:
  br label %L374  ; arithmetic overflow
L388:
  %t62 = icmp sge i32 %t57, 1
  %t63 = icmp sle i32 %t57, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L390, label %L389, !prof !1
L389:
  br label %L374  ; bound check
L390:
  store i32 %t57, ptr %first_s12019  ; assignment
  ; [sparrow-encoding.adb:209:10]
  ; ASSIGN indexed/slice :=
  %t66 = load i32, ptr %first_s12019, !range !8
  %index.below.first = icmp slt i32 %t66, 1
  %index.above.last = icmp sgt i32 %t66, 20
  %t69 = or i1 %index.below.first, %index.above.last
  br i1 %t69, label %L391, label %L392, !prof !0
L391:
  br label %L374  ; index check failed
L392:
  %t70 = zext i32 %t66 to i64
  %elt.offset = sub nsw i64 %t70, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %text_s12018, i64 %elt.offset  ; &A (I)
  %t75 = add i8 0, 48
  %t76 = zext i8 %t75 to i32
  ; apply NATURAL (type conversion)
  %t77 = load i64, ptr %magnitude_s12020
  %t78 = add i32 0, 10
  %t80 = sext i32 %t78 to i64
  %t79 = urem i64 %t77, %t80
  %t83 = zext i64 %t79 to i128
  %t84 = sext i32 0 to i128
  %t85 = sext i32 2147483647 to i128
  %t86 = icmp sge i128 %t83, %t84
  %t87 = icmp sle i128 %t83, %t85
  %t88 = and i1 %t86, %t87
  br i1 %t88, label %L394, label %L393, !prof !1
L393:
  br label %L374  ; bound check
L394:
  %t89 = trunc i64 %t79 to i32
  %t91 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t76, i32 %t89)
  %t92 = extractvalue {i32, i1} %t91, 0
  %t93 = extractvalue {i32, i1} %t91, 1
  br i1 %t93, label %L395, label %L396, !prof !0
L395:
  br label %L374  ; arithmetic overflow
L396:
  %t94 = icmp slt i32 %t92, 0
  br i1 %t94, label %L399, label %L397, !prof !0
L397:
  %t95 = icmp sgt i32 %t92, 255
  br i1 %t95, label %L399, label %L398, !prof !0
L399:
  br label %L374  ; 'VAL
L398:
  %t96 = trunc i32 %t92 to i8
  %t99 = zext i8 %t96 to i32
  %t100 = icmp sge i32 %t99, 0
  %t101 = icmp sle i32 %t99, 255
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L401, label %L400, !prof !1
L400:
  br label %L374  ; bound check
L401:
  store i8 %t96, ptr %a.elt.addr  ; assignment
  ; [sparrow-encoding.adb:210:10]
  ; ASSIGN Magnitude :=
  %t103 = load i64, ptr %magnitude_s12020
  %t104 = add i32 0, 10
  %t106 = sext i32 %t104 to i64
  %t105 = udiv i64 %t103, %t106
  store i64 %t105, ptr %magnitude_s12020  ; assignment
  ; [sparrow-encoding.adb:211:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t108 = load i64, ptr %magnitude_s12020
  %t109 = add i32 0, 0
  %t111 = zext i32 %t109 to i64
  %t110 = icmp eq i64 %t108, %t111
  %t112 = zext i1 %t110 to i8
  %t113 = icmp ne i8 %t112, 0
  br i1 %t113, label %L384, label %L402
L402:
  br label %L383
L383:
  %Count.at.last = icmp eq i32 %t47, %t44
  br i1 %Count.at.last, label %L384, label %L403  ; -> loop.exit / loop.inc
L403:
  %t115 = add nsw i32 %t47, 1
  store i32 %t115, ptr %count_s12021
  br label %L382
L384:
  ; [sparrow-encoding.adb:214:7]
  ; IF statement
  ; -- evaluate condition
  %t116 = load i64, ptr %value_s12017
  %t117 = add i32 0, 0
  %t119 = sext i32 %t117 to i64
  %t118 = icmp slt i64 %t116, %t119
  %t120 = zext i1 %t118 to i8
  %t121 = icmp ne i8 %t120, 0
  br i1 %t121, label %L405, label %L406  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L405:
  ; [sparrow-encoding.adb:215:10]
  ; IF statement
  ; -- evaluate condition
  %t122 = load i32, ptr %first_s12019
  %t123 = add i32 0, 1
  %t124 = icmp eq i32 %t122, %t123
  %t125 = zext i1 %t124 to i8
  %t126 = icmp ne i8 %t125, 0
  br i1 %t126, label %L408, label %L409  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L408:
  ; [sparrow-encoding.adb:216:13]
  ; ASSIGN First :=
  %t127 = add i32 0, 2
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t127, ptr %first_s12019  ; assignment
  br label %L407
L409:
  br label %L407
  ; -- END IF
L407:
  ; [sparrow-encoding.adb:218:10]
  ; ASSIGN First :=
  %t129 = load i32, ptr %first_s12019
  %t130 = add i32 0, 1
  %t132 = sub nsw i32 %t129, %t130  ; wrapping here is erroneous or impossible
  %t136 = icmp sge i32 %t132, 1
  %t137 = icmp sle i32 %t132, 2147483647
  %t138 = and i1 %t136, %t137
  br i1 %t138, label %L411, label %L410, !prof !1
L410:
  br label %L374  ; bound check
L411:
  store i32 %t132, ptr %first_s12019  ; assignment
  ; [sparrow-encoding.adb:219:10]
  ; ASSIGN indexed/slice :=
  %t140 = load i32, ptr %first_s12019, !range !8
  %index.below.first.141 = icmp slt i32 %t140, 1
  %index.above.last.142 = icmp sgt i32 %t140, 20
  %t143 = or i1 %index.below.first.141, %index.above.last.142
  br i1 %t143, label %L412, label %L413, !prof !0
L412:
  br label %L374  ; index check failed
L413:
  %t144 = zext i32 %t140 to i64
  %elt.offset.145 = sub nsw i64 %t144, 1  ; index - A'FIRST
  %a.elt.addr.146 = getelementptr inbounds i8, ptr %text_s12018, i64 %elt.offset.145  ; &A (I)
  %t147 = add i8 0, 45
  ; bound check omitted: the operands confine the value to Char
  store i8 %t147, ptr %a.elt.addr.146  ; assignment
  br label %L404
L406:
  br label %L404
  ; -- END IF
L404:
  ; [sparrow-encoding.adb:222:7]
  ; RETURN from Decimal_Image
  ; apply From_One (function)
  ; apply Text (symbol)
  %t149 = load i32, ptr %first_s12019
  %t150 = add i32 0, 20  ; Last'LAST(1)
  %t153 = icmp slt i32 %t149, 1
  %t154 = icmp sgt i32 %t149, 20
  %t155 = or i1 %t153, %t154
  %t156 = icmp slt i32 %t150, 1
  %t157 = or i1 %t155, %t156
  %t158 = icmp sgt i32 %t150, 20
  %t159 = or i1 %t157, %t158
  %t160 = icmp sle i32 %t149, %t150
  %t161 = and i1 %t159, %t160
  br i1 %t161, label %L414, label %L415, !prof !0
L414:
  br label %L374  ; slice bound outside array
L415:
  %t162 = sub i32 %t149, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %text_s12018, i32 %t162  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t149, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t150, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t169 = call {ptr, ptr} @sparrow__encoding__from_one_s2511072277({ptr, ptr} %fat)
  %a.data = extractvalue {ptr, ptr} %t169, 0
  %a.bounds = extractvalue {ptr, ptr} %t169, 1
  %a1.first.addr.172 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.172
  %a1.last.addr.174 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.174
  %t176 = sext i32 %a1.first to i64
  %t177 = sext i32 %a1.last to i64
  %t178 = sub i64 %t177, %t176
  %t179 = add i64 %t178, 1
  %t180 = icmp sgt i64 %t176, %t177
  %t181 = select i1 %t180, i64 0, i64 %t179
  %t182 = mul i64 %t181, 1
  %a.block.bytes = add i64 %t182, 8  ; bounds and elements together
  %a.bounds.184 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.185 = getelementptr i8, ptr %a.bounds.184, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.184, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.185, ptr %a.data, i64 %t182, i1 false)
  %fat.data.186 = insertvalue {ptr, ptr} undef, ptr %a.data.185, 0
  %fat.187 = insertvalue {ptr, ptr} %fat.data.186, ptr %a.bounds.184, 1
  ret {ptr, ptr} %fat.187
}


; ============================================================
; PROCEDURE Parse_Decimal
  ; [sparrow-encoding.adb:229:4]
; ============================================================
define void @sparrow__encoding__parse_decimal_s3059434953({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %source_s12022 = alloca {ptr, ptr}
  %negative_s12025 = alloca i8, align 4
  %first_s12026 = alloca i32
  %limit_s12027 = alloca i64
  %magnitude_s12028 = alloca i64
  %index_s12029 = alloca i32  ; loop parameter
  %digit_s12030 = alloca i64
  store {ptr, ptr} %p0, ptr %source_s12022
  %value_s12023 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12024 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-encoding.adb:230:7]
  ; CONST Negative : i8
  %t6 = load {ptr, ptr}, ptr %source_s12022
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
  %t20 = sext i32 %t18 to i64
  %t19 = icmp sgt i64 %t17, %t20
  %t21 = zext i1 %t19 to i8
  %t22 = icmp ne i8 %t21, 0
  br label %Landthen_check420
Landthen_check420:
  br i1 %t22, label %Landthen_right418, label %Landthen_done419
Landthen_right418:
  ; apply Source (symbol)
  %t23 = load {ptr, ptr}, ptr %source_s12022
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %source_s12022
  %a.bounds.32 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a.last = sext i32 %a1.first.34 to i64
  %t36 = sext i32 %a1.first.27 to i64
  %t37 = sext i32 %a1.last.29 to i64
  %index.offset = sub i64 %a.last, %t36  ; index - first
  %t39 = sub i64 %t37, %t36
  %t40 = add i64 %t39, 1
  %t41 = icmp slt i64 %t40, 1
  %index.room = select i1 %t41, i64 0, i64 %t40  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L421, label %L422, !prof !0
L421:
  br label %L423
L423:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L422:
  %t45 = sext i32 %a1.first.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 45
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge424
Landthen_merge424:
  br label %Landthen_done419
Landthen_done419:
  %t54 = phi i1 [ false, %Landthen_check420 ], [ %t53, %Landthen_merge424 ]
  %t55 = zext i1 %t54 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t55, ptr %negative_s12025
  ; [sparrow-encoding.adb:231:7]
  ; CONST First : i32
  ; [sparrow-encoding.adb:231:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t56 = load i8, ptr %negative_s12025, !range !10
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L426, label %L427  ; IF expression condition
L426:
  %t59 = load {ptr, ptr}, ptr %source_s12022
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L428, label %L429, !prof !0
L428:
  br label %L423  ; arithmetic overflow
L429:
  br label %L430
L430:
  br label %L425
L427:
  %t69 = load {ptr, ptr}, ptr %source_s12022
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  br label %L431
L431:
  br label %L425
L425:
  %t73 = phi i32 [ %t66, %L430 ], [ %a1.first.72, %L431 ]
  store i32 %t73, ptr %first_s12026
  ; [sparrow-encoding.adb:232:7]
  ; CONST Limit : i64
  ; [sparrow-encoding.adb:232:44]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t74 = load i8, ptr %negative_s12025, !range !10
  %t75 = icmp ne i8 %t74, 0
  br i1 %t75, label %L433, label %L434  ; IF expression condition
L433:
  %t76 = add i32 0, 2
  %t77 = add i32 0, 63
  %t79 = sext i32 %t76 to i64
  %t80 = sext i32 %t77 to i64
  %t81 = icmp slt i64 %t80, 0
  br i1 %t81, label %L436, label %L435, !prof !0
L436:
  br label %L423  ; negative exponent
L435:
  %t82 = icmp ult i64 %t80, 64
  %t83 = shl i64 1, %t80  ; 2 ** N
  %t84 = select i1 %t82, i64 %t83, i64 0
  br label %L437
L437:
  br label %L432
L434:
  %t85 = add i64 0, 9223372036854775807
  br label %L438
L438:
  br label %L432
L432:
  %t86 = phi i64 [ %t84, %L437 ], [ %t85, %L438 ]
  store i64 %t86, ptr %limit_s12027
  ; [sparrow-encoding.adb:233:7]
  ; VAR Magnitude : i64
  %t87 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t88 = sext i32 %t87 to i64
  store i64 %t88, ptr %magnitude_s12028
  ; [sparrow-encoding.adb:235:7]
  ; ASSIGN Value :=
  %t89 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t91 = sext i32 %t89 to i64
  store i64 %t91, ptr %value_s12023  ; assignment
  ; [sparrow-encoding.adb:236:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12024  ; assignment
  ; [sparrow-encoding.adb:237:7]
  ; IF statement
  ; -- evaluate condition
  %t94 = load i32, ptr %first_s12026
  %t96 = load {ptr, ptr}, ptr %source_s12022
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp sgt i32 %t94, %a1.last.99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br i1 %t102, label %L440, label %L441  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L440:
  ; [sparrow-encoding.adb:238:10]
  ; RETURN from Parse_Decimal
  ret void
L441:
  br label %L439
  ; -- END IF
L439:
  ; [sparrow-encoding.adb:241:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t103 = load i32, ptr %first_s12026
  %t105 = load {ptr, ptr}, ptr %source_s12022
  %a.bounds.106 = extractvalue {ptr, ptr} %t105, 1
  %a1.last.addr.107 = getelementptr inbounds i32, ptr %a.bounds.106, i32 1
  %a1.last.108 = load i32, ptr %a1.last.addr.107
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t103, %a1.last.108
  br i1 %Index.range.null, label %L445, label %L442, !prof !5  ; -> loop.exit / loop.init
L442:
  store i32 %t103, ptr %index_s12029
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L443
L443:
  %t111 = load i32, ptr %index_s12029
  ; [sparrow-encoding.adb:242:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t112 = load {ptr, ptr}, ptr %source_s12022
  %a.data.113 = extractvalue {ptr, ptr} %t112, 0
  %a.bounds.114 = extractvalue {ptr, ptr} %t112, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %a1.last.addr.117 = getelementptr inbounds i32, ptr %a.bounds.114, i32 1
  %a1.last.118 = load i32, ptr %a1.last.addr.117
  %t119 = load i32, ptr %index_s12029
  %a.last.120 = sext i32 %t119 to i64
  %t121 = sext i32 %a1.first.116 to i64
  %t122 = sext i32 %a1.last.118 to i64
  %index.offset.123 = sub i64 %a.last.120, %t121  ; index - first
  %t124 = sub i64 %t122, %t121
  %t125 = add i64 %t124, 1
  %t126 = icmp slt i64 %t125, 1
  %index.room.127 = select i1 %t126, i64 0, i64 %t125  ; the elements
  %index.outside.128 = icmp uge i64 %index.offset.123, %index.room.127
  br i1 %index.outside.128, label %L447, label %L448, !prof !0
L447:
  br label %L423  ; index check failed
L448:
  %t129 = sext i32 %t119 to i64
  %t130 = sext i32 %a1.first.116 to i64
  %elt.offset.131 = sub nsw i64 %t129, %t130  ; index - A'FIRST
  %a.elt.addr.132 = getelementptr inbounds i8, ptr %a.data.113, i64 %elt.offset.131  ; &A (I)
  %a.elt.133 = load i8, ptr %a.elt.addr.132  ; A (I)
  %t134 = add i8 0, 48
  %t135 = add i8 0, 57
  %t136 = zext i8 %a.elt.133 to i32
  %t137 = zext i8 %t134 to i32
  %t138 = zext i8 %t135 to i32
  %t139 = icmp sge i32 %t136, %t137
  %t140 = icmp sle i32 %t136, %t138
  %t141 = and i1 %t139, %t140
  %t142 = xor i1 %t141, 1
  %t143 = zext i1 %t142 to i8
  %t144 = icmp ne i8 %t143, 0
  br i1 %t144, label %L449, label %L450  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L449:
  ; [sparrow-encoding.adb:243:13]
  ; RETURN from Parse_Decimal
  ret void
L450:
  br label %L446
  ; -- END IF
L446:
  ; [sparrow-encoding.adb:246:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:247:13]
  ; CONST Digit : i64
  ; apply Source (symbol)
  %t146 = load {ptr, ptr}, ptr %source_s12022
  %a.data.147 = extractvalue {ptr, ptr} %t146, 0
  %a.bounds.148 = extractvalue {ptr, ptr} %t146, 1
  %a1.first.addr.149 = getelementptr inbounds i32, ptr %a.bounds.148, i32 0
  %a1.first.150 = load i32, ptr %a1.first.addr.149
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.148, i32 1
  %a1.last.152 = load i32, ptr %a1.last.addr.151
  %t153 = load i32, ptr %index_s12029
  %a.last.154 = sext i32 %t153 to i64
  %t155 = sext i32 %a1.first.150 to i64
  %t156 = sext i32 %a1.last.152 to i64
  %index.offset.157 = sub i64 %a.last.154, %t155  ; index - first
  %t158 = sub i64 %t156, %t155
  %t159 = add i64 %t158, 1
  %t160 = icmp slt i64 %t159, 1
  %index.room.161 = select i1 %t160, i64 0, i64 %t159  ; the elements
  %index.outside.162 = icmp uge i64 %index.offset.157, %index.room.161
  br i1 %index.outside.162, label %L451, label %L452, !prof !0
L451:
  br label %L423  ; index check failed
L452:
  %t163 = sext i32 %t153 to i64
  %t164 = sext i32 %a1.first.150 to i64
  %elt.offset.165 = sub nsw i64 %t163, %t164  ; index - A'FIRST
  %a.elt.addr.166 = getelementptr inbounds i8, ptr %a.data.147, i64 %elt.offset.165  ; &A (I)
  %a.elt.167 = load i8, ptr %a.elt.addr.166  ; A (I)
  %t168 = zext i8 %a.elt.167 to i32
  %t170 = add i8 0, 48
  %t171 = zext i8 %t170 to i32
  %t173 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t168, i32 %t171)
  %t174 = extractvalue {i32, i1} %t173, 0
  %t175 = extractvalue {i32, i1} %t173, 1
  br i1 %t175, label %L453, label %L454, !prof !0
L453:
  br label %L423  ; arithmetic overflow
L454:
  %t178 = zext i32 %t174 to i64
  %t179 = icmp uge i64 %t178, 0
  %t180 = icmp sge i32 %t174, 0
  %t181 = and i1 %t180, %t179
  %t182 = icmp ule i64 %t178, 18446744073709551615
  %t183 = and i1 %t181, %t182
  br i1 %t183, label %L456, label %L455, !prof !1
L455:
  br label %L423  ; bound check
L456:
  %t184 = sext i32 %t174 to i64
  store i64 %t184, ptr %digit_s12030
  ; [sparrow-encoding.adb:249:13]
  ; IF statement
  ; -- evaluate condition
  %t185 = load i64, ptr %magnitude_s12028
  %t186 = load i64, ptr %limit_s12027
  %t187 = load i64, ptr %digit_s12030
  %t189 = sub i64 %t186, %t187
  %t190 = add i32 0, 10
  %t192 = sext i32 %t190 to i64
  %t191 = udiv i64 %t189, %t192
  %t193 = icmp ugt i64 %t185, %t191
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br i1 %t195, label %L458, label %L459  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L458:
  ; [sparrow-encoding.adb:250:16]
  ; RETURN from Parse_Decimal
  ret void
L459:
  br label %L457
  ; -- END IF
L457:
  ; [sparrow-encoding.adb:252:13]
  ; ASSIGN Magnitude :=
  %t196 = load i64, ptr %magnitude_s12028
  %t197 = add i32 0, 10
  %t199 = sext i32 %t197 to i64
  %t200 = mul i64 %t196, %t199
  %t201 = load i64, ptr %digit_s12030
  %t203 = add i64 %t200, %t201
  store i64 %t203, ptr %magnitude_s12028  ; assignment
  br label %L444
L444:
  %Index.at.last = icmp eq i32 %t111, %a1.last.108
  br i1 %Index.at.last, label %L445, label %L460  ; -> loop.exit / loop.inc
L460:
  %t206 = add nsw i32 %t111, 1
  store i32 %t206, ptr %index_s12029
  br label %L443
L445:
  ; [sparrow-encoding.adb:256:7]
  ; IF statement
  ; -- evaluate condition
  %t207 = load i8, ptr %negative_s12025, !range !10
  %t208 = icmp ne i8 %t207, 0
  br i1 %t208, label %L462, label %L463  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L462:
  ; [sparrow-encoding.adb:257:10]
  ; ASSIGN Value :=
  ; [sparrow-encoding.adb:257:20]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t209 = load i64, ptr %magnitude_s12028
  %t210 = add i32 0, 2
  %t211 = add i32 0, 63
  %t213 = sext i32 %t210 to i64
  %t214 = sext i32 %t211 to i64
  %t215 = icmp slt i64 %t214, 0
  br i1 %t215, label %L466, label %L465, !prof !0
L466:
  br label %L423  ; negative exponent
L465:
  %t216 = icmp ult i64 %t214, 64
  %t217 = shl i64 1, %t214  ; 2 ** N
  %t218 = select i1 %t216, i64 %t217, i64 0
  %t219 = icmp eq i64 %t209, %t218
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br i1 %t221, label %L467, label %L468  ; IF expression condition
L467:
  %t222 = add i64 0, -9223372036854775808  ; First'FIRST
  br label %L469
L469:
  br label %L464
L468:
  ; apply Long (type conversion)
  %t223 = load i64, ptr %magnitude_s12028
  %t226 = zext i64 %t223 to i128
  %t227 = sext i64 -9223372036854775808 to i128
  %t228 = sext i64 9223372036854775807 to i128
  %t229 = icmp sge i128 %t226, %t227
  %t230 = icmp sle i128 %t226, %t228
  %t231 = and i1 %t229, %t230
  br i1 %t231, label %L471, label %L470, !prof !1
L470:
  br label %L423  ; bound check
L471:
  %t234 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t223)
  %t235 = extractvalue {i64, i1} %t234, 0
  %t236 = extractvalue {i64, i1} %t234, 1
  br i1 %t236, label %L472, label %L473, !prof !0
L472:
  br label %L423  ; arithmetic overflow
L473:
  br label %L474
L474:
  br label %L464
L464:
  %t237 = phi i64 [ %t222, %L469 ], [ %t235, %L474 ]
  store i64 %t237, ptr %value_s12023  ; assignment
  br label %L461
L463:
  ; -- ELSE branch
  ; [sparrow-encoding.adb:259:10]
  ; ASSIGN Value :=
  ; apply Long (type conversion)
  %t239 = load i64, ptr %magnitude_s12028
  %t242 = zext i64 %t239 to i128
  %t243 = sext i64 -9223372036854775808 to i128
  %t244 = sext i64 9223372036854775807 to i128
  %t245 = icmp sge i128 %t242, %t243
  %t246 = icmp sle i128 %t242, %t244
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L476, label %L475, !prof !1
L475:
  br label %L423  ; bound check
L476:
  ; bound check omitted: the operands confine the value to Long
  store i64 %t239, ptr %value_s12023  ; assignment
  br label %L461
  ; -- END IF
L461:
  ; [sparrow-encoding.adb:261:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12024  ; assignment
  ret void
}


; ============================================================
; FUNCTION Equal_Ignoring_Case
  ; [sparrow-encoding.adb:268:4]
; ============================================================
define i8 @sparrow__encoding__equal_ignoring_case_s3429916118({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %left_s12031 = alloca {ptr, ptr}
  %right_s12032 = alloca {ptr, ptr}
  %offset_s12035 = alloca i32  ; loop parameter
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %left_s12031
  store {ptr, ptr} %p1, ptr %right_s12032
  store i1 true, ptr @lower_s12033.elab  ; Lower body elaborated
  ; [sparrow-encoding.adb:273:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = load {ptr, ptr}, ptr %left_s12031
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
  %t19 = load {ptr, ptr}, ptr %right_s12032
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
  %t31 = icmp ne i64 %t17, %t30
  %t32 = zext i1 %t31 to i8
  %t33 = icmp ne i8 %t32, 0
  br i1 %t33, label %L480, label %L481  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L480:
  ; [sparrow-encoding.adb:274:10]
  ; RETURN from Equal_Ignoring_Case
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L481:
  br label %L479
  ; -- END IF
L479:
  ; [sparrow-encoding.adb:277:7]
  ; FOR Offset IN  ... LOOP
  ; -- storage for loop parameter Offset
  ; -- compute range bounds
  %t35 = add i32 0, 0
  %t37 = load {ptr, ptr}, ptr %left_s12031
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %t43 = sext i32 %a1.first.40 to i64
  %t44 = sext i32 %a1.last.42 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i32 0, 1
  %t51 = sext i32 %t49 to i64
  %t52 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t48, i64 %t51)
  %t53 = extractvalue {i64, i1} %t52, 0
  %t54 = extractvalue {i64, i1} %t52, 1
  br i1 %t54, label %L482, label %L483, !prof !0
L482:
  br label %L484
L484:
  %t55 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t55)  ; arithmetic overflow
  unreachable
L483:
  %t58 = sext i32 -2147483648 to i64
  %t59 = sext i32 2147483647 to i64
  %t60 = icmp sge i64 %t53, %t58
  %t61 = icmp sle i64 %t53, %t59
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L486, label %L485, !prof !1
L485:
  br label %L484  ; bound check
L486:
  %t63 = trunc i64 %t53 to i32
  ; -- loop.entry: no iteration at all if the range is null
  %Offset.range.null = icmp sgt i32 %t35, %t63
  br i1 %Offset.range.null, label %L490, label %L487, !prof !5  ; -> loop.exit / loop.init
L487:
  store i32 %t35, ptr %offset_s12035
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L488
L488:
  %t66 = load i32, ptr %offset_s12035
  ; [sparrow-encoding.adb:278:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Lower (function)
  ; apply Left (symbol)
  %t67 = load {ptr, ptr}, ptr %left_s12031
  %a.data = extractvalue {ptr, ptr} %t67, 0
  %a.bounds.69 = extractvalue {ptr, ptr} %t67, 1
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.69, i32 0
  %a1.first.71 = load i32, ptr %a1.first.addr.70
  %a1.last.addr.72 = getelementptr inbounds i32, ptr %a.bounds.69, i32 1
  %a1.last.73 = load i32, ptr %a1.last.addr.72
  %t75 = load {ptr, ptr}, ptr %left_s12031
  %a.bounds.76 = extractvalue {ptr, ptr} %t75, 1
  %a1.first.addr.77 = getelementptr inbounds i32, ptr %a.bounds.76, i32 0
  %a1.first.78 = load i32, ptr %a1.first.addr.77
  %t79 = load i32, ptr %offset_s12035
  %t81 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.78, i32 %t79)
  %t82 = extractvalue {i32, i1} %t81, 0
  %t83 = extractvalue {i32, i1} %t81, 1
  br i1 %t83, label %L492, label %L493, !prof !0
L492:
  br label %L484  ; arithmetic overflow
L493:
  %a.last = sext i32 %t82 to i64
  %t85 = sext i32 %a1.first.71 to i64
  %t86 = sext i32 %a1.last.73 to i64
  %index.offset = sub i64 %a.last, %t85  ; index - first
  %t88 = sub i64 %t86, %t85
  %t89 = add i64 %t88, 1
  %t90 = icmp slt i64 %t89, 1
  %index.room = select i1 %t90, i64 0, i64 %t89  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L494, label %L495, !prof !0
L494:
  br label %L484  ; index check failed
L495:
  %t93 = sext i32 %t82 to i64
  %t94 = sext i32 %a1.first.71 to i64
  %elt.offset = sub nsw i64 %t93, %t94  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t100 = zext i8 %a.elt to i32
  %t101 = icmp sge i32 %t100, 0
  %t102 = icmp sle i32 %t100, 255
  %t103 = and i1 %t101, %t102
  br i1 %t103, label %L497, label %L496, !prof !1
L496:
  br label %L484  ; bound check
L497:
  %t104 = call i8 @lower_s12033(ptr %__frame_base, i8 %a.elt)
  ; apply Lower (function)
  ; apply Right (symbol)
  %t105 = load {ptr, ptr}, ptr %right_s12032
  %a.data.106 = extractvalue {ptr, ptr} %t105, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %t105, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t113 = load {ptr, ptr}, ptr %right_s12032
  %a.bounds.114 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %t117 = load i32, ptr %offset_s12035
  %t119 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.116, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L498, label %L499, !prof !0
L498:
  br label %L484  ; arithmetic overflow
L499:
  %a.last.122 = sext i32 %t120 to i64
  %t123 = sext i32 %a1.first.109 to i64
  %t124 = sext i32 %a1.last.111 to i64
  %index.offset.125 = sub i64 %a.last.122, %t123  ; index - first
  %t126 = sub i64 %t124, %t123
  %t127 = add i64 %t126, 1
  %t128 = icmp slt i64 %t127, 1
  %index.room.129 = select i1 %t128, i64 0, i64 %t127  ; the elements
  %index.outside.130 = icmp uge i64 %index.offset.125, %index.room.129
  br i1 %index.outside.130, label %L500, label %L501, !prof !0
L500:
  br label %L484  ; index check failed
L501:
  %t131 = sext i32 %t120 to i64
  %t132 = sext i32 %a1.first.109 to i64
  %elt.offset.133 = sub nsw i64 %t131, %t132  ; index - A'FIRST
  %a.elt.addr.134 = getelementptr inbounds i8, ptr %a.data.106, i64 %elt.offset.133  ; &A (I)
  %a.elt.135 = load i8, ptr %a.elt.addr.134  ; A (I)
  %t138 = zext i8 %a.elt.135 to i32
  %t139 = icmp sge i32 %t138, 0
  %t140 = icmp sle i32 %t138, 255
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L503, label %L502, !prof !1
L502:
  br label %L484  ; bound check
L503:
  %t142 = call i8 @lower_s12033(ptr %__frame_base, i8 %a.elt.135)
  %t143 = icmp ne i8 %t104, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L504, label %L505  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L504:
  ; [sparrow-encoding.adb:279:13]
  ; RETURN from Equal_Ignoring_Case
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 0
L505:
  br label %L491
  ; -- END IF
L491:
  br label %L489
L489:
  %Offset.at.last = icmp eq i32 %t66, %t63
  br i1 %Offset.at.last, label %L490, label %L506  ; -> loop.exit / loop.inc
L506:
  %t148 = add nsw i32 %t66, 1
  store i32 %t148, ptr %offset_s12035
  br label %L488
L490:
  ; [sparrow-encoding.adb:283:7]
  ; RETURN from Equal_Ignoring_Case
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; FUNCTION Lower (nested)
  ; [sparrow-encoding.adb:270:7]
; ============================================================
define internal i8 @lower_s12033(ptr %__parent_frame, i8 %p0) inlinehint {
entry:
  %symbol_s12034 = alloca i8
  store i8 %p0, ptr %symbol_s12034
  ; [sparrow-encoding.adb:271:10]
  ; RETURN from Lower
  ; [sparrow-encoding.adb:271:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i8, ptr %symbol_s12034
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
  br i1 %t15, label %L510, label %L511  ; IF expression condition
L510:
  %t18 = load i8, ptr %symbol_s12034
  %t19 = zext i8 %t18 to i32
  %t20 = add i32 0, 32
  %t22 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t19, i32 %t20)
  %t23 = extractvalue {i32, i1} %t22, 0
  %t24 = extractvalue {i32, i1} %t22, 1
  br i1 %t24, label %L512, label %L513, !prof !0
L512:
  br label %L514
L514:
  %t25 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t25)  ; arithmetic overflow
  unreachable
L513:
  %t26 = icmp slt i32 %t23, 0
  br i1 %t26, label %L517, label %L515, !prof !0
L515:
  %t27 = icmp sgt i32 %t23, 255
  br i1 %t27, label %L517, label %L516, !prof !0
L517:
  br label %L514  ; 'VAL
L516:
  %t28 = trunc i32 %t23 to i8
  br label %L518
L518:
  br label %L509
L511:
  %t29 = load i8, ptr %symbol_s12034
  br label %L519
L519:
  br label %L509
L509:
  %t30 = phi i8 [ %t28, %L518 ], [ %t29, %L519 ]
  %t33 = zext i8 %t30 to i32
  %t34 = icmp sge i32 %t33, 0
  %t35 = icmp sle i32 %t33, 255
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L521, label %L520, !prof !1
L520:
  br label %L514  ; bound check
L521:
  ret i8 %t30
}


; ============================================================
; PROCEDURE Percent_Decode
  ; [sparrow-encoding.adb:290:4]
; ============================================================
define void @sparrow__encoding__percent_decode_s3867255746({ptr, ptr} %p0, ptr nonnull noalias nocapture %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3, i8 %p4) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %source_s12036 = alloca {ptr, ptr}
  %plus_is_space_s12040 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %next_s12041 = alloca i32
  %t30 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %source_s12036
  %into_s12037 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s12038 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s12039 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %plus_is_space_s12040
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-encoding.adb:297:7]
  ; VAR Next : i32
  %t8 = load {ptr, ptr}, ptr %source_s12036
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %next_s12041
  store i1 true, ptr @hex_s12042.elab  ; Hex body elaborated
  ; [sparrow-encoding.adb:306:7]
  ; ASSIGN Into :=
  %t12 = load {ptr, ptr}, ptr %into_s12037
  %a.bounds.13 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.14 = getelementptr inbounds i32, ptr %a.bounds.13, i32 0
  %a1.first.15 = load i32, ptr %a1.first.addr.14
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.13, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t18 = sext i32 %a1.first.15 to i64
  %t19 = sext i32 %a1.last to i64
  %t20 = sub i64 %t19, %t18
  %t21 = add i64 %t20, 1
  %t22 = icmp sgt i64 %t18, %t19
  %t23 = select i1 %t22, i64 0, i64 %t21
  %t24 = mul i64 %t23, 1
  %t25 = icmp slt i64 %t24, 0
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = icmp ugt i64 %t26, 2147483647
  br i1 %t27, label %L524, label %L525, !prof !0
L524:
  br label %L526
L526:
  %t28 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t28)  ; aggregate size exceeds INTEGER range
  unreachable
L525:
  %t29 = call ptr @__ada_sec_stack_alloc(i64 %t26)  ; an actual too large to trust to the stack
  %t31 = icmp sgt i32 %a1.first.15, %a1.last
  br i1 %t31, label %L530, label %L527, !prof !5  ; -> loop.exit / loop.init
L527:
  store i32 %a1.first.15, ptr %t30
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L528
L528:
  %t33 = load i32, ptr %t30
  %t34 = sub i32 %t33, %a1.first.15
  %t35 = add i8 0, 32
  %t38 = zext i8 %t35 to i32
  %t39 = icmp sge i32 %t38, 0
  %t40 = icmp sle i32 %t38, 255
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L532, label %L531, !prof !1
L531:
  br label %L533
L533:
  %t42 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t42)  ; bound check
  unreachable
L532:
  %t43 = getelementptr i8, ptr %t29, i32 %t34
  store i8 %t35, ptr %t43
  br label %L529
L529:
  %t44 = icmp eq i32 %t33, %a1.last
  br i1 %t44, label %L530, label %L534  ; -> loop.exit / loop.inc
L534:
  %t45 = add nsw i32 %t33, 1
  store i32 %t45, ptr %t30
  br label %L528
L530:
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.15, ptr %a1.first.addr.47
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.48
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t29, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t12, 0
  %a.bounds.52 = extractvalue {ptr, ptr} %t12, 1
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.54 = load i32, ptr %a1.first.addr.53
  %a1.last.addr.55 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.56 = load i32, ptr %a1.last.addr.55
  %t57 = sext i32 %a1.first.54 to i64
  %t58 = sext i32 %a1.last.56 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = icmp slt i64 %t62, 0
  %t64 = select i1 %t63, i64 0, i64 %t62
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
  %a1.first.addr.76 = getelementptr inbounds i32, ptr %a.bounds.65, i32 0
  %a1.first.77 = load i32, ptr %a1.first.addr.76
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.65, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = sext i32 %a1.first.77 to i64
  %t81 = sext i32 %a1.last.79 to i64
  %t82 = sub i64 %t81, %t80
  %t83 = add i64 %t82, 1
  %t84 = icmp sgt i64 %t80, %t81
  %t85 = select i1 %t84, i64 0, i64 %t83
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.87 = load i32, ptr %a1.first.addr.86
  %a1.last.addr.88 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.89 = load i32, ptr %a1.last.addr.88
  %t90 = sext i32 %a1.first.87 to i64
  %t91 = sext i32 %a1.last.89 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %a1.first.addr.96 = getelementptr inbounds i32, ptr %a.bounds.52, i32 0
  %a1.first.97 = load i32, ptr %a1.first.addr.96
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.52, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = sext i32 %a1.first.97 to i64
  %t101 = sext i32 %a1.last.99 to i64
  %t102 = sub i64 %t101, %t100
  %t103 = add i64 %t102, 1
  %t104 = icmp sgt i64 %t100, %t101
  %t105 = select i1 %t104, i64 0, i64 %t103
  %t106 = icmp ne i64 %t85, 0
  %t107 = icmp ne i64 %t105, 0
  %t108 = or i1 %t106, %t107
  %t109 = icmp ne i64 %t75, %t95
  %t110 = and i1 %t109, %t108
  br i1 %t110, label %L535, label %L536, !prof !0
L535:
  br label %L533  ; length check failed
L536:
  %a.data.111 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.111, i64 %t64, i1 false)
  ; [sparrow-encoding.adb:307:7]
  ; ASSIGN Last :=
  %t113 = load {ptr, ptr}, ptr %into_s12037
  %a.bounds.114 = extractvalue {ptr, ptr} %t113, 1
  %a1.first.addr.115 = getelementptr inbounds i32, ptr %a.bounds.114, i32 0
  %a1.first.116 = load i32, ptr %a1.first.addr.115
  %t117 = add i32 0, 1
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.116, i32 %t117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L537, label %L538, !prof !0
L537:
  br label %L533  ; arithmetic overflow
L538:
  %t125 = icmp sge i32 %t120, 0
  %t126 = icmp sle i32 %t120, 2147483647
  %t127 = and i1 %t125, %t126
  br i1 %t127, label %L540, label %L539, !prof !1
L539:
  br label %L533  ; bound check
L540:
  store i32 %t120, ptr %last_s12038  ; assignment
  ; [sparrow-encoding.adb:308:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12039  ; assignment
  ; [sparrow-encoding.adb:309:7]
  ; IF statement
  ; -- evaluate condition
  %t131 = load {ptr, ptr}, ptr %source_s12036
  %a.bounds.132 = extractvalue {ptr, ptr} %t131, 1
  %a1.last.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 1
  %a1.last.134 = load i32, ptr %a1.last.addr.133
  %t135 = add i32 0, 2147483647  ; Last'LAST
  %t136 = icmp eq i32 %a1.last.134, %t135
  %t137 = zext i1 %t136 to i8
  %t138 = icmp ne i8 %t137, 0
  br i1 %t138, label %L542, label %L543  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L542:
  ; [sparrow-encoding.adb:310:10]
  ; RETURN from Percent_Decode
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L543:
  br label %L541
  ; -- END IF
L541:
  ; [sparrow-encoding.adb:313:7]
  ; LOOP (anonymous)
  %iteration.mark.140 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L544
  ; -- loop header (L544)
L544:
  ; -- WHILE condition
  %t141 = load i32, ptr %next_s12041
  %t143 = load {ptr, ptr}, ptr %source_s12036
  %a.bounds.144 = extractvalue {ptr, ptr} %t143, 1
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.144, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = icmp sle i32 %t141, %a1.last.146
  %t148 = zext i1 %t147 to i8
  %t149 = icmp ne i8 %t148, 0
  br i1 %t149, label %L545, label %L546  ; WHILE cond -> body/exit
  ; -- loop body (L545)
L545:
  ; [sparrow-encoding.adb:315:10]
  ; IF statement
  ; -- evaluate condition
  %t150 = load i32, ptr %last_s12038, !range !7
  %t152 = load {ptr, ptr}, ptr %into_s12037
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp sge i32 %t150, %a1.last.155
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br i1 %t158, label %L548, label %L549  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L548:
  ; [sparrow-encoding.adb:316:13]
  ; RETURN from Percent_Decode
  %ss.mark.held.159 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.159)  ; leaving every secondary stack master
  ret void
L549:
  br label %L547
  ; -- END IF
L547:
  ; [sparrow-encoding.adb:319:10]
  ; ASSIGN Last :=
  %t160 = load i32, ptr %last_s12038, !range !7
  %t161 = add i32 0, 1
  %t163 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t160, i32 %t161)
  %t164 = extractvalue {i32, i1} %t163, 0
  %t165 = extractvalue {i32, i1} %t163, 1
  br i1 %t165, label %L550, label %L551, !prof !0
L550:
  br label %L533  ; arithmetic overflow
L551:
  %t169 = icmp sge i32 %t164, 0
  %t170 = icmp sle i32 %t164, 2147483647
  %t171 = and i1 %t169, %t170
  br i1 %t171, label %L553, label %L552, !prof !1
L552:
  br label %L533  ; bound check
L553:
  store i32 %t164, ptr %last_s12038  ; assignment
  ; [sparrow-encoding.adb:320:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Source (symbol)
  %t172 = load {ptr, ptr}, ptr %source_s12036
  %a.data.173 = extractvalue {ptr, ptr} %t172, 0
  %a.bounds.174 = extractvalue {ptr, ptr} %t172, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %t179 = load i32, ptr %next_s12041
  %a.last = sext i32 %t179 to i64
  %t181 = sext i32 %a1.first.176 to i64
  %t182 = sext i32 %a1.last.178 to i64
  %index.offset = sub i64 %a.last, %t181  ; index - first
  %t184 = sub i64 %t182, %t181
  %t185 = add i64 %t184, 1
  %t186 = icmp slt i64 %t185, 1
  %index.room = select i1 %t186, i64 0, i64 %t185  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L555, label %L556, !prof !0
L555:
  br label %L533  ; index check failed
L556:
  %t189 = sext i32 %t179 to i64
  %t190 = sext i32 %a1.first.176 to i64
  %elt.offset = sub nsw i64 %t189, %t190  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data.173, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t194 = add i8 0, 37
  %t195 = icmp eq i8 %a.elt, %t194
  %t196 = zext i1 %t195 to i8
  %t197 = icmp ne i8 %t196, 0
  br i1 %t197, label %L557, label %L558  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L557:
  ; [sparrow-encoding.adb:321:13]
  ; IF statement
  ; -- evaluate condition
  %t198 = load i32, ptr %next_s12041
  %t200 = load {ptr, ptr}, ptr %source_s12036
  %a.bounds.201 = extractvalue {ptr, ptr} %t200, 1
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.203 = load i32, ptr %a1.last.addr.202
  %t204 = add i32 0, 2
  %t206 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.203, i32 %t204)
  %t207 = extractvalue {i32, i1} %t206, 0
  %t208 = extractvalue {i32, i1} %t206, 1
  br i1 %t208, label %L560, label %L561, !prof !0
L560:
  br label %L533  ; arithmetic overflow
L561:
  %t209 = icmp sgt i32 %t198, %t207
  %t210 = zext i1 %t209 to i8
  %t211 = icmp ne i8 %t210, 0
  br label %Lorelse_check564
Lorelse_check564:
  br i1 %t211, label %Lorelse_done563, label %Lorelse_right562
Lorelse_right562:
  ; apply Hex (function)
  ; apply Source (symbol)
  %t212 = load {ptr, ptr}, ptr %source_s12036
  %a.data.213 = extractvalue {ptr, ptr} %t212, 0
  %a.bounds.214 = extractvalue {ptr, ptr} %t212, 1
  %a1.first.addr.215 = getelementptr inbounds i32, ptr %a.bounds.214, i32 0
  %a1.first.216 = load i32, ptr %a1.first.addr.215
  %a1.last.addr.217 = getelementptr inbounds i32, ptr %a.bounds.214, i32 1
  %a1.last.218 = load i32, ptr %a1.last.addr.217
  %t219 = load i32, ptr %next_s12041
  %t220 = add i32 0, 1
  %t222 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t219, i32 %t220)
  %t223 = extractvalue {i32, i1} %t222, 0
  %t224 = extractvalue {i32, i1} %t222, 1
  br i1 %t224, label %L565, label %L566, !prof !0
L565:
  br label %L533  ; arithmetic overflow
L566:
  %a.last.225 = sext i32 %t223 to i64
  %t226 = sext i32 %a1.first.216 to i64
  %t227 = sext i32 %a1.last.218 to i64
  %index.offset.228 = sub i64 %a.last.225, %t226  ; index - first
  %t229 = sub i64 %t227, %t226
  %t230 = add i64 %t229, 1
  %t231 = icmp slt i64 %t230, 1
  %index.room.232 = select i1 %t231, i64 0, i64 %t230  ; the elements
  %index.outside.233 = icmp uge i64 %index.offset.228, %index.room.232
  br i1 %index.outside.233, label %L567, label %L568, !prof !0
L567:
  br label %L533  ; index check failed
L568:
  %t234 = sext i32 %t223 to i64
  %t235 = sext i32 %a1.first.216 to i64
  %elt.offset.236 = sub nsw i64 %t234, %t235  ; index - A'FIRST
  %a.elt.addr.237 = getelementptr inbounds i8, ptr %a.data.213, i64 %elt.offset.236  ; &A (I)
  %a.elt.238 = load i8, ptr %a.elt.addr.237  ; A (I)
  %t241 = zext i8 %a.elt.238 to i32
  %t242 = icmp sge i32 %t241, 0
  %t243 = icmp sle i32 %t241, 255
  %t244 = and i1 %t242, %t243
  br i1 %t244, label %L570, label %L569, !prof !1
L569:
  br label %L533  ; bound check
L570:
  %t245 = call i32 @hex_s12042(ptr %__frame_base, i8 %a.elt.238)
  %t246 = add i32 0, 0
  %t247 = icmp slt i32 %t245, %t246
  %t248 = zext i1 %t247 to i8
  %t249 = icmp ne i8 %t248, 0
  br label %Lorelse_merge571
Lorelse_merge571:
  br label %Lorelse_done563
Lorelse_done563:
  %t250 = phi i1 [ true, %Lorelse_check564 ], [ %t249, %Lorelse_merge571 ]
  %t251 = zext i1 %t250 to i8
  %t252 = icmp ne i8 %t251, 0
  br label %Lorelse_check574
Lorelse_check574:
  br i1 %t252, label %Lorelse_done573, label %Lorelse_right572
Lorelse_right572:
  ; apply Hex (function)
  ; apply Source (symbol)
  %t253 = load {ptr, ptr}, ptr %source_s12036
  %a.data.254 = extractvalue {ptr, ptr} %t253, 0
  %a.bounds.255 = extractvalue {ptr, ptr} %t253, 1
  %a1.first.addr.256 = getelementptr inbounds i32, ptr %a.bounds.255, i32 0
  %a1.first.257 = load i32, ptr %a1.first.addr.256
  %a1.last.addr.258 = getelementptr inbounds i32, ptr %a.bounds.255, i32 1
  %a1.last.259 = load i32, ptr %a1.last.addr.258
  %t260 = load i32, ptr %next_s12041
  %t261 = add i32 0, 2
  %t263 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t260, i32 %t261)
  %t264 = extractvalue {i32, i1} %t263, 0
  %t265 = extractvalue {i32, i1} %t263, 1
  br i1 %t265, label %L575, label %L576, !prof !0
L575:
  br label %L533  ; arithmetic overflow
L576:
  %a.last.266 = sext i32 %t264 to i64
  %t267 = sext i32 %a1.first.257 to i64
  %t268 = sext i32 %a1.last.259 to i64
  %index.offset.269 = sub i64 %a.last.266, %t267  ; index - first
  %t270 = sub i64 %t268, %t267
  %t271 = add i64 %t270, 1
  %t272 = icmp slt i64 %t271, 1
  %index.room.273 = select i1 %t272, i64 0, i64 %t271  ; the elements
  %index.outside.274 = icmp uge i64 %index.offset.269, %index.room.273
  br i1 %index.outside.274, label %L577, label %L578, !prof !0
L577:
  br label %L533  ; index check failed
L578:
  %t275 = sext i32 %t264 to i64
  %t276 = sext i32 %a1.first.257 to i64
  %elt.offset.277 = sub nsw i64 %t275, %t276  ; index - A'FIRST
  %a.elt.addr.278 = getelementptr inbounds i8, ptr %a.data.254, i64 %elt.offset.277  ; &A (I)
  %a.elt.279 = load i8, ptr %a.elt.addr.278  ; A (I)
  %t282 = zext i8 %a.elt.279 to i32
  %t283 = icmp sge i32 %t282, 0
  %t284 = icmp sle i32 %t282, 255
  %t285 = and i1 %t283, %t284
  br i1 %t285, label %L580, label %L579, !prof !1
L579:
  br label %L533  ; bound check
L580:
  %t286 = call i32 @hex_s12042(ptr %__frame_base, i8 %a.elt.279)
  %t287 = add i32 0, 0
  %t288 = icmp slt i32 %t286, %t287
  %t289 = zext i1 %t288 to i8
  %t290 = icmp ne i8 %t289, 0
  br label %Lorelse_merge581
Lorelse_merge581:
  br label %Lorelse_done573
Lorelse_done573:
  %t291 = phi i1 [ true, %Lorelse_check574 ], [ %t290, %Lorelse_merge581 ]
  %t292 = zext i1 %t291 to i8
  %t293 = icmp ne i8 %t292, 0
  br i1 %t293, label %L582, label %L583  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L582:
  ; [sparrow-encoding.adb:322:16]
  ; RETURN from Percent_Decode
  %ss.mark.held.294 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.294)  ; leaving every secondary stack master
  ret void
L583:
  br label %L559
  ; -- END IF
L559:
  ; [sparrow-encoding.adb:324:13]
  ; ASSIGN indexed/slice :=
  %t295 = load {ptr, ptr}, ptr %into_s12037
  %a.data.296 = extractvalue {ptr, ptr} %t295, 0
  %a.bounds.297 = extractvalue {ptr, ptr} %t295, 1
  %a1.first.addr.298 = getelementptr inbounds i32, ptr %a.bounds.297, i32 0
  %a1.first.299 = load i32, ptr %a1.first.addr.298
  %a1.last.addr.300 = getelementptr inbounds i32, ptr %a.bounds.297, i32 1
  %a1.last.301 = load i32, ptr %a1.last.addr.300
  %t302 = load i32, ptr %last_s12038, !range !7
  %a.last.303 = sext i32 %t302 to i64
  %t304 = sext i32 %a1.first.299 to i64
  %t305 = sext i32 %a1.last.301 to i64
  %index.offset.306 = sub i64 %a.last.303, %t304  ; index - first
  %t307 = sub i64 %t305, %t304
  %t308 = add i64 %t307, 1
  %t309 = icmp slt i64 %t308, 1
  %index.room.310 = select i1 %t309, i64 0, i64 %t308  ; the elements
  %index.outside.311 = icmp uge i64 %index.offset.306, %index.room.310
  br i1 %index.outside.311, label %L584, label %L585, !prof !0
L584:
  br label %L533  ; index check failed
L585:
  %t312 = sext i32 %t302 to i64
  %t313 = sext i32 %a1.first.299 to i64
  %elt.offset.314 = sub nsw i64 %t312, %t313  ; index - A'FIRST
  %a.elt.addr.315 = getelementptr inbounds i8, ptr %a.data.296, i64 %elt.offset.314  ; &A (I)
  ; apply Hex (function)
  ; apply Source (symbol)
  %t317 = load {ptr, ptr}, ptr %source_s12036
  %a.data.318 = extractvalue {ptr, ptr} %t317, 0
  %a.bounds.319 = extractvalue {ptr, ptr} %t317, 1
  %a1.first.addr.320 = getelementptr inbounds i32, ptr %a.bounds.319, i32 0
  %a1.first.321 = load i32, ptr %a1.first.addr.320
  %a1.last.addr.322 = getelementptr inbounds i32, ptr %a.bounds.319, i32 1
  %a1.last.323 = load i32, ptr %a1.last.addr.322
  %t324 = load i32, ptr %next_s12041
  %t325 = add i32 0, 1
  %t327 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t324, i32 %t325)
  %t328 = extractvalue {i32, i1} %t327, 0
  %t329 = extractvalue {i32, i1} %t327, 1
  br i1 %t329, label %L586, label %L587, !prof !0
L586:
  br label %L533  ; arithmetic overflow
L587:
  %a.last.330 = sext i32 %t328 to i64
  %t331 = sext i32 %a1.first.321 to i64
  %t332 = sext i32 %a1.last.323 to i64
  %index.offset.333 = sub i64 %a.last.330, %t331  ; index - first
  %t334 = sub i64 %t332, %t331
  %t335 = add i64 %t334, 1
  %t336 = icmp slt i64 %t335, 1
  %index.room.337 = select i1 %t336, i64 0, i64 %t335  ; the elements
  %index.outside.338 = icmp uge i64 %index.offset.333, %index.room.337
  br i1 %index.outside.338, label %L588, label %L589, !prof !0
L588:
  br label %L533  ; index check failed
L589:
  %t339 = sext i32 %t328 to i64
  %t340 = sext i32 %a1.first.321 to i64
  %elt.offset.341 = sub nsw i64 %t339, %t340  ; index - A'FIRST
  %a.elt.addr.342 = getelementptr inbounds i8, ptr %a.data.318, i64 %elt.offset.341  ; &A (I)
  %a.elt.343 = load i8, ptr %a.elt.addr.342  ; A (I)
  %t346 = zext i8 %a.elt.343 to i32
  %t347 = icmp sge i32 %t346, 0
  %t348 = icmp sle i32 %t346, 255
  %t349 = and i1 %t347, %t348
  br i1 %t349, label %L591, label %L590, !prof !1
L590:
  br label %L533  ; bound check
L591:
  %t350 = call i32 @hex_s12042(ptr %__frame_base, i8 %a.elt.343)
  %t351 = add i32 0, 16
  %t353 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t350, i32 %t351)
  %t354 = extractvalue {i32, i1} %t353, 0
  %t355 = extractvalue {i32, i1} %t353, 1
  br i1 %t355, label %L592, label %L593, !prof !0
L592:
  br label %L533  ; arithmetic overflow
L593:
  ; apply Hex (function)
  ; apply Source (symbol)
  %t356 = load {ptr, ptr}, ptr %source_s12036
  %a.data.357 = extractvalue {ptr, ptr} %t356, 0
  %a.bounds.358 = extractvalue {ptr, ptr} %t356, 1
  %a1.first.addr.359 = getelementptr inbounds i32, ptr %a.bounds.358, i32 0
  %a1.first.360 = load i32, ptr %a1.first.addr.359
  %a1.last.addr.361 = getelementptr inbounds i32, ptr %a.bounds.358, i32 1
  %a1.last.362 = load i32, ptr %a1.last.addr.361
  %t363 = load i32, ptr %next_s12041
  %t364 = add i32 0, 2
  %t366 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t363, i32 %t364)
  %t367 = extractvalue {i32, i1} %t366, 0
  %t368 = extractvalue {i32, i1} %t366, 1
  br i1 %t368, label %L594, label %L595, !prof !0
L594:
  br label %L533  ; arithmetic overflow
L595:
  %a.last.369 = sext i32 %t367 to i64
  %t370 = sext i32 %a1.first.360 to i64
  %t371 = sext i32 %a1.last.362 to i64
  %index.offset.372 = sub i64 %a.last.369, %t370  ; index - first
  %t373 = sub i64 %t371, %t370
  %t374 = add i64 %t373, 1
  %t375 = icmp slt i64 %t374, 1
  %index.room.376 = select i1 %t375, i64 0, i64 %t374  ; the elements
  %index.outside.377 = icmp uge i64 %index.offset.372, %index.room.376
  br i1 %index.outside.377, label %L596, label %L597, !prof !0
L596:
  br label %L533  ; index check failed
L597:
  %t378 = sext i32 %t367 to i64
  %t379 = sext i32 %a1.first.360 to i64
  %elt.offset.380 = sub nsw i64 %t378, %t379  ; index - A'FIRST
  %a.elt.addr.381 = getelementptr inbounds i8, ptr %a.data.357, i64 %elt.offset.380  ; &A (I)
  %a.elt.382 = load i8, ptr %a.elt.addr.381  ; A (I)
  %t385 = zext i8 %a.elt.382 to i32
  %t386 = icmp sge i32 %t385, 0
  %t387 = icmp sle i32 %t385, 255
  %t388 = and i1 %t386, %t387
  br i1 %t388, label %L599, label %L598, !prof !1
L598:
  br label %L533  ; bound check
L599:
  %t389 = call i32 @hex_s12042(ptr %__frame_base, i8 %a.elt.382)
  %t391 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t354, i32 %t389)
  %t392 = extractvalue {i32, i1} %t391, 0
  %t393 = extractvalue {i32, i1} %t391, 1
  br i1 %t393, label %L600, label %L601, !prof !0
L600:
  br label %L533  ; arithmetic overflow
L601:
  %t394 = icmp slt i32 %t392, 0
  br i1 %t394, label %L604, label %L602, !prof !0
L602:
  %t395 = icmp sgt i32 %t392, 255
  br i1 %t395, label %L604, label %L603, !prof !0
L604:
  br label %L533  ; 'VAL
L603:
  %t396 = trunc i32 %t392 to i8
  %t399 = zext i8 %t396 to i32
  %t400 = icmp sge i32 %t399, 0
  %t401 = icmp sle i32 %t399, 255
  %t402 = and i1 %t400, %t401
  br i1 %t402, label %L606, label %L605, !prof !1
L605:
  br label %L533  ; bound check
L606:
  store i8 %t396, ptr %a.elt.addr.315  ; assignment
  ; [sparrow-encoding.adb:325:13]
  ; ASSIGN Next :=
  %t403 = load i32, ptr %next_s12041
  %t404 = add i32 0, 3
  %t406 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t403, i32 %t404)
  %t407 = extractvalue {i32, i1} %t406, 0
  %t408 = extractvalue {i32, i1} %t406, 1
  br i1 %t408, label %L607, label %L608, !prof !0
L607:
  br label %L533  ; arithmetic overflow
L608:
  store i32 %t407, ptr %next_s12041  ; assignment
  br label %L554
L558:
  ; -- ELSE branch
  ; [sparrow-encoding.adb:327:13]
  ; ASSIGN indexed/slice :=
  %t410 = load {ptr, ptr}, ptr %into_s12037
  %a.data.411 = extractvalue {ptr, ptr} %t410, 0
  %a.bounds.412 = extractvalue {ptr, ptr} %t410, 1
  %a1.first.addr.413 = getelementptr inbounds i32, ptr %a.bounds.412, i32 0
  %a1.first.414 = load i32, ptr %a1.first.addr.413
  %a1.last.addr.415 = getelementptr inbounds i32, ptr %a.bounds.412, i32 1
  %a1.last.416 = load i32, ptr %a1.last.addr.415
  %t417 = load i32, ptr %last_s12038, !range !7
  %a.last.418 = sext i32 %t417 to i64
  %t419 = sext i32 %a1.first.414 to i64
  %t420 = sext i32 %a1.last.416 to i64
  %index.offset.421 = sub i64 %a.last.418, %t419  ; index - first
  %t422 = sub i64 %t420, %t419
  %t423 = add i64 %t422, 1
  %t424 = icmp slt i64 %t423, 1
  %index.room.425 = select i1 %t424, i64 0, i64 %t423  ; the elements
  %index.outside.426 = icmp uge i64 %index.offset.421, %index.room.425
  br i1 %index.outside.426, label %L609, label %L610, !prof !0
L609:
  br label %L533  ; index check failed
L610:
  %t427 = sext i32 %t417 to i64
  %t428 = sext i32 %a1.first.414 to i64
  %elt.offset.429 = sub nsw i64 %t427, %t428  ; index - A'FIRST
  %a.elt.addr.430 = getelementptr inbounds i8, ptr %a.data.411, i64 %elt.offset.429  ; &A (I)
  ; [sparrow-encoding.adb:327:29]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t431 = load i8, ptr %plus_is_space_s12040, !range !10
  %t432 = icmp ne i8 %t431, 0
  br label %Landthen_check614
Landthen_check614:
  br i1 %t432, label %Landthen_right612, label %Landthen_done613
Landthen_right612:
  ; apply Source (symbol)
  %t433 = load {ptr, ptr}, ptr %source_s12036
  %a.data.434 = extractvalue {ptr, ptr} %t433, 0
  %a.bounds.435 = extractvalue {ptr, ptr} %t433, 1
  %a1.first.addr.436 = getelementptr inbounds i32, ptr %a.bounds.435, i32 0
  %a1.first.437 = load i32, ptr %a1.first.addr.436
  %a1.last.addr.438 = getelementptr inbounds i32, ptr %a.bounds.435, i32 1
  %a1.last.439 = load i32, ptr %a1.last.addr.438
  %t440 = load i32, ptr %next_s12041
  %a.last.441 = sext i32 %t440 to i64
  %t442 = sext i32 %a1.first.437 to i64
  %t443 = sext i32 %a1.last.439 to i64
  %index.offset.444 = sub i64 %a.last.441, %t442  ; index - first
  %t445 = sub i64 %t443, %t442
  %t446 = add i64 %t445, 1
  %t447 = icmp slt i64 %t446, 1
  %index.room.448 = select i1 %t447, i64 0, i64 %t446  ; the elements
  %index.outside.449 = icmp uge i64 %index.offset.444, %index.room.448
  br i1 %index.outside.449, label %L615, label %L616, !prof !0
L615:
  br label %L533  ; index check failed
L616:
  %t450 = sext i32 %t440 to i64
  %t451 = sext i32 %a1.first.437 to i64
  %elt.offset.452 = sub nsw i64 %t450, %t451  ; index - A'FIRST
  %a.elt.addr.453 = getelementptr inbounds i8, ptr %a.data.434, i64 %elt.offset.452  ; &A (I)
  %a.elt.454 = load i8, ptr %a.elt.addr.453  ; A (I)
  %t455 = add i8 0, 43
  %t456 = icmp eq i8 %a.elt.454, %t455
  %t457 = zext i1 %t456 to i8
  %t458 = icmp ne i8 %t457, 0
  br label %Landthen_merge617
Landthen_merge617:
  br label %Landthen_done613
Landthen_done613:
  %t459 = phi i1 [ false, %Landthen_check614 ], [ %t458, %Landthen_merge617 ]
  %t460 = zext i1 %t459 to i8
  %t461 = icmp ne i8 %t460, 0
  br i1 %t461, label %L618, label %L619  ; IF expression condition
L618:
  %t462 = add i8 0, 32
  br label %L620
L620:
  br label %L611
L619:
  ; apply Source (symbol)
  %t463 = load {ptr, ptr}, ptr %source_s12036
  %a.data.464 = extractvalue {ptr, ptr} %t463, 0
  %a.bounds.465 = extractvalue {ptr, ptr} %t463, 1
  %a1.first.addr.466 = getelementptr inbounds i32, ptr %a.bounds.465, i32 0
  %a1.first.467 = load i32, ptr %a1.first.addr.466
  %a1.last.addr.468 = getelementptr inbounds i32, ptr %a.bounds.465, i32 1
  %a1.last.469 = load i32, ptr %a1.last.addr.468
  %t470 = load i32, ptr %next_s12041
  %a.last.471 = sext i32 %t470 to i64
  %t472 = sext i32 %a1.first.467 to i64
  %t473 = sext i32 %a1.last.469 to i64
  %index.offset.474 = sub i64 %a.last.471, %t472  ; index - first
  %t475 = sub i64 %t473, %t472
  %t476 = add i64 %t475, 1
  %t477 = icmp slt i64 %t476, 1
  %index.room.478 = select i1 %t477, i64 0, i64 %t476  ; the elements
  %index.outside.479 = icmp uge i64 %index.offset.474, %index.room.478
  br i1 %index.outside.479, label %L621, label %L622, !prof !0
L621:
  br label %L533  ; index check failed
L622:
  %t480 = sext i32 %t470 to i64
  %t481 = sext i32 %a1.first.467 to i64
  %elt.offset.482 = sub nsw i64 %t480, %t481  ; index - A'FIRST
  %a.elt.addr.483 = getelementptr inbounds i8, ptr %a.data.464, i64 %elt.offset.482  ; &A (I)
  %a.elt.484 = load i8, ptr %a.elt.addr.483  ; A (I)
  br label %L623
L623:
  br label %L611
L611:
  %t485 = phi i8 [ %t462, %L620 ], [ %a.elt.484, %L623 ]
  %t488 = zext i8 %t485 to i32
  %t489 = icmp sge i32 %t488, 0
  %t490 = icmp sle i32 %t488, 255
  %t491 = and i1 %t489, %t490
  br i1 %t491, label %L625, label %L624, !prof !1
L624:
  br label %L533  ; bound check
L625:
  store i8 %t485, ptr %a.elt.addr.430  ; assignment
  ; [sparrow-encoding.adb:328:13]
  ; ASSIGN Next :=
  %t492 = load i32, ptr %next_s12041
  %t493 = add i32 0, 1
  %t495 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t492, i32 %t493)
  %t496 = extractvalue {i32, i1} %t495, 0
  %t497 = extractvalue {i32, i1} %t495, 1
  br i1 %t497, label %L626, label %L627, !prof !0
L626:
  br label %L533  ; arithmetic overflow
L627:
  store i32 %t496, ptr %next_s12041  ; assignment
  br label %L554
  ; -- END IF
L554:
  ; -- back to loop header
  br label %L544
  ; -- END LOOP (L546)
L546:
  ; [sparrow-encoding.adb:332:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12039  ; assignment
  %ss.mark.held.501 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.501)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Hex (nested)
  ; [sparrow-encoding.adb:299:7]
; ============================================================
define internal i32 @hex_s12042(ptr %__parent_frame, i8 %p0) inlinehint {
entry:
  %symbol_s12043 = alloca i8
  store i8 %p0, ptr %symbol_s12043
  ; [sparrow-encoding.adb:300:10]
  ; RETURN from Hex
  ; [sparrow-encoding.adb:300:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %symbol_s12043
  ; -- dispatch 4 alternative(s): 22 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L634 [ i8 48, label %L631 i8 49, label %L631 i8 50, label %L631 i8 51, label %L631 i8 52, label %L631 i8 53, label %L631 i8 54, label %L631 i8 55, label %L631 i8 56, label %L631 i8 57, label %L631 i8 97, label %L632 i8 98, label %L632 i8 99, label %L632 i8 100, label %L632 i8 101, label %L632 i8 102, label %L632 i8 65, label %L633 i8 66, label %L633 i8 67, label %L633 i8 68, label %L633 i8 69, label %L633 i8 70, label %L633 ]
  ; -- CASE expression alternatives
L631:
  %t7 = load i8, ptr %symbol_s12043
  %t8 = zext i8 %t7 to i32
  %t10 = add i8 0, 48
  %t11 = zext i8 %t10 to i32
  %t13 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t8, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L635, label %L636, !prof !0
L635:
  br label %L637
L637:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L636:
  br label %L638
L638:
  br label %L630
L632:
  %t18 = load i8, ptr %symbol_s12043
  %t19 = zext i8 %t18 to i32
  %t21 = add i8 0, 97
  %t22 = zext i8 %t21 to i32
  %t24 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t19, i32 %t22)
  %t25 = extractvalue {i32, i1} %t24, 0
  %t26 = extractvalue {i32, i1} %t24, 1
  br i1 %t26, label %L639, label %L640, !prof !0
L639:
  br label %L637  ; arithmetic overflow
L640:
  %t27 = add i32 0, 10
  %t29 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t25, i32 %t27)
  %t30 = extractvalue {i32, i1} %t29, 0
  %t31 = extractvalue {i32, i1} %t29, 1
  br i1 %t31, label %L641, label %L642, !prof !0
L641:
  br label %L637  ; arithmetic overflow
L642:
  br label %L643
L643:
  br label %L630
L633:
  %t33 = load i8, ptr %symbol_s12043
  %t34 = zext i8 %t33 to i32
  %t36 = add i8 0, 65
  %t37 = zext i8 %t36 to i32
  %t39 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t34, i32 %t37)
  %t40 = extractvalue {i32, i1} %t39, 0
  %t41 = extractvalue {i32, i1} %t39, 1
  br i1 %t41, label %L644, label %L645, !prof !0
L644:
  br label %L637  ; arithmetic overflow
L645:
  %t42 = add i32 0, 10
  %t44 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t40, i32 %t42)
  %t45 = extractvalue {i32, i1} %t44, 0
  %t46 = extractvalue {i32, i1} %t44, 1
  br i1 %t46, label %L646, label %L647, !prof !0
L646:
  br label %L637  ; arithmetic overflow
L647:
  br label %L648
L648:
  br label %L630
L634:
  %t47 = add i32 0, 1
  %t50 = sub nsw i32 0, %t47  ; wrapping here is erroneous or impossible
  br label %L649
L649:
  br label %L630
L630:
  %t51 = phi i32 [ %t14, %L638 ], [ %t30, %L643 ], [ %t45, %L648 ], [ %t50, %L649 ]
  ret i32 %t51
}


; ============================================================
; FUNCTION Query_Value
  ; [sparrow-encoding.adb:339:4]
; ============================================================
define i64 @sparrow__encoding__query_value_s3594794341({ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %query_s12044 = alloca {ptr, ptr}
  %name_s12045 = alloca {ptr, ptr}
  %start_s12046 = alloca i32
  %stop_s12047 = alloca i32
  %equals_s12048 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t185 = alloca i1  ; whether the elements agree
  %t195 = alloca [8 x i8]  ; record aggregate
  %a.bounds.slot.241 = alloca [2 x i32]  ; bounds for 1 dims
  %t275 = alloca i1  ; whether the elements agree
  %t282 = alloca [8 x i8]  ; record aggregate
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L651, label %L650, !prof !1  ; stack extent probe
L650:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L651
L651:
  store {ptr, ptr} %p0, ptr %query_s12044
  store {ptr, ptr} %p1, ptr %name_s12045
  ; [sparrow-encoding.adb:340:7]
  ; VAR Start : i32
  %t6 = load {ptr, ptr}, ptr %query_s12044
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12046
  ; [sparrow-encoding.adb:342:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %query_s12044
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t15 = add i32 0, 2147483647  ; Last'LAST
  %t16 = icmp eq i32 %a1.last, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L653, label %L654  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L653:
  ; [sparrow-encoding.adb:343:10]
  ; RETURN from Query_Value
  %t20 = load i64, ptr @sparrow__encoding__empty, align 1  ; the result travels in registers
  ret i64 %t20
L654:
  br label %L652
  ; -- END IF
L652:
  ; [sparrow-encoding.adb:346:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L655
  ; -- loop header (L655)
L655:
  ; -- WHILE condition
  %t22 = load i32, ptr %start_s12046
  %t24 = load {ptr, ptr}, ptr %query_s12044
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.last.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.27 = load i32, ptr %a1.last.addr.26
  %t28 = icmp sle i32 %t22, %a1.last.27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L656, label %L657  ; WHILE cond -> body/exit
  ; -- loop body (L656)
L656:
  ; [sparrow-encoding.adb:348:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-encoding.adb:349:13]
  ; VAR Stop : i32
  %t31 = load i32, ptr %start_s12046
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t31, ptr %stop_s12047
  ; [sparrow-encoding.adb:350:13]
  ; VAR Equals : i32
  %t32 = add i32 0, 0
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t32, ptr %equals_s12048
  ; [sparrow-encoding.adb:352:13]
  ; LOOP (anonymous)
  %iteration.mark.33 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L658
  ; -- loop header (L658)
L658:
  ; -- WHILE condition
  %t34 = load i32, ptr %stop_s12047
  %t36 = load {ptr, ptr}, ptr %query_s12044
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
  %a1.last.addr.38 = getelementptr inbounds i32, ptr %a.bounds.37, i32 1
  %a1.last.39 = load i32, ptr %a1.last.addr.38
  %t40 = icmp sle i32 %t34, %a1.last.39
  %t41 = zext i1 %t40 to i8
  %t42 = icmp ne i8 %t41, 0
  br label %Landthen_check663
Landthen_check663:
  br i1 %t42, label %Landthen_right661, label %Landthen_done662
Landthen_right661:
  ; apply Query (symbol)
  %t43 = load {ptr, ptr}, ptr %query_s12044
  %a.data = extractvalue {ptr, ptr} %t43, 0
  %a.bounds.45 = extractvalue {ptr, ptr} %t43, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds.45, i32 0
  %a1.first.47 = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds.45, i32 1
  %a1.last.49 = load i32, ptr %a1.last.addr.48
  %t50 = load i32, ptr %stop_s12047
  %a.last = sext i32 %t50 to i64
  %t52 = sext i32 %a1.first.47 to i64
  %t53 = sext i32 %a1.last.49 to i64
  %index.offset = sub i64 %a.last, %t52  ; index - first
  %t55 = sub i64 %t53, %t52
  %t56 = add i64 %t55, 1
  %t57 = icmp slt i64 %t56, 1
  %index.room = select i1 %t57, i64 0, i64 %t56  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L664, label %L665, !prof !0
L664:
  br label %L666
L666:
  %t60 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t60)  ; index check failed
  unreachable
L665:
  %t61 = sext i32 %t50 to i64
  %t62 = sext i32 %a1.first.47 to i64
  %elt.offset = sub nsw i64 %t61, %t62  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t66 = add i8 0, 38
  %t67 = icmp ne i8 %a.elt, %t66
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br label %Landthen_merge667
Landthen_merge667:
  br label %Landthen_done662
Landthen_done662:
  %t70 = phi i1 [ false, %Landthen_check663 ], [ %t69, %Landthen_merge667 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br i1 %t72, label %L659, label %L660  ; WHILE cond -> body/exit
  ; -- loop body (L659)
L659:
  ; [sparrow-encoding.adb:353:16]
  ; IF statement
  ; -- evaluate condition
  %t73 = load i32, ptr %equals_s12048
  %t74 = add i32 0, 0
  %t75 = icmp eq i32 %t73, %t74
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br label %Landthen_check671
Landthen_check671:
  br i1 %t77, label %Landthen_right669, label %Landthen_done670
Landthen_right669:
  ; apply Query (symbol)
  %t78 = load {ptr, ptr}, ptr %query_s12044
  %a.data.79 = extractvalue {ptr, ptr} %t78, 0
  %a.bounds.80 = extractvalue {ptr, ptr} %t78, 1
  %a1.first.addr.81 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  %a1.first.82 = load i32, ptr %a1.first.addr.81
  %a1.last.addr.83 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  %a1.last.84 = load i32, ptr %a1.last.addr.83
  %t85 = load i32, ptr %stop_s12047
  %a.last.86 = sext i32 %t85 to i64
  %t87 = sext i32 %a1.first.82 to i64
  %t88 = sext i32 %a1.last.84 to i64
  %index.offset.89 = sub i64 %a.last.86, %t87  ; index - first
  %t90 = sub i64 %t88, %t87
  %t91 = add i64 %t90, 1
  %t92 = icmp slt i64 %t91, 1
  %index.room.93 = select i1 %t92, i64 0, i64 %t91  ; the elements
  %index.outside.94 = icmp uge i64 %index.offset.89, %index.room.93
  br i1 %index.outside.94, label %L672, label %L673, !prof !0
L672:
  br label %L666  ; index check failed
L673:
  %t95 = sext i32 %t85 to i64
  %t96 = sext i32 %a1.first.82 to i64
  %elt.offset.97 = sub nsw i64 %t95, %t96  ; index - A'FIRST
  %a.elt.addr.98 = getelementptr inbounds i8, ptr %a.data.79, i64 %elt.offset.97  ; &A (I)
  %a.elt.99 = load i8, ptr %a.elt.addr.98  ; A (I)
  %t100 = add i8 0, 61
  %t101 = icmp eq i8 %a.elt.99, %t100
  %t102 = zext i1 %t101 to i8
  %t103 = icmp ne i8 %t102, 0
  br label %Landthen_merge674
Landthen_merge674:
  br label %Landthen_done670
Landthen_done670:
  %t104 = phi i1 [ false, %Landthen_check671 ], [ %t103, %Landthen_merge674 ]
  %t105 = zext i1 %t104 to i8
  %t106 = icmp ne i8 %t105, 0
  br i1 %t106, label %L675, label %L676  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L675:
  ; [sparrow-encoding.adb:354:19]
  ; ASSIGN Equals :=
  %t107 = load i32, ptr %stop_s12047
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t107, ptr %equals_s12048  ; assignment
  br label %L668
L676:
  br label %L668
  ; -- END IF
L668:
  ; [sparrow-encoding.adb:356:16]
  ; ASSIGN Stop :=
  %t109 = load i32, ptr %stop_s12047
  %t110 = add i32 0, 1
  %t112 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t109, i32 %t110)
  %t113 = extractvalue {i32, i1} %t112, 0
  %t114 = extractvalue {i32, i1} %t112, 1
  br i1 %t114, label %L677, label %L678, !prof !0
L677:
  br label %L666  ; arithmetic overflow
L678:
  store i32 %t113, ptr %stop_s12047  ; assignment
  ; -- back to loop header
  br label %L658
  ; -- END LOOP (L660)
L660:
  ; [sparrow-encoding.adb:359:13]
  ; IF statement
  ; -- evaluate condition
  %t116 = load i32, ptr %equals_s12048
  %t117 = add i32 0, 0
  %t118 = icmp eq i32 %t116, %t117
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br i1 %t120, label %L680, label %L681  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L680:
  ; [sparrow-encoding.adb:360:16]
  ; IF statement
  ; -- evaluate condition
  %t121 = load i32, ptr %stop_s12047
  %t122 = load i32, ptr %start_s12046
  %t123 = icmp sgt i32 %t121, %t122
  %t124 = zext i1 %t123 to i8
  %t125 = icmp ne i8 %t124, 0
  br label %Landthen_check685
Landthen_check685:
  br i1 %t125, label %Landthen_right683, label %Landthen_done684
Landthen_right683:
  ; apply Query (symbol)
  %t126 = load {ptr, ptr}, ptr %query_s12044
  %a.data.127 = extractvalue {ptr, ptr} %t126, 0
  %a.bounds.128 = extractvalue {ptr, ptr} %t126, 1
  %a1.first.addr.129 = getelementptr inbounds i32, ptr %a.bounds.128, i32 0
  %a1.first.130 = load i32, ptr %a1.first.addr.129
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds.128, i32 1
  %a1.last.132 = load i32, ptr %a1.last.addr.131
  %t133 = load i32, ptr %start_s12046
  %t134 = load i32, ptr %stop_s12047
  %t135 = add i32 0, 1
  %t137 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t134, i32 %t135)
  %t138 = extractvalue {i32, i1} %t137, 0
  %t139 = extractvalue {i32, i1} %t137, 1
  br i1 %t139, label %L686, label %L687, !prof !0
L686:
  br label %L666  ; arithmetic overflow
L687:
  %t140 = icmp slt i32 %t133, %a1.first.130
  %t141 = icmp sgt i32 %t133, %a1.last.132
  %t142 = or i1 %t140, %t141
  %t143 = icmp slt i32 %t138, %a1.first.130
  %t144 = or i1 %t142, %t143
  %t145 = icmp sgt i32 %t138, %a1.last.132
  %t146 = or i1 %t144, %t145
  %t147 = icmp sle i32 %t133, %t138
  %t148 = and i1 %t146, %t147
  br i1 %t148, label %L688, label %L689, !prof !0
L688:
  br label %L666  ; slice bound outside array
L689:
  %t149 = sub i32 %t133, %a1.first.130
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.127, i32 %t149  ; &A (slice'FIRST)
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t133, ptr %a1.first.addr.152
  %a1.last.addr.153 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t138, ptr %a1.last.addr.153
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t156 = load {ptr, ptr}, ptr %name_s12045
  %a.bounds.157 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.158 = getelementptr inbounds i32, ptr %a.bounds.157, i32 0
  %a1.first.159 = load i32, ptr %a1.first.addr.158
  %a1.last.addr.160 = getelementptr inbounds i32, ptr %a.bounds.157, i32 1
  %a1.last.161 = load i32, ptr %a1.last.addr.160
  %t162 = sext i32 %a1.first.159 to i64
  %t163 = sext i32 %a1.last.161 to i64
  %t164 = sub i64 %t163, %t162
  %t165 = add i64 %t164, 1
  %t166 = icmp sgt i64 %t162, %t163
  %t167 = select i1 %t166, i64 0, i64 %t165
  %a.bounds.168 = extractvalue {ptr, ptr} %t156, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.168, i32 1
  %a1.last.172 = load i32, ptr %a1.last.addr.171
  %t173 = sext i32 %a1.first.170 to i64
  %t174 = sext i32 %a1.last.172 to i64
  %t175 = sub i64 %t174, %t173
  %t176 = add i64 %t175, 1
  %t177 = icmp sgt i64 %t173, %t174
  %t178 = select i1 %t177, i64 0, i64 %t176
  %t179 = icmp eq i64 %t167, %t178
  %a.data.180 = extractvalue {ptr, ptr} %fat, 0
  %a.data.181 = extractvalue {ptr, ptr} %t156, 0
  %t182 = icmp eq i64 %t167, 0
  %t183 = icmp eq i64 %t178, 0
  %t184 = and i1 %t182, %t183
  store i1 %t179, ptr %t185
  br i1 %t179, label %L690, label %L691
L690:
  %t186 = call i32 @memcmp (ptr %a.data.180, ptr %a.data.181, i64 %t167)
  %t187 = icmp eq i32 %t186, 0
  store i1 %t187, ptr %t185
  br label %L691
L691:
  %t188 = load i1, ptr %t185
  %t189 = or i1 %t184, %t188
  %t190 = zext i1 %t189 to i8
  %t191 = icmp ne i8 %t190, 0
  br label %Landthen_merge692
Landthen_merge692:
  br label %Landthen_done684
Landthen_done684:
  %t192 = phi i1 [ false, %Landthen_check685 ], [ %t191, %Landthen_merge692 ]
  %t193 = zext i1 %t192 to i8
  %t194 = icmp ne i8 %t193, 0
  br i1 %t194, label %L693, label %L694  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L693:
  ; [sparrow-encoding.adb:361:19]
  ; RETURN from Query_Value
  %t196 = getelementptr i8, ptr %t195, i64 0  ; field
  %t197 = load i32, ptr %start_s12046
  %t200 = icmp sge i32 %t197, 1
  %t201 = icmp sle i32 %t197, 2147483647
  %t202 = and i1 %t200, %t201
  br i1 %t202, label %L696, label %L695, !prof !1
L695:
  br label %L666  ; bound check
L696:
  store i32 %t197, ptr %t196
  %t203 = getelementptr i8, ptr %t195, i64 4  ; field
  %t204 = load i32, ptr %start_s12046
  %t205 = add i32 0, 1
  %t207 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t204, i32 %t205)
  %t208 = extractvalue {i32, i1} %t207, 0
  %t209 = extractvalue {i32, i1} %t207, 1
  br i1 %t209, label %L697, label %L698, !prof !0
L697:
  br label %L666  ; arithmetic overflow
L698:
  %t212 = icmp sge i32 %t208, 0
  %t213 = icmp sle i32 %t208, 2147483647
  %t214 = and i1 %t212, %t213
  br i1 %t214, label %L700, label %L699, !prof !1
L699:
  br label %L666  ; bound check
L700:
  store i32 %t208, ptr %t203
  %t215 = load i64, ptr %t195, align 1  ; the result travels in registers
  ret i64 %t215
L694:
  br label %L682
  ; -- END IF
L682:
  br label %L679

  ; -- ELSIF #1
  ; [sparrow-encoding.adb:363:13]
L681:
  ; apply Query (symbol)
  %t216 = load {ptr, ptr}, ptr %query_s12044
  %a.data.217 = extractvalue {ptr, ptr} %t216, 0
  %a.bounds.218 = extractvalue {ptr, ptr} %t216, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %t223 = load i32, ptr %start_s12046
  %t224 = load i32, ptr %equals_s12048
  %t225 = add i32 0, 1
  %t227 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t224, i32 %t225)
  %t228 = extractvalue {i32, i1} %t227, 0
  %t229 = extractvalue {i32, i1} %t227, 1
  br i1 %t229, label %L701, label %L702, !prof !0
L701:
  br label %L666  ; arithmetic overflow
L702:
  %t230 = icmp slt i32 %t223, %a1.first.220
  %t231 = icmp sgt i32 %t223, %a1.last.222
  %t232 = or i1 %t230, %t231
  %t233 = icmp slt i32 %t228, %a1.first.220
  %t234 = or i1 %t232, %t233
  %t235 = icmp sgt i32 %t228, %a1.last.222
  %t236 = or i1 %t234, %t235
  %t237 = icmp sle i32 %t223, %t228
  %t238 = and i1 %t236, %t237
  br i1 %t238, label %L703, label %L704, !prof !0
L703:
  br label %L666  ; slice bound outside array
L704:
  %t239 = sub i32 %t223, %a1.first.220
  %slice.data.240 = getelementptr inbounds [1 x i8], ptr %a.data.217, i32 %t239  ; &A (slice'FIRST)
  %a1.first.addr.242 = getelementptr inbounds i32, ptr %a.bounds.slot.241, i32 0
  store i32 %t223, ptr %a1.first.addr.242
  %a1.last.addr.243 = getelementptr inbounds i32, ptr %a.bounds.slot.241, i32 1
  store i32 %t228, ptr %a1.last.addr.243
  %fat.data.244 = insertvalue {ptr, ptr} undef, ptr %slice.data.240, 0
  %fat.245 = insertvalue {ptr, ptr} %fat.data.244, ptr %a.bounds.slot.241, 1
  %t246 = load {ptr, ptr}, ptr %name_s12045
  %a.bounds.247 = extractvalue {ptr, ptr} %fat.245, 1
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.247, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.247, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %t252 = sext i32 %a1.first.249 to i64
  %t253 = sext i32 %a1.last.251 to i64
  %t254 = sub i64 %t253, %t252
  %t255 = add i64 %t254, 1
  %t256 = icmp sgt i64 %t252, %t253
  %t257 = select i1 %t256, i64 0, i64 %t255
  %a.bounds.258 = extractvalue {ptr, ptr} %t246, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %t263 = sext i32 %a1.first.260 to i64
  %t264 = sext i32 %a1.last.262 to i64
  %t265 = sub i64 %t264, %t263
  %t266 = add i64 %t265, 1
  %t267 = icmp sgt i64 %t263, %t264
  %t268 = select i1 %t267, i64 0, i64 %t266
  %t269 = icmp eq i64 %t257, %t268
  %a.data.270 = extractvalue {ptr, ptr} %fat.245, 0
  %a.data.271 = extractvalue {ptr, ptr} %t246, 0
  %t272 = icmp eq i64 %t257, 0
  %t273 = icmp eq i64 %t268, 0
  %t274 = and i1 %t272, %t273
  store i1 %t269, ptr %t275
  br i1 %t269, label %L705, label %L706
L705:
  %t276 = call i32 @memcmp (ptr %a.data.270, ptr %a.data.271, i64 %t257)
  %t277 = icmp eq i32 %t276, 0
  store i1 %t277, ptr %t275
  br label %L706
L706:
  %t278 = load i1, ptr %t275
  %t279 = or i1 %t274, %t278
  %t280 = zext i1 %t279 to i8
  %t281 = icmp ne i8 %t280, 0
  br i1 %t281, label %L707, label %L708  ; ELSIF cond
L707:
  ; [sparrow-encoding.adb:364:16]
  ; RETURN from Query_Value
  %t283 = getelementptr i8, ptr %t282, i64 0  ; field
  %t284 = load i32, ptr %equals_s12048
  %t285 = add i32 0, 1
  %t287 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t284, i32 %t285)
  %t288 = extractvalue {i32, i1} %t287, 0
  %t289 = extractvalue {i32, i1} %t287, 1
  br i1 %t289, label %L709, label %L710, !prof !0
L709:
  br label %L666  ; arithmetic overflow
L710:
  %t292 = icmp sge i32 %t288, 1
  %t293 = icmp sle i32 %t288, 2147483647
  %t294 = and i1 %t292, %t293
  br i1 %t294, label %L712, label %L711, !prof !1
L711:
  br label %L666  ; bound check
L712:
  store i32 %t288, ptr %t283
  %t295 = getelementptr i8, ptr %t282, i64 4  ; field
  %t296 = load i32, ptr %stop_s12047
  %t297 = add i32 0, 1
  %t299 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t296, i32 %t297)
  %t300 = extractvalue {i32, i1} %t299, 0
  %t301 = extractvalue {i32, i1} %t299, 1
  br i1 %t301, label %L713, label %L714, !prof !0
L713:
  br label %L666  ; arithmetic overflow
L714:
  %t304 = icmp sge i32 %t300, 0
  %t305 = icmp sle i32 %t300, 2147483647
  %t306 = and i1 %t304, %t305
  br i1 %t306, label %L716, label %L715, !prof !1
L715:
  br label %L666  ; bound check
L716:
  store i32 %t300, ptr %t295
  %t307 = load i64, ptr %t282, align 1  ; the result travels in registers
  ret i64 %t307
L708:
  br label %L679
  ; -- END IF
L679:
  ; [sparrow-encoding.adb:367:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t308 = load i32, ptr %stop_s12047
  %t310 = load {ptr, ptr}, ptr %query_s12044
  %a.bounds.311 = extractvalue {ptr, ptr} %t310, 1
  %a1.last.addr.312 = getelementptr inbounds i32, ptr %a.bounds.311, i32 1
  %a1.last.313 = load i32, ptr %a1.last.addr.312
  %t314 = icmp sgt i32 %t308, %a1.last.313
  %t315 = zext i1 %t314 to i8
  %t316 = icmp ne i8 %t315, 0
  br i1 %t316, label %L718, label %L717
L718:
  br label %L657
L717:
  ; [sparrow-encoding.adb:368:13]
  ; ASSIGN Start :=
  %t317 = load i32, ptr %stop_s12047
  %t318 = add i32 0, 1
  %t320 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t317, i32 %t318)
  %t321 = extractvalue {i32, i1} %t320, 0
  %t322 = extractvalue {i32, i1} %t320, 1
  br i1 %t322, label %L719, label %L720, !prof !0
L719:
  br label %L666  ; arithmetic overflow
L720:
  store i32 %t321, ptr %start_s12046  ; assignment
  ; -- back to loop header
  br label %L655
  ; -- END LOOP (L657)
L657:
  ; [sparrow-encoding.adb:372:7]
  ; RETURN from Query_Value
  %t325 = load i64, ptr @sparrow__encoding__empty, align 1  ; the result travels in registers
  ret i64 %t325
}


; Package body elaboration
define void @sparrow__encoding___elab() {
entry:
  ; elaborate Empty
  %t6 = getelementptr i8, ptr @sparrow__encoding__empty, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t8 = add i32 0, 1
  %t11 = icmp sge i32 %t8, 1
  %t12 = icmp sle i32 %t8, 2147483647
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L724, label %L723, !prof !1
L723:
  br label %L725
L725:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L724:
  store i32 %t8, ptr %t7
  %t15 = getelementptr i8, ptr %t6, i64 4  ; field
  %t16 = add i32 0, 0
  %t19 = icmp sge i32 %t16, 0
  %t20 = icmp sle i32 %t16, 2147483647
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L727, label %L726, !prof !1
L726:
  br label %L725  ; bound check
L727:
  store i32 %t16, ptr %t15
  store i1 true, ptr @sparrow__encoding__slice_s3375788965.elab  ; Slice body elaborated
  store i1 true, ptr @sparrow__encoding__valid_utf8_s3862502820.elab  ; Valid_Utf8 body elaborated
  store i1 true, ptr @sparrow__encoding__to_utf8_s2709313561.elab  ; To_UTF8 body elaborated
  store i1 true, ptr @sparrow__encoding__to_bytes_s2392387959.elab  ; To_Bytes body elaborated
  store i1 true, ptr @sparrow__encoding__from_unicode_s3598436260.elab  ; From_Unicode body elaborated
  store i1 true, ptr @sparrow__encoding__encode_latin_1_s2709313561.elab  ; Encode_Latin_1 body elaborated
  store i1 true, ptr @sparrow__encoding__decode_latin_1_s4118059809.elab  ; Decode_Latin_1 body elaborated
  store i1 true, ptr @sparrow__encoding__decimal_image_s3903280918.elab  ; Decimal_Image body elaborated
  store i1 true, ptr @sparrow__encoding__parse_decimal_s3059434953.elab  ; Parse_Decimal body elaborated
  store i1 true, ptr @sparrow__encoding__equal_ignoring_case_s3429916118.elab  ; Equal_Ignoring_Case body elaborated
  store i1 true, ptr @sparrow__encoding__percent_decode_s3867255746.elab  ; Percent_Decode body elaborated
  store i1 true, ptr @sparrow__encoding__query_value_s3594794341.elab  ; Query_Value body elaborated
  store i1 true, ptr @sparrow__encoding.elab  ; Encoding body elaborated
  ret void
}


; String constants
@sparrow__encoding.elab = linkonce_odr global i1 false
@sparrow__encoding__length_s3860430708.elab = linkonce_odr global i1 false
@sparrow__encoding__within_s3296041068.elab = linkonce_odr global i1 false
@sparrow__encoding__slice_s3375788965.elab = linkonce_odr global i1 false
@sparrow__encoding__valid_utf8_s3862502820.elab = linkonce_odr global i1 false
@sparrow__encoding__to_utf8_s2709313561.elab = linkonce_odr global i1 false
@sparrow__encoding__to_bytes_s2392387959.elab = linkonce_odr global i1 false
@sparrow__encoding__from_unicode_s3598436260.elab = linkonce_odr global i1 false
@sparrow__encoding__encode_latin_1_s2709313561.elab = linkonce_odr global i1 false
@sparrow__encoding__decode_latin_1_s4118059809.elab = linkonce_odr global i1 false
@sparrow__encoding__decimal_image_s3903280918.elab = linkonce_odr global i1 false
@sparrow__encoding__parse_decimal_s3059434953.elab = linkonce_odr global i1 false
@sparrow__encoding__equal_ignoring_case_s3429916118.elab = linkonce_odr global i1 false
@sparrow__encoding__percent_decode_s3867255746.elab = linkonce_odr global i1 false
@sparrow__encoding__query_value_s3594794341.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [0 x i8] c"", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 0]  ; static bounds for 1 dims
@byte_s11988.elab = linkonce_odr global i1 false
@continues_s11990.elab = linkonce_odr global i1 false
@put_s11998.elab = linkonce_odr global i1 false
@sparrow__encoding__from_one_s2511072277.elab = linkonce_odr global i1 false
@lower_s12033.elab = linkonce_odr global i1 false
@hex_s12042.elab = linkonce_odr global i1 false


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
  br i1 %stack.fits, label %L1295, label %L1294, !prof !1  ; stack extent probe
L1294:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1295
L1295:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1297, label %L1296, !prof !1
L1296:
  br label %L1298
L1298:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1297:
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
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i32 1, i32 21}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
