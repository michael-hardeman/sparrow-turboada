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
@__exc.sparrow__os__use_error = linkonce_odr constant [21 x i8] c"SPARROW.OS.USE_ERROR\00"
@__exc.interfaces__c__terminator_error = linkonce_odr constant [30 x i8] c"INTERFACES.C.TERMINATOR_ERROR\00"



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

  ; [sparrow-io-addresses.ads:17:4]
  ; [sparrow-io-addresses.ads:18:4]
  ; [sparrow-io-addresses.ads:19:4]
  ; [sparrow-io-addresses.ads:20:4]
  ; [sparrow-io-addresses.ads:54:4]
  ; CONST Any_IPv4 : ptr
@sparrow__io__addresses__any_ipv4 = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-addresses.ads:55:4]
  ; CONST Any_IPv6 : ptr
@sparrow__io__addresses__any_ipv6 = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-addresses.ads:56:4]
  ; CONST Loopback : ptr
@sparrow__io__addresses__loopback = global [17 x i8] zeroinitializer, align 8
  ; [sparrow-io-addresses.ads:57:4]
  ; CONST Loopback_IPv6 : ptr
@sparrow__io__addresses__loopback_ipv6 = global [17 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Family_Of
  ; [sparrow-io-addresses.ads:59:4]
; ============================================================
define i8 @sparrow__io__addresses__family_of_s2663529974(ptr nonnull readonly dereferenceable(17) %p0) inlinehint nounwind uwtable {
entry:
  %address_s12147 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.ads:59:79]
  ; RETURN from Family_Of
  %t6 = getelementptr i8, ptr %address_s12147, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Family
  ; bound check omitted: the operands confine the value to Address_Family
  ret i8 %t7
}


; ============================================================
; FUNCTION IPv4
  ; [sparrow-io-addresses.adb:9:4]
; ============================================================
define i136 @sparrow__io__addresses__ipv4_s2192704920(i8 %p0, i8 %p1, i8 %p2, i8 %p3) inlinehint nounwind uwtable {
entry:
  %first_s12274 = alloca i8
  %second_s12275 = alloca i8
  %third_s12276 = alloca i8
  %fourth_s12277 = alloca i8
  %t5 = alloca [17 x i8]  ; record aggregate
  store i8 %p0, ptr %first_s12274
  store i8 %p1, ptr %second_s12275
  store i8 %p2, ptr %third_s12276
  store i8 %p3, ptr %fourth_s12277
  ; [sparrow-io-addresses.adb:10:7]
  ; RETURN from IPv4
  %t6 = getelementptr i8, ptr %t5, i64 0  ; field
  store i8 0, ptr %t6
  %t8 = getelementptr i8, ptr %t5, i64 1  ; field
  %t11 = load i8, ptr %first_s12274
  %t12 = getelementptr i8, ptr %t8, i32 0
  store i8 %t11, ptr %t12
  %t13 = load i8, ptr %second_s12275
  %t14 = getelementptr i8, ptr %t8, i32 1
  store i8 %t13, ptr %t14
  %t15 = load i8, ptr %third_s12276
  %t16 = getelementptr i8, ptr %t8, i32 2
  store i8 %t15, ptr %t16
  %t17 = load i8, ptr %fourth_s12277
  %t18 = getelementptr i8, ptr %t8, i32 3
  store i8 %t17, ptr %t18
  %agg.fill.addr = getelementptr inbounds i8, ptr %t8, i64 4  ; &aggregate component 4
  call void @llvm.memset.p0.i64(ptr %agg.fill.addr, i8 0, i64 12, i1 false)  ; aggregate components 4 .. 15
  %t22 = load i136, ptr %t5, align 1  ; the result travels in registers
  ret i136 %t22
}


; ============================================================
; FUNCTION Bytes
  ; [sparrow-io-addresses.adb:12:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__bytes_s3768918547(ptr nonnull readonly nocapture dereferenceable(17) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %address_s12278 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:13:7]
  ; RETURN from Bytes
  ; [sparrow-io-addresses.adb:13:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t6 = getelementptr i8, ptr %address_s12278, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Family
  %t9 = icmp eq i8 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L8, label %L9  ; IF expression condition
L8:
  %t13 = getelementptr i8, ptr %address_s12278, i64 1  ; field
  %t14 = add i32 0, 1
  %t15 = add i32 0, 4
  %t18 = icmp slt i32 %t14, 1
  %t19 = icmp sgt i32 %t14, 16
  %t20 = or i1 %t18, %t19
  %t21 = icmp slt i32 %t15, 1
  %t22 = or i1 %t20, %t21
  %t23 = icmp sgt i32 %t15, 16
  %t24 = or i1 %t22, %t23
  %t25 = icmp sle i32 %t14, %t15
  %t26 = and i1 %t24, %t25
  br i1 %t26, label %L10, label %L11, !prof !0
L10:
  br label %L12
L12:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; slice bound outside array
  unreachable
L11:
  %t28 = sub i32 %t14, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t13, i32 %t28  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t14, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t15, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  br label %L13
L13:
  br label %L7
L9:
  %t36 = getelementptr i8, ptr %address_s12278, i64 1  ; field
  %fat.data.37 = insertvalue {ptr, ptr} undef, ptr %t36, 0
  %fat.38 = insertvalue {ptr, ptr} %fat.data.37, ptr @.bnd1, 1
  br label %L14
L14:
  br label %L7
L7:
  %t39 = phi {ptr, ptr} [ %fat, %L13 ], [ %fat.38, %L14 ]
  %a.data = extractvalue {ptr, ptr} %t39, 0
  %a.bounds = extractvalue {ptr, ptr} %t39, 1
  %a1.first.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.42
  %a1.last.addr.44 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.44
  %t46 = sext i32 %a1.first to i64
  %t47 = sext i32 %a1.last to i64
  %t48 = sub i64 %t47, %t46
  %t49 = add i64 %t48, 1
  %t50 = icmp sgt i64 %t46, %t47
  %t51 = select i1 %t50, i64 0, i64 %t49
  %t52 = mul i64 %t51, 1
  %a.block.bytes = add i64 %t52, 8  ; bounds and elements together
  %a.bounds.54 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.55 = getelementptr i8, ptr %a.bounds.54, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.54, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.55, ptr %a.data, i64 %t52, i1 false)
  %fat.data.56 = insertvalue {ptr, ptr} undef, ptr %a.data.55, 0
  %fat.57 = insertvalue {ptr, ptr} %fat.data.56, ptr %a.bounds.54, 1
  ret {ptr, ptr} %fat.57
}


; ============================================================
; FUNCTION From_Bytes
  ; [sparrow-io-addresses.adb:15:4]
; ============================================================
define i136 @sparrow__io__addresses__from_bytes_s2929257355({ptr, ptr} %p0) {
entry:
  %raw_s12279 = alloca {ptr, ptr}
  %result_s12280 = alloca [17 x i8], align 8  ; record type
  store {ptr, ptr} %p0, ptr %raw_s12279
  ; [sparrow-io-addresses.adb:16:7]
  ; VAR Result : ptr
  %t6 = getelementptr i8, ptr %result_s12280, i64 0  ; field
  ; [sparrow-io-addresses.adb:16:42]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t8 = load {ptr, ptr}, ptr %raw_s12279
  %a.bounds = extractvalue {ptr, ptr} %t8, 1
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
  %t20 = add i32 0, 4
  %t22 = sext i32 %t20 to i64
  %t21 = icmp eq i64 %t19, %t22
  %t23 = zext i1 %t21 to i8
  %t24 = icmp ne i8 %t23, 0
  br i1 %t24, label %L18, label %L19  ; IF expression condition
L18:
  br label %L20
L20:
  br label %L17
L19:
  br label %L21
L21:
  br label %L17
L17:
  %t27 = phi i8 [ 0, %L20 ], [ 1, %L21 ]
  store i8 %t27, ptr %t6
  %t28 = getelementptr i8, ptr %result_s12280, i64 1  ; field
  call void @llvm.memset.p0.i64(ptr %t28, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  ; [sparrow-io-addresses.adb:18:7]
  ; ASSIGN indexed/slice :=
  %t34 = getelementptr i8, ptr %result_s12280, i64 1  ; field
  %t35 = add i32 0, 1
  %t37 = load {ptr, ptr}, ptr %raw_s12279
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
  %t49 = sext i32 %t35 to i64
  %t52 = icmp slt i64 %t49, 1
  %t53 = icmp sgt i64 %t49, 16
  %t54 = or i1 %t52, %t53
  %t55 = icmp slt i64 %t48, 1
  %t56 = or i1 %t54, %t55
  %t57 = icmp sgt i64 %t48, 16
  %t58 = or i1 %t56, %t57
  %t59 = icmp sle i64 %t49, %t48
  %t60 = and i1 %t58, %t59
  br i1 %t60, label %L22, label %L23, !prof !0
L22:
  br label %L24
L24:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; slice bound outside array
  unreachable
L23:
  %t62 = sub i64 %t49, 1  ; slice start - array low
  %t63 = sext i64 %t49 to i128
  %t64 = sext i64 %t48 to i128
  %t65 = sub i128 %t64, %t63
  %t66 = add i128 %t65, 1
  %t67 = icmp sgt i128 %t63, %t64
  %t68 = select i1 %t67, i128 0, i128 %t66
  %t69 = trunc i128 %t68 to i64
  %t70 = load {ptr, ptr}, ptr %raw_s12279
  %a.data = extractvalue {ptr, ptr} %t70, 0
  %a.bounds.74 = extractvalue {ptr, ptr} %t70, 1
  %a1.first.addr.75 = getelementptr inbounds i32, ptr %a.bounds.74, i32 0
  %a1.first.76 = load i32, ptr %a1.first.addr.75
  %a1.last.addr.77 = getelementptr inbounds i32, ptr %a.bounds.74, i32 1
  %a1.last.78 = load i32, ptr %a1.last.addr.77
  %t79 = sext i32 %a1.first.76 to i64
  %t80 = sext i32 %a1.last.78 to i64
  %t81 = sub i64 %t80, %t79
  %t82 = add i64 %t81, 1
  %t83 = icmp sgt i64 %t79, %t80
  %t84 = select i1 %t83, i64 0, i64 %t82
  %t85 = icmp ne i64 %t84, %t69
  br i1 %t85, label %L25, label %L26, !prof !0
L25:
  br label %L24  ; length check failed
L26:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %t34, i64 %t62  ; &A (component)
  %a.elt.addr.87 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.87, i64 %t69, i1 false)
  ; [sparrow-io-addresses.adb:19:7]
  ; RETURN from From_Bytes
  %t89 = load i136, ptr %result_s12280, align 1  ; the result travels in registers
  ret i136 %t89
}


; ============================================================
; FUNCTION Is_Any
  ; [sparrow-io-addresses.adb:22:4]
; ============================================================
define i8 @sparrow__io__addresses__is_any_s3357759813(ptr nonnull readonly nocapture dereferenceable(17) %p0) inlinehint nounwind uwtable {
entry:
  %t6 = alloca i8
  %byte__component_s12356 = alloca ptr  ; the component this iteration names
  %t7 = alloca i64  ; which component the iteration is at
  %address_s12281 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:22:62]
  ; RETURN from Is_Any
  ; [sparrow-io-addresses.adb:22:62]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t6
  ; [sparrow-io-addresses.adb:22:62]
  ; FOR Byte OF  ... LOOP
  ; -- where the component Byte names lives
  ; -- the array, evaluated once
  %t9 = getelementptr i8, ptr %address_s12281, i64 1  ; field
  %Byte.last = sub i64 16, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Byte.none = icmp sle i64 16, 0
  br i1 %Byte.none, label %L34, label %L31, !prof !5  ; -> loop.exit / loop.init
L31:
  store i64 0, ptr %t7
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L32
L32:
  %t15 = load i64, ptr %t7
  %a.elt.addr = getelementptr inbounds i8, ptr %t9, i64 %t15  ; &A (I)
  store ptr %a.elt.addr, ptr %byte__component_s12356  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t18 = load ptr, ptr %byte__component_s12356  ; renamed address
  %t17 = load i8, ptr %t18
  %t19 = add i32 0, 0
  %t21 = zext i8 %t17 to i32
  %t20 = icmp eq i32 %t21, %t19
  %t22 = zext i1 %t20 to i8
  %t23 = icmp ne i8 %t22, 0
  br i1 %t23, label %L35, label %L36  ; the predicate decides / the domain goes on
L36:
  br label %L30
L35:
  br label %L33
L33:
  %t24 = icmp eq i64 %t15, %Byte.last
  br i1 %t24, label %L34, label %L37  ; -> loop.exit / loop.inc
L37:
  %t25 = add nsw i64 %t15, 1
  store i64 %t25, ptr %t7
  br label %L32
L34:
  br label %L29
  ; -- the predicate decided the value before the domain ran out
L30:
  store i8 0, ptr %t6
  br label %L29
L29:
  %t26 = load i8, ptr %t6
  ret i8 %t26
}


; ============================================================
; FUNCTION Is_Mapped
  ; [sparrow-io-addresses.adb:24:4]
; ============================================================
define i8 @sparrow__io__addresses__is_mapped_s3357759813(ptr nonnull readonly nocapture dereferenceable(17) %p0) inlinehint nounwind uwtable {
entry:
  %t13 = alloca i8
  %index_s12357 = alloca i32  ; loop parameter
  %address_s12285 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:27:39]
  ; RETURN from Is_Mapped
  %t6 = getelementptr i8, ptr %address_s12285, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Family
  %t9 = icmp eq i8 %t7, 1
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br label %Landthen_check42
Landthen_check42:
  br i1 %t11, label %Landthen_right40, label %Landthen_done41
Landthen_right40:
  ; [sparrow-io-addresses.adb:26:17]
  ; FOR ALL ... => quantified expression
  store i8 1, ptr %t13
  ; [sparrow-io-addresses.adb:26:17]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t14 = add i32 0, 1
  %t15 = add i32 0, 10
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t14, %t15
  br i1 %Index.range.null, label %L48, label %L45, !prof !5  ; -> loop.exit / loop.init
L45:
  store i32 %t14, ptr %index_s12357
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L46
L46:
  %t18 = load i32, ptr %index_s12357
  ; -- the predicate, for this value of the loop parameter
  %t20 = getelementptr i8, ptr %address_s12285, i64 1  ; field
  %t21 = load i32, ptr %index_s12357, !range !7
  %t22 = zext i32 %t21 to i64
  %elt.offset = sub nsw i64 %t22, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %t20, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t26 = add i32 0, 0
  %t28 = zext i8 %a.elt to i32
  %t27 = icmp eq i32 %t28, %t26
  %t29 = zext i1 %t27 to i8
  %t30 = icmp ne i8 %t29, 0
  br i1 %t30, label %L49, label %L50  ; the predicate decides / the domain goes on
L50:
  br label %L44
L49:
  br label %L47
L47:
  %Index.at.last = icmp eq i32 %t18, %t15
  br i1 %Index.at.last, label %L48, label %L51  ; -> loop.exit / loop.inc
L51:
  %t32 = add nsw i32 %t18, 1
  store i32 %t32, ptr %index_s12357
  br label %L46
L48:
  br label %L43
  ; -- the predicate decided the value before the domain ran out
L44:
  store i8 0, ptr %t13
  br label %L43
L43:
  %t33 = load i8, ptr %t13
  %t34 = icmp ne i8 %t33, 0
  br label %Landthen_merge52
Landthen_merge52:
  br label %Landthen_done41
Landthen_done41:
  %t35 = phi i1 [ false, %Landthen_check42 ], [ %t34, %Landthen_merge52 ]
  %t36 = zext i1 %t35 to i8
  %t37 = icmp ne i8 %t36, 0
  br label %Landthen_check55
Landthen_check55:
  br i1 %t37, label %Landthen_right53, label %Landthen_done54
Landthen_right53:
  %t39 = getelementptr i8, ptr %address_s12285, i64 1  ; field
  %t40 = add i32 0, 11
  %t41 = zext i32 %t40 to i64
  %elt.offset.42 = sub nsw i64 %t41, 1  ; index - A'FIRST
  %a.elt.addr.43 = getelementptr inbounds i8, ptr %t39, i64 %elt.offset.42  ; &A (I)
  %a.elt.44 = load i8, ptr %a.elt.addr.43  ; A (I)
  %t45 = add i32 0, 255
  %t47 = zext i8 %a.elt.44 to i32
  %t46 = icmp eq i32 %t47, %t45
  %t48 = zext i1 %t46 to i8
  %t49 = icmp ne i8 %t48, 0
  br label %Landthen_merge56
Landthen_merge56:
  br label %Landthen_done54
Landthen_done54:
  %t50 = phi i1 [ false, %Landthen_check55 ], [ %t49, %Landthen_merge56 ]
  %t51 = zext i1 %t50 to i8
  %t52 = icmp ne i8 %t51, 0
  br label %Landthen_check59
Landthen_check59:
  br i1 %t52, label %Landthen_right57, label %Landthen_done58
Landthen_right57:
  %t54 = getelementptr i8, ptr %address_s12285, i64 1  ; field
  %t55 = add i32 0, 12
  %t56 = zext i32 %t55 to i64
  %elt.offset.57 = sub nsw i64 %t56, 1  ; index - A'FIRST
  %a.elt.addr.58 = getelementptr inbounds i8, ptr %t54, i64 %elt.offset.57  ; &A (I)
  %a.elt.59 = load i8, ptr %a.elt.addr.58  ; A (I)
  %t60 = add i32 0, 255
  %t62 = zext i8 %a.elt.59 to i32
  %t61 = icmp eq i32 %t62, %t60
  %t63 = zext i1 %t61 to i8
  %t64 = icmp ne i8 %t63, 0
  br label %Landthen_merge60
Landthen_merge60:
  br label %Landthen_done58
Landthen_done58:
  %t65 = phi i1 [ false, %Landthen_check59 ], [ %t64, %Landthen_merge60 ]
  %t66 = zext i1 %t65 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t66
}


; ============================================================
; FUNCTION Unmapped
  ; [sparrow-io-addresses.adb:29:4]
; ============================================================
define i136 @sparrow__io__addresses__unmapped_s3718223637(ptr nonnull readonly nocapture dereferenceable(17) %p0) inlinehint {
entry:
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t32 = alloca i136, align 8  ; the result came back as a value
  %address_s12287 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:30:7]
  ; RETURN from Unmapped
  ; [sparrow-io-addresses.adb:30:7]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  ; apply Is_Mapped (function)
  %t6 = call i8 @sparrow__io__addresses__is_mapped_s3357759813(ptr %address_s12287)
  %t7 = icmp ne i8 %t6, 0
  br i1 %t7, label %L64, label %L65  ; IF expression condition
L64:
  ; apply From_Bytes (function)
  %t9 = getelementptr i8, ptr %address_s12287, i64 1  ; field
  %t10 = add i32 0, 13
  %t11 = add i32 0, 16
  %t14 = icmp slt i32 %t10, 1
  %t15 = icmp sgt i32 %t10, 16
  %t16 = or i1 %t14, %t15
  %t17 = icmp slt i32 %t11, 1
  %t18 = or i1 %t16, %t17
  %t19 = icmp sgt i32 %t11, 16
  %t20 = or i1 %t18, %t19
  %t21 = icmp sle i32 %t10, %t11
  %t22 = and i1 %t20, %t21
  br i1 %t22, label %L66, label %L67, !prof !0
L66:
  br label %L68
L68:
  %t23 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t23)  ; slice bound outside array
  unreachable
L67:
  %t24 = sub i32 %t10, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t9, i32 %t24  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t10, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t11, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t31 = call i136 @sparrow__io__addresses__from_bytes_s2929257355({ptr, ptr} %fat)
  store i136 %t31, ptr %t32, align 8
  br label %L69
L69:
  br label %L63
L65:
  br label %L70
L70:
  br label %L63
L63:
  %t34 = phi ptr [ %t32, %L69 ], [ %address_s12287, %L70 ]
  %t35 = load i136, ptr %t34, align 1  ; the result travels in registers
  ret i136 %t35
}


; ============================================================
; FUNCTION Is_Hex
  ; [sparrow-io-addresses.adb:35:4]
; ============================================================
define i8 @sparrow__io__addresses__is_hex_s3819386617(i8 %p0) inlinehint nounwind uwtable {
entry:
  %symbol_s12289 = alloca i8
  %t6 = alloca i1  ; membership choices
  store i8 %p0, ptr %symbol_s12289
  ; [sparrow-io-addresses.adb:35:62]
  ; RETURN from Is_Hex
  %t5 = load i8, ptr %symbol_s12289
  store i1 true, ptr %t6
  %t7 = add i8 0, 48
  %t8 = add i8 0, 57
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
  br i1 %t18, label %L74, label %L73  ; try the next choice while none has matched
L74:
  %t19 = add i8 0, 97
  %t20 = add i8 0, 102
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
  br i1 %t30, label %L75, label %L73  ; try the next choice while none has matched
L75:
  %t31 = add i8 0, 65
  %t32 = add i8 0, 70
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
  br label %L73
L73:
  %t42 = load i1, ptr %t6
  %t43 = xor i1 %t42, 1
  %t44 = zext i1 %t43 to i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  ret i8 %t44
}


; ============================================================
; FUNCTION Hex_Value
  ; [sparrow-io-addresses.adb:37:4]
; ============================================================
define i16 @sparrow__io__addresses__hex_value_s4290657070(i8 %p0) inlinehint {
entry:
  %symbol_s12291 = alloca i8
  store i8 %p0, ptr %symbol_s12291
  ; [sparrow-io-addresses.adb:38:7]
  ; RETURN from Hex_Value
  ; [sparrow-io-addresses.adb:38:7]
  ; CASE expression
  ; -- evaluate selecting expression
  %t5 = load i8, ptr %symbol_s12291
  ; -- dispatch 4 alternative(s): 22 switch entry(s), 0 range compare(s)
  switch i8 %t5, label %L82 [ i8 48, label %L79 i8 49, label %L79 i8 50, label %L79 i8 51, label %L79 i8 52, label %L79 i8 53, label %L79 i8 54, label %L79 i8 55, label %L79 i8 56, label %L79 i8 57, label %L79 i8 97, label %L80 i8 98, label %L80 i8 99, label %L80 i8 100, label %L80 i8 101, label %L80 i8 102, label %L80 i8 65, label %L81 i8 66, label %L81 i8 67, label %L81 i8 68, label %L81 i8 69, label %L81 i8 70, label %L81 ]
  ; -- CASE expression alternatives
L79:
  %t7 = load i8, ptr %symbol_s12291
  %t8 = zext i8 %t7 to i32
  %t10 = add i8 0, 48
  %t11 = zext i8 %t10 to i32
  %t13 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t8, i32 %t11)
  %t14 = extractvalue {i32, i1} %t13, 0
  %t15 = extractvalue {i32, i1} %t13, 1
  br i1 %t15, label %L83, label %L84, !prof !0
L83:
  br label %L85
L85:
  %t16 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t16)  ; arithmetic overflow
  unreachable
L84:
  %t17 = trunc i32 %t14 to i16
  br label %L86
L86:
  br label %L78
L80:
  %t19 = load i8, ptr %symbol_s12291
  %t20 = zext i8 %t19 to i32
  %t22 = add i8 0, 97
  %t23 = zext i8 %t22 to i32
  %t25 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t20, i32 %t23)
  %t26 = extractvalue {i32, i1} %t25, 0
  %t27 = extractvalue {i32, i1} %t25, 1
  br i1 %t27, label %L87, label %L88, !prof !0
L87:
  br label %L85  ; arithmetic overflow
L88:
  %t28 = add i32 0, 10
  %t30 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t26, i32 %t28)
  %t31 = extractvalue {i32, i1} %t30, 0
  %t32 = extractvalue {i32, i1} %t30, 1
  br i1 %t32, label %L89, label %L90, !prof !0
L89:
  br label %L85  ; arithmetic overflow
L90:
  %t33 = trunc i32 %t31 to i16
  br label %L91
L91:
  br label %L78
L81:
  %t35 = load i8, ptr %symbol_s12291
  %t36 = zext i8 %t35 to i32
  %t38 = add i8 0, 65
  %t39 = zext i8 %t38 to i32
  %t41 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t36, i32 %t39)
  %t42 = extractvalue {i32, i1} %t41, 0
  %t43 = extractvalue {i32, i1} %t41, 1
  br i1 %t43, label %L92, label %L93, !prof !0
L92:
  br label %L85  ; arithmetic overflow
L93:
  %t44 = add i32 0, 10
  %t46 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t42, i32 %t44)
  %t47 = extractvalue {i32, i1} %t46, 0
  %t48 = extractvalue {i32, i1} %t46, 1
  br i1 %t48, label %L94, label %L95, !prof !0
L94:
  br label %L85  ; arithmetic overflow
L95:
  %t49 = trunc i32 %t47 to i16
  br label %L96
L96:
  br label %L78
L82:
  %t50 = add i32 0, 0
  %t51 = trunc i32 %t50 to i16
  br label %L97
L97:
  br label %L78
L78:
  %t52 = phi i16 [ %t17, %L86 ], [ %t33, %L91 ], [ %t49, %L96 ], [ %t51, %L97 ]
  ret i16 %t52
}


; ============================================================
; PROCEDURE Parse_Quad
  ; [sparrow-io-addresses.adb:46:4]
; ============================================================
define void @sparrow__io__addresses__parse_quad_s2658018781({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(4) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %text_s12293 = alloca {ptr, ptr}
  %part_s12296 = alloca i32
  %digits_seen_s12297 = alloca i32
  %index_s12298 = alloca i32
  %t8 = alloca [4 x i8]  ; array aggregate
  %symbol__component_s12299 = alloca ptr  ; the component this iteration names
  %t30 = alloca i64  ; which component the iteration is at
  store {ptr, ptr} %p0, ptr %text_s12293
  %into_s12294 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12295 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:47:7]
  ; VAR Part : i32
  %t5 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t5, ptr %part_s12296
  ; [sparrow-io-addresses.adb:48:7]
  ; VAR Digits_Seen : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %digits_seen_s12297
  ; [sparrow-io-addresses.adb:49:7]
  ; VAR Index : i32
  %t7 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t7, ptr %index_s12298
  ; [sparrow-io-addresses.adb:51:7]
  ; ASSIGN Into :=
  call void @llvm.memset.p0.i64(ptr %t8, i8 0, i64 4, i1 false)  ; aggregate components 0 .. 3
  %t11 = sext i32 1 to i64
  %t12 = sext i32 4 to i64
  %t13 = sub i64 %t12, %t11
  %t14 = add i64 %t13, 1
  %t15 = icmp sgt i64 %t11, %t12
  %t16 = select i1 %t15, i64 0, i64 %t14
  %t19 = sext i32 1 to i64
  %t20 = sext i32 4 to i64
  %t21 = sub i64 %t20, %t19
  %t22 = add i64 %t21, 1
  %t23 = icmp sgt i64 %t19, %t20
  %t24 = select i1 %t23, i64 0, i64 %t22
  %t25 = icmp ne i64 %t24, %t16
  br i1 %t25, label %L100, label %L101, !prof !0
L100:
  br label %L102
L102:
  %t26 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t26)  ; length check failed
  unreachable
L101:
  call void @llvm.memmove.p0.p0.i64(ptr %into_s12294, ptr %t8, i64 4, i1 false)  ; array assignment
  ; [sparrow-io-addresses.adb:52:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12295  ; assignment
  ; [sparrow-io-addresses.adb:53:7]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t31 = load {ptr, ptr}, ptr %text_s12293
  %a.data = extractvalue {ptr, ptr} %t31, 0
  %a.bounds = extractvalue {ptr, ptr} %t31, 1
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
  %Symbol.last = sub i64 %t43, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t43, 0
  br i1 %Symbol.none, label %L106, label %L103, !prof !5  ; -> loop.exit / loop.init
L103:
  store i64 0, ptr %t30
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L104
L104:
  %t48 = load i64, ptr %t30
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %t48  ; &A (I)
  store ptr %a.elt.addr, ptr %symbol__component_s12299  ; the component this iteration names
  ; [sparrow-io-addresses.adb:54:10]
  ; IF statement
  ; -- evaluate condition
  %t51 = load ptr, ptr %symbol__component_s12299  ; renamed address
  %t50 = load i8, ptr %t51
  %t52 = add i8 0, 48
  %t53 = add i8 0, 57
  %t54 = zext i8 %t50 to i32
  %t55 = zext i8 %t52 to i32
  %t56 = zext i8 %t53 to i32
  %t57 = icmp sge i32 %t54, %t55
  %t58 = icmp sle i32 %t54, %t56
  %t59 = and i1 %t57, %t58
  %t60 = zext i1 %t59 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L108, label %L109  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L108:
  ; [sparrow-io-addresses.adb:55:13]
  ; IF statement
  ; -- evaluate condition
  %t62 = load i32, ptr %digits_seen_s12297, !range !8
  %t63 = add i32 0, 3
  %t64 = icmp eq i32 %t62, %t63
  %t65 = zext i1 %t64 to i8
  %t66 = icmp ne i8 %t65, 0
  br label %Lorelse_check113
Lorelse_check113:
  br i1 %t66, label %Lorelse_done112, label %Lorelse_right111
Lorelse_right111:
  %t67 = load i32, ptr %digits_seen_s12297, !range !8
  %t68 = add i32 0, 0
  %t69 = icmp sgt i32 %t67, %t68
  %t70 = zext i1 %t69 to i8
  %t71 = icmp ne i8 %t70, 0
  br label %Landthen_check116
Landthen_check116:
  br i1 %t71, label %Landthen_right114, label %Landthen_done115
Landthen_right114:
  %t72 = load i32, ptr %part_s12296, !range !8
  %t73 = add i32 0, 0
  %t74 = icmp eq i32 %t72, %t73
  %t75 = zext i1 %t74 to i8
  %t76 = icmp ne i8 %t75, 0
  br label %Landthen_merge117
Landthen_merge117:
  br label %Landthen_done115
Landthen_done115:
  %t77 = phi i1 [ false, %Landthen_check116 ], [ %t76, %Landthen_merge117 ]
  %t78 = zext i1 %t77 to i8
  %t79 = icmp ne i8 %t78, 0
  br label %Lorelse_merge118
Lorelse_merge118:
  br label %Lorelse_done112
Lorelse_done112:
  %t80 = phi i1 [ true, %Lorelse_check113 ], [ %t79, %Lorelse_merge118 ]
  %t81 = zext i1 %t80 to i8
  %t82 = icmp ne i8 %t81, 0
  br i1 %t82, label %L119, label %L120  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L119:
  ; [sparrow-io-addresses.adb:56:16]
  ; RETURN from Parse_Quad
  ret void
L120:
  br label %L110
  ; -- END IF
L110:
  ; [sparrow-io-addresses.adb:58:13]
  ; ASSIGN Part :=
  %t83 = load i32, ptr %part_s12296, !range !8
  %t84 = add i32 0, 10
  %t86 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t83, i32 %t84)
  %t87 = extractvalue {i32, i1} %t86, 0
  %t88 = extractvalue {i32, i1} %t86, 1
  br i1 %t88, label %L121, label %L122, !prof !0
L121:
  br label %L102  ; arithmetic overflow
L122:
  %t91 = load ptr, ptr %symbol__component_s12299  ; renamed address
  %t90 = load i8, ptr %t91
  %t92 = zext i8 %t90 to i32
  %t94 = add i8 0, 48
  %t95 = zext i8 %t94 to i32
  %t97 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t92, i32 %t95)
  %t98 = extractvalue {i32, i1} %t97, 0
  %t99 = extractvalue {i32, i1} %t97, 1
  br i1 %t99, label %L123, label %L124, !prof !0
L123:
  br label %L102  ; arithmetic overflow
L124:
  %t101 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t87, i32 %t98)
  %t102 = extractvalue {i32, i1} %t101, 0
  %t103 = extractvalue {i32, i1} %t101, 1
  br i1 %t103, label %L125, label %L126, !prof !0
L125:
  br label %L102  ; arithmetic overflow
L126:
  %t107 = icmp sge i32 %t102, 0
  %t108 = icmp sle i32 %t102, 2147483647
  %t109 = and i1 %t107, %t108
  br i1 %t109, label %L128, label %L127, !prof !1
L127:
  br label %L102  ; bound check
L128:
  store i32 %t102, ptr %part_s12296  ; assignment
  ; [sparrow-io-addresses.adb:59:13]
  ; IF statement
  ; -- evaluate condition
  %t110 = load i32, ptr %part_s12296, !range !8
  %t111 = add i32 0, 255
  %t112 = icmp sgt i32 %t110, %t111
  %t113 = zext i1 %t112 to i8
  %t114 = icmp ne i8 %t113, 0
  br i1 %t114, label %L130, label %L131  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L130:
  ; [sparrow-io-addresses.adb:60:16]
  ; RETURN from Parse_Quad
  ret void
L131:
  br label %L129
  ; -- END IF
L129:
  ; [sparrow-io-addresses.adb:62:13]
  ; ASSIGN Digits_Seen :=
  %t115 = load i32, ptr %digits_seen_s12297, !range !8
  %t116 = add i32 0, 1
  %t118 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t115, i32 %t116)
  %t119 = extractvalue {i32, i1} %t118, 0
  %t120 = extractvalue {i32, i1} %t118, 1
  br i1 %t120, label %L132, label %L133, !prof !0
L132:
  br label %L102  ; arithmetic overflow
L133:
  %t124 = icmp sge i32 %t119, 0
  %t125 = icmp sle i32 %t119, 2147483647
  %t126 = and i1 %t124, %t125
  br i1 %t126, label %L135, label %L134, !prof !1
L134:
  br label %L102  ; bound check
L135:
  store i32 %t119, ptr %digits_seen_s12297  ; assignment
  br label %L107

  ; -- ELSIF #1
  ; [sparrow-io-addresses.adb:63:10]
L109:
  %t128 = load ptr, ptr %symbol__component_s12299  ; renamed address
  %t127 = load i8, ptr %t128
  %t129 = add i8 0, 46
  %t130 = icmp eq i8 %t127, %t129
  %t131 = zext i1 %t130 to i8
  %t132 = icmp ne i8 %t131, 0
  br label %Landthen_check138
Landthen_check138:
  br i1 %t132, label %Landthen_right136, label %Landthen_done137
Landthen_right136:
  %t133 = load i32, ptr %digits_seen_s12297, !range !8
  %t134 = add i32 0, 0
  %t135 = icmp sgt i32 %t133, %t134
  %t136 = zext i1 %t135 to i8
  %t137 = icmp ne i8 %t136, 0
  br label %Landthen_merge139
Landthen_merge139:
  br label %Landthen_done137
Landthen_done137:
  %t138 = phi i1 [ false, %Landthen_check138 ], [ %t137, %Landthen_merge139 ]
  %t139 = zext i1 %t138 to i8
  %t140 = icmp ne i8 %t139, 0
  br label %Landthen_check142
Landthen_check142:
  br i1 %t140, label %Landthen_right140, label %Landthen_done141
Landthen_right140:
  %t141 = load i32, ptr %index_s12298, !range !9
  %t142 = add i32 0, 4
  %t143 = icmp slt i32 %t141, %t142
  %t144 = zext i1 %t143 to i8
  %t145 = icmp ne i8 %t144, 0
  br label %Landthen_merge143
Landthen_merge143:
  br label %Landthen_done141
Landthen_done141:
  %t146 = phi i1 [ false, %Landthen_check142 ], [ %t145, %Landthen_merge143 ]
  %t147 = zext i1 %t146 to i8
  %t148 = icmp ne i8 %t147, 0
  br i1 %t148, label %L144, label %L145  ; ELSIF cond
L144:
  ; [sparrow-io-addresses.adb:64:13]
  ; ASSIGN indexed/slice :=
  %t150 = load i32, ptr %index_s12298, !range !9
  %index.below.first = icmp slt i32 %t150, 1
  %index.above.last = icmp sgt i32 %t150, 4
  %t153 = or i1 %index.below.first, %index.above.last
  br i1 %t153, label %L146, label %L147, !prof !0
L146:
  br label %L102  ; index check failed
L147:
  %t154 = zext i32 %t150 to i64
  %elt.offset = sub nsw i64 %t154, 1  ; index - A'FIRST
  %a.elt.addr.156 = getelementptr inbounds i8, ptr %into_s12294, i64 %elt.offset  ; &A (I)
  ; apply Unsigned_8 (type conversion)
  %t157 = load i32, ptr %part_s12296, !range !8
  %t160 = zext i8 0 to i32
  %t161 = zext i8 255 to i32
  %t162 = icmp uge i32 %t157, %t160
  %t163 = icmp sge i32 %t157, 0
  %t164 = and i1 %t163, %t162
  %t165 = icmp ule i32 %t157, %t161
  %t166 = and i1 %t164, %t165
  br i1 %t166, label %L149, label %L148, !prof !1
L148:
  br label %L102  ; bound check
L149:
  %t167 = trunc i32 %t157 to i8
  ; bound check omitted: the operands confine the value to Unsigned_8
  store i8 %t167, ptr %a.elt.addr.156  ; assignment
  ; [sparrow-io-addresses.adb:65:13]
  ; ASSIGN Index :=
  %t168 = load i32, ptr %index_s12298, !range !9
  %t169 = add i32 0, 1
  %t171 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t168, i32 %t169)
  %t172 = extractvalue {i32, i1} %t171, 0
  %t173 = extractvalue {i32, i1} %t171, 1
  br i1 %t173, label %L150, label %L151, !prof !0
L150:
  br label %L102  ; arithmetic overflow
L151:
  %t177 = icmp sge i32 %t172, 1
  %t178 = icmp sle i32 %t172, 2147483647
  %t179 = and i1 %t177, %t178
  br i1 %t179, label %L153, label %L152, !prof !1
L152:
  br label %L102  ; bound check
L153:
  store i32 %t172, ptr %index_s12298  ; assignment
  ; [sparrow-io-addresses.adb:66:13]
  ; ASSIGN Part :=
  %t180 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t180, ptr %part_s12296  ; assignment
  ; [sparrow-io-addresses.adb:67:13]
  ; ASSIGN Digits_Seen :=
  %t182 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t182, ptr %digits_seen_s12297  ; assignment
  br label %L107
L145:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:69:13]
  ; RETURN from Parse_Quad
  ret void
  ; -- END IF
L107:
  br label %L105
L105:
  %t184 = icmp eq i64 %t48, %Symbol.last
  br i1 %t184, label %L106, label %L154  ; -> loop.exit / loop.inc
L154:
  %t185 = add nsw i64 %t48, 1
  store i64 %t185, ptr %t30
  br label %L104
L106:
  ; [sparrow-io-addresses.adb:73:7]
  ; IF statement
  ; -- evaluate condition
  %t186 = load i32, ptr %index_s12298, !range !9
  %t187 = add i32 0, 4
  %t188 = icmp eq i32 %t186, %t187
  %t189 = zext i1 %t188 to i8
  %t190 = icmp ne i8 %t189, 0
  br label %Landthen_check158
Landthen_check158:
  br i1 %t190, label %Landthen_right156, label %Landthen_done157
Landthen_right156:
  %t191 = load i32, ptr %digits_seen_s12297, !range !8
  %t192 = add i32 0, 0
  %t193 = icmp sgt i32 %t191, %t192
  %t194 = zext i1 %t193 to i8
  %t195 = icmp ne i8 %t194, 0
  br label %Landthen_merge159
Landthen_merge159:
  br label %Landthen_done157
Landthen_done157:
  %t196 = phi i1 [ false, %Landthen_check158 ], [ %t195, %Landthen_merge159 ]
  %t197 = zext i1 %t196 to i8
  %t198 = icmp ne i8 %t197, 0
  br i1 %t198, label %L160, label %L161  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L160:
  ; [sparrow-io-addresses.adb:74:10]
  ; ASSIGN indexed/slice :=
  %t200 = add i32 0, 4
  %t201 = zext i32 %t200 to i64
  %elt.offset.202 = sub nsw i64 %t201, 1  ; index - A'FIRST
  %a.elt.addr.203 = getelementptr inbounds i8, ptr %into_s12294, i64 %elt.offset.202  ; &A (I)
  ; apply Unsigned_8 (type conversion)
  %t204 = load i32, ptr %part_s12296, !range !8
  %t207 = zext i8 0 to i32
  %t208 = zext i8 255 to i32
  %t209 = icmp uge i32 %t204, %t207
  %t210 = icmp sge i32 %t204, 0
  %t211 = and i1 %t210, %t209
  %t212 = icmp ule i32 %t204, %t208
  %t213 = and i1 %t211, %t212
  br i1 %t213, label %L163, label %L162, !prof !1
L162:
  br label %L102  ; bound check
L163:
  %t214 = trunc i32 %t204 to i8
  ; bound check omitted: the operands confine the value to Unsigned_8
  store i8 %t214, ptr %a.elt.addr.203  ; assignment
  ; [sparrow-io-addresses.adb:75:10]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12295  ; assignment
  br label %L155
L161:
  br label %L155
  ; -- END IF
L155:
  ret void
}


; ============================================================
; PROCEDURE Parse_Six
  ; [sparrow-io-addresses.adb:81:4]
; ============================================================
define void @sparrow__io__addresses__parse_six_s2658018781({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(16) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %text_s12302 = alloca {ptr, ptr}
  %groups_s12305 = alloca [8 x i16], align 4
  %count_s12306 = alloca i32
  %has_gap_s12307 = alloca i8, align 4
  %gap_at_s12308 = alloca i32
  %next_s12309 = alloca i32
  %t9 = alloca [16 x i8]  ; array aggregate
  %stop_s12310 = alloca i32
  %t206 = alloca i8
  %index_s12358 = alloca i32  ; loop parameter
  %quad_s12312 = alloca [4 x i8], align 4
  %good_s12313 = alloca i8, align 4
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t292 = alloca i8  ; copy-in/copy-out temp
  %value_s12314 = alloca i16
  %index_s12315 = alloca i32  ; loop parameter
  %index_s12316 = alloca i32  ; loop parameter
  %slot_s12317 = alloca i32
  store {ptr, ptr} %p0, ptr %text_s12302
  %into_s12303 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12304 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:83:7]
  ; VAR Groups : ptr
  call void @llvm.memset.p0.i64(ptr %groups_s12305, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 7
  ; [sparrow-io-addresses.adb:84:7]
  ; VAR Count : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %count_s12306
  ; [sparrow-io-addresses.adb:85:7]
  ; VAR Has_Gap : i8
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %has_gap_s12307
  ; [sparrow-io-addresses.adb:86:7]
  ; VAR Gap_At : i32
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %gap_at_s12308
  ; [sparrow-io-addresses.adb:87:7]
  ; VAR Next : i32
  ; [sparrow-io-addresses.adb:89:7]
  ; ASSIGN Into :=
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  %t12 = sext i32 1 to i64
  %t13 = sext i32 16 to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
  %t20 = sext i32 1 to i64
  %t21 = sext i32 16 to i64
  %t22 = sub i64 %t21, %t20
  %t23 = add i64 %t22, 1
  %t24 = icmp sgt i64 %t20, %t21
  %t25 = select i1 %t24, i64 0, i64 %t23
  %t26 = icmp ne i64 %t25, %t17
  br i1 %t26, label %L166, label %L167, !prof !0
L166:
  br label %L168
L168:
  %t27 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t27)  ; length check failed
  unreachable
L167:
  call void @llvm.memmove.p0.p0.i64(ptr %into_s12303, ptr %t9, i64 16, i1 false)  ; array assignment
  ; [sparrow-io-addresses.adb:90:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12304  ; assignment
  ; [sparrow-io-addresses.adb:91:7]
  ; IF statement
  ; -- evaluate condition
  %t32 = load {ptr, ptr}, ptr %text_s12302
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
  %t44 = add i32 0, 2
  %t46 = sext i32 %t44 to i64
  %t45 = icmp slt i64 %t43, %t46
  %t47 = zext i1 %t45 to i8
  %t48 = icmp ne i8 %t47, 0
  br i1 %t48, label %L170, label %L171  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L170:
  ; [sparrow-io-addresses.adb:92:10]
  ; RETURN from Parse_Six
  ret void
L171:
  br label %L169
  ; -- END IF
L169:
  ; [sparrow-io-addresses.adb:94:7]
  ; ASSIGN Next :=
  %t50 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.51 = extractvalue {ptr, ptr} %t50, 1
  %a1.first.addr.52 = getelementptr inbounds i32, ptr %a.bounds.51, i32 0
  %a1.first.53 = load i32, ptr %a1.first.addr.52
  store i32 %a1.first.53, ptr %next_s12309  ; assignment
  ; [sparrow-io-addresses.adb:95:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t55 = load {ptr, ptr}, ptr %text_s12302
  %a.data = extractvalue {ptr, ptr} %t55, 0
  %a.bounds.57 = extractvalue {ptr, ptr} %t55, 1
  %a1.first.addr.58 = getelementptr inbounds i32, ptr %a.bounds.57, i32 0
  %a1.first.59 = load i32, ptr %a1.first.addr.58
  %a1.last.addr.60 = getelementptr inbounds i32, ptr %a.bounds.57, i32 1
  %a1.last.61 = load i32, ptr %a1.last.addr.60
  %t63 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.64 = extractvalue {ptr, ptr} %t63, 1
  %a1.first.addr.65 = getelementptr inbounds i32, ptr %a.bounds.64, i32 0
  %a1.first.66 = load i32, ptr %a1.first.addr.65
  %a.last = sext i32 %a1.first.66 to i64
  %t68 = sext i32 %a1.first.59 to i64
  %t69 = sext i32 %a1.last.61 to i64
  %index.offset = sub i64 %a.last, %t68  ; index - first
  %t71 = sub i64 %t69, %t68
  %t72 = add i64 %t71, 1
  %t73 = icmp slt i64 %t72, 1
  %index.room = select i1 %t73, i64 0, i64 %t72  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L173, label %L174, !prof !0
L173:
  br label %L168  ; index check failed
L174:
  %t76 = sext i32 %a1.first.66 to i64
  %t77 = sext i32 %a1.first.59 to i64
  %elt.offset = sub nsw i64 %t76, %t77  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t81 = add i8 0, 58
  %t82 = icmp eq i8 %a.elt, %t81
  %t83 = zext i1 %t82 to i8
  %t84 = icmp ne i8 %t83, 0
  br i1 %t84, label %L175, label %L176  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L175:
  ; [sparrow-io-addresses.adb:96:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t85 = load {ptr, ptr}, ptr %text_s12302
  %a.data.86 = extractvalue {ptr, ptr} %t85, 0
  %a.bounds.87 = extractvalue {ptr, ptr} %t85, 1
  %a1.first.addr.88 = getelementptr inbounds i32, ptr %a.bounds.87, i32 0
  %a1.first.89 = load i32, ptr %a1.first.addr.88
  %a1.last.addr.90 = getelementptr inbounds i32, ptr %a.bounds.87, i32 1
  %a1.last.91 = load i32, ptr %a1.last.addr.90
  %t93 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.94 = extractvalue {ptr, ptr} %t93, 1
  %a1.first.addr.95 = getelementptr inbounds i32, ptr %a.bounds.94, i32 0
  %a1.first.96 = load i32, ptr %a1.first.addr.95
  %t97 = add i32 0, 1
  %t99 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.96, i32 %t97)
  %t100 = extractvalue {i32, i1} %t99, 0
  %t101 = extractvalue {i32, i1} %t99, 1
  br i1 %t101, label %L178, label %L179, !prof !0
L178:
  br label %L168  ; arithmetic overflow
L179:
  %a.last.102 = sext i32 %t100 to i64
  %t103 = sext i32 %a1.first.89 to i64
  %t104 = sext i32 %a1.last.91 to i64
  %index.offset.105 = sub i64 %a.last.102, %t103  ; index - first
  %t106 = sub i64 %t104, %t103
  %t107 = add i64 %t106, 1
  %t108 = icmp slt i64 %t107, 1
  %index.room.109 = select i1 %t108, i64 0, i64 %t107  ; the elements
  %index.outside.110 = icmp uge i64 %index.offset.105, %index.room.109
  br i1 %index.outside.110, label %L180, label %L181, !prof !0
L180:
  br label %L168  ; index check failed
L181:
  %t111 = sext i32 %t100 to i64
  %t112 = sext i32 %a1.first.89 to i64
  %elt.offset.113 = sub nsw i64 %t111, %t112  ; index - A'FIRST
  %a.elt.addr.114 = getelementptr inbounds i8, ptr %a.data.86, i64 %elt.offset.113  ; &A (I)
  %a.elt.115 = load i8, ptr %a.elt.addr.114  ; A (I)
  %t116 = add i8 0, 58
  %t117 = icmp ne i8 %a.elt.115, %t116
  %t118 = zext i1 %t117 to i8
  %t119 = icmp ne i8 %t118, 0
  br i1 %t119, label %L182, label %L183  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L182:
  ; [sparrow-io-addresses.adb:97:13]
  ; RETURN from Parse_Six
  ret void
L183:
  br label %L177
  ; -- END IF
L177:
  ; [sparrow-io-addresses.adb:99:10]
  ; ASSIGN Has_Gap :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_gap_s12307  ; assignment
  ; [sparrow-io-addresses.adb:100:10]
  ; ASSIGN Next :=
  %t123 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.124 = extractvalue {ptr, ptr} %t123, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %t127 = add i32 0, 2
  %t129 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.126, i32 %t127)
  %t130 = extractvalue {i32, i1} %t129, 0
  %t131 = extractvalue {i32, i1} %t129, 1
  br i1 %t131, label %L184, label %L185, !prof !0
L184:
  br label %L168  ; arithmetic overflow
L185:
  %t135 = icmp sge i32 %t130, 1
  %t136 = icmp sle i32 %t130, 2147483647
  %t137 = and i1 %t135, %t136
  br i1 %t137, label %L187, label %L186, !prof !1
L186:
  br label %L168  ; bound check
L187:
  store i32 %t130, ptr %next_s12309  ; assignment
  br label %L172
L176:
  br label %L172
  ; -- END IF
L172:
  ; [sparrow-io-addresses.adb:103:7]
  ; LOOP (anonymous)
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L188
  ; -- loop header (L188)
L188:
  ; -- WHILE condition
  %t139 = load i32, ptr %next_s12309, !range !9
  %t141 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.142 = extractvalue {ptr, ptr} %t141, 1
  %a1.last.addr.143 = getelementptr inbounds i32, ptr %a.bounds.142, i32 1
  %a1.last.144 = load i32, ptr %a1.last.addr.143
  %t145 = icmp sle i32 %t139, %a1.last.144
  %t146 = zext i1 %t145 to i8
  %t147 = icmp ne i8 %t146, 0
  br i1 %t147, label %L189, label %L190  ; WHILE cond -> body/exit
  ; -- loop body (L189)
L189:
  ; [sparrow-io-addresses.adb:104:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:105:13]
  ; VAR Stop : i32
  %t148 = load i32, ptr %next_s12309, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t148, ptr %stop_s12310
  ; [sparrow-io-addresses.adb:107:13]
  ; LOOP (anonymous)
  %iteration.mark.149 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L191
  ; -- loop header (L191)
L191:
  ; -- WHILE condition
  %t150 = load i32, ptr %stop_s12310, !range !9
  %t152 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.153 = extractvalue {ptr, ptr} %t152, 1
  %a1.last.addr.154 = getelementptr inbounds i32, ptr %a.bounds.153, i32 1
  %a1.last.155 = load i32, ptr %a1.last.addr.154
  %t156 = icmp sle i32 %t150, %a1.last.155
  %t157 = zext i1 %t156 to i8
  %t158 = icmp ne i8 %t157, 0
  br label %Landthen_check196
Landthen_check196:
  br i1 %t158, label %Landthen_right194, label %Landthen_done195
Landthen_right194:
  ; apply Text (symbol)
  %t159 = load {ptr, ptr}, ptr %text_s12302
  %a.data.160 = extractvalue {ptr, ptr} %t159, 0
  %a.bounds.161 = extractvalue {ptr, ptr} %t159, 1
  %a1.first.addr.162 = getelementptr inbounds i32, ptr %a.bounds.161, i32 0
  %a1.first.163 = load i32, ptr %a1.first.addr.162
  %a1.last.addr.164 = getelementptr inbounds i32, ptr %a.bounds.161, i32 1
  %a1.last.165 = load i32, ptr %a1.last.addr.164
  %t166 = load i32, ptr %stop_s12310, !range !9
  %a.last.167 = sext i32 %t166 to i64
  %t168 = sext i32 %a1.first.163 to i64
  %t169 = sext i32 %a1.last.165 to i64
  %index.offset.170 = sub i64 %a.last.167, %t168  ; index - first
  %t171 = sub i64 %t169, %t168
  %t172 = add i64 %t171, 1
  %t173 = icmp slt i64 %t172, 1
  %index.room.174 = select i1 %t173, i64 0, i64 %t172  ; the elements
  %index.outside.175 = icmp uge i64 %index.offset.170, %index.room.174
  br i1 %index.outside.175, label %L197, label %L198, !prof !0
L197:
  br label %L168  ; index check failed
L198:
  %t176 = sext i32 %t166 to i64
  %t177 = sext i32 %a1.first.163 to i64
  %elt.offset.178 = sub nsw i64 %t176, %t177  ; index - A'FIRST
  %a.elt.addr.179 = getelementptr inbounds i8, ptr %a.data.160, i64 %elt.offset.178  ; &A (I)
  %a.elt.180 = load i8, ptr %a.elt.addr.179  ; A (I)
  %t181 = add i8 0, 58
  %t182 = icmp ne i8 %a.elt.180, %t181
  %t183 = zext i1 %t182 to i8
  %t184 = icmp ne i8 %t183, 0
  br label %Landthen_merge199
Landthen_merge199:
  br label %Landthen_done195
Landthen_done195:
  %t185 = phi i1 [ false, %Landthen_check196 ], [ %t184, %Landthen_merge199 ]
  %t186 = zext i1 %t185 to i8
  %t187 = icmp ne i8 %t186, 0
  br i1 %t187, label %L192, label %L193  ; WHILE cond -> body/exit
  ; -- loop body (L192)
L192:
  ; [sparrow-io-addresses.adb:108:16]
  ; ASSIGN Stop :=
  %t188 = load i32, ptr %stop_s12310, !range !9
  %t189 = add i32 0, 1
  %t191 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t188, i32 %t189)
  %t192 = extractvalue {i32, i1} %t191, 0
  %t193 = extractvalue {i32, i1} %t191, 1
  br i1 %t193, label %L200, label %L201, !prof !0
L200:
  br label %L168  ; arithmetic overflow
L201:
  %t197 = icmp sge i32 %t192, 1
  %t198 = icmp sle i32 %t192, 2147483647
  %t199 = and i1 %t197, %t198
  br i1 %t199, label %L203, label %L202, !prof !1
L202:
  br label %L168  ; bound check
L203:
  store i32 %t192, ptr %stop_s12310  ; assignment
  ; -- back to loop header
  br label %L191
  ; -- END LOOP (L193)
L193:
  ; [sparrow-io-addresses.adb:110:13]
  ; IF statement
  ; -- evaluate condition
  %t200 = load i32, ptr %stop_s12310, !range !9
  %t201 = load i32, ptr %next_s12309, !range !9
  %t202 = icmp eq i32 %t200, %t201
  %t203 = zext i1 %t202 to i8
  %t204 = icmp ne i8 %t203, 0
  br i1 %t204, label %L205, label %L206  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L205:
  ; [sparrow-io-addresses.adb:111:16]
  ; RETURN from Parse_Six
  ret void
L206:
  br label %L204
  ; -- END IF
L204:
  ; [sparrow-io-addresses.adb:114:13]
  ; IF statement
  ; -- evaluate condition
  ; [sparrow-io-addresses.adb:114:17]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t206
  ; [sparrow-io-addresses.adb:114:17]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t207 = load i32, ptr %next_s12309, !range !9
  %t208 = load i32, ptr %stop_s12310, !range !9
  %t209 = add i32 0, 1
  %t211 = sub nsw i32 %t208, %t209  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null = icmp sgt i32 %t207, %t211
  br i1 %Index.range.null, label %L213, label %L210, !prof !5  ; -> loop.exit / loop.init
L210:
  store i32 %t207, ptr %index_s12358
  %iteration.mark.213 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L211
L211:
  %t214 = load i32, ptr %index_s12358
  ; -- the predicate, for this value of the loop parameter
  ; apply Text (symbol)
  %t215 = load {ptr, ptr}, ptr %text_s12302
  %a.data.216 = extractvalue {ptr, ptr} %t215, 0
  %a.bounds.217 = extractvalue {ptr, ptr} %t215, 1
  %a1.first.addr.218 = getelementptr inbounds i32, ptr %a.bounds.217, i32 0
  %a1.first.219 = load i32, ptr %a1.first.addr.218
  %a1.last.addr.220 = getelementptr inbounds i32, ptr %a.bounds.217, i32 1
  %a1.last.221 = load i32, ptr %a1.last.addr.220
  %t222 = load i32, ptr %index_s12358, !range !9
  %a.last.223 = sext i32 %t222 to i64
  %t224 = sext i32 %a1.first.219 to i64
  %t225 = sext i32 %a1.last.221 to i64
  %index.offset.226 = sub i64 %a.last.223, %t224  ; index - first
  %t227 = sub i64 %t225, %t224
  %t228 = add i64 %t227, 1
  %t229 = icmp slt i64 %t228, 1
  %index.room.230 = select i1 %t229, i64 0, i64 %t228  ; the elements
  %index.outside.231 = icmp uge i64 %index.offset.226, %index.room.230
  br i1 %index.outside.231, label %L214, label %L215, !prof !0
L214:
  br label %L168  ; index check failed
L215:
  %t232 = sext i32 %t222 to i64
  %t233 = sext i32 %a1.first.219 to i64
  %elt.offset.234 = sub nsw i64 %t232, %t233  ; index - A'FIRST
  %a.elt.addr.235 = getelementptr inbounds i8, ptr %a.data.216, i64 %elt.offset.234  ; &A (I)
  %a.elt.236 = load i8, ptr %a.elt.addr.235  ; A (I)
  %t237 = add i8 0, 46
  %t238 = icmp eq i8 %a.elt.236, %t237
  %t239 = zext i1 %t238 to i8
  %t240 = icmp ne i8 %t239, 0
  br i1 %t240, label %L217, label %L216  ; the predicate decides / the domain goes on
L217:
  br label %L209
L216:
  br label %L212
L212:
  %Index.at.last = icmp eq i32 %t214, %t211
  br i1 %Index.at.last, label %L213, label %L218  ; -> loop.exit / loop.inc
L218:
  %t242 = add nsw i32 %t214, 1
  store i32 %t242, ptr %index_s12358
  br label %L211
L213:
  br label %L208
  ; -- the predicate decided the value before the domain ran out
L209:
  store i8 1, ptr %t206
  br label %L208
L208:
  %t243 = load i8, ptr %t206
  %t244 = icmp ne i8 %t243, 0
  br i1 %t244, label %L219, label %L220  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L219:
  ; [sparrow-io-addresses.adb:116:16]
  ; IF statement
  ; -- evaluate condition
  %t245 = load i32, ptr %stop_s12310, !range !9
  %t247 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.248 = extractvalue {ptr, ptr} %t247, 1
  %a1.last.addr.249 = getelementptr inbounds i32, ptr %a.bounds.248, i32 1
  %a1.last.250 = load i32, ptr %a1.last.addr.249
  %t251 = icmp sle i32 %t245, %a1.last.250
  %t252 = zext i1 %t251 to i8
  %t253 = icmp ne i8 %t252, 0
  br label %Lorelse_check224
Lorelse_check224:
  br i1 %t253, label %Lorelse_done223, label %Lorelse_right222
Lorelse_right222:
  %t254 = load i32, ptr %count_s12306, !range !8
  %t255 = add i32 0, 6
  %t256 = icmp sgt i32 %t254, %t255
  %t257 = zext i1 %t256 to i8
  %t258 = icmp ne i8 %t257, 0
  br label %Lorelse_merge225
Lorelse_merge225:
  br label %Lorelse_done223
Lorelse_done223:
  %t259 = phi i1 [ true, %Lorelse_check224 ], [ %t258, %Lorelse_merge225 ]
  %t260 = zext i1 %t259 to i8
  %t261 = icmp ne i8 %t260, 0
  br i1 %t261, label %L226, label %L227  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L226:
  ; [sparrow-io-addresses.adb:117:19]
  ; RETURN from Parse_Six
  ret void
L227:
  br label %L221
  ; -- END IF
L221:
  ; [sparrow-io-addresses.adb:119:16]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:120:19]
  ; VAR Quad : ptr
  ; [sparrow-io-addresses.adb:121:19]
  ; VAR Good : i8
  ; [sparrow-io-addresses.adb:123:19]
  ; CALL Parse_Quad
  ; apply Parse_Quad (procedure)
  ; apply Text (symbol)
  %t262 = load {ptr, ptr}, ptr %text_s12302
  %a.data.263 = extractvalue {ptr, ptr} %t262, 0
  %a.bounds.264 = extractvalue {ptr, ptr} %t262, 1
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %a.bounds.264, i32 0
  %a1.first.266 = load i32, ptr %a1.first.addr.265
  %a1.last.addr.267 = getelementptr inbounds i32, ptr %a.bounds.264, i32 1
  %a1.last.268 = load i32, ptr %a1.last.addr.267
  %t269 = load i32, ptr %next_s12309, !range !9
  %t270 = load i32, ptr %stop_s12310, !range !9
  %t271 = add i32 0, 1
  %t273 = sub nsw i32 %t270, %t271  ; wrapping here is erroneous or impossible
  %t274 = icmp slt i32 %t269, %a1.first.266
  %t275 = icmp sgt i32 %t269, %a1.last.268
  %t276 = or i1 %t274, %t275
  %t277 = icmp slt i32 %t273, %a1.first.266
  %t278 = or i1 %t276, %t277
  %t279 = icmp sgt i32 %t273, %a1.last.268
  %t280 = or i1 %t278, %t279
  %t281 = icmp sle i32 %t269, %t273
  %t282 = and i1 %t280, %t281
  br i1 %t282, label %L228, label %L229, !prof !0
L228:
  br label %L168  ; slice bound outside array
L229:
  %t283 = sub i32 %t269, %a1.first.266
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.263, i32 %t283  ; &A (slice'FIRST)
  %a1.first.addr.286 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t269, ptr %a1.first.addr.286
  %a1.last.addr.287 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t273, ptr %a1.last.addr.287
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t293 = load i8, ptr %good_s12313
  store i8 %t293, ptr %t292  ; copy-in
  call void @sparrow__io__addresses__parse_quad_s2658018781({ptr, ptr} %fat, ptr %quad_s12312, ptr %t292)
  %t294 = load i8, ptr %t292  ; copy-out
  %t297 = sext i8 %t294 to i32
  %t298 = icmp sge i32 %t297, 0
  %t299 = icmp sle i32 %t297, 1
  %t300 = and i1 %t298, %t299
  br i1 %t300, label %L231, label %L230, !prof !1
L230:
  br label %L168  ; bound check
L231:
  store i8 %t294, ptr %good_s12313  ; OUT param copy-back
  ; [sparrow-io-addresses.adb:124:19]
  ; IF statement
  ; -- evaluate condition
  %t301 = load i8, ptr %good_s12313
  %t303 = icmp ne i8 %t301, 0
  %t304 = xor i1 %t303, 1
  %t302 = zext i1 %t304 to i8
  %t305 = icmp ne i8 %t302, 0
  br i1 %t305, label %L233, label %L234  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L233:
  ; [sparrow-io-addresses.adb:125:22]
  ; RETURN from Parse_Six
  ret void
L234:
  br label %L232
  ; -- END IF
L232:
  ; [sparrow-io-addresses.adb:127:19]
  ; ASSIGN indexed/slice :=
  %t307 = load i32, ptr %count_s12306, !range !8
  %t308 = add i32 0, 1
  %t310 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t307, i32 %t308)
  %t311 = extractvalue {i32, i1} %t310, 0
  %t312 = extractvalue {i32, i1} %t310, 1
  br i1 %t312, label %L235, label %L236, !prof !0
L235:
  br label %L168  ; arithmetic overflow
L236:
  %index.below.first = icmp slt i32 %t311, 1
  %index.above.last = icmp sgt i32 %t311, 8
  %t315 = or i1 %index.below.first, %index.above.last
  br i1 %t315, label %L237, label %L238, !prof !0
L237:
  br label %L168  ; index check failed
L238:
  %t316 = zext i32 %t311 to i64
  %elt.offset.317 = sub nsw i64 %t316, 1  ; index - A'FIRST
  %a.elt.addr.318 = getelementptr inbounds i16, ptr %groups_s12305, i64 %elt.offset.317  ; &A (I)
  ; apply Unsigned_16 (type conversion)
  ; apply Quad (symbol)
  %t320 = add i32 0, 1
  %t321 = zext i32 %t320 to i64
  %elt.offset.322 = sub nsw i64 %t321, 1  ; index - A'FIRST
  %a.elt.addr.323 = getelementptr inbounds i8, ptr %quad_s12312, i64 %elt.offset.322  ; &A (I)
  %a.elt.324 = load i8, ptr %a.elt.addr.323  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t325 = zext i8 %a.elt.324 to i16
  %t326 = add i32 0, 256
  %t328 = zext i16 %t325 to i32
  %t329 = mul i32 %t328, %t326
  %t330 = and i32 %t329, 65535  ; wrap at the modulus
  %t331 = trunc i32 %t330 to i16
  ; apply Unsigned_16 (type conversion)
  ; apply Quad (symbol)
  %t333 = add i32 0, 2
  %t334 = zext i32 %t333 to i64
  %elt.offset.335 = sub nsw i64 %t334, 1  ; index - A'FIRST
  %a.elt.addr.336 = getelementptr inbounds i8, ptr %quad_s12312, i64 %elt.offset.335  ; &A (I)
  %a.elt.337 = load i8, ptr %a.elt.addr.336  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t338 = zext i8 %a.elt.337 to i16
  %t340 = add i16 %t331, %t338
  store i16 %t340, ptr %a.elt.addr.318  ; assignment
  ; [sparrow-io-addresses.adb:128:19]
  ; ASSIGN indexed/slice :=
  %t342 = load i32, ptr %count_s12306, !range !8
  %t343 = add i32 0, 2
  %t345 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t342, i32 %t343)
  %t346 = extractvalue {i32, i1} %t345, 0
  %t347 = extractvalue {i32, i1} %t345, 1
  br i1 %t347, label %L239, label %L240, !prof !0
L239:
  br label %L168  ; arithmetic overflow
L240:
  %index.below.first.348 = icmp slt i32 %t346, 1
  %index.above.last.349 = icmp sgt i32 %t346, 8
  %t350 = or i1 %index.below.first.348, %index.above.last.349
  br i1 %t350, label %L241, label %L242, !prof !0
L241:
  br label %L168  ; index check failed
L242:
  %t351 = zext i32 %t346 to i64
  %elt.offset.352 = sub nsw i64 %t351, 1  ; index - A'FIRST
  %a.elt.addr.353 = getelementptr inbounds i16, ptr %groups_s12305, i64 %elt.offset.352  ; &A (I)
  ; apply Unsigned_16 (type conversion)
  ; apply Quad (symbol)
  %t355 = add i32 0, 3
  %t356 = zext i32 %t355 to i64
  %elt.offset.357 = sub nsw i64 %t356, 1  ; index - A'FIRST
  %a.elt.addr.358 = getelementptr inbounds i8, ptr %quad_s12312, i64 %elt.offset.357  ; &A (I)
  %a.elt.359 = load i8, ptr %a.elt.addr.358  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t360 = zext i8 %a.elt.359 to i16
  %t361 = add i32 0, 256
  %t363 = zext i16 %t360 to i32
  %t364 = mul i32 %t363, %t361
  %t365 = and i32 %t364, 65535  ; wrap at the modulus
  %t366 = trunc i32 %t365 to i16
  ; apply Unsigned_16 (type conversion)
  ; apply Quad (symbol)
  %t368 = add i32 0, 4
  %t369 = zext i32 %t368 to i64
  %elt.offset.370 = sub nsw i64 %t369, 1  ; index - A'FIRST
  %a.elt.addr.371 = getelementptr inbounds i8, ptr %quad_s12312, i64 %elt.offset.370  ; &A (I)
  %a.elt.372 = load i8, ptr %a.elt.addr.371  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t373 = zext i8 %a.elt.372 to i16
  %t375 = add i16 %t366, %t373
  store i16 %t375, ptr %a.elt.addr.353  ; assignment
  ; [sparrow-io-addresses.adb:129:19]
  ; ASSIGN Count :=
  %t376 = load i32, ptr %count_s12306, !range !8
  %t377 = add i32 0, 2
  %t379 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t376, i32 %t377)
  %t380 = extractvalue {i32, i1} %t379, 0
  %t381 = extractvalue {i32, i1} %t379, 1
  br i1 %t381, label %L243, label %L244, !prof !0
L243:
  br label %L168  ; arithmetic overflow
L244:
  %t385 = icmp sge i32 %t380, 0
  %t386 = icmp sle i32 %t380, 2147483647
  %t387 = and i1 %t385, %t386
  br i1 %t387, label %L246, label %L245, !prof !1
L245:
  br label %L168  ; bound check
L246:
  store i32 %t380, ptr %count_s12306  ; assignment
  ; [sparrow-io-addresses.adb:131:16]
  ; EXIT (innermost loop)
  br label %L190  ; unconditional exit
L220:
  br label %L207
  ; -- END IF
L207:
  ; [sparrow-io-addresses.adb:134:13]
  ; IF statement
  ; -- evaluate condition
  %t388 = load i32, ptr %stop_s12310, !range !9
  %t389 = load i32, ptr %next_s12309, !range !9
  %t391 = sub nsw i32 %t388, %t389  ; wrapping here is erroneous or impossible
  %t392 = add i32 0, 4
  %t393 = icmp sgt i32 %t391, %t392
  %t394 = zext i1 %t393 to i8
  %t395 = icmp ne i8 %t394, 0
  br label %Lorelse_check250
Lorelse_check250:
  br i1 %t395, label %Lorelse_done249, label %Lorelse_right248
Lorelse_right248:
  %t396 = load i32, ptr %count_s12306, !range !8
  %t397 = add i32 0, 8
  %t398 = icmp eq i32 %t396, %t397
  %t399 = zext i1 %t398 to i8
  %t400 = icmp ne i8 %t399, 0
  br label %Lorelse_merge251
Lorelse_merge251:
  br label %Lorelse_done249
Lorelse_done249:
  %t401 = phi i1 [ true, %Lorelse_check250 ], [ %t400, %Lorelse_merge251 ]
  %t402 = zext i1 %t401 to i8
  %t403 = icmp ne i8 %t402, 0
  br i1 %t403, label %L252, label %L253  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L252:
  ; [sparrow-io-addresses.adb:135:16]
  ; RETURN from Parse_Six
  ret void
L253:
  br label %L247
  ; -- END IF
L247:
  ; [sparrow-io-addresses.adb:137:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:138:16]
  ; VAR Value : i16
  %t404 = add i32 0, 0
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t405 = trunc i32 %t404 to i16
  store i16 %t405, ptr %value_s12314
  ; [sparrow-io-addresses.adb:140:16]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t406 = load i32, ptr %next_s12309, !range !9
  %t407 = load i32, ptr %stop_s12310, !range !9
  %t408 = add i32 0, 1
  %t410 = sub nsw i32 %t407, %t408  ; wrapping here is erroneous or impossible
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.411 = icmp sgt i32 %t406, %t410
  br i1 %Index.range.null.411, label %L257, label %L254, !prof !5  ; -> loop.exit / loop.init
L254:
  store i32 %t406, ptr %index_s12315
  %iteration.mark.412 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L255
L255:
  %t413 = load i32, ptr %index_s12315
  ; [sparrow-io-addresses.adb:141:19]
  ; IF statement
  ; -- evaluate condition
  ; apply Is_Hex (function)
  ; apply Text (symbol)
  %t414 = load {ptr, ptr}, ptr %text_s12302
  %a.data.415 = extractvalue {ptr, ptr} %t414, 0
  %a.bounds.416 = extractvalue {ptr, ptr} %t414, 1
  %a1.first.addr.417 = getelementptr inbounds i32, ptr %a.bounds.416, i32 0
  %a1.first.418 = load i32, ptr %a1.first.addr.417
  %a1.last.addr.419 = getelementptr inbounds i32, ptr %a.bounds.416, i32 1
  %a1.last.420 = load i32, ptr %a1.last.addr.419
  %t421 = load i32, ptr %index_s12315, !range !9
  %a.last.422 = sext i32 %t421 to i64
  %t423 = sext i32 %a1.first.418 to i64
  %t424 = sext i32 %a1.last.420 to i64
  %index.offset.425 = sub i64 %a.last.422, %t423  ; index - first
  %t426 = sub i64 %t424, %t423
  %t427 = add i64 %t426, 1
  %t428 = icmp slt i64 %t427, 1
  %index.room.429 = select i1 %t428, i64 0, i64 %t427  ; the elements
  %index.outside.430 = icmp uge i64 %index.offset.425, %index.room.429
  br i1 %index.outside.430, label %L259, label %L260, !prof !0
L259:
  br label %L168  ; index check failed
L260:
  %t431 = sext i32 %t421 to i64
  %t432 = sext i32 %a1.first.418 to i64
  %elt.offset.433 = sub nsw i64 %t431, %t432  ; index - A'FIRST
  %a.elt.addr.434 = getelementptr inbounds i8, ptr %a.data.415, i64 %elt.offset.433  ; &A (I)
  %a.elt.435 = load i8, ptr %a.elt.addr.434  ; A (I)
  %t438 = zext i8 %a.elt.435 to i32
  %t439 = icmp sge i32 %t438, 0
  %t440 = icmp sle i32 %t438, 255
  %t441 = and i1 %t439, %t440
  br i1 %t441, label %L262, label %L261, !prof !1
L261:
  br label %L168  ; bound check
L262:
  %t442 = call i8 @sparrow__io__addresses__is_hex_s3819386617(i8 %a.elt.435)
  %t444 = icmp ne i8 %t442, 0
  %t445 = xor i1 %t444, 1
  %t443 = zext i1 %t445 to i8
  %t446 = icmp ne i8 %t443, 0
  br i1 %t446, label %L263, label %L264  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L263:
  ; [sparrow-io-addresses.adb:142:22]
  ; RETURN from Parse_Six
  ret void
L264:
  br label %L258
  ; -- END IF
L258:
  ; [sparrow-io-addresses.adb:144:19]
  ; ASSIGN Value :=
  %t447 = load i16, ptr %value_s12314
  %t448 = add i32 0, 16
  %t450 = zext i16 %t447 to i32
  %t451 = mul i32 %t450, %t448
  %t452 = and i32 %t451, 65535  ; wrap at the modulus
  %t453 = trunc i32 %t452 to i16
  ; apply Hex_Value (function)
  ; apply Text (symbol)
  %t454 = load {ptr, ptr}, ptr %text_s12302
  %a.data.455 = extractvalue {ptr, ptr} %t454, 0
  %a.bounds.456 = extractvalue {ptr, ptr} %t454, 1
  %a1.first.addr.457 = getelementptr inbounds i32, ptr %a.bounds.456, i32 0
  %a1.first.458 = load i32, ptr %a1.first.addr.457
  %a1.last.addr.459 = getelementptr inbounds i32, ptr %a.bounds.456, i32 1
  %a1.last.460 = load i32, ptr %a1.last.addr.459
  %t461 = load i32, ptr %index_s12315, !range !9
  %a.last.462 = sext i32 %t461 to i64
  %t463 = sext i32 %a1.first.458 to i64
  %t464 = sext i32 %a1.last.460 to i64
  %index.offset.465 = sub i64 %a.last.462, %t463  ; index - first
  %t466 = sub i64 %t464, %t463
  %t467 = add i64 %t466, 1
  %t468 = icmp slt i64 %t467, 1
  %index.room.469 = select i1 %t468, i64 0, i64 %t467  ; the elements
  %index.outside.470 = icmp uge i64 %index.offset.465, %index.room.469
  br i1 %index.outside.470, label %L265, label %L266, !prof !0
L265:
  br label %L168  ; index check failed
L266:
  %t471 = sext i32 %t461 to i64
  %t472 = sext i32 %a1.first.458 to i64
  %elt.offset.473 = sub nsw i64 %t471, %t472  ; index - A'FIRST
  %a.elt.addr.474 = getelementptr inbounds i8, ptr %a.data.455, i64 %elt.offset.473  ; &A (I)
  %a.elt.475 = load i8, ptr %a.elt.addr.474  ; A (I)
  %t478 = zext i8 %a.elt.475 to i32
  %t479 = icmp sge i32 %t478, 0
  %t480 = icmp sle i32 %t478, 255
  %t481 = and i1 %t479, %t480
  br i1 %t481, label %L268, label %L267, !prof !1
L267:
  br label %L168  ; bound check
L268:
  %t482 = call i16 @sparrow__io__addresses__hex_value_s4290657070(i8 %a.elt.475)
  %t484 = add i16 %t453, %t482
  store i16 %t484, ptr %value_s12314  ; assignment
  br label %L256
L256:
  %Index.at.last.486 = icmp eq i32 %t413, %t410
  br i1 %Index.at.last.486, label %L257, label %L269  ; -> loop.exit / loop.inc
L269:
  %t487 = add nsw i32 %t413, 1
  store i32 %t487, ptr %index_s12315
  br label %L255
L257:
  ; [sparrow-io-addresses.adb:146:16]
  ; ASSIGN Count :=
  %t488 = load i32, ptr %count_s12306, !range !8
  %t489 = add i32 0, 1
  %t491 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t488, i32 %t489)
  %t492 = extractvalue {i32, i1} %t491, 0
  %t493 = extractvalue {i32, i1} %t491, 1
  br i1 %t493, label %L270, label %L271, !prof !0
L270:
  br label %L168  ; arithmetic overflow
L271:
  %t497 = icmp sge i32 %t492, 0
  %t498 = icmp sle i32 %t492, 2147483647
  %t499 = and i1 %t497, %t498
  br i1 %t499, label %L273, label %L272, !prof !1
L272:
  br label %L168  ; bound check
L273:
  store i32 %t492, ptr %count_s12306  ; assignment
  ; [sparrow-io-addresses.adb:147:16]
  ; ASSIGN indexed/slice :=
  %t501 = load i32, ptr %count_s12306, !range !8
  %index.below.first.502 = icmp slt i32 %t501, 1
  %index.above.last.503 = icmp sgt i32 %t501, 8
  %t504 = or i1 %index.below.first.502, %index.above.last.503
  br i1 %t504, label %L274, label %L275, !prof !0
L274:
  br label %L168  ; index check failed
L275:
  %t505 = zext i32 %t501 to i64
  %elt.offset.506 = sub nsw i64 %t505, 1  ; index - A'FIRST
  %a.elt.addr.507 = getelementptr inbounds i16, ptr %groups_s12305, i64 %elt.offset.506  ; &A (I)
  %t508 = load i16, ptr %value_s12314
  ; bound check omitted: the operands confine the value to Unsigned_16
  store i16 %t508, ptr %a.elt.addr.507  ; assignment
  ; [sparrow-io-addresses.adb:150:13]
  ; EXIT (innermost loop) WHEN ...
  ; -- evaluate exit condition
  %t509 = load i32, ptr %stop_s12310, !range !9
  %t511 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.512 = extractvalue {ptr, ptr} %t511, 1
  %a1.last.addr.513 = getelementptr inbounds i32, ptr %a.bounds.512, i32 1
  %a1.last.514 = load i32, ptr %a1.last.addr.513
  %t515 = icmp sgt i32 %t509, %a1.last.514
  %t516 = zext i1 %t515 to i8
  %t517 = icmp ne i8 %t516, 0
  br i1 %t517, label %L277, label %L276
L277:
  br label %L190
L276:
  ; [sparrow-io-addresses.adb:151:13]
  ; IF statement
  ; -- evaluate condition
  %t518 = load i32, ptr %stop_s12310, !range !9
  %t520 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.521 = extractvalue {ptr, ptr} %t520, 1
  %a1.last.addr.522 = getelementptr inbounds i32, ptr %a.bounds.521, i32 1
  %a1.last.523 = load i32, ptr %a1.last.addr.522
  %t524 = icmp slt i32 %t518, %a1.last.523
  %t525 = zext i1 %t524 to i8
  %t526 = icmp ne i8 %t525, 0
  br label %Landthen_check281
Landthen_check281:
  br i1 %t526, label %Landthen_right279, label %Landthen_done280
Landthen_right279:
  ; apply Text (symbol)
  %t527 = load {ptr, ptr}, ptr %text_s12302
  %a.data.528 = extractvalue {ptr, ptr} %t527, 0
  %a.bounds.529 = extractvalue {ptr, ptr} %t527, 1
  %a1.first.addr.530 = getelementptr inbounds i32, ptr %a.bounds.529, i32 0
  %a1.first.531 = load i32, ptr %a1.first.addr.530
  %a1.last.addr.532 = getelementptr inbounds i32, ptr %a.bounds.529, i32 1
  %a1.last.533 = load i32, ptr %a1.last.addr.532
  %t534 = load i32, ptr %stop_s12310, !range !9
  %t535 = add i32 0, 1
  %t537 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t534, i32 %t535)
  %t538 = extractvalue {i32, i1} %t537, 0
  %t539 = extractvalue {i32, i1} %t537, 1
  br i1 %t539, label %L282, label %L283, !prof !0
L282:
  br label %L168  ; arithmetic overflow
L283:
  %a.last.540 = sext i32 %t538 to i64
  %t541 = sext i32 %a1.first.531 to i64
  %t542 = sext i32 %a1.last.533 to i64
  %index.offset.543 = sub i64 %a.last.540, %t541  ; index - first
  %t544 = sub i64 %t542, %t541
  %t545 = add i64 %t544, 1
  %t546 = icmp slt i64 %t545, 1
  %index.room.547 = select i1 %t546, i64 0, i64 %t545  ; the elements
  %index.outside.548 = icmp uge i64 %index.offset.543, %index.room.547
  br i1 %index.outside.548, label %L284, label %L285, !prof !0
L284:
  br label %L168  ; index check failed
L285:
  %t549 = sext i32 %t538 to i64
  %t550 = sext i32 %a1.first.531 to i64
  %elt.offset.551 = sub nsw i64 %t549, %t550  ; index - A'FIRST
  %a.elt.addr.552 = getelementptr inbounds i8, ptr %a.data.528, i64 %elt.offset.551  ; &A (I)
  %a.elt.553 = load i8, ptr %a.elt.addr.552  ; A (I)
  %t554 = add i8 0, 58
  %t555 = icmp eq i8 %a.elt.553, %t554
  %t556 = zext i1 %t555 to i8
  %t557 = icmp ne i8 %t556, 0
  br label %Landthen_merge286
Landthen_merge286:
  br label %Landthen_done280
Landthen_done280:
  %t558 = phi i1 [ false, %Landthen_check281 ], [ %t557, %Landthen_merge286 ]
  %t559 = zext i1 %t558 to i8
  %t560 = icmp ne i8 %t559, 0
  br i1 %t560, label %L287, label %L288  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L287:
  ; [sparrow-io-addresses.adb:152:16]
  ; IF statement
  ; -- evaluate condition
  %t561 = load i8, ptr %has_gap_s12307, !range !10
  %t562 = icmp ne i8 %t561, 0
  br i1 %t562, label %L290, label %L291  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L290:
  ; [sparrow-io-addresses.adb:153:19]
  ; RETURN from Parse_Six
  ret void
L291:
  br label %L289
  ; -- END IF
L289:
  ; [sparrow-io-addresses.adb:155:16]
  ; ASSIGN Has_Gap :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %has_gap_s12307  ; assignment
  ; [sparrow-io-addresses.adb:156:16]
  ; ASSIGN Gap_At :=
  %t565 = load i32, ptr %count_s12306, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t565, ptr %gap_at_s12308  ; assignment
  ; [sparrow-io-addresses.adb:157:16]
  ; ASSIGN Next :=
  %t567 = load i32, ptr %stop_s12310, !range !9
  %t568 = add i32 0, 2
  %t570 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t567, i32 %t568)
  %t571 = extractvalue {i32, i1} %t570, 0
  %t572 = extractvalue {i32, i1} %t570, 1
  br i1 %t572, label %L292, label %L293, !prof !0
L292:
  br label %L168  ; arithmetic overflow
L293:
  %t576 = icmp sge i32 %t571, 1
  %t577 = icmp sle i32 %t571, 2147483647
  %t578 = and i1 %t576, %t577
  br i1 %t578, label %L295, label %L294, !prof !1
L294:
  br label %L168  ; bound check
L295:
  store i32 %t571, ptr %next_s12309  ; assignment
  br label %L278

  ; -- ELSIF #1
  ; [sparrow-io-addresses.adb:158:13]
L288:
  %t579 = load i32, ptr %stop_s12310, !range !9
  %t581 = load {ptr, ptr}, ptr %text_s12302
  %a.bounds.582 = extractvalue {ptr, ptr} %t581, 1
  %a1.last.addr.583 = getelementptr inbounds i32, ptr %a.bounds.582, i32 1
  %a1.last.584 = load i32, ptr %a1.last.addr.583
  %t585 = icmp eq i32 %t579, %a1.last.584
  %t586 = zext i1 %t585 to i8
  %t587 = icmp ne i8 %t586, 0
  br i1 %t587, label %L296, label %L297  ; ELSIF cond
L296:
  ; [sparrow-io-addresses.adb:159:16]
  ; RETURN from Parse_Six
  ret void
L297:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:161:16]
  ; ASSIGN Next :=
  %t588 = load i32, ptr %stop_s12310, !range !9
  %t589 = add i32 0, 1
  %t591 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t588, i32 %t589)
  %t592 = extractvalue {i32, i1} %t591, 0
  %t593 = extractvalue {i32, i1} %t591, 1
  br i1 %t593, label %L298, label %L299, !prof !0
L298:
  br label %L168  ; arithmetic overflow
L299:
  %t597 = icmp sge i32 %t592, 1
  %t598 = icmp sle i32 %t592, 2147483647
  %t599 = and i1 %t597, %t598
  br i1 %t599, label %L301, label %L300, !prof !1
L300:
  br label %L168  ; bound check
L301:
  store i32 %t592, ptr %next_s12309  ; assignment
  br label %L278
  ; -- END IF
L278:
  ; -- back to loop header
  br label %L188
  ; -- END LOOP (L190)
L190:
  ; [sparrow-io-addresses.adb:166:7]
  ; IF statement
  ; -- evaluate condition
  %t600 = load i8, ptr %has_gap_s12307, !range !10
  %t601 = icmp ne i8 %t600, 0
  br label %Landthen_check305
Landthen_check305:
  br i1 %t601, label %Landthen_right303, label %Landthen_done304
Landthen_right303:
  %t602 = load i32, ptr %count_s12306, !range !8
  %t603 = add i32 0, 7
  %t604 = icmp sgt i32 %t602, %t603
  %t605 = zext i1 %t604 to i8
  %t606 = icmp ne i8 %t605, 0
  br label %Landthen_merge306
Landthen_merge306:
  br label %Landthen_done304
Landthen_done304:
  %t607 = phi i1 [ false, %Landthen_check305 ], [ %t606, %Landthen_merge306 ]
  %t608 = zext i1 %t607 to i8
  %t609 = icmp ne i8 %t608, 0
  br label %Lorelse_check309
Lorelse_check309:
  br i1 %t609, label %Lorelse_done308, label %Lorelse_right307
Lorelse_right307:
  %t610 = load i8, ptr %has_gap_s12307, !range !10
  %t612 = icmp ne i8 %t610, 0
  %t613 = xor i1 %t612, 1
  %t611 = zext i1 %t613 to i8
  %t614 = icmp ne i8 %t611, 0
  br label %Landthen_check312
Landthen_check312:
  br i1 %t614, label %Landthen_right310, label %Landthen_done311
Landthen_right310:
  %t615 = load i32, ptr %count_s12306, !range !8
  %t616 = add i32 0, 8
  %t617 = icmp ne i32 %t615, %t616
  %t618 = zext i1 %t617 to i8
  %t619 = icmp ne i8 %t618, 0
  br label %Landthen_merge313
Landthen_merge313:
  br label %Landthen_done311
Landthen_done311:
  %t620 = phi i1 [ false, %Landthen_check312 ], [ %t619, %Landthen_merge313 ]
  %t621 = zext i1 %t620 to i8
  %t622 = icmp ne i8 %t621, 0
  br label %Lorelse_merge314
Lorelse_merge314:
  br label %Lorelse_done308
Lorelse_done308:
  %t623 = phi i1 [ true, %Lorelse_check309 ], [ %t622, %Lorelse_merge314 ]
  %t624 = zext i1 %t623 to i8
  %t625 = icmp ne i8 %t624, 0
  br i1 %t625, label %L315, label %L316  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L315:
  ; [sparrow-io-addresses.adb:167:10]
  ; RETURN from Parse_Six
  ret void
L316:
  br label %L302
  ; -- END IF
L302:
  ; [sparrow-io-addresses.adb:171:7]
  ; FOR Index IN  ... LOOP
  ; -- storage for loop parameter Index
  ; -- compute range bounds
  %t626 = add i32 0, 1
  %t627 = load i32, ptr %count_s12306, !range !8
  ; -- loop.entry: no iteration at all if the range is null
  %Index.range.null.628 = icmp sgt i32 %t626, %t627
  br i1 %Index.range.null.628, label %L320, label %L317, !prof !5  ; -> loop.exit / loop.init
L317:
  store i32 %t626, ptr %index_s12316
  %iteration.mark.629 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L318
L318:
  %t630 = load i32, ptr %index_s12316
  ; [sparrow-io-addresses.adb:172:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:173:13]
  ; CONST Slot : i32
  ; [sparrow-io-addresses.adb:173:42]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t631 = load i32, ptr %index_s12316, !range !8
  %t632 = load i32, ptr %gap_at_s12308, !range !8
  %t633 = icmp sle i32 %t631, %t632
  %t634 = zext i1 %t633 to i8
  %t635 = icmp ne i8 %t634, 0
  br i1 %t635, label %L322, label %L323  ; IF expression condition
L322:
  %t636 = load i32, ptr %index_s12316, !range !8
  br label %L324
L324:
  br label %L321
L323:
  %t637 = load i32, ptr %index_s12316, !range !8
  %t638 = add i32 0, 8
  %t640 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t637, i32 %t638)
  %t641 = extractvalue {i32, i1} %t640, 0
  %t642 = extractvalue {i32, i1} %t640, 1
  br i1 %t642, label %L325, label %L326, !prof !0
L325:
  br label %L168  ; arithmetic overflow
L326:
  %t643 = load i32, ptr %count_s12306, !range !8
  %t645 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t641, i32 %t643)
  %t646 = extractvalue {i32, i1} %t645, 0
  %t647 = extractvalue {i32, i1} %t645, 1
  br i1 %t647, label %L327, label %L328, !prof !0
L327:
  br label %L168  ; arithmetic overflow
L328:
  br label %L329
L329:
  br label %L321
L321:
  %t648 = phi i32 [ %t636, %L324 ], [ %t646, %L329 ]
  %t651 = icmp sge i32 %t648, 1
  %t652 = icmp sle i32 %t648, 2147483647
  %t653 = and i1 %t651, %t652
  br i1 %t653, label %L331, label %L330, !prof !1
L330:
  br label %L168  ; bound check
L331:
  store i32 %t648, ptr %slot_s12317
  ; [sparrow-io-addresses.adb:175:13]
  ; ASSIGN indexed/slice :=
  %t655 = add i32 0, 2
  %t656 = load i32, ptr %slot_s12317, !range !9
  %t658 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t655, i32 %t656)
  %t659 = extractvalue {i32, i1} %t658, 0
  %t660 = extractvalue {i32, i1} %t658, 1
  br i1 %t660, label %L332, label %L333, !prof !0
L332:
  br label %L168  ; arithmetic overflow
L333:
  %t661 = add i32 0, 1
  %t663 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t659, i32 %t661)
  %t664 = extractvalue {i32, i1} %t663, 0
  %t665 = extractvalue {i32, i1} %t663, 1
  br i1 %t665, label %L334, label %L335, !prof !0
L334:
  br label %L168  ; arithmetic overflow
L335:
  %index.below.first.666 = icmp slt i32 %t664, 1
  %index.above.last.667 = icmp sgt i32 %t664, 16
  %t668 = or i1 %index.below.first.666, %index.above.last.667
  br i1 %t668, label %L336, label %L337, !prof !0
L336:
  br label %L168  ; index check failed
L337:
  %t669 = zext i32 %t664 to i64
  %elt.offset.670 = sub nsw i64 %t669, 1  ; index - A'FIRST
  %a.elt.addr.671 = getelementptr inbounds i8, ptr %into_s12303, i64 %elt.offset.670  ; &A (I)
  ; apply Unsigned_8 (type conversion)
  ; apply Shift_Right (function)
  ; apply Groups (symbol)
  %t673 = load i32, ptr %index_s12316, !range !8
  %index.below.first.674 = icmp slt i32 %t673, 1
  %index.above.last.675 = icmp sgt i32 %t673, 8
  %t676 = or i1 %index.below.first.674, %index.above.last.675
  br i1 %t676, label %L338, label %L339, !prof !0
L338:
  br label %L168  ; index check failed
L339:
  %t677 = zext i32 %t673 to i64
  %elt.offset.678 = sub nsw i64 %t677, 1  ; index - A'FIRST
  %a.elt.addr.679 = getelementptr inbounds i16, ptr %groups_s12305, i64 %elt.offset.678  ; &A (I)
  %a.elt.680 = load i16, ptr %a.elt.addr.679  ; A (I)
  %t681 = add i32 0, 8
  %t684 = icmp sge i32 %t681, 0
  %t685 = icmp sle i32 %t681, 2147483647
  %t686 = and i1 %t684, %t685
  br i1 %t686, label %L341, label %L340, !prof !1
L340:
  br label %L168  ; bound check
L341:
  %t687 = call i16 @interfaces__shift_right_s2323338738(i16 %a.elt.680, i32 %t681)
  %t690 = zext i16 %t687 to i32
  %t691 = zext i8 0 to i32
  %t692 = zext i8 255 to i32
  %t693 = icmp uge i32 %t690, %t691
  %t694 = icmp ule i32 %t690, %t692
  %t695 = and i1 %t693, %t694
  br i1 %t695, label %L343, label %L342, !prof !1
L342:
  br label %L168  ; bound check
L343:
  %t696 = trunc i16 %t687 to i8
  ; bound check omitted: the operands confine the value to Unsigned_8
  store i8 %t696, ptr %a.elt.addr.671  ; assignment
  ; [sparrow-io-addresses.adb:176:13]
  ; ASSIGN indexed/slice :=
  %t698 = add i32 0, 2
  %t699 = load i32, ptr %slot_s12317, !range !9
  %t701 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t698, i32 %t699)
  %t702 = extractvalue {i32, i1} %t701, 0
  %t703 = extractvalue {i32, i1} %t701, 1
  br i1 %t703, label %L344, label %L345, !prof !0
L344:
  br label %L168  ; arithmetic overflow
L345:
  %index.below.first.704 = icmp slt i32 %t702, 1
  %index.above.last.705 = icmp sgt i32 %t702, 16
  %t706 = or i1 %index.below.first.704, %index.above.last.705
  br i1 %t706, label %L346, label %L347, !prof !0
L346:
  br label %L168  ; index check failed
L347:
  %t707 = zext i32 %t702 to i64
  %elt.offset.708 = sub nsw i64 %t707, 1  ; index - A'FIRST
  %a.elt.addr.709 = getelementptr inbounds i8, ptr %into_s12303, i64 %elt.offset.708  ; &A (I)
  ; apply Unsigned_8 (type conversion)
  ; apply Groups (symbol)
  %t711 = load i32, ptr %index_s12316, !range !8
  %index.below.first.712 = icmp slt i32 %t711, 1
  %index.above.last.713 = icmp sgt i32 %t711, 8
  %t714 = or i1 %index.below.first.712, %index.above.last.713
  br i1 %t714, label %L348, label %L349, !prof !0
L348:
  br label %L168  ; index check failed
L349:
  %t715 = zext i32 %t711 to i64
  %elt.offset.716 = sub nsw i64 %t715, 1  ; index - A'FIRST
  %a.elt.addr.717 = getelementptr inbounds i16, ptr %groups_s12305, i64 %elt.offset.716  ; &A (I)
  %a.elt.718 = load i16, ptr %a.elt.addr.717  ; A (I)
  %t719 = add i32 0, 255
  %t721 = zext i16 %a.elt.718 to i32
  %t720 = and i32 %t721, %t719
  %t722 = and i32 %t720, 65535  ; wrap at the modulus
  %t723 = trunc i32 %t722 to i16
  %t726 = zext i16 %t723 to i32
  %t727 = zext i8 0 to i32
  %t728 = zext i8 255 to i32
  %t729 = icmp uge i32 %t726, %t727
  %t730 = icmp ule i32 %t726, %t728
  %t731 = and i1 %t729, %t730
  br i1 %t731, label %L351, label %L350, !prof !1
L350:
  br label %L168  ; bound check
L351:
  %t732 = trunc i16 %t723 to i8
  ; bound check omitted: the operands confine the value to Unsigned_8
  store i8 %t732, ptr %a.elt.addr.709  ; assignment
  br label %L319
L319:
  %Index.at.last.733 = icmp eq i32 %t630, %t627
  br i1 %Index.at.last.733, label %L320, label %L352  ; -> loop.exit / loop.inc
L352:
  %t734 = add nsw i32 %t630, 1
  store i32 %t734, ptr %index_s12316
  br label %L318
L320:
  ; [sparrow-io-addresses.adb:179:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 1, ptr %valid_s12304  ; assignment
  ret void
}


; ============================================================
; PROCEDURE Parse_Address
  ; [sparrow-io-addresses.adb:182:4]
; ============================================================
define void @sparrow__io__addresses__parse_address_s2468842835({ptr, ptr} %p0, ptr nonnull noalias nocapture dereferenceable(17) %p1, ptr nonnull noalias nocapture dereferenceable(1) %p2) {
entry:
  %text_s12318 = alloca {ptr, ptr}
  %raw_s12321 = alloca [16 x i8], align 4
  %quad_s12322 = alloca [4 x i8], align 4
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t167 = alloca i8  ; copy-in/copy-out temp
  %t177 = alloca [17 x i8]  ; record aggregate
  %t184 = alloca i8
  %symbol__component_s12360 = alloca ptr  ; the component this iteration names
  %t185 = alloca i64  ; which component the iteration is at
  %t218 = alloca i8  ; copy-in/copy-out temp
  %t228 = alloca [17 x i8]  ; record aggregate
  %t237 = alloca i8  ; copy-in/copy-out temp
  %t251 = alloca i136, align 8  ; the result came back as a value
  store {ptr, ptr} %p0, ptr %text_s12318
  %address_s12319 = getelementptr i8, ptr %p1, i64 0  ; by-ref param
  %valid_s12320 = getelementptr i8, ptr %p2, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:183:7]
  ; VAR Raw : ptr
  ; [sparrow-io-addresses.adb:184:7]
  ; VAR Quad : ptr
  ; [sparrow-io-addresses.adb:186:7]
  ; ASSIGN Address :=
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12319, ptr @sparrow__io__addresses__any_ipv4, i64 17, i1 false)
  ; [sparrow-io-addresses.adb:187:7]
  ; ASSIGN Valid :=
  ; bound check omitted: the operands confine the value to BOOLEAN
  store i8 0, ptr %valid_s12320  ; assignment
  ; [sparrow-io-addresses.adb:188:7]
  ; IF statement
  ; -- evaluate condition
  %t11 = load {ptr, ptr}, ptr %text_s12318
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
  %t23 = add i32 0, 0
  %t25 = sext i32 %t23 to i64
  %t24 = icmp eq i64 %t22, %t25
  %t26 = zext i1 %t24 to i8
  %t27 = icmp ne i8 %t26, 0
  br label %Lorelse_check358
Lorelse_check358:
  br i1 %t27, label %Lorelse_done357, label %Lorelse_right356
Lorelse_right356:
  %t29 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.30 = extractvalue {ptr, ptr} %t29, 1
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds.30, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = add i32 0, 2147483647  ; Last'LAST
  %t34 = icmp eq i32 %a1.last.32, %t33
  %t35 = zext i1 %t34 to i8
  %t36 = icmp ne i8 %t35, 0
  br label %Lorelse_merge359
Lorelse_merge359:
  br label %Lorelse_done357
Lorelse_done357:
  %t37 = phi i1 [ true, %Lorelse_check358 ], [ %t36, %Lorelse_merge359 ]
  %t38 = zext i1 %t37 to i8
  %t39 = icmp ne i8 %t38, 0
  br i1 %t39, label %L360, label %L361  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L360:
  ; [sparrow-io-addresses.adb:189:10]
  ; RETURN from Parse_Address
  ret void
L361:
  br label %L355
  ; -- END IF
L355:
  ; [sparrow-io-addresses.adb:192:7]
  ; IF statement
  ; -- evaluate condition
  ; apply Text (symbol)
  %t40 = load {ptr, ptr}, ptr %text_s12318
  %a.data = extractvalue {ptr, ptr} %t40, 0
  %a.bounds.42 = extractvalue {ptr, ptr} %t40, 1
  %a1.first.addr.43 = getelementptr inbounds i32, ptr %a.bounds.42, i32 0
  %a1.first.44 = load i32, ptr %a1.first.addr.43
  %a1.last.addr.45 = getelementptr inbounds i32, ptr %a.bounds.42, i32 1
  %a1.last.46 = load i32, ptr %a1.last.addr.45
  %t48 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.49 = extractvalue {ptr, ptr} %t48, 1
  %a1.first.addr.50 = getelementptr inbounds i32, ptr %a.bounds.49, i32 0
  %a1.first.51 = load i32, ptr %a1.first.addr.50
  %a.last = sext i32 %a1.first.51 to i64
  %t53 = sext i32 %a1.first.44 to i64
  %t54 = sext i32 %a1.last.46 to i64
  %index.offset = sub i64 %a.last, %t53  ; index - first
  %t56 = sub i64 %t54, %t53
  %t57 = add i64 %t56, 1
  %t58 = icmp slt i64 %t57, 1
  %index.room = select i1 %t58, i64 0, i64 %t57  ; the elements
  %index.outside = icmp uge i64 %index.offset, %index.room
  br i1 %index.outside, label %L363, label %L364, !prof !0
L363:
  br label %L365
L365:
  %t61 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t61)  ; index check failed
  unreachable
L364:
  %t62 = sext i32 %a1.first.51 to i64
  %t63 = sext i32 %a1.first.44 to i64
  %elt.offset = sub nsw i64 %t62, %t63  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %a.data, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t67 = add i8 0, 91
  %t68 = icmp eq i8 %a.elt, %t67
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L366, label %L367  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L366:
  ; [sparrow-io-addresses.adb:193:10]
  ; IF statement
  ; -- evaluate condition
  %t72 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = sext i32 %a1.first.75 to i64
  %t79 = sext i32 %a1.last.77 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t84 = add i32 0, 4
  %t86 = sext i32 %t84 to i64
  %t85 = icmp slt i64 %t83, %t86
  %t87 = zext i1 %t85 to i8
  %t88 = icmp ne i8 %t87, 0
  br label %Lorelse_check371
Lorelse_check371:
  br i1 %t88, label %Lorelse_done370, label %Lorelse_right369
Lorelse_right369:
  ; apply Text (symbol)
  %t89 = load {ptr, ptr}, ptr %text_s12318
  %a.data.90 = extractvalue {ptr, ptr} %t89, 0
  %a.bounds.91 = extractvalue {ptr, ptr} %t89, 1
  %a1.first.addr.92 = getelementptr inbounds i32, ptr %a.bounds.91, i32 0
  %a1.first.93 = load i32, ptr %a1.first.addr.92
  %a1.last.addr.94 = getelementptr inbounds i32, ptr %a.bounds.91, i32 1
  %a1.last.95 = load i32, ptr %a1.last.addr.94
  %t97 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.98 = extractvalue {ptr, ptr} %t97, 1
  %a1.last.addr.99 = getelementptr inbounds i32, ptr %a.bounds.98, i32 1
  %a1.last.100 = load i32, ptr %a1.last.addr.99
  %a.last.101 = sext i32 %a1.last.100 to i64
  %t102 = sext i32 %a1.first.93 to i64
  %t103 = sext i32 %a1.last.95 to i64
  %index.offset.104 = sub i64 %a.last.101, %t102  ; index - first
  %t105 = sub i64 %t103, %t102
  %t106 = add i64 %t105, 1
  %t107 = icmp slt i64 %t106, 1
  %index.room.108 = select i1 %t107, i64 0, i64 %t106  ; the elements
  %index.outside.109 = icmp uge i64 %index.offset.104, %index.room.108
  br i1 %index.outside.109, label %L372, label %L373, !prof !0
L372:
  br label %L365  ; index check failed
L373:
  %t110 = sext i32 %a1.last.100 to i64
  %t111 = sext i32 %a1.first.93 to i64
  %elt.offset.112 = sub nsw i64 %t110, %t111  ; index - A'FIRST
  %a.elt.addr.113 = getelementptr inbounds i8, ptr %a.data.90, i64 %elt.offset.112  ; &A (I)
  %a.elt.114 = load i8, ptr %a.elt.addr.113  ; A (I)
  %t115 = add i8 0, 93
  %t116 = icmp ne i8 %a.elt.114, %t115
  %t117 = zext i1 %t116 to i8
  %t118 = icmp ne i8 %t117, 0
  br label %Lorelse_merge374
Lorelse_merge374:
  br label %Lorelse_done370
Lorelse_done370:
  %t119 = phi i1 [ true, %Lorelse_check371 ], [ %t118, %Lorelse_merge374 ]
  %t120 = zext i1 %t119 to i8
  %t121 = icmp ne i8 %t120, 0
  br i1 %t121, label %L375, label %L376  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L375:
  ; [sparrow-io-addresses.adb:194:13]
  ; RETURN from Parse_Address
  ret void
L376:
  br label %L368
  ; -- END IF
L368:
  ; [sparrow-io-addresses.adb:196:10]
  ; CALL Parse_Six
  ; apply Parse_Six (procedure)
  ; apply Text (symbol)
  %t122 = load {ptr, ptr}, ptr %text_s12318
  %a.data.123 = extractvalue {ptr, ptr} %t122, 0
  %a.bounds.124 = extractvalue {ptr, ptr} %t122, 1
  %a1.first.addr.125 = getelementptr inbounds i32, ptr %a.bounds.124, i32 0
  %a1.first.126 = load i32, ptr %a1.first.addr.125
  %a1.last.addr.127 = getelementptr inbounds i32, ptr %a.bounds.124, i32 1
  %a1.last.128 = load i32, ptr %a1.last.addr.127
  %t130 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.131 = extractvalue {ptr, ptr} %t130, 1
  %a1.first.addr.132 = getelementptr inbounds i32, ptr %a.bounds.131, i32 0
  %a1.first.133 = load i32, ptr %a1.first.addr.132
  %t134 = add i32 0, 1
  %t136 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %a1.first.133, i32 %t134)
  %t137 = extractvalue {i32, i1} %t136, 0
  %t138 = extractvalue {i32, i1} %t136, 1
  br i1 %t138, label %L377, label %L378, !prof !0
L377:
  br label %L365  ; arithmetic overflow
L378:
  %t140 = load {ptr, ptr}, ptr %text_s12318
  %a.bounds.141 = extractvalue {ptr, ptr} %t140, 1
  %a1.last.addr.142 = getelementptr inbounds i32, ptr %a.bounds.141, i32 1
  %a1.last.143 = load i32, ptr %a1.last.addr.142
  %t144 = add i32 0, 1
  %t146 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %a1.last.143, i32 %t144)
  %t147 = extractvalue {i32, i1} %t146, 0
  %t148 = extractvalue {i32, i1} %t146, 1
  br i1 %t148, label %L379, label %L380, !prof !0
L379:
  br label %L365  ; arithmetic overflow
L380:
  %t149 = icmp slt i32 %t137, %a1.first.126
  %t150 = icmp sgt i32 %t137, %a1.last.128
  %t151 = or i1 %t149, %t150
  %t152 = icmp slt i32 %t147, %a1.first.126
  %t153 = or i1 %t151, %t152
  %t154 = icmp sgt i32 %t147, %a1.last.128
  %t155 = or i1 %t153, %t154
  %t156 = icmp sle i32 %t137, %t147
  %t157 = and i1 %t155, %t156
  br i1 %t157, label %L381, label %L382, !prof !0
L381:
  br label %L365  ; slice bound outside array
L382:
  %t158 = sub i32 %t137, %a1.first.126
  %slice.data = getelementptr inbounds [1 x i8], ptr %a.data.123, i32 %t158  ; &A (slice'FIRST)
  %a1.first.addr.161 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t137, ptr %a1.first.addr.161
  %a1.last.addr.162 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t147, ptr %a1.last.addr.162
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %t168 = load i8, ptr %valid_s12320
  store i8 %t168, ptr %t167  ; copy-in
  call void @sparrow__io__addresses__parse_six_s2658018781({ptr, ptr} %fat, ptr %raw_s12321, ptr %t167)
  %t169 = load i8, ptr %t167  ; copy-out
  %t172 = sext i8 %t169 to i32
  %t173 = icmp sge i32 %t172, 0
  %t174 = icmp sle i32 %t172, 1
  %t175 = and i1 %t173, %t174
  br i1 %t175, label %L384, label %L383, !prof !1
L383:
  br label %L365  ; bound check
L384:
  store i8 %t169, ptr %valid_s12320  ; OUT param copy-back
  ; [sparrow-io-addresses.adb:197:10]
  ; ASSIGN Address :=
  %t178 = getelementptr i8, ptr %t177, i64 0  ; field
  store i8 1, ptr %t178
  %t180 = getelementptr i8, ptr %t177, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t180, ptr %raw_s12321, i64 16, i1 false)
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12319, ptr %t177, i64 17, i1 false)
  br label %L362

  ; -- ELSIF #1
  ; [sparrow-io-addresses.adb:198:7]
L367:
  ; [sparrow-io-addresses.adb:198:14]
  ; FOR SOME ... => quantified expression
  store i8 0, ptr %t184
  ; [sparrow-io-addresses.adb:198:14]
  ; FOR Symbol OF  ... LOOP
  ; -- where the component Symbol names lives
  ; -- the array, evaluated once
  %t186 = load {ptr, ptr}, ptr %text_s12318
  %a.data.187 = extractvalue {ptr, ptr} %t186, 0
  %a.bounds.188 = extractvalue {ptr, ptr} %t186, 1
  %a1.first.addr.189 = getelementptr inbounds i32, ptr %a.bounds.188, i32 0
  %a1.first.190 = load i32, ptr %a1.first.addr.189
  %a1.last.addr.191 = getelementptr inbounds i32, ptr %a.bounds.188, i32 1
  %a1.last.192 = load i32, ptr %a1.last.addr.191
  %t193 = sext i32 %a1.first.190 to i64
  %t194 = sext i32 %a1.last.192 to i64
  %t195 = sub i64 %t194, %t193
  %t196 = add i64 %t195, 1
  %t197 = icmp sgt i64 %t193, %t194
  %t198 = select i1 %t197, i64 0, i64 %t196
  %Symbol.last = sub i64 %t198, 1  ; the last component
  ; -- loop.entry: a null array has no components at all
  %Symbol.none = icmp sle i64 %t198, 0
  br i1 %Symbol.none, label %L390, label %L387, !prof !5  ; -> loop.exit / loop.init
L387:
  store i64 0, ptr %t185
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L388
L388:
  %t203 = load i64, ptr %t185
  %a.elt.addr.204 = getelementptr inbounds i8, ptr %a.data.187, i64 %t203  ; &A (I)
  store ptr %a.elt.addr.204, ptr %symbol__component_s12360  ; the component this iteration names
  ; -- the predicate, for this value of the loop parameter
  %t206 = load ptr, ptr %symbol__component_s12360  ; renamed address
  %t205 = load i8, ptr %t206
  %t207 = add i8 0, 58
  %t208 = icmp eq i8 %t205, %t207
  %t209 = zext i1 %t208 to i8
  %t210 = icmp ne i8 %t209, 0
  br i1 %t210, label %L392, label %L391  ; the predicate decides / the domain goes on
L392:
  br label %L386
L391:
  br label %L389
L389:
  %t211 = icmp eq i64 %t203, %Symbol.last
  br i1 %t211, label %L390, label %L393  ; -> loop.exit / loop.inc
L393:
  %t212 = add nsw i64 %t203, 1
  store i64 %t212, ptr %t185
  br label %L388
L390:
  br label %L385
  ; -- the predicate decided the value before the domain ran out
L386:
  store i8 1, ptr %t184
  br label %L385
L385:
  %t213 = load i8, ptr %t184
  %t214 = icmp ne i8 %t213, 0
  br i1 %t214, label %L394, label %L395  ; ELSIF cond
L394:
  ; [sparrow-io-addresses.adb:199:10]
  ; CALL Parse_Six
  ; apply Parse_Six (procedure)
  %t215 = load {ptr, ptr}, ptr %text_s12318
  %t219 = load i8, ptr %valid_s12320
  store i8 %t219, ptr %t218  ; copy-in
  call void @sparrow__io__addresses__parse_six_s2658018781({ptr, ptr} %t215, ptr %raw_s12321, ptr %t218)
  %t220 = load i8, ptr %t218  ; copy-out
  %t223 = sext i8 %t220 to i32
  %t224 = icmp sge i32 %t223, 0
  %t225 = icmp sle i32 %t223, 1
  %t226 = and i1 %t224, %t225
  br i1 %t226, label %L397, label %L396, !prof !1
L396:
  br label %L365  ; bound check
L397:
  store i8 %t220, ptr %valid_s12320  ; OUT param copy-back
  ; [sparrow-io-addresses.adb:200:10]
  ; ASSIGN Address :=
  %t229 = getelementptr i8, ptr %t228, i64 0  ; field
  store i8 1, ptr %t229
  %t231 = getelementptr i8, ptr %t228, i64 1  ; field
  call void @llvm.memcpy.p0.p0.i64(ptr %t231, ptr %raw_s12321, i64 16, i1 false)
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12319, ptr %t228, i64 17, i1 false)
  br label %L362
L395:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:202:10]
  ; CALL Parse_Quad
  ; apply Parse_Quad (procedure)
  %t234 = load {ptr, ptr}, ptr %text_s12318
  %t238 = load i8, ptr %valid_s12320
  store i8 %t238, ptr %t237  ; copy-in
  call void @sparrow__io__addresses__parse_quad_s2658018781({ptr, ptr} %t234, ptr %quad_s12322, ptr %t237)
  %t239 = load i8, ptr %t237  ; copy-out
  %t242 = sext i8 %t239 to i32
  %t243 = icmp sge i32 %t242, 0
  %t244 = icmp sle i32 %t242, 1
  %t245 = and i1 %t243, %t244
  br i1 %t245, label %L399, label %L398, !prof !1
L398:
  br label %L365  ; bound check
L399:
  store i8 %t239, ptr %valid_s12320  ; OUT param copy-back
  ; [sparrow-io-addresses.adb:203:10]
  ; ASSIGN Address :=
  ; apply From_Bytes (function)
  %fat.data.248 = insertvalue {ptr, ptr} undef, ptr %quad_s12322, 0
  %fat.249 = insertvalue {ptr, ptr} %fat.data.248, ptr @.bnd2, 1
  %t250 = call i136 @sparrow__io__addresses__from_bytes_s2929257355({ptr, ptr} %fat.249)
  store i136 %t250, ptr %t251, align 8
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12319, ptr %t251, i64 17, i1 false)
  br label %L362
  ; -- END IF
L362:
  ; [sparrow-io-addresses.adb:206:7]
  ; IF statement
  ; -- evaluate condition
  %t253 = load i8, ptr %valid_s12320
  %t255 = icmp ne i8 %t253, 0
  %t256 = xor i1 %t255, 1
  %t254 = zext i1 %t256 to i8
  %t257 = icmp ne i8 %t254, 0
  br i1 %t257, label %L401, label %L402  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L401:
  ; [sparrow-io-addresses.adb:207:10]
  ; ASSIGN Address :=
  call void @llvm.memmove.p0.p0.i64(ptr %address_s12319, ptr @sparrow__io__addresses__any_ipv4, i64 17, i1 false)
  br label %L400
L402:
  br label %L400
  ; -- END IF
L400:
  ret void
}

  ; [sparrow-io-addresses.adb:214:4]
  ; CONST Hex_Digits : ptr
@sparrow__io__addresses__hex_digits = global [16 x i8] zeroinitializer, align 4

; ============================================================
; FUNCTION Group_Image
  ; [sparrow-io-addresses.adb:217:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__group_image_s4220142115(i16 %p0) {
entry:
  %value_s12327 = alloca i16
  %result_s12328 = alloca [4 x i8], align 4
  %last_s12329 = alloca i32
  %position_s12330 = alloca i32  ; loop parameter
  %digit_s12331 = alloca i16
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  store i16 %p0, ptr %value_s12327
  ; [sparrow-io-addresses.adb:219:7]
  ; VAR Result : ptr
  %t6 = getelementptr [4 x i8], ptr @.str1, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd3, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t12 = sext i32 1 to i64
  %t13 = sext i32 4 to i64
  %t14 = sub i64 %t13, %t12
  %t15 = add i64 %t14, 1
  %t16 = icmp sgt i64 %t12, %t13
  %t17 = select i1 %t16, i64 0, i64 %t15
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
  %a1.first.addr.29 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.30 = load i32, ptr %a1.first.addr.29
  %a1.last.addr.31 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.32 = load i32, ptr %a1.last.addr.31
  %t33 = sext i32 %a1.first.30 to i64
  %t34 = sext i32 %a1.last.32 to i64
  %t35 = sub i64 %t34, %t33
  %t36 = add i64 %t35, 1
  %t37 = icmp sgt i64 %t33, %t34
  %t38 = select i1 %t37, i64 0, i64 %t36
  %t39 = sext i32 1 to i64
  %t40 = sext i32 4 to i64
  %t41 = sub i64 %t40, %t39
  %t42 = add i64 %t41, 1
  %t43 = icmp sgt i64 %t39, %t40
  %t44 = select i1 %t43, i64 0, i64 %t42
  %t45 = icmp ne i64 %t38, 0
  %t46 = icmp ne i64 %t17, 0
  %t47 = or i1 %t45, %t46
  %t48 = icmp ne i64 %t28, %t44
  %t49 = and i1 %t48, %t47
  br i1 %t49, label %L405, label %L406, !prof !0
L405:
  br label %L407
L407:
  %t50 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t50)  ; length check failed
  unreachable
L406:
  call void @llvm.memmove.p0.p0.i64(ptr %result_s12328, ptr %a.data, i64 4, i1 false)
  ; [sparrow-io-addresses.adb:220:7]
  ; VAR Last : i32
  %t52 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t52, ptr %last_s12329
  ; [sparrow-io-addresses.adb:222:7]
  ; FOR Position IN REVERSE ... LOOP
  ; -- storage for loop parameter Position
  ; -- compute range bounds
  %t53 = add i32 0, 0
  %t54 = add i32 0, 3
  ; -- loop.entry: no iteration at all if the range is null
  %Position.range.null = icmp sgt i32 %t53, %t54
  br i1 %Position.range.null, label %L411, label %L408, !prof !5  ; -> loop.exit / loop.init
L408:
  store i32 %t54, ptr %position_s12330
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L409
L409:
  %t57 = load i32, ptr %position_s12330
  ; [sparrow-io-addresses.adb:223:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:224:13]
  ; CONST Digit : i16
  ; apply Shift_Right (function)
  %t58 = load i16, ptr %value_s12327
  %t59 = add i32 0, 4
  %t60 = load i32, ptr %position_s12330, !range !11
  %t62 = mul nsw i32 %t59, %t60  ; wrapping here is erroneous or impossible
  %t65 = icmp sge i32 %t62, 0
  %t66 = icmp sle i32 %t62, 2147483647
  %t67 = and i1 %t65, %t66
  br i1 %t67, label %L413, label %L412, !prof !1
L412:
  br label %L407  ; bound check
L413:
  %t68 = call i16 @interfaces__shift_right_s2323338738(i16 %t58, i32 %t62)
  %t69 = add i32 0, 15
  %t71 = zext i16 %t68 to i32
  %t70 = and i32 %t71, %t69
  %t72 = and i32 %t70, 65535  ; wrap at the modulus
  %t73 = trunc i32 %t72 to i16
  store i16 %t73, ptr %digit_s12331
  ; [sparrow-io-addresses.adb:226:13]
  ; IF statement
  ; -- evaluate condition
  %t74 = load i32, ptr %last_s12329, !range !8
  %t75 = add i32 0, 0
  %t76 = icmp sgt i32 %t74, %t75
  %t77 = zext i1 %t76 to i8
  %t78 = icmp ne i8 %t77, 0
  br label %Lorelse_check417
Lorelse_check417:
  br i1 %t78, label %Lorelse_done416, label %Lorelse_right415
Lorelse_right415:
  %t79 = load i16, ptr %digit_s12331
  %t80 = add i32 0, 0
  %t82 = zext i16 %t79 to i32
  %t81 = icmp ne i32 %t82, %t80
  %t83 = zext i1 %t81 to i8
  %t84 = icmp ne i8 %t83, 0
  br label %Lorelse_merge418
Lorelse_merge418:
  br label %Lorelse_done416
Lorelse_done416:
  %t85 = phi i1 [ true, %Lorelse_check417 ], [ %t84, %Lorelse_merge418 ]
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br label %Lorelse_check421
Lorelse_check421:
  br i1 %t87, label %Lorelse_done420, label %Lorelse_right419
Lorelse_right419:
  %t88 = load i32, ptr %position_s12330, !range !11
  %t89 = add i32 0, 0
  %t90 = icmp eq i32 %t88, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Lorelse_merge422
Lorelse_merge422:
  br label %Lorelse_done420
Lorelse_done420:
  %t93 = phi i1 [ true, %Lorelse_check421 ], [ %t92, %Lorelse_merge422 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L423, label %L424  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L423:
  ; [sparrow-io-addresses.adb:227:16]
  ; ASSIGN Last :=
  %t96 = load i32, ptr %last_s12329, !range !8
  %t97 = add i32 0, 1
  %t99 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t96, i32 %t97)
  %t100 = extractvalue {i32, i1} %t99, 0
  %t101 = extractvalue {i32, i1} %t99, 1
  br i1 %t101, label %L425, label %L426, !prof !0
L425:
  br label %L407  ; arithmetic overflow
L426:
  %t105 = icmp sge i32 %t100, 0
  %t106 = icmp sle i32 %t100, 2147483647
  %t107 = and i1 %t105, %t106
  br i1 %t107, label %L428, label %L427, !prof !1
L427:
  br label %L407  ; bound check
L428:
  store i32 %t100, ptr %last_s12329  ; assignment
  ; [sparrow-io-addresses.adb:228:16]
  ; ASSIGN indexed/slice :=
  %t109 = load i32, ptr %last_s12329, !range !8
  %index.below.first = icmp slt i32 %t109, 1
  %index.above.last = icmp sgt i32 %t109, 4
  %t112 = or i1 %index.below.first, %index.above.last
  br i1 %t112, label %L429, label %L430, !prof !0
L429:
  br label %L407  ; index check failed
L430:
  %t113 = zext i32 %t109 to i64
  %elt.offset = sub nsw i64 %t113, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %result_s12328, i64 %elt.offset  ; &A (I)
  ; apply Hex_Digits (symbol)
  ; apply NATURAL (type conversion)
  %t117 = load i16, ptr %digit_s12331
  ; bound check omitted: the operands confine the value to NATURAL
  %t118 = zext i16 %t117 to i32
  %t119 = add i32 0, 1
  %t121 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t118, i32 %t119)
  %t122 = extractvalue {i32, i1} %t121, 0
  %t123 = extractvalue {i32, i1} %t121, 1
  br i1 %t123, label %L431, label %L432, !prof !0
L431:
  br label %L407  ; arithmetic overflow
L432:
  %index.below.first.124 = icmp slt i32 %t122, 1
  %index.above.last.125 = icmp sgt i32 %t122, 16
  %t126 = or i1 %index.below.first.124, %index.above.last.125
  br i1 %t126, label %L433, label %L434, !prof !0
L433:
  br label %L407  ; index check failed
L434:
  %t127 = zext i32 %t122 to i64
  %elt.offset.128 = sub nsw i64 %t127, 1  ; index - A'FIRST
  %a.elt.addr.129 = getelementptr inbounds i8, ptr @sparrow__io__addresses__hex_digits, i64 %elt.offset.128  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr.129  ; A (I)
  ; bound check omitted: the operands confine the value to Char
  store i8 %a.elt, ptr %a.elt.addr  ; assignment
  br label %L414
L424:
  br label %L414
  ; -- END IF
L414:
  br label %L410
L410:
  %Position.at.last = icmp eq i32 %t57, %t53
  br i1 %Position.at.last, label %L411, label %L435  ; -> loop.exit / loop.inc
L435:
  %t132 = sub nsw i32 %t57, 1
  store i32 %t132, ptr %position_s12330
  br label %L409
L411:
  ; [sparrow-io-addresses.adb:232:7]
  ; RETURN from Group_Image
  ; apply Result (symbol)
  %t134 = add i32 0, 1
  %t135 = load i32, ptr %last_s12329, !range !8
  %t138 = icmp slt i32 %t134, 1
  %t139 = icmp sgt i32 %t134, 4
  %t140 = or i1 %t138, %t139
  %t141 = icmp slt i32 %t135, 1
  %t142 = or i1 %t140, %t141
  %t143 = icmp sgt i32 %t135, 4
  %t144 = or i1 %t142, %t143
  %t145 = icmp sle i32 %t134, %t135
  %t146 = and i1 %t144, %t145
  br i1 %t146, label %L436, label %L437, !prof !0
L436:
  br label %L407  ; slice bound outside array
L437:
  %t147 = sub i32 %t134, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %result_s12328, i32 %t147  ; &A (slice'FIRST)
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t134, ptr %a1.first.addr.150
  %a1.last.addr.151 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t135, ptr %a1.last.addr.151
  %fat.data.152 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.153 = insertvalue {ptr, ptr} %fat.data.152, ptr %a.bounds.slot, 1
  %a.data.154 = extractvalue {ptr, ptr} %fat.153, 0
  %a.bounds.155 = extractvalue {ptr, ptr} %fat.153, 1
  %a1.first.addr.156 = getelementptr inbounds i32, ptr %a.bounds.155, i32 0
  %a1.first.157 = load i32, ptr %a1.first.addr.156
  %a1.last.addr.158 = getelementptr inbounds i32, ptr %a.bounds.155, i32 1
  %a1.last.159 = load i32, ptr %a1.last.addr.158
  %t160 = sext i32 %a1.first.157 to i64
  %t161 = sext i32 %a1.last.159 to i64
  %t162 = sub i64 %t161, %t160
  %t163 = add i64 %t162, 1
  %t164 = icmp sgt i64 %t160, %t161
  %t165 = select i1 %t164, i64 0, i64 %t163
  %t166 = mul i64 %t165, 1
  %a.block.bytes = add i64 %t166, 8  ; bounds and elements together
  %a.bounds.168 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.169 = getelementptr i8, ptr %a.bounds.168, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.168, ptr %a.bounds.155, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.169, ptr %a.data.154, i64 %t166, i1 false)
  %fat.data.170 = insertvalue {ptr, ptr} undef, ptr %a.data.169, 0
  %fat.171 = insertvalue {ptr, ptr} %fat.data.170, ptr %a.bounds.168, 1
  ret {ptr, ptr} %fat.171
}


; ============================================================
; FUNCTION Decimal_Image
  ; [sparrow-io-addresses.adb:235:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__decimal_image_s2986327238(i8 %p0) {
entry:
  %value_s12333 = alloca i8
  %digit_s12334 = alloca [10 x i8], align 4
  %t62 = alloca [3 x i8]  ; array aggregate
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %t158 = alloca [2 x i8]  ; array aggregate
  %a.bounds.slot.201 = alloca [2 x i32]  ; bounds for 1 dims
  %t224 = alloca [1 x i8]  ; array aggregate
  %a.bounds.slot.243 = alloca [2 x i32]  ; bounds for 1 dims
  store i8 %p0, ptr %value_s12333
  ; [sparrow-io-addresses.adb:237:7]
  ; CONST Digit : ptr
  %t6 = getelementptr [10 x i8], ptr @.str2, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t6, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd4, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t12 = zext i8 0 to i32
  %t13 = zext i8 9 to i32
  %t14 = sub i32 %t13, %t12
  %t15 = add i32 %t14, 1
  %t16 = icmp sgt i32 %t12, %t13
  %t17 = select i1 %t16, i32 0, i32 %t15
  %t18 = sext i32 %t17 to i64
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i8, ptr %a.bounds, i32 0
  %a1.first = load i8, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i8, ptr %a.bounds, i32 1
  %a1.last = load i8, ptr %a1.last.addr
  %t24 = zext i8 %a1.first to i32
  %t25 = zext i8 %a1.last to i32
  %t26 = sub i32 %t25, %t24
  %t27 = add i32 %t26, 1
  %t28 = icmp sgt i32 %t24, %t25
  %t29 = select i1 %t28, i32 0, i32 %t27
  %t30 = sext i32 %t29 to i64
  %a1.first.addr.31 = getelementptr inbounds i8, ptr %a.bounds, i32 0
  %a1.first.32 = load i8, ptr %a1.first.addr.31
  %a1.last.addr.33 = getelementptr inbounds i8, ptr %a.bounds, i32 1
  %a1.last.34 = load i8, ptr %a1.last.addr.33
  %t35 = zext i8 %a1.first.32 to i32
  %t36 = zext i8 %a1.last.34 to i32
  %t37 = sub i32 %t36, %t35
  %t38 = add i32 %t37, 1
  %t39 = icmp sgt i32 %t35, %t36
  %t40 = select i1 %t39, i32 0, i32 %t38
  %t41 = sext i32 %t40 to i64
  %t42 = zext i8 0 to i32
  %t43 = zext i8 9 to i32
  %t44 = sub i32 %t43, %t42
  %t45 = add i32 %t44, 1
  %t46 = icmp sgt i32 %t42, %t43
  %t47 = select i1 %t46, i32 0, i32 %t45
  %t48 = sext i32 %t47 to i64
  %t49 = icmp ne i64 %t41, 0
  %t50 = icmp ne i64 %t18, 0
  %t51 = or i1 %t49, %t50
  %t52 = icmp ne i64 %t30, %t48
  %t53 = and i1 %t52, %t51
  br i1 %t53, label %L440, label %L441, !prof !0
L440:
  br label %L442
L442:
  %t54 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t54)  ; length check failed
  unreachable
L441:
  call void @llvm.memmove.p0.p0.i64(ptr %digit_s12334, ptr %a.data, i64 10, i1 false)
  ; [sparrow-io-addresses.adb:239:7]
  ; IF statement
  ; -- evaluate condition
  %t56 = load i8, ptr %value_s12333
  %t57 = add i32 0, 100
  %t59 = zext i8 %t56 to i32
  %t58 = icmp uge i32 %t59, %t57
  %t60 = zext i1 %t58 to i8
  %t61 = icmp ne i8 %t60, 0
  br i1 %t61, label %L444, label %L445  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L444:
  ; [sparrow-io-addresses.adb:240:10]
  ; RETURN from Decimal_Image
  ; apply Digit (symbol)
  %t64 = load i8, ptr %value_s12333
  %t65 = add i32 0, 100
  %t67 = zext i8 %t64 to i32
  %t66 = udiv i32 %t67, %t65
  %t68 = trunc i32 %t66 to i8
  %t69 = zext i8 %t68 to i32
  %index.below.first = icmp slt i32 %t69, 0
  %index.above.last = icmp sgt i32 %t69, 9
  %t72 = or i1 %index.below.first, %index.above.last
  br i1 %t72, label %L446, label %L447, !prof !0
L446:
  br label %L442  ; index check failed
L447:
  %t73 = zext i32 %t69 to i64
  %a.elt.addr = getelementptr inbounds i8, ptr %digit_s12334, i64 %t73  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t78 = zext i8 %a.elt to i32
  %t79 = icmp sge i32 %t78, 0
  %t80 = icmp sle i32 %t78, 255
  %t81 = and i1 %t79, %t80
  br i1 %t81, label %L449, label %L448, !prof !1
L448:
  br label %L442  ; bound check
L449:
  %t82 = getelementptr i8, ptr %t62, i32 0
  store i8 %a.elt, ptr %t82
  ; apply Digit (symbol)
  %t84 = load i8, ptr %value_s12333
  %t85 = add i32 0, 10
  %t87 = zext i8 %t84 to i32
  %t86 = udiv i32 %t87, %t85
  %t88 = trunc i32 %t86 to i8
  %t89 = add i32 0, 10
  %t91 = zext i8 %t88 to i32
  %t90 = urem i32 %t91, %t89
  %t92 = trunc i32 %t90 to i8
  %t93 = zext i8 %t92 to i32
  %index.below.first.94 = icmp slt i32 %t93, 0
  %index.above.last.95 = icmp sgt i32 %t93, 9
  %t96 = or i1 %index.below.first.94, %index.above.last.95
  br i1 %t96, label %L450, label %L451, !prof !0
L450:
  br label %L442  ; index check failed
L451:
  %t97 = zext i32 %t93 to i64
  %a.elt.addr.98 = getelementptr inbounds i8, ptr %digit_s12334, i64 %t97  ; &A (I)
  %a.elt.99 = load i8, ptr %a.elt.addr.98  ; A (I)
  %t102 = zext i8 %a.elt.99 to i32
  %t103 = icmp sge i32 %t102, 0
  %t104 = icmp sle i32 %t102, 255
  %t105 = and i1 %t103, %t104
  br i1 %t105, label %L453, label %L452, !prof !1
L452:
  br label %L442  ; bound check
L453:
  %t106 = getelementptr i8, ptr %t62, i32 1
  store i8 %a.elt.99, ptr %t106
  ; apply Digit (symbol)
  %t108 = load i8, ptr %value_s12333
  %t109 = add i32 0, 10
  %t111 = zext i8 %t108 to i32
  %t110 = urem i32 %t111, %t109
  %t112 = trunc i32 %t110 to i8
  %t113 = zext i8 %t112 to i32
  %index.below.first.114 = icmp slt i32 %t113, 0
  %index.above.last.115 = icmp sgt i32 %t113, 9
  %t116 = or i1 %index.below.first.114, %index.above.last.115
  br i1 %t116, label %L454, label %L455, !prof !0
L454:
  br label %L442  ; index check failed
L455:
  %t117 = zext i32 %t113 to i64
  %a.elt.addr.118 = getelementptr inbounds i8, ptr %digit_s12334, i64 %t117  ; &A (I)
  %a.elt.119 = load i8, ptr %a.elt.addr.118  ; A (I)
  %t122 = zext i8 %a.elt.119 to i32
  %t123 = icmp sge i32 %t122, 0
  %t124 = icmp sle i32 %t122, 255
  %t125 = and i1 %t123, %t124
  br i1 %t125, label %L457, label %L456, !prof !1
L456:
  br label %L442  ; bound check
L457:
  %t126 = getelementptr i8, ptr %t62, i32 2
  store i8 %a.elt.119, ptr %t126
  %a1.first.addr.130 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 1, ptr %a1.first.addr.130
  %a1.last.addr.131 = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 3, ptr %a1.last.addr.131
  %fat.data.132 = insertvalue {ptr, ptr} undef, ptr %t62, 0
  %fat.133 = insertvalue {ptr, ptr} %fat.data.132, ptr %a.bounds.slot, 1
  %a.data.134 = extractvalue {ptr, ptr} %fat.133, 0
  %a.bounds.135 = extractvalue {ptr, ptr} %fat.133, 1
  %a1.first.addr.136 = getelementptr inbounds i32, ptr %a.bounds.135, i32 0
  %a1.first.137 = load i32, ptr %a1.first.addr.136
  %a1.last.addr.138 = getelementptr inbounds i32, ptr %a.bounds.135, i32 1
  %a1.last.139 = load i32, ptr %a1.last.addr.138
  %t140 = sext i32 %a1.first.137 to i64
  %t141 = sext i32 %a1.last.139 to i64
  %t142 = sub i64 %t141, %t140
  %t143 = add i64 %t142, 1
  %t144 = icmp sgt i64 %t140, %t141
  %t145 = select i1 %t144, i64 0, i64 %t143
  %t146 = mul i64 %t145, 1
  %a.block.bytes = add i64 %t146, 8  ; bounds and elements together
  %a.bounds.148 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.149 = getelementptr i8, ptr %a.bounds.148, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.148, ptr %a.bounds.135, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.149, ptr %a.data.134, i64 %t146, i1 false)
  %fat.data.150 = insertvalue {ptr, ptr} undef, ptr %a.data.149, 0
  %fat.151 = insertvalue {ptr, ptr} %fat.data.150, ptr %a.bounds.148, 1
  ret {ptr, ptr} %fat.151

  ; -- ELSIF #1
  ; [sparrow-io-addresses.adb:241:7]
L445:
  %t152 = load i8, ptr %value_s12333
  %t153 = add i32 0, 10
  %t155 = zext i8 %t152 to i32
  %t154 = icmp uge i32 %t155, %t153
  %t156 = zext i1 %t154 to i8
  %t157 = icmp ne i8 %t156, 0
  br i1 %t157, label %L458, label %L459  ; ELSIF cond
L458:
  ; [sparrow-io-addresses.adb:242:10]
  ; RETURN from Decimal_Image
  ; apply Digit (symbol)
  %t160 = load i8, ptr %value_s12333
  %t161 = add i32 0, 10
  %t163 = zext i8 %t160 to i32
  %t162 = udiv i32 %t163, %t161
  %t164 = trunc i32 %t162 to i8
  %t165 = zext i8 %t164 to i32
  %index.below.first.166 = icmp slt i32 %t165, 0
  %index.above.last.167 = icmp sgt i32 %t165, 9
  %t168 = or i1 %index.below.first.166, %index.above.last.167
  br i1 %t168, label %L460, label %L461, !prof !0
L460:
  br label %L442  ; index check failed
L461:
  %t169 = zext i32 %t165 to i64
  %a.elt.addr.170 = getelementptr inbounds i8, ptr %digit_s12334, i64 %t169  ; &A (I)
  %a.elt.171 = load i8, ptr %a.elt.addr.170  ; A (I)
  %t174 = zext i8 %a.elt.171 to i32
  %t175 = icmp sge i32 %t174, 0
  %t176 = icmp sle i32 %t174, 255
  %t177 = and i1 %t175, %t176
  br i1 %t177, label %L463, label %L462, !prof !1
L462:
  br label %L442  ; bound check
L463:
  %t178 = getelementptr i8, ptr %t158, i32 0
  store i8 %a.elt.171, ptr %t178
  ; apply Digit (symbol)
  %t180 = load i8, ptr %value_s12333
  %t181 = add i32 0, 10
  %t183 = zext i8 %t180 to i32
  %t182 = urem i32 %t183, %t181
  %t184 = trunc i32 %t182 to i8
  %t185 = zext i8 %t184 to i32
  %index.below.first.186 = icmp slt i32 %t185, 0
  %index.above.last.187 = icmp sgt i32 %t185, 9
  %t188 = or i1 %index.below.first.186, %index.above.last.187
  br i1 %t188, label %L464, label %L465, !prof !0
L464:
  br label %L442  ; index check failed
L465:
  %t189 = zext i32 %t185 to i64
  %a.elt.addr.190 = getelementptr inbounds i8, ptr %digit_s12334, i64 %t189  ; &A (I)
  %a.elt.191 = load i8, ptr %a.elt.addr.190  ; A (I)
  %t194 = zext i8 %a.elt.191 to i32
  %t195 = icmp sge i32 %t194, 0
  %t196 = icmp sle i32 %t194, 255
  %t197 = and i1 %t195, %t196
  br i1 %t197, label %L467, label %L466, !prof !1
L466:
  br label %L442  ; bound check
L467:
  %t198 = getelementptr i8, ptr %t158, i32 1
  store i8 %a.elt.191, ptr %t198
  %a1.first.addr.202 = getelementptr inbounds i32, ptr %a.bounds.slot.201, i32 0
  store i32 1, ptr %a1.first.addr.202
  %a1.last.addr.203 = getelementptr inbounds i32, ptr %a.bounds.slot.201, i32 1
  store i32 2, ptr %a1.last.addr.203
  %fat.data.204 = insertvalue {ptr, ptr} undef, ptr %t158, 0
  %fat.205 = insertvalue {ptr, ptr} %fat.data.204, ptr %a.bounds.slot.201, 1
  %a.data.206 = extractvalue {ptr, ptr} %fat.205, 0
  %a.bounds.207 = extractvalue {ptr, ptr} %fat.205, 1
  %a1.first.addr.208 = getelementptr inbounds i32, ptr %a.bounds.207, i32 0
  %a1.first.209 = load i32, ptr %a1.first.addr.208
  %a1.last.addr.210 = getelementptr inbounds i32, ptr %a.bounds.207, i32 1
  %a1.last.211 = load i32, ptr %a1.last.addr.210
  %t212 = sext i32 %a1.first.209 to i64
  %t213 = sext i32 %a1.last.211 to i64
  %t214 = sub i64 %t213, %t212
  %t215 = add i64 %t214, 1
  %t216 = icmp sgt i64 %t212, %t213
  %t217 = select i1 %t216, i64 0, i64 %t215
  %t218 = mul i64 %t217, 1
  %a.block.bytes.219 = add i64 %t218, 8  ; bounds and elements together
  %a.bounds.220 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.219)
  %a.data.221 = getelementptr i8, ptr %a.bounds.220, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.220, ptr %a.bounds.207, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.221, ptr %a.data.206, i64 %t218, i1 false)
  %fat.data.222 = insertvalue {ptr, ptr} undef, ptr %a.data.221, 0
  %fat.223 = insertvalue {ptr, ptr} %fat.data.222, ptr %a.bounds.220, 1
  ret {ptr, ptr} %fat.223
L459:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:244:10]
  ; RETURN from Decimal_Image
  ; apply Digit (symbol)
  %t226 = load i8, ptr %value_s12333
  %t227 = zext i8 %t226 to i32
  %index.below.first.228 = icmp slt i32 %t227, 0
  %index.above.last.229 = icmp sgt i32 %t227, 9
  %t230 = or i1 %index.below.first.228, %index.above.last.229
  br i1 %t230, label %L468, label %L469, !prof !0
L468:
  br label %L442  ; index check failed
L469:
  %t231 = zext i32 %t227 to i64
  %a.elt.addr.232 = getelementptr inbounds i8, ptr %digit_s12334, i64 %t231  ; &A (I)
  %a.elt.233 = load i8, ptr %a.elt.addr.232  ; A (I)
  %t236 = zext i8 %a.elt.233 to i32
  %t237 = icmp sge i32 %t236, 0
  %t238 = icmp sle i32 %t236, 255
  %t239 = and i1 %t237, %t238
  br i1 %t239, label %L471, label %L470, !prof !1
L470:
  br label %L442  ; bound check
L471:
  %t240 = getelementptr i8, ptr %t224, i32 0
  store i8 %a.elt.233, ptr %t240
  %a1.first.addr.244 = getelementptr inbounds i32, ptr %a.bounds.slot.243, i32 0
  store i32 1, ptr %a1.first.addr.244
  %a1.last.addr.245 = getelementptr inbounds i32, ptr %a.bounds.slot.243, i32 1
  store i32 1, ptr %a1.last.addr.245
  %fat.data.246 = insertvalue {ptr, ptr} undef, ptr %t224, 0
  %fat.247 = insertvalue {ptr, ptr} %fat.data.246, ptr %a.bounds.slot.243, 1
  %a.data.248 = extractvalue {ptr, ptr} %fat.247, 0
  %a.bounds.249 = extractvalue {ptr, ptr} %fat.247, 1
  %a1.first.addr.250 = getelementptr inbounds i32, ptr %a.bounds.249, i32 0
  %a1.first.251 = load i32, ptr %a1.first.addr.250
  %a1.last.addr.252 = getelementptr inbounds i32, ptr %a.bounds.249, i32 1
  %a1.last.253 = load i32, ptr %a1.last.addr.252
  %t254 = sext i32 %a1.first.251 to i64
  %t255 = sext i32 %a1.last.253 to i64
  %t256 = sub i64 %t255, %t254
  %t257 = add i64 %t256, 1
  %t258 = icmp sgt i64 %t254, %t255
  %t259 = select i1 %t258, i64 0, i64 %t257
  %t260 = mul i64 %t259, 1
  %a.block.bytes.261 = add i64 %t260, 8  ; bounds and elements together
  %a.bounds.262 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.261)
  %a.data.263 = getelementptr i8, ptr %a.bounds.262, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.262, ptr %a.bounds.249, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.263, ptr %a.data.248, i64 %t260, i1 false)
  %fat.data.264 = insertvalue {ptr, ptr} undef, ptr %a.data.263, 0
  %fat.265 = insertvalue {ptr, ptr} %fat.data.264, ptr %a.bounds.262, 1
  ret {ptr, ptr} %fat.265
  ; -- END IF
L443:
  br label %L472
L472:
  %t266 = ptrtoint ptr @__exc.program_error to i64
  call void @__ada_raise(i64 %t266)  ; missing return
  unreachable
}


; ============================================================
; FUNCTION Quad_Image
  ; [sparrow-io-addresses.adb:248:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__quad_image_s3044546510(ptr nonnull readonly nocapture dereferenceable(4) %p0) inlinehint {
entry:
  %raw_s12336 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:250:7]
  ; RETURN from Quad_Image
  ; apply Decimal_Image (function)
  ; apply Raw (symbol)
  %t6 = add i32 0, 1
  %t7 = zext i32 %t6 to i64
  %elt.offset = sub nsw i64 %t7, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %raw_s12336, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  %t11 = call {ptr, ptr} @sparrow__io__addresses__decimal_image_s2986327238(i8 %a.elt)
  %t12 = getelementptr [1 x i8], ptr @.str3, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t12, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd5, 1
  ; apply Decimal_Image (function)
  ; apply Raw (symbol)
  %t16 = add i32 0, 2
  %t17 = zext i32 %t16 to i64
  %elt.offset.18 = sub nsw i64 %t17, 1  ; index - A'FIRST
  %a.elt.addr.19 = getelementptr inbounds i8, ptr %raw_s12336, i64 %elt.offset.18  ; &A (I)
  %a.elt.20 = load i8, ptr %a.elt.addr.19  ; A (I)
  %t21 = call {ptr, ptr} @sparrow__io__addresses__decimal_image_s2986327238(i8 %a.elt.20)
  %t22 = getelementptr [1 x i8], ptr @.str4, i64 0, i64 0
  %fat.data.23 = insertvalue {ptr, ptr} undef, ptr %t22, 0
  %fat.24 = insertvalue {ptr, ptr} %fat.data.23, ptr @.bnd6, 1
  ; apply Decimal_Image (function)
  ; apply Raw (symbol)
  %t26 = add i32 0, 3
  %t27 = zext i32 %t26 to i64
  %elt.offset.28 = sub nsw i64 %t27, 1  ; index - A'FIRST
  %a.elt.addr.29 = getelementptr inbounds i8, ptr %raw_s12336, i64 %elt.offset.28  ; &A (I)
  %a.elt.30 = load i8, ptr %a.elt.addr.29  ; A (I)
  %t31 = call {ptr, ptr} @sparrow__io__addresses__decimal_image_s2986327238(i8 %a.elt.30)
  %t32 = getelementptr [1 x i8], ptr @.str5, i64 0, i64 0
  %fat.data.33 = insertvalue {ptr, ptr} undef, ptr %t32, 0
  %fat.34 = insertvalue {ptr, ptr} %fat.data.33, ptr @.bnd7, 1
  ; apply Decimal_Image (function)
  ; apply Raw (symbol)
  %t36 = add i32 0, 4
  %t37 = zext i32 %t36 to i64
  %elt.offset.38 = sub nsw i64 %t37, 1  ; index - A'FIRST
  %a.elt.addr.39 = getelementptr inbounds i8, ptr %raw_s12336, i64 %elt.offset.38  ; &A (I)
  %a.elt.40 = load i8, ptr %a.elt.addr.39  ; A (I)
  %t41 = call {ptr, ptr} @sparrow__io__addresses__decimal_image_s2986327238(i8 %a.elt.40)
  %a.bounds = extractvalue {ptr, ptr} %t11, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %a.data = extractvalue {ptr, ptr} %t11, 0
  %a.bounds.48 = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.49 = getelementptr inbounds i32, ptr %a.bounds.48, i32 0
  %a1.first.50 = load i32, ptr %a1.first.addr.49
  %a1.last.addr.51 = getelementptr inbounds i32, ptr %a.bounds.48, i32 1
  %a1.last.52 = load i32, ptr %a1.last.addr.51
  %a.data.53 = extractvalue {ptr, ptr} %fat, 0
  %a.bounds.54 = extractvalue {ptr, ptr} %t21, 1
  %a1.first.addr.55 = getelementptr inbounds i32, ptr %a.bounds.54, i32 0
  %a1.first.56 = load i32, ptr %a1.first.addr.55
  %a1.last.addr.57 = getelementptr inbounds i32, ptr %a.bounds.54, i32 1
  %a1.last.58 = load i32, ptr %a1.last.addr.57
  %a.data.59 = extractvalue {ptr, ptr} %t21, 0
  %a.bounds.60 = extractvalue {ptr, ptr} %fat.24, 1
  %a1.first.addr.61 = getelementptr inbounds i32, ptr %a.bounds.60, i32 0
  %a1.first.62 = load i32, ptr %a1.first.addr.61
  %a1.last.addr.63 = getelementptr inbounds i32, ptr %a.bounds.60, i32 1
  %a1.last.64 = load i32, ptr %a1.last.addr.63
  %a.data.65 = extractvalue {ptr, ptr} %fat.24, 0
  %a.bounds.66 = extractvalue {ptr, ptr} %t31, 1
  %a1.first.addr.67 = getelementptr inbounds i32, ptr %a.bounds.66, i32 0
  %a1.first.68 = load i32, ptr %a1.first.addr.67
  %a1.last.addr.69 = getelementptr inbounds i32, ptr %a.bounds.66, i32 1
  %a1.last.70 = load i32, ptr %a1.last.addr.69
  %a.data.71 = extractvalue {ptr, ptr} %t31, 0
  %a.bounds.72 = extractvalue {ptr, ptr} %fat.34, 1
  %a1.first.addr.73 = getelementptr inbounds i32, ptr %a.bounds.72, i32 0
  %a1.first.74 = load i32, ptr %a1.first.addr.73
  %a1.last.addr.75 = getelementptr inbounds i32, ptr %a.bounds.72, i32 1
  %a1.last.76 = load i32, ptr %a1.last.addr.75
  %a.data.77 = extractvalue {ptr, ptr} %fat.34, 0
  %a.bounds.78 = extractvalue {ptr, ptr} %t41, 1
  %a1.first.addr.79 = getelementptr inbounds i32, ptr %a.bounds.78, i32 0
  %a1.first.80 = load i32, ptr %a1.first.addr.79
  %a1.last.addr.81 = getelementptr inbounds i32, ptr %a.bounds.78, i32 1
  %a1.last.82 = load i32, ptr %a1.last.addr.81
  %a.data.83 = extractvalue {ptr, ptr} %t41, 0
  %t84 = sext i32 %a1.first to i64
  %t85 = sext i32 %a1.last to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %t90 = sext i32 %a1.first.50 to i64
  %t91 = sext i32 %a1.last.52 to i64
  %t92 = sub i64 %t91, %t90
  %t93 = add i64 %t92, 1
  %t94 = icmp sgt i64 %t90, %t91
  %t95 = select i1 %t94, i64 0, i64 %t93
  %t96 = add i64 %t89, %t95
  %t97 = sext i32 %a1.first.56 to i64
  %t98 = sext i32 %a1.last.58 to i64
  %t99 = sub i64 %t98, %t97
  %t100 = add i64 %t99, 1
  %t101 = icmp sgt i64 %t97, %t98
  %t102 = select i1 %t101, i64 0, i64 %t100
  %t103 = add i64 %t96, %t102
  %t104 = sext i32 %a1.first.62 to i64
  %t105 = sext i32 %a1.last.64 to i64
  %t106 = sub i64 %t105, %t104
  %t107 = add i64 %t106, 1
  %t108 = icmp sgt i64 %t104, %t105
  %t109 = select i1 %t108, i64 0, i64 %t107
  %t110 = add i64 %t103, %t109
  %t111 = sext i32 %a1.first.68 to i64
  %t112 = sext i32 %a1.last.70 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = add i64 %t110, %t116
  %t118 = sext i32 %a1.first.74 to i64
  %t119 = sext i32 %a1.last.76 to i64
  %t120 = sub i64 %t119, %t118
  %t121 = add i64 %t120, 1
  %t122 = icmp sgt i64 %t118, %t119
  %t123 = select i1 %t122, i64 0, i64 %t121
  %t124 = add i64 %t117, %t123
  %t125 = sext i32 %a1.first.80 to i64
  %t126 = sext i32 %a1.last.82 to i64
  %t127 = sub i64 %t126, %t125
  %t128 = add i64 %t127, 1
  %t129 = icmp sgt i64 %t125, %t126
  %t130 = select i1 %t129, i64 0, i64 %t128
  %t131 = add i64 %t124, %t130
  %t132 = icmp eq i64 %t89, 0
  %t133 = select i1 %t132, i32 %a1.first.50, i32 %a1.first  ; result low (null-left → right's low)
  %t134 = icmp eq i64 %t96, 0
  %t135 = select i1 %t134, i32 %a1.first.56, i32 %t133  ; result low (null-left → right's low)
  %t136 = icmp eq i64 %t103, 0
  %t137 = select i1 %t136, i32 %a1.first.62, i32 %t135  ; result low (null-left → right's low)
  %t138 = icmp eq i64 %t110, 0
  %t139 = select i1 %t138, i32 %a1.first.68, i32 %t137  ; result low (null-left → right's low)
  %t140 = icmp eq i64 %t117, 0
  %t141 = select i1 %t140, i32 %a1.first.74, i32 %t139  ; result low (null-left → right's low)
  %t142 = icmp eq i64 %t124, 0
  %t143 = select i1 %t142, i32 %a1.first.80, i32 %t141  ; result low (null-left → right's low)
  %t144 = sext i32 %t143 to i64
  %t145 = add i64 %t144, %t131
  %t146 = sub i64 %t145, 1  ; low + total_len - 1
  %t147 = sext i32 %a1.last.82 to i64
  %t148 = select i1 %t142, i64 %t147, i64 %t146  ; result high (null-left → right's high)
  %t149 = icmp ne i64 %t131, 0
  %t151 = sext i32 2147483647 to i64
  %t152 = icmp sgt i64 %t148, %t151
  %t153 = and i1 %t152, %t149  ; upper-bound check (non-null result)
  br i1 %t153, label %L475, label %L476, !prof !0
L475:
  br label %L477
L477:
  %t154 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t154)  ; catenation result upper bound exceeds index subtype
  unreachable
L476:
  %a.block.bytes = add i64 %t131, 8  ; bounds and elements together
  %a.bounds.156 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.157 = getelementptr i8, ptr %a.bounds.156, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.157, ptr %a.data, i64 %t89, i1 false)
  %t158 = getelementptr i8, ptr %a.data.157, i64 %t89
  call void @llvm.memcpy.p0.p0.i64(ptr %t158, ptr %a.data.53, i64 %t95, i1 false)
  %t159 = add i64 %t89, %t95  ; past operand 2
  %t160 = getelementptr i8, ptr %a.data.157, i64 %t159
  call void @llvm.memcpy.p0.p0.i64(ptr %t160, ptr %a.data.59, i64 %t102, i1 false)
  %t161 = add i64 %t159, %t102  ; past operand 3
  %t162 = getelementptr i8, ptr %a.data.157, i64 %t161
  call void @llvm.memcpy.p0.p0.i64(ptr %t162, ptr %a.data.65, i64 %t109, i1 false)
  %t163 = add i64 %t161, %t109  ; past operand 4
  %t164 = getelementptr i8, ptr %a.data.157, i64 %t163
  call void @llvm.memcpy.p0.p0.i64(ptr %t164, ptr %a.data.71, i64 %t116, i1 false)
  %t165 = add i64 %t163, %t116  ; past operand 5
  %t166 = getelementptr i8, ptr %a.data.157, i64 %t165
  call void @llvm.memcpy.p0.p0.i64(ptr %t166, ptr %a.data.77, i64 %t123, i1 false)
  %t167 = add i64 %t165, %t123  ; past operand 6
  %t168 = getelementptr i8, ptr %a.data.157, i64 %t167
  call void @llvm.memcpy.p0.p0.i64(ptr %t168, ptr %a.data.83, i64 %t130, i1 false)
  %t169 = trunc i64 %t148 to i32
  %a1.first.addr.170 = getelementptr inbounds i32, ptr %a.bounds.156, i32 0
  store i32 %t143, ptr %a1.first.addr.170
  %a1.last.addr.171 = getelementptr inbounds i32, ptr %a.bounds.156, i32 1
  store i32 %t169, ptr %a1.last.addr.171
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %a.data.157, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr %a.bounds.156, 1
  ret {ptr, ptr} %fat.173
}


; ============================================================
; FUNCTION Six_Image
  ; [sparrow-io-addresses.adb:253:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__six_image_s2849399237(ptr nonnull readonly nocapture dereferenceable(16) %p0) {
entry:
  %__frame_base = alloca i8, i64 56, align 16
  %best_start_s12339 = alloca i32
  %best_length_s12340 = alloca i32
  %current_start_s12341 = alloca i32
  %current_length_s12342 = alloca i32
  %result_s12343 = getelementptr i8, ptr %__frame_base, i64 0  ; Result in the activation record
  %last_s12344 = getelementptr i8, ptr %__frame_base, i64 40  ; Last in the activation record
  %index_s12345 = alloca i32
  %group_s12348 = alloca i32  ; loop parameter
  %ss.mark = alloca { ptr, i64, i64 }
  %ss.mark.81 = alloca { ptr, i64, i64 }
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  ; Frame for nested function access
  %groups_s12338 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:255:7]
  ; VAR Best_Start : i32
  %t5 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t5, ptr %best_start_s12339
  ; [sparrow-io-addresses.adb:256:7]
  ; VAR Best_Length : i32
  %t6 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t6, ptr %best_length_s12340
  ; [sparrow-io-addresses.adb:257:7]
  ; VAR Current_Start : i32
  %t7 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t7, ptr %current_start_s12341
  ; [sparrow-io-addresses.adb:258:7]
  ; VAR Current_Length : i32
  %t8 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t8, ptr %current_length_s12342
  ; [sparrow-io-addresses.adb:259:7]
  ; VAR Result : ptr
  call void @llvm.memset.p0.i64(ptr %result_s12343, i8 32, i64 39, i1 false)  ; aggregate components 0 .. 38
  ; [sparrow-io-addresses.adb:260:7]
  ; VAR Last : i32
  %t10 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t10, ptr %last_s12344
  ; [sparrow-io-addresses.adb:261:7]
  ; VAR Index : i32
  %t11 = add i32 0, 1
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t11, ptr %index_s12345
  store i1 true, ptr @put_s12346.elab  ; Put body elaborated
  ; [sparrow-io-addresses.adb:271:7]
  ; FOR Group IN  ... LOOP
  ; -- storage for loop parameter Group
  ; -- compute range bounds
  ; -- loop.entry: no iteration at all if the range is null
  %Group.range.null = icmp sgt i32 1, 8
  br i1 %Group.range.null, label %L483, label %L480, !prof !5  ; -> loop.exit / loop.init
L480:
  store i32 1, ptr %group_s12348
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L481
L481:
  %t16 = load i32, ptr %group_s12348
  ; [sparrow-io-addresses.adb:272:10]
  ; IF statement
  ; -- evaluate condition
  ; apply Groups (symbol)
  %t18 = load i32, ptr %group_s12348
  %t19 = zext i32 %t18 to i64
  %elt.offset = sub nsw i64 %t19, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i16, ptr %groups_s12338, i64 %elt.offset  ; &A (I)
  %a.elt = load i16, ptr %a.elt.addr  ; A (I)
  %t23 = add i32 0, 0
  %t25 = zext i16 %a.elt to i32
  %t24 = icmp eq i32 %t25, %t23
  %t26 = zext i1 %t24 to i8
  %t27 = icmp ne i8 %t26, 0
  br i1 %t27, label %L485, label %L486  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L485:
  ; [sparrow-io-addresses.adb:273:13]
  ; ASSIGN Current_Length :=
  %t28 = load i32, ptr %current_length_s12342, !range !8
  %t29 = add i32 0, 1
  %t31 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t28, i32 %t29)
  %t32 = extractvalue {i32, i1} %t31, 0
  %t33 = extractvalue {i32, i1} %t31, 1
  br i1 %t33, label %L487, label %L488, !prof !0
L487:
  br label %L489
L489:
  %t34 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t34)  ; arithmetic overflow
  unreachable
L488:
  %t38 = icmp sge i32 %t32, 0
  %t39 = icmp sle i32 %t32, 2147483647
  %t40 = and i1 %t38, %t39
  br i1 %t40, label %L491, label %L490, !prof !1
L490:
  br label %L489  ; bound check
L491:
  store i32 %t32, ptr %current_length_s12342  ; assignment
  ; [sparrow-io-addresses.adb:274:13]
  ; IF statement
  ; -- evaluate condition
  %t41 = load i32, ptr %current_length_s12342, !range !8
  %t42 = load i32, ptr %best_length_s12340, !range !8
  %t43 = icmp sgt i32 %t41, %t42
  %t44 = zext i1 %t43 to i8
  %t45 = icmp ne i8 %t44, 0
  br i1 %t45, label %L493, label %L494  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L493:
  ; [sparrow-io-addresses.adb:275:16]
  ; ASSIGN Best_Start :=
  %t46 = load i32, ptr %current_start_s12341, !range !9
  ; bound check omitted: the operands confine the value to POSITIVE
  store i32 %t46, ptr %best_start_s12339  ; assignment
  ; [sparrow-io-addresses.adb:276:16]
  ; ASSIGN Best_Length :=
  %t48 = load i32, ptr %current_length_s12342, !range !8
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t48, ptr %best_length_s12340  ; assignment
  br label %L492
L494:
  br label %L492
  ; -- END IF
L492:
  br label %L484
L486:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:279:13]
  ; ASSIGN Current_Start :=
  %t50 = load i32, ptr %group_s12348
  %t51 = add i32 0, 1
  %t53 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t50, i32 %t51)
  %t54 = extractvalue {i32, i1} %t53, 0
  %t55 = extractvalue {i32, i1} %t53, 1
  br i1 %t55, label %L495, label %L496, !prof !0
L495:
  br label %L489  ; arithmetic overflow
L496:
  %t59 = icmp sge i32 %t54, 1
  %t60 = icmp sle i32 %t54, 2147483647
  %t61 = and i1 %t59, %t60
  br i1 %t61, label %L498, label %L497, !prof !1
L497:
  br label %L489  ; bound check
L498:
  store i32 %t54, ptr %current_start_s12341  ; assignment
  ; [sparrow-io-addresses.adb:280:13]
  ; ASSIGN Current_Length :=
  %t62 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t62, ptr %current_length_s12342  ; assignment
  br label %L484
  ; -- END IF
L484:
  br label %L482
L482:
  %Group.at.last = icmp eq i32 %t16, 8
  br i1 %Group.at.last, label %L483, label %L499  ; -> loop.exit / loop.inc
L499:
  %t65 = add nsw i32 %t16, 1
  store i32 %t65, ptr %group_s12348
  br label %L481
L483:
  ; [sparrow-io-addresses.adb:283:7]
  ; IF statement
  ; -- evaluate condition
  %t66 = load i32, ptr %best_length_s12340, !range !8
  %t67 = add i32 0, 2
  %t68 = icmp slt i32 %t66, %t67
  %t69 = zext i1 %t68 to i8
  %t70 = icmp ne i8 %t69, 0
  br i1 %t70, label %L501, label %L502  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L501:
  ; [sparrow-io-addresses.adb:284:10]
  ; ASSIGN Best_Length :=
  %t71 = add i32 0, 0
  ; bound check omitted: the operands confine the value to NATURAL
  store i32 %t71, ptr %best_length_s12340  ; assignment
  br label %L500
L502:
  br label %L500
  ; -- END IF
L500:
  ; [sparrow-io-addresses.adb:287:7]
  ; LOOP (anonymous)
  %iteration.mark.73 = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L503
  ; -- loop header (L503)
L503:
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; -- WHILE condition
  %t76 = load i32, ptr %index_s12345, !range !9
  %t77 = add i32 0, 8
  %t78 = icmp sle i32 %t76, %t77
  %t79 = zext i1 %t78 to i8
  %t80 = icmp ne i8 %t79, 0
  br i1 %t80, label %L504, label %L505  ; WHILE cond -> body/exit
  ; -- loop body (L504)
L504:
  %ss.mark.entry.82 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.82, ptr %ss.mark.81
  ; [sparrow-io-addresses.adb:288:10]
  ; IF statement
  ; -- evaluate condition
  %t83 = load i32, ptr %best_length_s12340, !range !8
  %t84 = add i32 0, 0
  %t85 = icmp sgt i32 %t83, %t84
  %t86 = zext i1 %t85 to i8
  %t87 = icmp ne i8 %t86, 0
  br label %Landthen_check509
Landthen_check509:
  br i1 %t87, label %Landthen_right507, label %Landthen_done508
Landthen_right507:
  %t88 = load i32, ptr %index_s12345, !range !9
  %t89 = load i32, ptr %best_start_s12339, !range !9
  %t90 = icmp eq i32 %t88, %t89
  %t91 = zext i1 %t90 to i8
  %t92 = icmp ne i8 %t91, 0
  br label %Landthen_merge510
Landthen_merge510:
  br label %Landthen_done508
Landthen_done508:
  %t93 = phi i1 [ false, %Landthen_check509 ], [ %t92, %Landthen_merge510 ]
  %t94 = zext i1 %t93 to i8
  %t95 = icmp ne i8 %t94, 0
  br i1 %t95, label %L511, label %L512  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L511:
  ; [sparrow-io-addresses.adb:289:13]
  ; CALL Put
  ; apply Put (procedure)
  %t96 = getelementptr [2 x i8], ptr @.str6, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t96, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd8, 1
  call void @put_s12346(ptr %__frame_base, {ptr, ptr} %fat)
  ; [sparrow-io-addresses.adb:290:13]
  ; ASSIGN Index :=
  %t99 = load i32, ptr %index_s12345, !range !9
  %t100 = load i32, ptr %best_length_s12340, !range !8
  %t102 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t99, i32 %t100)
  %t103 = extractvalue {i32, i1} %t102, 0
  %t104 = extractvalue {i32, i1} %t102, 1
  br i1 %t104, label %L513, label %L514, !prof !0
L513:
  br label %L489  ; arithmetic overflow
L514:
  %t108 = icmp sge i32 %t103, 1
  %t109 = icmp sle i32 %t103, 2147483647
  %t110 = and i1 %t108, %t109
  br i1 %t110, label %L516, label %L515, !prof !1
L515:
  br label %L489  ; bound check
L516:
  store i32 %t103, ptr %index_s12345  ; assignment
  br label %L506
L512:
  ; -- ELSE branch
  ; [sparrow-io-addresses.adb:292:13]
  ; IF statement
  ; -- evaluate condition
  %t111 = load i32, ptr %index_s12345, !range !9
  %t112 = add i32 0, 1
  %t113 = icmp sgt i32 %t111, %t112
  %t114 = zext i1 %t113 to i8
  %t115 = icmp ne i8 %t114, 0
  br label %Landthen_check520
Landthen_check520:
  br i1 %t115, label %Landthen_right518, label %Landthen_done519
Landthen_right518:
  %t116 = load i32, ptr %best_length_s12340, !range !8
  %t117 = add i32 0, 0
  %t118 = icmp sgt i32 %t116, %t117
  %t119 = zext i1 %t118 to i8
  %t120 = icmp ne i8 %t119, 0
  br label %Landthen_check523
Landthen_check523:
  br i1 %t120, label %Landthen_right521, label %Landthen_done522
Landthen_right521:
  %t121 = load i32, ptr %index_s12345, !range !9
  %t122 = load i32, ptr %best_start_s12339, !range !9
  %t123 = load i32, ptr %best_length_s12340, !range !8
  %t125 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t122, i32 %t123)
  %t126 = extractvalue {i32, i1} %t125, 0
  %t127 = extractvalue {i32, i1} %t125, 1
  br i1 %t127, label %L524, label %L525, !prof !0
L524:
  br label %L489  ; arithmetic overflow
L525:
  %t128 = icmp eq i32 %t121, %t126
  %t129 = zext i1 %t128 to i8
  %t130 = icmp ne i8 %t129, 0
  br label %Landthen_merge526
Landthen_merge526:
  br label %Landthen_done522
Landthen_done522:
  %t131 = phi i1 [ false, %Landthen_check523 ], [ %t130, %Landthen_merge526 ]
  %t132 = zext i1 %t131 to i8
  %t134 = icmp ne i8 %t132, 0
  %t135 = xor i1 %t134, 1
  %t133 = zext i1 %t135 to i8
  %t136 = icmp ne i8 %t133, 0
  br label %Landthen_merge527
Landthen_merge527:
  br label %Landthen_done519
Landthen_done519:
  %t137 = phi i1 [ false, %Landthen_check520 ], [ %t136, %Landthen_merge527 ]
  %t138 = zext i1 %t137 to i8
  %t139 = icmp ne i8 %t138, 0
  br i1 %t139, label %L528, label %L529  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L528:
  ; [sparrow-io-addresses.adb:293:16]
  ; CALL Put
  ; apply Put (procedure)
  %t140 = getelementptr [1 x i8], ptr @.str7, i64 0, i64 0
  %fat.data.141 = insertvalue {ptr, ptr} undef, ptr %t140, 0
  %fat.142 = insertvalue {ptr, ptr} %fat.data.141, ptr @.bnd9, 1
  call void @put_s12346(ptr %__frame_base, {ptr, ptr} %fat.142)
  br label %L517
L529:
  br label %L517
  ; -- END IF
L517:
  ; [sparrow-io-addresses.adb:295:13]
  ; CALL Put
  ; apply Put (procedure)
  ; apply Group_Image (function)
  ; apply Groups (symbol)
  %t144 = load i32, ptr %index_s12345, !range !9
  %index.below.first = icmp slt i32 %t144, 1
  %index.above.last = icmp sgt i32 %t144, 8
  %t147 = or i1 %index.below.first, %index.above.last
  br i1 %t147, label %L530, label %L531, !prof !0
L530:
  br label %L489  ; index check failed
L531:
  %t148 = zext i32 %t144 to i64
  %elt.offset.149 = sub nsw i64 %t148, 1  ; index - A'FIRST
  %a.elt.addr.150 = getelementptr inbounds i16, ptr %groups_s12338, i64 %elt.offset.149  ; &A (I)
  %a.elt.151 = load i16, ptr %a.elt.addr.150  ; A (I)
  %t152 = call {ptr, ptr} @sparrow__io__addresses__group_image_s4220142115(i16 %a.elt.151)
  call void @put_s12346(ptr %__frame_base, {ptr, ptr} %t152)
  ; [sparrow-io-addresses.adb:296:13]
  ; ASSIGN Index :=
  %t153 = load i32, ptr %index_s12345, !range !9
  %t154 = add i32 0, 1
  %t156 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t153, i32 %t154)
  %t157 = extractvalue {i32, i1} %t156, 0
  %t158 = extractvalue {i32, i1} %t156, 1
  br i1 %t158, label %L532, label %L533, !prof !0
L532:
  br label %L489  ; arithmetic overflow
L533:
  %t162 = icmp sge i32 %t157, 1
  %t163 = icmp sle i32 %t157, 2147483647
  %t164 = and i1 %t162, %t163
  br i1 %t164, label %L535, label %L534, !prof !1
L534:
  br label %L489  ; bound check
L535:
  store i32 %t157, ptr %index_s12345  ; assignment
  br label %L506
  ; -- END IF
L506:
  %ss.mark.held = load { ptr, i64, i64 }, ptr %ss.mark.81
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held)  ; secondary stack master left
  %ss.mark.held.166 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.166)  ; secondary stack reclaimed
  ; -- back to loop header
  br label %L503
  ; -- END LOOP (L505)
L505:
  %ss.mark.held.167 = load { ptr, i64, i64 }, ptr %ss.mark
  call void @__ada_sec_stack_release({ ptr, i64, i64 } %ss.mark.held.167)  ; secondary stack master left
  ; [sparrow-io-addresses.adb:299:7]
  ; RETURN from Six_Image
  ; apply Result (symbol)
  %t169 = add i32 0, 1
  %t170 = load i32, ptr %last_s12344
  %t173 = icmp slt i32 %t169, 1
  %t174 = icmp sgt i32 %t169, 39
  %t175 = or i1 %t173, %t174
  %t176 = icmp slt i32 %t170, 1
  %t177 = or i1 %t175, %t176
  %t178 = icmp sgt i32 %t170, 39
  %t179 = or i1 %t177, %t178
  %t180 = icmp sle i32 %t169, %t170
  %t181 = and i1 %t179, %t180
  br i1 %t181, label %L536, label %L537, !prof !0
L536:
  br label %L489  ; slice bound outside array
L537:
  %t182 = sub i32 %t169, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %result_s12343, i32 %t182  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t169, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t170, ptr %a1.last.addr
  %fat.data.187 = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat.188 = insertvalue {ptr, ptr} %fat.data.187, ptr %a.bounds.slot, 1
  %a.data = extractvalue {ptr, ptr} %fat.188, 0
  %a.bounds = extractvalue {ptr, ptr} %fat.188, 1
  %a1.first.addr.191 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.191
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.193
  %t195 = sext i32 %a1.first to i64
  %t196 = sext i32 %a1.last to i64
  %t197 = sub i64 %t196, %t195
  %t198 = add i64 %t197, 1
  %t199 = icmp sgt i64 %t195, %t196
  %t200 = select i1 %t199, i64 0, i64 %t198
  %t201 = mul i64 %t200, 1
  %a.block.bytes = add i64 %t201, 8  ; bounds and elements together
  %a.bounds.203 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.204 = getelementptr i8, ptr %a.bounds.203, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.203, ptr %a.bounds, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.204, ptr %a.data, i64 %t201, i1 false)
  %fat.data.205 = insertvalue {ptr, ptr} undef, ptr %a.data.204, 0
  %fat.206 = insertvalue {ptr, ptr} %fat.data.205, ptr %a.bounds.203, 1
  ret {ptr, ptr} %fat.206
}


; ============================================================
; PROCEDURE Put (nested)
  ; [sparrow-io-addresses.adb:263:7]
; ============================================================
define internal void @put_s12346(ptr %__parent_frame, {ptr, ptr} %p0) {
entry:
  %part_s12347 = alloca {ptr, ptr}
  %__frame.result_s12343 = getelementptr i8, ptr %__parent_frame, i64 0
  %__frame.last_s12344 = getelementptr i8, ptr %__parent_frame, i64 40
  store {ptr, ptr} %p0, ptr %part_s12347
  ; [sparrow-io-addresses.adb:265:10]
  ; ASSIGN indexed/slice :=
  %t6 = load i32, ptr %__frame.last_s12344
  %t7 = add i32 0, 1
  %t9 = call {i32, i1} @llvm.sadd.with.overflow.i32(i32 %t6, i32 %t7)
  %t10 = extractvalue {i32, i1} %t9, 0
  %t11 = extractvalue {i32, i1} %t9, 1
  br i1 %t11, label %L540, label %L541, !prof !0
L540:
  br label %L542
L542:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; arithmetic overflow
  unreachable
L541:
  %t13 = load i32, ptr %__frame.last_s12344
  %t15 = load {ptr, ptr}, ptr %part_s12347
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
  %t28 = sext i32 %t13 to i64
  %t29 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t28, i64 %t26)
  %t30 = extractvalue {i64, i1} %t29, 0
  %t31 = extractvalue {i64, i1} %t29, 1
  br i1 %t31, label %L543, label %L544, !prof !0
L543:
  br label %L542  ; arithmetic overflow
L544:
  %t32 = sext i32 %t10 to i64
  %t35 = icmp slt i64 %t32, 1
  %t36 = icmp sgt i64 %t32, 39
  %t37 = or i1 %t35, %t36
  %t38 = icmp slt i64 %t30, 1
  %t39 = or i1 %t37, %t38
  %t40 = icmp sgt i64 %t30, 39
  %t41 = or i1 %t39, %t40
  %t42 = icmp sle i64 %t32, %t30
  %t43 = and i1 %t41, %t42
  br i1 %t43, label %L545, label %L546, !prof !0
L545:
  br label %L542  ; slice bound outside array
L546:
  %t44 = sub i64 %t32, 1  ; slice start - array low
  %t45 = sext i64 %t32 to i128
  %t46 = sext i64 %t30 to i128
  %t47 = sub i128 %t46, %t45
  %t48 = add i128 %t47, 1
  %t49 = icmp sgt i128 %t45, %t46
  %t50 = select i1 %t49, i128 0, i128 %t48
  %t51 = trunc i128 %t50 to i64
  %t52 = load {ptr, ptr}, ptr %part_s12347
  %a.data = extractvalue {ptr, ptr} %t52, 0
  %a.bounds.56 = extractvalue {ptr, ptr} %t52, 1
  %a1.first.addr.57 = getelementptr inbounds i32, ptr %a.bounds.56, i32 0
  %a1.first.58 = load i32, ptr %a1.first.addr.57
  %a1.last.addr.59 = getelementptr inbounds i32, ptr %a.bounds.56, i32 1
  %a1.last.60 = load i32, ptr %a1.last.addr.59
  %t61 = sext i32 %a1.first.58 to i64
  %t62 = sext i32 %a1.last.60 to i64
  %t63 = sub i64 %t62, %t61
  %t64 = add i64 %t63, 1
  %t65 = icmp sgt i64 %t61, %t62
  %t66 = select i1 %t65, i64 0, i64 %t64
  %t67 = icmp ne i64 %t66, %t51
  br i1 %t67, label %L547, label %L548, !prof !0
L547:
  br label %L542  ; length check failed
L548:
  %a.elt.addr = getelementptr inbounds [1 x i8], ptr %__frame.result_s12343, i64 %t44  ; &A (component)
  %a.elt.addr.69 = getelementptr inbounds [1 x i8], ptr %a.data, i64 0  ; &A (component)
  call void @llvm.memmove.p0.p0.i64(ptr %a.elt.addr, ptr %a.elt.addr.69, i64 %t51, i1 false)
  ; [sparrow-io-addresses.adb:266:10]
  ; ASSIGN Last :=
  %t70 = load i32, ptr %__frame.last_s12344
  %t72 = load {ptr, ptr}, ptr %part_s12347
  %a.bounds.73 = extractvalue {ptr, ptr} %t72, 1
  %a1.first.addr.74 = getelementptr inbounds i32, ptr %a.bounds.73, i32 0
  %a1.first.75 = load i32, ptr %a1.first.addr.74
  %a1.last.addr.76 = getelementptr inbounds i32, ptr %a.bounds.73, i32 1
  %a1.last.77 = load i32, ptr %a1.last.addr.76
  %t78 = sext i32 %a1.first.75 to i64
  %t79 = sext i32 %a1.last.77 to i64
  %t80 = sub i64 %t79, %t78
  %t81 = add i64 %t80, 1
  %t82 = icmp sgt i64 %t78, %t79
  %t83 = select i1 %t82, i64 0, i64 %t81
  %t85 = sext i32 %t70 to i64
  %t86 = call {i64, i1} @llvm.sadd.with.overflow.i64(i64 %t85, i64 %t83)
  %t87 = extractvalue {i64, i1} %t86, 0
  %t88 = extractvalue {i64, i1} %t86, 1
  br i1 %t88, label %L549, label %L550, !prof !0
L549:
  br label %L542  ; arithmetic overflow
L550:
  %t92 = sext i32 0 to i64
  %t93 = sext i32 2147483647 to i64
  %t94 = icmp sge i64 %t87, %t92
  %t95 = icmp sle i64 %t87, %t93
  %t96 = and i1 %t94, %t95
  br i1 %t96, label %L552, label %L551, !prof !1
L551:
  br label %L542  ; bound check
L552:
  %t97 = trunc i64 %t87 to i32
  store i32 %t97, ptr %__frame.last_s12344  ; assignment
  ret void
}


; ============================================================
; FUNCTION Image
  ; [sparrow-io-addresses.adb:302:4]
; ============================================================
define {ptr, ptr} @sparrow__io__addresses__image_s2949381340(ptr nonnull readonly nocapture dereferenceable(17) %p0) {
entry:
  %ss.mark = alloca { ptr, i64, i64 }
  %text_s12350 = alloca {ptr, ptr}
  %a.bounds.slot = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12351 = alloca {ptr, ptr}
  %a.bounds.slot.142 = alloca [2 x i32]  ; bounds for 1 dims
  %ss.mark.169 = alloca { ptr, i64, i64 }
  %text_s12352 = alloca {ptr, ptr}
  %a.bounds.slot.191 = alloca [2 x i32]  ; bounds for 1 dims
  %result_s12353 = alloca {ptr, ptr}
  %a.bounds.slot.352 = alloca [2 x i32]  ; bounds for 1 dims
  %group_s12361 = alloca i32  ; index parameter
  %t400 = alloca i32  ; track named min-low
  %t402 = alloca i32  ; track named max-high
  %t410 = alloca i32
  %address_s12349 = getelementptr i8, ptr %p0, i64 0  ; by-ref param
  ; [sparrow-io-addresses.adb:304:7]
  ; IF statement
  ; -- evaluate condition
  %t6 = getelementptr i8, ptr %address_s12349, i64 0  ; field
  %t7 = load i8, ptr %t6  ; .Family
  %t9 = icmp eq i8 %t7, 0
  %t10 = zext i1 %t9 to i8
  %t11 = icmp ne i8 %t10, 0
  br i1 %t11, label %L556, label %L557  ; IF cond -> THEN / ELSE

  ; -- THEN branch
L556:
  ; [sparrow-io-addresses.adb:305:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry, ptr %ss.mark
  ; [sparrow-io-addresses.adb:306:13]
  ; CONST Text : {ptr, ptr}
  ; apply Quad_Image (function)
  %t15 = getelementptr i8, ptr %address_s12349, i64 1  ; field
  %t16 = add i32 0, 1
  %t17 = add i32 0, 4
  %t20 = icmp slt i32 %t16, 1
  %t21 = icmp sgt i32 %t16, 16
  %t22 = or i1 %t20, %t21
  %t23 = icmp slt i32 %t17, 1
  %t24 = or i1 %t22, %t23
  %t25 = icmp sgt i32 %t17, 16
  %t26 = or i1 %t24, %t25
  %t27 = icmp sle i32 %t16, %t17
  %t28 = and i1 %t26, %t27
  br i1 %t28, label %L558, label %L559, !prof !0
L558:
  br label %L560
L560:
  %t29 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t29)  ; slice bound outside array
  unreachable
L559:
  %t30 = sub i32 %t16, 1
  %slice.data = getelementptr inbounds [1 x i8], ptr %t15, i32 %t30  ; &A (slice'FIRST)
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 0
  store i32 %t16, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds.slot, i32 1
  store i32 %t17, ptr %a1.last.addr
  %fat.data = insertvalue {ptr, ptr} undef, ptr %slice.data, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr %a.bounds.slot, 1
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr.40 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr.40
  %a1.last.addr.42 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr.42
  %t44 = sext i32 %a1.first to i64
  %t45 = sext i32 %a1.last to i64
  %t46 = sub i64 %t45, %t44
  %t47 = add i64 %t46, 1
  %t48 = icmp sgt i64 %t44, %t45
  %t49 = select i1 %t48, i64 0, i64 %t47
  %t50 = sext i32 1 to i64
  %t51 = sext i32 4 to i64
  %t52 = sub i64 %t51, %t50
  %t53 = add i64 %t52, 1
  %t54 = icmp sgt i64 %t50, %t51
  %t55 = select i1 %t54, i64 0, i64 %t53
  %t56 = icmp ne i64 %t49, %t55
  br i1 %t56, label %L562, label %L561, !prof !0
L562:
  br label %L560  ; actual array length vs constrained formal
L561:
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t58 = call {ptr, ptr} @sparrow__io__addresses__quad_image_s3044546510(ptr %a.data)
  store {ptr, ptr} %t58, ptr %text_s12350  ; the object IS the result
  ; [sparrow-io-addresses.adb:308:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:308:20]
  ; CONST Result : {ptr, ptr}
  %t60 = load {ptr, ptr}, ptr %text_s12350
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
  %t73 = trunc i64 %t71 to i32
  %t76 = icmp slt i32 1, 1
  %t77 = icmp sgt i32 %t73, 2147483647
  %t78 = or i1 %t76, %t77
  %t79 = icmp sle i32 1, %t73
  %t80 = and i1 %t78, %t79
  br i1 %t80, label %L563, label %L564, !prof !0
L563:
  br label %L560  ; index range not compatible with index subtype
L564:
  %t81 = load {ptr, ptr}, ptr %text_s12350
  %t83 = trunc i64 %t71 to i32
  %t84 = sext i32 1 to i64
  %t85 = sext i32 %t83 to i64
  %t86 = sub i64 %t85, %t84
  %t87 = add i64 %t86, 1
  %t88 = icmp sgt i64 %t84, %t85
  %t89 = select i1 %t88, i64 0, i64 %t87
  %a.bounds.90 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.91 = getelementptr inbounds i32, ptr %a.bounds.90, i32 0
  %a1.first.92 = load i32, ptr %a1.first.addr.91
  %a1.last.addr.93 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.94 = load i32, ptr %a1.last.addr.93
  %t95 = sext i32 %a1.first.92 to i64
  %t96 = sext i32 %a1.last.94 to i64
  %t97 = sub i64 %t96, %t95
  %t98 = add i64 %t97, 1
  %t99 = icmp sgt i64 %t95, %t96
  %t100 = select i1 %t99, i64 0, i64 %t98
  %a1.first.addr.101 = getelementptr inbounds i32, ptr %a.bounds.90, i32 0
  %a1.first.102 = load i32, ptr %a1.first.addr.101
  %a1.last.addr.103 = getelementptr inbounds i32, ptr %a.bounds.90, i32 1
  %a1.last.104 = load i32, ptr %a1.last.addr.103
  %t105 = sext i32 %a1.first.102 to i64
  %t106 = sext i32 %a1.last.104 to i64
  %t107 = sub i64 %t106, %t105
  %t108 = add i64 %t107, 1
  %t109 = icmp sgt i64 %t105, %t106
  %t110 = select i1 %t109, i64 0, i64 %t108
  %t111 = sext i32 1 to i64
  %t112 = sext i32 %t83 to i64
  %t113 = sub i64 %t112, %t111
  %t114 = add i64 %t113, 1
  %t115 = icmp sgt i64 %t111, %t112
  %t116 = select i1 %t115, i64 0, i64 %t114
  %t117 = icmp ne i64 %t110, 0
  %t118 = icmp ne i64 %t89, 0
  %t119 = or i1 %t117, %t118
  %t120 = icmp ne i64 %t100, %t116
  %t121 = and i1 %t120, %t119
  br i1 %t121, label %L565, label %L566, !prof !0
L565:
  br label %L560  ; length check failed
L566:
  %a.data.122 = extractvalue {ptr, ptr} %t81, 0
  %a.bounds.123 = extractvalue {ptr, ptr} %t81, 1
  %a1.first.addr.124 = getelementptr inbounds i32, ptr %a.bounds.123, i32 0
  %a1.first.125 = load i32, ptr %a1.first.addr.124
  %a1.last.addr.126 = getelementptr inbounds i32, ptr %a.bounds.123, i32 1
  %a1.last.127 = load i32, ptr %a1.last.addr.126
  %t128 = sext i32 %a1.first.125 to i64
  %t129 = sext i32 %a1.last.127 to i64
  %t130 = sub i64 %t129, %t128
  %t131 = add i64 %t130, 1
  %t132 = icmp sgt i64 %t128, %t129
  %t133 = select i1 %t132, i64 0, i64 %t131
  %stack.now.134 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.135 = ptrtoint ptr %stack.now.134 to i64
  %frame.reaches = sub i64 %stack.now.addr.135, %t133  ; where this frame reaches
  %stack.floor.137 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.138 = icmp ugt i64 %frame.reaches, %stack.floor.137
  br i1 %stack.fits.138, label %L568, label %L567, !prof !1  ; stack extent probe
L567:
  call void @__ada_stack_check(i64 %t133)  ; storage exhaustion check
  br label %L568
L568:
  %t139 = alloca i8, i64 %t133, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t139)
  call void @llvm.memcpy.p0.p0.i64(ptr %t139, ptr %a.data.122, i64 %t133, i1 false)
  %t141 = trunc i64 %t71 to i32
  %a1.first.addr.143 = getelementptr inbounds i32, ptr %a.bounds.slot.142, i32 0
  store i32 1, ptr %a1.first.addr.143
  %a1.last.addr.144 = getelementptr inbounds i32, ptr %a.bounds.slot.142, i32 1
  store i32 %t141, ptr %a1.last.addr.144
  %fat.data.145 = insertvalue {ptr, ptr} undef, ptr %t139, 0
  %fat.146 = insertvalue {ptr, ptr} %fat.data.145, ptr %a.bounds.slot.142, 1
  store {ptr, ptr} %fat.146, ptr %result_s12351
  ; [sparrow-io-addresses.adb:308:13]
  ; RETURN from Image
  %t147 = load {ptr, ptr}, ptr %result_s12351
  %a.data.148 = extractvalue {ptr, ptr} %t147, 0
  %a.bounds.149 = extractvalue {ptr, ptr} %t147, 1
  %a1.first.addr.150 = getelementptr inbounds i32, ptr %a.bounds.149, i32 0
  %a1.first.151 = load i32, ptr %a1.first.addr.150
  %a1.last.addr.152 = getelementptr inbounds i32, ptr %a.bounds.149, i32 1
  %a1.last.153 = load i32, ptr %a1.last.addr.152
  %t154 = sext i32 %a1.first.151 to i64
  %t155 = sext i32 %a1.last.153 to i64
  %t156 = sub i64 %t155, %t154
  %t157 = add i64 %t156, 1
  %t158 = icmp sgt i64 %t154, %t155
  %t159 = select i1 %t158, i64 0, i64 %t157
  %t160 = mul i64 %t159, 1
  %a.block.bytes = add i64 %t160, 8  ; bounds and elements together
  %a.bounds.162 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes)
  %a.data.163 = getelementptr i8, ptr %a.bounds.162, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.162, ptr %a.bounds.149, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.163, ptr %a.data.148, i64 %t160, i1 false)
  %fat.data.164 = insertvalue {ptr, ptr} undef, ptr %a.data.163, 0
  %fat.165 = insertvalue {ptr, ptr} %fat.data.164, ptr %a.bounds.162, 1
  ret {ptr, ptr} %fat.165

  ; -- ELSIF #1
  ; [sparrow-io-addresses.adb:310:7]
L557:
  ; apply Is_Mapped (function)
  %t167 = call i8 @sparrow__io__addresses__is_mapped_s3357759813(ptr %address_s12349)
  %t168 = icmp ne i8 %t167, 0
  br i1 %t168, label %L569, label %L570  ; ELSIF cond
L569:
  ; [sparrow-io-addresses.adb:311:10]
  ; BLOCK (anonymous)
  ; -- block declarations
  %ss.mark.entry.170 = call { ptr, i64, i64 } @__ada_sec_stack_mark()  ; secondary stack master entered
  store { ptr, i64, i64 } %ss.mark.entry.170, ptr %ss.mark.169
  ; [sparrow-io-addresses.adb:312:13]
  ; CONST Text : {ptr, ptr}
  %t171 = getelementptr [7 x i8], ptr @.str8, i64 0, i64 0
  %fat.data.172 = insertvalue {ptr, ptr} undef, ptr %t171, 0
  %fat.173 = insertvalue {ptr, ptr} %fat.data.172, ptr @.bnd10, 1
  ; apply Quad_Image (function)
  %t175 = getelementptr i8, ptr %address_s12349, i64 1  ; field
  %t176 = add i32 0, 13
  %t177 = add i32 0, 16
  %t180 = icmp slt i32 %t176, 1
  %t181 = icmp sgt i32 %t176, 16
  %t182 = or i1 %t180, %t181
  %t183 = icmp slt i32 %t177, 1
  %t184 = or i1 %t182, %t183
  %t185 = icmp sgt i32 %t177, 16
  %t186 = or i1 %t184, %t185
  %t187 = icmp sle i32 %t176, %t177
  %t188 = and i1 %t186, %t187
  br i1 %t188, label %L571, label %L572, !prof !0
L571:
  br label %L560  ; slice bound outside array
L572:
  %t189 = sub i32 %t176, 1
  %slice.data.190 = getelementptr inbounds [1 x i8], ptr %t175, i32 %t189  ; &A (slice'FIRST)
  %a1.first.addr.192 = getelementptr inbounds i32, ptr %a.bounds.slot.191, i32 0
  store i32 %t176, ptr %a1.first.addr.192
  %a1.last.addr.193 = getelementptr inbounds i32, ptr %a.bounds.slot.191, i32 1
  store i32 %t177, ptr %a1.last.addr.193
  %fat.data.194 = insertvalue {ptr, ptr} undef, ptr %slice.data.190, 0
  %fat.195 = insertvalue {ptr, ptr} %fat.data.194, ptr %a.bounds.slot.191, 1
  br label %L560  ; actual array bounds vs constrained formal
L573:
  %a.bounds.198 = extractvalue {ptr, ptr} %fat.195, 1
  %a1.first.addr.199 = getelementptr inbounds i32, ptr %a.bounds.198, i32 0
  %a1.first.200 = load i32, ptr %a1.first.addr.199
  %a1.last.addr.201 = getelementptr inbounds i32, ptr %a.bounds.198, i32 1
  %a1.last.202 = load i32, ptr %a1.last.addr.201
  %t203 = sext i32 %a1.first.200 to i64
  %t204 = sext i32 %a1.last.202 to i64
  %t205 = sub i64 %t204, %t203
  %t206 = add i64 %t205, 1
  %t207 = icmp sgt i64 %t203, %t204
  %t208 = select i1 %t207, i64 0, i64 %t206
  %t209 = sext i32 1 to i64
  %t210 = sext i32 4 to i64
  %t211 = sub i64 %t210, %t209
  %t212 = add i64 %t211, 1
  %t213 = icmp sgt i64 %t209, %t210
  %t214 = select i1 %t213, i64 0, i64 %t212
  %t215 = icmp ne i64 %t208, %t214
  br i1 %t215, label %L575, label %L574, !prof !0
L575:
  br label %L560  ; actual array length vs constrained formal
L574:
  %a.data.216 = extractvalue {ptr, ptr} %fat.195, 0
  %t217 = call {ptr, ptr} @sparrow__io__addresses__quad_image_s3044546510(ptr %a.data.216)
  %a.bounds.218 = extractvalue {ptr, ptr} %fat.173, 1
  %a1.first.addr.219 = getelementptr inbounds i32, ptr %a.bounds.218, i32 0
  %a1.first.220 = load i32, ptr %a1.first.addr.219
  %a1.last.addr.221 = getelementptr inbounds i32, ptr %a.bounds.218, i32 1
  %a1.last.222 = load i32, ptr %a1.last.addr.221
  %a.data.223 = extractvalue {ptr, ptr} %fat.173, 0
  %a.bounds.224 = extractvalue {ptr, ptr} %t217, 1
  %a1.first.addr.225 = getelementptr inbounds i32, ptr %a.bounds.224, i32 0
  %a1.first.226 = load i32, ptr %a1.first.addr.225
  %a1.last.addr.227 = getelementptr inbounds i32, ptr %a.bounds.224, i32 1
  %a1.last.228 = load i32, ptr %a1.last.addr.227
  %a.data.229 = extractvalue {ptr, ptr} %t217, 0
  %t230 = sext i32 %a1.first.220 to i64
  %t231 = sext i32 %a1.last.222 to i64
  %t232 = sub i64 %t231, %t230
  %t233 = add i64 %t232, 1
  %t234 = icmp sgt i64 %t230, %t231
  %t235 = select i1 %t234, i64 0, i64 %t233
  %t236 = sext i32 %a1.first.226 to i64
  %t237 = sext i32 %a1.last.228 to i64
  %t238 = sub i64 %t237, %t236
  %t239 = add i64 %t238, 1
  %t240 = icmp sgt i64 %t236, %t237
  %t241 = select i1 %t240, i64 0, i64 %t239
  %t242 = add i64 %t235, %t241
  %t243 = icmp eq i64 %t235, 0
  %t244 = select i1 %t243, i32 %a1.first.226, i32 %a1.first.220  ; result low (null-left → right's low)
  %t245 = sext i32 %t244 to i64
  %t246 = add i64 %t245, %t242
  %t247 = sub i64 %t246, 1  ; low + total_len - 1
  %t248 = sext i32 %a1.last.228 to i64
  %t249 = select i1 %t243, i64 %t248, i64 %t247  ; result high (null-left → right's high)
  %t250 = icmp ne i64 %t242, 0
  %t252 = sext i32 2147483647 to i64
  %t253 = icmp sgt i64 %t249, %t252
  %t254 = and i1 %t253, %t250  ; upper-bound check (non-null result)
  br i1 %t254, label %L576, label %L577, !prof !0
L576:
  br label %L560  ; catenation result upper bound exceeds index subtype
L577:
  %a.block.bytes.255 = add i64 %t242, 8  ; bounds and elements together
  %stack.now.256 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.257 = ptrtoint ptr %stack.now.256 to i64
  %frame.reaches.258 = sub i64 %stack.now.addr.257, %a.block.bytes.255  ; where this frame reaches
  %stack.floor.259 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.260 = icmp ugt i64 %frame.reaches.258, %stack.floor.259
  br i1 %stack.fits.260, label %L579, label %L578, !prof !1  ; stack extent probe
L578:
  call void @__ada_stack_check(i64 %a.block.bytes.255)  ; storage exhaustion check
  br label %L579
L579:
  %t261 = alloca i8, i64 %a.block.bytes.255, align 16  ; bounds and elements, in the frame
  call void asm sideeffect "", "r"(ptr %t261)
  %a.data.262 = getelementptr i8, ptr %t261, i64 8
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.262, ptr %a.data.223, i64 %t235, i1 false)
  %t263 = getelementptr i8, ptr %a.data.262, i64 %t235
  call void @llvm.memcpy.p0.p0.i64(ptr %t263, ptr %a.data.229, i64 %t241, i1 false)
  %t264 = trunc i64 %t249 to i32
  %a1.first.addr.265 = getelementptr inbounds i32, ptr %t261, i32 0
  store i32 %t244, ptr %a1.first.addr.265
  %a1.last.addr.266 = getelementptr inbounds i32, ptr %t261, i32 1
  store i32 %t264, ptr %a1.last.addr.266
  %fat.data.267 = insertvalue {ptr, ptr} undef, ptr %a.data.262, 0
  %fat.268 = insertvalue {ptr, ptr} %fat.data.267, ptr %t261, 1
  store {ptr, ptr} %fat.268, ptr %text_s12352  ; the object IS the result
  ; [sparrow-io-addresses.adb:314:13]
  ; BLOCK (anonymous)
  ; -- block declarations
  ; [sparrow-io-addresses.adb:314:20]
  ; CONST Result : {ptr, ptr}
  %t270 = load {ptr, ptr}, ptr %text_s12352
  %a.bounds.271 = extractvalue {ptr, ptr} %t270, 1
  %a1.first.addr.272 = getelementptr inbounds i32, ptr %a.bounds.271, i32 0
  %a1.first.273 = load i32, ptr %a1.first.addr.272
  %a1.last.addr.274 = getelementptr inbounds i32, ptr %a.bounds.271, i32 1
  %a1.last.275 = load i32, ptr %a1.last.addr.274
  %t276 = sext i32 %a1.first.273 to i64
  %t277 = sext i32 %a1.last.275 to i64
  %t278 = sub i64 %t277, %t276
  %t279 = add i64 %t278, 1
  %t280 = icmp sgt i64 %t276, %t277
  %t281 = select i1 %t280, i64 0, i64 %t279
  %t283 = trunc i64 %t281 to i32
  %t286 = icmp slt i32 1, 1
  %t287 = icmp sgt i32 %t283, 2147483647
  %t288 = or i1 %t286, %t287
  %t289 = icmp sle i32 1, %t283
  %t290 = and i1 %t288, %t289
  br i1 %t290, label %L580, label %L581, !prof !0
L580:
  br label %L560  ; index range not compatible with index subtype
L581:
  %t291 = load {ptr, ptr}, ptr %text_s12352
  %t293 = trunc i64 %t281 to i32
  %t294 = sext i32 1 to i64
  %t295 = sext i32 %t293 to i64
  %t296 = sub i64 %t295, %t294
  %t297 = add i64 %t296, 1
  %t298 = icmp sgt i64 %t294, %t295
  %t299 = select i1 %t298, i64 0, i64 %t297
  %a.bounds.300 = extractvalue {ptr, ptr} %t291, 1
  %a1.first.addr.301 = getelementptr inbounds i32, ptr %a.bounds.300, i32 0
  %a1.first.302 = load i32, ptr %a1.first.addr.301
  %a1.last.addr.303 = getelementptr inbounds i32, ptr %a.bounds.300, i32 1
  %a1.last.304 = load i32, ptr %a1.last.addr.303
  %t305 = sext i32 %a1.first.302 to i64
  %t306 = sext i32 %a1.last.304 to i64
  %t307 = sub i64 %t306, %t305
  %t308 = add i64 %t307, 1
  %t309 = icmp sgt i64 %t305, %t306
  %t310 = select i1 %t309, i64 0, i64 %t308
  %a1.first.addr.311 = getelementptr inbounds i32, ptr %a.bounds.300, i32 0
  %a1.first.312 = load i32, ptr %a1.first.addr.311
  %a1.last.addr.313 = getelementptr inbounds i32, ptr %a.bounds.300, i32 1
  %a1.last.314 = load i32, ptr %a1.last.addr.313
  %t315 = sext i32 %a1.first.312 to i64
  %t316 = sext i32 %a1.last.314 to i64
  %t317 = sub i64 %t316, %t315
  %t318 = add i64 %t317, 1
  %t319 = icmp sgt i64 %t315, %t316
  %t320 = select i1 %t319, i64 0, i64 %t318
  %t321 = sext i32 1 to i64
  %t322 = sext i32 %t293 to i64
  %t323 = sub i64 %t322, %t321
  %t324 = add i64 %t323, 1
  %t325 = icmp sgt i64 %t321, %t322
  %t326 = select i1 %t325, i64 0, i64 %t324
  %t327 = icmp ne i64 %t320, 0
  %t328 = icmp ne i64 %t299, 0
  %t329 = or i1 %t327, %t328
  %t330 = icmp ne i64 %t310, %t326
  %t331 = and i1 %t330, %t329
  br i1 %t331, label %L582, label %L583, !prof !0
L582:
  br label %L560  ; length check failed
L583:
  %a.data.332 = extractvalue {ptr, ptr} %t291, 0
  %a.bounds.333 = extractvalue {ptr, ptr} %t291, 1
  %a1.first.addr.334 = getelementptr inbounds i32, ptr %a.bounds.333, i32 0
  %a1.first.335 = load i32, ptr %a1.first.addr.334
  %a1.last.addr.336 = getelementptr inbounds i32, ptr %a.bounds.333, i32 1
  %a1.last.337 = load i32, ptr %a1.last.addr.336
  %t338 = sext i32 %a1.first.335 to i64
  %t339 = sext i32 %a1.last.337 to i64
  %t340 = sub i64 %t339, %t338
  %t341 = add i64 %t340, 1
  %t342 = icmp sgt i64 %t338, %t339
  %t343 = select i1 %t342, i64 0, i64 %t341
  %stack.now.344 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.345 = ptrtoint ptr %stack.now.344 to i64
  %frame.reaches.346 = sub i64 %stack.now.addr.345, %t343  ; where this frame reaches
  %stack.floor.347 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.348 = icmp ugt i64 %frame.reaches.346, %stack.floor.347
  br i1 %stack.fits.348, label %L585, label %L584, !prof !1  ; stack extent probe
L584:
  call void @__ada_stack_check(i64 %t343)  ; storage exhaustion check
  br label %L585
L585:
  %t349 = alloca i8, i64 %t343, align 16  ; storage for an array constrained by its value
  call void asm sideeffect "", "r"(ptr %t349)
  call void @llvm.memcpy.p0.p0.i64(ptr %t349, ptr %a.data.332, i64 %t343, i1 false)
  %t351 = trunc i64 %t281 to i32
  %a1.first.addr.353 = getelementptr inbounds i32, ptr %a.bounds.slot.352, i32 0
  store i32 1, ptr %a1.first.addr.353
  %a1.last.addr.354 = getelementptr inbounds i32, ptr %a.bounds.slot.352, i32 1
  store i32 %t351, ptr %a1.last.addr.354
  %fat.data.355 = insertvalue {ptr, ptr} undef, ptr %t349, 0
  %fat.356 = insertvalue {ptr, ptr} %fat.data.355, ptr %a.bounds.slot.352, 1
  store {ptr, ptr} %fat.356, ptr %result_s12353
  ; [sparrow-io-addresses.adb:314:13]
  ; RETURN from Image
  %t357 = load {ptr, ptr}, ptr %result_s12353
  %a.data.358 = extractvalue {ptr, ptr} %t357, 0
  %a.bounds.359 = extractvalue {ptr, ptr} %t357, 1
  %a1.first.addr.360 = getelementptr inbounds i32, ptr %a.bounds.359, i32 0
  %a1.first.361 = load i32, ptr %a1.first.addr.360
  %a1.last.addr.362 = getelementptr inbounds i32, ptr %a.bounds.359, i32 1
  %a1.last.363 = load i32, ptr %a1.last.addr.362
  %t364 = sext i32 %a1.first.361 to i64
  %t365 = sext i32 %a1.last.363 to i64
  %t366 = sub i64 %t365, %t364
  %t367 = add i64 %t366, 1
  %t368 = icmp sgt i64 %t364, %t365
  %t369 = select i1 %t368, i64 0, i64 %t367
  %t370 = mul i64 %t369, 1
  %a.block.bytes.371 = add i64 %t370, 8  ; bounds and elements together
  %a.bounds.372 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.371)
  %a.data.373 = getelementptr i8, ptr %a.bounds.372, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.372, ptr %a.bounds.359, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.373, ptr %a.data.358, i64 %t370, i1 false)
  %fat.data.374 = insertvalue {ptr, ptr} undef, ptr %a.data.373, 0
  %fat.375 = insertvalue {ptr, ptr} %fat.data.374, ptr %a.bounds.372, 1
  ret {ptr, ptr} %fat.375
L570:
  br label %L555
  ; -- END IF
L555:
  ; [sparrow-io-addresses.adb:318:7]
  ; RETURN from Image
  ; apply Six_Image (function)
  %t376 = add i32 0, 1  ; FIRST'FIRST(1)
  %t377 = add i32 0, 8  ; LAST'LAST(1)
  %t378 = sext i32 %t376 to i64
  %t379 = sext i32 %t377 to i64
  %t380 = sub i64 %t379, %t378
  %t381 = add i64 %t380, 1
  %t382 = icmp sgt i64 %t378, %t379
  %t383 = select i1 %t382, i64 0, i64 %t381
  %t384 = mul i64 %t383, 2
  %t385 = icmp slt i64 %t384, 0
  %t386 = select i1 %t385, i64 0, i64 %t384
  %t387 = icmp ugt i64 %t386, 2147483647
  br i1 %t387, label %L586, label %L587, !prof !0
L586:
  br label %L588
L588:
  %t388 = ptrtoint ptr @__exc.storage_error to i64
  call void @__ada_raise(i64 %t388)  ; aggregate size exceeds INTEGER range
  unreachable
L587:
  %stack.now.389 = call ptr @llvm.stacksave.p0()  ; where the stack is now
  %stack.now.addr.390 = ptrtoint ptr %stack.now.389 to i64
  %frame.reaches.391 = sub i64 %stack.now.addr.390, %t386  ; where this frame reaches
  %stack.floor.392 = load i64, ptr @__stack_floor  ; and where it may not
  %stack.fits.393 = icmp ugt i64 %frame.reaches.391, %stack.floor.392
  br i1 %stack.fits.393, label %L590, label %L589, !prof !1  ; stack extent probe
L589:
  call void @__ada_stack_check(i64 %t386)  ; storage exhaustion check
  br label %L590
L590:
  %t394 = alloca i8, i64 %t386, align 16  ; dynamic array aggregate
  call void asm sideeffect "", "r"(ptr %t394)
  %t397 = icmp ne i32 %t376, 1
  %t398 = icmp ne i32 %t377, 8
  %t399 = or i1 %t397, %t398
  br i1 %t399, label %L592, label %L591, !prof !0
L592:
  br label %L560  ; named aggregate bounds vs constraint
L591:
  store i32 2147483647, ptr %t400
  store i32 -2147483648, ptr %t402
  %t404 = load i32, ptr %t400
  %t405 = icmp slt i32 %t376, %t404
  %t406 = select i1 %t405, i32 %t376, i32 %t404
  store i32 %t406, ptr %t400
  %t407 = load i32, ptr %t402
  %t408 = icmp sgt i32 %t377, %t407
  %t409 = select i1 %t408, i32 %t377, i32 %t407
  store i32 %t409, ptr %t402
  %t411 = icmp sgt i32 %t376, %t377
  br i1 %t411, label %L596, label %L593, !prof !5  ; -> loop.exit / loop.init
L593:
  store i32 %t376, ptr %t410
  %iteration.mark = call ptr @llvm.stacksave.p0()  ; where this iteration starts
  br label %L594
L594:
  %t413 = load i32, ptr %t410
  store i32 %t413, ptr %group_s12361  ; the index parameter
  %t414 = sub i32 %t413, %t376
  ; apply Unsigned_16 (type conversion)
  %t416 = getelementptr i8, ptr %address_s12349, i64 1  ; field
  %t417 = add i32 0, 2
  %t418 = load i32, ptr %group_s12361
  %t420 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t417, i32 %t418)
  %t421 = extractvalue {i32, i1} %t420, 0
  %t422 = extractvalue {i32, i1} %t420, 1
  br i1 %t422, label %L597, label %L598, !prof !0
L597:
  br label %L560  ; arithmetic overflow
L598:
  %t423 = add i32 0, 1
  %t425 = call {i32, i1} @llvm.ssub.with.overflow.i32(i32 %t421, i32 %t423)
  %t426 = extractvalue {i32, i1} %t425, 0
  %t427 = extractvalue {i32, i1} %t425, 1
  br i1 %t427, label %L599, label %L600, !prof !0
L599:
  br label %L560  ; arithmetic overflow
L600:
  %index.below.first = icmp slt i32 %t426, 1
  %index.above.last = icmp sgt i32 %t426, 16
  %t430 = or i1 %index.below.first, %index.above.last
  br i1 %t430, label %L601, label %L602, !prof !0
L601:
  br label %L560  ; index check failed
L602:
  %t431 = zext i32 %t426 to i64
  %elt.offset = sub nsw i64 %t431, 1  ; index - A'FIRST
  %a.elt.addr = getelementptr inbounds i8, ptr %t416, i64 %elt.offset  ; &A (I)
  %a.elt = load i8, ptr %a.elt.addr  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t435 = zext i8 %a.elt to i16
  %t436 = add i32 0, 256
  %t438 = zext i16 %t435 to i32
  %t439 = mul i32 %t438, %t436
  %t440 = and i32 %t439, 65535  ; wrap at the modulus
  %t441 = trunc i32 %t440 to i16
  ; apply Unsigned_16 (type conversion)
  %t443 = getelementptr i8, ptr %address_s12349, i64 1  ; field
  %t444 = add i32 0, 2
  %t445 = load i32, ptr %group_s12361
  %t447 = call {i32, i1} @llvm.smul.with.overflow.i32(i32 %t444, i32 %t445)
  %t448 = extractvalue {i32, i1} %t447, 0
  %t449 = extractvalue {i32, i1} %t447, 1
  br i1 %t449, label %L603, label %L604, !prof !0
L603:
  br label %L560  ; arithmetic overflow
L604:
  %index.below.first.450 = icmp slt i32 %t448, 1
  %index.above.last.451 = icmp sgt i32 %t448, 16
  %t452 = or i1 %index.below.first.450, %index.above.last.451
  br i1 %t452, label %L605, label %L606, !prof !0
L605:
  br label %L560  ; index check failed
L606:
  %t453 = zext i32 %t448 to i64
  %elt.offset.454 = sub nsw i64 %t453, 1  ; index - A'FIRST
  %a.elt.addr.455 = getelementptr inbounds i8, ptr %t443, i64 %elt.offset.454  ; &A (I)
  %a.elt.456 = load i8, ptr %a.elt.addr.455  ; A (I)
  ; bound check omitted: the operands confine the value to Unsigned_16
  %t457 = zext i8 %a.elt.456 to i16
  %t459 = add i16 %t441, %t457
  %t460 = getelementptr i16, ptr %t394, i32 %t414
  store i16 %t459, ptr %t460
  br label %L595
L595:
  %t461 = icmp eq i32 %t413, %t377
  br i1 %t461, label %L596, label %L607  ; -> loop.exit / loop.inc
L607:
  %t462 = add nsw i32 %t413, 1
  store i32 %t462, ptr %t410
  br label %L594
L596:
  %t463 = load i32, ptr %t400
  %t464 = load i32, ptr %t402
  %t465 = icmp ne i32 %t463, %t376
  %t466 = icmp ne i32 %t464, %t377
  %t467 = or i1 %t465, %t466
  br i1 %t467, label %L609, label %L608, !prof !0
L609:
  br label %L560  ; aggregate named range vs constraint
L608:
  %t468 = call {ptr, ptr} @sparrow__io__addresses__six_image_s2849399237(ptr %t394)
  %a.data.469 = extractvalue {ptr, ptr} %t468, 0
  %a.bounds.470 = extractvalue {ptr, ptr} %t468, 1
  %a1.first.addr.471 = getelementptr inbounds i32, ptr %a.bounds.470, i32 0
  %a1.first.472 = load i32, ptr %a1.first.addr.471
  %a1.last.addr.473 = getelementptr inbounds i32, ptr %a.bounds.470, i32 1
  %a1.last.474 = load i32, ptr %a1.last.addr.473
  %t475 = sext i32 %a1.first.472 to i64
  %t476 = sext i32 %a1.last.474 to i64
  %t477 = sub i64 %t476, %t475
  %t478 = add i64 %t477, 1
  %t479 = icmp sgt i64 %t475, %t476
  %t480 = select i1 %t479, i64 0, i64 %t478
  %t481 = mul i64 %t480, 1
  %a.block.bytes.482 = add i64 %t481, 8  ; bounds and elements together
  %a.bounds.483 = call ptr @__ada_sec_stack_alloc(i64 %a.block.bytes.482)
  %a.data.484 = getelementptr i8, ptr %a.bounds.483, i64 8
  call void @llvm.memmove.p0.p0.i64(ptr %a.bounds.483, ptr %a.bounds.470, i64 8, i1 false)  ; the bounds come with the value
  call void @llvm.memcpy.p0.p0.i64(ptr %a.data.484, ptr %a.data.469, i64 %t481, i1 false)
  %fat.data.485 = insertvalue {ptr, ptr} undef, ptr %a.data.484, 0
  %fat.486 = insertvalue {ptr, ptr} %fat.data.485, ptr %a.bounds.483, 1
  ret {ptr, ptr} %fat.486
}


; Package body elaboration
define void @sparrow__io__addresses___elab() {
entry:
  ; elaborate Any_IPv4
  %t6 = getelementptr i8, ptr @sparrow__io__addresses__any_ipv4, i64 0
  %t7 = getelementptr i8, ptr %t6, i64 0  ; field
  store i8 0, ptr %t7
  %t9 = getelementptr i8, ptr %t6, i64 1  ; field
  call void @llvm.memset.p0.i64(ptr %t9, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  ; elaborate Any_IPv6
  %t15 = getelementptr i8, ptr @sparrow__io__addresses__any_ipv6, i64 0
  %t16 = getelementptr i8, ptr %t15, i64 0  ; field
  store i8 1, ptr %t16
  %t18 = getelementptr i8, ptr %t15, i64 1  ; field
  call void @llvm.memset.p0.i64(ptr %t18, i8 0, i64 16, i1 false)  ; aggregate components 0 .. 15
  ; elaborate Loopback
  %t24 = getelementptr i8, ptr @sparrow__io__addresses__loopback, i64 0
  %t25 = getelementptr i8, ptr %t24, i64 0  ; field
  store i8 0, ptr %t25
  %t27 = getelementptr i8, ptr %t24, i64 1  ; field
  %t30 = add i32 0, 127
  %t31 = trunc i32 %t30 to i8
  %t32 = getelementptr i8, ptr %t27, i32 0
  store i8 %t31, ptr %t32
  %t33 = add i32 0, 1
  %t34 = trunc i32 %t33 to i8
  %t35 = getelementptr i8, ptr %t27, i32 3
  store i8 %t34, ptr %t35
  %t36 = add i32 0, 0
  %t37 = trunc i32 %t36 to i8
  %t38 = getelementptr i8, ptr %t27, i32 1
  store i8 %t37, ptr %t38
  %t39 = add i32 0, 0
  %t40 = trunc i32 %t39 to i8
  %t41 = getelementptr i8, ptr %t27, i32 2
  store i8 %t40, ptr %t41
  %agg.fill.addr = getelementptr inbounds i8, ptr %t27, i64 4  ; &aggregate component 4
  call void @llvm.memset.p0.i64(ptr %agg.fill.addr, i8 0, i64 12, i1 false)  ; aggregate components 4 .. 15
  ; elaborate Loopback_IPv6
  %t46 = getelementptr i8, ptr @sparrow__io__addresses__loopback_ipv6, i64 0
  %t47 = getelementptr i8, ptr %t46, i64 0  ; field
  store i8 1, ptr %t47
  %t49 = getelementptr i8, ptr %t46, i64 1  ; field
  %t52 = add i32 0, 1
  %t53 = trunc i32 %t52 to i8
  %t54 = getelementptr i8, ptr %t49, i32 15
  store i8 %t53, ptr %t54
  call void @llvm.memset.p0.i64(ptr %t49, i8 0, i64 15, i1 false)  ; aggregate components 0 .. 14
  store i1 true, ptr @sparrow__io__addresses__family_of_s2663529974.elab  ; Family_Of body elaborated
  store i1 true, ptr @sparrow__io__addresses__ipv4_s2192704920.elab  ; IPv4 body elaborated
  store i1 true, ptr @sparrow__io__addresses__bytes_s3768918547.elab  ; Bytes body elaborated
  store i1 true, ptr @sparrow__io__addresses__from_bytes_s2929257355.elab  ; From_Bytes body elaborated
  store i1 true, ptr @sparrow__io__addresses__is_any_s3357759813.elab  ; Is_Any body elaborated
  store i1 true, ptr @sparrow__io__addresses__unmapped_s3718223637.elab  ; Unmapped body elaborated
  store i1 true, ptr @sparrow__io__addresses__parse_address_s2468842835.elab  ; Parse_Address body elaborated
  ; elaborate Hex_Digits
  %t58 = getelementptr i8, ptr @sparrow__io__addresses__hex_digits, i64 0
  %t59 = getelementptr [16 x i8], ptr @.str9, i64 0, i64 0
  %fat.data = insertvalue {ptr, ptr} undef, ptr %t59, 0
  %fat = insertvalue {ptr, ptr} %fat.data, ptr @.bnd11, 1
  %a.data = extractvalue {ptr, ptr} %fat, 0
  %t65 = sext i32 1 to i64
  %t66 = sext i32 16 to i64
  %t67 = sub i64 %t66, %t65
  %t68 = add i64 %t67, 1
  %t69 = icmp sgt i64 %t65, %t66
  %t70 = select i1 %t69, i64 0, i64 %t68
  %a.bounds = extractvalue {ptr, ptr} %fat, 1
  %a1.first.addr = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first = load i32, ptr %a1.first.addr
  %a1.last.addr = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last = load i32, ptr %a1.last.addr
  %t76 = sext i32 %a1.first to i64
  %t77 = sext i32 %a1.last to i64
  %t78 = sub i64 %t77, %t76
  %t79 = add i64 %t78, 1
  %t80 = icmp sgt i64 %t76, %t77
  %t81 = select i1 %t80, i64 0, i64 %t79
  %a1.first.addr.82 = getelementptr inbounds i32, ptr %a.bounds, i32 0
  %a1.first.83 = load i32, ptr %a1.first.addr.82
  %a1.last.addr.84 = getelementptr inbounds i32, ptr %a.bounds, i32 1
  %a1.last.85 = load i32, ptr %a1.last.addr.84
  %t86 = sext i32 %a1.first.83 to i64
  %t87 = sext i32 %a1.last.85 to i64
  %t88 = sub i64 %t87, %t86
  %t89 = add i64 %t88, 1
  %t90 = icmp sgt i64 %t86, %t87
  %t91 = select i1 %t90, i64 0, i64 %t89
  %t92 = sext i32 1 to i64
  %t93 = sext i32 16 to i64
  %t94 = sub i64 %t93, %t92
  %t95 = add i64 %t94, 1
  %t96 = icmp sgt i64 %t92, %t93
  %t97 = select i1 %t96, i64 0, i64 %t95
  %t98 = icmp ne i64 %t91, 0
  %t99 = icmp ne i64 %t70, 0
  %t100 = or i1 %t98, %t99
  %t101 = icmp ne i64 %t81, %t97
  %t102 = and i1 %t101, %t100
  br i1 %t102, label %L612, label %L613, !prof !0
L612:
  br label %L614
L614:
  %t103 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t103)  ; length check failed
  unreachable
L613:
  call void @llvm.memmove.p0.p0.i64(ptr %t58, ptr %a.data, i64 16, i1 false)
  store i1 true, ptr @sparrow__io__addresses__image_s2949381340.elab  ; Image body elaborated
  store i1 true, ptr @sparrow__io__addresses.elab  ; Addresses body elaborated
  ret void
}


; String constants
@sparrow__io__addresses.elab = linkonce_odr global i1 false
@sparrow__io__addresses__family_of_s2663529974.elab = linkonce_odr global i1 false
@sparrow__io__addresses__ipv4_s2192704920.elab = linkonce_odr global i1 false
@sparrow__io__addresses__bytes_s3768918547.elab = linkonce_odr global i1 false
@sparrow__io__addresses__from_bytes_s2929257355.elab = linkonce_odr global i1 false
@sparrow__io__addresses__is_any_s3357759813.elab = linkonce_odr global i1 false
@sparrow__io__addresses__unmapped_s3718223637.elab = linkonce_odr global i1 false
@sparrow__io__addresses__parse_address_s2468842835.elab = linkonce_odr global i1 false
@sparrow__io__addresses__image_s2949381340.elab = linkonce_odr global i1 false
@.bnd1 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims
@sparrow__io__addresses__is_mapped_s3357759813.elab = linkonce_odr global i1 false
@sparrow__io__addresses__is_hex_s3819386617.elab = linkonce_odr global i1 false
@sparrow__io__addresses__hex_value_s4290657070.elab = linkonce_odr global i1 false
@sparrow__io__addresses__parse_quad_s2658018781.elab = linkonce_odr global i1 false
@sparrow__io__addresses__parse_six_s2658018781.elab = linkonce_odr global i1 false
@.bnd2 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__io__addresses__group_image_s4220142115.elab = linkonce_odr global i1 false
@.str1 = private unnamed_addr constant [4 x i8] c"0000", align 2
@.bnd3 = private unnamed_addr constant [2 x i32] [i32 1, i32 4]  ; static bounds for 1 dims
@sparrow__io__addresses__decimal_image_s2986327238.elab = linkonce_odr global i1 false
@.str2 = private unnamed_addr constant [10 x i8] c"0123456789", align 2
@.bnd4 = private unnamed_addr constant [2 x i8] [i8 0, i8 9]  ; static bounds for 1 dims
@sparrow__io__addresses__quad_image_s3044546510.elab = linkonce_odr global i1 false
@.str3 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd5 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str4 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd6 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str5 = private unnamed_addr constant [1 x i8] c".", align 2
@.bnd7 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@sparrow__io__addresses__six_image_s2849399237.elab = linkonce_odr global i1 false
@put_s12346.elab = linkonce_odr global i1 false
@.str6 = private unnamed_addr constant [2 x i8] c"::", align 2
@.bnd8 = private unnamed_addr constant [2 x i32] [i32 1, i32 2]  ; static bounds for 1 dims
@.str7 = private unnamed_addr constant [1 x i8] c":", align 2
@.bnd9 = private unnamed_addr constant [2 x i32] [i32 1, i32 1]  ; static bounds for 1 dims
@.str8 = private unnamed_addr constant [7 x i8] c"::ffff:", align 2
@.bnd10 = private unnamed_addr constant [2 x i32] [i32 1, i32 7]  ; static bounds for 1 dims
@.str9 = private unnamed_addr constant [16 x i8] c"0123456789abcdef", align 2
@.bnd11 = private unnamed_addr constant [2 x i32] [i32 1, i32 16]  ; static bounds for 1 dims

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
  br i1 %stack.fits, label %L1036, label %L1035, !prof !1  ; stack extent probe
L1035:
  call void @__ada_stack_check(i64 0)  ; storage exhaustion check
  br label %L1036
L1036:
  ; elaborate Serials
  %t5 = getelementptr i8, ptr @ada__containers__balanced_trees__serials, i64 0
  call void @__ada_prot_init(ptr %t5, ptr null, ptr null)
  %t6 = add i32 0, 0
  %t9 = icmp sge i32 %t6, 0
  %t10 = icmp sle i32 %t6, 2147483647
  %t11 = and i1 %t9, %t10
  br i1 %t11, label %L1038, label %L1037, !prof !1
L1037:
  br label %L1039
L1039:
  %t12 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t12)  ; bound check
  unreachable
L1038:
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
define linkonce_odr i16 @interfaces__shift_right_s2323338738(i16 %p0, i32 %p1) inlinehint {
entry:
  %value_s11959 = alloca i16
  %amount_s11960 = alloca i32
  store i16 %p0, ptr %value_s11959
  store i32 %p1, ptr %amount_s11960
  ; [turboada-runtime-legacy.ada:57:6]
  ; RETURN from Shift_Right
  ; [turboada-runtime-legacy.ada:57:6]
  ; IF expression (2 arm(s))
  ; -- condition of arm #1
  %t5 = load i32, ptr %amount_s11960, !range !8
  %t6 = add i32 0, 16
  %t7 = icmp sge i32 %t5, %t6
  %t8 = zext i1 %t7 to i8
  %t9 = icmp ne i8 %t8, 0
  br i1 %t9, label %L1089, label %L1090  ; IF expression condition
L1089:
  %t10 = add i32 0, 0
  %t11 = trunc i32 %t10 to i16
  br label %L1091
L1091:
  br label %L1088
L1090:
  %t12 = load i16, ptr %value_s11959
  %t13 = add i32 0, 2
  %t14 = load i32, ptr %amount_s11960, !range !8
  %t16 = sext i32 %t13 to i64
  %t17 = sext i32 %t14 to i64
  %t18 = icmp slt i64 %t17, 0
  br i1 %t18, label %L1093, label %L1092, !prof !0
L1093:
  br label %L1094
L1094:
  %t19 = ptrtoint ptr @__exc.constraint_error to i64
  call void @__ada_raise(i64 %t19)  ; negative exponent
  unreachable
L1092:
  %t20 = icmp ult i64 %t17, 64
  %t21 = shl i64 1, %t17  ; 2 ** N
  %t22 = select i1 %t20, i64 %t21, i64 0
  %t23 = and i64 %t22, 65535  ; wrap at the modulus
  %t24 = trunc i64 %t23 to i16
  %t26 = icmp eq i16 %t24, 0
  br i1 %t26, label %L1095, label %L1096, !prof !0
L1095:
  br label %L1094  ; division by zero
L1096:
  %t25 = udiv i16 %t12, %t24
  br label %L1097
L1097:
  br label %L1088
L1088:
  %t27 = phi i16 [ %t11, %L1091 ], [ %t25, %L1097 ]
  ret i16 %t27
}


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
; External Ada subprogram declarations

  ; [sparrow-io-socket_storage.ads:16:4]
  ; CONST AF_INET : i32

; ============================================================
; FUNCTION Family_Code
  ; [sparrow-io-socket_storage.ads:34:4]
; ============================================================
; PROCEDURE Encode
  ; [sparrow-io-socket_storage.adb:5:4]
; ============================================================
; PROCEDURE Decode
  ; [sparrow-io-socket_storage.adb:28:4]
; Package body elaboration
define linkonce_odr void @sparrow__io__socket_storage___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__io__socket_storage__encode_s3974524670.elab  ; Encode body elaborated
  store i1 true, ptr @sparrow__io__socket_storage__decode_s3245410504.elab  ; Decode body elaborated
  store i1 true, ptr @sparrow__io__socket_storage.elab  ; Socket_Storage body elaborated
  ret void
}


; String constants
@sparrow__io__socket_storage.elab = linkonce_odr global i1 false
@sparrow__io__socket_storage__encode_s3974524670.elab = linkonce_odr global i1 false
@sparrow__io__socket_storage__decode_s3245410504.elab = linkonce_odr global i1 false
; External Ada subprogram declarations

  ; [sparrow-io-platform.ads:16:4]
  ; CONST EPERM : i32
  ; [sparrow-io-platform.ads:17:4]
  ; CONST EINTR : i32
  ; [sparrow-io-platform.ads:18:4]
  ; CONST EAGAIN : i32
  ; [sparrow-io-platform.ads:19:4]
  ; CONST ENOMEM : i32
  ; [sparrow-io-platform.ads:20:4]
  ; CONST EACCES : i32
  ; [sparrow-io-platform.ads:21:4]
  ; CONST ENFILE : i32
  ; [sparrow-io-platform.ads:22:4]
  ; CONST EMFILE : i32
  ; [sparrow-io-platform.ads:23:4]
  ; CONST EPIPE : i32
  ; [sparrow-io-platform.ads:24:4]
  ; CONST EADDRINUSE : i32
  ; [sparrow-io-platform.ads:25:4]
  ; CONST ECONNABORTED : i32
  ; [sparrow-io-platform.ads:26:4]
  ; CONST ECONNRESET : i32
  ; [sparrow-io-platform.ads:27:4]
  ; CONST ENOBUFS : i32
  ; [sparrow-io-platform.ads:28:4]
  ; CONST ENOTCONN : i32
  ; [sparrow-io-platform.ads:29:4]
  ; CONST ETIMEDOUT : i32
  ; [sparrow-io-platform.ads:30:4]
  ; CONST ECONNREFUSED : i32
  ; [sparrow-io-platform.ads:31:4]
  ; CONST EINPROGRESS : i32
  ; [sparrow-io-platform.ads:33:4]
  ; CONST O_NONBLOCK : i32
  ; [sparrow-io-platform.ads:35:4]
  ; CONST SOL_SOCKET : i32
  ; [sparrow-io-platform.ads:36:4]
  ; CONST SO_REUSEADDR : i32
  ; [sparrow-io-platform.ads:37:4]
  ; CONST SO_RCVTIMEO : i32
  ; [sparrow-io-platform.ads:38:4]
  ; CONST SO_SNDTIMEO : i32
  ; [sparrow-io-platform.ads:39:4]
  ; CONST SO_NOSIGPIPE : i32
  ; [sparrow-io-platform.ads:42:4]
  ; CONST SO_SHARE_PORT : i32
  ; [sparrow-io-platform.ads:43:4]
  ; CONST Balances_Ports : i8
@sparrow__io__platform__balances_ports = linkonce_odr global i8 0, align 4
  ; [sparrow-io-platform.ads:46:4]
  ; CONST AF_INET6 : i32
  ; [sparrow-io-platform.ads:47:4]
  ; CONST IPV6_V6ONLY : i32
  ; [sparrow-io-platform.ads:48:4]
  ; CONST Storage_Layout : ptr
@sparrow__io__platform__storage_layout = linkonce_odr global [2 x i8] zeroinitializer, align 8
  ; [sparrow-io-platform.ads:64:4]
  ; CONST CLOCK_REALTIME_FAST : i32

; Spec-only package elaboration
define linkonce_odr void @sparrow__io__platform___elab() nounwind uwtable {
entry:
  ; elaborate Balances_Ports
  store i8 1, ptr @sparrow__io__platform__balances_ports
  ; elaborate Storage_Layout
  %t7 = getelementptr i8, ptr @sparrow__io__platform__storage_layout, i64 0
  %t8 = getelementptr i8, ptr %t7, i64 0  ; field
  %t10 = trunc i32 10 to i8
  store i8 %t10, ptr %t8
  %t11 = getelementptr i8, ptr %t7, i64 1  ; field
  store i8 0, ptr %t11
  ret void
}

; External Ada subprogram declarations

  ; [sparrow-io-posix.ads:25:4]
  ; CONST SIGINT : i32
  ; [sparrow-io-posix.ads:26:4]
  ; CONST SIGPIPE : i32
  ; [sparrow-io-posix.ads:27:4]
  ; CONST SIGTERM : i32
  ; [sparrow-io-posix.adb:6:4]
  ; CONST F_SETFD : i32
  ; [sparrow-io-posix.adb:7:4]
  ; CONST F_GETFL : i32
  ; [sparrow-io-posix.adb:8:4]
  ; CONST F_SETFL : i32
  ; [sparrow-io-posix.adb:9:4]
  ; CONST FD_CLOEXEC : i32

; ============================================================
; FUNCTION Last_Errno
  ; [sparrow-io-posix.adb:16:4]
; ============================================================
; FUNCTION Classify
  ; [sparrow-io-posix.adb:18:4]
; ============================================================
; FUNCTION Last_Failure
  ; [sparrow-io-posix.adb:34:4]
; ============================================================
; FUNCTION Prepare_Descriptor
  ; [sparrow-io-posix.adb:36:4]
; Package body elaboration
define linkonce_odr void @sparrow__io__posix___elab() nounwind uwtable {
entry:
  store i1 true, ptr @sparrow__io__posix__last_errno_s3548187960.elab  ; Last_Errno body elaborated
  store i1 true, ptr @sparrow__io__posix__classify_s2907241055.elab  ; Classify body elaborated
  store i1 true, ptr @sparrow__io__posix__last_failure_s3628972314.elab  ; Last_Failure body elaborated
  store i1 true, ptr @sparrow__io__posix__prepare_descriptor_s2555579350.elab  ; Prepare_Descriptor body elaborated
  store i1 true, ptr @sparrow__io__posix.elab  ; Posix body elaborated
  ret void
}

; String constants
@sparrow__io__posix.elab = linkonce_odr global i1 false
@sparrow__io__posix__last_errno_s3548187960.elab = linkonce_odr global i1 false
@sparrow__io__posix__last_failure_s3628972314.elab = linkonce_odr global i1 false
@sparrow__io__posix__classify_s2907241055.elab = linkonce_odr global i1 false
@sparrow__io__posix__prepare_descriptor_s2555579350.elab = linkonce_odr global i1 false


@sparrow__os__no_file = external global ptr
@sparrow__io__no_descriptor = linkonce_odr global i64 0
  ; [sparrow-io.ads:38:4]
  ; CONST No_Error : ptr
@sparrow__io__no_error = linkonce_odr global [5 x i8] zeroinitializer, align 8

; ============================================================
; FUNCTION Succeeded
  ; [sparrow-io.ads:40:4]
; ============================================================
; FUNCTION Message
  ; [sparrow-io.adb:12:4]
; ============================================================
; PROCEDURE Close
  ; [sparrow-io.adb:22:4]
; Package body elaboration
define linkonce_odr void @sparrow__io___elab() nounwind uwtable {
entry:
  ; elaborate No_Descriptor
  %t5 = add i32 0, 1
  %t8 = sub nsw i32 0, %t5  ; wrapping here is erroneous or impossible
  %t9 = sext i32 %t8 to i64
  store i64 %t9, ptr @sparrow__io__no_descriptor
  ; elaborate No_Error
  %t11 = getelementptr i8, ptr @sparrow__io__no_error, i64 0
  %t12 = getelementptr i8, ptr %t11, i64 0  ; field
  store i8 0, ptr %t12
  %t14 = getelementptr i8, ptr %t11, i64 1  ; field
  %t15 = add i32 0, 0
  store i32 %t15, ptr %t14
  store i1 true, ptr @sparrow__io__message_s3648455260.elab  ; Message body elaborated
  store i1 true, ptr @sparrow__io__close_s2769315645.elab  ; Close body elaborated
  store i1 true, ptr @sparrow__io.elab  ; IO body elaborated
  ret void
}


; String constants
@sparrow__io.elab = linkonce_odr global i1 false
@sparrow__io__message_s3648455260.elab = linkonce_odr global i1 false
@sparrow__io__close_s2769315645.elab = linkonce_odr global i1 false


!7 = !{i32 1, i32 11}
!8 = !{i32 0, i32 -2147483648}
!9 = !{i32 1, i32 -2147483648}
!10 = !{i8 0, i8 2}
!11 = !{i32 0, i32 4}
!12 = !{i8 0, i8 3}
!13 = !{i8 0, i8 -128}
!14 = !{i8 0, i8 11}
!15 = !{i64 -1, i64 -9223372036854775808}
