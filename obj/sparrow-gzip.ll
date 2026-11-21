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

  ; [sparrow-gzip.ads:11:4]
  ; CONST Overhead : i32

; ============================================================
; FUNCTION Make_Table
  ; [sparrow-gzip.adb:7:4]
; ============================================================
define ptr @sparrow__gzip__make_table_s3465649877() {
entry:
  %result_s11981 = alloca [256 x i32]
  %byte_s11982 = alloca i8  ; loop parameter
  %value_s11983 = alloca i32
  %bit_s11984 = alloca i32  ; loop parameter
  ; [sparrow-gzip.adb:8:7]
  ; VAR Result : ptr
  ; [sparrow-gzip.adb:10:7]
  ; FOR Byte IN  ... LOOP
  ; -- storage for loop parameter Byte
  ; -- compute range bounds
  %t9 = zext i8 0 to i32
  %t10 = zext i8 255 to i32
  %t11 = icmp uge i32 0, %t9
  %t12 = icmp sge i32 0, 0
  %t13 = and i1 %t12, %t11
  %t14 = icmp ule i32 0, %t10
  %t15 = and i1 %t13, %t14
  br i1 %t15, label %L4, label %L3, !prof !1
L3:
  br label %L5
L5:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; bound check
  unreachable
L4:
  %t19 = zext i8 0 to i32
  %t20 = zext i8 255 to i32
  %t21 = icmp uge i32 255, %t19
  %t22 = icmp sge i32 255, 0
  %t23 = and i1 %t22, %t21
  %t24 = icmp ule i32 255, %t20
  %t25 = and i1 %t23, %t24
  br i1 %t25, label %L7, label %L6, !prof !1
L6:
  br label %L5  ; bound check
L7:
  ; -- loop.entry: no iteration at all if the range is null
  %Byte.range.null = trunc i32 0 to i8
  %t27 = trunc i32 255 to i8
  %t28 = icmp sgt i32 0, 255
  br i1 %t28, label %L11, label %L8, !prof !5  ; -> loop.exit / loop.init
L8:
  store i8 %Byte.range.null, ptr %byte_s11982
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L9
L9:
  %t30 = load i8, ptr %byte_s11982
  ; [sparrow-gzip.adb:11:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-gzip.adb:12:13]
  ; VAR Value : i32
  ; apply Unsigned_32 (type conversion)
  %t31 = load i8, ptr %byte_s11982
  ; bound check omitted: the operands confine the value to Unsigned_32
  %t32 = zext i8 %t31 to i32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t32, ptr %value_s11983
  ; [sparrow-gzip.adb:14:13]
  ; FOR Bit IN  ... LOOP
  ; -- storage for loop parameter Bit
  ; -- compute range bounds
  %t33 = add i32 0, 1
  %t34 = add i32 0, 8
  ; -- loop.entry: no iteration at all if the range is null
  %Bit.range.null = icmp sgt i32 %t33, %t34
  br i1 %Bit.range.null, label %L15, label %L12, !prof !5  ; -> loop.exit / loop.init
L12:
  store i32 %t33, ptr %bit_s11984
  %iteration.mark.36 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L13
L13:
  %t37 = load i32, ptr %bit_s11984
  ; [sparrow-gzip.adb:15:16]
  ; ASSIGN Value :=
  ; [sparrow-gzip.adb:15:26]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t38 = load i32, ptr %value_s11983
  %t39 = add i32 0, 1
  %t40 = and i32 %t38, %t39
  %t41 = add i32 0, 1
  %t42 = icmp eq i32 %t40, %t41
  %t43 = zext i1 %t42 to i8
  %t44 = icmp ne i8 %t43, 0
  br i1 %t44, label %L17, label %L18  ; IF expression condition
L17:
  ; apply Shift_Right (function)
  %t45 = load i32, ptr %value_s11983
  %t46 = add i32 0, 1
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L20, label %L19, !prof !1
L19:
  br label %L5  ; bound check
L20:
  %t52 = call i32 @interfaces__shift_right_s3803206274(i32 %t45, i32 %t46)
  %t53 = add i64 0, 3988292384
  %t55 = zext i32 %t52 to i64
  %t54 = xor i64 %t55, %t53
  %t56 = and i64 %t54, 4294967295  ; wrap at the modulus
  %t57 = trunc i64 %t56 to i32
  br label %L21
L21:
  br label %L16
L18:
  ; apply Shift_Right (function)
  %t58 = load i32, ptr %value_s11983
  %t59 = add i32 0, 1
  %t62 = icmp sge i32 %t59, 0
  %t63 = icmp sle i32 %t59, 2147483647
  %t64 = and i1 %t62, %t63
  br i1 %t64, label %L23, label %L22, !prof !1
L22:
  br label %L5  ; bound check
L23:
  %t65 = call i32 @interfaces__shift_right_s3803206274(i32 %t58, i32 %t59)
  br label %L24
L24:
  br label %L16
L16:
  %t66 = phi i32 [ %t57, %L21 ], [ %t65, %L24 ]
  store i32 %t66, ptr %value_s11983  ; assignment
  br label %L14
L14:
  %Bit.at.last = icmp eq i32 %t37, %t34
  br i1 %Bit.at.last, label %L15, label %L25  ; -> loop.exit / loop.inc
L25:
  %t69 = add nsw i32 %t37, 1
  store i32 %t69, ptr %bit_s11984
  br label %L13
L15:
  ; [sparrow-gzip.adb:18:13]
  ; ASSIGN indexed/slice :=
  %t71 = load i8, ptr %byte_s11982
  %t72 = zext i8 %t71 to i32
  %t73 = zext i32 %t72 to i64
  %a.elt.addr = getelementptr inbounds i32, ptr %result_s11981, i64 %t73  ; &A (I)
  %t75 = load i32, ptr %value_s11983
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t75, ptr %a.elt.addr  ; assignment
  br label %L10
L10:
  %Byte.at.last = icmp eq i8 %t30, %t27
  br i1 %Byte.at.last, label %L11, label %L26  ; -> loop.exit / loop.inc
L26:
  %t77 = add nuw i8 %t30, 1
  store i8 %t77, ptr %byte_s11982
  br label %L9
L11:
  ; [sparrow-gzip.adb:21:7]
  ; RETURN from Make_Table
  %t78 = call ptr @__ada_sec_stack_alloc(i64 1024)  ; the result, built where it is returned
  %t82 = zext i8 0 to i32
  %t83 = zext i8 255 to i32
  %t84 = sub i32 %t83, %t82
  %t85 = add i32 %t84, 1
  %t86 = icmp sgt i32 %t82, %t83
  %t87 = select i1 %t86, i32 0, i32 %t85
  %t88 = sext i32 %t87 to i64
  %t91 = zext i8 0 to i32
  %t92 = zext i8 255 to i32
  %t93 = sub i32 %t92, %t91
  %t94 = add i32 %t93, 1
  %t95 = icmp sgt i32 %t91, %t92
  %t96 = select i1 %t95, i32 0, i32 %t94
  %t97 = sext i32 %t96 to i64
  %t98 = zext i8 0 to i32
  %t99 = zext i8 255 to i32
  %t100 = sub i32 %t99, %t98
  %t101 = add i32 %t100, 1
  %t102 = icmp sgt i32 %t98, %t99
  %t103 = select i1 %t102, i32 0, i32 %t101
  %t104 = sext i32 %t103 to i64
  %t105 = zext i8 0 to i32
  %t106 = zext i8 255 to i32
  %t107 = sub i32 %t106, %t105
  %t108 = add i32 %t107, 1
  %t109 = icmp sgt i32 %t105, %t106
  %t110 = select i1 %t109, i32 0, i32 %t108
  %t111 = sext i32 %t110 to i64
  %t112 = icmp ne i64 %t104, 0
  %t113 = icmp ne i64 %t88, 0
  %t114 = or i1 %t112, %t113
  %t115 = icmp ne i64 %t97, %t111
  %t116 = and i1 %t115, %t114
  br i1 %t116, label %L27, label %L28, !prof !0
L27:
  br label %L5  ; length check failed
L28:
  call void @llvm.memcpy.p0.p0.i64(ptr %t78, ptr %result_s11981, i64 1024, i1 false)  ; constrained array return copy
  ret ptr %t78
}

  ; [sparrow-gzip.adb:24:4]
  ; CONST Table : ptr
@sparrow__gzip__table = global [256 x i32] zeroinitializer, align 4

; ============================================================
; FUNCTION Crc_32
  ; [sparrow-gzip.adb:26:4]
; ============================================================
define i32 @sparrow__gzip__crc_32_s3605693149({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s11986 = alloca {ptr, ptr}
  %previous_s11987 = alloca i32
  %value_s11988 = alloca i32
  %item__component_s11989 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %data_s11986
  store i32 %p1, ptr %previous_s11987
  ; [sparrow-gzip.adb:27:7]
  ; VAR Value : i32
  %t5 = load i32, ptr %previous_s11987
  %t6 = sub i32 4294967295, %t5  ; modular NOT
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t6, ptr %value_s11988
  ; [sparrow-gzip.adb:29:7]
  ; FOR Item OF  ... LOOP
  ; -- where the component Item names lives
  ; -- the array, evaluated once
  %t8 = load {ptr, ptr}, ptr %data_s11986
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
  %Item.last = sub i64 %t20, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Item.none = icmp sle i64 %t20, 0
  br i1 %Item.none, label %L34, label %L31, !prof !5  ; -> loop.exit / loop.init
L31:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L32
L32:
  %t25 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t25  ; &A (I)
  store ptr %a.elt.addr, ptr %item__component_s11989  ; the component this iteration names
  ; [sparrow-gzip.adb:30:10]
  ; ASSIGN Value :=
  ; apply Table (symbol)
  ; apply Unsigned_8 (type conversion)
  %t28 = load i32, ptr %value_s11988
  %t29 = add i32 0, 255
  %t30 = and i32 %t28, %t29
  %t33 = zext i8 0 to i32
  %t34 = zext i8 255 to i32
  %t35 = icmp uge i32 %t30, %t33
  %t36 = icmp ule i32 %t30, %t34
  %t37 = and i1 %t35, %t36
  br i1 %t37, label %L36, label %L35, !prof !1
L35:
  br label %L37
L37:
  %t38 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t38)  ; bound check
  unreachable
L36:
  %t39 = trunc i32 %t30 to i8
  ; apply Unsigned_8 (type conversion)
  %t42 = load ptr, ptr %item__component_s11989  ; renamed address
  %t41 = load i8, ptr %t42
  %t43 = zext i8 %t41 to i32
  %t46 = zext i8 0 to i32
  %t47 = zext i8 255 to i32
  %t48 = icmp uge i32 %t43, %t46
  %t49 = icmp sge i32 %t43, 0
  %t50 = and i1 %t49, %t48
  %t51 = icmp ule i32 %t43, %t47
  %t52 = and i1 %t50, %t51
  br i1 %t52, label %L39, label %L38, !prof !1
L38:
  br label %L37  ; bound check
L39:
  %t53 = trunc i32 %t43 to i8
  %t54 = xor i8 %t39, %t53
  %t55 = zext i8 %t54 to i32
  %index.below.first = icmp slt i32 %t55, 0
  %index.above.last = icmp sgt i32 %t55, 255
  %t58 = or i1 %index.below.first, %index.above.last
  br i1 %t58, label %L40, label %L41, !prof !0
L40:
  br label %L37  ; index check failed
L41:
  %t59 = zext i32 %t55 to i64
  %a.elt.addr.60 = getelementptr inbounds i32, ptr @sparrow__gzip__table, i64 %t59  ; &A (I)
  %a.elt = load i32, ptr %a.elt.addr.60  ; A (I)
  ; apply Shift_Right (function)
  %t62 = load i32, ptr %value_s11988
  %t63 = add i32 0, 8
  %t66 = icmp sge i32 %t63, 0
  %t67 = icmp sle i32 %t63, 2147483647
  %t68 = and i1 %t66, %t67
  br i1 %t68, label %L43, label %L42, !prof !1
L42:
  br label %L37  ; bound check
L43:
  %t69 = call i32 @interfaces__shift_right_s3803206274(i32 %t62, i32 %t63)
  %t70 = xor i32 %a.elt, %t69
  store i32 %t70, ptr %value_s11988  ; assignment
  br label %L33
L33:
  %t72 = icmp eq i64 %t25, %Item.last
  br i1 %t72, label %L34, label %L44  ; -> loop.exit / loop.inc
L44:
  %t73 = add nsw i64 %t25, 1
  store i64 %t73, ptr %t7
  br label %L32
L34:
  ; [sparrow-gzip.adb:33:7]
  ; RETURN from Crc_32
  %t74 = load i32, ptr %value_s11988
  %t75 = sub i32 4294967295, %t74  ; modular NOT
  ; bound check omitted: the operands confine the value to Unsigned_32
  ret i32 %t75
}


; ============================================================
; PROCEDURE Compress
  ; [sparrow-gzip.adb:36:4]
; ============================================================
define void @sparrow__gzip__compress_s3769884093(ptr nonnull noalias dereferenceable(262144) %p0, {ptr, ptr} %p1, ptr nonnull noalias %p2, ptr nonnull noalias nocapture dereferenceable(4) %p3, ptr nonnull noalias dereferenceable(1) %p4, i32 %p5) {
entry:
  %input_s11992 = alloca {ptr, ptr}
  %padding_s11996 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %head_length_s11997 = alloca i32
  %data_last_s11998 = alloca i32
  %ss.mark.68 = alloca { ptr, i64, i64 }
  %head_s11999 = alloca i32
  %tail_s12000 = alloca i32
  %t177 = alloca i8
  %t186 = alloca i8
  %t195 = alloca i8
  %t204 = alloca i8
  %t213 = alloca i8
  %t222 = alloca i8
  %t231 = alloca i8
  %t240 = alloca i8
  %t249 = alloca i8
  %t258 = alloca i8
  %t451 = alloca i32
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %a.bounds.slot.554 = alloca [2 x i32]  ; bounds for 1 dims
  %t559 = alloca {ptr, ptr}  ; by-ref fat ptr for slice actual
  %t561 = alloca i32  ; copy-in/copy-out temp
  %t564 = alloca i8  ; copy-in/copy-out temp
  %check_s12001 = alloca i32
  %size_s12002 = alloca i32
  %index_s12003 = alloca i32  ; loop parameter
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L46, label %L45, !prof !1  ; stack extent probe
L45:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L46
L46:
  %work_s11991 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %input_s11992
  %output_s11993 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  %last_s11994 = getelementptr i8, ptr %p3, i64 0  ; by-ref param
  %fits_s11995 = getelementptr i8, ptr %p4, i64 0  ; by-ref param
  store i32 %p5, ptr %padding_s11996
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-gzip.adb:44:7]
  ; CONST Head_Length : i32
  %t7 = add i32 0, 10
  ; [sparrow-gzip.adb:44:47]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = load i32, ptr %padding_s11996, !range !7
  %t9 = add i32 0, 0
  %t10 = icmp sgt i32 %t8, %t9
  %t11 = zext i1 %t10 to i8
  %t12 = icmp ne i8 %t11, 0
  br i1 %t12, label %L48, label %L49  ; IF expression condition
L48:
  %t13 = load i32, ptr %padding_s11996, !range !7
  %t14 = add i32 0, 1
  %t16 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t13, i32 %t14)
  %t17 = extractvalue {i32, i1} %t16, 0
  %t18 = extractvalue {i32, i1} %t16, 1
  br i1 %t18, label %L50, label %L51, !prof !0
L50:
  br label %L52
L52:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; arithmetic overflow
  unreachable
L51:
  br label %L53
L53:
  br label %L47
L49:
  %t20 = add i32 0, 0
  br label %L54
L54:
  br label %L47
L47:
  %t21 = phi i32 [ %t17, %L53 ], [ %t20, %L54 ]
  %t23 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t7, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L55, label %L56, !prof !0
L55:
  br label %L52  ; arithmetic overflow
L56:
  store i32 %t24, ptr %head_length_s11997
  ; [sparrow-gzip.adb:45:7]
  ; VAR Data_Last : i32
  ; [sparrow-gzip.adb:47:7]
  ; ASSIGN Last :=
  %t27 = load {ptr, ptr}, ptr %output_s11993
  %a.bounds = extractvalue {ptr, ptr} %t27, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %t31 = add i32 0, 1
  %t33 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.first, i32 %t31)
  %t34 = extractvalue {i32, i1} %t33, 0
  %t35 = extractvalue {i32, i1} %t33, 1
  br i1 %t35, label %L57, label %L58, !prof !0
L57:
  br label %L52  ; arithmetic overflow
L58:
  %t39 = icmp sge i32 %t34, 0
  %t40 = icmp sle i32 %t34, 2147483647
  %t41 = and i1 %t39, %t40
  br i1 %t41, label %L60, label %L59, !prof !1
L59:
  br label %L52  ; bound check
L60:
  store i32 %t34, ptr %last_s11994  ; assignment
  ; [sparrow-gzip.adb:48:7]
  ; ASSIGN Fits :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %fits_s11995  ; assignment
  ; [sparrow-gzip.adb:49:7]
  ; IF statement
  ; -- evaluate condition
  %t45 = load {ptr, ptr}, ptr %output_s11993
  %a.bounds.46 = extractvalue {ptr, ptr} %t45, 1
  %a1.first.addr.47 = getelementptr inbounds i32, ptr %a.bounds.46, i32 0
  %a1.first.48 = load i32, ptr %a1.first.addr.47
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.46, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t51 = sext i32 %a1.first.48 to i64
  %t52 = sext i32 %a1.last to i64
  %t53 = sub i64 %t52, %t51
  %t54 = add i64 %t53, 1
  %t55 = icmp sgt i64 %t51, %t52
  %t56 = select i1 %t55, i64 0, i64 %t54
  %t57 = load i32, ptr %head_length_s11997, !range !7
  %t58 = add i32 0, 8
  %t60 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t57, i32 %t58)
  %t61 = extractvalue {i32, i1} %t60, 0
  %t62 = extractvalue {i32, i1} %t60, 1
  br i1 %t62, label %L62, label %L63, !prof !0
L62:
  br label %L52  ; arithmetic overflow
L63:
  %t64 = sext i32 %t61 to i64
  %t63 = icmp slt i64 %t56, %t64
  %t65 = zext i1 %t63 to i8
  %t66 = icmp ne i8 %t65, 0
  br i1 %t66, label %L64, label %L65  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L64:
  ; [sparrow-gzip.adb:50:10]
  ; RETURN from Compress
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret void
L65:
  br label %L61
  ; -- END IF
L61:
  ; [sparrow-gzip.adb:52:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.69 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.69, ptr %ss.mark.68
  ; [sparrow-gzip.adb:53:10]
  ; CONST Head : i32
  %t71 = load {ptr, ptr}, ptr %output_s11993
  %a.bounds.72 = extractvalue {ptr, ptr} %t71, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  store i32 %a1.first.74, ptr %head_s11999
  ; [sparrow-gzip.adb:54:10]
  ; CONST Tail : i32
  %t76 = load {ptr, ptr}, ptr %output_s11993
  %a.bounds.77 = extractvalue {ptr, ptr} %t76, 1
  %a1.last.addr.78 = getelementptr inbounds i32, ptr %a.bounds.77, i32 1
  %a1.last.79 = load i32, ptr %a1.last.addr.78
  %t80 = add i32 0, 7
  %t82 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.79, i32 %t80)
  %t83 = extractvalue {i32, i1} %t82, 0
  %t84 = extractvalue {i32, i1} %t82, 1
  br i1 %t84, label %L66, label %L67, !prof !0
L66:
  br label %L52  ; arithmetic overflow
L67:
  store i32 %t83, ptr %tail_s12000
  ; [sparrow-gzip.adb:56:10]
  ; ASSIGN indexed/slice :=
  %t85 = load {ptr, ptr}, ptr %output_s11993
  %a.data = extractvalue {ptr, ptr} %t85, 0
  %a.bounds.87 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t92 = load i32, ptr %head_s11999, !range !8
  %t93 = load i32, ptr %head_s11999, !range !8
  %t94 = add i32 0, 9
  %t96 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t93, i32 %t94)
  %t97 = extractvalue {i32, i1} %t96, 0
  %t98 = extractvalue {i32, i1} %t96, 1
  br i1 %t98, label %L68, label %L69, !prof !0
L68:
  br label %L52  ; arithmetic overflow
L69:
  %t99 = sext i32 %t92 to i64
  %t100 = sext i32 %t97 to i64
  %t101 = sext i32 %a1.first.89 to i64
  %t102 = sext i32 %a1.last.91 to i64
  %t103 = icmp slt i64 %t99, %t101
  %t104 = icmp sgt i64 %t99, %t102
  %t105 = or i1 %t103, %t104
  %t106 = icmp slt i64 %t100, %t101
  %t107 = or i1 %t105, %t106
  %t108 = icmp sgt i64 %t100, %t102
  %t109 = or i1 %t107, %t108
  %t110 = icmp sle i64 %t99, %t100
  %t111 = and i1 %t109, %t110
  br i1 %t111, label %L70, label %L71, !prof !0
L70:
  br label %L52  ; slice bound outside array
L71:
  %t112 = sub i64 %t99, %t101  ; slice start - array low
  %t113 = sext i64 %t99 to i128
  %t114 = sext i64 %t100 to i128
  %t115 = sub i128 %t114, %t113
  %t116 = add i128 %t115, 1
  %t117 = icmp sgt i128 %t113, %t114
  %t118 = select i1 %t117, i128 0, i128 %t116
  %t119 = trunc i128 %t118 to i64
  %t121 = add i32 0, 31
  %t122 = icmp slt i32 %t121, 0
  br i1 %t122, label %L74, label %L72, !prof !0
L72:
  %t123 = icmp sgt i32 %t121, 255
  br i1 %t123, label %L74, label %L73, !prof !0
L74:
  br label %L52  ; 'VAL
L73:
  %t124 = trunc i32 %t121 to i8
  %t126 = add i32 0, 139
  %t127 = icmp slt i32 %t126, 0
  br i1 %t127, label %L77, label %L75, !prof !0
L75:
  %t128 = icmp sgt i32 %t126, 255
  br i1 %t128, label %L77, label %L76, !prof !0
L77:
  br label %L52  ; 'VAL
L76:
  %t129 = trunc i32 %t126 to i8
  %t131 = add i32 0, 8
  %t132 = icmp slt i32 %t131, 0
  br i1 %t132, label %L80, label %L78, !prof !0
L78:
  %t133 = icmp sgt i32 %t131, 255
  br i1 %t133, label %L80, label %L79, !prof !0
L80:
  br label %L52  ; 'VAL
L79:
  %t134 = trunc i32 %t131 to i8
  ; [sparrow-gzip.adb:58:24]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t136 = load i32, ptr %padding_s11996, !range !7
  %t137 = add i32 0, 0
  %t138 = icmp sgt i32 %t136, %t137
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br i1 %t140, label %L82, label %L83  ; IF expression condition
L82:
  %t141 = add i32 0, 8
  br label %L84
L84:
  br label %L81
L83:
  %t142 = add i32 0, 0
  br label %L85
L85:
  br label %L81
L81:
  %t143 = phi i32 [ %t141, %L84 ], [ %t142, %L85 ]
  %t144 = icmp slt i32 %t143, 0
  br i1 %t144, label %L88, label %L86, !prof !0
L86:
  %t145 = icmp sgt i32 %t143, 255
  br i1 %t145, label %L88, label %L87, !prof !0
L88:
  br label %L52  ; 'VAL
L87:
  %t146 = trunc i32 %t143 to i8
  %t148 = add i32 0, 0
  %t149 = icmp slt i32 %t148, 0
  br i1 %t149, label %L91, label %L89, !prof !0
L89:
  %t150 = icmp sgt i32 %t148, 255
  br i1 %t150, label %L91, label %L90, !prof !0
L91:
  br label %L52  ; 'VAL
L90:
  %t151 = trunc i32 %t148 to i8
  %t153 = add i32 0, 0
  %t154 = icmp slt i32 %t153, 0
  br i1 %t154, label %L94, label %L92, !prof !0
L92:
  %t155 = icmp sgt i32 %t153, 255
  br i1 %t155, label %L94, label %L93, !prof !0
L94:
  br label %L52  ; 'VAL
L93:
  %t156 = trunc i32 %t153 to i8
  %t158 = add i32 0, 0
  %t159 = icmp slt i32 %t158, 0
  br i1 %t159, label %L97, label %L95, !prof !0
L95:
  %t160 = icmp sgt i32 %t158, 255
  br i1 %t160, label %L97, label %L96, !prof !0
L97:
  br label %L52  ; 'VAL
L96:
  %t161 = trunc i32 %t158 to i8
  %t163 = add i32 0, 0
  %t164 = icmp slt i32 %t163, 0
  br i1 %t164, label %L100, label %L98, !prof !0
L98:
  %t165 = icmp sgt i32 %t163, 255
  br i1 %t165, label %L100, label %L99, !prof !0
L100:
  br label %L52  ; 'VAL
L99:
  %t166 = trunc i32 %t163 to i8
  %t168 = add i32 0, 0
  %t169 = icmp slt i32 %t168, 0
  br i1 %t169, label %L103, label %L101, !prof !0
L101:
  %t170 = icmp sgt i32 %t168, 255
  br i1 %t170, label %L103, label %L102, !prof !0
L103:
  br label %L52  ; 'VAL
L102:
  %t171 = trunc i32 %t168 to i8
  %t173 = add i32 0, 255
  %t174 = icmp slt i32 %t173, 0
  br i1 %t174, label %L106, label %L104, !prof !0
L104:
  %t175 = icmp sgt i32 %t173, 255
  br i1 %t175, label %L106, label %L105, !prof !0
L106:
  br label %L52  ; 'VAL
L105:
  %t176 = trunc i32 %t173 to i8
  store i8 %t124, ptr %t177
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t177, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  %a.bounds.180 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.181 = getelementptr inbounds i32, ptr %a.bounds.180, i32 0
  %a1.first.182 = load i32, ptr %a1.first.addr.181
  %a1.last.addr.183 = getelementptr inbounds i32, ptr %a.bounds.180, i32 1
  %a1.last.184 = load i32, ptr %a1.last.addr.183
  %a.data.185 = extractvalue {ptr, ptr} %fat, 0
  store i8 %t129, ptr %t186
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %t186, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr @.bnd2, 1
  %a.bounds.189 = extractvalue {ptr, ptr} %fat.188, 1
  %a1.first.addr.190 = getelementptr inbounds i32, ptr %a.bounds.189, i32 0
  %a1.first.191 = load i32, ptr %a1.first.addr.190
  %a1.last.addr.192 = getelementptr inbounds i32, ptr %a.bounds.189, i32 1
  %a1.last.193 = load i32, ptr %a1.last.addr.192
  %a.data.194 = extractvalue {ptr, ptr} %fat.188, 0
  store i8 %t134, ptr %t195
  %fat.data.196 = insertvalue {ptr, ptr} undef, ptr %t195, 0
  %fat.197 = insertvalue {ptr, ptr} %fat.data.196, ptr @.bnd3, 1
  %a.bounds.198 = extractvalue {ptr, ptr} %fat.197, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %a.data.203 = extractvalue {ptr, ptr} %fat.197, 0
  store i8 %t146, ptr %t204
  %fat.data.205 = insertvalue {ptr, ptr} undef, ptr %t204, 0
  %fat.206 = insertvalue {ptr, ptr} %fat.data.205, ptr @.bnd4, 1
  %a.bounds.207 = extractvalue {ptr, ptr} %fat.206, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %a.data.212 = extractvalue {ptr, ptr} %fat.206, 0
  store i8 %t151, ptr %t213
  %fat.data.214 = insertvalue {ptr, ptr} undef, ptr %t213, 0
  %fat.215 = insertvalue {ptr, ptr} %fat.data.214, ptr @.bnd5, 1
  %a.bounds.216 = extractvalue {ptr, ptr} %fat.215, 1
  %a1.first.addr.217 = getelementptr inbounds i32, ptr %a.bounds.216, i32 0
  %a1.first.218 = load i32, ptr %a1.first.addr.217
  %a1.last.addr.219 = getelementptr inbounds i32, ptr %a.bounds.216, i32 1
  %a1.last.220 = load i32, ptr %a1.last.addr.219
  %a.data.221 = extractvalue {ptr, ptr} %fat.215, 0
  store i8 %t156, ptr %t222
  %fat.data.223 = insertvalue {ptr, ptr} undef, ptr %t222, 0
  %fat.224 = insertvalue {ptr, ptr} %fat.data.223, ptr @.bnd6, 1
  %a.bounds.225 = extractvalue {ptr, ptr} %fat.224, 1
  %a1.first.addr.226 = getelementptr inbounds i32, ptr %a.bounds.225, i32 0
  %a1.first.227 = load i32, ptr %a1.first.addr.226
  %a1.last.addr.228 = getelementptr inbounds i32, ptr %a.bounds.225, i32 1
  %a1.last.229 = load i32, ptr %a1.last.addr.228
  %a.data.230 = extractvalue {ptr, ptr} %fat.224, 0
  store i8 %t161, ptr %t231
  %fat.data.232 = insertvalue {ptr, ptr} undef, ptr %t231, 0
  %fat.233 = insertvalue {ptr, ptr} %fat.data.232, ptr @.bnd7, 1
  %a.bounds.234 = extractvalue {ptr, ptr} %fat.233, 1
  %a1.first.addr.235 = getelementptr inbounds i32, ptr %a.bounds.234, i32 0
  %a1.first.236 = load i32, ptr %a1.first.addr.235
  %a1.last.addr.237 = getelementptr inbounds i32, ptr %a.bounds.234, i32 1
  %a1.last.238 = load i32, ptr %a1.last.addr.237
  %a.data.239 = extractvalue {ptr, ptr} %fat.233, 0
  store i8 %t166, ptr %t240
  %fat.data.241 = insertvalue {ptr, ptr} undef, ptr %t240, 0
  %fat.242 = insertvalue {ptr, ptr} %fat.data.241, ptr @.bnd8, 1
  %a.bounds.243 = extractvalue {ptr, ptr} %fat.242, 1
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.243, i32 0
  %a1.first.245 = load i32, ptr %a1.first.addr.244
  %a1.last.addr.246 = getelementptr inbounds i32, ptr %a.bounds.243, i32 1
  %a1.last.247 = load i32, ptr %a1.last.addr.246
  %a.data.248 = extractvalue {ptr, ptr} %fat.242, 0
  store i8 %t171, ptr %t249
  %fat.data.250 = insertvalue {ptr, ptr} undef, ptr %t249, 0
  %fat.251 = insertvalue {ptr, ptr} %fat.data.250, ptr @.bnd9, 1
  %a.bounds.252 = extractvalue {ptr, ptr} %fat.251, 1
  %a1.first.addr.253 = getelementptr inbounds i32, ptr %a.bounds.252, i32 0
  %a1.first.254 = load i32, ptr %a1.first.addr.253
  %a1.last.addr.255 = getelementptr inbounds i32, ptr %a.bounds.252, i32 1
  %a1.last.256 = load i32, ptr %a1.last.addr.255
  %a.data.257 = extractvalue {ptr, ptr} %fat.251, 0
  store i8 %t176, ptr %t258
  %fat.data.259 = insertvalue {ptr, ptr} undef, ptr %t258, 0
  %fat.260 = insertvalue {ptr, ptr} %fat.data.259, ptr @.bnd10, 1
  %a.bounds.261 = extractvalue {ptr, ptr} %fat.260, 1
  %a1.first.addr.262 = getelementptr inbounds i32, ptr %a.bounds.261, i32 0
  %a1.first.263 = load i32, ptr %a1.first.addr.262
  %a1.last.addr.264 = getelementptr inbounds i32, ptr %a.bounds.261, i32 1
  %a1.last.265 = load i32, ptr %a1.last.addr.264
  %a.data.266 = extractvalue {ptr, ptr} %fat.260, 0
  %t267 = sext i32 %a1.first.182 to i64
  %t268 = sext i32 %a1.last.184 to i64
  %t269 = sub i64 %t268, %t267
  %t270 = add i64 %t269, 1
  %t271 = icmp sgt i64 %t267, %t268
  %t272 = select i1 %t271, i64 0, i64 %t270
  %t273 = sext i32 %a1.first.191 to i64
  %t274 = sext i32 %a1.last.193 to i64
  %t275 = sub i64 %t274, %t273
  %t276 = add i64 %t275, 1
  %t277 = icmp sgt i64 %t273, %t274
  %t278 = select i1 %t277, i64 0, i64 %t276
  %t279 = add i64 %t272, %t278
  %t280 = sext i32 %a1.first.200 to i64
  %t281 = sext i32 %a1.last.202 to i64
  %t282 = sub i64 %t281, %t280
  %t283 = add i64 %t282, 1
  %t284 = icmp sgt i64 %t280, %t281
  %t285 = select i1 %t284, i64 0, i64 %t283
  %t286 = add i64 %t279, %t285
  %t287 = sext i32 %a1.first.209 to i64
  %t288 = sext i32 %a1.last.211 to i64
  %t289 = sub i64 %t288, %t287
  %t290 = add i64 %t289, 1
  %t291 = icmp sgt i64 %t287, %t288
  %t292 = select i1 %t291, i64 0, i64 %t290
  %t293 = add i64 %t286, %t292
  %t294 = sext i32 %a1.first.218 to i64
  %t295 = sext i32 %a1.last.220 to i64
  %t296 = sub i64 %t295, %t294
  %t297 = add i64 %t296, 1
  %t298 = icmp sgt i64 %t294, %t295
  %t299 = select i1 %t298, i64 0, i64 %t297
  %t300 = add i64 %t293, %t299
  %t301 = sext i32 %a1.first.227 to i64
  %t302 = sext i32 %a1.last.229 to i64
  %t303 = sub i64 %t302, %t301
  %t304 = add i64 %t303, 1
  %t305 = icmp sgt i64 %t301, %t302
  %t306 = select i1 %t305, i64 0, i64 %t304
  %t307 = add i64 %t300, %t306
  %t308 = sext i32 %a1.first.236 to i64
  %t309 = sext i32 %a1.last.238 to i64
  %t310 = sub i64 %t309, %t308
  %t311 = add i64 %t310, 1
  %t312 = icmp sgt i64 %t308, %t309
  %t313 = select i1 %t312, i64 0, i64 %t311
  %t314 = add i64 %t307, %t313
  %t315 = sext i32 %a1.first.245 to i64
  %t316 = sext i32 %a1.last.247 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = add i64 %t314, %t320
  %t322 = sext i32 %a1.first.254 to i64
  %t323 = sext i32 %a1.last.256 to i64
  %t324 = sub i64 %t323, %t322
  %t325 = add i64 %t324, 1
  %t326 = icmp sgt i64 %t322, %t323
  %t327 = select i1 %t326, i64 0, i64 %t325
  %t328 = add i64 %t321, %t327
  %t329 = sext i32 %a1.first.263 to i64
  %t330 = sext i32 %a1.last.265 to i64
  %t331 = sub i64 %t330, %t329
  %t332 = add i64 %t331, 1
  %t333 = icmp sgt i64 %t329, %t330
  %t334 = select i1 %t333, i64 0, i64 %t332
  %t335 = add i64 %t328, %t334
  %t337 = sext i32 1 to i64
  %t338 = add i64 %t337, %t335
  %t339 = sub i64 %t338, 1  ; low + total_len - 1
  %t340 = icmp ne i64 %t335, 0
  %t342 = sext i32 2147483647 to i64
  %t343 = icmp sgt i64 %t339, %t342
  %t344 = and i1 %t343, %t340  ; upper-bound check (non-null result)
  br i1 %t344, label %L107, label %L108, !prof !0
L107:
  br label %L52  ; catenation result upper bound exceeds index subtype
L108:
  %a.block.bytes = add i64 %t335, 8  ; bounds and elements together
  %a.bounds.346 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.347 = getelementptr i8, ptr %a.bounds.346, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.347, ptr %a.data.185, i64 %t272, i1 false)
  %t348 = getelementptr i8, ptr %a.data.347, i64 %t272
  call void @llvm.memcpy.p0.p0.i64(ptr %t348, ptr %a.data.194, i64 %t278, i1 false)
  %t349 = add i64 %t272, %t278  ; past operand 2
  %t350 = getelementptr i8, ptr %a.data.347, i64 %t349
  call void @llvm.memcpy.p0.p0.i64(ptr %t350, ptr %a.data.203, i64 %t285, i1 false)
  %t351 = add i64 %t349, %t285  ; past operand 3
  %t352 = getelementptr i8, ptr %a.data.347, i64 %t351
  call void @llvm.memcpy.p0.p0.i64(ptr %t352, ptr %a.data.212, i64 %t292, i1 false)
  %t353 = add i64 %t351, %t292  ; past operand 4
  %t354 = getelementptr i8, ptr %a.data.347, i64 %t353
  call void @llvm.memcpy.p0.p0.i64(ptr %t354, ptr %a.data.221, i64 %t299, i1 false)
  %t355 = add i64 %t353, %t299  ; past operand 5
  %t356 = getelementptr i8, ptr %a.data.347, i64 %t355
  call void @llvm.memcpy.p0.p0.i64(ptr %t356, ptr %a.data.230, i64 %t306, i1 false)
  %t357 = add i64 %t355, %t306  ; past operand 6
  %t358 = getelementptr i8, ptr %a.data.347, i64 %t357
  call void @llvm.memcpy.p0.p0.i64(ptr %t358, ptr %a.data.239, i64 %t313, i1 false)
  %t359 = add i64 %t357, %t313  ; past operand 7
  %t360 = getelementptr i8, ptr %a.data.347, i64 %t359
  call void @llvm.memcpy.p0.p0.i64(ptr %t360, ptr %a.data.248, i64 %t320, i1 false)
  %t361 = add i64 %t359, %t320  ; past operand 8
  %t362 = getelementptr i8, ptr %a.data.347, i64 %t361
  call void @llvm.memcpy.p0.p0.i64(ptr %t362, ptr %a.data.257, i64 %t327, i1 false)
  %t363 = add i64 %t361, %t327  ; past operand 9
  %t364 = getelementptr i8, ptr %a.data.347, i64 %t363
  call void @llvm.memcpy.p0.p0.i64(ptr %t364, ptr %a.data.266, i64 %t334, i1 false)
  %t365 = trunc i64 %t339 to i32
  %a1.first.addr.366 = getelementptr inbounds i32, ptr %a.bounds.346, i32 0
  store i32 1, ptr %a1.first.addr.366
  %a1.last.addr.367 = getelementptr inbounds i32, ptr %a.bounds.346, i32 1
  store i32 %t365, ptr %a1.last.addr.367
  %fat.data.368 = insertvalue {ptr, ptr} undef, ptr %a.data.347, 0
  %fat.369 = insertvalue {ptr, ptr} %fat.data.368, ptr %a.bounds.346, 1
  %a.data.371 = extractvalue {ptr, ptr} %fat.369, 0
  %a.bounds.373 = extractvalue {ptr, ptr} %fat.369, 1
  %a1.first.addr.374 = getelementptr inbounds i32, ptr %a.bounds.373, i32 0
  %a1.first.375 = load i32, ptr %a1.first.addr.374
  %a1.last.addr.376 = getelementptr inbounds i32, ptr %a.bounds.373, i32 1
  %a1.last.377 = load i32, ptr %a1.last.addr.376
  %t378 = sext i32 %a1.first.375 to i64
  %t379 = sext i32 %a1.last.377 to i64
  %t380 = sub i64 %t379, %t378
  %t381 = add i64 %t380, 1
  %t382 = icmp sgt i64 %t378, %t379
  %t383 = select i1 %t382, i64 0, i64 %t381
  %t384 = icmp ne i64 %t383, %t119
  br i1 %t384, label %L109, label %L110, !prof !0
L109:
  br label %L52  ; length check failed
L110:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %a.data, i64 %t112  ; &A (component)
  %a.elt.addr.386 = getelementptr inbounds [1 x i8], ptr %a.data.371, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.386, i64 %t119, i1 false)
  ; [sparrow-gzip.adb:61:10]
  ; IF statement
  ; -- evaluate condition
  %t387 = load i32, ptr %padding_s11996, !range !7
  %t388 = add i32 0, 0
  %t389 = icmp sgt i32 %t387, %t388
  %t390 = zext i1 %t389 to i8
  %t391 = icmp ne i8 %t390, 0
  br i1 %t391, label %L112, label %L113  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L112:
  ; [sparrow-gzip.adb:62:13]
  ; ASSIGN indexed/slice :=
  %t392 = load {ptr, ptr}, ptr %output_s11993
  %a.data.393 = extractvalue {ptr, ptr} %t392, 0
  %a.bounds.394 = extractvalue {ptr, ptr} %t392, 1
  %a1.first.addr.395 = getelementptr inbounds i32, ptr %a.bounds.394, i32 0
  %a1.first.396 = load i32, ptr %a1.first.addr.395
  %a1.last.addr.397 = getelementptr inbounds i32, ptr %a.bounds.394, i32 1
  %a1.last.398 = load i32, ptr %a1.last.addr.397
  %t399 = load i32, ptr %head_s11999, !range !8
  %t400 = add i32 0, 10
  %t402 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t399, i32 %t400)
  %t403 = extractvalue {i32, i1} %t402, 0
  %t404 = extractvalue {i32, i1} %t402, 1
  br i1 %t404, label %L114, label %L115, !prof !0
L114:
  br label %L52  ; arithmetic overflow
L115:
  %t405 = load i32, ptr %head_s11999, !range !8
  %t406 = add i32 0, 9
  %t408 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t405, i32 %t406)
  %t409 = extractvalue {i32, i1} %t408, 0
  %t410 = extractvalue {i32, i1} %t408, 1
  br i1 %t410, label %L116, label %L117, !prof !0
L116:
  br label %L52  ; arithmetic overflow
L117:
  %t411 = load i32, ptr %padding_s11996, !range !7
  %t413 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t409, i32 %t411)
  %t414 = extractvalue {i32, i1} %t413, 0
  %t415 = extractvalue {i32, i1} %t413, 1
  br i1 %t415, label %L118, label %L119, !prof !0
L118:
  br label %L52  ; arithmetic overflow
L119:
  %t416 = sext i32 %t403 to i64
  %t417 = sext i32 %t414 to i64
  %t418 = sext i32 %a1.first.396 to i64
  %t419 = sext i32 %a1.last.398 to i64
  %t420 = icmp slt i64 %t416, %t418
  %t421 = icmp sgt i64 %t416, %t419
  %t422 = or i1 %t420, %t421
  %t423 = icmp slt i64 %t417, %t418
  %t424 = or i1 %t422, %t423
  %t425 = icmp sgt i64 %t417, %t419
  %t426 = or i1 %t424, %t425
  %t427 = icmp sle i64 %t416, %t417
  %t428 = and i1 %t426, %t427
  br i1 %t428, label %L120, label %L121, !prof !0
L120:
  br label %L52  ; slice bound outside array
L121:
  %t429 = sub i64 %t416, %t418  ; slice start - array low
  %t430 = sext i64 %t416 to i128
  %t431 = sext i64 %t417 to i128
  %t432 = sub i128 %t431, %t430
  %t433 = add i128 %t432, 1
  %t434 = icmp sgt i128 %t430, %t431
  %t435 = select i1 %t434, i128 0, i128 %t433
  %t436 = trunc i128 %t435 to i64
  %t437 = trunc i64 %t416 to i32
  %t438 = trunc i64 %t417 to i32
  %t439 = sext i32 %t437 to i64
  %t440 = sext i32 %t438 to i64
  %t441 = sub i64 %t440, %t439
  %t442 = add i64 %t441, 1
  %t443 = icmp sgt i64 %t439, %t440
  %t444 = select i1 %t443, i64 0, i64 %t442
  %t445 = mul i64 %t444, 1
  %t446 = icmp slt i64 %t445, 0
  %t447 = select i1 %t446, i64 0, i64 %t445
  %t448 = icmp ugt i64 %t447, 2147483647
  br i1 %t448, label %L122, label %L123, !prof !0
L122:
  br label %L124
L124:
  %t449 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t449)  ; aggregate size exceeds INTEGER range
  unreachable
L123:
  %t450 = call ptr @__ada_sec_stack_alloc(i64 %t447)  ; an actual too large to trust to the stack
  %t452 = icmp sgt i32 %t437, %t438
  br i1 %t452, label %L128, label %L125, !prof !5  ; -> loop.exit / loop.init
L125:
  store i32 %t437, ptr %t451
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L126
L126:
  %t454 = load i32, ptr %t451
  %t455 = sub i32 %t454, %t437
  %t456 = add i8 0, 120
  %t459 = zext i8 %t456 to i32
  %t460 = icmp sge i32 %t459, 0
  %t461 = icmp sle i32 %t459, 255
  %t462 = and i1 %t460, %t461
  br i1 %t462, label %L130, label %L129, !prof !1
L129:
  br label %L52  ; bound check
L130:
  %t463 = getelementptr i8, ptr %t450, i32 %t455
  store i8 %t456, ptr %t463
  br label %L127
L127:
  %t464 = icmp eq i32 %t454, %t438
  br i1 %t464, label %L128, label %L131  ; -> loop.exit / loop.inc
L131:
  %t465 = add nsw i32 %t454, 1
  store i32 %t465, ptr %t451
  br label %L126
L128:
  %a1.first.addr.467 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t437, ptr %a1.first.addr.467
  %a1.last.addr.468 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t438, ptr %a1.last.addr.468
  %fat.data.469 = insertvalue {ptr, ptr} undef, ptr %t450, 0
  %fat.470 = insertvalue {ptr, ptr} %fat.data.469, ptr %a.bounds.slot, 1
  %a.data.472 = extractvalue {ptr, ptr} %fat.470, 0
  %a.bounds.474 = extractvalue {ptr, ptr} %fat.470, 1
  %a1.first.addr.475 = getelementptr inbounds i32, ptr %a.bounds.474, i32 0
  %a1.first.476 = load i32, ptr %a1.first.addr.475
  %a1.last.addr.477 = getelementptr inbounds i32, ptr %a.bounds.474, i32 1
  %a1.last.478 = load i32, ptr %a1.last.addr.477
  %t479 = sext i32 %a1.first.476 to i64
  %t480 = sext i32 %a1.last.478 to i64
  %t481 = sub i64 %t480, %t479
  %t482 = add i64 %t481, 1
  %t483 = icmp sgt i64 %t479, %t480
  %t484 = select i1 %t483, i64 0, i64 %t482
  %t485 = icmp ne i64 %t484, %t436
  br i1 %t485, label %L132, label %L133, !prof !0
L132:
  br label %L52  ; length check failed
L133:
  %a.elt.addr.486 = getelementptr inbounds [1 x i8], ptr %a.data.393, i64 %t429  ; &A (component)
  %a.elt.addr.487 = getelementptr inbounds [1 x i8], ptr %a.data.472, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr.486, ptr %a.elt.addr.487, i64 %t436, i1 false)
  ; [sparrow-gzip.adb:63:13]
  ; ASSIGN indexed/slice :=
  %t488 = load {ptr, ptr}, ptr %output_s11993
  %a.data.489 = extractvalue {ptr, ptr} %t488, 0
  %a.bounds.490 = extractvalue {ptr, ptr} %t488, 1
  %a1.first.addr.491 = getelementptr inbounds i32, ptr %a.bounds.490, i32 0
  %a1.first.492 = load i32, ptr %a1.first.addr.491
  %a1.last.addr.493 = getelementptr inbounds i32, ptr %a.bounds.490, i32 1
  %a1.last.494 = load i32, ptr %a1.last.addr.493
  %t495 = load i32, ptr %head_s11999, !range !8
  %t496 = add i32 0, 10
  %t498 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t495, i32 %t496)
  %t499 = extractvalue {i32, i1} %t498, 0
  %t500 = extractvalue {i32, i1} %t498, 1
  br i1 %t500, label %L134, label %L135, !prof !0
L134:
  br label %L52  ; arithmetic overflow
L135:
  %t501 = load i32, ptr %padding_s11996, !range !7
  %t503 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t499, i32 %t501)
  %t504 = extractvalue {i32, i1} %t503, 0
  %t505 = extractvalue {i32, i1} %t503, 1
  br i1 %t505, label %L136, label %L137, !prof !0
L136:
  br label %L52  ; arithmetic overflow
L137:
  %a.last = sext i32 %t504 to i64
  %t507 = sext i32 %a1.first.492 to i64
  %t508 = sext i32 %a1.last.494 to i64
  %index.offset = sub i64 %a.last, %t507  ; index - first
  %t510 = sub i64 %t508, %t507
  %t511 = add i64 %t510, 1
  %t512 = icmp slt i64 %t511, 1
  %index.room = select i1 %t512, i64 0, i64 %t511  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L138, label %L139, !prof !0
L138:
  br label %L52  ; index check failed
L139:
  %t515 = sext i32 %t504 to i64
  %t516 = sext i32 %a1.first.492 to i64
  %elt.offset = sub nsw i64 %t515, %t516  ; index - A'FIRST
  %a.elt.addr.518 = getelementptr inbounds i8, ptr %a.data.489, i64 %elt.offset  ; &A (I)
  %t520 = add i32 0, 0
  %t521 = icmp slt i32 %t520, 0
  br i1 %t521, label %L142, label %L140, !prof !0
L140:
  %t522 = icmp sgt i32 %t520, 255
  br i1 %t522, label %L142, label %L141, !prof !0
L142:
  br label %L52  ; 'VAL
L141:
  %t523 = trunc i32 %t520 to i8
  ; bound check omitted: the operands confine the value to Char
  store i8 %t523, ptr %a.elt.addr.518  ; assignment
  br label %L111
L113:
  br label %L111
  ; -- END IF
L111:
  ; [sparrow-gzip.adb:65:10]
  ; CALL Compress
  ; apply Compress (procedure)
  %t525 = load {ptr, ptr}, ptr %input_s11992
  %t526 = load {ptr, ptr}, ptr %output_s11993
  %a.data.527 = extractvalue {ptr, ptr} %t526, 0
  %a.bounds.528 = extractvalue {ptr, ptr} %t526, 1
  %a1.first.addr.529 = getelementptr inbounds i32, ptr %a.bounds.528, i32 0
  %a1.first.530 = load i32, ptr %a1.first.addr.529
  %a1.last.addr.531 = getelementptr inbounds i32, ptr %a.bounds.528, i32 1
  %a1.last.532 = load i32, ptr %a1.last.addr.531
  %t533 = load i32, ptr %head_s11999, !range !8
  %t534 = load i32, ptr %head_length_s11997, !range !7
  %t536 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t533, i32 %t534)
  %t537 = extractvalue {i32, i1} %t536, 0
  %t538 = extractvalue {i32, i1} %t536, 1
  br i1 %t538, label %L143, label %L144, !prof !0
L143:
  br label %L52  ; arithmetic overflow
L144:
  %t539 = load i32, ptr %tail_s12000, !range !8
  %t540 = add i32 0, 1
  %t542 = sub nsw i32 %t539, %t540  ; wrapping here is erroneous or impossible
  %t543 = icmp slt i32 %t537, %a1.first.530
  %t544 = icmp sgt i32 %t537, %a1.last.532
  %t545 = or i1 %t543, %t544
  %t546 = icmp slt i32 %t542, %a1.first.530
  %t547 = or i1 %t545, %t546
  %t548 = icmp sgt i32 %t542, %a1.last.532
  %t549 = or i1 %t547, %t548
  %t550 = icmp sle i32 %t537, %t542
  %t551 = and i1 %t549, %t550
  br i1 %t551, label %L145, label %L146, !prof !0
L145:
  br label %L52  ; slice bound outside array
L146:
  %t552 = sub i32 %t537, %a1.first.530  ; slice offset from base
  %slice.data = getelementptr inbounds i8, ptr %a.data.527, i32 %t552  ; &A (slice'FIRST)
  %a1.first.addr.555 = getelementptr inbounds i32, ptr %a.bounds.slot.554, i32 0
  store i32 %t537, ptr %a1.first.addr.555
  %a1.last.addr.556 = getelementptr inbounds i32, ptr %a.bounds.slot.554, i32 1
  store i32 %t542, ptr %a1.last.addr.556
  %fat.data.557 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.558 = insertvalue {ptr, ptr} %fat.data.557, ptr %a.bounds.slot.554, 1
  store {ptr, ptr} %fat.558, ptr %t559
  %t562 = load i32, ptr %data_last_s11998
  store i32 %t562, ptr %t561  ; copy-in
  %t565 = load i8, ptr %fits_s11995
  store i8 %t565, ptr %t564  ; copy-in
  call void @sparrow__deflate__compress_s2626417780(ptr %work_s11991, {ptr, ptr} %t525, ptr %t559, ptr %t561, ptr %t564)
  %t566 = load i32, ptr %t561  ; copy-out
  %t569 = icmp sge i32 %t566, 0
  %t570 = icmp sle i32 %t566, 2147483647
  %t571 = and i1 %t569, %t570
  br i1 %t571, label %L148, label %L147, !prof !1
L147:
  br label %L52  ; bound check
L148:
  store i32 %t566, ptr %data_last_s11998  ; OUT param copy-back
  %t572 = load i8, ptr %t564  ; copy-out
  %t575 = sext i8 %t572 to i32
  %t576 = icmp sge i32 %t575, 0
  %t577 = icmp sle i32 %t575, 1
  %t578 = and i1 %t576, %t577
  br i1 %t578, label %L150, label %L149, !prof !1
L149:
  br label %L52  ; bound check
L150:
  store i8 %t572, ptr %fits_s11995  ; OUT param copy-back
  ; [sparrow-gzip.adb:66:10]
  ; IF statement
  ; -- evaluate condition
  %t579 = load i8, ptr %fits_s11995
  %t581 = icmp ne i8 %t579, 0
  %t582 = xor i1 %t581, 1
  %t580 = zext i1 %t582 to i8
  %t583 = icmp ne i8 %t580, 0
  br i1 %t583, label %L152, label %L153  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L152:
  ; [sparrow-gzip.adb:67:13]
  ; RETURN from Compress
  %ss.mark.held.584 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.584)  ; leaving every secondary stack master
  ret void
L153:
  br label %L151
  ; -- END IF
L151:
  ; [sparrow-gzip.adb:69:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-gzip.adb:70:13]
  ; CONST Check : i32
  ; apply Crc_32 (function)
  %t585 = load {ptr, ptr}, ptr %input_s11992
  %t586 = add i32 0, 0
  %t587 = call i32 @sparrow__gzip__crc_32_s3605693149({ptr, ptr} %t585, i32 %t586)
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t587, ptr %check_s12001
  ; [sparrow-gzip.adb:71:13]
  ; CONST Size : i32
  ; apply Unsigned_32 (type conversion)
  %t589 = load {ptr, ptr}, ptr %input_s11992
  %a.bounds.590 = extractvalue {ptr, ptr} %t589, 1
  %a1.first.addr.591 = getelementptr inbounds i32, ptr %a.bounds.590, i32 0
  %a1.first.592 = load i32, ptr %a1.first.addr.591
  %a1.last.addr.593 = getelementptr inbounds i32, ptr %a.bounds.590, i32 1
  %a1.last.594 = load i32, ptr %a1.last.addr.593
  %t595 = sext i32 %a1.first.592 to i64
  %t596 = sext i32 %a1.last.594 to i64
  %t597 = sub i64 %t596, %t595
  %t598 = add i64 %t597, 1
  %t599 = icmp sgt i64 %t595, %t596
  %t600 = select i1 %t599, i64 0, i64 %t598
  %t601 = add i64 0, 4294967296
  %t602 = and i64 %t600, 4294967295  ; mod a power of two
  %t605 = zext i32 0 to i64
  %t606 = zext i32 4294967295 to i64
  %t607 = icmp uge i64 %t602, %t605
  %t608 = icmp sge i64 %t602, 0
  %t609 = and i1 %t608, %t607
  %t610 = icmp ule i64 %t602, %t606
  %t611 = and i1 %t609, %t610
  br i1 %t611, label %L155, label %L154, !prof !1
L154:
  br label %L52  ; bound check
L155:
  %t612 = trunc i64 %t602 to i32
  ; bound check omitted: the operands confine the value to Unsigned_32
  store i32 %t612, ptr %size_s12002
  ; [sparrow-gzip.adb:73:13]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t613 = add i32 0, 0
  %t614 = add i32 0, 3
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t613, %t614
  br i1 %Index.range.null, label %L159, label %L156, !prof !5  ; -> loop.exit / loop.init
L156:
  store i32 %t613, ptr %index_s12003
  %iteration.mark.616 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L157
L157:
  %t617 = load i32, ptr %index_s12003
  ; [sparrow-gzip.adb:74:16]
  ; ASSIGN indexed/slice :=
  %t618 = load {ptr, ptr}, ptr %output_s11993
  %a.data.619 = extractvalue {ptr, ptr} %t618, 0
  %a.bounds.620 = extractvalue {ptr, ptr} %t618, 1
  %a1.first.addr.621 = getelementptr inbounds i32, ptr %a.bounds.620, i32 0
  %a1.first.622 = load i32, ptr %a1.first.addr.621
  %a1.last.addr.623 = getelementptr inbounds i32, ptr %a.bounds.620, i32 1
  %a1.last.624 = load i32, ptr %a1.last.addr.623
  %t625 = load i32, ptr %data_last_s11998
  %t626 = add i32 0, 1
  %t628 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t625, i32 %t626)
  %t629 = extractvalue {i32, i1} %t628, 0
  %t630 = extractvalue {i32, i1} %t628, 1
  br i1 %t630, label %L160, label %L161, !prof !0
L160:
  br label %L52  ; arithmetic overflow
L161:
  %t631 = load i32, ptr %index_s12003, !range !9
  %t633 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t629, i32 %t631)
  %t634 = extractvalue {i32, i1} %t633, 0
  %t635 = extractvalue {i32, i1} %t633, 1
  br i1 %t635, label %L162, label %L163, !prof !0
L162:
  br label %L52  ; arithmetic overflow
L163:
  %a.last.636 = sext i32 %t634 to i64
  %t637 = sext i32 %a1.first.622 to i64
  %t638 = sext i32 %a1.last.624 to i64
  %index.offset.639 = sub i64 %a.last.636, %t637  ; index - first
  %t640 = sub i64 %t638, %t637
  %t641 = add i64 %t640, 1
  %t642 = icmp slt i64 %t641, 1
  %index.room.643 = select i1 %t642, i64 0, i64 %t641  ; the elements
  %index.outside.644 = icmp uge i64 %index.offset.639, %index.room.643
  br i1 %index.outside.644, label %L164, label %L165, !prof !0
L164:
  br label %L52  ; index check failed
L165:
  %t645 = sext i32 %t634 to i64
  %t646 = sext i32 %a1.first.622 to i64
  %elt.offset.647 = sub nsw i64 %t645, %t646  ; index - A'FIRST
  %a.elt.addr.648 = getelementptr inbounds i8, ptr %a.data.619, i64 %elt.offset.647  ; &A (I)
  ; apply Shift_Right (function)
  %t650 = load i32, ptr %check_s12001
  %t651 = add i32 0, 8
  %t652 = load i32, ptr %index_s12003, !range !9
  %t654 = mul nsw i32 %t651, %t652  ; wrapping here is erroneous or impossible
  %t657 = icmp sge i32 %t654, 0
  %t658 = icmp sle i32 %t654, 2147483647
  %t659 = and i1 %t657, %t658
  br i1 %t659, label %L167, label %L166, !prof !1
L166:
  br label %L52  ; bound check
L167:
  %t660 = call i32 @interfaces__shift_right_s3803206274(i32 %t650, i32 %t654)
  %t661 = add i32 0, 255
  %t662 = and i32 %t660, %t661
  %t663 = icmp ult i32 %t662, 0
  br i1 %t663, label %L170, label %L168, !prof !0
L168:
  %t664 = icmp ugt i32 %t662, 255
  br i1 %t664, label %L170, label %L169, !prof !0
L170:
  br label %L52  ; 'VAL
L169:
  %t665 = trunc i32 %t662 to i8
  %t668 = zext i8 %t665 to i32
  %t669 = icmp sge i32 %t668, 0
  %t670 = icmp sle i32 %t668, 255
  %t671 = and i1 %t669, %t670
  br i1 %t671, label %L172, label %L171, !prof !1
L171:
  br label %L52  ; bound check
L172:
  store i8 %t665, ptr %a.elt.addr.648  ; assignment
  ; [sparrow-gzip.adb:75:16]
  ; ASSIGN indexed/slice :=
  %t672 = load {ptr, ptr}, ptr %output_s11993
  %a.data.673 = extractvalue {ptr, ptr} %t672, 0
  %a.bounds.674 = extractvalue {ptr, ptr} %t672, 1
  %a1.first.addr.675 = getelementptr inbounds i32, ptr %a.bounds.674, i32 0
  %a1.first.676 = load i32, ptr %a1.first.addr.675
  %a1.last.addr.677 = getelementptr inbounds i32, ptr %a.bounds.674, i32 1
  %a1.last.678 = load i32, ptr %a1.last.addr.677
  %t679 = load i32, ptr %data_last_s11998
  %t680 = add i32 0, 5
  %t682 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t679, i32 %t680)
  %t683 = extractvalue {i32, i1} %t682, 0
  %t684 = extractvalue {i32, i1} %t682, 1
  br i1 %t684, label %L173, label %L174, !prof !0
L173:
  br label %L52  ; arithmetic overflow
L174:
  %t685 = load i32, ptr %index_s12003, !range !9
  %t687 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t683, i32 %t685)
  %t688 = extractvalue {i32, i1} %t687, 0
  %t689 = extractvalue {i32, i1} %t687, 1
  br i1 %t689, label %L175, label %L176, !prof !0
L175:
  br label %L52  ; arithmetic overflow
L176:
  %a.last.690 = sext i32 %t688 to i64
  %t691 = sext i32 %a1.first.676 to i64
  %t692 = sext i32 %a1.last.678 to i64
  %index.offset.693 = sub i64 %a.last.690, %t691  ; index - first
  %t694 = sub i64 %t692, %t691
  %t695 = add i64 %t694, 1
  %t696 = icmp slt i64 %t695, 1
  %index.room.697 = select i1 %t696, i64 0, i64 %t695  ; the elements
  %index.outside.698 = icmp uge i64 %index.offset.693, %index.room.697
  br i1 %index.outside.698, label %L177, label %L178, !prof !0
L177:
  br label %L52  ; index check failed
L178:
  %t699 = sext i32 %t688 to i64
  %t700 = sext i32 %a1.first.676 to i64
  %elt.offset.701 = sub nsw i64 %t699, %t700  ; index - A'FIRST
  %a.elt.addr.702 = getelementptr inbounds i8, ptr %a.data.673, i64 %elt.offset.701  ; &A (I)
  ; apply Shift_Right (function)
  %t704 = load i32, ptr %size_s12002
  %t705 = add i32 0, 8
  %t706 = load i32, ptr %index_s12003, !range !9
  %t708 = mul nsw i32 %t705, %t706  ; wrapping here is erroneous or impossible
  %t711 = icmp sge i32 %t708, 0
  %t712 = icmp sle i32 %t708, 2147483647
  %t713 = and i1 %t711, %t712
  br i1 %t713, label %L180, label %L179, !prof !1
L179:
  br label %L52  ; bound check
L180:
  %t714 = call i32 @interfaces__shift_right_s3803206274(i32 %t704, i32 %t708)
  %t715 = add i32 0, 255
  %t716 = and i32 %t714, %t715
  %t717 = icmp ult i32 %t716, 0
  br i1 %t717, label %L183, label %L181, !prof !0
L181:
  %t718 = icmp ugt i32 %t716, 255
  br i1 %t718, label %L183, label %L182, !prof !0
L183:
  br label %L52  ; 'VAL
L182:
  %t719 = trunc i32 %t716 to i8
  %t722 = zext i8 %t719 to i32
  %t723 = icmp sge i32 %t722, 0
  %t724 = icmp sle i32 %t722, 255
  %t725 = and i1 %t723, %t724
  br i1 %t725, label %L185, label %L184, !prof !1
L184:
  br label %L52  ; bound check
L185:
  store i8 %t719, ptr %a.elt.addr.702  ; assignment
  br label %L158
L158:
  %Index.at.last = icmp eq i32 %t617, %t614
  br i1 %Index.at.last, label %L159, label %L186  ; -> loop.exit / loop.inc
L186:
  %t727 = add nsw i32 %t617, 1
  store i32 %t727, ptr %index_s12003
  br label %L157
L159:
  ; [sparrow-gzip.adb:77:13]
  ; ASSIGN Last :=
  %t728 = load i32, ptr %data_last_s11998
  %t729 = add i32 0, 8
  %t731 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t728, i32 %t729)
  %t732 = extractvalue {i32, i1} %t731, 0
  %t733 = extractvalue {i32, i1} %t731, 1
  br i1 %t733, label %L187, label %L188, !prof !0
L187:
  br label %L52  ; arithmetic overflow
L188:
  %t737 = icmp sge i32 %t732, 0
  %t738 = icmp sle i32 %t732, 2147483647
  %t739 = and i1 %t737, %t738
  br i1 %t739, label %L190, label %L189, !prof !1
L189:
  br label %L52  ; bound check
L190:
  store i32 %t732, ptr %last_s11994  ; assignment
  %ss.mark.held.740 = load { ptr, i64, i64 }, ptr %ss.mark.68
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.740)  ; secondary stack master left
  %ss.mark.held.741 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.741)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__gzip___elab() {
entry:
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L192, label %L191, !prof !1  ; stack extent probe
L191:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L192
L192:
  ; elaborate Table
  %t6 = getelementptr i8, ptr @sparrow__gzip__table, i64 0
  %t7 = call ptr @sparrow__gzip__make_table_s3465649877()
  %t10 = zext i8 0 to i32
  %t11 = zext i8 255 to i32
  %t12 = sub i32 %t11, %t10
  %t13 = add i32 %t12, 1
  %t14 = icmp sgt i32 %t10, %t11
  %t15 = select i1 %t14, i32 0, i32 %t13
  %t16 = sext i32 %t15 to i64
  %t19 = zext i8 0 to i32
  %t20 = zext i8 255 to i32
  %t21 = sub i32 %t20, %t19
  %t22 = add i32 %t21, 1
  %t23 = icmp sgt i32 %t19, %t20
  %t24 = select i1 %t23, i32 0, i32 %t22
  %t25 = sext i32 %t24 to i64
  %t26 = zext i8 0 to i32
  %t27 = zext i8 255 to i32
  %t28 = sub i32 %t27, %t26
  %t29 = add i32 %t28, 1
  %t30 = icmp sgt i32 %t26, %t27
  %t31 = select i1 %t30, i32 0, i32 %t29
  %t32 = sext i32 %t31 to i64
  %t33 = zext i8 0 to i32
  %t34 = zext i8 255 to i32
  %t35 = sub i32 %t34, %t33
  %t36 = add i32 %t35, 1
  %t37 = icmp sgt i32 %t33, %t34
  %t38 = select i1 %t37, i32 0, i32 %t36
  %t39 = sext i32 %t38 to i64
  %t40 = icmp ne i64 %t32, 0
  %t41 = icmp ne i64 %t16, 0
  %t42 = or i1 %t40, %t41
  %t43 = icmp ne i64 %t25, %t39
  %t44 = and i1 %t43, %t42
  br i1 %t44, label %L193, label %L194, !prof !0
L193:
  br label %L195
L195:
  %t45 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t45)  ; length check failed
  unreachable
L194:
  call void @llvm.memmove.p0.p0.i64(ptr %t6, ptr %t7, i64 1024, i1 false)
  store i1 true, ptr @sparrow__gzip__crc_32_s3605693149.elab  ; Crc_32 body elaborated
  store i1 true, ptr @sparrow__gzip__compress_s3769884093.elab  ; Compress body elaborated
  store i1 true, ptr @sparrow__gzip.elab  ; Gzip body elaborated
  ret void
}


; String constants
@sparrow__gzip.elab = linkonce_odr global i1 false
@sparrow__gzip__compress_s3769884093.elab = linkonce_odr global i1 false
@sparrow__gzip__crc_32_s3605693149.elab = linkonce_odr global i1 false
@sparrow__gzip__make_table_s3465649877.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd4 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L617, label %L616, !prof !1  ; stack extent probe
L616:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L617
L617:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L619, label %L618, !prof !1
L618:
  br label %L620
L620:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L619:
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
  %t5 = load i32, ptr %amount_s11916, !range !7
  %t6 = add i32 0, 32
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L706, label %L707  ; IF expression condition
L706:
  %t10 = add i32 0, 0
  br label %L708
L708:
  br label %L705
L707:
  %t11 = load i32, ptr %value_s11915
  %t12 = add i32 0, 2
  %t13 = load i32, ptr %amount_s11916, !range !7
  %t15 = sext i32 %t12 to i64
  %t16 = sext i32 %t13 to i64
  %t17 = icmp slt i64 %t16, 0
  br i1 %t17, label %L710, label %L709, !prof !0
L710:
  br label %L711
L711:
  %t18 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t18)  ; negative exponent
  unreachable
L709:
  %t19 = icmp ult i64 %t16, 64
  %t20 = shl i64 1, %t16  ; 2 ** N
  %t21 = select i1 %t19, i64 %t20, i64 0
  %t22 = and i64 %t21, 4294967295  ; wrap at the modulus
  %t23 = trunc i64 %t22 to i32
  %t25 = icmp eq i32 %t23, 0
  br i1 %t25, label %L712, label %L713, !prof !0
L712:
  br label %L711  ; division by zero
L713:
  %t24 = udiv i32 %t11, %t23
  br label %L714
L714:
  br label %L705
L705:
  %t26 = phi i32 [ %t10, %L708 ], [ %t24, %L714 ]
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
declare void @sparrow__deflate__compress_s2626417780(ptr nonnull dereferenceable(262144), {ptr, ptr}, ptr nonnull, ptr nonnull dereferenceable(4), ptr nonnull dereferenceable(1))  ; SEPARATE-boundary callee
!7 = !{i32 0, i32 -2147483648}
!8 = !{i32 1, i32 -2147483648}
!9 = !{i32 0, i32 4}
!10 = !{i8 0, i8 2}
!11 = !{i8 0, i8 3}
