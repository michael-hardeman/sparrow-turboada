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

  ; [sparrow-valkey_protocol.ads:11:4]
  ; CONST Max_Elements : i32
  ; [sparrow-valkey_protocol.ads:12:4]
  ; CONST Max_Bulk_Length : i32
  ; [sparrow-valkey_protocol.adb:5:4]
  ; CONST CRLF : {ptr, ptr}
@sparrow__valkey_protocol__crlf.data = linkonce_odr global [2 x i8] zeroinitializer
@sparrow__valkey_protocol__crlf.bounds = linkonce_odr constant { i32, i32 } { i32 1, i32 2 }
@sparrow__valkey_protocol__crlf = linkonce_odr constant {ptr, ptr} { ptr @sparrow__valkey_protocol__crlf.data, ptr @sparrow__valkey_protocol__crlf.bounds }

; ============================================================
; FUNCTION Line_End
  ; [sparrow-valkey_protocol.adb:8:4]
; ============================================================
define i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12080 = alloca {ptr, ptr}
  %from_s12081 = alloca i32
  %index_s12082 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %data_s12080
  store i32 %p1, ptr %from_s12081
  ; [sparrow-valkey_protocol.adb:10:7]
  ; IF statement
  ; -- evaluate condition
  %t5 = load i32, ptr %from_s12081, !range !7
  %t7 = load {ptr, ptr}, ptr %data_s12080
  %a.bounds = extractvalue {ptr, ptr} %t7, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t11 = icmp sgt i32 %t5, %a1.last
  %t12 = zext i1 %t11 to i8
  %t13 = icmp ne i8 %t12, 0
  br i1 %t13, label %L4, label %L5  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L4:
  ; [sparrow-valkey_protocol.adb:11:10]
  ; RETURN from Line_End
  %t14 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t14
L5:
  br label %L3
  ; -- END IF
L3:
  ; [sparrow-valkey_protocol.adb:13:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t15 = load i32, ptr %from_s12081, !range !7
  %t17 = load {ptr, ptr}, ptr %data_s12080
  %a.bounds.18 = extractvalue {ptr, ptr} %t17, 1
  %a1.last.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.20 = load i32, ptr %a1.last.addr.19
  %t21 = add i32 0, 1
  %t23 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.20, i32 %t21)
  %t24 = extractvalue {i32, i1} %t23, 0
  %t25 = extractvalue {i32, i1} %t23, 1
  br i1 %t25, label %L6, label %L7, !prof !0
L6:
  br label %L8
L8:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; arithmetic overflow
  unreachable
L7:
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t15, %t24
  br i1 %Index.range.null, label %L12, label %L9, !prof !5  ; -> loop.exit / loop.init
L9:
  store i32 %t15, ptr %index_s12082
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L10
L10:
  %t29 = load i32, ptr %index_s12082
  ; [sparrow-valkey_protocol.adb:14:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t30 = load {ptr, ptr}, ptr %data_s12080
  %a.data = extractvalue {ptr, ptr} %t30, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t30, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %t37 = load i32, ptr %index_s12082, !range !7
  %a.last = sext i32 %t37 to i64
  %t39 = sext i32 %a1.first to i64
  %t40 = sext i32 %a1.last.36 to i64
  %index.offset = sub i64 %a.last, %t39  ; index - first
  %t42 = sub i64 %t40, %t39
  %t43 = add i64 %t42, 1
  %t44 = icmp slt i64 %t43, 1
  %index.room = select i1 %t44, i64 0, i64 %t43  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L14, label %L15, !prof !0
L14:
  br label %L8  ; index check failed
L15:
  %t47 = sext i32 %t37 to i64
  %t48 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t47, %t48  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t53 = icmp eq i8 %a.elt, 13
  %t54 = zext i1 %t53 to i8
  %t55 = icmp ne i8 %t54, 0
  br label %Landthen_check18
Landthen_check18:
  br i1 %t55, label %Landthen_right16, label %Landthen_done17
Landthen_right16:
  ; apply Data (symbol)
  %t56 = load {ptr, ptr}, ptr %data_s12080
  %a.data.57 = extractvalue {ptr, ptr} %t56, 0
  %a.bounds.58 = extractvalue {ptr, ptr} %t56, 1
  %a1.first.addr.59 = getelementptr inbounds i32, ptr %a.bounds.58, i32 0
  %a1.first.60 = load i32, ptr %a1.first.addr.59
  %a1.last.addr.61 = getelementptr inbounds i32, ptr %a.bounds.58, i32 1
  %a1.last.62 = load i32, ptr %a1.last.addr.61
  %t63 = load i32, ptr %index_s12082, !range !7
  %t64 = add i32 0, 1
  %t66 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t63, i32 %t64)
  %t67 = extractvalue {i32, i1} %t66, 0
  %t68 = extractvalue {i32, i1} %t66, 1
  br i1 %t68, label %L19, label %L20, !prof !0
L19:
  br label %L8  ; arithmetic overflow
L20:
  %a.last.69 = sext i32 %t67 to i64
  %t70 = sext i32 %a1.first.60 to i64
  %t71 = sext i32 %a1.last.62 to i64
  %index.offset.72 = sub i64 %a.last.69, %t70  ; index - first
  %t73 = sub i64 %t71, %t70
  %t74 = add i64 %t73, 1
  %t75 = icmp slt i64 %t74, 1
  %index.room.76 = select i1 %t75, i64 0, i64 %t74  ; the elements
  %index.outside.77 = icmp uge i64 %index.offset.72, %index.room.76
  br i1 %index.outside.77, label %L21, label %L22, !prof !0
L21:
  br label %L8  ; index check failed
L22:
  %t78 = sext i32 %t67 to i64
  %t79 = sext i32 %a1.first.60 to i64
  %elt.offset.80 = sub nsw i64 %t78, %t79  ; index - A'FIRST
  %a.elt.addr.81 = getelementptr inbounds i8, ptr %a.data.57, i64 %elt.offset.80  ; &A (I)
  %a.elt.82 = load i8, ptr %a.elt.addr.81  ; A (I)
  %t84 = icmp eq i8 %a.elt.82, 10
  %t85 = zext i1 %t84 to i8
  %t86 = icmp ne i8 %t85, 0
  br label %Landthen_merge23
Landthen_merge23:
  br label %Landthen_done17
Landthen_done17:
  %t87 = phi i1 [ false, %Landthen_check18 ], [ %t86, %Landthen_merge23 ]
  %t88 = zext i1 %t87 to i8
  %t89 = icmp ne i8 %t88, 0
  br i1 %t89, label %L24, label %L25  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L24:
  ; [sparrow-valkey_protocol.adb:15:13]
  ; RETURN from Line_End
  %t90 = load i32, ptr %index_s12082, !range !7
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t90
L25:
  br label %L13
  ; -- END IF
L13:
  br label %L11
L11:
  %Index.at.last = icmp eq i32 %t29, %t24
  br i1 %Index.at.last, label %L12, label %L26  ; -> loop.exit / loop.inc
L26:
  %t92 = add nsw i32 %t29, 1
  store i32 %t92, ptr %index_s12082
  br label %L10
L12:
  ; [sparrow-valkey_protocol.adb:18:7]
  ; RETURN from Line_End
  %t93 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  ret i32 %t93
}


; ============================================================
; FUNCTION Number_Of
  ; [sparrow-valkey_protocol.adb:29:4]
; ============================================================
define ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %p0) {
entry:
  %text_s12086 = alloca {ptr, ptr}
  %negative_s12087 = alloca i8, align 4
  %first_s12088 = alloca i32
  %value_s12089 = alloca i64
  %index_s12090 = alloca i32  ; loop parameter
  store {ptr, ptr} %p0, ptr %text_s12086
  ; [sparrow-valkey_protocol.adb:31:7]
  ; CONST Negative : i8
  %t6 = load {ptr, ptr}, ptr %text_s12086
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
  br label %Landthen_check31
Landthen_check31:
  br i1 %t22, label %Landthen_right29, label %Landthen_done30
Landthen_right29:
  ; apply Text (symbol)
  %t23 = load {ptr, ptr}, ptr %text_s12086
  %a.data = extractvalue {ptr, ptr} %t23, 0
  %a.bounds.25 = extractvalue {ptr, ptr} %t23, 1
  %a1.first.addr.26 = getelementptr inbounds i32, ptr %a.bounds.25, i32 0
  %a1.first.27 = load i32, ptr %a1.first.addr.26
  %a1.last.addr.28 = getelementptr inbounds i32, ptr %a.bounds.25, i32 1
  %a1.last.29 = load i32, ptr %a1.last.addr.28
  %t31 = load {ptr, ptr}, ptr %text_s12086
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
  br i1 %index.outside, label %L32, label %L33, !prof !0
L32:
  br label %L34
L34:
  %t44 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t44)  ; index check failed
  unreachable
L33:
  %t45 = sext i32 %a1.first.34 to i64
  %t46 = sext i32 %a1.first.27 to i64
  %elt.offset = sub nsw i64 %t45, %t46  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t50 = add i8 0, 45
  %t51 = icmp eq i8 %a.elt, %t50
  %t52 = zext i1 %t51 to i8
  %t53 = icmp ne i8 %t52, 0
  br label %Landthen_merge35
Landthen_merge35:
  br label %Landthen_done30
Landthen_done30:
  %t54 = phi i1 [ false, %Landthen_check31 ], [ %t53, %Landthen_merge35 ]
  %t55 = zext i1 %t54 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 %t55, ptr %negative_s12087
  ; [sparrow-valkey_protocol.adb:32:7]
  ; CONST First : i32
  ; [sparrow-valkey_protocol.adb:32:39]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t56 = load i8, ptr %negative_s12087, !range !8
  %t57 = icmp ne i8 %t56, 0
  br i1 %t57, label %L37, label %L38  ; IF expression condition
L37:
  %t59 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.60 = extractvalue {ptr, ptr} %t59, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %t63 = add i32 0, 1
  %t65 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.62, i32 %t63)
  %t66 = extractvalue {i32, i1} %t65, 0
  %t67 = extractvalue {i32, i1} %t65, 1
  br i1 %t67, label %L39, label %L40, !prof !0
L39:
  br label %L34  ; arithmetic overflow
L40:
  br label %L41
L41:
  br label %L36
L38:
  %t69 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.70 = extractvalue {ptr, ptr} %t69, 1
  %a1.first.addr.71 = getelementptr inbounds i32, ptr %a.bounds.70, i32 0
  %a1.first.72 = load i32, ptr %a1.first.addr.71
  br label %L42
L42:
  br label %L36
L36:
  %t73 = phi i32 [ %t66, %L41 ], [ %a1.first.72, %L42 ]
  store i32 %t73, ptr %first_s12088
  ; [sparrow-valkey_protocol.adb:33:7]
  ; VAR Value : i64
  %t74 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t75 = sext i32 %t74 to i64
  store i64 %t75, ptr %value_s12089
  ; [sparrow-valkey_protocol.adb:35:7]
  ; IF statement
  ; -- evaluate condition
  %t77 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.78 = extractvalue {ptr, ptr} %t77, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %t83 = sext i32 %a1.first.80 to i64
  %t84 = sext i32 %a1.last.82 to i64
  %t85 = sub i64 %t84, %t83
  %t86 = add i64 %t85, 1
  %t87 = icmp sgt i64 %t83, %t84
  %t88 = select i1 %t87, i64 0, i64 %t86
  %t89 = add i32 0, 0
  %t91 = sext i32 %t89 to i64
  %t90 = icmp eq i64 %t88, %t91
  %t92 = zext i1 %t90 to i8
  %t93 = icmp ne i8 %t92, 0
  br label %Lorelse_check46
Lorelse_check46:
  br i1 %t93, label %Lorelse_done45, label %Lorelse_right44
Lorelse_right44:
  %t94 = load i32, ptr %first_s12088, !range !9
  %t96 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.97 = extractvalue {ptr, ptr} %t96, 1
  %a1.last.addr.98 = getelementptr inbounds i32, ptr %a.bounds.97, i32 1
  %a1.last.99 = load i32, ptr %a1.last.addr.98
  %t100 = icmp sgt i32 %t94, %a1.last.99
  %t101 = zext i1 %t100 to i8
  %t102 = icmp ne i8 %t101, 0
  br label %Lorelse_merge47
Lorelse_merge47:
  br label %Lorelse_done45
Lorelse_done45:
  %t103 = phi i1 [ true, %Lorelse_check46 ], [ %t102, %Lorelse_merge47 ]
  %t104 = zext i1 %t103 to i8
  %t105 = icmp ne i8 %t104, 0
  br label %Lorelse_check50
Lorelse_check50:
  br i1 %t105, label %Lorelse_done49, label %Lorelse_right48
Lorelse_right48:
  %t107 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.108 = extractvalue {ptr, ptr} %t107, 1
  %a1.last.addr.109 = getelementptr inbounds i32, ptr %a.bounds.108, i32 1
  %a1.last.110 = load i32, ptr %a1.last.addr.109
  %t111 = load i32, ptr %first_s12088, !range !9
  %t113 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.110, i32 %t111)
  %t114 = extractvalue {i32, i1} %t113, 0
  %t115 = extractvalue {i32, i1} %t113, 1
  br i1 %t115, label %L51, label %L52, !prof !0
L51:
  br label %L34  ; arithmetic overflow
L52:
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t114, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L53, label %L54, !prof !0
L53:
  br label %L34  ; arithmetic overflow
L54:
  %t121 = add i32 0, 18
  %t122 = icmp sgt i32 %t119, %t121
  %t123 = zext i1 %t122 to i8
  %t124 = icmp ne i8 %t123, 0
  br label %Lorelse_merge55
Lorelse_merge55:
  br label %Lorelse_done49
Lorelse_done49:
  %t125 = phi i1 [ true, %Lorelse_check50 ], [ %t124, %Lorelse_merge55 ]
  %t126 = zext i1 %t125 to i8
  %t127 = icmp ne i8 %t126, 0
  br i1 %t127, label %L56, label %L57  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L56:
  ; [sparrow-valkey_protocol.adb:36:10]
  ; RETURN from Number_Of
  %t128 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t129 = getelementptr i8, ptr %t128, i64 0  ; field
  store i8 0, ptr %t129
  ret ptr %t128
L57:
  br label %L43
  ; -- END IF
L43:
  ; [sparrow-valkey_protocol.adb:38:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t131 = load i32, ptr %first_s12088, !range !9
  %t133 = load {ptr, ptr}, ptr %text_s12086
  %a.bounds.134 = extractvalue {ptr, ptr} %t133, 1
  %a1.last.addr.135 = getelementptr inbounds i32, ptr %a.bounds.134, i32 1
  %a1.last.136 = load i32, ptr %a1.last.addr.135
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t131, %a1.last.136
  br i1 %Index.range.null, label %L61, label %L58, !prof !5  ; -> loop.exit / loop.init
L58:
  store i32 %t131, ptr %index_s12090
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L59
L59:
  %t139 = load i32, ptr %index_s12090
  ; [sparrow-valkey_protocol.adb:39:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t140 = load {ptr, ptr}, ptr %text_s12086
  %a.data.141 = extractvalue {ptr, ptr} %t140, 0
  %a.bounds.142 = extractvalue {ptr, ptr} %t140, 1
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 0
  %a1.first.144 = load i32, ptr %a1.first.addr.143
  %a1.last.addr.145 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.146 = load i32, ptr %a1.last.addr.145
  %t147 = load i32, ptr %index_s12090, !range !9
  %a.last.148 = sext i32 %t147 to i64
  %t149 = sext i32 %a1.first.144 to i64
  %t150 = sext i32 %a1.last.146 to i64
  %index.offset.151 = sub i64 %a.last.148, %t149  ; index - first
  %t152 = sub i64 %t150, %t149
  %t153 = add i64 %t152, 1
  %t154 = icmp slt i64 %t153, 1
  %index.room.155 = select i1 %t154, i64 0, i64 %t153  ; the elements
  %index.outside.156 = icmp uge i64 %index.offset.151, %index.room.155
  br i1 %index.outside.156, label %L63, label %L64, !prof !0
L63:
  br label %L34  ; index check failed
L64:
  %t157 = sext i32 %t147 to i64
  %t158 = sext i32 %a1.first.144 to i64
  %elt.offset.159 = sub nsw i64 %t157, %t158  ; index - A'FIRST
  %a.elt.addr.160 = getelementptr inbounds i8, ptr %a.data.141, i64 %elt.offset.159  ; &A (I)
  %a.elt.161 = load i8, ptr %a.elt.addr.160  ; A (I)
  %t162 = add i8 0, 48
  %t163 = add i8 0, 57
  %t164 = zext i8 %a.elt.161 to i32
  %t165 = zext i8 %t162 to i32
  %t166 = zext i8 %t163 to i32
  %t167 = icmp sge i32 %t164, %t165
  %t168 = icmp sle i32 %t164, %t166
  %t169 = and i1 %t167, %t168
  %t170 = xor i1 %t169, 1
  %t171 = zext i1 %t170 to i8
  %t172 = icmp ne i8 %t171, 0
  br label %Lorelse_check67
Lorelse_check67:
  br i1 %t172, label %Lorelse_done66, label %Lorelse_right65
Lorelse_right65:
  %t173 = load i64, ptr %value_s12089
  %t174 = add i64 0, 9223372036854775807  ; Last'LAST
  %t175 = add i32 0, 9
  %t177 = sext i32 %t175 to i64
  %t178 = sub nsw i64 %t174, %t177  ; wrapping here is erroneous or impossible
  %t179 = add i32 0, 10
  %t181 = sext i32 %t179 to i64
  %t180 = udiv i64 %t178, %t181
  %t182 = icmp sgt i64 %t173, %t180
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Lorelse_merge68
Lorelse_merge68:
  br label %Lorelse_done66
Lorelse_done66:
  %t185 = phi i1 [ true, %Lorelse_check67 ], [ %t184, %Lorelse_merge68 ]
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br i1 %t187, label %L69, label %L70  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L69:
  ; [sparrow-valkey_protocol.adb:40:13]
  ; RETURN from Number_Of
  %t188 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t189 = getelementptr i8, ptr %t188, i64 0  ; field
  store i8 0, ptr %t189
  ret ptr %t188
L70:
  br label %L62
  ; -- END IF
L62:
  ; [sparrow-valkey_protocol.adb:42:10]
  ; ASSIGN Value :=
  %t191 = load i64, ptr %value_s12089
  %t192 = add i32 0, 10
  %t194 = sext i32 %t192 to i64
  %t195 = call {i64, i1} @llvm.smul.with.overflow.i64(i64 %t191, i64 %t194)
  %t196 = extractvalue {i64, i1} %t195, 0
  %t197 = extractvalue {i64, i1} %t195, 1
  br i1 %t197, label %L71, label %L72, !prof !0
L71:
  br label %L34  ; arithmetic overflow
L72:
  ; apply Long (type conversion)
  ; apply Text (symbol)
  %t199 = load {ptr, ptr}, ptr %text_s12086
  %a.data.200 = extractvalue {ptr, ptr} %t199, 0
  %a.bounds.201 = extractvalue {ptr, ptr} %t199, 1
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.201, i32 0
  %a1.first.203 = load i32, ptr %a1.first.addr.202
  %a1.last.addr.204 = getelementptr inbounds i32, ptr %a.bounds.201, i32 1
  %a1.last.205 = load i32, ptr %a1.last.addr.204
  %t206 = load i32, ptr %index_s12090, !range !9
  %a.last.207 = sext i32 %t206 to i64
  %t208 = sext i32 %a1.first.203 to i64
  %t209 = sext i32 %a1.last.205 to i64
  %index.offset.210 = sub i64 %a.last.207, %t208  ; index - first
  %t211 = sub i64 %t209, %t208
  %t212 = add i64 %t211, 1
  %t213 = icmp slt i64 %t212, 1
  %index.room.214 = select i1 %t213, i64 0, i64 %t212  ; the elements
  %index.outside.215 = icmp uge i64 %index.offset.210, %index.room.214
  br i1 %index.outside.215, label %L73, label %L74, !prof !0
L73:
  br label %L34  ; index check failed
L74:
  %t216 = sext i32 %t206 to i64
  %t217 = sext i32 %a1.first.203 to i64
  %elt.offset.218 = sub nsw i64 %t216, %t217  ; index - A'FIRST
  %a.elt.addr.219 = getelementptr inbounds i8, ptr %a.data.200, i64 %elt.offset.218  ; &A (I)
  %a.elt.220 = load i8, ptr %a.elt.addr.219  ; A (I)
  %t221 = zext i8 %a.elt.220 to i32
  %t223 = add i8 0, 48
  %t224 = zext i8 %t223 to i32
  %t226 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t221, i32 %t224)
  %t227 = extractvalue {i32, i1} %t226, 0
  %t228 = extractvalue {i32, i1} %t226, 1
  br i1 %t228, label %L75, label %L76, !prof !0
L75:
  br label %L34  ; arithmetic overflow
L76:
  %t229 = sext i32 %t227 to i64
  %t231 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t196, i64 %t229)
  %t232 = extractvalue {i64, i1} %t231, 0
  %t233 = extractvalue {i64, i1} %t231, 1
  br i1 %t233, label %L77, label %L78, !prof !0
L77:
  br label %L34  ; arithmetic overflow
L78:
  store i64 %t232, ptr %value_s12089  ; assignment
  br label %L60
L60:
  %Index.at.last = icmp eq i32 %t139, %a1.last.136
  br i1 %Index.at.last, label %L61, label %L79  ; -> loop.exit / loop.inc
L79:
  %t236 = add nsw i32 %t139, 1
  store i32 %t236, ptr %index_s12090
  br label %L59
L61:
  ; [sparrow-valkey_protocol.adb:44:7]
  ; RETURN from Number_Of
  %t237 = call ptr @__ada_sec_stack_alloc(i64 9)  ; the result, built where it is returned
  %t238 = getelementptr i8, ptr %t237, i64 0  ; field
  store i8 1, ptr %t238
  %t240 = getelementptr i8, ptr %t237, i64 1  ; field
  ; [sparrow-valkey_protocol.adb:44:40]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t241 = load i8, ptr %negative_s12087, !range !8
  %t242 = icmp ne i8 %t241, 0
  br i1 %t242, label %L81, label %L82  ; IF expression condition
L81:
  %t243 = load i64, ptr %value_s12089
  %t246 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 0, i64 %t243)
  %t247 = extractvalue {i64, i1} %t246, 0
  %t248 = extractvalue {i64, i1} %t246, 1
  br i1 %t248, label %L83, label %L84, !prof !0
L83:
  br label %L34  ; arithmetic overflow
L84:
  br label %L85
L85:
  br label %L80
L82:
  %t249 = load i64, ptr %value_s12089
  br label %L86
L86:
  br label %L80
L80:
  %t250 = phi i64 [ %t247, %L85 ], [ %t249, %L86 ]
  store i64 %t250, ptr %t240
  ret ptr %t237
}


; ============================================================
; FUNCTION Element_At
  ; [sparrow-valkey_protocol.adb:47:4]
; ============================================================
define i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %p0, i32 %p1) {
entry:
  %data_s12091 = alloca {ptr, ptr}
  %position_s12092 = alloca i32
  %ss.mark = alloca { ptr, i64, i64 }
  %malformed_element_s12093 = alloca [21 x i8], align 8  ; record type
  %incomplete_element_s12094 = alloca [21 x i8], align 8  ; record type
  %last_line_s12095 = alloca i32
  %t103 = alloca i1  ; membership choices
  %ss.mark.149 = alloca { ptr, i64, i64 }
  %line_s12096 = alloca [8 x i8], align 8  ; record type
  %next_s12097 = alloca i32
  %t197 = alloca [21 x i8]  ; record aggregate
  %t208 = alloca [21 x i8]  ; record aggregate
  %ss.mark.219 = alloca { ptr, i64, i64 }
  %value_s12098 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t267 = alloca [21 x i8]  ; record aggregate
  %ss.mark.284 = alloca { ptr, i64, i64 }
  %count_s12099 = alloca [9 x i8], align 8  ; record type
  %a.bounds.slot.315 = alloca [2 x i32]  ; bounds for 1 dims
  %t365 = alloca [21 x i8]  ; record aggregate
  %t417 = alloca [21 x i8]  ; record aggregate
  %text_last_s12100 = alloca i32
  %a.bounds.slot.546 = alloca [2 x i32]  ; bounds for 1 dims
  %t580 = alloca i1  ; whether the elements agree
  %t591 = alloca [21 x i8]  ; record aggregate
  store {ptr, ptr} %p0, ptr %data_s12091
  store i32 %p1, ptr %position_s12092
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:48:7]
  ; CONST Malformed_Element : ptr
  %t8 = getelementptr i8, ptr %malformed_element_s12093, i64 0  ; field
  store i8 7, ptr %t8
  %t10 = getelementptr i8, ptr %malformed_element_s12093, i64 1  ; Text
  %t11 = add i32 0, 1
  %t14 = icmp sge i32 %t11, 1
  %t15 = icmp sle i32 %t11, 2147483647
  %t16 = and i1 %t14, %t15
  br i1 %t16, label %L90, label %L89, !prof !1
L89:
  br label %L91
L91:
  %t17 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t17)  ; bound check
  unreachable
L90:
  %t18 = getelementptr i8, ptr %t10, i64 0  ; First default
  store i32 %t11, ptr %t18
  %t19 = add i32 0, 0
  %t22 = icmp sge i32 %t19, 0
  %t23 = icmp sle i32 %t19, 2147483647
  %t24 = and i1 %t22, %t23
  br i1 %t24, label %L93, label %L92, !prof !1
L92:
  br label %L91  ; bound check
L93:
  %t25 = getelementptr i8, ptr %t10, i64 4  ; Last default
  store i32 %t19, ptr %t25
  %t26 = getelementptr i8, ptr %malformed_element_s12093, i64 9  ; field
  %t27 = add i64 0, 0
  store i64 %t27, ptr %t26
  %t28 = getelementptr i8, ptr %malformed_element_s12093, i64 17  ; field
  %t29 = add i32 0, 1
  %t32 = icmp sge i32 %t29, 1
  %t33 = icmp sle i32 %t29, 2147483647
  %t34 = and i1 %t32, %t33
  br i1 %t34, label %L95, label %L94, !prof !1
L94:
  br label %L91  ; bound check
L95:
  store i32 %t29, ptr %t28
  ; [sparrow-valkey_protocol.adb:49:7]
  ; CONST Incomplete_Element : ptr
  %t36 = getelementptr i8, ptr %incomplete_element_s12094, i64 0  ; field
  store i8 6, ptr %t36
  %t38 = getelementptr i8, ptr %incomplete_element_s12094, i64 1  ; Text
  %t39 = add i32 0, 1
  %t42 = icmp sge i32 %t39, 1
  %t43 = icmp sle i32 %t39, 2147483647
  %t44 = and i1 %t42, %t43
  br i1 %t44, label %L97, label %L96, !prof !1
L96:
  br label %L91  ; bound check
L97:
  %t45 = getelementptr i8, ptr %t38, i64 0  ; First default
  store i32 %t39, ptr %t45
  %t46 = add i32 0, 0
  %t49 = icmp sge i32 %t46, 0
  %t50 = icmp sle i32 %t46, 2147483647
  %t51 = and i1 %t49, %t50
  br i1 %t51, label %L99, label %L98, !prof !1
L98:
  br label %L91  ; bound check
L99:
  %t52 = getelementptr i8, ptr %t38, i64 4  ; Last default
  store i32 %t46, ptr %t52
  %t53 = getelementptr i8, ptr %incomplete_element_s12094, i64 9  ; field
  %t54 = add i64 0, 0
  store i64 %t54, ptr %t53
  %t55 = getelementptr i8, ptr %incomplete_element_s12094, i64 17  ; field
  %t56 = add i32 0, 1
  %t59 = icmp sge i32 %t56, 1
  %t60 = icmp sle i32 %t56, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L101, label %L100, !prof !1
L100:
  br label %L91  ; bound check
L101:
  store i32 %t56, ptr %t55
  ; [sparrow-valkey_protocol.adb:50:7]
  ; CONST Last_Line : i32
  ; [sparrow-valkey_protocol.adb:50:49]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t62 = load i32, ptr %position_s12092, !range !7
  %t64 = load {ptr, ptr}, ptr %data_s12091
  %a.bounds = extractvalue {ptr, ptr} %t64, 1
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t68 = icmp slt i32 %t62, %a1.last
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L103, label %L104  ; IF expression condition
L103:
  ; apply Line_End (function)
  %t71 = load {ptr, ptr}, ptr %data_s12091
  %t72 = load i32, ptr %position_s12092, !range !7
  %t73 = add i32 0, 1
  %t75 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t72, i32 %t73)
  %t76 = extractvalue {i32, i1} %t75, 0
  %t77 = extractvalue {i32, i1} %t75, 1
  br i1 %t77, label %L105, label %L106, !prof !0
L105:
  br label %L91  ; arithmetic overflow
L106:
  %t78 = call i32 @sparrow__valkey_protocol__line_end_s2920819091({ptr, ptr} %t71, i32 %t76)
  br label %L107
L107:
  br label %L102
L104:
  %t79 = add i32 0, 0
  br label %L108
L108:
  br label %L102
L102:
  %t80 = phi i32 [ %t78, %L107 ], [ %t79, %L108 ]
  store i32 %t80, ptr %last_line_s12095
  ; [sparrow-valkey_protocol.adb:52:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t81 = load {ptr, ptr}, ptr %data_s12091
  %a.data = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.83 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.83, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr.86 = getelementptr inbounds i32, ptr %a.bounds.83, i32 1
  %a1.last.87 = load i32, ptr %a1.last.addr.86
  %t88 = load i32, ptr %position_s12092, !range !7
  %a.last = sext i32 %t88 to i64
  %t90 = sext i32 %a1.first to i64
  %t91 = sext i32 %a1.last.87 to i64
  %index.offset = sub i64 %a.last, %t90  ; index - first
  %t93 = sub i64 %t91, %t90
  %t94 = add i64 %t93, 1
  %t95 = icmp slt i64 %t94, 1
  %index.room = select i1 %t95, i64 0, i64 %t94  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L110, label %L111, !prof !0
L110:
  br label %L91  ; index check failed
L111:
  %t98 = sext i32 %t88 to i64
  %t99 = sext i32 %a1.first to i64
  %elt.offset = sub nsw i64 %t98, %t99  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  store i1 true, ptr %t103
  %t104 = add i8 0, 43
  %t105 = icmp eq i8 %a.elt, %t104
  %t106 = xor i1 %t105, 1
  %t107 = load i1, ptr %t103
  %t108 = and i1 %t107, %t106
  store i1 %t108, ptr %t103
  %t109 = load i1, ptr %t103
  br i1 %t109, label %L113, label %L112  ; try the next choice while none has matched
L113:
  %t110 = add i8 0, 45
  %t111 = icmp eq i8 %a.elt, %t110
  %t112 = xor i1 %t111, 1
  %t113 = load i1, ptr %t103
  %t114 = and i1 %t113, %t112
  store i1 %t114, ptr %t103
  %t115 = load i1, ptr %t103
  br i1 %t115, label %L114, label %L112  ; try the next choice while none has matched
L114:
  %t116 = add i8 0, 58
  %t117 = icmp eq i8 %a.elt, %t116
  %t118 = xor i1 %t117, 1
  %t119 = load i1, ptr %t103
  %t120 = and i1 %t119, %t118
  store i1 %t120, ptr %t103
  %t121 = load i1, ptr %t103
  br i1 %t121, label %L115, label %L112  ; try the next choice while none has matched
L115:
  %t122 = add i8 0, 36
  %t123 = icmp eq i8 %a.elt, %t122
  %t124 = xor i1 %t123, 1
  %t125 = load i1, ptr %t103
  %t126 = and i1 %t125, %t124
  store i1 %t126, ptr %t103
  %t127 = load i1, ptr %t103
  br i1 %t127, label %L116, label %L112  ; try the next choice while none has matched
L116:
  %t128 = add i8 0, 42
  %t129 = icmp eq i8 %a.elt, %t128
  %t130 = xor i1 %t129, 1
  %t131 = load i1, ptr %t103
  %t132 = and i1 %t131, %t130
  store i1 %t132, ptr %t103
  br label %L112
L112:
  %t133 = load i1, ptr %t103
  %t134 = xor i1 %t133, 1
  %t135 = xor i1 %t134, 1
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br i1 %t137, label %L117, label %L118  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L117:
  ; [sparrow-valkey_protocol.adb:53:10]
  ; RETURN from Element_At
  %t139 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; leaving every secondary stack master
  ret i168 %t139

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:54:7]
L118:
  %t141 = load i32, ptr %last_line_s12095, !range !9
  %t142 = add i32 0, 0
  %t143 = icmp eq i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br i1 %t145, label %L119, label %L120  ; ELSIF cond
L119:
  ; [sparrow-valkey_protocol.adb:55:10]
  ; RETURN from Element_At
  %t147 = load i168, ptr %incomplete_element_s12094, align 1  ; the result travels in registers
  %ss.mark.held.148 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.148)  ; leaving every secondary stack master
  ret i168 %t147
L120:
  br label %L109
  ; -- END IF
L109:
  ; [sparrow-valkey_protocol.adb:58:7]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.150 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.150, ptr %ss.mark.149
  ; [sparrow-valkey_protocol.adb:59:10]
  ; CONST Line : ptr
  %t152 = getelementptr i8, ptr %line_s12096, i64 0  ; field
  %t153 = load i32, ptr %position_s12092, !range !7
  %t154 = add i32 0, 1
  %t156 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t153, i32 %t154)
  %t157 = extractvalue {i32, i1} %t156, 0
  %t158 = extractvalue {i32, i1} %t156, 1
  br i1 %t158, label %L121, label %L122, !prof !0
L121:
  br label %L91  ; arithmetic overflow
L122:
  store i32 %t157, ptr %t152
  %t159 = getelementptr i8, ptr %line_s12096, i64 4  ; field
  %t160 = load i32, ptr %last_line_s12095, !range !9
  %t161 = add i32 0, 1
  %t163 = sub nsw i32 %t160, %t161  ; wrapping here is erroneous or impossible
  store i32 %t163, ptr %t159
  ; [sparrow-valkey_protocol.adb:60:10]
  ; CONST Next : i32
  %t164 = load i32, ptr %last_line_s12095, !range !9
  %t165 = add i32 0, 2
  %t167 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t164, i32 %t165)
  %t168 = extractvalue {i32, i1} %t167, 0
  %t169 = extractvalue {i32, i1} %t167, 1
  br i1 %t169, label %L123, label %L124, !prof !0
L123:
  br label %L91  ; arithmetic overflow
L124:
  %t172 = icmp sge i32 %t168, 1
  %t173 = icmp sle i32 %t168, 2147483647
  %t174 = and i1 %t172, %t173
  br i1 %t174, label %L126, label %L125, !prof !1
L125:
  br label %L91  ; bound check
L126:
  store i32 %t168, ptr %next_s12097
  ; [sparrow-valkey_protocol.adb:62:10]
  ; CASE statement
  ; -- evaluate selector expression
  ; apply Data (symbol)
  %t175 = load {ptr, ptr}, ptr %data_s12091
  %a.data.176 = extractvalue {ptr, ptr} %t175, 0
  %a.bounds.177 = extractvalue {ptr, ptr} %t175, 1
  %a1.first.addr.178 = getelementptr inbounds i32, ptr %a.bounds.177, i32 0
  %a1.first.179 = load i32, ptr %a1.first.addr.178
  %a1.last.addr.180 = getelementptr inbounds i32, ptr %a.bounds.177, i32 1
  %a1.last.181 = load i32, ptr %a1.last.addr.180
  %t182 = load i32, ptr %position_s12092, !range !7
  %a.last.183 = sext i32 %t182 to i64
  %t184 = sext i32 %a1.first.179 to i64
  %t185 = sext i32 %a1.last.181 to i64
  %index.offset.186 = sub i64 %a.last.183, %t184  ; index - first
  %t187 = sub i64 %t185, %t184
  %t188 = add i64 %t187, 1
  %t189 = icmp slt i64 %t188, 1
  %index.room.190 = select i1 %t189, i64 0, i64 %t188  ; the elements
  %index.outside.191 = icmp uge i64 %index.offset.186, %index.room.190
  br i1 %index.outside.191, label %L127, label %L128, !prof !0
L127:
  br label %L91  ; index check failed
L128:
  %t192 = sext i32 %t182 to i64
  %t193 = sext i32 %a1.first.179 to i64
  %elt.offset.194 = sub nsw i64 %t192, %t193  ; index - A'FIRST
  %a.elt.addr.195 = getelementptr inbounds i8, ptr %a.data.176, i64 %elt.offset.194  ; &A (I)
  %a.elt.196 = load i8, ptr %a.elt.addr.195  ; A (I)
  ; -- dispatch 5 alternative(s): 5 switch entry(s), 0 range compare(s)
  switch i8 %a.elt.196, label %L134 [ i8 43, label %L130 i8 45, label %L131 i8 58, label %L132 i8 36, label %L133 i8 42, label %L133 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L130)
L130:
  ; [sparrow-valkey_protocol.adb:64:16]
  ; RETURN from Element_At
  %t198 = getelementptr i8, ptr %t197, i64 0  ; field
  store i8 0, ptr %t198
  %t200 = getelementptr i8, ptr %t197, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t200, ptr %line_s12096, i64 8, i1 false)
  %t202 = getelementptr i8, ptr %t197, i64 9  ; field
  %t203 = add i64 0, 0
  store i64 %t203, ptr %t202
  %t204 = getelementptr i8, ptr %t197, i64 17  ; field
  %t205 = load i32, ptr %next_s12097, !range !7
  store i32 %t205, ptr %t204
  %t206 = load i168, ptr %t197, align 1  ; the result travels in registers
  %ss.mark.held.207 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.207)  ; leaving every secondary stack master
  ret i168 %t206
  ; -- alternative #2 body (L131)
L131:
  ; [sparrow-valkey_protocol.adb:66:16]
  ; RETURN from Element_At
  %t209 = getelementptr i8, ptr %t208, i64 0  ; field
  store i8 1, ptr %t209
  %t211 = getelementptr i8, ptr %t208, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t211, ptr %line_s12096, i64 8, i1 false)
  %t213 = getelementptr i8, ptr %t208, i64 9  ; field
  %t214 = add i64 0, 0
  store i64 %t214, ptr %t213
  %t215 = getelementptr i8, ptr %t208, i64 17  ; field
  %t216 = load i32, ptr %next_s12097, !range !7
  store i32 %t216, ptr %t215
  %t217 = load i168, ptr %t208, align 1  ; the result travels in registers
  %ss.mark.held.218 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.218)  ; leaving every secondary stack master
  ret i168 %t217
  ; -- alternative #3 body (L132)
L132:
  ; [sparrow-valkey_protocol.adb:68:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.220 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.220, ptr %ss.mark.219
  ; [sparrow-valkey_protocol.adb:69:19]
  ; CONST Value : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t222 = load {ptr, ptr}, ptr %data_s12091
  %a.data.223 = extractvalue {ptr, ptr} %t222, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %t222, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %t229 = load i32, ptr %position_s12092, !range !7
  %t230 = add i32 0, 1
  %t232 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t229, i32 %t230)
  %t233 = extractvalue {i32, i1} %t232, 0
  %t234 = extractvalue {i32, i1} %t232, 1
  br i1 %t234, label %L135, label %L136, !prof !0
L135:
  br label %L91  ; arithmetic overflow
L136:
  %t235 = load i32, ptr %last_line_s12095, !range !9
  %t236 = add i32 0, 1
  %t238 = sub nsw i32 %t235, %t236  ; wrapping here is erroneous or impossible
  %t239 = icmp slt i32 %t233, %a1.first.226
  %t240 = icmp sgt i32 %t233, %a1.last.228
  %t241 = or i1 %t239, %t240
  %t242 = icmp slt i32 %t238, %a1.first.226
  %t243 = or i1 %t241, %t242
  %t244 = icmp sgt i32 %t238, %a1.last.228
  %t245 = or i1 %t243, %t244
  %t246 = icmp sle i32 %t233, %t238
  %t247 = and i1 %t245, %t246
  br i1 %t247, label %L137, label %L138, !prof !0
L137:
  br label %L91  ; slice bound outside array
L138:
  %t248 = sub i32 %t233, %a1.first.226
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.223, i32 %t248  ; &A (slice'FIRST)
  %a1.first.addr.251 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t233, ptr %a1.first.addr.251
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t238, ptr %a1.last.addr.252
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t255 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat)
  call void @llvm.memmove.p0.p0.i64(ptr %value_s12098, ptr %t255, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:71:19]
  ; IF statement
  ; -- evaluate condition
  %t258 = getelementptr i8, ptr %value_s12098, i64 0  ; field
  %t259 = load i8, ptr %t258  ; .Valid
  %t261 = icmp ne i8 %t259, 0
  %t262 = xor i1 %t261, 1
  %t260 = zext i1 %t262 to i8
  %t263 = icmp ne i8 %t260, 0
  br i1 %t263, label %L140, label %L141  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L140:
  ; [sparrow-valkey_protocol.adb:72:22]
  ; RETURN from Element_At
  %t265 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.266 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.266)  ; leaving every secondary stack master
  ret i168 %t265
L141:
  br label %L139
  ; -- END IF
L139:
  ; [sparrow-valkey_protocol.adb:74:19]
  ; RETURN from Element_At
  %t268 = getelementptr i8, ptr %t267, i64 0  ; field
  store i8 2, ptr %t268
  %t270 = getelementptr i8, ptr %t267, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t270, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t272 = getelementptr i8, ptr %t267, i64 9  ; field
  %t274 = getelementptr i8, ptr %value_s12098, i64 0  ; field
  %t275 = load i8, ptr %t274  ; .Valid
  %t277 = icmp eq i8 %t275, 1
  br i1 %t277, label %L143, label %L142, !prof !1
L142:
  br label %L91  ; discriminant check failed
L143:
  %t278 = getelementptr i8, ptr %value_s12098, i64 1  ; field
  %t279 = load i64, ptr %t278  ; .Value
  store i64 %t279, ptr %t272
  %t280 = getelementptr i8, ptr %t267, i64 17  ; field
  %t281 = load i32, ptr %next_s12097, !range !7
  store i32 %t281, ptr %t280
  %t282 = load i168, ptr %t267, align 1  ; the result travels in registers
  %ss.mark.held.283 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.283)  ; leaving every secondary stack master
  ret i168 %t282
  ; -- alternative #4 body (L133)
L133:
  ; [sparrow-valkey_protocol.adb:77:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.285 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.285, ptr %ss.mark.284
  ; [sparrow-valkey_protocol.adb:78:19]
  ; CONST Count : ptr
  ; apply Number_Of (function)
  ; apply Data (symbol)
  %t287 = load {ptr, ptr}, ptr %data_s12091
  %a.data.288 = extractvalue {ptr, ptr} %t287, 0
  %a.bounds.289 = extractvalue {ptr, ptr} %t287, 1
  %a1.first.addr.290 = getelementptr inbounds i32, ptr %a.bounds.289, i32 0
  %a1.first.291 = load i32, ptr %a1.first.addr.290
  %a1.last.addr.292 = getelementptr inbounds i32, ptr %a.bounds.289, i32 1
  %a1.last.293 = load i32, ptr %a1.last.addr.292
  %t294 = load i32, ptr %position_s12092, !range !7
  %t295 = add i32 0, 1
  %t297 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t294, i32 %t295)
  %t298 = extractvalue {i32, i1} %t297, 0
  %t299 = extractvalue {i32, i1} %t297, 1
  br i1 %t299, label %L144, label %L145, !prof !0
L144:
  br label %L91  ; arithmetic overflow
L145:
  %t300 = load i32, ptr %last_line_s12095, !range !9
  %t301 = add i32 0, 1
  %t303 = sub nsw i32 %t300, %t301  ; wrapping here is erroneous or impossible
  %t304 = icmp slt i32 %t298, %a1.first.291
  %t305 = icmp sgt i32 %t298, %a1.last.293
  %t306 = or i1 %t304, %t305
  %t307 = icmp slt i32 %t303, %a1.first.291
  %t308 = or i1 %t306, %t307
  %t309 = icmp sgt i32 %t303, %a1.last.293
  %t310 = or i1 %t308, %t309
  %t311 = icmp sle i32 %t298, %t303
  %t312 = and i1 %t310, %t311
  br i1 %t312, label %L146, label %L147, !prof !0
L146:
  br label %L91  ; slice bound outside array
L147:
  %t313 = sub i32 %t298, %a1.first.291
  %slice.data.314 = getelementptr inbounds [1 x i8], ptr %a.data.288, i32 %t313  ; &A (slice'FIRST)
  %a1.first.addr.316 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 0
  store i32 %t298, ptr %a1.first.addr.316
  %a1.last.addr.317 = getelementptr inbounds i32, ptr %a.bounds.slot.315, i32 1
  store i32 %t303, ptr %a1.last.addr.317
  %fat.data.318 = insertvalue {ptr, ptr} undef, ptr %slice.data.314, 0
  %fat.319 = insertvalue {ptr, ptr} %fat.data.318, ptr %a.bounds.slot.315, 1
  %t320 = call ptr @sparrow__valkey_protocol__number_of_s2387233244({ptr, ptr} %fat.319)
  call void @llvm.memmove.p0.p0.i64(ptr %count_s12099, ptr %t320, i64 9, i1 false)
  ; [sparrow-valkey_protocol.adb:80:19]
  ; IF statement
  ; -- evaluate condition
  %t323 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t324 = load i8, ptr %t323  ; .Valid
  %t326 = icmp ne i8 %t324, 0
  %t327 = xor i1 %t326, 1
  %t325 = zext i1 %t327 to i8
  %t328 = icmp ne i8 %t325, 0
  br label %Lorelse_check151
Lorelse_check151:
  br i1 %t328, label %Lorelse_done150, label %Lorelse_right149
Lorelse_right149:
  %t330 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t331 = load i8, ptr %t330  ; .Valid
  %t333 = icmp eq i8 %t331, 1
  br i1 %t333, label %L153, label %L152, !prof !1
L152:
  br label %L91  ; discriminant check failed
L153:
  %t334 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t335 = load i64, ptr %t334  ; .Value
  %t336 = add i32 0, 1
  %t339 = sub nsw i32 0, %t336  ; wrapping here is erroneous or impossible
  %t341 = sext i32 %t339 to i64
  %t340 = icmp slt i64 %t335, %t341
  %t342 = zext i1 %t340 to i8
  %t343 = icmp ne i8 %t342, 0
  br label %Lorelse_merge154
Lorelse_merge154:
  br label %Lorelse_done150
Lorelse_done150:
  %t344 = phi i1 [ true, %Lorelse_check151 ], [ %t343, %Lorelse_merge154 ]
  %t345 = zext i1 %t344 to i8
  %t346 = icmp ne i8 %t345, 0
  br i1 %t346, label %L155, label %L156  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L155:
  ; [sparrow-valkey_protocol.adb:81:22]
  ; RETURN from Element_At
  %t348 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.349 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.349)  ; leaving every secondary stack master
  ret i168 %t348

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:82:19]
L156:
  %t351 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t352 = load i8, ptr %t351  ; .Valid
  %t354 = icmp eq i8 %t352, 1
  br i1 %t354, label %L158, label %L157, !prof !1
L157:
  br label %L91  ; discriminant check failed
L158:
  %t355 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t356 = load i64, ptr %t355  ; .Value
  %t357 = add i32 0, 1
  %t360 = sub nsw i32 0, %t357  ; wrapping here is erroneous or impossible
  %t362 = sext i32 %t360 to i64
  %t361 = icmp eq i64 %t356, %t362
  %t363 = zext i1 %t361 to i8
  %t364 = icmp ne i8 %t363, 0
  br i1 %t364, label %L159, label %L160  ; ELSIF cond
L159:
  ; [sparrow-valkey_protocol.adb:83:22]
  ; RETURN from Element_At
  %t366 = getelementptr i8, ptr %t365, i64 0  ; field
  store i8 4, ptr %t366
  %t368 = getelementptr i8, ptr %t365, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t368, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t370 = getelementptr i8, ptr %t365, i64 9  ; field
  %t371 = add i64 0, 0
  store i64 %t371, ptr %t370
  %t372 = getelementptr i8, ptr %t365, i64 17  ; field
  %t373 = load i32, ptr %next_s12097, !range !7
  store i32 %t373, ptr %t372
  %t374 = load i168, ptr %t365, align 1  ; the result travels in registers
  %ss.mark.held.375 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.375)  ; leaving every secondary stack master
  ret i168 %t374

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:84:19]
L160:
  ; apply Data (symbol)
  %t376 = load {ptr, ptr}, ptr %data_s12091
  %a.data.377 = extractvalue {ptr, ptr} %t376, 0
  %a.bounds.378 = extractvalue {ptr, ptr} %t376, 1
  %a1.first.addr.379 = getelementptr inbounds i32, ptr %a.bounds.378, i32 0
  %a1.first.380 = load i32, ptr %a1.first.addr.379
  %a1.last.addr.381 = getelementptr inbounds i32, ptr %a.bounds.378, i32 1
  %a1.last.382 = load i32, ptr %a1.last.addr.381
  %t383 = load i32, ptr %position_s12092, !range !7
  %a.last.384 = sext i32 %t383 to i64
  %t385 = sext i32 %a1.first.380 to i64
  %t386 = sext i32 %a1.last.382 to i64
  %index.offset.387 = sub i64 %a.last.384, %t385  ; index - first
  %t388 = sub i64 %t386, %t385
  %t389 = add i64 %t388, 1
  %t390 = icmp slt i64 %t389, 1
  %index.room.391 = select i1 %t390, i64 0, i64 %t389  ; the elements
  %index.outside.392 = icmp uge i64 %index.offset.387, %index.room.391
  br i1 %index.outside.392, label %L161, label %L162, !prof !0
L161:
  br label %L91  ; index check failed
L162:
  %t393 = sext i32 %t383 to i64
  %t394 = sext i32 %a1.first.380 to i64
  %elt.offset.395 = sub nsw i64 %t393, %t394  ; index - A'FIRST
  %a.elt.addr.396 = getelementptr inbounds i8, ptr %a.data.377, i64 %elt.offset.395  ; &A (I)
  %a.elt.397 = load i8, ptr %a.elt.addr.396  ; A (I)
  %t398 = add i8 0, 42
  %t399 = icmp eq i8 %a.elt.397, %t398
  %t400 = zext i1 %t399 to i8
  %t401 = icmp ne i8 %t400, 0
  br i1 %t401, label %L163, label %L164  ; ELSIF cond
L163:
  ; [sparrow-valkey_protocol.adb:85:22]
  ; IF statement
  ; -- evaluate condition
  %t403 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t404 = load i8, ptr %t403  ; .Valid
  %t406 = icmp eq i8 %t404, 1
  br i1 %t406, label %L167, label %L166, !prof !1
L166:
  br label %L91  ; discriminant check failed
L167:
  %t407 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t408 = load i64, ptr %t407  ; .Value
  %t411 = sext i32 1000000 to i64
  %t410 = icmp sgt i64 %t408, %t411
  %t412 = zext i1 %t410 to i8
  %t413 = icmp ne i8 %t412, 0
  br i1 %t413, label %L168, label %L169  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L168:
  ; [sparrow-valkey_protocol.adb:86:25]
  ; RETURN from Element_At
  %t415 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.416 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.416)  ; leaving every secondary stack master
  ret i168 %t415
L169:
  br label %L165
  ; -- END IF
L165:
  ; [sparrow-valkey_protocol.adb:88:22]
  ; RETURN from Element_At
  %t418 = getelementptr i8, ptr %t417, i64 0  ; field
  store i8 5, ptr %t418
  %t420 = getelementptr i8, ptr %t417, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t420, ptr @sparrow__encoding__empty, i64 8, i1 false)
  %t422 = getelementptr i8, ptr %t417, i64 9  ; field
  %t424 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t425 = load i8, ptr %t424  ; .Valid
  %t427 = icmp eq i8 %t425, 1
  br i1 %t427, label %L171, label %L170, !prof !1
L170:
  br label %L91  ; discriminant check failed
L171:
  %t428 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t429 = load i64, ptr %t428  ; .Value
  store i64 %t429, ptr %t422
  %t430 = getelementptr i8, ptr %t417, i64 17  ; field
  %t431 = load i32, ptr %next_s12097, !range !7
  store i32 %t431, ptr %t430
  %t432 = load i168, ptr %t417, align 1  ; the result travels in registers
  %ss.mark.held.433 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.433)  ; leaving every secondary stack master
  ret i168 %t432

  ; -- ELSIF #3
  ; [sparrow-valkey_protocol.adb:89:19]
L164:
  %t435 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t436 = load i8, ptr %t435  ; .Valid
  %t438 = icmp eq i8 %t436, 1
  br i1 %t438, label %L173, label %L172, !prof !1
L172:
  br label %L91  ; discriminant check failed
L173:
  %t439 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t440 = load i64, ptr %t439  ; .Value
  %t443 = sext i32 536870912 to i64
  %t442 = icmp sgt i64 %t440, %t443
  %t444 = zext i1 %t442 to i8
  %t445 = icmp ne i8 %t444, 0
  br i1 %t445, label %L174, label %L175  ; ELSIF cond
L174:
  ; [sparrow-valkey_protocol.adb:90:22]
  ; RETURN from Element_At
  %t447 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.448 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.448)  ; leaving every secondary stack master
  ret i168 %t447

  ; -- ELSIF #4
  ; [sparrow-valkey_protocol.adb:91:19]
L175:
  %t449 = load i32, ptr %next_s12097, !range !7
  %t451 = load {ptr, ptr}, ptr %data_s12091
  %a.bounds.452 = extractvalue {ptr, ptr} %t451, 1
  %a1.last.addr.453 = getelementptr inbounds i32, ptr %a.bounds.452, i32 1
  %a1.last.454 = load i32, ptr %a1.last.addr.453
  %t455 = icmp sgt i32 %t449, %a1.last.454
  %t456 = zext i1 %t455 to i8
  %t457 = icmp ne i8 %t456, 0
  br label %Lorelse_check178
Lorelse_check178:
  br i1 %t457, label %Lorelse_done177, label %Lorelse_right176
Lorelse_right176:
  ; apply Long (type conversion)
  %t459 = load {ptr, ptr}, ptr %data_s12091
  %a.bounds.460 = extractvalue {ptr, ptr} %t459, 1
  %a1.last.addr.461 = getelementptr inbounds i32, ptr %a.bounds.460, i32 1
  %a1.last.462 = load i32, ptr %a1.last.addr.461
  %t463 = load i32, ptr %next_s12097, !range !7
  %t465 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.462, i32 %t463)
  %t466 = extractvalue {i32, i1} %t465, 0
  %t467 = extractvalue {i32, i1} %t465, 1
  br i1 %t467, label %L179, label %L180, !prof !0
L179:
  br label %L91  ; arithmetic overflow
L180:
  %t468 = sext i32 %t466 to i64
  %t470 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t471 = load i8, ptr %t470  ; .Valid
  %t473 = icmp eq i8 %t471, 1
  br i1 %t473, label %L182, label %L181, !prof !1
L181:
  br label %L91  ; discriminant check failed
L182:
  %t474 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t475 = load i64, ptr %t474  ; .Value
  %t476 = add i32 0, 1
  %t478 = sext i32 %t476 to i64
  %t479 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t475, i64 %t478)
  %t480 = extractvalue {i64, i1} %t479, 0
  %t481 = extractvalue {i64, i1} %t479, 1
  br i1 %t481, label %L183, label %L184, !prof !0
L183:
  br label %L91  ; arithmetic overflow
L184:
  %t482 = icmp slt i64 %t468, %t480
  %t483 = zext i1 %t482 to i8
  %t484 = icmp ne i8 %t483, 0
  br label %Lorelse_merge185
Lorelse_merge185:
  br label %Lorelse_done177
Lorelse_done177:
  %t485 = phi i1 [ true, %Lorelse_check178 ], [ %t484, %Lorelse_merge185 ]
  %t486 = zext i1 %t485 to i8
  %t487 = icmp ne i8 %t486, 0
  br i1 %t487, label %L186, label %L187  ; ELSIF cond
L186:
  ; [sparrow-valkey_protocol.adb:92:22]
  ; RETURN from Element_At
  %t489 = load i168, ptr %incomplete_element_s12094, align 1  ; the result travels in registers
  %ss.mark.held.490 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.490)  ; leaving every secondary stack master
  ret i168 %t489
L187:
  br label %L148
  ; -- END IF
L148:
  ; [sparrow-valkey_protocol.adb:94:19]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:95:22]
  ; CONST Text_Last : i32
  %t491 = load i32, ptr %next_s12097, !range !7
  ; apply NATURAL (type conversion)
  %t493 = getelementptr i8, ptr %count_s12099, i64 0  ; field
  %t494 = load i8, ptr %t493  ; .Valid
  %t496 = icmp eq i8 %t494, 1
  br i1 %t496, label %L189, label %L188, !prof !1
L188:
  br label %L91  ; discriminant check failed
L189:
  %t497 = getelementptr i8, ptr %count_s12099, i64 1  ; field
  %t498 = load i64, ptr %t497  ; .Value
  %t501 = sext i32 0 to i64
  %t502 = sext i32 2147483647 to i64
  %t503 = icmp sge i64 %t498, %t501
  %t504 = icmp sle i64 %t498, %t502
  %t505 = and i1 %t503, %t504
  br i1 %t505, label %L191, label %L190, !prof !1
L190:
  br label %L91  ; bound check
L191:
  %t506 = trunc i64 %t498 to i32
  %t508 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t491, i32 %t506)
  %t509 = extractvalue {i32, i1} %t508, 0
  %t510 = extractvalue {i32, i1} %t508, 1
  br i1 %t510, label %L192, label %L193, !prof !0
L192:
  br label %L91  ; arithmetic overflow
L193:
  %t511 = add i32 0, 1
  %t513 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t509, i32 %t511)
  %t514 = extractvalue {i32, i1} %t513, 0
  %t515 = extractvalue {i32, i1} %t513, 1
  br i1 %t515, label %L194, label %L195, !prof !0
L194:
  br label %L91  ; arithmetic overflow
L195:
  store i32 %t514, ptr %text_last_s12100
  ; [sparrow-valkey_protocol.adb:97:22]
  ; IF statement
  ; -- evaluate condition
  ; apply Data (symbol)
  %t516 = load {ptr, ptr}, ptr %data_s12091
  %a.data.517 = extractvalue {ptr, ptr} %t516, 0
  %a.bounds.518 = extractvalue {ptr, ptr} %t516, 1
  %a1.first.addr.519 = getelementptr inbounds i32, ptr %a.bounds.518, i32 0
  %a1.first.520 = load i32, ptr %a1.first.addr.519
  %a1.last.addr.521 = getelementptr inbounds i32, ptr %a.bounds.518, i32 1
  %a1.last.522 = load i32, ptr %a1.last.addr.521
  %t523 = load i32, ptr %text_last_s12100, !range !9
  %t524 = add i32 0, 1
  %t526 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t523, i32 %t524)
  %t527 = extractvalue {i32, i1} %t526, 0
  %t528 = extractvalue {i32, i1} %t526, 1
  br i1 %t528, label %L197, label %L198, !prof !0
L197:
  br label %L91  ; arithmetic overflow
L198:
  %t529 = load i32, ptr %text_last_s12100, !range !9
  %t530 = add i32 0, 2
  %t532 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t529, i32 %t530)
  %t533 = extractvalue {i32, i1} %t532, 0
  %t534 = extractvalue {i32, i1} %t532, 1
  br i1 %t534, label %L199, label %L200, !prof !0
L199:
  br label %L91  ; arithmetic overflow
L200:
  %t535 = icmp slt i32 %t527, %a1.first.520
  %t536 = icmp sgt i32 %t527, %a1.last.522
  %t537 = or i1 %t535, %t536
  %t538 = icmp slt i32 %t533, %a1.first.520
  %t539 = or i1 %t537, %t538
  %t540 = icmp sgt i32 %t533, %a1.last.522
  %t541 = or i1 %t539, %t540
  %t542 = icmp sle i32 %t527, %t533
  %t543 = and i1 %t541, %t542
  br i1 %t543, label %L201, label %L202, !prof !0
L201:
  br label %L91  ; slice bound outside array
L202:
  %t544 = sub i32 %t527, %a1.first.520
  %slice.data.545 = getelementptr inbounds [1 x i8], ptr %a.data.517, i32 %t544  ; &A (slice'FIRST)
  %a1.first.addr.547 = getelementptr inbounds i32, ptr %a.bounds.slot.546, i32 0
  store i32 %t527, ptr %a1.first.addr.547
  %a1.last.addr.548 = getelementptr inbounds i32, ptr %a.bounds.slot.546, i32 1
  store i32 %t533, ptr %a1.last.addr.548
  %fat.data.549 = insertvalue {ptr, ptr} undef, ptr %slice.data.545, 0
  %fat.550 = insertvalue {ptr, ptr} %fat.data.549, ptr %a.bounds.slot.546, 1
  %t551 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.552 = extractvalue {ptr, ptr} %fat.550, 1
  %a1.first.addr.553 = getelementptr inbounds i32, ptr %a.bounds.552, i32 0
  %a1.first.554 = load i32, ptr %a1.first.addr.553
  %a1.last.addr.555 = getelementptr inbounds i32, ptr %a.bounds.552, i32 1
  %a1.last.556 = load i32, ptr %a1.last.addr.555
  %t557 = sext i32 %a1.first.554 to i64
  %t558 = sext i32 %a1.last.556 to i64
  %t559 = sub i64 %t558, %t557
  %t560 = add i64 %t559, 1
  %t561 = icmp sgt i64 %t557, %t558
  %t562 = select i1 %t561, i64 0, i64 %t560
  %a.bounds.563 = extractvalue {ptr, ptr} %t551, 1
  %a1.first.addr.564 = getelementptr inbounds i32, ptr %a.bounds.563, i32 0
  %a1.first.565 = load i32, ptr %a1.first.addr.564
  %a1.last.addr.566 = getelementptr inbounds i32, ptr %a.bounds.563, i32 1
  %a1.last.567 = load i32, ptr %a1.last.addr.566
  %t568 = sext i32 %a1.first.565 to i64
  %t569 = sext i32 %a1.last.567 to i64
  %t570 = sub i64 %t569, %t568
  %t571 = add i64 %t570, 1
  %t572 = icmp sgt i64 %t568, %t569
  %t573 = select i1 %t572, i64 0, i64 %t571
  %t574 = icmp eq i64 %t562, %t573
  %a.data.575 = extractvalue {ptr, ptr} %fat.550, 0
  %a.data.576 = extractvalue {ptr, ptr} %t551, 0
  %t577 = icmp eq i64 %t562, 0
  %t578 = icmp eq i64 %t573, 0
  %t579 = and i1 %t577, %t578
  store i1 %t574, ptr %t580
  br i1 %t574, label %L203, label %L204
L203:
  %t581 = call i32 @memcmp (ptr %a.data.575, ptr %a.data.576, i64 %t562)
  %t582 = icmp eq i32 %t581, 0
  store i1 %t582, ptr %t580
  br label %L204
L204:
  %t583 = load i1, ptr %t580
  %t584 = or i1 %t579, %t583
  %t585 = xor i1 %t584, 1
  %t586 = zext i1 %t585 to i8
  %t587 = icmp ne i8 %t586, 0
  br i1 %t587, label %L205, label %L206  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L205:
  ; [sparrow-valkey_protocol.adb:98:25]
  ; RETURN from Element_At
  %t589 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.590 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.590)  ; leaving every secondary stack master
  ret i168 %t589
L206:
  br label %L196
  ; -- END IF
L196:
  ; [sparrow-valkey_protocol.adb:100:22]
  ; RETURN from Element_At
  %t592 = getelementptr i8, ptr %t591, i64 0  ; field
  store i8 3, ptr %t592
  %t594 = getelementptr i8, ptr %t591, i64 1  ; field
  %t595 = getelementptr i8, ptr %t594, i64 0  ; field
  %t596 = load i32, ptr %next_s12097, !range !7
  store i32 %t596, ptr %t595
  %t597 = getelementptr i8, ptr %t594, i64 4  ; field
  %t598 = load i32, ptr %text_last_s12100, !range !9
  store i32 %t598, ptr %t597
  %t599 = getelementptr i8, ptr %t591, i64 9  ; field
  %t600 = add i64 0, 0
  store i64 %t600, ptr %t599
  %t601 = getelementptr i8, ptr %t591, i64 17  ; field
  %t602 = load i32, ptr %text_last_s12100, !range !9
  %t603 = add i32 0, 3
  %t605 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t602, i32 %t603)
  %t606 = extractvalue {i32, i1} %t605, 0
  %t607 = extractvalue {i32, i1} %t605, 1
  br i1 %t607, label %L207, label %L208, !prof !0
L207:
  br label %L91  ; arithmetic overflow
L208:
  %t610 = icmp sge i32 %t606, 1
  %t611 = icmp sle i32 %t606, 2147483647
  %t612 = and i1 %t610, %t611
  br i1 %t612, label %L210, label %L209, !prof !1
L209:
  br label %L91  ; bound check
L210:
  store i32 %t606, ptr %t601
  %t613 = load i168, ptr %t591, align 1  ; the result travels in registers
  %ss.mark.held.614 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.614)  ; leaving every secondary stack master
  ret i168 %t613
  ; -- alternative #5 body (L134)
L134:
  ; [sparrow-valkey_protocol.adb:105:16]
  ; RETURN from Element_At
  %t616 = load i168, ptr %malformed_element_s12093, align 1  ; the result travels in registers
  %ss.mark.held.617 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.617)  ; leaving every secondary stack master
  ret i168 %t616
  ; -- END CASE (L129)
L129:
  %ss.mark.held.618 = load { ptr, i64, i64 }, ptr %ss.mark.149
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.618)  ; secondary stack master left
  %ss.mark.held.619 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.619)  ; secondary stack master left
  br label %L211
L211:
  %t620 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t620)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Scan
  ; [sparrow-valkey_protocol.adb:110:4]
; ============================================================
define ptr @sparrow__valkey_protocol__scan_s3792768632({ptr, ptr} %p0) {
entry:
  %data_s12101 = alloca {ptr, ptr}
  %position_s12102 = alloca i32
  %pending_s12103 = alloca i64
  %total_s12104 = alloca i64
  %item_s12105 = alloca [21 x i8], align 8  ; record type
  %t40 = alloca i168, align 8  ; the result came back as a value
  store {ptr, ptr} %p0, ptr %data_s12101
  ; [sparrow-valkey_protocol.adb:111:7]
  ; VAR Position : i32
  %t6 = load {ptr, ptr}, ptr %data_s12101
  %a.bounds = extractvalue {ptr, ptr} %t6, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  store i32 %a1.first, ptr %position_s12102
  ; [sparrow-valkey_protocol.adb:112:7]
  ; VAR Pending : i64
  %t10 = add i32 0, 1
  ; bound check omitted: the operands confine the value to Long
  %t11 = sext i32 %t10 to i64
  store i64 %t11, ptr %pending_s12103
  ; [sparrow-valkey_protocol.adb:113:7]
  ; VAR Total : i64
  %t12 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Long
  %t13 = sext i32 %t12 to i64
  store i64 %t13, ptr %total_s12104
  ; [sparrow-valkey_protocol.adb:115:7]
  ; IF statement
  ; -- evaluate condition
  %t15 = load {ptr, ptr}, ptr %data_s12101
  %a.bounds.16 = extractvalue {ptr, ptr} %t15, 1
  %a1.first.addr.17 = getelementptr inbounds i32, ptr %a.bounds.16, i32 0
  %a1.first.18 = load i32, ptr %a1.first.addr.17
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.16, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t21 = sext i32 %a1.first.18 to i64
  %t22 = sext i32 %a1.last to i64
  %t23 = sub i64 %t22, %t21
  %t24 = add i64 %t23, 1
  %t25 = icmp sgt i64 %t21, %t22
  %t26 = select i1 %t25, i64 0, i64 %t24
  %t27 = add i32 0, 0
  %t29 = sext i32 %t27 to i64
  %t28 = icmp eq i64 %t26, %t29
  %t30 = zext i1 %t28 to i8
  %t31 = icmp ne i8 %t30, 0
  br i1 %t31, label %L215, label %L216  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L215:
  ; [sparrow-valkey_protocol.adb:116:10]
  ; RETURN from Scan
  %t32 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t33 = getelementptr i8, ptr %t32, i64 0  ; field
  store i8 1, ptr %t33
  ret ptr %t32
L216:
  br label %L214
  ; -- END IF
L214:
  ; [sparrow-valkey_protocol.adb:118:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L217
  ; -- loop header (L217)
L217:
  br label %L218
  ; -- loop body (L218)
L218:
  ; [sparrow-valkey_protocol.adb:119:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-valkey_protocol.adb:120:13]
  ; CONST Item : ptr
  ; apply Element_At (function)
  %t37 = load {ptr, ptr}, ptr %data_s12101
  %t38 = load i32, ptr %position_s12102, !range !7
  %t39 = call i168 @sparrow__valkey_protocol__element_at_s3526941882({ptr, ptr} %t37, i32 %t38)
  store i168 %t39, ptr %t40, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %item_s12105, ptr %t40, i64 21, i1 false)
  ; [sparrow-valkey_protocol.adb:122:13]
  ; CASE statement
  ; -- evaluate selector expression
  %t43 = getelementptr i8, ptr %item_s12105, i64 0  ; field
  %t44 = load i8, ptr %t43  ; .Kind
  ; -- dispatch 4 alternative(s): 3 switch entry(s), 0 range compare(s)
  switch i8 %t44, label %L224 [ i8 6, label %L221 i8 7, label %L222 i8 5, label %L223 ]
  ; -- CASE alternative bodies
  ; -- alternative #1 body (L221)
L221:
  ; [sparrow-valkey_protocol.adb:124:19]
  ; RETURN from Scan
  %t45 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t46 = getelementptr i8, ptr %t45, i64 0  ; field
  store i8 1, ptr %t46
  ret ptr %t45
  ; -- alternative #2 body (L222)
L222:
  ; [sparrow-valkey_protocol.adb:126:19]
  ; RETURN from Scan
  %t48 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t49 = getelementptr i8, ptr %t48, i64 0  ; field
  store i8 2, ptr %t49
  ret ptr %t48
  ; -- alternative #3 body (L223)
L223:
  ; [sparrow-valkey_protocol.adb:128:19]
  ; IF statement
  ; -- evaluate condition
  %t52 = getelementptr i8, ptr %item_s12105, i64 9  ; field
  %t53 = load i64, ptr %t52  ; .Number
  %t55 = load i64, ptr %total_s12104
  %t57 = sext i32 1000000 to i64
  %t58 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t57, i64 %t55)
  %t59 = extractvalue {i64, i1} %t58, 0
  %t60 = extractvalue {i64, i1} %t58, 1
  br i1 %t60, label %L226, label %L227, !prof !0
L226:
  br label %L228
L228:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; arithmetic overflow
  unreachable
L227:
  %t62 = icmp sgt i64 %t53, %t59
  %t63 = zext i1 %t62 to i8
  %t64 = icmp ne i8 %t63, 0
  br i1 %t64, label %L229, label %L230  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L229:
  ; [sparrow-valkey_protocol.adb:129:22]
  ; RETURN from Scan
  %t65 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t66 = getelementptr i8, ptr %t65, i64 0  ; field
  store i8 2, ptr %t66
  ret ptr %t65
L230:
  br label %L225
  ; -- END IF
L225:
  ; [sparrow-valkey_protocol.adb:131:19]
  ; ASSIGN Total :=
  %t68 = load i64, ptr %total_s12104
  %t70 = getelementptr i8, ptr %item_s12105, i64 9  ; field
  %t71 = load i64, ptr %t70  ; .Number
  %t73 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t68, i64 %t71)
  %t74 = extractvalue {i64, i1} %t73, 0
  %t75 = extractvalue {i64, i1} %t73, 1
  br i1 %t75, label %L231, label %L232, !prof !0
L231:
  br label %L228  ; arithmetic overflow
L232:
  store i64 %t74, ptr %total_s12104  ; assignment
  ; [sparrow-valkey_protocol.adb:132:19]
  ; ASSIGN Pending :=
  %t77 = load i64, ptr %pending_s12103
  %t78 = add i32 0, 1
  %t80 = sext i32 %t78 to i64
  %t81 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t77, i64 %t80)
  %t82 = extractvalue {i64, i1} %t81, 0
  %t83 = extractvalue {i64, i1} %t81, 1
  br i1 %t83, label %L233, label %L234, !prof !0
L233:
  br label %L228  ; arithmetic overflow
L234:
  %t85 = getelementptr i8, ptr %item_s12105, i64 9  ; field
  %t86 = load i64, ptr %t85  ; .Number
  %t88 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t82, i64 %t86)
  %t89 = extractvalue {i64, i1} %t88, 0
  %t90 = extractvalue {i64, i1} %t88, 1
  br i1 %t90, label %L235, label %L236, !prof !0
L235:
  br label %L228  ; arithmetic overflow
L236:
  store i64 %t89, ptr %pending_s12103  ; assignment
  br label %L220
  ; -- alternative #4 body (L224)
L224:
  ; [sparrow-valkey_protocol.adb:134:19]
  ; ASSIGN Pending :=
  %t92 = load i64, ptr %pending_s12103
  %t93 = add i32 0, 1
  %t95 = sext i32 %t93 to i64
  %t96 = call {i64, i1} @llvm.ssub.with.overflow.i64(i64 %t92, i64 %t95)
  %t97 = extractvalue {i64, i1} %t96, 0
  %t98 = extractvalue {i64, i1} %t96, 1
  br i1 %t98, label %L237, label %L238, !prof !0
L237:
  br label %L228  ; arithmetic overflow
L238:
  store i64 %t97, ptr %pending_s12103  ; assignment
  br label %L220
  ; -- END CASE (L220)
L220:
  ; [sparrow-valkey_protocol.adb:136:13]
  ; IF statement
  ; -- evaluate condition
  %t100 = load i64, ptr %pending_s12103
  %t101 = add i32 0, 0
  %t103 = sext i32 %t101 to i64
  %t102 = icmp eq i64 %t100, %t103
  %t104 = zext i1 %t102 to i8
  %t105 = icmp ne i8 %t104, 0
  br i1 %t105, label %L240, label %L241  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L240:
  ; [sparrow-valkey_protocol.adb:137:16]
  ; RETURN from Scan
  %t106 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t107 = getelementptr i8, ptr %t106, i64 0  ; field
  store i8 0, ptr %t107
  %t109 = getelementptr i8, ptr %t106, i64 1  ; field
  %t111 = getelementptr i8, ptr %item_s12105, i64 17  ; field
  %t112 = load i32, ptr %t111  ; .Next
  %t114 = load {ptr, ptr}, ptr %data_s12101
  %a.bounds.115 = extractvalue {ptr, ptr} %t114, 1
  %a1.first.addr.116 = getelementptr inbounds i32, ptr %a.bounds.115, i32 0
  %a1.first.117 = load i32, ptr %a1.first.addr.116
  %t119 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t112, i32 %a1.first.117)
  %t120 = extractvalue {i32, i1} %t119, 0
  %t121 = extractvalue {i32, i1} %t119, 1
  br i1 %t121, label %L242, label %L243, !prof !0
L242:
  br label %L228  ; arithmetic overflow
L243:
  store i32 %t120, ptr %t109
  ret ptr %t106

  ; -- ELSIF #1
  ; [sparrow-valkey_protocol.adb:138:13]
L241:
  %t123 = getelementptr i8, ptr %item_s12105, i64 17  ; field
  %t124 = load i32, ptr %t123  ; .Next
  %t126 = load {ptr, ptr}, ptr %data_s12101
  %a.bounds.127 = extractvalue {ptr, ptr} %t126, 1
  %a1.last.addr.128 = getelementptr inbounds i32, ptr %a.bounds.127, i32 1
  %a1.last.129 = load i32, ptr %a1.last.addr.128
  %t130 = icmp sgt i32 %t124, %a1.last.129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br i1 %t132, label %L244, label %L245  ; ELSIF cond
L244:
  ; [sparrow-valkey_protocol.adb:139:16]
  ; RETURN from Scan
  %t133 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t134 = getelementptr i8, ptr %t133, i64 0  ; field
  store i8 1, ptr %t134
  ret ptr %t133

  ; -- ELSIF #2
  ; [sparrow-valkey_protocol.adb:140:13]
L245:
  %t136 = load i64, ptr %pending_s12103
  %t137 = add i32 0, 1000001
  %t139 = sext i32 %t137 to i64
  %t138 = icmp sgt i64 %t136, %t139
  %t140 = zext i1 %t138 to i8
  %t141 = icmp ne i8 %t140, 0
  br i1 %t141, label %L246, label %L247  ; ELSIF cond
L246:
  ; [sparrow-valkey_protocol.adb:141:16]
  ; RETURN from Scan
  %t142 = call ptr @__ada_sec_stack_alloc(i64 5)  ; the result, built where it is returned
  %t143 = getelementptr i8, ptr %t142, i64 0  ; field
  store i8 2, ptr %t143
  ret ptr %t142
L247:
  br label %L239
  ; -- END IF
L239:
  ; [sparrow-valkey_protocol.adb:143:13]
  ; ASSIGN Position :=
  %t146 = getelementptr i8, ptr %item_s12105, i64 17  ; field
  %t147 = load i32, ptr %t146  ; .Next
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t147, ptr %position_s12102  ; assignment
  ; -- back to loop header
  br label %L217
  ; -- END LOOP (L219)
L219:
  br label %L248
L248:
  %t149 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t149)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Header
  ; [sparrow-valkey_protocol.adb:148:4]
; ============================================================
define {ptr, ptr} @sparrow__valkey_protocol__header_s4000210170(i32 %p0) inlinehint {
entry:
  %count_s12106 = alloca i32
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L250, label %L249, !prof !1  ; stack extent probe
L249:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L250
L250:
  store i32 %p0, ptr %count_s12106
  ; [sparrow-valkey_protocol.adb:149:42]
  ; RETURN from Header
  %t5 = getelementptr [1 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t5, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd1, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t8 = load i32, ptr %count_s12106, !range !7
  ; bound check omitted: the operands confine the value to Long
  %t9 = sext i32 %t8 to i64
  %t10 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t9)
  %t11 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.18 = extractvalue {ptr, ptr} %t10, 1
  %a1.first.addr.19 = getelementptr inbounds i32, ptr %a.bounds.18, i32 0
  %a1.first.20 = load i32, ptr %a1.first.addr.19
  %a1.last.addr.21 = getelementptr inbounds i32, ptr %a.bounds.18, i32 1
  %a1.last.22 = load i32, ptr %a1.last.addr.21
  %a.data.23 = extractvalue {ptr, ptr} %t10, 0
  %a.bounds.24 = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr.25 = getelementptr inbounds i32, ptr %a.bounds.24, i32 0
  %a1.first.26 = load i32, ptr %a1.first.addr.25
  %a1.last.addr.27 = getelementptr inbounds i32, ptr %a.bounds.24, i32 1
  %a1.last.28 = load i32, ptr %a1.last.addr.27
  %a.data.29 = extractvalue {ptr, ptr} %t11, 0
  %t30 = sext i32 %a1.first to i64
  %t31 = sext i32 %a1.last to i64
  %t32 = sub i64 %t31, %t30
  %t33 = add i64 %t32, 1
  %t34 = icmp sgt i64 %t30, %t31
  %t35 = select i1 %t34, i64 0, i64 %t33
  %t36 = sext i32 %a1.first.20 to i64
  %t37 = sext i32 %a1.last.22 to i64
  %t38 = sub i64 %t37, %t36
  %t39 = add i64 %t38, 1
  %t40 = icmp sgt i64 %t36, %t37
  %t41 = select i1 %t40, i64 0, i64 %t39
  %t42 = add i64 %t35, %t41
  %t43 = sext i32 %a1.first.26 to i64
  %t44 = sext i32 %a1.last.28 to i64
  %t45 = sub i64 %t44, %t43
  %t46 = add i64 %t45, 1
  %t47 = icmp sgt i64 %t43, %t44
  %t48 = select i1 %t47, i64 0, i64 %t46
  %t49 = add i64 %t42, %t48
  %t50 = icmp eq i64 %t35, 0
  %t51 = select i1 %t50, i32 %a1.first.20, i32 %a1.first  ; result low (null-left → right's low)
  %t52 = icmp eq i64 %t42, 0
  %t53 = select i1 %t52, i32 %a1.first.26, i32 %t51  ; result low (null-left → right's low)
  %t54 = sext i32 %t53 to i64
  %t55 = add i64 %t54, %t49
  %t56 = sub i64 %t55, 1  ; low + total_len - 1
  %t57 = sext i32 %a1.last.28 to i64
  %t58 = select i1 %t52, i64 %t57, i64 %t56  ; result high (null-left → right's high)
  %t59 = icmp ne i64 %t49, 0
  %t61 = sext i32 2147483647 to i64
  %t62 = icmp sgt i64 %t58, %t61
  %t63 = and i1 %t62, %t59  ; upper-bound check (non-null result)
  br i1 %t63, label %L251, label %L252, !prof !0
L251:
  br label %L253
L253:
  %t64 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t64)  ; catenation result upper bound exceeds index subtype
  unreachable
L252:
  %a.block.bytes = add i64 %t49, 8  ; bounds and elements together
  %a.bounds.66 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.67 = getelementptr i8, ptr %a.bounds.66, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.67, ptr %a.data, i64 %t35, i1 false)
  %t68 = getelementptr i8, ptr %a.data.67, i64 %t35
  call void @llvm.memcpy.p0.p0.i64(ptr %t68, ptr %a.data.23, i64 %t41, i1 false)
  %t69 = add i64 %t35, %t41  ; past operand 2
  %t70 = getelementptr i8, ptr %a.data.67, i64 %t69
  call void @llvm.memcpy.p0.p0.i64(ptr %t70, ptr %a.data.29, i64 %t48, i1 false)
  %t71 = trunc i64 %t58 to i32
  %a1.first.addr.72 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  store i32 %t53, ptr %a1.first.addr.72
  %a1.last.addr.73 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  store i32 %t71, ptr %a1.last.addr.73
  %fat.data.74 = insertvalue {ptr, ptr} undef, ptr %a.data.67, 0
  %fat.75 = insertvalue {ptr, ptr} %fat.data.74, ptr %a.bounds.66, 1
  ret {ptr, ptr} %fat.75
}


; ============================================================
; PROCEDURE Append_Argument
  ; [sparrow-valkey_protocol.adb:151:4]
; ============================================================
define void @sparrow__valkey_protocol__append_argument_s3228682939(ptr nonnull noalias dereferenceable(21) %p0, {ptr, ptr} %p1) {
entry:
  %argument_s12108 = alloca {ptr, ptr}
  %ss.mark = alloca { ptr, i64, i64 }
  ; recursion probe: the frame is already allocated here
  %stack.now = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr = ptrtoint ptr %stack.now to i64
  %stack.floor = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits = icmp ugt i64 %stack.now.addr, %stack.floor
  br i1 %stack.fits, label %L255, label %L254, !prof !1  ; stack extent probe
L254:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L255
L255:
  %to_s12107 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  store {ptr, ptr} %p1, ptr %argument_s12108
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-valkey_protocol.adb:152:7]
  ; CALL Append
  ; apply Append (procedure)
  %t8 = getelementptr [1 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t8, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd2, 1
  ; apply Decimal_Image (function)
  ; apply Long (type conversion)
  %t12 = load {ptr, ptr}, ptr %argument_s12108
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
  %t24 = call {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64 %t23)
  %t25 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  %a.bounds.26 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.27 = getelementptr inbounds i32, ptr %a.bounds.26, i32 0
  %a1.first.28 = load i32, ptr %a1.first.addr.27
  %a1.last.addr.29 = getelementptr inbounds i32, ptr %a.bounds.26, i32 1
  %a1.last.30 = load i32, ptr %a1.last.addr.29
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.32 = extractvalue {ptr, ptr} %t24, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds.32, i32 0
  %a1.first.34 = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds.32, i32 1
  %a1.last.36 = load i32, ptr %a1.last.addr.35
  %a.data.37 = extractvalue {ptr, ptr} %t24, 0
  %a.bounds.38 = extractvalue {ptr, ptr} %t25, 1
  %a1.first.addr.39 = getelementptr inbounds i32, ptr %a.bounds.38, i32 0
  %a1.first.40 = load i32, ptr %a1.first.addr.39
  %a1.last.addr.41 = getelementptr inbounds i32, ptr %a.bounds.38, i32 1
  %a1.last.42 = load i32, ptr %a1.last.addr.41
  %a.data.43 = extractvalue {ptr, ptr} %t25, 0
  %t44 = sext i32 %a1.first.28 to i64
  %t45 = sext i32 %a1.last.30 to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = sext i32 %a1.first.34 to i64
  %t51 = sext i32 %a1.last.36 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = add i64 %t49, %t55
  %t57 = sext i32 %a1.first.40 to i64
  %t58 = sext i32 %a1.last.42 to i64
  %t59 = sub i64 %t58, %t57
  %t60 = add i64 %t59, 1
  %t61 = icmp sgt i64 %t57, %t58
  %t62 = select i1 %t61, i64 0, i64 %t60
  %t63 = add i64 %t56, %t62
  %t64 = icmp eq i64 %t49, 0
  %t65 = select i1 %t64, i32 %a1.first.34, i32 %a1.first.28  ; result low (null-left → right's low)
  %t66 = icmp eq i64 %t56, 0
  %t67 = select i1 %t66, i32 %a1.first.40, i32 %t65  ; result low (null-left → right's low)
  %t68 = sext i32 %t67 to i64
  %t69 = add i64 %t68, %t63
  %t70 = sub i64 %t69, 1  ; low + total_len - 1
  %t71 = sext i32 %a1.last.42 to i64
  %t72 = select i1 %t66, i64 %t71, i64 %t70  ; result high (null-left → right's high)
  %t73 = icmp ne i64 %t63, 0
  %t75 = sext i32 2147483647 to i64
  %t76 = icmp sgt i64 %t72, %t75
  %t77 = and i1 %t76, %t73  ; upper-bound check (non-null result)
  br i1 %t77, label %L256, label %L257, !prof !0
L256:
  br label %L258
L258:
  %t78 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t78)  ; catenation result upper bound exceeds index subtype
  unreachable
L257:
  %a.block.bytes = add i64 %t63, 8  ; bounds and elements together
  %a.bounds.80 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.81 = getelementptr i8, ptr %a.bounds.80, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.81, ptr %a.data, i64 %t49, i1 false)
  %t82 = getelementptr i8, ptr %a.data.81, i64 %t49
  call void @llvm.memcpy.p0.p0.i64(ptr %t82, ptr %a.data.37, i64 %t55, i1 false)
  %t83 = add i64 %t49, %t55  ; past operand 2
  %t84 = getelementptr i8, ptr %a.data.81, i64 %t83
  call void @llvm.memcpy.p0.p0.i64(ptr %t84, ptr %a.data.43, i64 %t62, i1 false)
  %t85 = trunc i64 %t72 to i32
  %a1.first.addr.86 = getelementptr inbounds i32, ptr %a.bounds.80, i32 0
  store i32 %t67, ptr %a1.first.addr.86
  %a1.last.addr.87 = getelementptr inbounds i32, ptr %a.bounds.80, i32 1
  store i32 %t85, ptr %a1.last.addr.87
  %fat.data.88 = insertvalue {ptr, ptr} undef, ptr %a.data.81, 0
  %fat.89 = insertvalue {ptr, ptr} %fat.data.88, ptr %a.bounds.80, 1
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12107, {ptr, ptr} %fat.89)
  ; [sparrow-valkey_protocol.adb:153:7]
  ; CALL Append
  ; apply Append (procedure)
  %t91 = load {ptr, ptr}, ptr %argument_s12108
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12107, {ptr, ptr} %t91)
  ; [sparrow-valkey_protocol.adb:154:7]
  ; CALL Append
  ; apply Append (procedure)
  %t93 = load {ptr, ptr}, ptr @sparrow__valkey_protocol__crlf
  call void @sparrow__buffers__append_s3228682939(ptr %to_s12107, {ptr, ptr} %t93)
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  ret void
}


; Package body elaboration
define void @sparrow__valkey_protocol___elab() {
entry:
  %t6 = alloca [2 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; elaborate CRLF
  %t5 = getelementptr i8, ptr @sparrow__valkey_protocol__crlf.data, i64 0
  %t10 = zext i8 13 to i32
  %t11 = icmp sge i32 %t10, 0
  %t12 = icmp sle i32 %t10, 255
  %t13 = and i1 %t11, %t12
  br i1 %t13, label %L262, label %L261, !prof !1
L261:
  br label %L263
L263:
  %t14 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t14)  ; bound check
  unreachable
L262:
  %t15 = getelementptr i8, ptr %t6, i32 0
  store i8 13, ptr %t15
  %t19 = zext i8 10 to i32
  %t20 = icmp sge i32 %t19, 0
  %t21 = icmp sle i32 %t19, 255
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L265, label %L264, !prof !1
L264:
  br label %L263  ; bound check
L265:
  %t23 = getelementptr i8, ptr %t6, i32 1
  store i8 10, ptr %t23
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 2, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.33 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.33
  %a1.last.addr.35 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.35
  %t37 = sext i32 %a1.first to i64
  %t38 = sext i32 %a1.last to i64
  %t39 = sub i64 %t38, %t37
  %t40 = add i64 %t39, 1
  %t41 = icmp sgt i64 %t37, %t38
  %t42 = select i1 %t41, i64 0, i64 %t40
  %t43 = icmp slt i64 %t42, 0
  %t44 = select i1 %t43, i64 0, i64 %t42
  call void @llvm.memmove.p0.p0.i64(ptr %t5, ptr %a.data, i64 %t44, i1 false)
  store i1 true, ptr @sparrow__valkey_protocol__element_at_s3526941882.elab  ; Element_At body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__scan_s3792768632.elab  ; Scan body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__header_s4000210170.elab  ; Header body elaborated
  store i1 true, ptr @sparrow__valkey_protocol__append_argument_s3228682939.elab  ; Append_Argument body elaborated
  store i1 true, ptr @sparrow__valkey_protocol.elab  ; Valkey_Protocol body elaborated
  ret void
}


; String constants
@sparrow__valkey_protocol.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__element_at_s3526941882.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__scan_s3792768632.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__header_s4000210170.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__append_argument_s3228682939.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__line_end_s2920819091.elab = linkonce_odr global i1 false
@sparrow__valkey_protocol__number_of_s2387233244.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [1 x i8] c"*", align 2
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str2 = private unnamed_addr constant [1 x i8] c"$", align 2
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L687, label %L686, !prof !1  ; stack extent probe
L686:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L687
L687:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L689, label %L688, !prof !1
L688:
  br label %L690
L690:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L689:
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
@sparrow__encoding__empty = external global [8 x i8]  ; SEPARATE-boundary data
declare {ptr, ptr} @sparrow__encoding__decimal_image_s3903280918(i64)  ; SEPARATE-boundary callee
declare void @sparrow__buffers__append_s3228682939(ptr nonnull dereferenceable(21), {ptr, ptr})  ; SEPARATE-boundary callee
!7 = !{i32 1, i32 -2147483648}
!8 = !{i8 0, i8 2}
!9 = !{i32 0, i32 -2147483648}
!10 = !{i8 0, i8 3}
