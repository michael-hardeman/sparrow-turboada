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

  ; [sparrow-deflate.ads:27:4]
  ; CONST Window_Size : i32
  ; [sparrow-deflate.ads:28:4]
  ; CONST Hash_Bits : i32
  ; [sparrow-deflate.ads:29:4]
  ; CONST Block_Symbols : i32
  ; [sparrow-deflate.adb:5:4]
  ; CONST Min_Match : i32
  ; [sparrow-deflate.adb:6:4]
  ; CONST Max_Match : i32
  ; [sparrow-deflate.adb:8:4]
  ; CONST Max_Chain : i32
  ; [sparrow-deflate.adb:9:4]
  ; CONST Nice_Length : i32
  ; [sparrow-deflate.adb:10:4]
  ; CONST Lazy_Limit : i32
  ; [sparrow-deflate.adb:21:4]
  ; CONST End_Of_Block : i32
@sparrow__deflate__end_of_block = linkonce_odr constant i32 256
  ; [sparrow-deflate.adb:29:4]
  ; CONST Length_Base : ptr
@sparrow__deflate__length_base = global [29 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:32:4]
  ; CONST Length_Extra : ptr
@sparrow__deflate__length_extra = global [29 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:35:4]
  ; CONST Distance_Base : ptr
@sparrow__deflate__distance_base = global [30 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:38:4]
  ; CONST Distance_Extra : ptr
@sparrow__deflate__distance_extra = global [30 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:42:4]
  ; CONST Code_Length_Order : ptr
@sparrow__deflate__code_length_order = global [19 x i32] zeroinitializer, align 4

; ============================================================
; FUNCTION Make_Length_Codes
  ; [sparrow-deflate.adb:47:4]
; ============================================================
define ptr @sparrow__deflate__make_length_codes_s2881658620() {
entry:
  %result_s11998 = alloca [256 x i32]
  %length_s11999 = alloca i32  ; loop parameter
  %symbol_s12000 = alloca i32  ; loop parameter
  ; [sparrow-deflate.adb:48:7]
  ; VAR Result : ptr
  call void @llvm.memset.p0.i64(ptr %result_s11998, i8 0, i64 1024, i1 false)  ; aggregate components 0 .. 255
  ; [sparrow-deflate.adb:50:7]
  ; FOR Length IN  ... LOOP
  ; -- storage for loop parameter Length
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Length.range.null = icmp sgt i32 3, 258
  br i1 %Length.range.null, label %L6, label %L3, !prof !5  ; -> loop.exit / loop.init
L3:
  store i32 3, ptr %length_s11999
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L4
L4:
  %t10 = load i32, ptr %length_s11999
  ; [sparrow-deflate.adb:51:10]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 0, 28
  br i1 %Symbol.range.null, label %L10, label %L7, !prof !5  ; -> loop.exit / loop.init
L7:
  store i32 0, ptr %symbol_s12000
  %iteration.mark.14 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L8
L8:
  %t15 = load i32, ptr %symbol_s12000
  ; [sparrow-deflate.adb:52:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Length_Base (symbol)
  %t17 = load i32, ptr %symbol_s12000, !range !7
  %t18 = zext i32 %t17 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr @sparrow__deflate__length_base, i64 %t18  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  %t21 = load i32, ptr %length_s11999, !range !8
  %t22 = icmp sle i32 %a.elt, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L12, label %L13  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L12:
  ; [sparrow-deflate.adb:53:16]
  ; ASSIGN indexed/slice :=
  %t26 = load i32, ptr %length_s11999, !range !8
  %t27 = zext i32 %t26 to i64
  %elt.offset = sub nsw i64 %t27, 3  ; index - A'FIRST
  %a.elt.addr.29 = getelementptr inbounds i32, ptr %result_s11998, i64 %elt.offset  ; &A (I)
  %t30 = load i32, ptr %symbol_s12000, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t30, ptr %a.elt.addr.29  ; assignment
  br label %L11
L13:
  br label %L11
  ; -- END IF
L11:
  br label %L9
L9:
  %Symbol.at.last = icmp eq i32 %t15, 28
  br i1 %Symbol.at.last, label %L10, label %L14  ; -> loop.exit / loop.inc
L14:
  %t32 = add nsw i32 %t15, 1
  store i32 %t32, ptr %symbol_s12000
  br label %L8
L10:
  br label %L5
L5:
  %Length.at.last = icmp eq i32 %t10, 258
  br i1 %Length.at.last, label %L6, label %L15  ; -> loop.exit / loop.inc
L15:
  %t34 = add nsw i32 %t10, 1
  store i32 %t34, ptr %length_s11999
  br label %L4
L6:
  ; [sparrow-deflate.adb:57:7]
  ; RETURN from Make_Length_Codes
  %t35 = call ptr @__ada_sec_stack_alloc(i64 1024)  ; the result, built where it is returned
  %t39 = sext i32 3 to i64
  %t40 = sext i32 258 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t47 = sext i32 3 to i64
  %t48 = sext i32 258 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = sext i32 3 to i64
  %t54 = sext i32 258 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = sext i32 3 to i64
  %t60 = sext i32 258 to i64
  %t61 = sub i64 %t60, %t59
  %t62 = add i64 %t61, 1
  %t63 = icmp sgt i64 %t59, %t60
  %t64 = select i1 %t63, i64 0, i64 %t62
  %t65 = icmp ne i64 %t58, 0
  %t66 = icmp ne i64 %t44, 0
  %t67 = or i1 %t65, %t66
  %t68 = icmp ne i64 %t52, %t64
  %t69 = and i1 %t68, %t67
  br i1 %t69, label %L16, label %L17, !prof !0
L16:
  br label %L18
L18:
  %t70 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t70)  ; length check failed
  unreachable
L17:
  call void @llvm.memcpy.p0.p0.i64(ptr %t35, ptr %result_s11998, i64 1024, i1 false)  ; constrained array return copy
  ret ptr %t35
}

  ; [sparrow-deflate.adb:60:4]
  ; CONST Length_Code : ptr
@sparrow__deflate__length_code = global [256 x i32] zeroinitializer, align 4

; ============================================================
; FUNCTION Symbol_Of_Distance
  ; [sparrow-deflate.adb:66:4]
; ============================================================
define i32 @sparrow__deflate__symbol_of_distance_s2598070833(i32 %p0) nounwind uwtable {
entry:
  %distance_s12004 = alloca i32
  %result_s12005 = alloca i32
  %symbol_s12006 = alloca i32  ; loop parameter
  store i32 %p0, ptr %distance_s12004
  ; [sparrow-deflate.adb:67:7]
  ; VAR Result : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %result_s12005
  ; [sparrow-deflate.adb:69:7]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 0, 29
  br i1 %Symbol.range.null, label %L24, label %L21, !prof !5  ; -> loop.exit / loop.init
L21:
  store i32 0, ptr %symbol_s12006
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L22
L22:
  %t10 = load i32, ptr %symbol_s12006
  ; [sparrow-deflate.adb:70:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Distance_Base (symbol)
  %t12 = load i32, ptr %symbol_s12006, !range !9
  %t13 = zext i32 %t12 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr @sparrow__deflate__distance_base, i64 %t13  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  %t16 = load i32, ptr %distance_s12004, !range !10
  %t17 = icmp sle i32 %a.elt, %t16
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L26, label %L27  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L26:
  ; [sparrow-deflate.adb:71:13]
  ; ASSIGN Result :=
  %t20 = load i32, ptr %symbol_s12006, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t20, ptr %result_s12005  ; assignment
  br label %L25
L27:
  br label %L25
  ; -- END IF
L25:
  br label %L23
L23:
  %Symbol.at.last = icmp eq i32 %t10, 29
  br i1 %Symbol.at.last, label %L24, label %L28  ; -> loop.exit / loop.inc
L28:
  %t23 = add nsw i32 %t10, 1
  store i32 %t23, ptr %symbol_s12006
  br label %L22
L24:
  ; [sparrow-deflate.adb:74:7]
  ; RETURN from Symbol_Of_Distance
  %t24 = load i32, ptr %result_s12005, !range !9
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t24
}


; ============================================================
; FUNCTION Make_Near
  ; [sparrow-deflate.adb:77:4]
; ============================================================
define ptr @sparrow__deflate__make_near_s2802214345() {
entry:
  %result_s12008 = alloca [256 x i32]
  %index_s12009 = alloca i32  ; loop parameter
  ; [sparrow-deflate.adb:78:7]
  ; VAR Result : ptr
  ; [sparrow-deflate.adb:80:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 0, 255
  br i1 %Index.range.null, label %L34, label %L31, !prof !5  ; -> loop.exit / loop.init
L31:
  store i32 0, ptr %index_s12009
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L32
L32:
  %t9 = load i32, ptr %index_s12009
  ; [sparrow-deflate.adb:81:10]
  ; ASSIGN indexed/slice :=
  %t11 = load i32, ptr %index_s12009
  %t12 = zext i32 %t11 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %result_s12008, i64 %t12  ; &A (I)
  ; apply Symbol_Of_Distance (function)
  %t14 = load i32, ptr %index_s12009
  %t15 = add i32 0, 1
  %t17 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t14, i32 %t15)
  %t18 = extractvalue {i32, i1} %t17, 0
  %t19 = extractvalue {i32, i1} %t17, 1
  br i1 %t19, label %L35, label %L36, !prof !0
L35:
  br label %L37
L37:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; arithmetic overflow
  unreachable
L36:
  %t23 = icmp sge i32 %t18, 1
  %t24 = icmp sle i32 %t18, 32768
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L39, label %L38, !prof !1
L38:
  br label %L37  ; bound check
L39:
  %t26 = call i32 @sparrow__deflate__symbol_of_distance_s2598070833(i32 %t18)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t26, ptr %a.elt.addr  ; assignment
  br label %L33
L33:
  %Index.at.last = icmp eq i32 %t9, 255
  br i1 %Index.at.last, label %L34, label %L40  ; -> loop.exit / loop.inc
L40:
  %t28 = add nsw i32 %t9, 1
  store i32 %t28, ptr %index_s12009
  br label %L32
L34:
  ; [sparrow-deflate.adb:83:7]
  ; RETURN from Make_Near
  %t29 = call ptr @__ada_sec_stack_alloc(i64 1024)  ; the result, built where it is returned
  %t33 = sext i32 0 to i64
  %t34 = sext i32 255 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t41 = sext i32 0 to i64
  %t42 = sext i32 255 to i64
  %t43 = sub i64 %t42, %t41
  %t44 = add i64 %t43, 1
  %t45 = icmp sgt i64 %t41, %t42
  %t46 = select i1 %t45, i64 0, i64 %t44
  %t47 = sext i32 0 to i64
  %t48 = sext i32 255 to i64
  %t49 = sub i64 %t48, %t47
  %t50 = add i64 %t49, 1
  %t51 = icmp sgt i64 %t47, %t48
  %t52 = select i1 %t51, i64 0, i64 %t50
  %t53 = sext i32 0 to i64
  %t54 = sext i32 255 to i64
  %t55 = sub i64 %t54, %t53
  %t56 = add i64 %t55, 1
  %t57 = icmp sgt i64 %t53, %t54
  %t58 = select i1 %t57, i64 0, i64 %t56
  %t59 = icmp ne i64 %t52, 0
  %t60 = icmp ne i64 %t38, 0
  %t61 = or i1 %t59, %t60
  %t62 = icmp ne i64 %t46, %t58
  %t63 = and i1 %t62, %t61
  br i1 %t63, label %L41, label %L42, !prof !0
L41:
  br label %L37  ; length check failed
L42:
  call void @llvm.memcpy.p0.p0.i64(ptr %t29, ptr %result_s12008, i64 1024, i1 false)  ; constrained array return copy
  ret ptr %t29
}


; ============================================================
; FUNCTION Make_Far
  ; [sparrow-deflate.adb:86:4]
; ============================================================
define ptr @sparrow__deflate__make_far_s2802214345() {
entry:
  %result_s12011 = alloca [256 x i32]
  %index_s12012 = alloca i32  ; loop parameter
  ; [sparrow-deflate.adb:87:7]
  ; VAR Result : ptr
  ; [sparrow-deflate.adb:89:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 0, 255
  br i1 %Index.range.null, label %L48, label %L45, !prof !5  ; -> loop.exit / loop.init
L45:
  store i32 0, ptr %index_s12012
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L46
L46:
  %t9 = load i32, ptr %index_s12012
  ; [sparrow-deflate.adb:90:10]
  ; ASSIGN indexed/slice :=
  %t11 = load i32, ptr %index_s12012
  %t12 = zext i32 %t11 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %result_s12011, i64 %t12  ; &A (I)
  ; apply Symbol_Of_Distance (function)
  %t14 = load i32, ptr %index_s12012
  %t15 = add i32 0, 128
  %t17 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t14, i32 %t15)
  %t18 = extractvalue {i32, i1} %t17, 0
  %t19 = extractvalue {i32, i1} %t17, 1
  br i1 %t19, label %L49, label %L50, !prof !0
L49:
  br label %L51
L51:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; arithmetic overflow
  unreachable
L50:
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t18, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L52, label %L53, !prof !0
L52:
  br label %L51  ; arithmetic overflow
L53:
  %t28 = icmp sge i32 %t24, 1
  %t29 = icmp sle i32 %t24, 32768
  %t30 = and i1 %t28, %t29
  br i1 %t30, label %L55, label %L54, !prof !1
L54:
  br label %L51  ; bound check
L55:
  %t31 = call i32 @sparrow__deflate__symbol_of_distance_s2598070833(i32 %t24)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t31, ptr %a.elt.addr  ; assignment
  br label %L47
L47:
  %Index.at.last = icmp eq i32 %t9, 255
  br i1 %Index.at.last, label %L48, label %L56  ; -> loop.exit / loop.inc
L56:
  %t33 = add nsw i32 %t9, 1
  store i32 %t33, ptr %index_s12012
  br label %L46
L48:
  ; [sparrow-deflate.adb:92:7]
  ; RETURN from Make_Far
  %t34 = call ptr @__ada_sec_stack_alloc(i64 1024)  ; the result, built where it is returned
  %t38 = sext i32 0 to i64
  %t39 = sext i32 255 to i64
  %t40 = sub i64 %t39, %t38
  %t41 = add i64 %t40, 1
  %t42 = icmp sgt i64 %t38, %t39
  %t43 = select i1 %t42, i64 0, i64 %t41
  %t46 = sext i32 0 to i64
  %t47 = sext i32 255 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = sext i32 0 to i64
  %t53 = sext i32 255 to i64
  %t54 = sub i64 %t53, %t52
  %t55 = add i64 %t54, 1
  %t56 = icmp sgt i64 %t52, %t53
  %t57 = select i1 %t56, i64 0, i64 %t55
  %t58 = sext i32 0 to i64
  %t59 = sext i32 255 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t64 = icmp ne i64 %t57, 0
  %t65 = icmp ne i64 %t43, 0
  %t66 = or i1 %t64, %t65
  %t67 = icmp ne i64 %t51, %t63
  %t68 = and i1 %t67, %t66
  br i1 %t68, label %L57, label %L58, !prof !0
L57:
  br label %L51  ; length check failed
L58:
  call void @llvm.memcpy.p0.p0.i64(ptr %t34, ptr %result_s12011, i64 1024, i1 false)  ; constrained array return copy
  ret ptr %t34
}

  ; [sparrow-deflate.adb:95:4]
  ; CONST Near_Code : ptr
@sparrow__deflate__near_code = global [256 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:96:4]
  ; CONST Far_Code : ptr
@sparrow__deflate__far_code = global [256 x i32] zeroinitializer, align 4

; ============================================================
; FUNCTION Distance_Code
  ; [sparrow-deflate.adb:98:4]
; ============================================================
define i32 @sparrow__deflate__distance_code_s2598070833(i32 %p0) inlinehint {
entry:
  %distance_s12016 = alloca i32
  store i32 %p0, ptr %distance_s12016
  ; [sparrow-deflate.adb:99:7]
  ; RETURN from Distance_Code
  ; [sparrow-deflate.adb:99:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %distance_s12016, !range !10
  %t6 = add i32 0, 256
  %t7 = icmp sle i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L62, label %L63  ; IF expression condition
L62:
  ; apply Near_Code (symbol)
  %t11 = load i32, ptr %distance_s12016, !range !10
  %t12 = add i32 0, 1
  %t14 = sub nsw i32 %t11, %t12  ; wrapping here is erroneous or impossible
  %index.below.first = icmp slt i32 %t14, 0
  %index.above.last = icmp sgt i32 %t14, 255
  %t17 = or i1 %index.below.first, %index.above.last
  br i1 %t17, label %L64, label %L65, !prof !0
L64:
  br label %L66
L66:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; index check failed
  unreachable
L65:
  %t19 = zext i32 %t14 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr @sparrow__deflate__near_code, i64 %t19  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  br label %L67
L67:
  br label %L61
L63:
  ; apply Far_Code (symbol)
  %t23 = load i32, ptr %distance_s12016, !range !10
  %t24 = add i32 0, 1
  %t26 = sub nsw i32 %t23, %t24  ; wrapping here is erroneous or impossible
  %t27 = add i32 0, 128
  %t28 = udiv i32 %t26, %t27
  %t29 = zext i32 %t28 to i64
  %a.elt.addr.30 = getelementptr inbounds i32, ptr @sparrow__deflate__far_code, i64 %t29  ; &A (I)
  %a.elt.31 = load i32, ptr %a.elt.addr.30  ; A (I)
  br label %L68
L68:
  br label %L61
L61:
  %t32 = phi i32 [ %a.elt, %L67 ], [ %a.elt.31, %L68 ]
  ret i32 %t32
}


; ============================================================
; FUNCTION Reversed
  ; [sparrow-deflate.adb:104:4]
; ============================================================
define i32 @sparrow__deflate__reversed_s3803206274(i32 %p0, i32 %p1) {
entry:
  %code_s12018 = alloca i32
  %width_s12019 = alloca i32
  %rest_s12020 = alloca i32
  %result_s12021 = alloca i32
  %bit_s12022 = alloca i32  ; loop parameter
  store i32 %p0, ptr %code_s12018
  store i32 %p1, ptr %width_s12019
  ; [sparrow-deflate.adb:105:7]
  ; VAR Rest : i32
  %t5 = load i32, ptr %code_s12018
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t5, ptr %rest_s12020
  ; [sparrow-deflate.adb:106:7]
  ; VAR Result : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t6, ptr %result_s12021
  ; [sparrow-deflate.adb:108:7]
  ; FOR Bit IN  ... LOOP
  ; -- storage for loop parameter Bit
  ; -- compute range bounds
  %t7 = add i32 0, 1
  %t8 = load i32, ptr %width_s12019, !range !11
  ; -- loop.entry: no iteration at all if the range is null
  %Bit.range.null = icmp sgt i32 %t7, %t8
  br i1 %Bit.range.null, label %L74, label %L71, !prof !5  ; -> loop.exit / loop.init
L71:
  store i32 %t7, ptr %bit_s12022
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L72
L72:
  %t11 = load i32, ptr %bit_s12022
  ; [sparrow-deflate.adb:109:10]
  ; ASSIGN Result :=
  ; apply Shift_Left (function)
  %t12 = load i32, ptr %result_s12021
  %t13 = add i32 0, 1
  %t16 = icmp sge i32 %t13, 0
  %t17 = icmp sle i32 %t13, 2147483647
  %t18 = and i1 %t16, %t17
  br i1 %t18, label %L76, label %L75, !prof !1
L75:
  br label %L77
L77:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; bound check
  unreachable
L76:
  %t20 = call i32 @interfaces__shift_left_s3803206274(i32 %t12, i32 %t13)
  %t21 = load i32, ptr %rest_s12020
  %t22 = add i32 0, 1
  %t23 = and i32 %t21, %t22
  %t24 = or i32 %t20, %t23
  store i32 %t24, ptr %result_s12021  ; assignment
  ; [sparrow-deflate.adb:110:10]
  ; ASSIGN Rest :=
  ; apply Shift_Right (function)
  %t26 = load i32, ptr %rest_s12020
  %t27 = add i32 0, 1
  %t30 = icmp sge i32 %t27, 0
  %t31 = icmp sle i32 %t27, 2147483647
  %t32 = and i1 %t30, %t31
  br i1 %t32, label %L79, label %L78, !prof !1
L78:
  br label %L77  ; bound check
L79:
  %t33 = call i32 @interfaces__shift_right_s3803206274(i32 %t26, i32 %t27)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t33, ptr %rest_s12020  ; assignment
  br label %L73
L73:
  %Bit.at.last = icmp eq i32 %t11, %t8
  br i1 %Bit.at.last, label %L74, label %L80  ; -> loop.exit / loop.inc
L80:
  %t36 = add nsw i32 %t11, 1
  store i32 %t36, ptr %bit_s12022
  br label %L72
L74:
  ; [sparrow-deflate.adb:112:7]
  ; RETURN from Reversed
  %t37 = load i32, ptr %result_s12021
  ; bound check omitted: the operands confine the value to Unsigned_32
  ret i32 %t37
}


; ============================================================
; PROCEDURE Make_Codes
  ; [sparrow-deflate.adb:117:4]
; ============================================================
define void @sparrow__deflate__make_codes_s2357489256({ptr, ptr} %p0, ptr nonnull noalias nocapture %p1) {
entry:
  %lengths_s12024 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %count_s12026 = alloca [16 x i32]
  %next_s12027 = alloca [16 x i32]
  %code_s12028 = alloca i32
  %t28 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %length__component_s12029 = alloca ptr  ; the component this iteration names
  %t105 = alloca i64  ; which component the iteration is at
  %bits_s12031 = alloca i32  ; loop parameter
  %symbol_s12032 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %lengths_s12024
  %codes_s12025 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-deflate.adb:119:7]
  ; VAR Count : ptr
  call void @llvm.memset.p0.i64(ptr %count_s12026, i8 0, i64 64, i1 false)  ; aggregate components 0 .. 15
  ; [sparrow-deflate.adb:120:7]
  ; VAR Next : ptr
  call void @llvm.memset.p0.i64(ptr %next_s12027, i8 0, i64 64, i1 false)  ; aggregate components 0 .. 15
  ; [sparrow-deflate.adb:121:7]
  ; VAR Code : i32
  %t9 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t9, ptr %code_s12028
  ; [sparrow-deflate.adb:123:7]
  ; ASSIGN Codes :=
  %t10 = load {ptr, ptr}, ptr %codes_s12025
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
  %t22 = mul i64 %t21, 4
  %t23 = icmp slt i64 %t22, 0
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = icmp ugt i64 %t24, 2147483647
  br i1 %t25, label %L83, label %L84, !prof !0
L83:
  br label %L85
L85:
  %t26 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t26)  ; aggregate size exceeds INTEGER range
  unreachable
L84:
  %t27 = call ptr @__ada_sec_stack_alloc(i64 %t24)  ; an actual too large to trust to the stack
  %t29 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t29, label %L89, label %L86, !prof !5  ; -> loop.exit / loop.init
L86:
  store i32 %a1.first, ptr %t28
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L87
L87:
  %t31 = load i32, ptr %t28
  %t32 = sub i32 %t31, %a1.first
  %t33 = add i32 0, 0
  %t34 = getelementptr i32, ptr %t27, i32 %t32
  store i32 %t33, ptr %t34
  br label %L88
L88:
  %t35 = icmp eq i32 %t31, %a1.last
  br i1 %t35, label %L89, label %L90  ; -> loop.exit / loop.inc
L90:
  %t36 = add nsw i32 %t31, 1
  store i32 %t36, ptr %t28
  br label %L87
L89:
  %a1.first.addr.38 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.38
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.39
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t27, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.43 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.44 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.45 = load i32, ptr %a1.first.addr.44
  %a1.last.addr.46 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.47 = load i32, ptr %a1.last.addr.46
  %t48 = sext i32 %a1.first.45 to i64
  %t49 = sext i32 %a1.last.47 to i64
  %t50 = sub i64 %t49, %t48
  %t51 = add i64 %t50, 1
  %t52 = icmp sgt i64 %t48, %t49
  %t53 = select i1 %t52, i64 0, i64 %t51
  %t54 = icmp slt i64 %t53, 0
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = mul i64 %t55, 4  ; * element size
  %a.bounds.57 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t62 = sext i32 %a1.first.59 to i64
  %t63 = sext i32 %a1.last.61 to i64
  %t64 = sub i64 %t63, %t62
  %t65 = add i64 %t64, 1
  %t66 = icmp sgt i64 %t62, %t63
  %t67 = select i1 %t66, i64 0, i64 %t65
  %a1.first.addr.68 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.69 = load i32, ptr %a1.first.addr.68
  %a1.last.addr.70 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.71 = load i32, ptr %a1.last.addr.70
  %t72 = sext i32 %a1.first.69 to i64
  %t73 = sext i32 %a1.last.71 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %a1.first.addr.78 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.79 = load i32, ptr %a1.first.addr.78
  %a1.last.addr.80 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.81 = load i32, ptr %a1.last.addr.80
  %t82 = sext i32 %a1.first.79 to i64
  %t83 = sext i32 %a1.last.81 to i64
  %t84 = sub i64 %t83, %t82
  %t85 = add i64 %t84, 1
  %t86 = icmp sgt i64 %t82, %t83
  %t87 = select i1 %t86, i64 0, i64 %t85
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.43, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.43, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t92 = sext i32 %a1.first.89 to i64
  %t93 = sext i32 %a1.last.91 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = icmp ne i64 %t77, 0
  %t99 = icmp ne i64 %t97, 0
  %t100 = or i1 %t98, %t99
  %t101 = icmp ne i64 %t67, %t87
  %t102 = and i1 %t101, %t100
  br i1 %t102, label %L91, label %L92, !prof !0
L91:
  br label %L93
L93:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t103)  ; length check failed
  unreachable
L92:
  %a.data.104 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.104, i64 %t56, i1 false)
  ; [sparrow-deflate.adb:124:7]
  ; FOR Length OF  ... LOOP
  ; -- where the component Length names lives
  ; -- the array, evaluated once
  %t106 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.107 = extractvalue {ptr, ptr} %t106, 0
  %a.bounds.108 = extractvalue {ptr, ptr} %t106, 1
  %a1.first.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 0
  %a1.first.110 = load i32, ptr %a1.first.addr.109
  %a1.last.addr.111 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.112 = load i32, ptr %a1.last.addr.111
  %t113 = sext i32 %a1.first.110 to i64
  %t114 = sext i32 %a1.last.112 to i64
  %t115 = sub i64 %t114, %t113
  %t116 = add i64 %t115, 1
  %t117 = icmp sgt i64 %t113, %t114
  %t118 = select i1 %t117, i64 0, i64 %t116
  %Length.last = sub i64 %t118, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Length.none = icmp sle i64 %t118, 0
  br i1 %Length.none, label %L97, label %L94, !prof !5  ; -> loop.exit / loop.init
L94:
  store i64 0, ptr %t105
  %iteration.mark.122 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L95
L95:
  %t123 = load i64, ptr %t105
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data.107, i64 %t123  ; &A (I)
  store ptr %a.elt.addr, ptr %length__component_s12029  ; the component this iteration names
  ; [sparrow-deflate.adb:125:10]
  ; ASSIGN indexed/slice :=
  %t127 = load ptr, ptr %length__component_s12029  ; renamed address
  %t126 = load i32, ptr %t127
  %t128 = zext i32 %t126 to i64
  %a.elt.addr.129 = getelementptr inbounds i32, ptr %count_s12026, i64 %t128  ; &A (I)
  ; apply Count (symbol)
  %t132 = load ptr, ptr %length__component_s12029  ; renamed address
  %t131 = load i32, ptr %t132
  %t133 = zext i32 %t131 to i64
  %a.elt.addr.134 = getelementptr inbounds i32, ptr %count_s12026, i64 %t133  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.134  ; A (I)
  %t136 = add i32 0, 1
  %t138 = add i32 %a.elt, %t136
  store i32 %t138, ptr %a.elt.addr.129  ; assignment
  br label %L96
L96:
  %t139 = icmp eq i64 %t123, %Length.last
  br i1 %t139, label %L97, label %L98  ; -> loop.exit / loop.inc
L98:
  %t140 = add nsw i64 %t123, 1
  store i64 %t140, ptr %t105
  br label %L95
L97:
  ; [sparrow-deflate.adb:127:7]
  ; ASSIGN indexed/slice :=
  %t142 = add i32 0, 0
  %t143 = zext i32 %t142 to i64
  %a.elt.addr.144 = getelementptr inbounds i32, ptr %count_s12026, i64 %t143  ; &A (I)
  %t145 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t145, ptr %a.elt.addr.144  ; assignment
  ; [sparrow-deflate.adb:128:7]
  ; FOR Bits IN  ... LOOP
  ; -- storage for loop parameter Bits
  ; -- compute range bounds
  %t146 = add i32 0, 1
  %t147 = add i32 0, 15  ; Last'LAST
  ; -- loop.entry: no iteration at all if the range is null
  %Bits.range.null = icmp sgt i32 %t146, %t147
  br i1 %Bits.range.null, label %L102, label %L99, !prof !5  ; -> loop.exit / loop.init
L99:
  store i32 %t146, ptr %bits_s12031
  %iteration.mark.149 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L100
L100:
  %t150 = load i32, ptr %bits_s12031
  ; [sparrow-deflate.adb:129:10]
  ; ASSIGN Code :=
  ; apply Shift_Left (function)
  %t151 = load i32, ptr %code_s12028
  ; apply Count (symbol)
  %t153 = load i32, ptr %bits_s12031, !range !12
  %t154 = add i32 0, 1
  %t156 = sub nsw i32 %t153, %t154  ; wrapping here is erroneous or impossible
  %t157 = zext i32 %t156 to i64
  %a.elt.addr.158 = getelementptr inbounds i32, ptr %count_s12026, i64 %t157  ; &A (I)
  %a.elt.159 = load i32, ptr %a.elt.addr.158  ; A (I)
  %t161 = add i32 %t151, %a.elt.159
  %t162 = add i32 0, 1
  %t165 = icmp sge i32 %t162, 0
  %t166 = icmp sle i32 %t162, 2147483647
  %t167 = and i1 %t165, %t166
  br i1 %t167, label %L104, label %L103, !prof !1
L103:
  br label %L93  ; bound check
L104:
  %t168 = call i32 @interfaces__shift_left_s3803206274(i32 %t161, i32 %t162)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t168, ptr %code_s12028  ; assignment
  ; [sparrow-deflate.adb:130:10]
  ; ASSIGN indexed/slice :=
  %t171 = load i32, ptr %bits_s12031, !range !12
  %t172 = zext i32 %t171 to i64
  %a.elt.addr.173 = getelementptr inbounds i32, ptr %next_s12027, i64 %t172  ; &A (I)
  %t174 = load i32, ptr %code_s12028
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t174, ptr %a.elt.addr.173  ; assignment
  br label %L101
L101:
  %Bits.at.last = icmp eq i32 %t150, %t147
  br i1 %Bits.at.last, label %L102, label %L105  ; -> loop.exit / loop.inc
L105:
  %t176 = add nsw i32 %t150, 1
  store i32 %t176, ptr %bits_s12031
  br label %L100
L102:
  ; [sparrow-deflate.adb:132:7]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  %t177 = load {ptr, ptr}, ptr %lengths_s12024
  %a.bounds.178 = extractvalue {ptr, ptr} %t177, 1
  %a1.first.addr.179 = getelementptr inbounds i32, ptr %a.bounds.178, i32 0
  %a1.first.180 = load i32, ptr %a1.first.addr.179
  %a1.last.addr.181 = getelementptr inbounds i32, ptr %a.bounds.178, i32 1
  %a1.last.182 = load i32, ptr %a1.last.addr.181
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 %a1.first.180, %a1.last.182
  br i1 %Symbol.range.null, label %L109, label %L106, !prof !5  ; -> loop.exit / loop.init
L106:
  store i32 %a1.first.180, ptr %symbol_s12032
  %iteration.mark.184 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L107
L107:
  %t185 = load i32, ptr %symbol_s12032
  ; [sparrow-deflate.adb:133:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Lengths (symbol)
  %t186 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = load i32, ptr %symbol_s12032, !range !13
  %t194 = sext i32 %t193 to i64
  %t195 = sext i32 %a1.first.190 to i64
  %elt.offset = sub nsw i64 %t194, %t195  ; index - A'FIRST
  %a.elt.addr.197 = getelementptr inbounds i32, ptr %a.data.187, i64 %elt.offset  ; &A (I)
  %a.elt.198 = load i32, ptr %a.elt.addr.197  ; A (I)
  %t199 = add i32 0, 0
  %t200 = icmp sgt i32 %a.elt.198, %t199
  %t201 = zext i1 %t200 to i8
  %t202 = icmp ne i8 %t201, 0
  br i1 %t202, label %L111, label %L112  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L111:
  ; [sparrow-deflate.adb:134:13]
  ; ASSIGN indexed/slice :=
  %t203 = load {ptr, ptr}, ptr %codes_s12025
  %a.data.204 = extractvalue {ptr, ptr} %t203, 0
  %a.bounds.205 = extractvalue {ptr, ptr} %t203, 1
  %a1.first.addr.206 = getelementptr inbounds i32, ptr %a.bounds.205, i32 0
  %a1.first.207 = load i32, ptr %a1.first.addr.206
  %a1.last.addr.208 = getelementptr inbounds i32, ptr %a.bounds.205, i32 1
  %a1.last.209 = load i32, ptr %a1.last.addr.208
  %t210 = load i32, ptr %symbol_s12032, !range !13
  %a.last = sext i32 %t210 to i64
  %t212 = sext i32 %a1.first.207 to i64
  %t213 = sext i32 %a1.last.209 to i64
  %index.offset = sub i64 %a.last, %t212  ; index - first
  %t215 = sub i64 %t213, %t212
  %t216 = add i64 %t215, 1
  %t217 = icmp slt i64 %t216, 1
  %index.room = select i1 %t217, i64 0, i64 %t216  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L113, label %L114, !prof !0
L113:
  br label %L93  ; index check failed
L114:
  %t220 = sext i32 %t210 to i64
  %t221 = sext i32 %a1.first.207 to i64
  %elt.offset.222 = sub nsw i64 %t220, %t221  ; index - A'FIRST
  %a.elt.addr.223 = getelementptr inbounds i32, ptr %a.data.204, i64 %elt.offset.222  ; &A (I)
  ; apply Reversed (function)
  ; apply Next (symbol)
  ; apply Lengths (symbol)
  %t225 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.226 = extractvalue {ptr, ptr} %t225, 0
  %a.bounds.227 = extractvalue {ptr, ptr} %t225, 1
  %a1.first.addr.228 = getelementptr inbounds i32, ptr %a.bounds.227, i32 0
  %a1.first.229 = load i32, ptr %a1.first.addr.228
  %a1.last.addr.230 = getelementptr inbounds i32, ptr %a.bounds.227, i32 1
  %a1.last.231 = load i32, ptr %a1.last.addr.230
  %t232 = load i32, ptr %symbol_s12032, !range !13
  %t233 = sext i32 %t232 to i64
  %t234 = sext i32 %a1.first.229 to i64
  %elt.offset.235 = sub nsw i64 %t233, %t234  ; index - A'FIRST
  %a.elt.addr.236 = getelementptr inbounds i32, ptr %a.data.226, i64 %elt.offset.235  ; &A (I)
  %a.elt.237 = load i32, ptr %a.elt.addr.236  ; A (I)
  %t238 = zext i32 %a.elt.237 to i64
  %a.elt.addr.239 = getelementptr inbounds i32, ptr %next_s12027, i64 %t238  ; &A (I)
  %a.elt.240 = load i32, ptr %a.elt.addr.239  ; A (I)
  ; apply Lengths (symbol)
  %t241 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.242 = extractvalue {ptr, ptr} %t241, 0
  %a.bounds.243 = extractvalue {ptr, ptr} %t241, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %t248 = load i32, ptr %symbol_s12032, !range !13
  %t249 = sext i32 %t248 to i64
  %t250 = sext i32 %a1.first.245 to i64
  %elt.offset.251 = sub nsw i64 %t249, %t250  ; index - A'FIRST
  %a.elt.addr.252 = getelementptr inbounds i32, ptr %a.data.242, i64 %elt.offset.251  ; &A (I)
  %a.elt.253 = load i32, ptr %a.elt.addr.252  ; A (I)
  %t254 = call i32 @sparrow__deflate__reversed_s3803206274(i32 %a.elt.240, i32 %a.elt.253)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t254, ptr %a.elt.addr.223  ; assignment
  ; [sparrow-deflate.adb:135:13]
  ; ASSIGN indexed/slice :=
  ; apply Lengths (symbol)
  %t256 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.257 = extractvalue {ptr, ptr} %t256, 0
  %a.bounds.258 = extractvalue {ptr, ptr} %t256, 1
  %a1.first.addr.259 = getelementptr inbounds i32, ptr %a.bounds.258, i32 0
  %a1.first.260 = load i32, ptr %a1.first.addr.259
  %a1.last.addr.261 = getelementptr inbounds i32, ptr %a.bounds.258, i32 1
  %a1.last.262 = load i32, ptr %a1.last.addr.261
  %t263 = load i32, ptr %symbol_s12032, !range !13
  %t264 = sext i32 %t263 to i64
  %t265 = sext i32 %a1.first.260 to i64
  %elt.offset.266 = sub nsw i64 %t264, %t265  ; index - A'FIRST
  %a.elt.addr.267 = getelementptr inbounds i32, ptr %a.data.257, i64 %elt.offset.266  ; &A (I)
  %a.elt.268 = load i32, ptr %a.elt.addr.267  ; A (I)
  %t269 = zext i32 %a.elt.268 to i64
  %a.elt.addr.270 = getelementptr inbounds i32, ptr %next_s12027, i64 %t269  ; &A (I)
  ; apply Next (symbol)
  ; apply Lengths (symbol)
  %t272 = load {ptr, ptr}, ptr %lengths_s12024
  %a.data.273 = extractvalue {ptr, ptr} %t272, 0
  %a.bounds.274 = extractvalue {ptr, ptr} %t272, 1
  %a1.first.addr.275 = getelementptr inbounds i32, ptr %a.bounds.274, i32 0
  %a1.first.276 = load i32, ptr %a1.first.addr.275
  %a1.last.addr.277 = getelementptr inbounds i32, ptr %a.bounds.274, i32 1
  %a1.last.278 = load i32, ptr %a1.last.addr.277
  %t279 = load i32, ptr %symbol_s12032, !range !13
  %t280 = sext i32 %t279 to i64
  %t281 = sext i32 %a1.first.276 to i64
  %elt.offset.282 = sub nsw i64 %t280, %t281  ; index - A'FIRST
  %a.elt.addr.283 = getelementptr inbounds i32, ptr %a.data.273, i64 %elt.offset.282  ; &A (I)
  %a.elt.284 = load i32, ptr %a.elt.addr.283  ; A (I)
  %t285 = zext i32 %a.elt.284 to i64
  %a.elt.addr.286 = getelementptr inbounds i32, ptr %next_s12027, i64 %t285  ; &A (I)
  %a.elt.287 = load i32, ptr %a.elt.addr.286  ; A (I)
  %t288 = add i32 0, 1
  %t290 = add i32 %a.elt.287, %t288
  store i32 %t290, ptr %a.elt.addr.270  ; assignment
  br label %L110
L112:
  br label %L110
  ; -- END IF
L110:
  br label %L108
L108:
  %Symbol.at.last = icmp eq i32 %t185, %a1.last.182
  br i1 %Symbol.at.last, label %L109, label %L115  ; -> loop.exit / loop.inc
L115:
  %t292 = add nsw i32 %t185, 1
  store i32 %t292, ptr %symbol_s12032
  br label %L107
L109:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}

  ; [sparrow-deflate.adb:140:4]
  ; CONST Max_Alphabet : i32

; ============================================================
; PROCEDURE Build_Lengths
  ; [sparrow-deflate.adb:145:4]
; ============================================================
define void @sparrow__deflate__build_lengths_s3000954169({ptr, ptr} %p0, i32 %p1, ptr nonnull noalias nocapture %p2) {
entry:
  %frequency_s12035 = alloca {ptr, ptr}
  %limit_s12036 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %weights_s12039 = alloca [640 x i64]
  %parent_s12040 = alloca [640 x i32]
  %depth_s12041 = alloca [640 x i32]
  %sorted_s12042 = alloca [320 x i32]
  %used_s12043 = alloca i32
  %counts_s12044 = alloca [16 x i32]
  %wanted_s12045 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %extra_s12046 = alloca i32
  %t58 = alloca i32
  %a.bounds.slot.73 = alloca [2 x i32]  ; bounds for 1 dims
  %symbol_s12047 = alloca i32  ; loop parameter
  %symbol_s12048 = alloca i32  ; loop parameter
  %symbol_s12049 = alloca i32  ; loop parameter
  %place_s12050 = alloca i32
  %leaf_s12051 = alloca i32  ; loop parameter
  %leaf_s12052 = alloca i32
  %inner_s12053 = alloca i32
  %made_s12054 = alloca i32  ; loop parameter
  %pick_s12055 = alloca i32  ; loop parameter
  %child_s12056 = alloca i32
  %item_s12057 = alloca i32  ; loop parameter
  %leaf_s12058 = alloca i32  ; loop parameter
  %total_s12059 = alloca i64
  %length_s12060 = alloca i32  ; loop parameter
  %round_s12061 = alloca i32  ; loop parameter
  %length_s12062 = alloca i32  ; loop parameter
  %next_s12063 = alloca i32
  %length_s12064 = alloca i32  ; loop parameter
  %times_s12065 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %frequency_s12035
  store i32 %p1, ptr %limit_s12036
  %lengths_s12037 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-deflate.adb:148:7]
  ; VAR Weights : ptr
  call void @llvm.memset.p0.i64(ptr %weights_s12039, i8 0, i64 5120, i1 false)  ; aggregate components 0 .. 639
  ; [sparrow-deflate.adb:149:7]
  ; VAR Parent : ptr
  call void @llvm.memcpy.p0.p0.i64(ptr %parent_s12040, ptr @__agg1, i64 2560, i1 false)  ; the aggregate's components, as a constant
  ; [sparrow-deflate.adb:150:7]
  ; VAR Depth : ptr
  call void @llvm.memset.p0.i64(ptr %depth_s12041, i8 0, i64 2560, i1 false)  ; aggregate components 0 .. 639
  ; [sparrow-deflate.adb:151:7]
  ; VAR Sorted : ptr
  call void @llvm.memset.p0.i64(ptr %sorted_s12042, i8 0, i64 1280, i1 false)  ; aggregate components 0 .. 319
  ; [sparrow-deflate.adb:152:7]
  ; VAR Used : i32
  %t11 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t11, ptr %used_s12043
  ; [sparrow-deflate.adb:153:7]
  ; VAR Counts : ptr
  call void @llvm.memset.p0.i64(ptr %counts_s12044, i8 0, i64 64, i1 false)  ; aggregate components 0 .. 15
  ; [sparrow-deflate.adb:154:7]
  ; VAR Wanted : {ptr, ptr}
  %t13 = load {ptr, ptr}, ptr %frequency_s12035
  %a.data = extractvalue {ptr, ptr} %t13, 0
  %a.bounds = extractvalue {ptr, ptr} %t13, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t20 = sext i32 %a1.first to i64
  %t21 = sext i32 %a1.last to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = mul i64 %t25, 4  ; * element size
  %t27 = mul i64 %t25, 4  ; * element size
  %stack.now.28 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.29 = ptrtoint ptr %stack.now.28 to i64
  %frame.reaches = sub i64 %stack.now.addr.29, %t27  ; where this frame reaches
  %stack.floor.31 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.32 = icmp ugt i64 %frame.reaches, %stack.floor.31
  br i1 %stack.fits.32, label %L119, label %L118, !prof !1  ; stack extent probe
L118:
  call void @__ada_stack_check(i64 %t27)  ; storage exhaustion check
  br label %L119
L119:
  %t33 = alloca i8, i64 %t27, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t33)
  call void @llvm.memcpy.p0.p0.i64(ptr %t33, ptr %a.data, i64 %t26, i1 false)
  %a1.first.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.35
  %a1.last.addr.36 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.36
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t33, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %wanted_s12045
  ; [sparrow-deflate.adb:155:7]
  ; VAR Extra : i32
  %t39 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t39, ptr %extra_s12046
  ; [sparrow-deflate.adb:157:7]
  ; ASSIGN Lengths :=
  %t40 = load {ptr, ptr}, ptr %lengths_s12037
  %a.bounds.41 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds.41, i32 0
  %a1.first.43 = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds.41, i32 1
  %a1.last.45 = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first.43 to i64
  %t47 = sext i32 %a1.last.45 to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = mul i64 %t51, 4
  %t53 = icmp slt i64 %t52, 0
  %t54 = select i1 %t53, i64 0, i64 %t52
  %t55 = icmp ugt i64 %t54, 2147483647
  br i1 %t55, label %L120, label %L121, !prof !0
L120:
  br label %L122
L122:
  %t56 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t56)  ; aggregate size exceeds INTEGER range
  unreachable
L121:
  %t57 = call ptr @__ada_sec_stack_alloc(i64 %t54)  ; an actual too large to trust to the stack
  %t59 = icmp sgt i32 %a1.first.43, %a1.last.45
  br i1 %t59, label %L126, label %L123, !prof !5  ; -> loop.exit / loop.init
L123:
  store i32 %a1.first.43, ptr %t58
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L124
L124:
  %t61 = load i32, ptr %t58
  %t62 = sub i32 %t61, %a1.first.43
  %t63 = add i32 0, 0
  %t66 = icmp sge i32 %t63, 0
  %t67 = icmp sle i32 %t63, 15
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L128, label %L127, !prof !1
L127:
  br label %L129
L129:
  %t69 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t69)  ; bound check
  unreachable
L128:
  %t70 = getelementptr i32, ptr %t57, i32 %t62
  store i32 %t63, ptr %t70
  br label %L125
L125:
  %t71 = icmp eq i32 %t61, %a1.last.45
  br i1 %t71, label %L126, label %L130  ; -> loop.exit / loop.inc
L130:
  %t72 = add nsw i32 %t61, 1
  store i32 %t72, ptr %t58
  br label %L124
L126:
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.slot.73, i32 0
  store i32 %a1.first.43, ptr %a1.first.addr.74
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.slot.73, i32 1
  store i32 %a1.last.45, ptr %a1.last.addr.75
  %fat.data.76 = insertvalue {ptr, ptr} undef, ptr %t57, 0
  %fat.77 = insertvalue {ptr, ptr} %fat.data.76, ptr %a.bounds.slot.73, 1
  %a.data.78 = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.79 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.80 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.81 = load i32, ptr %a1.first.addr.80
  %a1.last.addr.82 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.83 = load i32, ptr %a1.last.addr.82
  %t84 = sext i32 %a1.first.81 to i64
  %t85 = sext i32 %a1.last.83 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t90 = icmp slt i64 %t89, 0
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = mul i64 %t91, 4  ; * element size
  %a.bounds.93 = extractvalue {ptr, ptr} %fat.77, 1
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
  %a1.first.addr.104 = getelementptr inbounds i32, ptr %a.bounds.93, i32 0
  %a1.first.105 = load i32, ptr %a1.first.addr.104
  %a1.last.addr.106 = getelementptr inbounds i32, ptr %a.bounds.93, i32 1
  %a1.last.107 = load i32, ptr %a1.last.addr.106
  %t108 = sext i32 %a1.first.105 to i64
  %t109 = sext i32 %a1.last.107 to i64
  %t110 = sub i64 %t109, %t108
  %t111 = add i64 %t110, 1
  %t112 = icmp sgt i64 %t108, %t109
  %t113 = select i1 %t112, i64 0, i64 %t111
  %a1.first.addr.114 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.115 = load i32, ptr %a1.first.addr.114
  %a1.last.addr.116 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.117 = load i32, ptr %a1.last.addr.116
  %t118 = sext i32 %a1.first.115 to i64
  %t119 = sext i32 %a1.last.117 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.79, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.79, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %t128 = sext i32 %a1.first.125 to i64
  %t129 = sext i32 %a1.last.127 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %t134 = icmp ne i64 %t113, 0
  %t135 = icmp ne i64 %t133, 0
  %t136 = or i1 %t134, %t135
  %t137 = icmp ne i64 %t103, %t123
  %t138 = and i1 %t137, %t136
  br i1 %t138, label %L131, label %L132, !prof !0
L131:
  br label %L129  ; length check failed
L132:
  %a.data.139 = extractvalue {ptr, ptr} %fat.77, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data.78, ptr %a.data.139, i64 %t92, i1 false)
  ; [sparrow-deflate.adb:158:7]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  %t140 = load {ptr, ptr}, ptr %wanted_s12045
  %a.bounds.141 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 0
  %a1.first.143 = load i32, ptr %a1.first.addr.142
  %a1.last.addr.144 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.145 = load i32, ptr %a1.last.addr.144
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 %a1.first.143, %a1.last.145
  br i1 %Symbol.range.null, label %L136, label %L133, !prof !5  ; -> loop.exit / loop.init
L133:
  store i32 %a1.first.143, ptr %symbol_s12047
  %iteration.mark.147 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L134
L134:
  %t148 = load i32, ptr %symbol_s12047
  ; [sparrow-deflate.adb:159:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Wanted (symbol)
  %t149 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.150 = extractvalue {ptr, ptr} %t149, 0
  %a.bounds.151 = extractvalue {ptr, ptr} %t149, 1
  %a1.first.addr.152 = getelementptr inbounds i32, ptr %a.bounds.151, i32 0
  %a1.first.153 = load i32, ptr %a1.first.addr.152
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.151, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = load i32, ptr %symbol_s12047, !range !13
  %t157 = sext i32 %t156 to i64
  %t158 = sext i32 %a1.first.153 to i64
  %elt.offset = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %a.data.150, i64 %elt.offset  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  %t162 = add i32 0, 0
  %t163 = icmp ugt i32 %a.elt, %t162
  %t164 = zext i1 %t163 to i8
  %t165 = icmp ne i8 %t164, 0
  br i1 %t165, label %L138, label %L139  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L138:
  ; [sparrow-deflate.adb:160:13]
  ; ASSIGN Extra :=
  %t166 = load i32, ptr %extra_s12046, !range !13
  ; [sparrow-deflate.adb:160:31]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t167 = load i32, ptr %extra_s12046, !range !13
  %t168 = add i32 0, 2
  %t169 = icmp slt i32 %t167, %t168
  %t170 = zext i1 %t169 to i8
  %t171 = icmp ne i8 %t170, 0
  br i1 %t171, label %L141, label %L142  ; IF expression condition
L141:
  %t172 = add i32 0, 1
  br label %L143
L143:
  br label %L140
L142:
  %t173 = add i32 0, 0
  br label %L144
L144:
  br label %L140
L140:
  %t174 = phi i32 [ %t172, %L143 ], [ %t173, %L144 ]
  %t176 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t166, i32 %t174)
  %t177 = extractvalue {i32, i1} %t176, 0
  %t178 = extractvalue {i32, i1} %t176, 1
  br i1 %t178, label %L145, label %L146, !prof !0
L145:
  br label %L129  ; arithmetic overflow
L146:
  %t182 = icmp sge i32 %t177, 0
  %t183 = icmp sle i32 %t177, 2147483647
  %t184 = and i1 %t182, %t183
  br i1 %t184, label %L148, label %L147, !prof !1
L147:
  br label %L129  ; bound check
L148:
  store i32 %t177, ptr %extra_s12046  ; assignment
  br label %L137
L139:
  br label %L137
  ; -- END IF
L137:
  br label %L135
L135:
  %Symbol.at.last = icmp eq i32 %t148, %a1.last.145
  br i1 %Symbol.at.last, label %L136, label %L149  ; -> loop.exit / loop.inc
L149:
  %t186 = add nsw i32 %t148, 1
  store i32 %t186, ptr %symbol_s12047
  br label %L134
L136:
  ; [sparrow-deflate.adb:163:7]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  %t187 = load {ptr, ptr}, ptr %wanted_s12045
  %a.bounds.188 = extractvalue {ptr, ptr} %t187, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null.193 = icmp sgt i32 %a1.first.190, %a1.last.192
  br i1 %Symbol.range.null.193, label %L153, label %L150, !prof !5  ; -> loop.exit / loop.init
L150:
  store i32 %a1.first.190, ptr %symbol_s12048
  %iteration.mark.194 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L151
L151:
  %t195 = load i32, ptr %symbol_s12048
  ; [sparrow-deflate.adb:164:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t196 = load i32, ptr %extra_s12046, !range !13
  %t197 = add i32 0, 2
  %t198 = icmp sge i32 %t196, %t197
  %t199 = zext i1 %t198 to i8
  %t200 = icmp ne i8 %t199, 0
  br i1 %t200, label %L153, label %L154
L154:
  ; [sparrow-deflate.adb:165:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Wanted (symbol)
  %t201 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.202 = extractvalue {ptr, ptr} %t201, 0
  %a.bounds.203 = extractvalue {ptr, ptr} %t201, 1
  %a1.first.addr.204 = getelementptr inbounds i32, ptr %a.bounds.203, i32 0
  %a1.first.205 = load i32, ptr %a1.first.addr.204
  %a1.last.addr.206 = getelementptr inbounds i32, ptr %a.bounds.203, i32 1
  %a1.last.207 = load i32, ptr %a1.last.addr.206
  %t208 = load i32, ptr %symbol_s12048, !range !13
  %t209 = sext i32 %t208 to i64
  %t210 = sext i32 %a1.first.205 to i64
  %elt.offset.211 = sub nsw i64 %t209, %t210  ; index - A'FIRST
  %a.elt.addr.212 = getelementptr inbounds i32, ptr %a.data.202, i64 %elt.offset.211  ; &A (I)
  %a.elt.213 = load i32, ptr %a.elt.addr.212  ; A (I)
  %t214 = add i32 0, 0
  %t215 = icmp eq i32 %a.elt.213, %t214
  %t216 = zext i1 %t215 to i8
  %t217 = icmp ne i8 %t216, 0
  br i1 %t217, label %L156, label %L157  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L156:
  ; [sparrow-deflate.adb:166:13]
  ; ASSIGN indexed/slice :=
  %t218 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.219 = extractvalue {ptr, ptr} %t218, 0
  %a.bounds.220 = extractvalue {ptr, ptr} %t218, 1
  %a1.first.addr.221 = getelementptr inbounds i32, ptr %a.bounds.220, i32 0
  %a1.first.222 = load i32, ptr %a1.first.addr.221
  %a1.last.addr.223 = getelementptr inbounds i32, ptr %a.bounds.220, i32 1
  %a1.last.224 = load i32, ptr %a1.last.addr.223
  %t225 = load i32, ptr %symbol_s12048, !range !13
  %t226 = sext i32 %t225 to i64
  %t227 = sext i32 %a1.first.222 to i64
  %elt.offset.228 = sub nsw i64 %t226, %t227  ; index - A'FIRST
  %a.elt.addr.229 = getelementptr inbounds i32, ptr %a.data.219, i64 %elt.offset.228  ; &A (I)
  %t230 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t230, ptr %a.elt.addr.229  ; assignment
  ; [sparrow-deflate.adb:167:13]
  ; ASSIGN Extra :=
  %t231 = load i32, ptr %extra_s12046, !range !13
  %t232 = add i32 0, 1
  %t234 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t231, i32 %t232)
  %t235 = extractvalue {i32, i1} %t234, 0
  %t236 = extractvalue {i32, i1} %t234, 1
  br i1 %t236, label %L158, label %L159, !prof !0
L158:
  br label %L129  ; arithmetic overflow
L159:
  %t240 = icmp sge i32 %t235, 0
  %t241 = icmp sle i32 %t235, 2147483647
  %t242 = and i1 %t240, %t241
  br i1 %t242, label %L161, label %L160, !prof !1
L160:
  br label %L129  ; bound check
L161:
  store i32 %t235, ptr %extra_s12046  ; assignment
  br label %L155
L157:
  br label %L155
  ; -- END IF
L155:
  br label %L152
L152:
  %Symbol.at.last.243 = icmp eq i32 %t195, %a1.last.192
  br i1 %Symbol.at.last.243, label %L153, label %L162  ; -> loop.exit / loop.inc
L162:
  %t244 = add nsw i32 %t195, 1
  store i32 %t244, ptr %symbol_s12048
  br label %L151
L153:
  ; [sparrow-deflate.adb:172:7]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  %t245 = load {ptr, ptr}, ptr %wanted_s12045
  %a.bounds.246 = extractvalue {ptr, ptr} %t245, 1
  %a1.first.addr.247 = getelementptr inbounds i32, ptr %a.bounds.246, i32 0
  %a1.first.248 = load i32, ptr %a1.first.addr.247
  %a1.last.addr.249 = getelementptr inbounds i32, ptr %a.bounds.246, i32 1
  %a1.last.250 = load i32, ptr %a1.last.addr.249
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null.251 = icmp sgt i32 %a1.first.248, %a1.last.250
  br i1 %Symbol.range.null.251, label %L166, label %L163, !prof !5  ; -> loop.exit / loop.init
L163:
  store i32 %a1.first.248, ptr %symbol_s12049
  %iteration.mark.252 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L164
L164:
  %t253 = load i32, ptr %symbol_s12049
  ; [sparrow-deflate.adb:173:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Wanted (symbol)
  %t254 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.255 = extractvalue {ptr, ptr} %t254, 0
  %a.bounds.256 = extractvalue {ptr, ptr} %t254, 1
  %a1.first.addr.257 = getelementptr inbounds i32, ptr %a.bounds.256, i32 0
  %a1.first.258 = load i32, ptr %a1.first.addr.257
  %a1.last.addr.259 = getelementptr inbounds i32, ptr %a.bounds.256, i32 1
  %a1.last.260 = load i32, ptr %a1.last.addr.259
  %t261 = load i32, ptr %symbol_s12049, !range !13
  %t262 = sext i32 %t261 to i64
  %t263 = sext i32 %a1.first.258 to i64
  %elt.offset.264 = sub nsw i64 %t262, %t263  ; index - A'FIRST
  %a.elt.addr.265 = getelementptr inbounds i32, ptr %a.data.255, i64 %elt.offset.264  ; &A (I)
  %a.elt.266 = load i32, ptr %a.elt.addr.265  ; A (I)
  %t267 = add i32 0, 0
  %t268 = icmp ugt i32 %a.elt.266, %t267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br label %Landthen_check170
Landthen_check170:
  br i1 %t270, label %Landthen_right168, label %Landthen_done169
Landthen_right168:
  %t271 = load i32, ptr %used_s12043, !range !14
  %t273 = icmp slt i32 %t271, 320
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br label %Landthen_merge171
Landthen_merge171:
  br label %Landthen_done169
Landthen_done169:
  %t276 = phi i1 [ false, %Landthen_check170 ], [ %t275, %Landthen_merge171 ]
  %t277 = zext i1 %t276 to i8
  %t278 = icmp ne i8 %t277, 0
  br i1 %t278, label %L172, label %L173  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L172:
  ; [sparrow-deflate.adb:174:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:175:16]
  ; VAR Place : i32
  %t279 = load i32, ptr %used_s12043, !range !14
  %t280 = add i32 0, 1
  %t282 = add nsw i32 %t279, %t280  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t282, ptr %place_s12050
  ; [sparrow-deflate.adb:177:16]
  ; LOOP (anonymous)
  %iteration.mark.283 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L174
  ; -- loop header (L174)
L174:
  ; -- WHILE condition
  %t284 = load i32, ptr %place_s12050, !range !15
  %t285 = add i32 0, 1
  %t286 = icmp sgt i32 %t284, %t285
  %t287 = zext i1 %t286 to i8
  %t288 = icmp ne i8 %t287, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t288, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  ; apply Wanted (symbol)
  %t289 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.290 = extractvalue {ptr, ptr} %t289, 0
  %a.bounds.291 = extractvalue {ptr, ptr} %t289, 1
  %a1.first.addr.292 = getelementptr inbounds i32, ptr %a.bounds.291, i32 0
  %a1.first.293 = load i32, ptr %a1.first.addr.292
  %a1.last.addr.294 = getelementptr inbounds i32, ptr %a.bounds.291, i32 1
  %a1.last.295 = load i32, ptr %a1.last.addr.294
  ; apply Sorted (symbol)
  %t297 = load i32, ptr %place_s12050, !range !15
  %t298 = add i32 0, 1
  %t300 = sub nsw i32 %t297, %t298  ; wrapping here is erroneous or impossible
  %index.below.first = icmp slt i32 %t300, 1
  %index.above.last = icmp sgt i32 %t300, 320
  %t303 = or i1 %index.below.first, %index.above.last
  br i1 %t303, label %L180, label %L181, !prof !0
L180:
  br label %L129  ; index check failed
L181:
  %t304 = zext i32 %t300 to i64
  %elt.offset.305 = sub nsw i64 %t304, 1  ; index - A'FIRST
  %a.elt.addr.306 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.305  ; &A (I)
  %a.elt.307 = load i32, ptr %a.elt.addr.306  ; A (I)
  %a.last = sext i32 %a.elt.307 to i64
  %t309 = sext i32 %a1.first.293 to i64
  %t310 = sext i32 %a1.last.295 to i64
  %index.offset = sub i64 %a.last, %t309  ; index - first
  %t312 = sub i64 %t310, %t309
  %t313 = add i64 %t312, 1
  %t314 = icmp slt i64 %t313, 1
  %index.room = select i1 %t314, i64 0, i64 %t313  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L182, label %L183, !prof !0
L182:
  br label %L129  ; index check failed
L183:
  %t317 = sext i32 %a.elt.307 to i64
  %t318 = sext i32 %a1.first.293 to i64
  %elt.offset.319 = sub nsw i64 %t317, %t318  ; index - A'FIRST
  %a.elt.addr.320 = getelementptr inbounds i32, ptr %a.data.290, i64 %elt.offset.319  ; &A (I)
  %a.elt.321 = load i32, ptr %a.elt.addr.320  ; A (I)
  ; apply Wanted (symbol)
  %t322 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.323 = extractvalue {ptr, ptr} %t322, 0
  %a.bounds.324 = extractvalue {ptr, ptr} %t322, 1
  %a1.first.addr.325 = getelementptr inbounds i32, ptr %a.bounds.324, i32 0
  %a1.first.326 = load i32, ptr %a1.first.addr.325
  %a1.last.addr.327 = getelementptr inbounds i32, ptr %a.bounds.324, i32 1
  %a1.last.328 = load i32, ptr %a1.last.addr.327
  %t329 = load i32, ptr %symbol_s12049, !range !13
  %t330 = sext i32 %t329 to i64
  %t331 = sext i32 %a1.first.326 to i64
  %elt.offset.332 = sub nsw i64 %t330, %t331  ; index - A'FIRST
  %a.elt.addr.333 = getelementptr inbounds i32, ptr %a.data.323, i64 %elt.offset.332  ; &A (I)
  %a.elt.334 = load i32, ptr %a.elt.addr.333  ; A (I)
  %t335 = icmp ugt i32 %a.elt.321, %a.elt.334
  %t336 = zext i1 %t335 to i8
  %t337 = icmp ne i8 %t336, 0
  br label %Landthen_merge184
Landthen_merge184:
  br label %Landthen_done178
Landthen_done178:
  %t338 = phi i1 [ false, %Landthen_check179 ], [ %t337, %Landthen_merge184 ]
  %t339 = zext i1 %t338 to i8
  %t340 = icmp ne i8 %t339, 0
  br i1 %t340, label %L175, label %L176  ; WHILE cond -> body/exit
  ; -- loop body (L175)
L175:
  ; [sparrow-deflate.adb:178:19]
  ; ASSIGN indexed/slice :=
  %t342 = load i32, ptr %place_s12050, !range !15
  %index.below.first.343 = icmp slt i32 %t342, 1
  %index.above.last.344 = icmp sgt i32 %t342, 320
  %t345 = or i1 %index.below.first.343, %index.above.last.344
  br i1 %t345, label %L185, label %L186, !prof !0
L185:
  br label %L129  ; index check failed
L186:
  %t346 = zext i32 %t342 to i64
  %elt.offset.347 = sub nsw i64 %t346, 1  ; index - A'FIRST
  %a.elt.addr.348 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.347  ; &A (I)
  ; apply Sorted (symbol)
  %t350 = load i32, ptr %place_s12050, !range !15
  %t351 = add i32 0, 1
  %t353 = sub nsw i32 %t350, %t351  ; wrapping here is erroneous or impossible
  %index.below.first.354 = icmp slt i32 %t353, 1
  %index.above.last.355 = icmp sgt i32 %t353, 320
  %t356 = or i1 %index.below.first.354, %index.above.last.355
  br i1 %t356, label %L187, label %L188, !prof !0
L187:
  br label %L129  ; index check failed
L188:
  %t357 = zext i32 %t353 to i64
  %elt.offset.358 = sub nsw i64 %t357, 1  ; index - A'FIRST
  %a.elt.addr.359 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.358  ; &A (I)
  %a.elt.360 = load i32, ptr %a.elt.addr.359  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %a.elt.360, ptr %a.elt.addr.348  ; assignment
  ; [sparrow-deflate.adb:179:19]
  ; ASSIGN Place :=
  %t361 = load i32, ptr %place_s12050, !range !15
  %t362 = add i32 0, 1
  %t364 = sub nsw i32 %t361, %t362  ; wrapping here is erroneous or impossible
  %t368 = icmp sge i32 %t364, 1
  %t369 = icmp sle i32 %t364, 2147483647
  %t370 = and i1 %t368, %t369
  br i1 %t370, label %L190, label %L189, !prof !1
L189:
  br label %L129  ; bound check
L190:
  store i32 %t364, ptr %place_s12050  ; assignment
  ; -- back to loop header
  br label %L174
  ; -- END LOOP (L176)
L176:
  ; [sparrow-deflate.adb:181:16]
  ; ASSIGN indexed/slice :=
  %t372 = load i32, ptr %place_s12050, !range !15
  %index.below.first.373 = icmp slt i32 %t372, 1
  %index.above.last.374 = icmp sgt i32 %t372, 320
  %t375 = or i1 %index.below.first.373, %index.above.last.374
  br i1 %t375, label %L191, label %L192, !prof !0
L191:
  br label %L129  ; index check failed
L192:
  %t376 = zext i32 %t372 to i64
  %elt.offset.377 = sub nsw i64 %t376, 1  ; index - A'FIRST
  %a.elt.addr.378 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.377  ; &A (I)
  %t379 = load i32, ptr %symbol_s12049, !range !13
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t379, ptr %a.elt.addr.378  ; assignment
  ; [sparrow-deflate.adb:182:16]
  ; ASSIGN Used :=
  %t380 = load i32, ptr %used_s12043, !range !14
  %t381 = add i32 0, 1
  %t383 = add nsw i32 %t380, %t381  ; wrapping here is erroneous or impossible
  %t387 = icmp sge i32 %t383, 0
  %t388 = icmp sle i32 %t383, 320
  %t389 = and i1 %t387, %t388
  br i1 %t389, label %L194, label %L193, !prof !1
L193:
  br label %L129  ; bound check
L194:
  store i32 %t383, ptr %used_s12043  ; assignment
  br label %L167
L173:
  br label %L167
  ; -- END IF
L167:
  br label %L165
L165:
  %Symbol.at.last.390 = icmp eq i32 %t253, %a1.last.250
  br i1 %Symbol.at.last.390, label %L166, label %L195  ; -> loop.exit / loop.inc
L195:
  %t391 = add nsw i32 %t253, 1
  store i32 %t391, ptr %symbol_s12049
  br label %L164
L166:
  ; [sparrow-deflate.adb:186:7]
  ; IF statement
  ; -- evaluate condition
  %t392 = load i32, ptr %used_s12043, !range !14
  %t393 = add i32 0, 2
  %t394 = icmp slt i32 %t392, %t393
  %t395 = zext i1 %t394 to i8
  %t396 = icmp ne i8 %t395, 0
  br i1 %t396, label %L197, label %L198  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L197:
  ; [sparrow-deflate.adb:187:10]
  ; RETURN from Build_Lengths
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L198:
  br label %L196
  ; -- END IF
L196:
  ; [sparrow-deflate.adb:191:7]
  ; FOR Leaf IN  ... LOOP
  ; -- storage for loop parameter Leaf
  ; -- compute range bounds
  %t398 = add i32 0, 1
  %t399 = load i32, ptr %used_s12043, !range !14
  ; -- loop.entry: no iteration at all if the range is null
  %Leaf.range.null = icmp sgt i32 %t398, %t399
  br i1 %Leaf.range.null, label %L202, label %L199, !prof !5  ; -> loop.exit / loop.init
L199:
  store i32 %t398, ptr %leaf_s12051
  %iteration.mark.401 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L200
L200:
  %t402 = load i32, ptr %leaf_s12051
  ; [sparrow-deflate.adb:192:10]
  ; ASSIGN indexed/slice :=
  %t404 = load i32, ptr %leaf_s12051, !range !14
  %index.below.first.405 = icmp slt i32 %t404, 1
  %index.above.last.406 = icmp sgt i32 %t404, 640
  %t407 = or i1 %index.below.first.405, %index.above.last.406
  br i1 %t407, label %L203, label %L204, !prof !0
L203:
  br label %L129  ; index check failed
L204:
  %t408 = zext i32 %t404 to i64
  %elt.offset.409 = sub nsw i64 %t408, 1  ; index - A'FIRST
  %a.elt.addr.410 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.409  ; &A (I)
  ; apply Unsigned_64 (type conversion)
  ; apply Wanted (symbol)
  %t411 = load {ptr, ptr}, ptr %wanted_s12045
  %a.data.412 = extractvalue {ptr, ptr} %t411, 0
  %a.bounds.413 = extractvalue {ptr, ptr} %t411, 1
  %a1.first.addr.414 = getelementptr inbounds i32, ptr %a.bounds.413, i32 0
  %a1.first.415 = load i32, ptr %a1.first.addr.414
  %a1.last.addr.416 = getelementptr inbounds i32, ptr %a.bounds.413, i32 1
  %a1.last.417 = load i32, ptr %a1.last.addr.416
  ; apply Sorted (symbol)
  %t419 = load i32, ptr %leaf_s12051, !range !14
  %index.below.first.420 = icmp slt i32 %t419, 1
  %index.above.last.421 = icmp sgt i32 %t419, 320
  %t422 = or i1 %index.below.first.420, %index.above.last.421
  br i1 %t422, label %L205, label %L206, !prof !0
L205:
  br label %L129  ; index check failed
L206:
  %t423 = zext i32 %t419 to i64
  %elt.offset.424 = sub nsw i64 %t423, 1  ; index - A'FIRST
  %a.elt.addr.425 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.424  ; &A (I)
  %a.elt.426 = load i32, ptr %a.elt.addr.425  ; A (I)
  %a.last.427 = sext i32 %a.elt.426 to i64
  %t428 = sext i32 %a1.first.415 to i64
  %t429 = sext i32 %a1.last.417 to i64
  %index.offset.430 = sub i64 %a.last.427, %t428  ; index - first
  %t431 = sub i64 %t429, %t428
  %t432 = add i64 %t431, 1
  %t433 = icmp slt i64 %t432, 1
  %index.room.434 = select i1 %t433, i64 0, i64 %t432  ; the elements
  %index.outside.435 = icmp uge i64 %index.offset.430, %index.room.434
  br i1 %index.outside.435, label %L207, label %L208, !prof !0
L207:
  br label %L129  ; index check failed
L208:
  %t436 = sext i32 %a.elt.426 to i64
  %t437 = sext i32 %a1.first.415 to i64
  %elt.offset.438 = sub nsw i64 %t436, %t437  ; index - A'FIRST
  %a.elt.addr.439 = getelementptr inbounds i32, ptr %a.data.412, i64 %elt.offset.438  ; &A (I)
  %a.elt.440 = load i32, ptr %a.elt.addr.439  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t441 = zext i32 %a.elt.440 to i64
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t441, ptr %a.elt.addr.410  ; assignment
  br label %L201
L201:
  %Leaf.at.last = icmp eq i32 %t402, %t399
  br i1 %Leaf.at.last, label %L202, label %L209  ; -> loop.exit / loop.inc
L209:
  %t443 = add nsw i32 %t402, 1
  store i32 %t443, ptr %leaf_s12051
  br label %L200
L202:
  ; [sparrow-deflate.adb:194:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:195:10]
  ; VAR Leaf : i32
  %t444 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t444, ptr %leaf_s12052
  ; [sparrow-deflate.adb:196:10]
  ; VAR Inner : i32
  %t445 = load i32, ptr %used_s12043, !range !14
  %t446 = add i32 0, 1
  %t448 = add nsw i32 %t445, %t446  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t448, ptr %inner_s12053
  ; [sparrow-deflate.adb:198:10]
  ; FOR Made IN  ... LOOP
  ; -- storage for loop parameter Made
  ; -- compute range bounds
  %t449 = load i32, ptr %used_s12043, !range !14
  %t450 = add i32 0, 1
  %t452 = add nsw i32 %t449, %t450  ; wrapping here is erroneous or impossible
  %t453 = add i32 0, 2
  %t454 = load i32, ptr %used_s12043, !range !14
  %t456 = mul nsw i32 %t453, %t454  ; wrapping here is erroneous or impossible
  %t457 = add i32 0, 1
  %t459 = sub nsw i32 %t456, %t457  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Made.range.null = icmp sgt i32 %t452, %t459
  br i1 %Made.range.null, label %L213, label %L210, !prof !5  ; -> loop.exit / loop.init
L210:
  store i32 %t452, ptr %made_s12054
  %iteration.mark.461 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L211
L211:
  %t462 = load i32, ptr %made_s12054
  ; [sparrow-deflate.adb:199:13]
  ; FOR Pick IN  ... LOOP
  ; -- storage for loop parameter Pick
  ; -- compute range bounds
  %t463 = add i32 0, 1
  %t464 = add i32 0, 2
  ; -- loop.entry: no iteration at all if the range is null
  %Pick.range.null = icmp sgt i32 %t463, %t464
  br i1 %Pick.range.null, label %L217, label %L214, !prof !5  ; -> loop.exit / loop.init
L214:
  store i32 %t463, ptr %pick_s12055
  %iteration.mark.466 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L215
L215:
  %t467 = load i32, ptr %pick_s12055
  ; [sparrow-deflate.adb:200:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:201:19]
  ; VAR Child : i32
  ; [sparrow-deflate.adb:203:19]
  ; IF statement
  ; -- evaluate condition
  %t468 = load i32, ptr %leaf_s12052, !range !15
  %t469 = load i32, ptr %used_s12043, !range !14
  %t470 = icmp sle i32 %t468, %t469
  %t471 = zext i1 %t470 to i8
  %t472 = icmp ne i8 %t471, 0
  br label %Landthen_check221
Landthen_check221:
  br i1 %t472, label %Landthen_right219, label %Landthen_done220
Landthen_right219:
  %t473 = load i32, ptr %inner_s12053, !range !15
  %t474 = load i32, ptr %made_s12054, !range !14
  %t475 = icmp sge i32 %t473, %t474
  %t476 = zext i1 %t475 to i8
  %t477 = icmp ne i8 %t476, 0
  br label %Lorelse_check224
Lorelse_check224:
  br i1 %t477, label %Lorelse_done223, label %Lorelse_right222
Lorelse_right222:
  ; apply Weights (symbol)
  %t479 = load i32, ptr %leaf_s12052, !range !15
  %index.below.first.480 = icmp slt i32 %t479, 1
  %index.above.last.481 = icmp sgt i32 %t479, 640
  %t482 = or i1 %index.below.first.480, %index.above.last.481
  br i1 %t482, label %L225, label %L226, !prof !0
L225:
  br label %L129  ; index check failed
L226:
  %t483 = zext i32 %t479 to i64
  %elt.offset.484 = sub nsw i64 %t483, 1  ; index - A'FIRST
  %a.elt.addr.485 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.484  ; &A (I)
  %a.elt.486 = load i64, ptr %a.elt.addr.485  ; A (I)
  ; apply Weights (symbol)
  %t488 = load i32, ptr %inner_s12053, !range !15
  %index.below.first.489 = icmp slt i32 %t488, 1
  %index.above.last.490 = icmp sgt i32 %t488, 640
  %t491 = or i1 %index.below.first.489, %index.above.last.490
  br i1 %t491, label %L227, label %L228, !prof !0
L227:
  br label %L129  ; index check failed
L228:
  %t492 = zext i32 %t488 to i64
  %elt.offset.493 = sub nsw i64 %t492, 1  ; index - A'FIRST
  %a.elt.addr.494 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.493  ; &A (I)
  %a.elt.495 = load i64, ptr %a.elt.addr.494  ; A (I)
  %t496 = icmp ule i64 %a.elt.486, %a.elt.495
  %t497 = zext i1 %t496 to i8
  %t498 = icmp ne i8 %t497, 0
  br label %Lorelse_merge229
Lorelse_merge229:
  br label %Lorelse_done223
Lorelse_done223:
  %t499 = phi i1 [ true, %Lorelse_check224 ], [ %t498, %Lorelse_merge229 ]
  %t500 = zext i1 %t499 to i8
  %t501 = icmp ne i8 %t500, 0
  br label %Landthen_merge230
Landthen_merge230:
  br label %Landthen_done220
Landthen_done220:
  %t502 = phi i1 [ false, %Landthen_check221 ], [ %t501, %Landthen_merge230 ]
  %t503 = zext i1 %t502 to i8
  %t504 = icmp ne i8 %t503, 0
  br i1 %t504, label %L231, label %L232  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L231:
  ; [sparrow-deflate.adb:204:22]
  ; ASSIGN Child :=
  %t505 = load i32, ptr %leaf_s12052, !range !15
  %t509 = icmp sge i32 %t505, 1
  %t510 = icmp sle i32 %t505, 640
  %t511 = and i1 %t509, %t510
  br i1 %t511, label %L234, label %L233, !prof !1
L233:
  br label %L129  ; bound check
L234:
  store i32 %t505, ptr %child_s12056  ; assignment
  ; [sparrow-deflate.adb:205:22]
  ; ASSIGN Leaf :=
  %t512 = load i32, ptr %leaf_s12052, !range !15
  %t513 = add i32 0, 1
  %t515 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t512, i32 %t513)
  %t516 = extractvalue {i32, i1} %t515, 0
  %t517 = extractvalue {i32, i1} %t515, 1
  br i1 %t517, label %L235, label %L236, !prof !0
L235:
  br label %L129  ; arithmetic overflow
L236:
  %t521 = icmp sge i32 %t516, 1
  %t522 = icmp sle i32 %t516, 2147483647
  %t523 = and i1 %t521, %t522
  br i1 %t523, label %L238, label %L237, !prof !1
L237:
  br label %L129  ; bound check
L238:
  store i32 %t516, ptr %leaf_s12052  ; assignment
  br label %L218

  ; -- ELSIF #1
  ; [sparrow-deflate.adb:206:19]
L232:
  %t524 = load i32, ptr %inner_s12053, !range !15
  %t525 = load i32, ptr %made_s12054, !range !14
  %t526 = icmp slt i32 %t524, %t525
  %t527 = zext i1 %t526 to i8
  %t528 = icmp ne i8 %t527, 0
  br i1 %t528, label %L239, label %L240  ; ELSIF cond
L239:
  ; [sparrow-deflate.adb:207:22]
  ; ASSIGN Child :=
  %t529 = load i32, ptr %inner_s12053, !range !15
  %t533 = icmp sge i32 %t529, 1
  %t534 = icmp sle i32 %t529, 640
  %t535 = and i1 %t533, %t534
  br i1 %t535, label %L242, label %L241, !prof !1
L241:
  br label %L129  ; bound check
L242:
  store i32 %t529, ptr %child_s12056  ; assignment
  ; [sparrow-deflate.adb:208:22]
  ; ASSIGN Inner :=
  %t536 = load i32, ptr %inner_s12053, !range !15
  %t537 = add i32 0, 1
  %t539 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t536, i32 %t537)
  %t540 = extractvalue {i32, i1} %t539, 0
  %t541 = extractvalue {i32, i1} %t539, 1
  br i1 %t541, label %L243, label %L244, !prof !0
L243:
  br label %L129  ; arithmetic overflow
L244:
  %t545 = icmp sge i32 %t540, 1
  %t546 = icmp sle i32 %t540, 2147483647
  %t547 = and i1 %t545, %t546
  br i1 %t547, label %L246, label %L245, !prof !1
L245:
  br label %L129  ; bound check
L246:
  store i32 %t540, ptr %inner_s12053  ; assignment
  br label %L218
L240:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:210:22]
  ; RETURN from Build_Lengths
  %ss.mark.held.548 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.548)  ; leaving every secondary stack master
  ret void
  ; -- END IF
L218:
  ; [sparrow-deflate.adb:212:19]
  ; ASSIGN indexed/slice :=
  %t550 = load i32, ptr %child_s12056
  %t551 = zext i32 %t550 to i64
  %elt.offset.552 = sub nsw i64 %t551, 1  ; index - A'FIRST
  %a.elt.addr.553 = getelementptr inbounds i32, ptr %parent_s12040, i64 %elt.offset.552  ; &A (I)
  %t554 = load i32, ptr %made_s12054, !range !14
  %t557 = icmp sge i32 %t554, 1
  %t558 = icmp sle i32 %t554, 640
  %t559 = and i1 %t557, %t558
  br i1 %t559, label %L248, label %L247, !prof !1
L247:
  br label %L129  ; bound check
L248:
  store i32 %t554, ptr %a.elt.addr.553  ; assignment
  ; [sparrow-deflate.adb:213:19]
  ; ASSIGN indexed/slice :=
  %t561 = load i32, ptr %made_s12054, !range !14
  %index.below.first.562 = icmp slt i32 %t561, 1
  %index.above.last.563 = icmp sgt i32 %t561, 640
  %t564 = or i1 %index.below.first.562, %index.above.last.563
  br i1 %t564, label %L249, label %L250, !prof !0
L249:
  br label %L129  ; index check failed
L250:
  %t565 = zext i32 %t561 to i64
  %elt.offset.566 = sub nsw i64 %t565, 1  ; index - A'FIRST
  %a.elt.addr.567 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.566  ; &A (I)
  ; apply Weights (symbol)
  %t569 = load i32, ptr %made_s12054, !range !14
  %index.below.first.570 = icmp slt i32 %t569, 1
  %index.above.last.571 = icmp sgt i32 %t569, 640
  %t572 = or i1 %index.below.first.570, %index.above.last.571
  br i1 %t572, label %L251, label %L252, !prof !0
L251:
  br label %L129  ; index check failed
L252:
  %t573 = zext i32 %t569 to i64
  %elt.offset.574 = sub nsw i64 %t573, 1  ; index - A'FIRST
  %a.elt.addr.575 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.574  ; &A (I)
  %a.elt.576 = load i64, ptr %a.elt.addr.575  ; A (I)
  ; apply Weights (symbol)
  %t578 = load i32, ptr %child_s12056
  %t579 = zext i32 %t578 to i64
  %elt.offset.580 = sub nsw i64 %t579, 1  ; index - A'FIRST
  %a.elt.addr.581 = getelementptr inbounds i64, ptr %weights_s12039, i64 %elt.offset.580  ; &A (I)
  %a.elt.582 = load i64, ptr %a.elt.addr.581  ; A (I)
  %t584 = add i64 %a.elt.576, %a.elt.582
  store i64 %t584, ptr %a.elt.addr.567  ; assignment
  br label %L216
L216:
  %Pick.at.last = icmp eq i32 %t467, %t464
  br i1 %Pick.at.last, label %L217, label %L253  ; -> loop.exit / loop.inc
L253:
  %t586 = add nsw i32 %t467, 1
  store i32 %t586, ptr %pick_s12055
  br label %L215
L217:
  br label %L212
L212:
  %Made.at.last = icmp eq i32 %t462, %t459
  br i1 %Made.at.last, label %L213, label %L254  ; -> loop.exit / loop.inc
L254:
  %t588 = add nsw i32 %t462, 1
  store i32 %t588, ptr %made_s12054
  br label %L211
L213:
  ; [sparrow-deflate.adb:220:7]
  ; ASSIGN indexed/slice :=
  %t590 = add i32 0, 2
  %t591 = load i32, ptr %used_s12043, !range !14
  %t593 = mul nsw i32 %t590, %t591  ; wrapping here is erroneous or impossible
  %t594 = add i32 0, 1
  %t596 = sub nsw i32 %t593, %t594  ; wrapping here is erroneous or impossible
  %index.below.first.597 = icmp slt i32 %t596, 1
  %index.above.last.598 = icmp sgt i32 %t596, 640
  %t599 = or i1 %index.below.first.597, %index.above.last.598
  br i1 %t599, label %L255, label %L256, !prof !0
L255:
  br label %L129  ; index check failed
L256:
  %t600 = zext i32 %t596 to i64
  %elt.offset.601 = sub nsw i64 %t600, 1  ; index - A'FIRST
  %a.elt.addr.602 = getelementptr inbounds i32, ptr %depth_s12041, i64 %elt.offset.601  ; &A (I)
  %t603 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t603, ptr %a.elt.addr.602  ; assignment
  ; [sparrow-deflate.adb:221:7]
  ; FOR Item IN REVERSE ... LOOP
  ; -- storage for loop parameter Item
  ; -- compute range bounds
  %t604 = add i32 0, 1
  %t605 = add i32 0, 2
  %t606 = load i32, ptr %used_s12043, !range !14
  %t608 = mul nsw i32 %t605, %t606  ; wrapping here is erroneous or impossible
  %t609 = add i32 0, 2
  %t611 = sub nsw i32 %t608, %t609  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Item.range.null = icmp sgt i32 %t604, %t611
  br i1 %Item.range.null, label %L260, label %L257, !prof !5  ; -> loop.exit / loop.init
L257:
  store i32 %t611, ptr %item_s12057
  %iteration.mark.613 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L258
L258:
  %t614 = load i32, ptr %item_s12057
  ; [sparrow-deflate.adb:222:10]
  ; ASSIGN indexed/slice :=
  %t616 = load i32, ptr %item_s12057, !range !14
  %index.below.first.617 = icmp slt i32 %t616, 1
  %index.above.last.618 = icmp sgt i32 %t616, 640
  %t619 = or i1 %index.below.first.617, %index.above.last.618
  br i1 %t619, label %L261, label %L262, !prof !0
L261:
  br label %L129  ; index check failed
L262:
  %t620 = zext i32 %t616 to i64
  %elt.offset.621 = sub nsw i64 %t620, 1  ; index - A'FIRST
  %a.elt.addr.622 = getelementptr inbounds i32, ptr %depth_s12041, i64 %elt.offset.621  ; &A (I)
  ; apply Depth (symbol)
  ; apply Parent (symbol)
  %t626 = load i32, ptr %item_s12057, !range !14
  %index.below.first.627 = icmp slt i32 %t626, 1
  %index.above.last.628 = icmp sgt i32 %t626, 640
  %t629 = or i1 %index.below.first.627, %index.above.last.628
  br i1 %t629, label %L263, label %L264, !prof !0
L263:
  br label %L129  ; index check failed
L264:
  %t630 = zext i32 %t626 to i64
  %elt.offset.631 = sub nsw i64 %t630, 1  ; index - A'FIRST
  %a.elt.addr.632 = getelementptr inbounds i32, ptr %parent_s12040, i64 %elt.offset.631  ; &A (I)
  %a.elt.633 = load i32, ptr %a.elt.addr.632  ; A (I)
  %t634 = zext i32 %a.elt.633 to i64
  %elt.offset.635 = sub nsw i64 %t634, 1  ; index - A'FIRST
  %a.elt.addr.636 = getelementptr inbounds i32, ptr %depth_s12041, i64 %elt.offset.635  ; &A (I)
  %a.elt.637 = load i32, ptr %a.elt.addr.636  ; A (I)
  %t638 = add i32 0, 639
  %t639 = icmp slt i32 %a.elt.637, %t638
  %t623 = select i1 %t639, i32 %a.elt.637, i32 %t638  ; 'MIN
  %t640 = add i32 0, 1
  %t642 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t623, i32 %t640)
  %t643 = extractvalue {i32, i1} %t642, 0
  %t644 = extractvalue {i32, i1} %t642, 1
  br i1 %t644, label %L265, label %L266, !prof !0
L265:
  br label %L129  ; arithmetic overflow
L266:
  %t647 = icmp sge i32 %t643, 0
  %t648 = icmp sle i32 %t643, 640
  %t649 = and i1 %t647, %t648
  br i1 %t649, label %L268, label %L267, !prof !1
L267:
  br label %L129  ; bound check
L268:
  store i32 %t643, ptr %a.elt.addr.622  ; assignment
  br label %L259
L259:
  %Item.at.last = icmp eq i32 %t614, %t604
  br i1 %Item.at.last, label %L260, label %L269  ; -> loop.exit / loop.inc
L269:
  %t651 = sub nsw i32 %t614, 1
  store i32 %t651, ptr %item_s12057
  br label %L258
L260:
  ; [sparrow-deflate.adb:227:7]
  ; FOR Leaf IN  ... LOOP
  ; -- storage for loop parameter Leaf
  ; -- compute range bounds
  %t652 = add i32 0, 1
  %t653 = load i32, ptr %used_s12043, !range !14
  ; -- loop.entry: no iteration at all if the range is null
  %Leaf.range.null.654 = icmp sgt i32 %t652, %t653
  br i1 %Leaf.range.null.654, label %L273, label %L270, !prof !5  ; -> loop.exit / loop.init
L270:
  store i32 %t652, ptr %leaf_s12058
  %iteration.mark.655 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L271
L271:
  %t656 = load i32, ptr %leaf_s12058
  ; [sparrow-deflate.adb:228:10]
  ; ASSIGN indexed/slice :=
  ; apply Depth (symbol)
  %t660 = load i32, ptr %leaf_s12058, !range !14
  %index.below.first.661 = icmp slt i32 %t660, 1
  %index.above.last.662 = icmp sgt i32 %t660, 640
  %t663 = or i1 %index.below.first.661, %index.above.last.662
  br i1 %t663, label %L274, label %L275, !prof !0
L274:
  br label %L129  ; index check failed
L275:
  %t664 = zext i32 %t660 to i64
  %elt.offset.665 = sub nsw i64 %t664, 1  ; index - A'FIRST
  %a.elt.addr.666 = getelementptr inbounds i32, ptr %depth_s12041, i64 %elt.offset.665  ; &A (I)
  %a.elt.667 = load i32, ptr %a.elt.addr.666  ; A (I)
  %t668 = load i32, ptr %limit_s12036, !range !11
  %t669 = icmp slt i32 %a.elt.667, %t668
  %t658 = select i1 %t669, i32 %a.elt.667, i32 %t668  ; 'MIN
  %index.below.first.670 = icmp slt i32 %t658, 0
  %index.above.last.671 = icmp sgt i32 %t658, 15
  %t672 = or i1 %index.below.first.670, %index.above.last.671
  br i1 %t672, label %L276, label %L277, !prof !0
L276:
  br label %L129  ; index check failed
L277:
  %t673 = zext i32 %t658 to i64
  %a.elt.addr.674 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t673  ; &A (I)
  ; apply Counts (symbol)
  ; apply Depth (symbol)
  %t678 = load i32, ptr %leaf_s12058, !range !14
  %index.below.first.679 = icmp slt i32 %t678, 1
  %index.above.last.680 = icmp sgt i32 %t678, 640
  %t681 = or i1 %index.below.first.679, %index.above.last.680
  br i1 %t681, label %L278, label %L279, !prof !0
L278:
  br label %L129  ; index check failed
L279:
  %t682 = zext i32 %t678 to i64
  %elt.offset.683 = sub nsw i64 %t682, 1  ; index - A'FIRST
  %a.elt.addr.684 = getelementptr inbounds i32, ptr %depth_s12041, i64 %elt.offset.683  ; &A (I)
  %a.elt.685 = load i32, ptr %a.elt.addr.684  ; A (I)
  %t686 = load i32, ptr %limit_s12036, !range !11
  %t687 = icmp slt i32 %a.elt.685, %t686
  %t676 = select i1 %t687, i32 %a.elt.685, i32 %t686  ; 'MIN
  %index.below.first.688 = icmp slt i32 %t676, 0
  %index.above.last.689 = icmp sgt i32 %t676, 15
  %t690 = or i1 %index.below.first.688, %index.above.last.689
  br i1 %t690, label %L280, label %L281, !prof !0
L280:
  br label %L129  ; index check failed
L281:
  %t691 = zext i32 %t676 to i64
  %a.elt.addr.692 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t691  ; &A (I)
  %a.elt.693 = load i32, ptr %a.elt.addr.692  ; A (I)
  %t694 = add i32 0, 1
  %t696 = add i32 %a.elt.693, %t694
  store i32 %t696, ptr %a.elt.addr.674  ; assignment
  br label %L272
L272:
  %Leaf.at.last.697 = icmp eq i32 %t656, %t653
  br i1 %Leaf.at.last.697, label %L273, label %L282  ; -> loop.exit / loop.inc
L282:
  %t698 = add nsw i32 %t656, 1
  store i32 %t698, ptr %leaf_s12058
  br label %L271
L273:
  ; [sparrow-deflate.adb:230:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:231:10]
  ; VAR Total : i64
  %t699 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t700 = sext i32 %t699 to i64
  store i64 %t700, ptr %total_s12059
  ; [sparrow-deflate.adb:233:10]
  ; FOR Length IN  ... LOOP
  ; -- storage for loop parameter Length
  ; -- compute range bounds
  %t701 = add i32 0, 1
  %t702 = load i32, ptr %limit_s12036, !range !11
  ; -- loop.entry: no iteration at all if the range is null
  %Length.range.null = icmp sgt i32 %t701, %t702
  br i1 %Length.range.null, label %L286, label %L283, !prof !5  ; -> loop.exit / loop.init
L283:
  store i32 %t701, ptr %length_s12060
  %iteration.mark.704 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L284
L284:
  %t705 = load i32, ptr %length_s12060
  ; [sparrow-deflate.adb:234:13]
  ; ASSIGN Total :=
  %t706 = load i64, ptr %total_s12059
  ; apply Shift_Left (function)
  ; apply Unsigned_64 (type conversion)
  ; apply Counts (symbol)
  %t708 = load i32, ptr %length_s12060, !range !11
  %t709 = zext i32 %t708 to i64
  %a.elt.addr.710 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t709  ; &A (I)
  %a.elt.711 = load i32, ptr %a.elt.addr.710  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t712 = zext i32 %a.elt.711 to i64
  %t713 = load i32, ptr %limit_s12036, !range !11
  %t714 = load i32, ptr %length_s12060, !range !11
  %t716 = sub nsw i32 %t713, %t714  ; wrapping here is erroneous or impossible
  %t717 = call i64 @interfaces__shift_left_s2218569712(i64 %t712, i32 %t716)
  %t719 = add i64 %t706, %t717
  store i64 %t719, ptr %total_s12059  ; assignment
  br label %L285
L285:
  %Length.at.last = icmp eq i32 %t705, %t702
  br i1 %Length.at.last, label %L286, label %L287  ; -> loop.exit / loop.inc
L287:
  %t722 = add nsw i32 %t705, 1
  store i32 %t722, ptr %length_s12060
  br label %L284
L286:
  ; [sparrow-deflate.adb:236:10]
  ; FOR Round IN  ... LOOP
  ; -- storage for loop parameter Round
  ; -- compute range bounds
  %t723 = add i32 0, 1
  %t724 = add i32 0, 640
  ; -- loop.entry: no iteration at all if the range is null
  %Round.range.null = icmp sgt i32 %t723, %t724
  br i1 %Round.range.null, label %L291, label %L288, !prof !5  ; -> loop.exit / loop.init
L288:
  store i32 %t723, ptr %round_s12061
  %iteration.mark.726 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L289
L289:
  %t727 = load i32, ptr %round_s12061
  ; [sparrow-deflate.adb:237:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t728 = load i64, ptr %total_s12059
  ; apply Shift_Left (function)
  %t729 = add i32 0, 1
  %t732 = zext i32 %t729 to i64
  %t733 = icmp uge i64 %t732, 0
  %t734 = icmp sge i32 %t729, 0
  %t735 = and i1 %t734, %t733
  %t736 = icmp ule i64 %t732, 18446744073709551615
  %t737 = and i1 %t735, %t736
  br i1 %t737, label %L293, label %L292, !prof !1
L292:
  br label %L129  ; bound check
L293:
  %t738 = sext i32 %t729 to i64
  %t739 = load i32, ptr %limit_s12036, !range !11
  %t740 = call i64 @interfaces__shift_left_s2218569712(i64 %t738, i32 %t739)
  %t741 = icmp ule i64 %t728, %t740
  %t742 = zext i1 %t741 to i8
  %t743 = icmp ne i8 %t742, 0
  br label %Lorelse_check296
Lorelse_check296:
  br i1 %t743, label %Lorelse_done295, label %Lorelse_right294
Lorelse_right294:
  ; apply Counts (symbol)
  %t745 = load i32, ptr %limit_s12036, !range !11
  %t746 = zext i32 %t745 to i64
  %a.elt.addr.747 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t746  ; &A (I)
  %a.elt.748 = load i32, ptr %a.elt.addr.747  ; A (I)
  %t749 = add i32 0, 0
  %t750 = icmp eq i32 %a.elt.748, %t749
  %t751 = zext i1 %t750 to i8
  %t752 = icmp ne i8 %t751, 0
  br label %Lorelse_merge297
Lorelse_merge297:
  br label %Lorelse_done295
Lorelse_done295:
  %t753 = phi i1 [ true, %Lorelse_check296 ], [ %t752, %Lorelse_merge297 ]
  %t754 = zext i1 %t753 to i8
  %t755 = icmp ne i8 %t754, 0
  br i1 %t755, label %L291, label %L298
L298:
  ; [sparrow-deflate.adb:238:13]
  ; ASSIGN indexed/slice :=
  %t757 = load i32, ptr %limit_s12036, !range !11
  %t758 = zext i32 %t757 to i64
  %a.elt.addr.759 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t758  ; &A (I)
  ; apply Counts (symbol)
  %t761 = load i32, ptr %limit_s12036, !range !11
  %t762 = zext i32 %t761 to i64
  %a.elt.addr.763 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t762  ; &A (I)
  %a.elt.764 = load i32, ptr %a.elt.addr.763  ; A (I)
  %t765 = add i32 0, 1
  %t767 = sub i32 %a.elt.764, %t765
  store i32 %t767, ptr %a.elt.addr.759  ; assignment
  ; [sparrow-deflate.adb:239:13]
  ; FOR Length IN REVERSE ... LOOP
  ; -- storage for loop parameter Length
  ; -- compute range bounds
  %t768 = add i32 0, 1
  %t769 = load i32, ptr %limit_s12036, !range !11
  %t770 = add i32 0, 1
  %t772 = sub nsw i32 %t769, %t770  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Length.range.null.773 = icmp sgt i32 %t768, %t772
  br i1 %Length.range.null.773, label %L302, label %L299, !prof !5  ; -> loop.exit / loop.init
L299:
  store i32 %t772, ptr %length_s12062
  %iteration.mark.774 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L300
L300:
  %t775 = load i32, ptr %length_s12062
  ; [sparrow-deflate.adb:240:16]
  ; IF statement
  ; -- evaluate condition
  ; apply Counts (symbol)
  %t777 = load i32, ptr %length_s12062, !range !11
  %t778 = zext i32 %t777 to i64
  %a.elt.addr.779 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t778  ; &A (I)
  %a.elt.780 = load i32, ptr %a.elt.addr.779  ; A (I)
  %t781 = add i32 0, 0
  %t782 = icmp ugt i32 %a.elt.780, %t781
  %t783 = zext i1 %t782 to i8
  %t784 = icmp ne i8 %t783, 0
  br i1 %t784, label %L304, label %L305  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L304:
  ; [sparrow-deflate.adb:241:19]
  ; ASSIGN indexed/slice :=
  %t786 = load i32, ptr %length_s12062, !range !11
  %t787 = zext i32 %t786 to i64
  %a.elt.addr.788 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t787  ; &A (I)
  ; apply Counts (symbol)
  %t790 = load i32, ptr %length_s12062, !range !11
  %t791 = zext i32 %t790 to i64
  %a.elt.addr.792 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t791  ; &A (I)
  %a.elt.793 = load i32, ptr %a.elt.addr.792  ; A (I)
  %t794 = add i32 0, 1
  %t796 = sub i32 %a.elt.793, %t794
  store i32 %t796, ptr %a.elt.addr.788  ; assignment
  ; [sparrow-deflate.adb:242:19]
  ; ASSIGN indexed/slice :=
  %t798 = load i32, ptr %length_s12062, !range !11
  %t799 = add i32 0, 1
  %t801 = add nsw i32 %t798, %t799  ; wrapping here is erroneous or impossible
  %index.below.first.802 = icmp slt i32 %t801, 0
  %index.above.last.803 = icmp sgt i32 %t801, 15
  %t804 = or i1 %index.below.first.802, %index.above.last.803
  br i1 %t804, label %L306, label %L307, !prof !0
L306:
  br label %L129  ; index check failed
L307:
  %t805 = zext i32 %t801 to i64
  %a.elt.addr.806 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t805  ; &A (I)
  ; apply Counts (symbol)
  %t808 = load i32, ptr %length_s12062, !range !11
  %t809 = add i32 0, 1
  %t811 = add nsw i32 %t808, %t809  ; wrapping here is erroneous or impossible
  %index.below.first.812 = icmp slt i32 %t811, 0
  %index.above.last.813 = icmp sgt i32 %t811, 15
  %t814 = or i1 %index.below.first.812, %index.above.last.813
  br i1 %t814, label %L308, label %L309, !prof !0
L308:
  br label %L129  ; index check failed
L309:
  %t815 = zext i32 %t811 to i64
  %a.elt.addr.816 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t815  ; &A (I)
  %a.elt.817 = load i32, ptr %a.elt.addr.816  ; A (I)
  %t818 = add i32 0, 2
  %t820 = add i32 %a.elt.817, %t818
  store i32 %t820, ptr %a.elt.addr.806  ; assignment
  ; [sparrow-deflate.adb:243:19]
  ; EXIT (innermost loop)
  br label %L302  ; unconditional exit
L305:
  br label %L303
  ; -- END IF
L303:
  br label %L301
L301:
  %Length.at.last.821 = icmp eq i32 %t775, %t768
  br i1 %Length.at.last.821, label %L302, label %L310  ; -> loop.exit / loop.inc
L310:
  %t822 = sub nsw i32 %t775, 1
  store i32 %t822, ptr %length_s12062
  br label %L300
L302:
  ; [sparrow-deflate.adb:246:13]
  ; ASSIGN Total :=
  %t823 = load i64, ptr %total_s12059
  %t824 = add i32 0, 1
  %t826 = sext i32 %t824 to i64
  %t827 = sub i64 %t823, %t826
  store i64 %t827, ptr %total_s12059  ; assignment
  br label %L290
L290:
  %Round.at.last = icmp eq i32 %t727, %t724
  br i1 %Round.at.last, label %L291, label %L311  ; -> loop.exit / loop.inc
L311:
  %t830 = add nsw i32 %t727, 1
  store i32 %t830, ptr %round_s12061
  br label %L289
L291:
  ; [sparrow-deflate.adb:251:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:252:10]
  ; VAR Next : i32
  %t831 = load i32, ptr %used_s12043, !range !14
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t831, ptr %next_s12063
  ; [sparrow-deflate.adb:254:10]
  ; FOR Length IN  ... LOOP
  ; -- storage for loop parameter Length
  ; -- compute range bounds
  %t832 = add i32 0, 1
  %t833 = load i32, ptr %limit_s12036, !range !11
  ; -- loop.entry: no iteration at all if the range is null
  %Length.range.null.834 = icmp sgt i32 %t832, %t833
  br i1 %Length.range.null.834, label %L315, label %L312, !prof !5  ; -> loop.exit / loop.init
L312:
  store i32 %t832, ptr %length_s12064
  %iteration.mark.835 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L313
L313:
  %t836 = load i32, ptr %length_s12064
  ; [sparrow-deflate.adb:255:13]
  ; FOR Times IN  ... LOOP
  ; -- storage for loop parameter Times
  ; -- compute range bounds
  %t837 = add i32 0, 1
  ; apply Counts (symbol)
  %t839 = load i32, ptr %length_s12064, !range !11
  %t840 = zext i32 %t839 to i64
  %a.elt.addr.841 = getelementptr inbounds i32, ptr %counts_s12044, i64 %t840  ; &A (I)
  %a.elt.842 = load i32, ptr %a.elt.addr.841  ; A (I)
  ; -- loop.entry: no iteration at all if the range is null
  %Times.range.null = icmp sgt i32 %t837, %a.elt.842
  br i1 %Times.range.null, label %L319, label %L316, !prof !5  ; -> loop.exit / loop.init
L316:
  store i32 %t837, ptr %times_s12065
  %iteration.mark.844 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L317
L317:
  %t845 = load i32, ptr %times_s12065
  ; [sparrow-deflate.adb:256:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t846 = load i32, ptr %next_s12063, !range !13
  %t847 = add i32 0, 0
  %t848 = icmp eq i32 %t846, %t847
  %t849 = zext i1 %t848 to i8
  %t850 = icmp ne i8 %t849, 0
  br i1 %t850, label %L319, label %L320
L320:
  ; [sparrow-deflate.adb:257:16]
  ; ASSIGN indexed/slice :=
  %t851 = load {ptr, ptr}, ptr %lengths_s12037
  %a.data.852 = extractvalue {ptr, ptr} %t851, 0
  %a.bounds.853 = extractvalue {ptr, ptr} %t851, 1
  %a1.first.addr.854 = getelementptr inbounds i32, ptr %a.bounds.853, i32 0
  %a1.first.855 = load i32, ptr %a1.first.addr.854
  %a1.last.addr.856 = getelementptr inbounds i32, ptr %a.bounds.853, i32 1
  %a1.last.857 = load i32, ptr %a1.last.addr.856
  ; apply Sorted (symbol)
  %t859 = load i32, ptr %next_s12063, !range !13
  %index.below.first.860 = icmp slt i32 %t859, 1
  %index.above.last.861 = icmp sgt i32 %t859, 320
  %t862 = or i1 %index.below.first.860, %index.above.last.861
  br i1 %t862, label %L321, label %L322, !prof !0
L321:
  br label %L129  ; index check failed
L322:
  %t863 = zext i32 %t859 to i64
  %elt.offset.864 = sub nsw i64 %t863, 1  ; index - A'FIRST
  %a.elt.addr.865 = getelementptr inbounds i32, ptr %sorted_s12042, i64 %elt.offset.864  ; &A (I)
  %a.elt.866 = load i32, ptr %a.elt.addr.865  ; A (I)
  %a.last.867 = sext i32 %a.elt.866 to i64
  %t868 = sext i32 %a1.first.855 to i64
  %t869 = sext i32 %a1.last.857 to i64
  %index.offset.870 = sub i64 %a.last.867, %t868  ; index - first
  %t871 = sub i64 %t869, %t868
  %t872 = add i64 %t871, 1
  %t873 = icmp slt i64 %t872, 1
  %index.room.874 = select i1 %t873, i64 0, i64 %t872  ; the elements
  %index.outside.875 = icmp uge i64 %index.offset.870, %index.room.874
  br i1 %index.outside.875, label %L323, label %L324, !prof !0
L323:
  br label %L129  ; index check failed
L324:
  %t876 = sext i32 %a.elt.866 to i64
  %t877 = sext i32 %a1.first.855 to i64
  %elt.offset.878 = sub nsw i64 %t876, %t877  ; index - A'FIRST
  %a.elt.addr.879 = getelementptr inbounds i32, ptr %a.data.852, i64 %elt.offset.878  ; &A (I)
  %t880 = load i32, ptr %length_s12064, !range !11
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t880, ptr %a.elt.addr.879  ; assignment
  ; [sparrow-deflate.adb:258:16]
  ; ASSIGN Next :=
  %t881 = load i32, ptr %next_s12063, !range !13
  %t882 = add i32 0, 1
  %t884 = sub nsw i32 %t881, %t882  ; wrapping here is erroneous or impossible
  %t888 = icmp sge i32 %t884, 0
  %t889 = icmp sle i32 %t884, 2147483647
  %t890 = and i1 %t888, %t889
  br i1 %t890, label %L326, label %L325, !prof !1
L325:
  br label %L129  ; bound check
L326:
  store i32 %t884, ptr %next_s12063  ; assignment
  br label %L318
L318:
  %Times.at.last = icmp eq i32 %t845, %a.elt.842
  br i1 %Times.at.last, label %L319, label %L327  ; -> loop.exit / loop.inc
L327:
  %t892 = add nuw i32 %t845, 1
  store i32 %t892, ptr %times_s12065
  br label %L317
L319:
  br label %L314
L314:
  %Length.at.last.893 = icmp eq i32 %t836, %t833
  br i1 %Length.at.last.893, label %L315, label %L328  ; -> loop.exit / loop.inc
L328:
  %t894 = add nsw i32 %t836, 1
  store i32 %t894, ptr %length_s12064
  br label %L313
L315:
  %ss.mark.held.895 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.895)  ; secondary stack master left
  ret void
}


; ============================================================
; FUNCTION Fixed_Litlen_Lengths
  ; [sparrow-deflate.adb:264:4]
; ============================================================
define {ptr, ptr} @sparrow__deflate__fixed_litlen_lengths_s2715026171() inlinehint {
entry:
  %symbol_s12219 = alloca i32  ; index parameter
  %t5 = alloca [288 x i32]  ; array aggregate
  %t8 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; [sparrow-deflate.adb:265:7]
  ; RETURN from Fixed_Litlen_Lengths
  %t9 = icmp sgt i32 0, 287
  br i1 %t9, label %L334, label %L331, !prof !5  ; -> loop.exit / loop.init
L331:
  store i32 0, ptr %t8
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L332
L332:
  %t11 = load i32, ptr %t8
  store i32 %t11, ptr %symbol_s12219  ; the index parameter
  %t13 = sub i32 %t11, 0
  ; [sparrow-deflate.adb:265:35]
  ; IF expression (4 arm(s))
  ; -- condition of arm #1
  %t14 = load i32, ptr %symbol_s12219, !range !13
  %t15 = add i32 0, 143
  %t16 = icmp sle i32 %t14, %t15
  %t17 = zext i1 %t16 to i8
  %t18 = icmp ne i8 %t17, 0
  br i1 %t18, label %L336, label %L337  ; IF expression condition
L336:
  %t19 = add i32 0, 8
  br label %L338
L338:
  br label %L335
L337:
  ; -- condition of arm #2
  %t20 = load i32, ptr %symbol_s12219, !range !13
  %t21 = add i32 0, 255
  %t22 = icmp sle i32 %t20, %t21
  %t23 = zext i1 %t22 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L339, label %L340  ; IF expression condition
L339:
  %t25 = add i32 0, 9
  br label %L341
L341:
  br label %L335
L340:
  ; -- condition of arm #3
  %t26 = load i32, ptr %symbol_s12219, !range !13
  %t27 = add i32 0, 279
  %t28 = icmp sle i32 %t26, %t27
  %t29 = zext i1 %t28 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L342, label %L343  ; IF expression condition
L342:
  %t31 = add i32 0, 7
  br label %L344
L344:
  br label %L335
L343:
  %t32 = add i32 0, 8
  br label %L345
L345:
  br label %L335
L335:
  %t33 = phi i32 [ %t19, %L338 ], [ %t25, %L341 ], [ %t31, %L344 ], [ %t32, %L345 ]
  %t34 = getelementptr i32, ptr %t5, i32 %t13
  store i32 %t33, ptr %t34
  br label %L333
L333:
  %t35 = icmp eq i32 %t11, 287
  br i1 %t35, label %L334, label %L346  ; -> loop.exit / loop.inc
L346:
  %t36 = add nsw i32 %t11, 1
  store i32 %t36, ptr %t8
  br label %L332
L334:
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 0, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 287, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.46 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.46
  %a1.last.addr.48 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.48
  %t50 = sext i32 %a1.first to i64
  %t51 = sext i32 %a1.last to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = mul i64 %t55, 4
  %a.block.bytes = add i64 %t56, 8  ; bounds and elements together
  %a.bounds.58 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.59 = getelementptr i8, ptr %a.bounds.58, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.58, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.59, ptr %a.data, i64 %t56, i1 false)
  %fat.data.60 = insertvalue {ptr, ptr} undef, ptr %a.data.59, 0
  %fat.61 = insertvalue {ptr, ptr} %fat.data.60, ptr %a.bounds.58, 1
  ret {ptr, ptr} %fat.61
}

  ; [sparrow-deflate.adb:268:4]
  ; CONST Fixed_Litlen_Length : ptr
@sparrow__deflate__fixed_litlen_length = global [288 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:269:4]
  ; CONST Fixed_Distance_Length : ptr
@sparrow__deflate__fixed_distance_length = global [30 x i32] zeroinitializer, align 4

; ============================================================
; FUNCTION Codes_Of
  ; [sparrow-deflate.adb:271:4]
; ============================================================
define {ptr, ptr} @sparrow__deflate__codes_of_s3462970574({ptr, ptr} %p0) {
entry:
  %lengths_s12071 = alloca {ptr, ptr}
  %result_s12072 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store {ptr, ptr} %p0, ptr %lengths_s12071
  ; [sparrow-deflate.adb:273:7]
  ; VAR Result : {ptr, ptr}
  %t6 = load {ptr, ptr}, ptr %lengths_s12071
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t11 = load {ptr, ptr}, ptr %lengths_s12071
  %a.bounds.12 = extractvalue {ptr, ptr} %t11, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.12, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = icmp slt i32 %a1.first, 0
  %t18 = icmp sgt i32 %a1.last, 2147483647
  %t19 = or i1 %t17, %t18
  %t20 = icmp sle i32 %a1.first, %a1.last
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L349, label %L350, !prof !0
L349:
  br label %L351
L351:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; index range not compatible with index subtype
  unreachable
L350:
  %t23 = sext i32 %a1.first to i64
  %t24 = sext i32 %a1.last to i64
  %t25 = sub i64 %t24, %t23
  %t26 = add i64 %t25, 1
  %t27 = icmp sgt i64 %t23, %t24
  %t28 = select i1 %t27, i64 0, i64 %t26
  %t29 = mul i64 %t28, 4
  %t30 = icmp ugt i64 %t29, 2147483647
  br i1 %t30, label %L352, label %L353, !prof !0
L352:
  br label %L354
L354:
  %t31 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t31)  ; array object size exceeds INTEGER range
  unreachable
L353:
  %stack.now.32 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.33 = ptrtoint ptr %stack.now.32 to i64
  %frame.reaches = sub i64 %stack.now.addr.33, %t29  ; where this frame reaches
  %stack.floor.35 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.36 = icmp ugt i64 %frame.reaches, %stack.floor.35
  br i1 %stack.fits.36, label %L356, label %L355, !prof !1  ; stack extent probe
L355:
  call void @__ada_stack_check(i64 %t29)  ; storage exhaustion check
  br label %L356
L356:
  %t37 = alloca i8, i64 %t29, align 16  ; dynamic uninit array
  call void asm sideeffect "", "r"(ptr %t37)
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.39
  %a1.last.addr.40 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.40
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t37, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  store {ptr, ptr} %fat, ptr %result_s12072
  ; [sparrow-deflate.adb:275:7]
  ; CALL Make_Codes
  ; apply Make_Codes (procedure)
  %t43 = load {ptr, ptr}, ptr %lengths_s12071
  call void @sparrow__deflate__make_codes_s2357489256({ptr, ptr} %t43, ptr %result_s12072)
  ; [sparrow-deflate.adb:276:7]
  ; RETURN from Codes_Of
  %t45 = load {ptr, ptr}, ptr %result_s12072
  %a.data = extractvalue {ptr, ptr} %t45, 0
  %a.bounds.47 = extractvalue {ptr, ptr} %t45, 1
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
  %t58 = mul i64 %t57, 4
  %a.block.bytes = add i64 %t58, 8  ; bounds and elements together
  %a.bounds.60 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.61 = getelementptr i8, ptr %a.bounds.60, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.60, ptr %a.bounds.47, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.61, ptr %a.data, i64 %t58, i1 false)
  %fat.data.62 = insertvalue {ptr, ptr} undef, ptr %a.data.61, 0
  %fat.63 = insertvalue {ptr, ptr} %fat.data.62, ptr %a.bounds.60, 1
  ret {ptr, ptr} %fat.63
}

  ; [sparrow-deflate.adb:279:4]
  ; CONST Fixed_Litlen_Code : ptr
@sparrow__deflate__fixed_litlen_code = global [288 x i32] zeroinitializer, align 4
  ; [sparrow-deflate.adb:280:4]
  ; CONST Fixed_Distance_Code : ptr
@sparrow__deflate__fixed_distance_code = global [30 x i32] zeroinitializer, align 4

; ============================================================
; PROCEDURE Put
  ; [sparrow-deflate.adb:292:4]
; ============================================================
define void @sparrow__deflate__put_s3583677245(ptr nonnull noalias nocapture dereferenceable(17) %p0, ptr nonnull noalias nocapture %p1, i32 %p2, i32 %p3) {
entry:
  %value_s12079 = alloca i32
  %width_s12080 = alloca i32
  %total_s12081 = alloca i32
  %pending_s12082 = alloca i32
  %into_s12077 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12078 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store i32 %p2, ptr %value_s12079
  store i32 %p3, ptr %width_s12080
  ; [sparrow-deflate.adb:294:7]
  ; CONST Total : i32
  %t6 = getelementptr i8, ptr %into_s12077, i64 8  ; field
  %t7 = load i32, ptr %t6  ; .Count
  %t8 = load i32, ptr %width_s12080, !range !13
  %t10 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t8)
  %t11 = extractvalue {i32, i1} %t10, 0
  %t12 = extractvalue {i32, i1} %t10, 1
  br i1 %t12, label %L359, label %L360, !prof !0
L359:
  br label %L361
L361:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; arithmetic overflow
  unreachable
L360:
  store i32 %t11, ptr %total_s12081
  ; [sparrow-deflate.adb:295:7]
  ; VAR Pending : i32
  %t14 = load i32, ptr %total_s12081, !range !13
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t14, ptr %pending_s12082
  ; [sparrow-deflate.adb:297:7]
  ; ASSIGN .Bits :=
  %t16 = getelementptr i8, ptr %into_s12077, i64 0  ; field
  %t18 = getelementptr i8, ptr %into_s12077, i64 0  ; field
  %t19 = load i64, ptr %t18  ; .Bits
  ; apply Shift_Left (function)
  ; apply Unsigned_64 (type conversion)
  %t20 = load i32, ptr %value_s12079
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t21 = zext i32 %t20 to i64
  %t23 = getelementptr i8, ptr %into_s12077, i64 8  ; field
  %t24 = load i32, ptr %t23  ; .Count
  %t25 = call i64 @interfaces__shift_left_s2218569712(i64 %t21, i32 %t24)
  %t26 = or i64 %t19, %t25
  store i64 %t26, ptr %t16  ; assignment
  ; [sparrow-deflate.adb:298:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L362
  ; -- loop header (L362)
L362:
  ; -- WHILE condition
  %t28 = load i32, ptr %pending_s12082, !range !13
  %t29 = add i32 0, 8
  %t30 = icmp sge i32 %t28, %t29
  %t31 = zext i1 %t30 to i8
  %t32 = icmp ne i8 %t31, 0
  br i1 %t32, label %L363, label %L364  ; WHILE cond -> body/exit
  ; -- loop body (L363)
L363:
  ; [sparrow-deflate.adb:299:10]
  ; IF statement
  ; -- evaluate condition
  %t34 = getelementptr i8, ptr %into_s12077, i64 12  ; field
  %t35 = load i32, ptr %t34  ; .Next
  %t37 = load {ptr, ptr}, ptr %output_s12078
  %a.bounds = extractvalue {ptr, ptr} %t37, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t41 = icmp sle i32 %t35, %a1.last
  %t42 = zext i1 %t41 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L366, label %L367  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L366:
  ; [sparrow-deflate.adb:300:13]
  ; ASSIGN indexed/slice :=
  %t44 = load {ptr, ptr}, ptr %output_s12078
  %a.data = extractvalue {ptr, ptr} %t44, 0
  %a.bounds.46 = extractvalue {ptr, ptr} %t44, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.49 = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last.50 = load i32, ptr %a1.last.addr.49
  %t52 = getelementptr i8, ptr %into_s12077, i64 12  ; field
  %t53 = load i32, ptr %t52  ; .Next
  %a.last = sext i32 %t53 to i64
  %t55 = sext i32 %a1.first to i64
  %t56 = sext i32 %a1.last.50 to i64
  %index.offset = sub i64 %a.last, %t55  ; index - first
  %t58 = sub i64 %t56, %t55
  %t59 = add i64 %t58, 1
  %t60 = icmp slt i64 %t59, 1
  %index.room = select i1 %t60, i64 0, i64 %t59  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L368, label %L369, !prof !0
L368:
  br label %L361  ; index check failed
L369:
  %t63 = sext i32 %t53 to i64
  %t64 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t63, %t64  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t69 = getelementptr i8, ptr %into_s12077, i64 0  ; field
  %t70 = load i64, ptr %t69  ; .Bits
  %t71 = add i32 0, 255
  %t73 = sext i32 %t71 to i64
  %t72 = and i64 %t70, %t73
  %t74 = icmp ult i64 %t72, 0
  br i1 %t74, label %L372, label %L370, !prof !0
L370:
  %t75 = icmp ugt i64 %t72, 255
  br i1 %t75, label %L372, label %L371, !prof !0
L372:
  br label %L361  ; 'VAL
L371:
  %t76 = trunc i64 %t72 to i8
  %t79 = zext i8 %t76 to i32
  %t80 = icmp sge i32 %t79, 0
  %t81 = icmp sle i32 %t79, 255
  %t82 = and i1 %t80, %t81
  br i1 %t82, label %L374, label %L373, !prof !1
L373:
  br label %L361  ; bound check
L374:
  store i8 %t76, ptr %a.elt.addr  ; assignment
  ; [sparrow-deflate.adb:301:13]
  ; ASSIGN .Next :=
  %t84 = getelementptr i8, ptr %into_s12077, i64 12  ; field
  %t86 = getelementptr i8, ptr %into_s12077, i64 12  ; field
  %t87 = load i32, ptr %t86  ; .Next
  %t88 = add i32 0, 1
  %t90 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t87, i32 %t88)
  %t91 = extractvalue {i32, i1} %t90, 0
  %t92 = extractvalue {i32, i1} %t90, 1
  br i1 %t92, label %L375, label %L376, !prof !0
L375:
  br label %L361  ; arithmetic overflow
L376:
  %t95 = icmp sge i32 %t91, 1
  %t96 = icmp sle i32 %t91, 2147483647
  %t97 = and i1 %t95, %t96
  br i1 %t97, label %L378, label %L377, !prof !1
L377:
  br label %L361  ; bound check
L378:
  store i32 %t91, ptr %t84  ; assignment
  br label %L365
L367:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:303:13]
  ; ASSIGN .Full :=
  %t99 = getelementptr i8, ptr %into_s12077, i64 16  ; field
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %t99  ; assignment
  br label %L365
  ; -- END IF
L365:
  ; [sparrow-deflate.adb:305:10]
  ; ASSIGN .Bits :=
  %t102 = getelementptr i8, ptr %into_s12077, i64 0  ; field
  ; apply Shift_Right (function)
  %t104 = getelementptr i8, ptr %into_s12077, i64 0  ; field
  %t105 = load i64, ptr %t104  ; .Bits
  %t106 = add i32 0, 8
  %t109 = icmp sge i32 %t106, 0
  %t110 = icmp sle i32 %t106, 2147483647
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L380, label %L379, !prof !1
L379:
  br label %L361  ; bound check
L380:
  %t112 = call i64 @interfaces__shift_right_s2218569712(i64 %t105, i32 %t106)
  ; bound check omitted: the operands confine the value to Unsigned_64
  store i64 %t112, ptr %t102  ; assignment
  ; [sparrow-deflate.adb:306:10]
  ; ASSIGN Pending :=
  %t113 = load i32, ptr %pending_s12082, !range !13
  %t114 = add i32 0, 8
  %t116 = sub nsw i32 %t113, %t114  ; wrapping here is erroneous or impossible
  %t120 = icmp sge i32 %t116, 0
  %t121 = icmp sle i32 %t116, 2147483647
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L382, label %L381, !prof !1
L381:
  br label %L361  ; bound check
L382:
  store i32 %t116, ptr %pending_s12082  ; assignment
  ; -- back to loop header
  br label %L362
  ; -- END LOOP (L364)
L364:
  ; [sparrow-deflate.adb:308:7]
  ; ASSIGN .Count :=
  %t124 = getelementptr i8, ptr %into_s12077, i64 8  ; field
  %t125 = load i32, ptr %pending_s12082, !range !13
  %t128 = icmp sge i32 %t125, 0
  %t129 = icmp sle i32 %t125, 7
  %t130 = and i1 %t128, %t129
  br i1 %t130, label %L384, label %L383, !prof !1
L383:
  br label %L361  ; bound check
L384:
  store i32 %t125, ptr %t124  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Align
  ; [sparrow-deflate.adb:312:4]
; ============================================================
define void @sparrow__deflate__align_s4269016510(ptr nonnull noalias nocapture dereferenceable(17) %p0, ptr nonnull noalias nocapture %p1) {
entry:
  %into_s12084 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12085 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-deflate.adb:315:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %into_s12084, i64 8  ; field
  %t7 = load i32, ptr %t6  ; .Count
  %t8 = add i32 0, 0
  %t9 = icmp sgt i32 %t7, %t8
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L388, label %L389  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L388:
  ; [sparrow-deflate.adb:316:10]
  ; CALL Put
  ; apply Put (procedure)
  %t14 = add i32 0, 0
  %t17 = icmp uge i32 %t14, 0
  %t18 = icmp sge i32 %t14, 0
  %t19 = and i1 %t18, %t17
  %t20 = icmp ule i32 %t14, 4294967295
  %t21 = and i1 %t19, %t20
  br i1 %t21, label %L391, label %L390, !prof !1
L390:
  br label %L392
L392:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; bound check
  unreachable
L391:
  %t23 = add i32 0, 8
  %t25 = getelementptr i8, ptr %into_s12084, i64 8  ; field
  %t26 = load i32, ptr %t25  ; .Count
  %t28 = sub nsw i32 %t23, %t26  ; wrapping here is erroneous or impossible
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12084, ptr %output_s12085, i32 %t14, i32 %t28)
  br label %L387
L389:
  br label %L387
  ; -- END IF
L387:
  ret void
}


; ============================================================
; PROCEDURE Put_Stored
  ; [sparrow-deflate.adb:325:4]
; ============================================================
define void @sparrow__deflate__put_stored_s3549704773(ptr nonnull noalias nocapture dereferenceable(17) %p0, ptr nonnull noalias nocapture %p1, {ptr, ptr} %p2, i8 %p3) {
entry:
  %data_s12093 = alloca {ptr, ptr}
  %final_s12094 = alloca i8
  %start_s12095 = alloca i32
  %size_s12096 = alloca i32
  %last_s12097 = alloca i8, align 4
  %index_s12098 = alloca i32  ; loop parameter
  %into_s12091 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %output_s12092 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  store {ptr, ptr} %p2, ptr %data_s12093
  store i8 %p3, ptr %final_s12094
  ; [sparrow-deflate.adb:328:7]
  ; VAR Start : i32
  %t6 = load {ptr, ptr}, ptr %data_s12093
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %start_s12095
  ; [sparrow-deflate.adb:330:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L395
  ; -- loop header (L395)
L395:
  br label %L396
  ; -- loop body (L396)
L396:
  ; [sparrow-deflate.adb:331:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:332:13]
  ; CONST Size : i32
  %t13 = load {ptr, ptr}, ptr %data_s12093
  %a.bounds.14 = extractvalue {ptr, ptr} %t13, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.14, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load i32, ptr %start_s12095, !range !15
  %t19 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t17)
  %t20 = extractvalue {i32, i1} %t19, 0
  %t21 = extractvalue {i32, i1} %t19, 1
  br i1 %t21, label %L398, label %L399, !prof !0
L398:
  br label %L400
L400:
  %t22 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t22)  ; arithmetic overflow
  unreachable
L399:
  %t23 = add i32 0, 1
  %t25 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t20, i32 %t23)
  %t26 = extractvalue {i32, i1} %t25, 0
  %t27 = extractvalue {i32, i1} %t25, 1
  br i1 %t27, label %L401, label %L402, !prof !0
L401:
  br label %L400  ; arithmetic overflow
L402:
  %t28 = add i32 0, 65535
  %t29 = icmp slt i32 %t26, %t28
  %t11 = select i1 %t29, i32 %t26, i32 %t28  ; 'MIN
  %t32 = icmp sge i32 %t11, 0
  %t33 = icmp sle i32 %t11, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L404, label %L403, !prof !1
L403:
  br label %L400  ; bound check
L404:
  store i32 %t11, ptr %size_s12096
  ; [sparrow-deflate.adb:333:13]
  ; CONST Last : i8
  %t35 = load i32, ptr %size_s12096, !range !13
  %t37 = load {ptr, ptr}, ptr %data_s12093
  %a.bounds.38 = extractvalue {ptr, ptr} %t37, 1
  %a1.last.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.40 = load i32, ptr %a1.last.addr.39
  %t41 = load i32, ptr %start_s12095, !range !15
  %t43 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.40, i32 %t41)
  %t44 = extractvalue {i32, i1} %t43, 0
  %t45 = extractvalue {i32, i1} %t43, 1
  br i1 %t45, label %L405, label %L406, !prof !0
L405:
  br label %L400  ; arithmetic overflow
L406:
  %t46 = add i32 0, 1
  %t48 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t44, i32 %t46)
  %t49 = extractvalue {i32, i1} %t48, 0
  %t50 = extractvalue {i32, i1} %t48, 1
  br i1 %t50, label %L407, label %L408, !prof !0
L407:
  br label %L400  ; arithmetic overflow
L408:
  %t51 = icmp eq i32 %t35, %t49
  %t52 = zext i1 %t51 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t52, ptr %last_s12097
  ; [sparrow-deflate.adb:335:13]
  ; CALL Put
  ; apply Put (procedure)
  ; [sparrow-deflate.adb:335:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t55 = load i8, ptr %final_s12094, !range !16
  %t56 = icmp ne i8 %t55, 0
  br label %Landthen_check412
Landthen_check412:
  br i1 %t56, label %Landthen_right410, label %Landthen_done411
Landthen_right410:
  %t57 = load i8, ptr %last_s12097, !range !16
  %t58 = icmp ne i8 %t57, 0
  br label %Landthen_merge413
Landthen_merge413:
  br label %Landthen_done411
Landthen_done411:
  %t59 = phi i1 [ false, %Landthen_check412 ], [ %t58, %Landthen_merge413 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L414, label %L415  ; IF expression condition
L414:
  %t62 = add i32 0, 1
  br label %L416
L416:
  br label %L409
L415:
  %t63 = add i32 0, 0
  br label %L417
L417:
  br label %L409
L409:
  %t64 = phi i32 [ %t62, %L416 ], [ %t63, %L417 ]
  %t67 = icmp uge i32 %t64, 0
  %t68 = icmp sge i32 %t64, 0
  %t69 = and i1 %t68, %t67
  %t70 = icmp ule i32 %t64, 4294967295
  %t71 = and i1 %t69, %t70
  br i1 %t71, label %L419, label %L418, !prof !1
L418:
  br label %L400  ; bound check
L419:
  %t72 = add i32 0, 1
  %t75 = icmp sge i32 %t72, 0
  %t76 = icmp sle i32 %t72, 2147483647
  %t77 = and i1 %t75, %t76
  br i1 %t77, label %L421, label %L420, !prof !1
L420:
  br label %L400  ; bound check
L421:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12091, ptr %output_s12092, i32 %t64, i32 %t72)
  ; [sparrow-deflate.adb:336:13]
  ; CALL Put
  ; apply Put (procedure)
  %t80 = add i32 0, 0
  %t83 = icmp uge i32 %t80, 0
  %t84 = icmp sge i32 %t80, 0
  %t85 = and i1 %t84, %t83
  %t86 = icmp ule i32 %t80, 4294967295
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L423, label %L422, !prof !1
L422:
  br label %L400  ; bound check
L423:
  %t88 = add i32 0, 2
  %t91 = icmp sge i32 %t88, 0
  %t92 = icmp sle i32 %t88, 2147483647
  %t93 = and i1 %t91, %t92
  br i1 %t93, label %L425, label %L424, !prof !1
L424:
  br label %L400  ; bound check
L425:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12091, ptr %output_s12092, i32 %t80, i32 %t88)
  ; [sparrow-deflate.adb:337:13]
  ; CALL Align
  ; apply Align (procedure)
  call void @sparrow__deflate__align_s4269016510(ptr %into_s12091, ptr %output_s12092)
  ; [sparrow-deflate.adb:338:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t98 = load i32, ptr %size_s12096, !range !13
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t99 = add i32 0, 16
  %t102 = icmp sge i32 %t99, 0
  %t103 = icmp sle i32 %t99, 2147483647
  %t104 = and i1 %t102, %t103
  br i1 %t104, label %L427, label %L426, !prof !1
L426:
  br label %L400  ; bound check
L427:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12091, ptr %output_s12092, i32 %t98, i32 %t99)
  ; [sparrow-deflate.adb:339:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t107 = load i32, ptr %size_s12096, !range !13
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t108 = add i32 0, 65535
  %t109 = xor i32 %t107, %t108
  %t110 = add i32 0, 16
  %t113 = icmp sge i32 %t110, 0
  %t114 = icmp sle i32 %t110, 2147483647
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L429, label %L428, !prof !1
L428:
  br label %L400  ; bound check
L429:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12091, ptr %output_s12092, i32 %t109, i32 %t110)
  ; [sparrow-deflate.adb:340:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t116 = load i32, ptr %start_s12095, !range !15
  %t117 = load i32, ptr %start_s12095, !range !15
  %t118 = load i32, ptr %size_s12096, !range !13
  %t120 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t117, i32 %t118)
  %t121 = extractvalue {i32, i1} %t120, 0
  %t122 = extractvalue {i32, i1} %t120, 1
  br i1 %t122, label %L430, label %L431, !prof !0
L430:
  br label %L400  ; arithmetic overflow
L431:
  %t123 = add i32 0, 1
  %t125 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t121, i32 %t123)
  %t126 = extractvalue {i32, i1} %t125, 0
  %t127 = extractvalue {i32, i1} %t125, 1
  br i1 %t127, label %L432, label %L433, !prof !0
L432:
  br label %L400  ; arithmetic overflow
L433:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t116, %t126
  br i1 %Index.range.null, label %L437, label %L434, !prof !5  ; -> loop.exit / loop.init
L434:
  store i32 %t116, ptr %index_s12098
  %iteration.mark.129 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L435
L435:
  %t130 = load i32, ptr %index_s12098
  ; [sparrow-deflate.adb:341:16]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t132 = getelementptr i8, ptr %into_s12091, i64 16  ; field
  %t133 = load i8, ptr %t132  ; .Full
  %t134 = icmp ne i8 %t133, 0
  br i1 %t134, label %L437, label %L438
L438:
  ; [sparrow-deflate.adb:342:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Data (symbol)
  %t138 = load {ptr, ptr}, ptr %data_s12093
  %a.data = extractvalue {ptr, ptr} %t138, 0
  %a.bounds.140 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.141 = getelementptr inbounds i32, ptr %a.bounds.140, i32 0
  %a1.first.142 = load i32, ptr %a1.first.addr.141
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.140, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = load i32, ptr %index_s12098, !range !15
  %a.last = sext i32 %t145 to i64
  %t147 = sext i32 %a1.first.142 to i64
  %t148 = sext i32 %a1.last.144 to i64
  %index.offset = sub i64 %a.last, %t147  ; index - first
  %t150 = sub i64 %t148, %t147
  %t151 = add i64 %t150, 1
  %t152 = icmp slt i64 %t151, 1
  %index.room = select i1 %t152, i64 0, i64 %t151  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L439, label %L440, !prof !0
L439:
  br label %L400  ; index check failed
L440:
  %t155 = sext i32 %t145 to i64
  %t156 = sext i32 %a1.first.142 to i64
  %elt.offset = sub nsw i64 %t155, %t156  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t160 = zext i8 %a.elt to i32
  %t163 = icmp uge i32 %t160, 0
  %t164 = icmp sge i32 %t160, 0
  %t165 = and i1 %t164, %t163
  %t166 = icmp ule i32 %t160, 4294967295
  %t167 = and i1 %t165, %t166
  br i1 %t167, label %L442, label %L441, !prof !1
L441:
  br label %L400  ; bound check
L442:
  %t168 = add i32 0, 8
  %t171 = icmp sge i32 %t168, 0
  %t172 = icmp sle i32 %t168, 2147483647
  %t173 = and i1 %t171, %t172
  br i1 %t173, label %L444, label %L443, !prof !1
L443:
  br label %L400  ; bound check
L444:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12091, ptr %output_s12092, i32 %t160, i32 %t168)
  br label %L436
L436:
  %Index.at.last = icmp eq i32 %t130, %t126
  br i1 %Index.at.last, label %L437, label %L445  ; -> loop.exit / loop.inc
L445:
  %t175 = add nsw i32 %t130, 1
  store i32 %t175, ptr %index_s12098
  br label %L435
L437:
  ; [sparrow-deflate.adb:344:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t176 = load i8, ptr %last_s12097, !range !16
  %t177 = icmp ne i8 %t176, 0
  br label %Lorelse_check448
Lorelse_check448:
  br i1 %t177, label %Lorelse_done447, label %Lorelse_right446
Lorelse_right446:
  %t179 = getelementptr i8, ptr %into_s12091, i64 16  ; field
  %t180 = load i8, ptr %t179  ; .Full
  %t181 = icmp ne i8 %t180, 0
  br label %Lorelse_merge449
Lorelse_merge449:
  br label %Lorelse_done447
Lorelse_done447:
  %t182 = phi i1 [ true, %Lorelse_check448 ], [ %t181, %Lorelse_merge449 ]
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br i1 %t184, label %L451, label %L450
L451:
  br label %L397
L450:
  ; [sparrow-deflate.adb:345:13]
  ; ASSIGN Start :=
  %t185 = load i32, ptr %start_s12095, !range !15
  %t186 = load i32, ptr %size_s12096, !range !13
  %t188 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t185, i32 %t186)
  %t189 = extractvalue {i32, i1} %t188, 0
  %t190 = extractvalue {i32, i1} %t188, 1
  br i1 %t190, label %L452, label %L453, !prof !0
L452:
  br label %L400  ; arithmetic overflow
L453:
  %t194 = icmp sge i32 %t189, 1
  %t195 = icmp sle i32 %t189, 2147483647
  %t196 = and i1 %t194, %t195
  br i1 %t196, label %L455, label %L454, !prof !1
L454:
  br label %L400  ; bound check
L455:
  store i32 %t189, ptr %start_s12095  ; assignment
  ; -- back to loop header
  br label %L395
  ; -- END LOOP (L397)
L397:
  ret void
}


; ============================================================
; PROCEDURE Put_Block
  ; [sparrow-deflate.adb:351:4]
; ============================================================
define void @sparrow__deflate__put_block_s3756447709(ptr nonnull readonly dereferenceable(262144) %p0, i32 %p1, {ptr, ptr} %p2, i8 %p3, ptr nonnull dereferenceable(17) %p4, ptr nonnull %p5) {
entry:
  %__frame_base = alloca i8, i64 267344, align 16
  %data_s12102 = alloca {ptr, ptr}
  %final_s12103 = alloca i8
  %litlen_count_s12106 = getelementptr i8, ptr %__frame_base, i64 262192  ; Litlen_Count in the activation record
  %distance_count_s12107 = getelementptr i8, ptr %__frame_base, i64 263336  ; Distance_Count in the activation record
  %litlen_length_s12108 = getelementptr i8, ptr %__frame_base, i64 263456  ; Litlen_Length in the activation record
  %distance_length_s12109 = getelementptr i8, ptr %__frame_base, i64 264600  ; Distance_Length in the activation record
  %litlen_code_s12110 = alloca [286 x i32]
  %distance_code_of_s12111 = alloca [30 x i32]
  %run_symbol_s12113 = getelementptr i8, ptr %__frame_base, i64 264720  ; Run_Symbol in the activation record
  %run_extra_s12114 = getelementptr i8, ptr %__frame_base, i64 265984  ; Run_Extra in the activation record
  %runs_s12115 = getelementptr i8, ptr %__frame_base, i64 267248  ; Runs in the activation record
  %lengths_count_s12116 = getelementptr i8, ptr %__frame_base, i64 267256  ; Lengths_Count in the activation record
  %lengths_length_s12117 = alloca [19 x i32]
  %lengths_code_s12118 = alloca [19 x i32]
  %litlen_total_s12119 = getelementptr i8, ptr %__frame_base, i64 267332  ; Litlen_Total in the activation record
  %distance_total_s12120 = alloca i32
  %order_total_s12121 = alloca i32
  %kind_s12122 = alloca i8
  %index_s12146 = alloca i32  ; loop parameter
  %match_s12147 = alloca i32
  %symbol_s12148 = alloca i32
  %t202 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t215 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %total_s12149 = alloca i32
  %index_s12152 = alloca i32
  %length_s12153 = alloca i32
  %run_s12154 = alloca i32
  %times_s12155 = alloca i32  ; loop parameter
  %t483 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %dynamic_cost_s12156 = alloca i64
  %fixed_cost_s12157 = alloca i64
  %stored_cost_s12158 = alloca i64
  %symbol_s12159 = alloca i32  ; loop parameter
  %t749 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t756 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t763 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %index_s12160 = alloca i32  ; loop parameter
  %index_s12161 = alloca i32  ; loop parameter
  %symbol_s12162 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L457, label %L456, !prof !1  ; stack extent probe
L456:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L457
L457:
  ; Frame for nested function access
  %work_s12100 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %count_s12101 = getelementptr i8, ptr %__frame_base, i64 262144
  store i32 %p1, ptr %count_s12101
  store {ptr, ptr} %p2, ptr %data_s12102
  store i8 %p3, ptr %final_s12103
  %into_s12104 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 262152
  store ptr %p4, ptr %t6
  %output_s12105 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  %t7 = getelementptr i8, ptr %__frame_base, i64 262176
  store ptr %p5, ptr %t7
  ; [sparrow-deflate.adb:359:7]
  ; VAR Litlen_Count : ptr
  call void @llvm.memset.p0.i64(ptr %litlen_count_s12106, i8 0, i64 1144, i1 false)  ; aggregate components 0 .. 285
  ; [sparrow-deflate.adb:360:7]
  ; VAR Distance_Count : ptr
  call void @llvm.memset.p0.i64(ptr %distance_count_s12107, i8 0, i64 120, i1 false)  ; aggregate components 0 .. 29
  ; [sparrow-deflate.adb:362:7]
  ; VAR Litlen_Length : ptr
  ; [sparrow-deflate.adb:363:7]
  ; VAR Distance_Length : ptr
  ; [sparrow-deflate.adb:364:7]
  ; VAR Litlen_Code : ptr
  ; [sparrow-deflate.adb:365:7]
  ; VAR Distance_Code_Of : ptr
  ; [sparrow-deflate.adb:368:7]
  ; CONST Max_Runs : i32
  ; [sparrow-deflate.adb:369:7]
  ; VAR Run_Symbol : ptr
  call void @llvm.memset.p0.i64(ptr %run_symbol_s12113, i8 0, i64 1264, i1 false)  ; aggregate components 0 .. 315
  ; [sparrow-deflate.adb:370:7]
  ; VAR Run_Extra : ptr
  call void @llvm.memset.p0.i64(ptr %run_extra_s12114, i8 0, i64 1264, i1 false)  ; aggregate components 0 .. 315
  ; [sparrow-deflate.adb:371:7]
  ; VAR Runs : i32
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t12, ptr %runs_s12115
  ; [sparrow-deflate.adb:372:7]
  ; VAR Lengths_Count : ptr
  call void @llvm.memset.p0.i64(ptr %lengths_count_s12116, i8 0, i64 76, i1 false)  ; aggregate components 0 .. 18
  ; [sparrow-deflate.adb:373:7]
  ; VAR Lengths_Length : ptr
  ; [sparrow-deflate.adb:374:7]
  ; VAR Lengths_Code : ptr
  ; [sparrow-deflate.adb:376:7]
  ; VAR Litlen_Total : i32
  %t14 = add i32 0, 286
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t14, ptr %litlen_total_s12119
  ; [sparrow-deflate.adb:377:7]
  ; VAR Distance_Total : i32
  %t15 = add i32 0, 30
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t15, ptr %distance_total_s12120
  ; [sparrow-deflate.adb:378:7]
  ; VAR Order_Total : i32
  %t16 = add i32 0, 19
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t16, ptr %order_total_s12121
  ; [sparrow-deflate.adb:380:7]
  ; VAR Kind : i8
  store i1 true, ptr @data_cost_s12123.elab  ; Data_Cost body elaborated
  store i1 true, ptr @add_run_s12130.elab  ; Add_Run body elaborated
  store i1 true, ptr @put_symbols_s12133.elab  ; Put_Symbols body elaborated
  ; [sparrow-deflate.adb:450:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t17 = add i32 0, 1
  %t18 = load i32, ptr %count_s12101
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t17, %t18
  br i1 %Index.range.null, label %L461, label %L458, !prof !5  ; -> loop.exit / loop.init
L458:
  store i32 %t17, ptr %index_s12146
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L459
L459:
  %t21 = load i32, ptr %index_s12146
  ; [sparrow-deflate.adb:451:10]
  ; IF statement
  ; -- evaluate condition
  %t23 = getelementptr i8, ptr %work_s12100, i64 196608  ; field
  %t24 = load i32, ptr %index_s12146, !range !13
  %index.below.first = icmp slt i32 %t24, 1
  %index.above.last = icmp sgt i32 %t24, 16384
  %t27 = or i1 %index.below.first, %index.above.last
  br i1 %t27, label %L463, label %L464, !prof !0
L463:
  br label %L465
L465:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; index check failed
  unreachable
L464:
  %t29 = zext i32 %t24 to i64
  %elt.offset = sub nsw i64 %t29, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i16, ptr %t23, i64 %elt.offset  ; &A (I)
  %a.elt = load i16, ptr %a.elt.addr  ; A (I)
  %t33 = add i32 0, 0
  %t35 = zext i16 %a.elt to i32
  %t34 = icmp eq i32 %t35, %t33
  %t36 = zext i1 %t34 to i8
  %t37 = icmp ne i8 %t36, 0
  br i1 %t37, label %L466, label %L467  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L466:
  ; [sparrow-deflate.adb:452:13]
  ; ASSIGN indexed/slice :=
  ; apply NATURAL (type conversion)
  %t40 = getelementptr i8, ptr %work_s12100, i64 229376  ; field
  %t41 = load i32, ptr %index_s12146, !range !13
  %index.below.first.42 = icmp slt i32 %t41, 1
  %index.above.last.43 = icmp sgt i32 %t41, 16384
  %t44 = or i1 %index.below.first.42, %index.above.last.43
  br i1 %t44, label %L468, label %L469, !prof !0
L468:
  br label %L465  ; index check failed
L469:
  %t45 = zext i32 %t41 to i64
  %elt.offset.46 = sub nsw i64 %t45, 1  ; index - A'FIRST
  %a.elt.addr.47 = getelementptr inbounds i16, ptr %t40, i64 %elt.offset.46  ; &A (I)
  %a.elt.48 = load i16, ptr %a.elt.addr.47  ; A (I)
  %t49 = add i32 0, 255
  %t51 = zext i16 %a.elt.48 to i32
  %t50 = and i32 %t51, %t49
  %t52 = and i32 %t50, 65535  ; wrap at the modulus
  %t53 = trunc i32 %t52 to i16
  %t56 = zext i16 %t53 to i32
  %t57 = icmp sge i32 %t56, 0
  %t58 = icmp sle i32 %t56, 2147483647
  %t59 = and i1 %t57, %t58
  br i1 %t59, label %L471, label %L470, !prof !1
L470:
  br label %L465  ; bound check
L471:
  %t60 = zext i16 %t53 to i32
  %index.below.first.61 = icmp slt i32 %t60, 0
  %index.above.last.62 = icmp sgt i32 %t60, 285
  %t63 = or i1 %index.below.first.61, %index.above.last.62
  br i1 %t63, label %L472, label %L473, !prof !0
L472:
  br label %L465  ; index check failed
L473:
  %t64 = zext i32 %t60 to i64
  %a.elt.addr.65 = getelementptr inbounds i32, ptr %litlen_count_s12106, i64 %t64  ; &A (I)
  ; apply Litlen_Count (symbol)
  ; apply NATURAL (type conversion)
  %t68 = getelementptr i8, ptr %work_s12100, i64 229376  ; field
  %t69 = load i32, ptr %index_s12146, !range !13
  %index.below.first.70 = icmp slt i32 %t69, 1
  %index.above.last.71 = icmp sgt i32 %t69, 16384
  %t72 = or i1 %index.below.first.70, %index.above.last.71
  br i1 %t72, label %L474, label %L475, !prof !0
L474:
  br label %L465  ; index check failed
L475:
  %t73 = zext i32 %t69 to i64
  %elt.offset.74 = sub nsw i64 %t73, 1  ; index - A'FIRST
  %a.elt.addr.75 = getelementptr inbounds i16, ptr %t68, i64 %elt.offset.74  ; &A (I)
  %a.elt.76 = load i16, ptr %a.elt.addr.75  ; A (I)
  %t77 = add i32 0, 255
  %t79 = zext i16 %a.elt.76 to i32
  %t78 = and i32 %t79, %t77
  %t80 = and i32 %t78, 65535  ; wrap at the modulus
  %t81 = trunc i32 %t80 to i16
  %t84 = zext i16 %t81 to i32
  %t85 = icmp sge i32 %t84, 0
  %t86 = icmp sle i32 %t84, 2147483647
  %t87 = and i1 %t85, %t86
  br i1 %t87, label %L477, label %L476, !prof !1
L476:
  br label %L465  ; bound check
L477:
  %t88 = zext i16 %t81 to i32
  %index.below.first.89 = icmp slt i32 %t88, 0
  %index.above.last.90 = icmp sgt i32 %t88, 285
  %t91 = or i1 %index.below.first.89, %index.above.last.90
  br i1 %t91, label %L478, label %L479, !prof !0
L478:
  br label %L465  ; index check failed
L479:
  %t92 = zext i32 %t88 to i64
  %a.elt.addr.93 = getelementptr inbounds i32, ptr %litlen_count_s12106, i64 %t92  ; &A (I)
  %a.elt.94 = load i32, ptr %a.elt.addr.93  ; A (I)
  %t95 = add i32 0, 1
  %t97 = add i32 %a.elt.94, %t95
  store i32 %t97, ptr %a.elt.addr.65  ; assignment
  br label %L462
L467:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:455:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:456:16]
  ; CONST Match : i32
  ; apply NATURAL (type conversion)
  %t102 = getelementptr i8, ptr %work_s12100, i64 196608  ; field
  %t103 = load i32, ptr %index_s12146, !range !13
  %index.below.first.104 = icmp slt i32 %t103, 1
  %index.above.last.105 = icmp sgt i32 %t103, 16384
  %t106 = or i1 %index.below.first.104, %index.above.last.105
  br i1 %t106, label %L480, label %L481, !prof !0
L480:
  br label %L465  ; index check failed
L481:
  %t107 = zext i32 %t103 to i64
  %elt.offset.108 = sub nsw i64 %t107, 1  ; index - A'FIRST
  %a.elt.addr.109 = getelementptr inbounds i16, ptr %t102, i64 %elt.offset.108  ; &A (I)
  %a.elt.110 = load i16, ptr %a.elt.addr.109  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  %t111 = zext i16 %a.elt.110 to i32
  %t113 = icmp slt i32 %t111, 258
  %t100 = select i1 %t113, i32 %t111, i32 258  ; 'MIN
  %t114 = icmp sgt i32 3, %t100
  %t98 = select i1 %t114, i32 3, i32 %t100  ; 'MAX
  %t117 = icmp sge i32 %t98, 3
  %t118 = icmp sle i32 %t98, 258
  %t119 = and i1 %t117, %t118
  br i1 %t119, label %L483, label %L482, !prof !1
L482:
  br label %L465  ; bound check
L483:
  store i32 %t98, ptr %match_s12147
  ; [sparrow-deflate.adb:458:16]
  ; CONST Symbol : i32
  ; apply Distance_Code (function)
  %t121 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t124 = getelementptr i8, ptr %work_s12100, i64 229376  ; field
  %t125 = load i32, ptr %index_s12146, !range !13
  %index.below.first.126 = icmp slt i32 %t125, 1
  %index.above.last.127 = icmp sgt i32 %t125, 16384
  %t128 = or i1 %index.below.first.126, %index.above.last.127
  br i1 %t128, label %L484, label %L485, !prof !0
L484:
  br label %L465  ; index check failed
L485:
  %t129 = zext i32 %t125 to i64
  %elt.offset.130 = sub nsw i64 %t129, 1  ; index - A'FIRST
  %a.elt.addr.131 = getelementptr inbounds i16, ptr %t124, i64 %elt.offset.130  ; &A (I)
  %a.elt.132 = load i16, ptr %a.elt.addr.131  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  %t133 = zext i16 %a.elt.132 to i32
  %t135 = icmp slt i32 %t133, 32768
  %t122 = select i1 %t135, i32 %t133, i32 32768  ; 'MIN
  %t136 = icmp sgt i32 %t121, %t122
  %t120 = select i1 %t136, i32 %t121, i32 %t122  ; 'MAX
  %t139 = icmp sge i32 %t120, 1
  %t140 = icmp sle i32 %t120, 32768
  %t141 = and i1 %t139, %t140
  br i1 %t141, label %L487, label %L486, !prof !1
L486:
  br label %L465  ; bound check
L487:
  %t142 = call i32 @sparrow__deflate__distance_code_s2598070833(i32 %t120)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t142, ptr %symbol_s12148
  ; [sparrow-deflate.adb:461:16]
  ; ASSIGN indexed/slice :=
  %t144 = add i32 0, 257
  ; apply Length_Code (symbol)
  %t146 = load i32, ptr %match_s12147, !range !8
  %t147 = zext i32 %t146 to i64
  %elt.offset.148 = sub nsw i64 %t147, 3  ; index - A'FIRST
  %a.elt.addr.149 = getelementptr inbounds i32, ptr @sparrow__deflate__length_code, i64 %elt.offset.148  ; &A (I)
  %a.elt.150 = load i32, ptr %a.elt.addr.149  ; A (I)
  %t152 = add nsw i32 %t144, %a.elt.150  ; wrapping here is erroneous or impossible
  %t153 = zext i32 %t152 to i64
  %a.elt.addr.154 = getelementptr inbounds i32, ptr %litlen_count_s12106, i64 %t153  ; &A (I)
  ; apply Litlen_Count (symbol)
  %t156 = add i32 0, 257
  ; apply Length_Code (symbol)
  %t158 = load i32, ptr %match_s12147, !range !8
  %t159 = zext i32 %t158 to i64
  %elt.offset.160 = sub nsw i64 %t159, 3  ; index - A'FIRST
  %a.elt.addr.161 = getelementptr inbounds i32, ptr @sparrow__deflate__length_code, i64 %elt.offset.160  ; &A (I)
  %a.elt.162 = load i32, ptr %a.elt.addr.161  ; A (I)
  %t164 = add nsw i32 %t156, %a.elt.162  ; wrapping here is erroneous or impossible
  %t165 = zext i32 %t164 to i64
  %a.elt.addr.166 = getelementptr inbounds i32, ptr %litlen_count_s12106, i64 %t165  ; &A (I)
  %a.elt.167 = load i32, ptr %a.elt.addr.166  ; A (I)
  %t168 = add i32 0, 1
  %t170 = add i32 %a.elt.167, %t168
  store i32 %t170, ptr %a.elt.addr.154  ; assignment
  ; [sparrow-deflate.adb:462:16]
  ; ASSIGN indexed/slice :=
  %t172 = load i32, ptr %symbol_s12148, !range !9
  %t173 = zext i32 %t172 to i64
  %a.elt.addr.174 = getelementptr inbounds i32, ptr %distance_count_s12107, i64 %t173  ; &A (I)
  ; apply Distance_Count (symbol)
  %t176 = load i32, ptr %symbol_s12148, !range !9
  %t177 = zext i32 %t176 to i64
  %a.elt.addr.178 = getelementptr inbounds i32, ptr %distance_count_s12107, i64 %t177  ; &A (I)
  %a.elt.179 = load i32, ptr %a.elt.addr.178  ; A (I)
  %t180 = add i32 0, 1
  %t182 = add i32 %a.elt.179, %t180
  store i32 %t182, ptr %a.elt.addr.174  ; assignment
  br label %L462
  ; -- END IF
L462:
  br label %L460
L460:
  %Index.at.last = icmp eq i32 %t21, %t18
  br i1 %Index.at.last, label %L461, label %L488  ; -> loop.exit / loop.inc
L488:
  %t184 = add nsw i32 %t21, 1
  store i32 %t184, ptr %index_s12146
  br label %L459
L461:
  ; [sparrow-deflate.adb:466:7]
  ; ASSIGN indexed/slice :=
  %t187 = zext i32 256 to i64
  %a.elt.addr.188 = getelementptr inbounds i32, ptr %litlen_count_s12106, i64 %t187  ; &A (I)
  %t189 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t189, ptr %a.elt.addr.188  ; assignment
  ; [sparrow-deflate.adb:468:7]
  ; CALL Build_Lengths
  ; apply Build_Lengths (procedure)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %litlen_count_s12106, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %t193 = add i32 0, 15
  %t196 = icmp sge i32 %t193, 0
  %t197 = icmp sle i32 %t193, 15
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L490, label %L489, !prof !1
L489:
  br label %L465  ; bound check
L490:
  %fat.data.200 = insertvalue {ptr, ptr} undef, ptr %litlen_length_s12108, 0
  %fat.201 = insertvalue {ptr, ptr} %fat.data.200, ptr @.bnd2, 1
  store {ptr, ptr} %fat.201, ptr %t202
  call void @sparrow__deflate__build_lengths_s3000954169({ptr, ptr} %fat, i32 %t193, ptr %t202)
  ; [sparrow-deflate.adb:469:7]
  ; CALL Build_Lengths
  ; apply Build_Lengths (procedure)
  %fat.data.204 = insertvalue {ptr, ptr} undef, ptr %distance_count_s12107, 0
  %fat.205 = insertvalue {ptr, ptr} %fat.data.204, ptr @.bnd3, 1
  %t206 = add i32 0, 15
  %t209 = icmp sge i32 %t206, 0
  %t210 = icmp sle i32 %t206, 15
  %t211 = and i1 %t209, %t210
  br i1 %t211, label %L492, label %L491, !prof !1
L491:
  br label %L465  ; bound check
L492:
  %fat.data.213 = insertvalue {ptr, ptr} undef, ptr %distance_length_s12109, 0
  %fat.214 = insertvalue {ptr, ptr} %fat.data.213, ptr @.bnd4, 1
  store {ptr, ptr} %fat.214, ptr %t215
  call void @sparrow__deflate__build_lengths_s3000954169({ptr, ptr} %fat.205, i32 %t206, ptr %t215)
  ; [sparrow-deflate.adb:470:7]
  ; LOOP (anonymous)
  %iteration.mark.216 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L493
  ; -- loop header (L493)
L493:
  ; -- WHILE condition
  %t217 = load i32, ptr %litlen_total_s12119
  %t218 = add i32 0, 257
  %t219 = icmp sgt i32 %t217, %t218
  %t220 = zext i1 %t219 to i8
  %t221 = icmp ne i8 %t220, 0
  br label %Landthen_check498
Landthen_check498:
  br i1 %t221, label %Landthen_right496, label %Landthen_done497
Landthen_right496:
  ; apply Litlen_Length (symbol)
  %t223 = load i32, ptr %litlen_total_s12119
  %t224 = add i32 0, 1
  %t226 = sub nsw i32 %t223, %t224  ; wrapping here is erroneous or impossible
  %t227 = zext i32 %t226 to i64
  %a.elt.addr.228 = getelementptr inbounds i32, ptr %litlen_length_s12108, i64 %t227  ; &A (I)
  %a.elt.229 = load i32, ptr %a.elt.addr.228  ; A (I)
  %t230 = add i32 0, 0
  %t231 = icmp eq i32 %a.elt.229, %t230
  %t232 = zext i1 %t231 to i8
  %t233 = icmp ne i8 %t232, 0
  br label %Landthen_merge499
Landthen_merge499:
  br label %Landthen_done497
Landthen_done497:
  %t234 = phi i1 [ false, %Landthen_check498 ], [ %t233, %Landthen_merge499 ]
  %t235 = zext i1 %t234 to i8
  %t236 = icmp ne i8 %t235, 0
  br i1 %t236, label %L494, label %L495  ; WHILE cond -> body/exit
  ; -- loop body (L494)
L494:
  ; [sparrow-deflate.adb:471:10]
  ; ASSIGN Litlen_Total :=
  %t237 = load i32, ptr %litlen_total_s12119
  %t238 = add i32 0, 1
  %t240 = sub nsw i32 %t237, %t238  ; wrapping here is erroneous or impossible
  %t244 = icmp sge i32 %t240, 257
  %t245 = icmp sle i32 %t240, 286
  %t246 = and i1 %t244, %t245
  br i1 %t246, label %L501, label %L500, !prof !1
L500:
  br label %L465  ; bound check
L501:
  store i32 %t240, ptr %litlen_total_s12119  ; assignment
  ; -- back to loop header
  br label %L493
  ; -- END LOOP (L495)
L495:
  ; [sparrow-deflate.adb:473:7]
  ; LOOP (anonymous)
  %iteration.mark.247 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L502
  ; -- loop header (L502)
L502:
  ; -- WHILE condition
  %t248 = load i32, ptr %distance_total_s12120, !range !17
  %t249 = add i32 0, 1
  %t250 = icmp sgt i32 %t248, %t249
  %t251 = zext i1 %t250 to i8
  %t252 = icmp ne i8 %t251, 0
  br label %Landthen_check507
Landthen_check507:
  br i1 %t252, label %Landthen_right505, label %Landthen_done506
Landthen_right505:
  ; apply Distance_Length (symbol)
  %t254 = load i32, ptr %distance_total_s12120, !range !17
  %t255 = add i32 0, 1
  %t257 = sub nsw i32 %t254, %t255  ; wrapping here is erroneous or impossible
  %t258 = zext i32 %t257 to i64
  %a.elt.addr.259 = getelementptr inbounds i32, ptr %distance_length_s12109, i64 %t258  ; &A (I)
  %a.elt.260 = load i32, ptr %a.elt.addr.259  ; A (I)
  %t261 = add i32 0, 0
  %t262 = icmp eq i32 %a.elt.260, %t261
  %t263 = zext i1 %t262 to i8
  %t264 = icmp ne i8 %t263, 0
  br label %Landthen_merge508
Landthen_merge508:
  br label %Landthen_done506
Landthen_done506:
  %t265 = phi i1 [ false, %Landthen_check507 ], [ %t264, %Landthen_merge508 ]
  %t266 = zext i1 %t265 to i8
  %t267 = icmp ne i8 %t266, 0
  br i1 %t267, label %L503, label %L504  ; WHILE cond -> body/exit
  ; -- loop body (L503)
L503:
  ; [sparrow-deflate.adb:474:10]
  ; ASSIGN Distance_Total :=
  %t268 = load i32, ptr %distance_total_s12120, !range !17
  %t269 = add i32 0, 1
  %t271 = sub nsw i32 %t268, %t269  ; wrapping here is erroneous or impossible
  %t275 = icmp sge i32 %t271, 1
  %t276 = icmp sle i32 %t271, 30
  %t277 = and i1 %t275, %t276
  br i1 %t277, label %L510, label %L509, !prof !1
L509:
  br label %L465  ; bound check
L510:
  store i32 %t271, ptr %distance_total_s12120  ; assignment
  ; -- back to loop header
  br label %L502
  ; -- END LOOP (L504)
L504:
  ; [sparrow-deflate.adb:478:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:479:10]
  ; CONST Total : i32
  %t278 = load i32, ptr %litlen_total_s12119
  %t279 = load i32, ptr %distance_total_s12120, !range !17
  %t281 = add nsw i32 %t278, %t279  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t281, ptr %total_s12149
  store i1 true, ptr @length_at_s12150.elab  ; Length_At body elaborated
  ; [sparrow-deflate.adb:483:10]
  ; VAR Index : i32
  %t282 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t282, ptr %index_s12152
  ; [sparrow-deflate.adb:485:10]
  ; LOOP (anonymous)
  %iteration.mark.283 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L511
  ; -- loop header (L511)
L511:
  ; -- WHILE condition
  %t284 = load i32, ptr %index_s12152, !range !13
  %t285 = load i32, ptr %total_s12149, !range !15
  %t286 = icmp slt i32 %t284, %t285
  %t287 = zext i1 %t286 to i8
  %t288 = icmp ne i8 %t287, 0
  br i1 %t288, label %L512, label %L513  ; WHILE cond -> body/exit
  ; -- loop body (L512)
L512:
  ; [sparrow-deflate.adb:486:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:487:16]
  ; CONST Length : i32
  ; apply Length_At (function)
  %t289 = load i32, ptr %index_s12152, !range !13
  %t290 = call i32 @length_at_s12150(ptr %__frame_base, i32 %t289)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t290, ptr %length_s12153
  ; [sparrow-deflate.adb:488:16]
  ; VAR Run : i32
  %t291 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t291, ptr %run_s12154
  ; [sparrow-deflate.adb:490:16]
  ; LOOP (anonymous)
  %iteration.mark.292 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L514
  ; -- loop header (L514)
L514:
  ; -- WHILE condition
  %t293 = load i32, ptr %index_s12152, !range !13
  %t294 = load i32, ptr %run_s12154, !range !15
  %t296 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t293, i32 %t294)
  %t297 = extractvalue {i32, i1} %t296, 0
  %t298 = extractvalue {i32, i1} %t296, 1
  br i1 %t298, label %L517, label %L518, !prof !0
L517:
  br label %L465  ; arithmetic overflow
L518:
  %t299 = load i32, ptr %total_s12149, !range !15
  %t300 = icmp slt i32 %t297, %t299
  %t301 = zext i1 %t300 to i8
  %t302 = icmp ne i8 %t301, 0
  br label %Landthen_check521
Landthen_check521:
  br i1 %t302, label %Landthen_right519, label %Landthen_done520
Landthen_right519:
  ; apply Length_At (function)
  %t303 = load i32, ptr %index_s12152, !range !13
  %t304 = load i32, ptr %run_s12154, !range !15
  %t306 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t303, i32 %t304)
  %t307 = extractvalue {i32, i1} %t306, 0
  %t308 = extractvalue {i32, i1} %t306, 1
  br i1 %t308, label %L522, label %L523, !prof !0
L522:
  br label %L465  ; arithmetic overflow
L523:
  %t309 = call i32 @length_at_s12150(ptr %__frame_base, i32 %t307)
  %t310 = load i32, ptr %length_s12153, !range !11
  %t311 = icmp eq i32 %t309, %t310
  %t312 = zext i1 %t311 to i8
  %t313 = icmp ne i8 %t312, 0
  br label %Landthen_merge524
Landthen_merge524:
  br label %Landthen_done520
Landthen_done520:
  %t314 = phi i1 [ false, %Landthen_check521 ], [ %t313, %Landthen_merge524 ]
  %t315 = zext i1 %t314 to i8
  %t316 = icmp ne i8 %t315, 0
  br label %Landthen_check527
Landthen_check527:
  br i1 %t316, label %Landthen_right525, label %Landthen_done526
Landthen_right525:
  %t317 = load i32, ptr %run_s12154, !range !15
  ; [sparrow-deflate.adb:491:34]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t318 = load i32, ptr %length_s12153, !range !11
  %t319 = add i32 0, 0
  %t320 = icmp eq i32 %t318, %t319
  %t321 = zext i1 %t320 to i8
  %t322 = icmp ne i8 %t321, 0
  br i1 %t322, label %L529, label %L530  ; IF expression condition
L529:
  %t323 = add i32 0, 138
  br label %L531
L531:
  br label %L528
L530:
  %t324 = add i32 0, 7
  br label %L532
L532:
  br label %L528
L528:
  %t325 = phi i32 [ %t323, %L531 ], [ %t324, %L532 ]
  %t326 = icmp slt i32 %t317, %t325
  %t327 = zext i1 %t326 to i8
  %t328 = icmp ne i8 %t327, 0
  br label %Landthen_merge533
Landthen_merge533:
  br label %Landthen_done526
Landthen_done526:
  %t329 = phi i1 [ false, %Landthen_check527 ], [ %t328, %Landthen_merge533 ]
  %t330 = zext i1 %t329 to i8
  %t331 = icmp ne i8 %t330, 0
  br i1 %t331, label %L515, label %L516  ; WHILE cond -> body/exit
  ; -- loop body (L515)
L515:
  ; [sparrow-deflate.adb:493:19]
  ; ASSIGN Run :=
  %t332 = load i32, ptr %run_s12154, !range !15
  %t333 = add i32 0, 1
  %t335 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t332, i32 %t333)
  %t336 = extractvalue {i32, i1} %t335, 0
  %t337 = extractvalue {i32, i1} %t335, 1
  br i1 %t337, label %L534, label %L535, !prof !0
L534:
  br label %L465  ; arithmetic overflow
L535:
  %t341 = icmp sge i32 %t336, 1
  %t342 = icmp sle i32 %t336, 2147483647
  %t343 = and i1 %t341, %t342
  br i1 %t343, label %L537, label %L536, !prof !1
L536:
  br label %L465  ; bound check
L537:
  store i32 %t336, ptr %run_s12154  ; assignment
  ; -- back to loop header
  br label %L514
  ; -- END LOOP (L516)
L516:
  ; [sparrow-deflate.adb:495:16]
  ; IF statement
  ; -- evaluate condition
  %t344 = load i32, ptr %length_s12153, !range !11
  %t345 = add i32 0, 0
  %t346 = icmp eq i32 %t344, %t345
  %t347 = zext i1 %t346 to i8
  %t348 = icmp ne i8 %t347, 0
  br label %Landthen_check541
Landthen_check541:
  br i1 %t348, label %Landthen_right539, label %Landthen_done540
Landthen_right539:
  %t349 = load i32, ptr %run_s12154, !range !15
  %t350 = add i32 0, 11
  %t351 = icmp sge i32 %t349, %t350
  %t352 = zext i1 %t351 to i8
  %t353 = icmp ne i8 %t352, 0
  br label %Landthen_merge542
Landthen_merge542:
  br label %Landthen_done540
Landthen_done540:
  %t354 = phi i1 [ false, %Landthen_check541 ], [ %t353, %Landthen_merge542 ]
  %t355 = zext i1 %t354 to i8
  %t356 = icmp ne i8 %t355, 0
  br i1 %t356, label %L543, label %L544  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L543:
  ; [sparrow-deflate.adb:496:19]
  ; CALL Add_Run
  ; apply Add_Run (procedure)
  %t357 = add i32 0, 18
  %t360 = icmp sge i32 %t357, 0
  %t361 = icmp sle i32 %t357, 18
  %t362 = and i1 %t360, %t361
  br i1 %t362, label %L546, label %L545, !prof !1
L545:
  br label %L465  ; bound check
L546:
  ; apply Unsigned_32 (type conversion)
  %t363 = load i32, ptr %run_s12154, !range !15
  %t364 = add i32 0, 11
  %t366 = sub nsw i32 %t363, %t364  ; wrapping here is erroneous or impossible
  %t369 = icmp uge i32 %t366, 0
  %t370 = icmp sge i32 %t366, 0
  %t371 = and i1 %t370, %t369
  %t372 = icmp ule i32 %t366, 4294967295
  %t373 = and i1 %t371, %t372
  br i1 %t373, label %L548, label %L547, !prof !1
L547:
  br label %L465  ; bound check
L548:
  call void @add_run_s12130(ptr %__frame_base, i32 %t357, i32 %t366)
  br label %L538

  ; -- ELSIF #1
  ; [sparrow-deflate.adb:497:16]
L544:
  %t374 = load i32, ptr %length_s12153, !range !11
  %t375 = add i32 0, 0
  %t376 = icmp eq i32 %t374, %t375
  %t377 = zext i1 %t376 to i8
  %t378 = icmp ne i8 %t377, 0
  br label %Landthen_check551
Landthen_check551:
  br i1 %t378, label %Landthen_right549, label %Landthen_done550
Landthen_right549:
  %t379 = load i32, ptr %run_s12154, !range !15
  %t380 = add i32 0, 3
  %t381 = icmp sge i32 %t379, %t380
  %t382 = zext i1 %t381 to i8
  %t383 = icmp ne i8 %t382, 0
  br label %Landthen_merge552
Landthen_merge552:
  br label %Landthen_done550
Landthen_done550:
  %t384 = phi i1 [ false, %Landthen_check551 ], [ %t383, %Landthen_merge552 ]
  %t385 = zext i1 %t384 to i8
  %t386 = icmp ne i8 %t385, 0
  br i1 %t386, label %L553, label %L554  ; ELSIF cond
L553:
  ; [sparrow-deflate.adb:498:19]
  ; CALL Add_Run
  ; apply Add_Run (procedure)
  %t387 = add i32 0, 17
  %t390 = icmp sge i32 %t387, 0
  %t391 = icmp sle i32 %t387, 18
  %t392 = and i1 %t390, %t391
  br i1 %t392, label %L556, label %L555, !prof !1
L555:
  br label %L465  ; bound check
L556:
  ; apply Unsigned_32 (type conversion)
  %t393 = load i32, ptr %run_s12154, !range !15
  %t394 = add i32 0, 3
  %t396 = sub nsw i32 %t393, %t394  ; wrapping here is erroneous or impossible
  %t399 = icmp uge i32 %t396, 0
  %t400 = icmp sge i32 %t396, 0
  %t401 = and i1 %t400, %t399
  %t402 = icmp ule i32 %t396, 4294967295
  %t403 = and i1 %t401, %t402
  br i1 %t403, label %L558, label %L557, !prof !1
L557:
  br label %L465  ; bound check
L558:
  call void @add_run_s12130(ptr %__frame_base, i32 %t387, i32 %t396)
  br label %L538

  ; -- ELSIF #2
  ; [sparrow-deflate.adb:499:16]
L554:
  %t404 = load i32, ptr %length_s12153, !range !11
  %t405 = add i32 0, 0
  %t406 = icmp ne i32 %t404, %t405
  %t407 = zext i1 %t406 to i8
  %t408 = icmp ne i8 %t407, 0
  br label %Landthen_check561
Landthen_check561:
  br i1 %t408, label %Landthen_right559, label %Landthen_done560
Landthen_right559:
  %t409 = load i32, ptr %run_s12154, !range !15
  %t410 = add i32 0, 4
  %t411 = icmp sge i32 %t409, %t410
  %t412 = zext i1 %t411 to i8
  %t413 = icmp ne i8 %t412, 0
  br label %Landthen_merge562
Landthen_merge562:
  br label %Landthen_done560
Landthen_done560:
  %t414 = phi i1 [ false, %Landthen_check561 ], [ %t413, %Landthen_merge562 ]
  %t415 = zext i1 %t414 to i8
  %t416 = icmp ne i8 %t415, 0
  br i1 %t416, label %L563, label %L564  ; ELSIF cond
L563:
  ; [sparrow-deflate.adb:500:19]
  ; CALL Add_Run
  ; apply Add_Run (procedure)
  %t417 = load i32, ptr %length_s12153, !range !11
  %t418 = add i32 0, 0
  %t421 = icmp uge i32 %t418, 0
  %t422 = icmp sge i32 %t418, 0
  %t423 = and i1 %t422, %t421
  %t424 = icmp ule i32 %t418, 4294967295
  %t425 = and i1 %t423, %t424
  br i1 %t425, label %L566, label %L565, !prof !1
L565:
  br label %L465  ; bound check
L566:
  call void @add_run_s12130(ptr %__frame_base, i32 %t417, i32 %t418)
  ; [sparrow-deflate.adb:501:19]
  ; CALL Add_Run
  ; apply Add_Run (procedure)
  %t426 = add i32 0, 16
  %t429 = icmp sge i32 %t426, 0
  %t430 = icmp sle i32 %t426, 18
  %t431 = and i1 %t429, %t430
  br i1 %t431, label %L568, label %L567, !prof !1
L567:
  br label %L465  ; bound check
L568:
  ; apply Unsigned_32 (type conversion)
  %t432 = load i32, ptr %run_s12154, !range !15
  %t433 = add i32 0, 4
  %t435 = sub nsw i32 %t432, %t433  ; wrapping here is erroneous or impossible
  %t438 = icmp uge i32 %t435, 0
  %t439 = icmp sge i32 %t435, 0
  %t440 = and i1 %t439, %t438
  %t441 = icmp ule i32 %t435, 4294967295
  %t442 = and i1 %t440, %t441
  br i1 %t442, label %L570, label %L569, !prof !1
L569:
  br label %L465  ; bound check
L570:
  call void @add_run_s12130(ptr %__frame_base, i32 %t426, i32 %t435)
  br label %L538
L564:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:503:19]
  ; FOR Times IN  ... LOOP
  ; -- storage for loop parameter Times
  ; -- compute range bounds
  %t443 = add i32 0, 1
  %t444 = load i32, ptr %run_s12154, !range !15
  ; -- loop.entry: no iteration at all if the range is null
  %Times.range.null = icmp sgt i32 %t443, %t444
  br i1 %Times.range.null, label %L574, label %L571, !prof !5  ; -> loop.exit / loop.init
L571:
  store i32 %t443, ptr %times_s12155
  %iteration.mark.446 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L572
L572:
  %t447 = load i32, ptr %times_s12155
  ; [sparrow-deflate.adb:504:22]
  ; CALL Add_Run
  ; apply Add_Run (procedure)
  %t448 = load i32, ptr %length_s12153, !range !11
  %t449 = add i32 0, 0
  %t452 = icmp uge i32 %t449, 0
  %t453 = icmp sge i32 %t449, 0
  %t454 = and i1 %t453, %t452
  %t455 = icmp ule i32 %t449, 4294967295
  %t456 = and i1 %t454, %t455
  br i1 %t456, label %L576, label %L575, !prof !1
L575:
  br label %L465  ; bound check
L576:
  call void @add_run_s12130(ptr %__frame_base, i32 %t448, i32 %t449)
  br label %L573
L573:
  %Times.at.last = icmp eq i32 %t447, %t444
  br i1 %Times.at.last, label %L574, label %L577  ; -> loop.exit / loop.inc
L577:
  %t458 = add nsw i32 %t447, 1
  store i32 %t458, ptr %times_s12155
  br label %L572
L574:
  br label %L538
  ; -- END IF
L538:
  ; [sparrow-deflate.adb:507:16]
  ; ASSIGN Index :=
  %t459 = load i32, ptr %index_s12152, !range !13
  %t460 = load i32, ptr %run_s12154, !range !15
  %t462 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t459, i32 %t460)
  %t463 = extractvalue {i32, i1} %t462, 0
  %t464 = extractvalue {i32, i1} %t462, 1
  br i1 %t464, label %L578, label %L579, !prof !0
L578:
  br label %L465  ; arithmetic overflow
L579:
  %t468 = icmp sge i32 %t463, 0
  %t469 = icmp sle i32 %t463, 2147483647
  %t470 = and i1 %t468, %t469
  br i1 %t470, label %L581, label %L580, !prof !1
L580:
  br label %L465  ; bound check
L581:
  store i32 %t463, ptr %index_s12152  ; assignment
  ; -- back to loop header
  br label %L511
  ; -- END LOOP (L513)
L513:
  ; [sparrow-deflate.adb:511:7]
  ; CALL Build_Lengths
  ; apply Build_Lengths (procedure)
  %fat.data.472 = insertvalue {ptr, ptr} undef, ptr %lengths_count_s12116, 0
  %fat.473 = insertvalue {ptr, ptr} %fat.data.472, ptr @.bnd5, 1
  %t474 = add i32 0, 7
  %t477 = icmp sge i32 %t474, 0
  %t478 = icmp sle i32 %t474, 15
  %t479 = and i1 %t477, %t478
  br i1 %t479, label %L583, label %L582, !prof !1
L582:
  br label %L465  ; bound check
L583:
  %fat.data.481 = insertvalue {ptr, ptr} undef, ptr %lengths_length_s12117, 0
  %fat.482 = insertvalue {ptr, ptr} %fat.data.481, ptr @.bnd6, 1
  store {ptr, ptr} %fat.482, ptr %t483
  call void @sparrow__deflate__build_lengths_s3000954169({ptr, ptr} %fat.473, i32 %t474, ptr %t483)
  ; [sparrow-deflate.adb:512:7]
  ; LOOP (anonymous)
  %iteration.mark.484 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L584
  ; -- loop header (L584)
L584:
  ; -- WHILE condition
  %t485 = load i32, ptr %order_total_s12121, !range !18
  %t486 = add i32 0, 4
  %t487 = icmp sgt i32 %t485, %t486
  %t488 = zext i1 %t487 to i8
  %t489 = icmp ne i8 %t488, 0
  br label %Landthen_check589
Landthen_check589:
  br i1 %t489, label %Landthen_right587, label %Landthen_done588
Landthen_right587:
  ; apply Lengths_Length (symbol)
  ; apply Code_Length_Order (symbol)
  %t492 = load i32, ptr %order_total_s12121, !range !18
  %t493 = add i32 0, 1
  %t495 = sub nsw i32 %t492, %t493  ; wrapping here is erroneous or impossible
  %t496 = zext i32 %t495 to i64
  %a.elt.addr.497 = getelementptr inbounds i32, ptr @sparrow__deflate__code_length_order, i64 %t496  ; &A (I)
  %a.elt.498 = load i32, ptr %a.elt.addr.497  ; A (I)
  %t499 = zext i32 %a.elt.498 to i64
  %a.elt.addr.500 = getelementptr inbounds i32, ptr %lengths_length_s12117, i64 %t499  ; &A (I)
  %a.elt.501 = load i32, ptr %a.elt.addr.500  ; A (I)
  %t502 = add i32 0, 0
  %t503 = icmp eq i32 %a.elt.501, %t502
  %t504 = zext i1 %t503 to i8
  %t505 = icmp ne i8 %t504, 0
  br label %Landthen_merge590
Landthen_merge590:
  br label %Landthen_done588
Landthen_done588:
  %t506 = phi i1 [ false, %Landthen_check589 ], [ %t505, %Landthen_merge590 ]
  %t507 = zext i1 %t506 to i8
  %t508 = icmp ne i8 %t507, 0
  br i1 %t508, label %L585, label %L586  ; WHILE cond -> body/exit
  ; -- loop body (L585)
L585:
  ; [sparrow-deflate.adb:513:10]
  ; ASSIGN Order_Total :=
  %t509 = load i32, ptr %order_total_s12121, !range !18
  %t510 = add i32 0, 1
  %t512 = sub nsw i32 %t509, %t510  ; wrapping here is erroneous or impossible
  %t516 = icmp sge i32 %t512, 4
  %t517 = icmp sle i32 %t512, 19
  %t518 = and i1 %t516, %t517
  br i1 %t518, label %L592, label %L591, !prof !1
L591:
  br label %L465  ; bound check
L592:
  store i32 %t512, ptr %order_total_s12121  ; assignment
  ; -- back to loop header
  br label %L584
  ; -- END LOOP (L586)
L586:
  ; [sparrow-deflate.adb:517:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:518:10]
  ; VAR Dynamic_Cost : i64
  %t519 = add i32 0, 17
  %t520 = add i32 0, 3
  ; apply Unsigned_64 (type conversion)
  %t521 = load i32, ptr %order_total_s12121, !range !18
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t522 = zext i32 %t521 to i64
  %t524 = sext i32 %t520 to i64
  %t525 = mul i64 %t524, %t522
  %t527 = sext i32 %t519 to i64
  %t528 = add i64 %t527, %t525
  ; apply Data_Cost (function)
  %fat.data.530 = insertvalue {ptr, ptr} undef, ptr %litlen_length_s12108, 0
  %fat.531 = insertvalue {ptr, ptr} %fat.data.530, ptr @.bnd7, 1
  %fat.data.533 = insertvalue {ptr, ptr} undef, ptr %distance_length_s12109, 0
  %fat.534 = insertvalue {ptr, ptr} %fat.data.533, ptr @.bnd8, 1
  %t535 = call i64 @data_cost_s12123(ptr %__frame_base, {ptr, ptr} %fat.531, {ptr, ptr} %fat.534)
  %t537 = add i64 %t528, %t535
  %t538 = add i32 0, 2
  ; apply Unsigned_64 (type conversion)
  ; apply Lengths_Count (symbol)
  %t540 = add i32 0, 16
  %t541 = zext i32 %t540 to i64
  %a.elt.addr.542 = getelementptr inbounds i32, ptr %lengths_count_s12116, i64 %t541  ; &A (I)
  %a.elt.543 = load i32, ptr %a.elt.addr.542  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t544 = zext i32 %a.elt.543 to i64
  %t546 = sext i32 %t538 to i64
  %t547 = mul i64 %t546, %t544
  %t549 = add i64 %t537, %t547
  %t550 = add i32 0, 3
  ; apply Unsigned_64 (type conversion)
  ; apply Lengths_Count (symbol)
  %t552 = add i32 0, 17
  %t553 = zext i32 %t552 to i64
  %a.elt.addr.554 = getelementptr inbounds i32, ptr %lengths_count_s12116, i64 %t553  ; &A (I)
  %a.elt.555 = load i32, ptr %a.elt.addr.554  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t556 = zext i32 %a.elt.555 to i64
  %t558 = sext i32 %t550 to i64
  %t559 = mul i64 %t558, %t556
  %t561 = add i64 %t549, %t559
  %t562 = add i32 0, 7
  ; apply Unsigned_64 (type conversion)
  ; apply Lengths_Count (symbol)
  %t564 = add i32 0, 18
  %t565 = zext i32 %t564 to i64
  %a.elt.addr.566 = getelementptr inbounds i32, ptr %lengths_count_s12116, i64 %t565  ; &A (I)
  %a.elt.567 = load i32, ptr %a.elt.addr.566  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t568 = zext i32 %a.elt.567 to i64
  %t570 = sext i32 %t562 to i64
  %t571 = mul i64 %t570, %t568
  %t573 = add i64 %t561, %t571
  store i64 %t573, ptr %dynamic_cost_s12156
  ; [sparrow-deflate.adb:522:10]
  ; CONST Fixed_Cost : i64
  %t574 = add i32 0, 3
  ; apply Data_Cost (function)
  %fat.data.576 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_litlen_length, 0
  %fat.577 = insertvalue {ptr, ptr} %fat.data.576, ptr @.bnd9, 1
  %fat.data.579 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_distance_length, 0
  %fat.580 = insertvalue {ptr, ptr} %fat.data.579, ptr @.bnd10, 1
  %t581 = call i64 @data_cost_s12123(ptr %__frame_base, {ptr, ptr} %fat.577, {ptr, ptr} %fat.580)
  %t583 = sext i32 %t574 to i64
  %t584 = add i64 %t583, %t581
  store i64 %t584, ptr %fixed_cost_s12157
  ; [sparrow-deflate.adb:523:10]
  ; CONST Stored_Cost : i64
  ; apply Unsigned_64 (type conversion)
  %t586 = load {ptr, ptr}, ptr %data_s12102
  %a.bounds = extractvalue {ptr, ptr} %t586, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t592 = sext i32 %a1.first to i64
  %t593 = sext i32 %a1.last to i64
  %t594 = sub i64 %t593, %t592
  %t595 = add i64 %t594, 1
  %t596 = icmp sgt i64 %t592, %t593
  %t597 = select i1 %t596, i64 0, i64 %t595
  %t600 = icmp uge i64 %t597, 0
  %t601 = icmp sge i64 %t597, 0
  %t602 = and i1 %t601, %t600
  %t603 = icmp ule i64 %t597, 18446744073709551615
  %t604 = and i1 %t602, %t603
  br i1 %t604, label %L594, label %L593, !prof !1
L593:
  br label %L465  ; bound check
L594:
  %t605 = add i32 0, 65535
  %t607 = sext i32 %t605 to i64
  %t606 = udiv i64 %t597, %t607
  %t608 = add i32 0, 1
  %t610 = sext i32 %t608 to i64
  %t611 = add i64 %t606, %t610
  %t612 = add i32 0, 48
  %t614 = sext i32 %t612 to i64
  %t615 = mul i64 %t611, %t614
  %t616 = add i32 0, 8
  ; apply Unsigned_64 (type conversion)
  %t618 = load {ptr, ptr}, ptr %data_s12102
  %a.bounds.619 = extractvalue {ptr, ptr} %t618, 1
  %a1.first.addr.620 = getelementptr inbounds i32, ptr %a.bounds.619, i32 0
  %a1.first.621 = load i32, ptr %a1.first.addr.620
  %a1.last.addr.622 = getelementptr inbounds i32, ptr %a.bounds.619, i32 1
  %a1.last.623 = load i32, ptr %a1.last.addr.622
  %t624 = sext i32 %a1.first.621 to i64
  %t625 = sext i32 %a1.last.623 to i64
  %t626 = sub i64 %t625, %t624
  %t627 = add i64 %t626, 1
  %t628 = icmp sgt i64 %t624, %t625
  %t629 = select i1 %t628, i64 0, i64 %t627
  %t632 = icmp uge i64 %t629, 0
  %t633 = icmp sge i64 %t629, 0
  %t634 = and i1 %t633, %t632
  %t635 = icmp ule i64 %t629, 18446744073709551615
  %t636 = and i1 %t634, %t635
  br i1 %t636, label %L596, label %L595, !prof !1
L595:
  br label %L465  ; bound check
L596:
  %t638 = sext i32 %t616 to i64
  %t639 = mul i64 %t638, %t629
  %t641 = add i64 %t615, %t639
  store i64 %t641, ptr %stored_cost_s12158
  ; [sparrow-deflate.adb:526:10]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 0, 18
  br i1 %Symbol.range.null, label %L600, label %L597, !prof !5  ; -> loop.exit / loop.init
L597:
  store i32 0, ptr %symbol_s12159
  %iteration.mark.645 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L598
L598:
  %t646 = load i32, ptr %symbol_s12159
  ; [sparrow-deflate.adb:527:13]
  ; ASSIGN Dynamic_Cost :=
  %t647 = load i64, ptr %dynamic_cost_s12156
  ; apply Unsigned_64 (type conversion)
  ; apply Lengths_Count (symbol)
  %t649 = load i32, ptr %symbol_s12159, !range !19
  %t650 = zext i32 %t649 to i64
  %a.elt.addr.651 = getelementptr inbounds i32, ptr %lengths_count_s12116, i64 %t650  ; &A (I)
  %a.elt.652 = load i32, ptr %a.elt.addr.651  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t653 = zext i32 %a.elt.652 to i64
  ; apply Unsigned_64 (type conversion)
  ; apply Lengths_Length (symbol)
  %t655 = load i32, ptr %symbol_s12159, !range !19
  %t656 = zext i32 %t655 to i64
  %a.elt.addr.657 = getelementptr inbounds i32, ptr %lengths_length_s12117, i64 %t656  ; &A (I)
  %a.elt.658 = load i32, ptr %a.elt.addr.657  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t659 = zext i32 %a.elt.658 to i64
  %t661 = mul i64 %t653, %t659
  %t663 = add i64 %t647, %t661
  store i64 %t663, ptr %dynamic_cost_s12156  ; assignment
  br label %L599
L599:
  %Symbol.at.last = icmp eq i32 %t646, 18
  br i1 %Symbol.at.last, label %L600, label %L601  ; -> loop.exit / loop.inc
L601:
  %t666 = add nsw i32 %t646, 1
  store i32 %t666, ptr %symbol_s12159
  br label %L598
L600:
  ; [sparrow-deflate.adb:529:10]
  ; ASSIGN Kind :=
  ; [sparrow-deflate.adb:529:19]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t667 = load i64, ptr %stored_cost_s12158
  %t668 = load i64, ptr %fixed_cost_s12157
  %t669 = icmp ult i64 %t667, %t668
  %t670 = zext i1 %t669 to i8
  %t671 = icmp ne i8 %t670, 0
  br label %Landthen_check605
Landthen_check605:
  br i1 %t671, label %Landthen_right603, label %Landthen_done604
Landthen_right603:
  %t672 = load i64, ptr %stored_cost_s12158
  %t673 = load i64, ptr %dynamic_cost_s12156
  %t674 = icmp ult i64 %t672, %t673
  %t675 = zext i1 %t674 to i8
  %t676 = icmp ne i8 %t675, 0
  br label %Landthen_merge606
Landthen_merge606:
  br label %Landthen_done604
Landthen_done604:
  %t677 = phi i1 [ false, %Landthen_check605 ], [ %t676, %Landthen_merge606 ]
  %t678 = zext i1 %t677 to i8
  %t679 = icmp ne i8 %t678, 0
  br i1 %t679, label %L607, label %L608  ; IF expression condition
L607:
  br label %L609
L609:
  br label %L602
L608:
  ; -- condition of arm #2
  %t681 = load i64, ptr %fixed_cost_s12157
  %t682 = load i64, ptr %dynamic_cost_s12156
  %t683 = icmp ule i64 %t681, %t682
  %t684 = zext i1 %t683 to i8
  %t685 = icmp ne i8 %t684, 0
  br i1 %t685, label %L610, label %L611  ; IF expression condition
L610:
  br label %L612
L612:
  br label %L602
L611:
  br label %L613
L613:
  br label %L602
L602:
  %t688 = phi i8 [ 0, %L609 ], [ 1, %L612 ], [ 2, %L613 ]
  store i8 %t688, ptr %kind_s12122  ; assignment
  ; [sparrow-deflate.adb:533:7]
  ; CASE statement
  ; -- evaluate selector expression
  %t690 = load i8, ptr %kind_s12122
  ; -- dispatch 3 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t690, label %L614 [ i8 0, label %L615 i8 1, label %L616 i8 2, label %L617 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L615)
L615:
  ; [sparrow-deflate.adb:535:13]
  ; CALL Put_Stored
  ; apply Put_Stored (procedure)
  %t693 = load {ptr, ptr}, ptr %data_s12102
  %t694 = load i8, ptr %final_s12103, !range !16
  call void @sparrow__deflate__put_stored_s3549704773(ptr %into_s12104, ptr %output_s12105, {ptr, ptr} %t693, i8 %t694)
  br label %L614
  ; -- alternative #2 body (L616)
L616:
  ; [sparrow-deflate.adb:537:13]
  ; CALL Put
  ; apply Put (procedure)
  ; [sparrow-deflate.adb:537:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t697 = load i8, ptr %final_s12103, !range !16
  %t698 = icmp ne i8 %t697, 0
  br i1 %t698, label %L619, label %L620  ; IF expression condition
L619:
  %t699 = add i32 0, 1
  br label %L621
L621:
  br label %L618
L620:
  %t700 = add i32 0, 0
  br label %L622
L622:
  br label %L618
L618:
  %t701 = phi i32 [ %t699, %L621 ], [ %t700, %L622 ]
  %t704 = icmp uge i32 %t701, 0
  %t705 = icmp sge i32 %t701, 0
  %t706 = and i1 %t705, %t704
  %t707 = icmp ule i32 %t701, 4294967295
  %t708 = and i1 %t706, %t707
  br i1 %t708, label %L624, label %L623, !prof !1
L623:
  br label %L465  ; bound check
L624:
  %t709 = add i32 0, 1
  %t712 = icmp sge i32 %t709, 0
  %t713 = icmp sle i32 %t709, 2147483647
  %t714 = and i1 %t712, %t713
  br i1 %t714, label %L626, label %L625, !prof !1
L625:
  br label %L465  ; bound check
L626:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t701, i32 %t709)
  ; [sparrow-deflate.adb:538:13]
  ; CALL Put
  ; apply Put (procedure)
  %t717 = add i32 0, 1
  %t720 = icmp uge i32 %t717, 0
  %t721 = icmp sge i32 %t717, 0
  %t722 = and i1 %t721, %t720
  %t723 = icmp ule i32 %t717, 4294967295
  %t724 = and i1 %t722, %t723
  br i1 %t724, label %L628, label %L627, !prof !1
L627:
  br label %L465  ; bound check
L628:
  %t725 = add i32 0, 2
  %t728 = icmp sge i32 %t725, 0
  %t729 = icmp sle i32 %t725, 2147483647
  %t730 = and i1 %t728, %t729
  br i1 %t730, label %L630, label %L629, !prof !1
L629:
  br label %L465  ; bound check
L630:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t717, i32 %t725)
  ; [sparrow-deflate.adb:539:13]
  ; CALL Put_Symbols
  ; apply Put_Symbols (procedure)
  %fat.data.732 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_litlen_code, 0
  %fat.733 = insertvalue {ptr, ptr} %fat.data.732, ptr @.bnd11, 1
  %fat.data.735 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_litlen_length, 0
  %fat.736 = insertvalue {ptr, ptr} %fat.data.735, ptr @.bnd12, 1
  %fat.data.738 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_distance_code, 0
  %fat.739 = insertvalue {ptr, ptr} %fat.data.738, ptr @.bnd13, 1
  %fat.data.741 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_distance_length, 0
  %fat.742 = insertvalue {ptr, ptr} %fat.data.741, ptr @.bnd14, 1
  call void @put_symbols_s12133(ptr %__frame_base, {ptr, ptr} %fat.733, {ptr, ptr} %fat.736, {ptr, ptr} %fat.739, {ptr, ptr} %fat.742)
  br label %L614
  ; -- alternative #3 body (L617)
L617:
  ; [sparrow-deflate.adb:541:13]
  ; CALL Make_Codes
  ; apply Make_Codes (procedure)
  %fat.data.744 = insertvalue {ptr, ptr} undef, ptr %litlen_length_s12108, 0
  %fat.745 = insertvalue {ptr, ptr} %fat.data.744, ptr @.bnd15, 1
  %fat.data.747 = insertvalue {ptr, ptr} undef, ptr %litlen_code_s12110, 0
  %fat.748 = insertvalue {ptr, ptr} %fat.data.747, ptr @.bnd16, 1
  store {ptr, ptr} %fat.748, ptr %t749
  call void @sparrow__deflate__make_codes_s2357489256({ptr, ptr} %fat.745, ptr %t749)
  ; [sparrow-deflate.adb:542:13]
  ; CALL Make_Codes
  ; apply Make_Codes (procedure)
  %fat.data.751 = insertvalue {ptr, ptr} undef, ptr %distance_length_s12109, 0
  %fat.752 = insertvalue {ptr, ptr} %fat.data.751, ptr @.bnd17, 1
  %fat.data.754 = insertvalue {ptr, ptr} undef, ptr %distance_code_of_s12111, 0
  %fat.755 = insertvalue {ptr, ptr} %fat.data.754, ptr @.bnd18, 1
  store {ptr, ptr} %fat.755, ptr %t756
  call void @sparrow__deflate__make_codes_s2357489256({ptr, ptr} %fat.752, ptr %t756)
  ; [sparrow-deflate.adb:543:13]
  ; CALL Make_Codes
  ; apply Make_Codes (procedure)
  %fat.data.758 = insertvalue {ptr, ptr} undef, ptr %lengths_length_s12117, 0
  %fat.759 = insertvalue {ptr, ptr} %fat.data.758, ptr @.bnd19, 1
  %fat.data.761 = insertvalue {ptr, ptr} undef, ptr %lengths_code_s12118, 0
  %fat.762 = insertvalue {ptr, ptr} %fat.data.761, ptr @.bnd20, 1
  store {ptr, ptr} %fat.762, ptr %t763
  call void @sparrow__deflate__make_codes_s2357489256({ptr, ptr} %fat.759, ptr %t763)
  ; [sparrow-deflate.adb:544:13]
  ; CALL Put
  ; apply Put (procedure)
  ; [sparrow-deflate.adb:544:33]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t766 = load i8, ptr %final_s12103, !range !16
  %t767 = icmp ne i8 %t766, 0
  br i1 %t767, label %L632, label %L633  ; IF expression condition
L632:
  %t768 = add i32 0, 1
  br label %L634
L634:
  br label %L631
L633:
  %t769 = add i32 0, 0
  br label %L635
L635:
  br label %L631
L631:
  %t770 = phi i32 [ %t768, %L634 ], [ %t769, %L635 ]
  %t773 = icmp uge i32 %t770, 0
  %t774 = icmp sge i32 %t770, 0
  %t775 = and i1 %t774, %t773
  %t776 = icmp ule i32 %t770, 4294967295
  %t777 = and i1 %t775, %t776
  br i1 %t777, label %L637, label %L636, !prof !1
L636:
  br label %L465  ; bound check
L637:
  %t778 = add i32 0, 1
  %t781 = icmp sge i32 %t778, 0
  %t782 = icmp sle i32 %t778, 2147483647
  %t783 = and i1 %t781, %t782
  br i1 %t783, label %L639, label %L638, !prof !1
L638:
  br label %L465  ; bound check
L639:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t770, i32 %t778)
  ; [sparrow-deflate.adb:545:13]
  ; CALL Put
  ; apply Put (procedure)
  %t786 = add i32 0, 2
  %t789 = icmp uge i32 %t786, 0
  %t790 = icmp sge i32 %t786, 0
  %t791 = and i1 %t790, %t789
  %t792 = icmp ule i32 %t786, 4294967295
  %t793 = and i1 %t791, %t792
  br i1 %t793, label %L641, label %L640, !prof !1
L640:
  br label %L465  ; bound check
L641:
  %t794 = add i32 0, 2
  %t797 = icmp sge i32 %t794, 0
  %t798 = icmp sle i32 %t794, 2147483647
  %t799 = and i1 %t797, %t798
  br i1 %t799, label %L643, label %L642, !prof !1
L642:
  br label %L465  ; bound check
L643:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t786, i32 %t794)
  ; [sparrow-deflate.adb:546:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t802 = load i32, ptr %litlen_total_s12119
  %t803 = add i32 0, 257
  %t805 = sub nsw i32 %t802, %t803  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t806 = add i32 0, 5
  %t809 = icmp sge i32 %t806, 0
  %t810 = icmp sle i32 %t806, 2147483647
  %t811 = and i1 %t809, %t810
  br i1 %t811, label %L645, label %L644, !prof !1
L644:
  br label %L465  ; bound check
L645:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t805, i32 %t806)
  ; [sparrow-deflate.adb:547:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t814 = load i32, ptr %distance_total_s12120, !range !17
  %t815 = add i32 0, 1
  %t817 = sub nsw i32 %t814, %t815  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t818 = add i32 0, 5
  %t821 = icmp sge i32 %t818, 0
  %t822 = icmp sle i32 %t818, 2147483647
  %t823 = and i1 %t821, %t822
  br i1 %t823, label %L647, label %L646, !prof !1
L646:
  br label %L465  ; bound check
L647:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t817, i32 %t818)
  ; [sparrow-deflate.adb:548:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t826 = load i32, ptr %order_total_s12121, !range !18
  %t827 = add i32 0, 4
  %t829 = sub nsw i32 %t826, %t827  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t830 = add i32 0, 4
  %t833 = icmp sge i32 %t830, 0
  %t834 = icmp sle i32 %t830, 2147483647
  %t835 = and i1 %t833, %t834
  br i1 %t835, label %L649, label %L648, !prof !1
L648:
  br label %L465  ; bound check
L649:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t829, i32 %t830)
  ; [sparrow-deflate.adb:549:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t836 = add i32 0, 0
  %t837 = load i32, ptr %order_total_s12121, !range !18
  %t838 = add i32 0, 1
  %t840 = sub nsw i32 %t837, %t838  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.841 = icmp sgt i32 %t836, %t840
  br i1 %Index.range.null.841, label %L653, label %L650, !prof !5  ; -> loop.exit / loop.init
L650:
  store i32 %t836, ptr %index_s12160
  %iteration.mark.842 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L651
L651:
  %t843 = load i32, ptr %index_s12160
  ; [sparrow-deflate.adb:550:16]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  ; apply Lengths_Length (symbol)
  ; apply Code_Length_Order (symbol)
  %t848 = load i32, ptr %index_s12160, !range !18
  %index.below.first.849 = icmp slt i32 %t848, 0
  %index.above.last.850 = icmp sgt i32 %t848, 18
  %t851 = or i1 %index.below.first.849, %index.above.last.850
  br i1 %t851, label %L654, label %L655, !prof !0
L654:
  br label %L465  ; index check failed
L655:
  %t852 = zext i32 %t848 to i64
  %a.elt.addr.853 = getelementptr inbounds i32, ptr @sparrow__deflate__code_length_order, i64 %t852  ; &A (I)
  %a.elt.854 = load i32, ptr %a.elt.addr.853  ; A (I)
  %t855 = zext i32 %a.elt.854 to i64
  %a.elt.addr.856 = getelementptr inbounds i32, ptr %lengths_length_s12117, i64 %t855  ; &A (I)
  %a.elt.857 = load i32, ptr %a.elt.addr.856  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t858 = add i32 0, 3
  %t861 = icmp sge i32 %t858, 0
  %t862 = icmp sle i32 %t858, 2147483647
  %t863 = and i1 %t861, %t862
  br i1 %t863, label %L657, label %L656, !prof !1
L656:
  br label %L465  ; bound check
L657:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %a.elt.857, i32 %t858)
  br label %L652
L652:
  %Index.at.last.864 = icmp eq i32 %t843, %t840
  br i1 %Index.at.last.864, label %L653, label %L658  ; -> loop.exit / loop.inc
L658:
  %t865 = add nsw i32 %t843, 1
  store i32 %t865, ptr %index_s12160
  br label %L651
L653:
  ; [sparrow-deflate.adb:552:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t866 = add i32 0, 1
  %t867 = load i32, ptr %runs_s12115
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.868 = icmp sgt i32 %t866, %t867
  br i1 %Index.range.null.868, label %L662, label %L659, !prof !5  ; -> loop.exit / loop.init
L659:
  store i32 %t866, ptr %index_s12161
  %iteration.mark.869 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L660
L660:
  %t870 = load i32, ptr %index_s12161
  ; [sparrow-deflate.adb:553:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:554:19]
  ; CONST Symbol : i32
  ; apply Run_Symbol (symbol)
  %t872 = load i32, ptr %index_s12161, !range !20
  %index.below.first.873 = icmp slt i32 %t872, 1
  %index.above.last.874 = icmp sgt i32 %t872, 316
  %t875 = or i1 %index.below.first.873, %index.above.last.874
  br i1 %t875, label %L663, label %L664, !prof !0
L663:
  br label %L465  ; index check failed
L664:
  %t876 = zext i32 %t872 to i64
  %elt.offset.877 = sub nsw i64 %t876, 1  ; index - A'FIRST
  %a.elt.addr.878 = getelementptr inbounds i32, ptr %run_symbol_s12113, i64 %elt.offset.877  ; &A (I)
  %a.elt.879 = load i32, ptr %a.elt.addr.878  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %a.elt.879, ptr %symbol_s12162
  ; [sparrow-deflate.adb:556:19]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Lengths_Code (symbol)
  %t883 = load i32, ptr %symbol_s12162, !range !19
  %t884 = zext i32 %t883 to i64
  %a.elt.addr.885 = getelementptr inbounds i32, ptr %lengths_code_s12118, i64 %t884  ; &A (I)
  %a.elt.886 = load i32, ptr %a.elt.addr.885  ; A (I)
  ; apply Lengths_Length (symbol)
  %t888 = load i32, ptr %symbol_s12162, !range !19
  %t889 = zext i32 %t888 to i64
  %a.elt.addr.890 = getelementptr inbounds i32, ptr %lengths_length_s12117, i64 %t889  ; &A (I)
  %a.elt.891 = load i32, ptr %a.elt.addr.890  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %a.elt.886, i32 %a.elt.891)
  ; [sparrow-deflate.adb:557:19]
  ; CASE statement
  ; -- evaluate selector expression
  %t892 = load i32, ptr %symbol_s12162, !range !19
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i32 %t892, label %L669 [ i32 16, label %L666 i32 17, label %L667 i32 18, label %L668 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L666)
L666:
  ; [sparrow-deflate.adb:558:33]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Run_Extra (symbol)
  %t896 = load i32, ptr %index_s12161, !range !20
  %index.below.first.897 = icmp slt i32 %t896, 1
  %index.above.last.898 = icmp sgt i32 %t896, 316
  %t899 = or i1 %index.below.first.897, %index.above.last.898
  br i1 %t899, label %L670, label %L671, !prof !0
L670:
  br label %L465  ; index check failed
L671:
  %t900 = zext i32 %t896 to i64
  %elt.offset.901 = sub nsw i64 %t900, 1  ; index - A'FIRST
  %a.elt.addr.902 = getelementptr inbounds i32, ptr %run_extra_s12114, i64 %elt.offset.901  ; &A (I)
  %a.elt.903 = load i32, ptr %a.elt.addr.902  ; A (I)
  %t904 = add i32 0, 3
  %t905 = and i32 %a.elt.903, %t904
  %t906 = add i32 0, 2
  %t909 = icmp sge i32 %t906, 0
  %t910 = icmp sle i32 %t906, 2147483647
  %t911 = and i1 %t909, %t910
  br i1 %t911, label %L673, label %L672, !prof !1
L672:
  br label %L465  ; bound check
L673:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t905, i32 %t906)
  br label %L665
  ; -- alternative #2 body (L667)
L667:
  ; [sparrow-deflate.adb:559:33]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Run_Extra (symbol)
  %t915 = load i32, ptr %index_s12161, !range !20
  %index.below.first.916 = icmp slt i32 %t915, 1
  %index.above.last.917 = icmp sgt i32 %t915, 316
  %t918 = or i1 %index.below.first.916, %index.above.last.917
  br i1 %t918, label %L674, label %L675, !prof !0
L674:
  br label %L465  ; index check failed
L675:
  %t919 = zext i32 %t915 to i64
  %elt.offset.920 = sub nsw i64 %t919, 1  ; index - A'FIRST
  %a.elt.addr.921 = getelementptr inbounds i32, ptr %run_extra_s12114, i64 %elt.offset.920  ; &A (I)
  %a.elt.922 = load i32, ptr %a.elt.addr.921  ; A (I)
  %t923 = add i32 0, 7
  %t924 = and i32 %a.elt.922, %t923
  %t925 = add i32 0, 3
  %t928 = icmp sge i32 %t925, 0
  %t929 = icmp sle i32 %t925, 2147483647
  %t930 = and i1 %t928, %t929
  br i1 %t930, label %L677, label %L676, !prof !1
L676:
  br label %L465  ; bound check
L677:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t924, i32 %t925)
  br label %L665
  ; -- alternative #3 body (L668)
L668:
  ; [sparrow-deflate.adb:560:33]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Run_Extra (symbol)
  %t934 = load i32, ptr %index_s12161, !range !20
  %index.below.first.935 = icmp slt i32 %t934, 1
  %index.above.last.936 = icmp sgt i32 %t934, 316
  %t937 = or i1 %index.below.first.935, %index.above.last.936
  br i1 %t937, label %L678, label %L679, !prof !0
L678:
  br label %L465  ; index check failed
L679:
  %t938 = zext i32 %t934 to i64
  %elt.offset.939 = sub nsw i64 %t938, 1  ; index - A'FIRST
  %a.elt.addr.940 = getelementptr inbounds i32, ptr %run_extra_s12114, i64 %elt.offset.939  ; &A (I)
  %a.elt.941 = load i32, ptr %a.elt.addr.940  ; A (I)
  %t942 = add i32 0, 127
  %t943 = and i32 %a.elt.941, %t942
  %t944 = add i32 0, 7
  %t947 = icmp sge i32 %t944, 0
  %t948 = icmp sle i32 %t944, 2147483647
  %t949 = and i1 %t947, %t948
  br i1 %t949, label %L681, label %L680, !prof !1
L680:
  br label %L465  ; bound check
L681:
  call void @sparrow__deflate__put_s3583677245(ptr %into_s12104, ptr %output_s12105, i32 %t943, i32 %t944)
  br label %L665
  ; -- alternative #4 body (L669)
L669:
  br label %L665
  ; -- END CASE (L665)
L665:
  br label %L661
L661:
  %Index.at.last.950 = icmp eq i32 %t870, %t867
  br i1 %Index.at.last.950, label %L662, label %L682  ; -> loop.exit / loop.inc
L682:
  %t951 = add nsw i32 %t870, 1
  store i32 %t951, ptr %index_s12161
  br label %L660
L662:
  ; [sparrow-deflate.adb:565:13]
  ; CALL Put_Symbols
  ; apply Put_Symbols (procedure)
  %fat.data.953 = insertvalue {ptr, ptr} undef, ptr %litlen_code_s12110, 0
  %fat.954 = insertvalue {ptr, ptr} %fat.data.953, ptr @.bnd21, 1
  %fat.data.956 = insertvalue {ptr, ptr} undef, ptr %litlen_length_s12108, 0
  %fat.957 = insertvalue {ptr, ptr} %fat.data.956, ptr @.bnd22, 1
  %fat.data.959 = insertvalue {ptr, ptr} undef, ptr %distance_code_of_s12111, 0
  %fat.960 = insertvalue {ptr, ptr} %fat.data.959, ptr @.bnd23, 1
  %fat.data.962 = insertvalue {ptr, ptr} undef, ptr %distance_length_s12109, 0
  %fat.963 = insertvalue {ptr, ptr} %fat.data.962, ptr @.bnd24, 1
  call void @put_symbols_s12133(ptr %__frame_base, {ptr, ptr} %fat.954, {ptr, ptr} %fat.957, {ptr, ptr} %fat.960, {ptr, ptr} %fat.963)
  br label %L614
  ; -- END CASE (L614)
L614:
  ret void
}


; ============================================================
; FUNCTION Length_At (nested)
  ; [sparrow-deflate.adb:480:10]
; ============================================================
define internal i32 @length_at_s12150(ptr %__parent_frame, i32 %p0) inlinehint {
entry:
  %index_s12151 = alloca i32
  %__frame.litlen_length_s12108 = getelementptr i8, ptr %__parent_frame, i64 263456
  %__frame.distance_length_s12109 = getelementptr i8, ptr %__parent_frame, i64 264600
  %__frame.litlen_total_s12119 = getelementptr i8, ptr %__parent_frame, i64 267332
  store i32 %p0, ptr %index_s12151
  ; [sparrow-deflate.adb:481:13]
  ; RETURN from Length_At
  ; [sparrow-deflate.adb:481:13]
  ; IF expression (3 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %index_s12151, !range !13
  %t6 = load i32, ptr %__frame.litlen_total_s12119
  %t7 = icmp slt i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L686, label %L687  ; IF expression condition
L686:
  ; apply Litlen_Length (symbol)
  %t11 = load i32, ptr %index_s12151, !range !13
  %index.below.first = icmp slt i32 %t11, 0
  %index.above.last = icmp sgt i32 %t11, 285
  %t14 = or i1 %index.below.first, %index.above.last
  br i1 %t14, label %L688, label %L689, !prof !0
L688:
  br label %L690
L690:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; index check failed
  unreachable
L689:
  %t16 = zext i32 %t11 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %__frame.litlen_length_s12108, i64 %t16  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  br label %L691
L691:
  br label %L685
L687:
  ; -- condition of arm #2
  %t19 = load i32, ptr %index_s12151, !range !13
  %t20 = load i32, ptr %__frame.litlen_total_s12119
  %t22 = sub nsw i32 %t19, %t20  ; wrapping here is erroneous or impossible
  %t25 = icmp sge i32 %t22, 0
  %t26 = icmp sle i32 %t22, 29
  %t27 = and i1 %t25, %t26
  %t28 = zext i1 %t27 to i8
  %t29 = icmp ne i8 %t28, 0
  br i1 %t29, label %L692, label %L693  ; IF expression condition
L692:
  ; apply Distance_Length (symbol)
  %t31 = load i32, ptr %index_s12151, !range !13
  %t32 = load i32, ptr %__frame.litlen_total_s12119
  %t34 = sub nsw i32 %t31, %t32  ; wrapping here is erroneous or impossible
  %index.below.first.35 = icmp slt i32 %t34, 0
  %index.above.last.36 = icmp sgt i32 %t34, 29
  %t37 = or i1 %index.below.first.35, %index.above.last.36
  br i1 %t37, label %L694, label %L695, !prof !0
L694:
  br label %L690  ; index check failed
L695:
  %t38 = zext i32 %t34 to i64
  %a.elt.addr.39 = getelementptr inbounds i32, ptr %__frame.distance_length_s12109, i64 %t38  ; &A (I)
  %a.elt.40 = load i32, ptr %a.elt.addr.39  ; A (I)
  br label %L696
L696:
  br label %L685
L693:
  %t41 = add i32 0, 0
  br label %L697
L697:
  br label %L685
L685:
  %t42 = phi i32 [ %a.elt, %L691 ], [ %a.elt.40, %L696 ], [ %t41, %L697 ]
  ret i32 %t42
}


; ============================================================
; PROCEDURE Put_Symbols (nested)
  ; [sparrow-deflate.adb:410:7]
; ============================================================
define internal void @put_symbols_s12133(ptr %__parent_frame, {ptr, ptr} %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, {ptr, ptr} %p3) {
entry:
  %litlens_s12134 = alloca {ptr, ptr}
  %litlen_widths_s12135 = alloca {ptr, ptr}
  %distances_s12136 = alloca {ptr, ptr}
  %distance_widths_s12137 = alloca {ptr, ptr}
  %index_s12138 = alloca i32  ; loop parameter
  %length_s12139 = alloca i16
  %value_s12140 = alloca i16
  %byte_s12141 = alloca i32
  %match_s12142 = alloca i32
  %symbol_s12143 = alloca i32
  %distance_s12144 = alloca i32
  %far_s12145 = alloca i32
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.work_s12100 = load ptr, ptr %t5
  %__frame.count_s12101 = getelementptr i8, ptr %__parent_frame, i64 262144
  %t6 = getelementptr i8, ptr %__parent_frame, i64 262152
  %__frame.into_s12104 = load ptr, ptr %t6
  %t7 = getelementptr i8, ptr %__parent_frame, i64 262176
  %__frame.output_s12105 = load ptr, ptr %t7
  store {ptr, ptr} %p0, ptr %litlens_s12134
  store {ptr, ptr} %p1, ptr %litlen_widths_s12135
  store {ptr, ptr} %p2, ptr %distances_s12136
  store {ptr, ptr} %p3, ptr %distance_widths_s12137
  ; [sparrow-deflate.adb:414:10]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t8 = add i32 0, 1
  %t9 = load i32, ptr %__frame.count_s12101
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t8, %t9
  br i1 %Index.range.null, label %L703, label %L700, !prof !5  ; -> loop.exit / loop.init
L700:
  store i32 %t8, ptr %index_s12138
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L701
L701:
  %t12 = load i32, ptr %index_s12138
  ; [sparrow-deflate.adb:415:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t14 = getelementptr i8, ptr %__frame.into_s12104, i64 16  ; field
  %t15 = load i8, ptr %t14  ; .Full
  %t16 = icmp ne i8 %t15, 0
  br i1 %t16, label %L703, label %L704
L704:
  ; [sparrow-deflate.adb:416:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:417:16]
  ; CONST Length : i16
  %t18 = getelementptr i8, ptr %__frame.work_s12100, i64 196608  ; field
  %t19 = load i32, ptr %index_s12138, !range !13
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 16384
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L705, label %L706, !prof !0
L705:
  br label %L707
L707:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L706:
  %t24 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t24, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i16, ptr %t18, i64 %elt.offset  ; &A (I)
  %a.elt = load i16, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %a.elt, ptr %length_s12139
  ; [sparrow-deflate.adb:418:16]
  ; CONST Value : i16
  %t29 = getelementptr i8, ptr %__frame.work_s12100, i64 229376  ; field
  %t30 = load i32, ptr %index_s12138, !range !13
  %index.below.first.31 = icmp slt i32 %t30, 1
  %index.above.last.32 = icmp sgt i32 %t30, 16384
  %t33 = or i1 %index.below.first.31, %index.above.last.32
  br i1 %t33, label %L708, label %L709, !prof !0
L708:
  br label %L707  ; index check failed
L709:
  %t34 = zext i32 %t30 to i64
  %elt.offset.35 = sub nsw i64 %t34, 1  ; index - A'FIRST
  %a.elt.addr.36 = getelementptr inbounds i16, ptr %t29, i64 %elt.offset.35  ; &A (I)
  %a.elt.37 = load i16, ptr %a.elt.addr.36  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %a.elt.37, ptr %value_s12140
  ; [sparrow-deflate.adb:420:16]
  ; IF statement
  ; -- evaluate condition
  %t38 = load i16, ptr %length_s12139
  %t39 = add i32 0, 0
  %t41 = zext i16 %t38 to i32
  %t40 = icmp eq i32 %t41, %t39
  %t42 = zext i1 %t40 to i8
  %t43 = icmp ne i8 %t42, 0
  br i1 %t43, label %L711, label %L712  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L711:
  ; [sparrow-deflate.adb:421:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:422:22]
  ; CONST Byte : i32
  ; apply NATURAL (type conversion)
  %t44 = load i16, ptr %value_s12140
  %t45 = add i32 0, 255
  %t47 = zext i16 %t44 to i32
  %t46 = and i32 %t47, %t45
  %t48 = and i32 %t46, 65535  ; wrap at the modulus
  %t49 = trunc i32 %t48 to i16
  %t52 = zext i16 %t49 to i32
  %t53 = icmp sge i32 %t52, 0
  %t54 = icmp sle i32 %t52, 2147483647
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L714, label %L713, !prof !1
L713:
  br label %L707  ; bound check
L714:
  %t56 = zext i16 %t49 to i32
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t56, ptr %byte_s12141
  ; [sparrow-deflate.adb:424:22]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Litlens (symbol)
  %t59 = load {ptr, ptr}, ptr %litlens_s12134
  %a.data = extractvalue {ptr, ptr} %t59, 0
  %a.bounds = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t66 = load i32, ptr %byte_s12141, !range !13
  %a.last = sext i32 %t66 to i64
  %t68 = sext i32 %a1.first to i64
  %t69 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t68  ; index - first
  %t71 = sub i64 %t69, %t68
  %t72 = add i64 %t71, 1
  %t73 = icmp slt i64 %t72, 1
  %index.room = select i1 %t73, i64 0, i64 %t72  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L715, label %L716, !prof !0
L715:
  br label %L707  ; index check failed
L716:
  %t76 = sext i32 %t66 to i64
  %t77 = sext i32 %a1.first to i64
  %elt.offset.78 = sub nsw i64 %t76, %t77  ; index - A'FIRST
  %a.elt.addr.79 = getelementptr inbounds i32, ptr %a.data, i64 %elt.offset.78  ; &A (I)
  %a.elt.80 = load i32, ptr %a.elt.addr.79  ; A (I)
  ; apply Litlen_Widths (symbol)
  %t81 = load {ptr, ptr}, ptr %litlen_widths_s12135
  %a.data.82 = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.84 = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first.85 = load i32, ptr %a1.first.addr.84
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %byte_s12141, !range !13
  %a.last.89 = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first.85 to i64
  %t91 = sext i32 %a1.last.87 to i64
  %index.offset.92 = sub i64 %a.last.89, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room.96 = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside.97 = icmp uge i64 %index.offset.92, %index.room.96
  br i1 %index.outside.97, label %L717, label %L718, !prof !0
L717:
  br label %L707  ; index check failed
L718:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first.85 to i64
  %elt.offset.100 = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr.101 = getelementptr inbounds i32, ptr %a.data.82, i64 %elt.offset.100  ; &A (I)
  %a.elt.102 = load i32, ptr %a.elt.addr.101  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %a.elt.80, i32 %a.elt.102)
  br label %L710
L712:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:427:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:428:22]
  ; CONST Match : i32
  ; apply NATURAL (type conversion)
  %t106 = load i16, ptr %length_s12139
  ; bound check omitted: the operands confine the value to NATURAL
  %t107 = zext i16 %t106 to i32
  %t109 = icmp slt i32 %t107, 258
  %t105 = select i1 %t109, i32 %t107, i32 258  ; 'MIN
  %t110 = icmp sgt i32 3, %t105
  %t103 = select i1 %t110, i32 3, i32 %t105  ; 'MAX
  %t113 = icmp sge i32 %t103, 3
  %t114 = icmp sle i32 %t103, 258
  %t115 = and i1 %t113, %t114
  br i1 %t115, label %L720, label %L719, !prof !1
L719:
  br label %L707  ; bound check
L720:
  store i32 %t103, ptr %match_s12142
  ; [sparrow-deflate.adb:430:22]
  ; CONST Symbol : i32
  ; apply Length_Code (symbol)
  %t117 = load i32, ptr %match_s12142, !range !8
  %t118 = zext i32 %t117 to i64
  %elt.offset.119 = sub nsw i64 %t118, 3  ; index - A'FIRST
  %a.elt.addr.120 = getelementptr inbounds i32, ptr @sparrow__deflate__length_code, i64 %elt.offset.119  ; &A (I)
  %a.elt.121 = load i32, ptr %a.elt.addr.120  ; A (I)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %a.elt.121, ptr %symbol_s12143
  ; [sparrow-deflate.adb:431:22]
  ; CONST Distance : i32
  %t123 = add i32 0, 1
  ; apply NATURAL (type conversion)
  %t125 = load i16, ptr %value_s12140
  ; bound check omitted: the operands confine the value to NATURAL
  %t126 = zext i16 %t125 to i32
  %t128 = icmp slt i32 %t126, 32768
  %t124 = select i1 %t128, i32 %t126, i32 32768  ; 'MIN
  %t129 = icmp sgt i32 %t123, %t124
  %t122 = select i1 %t129, i32 %t123, i32 %t124  ; 'MAX
  %t132 = icmp sge i32 %t122, 1
  %t133 = icmp sle i32 %t122, 32768
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L722, label %L721, !prof !1
L721:
  br label %L707  ; bound check
L722:
  store i32 %t122, ptr %distance_s12144
  ; [sparrow-deflate.adb:433:22]
  ; CONST Far : i32
  ; apply Distance_Code (function)
  %t135 = load i32, ptr %distance_s12144, !range !10
  %t136 = call i32 @sparrow__deflate__distance_code_s2598070833(i32 %t135)
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t136, ptr %far_s12145
  ; [sparrow-deflate.adb:435:22]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Litlens (symbol)
  %t139 = load {ptr, ptr}, ptr %litlens_s12134
  %a.data.140 = extractvalue {ptr, ptr} %t139, 0
  %a.bounds.141 = extractvalue {ptr, ptr} %t139, 1
  %a1.first.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 0
  %a1.first.143 = load i32, ptr %a1.first.addr.142
  %a1.last.addr.144 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.145 = load i32, ptr %a1.last.addr.144
  %t146 = add i32 0, 257
  %t147 = load i32, ptr %symbol_s12143, !range !7
  %t149 = add nsw i32 %t146, %t147  ; wrapping here is erroneous or impossible
  %a.last.150 = sext i32 %t149 to i64
  %t151 = sext i32 %a1.first.143 to i64
  %t152 = sext i32 %a1.last.145 to i64
  %index.offset.153 = sub i64 %a.last.150, %t151  ; index - first
  %t154 = sub i64 %t152, %t151
  %t155 = add i64 %t154, 1
  %t156 = icmp slt i64 %t155, 1
  %index.room.157 = select i1 %t156, i64 0, i64 %t155  ; the elements
  %index.outside.158 = icmp uge i64 %index.offset.153, %index.room.157
  br i1 %index.outside.158, label %L723, label %L724, !prof !0
L723:
  br label %L707  ; index check failed
L724:
  %t159 = sext i32 %t149 to i64
  %t160 = sext i32 %a1.first.143 to i64
  %elt.offset.161 = sub nsw i64 %t159, %t160  ; index - A'FIRST
  %a.elt.addr.162 = getelementptr inbounds i32, ptr %a.data.140, i64 %elt.offset.161  ; &A (I)
  %a.elt.163 = load i32, ptr %a.elt.addr.162  ; A (I)
  ; apply Litlen_Widths (symbol)
  %t164 = load {ptr, ptr}, ptr %litlen_widths_s12135
  %a.data.165 = extractvalue {ptr, ptr} %t164, 0
  %a.bounds.166 = extractvalue {ptr, ptr} %t164, 1
  %a1.first.addr.167 = getelementptr inbounds i32, ptr %a.bounds.166, i32 0
  %a1.first.168 = load i32, ptr %a1.first.addr.167
  %a1.last.addr.169 = getelementptr inbounds i32, ptr %a.bounds.166, i32 1
  %a1.last.170 = load i32, ptr %a1.last.addr.169
  %t171 = add i32 0, 257
  %t172 = load i32, ptr %symbol_s12143, !range !7
  %t174 = add nsw i32 %t171, %t172  ; wrapping here is erroneous or impossible
  %a.last.175 = sext i32 %t174 to i64
  %t176 = sext i32 %a1.first.168 to i64
  %t177 = sext i32 %a1.last.170 to i64
  %index.offset.178 = sub i64 %a.last.175, %t176  ; index - first
  %t179 = sub i64 %t177, %t176
  %t180 = add i64 %t179, 1
  %t181 = icmp slt i64 %t180, 1
  %index.room.182 = select i1 %t181, i64 0, i64 %t180  ; the elements
  %index.outside.183 = icmp uge i64 %index.offset.178, %index.room.182
  br i1 %index.outside.183, label %L725, label %L726, !prof !0
L725:
  br label %L707  ; index check failed
L726:
  %t184 = sext i32 %t174 to i64
  %t185 = sext i32 %a1.first.168 to i64
  %elt.offset.186 = sub nsw i64 %t184, %t185  ; index - A'FIRST
  %a.elt.addr.187 = getelementptr inbounds i32, ptr %a.data.165, i64 %elt.offset.186  ; &A (I)
  %a.elt.188 = load i32, ptr %a.elt.addr.187  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %a.elt.163, i32 %a.elt.188)
  ; [sparrow-deflate.adb:436:22]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t191 = load i32, ptr %match_s12142, !range !8
  ; bound check omitted: the operands confine the value to Unsigned_32
  ; apply Unsigned_32 (type conversion)
  ; apply Length_Base (symbol)
  %t193 = load i32, ptr %symbol_s12143, !range !7
  %t194 = zext i32 %t193 to i64
  %a.elt.addr.195 = getelementptr inbounds i32, ptr @sparrow__deflate__length_base, i64 %t194  ; &A (I)
  %a.elt.196 = load i32, ptr %a.elt.addr.195  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t198 = sub i32 %t191, %a.elt.196
  ; apply Length_Extra (symbol)
  %t200 = load i32, ptr %symbol_s12143, !range !7
  %t201 = zext i32 %t200 to i64
  %a.elt.addr.202 = getelementptr inbounds i32, ptr @sparrow__deflate__length_extra, i64 %t201  ; &A (I)
  %a.elt.203 = load i32, ptr %a.elt.addr.202  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %t198, i32 %a.elt.203)
  ; [sparrow-deflate.adb:438:22]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Distances (symbol)
  %t206 = load {ptr, ptr}, ptr %distances_s12136
  %a.data.207 = extractvalue {ptr, ptr} %t206, 0
  %a.bounds.208 = extractvalue {ptr, ptr} %t206, 1
  %a1.first.addr.209 = getelementptr inbounds i32, ptr %a.bounds.208, i32 0
  %a1.first.210 = load i32, ptr %a1.first.addr.209
  %a1.last.addr.211 = getelementptr inbounds i32, ptr %a.bounds.208, i32 1
  %a1.last.212 = load i32, ptr %a1.last.addr.211
  %t213 = load i32, ptr %far_s12145, !range !9
  %a.last.214 = sext i32 %t213 to i64
  %t215 = sext i32 %a1.first.210 to i64
  %t216 = sext i32 %a1.last.212 to i64
  %index.offset.217 = sub i64 %a.last.214, %t215  ; index - first
  %t218 = sub i64 %t216, %t215
  %t219 = add i64 %t218, 1
  %t220 = icmp slt i64 %t219, 1
  %index.room.221 = select i1 %t220, i64 0, i64 %t219  ; the elements
  %index.outside.222 = icmp uge i64 %index.offset.217, %index.room.221
  br i1 %index.outside.222, label %L727, label %L728, !prof !0
L727:
  br label %L707  ; index check failed
L728:
  %t223 = sext i32 %t213 to i64
  %t224 = sext i32 %a1.first.210 to i64
  %elt.offset.225 = sub nsw i64 %t223, %t224  ; index - A'FIRST
  %a.elt.addr.226 = getelementptr inbounds i32, ptr %a.data.207, i64 %elt.offset.225  ; &A (I)
  %a.elt.227 = load i32, ptr %a.elt.addr.226  ; A (I)
  ; apply Distance_Widths (symbol)
  %t228 = load {ptr, ptr}, ptr %distance_widths_s12137
  %a.data.229 = extractvalue {ptr, ptr} %t228, 0
  %a.bounds.230 = extractvalue {ptr, ptr} %t228, 1
  %a1.first.addr.231 = getelementptr inbounds i32, ptr %a.bounds.230, i32 0
  %a1.first.232 = load i32, ptr %a1.first.addr.231
  %a1.last.addr.233 = getelementptr inbounds i32, ptr %a.bounds.230, i32 1
  %a1.last.234 = load i32, ptr %a1.last.addr.233
  %t235 = load i32, ptr %far_s12145, !range !9
  %a.last.236 = sext i32 %t235 to i64
  %t237 = sext i32 %a1.first.232 to i64
  %t238 = sext i32 %a1.last.234 to i64
  %index.offset.239 = sub i64 %a.last.236, %t237  ; index - first
  %t240 = sub i64 %t238, %t237
  %t241 = add i64 %t240, 1
  %t242 = icmp slt i64 %t241, 1
  %index.room.243 = select i1 %t242, i64 0, i64 %t241  ; the elements
  %index.outside.244 = icmp uge i64 %index.offset.239, %index.room.243
  br i1 %index.outside.244, label %L729, label %L730, !prof !0
L729:
  br label %L707  ; index check failed
L730:
  %t245 = sext i32 %t235 to i64
  %t246 = sext i32 %a1.first.232 to i64
  %elt.offset.247 = sub nsw i64 %t245, %t246  ; index - A'FIRST
  %a.elt.addr.248 = getelementptr inbounds i32, ptr %a.data.229, i64 %elt.offset.247  ; &A (I)
  %a.elt.249 = load i32, ptr %a.elt.addr.248  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %a.elt.227, i32 %a.elt.249)
  ; [sparrow-deflate.adb:439:22]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Unsigned_32 (type conversion)
  %t252 = load i32, ptr %distance_s12144, !range !10
  ; bound check omitted: the operands confine the value to Unsigned_32
  ; apply Unsigned_32 (type conversion)
  ; apply Distance_Base (symbol)
  %t254 = load i32, ptr %far_s12145, !range !9
  %t255 = zext i32 %t254 to i64
  %a.elt.addr.256 = getelementptr inbounds i32, ptr @sparrow__deflate__distance_base, i64 %t255  ; &A (I)
  %a.elt.257 = load i32, ptr %a.elt.addr.256  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t259 = sub i32 %t252, %a.elt.257
  ; apply Distance_Extra (symbol)
  %t261 = load i32, ptr %far_s12145, !range !9
  %t262 = zext i32 %t261 to i64
  %a.elt.addr.263 = getelementptr inbounds i32, ptr @sparrow__deflate__distance_extra, i64 %t262  ; &A (I)
  %a.elt.264 = load i32, ptr %a.elt.addr.263  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %t259, i32 %a.elt.264)
  br label %L710
  ; -- END IF
L710:
  br label %L702
L702:
  %Index.at.last = icmp eq i32 %t12, %t9
  br i1 %Index.at.last, label %L703, label %L731  ; -> loop.exit / loop.inc
L731:
  %t266 = add nsw i32 %t12, 1
  store i32 %t266, ptr %index_s12138
  br label %L701
L703:
  ; [sparrow-deflate.adb:445:10]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Litlens (symbol)
  %t269 = load {ptr, ptr}, ptr %litlens_s12134
  %a.data.270 = extractvalue {ptr, ptr} %t269, 0
  %a.bounds.271 = extractvalue {ptr, ptr} %t269, 1
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.271, i32 0
  %a1.first.273 = load i32, ptr %a1.first.addr.272
  %a1.last.addr.274 = getelementptr inbounds i32, ptr %a.bounds.271, i32 1
  %a1.last.275 = load i32, ptr %a1.last.addr.274
  %a.last.277 = sext i32 256 to i64
  %t278 = sext i32 %a1.first.273 to i64
  %t279 = sext i32 %a1.last.275 to i64
  %index.offset.280 = sub i64 %a.last.277, %t278  ; index - first
  %t281 = sub i64 %t279, %t278
  %t282 = add i64 %t281, 1
  %t283 = icmp slt i64 %t282, 1
  %index.room.284 = select i1 %t283, i64 0, i64 %t282  ; the elements
  %index.outside.285 = icmp uge i64 %index.offset.280, %index.room.284
  br i1 %index.outside.285, label %L732, label %L733, !prof !0
L732:
  br label %L707  ; index check failed
L733:
  %t286 = sext i32 256 to i64
  %t287 = sext i32 %a1.first.273 to i64
  %elt.offset.288 = sub nsw i64 %t286, %t287  ; index - A'FIRST
  %a.elt.addr.289 = getelementptr inbounds i32, ptr %a.data.270, i64 %elt.offset.288  ; &A (I)
  %a.elt.290 = load i32, ptr %a.elt.addr.289  ; A (I)
  ; apply Litlen_Widths (symbol)
  %t291 = load {ptr, ptr}, ptr %litlen_widths_s12135
  %a.data.292 = extractvalue {ptr, ptr} %t291, 0
  %a.bounds.293 = extractvalue {ptr, ptr} %t291, 1
  %a1.first.addr.294 = getelementptr inbounds i32, ptr %a.bounds.293, i32 0
  %a1.first.295 = load i32, ptr %a1.first.addr.294
  %a1.last.addr.296 = getelementptr inbounds i32, ptr %a.bounds.293, i32 1
  %a1.last.297 = load i32, ptr %a1.last.addr.296
  %a.last.299 = sext i32 256 to i64
  %t300 = sext i32 %a1.first.295 to i64
  %t301 = sext i32 %a1.last.297 to i64
  %index.offset.302 = sub i64 %a.last.299, %t300  ; index - first
  %t303 = sub i64 %t301, %t300
  %t304 = add i64 %t303, 1
  %t305 = icmp slt i64 %t304, 1
  %index.room.306 = select i1 %t305, i64 0, i64 %t304  ; the elements
  %index.outside.307 = icmp uge i64 %index.offset.302, %index.room.306
  br i1 %index.outside.307, label %L734, label %L735, !prof !0
L734:
  br label %L707  ; index check failed
L735:
  %t308 = sext i32 256 to i64
  %t309 = sext i32 %a1.first.295 to i64
  %elt.offset.310 = sub nsw i64 %t308, %t309  ; index - A'FIRST
  %a.elt.addr.311 = getelementptr inbounds i32, ptr %a.data.292, i64 %elt.offset.310  ; &A (I)
  %a.elt.312 = load i32, ptr %a.elt.addr.311  ; A (I)
  call void @sparrow__deflate__put_s3583677245(ptr %__frame.into_s12104, ptr %__frame.output_s12105, i32 %a.elt.290, i32 %a.elt.312)
  ret void
}


; ============================================================
; PROCEDURE Add_Run (nested)
  ; [sparrow-deflate.adb:400:7]
; ============================================================
define internal void @add_run_s12130(ptr %__parent_frame, i32 %p0, i32 %p1) {
entry:
  %symbol_s12131 = alloca i32
  %extra_s12132 = alloca i32
  %__frame.run_symbol_s12113 = getelementptr i8, ptr %__parent_frame, i64 264720
  %__frame.run_extra_s12114 = getelementptr i8, ptr %__parent_frame, i64 265984
  %__frame.runs_s12115 = getelementptr i8, ptr %__parent_frame, i64 267248
  %__frame.lengths_count_s12116 = getelementptr i8, ptr %__parent_frame, i64 267256
  store i32 %p0, ptr %symbol_s12131
  store i32 %p1, ptr %extra_s12132
  ; [sparrow-deflate.adb:402:10]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %__frame.runs_s12115
  %t7 = icmp slt i32 %t5, 316
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L739, label %L740  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L739:
  ; [sparrow-deflate.adb:403:13]
  ; ASSIGN Runs :=
  %t10 = load i32, ptr %__frame.runs_s12115
  %t11 = add i32 0, 1
  %t13 = add nsw i32 %t10, %t11  ; wrapping here is erroneous or impossible
  %t17 = icmp sge i32 %t13, 0
  %t18 = icmp sle i32 %t13, 316
  %t19 = and i1 %t17, %t18
  br i1 %t19, label %L742, label %L741, !prof !1
L741:
  br label %L743
L743:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; bound check
  unreachable
L742:
  store i32 %t13, ptr %__frame.runs_s12115  ; assignment
  ; [sparrow-deflate.adb:404:13]
  ; ASSIGN indexed/slice :=
  %t22 = load i32, ptr %__frame.runs_s12115
  %index.below.first = icmp slt i32 %t22, 1
  %index.above.last = icmp sgt i32 %t22, 316
  %t25 = or i1 %index.below.first, %index.above.last
  br i1 %t25, label %L744, label %L745, !prof !0
L744:
  br label %L743  ; index check failed
L745:
  %t26 = zext i32 %t22 to i64
  %elt.offset = sub nsw i64 %t26, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i32, ptr %__frame.run_symbol_s12113, i64 %elt.offset  ; &A (I)
  %t29 = load i32, ptr %symbol_s12131, !range !19
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t29, ptr %a.elt.addr  ; assignment
  ; [sparrow-deflate.adb:405:13]
  ; ASSIGN indexed/slice :=
  %t31 = load i32, ptr %__frame.runs_s12115
  %index.below.first.32 = icmp slt i32 %t31, 1
  %index.above.last.33 = icmp sgt i32 %t31, 316
  %t34 = or i1 %index.below.first.32, %index.above.last.33
  br i1 %t34, label %L746, label %L747, !prof !0
L746:
  br label %L743  ; index check failed
L747:
  %t35 = zext i32 %t31 to i64
  %elt.offset.36 = sub nsw i64 %t35, 1  ; index - A'FIRST
  %a.elt.addr.37 = getelementptr inbounds i32, ptr %__frame.run_extra_s12114, i64 %elt.offset.36  ; &A (I)
  %t38 = load i32, ptr %extra_s12132
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t38, ptr %a.elt.addr.37  ; assignment
  ; [sparrow-deflate.adb:406:13]
  ; ASSIGN indexed/slice :=
  %t40 = load i32, ptr %symbol_s12131, !range !19
  %t41 = zext i32 %t40 to i64
  %a.elt.addr.42 = getelementptr inbounds i32, ptr %__frame.lengths_count_s12116, i64 %t41  ; &A (I)
  ; apply Lengths_Count (symbol)
  %t44 = load i32, ptr %symbol_s12131, !range !19
  %t45 = zext i32 %t44 to i64
  %a.elt.addr.46 = getelementptr inbounds i32, ptr %__frame.lengths_count_s12116, i64 %t45  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.46  ; A (I)
  %t48 = add i32 0, 1
  %t50 = add i32 %a.elt, %t48
  store i32 %t50, ptr %a.elt.addr.42  ; assignment
  br label %L738
L740:
  br label %L738
  ; -- END IF
L738:
  ret void
}


; ============================================================
; FUNCTION Data_Cost (nested)
  ; [sparrow-deflate.adb:383:7]
; ============================================================
define internal i64 @data_cost_s12123(ptr %__parent_frame, {ptr, ptr} %p0, {ptr, ptr} %p1) {
entry:
  %litlens_s12124 = alloca {ptr, ptr}
  %distances_s12125 = alloca {ptr, ptr}
  %result_s12126 = alloca i64
  %symbol_s12127 = alloca i32  ; loop parameter
  %symbol_s12128 = alloca i32  ; loop parameter
  %symbol_s12129 = alloca i32  ; loop parameter
  %__frame.litlen_count_s12106 = getelementptr i8, ptr %__parent_frame, i64 262192
  %__frame.distance_count_s12107 = getelementptr i8, ptr %__parent_frame, i64 263336
  store {ptr, ptr} %p0, ptr %litlens_s12124
  store {ptr, ptr} %p1, ptr %distances_s12125
  ; [sparrow-deflate.adb:385:10]
  ; VAR Result : i64
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t6 = sext i32 %t5 to i64
  store i64 %t6, ptr %result_s12126
  ; [sparrow-deflate.adb:387:10]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null = icmp sgt i32 0, 285
  br i1 %Symbol.range.null, label %L753, label %L750, !prof !5  ; -> loop.exit / loop.init
L750:
  store i32 0, ptr %symbol_s12127
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L751
L751:
  %t11 = load i32, ptr %symbol_s12127
  ; [sparrow-deflate.adb:388:13]
  ; ASSIGN Result :=
  %t12 = load i64, ptr %result_s12126
  ; apply Unsigned_64 (type conversion)
  ; apply Litlen_Count (symbol)
  %t14 = load i32, ptr %symbol_s12127, !range !21
  %t15 = zext i32 %t14 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %__frame.litlen_count_s12106, i64 %t15  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t18 = zext i32 %a.elt to i64
  ; apply Unsigned_64 (type conversion)
  ; apply Litlens (symbol)
  %t19 = load {ptr, ptr}, ptr %litlens_s12124
  %a.data = extractvalue {ptr, ptr} %t19, 0
  %a.bounds = extractvalue {ptr, ptr} %t19, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t26 = load i32, ptr %symbol_s12127, !range !21
  %a.last = sext i32 %t26 to i64
  %t28 = sext i32 %a1.first to i64
  %t29 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t28  ; index - first
  %t31 = sub i64 %t29, %t28
  %t32 = add i64 %t31, 1
  %t33 = icmp slt i64 %t32, 1
  %index.room = select i1 %t33, i64 0, i64 %t32  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L754, label %L755, !prof !0
L754:
  br label %L756
L756:
  %t36 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t36)  ; index check failed
  unreachable
L755:
  %t37 = sext i32 %t26 to i64
  %t38 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t37, %t38  ; index - A'FIRST
  %a.elt.addr.40 = getelementptr inbounds i32, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt.41 = load i32, ptr %a.elt.addr.40  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t42 = zext i32 %a.elt.41 to i64
  %t44 = mul i64 %t18, %t42
  %t46 = add i64 %t12, %t44
  store i64 %t46, ptr %result_s12126  ; assignment
  br label %L752
L752:
  %Symbol.at.last = icmp eq i32 %t11, 285
  br i1 %Symbol.at.last, label %L753, label %L757  ; -> loop.exit / loop.inc
L757:
  %t49 = add nsw i32 %t11, 1
  store i32 %t49, ptr %symbol_s12127
  br label %L751
L753:
  ; [sparrow-deflate.adb:390:10]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null.52 = icmp sgt i32 0, 28
  br i1 %Symbol.range.null.52, label %L761, label %L758, !prof !5  ; -> loop.exit / loop.init
L758:
  store i32 0, ptr %symbol_s12128
  %iteration.mark.53 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L759
L759:
  %t54 = load i32, ptr %symbol_s12128
  ; [sparrow-deflate.adb:391:13]
  ; ASSIGN Result :=
  %t55 = load i64, ptr %result_s12126
  ; apply Unsigned_64 (type conversion)
  ; apply Litlen_Count (symbol)
  %t57 = add i32 0, 257
  %t58 = load i32, ptr %symbol_s12128, !range !7
  %t60 = add nsw i32 %t57, %t58  ; wrapping here is erroneous or impossible
  %t61 = zext i32 %t60 to i64
  %a.elt.addr.62 = getelementptr inbounds i32, ptr %__frame.litlen_count_s12106, i64 %t61  ; &A (I)
  %a.elt.63 = load i32, ptr %a.elt.addr.62  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t64 = zext i32 %a.elt.63 to i64
  ; apply Unsigned_64 (type conversion)
  ; apply Length_Extra (symbol)
  %t66 = load i32, ptr %symbol_s12128, !range !7
  %t67 = zext i32 %t66 to i64
  %a.elt.addr.68 = getelementptr inbounds i32, ptr @sparrow__deflate__length_extra, i64 %t67  ; &A (I)
  %a.elt.69 = load i32, ptr %a.elt.addr.68  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t70 = zext i32 %a.elt.69 to i64
  %t72 = mul i64 %t64, %t70
  %t74 = add i64 %t55, %t72
  store i64 %t74, ptr %result_s12126  ; assignment
  br label %L760
L760:
  %Symbol.at.last.76 = icmp eq i32 %t54, 28
  br i1 %Symbol.at.last.76, label %L761, label %L762  ; -> loop.exit / loop.inc
L762:
  %t77 = add nsw i32 %t54, 1
  store i32 %t77, ptr %symbol_s12128
  br label %L759
L761:
  ; [sparrow-deflate.adb:393:10]
  ; FOR Symbol IN  ... LOOP
  ; -- storage for loop parameter Symbol
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Symbol.range.null.80 = icmp sgt i32 0, 29
  br i1 %Symbol.range.null.80, label %L766, label %L763, !prof !5  ; -> loop.exit / loop.init
L763:
  store i32 0, ptr %symbol_s12129
  %iteration.mark.81 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L764
L764:
  %t82 = load i32, ptr %symbol_s12129
  ; [sparrow-deflate.adb:394:13]
  ; ASSIGN Result :=
  %t83 = load i64, ptr %result_s12126
  ; apply Unsigned_64 (type conversion)
  ; apply Distance_Count (symbol)
  %t85 = load i32, ptr %symbol_s12129, !range !9
  %t86 = zext i32 %t85 to i64
  %a.elt.addr.87 = getelementptr inbounds i32, ptr %__frame.distance_count_s12107, i64 %t86  ; &A (I)
  %a.elt.88 = load i32, ptr %a.elt.addr.87  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t89 = zext i32 %a.elt.88 to i64
  ; apply Unsigned_64 (type conversion)
  ; apply Distances (symbol)
  %t90 = load {ptr, ptr}, ptr %distances_s12125
  %a.data.91 = extractvalue {ptr, ptr} %t90, 0
  %a.bounds.92 = extractvalue {ptr, ptr} %t90, 1
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.92, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.92, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t97 = load i32, ptr %symbol_s12129, !range !9
  %a.last.98 = sext i32 %t97 to i64
  %t99 = sext i32 %a1.first.94 to i64
  %t100 = sext i32 %a1.last.96 to i64
  %index.offset.101 = sub i64 %a.last.98, %t99  ; index - first
  %t102 = sub i64 %t100, %t99
  %t103 = add i64 %t102, 1
  %t104 = icmp slt i64 %t103, 1
  %index.room.105 = select i1 %t104, i64 0, i64 %t103  ; the elements
  %index.outside.106 = icmp uge i64 %index.offset.101, %index.room.105
  br i1 %index.outside.106, label %L767, label %L768, !prof !0
L767:
  br label %L756  ; index check failed
L768:
  %t107 = sext i32 %t97 to i64
  %t108 = sext i32 %a1.first.94 to i64
  %elt.offset.109 = sub nsw i64 %t107, %t108  ; index - A'FIRST
  %a.elt.addr.110 = getelementptr inbounds i32, ptr %a.data.91, i64 %elt.offset.109  ; &A (I)
  %a.elt.111 = load i32, ptr %a.elt.addr.110  ; A (I)
  ; apply Distance_Extra (symbol)
  %t113 = load i32, ptr %symbol_s12129, !range !9
  %t114 = zext i32 %t113 to i64
  %a.elt.addr.115 = getelementptr inbounds i32, ptr @sparrow__deflate__distance_extra, i64 %t114  ; &A (I)
  %a.elt.116 = load i32, ptr %a.elt.addr.115  ; A (I)
  %t118 = add nsw i32 %a.elt.111, %a.elt.116  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to Unsigned_64
  %t119 = zext i32 %t118 to i64
  %t121 = mul i64 %t89, %t119
  %t123 = add i64 %t83, %t121
  store i64 %t123, ptr %result_s12126  ; assignment
  br label %L765
L765:
  %Symbol.at.last.125 = icmp eq i32 %t82, 29
  br i1 %Symbol.at.last.125, label %L766, label %L769  ; -> loop.exit / loop.inc
L769:
  %t126 = add nsw i32 %t82, 1
  store i32 %t126, ptr %symbol_s12129
  br label %L764
L766:
  ; [sparrow-deflate.adb:397:10]
  ; RETURN from Data_Cost
  %t127 = load i64, ptr %result_s12126
  ; bound check omitted: the operands confine the value to Unsigned_64
  ret i64 %t127
}


; ============================================================
; FUNCTION Hash_At
  ; [sparrow-deflate.adb:575:4]
; ============================================================
define i16 @sparrow__deflate__hash_at_s2715343188({ptr, ptr} %p0, i32 %p1, i32 %p2) {
entry:
  %input_s12165 = alloca {ptr, ptr}
  %position_s12166 = alloca i32
  %width_s12167 = alloca i32
  %value_s12168 = alloca i32
  store {ptr, ptr} %p0, ptr %input_s12165
  store i32 %p1, ptr %position_s12166
  store i32 %p2, ptr %width_s12167
  ; [sparrow-deflate.adb:577:7]
  ; CONST Value : i32
  ; apply Unsigned_32 (type conversion)
  ; apply Input (symbol)
  %t6 = load {ptr, ptr}, ptr %input_s12165
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t13 = load i32, ptr %position_s12166, !range !15
  %a.last = sext i32 %t13 to i64
  %t15 = sext i32 %a1.first to i64
  %t16 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t15  ; index - first
  %t18 = sub i64 %t16, %t15
  %t19 = add i64 %t18, 1
  %t20 = icmp slt i64 %t19, 1
  %index.room = select i1 %t20, i64 0, i64 %t19  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L772, label %L773, !prof !0
L772:
  br label %L774
L774:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; index check failed
  unreachable
L773:
  %t24 = sext i32 %t13 to i64
  %t25 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t24, %t25  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t29 = zext i8 %a.elt to i32
  %t32 = icmp uge i32 %t29, 0
  %t33 = icmp sge i32 %t29, 0
  %t34 = and i1 %t33, %t32
  %t35 = icmp ule i32 %t29, 4294967295
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L776, label %L775, !prof !1
L775:
  br label %L774  ; bound check
L776:
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Input (symbol)
  %t38 = load {ptr, ptr}, ptr %input_s12165
  %a.data.39 = extractvalue {ptr, ptr} %t38, 0
  %a.bounds.40 = extractvalue {ptr, ptr} %t38, 1
  %a1.first.addr.41 = getelementptr inbounds i32, ptr %a.bounds.40, i32 0
  %a1.first.42 = load i32, ptr %a1.first.addr.41
  %a1.last.addr.43 = getelementptr inbounds i32, ptr %a.bounds.40, i32 1
  %a1.last.44 = load i32, ptr %a1.last.addr.43
  %t45 = load i32, ptr %position_s12166, !range !15
  %t46 = add i32 0, 1
  %t48 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t45, i32 %t46)
  %t49 = extractvalue {i32, i1} %t48, 0
  %t50 = extractvalue {i32, i1} %t48, 1
  br i1 %t50, label %L777, label %L778, !prof !0
L777:
  br label %L774  ; arithmetic overflow
L778:
  %a.last.51 = sext i32 %t49 to i64
  %t52 = sext i32 %a1.first.42 to i64
  %t53 = sext i32 %a1.last.44 to i64
  %index.offset.54 = sub i64 %a.last.51, %t52  ; index - first
  %t55 = sub i64 %t53, %t52
  %t56 = add i64 %t55, 1
  %t57 = icmp slt i64 %t56, 1
  %index.room.58 = select i1 %t57, i64 0, i64 %t56  ; the elements
  %index.outside.59 = icmp uge i64 %index.offset.54, %index.room.58
  br i1 %index.outside.59, label %L779, label %L780, !prof !0
L779:
  br label %L774  ; index check failed
L780:
  %t60 = sext i32 %t49 to i64
  %t61 = sext i32 %a1.first.42 to i64
  %elt.offset.62 = sub nsw i64 %t60, %t61  ; index - A'FIRST
  %a.elt.addr.63 = getelementptr inbounds i8, ptr %a.data.39, i64 %elt.offset.62  ; &A (I)
  %a.elt.64 = load i8, ptr %a.elt.addr.63  ; A (I)
  %t65 = zext i8 %a.elt.64 to i32
  %t68 = icmp uge i32 %t65, 0
  %t69 = icmp sge i32 %t65, 0
  %t70 = and i1 %t69, %t68
  %t71 = icmp ule i32 %t65, 4294967295
  %t72 = and i1 %t70, %t71
  br i1 %t72, label %L782, label %L781, !prof !1
L781:
  br label %L774  ; bound check
L782:
  %t73 = add i32 0, 8
  %t76 = icmp sge i32 %t73, 0
  %t77 = icmp sle i32 %t73, 2147483647
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L784, label %L783, !prof !1
L783:
  br label %L774  ; bound check
L784:
  %t79 = call i32 @interfaces__shift_left_s3803206274(i32 %t65, i32 %t73)
  %t80 = or i32 %t29, %t79
  ; apply Shift_Left (function)
  ; apply Unsigned_32 (type conversion)
  ; apply Input (symbol)
  %t82 = load {ptr, ptr}, ptr %input_s12165
  %a.data.83 = extractvalue {ptr, ptr} %t82, 0
  %a.bounds.84 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr.85 = getelementptr inbounds i32, ptr %a.bounds.84, i32 0
  %a1.first.86 = load i32, ptr %a1.first.addr.85
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.84, i32 1
  %a1.last.88 = load i32, ptr %a1.last.addr.87
  %t89 = load i32, ptr %position_s12166, !range !15
  %t90 = add i32 0, 2
  %t92 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t89, i32 %t90)
  %t93 = extractvalue {i32, i1} %t92, 0
  %t94 = extractvalue {i32, i1} %t92, 1
  br i1 %t94, label %L785, label %L786, !prof !0
L785:
  br label %L774  ; arithmetic overflow
L786:
  %a.last.95 = sext i32 %t93 to i64
  %t96 = sext i32 %a1.first.86 to i64
  %t97 = sext i32 %a1.last.88 to i64
  %index.offset.98 = sub i64 %a.last.95, %t96  ; index - first
  %t99 = sub i64 %t97, %t96
  %t100 = add i64 %t99, 1
  %t101 = icmp slt i64 %t100, 1
  %index.room.102 = select i1 %t101, i64 0, i64 %t100  ; the elements
  %index.outside.103 = icmp uge i64 %index.offset.98, %index.room.102
  br i1 %index.outside.103, label %L787, label %L788, !prof !0
L787:
  br label %L774  ; index check failed
L788:
  %t104 = sext i32 %t93 to i64
  %t105 = sext i32 %a1.first.86 to i64
  %elt.offset.106 = sub nsw i64 %t104, %t105  ; index - A'FIRST
  %a.elt.addr.107 = getelementptr inbounds i8, ptr %a.data.83, i64 %elt.offset.106  ; &A (I)
  %a.elt.108 = load i8, ptr %a.elt.addr.107  ; A (I)
  %t109 = zext i8 %a.elt.108 to i32
  %t112 = icmp uge i32 %t109, 0
  %t113 = icmp sge i32 %t109, 0
  %t114 = and i1 %t113, %t112
  %t115 = icmp ule i32 %t109, 4294967295
  %t116 = and i1 %t114, %t115
  br i1 %t116, label %L790, label %L789, !prof !1
L789:
  br label %L774  ; bound check
L790:
  %t117 = add i32 0, 16
  %t120 = icmp sge i32 %t117, 0
  %t121 = icmp sle i32 %t117, 2147483647
  %t122 = and i1 %t120, %t121
  br i1 %t122, label %L792, label %L791, !prof !1
L791:
  br label %L774  ; bound check
L792:
  %t123 = call i32 @interfaces__shift_left_s3803206274(i32 %t109, i32 %t117)
  %t124 = or i32 %t80, %t123
  store i32 %t124, ptr %value_s12168
  ; [sparrow-deflate.adb:582:7]
  ; RETURN from Hash_At
  ; apply Hash_Index (type conversion)
  ; apply Shift_Right (function)
  %t125 = load i32, ptr %value_s12168
  %t126 = add i64 0, 2654435761
  %t128 = zext i32 %t125 to i64
  %t129 = mul i64 %t128, %t126
  %t130 = and i64 %t129, 4294967295  ; wrap at the modulus
  %t131 = trunc i64 %t130 to i32
  %t132 = add i32 0, 32
  %t133 = load i32, ptr %width_s12167, !range !22
  %t135 = sub nsw i32 %t132, %t133  ; wrapping here is erroneous or impossible
  %t136 = call i32 @interfaces__shift_right_s3803206274(i32 %t131, i32 %t135)
  %t139 = zext i16 0 to i32
  %t140 = zext i16 32767 to i32
  %t141 = icmp uge i32 %t136, %t139
  %t142 = icmp ule i32 %t136, %t140
  %t143 = and i1 %t141, %t142
  br i1 %t143, label %L794, label %L793, !prof !1
L793:
  br label %L774  ; bound check
L794:
  %t144 = trunc i32 %t136 to i16
  ; bound check omitted: the operands confine the value to Hash_Index
  ret i16 %t144
}


; ============================================================
; FUNCTION Offset_Of
  ; [sparrow-deflate.adb:586:4]
; ============================================================
define i32 @sparrow__deflate__offset_of_s4141967080({ptr, ptr} %p0, i32 %p1) inlinehint {
entry:
  %input_s12170 = alloca {ptr, ptr}
  %position_s12171 = alloca i32
  store {ptr, ptr} %p0, ptr %input_s12170
  store i32 %p1, ptr %position_s12171
  ; [sparrow-deflate.adb:587:19]
  ; RETURN from Offset_Of
  ; apply Unsigned_32 (type conversion)
  %t5 = load i32, ptr %position_s12171, !range !15
  %t7 = load {ptr, ptr}, ptr %input_s12170
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t12 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t5, i32 %a1.first)
  %t13 = extractvalue {i32, i1} %t12, 0
  %t14 = extractvalue {i32, i1} %t12, 1
  br i1 %t14, label %L797, label %L798, !prof !0
L797:
  br label %L799
L799:
  %t15 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t15)  ; arithmetic overflow
  unreachable
L798:
  %t16 = add i32 0, 1
  %t18 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t13, i32 %t16)
  %t19 = extractvalue {i32, i1} %t18, 0
  %t20 = extractvalue {i32, i1} %t18, 1
  br i1 %t20, label %L800, label %L801, !prof !0
L800:
  br label %L799  ; arithmetic overflow
L801:
  %t23 = icmp uge i32 %t19, 0
  %t24 = icmp sge i32 %t19, 0
  %t25 = and i1 %t24, %t23
  %t26 = icmp ule i32 %t19, 4294967295
  %t27 = and i1 %t25, %t26
  br i1 %t27, label %L803, label %L802, !prof !1
L802:
  br label %L799  ; bound check
L803:
  ; bound check omitted: the operands confine the value to Unsigned_32
  ret i32 %t19
}


; ============================================================
; PROCEDURE Insert
  ; [sparrow-deflate.adb:589:4]
; ============================================================
define void @sparrow__deflate__insert_s3824201858(ptr nonnull noalias nocapture dereferenceable(262144) %p0, {ptr, ptr} %p1, i32 %p2, i16 %p3) {
entry:
  %input_s12174 = alloca {ptr, ptr}
  %position_s12175 = alloca i32
  %hash_s12176 = alloca i16
  %offset_s12177 = alloca i32
  %latest_s12178 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L805, label %L804, !prof !1  ; stack extent probe
L804:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L805
L805:
  %work_s12173 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %input_s12174
  store i32 %p2, ptr %position_s12175
  store i16 %p3, ptr %hash_s12176
  ; [sparrow-deflate.adb:591:7]
  ; CONST Offset : i32
  ; apply Offset_Of (function)
  %t5 = load {ptr, ptr}, ptr %input_s12174
  %t6 = load i32, ptr %position_s12175, !range !15
  %t7 = call i32 @sparrow__deflate__offset_of_s4141967080({ptr, ptr} %t5, i32 %t6)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t7, ptr %offset_s12177
  ; [sparrow-deflate.adb:592:7]
  ; CONST Latest : i32
  %t9 = getelementptr i8, ptr %work_s12173, i64 0  ; field
  %t10 = load i16, ptr %hash_s12176, !range !23
  %t11 = zext i16 %t10 to i32
  %t12 = zext i32 %t11 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %t9, i64 %t12  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %a.elt, ptr %latest_s12178
  ; [sparrow-deflate.adb:594:7]
  ; ASSIGN indexed/slice :=
  %t16 = getelementptr i8, ptr %work_s12173, i64 131072  ; field
  ; apply Window_Index (type conversion)
  %t17 = load i32, ptr %offset_s12177
  %t18 = add i32 0, 1
  %t20 = sub i32 %t17, %t18
  %t22 = urem i32 %t20, 32768
  %t25 = zext i16 0 to i32
  %t26 = zext i16 32767 to i32
  %t27 = icmp uge i32 %t22, %t25
  %t28 = icmp ule i32 %t22, %t26
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L807, label %L806, !prof !1
L806:
  br label %L808
L808:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; bound check
  unreachable
L807:
  %t31 = trunc i32 %t22 to i16
  %t32 = zext i16 %t31 to i32
  %t33 = zext i32 %t32 to i64
  %a.elt.addr.34 = getelementptr inbounds i16, ptr %t16, i64 %t33  ; &A (I)
  ; [sparrow-deflate.adb:595:10]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t35 = load i32, ptr %latest_s12178
  %t36 = add i32 0, 0
  %t37 = icmp ne i32 %t35, %t36
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br label %Landthen_check812
Landthen_check812:
  br i1 %t39, label %Landthen_right810, label %Landthen_done811
Landthen_right810:
  %t40 = load i32, ptr %latest_s12178
  %t41 = load i32, ptr %offset_s12177
  %t42 = icmp ult i32 %t40, %t41
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br label %Landthen_merge813
Landthen_merge813:
  br label %Landthen_done811
Landthen_done811:
  %t45 = phi i1 [ false, %Landthen_check812 ], [ %t44, %Landthen_merge813 ]
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Landthen_check816
Landthen_check816:
  br i1 %t47, label %Landthen_right814, label %Landthen_done815
Landthen_right814:
  %t48 = load i32, ptr %offset_s12177
  %t49 = load i32, ptr %latest_s12178
  %t51 = sub i32 %t48, %t49
  %t52 = add i32 0, 32767
  %t53 = icmp ule i32 %t51, %t52
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Landthen_merge817
Landthen_merge817:
  br label %Landthen_done815
Landthen_done815:
  %t56 = phi i1 [ false, %Landthen_check816 ], [ %t55, %Landthen_merge817 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L818, label %L819  ; IF expression condition
L818:
  ; apply Unsigned_16 (type conversion)
  %t59 = load i32, ptr %offset_s12177
  %t60 = load i32, ptr %latest_s12178
  %t62 = sub i32 %t59, %t60
  %t65 = zext i16 0 to i32
  %t66 = zext i16 65535 to i32
  %t67 = icmp uge i32 %t62, %t65
  %t68 = icmp ule i32 %t62, %t66
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L821, label %L820, !prof !1
L820:
  br label %L808  ; bound check
L821:
  %t70 = trunc i32 %t62 to i16
  br label %L822
L822:
  br label %L809
L819:
  %t71 = add i32 0, 0
  %t72 = trunc i32 %t71 to i16
  br label %L823
L823:
  br label %L809
L809:
  %t73 = phi i16 [ %t70, %L822 ], [ %t72, %L823 ]
  store i16 %t73, ptr %a.elt.addr.34  ; assignment
  ; [sparrow-deflate.adb:597:7]
  ; ASSIGN indexed/slice :=
  %t75 = getelementptr i8, ptr %work_s12173, i64 0  ; field
  %t76 = load i16, ptr %hash_s12176, !range !23
  %t77 = zext i16 %t76 to i32
  %t78 = zext i32 %t77 to i64
  %a.elt.addr.79 = getelementptr inbounds i32, ptr %t75, i64 %t78  ; &A (I)
  %t80 = load i32, ptr %offset_s12177
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t80, ptr %a.elt.addr.79  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Find
  ; [sparrow-deflate.adb:601:4]
; ============================================================
define void @sparrow__deflate__find_s2156681900(ptr nonnull readonly nocapture dereferenceable(262144) %p0, {ptr, ptr} %p1, i32 %p2, i16 %p3, ptr nonnull noalias nocapture dereferenceable(4) %p4, ptr nonnull noalias nocapture dereferenceable(4) %p5) {
entry:
  %input_s12181 = alloca {ptr, ptr}
  %position_s12182 = alloca i32
  %hash_s12183 = alloca i16
  %room_s12186 = alloca i32
  %offset_s12187 = alloca i32
  %candidate_s12188 = alloca i32
  %best_s12189 = alloca i32
  %tries_s12190 = alloca i32  ; loop parameter
  %start_s12191 = alloca i32
  %run_s12192 = alloca i32
  %step_s12193 = alloca i16
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L825, label %L824, !prof !1  ; stack extent probe
L824:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L825
L825:
  %work_s12180 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %input_s12181
  store i32 %p2, ptr %position_s12182
  store i16 %p3, ptr %hash_s12183
  %length_s12184 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  %distance_s12185 = getelementptr i8, ptr %p5, i64 0  ; by-ref param
  ; [sparrow-deflate.adb:609:7]
  ; CONST Room : i32
  %t8 = load {ptr, ptr}, ptr %input_s12181
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t12 = load i32, ptr %position_s12182, !range !15
  %t14 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last, i32 %t12)
  %t15 = extractvalue {i32, i1} %t14, 0
  %t16 = extractvalue {i32, i1} %t14, 1
  br i1 %t16, label %L826, label %L827, !prof !0
L826:
  br label %L828
L828:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; arithmetic overflow
  unreachable
L827:
  %t18 = add i32 0, 1
  %t20 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t15, i32 %t18)
  %t21 = extractvalue {i32, i1} %t20, 0
  %t22 = extractvalue {i32, i1} %t20, 1
  br i1 %t22, label %L829, label %L830, !prof !0
L829:
  br label %L828  ; arithmetic overflow
L830:
  %t23 = icmp slt i32 258, %t21
  %t5 = select i1 %t23, i32 258, i32 %t21  ; 'MIN
  %t26 = icmp sge i32 %t5, 0
  %t27 = icmp sle i32 %t5, 2147483647
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L832, label %L831, !prof !1
L831:
  br label %L828  ; bound check
L832:
  store i32 %t5, ptr %room_s12186
  ; [sparrow-deflate.adb:610:7]
  ; CONST Offset : i32
  ; apply Offset_Of (function)
  %t29 = load {ptr, ptr}, ptr %input_s12181
  %t30 = load i32, ptr %position_s12182, !range !15
  %t31 = call i32 @sparrow__deflate__offset_of_s4141967080({ptr, ptr} %t29, i32 %t30)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t31, ptr %offset_s12187
  ; [sparrow-deflate.adb:611:7]
  ; VAR Candidate : i32
  %t33 = getelementptr i8, ptr %work_s12180, i64 0  ; field
  %t34 = load i16, ptr %hash_s12183, !range !23
  %t35 = zext i16 %t34 to i32
  %t36 = zext i32 %t35 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %t33, i64 %t36  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %a.elt, ptr %candidate_s12188
  ; [sparrow-deflate.adb:612:7]
  ; VAR Best : i32
  %t39 = add i32 0, 2
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t39, ptr %best_s12189
  ; [sparrow-deflate.adb:614:7]
  ; ASSIGN Length :=
  %t40 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t40, ptr %length_s12184  ; assignment
  ; [sparrow-deflate.adb:615:7]
  ; ASSIGN Distance :=
  %t42 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t42, ptr %distance_s12185  ; assignment
  ; [sparrow-deflate.adb:616:7]
  ; FOR Tries IN  ... LOOP
  ; -- storage for loop parameter Tries
  ; -- compute range bounds
  %t44 = add i32 0, 1
  ; -- loop.entry: no iteration at all if the range is null
  %Tries.range.null = icmp sgt i32 %t44, 8
  br i1 %Tries.range.null, label %L836, label %L833, !prof !5  ; -> loop.exit / loop.init
L833:
  store i32 %t44, ptr %tries_s12190
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L834
L834:
  %t48 = load i32, ptr %tries_s12190
  ; [sparrow-deflate.adb:617:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t49 = load i32, ptr %candidate_s12188
  %t50 = add i32 0, 0
  %t51 = icmp eq i32 %t49, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Lorelse_check839
Lorelse_check839:
  br i1 %t53, label %Lorelse_done838, label %Lorelse_right837
Lorelse_right837:
  %t54 = load i32, ptr %candidate_s12188
  %t55 = load i32, ptr %offset_s12187
  %t56 = icmp uge i32 %t54, %t55
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br label %Lorelse_merge840
Lorelse_merge840:
  br label %Lorelse_done838
Lorelse_done838:
  %t59 = phi i1 [ true, %Lorelse_check839 ], [ %t58, %Lorelse_merge840 ]
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br label %Lorelse_check843
Lorelse_check843:
  br i1 %t61, label %Lorelse_done842, label %Lorelse_right841
Lorelse_right841:
  %t62 = load i32, ptr %offset_s12187
  %t63 = load i32, ptr %candidate_s12188
  %t65 = sub i32 %t62, %t63
  %t67 = icmp uge i32 %t65, 32768
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br label %Lorelse_merge844
Lorelse_merge844:
  br label %Lorelse_done842
Lorelse_done842:
  %t70 = phi i1 [ true, %Lorelse_check843 ], [ %t69, %Lorelse_merge844 ]
  %t71 = zext i1 %t70 to i8
  %t72 = icmp ne i8 %t71, 0
  br label %Lorelse_check847
Lorelse_check847:
  br i1 %t72, label %Lorelse_done846, label %Lorelse_right845
Lorelse_right845:
  %t73 = load i32, ptr %best_s12189, !range !13
  %t74 = load i32, ptr %room_s12186, !range !13
  %t75 = icmp sge i32 %t73, %t74
  %t76 = zext i1 %t75 to i8
  %t77 = icmp ne i8 %t76, 0
  br label %Lorelse_merge848
Lorelse_merge848:
  br label %Lorelse_done846
Lorelse_done846:
  %t78 = phi i1 [ true, %Lorelse_check847 ], [ %t77, %Lorelse_merge848 ]
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L836, label %L849
L849:
  ; [sparrow-deflate.adb:619:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:620:13]
  ; CONST Start : i32
  %t82 = load {ptr, ptr}, ptr %input_s12181
  %a.bounds.83 = extractvalue {ptr, ptr} %t82, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  ; apply NATURAL (type conversion)
  %t86 = load i32, ptr %candidate_s12188
  %t89 = zext i32 %t86 to i64
  %t90 = sext i32 0 to i64
  %t91 = sext i32 2147483647 to i64
  %t92 = icmp sge i64 %t89, %t90
  %t93 = icmp sle i64 %t89, %t91
  %t94 = and i1 %t92, %t93
  br i1 %t94, label %L851, label %L850, !prof !1
L850:
  br label %L828  ; bound check
L851:
  %t96 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first, i32 %t86)
  %t97 = extractvalue {i32, i1} %t96, 0
  %t98 = extractvalue {i32, i1} %t96, 1
  br i1 %t98, label %L852, label %L853, !prof !0
L852:
  br label %L828  ; arithmetic overflow
L853:
  %t99 = add i32 0, 1
  %t101 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t97, i32 %t99)
  %t102 = extractvalue {i32, i1} %t101, 0
  %t103 = extractvalue {i32, i1} %t101, 1
  br i1 %t103, label %L854, label %L855, !prof !0
L854:
  br label %L828  ; arithmetic overflow
L855:
  store i32 %t102, ptr %start_s12191
  ; [sparrow-deflate.adb:621:13]
  ; VAR Run : i32
  %t104 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t104, ptr %run_s12192
  ; [sparrow-deflate.adb:623:13]
  ; IF statement
  ; -- evaluate condition
  ; apply Input (symbol)
  %t105 = load {ptr, ptr}, ptr %input_s12181
  %a.data = extractvalue {ptr, ptr} %t105, 0
  %a.bounds.107 = extractvalue {ptr, ptr} %t105, 1
  %a1.first.addr.108 = getelementptr inbounds i32, ptr %a.bounds.107, i32 0
  %a1.first.109 = load i32, ptr %a1.first.addr.108
  %a1.last.addr.110 = getelementptr inbounds i32, ptr %a.bounds.107, i32 1
  %a1.last.111 = load i32, ptr %a1.last.addr.110
  %t112 = load i32, ptr %start_s12191, !range !15
  %t113 = load i32, ptr %best_s12189, !range !13
  %t115 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t112, i32 %t113)
  %t116 = extractvalue {i32, i1} %t115, 0
  %t117 = extractvalue {i32, i1} %t115, 1
  br i1 %t117, label %L857, label %L858, !prof !0
L857:
  br label %L828  ; arithmetic overflow
L858:
  %a.last = sext i32 %t116 to i64
  %t119 = sext i32 %a1.first.109 to i64
  %t120 = sext i32 %a1.last.111 to i64
  %index.offset = sub i64 %a.last, %t119  ; index - first
  %t122 = sub i64 %t120, %t119
  %t123 = add i64 %t122, 1
  %t124 = icmp slt i64 %t123, 1
  %index.room = select i1 %t124, i64 0, i64 %t123  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L859, label %L860, !prof !0
L859:
  br label %L828  ; index check failed
L860:
  %t127 = sext i32 %t116 to i64
  %t128 = sext i32 %a1.first.109 to i64
  %elt.offset = sub nsw i64 %t127, %t128  ; index - A'FIRST
  %a.elt.addr.130 = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt.131 = load i8, ptr %a.elt.addr.130  ; A (I)
  ; apply Input (symbol)
  %t132 = load {ptr, ptr}, ptr %input_s12181
  %a.data.133 = extractvalue {ptr, ptr} %t132, 0
  %a.bounds.134 = extractvalue {ptr, ptr} %t132, 1
  %a1.first.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 0
  %a1.first.136 = load i32, ptr %a1.first.addr.135
  %a1.last.addr.137 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.138 = load i32, ptr %a1.last.addr.137
  %t139 = load i32, ptr %position_s12182, !range !15
  %t140 = load i32, ptr %best_s12189, !range !13
  %t142 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t139, i32 %t140)
  %t143 = extractvalue {i32, i1} %t142, 0
  %t144 = extractvalue {i32, i1} %t142, 1
  br i1 %t144, label %L861, label %L862, !prof !0
L861:
  br label %L828  ; arithmetic overflow
L862:
  %a.last.145 = sext i32 %t143 to i64
  %t146 = sext i32 %a1.first.136 to i64
  %t147 = sext i32 %a1.last.138 to i64
  %index.offset.148 = sub i64 %a.last.145, %t146  ; index - first
  %t149 = sub i64 %t147, %t146
  %t150 = add i64 %t149, 1
  %t151 = icmp slt i64 %t150, 1
  %index.room.152 = select i1 %t151, i64 0, i64 %t150  ; the elements
  %index.outside.153 = icmp uge i64 %index.offset.148, %index.room.152
  br i1 %index.outside.153, label %L863, label %L864, !prof !0
L863:
  br label %L828  ; index check failed
L864:
  %t154 = sext i32 %t143 to i64
  %t155 = sext i32 %a1.first.136 to i64
  %elt.offset.156 = sub nsw i64 %t154, %t155  ; index - A'FIRST
  %a.elt.addr.157 = getelementptr inbounds i8, ptr %a.data.133, i64 %elt.offset.156  ; &A (I)
  %a.elt.158 = load i8, ptr %a.elt.addr.157  ; A (I)
  %t159 = icmp eq i8 %a.elt.131, %a.elt.158
  %t160 = zext i1 %t159 to i8
  %t161 = icmp ne i8 %t160, 0
  br i1 %t161, label %L865, label %L866  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L865:
  ; [sparrow-deflate.adb:624:16]
  ; LOOP (anonymous)
  %iteration.mark.162 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L867
  ; -- loop header (L867)
L867:
  ; -- WHILE condition
  %t163 = load i32, ptr %run_s12192, !range !13
  %t164 = load i32, ptr %room_s12186, !range !13
  %t165 = icmp slt i32 %t163, %t164
  %t166 = zext i1 %t165 to i8
  %t167 = icmp ne i8 %t166, 0
  br label %Landthen_check872
Landthen_check872:
  br i1 %t167, label %Landthen_right870, label %Landthen_done871
Landthen_right870:
  ; apply Input (symbol)
  %t168 = load {ptr, ptr}, ptr %input_s12181
  %a.data.169 = extractvalue {ptr, ptr} %t168, 0
  %a.bounds.170 = extractvalue {ptr, ptr} %t168, 1
  %a1.first.addr.171 = getelementptr inbounds i32, ptr %a.bounds.170, i32 0
  %a1.first.172 = load i32, ptr %a1.first.addr.171
  %a1.last.addr.173 = getelementptr inbounds i32, ptr %a.bounds.170, i32 1
  %a1.last.174 = load i32, ptr %a1.last.addr.173
  %t175 = load i32, ptr %start_s12191, !range !15
  %t176 = load i32, ptr %run_s12192, !range !13
  %t178 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t175, i32 %t176)
  %t179 = extractvalue {i32, i1} %t178, 0
  %t180 = extractvalue {i32, i1} %t178, 1
  br i1 %t180, label %L873, label %L874, !prof !0
L873:
  br label %L828  ; arithmetic overflow
L874:
  %a.last.181 = sext i32 %t179 to i64
  %t182 = sext i32 %a1.first.172 to i64
  %t183 = sext i32 %a1.last.174 to i64
  %index.offset.184 = sub i64 %a.last.181, %t182  ; index - first
  %t185 = sub i64 %t183, %t182
  %t186 = add i64 %t185, 1
  %t187 = icmp slt i64 %t186, 1
  %index.room.188 = select i1 %t187, i64 0, i64 %t186  ; the elements
  %index.outside.189 = icmp uge i64 %index.offset.184, %index.room.188
  br i1 %index.outside.189, label %L875, label %L876, !prof !0
L875:
  br label %L828  ; index check failed
L876:
  %t190 = sext i32 %t179 to i64
  %t191 = sext i32 %a1.first.172 to i64
  %elt.offset.192 = sub nsw i64 %t190, %t191  ; index - A'FIRST
  %a.elt.addr.193 = getelementptr inbounds i8, ptr %a.data.169, i64 %elt.offset.192  ; &A (I)
  %a.elt.194 = load i8, ptr %a.elt.addr.193  ; A (I)
  ; apply Input (symbol)
  %t195 = load {ptr, ptr}, ptr %input_s12181
  %a.data.196 = extractvalue {ptr, ptr} %t195, 0
  %a.bounds.197 = extractvalue {ptr, ptr} %t195, 1
  %a1.first.addr.198 = getelementptr inbounds i32, ptr %a.bounds.197, i32 0
  %a1.first.199 = load i32, ptr %a1.first.addr.198
  %a1.last.addr.200 = getelementptr inbounds i32, ptr %a.bounds.197, i32 1
  %a1.last.201 = load i32, ptr %a1.last.addr.200
  %t202 = load i32, ptr %position_s12182, !range !15
  %t203 = load i32, ptr %run_s12192, !range !13
  %t205 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t202, i32 %t203)
  %t206 = extractvalue {i32, i1} %t205, 0
  %t207 = extractvalue {i32, i1} %t205, 1
  br i1 %t207, label %L877, label %L878, !prof !0
L877:
  br label %L828  ; arithmetic overflow
L878:
  %a.last.208 = sext i32 %t206 to i64
  %t209 = sext i32 %a1.first.199 to i64
  %t210 = sext i32 %a1.last.201 to i64
  %index.offset.211 = sub i64 %a.last.208, %t209  ; index - first
  %t212 = sub i64 %t210, %t209
  %t213 = add i64 %t212, 1
  %t214 = icmp slt i64 %t213, 1
  %index.room.215 = select i1 %t214, i64 0, i64 %t213  ; the elements
  %index.outside.216 = icmp uge i64 %index.offset.211, %index.room.215
  br i1 %index.outside.216, label %L879, label %L880, !prof !0
L879:
  br label %L828  ; index check failed
L880:
  %t217 = sext i32 %t206 to i64
  %t218 = sext i32 %a1.first.199 to i64
  %elt.offset.219 = sub nsw i64 %t217, %t218  ; index - A'FIRST
  %a.elt.addr.220 = getelementptr inbounds i8, ptr %a.data.196, i64 %elt.offset.219  ; &A (I)
  %a.elt.221 = load i8, ptr %a.elt.addr.220  ; A (I)
  %t222 = icmp eq i8 %a.elt.194, %a.elt.221
  %t223 = zext i1 %t222 to i8
  %t224 = icmp ne i8 %t223, 0
  br label %Landthen_merge881
Landthen_merge881:
  br label %Landthen_done871
Landthen_done871:
  %t225 = phi i1 [ false, %Landthen_check872 ], [ %t224, %Landthen_merge881 ]
  %t226 = zext i1 %t225 to i8
  %t227 = icmp ne i8 %t226, 0
  br i1 %t227, label %L868, label %L869  ; WHILE cond -> body/exit
  ; -- loop body (L868)
L868:
  ; [sparrow-deflate.adb:625:19]
  ; ASSIGN Run :=
  %t228 = load i32, ptr %run_s12192, !range !13
  %t229 = add i32 0, 1
  %t231 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t228, i32 %t229)
  %t232 = extractvalue {i32, i1} %t231, 0
  %t233 = extractvalue {i32, i1} %t231, 1
  br i1 %t233, label %L882, label %L883, !prof !0
L882:
  br label %L828  ; arithmetic overflow
L883:
  %t237 = icmp sge i32 %t232, 0
  %t238 = icmp sle i32 %t232, 2147483647
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L885, label %L884, !prof !1
L884:
  br label %L828  ; bound check
L885:
  store i32 %t232, ptr %run_s12192  ; assignment
  ; -- back to loop header
  br label %L867
  ; -- END LOOP (L869)
L869:
  ; [sparrow-deflate.adb:627:16]
  ; IF statement
  ; -- evaluate condition
  %t240 = load i32, ptr %run_s12192, !range !13
  %t241 = load i32, ptr %best_s12189, !range !13
  %t242 = icmp sgt i32 %t240, %t241
  %t243 = zext i1 %t242 to i8
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L887, label %L888  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L887:
  ; [sparrow-deflate.adb:628:19]
  ; ASSIGN Best :=
  %t245 = load i32, ptr %run_s12192, !range !13
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t245, ptr %best_s12189  ; assignment
  ; [sparrow-deflate.adb:629:19]
  ; ASSIGN Length :=
  %t247 = load i32, ptr %run_s12192, !range !13
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t247, ptr %length_s12184  ; assignment
  ; [sparrow-deflate.adb:630:19]
  ; ASSIGN Distance :=
  %t249 = load i32, ptr %position_s12182, !range !15
  %t250 = load i32, ptr %start_s12191, !range !15
  %t252 = sub nsw i32 %t249, %t250  ; wrapping here is erroneous or impossible
  %t256 = icmp sge i32 %t252, 0
  %t257 = icmp sle i32 %t252, 2147483647
  %t258 = and i1 %t256, %t257
  br i1 %t258, label %L890, label %L889, !prof !1
L889:
  br label %L828  ; bound check
L890:
  store i32 %t252, ptr %distance_s12185  ; assignment
  ; [sparrow-deflate.adb:631:19]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t259 = load i32, ptr %run_s12192, !range !13
  %t261 = icmp sge i32 %t259, 64
  %t262 = zext i1 %t261 to i8
  %t263 = icmp ne i8 %t262, 0
  br i1 %t263, label %L892, label %L891
L892:
  br label %L836
L891:
  br label %L886
L888:
  br label %L886
  ; -- END IF
L886:
  br label %L856
L866:
  br label %L856
  ; -- END IF
L856:
  ; [sparrow-deflate.adb:635:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:636:13]
  ; CONST Step : i16
  %t265 = getelementptr i8, ptr %work_s12180, i64 131072  ; field
  ; apply Window_Index (type conversion)
  %t266 = load i32, ptr %candidate_s12188
  %t267 = add i32 0, 1
  %t269 = sub i32 %t266, %t267
  %t271 = urem i32 %t269, 32768
  %t274 = zext i16 0 to i32
  %t275 = zext i16 32767 to i32
  %t276 = icmp uge i32 %t271, %t274
  %t277 = icmp ule i32 %t271, %t275
  %t278 = and i1 %t276, %t277
  br i1 %t278, label %L894, label %L893, !prof !1
L893:
  br label %L828  ; bound check
L894:
  %t279 = trunc i32 %t271 to i16
  %t280 = zext i16 %t279 to i32
  %t281 = zext i32 %t280 to i64
  %a.elt.addr.282 = getelementptr inbounds i16, ptr %t265, i64 %t281  ; &A (I)
  %a.elt.283 = load i16, ptr %a.elt.addr.282  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %a.elt.283, ptr %step_s12193
  ; [sparrow-deflate.adb:638:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t284 = load i16, ptr %step_s12193
  %t285 = add i32 0, 0
  %t287 = zext i16 %t284 to i32
  %t286 = icmp eq i32 %t287, %t285
  %t288 = zext i1 %t286 to i8
  %t289 = icmp ne i8 %t288, 0
  br label %Lorelse_check897
Lorelse_check897:
  br i1 %t289, label %Lorelse_done896, label %Lorelse_right895
Lorelse_right895:
  ; apply Unsigned_32 (type conversion)
  %t290 = load i16, ptr %step_s12193
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t291 = zext i16 %t290 to i32
  %t292 = load i32, ptr %candidate_s12188
  %t293 = icmp uge i32 %t291, %t292
  %t294 = zext i1 %t293 to i8
  %t295 = icmp ne i8 %t294, 0
  br label %Lorelse_merge898
Lorelse_merge898:
  br label %Lorelse_done896
Lorelse_done896:
  %t296 = phi i1 [ true, %Lorelse_check897 ], [ %t295, %Lorelse_merge898 ]
  %t297 = zext i1 %t296 to i8
  %t298 = icmp ne i8 %t297, 0
  br i1 %t298, label %L900, label %L899
L900:
  br label %L836
L899:
  ; [sparrow-deflate.adb:639:13]
  ; ASSIGN Candidate :=
  %t299 = load i32, ptr %candidate_s12188
  ; apply Unsigned_32 (type conversion)
  %t300 = load i16, ptr %step_s12193
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t301 = zext i16 %t300 to i32
  %t303 = sub i32 %t299, %t301
  store i32 %t303, ptr %candidate_s12188  ; assignment
  br label %L835
L835:
  %Tries.at.last = icmp eq i32 %t48, 8
  br i1 %Tries.at.last, label %L836, label %L901  ; -> loop.exit / loop.inc
L901:
  %t306 = add nsw i32 %t48, 1
  store i32 %t306, ptr %tries_s12190
  br label %L834
L836:
  ret void
}


; ============================================================
; PROCEDURE Compress
  ; [sparrow-deflate.adb:646:4]
; ============================================================
define void @sparrow__deflate__compress_s2626417780(ptr nonnull dereferenceable(262144) %p0, {ptr, ptr} %p1, ptr nonnull %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3, ptr nonnull noalias nocapture dereferenceable(1) %p4) {
entry:
  %__frame_base = alloca i8, i64 262216, align 16
  %into_s12199 = getelementptr i8, ptr %__frame_base, i64 262176  ; Into in the activation record
  %top_s12200 = alloca [8 x i16], align 4
  %count_s12201 = getelementptr i8, ptr %__frame_base, i64 262196  ; Count in the activation record
  %block_start_s12202 = getelementptr i8, ptr %__frame_base, i64 262200  ; Block_Start in the activation record
  %position_s12210 = alloca i32
  %pending_s12211 = alloca i8, align 4
  %held_length_s12212 = alloca i32
  %held_distance_s12213 = alloca i32
  %width_s12214 = alloca i32
  %t226 = alloca i32
  %a.bounds.slot = alloca [2 x i16]  ; bounds for 1 dims
  %length_s12215 = alloca i32
  %distance_s12216 = alloca i32
  %hash_s12217 = alloca i16
  %t334 = alloca i32  ; copy-in/copy-out temp
  %t337 = alloca i32  ; copy-in/copy-out temp
  %covered_s12218 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L903, label %L902, !prof !1  ; stack extent probe
L902:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L903
L903:
  ; Frame for nested function access
  %work_s12194 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %t5 = getelementptr i8, ptr %__frame_base, i64 0
  store ptr %p0, ptr %t5
  %input_s12195 = getelementptr i8, ptr %__frame_base, i64 262144
  store {ptr, ptr} %p1, ptr %input_s12195
  %output_s12196 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %t6 = getelementptr i8, ptr %__frame_base, i64 262160
  store ptr %p2, ptr %t6
  %last_s12197 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %fits_s12198 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-deflate.adb:653:7]
  ; VAR Into : ptr
  %t8 = getelementptr i8, ptr %into_s12199, i64 0  ; field
  %t9 = add i64 0, 0
  store i64 %t9, ptr %t8
  %t10 = getelementptr i8, ptr %into_s12199, i64 8  ; field
  %t11 = add i32 0, 0
  %t14 = icmp sge i32 %t11, 0
  %t15 = icmp sle i32 %t11, 7
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L905, label %L904, !prof !1
L904:
  br label %L906
L906:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L905:
  store i32 %t11, ptr %t10
  %t18 = getelementptr i8, ptr %into_s12199, i64 12  ; field
  %t20 = load {ptr, ptr}, ptr %output_s12196
  %a.bounds = extractvalue {ptr, ptr} %t20, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %t18
  %t24 = getelementptr i8, ptr %into_s12199, i64 16  ; field
  store i8 0, ptr %t24
  ; [sparrow-deflate.adb:654:7]
  ; CONST Top : ptr
  %t27 = add i32 0, 255
  %t28 = trunc i32 %t27 to i16
  %t31 = zext i16 %t28 to i32
  %t32 = zext i16 0 to i32
  %t33 = zext i16 32767 to i32
  %t34 = icmp uge i32 %t31, %t32
  %t35 = icmp ule i32 %t31, %t33
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L908, label %L907, !prof !1
L907:
  br label %L906  ; bound check
L908:
  %t37 = getelementptr i16, ptr %top_s12200, i32 0
  store i16 %t28, ptr %t37
  %t38 = add i32 0, 511
  %t39 = trunc i32 %t38 to i16
  %t42 = zext i16 %t39 to i32
  %t43 = zext i16 0 to i32
  %t44 = zext i16 32767 to i32
  %t45 = icmp uge i32 %t42, %t43
  %t46 = icmp ule i32 %t42, %t44
  %t47 = and i1 %t45, %t46
  br i1 %t47, label %L910, label %L909, !prof !1
L909:
  br label %L906  ; bound check
L910:
  %t48 = getelementptr i16, ptr %top_s12200, i32 1
  store i16 %t39, ptr %t48
  %t49 = add i32 0, 1023
  %t50 = trunc i32 %t49 to i16
  %t53 = zext i16 %t50 to i32
  %t54 = zext i16 0 to i32
  %t55 = zext i16 32767 to i32
  %t56 = icmp uge i32 %t53, %t54
  %t57 = icmp ule i32 %t53, %t55
  %t58 = and i1 %t56, %t57
  br i1 %t58, label %L912, label %L911, !prof !1
L911:
  br label %L906  ; bound check
L912:
  %t59 = getelementptr i16, ptr %top_s12200, i32 2
  store i16 %t50, ptr %t59
  %t60 = add i32 0, 2047
  %t61 = trunc i32 %t60 to i16
  %t64 = zext i16 %t61 to i32
  %t65 = zext i16 0 to i32
  %t66 = zext i16 32767 to i32
  %t67 = icmp uge i32 %t64, %t65
  %t68 = icmp ule i32 %t64, %t66
  %t69 = and i1 %t67, %t68
  br i1 %t69, label %L914, label %L913, !prof !1
L913:
  br label %L906  ; bound check
L914:
  %t70 = getelementptr i16, ptr %top_s12200, i32 3
  store i16 %t61, ptr %t70
  %t71 = add i32 0, 4095
  %t72 = trunc i32 %t71 to i16
  %t75 = zext i16 %t72 to i32
  %t76 = zext i16 0 to i32
  %t77 = zext i16 32767 to i32
  %t78 = icmp uge i32 %t75, %t76
  %t79 = icmp ule i32 %t75, %t77
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L916, label %L915, !prof !1
L915:
  br label %L906  ; bound check
L916:
  %t81 = getelementptr i16, ptr %top_s12200, i32 4
  store i16 %t72, ptr %t81
  %t82 = add i32 0, 8191
  %t83 = trunc i32 %t82 to i16
  %t86 = zext i16 %t83 to i32
  %t87 = zext i16 0 to i32
  %t88 = zext i16 32767 to i32
  %t89 = icmp uge i32 %t86, %t87
  %t90 = icmp ule i32 %t86, %t88
  %t91 = and i1 %t89, %t90
  br i1 %t91, label %L918, label %L917, !prof !1
L917:
  br label %L906  ; bound check
L918:
  %t92 = getelementptr i16, ptr %top_s12200, i32 5
  store i16 %t83, ptr %t92
  %t93 = add i32 0, 16383
  %t94 = trunc i32 %t93 to i16
  %t97 = zext i16 %t94 to i32
  %t98 = zext i16 0 to i32
  %t99 = zext i16 32767 to i32
  %t100 = icmp uge i32 %t97, %t98
  %t101 = icmp ule i32 %t97, %t99
  %t102 = and i1 %t100, %t101
  br i1 %t102, label %L920, label %L919, !prof !1
L919:
  br label %L906  ; bound check
L920:
  %t103 = getelementptr i16, ptr %top_s12200, i32 6
  store i16 %t94, ptr %t103
  %t104 = add i32 0, 32767
  %t105 = trunc i32 %t104 to i16
  %t108 = zext i16 %t105 to i32
  %t109 = zext i16 0 to i32
  %t110 = zext i16 32767 to i32
  %t111 = icmp uge i32 %t108, %t109
  %t112 = icmp ule i32 %t108, %t110
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L922, label %L921, !prof !1
L921:
  br label %L906  ; bound check
L922:
  %t114 = getelementptr i16, ptr %top_s12200, i32 7
  store i16 %t105, ptr %t114
  ; [sparrow-deflate.adb:656:7]
  ; VAR Count : i32
  %t115 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t115, ptr %count_s12201
  ; [sparrow-deflate.adb:657:7]
  ; VAR Block_Start : i32
  %t117 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.118 = extractvalue {ptr, ptr} %t117, 1
  %a1.first.addr.119 = getelementptr inbounds i32, ptr %a.bounds.118, i32 0
  %a1.first.120 = load i32, ptr %a1.first.addr.119
  store i32 %a1.first.120, ptr %block_start_s12202
  store i1 true, ptr @flush_s12203.elab  ; Flush body elaborated
  store i1 true, ptr @add_s12206.elab  ; Add body elaborated
  ; [sparrow-deflate.adb:680:7]
  ; VAR Position : i32
  %t122 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.123 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  store i32 %a1.first.125, ptr %position_s12210
  ; [sparrow-deflate.adb:681:7]
  ; VAR Pending : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %pending_s12211
  ; [sparrow-deflate.adb:682:7]
  ; VAR Held_Length : i32
  %t127 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t127, ptr %held_length_s12212
  ; [sparrow-deflate.adb:683:7]
  ; VAR Held_Distance : i32
  %t128 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t128, ptr %held_distance_s12213
  ; [sparrow-deflate.adb:684:7]
  ; VAR Width : i32
  %t129 = add i32 0, 8  ; First'FIRST
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t129, ptr %width_s12214
  ; [sparrow-deflate.adb:686:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L923
  ; -- loop header (L923)
L923:
  ; -- WHILE condition
  %t131 = load i32, ptr %width_s12214, !range !22
  %t133 = icmp slt i32 %t131, 15
  %t134 = zext i1 %t133 to i8
  %t135 = icmp ne i8 %t134, 0
  br label %Landthen_check928
Landthen_check928:
  br i1 %t135, label %Landthen_right926, label %Landthen_done927
Landthen_right926:
  %t136 = add i32 0, 2
  %t137 = load i32, ptr %width_s12214, !range !22
  %t139 = sext i32 %t136 to i64
  %t140 = sext i32 %t137 to i64
  %t141 = icmp slt i64 %t140, 0
  br i1 %t141, label %L930, label %L929, !prof !0
L930:
  br label %L906  ; negative exponent
L929:
  %t142 = icmp sgt i64 %t140, 30
  br i1 %t142, label %L931, label %L932, !prof !0
L931:
  br label %L906  ; exponentiation overflow
L932:
  %t143 = icmp ult i64 %t140, 64
  %t144 = shl i64 1, %t140  ; 2 ** N
  %t145 = select i1 %t143, i64 %t144, i64 0
  %t146 = trunc i64 %t145 to i32
  %t148 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.149 = extractvalue {ptr, ptr} %t148, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t154 = sext i32 %a1.first.151 to i64
  %t155 = sext i32 %a1.last to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t161 = sext i32 %t146 to i64
  %t160 = icmp slt i64 %t161, %t159
  %t162 = zext i1 %t160 to i8
  %t163 = icmp ne i8 %t162, 0
  br label %Landthen_merge933
Landthen_merge933:
  br label %Landthen_done927
Landthen_done927:
  %t164 = phi i1 [ false, %Landthen_check928 ], [ %t163, %Landthen_merge933 ]
  %t165 = zext i1 %t164 to i8
  %t166 = icmp ne i8 %t165, 0
  br i1 %t166, label %L924, label %L925  ; WHILE cond -> body/exit
  ; -- loop body (L924)
L924:
  ; [sparrow-deflate.adb:687:10]
  ; ASSIGN Width :=
  %t167 = load i32, ptr %width_s12214, !range !22
  %t168 = add i32 0, 1
  %t170 = add nsw i32 %t167, %t168  ; wrapping here is erroneous or impossible
  %t174 = icmp sge i32 %t170, 8
  %t175 = icmp sle i32 %t170, 15
  %t176 = and i1 %t174, %t175
  br i1 %t176, label %L935, label %L934, !prof !1
L934:
  br label %L906  ; bound check
L935:
  store i32 %t170, ptr %width_s12214  ; assignment
  ; -- back to loop header
  br label %L923
  ; -- END LOOP (L925)
L925:
  ; [sparrow-deflate.adb:689:7]
  ; ASSIGN indexed/slice :=
  %t178 = getelementptr i8, ptr %work_s12194, i64 0  ; field
  %t179 = add i32 0, 0
  ; apply Top (symbol)
  %t181 = load i32, ptr %width_s12214, !range !22
  %t182 = zext i32 %t181 to i64
  %elt.offset = sub nsw i64 %t182, 8  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i16, ptr %top_s12200, i64 %elt.offset  ; &A (I)
  %a.elt = load i16, ptr %a.elt.addr  ; A (I)
  %t186 = sext i32 %t179 to i64
  %t187 = zext i16 %a.elt to i64
  %t190 = icmp slt i64 %t186, 0
  %t191 = icmp sgt i64 %t186, 32767
  %t192 = or i1 %t190, %t191
  %t193 = icmp slt i64 %t187, 0
  %t194 = or i1 %t192, %t193
  %t195 = icmp sgt i64 %t187, 32767
  %t196 = or i1 %t194, %t195
  %t197 = icmp sle i64 %t186, %t187
  %t198 = and i1 %t196, %t197
  br i1 %t198, label %L936, label %L937, !prof !0
L936:
  br label %L906  ; slice bound outside array
L937:
  %t199 = sub i64 %t186, 0  ; slice start - array low
  %t200 = sext i64 %t186 to i128
  %t201 = sext i64 %t187 to i128
  %t202 = sub i128 %t201, %t200
  %t203 = add i128 %t202, 1
  %t204 = icmp sgt i128 %t200, %t201
  %t205 = select i1 %t204, i128 0, i128 %t203
  %t206 = trunc i128 %t205 to i64
  %t207 = trunc i64 %t186 to i32
  %t208 = trunc i64 %t187 to i32
  %t209 = sext i32 %t207 to i64
  %t210 = sext i32 %t208 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = mul i64 %t214, 4
  %t216 = icmp slt i64 %t215, 0
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = icmp ugt i64 %t217, 2147483647
  br i1 %t218, label %L938, label %L939, !prof !0
L938:
  br label %L940
L940:
  %t219 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t219)  ; aggregate size exceeds INTEGER range
  unreachable
L939:
  %stack.now.220 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.221 = ptrtoint ptr %stack.now.220 to i64
  %frame.reaches = sub i64 %stack.now.addr.221, %t217  ; where this frame reaches
  %stack.floor.223 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.224 = icmp ugt i64 %frame.reaches, %stack.floor.223
  br i1 %stack.fits.224, label %L942, label %L941, !prof !1  ; stack extent probe
L941:
  call void @__ada_stack_check(i64 %t217)  ; storage exhaustion check
  br label %L942
L942:
  %t225 = alloca i8, i64 %t217, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t225)
  %t227 = icmp sgt i32 %t207, %t208
  br i1 %t227, label %L946, label %L943, !prof !5  ; -> loop.exit / loop.init
L943:
  store i32 %t207, ptr %t226
  %iteration.mark.228 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L944
L944:
  %t229 = load i32, ptr %t226
  %t230 = sub i32 %t229, %t207
  %t231 = add i32 0, 0
  %t232 = getelementptr i32, ptr %t225, i32 %t230
  store i32 %t231, ptr %t232
  br label %L945
L945:
  %t233 = icmp eq i32 %t229, %t208
  br i1 %t233, label %L946, label %L947  ; -> loop.exit / loop.inc
L947:
  %t234 = add nsw i32 %t229, 1
  store i32 %t234, ptr %t226
  br label %L944
L946:
  %t236 = trunc i32 %t207 to i16
  %t237 = trunc i32 %t208 to i16
  %a1.first.addr.238 = getelementptr inbounds i16, ptr %a.bounds.slot, i32 0
  store i16 %t236, ptr %a1.first.addr.238
  %a1.last.addr.239 = getelementptr inbounds i16, ptr %a.bounds.slot, i32 1
  store i16 %t237, ptr %a1.last.addr.239
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t225, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.245 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.246 = getelementptr inbounds i16, ptr %a.bounds.245, i32 0
  %a1.first.247 = load i16, ptr %a1.first.addr.246
  %a1.last.addr.248 = getelementptr inbounds i16, ptr %a.bounds.245, i32 1
  %a1.last.249 = load i16, ptr %a1.last.addr.248
  %t250 = zext i16 %a1.first.247 to i32
  %t251 = zext i16 %a1.last.249 to i32
  %t252 = sub i32 %t251, %t250
  %t253 = add i32 %t252, 1
  %t254 = icmp sgt i32 %t250, %t251
  %t255 = select i1 %t254, i32 0, i32 %t253
  %t256 = sext i32 %t255 to i64
  %t257 = icmp ne i64 %t256, %t206
  br i1 %t257, label %L948, label %L949, !prof !0
L948:
  br label %L906  ; length check failed
L949:
  %a.elt.addr.258 = getelementptr inbounds [4 x i8], ptr %t178, i64 %t199  ; &A (component)
  %a.elt.addr.259 = getelementptr inbounds [4 x i8], ptr %a.data, i64 0  ; &A (component)
  %t260 = mul i64 %t206, 4  ; * element size
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.258, ptr %a.elt.addr.259, i64 %t260, i1 false)
  ; [sparrow-deflate.adb:690:7]
  ; LOOP (anonymous)
  %iteration.mark.261 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L950
  ; -- loop header (L950)
L950:
  ; -- WHILE condition
  %t262 = load i32, ptr %position_s12210, !range !15
  %t264 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.265 = extractvalue {ptr, ptr} %t264, 1
  %a1.last.addr.266 = getelementptr inbounds i32, ptr %a.bounds.265, i32 1
  %a1.last.267 = load i32, ptr %a1.last.addr.266
  %t268 = icmp sle i32 %t262, %a1.last.267
  %t269 = zext i1 %t268 to i8
  %t270 = icmp ne i8 %t269, 0
  br i1 %t270, label %L951, label %L952  ; WHILE cond -> body/exit
  ; -- loop body (L951)
L951:
  ; [sparrow-deflate.adb:691:10]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t272 = getelementptr i8, ptr %into_s12199, i64 16  ; field
  %t273 = load i8, ptr %t272  ; .Full
  %t274 = icmp ne i8 %t273, 0
  br i1 %t274, label %L952, label %L953
L953:
  ; [sparrow-deflate.adb:692:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:693:13]
  ; VAR Length : i32
  %t275 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t275, ptr %length_s12215
  ; [sparrow-deflate.adb:694:13]
  ; VAR Distance : i32
  %t276 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t276, ptr %distance_s12216
  ; [sparrow-deflate.adb:696:13]
  ; IF statement
  ; -- evaluate condition
  %t278 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.279 = extractvalue {ptr, ptr} %t278, 1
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
  %t290 = add i32 0, 3
  %t292 = sext i32 %t290 to i64
  %t291 = icmp sge i64 %t289, %t292
  %t293 = zext i1 %t291 to i8
  %t294 = icmp ne i8 %t293, 0
  br label %Landthen_check957
Landthen_check957:
  br i1 %t294, label %Landthen_right955, label %Landthen_done956
Landthen_right955:
  %t295 = load i32, ptr %position_s12210, !range !15
  %t297 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.298 = extractvalue {ptr, ptr} %t297, 1
  %a1.last.addr.299 = getelementptr inbounds i32, ptr %a.bounds.298, i32 1
  %a1.last.300 = load i32, ptr %a1.last.addr.299
  %t301 = add i32 0, 2
  %t303 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.300, i32 %t301)
  %t304 = extractvalue {i32, i1} %t303, 0
  %t305 = extractvalue {i32, i1} %t303, 1
  br i1 %t305, label %L958, label %L959, !prof !0
L958:
  br label %L906  ; arithmetic overflow
L959:
  %t306 = icmp sle i32 %t295, %t304
  %t307 = zext i1 %t306 to i8
  %t308 = icmp ne i8 %t307, 0
  br label %Landthen_merge960
Landthen_merge960:
  br label %Landthen_done956
Landthen_done956:
  %t309 = phi i1 [ false, %Landthen_check957 ], [ %t308, %Landthen_merge960 ]
  %t310 = zext i1 %t309 to i8
  %t311 = icmp ne i8 %t310, 0
  br i1 %t311, label %L961, label %L962  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L961:
  ; [sparrow-deflate.adb:697:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-deflate.adb:698:19]
  ; CONST Hash : i16
  ; apply Hash_At (function)
  %t312 = load {ptr, ptr}, ptr %input_s12195
  %t313 = load i32, ptr %position_s12210, !range !15
  %t314 = load i32, ptr %width_s12214, !range !22
  %t315 = call i16 @sparrow__deflate__hash_at_s2715343188({ptr, ptr} %t312, i32 %t313, i32 %t314)
  ; bound check omitted: the operands confine the value to Hash_Index
  store i16 %t315, ptr %hash_s12217
  ; [sparrow-deflate.adb:700:19]
  ; IF statement
  ; -- evaluate condition
  %t316 = load i8, ptr %pending_s12211, !range !16
  %t318 = icmp ne i8 %t316, 0
  %t319 = xor i1 %t318, 1
  %t317 = zext i1 %t319 to i8
  %t320 = icmp ne i8 %t317, 0
  br label %Lorelse_check966
Lorelse_check966:
  br i1 %t320, label %Lorelse_done965, label %Lorelse_right964
Lorelse_right964:
  %t321 = load i32, ptr %held_length_s12212, !range !13
  %t323 = icmp slt i32 %t321, 16
  %t324 = zext i1 %t323 to i8
  %t325 = icmp ne i8 %t324, 0
  br label %Lorelse_merge967
Lorelse_merge967:
  br label %Lorelse_done965
Lorelse_done965:
  %t326 = phi i1 [ true, %Lorelse_check966 ], [ %t325, %Lorelse_merge967 ]
  %t327 = zext i1 %t326 to i8
  %t328 = icmp ne i8 %t327, 0
  br i1 %t328, label %L968, label %L969  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L968:
  ; [sparrow-deflate.adb:701:22]
  ; CALL Find
  ; apply Find (procedure)
  %t330 = load {ptr, ptr}, ptr %input_s12195
  %t331 = load i32, ptr %position_s12210, !range !15
  %t332 = load i16, ptr %hash_s12217, !range !23
  %t335 = load i32, ptr %length_s12215
  store i32 %t335, ptr %t334  ; copy-in
  %t338 = load i32, ptr %distance_s12216
  store i32 %t338, ptr %t337  ; copy-in
  call void @sparrow__deflate__find_s2156681900(ptr %work_s12194, {ptr, ptr} %t330, i32 %t331, i16 %t332, ptr %t334, ptr %t337)
  %t339 = load i32, ptr %t334  ; copy-out
  %t342 = icmp sge i32 %t339, 0
  %t343 = icmp sle i32 %t339, 2147483647
  %t344 = and i1 %t342, %t343
  br i1 %t344, label %L971, label %L970, !prof !1
L970:
  br label %L906  ; bound check
L971:
  store i32 %t339, ptr %length_s12215  ; OUT param copy-back
  %t345 = load i32, ptr %t337  ; copy-out
  %t348 = icmp sge i32 %t345, 0
  %t349 = icmp sle i32 %t345, 2147483647
  %t350 = and i1 %t348, %t349
  br i1 %t350, label %L973, label %L972, !prof !1
L972:
  br label %L906  ; bound check
L973:
  store i32 %t345, ptr %distance_s12216  ; OUT param copy-back
  br label %L963
L969:
  br label %L963
  ; -- END IF
L963:
  ; [sparrow-deflate.adb:703:19]
  ; CALL Insert
  ; apply Insert (procedure)
  %t352 = load {ptr, ptr}, ptr %input_s12195
  %t353 = load i32, ptr %position_s12210, !range !15
  %t354 = load i16, ptr %hash_s12217, !range !23
  call void @sparrow__deflate__insert_s3824201858(ptr %work_s12194, {ptr, ptr} %t352, i32 %t353, i16 %t354)
  br label %L954
L962:
  br label %L954
  ; -- END IF
L954:
  ; [sparrow-deflate.adb:706:13]
  ; IF statement
  ; -- evaluate condition
  %t355 = load i8, ptr %pending_s12211, !range !16
  %t356 = icmp ne i8 %t355, 0
  br label %Landthen_check977
Landthen_check977:
  br i1 %t356, label %Landthen_right975, label %Landthen_done976
Landthen_right975:
  %t357 = load i32, ptr %held_length_s12212, !range !13
  %t358 = add i32 0, 0
  %t359 = icmp sgt i32 %t357, %t358
  %t360 = zext i1 %t359 to i8
  %t361 = icmp ne i8 %t360, 0
  br label %Landthen_merge978
Landthen_merge978:
  br label %Landthen_done976
Landthen_done976:
  %t362 = phi i1 [ false, %Landthen_check977 ], [ %t361, %Landthen_merge978 ]
  %t363 = zext i1 %t362 to i8
  %t364 = icmp ne i8 %t363, 0
  br label %Landthen_check981
Landthen_check981:
  br i1 %t364, label %Landthen_right979, label %Landthen_done980
Landthen_right979:
  %t365 = load i32, ptr %length_s12215
  %t366 = load i32, ptr %held_length_s12212, !range !13
  %t367 = icmp sle i32 %t365, %t366
  %t368 = zext i1 %t367 to i8
  %t369 = icmp ne i8 %t368, 0
  br label %Landthen_merge982
Landthen_merge982:
  br label %Landthen_done980
Landthen_done980:
  %t370 = phi i1 [ false, %Landthen_check981 ], [ %t369, %Landthen_merge982 ]
  %t371 = zext i1 %t370 to i8
  %t372 = icmp ne i8 %t371, 0
  br i1 %t372, label %L983, label %L984  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L983:
  ; [sparrow-deflate.adb:708:16]
  ; CALL Add
  ; apply Add (procedure)
  %t373 = load i32, ptr %held_length_s12212, !range !13
  %t374 = load i32, ptr %held_distance_s12213, !range !13
  %t375 = load i32, ptr %position_s12210, !range !15
  %t376 = add i32 0, 1
  %t378 = sub nsw i32 %t375, %t376  ; wrapping here is erroneous or impossible
  %t379 = load i32, ptr %held_length_s12212, !range !13
  %t381 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t378, i32 %t379)
  %t382 = extractvalue {i32, i1} %t381, 0
  %t383 = extractvalue {i32, i1} %t381, 1
  br i1 %t383, label %L985, label %L986, !prof !0
L985:
  br label %L906  ; arithmetic overflow
L986:
  call void @add_s12206(ptr %__frame_base, i32 %t373, i32 %t374, i32 %t382)
  ; [sparrow-deflate.adb:709:16]
  ; FOR Covered IN  ... LOOP
  ; -- storage for loop parameter Covered
  ; -- compute range bounds
  %t384 = load i32, ptr %position_s12210, !range !15
  %t385 = add i32 0, 1
  %t387 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t384, i32 %t385)
  %t388 = extractvalue {i32, i1} %t387, 0
  %t389 = extractvalue {i32, i1} %t387, 1
  br i1 %t389, label %L987, label %L988, !prof !0
L987:
  br label %L906  ; arithmetic overflow
L988:
  %t390 = load i32, ptr %position_s12210, !range !15
  %t391 = add i32 0, 2
  %t393 = sub nsw i32 %t390, %t391  ; wrapping here is erroneous or impossible
  %t394 = load i32, ptr %held_length_s12212, !range !13
  %t396 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t393, i32 %t394)
  %t397 = extractvalue {i32, i1} %t396, 0
  %t398 = extractvalue {i32, i1} %t396, 1
  br i1 %t398, label %L989, label %L990, !prof !0
L989:
  br label %L906  ; arithmetic overflow
L990:
  ; -- loop.entry: no iteration at all if the range is null
  %Covered.range.null = icmp sgt i32 %t388, %t397
  br i1 %Covered.range.null, label %L994, label %L991, !prof !5  ; -> loop.exit / loop.init
L991:
  store i32 %t388, ptr %covered_s12218
  %iteration.mark.400 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L992
L992:
  %t401 = load i32, ptr %covered_s12218
  ; [sparrow-deflate.adb:710:19]
  ; IF statement
  ; -- evaluate condition
  %t403 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.404 = extractvalue {ptr, ptr} %t403, 1
  %a1.first.addr.405 = getelementptr inbounds i32, ptr %a.bounds.404, i32 0
  %a1.first.406 = load i32, ptr %a1.first.addr.405
  %a1.last.addr.407 = getelementptr inbounds i32, ptr %a.bounds.404, i32 1
  %a1.last.408 = load i32, ptr %a1.last.addr.407
  %t409 = sext i32 %a1.first.406 to i64
  %t410 = sext i32 %a1.last.408 to i64
  %t411 = sub i64 %t410, %t409
  %t412 = add i64 %t411, 1
  %t413 = icmp sgt i64 %t409, %t410
  %t414 = select i1 %t413, i64 0, i64 %t412
  %t415 = add i32 0, 3
  %t417 = sext i32 %t415 to i64
  %t416 = icmp sge i64 %t414, %t417
  %t418 = zext i1 %t416 to i8
  %t419 = icmp ne i8 %t418, 0
  br label %Landthen_check998
Landthen_check998:
  br i1 %t419, label %Landthen_right996, label %Landthen_done997
Landthen_right996:
  %t420 = load i32, ptr %covered_s12218, !range !15
  %t422 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.423 = extractvalue {ptr, ptr} %t422, 1
  %a1.last.addr.424 = getelementptr inbounds i32, ptr %a.bounds.423, i32 1
  %a1.last.425 = load i32, ptr %a1.last.addr.424
  %t426 = add i32 0, 2
  %t428 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.425, i32 %t426)
  %t429 = extractvalue {i32, i1} %t428, 0
  %t430 = extractvalue {i32, i1} %t428, 1
  br i1 %t430, label %L999, label %L1000, !prof !0
L999:
  br label %L906  ; arithmetic overflow
L1000:
  %t431 = icmp sle i32 %t420, %t429
  %t432 = zext i1 %t431 to i8
  %t433 = icmp ne i8 %t432, 0
  br label %Landthen_merge1001
Landthen_merge1001:
  br label %Landthen_done997
Landthen_done997:
  %t434 = phi i1 [ false, %Landthen_check998 ], [ %t433, %Landthen_merge1001 ]
  %t435 = zext i1 %t434 to i8
  %t436 = icmp ne i8 %t435, 0
  br i1 %t436, label %L1002, label %L1003  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1002:
  ; [sparrow-deflate.adb:711:22]
  ; CALL Insert
  ; apply Insert (procedure)
  %t438 = load {ptr, ptr}, ptr %input_s12195
  %t439 = load i32, ptr %covered_s12218, !range !15
  ; apply Hash_At (function)
  %t440 = load {ptr, ptr}, ptr %input_s12195
  %t441 = load i32, ptr %covered_s12218, !range !15
  %t442 = load i32, ptr %width_s12214, !range !22
  %t443 = call i16 @sparrow__deflate__hash_at_s2715343188({ptr, ptr} %t440, i32 %t441, i32 %t442)
  call void @sparrow__deflate__insert_s3824201858(ptr %work_s12194, {ptr, ptr} %t438, i32 %t439, i16 %t443)
  br label %L995
L1003:
  br label %L995
  ; -- END IF
L995:
  br label %L993
L993:
  %Covered.at.last = icmp eq i32 %t401, %t397
  br i1 %Covered.at.last, label %L994, label %L1004  ; -> loop.exit / loop.inc
L1004:
  %t445 = add nsw i32 %t401, 1
  store i32 %t445, ptr %covered_s12218
  br label %L992
L994:
  ; [sparrow-deflate.adb:714:16]
  ; ASSIGN Position :=
  %t446 = load i32, ptr %position_s12210, !range !15
  %t447 = add i32 0, 1
  %t449 = sub nsw i32 %t446, %t447  ; wrapping here is erroneous or impossible
  %t450 = load i32, ptr %held_length_s12212, !range !13
  %t452 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t449, i32 %t450)
  %t453 = extractvalue {i32, i1} %t452, 0
  %t454 = extractvalue {i32, i1} %t452, 1
  br i1 %t454, label %L1005, label %L1006, !prof !0
L1005:
  br label %L906  ; arithmetic overflow
L1006:
  %t458 = icmp sge i32 %t453, 1
  %t459 = icmp sle i32 %t453, 2147483647
  %t460 = and i1 %t458, %t459
  br i1 %t460, label %L1008, label %L1007, !prof !1
L1007:
  br label %L906  ; bound check
L1008:
  store i32 %t453, ptr %position_s12210  ; assignment
  ; [sparrow-deflate.adb:715:16]
  ; ASSIGN Pending :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %pending_s12211  ; assignment
  ; [sparrow-deflate.adb:716:16]
  ; ASSIGN Held_Length :=
  %t463 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t463, ptr %held_length_s12212  ; assignment
  br label %L974
L984:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:718:16]
  ; IF statement
  ; -- evaluate condition
  %t465 = load i8, ptr %pending_s12211, !range !16
  %t466 = icmp ne i8 %t465, 0
  br i1 %t466, label %L1010, label %L1011  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1010:
  ; [sparrow-deflate.adb:719:19]
  ; CALL Add
  ; apply Add (procedure)
  %t467 = add i32 0, 0
  %t470 = icmp sge i32 %t467, 0
  %t471 = icmp sle i32 %t467, 2147483647
  %t472 = and i1 %t470, %t471
  br i1 %t472, label %L1013, label %L1012, !prof !1
L1012:
  br label %L906  ; bound check
L1013:
  ; apply Input (symbol)
  %t474 = load {ptr, ptr}, ptr %input_s12195
  %a.data.475 = extractvalue {ptr, ptr} %t474, 0
  %a.bounds.476 = extractvalue {ptr, ptr} %t474, 1
  %a1.first.addr.477 = getelementptr inbounds i32, ptr %a.bounds.476, i32 0
  %a1.first.478 = load i32, ptr %a1.first.addr.477
  %a1.last.addr.479 = getelementptr inbounds i32, ptr %a.bounds.476, i32 1
  %a1.last.480 = load i32, ptr %a1.last.addr.479
  %t481 = load i32, ptr %position_s12210, !range !15
  %t482 = add i32 0, 1
  %t484 = sub nsw i32 %t481, %t482  ; wrapping here is erroneous or impossible
  %a.last = sext i32 %t484 to i64
  %t486 = sext i32 %a1.first.478 to i64
  %t487 = sext i32 %a1.last.480 to i64
  %index.offset = sub i64 %a.last, %t486  ; index - first
  %t489 = sub i64 %t487, %t486
  %t490 = add i64 %t489, 1
  %t491 = icmp slt i64 %t490, 1
  %index.room = select i1 %t491, i64 0, i64 %t490  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L1014, label %L1015, !prof !0
L1014:
  br label %L906  ; index check failed
L1015:
  %t494 = sext i32 %t484 to i64
  %t495 = sext i32 %a1.first.478 to i64
  %elt.offset.496 = sub nsw i64 %t494, %t495  ; index - A'FIRST
  %a.elt.addr.497 = getelementptr inbounds i8, ptr %a.data.475, i64 %elt.offset.496  ; &A (I)
  %a.elt.498 = load i8, ptr %a.elt.addr.497  ; A (I)
  %t499 = zext i8 %a.elt.498 to i32
  %t502 = icmp sge i32 %t499, 0
  %t503 = icmp sle i32 %t499, 2147483647
  %t504 = and i1 %t502, %t503
  br i1 %t504, label %L1017, label %L1016, !prof !1
L1016:
  br label %L906  ; bound check
L1017:
  %t505 = load i32, ptr %position_s12210, !range !15
  call void @add_s12206(ptr %__frame_base, i32 %t467, i32 %t499, i32 %t505)
  br label %L1009
L1011:
  br label %L1009
  ; -- END IF
L1009:
  ; [sparrow-deflate.adb:721:16]
  ; ASSIGN Pending :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %pending_s12211  ; assignment
  ; [sparrow-deflate.adb:722:16]
  ; ASSIGN Held_Length :=
  %t508 = load i32, ptr %length_s12215
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t508, ptr %held_length_s12212  ; assignment
  ; [sparrow-deflate.adb:723:16]
  ; ASSIGN Held_Distance :=
  %t510 = load i32, ptr %distance_s12216
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t510, ptr %held_distance_s12213  ; assignment
  ; [sparrow-deflate.adb:724:16]
  ; ASSIGN Position :=
  %t512 = load i32, ptr %position_s12210, !range !15
  %t513 = add i32 0, 1
  %t515 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t512, i32 %t513)
  %t516 = extractvalue {i32, i1} %t515, 0
  %t517 = extractvalue {i32, i1} %t515, 1
  br i1 %t517, label %L1018, label %L1019, !prof !0
L1018:
  br label %L906  ; arithmetic overflow
L1019:
  %t521 = icmp sge i32 %t516, 1
  %t522 = icmp sle i32 %t516, 2147483647
  %t523 = and i1 %t521, %t522
  br i1 %t523, label %L1021, label %L1020, !prof !1
L1020:
  br label %L906  ; bound check
L1021:
  store i32 %t516, ptr %position_s12210  ; assignment
  br label %L974
  ; -- END IF
L974:
  ; -- back to loop header
  br label %L950
  ; -- END LOOP (L952)
L952:
  ; [sparrow-deflate.adb:728:7]
  ; IF statement
  ; -- evaluate condition
  %t525 = getelementptr i8, ptr %into_s12199, i64 16  ; field
  %t526 = load i8, ptr %t525  ; .Full
  %t528 = icmp ne i8 %t526, 0
  %t529 = xor i1 %t528, 1
  %t527 = zext i1 %t529 to i8
  %t530 = icmp ne i8 %t527, 0
  br i1 %t530, label %L1023, label %L1024  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1023:
  ; [sparrow-deflate.adb:729:10]
  ; IF statement
  ; -- evaluate condition
  %t531 = load i8, ptr %pending_s12211, !range !16
  %t532 = icmp ne i8 %t531, 0
  br i1 %t532, label %L1026, label %L1027  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1026:
  ; [sparrow-deflate.adb:730:13]
  ; IF statement
  ; -- evaluate condition
  %t533 = load i32, ptr %held_length_s12212, !range !13
  %t534 = add i32 0, 0
  %t535 = icmp sgt i32 %t533, %t534
  %t536 = zext i1 %t535 to i8
  %t537 = icmp ne i8 %t536, 0
  br i1 %t537, label %L1029, label %L1030  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1029:
  ; [sparrow-deflate.adb:731:16]
  ; CALL Add
  ; apply Add (procedure)
  %t538 = load i32, ptr %held_length_s12212, !range !13
  %t539 = load i32, ptr %held_distance_s12213, !range !13
  %t541 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.542 = extractvalue {ptr, ptr} %t541, 1
  %a1.last.addr.543 = getelementptr inbounds i32, ptr %a.bounds.542, i32 1
  %a1.last.544 = load i32, ptr %a1.last.addr.543
  %t545 = add i32 0, 1
  %t547 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.544, i32 %t545)
  %t548 = extractvalue {i32, i1} %t547, 0
  %t549 = extractvalue {i32, i1} %t547, 1
  br i1 %t549, label %L1031, label %L1032, !prof !0
L1031:
  br label %L906  ; arithmetic overflow
L1032:
  call void @add_s12206(ptr %__frame_base, i32 %t538, i32 %t539, i32 %t548)
  br label %L1028
L1030:
  ; -- ELSE branch
  ; [sparrow-deflate.adb:733:16]
  ; CALL Add
  ; apply Add (procedure)
  %t550 = add i32 0, 0
  %t553 = icmp sge i32 %t550, 0
  %t554 = icmp sle i32 %t550, 2147483647
  %t555 = and i1 %t553, %t554
  br i1 %t555, label %L1034, label %L1033, !prof !1
L1033:
  br label %L906  ; bound check
L1034:
  ; apply Input (symbol)
  %t557 = load {ptr, ptr}, ptr %input_s12195
  %a.data.558 = extractvalue {ptr, ptr} %t557, 0
  %a.bounds.559 = extractvalue {ptr, ptr} %t557, 1
  %a1.first.addr.560 = getelementptr inbounds i32, ptr %a.bounds.559, i32 0
  %a1.first.561 = load i32, ptr %a1.first.addr.560
  %a1.last.addr.562 = getelementptr inbounds i32, ptr %a.bounds.559, i32 1
  %a1.last.563 = load i32, ptr %a1.last.addr.562
  %t565 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.566 = extractvalue {ptr, ptr} %t565, 1
  %a1.last.addr.567 = getelementptr inbounds i32, ptr %a.bounds.566, i32 1
  %a1.last.568 = load i32, ptr %a1.last.addr.567
  %a.last.569 = sext i32 %a1.last.568 to i64
  %t570 = sext i32 %a1.first.561 to i64
  %t571 = sext i32 %a1.last.563 to i64
  %index.offset.572 = sub i64 %a.last.569, %t570  ; index - first
  %t573 = sub i64 %t571, %t570
  %t574 = add i64 %t573, 1
  %t575 = icmp slt i64 %t574, 1
  %index.room.576 = select i1 %t575, i64 0, i64 %t574  ; the elements
  %index.outside.577 = icmp uge i64 %index.offset.572, %index.room.576
  br i1 %index.outside.577, label %L1035, label %L1036, !prof !0
L1035:
  br label %L906  ; index check failed
L1036:
  %t578 = sext i32 %a1.last.568 to i64
  %t579 = sext i32 %a1.first.561 to i64
  %elt.offset.580 = sub nsw i64 %t578, %t579  ; index - A'FIRST
  %a.elt.addr.581 = getelementptr inbounds i8, ptr %a.data.558, i64 %elt.offset.580  ; &A (I)
  %a.elt.582 = load i8, ptr %a.elt.addr.581  ; A (I)
  %t583 = zext i8 %a.elt.582 to i32
  %t586 = icmp sge i32 %t583, 0
  %t587 = icmp sle i32 %t583, 2147483647
  %t588 = and i1 %t586, %t587
  br i1 %t588, label %L1038, label %L1037, !prof !1
L1037:
  br label %L906  ; bound check
L1038:
  %t590 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.591 = extractvalue {ptr, ptr} %t590, 1
  %a1.last.addr.592 = getelementptr inbounds i32, ptr %a.bounds.591, i32 1
  %a1.last.593 = load i32, ptr %a1.last.addr.592
  %t594 = add i32 0, 1
  %t596 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.593, i32 %t594)
  %t597 = extractvalue {i32, i1} %t596, 0
  %t598 = extractvalue {i32, i1} %t596, 1
  br i1 %t598, label %L1039, label %L1040, !prof !0
L1039:
  br label %L906  ; arithmetic overflow
L1040:
  call void @add_s12206(ptr %__frame_base, i32 %t550, i32 %t583, i32 %t597)
  br label %L1028
  ; -- END IF
L1028:
  br label %L1025
L1027:
  br label %L1025
  ; -- END IF
L1025:
  ; [sparrow-deflate.adb:736:10]
  ; CALL Flush
  ; apply Flush (procedure)
  %t600 = load {ptr, ptr}, ptr %input_s12195
  %a.bounds.601 = extractvalue {ptr, ptr} %t600, 1
  %a1.last.addr.602 = getelementptr inbounds i32, ptr %a.bounds.601, i32 1
  %a1.last.603 = load i32, ptr %a1.last.addr.602
  %t604 = add i32 0, 1
  %t606 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.last.603, i32 %t604)
  %t607 = extractvalue {i32, i1} %t606, 0
  %t608 = extractvalue {i32, i1} %t606, 1
  br i1 %t608, label %L1041, label %L1042, !prof !0
L1041:
  br label %L906  ; arithmetic overflow
L1042:
  call void @flush_s12203(ptr %__frame_base, i32 %t607, i8 1)
  ; [sparrow-deflate.adb:737:10]
  ; CALL Align
  ; apply Align (procedure)
  call void @sparrow__deflate__align_s4269016510(ptr %into_s12199, ptr %output_s12196)
  br label %L1022
L1024:
  br label %L1022
  ; -- END IF
L1022:
  ; [sparrow-deflate.adb:739:7]
  ; ASSIGN Fits :=
  %t613 = getelementptr i8, ptr %into_s12199, i64 16  ; field
  %t614 = load i8, ptr %t613  ; .Full
  %t616 = icmp ne i8 %t614, 0
  %t617 = xor i1 %t616, 1
  %t615 = zext i1 %t617 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t615, ptr %fits_s12198  ; assignment
  ; [sparrow-deflate.adb:740:7]
  ; ASSIGN Last :=
  %t620 = getelementptr i8, ptr %into_s12199, i64 12  ; field
  %t621 = load i32, ptr %t620  ; .Next
  %t622 = add i32 0, 1
  %t624 = sub nsw i32 %t621, %t622  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t624, ptr %last_s12197  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Add (nested)
  ; [sparrow-deflate.adb:669:7]
; ============================================================
define internal void @add_s12206(ptr %__parent_frame, i32 %p0, i32 %p1, i32 %p2) {
entry:
  %length_s12207 = alloca i32
  %value_s12208 = alloca i32
  %next_s12209 = alloca i32
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.work_s12194 = load ptr, ptr %t5
  %__frame.count_s12201 = getelementptr i8, ptr %__parent_frame, i64 262196
  store i32 %p0, ptr %length_s12207
  store i32 %p1, ptr %value_s12208
  store i32 %p2, ptr %next_s12209
  ; [sparrow-deflate.adb:672:10]
  ; ASSIGN Count :=
  %t6 = load i32, ptr %__frame.count_s12201
  %t7 = add i32 0, 1
  %t9 = add nsw i32 %t6, %t7  ; wrapping here is erroneous or impossible
  %t13 = icmp sge i32 %t9, 0
  %t14 = icmp sle i32 %t9, 16384
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L1046, label %L1045, !prof !1
L1045:
  br label %L1047
L1047:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L1046:
  store i32 %t9, ptr %__frame.count_s12201  ; assignment
  ; [sparrow-deflate.adb:673:10]
  ; ASSIGN indexed/slice :=
  %t18 = getelementptr i8, ptr %__frame.work_s12194, i64 196608  ; field
  %t19 = load i32, ptr %__frame.count_s12201
  %index.below.first = icmp slt i32 %t19, 1
  %index.above.last = icmp sgt i32 %t19, 16384
  %t22 = or i1 %index.below.first, %index.above.last
  br i1 %t22, label %L1048, label %L1049, !prof !0
L1048:
  br label %L1047  ; index check failed
L1049:
  %t23 = zext i32 %t19 to i64
  %elt.offset = sub nsw i64 %t23, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i16, ptr %t18, i64 %elt.offset  ; &A (I)
  ; apply Unsigned_16 (type conversion)
  %t26 = load i32, ptr %length_s12207, !range !13
  %t29 = zext i16 0 to i32
  %t30 = zext i16 65535 to i32
  %t31 = icmp uge i32 %t26, %t29
  %t32 = icmp sge i32 %t26, 0
  %t33 = and i1 %t32, %t31
  %t34 = icmp ule i32 %t26, %t30
  %t35 = and i1 %t33, %t34
  br i1 %t35, label %L1051, label %L1050, !prof !1
L1050:
  br label %L1047  ; bound check
L1051:
  %t36 = trunc i32 %t26 to i16
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %t36, ptr %a.elt.addr  ; assignment
  ; [sparrow-deflate.adb:674:10]
  ; ASSIGN indexed/slice :=
  %t38 = getelementptr i8, ptr %__frame.work_s12194, i64 229376  ; field
  %t39 = load i32, ptr %__frame.count_s12201
  %index.below.first.40 = icmp slt i32 %t39, 1
  %index.above.last.41 = icmp sgt i32 %t39, 16384
  %t42 = or i1 %index.below.first.40, %index.above.last.41
  br i1 %t42, label %L1052, label %L1053, !prof !0
L1052:
  br label %L1047  ; index check failed
L1053:
  %t43 = zext i32 %t39 to i64
  %elt.offset.44 = sub nsw i64 %t43, 1  ; index - A'FIRST
  %a.elt.addr.45 = getelementptr inbounds i16, ptr %t38, i64 %elt.offset.44  ; &A (I)
  ; apply Unsigned_16 (type conversion)
  %t46 = load i32, ptr %value_s12208, !range !13
  %t49 = zext i16 0 to i32
  %t50 = zext i16 65535 to i32
  %t51 = icmp uge i32 %t46, %t49
  %t52 = icmp sge i32 %t46, 0
  %t53 = and i1 %t52, %t51
  %t54 = icmp ule i32 %t46, %t50
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L1055, label %L1054, !prof !1
L1054:
  br label %L1047  ; bound check
L1055:
  %t56 = trunc i32 %t46 to i16
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %t56, ptr %a.elt.addr.45  ; assignment
  ; [sparrow-deflate.adb:675:10]
  ; IF statement
  ; -- evaluate condition
  %t57 = load i32, ptr %__frame.count_s12201
  %t59 = icmp eq i32 %t57, 16384
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L1057, label %L1058  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L1057:
  ; [sparrow-deflate.adb:676:13]
  ; CALL Flush
  ; apply Flush (procedure)
  %t62 = load i32, ptr %next_s12209, !range !15
  call void @flush_s12203(ptr %__parent_frame, i32 %t62, i8 0)
  br label %L1056
L1058:
  br label %L1056
  ; -- END IF
L1056:
  ret void
}


; ============================================================
; PROCEDURE Flush (nested)
  ; [sparrow-deflate.adb:660:7]
; ============================================================
define internal void @flush_s12203(ptr %__parent_frame, i32 %p0, i8 %p1) {
entry:
  %next_s12204 = alloca i32
  %final_s12205 = alloca i8
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1060, label %L1059, !prof !1  ; stack extent probe
L1059:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1060
L1060:
  %t5 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.work_s12194 = load ptr, ptr %t5
  %__frame.input_s12195 = getelementptr i8, ptr %__parent_frame, i64 262144
  %t6 = getelementptr i8, ptr %__parent_frame, i64 262160
  %__frame.output_s12196 = load ptr, ptr %t6
  %__frame.into_s12199 = getelementptr i8, ptr %__parent_frame, i64 262176
  %__frame.count_s12201 = getelementptr i8, ptr %__parent_frame, i64 262196
  %__frame.block_start_s12202 = getelementptr i8, ptr %__parent_frame, i64 262200
  store i32 %p0, ptr %next_s12204
  store i8 %p1, ptr %final_s12205
  ; [sparrow-deflate.adb:663:10]
  ; CALL Put_Block
  ; apply Put_Block (procedure)
  %t8 = load i32, ptr %__frame.count_s12201
  ; apply Input (symbol)
  %t9 = load {ptr, ptr}, ptr %__frame.input_s12195
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t16 = load i32, ptr %__frame.block_start_s12202
  %t17 = load i32, ptr %next_s12204, !range !15
  %t18 = add i32 0, 1
  %t20 = sub nsw i32 %t17, %t18  ; wrapping here is erroneous or impossible
  %t21 = icmp slt i32 %t16, %a1.first
  %t22 = icmp sgt i32 %t16, %a1.last
  %t23 = or i1 %t21, %t22
  %t24 = icmp slt i32 %t20, %a1.first
  %t25 = or i1 %t23, %t24
  %t26 = icmp sgt i32 %t20, %a1.last
  %t27 = or i1 %t25, %t26
  %t28 = icmp sle i32 %t16, %t20
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L1061, label %L1062, !prof !0
L1061:
  br label %L1063
L1063:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; slice bound outside array
  unreachable
L1062:
  %t31 = sub i32 %t16, %a1.first
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data, i32 %t31  ; &A (slice'FIRST)
  %a1.first.addr.34 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t16, ptr %a1.first.addr.34
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t20, ptr %a1.last.addr.35
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t38 = load i8, ptr %final_s12205, !range !16
  call void @sparrow__deflate__put_block_s3756447709(ptr %__frame.work_s12194, i32 %t8, {ptr, ptr} %fat, i8 %t38, ptr %__frame.into_s12199, ptr %__frame.output_s12196)
  ; [sparrow-deflate.adb:664:10]
  ; ASSIGN Count :=
  %t41 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t41, ptr %__frame.count_s12201  ; assignment
  ; [sparrow-deflate.adb:665:10]
  ; ASSIGN Block_Start :=
  %t43 = load i32, ptr %next_s12204, !range !15
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t43, ptr %__frame.block_start_s12202  ; assignment
  ret void
}


; Package body elaboration
define void @sparrow__deflate___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L1065, label %L1064, !prof !1  ; stack extent probe
L1064:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1065
L1065:
  ; elaborate Length_Base
  %t6 = getelementptr i8, ptr @sparrow__deflate__length_base, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t6, ptr @__agg2, i64 116, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Length_Extra
  %t8 = getelementptr i8, ptr @sparrow__deflate__length_extra, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t8, ptr @__agg3, i64 116, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Distance_Base
  %t10 = getelementptr i8, ptr @sparrow__deflate__distance_base, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t10, ptr @__agg4, i64 120, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Distance_Extra
  %t12 = getelementptr i8, ptr @sparrow__deflate__distance_extra, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr @__agg5, i64 120, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Code_Length_Order
  %t14 = getelementptr i8, ptr @sparrow__deflate__code_length_order, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr @__agg6, i64 76, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Length_Code
  %t16 = getelementptr i8, ptr @sparrow__deflate__length_code, i64 0
  %t17 = call ptr @sparrow__deflate__make_length_codes_s2881658620()
  %t20 = sext i32 3 to i64
  %t21 = sext i32 258 to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t28 = sext i32 3 to i64
  %t29 = sext i32 258 to i64
  %t30 = sub i64 %t29, %t28
  %t31 = add i64 %t30, 1
  %t32 = icmp sgt i64 %t28, %t29
  %t33 = select i1 %t32, i64 0, i64 %t31
  %t34 = sext i32 3 to i64
  %t35 = sext i32 258 to i64
  %t36 = sub i64 %t35, %t34
  %t37 = add i64 %t36, 1
  %t38 = icmp sgt i64 %t34, %t35
  %t39 = select i1 %t38, i64 0, i64 %t37
  %t40 = sext i32 3 to i64
  %t41 = sext i32 258 to i64
  %t42 = sub i64 %t41, %t40
  %t43 = add i64 %t42, 1
  %t44 = icmp sgt i64 %t40, %t41
  %t45 = select i1 %t44, i64 0, i64 %t43
  %t46 = icmp ne i64 %t39, 0
  %t47 = icmp ne i64 %t25, 0
  %t48 = or i1 %t46, %t47
  %t49 = icmp ne i64 %t33, %t45
  %t50 = and i1 %t49, %t48
  br i1 %t50, label %L1066, label %L1067, !prof !0
L1066:
  br label %L1068
L1068:
  %t51 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t51)  ; length check failed
  unreachable
L1067:
  call void @llvm.memmove.p0.p0.i64(ptr %t16, ptr %t17, i64 1024, i1 false)
  ; elaborate Near_Code
  %t54 = getelementptr i8, ptr @sparrow__deflate__near_code, i64 0
  %t55 = call ptr @sparrow__deflate__make_near_s2802214345()
  %t58 = sext i32 0 to i64
  %t59 = sext i32 255 to i64
  %t60 = sub i64 %t59, %t58
  %t61 = add i64 %t60, 1
  %t62 = icmp sgt i64 %t58, %t59
  %t63 = select i1 %t62, i64 0, i64 %t61
  %t66 = sext i32 0 to i64
  %t67 = sext i32 255 to i64
  %t68 = sub i64 %t67, %t66
  %t69 = add i64 %t68, 1
  %t70 = icmp sgt i64 %t66, %t67
  %t71 = select i1 %t70, i64 0, i64 %t69
  %t72 = sext i32 0 to i64
  %t73 = sext i32 255 to i64
  %t74 = sub i64 %t73, %t72
  %t75 = add i64 %t74, 1
  %t76 = icmp sgt i64 %t72, %t73
  %t77 = select i1 %t76, i64 0, i64 %t75
  %t78 = sext i32 0 to i64
  %t79 = sext i32 255 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = icmp ne i64 %t77, 0
  %t85 = icmp ne i64 %t63, 0
  %t86 = or i1 %t84, %t85
  %t87 = icmp ne i64 %t71, %t83
  %t88 = and i1 %t87, %t86
  br i1 %t88, label %L1069, label %L1070, !prof !0
L1069:
  br label %L1068  ; length check failed
L1070:
  call void @llvm.memmove.p0.p0.i64(ptr %t54, ptr %t55, i64 1024, i1 false)
  ; elaborate Far_Code
  %t91 = getelementptr i8, ptr @sparrow__deflate__far_code, i64 0
  %t92 = call ptr @sparrow__deflate__make_far_s2802214345()
  %t95 = sext i32 0 to i64
  %t96 = sext i32 255 to i64
  %t97 = sub i64 %t96, %t95
  %t98 = add i64 %t97, 1
  %t99 = icmp sgt i64 %t95, %t96
  %t100 = select i1 %t99, i64 0, i64 %t98
  %t103 = sext i32 0 to i64
  %t104 = sext i32 255 to i64
  %t105 = sub i64 %t104, %t103
  %t106 = add i64 %t105, 1
  %t107 = icmp sgt i64 %t103, %t104
  %t108 = select i1 %t107, i64 0, i64 %t106
  %t109 = sext i32 0 to i64
  %t110 = sext i32 255 to i64
  %t111 = sub i64 %t110, %t109
  %t112 = add i64 %t111, 1
  %t113 = icmp sgt i64 %t109, %t110
  %t114 = select i1 %t113, i64 0, i64 %t112
  %t115 = sext i32 0 to i64
  %t116 = sext i32 255 to i64
  %t117 = sub i64 %t116, %t115
  %t118 = add i64 %t117, 1
  %t119 = icmp sgt i64 %t115, %t116
  %t120 = select i1 %t119, i64 0, i64 %t118
  %t121 = icmp ne i64 %t114, 0
  %t122 = icmp ne i64 %t100, 0
  %t123 = or i1 %t121, %t122
  %t124 = icmp ne i64 %t108, %t120
  %t125 = and i1 %t124, %t123
  br i1 %t125, label %L1071, label %L1072, !prof !0
L1071:
  br label %L1068  ; length check failed
L1072:
  call void @llvm.memmove.p0.p0.i64(ptr %t91, ptr %t92, i64 1024, i1 false)
  ; elaborate Fixed_Litlen_Length
  %t128 = getelementptr i8, ptr @sparrow__deflate__fixed_litlen_length, i64 0
  %t129 = call {ptr, ptr} @sparrow__deflate__fixed_litlen_lengths_s2715026171()
  %a.data = extractvalue {ptr, ptr} %t129, 0
  %t133 = sext i32 0 to i64
  %t134 = sext i32 287 to i64
  %t135 = sub i64 %t134, %t133
  %t136 = add i64 %t135, 1
  %t137 = icmp sgt i64 %t133, %t134
  %t138 = select i1 %t137, i64 0, i64 %t136
  %a.bounds = extractvalue {ptr, ptr} %t129, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t144 = sext i32 %a1.first to i64
  %t145 = sext i32 %a1.last to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = sext i32 %a1.first.151 to i64
  %t155 = sext i32 %a1.last.153 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = sext i32 0 to i64
  %t161 = sext i32 287 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = icmp ne i64 %t159, 0
  %t167 = icmp ne i64 %t138, 0
  %t168 = or i1 %t166, %t167
  %t169 = icmp ne i64 %t149, %t165
  %t170 = and i1 %t169, %t168
  br i1 %t170, label %L1073, label %L1074, !prof !0
L1073:
  br label %L1068  ; length check failed
L1074:
  call void @llvm.memmove.p0.p0.i64(ptr %t128, ptr %a.data, i64 1152, i1 false)
  ; elaborate Fixed_Distance_Length
  %t173 = getelementptr i8, ptr @sparrow__deflate__fixed_distance_length, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t173, ptr @__agg7, i64 120, i1 false)  ; the aggregate's components, as a constant
  ; elaborate Fixed_Litlen_Code
  %t175 = getelementptr i8, ptr @sparrow__deflate__fixed_litlen_code, i64 0
  ; apply Codes_Of (function)
  %fat.data = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_litlen_length, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd25, 1
  %t179 = call {ptr, ptr} @sparrow__deflate__codes_of_s3462970574({ptr, ptr} %fat)
  %a.data.180 = extractvalue {ptr, ptr} %t179, 0
  %t183 = sext i32 0 to i64
  %t184 = sext i32 287 to i64
  %t185 = sub i64 %t184, %t183
  %t186 = add i64 %t185, 1
  %t187 = icmp sgt i64 %t183, %t184
  %t188 = select i1 %t187, i64 0, i64 %t186
  %a.bounds.189 = extractvalue {ptr, ptr} %t179, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.191 = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %t194 = sext i32 %a1.first.191 to i64
  %t195 = sext i32 %a1.last.193 to i64
  %t196 = sub i64 %t195, %t194
  %t197 = add i64 %t196, 1
  %t198 = icmp sgt i64 %t194, %t195
  %t199 = select i1 %t198, i64 0, i64 %t197
  %a1.first.addr.200 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.201 = load i32, ptr %a1.first.addr.200
  %a1.last.addr.202 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.203 = load i32, ptr %a1.last.addr.202
  %t204 = sext i32 %a1.first.201 to i64
  %t205 = sext i32 %a1.last.203 to i64
  %t206 = sub i64 %t205, %t204
  %t207 = add i64 %t206, 1
  %t208 = icmp sgt i64 %t204, %t205
  %t209 = select i1 %t208, i64 0, i64 %t207
  %t210 = sext i32 0 to i64
  %t211 = sext i32 287 to i64
  %t212 = sub i64 %t211, %t210
  %t213 = add i64 %t212, 1
  %t214 = icmp sgt i64 %t210, %t211
  %t215 = select i1 %t214, i64 0, i64 %t213
  %t216 = icmp ne i64 %t209, 0
  %t217 = icmp ne i64 %t188, 0
  %t218 = or i1 %t216, %t217
  %t219 = icmp ne i64 %t199, %t215
  %t220 = and i1 %t219, %t218
  br i1 %t220, label %L1075, label %L1076, !prof !0
L1075:
  br label %L1068  ; length check failed
L1076:
  call void @llvm.memmove.p0.p0.i64(ptr %t175, ptr %a.data.180, i64 1152, i1 false)
  ; elaborate Fixed_Distance_Code
  %t223 = getelementptr i8, ptr @sparrow__deflate__fixed_distance_code, i64 0
  ; apply Codes_Of (function)
  %fat.data.225 = insertvalue {ptr, ptr} undef, ptr @sparrow__deflate__fixed_distance_length, 0
  %fat.226 = insertvalue {ptr, ptr} %fat.data.225, ptr @.bnd26, 1
  %t227 = call {ptr, ptr} @sparrow__deflate__codes_of_s3462970574({ptr, ptr} %fat.226)
  %a.data.228 = extractvalue {ptr, ptr} %t227, 0
  %t231 = sext i32 0 to i64
  %t232 = sext i32 29 to i64
  %t233 = sub i64 %t232, %t231
  %t234 = add i64 %t233, 1
  %t235 = icmp sgt i64 %t231, %t232
  %t236 = select i1 %t235, i64 0, i64 %t234
  %a.bounds.237 = extractvalue {ptr, ptr} %t227, 1
  %a1.first.addr.238 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.239 = load i32, ptr %a1.first.addr.238
  %a1.last.addr.240 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.241 = load i32, ptr %a1.last.addr.240
  %t242 = sext i32 %a1.first.239 to i64
  %t243 = sext i32 %a1.last.241 to i64
  %t244 = sub i64 %t243, %t242
  %t245 = add i64 %t244, 1
  %t246 = icmp sgt i64 %t242, %t243
  %t247 = select i1 %t246, i64 0, i64 %t245
  %a1.first.addr.248 = getelementptr inbounds i32, ptr %a.bounds.237, i32 0
  %a1.first.249 = load i32, ptr %a1.first.addr.248
  %a1.last.addr.250 = getelementptr inbounds i32, ptr %a.bounds.237, i32 1
  %a1.last.251 = load i32, ptr %a1.last.addr.250
  %t252 = sext i32 %a1.first.249 to i64
  %t253 = sext i32 %a1.last.251 to i64
  %t254 = sub i64 %t253, %t252
  %t255 = add i64 %t254, 1
  %t256 = icmp sgt i64 %t252, %t253
  %t257 = select i1 %t256, i64 0, i64 %t255
  %t258 = sext i32 0 to i64
  %t259 = sext i32 29 to i64
  %t260 = sub i64 %t259, %t258
  %t261 = add i64 %t260, 1
  %t262 = icmp sgt i64 %t258, %t259
  %t263 = select i1 %t262, i64 0, i64 %t261
  %t264 = icmp ne i64 %t257, 0
  %t265 = icmp ne i64 %t236, 0
  %t266 = or i1 %t264, %t265
  %t267 = icmp ne i64 %t247, %t263
  %t268 = and i1 %t267, %t266
  br i1 %t268, label %L1077, label %L1078, !prof !0
L1077:
  br label %L1068  ; length check failed
L1078:
  call void @llvm.memmove.p0.p0.i64(ptr %t223, ptr %a.data.228, i64 120, i1 false)
  store i1 true, ptr @sparrow__deflate__compress_s2626417780.elab  ; Compress body elaborated
  store i1 true, ptr @sparrow__deflate.elab  ; Deflate body elaborated
  ret void
}


; String constants
@sparrow__deflate.elab = linkonce_odr global i1 false
@sparrow__deflate__compress_s2626417780.elab = linkonce_odr global i1 false
@sparrow__deflate__make_length_codes_s2881658620.elab = linkonce_odr global i1 false
@sparrow__deflate__symbol_of_distance_s2598070833.elab = linkonce_odr global i1 false
@sparrow__deflate__make_near_s2802214345.elab = linkonce_odr global i1 false
@sparrow__deflate__make_far_s2802214345.elab = linkonce_odr global i1 false
@sparrow__deflate__distance_code_s2598070833.elab = linkonce_odr global i1 false
@sparrow__deflate__reversed_s3803206274.elab = linkonce_odr global i1 false
@sparrow__deflate__make_codes_s2357489256.elab = linkonce_odr global i1 false
@sparrow__deflate__build_lengths_s3000954169.elab = linkonce_odr global i1 false
@__agg1 = private unnamed_addr constant [640 x i32] [i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1, i32 1]
@sparrow__deflate__fixed_litlen_lengths_s2715026171.elab = linkonce_odr global i1 false
@sparrow__deflate__codes_of_s3462970574.elab = linkonce_odr global i1 false
@sparrow__deflate__put_s3583677245.elab = linkonce_odr global i1 false
@sparrow__deflate__align_s4269016510.elab = linkonce_odr global i1 false
@sparrow__deflate__put_stored_s3549704773.elab = linkonce_odr global i1 false
@sparrow__deflate__put_block_s3756447709.elab = linkonce_odr global i1 false
@data_cost_s12123.elab = linkonce_odr global i1 false
@add_run_s12130.elab = linkonce_odr global i1 false
@put_symbols_s12133.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@length_at_s12150.elab = linkonce_odr global i1 false
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 0, i32 18]  ; static bounds for 1 dims
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 0, i32 18]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 0, i32 287]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 0, i32 287]  ; static bounds for 1 dims
@.bnd12 = private unnamed_addr constant [2 x i32] [i32 0, i32 287]  ; static bounds for 1 dims
@.bnd13 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd14 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd15 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd16 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd17 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd18 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd19 = private unnamed_addr constant [2 x i32] [i32 0, i32 18]  ; static bounds for 1 dims
@.bnd20 = private unnamed_addr constant [2 x i32] [i32 0, i32 18]  ; static bounds for 1 dims
@.bnd21 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd22 = private unnamed_addr constant [2 x i32] [i32 0, i32 285]  ; static bounds for 1 dims
@.bnd23 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@.bnd24 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims
@sparrow__deflate__hash_at_s2715343188.elab = linkonce_odr global i1 false
@sparrow__deflate__offset_of_s4141967080.elab = linkonce_odr global i1 false
@sparrow__deflate__insert_s3824201858.elab = linkonce_odr global i1 false
@sparrow__deflate__find_s2156681900.elab = linkonce_odr global i1 false
@flush_s12203.elab = linkonce_odr global i1 false
@add_s12206.elab = linkonce_odr global i1 false
@__agg2 = private unnamed_addr constant [29 x i32] [i32 3, i32 4, i32 5, i32 6, i32 7, i32 8, i32 9, i32 10, i32 11, i32 13, i32 15, i32 17, i32 19, i32 23, i32 27, i32 31, i32 35, i32 43, i32 51, i32 59, i32 67, i32 83, i32 99, i32 115, i32 131, i32 163, i32 195, i32 227, i32 258]
@__agg3 = private unnamed_addr constant [29 x i32] [i32 0, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0, i32 0, i32 1, i32 1, i32 1, i32 1, i32 2, i32 2, i32 2, i32 2, i32 3, i32 3, i32 3, i32 3, i32 4, i32 4, i32 4, i32 4, i32 5, i32 5, i32 5, i32 5, i32 0]
@__agg4 = private unnamed_addr constant [30 x i32] [i32 1, i32 2, i32 3, i32 4, i32 5, i32 7, i32 9, i32 13, i32 17, i32 25, i32 33, i32 49, i32 65, i32 97, i32 129, i32 193, i32 257, i32 385, i32 513, i32 769, i32 1025, i32 1537, i32 2049, i32 3073, i32 4097, i32 6145, i32 8193, i32 12289, i32 16385, i32 24577]
@__agg5 = private unnamed_addr constant [30 x i32] [i32 0, i32 0, i32 0, i32 0, i32 1, i32 1, i32 2, i32 2, i32 3, i32 3, i32 4, i32 4, i32 5, i32 5, i32 6, i32 6, i32 7, i32 7, i32 8, i32 8, i32 9, i32 9, i32 10, i32 10, i32 11, i32 11, i32 12, i32 12, i32 13, i32 13]
@__agg6 = private unnamed_addr constant [19 x i32] [i32 16, i32 17, i32 18, i32 0, i32 8, i32 7, i32 9, i32 6, i32 10, i32 5, i32 11, i32 4, i32 12, i32 3, i32 13, i32 2, i32 14, i32 1, i32 15]
@__agg7 = private unnamed_addr constant [30 x i32] [i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5, i32 5]
@.bnd25 = private unnamed_addr constant [2 x i32] [i32 0, i32 287]  ; static bounds for 1 dims
@.bnd26 = private unnamed_addr constant [2 x i32] [i32 0, i32 29]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1500, label %L1499, !prof !1  ; stack extent probe
L1499:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1500
L1500:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1502, label %L1501, !prof !1
L1501:
  br label %L1503
L1503:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1502:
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
define linkonce_odr i32 @interfaces__shift_left_s3803206274(i32 %p0, i32 %p1) inlinehint {
entry:
  %value_s11913 = alloca i32
  %amount_s11914 = alloca i32
  store i32 %p0, ptr %value_s11913
  store i32 %p1, ptr %amount_s11914
  ; [turboada-runtime-legacy.ada:66:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:66:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11914, !range !13
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1579, label %L1580  ; IF expression condition
L1579:
  %t10 = add i32 0, 0
  br label %L1581
L1581:
  br label %L1578
L1580:
  %t11 = load i32, ptr %value_s11913
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s11914, !range !13
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L1583, label %L1582, !prof !0
L1583:
  br label %L1584
L1584:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L1582:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = mul i32 %t11, %t23
  br label %L1585
L1585:
  br label %L1578
L1578:
  %t26 = phi i32 [ %t10, %L1581 ], [ %t25, %L1585 ]
  ret i32 %t26
}


; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:67:3]
; ============================================================
define linkonce_odr i32 @interfaces__shift_right_s3803206274(i32 %p0, i32 %p1) inlinehint {
entry:
  %value_s11915 = alloca i32
  %amount_s11916 = alloca i32
  store i32 %p0, ptr %value_s11915
  store i32 %p1, ptr %amount_s11916
  ; [turboada-runtime-legacy.ada:68:6]
  ; RETURN from Shift_Right
  ; [turboada-runtime-legacy.ada:68:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11916, !range !13
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1589, label %L1590  ; IF expression condition
L1589:
  %t10 = add i32 0, 0
  br label %L1591
L1591:
  br label %L1588
L1590:
  %t11 = load i32, ptr %value_s11915
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s11916, !range !13
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L1593, label %L1592, !prof !0
L1593:
  br label %L1594
L1594:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L1592:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = icmp eq i32 %t23, 0
  br i1 %t25, label %L1595, label %L1596, !prof !0
L1595:
  br label %L1594  ; division by zero
L1596:
  %t24 = udiv i32 %t11, %t23
  br label %L1597
L1597:
  br label %L1588
L1588:
  %t26 = phi i32 [ %t10, %L1591 ], [ %t24, %L1597 ]
  ret i32 %t26
}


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
define linkonce_odr i64 @interfaces__shift_left_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s11923 = alloca i64
  %amount_s11924 = alloca i32
  store i64 %p0, ptr %value_s11923
  store i32 %p1, ptr %amount_s11924
  ; [turboada-runtime-legacy.ada:77:6]
  ; RETURN from Shift_Left
  ; [turboada-runtime-legacy.ada:77:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11924, !range !13
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1615, label %L1616  ; IF expression condition
L1615:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L1617
L1617:
  br label %L1614
L1616:
  %t12 = load i64, ptr %value_s11923
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s11924, !range !13
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L1619, label %L1618, !prof !0
L1619:
  br label %L1620
L1620:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L1618:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = mul i64 %t12, %t22
  br label %L1621
L1621:
  br label %L1614
L1614:
  %t25 = phi i64 [ %t11, %L1617 ], [ %t24, %L1621 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Shift_Right
  ; [turboada-runtime-legacy.ada:78:3]
; ============================================================
define linkonce_odr i64 @interfaces__shift_right_s2218569712(i64 %p0, i32 %p1) inlinehint {
entry:
  %value_s11925 = alloca i64
  %amount_s11926 = alloca i32
  store i64 %p0, ptr %value_s11925
  store i32 %p1, ptr %amount_s11926
  ; [turboada-runtime-legacy.ada:79:6]
  ; RETURN from Shift_Right
  ; [turboada-runtime-legacy.ada:79:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11926, !range !13
  %t6 = add i32 0, 64
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1625, label %L1626  ; IF expression condition
L1625:
  %t10 = add i32 0, 0
  %t11 = sext i32 %t10 to i64
  br label %L1627
L1627:
  br label %L1624
L1626:
  %t12 = load i64, ptr %value_s11925
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s11926, !range !13
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L1629, label %L1628, !prof !0
L1629:
  br label %L1630
L1630:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L1628:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t24 = icmp eq i64 %t22, 0
  br i1 %t24, label %L1631, label %L1632, !prof !0
L1631:
  br label %L1630  ; division by zero
L1632:
  %t23 = udiv i64 %t12, %t22
  br label %L1633
L1633:
  br label %L1624
L1624:
  %t25 = phi i64 [ %t11, %L1627 ], [ %t23, %L1633 ]
  ret i64 %t25
}


; ============================================================
; FUNCTION Shift_Right_Arithmetic
  ; [turboada-runtime-legacy.ada:80:3]
; ============================================================
; FUNCTION Rotate_Left
  ; [turboada-runtime-legacy.ada:83:3]
; ============================================================
; FUNCTION Rotate_Right
  ; [turboada-runtime-legacy.ada:85:3]
!7 = !{i32 0, i32 29}
!8 = !{i32 3, i32 259}
!9 = !{i32 0, i32 30}
!10 = !{i32 1, i32 32769}
!11 = !{i32 0, i32 16}
!12 = !{i32 1, i32 16}
!13 = !{i32 0, i32 -2147483648}
!14 = !{i32 0, i32 321}
!15 = !{i32 1, i32 -2147483648}
!16 = !{i8 0, i8 2}
!17 = !{i32 1, i32 31}
!18 = !{i32 4, i32 20}
!19 = !{i32 0, i32 19}
!20 = !{i32 0, i32 317}
!21 = !{i32 0, i32 286}
!22 = !{i32 8, i32 16}
!23 = !{i16 0, i16 -32768}
!24 = !{i8 0, i8 3}
