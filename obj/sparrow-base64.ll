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
declare {i32, i1} @llvm.smul.with.overflow.i32 (i32, i32)
declare {i64, i1} @llvm.sadd.with.overflow.i64 (i64, i64)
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


; ============================================================
; FUNCTION Decoded_Length
  ; [sparrow-base64.ads:12:4]
; ============================================================
define i32 @sparrow__base64__decoded_length_s2598070833(i32 %p0) inlinehint {
entry:
  %text_length_s11868 = alloca i32
  store i32 %p0, ptr %text_length_s11868
  ; [sparrow-base64.ads:12:93]
  ; RETURN from Decoded_Length
  %t5 = load i32, ptr %text_length_s11868, !range !7
  %t6 = add i32 0, 3
  %t8 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t5, i32 %t6)
  %t9 = extractvalue {i32, i1} %t8, 0
  %t10 = extractvalue {i32, i1} %t8, 1
  br i1 %t10, label %L3, label %L4, !prof !0
L3:
  br label %L5
L5:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; arithmetic overflow
  unreachable
L4:
  %t12 = add i32 0, 4
  %t13 = udiv i32 %t9, %t12
  %t14 = add i32 0, 3
  %t16 = mul nsw i32 %t13, %t14  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t16
}

  ; [sparrow-base64.adb:8:4]
  ; CONST Characters : ptr
@sparrow__base64__characters = global [2 x [64 x i8]] zeroinitializer, align 4

; ============================================================
; FUNCTION Encode
  ; [sparrow-base64.adb:16:4]
; ============================================================
define {ptr, ptr} @sparrow__base64__encode_s2596173380({ptr, ptr} %p0, i8 %p1) {
entry:
  %__frame_base = alloca i8, i64 24, align 16
  %using_s11874 = alloca i8
  %table__renamed_addr_s11875 = alloca ptr  ; renamed address slot
  %groups_s11877 = alloca i32
  %rest_s11878 = alloca i32
  %result_s11879 = alloca {ptr, ptr}
  %t120 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.143 = alloca [2 x i32]  ; bounds for 1 dims
  %last_s11880 = alloca i32
  %group_s11883 = alloca i32  ; loop parameter
  %next_s11884 = alloca i32
  %next_s11885 = alloca i32
  %a.bounds.slot.616 = alloca [2 x i32]  ; bounds for 1 dims
  ; Frame for nested function access
  %data_s11873 = getelementptr i8, ptr %__frame_base, i64 0
  store {ptr, ptr} %p0, ptr %data_s11873
  store i8 %p1, ptr %using_s11874
  %t6 = load i8, ptr %using_s11874, !range !8
  %t7 = sext i8 %t6 to i32
  %t8 = zext i32 %t7 to i64
  %a.elt.addr = getelementptr inbounds [64 x i8], ptr @sparrow__base64__characters, i64 %t8  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %table__renamed_addr_s11875
  ; [sparrow-base64.adb:18:7]
  ; CONST Groups : i32
  %t11 = load {ptr, ptr}, ptr %data_s11873
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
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
  %t23 = add i32 0, 3
  %t25 = sext i32 %t23 to i64
  %t24 = sdiv i64 %t22, %t25
  %t28 = sext i32 0 to i64
  %t29 = sext i32 2147483647 to i64
  %t30 = icmp sge i64 %t24, %t28
  %t31 = icmp sle i64 %t24, %t29
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L9, label %L8, !prof !1
L8:
  br label %L10
L10:
  %t33 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t33)  ; bound check
  unreachable
L9:
  %t34 = trunc i64 %t24 to i32
  store i32 %t34, ptr %groups_s11877
  ; [sparrow-base64.adb:19:7]
  ; CONST Rest : i32
  %t36 = load {ptr, ptr}, ptr %data_s11873
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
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
  %t48 = add i32 0, 3
  %t50 = sext i32 %t48 to i64
  %t51 = ashr i64 %t47, 63  ; all ones when the dividend is negative
  %t52 = xor i64 %t47, %t51  ; reflect a negative dividend
  %t53 = udiv i64 %t52, 3
  %t54 = xor i64 %t53, %t51  ; floor quotient
  %t55 = mul i64 %t54, 3
  %t49 = sub i64 %t47, %t55
  %t58 = sext i32 0 to i64
  %t59 = sext i32 2147483647 to i64
  %t60 = icmp sge i64 %t49, %t58
  %t61 = icmp sle i64 %t49, %t59
  %t62 = and i1 %t60, %t61
  br i1 %t62, label %L12, label %L11, !prof !1
L11:
  br label %L10  ; bound check
L12:
  %t63 = trunc i64 %t49 to i32
  store i32 %t63, ptr %rest_s11878
  ; [sparrow-base64.adb:20:7]
  ; VAR Result : {ptr, ptr}
  %t65 = load {ptr, ptr}, ptr %data_s11873
  %a.bounds.66 = extractvalue {ptr, ptr} %t65, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %t71 = sext i32 %a1.first.68 to i64
  %t72 = sext i32 %a1.last.70 to i64
  %t73 = sub i64 %t72, %t71
  %t74 = add i64 %t73, 1
  %t75 = icmp sgt i64 %t71, %t72
  %t76 = select i1 %t75, i64 0, i64 %t74
  %t77 = add i32 0, 2
  %t79 = sext i32 %t77 to i64
  %t80 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t76, i64 %t79)
  %t81 = extractvalue {i64, i1} %t80, 0
  %t82 = extractvalue {i64, i1} %t80, 1
  br i1 %t82, label %L13, label %L14, !prof !0
L13:
  br label %L10  ; arithmetic overflow
L14:
  %t83 = add i32 0, 3
  %t85 = sext i32 %t83 to i64
  %t84 = sdiv i64 %t81, %t85
  %t86 = add i32 0, 4
  %t88 = sext i32 %t86 to i64
  %t89 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t84, i64 %t88)
  %t90 = extractvalue {i64, i1} %t89, 0
  %t91 = extractvalue {i64, i1} %t89, 1
  br i1 %t91, label %L15, label %L16, !prof !0
L15:
  br label %L10  ; arithmetic overflow
L16:
  %t93 = trunc i64 %t90 to i32
  %t96 = icmp slt i32 1, 1
  %t97 = icmp sgt i32 %t93, 2147483647
  %t98 = or i1 %t96, %t97
  %t99 = icmp sle i32 1, %t93
  %t100 = and i1 %t98, %t99
  br i1 %t100, label %L17, label %L18, !prof !0
L17:
  br label %L10  ; index range not compatible with index subtype
L18:
  %t102 = trunc i64 %t90 to i32
  %t103 = sext i32 1 to i64
  %t104 = sext i32 %t102 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = mul i64 %t108, 1
  %t110 = icmp slt i64 %t109, 0
  %t111 = select i1 %t110, i64 0, i64 %t109
  %t112 = icmp ugt i64 %t111, 2147483647
  br i1 %t112, label %L19, label %L20, !prof !0
L19:
  br label %L21
L21:
  %t113 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t113)  ; aggregate size exceeds INTEGER range
  unreachable
L20:
  %stack.now.114 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.115 = ptrtoint ptr %stack.now.114 to i64
  %frame.reaches = sub i64 %stack.now.addr.115, %t111  ; where this frame reaches
  %stack.floor.117 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.118 = icmp ugt i64 %frame.reaches, %stack.floor.117
  br i1 %stack.fits.118, label %L23, label %L22, !prof !1  ; stack extent probe
L22:
  call void @__ada_stack_check(i64 %t111)  ; storage exhaustion check
  br label %L23
L23:
  %t119 = alloca i8, i64 %t111, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t119)
  %t121 = icmp sgt i32 1, %t102
  br i1 %t121, label %L27, label %L24, !prof !5  ; -> loop.exit / loop.init
L24:
  store i32 1, ptr %t120
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L25
L25:
  %t123 = load i32, ptr %t120
  %t124 = sub i32 %t123, 1
  %t125 = add i8 0, 61
  %t128 = zext i8 %t125 to i32
  %t129 = icmp sge i32 %t128, 0
  %t130 = icmp sle i32 %t128, 255
  %t131 = and i1 %t129, %t130
  br i1 %t131, label %L29, label %L28, !prof !1
L28:
  br label %L10  ; bound check
L29:
  %t132 = getelementptr i8, ptr %t119, i32 %t124
  store i8 %t125, ptr %t132
  br label %L26
L26:
  %t133 = icmp eq i32 %t123, %t102
  br i1 %t133, label %L27, label %L30  ; -> loop.exit / loop.inc
L30:
  %t134 = add nsw i32 %t123, 1
  store i32 %t134, ptr %t120
  br label %L25
L27:
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.136
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t102, ptr %a1.last.addr.137
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t119, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t142 = trunc i64 %t90 to i32
  %a1.first.addr.144 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 0
  store i32 1, ptr %a1.first.addr.144
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.slot.143, i32 1
  store i32 %t142, ptr %a1.last.addr.145
  %fat.data.146 = insertvalue {ptr, ptr} undef, ptr %a.data, 0
  %fat.147 = insertvalue {ptr, ptr} %fat.data.146, ptr %a.bounds.slot.143, 1
  store {ptr, ptr} %fat.147, ptr %result_s11879
  ; [sparrow-base64.adb:21:7]
  ; VAR Last : i32
  %t148 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t148, ptr %last_s11880
  store i1 true, ptr @byte_s11881.elab  ; Byte body elaborated
  ; [sparrow-base64.adb:29:7]
  ; FOR Group IN  ... LOOP
  ; -- storage for loop parameter Group
  ; -- compute range bounds
  %t149 = add i32 0, 0
  %t150 = load i32, ptr %groups_s11877, !range !7
  %t151 = add i32 0, 1
  %t153 = sub nsw i32 %t150, %t151  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Group.range.null = icmp sgt i32 %t149, %t153
  br i1 %Group.range.null, label %L34, label %L31, !prof !5  ; -> loop.exit / loop.init
L31:
  store i32 %t149, ptr %group_s11883
  %iteration.mark.155 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L32
L32:
  %t156 = load i32, ptr %group_s11883
  ; [sparrow-base64.adb:30:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-base64.adb:31:13]
  ; CONST Next : i32
  %t158 = load {ptr, ptr}, ptr %data_s11873
  %a.bounds.159 = extractvalue {ptr, ptr} %t158, 1
  %a1.first.addr.160 = getelementptr inbounds i32, ptr %a.bounds.159, i32 0
  %a1.first.161 = load i32, ptr %a1.first.addr.160
  %t162 = load i32, ptr %group_s11883, !range !7
  %t163 = add i32 0, 3
  %t165 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t162, i32 %t163)
  %t166 = extractvalue {i32, i1} %t165, 0
  %t167 = extractvalue {i32, i1} %t165, 1
  br i1 %t167, label %L35, label %L36, !prof !0
L35:
  br label %L10  ; arithmetic overflow
L36:
  %t169 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.161, i32 %t166)
  %t170 = extractvalue {i32, i1} %t169, 0
  %t171 = extractvalue {i32, i1} %t169, 1
  br i1 %t171, label %L37, label %L38, !prof !0
L37:
  br label %L10  ; arithmetic overflow
L38:
  store i32 %t170, ptr %next_s11884
  ; [sparrow-base64.adb:33:13]
  ; ASSIGN indexed/slice :=
  %t172 = load {ptr, ptr}, ptr %result_s11879
  %a.data.173 = extractvalue {ptr, ptr} %t172, 0
  %a.bounds.174 = extractvalue {ptr, ptr} %t172, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %t179 = load i32, ptr %last_s11880, !range !7
  %t180 = add i32 0, 1
  %t182 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t179, i32 %t180)
  %t183 = extractvalue {i32, i1} %t182, 0
  %t184 = extractvalue {i32, i1} %t182, 1
  br i1 %t184, label %L39, label %L40, !prof !0
L39:
  br label %L10  ; arithmetic overflow
L40:
  %a.last = sext i32 %t183 to i64
  %t186 = sext i32 %a1.first.176 to i64
  %t187 = sext i32 %a1.last.178 to i64
  %index.offset = sub i64 %a.last, %t186  ; index - first
  %t189 = sub i64 %t187, %t186
  %t190 = add i64 %t189, 1
  %t191 = icmp slt i64 %t190, 1
  %index.room = select i1 %t191, i64 0, i64 %t190  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L41, label %L42, !prof !0
L41:
  br label %L10  ; index check failed
L42:
  %t194 = sext i32 %t183 to i64
  %t195 = sext i32 %a1.first.176 to i64
  %elt.offset = sub nsw i64 %t194, %t195  ; index - A'FIRST
  %a.elt.addr.197 = getelementptr inbounds i8, ptr %a.data.173, i64 %elt.offset  ; &A (I)
  ; apply Table (symbol)
  %t198 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t199 = load i32, ptr %next_s11884, !range !9
  %t200 = call i32 @byte_s11881(ptr %__frame_base, i32 %t199)
  %t201 = add i32 0, 4
  %t202 = udiv i32 %t200, %t201
  %index.below.first = icmp slt i32 %t202, 0
  %index.above.last = icmp sgt i32 %t202, 63
  %t205 = or i1 %index.below.first, %index.above.last
  br i1 %t205, label %L43, label %L44, !prof !0
L43:
  br label %L10  ; index check failed
L44:
  %t206 = zext i32 %t202 to i64
  %a.elt.addr.207 = getelementptr inbounds i8, ptr %t198, i64 %t206  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.207  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %a.elt.addr.197  ; assignment
  ; [sparrow-base64.adb:34:13]
  ; ASSIGN indexed/slice :=
  %t209 = load {ptr, ptr}, ptr %result_s11879
  %a.data.210 = extractvalue {ptr, ptr} %t209, 0
  %a.bounds.211 = extractvalue {ptr, ptr} %t209, 1
  %a1.first.addr.212 = getelementptr inbounds i32, ptr %a.bounds.211, i32 0
  %a1.first.213 = load i32, ptr %a1.first.addr.212
  %a1.last.addr.214 = getelementptr inbounds i32, ptr %a.bounds.211, i32 1
  %a1.last.215 = load i32, ptr %a1.last.addr.214
  %t216 = load i32, ptr %last_s11880, !range !7
  %t217 = add i32 0, 2
  %t219 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t216, i32 %t217)
  %t220 = extractvalue {i32, i1} %t219, 0
  %t221 = extractvalue {i32, i1} %t219, 1
  br i1 %t221, label %L45, label %L46, !prof !0
L45:
  br label %L10  ; arithmetic overflow
L46:
  %a.last.222 = sext i32 %t220 to i64
  %t223 = sext i32 %a1.first.213 to i64
  %t224 = sext i32 %a1.last.215 to i64
  %index.offset.225 = sub i64 %a.last.222, %t223  ; index - first
  %t226 = sub i64 %t224, %t223
  %t227 = add i64 %t226, 1
  %t228 = icmp slt i64 %t227, 1
  %index.room.229 = select i1 %t228, i64 0, i64 %t227  ; the elements
  %index.outside.230 = icmp uge i64 %index.offset.225, %index.room.229
  br i1 %index.outside.230, label %L47, label %L48, !prof !0
L47:
  br label %L10  ; index check failed
L48:
  %t231 = sext i32 %t220 to i64
  %t232 = sext i32 %a1.first.213 to i64
  %elt.offset.233 = sub nsw i64 %t231, %t232  ; index - A'FIRST
  %a.elt.addr.234 = getelementptr inbounds i8, ptr %a.data.210, i64 %elt.offset.233  ; &A (I)
  ; apply Table (symbol)
  %t235 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t236 = load i32, ptr %next_s11884, !range !9
  %t237 = call i32 @byte_s11881(ptr %__frame_base, i32 %t236)
  %t238 = add i32 0, 4
  %t239 = and i32 %t237, 3  ; mod a power of two
  %t240 = add i32 0, 16
  %t242 = mul nsw i32 %t239, %t240  ; wrapping here is erroneous or impossible
  ; apply Byte (function)
  %t243 = load i32, ptr %next_s11884, !range !9
  %t244 = add i32 0, 1
  %t246 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t243, i32 %t244)
  %t247 = extractvalue {i32, i1} %t246, 0
  %t248 = extractvalue {i32, i1} %t246, 1
  br i1 %t248, label %L49, label %L50, !prof !0
L49:
  br label %L10  ; arithmetic overflow
L50:
  %t249 = call i32 @byte_s11881(ptr %__frame_base, i32 %t247)
  %t250 = add i32 0, 16
  %t251 = udiv i32 %t249, %t250
  %t253 = add nsw i32 %t242, %t251  ; wrapping here is erroneous or impossible
  %index.below.first.254 = icmp slt i32 %t253, 0
  %index.above.last.255 = icmp sgt i32 %t253, 63
  %t256 = or i1 %index.below.first.254, %index.above.last.255
  br i1 %t256, label %L51, label %L52, !prof !0
L51:
  br label %L10  ; index check failed
L52:
  %t257 = zext i32 %t253 to i64
  %a.elt.addr.258 = getelementptr inbounds i8, ptr %t235, i64 %t257  ; &A (I)
  %a.elt.259 = load i8, ptr %a.elt.addr.258  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.259, ptr %a.elt.addr.234  ; assignment
  ; [sparrow-base64.adb:35:13]
  ; ASSIGN indexed/slice :=
  %t260 = load {ptr, ptr}, ptr %result_s11879
  %a.data.261 = extractvalue {ptr, ptr} %t260, 0
  %a.bounds.262 = extractvalue {ptr, ptr} %t260, 1
  %a1.first.addr.263 = getelementptr inbounds i32, ptr %a.bounds.262, i32 0
  %a1.first.264 = load i32, ptr %a1.first.addr.263
  %a1.last.addr.265 = getelementptr inbounds i32, ptr %a.bounds.262, i32 1
  %a1.last.266 = load i32, ptr %a1.last.addr.265
  %t267 = load i32, ptr %last_s11880, !range !7
  %t268 = add i32 0, 3
  %t270 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t267, i32 %t268)
  %t271 = extractvalue {i32, i1} %t270, 0
  %t272 = extractvalue {i32, i1} %t270, 1
  br i1 %t272, label %L53, label %L54, !prof !0
L53:
  br label %L10  ; arithmetic overflow
L54:
  %a.last.273 = sext i32 %t271 to i64
  %t274 = sext i32 %a1.first.264 to i64
  %t275 = sext i32 %a1.last.266 to i64
  %index.offset.276 = sub i64 %a.last.273, %t274  ; index - first
  %t277 = sub i64 %t275, %t274
  %t278 = add i64 %t277, 1
  %t279 = icmp slt i64 %t278, 1
  %index.room.280 = select i1 %t279, i64 0, i64 %t278  ; the elements
  %index.outside.281 = icmp uge i64 %index.offset.276, %index.room.280
  br i1 %index.outside.281, label %L55, label %L56, !prof !0
L55:
  br label %L10  ; index check failed
L56:
  %t282 = sext i32 %t271 to i64
  %t283 = sext i32 %a1.first.264 to i64
  %elt.offset.284 = sub nsw i64 %t282, %t283  ; index - A'FIRST
  %a.elt.addr.285 = getelementptr inbounds i8, ptr %a.data.261, i64 %elt.offset.284  ; &A (I)
  ; apply Table (symbol)
  %t286 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t287 = load i32, ptr %next_s11884, !range !9
  %t288 = add i32 0, 1
  %t290 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t287, i32 %t288)
  %t291 = extractvalue {i32, i1} %t290, 0
  %t292 = extractvalue {i32, i1} %t290, 1
  br i1 %t292, label %L57, label %L58, !prof !0
L57:
  br label %L10  ; arithmetic overflow
L58:
  %t293 = call i32 @byte_s11881(ptr %__frame_base, i32 %t291)
  %t294 = add i32 0, 16
  %t295 = and i32 %t293, 15  ; mod a power of two
  %t296 = add i32 0, 4
  %t298 = mul nsw i32 %t295, %t296  ; wrapping here is erroneous or impossible
  ; apply Byte (function)
  %t299 = load i32, ptr %next_s11884, !range !9
  %t300 = add i32 0, 2
  %t302 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t299, i32 %t300)
  %t303 = extractvalue {i32, i1} %t302, 0
  %t304 = extractvalue {i32, i1} %t302, 1
  br i1 %t304, label %L59, label %L60, !prof !0
L59:
  br label %L10  ; arithmetic overflow
L60:
  %t305 = call i32 @byte_s11881(ptr %__frame_base, i32 %t303)
  %t306 = add i32 0, 64
  %t307 = udiv i32 %t305, %t306
  %t309 = add nsw i32 %t298, %t307  ; wrapping here is erroneous or impossible
  %index.below.first.310 = icmp slt i32 %t309, 0
  %index.above.last.311 = icmp sgt i32 %t309, 63
  %t312 = or i1 %index.below.first.310, %index.above.last.311
  br i1 %t312, label %L61, label %L62, !prof !0
L61:
  br label %L10  ; index check failed
L62:
  %t313 = zext i32 %t309 to i64
  %a.elt.addr.314 = getelementptr inbounds i8, ptr %t286, i64 %t313  ; &A (I)
  %a.elt.315 = load i8, ptr %a.elt.addr.314  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.315, ptr %a.elt.addr.285  ; assignment
  ; [sparrow-base64.adb:36:13]
  ; ASSIGN indexed/slice :=
  %t316 = load {ptr, ptr}, ptr %result_s11879
  %a.data.317 = extractvalue {ptr, ptr} %t316, 0
  %a.bounds.318 = extractvalue {ptr, ptr} %t316, 1
  %a1.first.addr.319 = getelementptr inbounds i32, ptr %a.bounds.318, i32 0
  %a1.first.320 = load i32, ptr %a1.first.addr.319
  %a1.last.addr.321 = getelementptr inbounds i32, ptr %a.bounds.318, i32 1
  %a1.last.322 = load i32, ptr %a1.last.addr.321
  %t323 = load i32, ptr %last_s11880, !range !7
  %t324 = add i32 0, 4
  %t326 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t323, i32 %t324)
  %t327 = extractvalue {i32, i1} %t326, 0
  %t328 = extractvalue {i32, i1} %t326, 1
  br i1 %t328, label %L63, label %L64, !prof !0
L63:
  br label %L10  ; arithmetic overflow
L64:
  %a.last.329 = sext i32 %t327 to i64
  %t330 = sext i32 %a1.first.320 to i64
  %t331 = sext i32 %a1.last.322 to i64
  %index.offset.332 = sub i64 %a.last.329, %t330  ; index - first
  %t333 = sub i64 %t331, %t330
  %t334 = add i64 %t333, 1
  %t335 = icmp slt i64 %t334, 1
  %index.room.336 = select i1 %t335, i64 0, i64 %t334  ; the elements
  %index.outside.337 = icmp uge i64 %index.offset.332, %index.room.336
  br i1 %index.outside.337, label %L65, label %L66, !prof !0
L65:
  br label %L10  ; index check failed
L66:
  %t338 = sext i32 %t327 to i64
  %t339 = sext i32 %a1.first.320 to i64
  %elt.offset.340 = sub nsw i64 %t338, %t339  ; index - A'FIRST
  %a.elt.addr.341 = getelementptr inbounds i8, ptr %a.data.317, i64 %elt.offset.340  ; &A (I)
  ; apply Table (symbol)
  %t342 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t343 = load i32, ptr %next_s11884, !range !9
  %t344 = add i32 0, 2
  %t346 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t343, i32 %t344)
  %t347 = extractvalue {i32, i1} %t346, 0
  %t348 = extractvalue {i32, i1} %t346, 1
  br i1 %t348, label %L67, label %L68, !prof !0
L67:
  br label %L10  ; arithmetic overflow
L68:
  %t349 = call i32 @byte_s11881(ptr %__frame_base, i32 %t347)
  %t350 = add i32 0, 64
  %t351 = and i32 %t349, 63  ; mod a power of two
  %t352 = zext i32 %t351 to i64
  %a.elt.addr.353 = getelementptr inbounds i8, ptr %t342, i64 %t352  ; &A (I)
  %a.elt.354 = load i8, ptr %a.elt.addr.353  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.354, ptr %a.elt.addr.341  ; assignment
  ; [sparrow-base64.adb:37:13]
  ; ASSIGN Last :=
  %t355 = load i32, ptr %last_s11880, !range !7
  %t356 = add i32 0, 4
  %t358 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t355, i32 %t356)
  %t359 = extractvalue {i32, i1} %t358, 0
  %t360 = extractvalue {i32, i1} %t358, 1
  br i1 %t360, label %L69, label %L70, !prof !0
L69:
  br label %L10  ; arithmetic overflow
L70:
  %t364 = icmp sge i32 %t359, 0
  %t365 = icmp sle i32 %t359, 2147483647
  %t366 = and i1 %t364, %t365
  br i1 %t366, label %L72, label %L71, !prof !1
L71:
  br label %L10  ; bound check
L72:
  store i32 %t359, ptr %last_s11880  ; assignment
  br label %L33
L33:
  %Group.at.last = icmp eq i32 %t156, %t153
  br i1 %Group.at.last, label %L34, label %L73  ; -> loop.exit / loop.inc
L73:
  %t368 = add nsw i32 %t156, 1
  store i32 %t368, ptr %group_s11883
  br label %L32
L34:
  ; [sparrow-base64.adb:41:7]
  ; IF statement
  ; -- evaluate condition
  %t369 = load i32, ptr %rest_s11878, !range !7
  %t370 = add i32 0, 0
  %t371 = icmp sgt i32 %t369, %t370
  %t372 = zext i1 %t371 to i8
  %t373 = icmp ne i8 %t372, 0
  br i1 %t373, label %L75, label %L76  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L75:
  ; [sparrow-base64.adb:42:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-base64.adb:43:13]
  ; CONST Next : i32
  %t375 = load {ptr, ptr}, ptr %data_s11873
  %a.bounds.376 = extractvalue {ptr, ptr} %t375, 1
  %a1.first.addr.377 = getelementptr inbounds i32, ptr %a.bounds.376, i32 0
  %a1.first.378 = load i32, ptr %a1.first.addr.377
  %t379 = load i32, ptr %groups_s11877, !range !7
  %t380 = add i32 0, 3
  %t382 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t379, i32 %t380)
  %t383 = extractvalue {i32, i1} %t382, 0
  %t384 = extractvalue {i32, i1} %t382, 1
  br i1 %t384, label %L77, label %L78, !prof !0
L77:
  br label %L10  ; arithmetic overflow
L78:
  %t386 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.378, i32 %t383)
  %t387 = extractvalue {i32, i1} %t386, 0
  %t388 = extractvalue {i32, i1} %t386, 1
  br i1 %t388, label %L79, label %L80, !prof !0
L79:
  br label %L10  ; arithmetic overflow
L80:
  store i32 %t387, ptr %next_s11885
  ; [sparrow-base64.adb:45:13]
  ; ASSIGN indexed/slice :=
  %t389 = load {ptr, ptr}, ptr %result_s11879
  %a.data.390 = extractvalue {ptr, ptr} %t389, 0
  %a.bounds.391 = extractvalue {ptr, ptr} %t389, 1
  %a1.first.addr.392 = getelementptr inbounds i32, ptr %a.bounds.391, i32 0
  %a1.first.393 = load i32, ptr %a1.first.addr.392
  %a1.last.addr.394 = getelementptr inbounds i32, ptr %a.bounds.391, i32 1
  %a1.last.395 = load i32, ptr %a1.last.addr.394
  %t396 = load i32, ptr %last_s11880, !range !7
  %t397 = add i32 0, 1
  %t399 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t396, i32 %t397)
  %t400 = extractvalue {i32, i1} %t399, 0
  %t401 = extractvalue {i32, i1} %t399, 1
  br i1 %t401, label %L81, label %L82, !prof !0
L81:
  br label %L10  ; arithmetic overflow
L82:
  %a.last.402 = sext i32 %t400 to i64
  %t403 = sext i32 %a1.first.393 to i64
  %t404 = sext i32 %a1.last.395 to i64
  %index.offset.405 = sub i64 %a.last.402, %t403  ; index - first
  %t406 = sub i64 %t404, %t403
  %t407 = add i64 %t406, 1
  %t408 = icmp slt i64 %t407, 1
  %index.room.409 = select i1 %t408, i64 0, i64 %t407  ; the elements
  %index.outside.410 = icmp uge i64 %index.offset.405, %index.room.409
  br i1 %index.outside.410, label %L83, label %L84, !prof !0
L83:
  br label %L10  ; index check failed
L84:
  %t411 = sext i32 %t400 to i64
  %t412 = sext i32 %a1.first.393 to i64
  %elt.offset.413 = sub nsw i64 %t411, %t412  ; index - A'FIRST
  %a.elt.addr.414 = getelementptr inbounds i8, ptr %a.data.390, i64 %elt.offset.413  ; &A (I)
  ; apply Table (symbol)
  %t415 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t416 = load i32, ptr %next_s11885, !range !9
  %t417 = call i32 @byte_s11881(ptr %__frame_base, i32 %t416)
  %t418 = add i32 0, 4
  %t419 = udiv i32 %t417, %t418
  %index.below.first.420 = icmp slt i32 %t419, 0
  %index.above.last.421 = icmp sgt i32 %t419, 63
  %t422 = or i1 %index.below.first.420, %index.above.last.421
  br i1 %t422, label %L85, label %L86, !prof !0
L85:
  br label %L10  ; index check failed
L86:
  %t423 = zext i32 %t419 to i64
  %a.elt.addr.424 = getelementptr inbounds i8, ptr %t415, i64 %t423  ; &A (I)
  %a.elt.425 = load i8, ptr %a.elt.addr.424  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.425, ptr %a.elt.addr.414  ; assignment
  ; [sparrow-base64.adb:46:13]
  ; IF statement
  ; -- evaluate condition
  %t426 = load i32, ptr %rest_s11878, !range !7
  %t427 = add i32 0, 1
  %t428 = icmp eq i32 %t426, %t427
  %t429 = zext i1 %t428 to i8
  %t430 = icmp ne i8 %t429, 0
  br i1 %t430, label %L88, label %L89  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L88:
  ; [sparrow-base64.adb:47:16]
  ; ASSIGN indexed/slice :=
  %t431 = load {ptr, ptr}, ptr %result_s11879
  %a.data.432 = extractvalue {ptr, ptr} %t431, 0
  %a.bounds.433 = extractvalue {ptr, ptr} %t431, 1
  %a1.first.addr.434 = getelementptr inbounds i32, ptr %a.bounds.433, i32 0
  %a1.first.435 = load i32, ptr %a1.first.addr.434
  %a1.last.addr.436 = getelementptr inbounds i32, ptr %a.bounds.433, i32 1
  %a1.last.437 = load i32, ptr %a1.last.addr.436
  %t438 = load i32, ptr %last_s11880, !range !7
  %t439 = add i32 0, 2
  %t441 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t438, i32 %t439)
  %t442 = extractvalue {i32, i1} %t441, 0
  %t443 = extractvalue {i32, i1} %t441, 1
  br i1 %t443, label %L90, label %L91, !prof !0
L90:
  br label %L10  ; arithmetic overflow
L91:
  %a.last.444 = sext i32 %t442 to i64
  %t445 = sext i32 %a1.first.435 to i64
  %t446 = sext i32 %a1.last.437 to i64
  %index.offset.447 = sub i64 %a.last.444, %t445  ; index - first
  %t448 = sub i64 %t446, %t445
  %t449 = add i64 %t448, 1
  %t450 = icmp slt i64 %t449, 1
  %index.room.451 = select i1 %t450, i64 0, i64 %t449  ; the elements
  %index.outside.452 = icmp uge i64 %index.offset.447, %index.room.451
  br i1 %index.outside.452, label %L92, label %L93, !prof !0
L92:
  br label %L10  ; index check failed
L93:
  %t453 = sext i32 %t442 to i64
  %t454 = sext i32 %a1.first.435 to i64
  %elt.offset.455 = sub nsw i64 %t453, %t454  ; index - A'FIRST
  %a.elt.addr.456 = getelementptr inbounds i8, ptr %a.data.432, i64 %elt.offset.455  ; &A (I)
  ; apply Table (symbol)
  %t457 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t458 = load i32, ptr %next_s11885, !range !9
  %t459 = call i32 @byte_s11881(ptr %__frame_base, i32 %t458)
  %t460 = add i32 0, 4
  %t461 = and i32 %t459, 3  ; mod a power of two
  %t462 = add i32 0, 16
  %t464 = mul nsw i32 %t461, %t462  ; wrapping here is erroneous or impossible
  %t465 = zext i32 %t464 to i64
  %a.elt.addr.466 = getelementptr inbounds i8, ptr %t457, i64 %t465  ; &A (I)
  %a.elt.467 = load i8, ptr %a.elt.addr.466  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.467, ptr %a.elt.addr.456  ; assignment
  ; [sparrow-base64.adb:48:16]
  ; ASSIGN Last :=
  %t468 = load i32, ptr %last_s11880, !range !7
  %t469 = add i32 0, 2
  %t471 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t468, i32 %t469)
  %t472 = extractvalue {i32, i1} %t471, 0
  %t473 = extractvalue {i32, i1} %t471, 1
  br i1 %t473, label %L94, label %L95, !prof !0
L94:
  br label %L10  ; arithmetic overflow
L95:
  %t477 = icmp sge i32 %t472, 0
  %t478 = icmp sle i32 %t472, 2147483647
  %t479 = and i1 %t477, %t478
  br i1 %t479, label %L97, label %L96, !prof !1
L96:
  br label %L10  ; bound check
L97:
  store i32 %t472, ptr %last_s11880  ; assignment
  br label %L87
L89:
  ; -- ELSE branch
  ; [sparrow-base64.adb:50:16]
  ; ASSIGN indexed/slice :=
  %t480 = load {ptr, ptr}, ptr %result_s11879
  %a.data.481 = extractvalue {ptr, ptr} %t480, 0
  %a.bounds.482 = extractvalue {ptr, ptr} %t480, 1
  %a1.first.addr.483 = getelementptr inbounds i32, ptr %a.bounds.482, i32 0
  %a1.first.484 = load i32, ptr %a1.first.addr.483
  %a1.last.addr.485 = getelementptr inbounds i32, ptr %a.bounds.482, i32 1
  %a1.last.486 = load i32, ptr %a1.last.addr.485
  %t487 = load i32, ptr %last_s11880, !range !7
  %t488 = add i32 0, 2
  %t490 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t487, i32 %t488)
  %t491 = extractvalue {i32, i1} %t490, 0
  %t492 = extractvalue {i32, i1} %t490, 1
  br i1 %t492, label %L98, label %L99, !prof !0
L98:
  br label %L10  ; arithmetic overflow
L99:
  %a.last.493 = sext i32 %t491 to i64
  %t494 = sext i32 %a1.first.484 to i64
  %t495 = sext i32 %a1.last.486 to i64
  %index.offset.496 = sub i64 %a.last.493, %t494  ; index - first
  %t497 = sub i64 %t495, %t494
  %t498 = add i64 %t497, 1
  %t499 = icmp slt i64 %t498, 1
  %index.room.500 = select i1 %t499, i64 0, i64 %t498  ; the elements
  %index.outside.501 = icmp uge i64 %index.offset.496, %index.room.500
  br i1 %index.outside.501, label %L100, label %L101, !prof !0
L100:
  br label %L10  ; index check failed
L101:
  %t502 = sext i32 %t491 to i64
  %t503 = sext i32 %a1.first.484 to i64
  %elt.offset.504 = sub nsw i64 %t502, %t503  ; index - A'FIRST
  %a.elt.addr.505 = getelementptr inbounds i8, ptr %a.data.481, i64 %elt.offset.504  ; &A (I)
  ; apply Table (symbol)
  %t506 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t507 = load i32, ptr %next_s11885, !range !9
  %t508 = call i32 @byte_s11881(ptr %__frame_base, i32 %t507)
  %t509 = add i32 0, 4
  %t510 = and i32 %t508, 3  ; mod a power of two
  %t511 = add i32 0, 16
  %t513 = mul nsw i32 %t510, %t511  ; wrapping here is erroneous or impossible
  ; apply Byte (function)
  %t514 = load i32, ptr %next_s11885, !range !9
  %t515 = add i32 0, 1
  %t517 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t514, i32 %t515)
  %t518 = extractvalue {i32, i1} %t517, 0
  %t519 = extractvalue {i32, i1} %t517, 1
  br i1 %t519, label %L102, label %L103, !prof !0
L102:
  br label %L10  ; arithmetic overflow
L103:
  %t520 = call i32 @byte_s11881(ptr %__frame_base, i32 %t518)
  %t521 = add i32 0, 16
  %t522 = udiv i32 %t520, %t521
  %t524 = add nsw i32 %t513, %t522  ; wrapping here is erroneous or impossible
  %index.below.first.525 = icmp slt i32 %t524, 0
  %index.above.last.526 = icmp sgt i32 %t524, 63
  %t527 = or i1 %index.below.first.525, %index.above.last.526
  br i1 %t527, label %L104, label %L105, !prof !0
L104:
  br label %L10  ; index check failed
L105:
  %t528 = zext i32 %t524 to i64
  %a.elt.addr.529 = getelementptr inbounds i8, ptr %t506, i64 %t528  ; &A (I)
  %a.elt.530 = load i8, ptr %a.elt.addr.529  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.530, ptr %a.elt.addr.505  ; assignment
  ; [sparrow-base64.adb:51:16]
  ; ASSIGN indexed/slice :=
  %t531 = load {ptr, ptr}, ptr %result_s11879
  %a.data.532 = extractvalue {ptr, ptr} %t531, 0
  %a.bounds.533 = extractvalue {ptr, ptr} %t531, 1
  %a1.first.addr.534 = getelementptr inbounds i32, ptr %a.bounds.533, i32 0
  %a1.first.535 = load i32, ptr %a1.first.addr.534
  %a1.last.addr.536 = getelementptr inbounds i32, ptr %a.bounds.533, i32 1
  %a1.last.537 = load i32, ptr %a1.last.addr.536
  %t538 = load i32, ptr %last_s11880, !range !7
  %t539 = add i32 0, 3
  %t541 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t538, i32 %t539)
  %t542 = extractvalue {i32, i1} %t541, 0
  %t543 = extractvalue {i32, i1} %t541, 1
  br i1 %t543, label %L106, label %L107, !prof !0
L106:
  br label %L10  ; arithmetic overflow
L107:
  %a.last.544 = sext i32 %t542 to i64
  %t545 = sext i32 %a1.first.535 to i64
  %t546 = sext i32 %a1.last.537 to i64
  %index.offset.547 = sub i64 %a.last.544, %t545  ; index - first
  %t548 = sub i64 %t546, %t545
  %t549 = add i64 %t548, 1
  %t550 = icmp slt i64 %t549, 1
  %index.room.551 = select i1 %t550, i64 0, i64 %t549  ; the elements
  %index.outside.552 = icmp uge i64 %index.offset.547, %index.room.551
  br i1 %index.outside.552, label %L108, label %L109, !prof !0
L108:
  br label %L10  ; index check failed
L109:
  %t553 = sext i32 %t542 to i64
  %t554 = sext i32 %a1.first.535 to i64
  %elt.offset.555 = sub nsw i64 %t553, %t554  ; index - A'FIRST
  %a.elt.addr.556 = getelementptr inbounds i8, ptr %a.data.532, i64 %elt.offset.555  ; &A (I)
  ; apply Table (symbol)
  %t557 = load ptr, ptr %table__renamed_addr_s11875  ; renamed address
  ; apply Byte (function)
  %t558 = load i32, ptr %next_s11885, !range !9
  %t559 = add i32 0, 1
  %t561 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t558, i32 %t559)
  %t562 = extractvalue {i32, i1} %t561, 0
  %t563 = extractvalue {i32, i1} %t561, 1
  br i1 %t563, label %L110, label %L111, !prof !0
L110:
  br label %L10  ; arithmetic overflow
L111:
  %t564 = call i32 @byte_s11881(ptr %__frame_base, i32 %t562)
  %t565 = add i32 0, 16
  %t566 = and i32 %t564, 15  ; mod a power of two
  %t567 = add i32 0, 4
  %t569 = mul nsw i32 %t566, %t567  ; wrapping here is erroneous or impossible
  %t570 = zext i32 %t569 to i64
  %a.elt.addr.571 = getelementptr inbounds i8, ptr %t557, i64 %t570  ; &A (I)
  %a.elt.572 = load i8, ptr %a.elt.addr.571  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt.572, ptr %a.elt.addr.556  ; assignment
  ; [sparrow-base64.adb:52:16]
  ; ASSIGN Last :=
  %t573 = load i32, ptr %last_s11880, !range !7
  %t574 = add i32 0, 3
  %t576 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t573, i32 %t574)
  %t577 = extractvalue {i32, i1} %t576, 0
  %t578 = extractvalue {i32, i1} %t576, 1
  br i1 %t578, label %L112, label %L113, !prof !0
L112:
  br label %L10  ; arithmetic overflow
L113:
  %t582 = icmp sge i32 %t577, 0
  %t583 = icmp sle i32 %t577, 2147483647
  %t584 = and i1 %t582, %t583
  br i1 %t584, label %L115, label %L114, !prof !1
L114:
  br label %L10  ; bound check
L115:
  store i32 %t577, ptr %last_s11880  ; assignment
  br label %L87
  ; -- END IF
L87:
  ; [sparrow-base64.adb:55:10]
  ; IF statement
  ; -- evaluate condition
  %t585 = load i8, ptr %using_s11874, !range !8
  %t587 = icmp eq i8 %t585, 0
  %t588 = zext i1 %t587 to i8
  %t589 = icmp ne i8 %t588, 0
  br i1 %t589, label %L117, label %L118  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L117:
  ; [sparrow-base64.adb:56:13]
  ; ASSIGN Last :=
  %t591 = load {ptr, ptr}, ptr %result_s11879
  %a.bounds.592 = extractvalue {ptr, ptr} %t591, 1
  %a1.last.addr.593 = getelementptr inbounds i32, ptr %a.bounds.592, i32 1
  %a1.last.594 = load i32, ptr %a1.last.addr.593
  store i32 %a1.last.594, ptr %last_s11880  ; assignment
  br label %L116
L118:
  br label %L116
  ; -- END IF
L116:
  br label %L74
L76:
  br label %L74
  ; -- END IF
L74:
  ; [sparrow-base64.adb:60:7]
  ; RETURN from Encode
  ; apply Result (symbol)
  %t596 = load {ptr, ptr}, ptr %result_s11879
  %a.data.597 = extractvalue {ptr, ptr} %t596, 0
  %a.bounds.598 = extractvalue {ptr, ptr} %t596, 1
  %a1.first.addr.599 = getelementptr inbounds i32, ptr %a.bounds.598, i32 0
  %a1.first.600 = load i32, ptr %a1.first.addr.599
  %a1.last.addr.601 = getelementptr inbounds i32, ptr %a.bounds.598, i32 1
  %a1.last.602 = load i32, ptr %a1.last.addr.601
  %t603 = add i32 0, 1
  %t604 = load i32, ptr %last_s11880, !range !7
  %t605 = icmp slt i32 %t603, %a1.first.600
  %t606 = icmp sgt i32 %t603, %a1.last.602
  %t607 = or i1 %t605, %t606
  %t608 = icmp slt i32 %t604, %a1.first.600
  %t609 = or i1 %t607, %t608
  %t610 = icmp sgt i32 %t604, %a1.last.602
  %t611 = or i1 %t609, %t610
  %t612 = icmp sle i32 %t603, %t604
  %t613 = and i1 %t611, %t612
  br i1 %t613, label %L119, label %L120, !prof !0
L119:
  br label %L10  ; slice bound outside array
L120:
  %t614 = sub i32 %t603, %a1.first.600
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.597, i32 %t614  ; &A (slice'FIRST)
  %a1.first.addr.617 = getelementptr inbounds i32, ptr %a.bounds.slot.616, i32 0
  store i32 %t603, ptr %a1.first.addr.617
  %a1.last.addr.618 = getelementptr inbounds i32, ptr %a.bounds.slot.616, i32 1
  store i32 %t604, ptr %a1.last.addr.618
  %fat.data.619 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.620 = insertvalue {ptr, ptr} %fat.data.619, ptr %a.bounds.slot.616, 1
  %a.data.621 = extractvalue {ptr, ptr} %fat.620, 0
  %a.bounds.622 = extractvalue {ptr, ptr} %fat.620, 1
  %a1.first.addr.623 = getelementptr inbounds i32, ptr %a.bounds.622, i32 0
  %a1.first.624 = load i32, ptr %a1.first.addr.623
  %a1.last.addr.625 = getelementptr inbounds i32, ptr %a.bounds.622, i32 1
  %a1.last.626 = load i32, ptr %a1.last.addr.625
  %t627 = sext i32 %a1.first.624 to i64
  %t628 = sext i32 %a1.last.626 to i64
  %t629 = sub i64 %t628, %t627
  %t630 = add i64 %t629, 1
  %t631 = icmp sgt i64 %t627, %t628
  %t632 = select i1 %t631, i64 0, i64 %t630
  %t633 = mul i64 %t632, 1
  %a.block.bytes = add i64 %t633, 8  ; bounds and elements together
  %a.bounds.635 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.636 = getelementptr i8, ptr %a.bounds.635, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.635, ptr %a.bounds.622, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.636, ptr %a.data.621, i64 %t633, i1 false)
  %fat.data.637 = insertvalue {ptr, ptr} undef, ptr %a.data.636, 0
  %fat.638 = insertvalue {ptr, ptr} %fat.data.637, ptr %a.bounds.635, 1
  ret {ptr, ptr} %fat.638
}


; ============================================================
; FUNCTION Byte (nested)
  ; [sparrow-base64.adb:27:7]
; ============================================================
define internal i32 @byte_s11881(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %position_s11882 = alloca i32
  %__frame.data_s11873 = getelementptr i8, ptr %__parent_frame, i64 0
  store i32 %p0, ptr %position_s11882
  ; [sparrow-base64.adb:27:66]
  ; RETURN from Byte
  ; apply Data (symbol)
  %t6 = load {ptr, ptr}, ptr %__frame.data_s11873
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i32, ptr %position_s11882, !range !9
  %a.last = sext i32 %t13 to i64
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t15  ; index - first
  %t18 = sub i64 %t16, %t15
  %t19 = add i64 %t18, 1
  %t20 = icmp slt i64 %t19, 1
  %index.room = select i1 %t20, i64 0, i64 %t19  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L123, label %L124, !prof !0
L123:
  br label %L125
L125:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L124:
  %t24 = sext i32 %t13 to i64
  %t25 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t24, %t25  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t29 = zext i8 %a.elt to i32
  %t32 = icmp sge i32 %t29, 0
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L127, label %L126, !prof !1
L126:
  br label %L125  ; bound check
L127:
  ret i32 %t29
}

  ; [sparrow-base64.adb:63:4]
  ; CONST No_Sextet : i32

; ============================================================
; FUNCTION Values_Of
  ; [sparrow-base64.adb:70:4]
; ============================================================
define ptr @sparrow__base64__values_of_s3800811617(ptr nonnull readonly nocapture dereferenceable(64) %p0) {
entry:
  %result_s11890 = alloca [256 x i32]
  %value_s11891 = alloca i32  ; loop parameter
  %table_s11889 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-base64.adb:71:7]
  ; VAR Result : ptr
  call void @llvm.memset.p0.i64(ptr %result_s11890, i8 255, i64 1024, i1 false)  ; aggregate components 0 .. 255
  ; [sparrow-base64.adb:73:7]
  ; FOR Value IN  ... LOOP
  ; -- storage for loop parameter Value
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Value.range.null = icmp sgt i32 0, 63
  br i1 %Value.range.null, label %L133, label %L130, !prof !5  ; -> loop.exit / loop.init
L130:
  store i32 0, ptr %value_s11891
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L131
L131:
  %t10 = load i32, ptr %value_s11891
  ; [sparrow-base64.adb:74:10]
  ; ASSIGN indexed/slice :=
  ; apply Table (symbol)
  %t13 = load i32, ptr %value_s11891, !range !10
  %t14 = zext i32 %t13 to i64
  %a.elt.addr = getelementptr inbounds i8, ptr %table_s11889, i64 %t14  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t17 = zext i8 %a.elt to i32
  %t18 = zext i32 %t17 to i64
  %a.elt.addr.19 = getelementptr inbounds i32, ptr %result_s11890, i64 %t18  ; &A (I)
  %t20 = load i32, ptr %value_s11891, !range !10
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t20, ptr %a.elt.addr.19  ; assignment
  br label %L132
L132:
  %Value.at.last = icmp eq i32 %t10, 63
  br i1 %Value.at.last, label %L133, label %L134  ; -> loop.exit / loop.inc
L134:
  %t22 = add nsw i32 %t10, 1
  store i32 %t22, ptr %value_s11891
  br label %L131
L133:
  ; [sparrow-base64.adb:76:7]
  ; RETURN from Values_Of
  %t23 = call ptr @__ada_sec_stack_alloc(i64 1024)  ; the result, built where it is returned
  %t27 = zext i8 0 to i32
  %t28 = zext i8 255 to i32
  %t29 = sub i32 %t28, %t27
  %t30 = add i32 %t29, 1
  %t31 = icmp sgt i32 %t27, %t28
  %t32 = select i1 %t31, i32 0, i32 %t30
  %t33 = sext i32 %t32 to i64
  %t36 = zext i8 0 to i32
  %t37 = zext i8 255 to i32
  %t38 = sub i32 %t37, %t36
  %t39 = add i32 %t38, 1
  %t40 = icmp sgt i32 %t36, %t37
  %t41 = select i1 %t40, i32 0, i32 %t39
  %t42 = sext i32 %t41 to i64
  %t43 = zext i8 0 to i32
  %t44 = zext i8 255 to i32
  %t45 = sub i32 %t44, %t43
  %t46 = add i32 %t45, 1
  %t47 = icmp sgt i32 %t43, %t44
  %t48 = select i1 %t47, i32 0, i32 %t46
  %t49 = sext i32 %t48 to i64
  %t50 = zext i8 0 to i32
  %t51 = zext i8 255 to i32
  %t52 = sub i32 %t51, %t50
  %t53 = add i32 %t52, 1
  %t54 = icmp sgt i32 %t50, %t51
  %t55 = select i1 %t54, i32 0, i32 %t53
  %t56 = sext i32 %t55 to i64
  %t57 = icmp ne i64 %t49, 0
  %t58 = icmp ne i64 %t33, 0
  %t59 = or i1 %t57, %t58
  %t60 = icmp ne i64 %t42, %t56
  %t61 = and i1 %t60, %t59
  br i1 %t61, label %L135, label %L136, !prof !0
L135:
  br label %L137
L137:
  %t62 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t62)  ; length check failed
  unreachable
L136:
  call void @llvm.memcpy.p0.p0.i64(ptr %t23, ptr %result_s11890, i64 1024, i1 false)  ; constrained array return copy
  ret ptr %t23
}

  ; [sparrow-base64.adb:79:4]
  ; CONST Values : ptr
@sparrow__base64__values = global [2 x [1024 x i8]] zeroinitializer, align 4

; ============================================================
; PROCEDURE Decode
  ; [sparrow-base64.adb:86:4]
; ============================================================
define void @sparrow__base64__decode_s4034653504({ptr, ptr} %p0, ptr nonnull noalias nocapture %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(1) %p3, i8 %p4) {
entry:
  %__frame_base = alloca i8, i64 16, align 16
  %text_s11893 = alloca {ptr, ptr}
  %using_s11897 = alloca i8
  %ss.mark = alloca { ptr, i64, i64 }
  %table__renamed_addr_s11898 = alloca ptr  ; renamed address slot
  %pending_s11900 = getelementptr i8, ptr %__frame_base, i64 0  ; Pending in the activation record
  %bits_s11901 = getelementptr i8, ptr %__frame_base, i64 4  ; Bits in the activation record
  %length_s11902 = alloca i32
  %t54 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %position_s11904 = alloca i32  ; loop parameter
  %value_s11905 = alloca i32
  %byte_s11906 = alloca i32
  ; Frame for nested function access
  store {ptr, ptr} %p0, ptr %text_s11893
  %data_s11894 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %last_s11895 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %valid_s11896 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %using_s11897
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  %t8 = load i8, ptr %using_s11897, !range !8
  %t9 = sext i8 %t8 to i32
  %t10 = zext i32 %t9 to i64
  %a.elt.addr = getelementptr inbounds [1024 x i8], ptr @sparrow__base64__values, i64 %t10  ; &A (I) (composite component)
  store ptr %a.elt.addr, ptr %table__renamed_addr_s11898
  ; [sparrow-base64.adb:93:7]
  ; VAR Pending : i32
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t12, ptr %pending_s11900
  ; [sparrow-base64.adb:94:7]
  ; VAR Bits : i32
  %t13 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t13, ptr %bits_s11901
  ; [sparrow-base64.adb:95:7]
  ; VAR Length : i32
  %t15 = load {ptr, ptr}, ptr %text_s11893
  %a.bounds = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t29 = sext i32 0 to i64
  %t30 = sext i32 2147483647 to i64
  %t31 = icmp sge i64 %t26, %t29
  %t32 = icmp sle i64 %t26, %t30
  %t33 = and i1 %t31, %t32
  br i1 %t33, label %L141, label %L140, !prof !1
L140:
  br label %L142
L142:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; bound check
  unreachable
L141:
  %t35 = trunc i64 %t26 to i32
  store i32 %t35, ptr %length_s11902
  store i1 true, ptr @holds_bits_s11903.elab  ; Holds_Bits body elaborated
  ; [sparrow-base64.adb:109:7]
  ; ASSIGN Data :=
  %t36 = load {ptr, ptr}, ptr %data_s11894
  %a.bounds.37 = extractvalue {ptr, ptr} %t36, 1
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
  %t48 = mul i64 %t47, 1
  %t49 = icmp slt i64 %t48, 0
  %t50 = select i1 %t49, i64 0, i64 %t48
  %t51 = icmp ugt i64 %t50, 2147483647
  br i1 %t51, label %L143, label %L144, !prof !0
L143:
  br label %L145
L145:
  %t52 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t52)  ; aggregate size exceeds INTEGER range
  unreachable
L144:
  %t53 = call ptr @__ada_sec_stack_alloc(i64 %t50)  ; an actual too large to trust to the stack
  %t55 = icmp sgt i32 %a1.first.39, %a1.last.41
  br i1 %t55, label %L149, label %L146, !prof !5  ; -> loop.exit / loop.init
L146:
  store i32 %a1.first.39, ptr %t54
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L147
L147:
  %t57 = load i32, ptr %t54
  %t58 = sub i32 %t57, %a1.first.39
  %t62 = zext i8 0 to i32
  %t63 = icmp sge i32 %t62, 0
  %t64 = icmp sle i32 %t62, 255
  %t65 = and i1 %t63, %t64
  br i1 %t65, label %L151, label %L150, !prof !1
L150:
  br label %L142  ; bound check
L151:
  %t66 = getelementptr i8, ptr %t53, i32 %t58
  store i8 0, ptr %t66
  br label %L148
L148:
  %t67 = icmp eq i32 %t57, %a1.last.41
  br i1 %t67, label %L149, label %L152  ; -> loop.exit / loop.inc
L152:
  %t68 = add nsw i32 %t57, 1
  store i32 %t68, ptr %t54
  br label %L147
L149:
  %a1.first.addr.70 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first.39, ptr %a1.first.addr.70
  %a1.last.addr.71 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last.41, ptr %a1.last.addr.71
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t53, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t36, 0
  %a.bounds.75 = extractvalue {ptr, ptr} %t36, 1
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
  %t86 = icmp slt i64 %t85, 0
  %t87 = select i1 %t86, i64 0, i64 %t85
  %a.bounds.88 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a1.last.addr.91 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.92 = load i32, ptr %a1.last.addr.91
  %t93 = sext i32 %a1.first.90 to i64
  %t94 = sext i32 %a1.last.92 to i64
  %t95 = sub i64 %t94, %t93
  %t96 = add i64 %t95, 1
  %t97 = icmp sgt i64 %t93, %t94
  %t98 = select i1 %t97, i64 0, i64 %t96
  %a1.first.addr.99 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.100 = load i32, ptr %a1.first.addr.99
  %a1.last.addr.101 = getelementptr inbounds i32, ptr %a.bounds.88, i32 1
  %a1.last.102 = load i32, ptr %a1.last.addr.101
  %t103 = sext i32 %a1.first.100 to i64
  %t104 = sext i32 %a1.last.102 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = sext i32 %a1.first.110 to i64
  %t114 = sext i32 %a1.last.112 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.75, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  %a1.last.addr.121 = getelementptr inbounds i32, ptr %a.bounds.75, i32 1
  %a1.last.122 = load i32, ptr %a1.last.addr.121
  %t123 = sext i32 %a1.first.120 to i64
  %t124 = sext i32 %a1.last.122 to i64
  %t125 = sub i64 %t124, %t123
  %t126 = add i64 %t125, 1
  %t127 = icmp sgt i64 %t123, %t124
  %t128 = select i1 %t127, i64 0, i64 %t126
  %t129 = icmp ne i64 %t108, 0
  %t130 = icmp ne i64 %t128, 0
  %t131 = or i1 %t129, %t130
  %t132 = icmp ne i64 %t98, %t118
  %t133 = and i1 %t132, %t131
  br i1 %t133, label %L153, label %L154, !prof !0
L153:
  br label %L142  ; length check failed
L154:
  %a.data.134 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.134, i64 %t87, i1 false)
  ; [sparrow-base64.adb:110:7]
  ; ASSIGN Last :=
  %t136 = load {ptr, ptr}, ptr %data_s11894
  %a.bounds.137 = extractvalue {ptr, ptr} %t136, 1
  %a1.first.addr.138 = getelementptr inbounds i32, ptr %a.bounds.137, i32 0
  %a1.first.139 = load i32, ptr %a1.first.addr.138
  %t140 = add i32 0, 1
  %t142 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.139, i32 %t140)
  %t143 = extractvalue {i32, i1} %t142, 0
  %t144 = extractvalue {i32, i1} %t142, 1
  br i1 %t144, label %L155, label %L156, !prof !0
L155:
  br label %L142  ; arithmetic overflow
L156:
  %t148 = icmp sge i32 %t143, 0
  %t149 = icmp sle i32 %t143, 2147483647
  %t150 = and i1 %t148, %t149
  br i1 %t150, label %L158, label %L157, !prof !1
L157:
  br label %L142  ; bound check
L158:
  store i32 %t143, ptr %last_s11895  ; assignment
  ; [sparrow-base64.adb:111:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s11896  ; assignment
  ; [sparrow-base64.adb:113:7]
  ; LOOP (anonymous)
  %iteration.mark.153 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L159
  ; -- loop header (L159)
L159:
  ; -- WHILE condition
  %t154 = load i32, ptr %length_s11902, !range !7
  %t155 = add i32 0, 0
  %t156 = icmp sgt i32 %t154, %t155
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br label %Landthen_check164
Landthen_check164:
  br i1 %t158, label %Landthen_right162, label %Landthen_done163
Landthen_right162:
  ; apply Text (symbol)
  %t159 = load {ptr, ptr}, ptr %text_s11893
  %a.data.160 = extractvalue {ptr, ptr} %t159, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %t159, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t167 = load {ptr, ptr}, ptr %text_s11893
  %a.bounds.168 = extractvalue {ptr, ptr} %t167, 1
  %a1.first.addr.169 = getelementptr inbounds i32, ptr %a.bounds.168, i32 0
  %a1.first.170 = load i32, ptr %a1.first.addr.169
  %t171 = load i32, ptr %length_s11902, !range !7
  %t172 = add i32 0, 1
  %t174 = sub nsw i32 %t171, %t172  ; wrapping here is erroneous or impossible
  %t176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.170, i32 %t174)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L165, label %L166, !prof !0
L165:
  br label %L142  ; arithmetic overflow
L166:
  %a.last = sext i32 %t177 to i64
  %t180 = sext i32 %a1.first.163 to i64
  %t181 = sext i32 %a1.last.165 to i64
  %index.offset = sub i64 %a.last, %t180  ; index - first
  %t183 = sub i64 %t181, %t180
  %t184 = add i64 %t183, 1
  %t185 = icmp slt i64 %t184, 1
  %index.room = select i1 %t185, i64 0, i64 %t184  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L167, label %L168, !prof !0
L167:
  br label %L142  ; index check failed
L168:
  %t188 = sext i32 %t177 to i64
  %t189 = sext i32 %a1.first.163 to i64
  %elt.offset = sub nsw i64 %t188, %t189  ; index - A'FIRST
  %a.elt.addr.191 = getelementptr inbounds i8, ptr %a.data.160, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.191  ; A (I)
  %t193 = add i8 0, 61
  %t194 = icmp eq i8 %a.elt, %t193
  %t195 = zext i1 %t194 to i8
  %t196 = icmp ne i8 %t195, 0
  br label %Landthen_merge169
Landthen_merge169:
  br label %Landthen_done163
Landthen_done163:
  %t197 = phi i1 [ false, %Landthen_check164 ], [ %t196, %Landthen_merge169 ]
  %t198 = zext i1 %t197 to i8
  %t199 = icmp ne i8 %t198, 0
  br i1 %t199, label %L160, label %L161  ; WHILE cond -> body/exit
  ; -- loop body (L160)
L160:
  ; [sparrow-base64.adb:114:10]
  ; ASSIGN Length :=
  %t200 = load i32, ptr %length_s11902, !range !7
  %t201 = add i32 0, 1
  %t203 = sub nsw i32 %t200, %t201  ; wrapping here is erroneous or impossible
  %t207 = icmp sge i32 %t203, 0
  %t208 = icmp sle i32 %t203, 2147483647
  %t209 = and i1 %t207, %t208
  br i1 %t209, label %L171, label %L170, !prof !1
L170:
  br label %L142  ; bound check
L171:
  store i32 %t203, ptr %length_s11902  ; assignment
  ; -- back to loop header
  br label %L159
  ; -- END LOOP (L161)
L161:
  ; [sparrow-base64.adb:117:7]
  ; IF statement
  ; -- evaluate condition
  %t210 = load i32, ptr %length_s11902, !range !7
  %t211 = add i32 0, 4
  %t212 = and i32 %t210, 3  ; mod a power of two
  %t213 = add i32 0, 1
  %t214 = icmp eq i32 %t212, %t213
  %t215 = zext i1 %t214 to i8
  %t216 = icmp ne i8 %t215, 0
  br i1 %t216, label %L173, label %L174  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L173:
  ; [sparrow-base64.adb:118:10]
  ; RETURN from Decode
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L174:
  br label %L172
  ; -- END IF
L172:
  ; [sparrow-base64.adb:121:7]
  ; FOR Position IN  ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t219 = load {ptr, ptr}, ptr %text_s11893
  %a.bounds.220 = extractvalue {ptr, ptr} %t219, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %t224 = load {ptr, ptr}, ptr %text_s11893
  %a.bounds.225 = extractvalue {ptr, ptr} %t224, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %t228 = add i32 0, 1
  %t230 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.227, i32 %t228)
  %t231 = extractvalue {i32, i1} %t230, 0
  %t232 = extractvalue {i32, i1} %t230, 1
  br i1 %t232, label %L175, label %L176, !prof !0
L175:
  br label %L142  ; arithmetic overflow
L176:
  %t233 = load i32, ptr %length_s11902, !range !7
  %t235 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t231, i32 %t233)
  %t236 = extractvalue {i32, i1} %t235, 0
  %t237 = extractvalue {i32, i1} %t235, 1
  br i1 %t237, label %L177, label %L178, !prof !0
L177:
  br label %L142  ; arithmetic overflow
L178:
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %a1.first.222, %t236
  br i1 %Position.range.null, label %L182, label %L179, !prof !5  ; -> loop.exit / loop.init
L179:
  store i32 %a1.first.222, ptr %position_s11904
  %iteration.mark.239 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L180
L180:
  %t240 = load i32, ptr %position_s11904
  ; [sparrow-base64.adb:122:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-base64.adb:123:13]
  ; CONST Value : i32
  ; apply Table (symbol)
  %t241 = load ptr, ptr %table__renamed_addr_s11898  ; renamed address
  ; apply Text (symbol)
  %t242 = load {ptr, ptr}, ptr %text_s11893
  %a.data.243 = extractvalue {ptr, ptr} %t242, 0
  %a.bounds.244 = extractvalue {ptr, ptr} %t242, 1
  %a1.first.addr.245 = getelementptr inbounds i32, ptr %a.bounds.244, i32 0
  %a1.first.246 = load i32, ptr %a1.first.addr.245
  %a1.last.addr.247 = getelementptr inbounds i32, ptr %a.bounds.244, i32 1
  %a1.last.248 = load i32, ptr %a1.last.addr.247
  %t249 = load i32, ptr %position_s11904, !range !9
  %a.last.250 = sext i32 %t249 to i64
  %t251 = sext i32 %a1.first.246 to i64
  %t252 = sext i32 %a1.last.248 to i64
  %index.offset.253 = sub i64 %a.last.250, %t251  ; index - first
  %t254 = sub i64 %t252, %t251
  %t255 = add i64 %t254, 1
  %t256 = icmp slt i64 %t255, 1
  %index.room.257 = select i1 %t256, i64 0, i64 %t255  ; the elements
  %index.outside.258 = icmp uge i64 %index.offset.253, %index.room.257
  br i1 %index.outside.258, label %L183, label %L184, !prof !0
L183:
  br label %L142  ; index check failed
L184:
  %t259 = sext i32 %t249 to i64
  %t260 = sext i32 %a1.first.246 to i64
  %elt.offset.261 = sub nsw i64 %t259, %t260  ; index - A'FIRST
  %a.elt.addr.262 = getelementptr inbounds i8, ptr %a.data.243, i64 %elt.offset.261  ; &A (I)
  %a.elt.263 = load i8, ptr %a.elt.addr.262  ; A (I)
  %t264 = zext i8 %a.elt.263 to i32
  %t265 = zext i32 %t264 to i64
  %a.elt.addr.266 = getelementptr inbounds i32, ptr %t241, i64 %t265  ; &A (I)
  %a.elt.267 = load i32, ptr %a.elt.addr.266  ; A (I)
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %a.elt.267, ptr %value_s11905
  ; [sparrow-base64.adb:124:13]
  ; VAR Byte : i32
  ; [sparrow-base64.adb:126:13]
  ; IF statement
  ; -- evaluate condition
  %t268 = load i32, ptr %value_s11905
  %t270 = icmp eq i32 %t268, -1
  %t271 = zext i1 %t270 to i8
  %t272 = icmp ne i8 %t271, 0
  br i1 %t272, label %L186, label %L187  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L186:
  ; [sparrow-base64.adb:127:16]
  ; RETURN from Decode
  %ss.mark.held.273 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.273)  ; leaving every secondary stack master
  ret void
L187:
  br label %L185
  ; -- END IF
L185:
  ; [sparrow-base64.adb:130:13]
  ; IF statement
  ; -- evaluate condition
  %t274 = load i32, ptr %bits_s11901
  %t275 = add i32 0, 0
  %t276 = icmp eq i32 %t274, %t275
  %t277 = zext i1 %t276 to i8
  %t278 = icmp ne i8 %t277, 0
  br i1 %t278, label %L189, label %L190  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L189:
  ; [sparrow-base64.adb:131:16]
  ; ASSIGN Pending :=
  %t279 = load i32, ptr %value_s11905
  %t283 = icmp sge i32 %t279, 0
  %t284 = icmp sle i32 %t279, 2147483647
  %t285 = and i1 %t283, %t284
  br i1 %t285, label %L192, label %L191, !prof !1
L191:
  br label %L142  ; bound check
L192:
  store i32 %t279, ptr %pending_s11900  ; assignment
  ; [sparrow-base64.adb:132:16]
  ; ASSIGN Bits :=
  %t286 = add i32 0, 6
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t286, ptr %bits_s11901  ; assignment
  br label %L188
L190:
  ; -- ELSE branch
  ; [sparrow-base64.adb:134:16]
  ; IF statement
  ; -- evaluate condition
  %t288 = load i32, ptr %last_s11895, !range !7
  %t290 = load {ptr, ptr}, ptr %data_s11894
  %a.bounds.291 = extractvalue {ptr, ptr} %t290, 1
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %t294 = icmp sge i32 %t288, %a1.last.293
  %t295 = zext i1 %t294 to i8
  %t296 = icmp ne i8 %t295, 0
  br i1 %t296, label %L194, label %L195  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L194:
  ; [sparrow-base64.adb:135:19]
  ; RETURN from Decode
  %ss.mark.held.297 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.297)  ; leaving every secondary stack master
  ret void
L195:
  br label %L193
  ; -- END IF
L193:
  ; [sparrow-base64.adb:137:16]
  ; CASE statement
  ; -- evaluate selector expression
  %t298 = load i32, ptr %bits_s11901
  ; -- dispatch 3 alternative(s): 2 switch entry(s), 0 range compare(s)
  switch i32 %t298, label %L199 [ i32 2, label %L197 i32 4, label %L198 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L197)
L197:
  ; [sparrow-base64.adb:139:22]
  ; ASSIGN Byte :=
  %t299 = load i32, ptr %pending_s11900
  %t300 = add i32 0, 64
  %t302 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t299, i32 %t300)
  %t303 = extractvalue {i32, i1} %t302, 0
  %t304 = extractvalue {i32, i1} %t302, 1
  br i1 %t304, label %L200, label %L201, !prof !0
L200:
  br label %L142  ; arithmetic overflow
L201:
  %t305 = load i32, ptr %value_s11905
  %t307 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t303, i32 %t305)
  %t308 = extractvalue {i32, i1} %t307, 0
  %t309 = extractvalue {i32, i1} %t307, 1
  br i1 %t309, label %L202, label %L203, !prof !0
L202:
  br label %L142  ; arithmetic overflow
L203:
  %t313 = icmp sge i32 %t308, 0
  %t314 = icmp sle i32 %t308, 255
  %t315 = and i1 %t313, %t314
  br i1 %t315, label %L205, label %L204, !prof !1
L204:
  br label %L142  ; bound check
L205:
  store i32 %t308, ptr %byte_s11906  ; assignment
  ; [sparrow-base64.adb:140:22]
  ; ASSIGN Pending :=
  %t316 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t316, ptr %pending_s11900  ; assignment
  br label %L196
  ; -- alternative #2 body (L198)
L198:
  ; [sparrow-base64.adb:142:22]
  ; ASSIGN Byte :=
  %t318 = load i32, ptr %pending_s11900
  %t319 = add i32 0, 16
  %t321 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t318, i32 %t319)
  %t322 = extractvalue {i32, i1} %t321, 0
  %t323 = extractvalue {i32, i1} %t321, 1
  br i1 %t323, label %L206, label %L207, !prof !0
L206:
  br label %L142  ; arithmetic overflow
L207:
  %t324 = load i32, ptr %value_s11905
  %t325 = add i32 0, 4
  %t326 = sdiv i32 %t324, %t325
  %t328 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t322, i32 %t326)
  %t329 = extractvalue {i32, i1} %t328, 0
  %t330 = extractvalue {i32, i1} %t328, 1
  br i1 %t330, label %L208, label %L209, !prof !0
L208:
  br label %L142  ; arithmetic overflow
L209:
  %t334 = icmp sge i32 %t329, 0
  %t335 = icmp sle i32 %t329, 255
  %t336 = and i1 %t334, %t335
  br i1 %t336, label %L211, label %L210, !prof !1
L210:
  br label %L142  ; bound check
L211:
  store i32 %t329, ptr %byte_s11906  ; assignment
  ; [sparrow-base64.adb:143:22]
  ; ASSIGN Pending :=
  %t337 = load i32, ptr %value_s11905
  %t338 = add i32 0, 4
  %t339 = and i32 %t337, 3  ; mod a power of two
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t339, ptr %pending_s11900  ; assignment
  br label %L196
  ; -- alternative #3 body (L199)
L199:
  ; [sparrow-base64.adb:145:22]
  ; ASSIGN Byte :=
  %t341 = load i32, ptr %pending_s11900
  %t342 = add i32 0, 4
  %t344 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t341, i32 %t342)
  %t345 = extractvalue {i32, i1} %t344, 0
  %t346 = extractvalue {i32, i1} %t344, 1
  br i1 %t346, label %L212, label %L213, !prof !0
L212:
  br label %L142  ; arithmetic overflow
L213:
  %t347 = load i32, ptr %value_s11905
  %t348 = add i32 0, 16
  %t349 = sdiv i32 %t347, %t348
  %t351 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t345, i32 %t349)
  %t352 = extractvalue {i32, i1} %t351, 0
  %t353 = extractvalue {i32, i1} %t351, 1
  br i1 %t353, label %L214, label %L215, !prof !0
L214:
  br label %L142  ; arithmetic overflow
L215:
  %t357 = icmp sge i32 %t352, 0
  %t358 = icmp sle i32 %t352, 255
  %t359 = and i1 %t357, %t358
  br i1 %t359, label %L217, label %L216, !prof !1
L216:
  br label %L142  ; bound check
L217:
  store i32 %t352, ptr %byte_s11906  ; assignment
  ; [sparrow-base64.adb:146:22]
  ; ASSIGN Pending :=
  %t360 = load i32, ptr %value_s11905
  %t361 = add i32 0, 16
  %t362 = and i32 %t360, 15  ; mod a power of two
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t362, ptr %pending_s11900  ; assignment
  br label %L196
  ; -- END CASE (L196)
L196:
  ; [sparrow-base64.adb:148:16]
  ; ASSIGN Bits :=
  %t364 = load i32, ptr %bits_s11901
  %t365 = add i32 0, 2
  %t367 = sub nsw i32 %t364, %t365  ; wrapping here is erroneous or impossible
  %t371 = icmp sge i32 %t367, 0
  %t372 = icmp sle i32 %t367, 6
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L219, label %L218, !prof !1
L218:
  br label %L142  ; bound check
L219:
  store i32 %t367, ptr %bits_s11901  ; assignment
  ; [sparrow-base64.adb:149:16]
  ; ASSIGN Last :=
  %t374 = load i32, ptr %last_s11895, !range !7
  %t375 = add i32 0, 1
  %t377 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t374, i32 %t375)
  %t378 = extractvalue {i32, i1} %t377, 0
  %t379 = extractvalue {i32, i1} %t377, 1
  br i1 %t379, label %L220, label %L221, !prof !0
L220:
  br label %L142  ; arithmetic overflow
L221:
  %t383 = icmp sge i32 %t378, 0
  %t384 = icmp sle i32 %t378, 2147483647
  %t385 = and i1 %t383, %t384
  br i1 %t385, label %L223, label %L222, !prof !1
L222:
  br label %L142  ; bound check
L223:
  store i32 %t378, ptr %last_s11895  ; assignment
  ; [sparrow-base64.adb:150:16]
  ; ASSIGN indexed/slice :=
  %t386 = load {ptr, ptr}, ptr %data_s11894
  %a.data.387 = extractvalue {ptr, ptr} %t386, 0
  %a.bounds.388 = extractvalue {ptr, ptr} %t386, 1
  %a1.first.addr.389 = getelementptr inbounds i32, ptr %a.bounds.388, i32 0
  %a1.first.390 = load i32, ptr %a1.first.addr.389
  %a1.last.addr.391 = getelementptr inbounds i32, ptr %a.bounds.388, i32 1
  %a1.last.392 = load i32, ptr %a1.last.addr.391
  %t393 = load i32, ptr %last_s11895, !range !7
  %a.last.394 = sext i32 %t393 to i64
  %t395 = sext i32 %a1.first.390 to i64
  %t396 = sext i32 %a1.last.392 to i64
  %index.offset.397 = sub i64 %a.last.394, %t395  ; index - first
  %t398 = sub i64 %t396, %t395
  %t399 = add i64 %t398, 1
  %t400 = icmp slt i64 %t399, 1
  %index.room.401 = select i1 %t400, i64 0, i64 %t399  ; the elements
  %index.outside.402 = icmp uge i64 %index.offset.397, %index.room.401
  br i1 %index.outside.402, label %L224, label %L225, !prof !0
L224:
  br label %L142  ; index check failed
L225:
  %t403 = sext i32 %t393 to i64
  %t404 = sext i32 %a1.first.390 to i64
  %elt.offset.405 = sub nsw i64 %t403, %t404  ; index - A'FIRST
  %a.elt.addr.406 = getelementptr inbounds i8, ptr %a.data.387, i64 %elt.offset.405  ; &A (I)
  %t408 = load i32, ptr %byte_s11906
  %t409 = icmp slt i32 %t408, 0
  br i1 %t409, label %L228, label %L226, !prof !0
L226:
  %t410 = icmp sgt i32 %t408, 255
  br i1 %t410, label %L228, label %L227, !prof !0
L228:
  br label %L142  ; 'VAL
L227:
  %t411 = trunc i32 %t408 to i8
  %t414 = zext i8 %t411 to i32
  %t415 = icmp sge i32 %t414, 0
  %t416 = icmp sle i32 %t414, 255
  %t417 = and i1 %t415, %t416
  br i1 %t417, label %L230, label %L229, !prof !1
L229:
  br label %L142  ; bound check
L230:
  store i8 %t411, ptr %a.elt.addr.406  ; assignment
  br label %L188
  ; -- END IF
L188:
  br label %L181
L181:
  %Position.at.last = icmp eq i32 %t240, %t236
  br i1 %Position.at.last, label %L182, label %L231  ; -> loop.exit / loop.inc
L231:
  %t419 = add nsw i32 %t240, 1
  store i32 %t419, ptr %position_s11904
  br label %L180
L182:
  ; [sparrow-base64.adb:155:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s11896  ; assignment
  %ss.mark.held.422 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.422)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Holds_Bits (nested)
  ; [sparrow-base64.adb:101:7]
; ============================================================
define internal i8 @holds_bits_s11903(ptr %__parent_frame) inlinehint nounwind uwtable {
entry:
  %__frame.pending_s11900 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.bits_s11901 = getelementptr i8, ptr %__parent_frame, i64 4
  ; [sparrow-base64.adb:102:10]
  ; RETURN from Holds_Bits
  ; [sparrow-base64.adb:102:10]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i32, ptr %__frame.bits_s11901
  ; -- dispatch 5 alternative(s): 4 switch entry(s), 0 range compare(s)
  switch i32 %t5, label %L239 [ i32 0, label %L235 i32 2, label %L236 i32 4, label %L237 i32 6, label %L238 ]
  ; -- CASE expression alternatives
L235:
  %t6 = load i32, ptr %__frame.pending_s11900
  %t7 = add i32 0, 0
  %t8 = icmp eq i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  br label %L240
L240:
  br label %L234
L236:
  %t10 = load i32, ptr %__frame.pending_s11900
  %t11 = add i32 0, 4
  %t12 = icmp slt i32 %t10, %t11
  %t13 = zext i1 %t12 to i8
  br label %L241
L241:
  br label %L234
L237:
  %t14 = load i32, ptr %__frame.pending_s11900
  %t15 = add i32 0, 16
  %t16 = icmp slt i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  br label %L242
L242:
  br label %L234
L238:
  %t18 = load i32, ptr %__frame.pending_s11900
  %t19 = add i32 0, 64
  %t20 = icmp slt i32 %t18, %t19
  %t21 = zext i1 %t20 to i8
  br label %L243
L243:
  br label %L234
L239:
  br label %L244
L244:
  br label %L234
L234:
  %t23 = phi i8 [ %t9, %L240 ], [ %t13, %L241 ], [ %t17, %L242 ], [ %t21, %L243 ], [ 0, %L244 ]
  ret i8 %t23
}


; Package body elaboration
define void @sparrow__base64___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L246, label %L245, !prof !1  ; stack extent probe
L245:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L246
L246:
  ; elaborate Characters
  %t6 = getelementptr i8, ptr @sparrow__base64__characters, i64 0
  %t7 = getelementptr [64 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t7, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t14 = icmp sle i32 0, 63
  %t15 = icmp slt i32 0, 0
  %t16 = icmp sgt i32 63, 63
  %t17 = or i1 %t15, %t16  ; component bounds vs index subtype
  %t18 = and i1 %t14, %t17
  br i1 %t18, label %L247, label %L248, !prof !0
L247:
  br label %L249
L249:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; aggregate component bounds exceed the component index subtype
  unreachable
L248:
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t25 = icmp ne i32 %a1.first, 0
  %t26 = icmp ne i32 %a1.last, 63
  %t27 = or i1 %t25, %t26
  br i1 %t27, label %L250, label %L251, !prof !0
L250:
  br label %L249  ; aggregate component bounds do not equal component subtype
L251:
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t29 = getelementptr i8, ptr %t6, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %a.data, i64 64, i1 false)
  %t30 = getelementptr [64 x i8], ptr @.str2, i64 0, i64 0
  %fat.data.31 = insertvalue {ptr, ptr} undef, ptr %t30, 0
  %fat.32 = insertvalue {ptr, ptr} %fat.data.31, ptr @.bnd2, 1
  %t37 = icmp sle i32 0, 63
  %t38 = icmp slt i32 0, 0
  %t39 = icmp sgt i32 63, 63
  %t40 = or i1 %t38, %t39  ; component bounds vs index subtype
  %t41 = and i1 %t37, %t40
  br i1 %t41, label %L252, label %L253, !prof !0
L252:
  br label %L249  ; aggregate component bounds exceed the component index subtype
L253:
  %a.bounds.42 = extractvalue {ptr, ptr} %fat.32, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t47 = icmp ne i32 %a1.first.44, 0
  %t48 = icmp ne i32 %a1.last.46, 63
  %t49 = or i1 %t47, %t48
  br i1 %t49, label %L254, label %L255, !prof !0
L254:
  br label %L249  ; aggregate component bounds do not equal component subtype
L255:
  %a.data.50 = extractvalue {ptr, ptr} %fat.32, 0
  %t51 = getelementptr i8, ptr %t6, i64 64
  call void @llvm.memcpy.p0.p0.i64(ptr %t51, ptr %a.data.50, i64 64, i1 false)
  store i1 true, ptr @sparrow__base64__encode_s2596173380.elab  ; Encode body elaborated
  ; elaborate Values
  %t53 = getelementptr i8, ptr @sparrow__base64__values, i64 0
  ; apply Values_Of (function)
  ; apply Characters (symbol)
  %t56 = sext i8 0 to i32
  %t57 = zext i32 %t56 to i64
  %a.elt.addr = getelementptr inbounds [64 x i8], ptr @sparrow__base64__characters, i64 %t57  ; &A (I) (composite component)
  %t59 = call ptr @sparrow__base64__values_of_s3800811617(ptr %a.elt.addr)
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr @.bnd3, 1
  %t66 = icmp sle i8 0, 255
  %t67 = icmp slt i8 0, 0
  %t68 = icmp sgt i8 255, 255
  %t69 = or i1 %t67, %t68  ; component bounds vs index subtype
  %t70 = and i1 %t66, %t69
  br i1 %t70, label %L256, label %L257, !prof !0
L256:
  br label %L249  ; aggregate component bounds exceed the component index subtype
L257:
  %a.bounds.71 = extractvalue {ptr, ptr} %fat.61, 1
  %a1.first.addr.72 = getelementptr inbounds i8, ptr %a.bounds.71, i32 0
  %a1.first.73 = load i8, ptr %a1.first.addr.72
  %a1.last.addr.74 = getelementptr inbounds i8, ptr %a.bounds.71, i32 1
  %a1.last.75 = load i8, ptr %a1.last.addr.74
  %t76 = icmp ne i8 %a1.first.73, 0
  %t77 = icmp ne i8 %a1.last.75, 255
  %t78 = or i1 %t76, %t77
  br i1 %t78, label %L258, label %L259, !prof !0
L258:
  br label %L249  ; aggregate component bounds do not equal component subtype
L259:
  %t79 = getelementptr i8, ptr %t53, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t79, ptr %t59, i64 1024, i1 false)
  ; apply Values_Of (function)
  ; apply Characters (symbol)
  %t82 = sext i8 1 to i32
  %t83 = zext i32 %t82 to i64
  %a.elt.addr.84 = getelementptr inbounds [64 x i8], ptr @sparrow__base64__characters, i64 %t83  ; &A (I) (composite component)
  %t85 = call ptr @sparrow__base64__values_of_s3800811617(ptr %a.elt.addr.84)
  %fat.data.86 = insertvalue {ptr, ptr} undef, ptr %t85, 0
  %fat.87 = insertvalue {ptr, ptr} %fat.data.86, ptr @.bnd4, 1
  %t92 = icmp sle i8 0, 255
  %t93 = icmp slt i8 0, 0
  %t94 = icmp sgt i8 255, 255
  %t95 = or i1 %t93, %t94  ; component bounds vs index subtype
  %t96 = and i1 %t92, %t95
  br i1 %t96, label %L260, label %L261, !prof !0
L260:
  br label %L249  ; aggregate component bounds exceed the component index subtype
L261:
  %a.bounds.97 = extractvalue {ptr, ptr} %fat.87, 1
  %a1.first.addr.98 = getelementptr inbounds i8, ptr %a.bounds.97, i32 0
  %a1.first.99 = load i8, ptr %a1.first.addr.98
  %a1.last.addr.100 = getelementptr inbounds i8, ptr %a.bounds.97, i32 1
  %a1.last.101 = load i8, ptr %a1.last.addr.100
  %t102 = icmp ne i8 %a1.first.99, 0
  %t103 = icmp ne i8 %a1.last.101, 255
  %t104 = or i1 %t102, %t103
  br i1 %t104, label %L262, label %L263, !prof !0
L262:
  br label %L249  ; aggregate component bounds do not equal component subtype
L263:
  %t105 = getelementptr i8, ptr %t53, i64 1024
  call void @llvm.memcpy.p0.p0.i64(ptr %t105, ptr %t85, i64 1024, i1 false)
  store i1 true, ptr @sparrow__base64__decode_s4034653504.elab  ; Decode body elaborated
  store i1 true, ptr @sparrow__base64.elab  ; Base64 body elaborated
  ret void
}


; String constants
@sparrow__base64.elab = linkonce_odr global i1 false
@sparrow__base64__encode_s2596173380.elab = linkonce_odr global i1 false
@sparrow__base64__decoded_length_s2598070833.elab = linkonce_odr global i1 false
@sparrow__base64__decode_s4034653504.elab = linkonce_odr global i1 false
@byte_s11881.elab = linkonce_odr global i1 false
@sparrow__base64__values_of_s3800811617.elab = linkonce_odr global i1 false
@holds_bits_s11903.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [64 x i8] c"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 0, i32 63]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [64 x i8] c"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 0, i32 63]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i8] [i8 0, i8 255]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i8] [i8 0, i8 255]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L685, label %L684, !prof !1  ; stack extent probe
L684:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L685
L685:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L687, label %L686, !prof !1
L686:
  br label %L688
L688:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L687:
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
!8 = !{i8 0, i8 2}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i32 0, i32 64}
!11 = !{i8 0, i8 3}
