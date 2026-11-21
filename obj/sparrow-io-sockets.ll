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
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"
@__exc.ada__containers__capacity_error = linkonce_odr constant [30 x i8] c"ADA.CONTAINERS.CAPACITY_ERROR\00"



; External Ada subprogram declarations
declare ptr @__errno_location()
@sparrow__io__platform__balances_ports = external global i8
@sparrow__io__platform__storage_layout = external global ptr
@sparrow__io__platform__clock_realtime_fast = external global i32
@sparrow__io__platform__clock_monotonic_fast = external global i32
@sparrow__io__addresses__any_ipv4 = external global ptr
@sparrow__io__addresses__any_ipv6 = external global ptr
@sparrow__io__addresses__loopback = external global ptr
@sparrow__io__addresses__loopback_ipv6 = external global ptr
declare i8 @sparrow__io__addresses__family_of_s2663529974(ptr nonnull readonly dereferenceable(17))
declare i136 @sparrow__io__addresses__ipv4_s2192704920(i8, i8, i8, i8)
declare {ptr, ptr} @sparrow__io__addresses__bytes_s3768918547(ptr nonnull readonly dereferenceable(17))
declare i136 @sparrow__io__addresses__from_bytes_s2929257355({ptr, ptr})
declare i8 @sparrow__io__addresses__is_any_s3357759813(ptr nonnull readonly dereferenceable(17))
declare i136 @sparrow__io__addresses__unmapped_s3718223637(ptr nonnull readonly dereferenceable(17))
declare void @sparrow__io__addresses__parse_address_s2468842835({ptr, ptr}, ptr nonnull dereferenceable(17), ptr nonnull dereferenceable(1))
declare {ptr, ptr} @sparrow__io__addresses__image_s2949381340(ptr nonnull readonly dereferenceable(17))
declare i32 @sparrow__io__posix__last_errno_s3548187960()
declare i40 @sparrow__io__posix__last_failure_s3628972314()
declare i40 @sparrow__io__posix__classify_s2907241055(i32)
declare i64 @read(i32, i64, i64)
declare i64 @write(i32, i64, i64)
declare i32 @close(i32)
declare i32 @pipe(i64)
declare i64 @signal(i32, i64)
declare i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32, i8)
declare void @sparrow__io__socket_storage__encode_s3974524670(ptr nonnull readonly dereferenceable(17), i16, ptr nonnull readonly dereferenceable(2), ptr nonnull dereferenceable(128), ptr nonnull dereferenceable(4))
declare void @sparrow__io__socket_storage__decode_s3245410504(ptr nonnull readonly dereferenceable(128), ptr nonnull readonly dereferenceable(2), ptr nonnull dereferenceable(17), ptr nonnull dereferenceable(2), ptr nonnull dereferenceable(1))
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

  ; [sparrow-io-sockets.ads:13:4]
  ; CONST Version_4 : i8
@sparrow__io__sockets__version_4 = global i8 0
  ; [sparrow-io-sockets.ads:14:4]
  ; CONST Version_6 : i8
@sparrow__io__sockets__version_6 = global i8 0

; ============================================================
; FUNCTION =
  ; [sparrow-io-sockets.ads:15:4]
; ============================================================
define i8 @sparrow__io__sockets___3d_s3277271702(ptr nonnull readonly dereferenceable(17) %p0, ptr nonnull readonly dereferenceable(17) %p1) inlinehint {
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
  %left_s12276 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  %right_s12277 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  ; [sparrow-io-sockets.ads:15:77]
  ; RETURN from =
  ; apply = (function)
  %t7 = call i1 @_ada_eq_IP_Address_467(ptr %left_s12276, ptr %right_s12277)
  %t8 = zext i1 %t7 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t8
}


; ============================================================
; FUNCTION =
  ; [sparrow-io-sockets.ads:16:4]
; ============================================================
define i8 @sparrow__io__sockets___3d_s2440139670(i8 %p0, i8 %p1) inlinehint nounwind uwtable {
entry:
  %left_s12279 = alloca i8
  %right_s12280 = alloca i8
  store i8 %p0, ptr %left_s12279
  store i8 %p1, ptr %right_s12280
  ; [sparrow-io-sockets.ads:16:81]
  ; RETURN from =
  ; apply = (function)
  %t5 = load i8, ptr %left_s12279, !range !7
  %t6 = load i8, ptr %right_s12280, !range !7
  %t7 = icmp eq i8 %t5, %t6
  %t8 = zext i1 %t7 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t8
}

  ; [sparrow-io-sockets.ads:18:4]
  ; CONST Any_IPv4 : ptr
@sparrow__io__sockets__any_ipv4 = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-sockets.ads:19:4]
  ; CONST Any_IPv6 : ptr
@sparrow__io__sockets__any_ipv6 = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-sockets.ads:20:4]
  ; CONST Loopback : ptr
@sparrow__io__sockets__loopback = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-sockets.ads:21:4]
  ; CONST Loopback_IPv6 : ptr
@sparrow__io__sockets__loopback_ipv6 = global [17 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Image
  ; [sparrow-io-sockets.ads:24:4]
; ============================================================
define {ptr, ptr} @sparrow__io__sockets__image_s2949381340(ptr nonnull readonly dereferenceable(17) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L6, label %L5, !prof !1  ; stack extent probe
L5:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L6
L6:
  %address_s12287 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-sockets.ads:24:73]
  ; RETURN from Image
  ; apply Image (function)
  %t6 = call {ptr, ptr} @sparrow__io__addresses__image_s2949381340(ptr %address_s12287)
  %a.data = extractvalue {ptr, ptr} %t6, 0
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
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
  %t19 = mul i64 %t18, 1
  %a.block.bytes = add i64 %t19, 8  ; bounds and elements together
  %a.bounds.21 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.22 = getelementptr i8, ptr %a.bounds.21, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.21, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.22, ptr %a.data, i64 %t19, i1 false)
  %fat.data = insertvalue {ptr, ptr} undef, ptr %a.data.22, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.21, 1
  ret {ptr, ptr} %fat
}


; ============================================================
; FUNCTION Family_Of
  ; [sparrow-io-sockets.ads:25:4]
; ============================================================
define i8 @sparrow__io__sockets__family_of_s2663529974(ptr nonnull readonly dereferenceable(17) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L8, label %L7, !prof !1  ; stack extent probe
L7:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L8
L8:
  %address_s12289 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-sockets.ads:25:92]
  ; RETURN from Family_Of
  ; apply Family_Of (function)
  %t6 = call i8 @sparrow__io__addresses__family_of_s2663529974(ptr %address_s12289)
  ; bound check omitted: the operands confine the value to Address_Family
  ret i8 %t6
}


; ============================================================
; PROCEDURE Parse_Address
  ; [sparrow-io-sockets.adb:15:4]
; ============================================================
define void @sparrow__io__sockets__parse_address_s2468842835({ptr, ptr} %p0, ptr nonnull noalias dereferenceable(17) %p1, ptr nonnull noalias dereferenceable(1) %p2) {
entry:
  %text_s12335 = alloca {ptr, ptr}
  %t8 = alloca i8  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L10, label %L9, !prof !1  ; stack extent probe
L9:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L10
L10:
  store {ptr, ptr} %p0, ptr %text_s12335
  %address_s12336 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12337 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:16:7]
  ; CALL Parse_Address
  ; apply Parse_Address (procedure)
  %t5 = load {ptr, ptr}, ptr %text_s12335
  %t9 = load i8, ptr %valid_s12337
  store i8 %t9, ptr %t8  ; copy-in
  call void @sparrow__io__addresses__parse_address_s2468842835({ptr, ptr} %t5, ptr %address_s12336, ptr %t8)
  %t10 = load i8, ptr %t8  ; copy-out
  %t13 = sext i8 %t10 to i32
  %t14 = icmp sge i32 %t13, 0
  %t15 = icmp sle i32 %t13, 1
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L12, label %L11, !prof !1
L11:
  br label %L13
L13:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L12:
  store i8 %t10, ptr %valid_s12337  ; OUT param copy-back
  ret void
}

  ; [sparrow-io-sockets.adb:19:4]
  ; CONST AF_UNSPEC : i32
  ; [sparrow-io-sockets.adb:20:4]
  ; CONST SOCK_STREAM : i32
  ; [sparrow-io-sockets.adb:21:4]
  ; CONST IPPROTO_TCP : i32
  ; [sparrow-io-sockets.adb:22:4]
  ; CONST TCP_NODELAY : i32
  ; [sparrow-io-sockets.adb:23:4]
  ; CONST IPPROTO_IPV6 : i32

; ============================================================
; FUNCTION To_Raw
  ; [sparrow-io-sockets.adb:61:4]
; ============================================================
define ptr @sparrow__io__sockets__to_raw_s2420116048(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1) {
entry:
  %port_s12356 = alloca i32
  %result_s12357 = alloca [132 x i8], align 8  ; record type
  %t7 = alloca [128 x i8]  ; array aggregate
  %length_s12358 = alloca i32
  %t34 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L15, label %L14, !prof !1  ; stack extent probe
L14:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L15
L15:
  %address_s12355 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12356
  ; [sparrow-io-sockets.adb:62:7]
  ; VAR Result : ptr
  %t5 = getelementptr i8, ptr %result_s12357, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 132, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %result_s12357, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 128, i1 false)  ; aggregate components 0 .. 127
  %t10 = icmp ne i32 1, 1
  br i1 %t10, label %L16, label %L17, !prof !0
L16:
  br label %L18
L18:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; record component array default does not slide
  unreachable
L17:
  %t12 = getelementptr i8, ptr %t6, i64 0  ; Bytes default
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr %t7, i64 128, i1 false)  ; Bytes default memcpy
  %t13 = add i64 0, 128  ; 'LENGTH (1)
  %t16 = zext i32 0 to i64
  %t17 = zext i32 4294967295 to i64
  %t18 = icmp uge i64 %t13, %t16
  %t19 = icmp sge i64 %t13, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i64 %t13, %t17
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L20, label %L19, !prof !1
L19:
  br label %L18  ; bound check
L20:
  %t23 = getelementptr i8, ptr %t6, i64 128  ; Length default
  %t24 = trunc i64 %t13 to i32
  store i32 %t24, ptr %t23
  ; [sparrow-io-sockets.adb:63:7]
  ; VAR Length : i32
  ; [sparrow-io-sockets.adb:65:7]
  ; CALL Encode
  ; apply Encode (procedure)
  ; apply Unsigned_16 (type conversion)
  %t28 = load i32, ptr %port_s12356, !range !8
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t29 = trunc i32 %t28 to i16
  %t32 = getelementptr i8, ptr %result_s12357, i64 0  ; field
  %t35 = load i32, ptr %length_s12358
  store i32 %t35, ptr %t34  ; copy-in
  call void @sparrow__io__socket_storage__encode_s3974524670(ptr %address_s12355, i16 %t29, ptr @sparrow__io__platform__storage_layout, ptr %t32, ptr %t34)
  %t36 = load i32, ptr %t34  ; copy-out
  %t39 = icmp sge i32 %t36, 1
  %t40 = icmp sle i32 %t36, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L22, label %L21, !prof !1
L21:
  br label %L18  ; bound check
L22:
  store i32 %t36, ptr %length_s12358  ; OUT param copy-back
  ; [sparrow-io-sockets.adb:66:7]
  ; ASSIGN .Length :=
  %t43 = getelementptr i8, ptr %result_s12357, i64 128  ; field
  ; apply unsigned (type conversion)
  %t44 = load i32, ptr %length_s12358
  ; bound check omitted: the operands confine the value to unsigned
  ; bound check omitted: the operands confine the value to unsigned
  store i32 %t44, ptr %t43  ; assignment
  ; [sparrow-io-sockets.adb:67:7]
  ; RETURN from To_Raw
  %t45 = call ptr @__ada_sec_stack_alloc(i64 132)  ; the result, built where it is returned
  call void @llvm.memcpy.p0.p0.i64(ptr %t45, ptr %result_s12357, i64 132, i1 false)  ; record return copy
  ret ptr %t45
}


; ============================================================
; FUNCTION Family_Code
  ; [sparrow-io-sockets.adb:70:4]
; ============================================================
define i32 @sparrow__io__sockets__family_code_s2166155363(ptr nonnull readonly dereferenceable(17) %p0) inlinehint {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L24, label %L23, !prof !1  ; stack extent probe
L23:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L24
L24:
  %address_s12360 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:71:11]
  ; RETURN from Family_Code
  ; apply int (type conversion)
  ; apply Family_Code (function)
  %t7 = call i8 @sparrow__io__socket_storage__family_code_s3498577069(ptr %address_s12360, ptr @sparrow__io__platform__storage_layout)
  ; bound check omitted: the operands confine the value to int
  %t8 = zext i8 %t7 to i32
  ; bound check omitted: the operands confine the value to int
  ret i32 %t8
}


; ============================================================
; PROCEDURE Enable
  ; [sparrow-io-sockets.adb:74:4]
; ============================================================
define void @sparrow__io__sockets__enable_s2290119646(i32 %p0, i32 %p1, i32 %p2) {
entry:
  %socket_s12362 = alloca i32
  %level_s12363 = alloca i32
  %name_s12364 = alloca i32
  %enabled_s12365 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L26, label %L25, !prof !1  ; stack extent probe
L25:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L26
L26:
  store i32 %p0, ptr %socket_s12362
  store i32 %p1, ptr %level_s12363
  store i32 %p2, ptr %name_s12364
  ; [sparrow-io-sockets.adb:75:7]
  ; VAR Enabled : i32
  %t5 = add i32 0, 1
  ; bound check omitted: the operands confine the value to int
  store i32 %t5, ptr %enabled_s12365
  ; [sparrow-io-sockets.adb:77:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t6 = load i32, ptr %socket_s12362
  %t7 = load i32, ptr %level_s12363
  %t8 = load i32, ptr %name_s12364
  %t9 = ptrtoint ptr %enabled_s12365 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t10 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t11 = call i32 @setsockopt(i32 %t6, i32 %t7, i32 %t8, i64 %t9, i32 %t10)
  %t12 = add i32 0, 0
  %t13 = icmp ne i32 %t11, %t12
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L28, label %L29  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L28:
  br label %L27
L29:
  br label %L27
  ; -- END IF
L27:
  ret void
}


; ============================================================
; PROCEDURE Close_Quietly
  ; [sparrow-io-sockets.adb:82:4]
; ============================================================
define void @sparrow__io__sockets__close_quietly_s3720965720(i32 %p0) {
entry:
  %socket_s12367 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L31, label %L30, !prof !1  ; stack extent probe
L30:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L31
L31:
  store i32 %p0, ptr %socket_s12367
  ; [sparrow-io-sockets.adb:83:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Close (function)
  %t5 = load i32, ptr %socket_s12367
  %t6 = call i32 @close(i32 %t5)
  %t7 = add i32 0, 0
  %t8 = icmp ne i32 %t6, %t7
  %t9 = zext i1 %t8 to i8
  %t10 = icmp ne i8 %t9, 0
  br i1 %t10, label %L33, label %L34  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L33:
  br label %L32
L34:
  br label %L32
  ; -- END IF
L32:
  ret void
}


; ============================================================
; FUNCTION Failed
  ; [sparrow-io-sockets.adb:89:4]
; ============================================================
define i40 @sparrow__io__sockets__failed_s3628972314() {
entry:
  %result_s12369 = alloca [5 x i8], align 8  ; record type
  %t7 = alloca i40, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L36, label %L35, !prof !1  ; stack extent probe
L35:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L36
L36:
  ; [sparrow-io-sockets.adb:90:7]
  ; VAR Result : ptr
  %t6 = call i40 @sparrow__io__posix__last_failure_s3628972314()
  store i40 %t6, ptr %t7, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12369, ptr %t7, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:92:7]
  ; IF statement
  ; -- evaluate condition
  %t10 = getelementptr i8, ptr %result_s12369, i64 0  ; field
  %t11 = load i8, ptr %t10  ; .Kind
  %t13 = icmp eq i8 %t11, 0
  %t14 = zext i1 %t13 to i8
  %t15 = icmp ne i8 %t14, 0
  br i1 %t15, label %L38, label %L39  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L38:
  ; [sparrow-io-sockets.adb:93:10]
  ; ASSIGN .Kind :=
  %t17 = getelementptr i8, ptr %result_s12369, i64 0  ; field
  ; bound check omitted: the operands confine the value to Error_Kind
  store i8 10, ptr %t17  ; assignment
  br label %L37
L39:
  br label %L37
  ; -- END IF
L37:
  ; [sparrow-io-sockets.adb:95:7]
  ; RETURN from Failed
  %t20 = load i40, ptr %result_s12369, align 1  ; the result travels in registers
  ret i40 %t20
}


; ============================================================
; PROCEDURE Resolve_All
  ; [sparrow-io-sockets.adb:102:4]
; ============================================================
define void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr} %p0, ptr nonnull noalias %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2) {
entry:
  %host_s12370 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  %hints_s12375 = alloca [48 x i8], align 8  ; record type
  %result_s12376 = alloca ptr, align 8
  %entry_now_s12377 = alloca ptr, align 8
  %found_s12378 = alloca i8, align 4
  %t41 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t149 = alloca i8  ; copy-in/copy-out temp
  %t182 = alloca i8
  %symbol__component_s12448 = alloca ptr  ; the component this iteration names
  %t183 = alloca i64  ; which component the iteration is at
  %given__at_s12385 = alloca {ptr, ptr}  ; overlay address cell
  %a.bounds.slot.310 = alloca [2 x i32]  ; bounds for 1 dims
  %where_s12382 = alloca [128 x i8], align 4
  %port_s12383 = alloca i16
  %decoded_s12384 = alloca [17 x i8], align 8  ; record type
  %t320 = alloca [16 x i8]  ; array aggregate
  %t380 = alloca i16  ; copy-in/copy-out temp
  %t383 = alloca i8  ; copy-in/copy-out temp
  %t396 = alloca i8
  %index_s12449 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L41, label %L40, !prof !1  ; stack extent probe
L40:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L41
L41:
  store {ptr, ptr} %p0, ptr %host_s12370
  %addresses_s12371 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %count_s12372 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:104:7]
  ; VAR Hints : ptr
  %t8 = getelementptr i8, ptr %hints_s12375, i64 4  ; field
  store i32 0, ptr %t8
  %t10 = getelementptr i8, ptr %hints_s12375, i64 8  ; field
  store i32 1, ptr %t10
  %t12 = getelementptr i8, ptr %hints_s12375, i64 0  ; field
  %t13 = add i32 0, 0
  store i32 %t13, ptr %t12
  %t14 = getelementptr i8, ptr %hints_s12375, i64 12  ; field
  %t15 = add i32 0, 0
  store i32 %t15, ptr %t14
  %t16 = getelementptr i8, ptr %hints_s12375, i64 16  ; field
  %t17 = add i32 0, 0
  store i32 %t17, ptr %t16
  %t18 = getelementptr i8, ptr %hints_s12375, i64 24  ; field
  store i64 0, ptr %t18
  %t20 = getelementptr i8, ptr %hints_s12375, i64 32  ; field
  store i64 0, ptr %t20
  %t22 = getelementptr i8, ptr %hints_s12375, i64 40  ; Next
  store ptr null, ptr %t22  ; access default = null
  ; [sparrow-io-sockets.adb:105:7]
  ; VAR Result : ptr
  store ptr null, ptr %result_s12376  ; default null
  ; [sparrow-io-sockets.adb:106:7]
  ; VAR Entry_Now : ptr
  store ptr null, ptr %entry_now_s12377  ; default null
  ; [sparrow-io-sockets.adb:107:7]
  ; VAR Found : i8
  ; [sparrow-io-sockets.adb:109:7]
  ; ASSIGN Addresses :=
  %t23 = load {ptr, ptr}, ptr %addresses_s12371
  %a.bounds = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %t31 = sub i64 %t30, %t29
  %t32 = add i64 %t31, 1
  %t33 = icmp sgt i64 %t29, %t30
  %t34 = select i1 %t33, i64 0, i64 %t32
  %t35 = mul i64 %t34, 17
  %t36 = icmp slt i64 %t35, 0
  %t37 = select i1 %t36, i64 0, i64 %t35
  %t38 = icmp ugt i64 %t37, 2147483647
  br i1 %t38, label %L42, label %L43, !prof !0
L42:
  br label %L44
L44:
  %t39 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t39)  ; aggregate size exceeds INTEGER range
  unreachable
L43:
  %t40 = call ptr @__ada_sec_stack_alloc(i64 %t37)  ; an actual too large to trust to the stack
  %t42 = icmp sgt i32 %a1.first, %a1.last
  br i1 %t42, label %L48, label %L45, !prof !5  ; -> loop.exit / loop.init
L45:
  store i32 %a1.first, ptr %t41
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L46
L46:
  %t44 = load i32, ptr %t41
  %t45 = sub i32 %t44, %a1.first
  %t47 = sext i32 %t45 to i64
  %t48 = mul i64 %t47, 17
  %t49 = getelementptr i8, ptr %t40, i64 %t48
  call void @llvm.memcpy.p0.p0.i64(ptr %t49, ptr @sparrow__io__sockets__loopback, i64 17, i1 false)
  br label %L47
L47:
  %t50 = icmp eq i32 %t44, %a1.last
  br i1 %t50, label %L48, label %L49  ; -> loop.exit / loop.inc
L49:
  %t51 = add nsw i32 %t44, 1
  store i32 %t51, ptr %t41
  br label %L46
L48:
  %a1.first.addr.53 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %a1.first, ptr %a1.first.addr.53
  %a1.last.addr.54 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %a1.last, ptr %a1.last.addr.54
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t40, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = sext i32 %a1.first.60 to i64
  %t64 = sext i32 %a1.last.62 to i64
  %t65 = sub i64 %t64, %t63
  %t66 = add i64 %t65, 1
  %t67 = icmp sgt i64 %t63, %t64
  %t68 = select i1 %t67, i64 0, i64 %t66
  %t69 = icmp slt i64 %t68, 0
  %t70 = select i1 %t69, i64 0, i64 %t68
  %t71 = mul i64 %t70, 17  ; * element size
  %a.bounds.72 = extractvalue {ptr, ptr} %fat, 1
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
  %a1.first.addr.83 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.84 = load i32, ptr %a1.first.addr.83
  %a1.last.addr.85 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.86 = load i32, ptr %a1.last.addr.85
  %t87 = sext i32 %a1.first.84 to i64
  %t88 = sext i32 %a1.last.86 to i64
  %t89 = sub i64 %t88, %t87
  %t90 = add i64 %t89, 1
  %t91 = icmp sgt i64 %t87, %t88
  %t92 = select i1 %t91, i64 0, i64 %t90
  %a1.first.addr.93 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.94 = load i32, ptr %a1.first.addr.93
  %a1.last.addr.95 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.96 = load i32, ptr %a1.last.addr.95
  %t97 = sext i32 %a1.first.94 to i64
  %t98 = sext i32 %a1.last.96 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %a1.first.addr.103 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.104 = load i32, ptr %a1.first.addr.103
  %a1.last.addr.105 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.106 = load i32, ptr %a1.last.addr.105
  %t107 = sext i32 %a1.first.104 to i64
  %t108 = sext i32 %a1.last.106 to i64
  %t109 = sub i64 %t108, %t107
  %t110 = add i64 %t109, 1
  %t111 = icmp sgt i64 %t107, %t108
  %t112 = select i1 %t111, i64 0, i64 %t110
  %t113 = icmp ne i64 %t92, 0
  %t114 = icmp ne i64 %t112, 0
  %t115 = or i1 %t113, %t114
  %t116 = icmp ne i64 %t82, %t102
  %t117 = and i1 %t116, %t115
  br i1 %t117, label %L50, label %L51, !prof !0
L50:
  br label %L52
L52:
  %t118 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t118)  ; length check failed
  unreachable
L51:
  %a.data.119 = extractvalue {ptr, ptr} %fat, 0
  call void @llvm.memmove.p0.p0.i64(ptr %a.data, ptr %a.data.119, i64 %t71, i1 false)
  ; [sparrow-io-sockets.adb:110:7]
  ; ASSIGN Count :=
  %t120 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t120, ptr %count_s12372  ; assignment
  ; [sparrow-io-sockets.adb:111:7]
  ; CALL Parse_Address
  ; apply Parse_Address (procedure)
  %t122 = load {ptr, ptr}, ptr %host_s12370
  %t123 = load {ptr, ptr}, ptr %addresses_s12371
  %a.data.124 = extractvalue {ptr, ptr} %t123, 0
  %a.bounds.125 = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr.126 = getelementptr inbounds i32, ptr %a.bounds.125, i32 0
  %a1.first.127 = load i32, ptr %a1.first.addr.126
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.125, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t131 = load {ptr, ptr}, ptr %addresses_s12371
  %a.bounds.132 = extractvalue {ptr, ptr} %t131, 1
  %a1.first.addr.133 = getelementptr inbounds i32, ptr %a.bounds.132, i32 0
  %a1.first.134 = load i32, ptr %a1.first.addr.133
  %a.last = sext i32 %a1.first.134 to i64
  %t136 = sext i32 %a1.first.127 to i64
  %t137 = sext i32 %a1.last.129 to i64
  %index.offset = sub i64 %a.last, %t136  ; index - first
  %t139 = sub i64 %t137, %t136
  %t140 = add i64 %t139, 1
  %t141 = icmp slt i64 %t140, 1
  %index.room = select i1 %t141, i64 0, i64 %t140  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L53, label %L54, !prof !0
L53:
  br label %L52  ; index check failed
L54:
  %t144 = sext i32 %a1.first.134 to i64
  %t145 = sext i32 %a1.first.127 to i64
  %elt.offset = sub nsw i64 %t144, %t145  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [17 x i8], ptr %a.data.124, i64 %elt.offset  ; &A (I) (composite component)
  %t150 = load i8, ptr %found_s12378
  store i8 %t150, ptr %t149  ; copy-in
  call void @sparrow__io__sockets__parse_address_s2468842835({ptr, ptr} %t122, ptr %a.elt.addr, ptr %t149)
  %t151 = load i8, ptr %t149  ; copy-out
  %t154 = sext i8 %t151 to i32
  %t155 = icmp sge i32 %t154, 0
  %t156 = icmp sle i32 %t154, 1
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L56, label %L55, !prof !1
L55:
  br label %L52  ; bound check
L56:
  store i8 %t151, ptr %found_s12378  ; OUT param copy-back
  ; [sparrow-io-sockets.adb:112:7]
  ; IF statement
  ; -- evaluate condition
  %t158 = load i8, ptr %found_s12378
  %t159 = icmp ne i8 %t158, 0
  br i1 %t159, label %L58, label %L59  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L58:
  ; [sparrow-io-sockets.adb:113:10]
  ; ASSIGN Count :=
  %t160 = add i32 0, 1
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t160, ptr %count_s12372  ; assignment
  ; [sparrow-io-sockets.adb:114:10]
  ; RETURN from Resolve_All
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-io-sockets.adb:115:7]
L59:
  %t164 = load {ptr, ptr}, ptr %host_s12370
  %a.bounds.165 = extractvalue {ptr, ptr} %t164, 1
  %a1.first.addr.166 = getelementptr inbounds i32, ptr %a.bounds.165, i32 0
  %a1.first.167 = load i32, ptr %a1.first.addr.166
  %a1.last.addr.168 = getelementptr inbounds i32, ptr %a.bounds.165, i32 1
  %a1.last.169 = load i32, ptr %a1.last.addr.168
  %t170 = sext i32 %a1.first.167 to i64
  %t171 = sext i32 %a1.last.169 to i64
  %t172 = sub i64 %t171, %t170
  %t173 = add i64 %t172, 1
  %t174 = icmp sgt i64 %t170, %t171
  %t175 = select i1 %t174, i64 0, i64 %t173
  %t176 = add i32 0, 0
  %t178 = sext i32 %t176 to i64
  %t177 = icmp eq i64 %t175, %t178
  %t179 = zext i1 %t177 to i8
  %t180 = icmp ne i8 %t179, 0
  br label %Lorelse_check62
Lorelse_check62:
  br i1 %t180, label %Lorelse_done61, label %Lorelse_right60
Lorelse_right60:
  ; [sparrow-io-sockets.adb:115:38]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t182
  ; [sparrow-io-sockets.adb:115:38]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t184 = load {ptr, ptr}, ptr %host_s12370
  %a.data.185 = extractvalue {ptr, ptr} %t184, 0
  %a.bounds.186 = extractvalue {ptr, ptr} %t184, 1
  %a1.first.addr.187 = getelementptr inbounds i32, ptr %a.bounds.186, i32 0
  %a1.first.188 = load i32, ptr %a1.first.addr.187
  %a1.last.addr.189 = getelementptr inbounds i32, ptr %a.bounds.186, i32 1
  %a1.last.190 = load i32, ptr %a1.last.addr.189
  %t191 = sext i32 %a1.first.188 to i64
  %t192 = sext i32 %a1.last.190 to i64
  %t193 = sub i64 %t192, %t191
  %t194 = add i64 %t193, 1
  %t195 = icmp sgt i64 %t191, %t192
  %t196 = select i1 %t195, i64 0, i64 %t194
  %Symbol.last = sub i64 %t196, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t196, 0
  br i1 %Symbol.none, label %L68, label %L65, !prof !5  ; -> loop.exit / loop.init
L65:
  store i64 0, ptr %t183
  %iteration.mark.200 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L66
L66:
  %t201 = load i64, ptr %t183
  %a.elt.addr.202 = getelementptr inbounds i8, ptr %a.data.185, i64 %t201  ; &A (I)
  store ptr %a.elt.addr.202, ptr %symbol__component_s12448  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t204 = load ptr, ptr %symbol__component_s12448  ; renamed address
  %t203 = load i8, ptr %t204
  %t206 = icmp eq i8 %t203, 0
  %t207 = zext i1 %t206 to i8
  %t208 = icmp ne i8 %t207, 0
  br i1 %t208, label %L70, label %L69  ; the predicate decides / the domain goes on
L70:
  br label %L64
L69:
  br label %L67
L67:
  %t209 = icmp eq i64 %t201, %Symbol.last
  br i1 %t209, label %L68, label %L71  ; -> loop.exit / loop.inc
L71:
  %t210 = add nsw i64 %t201, 1
  store i64 %t210, ptr %t183
  br label %L66
L68:
  br label %L63
  ; -- the predicate decided the value before the domain ran out
L64:
  store i8 1, ptr %t182
  br label %L63
L63:
  %t211 = load i8, ptr %t182
  %t212 = icmp ne i8 %t211, 0
  br label %Lorelse_merge72
Lorelse_merge72:
  br label %Lorelse_done61
Lorelse_done61:
  %t213 = phi i1 [ true, %Lorelse_check62 ], [ %t212, %Lorelse_merge72 ]
  %t214 = zext i1 %t213 to i8
  %t215 = icmp ne i8 %t214, 0
  br i1 %t215, label %L73, label %L74  ; ELSIF cond
L73:
  ; [sparrow-io-sockets.adb:116:10]
  ; RETURN from Resolve_All
  %ss.mark.held.216 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.216)  ; leaving every secondary stack master
  ret void
L74:
  br label %L57
  ; -- END IF
L57:
  ; [sparrow-io-sockets.adb:119:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Getaddrinfo (function)
  ; apply To_C (function)
  %t217 = load {ptr, ptr}, ptr %host_s12370
  %t218 = call {ptr, ptr} @sparrow__strings__to_c_s2511072277({ptr, ptr} %t217)
  %t220 = ptrtoint ptr %hints_s12375 to i64  ; 'ADDRESS
  %t222 = load ptr, ptr %result_s12376
  %t223 = icmp eq ptr %t222, null
  br i1 %t223, label %L76, label %L77, !prof !0
L76:
  br label %L52  ; access-to-object attribute prefix is null
L77:
  %t221 = getelementptr i8, ptr %result_s12376, i64 0  ; 'Access
  %t225 = call i32 @getaddrinfo({ptr, ptr} %t218, i64 0, i64 %t220, ptr %t221)
  %t226 = add i32 0, 0
  %t227 = icmp ne i32 %t225, %t226
  %t228 = zext i1 %t227 to i8
  %t229 = icmp ne i8 %t228, 0
  br label %Lorelse_check80
Lorelse_check80:
  br i1 %t229, label %Lorelse_done79, label %Lorelse_right78
Lorelse_right78:
  %t230 = load ptr, ptr %result_s12376
  %t231 = inttoptr i64 0 to ptr
  %t232 = icmp eq ptr %t230, %t231
  %t233 = zext i1 %t232 to i8
  %t234 = icmp ne i8 %t233, 0
  br label %Lorelse_merge81
Lorelse_merge81:
  br label %Lorelse_done79
Lorelse_done79:
  %t235 = phi i1 [ true, %Lorelse_check80 ], [ %t234, %Lorelse_merge81 ]
  %t236 = zext i1 %t235 to i8
  %t237 = icmp ne i8 %t236, 0
  br i1 %t237, label %L82, label %L83  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L82:
  ; [sparrow-io-sockets.adb:121:10]
  ; RETURN from Resolve_All
  %ss.mark.held.238 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.238)  ; leaving every secondary stack master
  ret void
L83:
  br label %L75
  ; -- END IF
L75:
  ; [sparrow-io-sockets.adb:124:7]
  ; ASSIGN Entry_Now :=
  %t239 = load ptr, ptr %result_s12376
  store ptr %t239, ptr %entry_now_s12377  ; assignment
  ; [sparrow-io-sockets.adb:125:7]
  ; LOOP (anonymous)
  %iteration.mark.241 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L84
  ; -- loop header (L84)
L84:
  ; -- WHILE condition
  %t242 = load ptr, ptr %entry_now_s12377
  %t243 = inttoptr i64 0 to ptr
  %t244 = icmp ne ptr %t242, %t243
  %t245 = zext i1 %t244 to i8
  %t246 = icmp ne i8 %t245, 0
  br label %Landthen_check89
Landthen_check89:
  br i1 %t246, label %Landthen_right87, label %Landthen_done88
Landthen_right87:
  %t247 = load i32, ptr %count_s12372, !range !9
  %t249 = load {ptr, ptr}, ptr %addresses_s12371
  %a.bounds.250 = extractvalue {ptr, ptr} %t249, 1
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
  %t262 = sext i32 %t247 to i64
  %t261 = icmp slt i64 %t262, %t260
  %t263 = zext i1 %t261 to i8
  %t264 = icmp ne i8 %t263, 0
  br label %Landthen_merge90
Landthen_merge90:
  br label %Landthen_done88
Landthen_done88:
  %t265 = phi i1 [ false, %Landthen_check89 ], [ %t264, %Landthen_merge90 ]
  %t266 = zext i1 %t265 to i8
  %t267 = icmp ne i8 %t266, 0
  br i1 %t267, label %L85, label %L86  ; WHILE cond -> body/exit
  ; -- loop body (L85)
L85:
  ; [sparrow-io-sockets.adb:126:10]
  ; IF statement
  ; -- evaluate condition
  %t268 = load ptr, ptr %entry_now_s12377
  %t269 = icmp eq ptr %t268, null
  br i1 %t269, label %L92, label %L93, !prof !0
L92:
  br label %L52  ; access check (null dereference)
L93:
  %t270 = getelementptr i8, ptr %t268, i64 24  ; field
  %t271 = load i64, ptr %t270  ; .Address
  %t273 = icmp ne i64 %t271, 0
  %t274 = zext i1 %t273 to i8
  %t275 = icmp ne i8 %t274, 0
  br label %Landthen_check96
Landthen_check96:
  br i1 %t275, label %Landthen_right94, label %Landthen_done95
Landthen_right94:
  %t276 = load ptr, ptr %entry_now_s12377
  %t277 = icmp eq ptr %t276, null
  br i1 %t277, label %L97, label %L98, !prof !0
L97:
  br label %L52  ; access check (null dereference)
L98:
  %t278 = getelementptr i8, ptr %t276, i64 16  ; field
  %t279 = load i32, ptr %t278  ; .Address_Length
  %t280 = add i32 0, 16
  %t281 = add i64 0, 128  ; 'LENGTH (1)
  %t282 = zext i32 %t279 to i64
  %t283 = zext i32 %t280 to i64
  %t284 = icmp uge i64 %t282, %t283
  %t285 = icmp ule i64 %t282, %t281
  %t286 = and i1 %t284, %t285
  %t287 = zext i1 %t286 to i8
  %t288 = icmp ne i8 %t287, 0
  br label %Landthen_merge99
Landthen_merge99:
  br label %Landthen_done95
Landthen_done95:
  %t289 = phi i1 [ false, %Landthen_check96 ], [ %t288, %Landthen_merge99 ]
  %t290 = zext i1 %t289 to i8
  %t291 = icmp ne i8 %t290, 0
  br i1 %t291, label %L100, label %L101  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L100:
  ; [sparrow-io-sockets.adb:129:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:131:32]
  ; FOR Given USE AT (overlay)
  %t292 = load ptr, ptr %entry_now_s12377
  %t293 = icmp eq ptr %t292, null
  br i1 %t293, label %L102, label %L103, !prof !0
L102:
  br label %L52  ; access check (null dereference)
L103:
  %t294 = getelementptr i8, ptr %t292, i64 24  ; field
  %t295 = load i64, ptr %t294  ; .Address
  %t296 = inttoptr i64 %t295 to ptr
  ; apply NATURAL (type conversion)
  %t298 = load ptr, ptr %entry_now_s12377
  %t299 = icmp eq ptr %t298, null
  br i1 %t299, label %L104, label %L105, !prof !0
L104:
  br label %L52  ; access check (null dereference)
L105:
  %t300 = getelementptr i8, ptr %t298, i64 16  ; field
  %t301 = load i32, ptr %t300  ; .Address_Length
  %t304 = zext i32 %t301 to i64
  %t305 = sext i32 0 to i64
  %t306 = sext i32 2147483647 to i64
  %t307 = icmp sge i64 %t304, %t305
  %t308 = icmp sle i64 %t304, %t306
  %t309 = and i1 %t307, %t308
  br i1 %t309, label %L107, label %L106, !prof !1
L106:
  br label %L52  ; bound check
L107:
  %a1.first.addr.311 = getelementptr inbounds i32, ptr %a.bounds.slot.310, i32 0
  store i32 1, ptr %a1.first.addr.311
  %a1.last.addr.312 = getelementptr inbounds i32, ptr %a.bounds.slot.310, i32 1
  store i32 %t301, ptr %a1.last.addr.312
  %fat.data.313 = insertvalue {ptr, ptr} undef, ptr %t296, 0
  %fat.314 = insertvalue {ptr, ptr} %fat.data.313, ptr %a.bounds.slot.310, 1
  store {ptr, ptr} %fat.314, ptr %given__at_s12385  ; the overlaid object, with its own subtype's bounds
  ; [sparrow-io-sockets.adb:132:16]
  ; VAR Where : ptr
  call void @llvm.memset.p0.i64(ptr %where_s12382, i8 0, i64 128, i1 false)  ; aggregate components 0 .. 127
  ; [sparrow-io-sockets.adb:133:16]
  ; VAR Port : i16
  ; [sparrow-io-sockets.adb:134:16]
  ; VAR Decoded : ptr
  %t316 = getelementptr i8, ptr %decoded_s12384, i64 0
  call void @llvm.memset.p0.i64(ptr %t316, i8 0, i64 17, i1 false)  ; cleared
  %t317 = getelementptr i8, ptr %decoded_s12384, i64 0
  %t319 = getelementptr i8, ptr %t317, i64 0  ; Family default
  store i8 0, ptr %t319
  call void @llvm.memset.p0.i64(ptr %t320, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t323 = icmp ne i32 1, 1
  br i1 %t323, label %L108, label %L109, !prof !0
L108:
  br label %L52  ; record component array default does not slide
L109:
  %t324 = getelementptr i8, ptr %t317, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t324, ptr %t320, i64 16, i1 false)  ; Raw default memcpy
  ; [sparrow-io-sockets.adb:136:16]
  ; ASSIGN indexed/slice :=
  %t328 = load {ptr, ptr}, ptr %given__at_s12385
  %a.bounds.329 = extractvalue {ptr, ptr} %t328, 1
  %a1.first.addr.330 = getelementptr inbounds i32, ptr %a.bounds.329, i32 0
  %a1.first.331 = load i32, ptr %a1.first.addr.330
  %a1.last.addr.332 = getelementptr inbounds i32, ptr %a.bounds.329, i32 1
  %a1.last.333 = load i32, ptr %a1.last.addr.332
  %t334 = sext i32 %a1.first.331 to i64
  %t335 = sext i32 %a1.last.333 to i64
  %t338 = icmp slt i64 %t334, 1
  %t339 = icmp sgt i64 %t334, 128
  %t340 = or i1 %t338, %t339
  %t341 = icmp slt i64 %t335, 1
  %t342 = or i1 %t340, %t341
  %t343 = icmp sgt i64 %t335, 128
  %t344 = or i1 %t342, %t343
  %t345 = icmp sle i64 %t334, %t335
  %t346 = and i1 %t344, %t345
  br i1 %t346, label %L110, label %L111, !prof !0
L110:
  br label %L52  ; slice bound outside array
L111:
  %t347 = sub i64 %t334, 1  ; slice start - array low
  %t348 = sext i64 %t334 to i128
  %t349 = sext i64 %t335 to i128
  %t350 = sub i128 %t349, %t348
  %t351 = add i128 %t350, 1
  %t352 = icmp sgt i128 %t348, %t349
  %t353 = select i1 %t352, i128 0, i128 %t351
  %t354 = trunc i128 %t353 to i64
  %t355 = load {ptr, ptr}, ptr %given__at_s12385
  %a.data.357 = extractvalue {ptr, ptr} %t355, 0
  %t358 = icmp eq ptr %a.data.357, null
  br i1 %t358, label %L112, label %L113, !prof !0
L112:
  br label %L52  ; access check (null dereference)
L113:
  %a.data.360 = extractvalue {ptr, ptr} %t355, 0
  %a.bounds.362 = extractvalue {ptr, ptr} %t355, 1
  %a1.first.addr.363 = getelementptr inbounds i32, ptr %a.bounds.362, i32 0
  %a1.first.364 = load i32, ptr %a1.first.addr.363
  %a1.last.addr.365 = getelementptr inbounds i32, ptr %a.bounds.362, i32 1
  %a1.last.366 = load i32, ptr %a1.last.addr.365
  %t367 = sext i32 %a1.first.364 to i64
  %t368 = sext i32 %a1.last.366 to i64
  %t369 = sub i64 %t368, %t367
  %t370 = add i64 %t369, 1
  %t371 = icmp sgt i64 %t367, %t368
  %t372 = select i1 %t371, i64 0, i64 %t370
  %t373 = icmp ne i64 %t372, %t354
  br i1 %t373, label %L114, label %L115, !prof !0
L114:
  br label %L52  ; length check failed
L115:
  %a.elt.addr.374 = getelementptr inbounds [1 x i8], ptr %where_s12382, i64 %t347  ; &A (component)
  %a.elt.addr.375 = getelementptr inbounds [1 x i8], ptr %a.data.360, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.374, ptr %a.elt.addr.375, i64 %t354, i1 false)
  ; [sparrow-io-sockets.adb:137:16]
  ; CALL Decode
  ; apply Decode (procedure)
  %t381 = load i16, ptr %port_s12383
  store i16 %t381, ptr %t380  ; copy-in
  %t384 = load i8, ptr %found_s12378
  store i8 %t384, ptr %t383  ; copy-in
  call void @sparrow__io__socket_storage__decode_s3245410504(ptr %where_s12382, ptr @sparrow__io__platform__storage_layout, ptr %decoded_s12384, ptr %t380, ptr %t383)
  %t385 = load i16, ptr %t380  ; copy-out
  store i16 %t385, ptr %port_s12383  ; OUT param copy-back
  %t386 = load i8, ptr %t383  ; copy-out
  %t389 = sext i8 %t386 to i32
  %t390 = icmp sge i32 %t389, 0
  %t391 = icmp sle i32 %t389, 1
  %t392 = and i1 %t390, %t391
  br i1 %t392, label %L117, label %L116, !prof !1
L116:
  br label %L52  ; bound check
L117:
  store i8 %t386, ptr %found_s12378  ; OUT param copy-back
  ; [sparrow-io-sockets.adb:139:16]
  ; IF statement
  ; -- evaluate condition
  %t393 = load i8, ptr %found_s12378
  %t394 = icmp ne i8 %t393, 0
  br label %Landthen_check121
Landthen_check121:
  br i1 %t394, label %Landthen_right119, label %Landthen_done120
Landthen_right119:
  ; [sparrow-io-sockets.adb:139:35]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t396
  ; [sparrow-io-sockets.adb:139:35]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t397 = add i32 0, 1
  %t398 = load i32, ptr %count_s12372, !range !9
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t397, %t398
  br i1 %Index.range.null, label %L127, label %L124, !prof !5  ; -> loop.exit / loop.init
L124:
  store i32 %t397, ptr %index_s12449
  %iteration.mark.400 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L125
L125:
  %t401 = load i32, ptr %index_s12449
  ; -- the predicate, for this value of the loop parameter
  ; apply Addresses (symbol)
  %t402 = load {ptr, ptr}, ptr %addresses_s12371
  %a.data.403 = extractvalue {ptr, ptr} %t402, 0
  %a.bounds.404 = extractvalue {ptr, ptr} %t402, 1
  %a1.first.addr.405 = getelementptr inbounds i32, ptr %a.bounds.404, i32 0
  %a1.first.406 = load i32, ptr %a1.first.addr.405
  %a1.last.addr.407 = getelementptr inbounds i32, ptr %a.bounds.404, i32 1
  %a1.last.408 = load i32, ptr %a1.last.addr.407
  %t410 = load {ptr, ptr}, ptr %addresses_s12371
  %a.bounds.411 = extractvalue {ptr, ptr} %t410, 1
  %a1.first.addr.412 = getelementptr inbounds i32, ptr %a.bounds.411, i32 0
  %a1.first.413 = load i32, ptr %a1.first.addr.412
  %t414 = add i32 0, 1
  %t416 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.413, i32 %t414)
  %t417 = extractvalue {i32, i1} %t416, 0
  %t418 = extractvalue {i32, i1} %t416, 1
  br i1 %t418, label %L128, label %L129, !prof !0
L128:
  br label %L52  ; arithmetic overflow
L129:
  %t419 = load i32, ptr %index_s12449, !range !9
  %t421 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t417, i32 %t419)
  %t422 = extractvalue {i32, i1} %t421, 0
  %t423 = extractvalue {i32, i1} %t421, 1
  br i1 %t423, label %L130, label %L131, !prof !0
L130:
  br label %L52  ; arithmetic overflow
L131:
  %a.last.424 = sext i32 %t422 to i64
  %t425 = sext i32 %a1.first.406 to i64
  %t426 = sext i32 %a1.last.408 to i64
  %index.offset.427 = sub i64 %a.last.424, %t425  ; index - first
  %t428 = sub i64 %t426, %t425
  %t429 = add i64 %t428, 1
  %t430 = icmp slt i64 %t429, 1
  %index.room.431 = select i1 %t430, i64 0, i64 %t429  ; the elements
  %index.outside.432 = icmp uge i64 %index.offset.427, %index.room.431
  br i1 %index.outside.432, label %L132, label %L133, !prof !0
L132:
  br label %L52  ; index check failed
L133:
  %t433 = sext i32 %t422 to i64
  %t434 = sext i32 %a1.first.406 to i64
  %elt.offset.435 = sub nsw i64 %t433, %t434  ; index - A'FIRST
  %a.elt.addr.436 = getelementptr inbounds [17 x i8], ptr %a.data.403, i64 %elt.offset.435  ; &A (I) (composite component)
  %t438 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %a.elt.addr.436, ptr %decoded_s12384)
  %t439 = xor i8 %t438, 1
  %t440 = icmp ne i8 %t439, 0
  br i1 %t440, label %L134, label %L135  ; the predicate decides / the domain goes on
L135:
  br label %L123
L134:
  br label %L126
L126:
  %Index.at.last = icmp eq i32 %t401, %t398
  br i1 %Index.at.last, label %L127, label %L136  ; -> loop.exit / loop.inc
L136:
  %t442 = add nsw i32 %t401, 1
  store i32 %t442, ptr %index_s12449
  br label %L125
L127:
  br label %L122
  ; -- the predicate decided the value before the domain ran out
L123:
  store i8 0, ptr %t396
  br label %L122
L122:
  %t443 = load i8, ptr %t396
  %t444 = icmp ne i8 %t443, 0
  br label %Landthen_merge137
Landthen_merge137:
  br label %Landthen_done120
Landthen_done120:
  %t445 = phi i1 [ false, %Landthen_check121 ], [ %t444, %Landthen_merge137 ]
  %t446 = zext i1 %t445 to i8
  %t447 = icmp ne i8 %t446, 0
  br i1 %t447, label %L138, label %L139  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L138:
  ; [sparrow-io-sockets.adb:141:19]
  ; ASSIGN Count :=
  %t448 = load i32, ptr %count_s12372, !range !9
  %t449 = add i32 0, 1
  %t451 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t448, i32 %t449)
  %t452 = extractvalue {i32, i1} %t451, 0
  %t453 = extractvalue {i32, i1} %t451, 1
  br i1 %t453, label %L140, label %L141, !prof !0
L140:
  br label %L52  ; arithmetic overflow
L141:
  %t457 = icmp sge i32 %t452, 0
  %t458 = icmp sle i32 %t452, 2147483647
  %t459 = and i1 %t457, %t458
  br i1 %t459, label %L143, label %L142, !prof !1
L142:
  br label %L52  ; bound check
L143:
  store i32 %t452, ptr %count_s12372  ; assignment
  ; [sparrow-io-sockets.adb:142:19]
  ; ASSIGN indexed/slice :=
  %t460 = load {ptr, ptr}, ptr %addresses_s12371
  %a.data.461 = extractvalue {ptr, ptr} %t460, 0
  %a.bounds.462 = extractvalue {ptr, ptr} %t460, 1
  %a1.first.addr.463 = getelementptr inbounds i32, ptr %a.bounds.462, i32 0
  %a1.first.464 = load i32, ptr %a1.first.addr.463
  %a1.last.addr.465 = getelementptr inbounds i32, ptr %a.bounds.462, i32 1
  %a1.last.466 = load i32, ptr %a1.last.addr.465
  %t468 = load {ptr, ptr}, ptr %addresses_s12371
  %a.bounds.469 = extractvalue {ptr, ptr} %t468, 1
  %a1.first.addr.470 = getelementptr inbounds i32, ptr %a.bounds.469, i32 0
  %a1.first.471 = load i32, ptr %a1.first.addr.470
  %t472 = add i32 0, 1
  %t474 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first.471, i32 %t472)
  %t475 = extractvalue {i32, i1} %t474, 0
  %t476 = extractvalue {i32, i1} %t474, 1
  br i1 %t476, label %L144, label %L145, !prof !0
L144:
  br label %L52  ; arithmetic overflow
L145:
  %t477 = load i32, ptr %count_s12372, !range !9
  %t479 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t475, i32 %t477)
  %t480 = extractvalue {i32, i1} %t479, 0
  %t481 = extractvalue {i32, i1} %t479, 1
  br i1 %t481, label %L146, label %L147, !prof !0
L146:
  br label %L52  ; arithmetic overflow
L147:
  %a.last.482 = sext i32 %t480 to i64
  %t483 = sext i32 %a1.first.464 to i64
  %t484 = sext i32 %a1.last.466 to i64
  %index.offset.485 = sub i64 %a.last.482, %t483  ; index - first
  %t486 = sub i64 %t484, %t483
  %t487 = add i64 %t486, 1
  %t488 = icmp slt i64 %t487, 1
  %index.room.489 = select i1 %t488, i64 0, i64 %t487  ; the elements
  %index.outside.490 = icmp uge i64 %index.offset.485, %index.room.489
  br i1 %index.outside.490, label %L148, label %L149, !prof !0
L148:
  br label %L52  ; index check failed
L149:
  %t491 = sext i32 %t480 to i64
  %t492 = sext i32 %a1.first.464 to i64
  %elt.offset.493 = sub nsw i64 %t491, %t492  ; index - A'FIRST
  %a.elt.addr.494 = getelementptr inbounds [17 x i8], ptr %a.data.461, i64 %elt.offset.493  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.494, ptr %decoded_s12384, i64 17, i1 false)
  br label %L118
L139:
  br label %L118
  ; -- END IF
L118:
  br label %L91
L101:
  br label %L91
  ; -- END IF
L91:
  ; [sparrow-io-sockets.adb:146:10]
  ; ASSIGN Entry_Now :=
  %t497 = load ptr, ptr %entry_now_s12377
  %t498 = icmp eq ptr %t497, null
  br i1 %t498, label %L150, label %L151, !prof !0
L150:
  br label %L52  ; access check (null dereference)
L151:
  %t499 = getelementptr i8, ptr %t497, i64 40  ; field
  %t500 = load ptr, ptr %t499  ; .Next
  store ptr %t500, ptr %entry_now_s12377  ; assignment
  ; -- back to loop header
  br label %L84
  ; -- END LOOP (L86)
L86:
  ; [sparrow-io-sockets.adb:148:7]
  ; CALL C_Freeaddrinfo
  ; apply C_Freeaddrinfo (procedure)
  %t502 = load ptr, ptr %result_s12376
  call void @freeaddrinfo(ptr %t502)
  %ss.mark.held.503 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.503)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Resolve
  ; [sparrow-io-sockets.adb:151:4]
; ============================================================
define void @sparrow__io__sockets__resolve_s2468842835({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(17) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %host_s12387 = alloca {ptr, ptr}
  %first_s12390 = alloca [1 x [17 x i8]], align 4
  %t7 = alloca i64  ; element index
  %t16 = alloca [16 x i8]  ; array aggregate
  %count_s12391 = alloca i32
  %t30 = alloca {ptr, ptr}  ; by-ref fat ptr for unconstrained formal
  %t32 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L153, label %L152, !prof !1  ; stack extent probe
L152:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L153
L153:
  store {ptr, ptr} %p0, ptr %host_s12387
  %address_s12388 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %found_s12389 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:152:7]
  ; VAR First : ptr
  %t5 = getelementptr i8, ptr %first_s12390, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 17, i1 false)  ; defaults
  %t9 = icmp uge i64 0, 1
  br i1 %t9, label %L157, label %L154, !prof !5  ; -> loop.exit / loop.init
L154:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L155
L155:
  %t11 = load i64, ptr %t7
  %t12 = mul i64 %t11, 17
  %t13 = getelementptr i8, ptr %t5, i64 %t12
  %t15 = getelementptr i8, ptr %t13, i64 0  ; Family default
  store i8 0, ptr %t15
  call void @llvm.memset.p0.i64(ptr %t16, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t19 = icmp ne i32 1, 1
  br i1 %t19, label %L158, label %L159, !prof !0
L158:
  br label %L160
L160:
  %t20 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t20)  ; record component array default does not slide
  unreachable
L159:
  %t21 = getelementptr i8, ptr %t13, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t21, ptr %t16, i64 16, i1 false)  ; Raw default memcpy
  br label %L156
L156:
  %t24 = add nuw i64 %t11, 1
  store i64 %t24, ptr %t7
  %t25 = icmp ult i64 %t24, 1
  br i1 %t25, label %L155, label %L157
L157:
  ; [sparrow-io-sockets.adb:153:7]
  ; VAR Count : i32
  ; [sparrow-io-sockets.adb:155:7]
  ; CALL Resolve_All
  ; apply Resolve_All (procedure)
  %t26 = load {ptr, ptr}, ptr %host_s12387
  %fat.data = insertvalue {ptr, ptr} undef, ptr %first_s12390, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  store {ptr, ptr} %fat, ptr %t30
  %t33 = load i32, ptr %count_s12391
  store i32 %t33, ptr %t32  ; copy-in
  call void @sparrow__io__sockets__resolve_all_s2173208088({ptr, ptr} %t26, ptr %t30, ptr %t32)
  %t34 = load i32, ptr %t32  ; copy-out
  %t37 = icmp sge i32 %t34, 0
  %t38 = icmp sle i32 %t34, 2147483647
  %t39 = and i1 %t37, %t38
  br i1 %t39, label %L162, label %L161, !prof !1
L161:
  br label %L160  ; bound check
L162:
  store i32 %t34, ptr %count_s12391  ; OUT param copy-back
  ; [sparrow-io-sockets.adb:156:7]
  ; ASSIGN Address :=
  ; apply First (symbol)
  %t42 = add i32 0, 1
  %t43 = zext i32 %t42 to i64
  %elt.offset = sub nsw i64 %t43, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds [17 x i8], ptr %first_s12390, i64 %elt.offset  ; &A (I) (composite component)
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12388, ptr %a.elt.addr, i64 17, i1 false)
  ; [sparrow-io-sockets.adb:157:7]
  ; ASSIGN Found :=
  %t47 = load i32, ptr %count_s12391
  %t48 = add i32 0, 1
  %t49 = icmp eq i32 %t47, %t48
  %t50 = zext i1 %t49 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t50, ptr %found_s12389  ; assignment
  ret void
}


; ============================================================
; FUNCTION Shares_Ports
  ; [sparrow-io-sockets.adb:160:4]
; ============================================================
define i8 @sparrow__io__sockets__shares_ports_s2215151940() inlinehint nounwind uwtable {
entry:
  ; [sparrow-io-sockets.adb:160:45]
  ; RETURN from Shares_Ports
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 1
}


; ============================================================
; PROCEDURE Open_Listener
  ; [sparrow-io-sockets.adb:166:4]
; ============================================================
define void @sparrow__io__sockets__open_listener_s3061630723(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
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
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec1(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 1 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec1(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec2(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 2 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec2(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec3(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 3 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec3(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec4(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 4 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec4(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec5(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 5 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec5(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec6(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 6 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec6(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec7(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 7 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec7(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723.rec8(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; recursion copy 8 of 8: Open_Listener
define internal void @sparrow__io__sockets__open_listener_s3061630723.rec8(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i8 %p4, i32 %p5) alwaysinline {
entry:
  %port_s12393 = alloca i32
  %share_port_s12396 = alloca i8
  %backlog_s12397 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %socket_s12398 = alloca i32
  %where_s12399 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t35 = alloca i64  ; copy-in/copy-out temp
  %off_s12400 = alloca i32
  %t114 = alloca i40, align 8  ; the result came back as a value
  %address_s12392 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12393
  %listener_s12394 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12395 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i8 %p4, ptr %share_port_s12396
  store i32 %p5, ptr %backlog_s12397
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:174:7]
  ; CONST Socket : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12392)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %socket_s12398
  ; [sparrow-io-sockets.adb:175:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12393, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12392, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12399, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:177:7]
  ; ASSIGN Listener :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:178:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %socket_s12398
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-io-sockets.adb:179:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:180:10]
  ; IF statement
  ; -- evaluate condition
  %t30 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L171, label %L172  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L171:
  ; [sparrow-io-sockets.adb:181:13]
  ; CALL Open_Listener
  ; apply Open_Listener (procedure)
  %t33 = load i32, ptr %port_s12393, !range !8
  %t36 = load i64, ptr %listener_s12394
  store i64 %t36, ptr %t35  ; copy-in
  %t38 = load i8, ptr %share_port_s12396, !range !7
  %t39 = load i32, ptr %backlog_s12397, !range !10
  call void @sparrow__io__sockets__open_listener_s3061630723(ptr @sparrow__io__sockets__any_ipv4, i32 %t33, ptr %t35, ptr %failure_s12395, i8 %t38, i32 %t39)
  %t40 = load i64, ptr %t35  ; copy-out
  %t43 = sext i32 -1 to i64
  %t44 = icmp sge i64 %t40, %t43
  %t45 = icmp sle i64 %t40, 9223372036854775807
  %t46 = and i1 %t44, %t45
  br i1 %t46, label %L174, label %L173, !prof !1
L173:
  br label %L175
L175:
  %t47 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t47)  ; bound check
  unreachable
L174:
  store i64 %t40, ptr %listener_s12394  ; OUT param copy-back
  br label %L170
L172:
  br label %L170
  ; -- END IF
L170:
  ; [sparrow-io-sockets.adb:183:10]
  ; RETURN from Open_Listener
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L169:
  br label %L167
  ; -- END IF
L167:
  ; [sparrow-io-sockets.adb:186:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t49 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t49, i32 1, i32 2)
  ; [sparrow-io-sockets.adb:187:7]
  ; IF statement
  ; -- evaluate condition
  %t52 = load i8, ptr %share_port_s12396, !range !7
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_check179
Landthen_check179:
  br i1 %t53, label %Landthen_right177, label %Landthen_done178
Landthen_right177:
  %t55 = icmp ne i8 1, 0
  br label %Landthen_merge180
Landthen_merge180:
  br label %Landthen_done178
Landthen_done178:
  %t56 = phi i1 [ false, %Landthen_check179 ], [ %t55, %Landthen_merge180 ]
  %t57 = zext i1 %t56 to i8
  %t58 = icmp ne i8 %t57, 0
  br i1 %t58, label %L181, label %L182  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L181:
  ; [sparrow-io-sockets.adb:188:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t59 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t59, i32 1, i32 15)
  br label %L176
L182:
  br label %L176
  ; -- END IF
L176:
  ; [sparrow-io-sockets.adb:190:7]
  ; IF statement
  ; -- evaluate condition
  %t64 = call i8 @sparrow__io__sockets___3d_s3277271702(ptr %address_s12392, ptr @sparrow__io__sockets__any_ipv6)
  %t65 = icmp ne i8 %t64, 0
  br i1 %t65, label %L184, label %L185  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L184:
  ; [sparrow-io-sockets.adb:191:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:192:13]
  ; VAR Off : i32
  %t66 = add i32 0, 0
  ; bound check omitted: the operands confine the value to int
  store i32 %t66, ptr %off_s12400
  ; [sparrow-io-sockets.adb:194:13]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t67 = load i32, ptr %socket_s12398
  %t70 = ptrtoint ptr %off_s12400 to i64  ; 'ADDRESS
  ; apply unsigned (type conversion)
  %t71 = add i32 0, 4
  ; bound check omitted: the operands confine the value to unsigned
  %t72 = call i32 @setsockopt(i32 %t67, i32 41, i32 26, i64 %t70, i32 %t71)
  %t73 = add i32 0, 0
  %t74 = icmp ne i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L187, label %L188  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L187:
  br label %L186
L188:
  br label %L186
  ; -- END IF
L186:
  br label %L183
L185:
  br label %L183
  ; -- END IF
L183:
  ; [sparrow-io-sockets.adb:200:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Prepare_Descriptor (function)
  %t77 = load i32, ptr %socket_s12398
  %t79 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t77, i8 1)
  %t81 = icmp ne i8 %t79, 0
  %t82 = xor i1 %t81, 1
  %t80 = zext i1 %t82 to i8
  %t83 = icmp ne i8 %t80, 0
  br label %Lorelse_check192
Lorelse_check192:
  br i1 %t83, label %Lorelse_done191, label %Lorelse_right190
Lorelse_right190:
  ; apply C_Bind (function)
  %t84 = load i32, ptr %socket_s12398
  %t87 = getelementptr i8, ptr %where_s12399, i64 0  ; field
  %t85 = ptrtoint ptr %t87 to i64  ; 'ADDRESS (component)
  %t89 = getelementptr i8, ptr %where_s12399, i64 128  ; field
  %t90 = load i32, ptr %t89  ; .Length
  %t91 = call i32 @bind(i32 %t84, i64 %t85, i32 %t90)
  %t92 = add i32 0, 0
  %t93 = icmp ne i32 %t91, %t92
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br label %Lorelse_merge193
Lorelse_merge193:
  br label %Lorelse_done191
Lorelse_done191:
  %t96 = phi i1 [ true, %Lorelse_check192 ], [ %t95, %Lorelse_merge193 ]
  %t97 = zext i1 %t96 to i8
  %t98 = icmp ne i8 %t97, 0
  br label %Lorelse_check196
Lorelse_check196:
  br i1 %t98, label %Lorelse_done195, label %Lorelse_right194
Lorelse_right194:
  ; apply C_Listen (function)
  %t99 = load i32, ptr %socket_s12398
  ; apply int (type conversion)
  %t101 = load i32, ptr %backlog_s12397, !range !10
  %t102 = add i32 0, 65535
  %t103 = icmp slt i32 %t101, %t102
  %t100 = select i1 %t103, i32 %t101, i32 %t102  ; 'MIN
  %t104 = call i32 @listen(i32 %t99, i32 %t100)
  %t105 = add i32 0, 0
  %t106 = icmp ne i32 %t104, %t105
  %t107 = zext i1 %t106 to i8
  %t108 = icmp ne i8 %t107, 0
  br label %Lorelse_merge197
Lorelse_merge197:
  br label %Lorelse_done195
Lorelse_done195:
  %t109 = phi i1 [ true, %Lorelse_check196 ], [ %t108, %Lorelse_merge197 ]
  %t110 = zext i1 %t109 to i8
  %t111 = icmp ne i8 %t110, 0
  br i1 %t111, label %L198, label %L199  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L198:
  ; [sparrow-io-sockets.adb:204:10]
  ; ASSIGN Failure :=
  %t113 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t113, ptr %t114, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr %t114, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:205:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t116 = load i32, ptr %socket_s12398
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t116)
  ; [sparrow-io-sockets.adb:206:10]
  ; RETURN from Open_Listener
  %ss.mark.held.117 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.117)  ; leaving every secondary stack master
  ret void
L199:
  br label %L189
  ; -- END IF
L189:
  ; [sparrow-io-sockets.adb:209:7]
  ; ASSIGN Listener :=
  ; apply Descriptor (type conversion)
  %t118 = load i32, ptr %socket_s12398
  %t121 = sext i32 %t118 to i64
  %t122 = sext i32 -1 to i64
  %t123 = icmp sge i64 %t121, %t122
  %t124 = icmp sle i64 %t121, 9223372036854775807
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L201, label %L200, !prof !1
L200:
  br label %L175  ; bound check
L201:
  %t126 = sext i32 %t118 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t126, ptr %listener_s12394  ; assignment
  ; [sparrow-io-sockets.adb:210:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12395, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.131 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.131)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Accept_Client
  ; [sparrow-io-sockets.adb:217:4]
; ============================================================
define void @sparrow__io__sockets__accept_client_s3563655129(i64 %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(17) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3) {
entry:
  %listener_s12401 = alloca i64
  %where_s12405 = alloca [132 x i8], align 8  ; record type
  %t7 = alloca [128 x i8]  ; array aggregate
  %accepted_s12406 = alloca i32
  %t55 = alloca i40, align 8  ; the result came back as a value
  %t66 = alloca i40, align 8  ; the result came back as a value
  %port_s12407 = alloca i16
  %known_s12408 = alloca i8, align 4
  %decoded_s12409 = alloca [17 x i8], align 8  ; record type
  %t89 = alloca [16 x i8]  ; array aggregate
  %t101 = alloca i16  ; copy-in/copy-out temp
  %t104 = alloca i8  ; copy-in/copy-out temp
  %t119 = alloca i136, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L203, label %L202, !prof !1  ; stack extent probe
L202:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L203
L203:
  store i64 %p0, ptr %listener_s12401
  %socket_s12402 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %peer_s12403 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12404 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:220:7]
  ; VAR Where : ptr
  %t5 = getelementptr i8, ptr %where_s12405, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 132, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %where_s12405, i64 0
  call void @llvm.memset.p0.i64(ptr %t7, i8 0, i64 128, i1 false)  ; aggregate components 0 .. 127
  %t10 = icmp ne i32 1, 1
  br i1 %t10, label %L204, label %L205, !prof !0
L204:
  br label %L206
L206:
  %t11 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t11)  ; record component array default does not slide
  unreachable
L205:
  %t12 = getelementptr i8, ptr %t6, i64 0  ; Bytes default
  call void @llvm.memcpy.p0.p0.i64(ptr %t12, ptr %t7, i64 128, i1 false)  ; Bytes default memcpy
  %t13 = add i64 0, 128  ; 'LENGTH (1)
  %t16 = zext i32 0 to i64
  %t17 = zext i32 4294967295 to i64
  %t18 = icmp uge i64 %t13, %t16
  %t19 = icmp sge i64 %t13, 0
  %t20 = and i1 %t19, %t18
  %t21 = icmp ule i64 %t13, %t17
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L208, label %L207, !prof !1
L207:
  br label %L206  ; bound check
L208:
  %t23 = getelementptr i8, ptr %t6, i64 128  ; Length default
  %t24 = trunc i64 %t13 to i32
  store i32 %t24, ptr %t23
  ; [sparrow-io-sockets.adb:221:7]
  ; CONST Accepted : i32
  ; apply C_Accept (function)
  ; apply int (type conversion)
  %t27 = load i64, ptr %listener_s12401, !range !11
  %t30 = sext i32 -2147483648 to i64
  %t31 = sext i32 2147483647 to i64
  %t32 = icmp sge i64 %t27, %t30
  %t33 = icmp sle i64 %t27, %t31
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L210, label %L209, !prof !1
L209:
  br label %L206  ; bound check
L210:
  %t35 = trunc i64 %t27 to i32
  %t38 = getelementptr i8, ptr %where_s12405, i64 0  ; field
  %t36 = ptrtoint ptr %t38 to i64  ; 'ADDRESS (component)
  %t41 = getelementptr i8, ptr %where_s12405, i64 128  ; field
  %t39 = ptrtoint ptr %t41 to i64  ; 'ADDRESS (component)
  %t42 = call i32 @accept(i32 %t35, i64 %t36, i64 %t39)
  ; bound check omitted: the operands confine the value to int
  store i32 %t42, ptr %accepted_s12406
  ; [sparrow-io-sockets.adb:223:7]
  ; ASSIGN Socket :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %socket_s12402  ; assignment
  ; [sparrow-io-sockets.adb:224:7]
  ; ASSIGN Peer :=
  call void @llvm.memmove.p0.p0.i64(ptr %peer_s12403, ptr @sparrow__io__sockets__any_ipv4, i64 17, i1 false)
  ; [sparrow-io-sockets.adb:225:7]
  ; IF statement
  ; -- evaluate condition
  %t48 = load i32, ptr %accepted_s12406
  %t49 = add i32 0, 0
  %t50 = icmp slt i32 %t48, %t49
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br i1 %t52, label %L212, label %L213  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L212:
  ; [sparrow-io-sockets.adb:226:10]
  ; ASSIGN Failure :=
  %t54 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t54, ptr %t55, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12404, ptr %t55, i64 5, i1 false)
  br label %L211

  ; -- ELSIF #1
  ; [sparrow-io-sockets.adb:227:7]
L213:
  ; apply Prepare_Descriptor (function)
  %t57 = load i32, ptr %accepted_s12406
  %t59 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t57, i8 1)
  %t61 = icmp ne i8 %t59, 0
  %t62 = xor i1 %t61, 1
  %t60 = zext i1 %t62 to i8
  %t63 = icmp ne i8 %t60, 0
  br i1 %t63, label %L214, label %L215  ; ELSIF cond
L214:
  ; [sparrow-io-sockets.adb:228:10]
  ; ASSIGN Failure :=
  %t65 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t65, ptr %t66, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12404, ptr %t66, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:229:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t68 = load i32, ptr %accepted_s12406
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t68)
  br label %L211
L215:
  ; -- ELSE branch
  ; [sparrow-io-sockets.adb:231:10]
  ; CALL Enable
  ; apply Enable (procedure)
  %t69 = load i32, ptr %accepted_s12406
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t69, i32 6, i32 1)
  ; [sparrow-io-sockets.adb:232:10]
  ; ASSIGN Socket :=
  ; apply Descriptor (type conversion)
  %t72 = load i32, ptr %accepted_s12406
  %t75 = sext i32 %t72 to i64
  %t76 = sext i32 -1 to i64
  %t77 = icmp sge i64 %t75, %t76
  %t78 = icmp sle i64 %t75, 9223372036854775807
  %t79 = and i1 %t77, %t78
  br i1 %t79, label %L217, label %L216, !prof !1
L216:
  br label %L206  ; bound check
L217:
  %t80 = sext i32 %t72 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t80, ptr %socket_s12402  ; assignment
  ; [sparrow-io-sockets.adb:233:10]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12404, ptr @sparrow__io__no_error, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:234:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-sockets.adb:235:13]
  ; VAR Port : i16
  ; [sparrow-io-sockets.adb:236:13]
  ; VAR Known : i8
  ; [sparrow-io-sockets.adb:237:13]
  ; VAR Decoded : ptr
  %t85 = getelementptr i8, ptr %decoded_s12409, i64 0
  call void @llvm.memset.p0.i64(ptr %t85, i8 0, i64 17, i1 false)  ; cleared
  %t86 = getelementptr i8, ptr %decoded_s12409, i64 0
  %t88 = getelementptr i8, ptr %t86, i64 0  ; Family default
  store i8 0, ptr %t88
  call void @llvm.memset.p0.i64(ptr %t89, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t92 = icmp ne i32 1, 1
  br i1 %t92, label %L218, label %L219, !prof !0
L218:
  br label %L206  ; record component array default does not slide
L219:
  %t93 = getelementptr i8, ptr %t86, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t93, ptr %t89, i64 16, i1 false)  ; Raw default memcpy
  ; [sparrow-io-sockets.adb:239:13]
  ; CALL Decode
  ; apply Decode (procedure)
  %t97 = getelementptr i8, ptr %where_s12405, i64 0  ; field
  %t102 = load i16, ptr %port_s12407
  store i16 %t102, ptr %t101  ; copy-in
  %t105 = load i8, ptr %known_s12408
  store i8 %t105, ptr %t104  ; copy-in
  call void @sparrow__io__socket_storage__decode_s3245410504(ptr %t97, ptr @sparrow__io__platform__storage_layout, ptr %decoded_s12409, ptr %t101, ptr %t104)
  %t106 = load i16, ptr %t101  ; copy-out
  store i16 %t106, ptr %port_s12407  ; OUT param copy-back
  %t107 = load i8, ptr %t104  ; copy-out
  %t110 = sext i8 %t107 to i32
  %t111 = icmp sge i32 %t110, 0
  %t112 = icmp sle i32 %t110, 1
  %t113 = and i1 %t111, %t112
  br i1 %t113, label %L221, label %L220, !prof !1
L220:
  br label %L206  ; bound check
L221:
  store i8 %t107, ptr %known_s12408  ; OUT param copy-back
  ; [sparrow-io-sockets.adb:240:13]
  ; ASSIGN Peer :=
  ; [sparrow-io-sockets.adb:240:22]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t115 = load i8, ptr %known_s12408
  %t116 = icmp ne i8 %t115, 0
  br i1 %t116, label %L223, label %L224  ; IF expression condition
L223:
  ; apply Unmapped (function)
  %t118 = call i136 @sparrow__io__addresses__unmapped_s3718223637(ptr %decoded_s12409)
  store i136 %t118, ptr %t119, align 8
  br label %L225
L225:
  br label %L222
L224:
  br label %L226
L226:
  br label %L222
L222:
  %t121 = phi ptr [ %t119, %L225 ], [ @sparrow__io__sockets__any_ipv4, %L226 ]
  call void @llvm.memmove.p0.p0.i64(ptr %peer_s12403, ptr %t121, i64 17, i1 false)
  br label %L211
  ; -- END IF
L211:
  ret void
}


; ============================================================
; PROCEDURE Accept_Client
  ; [sparrow-io-sockets.adb:245:4]
; ============================================================
define void @sparrow__io__sockets__accept_client_s2627131892(i64 %p0, ptr nonnull noalias nocapture dereferenceable(8) %p1, ptr nonnull noalias nocapture dereferenceable(5) %p2) {
entry:
  %listener_s12410 = alloca i64
  %peer_s12413 = alloca [17 x i8], align 8  ; record type
  %t9 = alloca [16 x i8]  ; array aggregate
  %t19 = alloca i64  ; copy-in/copy-out temp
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
  store i64 %p0, ptr %listener_s12410
  %socket_s12411 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %failure_s12412 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:246:7]
  ; VAR Peer : ptr
  %t5 = getelementptr i8, ptr %peer_s12413, i64 0
  call void @llvm.memset.p0.i64(ptr %t5, i8 0, i64 17, i1 false)  ; cleared
  %t6 = getelementptr i8, ptr %peer_s12413, i64 0
  %t8 = getelementptr i8, ptr %t6, i64 0  ; Family default
  store i8 0, ptr %t8
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t12 = icmp ne i32 1, 1
  br i1 %t12, label %L229, label %L230, !prof !0
L229:
  br label %L231
L231:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; record component array default does not slide
  unreachable
L230:
  %t14 = getelementptr i8, ptr %t6, i64 1  ; Raw default
  call void @llvm.memcpy.p0.p0.i64(ptr %t14, ptr %t9, i64 16, i1 false)  ; Raw default memcpy
  ; [sparrow-io-sockets.adb:248:7]
  ; CALL Accept_Client
  ; apply Accept_Client (procedure)
  %t17 = load i64, ptr %listener_s12410, !range !11
  %t20 = load i64, ptr %socket_s12411
  store i64 %t20, ptr %t19  ; copy-in
  call void @sparrow__io__sockets__accept_client_s3563655129(i64 %t17, ptr %t19, ptr %peer_s12413, ptr %failure_s12412)
  %t23 = load i64, ptr %t19  ; copy-out
  %t26 = sext i32 -1 to i64
  %t27 = icmp sge i64 %t23, %t26
  %t28 = icmp sle i64 %t23, 9223372036854775807
  %t29 = and i1 %t27, %t28
  br i1 %t29, label %L233, label %L232, !prof !1
L232:
  br label %L231  ; bound check
L233:
  store i64 %t23, ptr %socket_s12411  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Bound_Waits
  ; [sparrow-io-sockets.adb:262:4]
; ============================================================
define void @sparrow__io__sockets__bound_waits_s3343153795(i32 %p0, i64 %p1) {
entry:
  %socket_s12416 = alloca i32
  %timeout_s12417 = alloca i64
  %bound_s12418 = alloca [16 x i8], align 8  ; record type
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L235, label %L234, !prof !1  ; stack extent probe
L234:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L235
L235:
  store i32 %p0, ptr %socket_s12416
  store i64 %p1, ptr %timeout_s12417
  ; [sparrow-io-sockets.adb:263:7]
  ; VAR Bound : ptr
  %t6 = getelementptr i8, ptr %bound_s12418, i64 0  ; field
  ; apply Long (type conversion)
  %t7 = load i64, ptr %timeout_s12417
  %t8 = add i32 0, 1000
  %t10 = sext i32 %t8 to i64
  %t9 = sdiv i64 %t7, %t10
  ; bound check omitted: the operands confine the value to Long
  store i64 %t9, ptr %t6
  %t11 = getelementptr i8, ptr %bound_s12418, i64 8  ; field
  ; apply Long (type conversion)
  %t12 = load i64, ptr %timeout_s12417
  %t13 = add i32 0, 1000
  %t15 = sext i32 %t13 to i64
  %t16 = ashr i64 %t12, 63  ; all ones when the dividend is negative
  %t17 = xor i64 %t12, %t16  ; reflect a negative dividend
  %t18 = and i64 %t17, 9223372036854775807  ; the reflection is never negative
  %t19 = udiv i64 %t18, 1000
  %t20 = xor i64 %t19, %t16  ; floor quotient
  %t21 = mul i64 %t20, 1000
  %t14 = sub i64 %t12, %t21
  ; bound check omitted: the operands confine the value to Long
  %t22 = add i32 0, 1000
  %t24 = sext i32 %t22 to i64
  %t25 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t14, i64 %t24)
  %t26 = extractvalue {i64, i1} %t25, 0
  %t27 = extractvalue {i64, i1} %t25, 1
  br i1 %t27, label %L236, label %L237, !prof !0
L236:
  br label %L238
L238:
  %t28 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t28)  ; arithmetic overflow
  unreachable
L237:
  store i64 %t26, ptr %t11
  ; [sparrow-io-sockets.adb:265:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Setsockopt (function)
  %t29 = load i32, ptr %socket_s12416
  %t32 = ptrtoint ptr %bound_s12418 to i64  ; 'ADDRESS
  %t33 = add i32 0, 128  ; 'SIZE in bits
  %t34 = add i32 0, 8
  %t35 = sdiv i32 %t33, %t34
  %t38 = icmp uge i32 %t35, 0
  %t39 = icmp sge i32 %t35, 0
  %t40 = and i1 %t39, %t38
  %t41 = icmp ule i32 %t35, 4294967295
  %t42 = and i1 %t40, %t41
  br i1 %t42, label %L241, label %L240, !prof !1
L240:
  br label %L238  ; bound check
L241:
  %t43 = call i32 @setsockopt(i32 %t29, i32 1, i32 20, i64 %t32, i32 %t35)
  %t44 = add i32 0, 0
  %t45 = icmp ne i32 %t43, %t44
  %t46 = zext i1 %t45 to i8
  %t47 = icmp ne i8 %t46, 0
  br label %Lorelse_check244
Lorelse_check244:
  br i1 %t47, label %Lorelse_done243, label %Lorelse_right242
Lorelse_right242:
  ; apply C_Setsockopt (function)
  %t48 = load i32, ptr %socket_s12416
  %t51 = ptrtoint ptr %bound_s12418 to i64  ; 'ADDRESS
  %t52 = add i32 0, 128  ; 'SIZE in bits
  %t53 = add i32 0, 8
  %t54 = sdiv i32 %t52, %t53
  %t57 = icmp uge i32 %t54, 0
  %t58 = icmp sge i32 %t54, 0
  %t59 = and i1 %t58, %t57
  %t60 = icmp ule i32 %t54, 4294967295
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L246, label %L245, !prof !1
L245:
  br label %L238  ; bound check
L246:
  %t62 = call i32 @setsockopt(i32 %t48, i32 1, i32 21, i64 %t51, i32 %t54)
  %t63 = add i32 0, 0
  %t64 = icmp ne i32 %t62, %t63
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br label %Lorelse_merge247
Lorelse_merge247:
  br label %Lorelse_done243
Lorelse_done243:
  %t67 = phi i1 [ true, %Lorelse_check244 ], [ %t66, %Lorelse_merge247 ]
  %t68 = zext i1 %t67 to i8
  %t69 = icmp ne i8 %t68, 0
  br i1 %t69, label %L248, label %L249  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L248:
  br label %L239
L249:
  br label %L239
  ; -- END IF
L239:
  ret void
}


; ============================================================
; PROCEDURE Set_Timeout
  ; [sparrow-io-sockets.adb:272:4]
; ============================================================
define void @sparrow__io__sockets__set_timeout_s3704239990(i64 %p0, i64 %p1) {
entry:
  %socket_s12419 = alloca i64
  %timeout_s12420 = alloca i64
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L251, label %L250, !prof !1  ; stack extent probe
L250:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L251
L251:
  store i64 %p0, ptr %socket_s12419
  store i64 %p1, ptr %timeout_s12420
  ; [sparrow-io-sockets.adb:273:7]
  ; CALL Bound_Waits
  ; apply Bound_Waits (procedure)
  ; apply int (type conversion)
  %t5 = load i64, ptr %socket_s12419, !range !11
  %t8 = sext i32 -2147483648 to i64
  %t9 = sext i32 2147483647 to i64
  %t10 = icmp sge i64 %t5, %t8
  %t11 = icmp sle i64 %t5, %t9
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L253, label %L252, !prof !1
L252:
  br label %L254
L254:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L253:
  %t14 = trunc i64 %t5 to i32
  %t15 = load i64, ptr %timeout_s12420
  call void @sparrow__io__sockets__bound_waits_s3343153795(i32 %t14, i64 %t15)
  ret void
}


; ============================================================
; PROCEDURE Connect
  ; [sparrow-io-sockets.adb:276:4]
; ============================================================
define void @sparrow__io__sockets__connect_s2480532474(ptr nonnull readonly dereferenceable(17) %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(8) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3, i64 %p4) {
entry:
  %port_s12422 = alloca i32
  %timeout_s12425 = alloca i64
  %ss.mark = alloca { ptr, i64, i64 }
  %opened_s12426 = alloca i32
  %where_s12427 = alloca [132 x i8], align 8  ; record type
  %t26 = alloca i40, align 8  ; the result came back as a value
  %t38 = alloca i40, align 8  ; the result came back as a value
  %t64 = alloca i40, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L256, label %L255, !prof !1  ; stack extent probe
L255:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L256
L256:
  %address_s12421 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store i32 %p1, ptr %port_s12422
  %socket_s12423 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12424 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  store i64 %p4, ptr %timeout_s12425
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-sockets.adb:283:7]
  ; CONST Opened : i32
  ; apply C_Socket (function)
  ; apply Family_Code (function)
  %t8 = call i32 @sparrow__io__sockets__family_code_s2166155363(ptr %address_s12421)
  %t10 = add i32 0, 0
  %t11 = call i32 @socket(i32 %t8, i32 1, i32 %t10)
  ; bound check omitted: the operands confine the value to int
  store i32 %t11, ptr %opened_s12426
  ; [sparrow-io-sockets.adb:284:7]
  ; VAR Where : ptr
  ; apply To_Raw (function)
  %t14 = load i32, ptr %port_s12422, !range !8
  %t15 = call ptr @sparrow__io__sockets__to_raw_s2420116048(ptr %address_s12421, i32 %t14)
  call void @llvm.memmove.p0.p0.i64(ptr %where_s12427, ptr %t15, i64 132, i1 false)
  ; [sparrow-io-sockets.adb:286:7]
  ; ASSIGN Socket :=
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 -1, ptr %socket_s12423  ; assignment
  ; [sparrow-io-sockets.adb:287:7]
  ; IF statement
  ; -- evaluate condition
  %t19 = load i32, ptr %opened_s12426
  %t20 = add i32 0, 0
  %t21 = icmp slt i32 %t19, %t20
  %t22 = zext i1 %t21 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L258, label %L259  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L258:
  ; [sparrow-io-sockets.adb:288:10]
  ; ASSIGN Failure :=
  %t25 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t25, ptr %t26, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12424, ptr %t26, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:289:10]
  ; RETURN from Connect
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void

  ; -- ELSIF #1
  ; [sparrow-io-sockets.adb:290:7]
L259:
  ; apply Prepare_Descriptor (function)
  %t29 = load i32, ptr %opened_s12426
  %t31 = call i8 @sparrow__io__posix__prepare_descriptor_s2555579350(i32 %t29, i8 0)
  %t33 = icmp ne i8 %t31, 0
  %t34 = xor i1 %t33, 1
  %t32 = zext i1 %t34 to i8
  %t35 = icmp ne i8 %t32, 0
  br i1 %t35, label %L260, label %L261  ; ELSIF cond
L260:
  ; [sparrow-io-sockets.adb:291:10]
  ; ASSIGN Failure :=
  %t37 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t37, ptr %t38, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12424, ptr %t38, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:292:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t40 = load i32, ptr %opened_s12426
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t40)
  ; [sparrow-io-sockets.adb:293:10]
  ; RETURN from Connect
  %ss.mark.held.41 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.41)  ; leaving every secondary stack master
  ret void
L261:
  br label %L257
  ; -- END IF
L257:
  ; [sparrow-io-sockets.adb:296:7]
  ; IF statement
  ; -- evaluate condition
  %t42 = load i64, ptr %timeout_s12425
  %t43 = add i32 0, 0
  %t45 = sext i32 %t43 to i64
  %t44 = icmp sgt i64 %t42, %t45
  %t46 = zext i1 %t44 to i8
  %t47 = icmp ne i8 %t46, 0
  br i1 %t47, label %L263, label %L264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L263:
  ; [sparrow-io-sockets.adb:297:10]
  ; CALL Bound_Waits
  ; apply Bound_Waits (procedure)
  %t48 = load i32, ptr %opened_s12426
  %t49 = load i64, ptr %timeout_s12425
  call void @sparrow__io__sockets__bound_waits_s3343153795(i32 %t48, i64 %t49)
  br label %L262
L264:
  br label %L262
  ; -- END IF
L262:
  ; [sparrow-io-sockets.adb:300:7]
  ; IF statement
  ; -- evaluate condition
  ; apply C_Connect (function)
  %t50 = load i32, ptr %opened_s12426
  %t53 = getelementptr i8, ptr %where_s12427, i64 0  ; field
  %t51 = ptrtoint ptr %t53 to i64  ; 'ADDRESS (component)
  %t55 = getelementptr i8, ptr %where_s12427, i64 128  ; field
  %t56 = load i32, ptr %t55  ; .Length
  %t57 = call i32 @connect(i32 %t50, i64 %t51, i32 %t56)
  %t58 = add i32 0, 0
  %t59 = icmp ne i32 %t57, %t58
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L266, label %L267  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L266:
  ; [sparrow-io-sockets.adb:301:10]
  ; ASSIGN Failure :=
  %t63 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t63, ptr %t64, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12424, ptr %t64, i64 5, i1 false)
  ; [sparrow-io-sockets.adb:302:10]
  ; CALL Close_Quietly
  ; apply Close_Quietly (procedure)
  %t66 = load i32, ptr %opened_s12426
  call void @sparrow__io__sockets__close_quietly_s3720965720(i32 %t66)
  ; [sparrow-io-sockets.adb:303:10]
  ; RETURN from Connect
  %ss.mark.held.67 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.67)  ; leaving every secondary stack master
  ret void
L267:
  br label %L265
  ; -- END IF
L265:
  ; [sparrow-io-sockets.adb:306:7]
  ; CALL Enable
  ; apply Enable (procedure)
  %t68 = load i32, ptr %opened_s12426
  call void @sparrow__io__sockets__enable_s2290119646(i32 %t68, i32 6, i32 1)
  ; [sparrow-io-sockets.adb:307:7]
  ; ASSIGN Socket :=
  ; apply Descriptor (type conversion)
  %t71 = load i32, ptr %opened_s12426
  %t74 = sext i32 %t71 to i64
  %t75 = sext i32 -1 to i64
  %t76 = icmp sge i64 %t74, %t75
  %t77 = icmp sle i64 %t74, 9223372036854775807
  %t78 = and i1 %t76, %t77
  br i1 %t78, label %L269, label %L268, !prof !1
L268:
  br label %L270
L270:
  %t79 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t79)  ; bound check
  unreachable
L269:
  %t80 = sext i32 %t71 to i64
  ; bound check omitted: the operands confine the value to Descriptor
  store i64 %t80, ptr %socket_s12423  ; assignment
  ; [sparrow-io-sockets.adb:308:7]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12424, ptr @sparrow__io__no_error, i64 5, i1 false)
  %ss.mark.held.85 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.85)  ; secondary stack master left
  ret void
}


; ============================================================
; PROCEDURE Report
  ; [sparrow-io-sockets.adb:312:4]
; ============================================================
define void @sparrow__io__sockets__report_s2425994503(i64 %p0, i32 %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3) {
entry:
  %got_s12429 = alloca i64
  %limit_s12430 = alloca i32
  %t27 = alloca i40, align 8  ; the result came back as a value
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L272, label %L271, !prof !1  ; stack extent probe
L271:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L272
L272:
  store i64 %p0, ptr %got_s12429
  store i32 %p1, ptr %limit_s12430
  %count_s12431 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12432 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:313:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i64, ptr %got_s12429
  %t6 = add i32 0, 0
  %t8 = sext i32 %t6 to i64
  %t7 = icmp slt i64 %t5, %t8
  %t9 = zext i1 %t7 to i8
  %t10 = icmp ne i8 %t9, 0
  br label %Lorelse_check276
Lorelse_check276:
  br i1 %t10, label %Lorelse_done275, label %Lorelse_right274
Lorelse_right274:
  %t11 = load i64, ptr %got_s12429
  ; apply Long (type conversion)
  %t12 = load i32, ptr %limit_s12430, !range !9
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  %t14 = icmp sgt i64 %t11, %t13
  %t15 = zext i1 %t14 to i8
  %t16 = icmp ne i8 %t15, 0
  br label %Lorelse_merge277
Lorelse_merge277:
  br label %Lorelse_done275
Lorelse_done275:
  %t17 = phi i1 [ true, %Lorelse_check276 ], [ %t16, %Lorelse_merge277 ]
  %t18 = zext i1 %t17 to i8
  %t19 = icmp ne i8 %t18, 0
  br i1 %t19, label %L278, label %L279  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L278:
  ; [sparrow-io-sockets.adb:314:10]
  ; ASSIGN Count :=
  %t20 = add i32 0, 1
  %t23 = sub nsw i32 0, %t20  ; wrapping here is erroneous or impossible
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t23, ptr %count_s12431  ; assignment
  ; [sparrow-io-sockets.adb:315:10]
  ; ASSIGN Failure :=
  %t26 = call i40 @sparrow__io__sockets__failed_s3628972314()
  store i40 %t26, ptr %t27, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12432, ptr %t27, i64 5, i1 false)
  br label %L273
L279:
  ; -- ELSE branch
  ; [sparrow-io-sockets.adb:317:10]
  ; ASSIGN Count :=
  ; apply INTEGER (type conversion)
  %t29 = load i64, ptr %got_s12429
  %t32 = sext i32 -2147483648 to i64
  %t33 = sext i32 2147483647 to i64
  %t34 = icmp sge i64 %t29, %t32
  %t35 = icmp sle i64 %t29, %t33
  %t36 = and i1 %t34, %t35
  br i1 %t36, label %L281, label %L280, !prof !1
L280:
  br label %L282
L282:
  %t37 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t37)  ; bound check
  unreachable
L281:
  %t38 = trunc i64 %t29 to i32
  ; bound check omitted: the operands confine the value to INTEGER
  store i32 %t38, ptr %count_s12431  ; assignment
  ; [sparrow-io-sockets.adb:318:10]
  ; ASSIGN Failure :=
  call void @llvm.memmove.p0.p0.i64(ptr %failure_s12432, ptr @sparrow__io__no_error, i64 5, i1 false)
  br label %L273
  ; -- END IF
L273:
  ret void
}


; ============================================================
; PROCEDURE Receive
  ; [sparrow-io-sockets.adb:322:4]
; ============================================================
define void @sparrow__io__sockets__receive_s3252951851(i64 %p0, ptr nonnull noalias %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3) {
entry:
  %socket_s12433 = alloca i64
  %t84 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L284, label %L283, !prof !1  ; stack extent probe
L283:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L284
L284:
  store i64 %p0, ptr %socket_s12433
  %into_s12434 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %count_s12435 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12436 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:323:7]
  ; CALL Report
  ; apply Report (procedure)
  ; apply C_Read (function)
  ; apply int (type conversion)
  %t5 = load i64, ptr %socket_s12433, !range !11
  %t8 = sext i32 -2147483648 to i64
  %t9 = sext i32 2147483647 to i64
  %t10 = icmp sge i64 %t5, %t8
  %t11 = icmp sle i64 %t5, %t9
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L286, label %L285, !prof !1
L285:
  br label %L287
L287:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L286:
  %t14 = trunc i64 %t5 to i32
  %t16 = load {ptr, ptr}, ptr %into_s12434
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = load {ptr, ptr}, ptr %into_s12434
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a.last = sext i32 %a1.first.27 to i64
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L288, label %L289, !prof !0
L288:
  br label %L287  ; index check failed
L289:
  %t37 = sext i32 %a1.first.27 to i64
  %t38 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t37, %t38  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t15 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t42 = load {ptr, ptr}, ptr %into_s12434
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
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
  %t56 = icmp uge i64 %t53, 0
  %t57 = icmp sge i64 %t53, 0
  %t58 = and i1 %t57, %t56
  %t59 = icmp ule i64 %t53, 18446744073709551615
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L291, label %L290, !prof !1
L290:
  br label %L287  ; bound check
L291:
  %t61 = call i64 @read(i32 %t14, i64 %t15, i64 %t53)
  %t63 = load {ptr, ptr}, ptr %into_s12434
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
  %t77 = sext i32 0 to i64
  %t78 = sext i32 2147483647 to i64
  %t79 = icmp sge i64 %t74, %t77
  %t80 = icmp sle i64 %t74, %t78
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L293, label %L292, !prof !1
L292:
  br label %L287  ; bound check
L293:
  %t82 = trunc i64 %t74 to i32
  %t85 = load i32, ptr %count_s12435
  store i32 %t85, ptr %t84  ; copy-in
  call void @sparrow__io__sockets__report_s2425994503(i64 %t61, i32 %t82, ptr %t84, ptr %failure_s12436)
  %t87 = load i32, ptr %t84  ; copy-out
  store i32 %t87, ptr %count_s12435  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Send
  ; [sparrow-io-sockets.adb:326:4]
; ============================================================
define void @sparrow__io__sockets__send_s3252951851(i64 %p0, {ptr, ptr} %p1, ptr nonnull noalias nocapture dereferenceable(4) %p2, ptr nonnull noalias nocapture dereferenceable(5) %p3) {
entry:
  %socket_s12437 = alloca i64
  %from_s12438 = alloca {ptr, ptr}
  %t84 = alloca i32  ; copy-in/copy-out temp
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
  store i64 %p0, ptr %socket_s12437
  store {ptr, ptr} %p1, ptr %from_s12438
  %count_s12439 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %failure_s12440 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:328:7]
  ; CALL Report
  ; apply Report (procedure)
  ; apply C_Write (function)
  ; apply int (type conversion)
  %t5 = load i64, ptr %socket_s12437, !range !11
  %t8 = sext i32 -2147483648 to i64
  %t9 = sext i32 2147483647 to i64
  %t10 = icmp sge i64 %t5, %t8
  %t11 = icmp sle i64 %t5, %t9
  %t12 = and i1 %t10, %t11
  br i1 %t12, label %L297, label %L296, !prof !1
L296:
  br label %L298
L298:
  %t13 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t13)  ; bound check
  unreachable
L297:
  %t14 = trunc i64 %t5 to i32
  %t16 = load {ptr, ptr}, ptr %from_s12438
  %a.data = extractvalue {ptr, ptr} %t16, 0
  %a.bounds = extractvalue {ptr, ptr} %t16, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t24 = load {ptr, ptr}, ptr %from_s12438
  %a.bounds.25 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a.last = sext i32 %a1.first.27 to i64
  %t29 = sext i32 %a1.first to i64
  %t30 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t29  ; index - first
  %t32 = sub i64 %t30, %t29
  %t33 = add i64 %t32, 1
  %t34 = icmp slt i64 %t33, 1
  %index.room = select i1 %t34, i64 0, i64 %t33  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L299, label %L300, !prof !0
L299:
  br label %L298  ; index check failed
L300:
  %t37 = sext i32 %a1.first.27 to i64
  %t38 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t37, %t38  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t15 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  ; apply size_t (type conversion)
  %t42 = load {ptr, ptr}, ptr %from_s12438
  %a.bounds.43 = extractvalue {ptr, ptr} %t42, 1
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
  %t56 = icmp uge i64 %t53, 0
  %t57 = icmp sge i64 %t53, 0
  %t58 = and i1 %t57, %t56
  %t59 = icmp ule i64 %t53, 18446744073709551615
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L302, label %L301, !prof !1
L301:
  br label %L298  ; bound check
L302:
  %t61 = call i64 @write(i32 %t14, i64 %t15, i64 %t53)
  %t63 = load {ptr, ptr}, ptr %from_s12438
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
  %t77 = sext i32 0 to i64
  %t78 = sext i32 2147483647 to i64
  %t79 = icmp sge i64 %t74, %t77
  %t80 = icmp sle i64 %t74, %t78
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L304, label %L303, !prof !1
L303:
  br label %L298  ; bound check
L304:
  %t82 = trunc i64 %t74 to i32
  %t85 = load i32, ptr %count_s12439
  store i32 %t85, ptr %t84  ; copy-in
  call void @sparrow__io__sockets__report_s2425994503(i64 %t61, i32 %t82, ptr %t84, ptr %failure_s12440)
  %t87 = load i32, ptr %t84  ; copy-out
  store i32 %t87, ptr %count_s12439  ; OUT param copy-back
  ret void
}


; ============================================================
; PROCEDURE Send_Pair
  ; [sparrow-io-sockets.adb:331:4]
; ============================================================
define void @sparrow__io__sockets__send_pair_s2564543275(i64 %p0, {ptr, ptr} %p1, {ptr, ptr} %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3, ptr nonnull noalias nocapture dereferenceable(5) %p4) {
entry:
  %socket_s12441 = alloca i64
  %head_s12442 = alloca {ptr, ptr}
  %content_s12443 = alloca {ptr, ptr}
  %vectors_s12446 = alloca [2 x [16 x i8]], align 4
  %t6 = alloca [16 x i8]  ; record aggregate
  %t57 = alloca [16 x i8]  ; record aggregate
  %t198 = alloca i32  ; copy-in/copy-out temp
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L306, label %L305, !prof !1  ; stack extent probe
L305:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L306
L306:
  store i64 %p0, ptr %socket_s12441
  store {ptr, ptr} %p1, ptr %head_s12442
  store {ptr, ptr} %p2, ptr %content_s12443
  %count_s12444 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %failure_s12445 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  ; [sparrow-io-sockets.adb:332:7]
  ; VAR Vectors : ptr
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  %t9 = load {ptr, ptr}, ptr %head_s12442
  %a.data = extractvalue {ptr, ptr} %t9, 0
  %a.bounds = extractvalue {ptr, ptr} %t9, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t17 = load {ptr, ptr}, ptr %head_s12442
  %a.bounds.18 = extractvalue {ptr, ptr} %t17, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a.last = sext i32 %a1.first.20 to i64
  %t22 = sext i32 %a1.first to i64
  %t23 = sext i32 %a1.last to i64
  %index.offset = sub i64 %a.last, %t22  ; index - first
  %t25 = sub i64 %t23, %t22
  %t26 = add i64 %t25, 1
  %t27 = icmp slt i64 %t26, 1
  %index.room = select i1 %t27, i64 0, i64 %t26  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L307, label %L308, !prof !0
L307:
  br label %L309
L309:
  %t30 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t30)  ; index check failed
  unreachable
L308:
  %t31 = sext i32 %a1.first.20 to i64
  %t32 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t31, %t32  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %t8 = ptrtoint ptr %a.elt.addr to i64  ; 'ADDRESS (component)
  store i64 %t8, ptr %t7
  %t35 = getelementptr i8, ptr %t6, i64 8  ; field
  ; apply size_t (type conversion)
  %t37 = load {ptr, ptr}, ptr %head_s12442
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
  %t51 = icmp uge i64 %t48, 0
  %t52 = icmp sge i64 %t48, 0
  %t53 = and i1 %t52, %t51
  %t54 = icmp ule i64 %t48, 18446744073709551615
  %t55 = and i1 %t53, %t54
  br i1 %t55, label %L311, label %L310, !prof !1
L310:
  br label %L309  ; bound check
L311:
  store i64 %t48, ptr %t35
  %t56 = getelementptr i8, ptr %vectors_s12446, i64 0
  call void @llvm.memcpy.p0.p0.i64(ptr %t56, ptr %t6, i64 16, i1 false)
  %t58 = getelementptr i8, ptr %t57, i64 0  ; field
  ; [sparrow-io-sockets.adb:334:12]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t60 = load {ptr, ptr}, ptr %content_s12443
  %a.bounds.61 = extractvalue {ptr, ptr} %t60, 1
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
  %t72 = add i32 0, 0
  %t74 = sext i32 %t72 to i64
  %t73 = icmp eq i64 %t71, %t74
  %t75 = zext i1 %t73 to i8
  %t76 = icmp ne i8 %t75, 0
  br i1 %t76, label %L313, label %L314  ; IF expression condition
L313:
  br label %L315
L315:
  br label %L312
L314:
  %t79 = load {ptr, ptr}, ptr %content_s12443
  %a.data.80 = extractvalue {ptr, ptr} %t79, 0
  %a.bounds.81 = extractvalue {ptr, ptr} %t79, 1
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds.81, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds.81, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t87 = load {ptr, ptr}, ptr %content_s12443
  %a.bounds.88 = extractvalue {ptr, ptr} %t87, 1
  %a1.first.addr.89 = getelementptr inbounds i32, ptr %a.bounds.88, i32 0
  %a1.first.90 = load i32, ptr %a1.first.addr.89
  %a.last.91 = sext i32 %a1.first.90 to i64
  %t92 = sext i32 %a1.first.83 to i64
  %t93 = sext i32 %a1.last.85 to i64
  %index.offset.94 = sub i64 %a.last.91, %t92  ; index - first
  %t95 = sub i64 %t93, %t92
  %t96 = add i64 %t95, 1
  %t97 = icmp slt i64 %t96, 1
  %index.room.98 = select i1 %t97, i64 0, i64 %t96  ; the elements
  %index.outside.99 = icmp uge i64 %index.offset.94, %index.room.98
  br i1 %index.outside.99, label %L316, label %L317, !prof !0
L316:
  br label %L309  ; index check failed
L317:
  %t100 = sext i32 %a1.first.90 to i64
  %t101 = sext i32 %a1.first.83 to i64
  %elt.offset.102 = sub nsw i64 %t100, %t101  ; index - A'FIRST
  %a.elt.addr.103 = getelementptr inbounds i8, ptr %a.data.80, i64 %elt.offset.102  ; &A (I)
  %t78 = ptrtoint ptr %a.elt.addr.103 to i64  ; 'ADDRESS (component)
  br label %L318
L318:
  br label %L312
L312:
  %t104 = phi i64 [ 0, %L315 ], [ %t78, %L318 ]
  store i64 %t104, ptr %t58
  %t105 = getelementptr i8, ptr %t57, i64 8  ; field
  ; apply size_t (type conversion)
  %t107 = load {ptr, ptr}, ptr %content_s12443
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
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
  %t121 = icmp uge i64 %t118, 0
  %t122 = icmp sge i64 %t118, 0
  %t123 = and i1 %t122, %t121
  %t124 = icmp ule i64 %t118, 18446744073709551615
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L320, label %L319, !prof !1
L319:
  br label %L309  ; bound check
L320:
  store i64 %t118, ptr %t105
  %t126 = getelementptr i8, ptr %vectors_s12446, i64 16
  call void @llvm.memcpy.p0.p0.i64(ptr %t126, ptr %t57, i64 16, i1 false)
  ; [sparrow-io-sockets.adb:337:7]
  ; CALL Report
  ; apply Report (procedure)
  ; apply C_Writev (function)
  ; apply int (type conversion)
  %t127 = load i64, ptr %socket_s12441, !range !11
  %t130 = sext i32 -2147483648 to i64
  %t131 = sext i32 2147483647 to i64
  %t132 = icmp sge i64 %t127, %t130
  %t133 = icmp sle i64 %t127, %t131
  %t134 = and i1 %t132, %t133
  br i1 %t134, label %L322, label %L321, !prof !1
L321:
  br label %L309  ; bound check
L322:
  %t135 = trunc i64 %t127 to i32
  %t136 = ptrtoint ptr %vectors_s12446 to i64  ; 'ADDRESS
  ; [sparrow-io-sockets.adb:337:57]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t138 = load {ptr, ptr}, ptr %content_s12443
  %a.bounds.139 = extractvalue {ptr, ptr} %t138, 1
  %a1.first.addr.140 = getelementptr inbounds i32, ptr %a.bounds.139, i32 0
  %a1.first.141 = load i32, ptr %a1.first.addr.140
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.139, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = sext i32 %a1.first.141 to i64
  %t145 = sext i32 %a1.last.143 to i64
  %t146 = sub i64 %t145, %t144
  %t147 = add i64 %t146, 1
  %t148 = icmp sgt i64 %t144, %t145
  %t149 = select i1 %t148, i64 0, i64 %t147
  %t150 = add i32 0, 0
  %t152 = sext i32 %t150 to i64
  %t151 = icmp eq i64 %t149, %t152
  %t153 = zext i1 %t151 to i8
  %t154 = icmp ne i8 %t153, 0
  br i1 %t154, label %L324, label %L325  ; IF expression condition
L324:
  %t155 = add i32 0, 1
  br label %L326
L326:
  br label %L323
L325:
  %t156 = add i32 0, 2
  br label %L327
L327:
  br label %L323
L323:
  %t157 = phi i32 [ %t155, %L326 ], [ %t156, %L327 ]
  %t158 = call i64 @writev(i32 %t135, i64 %t136, i32 %t157)
  %t160 = load {ptr, ptr}, ptr %head_s12442
  %a.bounds.161 = extractvalue {ptr, ptr} %t160, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t166 = sext i32 %a1.first.163 to i64
  %t167 = sext i32 %a1.last.165 to i64
  %t168 = sub i64 %t167, %t166
  %t169 = add i64 %t168, 1
  %t170 = icmp sgt i64 %t166, %t167
  %t171 = select i1 %t170, i64 0, i64 %t169
  %t173 = load {ptr, ptr}, ptr %content_s12443
  %a.bounds.174 = extractvalue {ptr, ptr} %t173, 1
  %a1.first.addr.175 = getelementptr inbounds i32, ptr %a.bounds.174, i32 0
  %a1.first.176 = load i32, ptr %a1.first.addr.175
  %a1.last.addr.177 = getelementptr inbounds i32, ptr %a.bounds.174, i32 1
  %a1.last.178 = load i32, ptr %a1.last.addr.177
  %t179 = sext i32 %a1.first.176 to i64
  %t180 = sext i32 %a1.last.178 to i64
  %t181 = sub i64 %t180, %t179
  %t182 = add i64 %t181, 1
  %t183 = icmp sgt i64 %t179, %t180
  %t184 = select i1 %t183, i64 0, i64 %t182
  %t186 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t171, i64 %t184)
  %t187 = extractvalue {i64, i1} %t186, 0
  %t188 = extractvalue {i64, i1} %t186, 1
  br i1 %t188, label %L328, label %L329, !prof !0
L328:
  br label %L309  ; arithmetic overflow
L329:
  %t191 = sext i32 0 to i64
  %t192 = sext i32 2147483647 to i64
  %t193 = icmp sge i64 %t187, %t191
  %t194 = icmp sle i64 %t187, %t192
  %t195 = and i1 %t193, %t194
  br i1 %t195, label %L331, label %L330, !prof !1
L330:
  br label %L309  ; bound check
L331:
  %t196 = trunc i64 %t187 to i32
  %t199 = load i32, ptr %count_s12444
  store i32 %t199, ptr %t198  ; copy-in
  call void @sparrow__io__sockets__report_s2425994503(i64 %t158, i32 %t196, ptr %t198, ptr %failure_s12445)
  %t201 = load i32, ptr %t198  ; copy-out
  store i32 %t201, ptr %count_s12444  ; OUT param copy-back
  ret void
}


; Package body elaboration
define void @sparrow__io__sockets___elab() nounwind uwtable {
entry:
  ; elaborate Version_4
  store i8 0, ptr @sparrow__io__sockets__version_4
  ; elaborate Version_6
  store i8 1, ptr @sparrow__io__sockets__version_6
  ; elaborate Any_IPv4
  %t8 = getelementptr i8, ptr @sparrow__io__sockets__any_ipv4, i64 0
  call void @llvm.memmove.p0.p0.i64(ptr %t8, ptr @sparrow__io__addresses__any_ipv4, i64 17, i1 false)
  ; elaborate Any_IPv6
  %t12 = getelementptr i8, ptr @sparrow__io__sockets__any_ipv6, i64 0
  call void @llvm.memmove.p0.p0.i64(ptr %t12, ptr @sparrow__io__addresses__any_ipv6, i64 17, i1 false)
  ; elaborate Loopback
  %t16 = getelementptr i8, ptr @sparrow__io__sockets__loopback, i64 0
  call void @llvm.memmove.p0.p0.i64(ptr %t16, ptr @sparrow__io__addresses__loopback, i64 17, i1 false)
  ; elaborate Loopback_IPv6
  %t20 = getelementptr i8, ptr @sparrow__io__sockets__loopback_ipv6, i64 0
  call void @llvm.memmove.p0.p0.i64(ptr %t20, ptr @sparrow__io__addresses__loopback_ipv6, i64 17, i1 false)
  store i1 true, ptr @sparrow__io__sockets__parse_address_s2468842835.elab  ; Parse_Address body elaborated
  store i1 true, ptr @sparrow__io__sockets__resolve_all_s2173208088.elab  ; Resolve_All body elaborated
  store i1 true, ptr @sparrow__io__sockets__resolve_s2468842835.elab  ; Resolve body elaborated
  store i1 true, ptr @sparrow__io__sockets__shares_ports_s2215151940.elab  ; Shares_Ports body elaborated
  store i1 true, ptr @sparrow__io__sockets__open_listener_s3061630723.elab  ; Open_Listener body elaborated
  store i1 true, ptr @sparrow__io__sockets__accept_client_s3563655129.elab  ; Accept_Client body elaborated
  store i1 true, ptr @sparrow__io__sockets__accept_client_s2627131892.elab  ; Accept_Client body elaborated
  store i1 true, ptr @sparrow__io__sockets__set_timeout_s3704239990.elab  ; Set_Timeout body elaborated
  store i1 true, ptr @sparrow__io__sockets__connect_s2480532474.elab  ; Connect body elaborated
  store i1 true, ptr @sparrow__io__sockets__receive_s3252951851.elab  ; Receive body elaborated
  store i1 true, ptr @sparrow__io__sockets__send_s3252951851.elab  ; Send body elaborated
  store i1 true, ptr @sparrow__io__sockets__send_pair_s2564543275.elab  ; Send_Pair body elaborated
  store i1 true, ptr @sparrow__io__sockets.elab  ; Sockets body elaborated
  ret void
}

declare i32 @socket(i32, i32, i32)
declare i32 @setsockopt(i32, i32, i32, i64, i32)
declare i32 @bind(i32, i64, i32)
declare i32 @listen(i32, i32)
declare i32 @accept(i32, i64, i64)
declare i32 @connect(i32, i64, i32)
declare i64 @writev(i32, i64, i32)
declare i32 @getaddrinfo({ptr, ptr}, i64, i64, ptr)
declare void @freeaddrinfo(ptr)

; String constants
@sparrow__io__sockets.elab = linkonce_odr global i1 false
@sparrow__io__sockets___3d_s3277271702.elab = linkonce_odr global i1 false
@sparrow__io__sockets___3d_s2440139670.elab = linkonce_odr global i1 false
@sparrow__io__sockets__parse_address_s2468842835.elab = linkonce_odr global i1 false
@sparrow__io__sockets__image_s2949381340.elab = linkonce_odr global i1 false
@sparrow__io__sockets__family_of_s2663529974.elab = linkonce_odr global i1 false
@sparrow__io__sockets__resolve_s2468842835.elab = linkonce_odr global i1 false
@sparrow__io__sockets__resolve_all_s2173208088.elab = linkonce_odr global i1 false
@sparrow__io__sockets__shares_ports_s2215151940.elab = linkonce_odr global i1 false
@sparrow__io__sockets__open_listener_s3061630723.elab = linkonce_odr global i1 false
@sparrow__io__sockets__accept_client_s2627131892.elab = linkonce_odr global i1 false
@sparrow__io__sockets__accept_client_s3563655129.elab = linkonce_odr global i1 false
@sparrow__io__sockets__connect_s2480532474.elab = linkonce_odr global i1 false
@sparrow__io__sockets__set_timeout_s3704239990.elab = linkonce_odr global i1 false
@sparrow__io__sockets__receive_s3252951851.elab = linkonce_odr global i1 false
@sparrow__io__sockets__send_s3252951851.elab = linkonce_odr global i1 false
@sparrow__io__sockets__send_pair_s2564543275.elab = linkonce_odr global i1 false
@sparrow__io__sockets__to_raw_s2420116048.elab = linkonce_odr global i1 false
@sparrow__io__sockets__family_code_s2166155363.elab = linkonce_odr global i1 false
@sparrow__io__sockets__enable_s2290119646.elab = linkonce_odr global i1 false
@sparrow__io__sockets__close_quietly_s3720965720.elab = linkonce_odr global i1 false
@sparrow__io__sockets__failed_s3628972314.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__io__sockets__bound_waits_s3343153795.elab = linkonce_odr global i1 false
@sparrow__io__sockets__report_s2425994503.elab = linkonce_odr global i1 false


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

  ; [turboada-runtime-legacy.ada:90:3]
  ; CONST CHAR_BIT : i32
  ; [turboada-runtime-legacy.ada:91:3]
  ; CONST SCHAR_MIN : i32
  ; [turboada-runtime-legacy.ada:92:3]
  ; CONST SCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:93:3]
  ; CONST UCHAR_MAX : i32
  ; [turboada-runtime-legacy.ada:115:3]
  ; CONST nul : i8
@interfaces__c__nul = linkonce_odr global i8 0, align 4

; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:133:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:134:3]
; ============================================================
; FUNCTION Is_Nul_Terminated
  ; [turboada-runtime-legacy.ada:137:3]
; ============================================================
; FUNCTION To_C
  ; [turboada-runtime-legacy.ada:146:3]
; ============================================================
; FUNCTION Text_Length
  ; [turboada-runtime-legacy.ada:171:3]
; ============================================================
; FUNCTION To_Ada
  ; [turboada-runtime-legacy.ada:183:3]
; ============================================================
; PROCEDURE To_C
  ; [turboada-runtime-legacy.ada:191:3]
; ============================================================
; PROCEDURE To_Ada
  ; [turboada-runtime-legacy.ada:208:3]
; Package body elaboration
define linkonce_odr void @interfaces__c___elab() nounwind uwtable {
entry:
  ; elaborate nul
  %t5 = add i8 0, 0  ; First'FIRST
  store i8 %t5, ptr @interfaces__c__nul
  store i1 true, ptr @interfaces__c__to_c_s3694076133.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s3380838621.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__is_nul_terminated_s3399445180.elab  ; Is_Nul_Terminated body elaborated
  store i1 true, ptr @interfaces__c__to_c_s4199585234.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2966292888.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c__to_c_s2947667258.elab  ; To_C body elaborated
  store i1 true, ptr @interfaces__c__to_ada_s2233878263.elab  ; To_Ada body elaborated
  store i1 true, ptr @interfaces__c.elab  ; C body elaborated
  ret void
}


; String constants
@interfaces__c.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s3694076133.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s3380838621.elab = linkonce_odr global i1 false
@interfaces__c__is_nul_terminated_s3399445180.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s4199585234.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2966292888.elab = linkonce_odr global i1 false
@interfaces__c__to_c_s2947667258.elab = linkonce_odr global i1 false
@interfaces__c__to_ada_s2233878263.elab = linkonce_odr global i1 false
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
  br i1 %stack.fits, label %L1034, label %L1033, !prof !1  ; stack extent probe
L1033:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1034
L1034:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1036, label %L1035, !prof !1
L1035:
  br label %L1037
L1037:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1036:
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
; Implicit equality for type IP_Address
define internal i1 @_ada_eq_IP_Address_467(ptr %0, ptr %1) {
entry:
  %t2 = getelementptr i8, ptr %0, i64 0
  %t3 = getelementptr i8, ptr %1, i64 0
  %t4 = call i32 @memcmp (ptr %t2, ptr %t3, i64 17)
  %t5 = icmp eq i32 %t4, 0
  ret i1 %t5
}

declare i8 @sparrow__io__socket_storage__family_code_s3498577069(ptr nonnull readonly dereferenceable(17), ptr nonnull readonly dereferenceable(2))  ; SEPARATE-boundary callee
@sparrow__io__no_error = external global [5 x i8]  ; SEPARATE-boundary data
!7 = !{i8 0, i8 2}
!8 = !{i32 0, i32 65536}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i32 1, i32 -2147483648}
!11 = !{i64 -1, i64 -9223372036854775808}
!12 = !{i8 0, i8 -128}
!13 = !{i8 0, i8 3}
